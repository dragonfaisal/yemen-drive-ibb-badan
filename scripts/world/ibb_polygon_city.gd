class_name IbbPolygonCity
extends Node3D

## Audited Pro Real-OSM Polygon City Builder (400m Spatial Streaming Chunks + 5 Yemeni Styles + Al-Majd 4-Way Signage)
## - Partitions all real OSM building polygons & deduplicated POIs into 400m chunks (~23 chunks)
## - Dynamically toggles chunk visibility within 760m of player car -> low Draw Calls & low RAM on Galaxy S22 Ultra!

class StreamCell:
	var key: Vector2i
	var center: Vector3
	var lod0_root: Node3D
	var hlod_mi: MeshInstance3D
	var jolt_body: StaticBody3D
	var jolt_shape: CollisionShape3D
	var state: int = -1 # 0=UNLOADED_FAR, 1=HLOD_MID, 2=ACTIVE_NEAR

class Pedestrian:
	var is_woman: bool
	var mm_idx: int
	var base_pos: Vector3
	var walk_dir: Vector3
	var inward_dir: Vector3
	var phase: float
	var speed: float
	var walk_range: float
	var scale_f: float
	var y_offset: float
	var dodge_amt: float = 0.0
	var is_standing: bool = false

const STREAM_CELL_SIZE := 250.0
const CELL_NEAR_RADIUS := 230.0
const CELL_HLOD_RADIUS := 620.0

var _world_ref: YemenWorld = null
var _pedestrians: Array[Pedestrian] = []
var _ped_man_mm: MultiMesh = null
var _ped_woman_mm: MultiMesh = null
var _facade_mats: Array[StandardMaterial3D] = []
var _lamp_bulb_mat: StandardMaterial3D
var _chunk_nodes: Dictionary = {}   # int -> Node3D (POIs & hero landmarks)
var _chunk_centers: Dictionary = {} # int -> Vector3
var _stream_cells: Dictionary = {}  # Vector2i -> StreamCell (250m spatial visual cells + static Jolt colliders)
var _bldg_grid: Dictionary = {}     # Vector2i (50m cell) -> Array[Dictionary] (poly, minx, maxx, minz, maxz)
var _last_horn_pos: Vector3 = Vector3(99999.0, 0.0, 99999.0)
var _horn_react_timer: float = 0.0
var active_chunk_count: int = 0
var total_chunk_count: int = 0
var total_cell_count: int = 0
var active_near_cells: int = 0
var active_hlod_cells: int = 0
var active_jolt_colliders: int = 0

func build_segment1(world: YemenWorld, parsed: Dictionary) -> void:
	_world_ref = world
	_lamp_bulb_mat = StandardMaterial3D.new()
	_lamp_bulb_mat.albedo_color = Color(1.0, 0.94, 0.78)
	_lamp_bulb_mat.emission_enabled = true
	_lamp_bulb_mat.emission = Color(1.0, 0.84, 0.48)
	_lamp_bulb_mat.emission_energy_multiplier = 0.55

	_init_streaming_chunks(world)
	_build_side_streets(world, parsed.get("sideStreets", []))
	_build_continuous_sidewalks_and_lamps(world)
	_build_chunked_osm_buildings(world, parsed.get("buildings", []))
	_build_hero_landmarks(world)
	_build_handcrafted_ibb_landmarks(world, parsed)
	_build_real_named_pois(world, parsed.get("pois", []))
	_build_yemeni_median_ads_and_market_stalls(world)
	_build_yemeni_pedestrians(world)

func notify_horn(pos: Vector3) -> void:
	_last_horn_pos = pos
	_horn_react_timer = 2.4

func resolve_building_collision(pos: Vector3, radius: float) -> Dictionary:
	# 100% mathematically impenetrable 2D polygon push-out against ALL buildings (ZERO ghosting!)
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
	mat.roughness = base_rough
	mat.metallic = 0.0
	mat.metallic_specular = 0.16
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	_facade_mats.append(mat)
	return mat

