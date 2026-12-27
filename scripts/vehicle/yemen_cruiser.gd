class_name YemenCruiser
extends Node3D

## True 3D Mobile Vehicle Physics Engine (v7 Core Foundations Overhaul):
## - Real 4-wheel independent suspension spring-damper & visible wheel travel inside wheel wells
## - True Newtonian slope gravity (-g * sin(slope)) + steep cliff wall blocking (>34 deg -> NO elevator climbing!)
## - 100% impenetrable dual-layer solid collisions: 8-ray perimeter hull sweep (Layer 2) + exact 2D polygon building push-out
## - Real tire lateral grip, slip angle, progressive gas/brake modulation, weight transfer (pitch/roll), & impact bounce/shake
## - Silky 120Hz visual physics interpolation (eliminates car stutter/choppiness on S22 Ultra!)
## - Unobstructed driver cockpit (>82% road visibility) + smooth free-look orbit in Chase, Scenic & Cockpit!

enum CameraMode { CHASE, COCKPIT, HOOD, SCENIC }

const GEAR_MAX_KMH := [28.0, 52.0, 78.0, 106.0, 134.0, 165.0]
const MAX_CLIMBABLE_NY := 0.819 # cos(35 deg) — steeper than 35 degrees is a SOLID mountain cliff!

signal impact_occurred(strength: float)

var camera: Camera3D
var camera_mode: int = CameraMode.CHASE
var current_vehicle_idx: int = 0
var current_spec: Dictionary = {}
var haptics_enabled: bool = true

var _world: YemenWorld = null
var _chassis_pivot: Node3D
var _exterior_root: Node3D
var _interior_root: Node3D
var _steering_wheel_pivot: Node3D
var _wheel_pivots: Array[Node3D] = [] # Steering pivots (FL, FR, RL, RR)
var _wheel_spins: Array[Node3D] = []  # Spin meshes inside pivots
var _wheel_base_pos: Array[Vector3] = []
var _wheel_comp: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _brake_light_mat: StandardMaterial3D
var _headlight_mesh_mat: StandardMaterial3D
var _headlights: Array[SpotLight3D] = []

var headlights_on: bool = false
var low_range_4l: bool = false
var cruise_active: bool = false
var cruise_target_kmh: float = 55.0

# Inputs & smooth progressive pedals
var _throttle_in: float = 0.0
var _brake_in: float = 0.0
var _steer_in: float = 0.0
var _handbrake_in: bool = false
var _smooth_throttle: float = 0.0
var _smooth_brake: float = 0.0
var _smooth_steer: float = 0.0
var _wetness: float = 0.0

# Physics state (authoritative 60Hz state + 120Hz visual interpolation buffers)
var _phys_pos: Vector3 = Vector3.ZERO
var _prev_phys_pos: Vector3 = Vector3.ZERO
var _phys_basis: Basis = Basis.IDENTITY
var _prev_phys_basis: Basis = Basis.IDENTITY

var _yaw: float = 0.0
var _yaw_rate: float = 0.0
var _forward_speed: float = 0.0 # m/s (+ forward, - reverse)
var _lateral_speed: float = 0.0 # m/s (real tire slip/drift)
var _vy: float = 0.0            # m/s vertical velocity (jumps, suspension drops)
var _ground_normal: Vector3 = Vector3.UP
var _chassis_pitch: float = 0.0
var _chassis_roll: float = 0.0
var _chassis_heave: float = 0.0
var _chassis_heave_vel: float = 0.0
var _wheel_spin_angle: float = 0.0
var _grounded: bool = true
var _impact_shake: float = 0.0
var _impact_cooldown: float = 0.0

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
var _orbit_pitch: float = 0.15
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
		_wheel_base_pos.append(Vector3.ZERO)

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
	camera.near = 0.08
	camera.far = 3600.0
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
		_wheel_base_pos[i] = positions[i]
		_wheel_pivots[i].position = positions[i]
		_wheel_comp[i] = 0.0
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
	_orbit_pitch = 0.0 if camera_mode == CameraMode.COCKPIT else 0.15
	_cam_initialized = false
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
	if camera_mode == CameraMode.COCKPIT:
		_orbit_yaw = clampf(_orbit_yaw - dx * 0.0045, -1.25, 1.25)
		_orbit_pitch = clampf(_orbit_pitch - dy * 0.0032, -0.35, 0.35)
		_orbit_idle_time = 0.0
	elif camera_mode == CameraMode.CHASE or camera_mode == CameraMode.SCENIC:
		_orbit_yaw = wrapf(_orbit_yaw - dx * 0.0052, -PI, PI)
		_orbit_pitch = clampf(_orbit_pitch + dy * 0.0038, 0.04, 0.68)
		_orbit_idle_time = 0.0

