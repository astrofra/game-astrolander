local hg = require("harfang")
local Mobiles = require("class")()
local handlers = {}

function Mobiles:init(level)
	self.level, self.world = level, level.world
	self.actors = {}
	local children = {}
	for _, item in ipairs(self.world.data.nodes) do
		if item.link then
			local list = children[item.link + 1] or {}
			list[#list + 1] = item
			children[item.link + 1] = list
		end
	end
	for index, item in ipairs(self.world.data.nodes) do
		if handlers[item.script] then
			item.args = item.args or {}
			item.siblings = self.world.groups[item.parent]
			item.clock = 0
			self.actors[#self.actors + 1] = item
		end
		if item.script == "SeaPlantOscillation" or item.script == "GodRayOscillation" then
			item.children = children[index] or {}
			item.phase = hg.Deg(15 + (index * 47) % 90)
			for _, child in ipairs(item.children) do
				child.scale = child.tr:GetScale()
			end
		end
		if item.role == "max_position" and item.link then
			self.world.data.nodes[item.link + 1].height = item.pos.y
		elseif item.script == "MobileRotary" and item.args.is_physic then
			local p = self.world.physics
			p:NodeSetLinearFactor(item.node, hg.Vec3(0, 0, 0))
			p:NodeSetAngularFactor(item.node, hg.Vec3(0, 0, 1))
			p:NodeSetDeactivation(item.node, false)
			item.mass = item.node:GetCollision(0):GetMass()
		elseif item.script == "HomingMine" then
			local p = self.world.physics
			item.lamp = item.siblings.mine_mesh.node:GetObject():GetMaterial(1)
			p:NodeSetLinearFactor(item.node, hg.Vec3(1, 1, 0))
			p:NodeSetAngularFactor(item.node, hg.Vec3(0, 0, 0.2))
			p:NodeSetDeactivation(item.node, false)
		end
	end
end

function handlers.MobileRotary(self, item, dt)
	item.brake = math.max(0, (item.brake or 0) - dt * 0.25)
	local speed = item.args.target_RPM * math.pi
	if item.args.is_physic then
		local p = self.world.physics
		local error = 2 * speed - p:NodeGetAngularVelocity(item.node).z
		local torque = error * item.args.strength * item.mass * (1 - item.brake)
		p:NodeAddTorque(item.node, hg.Vec3(0, 0, torque))
		return
	end
	item.angle = (item.angle or 0) + dt * speed * (1 - item.brake)
	item.tr:SetRot(item.rot + hg.Vec3(0, 0, item.angle))
end

function handlers.SimpleRotation(self, item)
	local a = item.args
	local function axis(k)
		return k and k ~= 0 and item.clock * (a.rpm or 0.5) * 2 * math.pi or 0
	end
	item.tr:SetRot(item.rot + hg.Vec3(axis(a.axis_x), axis(a.axis_y), axis(a.axis_z)))
end

function handlers.BuiltinItemRotate(self, item)
	local a = item.args
	local angle = hg.Deg(a.speed or 25) * item.clock
	item.tr:SetRot(item.rot + hg.Vec3(a.rot_x and angle or 0, a.rot_y and angle or 0, a.rot_z and angle or 0))
end

function handlers.SpecialArtifactRotation(self, item)
	item.tr:SetRot(item.rot + hg.Vec3(0, 0, 0.22 * math.sin(item.clock * 2)))
end

function handlers.MobileJawGate(self, item, dt)
	local offset = math.floor(item.clock / 4) % 2 == 1 and (item.args.is_gate_top and 3 or -3) or 0
	item.offset = (item.offset or 0) + (offset - (item.offset or 0)) * (1 - math.exp(-3.1 * dt))
	item.tr:SetPos(item.pos + hg.Vec3(0, item.offset, 0))
end

function handlers.MobileElevator(self, item, dt)
	local ship = self.level.ship
	local delta = ship.position - hg.GetT(item.node:GetWorld())
	local inside = math.abs(delta.x) < 2.7 and delta.y > 1.4 and delta.y < 3.1
	if inside then
		item.enabled = true
	end
	if not item.enabled then
		return
	end
	local height = item.parent.height or 5
	local old = item.offset or 0
	item.offset = math.max(0, math.min(height, old + (item.down and -1 or 1) * dt * item.args.speed))
	if item.offset == height or item.offset == 0 then
		item.down = item.offset == height
	end
	item.tr:SetPos(item.pos + hg.Vec3(0, item.offset, 0))
	local physics = ship.physics
	local speed = (item.offset - old) / dt
	if item.attached and self.level.firing then
		local v = physics:NodeGetLinearVelocity(ship.node)
		v.y = math.max(v.y, speed)
		physics:NodeSetLinearVelocity(ship.node, v)
		item.release = item.clock
	end
	local engage = inside and not self.level.firing and (ship.grounded or item.attached)
		and (not item.release or item.clock - item.release >= 0.25)
	if physics.AddPointConstraint then
		if engage and not item.joints then
			item.joints = {}
			for _, y in ipairs({-1.5, 3}) do
				local handle = physics:AddPointConstraint(ship.node, item.siblings.elevator.node,
					hg.Vec3(0, y, 0), hg.Vec3(0, y + 2.25, 0))
				if handle == 0 then
					error("Bullet could not attach the passenger to " .. item.key)
				end
				table.insert(item.joints, handle)
			end
		elseif not engage and item.joints then
			for _, handle in ipairs(item.joints) do
				physics:RemovePointConstraint(handle)
			end
			item.joints = nil
		end
	elseif engage then
		-- 4.0.0 has no detachable point joints.
		physics:NodeSetLinearVelocity(ship.node, hg.Vec3(-delta.x * 2, speed + (2.25 - delta.y) * 6, 0))
	end
	item.attached = engage
end

function handlers.HomingMine(self, item, dt)
	local p = self.world.physics
	local pos = hg.GetT(item.node:GetWorld())
	local to_ship = self.level.ship.position - pos
	local d = hg.Len(to_ship)
	if d < 7 then
		item.wake = (item.wake or 0) + dt
	elseif d > 10 or (item.wake or 0) < 1.5 then
		item.wake = 0
	end
	local target = item.pos - pos
	local hunting = (item.wake or 0) >= 1.5
	local status = hunting and "hunting" or d < 7 and "alert" or "idle"
	if item.status ~= status then
		local color = hunting and hg.Vec4(1, 0, 0, 110)
			or d < 7 and hg.Vec4(1, 0.4, 0, 100) or hg.Vec4(0.1, 1, 0, 85)
		hg.SetMaterialValue(item.lamp, "uOpenPBREmission", color)
		item.status = status
	end
	local force = 35
	if hunting then
		target = to_ship
		force = 10 * math.max(0.1, math.min(1, 0.1 + (d - 1) * 0.225))
	end
	local acceleration = target * (force / math.max(1, hg.Len(target)))
	local drag = p:NodeGetLinearVelocity(item.node) * (hunting and 0.9 or 6)
	p:NodeAddForce(item.node, (acceleration - drag + hg.Vec3(0, 9.81, 0)) * 5)
end

function Mobiles:explode(item)
	if item.dead then
		return
	end
	item.dead = true
	local ship = self.level.ship
	local origin = hg.GetT(item.node:GetWorld())
	local away = ship.position - origin
	ship:damage(1)
	ship.physics:NodeAddImpulse(ship.node, away * (5 * ship.mass / math.max(0.1, hg.Len(away))))
	ship.physics:NodeDestroyPhysics(item.node)
	item.node:Disable()
	self.level:emit(origin, "hit", 15, 1)
	self.level:emit(origin, "dust", 20, 3)
	self.level.audio:play("sfx_explode")
end

function handlers.MobileLazerGun(self, item, dt)
	local beam = item.siblings
	local angle = 45 - math.abs((item.clock * 15 + 45) % 180 - 90)
	item.tr:SetRot(hg.Deg3(0, 0, math.max(-36, math.min(36, angle))))
	local start = hg.GetT(beam.beam_start.node:ComputeWorld())
	local dir = hg.Normalize(hg.GetT(beam.beam_dir.node:ComputeWorld()) - start)
	local hit = self.world.physics:RaycastFirstHit(self.world.scene, start, start + dir * 50)
	local distance = 50
	if hit.node:IsValid() then
		distance = hit.t + 1
		self.level:emit(hit.P, "laser", 1)
		if hit.node:GetUid() == self.level.ship.node:GetUid() then
			local ship = self.level.ship
			if math.random() < 0.30 then
				ship:damage(60 * dt)
			end
			local repel = hg.Normalize(ship.position - hit.P)
			ship.physics:NodeAddForce(ship.node, repel * (ship.mass * 25), hit.P)
		end
	end
	beam.MobileLazerBeam_mesh.tr:SetScale(hg.Vec3(distance / 10, 1, 1))
end

function handlers.MobileDeadlySlime(self, item)
	if item.clock < (item.nextBubble or 0) then
		return
	end
	local g = item.siblings
	local a = hg.GetT(g.bubble_spawn_0.node:GetWorld())
	local b = hg.GetT(g.bubble_spawn_1.node:GetWorld())
	local args = g.deadzone_bubble_emitter.args
	self.level:emit(a + (b - a) * math.random(), "bubble", 1, args.particle_life)
	item.nextBubble = item.clock + args.emit_freq
end

function handlers.ParticleEmitter(self, item)
	if item.role == "artifact_sparkle_emitter"
		and item.clock >= (item.nextSpark or 0) then
		local pos = hg.GetT(item.node:GetWorld())
		self.level:emit(pos, "spark", 1, item.args.particle_life)
		item.nextSpark = item.clock + item.args.emit_freq
	end
end

function handlers.AlphaFlicker(self, item)
	if self.level.ship.shield then
		local mat = item.node:GetObject():GetMaterial(0)
		hg.SetMaterialValue(mat, "uOpenPBRBaseColor", hg.Vec4(1, 1, 1, 0.4 + 0.45 * math.random()))
	end
end

function handlers.SeaPlantOscillation(self, item)
	local a = item.args
	local angle = item.clock * a.freq * 2 * math.pi
	for i, child in ipairs(item.children) do
		local phase = angle + (i - 1) * item.phase
		local d = item.script == "GodRayOscillation" and hg.Vec3(0, 0, math.sin(phase))
			or hg.Vec3(0.1 * math.sin(phase), 0, 0.025 * math.cos(phase))
		child.tr:SetScale(child.scale + d * a.amplitude)
	end
end
handlers.GodRayOscillation = handlers.SeaPlantOscillation

function Mobiles:update(dt)
	for _, item in ipairs(self.actors) do
		if not item.dead and not (item.parent and item.parent.collected) then
			item.clock = item.clock + dt
			handlers[item.script](self, item, dt)
		end
	end
end

return Mobiles
