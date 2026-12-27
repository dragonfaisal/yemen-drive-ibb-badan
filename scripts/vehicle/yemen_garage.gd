class_name YemenGarage
extends RefCounted

## Complete 6-Car Yemeni Famous Vehicles Garage Pack with realistic full-size SUV/Pickup proportions
## and wide-stance sculpted 3D alloy/off-road wheels (NEVER pinched, NEVER stubby cartoon toys!):
## 0: تويوتا شاص 79 (Desert Beige + Gulf Heritage Stripe + Bed Cage + Snorkel + Spare Tire)
## 1: تويوتا حبة وربع (Pearl White + Gold-Red 70 Stripe + Short Wheelbase + Rear Spare)
## 2: لاندكروزر صالون GXR (Metallic Pearl White + Chrome Grille + VIP Tinted Glass)
## 3: تويوتا هايلوكس دبل (Metallic Silver + Red Hilux Stripes + Double Cab + Roll Bar)
## 4: باص هايس - الفرزة (White + Yemen Transit Blue Stripe + Panoramic Roof Rack)
## 5: تويوتا كورولا (Sleek Silver-White Sedan)

static func get_specs() -> Array[Dictionary]:
	return [
		{
			"id": "shas79", "name": "تويوتا شاص 79", "subtitle": "ملك الجبال والنقيل • دبل 4L",
			"body_type": "shas", "wheel_glb": "res://assets/models/cars/wheel_offroad.glb",
			"paint": Color(0.84, 0.75, 0.58), "stripe": Color(0.76, 0.16, 0.14),
			"max_speed_kmh": 132.0, "accel": 10.8, "brake_dec": 24.0, "grip": 9.5,
			"wheelbase_f": 1.56, "wheelbase_r": -1.52, "track_x": 0.96, "wheel_radius": 0.44,
			"engine_pitch": 0.88, "horn_freq": 370.0,
			"eye_offset": Vector3(0.44, 1.52, -0.02), "hood_offset": Vector3(0.0, 1.50, 1.05), "is_van": false,
		},
		{
			"id": "rube70", "name": "تويوتا حبة وربع", "subtitle": "رشاقة أسطورية في منعطفات الضوج",
			"body_type": "rube", "wheel_glb": "res://assets/models/cars/wheel_offroad.glb",
			"paint": Color(0.96, 0.95, 0.92), "stripe": Color(0.82, 0.56, 0.16),
			"max_speed_kmh": 138.0, "accel": 12.2, "brake_dec": 26.0, "grip": 10.5,
			"wheelbase_f": 1.28, "wheelbase_r": -1.26, "track_x": 0.94, "wheel_radius": 0.43,
			"engine_pitch": 1.02, "horn_freq": 420.0,
			"eye_offset": Vector3(0.44, 1.52, -0.02), "hood_offset": Vector3(0.0, 1.48, 0.88), "is_van": false,
		},
		{
			"id": "salon_gxr", "name": "لاندكروزر صالون GXR", "subtitle": "فخامة وثبات عالي • محرك V8 ناعم",
			"body_type": "salon", "wheel_glb": "res://assets/models/cars/wheel_sport.glb",
			"paint": Color(0.95, 0.96, 0.98), "stripe": Color(0.72, 0.62, 0.36),
			"max_speed_kmh": 156.0, "accel": 13.0, "brake_dec": 27.0, "grip": 11.0,
			"wheelbase_f": 1.50, "wheelbase_r": -1.48, "track_x": 1.00, "wheel_radius": 0.43,
			"engine_pitch": 0.80, "horn_freq": 400.0,
			"eye_offset": Vector3(0.44, 1.52, -0.02), "hood_offset": Vector3(0.0, 1.54, 1.00), "is_van": false,
		},
		{
			"id": "hilux4x4", "name": "تويوتا هايلوكس دبل", "subtitle": "سريعة وعملية • نجمة طرق اليمن",
			"body_type": "hilux", "wheel_glb": "res://assets/models/cars/wheel_offroad.glb",
			"paint": Color(0.78, 0.81, 0.85), "stripe": Color(0.84, 0.20, 0.14),
			"max_speed_kmh": 144.0, "accel": 11.8, "brake_dec": 26.0, "grip": 10.2,
			"wheelbase_f": 1.52, "wheelbase_r": -1.50, "track_x": 0.94, "wheel_radius": 0.41,
			"engine_pitch": 1.08, "horn_freq": 445.0,
			"eye_offset": Vector3(0.44, 1.52, -0.02), "hood_offset": Vector3(0.0, 1.44, 0.98), "is_van": false,
		},
		{
			"id": "hiace_bus", "name": "باص هايس (الفرزة)", "subtitle": "خط إب - بعدان • رؤية بانورامية",
			"body_type": "hiace", "wheel_glb": "res://assets/models/cars/wheel_sport.glb",
			"paint": Color(0.95, 0.96, 0.97), "stripe": Color(0.14, 0.42, 0.68),
			"max_speed_kmh": 122.0, "accel": 9.8, "brake_dec": 22.0, "grip": 9.2,
			"wheelbase_f": 1.44, "wheelbase_r": -1.44, "track_x": 0.92, "wheel_radius": 0.39,
			"engine_pitch": 0.92, "horn_freq": 345.0,
			"eye_offset": Vector3(0.44, 1.60, 0.78), "hood_offset": Vector3(0.0, 1.62, 2.02), "is_van": true,
		},
		{
			"id": "corolla", "name": "تويوتا كورولا", "subtitle": "خفيفة وسلسة • قيادة هادئة وممتعة",
			"body_type": "corolla", "wheel_glb": "res://assets/models/cars/wheel_sport.glb",
			"paint": Color(0.90, 0.92, 0.94), "stripe": Color(0.22, 0.24, 0.28),
			"max_speed_kmh": 160.0, "accel": 12.6, "brake_dec": 28.0, "grip": 11.4,
			"wheelbase_f": 1.34, "wheelbase_r": -1.34, "track_x": 0.88, "wheel_radius": 0.36,
			"engine_pitch": 1.16, "horn_freq": 460.0,
			"eye_offset": Vector3(0.44, 1.50, -0.02), "hood_offset": Vector3(0.0, 1.24, 0.92), "is_van": false,
		},
	]

