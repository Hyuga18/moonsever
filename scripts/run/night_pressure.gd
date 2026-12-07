class_name NightPressure
extends RefCounted

const OIL_STEADY: StringName = &"steady"
const OIL_LOW: StringName = &"low"
const OIL_EMPTY: StringName = &"empty"

const BLESSING_KINDLED_EDGE: StringName = &"kindled_edge"
const BLESSING_SPIRIT_WELL: StringName = &"spirit_well"
const BLESSING_LANTERN_RESERVE: StringName = &"lantern_reserve"
const BLESSING_SWIFT_STEP: StringName = &"swift_step"
const BLESSING_MOONWARD: StringName = &"moonward"

const BLESSING_CATALOG: Array[Dictionary] = [
	{
		"id": BLESSING_KINDLED_EDGE,
		"title": "Kindled Edge",
		"summary": "+15% Tsukikage and Form damage for this night.",
	},
	{
		"id": BLESSING_SPIRIT_WELL,
		"title": "Spirit Well",
		"summary": "+25 max Spirit and +30% Spirit gained per hit.",
	},
	{
		"id": BLESSING_LANTERN_RESERVE,
		"title": "Lantern Reserve",
		"summary": "+25 max HP (heals +25) and 30% slower lantern oil burn.",
	},
	{
		"id": BLESSING_SWIFT_STEP,
		"title": "Swift Step",
		"summary": "20% shorter Form 2 and Form 3 cooldowns.",
	},
	{
		"id": BLESSING_MOONWARD,
		"title": "Moonward",
		"summary": "+25% Realm meter charge from attacks and parries.",
	},
]

const _STAGE_NAMES: Array[String] = ["Dusk", "Rising Red", "Crimson Tide", "Blight Peak"]
const _STAGE_DMG_MULTS: Array[float] = [1.0, 1.12, 1.25, 1.40]
const _STAGE_SPEED_MULTS: Array[float] = [1.0, 1.06, 1.12, 1.18]

var oil: float = Tuning.LANTERN_OIL_MAX
var oil_max: float = Tuning.LANTERN_OIL_MAX
var shrines_kindled: int = 0
var applied_blessings: Array[StringName] = []
var extra_oil_burn_mult: float = 1.0
var moon_speed_mult: float = 1.0
var extra_enemy_dmg_mult: float = 1.0
var extra_player_dmg_mult: float = 1.0
var dawn_bonus_mult: float = 1.0


func reset() -> void:
	oil_max = Tuning.LANTERN_OIL_MAX
	oil = oil_max
	shrines_kindled = 0
	applied_blessings.clear()
	extra_oil_burn_mult = 1.0
	moon_speed_mult = 1.0
	extra_enemy_dmg_mult = 1.0
	extra_player_dmg_mult = 1.0
	dawn_bonus_mult = 1.0


func tick_oil(dt: float, clock_frozen: bool, in_safe_shrine: bool, infinite_flare: bool) -> void:
	if clock_frozen or in_safe_shrine or infinite_flare or not is_finite(dt) or dt <= 0.0:
		return
	var drain: float = Tuning.LANTERN_OIL_BURN_PER_SEC * blessing_oil_burn_mult() * extra_oil_burn_mult * dt
	oil = maxf(0.0, oil - drain)


func spend_flare_oil(infinite_flare: bool) -> void:
	if infinite_flare:
		return
	oil = maxf(0.0, oil - Tuning.LANTERN_OIL_FLARE_COST)


func refill_oil(amount: float) -> void:
	if not is_finite(amount) or amount <= 0.0:
		return
	oil = minf(oil_max, oil + amount)


func oil_ratio() -> float:
	if oil_max <= 0.0 or not is_finite(oil):
		return 0.0
	return clampf(oil / oil_max, 0.0, 1.0)


func oil_state() -> StringName:
	# Uses absolute <= 25.0 low threshold even when Herbalist upgrades raise oil_max
	# so a +45 shrine refill always lifts Tōya cleanly out of OIL_LOW.
	if not is_finite(oil) or oil <= 0.001:
		return OIL_EMPTY
	if oil <= Tuning.LANTERN_OIL_LOW_THRESHOLD:
		return OIL_LOW
	return OIL_STEADY


func oil_enemy_damage_mult() -> float:
	match oil_state():
		OIL_EMPTY:
			return 1.35
		OIL_LOW:
			return 1.15
		_:
			return 1.0


func oil_enemy_speed_mult() -> float:
	match oil_state():
		OIL_EMPTY:
			return 1.15
		OIL_LOW:
			return 1.05
		_:
			return 1.0


func oil_radius_mult() -> float:
	match oil_state():
		OIL_EMPTY:
			return 0.55
		OIL_LOW:
			return 0.80
		_:
			return 1.0


