shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Authentic Ibb Urban + Surrounding Mountain Terraces Shader (Phase 1 Pilot)
// COLOR.r carries the real OSM urban corridor mask (1.0 = Ibb city stone/concrete/earth, 0.0 = surrounding Jabal Ba'dan terraced slopes)
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_urban;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_urban = COLOR.r;
}

void fragment() {
	float cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float far_t = smoothstep(45.0, 260.0, cam_dist);

	vec2 uv_near = v_world_pos.xz * 0.055;
	vec2 uv_far = v_world_pos.xz * 0.008;

	// 1. Authentic Ibb City Urban Ground (warm dusty limestone/concrete/compacted basalt earth — ZERO American green lawn!)
	vec3 r_near = texture(rock_albedo, uv_near).rgb;
	vec3 r_far = texture(rock_albedo, uv_far).rgb;
	vec3 r_tex = mix(r_near, r_far, far_t * 0.72);
	vec3 urban_ground = r_tex * vec3(0.68, 0.63, 0.56);

	// 2. Surrounding Jabal Ba'dan / Ibb Highland Terraces (strictly outside urban footprint!)
	vec3 g_near = texture(grass_albedo, uv_near).rgb;
	vec3 g_far = texture(grass_albedo, uv_far).rgb;
	vec3 g_tex = mix(g_near, g_far, far_t * 0.75);
	vec3 highland_green = mix(g_tex * vec3(0.44, 0.64, 0.34), vec3(0.22, 0.38, 0.17), 0.38);

	float up = clamp(v_world_normal.y, 0.0, 1.0);
	float cliff_mask = smoothstep(0.86, 0.62, up);
	float terrace_wave = sin(v_world_pos.y * 0.60 + sin(v_world_pos.x * 0.016 + v_world_pos.z * 0.016) * 1.4);
	float terrace_wall = smoothstep(0.72, 0.94, terrace_wave) * smoothstep(0.60, 0.88, up) * smoothstep(0.97, 0.85, up);
	vec3 mountain_col = mix(highland_green, r_tex * vec3(0.48, 0.44, 0.39), clamp(max(cliff_mask, terrace_wall * 0.58), 0.0, 1.0));

	// Smoothly blend urban city ground vs outer mountain slopes
	float urban_t = smoothstep(0.15, 0.75, v_urban);
	vec3 base_col = mix(mountain_col, urban_ground, urban_t);
	base_col *= mix(1.0, 0.74, wetness);

	ALBEDO = base_col;
	NORMAL_MAP = mix(texture(grass_normal, uv_near).rgb, texture(rock_normal, uv_near).rgb, clamp(max(urban_t, cliff_mask), 0.0, 1.0));
	NORMAL_MAP_DEPTH = mix(0.65, 0.14, far_t);
	ROUGHNESS = clamp(mix(0.90, 0.42, wetness), 0.30, 0.96);
	METALLIC = 0.01;
}
