local hg = require("harfang")
local Camera = require("class")()

local function smoothstep(a, b, x)
	local t = math.max(0, math.min(1, (x - a) / (b - a)))
	return t * t * (3 - 2*t)
end

local function distance_to_pad(p, pad)
	local dx, dy = p.x - pad.x, p.y - pad.y
	return math.sqrt(dx * dx + dy * dy)
end

function Camera:target_pitch(p)
	-- The ship's centre rests about two metres above the pad marker.
	local distance = math.min(distance_to_pad(p, self.start), distance_to_pad(p, self.home))
	return hg.Deg(10) * (1 - smoothstep(3, 8, distance))
end

function Camera:init(world, pitch)
	self.home = world.by_name.homebase.pos
	-- Missions without a separate start marker launch from home.
	self.start = world.by_name.start and world.by_name.start.pos or self.home
	self.tr = world.camera.tr
	self.depth = world.camera.pos.z
	local p = world.player.pos
	self.adaptive = pitch == nil
	self.pitch = self.adaptive and self:target_pitch(p) or hg.Deg(pitch)
	self.filtered_pitch = self.pitch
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
	-- Two low-pass stages ease into each change as well as out of it.
	local rate = desired < self.pitch and 4.5 or 3
	local alpha = 1 - math.exp(-rate * dt)
	self.filtered_pitch = self.filtered_pitch + (desired - self.filtered_pitch) * alpha
	self.pitch = self.pitch + (self.filtered_pitch - self.pitch) * alpha
	if desired == 0 and self.pitch < hg.Deg(0.01) then
		self.pitch, self.filtered_pitch = 0, 0
	end
end

function Camera:update(ship, near, dt)
	local p, v = ship.position, ship.velocity
	if self.adaptive then
		self:update_pitch(self:target_pitch(p), dt)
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
