extends Node3D

## Yemen Drive: Ibb -> Ba'dan (Godot 4.3 Mobile)
## Orchestrates the real GIS terrain/road world, 4x4 Cruiser vehicle, AI traffic, audio, and Arabic mobile HUD.

var world: YemenWorld
var cruiser: YemenCruiser
var traffic: TrafficManager
var audio_mgr: YemenAudio
var hud: HudController

var _hud_timer: float = 0.0

func _ready() -> void:
	# 1. Build the real-world 8.26 km Ibb -> Ba'dan GIS mountain pass
	world = YemenWorld.new()
	world.name = "YemenWorld"
	add_child(world)
	world.build_world()

	# 2. Spawn the player's 4x4 Yemeni Cruiser at the Ibb mountain pass entrance
	cruiser = YemenCruiser.new()
	cruiser.name = "YemenCruiser"
	add_child(cruiser)
	cruiser.place_on_road(world, 2)

	# 3. Spawn lightweight AI mountain traffic along the highway lanes
	traffic = TrafficManager.new()
	traffic.name = "TrafficManager"
	add_child(traffic)
	traffic.setup(world)

	# 4. Initialize distortion-free mobile audio & ambient soundtrack
	audio_mgr = YemenAudio.new()
	audio_mgr.name = "YemenAudio"
	add_child(audio_mgr)

	# 5. Mount the Arabic multi-touch HUD & connect all actions
	hud = HudController.new()
	hud.name = "HudController"
	add_child(hud)
	_connect_hud_signals()

func _connect_hud_signals() -> void:
	hud.camera_cycled.connect(func():
		hud.set_camera_label(cruiser.cycle_camera())
	)
	hud.weather_cycled.connect(func():
		hud.set_weather_label(world.cycle_weather())
	)
	hud.cruise_toggled.connect(func():
		var active := cruiser.toggle_cruise()
		hud.set_cruise_active(active, cruiser.cruise_target_kmh)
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
	hud.orbit_dragged.connect(func(dx: float, dy: float):
		cruiser.add_orbit_drag(dx, dy)
	)

func _process(delta: float) -> void:
	if cruiser == null or world == null or hud == null:
		return

	# Feed multi-touch / keyboard controls to vehicle
	cruiser.set_controls(hud.throttle_output, hud.brake_output, hud.steer_output)

	# Update Ibb atmosphere, clouds, rain & wet asphalt reflections
	world.update_atmosphere(delta, cruiser.global_position)

	# Update distortion-free engine purr & mountain ambience
	if audio_mgr:
		audio_mgr.update_vehicle_audio(cruiser.speed_kmh, cruiser.engine_rpm_norm, world.weather_mode)

	# Auto-rescue if vehicle falls way off a deep cliff (>60m below nearest road)
	if cruiser.global_position.y < -180.0:
		cruiser.reset_to_nearest_road(world)

	# Refresh HUD telemetry smoothly (~12 Hz to stay ultra-light on mobile CPU)
	_hud_timer += delta
	if _hud_timer >= 0.08:
		_hud_timer = 0.0
		var road_idx := world.find_nearest_road_index(cruiser.global_position)
		var alt_m := world.base_altitude_m + cruiser.global_position.y
		var rem_km := world.get_remaining_distance_km(road_idx)
		hud.update_telemetry(cruiser.speed_kmh, cruiser.current_gear_label, alt_m, rem_km)
		hud.set_cruise_active(cruiser.cruise_active, cruiser.cruise_target_kmh)
