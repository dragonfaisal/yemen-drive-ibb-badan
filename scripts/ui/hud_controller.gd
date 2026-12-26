class_name HudController
extends CanvasLayer

## Uncluttered Scenic-First Arabic Mobile HUD for Yemen Drive: Ibb -> Ba'dan
## - True multi-touch InputEventScreenTouch/Drag tracking by finger index (simultaneous Steer + Gas/Brake + Orbit)
## - Analog Thumb Steering Slider (default) + optional Left/Right Buttons toggle
## - Collapsible top-right Settings Drawer (☰) + Zen View (hide HUD)

signal camera_cycled()
signal weather_cycled()
signal cruise_toggled()
signal headlights_toggled()
signal music_toggled()
signal sfx_toggled()
signal reset_requested()
signal orbit_dragged(dx: float, dy: float)

var steer_output: float = 0.0
var throttle_output: float = 0.0
var brake_output: float = 0.0

var use_slider_steering: bool = true
var zen_mode: bool = false

# Multi-touch finger ID assignments (-1 = unassigned)
var _steer_finger: int = -1
var _gas_finger: int = -1
var _brake_finger: int = -1
var _orbit_finger: int = -1
var _touch_steer_val: float = 0.0
var _touch_gas: float = 0.0
var _touch_brake: float = 0.0
var _btn_left_finger: int = -1
var _btn_right_finger: int = -1
var _btn_steer_ramp: float = 0.0

# UI references
var _hud_root: Control
var _speed_lbl: Label
var _gear_lbl: Label
var _alt_lbl: Label
var _dist_lbl: Label
var _route_banner: Label
var _cam_btn: Button
var _weather_btn: Button
var _cruise_btn: Button
var _drawer_panel: PanelContainer
var _steer_mode_btn: Button
var _lights_btn: Button
var _music_btn: Button
var _sfx_btn: Button
var _zen_restore_btn: Button

var _steer_pad: Panel
var _steer_thumb: Panel
var _btn_left_panel: Panel
var _btn_right_panel: Panel
var _gas_panel: Panel
var _brake_panel: Panel

func _ready() -> void:
	_build_ui()

func _make_glass_style(bg: Color, radius: int = 16, border: Color = Color(1, 1, 1, 0.22)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = border
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _style_button(btn: Button, bg: Color = Color(0.08, 0.11, 0.14, 0.68), font_sz: int = 18) -> void:
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color(0.97, 0.98, 0.99))
	btn.add_theme_stylebox_override("normal", _make_glass_style(bg, 14))
	btn.add_theme_stylebox_override("hover", _make_glass_style(bg.lightened(0.12), 14))
	btn.add_theme_stylebox_override("pressed", _make_glass_style(Color(0.16, 0.56, 0.36, 0.85), 14))
	btn.focus_mode = Control.FOCUS_NONE

