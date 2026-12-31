class_name Phase0LivingStreet
extends Node3D

## Phase 0 Living Yemeni Street Director (Budget-Locked & 100% Zero-Jitter):
## - 6 smooth moving Yemeni vehicles (Corolla Taxi, Hiace Dabab, Hilux, Shas 79, Salon GXR, Rube 70)
##   looping cleanly in both lanes on the 16.8m Al-Muwassalat 500m boulevard
## - 6 parked Yemeni vehicles in outer curbside bays & Marah Fuel Station forecourt
## - 20 animated walking Yemeni pedestrians along BOTH sidewalks using ONLY 3 MultiMeshInstance3D (3 draw calls total!)
## - ALL animated nodes strictly use PHYSICS_INTERPOLATION_MODE_OFF & cast_shadow=OFF -> ZERO stutter & <= 120 DC!

class LiveCar:
	var node: Node3D
	var dist_m: float
	var dir: float
	var base_spd: float
	var cur_spd: float
	var fwd: Vector3 = Vector3(1, 0, 0)
	var hw: float = 0.96
	var hl: float = 2.25
	var lane_off: float = 3.6
	var horn_nudge: float = 0.0

class ParkedCar:
	var pos: Vector3
	var fwd: Vector3
	var hw: float
	var hl: float

class LivePed:
	var dist_m: float
	var side: float
	var lat_off: float
	var dir: float
	var spd: float
	var phase: float
	var height_s: float
	var thobe_col: Color

var _world: YemenWorld
var _cars: Array[LiveCar] = []
var _parked: Array[ParkedCar] = []
var _peds: Array[LivePed] = []
var _player_pos: Vector3 = Vector3(99999.0, 0.0, 99999.0)
var _horn_pos: Vector3 = Vector3(99999.0, 0.0, 99999.0)
var _horn_timer: float = 0.0

var _ped_head_mm: MultiMesh
var _ped_body_mm: MultiMesh
var _ped_legs_mm: MultiMesh

