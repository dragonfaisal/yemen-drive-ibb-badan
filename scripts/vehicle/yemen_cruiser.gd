class_name YemenCruiser
extends Node3D

## 100% Rock-Solid, Un-Flippable Custom 4-Wheel Raycast Arcade-Sim Vehicle Engine:
## - Replaces Godot's wobbly/tippy VehicleBody3D with deterministic 4-corner raycast ground conforming
## - Wide-stance 4 live rotating & steering 3D wheels + smooth suspension squat/dive/roll
## - 6-Speed Automatic Transmission + Real 4L Low-Range Mountain Gear + Hill-Hold + Handbrake Drift
## - Horizontal obstacle raycast collision deflection (buildings & stone walls) + 4 Pro Camera modes

enum CameraMode { CHASE, COCKPIT, HOOD, SCENIC }

const GEAR_MAX_KMH := [28.0, 52.0, 78.0, 106.0, 134.0, 165.0]

var camera: Camera3D
var camera_mode: int = CameraMode.CHASE
var current_vehicle_idx: int = 0
var current_spec: Dictionary = {}

var _chassis_pivot: Node3D
var _exterior_root: Node3D
var _interior_root: Node3D
var _steering_wheel_pivot: Node3D
var _wheel_pivots: Array[Node3D] = [] # Steering pivots (FL, FR, RL, RR)
var _wheel_spins: Array[Node3D] = []  # Spin meshes inside pivots
var _brake_light_mat: StandardMaterial3D
var _headlight_mesh_mat: StandardMaterial3D
var _headlights: Array[SpotLight3D] = []

var headlights_on: bool = false
var low_range_4l: bool = false
var cruise_active: bool = false
var cruise_target_kmh: float = 55.0

# Inputs
var _throttle_in: float = 0.0
var _brake_in: float = 0.0
var _steer_in: float = 0.0
var _handbrake_in: bool = false
var _smooth_steer: float = 0.0
var _wetness: float = 0.0

# Physics state (100% stable, zero flipping!)
var _yaw: float = 0.0
var _forward_speed: float = 0.0 # m/s (+ forward, - reverse)
var _lateral_speed: float = 0.0 # m/s (controlled drift/grip)
var _vy: float = 0.0            # m/s vertical velocity for jumps/drops
var _ground_normal: Vector3 = Vector3.UP
var _chassis_pitch: float = 0.0
var _chassis_roll: float = 0.0
var _wheel_spin_angle: float = 0.0
var _grounded: bool = true

# Telemetry
var speed_kmh: float = 0.0
var current_gear: int = 1
var current_gear_label: String = "D1"
var engine_rpm: float = 850.0
var engine_rpm_norm: float = 0.14
var _shift_cooldown: float = 0.0

# Camera state
var _cam_pos: Vector3 = Vector3.ZERO
var _cam_look: Vector3 = Vector3.ZERO
var _cam_initialized: bool = false
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = 0.16
var _orbit_idle_time: float = 10.0
var _look_into_turn: float = 0.0

func _ready() -> void:
	_chassis_pivot = Node3D.new()
	_chassis_pivot.name = "ChassisPivot"
	add_child(_chassis_pivot)

	_exterior_root = Node3D.new()
	_exterior_root.name = "ExteriorBody"
	_chassis_pivot.add_child(_exterior_root)

	_interior_root = Node3D.new()
	_interior_root.name = "CockpitInterior"
	_chassis_pivot.add_child(_interior_root)

	_build_wheels()
	_build_headlights()
	_build_camera()
	select_vehicle(0)

func _build_wheels() -> void:
	var names: Array[String] = ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
	for i in range(4):
		var piv := Node3D.new()
		piv.name = names[i]
		add_child(piv)
		_wheel_pivots.append(piv)

		var spin := Node3D.new()
		spin.name = "Spin"
		piv.add_child(spin)
		_wheel_spins.append(spin)

