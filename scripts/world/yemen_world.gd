class_name YemenWorld
extends Node3D

## Yemen Drive v13 — Open-World Ibb -> Jabal Ba'dan (8.91 km Real-Data Simulator)
## - Loads res://data/seg1_almuwassalat_almaydan.json (2,249 Catmull-Rom points, 844 GBA-height-calibrated buildings, 35 Overture+OSM POIs)
## - Real Esri Z15 satellite green farmland & forest masks baked across the full 301x301 (4.7km x 3.5km) mountain terrain
## - Real ~91m drivable side descent road branching off ri=964 down to منتزه شلال إب (المشنة) with animated cascading waterfall & mist
## - 1-DC MultiMesh highland trees (900), mountain shrubs (700), volcanic boulders (320), drifting Ibb clouds (36), and additive light halos
## - Fuel-station save & auto-repair checkpoints (محطة عبدالكريم مارح + محطة بترول جبل بعدان)

const ROAD_HALF_WIDTH := 4.80

var base_altitude_m: float = 1903.0
var total_distance_m: float = 8912.0
var dual_end_index: int = 609
var junction_index: int = 245
var junction_center: Vector3 = Vector3.ZERO
var waterfall_index: int = 964
var license_text: String = "بيانات الخريطة © OpenStreetMap (ODbL) • Overture Maps (CDLA-2.0) • GlobalBuildingAtlas"

var road_points: Array[Vector3] = []
var road_tangents: Array[Vector3] = []
var road_is_dual: PackedByteArray = PackedByteArray()
var road_half_widths: PackedFloat32Array = PackedFloat32Array()
var road_subsegs: PackedByteArray = PackedByteArray()
var road_cum_dist: PackedFloat32Array = PackedFloat32Array()
var waterfall_branch_points: Array[Vector3] = []
var almajd_cross_points: Array[Vector3] = []
var landmarks: Array[Dictionary] = []
var fuel_checkpoints: Array[Dictionary] = []

var grid_size: int = 301
var min_x: float = 0.0
var max_x: float = 1.0
var min_z: float = 0.0
var max_z: float = 1.0
var terrain_heights: PackedFloat32Array = PackedFloat32Array()
var urban_mask: PackedByteArray = PackedByteArray()

var polygon_city: IbbPolygonCity
var terrain_shader_mat: ShaderMaterial
var road_mat: StandardMaterial3D
var dual_road_mat: StandardMaterial3D
var sky_mat: ProceduralSkyMaterial
var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var rain_particles: CPUParticles3D
var _median_bulb_mat: StandardMaterial3D
var _median_halo_mat: StandardMaterial3D
var _waterfall_water_mat: StandardMaterial3D
var _clouds_node: Node3D
var _waterfall_pos: Vector3 = Vector3.ZERO
var _has_waterfall: bool = false
var _last_road_idx: int = 0
var _lamp_pole_xz: Array[Vector2] = []
var _wf_uv_scroll: float = 0.0
var _fuel_cooldowns: Dictionary = {}

static var _shared_glow_tex: Texture2D = null

var weather_mode: int = 0 # 0=صافي, 1=ضباب إب, 2=مطر إب
var time_mode: int = 0    # 0=صباح إب, 1=عصر ذهبي, 2=غروب, 3=ليل
var _target_wetness: float = 0.0
var _current_wetness: float = 0.0
var _target_fog_density: float = 0.00050
var _target_fog_color: Color = Color(0.68, 0.80, 0.90)
var _target_sun_energy: float = 1.24
var _target_sun_color: Color = Color(1.0, 0.94, 0.82)
var _target_sun_pitch: float = -32.0
var _target_sun_yaw: float = -52.0
var _target_ambient_energy: float = 0.44
var _target_sky_energy: float = 0.94
var _target_sky_top: Color = Color(0.11, 0.40, 0.82)
var _target_sky_horizon: Color = Color(0.66, 0.84, 0.96)

static func get_glow_texture() -> Texture2D:
	if _shared_glow_tex != null:
		return _shared_glow_tex
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var a := clampf(1.0 - r, 0.0, 1.0)
			a = a * a * a
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_shared_glow_tex = ImageTexture.create_from_image(img)
	return _shared_glow_tex

func build_world() -> void:
	var raw_text := FileAccess.get_file_as_string("res://data/seg1_almuwassalat_almaydan.json")
	var parsed: Dictionary = JSON.parse_string(raw_text)
	_load_segment1_data(parsed)
	_setup_atmosphere()
	_build_terrain_mesh()
	_build_dual_and_mountain_highway()
	_build_almajd_4way_intersection(parsed.get("almajdBranches", {}))
	_build_ibb_waterfall_and_descent(parsed.get("waterfallAccess", {}))
	_build_outer_hillside_nature()
	_build_mountain_clouds()
	_build_rain_system()

	polygon_city = IbbPolygonCity.new()
	polygon_city.name = "IbbPolygonCity"
	add_child(polygon_city)
	polygon_city.build_segment1(self, parsed)

	_recompute_atmosphere_targets()

func get_road_half_width(idx: int) -> float:
	var ci := clampi(idx, 0, road_half_widths.size() - 1)
	return road_half_widths[ci] if road_half_widths.size() > 0 else ROAD_HALF_WIDTH

func get_median_half_width(idx: int) -> float:
	var ci := clampi(idx, 0, road_subsegs.size() - 1)
	if road_subsegs.size() > 0 and road_subsegs[ci] == 1:
		return 1.32
	return 1.14

func get_right_lane_offset(idx: int) -> float:
	var ci := clampi(idx, 0, road_points.size() - 1)
	if ci <= dual_end_index - 8:
		return get_median_half_width(ci) + 3.25
	if ci >= dual_end_index + 8:
		return 2.25
	var t := float(ci - (dual_end_index - 8)) / 16.0
	t = t * t * (3.0 - 2.0 * t)
	return lerpf(4.39, 2.25, t)

func _load_segment1_data(parsed: Dictionary) -> void:
	var meta: Dictionary = parsed["meta"]
	base_altitude_m = float(meta["baseAltitudeMeters"])
	total_distance_m = float(meta["totalDistanceMeters"])
	dual_end_index = int(meta.get("dualEndIndex", 609))
	junction_index = int(meta.get("junctionIndex", 245))
	waterfall_index = int(meta.get("waterfallIndex", 964))
	var jc: Array = meta.get("junctionCenter", [0.0, 0.0, 0.0])
	junction_center = Vector3(float(jc[0]), float(jc[1]), float(jc[2]))
	license_text = str(meta.get("license", license_text))

	landmarks.clear()
	for cp in parsed.get("checkpoints", []):
		landmarks.append(cp)

	fuel_checkpoints.clear()
	for p in parsed.get("pois", []):
		if bool(p.get("checkpoint_fuel", false)) or str(p.get("kind", "")) == "fuel":
			fuel_checkpoints.append({
				"name": str(p.get("name", "محطة وقود")),
				"pos": Vector3(float(p["x"]), float(p["y"]), float(p["z"])),
				"ri": int(p.get("ri", 0)),
			})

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
	var n := raw_road.size()
	road_points.clear()
	road_tangents.clear()
	road_cum_dist.resize(n)
	road_is_dual.resize(n)
	road_half_widths.resize(n)
	road_subsegs.resize(n)

	var acc := 0.0
	for i in range(n):
		var p: Dictionary = raw_road[i]
		var v := Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
		road_points.append(v)
		road_is_dual[i] = int(p.get("d", 0))
		road_half_widths[i] = float(p.get("w", ROAD_HALF_WIDTH))
		road_subsegs[i] = int(p.get("sg", 4))
		if i > 0:
			acc += v.distance_to(road_points[i - 1])
		road_cum_dist[i] = acc

	total_distance_m = maxf(acc, 1.0)
	for i in range(n):
		var prev_i := maxi(0, i - 1)
		var next_i := mini(n - 1, i + 1)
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
	sky_mat.sky_curve = 0.20
	sky_mat.ground_bottom_color = Color(0.20, 0.28, 0.18)
	sky_mat.ground_horizon_color = _target_sky_horizon
	sky_mat.sun_angle_max = 22.0
	sky_mat.sun_curve = 0.10
	sky_mat.energy_multiplier = _target_sky_energy
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.background_energy_multiplier = _target_sky_energy
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.88
	env.ambient_light_energy = _target_ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.96

	# Zero expensive full-screen post-processing -> locked 60 FPS on Galaxy S22 Ultra!
	env.glow_enabled = false
	env.adjustment_enabled = false

	# Crisp Yemeni highland depth perspective (keeps Jabal Ba'dan lush emerald-green, zero washed-out beige haze!)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = _target_fog_color
	env.fog_light_energy = 0.82
	env.fog_density = _target_fog_density
	env.fog_aerial_perspective = 0.16
	env.fog_sky_affect = 0.12

	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.light_color = _target_sun_color
	sun_light.light_energy = _target_sun_energy
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 105.0
	sun_light.directional_shadow_blend_splits = false
	sun_light.shadow_blur = 0.75
	sun_light.shadow_bias = 0.045
	sun_light.rotation_degrees = Vector3(_target_sun_pitch, _target_sun_yaw, 0.0)
	add_child(sun_light)

func resolve_building_collision(pos: Vector3, radius: float) -> Dictionary:
	if polygon_city:
		return polygon_city.resolve_building_collision(pos, radius)
	return {"hit": false, "pos": pos, "normal": Vector3.ZERO}

func resolve_pole_collision(pos: Vector3, radius: float) -> Dictionary:
	var out_pos := pos
	var hit_any := false
	var hit_normal := Vector3.ZERO
	var min_d := radius + 0.24
	var min_d2 := min_d * min_d
	for lp in _lamp_pole_xz:
		var dx := out_pos.x - lp.x
		var dz := out_pos.z - lp.y
		var d2 := dx * dx + dz * dz
		if d2 < min_d2 and d2 > 0.00001:
			var d := sqrt(d2)
			var nx := dx / d
			var nz := dz / d
			var push := (min_d - d) + 0.04
			out_pos.x += nx * push
			out_pos.z += nz * push
			hit_any = true
			hit_normal = Vector3(nx, 0.0, nz)
	return {"hit": hit_any, "pos": out_pos, "normal": hit_normal}

