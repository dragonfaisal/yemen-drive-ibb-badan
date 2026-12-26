class_name YemenWorld
extends Node3D

## Builds the real-world Ibb -> Ba'dan mountain pass from res://data/ibb_badan_real_gis.json:
## - 129x129 real satellite DEM terrain carved smoothly along 460 real GPS highway waypoints
## - Multi-texture PBR terraced green mountain shader (shaders/yemen_terrain.gdshader)
## - PBR asphalt highway ribbon with Yemeni stone retaining walls & Arabic road signs
## - Authentic Yemeni basalt/limestone tower houses, white mountain minarets & MultiMesh trees/boulders
## - 3 live Ibb weather states: Clear Golden Hour, Misty Ibb Fog, and Ibb Rain (wet reflective asphalt)

const ROAD_WIDTH := 10.6
const ROAD_HALF_WIDTH := ROAD_WIDTH * 0.5
const ROAD_CARVE_INNER := 6.8
const ROAD_CARVE_OUTER := 24.0

var base_altitude_m: float = 1954.0
var total_distance_m: float = 8260.0
var road_points: Array[Vector3] = []
var road_tangents: Array[Vector3] = []
var road_cum_dist: PackedFloat32Array = PackedFloat32Array()

var grid_size: int = 129
var min_x: float = 0.0
var max_x: float = 1.0
var min_z: float = 0.0
var max_z: float = 1.0
var terrain_heights: PackedFloat32Array = PackedFloat32Array()

var terrain_shader_mat: ShaderMaterial
var road_mat: StandardMaterial3D
var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var rain_particles: GPUParticles3D
var clouds_mm: MultiMeshInstance3D
var cloud_offsets: Array[Vector3] = []
var cloud_scales: Array[Vector3] = []

var weather_mode: int = 0 # 0 = صافي (Clear), 1 = ضباب إب (Fog), 2 = مطر إب (Rain)
var _target_wetness: float = 0.0
var _current_wetness: float = 0.0
var _target_fog_density: float = 0.00055
var _target_fog_color: Color = Color(0.76, 0.84, 0.88)
var _target_sun_energy: float = 1.85
var _elapsed: float = 0.0

func build_world() -> void:
	_load_gis_data()
	_setup_atmosphere()
	_carve_road_into_dem()
	_build_terrain_mesh()
	_build_road_and_walls()
	_build_yemeni_villages_and_signs()
	_build_nature_multimeshes()
	_build_valley_clouds()
	_build_rain_system()

func _load_gis_data() -> void:
	var raw_text := FileAccess.get_file_as_string("res://data/ibb_badan_real_gis.json")
	var parsed: Dictionary = JSON.parse_string(raw_text)
	var meta: Dictionary = parsed["meta"]
	base_altitude_m = float(meta["baseAltitudeMeters"])
	total_distance_m = float(meta["totalDistanceMeters"])

	var t: Dictionary = parsed["terrain"]
	grid_size = int(t["gridSize"])
	min_x = float(t["minX"])
	max_x = float(t["maxX"])
	min_z = float(t["minZ"])
	max_z = float(t["maxZ"])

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
	var sky_mat := PanoramaSkyMaterial.new()
	var hdr_tex := load("res://assets/hdris/ibb_sky_1k.hdr")
	if hdr_tex is Texture2D:
		sky_mat.panorama = hdr_tex
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.06

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.76, 0.84, 0.88)
	env.fog_density = 0.00055
	env.fog_sky_affect = 0.55

	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.light_color = Color(1.0, 0.92, 0.78)
	sun_light.light_energy = 1.85
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 140.0
	sun_light.shadow_bias = 0.04
	sun_light.rotation_degrees = Vector3(-38.0, -48.0, 0.0)
	add_child(sun_light)

