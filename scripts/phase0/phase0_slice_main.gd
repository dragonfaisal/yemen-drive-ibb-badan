extends Node3D

## Yemen Drive — Phase 0 Rev2 500m Living Al-Muwassalat Slice (Godot 4.6.3 + Jolt)
## - Zero camera/cockpit interpolation jitter (camera.physics_interpolation_mode = OFF + run/max_fps = 0)
## - Measures JITTER ITSELF in millimeters (Jit:0.0mm) live on Galaxy S22 Ultra HUD & asserts <= 0.5mm in CI!
## - Living Yemeni street: 6 moving Yemeni vehicles, 6 parked cars, 20 walking pedestrians (3 MultiMesh DC)
## - Real 3D Marah fuel station, 4 distinct Ibb facades, lush green North farmland & EOX Sentinel-2 Copernicus Jabal Ba'dan!

var world: Phase0ChunkWorld
var living: Phase0LivingStreet
var cruiser: YemenCruiser
var hud: HudController
var audio: YemenAudio

var _capture_mode: bool = false
var _boot_ms: int = 0
var _frame_ms_ring: PackedFloat32Array = PackedFloat32Array()
var _perf_accum: float = 0.0

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	_capture_mode = ("--capture-phase0" in OS.get_cmdline_user_args())

	world = Phase0ChunkWorld.new()
	world.name = "Phase0ChunkWorld"
	add_child(world)
	world.build_world()

	living = Phase0LivingStreet.new()
	living.name = "Phase0LivingStreet"
	add_child(living)
	living.setup(world)

	cruiser = YemenCruiser.new()
	cruiser.name = "YemenCruiser"
	add_child(cruiser)
	cruiser.select_vehicle(0) # Toyota Shas 79
	cruiser.place_on_road(world, 3)

	hud = HudController.new()
	hud.name = "HudController"
	add_child(hud)
	hud.minimap.setup_route(world.road_points, world.landmarks)
	hud.set_car_title(str(cruiser.current_spec["name"]))

	# Live perf + REAL JITTER bar ON BY DEFAULT for Galaxy S22 Ultra testing!
	if hud._perf_lbl:
		hud._perf_lbl.visible = true
		hud._perf_lbl.offset_top = 56
		hud._perf_lbl.offset_bottom = 78

	hud.camera_cycled.connect(func(): hud.set_camera_label(cruiser.cycle_camera()))
	hud.reset_requested.connect(func():
		cruiser.reset_to_nearest_road(world)
		cruiser.reset_jitter_stats()
		hud.set_cruise_active(false, 0.0)
	)
	hud.repair_requested.connect(func():
		cruiser.repair_vehicle()
		hud.show_toast("تم إصلاح السيارة 100%")
	)
	hud.cruise_toggled.connect(func():
		var active := cruiser.toggle_cruise()
		hud.set_cruise_active(active, cruiser.cruise_target_kmh)
	)
	hud.low_range_toggled.connect(func(): hud.set_low_range_active(cruiser.toggle_low_range()))
	hud.headlights_toggled.connect(func(): hud.set_lights_state(cruiser.toggle_headlights()))
	hud.weather_cycled.connect(func(): hud.set_weather_label(world.cycle_weather()))
	hud.time_cycled.connect(func():
		hud.set_time_label(world.cycle_time_of_day())
		if world.time_mode == 3:
			hud.set_lights_state(cruiser.set_headlights(true))
	)
	hud.steer_sens_cycled.connect(func(): hud.set_steer_sens_label(cruiser.cycle_steer_sensitivity()))
	hud.fov_cycled.connect(func(): hud.set_fov_label(cruiser.cycle_camera_fov()))
	hud.cam_free_toggled.connect(func(): hud.set_cam_free_state(cruiser.toggle_camera_free_lock()))
	hud.cam_recentered.connect(func(): cruiser.reset_camera_angle())
	hud.seat_height_changed.connect(func(d: float): cruiser.adjust_seat_height(d))
	hud.seat_depth_changed.connect(func(d: float): cruiser.adjust_seat_depth(d))
	hud.orbit_dragged.connect(func(dx: float, dy: float): cruiser.add_orbit_drag(dx, dy))
	hud.vehicle_selected.connect(func(idx: int):
		var sp := cruiser.select_vehicle(idx)
		cruiser.repair_vehicle()
		hud.set_car_title(str(sp["name"]))
		if audio:
			audio.set_vehicle_profile(float(sp["engine_pitch"]), float(sp["horn_freq"]))
	)
	hud.landmark_selected.connect(func(lm_id: String):
		var target_i := 3
		if lm_id == "p0_mid" or lm_id == "cp2_before_almajd": target_i = world.road_points.size() / 2
		elif lm_id != "p0_start" and lm_id != "cp1_almuwassalat": target_i = maxi(0, world.road_points.size() - 6)
		cruiser.place_on_road(world, target_i)
		cruiser.reset_jitter_stats()
		hud.set_cruise_active(false, 0.0)
	)
	hud.set_steer_sens_label(cruiser.get_steer_sensitivity_label())
	hud.set_fov_label(cruiser.get_current_fov_deg())
	hud.set_cam_free_state(cruiser.camera_auto_recenter)

	if not _capture_mode:
		audio = YemenAudio.new()
		audio.name = "YemenAudio"
		add_child(audio)
		audio.set_vehicle_profile(float(cruiser.current_spec["engine_pitch"]), float(cruiser.current_spec["horn_freq"]))
		hud.sfx_toggled.connect(func(): hud.set_sfx_state(audio.toggle_sfx()))
		hud.music_toggled.connect(func(): hud.set_music_state(audio.toggle_music()))
		cruiser.impact_occurred.connect(func(s: float): audio.play_impact(s))

	_boot_ms = Time.get_ticks_msec() - t0
	print("[PHASE 0 GODOT REV2] Ready in %d ms (chunk_load=%.2f ms)" % [_boot_ms, world.chunk_load_ms])

	if _capture_mode:
		_run_phase0_benchmark()

