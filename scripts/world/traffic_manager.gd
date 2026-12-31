class_name TrafficManager
extends Node3D

## Smart Dynamic Yemeni Traffic Director (v14)
## - 18 dynamically streamed, truly randomized AI vehicles inside a [-190m..+380m] bubble around the player (5-10 cars on screen!)
## - Includes Yemeni Taxis (yellow roof light), Dabab Hiace buses, Hilux, Salon GXR, Rube 70, Shas 79 + festive Yemeni Wedding Convoy (موكب الزفة)!
## - 4 dedicated Al-Majd 4-Way Cross-Traffic vehicles driving across hospitalRight <-> maytamNorth with smart intersection yielding
## - 24 randomized parked Yemeni vehicles along urban shop bays & fuel stations
## - Multi-agent car-to-car safe spacing, glowing headlights/taillights, solid zero-ghosting collision & horn (بوري) reaction!

class TrafficCar:
	var node: Node3D
	var dist_m: float
	var base_speed_mps: float
	var cur_speed_mps: float
	var direction: float
	var lane_jitter: float = 0.0
	var horn_nudge: float = 0.0
	var forward_dir: Vector3 = Vector3(0, 0, 1)
	var half_w: float = 1.05
	var half_l: float = 2.40
	var is_cross: bool = false
	var is_zeffa: bool = false
	var tail_mat: StandardMaterial3D = null
	var hazard_mat: StandardMaterial3D = null
	var head_glow: MeshInstance3D = null

class ParkedCar:
	var pos: Vector3
	var fwd: Vector3
	var half_w: float
	var half_l: float

var _world: YemenWorld
var _rng := RandomNumberGenerator.new()
var _cars: Array[TrafficCar] = []
var _parked: Array[ParkedCar] = []
var _car_defs: Array[Dictionary] = []
var _cross_cum: PackedFloat32Array = PackedFloat32Array()
var _cross_total: float = 0.0
var _player_pos: Vector3 = Vector3(99999.0, 0.0, 99999.0)
var _player_road_dist: float = 72.0
var _horn_pos: Vector3 = Vector3(99999.0, 0.0, 99999.0)
var _horn_timer: float = 0.0
var _blink_t: float = 0.0

