class_name IbbPolygonCity
extends Node3D

## Audited Pro Real-OSM Polygon City Builder (400m Spatial Streaming Chunks + 5 Yemeni Styles + Al-Majd 4-Way Signage)
## - Partitions all real OSM building polygons & deduplicated POIs into 400m chunks (~23 chunks)
## - Dynamically toggles chunk visibility within 760m of player car -> low Draw Calls & low RAM on Galaxy S22 Ultra!

class Pedestrian:
	var root: Node3D
	var leg_l: Node3D
	var leg_r: Node3D
	var base_pos: Vector3
	var walk_dir: Vector3
	var phase: float
	var speed: float
	var walk_range: float

var _pedestrians: Array[Pedestrian] = []
var _lamp_bulb_mat: StandardMaterial3D
var _chunk_nodes: Dictionary = {}   # int -> Node3D
var _chunk_centers: Dictionary = {} # int -> Vector3
var active_chunk_count: int = 0
var total_chunk_count: int = 0

func build_segment1(world: YemenWorld, parsed: Dictionary) -> void:
	_lamp_bulb_mat = StandardMaterial3D.new()
	_lamp_bulb_mat.albedo_color = Color(1.0, 0.94, 0.78)
	_lamp_bulb_mat.emission_enabled = true
	_lamp_bulb_mat.emission = Color(1.0, 0.84, 0.48)
	_lamp_bulb_mat.emission_energy_multiplier = 0.55

	_init_streaming_chunks(world)
	_build_side_streets(parsed.get("sideStreets", []))
	_build_continuous_sidewalks_and_lamps(world)
	_build_chunked_osm_buildings(parsed.get("buildings", []))
	_build_hero_landmarks(world)
	_build_real_named_pois(world, parsed.get("pois", []))
	_build_yemeni_pedestrians(world)

func _init_streaming_chunks(world: YemenWorld) -> void:
	var n_chunks := int(world.total_distance_m / 400.0) + 1
	total_chunk_count = n_chunks
	for ch in range(n_chunks):
		var cnode := Node3D.new()
		cnode.name = "CityChunk_%02d" % ch
		add_child(cnode)
		_chunk_nodes[ch] = cnode
		var target_d := (float(ch) + 0.5) * 400.0
		var best_i := 0
		for i in range(world.road_cum_dist.size()):
			best_i = i
			if world.road_cum_dist[i] >= target_d:
				break
		_chunk_centers[ch] = world.road_points[best_i]

func _get_chunk(ch: int) -> Node3D:
	if _chunk_nodes.has(ch):
		return _chunk_nodes[ch]
	return self

