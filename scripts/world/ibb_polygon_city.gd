class_name IbbPolygonCity
extends Node3D

## Builds the REAL OpenStreetMap Segment 1 city of Ibb (Al-Muwassalat -> Al-Maydan, 3.54 km):
## - 1,140 TRUE extruded OSM building footprint polygons (NO boxes!) with basalt stone foundations (zero float/sink!)
## - Authentic Ibb Yemeni stone/concrete architecture (warm ochre limestone, cream stone, basalt bands, Qamariya windows, shopfronts)
## - 146 real OSM branching asphalt side streets + continuous striped Yemeni sidewalks + street lamps
## - Handcrafted Hero Landmarks: Al-Muwassalat Triangle (CP1), Mafraq Maytam/Farza (CP2), Real Mosques & Petrol Stations, Al-Maydan Plaza (CP4)
## - 43 real named Arabic POIs & animated Yemeni pedestrians walking on sidewalks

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

func build_segment1(world: YemenWorld, parsed: Dictionary) -> void:
	_lamp_bulb_mat = StandardMaterial3D.new()
	_lamp_bulb_mat.albedo_color = Color(1.0, 0.95, 0.80)
	_lamp_bulb_mat.emission_enabled = true
	_lamp_bulb_mat.emission = Color(1.0, 0.84, 0.48)
	_lamp_bulb_mat.emission_energy_multiplier = 0.5

	_build_side_streets(parsed.get("sideStreets", []))
	_build_continuous_sidewalks_and_lamps(world)
	_build_extruded_osm_buildings(parsed.get("buildings", []))
	_build_hero_landmarks(world)
	_build_real_named_pois(world, parsed.get("pois", []))
	_build_yemeni_pedestrians(world)