func check_fuel_checkpoint(pos: Vector3, dt: float) -> String:
	for k in _fuel_cooldowns.keys():
		_fuel_cooldowns[k] = maxf(0.0, float(_fuel_cooldowns[k]) - dt)
	for fc in fuel_checkpoints:
		var fname: String = str(fc["name"])
		if float(_fuel_cooldowns.get(fname, 0.0)) > 0.0:
			continue
		var fpos: Vector3 = fc["pos"]
		var d2 := (pos.x - fpos.x) * (pos.x - fpos.x) + (pos.z - fpos.z) * (pos.z - fpos.z)
		if d2 <= 21.0 * 21.0:
			_fuel_cooldowns[fname] = 28.0
			return fname
	return ""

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

	var dx := (max_x - min_x) / float(grid_size - 1)
	var dz := (max_z - min_z) / float(grid_size - 1)

	for iz in range(grid_size - 1):
		for ix in range(grid_size - 1):
			var i00 := iz * grid_size + ix
			var i10 := i00 + 1
			var i01 := i00 + grid_size
			var i11 := i01 + 1

			var x0 := min_x + float(ix) * dx
			var x1 := x0 + dx
			var z0 := min_z + float(iz) * dz
			var z1 := z0 + dz

			var v00 := Vector3(x0, terrain_heights[i00], z0)
			var v10 := Vector3(x1, terrain_heights[i10], z0)
			var v01 := Vector3(x0, terrain_heights[i01], z1)
			var v11 := Vector3(x1, terrain_heights[i11], z1)

			var m00 := urban_mask[i00]; var m10 := urban_mask[i10]
			var m01 := urban_mask[i01]; var m11 := urban_mask[i11]
			var c00 := Color(1.0 if ((m00 & 1) != 0) else 0.0, 1.0 if ((m00 & 2) != 0) else 0.0, 1.0 if ((m00 & 4) != 0) else 0.0, 1.0)
			var c10 := Color(1.0 if ((m10 & 1) != 0) else 0.0, 1.0 if ((m10 & 2) != 0) else 0.0, 1.0 if ((m10 & 4) != 0) else 0.0, 1.0)
			var c01 := Color(1.0 if ((m01 & 1) != 0) else 0.0, 1.0 if ((m01 & 2) != 0) else 0.0, 1.0 if ((m01 & 4) != 0) else 0.0, 1.0)
			var c11 := Color(1.0 if ((m11 & 1) != 0) else 0.0, 1.0 if ((m11 & 2) != 0) else 0.0, 1.0 if ((m11 & 4) != 0) else 0.0, 1.0)

			st.set_color(c00); st.add_vertex(v00)
			st.set_color(c10); st.add_vertex(v10)
			st.set_color(c01); st.add_vertex(v01)
			st.set_color(c10); st.add_vertex(v10)
			st.set_color(c11); st.add_vertex(v11)
			st.set_color(c01); st.add_vertex(v01)

	st.generate_normals()
	var mesh := st.commit()

	terrain_shader_mat = ShaderMaterial.new()
	terrain_shader_mat.shader = load("res://shaders/ibb_urban_terrain.gdshader")
	terrain_shader_mat.set_shader_parameter("soil_albedo", load("res://assets/textures/pbr_yemen/ibb_terrace_soil_diff.jpg"))
	terrain_shader_mat.set_shader_parameter("basalt_albedo", load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg"))
	mesh.surface_set_material(0, terrain_shader_mat)

	var mi := MeshInstance3D.new()
	mi.name = "IbbBaDanOpenTerrain"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.create_trimesh_collision()
	add_child(mi)

func _build_dual_and_mountain_highway() -> void:
	var dual_st := SurfaceTool.new(); dual_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mtn_st := SurfaceTool.new(); mtn_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var med_st := SurfaceTool.new(); med_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var apron_st := SurfaceTool.new(); apron_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_st := SurfaceTool.new(); wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lamp_pole_xfs: Array[Transform3D] = []
	var lamp_bulb_xfs: Array[Transform3D] = []
	var lamp_halo_xfs: Array[Transform3D] = []
	var med_tree_xfs: Array[Transform3D] = []

	var count := road_points.size()
	var has_dual := false
	var has_mtn := false
	var has_med := false
	var has_wall := false

	for i in range(count - 1):
		var p0 := road_points[i]
		var p1 := road_points[i + 1]
		var r0 := road_tangents[i].cross(Vector3.UP).normalized()
		var r1 := road_tangents[i + 1].cross(Vector3.UP).normalized()
		var v0 := road_cum_dist[i] / 14.0
		var v1 := road_cum_dist[i + 1] / 14.0
		var hw0 := get_road_half_width(i)
		var hw1 := get_road_half_width(i + 1)

		var l0 := p0 - r0 * hw0 + Vector3(0, 0.28, 0)
		var ri0 := p0 + r0 * hw0 + Vector3(0, 0.28, 0)
		var l1 := p1 - r1 * hw1 + Vector3(0, 0.28, 0)
		var ri1 := p1 + r1 * hw1 + Vector3(0, 0.28, 0)

		if i <= dual_end_index:
			dual_st.set_uv(Vector2(0.0, v0)); dual_st.add_vertex(l0)
			dual_st.set_uv(Vector2(0.0, v1)); dual_st.add_vertex(l1)
			dual_st.set_uv(Vector2(1.0, v0)); dual_st.add_vertex(ri0)
			dual_st.set_uv(Vector2(1.0, v0)); dual_st.add_vertex(ri0)
			dual_st.set_uv(Vector2(0.0, v1)); dual_st.add_vertex(l1)
			dual_st.set_uv(Vector2(1.0, v1)); dual_st.add_vertex(ri1)
			has_dual = true

			var at_almajd_cross := absi(i - junction_index) <= 6
			var near_merge := i >= dual_end_index - 10
			var uturn_gap := (i > 40 and absi(i - junction_index) > 18 and (i % 75) < 5)
			if not at_almajd_cross and not near_merge and not uturn_gap:
				var mw0 := get_median_half_width(i)
				var mw1 := get_median_half_width(i + 1)
				var mh := 0.56
				var ml0 := p0 - r0 * mw0 + Vector3(0, mh, 0)
				var mr0 := p0 + r0 * mw0 + Vector3(0, mh, 0)
				var ml1 := p1 - r1 * mw1 + Vector3(0, mh, 0)
				var mr1 := p1 + r1 * mw1 + Vector3(0, mh, 0)
				var mb_l0 := p0 - r0 * (mw0 + 0.08) + Vector3(0, 0.24, 0)
				var mb_r0 := p0 + r0 * (mw0 + 0.08) + Vector3(0, 0.24, 0)
				var mb_l1 := p1 - r1 * (mw1 + 0.08) + Vector3(0, 0.24, 0)
				var mb_r1 := p1 + r1 * (mw1 + 0.08) + Vector3(0, 0.24, 0)
				var mv0 := road_cum_dist[i] / 5.0
				var mv1 := road_cum_dist[i + 1] / 5.0

				med_st.set_uv(Vector2(0, mv0)); med_st.add_vertex(ml0)
				med_st.set_uv(Vector2(0, mv1)); med_st.add_vertex(ml1)
				med_st.set_uv(Vector2(1, mv0)); med_st.add_vertex(mr0)
				med_st.set_uv(Vector2(1, mv0)); med_st.add_vertex(mr0)
				med_st.set_uv(Vector2(0, mv1)); med_st.add_vertex(ml1)
				med_st.set_uv(Vector2(1, mv1)); med_st.add_vertex(mr1)

				med_st.set_uv(Vector2(0.05, mv0)); med_st.add_vertex(mb_l0)
				med_st.set_uv(Vector2(0.05, mv1)); med_st.add_vertex(mb_l1)
				med_st.set_uv(Vector2(0.0, mv0)); med_st.add_vertex(ml0)
				med_st.set_uv(Vector2(0.0, mv0)); med_st.add_vertex(ml0)
				med_st.set_uv(Vector2(0.05, mv1)); med_st.add_vertex(mb_l1)
				med_st.set_uv(Vector2(0.0, mv1)); med_st.add_vertex(ml1)

				med_st.set_uv(Vector2(1.0, mv0)); med_st.add_vertex(mr0)
				med_st.set_uv(Vector2(1.0, mv1)); med_st.add_vertex(mr1)
				med_st.set_uv(Vector2(0.95, mv0)); med_st.add_vertex(mb_r0)
				med_st.set_uv(Vector2(0.95, mv0)); med_st.add_vertex(mb_r0)
				med_st.set_uv(Vector2(1.0, mv1)); med_st.add_vertex(mr1)
				med_st.set_uv(Vector2(0.95, mv1)); med_st.add_vertex(mb_r1)
				has_med = true

				var near_gantry := (absi(i - 34) <= 5 or absi(i - (junction_index - 8)) <= 6 or absi(i - (junction_index + 42)) <= 5)
				if not near_gantry and i % 9 == 3:
					var yaw := atan2(road_tangents[i].x, road_tangents[i].z)
					var l_sc := 4.42
					var basis := Basis(Vector3.UP, yaw).scaled(Vector3(l_sc, l_sc, l_sc))
					lamp_pole_xfs.append(Transform3D(basis, p0 + Vector3(0, 0.52 + 0.948 * l_sc, 0)))
					_lamp_pole_xz.append(Vector2(p0.x, p0.z))
					var b1 := p0 + r0 * 1.48 + Vector3(0, 8.22, 0)
					var b2 := p0 - r0 * 1.48 + Vector3(0, 8.22, 0)
					lamp_bulb_xfs.append(Transform3D(Basis(Vector3.UP, yaw), b1))
					lamp_bulb_xfs.append(Transform3D(Basis(Vector3.UP, yaw), b2))
					lamp_halo_xfs.append(Transform3D(Basis.IDENTITY, b1))
					lamp_halo_xfs.append(Transform3D(Basis.IDENTITY, b2))
		else:
			mtn_st.set_uv(Vector2(0.0, v0)); mtn_st.add_vertex(l0)
			mtn_st.set_uv(Vector2(0.0, v1)); mtn_st.add_vertex(l1)
			mtn_st.set_uv(Vector2(1.0, v0)); mtn_st.add_vertex(ri0)
			mtn_st.set_uv(Vector2(1.0, v0)); mtn_st.add_vertex(ri0)
			mtn_st.set_uv(Vector2(0.0, v1)); mtn_st.add_vertex(l1)
			mtn_st.set_uv(Vector2(1.0, v1)); mtn_st.add_vertex(ri1)
			has_mtn = true

			# Leave clean gap in mountain parapet wall right at the Waterfall 100m side-descent branch (ri 960..969)!
			if absi(i - waterfall_index) > 5:
				var h_left := sample_terrain_height(p0.x - r0.x * 16.0, p0.z - r0.z * 16.0)
				var h_right := sample_terrain_height(p0.x + r0.x * 16.0, p0.z + r0.z * 16.0)
				var valley_sign := -1.0 if h_left < h_right else 1.0
				var wn := r0 * valley_sign
				var wn1 := r1 * valley_sign
				var wi0 := p0 + wn * (hw0 + 0.35) + Vector3(0, 0.24, 0)
				var wo0 := p0 + wn * (hw0 + 0.80) + Vector3(0, 0.24, 0)
				var wi1 := p1 + wn1 * (hw1 + 0.35) + Vector3(0, 0.24, 0)
				var wo1 := p1 + wn1 * (hw1 + 0.80) + Vector3(0, 0.24, 0)
				var wti0 := wi0 + Vector3(0, 0.78, 0); var wto0 := wo0 + Vector3(0, 0.78, 0)
				var wti1 := wi1 + Vector3(0, 0.78, 0); var wto1 := wo1 + Vector3(0, 0.78, 0)

				wall_st.set_uv(Vector2(0, v0)); wall_st.add_vertex(wti0); wall_st.set_uv(Vector2(0, v1)); wall_st.add_vertex(wti1); wall_st.set_uv(Vector2(1, v0)); wall_st.add_vertex(wto0)
				wall_st.set_uv(Vector2(1, v0)); wall_st.add_vertex(wto0); wall_st.set_uv(Vector2(0, v1)); wall_st.add_vertex(wti1); wall_st.set_uv(Vector2(1, v1)); wall_st.add_vertex(wto1)
				wall_st.set_uv(Vector2(0, v0)); wall_st.add_vertex(wi0); wall_st.set_uv(Vector2(0, v1)); wall_st.add_vertex(wi1); wall_st.set_uv(Vector2(1, v0)); wall_st.add_vertex(wti0)
				wall_st.set_uv(Vector2(1, v0)); wall_st.add_vertex(wti0); wall_st.set_uv(Vector2(0, v1)); wall_st.add_vertex(wi1); wall_st.set_uv(Vector2(1, v1)); wall_st.add_vertex(wti1)
				wall_st.set_uv(Vector2(0, v0)); wall_st.add_vertex(wto0); wall_st.set_uv(Vector2(0, v1)); wall_st.add_vertex(wto1); wall_st.set_uv(Vector2(1, v0)); wall_st.add_vertex(wo0)
				wall_st.set_uv(Vector2(1, v0)); wall_st.add_vertex(wo0); wall_st.set_uv(Vector2(0, v1)); wall_st.add_vertex(wto1); wall_st.set_uv(Vector2(1, v1)); wall_st.add_vertex(wo1)
				has_wall = true

		# Solid Yemeni Basalt Stone Retaining Wall / Shoulder Embankment anchored cleanly into bedrock (steep vertical walls on switchbacks!)
		if absi(i - junction_index) > 5 and absi(i - waterfall_index) > 4:
			var is_mtn_seg := (i > dual_end_index - 10)
			var ap_out0 := hw0 + (1.65 if is_mtn_seg else 2.8)
			var ap_out1 := hw1 + (1.65 if is_mtn_seg else 2.8)
			var al_p0 := p0 - r0 * ap_out0; var ar_p0 := p0 + r0 * ap_out0
			var al_p1 := p1 - r1 * ap_out1; var ar_p1 := p1 + r1 * ap_out1
			var max_drop := 15.0 if is_mtn_seg else 5.5
			var ly0 := minf(p0.y - 0.12, maxf(p0.y - max_drop, sample_terrain_height(al_p0.x, al_p0.z) - 3.2))
			var ry0 := minf(p0.y - 0.12, maxf(p0.y - max_drop, sample_terrain_height(ar_p0.x, ar_p0.z) - 3.2))
			var ly1 := minf(p1.y - 0.12, maxf(p1.y - max_drop, sample_terrain_height(al_p1.x, al_p1.z) - 3.2))
			var ry1 := minf(p1.y - 0.12, maxf(p1.y - max_drop, sample_terrain_height(ar_p1.x, ar_p1.z) - 3.2))
			var alb0 := Vector3(al_p0.x, ly0, al_p0.z); var alb1 := Vector3(al_p1.x, ly1, al_p1.z)
			var arb0 := Vector3(ar_p0.x, ry0, ar_p0.z); var arb1 := Vector3(ar_p1.x, ry1, ar_p1.z)
			apron_st.set_uv(Vector2(0, v0)); apron_st.add_vertex(alb0); apron_st.set_uv(Vector2(0, v1)); apron_st.add_vertex(alb1); apron_st.set_uv(Vector2(1, v0)); apron_st.add_vertex(l0)
			apron_st.set_uv(Vector2(1, v0)); apron_st.add_vertex(l0); apron_st.set_uv(Vector2(0, v1)); apron_st.add_vertex(alb1); apron_st.set_uv(Vector2(1, v1)); apron_st.add_vertex(l1)
			apron_st.set_uv(Vector2(0, v0)); apron_st.add_vertex(ri0); apron_st.set_uv(Vector2(0, v1)); apron_st.add_vertex(ri1); apron_st.set_uv(Vector2(1, v0)); apron_st.add_vertex(arb0)
			apron_st.set_uv(Vector2(1, v0)); apron_st.add_vertex(arb0); apron_st.set_uv(Vector2(0, v1)); apron_st.add_vertex(ri1); apron_st.set_uv(Vector2(1, v1)); apron_st.add_vertex(arb1)

	road_mat = StandardMaterial3D.new()
	road_mat.albedo_texture = load("res://assets/textures/yemen_atlases/road_mountain_pbr_diff.jpg")
	road_mat.normal_enabled = true
	road_mat.normal_texture = load("res://assets/textures/yemen_atlases/road_mountain_pbr_nor.jpg")
	road_mat.normal_scale = 0.78
	road_mat.roughness = 0.86
	road_mat.metallic = 0.02
	road_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	dual_road_mat = StandardMaterial3D.new()
	dual_road_mat.albedo_texture = load("res://assets/textures/yemen_atlases/road_dual_pbr_diff.jpg")
	dual_road_mat.normal_enabled = true
	dual_road_mat.normal_texture = load("res://assets/textures/yemen_atlases/road_dual_pbr_nor.jpg")
	dual_road_mat.normal_scale = 0.78
	dual_road_mat.roughness = 0.86
	dual_road_mat.metallic = 0.02
	dual_road_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	if has_dual:
		dual_st.generate_normals()
		var dm := dual_st.commit()
		dm.surface_set_material(0, dual_road_mat)
		var d_mi := MeshInstance3D.new(); d_mi.name = "DualCarriagewayBoulevard"; d_mi.mesh = dm
		d_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d_mi.create_trimesh_collision(); add_child(d_mi)

	if has_mtn:
		mtn_st.generate_normals()
		var mm := mtn_st.commit()
		mm.surface_set_material(0, road_mat)
		var m_mi := MeshInstance3D.new(); m_mi.name = "MountainPassHighway"; m_mi.mesh = mm
		m_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m_mi.create_trimesh_collision(); add_child(m_mi)

	var med_mat := StandardMaterial3D.new()
	med_mat.albedo_texture = load("res://assets/textures/yemen_atlases/ibb_median_pbr_diff.jpg")
	med_mat.normal_enabled = true
	med_mat.normal_texture = load("res://assets/textures/yemen_atlases/ibb_median_pbr_nor.jpg")
	med_mat.normal_scale = 0.72
	med_mat.roughness = 0.90; med_mat.metallic_specular = 0.10; med_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	if has_med:
		med_st.generate_normals()
		var med_m := med_st.commit()
		med_m.surface_set_material(0, med_mat)
		var med_mi := MeshInstance3D.new(); med_mi.name = "CentralMedianIsland"; med_mi.mesh = med_m
		med_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var med_body := StaticBody3D.new(); med_body.collision_layer = 2
		var m_shape := med_m.create_trimesh_shape()
		if m_shape is ConcavePolygonShape3D:
			(m_shape as ConcavePolygonShape3D).backface_collision = true
		var mcs := CollisionShape3D.new(); mcs.shape = m_shape
		med_body.add_child(mcs); med_mi.add_child(med_body); add_child(med_mi)

	var basalt_mat := StandardMaterial3D.new()
	basalt_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
	basalt_mat.normal_enabled = true
	basalt_mat.normal_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_nor.jpg")
	basalt_mat.normal_scale = 0.90
	basalt_mat.albedo_color = Color(0.84, 0.80, 0.74); basalt_mat.roughness = 0.94; basalt_mat.metallic_specular = 0.08; basalt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	if has_wall:
		wall_st.generate_normals()
		var wm := wall_st.commit()
		wm.surface_set_material(0, basalt_mat)
		var w_mi := MeshInstance3D.new(); w_mi.name = "MountainStoneParapetWall"; w_mi.mesh = wm
		w_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var w_body := StaticBody3D.new(); w_body.collision_layer = 2
		var w_shape := wm.create_trimesh_shape()
		if w_shape is ConcavePolygonShape3D:
			(w_shape as ConcavePolygonShape3D).backface_collision = true
		var wcs := CollisionShape3D.new(); wcs.shape = w_shape
		w_body.add_child(wcs); w_mi.add_child(w_body); add_child(w_mi)

	apron_st.generate_normals()
	var am := apron_st.commit()
	var a_mat := basalt_mat.duplicate() as StandardMaterial3D
	a_mat.albedo_color = Color(0.58, 0.54, 0.46)
	a_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.surface_set_material(0, a_mat)
	var a_mi := MeshInstance3D.new(); a_mi.name = "RoadStoneShoulderApron"; a_mi.mesh = am
	a_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a_mi.create_trimesh_collision(); add_child(a_mi)

	var hd_lamp_mesh := extract_glb_mesh("res://assets/models/hd/world/street_lamp_hd.glb")
	if hd_lamp_mesh != null:
		_spawn_mm("MedianStreetLampsHD", hd_lamp_mesh, lamp_pole_xfs, 0.0)
	else:
		var pole_mat := StandardMaterial3D.new(); pole_mat.albedo_color = Color(0.24, 0.27, 0.30); pole_mat.metallic = 0.78; pole_mat.roughness = 0.34
		var pole_m := CylinderMesh.new(); pole_m.top_radius = 0.09; pole_m.bottom_radius = 0.14; pole_m.height = 8.4; pole_m.radial_segments = 8; pole_m.material = pole_mat
		_spawn_mm("MedianLampPoles", pole_m, lamp_pole_xfs, 0.0)

	_median_bulb_mat = StandardMaterial3D.new()
	_median_bulb_mat.albedo_color = Color(1.0, 0.96, 0.82)
	_median_bulb_mat.emission_enabled = true
	_median_bulb_mat.emission = Color(1.0, 0.88, 0.56)
	_median_bulb_mat.emission_energy_multiplier = 0.45
	var bulb_m := BoxMesh.new(); bulb_m.size = Vector3(0.46, 0.10, 0.24); bulb_m.material = _median_bulb_mat
	_spawn_mm("MedianLampBulbsGlow", bulb_m, lamp_bulb_xfs, 0.0)

	_median_halo_mat = StandardMaterial3D.new()
	_median_halo_mat.albedo_texture = get_glow_texture()
	_median_halo_mat.albedo_color = Color(1.0, 0.82, 0.46, 0.12)
	_median_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_median_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_median_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_median_halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_median_halo_mat.no_depth_test = false
	var halo_q := QuadMesh.new(); halo_q.size = Vector2(2.8, 2.8); halo_q.material = _median_halo_mat
	_spawn_mm("MedianLampHalosAdd", halo_q, lamp_halo_xfs, 0.0)

	_build_yemeni_speed_bumps([junction_index - 17, junction_index + 24])

func _build_yemeni_speed_bumps(indices: Array[int]) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var added := false
	for idx in indices:
		if idx < 8 or idx >= road_points.size() - 8:
			continue
		var rp := road_points[idx]
		var fwd := road_tangents[idx]
		var right := fwd.cross(Vector3.UP).normalized()
		var mw := get_median_half_width(idx) + 0.25
		var hw := get_road_half_width(idx) - 0.25
		var h_base := 0.285
		var h_peak := 0.352
		var sides: Array[float] = [-1.0, 1.0]
		for side_s in sides:
			var a_in := rp + right * (side_s * mw)
			var a_out := rp + right * (side_s * hw)
			var b0 := a_in - fwd * 0.65 + Vector3(0, h_base, 0)
			var b1 := a_out - fwd * 0.65 + Vector3(0, h_base, 0)
			var t0 := a_in + Vector3(0, h_peak, 0)
			var t1 := a_out + Vector3(0, h_peak, 0)
			var f0 := a_in + fwd * 0.65 + Vector3(0, h_base, 0)
			var f1 := a_out + fwd * 0.65 + Vector3(0, h_base, 0)
			if side_s > 0.0:
				st.set_uv(Vector2(0, 0)); st.add_vertex(b0); st.set_uv(Vector2(0, 1)); st.add_vertex(t0); st.set_uv(Vector2(4, 0)); st.add_vertex(b1)
				st.set_uv(Vector2(4, 0)); st.add_vertex(b1); st.set_uv(Vector2(0, 1)); st.add_vertex(t0); st.set_uv(Vector2(4, 1)); st.add_vertex(t1)
				st.set_uv(Vector2(0, 1)); st.add_vertex(t0); st.set_uv(Vector2(0, 0)); st.add_vertex(f0); st.set_uv(Vector2(4, 1)); st.add_vertex(t1)
				st.set_uv(Vector2(4, 1)); st.add_vertex(t1); st.set_uv(Vector2(0, 0)); st.add_vertex(f0); st.set_uv(Vector2(4, 0)); st.add_vertex(f1)
			else:
				st.set_uv(Vector2(0, 0)); st.add_vertex(b1); st.set_uv(Vector2(0, 1)); st.add_vertex(t1); st.set_uv(Vector2(4, 0)); st.add_vertex(b0)
				st.set_uv(Vector2(4, 0)); st.add_vertex(b0); st.set_uv(Vector2(0, 1)); st.add_vertex(t1); st.set_uv(Vector2(4, 1)); st.add_vertex(t0)
				st.set_uv(Vector2(0, 1)); st.add_vertex(t1); st.set_uv(Vector2(0, 0)); st.add_vertex(f1); st.set_uv(Vector2(4, 1)); st.add_vertex(t0)
				st.set_uv(Vector2(4, 1)); st.add_vertex(t0); st.set_uv(Vector2(0, 0)); st.add_vertex(f1); st.set_uv(Vector2(4, 0)); st.add_vertex(f0)
			added = true
	if not added:
		return
	st.generate_normals()
	var m := st.commit()
	var sb_mat := StandardMaterial3D.new()
	sb_mat.albedo_texture = load("res://assets/textures/yemen_atlases/ibb_median_pbr_diff.jpg")
	sb_mat.albedo_color = Color(0.98, 0.80, 0.16)
	sb_mat.roughness = 0.78
	m.surface_set_material(0, sb_mat)
	var mi := MeshInstance3D.new()
	mi.name = "AlMajdSpeedBumps"
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.create_trimesh_collision()
	add_child(mi)

static func extract_glb_mesh(glb_path: String) -> Mesh:
	var packed = load(glb_path)
	if packed is PackedScene:
		var inst: Node = packed.instantiate()
		var found := _find_first_mesh(inst)
		inst.free()
		return found
	return null

static func _find_first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D:
		var m := (node as MeshInstance3D).mesh
		if m != null:
			return m
	for child in node.get_children():
		var found := _find_first_mesh(child)
		if found != null:
			return found
	return null

func _build_almajd_4way_intersection(branches: Dictionary) -> void:
	# SEAMLESS SLOPE-MATCHED AL-MAJD 4-WAY INTERSECTION (v15 — ZERO Z-fighting, ZERO crossed white stripes, ZERO diagonal apron walls!):
	# 1. Single slope-matched plain asphalt junction box sitting flush on the unknotted main boulevard plane (+0.012m)
	# 2. Both real OSM cross-branches (hospitalRight & maytamNorth) start cleanly AT the junction edge (i >= 1) — never overlapping main road stripes!
	# 3. Clean 4-arm crosswalks strictly OUTSIDE the junction box on each arm.
	var b_st := SurfaceTool.new(); b_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bm_st := SurfaceTool.new(); bm_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bsw_st := SurfaceTool.new(); bsw_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bap_st := SurfaceTool.new(); bap_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cw_st := SurfaceTool.new(); cw_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_b := false; var has_bm := false; var has_bsw := false; var has_bap := false

	# Compute exact local boulevard slope plane at junction_index so intersection deck NEVER steps above or sinks below the road!
	var j_idx := clampi(junction_index, 3, road_points.size() - 4)
	var p_back := road_points[j_idx - 3]
	var p_fwd := road_points[j_idx + 3]
	var j_fwd_3d := p_fwd - p_back
	var j_len_xz := maxf(1.0, Vector2(j_fwd_3d.x, j_fwd_3d.z).length())
	var j_slope_y := j_fwd_3d.y / j_len_xz
	var j_fwd := Vector3(j_fwd_3d.x, 0.0, j_fwd_3d.z).normalized()
	var j_right := j_fwd.cross(Vector3.UP).normalized()
	var j_hw := get_road_half_width(j_idx) + 0.55 # ~8.2m half-width
	var j_hl := 9.8 # +/-9.8m along main boulevard

	# 4x4 subdivided slope-matched plain asphalt junction deck (flush +0.012m above dual_st to cleanly mask center stripes inside box!)
	var p_st := SurfaceTool.new(); p_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var divs := 4
	for iz in range(divs):
		var tz0 := lerpf(-j_hl, j_hl, float(iz) / float(divs))
		var tz1 := lerpf(-j_hl, j_hl, float(iz + 1) / float(divs))
		for ix in range(divs):
			var tx0 := lerpf(-j_hw, j_hw, float(ix) / float(divs))
			var tx1 := lerpf(-j_hw, j_hw, float(ix + 1) / float(divs))
			var v00 := junction_center + j_right * tx0 + j_fwd * tz0; v00.y = junction_center.y + tz0 * j_slope_y + 0.292
			var v10 := junction_center + j_right * tx1 + j_fwd * tz0; v10.y = junction_center.y + tz0 * j_slope_y + 0.292
			var v01 := junction_center + j_right * tx0 + j_fwd * tz1; v01.y = junction_center.y + tz1 * j_slope_y + 0.292
			var v11 := junction_center + j_right * tx1 + j_fwd * tz1; v11.y = junction_center.y + tz1 * j_slope_y + 0.292
			p_st.set_uv(Vector2(tx0 / 12.0, tz0 / 12.0)); p_st.add_vertex(v00)
			p_st.set_uv(Vector2(tx0 / 12.0, tz1 / 12.0)); p_st.add_vertex(v01)
			p_st.set_uv(Vector2(tx1 / 12.0, tz0 / 12.0)); p_st.add_vertex(v10)
			p_st.set_uv(Vector2(tx1 / 12.0, tz0 / 12.0)); p_st.add_vertex(v10)
			p_st.set_uv(Vector2(tx0 / 12.0, tz1 / 12.0)); p_st.add_vertex(v01)
			p_st.set_uv(Vector2(tx1 / 12.0, tz1 / 12.0)); p_st.add_vertex(v11)

	p_st.generate_normals()
	var pm := p_st.commit()
	var plaza_mat := StandardMaterial3D.new()
	plaza_mat.albedo_texture = load("res://assets/textures/pbr_yemen/yemen_asphalt_diff.jpg")
	plaza_mat.normal_enabled = true; plaza_mat.normal_texture = load("res://assets/textures/pbr_yemen/yemen_asphalt_nor.jpg")
	plaza_mat.albedo_color = Color(0.68, 0.70, 0.73); plaza_mat.roughness = 0.88; plaza_mat.metallic = 0.02
	plaza_mat.uv1_triplanar = true; plaza_mat.uv1_scale = Vector3(0.11, 0.11, 0.11)
	pm.surface_set_material(0, plaza_mat)
	var p_mi := MeshInstance3D.new(); p_mi.name = "AlMajdSolidIntersectionPlaza"; p_mi.mesh = pm
	p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p_mi.create_trimesh_collision(); add_child(p_mi)

	# Build unified cross-traffic polyline (maytamNorth reversed -> junction -> hospitalRight) for smart cross-traffic AI!
	almajd_cross_points.clear()
	var may_arr: Array = branches.get("maytamNorth", [])
	for k in range(may_arr.size() - 1, 0, -1):
		var mp: Dictionary = may_arr[k]
		almajd_cross_points.append(Vector3(float(mp["x"]), float(mp["y"]), float(mp["z"])))
	almajd_cross_points.append(junction_center)
	var hosp_arr: Array = branches.get("hospitalRight", [])
	for k in range(1, hosp_arr.size()):
		var hp: Dictionary = hosp_arr[k]
		almajd_cross_points.append(Vector3(float(hp["x"]), float(hp["y"]), float(hp["z"])))

	var keys: Array[String] = ["hospitalRight", "maytamNorth"]
	for bk in keys:
		var pts: Array = branches.get(bk, [])
		if pts.size() < 3:
			continue
		var hw := 7.0
		var v_acc := 0.0
		# Compute clean outward branch unit vector so we anchor vertex 0 EXACTLY at the edge of AlMajdSolidIntersectionPlaza!
		var p_far := Vector3(float(pts[mini(3, pts.size() - 1)]["x"]), float(pts[mini(3, pts.size() - 1)]["y"]), float(pts[mini(3, pts.size() - 1)]["z"]))
		var out_dir := Vector3(p_far.x - junction_center.x, 0.0, p_far.z - junction_center.z).normalized()
		var edge_start := junction_center + out_dir * (j_hw - 0.15)
		var edge_proj_fwd := (edge_start - junction_center).dot(j_fwd)
		edge_start.y = junction_center.y + edge_proj_fwd * j_slope_y

		var clean_pts: Array[Vector3] = [edge_start]
		for k in range(1, pts.size()):
			var qp := Vector3(float(pts[k]["x"]), float(pts[k]["y"]), float(pts[k]["z"]))
			if Vector2(qp.x - junction_center.x, qp.z - junction_center.z).length() > j_hw + 1.5:
				clean_pts.append(qp)

		for i in range(clean_pts.size() - 1):
			var p0 := clean_pts[i] + Vector3(0.0, 0.285, 0.0)
			var p1 := clean_pts[i + 1] + Vector3(0.0, 0.285, 0.0)
			var dir := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
			if dir.length_squared() < 0.04:
				continue
			var fwd_b := dir.normalized()
			var r := fwd_b.cross(Vector3.UP).normalized()
			var d_seg := p0.distance_to(p1)
			var v0 := v_acc / 14.0
			var v1 := (v_acc + d_seg) / 14.0
			v_acc += d_seg

			var l0 := p0 - r * hw; var ri0 := p0 + r * hw
			var l1 := p1 - r * hw; var ri1 := p1 + r * hw
			b_st.set_uv(Vector2(0, v0)); b_st.add_vertex(l0); b_st.set_uv(Vector2(0, v1)); b_st.add_vertex(l1); b_st.set_uv(Vector2(1, v0)); b_st.add_vertex(ri0)
			b_st.set_uv(Vector2(1, v0)); b_st.add_vertex(ri0); b_st.set_uv(Vector2(0, v1)); b_st.add_vertex(l1); b_st.set_uv(Vector2(1, v1)); b_st.add_vertex(ri1)
			has_b = true

			# Continuous Yellow-Black Curbed Sidewalks & Steep Tight Basalt Retaining Walls starting cleanly OUTSIDE main sidewalk!
			if i >= 1:
				var sw_h := 0.14
				var sw_v0 := v0 * 2.5; var sw_v1 := v1 * 2.5
				var sli0 := l0 + Vector3(0, sw_h, 0); var slo0 := l0 - r * 2.3 + Vector3(0, sw_h, 0)
				var sli1 := l1 + Vector3(0, sw_h, 0); var slo1 := l1 - r * 2.3 + Vector3(0, sw_h, 0)
				bsw_st.set_uv(Vector2(0, sw_v0)); bsw_st.add_vertex(slo0); bsw_st.set_uv(Vector2(0, sw_v1)); bsw_st.add_vertex(slo1); bsw_st.set_uv(Vector2(1, sw_v0)); bsw_st.add_vertex(sli0)
				bsw_st.set_uv(Vector2(1, sw_v0)); bsw_st.add_vertex(sli0); bsw_st.set_uv(Vector2(0, sw_v1)); bsw_st.add_vertex(slo1); bsw_st.set_uv(Vector2(1, sw_v1)); bsw_st.add_vertex(sli1)

				var sri0 := ri0 + Vector3(0, sw_h, 0); var sro0 := ri0 + r * 2.3 + Vector3(0, sw_h, 0)
				var sri1 := ri1 + Vector3(0, sw_h, 0); var sro1 := ri1 + r * 2.3 + Vector3(0, sw_h, 0)
				bsw_st.set_uv(Vector2(1, sw_v0)); bsw_st.add_vertex(sri0); bsw_st.set_uv(Vector2(1, sw_v1)); bsw_st.add_vertex(sri1); bsw_st.set_uv(Vector2(0, sw_v0)); bsw_st.add_vertex(sro0)
				bsw_st.set_uv(Vector2(0, sw_v0)); bsw_st.add_vertex(sro0); bsw_st.set_uv(Vector2(1, sw_v1)); bsw_st.add_vertex(sri1); bsw_st.set_uv(Vector2(0, sw_v1)); bsw_st.add_vertex(sro1)
				has_bsw = true

				var al_p0 := slo0 - r * 1.4; var al_p1 := slo1 - r * 1.4
				var ar_p0 := sro0 + r * 1.4; var ar_p1 := sro1 + r * 1.4
				var alb0 := Vector3(al_p0.x, minf(p0.y - 0.15, sample_terrain_height(al_p0.x, al_p0.z) - 2.2), al_p0.z)
				var alb1 := Vector3(al_p1.x, minf(p1.y - 0.15, sample_terrain_height(al_p1.x, al_p1.z) - 2.2), al_p1.z)
				var arb0 := Vector3(ar_p0.x, minf(p0.y - 0.15, sample_terrain_height(ar_p0.x, ar_p0.z) - 2.2), ar_p0.z)
				var arb1 := Vector3(ar_p1.x, minf(p1.y - 0.15, sample_terrain_height(ar_p1.x, ar_p1.z) - 2.2), ar_p1.z)
				bap_st.set_uv(Vector2(0, v0)); bap_st.add_vertex(alb0); bap_st.set_uv(Vector2(0, v1)); bap_st.add_vertex(alb1); bap_st.set_uv(Vector2(1, v0)); bap_st.add_vertex(slo0)
				bap_st.set_uv(Vector2(1, v0)); bap_st.add_vertex(slo0); bap_st.set_uv(Vector2(0, v1)); bap_st.add_vertex(alb1); bap_st.set_uv(Vector2(1, v1)); bap_st.add_vertex(slo1)
				bap_st.set_uv(Vector2(0, v0)); bap_st.add_vertex(sro0); bap_st.set_uv(Vector2(0, v1)); bap_st.add_vertex(sro1); bap_st.set_uv(Vector2(1, v0)); bap_st.add_vertex(arb0)
				bap_st.set_uv(Vector2(1, v0)); bap_st.add_vertex(arb0); bap_st.set_uv(Vector2(0, v1)); bap_st.add_vertex(sro1); bap_st.set_uv(Vector2(1, v1)); bap_st.add_vertex(arb1)
				has_bap = true

			if i >= 3:
				var mw := 0.88
				var ml0 := p0 - r * mw + Vector3(0, 0.24, 0); var mr0 := p0 + r * mw + Vector3(0, 0.24, 0)
				var ml1 := p1 - r * mw + Vector3(0, 0.24, 0); var mr1 := p1 + r * mw + Vector3(0, 0.24, 0)
				bm_st.set_uv(Vector2(0, v0 * 2.5)); bm_st.add_vertex(ml0); bm_st.set_uv(Vector2(0, v1 * 2.5)); bm_st.add_vertex(ml1); bm_st.set_uv(Vector2(1, v0 * 2.5)); bm_st.add_vertex(mr0)
				bm_st.set_uv(Vector2(1, v0 * 2.5)); bm_st.add_vertex(mr0); bm_st.set_uv(Vector2(0, v1 * 2.5)); bm_st.add_vertex(ml1); bm_st.set_uv(Vector2(1, v1 * 2.5)); bm_st.add_vertex(mr1)
				has_bm = true

			# Crisp slope-hugging crosswalk stripes cleanly OUTSIDE the junction box on each cross-branch!
			if i == 1:
				_add_projected_crosswalk(cw_st, p0 + fwd_b * 1.6, fwd_b, hw - 0.5)

	# Crisp slope-hugging crosswalks cleanly OUTSIDE the junction box on the main boulevard arms!
	var main_cw_indices: Array[int] = [clampi(junction_index - 4, 2, road_points.size() - 3), clampi(junction_index + 4, 2, road_points.size() - 3)]
	for ci in main_cw_indices:
		var rp_cw := road_points[ci] + Vector3(0, 0.295, 0)
		_add_projected_crosswalk(cw_st, rp_cw, road_tangents[ci], get_road_half_width(ci) - 0.5)

	if has_b:
		b_st.generate_normals()
		var bm := b_st.commit()
		bm.surface_set_material(0, dual_road_mat)
		var bmi := MeshInstance3D.new(); bmi.name = "AlMajd4WayCrossBranches"; bmi.mesh = bm
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bmi.create_trimesh_collision(); add_child(bmi)

	if has_bsw:
		bsw_st.generate_normals()
		var bsw_m := bsw_st.commit()
		var bsw_mat := StandardMaterial3D.new()
		bsw_mat.albedo_texture = load("res://assets/textures/yemen_atlases/ibb_sidewalk_pbr_diff.jpg")
		bsw_mat.normal_enabled = true; bsw_mat.normal_texture = load("res://assets/textures/yemen_atlases/ibb_sidewalk_pbr_nor.jpg")
		bsw_mat.roughness = 0.92; bsw_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		bsw_m.surface_set_material(0, bsw_mat)
		var bsw_mi := MeshInstance3D.new(); bsw_mi.name = "AlMajdBranchSidewalks"; bsw_mi.mesh = bsw_m
		bsw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bsw_mi.create_trimesh_collision(); add_child(bsw_mi)

	if has_bap:
		bap_st.generate_normals()
		var bap_m := bap_st.commit()
		var bap_mat := StandardMaterial3D.new()
		bap_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
		bap_mat.albedo_color = Color(0.56, 0.52, 0.45); bap_mat.roughness = 0.94; bap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		bap_m.surface_set_material(0, bap_mat)
		var bap_mi := MeshInstance3D.new(); bap_mi.name = "AlMajdBranchAprons"; bap_mi.mesh = bap_m
		bap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bap_mi.create_trimesh_collision(); add_child(bap_mi)

	if has_bm:
		bm_st.generate_normals()
		var mm := bm_st.commit()
		var m_mat := StandardMaterial3D.new()
		m_mat.albedo_texture = load("res://assets/textures/yemen_atlases/ibb_median_pbr_diff.jpg")
		m_mat.normal_enabled = true
		m_mat.normal_texture = load("res://assets/textures/yemen_atlases/ibb_median_pbr_nor.jpg")
		m_mat.roughness = 0.92; m_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mm.surface_set_material(0, m_mat)
		var mmi := MeshInstance3D.new(); mmi.name = "AlMajdBranchMedians"; mmi.mesh = mm
		var bm_body := StaticBody3D.new(); bm_body.collision_layer = 2
		var bm_shape := mm.create_trimesh_shape()
		if bm_shape is ConcavePolygonShape3D:
			(bm_shape as ConcavePolygonShape3D).backface_collision = true
		var bm_cs := CollisionShape3D.new(); bm_cs.shape = bm_shape
		bm_body.add_child(bm_cs); mmi.add_child(bm_body)
		add_child(mmi)

	cw_st.generate_normals()
	var cw_mesh := cw_st.commit()
	if cw_mesh.get_surface_count() > 0:
		var white_paint := StandardMaterial3D.new()
		white_paint.albedo_color = Color(0.92, 0.91, 0.86); white_paint.roughness = 0.76
		cw_mesh.surface_set_material(0, white_paint)
		var cw_mi := MeshInstance3D.new(); cw_mi.name = "AlMajd4WayCrosswalksMerged"; cw_mi.mesh = cw_mesh
		cw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cw_mi)

