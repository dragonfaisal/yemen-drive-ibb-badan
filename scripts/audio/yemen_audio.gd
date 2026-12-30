class_name YemenAudio
extends Node

## Ultra-Light Real Recorded Multi-RPM Engine Audio (v11.0 Final Silk):
## - ZERO 2.7 MB music MP3, ZERO birds loop, ZERO idle per-frame AudioStreamGenerator CPU waste!
## - 4 Real Recorded Seamless OGG Engine Loops (59 KB total!) + 8s mono wind loop
## - Generator activates ONLY during horn press or collision impact, then sleeps cleanly!

const ANCHOR_RPMS := [1200.0, 2400.0, 4200.0, 6600.0]

var music_enabled: bool = false
var sfx_enabled: bool = true

var _wind_player: AudioStreamPlayer
var _eng_layers: Array[AudioStreamPlayer] = []
var _sfx_player: AudioStreamPlayer
var _sfx_playback: AudioStreamGeneratorPlayback

var _horn_p1: float = 0.0
var _horn_p2: float = 0.0
var _engine_pitch_mult: float = 0.88
var _horn_base_freq: float = 380.0
var _horn_active: bool = false
var _horn_env: float = 0.0
var _impact_env: float = 0.0
var _impact_phase: float = 0.0
var _skid_env: float = 0.0
var _skid_p1: float = 0.0
var _skid_p2: float = 0.0
var _smooth_rpm: float = 900.0

func _ready() -> void:
	_setup_master_limiter()
	_setup_loops()
	_setup_real_engine_layers()
	_setup_horn_and_impact_synth()

func _setup_master_limiter() -> void:
	AudioServer.set_bus_volume_db(0, -2.0)
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db = -1.2
	limiter.threshold_db = -5.5
	AudioServer.add_bus_effect(0, limiter)

func _setup_loops() -> void:
	_wind_player = AudioStreamPlayer.new()
	var w_stream = load("res://assets/audio/wind_loop.ogg")
	if w_stream is AudioStreamOggVorbis:
		w_stream.loop = true
	_wind_player.stream = w_stream
	_wind_player.volume_db = -30.0
	add_child(_wind_player)
	if w_stream != null and sfx_enabled:
		_wind_player.play()

func _setup_real_engine_layers() -> void:
	var paths: Array[String] = [
		"res://assets/audio/engine_idle.ogg",
		"res://assets/audio/engine_low.ogg",
		"res://assets/audio/engine_mid.ogg",
		"res://assets/audio/engine_high.ogg",
	]
	for p in paths:
		var pl := AudioStreamPlayer.new()
		var st = load(p)
		if st is AudioStreamOggVorbis:
			st.loop = true
		pl.stream = st
		pl.volume_db = -60.0
		add_child(pl)
		if st != null and sfx_enabled:
			pl.play()
		_eng_layers.append(pl)

func _setup_horn_and_impact_synth() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 16000.0
	gen.buffer_length = 0.08
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.stream = gen
	_sfx_player.volume_db = -12.0
	add_child(_sfx_player)

func set_vehicle_profile(engine_pitch: float, horn_freq: float) -> void:
	_engine_pitch_mult = clampf(engine_pitch, 0.72, 1.30)
	_horn_base_freq = clampf(horn_freq, 300.0, 520.0)

func set_horn_active(active: bool) -> void:
	_horn_active = active

func play_impact(strength: float) -> void:
	if not sfx_enabled:
		return
	_impact_env = maxf(_impact_env, clampf(strength, 0.20, 1.0))

func toggle_music() -> bool:
	music_enabled = false
	return false

func toggle_sfx() -> bool:
	sfx_enabled = not sfx_enabled
	var all_p: Array[AudioStreamPlayer] = [_wind_player]
	for ep in _eng_layers:
		all_p.append(ep)
	for p in all_p:
		if p == null:
			continue
		if sfx_enabled:
			if not p.playing and p.stream != null:
				p.play()
		else:
			p.stop()
	if not sfx_enabled and _sfx_player and _sfx_player.playing:
		_sfx_player.stop()
		_sfx_playback = null
	return sfx_enabled