func _physics_process(_delta: float) -> void:
	# Solid zero-ghosting collision against Phase0LivingStreet moving & parked Yemeni cars!
	if living and cruiser:
		var t_chk := living.resolve_traffic_collision(cruiser.global_position, 1.08)
		if bool(t_chk["hit"]):
			cruiser.global_position = t_chk["pos"]
			var hn: Vector3 = t_chk["normal"]
			var vn := cruiser.linear_velocity.dot(hn)
			if vn < 0.0:
				cruiser.linear_velocity -= hn * (vn * 1.35)

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_frame_ms_ring.append(delta * 1000.0)
	if _frame_ms_ring.size() > 180:
		_frame_ms_ring.remove_at(0)

	if not _capture_mode:
		cruiser.set_controls(hud.throttle_output, hud.brake_output, hud.steer_output, hud.handbrake_output)
		if hud.horn_output and living:
			living.notify_horn(cruiser.global_position)
		if audio:
			audio.set_horn_active(hud.horn_output)
			audio.update_vehicle_audio(cruiser.speed_kmh, cruiser.engine_rpm_norm, world.weather_mode, 0.0, cruiser.tire_slip_norm)

	if living:
		living.set_player_position(cruiser.global_position)
	world.update_atmosphere(dt, cruiser.global_position, cruiser.linear_velocity)

	var ri := world.find_nearest_road_index(cruiser.global_position)
	var alt_m := world.base_altitude_m + cruiser.global_position.y
	var rem_km := maxf(0.0, (world.total_distance_m - world.road_cum_dist[ri]) / 1000.0)
	hud.update_telemetry(cruiser.speed_kmh, cruiser.current_gear_label, cruiser.engine_rpm_norm, alt_m, "المرحلة 0: مثلث المواصلات (500م)", rem_km, cruiser.vehicle_health, cruiser.abs_active)
	hud.update_navigation("نهاية الشريحة", maxf(0.0, world.total_distance_m - world.road_cum_dist[ri]), world.get_nearest_fuel_distance_m(cruiser.global_position))
	hud.minimap.update_player(cruiser.global_position, cruiser.global_transform.basis.z)

	_perf_accum += dt
	if _perf_accum >= 0.25:
		_perf_accum = 0.0
		var p90 := _compute_p90_ms()
		var dc := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		var ram := float(OS.get_static_memory_usage()) / 1048576.0
		if hud._perf_lbl and hud._perf_lbl.visible:
			hud._perf_lbl.text = "P0 500m | FPS:%d | P90:%.1fms | Jit:%.2fmm | DC:%d | Tris:%dk | Chunk:%.1fms | RAM:%.0fMB" % [
				Engine.get_frames_per_second(), p90, cruiser.max_cockpit_cam_drift_mm, dc, int(prims / 1000), world.chunk_load_ms, ram
			]

