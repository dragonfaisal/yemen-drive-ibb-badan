class_name YemenWorld
extends Node3D

## Real-World 34.11 km Yemen Mountain Pass:
## Ibb (Khat Ba'dan) -> Naqeel Ba'dan -> Hisan -> Shalal Al-Dawj (Sarat) -> Shawt Al-Faras (Al-Rasad) -> Dalal (Ba'dan)
## - Verified CLOCKWISE upward-facing PBR Asphalt Highway + graded mountain shoulders & stone parapets
## - Rich crisp ProceduralSkyMaterial (vibrant blue Yemen highland sky, golden sunset, starlit night — ZERO white burnout!)
## - Multi-material sculpted CC0 3D trees (Yemen Acacia, Ibb Oak, Highland Pine) preserving bark & lush foliage
## - Animated Shalal Al-Dawj Waterfall + Yemeni basalt/limestone hillside villages + Arabic highway signs

const ROAD_WIDTH := 10.8
const ROAD_HALF_WIDTH := ROAD_WIDTH * 0.5

var base_altitude_m: float = 1969.0
var total_distance_m: float = 34110.0
var road_points: Array[Vector3] = []
var road_tangents: Array[Vector3] = []
var road_cum_dist: PackedFloat32Array = PackedFloat32Array()
var landmarks: Array[Dictionary] = []

var grid_size: int = 177
var min_x: float = 0.0
var max_x: float = 1.0
var min_z: float = 0.0
var max_z: float = 1.0
var terrain_heights: PackedFloat32Array = PackedFloat32Array()
var _is_precarved: bool = false

var terrain_shader_mat: ShaderMaterial
var road_mat: StandardMaterial3D
var sky_mat: ProceduralSkyMaterial
var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var rain_particles: GPUParticles3D
var waterfall_pos: Vector3 = Vector3.ZERO
var _waterfall_mat: StandardMaterial3D

var weather_mode: int = 0 # 0 = صافي, 1 = ضباب إب, 2 = مطر إب
var time_mode: int = 0    # 0 = صباح إب, 1 = غروب ذهبي, 2 = ليل
var _target_wetness: float = 0.0
var _current_wetness: float = 0.0
var _target_fog_density: float = 0.00028
var _target_fog_color: Color = Color(0.64, 0.78, 0.88)
var _target_sun_energy: float = 1.24
var _target_sun_color: Color = Color(1.0, 0.95, 0.86)
var _target_sun_pitch: float = -44.0
var _target_ambient_energy: float = 0.44
var _target_sky_top: Color = Color(0.14, 0.42, 0.78)
var _target_sky_horizon: Color = Color(0.64, 0.82, 0.94)
var _elapsed: float = 0.0

func build_world() -> void:
	_load_gis_data()
	_setup_atmosphere()
	if not _is_precarved:
		_carve_road_into_dem()
	_build_terrain_mesh()
	_build_road_and_walls()
	_build_aldawj_waterfall()
	_build_yemeni_villages_and_signs()
	_build_nature_multimeshes()
	_build_rain_system()
	_recompute_atmosphere_targets()

func _load_gis_data() -> void:
	var raw_text := FileAccess.get_file_as_string("res://data/ibb_badan_real_gis.json")
	var parsed: Dictionary = JSON.parse_string(raw_text)
	var meta: Dictionary = parsed["meta"]
	base_altitude_m = float(meta["baseAltitudeMeters"])
	total_distance_m = float(meta["totalDistanceMeters"])

	landmarks.clear()
	if parsed.has("landmarks"):
		var raw_lm: Array = parsed["landmarks"]
		for item in raw_lm:
			landmarks.append(item)

	var t: Dictionary = parsed["terrain"]
	grid_size = int(t["gridSize"])
	min_x = float(t["minX"])
	max_x = float(t["maxX"])
	min_z = float(t["minZ"])
	max_z = float(t["maxZ"])
	_is_precarved = bool(t.get("precarved", false))

	var raw_h: Array = t["heights"]
	terrain_heights.resize(raw_h.size())
	for i in range(raw_h.size()):
		terrain_heights[i] = float(raw_h[i])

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
			dir = Vector3(1, 0, 0)
		road_tangents.append(dir.normalized())

