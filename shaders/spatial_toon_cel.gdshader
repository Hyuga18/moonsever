// Moonsever: Last Light - 2-band stylized anime cel shader (Godot 4 Forward+).
// Stepped diffuse terminator with night-indigo shadow tint, moonlight Fresnel rim,
// flat emissive accents, and per-instance combat hit-flash uniforms.
shader_type spatial;
render_mode specular_disabled;

group_uniforms surface;
uniform vec4 albedo_color : source_color = vec4(0.18, 0.20, 0.34, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.10, 0.13, 0.28, 1.0);
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.72;
uniform float cel_threshold : hint_range(-0.5, 0.8) = 0.08;
uniform float cel_softness : hint_range(0.005, 0.25) = 0.045;
uniform vec4 rim_color : source_color = vec4(0.68, 0.82, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.28;
uniform float rim_power : hint_range(1.0, 8.0) = 3.2;

group_uniforms emission;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 8.0) = 0.0;

group_uniforms combat_fx;
uniform vec4 flash_color : source_color = vec4(1.0, 0.88, 0.45, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform float flash_energy : hint_range(0.0, 6.0) = 1.8;

void fragment() {
	ALBEDO = mix(albedo_color.rgb, flash_color.rgb, flash_amount);
	ROUGHNESS = 0.9;
	METALLIC = 0.0;
	EMISSION = emission_color.rgb * emission_energy
		+ flash_color.rgb * (flash_amount * flash_energy);
}

void light() {
	float atten = clamp(ATTENUATION, 0.0, 1.0);
	float ndotl = dot(NORMAL, LIGHT);
	float lit_band = smoothstep(cel_threshold - cel_softness, cel_threshold + cel_softness, ndotl);
	float shadow_band = smoothstep(0.22, 0.62, atten);
	float band = lit_band * shadow_band;
	vec3 dark_col = mix(ALBEDO * 0.38, ALBEDO * shadow_tint.rgb, shadow_strength);
	vec3 shaded = mix(dark_col, ALBEDO, band);
	DIFFUSE_LIGHT += shaded * LIGHT_COLOR * (clamp(atten * 1.15, 0.0, 1.0) * 0.42);

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float rim_mask = smoothstep(-0.15, 0.35, ndotl) * shadow_band;
	DIFFUSE_LIGHT += rim_color.rgb * LIGHT_COLOR * (fresnel * rim_mask * rim_strength * atten);
}
