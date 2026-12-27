class_name YemenCityBuilder
extends Node3D

## Builds the REAL satellite-traced Yemeni city of Ibb & Ba'dan villages from res://data/ibb_real_buildings.json:
## - 1,350 real OSM buildings at exact GPS footprints, widths, depths & orientations with baked Yemeni stone/window/Qamariya facades
## - Real Al-Majd Roundabout (جولة المجد / مثلث المواصلات), striped Yemeni sidewalks & street lamps
## - 58 real named Yemeni POIs (مستشفى المجد, فرزة إب بعدان, محطة مارح, مطعم الأخوين, أسواق مكة, جامع معاذ بن جبل, ...)
## - Full 3D Petrol Stations, Domed Mosques with Minarets & 60 animated Yemeni pedestrians walking on sidewalks!

class Pedestrian:
	var root: Node3D
	var leg_l: Node3D
	var leg_r: Node3D
	var base_pos: Vector3
	var walk_dir: Vector3
	var phase: float
	var speed: float
	var walk_range: float

var _pedestrians: Array[Pedestrian] = []
var _lamp_bulb_mat: StandardMaterial3D
var _shop_glow_mat: StandardMaterial3D
var _elapsed: float = 0.0

func build_city(world: YemenWorld) -> void:
	var raw := FileAccess.get_file_as_string("res://data/ibb_real_buildings.json")
	if raw.is_empty():
		return
	var parsed: Dictionary = JSON.parse_string(raw)

	var facade_yemen := _make_yemeni_facade_material(false)
	var facade_shop := _make_yemeni_facade_material(true)
	var facade_modern := _make_modern_hospital_material()

	_lamp_bulb_mat = StandardMaterial3D.new()
	_lamp_bulb_mat.albedo_color = Color(1.0, 0.94, 0.78)
	_lamp_bulb_mat.emission_enabled = true
	_lamp_bulb_mat.emission = Color(1.0, 0.84, 0.48)
	_lamp_bulb_mat.emission_energy_multiplier = 0.6

	_shop_glow_mat = StandardMaterial3D.new()
	_shop_glow_mat.albedo_color = Color(1.0, 0.96, 0.86)
	_shop_glow_mat.emission_enabled = true
	_shop_glow_mat.emission = Color(1.0, 0.88, 0.62)
	_shop_glow_mat.emission_energy_multiplier = 0.8

	_build_city_sidewalks_and_lamps(world)
	if parsed.has("roundabout") and parsed["roundabout"] != null:
		_build_almajd_roundabout(world, parsed["roundabout"])

	var raw_blds: Array = parsed.get("buildings", [])
	_build_real_osm_buildings(world, raw_blds, facade_yemen, facade_shop, facade_modern)

	var raw_pois: Array = parsed.get("pois", [])
	_build_real_named_pois(world, raw_pois)

	_build_yemeni_pedestrians(world)