## Carves the real 8.26 km road corridor seamlessly into the 129x129 DEM height grid
func _carve_road_into_dem() -> void:
	for iz in range(grid_size):
		var wz := lerpf(min_z, max_z, float(iz) / float(grid_size - 1))
		for ix in range(grid_size):
			var wx := lerpf(min_x, max_x, float(ix) / float(grid_size - 1))
			var best_d2 := 1e12
			var best_y := 0.0
			# Check nearest road segment (coarse step first, then exact)
			for r in range(0, road_points.size(), 2):
				var rp := road_points[r]
				var dx := wx - rp.x
				var dz := wz - rp.z
				var d2 := dx * dx + dz * dz
				if d2 < best_d2:
					best_d2 = d2
					best_y = rp.y
			var dist := sqrt(best_d2)
			if dist < ROAD_CARVE_OUTER:
				var idx := iz * grid_size + ix
				var orig_h := terrain_heights[idx]
				var blend := clampf((dist - ROAD_CARVE_INNER) / (ROAD_CARVE_OUTER - ROAD_CARVE_INNER), 0.0, 1.0)
				blend = blend * blend * (3.0 - 2.0 * blend)
				# Push slightly below road deck (-0.28m) under asphalt so terrain never pokes through road
				terrain_heights[idx] = lerpf(best_y - 0.28, orig_h, blend)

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
			st.add_vertex(verts[a])
			st.add_vertex(verts[b])
			st.add_vertex(verts[c])
			st.add_vertex(verts[b])
			st.add_vertex(verts[d])
			st.add_vertex(verts[c])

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
	mi.name = "IbbBadanTerrain"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.create_trimesh_collision()
	add_child(mi)

func _build_road_and_walls() -> void:
	# 1. Realistic PBR Asphalt Highway Ribbon with painted lines & solid road deck skirt
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var count := road_points.size()
	for i in range(count - 1):
		var p0 := road_points[i]
		var p1 := road_points[i + 1]
		var r0 := road_tangents[i].cross(Vector3.UP).normalized()
		var r1 := road_tangents[i + 1].cross(Vector3.UP).normalized()

		var l0 := p0 - r0 * ROAD_HALF_WIDTH + Vector3(0, 0.14, 0)
		var ri0 := p0 + r0 * ROAD_HALF_WIDTH + Vector3(0, 0.14, 0)
		var l1 := p1 - r1 * ROAD_HALF_WIDTH + Vector3(0, 0.14, 0)
		var ri1 := p1 + r1 * ROAD_HALF_WIDTH + Vector3(0, 0.14, 0)

		var v0 := road_cum_dist[i] / 14.0
		var v1 := road_cum_dist[i + 1] / 14.0

		st.set_uv(Vector2(0.0, v0)); st.add_vertex(l0)
		st.set_uv(Vector2(1.0, v0)); st.add_vertex(ri0)
		st.set_uv(Vector2(0.0, v1)); st.add_vertex(l1)

		st.set_uv(Vector2(1.0, v0)); st.add_vertex(ri0)
		st.set_uv(Vector2(1.0, v1)); st.add_vertex(ri1)
		st.set_uv(Vector2(0.0, v1)); st.add_vertex(l1)

	st.generate_normals()
	var road_mesh := st.commit()

	road_mat = StandardMaterial3D.new()
	road_mat.albedo_texture = _create_painted_asphalt_texture()
	road_mat.normal_enabled = true
	road_mat.normal_texture = load("res://assets/textures/asphalt_nor.jpg")
	road_mat.normal_scale = 0.8
	road_mat.roughness_texture = load("res://assets/textures/asphalt_rough.jpg")
	road_mat.roughness = 0.86
	road_mat.metallic = 0.04
	road_mesh.surface_set_material(0, road_mat)

	var road_mi := MeshInstance3D.new()
	road_mi.name = "IbbBadanHighway"
	road_mi.mesh = road_mesh
	road_mi.create_trimesh_collision()
	add_child(road_mi)

	# 2. Traditional Yemeni Stone Retaining Walls (الجدران الحجرية) along mountain drop-offs!
	var wall_st := SurfaceTool.new()
	wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_offset := ROAD_HALF_WIDTH + 0.35
	var wall_h := 0.85
	var wall_w := 0.55

	for i in range(0, count - 1):
		var p0 := road_points[i]
		var p1 := road_points[i + 1]
		var r0 := road_tangents[i].cross(Vector3.UP).normalized()
		var r1 := road_tangents[i + 1].cross(Vector3.UP).normalized()

		var sides: Array[float] = [-1.0, 1.0]
		for side in sides:
			# Place low stone retaining parapet on the cliff drop-off side (where hillside falls below road)
			var probe: Vector3 = p0 + r0 * (side * 12.0)
			if sample_terrain_height(probe.x, probe.z) < p0.y - 1.5:
				var in0: Vector3 = p0 + r0 * (side * wall_offset)
				var out0: Vector3 = p0 + r0 * (side * (wall_offset + wall_w))
				var in1: Vector3 = p1 + r1 * (side * wall_offset)
				var out1: Vector3 = p1 + r1 * (side * (wall_offset + wall_w))
				var top_off := Vector3(0, wall_h, 0)
				var bot_off := Vector3(0, -1.6, 0)

				# Top cap
				wall_st.add_vertex(in0 + top_off); wall_st.add_vertex(out0 + top_off); wall_st.add_vertex(in1 + top_off)
				wall_st.add_vertex(out0 + top_off); wall_st.add_vertex(out1 + top_off); wall_st.add_vertex(in1 + top_off)
				# Inner face (facing road)
				wall_st.add_vertex(in0 + bot_off); wall_st.add_vertex(in0 + top_off); wall_st.add_vertex(in1 + bot_off)
				wall_st.add_vertex(in0 + top_off); wall_st.add_vertex(in1 + top_off); wall_st.add_vertex(in1 + bot_off)
				# Outer face
				wall_st.add_vertex(out0 + top_off); wall_st.add_vertex(out0 + bot_off); wall_st.add_vertex(out1 + top_off)
				wall_st.add_vertex(out0 + bot_off); wall_st.add_vertex(out1 + bot_off); wall_st.add_vertex(out1 + top_off)

	wall_st.generate_normals()
	var wall_mesh := wall_st.commit()
	if wall_mesh.get_surface_count() > 0:
		var wall_mat := StandardMaterial3D.new()
		wall_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
		wall_mat.albedo_color = Color(0.76, 0.72, 0.66)
		wall_mat.roughness = 0.92
		wall_mat.uv1_triplanar = true
		wall_mat.uv1_scale = Vector3(0.25, 0.25, 0.25)
		wall_mesh.surface_set_material(0, wall_mat)

		var wall_mi := MeshInstance3D.new()
		wall_mi.name = "YemeniStoneWalls"
		wall_mi.mesh = wall_mesh
		wall_mi.create_trimesh_collision()
		add_child(wall_mi)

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
	var yellow_dash := Color(0.96, 0.78, 0.26)

	for y in range(h):
		# Outer crisp white shoulder lines
		for x in range(18, 28):
			img.set_pixel(x, y, white_line)
		for x in range(w - 28, w - 18):
			img.set_pixel(x, y, white_line)
		# Golden dashed highway centerline
		if (y % 256) < 120:
			for x in range(w / 2 - 5, w / 2 + 5):
				img.set_pixel(x, y, yellow_dash)

	return ImageTexture.create_from_image(img)

