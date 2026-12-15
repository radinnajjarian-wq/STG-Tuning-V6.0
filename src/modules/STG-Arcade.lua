return function(X)
function X.arcadeInput(input,velocity)
	-- Opposite pedal brakes first. A held key selects the new range only near rest.
	local reverse=input<-.05
	local stop=(reverse and velocity>.65) or (input>.05 and velocity<-.65)
	if not stop then
		if reverse then X.range=2 elseif input>.05 or X.range~=2 then X.range=4 end
	end
	return stop,math.abs(input)
end
end