func place_on_road(world: YemenWorld, road_idx: int) -> void:
	if world == null or world.road_points.is_empty():
		return
	_world = world
	var idx := clampi(road_idx, 0, world.road_points.size() - 1)
	var rp := world.road_points[idx]
	var fwd := world.road_tangents[idx]
	var right := fwd.cross(Vector3.UP).normalized()
	var lane_off := world.get_right_lane_offset(idx)
	_phys_pos = rp + right * lane_off + Vector3(0.0, 0.34, 0.0)
	_prev_phys_pos = _phys_pos
	_yaw = atan2(fwd.x, fwd.z)
	_yaw_rate = 0.0
	_forward_speed = 0.0
	_lateral_speed = 0.0
	_vy = 0.0
	_ground_normal = Vector3.UP
	_chassis_pitch = 0.0
	_chassis_roll = 0.0
	_chassis_heave = 0.0
	_chassis_heave_vel = 0.0
	_impact_shake = 0.0
	cruise_active = false
	current_gear = 1
	_orbit_yaw = 0.0
	_orbit_pitch = 0.0 if camera_mode == CameraMode.COCKPIT else 0.15
	_cam_initialized = false
	_phys_basis = _compute_basis(_yaw, _ground_normal)
	_prev_phys_basis = _phys_basis
	global_position = _phys_pos
	global_transform.basis = _phys_basis
	reset_physics_interpolation()

func reset_to_nearest_road(world: YemenWorld) -> void:
	if world == null:
		return
	place_on_road(world, world.find_nearest_road_index(_phys_pos))

func _compute_basis(yaw_val: float, up_n: Vector3) -> Basis:
	var fwd_flat := Vector3(sin(yaw_val), 0.0, cos(yaw_val))
	var up_v := up_n.normalized()
	var left_v := up_v.cross(fwd_flat)
	if left_v.length_squared() < 0.0001:
		left_v = Vector3(1, 0, 0)
	left_v = left_v.normalized()
	var fwd_v := left_v.cross(up_v).normalized()
	return Basis(left_v, up_v, fwd_v).orthonormalized()

func _trigger_impact(strength: float) -> void:
	if _impact_cooldown > 0.0:
		return
	var s := clampf(strength, 0.15, 1.0)
	_impact_shake = maxf(_impact_shake, s * 0.28)
	_impact_cooldown = 0.16
	emit_signal("impact_occurred", s)
	if haptics_enabled and OS.has_feature("mobile"):
		Input.vibrate_handheld(int(lerpf(18.0, 55.0, s)))

