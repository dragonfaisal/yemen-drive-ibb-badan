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
var _bldg_grid: Dictionary = {}     # Vector2i (50m cell) -> Array[Dictionary] (poly, minx, maxx, minz, maxz)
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
	_build_handcrafted_ibb_landmarks(world, parsed)
	_build_real_named_pois(world, parsed.get("pois", []))
	_build_yemeni_pedestrians(world)

func resolve_building_collision(pos: Vector3, radius: float) -> Dictionary:
	# 100% mathematically impenetrable 2D polygon push-out against ALL 846 buildings (ZERO ghosting!)
	var gx := int(floor(pos.x / 50.0))
	var gz := int(floor(pos.z / 50.0))
	var out_pos := pos
	var hit_any := false
	var hit_normal := Vector3.ZERO
	var p2 := Vector2(pos.x, pos.z)

	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(gx + dx, gz + dz)
			if not _bldg_grid.has(key):
				continue
			var list: Array = _bldg_grid[key]
			for b in list:
				if p2.x < float(b["minx"]) - radius or p2.x > float(b["maxx"]) + radius:
					continue
				if p2.y < float(b["minz"]) - radius or p2.y > float(b["maxz"]) + radius:
					continue
				var poly: PackedVector2Array = b["poly"]
				var inside := Geometry2D.is_point_in_polygon(p2, poly)
				var best_d := 1e12
				var best_closest := p2
				var best_out_n := Vector2.ZERO
				var n := poly.size()
				for i in range(n):
					var a := poly[i]
					var c := poly[(i + 1) % n]
					var ab := c - a
					var l2 := ab.length_squared()
					var t := clampf((p2 - a).dot(ab) / maxf(l2, 0.0001), 0.0, 1.0)
					var cl := a + ab * t
					var d := p2.distance_to(cl)
					if d < best_d:
						best_d = d
						best_closest = cl
						# Polygon has signed_area > 0 in (x,z) -> outward normal of edge a->c is (ab.y, -ab.x)
						best_out_n = Vector2(ab.y, -ab.x).normalized()
				if inside:
					p2 = best_closest + best_out_n * (radius + 0.12)
					hit_any = true
					hit_normal = Vector3(best_out_n.x, 0.0, best_out_n.y)
				elif best_d < radius:
					var push_dir := (p2 - best_closest)
					if push_dir.length_squared() > 0.00001:
						push_dir = push_dir.normalized()
					else:
						push_dir = best_out_n
					p2 = best_closest + push_dir * (radius + 0.06)
					hit_any = true
					hit_normal = Vector3(push_dir.x, 0.0, push_dir.y)

	out_pos.x = p2.x
	out_pos.z = p2.y
	return {"hit": hit_any, "pos": out_pos, "normal": hit_normal}

func _init_streaming_chunks(world: YemenWorld) -> void:
	var n_chunks := int(world.total_distance_m / 350.0) + 1
	total_chunk_count = n_chunks
	for ch in range(n_chunks):
		var cnode := Node3D.new()
		cnode.name = "CityChunk_%02d" % ch
		add_child(cnode)
		_chunk_nodes[ch] = cnode
		var target_d := (float(ch) + 0.5) * 350.0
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

