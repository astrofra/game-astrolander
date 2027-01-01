local hg = require("harfang")
local Camera = require("class")()

function Camera:init(world, pitch)
	self.tr = world.camera.tr
	self.depth = world.camera.pos.z
	self.pitch = hg.Deg(pitch or 8)
	local p = world.player.pos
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

function Camera:update(ship, near, dt)
	local p, v = ship.position, ship.velocity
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
