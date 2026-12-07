class_name Tuning
extends RefCounted

# Physics collision layers (bitmasks)
const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_ENEMY: int = 4
const LAYER_PROJECTILE: int = 8

# Player
const PLAYER_HP: float = 100.0
const PLAYER_WALK: float = 6.0
const PLAYER_JUMP_VEL: float = 7.0
const PLAYER_GRAVITY: float = 24.0
const PLAYER_DODGE_TIME: float = 0.35
const PLAYER_DODGE_IFRAMES: float = 0.25
const PLAYER_DODGE_DIST: float = 5.0
const PLAYER_PERFECT_DODGE_WINDOW: float = 0.15
const PLAYER_SLOWMO_SCALE: float = 0.5
const PLAYER_SLOWMO_TIME: float = 1.0

# Spirit & Resonance
const SPIRIT_MAX: float = 100.0
const SPIRIT_START: float = 50.0
const SPIRIT_PER_HIT: float = 4.0
const SPIRIT_RESONANCE_REFUND: float = 10.0
const RESONANCE_WINDOW_START: float = 0.7
const RESONANCE_WINDOW_LEN: float = 0.12
const RESONANCE_MULT: float = 2.0

# Ember Style
const EMBER_F1_DMG: float = 10.0
const EMBER_F1_SWING: float = 0.35
const EMBER_F1_RANGE: float = 2.5
const EMBER_F1_ARC_DEG: float = 100.0
const EMBER_F1_HITS: int = 3
const EMBER_F1_MARK_TIME: float = 4.0

const EMBER_F2_MIN_CHARGE: float = 0.3
const EMBER_F2_MAX_CHARGE: float = 1.2
const EMBER_F2_DMG_MIN: float = 25.0
const EMBER_F2_DMG_MAX: float = 50.0
const EMBER_F2_SPEED: float = 20.0
const EMBER_F2_RADIUS: float = 3.0
const EMBER_F2_COST: float = 20.0
const EMBER_F2_CD: float = 2.0

const EMBER_F3_DIST: float = 8.0
const EMBER_F3_TIME: float = 0.25
const EMBER_F3_TRAIL_TIME: float = 3.0
const EMBER_F3_TRAIL_DPS: float = 5.0
const EMBER_F3_COST: float = 15.0
const EMBER_F3_CD: float = 1.5

# Moonlight Style
const MOON_F1_DMG: float = 9.0
const MOON_F1_SWING: float = 0.3
const MOON_F1_RANGE: float = 2.5
const MOON_F1_ARC_DEG: float = 90.0
const MOON_F1_HITS: int = 2
const MOON_F1_WAVE_LEN: float = 12.0
const MOON_F1_WAVE_DMG: float = 8.0

const MOON_GUARD_PARRY_WINDOW: float = 0.2
const MOON_GUARD_REFLECT_MULT: float = 1.5
const MOON_GUARD_STAGGER_TIME: float = 1.0
const MOON_GUARD_BLOCK_REDUCE: float = 0.5
const MOON_GUARD_BLOCK_COST: float = 5.0

const MOON_F3_DIST: float = 6.0
const MOON_F3_COST: float = 15.0
const MOON_F3_CD: float = 1.5

# Reactions & Switching
const ECLIPSE_MULT: float = 2.0
const SWITCH_CD: float = 0.2
const SOFT_TARGET_ARC_DEG: float = 120.0

# Lantern
const LANTERN_RADIUS: float = 8.0
const LANTERN_IN_LIGHT_MULT: float = 1.25
const LANTERN_FLARE_RADIUS: float = 6.0
const LANTERN_FLARE_PUSH: float = 8.0
const LANTERN_BLIND_TIME: float = 2.0
const LANTERN_FLARE_CHARGES: int = 3

# Enemies
const HUSK_HP: float = 40.0
const HUSK_SPEED: float = 3.0
const HUSK_GRAB_RANGE: float = 1.5
const HUSK_GRAB_TIME: float = 1.5
const HUSK_GRAB_DMG: float = 15.0

