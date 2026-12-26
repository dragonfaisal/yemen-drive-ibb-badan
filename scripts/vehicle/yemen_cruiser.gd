class_name YemenCruiser
extends VehicleBody3D

## Pro Sim-Grade 4x4 Vehicle Controller for Yemen Drive (Godot 4.3 Mobile):
## - Real sculpted CC0 .glb car bodies & rotating 3D wheels across 6 Yemeni vehicles
## - 6-Speed Automatic Transmission + Real 4L Low-Range Mountain Transfer Case
## - Realistic RPM torque curve, Hill-Hold Assist, Handbrake (جلنط), ABS & Anti-Roll ESP
## - 4 Pro Camera modes (خلفية / الداخلية / الكبوت / سينمائية) + Free-Look Orbit

enum CameraMode { CHASE, COCKPIT, HOOD, SCENIC }

const GEAR_RATIOS := [3.65, 2.38, 1.66, 1.22, 0.94, 0.76]
const GEAR_MAX_KMH := [28.0, 50.0, 74.0, 98.0, 124.0, 154.0]

var camera: Camera3D
var camera_mode: int = CameraMode.CHASE

var current_vehicle_idx: int = 0
var current_spec: Dictionary = {}

var _wheels: Array[VehicleWheel3D] = []
var _exterior_root: Node3D
var _interior_root: Node3D
var _steering_wheel_pivot: Node3D
var _brake_light_mat: StandardMaterial3D
var _headlight_mesh_mat: StandardMaterial3D
var _headlights: Array[SpotLight3D] = []

var headlights_on: bool = false
var low_range_4l: bool = false
var cruise_active: bool = false
var cruise_target_kmh: float = 55.0

var _throttle_in: float = 0.0
var _brake_in: float = 0.0
var _steer_in: float = 0.0
var _handbrake_in: bool = false
var _smooth_throttle: float = 0.0
var _smooth_brake: float = 0.0
var _smooth_steer: float = 0.0
var _reversing: bool = false
var _wetness: float = 0.0

var speed_kmh: float = 0.0
var forward_speed_mps: float = 0.0
var current_gear: int = 1
var current_gear_label: String = "D1"
var engine_rpm: float = 850.0
var engine_rpm_norm: float = 0.14
var _shift_cooldown: float = 0.0

var _cam_pos: Vector3 = Vector3.ZERO
var _cam_look: Vector3 = Vector3.ZERO
var _cam_initialized: bool = false
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = 0.16
var _orbit_idle_time: float = 10.0
var _look_into_turn: float = 0.0

func _ready() -> void:
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.32, 0.05)
	linear_damp = 0.05
	angular_damp = 1.9
	continuous_cd = true

	_build_collision_hull()
	_exterior_root = Node3D.new()
	_exterior_root.name = "ExteriorBody"
	add_child(_exterior_root)

	_interior_root = Node3D.new()
	_interior_root.name = "CockpitInterior"
	add_child(_interior_root)

	_build_wheels()
	_build_headlights()
	_build_camera()
	select_vehicle(0)

func _build_collision_hull() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.88, 1.02, 4.10)
	col.shape = box
	col.position = Vector3(0.0, 0.98, 0.0)
	add_child(col)

func _build_wheels() -> void:
	var names: Array[String] = ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
	for i in range(4):
		var w := VehicleWheel3D.new()
		w.name = names[i]
		w.use_as_steering = (i < 2)
		w.use_as_traction = true
		w.wheel_rest_length = 0.22
		w.wheel_roll_influence = 0.10
		w.suspension_max_force = 22000.0
		w.damping_compression = 3.6
		w.damping_relaxation = 4.2
		add_child(w)
		_wheels.append(w)

