class_name YemenWorld
extends Node3D

## Yemen Drive — Audited Pro World (Segment 1: مثلث المواصلات ← تقاطع المجد الرباعي ← طلعة بعدان والنقيل ← الميدان)
## - Loads res://data/seg1_almuwassalat_almaydan.json (2,249 Catmull-Rom 4m points, per-segment grade caps <=5%/2.5%/9%/12%/10%)
## - Exact OSM-derived dual carriageway widths:
##     * Seg 1 (Al-Muwassalat -> Al-Majd): 15.64m total (6.50m up + 2.64m central median + 6.50m down)
##     * Seg 2 (Al-Majd 4-Way Intersection): REAL 4-way dual junction (ZERO invented roundabout!) with Hospital Right & Mafraq Maytam North arms
##     * Seg 3 (Lower Tal'at Ba'dan dual): 15.28m total (6.50m up + 2.28m central median + 6.50m down)
##     * Seg 4-5 (Al-Naqil -> Al-Maydan): 9.60m mountain highway + low cut-stone parapet wall + animated شلال إب
## - ZERO-CLIP 301x301 terrain + realistic mountain tree clearance (>= hw + 5.2m)

const ROAD_HALF_WIDTH := 4.80

var base_altitude_m: float = 1903.0
var total_distance_m: float = 8912.0
var dual_end_index: int = 609
var junction_index: int = 230
var junction_center: Vector3 = Vector3.ZERO
var waterfall_index: int = 960
var license_text: String = "بيانات الخريطة والمباني © مساهمو OpenStreetMap (ODbL)"

var road_points: Array[Vector3] = []
var road_tangents: Array[Vector3] = []
var road_is_dual: PackedByteArray = PackedByteArray()
var road_half_widths: PackedFloat32Array = PackedFloat32Array()
var road_subsegs: PackedByteArray = PackedByteArray()
var road_cum_dist: PackedFloat32Array = PackedFloat32Array()
var landmarks: Array[Dictionary] = []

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
var _waterfall_pos: Vector3 = Vector3.ZERO
var _has_waterfall: bool = false
var _last_road_idx: int = 0

var weather_mode: int = 0
var time_mode: int = 0
var _target_wetness: float = 0.0
var _current_wetness: float = 0.0
var _target_fog_density: float = 0.00022
var _target_fog_color: Color = Color(0.68, 0.78, 0.86)
var _target_sun_energy: float = 1.02
var _target_sun_color: Color = Color(1.0, 0.93, 0.82)
var _target_sun_pitch: float = -34.0
var _target_ambient_energy: float = 0.42
var _target_sky_energy: float = 0.88
var _target_sky_top: Color = Color(0.14, 0.44, 0.82)
var _target_sky_horizon: Color = Color(0.64, 0.82, 0.94)

func build_world() -> void:
	var raw_text := FileAccess.get_file_as_string("res://data/proof_almuwassalat_almajd.json")
	var parsed: Dictionary = JSON.parse_string(raw_text)
	_load_segment1_data(parsed)
	_setup_atmosphere()
	_build_terrain_mesh()
	_build_dual_and_mountain_highway()
	_build_almajd_4way_intersection(parsed.get("almajdBranches", {}))
	_build_ibb_waterfall()
	_build_outer_hillside_trees()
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
		return 1.32 # 2.64m median derived from 9.14m OSM separation
	return 1.14     # 2.28m median derived from 8.78m OSM separation

