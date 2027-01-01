-- Run from a throwaway working directory, with src/ on the Lua search path.
local Save = require("save")
local save = Save()
assert(save.settings.fullscreen)
local function read_pilot()
	local file = assert(io.open("save/pilot.txt", "r"))
	local data = file:read("a")
	file:close()
	return data
end
assert(read_pilot():find("fullscreen=true", 1, true))
local old = "name=Veteran\nrecord=1 321 75 84 1.230\nselected=2"
local file = assert(io.open("save/pilot.txt", "w"))
file:write(old)
file:close()
assert(Save(true).settings.fullscreen and read_pilot() == old)
local migrated = Save()
assert(migrated.settings.fullscreen and migrated:total() == 321 and migrated.selected == 2)
assert(read_pilot() == old .. "\nfullscreen=true\n")
save.settings.fullscreen = false
save.settings.language = "fr"
save.settings.music = 0.3
save.settings.reverse = false
save.settings.name = "Pilot Seven"
local level = {time=36, index=2, ship={life=96, fuel=82}}
local score = save:finish(level)
assert(score == 995 and save.selected == 3)
local loaded = Save()
assert(not loaded.settings.fullscreen)
local temporary = Save(true)
assert(not temporary.settings.fullscreen and temporary:total() == 0 and temporary.settings.name == "Guest")
assert(loaded.settings.music == 0.3 and loaded.settings.language == "fr")
assert(not loaded.settings.reverse and loaded.settings.name == "Pilot Seven")
assert(loaded.records[2].time == 36 and loaded:total() == score)
level.time, level.ship.fuel = 30, 60
local _, record = loaded:finish(level)
assert(not record)
local improved = Save()
assert(improved.records[2].time == 30 and improved.records[2].fuel == 82)
assert(improved:total() == score)
assert(improved:finish({time=91, index=0, ship={life=49, fuel=24}}) == 150)
assert(improved:finish({time=24, index=0, ship={life=100, fuel=100}}) == 1025)
assert(improved:total() == score + 1025)
print("VERIFIED save")
