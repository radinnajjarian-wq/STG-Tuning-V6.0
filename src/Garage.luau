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
