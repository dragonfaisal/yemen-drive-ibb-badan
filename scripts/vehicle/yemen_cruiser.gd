class_name YemenCruiser
extends VehicleBody3D

## Stylized Yemeni 4x4 Expedition Cruiser (Land Cruiser / Prado feel) for Godot 4.3 Mobile:
## - True 4WD VehicleWheel3D suspension tuned for the +594m Ibb -> Ba'dan mountain climb
## - Speed-sensitive progressive steering, ESP yaw damping & smooth Cruise Control
## - Integrated panoramic 3D Cockpit interior (slim A-pillars, animated steering wheel, hood)
## - 4 Pro Camera modes (CHASE, COCKPIT, HOOD, SCENIC) + Touch Free-Look Orbit

enum CameraMode { CHASE, COCKPIT, HOOD, SCENIC }

const MAX_SPEED_KMH := 112.0
const MAX_ENGINE_FORCE := 3600.0
const MAX_BRAKE_FORCE := 78.0
const MAX_REVERSE_FORCE := 1850.0

var camera: Camera3D
var camera_mode: int = CameraMode.CHASE

var _wheels: Array[VehicleWheel3D] = []
var _interior_root: Node3D
var _steering_wheel_pivot: Node3D
var _brake_light_mat: StandardMaterial3D
var _headlights: Array[SpotLight3D] = []
var _headlight_mesh_mat: StandardMaterial3D
var headlights_on: bool = false

# Smooth control state
var _throttle_in: float = 0.0
var _brake_in: float = 0.0
var _steer_in: float = 0.0
var _smooth_throttle: float = 0.0
var _smooth_brake: float = 0.0
var _smooth_steer: float = 0.0
var _reversing: bool = false

var cruise_active: bool = false
var cruise_target_kmh: float = 55.0

# Telemetry exposed to HUD & Audio
var speed_kmh: float = 0.0
var forward_speed_mps: float = 0.0
var current_gear_label: String = "D"
var engine_rpm_norm: float = 0.15

# Pro Camera state
var _cam_pos: Vector3 = Vector3.ZERO
var _cam_look: Vector3 = Vector3.ZERO
var _cam_initialized: bool = false
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = 0.18
var _orbit_idle_time: float = 10.0
var _look_into_turn: float = 0.0

func _ready() -> void:
	mass = 1880.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.36, 0.08)
	linear_damp = 0.06
	angular_damp = 1.65
	continuous_cd = true

	_build_collision_hull()
	_build_wheels()
	_build_exterior_mesh()
	_build_cockpit_interior()
	_build_camera()
	_apply_camera_visibility()

func _build_collision_hull() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.92, 1.05, 4.45)
	col.shape = box
	col.position = Vector3(0.0, 0.98, 0.0)
	add_child(col)

func _build_wheels() -> void:
	# Godot VehicleBody3D drives forward along +Z; +X is driver's left, -X is driver's right
	var specs := [
		["WheelFL", Vector3(0.92, 0.48, 1.44), true],
		["WheelFR", Vector3(-0.92, 0.48, 1.44), true],
		["WheelRL", Vector3(0.92, 0.48, -1.42), false],
		["WheelRR", Vector3(-0.92, 0.48, -1.42), false],
	]

	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.11, 0.12, 0.13)
	tire_mat.roughness = 0.88

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.80, 0.82, 0.85)
	rim_mat.metallic = 0.85
	rim_mat.roughness = 0.24

	var tire_mesh := CylinderMesh.new()
	tire_mesh.top_radius = 0.42
	tire_mesh.bottom_radius = 0.42
	tire_mesh.height = 0.30
	tire_mesh.radial_segments = 18
	tire_mesh.material = tire_mat

	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = 0.24
	rim_mesh.bottom_radius = 0.24
	rim_mesh.height = 0.32
	rim_mesh.radial_segments = 12
	rim_mesh.material = rim_mat

	for spec in specs:
		var w := VehicleWheel3D.new()
		w.name = spec[0]
		w.position = spec[1]
		w.use_as_steering = spec[2]
		w.use_as_traction = true # True 4WD for Ibb -> Ba'dan mountain climbs
		w.wheel_radius = 0.42
		w.wheel_rest_length = 0.22
		w.wheel_friction_slip = 3.35
		w.wheel_roll_influence = 0.12
		w.suspension_travel = 0.28
		w.suspension_stiffness = 46.0
		w.suspension_max_force = 16000.0
		w.damping_compression = 3.4
		w.damping_relaxation = 4.0

		var tire_mi := MeshInstance3D.new()
		tire_mi.mesh = tire_mesh
		tire_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		w.add_child(tire_mi)

		var rim_mi := MeshInstance3D.new()
		rim_mi.mesh = rim_mesh
		rim_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		w.add_child(rim_mi)

		add_child(w)
		_wheels.append(w)