func _make_ibb_facade_mat(base_col: Color, band_col: Color, with_shops: bool, modern: bool = false) -> StandardMaterial3D:
	var img := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	var mortar := base_col.darkened(0.14)
	var white_trim := Color(0.95, 0.94, 0.91)
	var win_dark := Color(0.11, 0.15, 0.19)
	var frame_wood := Color(0.32, 0.21, 0.13)
	var qamariya := Color(0.84, 0.88, 0.92)
	var shutter := Color(0.28, 0.34, 0.38)
	var awning_a := Color(0.10, 0.38, 0.24) if with_shops else Color(0.70, 0.20, 0.16)
	var awning_b := Color(0.94, 0.92, 0.88)

	img.fill(base_col)
	for y in range(512):
		if y % 16 == 0:
			for x in range(512): img.set_pixel(x, y, mortar)
		if (y / 16) % 2 == 0:
			for x in range(0, 512, 48): img.set_pixel(x, y, mortar)
		else:
			for x in range(24, 512, 48): img.set_pixel(x, y, mortar)
		if not modern and ((y >= 16 and y <= 26) or (y >= 166 and y <= 178) or (y >= 324 and y <= 336)):
			for x in range(512): img.set_pixel(x, y, band_col)
		if not modern and ((y >= 27 and y <= 34) or (y >= 179 and y <= 185)):
			for x in range(512): img.set_pixel(x, y, white_trim)

	var floor_ys: Array[int] = [56, 206]
	for fy in floor_ys:
		for col in range(3):
			var wx0 := 34 + col * 160
			if not modern:
				for dy in range(-20, 0):
					var hw := int(sqrt(maxf(0.0, 1.0 - pow(float(dy) / 20.0, 2.0))) * 34.0)
					for dx in range(-hw, hw):
						var px := wx0 + 42 + dx; var py := fy + dy
						if px >= 0 and px < 512 and py >= 0 and py < 512:
							img.set_pixel(px, py, white_trim if abs(dx) > hw - 5 or dy < -15 else qamariya)
			for dy in range(0, 74):
				for dx in range(0, 84):
					var is_fr := (dx < 6 or dx >= 78 or dy < 5 or dy >= 69 or (dx >= 40 and dx <= 44))
					img.set_pixel(wx0 + dx, fy + dy, frame_wood if is_fr else win_dark)

	if with_shops:
		for col in range(2):
			var sx0 := 22 + col * 246
			for dy in range(362, 392):
				for dx in range(0, 212):
					img.set_pixel(sx0 + dx, dy, awning_a if ((dx / 18) % 2 == 0) else awning_b)
			for dy in range(392, 508):
				for dx in range(6, 206):
					var c := shutter.darkened(0.16) if (dy % 8 == 0) else shutter
					if col == 0 and dy > 406 and dy < 492 and dx > 28 and dx < 178:
						c = Color(0.92, 0.84, 0.64)
					img.set_pixel(sx0 + dx, dy, c)
	else:
		for col in range(3):
			var wx0 := 34 + col * 160
			for dy in range(374, 444):
				for dx in range(0, 84):
					var is_fr := (dx < 6 or dx >= 78 or dy < 380 or dy >= 438)
					img.set_pixel(wx0 + dx, dy, frame_wood if is_fr else win_dark)

	img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.94
	mat.metallic_specular = 0.12
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func _build_chunked_osm_buildings(buildings: Array) -> void:
	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
	f_mat.albedo_color = Color(0.32, 0.30, 0.28); f_mat.roughness = 0.94; f_mat.metallic_specular = 0.08; f_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
	r_mat.albedo_color = Color(0.56, 0.52, 0.47); r_mat.roughness = 0.95; r_mat.metallic_specular = 0.08; r_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var wall_mats: Array[StandardMaterial3D] = [
		_make_ibb_facade_mat(Color(0.74, 0.65, 0.53), Color(0.28, 0.25, 0.23), true, false),   # 0: Boulevard Commercial Shops
		_make_ibb_facade_mat(Color(0.78, 0.70, 0.57), Color(0.30, 0.26, 0.23), false, false),  # 1: Warm Ochre Limestone Ibb House
		_make_ibb_facade_mat(Color(0.60, 0.55, 0.49), Color(0.24, 0.22, 0.20), false, false),  # 2: Dark Basalt Traditional House
		_make_ibb_facade_mat(Color(0.76, 0.74, 0.69), Color(0.24, 0.34, 0.42), true, true),    # 3: Modern Ibb Concrete / Clinic
		_make_ibb_facade_mat(Color(0.68, 0.58, 0.46), Color(0.36, 0.28, 0.22), false, false),  # 4: Rural Highland Ba'dan Stone House
	]
	for wm in wall_mats:
		wm.cull_mode = BaseMaterial3D.CULL_DISABLED

	var tank_mat := StandardMaterial3D.new(); tank_mat.albedo_color = Color(0.16, 0.17, 0.19); tank_mat.roughness = 0.45
	var tank_m := CylinderMesh.new(); tank_m.top_radius = 0.68; tank_m.bottom_radius = 0.68; tank_m.height = 1.40; tank_m.radial_segments = 8; tank_m.material = tank_mat

	var by_chunk: Dictionary = {}
	for b in buildings:
		var ch: int = int(b.get("ch", 0))
		if not by_chunk.has(ch):
			by_chunk[ch] = []
		by_chunk[ch].append(b)

	for ch_key in by_chunk.keys():
		var ch_id: int = int(ch_key)
		var ch_parent := _get_chunk(ch_id)
		var b_list: Array = by_chunk[ch_key]

		var st_found := SurfaceTool.new(); st_found.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_roof := SurfaceTool.new(); st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_walls: Array[SurfaceTool] = []
		for _k in range(5):
			var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st_walls.append(st)
		var col_st := SurfaceTool.new(); col_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_col := false
		var tank_xfs: Array[Transform3D] = []

		for b in b_list:
			var raw_poly: Array = b["poly"]
			if raw_poly.size() < 3: continue
			var poly2: PackedVector2Array = PackedVector2Array()
			var cx := 0.0; var cz := 0.0
			for pt in raw_poly:
				var vx: float = float(pt[0]); var vz: float = float(pt[1])
				poly2.append(Vector2(vx, vz)); cx += vx; cz += vz
			cx /= float(poly2.size()); cz /= float(poly2.size())

			var f_bot: float = float(b["minY"]) - 2.8
			var f_top: float = float(b["maxY"]) + 0.45
			var h: float = float(b["h"])
			var r_top := f_top + h
			var bkind: String = str(b["k"])
			var style_idx: int = int(b["s"]) % 5
			var rd: float = float(b["rd"])

			var wall_bucket := 0 if bkind == "shop" else (4 if bkind == "rural" else (3 if bkind == "hospital" else (1 + (style_idx % 3))))
			var wst := st_walls[wall_bucket]

			var n := poly2.size()
			for i in range(n):
				var p0 := poly2[i]; var p1 := poly2[(i + 1) % n]
				var u_span := maxf(0.25, p0.distance_to(p1) / 8.5)
				var fb0 := Vector3(p0.x, f_bot, p0.y); var fb1 := Vector3(p1.x, f_bot, p1.y)
				var ft0 := Vector3(p0.x, f_top, p0.y); var ft1 := Vector3(p1.x, f_top, p1.y)
				var vf := maxf(0.3, (f_top - f_bot) / 4.0)
				st_found.set_uv(Vector2(0, vf)); st_found.add_vertex(fb0); st_found.set_uv(Vector2(0, 0)); st_found.add_vertex(ft0); st_found.set_uv(Vector2(u_span, vf)); st_found.add_vertex(fb1)
				st_found.set_uv(Vector2(u_span, vf)); st_found.add_vertex(fb1); st_found.set_uv(Vector2(0, 0)); st_found.add_vertex(ft0); st_found.set_uv(Vector2(u_span, 0)); st_found.add_vertex(ft1)

				var wt0 := Vector3(p0.x, r_top, p0.y); var wt1 := Vector3(p1.x, r_top, p1.y)
				var vw := clampf(h / 10.5, 0.65, 2.2)
				wst.set_uv(Vector2(0, vw)); wst.add_vertex(ft0); wst.set_uv(Vector2(0, 0)); wst.add_vertex(wt0); wst.set_uv(Vector2(u_span, vw)); wst.add_vertex(ft1)
				wst.set_uv(Vector2(u_span, vw)); wst.add_vertex(ft1); wst.set_uv(Vector2(0, 0)); wst.add_vertex(wt0); wst.set_uv(Vector2(u_span, 0)); wst.add_vertex(wt1)

				if rd < 38.0:
					has_col = true
					col_st.add_vertex(fb0); col_st.add_vertex(wt0); col_st.add_vertex(fb1)
					col_st.add_vertex(fb1); col_st.add_vertex(wt0); col_st.add_vertex(wt1)

			var tris := Geometry2D.triangulate_polygon(poly2)
			for ti in range(0, tris.size(), 3):
				var a := poly2[tris[ti]]; var b2 := poly2[tris[ti + 1]]; var c := poly2[tris[ti + 2]]
				st_roof.set_uv(Vector2(a.x * 0.1, a.y * 0.1)); st_roof.add_vertex(Vector3(a.x, r_top, a.y))
				st_roof.set_uv(Vector2(b2.x * 0.1, b2.y * 0.1)); st_roof.add_vertex(Vector3(b2.x, r_top, b2.y))
				st_roof.set_uv(Vector2(c.x * 0.1, c.y * 0.1)); st_roof.add_vertex(Vector3(c.x, r_top, c.y))

			if int(b["id"]) % 5 < 2:
				tank_xfs.append(Transform3D(Basis.IDENTITY, Vector3(cx, r_top + 0.72, cz)))

		st_found.generate_normals(); var fm := st_found.commit()
		if fm.get_surface_count() > 0:
			fm.surface_set_material(0, f_mat)
			var fmi := MeshInstance3D.new(); fmi.mesh = fm; ch_parent.add_child(fmi)
		for k in range(5):
			st_walls[k].generate_normals(); var wm := st_walls[k].commit()
			if wm.get_surface_count() > 0:
				wm.surface_set_material(0, wall_mats[k])
				var wmi := MeshInstance3D.new(); wmi.mesh = wm; ch_parent.add_child(wmi)
		st_roof.generate_normals(); var rm := st_roof.commit()
		if rm.get_surface_count() > 0:
			rm.surface_set_material(0, r_mat)
			var rmi := MeshInstance3D.new(); rmi.mesh = rm; ch_parent.add_child(rmi)
		if not tank_xfs.is_empty():
			var tmm := MultiMesh.new(); tmm.transform_format = MultiMesh.TRANSFORM_3D; tmm.mesh = tank_m; tmm.instance_count = tank_xfs.size()
			for ti in range(tank_xfs.size()): tmm.set_instance_transform(ti, tank_xfs[ti])
			var tmmi := MultiMeshInstance3D.new(); tmmi.multimesh = tmm; ch_parent.add_child(tmmi)
		if has_col:
			var cbody := StaticBody3D.new(); cbody.collision_layer = 2
			var cs := CollisionShape3D.new(); cs.shape = col_st.commit().create_trimesh_shape()
			cbody.add_child(cs); ch_parent.add_child(cbody)

