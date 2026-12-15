return function(X,tune)
-- Distribute torque within each axle, normalizing to preserve total requested torque.
function X.isDriven(front,drift)
	if drift then return not front end
	return tune.Drivetrain=='4WD' or tune.Drivetrain=='AWD' or ((tune.Drivetrain=='FWD')==front)
end
function X.distribute(axles, coast, driven)
	local lock = math.clamp((tune.Preload + (coast and tune.DecelLock or tune.AccelLock)) / 100, 0, 1)
	local totals = { 0, 0 }
	for _, a in ipairs(axles) do
		a.weight = 0
		if a.driven and a.h.Parent and a.slip then
			local slip = math.abs(a.slip)
			local mode = tune.Diff
			local strength = mode == "Open" and 0
				or mode == "Welded" and 1
				or mode == "Locking" and (slip > 0.12 and 1 or lock * 0.25)
				or mode == "Electronic" and math.min(1, lock + slip)
				or lock
			a.weight = 1 / (1 + strength * slip * 4)
			local i = a.front and 1 or 2
			totals[i] += a.weight
		end
	end
	local split = totals[1] == 0 and 0
		or totals[2] == 0 and 1
		or tune.Drivetrain == "4WD" and 0.5
		or tune.FrontShare / 100
	for _, a in ipairs(axles) do
		local i = a.front and 1 or 2
		a.weight *= driven * (a.front and split or 1 - split) / math.max(0.00001, totals[i])
	end
end
end
