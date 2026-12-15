return function(X,tune,L)
-- Shift planner. Ratios are evaluated at current road speed before committing.
do
 local maps={Economy={.40,.78,.19,.86},Sport={.58,.91,.29,.72},Race={.78,.97,.42,.58}}
 local response=0
 function X.driverLoad(dt,load,braking)
  local input=braking and 0 or load
  response+=(input-response)*(1-math.exp(-dt*(input>response and 7 or 3)))
  return math.max(input,response)
 end
 function X.resetPlanner() response=0;X.shiftReason='—';X.tractionHold=false end
 function X.selectGear(g,rs,r,load,braking,lock)
  X.shiftReason=L('Cruise','حرکت عادی')
  local race=tune.Racing
  local m=maps[race and 'Race' or tune.Strategy] or maps.Sport
  local up=m[1]+(m[2]-m[1])*(braking and 0 or load)
  local floor=m[3]+(braking and .10 or 0)
  local function choose(n,why) X.shiftReason=why;return n end
  local push=tune.RedlineShift and not braking and load>=.80
  if push then up=.995 end
  -- The drive motor itself caps shaft speed, so shift just below its target.
  if g<#rs and r>=.995 and (not X.tractionHold or r>1.08) then
   return choose(g+1,push and L('Redline','ردلاین') or L('Limiter','محدودکننده'))
  end
  if X.tractionHold then return choose(g,L('Wheel slip','لغزش چرخ')) end
  if lock>0 then return choose(g,L('Shift lock','قفل تعویض')) end
  if math.abs(X.latG or 0)>tune.CornerHold*.01 and r>.22 then return choose(g,L('Corner hold','حفظ دنده در پیچ')) end
  if push and g<#rs and r>=.78 then return choose(g,L('Redline hold','انتظار ردلاین')) end
  if not braking and g<#rs and r>=up and r*rs[g+1]/rs[g]>floor+.035 then
   return choose(g+1,L('Upshift','دنده بالاتر'))
  end
  if g==1 then return g end
  local kick=not braking and load>m[4] and r<up*.63
  if not kick and r>=floor then return g end
  local best=g
  for j=g-1,math.max(1,g-(kick and 3 or 1)),-1 do
   local nextRPM=r*rs[j]/rs[g]
   if nextRPM>math.min(.94,up-.065) then break end
   best=j
   if nextRPM>=up*.77 then break end
  end
  if best==g then return g end
  return choose(best,kick and L('Kickdown','معکوس قدرتی') or braking and L('Engine brake','ترمز موتور') or L('Downshift','معکوس'))
 end
end

end