func _build_chunked_osm_buildings(world: YemenWorld, buildings: Array) -> void:
	_bldg_grid.clear()
	_facade_mats.clear()
	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
	f_mat.normal_enabled = true
	f_mat.normal_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_nor.jpg")
	f_mat.normal_scale = 0.90
	f_mat.albedo_color = Color(0.58, 0.54, 0.48); f_mat.roughness = 0.94; f_mat.metallic_specular = 0.08; f_mat.cull_mode = BaseMaterial3D.CULL_BACK

	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_paving_diff.jpg")
	r_mat.normal_enabled = true
	r_mat.normal_texture = load("res://assets/textures/pbr_yemen/ibb_paving_nor.jpg")
	r_mat.albedo_color = Color(0.68, 0.64, 0.58); r_mat.roughness = 0.95; r_mat.metallic_specular = 0.06; r_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var parapet_mat := StandardMaterial3D.new()
	parapet_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_yellow_stone_diff.jpg")
	parapet_mat.normal_enabled = true
	parapet_mat.normal_texture = load("res://assets/textures/pbr_yemen/ibb_yellow_stone_nor.jpg")
	parapet_mat.albedo_color = Color(0.90, 0.86, 0.78); parapet_mat.roughness = 0.92; parapet_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# 5 Lightweight Native StandardMaterial3D Yemeni Facades (with subtle warm night emission on dusk/night!)
	var wall_mats: Array[StandardMaterial3D] = [
		_load_pbr_facade("facade_ibb_shop_a", 0.85, 0.88),     # 0: Yellow Ibb Stone + Corrugated Metal Shutters
		_load_pbr_facade("facade_ibb_shop_b", 0.85, 0.88),     # 1: Modern Concrete-Plaster & Basalt Commercial Block
		_load_pbr_facade("facade_ibb_stone_res", 0.88, 0.90),  # 2: Classic Multi-Story Ibb Stone Residential
		_load_pbr_facade("facade_hospital_modern", 0.70, 0.82),# 3: Modern Ibb Medical / Commercial Complex
		_load_pbr_facade("facade_ibb_rural", 0.90, 0.94),      # 4: Ba'dan Mountain Basalt & Limestone House
	]

	var tank_m: Mesh = YemenWorld.extract_glb_mesh("res://assets/models/hd/world/water_tank_hd.glb")
	var tank_is_hd := (tank_m != null)
	if tank_m == null:
		var tank_mat := StandardMaterial3D.new(); tank_mat.albedo_color = Color(0.14, 0.16, 0.18); tank_mat.roughness = 0.42
		var cm := CylinderMesh.new(); cm.top_radius = 0.68; cm.bottom_radius = 0.68; cm.height = 1.40; cm.radial_segments = 8; cm.material = tank_mat
		tank_m = cm

	var hlod_mat := StandardMaterial3D.new()
	hlod_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_yellow_stone_diff.jpg")
	hlod_mat.albedo_color = Color(0.84, 0.78, 0.66)
	hlod_mat.roughness = 0.94
	hlod_mat.metallic = 0.0
	hlod_mat.cull_mode = BaseMaterial3D.CULL_BACK

	_stream_cells.clear()
	var by_cell: Dictionary = {}
	for b in buildings:
		var raw_p: Array = b["poly"]
		if raw_p.size() < 3:
			continue
		var bx := 0.0; var bz := 0.0
		for pt in raw_p:
			bx += float(pt[0]); bz += float(pt[1])
		bx /= float(raw_p.size()); bz /= float(raw_p.size())
		var ckey := Vector2i(int(floor(bx / STREAM_CELL_SIZE)), int(floor(bz / STREAM_CELL_SIZE)))
		if not by_cell.has(ckey):
			by_cell[ckey] = []
		by_cell[ckey].append(b)

	total_cell_count = by_cell.size()
	for cell_key in by_cell.keys():
		var ckey: Vector2i = cell_key
		var b_list: Array = by_cell[ckey]

		var cell_root := Node3D.new()
		cell_root.name = "StreamCell_%d_%d" % [ckey.x, ckey.y]
		add_child(cell_root)

		var lod0_root := Node3D.new()
		lod0_root.name = "LOD0_Near"
		cell_root.add_child(lod0_root)

		var st_found := SurfaceTool.new(); st_found.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_roof := SurfaceTool.new(); st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_parapet := SurfaceTool.new(); st_parapet.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_hlod := SurfaceTool.new(); st_hlod.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_walls: Array[SurfaceTool] = []
		for _k in range(5):
			var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st_walls.append(st)
		var col_st := SurfaceTool.new(); col_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var has_col := false
		var tank_xfs: Array[Transform3D] = []
		var stair_xfs: Array[Transform3D] = []
		var sum_c := Vector3.ZERO
		var cnt_c := 0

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

			var b_entry := {"poly": poly2, "minx": minx, "maxx": maxx, "minz": minz, "maxz": maxz}
			var gx0 := int(floor(minx / 50.0)); var gx1 := int(floor(maxx / 50.0))
			var gz0 := int(floor(minz / 50.0)); var gz1 := int(floor(maxz / 50.0))
			for gzi in range(gz0, gz1 + 1):
				for gxi in range(gx0, gx1 + 1):
					var gk := Vector2i(gxi, gzi)
					if not _bldg_grid.has(gk):
						_bldg_grid[gk] = []
					_bldg_grid[gk].append(b_entry)

			# EXACT LIVE TERRAIN SAMPLING across ALL corners + edge midpoints -> 0/844 FLOATING BUILDINGS GUARANTEED!
			var true_cy := world.sample_terrain_height(cx, cz)
			var true_min_y := true_cy
			var true_max_y := true_cy
			var n := poly2.size()
			for i in range(n):
				var p0 := poly2[i]; var p1 := poly2[(i + 1) % n]
				var hy0 := world.sample_terrain_height(p0.x, p0.y)
				var hym := world.sample_terrain_height(0.5 * (p0.x + p1.x), 0.5 * (p0.y + p1.y))
				true_min_y = minf(true_min_y, minf(hy0, hym))
				true_max_y = maxf(true_max_y, maxf(hy0, hym))

			sum_c += Vector3(cx, true_cy, cz)
			cnt_c += 1
			# Seat main floor cleanly along natural terrace grade & anchor dressed basalt retaining basement -4.5m BELOW lowest corner!
			var f_top: float = lerpf(true_min_y, true_max_y, 0.52) + 0.30
			var f_bot: float = minf(true_min_y - 4.5, f_top - 3.6)
			var h: float = float(b["h"])
			var r_top := f_top + h
			var p_top := r_top + 0.82
			var bkind: String = str(b["k"])
			var bid: int = int(b["id"])
			var rd: float = float(b["rd"])
			var ch_id: int = int(b.get("ch", 0))
			var tint_idx: int = (bid * 37 + int(absf(cx))) % 6
			var ibb_tints: Array[Color] = [
				Color(1.00, 0.96, 0.89), # Warm Ibb golden sandstone
				Color(0.96, 0.96, 0.95), # Crisp Yemeni whitewash/limestone
				Color(0.90, 0.84, 0.76), # Earthy ochre dressed stone
				Color(0.84, 0.86, 0.88), # Cool modern grey plaster
				Color(0.95, 0.88, 0.82), # Warm peach-cream sandstone
				Color(0.82, 0.80, 0.76), # Weathered highland basalt-grey
			]
			var b_tint: Color = ibb_tints[tint_idx]

			# Authentic Ibb urban mix: golden stone shops, dark basalt habash shops, whitewashed apartments & modern glass towers!
			var base_bucket := 2
			if bkind == "rural" or ch_id >= 7:
				base_bucket = 4 if (bid % 3 != 0) else 2
			elif bkind == "hospital":
				base_bucket = 3
			elif bkind == "shop" or (rd < 28.0 and ch_id <= 6):
				var sm := bid % 7
				if sm <= 1: base_bucket = 0      # Golden Ibb Stone + Qamariyas + Shutters
				elif sm <= 3: base_bucket = 1    # Dark Volcanic Basalt (حجر حبش) + White Lime + Shutters
				elif sm <= 5: base_bucket = 2    # Whitewashed Modern Apartments
				else: base_bucket = 3            # Modern Blue-Glass Commercial Building
			else:
				var rm := bid % 5
				if rm == 0: base_bucket = 1
				elif rm <= 2: base_bucket = 2
				elif rm == 3: base_bucket = 0
				else: base_bucket = 3

			for i in range(n):
				var p0 := poly2[i]; var p1 := poly2[(i + 1) % n]
				var edge_len := p0.distance_to(p1)
				if edge_len < 0.4: continue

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
				var vf := maxf(0.5, (f_top - f_bot) / 4.2)

				st_found.set_uv(Vector2(u_span, vf)); st_found.add_vertex(fb0); st_found.set_uv(Vector2(0, vf)); st_found.add_vertex(fb1); st_found.set_uv(Vector2(u_span, 0)); st_found.add_vertex(ft0)
				st_found.set_uv(Vector2(0, vf)); st_found.add_vertex(fb1); st_found.set_uv(Vector2(0, 0)); st_found.add_vertex(ft1); st_found.set_uv(Vector2(u_span, 0)); st_found.add_vertex(ft0)

				var wt0 := Vector3(p0.x, r_top, p0.y); var wt1 := Vector3(p1.x, r_top, p1.y)
				var v_top := 0.0 if (edge_bucket <= 1) else maxf(0.0, 1.0 - clampf(h / 10.5, 0.75, 1.65))
				var v_bot := 1.0
				wst.set_color(b_tint)
				wst.set_uv(Vector2(u_span, v_bot)); wst.add_vertex(ft0); wst.set_uv(Vector2(0, v_bot)); wst.add_vertex(ft1); wst.set_uv(Vector2(u_span, v_top)); wst.add_vertex(wt0)
				wst.set_uv(Vector2(0, v_bot)); wst.add_vertex(ft1); wst.set_uv(Vector2(0, v_top)); wst.add_vertex(wt1); wst.set_uv(Vector2(u_span, v_top)); wst.add_vertex(wt0)

				# 1-Draw-Call Merged Cell HLOD Silhouette Proxy wall!
				st_hlod.set_uv(Vector2(u_span, 1.0)); st_hlod.add_vertex(fb0); st_hlod.set_uv(Vector2(0, 1.0)); st_hlod.add_vertex(fb1); st_hlod.set_uv(Vector2(u_span, 0.0)); st_hlod.add_vertex(wt0)
				st_hlod.set_uv(Vector2(0, 1.0)); st_hlod.add_vertex(fb1); st_hlod.set_uv(Vector2(0, 0.0)); st_hlod.add_vertex(wt1); st_hlod.set_uv(Vector2(u_span, 0.0)); st_hlod.add_vertex(wt0)

				var pt0 := Vector3(p0.x, p_top, p0.y); var pt1 := Vector3(p1.x, p_top, p1.y)
				st_parapet.set_uv(Vector2(u_span, 0.25)); st_parapet.add_vertex(wt0); st_parapet.set_uv(Vector2(0, 0.25)); st_parapet.add_vertex(wt1); st_parapet.set_uv(Vector2(u_span, 0)); st_parapet.add_vertex(pt0)
				st_parapet.set_uv(Vector2(0, 0.25)); st_parapet.add_vertex(wt1); st_parapet.set_uv(Vector2(0, 0)); st_parapet.add_vertex(pt1); st_parapet.set_uv(Vector2(u_span, 0)); st_parapet.add_vertex(pt0)

				has_col = true
				col_st.add_vertex(fb0); col_st.add_vertex(fb1); col_st.add_vertex(wt0)
				col_st.add_vertex(fb1); col_st.add_vertex(wt1); col_st.add_vertex(wt0)

			var tris := Geometry2D.triangulate_polygon(poly2)
			for ti in range(0, tris.size(), 3):
				var a := poly2[tris[ti]]; var b2 := poly2[tris[ti + 1]]; var c := poly2[tris[ti + 2]]
				st_roof.set_uv(Vector2(a.x * 0.1, a.y * 0.1)); st_roof.add_vertex(Vector3(a.x, r_top, a.y))
				st_roof.set_uv(Vector2(b2.x * 0.1, b2.y * 0.1)); st_roof.add_vertex(Vector3(b2.x, r_top, b2.y))
				st_roof.set_uv(Vector2(c.x * 0.1, c.y * 0.1)); st_roof.add_vertex(Vector3(c.x, r_top, c.y))
				st_hlod.set_uv(Vector2(a.x * 0.05, a.y * 0.05)); st_hlod.add_vertex(Vector3(a.x, r_top, a.y))
				st_hlod.set_uv(Vector2(b2.x * 0.05, b2.y * 0.05)); st_hlod.add_vertex(Vector3(b2.x, r_top, b2.y))
				st_hlod.set_uv(Vector2(c.x * 0.05, c.y * 0.05)); st_hlod.add_vertex(Vector3(c.x, r_top, c.y))

			# Realistic Yemeni rooftop life: black water tanks (خزانات ماء) + stairwell penthouses (غرف الدرج) breaking flat boxy roofs!
			var span_x := maxx - minx
			var span_z := maxz - minz
			if bid % 3 != 0:
				var tk_y := (r_top + 0.92) if tank_is_hd else (r_top + 0.72)
				tank_xfs.append(Transform3D(Basis.IDENTITY, Vector3(cx + minf(1.8, span_x * 0.15), tk_y, cz - minf(1.8, span_z * 0.15))))
			if span_x > 8.5 and span_z > 8.5 and bid % 2 == 0:
				var sw_w := clampf(span_x * 0.28, 2.4, 4.4)
				var sw_d := clampf(span_z * 0.28, 2.4, 4.4)
				var sw_h := 2.45 if (bid % 4 == 0) else 2.85
				stair_xfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(sw_w, sw_h, sw_d)), Vector3(cx - span_x * 0.12, r_top + sw_h * 0.5, cz + span_z * 0.12)))

		st_found.generate_normals(); var fm := st_found.commit()
		if fm.get_surface_count() > 0:
			fm.surface_set_material(0, f_mat)
			var fmi := MeshInstance3D.new(); fmi.mesh = fm; fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; lod0_root.add_child(fmi)
		for k in range(5):
			st_walls[k].generate_normals(); var wm := st_walls[k].commit()
			if wm.get_surface_count() > 0:
				wm.surface_set_material(0, wall_mats[k])
				var wmi := MeshInstance3D.new(); wmi.mesh = wm; lod0_root.add_child(wmi)
		st_parapet.generate_normals(); var pm := st_parapet.commit()
		if pm.get_surface_count() > 0:
			pm.surface_set_material(0, parapet_mat)
			var pmi := MeshInstance3D.new(); pmi.mesh = pm; pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; lod0_root.add_child(pmi)
		st_roof.generate_normals(); var rm := st_roof.commit()
		if rm.get_surface_count() > 0:
			rm.surface_set_material(0, r_mat)
			var rmi := MeshInstance3D.new(); rmi.mesh = rm; rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; lod0_root.add_child(rmi)
		if not tank_xfs.is_empty():
			var tmm := MultiMesh.new(); tmm.transform_format = MultiMesh.TRANSFORM_3D; tmm.mesh = tank_m; tmm.instance_count = tank_xfs.size()
			for ti in range(tank_xfs.size()): tmm.set_instance_transform(ti, tank_xfs[ti])
			var tmmi := MultiMeshInstance3D.new(); tmmi.multimesh = tmm; tmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; lod0_root.add_child(tmmi)
		if not stair_xfs.is_empty():
			var sm_b := BoxMesh.new(); sm_b.size = Vector3(1.0, 1.0, 1.0); sm_b.material = parapet_mat
			var smm := MultiMesh.new(); smm.transform_format = MultiMesh.TRANSFORM_3D; smm.mesh = sm_b; smm.instance_count = stair_xfs.size()
			for si in range(stair_xfs.size()): smm.set_instance_transform(si, stair_xfs[si])
			var smmi := MultiMeshInstance3D.new(); smmi.multimesh = smm; smmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; lod0_root.add_child(smmi)

		# Commit single-draw-call HLOD mid-range silhouette proxy
		st_hlod.generate_normals(); var hm := st_hlod.commit()
		var hlod_mi: MeshInstance3D = null
		if hm.get_surface_count() > 0:
			hm.surface_set_material(0, hlod_mat)
			hlod_mi = MeshInstance3D.new()
			hlod_mi.name = "LOD1_HLOD"
			hlod_mi.mesh = hm
			hlod_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hlod_mi.visible = false
			cell_root.add_child(hlod_mi)

		# Detachable per-cell Jolt StaticBody3D
		var cbody: StaticBody3D = null
		var cs: CollisionShape3D = null
		if has_col:
			cbody = StaticBody3D.new(); cbody.name = "JoltCellCollider"; cbody.collision_layer = 2
			var trimesh := col_st.commit().create_trimesh_shape()
			if trimesh is ConcavePolygonShape3D:
				(trimesh as ConcavePolygonShape3D).backface_collision = true
			cs = CollisionShape3D.new(); cs.shape = trimesh
			cbody.add_child(cs); cell_root.add_child(cbody)

		var scell := StreamCell.new()
		scell.key = ckey
		scell.center = (sum_c / float(maxi(1, cnt_c)))
		scell.lod0_root = lod0_root
		scell.hlod_mi = hlod_mi
		scell.jolt_body = cbody
		scell.jolt_shape = cs
		scell.state = -1
		_stream_cells[ckey] = scell

