function X.keyReset()
    X.airTravel=0
 X.off,X.bag,X.crank,X.keyHeld,X.latched,X.clutched,X.burn,X.launch=false,false,0,0,false,false,nil,nil
 for _,o in pairs(X.voices) do o:Destroy() end
 table.clear(X.voices)
end
function X.ignition(dt,keys,auto,s)
 local function down(key) return keys and UIS:IsKeyDown(Enum.KeyCode[key]) end
 local clutch=down('Q') and not ev()
 X.clutched=clutch and not auto
 local slow=s.AssemblyLinearVelocity.Magnitude*METERS<.45
 if not X.pack.air or not tune.Shifting or tune.Arcade then X.bag=false end
 if X.pack.air and tune.Shifting and not tune.Arcade and X.range==1 and X.hand and slow and not X.bag then
  X.bag,X.off,X.latched=true,true,true
  X.cue('air')
 end
 if not down('O') then
  X.keyHeld,X.latched=0,false
  if X.crank>0 and X.voices.start then X.voices.start:Stop(); X.crank=0 end
 elseif not X.latched then
  if not X.off and not stalled then
   X.keyHeld+=dt
   if X.keyHeld>=.75 then X.off,X.latched=true,true end
  elseif (auto and down('S')) or (not auto and clutch) then
   -- Manual twist: hold Q + O, then turn right with D.
   X.keyHeld+=dt
   if auto or X.crank>0 or (X.keyHeld>=.25 and down('D')) then
    if X.crank==0 and not ev() then X.cue('start') end
    X.crank+=dt
    if X.crank>=.8 then
     if X.voices.start then X.voices.start:Stop() end
     if X.bag then X.cue('air') end
     X.off,X.bag,X.latched,X.crank,stalled=false,false,true,0,false
     gear,X.range,rpm,stallTime,pedal,shiftTime,shiftLock=0,3,ev() and 0 or tune.Idle,0,0,0,0
     X.waitRelease=true
    end
   end
  else
   if X.crank>0 and X.voices.start then X.voices.start:Stop() end
   X.keyHeld,X.crank=0,0
  end
 end
 if X.off then stalled,gear,rpm,pedal,boost=true,0,0,0,0 end
end
function X.burnout(keys,s,onDyno)
 local f=tune.Drivetrain=='FWD'
 local r=tune.Drivetrain=='RWD'
 local ok=keys and not onDyno and not stalled and gear>0 and not ev() and UIS:IsKeyDown(Enum.KeyCode.W)
  and s.AssemblyLinearVelocity.Magnitude*METERS<(X.burn and 6 or 1.5)
 X.burn=ok and ((f and X.hand and 'front') or (r and not X.hand and UIS:IsKeyDown(Enum.KeyCode.Q) and 'rear')) or nil
 return X.burn
end
kernel.install("STG-Launch",X,tune,METERS)
release = function()
	X.keyReset()
	X.exitGarage()
	X.resetRun()
	X.resetPlanner()
	X.resetDriver()
	X.disconnectDyno()
	heat = 0
	pedal = 0
	brakeHeat = 0
	shiftLock = 0
	tcsActive = false
	absActive = false
	resetCamera()
	for p, t in pairs(tires) do
		if p.Parent and t.last ~= 100 then
			p.CustomPhysicalProperties = t.original
		end
	end
	table.clear(tires)
	X.restoreAudio()
	for _, a in ipairs(axles) do
		if a.h.Parent then
			a.h.AngularVelocity = a.speed
			a.h.MotorMaxTorque = a.torque
			a.h[a.modeKey] = a.mode
		end
	end
	for att, m in pairs(mounts) do
		if att.Parent then
			att.CFrame = m.base
		end
	end
	table.clear(mounts)
	for s, info in pairs(springs) do
		if s.Parent then
			s.FreeLength = info.stock
			s.Stiffness = info.rate
			s.Damping = info.damp

		end
	end
	table.clear(axles)
	table.clear(springs)
	car = nil
	seat = nil
	rigKg = 0
	gear = 0
	rpm = 0
	boost = 0
	stalled = false
	stallTime = 0
	shiftTime = 0