func _build_side_streets(side_streets: Array) -> void:
	if side_streets.is_empty(): return
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ss in side_streets:
		var pts: Array = ss["points"]
		if pts.size() < 2: continue
		var hw: float = float(ss.get("width", 5.6)) * 0.5
		for i in range(pts.size() - 1):
			var p0 := Vector3(float(pts[i]["x"]), float(pts[i]["y"]), float(pts[i]["z"]))
			var p1 := Vector3(float(pts[i + 1]["x"]), float(pts[i + 1]["y"]), float(pts[i + 1]["z"]))
			var dir := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
			if dir.length_squared() < 0.01: continue
			var r := dir.normalized().cross(Vector3.UP).normalized()
			var l0 := p0 - r * hw; var ri0 := p0 + r * hw; var l1 := p1 - r * hw; var ri1 := p1 + r * hw
			st.set_uv(Vector2(0, 0)); st.add_vertex(l0); st.set_uv(Vector2(0, 1)); st.add_vertex(l1); st.set_uv(Vector2(1, 0)); st.add_vertex(ri0)
			st.set_uv(Vector2(1, 0)); st.add_vertex(ri0); st.set_uv(Vector2(0, 1)); st.add_vertex(l1); st.set_uv(Vector2(1, 1)); st.add_vertex(ri1)
	st.generate_normals()
	var m := st.commit()
	if m.get_surface_count() > 0:
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://assets/textures/asphalt_diff.jpg")
		mat.albedo_color = Color(0.42, 0.43, 0.45); mat.roughness = 0.90; mat.metallic_specular = 0.10
		mat.uv1_triplanar = true; mat.uv1_scale = Vector3(0.14, 0.14, 0.14)
		m.surface_set_material(0, mat)
		var mi := MeshInstance3D.new(); mi.name = "RealOSMSideStreets"; mi.mesh = m
		mi.create_trimesh_collision(); add_child(mi)