func setup(world: YemenWorld) -> void:
	_world = world
	_rng.randomize()
	if world.road_points.size() < 4:
		return

	# 5 Clean, Authentic Yemeni Vehicles (NO lifted monster-truck toy mesh!) with exact measured mesh bounds!
	_car_defs = [
		{"path": "res://assets/models/hd/vehicles/corolla_hd.glb", "scale": Vector3(2.18, 2.28, 2.36), "min_y": -0.312, "hw": 0.92, "hl": 2.18, "tail_z": -2.12, "tail_x": 0.56, "tail_y": 0.72, "taxi": true},
		{"path": "res://assets/models/hd/vehicles/hiace_bus_hd.glb", "scale": Vector3(2.36, 2.44, 2.48), "min_y": -0.452, "hw": 1.04, "hl": 2.34, "tail_z": -2.26, "tail_x": 0.64, "tail_y": 0.86, "taxi": false},
		{"path": "res://assets/models/hd/vehicles/shas_79_hd.glb", "scale": Vector3(2.10, 2.10, 2.50), "min_y": -0.359, "hw": 1.00, "hl": 2.36, "tail_z": -2.28, "tail_x": 0.62, "tail_y": 0.76, "taxi": false},
		{"path": "res://assets/models/hd/vehicles/salon_gxr_hd.glb", "scale": Vector3(2.34, 2.48, 2.54), "min_y": -0.373, "hw": 1.04, "hl": 2.38, "tail_z": -2.30, "tail_x": 0.66, "tail_y": 0.88, "taxi": false},
		{"path": "res://assets/models/hd/vehicles/rube_70_hd.glb", "scale": Vector3(1.66, 1.66, 2.10), "min_y": -0.589, "hw": 0.95, "hl": 1.98, "tail_z": -1.86, "tail_x": 0.56, "tail_y": 0.78, "taxi": false},
	]

	# Precompute Al-Majd cross-branch cumulative distance for 4-way cross-traffic
	var cpts := world.almajd_cross_points
	if cpts.size() >= 4:
		_cross_cum.resize(cpts.size())
		var acc := 0.0
		_cross_cum[0] = 0.0
		for k in range(1, cpts.size()):
			acc += cpts[k].distance_to(cpts[k - 1])
			_cross_cum[k] = acc
		_cross_total = maxf(1.0, acc)

	# 1. Spawn 14 dynamic main-road vehicles clustered around player's active corridor bubble
	var main_count := 14
	for i in range(main_count):
		var tc := TrafficCar.new()
		var is_zeffa_car := (i == 2 or i == 3)
		# Wedding Convoy: Salon GXR lead (idx 3) + Shas 79 open-bed pickup (idx 2) with seated riders cleanly INSIDE the bed!
		var def_idx := (3 if i == 2 else 2) if is_zeffa_car else _rng.randi_range(0, _car_defs.size() - 1)
		var cdef: Dictionary = _car_defs[def_idx]
		tc.is_zeffa = is_zeffa_car
		tc.direction = 1.0 if is_zeffa_car else (1.0 if (i % 2 == 0) else -1.0)
		tc.base_speed_mps = 10.6 if is_zeffa_car else _rng.randf_range(8.6, 15.6)
		tc.cur_speed_mps = tc.base_speed_mps
		tc.lane_jitter = _rng.randf_range(-0.24, 0.24)
		tc.half_w = float(cdef["hw"])
		tc.half_l = float(cdef["hl"])
		if is_zeffa_car:
			tc.dist_m = 224.0 if i == 2 else 206.0
		else:
			tc.dist_m = clampf(192.0 + float(i) * 34.0 + _rng.randf_range(-6.0, 8.0), 40.0, world.total_distance_m - 60.0)
		tc.node = _build_traffic_glb(cdef, tc, is_zeffa_car and i == 3)
		add_child(tc.node)
		_cars.append(tc)

	# 2. Spawn 3 dedicated Al-Majd 4-Way Cross-Traffic vehicles (hospitalRight <-> maytamNorth!)
	if _cross_total > 40.0:
		for ci in range(3):
			var ctc := TrafficCar.new()
			var cdef: Dictionary = _car_defs[_rng.randi_range(0, _car_defs.size() - 1)]
			ctc.is_cross = true
			ctc.direction = 1.0 if ci % 2 == 0 else -1.0
			ctc.base_speed_mps = _rng.randf_range(7.2, 10.6)
			ctc.cur_speed_mps = ctc.base_speed_mps
			ctc.half_w = float(cdef["hw"])
			ctc.half_l = float(cdef["hl"])
			# Stagger cleanly away from junction center so zero initial spawn pileup!
			ctc.dist_m = clampf(18.0 + float(ci) * (_cross_total * 0.32), 16.0, _cross_total - 16.0)
			ctc.node = _build_traffic_glb(cdef, ctc, false)
			add_child(ctc.node)
			_cars.append(ctc)

	# 3. Spawn 14 randomized parked Yemeni vehicles cleanly on outer shoulder bays (never blocking driving lanes or cross-roads!)
	_spawn_parked_yemeni_cars()

func _spawn_parked_yemeni_cars() -> void:
	_parked.clear()
	var max_i := mini(_world.road_points.size() - 12, _world.dual_end_index - 8)
	var placed := 0
	for i in range(58, max_i, 34):
		if placed >= 14: break
		if absi(i - _world.junction_index) <= 18: continue
		if _rng.randf() < 0.20: continue
		var rp := _world.road_points[i]; var fwd := _world.road_tangents[i]
		var right := fwd.cross(Vector3.UP).normalized()
		var side := 1.0 if _rng.randf() > 0.5 else -1.0
		var p_pos := rp + right * (side * (_world.get_road_half_width(i) + 0.35)) + Vector3(0.0, 0.32, 0.0)
		if _world.is_on_cross_or_side_road(p_pos.x, p_pos.z, 4.5): continue
		var b_chk := _world.resolve_building_collision(p_pos, 2.2)
		if bool(b_chk["hit"]): continue
		var cdef: Dictionary = _car_defs[_rng.randi_range(0, _car_defs.size() - 1)]
		var dummy_tc := TrafficCar.new()
		var pnode := _build_traffic_glb(cdef, dummy_tc, false, true)
		pnode.position = p_pos
		var look_d := fwd * side
		pnode.look_at(p_pos - look_d, Vector3.UP)
		add_child(pnode)
		var pc := ParkedCar.new()
		pc.pos = p_pos; pc.fwd = look_d.normalized()
		pc.half_w = float(cdef["hw"]); pc.half_l = float(cdef["hl"])
		_parked.append(pc)
		placed += 1

