class_name CombatFeel
extends RefCounted

# Pure combat feel timing/weight rules (MS-35) and out-of-combat regen (MS-36).

const SETTINGS_PATH: String = "user://settings.cfg"
const _SETTINGS_SECTION: String = "combat"
const _KEY_RESONANCE_MULT: String = "resonance_window_mult"
const _MAX_SETTINGS_BYTES: int = 4096


static func hit_weight(
	is_heavy: bool,
	is_resonance: bool,
	is_eclipse: bool,
	is_dot: bool = false,
) -> Dictionary:
	if is_dot:
		return {"hitstop": 0.0, "shake": 0.0, "knockback": 0.0}
	var hitstop: float = Tuning.HITSTOP_HEAVY if is_heavy else Tuning.HITSTOP_LIGHT
	var shake: float = Tuning.SHAKE_HEAVY if is_heavy else Tuning.SHAKE_LIGHT
	var knockback: float = Tuning.KNOCKBACK_HEAVY if is_heavy else Tuning.KNOCKBACK_LIGHT
	if is_resonance:
		hitstop = maxf(hitstop, Tuning.HITSTOP_RESONANCE)
		shake = maxf(shake, Tuning.SHAKE_RESONANCE)
		knockback = maxf(knockback, Tuning.KNOCKBACK_RESONANCE)
	if is_eclipse:
		hitstop = maxf(hitstop, Tuning.HITSTOP_ECLIPSE)
		shake = maxf(shake, Tuning.SHAKE_ECLIPSE)
		knockback = maxf(knockback, Tuning.KNOCKBACK_ECLIPSE)
	return {"hitstop": hitstop, "shake": shake, "knockback": knockback}


static func unscaled_dt(delta: float) -> float:
	if not is_finite(delta) or delta <= 0.0:
		return 0.0
	return delta / maxf(Engine.time_scale, 0.01)


static func parry_weight() -> Dictionary:
	return {"hitstop": Tuning.HITSTOP_PARRY, "shake": Tuning.SHAKE_PARRY}


static func tick_regen(
	stats: CombatStats,
	time_since_combat: float,
	boss_awake: bool,
	delta: float,
) -> void:
	if stats == null or not is_finite(delta) or delta <= 0.0:
		return
	if not is_finite(stats.hp) or stats.hp <= 0.0:
		return
	if not is_finite(time_since_combat) or time_since_combat < Tuning.REGEN_IDLE_DELAY:
		return
	if not boss_awake and is_finite(stats.max_hp) and stats.hp < stats.max_hp:
		stats.hp = minf(stats.max_hp, stats.hp + Tuning.REGEN_HP_PER_SEC * delta)
	stats.gain_spirit(Tuning.REGEN_SPIRIT_PER_SEC * delta)


static func clamp_resonance_mult(mult: float) -> float:
	if not is_finite(mult):
		return Tuning.RESONANCE_MULT_PRESETS[0]
	for preset: float in Tuning.RESONANCE_MULT_PRESETS:
		if absf(mult - preset) < 0.05:
			return preset
	return Tuning.RESONANCE_MULT_PRESETS[0]


static func next_resonance_mult(current: float) -> float:
	var snapped: float = clamp_resonance_mult(current)
	var presets: Array[float] = Tuning.RESONANCE_MULT_PRESETS
	for i: int in range(presets.size()):
		if absf(snapped - presets[i]) < 0.05:
			return presets[(i + 1) % presets.size()]
	return presets[0]


static func resonance_window_label(mult: float) -> String:
	var snapped: float = clamp_resonance_mult(mult)
	var presets: Array[float] = Tuning.RESONANCE_MULT_PRESETS
	if presets.size() >= 3 and absf(snapped - presets[2]) < 0.05:
		return "Generous (%.1fx)" % presets[2]
	if presets.size() >= 2 and absf(snapped - presets[1]) < 0.05:
		return "Wide (%.1fx)" % presets[1]
	return "Normal (%.1fx)" % presets[0]


static func load_resonance_mult(path: String = SETTINGS_PATH) -> float:
	if path.is_empty() or not FileAccess.file_exists(path):
		return Tuning.RESONANCE_MULT_PRESETS[0]
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return Tuning.RESONANCE_MULT_PRESETS[0]
	var length: int = f.get_length()
	if length <= 0 or length > _MAX_SETTINGS_BYTES:
		f.close()
		return Tuning.RESONANCE_MULT_PRESETS[0]
	var text: String = f.get_as_text()
	f.close()
	if text.begins_with("\uFEFF"):
		text = text.substr(1)
	var result: float = Tuning.RESONANCE_MULT_PRESETS[0]
	var in_section: bool = false
	for raw_line: String in text.split("\n"):
		var line: String = raw_line.strip_edges()
		if line.is_empty() or line.begins_with("#") or line.begins_with(";"):
			continue
		if line.begins_with("[") and line.ends_with("]"):
			in_section = (line == "[%s]" % _SETTINGS_SECTION)
			continue
		if not in_section:
			continue
		var eq: int = line.find("=")
		if eq <= 0:
			continue
		if line.substr(0, eq).strip_edges() != _KEY_RESONANCE_MULT:
			continue
		var val: String = line.substr(eq + 1).strip_edges()
		if val.is_valid_float():
			result = clamp_resonance_mult(val.to_float())
		else:
			result = Tuning.RESONANCE_MULT_PRESETS[0]
	return result


static func save_resonance_mult(mult: float, path: String = SETTINGS_PATH) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string("[%s]\n%s=%.1f\n" % [_SETTINGS_SECTION, _KEY_RESONANCE_MULT, clamp_resonance_mult(mult)])
	f.close()
	return OK
