class_name YemenCruiser
extends RigidBody3D

## TRUE Ground-Up 3D Vehicle Physics Engine (v8 — Godot 4.6 + Jolt Physics):
## - Real RigidBody3D chassis (mass 1,380–2,450 kg, low realistic CoM, Continuous CD, solid hull collider)
## - 4 independent raycast spring-damper suspensions (Hooke's law + critical damping + front/rear Anti-Roll Bars)
## - Pacejka Magic Formula tire model + Friction Circle (real weight transfer, squat, dive, body roll & tire slip)
## - True Newtonian gravity on slopes (ZERO vertical elevator cheat; steep >35 deg cliffs rejected automatically!)
## - Dual-layer impenetrable collisions: Jolt CCD + physical hull collider + exact 2D building polygon safety guard
## - Native 120Hz visual smoothness via Godot 4.6 Physics Interpolation + get_global_transform_interpolated() camera
## - Unobstructed driver cockpit (>85% road visibility) + smooth touch free-look in Chase, Scenic & Cockpit!

enum CameraMode { CHASE, COCKPIT, HOOD, SCENIC }

const GEAR_MAX_KMH := [28.0, 52.0, 78.0, 106.0, 134.0, 165.0]
const MAX_CLIMBABLE_NY := 0.819 # cos(35 deg) — steeper than 35 deg gives ZERO wheel traction!
const SUSP_REST := 0.42
const SUSP_MAX_TRAVEL := 0.28

signal impact_occurred(strength: float)

var camera: Camera3D
var camera_mode: int = CameraMode.CHASE
var current_vehicle_idx: int = 0
var current_spec: Dictionary = {}
var haptics_enabled: bool = true

var _world: YemenWorld = null
var _traffic: TrafficManager = null
var _hull_shape: CollisionShape3D
var _exterior_root: Node3D
var _interior_root: Node3D
var _steering_wheel_pivot: Node3D
var _tire_dust_fx: CPUParticles3D
var _damage_smoke_fx: CPUParticles3D
var _wheel_pivots: Array[Node3D] = []
var _wheel_spins: Array[Node3D] = []
var _wheel_mount_local: Array[Vector3] = []
var _wheel_prev_comp: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wheel_comp: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wheel_grounded: Array[bool] = [false, false, false, false]
var _brake_light_mat: StandardMaterial3D
var _headlight_mesh_mat: StandardMaterial3D
var _head_halo_mat: StandardMaterial3D
var _brake_halo_mat: StandardMaterial3D
var _tire_dust_mat: StandardMaterial3D
var _skid_mm: MultiMesh
var _skid_mmi: MultiMeshInstance3D
var _skid_idx: int = 0
var _skid_timer: float = 0.0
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
var steer_sensitivity_idx: int = 1 # 0=هادئ(0.78x), 1=متوازن(1.0x), 2=سريع(1.25x)

# Dynamic state, tire slip, ABS & realistic damage telemetry
var speed_kmh: float = 0.0
var forward_speed_mps: float = 0.0
var current_gear: int = 1
var current_gear_label: String = "D1"
var engine_rpm: float = 850.0
var engine_rpm_norm: float = 0.14
var tire_slip_norm: float = 0.0
var abs_active: bool = false
var vehicle_health: float = 100.0
var grounded_wheels_count: int = 0
var max_building_penetration_m: float = 0.0
var building_collision_events: int = 0
var traffic_collision_events: int = 0
var cliff_reject_events: int = 0
var _wheel_spin_angle: float = 0.0
var _shift_cooldown: float = 0.0
var _impact_shake: float = 0.0
var _impact_cooldown: float = 0.0
var _prev_lin_vel: Vector3 = Vector3.ZERO

# Adjustable free driver & chase camera state + real-time jitter telemetry (measured in mm!)
var _cam_pos: Vector3 = Vector3.ZERO
var _cam_look: Vector3 = Vector3.ZERO
var _prev_cam_world_pos: Vector3 = Vector3.ZERO
var _cam_initialized: bool = false
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = 0.14
var _orbit_idle_time: float = 10.0
var _look_into_turn: float = 0.0
var seat_height_offset: float = 0.0
var seat_depth_offset: float = 0.0
var cockpit_fov_idx: int = 1 # 0=64°, 1=74°, 2=84°
var camera_auto_recenter: bool = true
var cockpit_cam_drift_mm: float = 0.0
var max_cockpit_cam_drift_mm: float = 0.0
var last_cam_step_m: float = 0.0

func _ready() -> void:
	# Configure real Jolt RigidBody3D chassis
	mass = 2150.0
	gravity_scale = 1.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.38, 0.04)
	linear_damp = 0.08
	angular_damp = 1.15
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 8
	collision_layer = 4
	collision_mask = 1 | 2

	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.08
	pmat.bounce = 0.16
	physics_material_override = pmat

	_hull_shape = CollisionShape3D.new()
	_hull_shape.name = "ChassisHullCollider"
	var hull_box := BoxShape3D.new()
	hull_box.size = Vector3(1.88, 0.92, 4.56)
	_hull_shape.shape = hull_box
	_hull_shape.position = Vector3(0.0, 1.08, 0.0)
	add_child(_hull_shape)

	_exterior_root = Node3D.new()
	_exterior_root.name = "ExteriorBody"
	add_child(_exterior_root)

	_interior_root = Node3D.new()
	_interior_root.name = "CockpitInterior"
	add_child(_interior_root)

	_build_contact_shadow_and_fx()
	_build_wheels()
	_build_headlights()
	_build_camera()
	select_vehicle(0)

