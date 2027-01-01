local hg = require("harfang")
local World = require("world")
local Lander = require("lander")
local Mobiles = require("mobiles")
local Camera = require("camera")
local Level = require("class")()
local step = 1 / 60
local ticks = hg.time_from_sec_f(step)

function Level:init(project, index)
	self.project, self.index, self.audio = project, index, project.audio
	self.world = World(project.res, project.root, index, project.options.lighting)
	self.scene = self.world.scene
	self.timers, self.pickups, self.effects = {}, {}, {}
	self.phase, self.wait, self.time, self.accum = "intro", 2, 0, 0
	self.rate = project.settings.rate
	self.ship = Lander(self)
	self.camera = Camera(self.world, project.options.pitch)
	self.mobiles = Mobiles(self)
	self.home = self.world.by_name.homebase.pos
	self.remaining = 0
	for _, item in ipairs(self.world.data.nodes) do
		if not item.group and (item.role == "Artifact" or item.role:match("^Bonus")) then
			self.pickups[#self.pickups + 1] = item
			if item.role == "Artifact" then
				self.remaining = self.remaining + 1
			end
		end
	end
	self.total = self.remaining
	self.audio:music(self.world.data.music_filename)
end

function Level:emit(pos, kind, count, duration)
	if #self.effects > 180 or hg.Len(self.ship.position - pos) > 40 then
		return
	end
	for _ = 1, count do
		local speed = kind == "dust" and 3 or 8
		local v = hg.Vec3(math.random() - 0.5, math.random() - 0.25, 0) * speed
		if kind == "bubble" then
			v = hg.Vec3(math.random() - 0.5, 1 + math.random(), 0)
		end
		local life = duration or (0.25 + 0.45 * math.random())
		self.effects[#self.effects + 1] = {pos=pos, velocity=v, kind=kind, life=life, duration=life}
	end
end

-- Instance templates are expanded into ordinary transform hierarchies. HARFANG
-- disables only the requested node, so visit the mesh and all nested parts.
local function disable_pickup(scene, node)
	local children = scene:GetNodeChildren(node)
	for i = 0, children:size() - 1 do
		disable_pickup(scene, children:at(i))
	end
	node:Disable()
end

function Level:collect(item)
	item.collected = true
	disable_pickup(self.scene, item.node)
	local role = item.role
	self:emit(item.pos, "spark", 28)
	if role == "Artifact" then
		self.remaining = self.remaining - 1
		self.audio:play("sfx_got_item")
	elseif role == "BonusFuel" then
		self.ship.fuel = 100
	elseif role == "BonusHeal" then
		self.ship.life = 100
	else
		self.timers[role] = 10
	end
	if role ~= "Artifact" then
		self.audio:play("sfx_got_item_special")
	end
end

function Level:mission(dt)
	local ship = self.ship
	self.near = false
	if not self.timers.BonusTime then
		self.time = self.time + dt / self.rate
	end
	self.target = self.home
	local found = false
	for _, item in ipairs(self.pickups) do
		if not item.collected then
			local distance = hg.Len(ship.position - item.pos)
			if distance < 2.5 then
				self:collect(item)
			elseif item.role == "Artifact" then
				if not found then
					self.target, found = item.pos, true
				end
				if distance < 7 and self.world.groups[item].artefact_mesh.template ~= "Artifact" then
					self.near = true
				end
			end
		end
	end
	if ship.life <= 0 or ship.fuel <= 0 then
		self.phase, self.wait = "lost", 6
		self.audio:play("sfx_game_over")
		self:emit(ship.position, "hit", 50)
	elseif self.remaining == 0 and hg.Len(ship.position - self.home) < 3 and ship.stopped >= 0.5 then
		self.phase, self.wait = "complete", 3.75
		self.audio:play("sfx_mission_complete")
		self.project:complete(self)
	end
end

function Level:tick(left, right)
	self.firing = left or right
	self.ship:control(left, right, step)
	self.mobiles:update(step)
	local w = self.world
	w.wind_time = w.wind_time + step
	hg.SceneUpdateSystems(self.scene, w.clocks, ticks, w.physics, ticks, 1)
	self.ship:contacts()
	if self.phase == "flight" then
		self:mission(step)
	end
	self.camera:update(self.ship, self.near, step)
	for i = #self.effects, 1, -1 do
		local fx = self.effects[i]
		fx.pos = fx.pos + fx.velocity * step
		fx.life = fx.life - step
		if fx.life <= 0 then
			table.remove(self.effects, i)
		end
	end
end

function Level:update(dt, left, right)
	if self.phase ~= "flight" then
		self.wait = self.wait - dt
		if self.wait <= 0 then
			if self.phase == "intro" then
				self.phase = "flight"
			else
				return self.phase
			end
		end
	end
	for name, remaining in pairs(self.timers) do
		self.timers[name] = remaining > dt and remaining - dt or nil
	end
	local speed = (self.timers.BonusFastClock and 2 or 1) * (self.timers.BonusSlowClock and 0.5 or 1)
	self.accum = self.accum + dt * self.rate * speed
	if not self.project.settings.reverse then
		left, right = right, left
	end
	while self.accum >= step do
		self:tick(self.phase == "flight" and left, self.phase == "flight" and right)
		self.accum = self.accum - step
	end
end

function Level:close()
	self.audio:thrust(0, 0)
	self.world:close()
end

return Level