end
kernel.defer(release)
local function wheelAxis(h)
	if h:IsA("CylindricalConstraint") then
		return h.WorldRotationAxis
	end
	return h.Attachment0.WorldAxis
end
local function attach(s,vehicle)
	seat,car=s,vehicle
	rpm,gear=850,1
	local chassis=car:FindFirstChild("Chassis")
	local wheels=chassis and chassis:FindFirstChild("Wheels")
	local roots = {}
	local descendants = car:GetDescendants()
	X.listener = car.DescendantAdded:Connect(X.track)
	for _, p in ipairs(descendants) do
		X.track(p)
		X.findSteer(p,s,wheels)
		if p:IsA("BasePart") then
			local r = p.AssemblyRootPart
			if r and not roots[r] and not r.Anchored then
				roots[r] = true
				rigKg += r.AssemblyMass * KG
			end
		elseif
			p:IsA("SpringConstraint")
			and (not wheels or p:IsDescendantOf(wheels))
			and p:GetAttribute("CarzIgnore") ~= true
		then
			springs[p] = {
				stock = p.FreeLength,
				rate = p.Stiffness,
				damp = p.Damping,
				min = p.MinLength,
				max = p.MaxLength,
				key = axleKey(p.Parent, p.Attachment0, s),
			}
		elseif
			(p:IsA("CylindricalConstraint") or p:IsA("HingeConstraint"))
			and (not wheels or p:IsDescendantOf(wheels))
			and p.Enabled
			and p:GetAttribute("CarzIgnore") ~= true
			and p.Attachment0
			and p.Attachment1
		then
			local cyl = p:IsA("CylindricalConstraint")
			local key = cyl and "AngularActuatorType" or "ActuatorType"
			local limited = p[cyl and "AngularLimitsEnabled" or "LimitsEnabled"]
			local a, b = p.Attachment0.Parent, p.Attachment1.Parent
			local wheel = p.Parent:FindFirstChild("PhysicalWheel")
				or p.Parent:FindFirstChild("Physical Wheel")
				or (a.Name:lower():gsub("%s","")=="physicalwheel" and a)
				or (b.Name:lower():gsub("%s","")=="physicalwheel" and b)
			if
				wheel
				and wheel:IsA("BasePart")
				and a:IsA("BasePart")
				and b:IsA("BasePart")
				and not limited
			then
				local axle = wheelAxis(p):Dot(-s.CFrame.RightVector)
				local wheelAt1 = b == wheel
					or (wheel.AssemblyRootPart ~= nil and b.AssemblyRootPart == wheel.AssemblyRootPart)
				local wheelAt0 = a == wheel
					or (wheel.AssemblyRootPart ~= nil and a.AssemblyRootPart == wheel.AssemblyRootPart)
				if math.abs(axle) > 0.55 and wheelAt0 ~= wheelAt1 then
					local fixed = wheelAt1 and p.Attachment0 or p.Attachment1
					local corner = p.Parent.Name:match("^Wheel([FB][LR])$")
					if
						corner
						and wheels
						and (fixed.Parent.Name == "AttachmentHolder" or fixed.Parent.Name == "Platform")
					then
						mounts[fixed] = {
							base = fixed.CFrame,
							front = corner:sub(1, 1) == "F",
							side = corner:sub(2) == "R" and 1 or -1,
							right = fixed.Parent.CFrame:VectorToObjectSpace(s.CFrame.RightVector),
							up = fixed.Parent.CFrame:VectorToObjectSpace(s.CFrame.UpVector),
							forward = fixed.Parent.CFrame:VectorToObjectSpace(s.CFrame.LookVector),
						}
					end
					local sign = axle > 0 and 1 or -1
					local size = wheel.Size
					local diam =
						math.max(math.min(size.X, size.Y), math.min(size.Y, size.Z), math.min(size.X, size.Z))
					tires[wheel] = {
						front = axleKey(p.Parent, p.Attachment0, s) == "FrontDrop",
						side = s.CFrame:PointToObjectSpace(wheel.Position).X>0 and 1 or -1,
						temp = 25,
						original = wheel.CustomPhysicalProperties,
						base = wheel.CurrentPhysicalProperties,
						last = 100,
					}
					table.insert(axles, {
						front = axleKey(p.Parent, p.Attachment0, s) == "FrontDrop",
						radius = diam * 0.5 * METERS,
						h = p,
						wheel = wheel,
						other = wheelAt1 and a or b,
						sign = sign * (wheelAt1 and 1 or -1),
						wheelSign = sign,
						speed = p.AngularVelocity,
						torque = p.MotorMaxTorque,
						modeKey = key,
						mode = p[key],
					})
				end
			end
		end
	end