func _make_ibb_facade_mat(base_col: Color, band_col: Color, with_shops: bool, modern: bool = false) -> StandardMaterial3D:
	# Authentic Ibb stone/concrete Yemeni facade baked at 512x512 (world-metric UV tiled — zero stretched windows!)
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

	# Dressed Yemeni stone block courses + basalt belts + white gypsum trims
	for y in range(512):
		if y % 16 == 0:
			for x in range(512): img.set_pixel(x, y, mortar)
		if (y / 16) % 2 == 0:
			for x in range(0, 512, 48):
				img.set_pixel(x, y, mortar)
		else:
			for x in range(24, 512, 48):
				img.set_pixel(x, y, mortar)
		if not modern and ((y >= 16 and y <= 26) or (y >= 166 and y <= 178) or (y >= 324 and y <= 336)):
			for x in range(512): img.set_pixel(x, y, band_col)
		if not modern and ((y >= 27 and y <= 34) or (y >= 179 and y <= 185)):
			for x in range(512): img.set_pixel(x, y, white_trim)

	# Upper residential floors: authentic proportions (3 windows across 8m tile)
	var floor_ys: Array[int] = [56, 206]
	for fy in floor_ys:
		for col in range(3):
			var wx0 := 34 + col * 160
			if not modern:
				# Arched white plaster Qamariya above window
				for dy in range(-20, 0):
					var hw := int(sqrt(maxf(0.0, 1.0 - pow(float(dy) / 20.0, 2.0))) * 34.0)
					for dx in range(-hw, hw):
						var px := wx0 + 42 + dx
						var py := fy + dy
						if px >= 0 and px < 512 and py >= 0 and py < 512:
							img.set_pixel(px, py, white_trim if abs(dx) > hw - 5 or dy < -15 else qamariya)
			for dy in range(0, 74):
				for dx in range(0, 84):
					var is_fr := (dx < 6 or dx >= 78 or dy < 5 or dy >= 69 or (dx >= 40 and dx <= 44))
					img.set_pixel(wx0 + dx, fy + dy, frame_wood if is_fr else win_dark)

	# Ground floor: either Yemeni commercial storefronts (شارع تعز shops) or traditional stone ground level
	if with_shops:
		for col in range(2):
			var sx0 := 22 + col * 246
			# Shop awning
			for dy in range(362, 392):
				for dx in range(0, 212):
					img.set_pixel(sx0 + dx, dy, awning_a if ((dx / 18) % 2 == 0) else awning_b)
			# Shop entrance / rolling metal shutter
			for dy in range(392, 508):
				for dx in range(6, 206):
					var c := shutter.darkened(0.16) if (dy % 8 == 0) else shutter
					if col == 0 and dy > 406 and dy < 492 and dx > 28 and dx < 178:
						c = Color(0.92, 0.84, 0.64) # Warm open shop display interior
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
	mat.roughness = 0.84
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func _build_extruded_osm_buildings(raw_blds: Array) -> void:
	# Batch ALL 1,140 real OSM polygons into 6 clean ArrayMeshes (Foundation + 4 Ibb Wall Styles + Exact Polygon Roofs!)
	var st_found := SurfaceTool.new(); st_found.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_roof := SurfaceTool.new(); st_roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_walls: Array[SurfaceTool] = []
	for _k in range(4):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_walls.append(st)

	var tank_xfs: Array[Transform3D] = []

	# Collision container for roadside polygons (Layer 2 = obstacle barrier)
	var col_body := StaticBody3D.new()
	col_body.name = "RealOSMPolygonColliders"
	col_body.collision_layer = 2
	col_body.collision_mask = 0
	add_child(col_body)
	var col_st := SurfaceTool.new()
	col_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_col := false

	for b in raw_blds:
		var raw_poly: Array = b["poly"]
		if raw_poly.size() < 3:
			continue

		var poly2 := PackedVector2Array()
		var cx := 0.0
		var cz := 0.0
		for pt in raw_poly:
			var vx: float = float(pt[0])
			var vz: float = float(pt[1])
			poly2.append(Vector2(vx, vz))
			cx += vx
			cz += vz
		cx /= float(poly2.size())
		cz /= float(poly2.size())

		var min_y: float = float(b["minY"])
		var max_y: float = float(b["maxY"])
		var h: float = float(b["h"])
		var bkind: String = str(b["k"])
		var style_idx: int = int(b["s"]) % 4
		var rd: float = float(b["rd"])

		# Stone foundation plinth goes deeply into hillside (minY - 2.6m) up to level pad (maxY + 0.45m) -> ZERO FLOATING!
		var f_bot := min_y - 2.6
		var f_top := max_y + 0.45
		var r_top := f_top + h

		# Choose authentic Ibb facade bucket (0=ochre shops, 1=cream limestone, 2=basalt stone house, 3=warm concrete)
		var wall_bucket := 0 if bkind == "shop" else (3 if bkind == "hospital" else (1 + (style_idx % 3)))
		var wst := st_walls[wall_bucket]

		var n := poly2.size()
		# Note: poly2 is CCW in XZ (positive signed area).
		# From OUTSIDE looking at edge p0 -> p1: p0 is on RIGHT, p1 is on LEFT!
		# Clockwise outward quad winding in Godot 4: (b0 -> t0 -> b1) and (b1 -> t0 -> t1)
		for i in range(n):
			var p0 := poly2[i]
			var p1 := poly2[(i + 1) % n]
			var edge_len := p0.distance_to(p1)
			var u_span := maxf(0.25, edge_len / 8.5)

			# 1. Dark Yemeni Basalt Foundation Plinth
			var fb0 := Vector3(p0.x, f_bot, p0.y)
			var fb1 := Vector3(p1.x, f_bot, p1.y)
			var ft0 := Vector3(p0.x, f_top, p0.y)
			var ft1 := Vector3(p1.x, f_top, p1.y)
			var vf := maxf(0.3, (f_top - f_bot) / 4.0)
			st_found.set_uv(Vector2(0, vf)); st_found.add_vertex(fb0)
			st_found.set_uv(Vector2(0, 0)); st_found.add_vertex(ft0)
			st_found.set_uv(Vector2(u_span, vf)); st_found.add_vertex(fb1)
			st_found.set_uv(Vector2(u_span, vf)); st_found.add_vertex(fb1)
			st_found.set_uv(Vector2(0, 0)); st_found.add_vertex(ft0)
			st_found.set_uv(Vector2(u_span, 0)); st_found.add_vertex(ft1)

			# 2. Upper Yemeni Architectural Facade Walls (true world-meter UV tiling!)
			var wt0 := Vector3(p0.x, r_top, p0.y)
			var wt1 := Vector3(p1.x, r_top, p1.y)
			var vw := clampf(h / 10.5, 0.65, 2.2)
			wst.set_uv(Vector2(0, vw)); wst.add_vertex(ft0)
			wst.set_uv(Vector2(0, 0)); wst.add_vertex(wt0)
			wst.set_uv(Vector2(u_span, vw)); wst.add_vertex(ft1)
			wst.set_uv(Vector2(u_span, vw)); wst.add_vertex(ft1)
			wst.set_uv(Vector2(0, 0)); wst.add_vertex(wt0)
			wst.set_uv(Vector2(u_span, 0)); wst.add_vertex(wt1)

			# Add obstacle collision mesh for buildings within 40m of street
			if rd < 40.0:
				has_col = true
				col_st.add_vertex(fb0); col_st.add_vertex(wt0); col_st.add_vertex(fb1)
				col_st.add_vertex(fb1); col_st.add_vertex(wt0); col_st.add_vertex(wt1)

		# 3. Exact Triangulated Polygon Roof (matches L-shapes, courtyards, irregular footprints!)
		var tris := Geometry2D.triangulate_polygon(poly2)
		for ti in range(0, tris.size(), 3):
			var a := poly2[tris[ti]]
			var b2 := poly2[tris[ti + 1]]
			var c := poly2[tris[ti + 2]]
			# Clockwise from above (+Y upward normal)
			st_roof.set_uv(Vector2(a.x * 0.1, a.y * 0.1)); st_roof.add_vertex(Vector3(a.x, r_top, a.y))
			st_roof.set_uv(Vector2(b2.x * 0.1, b2.y * 0.1)); st_roof.add_vertex(Vector3(b2.x, r_top, b2.y))
			st_roof.set_uv(Vector2(c.x * 0.1, c.y * 0.1)); st_roof.add_vertex(Vector3(c.x, r_top, c.y))

		# Iconic Yemeni rooftop water tank on ~40% of buildings
		if int(b["id"]) % 5 < 2:
			tank_xfs.append(Transform3D(Basis.IDENTITY, Vector3(cx, r_top + 0.72, cz)))

	# Commit Foundation Mesh (Dark dressed Yemeni volcanic basalt)
	st_found.generate_normals()
	var f_mesh := st_found.commit()
	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
	f_mat.albedo_color = Color(0.32, 0.30, 0.28)
	f_mat.roughness = 0.92
	f_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	f_mesh.surface_set_material(0, f_mat)
	var f_mi := MeshInstance3D.new(); f_mi.name = "OSMStoneFoundations"; f_mi.mesh = f_mesh
	add_child(f_mi)

	# Commit 4 Authentic Warm Sunlit Ibb Architectural Wall Meshes (matte Yemeni stone — zero icy glare!)
	var wall_mats: Array[StandardMaterial3D] = [
		_make_ibb_facade_mat(Color(0.74, 0.65, 0.53), Color(0.28, 0.25, 0.23), true, false),   # 0: Al-Majd/Taiz Commercial Shops
		_make_ibb_facade_mat(Color(0.78, 0.70, 0.57), Color(0.30, 0.26, 0.23), false, false),  # 1: Warm Ochre Limestone Ibb House
		_make_ibb_facade_mat(Color(0.62, 0.57, 0.50), Color(0.24, 0.22, 0.20), false, false),  # 2: Grey-Basalt Traditional House
		_make_ibb_facade_mat(Color(0.76, 0.74, 0.69), Color(0.24, 0.34, 0.42), true, true),    # 3: Modern Ibb Concrete / Clinic
	]
	for k in range(4):
		st_walls[k].generate_normals()
		var wm := st_walls[k].commit()
		if wm.get_surface_count() > 0:
			wall_mats[k].roughness = 0.94
			wall_mats[k].metallic_specular = 0.12
			wall_mats[k].cull_mode = BaseMaterial3D.CULL_DISABLED
			wm.surface_set_material(0, wall_mats[k])
			var mi := MeshInstance3D.new()
			mi.name = "OSMBuildingsStyle_%d" % k
			mi.mesh = wm
			add_child(mi)

	# Commit Exact Polygon Roofs
	st_roof.generate_normals()
	var r_mesh := st_roof.commit()
	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
	r_mat.albedo_color = Color(0.56, 0.52, 0.47)
	r_mat.roughness = 0.95
	r_mat.metallic_specular = 0.08
	r_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	r_mesh.surface_set_material(0, r_mat)
	var r_mi := MeshInstance3D.new(); r_mi.name = "OSMPolygonRoofs"; r_mi.mesh = r_mesh
	add_child(r_mi)

	# Commit Rooftop Water Tanks
	var tank_mat := StandardMaterial3D.new(); tank_mat.albedo_color = Color(0.16, 0.17, 0.19); tank_mat.roughness = 0.45
	var tank_m := CylinderMesh.new(); tank_m.top_radius = 0.68; tank_m.bottom_radius = 0.68; tank_m.height = 1.40; tank_m.radial_segments = 10; tank_m.material = tank_mat
	_spawn_mm("RooftopWaterTanks", tank_m, tank_xfs)

	# Commit Building Obstacle Colliders
	if has_col:
		var cm := col_st.commit()
		var cs := CollisionShape3D.new()
		cs.shape = cm.create_trimesh_shape()
		col_body.add_child(cs)