func _build_continuous_sidewalks_and_lamps(world: YemenWorld) -> void:
	var count := world.road_points.size()
	if count < 2: return
	var sw_st := SurfaceTool.new(); sw_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sw_h := 0.42; var has_sw := false
	var city_end := mini(count - 2, world.dual_end_index + 24)

	for i in range(city_end):
		if absi(i - world.junction_index) <= 6: continue
		var p0 := world.road_points[i]; var p1 := world.road_points[i + 1]
		var r0 := world.road_tangents[i].cross(Vector3.UP).normalized()
		var r1 := world.road_tangents[i + 1].cross(Vector3.UP).normalized()
		var v0 := world.road_cum_dist[i] / 5.5; var v1 := world.road_cum_dist[i + 1] / 5.5
		var hw0 := world.get_road_half_width(i); var hw1 := world.get_road_half_width(i + 1)

		var li0 := p0 - r0 * (hw0 + 0.02) + Vector3(0, sw_h, 0); var lo0 := p0 - r0 * (hw0 + 2.40) + Vector3(0, sw_h, 0)
		var li1 := p1 - r1 * (hw1 + 0.02) + Vector3(0, sw_h, 0); var lo1 := p1 - r1 * (hw1 + 2.40) + Vector3(0, sw_h, 0)
		sw_st.set_uv(Vector2(0, v0)); sw_st.add_vertex(lo0); sw_st.set_uv(Vector2(0, v1)); sw_st.add_vertex(lo1); sw_st.set_uv(Vector2(1, v0)); sw_st.add_vertex(li0)
		sw_st.set_uv(Vector2(1, v0)); sw_st.add_vertex(li0); sw_st.set_uv(Vector2(0, v1)); sw_st.add_vertex(lo1); sw_st.set_uv(Vector2(1, v1)); sw_st.add_vertex(li1)

		var ri0 := p0 + r0 * (hw0 + 0.02) + Vector3(0, sw_h, 0); var ro0 := p0 + r0 * (hw0 + 2.40) + Vector3(0, sw_h, 0)
		var ri1 := p1 + r1 * (hw1 + 0.02) + Vector3(0, sw_h, 0); var ro1 := p1 + r1 * (hw1 + 2.40) + Vector3(0, sw_h, 0)
		sw_st.set_uv(Vector2(1, v0)); sw_st.add_vertex(ri0); sw_st.set_uv(Vector2(1, v1)); sw_st.add_vertex(ri1); sw_st.set_uv(Vector2(0, v0)); sw_st.add_vertex(ro0)
		sw_st.set_uv(Vector2(0, v0)); sw_st.add_vertex(ro0); sw_st.set_uv(Vector2(1, v1)); sw_st.add_vertex(ri1); sw_st.set_uv(Vector2(0, v1)); sw_st.add_vertex(ro1)
		has_sw = true

	if has_sw:
		sw_st.generate_normals(); var sw_mesh := sw_st.commit()
		var curb_img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		curb_img.fill(Color(0.39, 0.36, 0.32))
		for y in range(128):
			var is_w := ((y / 32) % 2 == 0)
			for x in range(106, 128): curb_img.set_pixel(x, y, Color(0.76, 0.73, 0.67) if is_w else Color(0.14, 0.14, 0.14))
			if y % 32 == 0:
				for x in range(106): curb_img.set_pixel(x, y, Color(0.31, 0.29, 0.26))
		curb_img.generate_mipmaps()
		var sw_mat := StandardMaterial3D.new(); sw_mat.albedo_texture = ImageTexture.create_from_image(curb_img)
		sw_mat.roughness = 0.96; sw_mat.metallic_specular = 0.08
		sw_mesh.surface_set_material(0, sw_mat)
		var sw_mi := MeshInstance3D.new(); sw_mi.name = "ContinuousIbbSidewalks"; sw_mi.mesh = sw_mesh
		sw_mi.create_trimesh_collision(); add_child(sw_mi)

	var bollard_xfs: Array[Transform3D] = []
	for i in range(city_end + 8, count - 6, 7):
		var rp := world.road_points[i]; var fwd := world.road_tangents[i]
		var right := fwd.cross(Vector3.UP).normalized(); var yaw := atan2(fwd.x, fwd.z)
		var hw := world.get_road_half_width(i)
		var b_sides: Array[float] = [-1.0, 1.0]
		for bs in b_sides:
			bollard_xfs.append(Transform3D(Basis(Vector3.UP, yaw), rp + right * (bs * (hw + 0.60)) + Vector3(0, 0.68, 0)))
	var bol_mat := StandardMaterial3D.new(); bol_mat.albedo_color = Color(0.80, 0.77, 0.70); bol_mat.roughness = 0.92; bol_mat.metallic_specular = 0.08
	var bol_m := BoxMesh.new(); bol_m.size = Vector3(0.26, 0.88, 0.26); bol_m.material = bol_mat
	_spawn_mm("MountainRoadBollards", bol_m, bollard_xfs)

