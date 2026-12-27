class_name YemenWorld
extends Node3D

## Yemen Drive — Phase 1 Pilot World: Segment 1 ONLY (مثلث المواصلات إب ← الميدان, 3.54 km)
## - Loads res://data/seg1_almuwassalat_almaydan.json (OpenStreetMap ODbL + OSRM + Mapzen DEM)
## - High-resolution 201x201 flattened terrain (~11.3m x 19.5m) with urban concrete/stone shader inside city (NO American lawn!)
## - Upward-facing PBR Asphalt Highway + 1,140 clean extruded OSM building polygons + 146 real side streets + 43 named POIs

const ROAD_WIDTH := 10.8
const ROAD_HALF_WIDTH := ROAD_WIDTH * 0.5

var base_altitude_m: float = 1904.0
var total_distance_m: float = 3544.0
var license_text: String = "بيانات الخريطة © مساهمو OpenStreetMap (ODbL)"
var road_points: Array[Vector3] = []
var road_tangents: Array[Vector3] = []
var road_cum_dist: PackedFloat32Array = PackedFloat32Array()
var landmarks: Array[Dictionary] = []

var grid_size: int = 201
var min_x: float = 0.0
var max_x: float = 1.0
var min_z: float = 0.0
var max_z: float = 1.0
var terrain_heights: PackedFloat32Array = PackedFloat32Array()
var urban_mask: PackedByteArray = PackedByteArray()

var polygon_city: IbbPolygonCity
var terrain_shader_mat: ShaderMaterial
var road_mat: StandardMaterial3D
var sky_mat: ProceduralSkyMaterial
var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var rain_particles: GPUParticles3D

var weather_mode: int = 0
var time_mode: int = 0
var _target_wetness: float = 0.0
var _current_wetness: float = 0.0
var _target_fog_density: float = 0.00022
var _target_fog_color: Color = Color(0.68, 0.80, 0.88)
var _target_sun_energy: float = 1.24
var _target_sun_color: Color = Color(1.0, 0.95, 0.86)
var _target_sun_pitch: float = -44.0
var _target_ambient_energy: float = 0.44
var _target_sky_top: Color = Color(0.14, 0.42, 0.78)
var _target_sky_horizon: Color = Color(0.64, 0.82, 0.94)

func build_world() -> void:
	var raw_text := FileAccess.get_file_as_string("res://data/seg1_almuwassalat_almaydan.json")
	var parsed: Dictionary = JSON.parse_string(raw_text)
	_load_segment1_data(parsed)
	_setup_atmosphere()
	_build_terrain_mesh()
	_build_main_highway()
	_build_outer_hillside_trees()
	_build_rain_system()

	polygon_city = IbbPolygonCity.new()
	polygon_city.name = "IbbPolygonCity"
	add_child(polygon_city)
	polygon_city.build_segment1(self, parsed)

	_recompute_atmosphere_targets()

func _load_segment1_data(parsed: Dictionary) -> void:
	var meta: Dictionary = parsed["meta"]
	base_altitude_m = float(meta["baseAltitudeMeters"])
	total_distance_m = float(meta["totalDistanceMeters"])

	landmarks.clear()
	for cp in parsed.get("checkpoints", []):
		landmarks.append(cp)

	var t: Dictionary = parsed["terrain"]
	grid_size = int(t["gridSize"])
	min_x = float(t["minX"]); max_x = float(t["maxX"])
	min_z = float(t["minZ"]); max_z = float(t["maxZ"])

	var raw_h: Array = t["heights"]
	terrain_heights.resize(raw_h.size())
	for i in range(raw_h.size()):
		terrain_heights[i] = float(raw_h[i])

	var raw_u: Array = t.get("urbanMask", [])
	urban_mask.resize(terrain_heights.size())
	for i in range(mini(raw_u.size(), urban_mask.size())):
		urban_mask[i] = int(raw_u[i])

	var raw_road: Array = parsed["road"]
	road_points.clear()
	road_tangents.clear()
	road_cum_dist.resize(raw_road.size())

	var acc := 0.0
	for i in range(raw_road.size()):
		var p: Dictionary = raw_road[i]
		var v := Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
		road_points.append(v)
		if i > 0:
			acc += v.distance_to(road_points[i - 1])
		road_cum_dist[i] = acc

	total_distance_m = maxf(acc, 1.0)
	for i in range(road_points.size()):
		var prev_i := maxi(0, i - 1)
		var next_i := mini(road_points.size() - 1, i + 1)
		var dir := road_points[next_i] - road_points[prev_i]
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			dir = Vector3(0, 0, -1)
		road_tangents.append(dir.normalized())