const WAILER_HP: float = 30.0
const WAILER_KEEP_MIN: float = 10.0
const WAILER_KEEP_MAX: float = 14.0
const WAILER_CAST_TIME: float = 1.2
const WAILER_SHOT_DMG: float = 10.0
const WAILER_SHOT_SPEED: float = 12.0
const WAILER_CD: float = 3.0

# Hundred-Mask Matron
const MATRON_MASKS: int = 6
const MATRON_MASK_HP: float = 40.0
const MATRON_MASK_ARC_RADIUS: float = 2.7
const MATRON_MAX_AOE_MASKS: int = 2
const MATRON_OPEN_AT: int = 4
const MATRON_HEARTH_HP: float = 300.0
const MATRON_LANTERNS: int = 3
const MATRON_LANTERN_DPS: float = 10.0
const MATRON_SWIPE_DMG: float = 20.0
const MATRON_CRY_SHOTS: int = 5
const MATRON_PULL_TIME: float = 2.0
const MATRON_SUMMON_HUSKS: int = 3
const MATRON_SUMMON_CD: float = 15.0

# World & Night
const NESTS_MIN: int = 4
const NESTS_MAX: int = 6
const NESTS_HUSKS: int = 4
const NESTS_WAILERS: int = 2
const NESTS_WAKE_DIST: float = 25.0
const WATER_SPEED_SCALE: float = 0.75
const NIGHT_LENGTH: float = 600.0
const NIGHT_BOSS_WAKE_AT: float = 420.0

# Out-of-combat regen (MS-36)
const REGEN_IDLE_DELAY: float = 4.0
const REGEN_HP_PER_SEC: float = 4.0
const REGEN_SPIRIT_PER_SEC: float = 8.0

# Combat feel & attack tokens (MS-35)
const HITSTOP_LIGHT: float = 0.04
const HITSTOP_HEAVY: float = 0.06
const HITSTOP_RESONANCE: float = 0.07
const HITSTOP_ECLIPSE: float = 0.08
const HITSTOP_PARRY: float = 0.075

const SHAKE_LIGHT: float = 0.06
const SHAKE_HEAVY: float = 0.14
const SHAKE_RESONANCE: float = 0.18
const SHAKE_ECLIPSE: float = 0.24
const SHAKE_PARRY: float = 0.16
const SHAKE_MAX: float = 0.35
const SHAKE_DECAY: float = 14.0

const KNOCKBACK_LIGHT: float = 3.2
const KNOCKBACK_RESONANCE: float = 5.5
const KNOCKBACK_HEAVY: float = 6.2
const KNOCKBACK_ECLIPSE: float = 7.5

const HUSK_MAX_ATTACK_TOKENS: int = 2
const HUSK_TOKEN_MAX_DIST: float = 12.0
const HUSK_CIRCLE_MIN: float = 2.9
const HUSK_CIRCLE_MAX: float = 4.2
const HUSK_CIRCLE_SPEED_SCALE: float = 0.72

const RESONANCE_MULT_PRESETS: Array[float] = [1.0, 1.6, 2.2]

# Realms & Realm Clash (MS-20)
const REALM_METER_MAX: float = 100.0
const REALM_GAIN_HIT: float = 6.0
const REALM_GAIN_SPECIAL: float = 12.0
const REALM_DURATION: float = 8.0
const REALM_RADIUS: float = 16.0
const REALM_EMBER_DPS: float = 14.0
const REALM_EMBER_TICK: float = 0.5
const REALM_MOON_SLOW_SCALE: float = 0.35

const CLASH_PROMPT_TIME: float = 1.8
const CLASH_BAR_TIME: float = 1.5
const CLASH_SWEET_MIN: float = 0.38
const CLASH_SWEET_MAX: float = 0.62
const CLASH_CURSOR_SPEED: float = 1.55
const CLASH_WIN_STUN: float = 4.0
const CLASH_WIN_DMG_MULT: float = 1.25