func _make_yemeni_facade_material(with_shopfront: bool) -> StandardMaterial3D:
	# Bake crisp 512x512 authentic Yemeni basalt/limestone facade with arched Qamariya windows & ground-floor shops!
	var img := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	var stone_base := Color(0.84, 0.78, 0.68)
	var basalt_band := Color(0.32, 0.29, 0.27)
	var mortar := Color(0.68, 0.63, 0.56)
	var white_trim := Color(0.96, 0.96, 0.93)
	var win_glass := Color(0.11, 0.16, 0.22)
	var wood_shutter := Color(0.34, 0.20, 0.12)
	var qamariya_col := Color(0.82, 0.88, 0.94)
	var shop_shutter := Color(0.24, 0.34, 0.44)
	var awning_a := Color(0.76, 0.18, 0.16)
	var awning_b := Color(0.95, 0.94, 0.90)

	img.fill(stone_base)

	# Horizontal Yemeni masonry stone courses + decorative basalt & white plaster bands (حزام يمني)
	for y in range(512):
		if y % 16 == 0:
			for x in range(512):
				img.set_pixel(x, y, mortar)
		# Traditional dark basalt foundation & decorative middle belts
		if y >= 480 or (y >= 118 and y <= 132) or (y >= 246 and y <= 260) or (y >= 12 and y <= 24):
			for x in range(512):
				img.set_pixel(x, y, basalt_band)
		if (y >= 25 and y <= 34) or (y >= 133 and y <= 140) or (y >= 261 and y <= 268):
			for x in range(512):
				img.set_pixel(x, y, white_trim)

	# Upper floors: 4 columns x 3 stories of Yemeni windows with arched white Qamariyat!
	var floor_ys: Array[int] = [52, 162, 286]
	for fy in floor_ys:
		for col in range(4):
			var wx0: int = 24 + col * 124
			# White plaster Qamariya arch frame above window
			for dy in range(-18, 0):
				var half_w := int(sqrt(maxf(0.0, 1.0 - pow(float(dy) / 18.0, 2.0))) * 32.0)
				for dx in range(-half_w, half_w):
					var px := wx0 + 38 + dx
					var py := fy + dy
					if px >= 0 and px < 512 and py >= 0 and py < 512:
						img.set_pixel(px, py, white_trim if abs(dx) > half_w - 5 or dy < -14 else qamariya_col)
			# Rectangular dark window + carved wood frame
			for dy in range(0, 56):
				for dx in range(0, 76):
					var px := wx0 + dx
					var py := fy + dy
					var is_frame := (dx < 6 or dx >= 70 or dy < 5 or dy >= 51 or (dx >= 36 and dx <= 40))
					img.set_pixel(px, py, wood_shutter if is_frame else win_glass)

	# Ground floor: Commercial Yemeni shopfronts with striped awnings & rolling metal shutters!
	if with_shopfront:
		for col in range(3):
			var sx0: int = 18 + col * 164
			# Colorful striped Yemeni shop awning (مظلة محل)
			for dy in range(374, 404):
				for dx in range(0, 140):
					var stripe_col := awning_a if ((dx / 14) % 2 == 0) else awning_b
					img.set_pixel(sx0 + dx, dy, stripe_col)
			# Shop doorway / metal rolling shutter
			for dy in range(404, 508):
				for dx in range(6, 134):
					var c := shop_shutter.darkened(0.18) if (dy % 8 == 0) else shop_shutter
					if col == 1 and dy > 416 and dy < 482 and dx > 22 and dx < 112:
						c = Color(0.95, 0.86, 0.62) # Warm open lit shop interior!
					img.set_pixel(sx0 + dx, dy, c)

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.82
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func _make_modern_hospital_material() -> StandardMaterial3D:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.93, 0.95, 0.97))
	var blue_glass := Color(0.14, 0.34, 0.54)
	var band := Color(0.10, 0.42, 0.68)
	for y in range(256):
		if y < 22 or (y >= 122 and y <= 132):
			for x in range(256): img.set_pixel(x, y, band)
	var rys: Array[int] = [38, 92, 146, 200]
	for ry in rys:
		for c in range(4):
			var x0 := 14 + c * 60
			for dy in range(34):
				for dx in range(44):
					img.set_pixel(x0 + dx, ry + dy, blue_glass)
	img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.45
	mat.metallic = 0.18
	return mat

