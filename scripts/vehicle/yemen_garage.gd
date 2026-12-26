class_name YemenGarage
extends RefCounted

## Complete 6-Car Yemeni Famous Vehicles Garage Pack using real sculpted CC0 .glb 3D models:
## 0: تويوتا شاص 79 (shas_79.glb)
## 1: تويوتا حبة وربع (rube_70.glb)
## 2: لاندكروزر صالون GXR (salon_gxr.glb)
## 3: تويوتا هايلوكس دبل (hilux_4x4.glb)
## 4: باص هايس - الفرزة (hiace_van.glb)
## 5: تويوتا كورولا (corolla_sedan.glb)

const MODEL_SCALE := 1.48

static func get_specs() -> Array[Dictionary]:
	return [
		{
			"id": "shas79",
			"name": "تويوتا شاص 79",
			"subtitle": "ملك الجبال والنقيل • دبل 4L",
			"glb": "res://assets/models/cars/shas_79.glb",
			"wheel_glb": "res://assets/models/cars/wheel_offroad.glb",
			"mass": 2080.0,
			"max_force": 4500.0,
			"max_speed_kmh": 124.0,
			"wheelbase_f": 0.78 * MODEL_SCALE,
			"wheelbase_r": -0.64 * MODEL_SCALE,
			"track_x": 0.48 * MODEL_SCALE,
			"wheel_radius": 0.30 * MODEL_SCALE,
			"susp_stiff": 50.0,
			"susp_travel": 0.28,
			"friction": 3.65,
			"engine_pitch": 0.88,
			"horn_freq": 370.0,
			"front_z": 1.38 * MODEL_SCALE,
			"rear_z": -1.38 * MODEL_SCALE,
			"eye_offset": Vector3(0.42, 1.56, 0.25),
			"hood_offset": Vector3(0.0, 1.44, 0.98),
			"is_van": false,
		},
		{
			"id": "rube70",
			"name": "تويوتا حبة وربع",
			"subtitle": "رشاقة أسطورية في منعطفات الضوج",
			"glb": "res://assets/models/cars/rube_70.glb",
			"wheel_glb": "res://assets/models/cars/wheel_offroad.glb",
			"mass": 1760.0,
			"max_force": 4150.0,
			"max_speed_kmh": 132.0,
			"wheelbase_f": 0.76 * MODEL_SCALE,
			"wheelbase_r": -0.56 * MODEL_SCALE,
			"track_x": 0.48 * MODEL_SCALE,
			"wheel_radius": 0.30 * MODEL_SCALE,
			"susp_stiff": 48.0,
			"susp_travel": 0.27,
			"friction": 3.75,
			"engine_pitch": 1.02,
			"horn_freq": 420.0,
			"front_z": 1.35 * MODEL_SCALE,
			"rear_z": -1.25 * MODEL_SCALE,
			"eye_offset": Vector3(0.42, 1.54, 0.14),
			"hood_offset": Vector3(0.0, 1.44, 0.92),
			"is_van": false,
		},
		{
			"id": "salon_gxr",
			"name": "لاندكروزر صالون GXR",
			"subtitle": "فخامة وثبات عالي • محرك V8 ناعم",
			"glb": "res://assets/models/cars/salon_gxr.glb",
			"wheel_glb": "res://assets/models/cars/wheel_sport.glb",
			"mass": 2340.0,
			"max_force": 5000.0,
			"max_speed_kmh": 148.0,
			"wheelbase_f": 0.81 * MODEL_SCALE,
			"wheelbase_r": -0.71 * MODEL_SCALE,
			"track_x": 0.48 * MODEL_SCALE,
			"wheel_radius": 0.30 * MODEL_SCALE,
			"susp_stiff": 45.0,
			"susp_travel": 0.26,
			"friction": 3.80,
			"engine_pitch": 0.80,
			"horn_freq": 400.0,
			"front_z": 1.45 * MODEL_SCALE,
			"rear_z": -1.42 * MODEL_SCALE,
			"eye_offset": Vector3(0.44, 1.56, 0.18),
			"hood_offset": Vector3(0.0, 1.46, 1.02),
			"is_van": false,
		},
		{
			"id": "hilux4x4",
			"name": "تويوتا هايلوكس دبل",
			"subtitle": "سريعة وعملية • نجمة طرق اليمن",
			"glb": "res://assets/models/cars/hilux_4x4.glb",
			"wheel_glb": "res://assets/models/cars/wheel_offroad.glb",
			"mass": 1850.0,
			"max_force": 4150.0,
			"max_speed_kmh": 138.0,
			"wheelbase_f": 0.86 * MODEL_SCALE,
			"wheelbase_r": -0.76 * MODEL_SCALE,
			"track_x": 0.48 * MODEL_SCALE,
			"wheel_radius": 0.30 * MODEL_SCALE,
			"susp_stiff": 46.0,
			"susp_travel": 0.26,
			"friction": 3.65,
			"engine_pitch": 1.08,
			"horn_freq": 445.0,
			"front_z": 1.46 * MODEL_SCALE,
			"rear_z": -1.46 * MODEL_SCALE,
			"eye_offset": Vector3(0.42, 1.50, 0.22),
			"hood_offset": Vector3(0.0, 1.40, 1.02),
			"is_van": false,
		},
		{
			"id": "hiace_bus",
			"name": "باص هايس (الفرزة)",
			"subtitle": "خط إب - بعدان • رؤية بانورامية",
			"glb": "res://assets/models/cars/hiace_van.glb",
			"wheel_glb": "res://assets/models/cars/wheel_sport.glb",
			"mass": 2180.0,
			"max_force": 4300.0,
			"max_speed_kmh": 118.0,
			"wheelbase_f": 0.76 * MODEL_SCALE,
			"wheelbase_r": -0.76 * MODEL_SCALE,
			"track_x": 0.48 * MODEL_SCALE,
			"wheel_radius": 0.30 * MODEL_SCALE,
			"susp_stiff": 45.0,
			"susp_travel": 0.24,
			"friction": 3.55,
			"engine_pitch": 0.92,
			"horn_freq": 345.0,
			"front_z": 1.38 * MODEL_SCALE,
			"rear_z": -1.42 * MODEL_SCALE,
			"eye_offset": Vector3(0.42, 1.66, 0.92),
			"hood_offset": Vector3(0.0, 1.56, 1.68),
			"is_van": true,
		},
		{
			"id": "corolla",
			"name": "تويوتا كورولا",
			"subtitle": "خفيفة وسلسة • قيادة هادئة وممتعة",
			"glb": "res://assets/models/cars/corolla_sedan.glb",
			"wheel_glb": "res://assets/models/cars/wheel_sport.glb",
			"mass": 1480.0,
			"max_force": 3550.0,
			"max_speed_kmh": 152.0,
			"wheelbase_f": 0.66 * MODEL_SCALE,
			"wheelbase_r": -0.66 * MODEL_SCALE,
			"track_x": 0.47 * MODEL_SCALE,
			"wheel_radius": 0.30 * MODEL_SCALE,
			"susp_stiff": 44.0,
			"susp_travel": 0.22,
			"friction": 3.85,
			"engine_pitch": 1.15,
			"horn_freq": 460.0,
			"front_z": 1.28 * MODEL_SCALE,
			"rear_z": -1.28 * MODEL_SCALE,
			"eye_offset": Vector3(0.40, 1.38, 0.14),
			"hood_offset": Vector3(0.0, 1.30, 0.88),
			"is_van": false,
		},
	]

