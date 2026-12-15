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
