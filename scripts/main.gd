extends Node3D

@onready var _sky_controller: SkyController = $SkyController
@onready var _controls_menu: ControlsMenu = $ControlsMenu

# shortcut: debug dusk-to-dawn cycle until MS-18 wires NightState
const _DEBUG_CYCLE_SECONDS: float = 20.0
var _elapsed: float = 0.0


func _ready() -> void:
	var bindings: Dictionary = BindingsStore.load_from_disk()
	BindingsStore.apply_to_input_map(bindings)
	if _controls_menu != null:
		_controls_menu.setup(bindings)
	if _sky_controller != null:
		_sky_controller.set_night_time(0.0)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	_elapsed = fmod(_elapsed + delta, _DEBUG_CYCLE_SECONDS)
	if _sky_controller != null:
		_sky_controller.set_night_time(_elapsed / _DEBUG_CYCLE_SECONDS)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		BindingsStore.release_all_actions()
