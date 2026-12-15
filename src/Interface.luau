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