func _setup_atmosphere() -> void:
	world_env = WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = _target_sky_top
	sky_mat.sky_horizon_color = _target_sky_horizon
	sky_mat.sky_curve = 0.22
	sky_mat.ground_bottom_color = Color(0.24, 0.26, 0.22)
	sky_mat.ground_horizon_color = Color(0.54, 0.58, 0.54)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.08
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = _target_ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.94

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = _target_fog_color
	env.fog_density = _target_fog_density
	env.fog_sky_affect = 0.16

	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.light_color = _target_sun_color
	sun_light.light_energy = _target_sun_energy
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 135.0
	sun_light.shadow_bias = 0.04
	sun_light.rotation_degrees = Vector3(-44.0, -48.0, 0.0)
	add_child(sun_light)

func sample_terrain_height(wx: float, wz: float) -> float:
	var u := clampf((wx - min_x) / maxf(1.0, max_x - min_x), 0.0, 1.0) * float(grid_size - 1)
	var v := clampf((wz - min_z) / maxf(1.0, max_z - min_z), 0.0, 1.0) * float(grid_size - 1)
	var x0 := mini(grid_size - 2, int(floor(u)))
	var z0 := mini(grid_size - 2, int(floor(v)))
	var fx := u - float(x0)
	var fz := v - float(z0)
	var h00 := terrain_heights[z0 * grid_size + x0]
	var h10 := terrain_heights[z0 * grid_size + x0 + 1]
	var h01 := terrain_heights[(z0 + 1) * grid_size + x0]
	var h11 := terrain_heights[(z0 + 1) * grid_size + x0 + 1]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)

func _build_terrain_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(grid_size * grid_size)
	cols.resize(grid_size * grid_size)
	for iz in range(grid_size):
		var wz := lerpf(min_z, max_z, float(iz) / float(grid_size - 1))
		for ix in range(grid_size):
			var idx := iz * grid_size + ix
			var wx := lerpf(min_x, max_x, float(ix) / float(grid_size - 1))
			verts[idx] = Vector3(wx, terrain_heights[idx], wz)
			var u_val := 1.0 if urban_mask[idx] > 0 else 0.0
			cols[idx] = Color(u_val, 0.0, 0.0, 1.0)

	for iz in range(grid_size - 1):
		for ix in range(grid_size - 1):
			var a := iz * grid_size + ix
			var b := a + 1
			var c := (iz + 1) * grid_size + ix
			var d := c + 1
			st.set_color(cols[a]); st.add_vertex(verts[a])
			st.set_color(cols[b]); st.add_vertex(verts[b])
			st.set_color(cols[c]); st.add_vertex(verts[c])
			st.set_color(cols[b]); st.add_vertex(verts[b])
			st.set_color(cols[d]); st.add_vertex(verts[d])
			st.set_color(cols[c]); st.add_vertex(verts[c])

	st.generate_normals()
	var mesh := st.commit()

	terrain_shader_mat = ShaderMaterial.new()
	terrain_shader_mat.shader = load("res://shaders/ibb_urban_terrain.gdshader")
	terrain_shader_mat.set_shader_parameter("grass_albedo", load("res://assets/textures/alpine_grass_diff.jpg"))
	terrain_shader_mat.set_shader_parameter("grass_normal", load("res://assets/textures/alpine_grass_nor.jpg"))
	terrain_shader_mat.set_shader_parameter("rock_albedo", load("res://assets/textures/rock_diff.jpg"))
	terrain_shader_mat.set_shader_parameter("rock_normal", load("res://assets/textures/rock_nor.jpg"))
	mesh.surface_set_material(0, terrain_shader_mat)

	var mi := MeshInstance3D.new()
	mi.name = "IbbSegment1Terrain"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.create_trimesh_collision()
	add_child(mi)

