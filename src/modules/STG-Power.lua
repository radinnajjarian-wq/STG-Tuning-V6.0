return function(X,tune,ev)
function X.powerCurve(rev,limit,temp)
	if ev() then return 1 end
	local cam=({Street=.52,Sport=.61,Race=.71})[tune.Camshafts]
	local shapeBias=({Inline=0,V=.015,F=-.018,W=.028})[tune.Shape]
	local peak=math.clamp(cam+shapeBias+.007*(tune.Cylinders-4),.42,.80)
	return (1-.45*((rev/limit-peak)/.75)^2)*(1-.17*temp)
end
end