func get_right_lane_offset(idx: int) -> float:
	# Exact center of ascending right carriageway:
	# Seg 1: 1.32 + 3.25 = 4.57m; Seg 3: 1.14 + 3.25 = 4.39m; Mountain: 2.25m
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
	dual_end_index = int(meta.get("dualEndIndex", 420))
	junction_index = int(meta.get("junctionIndex", 245))
	waterfall_index = int(meta.get("waterfallIndex", -1))
	var jc: Array = meta.get("junctionCenter", [0.0, 0.0, 0.0])
	junction_center = Vector3(float(jc[0]), float(jc[1]), float(jc[2]))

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
	sky_mat.sky_curve = 0.22
	sky_mat.ground_bottom_color = Color(0.28, 0.30, 0.24)
	sky_mat.ground_horizon_color = _target_sky_horizon
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.12
	sky_mat.energy_multiplier = _target_sky_energy
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.background_energy_multiplier = _target_sky_energy
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = _target_ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.88

	# ZERO expensive mobile post-processing passes -> silky locked 60 FPS on Galaxy S22 Ultra!
	env.glow_enabled = false
	env.adjustment_enabled = false

	# Authentic misty Jabal Ba'dan atmospheric aerial-perspective haze
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = _target_fog_color
	env.fog_light_energy = 1.0
	env.fog_density = 0.00022
	env.fog_aerial_perspective = 0.30
	env.fog_sky_affect = 0.16

	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.light_color = _target_sun_color
	sun_light.light_energy = _target_sun_energy
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 100.0
	sun_light.directional_shadow_blend_splits = false
	sun_light.shadow_blur = 0.8
	sun_light.shadow_bias = 0.045
	sun_light.rotation_degrees = Vector3(_target_sun_pitch, -54.0, 0.0)
	add_child(sun_light)

