extends Node3D

## Yemen Drive v3.0: Al-Majd Hospital / Al-Muwassalat Roundabout (Ibb) -> Naqeel Ba'dan -> Hisan -> Shalal Al-Dawj -> Shawt Al-Faras -> Dalal
## - Real 38.42 km GIS highway + 1,506 real OSM satellite buildings + 76 real named Yemeni shops/mosques/hospitals + 60 pedestrians
## - 100% Rock-solid un-flippable 4-wheel raycast physics + 6 iconic Yemeni vehicles + Default Button Steering

var world: YemenWorld
var cruiser: YemenCruiser
var traffic: TrafficManager
var audio_mgr: YemenAudio
var hud: HudController

var _hud_timer: float = 0.0

func _ready() -> void:
	# 1. Build the 38.42 km real GIS world + real OSM Ibb city street (Al-Majd -> Al-Dawj -> Dalal)
	world = YemenWorld.new()
	world.name = "YemenWorld"
	add_child(world)
	world.build_world()

	# 2. Spawn the player's Shas 79 right at مثلث المواصلات (CP1 — Segment 1 Start)!
	cruiser = YemenCruiser.new()
	cruiser.name = "YemenCruiser"
	add_child(cruiser)
	var start_idx := world.get_landmark_index("cp1_almuwassalat")
	cruiser.place_on_road(world, start_idx)

	# 3. Spawn Yemeni AI traffic vehicles along the 8.91 km highway
	traffic = TrafficManager.new()
	traffic.name = "TrafficManager"
	add_child(traffic)
	traffic.setup(world)

	# 4. Initialize distortion-free mobile audio & Toyota horn
	var user_args := OS.get_cmdline_user_args()
	var is_capture := user_args.has("--capture-shots")
	audio_mgr = YemenAudio.new()
	audio_mgr.name = "YemenAudio"
	add_child(audio_mgr)
	audio_mgr.set_vehicle_profile(float(cruiser.current_spec["engine_pitch"]), float(cruiser.current_spec["horn_freq"]))
	if is_capture:
		audio_mgr.toggle_music()
		audio_mgr.toggle_sfx()

	# 5. Mount the Arabic mobile HUD + live GPS minimap + OpenStreetMap ODbL attribution
	hud = HudController.new()
	hud.name = "HudController"
	add_child(hud)
	hud.minimap.setup_route(world.road_points, world.landmarks)
	hud.set_car_title(str(cruiser.current_spec["name"]))
	_connect_hud_signals()

	if is_capture:
		_run_capture_shots()

func _run_capture_shots() -> void:
	print("[CAPTURE] Starting automated 4-checkpoint Godot screenshot capture...")
	var out_dir := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(out_dir)

	for i in range(world.landmarks.size()):
		var lm: Dictionary = world.landmarks[i]
		var lm_id: String = str(lm.get("id", "cp%d" % (i + 1)))
		var lm_idx: int = clampi(int(lm.get("index", 3)), 2, world.road_points.size() - 4)
		cruiser.place_on_road(world, lm_idx)
		cruiser.speed_kmh = 0.0
		var alt_m := world.base_altitude_m + cruiser.global_position.y
		var rem_km := world.get_remaining_distance_km(lm_idx)
		var zone := world.get_current_zone_name(lm_idx)
		hud.update_telemetry(0.0, "D1", 0.15, alt_m, zone, rem_km)
		hud.minimap.update_player(cruiser.global_position, cruiser.global_transform.basis.z)

		# Let renderer & shadows settle cleanly across 6 frames
		for _f in range(6):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw

		var img := get_viewport().get_texture().get_image()
		var fname := "%s/shot_%d_%s.png" % [out_dir, i + 1, lm_id]
		var err := img.save_png(fname)
		print("[CAPTURE] Saved %s (%dx%d) err=%d" % [fname, img.get_width(), img.get_height(), err])

	print("[CAPTURE] Completed all checkpoint screenshots cleanly.")
	get_tree().quit(0)

func _connect_hud_signals() -> void:
	hud.camera_cycled.connect(func():
		hud.set_camera_label(cruiser.cycle_camera())
	)
	hud.weather_cycled.connect(func():
		hud.set_weather_label(world.cycle_weather())
	)
	hud.time_cycled.connect(func():
		var t_lbl := world.cycle_time_of_day()
		hud.set_time_label(t_lbl)
		if world.time_mode == 2:
			hud.set_lights_state(cruiser.set_headlights(true))
	)
	hud.cruise_toggled.connect(func():
		var active := cruiser.toggle_cruise()
		hud.set_cruise_active(active, cruiser.cruise_target_kmh)
	)
	hud.low_range_toggled.connect(func():
		hud.set_low_range_active(cruiser.toggle_low_range())
	)
	hud.headlights_toggled.connect(func():
		hud.set_lights_state(cruiser.toggle_headlights())
	)
	hud.music_toggled.connect(func():
		hud.set_music_state(audio_mgr.toggle_music())
	)
	hud.sfx_toggled.connect(func():
		hud.set_sfx_state(audio_mgr.toggle_sfx())
	)
	hud.reset_requested.connect(func():
		cruiser.reset_to_nearest_road(world)
		hud.set_cruise_active(false, 0.0)
	)
	hud.vehicle_selected.connect(func(idx: int):
		var sp := cruiser.select_vehicle(idx)
		hud.set_car_title(str(sp["name"]))
		audio_mgr.set_vehicle_profile(float(sp["engine_pitch"]), float(sp["horn_freq"]))
	)
	hud.landmark_selected.connect(func(lm_id: String):
		var target_idx := world.get_landmark_index(lm_id)
		cruiser.place_on_road(world, target_idx)
		hud.set_cruise_active(false, 0.0)
	)
	hud.orbit_dragged.connect(func(dx: float, dy: float):
		cruiser.add_orbit_drag(dx, dy)
	)

func _process(delta: float) -> void:
	if cruiser == null or world == null or hud == null:
		return

	cruiser.set_controls(hud.throttle_output, hud.brake_output, hud.steer_output, hud.handbrake_output)
	cruiser.set_road_wetness(world.get_current_wetness())
	world.update_atmosphere(delta, cruiser.global_position)

	if audio_mgr:
		audio_mgr.set_horn_active(hud.horn_output)
		var wf_prox := world.get_waterfall_proximity(cruiser.global_position)
		audio_mgr.update_vehicle_audio(cruiser.speed_kmh, cruiser.engine_rpm_norm, world.weather_mode, wf_prox)

	if cruiser.global_position.y < -380.0:
		cruiser.reset_to_nearest_road(world)

	_hud_timer += delta
	if _hud_timer >= 0.08:
		_hud_timer = 0.0
		var road_idx := world.find_nearest_road_index(cruiser.global_position)
		var alt_m := world.base_altitude_m + cruiser.global_position.y
		var rem_km := world.get_remaining_distance_km(road_idx)
		var zone := world.get_current_zone_name(road_idx)
		hud.update_telemetry(cruiser.speed_kmh, cruiser.current_gear_label, cruiser.engine_rpm_norm, alt_m, zone, rem_km)
		hud.set_cruise_active(cruiser.cruise_active, cruiser.cruise_target_kmh)
		hud.minimap.update_player(cruiser.global_position, cruiser.global_transform.basis.z)