func _setup_atmosphere() -> void:
	world_env = WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = _target_sky_top
	sky_mat.sky_horizon_color = _target_sky_horizon
	sky_mat.sky_curve = 0.22
	sky_mat.ground_bottom_color = Color(0.16, 0.24, 0.14)
	sky_mat.ground_horizon_color = Color(0.46, 0.58, 0.52)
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
	env.fog_sky_affect = 0.18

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

func _carve_road_into_dem() -> void:
	for iz in range(grid_size):
		var wz := lerpf(min_z, max_z, float(iz) / float(grid_size - 1))
		for ix in range(grid_size):
			var wx := lerpf(min_x, max_x, float(ix) / float(grid_size - 1))
			var best_d2 := 1e12
			var best_y := 0.0
			for r in range(0, road_points.size(), 3):
				var rp := road_points[r]
				var dx := wx - rp.x
				var dz := wz - rp.z
				var d2 := dx * dx + dz * dz
				if d2 < best_d2:
					best_d2 = d2
					best_y = rp.y
			var dist := sqrt(best_d2)
			if dist < 180.0:
				var idx := iz * grid_size + ix
				var orig_h := terrain_heights[idx]
				var blend := clampf((dist - 65.0) / 115.0, 0.0, 1.0)
				blend = blend * blend * (3.0 - 2.0 * blend)
				terrain_heights[idx] = lerpf(best_y - 2.6, orig_h, blend)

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
	verts.resize(grid_size * grid_size)
	for iz in range(grid_size):
		var wz := lerpf(min_z, max_z, float(iz) / float(grid_size - 1))
		for ix in range(grid_size):
			var wx := lerpf(min_x, max_x, float(ix) / float(grid_size - 1))
			var wy := terrain_heights[iz * grid_size + ix]
			verts[iz * grid_size + ix] = Vector3(wx, wy, wz)

	for iz in range(grid_size - 1):
		for ix in range(grid_size - 1):
			var a := iz * grid_size + ix
			var b := a + 1
			var c := (iz + 1) * grid_size + ix
			var d := c + 1
			# Clockwise from above (+Y normal)
			st.add_vertex(verts[a]); st.add_vertex(verts[b]); st.add_vertex(verts[c])
			st.add_vertex(verts[b]); st.add_vertex(verts[d]); st.add_vertex(verts[c])

	st.generate_normals()
	var mesh := st.commit()

	terrain_shader_mat = ShaderMaterial.new()
	terrain_shader_mat.shader = load("res://shaders/yemen_terrain.gdshader")
	terrain_shader_mat.set_shader_parameter("grass_albedo", load("res://assets/textures/alpine_grass_diff.jpg"))
	terrain_shader_mat.set_shader_parameter("grass_normal", load("res://assets/textures/alpine_grass_nor.jpg"))
	terrain_shader_mat.set_shader_parameter("grass_rough", load("res://assets/textures/alpine_grass_rough.jpg"))
	terrain_shader_mat.set_shader_parameter("rock_albedo", load("res://assets/textures/rock_diff.jpg"))
	terrain_shader_mat.set_shader_parameter("rock_normal", load("res://assets/textures/rock_nor.jpg"))
	terrain_shader_mat.set_shader_parameter("rock_rough", load("res://assets/textures/rock_rough.jpg"))
	mesh.surface_set_material(0, terrain_shader_mat)

	var mi := MeshInstance3D.new()
	mi.name = "IbbDalalTerrain"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.create_trimesh_collision()
	add_child(mi)