func _build_exterior_mesh() -> void:
	var root := Node3D.new()
	root.name = "ExteriorBody"
	add_child(root)

	# Iconic Pearl-White Yemeni Land Cruiser body paint with glossy clearcoat reflection
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.95, 0.94, 0.91)
	paint.metallic = 0.22
	paint.roughness = 0.20
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.92
	paint.clearcoat_roughness = 0.08

	# Classic Gulf/Yemen Desert-Gold side body stripe
	var gold_stripe := StandardMaterial3D.new()
	gold_stripe.albedo_color = Color(0.76, 0.56, 0.24)
	gold_stripe.metallic = 0.55
	gold_stripe.roughness = 0.30

	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.14, 0.15, 0.17)
	trim.roughness = 0.82

	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.88, 0.90, 0.92)
	chrome.metallic = 0.92
	chrome.roughness = 0.14

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.09, 0.14, 0.18, 0.72)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.55
	glass.roughness = 0.08

	_headlight_mesh_mat = StandardMaterial3D.new()
	_headlight_mesh_mat.albedo_color = Color(1.0, 0.97, 0.88)
	_headlight_mesh_mat.emission_enabled = true
	_headlight_mesh_mat.emission = Color(1.0, 0.94, 0.78)
	_headlight_mesh_mat.emission_energy_multiplier = 1.4

	_brake_light_mat = StandardMaterial3D.new()
	_brake_light_mat.albedo_color = Color(0.72, 0.09, 0.09)
	_brake_light_mat.emission_enabled = true
	_brake_light_mat.emission = Color(1.0, 0.14, 0.08)
	_brake_light_mat.emission_energy_multiplier = 0.9

	# Lower chassis body & sculpted hood (+Z forward)
	_add_box(root, Vector3(1.94, 0.66, 4.46), Vector3(0.0, 0.86, 0.0), paint)
	_add_box(root, Vector3(1.86, 0.22, 1.55), Vector3(0.0, 1.24, 1.38), paint) # Raised hood
	_add_box(root, Vector3(1.98, 0.10, 3.80), Vector3(0.0, 0.88, -0.05), gold_stripe) # Heritage side stripe

	# Front & rear off-road bumpers + grille
	_add_box(root, Vector3(2.00, 0.34, 0.32), Vector3(0.0, 0.66, 2.26), trim)
	_add_box(root, Vector3(2.00, 0.32, 0.28), Vector3(0.0, 0.66, -2.24), trim)
	_add_box(root, Vector3(1.18, 0.34, 0.10), Vector3(0.0, 0.96, 2.25), chrome)

	# Upper SUV Cabin + tinted glass band
	_add_box(root, Vector3(1.76, 0.68, 2.48), Vector3(0.0, 1.54, -0.44), paint)
	_add_box(root, Vector3(1.80, 0.44, 2.30), Vector3(0.0, 1.54, -0.44), glass)

	# Expedition Roof Rack
	_add_box(root, Vector3(1.52, 0.07, 1.95), Vector3(0.0, 1.93, -0.52), trim)
	for sx in [-0.72, 0.72]:
		_add_box(root, Vector3(0.06, 0.11, 1.95), Vector3(sx, 1.97, -0.52), trim)

	# Rear door-mounted spare tire (signature Yemeni 4x4 look!)
	var spare := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.40; sm.bottom_radius = 0.40; sm.height = 0.24; sm.radial_segments = 16
	sm.material = trim
	spare.mesh = sm
	spare.position = Vector3(-0.22, 1.06, -2.35)
	spare.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	root.add_child(spare)

	# Side mirrors
	for sx in [-1.05, 1.05]:
		_add_box(root, Vector3(0.22, 0.16, 0.14), Vector3(sx, 1.36, 0.68), trim)

	# Headlights (+Z front) + SpotLight3D beams for Ibb fog
	for sx in [-0.72, 0.72]:
		_add_box(root, Vector3(0.32, 0.18, 0.09), Vector3(sx, 1.00, 2.25), _headlight_mesh_mat)
		var spot := SpotLight3D.new()
		spot.position = Vector3(sx, 1.00, 2.32)
		# SpotLight3D shines along local -Z, so rotate 180 deg around Y to shine forward (+Z)
		spot.rotation_degrees = Vector3(-8.0, 180.0, 0.0)
		spot.light_color = Color(1.0, 0.96, 0.86)
		spot.light_energy = 4.5
		spot.spot_range = 65.0
		spot.spot_angle = 36.0
		spot.visible = false
		add_child(spot)
		_headlights.append(spot)

	# Brake / Taillights (-Z rear)
	for sx in [-0.76, 0.76]:
		_add_box(root, Vector3(0.28, 0.24, 0.08), Vector3(sx, 1.02, -2.24), _brake_light_mat)