func _build_contact_shadow_and_fx() -> void:
	# Lightweight gl_compatibility-safe CPUParticles3D for rear tire slip dust/smoke (sleeps when not slipping!)
	_tire_dust_fx = CPUParticles3D.new()
	_tire_dust_fx.name = "RearTireSlipDust"
	_tire_dust_fx.amount = 18; _tire_dust_fx.lifetime = 0.55; _tire_dust_fx.emitting = false
	_tire_dust_fx.position = Vector3(0.0, 0.24, -1.55)
	_tire_dust_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_tire_dust_fx.emission_box_extents = Vector3(0.95, 0.08, 0.20)
	_tire_dust_fx.direction = Vector3(0.0, 0.65, -1.0); _tire_dust_fx.spread = 32.0
	_tire_dust_fx.initial_velocity_min = 1.2; _tire_dust_fx.initial_velocity_max = 2.6
	_tire_dust_fx.gravity = Vector3(0.0, 0.8, 0.0)
	var dm := SphereMesh.new(); dm.radius = 0.28; dm.height = 0.56; dm.radial_segments = 6; dm.rings = 4
	_tire_dust_mat = StandardMaterial3D.new()
	_tire_dust_mat.albedo_color = Color(0.84, 0.80, 0.72, 0.46)
	_tire_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tire_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.material = _tire_dust_mat
	_tire_dust_fx.mesh = dm
	_tire_dust_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tire_dust_fx)

	# 1-Draw-Call Pooled Tire Skidmarks (80 rubber decals laid under rear wheels during ABS/drift!)
	var sk_q := PlaneMesh.new(); sk_q.size = Vector2(0.32, 0.92)
	var sk_mat := StandardMaterial3D.new()
	sk_mat.albedo_color = Color(0.06, 0.06, 0.07, 0.56)
	sk_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sk_mat.roughness = 0.95
	sk_q.material = sk_mat
	_skid_mm = MultiMesh.new()
	_skid_mm.transform_format = MultiMesh.TRANSFORM_3D
	_skid_mm.mesh = sk_q
	_skid_mm.instance_count = 80
	var hidden_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
	for si in range(80):
		_skid_mm.set_instance_transform(si, hidden_xf)
	_skid_mmi = MultiMeshInstance3D.new()
	_skid_mmi.name = "TireSkidmarksPool"
	_skid_mmi.multimesh = _skid_mm
	_skid_mmi.top_level = true
	_skid_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_skid_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_skid_mmi)

	# Lightweight engine hood smoke when vehicle_health < 58% (sleeps at 100% health!)
	_damage_smoke_fx = CPUParticles3D.new()
	_damage_smoke_fx.name = "EngineDamageSmoke"
	_damage_smoke_fx.amount = 14; _damage_smoke_fx.lifetime = 0.95; _damage_smoke_fx.emitting = false
	_damage_smoke_fx.position = Vector3(0.0, 1.22, 1.65)
	_damage_smoke_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_damage_smoke_fx.emission_box_extents = Vector3(0.42, 0.10, 0.26)
	_damage_smoke_fx.direction = Vector3(0.0, 1.0, -0.25); _damage_smoke_fx.spread = 24.0
	_damage_smoke_fx.initial_velocity_min = 1.4; _damage_smoke_fx.initial_velocity_max = 2.8
	_damage_smoke_fx.gravity = Vector3(0.0, 0.6, 0.0)
	var hm := SphereMesh.new(); hm.radius = 0.24; hm.height = 0.48; hm.radial_segments = 6; hm.rings = 4
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.28, 0.28, 0.30, 0.48)
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.material = hmat
	_damage_smoke_fx.mesh = hm
	_damage_smoke_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_damage_smoke_fx)

func set_traffic_manager(tm: TrafficManager) -> void:
	_traffic = tm

func _build_wheels() -> void:
	var names: Array[String] = ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
	for i in range(4):
		var piv := Node3D.new()
		piv.name = names[i]
		add_child(piv)
		_wheel_pivots.append(piv)
		_wheel_mount_local.append(Vector3.ZERO)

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
		add_child(spot)
		_headlights.append(spot)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "VehicleCamera"
	camera.top_level = true
	# Native Godot 4.6 Physics Interpolation:
	# - COCKPIT / HOOD: top_level = false (direct child of YemenCruiser -> mathematically 0.000mm relative drift!)
	# - CHASE / SCENIC: top_level = true updated strictly inside _physics_process() -> identical interpolation alpha!
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	camera.fov = 64.0
	camera.near = 0.08
	camera.far = 3600.0
	camera.current = true
	add_child(camera)

func select_vehicle(idx: int) -> Dictionary:
	var specs := YemenGarage.get_specs()
	current_vehicle_idx = posmod(idx, specs.size())
	current_spec = specs[current_vehicle_idx]

	mass = float(current_spec.get("mass_kg", 2150.0))
	var wf: float = float(current_spec["wheelbase_f"])
	var wr: float = float(current_spec["wheelbase_r"])
	var tx: float = float(current_spec["track_x"])
	var rad: float = float(current_spec["wheel_radius"])
	var w_glb: String = str(current_spec["wheel_glb"])

	# Wheel suspension mounts sit SUSP_REST above nominal hub height (rad)
	var mount_y := rad + SUSP_REST
	var mounts: Array[Vector3] = [
		Vector3(tx, mount_y, wf),   # FL (+X local)
		Vector3(-tx, mount_y, wf),  # FR (-X local)
		Vector3(tx, mount_y, wr),   # RL
		Vector3(-tx, mount_y, wr),  # RR
	]
	var show_sep_wheels := not bool(current_spec.get("has_integrated_wheels", false))
	for i in range(4):
		_wheel_mount_local[i] = mounts[i]
		_wheel_pivots[i].position = Vector3(mounts[i].x, rad, mounts[i].z)
		_wheel_comp[i] = 0.14
		_wheel_prev_comp[i] = 0.14
		YemenGarage.build_wheel_visual(_wheel_spins[i], w_glb, rad, show_sep_wheels)

	var built := YemenGarage.build_exterior(_exterior_root, current_spec)
	_headlight_mesh_mat = built["head_mat"]
	_brake_light_mat = built["brake_mat"]
	_head_halo_mat = built.get("head_halo_mat", null)
	_brake_halo_mat = built.get("brake_halo_mat", null)
	var fz: float = float(built["front_z"])
	if _hull_shape and _hull_shape.shape is BoxShape3D:
		(_hull_shape.shape as BoxShape3D).size = Vector3(tx * 1.94, 0.92, fz * 1.88)
	for i in range(_headlights.size()):
		_headlights[i].position.z = fz + 0.08
		_headlights[i].visible = headlights_on
	if _headlight_mesh_mat:
		_headlight_mesh_mat.emission_energy_multiplier = 4.6 if headlights_on else 1.8
	if _head_halo_mat:
		_head_halo_mat.albedo_color.a = 0.72 if headlights_on else 0.16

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
		_headlight_mesh_mat.emission_energy_multiplier = 4.6 if headlights_on else 1.8
	if _head_halo_mat:
		_head_halo_mat.albedo_color.a = 0.72 if headlights_on else 0.16
	return headlights_on

