-- Normalized per-wheel forces; no added motor torque.
return function(X,tune)
 function X.brakeShare(front,n,nf)
  if nf==0 or nf==n then return 1 end
  local bias=tune.BrakeBias*.01
  return front and bias*n/nf or (1-bias)*n/(n-nf)
 end
 function X.traction(a,dt,enabled)
  if not enabled then a.cut=0;return 1 end
  local target=tune.SlipTarget*.01
  if tune.AdaptiveTC then
   target*=1+.32*math.clamp(1-(a.ground or 0)/14,0,1)-.25*math.clamp(math.abs(X.latG or 0),0,1)
  end
  local excess=math.max(0,(a.slip or 0)-target)
  local cut=math.min(.88,1-1/(1+excess*tune.TCGain*.03))
  -- Cut immediately; unwind smoothly to avoid cycling at the threshold.
  a.cut=math.max(cut,(a.cut or 0)*math.exp(-dt*14))
  if a.cut<.002 then a.cut=0 end
  return 1-a.cut
 end
 function X.pedal(last,demand,dt)
  local u=demand^(tune.PedalMap=='Progressive' and 1.5 or tune.PedalMap=='Sharp' and .72 or 1)
  local rate=(tune.Racing and 15 or 8)*tune.Response*.01
  return last+(u-last)*(1-math.exp(-dt*rate))
 end
end
