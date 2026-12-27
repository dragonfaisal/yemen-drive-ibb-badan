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
var sky_mat: PanoramaSkyMaterial
var world_env: WorldEnvironment
var sun_light: DirectionalLight3D
var rain_particles: GPUParticles3D
var _waterfall_pos: Vector3 = Vector3.ZERO
var _has_waterfall: bool = false

var weather_mode: int = 0
var time_mode: int = 0
var _target_wetness: float = 0.0
var _current_wetness: float = 0.0
var _target_fog_density: float = 0.00018
var _target_fog_color: Color = Color(0.68, 0.78, 0.86)
var _target_sun_energy: float = 1.45
var _target_sun_color: Color = Color(1.0, 0.94, 0.84)
var _target_sun_pitch: float = -38.0
var _target_ambient_energy: float = 0.56
var _target_sky_energy: float = 1.05
var _target_sky_top: Color = Color(0.14, 0.42, 0.78)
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
	sky_mat = PanoramaSkyMaterial.new()
	var hdr_tex: Texture2D = load("res://assets/hdris/ibb_highland_2k.hdr")
	if hdr_tex:
		sky_mat.panorama = hdr_tex
	sky_mat.energy_multiplier = _target_sky_energy
	sky.sky_material = sky_mat
	# CRITICAL FOR 60 FPS ON MOBILE: compute HDRI cubemap radiance ONCE (NEVER PROCESS_MODE_REALTIME!)
	sky.process_mode = Sky.PROCESS_MODE_QUALITY

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.background_energy_multiplier = _target_sky_energy
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = _target_ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.04
	env.tonemap_white = 4.5

	# Crisp color grading (no expensive mobile full-screen bloom pass -> locked 60 FPS!)
	env.glow_enabled = false
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.02
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.05

	# Authentic misty Jabal Ba'dan atmospheric aerial-perspective haze (balanced so lush green mountains stay rich!)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = _target_fog_color
	env.fog_light_energy = 1.0
	env.fog_density = 0.00018
	env.fog_aerial_perspective = 0.30
	env.fog_sky_affect = 0.16

	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.light_color = _target_sun_color
	sun_light.light_energy = _target_sun_energy
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 125.0
	sun_light.directional_shadow_blend_splits = false
	sun_light.shadow_blur = 1.2
	sun_light.shadow_bias = 0.04
	sun_light.rotation_degrees = Vector3(_target_sun_pitch, -42.0, 0.0)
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

			var c00 := Color(1.0 if ((urban_mask[i00] & 1) != 0) else 0.0, 0.0, 0.0, 1.0)
			var c10 := Color(1.0 if ((urban_mask[i10] & 1) != 0) else 0.0, 0.0, 0.0, 1.0)
			var c01 := Color(1.0 if ((urban_mask[i01] & 1) != 0) else 0.0, 0.0, 0.0, 1.0)
			var c11 := Color(1.0 if ((urban_mask[i11] & 1) != 0) else 0.0, 0.0, 0.0, 1.0)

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
	terrain_shader_mat.set_shader_parameter("grass_albedo", load("res://assets/textures/alpine_grass_diff.jpg"))
	terrain_shader_mat.set_shader_parameter("grass_normal", load("res://assets/textures/alpine_grass_nor.jpg"))
	terrain_shader_mat.set_shader_parameter("soil_albedo", load("res://assets/textures/pbr_yemen/ibb_terrace_soil_diff.jpg"))
	terrain_shader_mat.set_shader_parameter("soil_normal", load("res://assets/textures/pbr_yemen/ibb_terrace_soil_nor.jpg"))
	terrain_shader_mat.set_shader_parameter("basalt_albedo", load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg"))
	terrain_shader_mat.set_shader_parameter("basalt_normal", load("res://assets/textures/pbr_yemen/ibb_basalt_nor.jpg"))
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

				if i % 7 == 3:
					var yaw := atan2(road_tangents[i].x, road_tangents[i].z)
					var basis := Basis(Vector3.UP, yaw)
					lamp_pole_xfs.append(Transform3D(basis, p0 + Vector3(0, 4.4, 0)))
					lamp_arm_xfs.append(Transform3D(basis, p0 + Vector3(0, 8.2, 0)))
					lamp_bulb_xfs.append(Transform3D(basis, p0 + Vector3(0, 8.08, 0) + r0 * 1.45))
					lamp_bulb_xfs.append(Transform3D(basis, p0 + Vector3(0, 8.08, 0) - r0 * 1.45))
				if i % 9 == 0:
					med_tree_xfs.append(Transform3D(Basis.IDENTITY, p0 + Vector3(0, 0.56, 0)))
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
	road_mat.normal_scale = 0.80
	road_mat.roughness_texture = load("res://assets/textures/yemen_atlases/road_mountain_pbr_rough.jpg")
	road_mat.roughness = 0.88
	road_mat.metallic = 0.02
	road_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	dual_road_mat = StandardMaterial3D.new()
	dual_road_mat.albedo_texture = load("res://assets/textures/yemen_atlases/road_dual_pbr_diff.jpg")
	dual_road_mat.normal_enabled = true
	dual_road_mat.normal_texture = load("res://assets/textures/yemen_atlases/road_dual_pbr_nor.jpg")
	dual_road_mat.normal_scale = 0.80
	dual_road_mat.roughness_texture = load("res://assets/textures/yemen_atlases/road_dual_pbr_rough.jpg")
	dual_road_mat.roughness = 0.88
	dual_road_mat.metallic = 0.02
	dual_road_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	if has_dual:
		dual_st.generate_normals()
		var dm := dual_st.commit()
		dm.surface_set_material(0, dual_road_mat)
		var d_mi := MeshInstance3D.new(); d_mi.name = "DualCarriagewayBoulevard"; d_mi.mesh = dm
		d_mi.create_trimesh_collision(); add_child(d_mi)

	if has_mtn:
		mtn_st.generate_normals()
		var mm := mtn_st.commit()
		mm.surface_set_material(0, road_mat)
		var m_mi := MeshInstance3D.new(); m_mi.name = "MountainPassHighway"; m_mi.mesh = mm
		m_mi.create_trimesh_collision(); add_child(m_mi)

	var med_mat := StandardMaterial3D.new()
	med_mat.albedo_texture = load("res://assets/textures/yemen_atlases/ibb_median_pbr_diff.jpg")
	med_mat.normal_enabled = true
	med_mat.normal_texture = load("res://assets/textures/yemen_atlases/ibb_median_pbr_nor.jpg")
	med_mat.normal_scale = 0.75
	med_mat.roughness_texture = load("res://assets/textures/yemen_atlases/ibb_median_pbr_rough.jpg")
	med_mat.roughness = 0.92; med_mat.metallic_specular = 0.08; med_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	if has_med:
		med_st.generate_normals()
		var med_m := med_st.commit()
		med_m.surface_set_material(0, med_mat)
		var med_mi := MeshInstance3D.new(); med_mi.name = "CentralMedianIsland"; med_mi.mesh = med_m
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
	basalt_mat.normal_scale = 0.95
	basalt_mat.roughness_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_rough.jpg")
	basalt_mat.albedo_color = Color(0.84, 0.80, 0.74); basalt_mat.roughness = 0.94; basalt_mat.metallic_specular = 0.08; basalt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	if has_wall:
		wall_st.generate_normals()
		var wm := wall_st.commit()
		wm.surface_set_material(0, basalt_mat)
		var w_mi := MeshInstance3D.new(); w_mi.name = "MountainStoneParapetWall"; w_mi.mesh = wm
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
	a_mi.create_trimesh_collision(); add_child(a_mi)

	# Double-arm boulevard median lamps & REAL botanical leafy median trees (ZERO lollipop spheres!)
	var pole_mat := StandardMaterial3D.new(); pole_mat.albedo_color = Color(0.24, 0.27, 0.30); pole_mat.metallic = 0.78; pole_mat.roughness = 0.34
	var pole_m := CylinderMesh.new(); pole_m.top_radius = 0.09; pole_m.bottom_radius = 0.14; pole_m.height = 8.4; pole_m.radial_segments = 8; pole_m.material = pole_mat
	_spawn_mm("MedianLampPoles", pole_m, lamp_pole_xfs)

	var arm_m := BoxMesh.new(); arm_m.size = Vector3(3.2, 0.11, 0.11); arm_m.material = pole_mat
	_spawn_mm("MedianLampArms", arm_m, lamp_arm_xfs)

	var bulb_mat := StandardMaterial3D.new(); bulb_mat.albedo_color = Color(1.0, 0.95, 0.80); bulb_mat.emission_enabled = true; bulb_mat.emission = Color(1.0, 0.86, 0.56); bulb_mat.emission_energy_multiplier = 1.6
	var bulb_m := BoxMesh.new(); bulb_m.size = Vector3(0.55, 0.13, 0.26); bulb_m.material = bulb_mat
	_spawn_mm("MedianLampBulbs", bulb_m, lamp_bulb_xfs)

	var tr_mat := StandardMaterial3D.new(); tr_mat.albedo_color = Color(0.28, 0.20, 0.13); tr_mat.roughness = 0.94
	var tr_m := CylinderMesh.new(); tr_m.top_radius = 0.08; tr_m.bottom_radius = 0.13; tr_m.height = 2.3; tr_m.radial_segments = 7; tr_m.material = tr_mat
	var canopy_mesh := _create_botanical_tree_canopy_mesh()
	var tr_xfs: Array[Transform3D] = []; var lf_xfs: Array[Transform3D] = []
	for k in range(med_tree_xfs.size()):
		var xf := med_tree_xfs[k]
		var rot_y := float(k) * 1.37
		tr_xfs.append(Transform3D(Basis(Vector3.UP, rot_y), xf.origin + Vector3(0, 1.15, 0)))
		lf_xfs.append(Transform3D(Basis(Vector3.UP, rot_y), xf.origin + Vector3(0, 2.55, 0)))
	_spawn_mm("MedianTreeTrunks", tr_m, tr_xfs)
	_spawn_mm("MedianTreeBotanicalCrowns", canopy_mesh, lf_xfs)

func _create_botanical_tree_canopy_mesh() -> ArrayMesh:
	# Multi-plane crossed botanical foliage cluster using foliage_yemen_tree.png (real leaves, crisp silhouette!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var planes: Array[Dictionary] = [
		{"ang": 0.0, "y": 0.0, "w": 1.35, "h": 1.45},
		{"ang": 1.047, "y": 0.08, "w": 1.32, "h": 1.40},
		{"ang": 2.094, "y": -0.04, "w": 1.30, "h": 1.38},
		{"ang": 0.52, "y": 0.55, "w": 1.05, "h": 1.05},
		{"ang": 2.62, "y": 0.55, "w": 1.05, "h": 1.05},
	]
	for pl in planes:
		var ang: float = float(pl["ang"]); var cy: float = float(pl["y"])
		var hw: float = float(pl["w"]); var hh: float = float(pl["h"])
		var rx := cos(ang) * hw; var rz := sin(ang) * hw
		var b0 := Vector3(-rx, cy - hh * 0.5, -rz); var b1 := Vector3(rx, cy - hh * 0.5, rz)
		var t0 := Vector3(-rx, cy + hh * 0.5, -rz); var t1 := Vector3(rx, cy + hh * 0.5, rz)
		st.set_uv(Vector2(0, 1)); st.add_vertex(b0); st.set_uv(Vector2(0, 0)); st.add_vertex(t0); st.set_uv(Vector2(1, 1)); st.add_vertex(b1)
		st.set_uv(Vector2(1, 1)); st.add_vertex(b1); st.set_uv(Vector2(0, 0)); st.add_vertex(t0); st.set_uv(Vector2(1, 0)); st.add_vertex(t1)
	st.generate_normals()
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/yemen_atlases/foliage_yemen_tree.png")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.45
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.86
	mat.backlight_enabled = true
	mat.backlight = Color(0.24, 0.36, 0.16)
	m.surface_set_material(0, mat)
	return m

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

	# Clean traffic signal gantries & painted 4-way crosswalk zebra stripes on Al-Majd 4-Way Intersection (NOT a roundabout!)
	var j_root := Node3D.new(); j_root.name = "AlMajd4WaySignals"; j_root.position = junction_center
	var fwd := road_tangents[clampi(junction_index, 0, road_tangents.size() - 1)]
	j_root.look_at(junction_center + fwd, Vector3.UP)
	add_child(j_root)

	var white_paint := StandardMaterial3D.new()
	white_paint.albedo_color = Color(0.94, 0.94, 0.92); white_paint.roughness = 0.72
	var stripe_m := BoxMesh.new(); stripe_m.size = Vector3(0.58, 0.03, 2.8); stripe_m.material = white_paint
	var stop_m := BoxMesh.new(); stop_m.size = Vector3(13.6, 0.03, 0.45); stop_m.material = white_paint
	var arm_rots: Array[float] = [0.0, 90.0, 180.0, 270.0]
	for deg in arm_rots:
		var arm_n := Node3D.new(); arm_n.rotation_degrees = Vector3(0, deg, 0); j_root.add_child(arm_n)
		var sb := MeshInstance3D.new(); sb.mesh = stop_m; sb.position = Vector3(0.0, 0.31, -13.6); arm_n.add_child(sb)
		for k in range(-5, 6):
			var zb := MeshInstance3D.new(); zb.mesh = stripe_m; zb.position = Vector3(float(k) * 1.22, 0.31, -11.4); arm_n.add_child(zb)

	var pole_m := StandardMaterial3D.new(); pole_m.albedo_color = Color(0.24, 0.27, 0.30); pole_m.metallic = 0.72; pole_m.roughness = 0.35
	var green_glow := StandardMaterial3D.new(); green_glow.albedo_color = Color(0.15, 0.95, 0.35); green_glow.emission_enabled = true; green_glow.emission = Color(0.15, 0.95, 0.35); green_glow.emission_energy_multiplier = 3.2
	var corners: Array[Vector2] = [Vector2(-10.5, -10.5), Vector2(10.5, -10.5), Vector2(-10.5, 10.5), Vector2(10.5, 10.5)]
	for c in corners:
		var p := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.12; pm.bottom_radius = 0.16; pm.height = 5.8; pm.radial_segments = 8; pm.material = pole_m
		p.mesh = pm; p.position = Vector3(c.x, 2.9, c.y); j_root.add_child(p)
		var sig := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(0.42, 1.05, 0.32); sm.material = pole_m
		sig.mesh = sm; sig.position = Vector3(c.x, 5.4, c.y); j_root.add_child(sig)
		var gl := MeshInstance3D.new(); var gm := SphereMesh.new(); gm.radius = 0.13; gm.height = 0.26; gm.material = green_glow
		gl.mesh = gm; gl.position = Vector3(c.x, 5.15, c.y + (0.18 if c.y < 0 else -0.18)); j_root.add_child(gl)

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

	# Sculpted dark volcanic basalt cliff ledge behind Shalal Ibb + stone viewing basin
	var cliff_mat := StandardMaterial3D.new()
	cliff_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
	cliff_mat.normal_enabled = true; cliff_mat.normal_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_nor.jpg")
	cliff_mat.albedo_color = Color(0.46, 0.44, 0.40); cliff_mat.roughness = 0.72
	var cliff := MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(16.0, 26.0, 5.5); cm.material = cliff_mat
	cliff.mesh = cm; cliff.position = Vector3(0, 12.0, -3.6); wf_root.add_child(cliff)
	var rim := MeshInstance3D.new(); var rm := BoxMesh.new(); rm.size = Vector3(13.0, 1.2, 6.2); rm.material = cliff_mat
	rim.mesh = rm; rim.position = Vector3(0, 0.4, 2.4); wf_root.add_child(rim)

	# Foaming turquoise pool + multi-tiered cascading water ribbons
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

	var mist := GPUParticles3D.new()
	mist.amount = 75; mist.lifetime = 2.4; mist.position = Vector3(0, 1.4, 2.2)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; pm.emission_box_extents = Vector3(5.0, 1.6, 2.4)
	pm.direction = Vector3(0, 1, 0.45); pm.spread = 38.0; pm.initial_velocity_min = 1.4; pm.initial_velocity_max = 3.4; pm.gravity = Vector3(0, -0.35, 0)
	mist.process_material = pm
	var mm := SphereMesh.new(); mm.radius = 0.85; mm.height = 1.7
	var m_mat := StandardMaterial3D.new(); m_mat.albedo_color = Color(0.94, 0.98, 1.0, 0.34); m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.material = m_mat; mist.draw_pass_1 = mm; wf_root.add_child(mist)