static func build_exterior(root: Node3D, spec: Dictionary) -> Dictionary:
	for c in root.get_children():
		c.queue_free()

	var paint := StandardMaterial3D.new()
	paint.albedo_color = spec["paint"]
	paint.metallic = 0.32
	paint.roughness = 0.18
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.95
	paint.clearcoat_roughness = 0.08

	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = spec["stripe"]
	stripe.metallic = 0.42; stripe.roughness = 0.26

	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.12, 0.13, 0.15); trim.roughness = 0.84

	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.90, 0.92, 0.95); chrome.metallic = 0.94; chrome.roughness = 0.12

	var bed_wood := StandardMaterial3D.new()
	bed_wood.albedo_color = Color(0.32, 0.22, 0.14); bed_wood.roughness = 0.86

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.06, 0.10, 0.14, 0.82)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.72; glass.roughness = 0.06

	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.97, 0.88); head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.94, 0.78); head_mat.emission_energy_multiplier = 1.6

	var brake_mat := StandardMaterial3D.new()
	brake_mat.albedo_color = Color(0.76, 0.09, 0.09); brake_mat.emission_enabled = true
	brake_mat.emission = Color(1.0, 0.14, 0.08); brake_mat.emission_energy_multiplier = 0.95

	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Color(0.96, 0.96, 0.92); plate_mat.roughness = 0.45

	var body_type: String = str(spec["body_type"])
	var front_z := 2.42
	var rear_z := -2.42
	var light_y := 0.94

	match body_type:
		"shas":
			front_z = 2.48; rear_z = -2.48; light_y = 0.98
			_box(root, Vector3(1.92, 0.58, 4.92), Vector3(0.0, 0.88, 0.0), paint)
			_box(root, Vector3(1.82, 0.22, 1.58), Vector3(0.0, 1.24, 1.62), paint) # Hood
			_box(root, Vector3(1.96, 0.10, 4.30), Vector3(0.0, 0.92, 0.0), stripe)
			# Single cab + angled windshield + side glass
			_box(root, Vector3(1.78, 0.68, 1.38), Vector3(0.0, 1.50, 0.20), paint)
			_box(root, Vector3(1.82, 0.44, 1.18), Vector3(0.0, 1.50, 0.20), glass)
			# Pickup bed + iconic Yemeni steel cage rails (شبك الشاص) + snorkel
			_box(root, Vector3(1.66, 0.08, 2.02), Vector3(0.0, 0.84, -1.42), bed_wood)
			var rail_xs: Array[float] = [-0.88, 0.88]
			for sx in rail_xs:
				_box(root, Vector3(0.07, 0.54, 2.04), Vector3(sx, 1.44, -1.42), chrome)
				_box(root, Vector3(0.05, 0.05, 2.04), Vector3(sx, 1.72, -1.42), chrome)
			_box(root, Vector3(1.80, 0.07, 0.07), Vector3(0.0, 1.74, -0.44), chrome)
			_box(root, Vector3(0.10, 0.78, 0.10), Vector3(-0.94, 1.48, 0.78), trim) # Snorkel
			_cyl(root, 0.40, 0.24, Vector3(0.0, 1.18, -0.78), Vector3(90, 0, 0), trim)
			_box(root, Vector3(2.02, 0.34, 0.30), Vector3(0.0, 0.68, front_z), trim)
			_box(root, Vector3(1.26, 0.34, 0.10), Vector3(0.0, 0.98, front_z - 0.04), chrome)
			_box(root, Vector3(1.98, 0.28, 0.24), Vector3(0.0, 0.68, rear_z), trim)

		"rube":
			front_z = 2.06; rear_z = -2.04; light_y = 0.94
			_box(root, Vector3(1.90, 0.60, 4.06), Vector3(0.0, 0.86, 0.0), paint)
			_box(root, Vector3(1.80, 0.22, 1.38), Vector3(0.0, 1.24, 1.26), paint)
			_box(root, Vector3(1.94, 0.10, 3.45), Vector3(0.0, 0.88, -0.02), stripe)
			_box(root, Vector3(1.76, 0.68, 2.26), Vector3(0.0, 1.48, -0.46), paint)
			_box(root, Vector3(1.80, 0.44, 2.08), Vector3(0.0, 1.48, -0.46), glass)
			_box(root, Vector3(1.50, 0.06, 1.75), Vector3(0.0, 1.86, -0.52), trim)
			_box(root, Vector3(1.20, 0.08, 0.10), Vector3(0.0, 1.87, 0.56), head_mat)
			_cyl(root, 0.40, 0.24, Vector3(-0.24, 1.04, rear_z - 0.12), Vector3(90, 0, 0), trim)
			_box(root, Vector3(1.98, 0.34, 0.28), Vector3(0.0, 0.66, front_z), trim)
			_box(root, Vector3(1.18, 0.34, 0.10), Vector3(0.0, 0.96, front_z - 0.04), chrome)
			_box(root, Vector3(1.96, 0.30, 0.24), Vector3(0.0, 0.66, rear_z), trim)

		"salon":
			front_z = 2.42; rear_z = -2.38; light_y = 0.96
			_box(root, Vector3(2.04, 0.68, 4.78), Vector3(0.0, 0.86, 0.0), paint)
			_box(root, Vector3(1.96, 0.22, 1.62), Vector3(0.0, 1.28, 1.48), paint)
			_box(root, Vector3(2.08, 0.08, 3.90), Vector3(0.0, 0.82, -0.02), stripe)
			var step_xs: Array[float] = [-1.06, 1.06]
			for sx in step_xs:
				_box(root, Vector3(0.18, 0.06, 2.30), Vector3(sx, 0.52, -0.05), trim)
			_box(root, Vector3(1.88, 0.68, 2.86), Vector3(0.0, 1.52, -0.52), paint)
			_box(root, Vector3(1.92, 0.46, 2.66), Vector3(0.0, 1.52, -0.52), glass)
			_box(root, Vector3(2.04, 0.34, 0.26), Vector3(0.0, 0.64, front_z), paint)
			_box(root, Vector3(1.38, 0.44, 0.12), Vector3(0.0, 0.98, front_z - 0.03), chrome)
			_box(root, Vector3(2.04, 0.34, 0.26), Vector3(0.0, 0.64, rear_z), paint)

		"hilux":
			front_z = 2.40; rear_z = -2.42; light_y = 0.90
			_box(root, Vector3(1.90, 0.58, 4.78), Vector3(0.0, 0.82, 0.0), paint)
			_box(root, Vector3(1.80, 0.20, 1.48), Vector3(0.0, 1.18, 1.55), paint)
			_box(root, Vector3(1.94, 0.10, 4.05), Vector3(0.0, 0.86, 0.0), stripe)
			_box(root, Vector3(1.78, 0.62, 1.92), Vector3(0.0, 1.42, 0.06), paint)
			_box(root, Vector3(1.82, 0.42, 1.72), Vector3(0.0, 1.42, 0.06), glass)
			_box(root, Vector3(1.66, 0.08, 1.46), Vector3(0.0, 0.82, -1.62), trim)
			var rb_xs: Array[float] = [-0.82, 0.82]
			for sx in rb_xs:
				_box(root, Vector3(0.08, 0.56, 0.08), Vector3(sx, 1.38, -1.04), trim)
			_box(root, Vector3(1.72, 0.08, 0.08), Vector3(0.0, 1.64, -1.04), trim)
			_box(root, Vector3(1.94, 0.32, 0.26), Vector3(0.0, 0.62, front_z), trim)
			_box(root, Vector3(1.22, 0.34, 0.10), Vector3(0.0, 0.92, front_z - 0.04), chrome)
			_box(root, Vector3(1.92, 0.28, 0.24), Vector3(0.0, 0.62, rear_z), trim)

		"hiace":
			front_z = 2.34; rear_z = -2.36; light_y = 0.92
			_box(root, Vector3(1.88, 0.80, 4.68), Vector3(0.0, 0.90, 0.0), paint)
			_box(root, Vector3(1.92, 0.16, 4.62), Vector3(0.0, 0.98, 0.0), stripe)
			_box(root, Vector3(1.84, 0.84, 4.42), Vector3(0.0, 1.70, -0.04), paint)
			_box(root, Vector3(1.88, 0.54, 4.18), Vector3(0.0, 1.66, 0.04), glass)
			_box(root, Vector3(1.60, 0.08, 3.20), Vector3(0.0, 2.16, -0.25), chrome)
			_box(root, Vector3(1.90, 0.30, 0.24), Vector3(0.0, 0.62, front_z), trim)
			_box(root, Vector3(1.26, 0.24, 0.08), Vector3(0.0, 0.94, front_z - 0.03), chrome)
			_box(root, Vector3(1.88, 0.28, 0.22), Vector3(0.0, 0.62, rear_z), trim)

		_: # "corolla"
			front_z = 2.24; rear_z = -2.24; light_y = 0.78
			_box(root, Vector3(1.82, 0.50, 4.46), Vector3(0.0, 0.70, 0.0), paint)
			_box(root, Vector3(1.74, 0.14, 1.32), Vector3(0.0, 1.00, 1.46), paint)
			_box(root, Vector3(1.66, 0.52, 2.08), Vector3(0.0, 1.22, -0.14), paint)
			_box(root, Vector3(1.70, 0.36, 1.88), Vector3(0.0, 1.22, -0.14), glass)
			_box(root, Vector3(1.84, 0.24, 0.24), Vector3(0.0, 0.52, front_z), paint)
			_box(root, Vector3(1.16, 0.24, 0.08), Vector3(0.0, 0.76, front_z - 0.03), chrome)
			_box(root, Vector3(1.84, 0.24, 0.24), Vector3(0.0, 0.52, rear_z), paint)

	# Side mirrors, Yemen license plate, headlights (+Z) & brake lights (-Z)
	var mirror_z := 1.48 if body_type == "hiace" else 0.72
	var m_xs: Array[float] = [-1.06, 1.06]
	for sx in m_xs:
		_box(root, Vector3(0.20, 0.14, 0.13), Vector3(sx, light_y + 0.42, mirror_z), trim)

	_box(root, Vector3(0.54, 0.16, 0.05), Vector3(0.0, light_y - 0.18, rear_z - 0.04), plate_mat)
	_box(root, Vector3(0.54, 0.16, 0.05), Vector3(0.0, light_y - 0.18, front_z + 0.04), plate_mat)

	var l_xs: Array[float] = [-0.72, 0.72]
	for sx in l_xs:
		_box(root, Vector3(0.32, 0.17, 0.08), Vector3(sx, light_y, front_z + 0.02), head_mat)
		_box(root, Vector3(0.30, 0.22, 0.08), Vector3(sx, light_y + 0.02, rear_z - 0.02), brake_mat)

	return {"head_mat": head_mat, "brake_mat": brake_mat, "front_z": front_z}