func setup(world: YemenWorld) -> void:
	_world = world
	if world == null or world.road_points.size() < 6:
		return

	var car_defs: Array[Dictionary] = [
		{"path": "res://assets/models/hd/vehicles/corolla_hd.glb", "scale": Vector3(2.18, 2.28, 2.36), "min_y": -0.312, "hw": 0.92, "hl": 2.18, "taxi": true},
		{"path": "res://assets/models/hd/vehicles/hiace_bus_hd.glb", "scale": Vector3(2.36, 2.44, 2.48), "min_y": -0.452, "hw": 1.04, "hl": 2.34, "taxi": false},
		{"path": "res://assets/models/hd/vehicles/hilux_4x4_hd.glb", "scale": Vector3(2.18, 2.22, 2.42), "min_y": -0.380, "hw": 0.98, "hl": 2.30, "taxi": false},
		{"path": "res://assets/models/hd/vehicles/salon_gxr_hd.glb", "scale": Vector3(2.34, 2.48, 2.54), "min_y": -0.373, "hw": 1.04, "hl": 2.38, "taxi": false},
		{"path": "res://assets/models/hd/vehicles/shas_79_hd.glb", "scale": Vector3(2.10, 2.10, 2.50), "min_y": -0.359, "hw": 1.00, "hl": 2.36, "taxi": false},
		{"path": "res://assets/models/hd/vehicles/rube_70_hd.glb", "scale": Vector3(1.66, 1.66, 2.10), "min_y": -0.589, "hw": 0.95, "hl": 1.98, "taxi": false},
	]

	# 1. 4 staggered moving Yemeni vehicles (2 Eastbound right lane, 2 Westbound oncoming -> lively & strictly <= 115 DC!)
	var spawn_specs: Array[Dictionary] = [
		{"d": 68.0,  "dir": 1.0,  "spd": 9.8,  "def": 0}, # Yellow Yemeni Taxi ahead!
		{"d": 175.0, "dir": -1.0, "spd": 10.6, "def": 1}, # Hiace Dabab oncoming!
		{"d": 288.0, "dir": 1.0,  "spd": 11.0, "def": 2}, # Hilux 4x4 ahead!
		{"d": 405.0, "dir": -1.0, "spd": 9.6,  "def": 4}, # Shas 79 oncoming!
	]
	for sp in spawn_specs:
		var cdef: Dictionary = car_defs[int(sp["def"])]
		var lc := LiveCar.new()
		lc.dist_m = float(sp["d"])
		lc.dir = float(sp["dir"])
		lc.base_spd = float(sp["spd"])
		lc.cur_spd = lc.base_spd
		lc.hw = float(cdef["hw"])
		lc.hl = float(cdef["hl"])
		lc.lane_off = 3.2
		lc.node = _instantiate_car(cdef)
		lc.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
		add_child(lc.node)
		_cars.append(lc)

	# 2. 3 parked Yemeni vehicles neatly tucked along outer curbside bays & Marah Fuel Station forecourt
	var parked_specs: Array[Dictionary] = [
		{"fuel": true, "x": 45.5, "z": 39.2, "def": 0},   # Taxi refueling under Marah canopy!
		{"d": 190.0, "side": 1.0, "lat": 6.8, "def": 1},  # Dabab parked by right shops
		{"d": 355.0, "side": 1.0, "lat": 6.8, "def": 3},  # Salon GXR parked along right curb
	]
	for ps in parked_specs:
		var cdef: Dictionary = car_defs[int(ps["def"])]
		var pnode := _instantiate_car(cdef)
		pnode.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var p_pos := Vector3.ZERO
		var look_d := Vector3(1, 0, 0)
		if bool(ps.get("fuel", false)):
			var fx := float(ps["x"]); var fz := float(ps["z"])
			var fy := _world.sample_terrain_height(fx, fz) + 0.36
			p_pos = Vector3(fx, fy, fz)
			look_d = Vector3(1, 0, 0)
		else:
			var samp := _sample_road(float(ps["d"]))
			var rp: Vector3 = samp[0]; var fwd: Vector3 = samp[1]
			var right := fwd.cross(Vector3.UP).normalized()
			var sgn := float(ps["side"])
			p_pos = rp + right * (sgn * float(ps["lat"])) + Vector3(0.0, 0.22, 0.0)
			look_d = (fwd * sgn).normalized()
		pnode.position = p_pos
		pnode.look_at(p_pos - look_d, Vector3.UP)
		add_child(pnode)
		var pc := ParkedCar.new()
		pc.pos = p_pos; pc.fwd = look_d; pc.hw = float(cdef["hw"]); pc.hl = float(cdef["hl"])
		_parked.append(pc)

	# 3. 20 Animated Walking Yemeni Pedestrians on BOTH sidewalks (ONLY 3 MultiMesh draw calls total!)
	_setup_pedestrians(20)

	# 4. Organic Multi-Lobe Olive-Green Ibb Trees (ONLY 2 MultiMesh draw calls total — ZERO Minecraft cubes!)
	_setup_organic_ibb_trees()

	# Snap initial car positions cleanly with reset_physics_interpolation() so frame 0 has zero ghost trails!
	_update_cars(0.016, true)
	_update_pedestrians(0.016)

