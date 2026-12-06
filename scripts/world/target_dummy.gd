class_name TargetDummy
extends StaticBody3D

# shortcut: gray-box combat target dummy for testing MS-13 Forms until MS-16 enemies replace it
const _IDLE_COLOR := Color(0.24, 0.27, 0.35, 1.0)
const _EMBER_FLASH := Color(0.96, 0.45, 0.16, 1.0)
const _MOON_FLASH := Color(0.58, 0.78, 1.0, 1.0)
const _GOLD_FLASH := Color(1.0, 0.88, 0.45, 1.0)

var last_hit: Dictionary = {}
var total_damage: float = 0.0

var _flash_left: float = 0.0
var _mat: StandardMaterial3D
var _label: Label3D


func _ready() -> void:
	collision_layer = Tuning.LAYER_ENEMY
	collision_mask = 0
	add_to_group(&"combat_target")

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 2.0
	col.shape = cap
	col.position = Vector3(0.0, 1.0, 0.0)
	add_child(col)

	var body := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.45
	mesh.height = 2.0
	body.mesh = mesh
	body.position = Vector3(0.0, 1.0, 0.0)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = _IDLE_COLOR
	_mat.roughness = 0.7
	body.material_override = _mat
	add_child(body)

	_label = Label3D.new()
	_label.position = Vector3(0.0, 2.35, 0.0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 42
	_label.modulate = Color(0.95, 0.91, 0.84, 1.0)
	_label.text = "Dummy"
	add_child(_label)


func _physics_process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left = maxf(0.0, _flash_left - delta)
		if _flash_left <= 0.0 and _mat != null:
			_mat.albedo_color = _IDLE_COLOR
			_mat.emission_enabled = false


func take_hit(event: Dictionary) -> void:
	last_hit = event
	var dmg: float = float(event.get("dmg", 0.0))
	total_damage += dmg
	var is_res: bool = bool(event.get("resonance", false))
	var is_ecl: bool = bool(event.get("eclipse", false))
	var elem: StringName = event.get("element", Arsenal.STYLE_EMBER) as StringName

	var col: Color = _GOLD_FLASH if (is_res or is_ecl) else (_EMBER_FLASH if elem == Arsenal.STYLE_EMBER else _MOON_FLASH)
	if _mat != null:
		_mat.albedo_color = col
		_mat.emission_enabled = true
		_mat.emission = col
		_mat.emission_energy_multiplier = 1.6
	_flash_left = 0.22

	if _label != null:
		var tags: PackedStringArray = PackedStringArray()
		if is_res:
			tags.append("RESONANCE")
		if is_ecl:
			tags.append("ECLIPSE")
		var suffix: String = (" " + " ".join(tags) + "!") if not tags.is_empty() else ""
		_label.text = "%d%s" % [int(roundf(dmg)), suffix]
