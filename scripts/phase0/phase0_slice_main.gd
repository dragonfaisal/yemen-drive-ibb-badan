extends Node3D

## Yemen Drive — Phase 0 500m Real-Slice Benchmark & Interactive Test Scene (Godot 4.6.3 + Jolt)
## - Loads ONLY the shared engine-independent 500m chunk (world/chunks/chunk_000/)
## - Shows LIVE measured FPS, P90 ms, Draw Calls, Triangles, RAM & Chunk Load ms ON BY DEFAULT on S22 Ultra!
## - Supports headless CI automated benchmark via `-- --capture-phase0`

var world: Phase0ChunkWorld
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

	cruiser = YemenCruiser.new()
	cruiser.name = "YemenCruiser"
	add_child(cruiser)
	cruiser.select_vehicle(0) # Toyota Shas 79
	_disable_shadows_recursive(cruiser._interior_root)
	cruiser.place_on_road(world, 3)

	hud = HudController.new()
	hud.name = "HudController"
	add_child(hud)
	hud.minimap.setup_route(world.road_points, world.landmarks)
	hud.set_car_title(str(cruiser.current_spec["name"]))

	# Show live perf HUD ON BY DEFAULT in Phase 0 so Faisal sees real FPS/P90/DC/RAM directly on Galaxy S22 Ultra!
	if hud._perf_lbl:
		hud._perf_lbl.visible = true
		hud._perf_lbl.offset_top = 56
		hud._perf_lbl.offset_bottom = 78

	# Wire all HUD controls cleanly using exact verified HudController & YemenCruiser APIs
	hud.camera_cycled.connect(func(): hud.set_camera_label(cruiser.cycle_camera()))
	hud.reset_requested.connect(func():
		cruiser.reset_to_nearest_road(world)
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
		_disable_shadows_recursive(cruiser._interior_root)
		cruiser.repair_vehicle()
		hud.set_car_title(str(sp["name"]))
		if audio:
			audio.set_vehicle_profile(float(sp["engine_pitch"]), float(sp["horn_freq"]))
	)
	hud.landmark_selected.connect(func(lm_id: String):
		var target_i := 3
		if lm_id == "p0_mid" or lm_id == "cp2_before_almajd": target_i = world.road_points.size() / 2
		elif lm_id != "p0_start" and lm_id != "cp1_almuwassalat": target_i = maxi(0, world.road_points.size() - 4)
		cruiser.place_on_road(world, target_i)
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
	print("[PHASE 0 GODOT] Ready in %d ms (chunk_load=%.2f ms)" % [_boot_ms, world.chunk_load_ms])

	if _capture_mode:
		_run_phase0_benchmark()

func _disable_shadows_recursive(n: Node) -> void:
	if n == null:
		return
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in n.get_children():
		_disable_shadows_recursive(ch)

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_frame_ms_ring.append(delta * 1000.0)
	if _frame_ms_ring.size() > 180:
		_frame_ms_ring.remove_at(0)

	if not _capture_mode:
		cruiser.set_controls(hud.throttle_output, hud.brake_output, hud.steer_output, hud.handbrake_output)
		if audio:
			audio.set_horn_active(hud.horn_output)
			audio.update_vehicle_audio(cruiser.speed_kmh, cruiser.engine_rpm_norm, world.weather_mode, 0.0, cruiser.tire_slip_norm)

	world.update_atmosphere(dt, cruiser.global_position, cruiser.linear_velocity)

	var ri := world.find_nearest_road_index(cruiser.global_position)
	var alt_m := world.base_altitude_m + cruiser.global_position.y
	var rem_km := maxf(0.0, (world.total_distance_m - world.road_cum_dist[ri]) / 1000.0)
	hud.update_telemetry(cruiser.speed_kmh, cruiser.current_gear_label, cruiser.engine_rpm_norm, alt_m, "المرحلة 0: شريحة 500م — مثلث المواصلات", rem_km, cruiser.vehicle_health, cruiser.abs_active)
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
			hud._perf_lbl.text = "Phase0 500m | FPS:%d | P90:%.1fms | DC:%d | Tris:%dk | Chunk:%.1fms | RAM:%.0fMB" % [
				Engine.get_frames_per_second(), p90, dc, int(prims / 1000), world.chunk_load_ms, ram
			]

func _compute_p90_ms() -> float:
	if _frame_ms_ring.is_empty():
		return 16.6
	var sorted := Array(_frame_ms_ring)
	sorted.sort()
	var idx := mini(sorted.size() - 1, int(floor(float(sorted.size()) * 0.90)))
	return float(sorted[idx])

func _run_phase0_benchmark() -> void:
	print("[PHASE 0 BENCHMARK] Running fixed automated 500m benchmark + 3 screenshots...")
	var out_dir := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(out_dir)

	var shots: Array[Dictionary] = [
		{"file": "p0_godot_1_start.png", "idx": 3, "cockpit": false},
		{"file": "p0_godot_2_mid.png", "idx": world.road_points.size() / 2, "cockpit": false},
		{"file": "p0_godot_3_cockpit.png", "idx": 24, "cockpit": true},
	]
	var max_dc := 0
	var max_prims := 0

	for s in shots:
		cruiser.camera_mode = YemenCruiser.CameraMode.COCKPIT if bool(s["cockpit"]) else YemenCruiser.CameraMode.CHASE
		cruiser._apply_camera_visibility()
		cruiser.set_controls(0.0, 0.0, 0.0, false)
		cruiser.place_on_road(world, int(s["idx"]))
		for _p in range(16):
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
		print("[PHASE 0 SHOT] %s dc=%d prims=%d grounded=%d/4" % [str(s["file"]), dc, pr, cruiser.grounded_wheels_count])

	# Fixed Automated Drive Path (2s accel -> 1.5s ABS brake -> building collision 0-penetration test)
	cruiser.camera_mode = YemenCruiser.CameraMode.CHASE
	cruiser._apply_camera_visibility()
	cruiser.repair_vehicle()
	cruiser.place_on_road(world, 6)
	for _s in range(12):
		await get_tree().physics_frame
	var start_p := cruiser.global_position
	var peak_kmh := 0.0
	for _t in range(120):
		cruiser.set_controls(1.0, 0.0, 0.0, false)
		await get_tree().physics_frame
		peak_kmh = maxf(peak_kmh, cruiser.speed_kmh)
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

	# Building zero-penetration test
	var b_idx := 20
	var rp := world.road_points[b_idx]
	var right := world.road_tangents[b_idx].cross(Vector3.UP).normalized()
	cruiser.place_at_transform(world, rp + right * 3.5 + Vector3(0.0, 0.55, 0.0), atan2(right.x, right.z))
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
		"phase": "Phase 0 — 500m Real Slice (Godot 4.6.3 APK)",
		"engine": "Godot 4.6.3 + gl_compatibility + Jolt Physics",
		"chunk_id": "chunk_000",
		"chunk_glb_sha256": world.chunk_glb_sha256,
		"boot_ms": _boot_ms,
		"chunk_load_ms": snappedf(world.chunk_load_ms, 0.01),
		"chunk_load_under_50ms_pass": (world.chunk_load_ms <= 50.0),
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
		"real_device_fps_and_30min_thermal": "UNMEASURED — pending Samsung Galaxy S22 Ultra test by Faisal",
	}
	var mf := FileAccess.open("%s/phase0_godot_metrics.json" % out_dir, FileAccess.WRITE)
	if mf:
		mf.store_string(JSON.stringify(metrics, "  "))
		mf.close()
	print("[PHASE 0 BENCHMARK DONE] ", JSON.stringify(metrics))
	get_tree().quit(0)