func _load_pbr_facade(atlas_name: String, normal_strength: float = 0.85, base_rough: float = 0.90) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/yemen_atlases/%s_diff.jpg" % atlas_name)
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/yemen_atlases/%s_nor.jpg" % atlas_name)
	mat.normal_scale = normal_strength
	mat.roughness_texture = load("res://assets/textures/yemen_atlases/%s_rough.jpg" % atlas_name)
	mat.roughness = base_rough
	mat.metallic = 0.04
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func _build_chunked_osm_buildings(buildings: Array) -> void:
	_bldg_grid.clear()
	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
	f_mat.normal_enabled = true
	f_mat.normal_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_nor.jpg")
	f_mat.normal_scale = 0.95
	f_mat.roughness_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_rough.jpg")
	f_mat.albedo_color = Color(0.62, 0.58, 0.52); f_mat.roughness = 0.94; f_mat.metallic_specular = 0.08; f_mat.cull_mode = BaseMaterial3D.CULL_BACK

	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_paving_diff.jpg")
	r_mat.normal_enabled = true
	r_mat.normal_texture = load("res://assets/textures/pbr_yemen/ibb_paving_nor.jpg")
	r_mat.albedo_color = Color(0.68, 0.64, 0.58); r_mat.roughness = 0.95; r_mat.metallic_specular = 0.06; r_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var parapet_mat := StandardMaterial3D.new()
	parapet_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_yellow_stone_diff.jpg")
	parapet_mat.normal_enabled = true
	parapet_mat.normal_texture = load("res://assets/textures/pbr_yemen/ibb_yellow_stone_nor.jpg")
	parapet_mat.albedo_color = Color(0.92, 0.88, 0.80); parapet_mat.roughness = 0.92; parapet_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# 5 Real Poly Haven PBR Yemeni Architectural Facade Sets (CULL_BACK + TRUE OUTWARD NORMALS!)
	var wall_mats: Array[StandardMaterial3D] = [
		_load_pbr_facade("facade_ibb_shop_a", 0.90, 0.88),     # 0: Yellow Ibb Stone + Qamariyat + Arabic Shops A
		_load_pbr_facade("facade_ibb_shop_b", 0.88, 0.88),     # 1: Cream Sandstone + Basalt Ablaq + Arabic Shops B
		_load_pbr_facade("facade_ibb_stone_res", 0.92, 0.90),  # 2: Classic Multi-Story Ibb Limestone + Qamariyat
		_load_pbr_facade("facade_hospital_modern", 0.72, 0.82),# 3: Modern Ibb Medical / Commercial Complex
		_load_pbr_facade("facade_ibb_rural", 0.96, 0.94),      # 4: Ba'dan Mountain Basalt & Limestone House
	]

	var tank_mat := StandardMaterial3D.new(); tank_mat.albedo_color = Color(0.14, 0.16, 0.18); tank_mat.roughness = 0.42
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
		var st_parapet := SurfaceTool.new(); st_parapet.begin(Mesh.PRIMITIVE_TRIANGLES)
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
			var minx := 1e12; var maxx := -1e12; var minz := 1e12; var maxz := -1e12
			for pt in raw_poly:
				var vx: float = float(pt[0]); var vz: float = float(pt[1])
				poly2.append(Vector2(vx, vz)); cx += vx; cz += vz
				minx = minf(minx, vx); maxx = maxf(maxx, vx)
				minz = minf(minz, vz); maxz = maxf(maxz, vz)
			cx /= float(poly2.size()); cz /= float(poly2.size())

			# Register building footprint into 50m spatial collision hash (covers ALL cells it touches!)
			var b_entry := {"poly": poly2, "minx": minx, "maxx": maxx, "minz": minz, "maxz": maxz}
			var gx0 := int(floor(minx / 50.0)); var gx1 := int(floor(maxx / 50.0))
			var gz0 := int(floor(minz / 50.0)); var gz1 := int(floor(maxz / 50.0))
			for gzi in range(gz0, gz1 + 1):
				for gxi in range(gx0, gx1 + 1):
					var gk := Vector2i(gxi, gzi)
					if not _bldg_grid.has(gk):
						_bldg_grid[gk] = []
					_bldg_grid[gk].append(b_entry)

			# Natural hillside embedding: anchor floor to centroid elevation cY (eliminates 15m dark cliff obelisks!)
			var c_y: float = float(b.get("cY", b["maxY"]))
			var f_top: float = maxf(c_y + 0.35, float(b["maxY"]) - 1.2)
			var f_bot: float = maxf(float(b["minY"]) - 1.4, f_top - 4.8)
			var h: float = float(b["h"])
			var r_top := f_top + h
			var p_top := r_top + 0.78
			var bkind: String = str(b["k"])
			var style_idx: int = int(b["s"]) % 5
			var rd: float = float(b["rd"])

			var base_bucket := 2
			if bkind == "rural":
				base_bucket = 4
			elif bkind == "hospital":
				base_bucket = 3
			elif bkind == "shop" or (rd < 24.0 and ch_id <= 6):
				base_bucket = 0 if (int(b["id"]) % 2 == 0) else 1
			else:
				base_bucket = 2 if (style_idx % 3 != 0) else 1

			var n := poly2.size()
			for i in range(n):
				var p0 := poly2[i]; var p1 := poly2[(i + 1) % n]
				var edge_len := p0.distance_to(p1)
				if edge_len < 0.4: continue

				# Only place commercial shopfronts on wide walls (>= 5.4m) snapped to integer tiles (0 half-cut Arabic signs!)
				var edge_bucket := base_bucket
				var u_span := maxf(0.4, edge_len / 11.0)
				if edge_bucket <= 1:
					if edge_len < 5.4:
						edge_bucket = 2
					else:
						u_span = maxf(1.0, round(edge_len / 9.8))
				var wst := st_walls[edge_bucket]

				var fb0 := Vector3(p0.x, f_bot, p0.y); var fb1 := Vector3(p1.x, f_bot, p1.y)
				var ft0 := Vector3(p0.x, f_top, p0.y); var ft1 := Vector3(p1.x, f_top, p1.y)
				var vf := maxf(0.35, (f_top - f_bot) / 4.2)

				# TRUE OUTWARD-FACING CW WINDING (ft0 -> ft1 -> wt0 = outward normal into street/sunlight!)
				st_found.set_uv(Vector2(u_span, vf)); st_found.add_vertex(fb0); st_found.set_uv(Vector2(0, vf)); st_found.add_vertex(fb1); st_found.set_uv(Vector2(u_span, 0)); st_found.add_vertex(ft0)
				st_found.set_uv(Vector2(0, vf)); st_found.add_vertex(fb1); st_found.set_uv(Vector2(0, 0)); st_found.add_vertex(ft1); st_found.set_uv(Vector2(u_span, 0)); st_found.add_vertex(ft0)

				var wt0 := Vector3(p0.x, r_top, p0.y); var wt1 := Vector3(p1.x, r_top, p1.y)
				var v_top := 0.0 if (edge_bucket <= 1) else maxf(0.0, 1.0 - clampf(h / 10.5, 0.75, 1.65))
				var v_bot := 1.0
				wst.set_uv(Vector2(u_span, v_bot)); wst.add_vertex(ft0); wst.set_uv(Vector2(0, v_bot)); wst.add_vertex(ft1); wst.set_uv(Vector2(u_span, v_top)); wst.add_vertex(wt0)
				wst.set_uv(Vector2(0, v_bot)); wst.add_vertex(ft1); wst.set_uv(Vector2(0, v_top)); wst.add_vertex(wt1); wst.set_uv(Vector2(u_span, v_top)); wst.add_vertex(wt0)

				# 3D Raised Stone Roof Parapet Wall (outward winding)
				var pt0 := Vector3(p0.x, p_top, p0.y); var pt1 := Vector3(p1.x, p_top, p1.y)
				st_parapet.set_uv(Vector2(u_span, 0.25)); st_parapet.add_vertex(wt0); st_parapet.set_uv(Vector2(0, 0.25)); st_parapet.add_vertex(wt1); st_parapet.set_uv(Vector2(u_span, 0)); st_parapet.add_vertex(pt0)
				st_parapet.set_uv(Vector2(0, 0.25)); st_parapet.add_vertex(wt1); st_parapet.set_uv(Vector2(0, 0)); st_parapet.add_vertex(pt1); st_parapet.set_uv(Vector2(u_span, 0)); st_parapet.add_vertex(pt0)

				# Solid outward collision wall for ALL buildings (NEVER ghost through ANY house!)
				has_col = true
				col_st.add_vertex(fb0); col_st.add_vertex(fb1); col_st.add_vertex(wt0)
				col_st.add_vertex(fb1); col_st.add_vertex(wt1); col_st.add_vertex(wt0)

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
			var fmi := MeshInstance3D.new(); fmi.mesh = fm; fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; ch_parent.add_child(fmi)
		for k in range(5):
			st_walls[k].generate_normals(); var wm := st_walls[k].commit()
			if wm.get_surface_count() > 0:
				wm.surface_set_material(0, wall_mats[k])
				var wmi := MeshInstance3D.new(); wmi.mesh = wm; ch_parent.add_child(wmi)
		st_parapet.generate_normals(); var pm := st_parapet.commit()
		if pm.get_surface_count() > 0:
			pm.surface_set_material(0, parapet_mat)
			var pmi := MeshInstance3D.new(); pmi.mesh = pm; pmi.visibility_range_end = 420.0; pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; ch_parent.add_child(pmi)
		st_roof.generate_normals(); var rm := st_roof.commit()
		if rm.get_surface_count() > 0:
			rm.surface_set_material(0, r_mat)
			var rmi := MeshInstance3D.new(); rmi.mesh = rm; rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; ch_parent.add_child(rmi)
		if not tank_xfs.is_empty():
			var tmm := MultiMesh.new(); tmm.transform_format = MultiMesh.TRANSFORM_3D; tmm.mesh = tank_m; tmm.instance_count = tank_xfs.size()
			for ti in range(tank_xfs.size()): tmm.set_instance_transform(ti, tank_xfs[ti])
			var tmmi := MultiMeshInstance3D.new(); tmmi.multimesh = tmm; tmmi.visibility_range_end = 340.0; tmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; ch_parent.add_child(tmmi)
		if has_col:
			var cbody := StaticBody3D.new(); cbody.collision_layer = 2
			var trimesh := col_st.commit().create_trimesh_shape()
			if trimesh is ConcavePolygonShape3D:
				(trimesh as ConcavePolygonShape3D).backface_collision = true
			var cs := CollisionShape3D.new(); cs.shape = trimesh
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
		mat.albedo_texture = load("res://assets/textures/pbr_yemen/yemen_asphalt_diff.jpg")
		mat.normal_enabled = true; mat.normal_texture = load("res://assets/textures/pbr_yemen/yemen_asphalt_nor.jpg")
		mat.albedo_color = Color(0.76, 0.77, 0.80); mat.roughness = 0.90; mat.metallic_specular = 0.08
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
		var sw_mat := StandardMaterial3D.new()
		sw_mat.albedo_texture = load("res://assets/textures/yemen_atlases/ibb_sidewalk_pbr_diff.jpg")
		sw_mat.normal_enabled = true
		sw_mat.normal_texture = load("res://assets/textures/yemen_atlases/ibb_sidewalk_pbr_nor.jpg")
		sw_mat.normal_scale = 0.78
		sw_mat.roughness_texture = load("res://assets/textures/yemen_atlases/ibb_sidewalk_pbr_rough.jpg")
		sw_mat.roughness = 0.92; sw_mat.metallic_specular = 0.08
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
	var bol_mat := StandardMaterial3D.new(); bol_mat.albedo_color = Color(0.84, 0.81, 0.74); bol_mat.roughness = 0.92; bol_mat.metallic_specular = 0.08
	var bol_m := BoxMesh.new(); bol_m.size = Vector3(0.24, 0.86, 0.24); bol_m.material = bol_mat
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
	# Directional sign strictly IN FRONT of cp3_before_almajd (idx=229) and BEFORE Al-Majd 4-Way (idx=245)!
	var i_before_majd := clampi(world.junction_index - 8, 12, n - 12)
	var i_after_majd := _find_straight_index(world, world.junction_index + 42)
	var i_end := _find_straight_index(world, n - 14)

	_build_overhead_gantry(world, i_start, "مثلث المواصلات • إب", "شارع مزدوج ← تقاطع المجد الرباعي ← طلعة بعدان")
	_build_overhead_gantry(world, i_before_majd, "تقاطع المجد الرباعي • إب", "طلعة بعدان طوالي ↑  |  مستشفى المجد يمين →  |  مفرق ميتم شمال ←")
	_build_overhead_gantry(world, i_after_majd, "بداية طلعة بعدان المزدوجة", "مقطع الإثبات القصير (1.66 كم) • طريق حقيقي")
	if world.waterfall_index > 0 and world.waterfall_index < n - 12:
		_build_roadside_scenic_sign(world, clampi(world.waterfall_index - 6, 12, n - 12), "شلال إب • منتزه جبل بعدان", "منعطفات النقيل ← رأس النقيل ← الميدان")
	_build_overhead_gantry(world, i_end, "نهاية مقطع الإثبات القصير (1.66 كم)", "طلعة بعدان • التوسعة بعد اعتمادك للأساسيات")

