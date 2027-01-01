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
	if action == "quit" then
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
	if direction and p.state == "select" then
		self:activate(direction < 0 and "previous" or "next")
		return
	end
	if direction and p.state == "options" and self.focus <= 5 then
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
			if ui.moved or ui.clicked then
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

function Menus:button(action, label, x, y, w, side)
	local ui = self.ui
	local h = 70
	self.buttons[#self.buttons + 1] = {action=action, x=x-w/2, y=y-h/2, w=w, h=h}
	local selected = self.focus == #self.buttons
	if side then
		ui:image("title_navigation_" .. side .. ".png", x-w/2, y-0.24*w, w, 0.48*w, selected and 1 or 0.78)
	else
		ui:rect(x-w/2, y-h/2, w, h-4, selected and ui.cream or ui.shade)
	end
	local size = utf8.len(label) > 24 and 26 or 32
	ui:text(label, x, y-2, size, selected and (side and ui.cream or ui.ink) or ui.white, nil, not side)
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
			if y < 720 and y > -512 then
				ui:image(file, 331, y, 618, 512)
			end
			y = y + 584
		end
	end
	ui:text(t.credit_role_6 .. "     /     HARFANG 4   +   Lua 5.4   +   Bullet", 640, y, 26, ui.blue, nil, true)
	if ending then
		self.rollEnd = y + age * 48 + 50
	end
	self:button("title", t.back_to_title, ending and 150 or 640, 645, 210, "red_left")
end

function Menus:draw()
	local ui, p = self.ui, self.p
	local t, s, state = ui.strings, p.settings, p.state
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
		ui:image("title_hero.png", 230, -72, 820, 820)
		local shine = 0.35 + math.sin(p.age * 1.7) * 0.28
		ui:image("title_hero_reflection_0.png", 424, 106, 205, 410, shine)
		ui:image("title_hero_reflection_1.png", 639, 80, 205, 410, 0.8 - shine)
		ui:image("title_astlan.png", 288, 10, 620, 155)
		ui:text(t.game_subtitle, 601, 176, 38, ui.ink)
		self:button("select", t.start_game, 1114, 570, 252, "red_right")
		self:button("options", t.option, 163, 570, 252, "red_left")
		self:button("credits", t.credits_button, 163, 460, 252, "red_left")
		ui:text(t.copyright, 640, 683, 22, ui.blue, nil, true)
		return
	end
	ui:rect(0, 0, 1280, 720, ui.shade)
	if state == "select" then
		local index = p.index
		ui:text(t["level_" .. index], 640, 78, 56, ui.cream)
		local file = "minimaps/level_" .. index .. ".png"
		local tex = ui:texture(file)
		local scale = 358 / math.max(tex.w, tex.h)
		local w, h = tex.w*scale, tex.h*scale
		ui:image(file, 640 - w/2, 307 - h/2, w, h)
		if index > 0 and not p.save.records[index - 1] then
			ui:image("lock_2.png", 558, 227, 164, 164)
		end
		ui:text(string.format("%02d / 24", index + 1), 640, 535, 38, ui.blue)
		local r = p.save.records[index]
		if r then
			ui:text(string.format("%s   %d    /    %.2f s", t.endlevel_score, r.score, r.time), 640, 576, 26, ui.cream)
		end
		self:button("launch", t.play_level, 640, 642, 214, "validate_green")
		self:button("previous", "<", 230, 315, 172, "red_left")
		self:button("next", ">", 1050, 315, 172, "red_right")
		self:button("back", t.back_to_title, 163, 645, 192, "red_left")
	elseif state == "options" then
		ui:text(t.option, 640, 64, 56, ui.cream)
		local rate = s.rate < 1 and t.level_easy or s.rate > 1 and t.level_hard or t.level_normal
		self:button("language", t.language, 640, 150, 560)
		self:button("reverse", t.control_reverse .. "    " .. (s.reverse and t.yes or t.no), 640, 222, 560)
		self:button("rate", rate .. "    x" .. s.rate, 640, 294, 560)
		self:button("music", t.music_volume .. "    " .. math.floor(s.music*100) .. "%", 640, 366, 560)
		self:button("sfx", t.sound_fx_volume .. "    " .. math.floor(s.sfx*100) .. "%", 640, 438, 560)
		self:button("name", t.player_nickname .. "    " .. s.name .. (self.editing and "_" or ""), 640, 510, 560)
		self:button("back", t.back_to_title, 640, 632, 210, "red_left")
	elseif state == "paused" then
		ui:text(t["level_" .. p.index], 640, 148, 56, ui.cream)
		self:button("resume", t.pause_resume_game, 640, 262, 420)
		self:button("restart", t.pause_restart_level, 640, 342, 420)
		self:button("help", t.pause_how_to, 640, 422, 420)
		self:button("title", t.pause_quit_game, 640, 502, 420)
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
		ui:image(key .. ".jpg", 28, 10, 700, 700)
		ui:text(lost and t.game_over or t[key], 988, 312, lost and 56 or 32, ui.cream, nil, true)
		if lost then
			self:button("restart", t.pause_restart_level, 988, 460, 350)
			self:button("title", t.back_to_title, 988, 540, 350)
		else
			self:button("score", t.next_level, 988, 523, 214, "red_right")
		end
	elseif state == "score" then
		local l = p.level
		ui:text(t.mission_complete, 640, 94, 56, ui.cream)
		ui:text(t["level_" .. p.index], 640, 157, 38, ui.blue)
		for n, row in ipairs({{t.endlevel_time, string.format("%.2f s", l.time)},
			{t.endlevel_remain_life, math.floor(l.ship.life)}, {t.endlevel_remain_fuel, math.floor(l.ship.fuel)},
			{t.endlevel_score, p.score}, {t.total_score, p.save:total()}}) do
			ui:text(row[1], 390, 196 + n*54, 32, ui.white, hg.DTHA_Left, true)
			ui:text(row[2], 890, 196 + n*54, 32, ui.cream, hg.DTHA_Right)
		end
		if p.record then
			ui:text(t.endlevel_new_record, 640, 535, 32, ui.green)
		end
		self:button("continue", t.next_level, 934, 630, 222, "validate_green")
		self:button("restart", t.pause_restart_level, 640, 630, 216)
		self:button("title", t.back_to_title, 331, 630, 222, "red_left")
	elseif state == "credits" or state == "ending" then
		self:credits(state == "ending")
	end
end

return Menus