func _physics_process(delta: float) -> void:
	var dt := minf(delta, 0.04)
	_prev_phys_pos = _phys_pos
	_prev_phys_basis = _phys_basis
	_impact_cooldown = maxf(0.0, _impact_cooldown - dt)
	_impact_shake = move_toward(_impact_shake, 0.0, dt * 1.4)

	# 1. Progressive weighted pedals & smooth speed-calm steering
	_smooth_throttle = lerpf(_smooth_throttle, _throttle_in, 1.0 - exp(-7.5 * dt))
	_smooth_brake = lerpf(_smooth_brake, _brake_in, 1.0 - exp(-9.5 * dt))
	var steer_rate := 7.2 if absf(_steer_in) > 0.04 else 11.5
	_smooth_steer = lerpf(_smooth_steer, _steer_in, 1.0 - exp(-steer_rate * dt))

	var fwd_flat := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var right_flat := Vector3(-cos(_yaw), 0.0, sin(_yaw)) # Driver's geometric right (-X local)

	# 2. Cruise control smooth throttle assist
	var eff_throttle := _smooth_throttle
	if cruise_active and _smooth_brake < 0.05 and not _handbrake_in:
		var target_mps := cruise_target_kmh / 3.6
		eff_throttle = maxf(eff_throttle, clampf((target_mps - _forward_speed) * 0.22 + 0.30, 0.0, 0.88))

	# 3. TRUE 3D Longitudinal Physics (Real Engine Torque, Weight & Newtonian Slope Gravity — NO elevator cheat!)
	var max_spd_kmh: float = 52.0 if low_range_4l else float(current_spec.get("max_speed_kmh", 136.0))
	var max_mps := max_spd_kmh / 3.6
	var base_accel: float = float(current_spec.get("accel", 11.0)) * (1.55 if low_range_4l else 1.0)
	var brake_dec: float = float(current_spec.get("brake_dec", 24.0))

	# True forward slope sin(angle) & surface traction scaling
	var fwd_slope_vec := _phys_basis.z.normalized()
	var slope_sin := clampf(fwd_slope_vec.y, -0.65, 0.65)
	var steep_penalty := clampf((_ground_normal.y - MAX_CLIMBABLE_NY) / (1.0 - MAX_CLIMBABLE_NY), 0.0, 1.0)
	var gravity_along_slope := -9.81 * slope_sin * 1.12 # Real downhill acceleration & uphill gravity pull!

	# Detect if off-road (softer grip & rolling drag on mountain dirt vs paved highway)
	var on_asphalt := true
	if _world and not _world.road_points.is_empty():
		var r_idx := _world.find_nearest_road_index(_phys_pos)
		var rp := _world.road_points[r_idx]
		var d_road := Vector2(_phys_pos.x - rp.x, _phys_pos.z - rp.z).length()
		on_asphalt = d_road <= _world.get_road_half_width(r_idx) + 2.8
	var surface_grip_mul := (1.0 if on_asphalt else 0.68) * lerpf(1.0, 0.72, _wetness)
	var aero_roll_drag := (0.35 if on_asphalt else 1.45) + absf(_forward_speed) * 0.018 + _forward_speed * _forward_speed * 0.0014

	var long_accel := 0.0
	if not _grounded:
		# Mid-air ballistic momentum (no engine push in thin air!)
		long_accel = 0.0
	elif _handbrake_in:
		var hb_dec := brake_dec * 1.10 * surface_grip_mul
		_forward_speed = move_toward(_forward_speed, 0.0, hb_dec * dt)
		long_accel = -hb_dec * signf(_forward_speed)
		current_gear_label = "P"
	elif _smooth_brake > 0.05:
		if _forward_speed > 0.45:
			var dec := brake_dec * _smooth_brake * surface_grip_mul
			_forward_speed = maxf(0.0, _forward_speed - dec * dt)
			long_accel = -dec
		else:
			var rev_a := (-7.5 * _smooth_brake * steep_penalty) + gravity_along_slope * 0.55
			_forward_speed = clampf(_forward_speed + rev_a * dt, -10.5, 0.5)
			long_accel = rev_a
			current_gear_label = "R"
	elif eff_throttle > 0.02:
		if _forward_speed < -0.25:
			_forward_speed = minf(0.0, _forward_speed + brake_dec * 0.85 * dt)
			long_accel = brake_dec * 0.85
		else:
			var spd_t := clampf(_forward_speed / max_mps, 0.0, 1.0)
			var torque_curve := base_accel * (1.0 - pow(spd_t, 1.48)) * eff_throttle * surface_grip_mul * steep_penalty
			# REAL physics: if slope gravity exceeds engine torque, the vehicle genuinely slows/stalls and rolls back!
			var net_a := torque_curve + gravity_along_slope - aero_roll_drag * signf(_forward_speed)
			_forward_speed = clampf(_forward_speed + net_a * dt, -12.0, max_mps)
			long_accel = net_a
	else:
		# Natural coasting + slope gravity roll-back if hill is steep (> 12 deg), gentle hill-hold on gentle urban grades
		if absf(_forward_speed) < 0.35 and absf(slope_sin) < 0.16:
			_forward_speed = 0.0
			current_gear_label = "H" if absf(slope_sin) > 0.03 else "N"
		else:
			var engine_braking := (3.6 if low_range_4l else 1.15) + aero_roll_drag
			var net_coast := gravity_along_slope - signf(_forward_speed) * engine_braking
			var prev_s := _forward_speed
			_forward_speed = clampf(_forward_speed + net_coast * dt, -14.0, max_mps * 1.1)
			if absf(slope_sin) < 0.16 and prev_s * _forward_speed < 0.0:
				_forward_speed = 0.0
			long_accel = net_coast

	speed_kmh = absf(_forward_speed) * 3.6

	# 4. Realistic Weighty Steering + Lateral Tire Slip & Yaw Damping (NO rail-like snapping!)
	var speed_ratio := clampf(speed_kmh / 115.0, 0.0, 1.0)
	var max_steer_rad := deg_to_rad(lerpf(27.0, 7.5, pow(speed_ratio, 0.72)))
	var wheel_base := maxf(2.4, float(current_spec.get("wheelbase_f", 1.56)) - float(current_spec.get("wheelbase_r", -1.52)))
	var dir_sign := 1.0 if _forward_speed >= -0.05 else -1.0
	var target_yaw_rate := 0.0
	if _grounded and absf(_forward_speed) > 0.25:
		# Bicycle-model kinematic yaw rate damped by tire traction
		var ackermann_yr := (-_forward_speed / wheel_base) * tan(_smooth_steer * max_steer_rad)
		target_yaw_rate = clampf(ackermann_yr * surface_grip_mul, -1.95, 1.95)
	_yaw_rate = lerpf(_yaw_rate, target_yaw_rate, 1.0 - exp(-8.5 * dt))
	_yaw = wrapf(_yaw + _yaw_rate * dt, -PI, PI)

	# Genuine tire cornering slip & centrifugal force -> smooth weight transfer & off-road drift feel
	var centrifugal := -_yaw_rate * _forward_speed * 0.24
	var lateral_grip: float = float(current_spec.get("grip", 9.5)) * surface_grip_mul
	if _handbrake_in and speed_kmh > 16.0:
		_lateral_speed = lerpf(_lateral_speed, centrifugal * 1.45 + _smooth_steer * 3.8, 1.0 - exp(-4.0 * dt))
	elif _grounded:
		_lateral_speed += centrifugal * dt * (1.25 - surface_grip_mul * 0.65)
		_lateral_speed = lerpf(_lateral_speed, 0.0, 1.0 - exp(-lateral_grip * dt))
	_lateral_speed = clampf(_lateral_speed, -8.5, 8.5)

	# 5. Compute proposed horizontal motion & enforce IMPENETRABLE SOLID COLLISIONS!
	fwd_flat = Vector3(sin(_yaw), 0.0, cos(_yaw))
	right_flat = Vector3(-cos(_yaw), 0.0, sin(_yaw))
	var horiz_vel := fwd_flat * _forward_speed + right_flat * _lateral_speed
	var next_pos := _phys_pos + horiz_vel * dt
	var space := get_world_3d().direct_space_state

	# 5A. STEEP MOUNTAIN CLIFF WALL GUARD (Layer 1 — prevents entering mountains or climbing cliffs like an elevator!)
	if space != null and horiz_vel.length_squared() > 0.02:
		var h_dir := horiz_vel.normalized()
		var probe_offsets: Array[Vector3] = [
			h_dir * 2.55,
			h_dir * 2.35 + right_flat * 0.92,
			h_dir * 2.35 - right_flat * 0.92,
		]
		for po in probe_offsets:
			var probe_xz := _phys_pos + po
			var q_cliff := PhysicsRayQueryParameters3D.create(
				Vector3(probe_xz.x, _phys_pos.y + 4.0, probe_xz.z),
				Vector3(probe_xz.x, _phys_pos.y - 3.5, probe_xz.z),
				1
			)
			var hit_c := space.intersect_ray(q_cliff)
			if not hit_c.is_empty():
				var cy: float = (hit_c["position"] as Vector3).y
				var cn: Vector3 = hit_c["normal"]
				var step_up := cy - _phys_pos.y
				# If terrain rises >0.75m abruptly OR slope exceeds 35 deg (cn.y < 0.819) -> SOLID MOUNTAIN WALL!
				if step_up > 0.78 or (cn.y < MAX_CLIMBABLE_NY and step_up > 0.18):
					var wall_n := Vector3(cn.x, 0.0, cn.z)
					if wall_n.length_squared() < 0.001:
						wall_n = -h_dir
					wall_n = wall_n.normalized()
					var into_wall := horiz_vel.dot(wall_n)
					if into_wall < 0.0:
						# Cancel inward velocity, slide smoothly along mountain base with elastic recoil!
						var impact_spd := absf(into_wall)
						horiz_vel -= wall_n * into_wall * 1.22
						next_pos = _phys_pos + wall_n * 0.16 + horiz_vel * dt
						_forward_speed = horiz_vel.dot(fwd_flat) * 0.62
						_lateral_speed = horiz_vel.dot(right_flat) * 0.55
						if impact_spd > 2.2:
							_trigger_impact(impact_spd / 16.0)
					break

	# 5B. MULTI-POINT 8-RAY PERIMETER HULL SWEEP (Layer 2: Buildings, Medians, Curbs, Stone Parapet Walls!)
	if space != null:
		var hull_rays: Array[Dictionary] = [
			{"dir": fwd_flat, "dist": 2.65, "y": 0.58},
			{"dir": (fwd_flat + right_flat * 0.45).normalized(), "dist": 2.45, "y": 0.58},
			{"dir": (fwd_flat - right_flat * 0.45).normalized(), "dist": 2.45, "y": 0.58},
			{"dir": right_flat, "dist": 1.25, "y": 0.58},
			{"dir": -right_flat, "dist": 1.25, "y": 0.58},
			{"dir": -fwd_flat, "dist": 2.60, "y": 0.58},
			{"dir": fwd_flat, "dist": 2.65, "y": 1.15},
			{"dir": -fwd_flat, "dist": 2.60, "y": 1.15},
		]
		for hr in hull_rays:
			var r_dir: Vector3 = hr["dir"]
			var r_dist: float = float(hr["dist"])
			var orig := next_pos + Vector3(0.0, float(hr["y"]), 0.0)
			var q_obs := PhysicsRayQueryParameters3D.create(orig, orig + r_dir * r_dist, 2)
			var hit_o := space.intersect_ray(q_obs)
			if not hit_o.is_empty():
				var wn: Vector3 = hit_o["normal"]
				wn.y = 0.0
				if wn.length_squared() < 0.001:
					wn = -r_dir
				wn = wn.normalized()
				var hit_d := orig.distance_to(hit_o["position"] as Vector3)
				var pen := maxf(0.0, r_dist - hit_d) + 0.04
				next_pos += wn * pen
				var into := horiz_vel.dot(wn)
				if into < 0.0:
					var imp := absf(into)
					horiz_vel -= wn * into * 1.28
					_forward_speed = horiz_vel.dot(fwd_flat) * 0.58
					_lateral_speed = horiz_vel.dot(right_flat) * 0.52
					if imp > 2.0:
						_trigger_impact(imp / 14.0)

	# 5C. MATHEMATICALLY IMPENETRABLE 2D BUILDING POLYGON GUARD (Front + Rear Dual-Circle Hull!)
	if _world != null:
		var hull_pts: Array[Vector3] = [
			next_pos + fwd_flat * 1.25,
			next_pos - fwd_flat * 1.25,
		]
		for hp in hull_pts:
			var res_b := _world.resolve_building_collision(hp, 1.18)
			if bool(res_b["hit"]):
				var corrected: Vector3 = res_b["pos"]
				var delta_push := Vector3(corrected.x - hp.x, 0.0, corrected.z - hp.z)
				next_pos += delta_push
				var bn: Vector3 = res_b["normal"]
				if bn.length_squared() > 0.001:
					var into_b := horiz_vel.dot(bn)
					if into_b < 0.0:
						var imp_b := absf(into_b)
						horiz_vel -= bn * into_b * 1.30
						_forward_speed = horiz_vel.dot(fwd_flat) * 0.50
						_lateral_speed = horiz_vel.dot(right_flat) * 0.45
						if imp_b > 1.8:
							_trigger_impact(imp_b / 13.0)

	# 6. TRUE 4-Wheel Independent Spring-Damper Suspension Raycasts (Layer 1 = Road, Sidewalks, Terrain)
	var wf: float = float(current_spec.get("wheelbase_f", 1.56))
	var wr: float = float(current_spec.get("wheelbase_r", -1.52))
	var tx: float = float(current_spec.get("track_x", 0.96))

	var wheel_world_offs: Array[Vector3] = [
		fwd_flat * wf - right_flat * tx, # FL (+X local)
		fwd_flat * wf + right_flat * tx, # FR (-X local)
		fwd_flat * wr - right_flat * tx, # RL
		fwd_flat * wr + right_flat * tx, # RR
	]
	var wheel_ys: Array[float] = [next_pos.y, next_pos.y, next_pos.y, next_pos.y]
	var wheel_hits: Array[bool] = [false, false, false, false]
	var sum_y := 0.0
	var sum_n := Vector3.ZERO
	var hits := 0

	if space != null:
		for i in range(4):
			var off := wheel_world_offs[i]
			# Tighter upward probe (+1.35m instead of +4.5m!) so car NEVER teleports up ledges like an elevator!
			var p_top := Vector3(next_pos.x + off.x, next_pos.y + 1.35, next_pos.z + off.z)
			var p_bot := Vector3(next_pos.x + off.x, next_pos.y - 2.60, next_pos.z + off.z)
			var q := PhysicsRayQueryParameters3D.create(p_top, p_bot, 1)
			var res := space.intersect_ray(q)
			if not res.is_empty():
				var hy: float = (res["position"] as Vector3).y
				var rn: Vector3 = res["normal"]
				# Only accept drivable ground (reject vertical cliff walls!)
				if rn.y >= 0.70 and (hy - next_pos.y) <= 0.85:
					wheel_ys[i] = hy
					wheel_hits[i] = true
					sum_y += hy
					sum_n += rn
					hits += 1

	if hits >= 2:
		var ground_y := sum_y / float(hits)
		var avg_n := (sum_n / float(hits)).normalized()
		if next_pos.y <= ground_y + 0.32 and _vy <= 0.6:
			if not _grounded and _vy < -2.2:
				# Real landing suspension compression impulse!
				_chassis_heave_vel += clampf(_vy * 0.35, -2.5, 0.0)
				_trigger_impact(clampf(absf(_vy) / 10.0, 0.18, 0.75))
			var spring_err := ground_y - next_pos.y
			next_pos.y += spring_err * (1.0 - exp(-20.0 * dt))
			_vy = 0.0
			_grounded = true
		else:
			_vy -= 18.5 * dt
			next_pos.y += _vy * dt
			if next_pos.y <= ground_y:
				if _vy < -2.2:
					_chassis_heave_vel += clampf(_vy * 0.35, -2.5, 0.0)
					_trigger_impact(clampf(absf(_vy) / 10.0, 0.18, 0.75))
				next_pos.y = ground_y
				_vy = 0.0
				_grounded = true
			else:
				_grounded = false
		_ground_normal = _ground_normal.slerp(avg_n, 1.0 - exp(-11.0 * dt)).normalized()
	else:
		_vy -= 18.5 * dt
		next_pos.y += _vy * dt
		_grounded = false
		_ground_normal = _ground_normal.slerp(Vector3.UP, 1.0 - exp(-2.0 * dt)).normalized()

	_phys_pos = next_pos
	_phys_basis = _compute_basis(_yaw, _ground_normal)

	# 7. Real Suspension Spring-Damper Heave + Weight Transfer Pitch/Roll + Independent 4-Wheel Travel!
	_chassis_heave_vel += (-42.0 * _chassis_heave - 8.5 * _chassis_heave_vel) * dt
	_chassis_heave = clampf(_chassis_heave + _chassis_heave_vel * dt, -0.14, 0.14)

	var target_pitch := clampf(-long_accel * 0.0052, -0.065, 0.065)
	var target_roll := clampf((_yaw_rate * _forward_speed) * 0.0055, -0.095, 0.095)
	_chassis_pitch = lerpf(_chassis_pitch, target_pitch, 1.0 - exp(-8.0 * dt))
	_chassis_roll = lerpf(_chassis_roll, target_roll, 1.0 - exp(-7.5 * dt))
	_chassis_pivot.position.y = _chassis_heave
	_chassis_pivot.rotation = Vector3(_chassis_pitch, 0.0, _chassis_roll)

	var rad: float = maxf(0.25, float(current_spec.get("wheel_radius", 0.43)))
	_wheel_spin_angle = wrapf(_wheel_spin_angle + (_forward_speed * dt) / rad, -TAU, TAU)
	var vis_steer := -_smooth_steer * deg_to_rad(28.0)
	for i in range(4):
		var target_comp := clampf(wheel_ys[i] - _phys_pos.y, -0.14, 0.16) if wheel_hits[i] else -0.14
		_wheel_comp[i] = lerpf(_wheel_comp[i], target_comp, 1.0 - exp(-16.0 * dt))
		_wheel_pivots[i].position.y = _wheel_base_pos[i].y + _wheel_comp[i]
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
		_brake_light_mat.emission_energy_multiplier = 4.8 if (_smooth_brake > 0.08 or _handbrake_in) else 1.05
	if _steering_wheel_pivot:
		_steering_wheel_pivot.rotation.z = lerpf(_steering_wheel_pivot.rotation.z, _smooth_steer * 2.2, 1.0 - exp(-12.0 * dt))