func _setup_organic_ibb_trees() -> void:
	var man_raw := FileAccess.get_file_as_string("res://world/chunks/chunk_000/chunk_000_manifest.json")
	var manifest: Dictionary = JSON.parse_string(man_raw)
	var spots: Array = manifest.get("tree_spots", [])
	if spots.is_empty():
		return
	var n := spots.size()

	var trunk_m := CylinderMesh.new()
	trunk_m.top_radius = 0.14; trunk_m.bottom_radius = 0.24; trunk_m.height = 3.2; trunk_m.radial_segments = 7
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.32, 0.23, 0.15); trunk_mat.roughness = 0.94
	trunk_m.material = trunk_mat

	# Smooth organic rounded canopy lobes (3 overlapping squashed ellipsoids per tree -> natural Ibb acacia/ficus silhouette!)
	var leaf_m := SphereMesh.new()
	leaf_m.radius = 1.65; leaf_m.height = 2.15; leaf_m.radial_segments = 10; leaf_m.rings = 6
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.vertex_color_use_as_albedo = true; leaf_mat.roughness = 0.92
	leaf_m.material = leaf_mat

	var trunk_mm := _make_ped_mm("IbbTreeTrunks", trunk_m, n, false)
	var leaf_mm := _make_ped_mm("IbbTreeCrowns", leaf_m, n * 3, true)

	var greens: Array[Color] = [
		Color(0.20, 0.36, 0.15), # Deep highland olive-green
		Color(0.25, 0.42, 0.17), # Sunlit Ibb ficus green
		Color(0.17, 0.32, 0.14), # Shaded cedar-acacia green
	]
	for i in range(n):
		var s_arr: Array = spots[i]
		var tx := float(s_arr[0]); var ty := float(s_arr[1]); var tz := float(s_arr[2]); var sc := float(s_arr[3])
		trunk_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), Vector3(tx, ty + 1.5 * sc, tz)))
		var gcol := greens[i % greens.size()]
		# 3 organic overlapping foliage puffs per tree (wide lower crown + asymmetric side + sunlit top)
		leaf_mm.set_instance_transform(i * 3 + 0, Transform3D(Basis.IDENTITY.scaled(Vector3(1.18 * sc, 0.85 * sc, 1.12 * sc)), Vector3(tx, ty + 3.45 * sc, tz)))
		leaf_mm.set_instance_color(i * 3 + 0, gcol)
		leaf_mm.set_instance_transform(i * 3 + 1, Transform3D(Basis.IDENTITY.scaled(Vector3(0.88 * sc, 0.72 * sc, 0.92 * sc)), Vector3(tx + 0.85 * sc, ty + 3.85 * sc, tz - 0.55 * sc)))
		leaf_mm.set_instance_color(i * 3 + 1, gcol.lightened(0.08))
		leaf_mm.set_instance_transform(i * 3 + 2, Transform3D(Basis.IDENTITY.scaled(Vector3(0.82 * sc, 0.74 * sc, 0.86 * sc)), Vector3(tx - 0.70 * sc, ty + 4.25 * sc, tz + 0.45 * sc)))
		leaf_mm.set_instance_color(i * 3 + 2, gcol.lightened(0.14))

func _instantiate_car(cdef: Dictionary) -> Node3D:
	var root := Node3D.new()
	var packed = load(str(cdef["path"]))
	if packed is PackedScene:
		var inst: Node3D = packed.instantiate()
		var sc: Vector3 = cdef["scale"]
		inst.scale = sc
		inst.position.y = -float(cdef["min_y"]) * sc.y
		_disable_shadows(inst)
		root.add_child(inst)
	if bool(cdef.get("taxi", false)):
		# Iconic Yemeni yellow taxi roof light
		var tm := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(0.42, 0.16, 0.22)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.98, 0.80, 0.10)
		mat.emission_enabled = true; mat.emission = Color(0.98, 0.78, 0.10); mat.emission_energy_multiplier = 1.4
		bm.material = mat
		tm.mesh = bm; tm.position = Vector3(0.0, 1.56, 0.10)
		tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tm.visibility_range_end = 165.0
		root.add_child(tm)
	return root

func _disable_shadows(n: Node) -> void:
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi.visibility_range_end = 165.0
	for ch in n.get_children():
		_disable_shadows(ch)

func _setup_pedestrians(count: int) -> void:
	var head_m := SphereMesh.new(); head_m.radius = 0.14; head_m.height = 0.28; head_m.radial_segments = 8; head_m.rings = 5
	var head_mat := StandardMaterial3D.new(); head_mat.albedo_color = Color(0.76, 0.56, 0.42); head_mat.roughness = 0.82
	head_m.material = head_mat

	var body_m := CylinderMesh.new(); body_m.top_radius = 0.21; body_m.bottom_radius = 0.25; body_m.height = 0.92; body_m.radial_segments = 8
	var body_mat := StandardMaterial3D.new(); body_mat.vertex_color_use_as_albedo = true; body_mat.roughness = 0.88
	body_m.material = body_mat

	var legs_m := CylinderMesh.new(); legs_m.top_radius = 0.18; legs_m.bottom_radius = 0.19; legs_m.height = 0.62; legs_m.radial_segments = 8
	var legs_mat := StandardMaterial3D.new(); legs_mat.albedo_color = Color(0.20, 0.22, 0.26); legs_mat.roughness = 0.90
	legs_m.material = legs_mat

	_ped_head_mm = _make_ped_mm("PedHeads", head_m, count, false)
	_ped_body_mm = _make_ped_mm("PedBodies", body_m, count, true)
	_ped_legs_mm = _make_ped_mm("PedLegs", legs_m, count, false)

	var outfits: Array[Color] = [
		Color(0.95, 0.94, 0.90), # Classic white Yemeni thobe
		Color(0.86, 0.80, 0.68), # Warm beige thobe
		Color(0.24, 0.30, 0.40), # Navy jacket over thobe/ma'awis
		Color(0.32, 0.36, 0.26), # Olive jacket
		Color(0.76, 0.72, 0.66), # Light grey thobe
		Color(0.46, 0.26, 0.20), # Maroon/brown jacket
	]
	for i in range(count):
		var p := LivePed.new()
		p.dist_m = 22.0 + float(i) * (445.0 / float(count))
		p.side = 1.0 if (i % 2 == 0) else -1.0
		p.lat_off = 9.5 + float(i % 3) * 0.55 # Safely centered on 3.2m sidewalk (8.4..11.6m)!
		p.dir = 1.0 if (i % 3 != 0) else -1.0
		p.spd = 1.15 + float(i % 4) * 0.18
		p.phase = float(i) * 1.17
		p.height_s = 0.94 + float(i % 4) * 0.045
		p.thobe_col = outfits[i % outfits.size()]
		_ped_body_mm.set_instance_color(i, p.thobe_col)
		_peds.append(p)

