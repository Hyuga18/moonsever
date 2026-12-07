extends GutTest

const PlayerScene := preload("res://scenes/player/player.tscn")
const HuskScene := preload("res://scenes/enemies/husk.tscn")
const WailerScene := preload("res://scenes/enemies/wailer.tscn")
const FieldScene := preload("res://scenes/world/field.tscn")
const MatronScene := preload("res://scenes/boss/matron.tscn")

const ALL_MODELS: Array[String] = [
	CelMaterials.MODEL_TOYA,
	CelMaterials.MODEL_TSUKIKAGE,
	CelMaterials.MODEL_LANTERN,
	CelMaterials.MODEL_HUSK,
	CelMaterials.MODEL_WAILER,
	CelMaterials.MODEL_STONE_LANTERN,
	CelMaterials.MODEL_FENCE,
	CelMaterials.MODEL_PAPER_DOOR,
	CelMaterials.MODEL_TORII,
	CelMaterials.MODEL_MATRON_BODY,
	CelMaterials.MODEL_MATRON_MASK_WEEPING,
	CelMaterials.MODEL_MATRON_MASK_SMILING,
	CelMaterials.MODEL_MATRON_MASK_CHILD,
	CelMaterials.MODEL_MATRON_RIB,
	CelMaterials.MODEL_MATRON_RIB_LEFT,
	CelMaterials.MODEL_MATRON_HEARTH,
	CelMaterials.MODEL_MATRON_LANTERN,
	CelMaterials.MODEL_CHABUDAI_TABLE,
	CelMaterials.MODEL_SHOJI_WALL,
	CelMaterials.MODEL_TORN_LANTERN,
	CelMaterials.MODEL_BLACKENED_FRAME,
	CelMaterials.MODEL_WARDEN,
	CelMaterials.MODEL_MIMIC,
	CelMaterials.MODEL_MIMIC_DISGUISE,
	CelMaterials.MODEL_DROWNER,
	CelMaterials.MODEL_SWARMLING,
	CelMaterials.MODEL_ELITE_MASK,
]


func after_each() -> void:
	await get_tree().process_frame


func _count_mesh_surfaces(root: Node) -> int:
	var total: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c: Node in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			total += (n as MeshInstance3D).mesh.get_surface_count()
	return total


func test_all_glb_assets_and_cel_shaders_load_cleanly() -> void:
	var cel_shader: Shader = CelMaterials.get_cel_shader()
	var outline_shader: Shader = CelMaterials.get_outline_shader()
	assert_not_null(cel_shader, "spatial_toon_cel.gdshader should load")
	assert_not_null(outline_shader, "spatial_toon_outline.gdshader should load")
	assert_gt(cel_shader.code.length(), 100)
	assert_gt(outline_shader.code.length(), 60)

	for path: String in ALL_MODELS:
		assert_true(ResourceLoader.exists(path), "Missing exported model: %s" % path)
		var inst: Node3D = CelMaterials.load_model(path)
		assert_not_null(inst, "Failed to instantiate: %s" % path)
		if inst != null:
			assert_gt(_count_mesh_surfaces(inst), 0, "Model has no mesh surfaces: %s" % path)
			var mats: Array[ShaderMaterial] = CelMaterials.apply_to_tree(inst, 0.018, true, false)
			assert_gt(mats.size(), 0, "Expected converted cel materials on %s" % path)
			CelMaterials.set_flash(mats, Color.WHITE, 0.8, 2.0)
			assert_almost_eq(float(mats[0].get_shader_parameter(&"flash_amount")), 0.8, 0.001)
			CelMaterials.clear_flash(mats)
			assert_almost_eq(float(mats[0].get_shader_parameter(&"flash_amount")), 0.0, 0.001)
			inst.free()