func _build_outer_hillside_trees() -> void:
	# Audited Realistic Clearance: strictly outside road corridor + shoulder + margin (>= hw + 6.8m) -> lush Ba'dan slopes, 0 trees on road!
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261227
	var tr_xfs: Array[Transform3D] = []
	var lf_xfs: Array[Transform3D] = []
	for _attempt in range(1800):
		if tr_xfs.size() >= 360:
			break
		var wx := rng.randf_range(min_x + 120.0, max_x - 120.0)
		var wz := rng.randf_range(min_z + 120.0, max_z - 120.0)
		var too_close := false
		for j in range(0, road_points.size(), 3):
			var rp := road_points[j]
			var min_r := road_half_widths[j] + 6.8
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
		var sc := rng.randf_range(1.6, 2.9)
		var rot := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.25), sc))
		tr_xfs.append(Transform3D(rot, Vector3(wx, gy + 1.0 * sc - 0.35, wz)))
		lf_xfs.append(Transform3D(rot, Vector3(wx, gy + 2.35 * sc - 0.35, wz)))

	var tr_mat := StandardMaterial3D.new(); tr_mat.albedo_color = Color(0.26, 0.19, 0.12); tr_mat.roughness = 0.94
	var tr_m := CylinderMesh.new(); tr_m.top_radius = 0.10; tr_m.bottom_radius = 0.18; tr_m.height = 2.4; tr_m.radial_segments = 6; tr_m.material = tr_mat
	var canopy_m := _create_botanical_tree_canopy_mesh()

	if not tr_xfs.is_empty():
		var tmm := MultiMesh.new(); tmm.transform_format = MultiMesh.TRANSFORM_3D; tmm.mesh = tr_m; tmm.instance_count = tr_xfs.size()
		for i in range(tr_xfs.size()): tmm.set_instance_transform(i, tr_xfs[i])
		var tmmi := MultiMeshInstance3D.new(); tmmi.name = "BaDanHillsideTreeTrunks"; tmmi.multimesh = tmm; tmmi.visibility_range_end = 560.0; tmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tmmi)

		var lmm := MultiMesh.new(); lmm.transform_format = MultiMesh.TRANSFORM_3D; lmm.mesh = canopy_m; lmm.instance_count = lf_xfs.size()
		for i in range(lf_xfs.size()): lmm.set_instance_transform(i, lf_xfs[i])
		var lmmi := MultiMeshInstance3D.new(); lmmi.name = "BaDanHillsideTreeCanopies"; lmmi.multimesh = lmm; lmmi.visibility_range_end = 620.0; lmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lmmi)