func _build_road_and_walls() -> void:
	# 1. Verified CLOCKWISE UPWARD-FACING PBR Asphalt Highway Ribbon (+Y normal!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 2. Graded Gravel Shoulders & Hillside Embankments (also verified +Y upward-facing!)
	var skirt_st := SurfaceTool.new()
	skirt_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var count := road_points.size()
	var sh_w := ROAD_HALF_WIDTH + 3.4
	var emb_w := ROAD_HALF_WIDTH + 22.0

	for i in range(count - 1):
		var p0 := road_points[i]
		var p1 := road_points[i + 1]
		var r0 := road_tangents[i].cross(Vector3.UP).normalized()
		var r1 := road_tangents[i + 1].cross(Vector3.UP).normalized()

		var l0 := p0 - r0 * ROAD_HALF_WIDTH + Vector3(0, 0.18, 0)
		var ri0 := p0 + r0 * ROAD_HALF_WIDTH + Vector3(0, 0.18, 0)
		var l1 := p1 - r1 * ROAD_HALF_WIDTH + Vector3(0, 0.18, 0)
		var ri1 := p1 + r1 * ROAD_HALF_WIDTH + Vector3(0, 0.18, 0)

		var v0 := road_cum_dist[i] / 14.0
		var v1 := road_cum_dist[i + 1] / 14.0

		# CLOCKWISE from above: (l0 -> l1 -> ri0) and (ri0 -> l1 -> ri1) => normal = +Y (UP!)
		st.set_uv(Vector2(0.0, v0)); st.add_vertex(l0)
		st.set_uv(Vector2(0.0, v1)); st.add_vertex(l1)
		st.set_uv(Vector2(1.0, v0)); st.add_vertex(ri0)

		st.set_uv(Vector2(1.0, v0)); st.add_vertex(ri0)
		st.set_uv(Vector2(0.0, v1)); st.add_vertex(l1)
		st.set_uv(Vector2(1.0, v1)); st.add_vertex(ri1)

		# Graded dirt shoulders & hillside embankments (all CLOCKWISE upward-facing!)
		var ls0 := p0 - r0 * sh_w + Vector3(0, 0.04, 0)
		var ls1 := p1 - r1 * sh_w + Vector3(0, 0.04, 0)
		var le0 := p0 - r0 * emb_w + Vector3(0, -16.0, 0)
		var le1 := p1 - r1 * emb_w + Vector3(0, -16.0, 0)

		var rs0 := p0 + r0 * sh_w + Vector3(0, 0.04, 0)
		var rs1 := p1 + r1 * sh_w + Vector3(0, 0.04, 0)
		var re0 := p0 + r0 * emb_w + Vector3(0, -16.0, 0)
		var re1 := p1 + r1 * emb_w + Vector3(0, -16.0, 0)

		# Left shoulder + outer slope
		skirt_st.add_vertex(ls0); skirt_st.add_vertex(ls1); skirt_st.add_vertex(l0)
		skirt_st.add_vertex(l0); skirt_st.add_vertex(ls1); skirt_st.add_vertex(l1)
		skirt_st.add_vertex(le0); skirt_st.add_vertex(le1); skirt_st.add_vertex(ls0)
		skirt_st.add_vertex(ls0); skirt_st.add_vertex(le1); skirt_st.add_vertex(ls1)

		# Right shoulder + outer slope
		skirt_st.add_vertex(ri0); skirt_st.add_vertex(ri1); skirt_st.add_vertex(rs0)
		skirt_st.add_vertex(rs0); skirt_st.add_vertex(ri1); skirt_st.add_vertex(rs1)
		skirt_st.add_vertex(rs0); skirt_st.add_vertex(rs1); skirt_st.add_vertex(re0)
		skirt_st.add_vertex(re0); skirt_st.add_vertex(rs1); skirt_st.add_vertex(re1)

	st.generate_normals()
	var road_mesh := st.commit()
	road_mat = StandardMaterial3D.new()
	road_mat.albedo_texture = _create_painted_asphalt_texture()
	road_mat.normal_enabled = true
	road_mat.normal_texture = load("res://assets/textures/asphalt_nor.jpg")
	road_mat.normal_scale = 0.75
	road_mat.roughness_texture = load("res://assets/textures/asphalt_rough.jpg")
	road_mat.roughness = 0.84
	road_mat.metallic = 0.04
	road_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	road_mesh.surface_set_material(0, road_mat)

	var road_mi := MeshInstance3D.new()
	road_mi.name = "IbbDalalHighway"
	road_mi.mesh = road_mesh
	road_mi.create_trimesh_collision()
	add_child(road_mi)

	skirt_st.generate_normals()
	var skirt_mesh := skirt_st.commit()
	var skirt_mat := StandardMaterial3D.new()
	skirt_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
	skirt_mat.albedo_color = Color(0.46, 0.42, 0.36)
	skirt_mat.roughness = 0.94
	skirt_mat.uv1_triplanar = true
	skirt_mat.uv1_scale = Vector3(0.08, 0.08, 0.08)
	skirt_mesh.surface_set_material(0, skirt_mat)

	var skirt_mi := MeshInstance3D.new()
	skirt_mi.name = "HighwayShoulders"
	skirt_mi.mesh = skirt_mesh
	skirt_mi.create_trimesh_collision()
	add_child(skirt_mi)

	# 3. Dressed Yemeni Stone Safety Parapets on steep cliff drop-offs (double-sided for clean visibility)
	var wall_st := SurfaceTool.new()
	wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_offset := ROAD_HALF_WIDTH + 0.95
	var wall_h := 0.82
	var wall_w := 0.50
	var sides: Array[float] = [-1.0, 1.0]

	for i in range(0, count - 1):
		var p0 := road_points[i]
		var p1 := road_points[i + 1]
		var r0 := road_tangents[i].cross(Vector3.UP).normalized()
		var r1 := road_tangents[i + 1].cross(Vector3.UP).normalized()

		for side in sides:
			var probe: Vector3 = p0 + r0 * (side * 28.0)
			if sample_terrain_height(probe.x, probe.z) < p0.y - 6.0:
				var in0: Vector3 = p0 + r0 * (side * wall_offset)
				var out0: Vector3 = p0 + r0 * (side * (wall_offset + wall_w))
				var in1: Vector3 = p1 + r1 * (side * wall_offset)
				var out1: Vector3 = p1 + r1 * (side * (wall_offset + wall_w))
				var top_off := Vector3(0, wall_h, 0)
				var bot_off := Vector3(0, -1.6, 0)

				# Top cap & vertical faces
				wall_st.add_vertex(in0 + top_off); wall_st.add_vertex(in1 + top_off); wall_st.add_vertex(out0 + top_off)
				wall_st.add_vertex(out0 + top_off); wall_st.add_vertex(in1 + top_off); wall_st.add_vertex(out1 + top_off)
				wall_st.add_vertex(in0 + bot_off); wall_st.add_vertex(in1 + bot_off); wall_st.add_vertex(in0 + top_off)
				wall_st.add_vertex(in0 + top_off); wall_st.add_vertex(in1 + bot_off); wall_st.add_vertex(in1 + top_off)
				wall_st.add_vertex(out0 + top_off); wall_st.add_vertex(out1 + top_off); wall_st.add_vertex(out0 + bot_off)
				wall_st.add_vertex(out0 + bot_off); wall_st.add_vertex(out1 + top_off); wall_st.add_vertex(out1 + bot_off)

	wall_st.generate_normals()
	var wall_mesh := wall_st.commit()
	if wall_mesh.get_surface_count() > 0:
		var wall_mat := StandardMaterial3D.new()
		wall_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
		wall_mat.albedo_color = Color(0.76, 0.71, 0.63)
		wall_mat.roughness = 0.90
		wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		wall_mat.uv1_triplanar = true
		wall_mat.uv1_scale = Vector3(0.28, 0.28, 0.28)
		wall_mesh.surface_set_material(0, wall_mat)

		var wall_mi := MeshInstance3D.new()
		wall_mi.name = "YemeniStoneWalls"
		wall_mi.mesh = wall_mesh
		wall_mi.create_trimesh_collision()
		add_child(wall_mi)