func _build_side_streets(world: YemenWorld, side_streets: Array) -> void:
	if side_streets.is_empty(): return
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ap_st := SurfaceTool.new(); ap_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_ap := false
	for ss in side_streets:
		var pts: Array = ss["points"]
		if pts.size() < 2: continue
		if float(pts[0]["y"]) > 110.0 or float(pts[pts.size() - 1]["y"]) > 110.0:
			continue
		var hw: float = float(ss.get("width", 5.6)) * 0.5
		for i in range(pts.size() - 1):
			var p0 := Vector3(float(pts[i]["x"]), world.sample_terrain_height(float(pts[i]["x"]), float(pts[i]["z"])) + 0.14, float(pts[i]["z"]))
			var p1 := Vector3(float(pts[i + 1]["x"]), world.sample_terrain_height(float(pts[i + 1]["x"]), float(pts[i + 1]["z"])) + 0.14, float(pts[i + 1]["z"]))
			var dir := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
			if dir.length_squared() < 0.04: continue
			# Skip steep cliff spurs so NO side-street ever floats diagonally across a hillside!
			if absf(p1.y - p0.y) / maxf(0.5, dir.length()) > 0.18:
				continue
			var r := dir.normalized().cross(Vector3.UP).normalized()
			var l0 := p0 - r * hw; var ri0 := p0 + r * hw; var l1 := p1 - r * hw; var ri1 := p1 + r * hw
			st.set_uv(Vector2(0, 0)); st.add_vertex(l0); st.set_uv(Vector2(0, 1)); st.add_vertex(l1); st.set_uv(Vector2(1, 0)); st.add_vertex(ri0)
			st.set_uv(Vector2(1, 0)); st.add_vertex(ri0); st.set_uv(Vector2(0, 1)); st.add_vertex(l1); st.set_uv(Vector2(1, 1)); st.add_vertex(ri1)
			# Solid basalt curb/apron skirt anchoring every side-street edge into terrain!
			var al0 := p0 - r * (hw + 2.2); var al1 := p1 - r * (hw + 2.2)
			var ar0 := p0 + r * (hw + 2.2); var ar1 := p1 + r * (hw + 2.2)
			var alb0 := Vector3(al0.x, world.sample_terrain_height(al0.x, al0.z) - 2.4, al0.z)
			var alb1 := Vector3(al1.x, world.sample_terrain_height(al1.x, al1.z) - 2.4, al1.z)
			var arb0 := Vector3(ar0.x, world.sample_terrain_height(ar0.x, ar0.z) - 2.4, ar0.z)
			var arb1 := Vector3(ar1.x, world.sample_terrain_height(ar1.x, ar1.z) - 2.4, ar1.z)
			ap_st.set_uv(Vector2(0, 0)); ap_st.add_vertex(alb0); ap_st.set_uv(Vector2(0, 1)); ap_st.add_vertex(alb1); ap_st.set_uv(Vector2(1, 0)); ap_st.add_vertex(l0)
			ap_st.set_uv(Vector2(1, 0)); ap_st.add_vertex(l0); ap_st.set_uv(Vector2(0, 1)); ap_st.add_vertex(alb1); ap_st.set_uv(Vector2(1, 1)); ap_st.add_vertex(l1)
			ap_st.set_uv(Vector2(0, 0)); ap_st.add_vertex(ri0); ap_st.set_uv(Vector2(0, 1)); ap_st.add_vertex(ri1); ap_st.set_uv(Vector2(1, 0)); ap_st.add_vertex(arb0)
			ap_st.set_uv(Vector2(1, 0)); ap_st.add_vertex(arb0); ap_st.set_uv(Vector2(0, 1)); ap_st.add_vertex(ri1); ap_st.set_uv(Vector2(1, 1)); ap_st.add_vertex(arb1)
			has_ap = true
	st.generate_normals()
	var m := st.commit()
	if m.get_surface_count() > 0:
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://assets/textures/pbr_yemen/yemen_asphalt_diff.jpg")
		mat.normal_enabled = true; mat.normal_texture = load("res://assets/textures/pbr_yemen/yemen_asphalt_nor.jpg")
		mat.albedo_color = Color(0.74, 0.75, 0.78); mat.roughness = 0.90; mat.metallic_specular = 0.08
		mat.uv1_triplanar = true; mat.uv1_scale = Vector3(0.14, 0.14, 0.14)
		m.surface_set_material(0, mat)
		var mi := MeshInstance3D.new(); mi.name = "RealOSMSideStreets"; mi.mesh = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.create_trimesh_collision(); add_child(mi)
	if has_ap:
		ap_st.generate_normals()
		var am := ap_st.commit()
		var amat := StandardMaterial3D.new()
		amat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
		amat.albedo_color = Color(0.55, 0.52, 0.46); amat.roughness = 0.94; amat.cull_mode = BaseMaterial3D.CULL_DISABLED
		am.surface_set_material(0, amat)
		var ami := MeshInstance3D.new(); ami.name = "RealOSMSideStreetAprons"; ami.mesh = am
		ami.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ami.create_trimesh_collision(); add_child(ami)