func _find_straight_index(world: YemenWorld, target_idx: int) -> int:
	var n := world.road_points.size()
	var best_i := clampi(target_idx, 12, n - 12); var best_dot := -1.0
	for off in range(0, 24):
		var cands: Array[int] = [target_idx + off, target_idx - off]
		for ci in cands:
			if ci < 12 or ci > n - 12: continue
			if absi(ci - world.junction_index) <= 7: continue
			var d := world.road_tangents[ci - 4].dot(world.road_tangents[ci + 4])
			if d > best_dot: best_dot = d; best_i = ci
			if d > 0.996: return ci
	return best_i

func _build_hero_landmarks(world: YemenWorld) -> void:
	if world.road_points.size() < 40: return
	var n := world.road_points.size()
	var i_start := _find_straight_index(world, 34)
	# Directional sign strictly IN FRONT of cp2_before_almajd (idx=229) and BEFORE Al-Majd 4-Way (idx=245)!
	var i_before_majd := clampi(world.junction_index - 8, 12, n - 12)
	var i_after_majd := _find_straight_index(world, world.junction_index + 42)
	var i_end := _find_straight_index(world, n - 18)

	_build_overhead_gantry(world, i_start, "مثلث المواصلات • إب", "طوالي تقاطع المجد ← طلعة بعدان ← الميدان")
	_build_overhead_gantry(world, i_before_majd, "تقاطع المجد • إب", "طلعة بعدان طوالي ↑  |  مستشفى المجد يمين →  |  مفرق ميتم شمال ←")
	_build_overhead_gantry(world, i_after_majd, "طلعة بعدان • الشارع المزدوج", "فندق تاج إب ← شلال إب ← رأس النقيل ← الميدان")
	_build_roadside_scenic_sign(world, clampi(world.waterfall_index - 6, 12, n - 12), "شلال إب • منتزه جبل بعدان", "منعطفات النقيل ← رأس النقيل ← الميدان")
	_build_overhead_gantry(world, i_end, "الميدان • بعدان (نهاية المقطع 1)", "طبيع ← نجد العقماء ← الضوج ← شوط الفرس")