func _spawn_mm(node_name: String, mesh: Mesh, xfs: Array[Transform3D]) -> void:
	if xfs.is_empty(): return
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = xfs.size()
	for i in range(xfs.size()): mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new(); mmi.name = node_name; mmi.multimesh = mm; add_child(mmi)

func _build_rain_system() -> void:
	rain_particles = GPUParticles3D.new(); rain_particles.name = "IbbMonsoonRain"
	rain_particles.amount = 420; rain_particles.lifetime = 0.9; rain_particles.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; pm.emission_box_extents = Vector3(26.0, 2.0, 26.0)
	pm.direction = Vector3(-0.15, -1.0, 0.0); pm.initial_velocity_min = 24.0; pm.initial_velocity_max = 32.0; pm.gravity = Vector3(0, -14.0, 0)
	rain_particles.process_material = pm
	var bm := BoxMesh.new(); bm.size = Vector3(0.03, 0.85, 0.03)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.84, 0.92, 0.98, 0.50); mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = mat; rain_particles.draw_pass_1 = bm; add_child(rain_particles)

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
			_target_sun_energy = 1.45; _target_sun_color = Color(1.0, 0.94, 0.84); _target_sun_pitch = -38.0
			_target_ambient_energy = 0.56; _target_sky_energy = 1.05; _target_fog_color = Color(0.68, 0.78, 0.86)
		1:
			_target_sun_energy = 1.15; _target_sun_color = Color(1.0, 0.62, 0.32); _target_sun_pitch = -14.0
			_target_ambient_energy = 0.36; _target_sky_energy = 0.65; _target_fog_color = Color(0.86, 0.58, 0.42)
		_:
			_target_sun_energy = 0.22; _target_sun_color = Color(0.54, 0.66, 0.92); _target_sun_pitch = -58.0
			_target_ambient_energy = 0.16; _target_sky_energy = 0.12; _target_fog_color = Color(0.06, 0.09, 0.16)
	match weather_mode:
		0:
			_target_wetness = 0.0; _target_fog_density = 0.00018 if time_mode != 2 else 0.0009
			if rain_particles: rain_particles.emitting = false
		1:
			_target_wetness = 0.35; _target_fog_density = 0.0036; _target_sun_energy *= 0.62; _target_sky_energy *= 0.76
			if time_mode != 2: _target_fog_color = _target_fog_color.lerp(Color(0.76, 0.80, 0.84), 0.65)
			if rain_particles: rain_particles.emitting = false
		_:
			_target_wetness = 0.96; _target_fog_density = 0.0028; _target_sun_energy *= 0.48; _target_sky_energy *= 0.58
			if time_mode != 2: _target_fog_color = _target_fog_color.lerp(Color(0.48, 0.56, 0.64), 0.72)
			if rain_particles: rain_particles.emitting = true

