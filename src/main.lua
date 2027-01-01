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
local function load_config(index)
	local path = "levels/level_" .. index .. ".scn.aaa"
	assert(hg.LoadForwardPipelineAAAConfigFromAssets(path, config), "Cannot load " .. path)
	config.sharpen = 0.045
	if options.clean then
		config.compositing_params0 = hg.Vec4(0, 0, 0, 0)
		config.compositing_params1 = hg.Vec4(0, 0, 0, 0)
	end
end
load_config(0)
local active_scene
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
			if project.scene ~= active_scene then
				load_config(project.index)
				active_scene = project.scene
			end
			local effects = config.compositing_params1
			config.compositing_params1 = hg.Vec4(effects.x, effects.y, frame % 127, effects.w)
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