func update_vehicle_audio(speed_kmh: float, rpm_norm: float, weather_mode: int, waterfall_prox: float = 0.0, tire_slip: float = 0.0) -> void:
	if not sfx_enabled:
		return

	var spd_t := clampf(speed_kmh / 110.0, 0.0, 1.0)
	if _wind_player:
		var weather_boost := 4.5 if weather_mode == 2 else (1.5 if weather_mode == 1 else 0.0)
		_wind_player.volume_db = lerpf(-32.0, -14.0, spd_t) + weather_boost + waterfall_prox * 10.0

	var target_rpm := lerpf(900.0, 6200.0, clampf(rpm_norm, 0.0, 1.0))
	_smooth_rpm = lerpf(_smooth_rpm, target_rpm, 0.16)
	var gains: Array[float] = [0.0, 0.0, 0.0, 0.0]

	if _smooth_rpm <= ANCHOR_RPMS[0]:
		gains[0] = 1.0
	elif _smooth_rpm <= ANCHOR_RPMS[1]:
		var t := (_smooth_rpm - ANCHOR_RPMS[0]) / (ANCHOR_RPMS[1] - ANCHOR_RPMS[0])
		gains[0] = cos(t * PI * 0.5); gains[1] = sin(t * PI * 0.5)
	elif _smooth_rpm <= ANCHOR_RPMS[2]:
		var t := (_smooth_rpm - ANCHOR_RPMS[1]) / (ANCHOR_RPMS[2] - ANCHOR_RPMS[1])
		gains[1] = cos(t * PI * 0.5); gains[2] = sin(t * PI * 0.5)
	else:
		var t := clampf((_smooth_rpm - ANCHOR_RPMS[2]) / (ANCHOR_RPMS[3] - ANCHOR_RPMS[2]), 0.0, 1.0)
		gains[2] = cos(t * PI * 0.5); gains[3] = sin(t * PI * 0.5)

	var master_eng_gain := lerpf(0.24, 0.50, clampf(rpm_norm, 0.0, 1.0))
	for i in range(mini(4, _eng_layers.size())):
		var pl := _eng_layers[i]
		if pl == null or pl.stream == null:
			continue
		var g := gains[i] * master_eng_gain
		pl.volume_db = -60.0 if g < 0.004 else clampf(linear_to_db(g), -48.0, -5.5)
		pl.pitch_scale = clampf((_smooth_rpm / ANCHOR_RPMS[i]) * _engine_pitch_mult, 0.55, 1.75)

	var skid_target := clampf((tire_slip - 0.28) / 0.72, 0.0, 1.0) if speed_kmh > 10.0 else 0.0
	_skid_env = lerpf(_skid_env, skid_target, 0.22)

	# ZERO idle CPU cost: only run generator when horn, impact, or tire slip is actively sounding!
	var need_sfx := (_horn_active or _horn_env > 0.005 or _impact_env > 0.005 or _skid_env > 0.02)
	if need_sfx:
		if not _sfx_player.playing:
			_sfx_player.play()
			_sfx_playback = _sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
		_fill_horn_and_impact_buffer()
	elif _sfx_player.playing:
		_sfx_player.stop()
		_sfx_playback = null

func _fill_horn_and_impact_buffer() -> void:
	if _sfx_playback == null:
		return
	var frames := _sfx_playback.get_frames_available()
	if frames <= 0:
		return
	var mix_rate := 16000.0
	var horn_f1 := _horn_base_freq
	var horn_f2 := _horn_base_freq * 1.25
	var horn_target := 1.0 if _horn_active else 0.0

	for _i in range(frames):
		_horn_env = lerpf(_horn_env, horn_target, 0.018)
		var horn := 0.0
		if _horn_env > 0.004:
			_horn_p1 = fmod(_horn_p1 + horn_f1 / mix_rate, 1.0)
			_horn_p2 = fmod(_horn_p2 + horn_f2 / mix_rate, 1.0)
			horn = (sin(_horn_p1 * TAU) * 0.55 + sin(_horn_p2 * TAU) * 0.45) * 0.36 * _horn_env

		var thud := 0.0
		if _impact_env > 0.004:
			var imp_f := lerpf(40.0, 92.0, _impact_env)
			_impact_phase = fmod(_impact_phase + imp_f / mix_rate, 1.0)
			thud = sin(_impact_phase * TAU) * _impact_env * 0.58
			_impact_env *= 0.9985

		var skid := 0.0
		if _skid_env > 0.02:
			_skid_p1 = fmod(_skid_p1 + 740.0 / mix_rate, 1.0)
			_skid_p2 = fmod(_skid_p2 + 1090.0 / mix_rate, 1.0)
			skid = (sin(_skid_p1 * TAU) * 0.6 + sin(_skid_p2 * TAU) * 0.4) * 0.11 * _skid_env

		var sample := clampf(horn + thud + skid, -0.78, 0.78)
		_sfx_playback.push_frame(Vector2(sample, sample))