func get_current_wetness() -> float: return _current_wetness
func get_waterfall_proximity(pos: Vector3) -> float:
	if not _has_waterfall: return 0.0
	return clampf(1.0 - pos.distance_to(_waterfall_pos) / 110.0, 0.0, 1.0)

func update_atmosphere(dt: float, player_pos: Vector3) -> void:
	var alpha := 1.0 - exp(-2.6 * dt)
	_current_wetness = lerpf(_current_wetness, _target_wetness, alpha)
	if terrain_shader_mat: terrain_shader_mat.set_shader_parameter("wetness", _current_wetness)
	if road_mat: road_mat.roughness = lerpf(0.88, 0.22, _current_wetness)
	if dual_road_mat: dual_road_mat.roughness = lerpf(0.88, 0.22, _current_wetness)
	if sky_mat:
		sky_mat.energy_multiplier = lerpf(sky_mat.energy_multiplier, _target_sky_energy, alpha)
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
	if rain_particles: rain_particles.global_position = player_pos + Vector3(0, 18.0, 0)
	if polygon_city: polygon_city.update_city(dt, player_pos, time_mode)

func find_nearest_road_index(pos: Vector3) -> int:
	var best_idx := 0; var best_d2 := 1e12
	for i in range(road_points.size()):
		var rp := road_points[i]
		var d2 := (pos.x - rp.x) * (pos.x - rp.x) + (pos.z - rp.z) * (pos.z - rp.z)
		if d2 < best_d2: best_d2 = d2; best_idx = i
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