func _build_side_streets(side_streets: Array) -> void:
	if side_streets.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for ss in side_streets:
		var pts: Array = ss["points"]
		if pts.size() < 2:
			continue
		var hw: float = float(ss.get("width", 5.8)) * 0.5
		for i in range(pts.size() - 1):
			var p0 := Vector3(float(pts[i]["x"]), float(pts[i]["y"]), float(pts[i]["z"]))
			var p1 := Vector3(float(pts[i + 1]["x"]), float(pts[i + 1]["y"]), float(pts[i + 1]["z"]))
			var dir := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
			if dir.length_squared() < 0.01:
				continue
			var r := dir.normalized().cross(Vector3.UP).normalized()
			var l0 := p0 - r * hw
			var ri0 := p0 + r * hw
			var l1 := p1 - r * hw
			var ri1 := p1 + r * hw
			# Clockwise upward (+Y)
			st.set_uv(Vector2(0, 0)); st.add_vertex(l0)
			st.set_uv(Vector2(0, 1)); st.add_vertex(l1)
			st.set_uv(Vector2(1, 0)); st.add_vertex(ri0)
			st.set_uv(Vector2(1, 0)); st.add_vertex(ri0)
			st.set_uv(Vector2(0, 1)); st.add_vertex(l1)
			st.set_uv(Vector2(1, 1)); st.add_vertex(ri1)

	st.generate_normals()
	var m := st.commit()
	if m.get_surface_count() > 0:
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://assets/textures/asphalt_diff.jpg")
		mat.albedo_color = Color(0.42, 0.43, 0.45)
		mat.roughness = 0.88
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(0.14, 0.14, 0.14)
		m.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.name = "RealOSMSideStreets"
		mi.mesh = m
		mi.create_trimesh_collision() # Layer 1 = Drivable side streets!
		add_child(mi)

