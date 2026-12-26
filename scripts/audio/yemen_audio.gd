class_name YemenAudio
extends Node

## Distortion-free mobile audio engine:
## - Master bus AudioEffectLimiter prevents any speaker clipping on Android phones
## - Real bundled CC0 ambient music + mountain wind + highland birds loops
## - Silky warm procedural cruiser engine purr (pure low-frequency sine/triangle harmonics)

var music_enabled: bool = true
var sfx_enabled: bool = true

var _music_player: AudioStreamPlayer
var _wind_player: AudioStreamPlayer
var _birds_player: AudioStreamPlayer
var _engine_player: AudioStreamPlayer
var _engine_playback: AudioStreamGeneratorPlayback

var _phase1: float = 0.0
var _phase2: float = 0.0
var _current_rpm: float = 0.16
var _current_speed: float = 0.0

func _ready() -> void:
	_setup_master_limiter()
	_setup_loops()
	_setup_engine_synth()

func _setup_master_limiter() -> void:
	var bus_idx := 0 # Master bus
	AudioServer.set_bus_volume_db(bus_idx, -2.5)
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db = -1.5
	limiter.threshold_db = -6.0
	AudioServer.add_bus_effect(bus_idx, limiter)

func _setup_loops() -> void:
	_music_player = AudioStreamPlayer.new()
	var m_stream = load("res://assets/audio/alpine_music.mp3")
	if m_stream is AudioStreamMP3:
		m_stream.loop = true
	_music_player.stream = m_stream
	_music_player.volume_db = -11.0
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
	_engine_player.volume_db = -16.0
	add_child(_engine_player)
	if sfx_enabled:
		_engine_player.play()
		_engine_playback = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback

func toggle_music() -> bool:
	music_enabled = not music_enabled
	if _music_player:
		if music_enabled:
			if not _music_player.playing and _music_player.stream != null:
				_music_player.play()
			_music_player.volume_db = -11.0
		else:
			_music_player.stop()
	return music_enabled

func toggle_sfx() -> bool:
	sfx_enabled = not sfx_enabled
	for p in [_wind_player, _birds_player, _engine_player]:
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

func update_vehicle_audio(speed_kmh: float, rpm_norm: float, weather_mode: int) -> void:
	_current_speed = speed_kmh
	_current_rpm = rpm_norm

	if not sfx_enabled:
		return

	var spd_t := clampf(speed_kmh / 100.0, 0.0, 1.0)
	if _wind_player:
		var weather_boost := 4.5 if weather_mode == 2 else (1.5 if weather_mode == 1 else 0.0)
		_wind_player.volume_db = lerpf(-29.0, -13.0, spd_t) + weather_boost
	if _birds_player:
		# Quiet highland birds when speeding or during heavy rain
		_birds_player.volume_db = -36.0 if weather_mode == 2 else lerpf(-18.0, -32.0, spd_t)

	_fill_engine_buffer()

func _fill_engine_buffer() -> void:
	if _engine_playback == null:
		return
	var frames := _engine_playback.get_frames_available()
	if frames <= 0:
		return
	var mix_rate := 22050.0
	var base_freq := lerpf(52.0, 148.0, clampf(_current_rpm, 0.0, 1.0))
	var amp := lerpf(0.14, 0.24, clampf(_current_rpm, 0.0, 1.0))

	for _i in range(frames):
		_phase1 = fmod(_phase1 + base_freq / mix_rate, 1.0)
		_phase2 = fmod(_phase2 + (base_freq * 2.0) / mix_rate, 1.0)
		# Pure warm cruiser purr: fundamental sine + soft warm 2nd harmonic (zero harsh buzz)
		var s := sin(_phase1 * TAU) * 0.72 + sin(_phase2 * TAU) * 0.28
		var sample := s * amp
		_engine_playback.push_frame(Vector2(sample, sample))