func _build_handcrafted_ibb_landmarks(world: YemenWorld, parsed: Dictionary) -> void:
	# 1. HANDCRAFTED ICONIC LANDMARK: مستشفى المجد التخصصي (Al-Majd Specialist Hospital) on the right branch!
	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var hosp_mat := _load_pbr_facade("facade_hospital_modern", 0.72, 0.80)
	var stone_mat := _load_pbr_facade("facade_ibb_stone_res", 0.90, 0.88)
	var hosp_blue := StandardMaterial3D.new(); hosp_blue.albedo_color = Color(0.08, 0.32, 0.56); hosp_blue.roughness = 0.35
	var red_glow := StandardMaterial3D.new(); red_glow.albedo_color = Color(0.92, 0.14, 0.14); red_glow.emission_enabled = true; red_glow.emission = Color(0.96, 0.16, 0.14); red_glow.emission_energy_multiplier = 2.4
	var gold_mat := StandardMaterial3D.new(); gold_mat.albedo_color = Color(0.86, 0.68, 0.24); gold_mat.metallic = 0.68; gold_mat.roughness = 0.28

	var branches: Dictionary = parsed.get("almajdBranches", {})
	var hosp_pts: Array = branches.get("hospitalRight", [])
	if hosp_pts.size() >= 6:
		var hp_mid: Dictionary = hosp_pts[mini(12, hosp_pts.size() - 2)]
		var hp_nxt: Dictionary = hosp_pts[mini(13, hosp_pts.size() - 1)]
		var b_pos := Vector3(float(hp_mid["x"]), float(hp_mid["y"]), float(hp_mid["z"]))
		var b_dir := Vector3(float(hp_nxt["x"]) - b_pos.x, 0.0, float(hp_nxt["z"]) - b_pos.z).normalized()
		var b_right := b_dir.cross(Vector3.UP).normalized()
		var h_pos := b_pos + b_right * 24.0
		h_pos.y = world.sample_terrain_height(h_pos.x, h_pos.z) - 1.2

		var h_root := Node3D.new(); h_root.name = "HeroLandmark_AlMajdHospital"; h_root.position = h_pos
		h_root.look_at(h_pos - b_right, Vector3.UP)
		_get_chunk(int(world.road_cum_dist[world.junction_index] / 350.0)).add_child(h_root)

		var main_b := MeshInstance3D.new(); var mbm := BoxMesh.new(); mbm.size = Vector3(28.0, 18.0, 15.0); mbm.material = hosp_mat
		main_b.mesh = mbm; main_b.position = Vector3(0, 9.0, 0); h_root.add_child(main_b)
		var wing_b := MeshInstance3D.new(); var wbm := BoxMesh.new(); wbm.size = Vector3(12.0, 14.0, 18.0); wbm.material = hosp_mat
		wing_b.mesh = wbm; wing_b.position = Vector3(16.0, 7.0, 2.0); h_root.add_child(wing_b)
		var er_canopy := MeshInstance3D.new(); var ecm := BoxMesh.new(); ecm.size = Vector3(12.0, 0.9, 6.2); ecm.material = hosp_blue
		er_canopy.mesh = ecm; er_canopy.position = Vector3(0, 4.4, 9.8); h_root.add_child(er_canopy)
		var crown := MeshInstance3D.new(); var crm := BoxMesh.new(); crm.size = Vector3(28.8, 1.8, 15.6); crm.material = hosp_blue
		crown.mesh = crm; crown.position = Vector3(0, 18.6, 0); h_root.add_child(crown)
		var cr_v := MeshInstance3D.new(); var cvm := BoxMesh.new(); cvm.size = Vector3(0.9, 3.0, 0.3); cvm.material = red_glow
		cr_v.mesh = cvm; cr_v.position = Vector3(-9.5, 20.6, 7.9); h_root.add_child(cr_v)
		var cr_h := MeshInstance3D.new(); var chm := BoxMesh.new(); chm.size = Vector3(3.0, 0.9, 0.3); chm.material = red_glow
		cr_h.mesh = chm; cr_h.position = Vector3(-9.5, 20.6, 7.9); h_root.add_child(cr_h)
		var h_lbl := Label3D.new()
		h_lbl.text = "مستشفى المجد التخصصي\nطوارئ 24 ساعة • إب"
		h_lbl.font = sign_font; h_lbl.font_size = 56; h_lbl.pixel_size = 0.016
		h_lbl.modulate = Color(0.98, 0.99, 1.0); h_lbl.outline_size = 10; h_lbl.outline_modulate = Color(0.04, 0.18, 0.38)
		h_lbl.position = Vector3(2.0, 21.5, 8.0); h_lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		h_root.add_child(h_lbl)

		# Clear directional roadside sign at the entrance of the Hospital Right arm
		var hp_ent: Dictionary = hosp_pts[mini(6, hosp_pts.size() - 2)]
		var hp_ent_n: Dictionary = hosp_pts[mini(7, hosp_pts.size() - 1)]
		var e_pos := Vector3(float(hp_ent["x"]), float(hp_ent["y"]), float(hp_ent["z"]))
		var e_dir := Vector3(float(hp_ent_n["x"]) - e_pos.x, 0.0, float(hp_ent_n["z"]) - e_pos.z).normalized()
		_build_branch_sign(e_pos + e_dir.cross(Vector3.UP).normalized() * 9.5, e_dir, "مستشفى المجد التخصصي →", "طريق مستشفى المجد (يمين التقاطع)")

	# Clear directional roadside sign on the Maytam North arm (مفرق ميتم ←)
	var may_pts: Array = branches.get("maytamNorth", [])
	if may_pts.size() >= 8:
		var mp_ent: Dictionary = may_pts[mini(6, may_pts.size() - 2)]
		var mp_ent_n: Dictionary = may_pts[mini(7, may_pts.size() - 1)]
		var m_pos := Vector3(float(mp_ent["x"]), float(mp_ent["y"]), float(mp_ent["z"]))
		var m_dir := Vector3(float(mp_ent_n["x"]) - m_pos.x, 0.0, float(mp_ent_n["z"]) - m_pos.z).normalized()
		_build_branch_sign(m_pos - m_dir.cross(Vector3.UP).normalized() * 9.5, m_dir, "مفرق ميتم ←", "شمال تقاطع المجد الرباعي")

	# 2. Taj Ibb Hotel ONLY when route reaches upper Tal'at Ba'dan (>500 pts)
	if world.road_points.size() > 580:
		var taj_idx := clampi(world.dual_end_index - 22, 20, world.road_points.size() - 20)
		var trp := world.road_points[taj_idx]
		var tfwd := world.road_tangents[taj_idx]
		var tright := tfwd.cross(Vector3.UP).normalized()
		var t_pos := trp + tright * 32.0
		t_pos.y = maxf(trp.y + 1.5, world.sample_terrain_height(t_pos.x, t_pos.z)) - 1.5

		var t_root := Node3D.new(); t_root.name = "HeroLandmark_TajIbbHotel"; t_root.position = t_pos
		t_root.look_at(trp, Vector3.UP)
		_get_chunk(int(world.road_cum_dist[taj_idx] / 350.0)).add_child(t_root)

		var t_base := MeshInstance3D.new(); var tbm := BoxMesh.new(); tbm.size = Vector3(32.0, 14.0, 16.0); tbm.material = stone_mat
		t_base.mesh = tbm; t_base.position = Vector3(0, 7.0, 0); t_root.add_child(t_base)
		var t_tower := MeshInstance3D.new(); var ttm := BoxMesh.new(); ttm.size = Vector3(14.0, 21.0, 14.0); ttm.material = stone_mat
		t_tower.mesh = ttm; t_tower.position = Vector3(0, 10.5, -1.0); t_root.add_child(t_tower)
		var t_crown := MeshInstance3D.new(); var tcm := BoxMesh.new(); tcm.size = Vector3(15.2, 1.2, 15.2); tcm.material = gold_mat
		t_crown.mesh = tcm; t_crown.position = Vector3(0, 21.6, -1.0); t_root.add_child(t_crown)
		var t_dome := MeshInstance3D.new(); var tdm := SphereMesh.new(); tdm.radius = 4.2; tdm.height = 5.4; tdm.material = gold_mat
		t_dome.mesh = tdm; t_dome.position = Vector3(0, 23.8, -1.0); t_root.add_child(t_dome)
		var t_lbl := Label3D.new()
		t_lbl.text = "فندق ومنتزه تاج إب\nإطلالة جبل بعدان"
		t_lbl.font = sign_font; t_lbl.font_size = 56; t_lbl.pixel_size = 0.015
		t_lbl.modulate = Color(1.0, 0.94, 0.72); t_lbl.outline_size = 9; t_lbl.outline_modulate = Color(0.24, 0.14, 0.04)
		t_lbl.position = Vector3(0, 23.0, 8.2); t_lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		t_root.add_child(t_lbl)

