class_name BlightRules
extends RefCounted

# Blight kinds (pure constants shared by YugureLayout and BlightActor)
const KIND_WARDEN: StringName = &"hollow_warden"
const KIND_MIMIC: StringName = &"mimic"
const KIND_DROWNER: StringName = &"drowner"
const KIND_SWARMLING: StringName = &"swarmling"

# Hollow Warden FSM states
const WARDEN_IDLE: StringName = &"idle"
const WARDEN_STALK: StringName = &"stalk"
const WARDEN_WINDUP: StringName = &"windup"
const WARDEN_CHARGE: StringName = &"charge"
const WARDEN_RECOVER: StringName = &"recover"
const WARDEN_STAGGER: StringName = &"stagger"
const WARDEN_DEAD: StringName = &"dead"

# Mimic FSM states
const MIMIC_DISGUISED: StringName = &"disguised"
const MIMIC_AMBUSH: StringName = &"ambush"
const MIMIC_CHASE: StringName = &"chase"
const MIMIC_LUNGE: StringName = &"lunge"
const MIMIC_STAGGER: StringName = &"stagger"
const MIMIC_DEAD: StringName = &"dead"

# Drowner FSM states
const DROWNER_SUBMERGED: StringName = &"submerged"
const DROWNER_PULL: StringName = &"pull"
const DROWNER_STRIKE: StringName = &"strike"
const DROWNER_STAGGER: StringName = &"stagger"
const DROWNER_DEAD: StringName = &"dead"

# Swarmling FSM states
const SWARM_IDLE: StringName = &"idle"
const SWARM_RUSH: StringName = &"rush"
const SWARM_FUSE: StringName = &"fuse"
const SWARM_DEAD: StringName = &"dead"

# Masked Elite breakable power masks (MS-26)
const MASK_FLAMEBOUND: StringName = &"flamebound"
const MASK_SHADOWSTEP: StringName = &"shadowstep"
const MASK_IRONHIDE: StringName = &"ironhide"
const MASK_POWERS: Array[StringName] = [MASK_FLAMEBOUND, MASK_SHADOWSTEP, MASK_IRONHIDE]


static func warden_apply_armor(
	armor: float,
	raw_dmg: float,
	element: StringName,
	is_heavy: bool,
	is_eclipse: bool,
	is_shatter: bool,
) -> Dictionary:
	var safe_dmg: float = maxf(0.0, raw_dmg) if is_finite(raw_dmg) else 0.0
	var safe_armor: float = maxf(0.0, armor) if is_finite(armor) else 0.0
	if safe_armor <= 0.001:
		return {"armor": 0.0, "body_dmg": safe_dmg, "armor_broke": false}

	if is_shatter:
		return {"armor": 0.0, "body_dmg": safe_dmg * 1.25, "armor_broke": true}

	var crack_mult: float = 0.60
	if is_heavy or is_eclipse or element == &"storm":
		crack_mult = 1.60
	var next_armor: float = maxf(0.0, safe_armor - safe_dmg * crack_mult)
	var broke: bool = next_armor <= 0.001
	var body_mult: float = 0.70 if broke else 0.45
	return {
		"armor": 0.0 if broke else next_armor,
		"body_dmg": safe_dmg * body_mult,
		"armor_broke": broke,
	}


static func warden_can_interrupt(state: StringName, element: StringName, parried: bool) -> bool:
	if state != WARDEN_WINDUP and state != WARDEN_CHARGE:
		return false
	return parried or element == &"storm"