func _build_overhead_gantry(world: YemenWorld, road_idx: int, title_txt: String, sub_txt: String) -> void:
	var idx := clampi(road_idx, 0, world.road_points.size() - 1)
	var rp := world.road_points[idx]; var fwd := world.road_tangents[idx]
	var g_root := Node3D.new(); g_root.position = rp; g_root.look_at(rp + fwd, Vector3.UP); add_child(g_root)

	var steel := StandardMaterial3D.new(); steel.albedo_color = Color(0.58, 0.62, 0.66); steel.metallic = 0.65; steel.roughness = 0.42
	var board_m := StandardMaterial3D.new(); board_m.albedo_color = Color(0.03, 0.28, 0.16); board_m.roughness = 0.55
	var trim_gold := StandardMaterial3D.new(); trim_gold.albedo_color = Color(0.92, 0.76, 0.26); trim_gold.roughness = 0.40

	# Stand BOTH gantry legs cleanly outside the sidewalk curb (never in lane or on edge line!)
	var span := world.get_road_half_width(idx) + 2.85
	var pxs: Array[float] = [-span, span]
	for sx in pxs:
		var pil := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.18; pm.bottom_radius = 0.22; pm.height = 8.6; pm.radial_segments = 10; pm.material = steel
		pil.mesh = pm; pil.position = Vector3(sx, 4.3, 0); g_root.add_child(pil)

	var beam := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(span * 2.0 + 0.5, 0.32, 0.32); bm.material = steel
	beam.mesh = bm; beam.position = Vector3(0, 8.10, -0.22); g_root.add_child(beam)

	var sign_w := minf(16.0, span * 1.56)
	var sign_b := MeshInstance3D.new(); var sbm := BoxMesh.new(); sbm.size = Vector3(sign_w, 2.85, 0.22); sbm.material = board_m
	sign_b.mesh = sbm; sign_b.position = Vector3(0, 7.15, 0); g_root.add_child(sign_b)

	var border_top := MeshInstance3D.new(); var btm := BoxMesh.new(); btm.size = Vector3(sign_w + 0.2, 0.14, 0.26); btm.material = trim_gold
	border_top.mesh = btm; border_top.position = Vector3(0, 8.60, 0); g_root.add_child(border_top)

	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var szs: Array[float] = [1.0, -1.0]
	for sz in szs:
		var lbl := Label3D.new()
		lbl.text = title_txt + "\n" + sub_txt
		lbl.font = sign_font; lbl.font_size = 44; lbl.pixel_size = 0.0112
		lbl.modulate = Color(1.0, 0.99, 0.94); lbl.outline_size = 8; lbl.outline_modulate = Color(0.01, 0.10, 0.06)
		lbl.position = Vector3(0, 7.15, sz * 0.15)
		if sz < 0.0: lbl.rotation_degrees = Vector3(0, 180.0, 0)
		g_root.add_child(lbl)

func _build_roadside_scenic_sign(world: YemenWorld, road_idx: int, title_txt: String, sub_txt: String) -> void:
	# Clean single-side roadside scenic sign on uphill shoulder (never spans across tight mountain hairpins!)
	var idx := clampi(road_idx, 0, world.road_points.size() - 1)
	var rp := world.road_points[idx]; var fwd := world.road_tangents[idx]
	var right := fwd.cross(Vector3.UP).normalized()
	var hl := world.sample_terrain_height(rp.x - right.x * 10.0, rp.z - right.z * 10.0)
	var hr := world.sample_terrain_height(rp.x + right.x * 10.0, rp.z + right.z * 10.0)
	var side_s := -1.0 if hl > hr else 1.0
	var hw := world.get_road_half_width(idx)
	var pos := rp + right * (side_s * (hw + 2.6))
	pos.y = maxf(rp.y, world.sample_terrain_height(pos.x, pos.z))

	var s_root := Node3D.new(); s_root.position = pos; s_root.look_at(pos + fwd, Vector3.UP); add_child(s_root)
	var steel := StandardMaterial3D.new(); steel.albedo_color = Color(0.58, 0.62, 0.66); steel.metallic = 0.65; steel.roughness = 0.42
	var board_m := StandardMaterial3D.new(); board_m.albedo_color = Color(0.04, 0.30, 0.18); board_m.roughness = 0.55

	var pxs: Array[float] = [-1.4, 1.4]
	for px in pxs:
		var pil := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.10; pm.bottom_radius = 0.12; pm.height = 4.6; pm.radial_segments = 8; pm.material = steel
		pil.mesh = pm; pil.position = Vector3(px, 2.3, 0); s_root.add_child(pil)

	var sb := MeshInstance3D.new(); var sbm := BoxMesh.new(); sbm.size = Vector3(5.6, 1.85, 0.18); sbm.material = board_m
	sb.mesh = sbm; sb.position = Vector3(0, 4.15, 0); s_root.add_child(sb)

	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var szs: Array[float] = [1.0, -1.0]
	for sz in szs:
		var lbl := Label3D.new()
		lbl.text = title_txt + "\n" + sub_txt
		lbl.font = sign_font; lbl.font_size = 38; lbl.pixel_size = 0.0085
		lbl.modulate = Color(1.0, 0.99, 0.94); lbl.outline_size = 7; lbl.outline_modulate = Color(0.01, 0.10, 0.06)
		lbl.position = Vector3(0, 4.15, sz * 0.12)
		if sz < 0.0: lbl.rotation_degrees = Vector3(0, 180.0, 0)
		s_root.add_child(lbl)