func _build_city_sidewalks_and_lamps(world: YemenWorld) -> void:
	# Striped black-and-white Yemeni concrete sidewalks & street light poles along the Ibb city corridor (first ~4.5 km!)
	var city_end := mini(world.road_points.size() - 2, 175)
	if city_end < 4:
		return

	var sw_st := SurfaceTool.new()
	sw_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner_off := YemenWorld.ROAD_HALF_WIDTH + 0.05
	var outer_off := YemenWorld.ROAD_HALF_WIDTH + 3.2
	var sw_h := 0.28

	for i in range(city_end):
		var p0 := world.road_points[i]
		var p1 := world.road_points[i + 1]
		var r0 := world.road_tangents[i].cross(Vector3.UP).normalized()
		var r1 := world.road_tangents[i + 1].cross(Vector3.UP).normalized()
		var v0 := world.road_cum_dist[i] / 6.0
		var v1 := world.road_cum_dist[i + 1] / 6.0

		# Left sidewalk (clockwise upward +Y)
		var li0 := p0 - r0 * inner_off + Vector3(0, sw_h, 0)
		var lo0 := p0 - r0 * outer_off + Vector3(0, sw_h, 0)
		var li1 := p1 - r1 * inner_off + Vector3(0, sw_h, 0)
		var lo1 := p1 - r1 * outer_off + Vector3(0, sw_h, 0)
		sw_st.set_uv(Vector2(0, v0)); sw_st.add_vertex(lo0)
		sw_st.set_uv(Vector2(0, v1)); sw_st.add_vertex(lo1)
		sw_st.set_uv(Vector2(1, v0)); sw_st.add_vertex(li0)
		sw_st.set_uv(Vector2(1, v0)); sw_st.add_vertex(li0)
		sw_st.set_uv(Vector2(0, v1)); sw_st.add_vertex(lo1)
		sw_st.set_uv(Vector2(1, v1)); sw_st.add_vertex(li1)

		# Right sidewalk (clockwise upward +Y)
		var ri0 := p0 + r0 * inner_off + Vector3(0, sw_h, 0)
		var ro0 := p0 + r0 * outer_off + Vector3(0, sw_h, 0)
		var ri1 := p1 + r1 * inner_off + Vector3(0, sw_h, 0)
		var ro1 := p1 + r1 * outer_off + Vector3(0, sw_h, 0)
		sw_st.set_uv(Vector2(1, v0)); sw_st.add_vertex(ri0)
		sw_st.set_uv(Vector2(1, v1)); sw_st.add_vertex(ri1)
		sw_st.set_uv(Vector2(0, v0)); sw_st.add_vertex(ro0)
		sw_st.set_uv(Vector2(0, v0)); sw_st.add_vertex(ro0)
		sw_st.set_uv(Vector2(1, v1)); sw_st.add_vertex(ri1)
		sw_st.set_uv(Vector2(0, v1)); sw_st.add_vertex(ro1)

	sw_st.generate_normals()
	var sw_mesh := sw_st.commit()

	# Striped black & white Yemeni curb + grey paving tiles texture
	var curb_img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	curb_img.fill(Color(0.66, 0.65, 0.63))
	for y in range(128):
		var is_white := ((y / 32) % 2 == 0)
		for x in range(106, 128):
			curb_img.set_pixel(x, y, Color(0.95, 0.95, 0.93) if is_white else Color(0.14, 0.14, 0.15))
		if y % 32 == 0:
			for x in range(106): curb_img.set_pixel(x, y, Color(0.52, 0.51, 0.50))
	curb_img.generate_mipmaps()
	var sw_mat := StandardMaterial3D.new()
	sw_mat.albedo_texture = ImageTexture.create_from_image(curb_img)
	sw_mat.roughness = 0.88
	sw_mesh.surface_set_material(0, sw_mat)

	var sw_mi := MeshInstance3D.new()
	sw_mi.name = "IbbCitySidewalks"
	sw_mi.mesh = sw_mesh
	add_child(sw_mi)

	# Street light poles along city corridor + Al-Dawj & Shawt Al-Faras markets
	var pole_xfs: Array[Transform3D] = []
	var bulb_xfs: Array[Transform3D] = []
	var lamp_indices: Array[int] = []
	for i in range(2, city_end, 3):
		lamp_indices.append(i)
	var dawj_i := world.get_landmark_index("dawj")
	for i in range(maxi(0, dawj_i - 10), mini(world.road_points.size() - 1, dawj_i + 10), 3):
		lamp_indices.append(i)
	var shawt_i := world.get_landmark_index("shawt")
	for i in range(maxi(0, shawt_i - 10), mini(world.road_points.size() - 1, shawt_i + 10), 3):
		lamp_indices.append(i)

	for idx in lamp_indices:
		var rp := world.road_points[idx]
		var fwd := world.road_tangents[idx]
		var right := fwd.cross(Vector3.UP).normalized()
		var side := 1.0 if (idx % 2 == 0) else -1.0
		var base := rp + right * (side * (YemenWorld.ROAD_HALF_WIDTH + 1.4))
		var yaw := atan2(fwd.x, fwd.z)
		pole_xfs.append(Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, 3.6, 0)))
		bulb_xfs.append(Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, 7.1, 0) - right * (side * 1.1)))

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.32, 0.35, 0.38)
	pole_mat.metallic = 0.65; pole_mat.roughness = 0.42
	var pole_m := CylinderMesh.new()
	pole_m.top_radius = 0.08; pole_m.bottom_radius = 0.14; pole_m.height = 7.2; pole_m.radial_segments = 8
	pole_m.material = pole_mat
	_spawn_mm("IbbStreetLampPoles", pole_m, pole_xfs)

	var bulb_m := BoxMesh.new()
	bulb_m.size = Vector3(0.9, 0.16, 0.34); bulb_m.material = _lamp_bulb_mat
	_spawn_mm("IbbStreetLampBulbs", bulb_m, bulb_xfs)