func _build_headlights() -> void:
	var h_xs: Array[float] = [-0.72, 0.72]
	for sx in h_xs:
		var spot := SpotLight3D.new()
		spot.position = Vector3(sx, 0.96, 2.52)
		spot.rotation_degrees = Vector3(-7.0, 180.0, 0.0)
		spot.light_color = Color(1.0, 0.96, 0.86)
		spot.light_energy = 6.5
		spot.spot_range = 90.0
		spot.spot_angle = 42.0
		spot.visible = false
		_chassis_pivot.add_child(spot)
		_headlights.append(spot)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "VehicleCamera"
	camera.top_level = true
	camera.fov = 64.0
	camera.near = 0.12
	camera.far = 3800.0
	camera.current = true
	add_child(camera)

func select_vehicle(idx: int) -> Dictionary:
	var specs := YemenGarage.get_specs()
	current_vehicle_idx = posmod(idx, specs.size())
	current_spec = specs[current_vehicle_idx]

	var wf: float = float(current_spec["wheelbase_f"])
	var wr: float = float(current_spec["wheelbase_r"])
	var tx: float = float(current_spec["track_x"])
	var rad: float = float(current_spec["wheel_radius"])
	var w_glb: String = str(current_spec["wheel_glb"])

	var positions: Array[Vector3] = [
		Vector3(tx, rad, wf),
		Vector3(-tx, rad, wf),
		Vector3(tx, rad, wr),
		Vector3(-tx, rad, wr),
	]
	for i in range(4):
		_wheel_pivots[i].position = positions[i]
		YemenGarage.build_wheel_visual(_wheel_spins[i], w_glb, rad)

	var built := YemenGarage.build_exterior(_exterior_root, current_spec)
	_headlight_mesh_mat = built["head_mat"]
	_brake_light_mat = built["brake_mat"]
	var fz: float = float(built["front_z"])
	for i in range(_headlights.size()):
		_headlights[i].position.z = fz + 0.08
		_headlights[i].visible = headlights_on
	if _headlight_mesh_mat:
		_headlight_mesh_mat.emission_energy_multiplier = 4.6 if headlights_on else 1.6

	_steering_wheel_pivot = YemenGarage.build_interior(_interior_root, current_spec)
	_apply_camera_visibility()
	return current_spec

func set_controls(throttle: float, brake_val: float, steer: float, handbrake: bool = false) -> void:
	_throttle_in = clampf(throttle, 0.0, 1.0)
	_brake_in = clampf(brake_val, 0.0, 1.0)
	_steer_in = clampf(steer, -1.0, 1.0)
	_handbrake_in = handbrake
	if (_brake_in > 0.12 or _handbrake_in) and cruise_active:
		cruise_active = false

func set_road_wetness(wet: float) -> void:
	_wetness = clampf(wet, 0.0, 1.0)

func toggle_cruise() -> bool:
	if cruise_active:
		cruise_active = false
	else:
		cruise_target_kmh = clampf(maxf(speed_kmh, 44.0), 35.0, 95.0)
		cruise_active = true
	return cruise_active

func toggle_low_range() -> bool:
	low_range_4l = not low_range_4l
	return low_range_4l

func set_headlights(on: bool) -> bool:
	headlights_on = on
	for spot in _headlights:
		spot.visible = headlights_on
	if _headlight_mesh_mat:
		_headlight_mesh_mat.emission_energy_multiplier = 4.6 if headlights_on else 1.6
	return headlights_on

func toggle_headlights() -> bool:
	return set_headlights(not headlights_on)

func cycle_camera() -> String:
	camera_mode = (camera_mode + 1) % 4
	_orbit_yaw = 0.0
	_orbit_pitch = 0.16
	_apply_camera_visibility()
	match camera_mode:
		CameraMode.CHASE: return "خلفية"
		CameraMode.COCKPIT: return "الداخلية"
		CameraMode.HOOD: return "الكبوت"
		_: return "سينمائية"

func _apply_camera_visibility() -> void:
	var in_cockpit := (camera_mode == CameraMode.COCKPIT)
	if _interior_root: _interior_root.visible = in_cockpit
	if _exterior_root: _exterior_root.visible = not in_cockpit

func add_orbit_drag(dx: float, dy: float) -> void:
	if camera_mode != CameraMode.CHASE and camera_mode != CameraMode.SCENIC:
		return
	_orbit_yaw = wrapf(_orbit_yaw - dx * 0.0052, -PI, PI)
	_orbit_pitch = clampf(_orbit_pitch + dy * 0.0038, 0.04, 0.68)
	_orbit_idle_time = 0.0