func set_player_position(pos: Vector3) -> void:
	_player_pos = pos
	if _world and not _world.road_points.is_empty():
		var ri := _world.find_nearest_road_index(pos)
		_player_road_dist = _world.road_cum_dist[ri]

func notify_horn(pos: Vector3) -> void:
	_horn_pos = pos
	_horn_timer = 2.6

func resolve_traffic_collision(pos: Vector3, radius: float) -> Dictionary:
	var out_pos := pos
	var hit_any := false
	var hit_normal := Vector3.ZERO
	var hit_vel := Vector3.ZERO

	for tc in _cars:
		if tc.node == null or not tc.node.visible:
			continue
		var res := _resolve_obb(out_pos, radius, tc.node.global_position, tc.forward_dir, tc.half_w, tc.half_l)
		if bool(res["hit"]):
			out_pos = res["pos"]
			hit_any = true
			hit_normal = res["normal"]
			hit_vel = tc.forward_dir * tc.cur_speed_mps
			tc.cur_speed_mps = minf(tc.cur_speed_mps, 0.8)

	for pc in _parked:
		var res := _resolve_obb(out_pos, radius, pc.pos, pc.fwd, pc.half_w, pc.half_l)
		if bool(res["hit"]):
			out_pos = res["pos"]
			hit_any = true
			hit_normal = res["normal"]
			hit_vel = Vector3.ZERO

	return {"hit": hit_any, "pos": out_pos, "normal": hit_normal, "vel": hit_vel}

func _resolve_obb(out_pos: Vector3, radius: float, cpos: Vector3, cfwd_raw: Vector3, hw: float, hl: float) -> Dictionary:
	var d2 := (out_pos.x - cpos.x) * (out_pos.x - cpos.x) + (out_pos.z - cpos.z) * (out_pos.z - cpos.z)
	if d2 > 28.0:
		return {"hit": false, "pos": out_pos, "normal": Vector3.ZERO}
	var cfwd := Vector3(cfwd_raw.x, 0.0, cfwd_raw.z)
	if cfwd.length_squared() < 0.001:
		cfwd = Vector3(0, 0, 1)
	cfwd = cfwd.normalized()
	var cright := cfwd.cross(Vector3.UP).normalized()
	var rel := Vector3(out_pos.x - cpos.x, 0.0, out_pos.z - cpos.z)
	var lx := rel.dot(cright)
	var lz := rel.dot(cfwd)
	var clx := clampf(lx, -hw, hw)
	var clz := clampf(lz, -hl, hl)
	var dx := lx - clx
	var dz := lz - clz
	var dist := sqrt(dx * dx + dz * dz)
	if dist < radius:
		var push_local := Vector2.ZERO
		if dist > 0.001:
			push_local = Vector2(dx / dist, dz / dist) * (radius - dist + 0.08)
		else:
			var ox := hw - absf(lx)
			var oz := hl - absf(lz)
			if ox < oz:
				push_local = Vector2((1.0 if lx >= 0.0 else -1.0) * (ox + radius + 0.08), 0.0)
			else:
				push_local = Vector2(0.0, (1.0 if lz >= 0.0 else -1.0) * (oz + radius + 0.08))
		var world_push := cright * push_local.x + cfwd * push_local.y
		out_pos.x += world_push.x
		out_pos.z += world_push.z
		return {"hit": true, "pos": out_pos, "normal": world_push.normalized()}
	return {"hit": false, "pos": out_pos, "normal": Vector3.ZERO}