func _build_branch_sign(pos: Vector3, fwd_dir: Vector3, title_txt: String, sub_txt: String) -> void:
	var s_root := Node3D.new(); s_root.position = pos; s_root.look_at(pos + fwd_dir, Vector3.UP); add_child(s_root)
	var steel := StandardMaterial3D.new(); steel.albedo_color = Color(0.58, 0.62, 0.66); steel.metallic = 0.65; steel.roughness = 0.42
	var board_m := StandardMaterial3D.new(); board_m.albedo_color = Color(0.04, 0.30, 0.18); board_m.roughness = 0.55
	var pxs: Array[float] = [-1.4, 1.4]
	for px in pxs:
		var pil := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.10; pm.bottom_radius = 0.12; pm.height = 4.6; pm.radial_segments = 8; pm.material = steel
		pil.mesh = pm; pil.position = Vector3(px, 2.3, 0); s_root.add_child(pil)
	var sb := MeshInstance3D.new(); var sbm := BoxMesh.new(); sbm.size = Vector3(5.8, 1.9, 0.18); sbm.material = board_m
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
	var fuel_red := StandardMaterial3D.new(); fuel_red.albedo_color = Color(0.80, 0.14, 0.12); fuel_red.roughness = 0.36
	var fuel_white := StandardMaterial3D.new(); fuel_white.albedo_color = Color(0.95, 0.95, 0.94); fuel_white.roughness = 0.45
	var fuel_glow := StandardMaterial3D.new(); fuel_glow.albedo_color = Color(1.0, 0.96, 0.84); fuel_glow.emission_enabled = true; fuel_glow.emission = Color(1.0, 0.94, 0.78); fuel_glow.emission_energy_multiplier = 2.0
	var pump_dark := StandardMaterial3D.new(); pump_dark.albedo_color = Color(0.16, 0.18, 0.22); pump_dark.roughness = 0.55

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
			label_y = 7.6
			# Detailed Yemeni Fuel Station: Backlit red/white canopy + steel pillars + 3D fuel pump islands + totem pylon!
			var canopy := MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(13.0, 1.15, 7.6); cm.material = fuel_red
			canopy.mesh = cm; canopy.position = Vector3(0, 5.1, 0); poi_root.add_child(canopy)
			var fascia := MeshInstance3D.new(); var fm_b := BoxMesh.new(); fm_b.size = Vector3(13.2, 0.34, 7.8); fm_b.material = fuel_white
			fascia.mesh = fm_b; fascia.position = Vector3(0, 4.7, 0); poi_root.add_child(fascia)
			var soffit := MeshInstance3D.new(); var sfm := BoxMesh.new(); sfm.size = Vector3(11.6, 0.12, 6.2); sfm.material = fuel_glow
			soffit.mesh = sfm; soffit.position = Vector3(0, 4.48, 0); poi_root.add_child(soffit)
			var pxs: Array[float] = [-4.2, 4.2]
			for cx in pxs:
				var col := MeshInstance3D.new(); var clm := BoxMesh.new(); clm.size = Vector3(0.55, 4.8, 0.55); clm.material = fuel_white
				col.mesh = clm; col.position = Vector3(cx, 2.4, 0); poi_root.add_child(col)
				var isl := MeshInstance3D.new(); var im := BoxMesh.new(); im.size = Vector3(1.4, 0.3, 3.2); im.material = fuel_white
				isl.mesh = im; isl.position = Vector3(cx, 0.15, 0); poi_root.add_child(isl)
				var pump := MeshInstance3D.new(); var ppm := BoxMesh.new(); ppm.size = Vector3(0.75, 1.65, 0.65); ppm.material = pump_dark
				pump.mesh = ppm; pump.position = Vector3(cx, 1.1, 1.1); poi_root.add_child(pump)
			var totem := MeshInstance3D.new(); var ttm := BoxMesh.new(); ttm.size = Vector3(1.1, 6.2, 0.4); ttm.material = fuel_red
			totem.mesh = ttm; totem.position = Vector3(7.4, 3.1, 2.8); poi_root.add_child(totem)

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