func _build_continuous_sidewalks_and_lamps(world: YemenWorld) -> void:
	# Warm matte city sidewalks inside Ibb (i < 310), and authentic narrow basalt mountain shoulders on Tal'at Ba'dan!
	var count := world.road_points.size()
	if count < 2:
		return

	var sw_st := SurfaceTool.new()
	sw_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mtn_st := SurfaceTool.new()
	mtn_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner_off := YemenWorld.ROAD_HALF_WIDTH + 0.02
	var sw_h := 0.44 # 10cm curb above raised +0.34m asphalt
	var has_sw := false
	var has_mtn := false

	for i in range(count - 1):
		var p0 := world.road_points[i]
		var p1 := world.road_points[i + 1]
		var r0 := world.road_tangents[i].cross(Vector3.UP).normalized()
		var r1 := world.road_tangents[i + 1].cross(Vector3.UP).normalized()
		var v0 := world.road_cum_dist[i] / 5.5
		var v1 := world.road_cum_dist[i + 1] / 5.5

		if i < 310:
			var outer_off := YemenWorld.ROAD_HALF_WIDTH + 2.55
			var li0 := p0 - r0 * inner_off + Vector3(0, sw_h, 0)
			var lo0 := p0 - r0 * outer_off + Vector3(0, sw_h, 0)
			var li1 := p1 - r1 * inner_off + Vector3(0, sw_h, 0)
			var lo1 := p1 - r1 * outer_off + Vector3(0, sw_h, 0)
			sw_st.set_uv(Vector2(0, v0)); sw_st.add_vertex(lo0)
			sw_st.set_uv(Vector2(0, v1)); sw_st.add_vertex(lo1)
			sw_st.set_uv(Vector2(1, v0)); sw_st.add_vertex(li0)
			sw_st.set_uv(Vector2(1, v0)); sw_st.add_vertex(li0)
			sw_st.set_uv(Vector2(0, v1)); sw_st.add_vertex(lo1)
			sw_st.set_uv(Vector2(1, v1)); sw_st.add_vertex(li1)

			var ri0 := p0 + r0 * inner_off + Vector3(0, sw_h, 0)
			var ro0 := p0 + r0 * outer_off + Vector3(0, sw_h, 0)
			var ri1 := p1 + r1 * inner_off + Vector3(0, sw_h, 0)
			var ro1 := p1 + r1 * outer_off + Vector3(0, sw_h, 0)
			sw_st.set_uv(Vector2(1, v0)); sw_st.add_vertex(ri0)
			sw_st.set_uv(Vector2(1, v1)); sw_st.add_vertex(ri1)
			sw_st.set_uv(Vector2(0, v0)); sw_st.add_vertex(ro0)
			sw_st.set_uv(Vector2(0, v0)); sw_st.add_vertex(ro0)
			sw_st.set_uv(Vector2(1, v1)); sw_st.add_vertex(ri1)
			sw_st.set_uv(Vector2(0, v1)); sw_st.add_vertex(ro1)
			has_sw = true
		else:
			var outer_m := YemenWorld.ROAD_HALF_WIDTH + 1.15
			var li0 := p0 - r0 * inner_off + Vector3(0, 0.34, 0)
			var lo0 := p0 - r0 * outer_m + Vector3(0, 0.24, 0)
			var li1 := p1 - r1 * inner_off + Vector3(0, 0.34, 0)
			var lo1 := p1 - r1 * outer_m + Vector3(0, 0.24, 0)
			mtn_st.set_uv(Vector2(0, v0)); mtn_st.add_vertex(lo0)
			mtn_st.set_uv(Vector2(0, v1)); mtn_st.add_vertex(lo1)
			mtn_st.set_uv(Vector2(1, v0)); mtn_st.add_vertex(li0)
			mtn_st.set_uv(Vector2(1, v0)); mtn_st.add_vertex(li0)
			mtn_st.set_uv(Vector2(0, v1)); mtn_st.add_vertex(lo1)
			mtn_st.set_uv(Vector2(1, v1)); mtn_st.add_vertex(li1)

			var ri0 := p0 + r0 * inner_off + Vector3(0, 0.34, 0)
			var ro0 := p0 + r0 * outer_m + Vector3(0, 0.24, 0)
			var ri1 := p1 + r1 * inner_off + Vector3(0, 0.34, 0)
			var ro1 := p1 + r1 * outer_m + Vector3(0, 0.24, 0)
			mtn_st.set_uv(Vector2(1, v0)); mtn_st.add_vertex(ri0)
			mtn_st.set_uv(Vector2(1, v1)); mtn_st.add_vertex(ri1)
			mtn_st.set_uv(Vector2(0, v0)); mtn_st.add_vertex(ro0)
			mtn_st.set_uv(Vector2(0, v0)); mtn_st.add_vertex(ro0)
			mtn_st.set_uv(Vector2(1, v1)); mtn_st.add_vertex(ri1)
			mtn_st.set_uv(Vector2(0, v1)); mtn_st.add_vertex(ro1)
			has_mtn = true

	if has_sw:
		sw_st.generate_normals()
		var sw_mesh := sw_st.commit()
		var curb_img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		curb_img.fill(Color(0.39, 0.36, 0.32))
		for y in range(128):
			var is_w := ((y / 32) % 2 == 0)
			for x in range(106, 128):
				curb_img.set_pixel(x, y, Color(0.76, 0.73, 0.67) if is_w else Color(0.14, 0.14, 0.14))
			if y % 32 == 0:
				for x in range(106): curb_img.set_pixel(x, y, Color(0.31, 0.29, 0.26))
		curb_img.generate_mipmaps()
		var sw_mat := StandardMaterial3D.new()
		sw_mat.albedo_texture = ImageTexture.create_from_image(curb_img)
		sw_mat.roughness = 0.96
		sw_mat.metallic_specular = 0.08
		sw_mesh.surface_set_material(0, sw_mat)

		var sw_mi := MeshInstance3D.new()
		sw_mi.name = "ContinuousIbbSidewalks"
		sw_mi.mesh = sw_mesh
		sw_mi.create_trimesh_collision()
		add_child(sw_mi)

	if has_mtn:
		mtn_st.generate_normals()
		var mm_mesh := mtn_st.commit()
		var m_mat := StandardMaterial3D.new()
		m_mat.albedo_texture = load("res://assets/textures/rock_diff.jpg")
		m_mat.albedo_color = Color(0.42, 0.39, 0.34)
		m_mat.roughness = 0.96
		m_mat.metallic_specular = 0.06
		mm_mesh.surface_set_material(0, m_mat)
		var m_mi := MeshInstance3D.new()
		m_mi.name = "MountainRoadShoulders"
		m_mi.mesh = mm_mesh
		m_mi.create_trimesh_collision()
		add_child(m_mi)

	# Street light poles inside Ibb city (i < 310) + concrete mountain road bollards along Tal'at Ba'dan!
	var pole_xfs: Array[Transform3D] = []
	var bulb_xfs: Array[Transform3D] = []
	var bollard_xfs: Array[Transform3D] = []
	for i in range(3, count - 2, 3):
		var rp := world.road_points[i]
		var fwd := world.road_tangents[i]
		var right := fwd.cross(Vector3.UP).normalized()
		var side := 1.0 if ((i / 3) % 2 == 0) else -1.0
		var yaw := atan2(fwd.x, fwd.z)
		if i < 310:
			var base := rp + right * (side * (YemenWorld.ROAD_HALF_WIDTH + 1.45))
			pole_xfs.append(Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, 3.8, 0)))
			bulb_xfs.append(Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, 7.5, 0) - right * (side * 1.15)))
		else:
			var b_sides: Array[float] = [-1.0, 1.0]
			for bs in b_sides:
				var bp := rp + right * (bs * (YemenWorld.ROAD_HALF_WIDTH + 0.72)) + Vector3(0, 0.72, 0)
				bollard_xfs.append(Transform3D(Basis(Vector3.UP, yaw), bp))

	var pole_mat := StandardMaterial3D.new(); pole_mat.albedo_color = Color(0.30, 0.33, 0.36); pole_mat.metallic = 0.65; pole_mat.roughness = 0.40
	var pole_m := CylinderMesh.new(); pole_m.top_radius = 0.08; pole_m.bottom_radius = 0.14; pole_m.height = 7.6; pole_m.radial_segments = 8; pole_m.material = pole_mat
	_spawn_mm("IbbStreetLampPoles", pole_m, pole_xfs)

	var bulb_m := BoxMesh.new(); bulb_m.size = Vector3(0.95, 0.16, 0.34); bulb_m.material = _lamp_bulb_mat
	_spawn_mm("IbbStreetLampBulbs", bulb_m, bulb_xfs)

	var bol_mat := StandardMaterial3D.new(); bol_mat.albedo_color = Color(0.76, 0.73, 0.66); bol_mat.roughness = 0.92; bol_mat.metallic_specular = 0.08
	var bol_m := BoxMesh.new(); bol_m.size = Vector3(0.28, 0.92, 0.28); bol_m.material = bol_mat
	_spawn_mm("MountainRoadBollards", bol_m, bollard_xfs)

