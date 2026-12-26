shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Dual-scale anti-shimmer PBR terrain shader for Ibb & Ba'dan ("اللواء الأخضر") terraced mountains
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Distance-blended dual-scale UVs eliminate pixelation/moire shimmer on distant mountains!
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float far_t = smoothstep(45.0, 260.0, cam_dist);

	vec2 uv_near = v_world_pos.xz * 0.042;
	vec2 uv_far = v_world_pos.xz * 0.0055;

	// Rich emerald Yemen highland meadow & terraced hillsides (never washed out!)
	vec3 g_near = texture(grass_albedo, uv_near).rgb;
	vec3 g_far = texture(grass_albedo, uv_far).rgb;
	vec3 g_tex = mix(g_near, g_far, far_t * 0.78);
	vec3 g_col = g_tex * vec3(0.46, 0.72, 0.36);

	vec3 r_near = texture(rock_albedo, uv_near * 0.72).rgb;
	vec3 r_far = texture(rock_albedo, uv_far * 0.80).rgb;
	vec3 r_tex = mix(r_near, r_far, far_t * 0.78);
	vec3 r_col = r_tex * vec3(0.48, 0.44, 0.39);

	// Macro organic variation across mountain ridges
	float macro_v = 0.5 + 0.5 * sin(v_world_pos.x * 0.0045 + cos(v_world_pos.z * 0.0052) * 1.8);
	vec3 lush_tint = mix(vec3(0.16, 0.34, 0.14), vec3(0.26, 0.46, 0.18), macro_v);
	vec3 meadow_col = mix(g_col, lush_tint, 0.42 + far_t * 0.25);

	// Slope-driven blending: green terraced hillsides vs exposed volcanic basalt cliffs
	float up = clamp(v_world_normal.y, 0.0, 1.0);
	float rock_mask = smoothstep(0.86, 0.62, up);

	// Authentic Yemeni agricultural stone terrace striations (المدرجات الخضراء)
	float terrace_wave = sin(v_world_pos.y * 0.62 + sin(v_world_pos.x * 0.015 + v_world_pos.z * 0.015) * 1.6);
	float terrace_wall = smoothstep(0.72, 0.94, terrace_wave) * smoothstep(0.62, 0.88, up) * smoothstep(0.97, 0.84, up);

	float final_rock = clamp(max(rock_mask, terrace_wall * 0.55), 0.0, 1.0);
	vec3 base_col = mix(meadow_col, r_col, final_rock);

	// Dampen color richness in rain
	base_col *= mix(1.0, 0.72, wetness);

	// Fade normal map strength smoothly with distance so distant peaks stay clean and crisp
	vec3 g_nor = texture(grass_normal, uv_near).rgb;
	vec3 r_nor = texture(rock_normal, uv_near * 0.72).rgb;
	float g_rgh = texture(grass_rough, uv_near).r;
	float r_rgh = texture(rock_rough, uv_near * 0.72).r;

	ALBEDO = base_col;
	NORMAL_MAP = mix(g_nor, r_nor, final_rock);
	NORMAL_MAP_DEPTH = mix(0.75, 0.15, far_t);
	ROUGHNESS = clamp(mix(g_rgh, r_rgh, final_rock) * mix(0.92, 0.44, wetness), 0.26, 0.96);
	METALLIC = 0.01;
}