func _build_real_named_pois(world: YemenWorld, raw_pois: Array) -> void:
	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var mosque_white := StandardMaterial3D.new(); mosque_white.albedo_color = Color(0.95, 0.95, 0.92); mosque_white.roughness = 0.72
	var dome_gold := StandardMaterial3D.new(); dome_gold.albedo_color = Color(0.84, 0.70, 0.26); dome_gold.metallic = 0.55; dome_gold.roughness = 0.28
	var fuel_red := StandardMaterial3D.new(); fuel_red.albedo_color = Color(0.80, 0.14, 0.12); fuel_red.roughness = 0.42
	var fuel_white := StandardMaterial3D.new(); fuel_white.albedo_color = Color(0.95, 0.95, 0.94); fuel_white.roughness = 0.50

	for p in raw_pois:
		var pname: String = str(p["name"]); var kind: String = str(p["kind"])
		var px: float = float(p["x"]); var py: float = float(p["y"]); var pz: float = float(p["z"])
		var rd: float = float(p["rd"]); var ri: int = clampi(int(p["ri"]), 0, world.road_points.size() - 1)
		var ch: int = int(p.get("ch", 0))

		var rp := world.road_points[ri]; var fwd := world.road_tangents[ri]
		var right := fwd.cross(Vector3.UP).normalized()
		var side_sign := 1.0 if Vector3(px - rp.x, 0.0, pz - rp.z).dot(right) >= 0.0 else -1.0
		var min_clear := world.get_road_half_width(ri) + 4.8
		var pos := Vector3(px, py, pz)
		if rd < min_clear: pos = rp + right * (side_sign * (min_clear + 1.5))
		if pos.distance_to(world.junction_center) < 20.0: continue

		var poi_root := Node3D.new(); poi_root.position = pos
		_get_chunk(ch).add_child(poi_root)

		var label_y := 6.4
		if kind == "place_of_worship" or "جامع" in pname or "مسجد" in pname:
			label_y = 14.5
			var dome := MeshInstance3D.new(); var dm := SphereMesh.new(); dm.radius = 3.2; dm.height = 4.6; dm.material = dome_gold
			dome.mesh = dm; dome.position = Vector3(0, 6.4, 0); poi_root.add_child(dome)
			var mina := MeshInstance3D.new(); var mm := CylinderMesh.new(); mm.top_radius = 0.65; mm.bottom_radius = 1.0; mm.height = 17.5; mm.material = mosque_white
			mina.mesh = mm; mina.position = Vector3(3.6, 8.75, 3.6); poi_root.add_child(mina)
		elif kind == "fuel" or "محطة" in pname or "مارح" in pname:
			label_y = 7.2
			var canopy := MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(11.0, 1.0, 6.4); cm.material = fuel_red
			canopy.mesh = cm; canopy.position = Vector3(0, 4.8, 0); poi_root.add_child(canopy)
			var pxs: Array[float] = [-3.8, 3.8]
			for cx in pxs:
				var col := MeshInstance3D.new(); var clm := BoxMesh.new(); clm.size = Vector3(0.5, 4.6, 0.5); clm.material = fuel_white
				col.mesh = clm; col.position = Vector3(cx, 2.3, 0); poi_root.add_child(col)

		var badge_col := Color(0.98, 0.96, 0.86); var out_col := Color(0.05, 0.22, 0.14)
		if kind == "hospital" or kind == "clinic": badge_col = Color(0.92, 0.98, 1.0); out_col = Color(0.05, 0.26, 0.52)
		elif kind == "restaurant" or kind == "fuel": badge_col = Color(1.0, 0.92, 0.62); out_col = Color(0.46, 0.10, 0.08)

		var lbl := Label3D.new()
		lbl.text = pname; lbl.font = sign_font; lbl.font_size = 42; lbl.pixel_size = 0.0105
		lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y; lbl.modulate = badge_col
		lbl.outline_size = 7; lbl.outline_modulate = out_col; lbl.position = Vector3(0, label_y, 0)
		poi_root.add_child(lbl)