func test_player_husk_wailer_mount_models_and_preserve_glint_and_stealth() -> void:
	var player: PlayerController = PlayerScene.instantiate() as PlayerController
	add_child_autofree(player)
	assert_not_null(player.get_node_or_null("Visual/ToyaModel"))
	var blade: Node3D = player.get_node_or_null("Visual/Tsukikage") as Node3D
	assert_not_null(blade)
	assert_not_null(blade.get_node_or_null("TsukikageModel"))
	assert_not_null(player.get_node_or_null("Visual/LanternHip/ShrineLanternModel"))
	var forms: FormRunner = player.get_node("FormRunner") as FormRunner
	assert_eq(forms._glint_mesh.get_parent(), blade, "Resonance glint must stay attached to Visual/Tsukikage")

	var husk: HuskEnemy = HuskScene.instantiate() as HuskEnemy
	add_child_autofree(husk)
	assert_not_null(husk.get_node_or_null("Visual/HuskModel"))
	assert_gt(husk._cel_mats.size(), 0)
	husk.take_hit({"dmg": 5.0, "element": Arsenal.STYLE_EMBER})
	assert_gt(float(husk._cel_mats[0].get_shader_parameter(&"flash_amount")), 0.5)

	var wailer: WailerEnemy = WailerScene.instantiate() as WailerEnemy
	add_child_autofree(wailer)
	assert_not_null(wailer.get_node_or_null("Visual/WailerModel"))
	assert_true(wailer.visible, "Wailer root stays visible for dark reflection hits")
	assert_false(wailer.is_revealed(), "Wailer visual mesh stays hidden in darkness")
	wailer.take_hit({"dmg": 5.0, "element": Arsenal.STYLE_MOON})
	assert_true(wailer.is_revealed(), "Hit-flash reveals Wailer briefly")
	assert_gt(float(wailer._cel_mats[0].get_shader_parameter(&"flash_amount")), 0.5)


func test_field_mounts_torii_gates_and_sky_realm_tint_shifts_fog() -> void:
	var field: YugureField = FieldScene.instantiate() as YugureField
	add_child_autofree(field)
	field.build(11)
	var boss_sq: Node = field.get_node_or_null("Generated/BossSquare")
	assert_not_null(boss_sq)
	var torii_count: int = 0
	for child: Node in boss_sq.get_children():
		if child.name.begins_with("ToriiGate") and child.get_node_or_null("ToriiModel") != null:
			torii_count += 1
	assert_eq(torii_count, 2, "Expected North and South Torii gates on boss square")

	var prop_body: StaticBody3D = field.breakables.add_prop(Breakables.KIND_PAPER_DOOR, Vector3(12.0, 0.0, 12.0))
	assert_not_null(prop_body.get_node_or_null("PropModel"))

	var sky_ctrl := SkyController.new()
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.volumetric_fog_enabled = true
	we.environment = env
	var light := DirectionalLight3D.new()
	sky_ctrl.world_environment = we
	sky_ctrl.moon_light = light
	add_child_autofree(we)
	add_child_autofree(light)
	add_child_autofree(sky_ctrl)

	sky_ctrl.set_night_time(0.5)
	var base_fog: Color = env.fog_light_color
	sky_ctrl.set_realm_tint(Arsenal.STYLE_EMBER, 0.7)
	sky_ctrl.set_night_time(0.5)
	assert_gt(env.fog_light_color.r, base_fog.r + 0.15)
	sky_ctrl.set_realm_tint(&"", 0.0)
	sky_ctrl.set_night_time(0.5)
	assert_almost_eq(env.fog_light_color.r, base_fog.r, 0.001)