func _build_main_highway() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skirt_st := SurfaceTool.new()
	skirt_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := road_points.size()

	for i in range(count - 1):
		var p0 := road_points[i]
		var p1 := road_points[i + 1]
		var r0 := road_tangents[i].cross(Vector3.UP).normalized()
		var r1 := road_tangents[i + 1].cross(Vector3.UP).normalized()

		var l0 := p0 - r0 * ROAD_HALF_WIDTH + Vector3(0, 0.34, 0)
		var ri0 := p0 + r0 * ROAD_HALF_WIDTH + Vector3(0, 0.34, 0)
		var l1 := p1 - r1 * ROAD_HALF_WIDTH + Vector3(0, 0.34, 0)
		var ri1 := p1 + r1 * ROAD_HALF_WIDTH + Vector3(0, 0.34, 0)

		var v0 := road_cum_dist[i] / 14.0
		var v1 := road_cum_dist[i + 1] / 14.0

		st.set_uv(Vector2(0.0, v0)); st.add_vertex(l0)
		st.set_uv(Vector2(0.0, v1)); st.add_vertex(l1)
		st.set_uv(Vector2(1.0, v0)); st.add_vertex(ri0)
		st.set_uv(Vector2(1.0, v0)); st.add_vertex(ri0)
		st.set_uv(Vector2(0.0, v1)); st.add_vertex(l1)
		st.set_uv(Vector2(1.0, v1)); st.add_vertex(ri1)

		# Solid basalt retaining embankment skirts down into hillside (-3.2m) on both road edges
		var lb0 := p0 - r0 * (ROAD_HALF_WIDTH + 1.4) + Vector3(0, -3.2, 0)
		var lb1 := p1 - r1 * (ROAD_HALF_WIDTH + 1.4) + Vector3(0, -3.2, 0)
		var rb0 := p0 + r0 * (ROAD_HALF_WIDTH + 1.4) + Vector3(0, -3.2, 0)
		var rb1 := p1 + r1 * (ROAD_HALF_WIDTH + 1.4) + Vector3(0, -3.2, 0)

		skirt_st.set_uv(Vector2(0, v0)); skirt_st.add_vertex(lb0)
		skirt_st.set_uv(Vector2(0, v1)); skirt_st.add_vertex(lb1)
		skirt_st.set_uv(Vector2(1, v0)); skirt_st.add_vertex(l0)
		skirt_st.set_uv(Vector2(1, v0)); skirt_st.add_vertex(l0)
		skirt_st.set_uv(Vector2(0, v1)); skirt_st.add_vertex(lb1)
		skirt_st.set_uv(Vector2(1, v1)); skirt_st.add_vertex(l1)

		skirt_st.set_uv(Vector2(0, v0)); skirt_st.add_vertex(ri0)
		skirt_st.set_uv(Vector2(0, v1)); skirt_st.add_vertex(ri1)
		skirt_st.set_uv(Vector2(1, v0)); skirt_st.add_vertex(rb0)
		skirt_st.set_uv(Vector2(1, v0)); skirt_st.add_vertex(rb0)
		skirt_st.set_uv(Vector2(0, v1)); skirt_st.add_vertex(ri1)
		skirt_st.set_uv(Vector2(1, v1)); skirt_st.add_vertex(rb1)

	st.generate_normals()
	var road_mesh := st.commit()
	road_mat = StandardMaterial3D.new()
	road_mat.albedo_texture = _create_painted_asphalt_texture()
	road_mat.normal_enabled = true
	road_mat.normal_texture = load("res://assets/textures/asphalt_nor.jpg")
	road_mat.normal_scale = 0.72
	road_mat.roughness_texture = load("res://assets/textures/asphalt_rough.jpg")
	road_mat.roughness = 0.84
	road_mat.metallic = 0.04
	road_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	road_mesh.surface_set_material(0, road_mat)

	var road_mi := MeshInstance3D.new()
	road_mi.name = "TaizStreetMainHighway"
	road_mi.mesh = road_mesh
	road_mi.create_trimesh_collision()
	add_child(road_mi)

	skirt_st.generate_normals()
	var sk_mesh := skirt_st.commit()
	var sk_mat := StandardMaterial3D.new()
	sk_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
	sk_mat.albedo_color = Color(0.36, 0.34, 0.31)
	sk_mat.roughness = 0.96
	sk_mat.metallic_specular = 0.08
	sk_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sk_mesh.surface_set_material(0, sk_mat)
	var sk_mi := MeshInstance3D.new()
	sk_mi.name = "HighwayStoneEmbankment"
	sk_mi.mesh = sk_mesh
	add_child(sk_mi)