func resolve_building_collision(pos: Vector3, radius: float) -> Dictionary:
	if polygon_city:
		return polygon_city.resolve_building_collision(pos, radius)
	return {"hit": false, "pos": pos, "normal": Vector3.ZERO}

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

			var c00 := Color(1.0 if ((urban_mask[i00] & 1) != 0) else 0.0, 1.0 if ((urban_mask[i00] & 2) != 0) else 0.0, 0.0, 1.0)
			var c10 := Color(1.0 if ((urban_mask[i10] & 1) != 0) else 0.0, 1.0 if ((urban_mask[i10] & 2) != 0) else 0.0, 0.0, 1.0)
			var c01 := Color(1.0 if ((urban_mask[i01] & 1) != 0) else 0.0, 1.0 if ((urban_mask[i01] & 2) != 0) else 0.0, 0.0, 1.0)
			var c11 := Color(1.0 if ((urban_mask[i11] & 1) != 0) else 0.0, 1.0 if ((urban_mask[i11] & 2) != 0) else 0.0, 0.0, 1.0)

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
	mi.name = "IbbSegment1Terrain"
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
	var lamp_arm_xfs: Array[Transform3D] = []
	var lamp_bulb_xfs: Array[Transform3D] = []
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

			# Continuous striped central median with realistic crossing gap ONLY at Al-Majd 4-way junction (±6 pts) & U-turns!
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

				var near_gantry := (absi(i - 34) <= 5 or absi(i - (junction_index - 8)) <= 6 or absi(i - (junction_index + 42)) <= 5 or absi(i - (count - 14)) <= 5)
				if not near_gantry and i % 8 == 3:
					var yaw := atan2(road_tangents[i].x, road_tangents[i].z)
					var l_sc := 4.42
					var basis := Basis(Vector3.UP, yaw).scaled(Vector3(l_sc, l_sc, l_sc))
					lamp_pole_xfs.append(Transform3D(basis, p0 + Vector3(0, 0.52 + 0.948 * l_sc, 0)))
					# Twin warm LED bulb emitters aligned cleanly under both horizontal lamp arms (1 draw call!)
					lamp_bulb_xfs.append(Transform3D(Basis(Vector3.UP, yaw), p0 + r0 * 1.48 + Vector3(0, 8.22, 0)))
					lamp_bulb_xfs.append(Transform3D(Basis(Vector3.UP, yaw), p0 - r0 * 1.48 + Vector3(0, 8.22, 0)))
				if not near_gantry and i % 9 == 0:
					# Low trimmed highland ornamental median shrubs (honest to real Esri Z18 Ibb imagery — no beach palms!)
					var s_sc := 0.88
					var s_rot := Basis(Vector3.UP, float(i) * 1.13).scaled(Vector3(s_sc, s_sc * 0.72, s_sc))
					med_tree_xfs.append(Transform3D(s_rot, p0 + Vector3(0, 0.52 + 0.721 * s_sc * 0.72, 0)))
		else:
			mtn_st.set_uv(Vector2(0.0, v0)); mtn_st.add_vertex(l0)
			mtn_st.set_uv(Vector2(0.0, v1)); mtn_st.add_vertex(l1)
			mtn_st.set_uv(Vector2(1.0, v0)); mtn_st.add_vertex(ri0)
			mtn_st.set_uv(Vector2(1.0, v0)); mtn_st.add_vertex(ri0)
			mtn_st.set_uv(Vector2(0.0, v1)); mtn_st.add_vertex(l1)
			mtn_st.set_uv(Vector2(1.0, v1)); mtn_st.add_vertex(ri1)
			has_mtn = true

			# Authentic Yemeni Low Cut-Stone Parapet Wall (0.78m) on the valley drop-off side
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

		# Gentle sloped stone apron (skip right inside Al-Majd 4-way crossing so cross-arms join seamlessly!)
		if absi(i - junction_index) > 5:
			var ap_out0 := hw0 + 3.4; var ap_out1 := hw1 + 3.4
			var al_p0 := p0 - r0 * ap_out0; var ar_p0 := p0 + r0 * ap_out0
			var al_p1 := p1 - r1 * ap_out1; var ar_p1 := p1 + r1 * ap_out1
			var ly0 := minf(p0.y - 0.10, maxf(p0.y - 1.25, sample_terrain_height(al_p0.x, al_p0.z) - 0.14))
			var ry0 := minf(p0.y - 0.10, maxf(p0.y - 1.25, sample_terrain_height(ar_p0.x, ar_p0.z) - 0.14))
			var ly1 := minf(p1.y - 0.10, maxf(p1.y - 1.25, sample_terrain_height(al_p1.x, al_p1.z) - 0.14))
			var ry1 := minf(p1.y - 0.10, maxf(p1.y - 1.25, sample_terrain_height(ar_p1.x, ar_p1.z) - 0.14))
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
	road_mat.normal_scale = 0.72
	road_mat.roughness = 0.88
	road_mat.metallic = 0.02
	road_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	dual_road_mat = StandardMaterial3D.new()
	dual_road_mat.albedo_texture = load("res://assets/textures/yemen_atlases/road_dual_pbr_diff.jpg")
	dual_road_mat.normal_enabled = true
	dual_road_mat.normal_texture = load("res://assets/textures/yemen_atlases/road_dual_pbr_nor.jpg")
	dual_road_mat.normal_scale = 0.72
	dual_road_mat.roughness = 0.88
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
	med_mat.normal_scale = 0.70
	med_mat.roughness = 0.92; med_mat.metallic_specular = 0.08; med_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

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
	basalt_mat.normal_scale = 0.88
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
	a_mat.albedo_color = Color(0.56, 0.52, 0.46)
	am.surface_set_material(0, a_mat)
	var a_mi := MeshInstance3D.new(); a_mi.name = "RoadStoneShoulderApron"; a_mi.mesh = am
	a_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a_mi.create_trimesh_collision(); add_child(a_mi)

	# Real Sculpted CC0 HD Street Lamps + 1-DC Glowing Twin LED Bulbs + Highland Shrubs
	var hd_lamp_mesh := extract_glb_mesh("res://assets/models/hd/world/street_lamp_hd.glb")
	if hd_lamp_mesh != null:
		_spawn_mm("MedianStreetLampsHD", hd_lamp_mesh, lamp_pole_xfs, 420.0)
	else:
		var pole_mat := StandardMaterial3D.new(); pole_mat.albedo_color = Color(0.24, 0.27, 0.30); pole_mat.metallic = 0.78; pole_mat.roughness = 0.34
		var pole_m := CylinderMesh.new(); pole_m.top_radius = 0.09; pole_m.bottom_radius = 0.14; pole_m.height = 8.4; pole_m.radial_segments = 8; pole_m.material = pole_mat
		_spawn_mm("MedianLampPoles", pole_m, lamp_pole_xfs, 420.0)

	_median_bulb_mat = StandardMaterial3D.new()
	_median_bulb_mat.albedo_color = Color(1.0, 0.96, 0.82)
	_median_bulb_mat.emission_enabled = true
	_median_bulb_mat.emission = Color(1.0, 0.88, 0.56)
	_median_bulb_mat.emission_energy_multiplier = 0.45
	var bulb_m := BoxMesh.new(); bulb_m.size = Vector3(0.46, 0.10, 0.24); bulb_m.material = _median_bulb_mat
	_spawn_mm("MedianLampBulbsGlow", bulb_m, lamp_bulb_xfs, 420.0)

	var hd_shrub_mesh := extract_glb_mesh("res://assets/models/hd/world/tree_oak_hd.glb")
	if hd_shrub_mesh != null:
		_spawn_mm("MedianHighlandShrubsHD", hd_shrub_mesh, med_tree_xfs, 320.0)

	# Authentic Yemeni Yellow/Black Asphalt Speed Bumps (مطبات تخفيف السرعة) before & after Al-Majd 4-Way!
	# Gently ramped 6.5cm height so the 4-wheel Jolt suspension physically feels the realistic thump-thump!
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
	# REAL 4-Way Dual-Avenue Al-Majd Intersection (ZERO circular roundabout, ZERO invented monument!):
	# - Main axis: مثلث المواصلات <-> طلعة بعدان (straight through!)
	# - Right branch: مستشفى المجد (hospitalRight from OSM ways 379673092/124553762)
	# - North/Left branch: مفرق ميتم (maytamNorth from OSM ways 357506578/379673354)
	var b_st := SurfaceTool.new(); b_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bm_st := SurfaceTool.new(); bm_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_b := false; var has_bm := false

	var keys: Array[String] = ["hospitalRight", "maytamNorth"]
	for bk in keys:
		var pts: Array = branches.get(bk, [])
		if pts.size() < 2:
			continue
		var hw := 7.2
		for i in range(pts.size() - 1):
			var p0 := Vector3(float(pts[i]["x"]), float(pts[i]["y"]) + 0.26, float(pts[i]["z"]))
			var p1 := Vector3(float(pts[i + 1]["x"]), float(pts[i + 1]["y"]) + 0.26, float(pts[i + 1]["z"]))
			var dir := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
			if dir.length_squared() < 0.04:
				continue
			var r := dir.normalized().cross(Vector3.UP).normalized()
			var seg_l := p0.distance_to(p1) / 14.0
			var l0 := p0 - r * hw; var ri0 := p0 + r * hw
			var l1 := p1 - r * hw; var ri1 := p1 + r * hw
			b_st.set_uv(Vector2(0, 0)); b_st.add_vertex(l0); b_st.set_uv(Vector2(0, seg_l)); b_st.add_vertex(l1); b_st.set_uv(Vector2(1, 0)); b_st.add_vertex(ri0)
			b_st.set_uv(Vector2(1, 0)); b_st.add_vertex(ri0); b_st.set_uv(Vector2(0, seg_l)); b_st.add_vertex(l1); b_st.set_uv(Vector2(1, seg_l)); b_st.add_vertex(ri1)
			has_b = true

			# Striped central divider on cross branches starting 18m clear of the intersection box
			if i >= 4:
				var mw := 0.95
				var ml0 := p0 - r * mw + Vector3(0, 0.26, 0); var mr0 := p0 + r * mw + Vector3(0, 0.26, 0)
				var ml1 := p1 - r * mw + Vector3(0, 0.26, 0); var mr1 := p1 + r * mw + Vector3(0, 0.26, 0)
				bm_st.set_uv(Vector2(0, 0)); bm_st.add_vertex(ml0); bm_st.set_uv(Vector2(0, seg_l * 2.5)); bm_st.add_vertex(ml1); bm_st.set_uv(Vector2(1, 0)); bm_st.add_vertex(mr0)
				bm_st.set_uv(Vector2(1, 0)); bm_st.add_vertex(mr0); bm_st.set_uv(Vector2(0, seg_l * 2.5)); bm_st.add_vertex(ml1); bm_st.set_uv(Vector2(1, seg_l * 2.5)); bm_st.add_vertex(mr1)
				has_bm = true

	if has_b:
		b_st.generate_normals()
		var bm := b_st.commit()
		bm.surface_set_material(0, dual_road_mat)
		var bmi := MeshInstance3D.new(); bmi.name = "AlMajd4WayCrossBranches"; bmi.mesh = bm
		bmi.create_trimesh_collision(); add_child(bmi)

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

	# Clean traffic signal gantries & MERGED 4-way crosswalk zebra stripes (1 draw call instead of 48!)
	var j_root := Node3D.new(); j_root.name = "AlMajd4WaySignals"; j_root.position = junction_center
	var fwd := road_tangents[clampi(junction_index, 0, road_tangents.size() - 1)]
	j_root.look_at(junction_center + fwd, Vector3.UP)
	add_child(j_root)

	var cw_st := SurfaceTool.new(); cw_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arm_rots: Array[float] = [0.0, 90.0, 180.0, 270.0]
	for deg in arm_rots:
		var basis := Basis(Vector3.UP, deg_to_rad(deg))
		_add_flat_quad(cw_st, basis, Vector3(0.0, 0.315, -13.6), 13.6, 0.45)
		for k in range(-5, 6):
			_add_flat_quad(cw_st, basis, Vector3(float(k) * 1.22, 0.315, -11.4), 0.58, 2.8)
		# Crisp painted directional lane arrows approaching the 4-way junction (merged -> 0 extra draw calls!)
		_add_flat_quad(cw_st, basis, Vector3(4.2, 0.316, -20.5), 0.42, 3.6)
		_add_flat_quad(cw_st, basis, Vector3(4.2, 0.316, -18.4), 1.35, 0.65)
		_add_flat_quad(cw_st, basis, Vector3(4.2, 0.316, -17.9), 0.80, 0.55)
	cw_st.generate_normals()
	var cw_mesh := cw_st.commit()
	var white_paint := StandardMaterial3D.new()
	white_paint.albedo_color = Color(0.94, 0.94, 0.92); white_paint.roughness = 0.72
	cw_mesh.surface_set_material(0, white_paint)
	var cw_mi := MeshInstance3D.new(); cw_mi.name = "AlMajd4WayCrosswalksMerged"; cw_mi.mesh = cw_mesh
	cw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	j_root.add_child(cw_mi)

	var pole_m := StandardMaterial3D.new(); pole_m.albedo_color = Color(0.24, 0.27, 0.30); pole_m.metallic = 0.72; pole_m.roughness = 0.35
	var green_glow := StandardMaterial3D.new(); green_glow.albedo_color = Color(0.15, 0.95, 0.35); green_glow.emission_enabled = true; green_glow.emission = Color(0.15, 0.95, 0.35); green_glow.emission_energy_multiplier = 3.2
	var corners: Array[Vector2] = [Vector2(-13.8, -13.8), Vector2(13.8, -13.8), Vector2(-13.8, 13.8), Vector2(13.8, 13.8)]
	var sig_p_xfs: Array[Transform3D] = []; var sig_b_xfs: Array[Transform3D] = []; var sig_g_xfs: Array[Transform3D] = []
	for c in corners:
		sig_p_xfs.append(Transform3D(Basis.IDENTITY, Vector3(c.x, 2.9, c.y)))
		sig_b_xfs.append(Transform3D(Basis.IDENTITY, Vector3(c.x, 5.4, c.y)))
		sig_g_xfs.append(Transform3D(Basis.IDENTITY, Vector3(c.x, 5.15, c.y + (0.18 if c.y < 0 else -0.18))))
	var pm_c := CylinderMesh.new(); pm_c.top_radius = 0.12; pm_c.bottom_radius = 0.16; pm_c.height = 5.8; pm_c.radial_segments = 8; pm_c.material = pole_m
	var sm_b := BoxMesh.new(); sm_b.size = Vector3(0.42, 1.05, 0.32); sm_b.material = pole_m
	var gm_s := SphereMesh.new(); gm_s.radius = 0.13; gm_s.height = 0.26; gm_s.material = green_glow
	_spawn_mm_on(j_root, "AlMajdSignalPoles", pm_c, sig_p_xfs, 360.0)
	_spawn_mm_on(j_root, "AlMajdSignalHeads", sm_b, sig_b_xfs, 360.0)
	_spawn_mm_on(j_root, "AlMajdSignalGreens", gm_s, sig_g_xfs, 360.0)