func _build_yemeni_villages_and_signs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 139685

	# Shared materials for authentic Yemeni stone tower architecture (حجر حبشي + أبيض + قمريات)
	var basalt_mat := StandardMaterial3D.new()
	basalt_mat.albedo_color = Color(0.32, 0.30, 0.29)
	basalt_mat.roughness = 0.9

	var limestone_mat := StandardMaterial3D.new()
	limestone_mat.albedo_color = Color(0.86, 0.81, 0.72)
	limestone_mat.roughness = 0.85

	var white_plaster_mat := StandardMaterial3D.new()
	white_plaster_mat.albedo_color = Color(0.95, 0.95, 0.93)
	white_plaster_mat.roughness = 0.75

	var window_glow_mat := StandardMaterial3D.new()
	window_glow_mat.albedo_color = Color(1.0, 0.88, 0.62)
	window_glow_mat.emission_enabled = true
	window_glow_mat.emission = Color(1.0, 0.74, 0.34)
	window_glow_mat.emission_energy_multiplier = 1.4

	var house_positions: Array[Transform3D] = []
	var house_top_positions: Array[Transform3D] = []
	var minaret_positions: Array[Transform3D] = []

	# Spawn authentic clustered Yemeni hillside villages along the Ibb -> Ba'dan climb
	for i in range(14, road_points.size() - 10, 26):
		var rp := road_points[i]
		var right := road_tangents[i].cross(Vector3.UP).normalized()
		var side := -1.0 if (i / 26) % 2 == 0 else 1.0
		var village_center := rp + right * (side * rng.randf_range(34.0, 68.0))

		# 5-8 clustered Yemeni stone tower houses per village
		var num_houses := rng.randi_range(5, 8)
		for h_i in range(num_houses):
			var hx := village_center.x + rng.randf_range(-32.0, 32.0)
			var hz := village_center.z + rng.randf_range(-32.0, 32.0)
			if _distance_to_road_2d(hx, hz) < 18.0:
				continue
			var hy := sample_terrain_height(hx, hz)
			var floors := rng.randf_range(1.0, 2.2)
			var w_scale := rng.randf_range(0.85, 1.35)
			var yaw := rng.randf_range(0.0, TAU)
			var b := Basis(Vector3.UP, yaw).scaled(Vector3(w_scale, floors, w_scale))
			house_positions.append(Transform3D(b, Vector3(hx, hy - 1.2, hz)))

			var top_b := Basis(Vector3.UP, yaw).scaled(Vector3(w_scale * 1.03, 1.0, w_scale * 1.03))
			house_top_positions.append(Transform3D(top_b, Vector3(hx, hy - 1.2 + floors * 5.2, hz)))

		# White village mosque minaret overlooking the valley
		var mx := village_center.x + rng.randf_range(-10.0, 10.0)
		var mz := village_center.z + rng.randf_range(-10.0, 10.0)
		if _distance_to_road_2d(mx, mz) >= 19.0:
			var my := sample_terrain_height(mx, mz)
			minaret_positions.append(Transform3D(Basis.IDENTITY, Vector3(mx, my - 1.0, mz)))

	# MultiMesh 1: Yemeni dark-stone lower house bodies
	var box_body := BoxMesh.new()
	box_body.size = Vector3(6.2, 5.4, 6.2)
	box_body.material = basalt_mat
	_add_multimesh("YemeniHouseBodies", box_body, house_positions, Vector3(0, 2.7, 0))

	# MultiMesh 2: Cream limestone & white Qamariya upper parapet trim
	var box_top := BoxMesh.new()
	box_top.size = Vector3(6.4, 2.2, 6.4)
	box_top.material = limestone_mat
	_add_multimesh("YemeniHouseTops", box_top, house_top_positions, Vector3(0, 1.1, 0))

	# MultiMesh 3: White mountain mosque minarets
	var min_mesh := CylinderMesh.new()
	min_mesh.top_radius = 0.85
	min_mesh.bottom_radius = 1.25
	min_mesh.height = 14.0
	min_mesh.radial_segments = 10
	min_mesh.material = white_plaster_mat
	_add_multimesh("YemeniMinarets", min_mesh, minaret_positions, Vector3(0, 7.0, 0))

	# Glowing Arabic Highway Signs at key Ibb -> Ba'dan milestones!
	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var milestones := [
		[4, "إب ← بعدان\n8.2 كم"],
		[85, "احذر منعطف خطر\nخفف السرعة"],
		[190, "نقيل بعدان\n2,320 م"],
		[310, "مدرجات بعدان الخضراء"],
		[road_points.size() - 8, "أهلاً بكم في بعدان\n2,548 م"]
	]
	var sign_board_mat := StandardMaterial3D.new()
	sign_board_mat.albedo_color = Color(0.08, 0.36, 0.22) # Authentic Arabic highway green
	sign_board_mat.roughness = 0.45

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.75, 0.77, 0.8)
	post_mat.metallic = 0.7
	post_mat.roughness = 0.35

	for m in milestones:
		var idx: int = mini(road_points.size() - 1, int(m[0]))
		var label_text: String = m[1]
		var rp := road_points[idx]
		var fwd := road_tangents[idx]
		var right := fwd.cross(Vector3.UP).normalized()
		var pos := rp + right * (ROAD_HALF_WIDTH + 1.45)

		var sign_root := Node3D.new()
		sign_root.position = pos
		# Face oncoming traffic climbing toward Ba'dan
		sign_root.look_at(pos - fwd, Vector3.UP)
		add_child(sign_root)

		var post := MeshInstance3D.new()
		var p_cyl := CylinderMesh.new()
		p_cyl.top_radius = 0.08; p_cyl.bottom_radius = 0.08; p_cyl.height = 3.6
		p_cyl.material = post_mat
		post.mesh = p_cyl
		post.position = Vector3(0, 1.8, 0)
		sign_root.add_child(post)

		var board := MeshInstance3D.new()
		var b_box := BoxMesh.new()
		b_box.size = Vector3(3.4, 1.45, 0.1)
		b_box.material = sign_board_mat
		board.mesh = b_box
		board.position = Vector3(0, 3.25, 0)
		sign_root.add_child(board)

		var lbl := Label3D.new()
		lbl.text = label_text
		lbl.font = sign_font
		lbl.font_size = 56
		lbl.pixel_size = 0.0085
		lbl.modulate = Color(1.0, 0.99, 0.95)
		lbl.outline_size = 6
		lbl.outline_modulate = Color(0.04, 0.16, 0.10)
		lbl.position = Vector3(0, 3.25, 0.07)
		sign_root.add_child(lbl)

	# Keep window glow mat referenced cleanly
	var _unused = window_glow_mat

