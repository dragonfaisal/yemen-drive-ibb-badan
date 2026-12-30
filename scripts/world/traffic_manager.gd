class_name TrafficManager
extends Node3D

## Solid Zero-Ghosting Yemeni Highway AI Traffic (v12.0 — 6 HD GLB vehicles, shadow-off, solid collision & polite braking!)

class TrafficCar:
	var node: Node3D
	var dist_m: float
	var base_speed_mps: float
	var cur_speed_mps: float
	var direction: float
	var forward_dir: Vector3 = Vector3(0, 0, 1)
	var half_w: float = 1.05
	var half_l: float = 2.40

var _world: YemenWorld
var _cars: Array[TrafficCar] = []
var _player_pos: Vector3 = Vector3(99999.0, 0.0, 99999.0)

func setup(world: YemenWorld) -> void:
	_world = world
	if world.road_points.size() < 4:
		return

	var car_defs: Array[Dictionary] = [
		{"path": "res://assets/models/hd/vehicles/hilux_4x4_hd.glb", "scale": Vector3(2.08, 2.08, 2.52), "min_y": -0.469, "hw": 1.02, "hl": 2.45},
		{"path": "res://assets/models/hd/vehicles/hiace_bus_hd.glb", "scale": Vector3(2.36, 2.44, 2.48), "min_y": -0.453, "hw": 1.08, "hl": 2.42},
		{"path": "res://assets/models/hd/vehicles/corolla_hd.glb", "scale": Vector3(2.18, 2.28, 2.36), "min_y": -0.313, "hw": 0.96, "hl": 2.26},
		{"path": "res://assets/models/hd/vehicles/salon_gxr_hd.glb", "scale": Vector3(2.34, 2.48, 2.54), "min_y": -0.375, "hw": 1.08, "hl": 2.48},
		{"path": "res://assets/models/hd/vehicles/rube_70_hd.glb", "scale": Vector3(1.70, 1.70, 2.14), "min_y": -0.590, "hw": 0.98, "hl": 2.12},
	]

	var car_count := 6
	for i in range(car_count):
		var tc := TrafficCar.new()
		var cdef: Dictionary = car_defs[i % car_defs.size()]
		tc.direction = -1.0 if i % 2 == 0 else 1.0
		tc.base_speed_mps = randf_range(8.0, 12.2)
		tc.cur_speed_mps = tc.base_speed_mps
		tc.half_w = float(cdef["hw"])
		tc.half_l = float(cdef["hl"])
		tc.dist_m = float(i + 1) * (world.total_distance_m / float(car_count + 1))
		tc.node = _build_traffic_glb(cdef)
		add_child(tc.node)
		_cars.append(tc)

func set_player_position(pos: Vector3) -> void:
	_player_pos = pos

func resolve_traffic_collision(pos: Vector3, radius: float) -> Dictionary:
	var out_pos := pos
	var hit_any := false
	var hit_normal := Vector3.ZERO
	var hit_vel := Vector3.ZERO
	for tc in _cars:
		if tc.node == null:
			continue
		var cpos := tc.node.global_position
		var d2 := (out_pos.x - cpos.x) * (out_pos.x - cpos.x) + (out_pos.z - cpos.z) * (out_pos.z - cpos.z)
		if d2 > 28.0:
			continue
		# Project into traffic car's local XZ frame for accurate rectangular bumper/door collision (zero ghosting!)
		var cfwd := Vector3(tc.forward_dir.x, 0.0, tc.forward_dir.z)
		if cfwd.length_squared() < 0.001:
			cfwd = Vector3(0, 0, 1)
		cfwd = cfwd.normalized()
		var cright := cfwd.cross(Vector3.UP).normalized()
		var rel := Vector3(out_pos.x - cpos.x, 0.0, out_pos.z - cpos.z)
		var lx := rel.dot(cright)
		var lz := rel.dot(cfwd)
		var clx := clampf(lx, -tc.half_w, tc.half_w)
		var clz := clampf(lz, -tc.half_l, tc.half_l)
		var dx := lx - clx
		var dz := lz - clz
		var dist := sqrt(dx * dx + dz * dz)
		if dist < radius:
			var push_local := Vector2.ZERO
			if dist > 0.001:
				push_local = Vector2(dx / dist, dz / dist) * (radius - dist + 0.08)
			else:
				# Deep overlap fallback: push out along nearest face
				var ox := tc.half_w - absf(lx)
				var oz := tc.half_l - absf(lz)
				if ox < oz:
					push_local = Vector2((1.0 if lx >= 0.0 else -1.0) * (ox + radius + 0.08), 0.0)
				else:
					push_local = Vector2(0.0, (1.0 if lz >= 0.0 else -1.0) * (oz + radius + 0.08))
			var world_push := cright * push_local.x + cfwd * push_local.y
			out_pos.x += world_push.x
			out_pos.z += world_push.z
			hit_any = true
			hit_normal = world_push.normalized()
			hit_vel = cfwd * tc.cur_speed_mps
			tc.cur_speed_mps = minf(tc.cur_speed_mps, 1.5)
	return {"hit": hit_any, "pos": out_pos, "normal": hit_normal, "vel": hit_vel}