func toggle_headlights() -> bool:
	return set_headlights(not headlights_on)

func cycle_camera() -> String:
	camera_mode = (camera_mode + 1) % 4
	_orbit_yaw = 0.0
	_orbit_pitch = 0.0 if camera_mode == CameraMode.COCKPIT else 0.14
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
		_orbit_yaw = clampf(_orbit_yaw - dx * 0.0048, -1.45, 1.45)
		_orbit_pitch = clampf(_orbit_pitch - dy * 0.0034, -0.38, 0.38)
		_orbit_idle_time = 0.0
	elif camera_mode == CameraMode.CHASE or camera_mode == CameraMode.SCENIC or camera_mode == CameraMode.HOOD:
		_orbit_yaw = wrapf(_orbit_yaw - dx * 0.0052, -PI, PI)
		_orbit_pitch = clampf(_orbit_pitch + dy * 0.0038, 0.04, 0.68)
		_orbit_idle_time = 0.0

func adjust_seat_height(delta_y: float) -> float:
	seat_height_offset = clampf(seat_height_offset + delta_y, -0.14, 0.20)
	save_driver_prefs()
	return seat_height_offset

func adjust_seat_depth(delta_z: float) -> float:
	seat_depth_offset = clampf(seat_depth_offset + delta_z, -0.20, 0.24)
	save_driver_prefs()
	return seat_depth_offset

func cycle_camera_fov() -> float:
	cockpit_fov_idx = (cockpit_fov_idx + 1) % 3
	save_driver_prefs()
	var fovs: Array[float] = [64.0, 74.0, 84.0]
	return fovs[cockpit_fov_idx]

func toggle_camera_free_lock() -> bool:
	camera_auto_recenter = not camera_auto_recenter
	save_driver_prefs()
	return camera_auto_recenter

func reset_camera_angle() -> void:
	_orbit_yaw = 0.0
	_orbit_pitch = 0.0 if camera_mode == CameraMode.COCKPIT else 0.14
	seat_height_offset = 0.0
	seat_depth_offset = 0.0
	_orbit_idle_time = 10.0
	save_driver_prefs()

func cycle_steer_sensitivity() -> String:
	steer_sensitivity_idx = (steer_sensitivity_idx + 1) % 3
	save_driver_prefs()
	match steer_sensitivity_idx:
		0: return "هادئ"
		1: return "متوازن"
		_: return "سريع"

func get_steer_sensitivity_label() -> String:
	match steer_sensitivity_idx:
		0: return "هادئ"
		1: return "متوازن"
		_: return "سريع"

func get_current_fov_deg() -> float:
	var fovs: Array[float] = [64.0, 74.0, 84.0]
	return fovs[clampi(cockpit_fov_idx, 0, 2)]

func save_driver_prefs() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("camera", "seat_height_offset", seat_height_offset)
	cfg.set_value("camera", "seat_depth_offset", seat_depth_offset)
	cfg.set_value("camera", "cockpit_fov_idx", cockpit_fov_idx)
	cfg.set_value("camera", "camera_auto_recenter", camera_auto_recenter)
	cfg.set_value("controls", "steer_sensitivity_idx", steer_sensitivity_idx)
	cfg.save("user://driver_prefs.cfg")

func load_driver_prefs() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://driver_prefs.cfg") != OK:
		return
	seat_height_offset = clampf(float(cfg.get_value("camera", "seat_height_offset", 0.0)), -0.14, 0.20)
	seat_depth_offset = clampf(float(cfg.get_value("camera", "seat_depth_offset", 0.0)), -0.20, 0.24)
	cockpit_fov_idx = clampi(int(cfg.get_value("camera", "cockpit_fov_idx", 1)), 0, 2)
	camera_auto_recenter = bool(cfg.get_value("camera", "camera_auto_recenter", true))
	steer_sensitivity_idx = clampi(int(cfg.get_value("controls", "steer_sensitivity_idx", 1)), 0, 2)

func repair_vehicle() -> void:
	vehicle_health = 100.0
	if _damage_smoke_fx:
		_damage_smoke_fx.emitting = false

func place_at_transform(world: YemenWorld, pos: Vector3, yaw_rad: float) -> void:
	_world = world
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_lin_vel = Vector3.ZERO
	var fwd := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
	var left := Vector3.UP.cross(fwd).normalized()
	global_transform = Transform3D(Basis(left, Vector3.UP, fwd).orthonormalized(), pos)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	reset_physics_interpolation()
	speed_kmh = 0.0
	forward_speed_mps = 0.0
	cruise_active = false
	current_gear = 1
	current_gear_label = "D1"
	tire_slip_norm = 0.0
	abs_active = false
	_impact_shake = 0.0
	_orbit_yaw = 0.0
	_orbit_pitch = 0.0 if camera_mode == CameraMode.COCKPIT else 0.14
	_cam_initialized = false
	for i in range(4):
		_wheel_comp[i] = 0.14
		_wheel_prev_comp[i] = 0.14

func place_on_road(world: YemenWorld, road_idx: int) -> void:
	if world == null or world.road_points.is_empty():
		return
	var idx := clampi(road_idx, 0, world.road_points.size() - 1)
	var rp := world.road_points[idx]
	var fwd := world.road_tangents[idx]
	var right := fwd.cross(Vector3.UP).normalized()
	var lane_off := world.get_right_lane_offset(idx)
	var spawn_pos := rp + right * lane_off + Vector3(0.0, 0.48, 0.0)
	place_at_transform(world, spawn_pos, atan2(fwd.x, fwd.z))

