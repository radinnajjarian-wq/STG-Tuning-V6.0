-- Headless boot smoke test only. Does not model Roblox physics, GUI layout or rendering.
local closed,active,exit=0,0,nil
local function dummy() end
local stub={X=1280,Y=720,Scale=0,Offset=0}
setmetatable(stub,{__index=function() return stub end,__call=function() return stub end})
local Enum,UDim,UDim2,Vector2,Vector3,Color3,ColorSequence,ColorSequenceKeypoint,NumberSequence,NumberSequenceKeypoint,Font,CFrame,BrickColor,Rect=stub,stub,stub,stub,stub,stub,stub,stub,stub,stub,stub,stub,stub,stub
local NumberRange,PhysicalProperties,RaycastParams,TweenInfo=stub,stub,stub,stub
local task={defer=dummy}
local function connect()
 active+=1
 return {Disconnect=function() active-=1 end}
end
local engine=setmetatable({Connect=connect,FindFirstChild=dummy},{__index=function(t) return t end,__call=function(t) return t end})
local game,workspace=engine,engine
local Instance={new=function(kind)
 local o={GetChildren=function() return {} end,GetDescendants=function() return {} end,ClassName=kind,Destroy=function() if kind=='ScreenGui' then closed+=1 end end}
 o.Activated={Connect=function(_,f) if o.Text=='×' then exit=f end end}
 return setmetatable(o,{__index=function() return stub end})
end}
local warn=function(...) error(...) end
-- INSERT CLIENT
assert(exit and active>0,'missing close button or engine listeners')
exit();assert(closed==2 and active==0,'incomplete shutdown')
