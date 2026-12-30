class_name TrafficManager
extends Node3D

## Lightweight Yemeni Highway AI Traffic (v11.0 Final Silk — 6 HD GLB vehicles, shadow-off for mobile 60 FPS!)

class TrafficCar:
	var node: Node3D
	var dist_m: float
	var speed_mps: float
	var direction: float

var _world: YemenWorld
var _cars: Array[TrafficCar] = []

func setup(world: YemenWorld) -> void:
	_world = world
	if world.road_points.size() < 4:
		return

	var car_defs: Array[Dictionary] = [
		{"path": "res://assets/models/hd/vehicles/hilux_4x4_hd.glb", "scale": Vector3(2.08, 2.08, 2.52), "min_y": -0.469},
		{"path": "res://assets/models/hd/vehicles/hiace_bus_hd.glb", "scale": Vector3(2.36, 2.44, 2.48), "min_y": -0.453},
		{"path": "res://assets/models/hd/vehicles/corolla_hd.glb", "scale": Vector3(2.18, 2.28, 2.36), "min_y": -0.313},
		{"path": "res://assets/models/hd/vehicles/salon_gxr_hd.glb", "scale": Vector3(2.34, 2.48, 2.54), "min_y": -0.375},
		{"path": "res://assets/models/hd/vehicles/rube_70_hd.glb", "scale": Vector3(1.70, 1.70, 2.14), "min_y": -0.590},
	]

	var car_count := 6
	for i in range(car_count):
		var tc := TrafficCar.new()
		tc.direction = -1.0 if i % 2 == 0 else 1.0
		tc.speed_mps = randf_range(8.5, 13.0)
		tc.dist_m = float(i + 1) * (world.total_distance_m / float(car_count + 1))
		tc.node = _build_traffic_glb(car_defs[i % car_defs.size()])
		add_child(tc.node)
		_cars.append(tc)

func _process(delta: float) -> void:
	if _world == null or _world.road_points.size() < 2:
		return
	var total := _world.total_distance_m
	for tc in _cars:
		tc.dist_m = wrapf(tc.dist_m + tc.speed_mps * tc.direction * delta, 60.0, total - 60.0)
		var sample := _sample_road_at_distance(tc.dist_m)
		var pos: Vector3 = sample[0]
		var fwd: Vector3 = sample[1]
		var idx: int = int(sample[2])
		var right := fwd.cross(Vector3.UP).normalized()
		var dyn_off := _world.get_right_lane_offset(idx) * tc.direction
		var lane_pos := pos + right * dyn_off + Vector3(0, 0.28, 0)
		tc.node.global_position = lane_pos
		var look_dir := fwd * tc.direction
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