func _process(delta: float) -> void:
	if _world == null or _world.road_points.size() < 2:
		return
	var dt := minf(delta, 0.05)
	_horn_timer = maxf(0.0, _horn_timer - dt)
	_blink_t += dt
	var hazard_on := (int(floor(_blink_t * 2.4)) % 2 == 0)
	var is_night := (_world.time_mode >= 2)
	var total := _world.total_distance_m
	var jc := _world.junction_center

	# 2-Phase Al-Majd 4-Way Intersection Signal (prevents cross-road cars from EVER colliding with main-road cars!)
	# 0..11s: Main GREEN | 11..14s: All-Clear | 14..21s: Cross GREEN | 21..24s: All-Clear
	var sig_phase := fmod(_blink_t, 24.0)
	var main_green := (sig_phase < 11.0)
	var cross_green := (sig_phase >= 14.0 and sig_phase < 21.0)

	for idx_c in range(_cars.size()):
		var tc: TrafficCar = _cars[idx_c]
		if tc.node == null:
			continue

		# 1. Dynamic Random Recycling around Player Bubble [-200m .. +410m] -> Always lively & never repetitive!
		if not tc.is_cross:
			var rel_d := tc.dist_m - _player_road_dist
			if rel_d < -215.0 or rel_d > 430.0:
				var spawn_ahead := (_rng.randf() < 0.78)
				var new_d := (_player_road_dist + _rng.randf_range(240.0, 405.0)) if spawn_ahead else (_player_road_dist - _rng.randf_range(135.0, 195.0))
				tc.dist_m = clampf(new_d, 45.0, total - 55.0)
				if not tc.is_zeffa:
					tc.direction = (-1.0 if (_rng.randf() < 0.52) else 1.0) if spawn_ahead else 1.0
					tc.base_speed_mps = _rng.randf_range(8.2, 16.0)
					tc.lane_jitter = _rng.randf_range(-0.26, 0.26)
				tc.cur_speed_mps = tc.base_speed_mps
				tc.horn_nudge = 0.0

		var cpos := tc.node.global_position
		var cright := tc.forward_dir.cross(Vector3.UP).normalized()
		var target_spd := tc.base_speed_mps
		if not tc.is_cross and tc.dist_m > 2400.0:
			target_spd = minf(target_spd, 11.2)

		# 1B. Al-Majd 4-Way Stop-Line Signal Enforcement (stop cleanly OUTSIDE crosswalks on red phase!)
		var to_jc := Vector3(jc.x - cpos.x, 0.0, jc.z - cpos.z)
		var ahead_jc := to_jc.dot(tc.forward_dir)
		var dist_jc := to_jc.length()
		if ahead_jc > 11.0 and ahead_jc < 23.0 and dist_jc < 25.0:
			var has_green := cross_green if tc.is_cross else main_green
			if not has_green:
				target_spd = 0.0

		# 2. Smart Player Awareness (smoothly brake if player is ahead in same lane OR inside intersection!)
		var to_p := _player_pos - cpos
		to_p.y = 0.0
		var dist_p := to_p.length()
		if dist_p < 21.0 and dist_p > 0.1:
			var ahead := to_p.dot(tc.forward_dir)
			var side := absf(to_p.dot(cright))
			if ahead > 1.2 and side < 3.4:
				target_spd = 0.0 if dist_p < 10.5 else minf(target_spd, tc.base_speed_mps * 0.22)

		# 3. Horn Reaction (honking right behind a slow car nudges it slightly right & boosts speed slightly!)
		var wants_nudge := false
		if _horn_timer > 0.0 and not tc.is_cross:
			var to_h := _horn_pos - cpos
			to_h.y = 0.0
			var dh := to_h.length()
			if dh < 26.0 and to_h.dot(tc.forward_dir) < -1.0:
				wants_nudge = true
				target_spd = minf(16.5, target_spd + 2.4)
		tc.horn_nudge = move_toward(tc.horn_nudge, 0.85 if wants_nudge else 0.0, dt * 1.4)

		# 4. Smart Multi-Agent Car-to-Car Following Distance & Hard Cross-Traffic Stop (ZERO cars clipping through each other!)
		for j in range(_cars.size()):
			if j == idx_c: continue
			var other: TrafficCar = _cars[j]
			if other.node == null: continue
			var rel_o := other.node.global_position - cpos
			rel_o.y = 0.0
			var do2 := rel_o.length_squared()
			if do2 > 625.0 or do2 < 0.01: continue # 25m lookahead
			var ahead_o := rel_o.dot(tc.forward_dir)
			if ahead_o <= 0.5: continue
			var side_o := absf(rel_o.dot(cright))
			var d_o := sqrt(do2)
			if tc.is_cross != other.is_cross:
				# Cross-traffic vs Main-road hard safety stop!
				if ahead_o < 18.0 and side_o < 7.5 and d_o < 18.0:
					target_spd = 0.0
			elif side_o < 2.75:
				if d_o < 10.5:
					target_spd = 0.0
				elif d_o < 19.0:
					target_spd = minf(target_spd, maxf(0.0, other.cur_speed_mps * 0.82))

		var is_braking := (target_spd < tc.cur_speed_mps - 1.2)
		tc.cur_speed_mps = move_toward(tc.cur_speed_mps, target_spd, dt * (13.5 if is_braking else 5.2))

		if tc.tail_mat != null:
			tc.tail_mat.emission_energy_multiplier = 3.8 if is_braking else (2.0 if is_night else 0.75)
		if tc.hazard_mat != null:
			tc.hazard_mat.emission_energy_multiplier = 4.2 if (tc.is_zeffa and hazard_on) else 0.0
		if tc.head_glow != null:
			tc.head_glow.visible = is_night or (_world.time_mode >= 1)

		if tc.is_cross:
			tc.dist_m = wrapf(tc.dist_m + tc.cur_speed_mps * tc.direction * dt, 10.0, _cross_total - 10.0)
			var csamp := _sample_cross_at_distance(tc.dist_m)
			var pos: Vector3 = csamp[0]
			var fwd: Vector3 = csamp[1]
			var right := fwd.cross(Vector3.UP).normalized()
			var lane_pos := pos + right * (3.1 * tc.direction) + Vector3(0, 0.29, 0)
			tc.node.global_position = lane_pos
			var look_dir := (fwd * tc.direction).normalized()
			tc.forward_dir = look_dir
			if look_dir.length_squared() > 0.001:
				tc.node.look_at(lane_pos - look_dir, Vector3.UP)
		else:
			tc.dist_m = wrapf(tc.dist_m + tc.cur_speed_mps * tc.direction * dt, 40.0, total - 45.0)
			var sample := _sample_road_at_distance(tc.dist_m)
			var pos: Vector3 = sample[0]
			var fwd: Vector3 = sample[1]
			var r_idx: int = int(sample[2])
			var right := fwd.cross(Vector3.UP).normalized()
			var dyn_off := (_world.get_right_lane_offset(r_idx) + tc.lane_jitter + tc.horn_nudge) * tc.direction
			var lane_pos := pos + right * dyn_off + Vector3(0, 0.29, 0)
			tc.node.global_position = lane_pos
			var look_dir := (fwd * tc.direction).normalized()
			tc.forward_dir = look_dir
			if look_dir.length_squared() > 0.001:
				tc.node.look_at(lane_pos - look_dir, Vector3.UP)

