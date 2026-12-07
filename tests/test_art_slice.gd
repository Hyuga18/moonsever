extends GutTest

const PlayerScene := preload("res://scenes/player/player.tscn")
const HuskScene := preload("res://scenes/enemies/husk.tscn")
const WailerScene := preload("res://scenes/enemies/wailer.tscn")
const FieldScene := preload("res://scenes/world/field.tscn")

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


func test_all_nine_glb_assets_and_cel_shaders_load_cleanly() -> void:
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