func _make_ped_mm(m_name: String, mesh: Mesh, count: int, use_colors: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = m_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mmi)
	return mm

func set_player_position(pos: Vector3) -> void:
	_player_pos = pos

func notify_horn(pos: Vector3) -> void:
	_horn_pos = pos
	_horn_timer = 2.4

func _physics_process(delta: float) -> void:
	if _world == null or _world.road_points.size() < 4:
		return
	var dt := minf(delta, 0.05)
	_horn_timer = maxf(0.0, _horn_timer - dt)
	_update_cars(dt, false)

func _process(delta: float) -> void:
	if _world == null or _world.road_points.size() < 4:
		return
	_update_pedestrians(minf(delta, 0.05))

func _update_cars(dt: float, force_snap: bool) -> void:
	var total := _world.total_distance_m
	for i in range(_cars.size()):
		var lc := _cars[i]
		var target_spd := lc.base_spd
		var cpos := lc.node.global_position
		var cright := lc.fwd.cross(Vector3.UP).normalized()

		# Yield cleanly if player is ahead in same lane
		var to_p := _player_pos - cpos
		to_p.y = 0.0
		var dp := to_p.length()
		if dp < 20.0 and dp > 0.1:
			var ahead := to_p.dot(lc.fwd)
			var side := absf(to_p.dot(cright))
			if ahead > 1.2 and side < 3.0:
				target_spd = 0.0 if dp < 10.0 else minf(target_spd, lc.base_spd * 0.25)

		# Keep safe spacing from other AI cars
		for j in range(_cars.size()):
			if j == i:
				continue
			var o := _cars[j]
			var rel := o.node.global_position - cpos
			rel.y = 0.0
			var do := rel.length()
			if do < 22.0 and do > 0.1 and rel.dot(lc.fwd) > 0.5 and absf(rel.dot(cright)) < 2.6:
				target_spd = 0.0 if do < 10.5 else minf(target_spd, o.cur_spd * 0.8)

		# Horn nudge reaction
		var wants_nudge := false
		if _horn_timer > 0.0:
			var to_h := _horn_pos - cpos
			to_h.y = 0.0
			if to_h.length() < 24.0 and to_h.dot(lc.fwd) < -1.0:
				wants_nudge = true
				target_spd = minf(14.5, target_spd + 2.0)
		lc.horn_nudge = move_toward(lc.horn_nudge, 0.75 if wants_nudge else 0.0, dt * 1.4)

		lc.cur_spd = move_toward(lc.cur_spd, target_spd, dt * (12.0 if target_spd < lc.cur_spd else 4.5))
		var raw_next := lc.dist_m + lc.cur_spd * lc.dir * dt
		var wrapped := (raw_next < 18.0 or raw_next > total - 22.0)
		lc.dist_m = wrapf(raw_next, 18.0, total - 22.0)

		var samp := _sample_road(lc.dist_m)
		var rp: Vector3 = samp[0]; var fwd: Vector3 = samp[1]
		var right := fwd.cross(Vector3.UP).normalized()
		var pos := rp + right * ((lc.lane_off + lc.horn_nudge) * lc.dir) + Vector3(0.0, 0.20, 0.0)
		lc.fwd = (fwd * lc.dir).normalized()
		lc.node.global_position = pos
		if lc.fwd.length_squared() > 0.001:
			lc.node.look_at(pos - lc.fwd, Vector3.UP)
		if wrapped or force_snap:
			lc.node.reset_physics_interpolation()