static func build_exterior(root: Node3D, spec: Dictionary) -> Dictionary:
	for c in root.get_children():
		c.queue_free()

	var glb_path: String = str(spec["glb"])
	var packed = load(glb_path)
	if packed is PackedScene:
		var inst: Node3D = packed.instantiate()
		inst.scale = Vector3(MODEL_SCALE, MODEL_SCALE, MODEL_SCALE)
		# Lift body slightly to match VehicleWheel3D rest clearance
		inst.position = Vector3(0.0, 0.08, 0.0)
		root.add_child(inst)
		# Hide the 4 static wheel meshes in the .glb (VehicleWheel3D renders our live rotating 3D wheels!)
		# Keep "wheel-back" (the rear-door spare tire on rube_70.glb)!
		_hide_static_wheels(inst)
		_polish_glb_materials(inst)

	# Glowing emissive headlight & brake light lenses mounted neatly at front/rear
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.97, 0.88)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.94, 0.78)
	head_mat.emission_energy_multiplier = 1.6

	var brake_mat := StandardMaterial3D.new()
	brake_mat.albedo_color = Color(0.78, 0.10, 0.10)
	brake_mat.emission_enabled = true
	brake_mat.emission = Color(1.0, 0.16, 0.10)
	brake_mat.emission_energy_multiplier = 1.0

	var fz: float = float(spec["front_z"])
	var rz: float = float(spec["rear_z"])
	var xs: Array[float] = [-0.74, 0.74]
	for sx in xs:
		_box(root, Vector3(0.28, 0.16, 0.06), Vector3(sx, 0.86, fz), head_mat)
		_box(root, Vector3(0.26, 0.18, 0.06), Vector3(sx, 0.88, rz), brake_mat)

	return {
		"head_mat": head_mat,
		"brake_mat": brake_mat,
		"front_z": fz,
	}