func _build_aldawj_waterfall() -> void:
	var dawj_idx := get_landmark_index("dawj")
	if dawj_idx < 0 or dawj_idx >= road_points.size():
		return

	var rp := road_points[dawj_idx]
	var fwd := road_tangents[dawj_idx]
	var right := fwd.cross(Vector3.UP).normalized()
	var h_left := sample_terrain_height((rp - right * 28.0).x, (rp - right * 28.0).z)
	var h_right := sample_terrain_height((rp + right * 28.0).x, (rp + right * 28.0).z)
	var side := -1.0 if h_left >= h_right else 1.0

	var root := Node3D.new()
	root.name = "ShalalAlDawjWaterfall"
	waterfall_pos = rp + right * (side * 18.0)
	root.position = waterfall_pos
	root.look_at(rp, Vector3.UP)
	add_child(root)

	var cliff_mat := StandardMaterial3D.new()
	cliff_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
	cliff_mat.albedo_color = Color(0.32, 0.30, 0.28)
	cliff_mat.roughness = 0.75
	cliff_mat.uv1_triplanar = true
	cliff_mat.uv1_scale = Vector3(0.12, 0.12, 0.12)

	var cliff := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(26.0, 30.0, 9.5)
	cbox.material = cliff_mat
	cliff.mesh = cbox
	cliff.position = Vector3(0.0, 13.0, 5.0)
	root.add_child(cliff)

	_waterfall_mat = StandardMaterial3D.new()
	_waterfall_mat.albedo_color = Color(0.72, 0.94, 0.98, 0.88)
	_waterfall_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_waterfall_mat.emission_enabled = true
	_waterfall_mat.emission = Color(0.42, 0.78, 0.88)
	_waterfall_mat.emission_energy_multiplier = 0.55
	_waterfall_mat.roughness = 0.12

	for i in range(3):
		var sheet := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(3.8 - float(i) * 0.6, 27.0, 0.45)
		sm.material = _waterfall_mat
		sheet.mesh = sm
		sheet.position = Vector3((float(i) - 1.0) * 4.4, 13.0, 0.0)
		root.add_child(sheet)

	var pool := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 9.0; pm.bottom_radius = 9.5; pm.height = 0.5; pm.radial_segments = 18
	pm.material = _waterfall_mat
	pool.mesh = pm
	pool.position = Vector3(0.0, 0.2, -3.5)
	root.add_child(pool)

	var mist := GPUParticles3D.new()
	mist.amount = 140
	mist.lifetime = 1.4
	mist.position = Vector3(0.0, 1.5, -1.8)
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(6.0, 1.2, 1.6)
	proc.direction = Vector3(0.0, 1.0, -0.4)
	proc.spread = 38.0
	proc.initial_velocity_min = 3.5
	proc.initial_velocity_max = 7.5
	proc.gravity = Vector3(0.0, -6.5, 0.0)
	mist.process_material = proc

	var puff := SphereMesh.new()
	puff.radius = 0.45; puff.height = 0.9; puff.radial_segments = 6; puff.rings = 4
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.92, 0.97, 1.0, 0.42)
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = pmat
	mist.draw_pass_1 = puff
	root.add_child(mist)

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
	var white_line := Color(0.94, 0.94, 0.90)
	var yellow_dash := Color(0.98, 0.78, 0.16)

	for y in range(h):
		for x in range(w):
			# Darken asphalt cleanly so road contrasts richly against emerald Yemen hills!
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * 0.46, c.g * 0.47, c.b * 0.49, 1.0))
		# Crisp white shoulder edge lines
		for x in range(16, 28):
			img.set_pixel(x, y, white_line)
		for x in range(w - 28, w - 16):
			img.set_pixel(x, y, white_line)
		# Bright golden dashed centerline
		if (y % 256) < 128:
			for x in range(w / 2 - 6, w / 2 + 6):
				img.set_pixel(x, y, yellow_dash)

	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_yemeni_villages_and_signs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 139685

	var basalt_mat := StandardMaterial3D.new()
	basalt_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
	basalt_mat.albedo_color = Color(0.36, 0.33, 0.30)
	basalt_mat.roughness = 0.88
	basalt_mat.uv1_triplanar = true
	basalt_mat.uv1_scale = Vector3(0.22, 0.22, 0.22)

	var limestone_mat := StandardMaterial3D.new()
	limestone_mat.albedo_color = Color(0.86, 0.81, 0.72)
	limestone_mat.roughness = 0.82

	var white_plaster_mat := StandardMaterial3D.new()
	white_plaster_mat.albedo_color = Color(0.95, 0.95, 0.92)
	white_plaster_mat.roughness = 0.74

	var house_positions: Array[Transform3D] = []
	var house_top_positions: Array[Transform3D] = []
	var minaret_positions: Array[Transform3D] = []

	for i in range(18, road_points.size() - 12, 36):
		var rp := road_points[i]
		var right := road_tangents[i].cross(Vector3.UP).normalized()
		var side := -1.0 if (i / 36) % 2 == 0 else 1.0
		var village_center := rp + right * (side * rng.randf_range(38.0, 82.0))

		var num_houses := rng.randi_range(6, 10)
		for _h_i in range(num_houses):
			var hx := village_center.x + rng.randf_range(-34.0, 34.0)
			var hz := village_center.z + rng.randf_range(-34.0, 34.0)
			if _distance_to_road_2d(hx, hz) < 20.0:
				continue
			var hy := sample_terrain_height(hx, hz)
			var floors := rng.randf_range(1.1, 2.4)
			var w_scale := rng.randf_range(0.92, 1.45)
			var yaw := rng.randf_range(0.0, TAU)
			var b := Basis(Vector3.UP, yaw).scaled(Vector3(w_scale, floors, w_scale))
			house_positions.append(Transform3D(b, Vector3(hx, hy - 1.5, hz)))

			var top_b := Basis(Vector3.UP, yaw).scaled(Vector3(w_scale * 1.03, 1.0, w_scale * 1.03))
			house_top_positions.append(Transform3D(top_b, Vector3(hx, hy - 1.5 + floors * 5.2, hz)))

		var mx := village_center.x + rng.randf_range(-12.0, 12.0)
		var mz := village_center.z + rng.randf_range(-12.0, 12.0)
		if _distance_to_road_2d(mx, mz) >= 20.0:
			var my := sample_terrain_height(mx, mz)
			minaret_positions.append(Transform3D(Basis.IDENTITY, Vector3(mx, my - 1.2, mz)))

	var box_body := BoxMesh.new()
	box_body.size = Vector3(6.4, 5.4, 6.4)
	box_body.material = basalt_mat
	_add_multimesh("YemeniHouseBodies", box_body, house_positions, Vector3(0, 2.7, 0))

	var box_top := BoxMesh.new()
	box_top.size = Vector3(6.6, 2.2, 6.6)
	box_top.material = limestone_mat
	_add_multimesh("YemeniHouseTops", box_top, house_top_positions, Vector3(0, 1.1, 0))

	var min_mesh := CylinderMesh.new()
	min_mesh.top_radius = 0.85; min_mesh.bottom_radius = 1.25; min_mesh.height = 14.5; min_mesh.radial_segments = 10
	min_mesh.material = white_plaster_mat
	_add_multimesh("YemeniMinarets", min_mesh, minaret_positions, Vector3(0, 7.25, 0))

	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var sign_board_mat := StandardMaterial3D.new()
	sign_board_mat.albedo_color = Color(0.06, 0.34, 0.20)
	sign_board_mat.roughness = 0.42

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.76, 0.78, 0.82)
	post_mat.metallic = 0.75
	post_mat.roughness = 0.32

	var sign_entries: Array[Array] = [
		[get_landmark_index("ibb") + 2, "إب ← خط بعدان\nدلال 34 كم"],
		[get_landmark_index("naqeel"), "نقيل بعدان\n2,650 م • استخدم 4L"],
		[get_landmark_index("hisan"), "حيسان • بعدان\nالضوج ← شوط الفرس"],
		[maxi(0, get_landmark_index("dawj") - 12), "شلال الضوج • سارات\nشوط الفرس 3.5 كم ← دلال"],
		[get_landmark_index("dawj") + 1, "شلال الضوج\nعزلة دلال • بعدان"],
		[get_landmark_index("shawt"), "شوط الفرس • قرية الرصد\nدلال 2.6 كم"],
		[get_landmark_index("dalal"), "أهلاً بكم في دلال\nمديرية بعدان • إب"],
	]

	for entry in sign_entries:
		var idx: int = clampi(int(entry[0]), 0, road_points.size() - 1)
		var label_text: String = entry[1]
		var rp := road_points[idx]
		var fwd := road_tangents[idx]
		var right := fwd.cross(Vector3.UP).normalized()
		var pos := rp + right * (ROAD_HALF_WIDTH + 1.8)

		var sign_root := Node3D.new()
		sign_root.position = pos
		sign_root.look_at(pos - fwd, Vector3.UP)
		add_child(sign_root)

		var post := MeshInstance3D.new()
		var p_cyl := CylinderMesh.new()
		p_cyl.top_radius = 0.08; p_cyl.bottom_radius = 0.08; p_cyl.height = 3.8; p_cyl.material = post_mat
		post.mesh = p_cyl; post.position = Vector3(0, 1.9, 0)
		sign_root.add_child(post)

		var board := MeshInstance3D.new()
		var b_box := BoxMesh.new()
		b_box.size = Vector3(3.9, 1.60, 0.12); b_box.material = sign_board_mat
		board.mesh = b_box; board.position = Vector3(0, 3.35, 0)
		sign_root.add_child(board)

		var lbl := Label3D.new()
		lbl.text = label_text
		lbl.font = sign_font
		lbl.font_size = 54
		lbl.pixel_size = 0.0085
		lbl.modulate = Color(1.0, 0.99, 0.95)
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.03, 0.14, 0.09)
		lbl.position = Vector3(0, 3.35, 0.08)
		sign_root.add_child(lbl)

