class_name SkyController
extends Node3D

@export var world_environment: WorldEnvironment
@export var moon_light: DirectionalLight3D

const DUSK_SKY_TOP := Color(0x7c3e52ff)
const DUSK_SKY_HORIZON := Color(0xd96b38ff)
const DUSK_GROUND := Color(0x241a24ff)
const DUSK_FOG := Color(0x8a4432ff)
const DUSK_MOON := Color(0xffb47aff)
const DUSK_AMBIENT_ENERGY: float = 0.7
const DUSK_MOON_ENERGY: float = 2.0

const NIGHT_SKY_TOP := Color(0x070b1aff)
const NIGHT_SKY_HORIZON := Color(0x131d3dff)
const NIGHT_GROUND := Color(0x0a0d16ff)
const NIGHT_FOG := Color(0x0d142bff)
const NIGHT_MOON := Color(0x95b2f0ff)
const NIGHT_AMBIENT_ENERGY: float = 0.45
const NIGHT_MOON_ENERGY: float = 1.25

const DAWN_SKY_TOP := Color(0x7898c4ff)
const DAWN_SKY_HORIZON := Color(0xf0d7a3ff)
const DAWN_GROUND := Color(0x3a342eff)
const DAWN_FOG := Color(0xc7b28aff)
const DAWN_MOON := Color(0xfff1cfff)
const DAWN_AMBIENT_ENERGY: float = 0.85
const DAWN_MOON_ENERGY: float = 2.4

const REALM_EMBER_TOP := Color(0x2b1008ff)
const REALM_EMBER_HORIZON := Color(0x9c3614ff)
const REALM_EMBER_FOG := Color(0x6e2612ff)
const REALM_EMBER_MOON := Color(0xff9c54ff)

const REALM_MOON_TOP := Color(0x050a1eff)
const REALM_MOON_HORIZON := Color(0x1f3e6eff)
const REALM_MOON_FOG := Color(0x183058ff)
const REALM_MOON_MOON := Color(0xb8dcffff)

const REALM_STORM_TOP := Color(0x0b0824ff)
const REALM_STORM_HORIZON := Color(0x3a2e78ff)
const REALM_STORM_FOG := Color(0x28205cff)
const REALM_STORM_MOON := Color(0xd2c4ffff)

const REALM_FROST_TOP := Color(0x061a28ff)
const REALM_FROST_HORIZON := Color(0x286e88ff)
const REALM_FROST_FOG := Color(0x1c5268ff)
const REALM_FROST_MOON := Color(0xbef4ffff)

const REALM_HOUSE_TOP := Color(0x15120eff)
const REALM_HOUSE_HORIZON := Color(0x4a3a28ff)
const REALM_HOUSE_FOG := Color(0x2b2418ff)
const REALM_HOUSE_MOON := Color(0xd4bd5aff)

var _realm_kind: StringName = &""
var _realm_strength: float = 0.0


func set_realm_tint(kind: StringName, strength: float) -> void:
	_realm_kind = kind
	_realm_strength = clampf(strength, 0.0, 1.0) if is_finite(strength) else 0.0


func get_realm_tint_kind() -> StringName:
	return _realm_kind if _realm_strength > 0.001 else &""