func _build_ui() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	# 1. Top-Left Telemetry Pill (Speed + Gear + Real Altitude + Distance to Ba'dan)
	var telem_box := PanelContainer.new()
	telem_box.position = Vector2(20, 18)
	telem_box.add_theme_stylebox_override("panel", _make_glass_style(Color(0.06, 0.09, 0.12, 0.66), 18))
	telem_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(telem_box)

	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	telem_box.add_child(tv)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	tv.add_child(top_row)

	_speed_lbl = Label.new()
	_speed_lbl.text = "0 كم/س"
	_speed_lbl.add_theme_font_size_override("font_size", 28)
	_speed_lbl.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
	top_row.add_child(_speed_lbl)

	_gear_lbl = Label.new()
	_gear_lbl.text = "D"
	_gear_lbl.add_theme_font_size_override("font_size", 24)
	_gear_lbl.add_theme_color_override("font_color", Color(0.36, 0.92, 0.62))
	top_row.add_child(_gear_lbl)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 14)
	tv.add_child(sub_row)

	_alt_lbl = Label.new()
	_alt_lbl.text = "ارتفاع: 1,954 م"
	_alt_lbl.add_theme_font_size_override("font_size", 15)
	_alt_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 0.96))
	sub_row.add_child(_alt_lbl)

	_dist_lbl = Label.new()
	_dist_lbl.text = "8.2 كم ← بعدان"
	_dist_lbl.add_theme_font_size_override("font_size", 15)
	_dist_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.48))
	sub_row.add_child(_dist_lbl)

	# 2. Top-Center Subtle Route Title Banner
	_route_banner = Label.new()
	_route_banner.text = "طريق إب ← بعدان • اللواء الأخضر"
	_route_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_route_banner.anchor_left = 0.5
	_route_banner.anchor_right = 0.5
	_route_banner.offset_left = -190
	_route_banner.offset_right = 190
	_route_banner.offset_top = 18
	_route_banner.offset_bottom = 52
	_route_banner.add_theme_font_size_override("font_size", 17)
	_route_banner.add_theme_color_override("font_color", Color(0.98, 0.98, 0.95, 0.90))
	_route_banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	_route_banner.add_theme_constant_override("shadow_offset_y", 2)
	_route_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_route_banner)

	# 3. Top-Right Minimal Controls (Camera + Weather + Settings Drawer ☰)
	var top_right := HBoxContainer.new()
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.offset_left = -330
	top_right.offset_right = -20
	top_right.offset_top = 18
	top_right.offset_bottom = 66
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("separation", 8)
	_hud_root.add_child(top_right)

	_cam_btn = Button.new()
	_cam_btn.text = "كاميرا: خلفية"
	_style_button(_cam_btn, Color(0.08, 0.11, 0.14, 0.68), 16)
	_cam_btn.pressed.connect(func(): emit_signal("camera_cycled"))
	top_right.add_child(_cam_btn)

	_weather_btn = Button.new()
	_weather_btn.text = "صافي"
	_style_button(_weather_btn, Color(0.10, 0.24, 0.20, 0.72), 16)
	_weather_btn.pressed.connect(func(): emit_signal("weather_cycled"))
	top_right.add_child(_weather_btn)

	var menu_btn := Button.new()
	menu_btn.text = "☰"
	_style_button(menu_btn, Color(0.08, 0.11, 0.14, 0.74), 20)
	menu_btn.pressed.connect(func(): _drawer_panel.visible = not _drawer_panel.visible)
	top_right.add_child(menu_btn)

	# Collapsible Settings Drawer
	_drawer_panel = PanelContainer.new()
	_drawer_panel.anchor_left = 1.0
	_drawer_panel.anchor_right = 1.0
	_drawer_panel.offset_left = -245
	_drawer_panel.offset_right = -20
	_drawer_panel.offset_top = 74
	_drawer_panel.offset_bottom = 355
	_drawer_panel.visible = false
	_drawer_panel.add_theme_stylebox_override("panel", _make_glass_style(Color(0.06, 0.09, 0.12, 0.86), 16))
	_hud_root.add_child(_drawer_panel)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	_drawer_panel.add_child(dv)

	_steer_mode_btn = Button.new()
	_steer_mode_btn.text = "التوجيه: سلايدر ناعم"
	_style_button(_steer_mode_btn, Color(0.12, 0.18, 0.22, 0.80), 16)
	_steer_mode_btn.pressed.connect(_on_toggle_steer_mode)
	dv.add_child(_steer_mode_btn)

	_lights_btn = Button.new()
	_lights_btn.text = "الأضواء: إيقاف"
	_style_button(_lights_btn, Color(0.12, 0.18, 0.22, 0.80), 16)
	_lights_btn.pressed.connect(func(): emit_signal("headlights_toggled"))
	dv.add_child(_lights_btn)

	_music_btn = Button.new()
	_music_btn.text = "الموسيقى: تشغيل"
	_style_button(_music_btn, Color(0.12, 0.26, 0.20, 0.80), 16)
	_music_btn.pressed.connect(func(): emit_signal("music_toggled"))
	dv.add_child(_music_btn)

	_sfx_btn = Button.new()
	_sfx_btn.text = "الأصوات: تشغيل"
	_style_button(_sfx_btn, Color(0.12, 0.26, 0.20, 0.80), 16)
	_sfx_btn.pressed.connect(func(): emit_signal("sfx_toggled"))
	dv.add_child(_sfx_btn)

	var reset_btn := Button.new()
	reset_btn.text = "إعادة السيارة للطريق"
	_style_button(reset_btn, Color(0.32, 0.22, 0.10, 0.85), 16)
	reset_btn.pressed.connect(func():
		_drawer_panel.visible = false
		emit_signal("reset_requested")
	)
	dv.add_child(reset_btn)

	var zen_btn := Button.new()
	zen_btn.text = "إخفاء الواجهة (تصوير)"
	_style_button(zen_btn, Color(0.16, 0.16, 0.22, 0.85), 16)
	zen_btn.pressed.connect(_toggle_zen_mode)
	dv.add_child(zen_btn)

	# 4. Bottom-Left Analog Thumb Steering Pad (default)
	_steer_pad = Panel.new()
	_steer_pad.anchor_top = 1.0
	_steer_pad.anchor_bottom = 1.0
	_steer_pad.offset_left = 26
	_steer_pad.offset_right = 310
	_steer_pad.offset_top = -132
	_steer_pad.offset_bottom = -28
	_steer_pad.add_theme_stylebox_override("panel", _make_glass_style(Color(0.06, 0.09, 0.12, 0.50), 28))
	_steer_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_steer_pad)

	var steer_lbl := Label.new()
	steer_lbl.text = "◀   اسحب للتوجيه   ▶"
	steer_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	steer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	steer_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	steer_lbl.add_theme_font_size_override("font_size", 16)
	steer_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.58))
	steer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steer_pad.add_child(steer_lbl)

	_steer_thumb = Panel.new()
	_steer_thumb.size = Vector2(68, 68)
	_steer_thumb.position = Vector2(108, 18)
	_steer_thumb.add_theme_stylebox_override("panel", _make_glass_style(Color(0.24, 0.78, 0.52, 0.82), 34, Color(1, 1, 1, 0.75)))
	_steer_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steer_pad.add_child(_steer_thumb)

	# Optional Left/Right Buttons (hidden by default when Slider mode is active)
	_btn_left_panel = _make_touch_pad("◀", Vector2(26, -132), Vector2(146, -28), Color(0.08, 0.12, 0.16, 0.62), false)
	_btn_right_panel = _make_touch_pad("▶", Vector2(162, -132), Vector2(282, -28), Color(0.08, 0.12, 0.16, 0.62), false)
	_btn_left_panel.visible = false
	_btn_right_panel.visible = false

	# 5. Bottom-Right Multi-Touch Pedals + Cruise Control Pill
	_cruise_btn = Button.new()
	_cruise_btn.text = "مثبت السرعة"
	_cruise_btn.anchor_left = 1.0
	_cruise_btn.anchor_right = 1.0
	_cruise_btn.anchor_top = 1.0
	_cruise_btn.anchor_bottom = 1.0
	_cruise_btn.offset_left = -152
	_cruise_btn.offset_right = -24
	_cruise_btn.offset_top = -224
	_cruise_btn.offset_bottom = -176
	_style_button(_cruise_btn, Color(0.08, 0.12, 0.16, 0.68), 16)
	_cruise_btn.pressed.connect(func(): emit_signal("cruise_toggled"))
	_hud_root.add_child(_cruise_btn)

	_brake_panel = _make_touch_pad("فرامل\nR", Vector2(-276, -158), Vector2(-158, -28), Color(0.56, 0.14, 0.14, 0.66), true)
	_gas_panel = _make_touch_pad("بنزين\n▲", Vector2(-144, -158), Vector2(-24, -28), Color(0.12, 0.48, 0.28, 0.70), true)

	# Subtle restore button for Zen Mode
	_zen_restore_btn = Button.new()
	_zen_restore_btn.text = "إظهار الواجهة"
	_zen_restore_btn.anchor_left = 1.0
	_zen_restore_btn.anchor_right = 1.0
	_zen_restore_btn.offset_left = -156
	_zen_restore_btn.offset_right = -18
	_zen_restore_btn.offset_top = 18
	_zen_restore_btn.offset_bottom = 58
	_style_button(_zen_restore_btn, Color(0.06, 0.09, 0.12, 0.48), 15)
	_zen_restore_btn.visible = false
	_zen_restore_btn.pressed.connect(_toggle_zen_mode)
	add_child(_zen_restore_btn)