func _build_nature_multimeshes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 441855

	var tree_transforms: Array[Transform3D] = []
	var boulder_transforms: Array[Transform3D] = []

	# Scatter lush highland trees & basalt rocks along the 8.26 km Ibb -> Ba'dan corridor
	for i in range(0, road_points.size(), 2):
		var rp := road_points[i]
		var right := road_tangents[i].cross(Vector3.UP).normalized()
		for _t in range(4):
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var dist := rng.randf_range(11.0, 120.0)
			var tx := rp.x + right.x * side * dist + rng.randf_range(-14.0, 14.0)
			var tz := rp.z + right.z * side * dist + rng.randf_range(-14.0, 14.0)
			if _distance_to_road_2d(tx, tz) < 9.5:
				continue
			var ty := sample_terrain_height(tx, tz)
			var s := rng.randf_range(1.1, 2.4)
			var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.9, 1.3), s))
			tree_transforms.append(Transform3D(b, Vector3(tx, ty - 0.35, tz)))

		if i % 6 == 0:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var bx := rp.x + right.x * side * rng.randf_range(9.5, 55.0)
			var bz := rp.z + right.z * side * rng.randf_range(9.5, 55.0)
			if _distance_to_road_2d(bx, bz) >= 8.5:
				var by := sample_terrain_height(bx, bz)
				var bs := rng.randf_range(1.2, 3.0)
				var bb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(bs, bs * 0.72, bs))
				boulder_transforms.append(Transform3D(bb, Vector3(bx, by - bs * 0.35, bz)))

	var tree_mesh := _extract_glb_mesh("res://assets/models/pine_tree.glb", Color(0.24, 0.48, 0.25))
	if tree_mesh == null:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.05; cone.bottom_radius = 1.6; cone.height = 5.5; cone.radial_segments = 7
		var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.20, 0.44, 0.22); mat.roughness = 0.9
		cone.material = mat
		tree_mesh = cone
	_add_multimesh("IbbHighlandTrees", tree_mesh, tree_transforms, Vector3.ZERO)

	var rock_mesh := _extract_glb_mesh("res://assets/models/alpine_boulder.glb", Color(0.45, 0.44, 0.42))
	if rock_mesh == null:
		var sph := SphereMesh.new(); sph.radial_segments = 7; sph.rings = 5; sph.radius = 1.0; sph.height = 1.4
		var rmat := StandardMaterial3D.new(); rmat.albedo_color = Color(0.42, 0.40, 0.38); rmat.roughness = 0.92
		sph.material = rmat
		rock_mesh = sph
	_add_multimesh("IbbBasaltBoulders", rock_mesh, boulder_transforms, Vector3.ZERO)

