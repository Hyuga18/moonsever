class_name SandboxController
extends RefCounted
## Applies the Controls-menu sandbox toggles, Style picker, and debug actions to the live run.
## Any sandbox use marks the run so RunDirector withholds Embers and Blood Moon unlocks.

const _HUSK_DIST: float = 6.0
const _WAILER_DIST: float = 7.0
const _SPAWN_MARGIN: float = 4.0
const _MIN_CLEARANCE: float = 2.5
const _LATERAL_OFFSETS: Array[float] = [0.0, -2.2, 2.2, -3.8, 3.8]

var spawn_seq: int = 0

var _sandbox: SandboxState
var _run: RunDirector
var _night: NightState
var _realm: RealmState
var _pressure: NightPressure
var _player: PlayerController
var _forms: FormRunner
var _lantern: LanternController
var _menu: ControlsMenu
var _spawner: EnemySpawner
var _matron: MatronBoss
var _sync_hud_fn: Callable
var _retry_fn: Callable
var _hp_refilled_fn: Callable


func setup(
	sandbox: SandboxState,
	run: RunDirector,
	night: NightState,
	realm: RealmState,
	pressure: NightPressure,
	player: PlayerController,
	forms: FormRunner,
	lantern: LanternController,
	menu: ControlsMenu,
	spawner: EnemySpawner,
	matron: MatronBoss,
	sync_hud_fn: Callable,
	retry_fn: Callable,
	hp_refilled_fn: Callable,
) -> void:
	_sandbox = sandbox
	_run = run
	_night = night
	_realm = realm
	_pressure = pressure
	_player = player
	_forms = forms
	_lantern = lantern
	_menu = menu
	_spawner = spawner
	_matron = matron
	_sync_hud_fn = sync_hud_fn
	_retry_fn = retry_fn
	_hp_refilled_fn = hp_refilled_fn


func apply_state(refill_active: bool) -> void:
	var stats: CombatStats = _player.stats if _player != null else null
	var arsenal: Arsenal = _forms.arsenal if _forms != null else null
	var rules: LanternRules = _lantern.rules if _lantern != null else null
	_sandbox.apply_to(stats, arsenal, rules, _night)
	if _player != null:
		_player.allow_dodge_cancel = _sandbox.zero_cooldowns
	if refill_active:
		for key: StringName in SandboxState.KEYS:
			if _sandbox.get_flag(key):
				_refill_resource(key)
	if _menu != null:
		_menu.sync_sandbox(_sandbox.to_dict())
		if _forms != null:
			_menu.sync_sandbox_styles(_forms.arsenal.carried)
	_sync_hud_fn.call(0.0)


func _refill_resource(key: StringName) -> void:
	if _night.outcome != NightState.OUTCOME_RUNNING:
		return
	if key == SandboxState.KEY_UNLIMITED_SPIRIT and _player != null:
		_player.stats.spirit = _player.stats.max_spirit
	elif key == SandboxState.KEY_GOD_MODE and _player != null:
		_player.stats.hp = _player.stats.max_hp
		_hp_refilled_fn.call()
	elif key == SandboxState.KEY_UNLIMITED_FLARE and _lantern != null:
		_lantern.rules.charges = Tuning.LANTERN_FLARE_CHARGES
		_pressure.oil = _pressure.oil_max


func on_menu_closed() -> void:
	spawn_seq = 0


func on_flag_toggled(key: StringName, enabled: bool) -> void:
	if not _sandbox.set_flag(key, enabled):
		return
	if enabled:
		_run.sandbox_used = true
		_refill_resource(key)
	apply_state(false)
	if _menu != null:
		_menu.set_sandbox_status("%s: %s." % [
			SandboxState.display_label(key),
			"ON" if enabled else "OFF",
		])


func on_all_toggled(enabled: bool) -> void:
	if enabled:
		_run.sandbox_used = true
	_sandbox.set_all(enabled)
	apply_state(enabled)
	if _menu != null:
		_menu.set_sandbox_status("All sandbox toggles ON." if enabled else "All sandbox toggles OFF.")


func on_styles_changed(first: StringName, second: StringName) -> void:
	if _forms == null:
		return
	if not _forms.arsenal.set_carried(first, second):
		return
	_run.sandbox_used = true
	_forms.cancel_held_actions()
	_forms.reset_swing_state()
	if _menu != null:
		_menu.sync_sandbox_styles(_forms.arsenal.carried)
		_menu.set_sandbox_status("Carried Styles: %s + %s." % [
			Arsenal.display_name(first),
			Arsenal.display_name(second),
		])
	_sync_hud_fn.call(0.0)


func on_action_requested(action: StringName) -> void:
	if action == ControlsMenu.SANDBOX_ACTION_RESET_RUN:
		_retry_fn.call()
		return
	if _night.outcome != NightState.OUTCOME_RUNNING:
		return
	_run.sandbox_used = true
	match action:
		ControlsMenu.SANDBOX_ACTION_WAKE_MATRON:
			if _matron == null:
				return
			if _matron.is_defeated():
				if _menu != null:
					_menu.set_sandbox_status("Matron defeated. Reset run first.")
			elif _matron.is_awake():
				if _menu != null:
					_menu.set_sandbox_status("Matron is already awake.")
			else:
				_matron.wake()
				_sync_hud_fn.call(0.0)
				if _menu != null:
					_menu.set_sandbox_status("Matron awakened.")
		ControlsMenu.SANDBOX_ACTION_FILL_REALM:
			_realm.fill()
			_sync_hud_fn.call(0.0)
			if _menu != null:
				_menu.set_sandbox_status("Realm meter filled (100%).")
		ControlsMenu.SANDBOX_ACTION_SPAWN_HUSK:
			if _spawner != null and _player != null:
				_spawner.spawn_husk_at(_spawn_point(_HUSK_DIST), true, false)
				if _menu != null:
					_menu.set_sandbox_status("Spawned awake Husk.")
		ControlsMenu.SANDBOX_ACTION_SPAWN_WAILER:
			if _spawner != null and _player != null:
				_spawner.spawn_wailer_at(_spawn_point(_WAILER_DIST), true)
				if _menu != null:
					_menu.set_sandbox_status("Spawned awake Wailer.")


func _spawn_point(dist: float) -> Vector2:
	var dir: Vector2 = _player.facing.normalized() if _player.facing.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	var right := Vector2(-dir.y, dir.x)
	var lateral: float = _LATERAL_OFFSETS[spawn_seq % _LATERAL_OFFSETS.size()]
	var radial_bump: float = float(spawn_seq / _LATERAL_OFFSETS.size()) * 1.8
	spawn_seq += 1
	var player_xz := Vector2(_player.global_position.x, _player.global_position.z)
	var limit: float = YugureField.FIELD_HALF - _SPAWN_MARGIN
	var candidate: Vector2 = player_xz + dir * (dist + radial_bump) + right * lateral
	var clamped := Vector2(clampf(candidate.x, -limit, limit), clampf(candidate.y, -limit, limit))
	if clamped.distance_to(player_xz) < _MIN_CLEARANCE:
		var flipped: Vector2 = player_xz - dir * (dist + radial_bump) + right * lateral
		clamped = Vector2(clampf(flipped.x, -limit, limit), clampf(flipped.y, -limit, limit))
	return clamped