end
local function restart()
	if stalled and seat and not X.off then
		stalled = false
		rpm = 850
		gear = 0
		stallTime = 0
	end
end
listen(UIS.InputBegan, function(i, used)
	if used or UIS:GetFocusedTextBox() then return end
	if i.KeyCode==Enum.KeyCode.LeftBracket then X.shift(-1)
	elseif i.KeyCode==Enum.KeyCode.RightBracket then X.shift(1)
	elseif i.KeyCode == Enum.KeyCode.R then restart() end
end)
kernel.install("STG-Power",X,tune,ev)
kernel.install("STG-Arcade",X)
local function drive(dt)
	if closing then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local s = hum and hum.SeatPart
	local vehicle=X.vehicle(s)
	viewSeat=vehicle and s or nil
	if not vehicle or not (s:IsA("VehicleSeat") or s.Name == "DriveSeat" or s.Name == "DriverSeat"
		or s:GetAttribute("CarzDriverSeat")==true) then s=nil; vehicle=nil end
	if s ~= seat or car~=vehicle then
		release()
		if s then
			attach(s,vehicle)
			X.disconnectDyno()
		end
	end
	if not s then
		return
	end
	local electric = ev()
	table.clear(ratios)
    gear=math.min(gear,tune.GearCount)
    for i = 1, tune.GearCount do
		ratios[i] = tune["Gear" .. i]
	end
	local onDyno=garage~=nil or X.checkDyno(dt)
	X.dynoActive=onDyno
	local keys=not pending and not UIS:GetFocusedTextBox() and not garage
	X.hand=keys and UIS:IsKeyDown(Enum.KeyCode.P)
	X.outdoorPull=onDyno and not garage
	local auto=tune.Arcade or tune.Shifting
	if X.lastPreset ~= tune.EnginePreset then
		X.lastPreset = tune.EnginePreset
		shiftLock = 0
		shiftTime = 0
		boost = 0
		heat = 0
		gear = tune.Shifting and 0 or 1
		stalled = false
		rpm = electric and 0 or tune.Idle
	end
	X.ignition(dt,keys,auto,s)
    if garage then X.launch=nil end