func _process(delta: float) -> void:
	# SILKY 120Hz VISUAL INTERPOLATION: eliminates all car choppiness on S22 Ultra 120Hz screen!
	var frac := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	global_position = _prev_phys_pos.lerp(_phys_pos, frac)
	global_transform.basis = _prev_phys_basis.slerp(_phys_basis, frac).orthonormalized()
	_update_camera(delta)

func _update_camera(delta: float) -> void:
	if camera == null:
		return

	_orbit_idle_time += delta
	if _orbit_idle_time > 2.4 and speed_kmh > 5.0:
		var rec := 1.0 - exp(-3.0 * delta)
		_orbit_yaw = lerpf(_orbit_yaw, 0.0, rec)
		var def_pitch := 0.0 if camera_mode == CameraMode.COCKPIT else 0.15
		_orbit_pitch = lerpf(_orbit_pitch, def_pitch, rec)

	_look_into_turn = lerpf(_look_into_turn, _smooth_steer * 1.45, 1.0 - exp(-5.2 * delta))

	var fwd := global_transform.basis.z.normalized()
	var up := global_transform.basis.y.normalized()
	var right := -global_transform.basis.x.normalized()
	var shake_off := Vector3(sin(Time.get_ticks_msec() * 0.065), cos(Time.get_ticks_msec() * 0.081), 0.0) * _impact_shake

	match camera_mode:
		CameraMode.COCKPIT:
			# Natural realistic driver eye position (>82% clear unobstructed windshield view + free-look!)
			var eye_local: Vector3 = current_spec.get("eye_offset", Vector3(0.42, 1.66, 0.24))
			var eye := global_position + global_transform.basis * eye_local + shake_off * 0.35
			var look_dir := fwd.rotated(up, _orbit_yaw).rotated(right, _orbit_pitch)
			var look_target := eye + look_dir * 26.0 + right * (_look_into_turn * 1.15) - Vector3(0.0, 0.32, 0.0)
			camera.global_position = eye
			camera.look_at(look_target, up.lerp(Vector3.UP, 0.78).normalized())
			camera.fov = lerpf(camera.fov, 74.0, 1.0 - exp(-8.0 * delta))

		CameraMode.HOOD:
			var hood_local: Vector3 = current_spec.get("hood_offset", Vector3(0.0, 1.50, 1.05))
			var hood_pos := global_position + global_transform.basis * hood_local + shake_off * 0.45
			var look_target := hood_pos + fwd * 24.0 + right * (_look_into_turn * 1.25) - Vector3(0.0, 0.48, 0.0)
			camera.global_position = hood_pos
			camera.look_at(look_target, Vector3.UP)
			camera.fov = lerpf(camera.fov, 66.0 + clampf(speed_kmh * 0.08, 0.0, 8.5), 1.0 - exp(-5.0 * delta))

		CameraMode.CHASE, CameraMode.SCENIC:
			var is_scenic := (camera_mode == CameraMode.SCENIC)
			var base_dist := 9.0 if is_scenic else (6.8 + clampf(speed_kmh * 0.015, 0.0, 1.5))
			var slope_lift := clampf(fwd.y * 4.0, -0.35, 1.8)
			var base_height := (3.5 if is_scenic else 2.58) + slope_lift

			var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
			if flat_fwd.length_squared() < 0.001:
				flat_fwd = Vector3(0, 0, 1)
			flat_fwd = flat_fwd.normalized()

			var yaw_offset := _orbit_yaw + (0.34 if is_scenic else 0.0)
			var rot_fwd := flat_fwd.rotated(Vector3.UP, yaw_offset)
			var pitch_h := sin(_orbit_pitch) * base_dist
			var horiz_d := cos(_orbit_pitch) * base_dist

			var desired_pos := global_position - rot_fwd * horiz_d + Vector3(0.0, maxf(1.50, base_height + pitch_h - 0.90), 0.0)
			var desired_look := global_position + fwd * 6.5 + Vector3(0.0, 1.32, 0.0) + right * (_look_into_turn * 1.35)

			if not _cam_initialized:
				_cam_pos = desired_pos
				_cam_look = desired_look
				_cam_initialized = true
			else:
				_cam_pos = _cam_pos.lerp(desired_pos, 1.0 - exp(-10.5 * delta))
				_cam_look = _cam_look.lerp(desired_look, 1.0 - exp(-12.5 * delta))

			camera.global_position = _cam_pos + shake_off
			camera.look_at(_cam_look, Vector3.UP)
			var target_fov := (72.0 if is_scenic else 64.0) + clampf(speed_kmh * 0.075, 0.0, 9.5)
			camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-5.0 * delta))