static func warden_next(state: StringName, ctx: Dictionary) -> StringName:
	if state == WARDEN_DEAD:
		return WARDEN_DEAD
	var hp: float = float(ctx.get("hp", 0.0))
	if not is_finite(hp) or hp <= 0.0:
		return WARDEN_DEAD
	if bool(ctx.get("staggered", false)):
		return WARDEN_STAGGER
	var dist: float = float(ctx.get("dist", INF))
	if not is_finite(dist) or dist < 0.0:
		return WARDEN_IDLE
	var awake: bool = bool(ctx.get("awake", false))
	var raw_t: float = float(ctx.get("state_t", 0.0))
	var state_t: float = maxf(0.0, raw_t) if is_finite(raw_t) else 0.0
	var charge_ready: bool = bool(ctx.get("charge_ready", false))

	match state:
		WARDEN_IDLE:
			return WARDEN_STALK if (awake or dist < Tuning.NESTS_WAKE_DIST) else WARDEN_IDLE
		WARDEN_STAGGER:
			return WARDEN_STALK
		WARDEN_STALK:
			if charge_ready and dist >= 3.0 and dist <= 12.0:
				return WARDEN_WINDUP
			return WARDEN_STALK
		WARDEN_WINDUP:
			if state_t >= Tuning.WARDEN_WINDUP:
				return WARDEN_CHARGE
			return WARDEN_WINDUP
		WARDEN_CHARGE:
			if state_t >= Tuning.WARDEN_CHARGE_TIME:
				return WARDEN_RECOVER
			return WARDEN_CHARGE
		WARDEN_RECOVER:
			if state_t >= Tuning.WARDEN_RECOVER:
				return WARDEN_STALK
			return WARDEN_RECOVER
		_:
			return WARDEN_IDLE


static func mimic_next(state: StringName, ctx: Dictionary) -> StringName:
	if state == MIMIC_DEAD:
		return MIMIC_DEAD
	var hp: float = float(ctx.get("hp", 0.0))
	if not is_finite(hp) or hp <= 0.0:
		return MIMIC_DEAD
	if bool(ctx.get("staggered", false)):
		return MIMIC_STAGGER
	var dist: float = float(ctx.get("dist", INF))
	if not is_finite(dist) or dist < 0.0:
		return MIMIC_DISGUISED
	var exposed: bool = bool(ctx.get("exposed", false))
	var raw_t: float = float(ctx.get("state_t", 0.0))
	var state_t: float = maxf(0.0, raw_t) if is_finite(raw_t) else 0.0
	var lunge_ready: bool = bool(ctx.get("lunge_ready", false))

	match state:
		MIMIC_DISGUISED:
			if exposed:
				return MIMIC_CHASE
			if dist <= Tuning.MIMIC_TRIGGER_DIST:
				return MIMIC_AMBUSH
			return MIMIC_DISGUISED
		MIMIC_AMBUSH:
			if state_t >= 0.45:
				return MIMIC_CHASE
			return MIMIC_AMBUSH
		MIMIC_STAGGER:
			return MIMIC_CHASE
		MIMIC_CHASE:
			if lunge_ready and dist <= 3.6:
				return MIMIC_LUNGE
			return MIMIC_CHASE
		MIMIC_LUNGE:
			if state_t >= 0.45:
				return MIMIC_CHASE
			return MIMIC_LUNGE
		_:
			return MIMIC_DISGUISED


static func drowner_is_countered(element: StringName, flare_hit: bool) -> bool:
	return flare_hit or element == &"frost" or element == &"stone"


static func drowner_next(state: StringName, ctx: Dictionary) -> StringName:
	if state == DROWNER_DEAD:
		return DROWNER_DEAD
	var hp: float = float(ctx.get("hp", 0.0))
	if not is_finite(hp) or hp <= 0.0:
		return DROWNER_DEAD
	if bool(ctx.get("staggered", false)):
		return DROWNER_STAGGER
	var dist: float = float(ctx.get("dist", INF))
	if not is_finite(dist) or dist < 0.0:
		return DROWNER_SUBMERGED
	var pull_ready: bool = bool(ctx.get("pull_ready", false))
	var raw_t: float = float(ctx.get("state_t", 0.0))
	var state_t: float = maxf(0.0, raw_t) if is_finite(raw_t) else 0.0

	match state:
		DROWNER_SUBMERGED:
			if dist <= 2.4:
				return DROWNER_STRIKE
			if dist <= Tuning.DROWNER_PULL_RANGE and pull_ready:
				return DROWNER_PULL
			return DROWNER_SUBMERGED
		DROWNER_PULL:
			if dist <= 2.4:
				return DROWNER_STRIKE
			if state_t >= Tuning.DROWNER_PULL_TIME or dist > Tuning.DROWNER_PULL_RANGE + 3.0:
				return DROWNER_SUBMERGED
			return DROWNER_PULL
		DROWNER_STRIKE:
			if state_t >= 0.65:
				return DROWNER_SUBMERGED
			return DROWNER_STRIKE
		DROWNER_STAGGER:
			return DROWNER_SUBMERGED
		_:
			return DROWNER_SUBMERGED


