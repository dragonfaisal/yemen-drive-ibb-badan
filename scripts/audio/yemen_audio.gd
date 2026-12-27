class_name YemenAudio
extends Node

## Distortion-free mobile audio engine:
## - Master bus AudioEffectLimiter prevents speaker clipping on Android phones
## - Bundled CC0 music + mountain wind + highland birds + Shalal Al-Dawj waterfall boost
## - Per-vehicle engine purr pitch (Shas V8/V6, Rube, Salon, Hilux, HiAce) + Toyota dual-tone Horn (بوري)!

var music_enabled: bool = true
var sfx_enabled: bool = true

var _music_player: AudioStreamPlayer
var _wind_player: AudioStreamPlayer
var _birds_player: AudioStreamPlayer
var _engine_player: AudioStreamPlayer
var _engine_playback: AudioStreamGeneratorPlayback

var _phase1: float = 0.0
var _phase2: float = 0.0
var _horn_p1: float = 0.0
var _horn_p2: float = 0.0

var _current_rpm: float = 0.16
var _engine_pitch_mult: float = 0.90
var _horn_base_freq: float = 380.0
var _horn_active: bool = false
var _horn_env: float = 0.0
var _impact_env: float = 0.0
var _impact_phase: float = 0.0

func _ready() -> void:
	_setup_master_limiter()
	_setup_loops()
	_setup_engine_synth()

func _setup_master_limiter() -> void:
	AudioServer.set_bus_volume_db(0, -2.5)
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db = -1.5
	limiter.threshold_db = -6.0
	AudioServer.add_bus_effect(0, limiter)

func _setup_loops() -> void:
	_music_player = AudioStreamPlayer.new()
	var m_stream = load("res://assets/audio/alpine_music.mp3")
	if m_stream is AudioStreamMP3:
		m_stream.loop = true
	_music_player.stream = m_stream
	_music_player.volume_db = -11.5
	add_child(_music_player)
	if m_stream != null and music_enabled:
		_music_player.play()

	_wind_player = AudioStreamPlayer.new()
	var w_stream = load("res://assets/audio/wind_loop.ogg")
	if w_stream is AudioStreamOggVorbis:
		w_stream.loop = true
	_wind_player.stream = w_stream
	_wind_player.volume_db = -28.0
	add_child(_wind_player)
	if w_stream != null and sfx_enabled:
		_wind_player.play()

	_birds_player = AudioStreamPlayer.new()
	var b_stream = load("res://assets/audio/alpine_birds.ogg")
	if b_stream is AudioStreamOggVorbis:
		b_stream.loop = true
	_birds_player.stream = b_stream
	_birds_player.volume_db = -19.0
	add_child(_birds_player)
	if b_stream != null and sfx_enabled:
		_birds_player.play()

func _setup_engine_synth() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.12
	_engine_player = AudioStreamPlayer.new()
	_engine_player.stream = gen
	_engine_player.volume_db = -14.5
	add_child(_engine_player)
	if sfx_enabled:
		_engine_player.play()
		_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback

func set_vehicle_profile(engine_pitch: float, horn_freq: float) -> void:
	_engine_pitch_mult = clampf(engine_pitch, 0.65, 1.35)
	_horn_base_freq = clampf(horn_freq, 300.0, 520.0)

func set_horn_active(active: bool) -> void:
	_horn_active = active

func play_impact(strength: float) -> void:
	if not sfx_enabled:
		return
	_impact_env = maxf(_impact_env, clampf(strength, 0.2, 1.0))

func toggle_music() -> bool:
	music_enabled = not music_enabled
	if _music_player:
		if music_enabled:
			if not _music_player.playing and _music_player.stream != null:
				_music_player.play()
			_music_player.volume_db = -11.5
		else:
			_music_player.stop()
	return music_enabled

func toggle_sfx() -> bool:
	sfx_enabled = not sfx_enabled
	var players: Array[AudioStreamPlayer] = [_wind_player, _birds_player, _engine_player]
	for p in players:
		if p == null:
			continue
		if sfx_enabled:
			if not p.playing and p.stream != null:
				p.play()
		else:
			p.stop()
	if sfx_enabled and _engine_player:
		_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
	return sfx_enabled

func update_vehicle_audio(speed_kmh: float, rpm_norm: float, weather_mode: int, waterfall_prox: float = 0.0) -> void:
	_current_rpm = rpm_norm
	if not sfx_enabled:
		return

	var spd_t := clampf(speed_kmh / 110.0, 0.0, 1.0)
	if _wind_player:
		var weather_boost := 4.5 if weather_mode == 2 else (1.5 if weather_mode == 1 else 0.0)
		var wf_boost := waterfall_prox * 10.5
		_wind_player.volume_db = lerpf(-29.0, -13.0, spd_t) + weather_boost + wf_boost
	if _birds_player:
		_birds_player.volume_db = -36.0 if weather_mode == 2 else lerpf(-18.0, -32.0, spd_t)

	_fill_engine_and_horn_buffer()

func _fill_engine_and_horn_buffer() -> void:
	if _engine_playback == null:
		return
	var frames := _engine_playback.get_frames_available()
	if frames <= 0:
		return
	var mix_rate := 22050.0
	var base_freq := lerpf(48.0, 145.0, clampf(_current_rpm, 0.0, 1.0)) * _engine_pitch_mult
	var amp := lerpf(0.13, 0.23, clampf(_current_rpm, 0.0, 1.0))
	var horn_f1 := _horn_base_freq
	var horn_f2 := _horn_base_freq * 1.25 # Classic warm Toyota major-third dual-tone horn!
	var horn_target := 1.0 if _horn_active else 0.0

	for _i in range(frames):
		_phase1 = fmod(_phase1 + base_freq / mix_rate, 1.0)
		_phase2 = fmod(_phase2 + (base_freq * 2.0) / mix_rate, 1.0)
		var eng := (sin(_phase1 * TAU) * 0.72 + sin(_phase2 * TAU) * 0.28) * amp

		_horn_env = lerpf(_horn_env, horn_target, 0.012)
		var horn := 0.0
		if _horn_env > 0.005:
			_horn_p1 = fmod(_horn_p1 + horn_f1 / mix_rate, 1.0)
			_horn_p2 = fmod(_horn_p2 + horn_f2 / mix_rate, 1.0)
			horn = (sin(_horn_p1 * TAU) * 0.55 + sin(_horn_p2 * TAU) * 0.45) * 0.34 * _horn_env

		var thud := 0.0
		if _impact_env > 0.004:
			var imp_f := lerpf(42.0, 88.0, _impact_env)
			_impact_phase = fmod(_impact_phase + imp_f / mix_rate, 1.0)
			thud = sin(_impact_phase * TAU) * _impact_env * 0.48
			_impact_env *= 0.9991

		var sample := clampf(eng + horn + thud, -0.78, 0.78)
		_engine_playback.push_frame(Vector2(sample, sample))