func place_on_road(world: YemenWorld, road_idx: int) -> void:
	if world == null or world.road_points.is_empty():
		return
	var idx := clampi(road_idx, 0, world.road_points.size() - 1)
	var rp := world.road_points[idx]
	var fwd := world.road_tangents[idx]
	var right := fwd.cross(Vector3.UP).normalized()
	var lane_off := world.get_right_lane_offset(idx)
	global_position = rp + right * lane_off + Vector3(0.0, 0.34, 0.0)
	_yaw = atan2(fwd.x, fwd.z)
	_forward_speed = 0.0
	_lateral_speed = 0.0
	_vy = 0.0
	_ground_normal = Vector3.UP
	_chassis_pitch = 0.0
	_chassis_roll = 0.0
	cruise_active = false
	current_gear = 1
	_orbit_yaw = 0.0
	_orbit_pitch = 0.16
	_cam_initialized = false
	_apply_transform(1.0)

func reset_to_nearest_road(world: YemenWorld) -> void:
	if world == null:
		return
	place_on_road(world, world.find_nearest_road_index(global_position))

func _physics_process(delta: float) -> void:
	var dt := minf(delta, 0.05)

	# 1. Smooth responsive steering input (perfect for Button Press, Slider, or Gyro!)
	var steer_rate := 10.5 if absf(_steer_in) > 0.05 else 13.0
	_smooth_steer = lerpf(_smooth_steer, _steer_in, 1.0 - exp(-steer_rate * dt))

	var fwd_flat := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var right_flat := Vector3(-cos(_yaw), 0.0, sin(_yaw)) # Driver's geometric right (-X local)

	# 2. Cruise control smooth throttle assist
	var eff_throttle := _throttle_in
	if cruise_active and _brake_in < 0.05 and not _handbrake_in:
		var target_mps := cruise_target_kmh / 3.6
		eff_throttle = maxf(eff_throttle, clampf((target_mps - _forward_speed) * 0.25 + 0.35, 0.0, 0.92))

	# 3. Forward / Brake / Reverse & 4L Low-Range Physics
	var max_spd_kmh: float = 52.0 if low_range_4l else float(current_spec.get("max_speed_kmh", 136.0))
	var max_mps := max_spd_kmh / 3.6
	var base_accel: float = float(current_spec.get("accel", 11.5)) * (1.45 if low_range_4l else 1.0)
	var brake_dec: float = float(current_spec.get("brake_dec", 25.0))
	var slope_sin := clampf(global_transform.basis.z.y, -0.35, 0.35)

	var long_accel := 0.0
	if _handbrake_in:
		var hb_dec := brake_dec * 1.15
		_forward_speed = move_toward(_forward_speed, 0.0, hb_dec * dt)
		long_accel = -hb_dec * signf(_forward_speed)
		current_gear_label = "P"
	elif _brake_in > 0.06:
		if _forward_speed > 0.6:
			_forward_speed = maxf(0.0, _forward_speed - brake_dec * _brake_in * dt)
			long_accel = -brake_dec * _brake_in
		else:
			_forward_speed = maxf(-10.5, _forward_speed - 8.5 * _brake_in * dt)
			long_accel = -4.0
			current_gear_label = "R"
	elif eff_throttle > 0.02:
		if _forward_speed < -0.2:
			_forward_speed = minf(0.0, _forward_speed + brake_dec * dt)
		else:
			var spd_t := clampf(_forward_speed / max_mps, 0.0, 1.0)
			var torque := base_accel * (1.0 - pow(spd_t, 1.55))
			# Mild realistic hill gravity resistance (always conquerable cleanly, especially in 4L!)
			var hill_drag := slope_sin * (2.6 if low_range_4l else 5.2)
			var net_a := maxf(1.2, torque - hill_drag) * eff_throttle
			_forward_speed = minf(max_mps, _forward_speed + net_a * dt)
			long_accel = net_a
	else:
		# Smooth coasting + Automatic Hill-Hold when nearly stopped!
		if absf(_forward_speed) < 0.7:
			_forward_speed = 0.0
			current_gear_label = "H" if absf(slope_sin) > 0.03 else "N"
		else:
			var drag := (5.2 if low_range_4l else 2.4) + absf(_forward_speed) * 0.045
			_forward_speed = move_toward(_forward_speed, 0.0, drag * dt)

	speed_kmh = absf(_forward_speed) * 3.6

	# 4. Crisp, Planted Speed-Sensitive Steering (IMPOSSIBLE to spin out unexpectedly!)
	var steer_factor := clampf(absf(_forward_speed) / 3.8, 0.0, 1.0)
	var dir_sign := 1.0 if _forward_speed >= -0.05 else -1.0
	var max_yaw_rate := lerpf(2.05, 0.82, clampf(speed_kmh / 120.0, 0.0, 1.0))
	var yaw_delta := -_smooth_steer * max_yaw_rate * steer_factor * dir_sign * dt
	_yaw = wrapf(_yaw + yaw_delta, -PI, PI)

	# Controlled gentle lateral grip / handbrake drift slide
	var grip: float = float(current_spec.get("grip", 10.0)) * lerpf(1.0, 0.76, _wetness)
	if _handbrake_in and speed_kmh > 18.0:
		_lateral_speed = lerpf(_lateral_speed, _smooth_steer * 4.5, 1.0 - exp(-5.0 * dt))
	else:
		_lateral_speed = lerpf(_lateral_speed, 0.0, 1.0 - exp(-grip * dt))

	# 5. Move horizontally + check solid obstacle collisions (buildings & stone walls on Layer 2)
	var move_vec := (fwd_flat * _forward_speed + right_flat * _lateral_speed) * dt
	var next_pos := global_position + move_vec
	var space := get_world_3d().direct_space_state

	if space != null and move_vec.length_squared() > 0.00001:
		var bump_origin := global_position + Vector3(0.0, 0.85, 0.0)
		var bump_dir := move_vec.normalized()
		var q_wall := PhysicsRayQueryParameters3D.create(bump_origin, bump_origin + bump_dir * 2.45, 2)
		var hit_w := space.intersect_ray(q_wall)
		if not hit_w.is_empty():
			var wn: Vector3 = hit_w["normal"]
			wn.y = 0.0
			if wn.length_squared() > 0.001:
				wn = wn.normalized()
				# Slide smoothly along building/wall without getting stuck!
				var push := wn * maxf(0.0, 2.45 - bump_origin.distance_to(hit_w["position"]))
				next_pos += push
				_forward_speed *= 0.65

	# 6. 4-Corner Ground Raycast Conforming (Layer 1 = Road, Shoulders & Terrain — ZERO flipping!)
	var wf: float = float(current_spec.get("wheelbase_f", 1.48))
	var wr: float = float(current_spec.get("wheelbase_r", -1.48))
	var tx: float = float(current_spec.get("track_x", 0.95))

	var ground_y := next_pos.y
	var hit_normal := Vector3.UP
	var any_hit := false

	if space != null:
		var offsets: Array[Vector3] = [
			Vector3(0.0, 0.0, 0.0),
			fwd_flat * wf - right_flat * tx,
			fwd_flat * wf + right_flat * tx,
			fwd_flat * wr - right_flat * tx,
			fwd_flat * wr + right_flat * tx,
		]
		var sum_y := 0.0
		var sum_n := Vector3.ZERO
		var hits := 0
		for off in offsets:
			var p_top := Vector3(next_pos.x + off.x, next_pos.y + 4.5, next_pos.z + off.z)
			var p_bot := Vector3(next_pos.x + off.x, next_pos.y - 6.5, next_pos.z + off.z)
			var q := PhysicsRayQueryParameters3D.create(p_top, p_bot, 1)
			var res := space.intersect_ray(q)
			if not res.is_empty():
				sum_y += (res["position"] as Vector3).y
				var rn: Vector3 = res["normal"]
				if rn.y > 0.45:
					sum_n += rn
				else:
					sum_n += Vector3.UP
				hits += 1
		if hits > 0:
			any_hit = true
			ground_y = sum_y / float(hits)
			hit_normal = (sum_n / float(hits)).normalized()

	if any_hit:
		if next_pos.y <= ground_y + 0.35 and _vy <= 0.5:
			next_pos.y = lerpf(next_pos.y, ground_y, 1.0 - exp(-22.0 * dt))
			_vy = 0.0
			_grounded = true
		else:
			_vy -= 22.0 * dt
			next_pos.y += _vy * dt
			if next_pos.y <= ground_y:
				next_pos.y = ground_y
				_vy = 0.0
				_grounded = true
			else:
				_grounded = false
		# Clamp max tilt angle so vehicle ALWAYS stays planted and authentic
		var safe_n := hit_normal.lerp(Vector3.UP, 0.12).normalized()
		_ground_normal = _ground_normal.slerp(safe_n, 1.0 - exp(-10.0 * dt)).normalized()
	else:
		_vy -= 20.0 * dt
		next_pos.y += _vy * dt
		_grounded = false

	global_position = next_pos
	_apply_transform(dt)

	# 7. Visual chassis suspension pitch/roll + spinning & steering 4 wheels
	var target_pitch := clampf(-long_accel * 0.0045, -0.055, 0.055)
	var target_roll := clampf(_smooth_steer * clampf(speed_kmh / 70.0, 0.0, 1.0) * 0.075, -0.085, 0.085)
	_chassis_pitch = lerpf(_chassis_pitch, target_pitch, 1.0 - exp(-8.5 * dt))
	_chassis_roll = lerpf(_chassis_roll, target_roll, 1.0 - exp(-8.5 * dt))
	_chassis_pivot.rotation = Vector3(_chassis_pitch, 0.0, _chassis_roll)

	var rad: float = maxf(0.25, float(current_spec.get("wheel_radius", 0.43)))
	_wheel_spin_angle = wrapf(_wheel_spin_angle + (_forward_speed * dt) / rad, -TAU, TAU)
	var vis_steer := -_smooth_steer * deg_to_rad(28.0)
	for i in range(4):
		if i < 2:
			_wheel_pivots[i].rotation.y = vis_steer
		_wheel_spins[i].rotation.x = _wheel_spin_angle

	# 8. 6-Speed Automatic Transmission RPM & Gear indicator
	_shift_cooldown = maxf(0.0, _shift_cooldown - dt)
	var gear_scale := 0.48 if low_range_4l else 1.0
	if _forward_speed >= -0.05 and not _handbrake_in:
		if _shift_cooldown <= 0.0:
			var up_t: float = GEAR_MAX_KMH[current_gear - 1] * gear_scale * 0.88
			var dn_t: float = (GEAR_MAX_KMH[current_gear - 2] * gear_scale * 0.60) if current_gear > 1 else 0.0
			if current_gear < 6 and speed_kmh > up_t and eff_throttle > 0.1:
				current_gear += 1; _shift_cooldown = 0.36
			elif current_gear > 1 and speed_kmh < dn_t:
				current_gear -= 1; _shift_cooldown = 0.25
		if speed_kmh >= 2.5 or eff_throttle > 0.05:
			current_gear_label = ("4L" if low_range_4l else "D") + str(current_gear)

	var g_top: float = maxf(14.0, GEAR_MAX_KMH[current_gear - 1] * gear_scale)
	var g_bot: float = (GEAR_MAX_KMH[current_gear - 2] * gear_scale * 0.42) if current_gear > 1 else 0.0
	var g_t := clampf((speed_kmh - g_bot) / maxf(10.0, g_top - g_bot), 0.0, 1.0)
	var t_rpm := clampf(850.0 + g_t * 4650.0 + eff_throttle * 750.0, 850.0, 6200.0)
	if _shift_cooldown > 0.20:
		t_rpm *= 0.86
	engine_rpm = lerpf(engine_rpm, t_rpm, 1.0 - exp(-9.5 * dt))
	engine_rpm_norm = clampf((engine_rpm - 850.0) / 5350.0, 0.0, 1.0)

	# Visual feedback: brake lights & cockpit steering wheel
	if _brake_light_mat:
		_brake_light_mat.emission_energy_multiplier = 4.8 if (_brake_in > 0.08 or _handbrake_in) else 0.95
	if _steering_wheel_pivot:
		_steering_wheel_pivot.rotation.z = lerpf(_steering_wheel_pivot.rotation.z, _smooth_steer * 2.0, 1.0 - exp(-12.0 * dt))

