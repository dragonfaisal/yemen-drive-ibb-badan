shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Photorealistic Yemeni Architectural Facade Shader (v9.0 Quantum Leap):
// - Real Poly Haven Yemeni Limestone / Basalt PBR stone & Arabic shopfronts
// - Automatically elevates recessed glass windows to crisp glossy sky-reflective glass (ROUGHNESS ~0.10)
// - Adds subtle warm golden interior window glow at sunset & night without extra draw calls!
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.88;
uniform float base_roughness : hint_range(0.3, 1.0) = 0.88;
uniform float night_glow : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb;
	vec3 nor = texture(normal_tex, UV).rgb;
	float r_tex = texture(rough_tex, UV).r;

	// Subtle per-building architectural variation so adjacent OSM stone houses never look identical
	float block_var = fract(sin(dot(floor(v_world_pos.xz * 0.08), vec2(12.9898, 78.233))) * 43758.5453);
	alb *= mix(0.93, 1.06, block_var);

	// Detect recessed window glass pixels (dark cool/neutral tones in our Yemeni facade atlases)
	float luma = dot(alb, vec3(0.299, 0.587, 0.114));
	float max_c = max(alb.r, max(alb.g, alb.b));
	float min_c = min(alb.r, min(alb.g, alb.b));
	float sat = (max_c - min_c) / max(0.001, max_c);
	float glass_mask = smoothstep(0.26, 0.12, luma) * smoothstep(0.45, 0.18, sat);

	// Glossy sky-reflecting glass on windows; matte tactile cut limestone/basalt on walls
	float final_rough = mix(clamp(r_tex * base_roughness, 0.55, 0.96), 0.10, glass_mask);
	float final_metal = mix(0.02, 0.32, glass_mask);
	float final_spec = mix(0.35, 0.92, glass_mask);

	// Subtle warm architectural interior glow in lit windows at sunset / night
	float win_lit = step(0.35, fract(sin(dot(floor(UV * vec2(8.0, 6.0)) + floor(v_world_pos.xz * 0.1), vec2(41.1, 289.7))) * 43758.5));
	vec3 em_col = vec3(1.0, 0.80, 0.46) * glass_mask * win_lit * night_glow * 1.45;

	ALBEDO = mix(alb, alb * vec3(0.75, 0.88, 1.05), glass_mask * 0.35);
	NORMAL_MAP = nor;
	NORMAL_MAP_DEPTH = mix(normal_strength, 0.15, glass_mask);
	ROUGHNESS = final_rough;
	METALLIC = final_metal;
	SPECULAR = final_spec;
	EMISSION = em_col;
}
