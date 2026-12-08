class_name RunDirector
extends RefCounted
## Run scoring and persistence for one Yugure night: seed, Embers, Blood Moon modifiers,
## end-of-run unlocks, and progress saving. main.gd owns the scene wiring around it.

var progress: ProgressStore = ProgressStore.new()
var run_seed: int = 0
var run_embers: int = 0
var blood_moon_level: int = 0
var bm_mods: Dictionary = BloodMoonRules.modifiers(0)
var sandbox_used: bool = false

var _sandbox: SandboxState
var _end_persisted: bool = false


func _init(sandbox: SandboxState, initial_seed: int) -> void:
	_sandbox = sandbox
	run_seed = initial_seed


## Starts a run's scoring state and applies Hinomori upgrades and Blood Moon modifiers to
## the (already reset) night pressure. Returns the one-shot cook meal HP bonus.
func begin(seed_value: int, pressure: NightPressure) -> float:
	run_seed = seed_value
	run_embers = 0
	_end_persisted = false
	sandbox_used = _sandbox.is_any_active()

	blood_moon_level = progress.blood_moon_selected
	bm_mods = BloodMoonRules.modifiers(blood_moon_level)
	var meal_hp_bonus: float = 0.0
	if progress.consume_cook_meal():
		meal_hp_bonus = ProgressStore.COOK_MEAL_HP_BONUS
		save_progress()

	pressure.oil_max = Tuning.LANTERN_OIL_MAX + progress.bonus_oil_max()
	pressure.oil = pressure.oil_max
	pressure.extra_oil_burn_mult = progress.oil_burn_mult() * float(bm_mods["oil_burn_mult"])
	pressure.moon_speed_mult = float(bm_mods["moon_speed_mult"])
	pressure.extra_enemy_dmg_mult = float(bm_mods["enemy_dmg_mult"])
	pressure.extra_player_dmg_mult = progress.blade_damage_mult()
	pressure.dawn_bonus_mult = progress.dawn_bonus_mult()
	return meal_hp_bonus


func next_seed() -> int:
	var next: int = int((run_seed * 1664525 + 1013904223) & 0x7fffffff)
	if next == run_seed:
		next += 1
	return next


func save_progress() -> void:
	if progress.path.is_empty():
		return
	var save_err: Error = progress.save_to_disk()
	if save_err != OK:
		push_warning("RunDirector: failed to save progress to %s (err=%d)" % [progress.path, save_err])


func award_embers(base_amount: int) -> void:
	if base_amount <= 0 or sandbox_used or _sandbox.is_any_active():
		return
	var mult: float = float(bm_mods.get("ember_mult", 1.0)) * progress.ember_gain_mult()
	var gained: int = maxi(1, int(roundf(float(base_amount) * mult)))
	run_embers += gained
	progress.add_embers(gained)


func on_enemy_killed(ember_reward: int, _is_elite: bool) -> void:
	award_embers(ember_reward)


func on_nest_cleared(ember_reward: int) -> void:
	award_embers(ember_reward)


## Persists the run result once (Matron Embers, Blood Moon unlock, save). Returns the
## end-screen Blood Moon / sandbox message, or "" when nothing to say.
func settle_end(outcome: StringName) -> String:
	if _end_persisted:
		return ""
	_end_persisted = true
	if sandbox_used or _sandbox.is_any_active():
		return "Sandbox active — Embers and Blood Moon unlocks disabled."
	var bm_msg: String = ""
	if outcome == NightState.OUTCOME_WON:
		award_embers(Tuning.EMBER_MATRON)
		var prev_max_bm: int = progress.blood_moon_max_unlocked
		progress.record_matron_clear(blood_moon_level)
		if progress.blood_moon_max_unlocked > prev_max_bm:
			bm_msg = "Unlocked %s at Hinomori Shrine!" % BloodMoonRules.level_label(progress.blood_moon_max_unlocked)
	save_progress()
	return bm_msg
