// Moonsever: Last Light - Inverted-hull ink outline shader (Godot 4 Forward+).
// Used as next_pass on cel-shaded character and landmark meshes.
shader_type spatial;
render_mode cull_front, unshaded;

group_uniforms outline;
uniform vec4 outline_color : source_color = vec4(0.039, 0.047, 0.078, 1.0);
uniform float outline_width : hint_range(0.0, 0.08) = 0.018;

void vertex() {
	vec3 view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = max(0.5, -view_pos.z);
	float scaled = clamp(outline_width * (dist * 0.14 + 0.55), outline_width * 0.65, outline_width * 1.75);
	float n_len = length(NORMAL);
	vec3 n_dir = NORMAL / max(n_len, 0.0001);
	VERTEX += n_dir * scaled;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
