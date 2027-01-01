local hg = require("harfang")

local function simulate(level, frames, left, right)
	for _ = 1, frames do
		level:update(1 / 60, left, right)
	end
end

-- Accumulate fractional control requests into the same two binary inputs used by the game.
local function fly(level, x, y, landing)
	local throttle, steering = 0, 0
	for tick = 1, 600 do
		local ship = level.ship
		local pos, v = ship.position, ship.velocity
		local dx, dy = x - pos.x, y - pos.y
		if landing and math.abs(dx) < 0.6 and pos.y < 0.4 and math.abs(v.x) < 0.4 then
			return
		elseif not landing and math.abs(dx) < 1 and math.abs(dy) < 1 then
			return
		end
		local vx = math.max(-8, math.min(8, dx * 1.65))
		local vy = math.max(-5, math.min(8, dy * 1.55))
		throttle = throttle + math.max(0, math.min(1, (4 + (vy - v.y)*3) / 15))
		steering = steering + math.max(-0.65, math.min(0.65, (vx - v.x) * 0.23))
		if throttle >= 1 then
			simulate(level, 1, true, true)
			throttle = throttle - 1
		elseif math.abs(steering) >= 0.5 then
			simulate(level, 1, steering > 0, steering < 0)
			steering = steering - (steering > 0 and 1 or -1)
		else
			simulate(level, 1)
		end
	end
	error(string.format("Missed (%d,%d), ship at %.2f %.2f", x, y, level.ship.position.x, level.ship.position.y))
end

return function(project, index)
	if index > 23 then
		print("VERIFIED campaign")
		project.quit = true
		return
	end
	if project.index ~= index then
		project:load(index)
	end
	local level = project.level
	local ship = level.ship
	simulate(level, 135)
	assert(level.phase == "flight")
	local y = ship.position.y
	print("Spawn", index, ship.position.x, y, ship.speed, ship.grounded, ship.mass)
	assert(ship.mass > 0 and math.abs(ship.position.z) < 0.3)
	assert(level.total > 0)
	simulate(level, 35, true, true)
	print("Thrust", index, ship.position.y - y, ship.fuel, ship.life, ship.speed)
	assert(ship.fuel < 100 and ship.position.y > y + 0.2, "takeoff failed")
	if index == 0 then
		fly(level, 8, 15)
		fly(level, 24, 18)
		assert(level.remaining == 0)
		fly(level, 42, 15)
		fly(level, 42, 0, true)
		for i = 1, 360 do
			simulate(level, 1)
			if level.phase == "complete" then
				break
			end
		end
		print("Landing", level.phase, ship.position.x, ship.position.y, ship.speed, ship.stopped)
		assert(level.phase == "complete")
		assert(project.score > 150)
	end
end
