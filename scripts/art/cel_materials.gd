class_name CelMaterials
extends RefCounted

const CEL_SHADER_PATH: String = "res://shaders/spatial_toon_cel.gdshader"
const OUTLINE_SHADER_PATH: String = "res://shaders/spatial_toon_outline.gdshader"

const MODEL_TOYA: String = "res://assets/models/toya.glb"
const MODEL_TSUKIKAGE: String = "res://assets/models/tsukikage.glb"
const MODEL_LANTERN: String = "res://assets/models/shrine_lantern.glb"
const MODEL_HUSK: String = "res://assets/models/husk.glb"
const MODEL_WAILER: String = "res://assets/models/wailer.glb"
const MODEL_STONE_LANTERN: String = "res://assets/models/prop_stone_lantern.glb"
const MODEL_FENCE: String = "res://assets/models/prop_fence.glb"
const MODEL_PAPER_DOOR: String = "res://assets/models/prop_paper_door.glb"
const MODEL_TORII: String = "res://assets/models/prop_torii.glb"
const MODEL_MATRON_BODY: String = "res://assets/models/matron_body.glb"
const MODEL_MATRON_MASK_WEEPING: String = "res://assets/models/matron_mask_weeping.glb"
const MODEL_MATRON_MASK_SMILING: String = "res://assets/models/matron_mask_smiling.glb"
const MODEL_MATRON_MASK_CHILD: String = "res://assets/models/matron_mask_child.glb"
const MODEL_MATRON_RIB: String = "res://assets/models/matron_rib.glb"
const MODEL_MATRON_RIB_LEFT: String = "res://assets/models/matron_rib_left.glb"
const MODEL_MATRON_HEARTH: String = "res://assets/models/matron_hearth.glb"
const MODEL_MATRON_LANTERN: String = "res://assets/models/matron_lantern.glb"
const MODEL_CHABUDAI_TABLE: String = "res://assets/models/prop_chabudai_table.glb"
const MODEL_SHOJI_WALL: String = "res://assets/models/prop_shoji_wall.glb"
const MODEL_TORN_LANTERN: String = "res://assets/models/prop_torn_lantern.glb"
const MODEL_BLACKENED_FRAME: String = "res://assets/models/prop_blackened_frame.glb"
const MODEL_WARDEN: String = "res://assets/models/warden.glb"
const MODEL_MIMIC: String = "res://assets/models/mimic.glb"
const MODEL_MIMIC_DISGUISE: String = "res://assets/models/mimic_disguise.glb"
const MODEL_DROWNER: String = "res://assets/models/drowner.glb"
const MODEL_SWARMLING: String = "res://assets/models/swarmling.glb"
const MODEL_ELITE_MASK: String = "res://assets/models/elite_mask.glb"

static var _cel_shader: Shader
static var _outline_shader: Shader
static var _outline_cache: Dictionary = {}
static var _scene_cache: Dictionary = {}
static var _static_mat_cache: Dictionary = {}


static func get_cel_shader() -> Shader:
	if _cel_shader == null and ResourceLoader.exists(CEL_SHADER_PATH):
		_cel_shader = load(CEL_SHADER_PATH) as Shader
	return _cel_shader


static func get_outline_shader() -> Shader:
	if _outline_shader == null and ResourceLoader.exists(OUTLINE_SHADER_PATH):
		_outline_shader = load(OUTLINE_SHADER_PATH) as Shader
	return _outline_shader


static func get_outline_pass(width: float) -> ShaderMaterial:
	var key: int = int(roundf(clampf(width, 0.0, 0.08) * 1000.0))
	if key <= 0:
		return null
	if _outline_cache.has(key):
		return _outline_cache[key] as ShaderMaterial
	var shader: Shader = get_outline_shader()
	if shader == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"outline_width", float(key) * 0.001)
	_outline_cache[key] = mat
	return mat


static func load_model(path: String) -> Node3D:
	if path.is_empty():
		return null
	var packed: PackedScene = _scene_cache.get(path, null) as PackedScene
	if packed == null:
		if not ResourceLoader.exists(path):
			return null
		packed = load(path) as PackedScene
		if packed == null:
			return null
		_scene_cache[path] = packed
	var inst: Node = packed.instantiate()
	if inst is Node3D:
		return inst as Node3D
	if inst != null:
		inst.free()
	return null


static func make_cel(
	albedo: Color,
	emit: Color = Color.BLACK,
	emit_energy: float = 0.0,
	outline_width: float = 0.018,
	add_outline: bool = true,
) -> ShaderMaterial:
	var shader: Shader = get_cel_shader()
	if shader == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"albedo_color", albedo)
	mat.set_shader_parameter(&"emission_color", emit)
	mat.set_shader_parameter(&"emission_energy", maxf(0.0, emit_energy))
	if add_outline and outline_width > 0.0 and emit_energy < 0.8:
		mat.next_pass = get_outline_pass(outline_width)
	return mat