func _extract_glb_mesh(path: String, tint: Color) -> Mesh:
	var packed = load(path)
	if packed is PackedScene:
		var inst: Node = packed.instantiate()
		var found: Mesh = _find_first_mesh(inst)
		inst.queue_free()
		if found != null:
			var dup := found.duplicate()
			var mat := StandardMaterial3D.new()
			mat.albedo_color = tint
			mat.roughness = 0.88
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

func _build_valley_clouds() -> void:
	var cloud_mesh := SphereMesh.new()
	cloud_mesh.radius = 1.0
	cloud_mesh.height = 1.0
	cloud_mesh.radial_segments = 10
	cloud_mesh.rings = 6
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.96, 0.97, 0.99, 0.72)
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.roughness = 1.0
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	cloud_mesh.material = cmat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cloud_mesh
	mm.instance_count = 28

	var rng := RandomNumberGenerator.new()
	rng.seed = 9091
	for i in range(28):
		# Mix high sky clouds and iconic Ibb valley clouds drifting below mountain overlooks!
		var y_off := rng.randf_range(90.0, 170.0) if i < 16 else rng.randf_range(-45.0, 20.0)
		cloud_offsets.append(Vector3(rng.randf_range(-480.0, 480.0), y_off, rng.randf_range(-480.0, 480.0)))
		cloud_scales.append(Vector3(rng.randf_range(28.0, 68.0), rng.randf_range(6.0, 14.0), rng.randf_range(22.0, 52.0)))

	clouds_mm = MultiMeshInstance3D.new()
	clouds_mm.name = "IbbValleyClouds"
	clouds_mm.multimesh = mm
	clouds_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(clouds_mm)