func _create_painted_asphalt_texture() -> Texture2D:
	var base_tex: Texture2D = load("res://assets/textures/asphalt_diff.jpg")
	if base_tex == null:
		return null
	var img := base_tex.get_image()
	if img == null:
		return base_tex
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.resize(512, 512, Image.INTERPOLATE_BILINEAR)

	var w := img.get_width()
	var h := img.get_height()
	var white_line := Color(0.92, 0.92, 0.88)
	var yellow_dash := Color(0.96, 0.78, 0.18)

	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * 0.44, c.g * 0.45, c.b * 0.47, 1.0))
		for x in range(14, 24): img.set_pixel(x, y, white_line)
		for x in range(w - 24, w - 14): img.set_pixel(x, y, white_line)
		if (y % 256) < 128:
			for x in range(w / 2 - 5, w / 2 + 5): img.set_pixel(x, y, yellow_dash)

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_outer_hillside_trees() -> void:
	# Place natural Yemeni olive-emerald trees ONLY on outer hillside slopes (>145m away from urban corridor)
	var rng := RandomNumberGenerator.new()
	rng.seed = 139507
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_texture = load("res://assets/textures/alpine_grass_diff.jpg")
	leaf_mat.albedo_color = Color(0.22, 0.40, 0.16); leaf_mat.roughness = 0.88
	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
	bark_mat.albedo_color = Color(0.32, 0.23, 0.16); bark_mat.roughness = 0.92

	var xfs: Array[Transform3D] = []
	for i in range(0, road_points.size(), 10):
		var rp := road_points[i]
		var right := road_tangents[i].cross(Vector3.UP).normalized()
		for _k in range(3):
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var dist := rng.randf_range(165.0, 380.0)
			var tx := rp.x + right.x * side * dist + rng.randf_range(-25.0, 25.0)
			var tz := rp.z + right.z * side * dist + rng.randf_range(-25.0, 25.0)
			var ty := sample_terrain_height(tx, tz)
			var s := rng.randf_range(3.6, 6.2)
			xfs.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * 1.1, s)), Vector3(tx, ty - 0.5, tz)))

	var packed = load("res://assets/models/trees/yemen_acacia.glb")
	if packed is PackedScene:
		var inst: Node = packed.instantiate()
		var found: Mesh = _find_first_mesh(inst)
		inst.queue_free()
		if found != null:
			var dup := found.duplicate() as Mesh
			for s in range(dup.get_surface_count()):
				var orig := dup.surface_get_material(s)
				var mn := orig.resource_name.to_lower() if orig != null else ""
				dup.surface_set_material(s, bark_mat if ("wood" in mn or "bark" in mn) else leaf_mat)
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = dup; mm.instance_count = xfs.size()
			for i in range(xfs.size()): mm.set_instance_transform(i, xfs[i])
			var mmi := MultiMeshInstance3D.new(); mmi.name = "OuterHillsideTrees"; mmi.multimesh = mm
			add_child(mmi)

func _find_first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and node.mesh != null: return node.mesh
	for c in node.get_children():
		var m := _find_first_mesh(c)
		if m != null: return m
	return null

func _build_rain_system() -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "IbbRain"
	rain_particles.amount = 420; rain_particles.lifetime = 0.75; rain_particles.emitting = false
	rain_particles.visibility_aabb = AABB(Vector3(-40, -25, -40), Vector3(80, 50, 80))
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(24.0, 1.0, 24.0)
	proc.direction = Vector3(-0.15, -1.0, 0.0); proc.spread = 4.0
	proc.initial_velocity_min = 24.0; proc.initial_velocity_max = 30.0; proc.gravity = Vector3(0, -10.0, 0)
	rain_particles.process_material = proc
	var streak := BoxMesh.new(); streak.size = Vector3(0.025, 0.85, 0.025)
	var rmat := StandardMaterial3D.new(); rmat.albedo_color = Color(0.84, 0.90, 0.96, 0.48); rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = rmat; rain_particles.draw_pass_1 = streak
	add_child(rain_particles)

func cycle_weather() -> String:
	weather_mode = (weather_mode + 1) % 3
	_recompute_atmosphere_targets()
	match weather_mode:
		0: return "صافي"
		1: return "ضباب إب"
		_: return "مطر إب"

func cycle_time_of_day() -> String:
	time_mode = (time_mode + 1) % 3
	_recompute_atmosphere_targets()
	match time_mode:
		0: return "صباح إب"
		1: return "غروب ذهبي"
		_: return "ليل"

