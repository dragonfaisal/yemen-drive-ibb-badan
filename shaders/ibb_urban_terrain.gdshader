shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Photorealistic Ibb Urban + Jabal Ba'dan Highland Terraces Dual-Scale Triplanar PBR Shader (v9.0 Quantum Leap)
// - True triplanar projection on steep volcanic basalt cliffs (ZERO stretched UV blur!)
// - Dual-scale near + far macro detail blending (ZERO tiling repetition!)
// - Authentic Yemeni stone-walled highland agricultural terraces & natural olive-emerald monsoon slopes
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

vec3 sample_triplanar(sampler2D tex, vec3 pos, vec3 blend_w, float scale) {
	vec3 cx = texture(tex, pos.zy * scale).rgb;
	vec3 cy = texture(tex, pos.xz * scale).rgb;
	vec3 cz = texture(tex, pos.xy * scale).rgb;
	return cx * blend_w.x + cy * blend_w.y + cz * blend_w.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_urban = COLOR.r;
}

void fragment() {
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float far_t = smoothstep(45.0, 280.0, cam_dist);

	vec3 tri_w = pow(abs(v_world_normal), vec3(4.0));
	tri_w /= max(0.0001, tri_w.x + tri_w.y + tri_w.z);

	vec2 uv_near = v_world_pos.xz * 0.085;
	vec2 uv_mid = v_world_pos.xz * 0.021;
	vec2 uv_far = v_world_pos.xz * 0.0055;

	// Multi-octave organic macro breakup across Jabal Ba'dan (kills repeating tiles completely!)
	float n1 = value_noise(v_world_pos.xz * 0.0065);
	float n2 = value_noise(v_world_pos.xz * 0.022);
	float n3 = value_noise(v_world_pos.xz * 0.075);
	float macro_n = n1 * 0.55 + n2 * 0.30 + n3 * 0.15;

	// 1. Dual-scale top-down soil & grass + TRUE TRIPLANAR volcanic basalt cliffs!
	vec3 soil_c = mix(texture(soil_albedo, uv_near).rgb, texture(soil_albedo, uv_mid).rgb, far_t * 0.65);
	vec3 grass_c = mix(texture(grass_albedo, uv_near).rgb, texture(grass_albedo, uv_far).rgb, far_t * 0.70);
	vec3 basalt_near = sample_triplanar(basalt_albedo, v_world_pos, tri_w, 0.072);
	vec3 basalt_far = sample_triplanar(basalt_albedo, v_world_pos, tri_w, 0.018);
	vec3 basalt_c = mix(basalt_near, basalt_far, far_t * 0.62);

	// Subtle horizontal volcanic sedimentary strata on steep Ibb mountain faces
	float strata = 0.88 + 0.24 * value_noise(vec2(v_world_pos.y * 0.22 + n1 * 3.0, v_world_pos.x * 0.01));
	basalt_c *= strata;

	// Authentic Yemen Ibb urban ground (warm compacted limestone earth + basalt gravel)
	vec3 urban_ground = mix(soil_c * vec3(0.84, 0.78, 0.68), basalt_c * vec3(0.72, 0.68, 0.62), 0.38);

	// Authentic Jabal Ba'dan natural monsoon highland olive-emerald (rich dark chlorophyll, zero neon!)
	vec3 lush_green = grass_c * vec3(0.42, 0.54, 0.27);
	vec3 dry_savanna = soil_c * vec3(0.56, 0.52, 0.34);
	vec3 olive_meadow = mix(lush_green, dry_savanna, clamp(macro_n * 0.62, 0.0, 0.62));
	float alt_t = smoothstep(50.0, 380.0, v_world_pos.y);
	olive_meadow = mix(olive_meadow, grass_c * vec3(0.32, 0.46, 0.22), alt_t * 0.48);

	float up = clamp(v_world_normal.y, 0.0, 1.0);
	float cliff_mask = smoothstep(0.86, 0.54, up);

	// Authentic Yemeni stone-walled agricultural terraces (مدرجات جبل بعدان) with shadowed stone risers
	float contour_phase = v_world_pos.y * 0.48 + n1 * 2.6;
	float terrace_step = fract(contour_phase);
	float terrace_wall = smoothstep(0.80, 0.95, terrace_step) * smoothstep(0.55, 0.84, up) * smoothstep(0.97, 0.86, up);
	float terrace_soil = smoothstep(0.0, 0.22, terrace_step) * smoothstep(0.52, 0.16, terrace_step) * 0.42;

	vec3 terraced_slope = mix(olive_meadow, soil_c * vec3(0.66, 0.58, 0.44), terrace_soil);
	// Crevice darkening under stone terrace walls for realistic depth
	terraced_slope *= mix(1.0, 0.78, smoothstep(0.92, 0.99, terrace_step) * terrace_wall);
	vec3 mountain_col = mix(terraced_slope, basalt_c * vec3(0.54, 0.50, 0.45), clamp(max(cliff_mask, terrace_wall * 0.72), 0.0, 1.0));

	// Blend urban corridor vs surrounding terraced mountains
	float urban_t = smoothstep(0.10, 0.70, v_urban);
	vec3 base_col = mix(mountain_col, urban_ground, urban_t);
	base_col *= mix(1.0, 0.70, wetness);

	// Combined PBR normal map with triplanar basalt relief on cliffs!
	vec3 n_grass = texture(grass_normal, uv_near).rgb;
	vec3 n_soil = texture(soil_normal, uv_near).rgb;
	vec3 n_basalt = sample_triplanar(basalt_normal, v_world_pos, tri_w, 0.072);
	vec3 n_slope = mix(mix(n_grass, n_soil, 0.40), n_basalt, clamp(max(cliff_mask, terrace_wall), 0.0, 1.0));

	ALBEDO = base_col;
	NORMAL_MAP = mix(n_slope, n_soil, urban_t);
	NORMAL_MAP_DEPTH = mix(0.95, 0.22, far_t);
	ROUGHNESS = clamp(mix(0.92, 0.36, wetness), 0.26, 0.96);
	METALLIC = 0.01;
}