func _add_projected_crosswalk(st: SurfaceTool, center: Vector3, fwd: Vector3, half_w: float) -> void:
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var r := f.cross(Vector3.UP).normalized()
	var y_up := Vector3(0.0, 0.032, 0.0)
	# Zebra stripes strictly inside the asphalt width
	var step := 1.25
	var n_bars := int((half_w * 2.0 - 0.6) / step)
	var start_x := -float(n_bars - 1) * 0.5 * step
	for k in range(n_bars):
		var c := center + r * (start_x + float(k) * step) + y_up
		var v0 := c - r * 0.28 - f * 1.25
		var v1 := c + r * 0.28 - f * 1.25
		var v2 := c + r * 0.28 + f * 1.25
		var v3 := c - r * 0.28 + f * 1.25
		st.add_vertex(v0); st.add_vertex(v1); st.add_vertex(v2)
		st.add_vertex(v0); st.add_vertex(v2); st.add_vertex(v3)
	# Crisp stop line just outside the zebra stripes
	var sl_c := center - f * 2.1 + y_up
	var s0 := sl_c - r * half_w - f * 0.20
	var s1 := sl_c + r * half_w - f * 0.20
	var s2 := sl_c + r * half_w + f * 0.20
	var s3 := sl_c - r * half_w + f * 0.20
	st.add_vertex(s0); st.add_vertex(s1); st.add_vertex(s2)
	st.add_vertex(s0); st.add_vertex(s2); st.add_vertex(s3)