func _process(delta: float) -> void:
	if _world == null or _world.road_points.size() < 2:
		return
	var total := _world.total_distance_m
	for tc in _cars:
		# Politely brake if player vehicle is directly ahead in the same lane!
		var target_spd := tc.base_speed_mps
		if tc.node != null:
			var to_p := _player_pos - tc.node.global_position
			to_p.y = 0.0
			var dist_p := to_p.length()
			if dist_p < 14.0 and dist_p > 0.1:
				var ahead := to_p.dot(tc.forward_dir)
				var side := absf(to_p.dot(tc.forward_dir.cross(Vector3.UP).normalized()))
				if ahead > 1.5 and side < 2.6:
					target_spd = 0.0 if dist_p < 7.5 else tc.base_speed_mps * 0.25
		tc.cur_speed_mps = move_toward(tc.cur_speed_mps, target_spd, delta * 12.0)

		tc.dist_m = wrapf(tc.dist_m + tc.cur_speed_mps * tc.direction * delta, 60.0, total - 60.0)
		var sample := _sample_road_at_distance(tc.dist_m)
		var pos: Vector3 = sample[0]
		var fwd: Vector3 = sample[1]
		var idx: int = int(sample[2])
		var right := fwd.cross(Vector3.UP).normalized()
		var dyn_off := _world.get_right_lane_offset(idx) * tc.direction
		var lane_pos := pos + right * dyn_off + Vector3(0, 0.28, 0)
		tc.node.global_position = lane_pos
		var look_dir := (fwd * tc.direction).normalized()
		tc.forward_dir = look_dir
		if look_dir.length_squared() > 0.001:
			tc.node.look_at(lane_pos - look_dir, Vector3.UP)

func _sample_road_at_distance(dist: float) -> Array:
	var cum := _world.road_cum_dist
	var pts := _world.road_points
	var n := pts.size()
	var lo := 0
	var hi := n - 1
	while lo < hi - 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= dist:
			lo = mid
		else:
			hi = mid
	var seg_len := maxf(0.01, cum[hi] - cum[lo])
	var t := clampf((dist - cum[lo]) / seg_len, 0.0, 1.0)
	var pos := pts[lo].lerp(pts[hi], t)
	var fwd := (pts[hi] - pts[lo]).normalized()
	return [pos, fwd, lo]

func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(node as GeometryInstance3D).visibility_range_end = 360.0
	for ch in node.get_children():
		_disable_shadows(ch)

func _build_traffic_glb(def: Dictionary) -> Node3D:
	var root := Node3D.new()
	var packed = load(str(def["path"]))
	if packed is PackedScene:
		var inst: Node3D = packed.instantiate()
		var sc: Vector3 = def["scale"]
		var min_y: float = float(def["min_y"])
		inst.scale = sc
		inst.position = Vector3(0.0, -min_y * sc.y, 0.0)
		_disable_shadows(inst)
		root.add_child(inst)
	return root