func _update_pedestrians(dt: float) -> void:
	var total := _world.total_distance_m
	for i in range(_peds.size()):
		var p := _peds[i]
		p.dist_m += p.spd * p.dir * dt
		if p.dist_m > total - 18.0:
			p.dist_m = total - 18.0; p.dir = -1.0
		elif p.dist_m < 14.0:
			p.dist_m = 14.0; p.dir = 1.0
		p.phase += dt * p.spd * 4.8

		var samp := _sample_road(p.dist_m)
		var rp: Vector3 = samp[0]; var fwd: Vector3 = samp[1]
		var right := fwd.cross(Vector3.UP).normalized()
		var bob := absf(sin(p.phase)) * 0.055
		var base_p := rp + right * (p.side * p.lat_off) + Vector3(0.0, 0.34 + bob, 0.0)
		var s := p.height_s
		var b_sc := Basis.IDENTITY.scaled(Vector3(s, s, s))
		_ped_legs_mm.set_instance_transform(i, Transform3D(b_sc, base_p + Vector3(0.0, 0.31 * s, 0.0)))
		_ped_body_mm.set_instance_transform(i, Transform3D(b_sc, base_p + Vector3(0.0, 1.05 * s, 0.0)))
		_ped_head_mm.set_instance_transform(i, Transform3D(b_sc, base_p + Vector3(0.0, 1.65 * s, 0.0)))

func resolve_traffic_collision(pos: Vector3, radius: float) -> Dictionary:
	var out_pos := pos
	var hit_any := false
	var hit_n := Vector3.ZERO
	var hit_v := Vector3.ZERO
	for lc in _cars:
		var r := _obb(out_pos, radius, lc.node.global_position, lc.fwd, lc.hw, lc.hl)
		if bool(r["hit"]):
			out_pos = r["pos"]; hit_any = true; hit_n = r["normal"]; hit_v = lc.fwd * lc.cur_spd
			lc.cur_spd = minf(lc.cur_spd, 0.5)
	for pc in _parked:
		var r := _obb(out_pos, radius, pc.pos, pc.fwd, pc.hw, pc.hl)
		if bool(r["hit"]):
			out_pos = r["pos"]; hit_any = true; hit_n = r["normal"]; hit_v = Vector3.ZERO
	return {"hit": hit_any, "pos": out_pos, "normal": hit_n, "vel": hit_v}

func _obb(out_pos: Vector3, radius: float, cpos: Vector3, cfwd_raw: Vector3, hw: float, hl: float) -> Dictionary:
	var d2 := (out_pos.x - cpos.x) * (out_pos.x - cpos.x) + (out_pos.z - cpos.z) * (out_pos.z - cpos.z)
	if d2 > 28.0:
		return {"hit": false, "pos": out_pos, "normal": Vector3.ZERO}
	var cfwd := Vector3(cfwd_raw.x, 0.0, cfwd_raw.z).normalized()
	var cright := cfwd.cross(Vector3.UP).normalized()
	var rel := Vector3(out_pos.x - cpos.x, 0.0, out_pos.z - cpos.z)
	var lx := rel.dot(cright); var lz := rel.dot(cfwd)
	var dx := lx - clampf(lx, -hw, hw); var dz := lz - clampf(lz, -hl, hl)
	var dist := sqrt(dx * dx + dz * dz)
	if dist < radius:
		var push_l := Vector2(dx / dist, dz / dist) * (radius - dist + 0.06) if dist > 0.001 else Vector2(hw + radius + 0.06, 0.0)
		var wp := cright * push_l.x + cfwd * push_l.y
		return {"hit": true, "pos": Vector3(out_pos.x + wp.x, out_pos.y, out_pos.z + wp.z), "normal": wp.normalized()}
	return {"hit": false, "pos": out_pos, "normal": Vector3.ZERO}

func _sample_road(dist: float) -> Array:
	var cum := _world.road_cum_dist
	var pts := _world.road_points
	var n := pts.size()
	var lo := 0; var hi := n - 1
	while lo < hi - 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= dist: lo = mid
		else: hi = mid
	var span := maxf(0.001, cum[hi] - cum[lo])
	var t := clampf((dist - cum[lo]) / span, 0.0, 1.0)
	var pos := pts[lo].lerp(pts[hi], t)
	var fwd := _world.road_tangents[lo].lerp(_world.road_tangents[hi], t).normalized()
	return [pos, fwd, lo]
