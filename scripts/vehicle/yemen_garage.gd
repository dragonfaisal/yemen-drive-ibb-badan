class_name YemenGarage
extends RefCounted

## Complete 6-Car Yemeni Famous Vehicles Garage Pack — v9.0 Quantum Leap Edition:
## - Replaces ALL box-primitive vehicles with REAL sculpted ~20k-triangle CC0 PBR .glb models
##   (1980s Square-Body Desert Beige Shas 79, Boxy 4x4 Rube 70, Luxury Salon GXR, Hilux 4x4, HiAce Bus, Corolla)
## - Automatic clearcoat metallic automotive paint enhancement + working glowing headlights & brake lights
## - Real sculpted 3D leather & silver steering wheel (steering_wheel_hd.glb) in an unobstructed (>85% clear) cockpit!

static func get_specs() -> Array[Dictionary]:
	return [
		{
			"id": "shas79", "name": "تويوتا شاص 79", "subtitle": "ملك الجبال والنقيل • دبل 4L",
			"body_type": "shas", "glb_path": "res://assets/models/hd/vehicles/shas_79_hd.glb",
			"glb_scale": Vector3(2.42, 2.66, 2.66), "glb_min_y": -0.361, "front_z": 2.52, "rear_z": -2.52, "light_y": 0.94, "light_x": 0.72,
			"wheel_glb": "res://assets/models/cars/wheel_offroad.glb", "has_integrated_wheels": true,
			"paint": Color(0.88, 0.80, 0.64), "tint": Color(1.0, 0.98, 0.94),
			"mass_kg": 2150.0, "max_speed_kmh": 134.0, "accel": 11.2, "brake_dec": 24.5, "grip": 9.8,
			"wheelbase_f": 1.56, "wheelbase_r": -1.52, "track_x": 0.96, "wheel_radius": 0.44,
			"engine_pitch": 0.86, "horn_freq": 370.0,
			"eye_offset": Vector3(0.42, 1.68, 0.22), "hood_offset": Vector3(0.0, 1.50, 1.02), "is_van": false,
		},
		{
			"id": "rube70", "name": "تويوتا حبة وربع", "subtitle": "رشاقة أسطورية في منعطفات الضوج",
			"body_type": "rube", "glb_path": "res://assets/models/hd/vehicles/rube_70_hd.glb",
			"glb_scale": Vector3(1.72, 1.72, 2.18), "glb_min_y": -0.590, "front_z": 2.10, "rear_z": -2.08, "light_y": 0.94, "light_x": 0.70,
			"wheel_glb": "res://assets/models/cars/wheel_offroad.glb", "has_integrated_wheels": true,
			"paint": Color(0.95, 0.94, 0.90), "tint": Color(1.0, 1.0, 1.0),
			"mass_kg": 1950.0, "max_speed_kmh": 138.0, "accel": 12.2, "brake_dec": 26.0, "grip": 10.5,
			"wheelbase_f": 1.28, "wheelbase_r": -1.26, "track_x": 0.94, "wheel_radius": 0.43,
			"engine_pitch": 0.98, "horn_freq": 420.0,
			"eye_offset": Vector3(0.42, 1.68, 0.22), "hood_offset": Vector3(0.0, 1.48, 0.88), "is_van": false,
		},
		{
			"id": "salon_gxr", "name": "لاندكروزر صالون GXR", "subtitle": "فخامة وثبات عالي • محرك V8 ناعم",
			"body_type": "salon", "glb_path": "res://assets/models/hd/vehicles/salon_gxr_hd.glb",
			"glb_scale": Vector3(2.38, 2.52, 2.58), "glb_min_y": -0.375, "front_z": 2.45, "rear_z": -2.42, "light_y": 0.96, "light_x": 0.76,
			"wheel_glb": "res://assets/models/cars/wheel_sport.glb", "has_integrated_wheels": true,
			"paint": Color(0.96, 0.96, 0.98), "tint": Color(1.0, 1.0, 1.0),
			"mass_kg": 2450.0, "max_speed_kmh": 156.0, "accel": 13.0, "brake_dec": 27.0, "grip": 11.0,
			"wheelbase_f": 1.50, "wheelbase_r": -1.48, "track_x": 1.00, "wheel_radius": 0.43,
			"engine_pitch": 0.80, "horn_freq": 400.0,
			"eye_offset": Vector3(0.42, 1.70, 0.22), "hood_offset": Vector3(0.0, 1.54, 0.98), "is_van": false,
		},
		{
			"id": "hilux4x4", "name": "تويوتا هايلوكس دبل", "subtitle": "سريعة وعملية • نجمة طرق اليمن",
			"body_type": "hilux", "glb_path": "res://assets/models/hd/vehicles/hilux_4x4_hd.glb",
			"glb_scale": Vector3(2.10, 2.10, 2.56), "glb_min_y": -0.469, "front_z": 2.44, "rear_z": -2.42, "light_y": 0.90, "light_x": 0.70,
			"wheel_glb": "res://assets/models/cars/wheel_offroad.glb", "has_integrated_wheels": true,
			"paint": Color(0.82, 0.84, 0.88), "tint": Color(1.0, 1.0, 1.0),
			"mass_kg": 1980.0, "max_speed_kmh": 144.0, "accel": 11.8, "brake_dec": 26.0, "grip": 10.2,
			"wheelbase_f": 1.52, "wheelbase_r": -1.50, "track_x": 0.94, "wheel_radius": 0.41,
			"engine_pitch": 1.06, "horn_freq": 445.0,
			"eye_offset": Vector3(0.42, 1.66, 0.22), "hood_offset": Vector3(0.0, 1.44, 0.98), "is_van": false,
		},
		{
			"id": "hiace_bus", "name": "باص هايس (الفرزة)", "subtitle": "خط إب - بعدان • رؤية بانورامية",
			"body_type": "hiace", "glb_path": "res://assets/models/hd/vehicles/hiace_bus_hd.glb",
			"glb_scale": Vector3(2.38, 2.46, 2.50), "glb_min_y": -0.453, "front_z": 2.38, "rear_z": -2.38, "light_y": 0.88, "light_x": 0.72,
			"wheel_glb": "res://assets/models/cars/wheel_sport.glb", "has_integrated_wheels": true,
			"paint": Color(0.95, 0.96, 0.97), "tint": Color(1.0, 1.0, 1.0),
			"mass_kg": 2300.0, "max_speed_kmh": 122.0, "accel": 9.8, "brake_dec": 22.0, "grip": 9.2,
			"wheelbase_f": 1.44, "wheelbase_r": -1.44, "track_x": 0.92, "wheel_radius": 0.39,
			"engine_pitch": 0.92, "horn_freq": 345.0,
			"eye_offset": Vector3(0.42, 1.74, 1.02), "hood_offset": Vector3(0.0, 1.62, 2.02), "is_van": true,
		},
		{
			"id": "corolla", "name": "تويوتا كورولا", "subtitle": "خفيفة وسلسة • قيادة هادئة وممتعة",
			"body_type": "corolla", "glb_path": "res://assets/models/hd/vehicles/corolla_hd.glb",
			"glb_scale": Vector3(2.20, 2.30, 2.38), "glb_min_y": -0.313, "front_z": 2.26, "rear_z": -2.26, "light_y": 0.76, "light_x": 0.68,
			"wheel_glb": "res://assets/models/cars/wheel_sport.glb", "has_integrated_wheels": true,
			"paint": Color(0.90, 0.92, 0.94), "tint": Color(1.0, 1.0, 1.0),
			"mass_kg": 1380.0, "max_speed_kmh": 160.0, "accel": 12.6, "brake_dec": 28.0, "grip": 11.4,
			"wheelbase_f": 1.34, "wheelbase_r": -1.34, "track_x": 0.88, "wheel_radius": 0.36,
			"engine_pitch": 1.15, "horn_freq": 460.0,
			"eye_offset": Vector3(0.42, 1.56, 0.20), "hood_offset": Vector3(0.0, 1.24, 0.92), "is_van": false,
		},
	]

