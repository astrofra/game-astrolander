package.path = "src/?.lua;" .. package.path
local hg = require("harfang")
local Project = require("project")
local options = {}
for _, text in ipairs(arg) do
	local k, v = text:match("^%-%-([%w_]+)=?(.*)$")
	if k then
		options[k] = tonumber(v) or (v ~= "" and v or true)
	end
end

options.clean = options.clean or options.lighting
local width, height = 1280, 720
hg.InputInit()
hg.WindowSystemInit()
local win = hg.RenderInit("Astrolander", width, height, hg.RF_VSync)
hg.HideCursor()
hg.AddAssetsFolder(options.assets or "build/assets_compiled")
if not hg.IsAssetFile("core/shader/openpbr.hps") then
	error("Compile the assets with python tools/hg/build.py first")
end
local pipeline = hg.CreateForwardPipeline()
local res = hg.PipelineResources()
local config = hg.ForwardPipelineAAAConfig()
config.sample_count = 2
config.max_distance = 26
config.z_thickness = 0.45
config.sharpen = 0.045
config.bloom_intensity = 0.13
config.motion_blur = 0.08
config.tone_mapping_operator = hg.FPAAATM_Linear
config.exposure = 1
config.gamma = 1.94
-- The final composite runs before the 2D layer. Radius and falloff are in half-heights.
if not options.clean then
	config.compositing_params0 = hg.Vec4(0.23, 0.68, 1.44, 0)
end
local aaa = hg.CreateForwardPipelineAAAFromAssets("core", config, hg.BR_Half, hg.BR_Half)
local rect = hg.IntRect(0, 0, width, height)
local keyboard = hg.Keyboard()
local mouse = hg.Mouse()
local frame, ticks = 0, 0
local verify = options.verify and dofile("tools/hg/verify.lua")
if options.ui_test then
	options.temporary, options.title = true, true
	verify = dofile("tools/hg/ui_test.lua")
end
local project = Project(res, options)
hg.TickClock()

local function run()
	while hg.IsWindowOpen(win) and not project.quit do
		keyboard:Update()
		mouse:Update()
		local dt = math.min(0.1, hg.time_to_sec_f(hg.TickClock()))
		if verify then
			verify(project, ticks)
		else
			project:update(options.fixed and 1 / 60 or dt, keyboard, mouse)
		end
		if project.scene then
			if not options.clean then
				config.compositing_params1 = hg.Vec4(0.034, 1.85, frame % 127, 0)
			end
			hg.SubmitSceneToPipeline(0, project.scene, rect, true, pipeline, res, aaa, config, frame)
		end
		project:draw()
		if options.shots and project.shot then
			hg.RequestScreenShot(hg.InvalidFrameBufferHandle, "build/" .. project.shot)
			project.shot = nil
		end
		if options.capture and ticks == (options.frames or 60) - 5 then
			hg.RequestScreenShot(hg.InvalidFrameBufferHandle, options.capture)
		end
		frame = hg.Frame()
		hg.UpdateWindow(win)
		ticks = ticks + 1
		if ticks == options.frames then
			break
		end
	end
end

local ok, failure = xpcall(run, debug.traceback)
project:close()
hg.ShowCursor()
hg.DestroyForwardPipelineAAA(aaa)
hg.DestroyForwardPipeline(pipeline)
hg.RenderShutdown()
hg.DestroyWindow(win)
hg.WindowSystemShutdown()
hg.InputShutdown()
if not ok then
	error(failure)
end
print("Astrolander frames", ticks)