func effective_moon_t(night_t01: float) -> float:
	if not is_finite(night_t01):
		return 0.0
	var clamped_t: float = clampf(night_t01, 0.0, 1.0)
	var slow_factor: float = maxf(0.45, 1.0 - float(maxi(0, shrines_kindled)) * Tuning.SHRINE_MOON_SLOW_PER_SHRINE)
	var m_spd: float = clampf(moon_speed_mult, 0.5, 2.0) if is_finite(moon_speed_mult) else 1.0
	return clampf(clamped_t * slow_factor * m_spd, 0.0, 1.0)


func blight_stage(night_t01: float) -> int:
	var eff: float = effective_moon_t(night_t01)
	if eff >= 0.80:
		return 3
	if eff >= 0.55:
		return 2
	if eff >= 0.25:
		return 1
	return 0


func blight_stage_name(night_t01: float) -> String:
	return _STAGE_NAMES[blight_stage(night_t01)]


func blight_enemy_damage_mult(night_t01: float) -> float:
	return _STAGE_DMG_MULTS[blight_stage(night_t01)]


func blight_enemy_speed_mult(night_t01: float) -> float:
	return _STAGE_SPEED_MULTS[blight_stage(night_t01)]


func total_enemy_damage_mult(night_t01: float) -> float:
	var bm: float = clampf(extra_enemy_dmg_mult, 0.5, 2.5) if is_finite(extra_enemy_dmg_mult) else 1.0
	return minf(2.25, blight_enemy_damage_mult(night_t01) * oil_enemy_damage_mult() * bm)


func total_enemy_speed_mult(night_t01: float) -> float:
	return minf(1.35, blight_enemy_speed_mult(night_t01) * oil_enemy_speed_mult())


func is_last_light(night_t01: float) -> bool:
	if not is_finite(night_t01):
		return false
	return clampf(night_t01, 0.0, 1.0) >= Tuning.DAWN_LAST_LIGHT_T01


func dawn_damage_mult(night_t01: float) -> float:
	if not is_finite(night_t01):
		return 1.0
	var ramp: float = clampf(night_t01 / maxf(0.01, Tuning.DAWN_LAST_LIGHT_T01), 0.0, 1.0)
	var bonus: float = clampf(dawn_bonus_mult, 1.0, 1.5) if is_finite(dawn_bonus_mult) else 1.0
	return lerpf(1.0, Tuning.DAWN_MAX_DMG_MULT * bonus, ramp)


func apply_blessing(blessing_id: StringName) -> bool:
	for entry: Dictionary in BLESSING_CATALOG:
		if (entry["id"] as StringName) == blessing_id:
			applied_blessings.append(blessing_id)
			return true
	return false


func count_blessing(blessing_id: StringName) -> int:
	var n: int = 0
	for b: StringName in applied_blessings:
		if b == blessing_id:
			n += 1
	return n


func blessing_damage_mult() -> float:
	return 1.0 + 0.15 * float(count_blessing(BLESSING_KINDLED_EDGE))


func blessing_spirit_gain_mult() -> float:
	return 1.0 + 0.30 * float(count_blessing(BLESSING_SPIRIT_WELL))


func blessing_cooldown_mult() -> float:
	return maxf(0.45, pow(0.80, float(count_blessing(BLESSING_SWIFT_STEP))))


func blessing_realm_gain_mult() -> float:
	return 1.0 + 0.25 * float(count_blessing(BLESSING_MOONWARD))


func blessing_oil_burn_mult() -> float:
	return maxf(0.35, pow(0.70, float(count_blessing(BLESSING_LANTERN_RESERVE))))


func total_player_damage_mult(night_t01: float) -> float:
	var extra: float = clampf(extra_player_dmg_mult, 0.5, 3.0) if is_finite(extra_player_dmg_mult) else 1.0
	return dawn_damage_mult(night_t01) * blessing_damage_mult() * extra


static func roll_shrine_choices(seed_value: int, shrine_index: int) -> Array[Dictionary]:
	var rng := SeededRng.new(seed_value ^ ((shrine_index + 1) * 48271) ^ 0x51A7)
	var indices: Array[int] = []
	for i: int in range(BLESSING_CATALOG.size()):
		indices.append(i)
	for i: int in range(indices.size() - 1, 0, -1):
		var j: int = clampi(int(floorf(rng.next_float() * float(i + 1))), 0, i)
		var tmp: int = indices[i]
		indices[i] = indices[j]
		indices[j] = tmp
	var out: Array[Dictionary] = []
	var pick_n: int = mini(3, indices.size())
	for k: int in range(pick_n):
		out.append(BLESSING_CATALOG[indices[k]].duplicate())
	return out