func _build_hero_landmarks(world: YemenWorld) -> void:
	# 4 Handcrafted Yemeni highway gantries at the exact 4 Segment 1 checkpoints!
	if world.road_points.size() < 20:
		return
	var i_majd := maxi(15, world.get_landmark_index("cp2_almajd") + 4)
	var i_naqil := maxi(50, world.get_landmark_index("cp3_ras_alnaqil") + 4)
	_build_overhead_gantry(world, 9, "مثلث المواصلات • إب", "طوالي جولة المجد ← طلعة بعدان ← الميدان")
	_build_overhead_gantry(world, i_majd, "جولة المجد • مستشفى المجد", "طلعة بعدان والنقيل ← رأس النقيل ← الميدان")
	_build_overhead_gantry(world, i_naqil, "طلعة بعدان • رأس النقيل", "الوجرة ← الميدان ← طبيع ← شوط الفرس")
	_build_overhead_gantry(world, world.road_points.size() - 5, "الميدان • بعدان (نهاية المقطع 1)", "طبيع ← نجد العقماء ← الضوج ← شوط الفرس")

func _build_overhead_gantry(world: YemenWorld, road_idx: int, title_txt: String, sub_txt: String) -> void:
	var idx := clampi(road_idx, 0, world.road_points.size() - 1)
	var rp := world.road_points[idx]
	var fwd := world.road_tangents[idx]
	var g_root := Node3D.new()
	g_root.position = rp
	g_root.look_at(rp + fwd, Vector3.UP) # +Z faces approaching driver cleanly!
	add_child(g_root)

	var steel := StandardMaterial3D.new(); steel.albedo_color = Color(0.62, 0.66, 0.70); steel.metallic = 0.75; steel.roughness = 0.35
	var board_m := StandardMaterial3D.new(); board_m.albedo_color = Color(0.04, 0.30, 0.18); board_m.roughness = 0.42
	var trim_gold := StandardMaterial3D.new(); trim_gold.albedo_color = Color(0.90, 0.74, 0.26); trim_gold.roughness = 0.38

	var span := YemenWorld.ROAD_HALF_WIDTH + 1.85
	var pxs: Array[float] = [-span, span]
	for sx in pxs:
		var pil := MeshInstance3D.new()
		var pm := CylinderMesh.new(); pm.top_radius = 0.20; pm.bottom_radius = 0.24; pm.height = 8.0; pm.radial_segments = 10; pm.material = steel
		pil.mesh = pm; pil.position = Vector3(sx, 4.0, 0)
		g_root.add_child(pil)

	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(span * 2.0 + 0.5, 0.32, 0.32); bm.material = steel
	beam.mesh = bm; beam.position = Vector3(0, 7.65, -0.22)
	g_root.add_child(beam)

	var sign_b := MeshInstance3D.new()
	var sbm := BoxMesh.new(); sbm.size = Vector3(13.2, 2.55, 0.22); sbm.material = board_m
	sign_b.mesh = sbm; sign_b.position = Vector3(0, 6.85, 0)
	g_root.add_child(sign_b)

	var border_top := MeshInstance3D.new()
	var btm := BoxMesh.new(); btm.size = Vector3(13.4, 0.14, 0.26); btm.material = trim_gold
	border_top.mesh = btm; border_top.position = Vector3(0, 8.15, 0)
	g_root.add_child(border_top)

	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var szs: Array[float] = [1.0, -1.0]
	for sz in szs:
		var lbl := Label3D.new()
		lbl.text = title_txt + "\n" + sub_txt
		lbl.font = sign_font
		lbl.font_size = 38
		lbl.pixel_size = 0.010
		lbl.modulate = Color(1.0, 0.99, 0.94)
		lbl.outline_size = 5
		lbl.outline_modulate = Color(0.02, 0.12, 0.08)
		lbl.position = Vector3(0, 6.85, sz * 0.14)
		if sz < 0.0:
			lbl.rotation_degrees = Vector3(0, 180.0, 0)
		g_root.add_child(lbl)