func _build_almajd_roundabout(world: YemenWorld, rb: Dictionary) -> void:
	# Authentic Yemeni Roundabout landmark at جولة المجد / مثلث المواصلات!
	var rx: float = float(rb["x"])
	var rz: float = float(rb["z"])
	var ry: float = float(rb["ry"])
	var root := Node3D.new()
	root.name = "AlMajdRoundabout"
	root.position = Vector3(rx, ry + 0.18, rz)
	add_child(root)

	# Striped circular curb island + lush green garden + Yemeni stone arch monument
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.88, 0.85, 0.78); stone_mat.roughness = 0.8
	var grass_m := StandardMaterial3D.new()
	grass_m.albedo_color = Color(0.18, 0.46, 0.18); grass_m.roughness = 0.9

	var base_cyl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 4.6; cm.bottom_radius = 4.8; cm.height = 0.55; cm.radial_segments = 24; cm.material = stone_mat
	base_cyl.mesh = cm; base_cyl.position = Vector3(0, 0.27, 0)
	root.add_child(base_cyl)

	var grass_cyl := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 4.1; gm.bottom_radius = 4.2; gm.height = 0.62; gm.radial_segments = 24; gm.material = grass_m
	grass_cyl.mesh = gm; grass_cyl.position = Vector3(0, 0.32, 0)
	root.add_child(grass_cyl)

	# Iconic Yemeni roundabout central pillar monument
	var pil := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.45; pm.bottom_radius = 0.95; pm.height = 6.2; pm.radial_segments = 12; pm.material = stone_mat
	pil.mesh = pm; pil.position = Vector3(0, 3.4, 0)
	root.add_child(pil)

	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")
	var lbl := Label3D.new()
	lbl.text = "جولة مستشفى المجد\nمثلث المواصلات • إب"
	lbl.font = sign_font
	lbl.font_size = 56
	lbl.pixel_size = 0.011
	lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lbl.modulate = Color(1.0, 0.96, 0.78)
	lbl.outline_size = 8
	lbl.outline_modulate = Color(0.05, 0.15, 0.10)
	lbl.position = Vector3(0, 7.6, 0)
	root.add_child(lbl)

	# Keep world parameter referenced cleanly
	var _w := world

