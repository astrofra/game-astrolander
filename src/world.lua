local hg = require("harfang")
local World = require("class")()

-- Only individual plants have a usable root pivot. The sea meshes grow along Z.
local function foliage_motion(model)
	if model:match("^graphics/PropBush") then return 0.055, 0 end
	if model == "graphics/tree_0_mobile.nmg" then return 0.034, 0 end
	if model:match("^graphics/back_tree_") then return 0.023, 0 end
	if model:match("^graphics/SeaPropHelix") then return 0.065, 1 end
	if model:match("^graphics/SeaPropShell") then return 0.038, 1 end
end

function World:init(res, root, index, lighting)
	local name = "levels/level_" .. index
	self.data = assert(loadfile(root .. "/" .. name .. ".lua", "bt", {}))()
	self.scene = hg.Scene()
	if not hg.LoadSceneFromAssets(name .. ".scn", self.scene, res, hg.GetForwardPipelineInfo()) then
		error("Cannot load " .. name)
	end
	self.groups, self.by_name, self.by_uid = {}, {}, {}
	self.foliage, self.wind_time = {}, 0
	local pass = lighting and assert(({shaded=0, still=0, unbaked=0, aoonly=0, ssgi=2, ssr=3, ao=4,
		shadows=5, probe=6, curvature=7, thickness=8, noscatter=9, nobevel=10, nograin=11, flatgrain=12})[lighting],
		"Unknown lighting view " .. lighting) or 0
	for _, item in ipairs(self.data.nodes) do
		local node = self.scene:GetNode(item.key)
		if not node:IsValid() then
			error("Missing scene node " .. item.key)
		end
		item.node = node
		if item.model then
			local sway, aquatic = foliage_motion(item.model)
			local obj = node:GetObject()
			for i = 0, obj:GetMaterialCount() - 1 do
				local material = obj:GetMaterial(i)
				if sway and lighting ~= "still" then
					self.foliage[#self.foliage + 1] = {material=material, motion=hg.Vec4(0, 0, sway, aquatic)}
				end
				if lighting == "unbaked" then
					hg.SetMaterialTextureRef(material, "uAmbientMap", hg.InvalidTextureRef)
					hg.UpdateMaterialPipelineProgramVariant(material, res)
				elseif lighting == "aoonly" then
					hg.SetMaterialValue(material, "uOpenPBRSurface", hg.Vec4(0, 0, 0, 0))
					hg.SetMaterialValue(material, "uStoneFinish", hg.Vec4(0, 0, 0, 0))
				end
				if pass > 0 then
					local name = obj:GetMaterialName(i)
					local cut = name == "graphics/tree_mobile.nmm" and 0.5 or name == "graphics/pine_needles.nmm" and 0.1 or 0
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

-- A rendered frame may cover zero or several ticks. Use the last submitted
-- pose for AAA velocity, including when a pause freezes the simulation.
function World:prepare_foliage()
	for _, plant in ipairs(self.foliage) do
		local motion = plant.motion
		motion.x, motion.y = self.wind_time, self.last_wind_time or self.wind_time
		hg.SetMaterialValue(plant.material, "uFoliageMotion", motion)
	end
	self.last_wind_time = self.wind_time
end

function World:close()
	self.physics:Clear()
	self.scene:Clear()
end

return World