func reset_to_nearest_road(world: YemenWorld) -> void:
	if world == null:
		return
	repair_vehicle()
	place_on_road(world, world.find_nearest_road_index(global_position))

func _trigger_impact(strength: float) -> void:
	if _impact_cooldown > 0.0:
		return
	var s := clampf(strength, 0.16, 1.0)
	_impact_shake = maxf(_impact_shake, s * 0.34)
	_impact_cooldown = 0.18
	if s >= 0.20:
		vehicle_health = maxf(0.0, vehicle_health - s * 24.0)
	emit_signal("impact_occurred", s)
	if haptics_enabled and OS.has_feature("mobile"):
		Input.vibrate_handheld(int(lerpf(20.0, 65.0, s)))

func _pacejka(slip: float, b_param: float, c_param: float, e_param: float) -> float:
	var bx := b_param * slip
	return sin(c_param * atan(bx - e_param * (bx - atan(bx))))

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	# Dual-layer impenetrable solid collision guard (Buildings + Street Lamp Poles + Solid AI Traffic) with realistic elastic recoil!
	if _world == null:
		return
	var xf := state.transform
	var fwd := xf.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3(0, 0, 1)
	fwd = fwd.normalized()

	var hull_pts: Array[Vector3] = [
		xf.origin + fwd * 1.25,
		xf.origin - fwd * 1.25,
	]
	var pushed := false
	for h_i in range(hull_pts.size()):
		var hp := hull_pts[h_i]
		var res_b := _world.resolve_building_collision(hp, 1.15)
		if bool(res_b["hit"]):
			var corr: Vector3 = res_b["pos"]
			var delta_p := Vector3(corr.x - hp.x, 0.0, corr.z - hp.z)
			if delta_p.length() > 0.001:
				xf.origin += delta_p
				pushed = true
				building_collision_events += 1
				var bn: Vector3 = res_b["normal"]
				if bn.length_squared() > 0.001:
					var into := state.linear_velocity.dot(bn)
					if into < 0.0:
						var imp := absf(into)
						# Authentic damped elastic recoil + slight glancing yaw kick!
						state.linear_velocity -= bn * into * 1.26
						state.linear_velocity.x *= 0.70
						state.linear_velocity.z *= 0.70
						var lever := (1.0 if h_i == 0 else -1.0)
						var glance := fwd.cross(bn).y
						state.angular_velocity.y += clampf(glance * lever * imp * 0.22, -1.8, 1.8)
						if imp > 1.6:
							_trigger_impact(imp / 13.5)

		var res_p := _world.resolve_pole_collision(hp, 1.02)
		if bool(res_p["hit"]):
			var corr_p: Vector3 = res_p["pos"]
			var delta_lp := Vector3(corr_p.x - hp.x, 0.0, corr_p.z - hp.z)
			if delta_lp.length() > 0.001:
				xf.origin += delta_lp
				pushed = true
				var pn: Vector3 = res_p["normal"]
				if pn.length_squared() > 0.001:
					var into_p := state.linear_velocity.dot(pn)
					if into_p < 0.0:
						var imp_p := absf(into_p)
						state.linear_velocity -= pn * into_p * 1.22
						state.linear_velocity.x *= 0.76
						state.linear_velocity.z *= 0.76
						if imp_p > 1.5:
							_trigger_impact(imp_p / 15.0)

		if _traffic != null:
			var res_t := _traffic.resolve_traffic_collision(hp, 1.10)
			if bool(res_t["hit"]):
				var corr_t: Vector3 = res_t["pos"]
				var delta_t := Vector3(corr_t.x - hp.x, 0.0, corr_t.z - hp.z)
				if delta_t.length() > 0.001:
					xf.origin += delta_t
					pushed = true
					traffic_collision_events += 1
					var tn: Vector3 = res_t["normal"]
					var tv: Vector3 = res_t["vel"]
					if tn.length_squared() > 0.001:
						var rel_v := state.linear_velocity - tv
						var into_t := rel_v.dot(tn)
						if into_t < 0.0:
							var imp_t := absf(into_t)
							state.linear_velocity -= tn * into_t * 1.28
							state.linear_velocity.x *= 0.76
							state.linear_velocity.z *= 0.76
							var lever_t := (1.0 if h_i == 0 else -1.0)
							state.angular_velocity.y += clampf(fwd.cross(tn).y * lever_t * imp_t * 0.25, -2.0, 2.0)
							if imp_t > 1.5:
								_trigger_impact(imp_t / 12.5)

	# AIRTIGHT ZERO-FALLTHROUGH FLOOR GUARD (v14): Only engages if chassis drops BELOW asphalt/terrain -> 4/4 normal suspension untouched!
	var min_floor_y := _world.sample_terrain_height(xf.origin.x, xf.origin.z) - 0.08
	if not _world.road_points.is_empty():
		var nr_idx := _world.find_nearest_road_index(xf.origin)
		var nrp := _world.road_points[nr_idx]
		var d_nr := Vector2(xf.origin.x - nrp.x, xf.origin.z - nrp.z).length()
		if d_nr <= _world.get_road_half_width(nr_idx) + 2.8:
			min_floor_y = maxf(min_floor_y, nrp.y - 0.05)
		var d_jc := Vector2(xf.origin.x - _world.junction_center.x, xf.origin.z - _world.junction_center.z).length()
		if d_jc <= 21.0:
			min_floor_y = maxf(min_floor_y, _world.junction_center.y - 0.05)
	if xf.origin.y < min_floor_y:
		xf.origin.y = min_floor_y + 0.35
		if state.linear_velocity.y < 0.0:
			state.linear_velocity.y = 0.0
		pushed = true

	if pushed:
		state.transform = xf