func _recompute_atmosphere_targets() -> void:
	match time_mode:
		0:
			_target_sun_energy = 1.24; _target_sun_color = Color(1.0, 0.95, 0.86); _target_sun_pitch = -44.0
			_target_ambient_energy = 0.44; _target_sky_top = Color(0.14, 0.42, 0.78); _target_sky_horizon = Color(0.64, 0.82, 0.94)
			_target_fog_color = Color(0.68, 0.80, 0.88)
		1:
			_target_sun_energy = 1.15; _target_sun_color = Color(1.0, 0.62, 0.34); _target_sun_pitch = -13.0
			_target_ambient_energy = 0.34; _target_sky_top = Color(0.18, 0.24, 0.48); _target_sky_horizon = Color(0.94, 0.56, 0.32)
			_target_fog_color = Color(0.82, 0.54, 0.38)
		_:
			_target_sun_energy = 0.22; _target_sun_color = Color(0.54, 0.66, 0.92); _target_sun_pitch = -58.0
			_target_ambient_energy = 0.16; _target_sky_top = Color(0.02, 0.04, 0.10); _target_sky_horizon = Color(0.08, 0.12, 0.22)
			_target_fog_color = Color(0.06, 0.09, 0.16)

	match weather_mode:
		0:
			_target_wetness = 0.0; _target_fog_density = 0.00022 if time_mode != 2 else 0.0008
			if rain_particles: rain_particles.emitting = false
		1:
			_target_wetness = 0.35; _target_fog_density = 0.0036; _target_sun_energy *= 0.62
			if time_mode != 2: _target_fog_color = _target_fog_color.lerp(Color(0.76, 0.80, 0.84), 0.65)
			if rain_particles: rain_particles.emitting = false
		_:
			_target_wetness = 0.96; _target_fog_density = 0.0028; _target_sun_energy *= 0.48
			if time_mode != 2: _target_fog_color = _target_fog_color.lerp(Color(0.48, 0.56, 0.64), 0.72)
			if rain_particles: rain_particles.emitting = true

func get_current_wetness() -> float: return _current_wetness
func get_waterfall_proximity(_pos: Vector3) -> float: return 0.0

func update_atmosphere(dt: float, player_pos: Vector3) -> void:
	var alpha := 1.0 - exp(-2.6 * dt)
	_current_wetness = lerpf(_current_wetness, _target_wetness, alpha)
	if terrain_shader_mat: terrain_shader_mat.set_shader_parameter("wetness", _current_wetness)
	if road_mat: road_mat.roughness = lerpf(0.84, 0.20, _current_wetness)
	if sky_mat:
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(_target_sky_top, alpha)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(_target_sky_horizon, alpha)
	if world_env and world_env.environment:
		var env := world_env.environment
		env.fog_density = lerpf(env.fog_density, _target_fog_density, alpha)
		env.fog_light_color = env.fog_light_color.lerp(_target_fog_color, alpha)
		env.ambient_light_energy = lerpf(env.ambient_light_energy, _target_ambient_energy, alpha)
	if sun_light:
		sun_light.light_energy = lerpf(sun_light.light_energy, _target_sun_energy, alpha)
		sun_light.light_color = sun_light.light_color.lerp(_target_sun_color, alpha)
		sun_light.rotation_degrees.x = lerpf(sun_light.rotation_degrees.x, _target_sun_pitch, alpha)
	if rain_particles:
		rain_particles.global_position = player_pos + Vector3(0, 18.0, 0)
	if polygon_city:
		polygon_city.update_city(dt, player_pos, time_mode)

func find_nearest_road_index(pos: Vector3) -> int:
	var best_idx := 0; var best_d2 := 1e12
	for i in range(road_points.size()):
		var rp := road_points[i]
		var dx := pos.x - rp.x; var dz := pos.z - rp.z
		var d2 := dx * dx + dz * dz
		if d2 < best_d2: best_d2 = d2; best_idx = i
	return best_idx

func get_landmark_index(lm_id: String) -> int:
	for lm in landmarks:
		if str(lm.get("id", "")) == lm_id:
			return int(lm.get("index", 0))
	return 0

func get_current_zone_name(road_idx: int) -> String:
	var best_name := "مثلث المواصلات - إب"
	var best_diff := 999999
	for lm in landmarks:
		var d := absi(road_idx - int(lm.get("index", 0)))
		if d < best_diff:
			best_diff = d
			best_name = str(lm.get("name", best_name))
	return best_name

func get_remaining_distance_km(road_idx: int) -> float:
	var idx := clampi(road_idx, 0, road_cum_dist.size() - 1)
	return maxf(0.0, (total_distance_m - road_cum_dist[idx]) / 1000.0)
