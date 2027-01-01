package.path = "src/?.lua;" .. package.path
local hg = require("harfang")
local Project = require("project")
local Save = require("save")
local options = {}
for _, text in ipairs(arg) do
	local k, v = text:match("^%-%-([%w_]+)=?(.*)$")
	if k then
		options[k] = tonumber(v) or (v ~= "" and v or true)
	end
end

options.clean = options.clean or options.lighting
local save = Save(options.verify or options.tour or options.temporary or options.ui_test or options.level ~= nil)
local fullscreen = (save.settings.fullscreen or options.fullscreen) and not options.windowed
hg.InputInit()
hg.WindowSystemInit()
local function open_window()
	if fullscreen then
		local monitors = hg.GetMonitors()
		for i = 0, monitors:size() - 1 do
			local monitor = monitors:at(i)
			if hg.IsPrimaryMonitor(monitor) then
				local bounds = hg.GetMonitorRect(monitor)
				local w, h = hg.GetWidth(bounds), hg.GetHeight(bounds)
				if w > 0 and h > 0 then
					local win = hg.NewWindow("Astrolander", w, h, 32, hg.WV_Undecorated)
					if win then
						hg.SetWindowPos(win, hg.iVec2(bounds.sx, bounds.sy))
						return win, "borderless"
					end
				end
			end
		end
	end
	return hg.NewWindow("Astrolander", 1280, 720, 32, hg.WV_Windowed), "windowed"
end
local win, mode = open_window()
assert(win and hg.RenderInit(win), "Cannot initialize the display")
local ok_size, width, height = hg.GetWindowFrameBufferSize(win)
assert(ok_size and width > 0 and height > 0, "Invalid framebuffer size")
hg.RenderReset(width, height, hg.RF_VSync)
local position = hg.GetWindowPos(win)
print(string.format("Display %s %dx%d at %d,%d", mode, width, height, position.x, position.y))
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
		config.bloom_intensity = 0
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
local project = Project(res, options, save)
local function resize()
	local ok, w, h = hg.GetWindowClientSize(win)
	if ok and w > 0 and h > 0 then
		project.ui:resize(width, height, w, h)
	end
end
resize()
hg.TickClock()

local function run()
	while hg.IsWindowOpen(win) and not project.quit do
		local changed
		changed, width, height = hg.RenderResetToWindow(win, width, height, hg.RF_VSync)
		if changed then
			rect = hg.IntRect(0, 0, width, height)
			resize()
		end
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
			project.level.world:prepare_foliage()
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
