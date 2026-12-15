return function(X,tune,METERS)
-- Closed-track assist: ramp the longitudinal velocity only. Never teleport or correct collisions.
function X.hyperTarget(t)
 return t<=.2 and 300*t or math.min(1000,60+940*(t-.2)/22.8)
end
function X.hyperStep(dt,s,enabled)
 if not enabled or not X.pack.xyz or not tune.Hyper or s.CFrame.UpVector.Y<.8 then X.launch=nil;return end
 local f=s.CFrame.LookVector*Vector3.new(1,0,1)
 if f.Magnitude<.7 then X.launch=nil;return end
 f=f.Unit
 local mph=s.AssemblyLinearVelocity:Dot(f)*METERS/.44704
 if not X.launch and math.abs(mph)>2 then return end
 if X.launch and mph<(X.lastMph or 0)-45 then X.launch=nil;return end
 X.launch=math.min(23,(X.launch or 0)+math.min(.1,dt))
 local delta=math.clamp(X.hyperTarget(X.launch)-mph,0,dt*320)
 X.lastMph=mph+delta
 if delta>0 then s:ApplyImpulse(f*(delta*.44704/METERS*s.AssemblyMass)) end
end

end
