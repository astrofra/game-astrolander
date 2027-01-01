local hg = require("harfang")

local function simulate(level, frames, left, right)
	for _ = 1, frames do
		level:update(1 / 60, left, right)
	end
end

local function warp(level, pos)
	local ship = level.ship
	ship.physics:NodeResetWorld(ship.node, hg.TranslationMat4(pos))
	ship.stopped = 0
	simulate(level, 2)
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
		simulate(level, 20, true, false)
		assert(ship.velocity.x > 0)
		for _, item in ipairs(level.pickups) do
			if item.role == "Artifact" then
				warp(level, item.pos)
			end
		end
		assert(level.remaining == 0)
		warp(level, level.home + hg.Vec3(0, 2.2, 0))
		simulate(level, 90)
		print("Landing", level.phase, ship.position.x, ship.position.y, ship.speed, ship.stopped)
		assert(level.phase == "complete")
		assert(project.score > 150)
	end
end
