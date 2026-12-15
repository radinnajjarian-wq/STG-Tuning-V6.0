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