func _make_touch_pad(title: String, tl: Vector2, br: Vector2, bg: Color, anchor_right_side: bool) -> Panel:
	var p := Panel.new()
	if anchor_right_side:
		p.anchor_left = 1.0
		p.anchor_right = 1.0
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = tl.x
	p.offset_top = tl.y
	p.offset_right = br.x
	p.offset_bottom = br.y
	p.add_theme_stylebox_override("panel", _make_glass_style(bg, 22))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(p)

	var lbl := Label.new()
	lbl.text = title
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 21)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.94))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	return p

func _on_toggle_steer_mode() -> void:
	use_slider_steering = not use_slider_steering
	_steer_pad.visible = use_slider_steering
	_btn_left_panel.visible = not use_slider_steering
	_btn_right_panel.visible = not use_slider_steering
	_steer_mode_btn.text = "التوجيه: سلايدر ناعم" if use_slider_steering else "التوجيه: أزرار ◀ ▶"
	_steer_finger = -1
	_btn_left_finger = -1
	_btn_right_finger = -1
	_touch_steer_val = 0.0

func _toggle_zen_mode() -> void:
	zen_mode = not zen_mode
	_hud_root.visible = not zen_mode
	_drawer_panel.visible = false
	_zen_restore_btn.visible = zen_mode