func _build_cockpit_interior() -> void:
	# Clean panoramic 3D interior shown in COCKPIT mode (slim A-pillars, matte dash, rotating wheel)
	_interior_root = Node3D.new()
	_interior_root.name = "CockpitInterior"
	add_child(_interior_root)

	var dash_mat := StandardMaterial3D.new()
	dash_mat.albedo_color = Color(0.14, 0.15, 0.17)
	dash_mat.roughness = 0.84

	var wood_trim := StandardMaterial3D.new()
	wood_trim.albedo_color = Color(0.36, 0.22, 0.13)
	wood_trim.roughness = 0.35

	var cluster_glow := StandardMaterial3D.new()
	cluster_glow.albedo_color = Color(0.12, 0.22, 0.26)
	cluster_glow.emission_enabled = true
	cluster_glow.emission = Color(0.26, 0.86, 0.72)
	cluster_glow.emission_energy_multiplier = 1.35

	# Matte dashboard shelf & wood inlay (+Z is ahead of driver)
	_add_box(_interior_root, Vector3(1.66, 0.24, 0.56), Vector3(0.0, 1.20, 0.72), dash_mat)
	_add_box(_interior_root, Vector3(1.56, 0.05, 0.06), Vector3(0.0, 1.24, 0.45), wood_trim)

	# Glowing digital instrument cluster ahead of left-hand driver (+X = left)
	_add_box(_interior_root, Vector3(0.42, 0.14, 0.05), Vector3(0.44, 1.31, 0.56), dash_mat)
	_add_box(_interior_root, Vector3(0.36, 0.09, 0.04), Vector3(0.44, 1.31, 0.53), cluster_glow)

	# Slim windshield A-pillars pushed wide so >78% of screen is open scenic Ibb mountains
	for sx in [-0.82, 0.82]:
		var p := _add_box(_interior_root, Vector3(0.055, 0.62, 0.06), Vector3(sx, 1.56, 0.66), dash_mat)
		p.rotation_degrees = Vector3(-24.0, 0.0, 0.0)
	_add_box(_interior_root, Vector3(1.70, 0.06, 0.08), Vector3(0.0, 1.84, 0.52), dash_mat)
	# Rear-view mirror
	_add_box(_interior_root, Vector3(0.24, 0.065, 0.04), Vector3(0.0, 1.74, 0.56), dash_mat)

	# Rotating 3D Steering Wheel (left-hand drive: x = +0.44)
	_steering_wheel_pivot = Node3D.new()
	_steering_wheel_pivot.position = Vector3(0.44, 1.26, 0.36)
	_steering_wheel_pivot.rotation_degrees = Vector3(18.0, 0.0, 0.0)
	_interior_root.add_child(_steering_wheel_pivot)

	var wheel_ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.145
	torus.outer_radius = 0.175
	torus.rings = 18
	torus.ring_segments = 10
	torus.material = dash_mat
	wheel_ring.mesh = torus
	wheel_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_steering_wheel_pivot.add_child(wheel_ring)

	# Steering spokes & center hub
	_add_box(_steering_wheel_pivot, Vector3(0.29, 0.03, 0.025), Vector3(0.0, -0.02, 0.0), dash_mat)
	_add_box(_steering_wheel_pivot, Vector3(0.035, 0.14, 0.025), Vector3(0.0, -0.08, 0.0), dash_mat)
	_add_box(_steering_wheel_pivot, Vector3(0.11, 0.09, 0.04), Vector3(0.0, 0.0, 0.0), wood_trim)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "VehicleCamera"
	camera.top_level = true
	camera.fov = 66.0
	camera.near = 0.12
	camera.far = 2600.0
	camera.current = true
	add_child(camera)

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	return mi

