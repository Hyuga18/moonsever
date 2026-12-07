extends Node3D

@onready var _sky_controller: SkyController = $SkyController
@onready var _controls_menu: ControlsMenu = $ControlsMenu
@onready var _field: YugureField = $Field
@onready var _player: PlayerController = $Player
@onready var _enemy_spawner: EnemySpawner = $EnemySpawner

# shortcut: debug dusk-to-dawn cycle and fixed run seed until MS-18 wires NightState + retry
const _DEBUG_CYCLE_SECONDS: float = 20.0
const _DEFAULT_RUN_SEED: int = 104729
var _elapsed: float = 0.0


func _ready() -> void:
	var bindings: Dictionary = BindingsStore.load_from_disk()
	BindingsStore.apply_to_input_map(bindings)
	if _controls_menu != null:
		_controls_menu.setup(bindings)
	if _sky_controller != null:
		_sky_controller.set_night_time(0.0)
	if _field != null:
		var layout: Dictionary = _field.build(_DEFAULT_RUN_SEED)
		var spawn: Vector2 = layout["player_spawn"] as Vector2
		if _player != null:
			_player.global_position = Vector3(spawn.x, YugureField.height_at(spawn.x, spawn.y) + 0.05, spawn.y)
			_player.facing = Vector2(0.0, -1.0)
			var forms: FormRunner = _player.get_node_or_null("FormRunner") as FormRunner
			var lantern: LanternController = _player.get_node_or_null("Lantern") as LanternController
			if _field.breakables != null:
				if forms != null:
					forms.area_impact.connect(_on_area_impact)
				if lantern != null:
					lantern.area_impact.connect(_on_area_impact)
			if _enemy_spawner != null:
				_enemy_spawner.setup(_player, forms, lantern)
				_enemy_spawner.spawn_nests(_field.nest_points)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_area_impact(pos: Vector3, radius: float, impulse: float) -> void:
	if _field != null and _field.breakables != null:
		_field.breakables.hit_at(pos, radius, impulse)


func _physics_process(delta: float) -> void:
	_elapsed = fmod(_elapsed + delta, _DEBUG_CYCLE_SECONDS)
	if _sky_controller != null:
		_sky_controller.set_night_time(_elapsed / _DEBUG_CYCLE_SECONDS)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		BindingsStore.release_all_actions()