X.steer(s,dt)
	for att, m in pairs(mounts) do
		if att.Parent then
			local prefix = m.front and "Front" or "Rear"
			local step=math.min(.04,dt)
			local old=m.offset or 0
			local offset=old+math.clamp(tune[prefix.."Offset"]-old,-.45*step,.45*step)
			local angle=m.camber or 0
			local camber=angle+math.clamp(tune[prefix.."Camber"]-angle,-14*step,14*step)
			local yaw=X.mountAngle(m)
			if offset ~= m.offset or camber ~= m.camber or yaw~=m.yaw or (X.pack.camber and att.CFrame~=m.goal) then
				m.yaw=yaw
				att.CFrame = CFrame.new(m.base.Position + m.right * (m.side * offset))
					* CFrame.fromAxisAngle(m.up,math.rad(-yaw))
					* CFrame.fromAxisAngle(m.forward, math.rad(m.side * camber))
					* m.base.Rotation
				m.goal=att.CFrame
                m.offset = offset
				m.camber = camber
			end
		end
	end
	X.suspensionStep(dt,s)
	if garage then X.hideTrack(); X.bench(dt); return end
	local input = 0
	if keys then
		input = s:IsA("VehicleSeat") and s.ThrottleFloat or 0
		if UIS:IsKeyDown(Enum.KeyCode.W) then
			input = 1
		elseif UIS:IsKeyDown(Enum.KeyCode.S) or (tune.Arcade and (UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift))) then
			input = -1
		end
	end
	if X.waitRelease then
		X.waitRelease=UIS:IsKeyDown(Enum.KeyCode.W) or UIS:IsKeyDown(Enum.KeyCode.S) or UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift)
		input=0
	end
	local burn=X.burnout(keys,s,onDyno)
    local drift=not burn and tune.EasyDrift and not onDyno and tune.Assist>0
	local slide=drift and X.slide or 0
	local driven = 0
	for wheel, t in pairs(tires) do
		local grip = tune.Grip * (t.front and tune.FrontGrip or tune.RearGrip)
		grip*=(t.factor or 1)*(t.front and 1+.1*slide or 1-.57*slide)
		if burn and t.front==(burn=='front') then grip*=.13 end
        if wheel.Parent and t.last ~= grip then
			local p = t.base
			if grip == 100 then
				wheel.CustomPhysicalProperties = t.original
			else
				wheel.CustomPhysicalProperties = PhysicalProperties.new(
					p.Density,
					math.clamp(p.Friction * grip / 100, 0, 2),
					p.Elasticity,
					p.FrictionWeight,
					p.ElasticityWeight
				)
			end
			t.last = grip
		end
	end
	X.tractionHold=false
	local rolling = 0
	local n,nf = 0,0
	for _, a in ipairs(axles) do
		if a.h.Parent and a.h.Attachment0 and a.wheel.Parent and a.other.Parent then
			a.driven=X.isDriven(a.front,drift)
			if a.driven then
				driven += 1
			end
			local omega = (a.wheel.AssemblyAngularVelocity - a.other.AssemblyAngularVelocity):Dot(
				wheelAxis(a.h)
			) * a.wheelSign
			local ground = math.abs(s:GetVelocityAtPosition(a.wheel.Position):Dot(s.CFrame.LookVector))
				* METERS
			a.slip = (math.abs(omega) * a.radius - ground) / math.max(4, ground)
			a.ground = ground
			if a.driven then
				if not onDyno and a.slip>.30 then X.tractionHold=true end
				rolling += omega
			end
			n += 1
			if a.front then nf+=1 end
		end
	end
	rolling /= math.max(1, driven)
	if not X.off and (electric or tune.Arcade or not tune.Stalling) then
		restart()
	end
	X.shaft=math.abs(rolling)*60/(2*math.pi)
	if X.lastAuto~=auto or X.lastArcade~=tune.Arcade then
		X.lastAuto,X.lastArcade=auto,tune.Arcade
		X.range=gear<0 and 2 or gear==0 and 3 or 4
	end
	local park=not tune.Arcade and tune.Shifting and X.range==1
	local brake=input< -.05 or park
	local demand=park and 1 or math.abs(input)
	if tune.Arcade and not X.off and not X.waitRelease then
		local old=X.range
		brake,demand=X.arcadeInput(input,s.AssemblyLinearVelocity:Dot(s.CFrame.LookVector)*METERS)
		if old~=X.range then pedal,shiftTime,shiftLock=0,0,0 end
	end
	if X.off then demand=brake and 1 or 0 end
	if burn then brake,demand=false,1
    elseif X.hand and s.AssemblyLinearVelocity.Magnitude<1 then brake,demand=true,1 end
	local redline = (ev() and 18000 or math.max(1200, tune.RevLimit))
	local idle = electric and 0 or math.min(tune.Idle, redline * 0.55)
	local finalDrive = tune.FinalDrive
	local load=X.driverLoad(dt,demand,brake)
	local previous = gear
	shiftLock = math.max(0, shiftLock - dt)
	shiftTime = math.max(0, shiftTime - dt)
	if stalled then
		gear = 0
	elseif auto then
		if X.range<=3 then gear=X.range==2 and -1 or 0
		elseif X.range==5 or gear<=0 then gear=1 end
	end
	if gear > 0 and auto and X.range==4 and not burn then
		local shaft = math.abs(rolling) * ratios[gear] * finalDrive * 60 / (2 * math.pi)
		if electric then
			gear = 1
		elseif shiftTime == 0 then
			gear=X.selectGear(gear,ratios,shaft/redline,load,brake,shiftLock)
			if gear ~= previous then
				X.blipping=gear<previous
				shiftTime = tune.ShiftMs / (1000 + 160 * X.stage(tune.Clutch))
				if tune.Racing then shiftTime*=.73 end
				shiftLock = shiftTime + (tune.Racing and .34 or .65)
			end
		end
	end
	if brake or gear==0 then
		pedal=0
	elseif electric then
		pedal = demand
	elseif shiftTime > 0 then
		pedal = 0
	else
		pedal = X.pedal(pedal,demand,dt)
	end
	X.sound(brake and 0 or demand, shiftTime > 0, rpm, redline, boost)
	if not brake then
		demand = pedal
	end
	local g = electric and tune.Reduction or (gear == -1 and 3.2 or ratios[gear] or ratios[1]) * finalDrive
	local coupled = gear==0 and 0 or math.abs(rolling) * g * 60 / (2 * math.pi)
	local goal = electric and math.min(redline, coupled)
		or stalled and 0
		or math.min(redline, math.max(idle, coupled, math.min(redline * 0.8, tune.LaunchRPM) * pedal))
	if X.clutched and not stalled and not burn then goal=idle+(redline-idle)*pedal;coupled=0 end
    
	if X.off then goal=0 end
	local matching=tune.Blip and X.blipping and shiftTime>0 and not electric and not stalled
	if matching then goal=math.clamp(coupled*1.025,idle,redline) end
	rpm += (goal - rpm) * (1 - math.exp(-dt * (matching and 26 or 8 + X.stage(tune.Flywheel) * 3)))
	local targetBoost = (not stalled and not brake and gear ~= 0)
			and pressure() * demand * math.clamp(rpm / (redline * 0.6), 0, 1)
		or 0
	local spool = 2.3 * tune.Spool * 60 / tune.TurboSize
	if tune.Aspiration == "Sequential" then
		spool *= 1.5
	elseif tune.Aspiration == "Twin-Charged" or tune.Aspiration == "Supercharged" then
		spool *= 3
	elseif tune.Aspiration == "Twin-Turbo" then
		spool *= 1.25
	end
	local decay = tune.AntiLag == "On" and 0.9 or 6 + X.stage(tune.BOV)
	boost = electric and 0
		or boost + (targetBoost - boost) * (1 - math.exp(-dt * (targetBoost > boost and spool or decay)))
	-- If the clutch is loaded against a blocked axle after the launch grace period, the engine can bog and stall.
	if
		not electric
		and tune.Stalling and not tune.Arcade and not X.hand and not X.clutched and not burn
		and not stalled
		and n > 0
		and gear ~= 0
		and demand > 0.5
		and not brake
		and coupled < idle * 0.35
	then
		stallTime += dt
	else
		stallTime = 0
	end
	if stallTime > 2.2 then
		stalled = true
		gear = 0
	end
	local cooling = 0.011 + 0.010 * grade(radiators, tune.Radiator) + (tune.OilCooler == "On" and 0.007 or 0)
	heat = math.clamp(
		heat + dt * ((stalled and 0 or pedal * rpm / redline * (1 + boost / 40) * 0.028) - cooling),
		0,
		1
	)
	local hp, nm = rating(boost)
	local curve=X.powerCurve(rpm,redline,heat)
	local motorNm = math.min(nm * curve, hp * 745.7 / (math.max(1, idle, rpm) * 2 * math.pi / 60)) * g * 0.89
	motorNm *= 1 + 0.015 * X.stage(tune.Driveshaft)
	local weightScale = tune.WeightKg > 0 and rigKg > 0 and rigKg / tune.WeightKg or 1
	local torque = motorNm * demand * weightScale / (KG * METERS ^ 2 * math.max(1, driven))
	local brakeForce = math.max(1, rigKg)
		* 9.81
		* brakeG[tune.BrakeBrand]
		* demand
		/ (KG * METERS ^ 2 * math.max(1, n))
	-- Normalized thermal load, not a measured disc temperature.
	local speed = s.AssemblyLinearVelocity.Magnitude * METERS
	brakeHeat = math.clamp(
		brakeHeat
			+ dt
				* ((brake and n > 0 and demand * math.min(speed, 85) * 0.0025 or 0) - 0.018 - speed * 0.00015),
		0,
		1
	)
	if tune["Brake Fade"] then
		brakeForce *= 1 - 0.35 * math.clamp((brakeHeat - 0.60) / 0.40, 0, 1)
	end
	tcsActive = false
	absActive = false
	if stalled or (gear == 0 and not brake) or (shiftTime > 0 and not brake) then
		torque = 0
	end
	local overrun = not brake
		and not stalled
		and gear ~= 0
		and shiftTime == 0
		and demand < 0.04
		and coupled > idle * 1.15
	if overrun then
		torque = math.min(motorNm * (electric and tune.Regen * 0.0035 or (tune.Racing and .09 or .065)), rigKg * 1.1 * 0.32)
			* weightScale
			/ (KG * METERS ^ 2 * math.max(1, driven))
	end
	if electric then
		if not brake and not overrun and X.charge <= 0 then
			torque = 0
		end
		if driven > 0 and gear~=0 then
			local power = math.min(tune.KW, math.abs(rolling) * motorNm / 1000)
			local recoverable = math.min(power, math.abs(rolling) * rigKg * 0.32 * 1.1 / 1000)
			local recovered = brake and math.min(power * demand, recoverable) * tune.Regen * 0.006
				or overrun and math.min(recoverable, power * tune.Regen * 0.0035) * 0.75
				or 0
			local energy = (brake or overrun) and -recovered or (X.charge > 0 and power * demand or 0)
			X.charge = math.clamp(X.charge - energy * dt / (3600 * tune.Capacity), 0, 1)
		end
	end
	if X.clutched and not burn then torque=0 end
	X.hyperStep(dt,s,not onDyno and not brake and not X.hand and not stalled and not X.clutched and not burn and gear>0 and input>.95 and driven>0 and not s.Anchored and s.AssemblyMass<math.huge)
    