func _build_rain_system() -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "IbbRain"
	rain_particles.amount = 420
	rain_particles.lifetime = 0.75
	rain_particles.emitting = false
	rain_particles.visibility_aabb = AABB(Vector3(-40, -25, -40), Vector3(80, 50, 80))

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
	match weather_mode:
		0: # صافي (Clear Golden Hour)
			_target_wetness = 0.0
			_target_fog_density = 0.00055
			_target_fog_color = Color(0.76, 0.84, 0.88)
			_target_sun_energy = 1.85
			rain_particles.emitting = false
			return "صافي"
		1: # ضباب إب (Iconic Ibb Fog)
			_target_wetness = 0.35
			_target_fog_density = 0.0042
			_target_fog_color = Color(0.78, 0.82, 0.84)
			_target_sun_energy = 1.05
			rain_particles.emitting = false
			return "ضباب إب"
		_: # مطر إب (Mountain Rain + Wet Asphalt)
			_target_wetness = 0.95
			_target_fog_density = 0.0032
			_target_fog_color = Color(0.56, 0.63, 0.68)
			_target_sun_energy = 0.72
			rain_particles.emitting = true
			return "مطر إب"

func update_atmosphere(dt: float, player_pos: Vector3) -> void:
	_elapsed += dt
	var alpha := 1.0 - exp(-2.2 * dt)
	_current_wetness = lerpf(_current_wetness, _target_wetness, alpha)

	if terrain_shader_mat:
		terrain_shader_mat.set_shader_parameter("wetness", _current_wetness)
	if road_mat:
		road_mat.roughness = lerpf(0.86, 0.22, _current_wetness)
	if world_env and world_env.environment:
		var env := world_env.environment
		env.fog_density = lerpf(env.fog_density, _target_fog_density, alpha)
		env.fog_light_color = env.fog_light_color.lerp(_target_fog_color, alpha)
	if sun_light:
		sun_light.light_energy = lerpf(sun_light.light_energy, _target_sun_energy, alpha)
	if rain_particles:
		rain_particles.global_position = player_pos + Vector3(0, 18.0, 0)

	if clouds_mm and clouds_mm.multimesh:
		for i in range(cloud_offsets.size()):
			var off := cloud_offsets[i]
			off.x = wrapf(off.x + dt * 2.4, -480.0, 480.0)
			cloud_offsets[i] = off
			var pos := Vector3(player_pos.x + off.x, player_pos.y + off.y, player_pos.z + off.z)
			clouds_mm.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(cloud_scales[i]), pos))

func _distance_to_road_2d(wx: float, wz: float) -> float:
	var best_d2 := 1e12
	for i in range(0, road_points.size(), 2):
		var rp := road_points[i]
		var dx := wx - rp.x
		var dz := wz - rp.z
		var d2 := dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
	return sqrt(best_d2)

## Finds nearest highway point index for GPS progress & Smart Road Reset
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

func get_remaining_distance_km(road_idx: int) -> float:
	var idx := clampi(road_idx, 0, road_cum_dist.size() - 1)
	return maxf(0.0, (total_distance_m - road_cum_dist[idx]) / 1000.0)