func set_camera_label(txt: String) -> void:
	if _cam_btn:
		_cam_btn.text = "كاميرا: " + txt

func set_weather_label(txt: String) -> void:
	if _weather_btn:
		_weather_btn.text = txt

func set_cruise_active(active: bool, target_kmh: float) -> void:
	if _cruise_btn:
		_cruise_btn.text = ("مثبت: %d" % int(round(target_kmh))) if active else "مثبت السرعة"
		var col := Color(0.14, 0.58, 0.34, 0.88) if active else Color(0.08, 0.12, 0.16, 0.68)
		_style_button(_cruise_btn, col, 16)

func set_lights_state(on: bool) -> void:
	if _lights_btn:
		_lights_btn.text = "الأضواء: تشغيل" if on else "الأضواء: إيقاف"

func set_music_state(on: bool) -> void:
	if _music_btn:
		_music_btn.text = "الموسيقى: تشغيل" if on else "الموسيقى: إيقاف"

func set_sfx_state(on: bool) -> void:
	if _sfx_btn:
		_sfx_btn.text = "الأصوات: تشغيل" if on else "الأصوات: إيقاف"

func update_telemetry(speed_kmh: float, gear: String, altitude_m: float, remain_km: float) -> void:
	if _speed_lbl:
		_speed_lbl.text = "%d كم/س" % int(round(speed_kmh))
	if _gear_lbl:
		_gear_lbl.text = gear
	if _alt_lbl:
		_alt_lbl.text = "ارتفاع: %d م" % int(round(altitude_m))
	if _dist_lbl:
		if remain_km <= 0.15:
			_dist_lbl.text = "وصلت إلى بعدان! ★"
		else:
			_dist_lbl.text = "%.1f كم ← بعدان" % remain_km