func _build_ibb_waterfall_and_descent(wf_access: Dictionary) -> void:
	# Authentic Faisal-verified & Esri-Z18-verified ~91m branching descent road off ri=964 down to منتزه شلال إب (المشنة)!
	waterfall_branch_points.clear()
	var raw_pts: Array = wf_access.get("points", [])
	if raw_pts.size() < 4:
		return

	var w_st := SurfaceTool.new(); w_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wap_st := SurfaceTool.new(); wap_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cur_v := 0.0
	for i in range(raw_pts.size()):
		var p: Dictionary = raw_pts[i]
		waterfall_branch_points.append(Vector3(float(p["x"]), float(p["y"]), float(p["z"])))

	for i in range(waterfall_branch_points.size() - 1):
		var p0 := waterfall_branch_points[i]
		var p1 := waterfall_branch_points[i + 1]
		var dir := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
		if dir.length_squared() < 0.01:
			continue
		var r := dir.normalized().cross(Vector3.UP).normalized()
		var hw0: float = float(raw_pts[i].get("w", 3.8))
		var hw1: float = float(raw_pts[i + 1].get("w", 3.8))
		var next_v := cur_v + p0.distance_to(p1) / 10.0
		var l0 := p0 - r * hw0 + Vector3(0, 0.25, 0)
		var ri0 := p0 + r * hw0 + Vector3(0, 0.25, 0)
		var l1 := p1 - r * hw1 + Vector3(0, 0.25, 0)
		var ri1 := p1 + r * hw1 + Vector3(0, 0.25, 0)
		w_st.set_uv(Vector2(0, cur_v)); w_st.add_vertex(l0); w_st.set_uv(Vector2(0, next_v)); w_st.add_vertex(l1); w_st.set_uv(Vector2(1, cur_v)); w_st.add_vertex(ri0)
		w_st.set_uv(Vector2(1, cur_v)); w_st.add_vertex(ri0); w_st.set_uv(Vector2(0, next_v)); w_st.add_vertex(l1); w_st.set_uv(Vector2(1, next_v)); w_st.add_vertex(ri1)
		# Deep stone retaining skirt under waterfall descent road (ZERO floating edges!)
		var al0 := p0 - r * (hw0 + 4.5); var al1 := p1 - r * (hw1 + 4.5)
		var ar0 := p0 + r * (hw0 + 4.5); var ar1 := p1 + r * (hw1 + 4.5)
		var alb0 := Vector3(al0.x, minf(p0.y - 0.15, sample_terrain_height(al0.x, al0.z) - 4.0), al0.z)
		var alb1 := Vector3(al1.x, minf(p1.y - 0.15, sample_terrain_height(al1.x, al1.z) - 4.0), al1.z)
		var arb0 := Vector3(ar0.x, minf(p0.y - 0.15, sample_terrain_height(ar0.x, ar0.z) - 4.0), ar0.z)
		var arb1 := Vector3(ar1.x, minf(p1.y - 0.15, sample_terrain_height(ar1.x, ar1.z) - 4.0), ar1.z)
		wap_st.set_uv(Vector2(0, cur_v)); wap_st.add_vertex(alb0); wap_st.set_uv(Vector2(0, next_v)); wap_st.add_vertex(alb1); wap_st.set_uv(Vector2(1, cur_v)); wap_st.add_vertex(l0)
		wap_st.set_uv(Vector2(1, cur_v)); wap_st.add_vertex(l0); wap_st.set_uv(Vector2(0, next_v)); wap_st.add_vertex(alb1); wap_st.set_uv(Vector2(1, next_v)); wap_st.add_vertex(l1)
		wap_st.set_uv(Vector2(0, cur_v)); wap_st.add_vertex(ri0); wap_st.set_uv(Vector2(0, next_v)); wap_st.add_vertex(ri1); wap_st.set_uv(Vector2(1, cur_v)); wap_st.add_vertex(arb0)
		wap_st.set_uv(Vector2(1, cur_v)); wap_st.add_vertex(arb0); wap_st.set_uv(Vector2(0, next_v)); wap_st.add_vertex(ri1); wap_st.set_uv(Vector2(1, next_v)); wap_st.add_vertex(arb1)
		cur_v = next_v

	w_st.generate_normals()
	var branch_mesh := w_st.commit()
	branch_mesh.surface_set_material(0, road_mat)
	var branch_mi := MeshInstance3D.new()
	branch_mi.name = "WaterfallDescentBranchRoad"
	branch_mi.mesh = branch_mesh
	branch_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	branch_mi.create_trimesh_collision()
	add_child(branch_mi)

	wap_st.generate_normals()
	var wap_m := wap_st.commit()
	var wap_mat := StandardMaterial3D.new()
	wap_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
	wap_mat.albedo_color = Color(0.56, 0.52, 0.45); wap_mat.roughness = 0.94; wap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wap_m.surface_set_material(0, wap_mat)
	var wap_mi := MeshInstance3D.new(); wap_mi.name = "WaterfallBranchApron"; wap_mi.mesh = wap_m
	wap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wap_mi.create_trimesh_collision(); add_child(wap_mi)

	# Scenic Stone Viewing Plaza at the foot of the 91m descent road (deep anchored plinth!)
	var plaza_arr: Array = wf_access.get("plazaCenter", [2026.0, 200.4, -2449.0])
	var plaza_pos := Vector3(float(plaza_arr[0]), float(plaza_arr[1]), float(plaza_arr[2]))
	var cliff_arr: Array = wf_access.get("waterfallCliffPos", [2010.0, 198.9, -2463.0])
	var wf_pos := Vector3(float(cliff_arr[0]), float(cliff_arr[1]), float(cliff_arr[2]))
	_waterfall_pos = wf_pos
	_has_waterfall = true

	var stone_pave := StandardMaterial3D.new()
	stone_pave.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_paving_diff.jpg")
	stone_pave.normal_enabled = true; stone_pave.normal_texture = load("res://assets/textures/pbr_yemen/ibb_paving_nor.jpg")
	stone_pave.albedo_color = Color(0.84, 0.80, 0.72); stone_pave.roughness = 0.88

	var plaza_mi := MeshInstance3D.new()
	plaza_mi.name = "WaterfallViewingPlaza"
	var pm_b := BoxMesh.new(); pm_b.size = Vector3(24.0, 6.0, 20.0); pm_b.material = stone_pave
	plaza_mi.mesh = pm_b; plaza_mi.position = plaza_pos + Vector3(0.0, -2.74, 0.0)
	plaza_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plaza_mi.create_trimesh_collision()
	add_child(plaza_mi)

	# Roaring Multi-Tiered Ibb Waterfall (شلال إب — المشنة) overlooking the viewing terrace
	var wf_root := Node3D.new(); wf_root.name = "IbbBadanWaterfall"; wf_root.position = wf_pos
	wf_root.look_at(plaza_pos, Vector3.UP)
	add_child(wf_root)

	var cliff_mat := StandardMaterial3D.new()
	cliff_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
	cliff_mat.normal_enabled = true; cliff_mat.normal_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_nor.jpg")
	cliff_mat.albedo_color = Color(0.38, 0.42, 0.34); cliff_mat.roughness = 0.76
	var cliff := MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(24.0, 32.0, 7.5); cm.material = cliff_mat
	cliff.mesh = cm; cliff.position = Vector3(0, 14.0, -4.4); wf_root.add_child(cliff)
	var ledge := MeshInstance3D.new(); var lm := BoxMesh.new(); lm.size = Vector3(18.0, 6.0, 6.0); lm.material = cliff_mat
	ledge.mesh = lm; ledge.position = Vector3(0, 10.0, -0.4); wf_root.add_child(ledge)
	var rim := MeshInstance3D.new(); var rm := BoxMesh.new(); rm.size = Vector3(18.0, 1.4, 8.0); rm.material = cliff_mat
	rim.mesh = rm; rim.position = Vector3(0, 0.5, 3.2); wf_root.add_child(rim)

	var pool_mat := StandardMaterial3D.new()
	pool_mat.albedo_color = Color(0.18, 0.62, 0.68, 0.88); pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mat.roughness = 0.08; pool_mat.metallic = 0.22
	var pool := MeshInstance3D.new(); var pm_mesh := BoxMesh.new(); pm_mesh.size = Vector3(15.6, 0.40, 6.4); pm_mesh.material = pool_mat
	pool.mesh = pm_mesh; pool.position = Vector3(0, 1.05, 3.0); wf_root.add_child(pool)

	_waterfall_water_mat = StandardMaterial3D.new()
	_waterfall_water_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_paving_diff.jpg")
	_waterfall_water_mat.albedo_color = Color(0.84, 0.96, 1.0, 0.88)
	_waterfall_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_waterfall_water_mat.emission_enabled = true
	_waterfall_water_mat.emission = Color(0.60, 0.88, 0.98)
	_waterfall_water_mat.emission_energy_multiplier = 0.72
	_waterfall_water_mat.roughness = 0.12
	_waterfall_water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_waterfall_water_mat.uv1_scale = Vector3(1.5, 4.5, 1.0)

	var streams: Array[Vector3] = [Vector3(-3.8, 14.5, 0.4), Vector3(0.0, 15.2, 0.85), Vector3(3.6, 13.8, 0.35)]
	for s_i in range(streams.size()):
		var wf_sheet := MeshInstance3D.new()
		var sm := PlaneMesh.new(); sm.size = Vector2(4.4 if s_i == 1 else 2.8, 28.0); sm.material = _waterfall_water_mat
		wf_sheet.mesh = sm; wf_sheet.position = streams[s_i]; wf_sheet.rotation_degrees = Vector3(74.0, 0, 0)
		wf_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wf_root.add_child(wf_sheet)

	var mist := CPUParticles3D.new()
	mist.amount = 42; mist.lifetime = 2.2; mist.position = Vector3(0, 1.8, 3.0)
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; mist.emission_box_extents = Vector3(6.2, 1.6, 2.6)
	mist.direction = Vector3(0, 1.0, 0.45); mist.spread = 38.0; mist.initial_velocity_min = 1.6; mist.initial_velocity_max = 3.4; mist.gravity = Vector3(0, -0.30, 0)
	var mm := SphereMesh.new(); mm.radius = 1.05; mm.height = 2.1; mm.radial_segments = 6; mm.rings = 4
	var m_mat := StandardMaterial3D.new(); m_mat.albedo_color = Color(0.94, 0.99, 1.0, 0.36); m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.material = m_mat; mist.mesh = mm; mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wf_root.add_child(mist)

	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var wf_lbl := Label3D.new()
	wf_lbl.text = "منتزه شلال إب (المشنة)\nإطلالة جبل بعدان"
	wf_lbl.font = sign_font; wf_lbl.font_size = 56; wf_lbl.pixel_size = 0.015
	wf_lbl.modulate = Color(0.96, 1.0, 0.98); wf_lbl.outline_size = 9; wf_lbl.outline_modulate = Color(0.02, 0.16, 0.14)
	wf_lbl.position = Vector3(0.0, 29.0, 2.0); wf_lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	wf_root.add_child(wf_lbl)

