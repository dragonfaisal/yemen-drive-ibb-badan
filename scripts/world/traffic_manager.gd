class_name TrafficManager
extends Node3D

## Lightweight AI mountain traffic (white Yemeni pickups & silver cruisers) gliding smoothly
## along the real Ibb -> Ba'dan GPS lanes with glowing headlights & taillights.

class TrafficCar:
	var node: Node3D
	var dist_m: float
	var speed_mps: float
	var direction: float # +1 ascending toward Ba'dan, -1 descending toward Ibb
	var lane_offset: float

var _world: YemenWorld
var _cars: Array[TrafficCar] = []

func setup(world: YemenWorld) -> void:
	_world = world
	if world.road_points.size() < 4:
		return

	var colors := [
		Color(0.92, 0.92, 0.90), # Classic white Shas / Hilux
		Color(0.76, 0.78, 0.80), # Silver Land Cruiser
		Color(0.84, 0.76, 0.62), # Desert sand Toyota
		Color(0.24, 0.34, 0.44), # Deep mountain blue SUV
	]

	for i in range(10):
		var tc := TrafficCar.new()
		tc.direction = -1.0 if i % 2 == 0 else 1.0
		# Right-hand traffic convention along mountain lanes
		tc.lane_offset = 2.65 * tc.direction
		tc.speed_mps = randf_range(8.5, 13.5)
		tc.dist_m = float(i + 1) * (world.total_distance_m / 11.5)
		tc.node = _build_traffic_mesh(colors[i % colors.size()], i % 3 == 0)
		add_child(tc.node)
		_cars.append(tc)

func _process(delta: float) -> void:
	if _world == null or _world.road_points.size() < 2:
		return
	var total := _world.total_distance_m
	for tc in _cars:
		tc.dist_m = wrapf(tc.dist_m + tc.speed_mps * tc.direction * delta, 30.0, total - 30.0)
		var sample := _sample_road_at_distance(tc.dist_m)
		var pos: Vector3 = sample[0]
		var fwd: Vector3 = sample[1]
		var right := fwd.cross(Vector3.UP).normalized()
		var lane_pos := pos + right * tc.lane_offset + Vector3(0, 0.22, 0)
		tc.node.global_position = lane_pos
		var look_dir := fwd * tc.direction
		if look_dir.length_squared() > 0.001:
			tc.node.look_at(lane_pos + look_dir, Vector3.UP)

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
	return [pos, fwd]

func _build_traffic_mesh(paint_col: Color, is_pickup: bool) -> Node3D:
	var root := Node3D.new()

	var paint := StandardMaterial3D.new()
	paint.albedo_color = paint_col
	paint.roughness = 0.32
	paint.metallic = 0.28

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.17, 0.19)
	dark.roughness = 0.85

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.12, 0.19, 0.24)
	glass.roughness = 0.12
	glass.metallic = 0.6

	var head_m := StandardMaterial3D.new()
	head_m.albedo_color = Color(1, 0.96, 0.85)
	head_m.emission_enabled = true
	head_m.emission = Color(1, 0.9, 0.68)
	head_m.emission_energy_multiplier = 2.0

	var tail_m := StandardMaterial3D.new()
	tail_m.albedo_color = Color(0.7, 0.1, 0.1)
	tail_m.emission_enabled = true
	tail_m.emission = Color(1, 0.18, 0.12)
	tail_m.emission_energy_multiplier = 1.6

	# Lower body
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(1.85, 0.72, 4.3); bm.material = paint
	body.mesh = bm; body.position = Vector3(0, 0.76, 0)
	root.add_child(body)

	# Cabin (shorter single-cab for pickup Shas, full wagon for SUV)
	var cab := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.72, 0.68, 1.45 if is_pickup else 2.4)
	cm.material = paint
	cab.mesh = cm
	cab.position = Vector3(0, 1.42, -0.35 if is_pickup else 0.35)
	root.add_child(cab)

	var win := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(1.75, 0.44, 1.25 if is_pickup else 2.2)
	wm.material = glass
	win.mesh = wm
	win.position = Vector3(0, 1.44, -0.35 if is_pickup else 0.35)
	root.add_child(win)

	# 4 Wheels
	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = 0.4; wheel_mesh.bottom_radius = 0.4; wheel_mesh.height = 0.28
	wheel_mesh.radial_segments = 12; wheel_mesh.material = dark
	for wp in [Vector3(-0.9, 0.4, -1.35), Vector3(0.9, 0.4, -1.35), Vector3(-0.9, 0.4, 1.4), Vector3(0.9, 0.4, 1.4)]:
		var w := MeshInstance3D.new()
		w.mesh = wheel_mesh
		w.position = wp
		w.rotation_degrees = Vector3(0, 0, 90)
		root.add_child(w)

	# Headlights (-Z forward in Godot look_at!) & Taillights (+Z rear)
	for sx in [-0.66, 0.66]:
		var hl := MeshInstance3D.new()
		var hm := BoxMesh.new(); hm.size = Vector3(0.28, 0.16, 0.08); hm.material = head_m
		hl.mesh = hm; hl.position = Vector3(sx, 0.88, -2.16)
		root.add_child(hl)

		var tl := MeshInstance3D.new()
		var tm := BoxMesh.new(); tm.size = Vector3(0.26, 0.2, 0.08); tm.material = tail_m
		tl.mesh = tm; tl.position = Vector3(sx, 0.9, 2.16)
		root.add_child(tl)

	return root