func set_controls(throttle: float, brake: float, steer: float) -> void:
	_throttle_in = clampf(throttle, 0.0, 1.0)
	_brake_in = clampf(brake, 0.0, 1.0)
	_steer_in = clampf(steer, -1.0, 1.0)
	if _brake_in > 0.12 and cruise_active:
		cruise_active = false

func toggle_cruise() -> bool:
	if cruise_active:
		cruise_active = false
	else:
		cruise_target_kmh = clampf(maxf(speed_kmh, 42.0), 35.0, 85.0)
		cruise_active = true
	return cruise_active

func toggle_headlights() -> bool:
	headlights_on = not headlights_on
	for spot in _headlights:
		spot.visible = headlights_on
	if _headlight_mesh_mat:
		_headlight_mesh_mat.emission_energy_multiplier = 4.2 if headlights_on else 1.4
	return headlights_on

func cycle_camera() -> String:
	camera_mode = (camera_mode + 1) % 4
	_orbit_yaw = 0.0
	_orbit_pitch = 0.18
	_apply_camera_visibility()
	match camera_mode:
		CameraMode.CHASE: return "خلفية"
		CameraMode.COCKPIT: return "الداخلية"
		CameraMode.HOOD: return "الكبوت"
		_: return "سينمائية"

func _apply_camera_visibility() -> void:
	if _interior_root:
		_interior_root.visible = (camera_mode == CameraMode.COCKPIT)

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
	# Place cleanly in right-hand climbing lane, +0.9m above asphalt so suspension settles softly
	var spawn_pos := rp + right * 2.1 + Vector3(0.0, 0.92, 0.0)
	global_position = spawn_pos
	# look_at points -Z toward target; looking at (spawn_pos - fwd) aligns +Z with fwd!
	look_at(spawn_pos - fwd, Vector3.UP)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	cruise_active = false
	_orbit_yaw = 0.0
	_orbit_pitch = 0.18
	_cam_initialized = false

func reset_to_nearest_road(world: YemenWorld) -> void:
	if world == null:
		return
	var idx := world.find_nearest_road_index(global_position)
	place_on_road(world, idx)

