-- Exercise the host transitions without sending OS input or changing a pilot save.
local hg = require("harfang")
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
		if action == "flight" then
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
		p.shot = (action == "flight" and "flight" or p.state) .. "-" .. p.ui.code
	end
	p.age = p.age + 1/12
end