func _build_headlights() -> void:
	var h_xs: Array[float] = [-0.74, 0.74]
	for sx in h_xs:
		var spot := SpotLight3D.new()
		spot.position = Vector3(sx, 0.92, 2.15)
		spot.rotation_degrees = Vector3(-7.0, 180.0, 0.0)
		spot.light_color = Color(1.0, 0.96, 0.86)
		spot.light_energy = 6.0
		spot.spot_range = 85.0
		spot.spot_angle = 40.0
		spot.visible = false
		add_child(spot)
		_headlights.append(spot)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "VehicleCamera"
	camera.top_level = true
	camera.fov = 65.0
	camera.near = 0.12
	camera.far = 3800.0
	camera.current = true
	add_child(camera)

func select_vehicle(idx: int) -> Dictionary:
	var specs := YemenGarage.get_specs()
	current_vehicle_idx = posmod(idx, specs.size())
	current_spec = specs[current_vehicle_idx]

	mass = float(current_spec["mass"])
	var wf: float = float(current_spec["wheelbase_f"])
	var wr: float = float(current_spec["wheelbase_r"])
	var tx: float = float(current_spec["track_x"])
	var rad: float = float(current_spec["wheel_radius"])
	var stiff: float = float(current_spec["susp_stiff"])
	var travel: float = float(current_spec["susp_travel"])
	var fric: float = float(current_spec["friction"])
	var w_glb: String = str(current_spec["wheel_glb"])

	var positions: Array[Vector3] = [
		Vector3(tx, rad + 0.06, wf),
		Vector3(-tx, rad + 0.06, wf),
		Vector3(tx, rad + 0.06, wr),
		Vector3(-tx, rad + 0.06, wr),
	]
	for i in range(4):
		var w := _wheels[i]
		w.position = positions[i]
		w.wheel_radius = rad
		w.suspension_stiffness = stiff
		w.suspension_travel = travel
		w.wheel_friction_slip = fric
		YemenGarage.build_wheel_visual(w, w_glb)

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
		cruise_target_kmh = clampf(maxf(speed_kmh, 44.0), 35.0, 90.0)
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
	if _interior_root:
		_interior_root.visible = in_cockpit
	if _exterior_root:
		_exterior_root.visible = not in_cockpit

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
	# Spawn cleanly centered in right lane ON TOP of the upward-facing asphalt highway!
	var spawn_pos := rp + right * 2.2 + Vector3(0.0, 0.92, 0.0)
	global_position = spawn_pos
	look_at(spawn_pos - fwd, Vector3.UP)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	cruise_active = false
	current_gear = 1
	_orbit_yaw = 0.0
	_orbit_pitch = 0.16
	_cam_initialized = false

func reset_to_nearest_road(world: YemenWorld) -> void:
	if world == null:
		return
	var idx := world.find_nearest_road_index(global_position)
	place_on_road(world, idx)