func _build_real_osm_buildings(world: YemenWorld, raw_blds: Array, f_yemen: Material, f_shop: Material, f_modern: Material) -> void:
	var house_xfs: Array[Transform3D] = []
	var shop_xfs: Array[Transform3D] = []
	var modern_xfs: Array[Transform3D] = []
	var tank_xfs: Array[Transform3D] = []
	var roof_xfs: Array[Transform3D] = []

	# Static collision container for roadside city buildings (Layer 2 = obstacle walls!)
	var col_body := StaticBody3D.new()
	col_body.name = "RealOSMBuildingColliders"
	col_body.collision_layer = 2
	col_body.collision_mask = 0
	add_child(col_body)

	var col_count := 0
	for b in raw_blds:
		var bx: float = float(b["x"])
		var bz: float = float(b["z"])
		var bw: float = float(b["w"])
		var bd: float = float(b["d"])
		var bh: float = float(b["h"])
		var yaw: float = float(b["yaw"])
		var rd: float = float(b["rd"])
		var kind: String = str(b["k"])

		# Seat building firmly at ground level (blending road height near street so buildings sit cleanly on sidewalks!)
		var th := world.sample_terrain_height(bx, bz)
		var ry: float = float(b["ry"])
		var ground_y := lerpf(ry - 0.15, th, clampf((rd - 12.0) / 35.0, 0.0, 1.0))

		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(bw, bh, bd))
		var center := Vector3(bx, ground_y + bh * 0.5 - 0.6, bz)
		var xf := Transform3D(basis, center)

		if kind == "hospital":
			modern_xfs.append(xf)
		elif kind == "shop":
			shop_xfs.append(xf)
		else:
			house_xfs.append(xf)

		# Rooftop parapet slab + iconic Yemeni rooftop water tank (خزان ماء على السطح!)
		var roof_b := Basis(Vector3.UP, yaw).scaled(Vector3(bw + 0.35, 0.55, bd + 0.35))
		roof_xfs.append(Transform3D(roof_b, Vector3(bx, ground_y + bh - 0.55, bz)))
		if int(absf(bx + bz)) % 2 == 0:
			tank_xfs.append(Transform3D(Basis.IDENTITY, Vector3(bx + 1.2, ground_y + bh + 0.55, bz - 0.8)))

		# Add lightweight box collider for street-front buildings (closest 220 buildings)
		if rd < 34.0 and col_count < 220:
			var cs := CollisionShape3D.new()
			var cbox := BoxShape3D.new()
			cbox.size = Vector3(bw, bh, bd)
			cs.shape = cbox
			cs.transform = Transform3D(Basis(Vector3.UP, yaw), center)
			col_body.add_child(cs)
			col_count += 1

	var unit_box_house := BoxMesh.new(); unit_box_house.size = Vector3.ONE; unit_box_house.material = f_yemen
	_spawn_mm("RealYemenHouses", unit_box_house, house_xfs)

	var unit_box_shop := BoxMesh.new(); unit_box_shop.size = Vector3.ONE; unit_box_shop.material = f_shop
	_spawn_mm("RealYemenShops", unit_box_shop, shop_xfs)

	var unit_box_mod := BoxMesh.new(); unit_box_mod.size = Vector3.ONE; unit_box_mod.material = f_modern
	_spawn_mm("RealYemenModernBuildings", unit_box_mod, modern_xfs)

	var roof_mat := StandardMaterial3D.new(); roof_mat.albedo_color = Color(0.76, 0.72, 0.66); roof_mat.roughness = 0.88
	var roof_m := BoxMesh.new(); roof_m.size = Vector3.ONE; roof_m.material = roof_mat
	_spawn_mm("RealYemenRoofs", roof_m, roof_xfs)

	var tank_mat := StandardMaterial3D.new(); tank_mat.albedo_color = Color(0.16, 0.17, 0.19); tank_mat.roughness = 0.45
	var tank_m := CylinderMesh.new(); tank_m.top_radius = 0.72; tank_m.bottom_radius = 0.72; tank_m.height = 1.45; tank_m.radial_segments = 10; tank_m.material = tank_mat
	_spawn_mm("RooftopWaterTanks", tank_m, tank_xfs)

