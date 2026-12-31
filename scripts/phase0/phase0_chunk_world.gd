class_name Phase0ChunkWorld
extends YemenWorld

## Phase 0 Engine-Independent Chunk Consumer (Godot 4.6.3 + Jolt Physics)
## Consumes ONLY res://world/chunks/chunk_000/chunk_000_scene.glb + chunk_000_manifest.json
## Zero procedural road/building generation inside the engine — pure deterministic chunk playback!

var chunk_load_ms: float = 0.0
var chunk_glb_sha256: String = ""
var chunk_static_dc: int = 0
var chunk_static_tris: int = 0
var _bldg_polys: Array[Dictionary] = []

func build_world() -> void:
	var t0 := Time.get_ticks_usec()
	var man_raw := FileAccess.get_file_as_string("res://world/chunks/chunk_000/chunk_000_manifest.json")
	var manifest: Dictionary = JSON.parse_string(man_raw)

	var orig: Dictionary = manifest.get("origin_wgs84", {})
	base_altitude_m = float(orig.get("copernicus_elev_m", 1909.9))
	total_distance_m = float(manifest.get("length_m", 500.0))
	license_text = "© OpenStreetMap (ODbL) • Copernicus DEM GLO-30 • Overture/GBA"
	var gb: Dictionary = manifest.get("geometry_budget", {})
	chunk_glb_sha256 = str(gb.get("deterministic_glb_sha256", ""))
	chunk_static_dc = int(gb.get("static_draw_calls", 4))
	chunk_static_tris = int(gb.get("total_triangles", 0))

	# 1. Populate road spline arrays directly from engine-independent manifest
	road_points.clear()
	road_tangents.clear()
	road_is_dual.clear()
	road_half_widths.clear()
	road_subsegs.clear()
	road_cum_dist.clear()
	var raw_road: Array = manifest.get("road_points", [])
	for rp in raw_road:
		road_points.append(Vector3(float(rp["x"]), float(rp["y"]), float(rp["z"])))
		road_tangents.append(Vector3(float(rp["tx"]), 0.0, float(rp["tz"])).normalized())
		road_is_dual.append(0) # Clean open 2-way road — ZERO median island per Faisal Layer-A!
		road_half_widths.append(float(rp.get("hw", 7.0)))
		road_subsegs.append(1)
		road_cum_dist.append(float(rp["d"]))

	dual_end_index = 0
	junction_index = maxi(0, road_points.size() - 1)
	junction_center = Vector3(99999.0, 0.0, 99999.0)
	waterfall_index = -1

	landmarks = [
		{"id": "p0_start", "name": "مثلث المواصلات (0 م)", "index": 3},
		{"id": "p0_mid", "name": "مقطع مثلث المواصلات (250 م)", "index": road_points.size() / 2},
		{"id": "p0_end", "name": "نهاية شريحة 500 م", "index": maxi(0, road_points.size() - 4)},
	]

	# 2. Load 2D building polygons from manifest for 0-penetration physics safety guard
	_bldg_polys.clear()
	for b in manifest.get("buildings", []):
		var poly2 := PackedVector2Array()
		for pt in b["poly"]:
			poly2.append(Vector2(float(pt[0]), float(pt[1])))
		_bldg_polys.append({
			"poly": poly2,
			"minx": float(b["minx"]),
			"maxx": float(b["maxx"]),
			"minz": float(b["minz"]),
			"maxz": float(b["maxz"]),
		})

	# 3. Load shared engine-independent GLB chunk (ONLY 4 static draw calls!) & attach Jolt trimesh colliders
	var chunk_packed = load("res://world/chunks/chunk_000/chunk_000_scene.glb")
	if chunk_packed is PackedScene:
		var inst: Node3D = chunk_packed.instantiate()
		inst.name = "Chunk000_GLB"
		add_child(inst)
		_setup_chunk_meshes(inst)

	# 4. Crisp Ibb morning highland atmosphere
	_setup_atmosphere()
	_recompute_atmosphere_targets()

	# 5. Verified POIs from manifest (Layer A/B only — zero invented names!)
	fuel_checkpoints.clear()
	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	for p in manifest.get("pois", []):
		var pname: String = str(p["name"])
		var px := float(p["x"]); var py := float(p["y"]); var pz := float(p["z"])
		var pos := Vector3(px, py, pz)
		if str(p.get("kind", "")) == "fuel" or "مارح" in pname:
			fuel_checkpoints.append({"name": pname, "pos": pos})
		var lbl := Label3D.new()
		lbl.text = "%s [%s]" % [pname, str(p.get("layer", "B"))]
		lbl.font = sign_font
		lbl.font_size = 34
		lbl.pixel_size = 0.0085
		lbl.modulate = Color(1.0, 0.96, 0.78) if str(p.get("layer", "B")) == "A" else Color(0.92, 0.97, 1.0)
		lbl.outline_size = 0
		lbl.double_sided = false
		lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		lbl.position = pos + Vector3(0.0, 7.5, 0.0)
		add_child(lbl)

	chunk_load_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[PHASE 0 GODOT] Loaded chunk_000 in %.2f ms (static_dc=%d, tris=%d, bldgs=%d)" % [chunk_load_ms, chunk_static_dc, chunk_static_tris, _bldg_polys.size()])

func _setup_chunk_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			var body := StaticBody3D.new()
			var is_bldg := ("Building" in mi.name)
			body.collision_layer = 2 if is_bldg else 1
			var shape := mi.mesh.create_trimesh_shape()
			if shape is ConcavePolygonShape3D:
				(shape as ConcavePolygonShape3D).backface_collision = true
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)
			mi.add_child(body)
	for ch in node.get_children():
		_setup_chunk_meshes(ch)

func get_right_lane_offset(_idx: int) -> float:
	return 3.4

func sample_terrain_height(wx: float, wz: float) -> float:
	if road_points.is_empty():
		return 0.0
	var idx := find_nearest_road_index(Vector3(wx, 0.0, wz))
	return road_points[idx].y

func resolve_building_collision(pos: Vector3, radius: float) -> Dictionary:
	var out_pos := pos
	var hit_any := false
	var hit_normal := Vector3.ZERO
	var p2 := Vector2(pos.x, pos.z)
	for b in _bldg_polys:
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
				best_out_n = Vector2(ab.y, -ab.x).normalized()
		if inside:
			p2 = best_closest + best_out_n * (radius + 0.12)
			hit_any = true
			hit_normal = Vector3(best_out_n.x, 0.0, best_out_n.y)
		elif best_d < radius:
			var push_dir := (p2 - best_closest)
			push_dir = push_dir.normalized() if push_dir.length_squared() > 0.00001 else best_out_n
			p2 = best_closest + push_dir * (radius + 0.06)
			hit_any = true
			hit_normal = Vector3(push_dir.x, 0.0, push_dir.y)
	out_pos.x = p2.x
	out_pos.z = p2.y
	return {"hit": hit_any, "pos": out_pos, "normal": hit_normal}