func is_on_cross_or_side_road(wx: float, wz: float, extra_margin: float = 2.0) -> bool:
	var djx := wx - junction_center.x
	var djz := wz - junction_center.z
	if djx * djx + djz * djz < (19.0 + extra_margin) * (19.0 + extra_margin):
		return true
	var r_cross := 9.2 + extra_margin
	var r_cross2 := r_cross * r_cross
	for cp in almajd_cross_points:
		var dx := wx - cp.x
		var dz := wz - cp.z
		if dx * dx + dz * dz < r_cross2:
			return true
	var r_wf := 5.5 + extra_margin
	var r_wf2 := r_wf * r_wf
	for wp in waterfall_branch_points:
		var dx := wx - wp.x
		var dz := wz - wp.z
		if dx * dx + dz * dz < r_wf2:
			return true
	return false

static func _tint_tree_mesh(mesh: Mesh, leaf_col: Color, bark_col: Color) -> Mesh:
	if mesh == null:
		return null
	var m := mesh.duplicate() as Mesh
	for s in range(m.get_surface_count()):
		var orig := m.surface_get_material(s)
		var mat := StandardMaterial3D.new()
		var is_bark := false
		if orig != null:
			var nm := orig.resource_name.to_lower()
			if "wood" in nm or "bark" in nm or "trunk" in nm:
				is_bark = true
			elif orig is StandardMaterial3D:
				var c := (orig as StandardMaterial3D).albedo_color
				if c.r > c.g:
					is_bark = true
		mat.albedo_color = bark_col if is_bark else leaf_col
		mat.roughness = 0.95
		mat.metallic = 0.0
		mat.metallic_specular = 0.04
		m.surface_set_material(s, mat)
	return m

