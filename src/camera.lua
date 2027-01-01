local hg = require("harfang")
local Camera = require("class")()

local function smoothstep(a, b, x)
	local t = math.max(0, math.min(1, (x - a) / (b - a)))
	return t * t * (3 - 2*t)
end

local reach = 14
local up, down = hg.Vec3(0, reach, 0), hg.Vec3(0, -reach, 0)
local right, left = hg.Vec3(reach, 0, 0), hg.Vec3(-reach, 0, 0)
local shoulder = hg.Vec3(1.1, 0, 0)

function Camera:clearance(p, ray)
	-- The rays start inside the compound lander. Bullet returns all hits in
	-- arbitrary order, with t measured in metres along the ray.
	local hits = self.world.physics:RaycastAllHits(self.world.scene, p, p + ray)
	local nearest = reach
	for i = 0, hits:size() - 1 do
		local hit = hits:at(i)
		if hit.node:GetUid() ~= self.player_uid then
			nearest = math.min(nearest, hit.t)
		end
	end
	return nearest
end

function Camera:target_pitch(p, v)
	local a, b = p - shoulder, p + shoulder
	local floor = math.min(self:clearance(p, down), self:clearance(a, down), self:clearance(b, down))
	local roof = math.min(self:clearance(p, up), self:clearance(a, up), self:clearance(b, up))
	-- Anticipate closing gaps by a quarter second. Stay close to a side view
	-- when threading a passage or descending quickly toward the ground.
	local west = self:clearance(p, left) + 0.25 * math.min(0, v.x)
	local east = self:clearance(p, right) - 0.25 * math.max(0, v.x)
	local room = math.min(smoothstep(2.5, 6, math.min(west, east)), smoothstep(3, 8, roof - 0.25 * math.max(0, v.y)))
	local platform = 1 - smoothstep(3, 11, floor)
	local descent = smoothstep(2, 7, -v.y)
	return hg.Deg(room * (3 + 7 * platform) * (1 - 0.8 * descent))
end

function Camera:init(world, pitch)
	self.world, self.player_uid = world, world.player.node:GetUid()
	self.tr = world.camera.tr
	self.depth = world.camera.pos.z
	local p = world.player.pos
	self.adaptive = pitch == nil
	self.pitch = self.adaptive and self:target_pitch(p, hg.Vec3(0, 0, 0)) or hg.Deg(pitch)
	self.recent_pitch, self.pitch_index, self.filtered_pitch = {}, 1, self.pitch
	self.position = hg.Vec3(p.x, p.y, self.depth)
	self.lead = hg.Vec3(0, 0, 0)
	self.zoom, self.roll = 0, 0
	self:apply()
end

function Camera:apply()
	-- Orbit the follow point in the flight plane, keeping the focus distance
	-- constant as the camera tilts down to reveal the tops of the platforms.
	local rotation = hg.Vec3(self.pitch, 0, self.roll)
	local forward = hg.GetZ(hg.RotationMat4(rotation))
	self.tr:SetRot(rotation)
	self.tr:SetPos(hg.Vec3(self.position.x, self.position.y, 0) + forward * (self.depth + self.zoom))
end

function Camera:update_pitch(desired, dt)
	-- Keep the tightest clearance for 0.3 s at the fixed 60 Hz physics rate.
	-- A gap between two overhangs should not start a new climb.
	local history = self.recent_pitch
	history[self.pitch_index] = desired
	self.pitch_index = self.pitch_index % 19 + 1
	for i = 1, #history do
		desired = math.min(desired, history[i])
	end
	-- Two low-pass stages ease into each change as well as out of it.
	local rate = desired < self.pitch and 9 or 4.2
	local alpha = 1 - math.exp(-rate * dt)
	self.filtered_pitch = self.filtered_pitch + (desired - self.filtered_pitch) * alpha
	self.pitch = self.pitch + (self.filtered_pitch - self.pitch) * alpha
end

function Camera:update(ship, near, dt)
	local p, v = ship.position, ship.velocity
	if self.adaptive then
		self:update_pitch(self:target_pitch(p, v), dt)
	end
	local follow = 1 - math.exp(-5 * dt)
	self.position = self.position + (hg.Vec3(p.x, p.y, self.depth) - self.position) * follow
	self.lead = self.lead + (v - self.lead) * (1 - math.exp(-0.25 * dt))
	local target = near and 10 or -40 * math.min(1, hg.Len(self.lead) / 12.5)
	self.zoom = self.zoom + (target - self.zoom) * (1 - math.exp(-2.2 * dt))
	local tilt = math.max(0, math.min(1, (math.abs(v.x) - 3.125) / 15.625))
	self.roll = self.roll + ((v.x > 0 and -1 or 1) * hg.Deg(2.5) * tilt - self.roll) * follow
	self:apply()
end

return Camera