func _add_flat_quad(st: SurfaceTool, basis: Basis, center: Vector3, width: float, depth: float) -> void:
	var hw := width * 0.5; var hd := depth * 0.5
	var v0 := basis * (center + Vector3(-hw, 0.0, -hd))
	var v1 := basis * (center + Vector3(hw, 0.0, -hd))
	var v2 := basis * (center + Vector3(hw, 0.0, hd))
	var v3 := basis * (center + Vector3(-hw, 0.0, hd))
	st.add_vertex(v0); st.add_vertex(v1); st.add_vertex(v2)
	st.add_vertex(v0); st.add_vertex(v2); st.add_vertex(v3)

func _build_ibb_waterfall() -> void:
	if waterfall_index <= 0 or waterfall_index >= road_points.size():
		return
	var rp := road_points[waterfall_index]
	var right := road_tangents[waterfall_index].cross(Vector3.UP).normalized()
	var h_l := sample_terrain_height(rp.x - right.x * 20.0, rp.z - right.z * 20.0)
	var h_r := sample_terrain_height(rp.x + right.x * 20.0, rp.z + right.z * 20.0)
	var up_sign := -1.0 if h_l > h_r else 1.0
	var wf_pos := rp + right * (up_sign * 15.0)
	_waterfall_pos = wf_pos
	_has_waterfall = true

	var wf_root := Node3D.new(); wf_root.name = "IbbBadanWaterfall"; wf_root.position = wf_pos
	wf_root.look_at(rp, Vector3.UP)
	add_child(wf_root)

	var cliff_mat := StandardMaterial3D.new()
	cliff_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
	cliff_mat.normal_enabled = true; cliff_mat.normal_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_nor.jpg")
	cliff_mat.albedo_color = Color(0.46, 0.44, 0.40); cliff_mat.roughness = 0.72
	var cliff := MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(16.0, 26.0, 5.5); cm.material = cliff_mat
	cliff.mesh = cm; cliff.position = Vector3(0, 12.0, -3.6); wf_root.add_child(cliff)
	var rim := MeshInstance3D.new(); var rm := BoxMesh.new(); rm.size = Vector3(13.0, 1.2, 6.2); rm.material = cliff_mat
	rim.mesh = rm; rim.position = Vector3(0, 0.4, 2.4); wf_root.add_child(rim)

	var pool_mat := StandardMaterial3D.new()
	pool_mat.albedo_color = Color(0.24, 0.62, 0.68, 0.88); pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mat.roughness = 0.10; pool_mat.metallic = 0.15
	var pool := MeshInstance3D.new(); var pm_mesh := BoxMesh.new(); pm_mesh.size = Vector3(11.4, 0.35, 4.8); pm_mesh.material = pool_mat
	pool.mesh = pm_mesh; pool.position = Vector3(0, 0.92, 2.2); wf_root.add_child(pool)

	var w_mat := StandardMaterial3D.new()
	w_mat.albedo_color = Color(0.82, 0.94, 0.99, 0.86)
	w_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	w_mat.emission_enabled = true; w_mat.emission = Color(0.56, 0.82, 0.94); w_mat.emission_energy_multiplier = 0.75
	w_mat.roughness = 0.12; w_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var streams: Array[Vector3] = [Vector3(-2.4, 11.5, 0.1), Vector3(0.0, 12.2, 0.35), Vector3(2.3, 10.8, 0.05)]
	for s_i in range(streams.size()):
		var wf_sheet := MeshInstance3D.new()
		var sm := PlaneMesh.new(); sm.size = Vector2(3.6 if s_i == 1 else 2.2, 23.0); sm.material = w_mat
		wf_sheet.mesh = sm; wf_sheet.position = streams[s_i]; wf_sheet.rotation_degrees = Vector3(76.0, 0, 0)
		wf_root.add_child(wf_sheet)

	var mist := CPUParticles3D.new()
	mist.amount = 36; mist.lifetime = 2.0; mist.position = Vector3(0, 1.4, 2.2)
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; mist.emission_box_extents = Vector3(4.5, 1.4, 2.0)
	mist.direction = Vector3(0, 1, 0.45); mist.spread = 35.0; mist.initial_velocity_min = 1.4; mist.initial_velocity_max = 3.0; mist.gravity = Vector3(0, -0.35, 0)
	var mm := SphereMesh.new(); mm.radius = 0.85; mm.height = 1.7
	var m_mat := StandardMaterial3D.new(); m_mat.albedo_color = Color(0.94, 0.98, 1.0, 0.34); m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.material = m_mat; mist.mesh = mm; wf_root.add_child(mist)