# Matron Phase 3: Empty House (MS-21)
const MATRON_EMPTY_HOUSE_HP: float = 200.0
const MATRON_DOOR_LUNGE_DMG: float = 18.0
const MATRON_DOOR_LUNGE_COUNT: int = 3
const MATRON_COPY_DMG: float = 20.0

# Run pressure: Dead Shrines, Lantern Oil, Blight Moon & Dawn Power (MS-23)
const SHRINES_MIN: int = 2
const SHRINES_MAX: int = 3
const SHRINE_SAFE_RADIUS: float = 10.0
const SHRINE_KINDLE_HEAL: float = 35.0
const SHRINE_SAFE_HEAL_PER_SEC: float = 10.0
const SHRINE_OIL_REFILL: float = 45.0
const SHRINE_MOON_SLOW_PER_SHRINE: float = 0.18

const LANTERN_OIL_MAX: float = 100.0
const LANTERN_OIL_BURN_PER_SEC: float = 0.16
const LANTERN_OIL_FLARE_COST: float = 12.0
const LANTERN_OIL_LOW_THRESHOLD: float = 25.0

const DAWN_LAST_LIGHT_T01: float = 0.70
const DAWN_MAX_DMG_MULT: float = 1.35
const LAST_LIGHT_SPIRIT_DISCOUNT: float = 0.80
const LAST_LIGHT_ARC_MULT: float = 1.20
const LAST_LIGHT_EMBER_F2_BONUS_R: float = 0.8

# World Interaction & Map Discovery (MS-24)
const INTERACT_RADIUS: float = 4.0
const DISCOVERY_RADIUS: float = 44.0

# Remaining Blights (MS-25)
const WARDEN_HP: float = 110.0
const WARDEN_ARMOR: float = 60.0
const WARDEN_SPEED: float = 2.6
const WARDEN_CHARGE_SPEED: float = 10.5
const WARDEN_CHARGE_DMG: float = 24.0
const WARDEN_WINDUP: float = 0.85
const WARDEN_CHARGE_TIME: float = 0.65
const WARDEN_RECOVER: float = 0.90
const WARDEN_CHARGE_CD: float = 3.6

const MIMIC_HP: float = 70.0
const MIMIC_SPEED: float = 4.6
const MIMIC_AMBUSH_DMG: float = 22.0
const MIMIC_LUNGE_DMG: float = 14.0
const MIMIC_TRIGGER_DIST: float = 3.2

const DROWNER_HP: float = 65.0
const DROWNER_SPEED: float = 3.2
const DROWNER_PULL_RANGE: float = 13.0
const DROWNER_PULL_SPEED: float = 4.5
const DROWNER_PULL_TIME: float = 1.4
const DROWNER_PULL_CD: float = 3.4
const DROWNER_STRIKE_DMG: float = 16.0

const SWARM_HP: float = 16.0
const SWARM_SPEED: float = 5.4
const SWARM_EXPLODE_RADIUS: float = 2.6
const SWARM_EXPLODE_DMG: float = 12.0
const SWARM_PACK_SIZE: int = 4

# Masked Elites (MS-26)
const ELITE_MASK_HP: float = 65.0
const ELITE_HP_MULT: float = 1.45
const ELITE_FLAME_RADIUS: float = 3.2
const ELITE_FLAME_DMG: float = 12.0
const ELITE_FLAME_CD: float = 2.8
const ELITE_SHADOWSTEP_CD: float = 4.5
const ELITE_IRONHIDE_MULT: float = 0.65

# Embers Economy & Hinomori Hub (MS-26 / MS-27)
const EMBER_HUSK: int = 4
const EMBER_WAILER: int = 5
const EMBER_WARDEN: int = 10
const EMBER_MIMIC: int = 10
const EMBER_DROWNER: int = 8
const EMBER_SWARM: int = 2
const EMBER_ELITE: int = 25
const EMBER_NEST_CLEAR: int = 20
const EMBER_SHRINE: int = 15
const EMBER_MATRON: int = 100

