class_name MinimapControl
extends Control

## Live GPS Mini-Map showing the real 34.11 km Ibb -> Naqeel -> Hisan -> Al-Dawj -> Shawt Al-Faras -> Dalal route
## with glowing landmark dots and live player heading arrow.

var _route_2d: PackedVector2Array = PackedVector2Array()
var _landmark_pts: PackedVector2Array = PackedVector2Array()
var _min_p: Vector2 = Vector2.ZERO
var _max_p: Vector2 = Vector2.ONE
var _player_pos: Vector2 = Vector2.ZERO
var _player_yaw: float = 0.0

func setup_route(road_points: Array[Vector3], landmarks: Array[Dictionary]) -> void:
	_route_2d.clear()
	_landmark_pts.clear()
	if road_points.is_empty():
		return

	var min_x := 1e12
	var max_x := -1e12
	var min_z := 1e12
	var max_z := -1e12

	for i in range(0, road_points.size(), 6):
		var p := road_points[i]
		min_x = minf(min_x, p.x); max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z); max_z = maxf(max_z, p.z)
		_route_2d.append(Vector2(p.x, p.z))

	var last_p := road_points[road_points.size() - 1]
	_route_2d.append(Vector2(last_p.x, last_p.z))

	for lm in landmarks:
		var idx: int = clampi(int(lm.get("index", 0)), 0, road_points.size() - 1)
		var lp := road_points[idx]
		_landmark_pts.append(Vector2(lp.x, lp.z))

	_min_p = Vector2(min_x, min_z)
	_max_p = Vector2(max_x, max_z)
	queue_redraw()

func update_player(world_pos: Vector3, fwd: Vector3) -> void:
	_player_pos = Vector2(world_pos.x, world_pos.z)
	_player_yaw = atan2(fwd.z, fwd.x)
	queue_redraw()

func _world_to_map(wp: Vector2) -> Vector2:
	var pad := 12.0
	var w := maxf(10.0, size.x - pad * 2.0)
	var h := maxf(10.0, size.y - pad * 2.0)
	var span_x := maxf(1.0, _max_p.x - _min_p.x)
	var span_z := maxf(1.0, _max_p.y - _min_p.y)
	var scale_f := minf(w / span_x, h / span_z)
	var off_x := pad + (w - span_x * scale_f) * 0.5
	var off_y := pad + (h - span_z * scale_f) * 0.5
	return Vector2(off_x + (wp.x - _min_p.x) * scale_f, off_y + (wp.y - _min_p.y) * scale_f)

func _draw() -> void:
	# Rounded translucent radar background
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.08, 0.11, 0.68), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 1.0, 1.0, 0.20), false, 1.5)

	if _route_2d.size() < 2:
		return

	var mapped := PackedVector2Array()
	mapped.resize(_route_2d.size())
	for i in range(_route_2d.size()):
		mapped[i] = _world_to_map(_route_2d[i])
	draw_polyline(mapped, Color(0.95, 0.80, 0.28, 0.88), 2.5, true)

	for lp in _landmark_pts:
		var mp := _world_to_map(lp)
		draw_circle(mp, 3.6, Color(0.28, 0.92, 0.62, 0.95))

	# Live player glowing directional arrow
	var pp := _world_to_map(_player_pos)
	var dir := Vector2(cos(_player_yaw), sin(_player_yaw))
	var perp := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([
		pp + dir * 7.5,
		pp - dir * 5.0 + perp * 4.5,
		pp - dir * 5.0 - perp * 4.5,
	])
	draw_colored_polygon(tri, Color(1.0, 0.30, 0.22, 1.0))
	draw_circle(pp, 2.2, Color(1.0, 1.0, 1.0, 1.0))