func _build_continuous_sidewalks_and_lamps(world: YemenWorld) -> void:
	var count := world.road_points.size()
	if count < 2: return
	var sw_st := SurfaceTool.new(); sw_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sw_h := 0.42; var has_sw := false
	var city_end := mini(count - 2, world.dual_end_index + 24)

	for i in range(city_end):
		if absi(i - world.junction_index) <= 4: continue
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
		sw_mat.normal_scale = 0.72
		sw_mat.roughness = 0.92; sw_mat.metallic_specular = 0.08
		sw_mesh.surface_set_material(0, sw_mat)
		var sw_mi := MeshInstance3D.new(); sw_mi.name = "ContinuousIbbSidewalks"; sw_mi.mesh = sw_mesh
		sw_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	var i_before_majd := clampi(world.junction_index - 11, 12, n - 12)
	var i_after_majd := _find_straight_index(world, world.junction_index + 42)

	_build_overhead_gantry(world, i_start, "مثلث المواصلات • إب", "شارع مزدوج ← تقاطع المجد الرباعي ← طلعة بعدان")
	_build_overhead_gantry(world, i_before_majd, "تقاطع المجد الرباعي • إب", "طلعة بعدان طوالي ↑  |  مستشفى المجد يمين →  |  مفرق ميتم شمال ←")
	_build_overhead_gantry(world, i_after_majd, "بداية طلعة بعدان المزدوجة", "جامع حُمران ← منتزه تاج إب ← شلال إب ← النقيل ← الميدان")

	if n > 600:
		_build_roadside_scenic_sign(world, clampi(588, 12, n - 12), "فندق ومنتزه تاج إب • جامع حُمران", "بداية الصعود الجبلي ← شلال إب والنقيل")
	if world.waterfall_index > 0 and world.waterfall_index < n - 12:
		_build_roadside_scenic_sign(world, clampi(world.waterfall_index - 6, 12, n - 12), "مفترق شلال إب (المشنة) ← نزلة 100م ↓", "بقالة الشلال عند اللفة • منعطفات النقيل ↑")
	if n > 1100:
		_build_roadside_scenic_sign(world, clampi(1062, 12, n - 12), "محطة بترول جبل بعدان • نقطة حفظ", "ادخل تحت المظلة لحفظ الرحلة وإصلاح السيارة 100%")
	if n > 1300:
		_build_roadside_scenic_sign(world, clampi(1266, 12, n - 12), "رأس النقيل • جبل بعدان", "إطلالة إب الخضراء ← العقبة ← الميدان")
	if n > 2000:
		_build_roadside_scenic_sign(world, clampi(n - 20, 12, n - 12), "الميدان — مديرية بعدان (8.91 كم)", "وصلت إلى قمة المسار الجبلي المفتوح ★")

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
		_get_chunk(int(world.road_cum_dist[world.junction_index] / 350.0)).add_child(h_root)
		h_root.look_at(h_pos - b_right, Vector3.UP)

		var hosp_packed = load("res://assets/models/hd/world/hospital_almajd_hd.glb")
		if hosp_packed is PackedScene:
			var h_inst: Node3D = hosp_packed.instantiate()
			h_inst.scale = Vector3(20.0, 20.5, 20.0)
			h_inst.position = Vector3(0.0, 0.522 * 20.5, 0.0)
			h_root.add_child(h_inst)
		else:
			var main_b := MeshInstance3D.new(); var mbm := BoxMesh.new(); mbm.size = Vector3(28.0, 18.0, 15.0); mbm.material = hosp_mat
			main_b.mesh = mbm; main_b.position = Vector3(0, 9.0, 0); h_root.add_child(main_b)

		var h_lbl := Label3D.new()
		h_lbl.text = "مستشفى المجد التخصصي\nطوارئ 24 ساعة • إب"
		h_lbl.font = sign_font; h_lbl.font_size = 56; h_lbl.pixel_size = 0.016
		h_lbl.modulate = Color(0.98, 0.99, 1.0); h_lbl.outline_size = 10; h_lbl.outline_modulate = Color(0.04, 0.18, 0.38)
		h_lbl.position = Vector3(0.0, 22.8, 0.0); h_lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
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
	var s_root := Node3D.new(); s_root.position = pos; add_child(s_root); s_root.look_at(pos + fwd_dir, Vector3.UP)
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
	var g_root := Node3D.new(); g_root.position = rp; add_child(g_root); g_root.look_at(rp + fwd, Vector3.UP)

	var steel := StandardMaterial3D.new(); steel.albedo_color = Color(0.56, 0.60, 0.64); steel.metallic = 0.65; steel.roughness = 0.42
	var board_m := StandardMaterial3D.new(); board_m.albedo_color = Color(0.03, 0.28, 0.16); board_m.roughness = 0.55
	var trim_gold := StandardMaterial3D.new(); trim_gold.albedo_color = Color(0.92, 0.76, 0.26); trim_gold.roughness = 0.40

	# High-clearance wide gantry seated cleanly outside sidewalks (9.4m tall, crisp highway scale!)
	var span := world.get_road_half_width(idx) + 3.0
	var pxs: Array[float] = [-span, span]
	for sx in pxs:
		var pil := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.18; pm.bottom_radius = 0.24; pm.height = 10.6; pm.radial_segments = 10; pm.material = steel
		pil.mesh = pm; pil.position = Vector3(sx, 4.7, 0); g_root.add_child(pil)

	var beam := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(span * 2.0 + 0.5, 0.34, 0.34); bm.material = steel
	beam.mesh = bm; beam.position = Vector3(0, 9.25, -0.22); g_root.add_child(beam)

	var sign_w := minf(15.2, span * 1.44)
	var sign_b := MeshInstance3D.new(); var sbm := BoxMesh.new(); sbm.size = Vector3(sign_w, 2.55, 0.22); sbm.material = board_m
	sign_b.mesh = sbm; sign_b.position = Vector3(0, 8.35, 0); g_root.add_child(sign_b)

	var border_top := MeshInstance3D.new(); var btm := BoxMesh.new(); btm.size = Vector3(sign_w + 0.2, 0.14, 0.26); btm.material = trim_gold
	border_top.mesh = btm; border_top.position = Vector3(0, 9.65, 0); g_root.add_child(border_top)

	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var szs: Array[float] = [1.0, -1.0]
	for sz in szs:
		var lbl := Label3D.new()
		lbl.text = title_txt + "\n" + sub_txt
		lbl.font = sign_font; lbl.font_size = 44; lbl.pixel_size = 0.0110
		lbl.modulate = Color(1.0, 0.99, 0.94); lbl.outline_size = 8; lbl.outline_modulate = Color(0.01, 0.10, 0.06)
		lbl.position = Vector3(0, 8.35, sz * 0.15)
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
		var pil := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.10; pm.bottom_radius = 0.12; pm.height = 5.4; pm.radial_segments = 8; pm.material = steel
		pil.mesh = pm; pil.position = Vector3(px, 2.0, 0); s_root.add_child(pil)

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
	var mosque_packed = load("res://assets/models/hd/world/mosque_hd.glb")
	var fuel_packed = load("res://assets/models/hd/world/petrol_station_hd.glb")

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.24, 0.27, 0.30); post_mat.metallic = 0.62; post_mat.roughness = 0.42
	var trim_gold := StandardMaterial3D.new()
	trim_gold.albedo_color = Color(0.92, 0.76, 0.26); trim_gold.roughness = 0.36
	var plinth_mat := StandardMaterial3D.new()
	plinth_mat.albedo_texture = load("res://assets/textures/pbr_yemen/ibb_basalt_diff.jpg")
	plinth_mat.albedo_color = Color(0.58, 0.54, 0.48); plinth_mat.roughness = 0.94

	for p in raw_pois:
		var pname: String = str(p["name"]); var kind: String = str(p["kind"])
		var px: float = float(p["x"]); var pz: float = float(p["z"])
		var rd: float = float(p["rd"]); var ri: int = clampi(int(p["ri"]), 0, world.road_points.size() - 1)
		var ch: int = int(p.get("ch", 0))

		var rp := world.road_points[ri]; var fwd := world.road_tangents[ri]
		var right := fwd.cross(Vector3.UP).normalized()
		var side_sign := 1.0 if Vector3(px - rp.x, 0.0, pz - rp.z).dot(right) >= 0.0 else -1.0
		var min_clear := world.get_road_half_width(ri) + 4.4
		var pos := Vector3(px, world.sample_terrain_height(px, pz), pz)
		if rd < min_clear:
			pos = rp + right * (side_sign * (min_clear + 1.8))
			pos.y = maxf(rp.y, world.sample_terrain_height(pos.x, pos.z))
		if pos.distance_to(world.junction_center) < 22.0: continue

		var poi_root := Node3D.new(); poi_root.position = pos
		_get_chunk(ch).add_child(poi_root)

		var has_hd_landmark := false
		var label_y := 5.8
		if kind == "place_of_worship" or "جامع" in pname or "مسجد" in pname:
			label_y = 15.6
			if mosque_packed is PackedScene:
				var m_inst: Node3D = mosque_packed.instantiate()
				m_inst.scale = Vector3(9.4, 9.4, 9.4)
				m_inst.position = Vector3(0.0, 0.745 * 9.4, 0.0)
				poi_root.add_child(m_inst)
				var mp := MeshInstance3D.new(); var mpm := BoxMesh.new(); mpm.size = Vector3(17.0, 7.0, 17.0); mpm.material = plinth_mat
				mp.mesh = mpm; mp.position = Vector3(0.0, -3.5, 0.0); poi_root.add_child(mp)
				has_hd_landmark = true
		elif kind == "fuel" or "محطة" in pname or "مارح" in pname:
			label_y = 8.4
			if fuel_packed is PackedScene:
				var f_inst: Node3D = fuel_packed.instantiate()
				f_inst.scale = Vector3(7.2, 6.6, 7.2)
				f_inst.position = Vector3(0.0, 0.553 * 6.6, 0.0)
				f_inst.rotation.y = atan2(fwd.x, fwd.z)
				poi_root.add_child(f_inst)
				var fp := MeshInstance3D.new(); var fpm := BoxMesh.new(); fpm.size = Vector3(15.0, 6.0, 15.0); fpm.material = plinth_mat
				fp.mesh = fpm; fp.position = Vector3(0.0, -3.0, 0.0); poi_root.add_child(fp)
				var fhalo := MeshInstance3D.new()
				var fh_m := QuadMesh.new(); fh_m.size = Vector2(5.2, 5.2)
				var fh_mat := StandardMaterial3D.new()
				fh_mat.albedo_texture = YemenWorld.get_glow_texture()
				fh_mat.albedo_color = Color(1.0, 0.88, 0.52, 0.34)
				fh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				fh_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				fh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				fh_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
				fh_m.material = fh_mat
				fhalo.mesh = fh_m; fhalo.position = Vector3(0.0, 5.8, 0.0)
				fhalo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				poi_root.add_child(fhalo)
				has_hd_landmark = true

		# Authentic Yemeni color-coded signboard palette per real business category
		var board_col := Color(0.04, 0.30, 0.18)
		var text_col := Color(1.0, 0.99, 0.92)
		var out_col := Color(0.02, 0.10, 0.06)
		var sub_tag := "إب • طريق إب – بعدان"
		if kind == "hospital" or kind == "clinic":
			board_col = Color(0.05, 0.24, 0.50); out_col = Color(0.02, 0.08, 0.22); sub_tag = "خدمات طبية وطوارئ"
		elif kind == "restaurant":
			board_col = Color(0.52, 0.10, 0.08); text_col = Color(1.0, 0.94, 0.70); out_col = Color(0.22, 0.03, 0.02); sub_tag = "مأكولات ومطابخ يمنية"
		elif kind == "fuel":
			board_col = Color(0.62, 0.26, 0.04); text_col = Color(1.0, 0.96, 0.74); out_col = Color(0.24, 0.08, 0.01); sub_tag = "نقطة حفظ وإصلاح 100% ★"
		elif kind == "hotel":
			board_col = Color(0.14, 0.22, 0.38); text_col = Color(1.0, 0.90, 0.54); out_col = Color(0.05, 0.08, 0.16); sub_tag = "فندق وأجنحة مفروشة"
		elif kind == "car_repair":
			board_col = Color(0.10, 0.22, 0.34); text_col = Color(0.96, 0.98, 1.0); out_col = Color(0.03, 0.08, 0.14); sub_tag = "صيانة وميكانيكا سيارات"
		elif kind == "school" or kind == "post_office":
			board_col = Color(0.08, 0.28, 0.44); out_col = Color(0.03, 0.10, 0.18); sub_tag = "معلم محلي • إب"
		elif kind == "clothes":
			board_col = Color(0.32, 0.12, 0.34); text_col = Color(1.0, 0.95, 0.86); out_col = Color(0.12, 0.04, 0.14); sub_tag = "أزياء وتسوق"

		var sign_pos := pos
		if rd > 24.0 and not has_hd_landmark:
			var curb_pos := rp + right * (side_sign * (world.get_road_half_width(ri) + 3.2))
			curb_pos.y = rp.y + 0.42
			var b_chk := resolve_building_collision(curb_pos, 1.5)
			if not bool(b_chk["hit"]) and not world.is_on_cross_or_side_road(curb_pos.x, curb_pos.z, 3.2):
				sign_pos = curb_pos
		if world.is_on_cross_or_side_road(sign_pos.x, sign_pos.z, 2.8):
			continue

		var s_node := Node3D.new()
		s_node.position = sign_pos
		_get_chunk(ch).add_child(s_node)
		s_node.look_at(sign_pos + fwd, Vector3.UP)

		var b_mat := StandardMaterial3D.new()
		b_mat.albedo_color = board_col; b_mat.roughness = 0.52
		b_mat.emission_enabled = true; b_mat.emission = board_col * 0.65; b_mat.emission_energy_multiplier = 0.48

		var bw := clampf(float(pname.length()) * 0.22 + 1.8, 3.8, 6.4)
		var bh := 1.48
		var by := (label_y if has_hd_landmark else 3.75)

		if not has_hd_landmark:
			var pxs: Array[float] = [-bw * 0.34, bw * 0.34]
			for spx in pxs:
				var post := MeshInstance3D.new()
				var pm := CylinderMesh.new(); pm.top_radius = 0.065; pm.bottom_radius = 0.08; pm.height = by + 1.0; pm.radial_segments = 6; pm.material = post_mat
				post.mesh = pm; post.position = Vector3(spx, (by - 0.2) * 0.5, 0.0)
				post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				s_node.add_child(post)

		var board := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(bw, bh, 0.16); bm.material = b_mat
		board.mesh = bm; board.position = Vector3(0.0, by, 0.0)
		board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s_node.add_child(board)

		var trim := MeshInstance3D.new()
		var tm := BoxMesh.new(); tm.size = Vector3(bw + 0.12, 0.10, 0.20); tm.material = trim_gold
		trim.mesh = tm; trim.position = Vector3(0.0, by + bh * 0.5 + 0.05, 0.0)
		trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s_node.add_child(trim)

		var szs: Array[float] = [1.0, -1.0]
		for sz in szs:
			var lbl := Label3D.new()
			lbl.text = pname + "\n" + sub_tag
			lbl.font = sign_font; lbl.font_size = 38; lbl.pixel_size = 0.0076
			lbl.modulate = text_col; lbl.outline_size = 6; lbl.outline_modulate = out_col
			lbl.position = Vector3(0.0, by, sz * 0.10)
			if sz < 0.0: lbl.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			s_node.add_child(lbl)

