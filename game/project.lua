local hg = require("harfang")
local Project = require("class")()

function Project:init(res)
	self.scene = hg.Scene()
	local camera = hg.CreateCamera(self.scene, hg.TranslationMat4(hg.Vec3(0, 0, -6)), 0.1, 200)
	self.scene:SetCurrentCamera(camera)
	hg.CreateLinearLight(self.scene, hg.RotationMat4(hg.Deg3(35, -35, 0)), hg.Color.White, hg.Color.White)
	local program = hg.LoadPipelineProgramRefFromAssets("core/shader/openpbr.hps", res, hg.GetForwardPipelineInfo())
	local material = hg.CreateMaterial(program, "uOpenPBRBaseColor", hg.Vec4(1, 0.28, 0.07, 1))
	local mesh = res:AddModel("probe", hg.CreateCubeModel(hg.VertexLayoutPosFloatNormUInt8(), 2, 2, 2))
	self.node = hg.CreateObject(self.scene, hg.Mat4.Identity, mesh, {material})
	self.t = 0
end

function Project:update(dt, keyboard)
	self.quit = keyboard:Down(hg.K_Escape)
	self.t = self.t + dt
	self.node:GetTransform():SetRot(hg.Vec3(self.t, self.t * 0.7, 0))
	self.scene:Update(hg.time_from_sec_f(dt))
end

function Project:draw()
end

function Project:close()
	self.scene:Clear()
end

return Project
