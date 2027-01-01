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

-- The original ray tracer rounded each texture dimension down to 16 pixels.
-- Normalize each axis separately, exactly like the two world-space ray steps.
function Hud:map_uv(p)
	return (p.x - self.x0) / self.w, (self.y1 - p.y) / self.h
end

function Hud:map(ui)
	local level = self.level
	local file = "minimaps/level_" .. level.index .. ".png"
	local t = ui:texture(file)
	-- Original 512px map at 75% scale, adjusted from the 960px canvas to 720p.
	local scale = 0.75 * 720 / 960
	local w, h = t.w * scale, t.h * scale
	local x, y = ui.right - w, ui.bottom - 48 - h
	ui:image(file, x, y, w, h, 0.75)
	local function dot(p, name)
		local size = 64 * 0.35 * 0.75
		local u, v = self:map_uv(p)
		if u >= 0 and u <= 1 and v >= 0 and v <= 1 then
			ui:image("minimap_dot_" .. name .. ".png", x + u*w - size/2, y + v*h - size/2, size, size)
		end
	end
	for _, item in ipairs(level.pickups) do
		if not item.collected and (item.role == "Artifact" or item.role == "BonusFuel") then
			dot(item.pos, item.role == "Artifact" and "artefact" or "bonus")
		end
	end
	dot(level.home, "homebase")
	dot(level.ship.position, "player")
end

function Hud:effects(ui, view)
	local level = self.level
	local scale = ui.h * 0.5 / math.tan(level.world.camera.node:GetCamera():GetFov() / 2)
	for _, fx in ipairs(level.effects) do
		local d = view * fx.pos
		local x = 640 + d.x * scale / d.z
		local y = 360 - d.y * scale / d.z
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
	local view = hg.InverseFast(level.camera.tr:GetWorld())
	self:effects(ui, view)
	self:map(ui)
	local function label(text, x, y, limit, family)
		ui:text(text, x + 1, y + 1, 25, hg.Vec4(1, 1, 1, 0.45), hg.DTHA_Left, family or "aerial", limit)
		ui:text(text, x, y, 25, ui.ink, hg.DTHA_Left, family or "aerial", limit)
	end
	local function gauge(text, n, y)
		label(text, ui.left + 14, ui.top + y, 112)
		ui:rect(ui.left + 136, ui.top + y - 10, 375, 20, ui.white, nil, nil, 3, n)
	end
	gauge(t.hud_damage, ship.life, 25)
	gauge(t.hud_fuel, ship.fuel, 56)
	label(t.hud_stopwatch, ui.right - 409, ui.top + 25, 143)
	label(string.format("%02d'%02d\"%02d", level.time // 60, level.time % 60 // 1, level.time * 100 % 100 // 1),
		ui.right - 250, ui.top + 25, 164, "profont")
	label(t.hud_artifacts, ui.right - 409, ui.top + 56, 205)
	label((level.total - level.remaining) .. "/" .. level.total, ui.right - 176, ui.top + 56, 88)
	label(t["level_" .. level.index], ui.left + 15, ui.bottom - 30, 615)
	ui:image("hud_button.png", ui.right - 78, ui.top + 6, 67, 67)
	ui:text("||", ui.right - 44, ui.top + 37, 55, ui.white)
	if level.project.options.compass and level.target and level.phase == "flight" then
		local d = view * level.target - view * ship.position
		local angle = math.atan(-d.y, d.x)
		local x, y = 640 + 112*math.cos(angle), 360 + 112*math.sin(angle)
		ui:rect(x - 17, y - 17, 34, 34, ui.ink, nil, angle, 2)
		ui:rect(x - 13, y - 13, 26, 26, ui.cream, nil, angle, 2)
		ui:rect(x - 26, y + 18, 52, 23, ui.shade)
		ui:text(math.floor(hg.Len(d)) .. " m", x, y + 29, 22, ui.cream, nil, true)
	end
	local row = 0
	for name, seconds in pairs(level.timers) do
		ui:rect(ui.left + 22, ui.top + 85 + row*40, 205, 36, ui.shade)
		ui:text(name:sub(6) .. "   " .. math.ceil(seconds), ui.left + 124, ui.top + 103 + row*40, 26, ui.cream)
		row = row + 1
	end
	local message
	if level.phase == "intro" then
		message = t.get_ready
	elseif level.phase == "lost" then
		message = t.game_over .. "\n" .. (ship.fuel <= 0 and t.no_fuel or t.dead_by_damage)
	elseif level.phase == "complete" then
		message = t.mission_complete
	elseif level.remaining == 0 then
		message = t.return_base
	end
	if message then
		local first, second = message:match("([^\n]+)\n?(.*)")
		ui:image("background_message.png", -510, 405, 2300, 288, 0.78)
		ui:text(first, 640, second == "" and 549 or 528, 57, ui.ink, nil, nil, 880)
		if second ~= "" then
			ui:text(second, 640, 577, 32, ui.ink, nil, nil, 905)
		end
	end
	if level.project.debug then
		ui:rect(ui.left, ui.bottom - 40, 1020, 40, ui.ink)
		ui:text(string.format("X %.2f   Y %.2f    %.1f m/s    life %.1f    fuel %.1f    %s    %d nodes",
			ship.position.x, ship.position.y, ship.speed or 0, ship.life, ship.fuel,
			level.phase, level.scene:GetNodeCount()), ui.left + 18, ui.bottom - 21, 22, ui.white, hg.DTHA_Left, true)
	end
end

return Hud
