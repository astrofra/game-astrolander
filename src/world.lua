local hg = require("harfang")
local World = require("class")()

function World:init(res, root, index, lighting)
	local name = "levels/level_" .. index
	self.data = assert(loadfile(root .. "/" .. name .. ".lua", "bt", {}))()
	self.scene = hg.Scene()
	if not hg.LoadSceneFromAssets(name .. ".scn", self.scene, res, hg.GetForwardPipelineInfo()) then
		error("Cannot load " .. name)
	end
	self.groups, self.by_name, self.by_uid = {}, {}, {}
	for _, item in ipairs(self.data.nodes) do
		local node = self.scene:GetNode(item.key)
		if not node:IsValid() then
			error("Missing scene node " .. item.key)
		end
		item.node = node
		if lighting and item.model then
			local obj = node:GetObject()
			local pass = assert(({shaded=0, unbaked=0, aoonly=0, nograin=0, ssgi=2, ssr=3, ao=4,
				shadows=5, probe=6, curvature=7, thickness=8, noscatter=9})[lighting], "Unknown lighting view " .. lighting)
			for i = 0, obj:GetMaterialCount() - 1 do
				local material = obj:GetMaterial(i)
				if lighting == "unbaked" then
					hg.SetMaterialTextureRef(material, "uAmbientMap", hg.InvalidTextureRef)
					hg.UpdateMaterialPipelineProgramVariant(material, res)
				elseif lighting == "aoonly" then
					hg.SetMaterialValue(material, "uOpenPBRSurface", hg.Vec4(0, 0, 0, 0))
					hg.SetMaterialValue(material, "uStoneFinish", hg.Vec4(0, 0, 0, 0))
				elseif lighting == "nograin" then
					hg.SetMaterialValue(material, "uStoneFinish", hg.Vec4(0, 0, 0, 0))
				end
				local name = obj:GetMaterialName(i)
				local cut = name == "graphics/tree_mobile.nmm" and 0.5 or name == "graphics/pine_needles.nmm" and 0.1 or 0
				if pass > 0 then
					hg.SetMaterialValue(material, "uOpenPBRSpecularColor", hg.Vec4(1, 1, 1, pass + cut))
				end
			end
		end
		item.tr = node:GetTransform()
		item.pos = item.tr:GetPos()
		item.rot = item.tr:GetRot()
		self.by_uid[node:GetUid()] = item
		self.by_name[item.role] = item
		if item.group then
			local parent = self.data.nodes[item.group + 1]
			self.groups[parent] = self.groups[parent] or {}
			self.groups[parent][item.role] = item
			item.parent = parent
		end
	end
	self.player = self.by_name.player
	self.camera = self.by_name.game_camera
	self.scene:SetCurrentCamera(self.camera.node)
	-- The camera moves from 50 to 100 metres in front of the flight plane.
	-- Keep the pad, ship and foreground together in a cascade at normal zoom.
	local sun = hg.CreateLinearLight(self.scene, hg.RotationMat4(hg.Deg3(49, 32, 0)),
		hg.Color(2.4, 2.2, 1.94), hg.Color(2.1, 2.0, 1.85),
		0, hg.LST_Map, 0.00032, hg.Vec4(45, 70, 90, 144))
	self.sun = sun:GetLight()
	self.scene:Update(0)
	self.physics = hg.SceneBullet3Physics()
	self.clocks = hg.SceneClocks()
	self.physics:SceneCreatePhysicsFromAssets(self.scene)
	for _, item in ipairs(self.data.nodes) do
		if item.body then
			if not self.physics:NodeHasBody(item.node) then
				error("Missing Bullet body " .. item.key)
			end
		end
	end
	local node = self.player.node
	self.physics:NodeSetLinearFactor(node, hg.Vec3(1, 1, 0))
	self.physics:NodeSetAngularFactor(node, hg.Vec3(0, 0, 1))
	self.physics:NodeSetDeactivation(node, false)
	print("Level", index, "nodes", self.scene:GetNodeCount(), "player", self.player.key)
end

function World:close()
	self.physics:Clear()
	self.scene:Clear()
end

return World