func _physics_process(delta: float) -> void:
	var fwd := global_transform.basis.z.normalized()
	forward_speed_mps = linear_velocity.dot(fwd)
	speed_kmh = absf(forward_speed_mps) * 3.6

	# Smooth pedal tip-in for buttery mobile feel
	var pedal_rate := 1.0 - exp(-9.5 * delta)
	_smooth_throttle = lerpf(_smooth_throttle, _throttle_in, pedal_rate)
	_smooth_brake = lerpf(_smooth_brake, _brake_in, pedal_rate)

	# Progressive steering smoothing
	var steer_rate := 1.0 - exp(-7.5 * delta)
	_smooth_steer = lerpf(_smooth_steer, _steer_in, steer_rate)

	# Speed-sensitive steering angle: agile ~25 deg at low speed, rock-solid ~6 deg at highway speed
	var speed_t := clampf(speed_kmh / 100.0, 0.0, 1.0)
	var max_steer_rad := lerpf(deg_to_rad(25.0), deg_to_rad(6.2), speed_t)
	# Positive steer_in = RIGHT -> Godot VehicleBody3D needs negative steering to turn toward -X (right)
	steering = -_smooth_steer * max_steer_rad

	# Cruise control PID-like throttle assist
	var eff_throttle := _smooth_throttle
	if cruise_active and _smooth_brake < 0.05:
		var err := (cruise_target_kmh - speed_kmh) / 18.0
		eff_throttle = maxf(eff_throttle, clampf(err + 0.34, 0.0, 0.92))

	# Drive / Brake / Smooth Reverse state machine
	var drive_force := 0.0
	var brake_force := 0.0

	if _smooth_brake > 0.08:
		if forward_speed_mps > 0.8 and not _reversing:
			brake_force = _smooth_brake * MAX_BRAKE_FORCE
			current_gear_label = "D"
		else:
			_reversing = true
			if speed_kmh < 28.0:
				drive_force = -_smooth_brake * MAX_REVERSE_FORCE
			current_gear_label = "R"
	else:
		if eff_throttle > 0.04 or forward_speed_mps >= -0.3:
			_reversing = false
		if eff_throttle > 0.02:
			# Climbing torque assist on steep Ibb -> Ba'dan mountain grades
			var grade := clampf(fwd.y, 0.0, 0.45)
			var torque_boost := 1.0 + grade * 1.45
			var speed_factor := clampf(1.0 - pow(speed_kmh / MAX_SPEED_KMH, 1.65), 0.0, 1.0)
			drive_force = eff_throttle * MAX_ENGINE_FORCE * torque_boost * speed_factor
			current_gear_label = "D"
		else:
			# Gentle engine braking / coasting
			brake_force = 3.2 if speed_kmh > 1.5 else 10.0
			current_gear_label = "N" if speed_kmh < 1.0 else "D"

	engine_force = drive_force
	brake = brake_force

	# Gentle ESP yaw & lateral stability damping so the cruiser feels heavy and planted
	if speed_kmh > 8.0 and _is_any_wheel_grounded():
		var right_axis := global_transform.basis.x.normalized()
		var lat_vel := linear_velocity.dot(right_axis)
		apply_central_force(-right_axis * lat_vel * 240.0)
		angular_velocity.y *= maxf(0.0, 1.0 - delta * 1.8)

	# Anti-flip gentle recovery if rolled past 72 degrees
	if global_transform.basis.y.y < 0.25 and speed_kmh < 6.0:
		var up_torque := global_transform.basis.y.cross(Vector3.UP)
		apply_torque(up_torque * 4200.0)

	# Visual feedback: brake lights & rotating cockpit steering wheel
	if _brake_light_mat:
		_brake_light_mat.emission_energy_multiplier = 4.2 if (_smooth_brake > 0.1) else 0.9
	if _steering_wheel_pivot:
		_steering_wheel_pivot.rotation.z = lerpf(_steering_wheel_pivot.rotation.z, _smooth_steer * 1.85, 1.0 - exp(-12.0 * delta))

	# Smooth 5-speed automatic RPM simulation for audio
	var gear_speed := fmod(speed_kmh, 24.0) / 24.0
	var target_rpm := clampf(0.14 + gear_speed * 0.56 + eff_throttle * 0.24, 0.14, 0.96)
	engine_rpm_norm = lerpf(engine_rpm_norm, target_rpm, 1.0 - exp(-6.0 * delta))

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

	# Auto-recenter free-look orbit smoothly after 2.5s while moving
	_orbit_idle_time += delta
	if _orbit_idle_time > 2.5 and speed_kmh > 6.0:
		var recenter := 1.0 - exp(-2.4 * delta)
		_orbit_yaw = lerpf(_orbit_yaw, 0.0, recenter)
		_orbit_pitch = lerpf(_orbit_pitch, 0.18, recenter)

	# Subtle apex look-into-turn anticipation
	_look_into_turn = lerpf(_look_into_turn, _smooth_steer * 1.65, 1.0 - exp(-4.8 * delta))

	var fwd := global_transform.basis.z.normalized()
	var up := global_transform.basis.y.normalized()
	var right := -global_transform.basis.x.normalized() # Driver's geometric right (-X)

	match camera_mode:
		CameraMode.COCKPIT:
			# Driver's eye position (left-hand drive x = +0.44) with horizon cushioning
			var eye := global_position + global_transform.basis * Vector3(0.44, 1.56, 0.04)
			var look_target := eye + fwd * 18.0 + right * (_look_into_turn * 1.45) - Vector3(0.0, 0.4, 0.0)
			camera.global_position = eye
			camera.look_at(look_target, up.lerp(Vector3.UP, 0.65).normalized())
			camera.fov = lerpf(camera.fov, 68.0, 1.0 - exp(-6.0 * delta))

		CameraMode.HOOD:
			var hood_pos := global_position + global_transform.basis * Vector3(0.0, 1.56, 0.88)
			var look_target := hood_pos + fwd * 22.0 + right * (_look_into_turn * 1.2) - Vector3(0.0, 0.6, 0.0)
			camera.global_position = hood_pos
			camera.look_at(look_target, Vector3.UP)
			camera.fov = lerpf(camera.fov, 66.0 + clampf(speed_kmh * 0.08, 0.0, 8.0), 1.0 - exp(-5.0 * delta))

		CameraMode.CHASE, CameraMode.SCENIC:
			var is_scenic := (camera_mode == CameraMode.SCENIC)
			var base_dist := 9.2 if is_scenic else (6.9 + clampf(speed_kmh * 0.016, 0.0, 1.6))
			# Slope-aware crest lift so you clearly see over steep Ibb hilltops
			var slope_lift := clampf(fwd.y * 4.2, -0.5, 1.9)
			var base_height := (3.6 if is_scenic else 2.65) + slope_lift

			var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
			if flat_fwd.length_squared() < 0.001:
				flat_fwd = Vector3(0, 0, 1)
			flat_fwd = flat_fwd.normalized()

			var yaw_offset := _orbit_yaw + (0.36 if is_scenic else 0.0)
			var rot_fwd := flat_fwd.rotated(Vector3.UP, yaw_offset)
			var pitch_h := sin(_orbit_pitch) * base_dist
			var horiz_d := cos(_orbit_pitch) * base_dist

			var desired_pos := global_position - rot_fwd * horiz_d + Vector3(0.0, maxf(1.5, base_height + pitch_h - 1.1), 0.0)
			var desired_look := global_position + fwd * 5.2 + Vector3(0.0, 1.35, 0.0) + right * (_look_into_turn * 1.35)

			if not _cam_initialized:
				_cam_pos = desired_pos
				_cam_look = desired_look
				_cam_initialized = true
			else:
				var pos_a := 1.0 - exp(-7.2 * delta)
				var look_a := 1.0 - exp(-9.0 * delta)
				_cam_pos = _cam_pos.lerp(desired_pos, pos_a)
				_cam_look = _cam_look.lerp(desired_look, look_a)

			camera.global_position = _cam_pos
			camera.look_at(_cam_look, Vector3.UP)
			var target_fov := (72.0 if is_scenic else 64.0) + clampf(speed_kmh * 0.10, 0.0, 11.0)
			camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-4.5 * delta))
