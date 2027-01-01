local hg = require("harfang")
local Menus = require("class")()

function Menus:init(project)
	self.p, self.ui = project, project.ui
	self.focus, self.buttons = 1, {}
end

function Menus:activate(action, direction)
	local p = self.p
	local s = p.settings
	local function cycle(list, value)
		for i, v in ipairs(list) do
			if v == value then
				return list[(i - 1 + (direction or 1)) % #list + 1]
			end
		end
		return list[1]
	end
	if type(action) == "number" then
		p.index, self.focus = action, 1
		p.audio:play("gui_up_down", 0.3)
		return
	elseif action == "quit" then
		p.quit = true
	elseif action == "launch" then
		if p.index > 0 and not p.save.records[p.index - 1] then
			p.audio:play("gui_error")
			return
		end
		p.save.selected = p.index
		p.save:write()
		p:load(p.index)
	elseif action == "previous" or action == "next" then
		p.index = (p.index + (action == "next" and 1 or -1)) % 24
		self.focus = 1
		p.audio:play("gui_next_page")
	elseif action == "page_back" or action == "page_next" then
		p.index = math.min(5, math.max(0, p.index // 4 + (action == "page_next" and 1 or -1))) * 4
		self.focus = 1
		p.audio:play("gui_next_page")
	elseif action == "resume" then
		p.audio:play("gui_game_resume")
		p:screen("playing")
	elseif action == "restart" then
		p:load(p.index)
	elseif action == "continue" then
		if p.index == 23 then
			p:screen("ending")
		else
			p:load(p.index + 1)
		end
	elseif action == "back" then
		self:back()
	elseif action == "reverse" then
		s.reverse = not s.reverse
	elseif action == "rate" then
		s.rate = cycle({0.8, 1, 1.35}, s.rate)
	elseif action == "language" then
		s.language = cycle({"en", "fr", "it", "es", "jp"}, s.language)
		self.ui:language(s.language)
	elseif action == "music" or action == "sfx" then
		s[action] = (math.floor(s[action]*10 + 0.5) + (direction or 1)) % 11 / 10
		p.audio:volume()
	elseif action == "name" then
		self.editing = not self.editing
	elseif action == "credits" then
		self.credits_source = p.state
		p:screen("credits")
	else
		p:screen(action)
	end
	p.audio:play("gui_validate", 0.35)
end

function Menus:back()
	local p = self.p
	if p.state == "paused" then
		self:activate("resume")
	elseif p.state == "help" then
		p:screen("paused")
	elseif p.state == "title" then
		p.quit = true
	elseif p.state == "story" then
		p:screen("score")
	elseif p.state == "credits" then
		p:screen(self.credits_source or "title")
	else
		if p.state == "options" then
			p.save:write()
		end
		p:screen("title")
	end
end

function Menus:update(key)
	local p, ui = self.p, self.ui
	if p.state == "ending" and self.rollEnd and p.age * 48 > self.rollEnd then
		p:screen("title")
		return
	end
	local ok = key:Pressed(hg.K_Return) or key:Pressed(hg.K_Enter) or key:Pressed(hg.K_Space)
	local escape = key:Pressed(hg.K_Escape)
	if self.editing then
		local name = p.settings.name
		if key:Pressed(hg.K_Backspace) then
			name = name:sub(1, -2)
		end
		for c in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):gmatch(".") do
			if key:Pressed(hg["K_" .. c]) and #name < 18 then
				name = name .. c
			end
		end
		if ok or escape or ui.clicked then
			self.editing = false
			if name == "" then
				name = "Guest"
			end
		end
		p.settings.name = name
		return
	end
	if p.state == "logo" then
		if p.age > 3 or ok or escape or ui.clicked then
			p:screen("title")
		end
		return
	end
	if escape or (p.state == "paused" and key:Pressed(hg.K_P)) then
		self:back()
		return
	end
	local n = #self.buttons
	if n == 0 then
		return
	end
	local direction = key:Pressed(hg.K_Left) and -1 or key:Pressed(hg.K_Right) and 1
	local move = key:Pressed(hg.K_Up) and -1 or key:Pressed(hg.K_Down) and 1
	if p.state == "select" and (direction or move) then
		self:activate((p.index + (direction or move * 2)) % 24)
		return
	end
	if direction and p.state == "options" and self.focus > 1 and self.focus <= 6 then
		self:activate(self.buttons[self.focus].action, direction)
		return
	end
	move = move or direction
	if move then
		self.focus = (self.focus - 1 + move) % n + 1
		p.audio:play("gui_up_down", 0.3)
	end
	for i, button in ipairs(self.buttons) do
		if ui:hit(button.x, button.y, button.w, button.h) then
			if (ui.moved or ui.clicked) and type(button.action) ~= "number" then
				self.focus = i
			end
			if ui.clicked then
				self:activate(button.action)
				return
			end
		end
	end
	if ok then
		self:activate(self.buttons[self.focus].action)
	end
end

function Menus:button(action, label, x, y, w, side, size)
	local ui = self.ui
	local h = side:match("^generic") and 76 or w * 0.50
	self.buttons[#self.buttons + 1] = {action=action, x=x-w/2, y=y-h/2, w=w, h=h}
	local selected = self.focus == #self.buttons
	local scale = selected and (1.025 + math.sin(self.p.age * 5) * 0.018) or 1
	ui:image("title_navigation_" .. side .. ".png", x-w*scale/2, y-h*scale/2, w*scale, h*scale, selected and 1 or 0.88)
	local offset = side == "red_left" and 7 or side == "red_right" and -7 or 0
	local first, second = label:match("([^\n]+)\n?(.*)")
	local color = selected and ui.cream or ui.white
	if second ~= "" then
		ui:text(first, x + offset, y - 14, size, color, nil, nil, w * 0.82)
		ui:text(second, x + offset, y + 12, size, color, nil, nil, w * 0.82)
	else
		ui:text(first, x + offset, y - 2, size or 37, color, nil, nil, w * 0.78)
	end
end

function Menus:selector()
	local ui, p = self.ui, self.p
	local t, index = ui.strings, p.index
	local page = index // 4
	local file = "minimaps/level_" .. index .. ".png"
	local tex = ui:texture(file)
	local w, h = tex.w * 0.47, tex.h * 0.47
	ui:image("level_thumbnail_background.png", 847, 92, 250, 352)
	ui:image(file, 972 - w/2, 286 - h/2, w, h)
	ui:text(t["level_" .. index], 974, 53, 44, ui.ink, nil, nil, 537)
	ui:text(t["level_" .. index], 972, 51, 44, ui.blue, nil, nil, 537)
	local record = p.save.records[index]
	if record then
		ui:text(string.format("%d   /   %.2f s", record.score, record.time), 972, 483, 27, ui.cream)
	end
	-- Enter always launches the selected tile, including after a page change.
	if index > 0 and not p.save.records[index - 1] then
		ui:image("lock_2.png", 864, 156, 216, 216)
		self.buttons[1] = {action="launch", x=847, y=92, w=250, h=352}
	else
		self:button("launch", t.play_level, 972, 423, 212, "validate_green", 43)
	end
	for i = 0, 3 do
		local x, y, id = 128 + (i % 2)*267, 40 + (i // 2)*232, page*4 + i
		ui:image("level_selector_background.png", x, y, 212, 212)
		ui:text(id + 1, x+106, y+102, 99, ui.blue)
		if id == index or (ui.x and ui:hit(x, y, 212, 212)) then
			ui:image("level_selector_hilite.png", x, y, 212, 212, id == index and 1 or 0.38)
		end
		self.buttons[#self.buttons + 1] = {action=id, x=x, y=y, w=212, h=212}
	end
	self:button(page == 0 and "back" or "page_back", t.back_to_title, 137, 580, 228, "red_left", 43)
	if page < 5 then
		self:button("page_next", t.next_level, 1143, 580, 228, "red_right", 43)
	end
end

function Menus:credits(ending)
	local ui, age = self.ui, self.p.age
	local t = ui.strings
	local y = ending and 100 - age * 48 or 64
	ui:text(ending and t.mission_complete or t.credits_button, 640, y, 56, ui.cream)
	y = y + 73
	for i = 0, 5 do
		local names = t["credit_names_" .. i]
		if i == 1 and names == "Pehesse" then
			names = "Camille Coq (Pehesse)"
		end
		ui:text(t["credit_role_" .. i], 640, y, 26, ui.blue, nil, true)
		ui:text(names, 640, y + 29, #names > 75 and 22 or 32, ui.white, nil, true)
		if i == 3 then
			ui:text(t.credit_note, 640, y + 56, 22, ui.cream, nil, true)
			y = y + 23
		end
		y = y + (ending and 104 or 68)
		if ending and i % 2 == 1 then
			local frame = math.floor(age * 8) % 2 == 0 and "a" or "b"
			local file = string.format("photo_%d_%s.jpg", i // 2, frame)
			if y < ui.bottom and y > ui.top - 512 then
				ui:image(file, 331, y, 618, 512)
			end
			y = y + 584
		end
	end
	ui:text(t.credit_role_6 .. "     /     HARFANG 4   +   Lua 5.4   +   Bullet", 640, y, 26, ui.blue, nil, true)
	if ending then
		self.rollEnd = y + age * 48 + 50
	end
	self:button(ending and "title" or "back", t.back_to_title, ending and 150 or 640, 645, 210, "red_left")
end

local panels = {options=-1, title=0, select=1}

function Menus:draw()
	local p, ui = self.p, self.ui
	local from, to = panels[p.previous], panels[p.state]
	if from and to and from ~= to and p.age < 0.32 then
		local t = p.age / 0.32
		local offset = (to - from) * ui.w
		ui.offset = -offset * (t*t*(3 - 2*t))
		self:page(p.previous)
		ui.offset = ui.offset + offset
	end
	self:page(p.state)
	ui.offset = 0
end

function Menus:page(state)
	local ui, p = self.ui, self.p
	local t, s = ui.strings, p.settings
	self.buttons = {}
	if state == "logo" then
		if p.age < 1.5 then
			ui:image("astrofra_logo.png", 512, 232, 256, 256, math.sin(math.pi * p.age / 1.5))
		else
			ui:image("owl_logo.png", 472, 210, 336, 300, math.sin(math.pi * (p.age - 1.5) / 1.5))
		end
		return
	end
	if state == "title" then
		local pulse = 1 - math.sin(p.age * math.pi / 10) * 0.05
		local function hero(file, x, y, w, h, opacity)
			ui:image(file, 640 + (x-512)*pulse*0.75, 309 + (y-512)*pulse*0.75, w*pulse*0.75, h*pulse*0.75, opacity)
		end
		hero("title_hero.png", 0, 0, 1024, 1024)
		local shine = 0.35 + math.sin(p.age * 1.7) * 0.28
		hero("title_hero_reflection_0.png", 242, 222, 256, 512, shine)
		hero("title_hero_reflection_1.png", 511, 190, 256, 512, 0.8 - shine)
		ui:image("title_astlan.png", 340, 11, 600, 150)
		ui:text(t.game_subtitle, 642, 178, 38, ui.ink)
		ui:text(t.game_subtitle, 640, 176, 38, ui.blue)
		self:button("select", t.start_game, 1143, 573, 228, "red_right", 48)
		self:button("options", t.option, 137, 573, 228, "red_left", 39)
		ui:text(t.copyright, 640, 691, 22, ui.blue)
		return
	end
	if state == "options" or state == "select" or state == "score" or state == "credits" then
		local zoom = math.max(1, ui.w / 1490, ui.h / 936)
		ui:image("main_menu_back.png", 640 - 755*zoom, 360 - 468*zoom, 1500*zoom, 982*zoom)
	elseif state ~= "paused" then
		ui:rect(ui.left, ui.top, ui.w, ui.h, ui.shade)
	end
	if state == "select" then
		self:selector()
	elseif state == "options" then
		local rate = s.rate < 1 and t.level_easy or s.rate > 1 and t.level_hard or t.level_normal
		ui:text(t.player_nickname, 640, 75, 38, ui.white, nil, nil, 710)
		self:button("name", s.name .. (self.editing and "_" or ""), 640, 141, 430, "generic_black", 34)
		self:button("sfx", t.sound_fx_volume .. "\n" .. math.floor(s.sfx*100) .. "%", 503, 245, 233, "generic_red", 24)
		self:button("music", t.music_volume .. "\n" .. math.floor(s.music*100) .. "%", 777, 245, 233, "generic_red", 24)
		self:button("reverse", t.control_reverse .. "\n" .. (s.reverse and t.yes or t.no), 640, 342, 212, "validate_red", 25)
		self:button("language", t.language, 640, 448, 212, "validate_red", 30)
		self:button("rate", rate .. "   x" .. s.rate, 640, 548, 228, "generic_red", 24)
		self:button("credits", t.credits_button, 640, 636, 228, "generic_black", 29)
		self:button("back", t.back_to_title, 1143, 573, 228, "red_right", 43)
	elseif state == "paused" then
		p.hud:draw(ui)
		self:button("resume", t.pause_resume_game, 192, 549, 224, "validate_green")
		self:button("help", t.pause_how_to, 490, 549, 224, "validate_green")
		self:button("restart", t.pause_restart_level, 790, 549, 224, "validate_red")
		self:button("title", t.pause_quit_game, 1088, 549, 224, "validate_red")
	elseif state == "help" then
		ui:text(t.pause_how_to, 640, 92, 56, ui.cream)
		for i, name in ipairs({"left", "up", "right"}) do
			local x = 290 + (i-1)*350
			ui:image("how_to_use_ship_" .. name .. ".png", x-120, 202, 240, 240)
			ui:text(({"LEFT / A", "LEFT + RIGHT", "RIGHT / D"})[i], x, 500, 32, ui.cream)
		end
		self:button("back", t.back_to_title, 640, 628, 214, "red_left")
	elseif state == "lost" or state == "story" then
		local lost = state == "lost"
		local key = lost and "story_game_over" or "story_" .. (p.index // 4)
		ui:rect(ui.left, ui.top, ui.w, ui.h, hg.Vec4(0, 0, 0, 1))
		local w = 720 + 5 * math.min(12, p.age)
		ui:image(key .. ".jpg", 640-w/2, 360-w/2, w, w)
		ui:image("black_gradient_alpha.png", ui.left, 343, ui.w, ui.bottom - 343)
		ui:text(lost and t.game_over or t[key], 642, 507, 42, ui.ink, nil, nil, 780)
		ui:text(lost and t.game_over or t[key], 640, 505, 42, ui.white, nil, nil, 780)
		if lost then
			self:button("restart", t.pause_restart_level, 1143, 573, 228, "red_right")
			self:button("title", t.back_to_title, 137, 573, 228, "red_left")
		else
			self:button("score", t.next_level, 1143, 573, 228, "red_right", 43)
		end
	elseif state == "score" then
		local l = p.level
		ui:text(t["level_" .. p.index], 640, 86, 62, ui.cream, nil, nil, 990)
		local stamp = string.format("%02d'%02d\"%02d", l.time // 60, l.time % 60 // 1, l.time * 100 % 100 // 1)
		for n, row in ipairs({{t.endlevel_remain_life, math.floor(l.ship.life)}, {t.endlevel_remain_fuel, math.floor(l.ship.fuel)},
			{t.endlevel_time, stamp}, {t.endlevel_score, p.score}, {t.total_score, p.save:total()}}) do
			ui:text(row[1], 619, 130 + n*70, 38, ui.blue, hg.DTHA_Right, nil, 578)
			ui:text(row[2], 661, 130 + n*70, n == 5 and 62 or 44, ui.cream, hg.DTHA_Left)
		end
		if p.record then
			ui:text(t.endlevel_new_record, 640, 554, 32, ui.green)
		end
		self:button("continue", t.next_level, 1143, 573, 228, "red_right", 43)
		self:button("restart", t.pause_restart_level, 640, 645, 216, "generic_red", 31)
		self:button("title", t.back_to_title, 137, 573, 228, "red_left")
	elseif state == "credits" or state == "ending" then
		self:credits(state == "ending")
	end
end

return Menus