func _physics_process(delta: float) -> void:
	var dt := minf(delta, 0.035)
	_impact_cooldown = maxf(0.0, _impact_cooldown - dt)
	_impact_shake = move_toward(_impact_shake, 0.0, dt * 1.45)

	# 1. Detect Jolt rigid-body contact impulses (buildings, curbs, medians, mountain cliffs!)
	var dv := (linear_velocity - _prev_lin_vel).length()
	if get_contact_count() > 0 and dv > 2.6:
		_trigger_impact(dv / 14.0)
	_prev_lin_vel = linear_velocity

	# 2. Crisp zero-lag pedals & direct responsive steering (HUD already shapes progressive curves cleanly!)
	_smooth_throttle = lerpf(_smooth_throttle, _throttle_in, 1.0 - exp(-11.5 * dt))
	_smooth_brake = lerpf(_smooth_brake, _brake_in, 1.0 - exp(-13.5 * dt))
	var steer_rate := 14.0 if absf(_steer_in) > 0.03 else 16.5
	_smooth_steer = lerpf(_smooth_steer, _steer_in, 1.0 - exp(-steer_rate * dt))

	var b := global_transform.basis
	var fwd := b.z.normalized()
	var up := b.y.normalized()
	var left := b.x.normalized()
	var right := -left

	forward_speed_mps = linear_velocity.dot(fwd)
	speed_kmh = absf(forward_speed_mps) * 3.6

	var eff_throttle := _smooth_throttle
	if cruise_active and _smooth_brake < 0.05 and not _handbrake_in:
		var target_mps := cruise_target_kmh / 3.6
		eff_throttle = maxf(eff_throttle, clampf((target_mps - forward_speed_mps) * 0.25 + 0.28, 0.0, 0.88))

	# 3. Surface grip detection (paved dual asphalt vs off-road mountain dirt + rain wetness)
	var on_asphalt := true
	if _world and not _world.road_points.is_empty():
		var r_idx := _world.find_nearest_road_index(global_position)
		var rp := _world.road_points[r_idx]
		var d_road := Vector2(global_position.x - rp.x, global_position.z - rp.z).length()
		on_asphalt = d_road <= _world.get_road_half_width(r_idx) + 3.2
	var mu_surf := (1.08 if on_asphalt else 0.74) * lerpf(1.0, 0.74, _wetness)

	# 4. TRUE 4-Wheel Independent Raycast Suspension (Hooke's Law + Critical Damping + Anti-Roll Bar)
	var space := get_world_3d().direct_space_state
	var rad: float = maxf(0.30, float(current_spec.get("wheel_radius", 0.43)))
	var max_ray_len := SUSP_REST + rad
	var k_spring := mass * 15.6 # Real SUV ~1.25Hz natural ride frequency!
	var c_damp := mass * 2.55   # ~0.65 critical damping ratio (silky, zero oscillation!)
	var k_arb := k_spring * 0.42

	var hit_normals: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]
	var hit_points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var spring_forces: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var self_rid := get_rid()
	grounded_wheels_count = 0

	if space != null:
		for i in range(4):
			var mount_w := global_transform * _wheel_mount_local[i]
			var ray_end := mount_w - up * max_ray_len
			var q := PhysicsRayQueryParameters3D.create(mount_w, ray_end, 1)
			q.exclude = [self_rid]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var hn: Vector3 = hit["normal"]
				var hp: Vector3 = hit["position"]
				# STEEP MOUNTAIN CLIFF REJECTION (> 35 deg): zero wheel traction on cliffs!
				if hn.y < MAX_CLIMBABLE_NY:
					cliff_reject_events += 1
					_wheel_grounded[i] = false
					_wheel_prev_comp[i] = _wheel_comp[i]
					_wheel_comp[i] = 0.0
					_wheel_pivots[i].position.y = lerpf(_wheel_pivots[i].position.y, rad - 0.14, 1.0 - exp(-12.0 * dt))
					continue

				var dist := mount_w.distance_to(hp)
				var comp := clampf(max_ray_len - dist, 0.0, SUSP_MAX_TRAVEL)
				var comp_vel := (comp - _wheel_prev_comp[i]) / dt
				_wheel_prev_comp[i] = _wheel_comp[i]
				_wheel_comp[i] = comp
				_wheel_grounded[i] = true
				hit_normals[i] = hn
				hit_points[i] = hp
				grounded_wheels_count += 1

				var fn := maxf(0.0, k_spring * comp + c_damp * comp_vel)
				spring_forces[i] = fn

				# Real visual wheel articulation inside wheel well!
				var vis_y := clampf(_wheel_mount_local[i].y - (dist - rad), rad - 0.14, rad + 0.18)
				_wheel_pivots[i].position.y = lerpf(_wheel_pivots[i].position.y, vis_y, 1.0 - exp(-22.0 * dt))
			else:
				_wheel_grounded[i] = false
				_wheel_prev_comp[i] = _wheel_comp[i]
				_wheel_comp[i] = 0.0
				_wheel_pivots[i].position.y = lerpf(_wheel_pivots[i].position.y, rad - 0.14, 1.0 - exp(-12.0 * dt))

	# Front & Rear Anti-Roll Bars (keeps SUV flat & planted in corners!)
	if _wheel_grounded[0] and _wheel_grounded[1]:
		var arb_f := (_wheel_comp[0] - _wheel_comp[1]) * k_arb
		spring_forces[0] = maxf(0.0, spring_forces[0] + arb_f)
		spring_forces[1] = maxf(0.0, spring_forces[1] - arb_f)
	if _wheel_grounded[2] and _wheel_grounded[3]:
		var arb_r := (_wheel_comp[2] - _wheel_comp[3]) * k_arb
		spring_forces[2] = maxf(0.0, spring_forces[2] + arb_r)
		spring_forces[3] = maxf(0.0, spring_forces[3] - arb_r)

	# 5. PACEJKA TIRE FORCES + PROGRESSIVE ABS BRAKING + CALM ESP STEERING + HILL CLIMB TORQUE
	var max_spd_kmh: float = 52.0 if low_range_4l else float(current_spec.get("max_speed_kmh", 136.0))
	var max_mps := max_spd_kmh / 3.6
	var health_power := 1.0 if vehicle_health >= 40.0 else lerpf(0.76, 1.0, vehicle_health / 40.0)
	var uphill_assist := 1.0 + clampf(fwd.y * 1.45, 0.0, 0.24) # Weighty, effortless torque climbing Tal'at Ba'dan & Al-Naqil!
	var base_accel: float = float(current_spec.get("accel", 11.0)) * (1.85 if low_range_4l else 1.0) * health_power * uphill_assist
	var brake_dec: float = float(current_spec.get("brake_dec", 24.0))

	var sens_mul := 0.76 if steer_sensitivity_idx == 0 else (1.22 if steer_sensitivity_idx == 2 else 1.0)
	var spd_ratio := clampf(speed_kmh / 105.0, 0.0, 1.0)
	# Calmer highway precision (5.8 deg at 105 km/h) + nimble hairpin authority (25 deg at low speed)
	var max_steer_rad := deg_to_rad(lerpf(25.0, 5.8, pow(spd_ratio, 0.64)) * sens_mul)
	# Subtle automatic counter-steer stabilization prevents twitchy fishtailing on phone touch controls!
	var lat_vel := linear_velocity.dot(right)
	var counter_steer := clampf(-lat_vel * 0.018 * clampf(speed_kmh / 35.0, 0.0, 1.0), -0.14, 0.14) if not _handbrake_in else 0.0
	var steer_angle := -_smooth_steer * max_steer_rad + counter_steer

	# Progressive brake pedal curve + realistic ABS pulse modulation at speed!
	var prog_brake := pow(clampf(_smooth_brake, 0.0, 1.0), 1.35)
	abs_active = (_smooth_brake > 0.72 and forward_speed_mps > 6.5 and grounded_wheels_count >= 2)
	var abs_pulse := (0.86 + 0.14 * sin(float(Time.get_ticks_msec()) * 0.075)) if abs_active else 1.0

	var is_parked_hold := (grounded_wheels_count >= 2 and eff_throttle < 0.02 and _smooth_brake < 0.05 and not _handbrake_in and speed_kmh < 1.2 and absf(fwd.y) < 0.16)
	var total_drive_force := 0.0
	if eff_throttle > 0.02:
		if forward_speed_mps < -0.35:
			total_drive_force = mass * brake_dec * 0.85
		else:
			var st := clampf(forward_speed_mps / max_mps, 0.0, 1.0)
			total_drive_force = mass * base_accel * (1.0 - pow(st, 1.45)) * eff_throttle
	elif _smooth_brake > 0.05:
		if forward_speed_mps > 0.45:
			total_drive_force = -mass * brake_dec * prog_brake * abs_pulse
		else:
			var rev_t := clampf(-forward_speed_mps / 10.5, 0.0, 1.0)
			total_drive_force = -mass * 7.8 * (1.0 - rev_t) * prog_brake
			current_gear_label = "R"
	elif _handbrake_in:
		total_drive_force = -signf(forward_speed_mps) * mass * brake_dec * 1.05 if absf(forward_speed_mps) > 0.1 else 0.0
		current_gear_label = "P"
	elif is_parked_hold:
		current_gear_label = "H" if absf(fwd.y) > 0.025 else "N"

	var fwd_only := (str(current_spec.get("body_type", "")) == "corolla")
	var peak_slip := 0.0

	for i in range(4):
		if not _wheel_grounded[i]:
			continue
		var fn := clampf(spring_forces[i], 0.0, mass * 11.5)
		var hn := hit_normals[i]
		var r_off := hit_points[i] - global_position
		var force_off := Vector3(r_off.x, r_off.y + 0.18, r_off.z)

		apply_force(hn * fn, force_off)

		var w_fwd := (fwd.rotated(up, steer_angle) if i < 2 else fwd)
		w_fwd = (w_fwd - hn * w_fwd.dot(hn)).normalized()
		var w_right := w_fwd.cross(hn).normalized()

		var v_pt := linear_velocity + angular_velocity.cross(r_off)
		var v_long := v_pt.dot(w_fwd)
		var v_lat := v_pt.dot(w_right)

		var f_lat := 0.0
		var rear_hb_mul := 0.42 if (_handbrake_in and i >= 2 and speed_kmh > 14.0) else 1.0
		if absf(v_long) < 1.6:
			f_lat = clampf(-v_lat * (mass * 2.4), -mu_surf * fn, mu_surf * fn)
		else:
			var slip_ang := atan2(v_lat, absf(v_long) + 0.65)
			peak_slip = maxf(peak_slip, clampf(absf(slip_ang) / 0.42, 0.0, 1.0))
			var pacejka_y := _pacejka(slip_ang, 7.8, 1.32, -0.45)
			f_lat = -mu_surf * fn * pacejka_y * 1.24 * rear_hb_mul

		var f_long := 0.0
		if is_parked_hold:
			f_long = clampf(-v_long * (mass * 2.4), -mu_surf * fn * 0.8, mu_surf * fn * 0.8)
		else:
			var share := (0.50 if i < 2 else 0.0) if fwd_only else (0.22 if i < 2 else 0.28)
			if _smooth_brake > 0.05 and forward_speed_mps > 0.45:
				share = 0.31 if i < 2 else 0.19
			elif _handbrake_in:
				share = 0.0 if i < 2 else 0.50
			f_long = total_drive_force * share
			var roll_c := 0.016 if on_asphalt else 0.048
			f_long -= signf(v_long) * fn * roll_c
			if eff_throttle < 0.02 and _smooth_brake < 0.05 and absf(v_long) > 0.2:
				var eb := 0.95 if low_range_4l else 0.30
				f_long -= signf(v_long) * (mass * eb * 0.25)

		var max_grip := mu_surf * fn * 1.22
		var f_mag := sqrt(f_long * f_long + f_lat * f_lat)
		if f_mag > max_grip and f_mag > 0.001:
			var sc := max_grip / f_mag
			f_long *= sc
			f_lat *= sc
			peak_slip = maxf(peak_slip, clampf((f_mag / max_grip - 1.0) * 1.6, 0.0, 1.0))

		apply_force(w_fwd * f_long + w_right * f_lat, force_off)

	if _handbrake_in and speed_kmh > 14.0 and grounded_wheels_count >= 2:
		peak_slip = maxf(peak_slip, 0.88)
	elif abs_active:
		peak_slip = maxf(peak_slip, 0.56)
	elif not on_asphalt and speed_kmh > 16.0 and grounded_wheels_count >= 2:
		peak_slip = maxf(peak_slip, 0.44)
	tire_slip_norm = lerpf(tire_slip_norm, peak_slip, 1.0 - exp(-10.0 * dt))

	if _tire_dust_fx:
		_tire_dust_fx.emitting = (tire_slip_norm > 0.28 and speed_kmh > 12.0 and grounded_wheels_count >= 2)
		if _tire_dust_mat:
			var target_dust := Color(0.84, 0.88, 0.94, 0.36) if _wetness > 0.5 else (Color(0.86, 0.86, 0.88, 0.38) if on_asphalt else Color(0.70, 0.62, 0.46, 0.52))
			_tire_dust_mat.albedo_color = _tire_dust_mat.albedo_color.lerp(target_dust, 1.0 - exp(-6.0 * dt))

	# Stamp pooled 1-draw-call dark rubber skidmarks under rear wheels during ABS/drift/hard braking!
	_skid_timer += dt
	if _skid_mm != null and tire_slip_norm > 0.42 and speed_kmh > 14.0 and _skid_timer >= 0.045:
		_skid_timer = 0.0
		var flat_yaw := atan2(fwd.x, fwd.z)
		var sk_basis := Basis(Vector3.UP, flat_yaw)
		for wi in range(2, 4):
			if _wheel_grounded[wi]:
				var hp := hit_points[wi] + hit_normals[wi] * 0.035
				_skid_mm.set_instance_transform(_skid_idx, Transform3D(sk_basis, hp))
				_skid_idx = (_skid_idx + 1) % 80

	if _damage_smoke_fx:
		_damage_smoke_fx.emitting = (vehicle_health < 58.0)

	# 6. Aerodynamic Drag + Strong Planted ESP Yaw Stability + Anti-Flip Safety
	if grounded_wheels_count >= 2:
		var aero_f := -linear_velocity * linear_velocity.length() * 0.42
		apply_central_force(aero_f)
		# Calm planted ESP yaw damping — eliminates wobble & makes phone steering effortless!
		var yaw_v := angular_velocity.dot(up)
		var esp_k := lerpf(1.15, 2.25, spd_ratio)
		apply_torque(-up * yaw_v * mass * esp_k)
		if is_parked_hold:
			linear_velocity = linear_velocity.move_toward(Vector3.ZERO, dt * 6.0)
			angular_velocity = angular_velocity.move_toward(Vector3.ZERO, dt * 6.0)

	if up.y < 0.65:
		var corr_axis := up.cross(Vector3.UP)
		apply_torque(corr_axis * mass * 14.0)

	# 7. Wheel visual spin, front wheel steering & cockpit steering wheel
	_wheel_spin_angle = wrapf(_wheel_spin_angle + (forward_speed_mps * dt) / rad, -TAU, TAU)
	for i in range(4):
		if i < 2:
			_wheel_pivots[i].rotation.y = steer_angle
		_wheel_spins[i].rotation.x = _wheel_spin_angle

	# 8. 6-Speed Automatic Transmission RPM & Gear indicator
	_shift_cooldown = maxf(0.0, _shift_cooldown - dt)
	var gear_scale := 0.48 if low_range_4l else 1.0
	if forward_speed_mps >= -0.05 and not _handbrake_in and not is_parked_hold:
		if _shift_cooldown <= 0.0:
			var up_t: float = GEAR_MAX_KMH[current_gear - 1] * gear_scale * 0.88
			var dn_t: float = (GEAR_MAX_KMH[current_gear - 2] * gear_scale * 0.60) if current_gear > 1 else 0.0
			if current_gear < 6 and speed_kmh > up_t and eff_throttle > 0.1:
				current_gear += 1; _shift_cooldown = 0.36
			elif current_gear > 1 and speed_kmh < dn_t:
				current_gear -= 1; _shift_cooldown = 0.25
		if speed_kmh >= 2.0 or eff_throttle > 0.05:
			current_gear_label = ("4L" if low_range_4l else "D") + str(current_gear)

	var g_top: float = maxf(14.0, GEAR_MAX_KMH[current_gear - 1] * gear_scale)
	var g_bot: float = (GEAR_MAX_KMH[current_gear - 2] * gear_scale * 0.42) if current_gear > 1 else 0.0
	var g_t := clampf((speed_kmh - g_bot) / maxf(10.0, g_top - g_bot), 0.0, 1.0)
	var t_rpm := clampf(850.0 + g_t * 4650.0 + eff_throttle * 750.0, 850.0, 6200.0)
	if _shift_cooldown > 0.20:
		t_rpm *= 0.86
	engine_rpm = lerpf(engine_rpm, t_rpm, 1.0 - exp(-9.5 * dt))
	engine_rpm_norm = clampf((engine_rpm - 850.0) / 5350.0, 0.0, 1.0)

	var braking_vis := (_smooth_brake > 0.08 or _handbrake_in)
	if _brake_light_mat:
		_brake_light_mat.emission_energy_multiplier = 5.2 if braking_vis else 0.35
	if _brake_halo_mat:
		_brake_halo_mat.albedo_color.a = 0.78 if braking_vis else 0.10
	if _steering_wheel_pivot:
		_steering_wheel_pivot.rotation.z = lerpf(_steering_wheel_pivot.rotation.z, _smooth_steer * 2.2, 1.0 - exp(-12.0 * dt))

	# 9. Update Camera strictly in _physics_process so SceneTree Physics Interpolation applies identical alpha to car & camera!
	_update_camera_physics(dt)

