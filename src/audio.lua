local hg = require("harfang")
local Audio = require("class")()

function Audio:init(settings, mute)
	self.settings = settings
	self.enabled = not mute and hg.AudioInit()
	self.cache = {}
end

function Audio:play(name, gain, loop)
	if not self.enabled then
		return
	end
	local sound = self.cache[name]
	if not sound then
		sound = hg.LoadWAVSoundAsset("audio/sfx/" .. name .. ".wav")
		self.cache[name] = sound
	end
	return hg.PlayStereo(sound, hg.StereoSourceState((gain or 0.6) * self.settings.sfx,
		loop and hg.SR_Loop or hg.SR_Once))
end

function Audio:music(file)
	if not self.enabled then
		return
	end
	if self.track then
		hg.StopSource(self.track)
	end
	file = file:gsub("audio/musoc/", "audio/music/")
	if file == "" then
		local choices = {"drip_drop", "rat_sewer", "out_there", "creepy_forest", "town_in_ruins"}
		file = "audio/music/" .. choices[math.random(#choices)] .. ".ogg"
	end
	self.track = hg.StreamOGGAssetStereo(file, hg.StereoSourceState(self.settings.music * 0.65, hg.SR_Loop))
end

function Audio:volume()
	if self.track then
		hg.SetSourceVolume(self.track, self.settings.music * 0.65)
	end
end

function Audio:thrust(amount, dust)
	if not self.enabled then
		return
	end
	if not self.clean and amount > 0 then
		self.clean = self:play("sfx_thrust", 0, true)
		self.dirty = self:play("sfx_thrust_dirty", 0, true)
	end
	if self.clean then
		local gain = amount * self.settings.sfx * 0.75
		hg.SetSourceVolume(self.clean, gain * (1 - dust))
		hg.SetSourceVolume(self.dirty, gain * dust)
	end
end

function Audio:close()
	if self.enabled then
		hg.StopAllSources()
		for _, sound in pairs(self.cache) do
			hg.UnloadSound(sound)
		end
		hg.AudioShutdown()
	end
end

return Audio
