class_name SteeringWheelControl
extends Control

## Madyan-Style Draggable 2D Automotive Steering Wheel ("اسحب المقود للّف واتركه ليرجع للوسط")
## Pure crisp 2D vector drawing (0 textures, 0 extra memory, buttery 60 FPS visual rotation!)

var wheel_angle_norm: float = 0.0 # -1.0 (full left) to +1.0 (full right)
var is_active: bool = false

func set_wheel_norm(v: float, active_drag: bool) -> void:
	var clamped := clampf(v, -1.0, 1.0)
	if absf(clamped - wheel_angle_norm) > 0.004 or active_drag != is_active:
		wheel_angle_norm = clamped
		is_active = active_drag
		queue_redraw()

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.45
	var rot := wheel_angle_norm * deg_to_rad(145.0)

	# Soft translucent dark glass disc backing
	var bg_col := Color(0.05, 0.09, 0.14, 0.62 if is_active else 0.46)
	draw_circle(c, r + 6.0, bg_col)
	draw_arc(c, r + 6.0, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.28 if is_active else 0.18), 2.0, true)

	# Subtle fixed top-center reference tick (12 o'clock)
	var top_ref_a := c + Vector2(0.0, -(r + 10.0))
	var top_ref_b := c + Vector2(0.0, -(r + 3.0))
	draw_line(top_ref_a, top_ref_b, Color(0.32, 0.94, 0.62, 0.85), 3.0, true)

	# Rotating 3-spoke leather & brushed-silver steering wheel
	var rim_col := Color(0.16, 0.18, 0.21, 0.94)
	var rim_hi := Color(0.86, 0.92, 0.96, 0.34 if is_active else 0.22)
	var spoke_col := Color(0.68, 0.72, 0.76, 0.88)

	# 3 Spokes (left, right, bottom) rotated by current steering angle
	var spoke_angles: Array[float] = [PI, 0.0, PI * 0.5]
	for sa in spoke_angles:
		var ang := sa + rot
		var dir := Vector2(cos(ang), sin(ang))
		var p_in := c + dir * (r * 0.26)
		var p_out := c + dir * (r * 0.92)
		draw_line(p_in, p_out, spoke_col, 9.5, true)
		draw_line(p_in, p_out, Color(0.14, 0.16, 0.19, 0.85), 4.5, true)

	# Outer leather wheel rim
	draw_arc(c, r * 0.92, 0.0, TAU, 48, rim_col, 13.0, true)
	draw_arc(c, r * 0.92, 0.0, TAU, 48, rim_hi, 2.2, true)

	# Rotating emerald/gold 12-o'clock center alignment band on top of the wheel rim!
	var top_ang := -PI * 0.5 + rot
	var marker_col := Color(0.24, 0.96, 0.60, 0.96) if is_active else Color(0.98, 0.82, 0.28, 0.92)
	draw_arc(c, r * 0.92, top_ang - 0.13, top_ang + 0.13, 12, marker_col, 13.5, true)

	# Central Toyota-inspired horn hub cap
	draw_circle(c, r * 0.29, Color(0.11, 0.13, 0.16, 0.96))
	draw_arc(c, r * 0.29, 0.0, TAU, 28, Color(0.76, 0.80, 0.84, 0.72), 2.2, true)
	draw_circle(c, r * 0.11, marker_col * Color(1, 1, 1, 0.55))