func _is_clear_of_roads(wx: float, wz: float, extra_margin: float) -> bool:
	for j in range(0, road_points.size(), 3):
		var rp := road_points[j]
		var min_r := road_half_widths[j] + extra_margin
		var dx := wx - rp.x
		var dz := wz - rp.z
		if dx * dx + dz * dz < min_r * min_r:
			return false
	for wp in waterfall_branch_points:
		var dx := wx - wp.x
		var dz := wz - wp.z
		if dx * dx + dz * dz < (extra_margin + 9.0) * (extra_margin + 9.0):
			return false
	for cp in almajd_cross_points:
		var dx := wx - cp.x
		var dz := wz - cp.z
		if dx * dx + dz * dz < (extra_margin + 10.0) * (extra_margin + 10.0):
			return false
	return true

func _terrain_slope_at(wx: float, wz: float) -> float:
	var hxp := sample_terrain_height(wx + 4.0, wz)
	var hxm := sample_terrain_height(wx - 4.0, wz)
	var hzp := sample_terrain_height(wx, wz + 4.0)
	var hzm := sample_terrain_height(wx, wz - 4.0)
	var gx := (hxp - hxm) * 0.125
	var gz := (hzp - hzm) * 0.125
	return sqrt(gx * gx + gz * gz)

func _build_outer_hillside_nature() -> void:
	# Authentic Satellite-Verified Yemeni Highland Flora (v14 — ZERO mutant tree_oak_hd blobs, ZERO floating cut-slope trees!):
	# Uses 3 authentic Yemeni species (yemen_acacia, ibb_oak, ibb_pine) strictly on Esri Z15 verified green slopes (<27 deg)
	# + Authentic Yemeni Yellow Reflective Curve Chevron Arrows (> > >) on sharp bends!
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261231
	var acacia_xfs: Array[Transform3D] = []
	var oak_xfs: Array[Transform3D] = []
	var pine_xfs: Array[Transform3D] = []
	var shrub_xfs: Array[Transform3D] = []
	var rock_xfs: Array[Transform3D] = []
	var chevron_xfs: Array[Transform3D] = []

	# A) Yellow Reflective Curve Chevrons (> > >) on sharp mountain & bend curves (authentic Yemeni highway detail!)
	for i in range(45, road_points.size() - 8, 5):
		var t_prev := road_tangents[maxi(0, i - 5)]
		var t_next := road_tangents[mini(road_points.size() - 1, i + 5)]
		var turn_dot := t_prev.dot(t_next)
		if turn_dot < 0.965:
			var cross_y := t_prev.cross(t_next).y
			var outer_side := 1.0 if cross_y > 0.0 else -1.0
			var rp := road_points[i]
			var r := road_tangents[i].cross(Vector3.UP).normalized()
			var hw := get_road_half_width(i)
			var cpos := rp + r * (outer_side * (hw + 1.05)) + Vector3(0.0, 1.35, 0.0)
			var yaw := atan2(-road_tangents[i].x, -road_tangents[i].z)
			chevron_xfs.append(Transform3D(Basis(Vector3.UP, yaw), cpos))

	# B) Mountain & Green Terrace Flora strictly outside the dense concrete urban core (i >= 540) and on verified satellite green slopes!
	for i in range(540, road_points.size() - 6, 7):
		var rp := road_points[i]
		var right := road_tangents[i].cross(Vector3.UP).normalized()
		var hw := get_road_half_width(i)
		var sides: Array[float] = [-1.0, 1.0]
		for side_s in sides:
			var dist_out := rng.randf_range(hw + 10.5, hw + 56.0)
			var cand := rp + right * (side_s * dist_out) + road_tangents[i] * rng.randf_range(-5.0, 5.0)
			if cand.x < min_x + 40.0 or cand.x > max_x - 40.0 or cand.z < min_z + 40.0 or cand.z > max_z - 40.0:
				continue
			var u := clampi(int((cand.x - min_x) / maxf(1.0, max_x - min_x) * float(grid_size - 1)), 0, grid_size - 1)
			var v := clampi(int((cand.z - min_z) / maxf(1.0, max_z - min_z) * float(grid_size - 1)), 0, grid_size - 1)
			var mask_v := urban_mask[v * grid_size + u]
			if (mask_v & 1) != 0 or (mask_v & 6) == 0:
				continue
			if not _is_clear_of_roads(cand.x, cand.z, 8.5):
				continue
			var slope := _terrain_slope_at(cand.x, cand.z)
			if slope > 0.50:
				continue # Reject steep bare cliffs / road cut walls so ZERO trees ever float on slopes!
			var gy := sample_terrain_height(cand.x, cand.z)
			if dist_out < hw + 18.0 and absf(gy - rp.y) > 4.2:
				continue
			var kind_r := rng.randf()
			var yaw := rng.randf_range(0.0, TAU)
			if kind_r < 0.42 and acacia_xfs.size() < 340:
				var sc := rng.randf_range(4.2, 6.4)
				acacia_xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.88, 1.15), sc)), Vector3(cand.x, gy - 0.35, cand.z)))
			elif kind_r < 0.78 and oak_xfs.size() < 320:
				var sc := rng.randf_range(5.4, 8.2)
				oak_xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.92, 1.20), sc)), Vector3(cand.x, gy - 0.35, cand.z)))
			elif pine_xfs.size() < 260:
				var sc := rng.randf_range(4.8, 7.6)
				pine_xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.95, 1.28), sc)), Vector3(cand.x, gy - 0.78 * sc * 0.95 - 0.25, cand.z)))

			if shrub_xfs.size() < 420 and rng.randf() < 0.55:
				var sb_sc := rng.randf_range(0.9, 1.8)
				var srot := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sb_sc * 1.3, sb_sc * 0.70, sb_sc * 1.15))
				shrub_xfs.append(Transform3D(srot, Vector3(cand.x + rng.randf_range(-3.0, 3.0), gy + sb_sc * 0.18, cand.z + rng.randf_range(-3.0, 3.0))))

			if rock_xfs.size() < 240 and rng.randf() < 0.38:
				var rdist := rng.randf_range(hw + 7.5, hw + 24.0)
				var rc := rp + right * (side_s * rdist)
				if _is_clear_of_roads(rc.x, rc.z, 6.2) and _terrain_slope_at(rc.x, rc.z) < 0.60:
					var rgy := sample_terrain_height(rc.x, rc.z)
					var rsc := rng.randf_range(0.8, 2.2)
					var rrot := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(rsc * 1.3, rsc * 0.75, rsc * 1.1))
					rock_xfs.append(Transform3D(rrot, Vector3(rc.x, rgy + rsc * 0.10, rc.z)))

	# C) Broad satellite-verified green mountain ridges (only on dense satellite-forest mask bit 4 & gentle/moderate slopes!)
	for _attempt in range(2400):
		if acacia_xfs.size() + oak_xfs.size() + pine_xfs.size() >= 950:
			break
		var wx := rng.randf_range(min_x + 120.0, max_x - 120.0)
		var wz := rng.randf_range(min_z + 120.0, max_z - 120.0)
		# Keep away from the dense concrete urban valley around Al-Muwassalat & Al-Majd (x < 1150, z > -420)
		if wx < 1150.0 and wz > -420.0:
			continue
		var u := clampi(int((wx - min_x) / maxf(1.0, max_x - min_x) * float(grid_size - 1)), 0, grid_size - 1)
		var v := clampi(int((wz - min_z) / maxf(1.0, max_z - min_z) * float(grid_size - 1)), 0, grid_size - 1)
		var mask_v := urban_mask[v * grid_size + u]
		if (mask_v & 1) != 0 or (mask_v & 4) == 0:
			continue
		if not _is_clear_of_roads(wx, wz, 11.0):
			continue
		if _terrain_slope_at(wx, wz) > 0.50:
			continue
		var gy := sample_terrain_height(wx, wz)
		var yaw := rng.randf_range(0.0, TAU)
		var kr := rng.randf()
		if kr < 0.40:
			var sc := rng.randf_range(4.6, 6.8)
			acacia_xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(wx, gy - 0.35, wz)))
		elif kr < 0.76:
			var sc := rng.randf_range(5.8, 8.6)
			oak_xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(wx, gy - 0.35, wz)))
		else:
			var sc := rng.randf_range(5.2, 8.0)
			pine_xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(wx, gy - 0.78 * sc - 0.25, wz)))

	var acacia_mesh := _tint_tree_mesh(extract_glb_mesh("res://assets/models/trees/yemen_acacia.glb"), Color(0.18, 0.34, 0.12), Color(0.30, 0.22, 0.15))
	if acacia_mesh != null and not acacia_xfs.is_empty():
		_spawn_mm("YemenAcaciaTrees", acacia_mesh, acacia_xfs, 0.0)

	var oak_mesh := _tint_tree_mesh(extract_glb_mesh("res://assets/models/trees/ibb_oak.glb"), Color(0.14, 0.30, 0.11), Color(0.28, 0.20, 0.14))
	if oak_mesh != null and not oak_xfs.is_empty():
		_spawn_mm("IbbTerraceOaks", oak_mesh, oak_xfs, 0.0)

	var pine_mesh := _tint_tree_mesh(extract_glb_mesh("res://assets/models/trees/ibb_pine.glb"), Color(0.11, 0.25, 0.10), Color(0.26, 0.18, 0.13))
	if pine_mesh != null and not pine_xfs.is_empty():
		_spawn_mm("IbbHighlandEucalyptus", pine_mesh, pine_xfs, 0.0)

	if not shrub_xfs.is_empty():
		var sh_mat := StandardMaterial3D.new()
		sh_mat.albedo_color = Color(0.22, 0.42, 0.16); sh_mat.roughness = 0.94
		var sh_m := SphereMesh.new(); sh_m.radius = 0.80; sh_m.height = 1.05; sh_m.radial_segments = 7; sh_m.rings = 4; sh_m.material = sh_mat
		_spawn_mm("BaDanHighlandShrubs", sh_m, shrub_xfs, 0.0)

	if not rock_xfs.is_empty():
		var rk_mat := StandardMaterial3D.new()
		rk_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
		rk_mat.albedo_color = Color(0.54, 0.50, 0.44); rk_mat.roughness = 0.95
		var rk_m := SphereMesh.new(); rk_m.radius = 0.92; rk_m.height = 1.25; rk_m.radial_segments = 6; rk_m.rings = 3; rk_m.material = rk_mat
		_spawn_mm("NaqilBasaltBoulders", rk_m, rock_xfs, 0.0)

	# Reflective Yellow & Black Yemeni Curve Chevron Arrows (> > >) — 1 Draw Call!
	if not chevron_xfs.is_empty():
		var chev_img := Image.create(64, 64, false, Image.FORMAT_RGB8)
		chev_img.fill(Color(0.08, 0.09, 0.10))
		for py in range(8, 56):
			var dy := absi(py - 32)
			var cx := 42 - int(float(dy) * 0.72)
			for px in range(maxi(6, cx - 10), mini(58, cx + 8)):
				chev_img.set_pixel(px, py, Color(0.98, 0.78, 0.10))
		var chev_tex := ImageTexture.create_from_image(chev_img)
		var ch_mat := StandardMaterial3D.new()
		ch_mat.albedo_texture = chev_tex
		ch_mat.emission_enabled = true; ch_mat.emission_texture = chev_tex; ch_mat.emission_energy_multiplier = 0.55
		ch_mat.roughness = 0.42
		var ch_m := BoxMesh.new(); ch_m.size = Vector3(0.76, 0.76, 0.10); ch_m.material = ch_mat
		_spawn_mm("YemenYellowChevrons", ch_m, chevron_xfs, 0.0)