func _build_real_named_pois(world: YemenWorld, raw_pois: Array) -> void:
	var sign_font: Font = load("res://assets/fonts/Cairo.ttf")

	var mosque_white := StandardMaterial3D.new(); mosque_white.albedo_color = Color(0.96, 0.96, 0.94); mosque_white.roughness = 0.72
	var dome_gold := StandardMaterial3D.new(); dome_gold.albedo_color = Color(0.86, 0.72, 0.28); dome_gold.metallic = 0.55; dome_gold.roughness = 0.28
	var fuel_red := StandardMaterial3D.new(); fuel_red.albedo_color = Color(0.82, 0.14, 0.12); fuel_red.roughness = 0.42
	var fuel_white := StandardMaterial3D.new(); fuel_white.albedo_color = Color(0.95, 0.95, 0.95); fuel_white.roughness = 0.5

	for p in raw_pois:
		var pname: String = str(p["name"])
		var kind: String = str(p["kind"])
		var px: float = float(p["x"])
		var pz: float = float(p["z"])
		var ry: float = float(p["ry"])
		var rd: float = float(p["rd"])
		var ri: int = clampi(int(p["ri"]), 0, world.road_points.size() - 1)

		var rp := world.road_points[ri]
		var fwd := world.road_tangents[ri]
		var right := fwd.cross(Vector3.UP).normalized()
		# Push POI slightly off asphalt if raw OSM coordinate sits inside road width
		var to_p := Vector3(px - rp.x, 0.0, pz - rp.z)
		var side_sign := 1.0 if to_p.dot(right) >= 0.0 else -1.0
		var pos := Vector3(px, ry, pz)
		if rd < 11.5:
			pos = rp + right * (side_sign * 12.2)

		var poi_root := Node3D.new()
		poi_root.position = pos
		add_child(poi_root)

		# Build recognizable 3D structure for real Mosques & Petrol Stations!
		var label_y := 5.6
		if kind == "place_of_worship" or "جامع" in pname or "مسجد" in pname:
			label_y = 14.5
			var hall := MeshInstance3D.new()
			var hm := BoxMesh.new(); hm.size = Vector3(11.0, 6.2, 11.0); hm.material = mosque_white
			hall.mesh = hm; hall.position = Vector3(0, 3.1, 0)
			poi_root.add_child(hall)
			var dome := MeshInstance3D.new()
			var dm := SphereMesh.new(); dm.radius = 3.6; dm.height = 5.0; dm.material = dome_gold
			dome.mesh = dm; dome.position = Vector3(0, 6.6, 0)
			poi_root.add_child(dome)
			var mina := MeshInstance3D.new()
			var mm := CylinderMesh.new(); mm.top_radius = 0.7; mm.bottom_radius = 1.1; mm.height = 17.0; mm.material = mosque_white
			mina.mesh = mm; mina.position = Vector3(4.8, 8.5, 4.8)
			poi_root.add_child(mina)
		elif kind == "fuel" or "محطة" in pname:
			label_y = 6.8
			var canopy := MeshInstance3D.new()
			var cm := BoxMesh.new(); cm.size = Vector3(12.0, 1.1, 7.0); cm.material = fuel_red
			canopy.mesh = cm; canopy.position = Vector3(0, 4.8, 0)
			poi_root.add_child(canopy)
			var pxs: Array[float] = [-4.2, 4.2]
			for cx in pxs:
				var col := MeshInstance3D.new()
				var clm := BoxMesh.new(); clm.size = Vector3(0.55, 4.6, 0.55); clm.material = fuel_white
				col.mesh = clm; col.position = Vector3(cx, 2.3, 0)
				poi_root.add_child(col)
				var pump := MeshInstance3D.new()
				var ppm := BoxMesh.new(); ppm.size = Vector3(0.85, 1.65, 0.65); ppm.material = fuel_red
				pump.mesh = ppm; pump.position = Vector3(cx, 0.85, 1.2)
				poi_root.add_child(pump)

		# Crisp glowing billboard Arabic storefront signboard visible from every approach!
		var badge_col := Color(0.98, 0.96, 0.86)
		var out_col := Color(0.06, 0.24, 0.16)
		if kind == "hospital" or kind == "clinic":
			badge_col = Color(0.92, 0.98, 1.0); out_col = Color(0.06, 0.28, 0.54)
		elif kind == "restaurant" or kind == "fuel":
			badge_col = Color(1.0, 0.92, 0.62); out_col = Color(0.46, 0.10, 0.08)

		var lbl := Label3D.new()
		lbl.text = pname
		lbl.font = sign_font
		lbl.font_size = 44
		lbl.pixel_size = 0.011
		lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		lbl.modulate = badge_col
		lbl.outline_size = 7
		lbl.outline_modulate = out_col
		lbl.position = Vector3(0, label_y, 0)
		poi_root.add_child(lbl)