func _build_yemeni_pedestrians(world: YemenWorld) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 96744
	var skin_mat := StandardMaterial3D.new(); skin_mat.albedo_color = Color(0.76, 0.58, 0.44); skin_mat.roughness = 0.78
	var thobe_colors: Array[Color] = [Color(0.95, 0.94, 0.91), Color(0.86, 0.83, 0.76), Color(0.24, 0.30, 0.38), Color(0.38, 0.24, 0.16)]
	var maawiz_colors: Array[Color] = [Color(0.18, 0.26, 0.36), Color(0.54, 0.18, 0.16), Color(0.16, 0.36, 0.22), Color(0.93, 0.92, 0.88)]
	var shawl_mat := StandardMaterial3D.new(); shawl_mat.albedo_color = Color(0.86, 0.24, 0.20); shawl_mat.roughness = 0.85
	var head_m := SphereMesh.new(); head_m.radius = 0.16; head_m.height = 0.32; head_m.radial_segments = 8; head_m.rings = 5; head_m.material = skin_mat
	var turban_m := CylinderMesh.new(); turban_m.top_radius = 0.17; turban_m.bottom_radius = 0.18; turban_m.height = 0.12; turban_m.radial_segments = 8; turban_m.material = shawl_mat
	var leg_m := BoxMesh.new(); leg_m.size = Vector3(0.14, 0.68, 0.14)

	var count := 0
	var max_i := mini(world.road_points.size() - 6, world.dual_end_index)
	for i in range(12, max_i, 12):
		if absi(i - world.junction_index) <= 9: continue
		if count >= 46: break
		count += 1
		var rp := world.road_points[i]; var fwd := world.road_tangents[i]
		var right := fwd.cross(Vector3.UP).normalized()
		var side := 1.0 if (count % 2 == 0) else -1.0
		var base := rp + right * (side * (world.get_road_half_width(i) + 1.35)) + Vector3(0, 0.42, 0)

		var p_node := Node3D.new(); p_node.position = base; add_child(p_node)
		var top_mat := StandardMaterial3D.new(); top_mat.albedo_color = thobe_colors[count % thobe_colors.size()]; top_mat.roughness = 0.85
		var bot_mat := StandardMaterial3D.new(); bot_mat.albedo_color = maawiz_colors[(count * 3) % maawiz_colors.size()]; bot_mat.roughness = 0.85

		var torso := MeshInstance3D.new(); var tm := BoxMesh.new(); tm.size = Vector3(0.42, 0.62, 0.24); tm.material = top_mat
		torso.mesh = tm; torso.position = Vector3(0, 1.04, 0); p_node.add_child(torso)
		var head := MeshInstance3D.new(); head.mesh = head_m; head.position = Vector3(0, 1.52, 0); p_node.add_child(head)
		var turb := MeshInstance3D.new(); turb.mesh = turban_m; turb.position = Vector3(0, 1.64, 0); p_node.add_child(turb)

		var leg_l := Node3D.new(); leg_l.position = Vector3(-0.11, 0.70, 0); p_node.add_child(leg_l)
		var ml := MeshInstance3D.new(); var lm1 := leg_m.duplicate() as BoxMesh; lm1.material = bot_mat
		ml.mesh = lm1; ml.position = Vector3(0, -0.34, 0); leg_l.add_child(ml)
		var leg_r := Node3D.new(); leg_r.position = Vector3(0.11, 0.70, 0); p_node.add_child(leg_r)
		var mr := MeshInstance3D.new(); var lm2 := leg_m.duplicate() as BoxMesh; lm2.material = bot_mat
		mr.mesh = lm2; mr.position = Vector3(0, -0.34, 0); leg_r.add_child(mr)

		var ped := Pedestrian.new()
		ped.root = p_node; ped.leg_l = leg_l; ped.leg_r = leg_r
		ped.base_pos = base; ped.walk_dir = fwd * (1.0 if count % 3 != 0 else -1.0)
		ped.phase = rng.randf_range(0.0, TAU); ped.speed = rng.randf_range(0.95, 1.45); ped.walk_range = rng.randf_range(4.0, 9.0)
		_pedestrians.append(ped)

func update_city(dt: float, player_pos: Vector3, time_mode: int) -> void:
	# 400m Chunk Streaming: keep ONLY chunks within 760m of car visible (cuts Draw Calls & mobile GPU/RAM load!)
	var act := 0
	for ch_key in _chunk_nodes.keys():
		var cnode: Node3D = _chunk_nodes[ch_key]
		var cpos: Vector3 = _chunk_centers[ch_key]
		var vis := (cpos.distance_squared_to(player_pos) <= 760.0 * 760.0)
		cnode.visible = vis
		if vis: act += 1
	active_chunk_count = act

	if _lamp_bulb_mat:
		var glow := 4.5 if time_mode == 2 else (2.2 if time_mode == 1 else 0.45)
		_lamp_bulb_mat.emission_energy_multiplier = lerpf(_lamp_bulb_mat.emission_energy_multiplier, glow, 1.0 - exp(-3.0 * dt))

	for ped in _pedestrians:
		if ped.base_pos.distance_squared_to(player_pos) > 28000.0: continue
		ped.phase += dt * ped.speed
		var offset := sin(ped.phase * 0.35) * ped.walk_range
		var move_sign := 1.0 if cos(ped.phase * 0.35) >= 0.0 else -1.0
		var pos := ped.base_pos + ped.walk_dir * offset
		ped.root.position = pos
		var look_d := ped.walk_dir * move_sign
		if look_d.length_squared() > 0.001: ped.root.look_at(pos + look_d, Vector3.UP)
		var swing := sin(ped.phase * 4.5) * 0.48
		ped.leg_l.rotation.x = swing; ped.leg_r.rotation.x = -swing

func _spawn_mm(node_name: String, mesh: Mesh, xfs: Array[Transform3D]) -> void:
	if xfs.is_empty(): return
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = xfs.size()
	for i in range(xfs.size()): mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new(); mmi.name = node_name; mmi.multimesh = mm; add_child(mmi)