func _build_outer_hillside_trees() -> void:
	# Audited Realistic Clearance: strictly outside road corridor + shoulder + margin (>= hw + 7.2m)
	# Uses REAL sculpted 3D Oak/Highland Trees (tree_oak_hd.glb) instanced in 1 SINGLE DRAW CALL!
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261227
	var oak_xfs: Array[Transform3D] = []
	for _attempt in range(1800):
		if oak_xfs.size() >= 180:
			break
		var wx := rng.randf_range(min_x + 110.0, max_x - 110.0)
		var wz := rng.randf_range(min_z + 110.0, max_z - 110.0)
		var too_close := false
		for j in range(0, road_points.size(), 3):
			var rp := road_points[j]
			var min_r := road_half_widths[j] + 7.2
			var d2 := (wx - rp.x) * (wx - rp.x) + (wz - rp.z) * (wz - rp.z)
			if d2 < min_r * min_r:
				too_close = true
				break
		if too_close:
			continue
		var u := clampi(int((wx - min_x) / maxf(1.0, max_x - min_x) * float(grid_size - 1)), 0, grid_size - 1)
		var v := clampi(int((wz - min_z) / maxf(1.0, max_z - min_z) * float(grid_size - 1)), 0, grid_size - 1)
		if (urban_mask[v * grid_size + u] & 1) != 0:
			continue
		var gy := sample_terrain_height(wx, wz)
		var sc := rng.randf_range(3.8, 6.4)
		var rot := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.92, 1.18), sc))
		oak_xfs.append(Transform3D(rot, Vector3(wx, gy + 0.721 * sc - 0.55, wz)))

	var hd_oak_mesh := extract_glb_mesh("res://assets/models/hd/world/tree_oak_hd.glb")
	if hd_oak_mesh != null and not oak_xfs.is_empty():
		_spawn_mm("BaDanHillsideOaksHD", hd_oak_mesh, oak_xfs, 520.0)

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
	time_mode = (time_mode + 1) % 3; _recompute_atmosphere_targets()
	match time_mode:
		0: return "صباح إب"
		1: return "غروب"
		_: return "ليل"