func test_matron_and_empty_house_mount_modular_blender_models() -> void:
	var player: PlayerController = PlayerScene.instantiate() as PlayerController
	add_child_autofree(player)
	var matron: MatronBoss = MatronScene.instantiate() as MatronBoss
	add_child_autofree(matron)
	matron.setup(player, player.get_node("FormRunner") as FormRunner, null, 7)
	var body_model: Node3D = matron.get_node_or_null("Rig/MatronBodyModel") as Node3D
	assert_not_null(body_model)
	assert_almost_eq(body_model.rotation.y, PI, 0.001, "MatronBodyModel rotates PI onto +Z rig")
	assert_not_null(matron.get_node_or_null("Rig/Hearth/HearthModel"))
	var mask0_model: Node3D = matron.get_node_or_null("Rig/Mask0/MaskModel") as Node3D
	assert_not_null(mask0_model)
	assert_almost_eq(mask0_model.rotation.y, PI, 0.001)
	for ri: int in range(6):
		var rp: Node3D = matron.get_node_or_null("Rig/RibPivot%d" % ri) as Node3D
		assert_not_null(rp)
		assert_not_null(rp.get_node_or_null("RibModel"))
		assert_gt(rp.scale.x, 0.0, "Positive scale avoids inverted backface culling on left ribs")
		assert_gt(absf(rp.rotation.y), 0.30, "Closed GLB ribs stay parted instead of overlapping")
	for li: int in range(3):
		var lm: Node = matron.get_node_or_null("Rig/LanternModel%d" % li)
		assert_not_null(lm, "Missing Matron lantern %d" % li)
		var core: MeshInstance3D = lm.find_child("EmberCore", true, false) as MeshInstance3D
		assert_not_null(core, "Lantern %d missing EmberCore slot" % li)
		assert_not_null(core.get_surface_override_material(0), "Lantern %d EmberCore bound for Phase 2 glow" % li)
	assert_not_null(matron.get_node_or_null("EmptyHouseRig/FusumaDoor0/ShojiWallModel"))
	assert_not_null(matron.get_node_or_null("EmptyHouseRig/SideDiningTable/ChabudaiModel"))
	assert_not_null(matron.get_node_or_null("EmptyHouseRig/HangingLantern0"))
	assert_not_null(matron.get_node_or_null("EmptyHouseRig/BlackenedFrame0"))

	# Mask hit-flash updates cel shader uniforms cleanly, and DoorLungeMask faces travel dir (-Z).
	matron.wake()
	matron.get_mask_part(0).take_hit({"dmg": 5.0, "element": Arsenal.STYLE_EMBER})
	var mask0_mats: Array[ShaderMaterial] = matron._mask_cel_mats[0] as Array[ShaderMaterial]
	assert_gt(mask0_mats.size(), 0)
	assert_gt(float(mask0_mats[0].get_shader_parameter(&"flash_amount")), 0.5)

	player.global_position = Vector3.ZERO
	matron._spawn_door_lunge(0.0)
	assert_eq(matron._door_lunges.size(), 1)
	var lunge_node: Node3D = matron._door_lunges[0]["node"] as Node3D
	var lunge_dir: Vector2 = matron._door_lunges[0]["dir"] as Vector2
	var forward_3d: Vector3 = -lunge_node.global_transform.basis.z
	var forward_2d := Vector2(forward_3d.x, forward_3d.z).normalized()
	assert_gt(forward_2d.dot(lunge_dir), 0.99, "DoorLungeMask -Z front must align with lunge travel direction")
	matron._clear_door_lunges()


func test_blight_actors_mount_models_and_toggle_armor_disguise_and_elite_mask() -> void:
	var warden := BlightActor.new()
	warden.setup(BlightActor.KIND_WARDEN, Vector2.ZERO, BlightRules.MASK_FLAMEBOUND, 1.0)
	add_child_autofree(warden)
	assert_not_null(warden.get_node_or_null("Visual/TrueBody/WardenModel"))
	var armor_node: Node3D = warden.get_node("Visual/TrueBody/WardenModel").find_child("ArmorShell", true, false) as Node3D
	assert_not_null(armor_node, "Warden must expose detachable ArmorShell")
	assert_true(armor_node.visible)
	warden.armor = 0.0
	warden._sync_visual_state()
	assert_false(armor_node.visible, "ArmorShell hides when Warden armor breaks")
	var elite_mask: Node3D = warden.get_node_or_null("Visual/EliteMask") as Node3D
	assert_not_null(elite_mask)
	var crest: MeshInstance3D = elite_mask.find_child("PowerCrest", true, false) as MeshInstance3D
	assert_not_null(crest, "Elite mask must preserve PowerCrest")
	assert_not_null(crest.get_surface_override_material(0), "PowerCrest must carry tinted material override")

	var mimic := BlightActor.new()
	mimic.setup(BlightActor.KIND_MIMIC, Vector2(4.0, 0.0))
	add_child_autofree(mimic)
	assert_not_null(mimic.get_node_or_null("Visual/TrueBody/MimicModel"))
	assert_not_null(mimic.get_node_or_null("Visual/Disguise/DisguiseModel"))

	var drowner := BlightActor.new()
	drowner.setup(BlightActor.KIND_DROWNER, Vector2(8.0, 0.0))
	add_child_autofree(drowner)
	assert_not_null(drowner.get_node_or_null("Visual/TrueBody/DrownerModel"))

	var swarm := BlightActor.new()
	swarm.setup(BlightActor.KIND_SWARMLING, Vector2(12.0, 0.0))
	add_child_autofree(swarm)
	assert_not_null(swarm.get_node_or_null("Visual/TrueBody/SwarmlingModel"))
