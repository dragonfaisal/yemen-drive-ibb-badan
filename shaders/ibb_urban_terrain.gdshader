shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Ultra-Light 2-Fetch High-Realism Ibb & Jabal Ba'dan Mountain Terrain Shader (v13 Open World)
// - ONLY 2 compressed VRAM texture fetches per pixel (keeps locked 60 FPS on Galaxy S22 Ultra!)
// - COLOR.r = urban/paved earth; COLOR.g = REAL Esri satellite-verified green Ibb farmland/slopes; COLOR.b = dense highland forest
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D basalt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying float v_up;
varying float v_urban;
varying float v_sat_green;
varying float v_sat_forest;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_up = clamp(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y, 0.0, 1.0);
	v_urban = COLOR.r;
	v_sat_green = COLOR.g;
	v_sat_forest = COLOR.b;
}

void fragment() {
	vec2 uv = v_world_pos.xz * 0.052;
	vec3 soil_c = texture(soil_albedo, uv).rgb;
	vec3 rock_c = texture(basalt_albedo, uv * 0.65).rgb;

	// Macro organic variation across mountain slopes (pure cheap ALU, 0 extra texture fetches!)
	float macro = 0.88 + 0.16 * sin(v_world_pos.x * 0.013 + cos(v_world_pos.z * 0.011))
		* cos(v_world_pos.z * 0.017 - v_world_pos.x * 0.009);
	float elev_t = clamp(v_world_pos.y / 520.0, 0.0, 1.0);

	// Iconic Yemeni Jabal Ba'dan stone-walled green agricultural terraces (مدرجات إب الخضراء)
	float terrace_step = fract(v_world_pos.y * 0.34);
	float terrace_wall = smoothstep(0.80, 0.94, terrace_step) * smoothstep(0.54, 0.88, v_up) * (1.0 - v_urban);
	float terrace_shade = mix(0.80, 1.08, smoothstep(0.0, 0.38, terrace_step));

	// Basalt volcanic cliff cut-slopes with subtle geological strata bands
	float cliff = smoothstep(0.82, 0.52, v_up);
	float strata = 0.82 + 0.22 * sin(v_world_pos.y * 1.45 + sin(v_world_pos.x * 0.08 + v_world_pos.z * 0.08) * 1.6);
	vec3 basalt_cliff = rock_c * vec3(0.42, 0.40, 0.36) * strata;
	vec3 terrace_stone = rock_c * vec3(0.58, 0.55, 0.48);

	// Rich deep Ibb emerald farmland, highland oak/acacia forest & terraced green mountain slopes
	float crop_rows = 0.88 + 0.16 * sin(v_world_pos.x * 0.38 + v_world_pos.z * 0.24);
	vec3 farm_green = soil_c * vec3(0.24, 0.56, 0.16) * crop_rows * terrace_shade;
	vec3 forest_green = soil_c * vec3(0.16, 0.42, 0.13) * macro;
	vec3 mtn_meadow = soil_c * mix(vec3(0.32, 0.48, 0.20), vec3(0.22, 0.46, 0.17), elev_t) * macro * terrace_shade;

	// Realistic weathered Yemeni urban ground (crushed basalt-stone courtyards & grey-tan street gravel, not bare mud!)
	float parcel_grid = smoothstep(0.35, 0.65, sin(v_world_pos.x * 0.16) * cos(v_world_pos.z * 0.16) * 0.5 + 0.5);
	vec3 urban_stone = rock_c * vec3(0.64, 0.62, 0.58);
	vec3 urban_gravel = soil_c * vec3(0.62, 0.57, 0.49);
	vec3 urban_earth = mix(urban_stone, urban_gravel, parcel_grid * 0.58);

	vec3 veg_col = mix(mtn_meadow, farm_green, smoothstep(0.10, 0.68, v_sat_green));
	veg_col = mix(veg_col, forest_green, smoothstep(0.14, 0.72, v_sat_forest) * 0.65);

	// Blend stone terrace walls & volcanic mountain cliff faces naturally
	vec3 mtn_col = mix(veg_col, terrace_stone, terrace_wall * 0.78);
	mtn_col = mix(mtn_col, basalt_cliff, cliff);
	vec3 col = mix(mtn_col, urban_earth, smoothstep(0.12, 0.75, v_urban));

	ALBEDO = col * mix(1.0, 0.64, wetness);
	ROUGHNESS = mix(0.94, 0.30, wetness);
	METALLIC = 0.0;
}
