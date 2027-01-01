local hg = require("harfang")
local Save = require("class")()

local function number(s, lo, hi, fallback)
	local v = tonumber(s)
	if v and v >= lo and v <= hi then
		return v
	end
	return fallback
end

function Save:init(temporary)
	self.temporary = temporary
	self.records = {}
	self.settings = {music=0.7, sfx=0.7, reverse=true, rate=1, language="en", name="Guest", fullscreen=true}
	self.selected = 0
	local pilot = io.open("save/pilot.txt", "r")
	local file = pilot or io.open("save/pilot.prev", "r")
	if not file then
		self:write()
		return
	end
	local s = self.settings
	local has_display = false
	for line in file:lines() do
		local key, value = line:match("^(%w+)=(.*)$")
		if key == "fullscreen" then
			has_display = true
			s.fullscreen = value ~= "false"
		elseif temporary then
			-- Direct level launches share the display preference only.
		elseif key == "record" then
			local i, score, life, fuel, time = value:match("^(%d+) (%d+) (%d+) (%d+) ([%d.]+)$")
			if i and tonumber(i) < 24 and tonumber(time) then
				self.records[tonumber(i)] = {score=tonumber(score), life=tonumber(life), fuel=tonumber(fuel), time=tonumber(time)}
			end
		elseif key == "selected" then
			self.selected = math.floor(number(value, 0, 23, 0))
		elseif key == "reverse" then
			s.reverse = value == "true"
		elseif key == "name" then
			s.name = value:sub(1, 18)
		elseif key == "language" and value:match("^%a%a$") then
			s.language = value
		elseif key == "music" or key == "sfx" then
			s[key] = number(value, 0, 1, 0.7)
		elseif key == "rate" then
			s.rate = number(value, 0.8, 1.35, 1)
		end
	end
	file:close()
	if not temporary and not pilot then
		self:write()
	elseif not temporary and not has_display then
		-- Append only the new key. Keep scores, unknown lines and the backup intact.
		local out = io.open("save/pilot.txt", "a")
		if out then
			out:write("\nfullscreen=true\n")
			out:close()
		end
	end
end

function Save:write()
	if self.temporary then
		return
	end
	if not hg.IsDir("save") then
		hg.MkDir("save")
	end
	local file, err = io.open("save/pilot.tmp", "w")
	if not file then
		error(err)
	end
	for _, key in ipairs({"fullscreen", "music", "sfx", "reverse", "rate", "language", "name"}) do
		file:write(key, "=", tostring(self.settings[key]), "\n")
	end
	file:write("selected=", self.selected, "\n")
	for index = 0, 23 do
		local r = self.records[index]
		if r then
			file:write(string.format("record=%d %d %d %d %.3f\n", index, r.score, r.life, r.fuel, r.time))
		end
	end
	assert(file:close())
	if hg.IsFile("save/pilot.txt") then
		os.remove("save/pilot.prev")
		assert(os.rename("save/pilot.txt", "save/pilot.prev"))
	end
	assert(os.rename("save/pilot.tmp", "save/pilot.txt"))
end

function Save:total()
	local score = 0
	for _, r in pairs(self.records) do
		score = score + r.score
	end
	return score
end

function Save:finish(level)
	local ship = level.ship
	local old = self.records[level.index]
	local life_bonus = 10 * math.max(0, ship.life - 50)
	local fuel_bonus = 5 * math.max(0, ship.fuel - 25)
	local score = math.floor(150 + 50 * level.index + life_bonus + fuel_bonus)
	self.records[level.index] = {
		score=math.max(score, old and old.score or 0),
		fuel=math.max(math.floor(ship.fuel), old and old.fuel or 0),
		life=math.max(math.floor(ship.life), old and old.life or 0),
		time=math.min(level.time, old and old.time or math.huge)
	}
	self.selected = math.min(23, level.index + 1)
	self:write()
	return score, not old or score > old.score
end

return Save
