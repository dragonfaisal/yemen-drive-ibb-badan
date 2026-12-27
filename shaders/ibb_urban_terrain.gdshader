shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Photorealistic Ibb Urban + Jabal Ba'dan Highland Terraces PBR Shader (v6 Realism Overhaul)
// Blends real Poly Haven CC0 terraced highland soil, volcanic basalt cliffs, and natural olive-emerald Yemen monsoon slopes
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D basalt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D basalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_urban;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_urban = COLOR.r;
}

void fragment() {
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float far_t = smoothstep(55.0, 320.0, cam_dist);

	vec2 uv_near = v_world_pos.xz * 0.065;
	vec2 uv_mid = v_world_pos.xz * 0.016;
	vec2 uv_far = v_world_pos.xz * 0.0045;

	// Macro organic variation across mountains (eliminates texture tiling & flat cartoon bands!)
	float macro_n = value_noise(v_world_pos.xz * 0.0085) * 0.65 + value_noise(v_world_pos.xz * 0.024) * 0.35;

	// 1. Real Poly Haven terraced highland soil & volcanic rock
	vec3 soil_c = mix(texture(soil_albedo, uv_near).rgb, texture(soil_albedo, uv_mid).rgb, far_t * 0.68);
	vec3 basalt_c = mix(texture(basalt_albedo, uv_near).rgb, texture(basalt_albedo, uv_mid).rgb, far_t * 0.65);
	vec3 grass_c = mix(texture(grass_albedo, uv_near).rgb, texture(grass_albedo, uv_far).rgb, far_t * 0.72);

	// Authentic Yemen Ibb urban ground (warm compacted earth + limestone dust + basalt gravel)
	vec3 urban_ground = mix(soil_c * vec3(0.84, 0.79, 0.70), basalt_c * vec3(0.74, 0.70, 0.64), 0.36);

	// Authentic Jabal Ba'dan natural monsoon highland olive-emerald (NEVER neon lime!)
	vec3 olive_meadow = mix(grass_c * vec3(0.46, 0.56, 0.30), soil_c * vec3(0.54, 0.52, 0.34), clamp(macro_n * 0.55, 0.0, 0.55));
	// Altitude enrichment: higher Ba'dan terraced slopes carry lush deeper green pockets
	float alt_t = smoothstep(60.0, 420.0, v_world_pos.y);
	olive_meadow = mix(olive_meadow, grass_c * vec3(0.36, 0.49, 0.25), alt_t * 0.45);

	float up = clamp(v_world_normal.y, 0.0, 1.0);
	float cliff_mask = smoothstep(0.84, 0.56, up);

	// Authentic Yemeni stone-walled agricultural terraces (مدرجات جبل بعدان الزراعية)
	float contour_phase = v_world_pos.y * 0.52 + macro_n * 2.2;
	float terrace_step = fract(contour_phase);
	float terrace_wall = smoothstep(0.82, 0.96, terrace_step) * smoothstep(0.58, 0.85, up) * smoothstep(0.97, 0.86, up);
	float terrace_soil_band = smoothstep(0.0, 0.22, terrace_step) * smoothstep(0.55, 0.18, terrace_step) * 0.38;

	vec3 terraced_slope = mix(olive_meadow, soil_c * vec3(0.68, 0.60, 0.46), terrace_soil_band);
	vec3 mountain_col = mix(terraced_slope, basalt_c * vec3(0.56, 0.52, 0.46), clamp(max(cliff_mask, terrace_wall * 0.68), 0.0, 1.0));

	// Blend urban corridor vs surrounding terraced mountains
	float urban_t = smoothstep(0.12, 0.72, v_urban);
	vec3 base_col = mix(mountain_col, urban_ground, urban_t);
	base_col *= mix(1.0, 0.72, wetness);

	// Combined PBR normal map (soil + grass + basalt cliff relief)
	vec3 n_grass = texture(grass_normal, uv_near).rgb;
	vec3 n_soil = texture(soil_normal, uv_near).rgb;
	vec3 n_basalt = texture(basalt_normal, uv_near).rgb;
	vec3 n_slope = mix(mix(n_grass, n_soil, 0.42), n_basalt, clamp(max(cliff_mask, terrace_wall), 0.0, 1.0));

	ALBEDO = base_col;
	NORMAL_MAP = mix(n_slope, n_soil, urban_t);
	NORMAL_MAP_DEPTH = mix(0.85, 0.18, far_t);
	ROUGHNESS = clamp(mix(0.92, 0.40, wetness), 0.28, 0.96);
	METALLIC = 0.01;
}