static func _polish_glb_car_materials(node: Node, tint: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var mesh := mi.mesh
		if mesh != null:
			for s in range(mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var dup := mat.duplicate() as StandardMaterial3D
					dup.albedo_color = dup.albedo_color * tint
					dup.clearcoat_enabled = true
					dup.clearcoat = 0.82
					dup.clearcoat_roughness = 0.12
					dup.roughness = clampf(dup.roughness * 0.76, 0.18, 0.72)
					dup.metallic = maxf(dup.metallic, 0.18)
					dup.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					mi.set_surface_override_material(s, dup)
	for child in node.get_children():
		_polish_glb_car_materials(child, tint)

static func build_exterior(root: Node3D, spec: Dictionary) -> Dictionary:
	for c in root.get_children():
		c.queue_free()

	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.97, 0.88)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.94, 0.78)
	head_mat.emission_energy_multiplier = 1.8

	var brake_mat := StandardMaterial3D.new()
	brake_mat.albedo_color = Color(0.82, 0.08, 0.06)
	brake_mat.emission_enabled = true
	brake_mat.emission = Color(1.0, 0.12, 0.05)
	brake_mat.emission_energy_multiplier = 1.15

	var front_z: float = float(spec.get("front_z", 2.48))
	var rear_z: float = float(spec.get("rear_z", -2.48))
	var light_y: float = float(spec.get("light_y", 0.92))
	var light_x: float = float(spec.get("light_x", 0.72))
	var glb_path: String = str(spec.get("glb_path", ""))
	var loaded_hd := false

	if not glb_path.is_empty():
		var packed = load(glb_path)
		if packed is PackedScene:
			var inst: Node3D = packed.instantiate()
			var sc: Vector3 = spec.get("glb_scale", Vector3(2.4, 2.5, 2.6))
			var min_y: float = float(spec.get("glb_min_y", -0.36))
			inst.scale = sc
			# Equilibrium ground plane sits at local y ~= +0.15m on Jolt 4-wheel suspension -> tires kiss asphalt!
			inst.position = Vector3(0.0, (-min_y * sc.y) + 0.14, 0.0)
			_polish_glb_car_materials(inst, spec.get("tint", Color(1, 1, 1)))
			root.add_child(inst)
			loaded_hd = true

	if not loaded_hd:
		# Safe fallback only if GLB missing
		var paint := StandardMaterial3D.new()
		paint.albedo_color = spec["paint"]
		paint.metallic = 0.28; paint.roughness = 0.22; paint.clearcoat_enabled = true; paint.clearcoat = 0.90
		_box(root, Vector3(1.90, 1.35, 4.70), Vector3(0.0, 1.10, 0.0), paint)

	# Authentic Yemeni Ibb License Plate & Subtle Glowing Brake/Headlight Lenses flush on the HD sculpted body
	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Color(0.95, 0.95, 0.90); plate_mat.roughness = 0.38
	_box(root, Vector3(0.46, 0.14, 0.03), Vector3(0.0, light_y - 0.22, rear_z - 0.01), plate_mat)
	_box(root, Vector3(0.46, 0.14, 0.03), Vector3(0.0, light_y - 0.24, front_z + 0.01), plate_mat)

	# Subtle crisp emissive taillight & headlight glow strips so braking & night driving shine realistically
	var l_xs: Array[float] = [-light_x, light_x]
	for sx in l_xs:
		_box(root, Vector3(0.24, 0.13, 0.03), Vector3(sx, light_y, front_z + 0.01), head_mat)
		_box(root, Vector3(0.18, 0.24, 0.03), Vector3(sx * 1.06, light_y + 0.02, rear_z - 0.01), brake_mat)

	# Authentic Yemeni Shas 79 off-road snorkel along right A-pillar (iconic in Ibb & Ba'dan!)
	if str(spec.get("body_type", "")) == "shas":
		var trim := StandardMaterial3D.new()
		trim.albedo_color = Color(0.08, 0.09, 0.10); trim.roughness = 0.68
		_cyl(root, 0.044, 0.72, Vector3(-0.96, 1.56, 0.62), Vector3(-22.0, 0.0, 0.0), trim)
		_box(root, Vector3(0.12, 0.13, 0.16), Vector3(-0.96, 1.92, 0.52), trim)

	return {"head_mat": head_mat, "brake_mat": brake_mat, "front_z": front_z, "loaded_hd": loaded_hd}

