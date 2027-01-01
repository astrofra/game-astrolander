local hg = require("harfang")
local Camera = require("camera")

local function simulate(level, frames, left, right)
	for _ = 1, frames do
		level:update(1 / 60, left, right)
	end
end

local function position(level, pos)
	local ship = level.ship
	ship.physics:NodeResetWorld(ship.node, hg.TranslationMat4(pos))
	ship.stopped, ship.position, ship.grounded = 0, pos, false
	simulate(level, 6)
end

local function check_map(project)
	local hud = project.hud
	local map = project.ui:texture("minimaps/level_" .. project.index .. ".png")
	local scale = 512 / math.max(hud.w, hud.h)
	local function dimension(length)
		return math.floor(length * scale / 16 + 1e-5) * 16
	end
	assert(map.w == dimension(hud.w) and map.h == dimension(hud.h), "Distorted minimap " .. project.index)
	for _, p in ipairs({project.level.ship.position, project.level.home}) do
		local u, v = hud:map_uv(p)
		assert(u >= 0 and u <= 1 and v >= 0 and v <= 1, "Marker outside map " .. project.index)
		assert(math.abs(hud.x0 + u*hud.w - p.x) < 0.001 and math.abs(hud.y1 - v*hud.h - p.y) < 0.001)
	end
end

local function check_camera(level)
	local camera = Camera(level.world)
	local still = hg.Vec3(0, 0, 0)
	local pad = level.world.player.pos
	local landing = level.home + hg.Vec3(0, 2, 0)
	local away = pad + hg.Vec3(pad.x < landing.x and -12 or 12, 0, 0)
	assert(camera.pitch == hg.Deg(10) and camera:target_pitch(landing) == hg.Deg(10))
	assert(camera:target_pitch(away) == 0, "Pitch still active away from pads")
	for _, origin in ipairs({camera.start, camera.home}) do
		for _, offset in ipairs({hg.Vec3(5.5, 0, 0), hg.Vec3(0, 5.5, 0)}) do
			assert(math.abs(camera:target_pitch(origin + offset) - hg.Deg(5)) < hg.Deg(0.001))
		end
	end
	local function transition(p, frames, direction, ticks_to_90)
		local ship = {position=p, velocity=still}
		local target = camera:target_pitch(p)
		local reached
		for i = 1, frames do
			local previous = camera.pitch
			camera:update(ship, false, 1 / 60)
			local delta = direction * (camera.pitch - previous)
			assert(delta >= -hg.Deg(0.001) and delta < hg.Deg(0.3), "Abrupt camera pitch change")
			if not reached and math.abs(camera.pitch - target) <= hg.Deg(1) then
				reached = i
			end
		end
		assert(reached and math.abs(reached - ticks_to_90) <= 1, "Unexpected camera pitch timing")
	end
	transition(away, 140, -1, 52)
	assert(camera.pitch == 0)
	transition(landing, 120, 1, 78)
	assert(camera.pitch > hg.Deg(9.5))
	local fixed = Camera(level.world, 0)
	fixed:update({position=landing, velocity=still}, false, 1 / 60)
	assert(fixed.pitch == 0)
	level.camera:apply()
end

local function check_lift(level)
	for _, lift in ipairs(level.mobiles.actors) do
		if lift.script == "MobileElevator" then
			local start = hg.GetT(lift.node:GetWorld())
			position(level, start + hg.Vec3(0, 2.45, 0))
			simulate(level, 60)
			local rise = level.ship.position.y - start.y - 2.45
			print("Elevator", lift.key, rise, lift.joints and "point" or "fallback", lift.attached)
			assert(lift.attached and rise > 1)
			if level.world.physics.AddPointConstraint then
				assert(#lift.joints == 2)
			end
			simulate(level, 64, true, true)
			assert(not lift.joints and not lift.attached)
			assert(level.ship.position.y > hg.GetT(lift.node:GetWorld()).y + 3.1, "failed to climb off lift")
			return
		end
	end
	error("No elevator in level 16")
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
	check_map(project)
	check_camera(level)
	assert(level.world.sun:GetShadowType() == hg.LST_Map, "Missing directional shadows")
	local split = level.world.sun:GetPSSMSplit()
	assert(split.x < 50 and split.y > 60 and split.w > 100, "Camera zoom outside the PSSM range")
	local ship = level.ship
	simulate(level, 135)
	assert(level.phase == "flight")
	local y = ship.position.y
	print("Spawn", index, ship.position.x, y, ship.speed, ship.grounded, ship.mass)
	assert(ship.mass > 0 and math.abs(ship.position.z) < 0.3)
	assert(level.total > 0)
	if index == 10 then
		local count = 0
		for _, rotor in ipairs(level.mobiles.actors) do
			if rotor.script == "MobileRotary" and rotor.args.is_physic then
				local v = ship.physics:NodeGetAngularVelocity(rotor.node)
				assert(v.z * rotor.args.target_RPM > 0 and rotor.mass > 0)
				count = count + 1
			end
		end
		assert(count > 0)
	end
	simulate(level, 35, true, true)
	print("Thrust", index, ship.position.y - y, ship.fuel, ship.life, ship.speed)
	assert(ship.fuel < 100 and ship.position.y > y + 0.2, "takeoff failed")
	if index == 0 then
		fly(level, 8, 15)
		fly(level, 24, 18)
		if level.camera.adaptive then
			assert(level.camera.pitch == 0, "Camera did not level out in flight")
		end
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
	else
		if index == 16 then
			check_lift(level)
		end
		for _, item in ipairs(level.pickups) do
			if item.role:match("^Bonus") and not item.collected then
				position(level, item.pos)
				assert(item.collected, item.key)
				if item.role == "BonusFuel" then
					assert(ship.fuel == 100)
				elseif item.role == "BonusHeal" then
					assert(ship.life == 100)
				else
					assert(level.timers[item.role])
				end
			end
		end
		for _, item in ipairs(level.pickups) do
			if item.role == "Artifact" and not item.collected then
				position(level, item.pos)
				if not item.collected then
					print("Miss", item.key, item.pos.x, item.pos.y, item.pos.z, level.phase, ship.life, ship.fuel, ship.position.x, ship.position.y, ship.position.z)
					error(item.key)
				end
			end
		end
		assert(level.remaining == 0)
		position(level, level.home + hg.Vec3(0, 2.22, 0))
		simulate(level, 160)
		print("Return", index, level.phase, ship.speed, ship.life, ship.position.y - level.home.y)
		assert(level.phase == "complete", "homebase " .. index)
	end
	for _, item in ipairs(level.world.data.nodes) do
		if item.collected or (item.parent and item.parent.collected) then
			assert(not item.node:IsEnabled(), "Collected pickup still enabled " .. item.key)
		end
	end
end