static func _hide_static_wheels(node: Node) -> void:
	var n_low := node.name.to_lower()
	if n_low in ["wheel-front-left", "wheel-front-right", "wheel-back-left", "wheel-back-right"]:
		if node is Node3D:
			(node as Node3D).visible = false
		return
	for c in node.get_children():
		_hide_static_wheels(c)

static func _polish_glb_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var dup := mat.duplicate() as StandardMaterial3D
					dup.clearcoat_enabled = true
					dup.clearcoat = 0.75
					dup.clearcoat_roughness = 0.12
					dup.roughness = minf(dup.roughness, 0.34)
					mi.set_surface_override_material(s, dup)
	for c in node.get_children():
		_polish_glb_materials(c)

static func build_wheel_visual(wheel_node: VehicleWheel3D, wheel_glb_path: String) -> void:
	for c in wheel_node.get_children():
		c.queue_free()
	var packed = load(wheel_glb_path)
	if packed is PackedScene:
		var inst: Node3D = packed.instantiate()
		inst.scale = Vector3(MODEL_SCALE, MODEL_SCALE, MODEL_SCALE)
		wheel_node.add_child(inst)

static func build_interior(root: Node3D, spec: Dictionary) -> Node3D:
	for c in root.get_children():
		c.queue_free()

	var is_van := bool(spec.get("is_van", false))
	var dash_z := 1.48 if is_van else 0.72
	var dash_y := 1.24 if is_van else 1.16

	var dash_mat := StandardMaterial3D.new()
	dash_mat.albedo_color = Color(0.12, 0.13, 0.15)
	dash_mat.roughness = 0.85

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.42, 0.24, 0.13)
	trim_mat.roughness = 0.32

	var cluster_glow := StandardMaterial3D.new()
	cluster_glow.albedo_color = Color(0.08, 0.22, 0.26)
	cluster_glow.emission_enabled = true
	cluster_glow.emission = Color(0.24, 0.90, 0.74)
	cluster_glow.emission_energy_multiplier = 1.4

	_box(root, Vector3(1.66, 0.22, 0.54), Vector3(0.0, dash_y, dash_z), dash_mat)
	_box(root, Vector3(1.56, 0.05, 0.06), Vector3(0.0, dash_y + 0.04, dash_z - 0.26), trim_mat)
	_box(root, Vector3(0.42, 0.14, 0.05), Vector3(0.42, dash_y + 0.11, dash_z - 0.15), dash_mat)
	_box(root, Vector3(0.36, 0.09, 0.04), Vector3(0.42, dash_y + 0.11, dash_z - 0.18), cluster_glow)

	var a_xs: Array[float] = [-0.84, 0.84]
	for sx in a_xs:
		var p := _box(root, Vector3(0.05, 0.62, 0.055), Vector3(sx, dash_y + 0.35, dash_z - 0.06), dash_mat)
		p.rotation_degrees = Vector3(-20.0, 0.0, 0.0)
	_box(root, Vector3(1.72, 0.055, 0.08), Vector3(0.0, dash_y + 0.64, dash_z - 0.18), dash_mat)
	_box(root, Vector3(0.24, 0.06, 0.04), Vector3(0.0, dash_y + 0.54, dash_z - 0.14), dash_mat)

	var pivot := Node3D.new()
	pivot.position = Vector3(0.42, dash_y + 0.08, dash_z - 0.34)
	pivot.rotation_degrees = Vector3(20.0, 0.0, 0.0)
	root.add_child(pivot)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.145; torus.outer_radius = 0.175; torus.rings = 18; torus.ring_segments = 10
	torus.material = dash_mat
	ring.mesh = torus
	ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	pivot.add_child(ring)

	_box(pivot, Vector3(0.29, 0.03, 0.025), Vector3(0.0, -0.02, 0.0), dash_mat)
	_box(pivot, Vector3(0.035, 0.14, 0.025), Vector3(0.0, -0.08, 0.0), dash_mat)
	_box(pivot, Vector3(0.11, 0.09, 0.04), Vector3(0.0, 0.0, 0.0), trim_mat)
	return pivot

static func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	return mi