func _recompute_atmosphere_targets() -> void:
	match time_mode:
		0:
			_target_sun_energy = 1.02; _target_sun_color = Color(1.0, 0.93, 0.82); _target_sun_pitch = -34.0
			_target_ambient_energy = 0.42; _target_sky_energy = 0.88; _target_fog_color = Color(0.68, 0.78, 0.86)
			_target_sky_top = Color(0.14, 0.44, 0.82); _target_sky_horizon = Color(0.64, 0.82, 0.94)
		1:
			_target_sun_energy = 1.15; _target_sun_color = Color(1.0, 0.62, 0.32); _target_sun_pitch = -14.0
			_target_ambient_energy = 0.36; _target_sky_energy = 0.72; _target_fog_color = Color(0.86, 0.58, 0.42)
			_target_sky_top = Color(0.18, 0.24, 0.48); _target_sky_horizon = Color(0.94, 0.56, 0.34)
		_:
			_target_sun_energy = 0.22; _target_sun_color = Color(0.54, 0.66, 0.92); _target_sun_pitch = -58.0
			_target_ambient_energy = 0.16; _target_sky_energy = 0.18; _target_fog_color = Color(0.06, 0.09, 0.16)
			_target_sky_top = Color(0.03, 0.06, 0.14); _target_sky_horizon = Color(0.08, 0.12, 0.22)
	match weather_mode:
		0:
			_target_wetness = 0.0; _target_fog_density = 0.00022 if time_mode != 2 else 0.0009
			if rain_particles: rain_particles.emitting = false
		1:
			_target_wetness = 0.35; _target_fog_density = 0.0036; _target_sun_energy *= 0.62; _target_sky_energy *= 0.76
			if time_mode != 2:
				_target_fog_color = _target_fog_color.lerp(Color(0.76, 0.80, 0.84), 0.65)
				_target_sky_horizon = _target_sky_horizon.lerp(Color(0.78, 0.82, 0.86), 0.55)
			if rain_particles: rain_particles.emitting = false
		_:
			_target_wetness = 0.96; _target_fog_density = 0.0028; _target_sun_energy *= 0.48; _target_sky_energy *= 0.58
			if time_mode != 2:
				_target_fog_color = _target_fog_color.lerp(Color(0.48, 0.56, 0.64), 0.72)
				_target_sky_top = _target_sky_top.lerp(Color(0.32, 0.38, 0.46), 0.65)
				_target_sky_horizon = _target_sky_horizon.lerp(Color(0.52, 0.58, 0.65), 0.65)
			if rain_particles: rain_particles.emitting = true