local output=not brake and not overrun and driven>0 and torque>0 and motorNm*demand or 0
	X.physics(s,dt,brake,math.max(0,input),output,onDyno)
	if onDyno and gear>0 and input>.05 and output>0 then
		local crank=output/(g*.89*(1+.015*X.stage(tune.Driveshaft)))
		X.sample(rpm,crank*rpm/7120.91,crank,redline)
	end
	X.updateRun(s,dt,onDyno,brake)
	X.raceStep(s,dt,brake,demand,redline,onDyno)
	X.distribute(axles, overrun, driven)
	for _, a in ipairs(axles) do
		if a.h.Parent then
			a.h[a.modeKey] = Enum.ActuatorType.Motor
			a.h.AngularVelocity = (brake or overrun) and 0
				or (gear == -1 and -1 or 1) * a.sign * redline * (2 * math.pi / 60) / g
			local force = brake and brakeForce * a.radius or (a.driven and torque * a.weight or 0)
			if X.lifting and not a.front and output>0 then
				a.h.AngularVelocity*=1.15
				force*=1.18
			end
			local reduction=X.traction(a,dt,not brake and not overrun and a.driven and force>0 and tune.TCS and not burn and not onDyno and not X.lifting and slide<.08)
   if brake then
    force*=X.brakeShare(a.front,n,nf)
    local threshold=tune.LockSlip*.01
    if tune.ABS and (a.ground or 0)>4 and (a.slip or 0)<-threshold then
     force*=math.clamp(1+(a.slip+threshold)*1.8,.10,1)
     absActive=true
    end
   elseif reduction<1 then
    force*=reduction;tcsActive=true
   end
			if burn and a.driven then
                force=math.max(force,rigKg*3,3500)
            elseif (burn and not a.driven) or (X.hand and not a.front) then
				a.h.AngularVelocity=0
				force=math.max(force,rigKg*5,5000)
			end
			a.h.MotorMaxTorque = math.max(0, force)
		end
	end
