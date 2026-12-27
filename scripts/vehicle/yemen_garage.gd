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
			"mass_kg": 2150.0, "max_speed_kmh": 132.0, "accel": 10.8, "brake_dec": 24.0, "grip": 9.5,
			"wheelbase_f": 1.56, "wheelbase_r": -1.52, "track_x": 0.96, "wheel_radius": 0.44,
			"engine_pitch": 0.88, "horn_freq": 370.0,
			"eye_offset": Vector3(0.42, 1.66, 0.24), "hood_offset": Vector3(0.0, 1.50, 1.05), "is_van": false,
		},
		{
			"id": "rube70", "name": "تويوتا حبة وربع", "subtitle": "رشاقة أسطورية في منعطفات الضوج",
			"body_type": "rube", "wheel_glb": "res://assets/models/cars/wheel_offroad.glb",
			"paint": Color(0.96, 0.95, 0.92), "stripe": Color(0.82, 0.56, 0.16),
			"mass_kg": 1950.0, "max_speed_kmh": 138.0, "accel": 12.2, "brake_dec": 26.0, "grip": 10.5,
			"wheelbase_f": 1.28, "wheelbase_r": -1.26, "track_x": 0.94, "wheel_radius": 0.43,
			"engine_pitch": 1.02, "horn_freq": 420.0,
			"eye_offset": Vector3(0.42, 1.66, 0.24), "hood_offset": Vector3(0.0, 1.48, 0.88), "is_van": false,
		},
		{
			"id": "salon_gxr", "name": "لاندكروزر صالون GXR", "subtitle": "فخامة وثبات عالي • محرك V8 ناعم",
			"body_type": "salon", "wheel_glb": "res://assets/models/cars/wheel_sport.glb",
			"paint": Color(0.95, 0.96, 0.98), "stripe": Color(0.72, 0.62, 0.36),
			"mass_kg": 2450.0, "max_speed_kmh": 156.0, "accel": 13.0, "brake_dec": 27.0, "grip": 11.0,
			"wheelbase_f": 1.50, "wheelbase_r": -1.48, "track_x": 1.00, "wheel_radius": 0.43,
			"engine_pitch": 0.80, "horn_freq": 400.0,
			"eye_offset": Vector3(0.42, 1.66, 0.24), "hood_offset": Vector3(0.0, 1.54, 1.00), "is_van": false,
		},
		{
			"id": "hilux4x4", "name": "تويوتا هايلوكس دبل", "subtitle": "سريعة وعملية • نجمة طرق اليمن",
			"body_type": "hilux", "wheel_glb": "res://assets/models/cars/wheel_offroad.glb",
			"paint": Color(0.78, 0.81, 0.85), "stripe": Color(0.84, 0.20, 0.14),
			"mass_kg": 1980.0, "max_speed_kmh": 144.0, "accel": 11.8, "brake_dec": 26.0, "grip": 10.2,
			"wheelbase_f": 1.52, "wheelbase_r": -1.50, "track_x": 0.94, "wheel_radius": 0.41,
			"engine_pitch": 1.08, "horn_freq": 445.0,
			"eye_offset": Vector3(0.42, 1.66, 0.24), "hood_offset": Vector3(0.0, 1.44, 0.98), "is_van": false,
		},
		{
			"id": "hiace_bus", "name": "باص هايس (الفرزة)", "subtitle": "خط إب - بعدان • رؤية بانورامية",
			"body_type": "hiace", "wheel_glb": "res://assets/models/cars/wheel_sport.glb",
			"paint": Color(0.95, 0.96, 0.97), "stripe": Color(0.14, 0.42, 0.68),
			"mass_kg": 2300.0, "max_speed_kmh": 122.0, "accel": 9.8, "brake_dec": 22.0, "grip": 9.2,
			"wheelbase_f": 1.44, "wheelbase_r": -1.44, "track_x": 0.92, "wheel_radius": 0.39,
			"engine_pitch": 0.92, "horn_freq": 345.0,
			"eye_offset": Vector3(0.42, 1.72, 1.05), "hood_offset": Vector3(0.0, 1.62, 2.02), "is_van": true,
		},
		{
			"id": "corolla", "name": "تويوتا كورولا", "subtitle": "خفيفة وسلسة • قيادة هادئة وممتعة",
			"body_type": "corolla", "wheel_glb": "res://assets/models/cars/wheel_sport.glb",
			"paint": Color(0.90, 0.92, 0.94), "stripe": Color(0.22, 0.24, 0.28),
			"mass_kg": 1380.0, "max_speed_kmh": 160.0, "accel": 12.6, "brake_dec": 28.0, "grip": 11.4,
			"wheelbase_f": 1.34, "wheelbase_r": -1.34, "track_x": 0.88, "wheel_radius": 0.36,
			"engine_pitch": 1.16, "horn_freq": 460.0,
			"eye_offset": Vector3(0.42, 1.56, 0.22), "hood_offset": Vector3(0.0, 1.24, 0.92), "is_van": false,
		},
	]

