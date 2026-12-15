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