func _physics_process(delta: float) -> void:
	var fwd := global_transform.basis.z.normalized()
	var right_axis := global_transform.basis.x.normalized()
	forward_speed_mps = linear_velocity.dot(fwd)
	speed_kmh = absf(forward_speed_mps) * 3.6

	var pedal_a := 1.0 - exp(-10.5 * delta)
	_smooth_throttle = lerpf(_smooth_throttle, _throttle_in, pedal_a)
	_smooth_brake = lerpf(_smooth_brake, _brake_in, pedal_a)

	var steer_a := 1.0 - exp(-8.5 * delta)
	_smooth_steer = lerpf(_smooth_steer, _steer_in, steer_a)
	var speed_t := clampf(speed_kmh / 115.0, 0.0, 1.0)
	var max_steer_rad := lerpf(deg_to_rad(28.5), deg_to_rad(5.8), pow(speed_t, 0.85))
	steering = -_smooth_steer * max_steer_rad

	var base_fric: float = float(current_spec.get("friction", 3.6))
	var wet_mult := lerpf(1.0, 0.84, _wetness)
	for i in range(4):
		var hb_slip := 0.55 if (_handbrake_in and i >= 2) else 1.0
		_wheels[i].wheel_friction_slip = base_fric * wet_mult * hb_slip

	var eff_throttle := _smooth_throttle
	if cruise_active and _smooth_brake < 0.05 and not _handbrake_in:
		var err := (cruise_target_kmh - speed_kmh) / 16.0
		eff_throttle = maxf(eff_throttle, clampf(err + 0.36, 0.0, 0.95))

	_shift_cooldown = maxf(0.0, _shift_cooldown - delta)
	var speed_cap_kmh: float = 48.0 if low_range_4l else float(current_spec.get("max_speed_kmh", 132.0))
	var gear_scale := 0.48 if low_range_4l else 1.0

	if not _reversing and _shift_cooldown <= 0.0:
		var up_thresh: float = GEAR_MAX_KMH[current_gear - 1] * gear_scale * 0.88
		var down_thresh: float = (GEAR_MAX_KMH[current_gear - 2] * gear_scale * 0.62) if current_gear > 1 else 0.0
		if current_gear < 6 and speed_kmh > up_thresh and eff_throttle > 0.15:
			current_gear += 1
			_shift_cooldown = 0.38
		elif current_gear > 1 and speed_kmh < down_thresh:
			current_gear -= 1
			_shift_cooldown = 0.28

	var gear_top: float = maxf(14.0, GEAR_MAX_KMH[current_gear - 1] * gear_scale)
	var gear_bot: float = (GEAR_MAX_KMH[current_gear - 2] * gear_scale * 0.45) if current_gear > 1 else 0.0
	var gear_ratio_t := clampf((speed_kmh - gear_bot) / maxf(10.0, gear_top - gear_bot), 0.0, 1.0)
	var target_rpm := clampf(850.0 + gear_ratio_t * 4650.0 + eff_throttle * 750.0, 850.0, 6200.0)
	if _shift_cooldown > 0.22:
		target_rpm *= 0.86
	engine_rpm = lerpf(engine_rpm, target_rpm, 1.0 - exp(-9.0 * delta))
	engine_rpm_norm = clampf((engine_rpm - 850.0) / 5350.0, 0.0, 1.0)

	var torque_curve := 0.78 + 0.36 * sin(clampf(engine_rpm_norm, 0.0, 1.0) * PI)
	var base_max_force: float = float(current_spec.get("max_force", 4200.0))
	var low_range_mult := 1.85 if low_range_4l else 1.0
	var gear_mult: float = clampf(GEAR_RATIOS[current_gear - 1] / 2.25, 0.42, 1.48)

	var drive_force := 0.0
	var brake_force := 0.0

	if _handbrake_in:
		brake_force = 95.0
		current_gear_label = "P"
	elif _smooth_brake > 0.08:
		if forward_speed_mps > 0.7 and not _reversing:
			brake_force = _smooth_brake * 88.0
			current_gear_label = ("4L" if low_range_4l else "D") + str(current_gear)
		else:
			_reversing = true
			if speed_kmh < 32.0:
				drive_force = -_smooth_brake * base_max_force * 0.56
			current_gear_label = "R"
	else:
		if eff_throttle > 0.04 or forward_speed_mps >= -0.35:
			_reversing = false
		if eff_throttle > 0.02:
			var grade := clampf(fwd.y, 0.0, 0.45)
			var hill_assist := 1.0 + grade * 1.55
			var speed_taper := clampf(1.0 - pow(speed_kmh / speed_cap_kmh, 1.75), 0.0, 1.0)
			drive_force = eff_throttle * base_max_force * torque_curve * gear_mult * low_range_mult * hill_assist * speed_taper
			current_gear_label = ("4L" if low_range_4l else "D") + str(current_gear)
		else:
			if speed_kmh < 2.6:
				brake_force = 52.0
				current_gear_label = "H" if absf(fwd.y) > 0.04 else "N"
			else:
				brake_force = 11.5 if low_range_4l else 4.2
				current_gear_label = ("4L" if low_range_4l else "D") + str(current_gear)

	engine_force = drive_force
	brake = brake_force

	if _is_any_wheel_grounded():
		if speed_kmh > 6.0 and not _handbrake_in:
			var lat_vel := linear_velocity.dot(right_axis)
			apply_central_force(-right_axis * lat_vel * 270.0)
			angular_velocity.y *= maxf(0.0, 1.0 - delta * 2.1)
		var roll_err := global_transform.basis.x.y
		if absf(roll_err) > 0.08:
			apply_torque(-fwd * roll_err * mass * 2.4)

	if global_transform.basis.y.y < 0.25 and speed_kmh < 6.0:
		apply_torque(global_transform.basis.y.cross(Vector3.UP) * 4800.0)

	if _brake_light_mat:
		_brake_light_mat.emission_energy_multiplier = 4.6 if (_smooth_brake > 0.1 or _handbrake_in) else 1.0
	if _steering_wheel_pivot:
		_steering_wheel_pivot.rotation.z = lerpf(_steering_wheel_pivot.rotation.z, _smooth_steer * 2.0, 1.0 - exp(-12.0 * delta))

