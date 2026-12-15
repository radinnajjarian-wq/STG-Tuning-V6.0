-- STG Tuning Extras V6.1 | STG-Kernel
local pg=game:GetService('Players').LocalPlayer:WaitForChild('PlayerGui')
if pg:FindFirstChild('STG Tuning Extras') then
 warn('Close the existing STG session first.')
 return
end
local createKernel=(function()
-- STG-Kernel: one runtime per driver session. No global state.
return function(factories)
 local api={phase='boot',version='6.1'}
 local loaded,stack={},{}
 function api.defer(fn)
  assert(api.phase~='stopped','closed session')
  table.insert(stack,fn)
 end
 function api.stop()
  if api.phase=='stopped' then return end
  api.phase='stopped'
  for i=#stack,1,-1 do
   local ok,err=pcall(stack[i]); if not ok then warn('STG cleanup:',err) end
  end
  table.clear(stack)
 end
 function api.listen(signal,callback)
  assert(api.phase~='stopped','closed session')
  local c=signal:Connect(function(...)
   if api.phase=='ready' then return callback(...) end
  end)
  api.defer(function() c:Disconnect() end)
 end
 function api.install(id,...)
  assert(api.phase=='boot','registry sealed')
  assert(not loaded[id],'duplicate module: '..id)
  local factory=assert(factories[id],'unknown module: '..id)
  loaded[id]=true
  return factory(...)
 end
 function api.start(init)
  assert(api.phase=='boot','already started')
  local ok,err=pcall(function()
   init()
   for id in pairs(factories) do assert(loaded[id],'uninitialized module: '..id) end
  end)
  if not ok then api.stop();error('STG boot: '..tostring(err),0) end
  api.phase='ready'
 end
 return api
end

end)()
local kernel=createKernel({
 ["STG-Arcade"]=(function()
return function(X)
function X.arcadeInput(input,velocity)
	-- Opposite pedal brakes first. A held key selects the new range only near rest.
	local reverse=input<-.05
	local stop=(reverse and velocity>.65) or (input>.05 and velocity<-.65)
	if not stop then
		if reverse then X.range=2 elseif input>.05 or X.range~=2 then X.range=4 end
	end
	return stop,math.abs(input)
end
end

end)(),
 ["STG-Differential"]=(function()
return function(X,tune)
-- Distribute torque within each axle, normalizing to preserve total requested torque.
function X.isDriven(front,drift)
	if drift then return not front end
	return tune.Drivetrain=='4WD' or tune.Drivetrain=='AWD' or ((tune.Drivetrain=='FWD')==front)
end
function X.distribute(axles, coast, driven)
	local lock = math.clamp((tune.Preload + (coast and tune.DecelLock or tune.AccelLock)) / 100, 0, 1)
	local totals = { 0, 0 }
	for _, a in ipairs(axles) do
		a.weight = 0
		if a.driven and a.h.Parent and a.slip then
			local slip = math.abs(a.slip)
			local mode = tune.Diff
			local strength = mode == "Open" and 0
				or mode == "Welded" and 1
				or mode == "Locking" and (slip > 0.12 and 1 or lock * 0.25)
				or mode == "Electronic" and math.min(1, lock + slip)
				or lock
			a.weight = 1 / (1 + strength * slip * 4)
			local i = a.front and 1 or 2
			totals[i] += a.weight
		end
	end
	local split = totals[1] == 0 and 0
		or totals[2] == 0 and 1
		or tune.Drivetrain == "4WD" and 0.5
		or tune.FrontShare / 100
	for _, a in ipairs(axles) do
		local i = a.front and 1 or 2
		a.weight *= driven * (a.front and split or 1 - split) / math.max(0.00001, totals[i])
	end
end
end

end)(),
 ["STG-Grip"]=(function()
-- Normalized per-wheel forces; no added motor torque.
return function(X,tune)
 function X.brakeShare(front,n,nf)
  if nf==0 or nf==n then return 1 end
  local bias=tune.BrakeBias*.01
  return front and bias*n/nf or (1-bias)*n/(n-nf)
 end
 function X.traction(a,dt,enabled)
  if not enabled then a.cut=0;return 1 end
  local target=tune.SlipTarget*.01
  if tune.AdaptiveTC then
   target*=1+.32*math.clamp(1-(a.ground or 0)/14,0,1)-.25*math.clamp(math.abs(X.latG or 0),0,1)
  end
  local excess=math.max(0,(a.slip or 0)-target)
  local cut=math.min(.88,1-1/(1+excess*tune.TCGain*.03))
  -- Cut immediately; unwind smoothly to avoid cycling at the threshold.
  a.cut=math.max(cut,(a.cut or 0)*math.exp(-dt*14))
  if a.cut<.002 then a.cut=0 end
  return 1-a.cut
 end
 function X.pedal(last,demand,dt)
  local u=demand^(tune.PedalMap=='Progressive' and 1.5 or tune.PedalMap=='Sharp' and .72 or 1)
  local rate=(tune.Racing and 15 or 8)*tune.Response*.01
  return last+(u-last)*(1-math.exp(-dt*rate))
 end
end

end)(),
 ["STG-Launch"]=(function()
return function(X,tune,METERS)
-- Closed-track assist: ramp the longitudinal velocity only. Never teleport or correct collisions.
function X.hyperTarget(t)
 return t<=.2 and 300*t or math.min(1000,60+940*(t-.2)/22.8)
end
function X.hyperStep(dt,s,enabled)
 if not enabled or not X.pack.xyz or not tune.Hyper or s.CFrame.UpVector.Y<.8 then X.launch=nil;return end
 local f=s.CFrame.LookVector*Vector3.new(1,0,1)
 if f.Magnitude<.7 then X.launch=nil;return end
 f=f.Unit
 local mph=s.AssemblyLinearVelocity:Dot(f)*METERS/.44704
 if not X.launch and math.abs(mph)>2 then return end
 if X.launch and mph<(X.lastMph or 0)-45 then X.launch=nil;return end
 X.launch=math.min(23,(X.launch or 0)+math.min(.1,dt))
 local delta=math.clamp(X.hyperTarget(X.launch)-mph,0,dt*320)
 X.lastMph=mph+delta
 if delta>0 then s:ApplyImpulse(f*(delta*.44704/METERS*s.AssemblyMass)) end
end

end

end)(),
 ["STG-Power"]=(function()
return function(X,tune,ev)
function X.powerCurve(rev,limit,temp)
	if ev() then return 1 end
	local cam=({Street=.52,Sport=.61,Race=.71})[tune.Camshafts]
	local shapeBias=({Inline=0,V=.015,F=-.018,W=.028})[tune.Shape]
	local peak=math.clamp(cam+shapeBias+.007*(tune.Cylinders-4),.42,.80)
	return (1-.45*((rev/limit-peak)/.75)^2)*(1-.17*temp)
end
end

end)(),
 ["STG-Ride"]=(function()
return function(X,tune,springs,METERS)
-- Ride controller: no changes to hard stops, no cumulative lowering.
do
 local function approach(now,target,limit)
  return now+math.clamp(target-now,-limit,limit)
 end
 function X.rideStep(p,b,dt,speed,air)
  local stock=b.stock
  if stock<=.001 or not p.Enabled or not p.Attachment0 or not p.Attachment1 then return end
  dt=math.clamp(dt,0,.05)
  local low,high=stock*.65,stock*1.40
  if p.LimitsEnabled then
   if b.max<=b.min or stock<b.min or stock>b.max then low,high=stock,stock
   else
    low=math.max(low,stock-(stock-b.min)*.80)
    high=math.min(high,stock+(b.max-stock)*.80)
   end
  end
  local u=math.clamp(tune[b.key]/100,-1,1)
  local normal=stock+u*(u<0 and stock-low or high-stock)
  local target=math.max(low,normal-stock*tune.AirDrop*.01*air)
  if p.LimitsEnabled and (stock<b.min or stock>b.max) then target=stock end
  local length=p.CurrentLength
  local floor=p.LimitsEnabled and b.min or 0
  local clearance=(length-floor)/stock
  local guard=math.clamp((.14-clearance)/.12,0,1)
  if clearance<.1 then target=math.max(stock,target) end
  local profile=X.springProfiles[tune.Springs] or X.springProfiles.Stock
  local i=b.key=='FrontDrop' and 1 or 2
  local k=tune.SpringRate*profile[i]
  if X.pack.soft then k*=.82+.10*math.clamp(speed/35,0,1)+.22*guard end
  k=math.clamp(k,.75+.25*guard,2.25)
  local d=math.clamp(tune.Damper*profile[i+2]*math.sqrt(k),.82,2.2)
  if tune.ActiveDamping then
   local load=math.clamp(math.abs(X.latG or 0)*.65+math.abs(X.longG or 0)*.35,0,1)
   d=math.min(2.2,d*(1+.16*load+.10*math.clamp(speed/55,0,1)))
  end
  p.Stiffness=approach(p.Stiffness,b.rate*k,b.rate*dt*1.3)
  p.Damping=approach(p.Damping,b.damp*d,b.damp*dt*1.5)
  p.FreeLength=approach(p.FreeLength,target,stock*dt*(X.rocket and .22 or .095))
 end
 function X.suspensionStep(dt,s)
  local speed=s.AssemblyLinearVelocity.Magnitude*METERS
  if speed>.6 or X.range~=1 then X.bag=false end
  X.airTravel=approach(X.airTravel or 0,X.bag and 1 or 0,math.min(dt,.05)*.7)
  for p,b in pairs(springs) do if p.Parent then X.rideStep(p,b,dt,speed,X.airTravel) end end
 end
end

end

end)(),
 ["STG-Shift"]=(function()
return function(X,tune,L)
-- Shift planner. Ratios are evaluated at current road speed before committing.
do
 local maps={Economy={.40,.78,.19,.86},Sport={.58,.91,.29,.72},Race={.78,.97,.42,.58}}
 local response=0
 function X.driverLoad(dt,load,braking)
  local input=braking and 0 or load
  response+=(input-response)*(1-math.exp(-dt*(input>response and 7 or 3)))
  return math.max(input,response)
 end
 function X.resetPlanner() response=0;X.shiftReason='—';X.tractionHold=false end
 function X.selectGear(g,rs,r,load,braking,lock)
  X.shiftReason=L('Cruise','حرکت عادی')
  local race=tune.Racing
  local m=maps[race and 'Race' or tune.Strategy] or maps.Sport
  local up=m[1]+(m[2]-m[1])*(braking and 0 or load)
  local floor=m[3]+(braking and .10 or 0)
  local function choose(n,why) X.shiftReason=why;return n end
  local push=tune.RedlineShift and not braking and load>=.80
  if push then up=.995 end
  -- The drive motor itself caps shaft speed, so shift just below its target.
  if g<#rs and r>=.995 and (not X.tractionHold or r>1.08) then
   return choose(g+1,push and L('Redline','ردلاین') or L('Limiter','محدودکننده'))
  end
  if X.tractionHold then return choose(g,L('Wheel slip','لغزش چرخ')) end
  if lock>0 then return choose(g,L('Shift lock','قفل تعویض')) end
  if math.abs(X.latG or 0)>tune.CornerHold*.01 and r>.22 then return choose(g,L('Corner hold','حفظ دنده در پیچ')) end
  if push and g<#rs and r>=.78 then return choose(g,L('Redline hold','انتظار ردلاین')) end
  if not braking and g<#rs and r>=up and r*rs[g+1]/rs[g]>floor+.035 then
   return choose(g+1,L('Upshift','دنده بالاتر'))
  end
  if g==1 then return g end
  local kick=not braking and load>m[4] and r<up*.63
  if not kick and r>=floor then return g end
  local best=g
  for j=g-1,math.max(1,g-(kick and 3 or 1)),-1 do
   local nextRPM=r*rs[j]/rs[g]
   if nextRPM>math.min(.94,up-.065) then break end
   best=j
   if nextRPM>=up*.77 then break end
  end
  if best==g then return g end
  return choose(best,kick and L('Kickdown','معکوس قدرتی') or braking and L('Engine brake','ترمز موتور') or L('Downshift','معکوس'))
 end
end

end

end)(),
 ["STG-Velocity"]=(function()
-- The renderer owns only its own transform delta, FOV offset and local parts.
return function(tune)
 local camera,base,last,clean,applied,folder,previous
 local pool={}
 local gain,lean,pitch,kick,phase,zoom=0,0,0,0,0,0
 local function undo()
  if camera and camera.Parent then
   if applied and camera.CFrame==applied then camera.CFrame=clean end
   if last and math.abs(camera.FieldOfView-last)<.001 then camera.FieldOfView=base end
  end
  last,applied=nil,nil
 end
 local function reset()
  undo()
  if folder then folder:Destroy();table.clear(pool);folder=nil end
  camera,previous=nil,nil
  gain,lean,pitch,kick,phase,zoom=0,0,0,0,0,0
 end
 local function streaks(cf,speed,dt,amount)
  if amount<.01 then
   if folder and folder.Parent then folder.Parent=nil end
   return
  end
  if not folder then
   folder=Instance.new('Folder');folder.Name='STG_Velocity'
   for i=1,24 do
    local p=Instance.new('Part')
    p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false
    p.Material=Enum.Material.Neon;p.Color=i%5==0 and Color3.fromRGB(255,45,65) or Color3.fromRGB(212,231,255)
    p.Parent=folder;pool[i]=p
   end
  end
  if folder.Parent~=camera then folder.Parent=camera end
  phase=(phase+dt*math.min(speed,130)/25)%1
  local size=camera.ViewportSize
  local span=math.tan(math.rad(camera.FieldOfView*.5))*23
  local edge=span*size.X/math.max(1,size.Y)*.59
  for i,p in ipairs(pool) do
   local t=(phase+i*.618034)%1
   local x=(i%2==0 and 1 or -1)*edge*(1+.06*(i%4))
   local y=span*((i*17%23)/11-1)*.85
   p.Size=Vector3.new(.035,.035,1+amount*4)
   p.CFrame=cf*CFrame.new(x,y,-23+12*t)
   p.Transparency=1-.54*amount*math.sin(t*math.pi)
  end
 end
 local function frame(dt,c,s,gear,long,lat)
  if not c or not s or not s.Parent or c.CameraType==Enum.CameraType.Scriptable or tune.Vision=='Off' then
   if camera then reset() end;return
  end
  if c~=camera then reset();camera=c else undo() end
  dt=math.clamp(dt,0,.08)
  local speed=s.AssemblyLinearVelocity.Magnitude*.28
  local intensity=tune.Vision=='Attack' and 1 or tune.Vision=='Sport' and .72 or .36
  local smooth=1-math.exp(-dt*7)
  local motion=tune.BodyMotion*.01*intensity
  local move=math.clamp(speed/10,0,1)
  if previous and previous>0 and gear>0 and gear~=previous then kick=gear>previous and 1 or -.55 end
  previous=gear;kick*=math.exp(-dt*12)
  lean+=(math.clamp(lat,-1.5,1.5)*move-lean)*smooth
  pitch+=(math.clamp(long,-1.2,1.2)*move-pitch)*smooth
  gain+=(math.clamp((speed*3.6-tune.FXStart)/115,0,1)-gain)*smooth
  local target=tune.FOVRange*(1-math.exp(-speed/41))+tune.MotionFX*.055*(pitch-.6*kick)
  zoom+=(target*intensity-zoom)*(1-math.exp(-dt*4))
  if tune['Speed FOV'] then
   base=c.FieldOfView;c.FieldOfView=math.clamp(base+zoom,1,120);last=c.FieldOfView
  end
  clean=c.CFrame
  if motion>0 then
   c.CFrame=clean*CFrame.new(0,0,(.23*pitch-.14*kick)*motion)*CFrame.Angles(math.rad((pitch-.85*kick)*motion),0,math.rad(-lean*1.9*motion))
   applied=c.CFrame
  end
  local facing=math.clamp((clean.LookVector:Dot(s.CFrame.LookVector)-.55)*3,0,1)
  streaks(c.CFrame,speed,dt,tune.LiteFX and 0 or gain*intensity*tune.Streaks*.01*facing)
 end
 return frame,reset
end

end)()
})
kernel.start(function()
-- Shell
-- STG Tuning Extras V6.1 • Velocity | LocalScript: StarterPlayer > StarterPlayerScripts
-- Client-local driver for Seats/VehicleSeat + Chassis/Wheels; also supports legacy DriveSeat hinges.
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Run = game:GetService("RunService")
local player = Players.LocalPlayer
local function make(class, parent, props)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local ink, gray, orange, red = rgb(17, 18, 24), rgb(43, 46, 57), rgb(207, 14, 42), rgb(255, 43, 69)
local function shade(o, a, b, rotation)
	make("UIGradient", o, { Color = ColorSequence.new(a, b), Rotation = rotation or 0 })
end
local function edge(o, color)
	make("UIStroke", o, { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = color, Thickness = 1 })
end
local listen = kernel.listen
local gui = make("ScreenGui", player:WaitForChild("PlayerGui"), {
	Name = "STG Tuning Extras",
	ResetOnSpawn = false,
	DisplayOrder = 34,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
kernel.defer(function() gui:Destroy() end)
local function round(o, r)
	make("UICorner", o, { CornerRadius = UDim.new(0, r or 12) })
end
local function panel(parent, color, size)
	local o = make("Frame", parent, { Size = size, BackgroundColor3 = color, BorderSizePixel = 0 })
	round(o)
	return o
end
-- Display strings only: presets, part paths, numeric input and tuning keys stay unchanged.
-- Optional authorized Roblox FontFamily asset, e.g. rbxassetid://... (not a web font).
local PERSIAN_FONT = ""
local farsi = false
local fa = {
	["Front grip trim (%)"] = "تنظیم چسبندگی جلو (٪)",
	["Rear grip trim (%)"] = "تنظیم چسبندگی عقب (٪)",
	["Shift cut (ms)"] = "زمان قطع گاز (میلی‌ثانیه)",
	TCS = "کنترل کشش",
	ABS = "ترمز ضد قفل",
	["BRAKE FADE"] = "افت ترمز با گرما",
	["SAVE SESSION TUNE"] = "ذخیره تنظیمات این جلسه",
	["LOAD SESSION TUNE"] = "بارگذاری تنظیمات این جلسه",
	["BRAKE HEAT"] = "گرمای ترمز",
	PLUGINS = "افزونه‌ها",
	DRIVETRAIN = "محور محرک",
	["Tire grip"] = "چسبندگی لاستیک",
	["SPEED FOV"] = "میدان دید پویا",
	["Plugins"] = "افزونه‌ها",
	["STG TUNING  /  EXTRAS"] = "STG  /  امکانات بیشتر",
	CUSTOMIZATION = "شخصی‌سازی",
	PERFORMANCE = "تیونینگ",
	LAYOUT = "داشبورد",
	SETTINGS = "تنظیمات",
	["Select a target to start. Color changes are local."] = "برای شروع یک قطعه انتخاب کنید. تغییر رنگ فقط برای شما دیده می‌شود.",
	["COLOR BODY • SELECT BODY / BODYCOLOR"] = "رنگ بدنه • انتخاب Body یا BodyColor",
	["COLOR PHYSICALWHEEL • SELECT WHEEL"] = "رنگ چرخ • انتخاب PhysicalWheel",
	["No part selected"] = "قطعه‌ای انتخاب نشده است",
	PREVIEW = "پیش‌نمایش",
	CANCEL = "لغو",
	ACCEPT = "تأیید",
	["Preview cleared."] = "پیش‌نمایش لغو شد.",
	["Local color accepted."] = "رنگ انتخابی اعمال شد.",
	TURBO = "توربو",
	["Boost target (psi)"] = "فشار هدف توربو (psi)",
	["BRAKE PACKAGE"] = "نوع ترمز",
	["BRAKE BRAND"] = "برند ترمز",
	Stock = "استاندارد",
	Factory = "کارخانه‌ای",
	Aftermarket = "افترمارکت",
	OEM = "تجهیزات اصلی (OEM)",
	["Custom weight • kg (0 = rig)"] = "وزن به کیلوگرم (۰ = وزن خودرو)",
	Custom = "سفارشی",
	["Custom (keep current values)"] = "سفارشی (حفظ مقادیر فعلی)",
	["ENGINE TYPE"] = "نوع موتور",
	Cylinders = "تعداد سیلندر",
	["Displacement (L)"] = "حجم موتور (لیتر)",
	Shape = "آرایش سیلندرها",
	Inline = "خطی",
	Aspiration = "نوع پرخوران",
	["N/A Naturally Aspirated"] = "تنفس طبیعی",
	Turbo = "توربو",
	["Twin-Turbo"] = "توئین توربو",
	["Quad-Turbo"] = "چهار توربو",
	Supercharged = "سوپرشارژ",
	["Twin-Charged"] = "توربو و سوپرشارژ",
	["Centrifugal Turbo"] = "توربوی گریز از مرکز",
	["Pro Charged"] = "پروشارژ",
	["ECU PRESET"] = "پیش‌تنظیم ECU",
	["Rev limit (rpm)"] = "محدودکننده دور موتور",
	["Launch (rpm)"] = "دور موتور شروع حرکت",
	["ADVANCED  −"] = "تنظیمات پیشرفته  −",
	["ADVANCED  +"] = "تنظیمات پیشرفته  +",
	["Custom horsepower"] = "قدرت دلخواه (اسب بخار)",
	["Peak Nm (0 = auto)"] = "گشتاور اوج (۰ = خودکار)",
	Pistons = "پیستون‌ها",
	Camshafts = "میل‌سوپاپ",
	Radiator = "رادیاتور",
	Intercooler = "اینترکولر",
	Intake = "ورودی هوا",
	Exhaust = "اگزوز",
	["Optional oil cooler"] = "خنک‌کن روغن",
	Cast = "ریخته‌گری",
	Forged = "فورج",
	Billet = "بیلت",
	Street = "شهری",
	Sport = "اسپرت",
	Race = "مسابقه‌ای",
	On = "روشن",
	Off = "خاموش",
	ON = "روشن",
	OFF = "خاموش",
	["Ride height: left lowers • center is stock • right raises. Travel depends on the rig."] = "ارتفاع تعلیق: چپ برای کاهش، وسط برای ارتفاع کارخانه و راست برای افزایش. دامنهٔ حرکت به خودرو بستگی دارد.",
	["Shifting uses an automatic gearbox. Off holds first gear. Press R to restart after a stall."] = "تعویض دنده خودکار است. با خاموش کردن آن، دنده روی یک می‌ماند. اگر موتور خاموش شد، R را بزنید.",
	["PREVIEW HUD"] = "پیش‌نمایش نمایشگر",
	["HIDE HUD PREVIEW"] = "بستن پیش‌نمایش نمایشگر",
	["DRIVER INSTRUMENTS"] = "نشانگرهای راننده",
	["Checking driver seat…"] = "در حال بررسی صندلی راننده…",
	TACHOMETER = "دورسنج",
	["W • forward     S • brake / reverse     R • restart"] = "W: حرکت به جلو     S: ترمز / دنده عقب     R: روشن کردن موتور",
	["SPEEDOMETERS OFF"] = "سرعت‌سنج خاموش است",
	["OFFLINE • Sit in the driver seat"] = "غیرفعال • روی صندلی راننده بنشینید",
	["NO COMPATIBLE AXLES • Check rig"] = "محور سازگار پیدا نشد • اتصالات چرخ را بررسی کنید",
	STALLING = "خاموش شدن موتور",
	SHIFTING = "تعویض دنده",
	SPEEDOMETERS = "سرعت‌سنج‌ها",
	WHEELIES = "تک‌چرخ",
	["NEON RGB"] = "نور نئون RGB",
	["DEMON_TuNIN   •   206 SPECIAL"] = "DEMON_TuNIN • ویژهٔ ۲۰۶",
}
local function tr(s)
	if not farsi then
		return s
	end
	if fa[s] then
		return fa[s]
	end
	local v = s:match("^(.-)   ›$")
	if v then
		return (fa[v] or v) .. "   ‹"
	end
	local k, on, tail = s:match("^(.-): (%u+)(.*)$")
	if fa[k] and fa[on] then
		return fa[k] .. ": " .. fa[on] .. (tail ~= "" and " • در دست ساخت" or "")
	end
	v = s:match("^AUTO HUD IN DRIVER SEAT   /   (%u+)$")
	if v then
		return "نمایش خودکار داشبورد راننده: " .. fa[v]
	end
	v = s:match("^ENGINE PRESET   /   (.+)$")
	if v then
		return "پیش‌تنظیم موتور: " .. v:gsub("^Custom", "سفارشی")
	end
	local axle, level = s:match("^(%u+)   /   (.+)$")
	if axle == "FRONT" or axle == "REAR" then
		return (axle == "FRONT" and "ارتفاع جلو: " or "ارتفاع عقب: ")
			.. level:gsub("STOCK", "کارخانه"):gsub("RAISE", "افزایش"):gsub("DROP", "کاهش")
	end
	v = s:match("^Selected: (.+)$")
	if v then
		return "قطعهٔ انتخابی: " .. v
	end
	v = s:match("^Selected (.+)%.$")
	if v then
		return "قطعه انتخاب شد: " .. v
	end
	v = s:match("^Previewing (.+)%.$")
	if v then
		return "پیش‌نمایش: " .. v
	end
	v = s:match("^Select a valid (.+) first%.$")
	if v then
		return "ابتدا یک قطعهٔ معتبر انتخاب کنید: " .. v
	end
	v = s:match("^Tap a (.+) part •")
	if v then
		return "قطعه را انتخاب کنید: "
			.. v:gsub(" or ", " یا ")
			.. " • برای لغو اینجا بزنید"
	end
	v = s:match("^Wrong part%. Tap (.+) •")
	if v then
		return "قطعه اشتباه است. انتخاب کنید: "
			.. v:gsub(" or ", " یا ")
			.. " • برای لغو اینجا بزنید"
	end
	v = s:match("^DRIVE ONLINE   •   (%d+) axle motors$")
	if v then
		return "رانندگی فعال • تعداد موتورهای محور: " .. v
	end
	local hp, nm = s:match("^RATED TOTAL   (%d+) hp   /   (%d+) Nm$")
	if hp then
		return ("توان: %s اسب بخار   /   گشتاور: %s نیوتن‌متر"):format(hp, nm)
	end
	if s:find("GEAR  ", 1, true) then
		return (s:gsub("PREVIEW", "پیش‌نمایش"):gsub("GEAR", "دنده"):gsub("STALL", "خاموش"))
	end
	return s -- model names, part brands, gearbox codes and standard units
end
local function text(class, parent, s, size, color)
	local o = make(class, parent, {
		Text = class == "TextBox" and s or tr(s),
		Size = size,
		Font = class == "TextButton" and Enum.Font.BuilderSansExtraBold or Enum.Font.BuilderSansBold,
		TextSize = 15,
		TextWrapped = true,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 1,
		BackgroundColor3 = color or gray,
		BorderSizePixel = 0,
	})
	if farsi and class ~= "TextBox" then
		o.TextDirection = Enum.TextDirection.RightToLeft
		o.TextSize = 16
		o.LineHeight = 1.12
		if class == "TextLabel" then
			o.TextXAlignment = Enum.TextXAlignment.Right
		end
		if PERSIAN_FONT ~= "" then
			pcall(function()
				o.FontFace = Font.new(PERSIAN_FONT, Enum.FontWeight.Bold)
			end)
		end
	end
	if class == "TextLabel" then
		o.BackgroundTransparency = 1
	else
		round(o, 8)
		edge(o, color == orange and red or rgb(69, 71, 83))
		if class == "TextButton" then
			shade(o, Color3.new(1, 1, 1), rgb(193, 197, 212), 80)
		end
	end
	return o
end
local function btn(p, s, size, color, fn)
	local b = text("TextButton", p, s, size, color)
	local outline=b:FindFirstChildOfClass('UIStroke')
	local base=outline.Color
	b.MouseEnter:Connect(function() outline.Color=rgb(255,99,113) end)
	b.MouseLeave:Connect(function() outline.Color=base end)
	b.Activated:Connect(fn)
	return b
end
local garage, fitMenu
local root = panel(gui, Color3.new(1, 1, 1), UDim2.fromOffset(790, 650))
root.Active = true
shade(root, rgb(29, 30, 38), rgb(8, 9, 13), 70)
edge(root, rgb(137, 19, 40))
local header = panel(root, Color3.new(1, 1, 1), UDim2.new(1, 0, 0, 68))
shade(header, rgb(137, 5, 29), rgb(16, 17, 23), 7)
local grip = text("TextLabel", header, "STG TUNING  /  EXTRAS", UDim2.new(1, -132, 0, 44))
grip.Position = UDim2.fromOffset(20, 1)
grip.Active = true
grip.TextSize = 29
grip.TextXAlignment = Enum.TextXAlignment.Left
grip.FontFace =
	Font.new("rbxasset://fonts/families/SourceSansPro.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
local sub = text("TextLabel", header, "03    //    STREET DIVISION", UDim2.fromOffset(245, 19))
sub.Position = UDim2.fromOffset(21, 42)
sub.TextXAlignment = Enum.TextXAlignment.Left
sub.TextSize = 12
sub.TextColor3 = rgb(255, 154, 163)
local rule = make("Frame", header, {
	Position = UDim2.new(0, 12, 1, -2),
	Size = UDim2.new(1, -24, 0, 2),
	BackgroundColor3 = red,
	BorderSizePixel = 0,
})
shade(rule, Color3.new(1, 1, 1), rgb(47, 15, 22))
local resizeGrip = btn(root, "◢", UDim2.fromOffset(38, 30), gray, function() end)
resizeGrip.AnchorPoint = Vector2.new(1, 1)
resizeGrip.Position = UDim2.new(1, -8, 1, -6)
local footer = text(
	"TextLabel",
	root,
	"RIGHT CTRL   /   TOGGLE                       DRAG CORNER   /   RESIZE",
	UDim2.new(1, -75, 0, 26)
)
footer.Position = UDim2.new(0, 17, 1, -34)
footer.TextSize = 11
footer.TextColor3 = rgb(209, 173, 181)
footer.TextXAlignment = Enum.TextXAlignment.Left
do
	local scale = make("UIScale", root, { Scale = 1 })
	local width, height = 790, 650
	local x, y
	local function fit()
		local v = gui.AbsoluteSize
		if v.X < 1 or v.Y < 1 then
			return
		end
		if garage then
			scale.Scale=math.min(1,v.X*.39/530,v.Y/405)
			root.Position=UDim2.new()
			root.Size=UDim2.fromOffset(530,v.Y/scale.Scale)
			garage.view.Position=UDim2.fromOffset(530*scale.Scale,0)
			garage.view.Size=UDim2.new(1,-530*scale.Scale,1,0)
			return
		end
		local s = math.min(1, v.X / 530, v.Y / 405)
		scale.Scale = s
		width = math.clamp(width, 530, math.max(530, v.X / s))
		height = math.clamp(height, 405, math.max(405, v.Y / s))
		x = math.clamp(x or (v.X - width * s) / 2, 0, math.max(0, v.X - width * s))
		y = math.clamp(y or (v.Y - height * s) / 2, 0, math.max(0, v.Y - height * s))
		root.Position = UDim2.fromOffset(x, y)
		root.Size = UDim2.fromOffset(width, height)
	end
	fitMenu=fit
	fit()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local active, origin, resizing, startX, startY, startW, startH
	local function bind(o, sizeMode)
		o.InputBegan:Connect(function(i)
			if
				not active
				and (
					i.UserInputType == Enum.UserInputType.MouseButton1
					or i.UserInputType == Enum.UserInputType.Touch
				)
			then
				active, origin, resizing = i, i.Position, sizeMode
				startX, startY, startW, startH = x, y, width, height
			end
		end)
	end
	bind(grip, false)
	bind(header, false)
	bind(resizeGrip, true)
	listen(UIS.InputChanged, function(i)
		if garage or not active or not root.Visible or not gui.Enabled then
			return
		end
		if
			i == active
			or (
				active.UserInputType == Enum.UserInputType.MouseButton1
				and i.UserInputType == Enum.UserInputType.MouseMovement
			)
		then
			local d = i.Position - origin
			if resizing then
				local s = scale.Scale
				local v = gui.AbsoluteSize
				width = math.min(startW + d.X / s, (v.X - x) / s)
				height = math.min(startH + d.Y / s, (v.Y - y) / s)
			else
				x = startX + d.X
				y = startY + d.Y
			end
			fit()
		end
	end)
	listen(UIS.InputEnded, function(i)
		if i == active then
			active = nil
		end
	end)
end
local tabs = panel(root, rgb(16, 10, 14), UDim2.new(0.25, -13, 1, -119))
tabs.Position = UDim2.fromOffset(10, 78)
edge(tabs, rgb(71, 24, 34))

local scroll = make("ScrollingFrame", root, {
	Position = UDim2.new(0.25, 4, 0, 78),
	Size = UDim2.new(0.75, -18, 1, -119),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 4,
	ScrollBarImageColor3 = orange,
	ScrollingDirection = Enum.ScrollingDirection.Y,
})
make("UIListLayout", scroll, { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })
local order = 0
local function item(o)
	order += 1
	o.LayoutOrder = order
	return o
end
local function label(s, h)
	return item(text("TextLabel", scroll, s, UDim2.new(1, -6, 0, h or 32)))
end
local function action(s, c, fn)
	return item(btn(scroll, s, UDim2.new(1, -6, 0, 44), c, fn))
end
local function row()
	local f = item(panel(scroll, order%2==0 and rgb(26,28,36) or rgb(32,34,43), UDim2.new(1, -6, 0, 45)))
	return f
end
local function columns(p, objects)
	local n = #objects
	for i, o in ipairs(objects) do
		o.Size = UDim2.new(1 / n, -5, 1, 0)
		o.Position = UDim2.new((i - 1) / n, 2, 0, 0)
	end
end
local function numberBox(p, value, min, max, integer, onChange)
	local box = text("TextBox", p, tostring(value), UDim2.new(), gray)
	box.ClearTextOnFocus = false
	box.FocusLost:Connect(function()
		local n = tonumber(box.Text)
		if n and n == n then
			value = math.clamp(integer and math.round(n) or n, min, max)
			onChange(value)
		end
		box.Text = tostring(value)
	end)
	return box
end
local current = "Overview"
local draw
local selected = {}
local colors = { Body = { 255, 112, 0 }, PhysicalWheel = { 255, 112, 0 } }
local neon = {}
local live = {}
local backup = {}
local pending
local status = "Select a target to start. Color changes are local."
local statusLabel
local function say(s)
	status = s
	if statusLabel and statusLabel.Parent then
		statusLabel.Text = tr(s)
	end
end
local function restore(k)
	local b = backup[k]
	if not b then
		return
	end
	if b.part.Parent then
		b.part.Color = b.color
		b.part.Material = b.material
		live[b.part] = b.live
	end
	backup[k] = nil
end
listen(Run.RenderStepped, function()
	local c = Color3.fromHSV(os.clock() * 0.18 % 1, 1, 1)
	for part in pairs(live) do
		if part:IsDescendantOf(workspace) then
			part.Color = c
		else
			live[part] = nil
		end
	end
end)
local function targetSection(k, title)
	action(title, orange, function()
		pending = k
		root.Visible = false
		gui.PickHint.Visible = true
		gui.PickHint.Text = tr(
			"Tap a "
				.. (k == "Body" and "Body or BodyColor" or "PhysicalWheel")
				.. " part • tap here to cancel"
		)
	end)
	local part = selected[k]
	label(part and part.Parent and ("Selected: " .. part:GetFullName()) or "No part selected", 36)
	local f = row()
	local boxes = {}
	for i, ch in ipairs({ "R", "G", "B" }) do
		local cell = panel(f, gray, UDim2.new())
		table.insert(boxes, cell)
		text("TextLabel", cell, ch, UDim2.new(0.30, 0, 1, 0))
		local b = numberBox(cell, colors[k][i], 0, 255, true, function(v)
			colors[k][i] = v
		end)
		b.Position = UDim2.fromScale(0.30, 0)
		b.Size = UDim2.fromScale(0.70, 1)
	end
	columns(f, boxes)
	local toggle
	toggle = action("NEON RGB: " .. (neon[k] and "ON" or "OFF"), gray, function()
		neon[k] = not neon[k]
		toggle.Text = tr("NEON RGB: " .. (neon[k] and "ON" or "OFF"))
	end)
	local function apply()
		if not part or not part:IsDescendantOf(workspace) then
			say("Select a valid " .. k .. " first.")
			return false
		end
		if not backup[k] then
			backup[k] = { part = part, color = part.Color, material = part.Material, live = live[part] }
		end
		live[part] = neon[k] or nil
		part.Material = neon[k] and Enum.Material.Neon or Enum.Material.SmoothPlastic
		part.Color = rgb(table.unpack(colors[k]))
		return true
	end
	local r = row()
	columns(r, {
		btn(r, "PREVIEW", UDim2.new(), orange, function()
			if apply() then
				say("Previewing " .. part.Name .. ".")
			end
		end),
		btn(r, "CANCEL", UDim2.new(), red, function()
			restore(k)
			say("Preview cleared.")
		end),
		btn(r, "ACCEPT", UDim2.new(), orange, function()
			if apply() then
				backup[k] = nil
				say("Local color accepted.")
			end
		end),
	})
end
local tune = {
	Turbo = "Off",
	FrontDrop = 0,
	RearDrop = 0,
	BrakeType = "Stock",
	BrakeBrand = "Factory",
	EnginePreset = "Custom",
	ECUPreset = "Custom",
	Cylinders = 4,
	Liters = 2,
	Aspiration = "N/A Naturally Aspirated",
	Shape = "Inline",
	BoostPSI = 0,
	RevLimit = 6500,
	LaunchRPM = 3000,
	Horsepower = 200,
	TorqueNm = 0,
	Pistons = "Cast",
	Camshafts = "Street",
	Radiator = "Toyota",
	Intercooler = "Mishimoto",
	Intake = "K&N",
	Exhaust = "Borla Exhaust",
	WeightKg = 0,
	OilCooler = "Off",
	Stalling = false,
	Shifting = true,
	Speedometers = true,
	Wheelies = false,
	AutoHUD = true,
	Drivetrain = "AWD",
	Grip = 100,
	["Speed FOV"] = true,
	TCS = true,
	ABS = true,
	["Brake Fade"] = true,
	ShiftMs = 230,
	FrontGrip = 1,
	RearGrip = 1,
	FrontCamber = 0,
	RearCamber = 0,
	FrontOffset = 0,
	RearOffset = 0,
	SpringRate = 1,
	Damper = 1,
	FinalDrive = 3.73,
	PowerStage = "Street",
	DragArea = 0.68,
}

local function set(k, v)
	tune[k] = v
	gui:SetAttribute((k:gsub(" ", "")), v)
end
for k, v in pairs(tune) do
	set(k, v)
end


-- Catalog
-- Illustrative UI profiles, not manufacturer specifications.
-- Per-row fields: display name, cylinders, liters, layout, induction (false = N/A), hp, Nm.
local profiles = {
	{ "McLaren F1", 12, 6.1, "V", false, 618, 650 },
	{ "Aston Martin Valkyrie (V12)", 12, 6.5, "V", false, 1000, 740 },
	{ "Bugatti Chiron", 16, 8, "W", "Quad-Turbo", 1479, 1600 },
	{ "Lamborghini Huracán LP610-4", 10, 5.2, "V", false, 602, 560 },
	{ "Lamborghini Aventador LP700-4", 12, 6.5, "V", false, 690, 690 },
	{ "PEUGEOT 206 ENGINE", 4, 1.6, "Inline", false, 110, 147 },
	{ "Dodge Challenger Saleen SMS 570X", 8, 6.7, "V", "Supercharged", 700, 949 },
	{ "Dodge Challenger SRT Hellcat", 8, 6.2, "V", "Supercharged", 707, 880 },
	{ "Acura Integra Type R (DC2 US)", 4, 1.8, "Inline", false, 195, 176 },
	{ "Alfa Romeo Giulia Quadrifoglio", 6, 2.9, "V", "Twin-Turbo", 505, 600 },
	{ "Alpine A110", 4, 1.8, "Inline", "Turbo", 249, 320 },
	{ "Audi R8 V10 Plus", 10, 5.2, "V", false, 602, 560 },
	{ "Audi RS3 (8V facelift)", 5, 2.5, "Inline", "Turbo", 394, 480 },
	{ "BMW M3 (E46)", 6, 3.2, "Inline", false, 338, 365 },
	{ "BMW M5 (E60)", 10, 5, "V", false, 500, 520 },
	{ "BMW M2 Competition", 6, 3, "Inline", "Twin-Turbo", 405, 550 },
	{ "Chevrolet Corvette Z06 (C6)", 8, 7, "V", false, 505, 637 },
	{ "Chevrolet Camaro ZL1 (6th gen)", 8, 6.2, "V", "Supercharged", 650, 881 },
	{ "Dodge Viper GTS (2013)", 10, 8.4, "V", false, 640, 814 },
	{ "Ferrari 458 Italia", 8, 4.5, "V", false, 562, 540 },
	{ "Ferrari F12berlinetta", 12, 6.3, "V", false, 730, 690 },
	{ "Ferrari 488 GTB", 8, 3.9, "V", "Twin-Turbo", 661, 760 },
	{ "Ford Focus RS (Mk3)", 4, 2.3, "Inline", "Turbo", 350, 475 },
	{ "Ford Mustang Shelby GT350", 8, 5.2, "V", false, 526, 582 },
	{ "Ford GT (2005)", 8, 5.4, "V", "Supercharged", 550, 678 },
	{ "Honda Civic Type R (FK8 US)", 4, 2, "Inline", "Turbo", 306, 400 },
	{ "Honda S2000 (AP1 US)", 4, 2, "Inline", false, 240, 207 },
	{ "Hyundai Veloster N Performance", 4, 2, "Inline", "Turbo", 275, 353 },
	{ "Jaguar F-Type R (2015)", 8, 5, "V", "Supercharged", 550, 680 },
	{ "Lexus LFA", 10, 4.8, "V", false, 552, 480 },
	{ "Lexus IS F", 8, 5, "V", false, 416, 503 },
	{ "Lotus Elise (2005 US)", 4, 1.8, "Inline", false, 190, 187 },
	{ "Lotus Evora 400", 6, 3.5, "V", "Supercharged", 400, 410 },
	{ "Mazda MX-5 (ND2 US)", 4, 2, "Inline", false, 181, 205 },
	{ "McLaren 720S", 8, 4, "V", "Twin-Turbo", 710, 770 },
	{ "Mercedes-Benz SLS AMG", 8, 6.2, "V", false, 563, 650 },
	{ "Mitsubishi Lancer Evolution X GSR (US)", 4, 2, "Inline", "Turbo", 291, 407 },
	{ "Nissan 370Z", 6, 3.7, "V", false, 332, 366 },
	{ "Nissan GT-R (2017 US)", 6, 3.8, "V", "Twin-Turbo", 565, 633 },
	{ "Peugeot 205 GTI 1.9", 4, 1.9, "Inline", false, 128, 161 },
	{ "Porsche Carrera GT", 10, 5.7, "V", false, 603, 590 },
	{ "Porsche 911 GT3 (991.2)", 6, 4, "F", false, 500, 460 },
	{ "Renault Clio RS 200 (Mk3)", 4, 2, "Inline", false, 197, 215 },
	{ "Subaru WRX STI (2015 US)", 4, 2.5, "F", "Turbo", 305, 393 },
	{ "Toyota GR86 (US)", 4, 2.4, "F", false, 228, 250 },
	{ "Toyota GR Yaris (2020 EU)", 3, 1.6, "Inline", "Turbo", 257, 360 },
	{ "Toyota Supra Turbo (A80 US)", 6, 3, "Inline", "Twin-Turbo", 320, 427 },
	{ "Volkswagen Golf R (Mk7 EU)", 4, 2, "Inline", "Turbo", 296, 380 },
}
-- Catalog: market / make / engine or application / layout / L / induction / hp / Nm / optional fuel.
-- Representative game values, not certified specifications. Applications stay on their parent card.
local DB = {
	favorites = {},
	country = "All",
	make = "All",
	query = "",
	only = false,
	page = 1,
	countries = {
		"All",
	},
	makes = {
		"All",
	},
}
do
	local origins =
		"GB McLaren Aston Jaguar Lotus;FR Bugatti PEUGEOT Alpine Peugeot Renault;IT Lamborghini Alfa Ferrari;US Dodge Chevrolet Ford;JP Acura Honda Lexus Mazda Mitsubishi Nissan Subaru Toyota;DE Audi BMW Mercedes-Benz Porsche Volkswagen;KR Hyundai"
	local origin = {}
	for group in origins:gmatch("[^;]+") do
		local w = group:split(" ")
		for i = 2, #w do
			origin[w[i]] = w[1]
		end
	end
	local codes = ("S70/2 Cosworth-RA W16 L539-V10 L539 TU5 SMS-570X Hellcat B18C5 690T M5P BUJ DAZA S54 S85 S55 LS7 LT4 Viper-V10 F136 F140 F154 EcoBoost-2.3 Voodoo Modular-5.4 K20C1 F20C G4KH AJ133 1LR 2UR 2ZZ 2GR PE-VPS M840T M159 4B11 VQ37 VR38 XU9 M80 M97-GT3 F4R EJ257 FA24 G16E 2JZ EA888"):split(
		" "
	)
	for i, p in ipairs(profiles) do
		local m = p[1]:split(" ")[1]
		p.make = ({ Aston = "Aston Martin", Alfa = "Alfa Romeo", PEUGEOT = "Peugeot" })[m] or m
		p.country = origin[m]
		p.code = codes[i]
		p.fuel = "Petrol"
		if i == 4 then
			p.code = "Huracán V10"
		end
		if i == 6 then
			p.country = "IR"
			p.alias = "Peugeot 206 SD • 207 • Pars LX • TU5"
		end
	end
	local data = [[
IR IKCO XU7 4 1.8 N 100 153 |Samand • Peugeot 405 GLX • Pars
IR IKCO XU7P 4 1.8 N 97 146 |Pars XU7P
IR IKCO XU7JP4 4 1.8 N 110 155 |Peugeot Persia ELX
IR IKCO XU10 4 2 N 121 176
IR IKCO TU3 4 1.4 N 75 118 |206 Type 2
IR IKCO TU5P 4 1.6 N 113 144 |Tara • 207i
IR IKCO EF7 4 1.65 N 113 155 |Samand • Soren • Dena
IR IKCO EF7-CNG 4 1.65 N 100 136 CNG |Samand dual fuel
IR IKCO EF7-Turbo 4 1.65 T 150 215 |Dena Plus Turbo • Soren Turbo
IR IKCO EFP 4 1.65 N 115 158
IR IKCO EFP-Turbo 4 1.65 T 160 240 |Rira • Dena Plus
IR IKCO Paykan-OHV 4 1.6 N 65 110 |Paykan Deluxe • Paykan Kargaran • Paykan Vanet • RD • ROA
IR IKCO OHVG2 4 1.7 N 88 140 |ROA Sal
IR IKCO Rootes-1725 4 1.725 N 88 135 |Paykan Javanan
IR Saipa B3 4 1.3 N 63 103 |Pride B3 • PK
IR Saipa M13 4 1.3 N 71 108 |Pride M13 • New PK
IR Saipa M15 4 1.5 N 87 128 |Tiba • Saina • Quick • Quik
IR Saipa M15i 4 1.5 N 87 128
IR Saipa M15-Turbo 4 1.5 T 110 178 |Shahin Turbo
IR Saipa M15-GSI 4 1.5 N 90 137 |Atlas • Sahand
IR Saipa ME16 4 1.6 N 115 147 |Shahin Plus
IR Zamyad Z24 4 2.4 N 100 187 |Nissan Junior • Patroul 4 Cylinder • Patrol
IR AMC 199 6 3.3 N 128 247 |Aria • Shahin (historic)
IR Chevrolet 250 6 4.1 N 110 251 |Chevrolet Nova Iran • Buick Iran
IR Chevrolet Opel-CIH 4 2.5 N 110 185 |Chevrolet Iran
IR Cadillac Olds-350 V8 5.7 N 180 373 |Cadillac Seville Iran
IR Renault Cleon 4 1.1 N 47 79 |Renault 5 Iran • Sepand
IR Nissan P40 6 4 N 145 290 |Patroul 6 Cylinder • Patrol
IR Nissan KA24DE 4 2.4 N 150 208 |Nissan Roniz
IR Mazda ZM 4 1.6 N 106 145 |Mazda 323 Iran
IR Mazda FE 4 2 N 90 150 |Mazda B2000
IR Mitsubishi 6G74 V6 3.5 N 202 318 |Pajero Bahman
IR Peugeot XU5 4 1.6 N 92 132 |Peugeot 405 GL
IR Renault K4M 4 1.6 N 105 140 |Renault L90 • Megan Iran • Megane
IR Jeep AMC-258 6 4.2 N 112 285 |Simorgh • Jeep Ahoo • Jeep Shahbaz
IR Jeep J5 4 2.5 N 100 180 |Sahra
JP Toyota 1JZ-GTE 6 2.5 T 276 378
JP Toyota 3S-GTE 4 2 T 252 304
JP Toyota 4A-GE 4 1.6 N 158 162
JP Toyota 1UZ-FE V8 4 N 250 353
JP Toyota 1HD-FTE 6 4.2 T 202 430 Diesel
JP Toyota 1GR-FE V6 4 N 236 361
JP Toyota 1NZ-FXE 4 1.5 N 110 150 Hybrid |Prius II
JP Toyota 2ZR-FXE 4 1.8 N 134 180 Hybrid |Prius III
JP Nissan RB26DETT 6 2.6 B 276 392
JP Nissan SR20DET 4 2 T 247 275
JP Nissan TB48DE 6 4.8 N 245 400
JP Nissan VK56DE V8 5.6 N 317 522
JP Nissan VG30DETT V6 3 B 300 384
JP Honda H22A 4 2.2 N 197 219
JP Honda J35A V6 3.5 N 240 328
JP Honda C30A V6 3 N 270 285
JP Honda D16Z6 4 1.6 N 125 144
JP Mitsubishi 4G63T 4 2 T 276 400
JP Mitsubishi 6G72TT V6 3 B 320 427
JP Mitsubishi 4D56 4 2.5 T 134 314 Diesel
JP Subaru EZ30 F6 3 N 245 297
JP Subaru EN07 4 0.66 S 64 88
JP Suzuki K6A 3 0.66 T 63 103
JP Suzuki M16A 4 1.6 N 134 160
JP Mazda BP-ZE 4 1.8 N 128 149
DE BMW B58 6 3 T 382 500
DE BMW M20B25 6 2.5 N 168 222
DE BMW N54 6 3 B 300 400
DE BMW S62 V8 4.9 N 394 500
DE BMW M57 6 3 T 228 500 Diesel
DE BMW S14 4 2.3 N 192 230
DE BMW M73 V12 5.4 N 322 490
DE Mercedes-Benz OM606 6 3 T 174 330 Diesel
DE Mercedes-Benz M113K V8 5.4 S 469 700
DE Mercedes-Benz M120 V12 6 N 389 570
DE Mercedes-Benz M177 V8 4 B 503 700
DE Mercedes-Benz M139 4 2 T 416 500
DE Mercedes-Benz M104 6 3.2 N 217 310
DE Volkswagen ALH 4 1.9 T 90 210 Diesel
DE Volkswagen VR6 V6 2.8 N 174 235
DE Volkswagen EA111 4 1.4 C 158 240
DE Audi AAN 5 2.2 T 227 350
DE Audi W12 W12 6 N 444 580
DE Porsche M44 4 2.5 T 217 330
DE Porsche M96 F6 3.4 N 296 350
US Ford Coyote V8 5 N 460 569
US Ford Godzilla V8 7.3 N 430 644
US Ford PowerStroke V8 6.7 T 475 1424 Diesel
US Ford Windsor-351 V8 5.8 N 210 427
US Ford EcoBoost-3.5 V6 3.5 B 450 691
US Chevrolet LS1 V8 5.7 N 345 475
US Chevrolet LT6 V8 5.5 N 670 624
US Chevrolet ZZ632 V8 10.4 N 1004 1188
US Chevrolet Duramax-L5P V8 6.6 T 445 1234 Diesel
US Dodge Hemi-392 V8 6.4 N 485 644
US Chrysler Pentastar V6 3.6 N 292 353
US Cummins 6BT 6 5.9 T 160 542 Diesel
US Jeep AMC-242 6 4 N 190 305
AU Ford Barra-310T 6 4 T 416 565
AU Holden 308 V8 5 N 240 427
AU Holden 202 6 3.3 N 135 263
RU Lada VAZ-21213 4 1.7 N 80 127
RU Lada VAZ-21126 4 1.6 N 98 145
RU UAZ ZMZ-409 4 2.7 N 128 210
RU GAZ ZMZ-402 4 2.45 N 100 182
CN Chery SQRF4J16 4 1.6 T 194 290
CN Chery SQRF4J20 4 2 T 250 390
CN Haval GW4C20 4 2 T 215 324
CN Geely JLH-3G15TD 3 1.5 T 177 255
KR Hyundai G6DA V6 3.8 N 263 348
KR Hyundai G4FC 4 1.6 N 122 154
KR Kia G6DP V6 3.3 B 365 510
KR Hyundai D4HB 4 2.2 T 197 436 Diesel
FR Renault K7M 4 1.6 N 87 128
FR Renault F7R 4 2 N 150 185
FR Peugeot EW10 4 2 N 138 190
FR Peugeot DW10 4 2 T 136 320 Diesel
FR Peugeot EP6 4 1.6 T 200 275
FR Citroen ES9 V6 3 N 207 285
IT Fiat FIRE 4 1.2 N 69 102
IT Alfa Busso V6 3.2 N 247 300
IT Lancia Lampredi 4 2 T 212 314
IT Maserati Nettuno V6 3 B 621 730
GB Rover K-Series 4 1.8 N 118 165
GB Jaguar XK 6 4.2 N 265 384
GB Bentley L410 V8 6.75 B 505 1020
GB Rolls-Royce N74 V12 6.75 B 563 900
GB Land-Rover Td5 5 2.5 T 122 300 Diesel
GB Aston-Martin MY25-DB12-V8 V8 4 B 680 900 |Fishdih • DB12 V8
GB Aston-Martin MY25-Vanquish V12 5.2 B 825 1000 |Fishdih • Vanquish
DE BMW MY25-230i-xDrive-Coupe 4 2 T 255 400 |Fishdih • 230i xDrive Coupe
DE BMW MY25-540i-xDrive-Sedan 6 3 T 375 540 |Fishdih • 540i xDrive Sedan
DE BMW MY25-760i-xDrive-Sedan V8 4.4 B 536 750 |Fishdih • 760i xDrive Sedan
DE BMW MY25-ALPINA-B8-Gran-Coupe V8 4.4 B 612 800 |Fishdih • ALPINA B8 Gran Coupe
DE BMW MY25-M2-Coupe 6 3 B 473 550 |Fishdih • M2 Coupe
DE BMW MY25-M3-Competition-M-xDrive-Sedan 6 3 B 523 650 |Fishdih • M3 Competition M xDrive Sedan
DE BMW MY25-X1-M35i 4 2 T 312 400 |Fishdih • X1 M35i
GB Mini MY25-Cooper-S-Convertible 4 2 T 201 300 |Fishdih • Cooper S Convertible
IT Alfa-Romeo MY25-Giulia 4 2 T 280 415 |Fishdih • Giulia
US Chrysler MY25-Pacifica V6 3.6 N 287 355 |Fishdih • Pacifica
US Dodge MY25-Durango-AWD V8 5.7 N 360 529 |Fishdih • Durango AWD
US Dodge MY25-Durango-SRT-AWD V8 6.2 S 707 875 |Fishdih • Durango SRT AWD
US Dodge MY25-Hornet-AWD 4 2 T 270 400 |Fishdih • Hornet AWD
US Jeep MY25-Compass-4X4 4 2 T 200 300 |Fishdih • Compass 4X4
US Jeep MY25-Grand-Wagoneer-4x4 6 3 B 510 678 |Fishdih • Grand Wagoneer 4x4
US Jeep MY25-Wrangler-4dr-4X4 V8 6.4 N 470 637 |Fishdih • Wrangler 4dr 4X4
US RAM MY25-1500-RHO-4x4 6 3 B 540 706 |Fishdih • 1500 RHO 4x4
IT Ferrari MY25-12Cilindri-Spider V12 6.5 N 814 678 |Fishdih • 12Cilindri Spider
IT Ferrari MY25-296-GTB V6 2.9 B 654 740 |Fishdih • 296 GTB
IT Ferrari MY25-Daytona-SP3 V12 6.5 N 823 697 |Fishdih • Daytona SP3
US Ford MY25-Bronco-2.7 V6 2.7 B 315 556 |Fishdih • Bronco
US Ford MY25-Bronco-2.3 4 2.3 T 275 427 |Fishdih • Bronco
US Ford MY25-BRONCO-RAPTOR-4WD V6 3 B 400 583 |Fishdih • BRONCO RAPTOR 4WD
US Ford MY25-Bronco-Sport-Sasquatch 3 1.5 T 181 258 |Fishdih • Bronco Sport Sasquatch
US Ford MY25-F150-PICKUP-2WD V8 5 N 400 556 |Fishdih • F150 PICKUP 2WD
US Ford MY25-F150-Raptor-R V8 5.2 S 700 868 |Fishdih • F150 Raptor R
US Ford MY25-Mustang-GTD V8 5.2 S 800 900 |Fishdih • Mustang GTD
US Buick MY25-ENCORE-GX-AWD 3 1.3 T 155 236 |Fishdih • ENCORE GX AWD
US Buick MY25-ENVISION-AWD 4 2 T 228 350 |Fishdih • ENVISION AWD
US Cadillac MY25-CT4-V-2.7 4 2.7 T 320 515 |Fishdih • CT4 V
US Cadillac MY25-CT4-V-3.6 V6 3.6 B 472 603 |Fishdih • CT4 V
US Cadillac MY25-CT5-V V8 6.2 S 668 893 |Fishdih • CT5 V
US Cadillac MY25-ESCALADE-V-AWD V8 6.2 S 682 885 |Fishdih • ESCALADE V AWD
US Chevrolet MY25-COLORADO-2WD 4 2.7 T 310 583 |Fishdih • COLORADO 2WD
US Chevrolet MY25-CORVETTE-ZR1 V8 5.5 B 1064 1123 |Fishdih • CORVETTE ZR1
US Chevrolet MY25-SILVERADO-2WD V8 5.3 N 355 519 |Fishdih • SILVERADO 2WD
US Chevrolet MY25-SILVERADO-4WD V8 6.2 N 420 624 |Fishdih • SILVERADO 4WD
US Chevrolet MY25-TRAVERSE-AWD 4 2.5 T 328 442 |Fishdih • TRAVERSE AWD
JP Acura MY25-INTEGRA-1.5 4 1.5 T 200 260 |Fishdih • INTEGRA
JP Acura MY25-INTEGRA-2.0 4 2 T 320 420 |Fishdih • INTEGRA
JP Acura MY25-MDX-AWD V6 3.5 N 290 362 |Fishdih • MDX AWD
JP Acura MY25-MDX-AWD-Type-S V6 3 T 355 480 |Fishdih • MDX AWD Type-S
JP Acura MY25-RDX-AWD 4 2 T 272 380 |Fishdih • RDX AWD
JP Honda MY25-CIVIC-4Dr 4 2 N 150 180 |Fishdih • CIVIC 4Dr
JP Honda MY25-CIVIC-5Dr 4 2 T 315 420 |Fishdih • CIVIC 5Dr
KR Genesis MY25-G70-2.5 4 2.5 T 300 422 |Fishdih • G70
KR Genesis MY25-G70-3.3 V6 3.3 B 368 510 |Fishdih • G70
KR Hyundai MY25-Elantra-N 4 2 T 280 392 |Fishdih • Elantra N
KR Hyundai MY25-Palisade V6 3.8 N 291 355 |Fishdih • Palisade
KR Hyundai MY25-Sonata 4 2.5 T 290 422 |Fishdih • Sonata
GB Jaguar MY25-F-PACE-SVR V8 5 S 575 700 |Fishdih • F-PACE SVR
GB Land-Rover MY25-Defender-110 V8 5 S 525 625 |Fishdih • Defender 110
GB Land-Rover MY25-Range-Rover V8 4.4 B 530 750 |Fishdih • Range Rover
KR Kia MY25-K4 4 1.6 T 190 264 |Fishdih • K4
GB Lotus MY25-Emira V6 3.5 S 400 420 |Fishdih • Emira
IT Maserati MY25-Grancabrio-Trofeo V6 3 B 542 650 |Fishdih • Grancabrio Trofeo
JP Mazda MY25-CX-30 4 2.5 T 227 420 |Fishdih • CX-30
JP Mazda MY25-CX-90 6 3.3 T 340 500 |Fishdih • CX-90
JP Mazda MY25-MX-5 4 2 N 181 205 |Fishdih • MX-5
DE Mercedes-Benz MY25-AMG-CLE-53-4MATIC+-(convertible) 6 2.999 T 443 560 |Fishdih • AMG CLE 53 4MATIC+ (convertible)
DE Mercedes-Benz MY25-AMG-G-63 V8 3.982 B 577 850 |Fishdih • AMG G 63
DE Mercedes-Benz MY25-S-680-4MATIC-Maybach V12 5.98 B 621 1000 |Fishdih • S 680 4MATIC Maybach
JP Nissan MY25-FRONTIER-2WD-S V6 3.8 N 310 381 |Fishdih • FRONTIER 2WD S
JP Nissan MY25-ROGUE-AWD-ROCK-CREEK 3 1.5 T 201 305 |Fishdih • ROGUE AWD ROCK CREEK
JP Nissan MY25-Z-NISMO V6 3 B 420 520 |Fishdih • Z NISMO
IT Pagani MY25-Utopia V12 6 B 864 1100 |Fishdih • Utopia
DE Porsche MY25-718-Cayman-GT4RS F6 4 N 493 450 |Fishdih • 718 Cayman GT4RS
DE Porsche MY25-911-Turbo-S F6 3.7 B 640 800 |Fishdih • 911 Turbo S
DE Porsche MY25-Boxster-S F4 2.5 T 350 420 |Fishdih • Boxster S
JP Subaru MY25-ASCENT-AWD F4 2.4 T 260 376 |Fishdih • ASCENT AWD
JP Lexus MY25-GX-550 V6 3.445 B 349 650 |Fishdih • GX 550
JP Lexus MY25-LC-500 V8 4.969 N 471 540 |Fishdih • LC 500
JP Toyota MY25-GR-COROLLA 3 1.618 T 300 400 |Fishdih • GR COROLLA
DE Audi MY25-RS-5-Sportback V6 2.9 B 444 600 |Fishdih • RS 5 Sportback
DE Audi MY25-RS3 5 2.5 T 394 500 |Fishdih • RS3
IT Lamborghini MY25-Revuelto V12 6.498 N 814 725 |Fishdih • Revuelto
DE Volkswagen MY25-Jetta 4 1.498 T 158 250 |Fishdih • Jetta
SE Volvo MY25-S60-B5 4 1.969 T 247 350 |Fishdih • S60 B5
]]
	for line in data:gmatch("[^\n]+") do
		local head, alias = line:match("^(.-)%s*|(.*)$")
		local w = (head or line):split(" ")
		local p = {
			w[2] .. " " .. w[3],
			tonumber(w[4]:match("%d+")),
			tonumber(w[5]),
			w[4]:match("%a") or "Inline",
			({ T = "Turbo", B = "Twin-Turbo", S = "Supercharged", C = "Twin-Charged" })[w[6]] or false,
			tonumber(w[7]),
			tonumber(w[8]),
			country = w[1],
			make = w[2],
			code = w[3],
			alias = alias, fish = alias and alias:find("Fishdih",1,true)~=nil,
			fuel = w[9] or "Petrol",
		}
		table.insert(profiles, p)
	end
	-- Approximate system kW, Nm, motor count and battery kWh (not necessarily usable).
	-- Iranian prototype variants: https://bama.ir/news/16002/ikco-tara-ev and https://bama.ir/news/21141/
	-- Ioniq boost rating: https://www.hyundai.com/id/en/find-a-car/ioniq5n/specification
	local electric = [[
US Tesla 760 1420 3 95 Model S Plaid
US Tesla 380 660 2 75 Model 3 Performance
US Tesla 500 850 2 95 Model X
US Tesla 330 590 2 75 Model Y
US Tesla 630 1000 3 123 Cybertruck Beast
US Rivian 623 1231 4 135 R1T
US Rivian 533 1124 2 131 R1S
IR IKCO 120 300 1 52 Rira Electric
IR IKCO 100 200 1 45 Tara Electric A
IR IKCO 120 300 1 45 Tara Electric B
IR Saipa 70 160 1 28 Saina EV concept
DE Porsche 560 1050 2 84 Taycan Turbo S
DE Audi 475 830 2 84 RS e-tron GT
US Lucid 828 1390 2 118 Air Dream Performance
HR Rimac 1408 2360 4 120 Nevera
JP Nissan 110 320 1 40 Leaf
KR Hyundai 478 770 2 84 Ioniq 5 N (N Grin Boost)
KR Kia 430 740 2 77 EV6 GT
CN BYD 390 670 2 82 Seal AWD
CN BYD 150 310 1 60 Atto 3
]]
	for line in electric:gmatch("[^\n]+") do
		local w = line:split(" ")
		local kw = tonumber(w[3])
		local model = table.concat(w, " ", 7)
		table.insert(profiles, {
			w[2] .. " " .. model,
			0,
			0,
			"EV",
			false,
			math.round(kw / 0.7457),
			tonumber(w[4]),
			country = w[1],
			make = w[2],
			code = model,
			fuel = "EV",
			kw = kw,
			motors = tonumber(w[5]),
			battery = tonumber(w[6]),
		})
	end
	local namesFa = {
		Paykan = "پیکان",
		Samand = "سمند",
		Soren = "سورن",
		Dena = "دنا",
		Rira = "ریرا ری را",
		Tara = "تارا",
		Pride = "پراید",
		Tiba = "تیبا",
		Saina = "ساینا",
		Quick = "کوییک",
		Atlas = "اطلس",
		Sahand = "سهند",
		Shahin = "شاهین",
		Aria = "آریا",
		Sepand = "سپند",
		Junior = "نیسان آبی",
		Patrol = "پاترول",
		Roniz = "رونیز",
		B2000 = "وانت مزدا",
		Pajero = "پاجرو",
		Persia = "پرشیا پارس",
		Megane = "مگان",
		L90 = "تندر ال نود",
		Sahra = "صحرا",
		Simorgh = "سیمرغ",
		Ahoo = "آهو",
		Shahbaz = "شهباز",
		Peugeot = "پژو",
		Saipa = "سایپا",
		IKCO = "ایران خودرو",
		EV = "برقی",
		Electric = "برقی",
		Chevrolet = "شورولت",
		Cadillac = "کادیلاک",
		Buick = "بیوک",
		Renault = "رنو",
		Zamyad = "زامیاد",
		Tesla = "تسلا",
	}
	for _, p in ipairs(profiles) do
		local index = p[1] .. " " .. (p.alias or "") .. " " .. p.fuel
		p.keywords = ""
		for word, translated in pairs(namesFa) do
			if index:find(word, 1, true) then
				p.keywords ..= " " .. translated
			end
		end
		if not table.find(DB.countries, p.country) then
			table.insert(DB.countries, p.country)
		end
		if not table.find(DB.makes, p.make) then
			table.insert(DB.makes, p.make)
		end
	end
	table.sort(DB.makes)
	table.sort(DB.countries)
end

local byName = {}
for _, p in ipairs(profiles) do
	byName[p[1]] = p
end

local ecus = { "Custom", "DRAG ECU", "SPORT ECU", "SLAMMED ECU", "LUXE ECU", "PERFORMANCE ECU" }
local maps = { {}, { 7500, 4500 }, { 7000, 3200 }, { 6200, 2200 }, { 6000, 1800 }, { 7800, 3900 } }
local radiators = {
	"Toyota",
	"Honda",
	"Caterpillar",
	"Perkins",
	"Kia",
	"Hyundai",
	"Komatsu",
	"Volvo",
	"Mitsubishi",
	"Denso",
}
local coolers = {
	"Mishimoto",
	"SpeedFactory",
	"Plazmaman",
	"Treadstone",
	"Powerhouse Racing",
	"HKS",
	"Garret",
	"Wager Tuning",
	"MAHLE",
	"Valeo",
}
local intakes = {
	"K&N",
	"aFe Power",
	"Injen",
	"AEM",
	"S&B Filters",
	"Mishimoto",
	"BMC",
	"JLT Performance",
	"DEMON_TuNIN",
}
local exhausts = {
	"Borla Exhaust",
	"Magnaflow",
	"Flowmaster",
	"AWE",
	"Valvetronic Designs",
	"Daytona",
	"MBRP",
	"GT",
	"Balochi",
	"Soren Turboei",
	"RANGEROVERI",
}
local brakeBrands = {
	Stock = { "Factory" },
	OEM = { "Toyota Genuine", "Honda Genuine", "Motorcraft" },
	Aftermarket = { "Brembo", "Wilwood", "AP Racing" },
}
-- Illustrative deceleration targets in g, not manufacturer test data.
local brakeG = {
	Factory = 0.82,
	["Toyota Genuine"] = 0.90,
	["Honda Genuine"] = 0.90,
	Motorcraft = 0.92,
	Brembo = 1.15,
	Wilwood = 1.18,
	["AP Racing"] = 1.22,
}
local function axleKey(group, attachment, s)
	if group.Name == "WheelFL" or group.Name == "WheelFR" then
		return "FrontDrop"
	end
	if group.Name == "WheelBL" or group.Name == "WheelBR" then
		return "RearDrop"
	end
	return attachment and s.CFrame:PointToObjectSpace(attachment.WorldPosition).Z < 0 and "FrontDrop"
		or "RearDrop"
end
local turboTypes = {
	Sequential = true,
	["Centrifugal Turbo"] = true,
	Turbo = true,
	["Quad-Turbo"] = true,
	["Twin-Turbo"] = true,
	["Twin-Charged"] = true,
}
local function pressure()
	if turboTypes[tune.Aspiration] then
		return tune.Turbo == "On" and math.min(tune.BoostPSI, tune.Wastegate) or 0
	end
	return (tune.Aspiration == "Supercharged" or tune.Aspiration == "Pro Charged") and 6 or 0
end
local function aspirationChanged()
	set("Turbo", turboTypes[tune.Aspiration] and "On" or "Off")
	if turboTypes[tune.Aspiration] and tune.BoostPSI == 0 then
		set("BoostPSI", 8)
	end
end

-- Configuration
local X = {
	pages = {},
	groups = {},
	slots = {},
	rocket = false,
	speed = 80,
	charge = 1,
	filter = "",
	stock = {},
	holds = {},
	audio = {},
	fx = {},
}
local function ev()
	return tune.Electric
end
local function L(en, per)
	return farsi and per or en
end
do
	local section, group
	local function groupOf(en, per)
		group = { en, per }
		table.insert(X.groups, group)
	end
	local function page(en, per, mode)
		section = { en, per, mode = mode, fields = {} }
		X.pages[en] = section
		table.insert(group, section)
	end
	local function add(k, en, per, d, options, hi, integer)
		if tune[k] == nil then
			tune[k] = d
		end
		local values = typeof(options) == "string" and options:split("|") or options
		table.insert(section.fields, { k, en, per, values, hi, integer })
	end
	local function parts(data)
		for line in data:gmatch("[^\n]+") do
			local w = line:split(":")
			local list = w[4] or "Stock|Sport|Race"
			add(w[1], w[2], w[3], list:split("|")[1], list)
		end
	end
	groupOf("Vehicle", "خودرو")
	page("Overview", "نمای کلی")
	add("WeightKg", "Weight kg • 0 = rig", "وزن؛ صفر = خودکار", 0, 0, 100000, true)
	add("DragArea", "Drag area m²", "سطح مقاومت هوا", 0, 0.25, 1.5)
	add('Arcade','Arcade mode • full auto','حالت آرکید • تمام خودکار',false)
	add('EasyDrift','Easy Drift','دریفت آسان',false)
	add('Assist','Drift assist %','کمک دریفت ٪',80,0,100)
	page("Plugins", "افزونه‌ها")
	
page("Dyno", "داینو")
	add("Slack", "Rope slack (in)", "آزادی طناب (اینچ)", 5, 0, 36)
	page("Steering", "فرمان")
	add("SteerPreset", "Steering preset", "حالت فرمان", "Custom", "Custom|Drift|Arab Drift|Sensitive|Peugeot 206")
	X.steerKeys = {"LockDeg","Sensitivity","TurnRate","ReturnRate","SpeedCut","Counter","Ackermann"}
	X.profiles = {
		Custom={36,1,145,195,65,0,25}, Drift={58,1.18,245,300,30,42,10},
		["Arab Drift"]={64,1.38,330,360,16,24,5}, Sensitive={44,1.7,360,400,54,0,30},
		["Peugeot 206"]={43,1.35,240,285,62,5,38},
	}
	add("LockDeg", "Max steering °", "حداکثر زاویه", 36, 5, 75)
	add("Sensitivity", "Sensitivity ×", "حساسیت", 1, 0.1, 3)
	add("TurnRate", "Turn °/s", "سرعت چرخش", 145, 20, 720)
	add("ReturnRate", "Center °/s", "سرعت بازگشت", 195, 20, 720)
	add("SpeedCut", "High-speed reduction %", "کاهش در سرعت بالا", 65, 0, 95)
	add("Counter", "Countersteer %", "فرمان مخالف", 0, 0, 100)
	add("Ackermann", "Outer angle cut %", "کاهش زاویه بیرونی", 25, 0, 65)
	add("DeadZone", "Stick dead zone %", "ناحیه مرده", 5, 0, 45)
	page("Aerodynamics", "آیرودینامیک")
	add("DragArea", "Drag area m²", "سطح مقاومت هوا", 0, 0, 3)
	add("LiftArea", "Downforce area m²", "سطح نیروی رو به پایین", 0.45, 0, 6)
	add("Balance", "Front aero bias %", "سهم محور جلو", 45, 0, 100)
	add("AirBrake", "Air brake m²", "ترمز هوایی", 0, 0, 4)
	page("Launch", "شروع حرکت")
	add("Wheelies", "RWD wheelies", "تک‌چرخ محور عقب")
	add("Pitch", "Lift angle °", "زاویه بلند شدن", 18, 5, 35)
	add("LiftNm", "Wheel torque Nm", "گشتاور چرخ", 6500, 1000, 50000)
	add("Settle", "Throttle settle (s)", "زمان فرود با گاز", 4, 1, 12)
	page("Telemetry", "تله‌متری")
	page("Dynamics", "دینامیک")
	add("ThermalGrip", "Temperature & load grip", "اثر دما و بار روی چسبندگی", false)
	add("Alignment", "Speed-sensitive return %", "بازگشت فرمان با سرعت ٪", 25, 0, 100)
 add('PedalMap','Pedal curve','منحنی پدال','Linear','Linear|Progressive|Sharp')
 add('Response','Throttle response %','پاسخ گاز ٪',100,40,200,true)
 add('AdaptiveTC','Adaptive TCS','کنترل کشش تطبیقی',true)
 add('SlipTarget','TCS slip target %','لغزش هدف ٪',14,4,35,true)
 add('TCGain','TCS strength %','شدت کنترل کشش ٪',100,25,200,true)
 add('BrakeBias','Front braking %','سهم ترمز جلو ٪',55,30,80,true)
 add('LockSlip','ABS slip threshold %','آستانه لغزش ترمز ٪',19,8,35,true)
	page("Immersion", "جلوه‌ها")
	add("SmokeFX", "Slip smoke", "دود لاستیک", true)
	add("GlowFX", "Brake heat glow", "درخشش ترمز داغ", true)
	add('Vision','Velocity 3D','حس سرعت سه‌بعدی','Sport','Off|Tour|Sport|Attack')
 add('FOVRange','FOV expansion °','افزایش زاویه دید',34,0,48,true)
 add('MotionFX','Acceleration FOV %','تغییر میدان دید با شتاب ٪',65,0,100,true)
 add('BodyMotion','Lean & shift kick %','حرکت دوربین در پیچ و تعویض ٪',60,0,100,true)
 add('FXStart','Streak onset km/h','شروع خطوط سرعت',65,25,220,true)
 add('Streaks','3D streaks %','خطوط سه‌بعدی ٪',75,0,100,true)
 add('FlatLines','Track HUD streaks','خطوط سرعت روی نمایشگر',false)
	add("LiteFX", "Lite • no wheel FX", "سبک • بدون جلوه چرخ", false)
	page("Diagnostics", "عیب‌یابی")
	page("Engine swap", "تعویض موتور")
	page("Electric", "موتور برقی", "ev")
	add("KW", "Motor power kW", "توان موتور (کیلووات)", 150, 1, 3000)
	add("TorqueNm", "Torque Nm", "گشتاور", 0, 1, 10000)
	add("Motors", "Motors", "تعداد موتورها", 1, 1, 4, true)
	add("Capacity", "Battery kWh", "ظرفیت باتری", 60, 1, 300)
	add("Regen", "Regeneration %", "بازیابی انرژی", 40, 0, 100)
	add("Reduction", "Reduction ratio", "ضریب کاهنده", 9, 2, 20)
	page("Internals", "اجزای موتور", "ice")
	add("Horsepower", "Base hp", "توان پایه", 0, 1, 1000000, true)
	add("TorqueNm", "Peak Nm • 0 = auto", "گشتاور؛ صفر = خودکار", 0, 0, 2000000)
	add("PowerStage", "Power package", "بسته قدرت", nil, "Street|Sport|Race")
	add("Cylinders", "Cylinders", "تعداد سیلندر", nil, 1, 32, true)
	add("Shape", "Layout", "آرایش سیلندر", nil, "Inline|V|W|F")
	add("Liters", "Displacement L", "حجم موتور (لیتر)", nil, 0.1, 32)
	add("Bore", "Bore mm", "قطر سیلندر", 86, 30, 200)
	add("Stroke", "Stroke mm", "کورس پیستون", 86, 25, 250)
	add("Compression", "Compression ratio", "نسبت تراکم", 10, 5, 25)
	parts([[Pistons:Pistons:پیستون:Cast|Forged|Billet
Rods:Connecting rods:شاتون
Crank:Crankshaft:میل‌لنگ
Camshafts:Camshafts:میل‌سوپاپ:Street|Sport|Race
Heads:Cylinder heads:سرسیلندر
Valves:Valves:سوپاپ‌ها
ValveSprings:Valve springs:فنر سوپاپ
Block:Engine block:بلوک موتور
Flywheel:Flywheel:فلایویل
OilCooler:Oil cooler:خنک‌کن روغن:Off|On]])
	add("Radiator", "Radiator", "رادیاتور", nil, radiators)
	add("RevLimit", "RPM limiter", "محدودکننده دور", nil, 1200, 25000, true)
	add("Idle", "Idle RPM", "دور آرام", 850, 300, 3000, true)
	page("Fuel & ECU", "سوخت و جرقه", "ice")
	parts([[Injectors:Injectors:انژکتور
Pump:Fuel pump:پمپ بنزین
Fuel:Fuel type:نوع سوخت:Petrol|Premium|E85|Diesel|CNG|Hybrid
Plugs:Spark plugs:شمع‌ها
AntiLag:Anti-lag:ضد تأخیر:Off|On]])
	add("FuelBar", "Fuel pressure bar", "فشار سوخت", 3, 1, 10)
	add("AFR", "Air / fuel ratio", "نسبت هوا به سوخت", 14.7, 6, 25)
	add("Timing", "Ignition advance °", "آوانس جرقه", 10, -10, 45)
	add("ECUPreset", "ECU mapping", "برنامه کامپیوتر", nil, ecus)
	add("LaunchRPM", "Launch RPM • 0 = off", "دور شروع حرکت", nil, 0, 15000, true)
	page("Intake & exhaust", "هوا و اگزوز", "ice")
	parts([[Headers:Headers:هدرز
Manifold:Intake manifold:منیفولد ورودی
Throttle:Throttle body:دریچه گاز
ITB:Individual throttles:دریچه مستقل:Off|On
ExManifold:Exhaust manifold:منیفولد خروجی
Cat:Catalyst:کاتالیزور:Stock|Sport|Race
Muffler:Muffler:منبع اگزوز
Straight:Straight pipe:لوله مستقیم:Off|On]])
	add("Diameter", "Pipe diameter mm", "قطر لوله", 60, 25, 150)
	add("Intake", "Air filter", "فیلتر هوا", nil, intakes)
	add("Exhaust", "Exhaust system", "سیستم اگزوز", nil, exhausts)
	page("Induction", "پرخوران", "ice")
	add(
		"Aspiration",
		"Induction",
		"نوع تنفس",
		nil,
		"N/A Naturally Aspirated|Turbo|Twin-Turbo|Sequential|Supercharged|Twin-Charged|Quad-Turbo|Centrifugal Turbo|Pro Charged"
	)
	add("Turbo", "Turbo enabled", "توربو", nil, "Off|On")
	add("BoostPSI", "Boost psi", "فشار بوست", nil, 0, 80)
	add("TurboSize", "Turbo mm", "اندازه توربو", 60, 25, 130)
	add("Spool", "Spool speed ×", "سرعت دورگیری", 1, 0.1, 6)
	add("Wastegate", "Wastegate psi", "فشار وست‌گیت", 80, 0, 80)
	add("Intercooler", "Intercooler", "اینترکولر", nil, coolers)
	add("BOV", "Blow-off valve", "شیر تخلیه", "Stock", "Stock|Sport|Race")
	groupOf("Performance", "عملکرد")
	page("Transmission", "گیربکس", "ice")
	add('Arcade','Arcade mode • full auto','حالت آرکید • تمام خودکار')
	add('RedlineShift','Redline Shifting','تعویض در ردلاین',false)
 add('CornerHold','Corner hold • G ×100','حفظ دنده در پیچ • جی ×۱۰۰',55,20,200,true)
	add("Strategy", "Automatic strategy", "برنامه تعویض خودکار", "Sport", "Economy|Sport|Race")
	add("Blip", "Downshift rev match", "هماهنگی دور در معکوس", true)
	add("Shifting", "Automatic • off = manual", "خودکار • خاموش = دستی")
	add("Clutch", "Clutch", "کلاچ", "Stock", "Stock|Sport|Race")
	add("ShiftMs", "Shift ms", "زمان تعویض", nil, 30, 1200, true)
	add("FinalDrive", "Final drive", "ضریب نهایی", nil, 1, 8)
	add("GearCount","Forward gears","تعداد دنده",6,6,10,true)
	for i, v in ipairs({ 3.54, 2.13, 1.48, 1.12, 0.89, 0.72,.65,.59,.53,.48 }) do
		add("Gear" .. i, "Gear " .. i, "دنده " .. i, v, 0.15, 8)
	end
	page("Differential", "دیفرانسیل")
	add(
		"Diff",
		"Differential",
		"نوع دیفرانسیل",
		"Open",
		"Open|Limited-slip|Welded|Locking|Electronic"
	)
	add("Preload", "Preload %", "پیش‌بار", 10, 0, 100)
	add("AccelLock", "Acceleration lock %", "قفل شتاب", 60, 0, 100)
	add("DecelLock", "Deceleration lock %", "قفل کاهش سرعت", 35, 0, 100)
	page("Drivetrain", "انتقال قدرت")
	add("Drivetrain", "Driven axles", "محور محرک", nil, "FWD|RWD|AWD|4WD")
	add("FrontShare", "AWD front torque %", "سهم گشتاور جلو", 50, 0, 100)
	add("Driveshaft", "Driveshaft", "میل گاردان", "Stock", "Stock|Sport|Race")
	add("TCS", "Traction control", "کنترل کشش")
	page("Suspension", "تعلیق")
	X.springProfiles={Stock={1,1,1,1},Soft={.73,.73,.86,.86},Stiff={1.42,1.42,1.07,1.07},Drift={1.17,1.36,1.08,1.02},Coilovers={1.58,1.48,1.21,1.19}}
	add('Springs','Spring package','نوع فنر','Stock','Stock|Soft|Stiff|Drift|Coilovers')
	add("SpringRate", "Spring stiffness ×", "سفتی فنر", nil, 0.5, 3)
	add("Damper", "Damper ×", "کمک‌فنر", nil, 0.5, 3)
 add('ActiveDamping','Adaptive damping','میرایی تطبیقی',false)
	page("Wheels & tires", "چرخ و لاستیک")
	page("Brakes", "ترمز")
	add("BrakeType", "Brake package", "بسته ترمز", nil, "Stock|OEM|Aftermarket")
	add("BrakeBrand", "Brake brand", "برند ترمز", nil, brakeBrands.Stock)
	add("ABS", "ABS", "ضد قفل")
	add("Brake Fade", "Brake fade", "افت ترمز")
	groupOf("Personalize", "شخصی‌سازی")
	page("Appearance", "ظاهر")
	page("Sound", "صدا")
	add('Voice','Engine voice','صدای موتور','Auto','Auto|V4|V6|V8|V10|V12|V16|W16|W10|Rivian|Diesel|Petrol')
	add('PipeLayer','Exhaust layer','لایه صدای اگزوز',true)
	add('BankVolume','Custom volume %','بلندی صدای سفارشی ٪',65,0,100)
	add("Mixer", "RPM / load mixer", "میکس با دور و بار موتور", true)
	add("Cabin", "Cockpit attenuation %", "کاهش صدا داخل کابین ٪", 30, 0, 90)
	add("CustomLoop","Custom cylinder audio","صدای سفارشی سیلندر",false)
	
add("Sound", "Sound profile", "پروفایل صدا", "Stock", "Stock|Deep|Race|Quiet")
	add("Pops", "Pops & bangs", "پاپ و بنگ", "Off", "Off|On")
	add("PopVolume", "Backfire volume %", "بلندی صدای پاپ ٪", 45, 0, 100)
	add("TailMode", "Exhaust tips", "خروجی اگزوز", "Auto", "Auto|Single|Dual|Audio only")
	add("TailWidth", "Dual spacing • % of mesh", "فاصله دو خروجی ٪ عرض قطعه", 84, 10, 100)
	page("Presets", "پیش‌تنظیم‌ها")
	page("Layout", "داشبورد")
	page("Settings", "تنظیمات")
	add('Racing','Racing feel','رانندگی مسابقه‌ای',false)
	add('TrackFX','Track HUD & speed effects','داشبورد و جلوه‌های سرعت',false)
	add('AirDrop','Parking Air drop %','کاهش ارتفاع پارک ٪',6,0,30)
	add("AutoHUD", "Automatic HUD", "داشبورد خودکار")
	add("Speedometers", "Speedometers", "سرعت‌سنج")
	add("Speed FOV", "Speed FOV", "زاویه دید سرعت")
	add("Stalling", "Stalling", "خاموش شدن موتور")
	add("Shifting", "Automatic • off = manual", "خودکار • خاموش = دستی")
	add("Wheelies", "RWD wheelies", "تک‌چرخ محور عقب")
	tune.Electric = false
	for k, v in pairs(tune) do
		set(k, v)
	end
	set("BoxName","Stock"); set("Hyper",false)
	
X.stock = table.clone(tune)
	for _, pair in
		ipairs(
			("Stock:کارخانه Sport:اسپرت Race:مسابقه Street:خیابانی Cast:ریخته‌گری Forged:فورج Billet:یکپارچه Petrol:بنزین Diesel:دیزل Hybrid:هیبرید Premium:سوپر Open:باز Welded:جوشی Locking:قفل‌شونده Electronic:الکترونیکی Limited-slip:لغزش‌محدود Deep:بم Quiet:آرام Sequential:ترتیبی On:روشن Off:خاموش Inline:خطی Factory:کارخانه All:همه"):split(
				" "
			)
		)
	do
		local a = pair:split(":")
		fa[a[1]] = a[2]
	end
	fa["N/A Naturally Aspirated"] = "تنفس طبیعی"
	fa["Twin-Turbo"] = "توربوی دوقلو"
	fa["Twin-Charged"] = "دوگانه"
	fa["Turbo"] = "توربو"
	fa.Soft,fa.Stiff,fa.Drift,fa.Coilovers='نرم','سفت','دریفت','کویل‌اور'
	fa["Supercharged"] = "سوپرشارژ"
end
function X.stage(v)
	return v == "Race" and 2 or v == "Sport" and 1 or 0
end
function X.gain()
	local n = 0
	for _, k in ipairs({
		"Rods",
		"Crank",
		"Heads",
		"Valves",
		"ValveSprings",
		"Block",
		"Injectors",
		"Pump",
		"Plugs",
		"Headers",
		"Manifold",
		"Throttle",
		"ExManifold",
		"Cat",
		"Muffler",
	}) do
		n += X.stage(tune[k])
	end
	local fuel = ({ Petrol = 14.7, Premium = 14.7, E85 = 9.8, CNG = 17.2, Diesel = 18, Hybrid = 14.7 })[tune.Fuel]
	return (1 + n * 0.007 + (tune.ITB == "On" and 0.028 or 0) + (tune.Straight == "On" and 0.02 or 0))
		* math.clamp(
			1
				+ (tune.Compression - 10) * 0.012
				+ (tune.Timing - 10) * 0.002
				+ (tune.FuelBar - 3) * 0.006
				+ (tune.Diameter - 60) * 0.0006
				- math.abs(tune.AFR - fuel) * 0.024,
			0.6,
			1.22
		)
end
function X.geometry()
	set("Stroke", math.round(4e6 * tune.Liters / (math.pi * tune.Bore ^ 2 * tune.Cylinders) * 100) / 100)
end
-- MY25 EPA test-car applications. Gear count, transmission code, axle and N/V from EPA.
-- Intermediate steps are simulation templates, not manufacturer gearsets.
X.pack={soft=false,camber=false,fish=false,xyz=false,air=false}
X.boxPage=1
X.boxes={
{"Acura INTEGRA","M",6,3.84,38.6},
{"Acura MDX AWD","SA",10,4.17,25.1},
{"Acura MDX AWD Type-S","SA",10,4.17,25.5},
{"Acura RDX AWD","SA",10,4.17,24.8},
{"Alfa Romeo Giulia","A",8,3.15,26.9},
{"Aston Martin DB12 V8","A",8,3.08,24.8},
{"Aston Martin DBX 707","A",9,3.27,22},
{"Aston Martin Vanquish","A",8,2.93,22.6},
{"Aston Martin Vantage","A",8,3.08,24.8},
{"Audi Q3 quattro","SA",8,3.33,26.7},
{"Audi Q5 Sportback TFSI quattro","AMS",7,5.3,26.4},
{"Audi RS 5 Sportback","SA",8,3.2,26},
{"Audi RS 6 Avant","SA",8,3.2,25},
{"Audi SQ7","SA",8,3.2,24},
{"BMW 840i Convertible","SA",8,2.92,23.6},
{"BMW M2 Coupe","M",6,3.46,37.9},
{"BMW M240i Coupe","SA",8,2.81,24},
{"BMW M4 CS Coupe","SA",8,3.15,26.1},
{"BMW X1 M35i","AMS",7,3.94,27},
{"BMW X3 xDrive30i","SA",8,3.38,26.2},
{"Bentley Bentayga","A",8,3.21,23.1},
{"Bentley Flying Spur","AMS",8,3.14,19.2},
{"Bugatti Bugatti Pur Sport","AMS",7,2.58,29.2},
{"Buick ENCORE GX AWD","A",9,3.17,24.6},
{"Buick ENVISION AWD","SA",9,3.47,26},
{"Cadillac CT4","SA",8,2.85,25.7},
{"Cadillac CT5","SA",10,2.85,23.7},
{"Cadillac CT5 V","M",6,3.73,26.2},
{"Cadillac ESCALADE V AWD","SA",10,3.23,21.7},
{"Cadillac XT4 AWD","SA",9,3.47,26},
{"Cadillac XT5 AWD","SA",9,3.49,24.8},
{"Chevrolet COLORADO 2WD","A",8,3.42,25.6},
{"Chevrolet CORVETTE","SA",8,5.17,22},
{"Chevrolet CORVETTE Z06","SA",8,5.56,22.9},
{"Chevrolet CORVETTE ZR1","SA",8,5.56,22.8},
{"Chevrolet SILVERADO 2WD","A",10,3.23,21.6},
{"Chevrolet SILVERADO 4WD","A",10,3.23,21.6},
{"Chrysler Pacifica","A",9,1.56,18.8},
{"Czinger 21C","A",7,3.32,3.3},
{"Dodge Durango AWD","A",8,3.09,23.7},
{"Dodge Durango SRT AWD","A",8,3.7,28.3},
{"Dodge Hornet AWD","A",9,1.79,22.6},
{"Dodge Hornet PHEV AWD","A",6,2.59,32.7},
{"Ferrari 12Cilindri Spider","AM",8,3.07,33.8},
{"Ferrari 296 GTB","AMS",8,4.51,25.9},
{"Ferrari Daytona SP3","AM",7,4.38,36},
{"Ferrari SF90 Spider","AM",8,4.51,27},
{"Ford Bronco","SA",10,3.73,25.7},
{"Ford Explorer AWD","SA",10,3.58,25.5},
{"Ford F150 PICKUP 2WD","SA",10,3.15,21.1},
{"Ford F150 Raptor","SA",10,4.1,26.4},
{"Ford F150 Raptor R","SA",10,4.1,24.6},
{"Ford MUSTANG","A",10,3.15,25.7},
{"GMC ACADIA AWD","A",8,3.49,23.6},
{"GMC CANYON 4WD MUD TERRAIN TIRES","A",8,3.42,25.6},
{"GMC SIERRA 2WD","A",10,3.23,21.7},
{"GMC SIERRA 4WD","A",10,3.23,21.7},
{"GMC TERRAIN FWD","A",8,3.47,25.7},
{"Genesis G70","SA",8,3.54,26.5},
{"Genesis G80","SA",8,3.54,24.5},
{"Genesis G90","SA",8,3.72,25.1},
{"Genesis GV80","SA",8,3.91,25.1},
{"Honda CIVIC 4DR","M",6,4.35,40.7},
{"Honda CIVIC 5Dr","M",6,3.84,38.6},
{"Honda ODYSSEY FWD","SA",10,3.61,22.5},
{"Honda Pilot AWD","SA",10,4.17,29.7},
{"Hyundai Elantra Hybrid","AMS",6,3.23,34.5},
{"Hyundai Elantra N","AMS",8,2.71,25.5},
{"Hyundai Kona","SA",8,3.51,28.2},
{"Hyundai Palisade","SA",8,3.65,27.6},
{"Hyundai Santa Fe","AMS",8,3.32,25.8},
{"Hyundai Sonata","SA",8,3.51,29.5},
{"INEOS Automotive Ltd Grenadier Fieldmaster","SA",8,4.1,28.4},
{"Infiniti QX80 2WD LUXE","SA",9,3.36,21.1},
{"Jaguar F-PACE","SA",8,3.73,28.7},
{"Jaguar F-PACE SVR","SA",8,3.23,24.6},
{"Jeep Compass 4X4","A",8,2.37,30},
{"Jeep Gladiator Pickup 4x4","A",8,3.73,27.7},
{"Jeep Grand Cherokee 4xe","A",8,3.7,28.3},
{"Jeep Grand Cherokee L 4X2","A",8,3.45,26.4},
{"Jeep Grand Wagoneer 4x4","A",8,3.92,28},
{"Jeep Wagoneer 4x2","A",8,3.55,26},
{"Kia Carnival Hybrid","AMS",6,3.65,33.4},
{"Kia K4","SA",8,3.37,29.2},
{"Kia Sorento","AMS",8,3.32,26},
{"Kia Sportage","SA",8,3.65,27.4},
{"Kia Telluride","SA",8,3.65,28.1},
{"Lamborghini Revuelto","AMS",8,2.55,29.6},
{"Lamborghini URUS SE","AMS",8,2.95,21.6},
{"Land Rover Defender 110","SA",8,4.1,29.5},
{"Land Rover Defender 110 MHEV","SA",8,3.55,24.5},
{"Land Rover Defender 130","SA",8,3.55,25.8},
{"Land Rover Defender 130 P300 MHEV","SA",8,3.55,24.5},
{"Land Rover Discovery Sport","SA",9,4.54,26},
{"Land Rover Range Rover","SA",8,3.31,22.9},
{"Lexus IS 300","A",8,3.13,28.1},
{"Lexus LC 500","A",10,2.94,21.3},
{"Lexus LS 500","A",10,2.76,20.1},
{"Lexus NX 350 AWD","A",8,3.33,26.7},
{"Lexus RC F","A",8,3.13,27.9},
{"Lincoln AVIATOR AWD","SA",10,3.58,25.8},
{"Lincoln CORSAIR AWD","A",8,3.81,28.5},
{"Lotus Emira","SA",6,3.69,28.5},
{"Maserati Grancabrio Trofeo","A",8,3.09,23.8},
{"Maserati Granturismo Modena","A",8,3.09,23.8},
{"Maserati Grecale Modena","A",8,3.27,25},
{"Maserati Grecale Trofeo","A",8,3.7,27.3},
{"Maserati MC20","SA",8,5.17,20.2},
{"Mazda CX-30","A",6,3.84,29.3},
{"Mazda CX-5","A",6,4.62,33.3},
{"Mazda CX-90","A",8,3.69,26.3},
{"Mazda MX-5","A",6,3.58,29.8},
{"Mercedes-Benz AMG C 63 S E PERFORMANCE","A",9,3.27,24.6},
{"Mercedes-Benz AMG CLE 53 4MATIC+ (convertible)","A",9,3.27,25.2},
{"Mercedes-Benz AMG GLE 63 S 4MATIC+","A",9,3.45,23.2},
{"Mercedes-Benz C 300","A",9,2.65,21.3},
{"Mercedes-Benz S 580 e 4MATIC","A",9,2.65,19.7},
{"Mini Cooper Convertible","AMS",7,3.47,26.7},
{"Mini Cooper S Convertible","AMS",7,3.47,26.7},
{"Mini JCW Convertible","AMS",7,3.68,28.3},
{"Mini JCW Countryman ALL4","AMS",7,3.94,32.3},
{"Nissan ARMADA 2WD PLATINUM RESERVE","SA",9,3.36,21.1},
{"Nissan FRONTIER 2WD S","SA",9,3.69,25.2},
{"Nissan PATHFINDER 2WD SV","SA",9,4.33,24},
{"Nissan Z BASE","M",6,3.54,36.6},
{"Nissan Z NISMO","SA",9,3.13,24},
{"Pagani SpA Utopia","AMS",7,1.91,16},
{"Porsche 718 Cayman GTS 4.0","M",6,3.89,40.1},
{"Porsche Boxster","M",6,3.89,35.9},
{"Porsche Boxster S","M",6,3.89,40.1},
{"Porsche Cayenne S","SA",8,3.21,23},
{"Porsche Panamera","AMS",8,3.36,21.9},
{"RAM 1500 4X2","A",8,3.21,23.5},
{"RAM 1500 RHO 4x4","A",8,3.92,26.2},
{"Range Rover Evoque","SA",9,4.54,26},
{"Rolls Royce Black Badge Cullinan","SA",8,2.81,20.1},
{"Subaru BRZ","SA",6,3.91,31.8},
{"Toyota 4RUNNER 2WD","A",8,3.58,25.6},
{"Toyota CAMRY AWD LE/SE","A",8,3.18,28.1},
{"Toyota GR COROLLA","M",6,3.45,42.4},
{"Toyota HIGHLANDER","A",8,3.33,26.3},
{"Toyota TACOMA 4WD","M",6,4.3,30.9},
{"Volkswagen Atlas Cross Sport","SA",8,3.51,26.3},
{"Volkswagen Atlas Peak Edition","SA",8,3.53,26.6},
{"Volkswagen GLI","M",6,2.62,30.9},
{"Volkswagen Golf R","AMS",7,4.47,28.8},
{"Volkswagen Tiguan","SA",8,3.65,28.7},
{"Volvo S60 B5","SA",8,3.08,26.7},
{"Volvo S60 T8 AWD Recharge Extended Range","SA",8,3.08,27.2},
{"Volvo S90 B6 AWD","SA",8,3.2,27.1},

}
do
 local templates={
 [6]={3.54,2.13,1.48,1.12,.89,.72},[7]={4.38,2.86,1.92,1.37,1,.82,.73},
 [8]={4.71,3.14,2.11,1.67,1.29,1,.84,.67},[9]={4.71,2.84,1.91,1.38,1,.81,.70,.58,.48},
 [10]={4.70,2.99,2.15,1.77,1.52,1.28,1,.85,.69,.64}}
 function X.applyBox(b)
  local n,axle=b[3],b[4]
  set('GearCount',n); set('FinalDrive',axle); set('BoxName',b[1]); set('Arcade',false)
  set('Shifting',b[2]~='M'); set('ShiftMs',b[2]=='M' and 270 or b[2]=='AMS' and 85 or 165)
  local curve=templates[n]
  -- N/V = engine rpm at one mph; approximate 0.34 m loaded tire radius.
  local top=b[5]>0 and math.clamp(b[5]*.34*2*math.pi/(.44704*60*axle),.42,1) or curve[n]
  for i,v in ipairs(curve) do set('Gear'..i,v*(top/curve[n])^((i-1)/(n-1))) end
 end
 function X.togglePlugin(k)
  local f=X.pack; f[k]=not f[k]
  if k=='fish' then DB.query,DB.only,DB.page,DB.make,DB.country='',false,1,'All','All'
  elseif k=='xyz' then
   if f.xyz then
    local t=table.clone(X.stock)
    t.EnginePreset='XYZ • Tier 10';t.Hyper=true;t.Horsepower=9000;t.TorqueNm=8000;t.RevLimit=12000
    for _,key in ipairs({'Rods','Crank','Camshafts','Heads','Valves','ValveSprings','Block','Flywheel','Injectors','Pump','Plugs','Headers','Manifold','Throttle','ExManifold','Cat','Muffler','BOV','Clutch','Driveshaft'}) do t[key]='Race' end
    t.Pistons,t.OilCooler,t.LaunchRPM,t.Diff='Billet','On',7200,'Electronic'
    t.Intake,t.Exhaust,t.Radiator,t.Intercooler=intakes[#intakes],exhausts[#exhausts],radiators[#radiators],coolers[#coolers]
    t.Springs,t.Grip,t.ABS='Coilovers',160,true
    t.Drivetrain='AWD';t.TCS=false;t.FinalDrive=1;t.Gear6=.25;t.ShiftMs=30;t.Arcade=true;t.Strategy='Race'
    X.slots[5]=t
   else X.slots[5]=nil;set('Hyper',false) end
  end
 end
end
function X.pluginsPage()
 for _,v in ipairs({{'soft','Dynamic Soft Suspension','تعلیق فوق نرم پویا'}, {'camber','Working Camber+','تثبیت کمبر پلاس'}, {'fish','Fishdih Engines & Gearboxes','موتور و گیربکس فیش‌دیه'}, {'xyz','XYZ Slots','جایگاه‌های XYZ'}, {'air','Parking Air','تعلیق بادی پارک'}}) do
  local k=v[1];local on=X.pack[k]
  action((on and 'ON   /   ' or 'OFF   /   ')..L(v[2],v[3]),on and orange or gray,function() X.togglePlugin(k);draw(true) end)
 end
 if X.pack.xyz then
  label(L('Presets → Load 5 • 60 mph / 0.2 s and 1000 mph / 23 s targets. Closed test track only.', 'پیش‌تنظیم ۵ • هدف: ۶۰ مایل در ۰٫۲ و هزار در ۲۳ ثانیه؛ فقط در پیست بسته.'),62)
  if tune.Hyper then action(L('Stop XYZ assist','قطع شتاب XYZ'),gray,function()set('Hyper',false);draw(true)end) end
 end
 if X.pack.air then label(L('Automatic: stop, hold P and shift [ to Park. S + O to raise and restart.', 'خودکار: توقف، نگه داشتن P و تعویض با [ به پارک. برای روشن کردن S و O را نگه دارید.'),60) end
 if not X.pack.fish then return end
 label(L('Engine swap: search Fishdih • 80 engines. Below: 150 EPA applications. Individual ratios estimated.', 'در بخش موتور Fishdih را جستجو کنید • ۸۰ موتور و ۱۵۰ مدل گیربکس با ضرایب تقریبی.'),64)
 local page=X.boxPage
 action(('◀    %d / 15'):format(page),gray,function() X.boxPage=(page-2)%15+1;draw(true) end)
 action(('%d / 15    ▶'):format(page),gray,function() X.boxPage=page%15+1;draw(true) end)
 for i=page*10-9,page*10 do
  local b=X.boxes[i]
  action(('%s • %s%d / %.2f'):format(b[1],b[2],b[3],b[4]),tune.BoxName==b[1] and orange or gray,function() X.applyBox(b);draw(true) end)
 end
end

function X.select(p)
 set("Hyper",false)
	local electric = p.kw ~= nil
	-- Reset only engine-specific modifications so swapping does not carry over an old build.
	for _, page in pairs(X.pages) do
		if page.mode == "ice" or page.mode == "ev" then
			if page[1] ~= "Transmission" then
				for _, field in ipairs(page.fields) do
					set(field[1], X.stock[field[1]])
				end
			end
		end
	end
	set("Electric", electric)
	set("EnginePreset", p[1])
	set("TorqueNm", p[7])
	set("Horsepower", p[6])
	set("BoostPSI", 0)
	set("Aspiration", p[5] or X.stock.Aspiration)
	aspirationChanged()
	if electric then
		set("KW", p.kw)
		set("Motors", p.motors)
		set("Capacity", p.battery)
		set("Drivetrain", p.motors > 1 and "AWD" or "FWD")
		set("FrontShare", p.motors == 3 and 33.33 or 50)
		X.charge = 1
	else
		set("Fuel", p.fuel)
		set("AFR", ({ Diesel = 18, CNG = 17.2 })[p.fuel] or 14.7)
		set("Cylinders", p[2])
		set("Liters", p[3])
		set("Shape", p[4])
		set("Bore", math.round((4e6 * p[3] / (math.pi * p[2])) ^ (1 / 3) * 10) / 10)
		X.geometry()
	end
	X.filter = ""
	current = "Overview"
	draw(false)
end

local heat = 0 -- normalized simulated heat load, not a manufacturer temperature
local function grade(list, value)
	return ((table.find(list, value) or 1) - 1) / math.max(1, #list - 1)
end
local function rating(psi)
	if ev() then
		return tune.KW / 0.7457, tune.TorqueNm
	end
	-- Each named preset starts at its stated displacement. Part bonuses are game balance.
	local spec = byName[tune.EnginePreset] or {}
	local liters = spec[3] or 2
	local flow = 1 + 0.025 * grade(exhausts, tune.Exhaust) + 0.018 * grade(intakes, tune.Intake)
	local gain = X.gain()
		* (tune.Liters / liters) ^ 0.8
		* flow
		* (1 + (psi / 14.7) * (0.70 + 0.055 * grade(coolers, tune.Intercooler)))
	gain *= ({ Cast = 1, Forged = 1.015, Billet = 1.03 })[tune.Pistons] or 1
	if tune.Intake == "DEMON_TuNIN" then
		gain *= (tune.EnginePreset == "PEUGEOT 206 ENGINE" and 1.12 or 1.06)
	end
	local factoryPsi = turboTypes[spec[5]] and 8 or spec[5] == "Supercharged" and 6 or 0
	gain = gain / (1 + 0.70 * factoryPsi / 14.7) -- preset ratings already include factory boost
	gain *= ({ Street = 1, Sport = 1.35, Race = 1.85 })[tune.PowerStage]
	local hp = math.min(1000000, tune.Horsepower * gain)
	local baseNm = tune.TorqueNm > 0 and tune.TorqueNm
		or tune.Horsepower * 7121 / ((ev() and 18000 or math.max(1200, tune.RevLimit)) * 0.84) * 1.10
	return hp, baseNm * gain
end

-- Interface
local totalLabel, dash, speedLabel, revBar, connectionLabel
local slider, dragInput, dragKey
local cockpit = make("ScreenGui", gui.Parent, {
	Name = "STG Extras Driver Instruments",
	Enabled = false,
	ResetOnSpawn = false,
	DisplayOrder = 35,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
kernel.defer(function() cockpit:Destroy() end)
local gauges = { leds = {}, dials = {} }

local ranges = {
	FrontGrip = { 0.1, 1.5, 0.1, "Front grip", "×" },
	RearGrip = { 0.1, 1.5, 0.1, "Back grip", "×" },
	FrontCamber = { -15, 15, 1, "Front camber", "°" },
	RearCamber = { -15, 15, 1, "Back camber", "°" },
	FrontOffset = { -1, 1, 0.05, "Front offset", " studs" },
	RearOffset = { -1, 1, 0.05, "Back offset", " studs" },
}
local function paintHeight(bar, key, v)
	local r = ranges[key]
	local x = r and (v - r[1]) / (r[2] - r[1]) or key == "Grip" and (v - 50) / 150 or 0.5 + v / 200
	local origin = r and ((key:find("Grip") and 1 or 0) - r[1]) / (r[2] - r[1]) or key == "Grip" and 0 or 0.5
	bar.Track.Fill.Position = UDim2.fromScale(math.min(origin, x), 0)
	bar.Track.Fill.Size = UDim2.fromScale(math.abs(x - origin), 1)
	bar.Track.Knob.Position = UDim2.fromScale(x, 0.5)
	if r then
		bar.Caption.Text = tr(r[4]) .. "   /   " .. string.format("%.2g", v) .. r[5]
		return
	end
	if key == "Grip" then
		bar.Caption.Text = tr("Tire grip") .. "   /   " .. v .. "%"
		return
	end
	bar.Caption.Text = tr(
		(key == "FrontDrop" and "FRONT" or "REAR")
			.. "   /   "
			.. (
				v == 0 and "STOCK" or ("%s %d%%"):format(v > 0 and "RAISE" or "DROP", math.round(math.abs(v)))
			)
	)
end
local function slide(x)
	if not slider or not slider.Parent then
		return
	end
	local x01 =
		math.clamp((x - slider.Track.AbsolutePosition.X) / math.max(1, slider.Track.AbsoluteSize.X), 0, 1)
	local r = ranges[dragKey]
	local v = r and math.clamp(math.round((r[1] + x01 * (r[2] - r[1])) / r[3]) * r[3], r[1], r[2])
		or dragKey == "Grip" and math.round(50 + 150 * x01)
		or math.round(200 * x01 - 100)
	if not r and math.abs(v) <= 2 then
		v = 0
	end
	set(dragKey, v)
	paintHeight(slider, dragKey, v)
end
listen(UIS.InputChanged, function(i)
	if
		dragInput
		and (
			i == dragInput
			or (
				dragInput.UserInputType == Enum.UserInputType.MouseButton1
				and i.UserInputType == Enum.UserInputType.MouseMovement
			)
		)
	then
		slide(i.Position.X)
	end
end)
listen(UIS.InputEnded, function(i)
	if i == dragInput then
		dragInput = nil
		scroll.ScrollingEnabled = true
	end
end)
local function heightSlider(key, title)
	local bar = row()
	bar.Active = true
	local track = panel(bar, gray, UDim2.new(1, -24, 0, 3))
	track.Name = "Track"
	track.Position = UDim2.new(0, 12, 1, -9)
	panel(track, red, UDim2.new()).Name = "Fill"
	local knob = panel(track, rgb(235, 240, 246), UDim2.fromOffset(10, 10))
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	local l = text("TextLabel", bar, "", UDim2.new(1, 0, 0, 27))
	l.Name = "Caption"
	l.ZIndex = 2
	paintHeight(bar, key, tune[key])
	bar.InputBegan:Connect(function(i)
		if
			not dragInput
			and (
				i.UserInputType == Enum.UserInputType.Touch
				or i.UserInputType == Enum.UserInputType.MouseButton1
			)
		then
			slider = bar
			dragKey = key
			dragInput = i
			scroll.ScrollingEnabled = false
			slide(i.Position.X)
		end
	end)
end
do
	local side = make("ScrollingFrame", tabs, {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(4, 52),
		Size = UDim2.new(1, -8, 1, -104),
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = red,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	})
	make("UIListLayout", side, { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder })
	local search = text("TextBox", tabs, "", UDim2.new(1, -12, 0, 39))
	search.Position = UDim2.fromOffset(6, 6)
	search.ClearTextOnFocus = false
	local lang = btn(tabs, "", UDim2.new(1, -12, 0, 38), orange, function()
		farsi = not farsi
		X.filter = ""
		if not farsi then
			X.rocket = false
		end
		draw(true)
	end)
	lang.Position = UDim2.new(0, 6, 1, -44)
	local function clear(f)
		for _, o in ipairs(f:GetChildren()) do
			if o:IsA("GuiObject") then
				o:Destroy()
			end
		end
	end
	local function stop()
		table.clear(X.holds)
		dragInput = nil
		scroll.ScrollingEnabled = true
	end
	listen(UIS.WindowFocusReleased, stop)
	listen(UIS.InputEnded, function(i)
		X.holds[i] = nil
		if not next(X.holds) and not dragInput then
			scroll.ScrollingEnabled = true
		end
	end)
	listen(Run.RenderStepped, function(dt)
		if not (root.Visible and gui.Enabled and current == "Suspension" and farsi and X.rocket) then
			if next(X.holds) then
				stop()
			end
			return
		end
		for i, h in pairs(X.holds) do
			if
				i.UserInputState == Enum.UserInputState.End
				or i.UserInputState == Enum.UserInputState.Cancel
			then
				X.holds[i] = nil
			else
				for _, key in ipairs({ "FrontDrop", "RearDrop" }) do
					if h[1] == "Both" or h[1] == key then
						set(key, math.clamp(tune[key] + h[2] * X.speed * math.min(dt, 0.1), -100, 100))
					end
				end
			end
		end
		if not next(X.holds) and not dragInput then
			scroll.ScrollingEnabled = true
		end
		if X.level and X.level.Parent then
			X.level.Text = ("جلو  %+.1f%%     /     عقب  %+.1f%%"):format(tune.FrontDrop, tune.RearDrop)
		end
	end)
	local function suspension()
		if farsi then
			action(
				"پنوماتیک موشکی  •  " .. (X.rocket and "روشن" or "خاموش"),
				X.rocket and orange or gray,
				function()
					X.rocket = not X.rocket
					draw(false)
				end
			)
		end
		if farsi and X.rocket then
			X.level = label("")
			label("برای تغییر ارتفاع، دکمه را نگه دارید")
			for _, pair in ipairs({
				{ "FrontDrop", "ارتفاع جلو" },
				{ "RearDrop", "ارتفاع عقب" },
				{ "Both", "ارتفاع همزمان" },
			}) do
				label(pair[2], 25)
				local r = row()
				local buttons = {}
				for _, dir in ipairs({ 1, -1 }) do
					local b = btn(
						r,
						dir == 1 and "▲   بالا" or "▼   پایین",
						UDim2.new(),
						dir == 1 and orange or gray,
						function() end
					)
					table.insert(buttons, b)
					b.InputBegan:Connect(function(i)
						if
							i.UserInputType == Enum.UserInputType.Touch
							or i.UserInputType == Enum.UserInputType.MouseButton1
						then
							X.holds[i] = { pair[1], dir }
							scroll.ScrollingEnabled = false
						end
					end)
				end
				columns(r, buttons)
			end
			local r = row()
			columns(r, {
				text("TextLabel", r, "سرعت حرکت (% در ثانیه)", UDim2.new()),
				numberBox(r, X.speed, 5, 300, false, function(v)
					X.speed = v
				end),
			})
		else
			heightSlider("FrontDrop")
			heightSlider("RearDrop")
		end
		label(L('Full slider travel: −35% to +40% spring length, subject to chassis stops.', 'دامنه طول فنر: ۳۵٪ کاهش تا ۴۰٪ افزایش، با رعایت محدودیت شاسی.'),44)
		local presets=row()
		local choices={}
		for _,preset in ipairs({{-80,L('Low','پایین')},{0,L('Stock','استاندارد')},{80,L('Lift','بالا')}}) do
			table.insert(choices,btn(presets,preset[2],UDim2.new(),gray,function()
				set('FrontDrop',preset[1]);set('RearDrop',preset[1]);draw(true)
			end))
		end
		columns(presets,choices)
	end
	local function pick(r, s, fn, c)
		return btn(r, s, UDim2.new(), c or gray, fn)
	end
	local function catalog()
		local q = item(text("TextBox", scroll, DB.query, UDim2.new(1, -7, 0, 44)))
		q.ClearTextOnFocus = false
		q.PlaceholderText = L(
			"Search model, engine code or fuel • Enter",
			"جستجوی مدل، کد موتور یا سوخت"
		)
		q.FocusLost:Connect(function()
			if q.Text ~= DB.query then
				DB.query = q.Text
				DB.page = 1
				draw(false)
			end
		end)
		local function cycle(key, list, caption)
			local r = row()
			local function step(d)
				DB[key] = list[((table.find(list, DB[key]) or 1) - 1 + d) % #list + 1]
				if key == "country" then
					DB.make = "All"
				end
				DB.page = 1
				draw(false)
			end
			local a = pick(r, "‹", function()
				step(-1)
			end)
			local b = pick(r, caption .. "  /  " .. tr(DB[key]), function()
				step(1)
			end)
			local c = pick(r, "›", function()
				step(1)
			end)
			a.Size = UDim2.fromScale(0.14, 1)
			b.Position = UDim2.fromScale(0.15, 0)
			b.Size = UDim2.fromScale(0.70, 1)
			c.Position = UDim2.fromScale(0.86, 0)
			c.Size = a.Size
		end
		cycle("country", DB.countries, L("Market", "بازار"))
		local makes = { "All" }
		for _, m in ipairs(DB.makes) do
			if m ~= "All" then
				for _, p in ipairs(profiles) do
					if (not p.fish or X.pack.fish) and p.make == m and (DB.country == "All" or p.country == DB.country) then
						table.insert(makes, m)
						break
					end
				end
			end
		end
		cycle("make", makes, L("Maker", "سازنده"))
		local r = row()
		columns(r, {
			pick(r, "★ " .. L("Favourites", "محبوب‌ها"), function()
				DB.only = not DB.only
				DB.page = 1
				draw(false)
			end, DB.only and orange or gray),
			pick(r, L("Iran • IR", "موتورهای ایران"), function()
				DB.country = "IR"
				DB.make = "All"
				DB.only = false
				DB.query = ""
				DB.page = 1
				draw(false)
			end),
			pick(r, L("Clear filters", "حذف فیلترها"), function()
				DB.country = "All"
				DB.make = "All"
				DB.only = false
				DB.query = ""
				DB.page = 1
				draw(false)
			end),
		})
		local matches = {}
		for _, p in ipairs(profiles) do
			local hay = table
				.concat({ p[1], p.make, p.code, p.alias or "", p.fuel, p[5] or "", p.country, p.keywords }, " ")
				:lower()
				:gsub("[-_]", " ")
			local ok = true
			for token in DB.query:lower():gsub("[-_]", " "):gmatch("%S+") do
				if not hay:find(token, 1, true) then
					ok = false
					break
				end
			end
			if
				ok
				and (not p.fish or X.pack.fish)
and (DB.country == "All" or DB.country == p.country)
				and (DB.make == "All" or DB.make == p.make)
				and (not DB.only or DB.favorites[p[1]])
			then
				table.insert(matches, p)
			end
		end
		local pages = math.max(1, math.ceil(#matches / 10))
		DB.page = math.min(pages, DB.page)
		local function pager()
			local bar = row()
			columns(bar, {
				pick(bar, "‹", function()
					DB.page = math.max(1, DB.page - 1)
					draw(false)
				end),
				text("TextLabel", bar, ("%d   •   %d / %d"):format(#matches, DB.page, pages), UDim2.new()),
				pick(bar, "›", function()
					DB.page = math.min(pages, DB.page + 1)
					draw(false)
				end),
			})
		end
		pager()
		label(
			L(
				"Game estimates • vehicle aliases share one tune. Tap a card to swap.",
				"مقادیر تخمینی بازی؛ مدل‌های یک کارت تنظیم مشترک دارند. برای انتخاب ضربه بزنید."
			),
			44
		)
		for i = (DB.page - 1) * 10 + 1, math.min(#matches, DB.page * 10) do
			local p = matches[i]
			local name = p[1]
			local r = row()
			r.Size = UDim2.new(1, -7, 0, p.alias and 120 or 88)
			local spec = p.kw and ("%d kW • %d × EV • %g kWh"):format(p.kw, p.motors, p.battery)
				or ("%g L • %s%d • %s • %s"):format(p[3], p[4], p[2], tr(p[5] or "NA"), tr(p.fuel))
			local title = p.country
				.. "   /   "
				.. name
				.. (name:find(p.code, 1, true) and "" or " • " .. p.code)
				.. "\n"
				.. spec
				.. "\n"
				.. p[6]
				.. " hp   /   "
				.. p[7]
				.. " Nm"
				.. (p.alias and "\n" .. p.alias or "")
			local b = pick(r, title, function()
				X.select(p)
			end, tune.EnginePreset == name and orange or gray)
			b.Size = UDim2.new(1, -53, 1, 0)
			b.TextScaled = true
			make("UITextSizeConstraint", b, { MaxTextSize = 15 })
			local fav = pick(r, DB.favorites[name] and "★" or "☆", function()
				DB.favorites[name] = not DB.favorites[name]
				draw(true)
			end)
			fav.Position = UDim2.new(1, -48, 0, 0)
			fav.Size = UDim2.new(0, 46, 1, 0)
			fav.TextSize = 21
		end
		if #matches > 0 then
			pager()
		else
			label(L("No matches", "نتیجه‌ای یافت نشد"))
		end
	end
	local function show(p)
		return not p.mode or (p.mode == "ev") == ev()
	end
	local function visible(k)
		return not ev() or k ~= "Stalling"
	end
	local function control(f)
		local k = f[1]
		if not visible(k) then
			return
		end
		local list = k == "BrakeBrand" and brakeBrands[tune.BrakeType] or f[4]
		local function update(v)
			set(k, v)
			if k == "SteerPreset" then
				for i,key in ipairs(X.steerKeys) do set(key,X.profiles[v][i]) end
			elseif table.find(X.steerKeys,k) then
				set("SteerPreset","Custom")
			elseif k == "BrakeType" then
				set("BrakeBrand", brakeBrands[v][1])
			elseif k == "ECUPreset" then
				local m = maps[table.find(ecus, v)]
				if m[1] then
					set("RevLimit", m[1])
					set("LaunchRPM", m[2])
				end
			elseif k == "Aspiration" then
				aspirationChanged()
			elseif k == "Bore" or k == "Stroke" then
				set(
					"Liters",
					math.clamp(math.pi * tune.Bore ^ 2 * tune.Stroke * tune.Cylinders / 4e6, 0.1, 32)
				)
			elseif k == "Liters" or k == "Cylinders" then
				X.geometry()
			elseif k == "Motors" then
				set("Drivetrain", v > 1 and "AWD" or "FWD")
				set("FrontShare", v == 3 and 33.33 or 50)
			end
		end
		local r = row()
		local title = text("TextLabel", r, L(f[2], f[3]), UDim2.new(0.47, -5, 1, 0))
		title.Position=UDim2.fromOffset(9,0)
		title.Size=UDim2.new(.47,-18,1,0)
		title.TextXAlignment=farsi and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
		title.TextScaled = true
		make("UITextSizeConstraint", title, { MaxTextSize = 16 })
		local value
		if type(list) == "number" then
			value = numberBox(r, tune[k], list, f[5], f[6], function(v)
				update(v)
				if table.find(X.steerKeys,k) or k == "Liters" or k == "Cylinders" or k == "Bore" or k == "Stroke" then
					task.defer(function()
						if gui.Parent then
							draw(true)
						end
					end)
				end
			end)
		elseif list then
			value = pick(r, tr(tune[k]) .. "  ›", function()
				update(list[(table.find(list, tune[k]) or 0) % #list + 1])
				draw(true)
			end)
		else
			value = pick(r, tr(tune[k] and "ON" or "OFF"), function()
				update(not tune[k])
				draw(true)
			end, tune[k] and orange or gray)
		end
		value.Size = UDim2.new(0.53, -52, 1, 0)
		value.Position = UDim2.fromScale(0.47, 0)
		value.TextScaled = true
		make("UITextSizeConstraint", value, { MaxTextSize = 15 })
		local reset = pick(r, "↺", function()
			local v = X.stock[k]
			local base = byName[tune.EnginePreset]
			if base then
				local catalogValues = {
					KW = base.kw,
					Capacity = base.battery,
					Motors = base.motors,
					TorqueNm = base[7],
					Horsepower = base[6],
					Aspiration = base[5] or X.stock.Aspiration,
					Shape = base[4],
					Liters = base[3],
					Cylinders = base[2],
					Fuel = base.fuel,
					BoostPSI = turboTypes[base[5]] and 8 or 0,
				}
				v = catalogValues[k] or v
			end
			if k == "BrakeBrand" then
				v = list[1]
			end
			update(v)
			draw(true)
		end)
		reset.Size = UDim2.new(0, 43, 1, 0)
		reset.Position = UDim2.new(1, -46, 0, 0)
	end
	local function navigate(p)
		if garage and p[1]=='Layout' then return end
		if p[1] == "Layout" then
			gui.Enabled = false
			cockpit.Enabled = true
			gauges.auto = false
			return
		end
		current = p[1]
		X.filter = ""
		draw(false)
	end
	local function sidebar()
		clear(side)
		local i = 0
		local function entry(title, c, fn)
			i += 1
			local b = btn(side, title, UDim2.new(1, -6, 0, 38), c, fn)
			b.LayoutOrder = i
			b.TextScaled = true
			make("UITextSizeConstraint", b, { MaxTextSize = 15 })
			return b
		end
		entry(garage and L('Exit Garage','خروج از گاراژ') or L('Garage Mode','حالت گاراژ'),orange,function() X.toggleGarage() end)
		for _, group in ipairs(X.groups) do
			local matches = {}
			for j = 3, #group do
				local p = group[j]
				local s = p[1] .. " " .. p[2]
				for _, f in ipairs(p.fields) do
					if visible(f[1]) then
						s ..= " " .. f[2] .. " " .. f[3]
					end
				end
				if (not garage or p[1]~='Layout') and show(p) and s:lower():find(X.filter, 1, true) then
					table.insert(matches, p)
				end
			end
			if #matches > 0 then
				local head = entry(
					(group.closed and "＋  " or "−  ") .. L(group[1]:upper(), group[2]),
					ink,
					function()
						group.closed = not group.closed
						sidebar()
					end
				)
				head.BackgroundTransparency=1
				head:FindFirstChildOfClass('UIStroke').Transparency=1
				head.TextColor3 = rgb(255, 115, 130)
				if not group.closed or X.filter ~= "" then
					for _, p in ipairs(matches) do
						local active = current == p[1]
						local b = entry(
							L(p[1], p[2]),
							active and orange or gray,
							function()
								navigate(p)
							end
						)
						b.TextXAlignment=farsi and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
						make('UIPadding',b,{PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,10)})
						if not active then b.BackgroundTransparency=.62;b.TextColor3=rgb(207,211,224) end
						if active then
							b.BackgroundTransparency = 0.7
							game:GetService("TweenService")
								:Create(b, TweenInfo.new(0.18), { BackgroundTransparency = 0 })
								:Play()
						end
					end
				end
			end
		end
	end
	search:GetPropertyChangedSignal("Text"):Connect(function()
		X.filter = search.Text:lower()
		sidebar()
	end)
	X.tach={}
	do
		local strip=make('Frame',header,{Position=UDim2.fromOffset(273,48),Size=UDim2.new(1,-395,0,8),BackgroundTransparency=1})
		for i=1,22 do
			X.tach[i]=make('Frame',strip,{Position=UDim2.fromScale((i-1)/22,0),Size=UDim2.new(1/22,-2,1,0),Rotation=12,BorderSizePixel=0,BackgroundColor3=i>17 and red or Color3.new(1,1,1),BackgroundTransparency=.82})
		end
	end
	local function banner(p)
		local card=item(panel(scroll,Color3.new(1,1,1),UDim2.new(1,-6,0,46)))
		shade(card,rgb(55,30,42),rgb(26,27,35),farsi and 180 or 0)
		for i=1,4 do
			local offset=12+i*12
			make('Frame',card,{Size=UDim2.fromOffset(7,26),Position=UDim2.new(farsi and 0 or 1,farsi and offset or -offset,0,10),BorderSizePixel=0,Rotation=22,BackgroundColor3=red,BackgroundTransparency=(i-1)*.21})
		end
		local title=text('TextLabel',card,L(p[1]:upper(),p[2]),UDim2.new(1,-99,1,0))
		title.Position=UDim2.fromOffset(farsi and 80 or 16,0)
		title.TextXAlignment=farsi and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
		title.TextScaled=true;make('UITextSizeConstraint',title,{MaxTextSize=20})
	end
	local function overviewCards()
		local deck=row();deck.Size=UDim2.new(1,-6,0,76)
		X.cards={}
		for i,name in ipairs({L('POWER','توان'),L('TORQUE','گشتاور'),L('DRIVE','محور محرک')}) do
			local pos=farsi and 3-i or i-1
			local card=panel(deck,rgb(34,36,46),UDim2.new(1/3,-5,1,0));card.Position=UDim2.new(pos/3,2,0,0)
			local cap=text('TextLabel',card,name,UDim2.new(1,0,0,28));cap.TextColor3=rgb(255,112,129);cap.TextSize=12;cap.TextXAlignment=Enum.TextXAlignment.Center
			local num=text('TextLabel',card,'—',UDim2.new(1,-14,0,35));num.Position=UDim2.fromOffset(7,27);num.TextScaled=true;num.TextXAlignment=Enum.TextXAlignment.Center
			make('UITextSizeConstraint',num,{MaxTextSize=23});X.cards[i]=num
		end
		local shortcuts=row();local links={}
		for _,key in ipairs({'Suspension',ev() and 'Electric' or 'Transmission','Telemetry'}) do
			local p=X.pages[key]
			local b=btn(shortcuts,L(p[1],p[2]),UDim2.new(),gray,function() navigate(p) end)
			b.TextScaled=true;make('UITextSizeConstraint',b,{MaxTextSize=14});table.insert(links,b)
		end
		columns(shortcuts,links)
	end
	draw = function(keep)
		stop()
		local pos = keep and scroll.CanvasPosition or Vector2.zero
		clear(scroll)
		order = 0
		search.Text = X.filter
		search.PlaceholderText = L("Find settings…", "جستجوی تنظیمات")
		lang.Text = L("English  /  فارسی", "فارسی  /  English")
		grip.Text = L("STG  /  V6.1  •  VELOCITY", "STG  /  نسخه ۶٫۱  •  سرعت")
		grip.TextXAlignment = farsi and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
		footer.Text = L(
			"RIGHT CTRL  /  TOGGLE      •      DRAG CORNER  /  RESIZE",
			"نمایش با کنترل راست   •   برای تغییر اندازه گوشه را بکشید"
		)
		for _, o in ipairs({ search, lang, footer, grip }) do
			o.TextDirection = farsi and Enum.TextDirection.RightToLeft or Enum.TextDirection.Auto
		end
		if garage then
			footer.Text=L('W  /  DYNO PULL     •     DRAG CAR TO ORBIT','گاز داینو: W   •   برای چرخش بکشید')
			if garage.exit then garage.exit.Text=L('Exit Garage','خروج از گاراژ') end
		end
		sidebar()
		local p = X.pages[current]
		banner(p)
		X.cards=nil
		if current == "Overview" then
			overviewCards()
			label(tune.EnginePreset)
			label(L('Arcade: W forward • S or Shift brake/reverse • hold P for handbrake. Easy Drift adds rear bias and countersteer.', 'آرکید: W جلو • S یا شیفت ترمز و عقب • P ترمز دستی. دریفت آسان: انتقال نیرو به عقب و فرمان مخالف.'),70)
			if ev() then
				label(("%d × EV   /   %g kW   /   %g kWh"):format(tune.Motors, tune.KW, tune.Capacity))
			end
			totalLabel = label("", 44)
			action(L("Engine swap  ›", "تعویض موتور"), orange, function()
				navigate(X.pages["Engine swap"])
			end)
			label(
				L(
					"Simulated ratings • not measured dyno figures. Local changes require a compatible rig.",
					"توان و گشتاور شبیه‌سازی شده‌اند. تغییرات محلی به خودروی سازگار نیاز دارند."
				),
				55
			)
		elseif current == "Dyno" then
			if garage then action(L('Clear pull','پاک کردن نمودار'),gray,X.resetPlot) else X.dynoPage() end
		elseif current == "Plugins" then X.pluginsPage()
		elseif current == "Engine swap" then
			catalog()
		elseif current == "Appearance" then
			statusLabel = label(status, 42)
			targetSection("Body", "COLOR BODY • SELECT BODY / BODYCOLOR")
			targetSection("PhysicalWheel", "COLOR PHYSICALWHEEL • SELECT WHEEL")
		elseif current == "Suspension" then
			suspension()
		elseif current == "Wheels & tires" then
			for _, key in ipairs({
				"Grip",
				"FrontGrip",
				"RearGrip",
				"FrontCamber",
				"RearCamber",
				"FrontOffset",
				"RearOffset",
			}) do
				heightSlider(key)
				action(
					L("↺ Reset ", "↺ بازنشانی ")
						.. tr(ranges[key] and ranges[key][4] or "Tire grip"),
					gray,
					function()
						set(key, X.stock[key])
						draw(true)
					end
				).Size =
					UDim2.new(1, -6, 0, 29)
			end
		elseif current == "Presets" then
			label(L("Session slots • cleared on close", "ذخیره موقت تا بستن برنامه"))
			for i = 1, (X.pack.xyz and 5 or 4) do
				local t = X.slots[i]
				label(i .. "   /   " .. (t and t.EnginePreset or "—"))
				local r = row()
				columns(r, {
					pick(r, i==5 and 'XYZ' or L("Save", "ذخیره"), function()
                        if i==5 then return end
						X.slots[i] = table.clone(tune)
						draw(true)
					end, orange),
					pick(r, L("Load", "بارگذاری"), function()
						if t then
							for k, v in pairs(t) do
								set(k, v)
							end
                            if not X.pack.xyz then set("Hyper",false) end
							draw(true)
						end
					end),
				})
			end
			action(
				L("Restore default tune", "بازنشانی همه تنظیمات فنی"),
				gray,
				function()
					for k, v in pairs(X.stock) do
						set(k, v)
					end
					draw(true)
				end
			)
		elseif current == "Electric" then
			action(L("Recharge battery", "شارژ کامل باتری"), orange, function()
				X.charge = 1
			end)
		elseif current == "Telemetry" then
			X.telePage()
		elseif current == "Immersion" then
   label(L('Attack: strongest speed effect. Off: stock camera. Lite disables streaks.','حالت Attack بیشترین حس سرعت را دارد. Off دوربین اصلی و حالت سبک بدون خطوط است.'),52)
  elseif current == "Dynamics" then
   local profiles=row();local buttons={}
   for _,v in ipairs({{'Street','شهری','Progressive',85,12,58,19,false},{'Circuit','پیست','Linear',135,11,60,15,true},{'Sprint','شتاب','Sharp',165,18,54,18,false}}) do
    table.insert(buttons,btn(profiles,L(v[1],v[2]),UDim2.new(),gray,function()
     set('PedalMap',v[3]);set('Response',v[4]);set('SlipTarget',v[5]);set('BrakeBias',v[6]);set('LockSlip',v[7]);set('ActiveDamping',v[8]);draw(true)
    end))
   end
   columns(profiles,buttons)
   label(L('Profiles adjust throttle, slip targets, brake balance and adaptive damping.','حالت‌ها گاز، آستانه لغزش، تقسیم ترمز و میرایی تطبیقی را تغییر می‌دهند.'),58)
			label(L("Estimated temperatures. Grip model is optional; switch off for V4 tire behavior.","دما تخمینی است. برای رفتار نسخه ۴ اثر دما و بار را خاموش کنید."),62)
		elseif current == "Sound" then
			label(L("Custom audio: enable Custom cylinder audio. For dedicated loops install STG54Bank. Missing clips use substitutes or native audio.","برای صداهای جداگانه بانک STG54Bank را نصب و صدای سفارشی را فعال کنید."),62)
		elseif current == "Diagnostics" then
			X.diag = label("",165)
		elseif current == "Settings" or current == "Transmission" then
			if current=='Transmission' then
				label(L(('Redline Shifting  /  Auto D • 80%%+ throttle → ~%d RPM'):format(math.round(tune.RevLimit*.995)),('ردلاین در D با گاز ۸۰٪ به بالا • حدود %d دور'):format(math.round(tune.RevLimit*.995))),44)
			end
			label(L('Hold O: off • Auto start: S + O → N, ] → D. Manual: hold Q + O, twist D. Q + [ / ] to shift. RWD: Q + W • FWD: P + W.', 'خاموش: نگه داشتن O • استارت خودکار S و O سپس ] • دستی Q و O و چرخاندن با D • تعویض با Q و کروشه • عقب Q و W، جلو P و W'),94)
            
if tune.Arcade then
				label(L('Arcade overrides manual shifting. W forward • S / Shift brake, then reverse • hold P for handbrake.', 'آرکید جایگزین تعویض دستی است. W جلو • S یا شیفت ترمز و سپس عقب • P ترمز دستی.'),78)
			else
			label(L("[ down • ] up   |   Auto: P R N D L   |   Manual: R N 1–10\nW throttle • S brake • R restart. Stop before P or changing direction.",
				"کروشه چپ: کاهش • راست: افزایش | خودکار: P R N D L | دستی: R N 1–10\nگاز W • ترمز S • استارت R • قبل از پارک یا تغییر جهت توقف کنید."),78)
			end
		end
		for _, f in ipairs(p.fields) do
			control(f)
		end
		task.defer(function()
			if scroll.Parent then
				scroll.CanvasPosition = pos
			end
		end)
	end
end

local closing = false
local release
local function shutdown()
	if closing then
		return
	end
	closing = true
	pending = nil
	kernel.stop()
end
kernel.defer(function() restore('PhysicalWheel') end)
kernel.defer(function() restore('Body') end)
local function openMenu()
	if closing then
		return
	end
	pending = nil
	gui.PickHint.Visible = false
	cockpit.Enabled = false
	gauges.auto = false
	gui.Enabled = true
	gui.Reopen.Visible = false
	root.Visible = true
end
local reopen = btn(gui, "STG", UDim2.fromOffset(66, 66), orange, openMenu)
reopen.Name = "Reopen"
reopen.Position = UDim2.new(0, 12, 0.5, 42)
reopen.Visible = false
reopen:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.5, 0)
reopen.TextSize = 23
reopen.FontFace = grip.FontFace
reopen:FindFirstChildOfClass("UIGradient"):Destroy()
reopen.BackgroundColor3 = Color3.new(1, 1, 1)
reopen.Text = ""
shade(reopen, orange, ink, 60)
local mark = text("TextLabel", reopen, "STG", UDim2.fromScale(1, 0.70))
mark.FontFace = grip.FontFace
mark.TextSize = 23
local extra = text("TextLabel", reopen, "EXTRAS", UDim2.fromScale(1, 0.26))
extra.Position = UDim2.fromScale(0, 0.57)
extra.TextSize = 10
local function minimize()
	if closing then
		return
	end
	if garage then X.exitGarage(); return end
	root.Visible = false
	reopen.Visible = true
end
local minus = btn(header, "−", UDim2.fromOffset(44, 44), gray, minimize)
minus.Position = UDim2.new(1, -107, 0, 11)
local x = btn(header, "×", UDim2.fromOffset(44, 44), orange, shutdown)
x.Position = UDim2.new(1, -55, 0, 11)
x.TextSize = 24
minus.TextSize = 22
local hint = btn(gui, "", UDim2.new(0.90, 0, 0, 50), orange, function()
	pending = nil
	gui.PickHint.Visible = false
	root.Visible = true
end)
hint.Name = "PickHint"
hint.Position = UDim2.fromScale(0.05, 0.03)
hint.Visible = false
listen(UIS.InputBegan, function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.RightControl then
		if gui.Enabled and root.Visible then
			minimize()
		else
			openMenu()
		end
		return
	end
	if
		not pending
		or processed
		or (
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		)
	then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local ray = camera:ViewportPointToRay(input.Position.X, input.Position.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = player.Character and { player.Character } or {}
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1500, params)
	local p = hit and hit.Instance
	if garage then p=X.garagePick(input.Position) end
	if pending == "DynoCar" or pending == "DynoAnchor" then
		X.dynoHit(p, hit and hit.Position)
		return
	end
	if
		not p
		or not p:IsA("BasePart")
		or not (
			(
				pending == "Body"
				and (
					p.Name == "Body"
					or p.Name == "BodyColor"
					or (
						p.Name == "Color"
						and p.Parent.Name == "Color"
						and p.Parent.Parent
						and p.Parent.Parent.Name == "Body"
					)
				)
			) or (pending == "PhysicalWheel" and p.Name == "PhysicalWheel")
		)
	then
		hint.Text = tr(
			"Wrong part. Tap "
				.. (pending == "Body" and "Body or BodyColor" or "PhysicalWheel")
				.. " • tap here to cancel"
		)
		return
	end
	restore(pending)
	selected[pending] = p
	pending = nil
	hint.Visible = false
	root.Visible = true
	say("Selected " .. p.Name .. ".")
	draw(true)
end)
-- Standalone cockpit; no menu rows or seat are required to open it.
do
	local face = panel(cockpit, ink, UDim2.fromScale(0.94, 0.62))
	face.AnchorPoint = Vector2.new(0.5, 1)
	face.Position = UDim2.fromScale(0.5, 0.98)
	make("UISizeConstraint", face, { MaxSize = Vector2.new(620, 330) })
	local function line(y, h, size)
		local l = text("TextLabel", face, "", UDim2.fromScale(0.96, h))
		l.Position = UDim2.fromScale(0.02, y)
		l.TextScaled = true
		make("UITextSizeConstraint", l, { MaxTextSize = size, MinTextSize = 8 })
		return l
	end
	face.BackgroundColor3 = Color3.new(1, 1, 1)
	shade(face, rgb(54, 8, 18), ink, 67)
	edge(face, orange)
	gauges.back = btn(face, "‹  STG EXTRAS", UDim2.fromScale(0.26, 0.15), gray, openMenu)
	gauges.back.Position = UDim2.fromScale(0.02, 0.015)
	connectionLabel = text("TextLabel", face, "", UDim2.fromScale(0.68, 0.15))
	connectionLabel.Position = UDim2.fromScale(0.30, 0.015)
	connectionLabel.TextScaled = true
	make("UITextSizeConstraint", connectionLabel, { MaxTextSize = 15 })
	for i = 1, 12 do
		local lamp = panel(face, gray, UDim2.fromScale(0.071, 0.025))
		lamp.Position = UDim2.fromScale(0.02 + (i - 1) * 0.08, 0.19)
		gauges.leds[i] = lamp
	end
	connectionLabel.Text = "STG  /  INSTRUMENT CLUSTER"
	for i, unit in ipairs({ "MPH", "KM/H", "SPS" }) do
		local d = panel(face, rgb(24, 12, 17), UDim2.fromScale(0.31, 0.42))
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.fromScale((i - 0.5) / 3, 0.435)
		make("UIAspectRatioConstraint", d, { AspectRatio = 1 })
		d:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0.5, 0)
		make("UIStroke", d, { Color = orange, Thickness = 2 })
		local max = ({ 160, 260, 260 })[i]
		for j = 0, 8 do
			local angle = math.rad(-132 + j * 33)
			local tick = text("TextLabel", d, tostring(math.round(max * j / 8)), UDim2.fromScale(0.24, 0.14))
			tick.AnchorPoint = Vector2.new(0.5, 0.5)
			tick.Position = UDim2.fromScale(0.5 + 0.38 * math.sin(angle), 0.5 - 0.38 * math.cos(angle))
			tick.TextScaled = true
		end
		local pivot = make("Frame", d, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.72, 0.72),
			BackgroundTransparency = 1,
			Rotation = -132,
		})
		local hand = panel(pivot, red, UDim2.fromScale(0.045, 0.48))
		hand.Position = UDim2.fromScale(0.478, 0.02)
		local val = text("TextLabel", d, "— " .. unit, UDim2.fromScale(0.80, 0.16))
		val.Position = UDim2.fromScale(0.10, 0.75)
		val.TextScaled = true
		gauges.dials[i] = { pivot = pivot, value = val, unit = unit, max = max }
	end
	dash = line(0.656, 0.09, 21)
	dash.Text = "GEAR  —       — RPM       — PSI"
	local track = panel(face, gray, UDim2.fromScale(0.94, 0.014))
	track.Position = UDim2.fromScale(0.03, 0.75)
	revBar = panel(track, orange, UDim2.fromScale(0, 1))
	gauges.status = line(0.77, 0.07, 16)
	gauges.wheels = line(0.84, 0.07, 15)
	gauges.travel = line(0.92, 0.07, 15)
end

-- Dyno
-- Drive adapter. No CFrame wheel edits, chassis impulses, or changes to the character.
local seat, car, viewSeat
-- Single unilateral tether: only pulls when the two selected points separate.
do
	local d = { objects = {} }
	local samples, peakHP, peakNm, dirty = {},0,0,true
	local function resetPlot()
		table.clear(samples)
		peakHP,peakNm,dirty=0,0,true
	end
	X.resetPlot=resetPlot
	function X.garageGraph(parent)
		resetPlot()
		d.legend=text('TextLabel',parent,'',UDim2.new(1,0,0,25))
		d.graph=panel(parent,ink,UDim2.new(1,-24,1,-52))
		d.graph.Position=UDim2.fromOffset(12,26)
		d.axis=text('TextLabel',parent,'',UDim2.new(1,0,0,24))
		d.axis.Position=UDim2.new(0,0,1,-24)
		d.lines={}
		d.graph:GetPropertyChangedSignal('AbsoluteSize'):Connect(function() dirty=true end)
	end
	function X.sample(r,h,t,limit)
		if d.limit ~= limit then resetPlot(); d.limit=limit end
		local i=math.clamp(math.round(r/limit*80),0,80)
		if not samples[i] or samples[i][1]<h then
			samples[i]={h,t}
			peakHP,peakNm,dirty=math.max(peakHP,h),math.max(peakNm,t),true
		end
	end
	function X.plot()
		if not dirty or not d.graph or not d.graph.Parent then return end
		local size=d.graph.AbsoluteSize
		if size.X<5 then return end
		dirty=false
		local scale=math.ceil(math.max(100,peakHP,peakNm)/100)*100
		d.legend.Text=("● HP %.0f   /   ◆ Nm %.0f    |    0–%d"):format(peakHP,peakNm,scale)
			local limit=d.limit or tune.RevLimit
			d.axis.Text=("0          RPM           %d           RPM          %d"):format(math.round(limit/2),math.round(limit))
		local count=0
		for series=1,2 do
			local last
			for i=0,80 do
				local v=samples[i]
				if v then
					local pt=Vector2.new(i/80*size.X,(1-v[series]/scale)*size.Y)
					last=last or pt
					local delta=pt-last
					count+=1
					local line=d.lines[count] or make("Frame",d.graph,{BorderSizePixel=0,AnchorPoint=Vector2.new(.5,.5)})
					d.lines[count]=line
					line.Visible=true
					line.BackgroundColor3=series==1 and rgb(255,60,72) or rgb(250,250,250)
					line.Size=UDim2.fromOffset(math.max(3,delta.Magnitude+1),2)
					line.Position=UDim2.fromOffset((pt.X+last.X)/2,(pt.Y+last.Y)/2)
					line.Rotation=math.deg(math.atan2(delta.Y,delta.X))
					last=pt
				end
			end
		end
		for i=count+1,#d.lines do d.lines[i].Visible=false end
	end
	local function message(en, fa)
		d.en, d.fa = en, fa
	end
	local function refresh()
		if not d.status or not d.status.Parent then return end
		if d.rope then
			local gap=d.length-(d.rope.Attachment0.WorldPosition-d.rope.Attachment1.WorldPosition).Magnitude
			d.status.Text = gap<0.002 and L("ROPE TAUT", "طناب کشیده") or L("Slack: %.2f in", "آزادی: %.2f اینچ"):format(gap*0.28/0.0254)
		elseif d.en then
			d.status.Text = L(d.en, d.fa)
		else
			d.status.Text = car and L("Ready • stop before connecting", "آماده • ابتدا توقف کنید") or L("Sit in the driver's seat", "روی صندلی راننده بنشینید")
		end
		d.body.Text = L("Car: ", "خودرو: ") .. (d.part and d.part.Name or "—")
		d.fixed.Text = L("Anchor: ", "تکیه‌گاه: ") .. (d.anchor and d.anchor.Name or "—")
	end
	function X.disconnectDyno()
		if d.rope and d.status and d.status.Parent then
			local previous = d.status
			task.defer(function()
				if previous.Parent and gui.Parent then draw(true) end
			end)
		end
		for i = #d.objects, 1, -1 do d.objects[i]:Destroy() end
		table.clear(d.objects)
		d.part,d.anchor,d.rope=nil,nil,nil
		message(nil, nil)
		if pending == "DynoCar" or pending == "DynoAnchor" then
			pending = nil
			hint.Visible = false
			root.Visible = true
		end
		refresh()
	end
	local function validBody(p)
		return p and p:IsA("BasePart") and car and seat and p:IsDescendantOf(car)
			and p.AssemblyRootPart and p.AssemblyRootPart == seat.AssemblyRootPart
			and not p.AssemblyRootPart.Anchored
	end
	local function validAnchor(p)
		return p and p:IsA("BasePart") and not p:IsA("Terrain") and p.Anchored
			and p:IsDescendantOf(workspace) and car and not p:IsDescendantOf(car)
	end
	local function pickPoint(first)
		if d.rope then return end
		if not car or not seat then return end
		pending = first and "DynoCar" or "DynoAnchor"
		hint.Text = first and L("Tap the car body • tap here to cancel", "بدنه خودرو را انتخاب کنید • لغو با لمس اینجا")
			or L("Tap a fixed part behind the car • tap here to cancel", "یک قطعه ثابت پشت خودرو را انتخاب کنید • لغو با لمس اینجا")
		root.Visible = false
		hint.Visible = true
	end
	function X.dynoHit(p, pos)
		if pending == "DynoCar" then
			if not validBody(p) then
				hint.Text = L("Pick rigid bodywork, not wheels • tap here to cancel", "بدنه ثابت خودرو را بزنید، نه چرخ • لمس برای لغو")
				return
			end
			d.part, d.a = p, p.CFrame:PointToObjectSpace(pos)
		else
			if not validAnchor(p) then
				hint.Text = L("Pick an anchored part outside the car • tap here to cancel", "قطعه ثابت بیرون خودرو را بزنید • لمس برای لغو")
				return
			end
			d.anchor, d.b = p, p.CFrame:PointToObjectSpace(pos)
		end
		pending = nil
		hint.Visible = false
		root.Visible = true
		message(nil, nil)
		refresh()
	end
	local function create(class, parent, props)
		local obj = make(class, parent, props)
		obj.Name = "STG_Dyno"
		table.insert(d.objects, obj)
		return obj
	end
	local function connect()
		if d.rope then return end
		if not validBody(d.part) or not validAnchor(d.anchor) then
			message("Select both points first", "ابتدا هر دو نقطه را انتخاب کنید")
		elseif seat.AssemblyLinearVelocity.Magnitude > 0.5 or seat.AssemblyAngularVelocity.Magnitude > 0.2 then
			message("Stop the car first", "ابتدا خودرو را متوقف کنید")
		else
			local a = create("Attachment", d.part, { Position = d.a })
			local b = create("Attachment", d.anchor, { Position = d.b })
			resetPlot()
			d.base = d.anchor.CFrame
			local travel=tune.Slack*0.0254/0.28
			d.length=(a.WorldPosition-b.WorldPosition).Magnitude+travel
			d.rope=create('Beam',d.part,{Attachment0=a,Attachment1=b,Width0=.07,Width1=.07,FaceCamera=true,Color=ColorSequence.new(red)})
		end
		refresh()
	end
	function X.dynoPage()
		d.status = label("", 36)
		d.body = label("")
		d.fixed = label("")
		if not d.rope then
			action(L("1  /  Pick car body", "۱  /  انتخاب بدنه خودرو"), gray, function() pickPoint(true) end)
			action(L("2  /  Pick fixed anchor", "۲  /  انتخاب تکیه‌گاه ثابت"), gray, function() pickPoint(false) end)
			action(L("Connect rope", "اتصال طناب"), orange, function() connect(); draw(true) end)
		end
		action(L("Disconnect & clear", "قطع اتصال و پاک کردن"), gray, function() X.disconnectDyno(); draw(true) end)
		label(L("Anchor behind car. Slack applies on connect. Release throttle before disconnecting. Red: estimated HP • white: Nm vs RPM.",
			"تکیه‌گاه پشت خودرو باشد. آزادی هنگام اتصال اعمال می‌شود. قبل از قطع گاز را رها کنید. قرمز: توان تخمینی • سفید: گشتاور"),70)
		d.legend=label("")
		d.graph=item(panel(scroll,ink,UDim2.new(1,-10,0,176)))
		for i=1,4 do
			make("Frame",d.graph,{Position=UDim2.fromScale(0,i/4),Size=UDim2.new(1,0,0,1),BackgroundColor3=gray,BorderSizePixel=0})
		end
		d.axis=label("")
		d.lines={}; dirty=true
		d.graph:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() dirty=true end)
		action(L("Clear pull", "پاک کردن نمودار"),gray,resetPlot)
		refresh()
	end
	function X.checkDyno(dt)
		if d.rope then
			local valid = validBody(d.part) and validAnchor(d.anchor) and d.anchor.CFrame == d.base and d.rope.Attachment0 and d.rope.Attachment1
			for _, obj in ipairs(d.objects) do valid = valid and obj.Parent ~= nil end
			if not valid then X.disconnectDyno() end
		end
		if d.rope and not d.rope.Enabled then X.disconnectDyno() end
		if d.rope then
			local at=d.rope.Attachment0.WorldPosition
			local delta=d.rope.Attachment1.WorldPosition-at
			local stretch=delta.Magnitude-d.length
			if stretch>=12 then X.disconnectDyno(); return false end
			if stretch>0 then
				-- Tension only: no hard length limit, no vertical pinning, no velocity writes.
				local flat=Vector3.new(delta.X,0,delta.Z)
				if flat.Magnitude>.01 and dt>0 then
					local force=math.clamp(stretch*150-seat.AssemblyLinearVelocity:Dot(flat.Unit)*20,0,320)
					seat:ApplyImpulse(flat.Unit*seat.AssemblyMass*force*math.min(dt,.04))
				end
			end
			refresh()
		end
		return d.rope ~= nil
	end
end
local mounts = {}
local axles, springs = {}, {}
local rigKg = 0
local gear, rpm, boost, stalled, stallTime, shiftTime = 0, 0, 0, false, 0, 0
local ratios = { 3.54, 2.13, 1.48, 1.12, 0.89, 0.72 }

-- Standard Roblox scale: 0.28 m/stud, 21.952 kg/mass unit.
local METERS, KG = 0.28, 21.952
-- Compact race HUD, independent of the tuning menu.
local hud = panel(gui, ink, UDim2.new(0.78, 0, 0, 118))
hud.AnchorPoint = Vector2.new(1, 1)
hud.Position = UDim2.new(1, -14, 1, -16)
hud.ZIndex = 4
hud.Visible = false
make("UISizeConstraint", hud, { MaxSize = Vector2.new(332, 118) })
hud.BackgroundTransparency = 0.12
edge(hud, orange)
local hudGear = text("TextLabel", hud, "", UDim2.new(0.23, 0, 1, -10))
hudGear.TextSize = 38
hudGear.Font = Enum.Font.BuilderSansBold
local hudSpeed = text("TextLabel", hud, "", UDim2.new(0.74, 0, 0, 43))
hudSpeed.Position = UDim2.fromScale(0.23, 0)
hudSpeed.TextSize = 28
local metrics = text("TextLabel", hud, "", UDim2.new(0.74, 0, 0, 42))
metrics.Position = UDim2.new(0.23, 0, 0, 40)
metrics.TextSize = 13
local tach = panel(hud, gray, UDim2.new(1, -24, 0, 4))
tach.Position = UDim2.new(0, 12, 1, -10)
local needle = panel(tach, Color3.new(1, 1, 1), UDim2.new())
local flags = text("TextLabel", hud, "", UDim2.new(1, -18, 0, 20))
flags.Position = UDim2.fromOffset(9, 82)
flags.TextSize = 13
local brakeHeat, tcsActive, absActive, shiftLock = 0, false, false, 0
local tires = {}

-- Audio
-- Tailpipes: project the part bounds into the seat frame (rear is +Z).
do
	local function named(o)
		while o and o~=car do
			local n=o.Name:lower()
			if n:find('exhaust') or n:find('muffler') or n:find('tailpipe') or n:find('اگزوز') then return true end
			o=o.Parent
		end
		return false
	end
	function X.tailPoints(list,mode,width)
		local tips,boxes={},{}
		if mode=='Audio only' then return tips end
		for _,o in ipairs(list) do
			if o:IsA('Attachment') and o.Parent:IsA('BasePart') and named(o) then
				local n=o.Name:lower()
				if n:find('tip') or n:find('exhaust') or n:find('outlet') or n:find('backfire') or n:find('tailpipe') then
					table.insert(tips,seat.CFrame:PointToObjectSpace(o.WorldPosition))
				end
			elseif o:IsA('BasePart') and named(o) and o.Transparency<1 then
				local cf=seat.CFrame:ToObjectSpace(o.CFrame)
				local h=o.Size*.5
				local function span(v) return math.abs(v.X)*h.X+math.abs(v.Y)*h.Y+math.abs(v.Z)*h.Z end
				local w=span(cf:VectorToObjectSpace(Vector3.xAxis))
				local z=span(cf:VectorToObjectSpace(Vector3.zAxis))
				table.insert(boxes,{p=cf.Position+Vector3.zAxis*(z+.04),w=w})
			end
		end
		table.sort(boxes,function(a,b) return a.p.Z>b.p.Z end)
		local explicit=#tips>0
		local b=boxes[1]
		if #tips==0 and b then
			for _,box in ipairs(boxes) do
				if b.p.Z-box.p.Z>.3 then break end
				if #tips==0 or math.abs(box.p.X-b.p.X)>math.max(.14,b.w*.6) then table.insert(tips,box.p) end
			end
		end
		if #tips==0 then return tips end
		table.sort(tips,function(a,c) return a.X<c.X end)
		local left,right=tips[1],tips[#tips]
		if mode=='Single' then return {left} end
		if right.X-left.X>.12 then return {left,right} end
		if b and (mode=='Dual' or (not explicit and b.w>=.65)) then
			local d=Vector3.xAxis*b.w*width/100
			return {b.p-d,b.p+d}
		end
		return {left}
	end
	function X.clearTail()
		for _,a in ipairs(X.tail or {}) do a:Destroy() end
		X.tail=nil
		X.clip=nil
		X.armedUntil=nil
	end
	function X.setupTail()
		X.clearTail()
		X.tail={}
		X.tailMode,X.tailWidth=tune.TailMode,tune.TailWidth
		local points=X.tailPoints(car:GetDescendants(),tune.TailMode,tune.TailWidth)
		for _,p in ipairs(points) do
			local a=make('Attachment',seat,{Name='STGTip',Position=p})
			table.insert(X.tail,a)
			make('ParticleEmitter',a,{Name='Flash',Enabled=false,Texture='rbxasset://textures/particles/fire_main.dds',
				EmissionDirection=Enum.NormalId.Back,Speed=NumberRange.new(4,8),Lifetime=NumberRange.new(.055,.115),
				SpreadAngle=Vector2.new(8,8),LockedToPart=true,LightEmission=1,Size=NumberSequence.new(.34,0),
				Color=ColorSequence.new(rgb(255,230,155),rgb(255,78,15))})
		end
		local origin=seat
		if #points>0 then origin=make('Attachment',seat,{Name='STGOrigin',Position=(points[1]+points[#points])*.5});table.insert(X.tail,origin) end
		-- 4_Motion, Exhaust Rumble / Backfire. One spatial sound, even for twin outlets.
		X.clip=make('Sound',origin,{Name='STGClip',SoundId='rbxassetid://110871999631951',RollOffMaxDistance=90,Volume=0})
		table.insert(X.tail,X.clip)
		X.tipCount=#points
	end
end
-- Only touch identifiable powertrain audio/FX in the occupied model.
function X.track(o)
	if not (o:IsA("Sound") or o:IsA("ParticleEmitter") or o:IsA("Fire")) then
		return
	end
	local name = o.Name:lower()
	local path = name .. " " .. o.Parent.Name:lower()
	local pop = path:find("backfire") or path:find("bang") or path:find("exhaustpop")
	if o:IsA("Sound") then
		local engine = o:GetAttribute("CarzEngineLoop") or pop
		for _, s in ipairs({
			"engine",
			"exhaust",
			"idle",
			"turbo",
			"spool",
			"rev",
			"gearshift",
			"shift",
			"supercharg",
			"blowoff",
			"bov",
			"ignition",
			"limiter",
			"redline",
			"motor",
			"antilag",
		}) do
			if path:find(s, 1, true) then
				engine = true
				break
			end
		end
		if engine and not o.Name:match('^STG54_') and not X.audio[o] then
			local role = path:find("idle") and "idle" or (path:find("turbo") or path:find("spool")) and "turbo"
				or path:find("supercharg") and "blower" or path:find("exhaust") and "pipe" or "motor"
			X.audio[o] = { volume = o.Volume, pitch = o.PlaybackSpeed, pop = pop, role=role, bov=path:find("bov") or path:find("blowoff") }
		end
	elseif pop then
		X.fx[o] = o.Enabled
	end
end
function X.restoreAudio()
	if X.tail then X.clearTail() end
	if X.listener then
		X.listener:Disconnect()
		X.listener = nil
	end
	for o, t in pairs(X.audio) do
		if o.Parent and t.changed then
			o.Volume = t.volume
			o.PlaybackSpeed = t.pitch
		end
	end
	for o, v in pairs(X.fx) do
		if o.Parent then
			o.Enabled = v
		end
	end
	table.clear(X.audio)
	table.clear(X.fx)
	X.lastDemand = 0
	X.muted = false
end
-- Two independent buses. Optional Sound children of SoundService/STG54Bank take priority.
X.clips={start='5830481291',air='107333817674700',Petrol='98076378627817',Diesel='306112754',V6='94314021480464',V8='338224404',V12='633395515'}
X.voices={}
do
 local engines={V4={1.17,-2,3},V6={1,0,1},V8={.89,3,-2},V10={1.22,0,4},V12={1.08,1,2},V16={.82,4,-1},W16={.77,5,-3},W10={1.04,2,3},Petrol={1,0,0},Diesel={.8,4,-5},Rivian={1,0,0}}
 local pipes={['Borla Exhaust']={.93,3,1},Magnaflow={.84,4,-4},Flowmaster={.79,5,-1},AWE={1.08,0,3},['Valvetronic Designs']={1,1,2},Daytona={1.14,-1,4},MBRP={.89,2,-3},GT={1.04,2,1},RANGEROVERI={.75,5,-2}}
 local bank=game:GetService('SoundService')
 local function lookup(key)
  local folder=bank:FindFirstChild('STG54Bank')
  local sound=folder and folder:FindFirstChild(key)
  if sound and sound:IsA('Sound') and sound.SoundId~='' then return sound.SoundId end
  if X.clips[key] then return 'rbxassetid://'..X.clips[key] end
 end
 function X.voice(k,id)
  local a=X.voices[k]
  local loop=k=='motor' or k=='pipe'
  if not a or not a.Parent then
   a=make('Sound',seat,{Name='STG54_'..k,Looped=loop,Volume=loop and 0 or .5,RollOffMaxDistance=95})
   if loop then make('EqualizerSoundEffect',a,{Name='Tone',LowGain=0,MidGain=0,HighGain=0}) end
   X.voices[k]=a
  end
  if a.SoundId~=id then a:Stop();a.SoundId=id;if loop then a.Volume=0 end end
  return a
 end
 function X.cue(k)
  local a=X.voice(k,lookup(k));a:Stop();a.TimePosition=0;a.PlaybackSpeed=1;a:Play()
 end
 function X.engineKey()
  if ev() then return 'Rivian' end
  if tune.Voice~='Auto' then return tune.Voice end
  if tune.Fuel=='Diesel' then return 'Diesel' end
  local key=tune.Shape..tostring(tune.Cylinders)
  return engines[key] and key or 'Petrol'
 end
 local function stop(k)
  local a=X.voices[k]
  if a and a.IsPlaying then a:Stop();a.Volume=0 end
 end
 local function mix(k,id,profile,volume,rate,load,blend)
  if not id then stop(k);return false end
  local a=X.voice(k,id)
  if not a.IsLoaded then return false end
  a.Tone.LowGain=profile[2];a.Tone.HighGain=profile[3]-4*(1-load)
  a.PlaybackSpeed+=(math.clamp(rate*profile[1],.32,3.8)-a.PlaybackSpeed)*blend
  a.Volume+=(volume-a.Volume)*blend
  if not a.IsPlaying then a:Play() end
  return a.IsPlaying
 end
 local last=0
 function X.customLoop(silent,r,demand,cabin,pitch,shift)
  if silent or not tune.CustomLoop then stop('motor');stop('pipe');return false end
  local now=os.clock();local blend=1-math.exp(-math.clamp(now-last,.001,.12)*18);last=now
  local key=X.engineKey()
  local electric=ev() or key=='Rivian'
  local id=lookup(key) or (not electric and lookup('Petrol'))
  local gain=cabin*(tune.Sound=='Quiet' and .34 or 1)*(shift and .38 or 1)*tune.BankVolume*.01
  local rate=(.48+1.85*r)*pitch
  local volume=electric and (.05+.4*demand)*math.min(1,r*12) or .19+.28*demand+.09*r
  local active=mix('motor',id,engines[key] or engines.Petrol,gain*volume,rate,demand,blend)
  local pipe=pipes[tune.Exhaust]
  if pipe and not electric and tune.PipeLayer then
   local src=lookup(tune.Exhaust) or (tune.Exhaust=='RANGEROVERI' and lookup('V8')) or id
   local valve=tune.Exhaust=='Valvetronic Designs' and (.15+.85*math.max(r,demand)) or 1
   mix('pipe',src,pipe,gain*valve*(.055+.23*demand+.08*r),rate*.93,demand,blend)
  else stop('pipe') end
  return active
 end
end

function X.sound(demand, shift, rpm, limit, psi)
	local silent = X.off or stalled
	local lift = not ev() and not silent and (X.lastDemand or 0) > .6 and demand < .2
	local enabled=not ev() and not silent and tune.Pops=='On' and seat and car
	local now=os.clock()
	if enabled then
		if not X.tail or X.tailMode~=tune.TailMode or X.tailWidth~=tune.TailWidth then X.setupTail() end
		if demand>.6 then X.armedUntil=now+.35 end
	elseif X.tail then X.clearTail() end
	local pop=enabled and X.armedUntil and now<X.armedUntil and demand<.2 and rpm>2500
	if demand<.2 then X.armedUntil=nil end
	local native,hasEmitter
	local r = math.clamp(rpm/limit,0,1)
	local cam=workspace.CurrentCamera
	local cabin=cam and seat and (cam.CFrame.Position-seat.Position).Magnitude<4 and 1-tune.Cabin/100 or 1
	X.lastDemand = demand
	local pitch = ({ Stock = 1, Deep = 0.78, Race = 1.16, Quiet = 0.95 })[tune.Sound]
	local custom=X.customLoop(silent,r,demand,cabin,pitch,shift)
	
for o, t in pairs(X.audio) do
		if not o.Parent then
			X.audio[o] = nil
		else
			local replace=custom and o.Looped and t.role~="blower" and t.role~="turbo"
            local change = silent or replace or (o.Looped and (tune.Mixer or shift or tune.Sound ~= "Stock"))
			if change then
				if not t.changed then
					t.volume = o.Volume
					t.pitch = o.PlaybackSpeed
				end
				t.changed = true
				o.Volume = (silent or replace) and 0 or t.volume * (shift and 0.3 or tune.Sound == "Quiet" and 0.35 or 1)
				if not silent and not replace then
					local gain, rate = 1,1
					if tune.Mixer then
						gain,rate=.45+.29*r+.26*demand,.76+.68*r
						if t.role=="idle" then gain,rate=math.clamp(1.5-r*3,0,1),.9+r*.5
						elseif t.role=="turbo" then gain,rate=math.clamp(psi/14,0,1),.65+.8*r
						elseif t.role=="blower" then gain,rate=r,.55+1.1*r
						elseif t.role=="pipe" then gain=.38+.62*math.max(demand,.6*r) end
						o.Volume=t.volume*gain*cabin*(shift and .3 or tune.Sound=="Quiet" and .35 or 1)
					end
					o.PlaybackSpeed = math.clamp(t.pitch * pitch * rate * (shift and 0.84 or 1),.05,4)
				end
			elseif t.changed then
				o.Volume = t.volume
				o.PlaybackSpeed = t.pitch
				t.changed = false
			end
			if pop and t.pop and not o.Looped and o.IsLoaded and o.Volume>0 then
				native=native or o
			elseif lift and tune.Mixer and t.bov and psi>3 and not o.Looped then
				o:Play()
			end
		end
	end
	for o, v in pairs(X.fx) do
		if not o.Parent then
			X.fx[o] = nil
		elseif silent then
			o.Enabled = false
			if o:IsA("ParticleEmitter") then
				o:Clear()
			end
		elseif X.muted then
			o.Enabled = v
		elseif pop and (tune.TailMode=='Auto' or (tune.TailMode~='Audio only' and X.tipCount==0)) and o:IsA('ParticleEmitter') then
			hasEmitter=true
			o:Emit(8)
		end
	end
	if pop then
		if not hasEmitter then
			for i=1,X.tipCount do X.tail[i].Flash:Emit(6) end
		end
		local src=X.clip.IsLoaded and X.clip or native
		if src and tune.PopVolume>0 and not src.IsPlaying then
			if src==X.clip then
				src.Volume=tune.PopVolume/100*cabin*(tune.Sound=='Quiet' and .35 or 1)
				src.PlaybackSpeed=.93+.14*r
			end
			src:Play()
		end
	end
	X.muted = silent
end

-- Chassis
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

-- Instruments
-- Race instruments: pooled graphics, no changes to Lighting or camera ownership.
do
 local peak,braking,stopM,stopT,stats,dot
 local layer=make('Frame',gui,{BackgroundTransparency=1,Size=UDim2.fromScale(1,1),Visible=false})
 local lamps,lines={},{}
 for i=1,14 do
  local light=panel(layer,i<=7 and rgb(73,235,159) or i<=11 and orange or red,UDim2.fromOffset(13,6))
  light.Position=UDim2.new(.5,(i-8)*16,0,18);lamps[i]=light
 end
 local info=text('TextLabel',layer,'',UDim2.fromOffset(300,25))
 info.Position=UDim2.new(.5,-150,0,29);info.TextXAlignment=Enum.TextXAlignment.Center
 local marker=panel(layer,red,UDim2.fromOffset(7,7))
 local gas=panel(layer,rgb(60,225,145),UDim2.new());local brakeBar=panel(layer,red,UDim2.new())
 for i=1,20 do
  local l=panel(layer,i%4==0 and red or rgb(245,245,245),UDim2.fromOffset(28,2))
  l.AnchorPoint=Vector2.new(.5,.5);lines[i]=l
 end
 function X.clearPeaks()
  peak={speed=0,acc=0,lat=0,decel=0,rev=0,shifts=0};braking=nil;stopM=nil;stopT=nil
  layer.Visible=false
 end
 X.clearPeaks()
 function X.racePage()
  local canvas=item(panel(scroll,ink,UDim2.new(1,-6,0,140)))
  local grid=panel(canvas,gray,UDim2.fromOffset(124,124));grid.Position=UDim2.new(.5,-62,0,8);round(grid,62)
  panel(grid,ink,UDim2.new(1,0,0,2)).Position=UDim2.fromScale(0,.5)
  panel(grid,ink,UDim2.new(0,2,1,0)).Position=UDim2.fromScale(.5,0)
  dot=panel(grid,red,UDim2.fromOffset(10,10));dot.AnchorPoint=Vector2.new(.5,.5)
  stats=label('',228)
 end
 function X.raceStep(s,dt,brake,load,limit,dyno)
  if dyno then braking=nil;layer.Visible=false;return end
  local v=s.AssemblyLinearVelocity*METERS
  local speed=v.Magnitude*3.6
  local f=v:Dot(s.CFrame.LookVector)
  peak.speed=math.max(peak.speed,speed);peak.acc=math.max(peak.acc,X.longG);peak.decel=math.max(peak.decel,-X.longG)
  peak.lat=math.max(peak.lat,math.abs(X.latG));peak.rev=math.max(peak.rev,rpm)
  if peak.gear and peak.gear>0 and gear>0 and peak.gear~=gear then peak.shifts+=1 end
  peak.gear=gear
  if dt>.25 or f<-.4 then braking=nil
  elseif braking then
   braking.m+=math.max(0,braking.v+f)*.5*dt;braking.v=f;braking.t+=dt
   if f<.28 then stopM,stopT=braking.m,braking.t;braking=nil elseif not brake then braking=nil end
  elseif brake and f>5 then braking={m=0,t=0,v=f} end
  peak.gas=brake and 0 or load;peak.brake=brake and load or 0
  peak.yaw=math.deg(s.AssemblyAngularVelocity:Dot(s.CFrame.UpVector))
  peak.slip=math.deg(math.atan2(v:Dot(s.CFrame.RightVector),math.max(1,math.abs(f))))
  layer.Visible=tune.TrackFX and not root.Visible and not pending and not X.off
  if not layer.Visible then return end
  local r=rpm/limit
  for i,l in ipairs(lamps) do l.BackgroundTransparency=r>=.48+i*.034 and 0 or .83 end
  info.Text=('%s  •  %03d km/h  %s %s'):format(X.gearName(),speed,tcsActive and 'TCS' or '',absActive and 'ABS' or '')
  info.TextColor3=r>.94 and red or rgb(255,255,255)
  marker.Position=UDim2.new(.5,math.clamp(X.latG,-2,2)*52-3,0,62)
  gas.Position=UDim2.new(.5,4,0,74);gas.Size=UDim2.fromOffset(104*peak.gas,4)
  brakeBar.Position=UDim2.new(.5,-4-104*peak.brake,0,74);brakeBar.Size=UDim2.fromOffset(104*peak.brake,4)
  local strength=(tune.Vision~='Off' and not tune.LiteFX and tune.FlatLines) and math.clamp((speed-95)/135,0,1) or 0;local now=os.clock()
  for i,l in ipairs(lines) do
   l.Visible=strength>0
   if l.Visible then
    local z=(now*(.52+strength)+i*.618)%1
    local side=i%2==0 and 1 or -1
    local y=((i*7)%11-5)*.08
    l.Position=UDim2.fromScale(.5+side*(.34+.19*z),.5+y*(.72+.5*z))
    l.Rotation=side*40*y;l.Size=UDim2.fromOffset(16+55*z,2)
    l.BackgroundTransparency=1-.38*strength*math.sin(z*math.pi)
   end
  end
 end
 function X.raceDisplay()
  if not stats or not stats.Parent then return end
  local x,y=X.latG or 0,X.longG or 0
  local norm=math.max(2,math.sqrt(x*x+y*y))
  dot.Position=UDim2.fromScale(.5+.45*x/norm,.5-.45*y/norm)
  stats.Text=table.concat({L('G CIRCLE   /   2 G','دایره شتاب   /   ۲ جی'),
   L('Peak','اوج')..('   %.1f km/h  •  %.0f RPM'):format(peak.speed,peak.rev),
   ('G   +%.2f  /  −%.2f   •   ↔ %.2f'):format(peak.acc,peak.decel,peak.lat),
   L('Yaw / slip','چرخش / لغزش')..('   %+.1f°/s   %+.1f°'):format(peak.yaw or 0,peak.slip or 0),
   L('Gas / brake','گاز / ترمز')..('   %.0f%%  /  %.0f%%'):format(100*(peak.gas or 0),100*(peak.brake or 0)),
   L('Last stop','توقف اخیر')..(stopM and ('   %.1f m • %.2f s'):format(stopM,stopT) or '   —'),
   L('Shifts','تعویض‌ها')..('   %d   /   %s'):format(peak.shifts,X.shiftReason or '—'),
   L('Brake heat','گرمای ترمز')..('   %.0f%%    •   %.1f PSI'):format(brakeHeat*100,boost)},'\n')
 end
 function X.hideTrack() layer.Visible=false;braking=nil end
end

-- Apex / session telemetry. Elapsed times interpolate crossings between physics samples.
do
	local best,run,history={},{},{}
	local velocity,period,frames,fps=nil,0,0,0
	local ui,bars,lines=nil,{},nil
	local milestones={mph60=26.8224,mph100=44.704,km200=200/3.6}
	local function reset()
		run={v=0,dist=0,elapsed=0}
	end
	reset()
	function X.splitStep(dt,v,blocked)
		if blocked or dt>.3 or dt<=0 or v<-.4 then reset(); return end
		v=math.max(0,v)
		if v<.14 then reset();run.armed=true;return end
		if run.armed then run.armed=false;run.active=true end
		local old=run.v
		run.v=v
		local function mark(k,value)
			run[k]=value
			best[k]=math.min(best[k] or math.huge,value)
		end
		local function crossing(target)
			return run.elapsed+dt*(target-old)/(v-old)
		end
		if run.active then
			for key,target in pairs(milestones) do
				if not run[key] and old<target and v>=target then mark(key,crossing(target)) end
			end
		end
		local hundred=100/3.6
		if old<hundred and v>=hundred and (run.active or old>0) then
			run.start100=crossing(hundred)
			if run.active and not run.sprint then mark("sprint",run.start100) end
		elseif v<hundred then run.start100=nil end
		if run.start100 and old<2*hundred and v>=2*hundred then
			mark("roll",crossing(2*hundred)-run.start100);run.start100=nil
		end
		if run.active and not run.quarter then
			local step=dt*(old+v)*.5
			if not run.eighth and run.dist+step>=201.168 then mark("eighth",run.elapsed+dt*(201.168-run.dist)/step) end
			if run.dist+step>=402.336 then mark("quarter",run.elapsed+dt*(402.336-run.dist)/step) end
			run.dist+=step
		end
		run.elapsed+=dt
	end
	function X.tireStep(t,dt,work,long,lat)
		t.temp=math.clamp(t.temp+dt*(work*13-(t.temp-25)*.048),25,165)
		if not tune.ThermalGrip then t.factor=1;return end
		local load=math.clamp((t.front and -1 or 1)*long*.06-t.side*lat*.045,-.11,.11)
		local thermal=math.clamp(1.035-math.abs(t.temp-80)*.0027,.82,1.035)
		t.factor=math.round(100*thermal*(1+load))*.01
	end
	local function clearFX(t)
		if t.smoke then t.smoke:Destroy();t.smoke=nil end
		if t.glow then t.glow:Destroy();t.glow=nil end
	end
	local function wheelFX(w,t,work)
		if tune.LiteFX or not w.Parent then clearFX(t);return end
		local smoking=tune.SmokeFX and work>.37
		if smoking and not t.smoke then
			t.smoke=make("ParticleEmitter",w,{Name="STG_TireMist",Texture="rbxasset://textures/particles/smoke_main.dds",
				Lifetime=NumberRange.new(.4,.82),Speed=NumberRange.new(1,3),Rate=0,Acceleration=Vector3.new(0,3,0),
				SpreadAngle=Vector2.new(180,180),Size=NumberSequence.new(.55,3.4),Transparency=NumberSequence.new(.68,1),Color=ColorSequence.new(rgb(190,187,187))})
		end
		if t.smoke then t.smoke.Rate=smoking and math.min(32,work*23) or 0 end
		local glow=tune.GlowFX and math.clamp((brakeHeat-.45)*2,0,1) or 0
		if glow>0 and not t.glow then
			t.glow=make("PointLight",w,{Name="STG_BrakeHeat",Range=3,Color=rgb(255,46,8),Shadows=false})
		end
		if t.glow then t.glow.Brightness=glow*2;t.glow.Enabled=glow>0 end
	end
	function X.resetRun()
		X.clearPeaks()
		for _,t in pairs(tires) do clearFX(t) end
		velocity,period,X.longG,X.latG,X.blipping=nil,0,0,0,false
		table.clear(history);reset()
	end
	function X.updateRun(s,dt,dyno,brake)
		local v=s.AssemblyLinearVelocity*METERS
		local forward=v:Dot(s.CFrame.LookVector)
		X.splitStep(dt,forward,dyno or gear<0 or #axles==0)
		local a=velocity and (v-velocity)/math.max(dt,.001)/9.81 or Vector3.zero
		velocity=v
		local k=1-math.exp(-dt*9)
		X.longG+=(math.clamp(a:Dot(s.CFrame.LookVector),-4,4)-X.longG)*k
		X.latG+=(math.clamp(a:Dot(s.CFrame.RightVector),-4,4)-X.latG)*k
		period+=dt
		if period<.095 then return end
		local step=math.min(period,.25);period=0
		table.insert(history,X.longG);if #history>60 then table.remove(history,1) end
		local lateral=math.abs(v:Dot(s.CFrame.RightVector))
		for _,a in ipairs(axles) do
			local t=tires[a.wheel]
			if t and a.wheel.Parent then
				t.slip=a.slip or 0
				local sliding=math.abs(t.slip)*math.max(4,a.ground or 0)+lateral*.55
				local work=math.clamp((sliding-1.3)/10,0,1.8)
				X.tireStep(t,step,work+(brake and brakeHeat*.12 or 0),X.longG,X.latG)
				if not t.fxFailed then
					local ok,err=pcall(wheelFX,a.wheel,t,work)
					if not ok then t.fxFailed=true;clearFX(t);warn("STG wheel effects:",err) end
				end
			end
		end
	end
 local window,sorted,cursor={},{},0
 listen(Run.RenderStepped,function(dt)
  cursor=cursor%180+1;window[cursor]=dt
  frames+=1;fps+=dt
  if fps>=.5 then
   X.fps=math.round(frames/fps);frames,fps=0,0
   table.clear(sorted);table.move(window,1,#window,1,sorted);table.sort(sorted)
   X.p95=1000*sorted[math.ceil(#sorted*.95)]
  end
 end)
	function X.telePage()
		ui=label("",84)
		X.racePage()
		label(L("LONGITUDINAL G   /   ±2 G   •   ~6 s", "شتاب طولی   /   ±۲ جی   •   حدود ۶ ثانیه"))
		local graph=item(panel(scroll,ink,UDim2.new(1,-6,0,104)))
		panel(graph,gray,UDim2.new(1,0,0,1)).Position=UDim2.fromScale(0,.5)
		bars={}
		for i=1,60 do bars[i]=panel(graph,red,UDim2.new()) end
		lines=label("",310)
		action(L("Reset session bests", "پاک کردن رکوردهای جلسه"),gray,function() table.clear(best);reset();X.clearPeaks() end)
		label(L("Stop fully to arm. Straight-line estimates; Dyno runs excluded. Best times span vehicles until reset.","برای شروع کاملاً توقف کنید. زمان‌ها تخمینی و ویژه مسیر مستقیم‌اند. رکوردها میان خودروها مشترک‌اند و داینو محاسبه نمی‌شود."),84)
	end
	function X.showTelemetry()
		if not ui or not ui.Parent or not root.Visible then return end
		X.raceDisplay()
		ui.Text=seat and ("%s   •   %d FPS\n%s %+.2f G    /    %s %+.2f G"):format(car.Name,X.fps or 0,L("Long","طولی"),X.longG,L("Lat","عرضی"),X.latG) or L("Waiting for a driver seat", "در انتظار راننده")
  if seat then ui.Text..=('\nP95 • %.1f ms   /   %s'):format(X.p95 or 0,tune.Vision) end
		for i,b in ipairs(bars) do
			local v=math.clamp(history[i+#history-60] or 0,-2,2)*.245
			b.BackgroundColor3=v>=0 and rgb(245,240,240) or red
			b.Position=UDim2.fromScale((i-1)/60,.5-math.max(0,v));b.Size=UDim2.new(1/60,-1,math.abs(v),0)
		end
		local function sec(v) return v and ("%.2fs"):format(v) or "—" end
		local rows={L("RUN    /    SESSION BEST", "دور فعلی   /   بهترین زمان")}
		for i,key in ipairs({"mph60","mph100","sprint","km200","roll","eighth","quarter"}) do
			table.insert(rows,({"0–60 mph","0–100 mph","0–100 km/h","0–200 km/h","100–200 km/h","201 m","402 m"})[i].."     "..sec(run[key]).."   /   "..sec(best[key]))
		end
		table.insert(rows,L("SLIP   /   EST. TEMP", "لغزش   /   دمای تخمینی"))
		local wheels={}
		for _,t in pairs(tires) do table.insert(wheels,("%s%s   %+.0f%%    %.0f°C"):format(t.front and "F" or "R",t.side>0 and "R" or "L",(t.slip or 0)*100,t.temp)) end
		table.sort(wheels);lines.Text=table.concat(rows,"\n").."\n"..table.concat(wheels,"\n")
	end
end

-- Garage
-- Private inspection bay. Only visual copies enter the WorldModel; never move the live rig.
do
	local cas=game:GetService('ContextActionService')
	local starter=game:GetService('StarterGui')
	local chat=game:GetService('TextChatService')
	local bindName='STG52GarageControls'
	local function chatOff(g)
		g.chat={}
		for _,name in ipairs({'ChatInputBarConfiguration','ChatWindowConfiguration','BubbleChatConfiguration'}) do
			pcall(function()
				local obj=chat:FindFirstChildOfClass(name)
				if obj then g.chat[obj]=obj.Enabled; obj.Enabled=false end
			end)
		end
		pcall(function()
			g.core=starter:GetCoreGuiEnabled(Enum.CoreGuiType.Chat)
			starter:SetCoreGuiEnabled(Enum.CoreGuiType.Chat,false)
		end)
	end
	function X.exitGarage()
		local g=garage
		if not g then return end
		garage=nil
		cas:UnbindAction(bindName)
		if g.core~=nil then pcall(function() starter:SetCoreGuiEnabled(Enum.CoreGuiType.Chat,g.core) end) end
		for o,v in pairs(g.chat or {}) do pcall(function() o.Enabled=v end) end
		if g.view then g.view:Destroy() end
		if g.exit then g.exit:Destroy() end
		if g.sheet then g.sheet:Destroy() end
		if pending then pending=nil; hint.Visible=false end
		pedal,shiftTime,shiftLock,boost,stallTime=0,0,0,0,0
		X.waitRelease=true
		X.slide=0
		X.resetRun()
		X.resetPlot()
		if not closing then
			root.Visible=true; resizeGrip.Visible=true; fitMenu(); draw(true)
		end
	end
	local function frame(g)
		local size=g.view.AbsoluteSize
		local aspect=math.clamp(size.X/math.max(1,size.Y),.25,1.5)
		local dir=Vector3.new(math.sin(g.yaw),.34,-math.cos(g.yaw)).Unit
		local dist=g.span*(.55+1.72/aspect)*(g.zoom or 1)
		local aim=g.center-Vector3.yAxis*(dist*.075)
		for wall,normal in pairs(g.walls) do wall.Transparency=normal:Dot(dir)>0 and 1 or 0 end
		g.cam.CFrame=CFrame.lookAt(aim+dir*dist,aim)
	end
	local function build(g)
		g.view=make('ViewportFrame',gui,{BackgroundColor3=rgb(26,29,35),BorderSizePixel=0,
			Ambient=rgb(182,185,190),LightColor=rgb(255,250,246),LightDirection=Vector3.new(-.4,-1,.55)})
		g.cam=make('Camera',g.view,{FieldOfView=39})
		g.view.CurrentCamera=g.cam
		g.world=make('WorldModel',g.view,{})
		local model=make('Model',g.world,{Name='Preview'})
		g.model=model
		local roots={}
		for _,a in ipairs(axles) do
			local r=a.wheel.AssemblyRootPart
			if r and r~=seat.AssemblyRootPart then roots[r]=a end
		end
		for _,p in ipairs(car:GetDescendants()) do
			if p:IsA('BasePart') and not (player.Character and p:IsDescendantOf(player.Character)) and p.Archivable and (p.Transparency<1 or tires[p]) and (p.Position-seat.Position).Magnitude<60 then
				local q=p:Clone()
				if q then
					for _,c in ipairs(q:GetChildren()) do
						if c:IsA('DataModelMesh') or c:IsA('Decal') or c:IsA('SurfaceAppearance') then c:ClearAllChildren() else c:Destroy() end
					end
					q.CanCollide=false; q.CanTouch=false; q.CanQuery=true; q.LocalTransparencyModifier=0
					q.CFrame=seat.CFrame:ToObjectSpace(p.CFrame)
					q.Parent=model
					g.map[q]=p
					local a=roots[p.AssemblyRootPart]
					if a then table.insert(g.rotors,{q,a,a.wheel.CFrame:ToObjectSpace(p.CFrame)}) end
				end
			end
		end
		assert(next(g.map),'No preview parts')
		local cf,size=model:GetBoundingBox()
		g.center=cf.Position; g.span=math.max(size.X,size.Y,size.Z,4)
		local floor=cf.Y-size.Y/2
		g.walls={}
		local function panelAt(pos,sz,color)
			return make('Part',g.world,{Size=sz,CFrame=CFrame.new(pos),Color=color,Material=Enum.Material.SmoothPlastic,CanCollide=false,CanQuery=false})
		end
		local m=g.span
		local base=Vector3.new(cf.X,floor,cf.Z)
		panelAt(base-Vector3.yAxis*.1,Vector3.new(m*6,.2,m*6),rgb(54,58,67))
		for _,side in ipairs({-1,1}) do
			local white=rgb(38,41,49)
			g.walls[panelAt(base+Vector3.new(0,m,side*2*m),Vector3.new(4*m,2*m,.1),white)]=Vector3.zAxis*side
			g.walls[panelAt(base+Vector3.new(side*2*m,m,0),Vector3.new(.1,2*m,4*m),white)]=Vector3.xAxis*side
			panelAt(base+Vector3.new(side*size.X*.4,.005,0),Vector3.new(.08,.01,m*1.25),rgb(185,32,50))
		end
				-- Cutaway workshop: each wall and its trim fade out together on the camera side.
		local V=Vector3.new
		local function detail(x,y,z,w,h,d,col,normal)
			local p=panelAt(base+V(x,y,z)*m,V(w,h,d)*m,col)
			p.Anchored=true
			if normal then g.walls[p]=normal end
			return p
		end
		local steel,black,led=rgb(91,99,110),rgb(18,19,24),rgb(235,244,255)
		for _,side in ipairs({-1,1}) do
			local nx,nz=Vector3.xAxis*side,Vector3.zAxis*side
			for _,h in ipairs({.16,.72}) do
				local col=h<.5 and red or led
				detail(side*1.97,h,0,.018,.036,3.98,col,nx)
				detail(0,h,side*1.97,3.98,.036,.018,col,nz)
			end
			for j=-3,3 do
				detail(1.95*side,.43,j*.54,.03,.86,.045,steel,nx)
				detail(j*.54,.43,1.95*side,.045,.86,.03,steel,nz)
			end
			detail(0,.32,1.92*side,1.12,.64,.04,black,nz)
			for j=1,9 do detail(0,j*.063,1.89*side,1.07,.054,.014,steel,nz) end
			detail(side*1.78,.125,0,.22,.25,.95,red,nx)
			for j=1,4 do detail(side*1.66,j*.048,0,.03,.035,.88,black,nx) end
			for j=1,7 do
				detail(0,.0001,j*side*.25,4,.0002,.002,steel)
				detail(j*side*.25,.0001,0,.002,.0002,4,steel)
			end
		end
		g.drums={}
		for _,a in ipairs(axles) do
			local pos=seat.CFrame:PointToObjectSpace(a.wheel.Position)-base
			local x,z=pos.X/m,pos.Z/m
			detail(x,.004,z,.21,.008,.26,black)
			for _,side in ipairs({-1,1}) do
				detail(x+.1*side,.018,z,.012,.036,.26,red)
				local p=detail(x,-.009,z+.056*side,.175,.091,.091,steel)
				p.Shape=Enum.PartType.Cylinder
				local line=detail(x,0,z,.17,.004,.009,led)
				table.insert(g.drums,{line,p.CFrame,a.front})
			end
		end
		
g.exit=btn(gui,L('Exit Garage','خروج از گاراژ'),UDim2.fromOffset(130,36),orange,X.exitGarage)
		g.exit.Position=UDim2.new(1,-144,0,14); g.exit.ZIndex=5
		g.sheet=panel(gui,ink,UDim2.new(.33,0,.23,0))
		g.sheet.AnchorPoint=Vector2.one; g.sheet.Position=UDim2.new(1,-12,1,-12); g.sheet.ZIndex=5
		edge(g.sheet,orange); X.garageGraph(g.sheet)
		g.info=text('TextLabel',g.sheet,'',UDim2.new(.78,0,0,64)); g.info.TextColor3=rgb(255,255,255)
		g.info.Position=UDim2.new(-.79,0,1,-64)
		fitMenu(); frame(g)
		g.view:GetPropertyChangedSignal('AbsoluteSize'):Connect(function() frame(g) end)
		chatOff(g)
		cas:BindActionAtPriority(bindName,function() return Enum.ContextActionResult.Sink end,false,4000,
			Enum.KeyCode.W,Enum.KeyCode.S,Enum.KeyCode.A,Enum.KeyCode.D,Enum.KeyCode.Slash,Enum.KeyCode.P,
			Enum.KeyCode.Up,Enum.KeyCode.Down,Enum.KeyCode.Left,Enum.KeyCode.Right)
		resizeGrip.Visible=false
		draw(true)
	end
	function X.toggleGarage()
		if garage then X.exitGarage(); return end
		if not seat or not car or #axles==0 or seat.AssemblyLinearVelocity.Magnitude>.5 or X.checkDyno(0) then
			footer.Text=L('Sit as driver, stop on level ground and disconnect Dyno.','روی زمین صاف پشت فرمان توقف و داینو را قطع کنید.')
			return
		end
		garage={map={},rotors={},yaw=.72,spin=0,sweep=0,clock=0,origin=seat.Position}
		local ok,err=pcall(build,garage)
		if not ok then warn('STG garage:',err); X.exitGarage() end
	end
	listen(UIS.InputBegan,function(i)
		if garage and not pending and i.Position.X>=garage.view.AbsolutePosition.X and (i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch) then
			garage.drag=i; garage.x=i.Position.X
		end
	end)
	listen(UIS.InputChanged,function(i)
		local g=garage
		if g and i.UserInputType==Enum.UserInputType.MouseWheel and i.Position.X>=g.view.AbsolutePosition.X then
            g.zoom=math.clamp((g.zoom or 1)-i.Position.Z*.08,.72,1.45);frame(g)
        end
        
if g and g.drag and (i==g.drag or i.UserInputType==Enum.UserInputType.MouseMovement) then
			g.yaw+=(i.Position.X-g.x)*.009; g.x=i.Position.X; frame(g)
		end
	end)
	listen(UIS.InputEnded,function(i) if garage and garage.drag==i then garage.drag=nil end end)
	function X.garagePick(pos)
		local g=garage
		local size=g.view.AbsoluteSize
		local cursor=Vector2.new(pos.X,pos.Y)-g.view.AbsolutePosition
		local scale=2*math.tan(math.rad(g.cam.FieldOfView*.5))/size.Y
		local ray=g.cam.CFrame:VectorToWorldSpace(Vector3.new((cursor.X-size.X/2)*scale,(size.Y/2-cursor.Y)*scale,-1))
		local hit=g.world:Raycast(g.cam.CFrame.Position,ray*1000)
		return hit and g.map[hit.Instance]
	end
	function X.bench(dt)
		local g=garage
		local hold=not stalled and not pending and not UIS:GetFocusedTextBox() and UIS:IsKeyDown(Enum.KeyCode.W)
		local idle=(ev() or stalled) and 0 or tune.Idle
		local limit=ev() and 18000 or math.max(1200,tune.RevLimit)
		if g.preset~=tune.EnginePreset then g.preset=tune.EnginePreset; g.sweep=0; X.resetPlot() end
		if hold and not g.hold then X.resetPlot(); g.sweep=0 end
		g.hold=hold
		g.sweep=math.clamp(g.sweep+dt*(hold and .17 or -.65),0,1)
		local rev=idle+(limit-idle)*g.sweep
		local h,t=rating(pressure())
		local torque=math.min(t*X.powerCurve(rev,limit,0),h*7120.91/math.max(1,rev))
		local power=torque*rev/7120.91
		if hold then X.sample(rev,power,torque,limit) end
		g.info.Text=L('W  /  Simulated pull','W  /  تست شبیه‌سازی')..('\n%d RPM\n%.0f HP   /   %.0f Nm'):format(math.round(rev),hold and power or 0,hold and torque or 0)
		local spin=math.max(.25,g.sweep)*18
		g.spin=(g.spin+dt*((hold or g.sweep>0) and spin or 0))%(2*math.pi)
		for _,a in ipairs(axles) do
			if a.h.Parent then
				a.h[a.modeKey]=Enum.ActuatorType.Motor; a.h.AngularVelocity=0; a.h.MotorMaxTorque=math.max(5000,rigKg*5)
			end
		end
		g.clock+=dt
		if g.clock>=.08 then
			g.clock=0
			for q,p in pairs(g.map) do
				if p.Parent then q.Color=p.Color; q.Material=p.Material; q.CFrame=seat.CFrame:ToObjectSpace(p.CFrame) end
			end
		end
		for _,d in ipairs(g.drums) do
            local spin=X.isDriven(d[3],false) and g.spin*2 or 0
            d[1].CFrame=d[2]*CFrame.Angles(spin,0,0)*CFrame.new(0,g.span*.046,0)
        end
        X.sound(hold and 1 or 0,false,rev,limit,0)
        
for _,r in ipairs(g.rotors) do
			local a=r[2]
			if a.wheel.Parent and X.isDriven(a.front,tune.EasyDrift and tune.Assist>0) then
				local c=seat.CFrame:ToObjectSpace(a.wheel.CFrame)
				r[1].CFrame=CFrame.new(c.Position)*CFrame.Angles(-g.spin,0,0)*c.Rotation*r[3]
			end
		end
		if (seat.Position-g.origin).Magnitude>1 or seat.AssemblyLinearVelocity.Magnitude>3 then X.exitGarage() end
	end
end

-- Drive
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

end)