func _build_nature_multimeshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 443220

	var acacia_xf: Array[Transform3D] = []
	var oak_xf: Array[Transform3D] = []
	var pine_xf: Array[Transform3D] = []
	var boulder_xf: Array[Transform3D] = []

	for i in range(0, road_points.size(), 3):
		var rp := road_points[i]
		var right := road_tangents[i].cross(Vector3.UP).normalized()
		for _t in range(5):
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var dist := rng.randf_range(12.0, 125.0)
			var tx := rp.x + right.x * side * dist + rng.randf_range(-16.0, 16.0)
			var tz := rp.z + right.z * side * dist + rng.randf_range(-16.0, 16.0)
			if _distance_to_road_2d(tx, tz) < 11.0:
				continue
			var ty := sample_terrain_height(tx, tz)
			# Real full-size Yemen trees (height 6m to 13m — never tiny toothpicks!)
			var s := rng.randf_range(3.6, 6.8)
			var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.9, 1.25), s))
			var xf := Transform3D(b, Vector3(tx, ty - 0.5, tz))
			var pick := rng.randi() % 3
			if pick == 0:
				acacia_xf.append(xf)
			elif pick == 1:
				oak_xf.append(xf)
			else:
				pine_xf.append(xf)

		if i % 6 == 0:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var bx := rp.x + right.x * side * rng.randf_range(12.0, 62.0)
			var bz := rp.z + right.z * side * rng.randf_range(12.0, 62.0)
			if _distance_to_road_2d(bx, bz) >= 10.5:
				var by := sample_terrain_height(bx, bz)
				var bs := rng.randf_range(1.6, 3.8)
				var bb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(bs, bs * 0.72, bs))
				boulder_xf.append(Transform3D(bb, Vector3(bx, by - bs * 0.35, bz)))

	# Preserve original multi-surface materials (brown wood bark + lush emerald foliage!)
	var acacia_mesh := _extract_glb_mesh_preserve_mats("res://assets/models/trees/yemen_acacia.glb")
	if acacia_mesh != null:
		_add_multimesh("YemenAcaciaTrees", acacia_mesh, acacia_xf, Vector3.ZERO)

	var oak_mesh := _extract_glb_mesh_preserve_mats("res://assets/models/trees/ibb_oak.glb")
	if oak_mesh != null:
		_add_multimesh("IbbOakTrees", oak_mesh, oak_xf, Vector3.ZERO)

	var pine_mesh := _extract_glb_mesh_preserve_mats("res://assets/models/trees/ibb_pine.glb")
	if pine_mesh != null:
		_add_multimesh("IbbPineTrees", pine_mesh, pine_xf, Vector3.ZERO)

	var rock_mesh := _extract_glb_mesh_tinted("res://assets/models/alpine_boulder.glb", Color(0.42, 0.40, 0.38))
	if rock_mesh != null:
		_add_multimesh("IbbBasaltBoulders", rock_mesh, boulder_xf, Vector3.ZERO)