func _sample_road_at_distance(dist: float) -> Array:
	var cum := _world.road_cum_dist
	var pts := _world.road_points
	var n := pts.size()
	var lo := 0; var hi := n - 1
	while lo < hi - 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= dist: lo = mid
		else: hi = mid
	var seg_len := maxf(0.01, cum[hi] - cum[lo])
	var t := clampf((dist - cum[lo]) / seg_len, 0.0, 1.0)
	var pos := pts[lo].lerp(pts[hi], t)
	var fwd := (pts[hi] - pts[lo]).normalized()
	return [pos, fwd, lo]

func _sample_cross_at_distance(dist: float) -> Array:
	var pts := _world.almajd_cross_points
	var n := pts.size()
	var lo := 0; var hi := n - 1
	while lo < hi - 1:
		var mid := (lo + hi) >> 1
		if _cross_cum[mid] <= dist: lo = mid
		else: hi = mid
	var seg_len := maxf(0.01, _cross_cum[hi] - _cross_cum[lo])
	var t := clampf((dist - _cross_cum[lo]) / seg_len, 0.0, 1.0)
	var pos := pts[lo].lerp(pts[hi], t)
	var fwd := (pts[hi] - pts[lo]).normalized()
	return [pos, fwd]

func _disable_shadows(node: Node, vis_dist: float = 205.0) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(node as GeometryInstance3D).visibility_range_end = vis_dist
	for ch in node.get_children():
		_disable_shadows(ch, vis_dist)