static func build_wheel_visual(parent: Node3D, wheel_glb_path: String, rad: float) -> void:
	for c in parent.get_children():
		c.queue_free()
	var packed = load(wheel_glb_path)
	if packed is PackedScene:
		var inst: Node3D = packed.instantiate()
		var s := rad / 0.30
		inst.scale = Vector3(s, s, s)
		parent.add_child(inst)

static func build_interior(root: Node3D, spec: Dictionary) -> Node3D:
	for c in root.get_children():
		c.queue_free()
	var is_van := bool(spec.get("is_van", false))
	var dash_z := 1.72 if is_van else 0.94
	var dash_y := 1.24 if is_van else 1.16

	var dash_mat := StandardMaterial3D.new(); dash_mat.albedo_color = Color(0.14, 0.13, 0.13); dash_mat.roughness = 0.86
	var leather_mat := StandardMaterial3D.new(); leather_mat.albedo_color = Color(0.18, 0.16, 0.15); leather_mat.roughness = 0.62
	var wood_mat := StandardMaterial3D.new(); wood_mat.albedo_color = Color(0.46, 0.25, 0.12); wood_mat.roughness = 0.28; wood_mat.clearcoat_enabled = true; wood_mat.clearcoat = 0.7
	var chrome_mat := StandardMaterial3D.new(); chrome_mat.albedo_color = Color(0.88, 0.90, 0.92); chrome_mat.metallic = 0.92; chrome_mat.roughness = 0.16
	var hood_mat := StandardMaterial3D.new(); hood_mat.albedo_color = (spec["paint"] as Color).darkened(0.08); hood_mat.metallic = 0.18; hood_mat.roughness = 0.34; hood_mat.clearcoat_enabled = true; hood_mat.clearcoat = 0.55
	var cluster_bg := StandardMaterial3D.new(); cluster_bg.albedo_color = Color(0.04, 0.06, 0.08); cluster_bg.roughness = 0.35
	var dial_glow := StandardMaterial3D.new(); dial_glow.albedo_color = Color(0.18, 0.86, 0.64); dial_glow.emission_enabled = true; dial_glow.emission = Color(0.24, 0.92, 0.68); dial_glow.emission_energy_multiplier = 1.6
	var needle_glow := StandardMaterial3D.new(); needle_glow.albedo_color = Color(1.0, 0.32, 0.14); needle_glow.emission_enabled = true; needle_glow.emission = Color(1.0, 0.36, 0.14); needle_glow.emission_energy_multiplier = 2.0

	# Visible painted front hood ("الكبوت") extending forward ahead of the windshield!
	if not is_van:
		_box(root, Vector3(1.74, 0.10, 1.38), Vector3(0.0, dash_y + 0.05, dash_z + 0.88), hood_mat)
		_box(root, Vector3(0.64, 0.04, 1.24), Vector3(0.0, dash_y + 0.11, dash_z + 0.86), hood_mat) # Sculpted Shas hood bulge
		# Sleek exterior side mirrors positioned cleanly outside the doors
		var m_xs: Array[float] = [-1.06, 1.06]
		for sx in m_xs:
			_box(root, Vector3(0.14, 0.09, 0.06), Vector3(sx, dash_y + 0.18, dash_z + 0.06), dash_mat)

	# Main sculpted dashboard + closed lower footwell panel + Land Cruiser wood-grain strip
	_box(root, Vector3(1.78, 0.24, 0.56), Vector3(0.0, dash_y, dash_z), dash_mat)
	_box(root, Vector3(1.82, 0.58, 0.42), Vector3(0.0, dash_y - 0.36, dash_z - 0.06), dash_mat)
	_box(root, Vector3(1.68, 0.045, 0.05), Vector3(0.0, dash_y + 0.06, dash_z - 0.27), wood_mat)
	_box(root, Vector3(0.28, 0.12, 0.04), Vector3(0.0, dash_y + 0.02, dash_z - 0.28), cluster_bg) # Center display / radio

	# Hooded Instrument Cluster directly behind steering wheel (twin glowing speedometer + RPM dials!)
	_box(root, Vector3(0.46, 0.16, 0.14), Vector3(0.44, dash_y + 0.15, dash_z - 0.14), dash_mat)
	_box(root, Vector3(0.40, 0.12, 0.03), Vector3(0.44, dash_y + 0.14, dash_z - 0.20), cluster_bg)
	var d_xs: Array[float] = [0.34, 0.54]
	for dx in d_xs:
		var ring_d := MeshInstance3D.new()
		var td := TorusMesh.new(); td.inner_radius = 0.036; td.outer_radius = 0.046; td.rings = 16; td.ring_segments = 8; td.material = dial_glow
		ring_d.mesh = td; ring_d.position = Vector3(dx, dash_y + 0.14, dash_z - 0.215); ring_d.rotation_degrees = Vector3(90, 0, 0)
		root.add_child(ring_d)
		_box(root, Vector3(0.008, 0.036, 0.01), Vector3(dx, dash_y + 0.15, dash_z - 0.22), needle_glow)

	# Slim wide A-pillars & high roof header (>82% unobstructed scenic windshield!)
	var a_xs: Array[float] = [-0.88, 0.88]
	for sx in a_xs:
		var p := _box(root, Vector3(0.042, 0.72, 0.048), Vector3(sx, dash_y + 0.44, dash_z - 0.16), dash_mat)
		p.rotation_degrees = Vector3(-22.0, 0.0, 0.0)
	_box(root, Vector3(1.82, 0.045, 0.08), Vector3(0.0, dash_y + 0.76, dash_z - 0.30), dash_mat)
	# Sleek realistic thin rearview mirror tucked high near roof (never blocks road!)
	_box(root, Vector3(0.02, 0.08, 0.02), Vector3(0.0, dash_y + 0.71, dash_z - 0.24), dash_mat)
	_box(root, Vector3(0.20, 0.048, 0.022), Vector3(0.0, dash_y + 0.66, dash_z - 0.24), dash_mat)

	# Clearly Visible Rotating 3D Leather Land Cruiser Steering Wheel (clean round rim!)
	var pivot := Node3D.new()
	pivot.position = Vector3(0.44, dash_y + 0.16, dash_z - 0.38)
	pivot.rotation_degrees = Vector3(22.0, 0.0, 0.0)
	root.add_child(pivot)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new(); torus.inner_radius = 0.165; torus.outer_radius = 0.195; torus.rings = 28; torus.ring_segments = 14; torus.material = leather_mat
	ring.mesh = torus; ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	pivot.add_child(ring)

	# 3 ergonomic spokes + chrome hub emblem
	_box(pivot, Vector3(0.32, 0.032, 0.024), Vector3(0.0, -0.015, 0.0), leather_mat)
	_box(pivot, Vector3(0.040, 0.15, 0.024), Vector3(0.0, -0.095, 0.0), leather_mat)
	_cyl(pivot, 0.062, 0.040, Vector3(0.0, 0.0, 0.0), Vector3(90.0, 0.0, 0.0), leather_mat)
	_cyl(pivot, 0.026, 0.046, Vector3(0.0, 0.0, -0.005), Vector3(90.0, 0.0, 0.0), chrome_mat)
	return pivot

static func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz; bm.material = mat
	mi.mesh = bm; mi.position = pos
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, rad: float, h: float, pos: Vector3, rot_deg: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rad; cm.bottom_radius = rad; cm.height = h; cm.radial_segments = 16; cm.material = mat
	mi.mesh = cm; mi.position = pos; mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi
