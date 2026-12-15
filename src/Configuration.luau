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
