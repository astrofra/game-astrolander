-- Constructors run once, with explicit base calls as in the original scripts.
return function(base)
	local class = {}
	class.__index = class
	return setmetatable(class, {
		__index = base,
		__call = function(t, ...)
			local instance = setmetatable({}, t)
			if instance.init then
				instance:init(...)
			end
			return instance
		end
	})
end