func _extract_glb_mesh_preserve_mats(path: String) -> Mesh:
	var packed = load(path)
	if packed is PackedScene:
		var inst: Node = packed.instantiate()
		var found: Mesh = _find_first_mesh(inst)
		inst.queue_free()
		if found != null:
			return found.duplicate() as Mesh
	return null

func _extract_glb_mesh_tinted(path: String, tint: Color) -> Mesh:
	var packed = load(path)
	if packed is PackedScene:
		var inst: Node = packed.instantiate()
		var found: Mesh = _find_first_mesh(inst)
		inst.queue_free()
		if found != null:
			var dup := found.duplicate() as Mesh
			var mat := StandardMaterial3D.new()
			mat.albedo_color = tint
			mat.roughness = 0.90
			for s in range(dup.get_surface_count()):
				dup.surface_set_material(s, mat)
			return dup
	return null

func _find_first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and node.mesh != null:
		return node.mesh
	for c in node.get_children():
		var m := _find_first_mesh(c)
		if m != null:
			return m
	return null

func _add_multimesh(node_name: String, mesh: Mesh, transforms: Array[Transform3D], local_offset: Vector3) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		var t := transforms[i]
		t.origin += t.basis * local_offset
		mm.set_instance_transform(i, t)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	add_child(mmi)