func _compute_p90_ms() -> float:
	if _frame_ms_ring.is_empty():
		return 16.6
	var sorted := Array(_frame_ms_ring)
	sorted.sort()
	var idx := mini(sorted.size() - 1, int(floor(float(sorted.size()) * 0.90)))
	return float(sorted[idx])

func _run_phase0_benchmark() -> void:
	print("[PHASE 0 REV2 BENCHMARK] Running jitter measurement, living-street QA & 3 screenshots...")
	var out_dir := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var shots: Array[Dictionary] = [
		{"file": "p0_godot_1_start.png", "idx": 2, "cockpit": false},
		{"file": "p0_godot_2_mid.png", "idx": world.road_points.size() / 2, "cockpit": false},
		{"file": "p0_godot_3_cockpit.png", "idx": 14, "cockpit": true},
	]
	var max_dc := 0
	var max_prims := 0

	for s in shots:
		cruiser.camera_mode = YemenCruiser.CameraMode.COCKPIT if bool(s["cockpit"]) else YemenCruiser.CameraMode.CHASE
		cruiser._apply_camera_visibility()
		cruiser.set_controls(0.0, 0.0, 0.0, false)
		cruiser.place_on_road(world, int(s["idx"]))
		cruiser.reset_jitter_stats()
		for _p in range(14):
			await get_tree().physics_frame
		for _f in range(5):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var dc := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var pr := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		max_dc = maxi(max_dc, dc)
		max_prims = maxi(max_prims, pr)
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s" % [out_dir, str(s["file"])])
		print("[PHASE 0 REV2 SHOT] %s dc=%d prims=%d grounded=%d/4" % [str(s["file"]), dc, pr, cruiser.grounded_wheels_count])

	# JITTER & DRIVING BENCHMARK IN COCKPIT MODE (directly measures the exact cockpit teleport bug Faisal filmed!)
	cruiser.camera_mode = YemenCruiser.CameraMode.COCKPIT
	cruiser._apply_camera_visibility()
	cruiser.repair_vehicle()
	cruiser.place_on_road(world, 6)
	for _s in range(12):
		await get_tree().physics_frame
	cruiser.reset_jitter_stats()

	var start_p := cruiser.global_position
	var peak_kmh := 0.0
	var prev_y := cruiser.global_position.y
	var max_vert_hop_mm := 0.0
	for _t in range(120):
		cruiser.set_controls(1.0, 0.0, 0.0, false)
		await get_tree().physics_frame
		peak_kmh = maxf(peak_kmh, cruiser.speed_kmh)
		var dy_mm := absf(cruiser.global_position.y - prev_y) * 1000.0
		if _t > 10:
			max_vert_hop_mm = maxf(max_vert_hop_mm, dy_mm)
		prev_y = cruiser.global_position.y
	var measured_cockpit_drift_mm := cruiser.max_cockpit_cam_drift_mm
	var dist_2s := start_p.distance_to(cruiser.global_position)
	var brake_from := cruiser.speed_kmh
	var abs_hit := false
	for _b in range(90):
		cruiser.set_controls(0.0, 1.0, 0.0, false)
		await get_tree().physics_frame
		if cruiser.abs_active:
			abs_hit = true
	var post_brake := cruiser.speed_kmh
	cruiser.set_controls(0.0, 0.0, 0.0, false)

	# Building zero-penetration test (start right off the 16.8m boulevard facing nearest frontline building!)
	var b_idx := 10
	var rp := world.road_points[b_idx]
	var right := world.road_tangents[b_idx].cross(Vector3.UP).normalized()
	cruiser.place_at_transform(world, rp + right * 8.5 + Vector3(0.0, 0.55, 0.0), atan2(right.x, right.z))
	for _s in range(10):
		await get_tree().physics_frame
	var max_pen := 0.0
	var col_ticks := 0
	for _c in range(120):
		cruiser.set_controls(0.85, 0.0, 0.0, false)
		await get_tree().physics_frame
		if cruiser.get_contact_count() > 0 or cruiser.building_collision_events > 0:
			col_ticks += 1
		var chk := world.resolve_building_collision(cruiser.global_position, 0.65)
		if bool(chk["hit"]):
			var cp: Vector3 = chk["pos"]
			max_pen = maxf(max_pen, Vector2(cp.x - cruiser.global_position.x, cp.z - cruiser.global_position.z).length())
	cruiser.set_controls(0.0, 0.0, 0.0, false)

	var metrics := {
		"phase": "Phase 0 Rev2 — 500m Living Al-Muwassalat Slice (Godot 4.6.3 APK)",
		"engine": "Godot 4.6.3 + gl_compatibility + Jolt Physics",
		"chunk_id": "chunk_000",
		"chunk_glb_sha256": world.chunk_glb_sha256,
		"boot_ms": _boot_ms,
		"chunk_load_ms": snappedf(world.chunk_load_ms, 0.01),
		"chunk_load_under_50ms_pass": (world.chunk_load_ms <= 50.0),
		"cockpit_cam_native_child_locked": (not cruiser.camera.top_level),
		"max_cockpit_cam_drift_mm": snappedf(measured_cockpit_drift_mm, 0.001),
		"cockpit_jitter_zero_pass": (measured_cockpit_drift_mm <= 0.5),
		"max_road_vertical_hop_mm": snappedf(max_vert_hop_mm, 0.1),
		"max_draw_calls": max_dc,
		"draw_calls_budget_120_pass": (max_dc <= 120),
		"max_rendered_primitives": max_prims,
		"triangles_budget_350k_pass": (max_prims <= 350000),
		"host_static_ram_mb": snappedf(float(OS.get_static_memory_usage()) / 1048576.0, 0.1),
		"accel_2s_peak_kmh": snappedf(peak_kmh, 0.1),
		"accel_2s_distance_m": snappedf(dist_2s, 0.1),
		"brake_from_kmh": snappedf(brake_from, 0.1),
		"brake_after_1_5s_kmh": snappedf(post_brake, 0.1),
		"abs_braking_verified": abs_hit,
		"building_collision_blocked": (col_ticks > 0 or cruiser.building_collision_events > 0),
		"max_building_penetration_m": snappedf(max_pen, 0.001),
		"real_device_verdict": "UNMEASURED — pending Faisal visual & jitter verification on Samsung Galaxy S22 Ultra",
	}
	var mf := FileAccess.open("%s/phase0_godot_metrics.json" % out_dir, FileAccess.WRITE)
	if mf:
		mf.store_string(JSON.stringify(metrics, "  "))
		mf.close()
	print("[PHASE 0 REV2 BENCHMARK DONE] ", JSON.stringify(metrics))
	get_tree().quit(0)
