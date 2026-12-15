kernel.install("STG-Differential",X,tune)

local pedal = 0
kernel.install("STG-Grip",X,tune)
local renderVelocity,resetCamera = kernel.install("STG-Velocity",tune)
kernel.defer(resetCamera)
listen(Run.RenderStepped,function(dt)
 local active=not closing and not garage and not pending and not X.dynoActive and viewSeat
 renderVelocity(dt,workspace.CurrentCamera,active,gear,X.longG or 0,X.latG or 0)
end)
do
	local cached,model,wheel,retry
	function X.vehicle(s)
		if not s or not s:IsDescendantOf(workspace) then cached=nil; return end
		if cached==s and model and model.Name==X.boundName and s:IsDescendantOf(model) and wheel:IsDescendantOf(model) and wheel.Name==X.wheelName then return model end
		if cached==s and not model and os.clock()<retry then return end
		cached,model,wheel,retry=s,nil,nil,os.clock()+.4
		local node=s.Parent
		while node and node~=workspace do
			local suffix=node.Name:match("^[%w_]+Car(%d*)$")
			if suffix and (suffix=="" or tonumber(suffix)>=2) and node:IsA("Model") then
				for _,v in ipairs(node:GetDescendants()) do
					if v:IsA("BasePart") and v.Name:lower():gsub("%s","")=="physicalwheel" then
						model,wheel,X.boundName,X.wheelName=node,v,node.Name,v.Name
						return model
					end
				end
				return
			end
			node=node.Parent
		end
	end
	local selectors={"P","R","N","D","L"}
	function X.shift(step)
		if garage or tune.Arcade or not seat or stalled or pending or shiftTime>0 then return end
		local v=seat.AssemblyLinearVelocity:Dot(seat.CFrame.LookVector)*METERS
		local nextGear
		if tune.Shifting then
			local idx=math.clamp(X.range+step,1,5)
			if idx==X.range or (idx==1 and seat.AssemblyLinearVelocity.Magnitude*METERS>.7) or (idx==2 and v>.7) or (idx>=4 and v< -.7) then return end
			nextGear=idx==2 and -1 or idx>=4 and 1 or 0
			if idx==5 and not ev() and X.shaft*tune.Gear1*tune.FinalDrive>tune.RevLimit then return end
			if idx==4 and not ev() then
				while nextGear<tune.GearCount and X.shaft*tune["Gear"..nextGear]*tune.FinalDrive>tune.RevLimit*.9 do nextGear+=1 end
			end
			X.range=idx
		else
			if not ev() and not UIS:IsKeyDown(Enum.KeyCode.Q) then return end
            nextGear=math.clamp(gear+step,-1,ev() and 1 or tune.GearCount)
			if nextGear==gear or (nextGear<0 and v>.7) or (nextGear>0 and v< -.7) then return end
			if nextGear>0 and step<0 and X.shaft*tune["Gear"..nextGear]*tune.FinalDrive>tune.RevLimit then return end
		end
		X.blipping=gear>nextGear and nextGear>0
		gear=nextGear
		shiftTime=tune.ShiftMs/1000
		shiftLock=shiftTime+.25
	end
	function X.gearName()
		if (X.crank or 0)>0 then return 'START' end
        if X.off then return X.bag and 'P / OFF' or 'OFF' end
        if stalled then return 'STALL' end
		if tune.Arcade or tune.Shifting then return X.range==4 and not ev() and "D"..math.max(1,gear) or selectors[X.range] end
		return gear<0 and "R" or gear==0 and "N" or "M"..gear
	end
	local servos={}
	local lift,spent,prev,remaining
	function X.resetDriver()
		for _,v in ipairs(servos) do if v.h.Parent then v.h.TargetAngle=v.base end end
		table.clear(servos)
		X.range,X.shaft,X.angle,X.lastAuto,X.lifting,X.drag,X.down=4,0,0,tune.Shifting,false,0,0
		X.slide,X.hand,X.waitRelease=0,false,false
		lift,spent,prev,remaining=false,false,nil,0
	end
	X.resetDriver()
	function X.findSteer(h,s,wheels)
		if not h:IsA("HingeConstraint") or not h.Enabled or h.ActuatorType~=Enum.ActuatorType.Servo or not h.Attachment0 or not h.Attachment1 or h:GetAttribute("CarzIgnore")==true then return end
		if not ((wheels and h:IsDescendantOf(wheels)) or h.Name:lower():find("steer")) then return end
		local axis=h.Attachment0.WorldAxis:Dot(s.CFrame.UpVector)
		if math.abs(axis)<.65 or axleKey(h.Parent,h.Attachment0,s)~="FrontDrop" then return end
		local sign=axis>0 and -1 or 1
		if h.Attachment1.Parent:IsA("BasePart") and h.Attachment1.Parent.AssemblyRootPart==s.AssemblyRootPart then sign=-sign end
		table.insert(servos,{h=h,base=h.TargetAngle,sign=sign,side=s.CFrame:PointToObjectSpace(h.Attachment0.WorldPosition).X>0 and 1 or -1})
	end
	local function angle(side)
		return X.angle*(X.angle*side<0 and 1-tune.Ackermann*.01*math.abs(X.angle)/tune.LockDeg or 1)
	end
	function X.steer(s,dt)
		local u=0
		if not pending and not garage and not UIS:GetFocusedTextBox() then
			u=s:IsA("VehicleSeat") and s.SteerFloat or 0
			if UIS:IsKeyDown(Enum.KeyCode.A) then u=-1 elseif UIS:IsKeyDown(Enum.KeyCode.D) then u=1 end
		end
		local dead=tune.DeadZone*.01
		u=math.sign(u)*math.max(0,math.abs(u)-dead)/(1-dead)
		local v=s.CFrame:VectorToObjectSpace(s.AssemblyLinearVelocity)*METERS
		local slip=v.Z< -4 and math.deg(math.atan2(v.X,-v.Z)) or 0
		local max=tune.LockDeg*(1-tune.SpeedCut*.01*math.clamp(math.abs(v.Z)/44,0,1))
		local assist=tune.EasyDrift and not garage and not X.outdoorPull and tune.Assist*.01*math.clamp((-v.Z-3)/6,0,1) or 0
		local yaw=s.AssemblyAngularVelocity:Dot(s.CFrame.UpVector)
		local recovery=math.clamp((math.abs(slip)-29)/24,0,1)
		local entry=math.max(math.abs(u),math.abs(slip)/18,X.hand and 1 or 0)
		local wanted=assist*math.min(1,entry)*(1-recovery)
		X.slide+=(wanted-X.slide)*(1-math.exp(-dt*(wanted>X.slide and 7 or 4)))
		max+=math.max(0,54-max)*assist
		local target=math.clamp(u*tune.Sensitivity*max+slip*tune.Counter*.01,-max,max)
		if assist>0 then
			local control=u*max*(.78-.48*math.clamp(math.abs(slip)/30,0,1))
			local catch=slip*(.9+.4*recovery)+math.clamp(yaw*7,-15,15)
			target+=(math.clamp(control+catch,-max,max)-target)*assist
		end
		local center=tune.ReturnRate*(1+(tune.Alignment or 0)*.01*math.min(1,math.abs(v.Z)/32))
		local rate=(math.abs(target)<math.abs(X.angle) and center or tune.TurnRate*tune.Sensitivity)*dt
		rate*=(1+assist*.95)*(tune.Racing and 1.28 or 1)
		X.angle+=math.clamp(target-X.angle,-rate,rate)
		for _,v in ipairs(servos) do
			local h=v.h
			if h.Parent then
				local a=angle(v.side)*v.sign
				h.TargetAngle=h.LimitsEnabled and math.clamp(a,h.LowerAngle,h.UpperAngle) or a
			end
		end
	end
	function X.mountAngle(m)
		return m.front and #servos==0 and angle(m.side) or 0
	end
	function X.physics(s,dt,brake,throttle,output,dyno)
		local cf=s.CFrame
		local forward=s.AssemblyLinearVelocity:Dot(cf.LookVector)*METERS
		local accel=prev and (forward-prev)/math.max(.001,dt) or 0
		prev=forward
		local q=.6125*forward^2
		X.drag=q*(tune.DragArea+(brake and tune.AirBrake or 0))
		X.down=q*tune.LiftArea
		local mass=s.AssemblyMass
		if mass==math.huge or #axles==0 then return end
		local step=math.min(dt,.05)
		local offset=cf.LookVector*(tune.Balance-50)*.09
		s:ApplyImpulseAtPosition((-cf.LookVector*math.sign(forward)*X.drag-cf.UpVector*X.down)*(step/(KG*METERS)),s.AssemblyCenterOfMass+offset)
		local enabled=tune.Wheelies and tune.Drivetrain=="RWD" and gear>0 and not dyno and not brake and not stalled
		if not enabled or (not lift and throttle<.05) then spent=false end
		if enabled and not lift and not spent and throttle>.65 and forward>=-.1 and output>0 and (output>=tune.LiftNm or accel>10) then
			lift,spent,remaining=true,true,1
		end
		local mph=forward*2.236936
		if not enabled or (throttle<.05 and mph<70) then lift=false; spent=false end
		if lift and throttle>.05 then
			remaining-=step*throttle/tune.Settle
			if remaining<=0 then lift=false; remaining=.25 end
		end
		X.lifting=lift
		if lift or remaining>0 then
			local pitch=math.asin(math.clamp(cf.LookVector.Y,-1,1))
			local target=lift and math.rad(tune.Pitch)*math.min(1,remaining*1.5) or 0
			local rate=s.AssemblyAngularVelocity:Dot(cf.RightVector)
			local correction=math.clamp((target-pitch)*95-rate*15,-35,35)
			if not dyno and math.abs(pitch)<1 then s:ApplyAngularImpulse(cf.RightVector*(mass*10*correction*step)) end
			if not lift then remaining=math.max(0,remaining-step*2) end
		end
	end
	function X.report()
		if not X.diag or not X.diag.Parent then return end
		X.diag.Text=not seat and L("No compatible driver seat", "صندلی راننده سازگار یافت نشد") or
			("%s  /  %s\n%s: %d   •   %s: %d\n%s: %.1f°   •   %s\n%s: %.0f N   /   %s: %.0f N\nTCS %s   ABS %s   %s"):format(car.Name,X.gearName(),L("Axles","محورها"),#axles,L("Steering servos","سرووهای فرمان"),#servos,L("Steer request","فرمان درخواستی"),X.angle,tune.SteerPreset,L("Drag","مقاومت"),X.drag,L("Downforce","نیروی عمودی"),X.down,tcsActive and "●" or "○",absActive and "●" or "○",X.lifting and "WHEELIE" or "")
		if X.clip then
			X.diag.Text..='\n'..L('STG tips: ','خروجی‌ها: ')..X.tipCount..'  •  '..(X.clip.IsLoaded and L('Clip ready','صدا آماده') or L('Clip not loaded','صدا بارگیری نشده'))
		end
	end
end
kernel.install("STG-Ride",X,tune,springs,METERS)
kernel.install("STG-Shift",X,tune,L)