func _build_yemeni_pedestrians(world: YemenWorld) -> void:
	# 60 animated Yemeni pedestrians wearing traditional Thobe / Ma'awiz + shawl walking along sidewalks!
	var rng := RandomNumberGenerator.new()
	rng.seed = 96744

	var skin_mat := StandardMaterial3D.new(); skin_mat.albedo_color = Color(0.76, 0.58, 0.44); skin_mat.roughness = 0.78
	var thobe_colors: Array[Color] = [
		Color(0.95, 0.94, 0.91), # Classic Yemeni white thobe
		Color(0.86, 0.83, 0.76), # Cream thobe
		Color(0.24, 0.30, 0.38), # Jacket over thobe
		Color(0.38, 0.24, 0.16), # Traditional brown jacket
	]
	var maawiz_colors: Array[Color] = [
		Color(0.18, 0.26, 0.36),
		Color(0.54, 0.18, 0.16),
		Color(0.16, 0.36, 0.22),
		Color(0.93, 0.92, 0.88),
	]
	var shawl_mat := StandardMaterial3D.new(); shawl_mat.albedo_color = Color(0.88, 0.24, 0.20); shawl_mat.roughness = 0.85

	var head_m := SphereMesh.new(); head_m.radius = 0.16; head_m.height = 0.32; head_m.radial_segments = 8; head_m.rings = 5; head_m.material = skin_mat
	var turban_m := CylinderMesh.new(); turban_m.top_radius = 0.17; turban_m.bottom_radius = 0.18; turban_m.height = 0.12; turban_m.radial_segments = 8; turban_m.material = shawl_mat
	var leg_m := BoxMesh.new(); leg_m.size = Vector3(0.14, 0.68, 0.14)

	# Spawn pedestrians densely along Ibb city street (Al-Majd -> Khat Ba'dan) & Al-Dawj/Shawt Al-Faras markets
	var spawn_idxs: Array[int] = []
	for i in range(1, mini(160, world.road_points.size() - 2), 3):
		spawn_idxs.append(i)
	var dawj_i := world.get_landmark_index("dawj")
	for i in range(maxi(0, dawj_i - 8), mini(world.road_points.size() - 2, dawj_i + 8), 3):
		spawn_idxs.append(i)
	var shawt_i := world.get_landmark_index("shawt")
	for i in range(maxi(0, shawt_i - 8), mini(world.road_points.size() - 2, shawt_i + 8), 3):
		spawn_idxs.append(i)

	var count := 0
	for idx in spawn_idxs:
		if count >= 60:
			break
		count += 1
		var rp := world.road_points[idx]
		var fwd := world.road_tangents[idx]
		var right := fwd.cross(Vector3.UP).normalized()
		var side := 1.0 if (count % 2 == 0) else -1.0
		var base := rp + right * (side * (YemenWorld.ROAD_HALF_WIDTH + 1.85)) + Vector3(0, 0.30, 0)

		var p_node := Node3D.new()
		p_node.position = base
		add_child(p_node)

		var top_mat := StandardMaterial3D.new()
		top_mat.albedo_color = thobe_colors[count % thobe_colors.size()]; top_mat.roughness = 0.85
		var bot_mat := StandardMaterial3D.new()
		bot_mat.albedo_color = maawiz_colors[(count * 3) % maawiz_colors.size()]; bot_mat.roughness = 0.85

		var torso := MeshInstance3D.new()
		var tm := BoxMesh.new(); tm.size = Vector3(0.42, 0.62, 0.24); tm.material = top_mat
		torso.mesh = tm; torso.position = Vector3(0, 1.04, 0)
		p_node.add_child(torso)

		var head := MeshInstance3D.new()
		head.mesh = head_m; head.position = Vector3(0, 1.52, 0)
		p_node.add_child(head)

		var turb := MeshInstance3D.new()
		turb.mesh = turban_m; turb.position = Vector3(0, 1.64, 0)
		p_node.add_child(turb)

		var leg_l := Node3D.new(); leg_l.position = Vector3(-0.11, 0.70, 0); p_node.add_child(leg_l)
		var ml := MeshInstance3D.new(); var lm1 := leg_m.duplicate() as BoxMesh; lm1.material = bot_mat
		ml.mesh = lm1; ml.position = Vector3(0, -0.34, 0); leg_l.add_child(ml)

		var leg_r := Node3D.new(); leg_r.position = Vector3(0.11, 0.70, 0); p_node.add_child(leg_r)
		var mr := MeshInstance3D.new(); var lm2 := leg_m.duplicate() as BoxMesh; lm2.material = bot_mat
		mr.mesh = lm2; mr.position = Vector3(0, -0.34, 0); leg_r.add_child(mr)

		var ped := Pedestrian.new()
		ped.root = p_node
		ped.leg_l = leg_l
		ped.leg_r = leg_r
		ped.base_pos = base
		ped.walk_dir = fwd * (1.0 if count % 3 != 0 else -1.0)
		ped.phase = rng.randf_range(0.0, TAU)
		ped.speed = rng.randf_range(0.95, 1.45)
		ped.walk_range = rng.randf_range(6.0, 14.0)
		_pedestrians.append(ped)