static func build_wheel_visual(parent: Node3D, wheel_glb_path: String, rad: float, visible_wheels: bool = true) -> void:
	for c in parent.get_children():
		c.queue_free()
	parent.visible = visible_wheels
	if not visible_wheels:
		return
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
	var dash_z := 1.76 if is_van else 0.96
	var dash_y := 1.20 if is_van else 1.10

	# Rich tactile PBR automotive cabin materials (soft-touch dark leather, brushed aluminum, walnut trim, clearcoat hood)
	var dash_mat := StandardMaterial3D.new()
	dash_mat.albedo_color = Color(0.10, 0.10, 0.11); dash_mat.roughness = 0.72; dash_mat.metallic = 0.04
	var leather_mat := StandardMaterial3D.new()
	leather_mat.albedo_color = Color(0.14, 0.13, 0.13); leather_mat.roughness = 0.44; leather_mat.metallic = 0.06
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.40, 0.20, 0.09); wood_mat.roughness = 0.18; wood_mat.clearcoat_enabled = true; wood_mat.clearcoat = 0.85
	var chrome_mat := StandardMaterial3D.new()
	chrome_mat.albedo_color = Color(0.88, 0.90, 0.94); chrome_mat.metallic = 0.95; chrome_mat.roughness = 0.12
	var hood_mat := StandardMaterial3D.new()
	hood_mat.albedo_color = (spec["paint"] as Color).darkened(0.04)
	hood_mat.metallic = 0.26; hood_mat.roughness = 0.20; hood_mat.clearcoat_enabled = true; hood_mat.clearcoat = 0.92
	var cluster_bg := StandardMaterial3D.new()
	cluster_bg.albedo_color = Color(0.02, 0.04, 0.06); cluster_bg.roughness = 0.24
	var dial_glow := StandardMaterial3D.new()
	dial_glow.albedo_color = Color(0.20, 0.90, 0.68); dial_glow.emission_enabled = true
	dial_glow.emission = Color(0.24, 0.94, 0.72); dial_glow.emission_energy_multiplier = 1.8
	var needle_glow := StandardMaterial3D.new()
	needle_glow.albedo_color = Color(1.0, 0.34, 0.14); needle_glow.emission_enabled = true
	needle_glow.emission = Color(1.0, 0.36, 0.14); needle_glow.emission_energy_multiplier = 2.2
	var screen_glow := StandardMaterial3D.new()
	screen_glow.albedo_color = Color(0.08, 0.24, 0.36); screen_glow.emission_enabled = true
	screen_glow.emission = Color(0.12, 0.42, 0.62); screen_glow.emission_energy_multiplier = 0.75

	# Sculpted slightly-sloped front hood ("الكبوت") with authentic twin creases — visible cleanly ahead!
	if not is_van:
		var hood_main := _box(root, Vector3(1.76, 0.09, 1.38), Vector3(0.0, dash_y + 0.08, dash_z + 0.86), hood_mat)
		hood_main.rotation_degrees = Vector3(2.6, 0.0, 0.0)
		var hood_bulge := _box(root, Vector3(0.84, 0.045, 1.24), Vector3(0.0, dash_y + 0.135, dash_z + 0.84), hood_mat)
		hood_bulge.rotation_degrees = Vector3(2.6, 0.0, 0.0)
		# Crisp sculpted side ridges & low-profile wipers
		var ridge_xs: Array[float] = [-0.74, 0.74]
		for rx in ridge_xs:
			var r_b := _box(root, Vector3(0.12, 0.04, 1.28), Vector3(rx, dash_y + 0.13, dash_z + 0.84), hood_mat)
			r_b.rotation_degrees = Vector3(2.6, 0.0, 0.0)
		_box(root, Vector3(0.54, 0.014, 0.018), Vector3(0.28, dash_y + 0.14, dash_z + 0.24), dash_mat)
		_box(root, Vector3(0.52, 0.014, 0.018), Vector3(-0.34, dash_y + 0.14, dash_z + 0.24), dash_mat)
		# Exterior chrome/matte mirrors + Shas snorkel at right A-pillar
		var m_xs: Array[float] = [-1.08, 1.08]
		for sx in m_xs:
			_box(root, Vector3(0.13, 0.085, 0.055), Vector3(sx, dash_y + 0.24, dash_z + 0.08), chrome_mat)
		if str(spec.get("body_type", "")) == "shas":
			var sn := _cyl(root, 0.040, 0.72, Vector3(-1.02, dash_y + 0.56, dash_z - 0.12), Vector3(-22.0, 0.0, 0.0), dash_mat)
			sn.name = "CockpitSnorkel"

	# Sleek curved-edge low-profile dashboard + walnut wood trim + infotainment screen + air vents
	_box(root, Vector3(1.90, 0.20, 0.56), Vector3(0.0, dash_y, dash_z), leather_mat)
	_box(root, Vector3(1.92, 0.54, 0.42), Vector3(0.0, dash_y - 0.34, dash_z - 0.06), dash_mat)
	_box(root, Vector3(1.78, 0.042, 0.045), Vector3(0.0, dash_y + 0.045, dash_z - 0.27), wood_mat)
	_box(root, Vector3(0.32, 0.14, 0.036), Vector3(0.0, dash_y + 0.01, dash_z - 0.28), cluster_bg)
	_box(root, Vector3(0.28, 0.11, 0.010), Vector3(0.0, dash_y + 0.01, dash_z - 0.295), screen_glow)
	var v_xs: Array[float] = [-0.26, 0.14]
	for vx in v_xs:
		_box(root, Vector3(0.085, 0.06, 0.036), Vector3(vx, dash_y + 0.075, dash_z - 0.275), cluster_bg)

	# Hooded Optitron Instrument Cluster right behind the sculpted HD steering wheel
	var drv_x := 0.42
	_box(root, Vector3(0.42, 0.135, 0.12), Vector3(drv_x, dash_y + 0.14, dash_z - 0.10), leather_mat)
	_box(root, Vector3(0.36, 0.105, 0.025), Vector3(drv_x, dash_y + 0.135, dash_z - 0.155), cluster_bg)
	var d_xs: Array[float] = [drv_x - 0.09, drv_x + 0.09]
	for dx in d_xs:
		var ring_d := MeshInstance3D.new()
		var td := TorusMesh.new(); td.inner_radius = 0.031; td.outer_radius = 0.039; td.rings = 20; td.ring_segments = 8; td.material = dial_glow
		ring_d.mesh = td; ring_d.position = Vector3(dx, dash_y + 0.135, dash_z - 0.168); ring_d.rotation_degrees = Vector3(90, 0, 0)
		root.add_child(ring_d)
		_box(root, Vector3(0.007, 0.029, 0.008), Vector3(dx, dash_y + 0.142, dash_z - 0.172), needle_glow)

	# Ultra-slim wide A-pillars pushed to outer edges + sleek roof header -> >85% UNOBSTRUCTED SCENIC VIEW!
	var a_xs: Array[float] = [-1.05, 1.05]
	for sx in a_xs:
		var p := _box(root, Vector3(0.026, 0.90, 0.036), Vector3(sx, dash_y + 0.56, dash_z - 0.14), dash_mat)
		p.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
	_box(root, Vector3(2.16, 0.034, 0.07), Vector3(0.0, dash_y + 0.99, dash_z - 0.22), dash_mat)
	var mirror_glass := StandardMaterial3D.new()
	mirror_glass.albedo_color = Color(0.16, 0.22, 0.28); mirror_glass.metallic = 0.85; mirror_glass.roughness = 0.08
	_box(root, Vector3(0.012, 0.035, 0.012), Vector3(0.0, dash_y + 0.96, dash_z - 0.18), dash_mat)
	_box(root, Vector3(0.145, 0.028, 0.014), Vector3(0.0, dash_y + 0.935, dash_z - 0.18), dash_mat)
	_box(root, Vector3(0.135, 0.022, 0.004), Vector3(0.0, dash_y + 0.935, dash_z - 0.188), mirror_glass)

	# REAL SCULPTED 3D LEATHER & SILVER STEERING WHEEL (steering_wheel_hd.glb — ~19k tris!)
	var pivot := Node3D.new()
	pivot.position = Vector3(drv_x, dash_y + 0.22, dash_z - 0.27)
	pivot.rotation_degrees = Vector3(17.0, 0.0, 0.0)
	root.add_child(pivot)

	var sw_packed = load("res://assets/models/hd/cockpit/steering_wheel_hd.glb")
	if sw_packed is PackedScene:
		var sw_inst: Node3D = sw_packed.instantiate()
		# steering_wheel_hd.glb is 1.90m diameter in XY plane -> scale 0.168 = crisp 0.32m wheel facing driver!
		sw_inst.scale = Vector3(0.168, 0.168, 0.168)
		sw_inst.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		pivot.add_child(sw_inst)
	else:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new(); torus.inner_radius = 0.116; torus.outer_radius = 0.138; torus.rings = 28; torus.ring_segments = 12; torus.material = leather_mat
		ring.mesh = torus; ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		pivot.add_child(ring)

	return pivot

static func _box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz; bm.material = mat
	mi.mesh = bm; mi.position = pos
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, rad: float, h: float, pos: Vector3, rot_deg: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rad; cm.bottom_radius = rad; cm.height = h; cm.radial_segments = 14; cm.material = mat
	mi.mesh = cm; mi.position = pos; mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi
