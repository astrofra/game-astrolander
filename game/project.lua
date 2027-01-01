local hg = require("harfang")
local Level = require("level")
local Audio = require("audio")
local Project = require("class")()

function Project:init(res, options)
	self.res, self.options = res, options
	self.root = options.assets or "build/assets_compiled"
	self.settings = {music=0.7, sfx=0.7, reverse=true, rate=1}
	self.audio = Audio(self.settings, options.mute)
	self:load(options.level or 0)
end

function Project:load(index)
	if self.level then
		self.level:close()
	end
	self.level = Level(self, index)
	self.scene = self.level.scene
	self.index, self.age = index, 0
end

function Project:complete(level)
	self.score = math.floor(150 + 50 * level.index + math.max(0, level.ship.life - 50) +
		math.max(0, level.ship.fuel - 25))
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
	if keyboard:Pressed(hg.K_P) then
		self.paused = not self.paused
		self.audio:thrust(0, 0)
	end
	if keyboard:Pressed(hg.K_R) then
		self:load(self.index)
	end
	if not self.paused then
		local both = keyboard:Down(hg.K_Up) or keyboard:Down(hg.K_Space)
		local state = self.level:update(dt, both or keyboard:Down(hg.K_Left), both or keyboard:Down(hg.K_Right))
		if state then
			self:load(state == "lost" and self.index or (self.index + 1) % 24)
		end
	end
end

function Project:draw()
end

function Project:close()
	self.level:close()
	self.audio:close()
end

return Project