func _build_real_named_pois(world: YemenWorld, raw_pois: Array) -> void:
	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var mosque_white := StandardMaterial3D.new(); mosque_white.albedo_color = Color(0.95, 0.95, 0.92); mosque_white.roughness = 0.72
	var dome_gold := StandardMaterial3D.new(); dome_gold.albedo_color = Color(0.84, 0.70, 0.26); dome_gold.metallic = 0.55; dome_gold.roughness = 0.28
	var fuel_red := StandardMaterial3D.new(); fuel_red.albedo_color = Color(0.80, 0.14, 0.12); fuel_red.roughness = 0.42
	var fuel_white := StandardMaterial3D.new(); fuel_white.albedo_color = Color(0.95, 0.95, 0.94); fuel_white.roughness = 0.50

	for p in raw_pois:
		var pname: String = str(p["name"])
		var kind: String = str(p["kind"])
		var px: float = float(p["x"])
		var py: float = float(p["y"])
		var pz: float = float(p["z"])
		var rd: float = float(p["rd"])
		var ri: int = clampi(int(p["ri"]), 0, world.road_points.size() - 1)

		var rp := world.road_points[ri]
		var fwd := world.road_tangents[ri]
		var right := fwd.cross(Vector3.UP).normalized()
		var to_p := Vector3(px - rp.x, 0.0, pz - rp.z)
		var side_sign := 1.0 if to_p.dot(right) >= 0.0 else -1.0

		# Respect strict exclusion corridor for POI props too (>= 11.2m from centerline!)
		var pos := Vector3(px, py, pz)
		if rd < 11.2:
			pos = rp + right * (side_sign * 11.4)

		var poi_root := Node3D.new()
		poi_root.position = pos
		add_child(poi_root)

		var label_y := 5.6
		if kind == "place_of_worship" or "جامع" in pname or "مسجد" in pname:
			label_y = 14.5
			var dome := MeshInstance3D.new()
			var dm := SphereMesh.new(); dm.radius = 3.2; dm.height = 4.6; dm.material = dome_gold
			dome.mesh = dm; dome.position = Vector3(0, 6.4, 0)
			poi_root.add_child(dome)
			var mina := MeshInstance3D.new()
			var mm := CylinderMesh.new(); mm.top_radius = 0.65; mm.bottom_radius = 1.0; mm.height = 17.5; mm.material = mosque_white
			mina.mesh = mm; mina.position = Vector3(3.6, 8.75, 3.6)
			poi_root.add_child(mina)
		elif kind == "fuel" or "محطة" in pname or "مارح" in pname:
			label_y = 6.8
			var canopy := MeshInstance3D.new()
			var cm := BoxMesh.new(); cm.size = Vector3(11.0, 1.0, 6.4); cm.material = fuel_red
			canopy.mesh = cm; canopy.position = Vector3(0, 4.8, 0)
			poi_root.add_child(canopy)
			var pxs: Array[float] = [-3.8, 3.8]
			for cx in pxs:
				var col := MeshInstance3D.new(); var clm := BoxMesh.new(); clm.size = Vector3(0.5, 4.6, 0.5); clm.material = fuel_white
				col.mesh = clm; col.position = Vector3(cx, 2.3, 0); poi_root.add_child(col)

		var badge_col := Color(0.98, 0.96, 0.86)
		var out_col := Color(0.05, 0.22, 0.14)
		if kind == "hospital" or kind == "clinic":
			badge_col = Color(0.92, 0.98, 1.0); out_col = Color(0.05, 0.26, 0.52)
		elif kind == "restaurant" or kind == "fuel":
			badge_col = Color(1.0, 0.92, 0.62); out_col = Color(0.46, 0.10, 0.08)

		var lbl := Label3D.new()
		lbl.text = pname
		lbl.font = sign_font
		lbl.font_size = 42
		lbl.pixel_size = 0.0105
		lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		lbl.modulate = badge_col
		lbl.outline_size = 7
		lbl.outline_modulate = out_col
		lbl.position = Vector3(0, label_y, 0)
		poi_root.add_child(lbl)

