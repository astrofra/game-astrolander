local hg = require("harfang")
local Level = require("level")
local Audio = require("audio")
local Save = require("save")
local UI = require("ui")
local Hud = require("hud")
local Menus = require("menus")
local Project = require("class")()

function Project:init(res, options)
	self.res, self.options = res, options
	self.root = options.assets or "build/assets_compiled"
	self.save = Save(options.verify or options.tour or options.temporary or options.level ~= nil)
	self.settings = self.save.settings
	self.audio = Audio(self.settings, options.mute or options.tour)
	self.ui = UI(self.root)
	self.ui:language(self.settings.language)
	self.menus = Menus(self)
	self.index = self.save.selected
	if options.level or options.verify or options.tour then
		self:load(options.level or 0)
	else
		self:screen(options.title and "title" or "logo")
	end
end

function Project:screen(name)
	self.previous = self.state
	self.state, self.age = name, 0
	self.menus.focus = 1
	self.menus.buttons = {}
	if name == "title" or name == "ending" then
		if self.level then
			self.level:close()
			self.level, self.scene, self.hud = nil, nil, nil
		end
		self.audio:music(name == "title" and "audio/music/chill_main_menu_music.ogg" or "audio/music/bouncy_optimism.ogg")
	elseif name == "logo" then
		self.audio:play("sfx_startup_sound")
	elseif name == "paused" then
		self.audio:thrust(0, 0)
		self.audio:play("gui_game_pause")
	end
end

function Project:load(index)
	if self.level then
		self.level:close()
	end
	self.index = index
	self.level = Level(self, index)
	self.scene = self.level.scene
	self.hud = Hud(self.level)
	self:screen("playing")
end

function Project:complete(level)
	self.score, self.record = self.save:finish(level)
end

function Project:update(dt, keyboard, mouse)
	self.ui:input(mouse, dt)
	self.age = self.age + dt
	if keyboard:Pressed(hg.K_F3) then
		self.debug = not self.debug
	end
	if self.state ~= "playing" then
		self.menus:update(keyboard)
		return
	end
	if self.options.tour and self.age >= 0.1 then
		if self.index == 23 then
			self.quit = true
		else
			self:load(self.index + 1)
		end
		return
	end
	if keyboard:Pressed(hg.K_P) or keyboard:Pressed(hg.K_Escape) or
		(self.ui.clicked and self.ui:hit(1196, 0, 84, 84)) then
		self:screen("paused")
		return
	end
	if keyboard:Pressed(hg.K_R) then
		self:load(self.index)
		return
	end
	local both = keyboard:Down(hg.K_Up) or keyboard:Down(hg.K_Space)
	local left = both or keyboard:Down(hg.K_Left) or keyboard:Down(hg.K_A) or mouse:Down(hg.MB_0)
	local right = both or keyboard:Down(hg.K_Right) or keyboard:Down(hg.K_D) or mouse:Down(hg.MB_1)
	local state = self.level:update(dt, left, right)
	if state then
		self.audio:thrust(0, 0)
		if state == "lost" then
			self:screen("lost")
		elseif self.index % 4 == 3 then
			self:screen("story")
		else
			self:screen("score")
		end
	end
end

function Project:draw()
	if self.options.lighting and self.state == "playing" then
		return
	end
	self.ui:begin(not self.scene)
	if self.state == "playing" then
		self.hud:draw(self.ui)
	else
		self.menus:draw()
	end
	if not self.options.capture then
		self.ui:drawCursor()
	end
end

function Project:close()
	if self.level then
		self.level:close()
	end
	self.audio:close()
end

return Project