static func build_exterior(root: Node3D, spec: Dictionary) -> Dictionary:
	for c in root.get_children():
		c.queue_free()

	var paint := StandardMaterial3D.new()
	paint.albedo_color = spec["paint"]
	paint.metallic = 0.28
	paint.roughness = 0.22
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.92
	paint.clearcoat_roughness = 0.08

	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = spec["stripe"]
	stripe.metallic = 0.36; stripe.roughness = 0.28
	var stripe_gold := StandardMaterial3D.new()
	stripe_gold.albedo_color = Color(0.86, 0.68, 0.26)
	stripe_gold.metallic = 0.45; stripe_gold.roughness = 0.26

	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.10, 0.11, 0.13); trim.roughness = 0.80

	var bed_liner := StandardMaterial3D.new()
	bed_liner.albedo_color = Color(0.14, 0.15, 0.16); bed_liner.roughness = 0.90

	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.88, 0.90, 0.94); chrome.metallic = 0.95; chrome.roughness = 0.10

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.05, 0.09, 0.13, 0.86)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.82; glass.roughness = 0.04; glass.clearcoat_enabled = true; glass.clearcoat = 1.0

	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.97, 0.88); head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.94, 0.78); head_mat.emission_energy_multiplier = 1.6

	var brake_mat := StandardMaterial3D.new()
	brake_mat.albedo_color = Color(0.72, 0.07, 0.07); brake_mat.emission_enabled = true
	brake_mat.emission = Color(1.0, 0.12, 0.06); brake_mat.emission_energy_multiplier = 1.05

	var amber_mat := StandardMaterial3D.new()
	amber_mat.albedo_color = Color(0.92, 0.56, 0.08); amber_mat.emission_enabled = true
	amber_mat.emission = Color(0.96, 0.58, 0.08); amber_mat.emission_energy_multiplier = 0.45

	var rev_mat := StandardMaterial3D.new()
	rev_mat.albedo_color = Color(0.94, 0.95, 0.96); rev_mat.roughness = 0.25

	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Color(0.95, 0.95, 0.91); plate_mat.roughness = 0.42

	var body_type: String = str(spec["body_type"])
	var front_z := 2.42
	var rear_z := -2.42
	var light_y := 0.94

	match body_type:
		"shas":
			front_z = 2.50; rear_z = -2.48; light_y = 0.96
			# Underbody chassis frame rails & rear differential axle (realistic high ground clearance!)
			_box(root, Vector3(1.10, 0.18, 4.42), Vector3(0.0, 0.54, 0.0), trim)
			_cyl(root, 0.07, 1.72, Vector3(0.0, 0.46, -1.52), Vector3(0, 0, 90), trim) # Rear solid axle
			_cyl(root, 0.04, 0.55, Vector3(-0.62, 0.48, -2.30), Vector3(90, 0, 0), chrome) # Exhaust tailpipe

			# Front engine bay & sculpted beveled Land Cruiser 79 hood with twin creases
			_box(root, Vector3(1.88, 0.56, 2.26), Vector3(0.0, 0.90, 1.32), paint)
			_box(root, Vector3(1.78, 0.16, 1.56), Vector3(0.0, 1.24, 1.66), paint) # Hood upper deck
			_box(root, Vector3(0.92, 0.06, 1.44), Vector3(0.0, 1.33, 1.64), paint) # Center hood power bulge

			# Flared black off-road fender arches (رفارف الشاص العريضة) + side step bars + mudflaps
			var f_xs: Array[float] = [-0.99, 0.99]
			for sx in f_xs:
				_box(root, Vector3(0.14, 0.16, 1.06), Vector3(sx, 0.94, 1.56), trim) # Front fender flare
				_box(root, Vector3(0.14, 0.16, 1.08), Vector3(sx, 0.96, -1.52), trim) # Rear fender flare
				_box(root, Vector3(0.16, 0.05, 1.42), Vector3(sx * 1.02, 0.54, 0.24), trim) # Side running board
				_box(root, Vector3(0.32, 0.34, 0.03), Vector3(sx * 0.78, 0.44, -2.14), trim) # Rear mudflaps
				_box(root, Vector3(0.30, 0.28, 0.03), Vector3(sx * 0.78, 0.42, 0.98), trim) # Front mudflaps

			# Gulf Heritage Land Cruiser side stripes on exterior panels ONLY (keeps recessed bed hollow & dark!)
			for sx in f_xs:
				var st_x := signf(sx) * 0.955
				_box(root, Vector3(0.03, 0.08, 4.54), Vector3(st_x, 0.94, -0.02), stripe)
				_box(root, Vector3(0.032, 0.03, 4.46), Vector3(st_x, 0.99, -0.02), stripe_gold)

			# Single Cab with real pillars, slanted windshield, rear window & roof drip rail
			_box(root, Vector3(1.78, 0.10, 1.32), Vector3(0.0, 1.84, 0.14), paint) # Cab roof
			_box(root, Vector3(1.82, 0.04, 1.36), Vector3(0.0, 1.80, 0.14), trim) # Roof rain gutter
			_box(root, Vector3(1.74, 0.56, 0.10), Vector3(0.0, 1.52, -0.46), paint) # Cab rear bulkhead
			_box(root, Vector3(1.36, 0.38, 0.12), Vector3(0.0, 1.56, -0.47), glass) # Rear cab window
			var wsh := _box(root, Vector3(1.66, 0.58, 0.05), Vector3(0.0, 1.54, 0.84), glass)
			wsh.rotation_degrees = Vector3(-24.0, 0.0, 0.0) # Slanted windshield
			var cab_xs: Array[float] = [-0.86, 0.86]
			for sx in cab_xs:
				var ap := _box(root, Vector3(0.07, 0.62, 0.07), Vector3(sx, 1.54, 0.80), paint)
				ap.rotation_degrees = Vector3(-24.0, 0.0, 0.0)
				_box(root, Vector3(0.08, 0.62, 0.12), Vector3(sx, 1.52, -0.42), paint) # B-pillar
				_box(root, Vector3(0.04, 0.46, 1.06), Vector3(sx, 1.52, 0.18), glass) # Door window
				_box(root, Vector3(0.08, 0.04, 0.16), Vector3(sx * 1.04, 1.12, 0.04), trim) # Door handle

			# REAL RECESSED PICKUP BED (حوض الشاص المجوّف — NOT a solid box!)
			_box(root, Vector3(1.76, 0.12, 2.02), Vector3(0.0, 0.72, -1.46), bed_liner) # Dark steel bed floor
			var rib_xs: Array[float] = [-0.56, -0.28, 0.0, 0.28, 0.56]
			for rx in rib_xs:
				_box(root, Vector3(0.05, 0.03, 1.92), Vector3(rx, 0.79, -1.46), trim) # Bed floor ribs
			_box(root, Vector3(1.76, 0.52, 0.08), Vector3(0.0, 1.00, -0.49), paint) # Front bed bulkhead
			var bw_xs: Array[float] = [-0.88, 0.88]
			for sx in bw_xs:
				_box(root, Vector3(0.14, 0.56, 2.02), Vector3(sx, 0.98, -1.46), paint) # Outer bed side wall
				_box(root, Vector3(0.16, 0.05, 2.04), Vector3(sx, 1.27, -1.46), trim) # Top bed rail cap

			# Rear Tailgate with embossed TOYOTA & authentic Yemen Ibb license plate texture!
			var tg_mat := StandardMaterial3D.new()
			var tg_tex = load("res://assets/textures/yemen_atlases/shas_tailgate_diff.jpg")
			if tg_tex: tg_mat.albedo_texture = tg_tex
			else: tg_mat.albedo_color = spec["paint"]
			tg_mat.metallic = 0.22; tg_mat.roughness = 0.28; tg_mat.clearcoat_enabled = true; tg_mat.clearcoat = 0.85
			_box(root, Vector3(1.66, 0.54, 0.10), Vector3(0.0, 0.98, -2.42), paint)
			var tg_face := MeshInstance3D.new()
			var tg_q := QuadMesh.new(); tg_q.size = Vector2(1.64, 0.52); tg_q.material = tg_mat
			tg_face.mesh = tg_q; tg_face.position = Vector3(0.0, 0.98, -2.476); tg_face.rotation_degrees = Vector3(0, 180, 0)
			root.add_child(tg_face)

			# Iconic Yemeni Tubular Bed Cage & Cab Headache Rack (شبك حوض الشاص الأنبوبي)
			var post_zs: Array[float] = [-0.52, -1.46, -2.38]
			for sx in bw_xs:
				for pz in post_zs:
					_cyl(root, 0.026, 0.56, Vector3(sx, 1.54, pz), Vector3.ZERO, trim)
				_cyl(root, 0.026, 1.90, Vector3(sx, 1.80, -1.45), Vector3(90, 0, 0), chrome) # Top chrome side rail
				_cyl(root, 0.020, 1.90, Vector3(sx, 1.56, -1.45), Vector3(90, 0, 0), trim)   # Mid guard rail
			# Headache rack crossbars behind cab window
			_cyl(root, 0.028, 1.78, Vector3(0.0, 1.82, -0.52), Vector3(0, 0, 90), chrome)
			_cyl(root, 0.020, 1.72, Vector3(0.0, 1.62, -0.52), Vector3(0, 0, 90), trim)
			_cyl(root, 0.020, 1.72, Vector3(0.0, 1.44, -0.52), Vector3(0, 0, 90), trim)

			# Cleanly mounted spare off-road tire standing upright inside front bed (with silver steel rim!)
			_cyl(root, 0.40, 0.24, Vector3(0.0, 1.18, -0.70), Vector3(90, 0, 0), trim)
			_cyl(root, 0.21, 0.26, Vector3(0.0, 1.18, -0.70), Vector3(90, 0, 0), chrome)

			# Iconic black Land Cruiser Snorkel climbing right A-pillar (-X local = driver's right)
			_cyl(root, 0.048, 0.72, Vector3(-0.95, 1.54, 0.76), Vector3(-22, 0, 0), trim)
			_box(root, Vector3(0.13, 0.14, 0.18), Vector3(-0.95, 1.90, 0.66), trim) # Snorkel air intake ram head

			# Heavy-duty Steel Front Bullbar, Chrome Slatted Grille & Rear Chrome Step Bumper + Tow Hitch
			_box(root, Vector3(2.04, 0.30, 0.28), Vector3(0.0, 0.66, front_z), trim)
			_cyl(root, 0.032, 1.38, Vector3(0.0, 1.12, front_z + 0.08), Vector3(0, 0, 90), trim) # Bullbar top loop
			var bb_xs: Array[float] = [-0.66, 0.66]
			for bx in bb_xs:
				_cyl(root, 0.032, 0.46, Vector3(bx, 0.90, front_z + 0.08), Vector3.ZERO, trim)
			_box(root, Vector3(1.24, 0.34, 0.08), Vector3(0.0, 0.98, front_z - 0.04), trim)
			var g_ys: Array[float] = [0.89, 0.98, 1.07]
			for gy in g_ys:
				_box(root, Vector3(1.18, 0.035, 0.10), Vector3(0.0, gy, front_z - 0.02), chrome)
			# Rear step bumper (chrome ends + black center step + tow ball)
			_box(root, Vector3(2.02, 0.22, 0.24), Vector3(0.0, 0.62, rear_z - 0.04), chrome)
			_box(root, Vector3(0.92, 0.06, 0.26), Vector3(0.0, 0.72, rear_z - 0.04), trim)
			_box(root, Vector3(0.18, 0.12, 0.16), Vector3(0.0, 0.56, rear_z - 0.18), trim)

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
			_cyl(root, 0.21, 0.26, Vector3(-0.24, 1.04, rear_z - 0.12), Vector3(90, 0, 0), chrome)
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
			_box(root, Vector3(1.66, 0.08, 1.46), Vector3(0.0, 0.82, -1.62), bed_liner)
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

	# Side mirrors on slim arms, license plates, headlights (+Z) & multi-chamber taillights (-Z)
	var mirror_z := 1.48 if body_type == "hiace" else 0.70
	var m_xs: Array[float] = [-1.06, 1.06]
	for sx in m_xs:
		_box(root, Vector3(0.16, 0.04, 0.04), Vector3(sx * 0.91, light_y + 0.42, mirror_z), trim)
		_box(root, Vector3(0.18, 0.13, 0.10), Vector3(sx, light_y + 0.44, mirror_z), chrome if body_type == "shas" else trim)

	if body_type != "shas":
		_box(root, Vector3(0.54, 0.16, 0.05), Vector3(0.0, light_y - 0.18, rear_z - 0.04), plate_mat)
	_box(root, Vector3(0.54, 0.16, 0.05), Vector3(0.0, light_y - 0.20, front_z + 0.06), plate_mat)

	var l_xs: Array[float] = [-0.74, 0.74]
	for sx in l_xs:
		_box(root, Vector3(0.30, 0.17, 0.08), Vector3(sx, light_y, front_z + 0.02), head_mat)
		_box(root, Vector3(0.10, 0.17, 0.08), Vector3(sx + signf(sx) * 0.18, light_y, front_z + 0.01), amber_mat)
		if body_type == "shas":
			# Authentic vertical 3-chamber Toyota Land Cruiser 79 taillights (amber / brake / reverse)
			_box(root, Vector3(0.18, 0.44, 0.06), Vector3(sx * 1.12, light_y + 0.02, rear_z - 0.01), trim)
			_box(root, Vector3(0.14, 0.12, 0.07), Vector3(sx * 1.12, light_y + 0.16, rear_z - 0.02), amber_mat)
			_box(root, Vector3(0.14, 0.16, 0.07), Vector3(sx * 1.12, light_y + 0.01, rear_z - 0.02), brake_mat)
			_box(root, Vector3(0.14, 0.10, 0.07), Vector3(sx * 1.12, light_y - 0.13, rear_z - 0.02), rev_mat)
		else:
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
	var dash_z := 1.78 if is_van else 0.98
	var dash_y := 1.18 if is_van else 1.08

	var dash_mat := StandardMaterial3D.new(); dash_mat.albedo_color = Color(0.11, 0.11, 0.12); dash_mat.roughness = 0.78
	var leather_mat := StandardMaterial3D.new(); leather_mat.albedo_color = Color(0.15, 0.14, 0.14); leather_mat.roughness = 0.50
	var wood_mat := StandardMaterial3D.new(); wood_mat.albedo_color = Color(0.42, 0.21, 0.10); wood_mat.roughness = 0.24; wood_mat.clearcoat_enabled = true; wood_mat.clearcoat = 0.75
	var chrome_mat := StandardMaterial3D.new(); chrome_mat.albedo_color = Color(0.88, 0.90, 0.92); chrome_mat.metallic = 0.94; chrome_mat.roughness = 0.14
	var hood_mat := StandardMaterial3D.new(); hood_mat.albedo_color = (spec["paint"] as Color).darkened(0.06); hood_mat.metallic = 0.28; hood_mat.roughness = 0.24; hood_mat.clearcoat_enabled = true; hood_mat.clearcoat = 0.85
	var cluster_bg := StandardMaterial3D.new(); cluster_bg.albedo_color = Color(0.03, 0.05, 0.07); cluster_bg.roughness = 0.30
	var dial_glow := StandardMaterial3D.new(); dial_glow.albedo_color = Color(0.18, 0.88, 0.64); dial_glow.emission_enabled = true; dial_glow.emission = Color(0.24, 0.92, 0.68); dial_glow.emission_energy_multiplier = 1.6
	var needle_glow := StandardMaterial3D.new(); needle_glow.albedo_color = Color(1.0, 0.32, 0.14); needle_glow.emission_enabled = true; needle_glow.emission = Color(1.0, 0.36, 0.14); needle_glow.emission_energy_multiplier = 2.0

	# Sculpted slightly-sloped front hood ("الكبوت") clearly visible ahead without blocking road horizon
	if not is_van:
		var hood_main := _box(root, Vector3(1.74, 0.09, 1.32), Vector3(0.0, dash_y + 0.08, dash_z + 0.84), hood_mat)
		hood_main.rotation_degrees = Vector3(2.8, 0.0, 0.0)
		var hood_bulge := _box(root, Vector3(0.80, 0.04, 1.18), Vector3(0.0, dash_y + 0.13, dash_z + 0.82), hood_mat)
		hood_bulge.rotation_degrees = Vector3(2.8, 0.0, 0.0)
		# Low-profile windshield wipers resting cleanly at glass base
		_box(root, Vector3(0.54, 0.015, 0.018), Vector3(0.28, dash_y + 0.14, dash_z + 0.24), dash_mat)
		_box(root, Vector3(0.52, 0.015, 0.018), Vector3(-0.34, dash_y + 0.14, dash_z + 0.24), dash_mat)
		# Exterior side mirrors + Shas snorkel visible cleanly near right A-pillar
		var m_xs: Array[float] = [-1.08, 1.08]
		for sx in m_xs:
			_box(root, Vector3(0.13, 0.085, 0.055), Vector3(sx, dash_y + 0.24, dash_z + 0.08), chrome_mat)
		if str(spec.get("body_type", "")) == "shas":
			var sn := _cyl(root, 0.040, 0.72, Vector3(-1.02, dash_y + 0.56, dash_z - 0.12), Vector3(-22, 0, 0), dash_mat)
			sn.name = "CockpitSnorkel"

	# Sleek low-profile dashboard + mahogany trim strip + center screen
	_box(root, Vector3(1.86, 0.22, 0.54), Vector3(0.0, dash_y, dash_z), dash_mat)
	_box(root, Vector3(1.88, 0.54, 0.40), Vector3(0.0, dash_y - 0.34, dash_z - 0.06), dash_mat)
	_box(root, Vector3(1.74, 0.042, 0.045), Vector3(0.0, dash_y + 0.05, dash_z - 0.26), wood_mat)
	_box(root, Vector3(0.30, 0.12, 0.036), Vector3(0.0, dash_y + 0.01, dash_z - 0.27), cluster_bg)
	var v_xs: Array[float] = [-0.24, 0.12]
	for vx in v_xs:
		_box(root, Vector3(0.085, 0.06, 0.036), Vector3(vx, dash_y + 0.075, dash_z - 0.265), cluster_bg)

	# Compact Hooded Instrument Cluster behind steering wheel (visible right through upper wheel arc!)
	var drv_x := 0.42
	_box(root, Vector3(0.40, 0.13, 0.12), Vector3(drv_x, dash_y + 0.14, dash_z - 0.10), dash_mat)
	_box(root, Vector3(0.34, 0.10, 0.025), Vector3(drv_x, dash_y + 0.135, dash_z - 0.155), cluster_bg)
	var d_xs: Array[float] = [drv_x - 0.085, drv_x + 0.085]
	for dx in d_xs:
		var ring_d := MeshInstance3D.new()
		var td := TorusMesh.new(); td.inner_radius = 0.030; td.outer_radius = 0.038; td.rings = 18; td.ring_segments = 8; td.material = dial_glow
		ring_d.mesh = td; ring_d.position = Vector3(dx, dash_y + 0.135, dash_z - 0.168); ring_d.rotation_degrees = Vector3(90, 0, 0)
		root.add_child(ring_d)
		_box(root, Vector3(0.007, 0.028, 0.008), Vector3(dx, dash_y + 0.142, dash_z - 0.172), needle_glow)

	# Ultra-slim wide A-pillars pushed to outer viewport edges + high roof header -> >85% UNOBSTRUCTED SCENIC VIEW!
	var a_xs: Array[float] = [-1.04, 1.04]
	for sx in a_xs:
		var p := _box(root, Vector3(0.026, 0.90, 0.036), Vector3(sx, dash_y + 0.56, dash_z - 0.14), dash_mat)
		p.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	_box(root, Vector3(2.14, 0.034, 0.07), Vector3(0.0, dash_y + 0.99, dash_z - 0.22), dash_mat)
	# Sleek ultra-thin dark rearview mirror tucked flush against roof header (never blocks sky or road!)
	var mirror_glass := StandardMaterial3D.new()
	mirror_glass.albedo_color = Color(0.16, 0.22, 0.28); mirror_glass.metallic = 0.85; mirror_glass.roughness = 0.08
	_box(root, Vector3(0.012, 0.035, 0.012), Vector3(0.0, dash_y + 0.96, dash_z - 0.18), dash_mat)
	_box(root, Vector3(0.145, 0.028, 0.014), Vector3(0.0, dash_y + 0.935, dash_z - 0.18), dash_mat)
	_box(root, Vector3(0.135, 0.022, 0.004), Vector3(0.0, dash_y + 0.935, dash_z - 0.188), mirror_glass)

	# Realistic Compact 3D Leather Steering Wheel tucked neatly in the bottom ~19% of driver view!
	var pivot := Node3D.new()
	pivot.position = Vector3(drv_x, dash_y + 0.23, dash_z - 0.26)
	pivot.rotation_degrees = Vector3(18.0, 0.0, 0.0)
	root.add_child(pivot)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new(); torus.inner_radius = 0.116; torus.outer_radius = 0.138; torus.rings = 28; torus.ring_segments = 12; torus.material = leather_mat
	ring.mesh = torus; ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	pivot.add_child(ring)

	# 3 ergonomic spokes + brushed silver trim + center chrome emblem
	_box(pivot, Vector3(0.23, 0.024, 0.020), Vector3(0.0, -0.010, 0.0), leather_mat)
	_box(pivot, Vector3(0.17, 0.010, 0.022), Vector3(0.0, -0.010, 0.0), chrome_mat)
	_box(pivot, Vector3(0.030, 0.11, 0.020), Vector3(0.0, -0.068, 0.0), leather_mat)
	_box(pivot, Vector3(0.014, 0.075, 0.022), Vector3(0.0, -0.068, 0.0), chrome_mat)
	_cyl(pivot, 0.044, 0.032, Vector3(0.0, 0.0, 0.0), Vector3(90.0, 0.0, 0.0), leather_mat)
	_cyl(pivot, 0.017, 0.036, Vector3(0.0, 0.0, -0.004), Vector3(90.0, 0.0, 0.0), chrome_mat)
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