func _build_mountain_clouds() -> void:
	# Soft Wispy High-Altitude Ibb Clouds using procedural soft-alpha radial cloud texture (ZERO hard pancake ovals!)
	_clouds_node = Node3D.new()
	_clouds_node.name = "IbbHighlandClouds"
	add_child(_clouds_node)

	var sz := 64
	var cimg := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var puffs: Array[Vector3] = [
		Vector3(0.50, 0.50, 0.36), Vector3(0.32, 0.52, 0.25), Vector3(0.68, 0.53, 0.26),
		Vector3(0.42, 0.38, 0.22), Vector3(0.60, 0.40, 0.21), Vector3(0.50, 0.62, 0.22),
	]
	for y in range(sz):
		var v := float(y) / float(sz - 1)
		for x in range(sz):
			var u := float(x) / float(sz - 1)
			var alpha := 0.0
			for pf in puffs:
				var d := sqrt((u - pf.x) * (u - pf.x) + (v - pf.y) * (v - pf.y)) / pf.z
				if d < 1.0:
					var fall := 1.0 - d * d
					alpha = maxf(alpha, fall * fall)
			cimg.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(alpha * 0.62, 0.0, 0.62)))
	var cloud_tex := ImageTexture.create_from_image(cimg)

	var rng := RandomNumberGenerator.new(); rng.seed = 771122
	var cloud_xfs: Array[Transform3D] = []
	for _c in range(22):
		var cx := rng.randf_range(min_x - 500.0, max_x + 500.0)
		var cz := rng.randf_range(min_z - 500.0, max_z + 500.0)
		var cy := rng.randf_range(860.0, 1140.0)
		var sx := rng.randf_range(340.0, 620.0)
		var sz_c := rng.randf_range(220.0, 420.0)
		var rot := Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, PI * 0.5)
		rot = rot.scaled(Vector3(sx, sz_c, 1.0))
		cloud_xfs.append(Transform3D(rot, Vector3(cx, cy, cz)))
	var c_mat := StandardMaterial3D.new()
	c_mat.albedo_texture = cloud_tex
	c_mat.albedo_color = Color(0.96, 0.98, 1.0, 0.42)
	c_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	c_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	c_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	c_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var cm := QuadMesh.new(); cm.size = Vector2(1.0, 1.0); cm.material = c_mat
	_spawn_mm_on(_clouds_node, "IbbCloudDeckMM", cm, cloud_xfs, 0.0)