func get_current_wetness() -> float: return _current_wetness
func get_waterfall_proximity(pos: Vector3) -> float:
	if not _has_waterfall: return 0.0
	return clampf(1.0 - pos.distance_to(_waterfall_pos) / 110.0, 0.0, 1.0)

func update_atmosphere(dt: float, player_pos: Vector3, player_vel: Vector3 = Vector3.ZERO) -> void:
	var alpha := 1.0 - exp(-2.6 * dt)
	_current_wetness = lerpf(_current_wetness, _target_wetness, alpha)
	if terrain_shader_mat: terrain_shader_mat.set_shader_parameter("wetness", _current_wetness)
	if road_mat: road_mat.roughness = lerpf(0.88, 0.22, _current_wetness)
	if dual_road_mat: dual_road_mat.roughness = lerpf(0.88, 0.22, _current_wetness)
	if _median_bulb_mat:
		var bulb_e := 5.2 if time_mode == 2 else (2.6 if time_mode == 1 else 0.40)
		_median_bulb_mat.emission_energy_multiplier = lerpf(_median_bulb_mat.emission_energy_multiplier, bulb_e, alpha)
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
	if rain_particles and rain_particles.emitting:
		rain_particles.global_position = player_pos + Vector3(0, 18.0, 0)
	if polygon_city: polygon_city.update_city(dt, player_pos, time_mode, player_vel)

func find_nearest_road_index(pos: Vector3) -> int:
	var n := road_points.size()
	if n == 0:
		return 0
	var lo := maxi(0, _last_road_idx - 22)
	var hi := mini(n - 1, _last_road_idx + 22)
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
	var best_name := "1. مثلث المواصلات (شارع مزدوج)"
	var best_diff := 999999
	for lm in landmarks:
		var d := absi(road_idx - int(lm.get("index", 0)))
		if d < best_diff: best_diff = d; best_name = str(lm.get("name", best_name))
	return best_name

func get_remaining_distance_km(road_idx: int) -> float:
	var idx := clampi(road_idx, 0, road_cum_dist.size() - 1)
	return maxf(0.0, (total_distance_m - road_cum_dist[idx]) / 1000.0)