static func swarm_next(state: StringName, ctx: Dictionary) -> StringName:
	if state == SWARM_DEAD:
		return SWARM_DEAD
	var hp: float = float(ctx.get("hp", 0.0))
	if not is_finite(hp) or hp <= 0.0:
		return SWARM_DEAD
	var dist: float = float(ctx.get("dist", INF))
	if not is_finite(dist) or dist < 0.0:
		return SWARM_IDLE
	var awake: bool = bool(ctx.get("awake", false))
	var raw_t: float = float(ctx.get("state_t", 0.0))
	var state_t: float = maxf(0.0, raw_t) if is_finite(raw_t) else 0.0
	match state:
		SWARM_IDLE:
			return SWARM_RUSH if (awake or dist < Tuning.NESTS_WAKE_DIST) else SWARM_IDLE
		SWARM_RUSH:
			if dist <= 1.45:
				return SWARM_FUSE
			return SWARM_RUSH
		SWARM_FUSE:
			if state_t >= 0.35:
				return SWARM_DEAD
			return SWARM_FUSE
		_:
			return SWARM_IDLE


static func swarm_explosion_damage(dist: float, damage_mult: float = 1.0) -> float:
	if not is_finite(dist) or not is_finite(damage_mult) or dist < 0.0 or dist > Tuning.SWARM_EXPLODE_RADIUS:
		return 0.0
	var falloff: float = lerpf(1.0, 0.55, clampf(dist / maxf(0.01, Tuning.SWARM_EXPLODE_RADIUS), 0.0, 1.0))
	return Tuning.SWARM_EXPLODE_DMG * clampf(damage_mult, 0.25, 3.0) * falloff


static func roll_elite_power(seed_value: int, index: int = 0) -> StringName:
	var rng := SeededRng.new(seed_value ^ ((index + 1) * 9137) ^ 0x4E2D)
	var pick: int = clampi(int(floorf(rng.next_float() * float(MASK_POWERS.size()))), 0, MASK_POWERS.size() - 1)
	return MASK_POWERS[pick]


static func elite_power_label(power: StringName) -> String:
	match power:
		MASK_FLAMEBOUND:
			return "Flamebound"
		MASK_SHADOWSTEP:
			return "Shadowstep"
		MASK_IRONHIDE:
			return "Ironhide"
		_:
			return ""


static func mask_take_hit(
	mask_hp: float,
	raw_dmg: float,
	is_heavy: bool,
	is_resonance: bool,
	is_eclipse: bool,
) -> Dictionary:
	var safe_dmg: float = maxf(0.0, raw_dmg) if is_finite(raw_dmg) else 0.0
	var safe_mask: float = maxf(0.0, mask_hp) if is_finite(mask_hp) else 0.0
	if safe_mask <= 0.001:
		return {"mask_hp": 0.0, "broke": false, "overflow_dmg": safe_dmg}
	var mult: float = 1.35 if (is_heavy or is_resonance or is_eclipse) else 1.0
	var effective: float = safe_dmg * mult
	var next_hp: float = maxf(0.0, safe_mask - effective)
	var broke: bool = next_hp <= 0.001
	var absorbed: float = safe_mask / mult
	var excess: float = maxf(0.0, safe_dmg - absorbed)
	var overflow: float = (absorbed * 0.65 + excess) if broke else safe_dmg * 0.65
	return {
		"mask_hp": 0.0 if broke else next_hp,
		"broke": broke,
		"overflow_dmg": overflow,
	}