end
listen(Run.PreSimulation, drive)
if typeof(script) == "Instance" then
	listen(script.Destroying, shutdown)
end
local clock = 0
listen(Run.Heartbeat, function(dt)
	clock += dt
	if clock < 0.10 then
		return
	end
	clock = 0
	local hp, nm = rating(pressure())
	if root.Visible then
		local fraction=seat and math.clamp(rpm/(ev() and 18000 or math.max(1200,tune.RevLimit)),0,1) or 0
		for i,bar in ipairs(X.tach) do bar.BackgroundTransparency=i<=math.round(22*fraction) and 0 or .82 end
		if X.cards then
			X.cards[1].Text=('%d hp'):format(math.round(hp));X.cards[2].Text=('%d Nm'):format(math.round(nm));X.cards[3].Text=tune.Drivetrain
		end
	end
	sub.Text = ("%.0f HP  /  %.0f Nm"):format(hp, nm)
		.. (ev() and ("   •   EV %.1f%%"):format(X.charge * 100) or "")
	X.plot()
	X.report()
	X.showTelemetry()
	local v = viewSeat and viewSeat.AssemblyLinearVelocity.Magnitude or 0
	local gearText = X.gearName()
	local instruments = ("GEAR  %s      %d RPM      %.1f PSI"):format(gearText, math.round(rpm), boost)
	if ev() then
		instruments = ("GEAR  %s    %d RPM    EV %.1f%%"):format(gearText, math.round(rpm), X.charge * 100)
	end
	local speeds = tune.Speedometers
			and ("%.1f MPH     %.1f KM/H     %.1f SPS"):format(v * METERS * 2.236936, v * METERS * 3.6, v)
		or "SPEEDOMETERS OFF"
	hud.Visible = not garage and not closing and not pending and not cockpit.Enabled and tune.AutoHUD
		and tune.Speedometers and viewSeat~=nil
	if hud.Visible then
		hud.ZIndex=root.Visible and 0 or 4
		local online = seat~=nil and #axles>0
		local frac = online and math.clamp(rpm / (ev() and 18000 or math.max(1200, tune.RevLimit)), 0, 1) or 0
		hudGear.TextSize=#gearText>2 and 20 or 32
		hudGear.Text = online and gearText or "—"
		hudSpeed.Text = tune.Speedometers and ("%d KM/H"):format(math.round(v * METERS * 3.6)) or "—"
		metrics.Text = (
			online and ev() and ("%d RPM / EV %.1f%%"):format(math.round(rpm), X.charge * 100)
			or online and ("%d RPM   /   %.1f PSI"):format(math.round(rpm), boost)
			or "— RPM   /   — PSI"
		)
			.. (
				tune.Speedometers
					and ("\n%d MPH   /   %d SPS"):format(math.round(v * METERS * 2.236936), math.round(v))
				or ""
			)
		flags.Text = online
				and (("%s   •   %s %d%%"):format(
					X.hand and 'P • HOLD' or tune.EasyDrift and tune.Assist>0 and not X.outdoorPull and 'DRIFT • RWD' or tune.Drivetrain,
					tr("BRAKE HEAT"),
					math.round(100 * brakeHeat)
				) .. (tcsActive and "   TCS" or "") .. (absActive and "   ABS" or ""))
			or ""
		needle.Size = UDim2.fromScale(frac, 1)
		needle.BackgroundColor3 = frac > 0.88 and rgb(255, 106, 90) or rgb(215, 225, 232)
	end
	if totalLabel and totalLabel.Parent then
		totalLabel.Text = tr(("RATED TOTAL   %d hp   /   %d Nm"):format(math.round(hp), math.round(nm)))
	end
	if cockpit.Enabled then
		local online = seat ~= nil and #axles > 0
		gauges.back.Text = farsi and "بازگشت به STG" or "‹  STG EXTRAS"
		connectionLabel.Text = viewSeat
				and viewSeat ~= seat
				and (farsi and "سرنشین • سرعت زنده" or "PASSENGER   /   LIVE SPEED")
			or tr(
				not seat and "OFFLINE • Sit in the driver seat"
					or (
						#axles == 0 and "NO COMPATIBLE AXLES • Check rig"
						or ("DRIVE ONLINE   •   %d axle motors"):format(#axles)
					)
			)
		dash.Text = online and tr(instruments) or tr("GEAR  —      — RPM      — PSI")
		local fraction = math.clamp(rpm / (ev() and 18000 or math.max(1200, tune.RevLimit)), 0, 1)
		revBar.Size = UDim2.fromScale(fraction, 1)
		revBar.BackgroundColor3 = fraction > 0.88 and red or orange
		for i, d in ipairs(gauges.dials) do
			local value = ({ v * METERS * 2.236936, v * METERS * 3.6, v })[i]
			local active = viewSeat and tune.Speedometers
			d.pivot.Rotation = -132 + 264 * (active and math.clamp(value / d.max, 0, 1) or 0)
			d.value.Text = (active and tostring(math.round(value)) or "—") .. " " .. d.unit
		end
		for i, lamp in ipairs(gauges.leds) do
			lamp.BackgroundColor3 = online
					and fraction >= (0.48 + i * 0.04)
					and (i > 9 and red or i > 6 and rgb(255, 193, 90) or rgb(91, 205, 143))
				or gray
		end
		if not online then
			revBar.Size = UDim2.fromScale(0, 1)
		end
		gauges.status.Text = online
				and ("%s   •   %s %d%%   •   TCS %s   ABS %s"):format(
					tune.Drivetrain,
					tr("BRAKE HEAT"),
					math.round(brakeHeat * 100),
					tcsActive and "●" or "○",
					absActive and "●" or "○"
				)
			or ""
		local slips = {}
		for _, a in ipairs(axles) do
			if a.h.Parent and a.slip then
				slips[a.h.Parent.Name] = ("%+.0f%%"):format(100 * a.slip)
			end
		end
		local prefix = farsi and "لغزش چرخ" or "Wheel slip"
		gauges.wheels.Text = seat
				and ("%s   FL %s    FR %s    BL %s    BR %s"):format(
					prefix,
					slips.WheelFL or "—",
					slips.WheelFR or "—",
					slips.WheelBL or "—",
					slips.WheelBR or "—"
				)
			or ""
		local lengths = {}
		for spring, info in pairs(springs) do
			if spring.Parent and spring.Enabled and spring.Attachment0 and spring.Attachment1 then
				local pair = lengths[info.key] or { 0, 0 }
				pair[1] += (spring.Attachment0.WorldPosition - spring.Attachment1.WorldPosition).Magnitude
				pair[2] += 1
				lengths[info.key] = pair
			end
		end
		local function avg(p)
			return p and ("%.2f"):format(p[1] / p[2]) or "—"
		end
		gauges.travel.Text = seat
				and ((
					farsi and "طول پنوماتیک (استاد)    جلو %s    عقب %s"
					or "Spring length (studs)    Front %s    Rear %s"
				):format(avg(lengths.FrontDrop), avg(lengths.RearDrop)))
			or ""
	end
end)
draw(false)
