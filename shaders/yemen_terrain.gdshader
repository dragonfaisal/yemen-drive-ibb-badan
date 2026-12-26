shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Poly Haven 1K PBR texture sets for Ibb ("اللواء الأخضر") terraced mountains
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_rough : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_rough : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform float uv_scale = 0.055;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = v_world_pos.xz * uv_scale;

	// Sample lush emerald Ibb meadow & volcanic basalt cliff PBR maps
	vec3 g_col = texture(grass_albedo, uv).rgb * vec3(0.76, 1.16, 0.72);
	vec3 g_nor = texture(grass_normal, uv).rgb;
	float g_rgh = texture(grass_rough, uv).r;

	vec3 r_col = texture(rock_albedo, uv * 0.75).rgb * vec3(0.78, 0.74, 0.70);
	vec3 r_nor = texture(rock_normal, uv * 0.75).rgb;
	float r_rgh = texture(rock_rough, uv * 0.75).r;

	// Slope-driven blending: green terraced hillsides vs exposed basalt cliffs
	float up = clamp(v_world_normal.y, 0.0, 1.0);
	float rock_mask = smoothstep(0.84, 0.56, up);

	// Iconic Yemeni agricultural stone terrace striations (المدرجات الخضراء) on medium hillsides
	float terrace_wave = sin(v_world_pos.y * 0.72 + sin(v_world_pos.x * 0.02 + v_world_pos.z * 0.02) * 1.4);
	float terrace_wall = smoothstep(0.68, 0.92, terrace_wave) * smoothstep(0.58, 0.88, up) * smoothstep(0.98, 0.85, up);

	// Lush altitude tint (richer emerald mid-mountains, cooler misty ridges near 2,600m+)
	float alt_t = clamp(v_world_pos.y / 650.0, 0.0, 1.0);
	vec3 ibb_green = mix(vec3(0.24, 0.46, 0.22), vec3(0.32, 0.56, 0.30), alt_t);
	vec3 meadow_col = mix(g_col, ibb_green, 0.38);

	// Combine lush meadows, terrace stone ledges, and steep basalt cliffs
	float final_rock = clamp(max(rock_mask, terrace_wall * 0.65), 0.0, 1.0);
	vec3 base_col = mix(meadow_col, r_col, final_rock);

	// Subtle dark soil & rain dampening
	base_col *= mix(1.0, 0.74, wetness);

	ALBEDO = base_col;
	NORMAL_MAP = mix(g_nor, r_nor, final_rock);
	NORMAL_MAP_DEPTH = 0.85;
	ROUGHNESS = clamp(mix(g_rgh, r_rgh, final_rock) * mix(0.95, 0.42, wetness), 0.18, 0.96);
	METALLIC = 0.02;
}
