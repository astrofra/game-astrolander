local hg = require("harfang")
local UI = require("class")()
local view = 220
local white = hg.Vec4(1, 1, 1, 1)
local uv = {hg.Vec2(0, 0), hg.Vec2(1, 0), hg.Vec2(1, 1), hg.Vec2(0, 1)}
local indices = {0, 1, 2, 0, 2, 3}

function UI:init(root)
	self.offset = 0
	self.font_program = hg.LoadProgramFromAssets("core/shader/font")
	self.sprite_program = hg.LoadProgramFromAssets("core/shader/sprite")
	self.state = hg.ComputeRenderState(hg.BM_Alpha, hg.DT_Always, hg.FC_Disabled, false)
	self.quad = hg.Vertices(hg.VertexLayoutPosFloatTexCoord0UInt8(), 4)
	self.textures, self.fonts = {}, {}
	self.languages = assert(loadfile(root .. "/locale.lua", "bt", {}))()
	self.white = white
	self.cream = hg.Vec4(1, 0.93, 0.71, 1)
	self.blue = hg.Vec4(117/255, 155/255, 168/255, 1)
	self.red = hg.Vec4(1, 0.21, 0.11, 1)
	self.ink = hg.Vec4(0.045, 0.055, 0.1, 1)
	self.shade = hg.Vec4(0.035, 0.045, 0.085, 0.86)
	self.green = hg.Vec4(0.64, 0.94, 0.24, 1)
end

function UI:language(code)
	if self.code == code then
		return
	end
	self.code = code
	self.strings = self.languages[code] or self.languages.en
	if self.strings ~= self.languages.en then
		setmetatable(self.strings, {__index = self.languages.en})
	end
	local glyphs = {}
	for n = 32, 126 do
		glyphs[n] = true
	end
	for _, text in pairs(self.strings) do
		for _, cp in utf8.codes(text) do
			if cp >= 32 then
				glyphs[cp] = true
			end
		end
	end
	local list = {}
	for cp in pairs(glyphs) do
		list[#list + 1] = utf8.char(cp)
	end
	self.glyphs = table.concat(list)
end

-- Keep the menus centred on a 1280 x 720 canvas. Extra space on a
-- taller or wider display belongs to the scene and the edge-anchored HUD.
function UI:resize(width, height, client_w, client_h)
	self.width, self.height = width, height
	self.scale = math.min(width / 1280, height / 720)
	self.w, self.h = width / self.scale, height / self.scale
	self.left, self.top = 640 - self.w / 2, 360 - self.h / 2
	self.right, self.bottom = self.left + self.w, self.top + self.h
	self.client_w, self.client_h = client_w, client_h
	-- Rasterize text at the initial native resolution. Reuse the glyph
	-- atlases when resizing a window instead of baking one per resize.
	self.font_scale = self.font_scale or self.scale
	local ratio = self.scale / self.font_scale
	self.font_matrix = hg.ScaleMat4(hg.Vec3(ratio, ratio, 1))
end

function UI:begin(clear)
	hg.SetView2D(view, 0, 0, self.width, self.height, -1, 1, clear and (hg.CF_Color | hg.CF_Depth) or 0,
		hg.Color.Black, 1, 0, false)
	hg.SetViewMode(view, hg.VM_Sequential)
end

function UI:texture(file)
	if not self.textures[file] then
		local tex, info = hg.LoadTextureFromAssets("ui/" .. file, 0)
		self.textures[file] = {image=tex, w=info.width, h=info.height,
			uniform={hg.MakeUniformSetTexture("u_tex", tex, 0)}}
	end
	return self.textures[file]
end

-- Rotate in logical coordinates before mapping to the framebuffer.
function UI:rect(x, y, w, h, color, file, angle, mode, amount)
	x, y = x + self.offset - self.left, y - self.top
	local tex = self:texture(file or "hud_button.png")
	local c, s = math.cos(angle or 0), math.sin(angle or 0)
	for i, t in ipairs(uv) do
		local dx, dy = (t.x - 0.5) * w, (t.y - 0.5) * h
		local p = hg.Vec3((x + w * 0.5 + dx*c - dy*s) * self.scale, (y + h * 0.5 + dx*s + dy*c) * self.scale, 0)
		self.quad:Begin(i - 1):SetPos(p):SetTexCoord0(t):End()
	end
	local uniforms = {hg.MakeUniformSetValue("u_color", color or white),
		hg.MakeUniformSetValue("u_mode", hg.Vec4(mode or (file and 0 or 1), amount or 0, 0, 0))}
	hg.DrawTriangles(view, indices, self.quad, self.sprite_program, uniforms, tex.uniform, self.state)
end

function UI:image(file, x, y, w, h, alpha, angle)
	self:rect(x, y, w, h, alpha and hg.Vec4(1, 1, 1, alpha) or white, file, angle)
end

function UI:text(text, x, y, size, color, align, body, limit)
	local family = type(body) == "string" and body or (body and "yanone_kaffeesatz" or "banksb20caps")
	if self.code == "jp" and family ~= "profont" then
		family = "tabimyou"
	end
	local font
	repeat
		local key = self.code .. family .. size
		if not self.fonts[key] then
			local glyphs = family == "profont" and "0123456789'\": " or self.glyphs
			self.fonts[key] = hg.LoadFontFromAssets("ui/" .. family .. ".ttf", size * self.font_scale, 1024, 2, glyphs)
		end
		font = self.fonts[key]
		size = size - 4
	until not limit or size < 15 or hg.GetWidth(hg.ComputeTextRect(font, tostring(text))) <= limit * self.font_scale
	local pos = hg.Vec3((x + self.offset - self.left) * self.font_scale, (y - self.top) * self.font_scale, 0)
	hg.DrawText(view, font, tostring(text), self.font_program, "u_tex", 0,
		self.font_matrix, pos, align or hg.DTHA_Center, hg.DTVA_Center,
		{hg.MakeUniformSetValue("u_color", color or white)}, {}, self.state)
end

function UI:hit(x, y, w, h)
	return self.x >= x and self.x <= x + w and self.y >= y and self.y <= y + h
end

function UI:input(mouse, dt)
	self.x = self.left + mouse:X() * self.w / self.client_w
	self.y = self.bottom - mouse:Y() * self.h / self.client_h
	self.clicked = mouse:Pressed(hg.MB_0)
	self.moved = mouse:DtX() ~= 0 or mouse:DtY() ~= 0
	self.cursor = (self.moved or self.clicked) and 2 or math.max(0, (self.cursor or 0) - dt)
end

function UI:drawCursor()
	if self.cursor and self.cursor > 0 then
		self:image("cursor.png", self.x, self.y, 36, 36, math.min(1, self.cursor * 3))
	end
end

return UI