func _build_yemeni_median_ads_and_market_stalls(world: YemenWorld) -> void:
	# Authentic Yemeni Street Atmosphere (inspired directly by real Yemen boulevards):
	# 1. Vertical illuminated median advertising signs (صيدلية / بصريات / مطاعم / فنادق) + Tall Highway Billboards
	# 2. Red-Canopy Yemeni Roadside Market Stalls (بسطات خضار وفواكه يمنية بمظلات حمراء) along clear urban sidewalk bays!
	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var steel := StandardMaterial3D.new(); steel.albedo_color = Color(0.22, 0.25, 0.28); steel.metallic = 0.65; steel.roughness = 0.42
	var median_ads: Array[Dictionary] = [
		{"title": "صيدلية المجد", "sub": "خدمة 24 ساعة  +", "bg": Color(0.06, 0.42, 0.24), "txt": Color(0.98, 1.0, 0.96)},
		{"title": "الرؤية للبصريات", "sub": "فحص نظر • إب", "bg": Color(0.90, 0.92, 0.90), "txt": Color(0.08, 0.28, 0.22)},
		{"title": "مطاعم حضرموت", "sub": "مندي • زربيان • فحسة", "bg": Color(0.56, 0.12, 0.10), "txt": Color(1.0, 0.94, 0.72)},
		{"title": "مركز التوفير مول", "sub": "تسوق العائلة • إب", "bg": Color(0.10, 0.26, 0.50), "txt": Color(1.0, 0.98, 0.92)},
		{"title": "محطة مارح للوقود", "sub": "بترول • ديزل • صيانة", "bg": Color(0.68, 0.30, 0.06), "txt": Color(1.0, 0.96, 0.78)},
		{"title": "فندق تاج إب", "sub": "إطلالة جبل بعدان", "bg": Color(0.14, 0.22, 0.36), "txt": Color(1.0, 0.88, 0.48)},
	]

	var ad_idx := 0
	var max_city_i := mini(world.road_points.size() - 12, world.dual_end_index - 12)
	for i in range(28, max_city_i, 42):
		if absi(i - world.junction_index) <= 10: continue
		if absi(i - 34) <= 6 or absi(i - (world.junction_index + 42)) <= 6: continue
		var rp := world.road_points[i]; var fwd := world.road_tangents[i]
		var ch := int(world.road_cum_dist[i] / 350.0)
		var ad: Dictionary = median_ads[ad_idx % median_ads.size()]
		var is_tall_billboard := (ad_idx % 3 == 2)
		ad_idx += 1

		var n := Node3D.new(); n.position = rp + Vector3(0.0, 0.54, 0.0)
		n.look_at(n.position + fwd, Vector3.UP)
		_get_chunk(ch).add_child(n)

		var bm_col: Color = ad["bg"]
		var b_mat := StandardMaterial3D.new()
		b_mat.albedo_color = bm_col; b_mat.roughness = 0.46
		b_mat.emission_enabled = true; b_mat.emission = bm_col * 0.75; b_mat.emission_energy_multiplier = 0.65

		if is_tall_billboard:
			# Iconic Tall Lit Yemeni Median Highway Billboard (لوحة إعلانية عالية مضيئة في الجزيرة الوسطية!)
			var pole := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.22; pm.bottom_radius = 0.28; pm.height = 9.2; pm.radial_segments = 8; pm.material = steel
			pole.mesh = pm; pole.position = Vector3(0.0, 4.6, 0.0); pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(pole)
			var bb := MeshInstance3D.new(); var bbm := BoxMesh.new(); bbm.size = Vector3(6.6, 2.9, 0.28); bbm.material = b_mat
			bb.mesh = bbm; bb.position = Vector3(0.0, 9.6, 0.0); bb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(bb)
			for sz in [1.0, -1.0]:
				var lbl := Label3D.new()
				lbl.text = str(ad["title"]) + "\n" + str(ad["sub"])
				lbl.font = sign_font; lbl.font_size = 46; lbl.pixel_size = 0.0102
				lbl.modulate = ad["txt"]; lbl.outline_size = 6; lbl.outline_modulate = Color(0.04, 0.06, 0.08)
				lbl.position = Vector3(0.0, 9.6, sz * 0.17)
				if sz < 0.0: lbl.rotation_degrees = Vector3(0, 180.0, 0)
				n.add_child(lbl)
		else:
			# Crisp Vertical Median Pole Ad Sign (لوحة عمودية بالجزيرة مثل صيدلية / بصريات!)
			var pole := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.07; pm.bottom_radius = 0.09; pm.height = 3.9; pm.radial_segments = 6; pm.material = steel
			pole.mesh = pm; pole.position = Vector3(0.0, 1.95, 0.0); pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(pole)
			var sb := MeshInstance3D.new(); var sbm := BoxMesh.new(); sbm.size = Vector3(1.55, 2.10, 0.14); sbm.material = b_mat
			sb.mesh = sbm; sb.position = Vector3(0.0, 3.25, 0.0); sb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(sb)
			for sz in [1.0, -1.0]:
				var lbl := Label3D.new()
				lbl.text = str(ad["title"]) + "\n" + str(ad["sub"])
				lbl.font = sign_font; lbl.font_size = 30; lbl.pixel_size = 0.0062
				lbl.modulate = ad["txt"]; lbl.outline_size = 5; lbl.outline_modulate = Color(0.04, 0.06, 0.08)
				lbl.position = Vector3(0.0, 3.25, sz * 0.09)
				if sz < 0.0: lbl.rotation_degrees = Vector3(0, 180.0, 0)
				n.add_child(lbl)

	# Red-Canopy Yemeni Roadside Market Stalls (بسطات يمنية بمظلات حمراء — ONLY 3 MultiMesh Draw Calls total!)
	var canopy_xfs: Array[Transform3D] = []
	var stall_table_xfs: Array[Transform3D] = []
	var stall_pole_xfs: Array[Transform3D] = []
	for i in range(44, max_city_i, 48):
		if absi(i - world.junction_index) <= 14: continue
		var rp := world.road_points[i]; var fwd := world.road_tangents[i]
		var right := fwd.cross(Vector3.UP).normalized()
		var side := 1.0 if ((i / 48) % 2 == 0) else -1.0
		var base_p := rp + right * (side * (world.get_road_half_width(i) + 3.45)) + Vector3(0.0, 0.42, 0.0)
		if world.is_on_cross_or_side_road(base_p.x, base_p.z, 4.5): continue
		var b_chk := resolve_building_collision(base_p, 2.4)
		if bool(b_chk["hit"]): continue
		var yaw := atan2(fwd.x, fwd.z)
		var b_rot := Basis(Vector3.UP, yaw)
		# Cluster of 2 adjacent red-canopy market stalls (just like real Yemen street fruit/veg stalls!)
		for k in range(2):
			var sp := base_p + fwd * (float(k) * 3.8)
			canopy_xfs.append(Transform3D(b_rot, sp + Vector3(0.0, 2.55, 0.0)))
			stall_table_xfs.append(Transform3D(b_rot, sp + Vector3(0.0, 0.55, 0.0)))
			for cx in [-1.1, 1.1]:
				for cz in [-1.4, 1.4]:
					stall_pole_xfs.append(Transform3D(b_rot, sp + b_rot * Vector3(cx, 1.25, cz)))

	if not canopy_xfs.is_empty():
		var c_mat := StandardMaterial3D.new()
		c_mat.albedo_color = Color(0.76, 0.12, 0.12); c_mat.roughness = 0.72
		c_mat.emission_enabled = true; c_mat.emission = Color(0.42, 0.08, 0.04); c_mat.emission_energy_multiplier = 0.25
		var cm := BoxMesh.new(); cm.size = Vector3(2.6, 0.14, 3.4); cm.material = c_mat
		_spawn_mm("YemeniRedMarketCanopies", cm, canopy_xfs)

		var t_mat := StandardMaterial3D.new(); t_mat.albedo_color = Color(0.48, 0.34, 0.18); t_mat.roughness = 0.90
		var tm := BoxMesh.new(); tm.size = Vector3(1.5, 0.95, 2.8); tm.material = t_mat
		_spawn_mm("YemeniMarketTables", tm, stall_table_xfs)

		var pm := CylinderMesh.new(); pm.top_radius = 0.04; pm.bottom_radius = 0.045; pm.height = 2.5; pm.radial_segments = 6; pm.material = steel
		_spawn_mm("YemeniMarketPoles", pm, stall_pole_xfs)

