-- Exercise the host transitions without sending OS input or changing a pilot save.
local hg = require("harfang")
local function click(p, x, y)
	local ui = p.ui
	local function zero() return 0 end
	local mouse = {
		X=function() return (x - ui.left) * ui.scale * ui.client_w / ui.width end,
		Y=function() return ui.client_h - (y - ui.top) * ui.scale * ui.client_h / ui.height end,
		DtX=zero, DtY=zero, Pressed=function() return true end,
	}
	p:update(0, {Pressed=function() return false end}, mouse)
	ui.cursor, ui.clicked = 0, false
end

local actions = {
	"title", "options", "language", "language", "language", "language", "language",
	"credits", "back", "back", "select", "page_next", "page_back", "next", "launch", "previous", "launch", "flight",
	"paused", "help", "back", "resume", "lost", "restart", "score", "story", "ending",
	"photo1", "photo2", "photo3", "title"
}

return function(p, frame)
	local action = actions[1 + frame // 8]
	if not action then
		print("VERIFIED interface")
		p.quit = true
		return
	end
	if frame % 8 == 0 then
		if action == "options" then
			click(p, 137, 573)
			assert(p.state == "options", "Missed options button")
		elseif action == "paused" then
			click(p, p.ui.right - 44, p.ui.top + 37)
			assert(p.state == "paused", "Missed pause button")
		elseif action == "flight" then
			assert(p.level and p.index == 0)
			for i = 1, 229 do
				p.level:update(1/60, i > 136, i > 136)
			end
		elseif action:match("^photo") then
			p.age = 6 + (tonumber(action:sub(-1)) - 1) * 17
		elseif action == "score" then
			p:complete(p.level)
			p:screen("score")
		elseif action == "lost" then
			p.level.ship.life = 0
			for i = 1, 130 do
				p.level:update(1/60)
			end
			assert(p.level.phase == "lost")
			p:screen(action)
		else
			p.menus:activate(action)
			if action == "page_next" then
				assert(p.index == 4)
			elseif action == "page_back" then
				assert(p.index == 0)
			elseif action == "launch" and p.index == 1 then
				assert(p.state == "select" and not p.level, "Locked level started")
			end
		end
	elseif frame % 8 == 5 then
		if action == "paused" and p.options.lighting ~= "still" then
			local world = p.level.world
			assert(#world.foliage > 0 and world.wind_time > 0)
			for _, plant in ipairs(world.foliage) do
				assert(plant.motion.x == plant.motion.y and math.abs(plant.motion.x - world.wind_time) < 1e-5,
					"Foliage velocity must stop during pause")
			end
		end
		p.shot = (action == "flight" and "flight" or p.state) .. "-" .. p.ui.code
	end
	p.age = p.age + 1/12
end
