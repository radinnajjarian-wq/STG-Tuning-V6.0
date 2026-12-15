return function(X,tune,springs,METERS)
-- Ride controller: no changes to hard stops, no cumulative lowering.
do
 local function approach(now,target,limit)
  return now+math.clamp(target-now,-limit,limit)
 end
 function X.rideStep(p,b,dt,speed,air)
  local stock=b.stock
  if stock<=.001 or not p.Enabled or not p.Attachment0 or not p.Attachment1 then return end
  dt=math.clamp(dt,0,.05)
  local low,high=stock*.65,stock*1.40
  if p.LimitsEnabled then
   if b.max<=b.min or stock<b.min or stock>b.max then low,high=stock,stock
   else
    low=math.max(low,stock-(stock-b.min)*.80)
    high=math.min(high,stock+(b.max-stock)*.80)
   end
  end
  local u=math.clamp(tune[b.key]/100,-1,1)
  local normal=stock+u*(u<0 and stock-low or high-stock)
  local target=math.max(low,normal-stock*tune.AirDrop*.01*air)
  if p.LimitsEnabled and (stock<b.min or stock>b.max) then target=stock end
  local length=p.CurrentLength
  local floor=p.LimitsEnabled and b.min or 0
  local clearance=(length-floor)/stock
  local guard=math.clamp((.14-clearance)/.12,0,1)
  if clearance<.1 then target=math.max(stock,target) end
  local profile=X.springProfiles[tune.Springs] or X.springProfiles.Stock
  local i=b.key=='FrontDrop' and 1 or 2
  local k=tune.SpringRate*profile[i]
  if X.pack.soft then k*=.82+.10*math.clamp(speed/35,0,1)+.22*guard end
  k=math.clamp(k,.75+.25*guard,2.25)
  local d=math.clamp(tune.Damper*profile[i+2]*math.sqrt(k),.82,2.2)
  if tune.ActiveDamping then
   local load=math.clamp(math.abs(X.latG or 0)*.65+math.abs(X.longG or 0)*.35,0,1)
   d=math.min(2.2,d*(1+.16*load+.10*math.clamp(speed/55,0,1)))
  end
  p.Stiffness=approach(p.Stiffness,b.rate*k,b.rate*dt*1.3)
  p.Damping=approach(p.Damping,b.damp*d,b.damp*dt*1.5)
  p.FreeLength=approach(p.FreeLength,target,stock*dt*(X.rocket and .22 or .095))
 end
 function X.suspensionStep(dt,s)
  local speed=s.AssemblyLinearVelocity.Magnitude*METERS
  if speed>.6 or X.range~=1 then X.bag=false end
  X.airTravel=approach(X.airTravel or 0,X.bag and 1 or 0,math.min(dt,.05)*.7)
  for p,b in pairs(springs) do if p.Parent then X.rideStep(p,b,dt,speed,X.airTravel) end end
 end
end

end
