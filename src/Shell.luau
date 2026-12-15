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