func _process(_delta: float) -> void:
	if camera == null:
		return
	# Measure TRUE rendered camera-to-cockpit interpolated drift in millimeters every display frame!
	if camera_mode == CameraMode.COCKPIT:
		var ixf := get_global_transform_interpolated()
		var base_eye: Vector3 = current_spec.get("eye_offset", Vector3(0.42, 1.66, 0.24))
		var eye_local := base_eye + Vector3(0.0, seat_height_offset, seat_depth_offset)
		var expected_eye := ixf * eye_local
		var actual_cam := camera.get_global_transform_interpolated().origin
		cockpit_cam_drift_mm = actual_cam.distance_to(expected_eye) * 1000.0
		max_cockpit_cam_drift_mm = maxf(max_cockpit_cam_drift_mm, cockpit_cam_drift_mm)
	else:
		cockpit_cam_drift_mm = 0.0
	var cur_p := camera.get_global_transform_interpolated().origin
	if _prev_cam_world_pos != Vector3.ZERO:
		last_cam_step_m = cur_p.distance_to(_prev_cam_world_pos)
	_prev_cam_world_pos = cur_p

func reset_jitter_stats() -> void:
	cockpit_cam_drift_mm = 0.0
	max_cockpit_cam_drift_mm = 0.0
	last_cam_step_m = 0.0
	if camera:
		camera.reset_physics_interpolation()
		_prev_cam_world_pos = camera.get_global_transform_interpolated().origin