func _spawn_mm(node_name: String, mesh: Mesh, xfs: Array[Transform3D], vis_end: float = 0.0) -> void:
	_spawn_mm_on(self, node_name, mesh, xfs, vis_end)

func _spawn_mm_on(parent: Node3D, node_name: String, mesh: Mesh, xfs: Array[Transform3D], vis_end: float = 0.0) -> void:
	if xfs.is_empty(): return
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = xfs.size()
	for i in range(xfs.size()): mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new(); mmi.name = node_name; mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mmi.visibility_range_end = vis_end
	parent.add_child(mmi)

func _build_rain_system() -> void:
	rain_particles = CPUParticles3D.new(); rain_particles.name = "IbbMonsoonRain"
	rain_particles.amount = 160; rain_particles.lifetime = 0.85; rain_particles.emitting = false
	rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain_particles.emission_box_extents = Vector3(22.0, 2.0, 22.0)
	rain_particles.direction = Vector3(-0.12, -1.0, 0.0)
	rain_particles.spread = 4.0
	rain_particles.initial_velocity_min = 24.0; rain_particles.initial_velocity_max = 30.0
	rain_particles.gravity = Vector3(0, -14.0, 0)
	var bm := BoxMesh.new(); bm.size = Vector3(0.03, 0.80, 0.03)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.84, 0.92, 0.98, 0.48); mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = mat; rain_particles.mesh = bm; add_child(rain_particles)

func cycle_weather() -> String:
	weather_mode = (weather_mode + 1) % 3; _recompute_atmosphere_targets()
	match weather_mode:
		0: return "صافي"
		1: return "ضباب إب"
		_: return "مطر إب"

func cycle_time_of_day() -> String:
	time_mode = (time_mode + 1) % 4; _recompute_atmosphere_targets()
	match time_mode:
		0: return "صباح إب"
		1: return "عصر ذهبي"
		2: return "غروب"
		_: return "ليل"

func _recompute_atmosphere_targets() -> void:
	match time_mode:
		0: # صباح إب — Crisp clear highland morning light + fresh emerald ridges
			_target_sun_energy = 1.20; _target_sun_color = Color(1.0, 0.96, 0.88); _target_sun_pitch = -36.0; _target_sun_yaw = -52.0
			_target_ambient_energy = 0.44; _target_sky_energy = 0.92; _target_fog_color = Color(0.54, 0.72, 0.86)
			_target_sky_top = Color(0.10, 0.38, 0.82); _target_sky_horizon = Color(0.60, 0.80, 0.94)
		1: # عصر ذهبي — Warm cinematic late-afternoon Yemen sun & long mountain shadows
			_target_sun_energy = 1.24; _target_sun_color = Color(1.0, 0.84, 0.62); _target_sun_pitch = -22.0; _target_sun_yaw = -72.0
			_target_ambient_energy = 0.38; _target_sky_energy = 0.82; _target_fog_color = Color(0.68, 0.68, 0.66)
			_target_sky_top = Color(0.14, 0.34, 0.68); _target_sky_horizon = Color(0.84, 0.72, 0.56)
		2: # غروب — Dramatic crimson-amber Ibb mountain sunset
			_target_sun_energy = 1.16; _target_sun_color = Color(1.0, 0.58, 0.30); _target_sun_pitch = -12.0; _target_sun_yaw = -84.0
			_target_ambient_energy = 0.32; _target_sky_energy = 0.66; _target_fog_color = Color(0.76, 0.50, 0.36)
			_target_sky_top = Color(0.15, 0.19, 0.44); _target_sky_horizon = Color(0.92, 0.50, 0.30)
		_: # ليل — Crisp cool moonlight + glowing streetlamps & headlights
			_target_sun_energy = 0.24; _target_sun_color = Color(0.54, 0.68, 0.94); _target_sun_pitch = -58.0; _target_sun_yaw = -40.0
			_target_ambient_energy = 0.16; _target_sky_energy = 0.18; _target_fog_color = Color(0.05, 0.08, 0.15)
			_target_sky_top = Color(0.02, 0.05, 0.12); _target_sky_horizon = Color(0.08, 0.12, 0.22)
	match weather_mode:
		0:
			_target_wetness = 0.0
			_target_fog_density = 0.00018 if time_mode == 0 else (0.00024 if time_mode == 1 else (0.00038 if time_mode == 2 else 0.00075))
			if rain_particles: rain_particles.emitting = false
		1:
			_target_wetness = 0.35; _target_fog_density = 0.0038; _target_sun_energy *= 0.62; _target_sky_energy *= 0.78
			if time_mode != 3:
				_target_fog_color = _target_fog_color.lerp(Color(0.76, 0.82, 0.86), 0.68)
				_target_sky_horizon = _target_sky_horizon.lerp(Color(0.78, 0.84, 0.88), 0.58)
			if rain_particles: rain_particles.emitting = false
		_:
			_target_wetness = 0.96; _target_fog_density = 0.0029; _target_sun_energy *= 0.48; _target_sky_energy *= 0.58
			if time_mode != 3:
				_target_fog_color = _target_fog_color.lerp(Color(0.46, 0.56, 0.64), 0.72)
				_target_sky_top = _target_sky_top.lerp(Color(0.30, 0.38, 0.46), 0.65)
				_target_sky_horizon = _target_sky_horizon.lerp(Color(0.50, 0.58, 0.66), 0.65)
			if rain_particles: rain_particles.emitting = true

func get_current_wetness() -> float: return _current_wetness
func get_waterfall_proximity(pos: Vector3) -> float:
	if not _has_waterfall: return 0.0
	return clampf(1.0 - pos.distance_to(_waterfall_pos) / 145.0, 0.0, 1.0)

func update_atmosphere(dt: float, player_pos: Vector3, player_vel: Vector3 = Vector3.ZERO) -> void:
	var alpha := 1.0 - exp(-2.6 * dt)
	_current_wetness = lerpf(_current_wetness, _target_wetness, alpha)
	if terrain_shader_mat: terrain_shader_mat.set_shader_parameter("wetness", _current_wetness)
	if road_mat: road_mat.roughness = lerpf(0.86, 0.20, _current_wetness)
	if dual_road_mat: dual_road_mat.roughness = lerpf(0.86, 0.20, _current_wetness)

	if _waterfall_water_mat:
		_wf_uv_scroll = wrapf(_wf_uv_scroll - dt * 1.65, -10.0, 10.0)
		_waterfall_water_mat.uv1_offset.y = _wf_uv_scroll

	if _clouds_node:
		_clouds_node.position.x = wrapf(_clouds_node.position.x + dt * 4.5, -400.0, 400.0)

	if _median_bulb_mat:
		var bulb_e := 5.5 if time_mode == 3 else (3.0 if time_mode == 2 else (1.4 if time_mode == 1 else 0.35))
		_median_bulb_mat.emission_energy_multiplier = lerpf(_median_bulb_mat.emission_energy_multiplier, bulb_e, alpha)
	if _median_halo_mat:
		var halo_a := 0.72 if time_mode == 3 else (0.42 if time_mode == 2 else (0.20 if time_mode == 1 else 0.04))
		_median_halo_mat.albedo_color.a = lerpf(_median_halo_mat.albedo_color.a, halo_a, alpha)

	if sky_mat:
		sky_mat.energy_multiplier = lerpf(sky_mat.energy_multiplier, _target_sky_energy, alpha)
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(_target_sky_top, alpha)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(_target_sky_horizon, alpha)
		sky_mat.ground_horizon_color = sky_mat.ground_horizon_color.lerp(_target_sky_horizon, alpha)
	if world_env and world_env.environment:
		var env := world_env.environment
		env.background_energy_multiplier = lerpf(env.background_energy_multiplier, _target_sky_energy, alpha)
		env.fog_density = lerpf(env.fog_density, _target_fog_density, alpha)
		env.fog_light_color = env.fog_light_color.lerp(_target_fog_color, alpha)
		env.ambient_light_energy = lerpf(env.ambient_light_energy, _target_ambient_energy, alpha)
	if sun_light:
		sun_light.light_energy = lerpf(sun_light.light_energy, _target_sun_energy, alpha)
		sun_light.light_color = sun_light.light_color.lerp(_target_sun_color, alpha)
		sun_light.rotation_degrees.x = lerpf(sun_light.rotation_degrees.x, _target_sun_pitch, alpha)
		sun_light.rotation_degrees.y = lerpf(sun_light.rotation_degrees.y, _target_sun_yaw, alpha)
	if rain_particles and rain_particles.emitting:
		rain_particles.global_position = player_pos + Vector3(0, 18.0, 0)
	if polygon_city:
		polygon_city.update_city(dt, player_pos, time_mode, player_vel)

func find_nearest_road_index(pos: Vector3) -> int:
	var n := road_points.size()
	if n == 0:
		return 0
	var lo := maxi(0, _last_road_idx - 28)
	var hi := mini(n - 1, _last_road_idx + 28)
	var best_idx := _last_road_idx
	var best_d2 := 1e12
	for i in range(lo, hi + 1):
		var rp := road_points[i]
		var d2 := (pos.x - rp.x) * (pos.x - rp.x) + (pos.z - rp.z) * (pos.z - rp.z)
		if d2 < best_d2:
			best_d2 = d2; best_idx = i
	if best_d2 > 900.0:
		for i in range(n):
			var rp := road_points[i]
			var d2 := (pos.x - rp.x) * (pos.x - rp.x) + (pos.z - rp.z) * (pos.z - rp.z)
			if d2 < best_d2:
				best_d2 = d2; best_idx = i
	_last_road_idx = best_idx
	return best_idx

func get_landmark_index(lm_id: String) -> int:
	for lm in landmarks:
		if str(lm.get("id", "")) == lm_id: return int(lm.get("index", 0))
	return 0

func get_current_zone_name(road_idx: int) -> String:
	var best_name := "1. مثلث المواصلات ومحطة مارح"
	var best_diff := 999999
	for lm in landmarks:
		var d := absi(road_idx - int(lm.get("index", 0)))
		if d < best_diff: best_diff = d; best_name = str(lm.get("name", best_name))
	return best_name

func get_remaining_distance_km(road_idx: int) -> float:
	var idx := clampi(road_idx, 0, road_cum_dist.size() - 1)
	return maxf(0.0, (total_distance_m - road_cum_dist[idx]) / 1000.0)

func get_nearest_fuel_distance_m(pos: Vector3) -> float:
	var best := 99999.0
	for fc in fuel_checkpoints:
		var fpos: Vector3 = fc["pos"]
		var d := Vector2(pos.x - fpos.x, pos.z - fpos.z).length()
		if d < best:
			best = d
	return best

func get_next_checkpoint_info(road_idx: int) -> Dictionary:
	var idx := clampi(road_idx, 0, road_cum_dist.size() - 1)
	var cur_d := road_cum_dist[idx]
	for lm in landmarks:
		var li := clampi(int(lm.get("index", 0)), 0, road_cum_dist.size() - 1)
		var l_d := road_cum_dist[li]
		if l_d > cur_d + 25.0:
			var raw_n := str(lm.get("name", ""))
			# Strip leading "2. " and trailing "(0.9 كم)" for crisp GPS pill
			var dot_p := raw_n.find(". ")
			if dot_p >= 0:
				raw_n = raw_n.substr(dot_p + 2)
			var par_p := raw_n.find(" (")
			if par_p >= 0:
				raw_n = raw_n.substr(0, par_p)
			return {"name": raw_n, "dist_m": l_d - cur_d}
	return {"name": "الميدان — قمة المسار", "dist_m": maxf(0.0, total_distance_m - cur_d)}

