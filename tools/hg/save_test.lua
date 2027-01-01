-- Run from a throwaway working directory, with game/ on the Lua search path.
local Save = require("save")
local save = Save()
save.settings.language = "fr"
save.settings.music = 0.3
save.settings.reverse = false
save.settings.name = "Pilot Seven"
local level = {time=36, index=2, ship={life=96, fuel=82}}
local score = save:finish(level)
assert(score == 353 and save.selected == 3)
local loaded = Save()
assert(loaded.settings.music == 0.3 and loaded.settings.language == "fr")
assert(not loaded.settings.reverse and loaded.settings.name == "Pilot Seven")
assert(loaded.records[2].time == 36 and loaded:total() == score)
level.time, level.ship.fuel = 30, 60
local _, record = loaded:finish(level)
assert(not record)
local improved = Save()
assert(improved.records[2].time == 30 and improved.records[2].fuel == 82)
assert(improved:total() == score)
print("VERIFIED save")