func _build_rain_system() -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "IbbRain"
	rain_particles.amount = 440
	rain_particles.lifetime = 0.75
	rain_particles.emitting = false
	rain_particles.visibility_aabb = AABB(Vector3(-42, -26, -42), Vector3(84, 52, 84))

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(24.0, 1.0, 24.0)
	proc.direction = Vector3(-0.15, -1.0, 0.0)
	proc.spread = 4.0
	proc.initial_velocity_min = 24.0
	proc.initial_velocity_max = 30.0
	proc.gravity = Vector3(0, -10.0, 0)
	rain_particles.process_material = proc

	var streak := BoxMesh.new()
	streak.size = Vector3(0.025, 0.85, 0.025)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.84, 0.90, 0.96, 0.48)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = rmat
	rain_particles.draw_pass_1 = streak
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
		0: # صباح إب (Rich clear alpine blue sky — balanced, NEVER white-out!)
			_target_sun_energy = 1.24
			_target_sun_color = Color(1.0, 0.95, 0.86)
			_target_sun_pitch = -44.0
			_target_ambient_energy = 0.44
			_target_sky_top = Color(0.14, 0.42, 0.78)
			_target_sky_horizon = Color(0.64, 0.82, 0.94)
			_target_fog_color = Color(0.64, 0.78, 0.88)
		1: # غروب ذهبي (Warm Yemen sunset over Ibb ridges)
			_target_sun_energy = 1.15
			_target_sun_color = Color(1.0, 0.62, 0.34)
			_target_sun_pitch = -13.0
			_target_ambient_energy = 0.34
			_target_sky_top = Color(0.18, 0.24, 0.48)
			_target_sky_horizon = Color(0.94, 0.56, 0.32)
			_target_fog_color = Color(0.82, 0.54, 0.38)
		_: # ليل (Cool starlit mountain night)
			_target_sun_energy = 0.22
			_target_sun_color = Color(0.54, 0.66, 0.92)
			_target_sun_pitch = -58.0
			_target_ambient_energy = 0.16
			_target_sky_top = Color(0.02, 0.04, 0.10)
			_target_sky_horizon = Color(0.08, 0.12, 0.22)
			_target_fog_color = Color(0.06, 0.09, 0.16)

	match weather_mode:
		0:
			_target_wetness = 0.0
			_target_fog_density = 0.00028 if time_mode != 2 else 0.0008
			if rain_particles: rain_particles.emitting = false
		1:
			_target_wetness = 0.35
			_target_fog_density = 0.0036
			_target_sun_energy *= 0.62
			if time_mode != 2:
				_target_fog_color = _target_fog_color.lerp(Color(0.76, 0.80, 0.84), 0.65)
			if rain_particles: rain_particles.emitting = false
		_:
			_target_wetness = 0.96
			_target_fog_density = 0.0028
			_target_sun_energy *= 0.48
			if time_mode != 2:
				_target_fog_color = _target_fog_color.lerp(Color(0.48, 0.56, 0.64), 0.72)
			if rain_particles: rain_particles.emitting = true