func _apply_transform(_dt: float) -> void:
	var fwd_flat := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var up_v := _ground_normal
	var left_v := up_v.cross(fwd_flat).normalized() # +X = driver's left
	var fwd_v := left_v.cross(up_v).normalized()     # +Z = forward aligned with road slope
	global_transform.basis = Basis(left_v, up_v, fwd_v).orthonormalized()

func _process(delta: float) -> void:
	_update_camera(delta)

func _update_camera(delta: float) -> void:
	if camera == null:
		return

	_orbit_idle_time += delta
	if _orbit_idle_time > 2.5 and speed_kmh > 6.0:
		var rec := 1.0 - exp(-2.5 * delta)
		_orbit_yaw = lerpf(_orbit_yaw, 0.0, rec)
		_orbit_pitch = lerpf(_orbit_pitch, 0.16, rec)

	_look_into_turn = lerpf(_look_into_turn, _smooth_steer * 1.75, 1.0 - exp(-5.0 * delta))

	var fwd := global_transform.basis.z.normalized()
	var up := global_transform.basis.y.normalized()
	var right := -global_transform.basis.x.normalized()

	match camera_mode:
		CameraMode.COCKPIT:
			var eye_local: Vector3 = current_spec.get("eye_offset", Vector3(0.44, 1.52, -0.02))
			var eye := global_position + global_transform.basis * eye_local
			var look_target := eye + fwd * 22.0 + right * (_look_into_turn * 1.5) - Vector3(0.0, 0.95, 0.0)
			camera.global_position = eye
			camera.look_at(look_target, up.lerp(Vector3.UP, 0.72).normalized())
			camera.fov = lerpf(camera.fov, 72.0, 1.0 - exp(-8.0 * delta))

		CameraMode.HOOD:
			var hood_local: Vector3 = current_spec.get("hood_offset", Vector3(0.0, 1.48, 0.98))
			var hood_pos := global_position + global_transform.basis * hood_local
			var look_target := hood_pos + fwd * 24.0 + right * (_look_into_turn * 1.25) - Vector3(0.0, 0.52, 0.0)
			camera.global_position = hood_pos
			camera.look_at(look_target, Vector3.UP)
			camera.fov = lerpf(camera.fov, 66.0 + clampf(speed_kmh * 0.08, 0.0, 8.5), 1.0 - exp(-5.0 * delta))

		CameraMode.CHASE, CameraMode.SCENIC:
			var is_scenic := (camera_mode == CameraMode.SCENIC)
			var base_dist := 9.0 if is_scenic else (6.9 + clampf(speed_kmh * 0.015, 0.0, 1.6))
			var slope_lift := clampf(fwd.y * 4.2, -0.4, 2.0)
			var base_height := (3.6 if is_scenic else 2.65) + slope_lift

			var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
			if flat_fwd.length_squared() < 0.001:
				flat_fwd = Vector3(0, 0, 1)
			flat_fwd = flat_fwd.normalized()

			var yaw_offset := _orbit_yaw + (0.34 if is_scenic else 0.0)
			var rot_fwd := flat_fwd.rotated(Vector3.UP, yaw_offset)
			var pitch_h := sin(_orbit_pitch) * base_dist
			var horiz_d := cos(_orbit_pitch) * base_dist

			var desired_pos := global_position - rot_fwd * horiz_d + Vector3(0.0, maxf(1.55, base_height + pitch_h - 0.95), 0.0)
			var desired_look := global_position + fwd * 6.5 + Vector3(0.0, 1.35, 0.0) + right * (_look_into_turn * 1.45)

			if not _cam_initialized:
				_cam_pos = desired_pos
				_cam_look = desired_look
				_cam_initialized = true
			else:
				_cam_pos = _cam_pos.lerp(desired_pos, 1.0 - exp(-8.5 * delta))
				_cam_look = _cam_look.lerp(desired_look, 1.0 - exp(-10.0 * delta))

			camera.global_position = _cam_pos
			camera.look_at(_cam_look, Vector3.UP)
			var target_fov := (72.0 if is_scenic else 64.0) + clampf(speed_kmh * 0.08, 0.0, 10.5)
			camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-4.8 * delta))