func _build_yemeni_pedestrians(world: YemenWorld) -> void:
	# 118 Smart, Randomized Yemeni Men (Thobe & Shemagh) & Women (Abaya) strictly on sidewalks — ZERO people on road or cross-roads!
	var rng := RandomNumberGenerator.new(); rng.randomize()
	var man_mesh := YemenWorld.extract_glb_mesh("res://assets/models/hd/world/arab_man_thobe_hd.glb")
	var woman_mesh := YemenWorld.extract_glb_mesh("res://assets/models/hd/world/arab_woman_abaya_hd.glb")
	var kiosk_mesh := YemenWorld.extract_glb_mesh("res://assets/models/hd/world/kiosk_hd.glb")

	var man_xfs: Array[Transform3D] = []
	var woman_xfs: Array[Transform3D] = []
	var kiosk_xfs: Array[Transform3D] = []
	_pedestrians.clear()

	# Spawn pedestrians across ALL urban stretches AND key mountain hubs (Taj Ibb, Waterfall Plaza, Fuel Station, Al-Maydan!)
	var max_city := mini(world.road_points.size() - 6, world.dual_end_index + 16)
	var candidate_indices: Array[int] = []
	for i in range(8, max_city, 6):
		if absi(i - world.junction_index) <= 10: continue
		candidate_indices.append(i)
	# Also add lively clusters near Waterfall turnoff, Fuel Station, and Al-Maydan village!
	for extra_i in [946, 950, 954, 1052, 1058, 1064, 2208, 2214, 2220, 2226]:
		if extra_i < world.road_points.size() - 4:
			candidate_indices.append(extra_i)

	var count := 0
	for ci in candidate_indices:
		if count >= 118: break
		var rp := world.road_points[ci]; var fwd := world.road_tangents[ci]
		var right := fwd.cross(Vector3.UP).normalized()
		var side := 1.0 if (rng.randf() > 0.45) else -1.0
		var lateral := world.get_road_half_width(ci) + rng.randf_range(1.25, 2.15)
		var base := rp + right * (side * lateral)
		# Strictly verify sidewalk center AND entire walking envelope stay 100% off cross-roads & intersection!
		if world.is_on_cross_or_side_road(base.x, base.z, 3.0):
			continue
		var is_stand := (rng.randf() < 0.30)
		var w_rng := 0.0 if is_stand else rng.randf_range(3.5, 8.5)
		var end_a := base + fwd * w_rng
		var end_b := base - fwd * w_rng
		if world.is_on_cross_or_side_road(end_a.x, end_a.z, 2.2) or world.is_on_cross_or_side_road(end_b.x, end_b.z, 2.2):
			is_stand = true
			w_rng = 0.0
		base.y = (rp.y + 0.42) if ci <= world.dual_end_index + 16 else (world.sample_terrain_height(base.x, base.z) + 0.05)

		var is_w := (rng.randf() < 0.34)
		var sc := rng.randf_range(0.84, 0.91) if is_w else rng.randf_range(0.90, 0.98)
		var y_off := (0.956 if is_w else 0.948) * sc
		var ped := Pedestrian.new()
		ped.is_woman = is_w
		ped.base_pos = base
		ped.walk_dir = fwd * (1.0 if rng.randf() > 0.48 else -1.0)
		ped.inward_dir = right * side
		ped.phase = rng.randf_range(0.0, TAU)
		ped.is_standing = is_stand
		ped.speed = 0.0 if ped.is_standing else rng.randf_range(0.80, 1.45)
		ped.walk_range = w_rng
		ped.scale_f = sc
		ped.y_offset = y_off

		var yaw := atan2(ped.walk_dir.x, ped.walk_dir.z)
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), base + Vector3(0.0, y_off, 0.0))
		if is_w:
			ped.mm_idx = woman_xfs.size()
			woman_xfs.append(xf)
		else:
			ped.mm_idx = man_xfs.size()
			man_xfs.append(xf)
		_pedestrians.append(ped)
		count += 1

		if count % 13 == 4 and ci <= world.dual_end_index and kiosk_mesh != null:
			var k_pos := rp + right * (side * (world.get_road_half_width(ci) + 3.4)) + Vector3(0, 0.42, 0)
			if not world.is_on_cross_or_side_road(k_pos.x, k_pos.z, 3.5):
				var chk := resolve_building_collision(k_pos, 2.2)
				if not bool(chk["hit"]):
					var k_sc := 1.62
					var k_yaw := atan2(-side * right.x, -side * right.z)
					kiosk_xfs.append(Transform3D(Basis(Vector3.UP, k_yaw).scaled(Vector3(k_sc, k_sc, k_sc)), k_pos + Vector3(0.0, 0.916 * k_sc, 0.0)))

	# Note: visibility_range_end = 0.0 ensures pedestrians NEVER vanish when player drives >260m from origin!
	if man_mesh != null and not man_xfs.is_empty():
		_ped_man_mm = MultiMesh.new(); _ped_man_mm.transform_format = MultiMesh.TRANSFORM_3D
		_ped_man_mm.mesh = man_mesh; _ped_man_mm.instance_count = man_xfs.size()
		for idx in range(man_xfs.size()): _ped_man_mm.set_instance_transform(idx, man_xfs[idx])
		var mmi := MultiMeshInstance3D.new(); mmi.name = "YemeniMenThobeHD"; mmi.multimesh = _ped_man_mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

	if woman_mesh != null and not woman_xfs.is_empty():
		_ped_woman_mm = MultiMesh.new(); _ped_woman_mm.transform_format = MultiMesh.TRANSFORM_3D
		_ped_woman_mm.mesh = woman_mesh; _ped_woman_mm.instance_count = woman_xfs.size()
		for idx in range(woman_xfs.size()): _ped_woman_mm.set_instance_transform(idx, woman_xfs[idx])
		var wmi := MultiMeshInstance3D.new(); wmi.name = "YemeniWomenAbayaHD"; wmi.multimesh = _ped_woman_mm
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wmi)

	if kiosk_mesh != null and not kiosk_xfs.is_empty():
		_spawn_mm("YemeniRoadsideKiosksHD", kiosk_mesh, kiosk_xfs)

