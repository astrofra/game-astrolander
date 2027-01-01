local hg = require("harfang")
local World = require("world")
local Project = require("class")()

function Project:init(res, options)
	self.res = res
	self.options = options
	self:load(options.level or 0)
end

function Project:load(index)
	if self.world then
		self.world:close()
	end
	self.world = World(self.res, self.options.assets or "build/assets_compiled", index)
	self.scene = self.world.scene
	self.index, self.age = index, 0
	local start = self.world.player.pos
	self.world.camera.tr:SetPos(hg.Vec3(start.x, start.y, -60))
	for _, role in ipairs({"flame_item_l", "flame_item_m", "flame_item_r", "shield_mesh", "pod_body_wounded"}) do
		self.world.by_name[role].node:Disable()
	end
end

function Project:update(dt, keyboard)
	self.quit = keyboard:Down(hg.K_Escape)
	self.age = self.age + 1
	if self.options.tour and self.age > 6 then
		if self.index == 23 then
			self.quit = true
		else
			self:load(self.index + 1)
		end
	end
	local w = self.world
	local step = hg.time_from_sec_f(1 / 60)
	hg.SceneUpdateSystems(self.scene, w.clocks, step, w.physics, step, 1)
end

function Project:draw()
end

function Project:close()
	self.world:close()
end

return Project