# Storm + Frost Styles, reactions & environment (MS-28 Batch A)
const STORM_F1_DMG: float = 12.0
const STORM_F1_SWING: float = 0.45
const STORM_F1_RANGE: float = 10.0
const STORM_F2_DIST: float = 6.0
const STORM_F2_TIME: float = 2.5
const STORM_F2_PULL_RADIUS: float = 5.0
const STORM_F2_DPS: float = 6.0
const STORM_F2_PULL_SPEED: float = 5.5
const STORM_F2_COST: float = 25.0
const STORM_F2_CD: float = 6.0
const STORM_F3_DIST: float = 7.0
const STORM_F3_TIME: float = 0.22
const STORM_F3_DMG: float = 10.0
const STORM_F3_WIDTH: float = 1.4
const STORM_F3_COST: float = 15.0
const STORM_F3_CD: float = 1.5
const STORM_CHARGE_TIME: float = 4.0

const FROST_F1_DMG: float = 8.0
const FROST_F1_SWING: float = 0.32
const FROST_F1_RANGE: float = 2.5
const FROST_F1_ARC_DEG: float = 100.0
const FROST_F1_HITS: int = 3
const FROST_F2_WALL_WIDTH: float = 6.0
const FROST_F2_WALL_HEIGHT: float = 2.5
const FROST_F2_WALL_DEPTH: float = 0.8
const FROST_F2_WALL_DIST: float = 3.0
const FROST_F2_WALL_TIME: float = 6.0
const FROST_F2_DMG: float = 15.0
const FROST_F2_COST: float = 25.0
const FROST_F2_CD: float = 8.0
const FROST_F3_DIST: float = 9.0
const FROST_F3_TIME: float = 0.35
const FROST_F3_TRAIL_TIME: float = 3.0
const FROST_F3_TRAIL_DMG: float = 2.0
const FROST_F3_COST: float = 15.0
const FROST_F3_CD: float = 1.5
const FROST_CHILL_TIME: float = 4.0
const FROST_CHILL_SCALE: float = 0.7
const FROST_FREEZE_STACKS: int = 3
const FROST_FREEZE_TIME: float = 1.5
const FROST_FREEZE_TIME_ELITE: float = 0.75
const FROST_REFREEZE_IMMUNE: float = 3.0

const STEAM_BURST_DMG: float = 30.0
const STEAM_BURST_RADIUS: float = 3.5
const STEAM_BURST_BLIND: float = 1.5
const STEAM_BURST_PUSH: float = 4.0
const PLASMA_CHAIN_COUNT: int = 3
const PLASMA_CHAIN_RADIUS: float = 6.0
const PLASMA_CHAIN_MULT: float = 0.5
const PLASMA_CHAIN_MIN_DMG: float = 8.0
const SHATTER_MULT: float = 3.0

const REALM_STORM_TICK: float = 1.0
const REALM_STORM_DMG: float = 14.0
const REALM_STORM_CHAIN: int = 1
const REALM_STORM_CHAIN_RADIUS: float = 8.0
const REALM_FROST_TICK: float = 0.67
const REALM_FROST_DMG: float = 2.0

const GRASS_CELL: float = 2.0
const GRASS_BURN_TIME: float = 4.0
const GRASS_SPREAD_TICK: float = 0.5
const GRASS_MAX_BURNING: int = 64
const GRASS_MAX_SPREAD_HOPS: int = 5
const GRASS_FIRE_DPS: float = 6.0
const ICE_PATCH_RADIUS: float = 3.0
const ICE_PATCH_TIME: float = 10.0
const ICE_MAX_PATCHES: int = 24
const ICE_DROWNER_DMG: float = 4.0
const SHOCK_RADIUS: float = 5.0
const SHOCK_TIME: float = 3.0
const SHOCK_DPS: float = 8.0
const SHOCK_MAX_ZONES: int = 8
const ENV_TICK: float = 0.5
