shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Photorealistic Ibb Urban + Satellite-Verified Farmland + Jabal Ba'dan Triplanar PBR Shader (v10.0 Real Pipeline)
// - COLOR.r = urban built-up ground; COLOR.g = REAL Esri satellite-verified green agricultural fields (مزارع إب الخضراء)
// - True triplanar projection on steep volcanic basalt cliffs (ZERO stretched UV blur!)
// - Dual-scale near + far macro detail blending (ZERO tiling repetition!)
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
varying float v_sat_green;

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
	v_sat_green = COLOR.g;
}

void fragment() {
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float far_t = smoothstep(45.0, 280.0, cam_dist);

	vec3 tri_w = pow(abs(v_world_normal), vec3(4.0));
	tri_w /= max(0.0001, tri_w.x + tri_w.y + tri_w.z);

	vec2 uv_near = v_world_pos.xz * 0.085;
	vec2 uv_mid = v_world_pos.xz * 0.021;
	vec2 uv_far = v_world_pos.xz * 0.0055;

	float n1 = value_noise(v_world_pos.xz * 0.0065);
	float n2 = value_noise(v_world_pos.xz * 0.022);
	float n3 = value_noise(v_world_pos.xz * 0.075);
	float macro_n = n1 * 0.55 + n2 * 0.30 + n3 * 0.15;

	vec3 soil_c = mix(texture(soil_albedo, uv_near).rgb, texture(soil_albedo, uv_mid).rgb, far_t * 0.65);
	vec3 grass_c = mix(texture(grass_albedo, uv_near).rgb, texture(grass_albedo, uv_far).rgb, far_t * 0.70);
	vec3 basalt_near = sample_triplanar(basalt_albedo, v_world_pos, tri_w, 0.072);
	vec3 basalt_far = sample_triplanar(basalt_albedo, v_world_pos, tri_w, 0.018);
	vec3 basalt_c = mix(basalt_near, basalt_far, far_t * 0.62);

	float strata = 0.88 + 0.24 * value_noise(vec2(v_world_pos.y * 0.22 + n1 * 3.0, v_world_pos.x * 0.01));
	basalt_c *= strata;

	// Warm compacted limestone earth + basalt gravel in real urban/dirt areas
	vec3 urban_ground = mix(soil_c * vec3(0.82, 0.76, 0.66), basalt_c * vec3(0.70, 0.66, 0.60), 0.36);

	// REAL Esri Satellite-verified lush Ibb irrigated agricultural fields (مزارع إب الخضراء)
	float field_rows = 0.88 + 0.18 * sin(v_world_pos.x * 0.55 + v_world_pos.z * 0.32 + n2 * 4.0);
	float plot_var = value_noise(floor(v_world_pos.xz * 0.022));
	vec3 farm_green = mix(grass_c * vec3(0.32, 0.50, 0.20), grass_c * vec3(0.42, 0.56, 0.26), plot_var) * field_rows;

	// Highland Jabal Ba'dan natural monsoon olive-emerald slopes + stone agricultural terraces
	vec3 olive_meadow = mix(grass_c * vec3(0.40, 0.52, 0.26), soil_c * vec3(0.54, 0.50, 0.33), clamp(macro_n * 0.58, 0.0, 0.58));
	float alt_t = smoothstep(50.0, 380.0, v_world_pos.y);
	olive_meadow = mix(olive_meadow, grass_c * vec3(0.30, 0.45, 0.21), alt_t * 0.48);

	float up = clamp(v_world_normal.y, 0.0, 1.0);
	float cliff_mask = smoothstep(0.86, 0.54, up);

	float contour_phase = v_world_pos.y * 0.48 + n1 * 2.6;
	float terrace_step = fract(contour_phase);
	float terrace_wall = smoothstep(0.80, 0.95, terrace_step) * smoothstep(0.55, 0.84, up) * smoothstep(0.97, 0.86, up);
	float terrace_soil = smoothstep(0.0, 0.22, terrace_step) * smoothstep(0.52, 0.16, terrace_step) * 0.40;

	vec3 terraced_slope = mix(olive_meadow, soil_c * vec3(0.64, 0.56, 0.42), terrace_soil);
	terraced_slope *= mix(1.0, 0.78, smoothstep(0.92, 0.99, terrace_step) * terrace_wall);
	vec3 mountain_col = mix(terraced_slope, basalt_c * vec3(0.52, 0.48, 0.44), clamp(max(cliff_mask, terrace_wall * 0.72), 0.0, 1.0));

	// Layer composition: Mountain -> Satellite Green Farmland -> Urban Built-Up Ground
	float green_t = smoothstep(0.15, 0.75, v_sat_green) * (1.0 - cliff_mask * 0.85);
	float urban_t = smoothstep(0.12, 0.72, v_urban);
	vec3 base_col = mix(mountain_col, farm_green, green_t);
	base_col = mix(base_col, urban_ground, urban_t);
	base_col *= mix(1.0, 0.70, wetness);

	vec3 n_grass = texture(grass_normal, uv_near).rgb;
	vec3 n_soil = texture(soil_normal, uv_near).rgb;
	vec3 n_basalt = sample_triplanar(basalt_normal, v_world_pos, tri_w, 0.072);
	vec3 n_slope = mix(mix(n_grass, n_soil, 0.40), n_basalt, clamp(max(cliff_mask, terrace_wall), 0.0, 1.0));

	ALBEDO = base_col;
	NORMAL_MAP = mix(mix(n_slope, n_grass, green_t * 0.65), n_soil, urban_t);
	NORMAL_MAP_DEPTH = mix(0.92, 0.20, far_t);
	ROUGHNESS = clamp(mix(0.92, 0.36, wetness), 0.26, 0.96);
	METALLIC = 0.01;
}
