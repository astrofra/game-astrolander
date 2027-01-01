local hg = require("harfang")
local Lander = require("class")()

local function show(item, active)
	if active then
		item.node:Enable()
	else
		item.node:Disable()
	end
end

function Lander:init(level)
	self.level = level
	self.world = level.world
	self.node = self.world.player.node
	self.physics = self.world.physics
	self.mass = 0
	for i = 0, self.node:GetCollisionCount() - 1 do
		self.mass = self.mass + self.node:GetCollision(i):GetMass()
	end
	self.items = self.world.by_name
	self.life, self.fuel = 100, 100
	self.hurt, self.stopped, self.volume, self.dust = 0, 0, 0, 0
	self.velocity = hg.Vec3(0, 0, 0)
	self.position = self.world.player.pos
	self:feedback(false, false, 0)
end

function Lander:feedback(left, right, dt)
	local firing = left or right
	show(self.items.flame_item_l, left)
	show(self.items.flame_item_r, right)
	show(self.items.flame_item_m, false)
	show(self.items.pod_body_mesh, self.hurt < 0.85)
	show(self.items.pod_body_wounded, self.hurt >= 0.85)
	show(self.items.shield_mesh, self.shield)
	self.volume = math.max(0, math.min(1, self.volume + (firing and 5 or -3.5) * dt))
	local dirty = false
	if firing then
		local nozzle = self.items[left and right and "flame_item_m" or left and "flame_item_l" or "flame_item_r"]
		local m = nozzle.node:GetWorld()
		local origin = hg.GetT(m)
		local hit = self.physics:RaycastFirstHit(self.world.scene, origin, origin + hg.Normalize(hg.GetX(m)) * 5)
		if hit.node:IsValid() and hit.node ~= self.node then
			dirty = true
			self.level:emit(hit.P, "dust", 2)
		end
	end
	self.dust = math.max(0, math.min(1, self.dust + (dirty and 8 or -2) * dt))
	self.level.audio:thrust(self.volume, self.dust)
end

function Lander:control(left, right, dt)
	local p, node = self.physics, self.node
	self.hurt = math.max(0, self.hurt - dt)
	self.shield = self.level.timers.BonusShield ~= nil
	local v = p:NodeGetLinearVelocity(node)
	local speed = hg.Len(v)
	if speed > 25 then
		v = v * (25 / speed)
		p:NodeSetLinearVelocity(node, v)
	end
	self.velocity, self.speed = v, math.min(25, speed)
	self.stopped = speed < 0.1 and self.stopped + dt or 0
	-- Bullet's world uses -9.81. The ship was tuned for -4 m/s².
	p:NodeAddForce(node, hg.Vec3(0, 5.81 * self.mass, 0))
	local m = node:GetWorld()
	local force = 15 * self.mass
	if self.fuel <= 0 or self.life <= 0 then
		left, right = false, false
	end
	if left or right then
		self.fuel = math.max(0, self.fuel - 2.5 * dt / self.level.rate)
		if left and right then
			p:NodeAddForce(node, hg.GetY(m) * force)
		else
			local side = left and 1 or -1
			local nozzle = self.items[left and "thrust_item_l" or "thrust_item_r"].node:GetWorld()
			p:NodeAddForce(node, hg.GetX(m) * (side * 0.9 * force))
			p:NodeAddForce(node, hg.GetX(nozzle) * (-0.1 * force), hg.GetT(nozzle))
		end
	end
	local z = math.atan(hg.GetX(m).y, hg.GetX(m).x)
	local spin = p:NodeGetAngularVelocity(node).z
	local align = 250 * math.abs(z) / math.pi * math.max(0, math.min(1, (speed - 0.25) / 0.25))
	p:NodeAddTorque(node, hg.Vec3(0, 0, (-z - spin) * align * self.mass))
	self:feedback(left, right, dt)
end

function Lander:damage(amount)
	if not self.shield and self.level.phase == "flight" then
		self.life = math.max(0, self.life - amount)
		self.hurt = 1
	end
end

function Lander:contacts()
	self.position = hg.GetT(self.node:GetWorld())
	local pairs = self.physics:NodeCollideWorld(self.node, self.node:GetWorld(), 32)
	local others = hg.GetNodesInContact(self.world.scene, self.node, pairs)
	self.grounded = false
	for i = 0, others:size() - 1 do
		local other = others:at(i)
		local item = self.world.by_uid[other:GetUid()]
		local contacts = hg.GetNodePairContacts(self.node, other, pairs)
		if item and contacts:size() > 0 then
			local hit = contacts:at(0)
			self.grounded = self.grounded or math.abs(hit.N.y) > 0.65
			if item.role == "DeadlySlimeItem" and self.speed >= 5 then
				self:damage(100)
			elseif item.role == "homing_mine" then
				self.level.mobiles:explode(item)
			elseif self.speed >= 5 and not self.shield and self.hurt <= 0 then
				local incidence = math.abs(hg.Dot(hit.N, self.velocity)) / self.speed
				if incidence > 0.01 then
					self:damage(math.min(20, 5 + 1.5 * (self.speed - 5)) * incidence)
					self.level.audio:play("sfx_metal_col_" .. math.random(0, 5), 0.3)
					self.level:emit(hit.P, "hit", 12)
				end
			end
			if item.script == "MobileRotary" then
				item.brake = math.min(1, (item.brake or 0) + 0.25 / 60)
			end
		end
	end
end

return Lander