func get_current_wetness() -> float:
	return _current_wetness

func get_waterfall_proximity(pos: Vector3) -> float:
	if waterfall_pos == Vector3.ZERO:
		return 0.0
	var d := pos.distance_to(waterfall_pos)
	return clampf(1.0 - d / 160.0, 0.0, 1.0)

func update_atmosphere(dt: float, player_pos: Vector3) -> void:
	_elapsed += dt
	var alpha := 1.0 - exp(-2.6 * dt)
	_current_wetness = lerpf(_current_wetness, _target_wetness, alpha)

	if terrain_shader_mat:
		terrain_shader_mat.set_shader_parameter("wetness", _current_wetness)
	if road_mat:
		road_mat.roughness = lerpf(0.84, 0.20, _current_wetness)
	if _waterfall_mat:
		_waterfall_mat.emission_energy_multiplier = 0.50 + 0.16 * sin(_elapsed * 5.2)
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

func _distance_to_road_2d(wx: float, wz: float) -> float:
	var best_d2 := 1e12
	for i in range(0, road_points.size(), 4):
		var rp := road_points[i]
		var dx := wx - rp.x
		var dz := wz - rp.z
		var d2 := dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
	return sqrt(best_d2)

func find_nearest_road_index(pos: Vector3) -> int:
	var best_idx := 0
	var best_d2 := 1e12
	for i in range(road_points.size()):
		var rp := road_points[i]
		var dx := pos.x - rp.x
		var dz := pos.z - rp.z
		var d2 := dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	return best_idx

func get_landmark_index(lm_id: String) -> int:
	for lm in landmarks:
		if str(lm.get("id", "")) == lm_id:
			return int(lm.get("index", 0))
	return 0

func get_current_zone_name(road_idx: int) -> String:
	var best_name := "طريق إب ← بعدان"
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