func _build_yemeni_pedestrians(world: YemenWorld) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 96744
	var skin_mat := StandardMaterial3D.new(); skin_mat.albedo_color = Color(0.76, 0.58, 0.44); skin_mat.roughness = 0.78
	var thobe_colors: Array[Color] = [
		Color(0.95, 0.94, 0.91), Color(0.86, 0.83, 0.76), Color(0.24, 0.30, 0.38), Color(0.38, 0.24, 0.16),
	]
	var maawiz_colors: Array[Color] = [
		Color(0.18, 0.26, 0.36), Color(0.54, 0.18, 0.16), Color(0.16, 0.36, 0.22), Color(0.93, 0.92, 0.88),
	]
	var shawl_mat := StandardMaterial3D.new(); shawl_mat.albedo_color = Color(0.86, 0.24, 0.20); shawl_mat.roughness = 0.85

	var head_m := SphereMesh.new(); head_m.radius = 0.16; head_m.height = 0.32; head_m.radial_segments = 8; head_m.rings = 5; head_m.material = skin_mat
	var turban_m := CylinderMesh.new(); turban_m.top_radius = 0.17; turban_m.bottom_radius = 0.18; turban_m.height = 0.12; turban_m.radial_segments = 8; turban_m.material = shawl_mat
	var leg_m := BoxMesh.new(); leg_m.size = Vector3(0.14, 0.68, 0.14)

	var count := 0
	for i in range(4, world.road_points.size() - 4, 5):
		if count >= 64:
			break
		count += 1
		var rp := world.road_points[i]
		var fwd := world.road_tangents[i]
		var right := fwd.cross(Vector3.UP).normalized()
		var side := 1.0 if (count % 2 == 0) else -1.0
		var base := rp + right * (side * (YemenWorld.ROAD_HALF_WIDTH + 1.65)) + Vector3(0, 0.30, 0)

		var p_node := Node3D.new()
		p_node.position = base
		add_child(p_node)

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
		ped.phase = rng.randf_range(0.0, TAU); ped.speed = rng.randf_range(0.95, 1.45); ped.walk_range = rng.randf_range(5.0, 12.0)
		_pedestrians.append(ped)