func set_night_time(t01: float) -> void:
	var t: float = clampf(t01, 0.0, 1.0) if is_finite(t01) else 0.0
	var is_first_half: bool = t < 0.5
	var alpha: float = t * 2.0 if is_first_half else (t - 0.5) * 2.0

	var sky_top: Color = DUSK_SKY_TOP.lerp(NIGHT_SKY_TOP, alpha) if is_first_half else NIGHT_SKY_TOP.lerp(DAWN_SKY_TOP, alpha)
	var sky_horizon: Color = DUSK_SKY_HORIZON.lerp(NIGHT_SKY_HORIZON, alpha) if is_first_half else NIGHT_SKY_HORIZON.lerp(DAWN_SKY_HORIZON, alpha)
	var ground: Color = DUSK_GROUND.lerp(NIGHT_GROUND, alpha) if is_first_half else NIGHT_GROUND.lerp(DAWN_GROUND, alpha)
	var fog_col: Color = DUSK_FOG.lerp(NIGHT_FOG, alpha) if is_first_half else NIGHT_FOG.lerp(DAWN_FOG, alpha)
	var moon_col: Color = DUSK_MOON.lerp(NIGHT_MOON, alpha) if is_first_half else NIGHT_MOON.lerp(DAWN_MOON, alpha)
	var amb_energy: float = lerpf(DUSK_AMBIENT_ENERGY, NIGHT_AMBIENT_ENERGY, alpha) if is_first_half else lerpf(NIGHT_AMBIENT_ENERGY, DAWN_AMBIENT_ENERGY, alpha)
	var moon_energy: float = lerpf(DUSK_MOON_ENERGY, NIGHT_MOON_ENERGY, alpha) if is_first_half else lerpf(NIGHT_MOON_ENERGY, DAWN_MOON_ENERGY, alpha)

	if _realm_strength > 0.001:
		var w: float = _realm_strength
		if _realm_kind == Arsenal.STYLE_EMBER:
			sky_top = sky_top.lerp(REALM_EMBER_TOP, w)
			sky_horizon = sky_horizon.lerp(REALM_EMBER_HORIZON, w)
			fog_col = fog_col.lerp(REALM_EMBER_FOG, w)
			moon_col = moon_col.lerp(REALM_EMBER_MOON, w)
		elif _realm_kind == Arsenal.STYLE_MOON:
			sky_top = sky_top.lerp(REALM_MOON_TOP, w)
			sky_horizon = sky_horizon.lerp(REALM_MOON_HORIZON, w)
			fog_col = fog_col.lerp(REALM_MOON_FOG, w)
			moon_col = moon_col.lerp(REALM_MOON_MOON, w)
		elif _realm_kind == Arsenal.STYLE_STORM:
			sky_top = sky_top.lerp(REALM_STORM_TOP, w)
			sky_horizon = sky_horizon.lerp(REALM_STORM_HORIZON, w)
			fog_col = fog_col.lerp(REALM_STORM_FOG, w)
			moon_col = moon_col.lerp(REALM_STORM_MOON, w)
		elif _realm_kind == Arsenal.STYLE_FROST:
			sky_top = sky_top.lerp(REALM_FROST_TOP, w)
			sky_horizon = sky_horizon.lerp(REALM_FROST_HORIZON, w)
			fog_col = fog_col.lerp(REALM_FROST_FOG, w)
			moon_col = moon_col.lerp(REALM_FROST_MOON, w)
		elif _realm_kind == &"empty_house":
			sky_top = sky_top.lerp(REALM_HOUSE_TOP, w)
			sky_horizon = sky_horizon.lerp(REALM_HOUSE_HORIZON, w)
			fog_col = fog_col.lerp(REALM_HOUSE_FOG, w)
			moon_col = moon_col.lerp(REALM_HOUSE_MOON, w)
			amb_energy = lerpf(amb_energy, 0.36, w)

	if world_environment != null and world_environment.environment != null:
		var env: Environment = world_environment.environment
		env.ambient_light_energy = amb_energy
		env.fog_light_color = fog_col
		if env.volumetric_fog_enabled:
			env.volumetric_fog_albedo = fog_col.lightened(0.28)
			env.volumetric_fog_emission = fog_col
			env.volumetric_fog_emission_energy = lerpf(0.14, 0.28, _realm_strength)
		if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
			var sky_mat: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial
			sky_mat.sky_top_color = sky_top
			sky_mat.sky_horizon_color = sky_horizon
			sky_mat.ground_bottom_color = ground
			sky_mat.ground_horizon_color = fog_col

	if moon_light != null:
		moon_light.light_color = moon_col
		moon_light.light_energy = moon_energy
		# Arc directional light across the sky from dusk horizon through midnight apex to dawn.
		var pitch_deg: float = lerpf(-22.0, -72.0, sin(t * PI))
		var yaw_deg: float = lerpf(-60.0, 60.0, t)
		moon_light.rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)