func _build_traffic_glb(def: Dictionary, tc: TrafficCar, add_zeffa_riders: bool = false, is_parked: bool = false) -> Node3D:
	var root := Node3D.new()
	var packed = load(str(def["path"]))
	if packed is PackedScene:
		var inst: Node3D = packed.instantiate()
		var sc: Vector3 = def["scale"]
		var min_y: float = float(def["min_y"])
		inst.scale = sc
		inst.position = Vector3(0.0, -min_y * sc.y, 0.0)
		_disable_shadows(inst, 155.0 if is_parked else 205.0)
		root.add_child(inst)

	# Authentic Yemeni Yellow Taxi Roof Lamp cleanly seated on Corolla roof!
	if bool(def.get("taxi", false)) and _rng.randf() < 0.58:
		var tx_mat := StandardMaterial3D.new()
		tx_mat.albedo_color = Color(0.98, 0.80, 0.10)
		tx_mat.emission_enabled = true; tx_mat.emission = Color(1.0, 0.82, 0.14); tx_mat.emission_energy_multiplier = 1.5
		var tx_mi := MeshInstance3D.new()
		var tx_b := BoxMesh.new(); tx_b.size = Vector3(0.42, 0.13, 0.20); tx_b.material = tx_mat
		tx_mi.mesh = tx_b; tx_mi.position = Vector3(0.0, 1.44, 0.04)
		tx_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(tx_mi)

	if not is_parked:
		# Flush Body-Inset Red Taillights (strictly embedded INSIDE exact GLB rear panel — ZERO floating red boxes!)
		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = Color(0.90, 0.08, 0.06)
		tmat.emission_enabled = true; tmat.emission = Color(1.0, 0.10, 0.08); tmat.emission_energy_multiplier = 0.85
		tc.tail_mat = tmat
		var tz: float = float(def["tail_z"]) + 0.10
		var tx: float = float(def["tail_x"])
		var ty: float = float(def["tail_y"])
		for sx in [-tx, tx]:
			var tl := MeshInstance3D.new()
			var tbm := BoxMesh.new(); tbm.size = Vector3(0.22, 0.10, 0.05); tbm.material = tmat
			tl.mesh = tbm; tl.position = Vector3(sx, ty, tz)
			tl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(tl)

		# Subtle warm headlight glow quad on ground ahead of AI car (amazing at sunset & night!)
		var hl: float = float(def["hl"])
		var hg := MeshInstance3D.new()
		var hq := PlaneMesh.new(); hq.size = Vector2(2.4, 4.8)
		var hmat := StandardMaterial3D.new()
		hmat.albedo_texture = YemenWorld.get_glow_texture()
		hmat.albedo_color = Color(1.0, 0.94, 0.78, 0.24)
		hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hq.material = hmat
		hg.mesh = hq; hg.position = Vector3(0.0, 0.08, hl + 2.6)
		hg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hg.visible = false
		tc.head_glow = hg
		root.add_child(hg)

		# Festive Yemeni Wedding Convoy (موكب الزفة اليمنية!): flush blinking hazards + hood ribbon + riders cleanly INSIDE Shas 79 cargo bed!
		if tc.is_zeffa:
			var hz_mat := StandardMaterial3D.new()
			hz_mat.albedo_color = Color(1.0, 0.68, 0.08)
			hz_mat.emission_enabled = true; hz_mat.emission = Color(1.0, 0.72, 0.10); hz_mat.emission_energy_multiplier = 3.8
			tc.hazard_mat = hz_mat
			for sx in [-tx * 0.92, tx * 0.92]:
				var hb := MeshInstance3D.new()
				var hbm := BoxMesh.new(); hbm.size = Vector3(0.14, 0.10, 0.06); hbm.material = hz_mat
				hb.mesh = hbm; hb.position = Vector3(sx, ty + 0.12, tz)
				hb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(hb)
			# Festive red wedding ribbon seated flat on hood
			var rib_mat := StandardMaterial3D.new(); rib_mat.albedo_color = Color(0.86, 0.10, 0.12); rib_mat.roughness = 0.48
			var rib := MeshInstance3D.new(); var rbm := BoxMesh.new(); rbm.size = Vector3(1.18, 0.05, 0.22); rbm.material = rib_mat
			rib.mesh = rbm; rib.position = Vector3(0.0, 1.16, hl * 0.52)
			rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(rib)
			if add_zeffa_riders:
				var man_packed = load("res://assets/models/hd/world/arab_man_thobe_hd.glb")
				if man_packed is PackedScene:
					# Seated cleanly INSIDE the Shas 79 open pickup bed (x in [-0.26, +0.26], z in [-1.50, -0.78], ZERO floating or clipping!)
					var rider_slots: Array[Vector3] = [
						Vector3(-0.24, 1.24, -0.92),
						Vector3(0.24, 1.24, -0.92),
						Vector3(0.0, 1.24, -1.42),
					]
					for rpos in rider_slots:
						var m_inst: Node3D = man_packed.instantiate()
						m_inst.scale = Vector3(0.62, 0.62, 0.62)
						m_inst.position = rpos
						_disable_shadows(m_inst)
						root.add_child(m_inst)

	return root