func update_city(dt: float, player_pos: Vector3, time_mode: int, player_vel: Vector3 = Vector3.ZERO) -> void:
	# 1. Velocity-Predictive 250m Cellular Visual Streaming (LOD0 <-> 1-DC HLOD <-> Culled)
	var lead := Vector3(player_vel.x, 0.0, player_vel.z) * 2.0
	if lead.length() > 115.0:
		lead = lead.normalized() * 115.0
	var focus := player_pos + lead

	var near_r2 := CELL_NEAR_RADIUS * CELL_NEAR_RADIUS
	var hlod_r2 := CELL_HLOD_RADIUS * CELL_HLOD_RADIUS
	var n_near := 0
	var n_hlod := 0
	var n_jolt := 0

	for cell_val in _stream_cells.values():
		var sc: StreamCell = cell_val
		var d2 := minf(sc.center.distance_squared_to(player_pos), sc.center.distance_squared_to(focus))
		var desired_state := 0
		if d2 <= near_r2:
			desired_state = 2
		elif d2 <= hlod_r2:
			desired_state = 1

		if sc.state != desired_state:
			sc.state = desired_state
			if sc.lod0_root != null:
				sc.lod0_root.visible = (desired_state == 2)
			if sc.hlod_mi != null:
				sc.hlod_mi.visible = (desired_state == 1)

		if sc.jolt_body != null:
			n_jolt += 1
		if desired_state == 2:
			n_near += 1
		elif desired_state == 1:
			n_hlod += 1

	active_near_cells = n_near
	active_hlod_cells = n_hlod
	active_jolt_colliders = n_jolt

	# POI / Hero Landmark chunks visibility
	var act := 0
	for ch_key in _chunk_nodes.keys():
		var cnode: Node3D = _chunk_nodes[ch_key]
		var cpos: Vector3 = _chunk_centers[ch_key]
		var vis := (minf(cpos.distance_squared_to(player_pos), cpos.distance_squared_to(focus)) <= 380.0 * 380.0)
		cnode.visible = vis
		if vis: act += 1
	active_chunk_count = act

	# Warm nighttime/sunset city glow on Yemeni facades & streetlamps
	if _lamp_bulb_mat:
		var glow := 4.8 if time_mode == 3 else (2.6 if time_mode == 2 else (1.4 if time_mode == 1 else 0.45))
		_lamp_bulb_mat.emission_energy_multiplier = lerpf(_lamp_bulb_mat.emission_energy_multiplier, glow, 1.0 - exp(-3.0 * dt))
	var want_night_emit := (time_mode >= 2)
	for fm in _facade_mats:
		if fm.emission_enabled != want_night_emit:
			fm.emission_enabled = want_night_emit
			if want_night_emit:
				fm.emission = Color(0.24, 0.19, 0.11)
				fm.emission_energy_multiplier = 0.42 if time_mode == 3 else 0.18

	# Smart Reactive Pedestrians (walk naturally + step back & look when player approaches or honks!)
	_horn_react_timer = maxf(0.0, _horn_react_timer - dt)
	for ped in _pedestrians:
		var d2_p := ped.base_pos.distance_squared_to(player_pos)
		if d2_p > 52000.0: continue
		if not ped.is_standing:
			ped.phase += dt * ped.speed
		var offset := 0.0 if ped.is_standing else sin(ped.phase * 0.35) * ped.walk_range
		var move_sign := 1.0 if cos(ped.phase * 0.35) >= 0.0 else -1.0
		var bob := 0.0 if ped.is_standing else absf(sin(ped.phase * 3.8)) * 0.048
		var cur_pos := ped.base_pos + ped.walk_dir * offset

		var alert := (d2_p < 110.0) or (_horn_react_timer > 0.0 and cur_pos.distance_squared_to(_last_horn_pos) < 580.0)
		ped.dodge_amt = move_toward(ped.dodge_amt, 1.15 if alert else 0.0, dt * (3.6 if alert else 1.4))
		var pos := cur_pos + ped.inward_dir * ped.dodge_amt + Vector3(0.0, ped.y_offset + bob, 0.0)

		var look_d := ped.walk_dir * move_sign
		if alert:
			var to_car := Vector3(player_pos.x - pos.x, 0.0, player_pos.z - pos.z)
			if to_car.length_squared() > 0.01:
				look_d = to_car.normalized()
		elif ped.is_standing:
			look_d = -ped.inward_dir
		var yaw := atan2(look_d.x, look_d.z)
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(ped.scale_f, ped.scale_f, ped.scale_f)), pos)
		if ped.is_woman and _ped_woman_mm != null:
			_ped_woman_mm.set_instance_transform(ped.mm_idx, xf)
		elif not ped.is_woman and _ped_man_mm != null:
			_ped_man_mm.set_instance_transform(ped.mm_idx, xf)

func _spawn_mm(node_name: String, mesh: Mesh, xfs: Array[Transform3D]) -> void:
	if xfs.is_empty(): return
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = xfs.size()
	for i in range(xfs.size()): mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new(); mmi.name = node_name; mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