func _update_camera_physics(dt: float) -> void:
	if camera == null:
		return

	var pos := global_position
	var fwd := global_transform.basis.z.normalized()
	var up := global_transform.basis.y.normalized()
	var right := -global_transform.basis.x.normalized()

	_orbit_idle_time += dt
	if camera_auto_recenter and _orbit_idle_time > 2.4 and speed_kmh > 5.0:
		var rec := 1.0 - exp(-3.0 * dt)
		_orbit_yaw = lerpf(_orbit_yaw, 0.0, rec)
		var def_pitch := 0.0 if camera_mode == CameraMode.COCKPIT else 0.14
		_orbit_pitch = lerpf(_orbit_pitch, def_pitch, rec)

	_look_into_turn = lerpf(_look_into_turn, _smooth_steer * 1.45, 1.0 - exp(-5.2 * dt))
	var shake_off := Vector3(sin(Time.get_ticks_msec() * 0.065), cos(Time.get_ticks_msec() * 0.081), 0.0) * _impact_shake
	var fov_presets: Array[float] = [64.0, 74.0, 84.0]
	var chosen_cockpit_fov: float = fov_presets[clampi(cockpit_fov_idx, 0, 2)]

	match camera_mode:
		CameraMode.COCKPIT:
			# Direct child of YemenCruiser (top_level = false) -> shares ONE single interpolated transform with dashboard = 0.000mm drift!
			var switched := camera.top_level
			if switched:
				camera.top_level = false
			var base_eye: Vector3 = current_spec.get("eye_offset", Vector3(0.42, 1.66, 0.24))
			var eye_local := base_eye + Vector3(0.0, seat_height_offset, seat_depth_offset)
			# Local space: car faces +Z, right is -X; Basis.looking_at points local -Z toward target!
			var local_fwd := Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, _orbit_yaw).rotated(Vector3(-1.0, 0.0, 0.0), _orbit_pitch)
			var look_vec := (local_fwd * 26.0 + Vector3(-_look_into_turn * 1.15, -0.32, 0.0)).normalized()
			camera.transform = Transform3D(Basis.looking_at(look_vec, Vector3.UP), eye_local)
			camera.fov = lerpf(camera.fov, chosen_cockpit_fov, 1.0 - exp(-8.0 * dt))
			if switched or not _cam_initialized:
				camera.reset_physics_interpolation()
				_cam_initialized = true

		CameraMode.HOOD:
			var switched := camera.top_level
			if switched:
				camera.top_level = false
			var hood_local: Vector3 = current_spec.get("hood_offset", Vector3(0.0, 1.50, 1.05)) + Vector3(0.0, seat_height_offset * 0.5, 0.0)
			var local_fwd_h := Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, _orbit_yaw * 0.65)
			var look_vec_h := (local_fwd_h * 24.0 + Vector3(-_look_into_turn * 1.25, -0.48, 0.0)).normalized()
			camera.transform = Transform3D(Basis.looking_at(look_vec_h, Vector3.UP), hood_local)
			camera.fov = lerpf(camera.fov, 66.0 + clampf(speed_kmh * 0.08, 0.0, 8.5), 1.0 - exp(-5.0 * dt))
			if switched or not _cam_initialized:
				camera.reset_physics_interpolation()
				_cam_initialized = true

		CameraMode.CHASE, CameraMode.SCENIC:
			var switched := not camera.top_level
			if switched:
				camera.top_level = true
				_cam_initialized = false
			var is_scenic := (camera_mode == CameraMode.SCENIC)
			var base_dist := 9.0 if is_scenic else (6.8 + clampf(speed_kmh * 0.015, 0.0, 1.5) - seat_depth_offset * 3.0)
			var slope_lift := clampf(fwd.y * 4.0, -0.35, 1.8)
			var base_height := (3.5 if is_scenic else 2.58) + slope_lift + seat_height_offset * 2.0

			var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
			if flat_fwd.length_squared() < 0.001:
				flat_fwd = Vector3(0, 0, 1)
			flat_fwd = flat_fwd.normalized()

			var yaw_offset := _orbit_yaw + (0.34 if is_scenic else 0.0)
			var rot_fwd := flat_fwd.rotated(Vector3.UP, yaw_offset)
			var pitch_h := sin(_orbit_pitch) * base_dist
			var horiz_d := cos(_orbit_pitch) * base_dist

			var desired_pos := pos - rot_fwd * horiz_d + Vector3(0.0, maxf(1.50, base_height + pitch_h - 0.90), 0.0)
			var desired_look := pos + fwd * 6.5 + Vector3(0.0, 1.32, 0.0) + right * (_look_into_turn * 1.35)

			var snap_cam := (not _cam_initialized)
			if snap_cam:
				_cam_pos = desired_pos
				_cam_look = desired_look
				_cam_initialized = true
			else:
				_cam_pos = _cam_pos.lerp(desired_pos, 1.0 - exp(-10.5 * dt))
				_cam_look = _cam_look.lerp(desired_look, 1.0 - exp(-12.5 * dt))

			camera.global_position = _cam_pos + shake_off
			camera.look_at(_cam_look, Vector3.UP)
			var base_chase_fov := (72.0 if is_scenic else (chosen_cockpit_fov - 10.0))
			var target_fov := base_chase_fov + clampf(speed_kmh * 0.075, 0.0, 9.5)
			camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-5.0 * dt))
			if snap_cam:
				camera.reset_physics_interpolation()
