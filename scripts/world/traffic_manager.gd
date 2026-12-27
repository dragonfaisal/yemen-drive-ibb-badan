class_name TrafficManager
extends Node3D

## Authentic Yemeni mountain highway AI traffic using real sculpted CC0 .glb models
## (Shas 79, Hilux 4x4, HiAce Van, Corolla) gliding smoothly along the 34.11 km highway.

class TrafficCar:
	var node: Node3D
	var dist_m: float
	var speed_mps: float
	var direction: float
	var lane_offset: float

var _world: YemenWorld
var _cars: Array[TrafficCar] = []

func setup(world: YemenWorld) -> void:
	_world = world
	if world.road_points.size() < 4:
		return

	var glb_paths: Array[String] = [
		"res://assets/models/cars/shas_79.glb",
		"res://assets/models/cars/hilux_4x4.glb",
		"res://assets/models/cars/hiace_van.glb",
		"res://assets/models/cars/corolla_sedan.glb",
	]

	var car_count := clampi(int(world.total_distance_m / 260.0), 4, 12)
	for i in range(car_count):
		var tc := TrafficCar.new()
		tc.direction = -1.0 if i % 2 == 0 else 1.0
		tc.lane_offset = 2.65 * tc.direction
		tc.speed_mps = randf_range(8.5, 13.0)
		tc.dist_m = float(i + 1) * (world.total_distance_m / float(car_count + 1))
		tc.node = _build_traffic_glb(glb_paths[i % glb_paths.size()])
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
		var lane_pos := pos + right * dyn_off + Vector3(0, 0.34, 0)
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

func _build_traffic_glb(glb_path: String) -> Node3D:
	var root := Node3D.new()
	var packed = load(glb_path)
	if packed is PackedScene:
		var inst: Node3D = packed.instantiate()
		inst.scale = Vector3(1.42, 1.42, 1.42)
		root.add_child(inst)
	return root