static func make_cel_or_standard(
	albedo: Color,
	emit: Color = Color.BLACK,
	emit_energy: float = 0.0,
	outline_width: float = 0.018,
	add_outline: bool = true,
	roughness: float = 0.9,
) -> Material:
	var cel: ShaderMaterial = make_cel(albedo, emit, emit_energy, outline_width, add_outline)
	if cel != null:
		return cel
	var std := StandardMaterial3D.new()
	std.albedo_color = albedo
	std.roughness = roughness
	if emit_energy > 0.0:
		std.emission_enabled = true
		std.emission = emit
		std.emission_energy_multiplier = emit_energy
	return std


static func from_standard(
	src: Material,
	outline_width: float = 0.018,
	add_outline: bool = true,
	shared: bool = false,
) -> ShaderMaterial:
	if src is ShaderMaterial and (src as ShaderMaterial).shader == get_cel_shader():
		return src as ShaderMaterial
	var albedo := Color(0.55, 0.58, 0.65, 1.0)
	var emit := Color.BLACK
	var emit_energy: float = 0.0
	if src is BaseMaterial3D:
		var b: BaseMaterial3D = src as BaseMaterial3D
		albedo = b.albedo_color
		if b.emission_enabled:
			emit = b.emission
			emit_energy = b.emission_energy_multiplier
	if shared:
		var cache_key: String = "%s|%s|%.2f|%.3f|%s" % [
			albedo.to_html(false),
			emit.to_html(false),
			emit_energy,
			outline_width,
			str(add_outline),
		]
		var cached: ShaderMaterial = _static_mat_cache.get(cache_key, null) as ShaderMaterial
		if cached != null:
			return cached
		var built: ShaderMaterial = make_cel(albedo, emit, emit_energy, outline_width, add_outline)
		if built != null:
			_static_mat_cache[cache_key] = built
		return built
	return make_cel(albedo, emit, emit_energy, outline_width, add_outline)


static func apply_to_tree(
	root: Node,
	outline_width: float = 0.018,
	add_outline: bool = true,
	shared: bool = false,
) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	if root == null or get_cel_shader() == null:
		return out
	var local_map: Dictionary = {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child: Node in node.get_children():
			stack.append(child)
		if not (node is MeshInstance3D):
			continue
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.material_override != null:
			var converted_ov: ShaderMaterial = _convert_dedup(mi.material_override, local_map, out, outline_width, add_outline, shared)
			if converted_ov != null:
				mi.material_override = converted_ov
			continue
		var surf_count: int = mi.mesh.get_surface_count()
		for s: int in range(surf_count):
			var surf_mat: Material = mi.get_surface_override_material(s)
			if surf_mat == null:
				surf_mat = mi.mesh.surface_get_material(s)
			var converted: ShaderMaterial = _convert_dedup(surf_mat, local_map, out, outline_width, add_outline, shared)
			if converted != null:
				mi.set_surface_override_material(s, converted)
	return out


static func _convert_dedup(
	src: Material,
	local_map: Dictionary,
	out: Array[ShaderMaterial],
	outline_width: float,
	add_outline: bool,
	shared: bool,
) -> ShaderMaterial:
	var key: int = src.get_instance_id() if src != null else 0
	if local_map.has(key):
		return local_map[key] as ShaderMaterial
	var mat: ShaderMaterial = from_standard(src, outline_width, add_outline, shared)
	if mat != null:
		local_map[key] = mat
		out.append(mat)
	return mat


static func set_flash(mats: Array[ShaderMaterial], col: Color, amount: float, energy: float = 1.8) -> void:
	var a: float = clampf(amount, 0.0, 1.0)
	for mat: ShaderMaterial in mats:
		if mat == null:
			continue
		mat.set_shader_parameter(&"flash_color", col)
		mat.set_shader_parameter(&"flash_amount", a)
		mat.set_shader_parameter(&"flash_energy", energy)


static func clear_flash(mats: Array[ShaderMaterial]) -> void:
	for mat: ShaderMaterial in mats:
		if mat != null:
			mat.set_shader_parameter(&"flash_amount", 0.0)


static func replace_with_model(
	parent: Node3D,
	model_path: String,
	node_name: String,
	hide_names: Array[String],
	outline_width: float = 0.018,
	add_outline: bool = true,
	shared: bool = false,
) -> Array[ShaderMaterial]:
	var model: Node3D = load_model(model_path)
	if model == null:
		return apply_to_tree(parent, outline_width, add_outline, shared)
	if hide_names.is_empty():
		for child: Node in parent.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
	else:
		for child_name: String in hide_names:
			var old_node: Node3D = parent.get_node_or_null(child_name) as Node3D
			if old_node != null:
				old_node.visible = false
	model.name = node_name
	parent.add_child(model)
	return apply_to_tree(model, outline_width, add_outline, shared)
