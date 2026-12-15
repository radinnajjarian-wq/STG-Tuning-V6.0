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
