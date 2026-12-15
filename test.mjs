import {LuauState} from 'luau-web';
import fs from 'node:fs';
const s=await LuauState.createAsync();
const read=p=>fs.readFileSync(p,'utf8');
try {
 s.loadstring(read('dist/STG.client.lua'),'bundle',true);
 const boot=read('smoke.luau');
 await s.loadstring(boot.replace('-- INSERT CLIENT',()=>read('dist/STG.client.lua')),'Client smoke',true)();
 console.log('Mock client boot and shutdown passed');
 const K=read('src/STG-Kernel.lua');
 const source=read('dist/STG.rbxmx').match(/<ProtectedString name="Source">([\s\S]*?)<\/ProtectedString>/)[1].replaceAll('&lt;','<').replaceAll('&gt;','>').replaceAll('&amp;','&');
 const names=fs.readdirSync('src/modules');
 const resolver=`local providers={['STG-Kernel']=(function()\n${K}\nend)(),${names.map(n=>`['${n.slice(0,-4)}']=(function()\n${read('src/modules/'+n)}\nend)()`).join(',')}}
 local script={FindFirstChild=function(_,key) return providers[key] end};local require=function(m) return assert(m) end\n`;
 await s.loadstring(boot.replace('-- INSERT CLIENT',()=>resolver+source),'Studio smoke',true)();
 console.log('Studio mock module boot and shutdown passed');
 const modules=['Grip','Differential','Shift','Ride','Velocity','Power','Arcade','Launch'].map(name=>`local ${name}=(function()\n${read(`src/modules/STG-${name}.lua`)}\nend)()`).join('\n');
 await s.loadstring(modules+`\nlocal create=(function()\n${K}\nend)()
local calls,order=0,''
local signal={Connect=function(self,fn) self.fire=fn;return {Disconnect=function() order..='D' end} end}
local k=create({test=function(a) return a,a+1 end})
k.start(function()
 k.defer(function() order..='A' end); k.listen(signal,function() calls+=1 end);signal.fire()
 local a,b=k.install('test',3);assert(a==3 and b==4);assert(not pcall(k.install,'test'))
end)
signal.fire();assert(calls==1 and k.phase=='ready');k.stop();k.stop();signal.fire();assert(order=='DA' and calls==1)
for _,mode in ipairs({'unused','unknown','throw'}) do
 local k2=create({x=function() error('startup') end});local done=false
 assert(not pcall(k2.start,function() k2.defer(function() done=true end);if mode~='unused' then k2.install(mode=='throw' and 'x' or 'other') end end))
 assert(done and k2.phase=='stopped')
end
local x={range=4};Arcade(x);Power(x,{Camshafts='Street',Shape='Inline',Cylinders=4},function() return false end);Launch(x,{},.28)
assert(x.arcadeInput(-1,5) and x.range==4);assert(not x.arcadeInput(-1,0) and x.range==2)
assert(x.powerCurve(5200,10000,0)==1 and x.hyperTarget(.2)==60)
`,'Kernel tests',true)();
 console.log('Studio compile, lifecycle, rollback and service tests passed');
 const mock=`local Enum={CameraType={Scriptable='Scriptable'},Material={Neon=true}}
local n=0
local Instance={new=function(kind) if kind=='Part' then n+=1 end;return {Destroy=function() end} end}
local Vector3={new=function(...) return {...} end};local Color3={fromRGB=Vector3.new}
local marker={LookVector={Dot=function() return 1 end}};setmetatable(marker,{__mul=function() return marker end})
local CFrame={new=function() return marker end,Angles=function() return marker end}
`;
 await s.loadstring(mock+modules+`\nlocal X={springProfiles={Stock={1,1,1,1}},pack={}}
local t={Strategy='Sport',CornerHold=55,PedalMap='Linear',Response=100,SlipTarget=14,TCGain=100,AdaptiveTC=true,BrakeBias=60,AirDrop=30,SpringRate=1,Damper=1,Springs='Stock'}
Grip(X,t);Shift(X,t,function(a) return a end);Ride(X,t,{},.28);Differential(X,t)
local gears={3.6,2.4,1.8,1.3,1,.78}
local function shift(r) return X.selectGear(1,gears,r,1,false,0) end
assert(shift(.94)==2);t.RedlineShift=true;assert(shift(.94)==1 and shift(.995)==2)
X.tractionHold=true;assert(shift(.999)==1)
local w={slip=.45,ground=25};local cut=X.traction(w,.016,true)
w.slip=0;assert(cut<1 and X.traction(w,.016,true)>cut);assert(X.traction(w,.016,false)==1)
assert(math.abs(2*X.brakeShare(true,5,2)+3*X.brakeShare(false,5,2)-5)<.0001)
assert(X.brakeShare(true,2,2)==1)
assert(math.abs(X.pedal(X.pedal(0,1,.01),1,.01)-X.pedal(0,1,.02))<1e-6)
t.Drivetrain='AWD';t.Preload=20;t.AccelLock=30;t.FrontShare=40;t.Diff='Electronic'
local ax={};for i=1,4 do ax[i]={front=i<=2,driven=true,h={Parent=true},slip=.04*i} end
X.distribute(ax,false,4);assert(math.abs(ax[1].weight+ax[2].weight-1.6)<.001)
local p={FreeLength=10,CurrentLength=10,Enabled=true,Attachment0=true,Attachment1=true,Stiffness=1,Damping=1}
local b={stock=10,key='FrontDrop',min=8,max=12,rate=1,damp=1}
local function ride(v,expected) t.FrontDrop=v;for i=1,200 do X.rideStep(p,b,.05,0,0) end;assert(math.abs(p.FreeLength-expected)<.001) end
ride(-100,6.5);ride(100,14);p.LimitsEnabled=true;ride(-100,8.4);ride(100,11.6)
t.ActiveDamping=true;X.latG=1;ride(0,10);assert(p.Damping>1)
local frame,reset=Velocity(t);reset();frame(.01,nil,nil,0,0,0)
local cam={Parent=true,FieldOfView=70,CFrame=marker,ViewportSize={X=1280,Y=720}}
local car={Parent=true,CFrame=marker,AssemblyLinearVelocity={Magnitude=250}}
t.Vision='Attack';t.BodyMotion=60;t.FXStart=65;t.FOVRange=34;t.MotionFX=65;t.Streaks=80;t['Speed FOV']=true
for i=1,120 do frame(1/60,cam,car,i<50 and 2 or 3,.5,.3) end
assert(n==24 and cam.FieldOfView>90 and cam.FieldOfView<111)
t.Vision='Off';frame(.016,cam,car,3,0,0);assert(cam.FieldOfView==70)
t.LiteFX=true;t.Vision='Sport';frame(.05,cam,car,3,0,0);assert(n==24);reset()
`,'regression',true)();
 console.log('Bundle compiled; shift, grip, pedal, split, ride and mock camera checks passed');
} finally {s.destroy()}