func _input(event: InputEvent) -> void:
	# Desktop shortcut keys for testing in Godot Editor
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C: emit_signal("camera_cycled")
			KEY_R: emit_signal("reset_requested")
			KEY_K: emit_signal("cruise_toggled")
			KEY_L: emit_signal("headlights_toggled")
			KEY_F: emit_signal("weather_cycled")

	# True Multi-Touch handling via independent finger indices
	if event is InputEventScreenTouch:
		var idx: int = event.index
		var pos: Vector2 = event.position
		if event.pressed:
			if not zen_mode:
				if _gas_panel.get_global_rect().grow(12.0).has_point(pos):
					_gas_finger = idx
					_touch_gas = 1.0
					_gas_panel.modulate = Color(1.25, 1.25, 1.25)
					return
				if _brake_panel.get_global_rect().grow(12.0).has_point(pos):
					_brake_finger = idx
					_touch_brake = 1.0
					_brake_panel.modulate = Color(1.25, 1.25, 1.25)
					return
				if use_slider_steering and _steer_pad.get_global_rect().grow(14.0).has_point(pos):
					_steer_finger = idx
					_update_slider_from_x(pos.x)
					return
				if not use_slider_steering:
					if _btn_left_panel.get_global_rect().grow(10.0).has_point(pos):
						_btn_left_finger = idx
						_btn_left_panel.modulate = Color(1.3, 1.3, 1.3)
						return
					if _btn_right_panel.get_global_rect().grow(10.0).has_point(pos):
						_btn_right_finger = idx
						_btn_right_panel.modulate = Color(1.3, 1.3, 1.3)
						return

			# Upper/middle empty viewport finger -> Touch Free-Look Orbit!
			if _orbit_finger == -1 and pos.y > 76.0 and not _drawer_panel.visible:
				if _cruise_btn.get_global_rect().grow(8.0).has_point(pos):
					return
				_orbit_finger = idx
		else:
			if idx == _gas_finger:
				_gas_finger = -1
				_touch_gas = 0.0
				_gas_panel.modulate = Color.WHITE
			elif idx == _brake_finger:
				_brake_finger = -1
				_touch_brake = 0.0
				_brake_panel.modulate = Color.WHITE
			elif idx == _steer_finger:
				_steer_finger = -1
				_touch_steer_val = 0.0
			elif idx == _btn_left_finger:
				_btn_left_finger = -1
				_btn_left_panel.modulate = Color.WHITE
			elif idx == _btn_right_finger:
				_btn_right_finger = -1
				_btn_right_panel.modulate = Color.WHITE
			elif idx == _orbit_finger:
				_orbit_finger = -1

	elif event is InputEventScreenDrag:
		var idx: int = event.index
		if idx == _steer_finger:
			_update_slider_from_x(event.position.x)
		elif idx == _orbit_finger:
			emit_signal("orbit_dragged", event.relative.x, event.relative.y)

func _update_slider_from_x(global_x: float) -> void:
	var rect := _steer_pad.get_global_rect()
	var center_x := rect.position.x + rect.size.x * 0.5
	var half_w := maxf(24.0, rect.size.x * 0.42)
	var raw := clampf((global_x - center_x) / half_w, -1.0, 1.0)
	# Gentle non-linear ease curve near center for rock-solid highway precision
	_touch_steer_val = signf(raw) * pow(absf(raw), 1.35)

func _process(delta: float) -> void:
	# Combine touch controls with keyboard controls seamlessly
	var kb_gas := 1.0 if (Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) else 0.0
	var kb_brake := 1.0 if (Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_SPACE)) else 0.0
	var kb_left := 1.0 if (Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)) else 0.0
	var kb_right := 1.0 if (Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) else 0.0

	var btn_target := 0.0
	if _btn_left_finger != -1 or kb_left > 0.5:
		btn_target -= 1.0
	if _btn_right_finger != -1 or kb_right > 0.5:
		btn_target += 1.0

	if absf(btn_target) > 0.1:
		_btn_steer_ramp = move_toward(_btn_steer_ramp, btn_target, delta * 2.8)
	else:
		_btn_steer_ramp = move_toward(_btn_steer_ramp, 0.0, delta * 5.2)

	var eased_btn := signf(_btn_steer_ramp) * (_btn_steer_ramp * _btn_steer_ramp)
	steer_output = _touch_steer_val if _steer_finger != -1 else eased_btn
	throttle_output = maxf(_touch_gas, kb_gas)
	brake_output = maxf(_touch_brake, kb_brake)

	# Animate visual steering thumb smoothly
	if _steer_thumb and _steer_pad:
		var pad_w := _steer_pad.size.x
		var target_x := pad_w * 0.5 - _steer_thumb.size.x * 0.5 + steer_output * (pad_w * 0.36)
		_steer_thumb.position.x = lerpf(_steer_thumb.position.x, target_x, 1.0 - exp(-16.0 * delta))