func _is_any_wheel_grounded() -> bool:
	for w in _wheels:
		if w.is_in_contact():
			return true
	return false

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
			var eye_local: Vector3 = current_spec.get("eye_offset", Vector3(0.42, 1.54, 0.18))
			var eye := global_position + global_transform.basis * eye_local
			var look_target := eye + fwd * 22.0 + right * (_look_into_turn * 1.5) - Vector3(0.0, 0.42, 0.0)
			camera.global_position = eye
			camera.look_at(look_target, up.lerp(Vector3.UP, 0.68).normalized())
			camera.fov = lerpf(camera.fov, 69.0, 1.0 - exp(-6.0 * delta))

		CameraMode.HOOD:
			var hood_local: Vector3 = current_spec.get("hood_offset", Vector3(0.0, 1.44, 0.96))
			var hood_pos := global_position + global_transform.basis * hood_local
			var look_target := hood_pos + fwd * 24.0 + right * (_look_into_turn * 1.25) - Vector3(0.0, 0.55, 0.0)
			camera.global_position = hood_pos
			camera.look_at(look_target, Vector3.UP)
			camera.fov = lerpf(camera.fov, 66.0 + clampf(speed_kmh * 0.08, 0.0, 8.5), 1.0 - exp(-5.0 * delta))

		CameraMode.CHASE, CameraMode.SCENIC:
			var is_scenic := (camera_mode == CameraMode.SCENIC)
			var base_dist := 8.8 if is_scenic else (6.6 + clampf(speed_kmh * 0.015, 0.0, 1.7))
			var slope_lift := clampf(fwd.y * 4.6, -0.4, 2.2)
			var base_height := (3.5 if is_scenic else 2.55) + slope_lift

			var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
			if flat_fwd.length_squared() < 0.001:
				flat_fwd = Vector3(0, 0, 1)
			flat_fwd = flat_fwd.normalized()

			var yaw_offset := _orbit_yaw + (0.34 if is_scenic else 0.0)
			var rot_fwd := flat_fwd.rotated(Vector3.UP, yaw_offset)
			var pitch_h := sin(_orbit_pitch) * base_dist
			var horiz_d := cos(_orbit_pitch) * base_dist

			var desired_pos := global_position - rot_fwd * horiz_d + Vector3(0.0, maxf(1.55, base_height + pitch_h - 0.95), 0.0)
			var desired_look := global_position + fwd * 6.0 + Vector3(0.0, 1.25, 0.0) + right * (_look_into_turn * 1.45)

			if not _cam_initialized:
				_cam_pos = desired_pos
				_cam_look = desired_look
				_cam_initialized = true
			else:
				_cam_pos = _cam_pos.lerp(desired_pos, 1.0 - exp(-7.8 * delta))
				_cam_look = _cam_look.lerp(desired_look, 1.0 - exp(-9.5 * delta))

			camera.global_position = _cam_pos
			camera.look_at(_cam_look, Vector3.UP)
			var target_fov := (72.0 if is_scenic else 64.0) + clampf(speed_kmh * 0.09, 0.0, 11.0)
			camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-4.8 * delta))