func update_city(dt: float, player_pos: Vector3, time_mode: int) -> void:
	if _lamp_bulb_mat:
		var glow := 4.5 if time_mode == 2 else (2.2 if time_mode == 1 else 0.45)
		_lamp_bulb_mat.emission_energy_multiplier = lerpf(_lamp_bulb_mat.emission_energy_multiplier, glow, 1.0 - exp(-3.0 * dt))

	for ped in _pedestrians:
		if ped.base_pos.distance_squared_to(player_pos) > 28000.0:
			continue
		ped.phase += dt * ped.speed
		var offset := sin(ped.phase * 0.35) * ped.walk_range
		var move_sign := 1.0 if cos(ped.phase * 0.35) >= 0.0 else -1.0
		var pos := ped.base_pos + ped.walk_dir * offset
		ped.root.position = pos
		var look_d := ped.walk_dir * move_sign
		if look_d.length_squared() > 0.001:
			ped.root.look_at(pos + look_d, Vector3.UP)
		var swing := sin(ped.phase * 4.5) * 0.48
		ped.leg_l.rotation.x = swing
		ped.leg_r.rotation.x = -swing

func _spawn_mm(node_name: String, mesh: Mesh, xfs: Array[Transform3D]) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new(); mmi.name = node_name; mmi.multimesh = mm
	add_child(mmi)
