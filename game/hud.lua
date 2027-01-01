local hg = require("harfang")
local Hud = require("class")()

function Hud:init(level)
	self.level = level
	local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	for _, item in ipairs(level.world.data.nodes) do
		if item.model and (item.role:match("^g_block_") or item.model:match("TinyIsland")) then
			local ok, box = item.node:GetMinMax(level.project.res)
			if ok then
				x0, y0 = math.min(x0, box.mn.x), math.min(y0, box.mn.y)
				x1, y1 = math.max(x1, box.mx.x), math.max(y1, box.mx.y)
			end
		end
	end
	if x1 <= x0 or y1 <= y0 then
		x0, y0, x1, y1 = -10, -10, 10, 10
		for _, item in ipairs(level.pickups) do
			x0, y0 = math.min(x0, item.pos.x), math.min(y0, item.pos.y)
			x1, y1 = math.max(x1, item.pos.x), math.max(y1, item.pos.y)
		end
	end
	self.x0, self.y1, self.w, self.h = x0 - 5, y1 + 5, x1 - x0 + 10, y1 - y0 + 10
end

function Hud:map(ui)
	local level = self.level
	local file = "minimaps/level_" .. level.index .. ".png"
	local t = ui:texture(file)
	local scale = 210 / math.max(t.w, t.h)
	local w, h = t.w * scale, t.h * scale
	local x, y = 1258 - w, 695 - h
	ui:rect(x - 5, y - 5, w + 10, h + 10, hg.Vec4(0.04, 0.06, 0.13, 0.46))
	ui:image(file, x, y, w, h, 0.72)
	local function dot(p, name, size)
		local u, v = (p.x - self.x0) / self.w, (self.y1 - p.y) / self.h
		if u >= 0 and u <= 1 and v >= 0 and v <= 1 then
			ui:image("minimap_dot_" .. name .. ".png", x + u*w - size/2, y + v*h - size/2, size, size)
		end
	end
	for _, item in ipairs(level.pickups) do
		if not item.collected then
			dot(item.pos, item.role == "Artifact" and "artefact" or "bonus", 12)
		end
	end
	dot(level.home, "homebase", 17)
	dot(level.ship.position, "player", 15)
end

function Hud:effects(ui)
	local level = self.level
	local cam = level.camera.tr:GetPos()
	local scale = 360 / math.tan(level.world.camera.node:GetCamera():GetFov() / 2)
	local a = level.camera.roll
	local c, s = math.cos(a), math.sin(a)
	for _, fx in ipairs(level.effects) do
		local d = fx.pos - cam
		local x = 640 + (d.x*c + d.y*s) * scale / d.z
		local y = 360 - (d.y*c - d.x*s) * scale / d.z
		local fade = fx.life / fx.duration
		local size = (fx.kind == "dust" and 32 or 16) * math.sqrt(fade)
		local file = fx.kind == "dust" and "smoke.tga" or fx.kind == "bubble" and "solid_bubble_color.png" or "glow_additive.tga"
		local color = (fx.kind == "hit" or fx.kind == "laser") and ui.red or ui.white
		ui:rect(x-size/2, y-size/2, size, size, hg.Vec4(color.x, color.y, color.z, fade), file, fx.life*6)
	end
end

function Hud:draw(ui)
	local level, t = self.level, ui.strings
	local ship = level.ship
	self:effects(ui)
	self:map(ui)
	ui:rect(0, 0, 1280, 66, ui.shade)
	ui:image("hud_button.png", 13, 7, 52, 52)
	ui:text("II", 39, 31, 32)
	local function gauge(label, n, y, color)
		ui:text(label, 81, y, 22, ui.white, hg.DTHA_Left, true)
		ui:rect(154, y - 6, 224, 13, ui.ink)
		ui:rect(154, y - 6, 2.24 * n, 13, n < 20 and ui.red or color)
	end
	gauge(t.hud_damage, ship.life, 21, ui.green)
	gauge(t.hud_fuel, ship.fuel, 45, ui.cream)
	ui:text(string.format("%02d   %s", level.index + 1, t["level_" .. level.index]), 640, 33, 32, ui.cream)
	ui:text(t.hud_artifacts .. "   " .. level.total - level.remaining .. "/" .. level.total,
		1000, 33, 26, ui.white, nil, true)
	ui:text(string.format("%02d:%05.2f", level.time // 60, level.time % 60), 1190, 33, 32, ui.blue)
	if level.target and level.phase == "flight" then
		local d = level.target - ship.position
		local angle = math.atan(-d.y, d.x) + level.camera.roll
		local x, y = 640 + 112*math.cos(angle), 360 + 112*math.sin(angle)
		ui:rect(x - 17, y - 17, 34, 34, ui.ink, nil, angle, 2)
		ui:rect(x - 13, y - 13, 26, 26, ui.cream, nil, angle, 2)
		ui:rect(x - 26, y + 18, 52, 23, ui.shade)
		ui:text(math.floor(hg.Len(d)) .. " m", x, y + 29, 22, ui.cream, nil, true)
	end
	local row = 0
	for name, seconds in pairs(level.timers) do
		ui:rect(22, 85 + row*40, 205, 36, ui.shade)
		ui:text(name:sub(6) .. "   " .. math.ceil(seconds), 124, 103 + row*40, 26, ui.cream)
		row = row + 1
	end
	local message
	if level.phase == "intro" then
		message = t.get_ready
	elseif level.phase == "lost" then
		message = ship.fuel <= 0 and t.no_fuel or t.dead_by_damage
	elseif level.phase == "complete" then
		message = t.mission_complete
	elseif level.remaining == 0 then
		message = t.return_base:match("[^\n]+")
	end
	if message then
		ui:rect(382, 583, 516, 64, ui.shade)
		ui:text(message, 640, 615, 38, ui.cream)
	end
	if level.project.debug then
		ui:rect(0, 680, 1020, 40, ui.ink)
		ui:text(string.format("X %.2f   Y %.2f    %.1f m/s    life %.1f    fuel %.1f    %s    %d nodes",
			ship.position.x, ship.position.y, ship.speed or 0, ship.life, ship.fuel,
			level.phase, level.scene:GetNodeCount()), 18, 699, 22, ui.white, hg.DTHA_Left, true)
	end
end

return Hud