func update_city(dt: float, player_pos: Vector3, time_mode: int) -> void:
	_elapsed += dt
	if _lamp_bulb_mat:
		var glow := 4.5 if time_mode == 2 else (2.2 if time_mode == 1 else 0.4)
		_lamp_bulb_mat.emission_energy_multiplier = lerpf(_lamp_bulb_mat.emission_energy_multiplier, glow, 1.0 - exp(-3.0 * dt))

	for ped in _pedestrians:
		if ped.base_pos.distance_squared_to(player_pos) > 32000.0:
			continue
		ped.phase += dt * ped.speed
		var offset := sin(ped.phase * 0.35) * ped.walk_range
		var move_sign := 1.0 if cos(ped.phase * 0.35) >= 0.0 else -1.0
		var pos := ped.base_pos + ped.walk_dir * offset
		ped.root.position = pos
		var look_d := ped.walk_dir * move_sign
		if look_d.length_squared() > 0.001:
			ped.root.look_at(pos + look_d, Vector3.UP)
		var swing := sin(ped.phase * 4.5) * 0.48
		ped.leg_l.rotation.x = swing
		ped.leg_r.rotation.x = -swing

func _spawn_mm(node_name: String, mesh: Mesh, xfs: Array[Transform3D]) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	add_child(mmi)
