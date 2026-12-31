class_name HudController
extends CanvasLayer

## Sleek, Zero-Clutter Scenic-First Arabic Mobile HUD for Yemen Drive v13
## - Clean frosted-glass minimal telemetry (Speed, Gear, RPM, Zone, Minimap — ZERO sky clutter!)
## - ONLY 2 ultra-responsive steering modes: Draggable Steering Wheel (المقود) OR Crisp Press Buttons (◀ ▶) — 1-tap toggle!
## - Prominent tactile Camera Switcher (كاميرا), Horn (بوري), Gas/Brake pedals, Garage & Fast Travel
## - Zero stuck-touch bug (strict per-finger tracking + clean release + zero dead latency)

signal camera_cycled()
signal weather_cycled()
signal time_cycled()
signal cruise_toggled()
signal low_range_toggled()
signal headlights_toggled()
signal music_toggled()
signal sfx_toggled()
signal haptics_toggled()
signal reset_requested()
signal repair_requested()
signal steer_sens_cycled()
signal seat_height_changed(delta_y: float)
signal seat_depth_changed(delta_z: float)
signal fov_cycled()
signal cam_free_toggled()
signal cam_recentered()
signal vehicle_selected(idx: int)
signal landmark_selected(lm_id: String)
signal orbit_dragged(dx: float, dy: float)

var steer_output: float = 0.0
var throttle_output: float = 0.0
var brake_output: float = 0.0
var handbrake_output: bool = false
var horn_output: bool = false

var steer_mode: int = 0 # 0 = المقود الدائري (سحب ناعم), 1 = أزرار الضغط ◀ ▶
var zen_mode: bool = false

# Independent multi-touch finger indices (never conflict or get stuck!)
var _steer_finger: int = -1
var _wheel_anchor_x: float = 0.0
var _gas_finger: int = -1
var _brake_finger: int = -1
var _hb_finger: int = -1
var _horn_finger: int = -1
var _orbit_finger: int = -1
var _btn_left_finger: int = -1
var _btn_right_finger: int = -1

var _touch_steer_val: float = 0.0
var _touch_gas: float = 0.0
var _touch_brake: float = 0.0
var _btn_steer_ramp: float = 0.0
var _toast_timer: float = 0.0

var minimap: MinimapControl

var _hud_root: Control
var _speed_lbl: Label
var _gear_lbl: Label
var _abs_lbl: Label
var _rpm_fill: ColorRect
var _health_row: HBoxContainer
var _health_fill: ColorRect
var _health_lbl: Label
var _zone_lbl: Label
var _alt_dist_lbl: Label
var _perf_lbl: Label
var _toast_panel: PanelContainer
var _toast_lbl: Label

var _cam_btn: Button
var _top_steer_btn: Button
var _cruise_btn: Button
var _low4l_btn: Button
var _drawer_panel: PanelContainer
var _garage_modal: PanelContainer
var _travel_modal: PanelContainer
var _steer_mode_btn: Button
var _steer_sens_btn: Button
var _fov_btn: Button
var _cam_free_btn: Button
var _time_btn: Button
var _weather_btn: Button
var _lights_btn: Button
var _sfx_btn: Button
var _haptics_btn: Button
var _zen_restore_btn: Button

var _wheel_ctrl: SteeringWheelControl
var _btn_left_panel: Panel
var _btn_right_panel: Panel
var _gas_panel: Panel
var _brake_panel: Panel
var _hb_panel: Panel
var _horn_panel: Panel

func _ready() -> void:
	_build_ui()

func _make_glass(bg: Color, radius: int = 18, border: Color = Color(1, 1, 1, 0.22), bw: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.border_width_left = bw
	sb.border_width_right = bw
	sb.border_width_top = bw
	sb.border_width_bottom = bw
	sb.border_color = border
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _style_btn(btn: Button, bg: Color = Color(0.06, 0.10, 0.16, 0.72), font_sz: int = 15, radius: int = 20, border: Color = Color(1, 1, 1, 0.24)) -> void:
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	btn.add_theme_stylebox_override("normal", _make_glass(bg, radius, border, 2))
	btn.add_theme_stylebox_override("hover", _make_glass(bg.lightened(0.14), radius, Color(1, 1, 1, 0.42), 2))
	btn.add_theme_stylebox_override("pressed", _make_glass(Color(0.14, 0.60, 0.38, 0.92), radius, Color(0.55, 1.0, 0.75, 0.80), 2))
	btn.focus_mode = Control.FOCUS_NONE

func _build_ui() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	# 1. SLEEK TOP-LEFT STACK (Speedometer Card + GPS Radar strictly stacked in VBox -> ZERO overlap!)
	var left_stack := VBoxContainer.new()
	left_stack.position = Vector2(14, 12)
	left_stack.add_theme_constant_override("separation", 6)
	left_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(left_stack)

	var telem := PanelContainer.new()
	telem.add_theme_stylebox_override("panel", _make_glass(Color(0.04, 0.07, 0.12, 0.74), 18, Color(0.96, 0.80, 0.30, 0.32), 2))
	telem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_stack.add_child(telem)

	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 3)
	telem.add_child(tv)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 9)
	tv.add_child(row1)

	_speed_lbl = Label.new()
	_speed_lbl.text = "0"
	_speed_lbl.add_theme_font_size_override("font_size", 30)
	_speed_lbl.add_theme_color_override("font_color", Color(1.0, 0.99, 0.96))
	row1.add_child(_speed_lbl)

	var unit_lbl := Label.new()
	unit_lbl.text = "كم/س"
	unit_lbl.size_flags_vertical = Control.SIZE_SHRINK_END
	unit_lbl.add_theme_font_size_override("font_size", 12)
	unit_lbl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.92, 0.86))
	row1.add_child(unit_lbl)

	_gear_lbl = Label.new()
	_gear_lbl.text = "D1"
	_gear_lbl.add_theme_font_size_override("font_size", 21)
	_gear_lbl.add_theme_color_override("font_color", Color(0.28, 0.95, 0.62))
	row1.add_child(_gear_lbl)

	_abs_lbl = Label.new()
	_abs_lbl.text = "ABS"
	_abs_lbl.add_theme_font_size_override("font_size", 12)
	_abs_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.16))
	_abs_lbl.visible = false
	row1.add_child(_abs_lbl)

	# Sleek slim RPM bar
	var rpm_bg := ColorRect.new()
	rpm_bg.custom_minimum_size = Vector2(174, 5)
	rpm_bg.color = Color(1, 1, 1, 0.16)
	tv.add_child(rpm_bg)

	_rpm_fill = ColorRect.new()
	_rpm_fill.size = Vector2(28, 5)
	_rpm_fill.color = Color(0.24, 0.90, 0.56)
	rpm_bg.add_child(_rpm_fill)

	# Vehicle health bar — stays cleanly hidden at 100%, appears ONLY if car takes damage (<98%)!
	_health_row = HBoxContainer.new()
	_health_row.add_theme_constant_override("separation", 6)
	_health_row.visible = false
	tv.add_child(_health_row)

	_health_lbl = Label.new()
	_health_lbl.text = "100%"
	_health_lbl.add_theme_font_size_override("font_size", 11)
	_health_lbl.add_theme_color_override("font_color", Color(0.98, 0.72, 0.16))
	_health_row.add_child(_health_lbl)

	var h_bg := ColorRect.new()
	h_bg.custom_minimum_size = Vector2(124, 5)
	h_bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h_bg.color = Color(1, 1, 1, 0.16)
	_health_row.add_child(h_bg)

	_health_fill = ColorRect.new()
	_health_fill.size = Vector2(124, 5)
	_health_fill.color = Color(0.26, 0.90, 0.52)
	h_bg.add_child(_health_fill)

	_zone_lbl = Label.new()
	_zone_lbl.text = "مثلث المواصلات"
	_zone_lbl.add_theme_font_size_override("font_size", 12)
	_zone_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.42))
	tv.add_child(_zone_lbl)

	_alt_dist_lbl = Label.new()
	_alt_dist_lbl.text = "1,903 م • 8.9 كم"
	_alt_dist_lbl.add_theme_font_size_override("font_size", 11)
	_alt_dist_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 0.98, 0.90))
	tv.add_child(_alt_dist_lbl)

	# Compact GPS Radar cleanly stacked BELOW speed card with zero overlap!
	minimap = MinimapControl.new()
	minimap.custom_minimum_size = Vector2(146, 76)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_stack.add_child(minimap)

	# 1B. CLEAN DARK-GOLD TOP GPS + FUEL DISTANCE PILL (pure Cairo Arabic — zero corrupted emoji fallback glyphs!)
	var nav_pill := PanelContainer.new()
	nav_pill.name = "TopNavFuelPill"
	nav_pill.anchor_left = 0.5; nav_pill.anchor_right = 0.5
	nav_pill.offset_left = -210; nav_pill.offset_right = 110
	nav_pill.offset_top = 12; nav_pill.offset_bottom = 48
	nav_pill.add_theme_stylebox_override("panel", _make_glass(Color(0.05, 0.08, 0.13, 0.80), 18, Color(0.96, 0.78, 0.24, 0.62), 2))
	nav_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(nav_pill)

	var nav_lbl := Label.new()
	nav_lbl.name = "NavFuelLabel"
	nav_lbl.text = "تقاطع المجد: 880 م  •  الوقود: 95 م"
	nav_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nav_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nav_lbl.add_theme_font_size_override("font_size", 14)
	nav_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.78))
	nav_pill.add_child(nav_lbl)

	# Subtle non-intrusive toast pill (appears below nav pill ONLY on fuel save or steer toggle!)
	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.5; _toast_panel.anchor_right = 0.5
	_toast_panel.offset_left = -220; _toast_panel.offset_right = 220
	_toast_panel.offset_top = 54; _toast_panel.offset_bottom = 92
	_toast_panel.add_theme_stylebox_override("panel", _make_glass(Color(0.05, 0.34, 0.20, 0.92), 18, Color(0.98, 0.84, 0.32, 0.82), 2))
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_toast_panel)

	_toast_lbl = Label.new()
	_toast_lbl.text = ""
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 14)
	_toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.98, 0.88))
	_toast_panel.add_child(_toast_lbl)

	# Quiet bottom-center OSM attribution (zero sky clutter!)
	var osm_lbl := Label.new()
	osm_lbl.text = "© OSM • Overture • GBA"
	osm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	osm_lbl.anchor_left = 0.5; osm_lbl.anchor_right = 0.5
	osm_lbl.anchor_top = 1.0; osm_lbl.anchor_bottom = 1.0
	osm_lbl.offset_left = -120; osm_lbl.offset_right = 120
	osm_lbl.offset_top = -22; osm_lbl.offset_bottom = -4
	osm_lbl.add_theme_font_size_override("font_size", 10)
	osm_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.42))
	osm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(osm_lbl)

	# 2. CLEAN TOP-RIGHT ESSENTIAL PILL BAR (Includes 1-tap Reset Car button so player NEVER gets stuck!)
	var top_right := HBoxContainer.new()
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.offset_left = -520
	top_right.offset_right = -14
	top_right.offset_top = 12
	top_right.offset_bottom = 52
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("separation", 6)
	_hud_root.add_child(top_right)

	var top_reset_btn := Button.new()
	top_reset_btn.text = "إعادة"
	_style_btn(top_reset_btn, Color(0.56, 0.24, 0.08, 0.88), 14, 18, Color(1.0, 0.72, 0.34, 0.55))
	top_reset_btn.pressed.connect(func(): emit_signal("reset_requested"))
	top_right.add_child(top_reset_btn)

	_cam_btn = Button.new()
	_cam_btn.text = "كاميرا"
	_style_btn(_cam_btn, Color(0.08, 0.24, 0.40, 0.82), 14, 18, Color(0.48, 0.80, 1.0, 0.45))
	_cam_btn.pressed.connect(func(): emit_signal("camera_cycled"))
	top_right.add_child(_cam_btn)

	_top_steer_btn = Button.new()
	_top_steer_btn.text = "مقود"
	_style_btn(_top_steer_btn, Color(0.08, 0.34, 0.24, 0.82), 14, 18, Color(0.38, 0.94, 0.64, 0.45))
	_top_steer_btn.pressed.connect(_on_cycle_steer_mode)
	top_right.add_child(_top_steer_btn)

	var map_btn := Button.new()
	map_btn.text = "المحطات"
	_style_btn(map_btn, Color(0.06, 0.11, 0.17, 0.76), 14, 18)
	map_btn.pressed.connect(func():
		_garage_modal.visible = false
		_drawer_panel.visible = false
		_travel_modal.visible = not _travel_modal.visible
	)
	top_right.add_child(map_btn)

	var garage_btn := Button.new()
	garage_btn.text = "الجراج"
	_style_btn(garage_btn, Color(0.50, 0.28, 0.06, 0.82), 14, 18, Color(1.0, 0.78, 0.34, 0.45))
	garage_btn.pressed.connect(func():
		_travel_modal.visible = false
		_drawer_panel.visible = false
		_garage_modal.visible = not _garage_modal.visible
	)
	top_right.add_child(garage_btn)

	var menu_btn := Button.new()
	menu_btn.text = "☰"
	_style_btn(menu_btn, Color(0.06, 0.10, 0.16, 0.80), 17, 18)
	menu_btn.pressed.connect(func():
		_garage_modal.visible = false
		_travel_modal.visible = false
		_drawer_panel.visible = not _drawer_panel.visible
	)
	top_right.add_child(menu_btn)

	_build_settings_drawer()
	_build_garage_modal()
	_build_travel_modal()

	# 3. BOTTOM-LEFT STEERING: STRICTLY 2 ULTRA-RESPONSIVE MODES (Draggable Wheel OR Crisp Press Buttons ◀ ▶)
	_wheel_ctrl = SteeringWheelControl.new()
	_wheel_ctrl.name = "DraggableSteeringWheel"
	_wheel_ctrl.anchor_top = 1.0
	_wheel_ctrl.anchor_bottom = 1.0
	_wheel_ctrl.offset_left = 28
	_wheel_ctrl.offset_right = 204
	_wheel_ctrl.offset_top = -198
	_wheel_ctrl.offset_bottom = -22
	_wheel_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wheel_ctrl.visible = true
	_hud_root.add_child(_wheel_ctrl)

	_btn_left_panel = _make_touch_pad("◀", Vector2(24, -142), Vector2(146, -26), Color(0.06, 0.10, 0.16, 0.74), false, 34, 24, Color(1, 1, 1, 0.28))
	_btn_right_panel = _make_touch_pad("▶", Vector2(202, -142), Vector2(324, -26), Color(0.06, 0.10, 0.16, 0.74), false, 34, 24, Color(1, 1, 1, 0.28))
	_btn_left_panel.visible = false
	_btn_right_panel.visible = false

	# 4. BOTTOM-RIGHT SLEEK DRIVING CONTROLS (Prominent Horn + Handbrake + Cruise + 4L + Ergonomic Gas/Brake Pedals)
	# Prominent circular tactile Horn (البوري) neatly beside pedals for instant reach!
	_horn_panel = _make_touch_pad("بوري", Vector2(-396, -110), Vector2(-324, -38), Color(0.62, 0.42, 0.06, 0.86), true, 16, 36, Color(1.0, 0.86, 0.34, 0.65))

	# Slim, sleek secondary pills tucked cleanly above pedals (zero crowding)
	_cruise_btn = Button.new()
	_cruise_btn.text = "مثبت"
	_cruise_btn.anchor_left = 1.0; _cruise_btn.anchor_right = 1.0; _cruise_btn.anchor_top = 1.0; _cruise_btn.anchor_bottom = 1.0
	_cruise_btn.offset_left = -302; _cruise_btn.offset_right = -224; _cruise_btn.offset_top = -222; _cruise_btn.offset_bottom = -180
	_style_btn(_cruise_btn, Color(0.05, 0.09, 0.14, 0.70), 14, 18)
	_cruise_btn.pressed.connect(func(): emit_signal("cruise_toggled"))
	_hud_root.add_child(_cruise_btn)

	_low4l_btn = Button.new()
	_low4l_btn.text = "4L"
	_low4l_btn.anchor_left = 1.0; _low4l_btn.anchor_right = 1.0; _low4l_btn.anchor_top = 1.0; _low4l_btn.anchor_bottom = 1.0
	_low4l_btn.offset_left = -214; _low4l_btn.offset_right = -152; _low4l_btn.offset_top = -222; _low4l_btn.offset_bottom = -180
	_style_btn(_low4l_btn, Color(0.05, 0.09, 0.14, 0.70), 15, 18)
	_low4l_btn.pressed.connect(func(): emit_signal("low_range_toggled"))
	_hud_root.add_child(_low4l_btn)

	_hb_panel = _make_touch_pad("جلنط", Vector2(-142, -222), Vector2(-24, -180), Color(0.48, 0.12, 0.14, 0.76), true, 14, 18, Color(1.0, 0.45, 0.45, 0.40))

	# Sleek Automotive Pedals: Brake/R (wide left) + Tall Gas pedal (right) with generous 30px thumb gap!
	_brake_panel = _make_touch_pad("فرامل\nR", Vector2(-302, -162), Vector2(-176, -26), Color(0.62, 0.14, 0.16, 0.78), true, 21, 24, Color(1.0, 0.48, 0.48, 0.52))
	_gas_panel = _make_touch_pad("بنزين\n▲", Vector2(-146, -168), Vector2(-24, -26), Color(0.10, 0.56, 0.30, 0.84), true, 22, 24, Color(0.42, 0.98, 0.66, 0.58))

	# Subtle Zen Restore Button
	_zen_restore_btn = Button.new()
	_zen_restore_btn.text = "إظهار"
	_zen_restore_btn.anchor_left = 1.0; _zen_restore_btn.anchor_right = 1.0
	_zen_restore_btn.offset_left = -104; _zen_restore_btn.offset_right = -16; _zen_restore_btn.offset_top = 14; _zen_restore_btn.offset_bottom = 52
	_style_btn(_zen_restore_btn, Color(0.05, 0.08, 0.12, 0.52), 14, 18)
	_zen_restore_btn.visible = false
	_zen_restore_btn.pressed.connect(_toggle_zen_mode)
	add_child(_zen_restore_btn)

func _build_settings_drawer() -> void:
	_drawer_panel = PanelContainer.new()
	_drawer_panel.anchor_left = 1.0; _drawer_panel.anchor_right = 1.0
	_drawer_panel.offset_left = -316; _drawer_panel.offset_right = -14; _drawer_panel.offset_top = 60; _drawer_panel.offset_bottom = 415
	_drawer_panel.visible = false
	_drawer_panel.add_theme_stylebox_override("panel", _make_glass(Color(0.04, 0.07, 0.12, 0.95), 18, Color(1, 1, 1, 0.24), 2))
	_hud_root.add_child(_drawer_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_drawer_panel.add_child(scroll)

	var dv := VBoxContainer.new()
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 6)
	scroll.add_child(dv)

	# Row 1 (TOP PRIORITY!): 1-Tap Reset Car & Full Repair ALWAYS visible at the very top!
	var quick_row := HBoxContainer.new(); quick_row.add_theme_constant_override("separation", 6); dv.add_child(quick_row)
	var reset_btn := Button.new(); reset_btn.text = "إعادة للطريق"; reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(reset_btn, Color(0.56, 0.24, 0.08, 0.94), 13, 12)
	reset_btn.pressed.connect(func():
		_drawer_panel.visible = false
		emit_signal("reset_requested")
	)
	quick_row.add_child(reset_btn)

	var rep_btn := Button.new(); rep_btn.text = "إصلاح 100%"; rep_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rep_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(rep_btn, Color(0.10, 0.36, 0.20, 0.94), 13, 12)
	rep_btn.pressed.connect(func():
		_drawer_panel.visible = false
		emit_signal("repair_requested")
	)
	quick_row.add_child(rep_btn)

	# Row 2: Steering Mode + Sensitivity
	var steer_row := HBoxContainer.new(); steer_row.add_theme_constant_override("separation", 6); dv.add_child(steer_row)
	_steer_mode_btn = Button.new(); _steer_mode_btn.text = "مقود سحب"; _steer_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_steer_mode_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(_steer_mode_btn, Color(0.10, 0.30, 0.22, 0.88), 12, 12)
	_steer_mode_btn.pressed.connect(_on_cycle_steer_mode)
	steer_row.add_child(_steer_mode_btn)

	_steer_sens_btn = Button.new(); _steer_sens_btn.text = "حساسية: متوازن"; _steer_sens_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_steer_sens_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(_steer_sens_btn, Color(0.10, 0.16, 0.24, 0.88), 12, 12)
	_steer_sens_btn.pressed.connect(func(): emit_signal("steer_sens_cycled"))
	steer_row.add_child(_steer_sens_btn)

	# Row 3: Time of Day + Weather
	var atmo_row := HBoxContainer.new(); atmo_row.add_theme_constant_override("separation", 6); dv.add_child(atmo_row)
	_time_btn = Button.new(); _time_btn.text = "صباح إب"; _time_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(_time_btn, Color(0.22, 0.18, 0.34, 0.88), 13, 12)
	_time_btn.pressed.connect(func(): emit_signal("time_cycled"))
	atmo_row.add_child(_time_btn)

	_weather_btn = Button.new(); _weather_btn.text = "صافي"; _weather_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weather_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(_weather_btn, Color(0.08, 0.22, 0.30, 0.88), 13, 12)
	_weather_btn.pressed.connect(func(): emit_signal("weather_cycled"))
	atmo_row.add_child(_weather_btn)

	# Row 4: Headlights + SFX
	var av_row := HBoxContainer.new(); av_row.add_theme_constant_override("separation", 6); dv.add_child(av_row)
	_lights_btn = Button.new(); _lights_btn.text = "الأضواء: إيقاف"; _lights_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lights_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(_lights_btn, Color(0.10, 0.16, 0.24, 0.88), 12, 12)
	_lights_btn.pressed.connect(func(): emit_signal("headlights_toggled"))
	av_row.add_child(_lights_btn)

	_sfx_btn = Button.new(); _sfx_btn.text = "الأصوات: تشغيل"; _sfx_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sfx_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(_sfx_btn, Color(0.08, 0.26, 0.18, 0.88), 12, 12)
	_sfx_btn.pressed.connect(func(): emit_signal("sfx_toggled"))
	av_row.add_child(_sfx_btn)

	# Row 5: Seat Camera Adjustment
	var seat_row := HBoxContainer.new(); seat_row.add_theme_constant_override("separation", 4); dv.add_child(seat_row)
	var up_b := Button.new(); up_b.text = "مقعد ▲"; up_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; up_b.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(up_b, Color(0.10, 0.20, 0.28, 0.88), 12, 10)
	up_b.pressed.connect(func(): emit_signal("seat_height_changed", 0.04)); seat_row.add_child(up_b)
	var dn_b := Button.new(); dn_b.text = "مقعد ▼"; dn_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; dn_b.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(dn_b, Color(0.10, 0.20, 0.28, 0.88), 12, 10)
	dn_b.pressed.connect(func(): emit_signal("seat_height_changed", -0.04)); seat_row.add_child(dn_b)
	var fwd_b := Button.new(); fwd_b.text = "أمام"; fwd_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; fwd_b.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(fwd_b, Color(0.10, 0.20, 0.28, 0.88), 12, 10)
	fwd_b.pressed.connect(func(): emit_signal("seat_depth_changed", 0.05)); seat_row.add_child(fwd_b)
	var bck_b := Button.new(); bck_b.text = "خلف"; bck_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bck_b.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(bck_b, Color(0.10, 0.20, 0.28, 0.88), 12, 10)
	bck_b.pressed.connect(func(): emit_signal("seat_depth_changed", -0.05)); seat_row.add_child(bck_b)

	# Row 6: FOV + Camera Recenter
	var cam_row2 := HBoxContainer.new(); cam_row2.add_theme_constant_override("separation", 4); dv.add_child(cam_row2)
	_fov_btn = Button.new(); _fov_btn.text = "زاوية 74°"; _fov_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _fov_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(_fov_btn, Color(0.12, 0.22, 0.32, 0.88), 12, 10)
	_fov_btn.pressed.connect(func(): emit_signal("fov_cycled")); cam_row2.add_child(_fov_btn)

	_cam_free_btn = Button.new(); _cam_free_btn.text = "عودة: تلقائي"; _cam_free_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _cam_free_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(_cam_free_btn, Color(0.12, 0.26, 0.22, 0.88), 12, 10)
	_cam_free_btn.pressed.connect(func(): emit_signal("cam_free_toggled")); cam_row2.add_child(_cam_free_btn)

	var rec_b := Button.new(); rec_b.text = "توسيط"; rec_b.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(rec_b, Color(0.24, 0.18, 0.12, 0.88), 12, 10)
	rec_b.pressed.connect(func(): emit_signal("cam_recentered")); cam_row2.add_child(rec_b)

	# Row 7: Haptics + FPS Monitor
	var util_row := HBoxContainer.new(); util_row.add_theme_constant_override("separation", 6); dv.add_child(util_row)
	_haptics_btn = Button.new(); _haptics_btn.text = "الاهتزاز: تشغيل"; _haptics_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _haptics_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(_haptics_btn, Color(0.08, 0.26, 0.18, 0.88), 12, 12)
	_haptics_btn.pressed.connect(func(): emit_signal("haptics_toggled")); util_row.add_child(_haptics_btn)

	var perf_btn := Button.new(); perf_btn.text = "FPS: إيقاف"; perf_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; perf_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(perf_btn, Color(0.12, 0.18, 0.24, 0.88), 12, 12)
	perf_btn.pressed.connect(func():
		if _perf_lbl:
			_perf_lbl.visible = not _perf_lbl.visible
			perf_btn.text = "FPS: تشغيل" if _perf_lbl.visible else "FPS: إيقاف"
	)
	util_row.add_child(perf_btn)

	# Row 8: Zen Photo Mode + Close Drawer
	var end_row := HBoxContainer.new(); end_row.add_theme_constant_override("separation", 6); dv.add_child(end_row)
	var zen_btn := Button.new(); zen_btn.text = "وضع التصوير"; zen_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL; zen_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(zen_btn, Color(0.14, 0.14, 0.24, 0.88), 12, 12)
	zen_btn.pressed.connect(_toggle_zen_mode); end_row.add_child(zen_btn)

	var close_d := Button.new(); close_d.text = "إغلاق"; close_d.size_flags_horizontal = Control.SIZE_EXPAND_FILL; close_d.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_btn(close_d, Color(0.42, 0.14, 0.14, 0.88), 12, 12)
	close_d.pressed.connect(func(): _drawer_panel.visible = false); end_row.add_child(close_d)

	# Hidden by default for a clean scenic sky — 1-tap toggle inside ☰ menu!
	_perf_lbl = Label.new()
	_perf_lbl.text = ""
	_perf_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_perf_lbl.anchor_left = 0.5; _perf_lbl.anchor_right = 0.5
	_perf_lbl.offset_left = -280; _perf_lbl.offset_right = 280
	_perf_lbl.offset_top = 10; _perf_lbl.offset_bottom = 32
	_perf_lbl.add_theme_font_size_override("font_size", 12)
	_perf_lbl.add_theme_color_override("font_color", Color(0.45, 0.98, 0.70))
	_perf_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	_perf_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_perf_lbl.visible = false
	_perf_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_perf_lbl)

func _build_garage_modal() -> void:
	_garage_modal = PanelContainer.new()
	_garage_modal.anchor_left = 0.5; _garage_modal.anchor_right = 0.5
	_garage_modal.anchor_top = 0.5; _garage_modal.anchor_bottom = 0.5
	_garage_modal.offset_left = -240; _garage_modal.offset_right = 240
	_garage_modal.offset_top = -205; _garage_modal.offset_bottom = 205
	_garage_modal.visible = false
	_garage_modal.add_theme_stylebox_override("panel", _make_glass(Color(0.04, 0.07, 0.12, 0.95), 22, Color(0.95, 0.78, 0.28, 0.55), 2))
	_hud_root.add_child(_garage_modal)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_garage_modal.add_child(v)

	var title := Label.new()
	title.text = "جراج سيارات اليمن"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.42))
	v.add_child(title)

	var specs := YemenGarage.get_specs()
	for i in range(specs.size()):
		var sp := specs[i]
		var idx := i
		var b := Button.new()
		b.text = "%s — %s" % [str(sp["name"]), str(sp["subtitle"])]
		_style_btn(b, Color(0.08, 0.14, 0.22, 0.88), 15, 14)
		b.pressed.connect(func():
			_garage_modal.visible = false
			emit_signal("vehicle_selected", idx)
		)
		v.add_child(b)

	var close_b := Button.new()
	close_b.text = "إغلاق"
	_style_btn(close_b, Color(0.42, 0.14, 0.14, 0.88), 15, 14)
	close_b.pressed.connect(func(): _garage_modal.visible = false)
	v.add_child(close_b)

func _build_travel_modal() -> void:
	_travel_modal = PanelContainer.new()
	_travel_modal.anchor_left = 0.5; _travel_modal.anchor_right = 0.5
	_travel_modal.anchor_top = 0.5; _travel_modal.anchor_bottom = 0.5
	_travel_modal.offset_left = -245; _travel_modal.offset_right = 245
	_travel_modal.offset_top = -230; _travel_modal.offset_bottom = 230
	_travel_modal.visible = false
	_travel_modal.add_theme_stylebox_override("panel", _make_glass(Color(0.04, 0.07, 0.12, 0.95), 22, Color(0.28, 0.90, 0.58, 0.55), 2))
	_hud_root.add_child(_travel_modal)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_travel_modal.add_child(v)

	var title := Label.new()
	title.text = "انتقال سريع — طريق إب إلى بعدان (8.9 كم)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.36, 0.94, 0.64))
	v.add_child(title)

	var stops: Array[Array] = [
		["cp1_almuwassalat", "1. مثلث المواصلات ومحطة مارح (0.0 كم)"],
		["cp2_before_almajd", "2. تقاطع المجد الرباعي ومستشفى المجد (0.9 كم)"],
		["cp3_after_almajd", "3. بداية طلعة بعدان المزدوجة (1.1 كم)"],
		["cp4_taj_ibb", "4. جامع حُمران ومنتزه تاج إب (2.4 كم)"],
		["cp5_waterfall_naqil", "5. مفترق شلال إب (نزلة 100م) وبقالة الشلال (3.9 كم)"],
		["cp6_ras_alnaqil", "6. محطة جبل بعدان ورأس النقيل (5.0 كم)"],
		["cp7_almaydan", "7. الميدان — جبل بعدان (8.9 كم)"],
	]
	for st in stops:
		var lm_id: String = st[0]
		var b := Button.new()
		b.text = st[1]
		_style_btn(b, Color(0.08, 0.20, 0.16, 0.88), 14, 14)
		b.pressed.connect(func():
			_travel_modal.visible = false
			emit_signal("landmark_selected", lm_id)
		)
		v.add_child(b)

	var close_b := Button.new()
	close_b.text = "إغلاق"
	_style_btn(close_b, Color(0.42, 0.14, 0.14, 0.88), 15, 14)
	close_b.pressed.connect(func(): _travel_modal.visible = false)
	v.add_child(close_b)

func _make_touch_pad(title: String, tl: Vector2, br: Vector2, bg: Color, anchor_right_side: bool, font_sz: int = 20, radius: int = 20, border: Color = Color(1, 1, 1, 0.26)) -> Panel:
	var p := Panel.new()
	if anchor_right_side:
		p.anchor_left = 1.0
		p.anchor_right = 1.0
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = tl.x; p.offset_top = tl.y
	p.offset_right = br.x; p.offset_bottom = br.y
	p.add_theme_stylebox_override("panel", _make_glass(bg, radius, border, 2))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(p)

	var lbl := Label.new()
	lbl.text = title
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	return p

func _on_cycle_steer_mode() -> void:
	# Strictly 2 crisp modes: 0 = المقود الدائري (Wheel), 1 = أزرار الضغط ◀ ▶ (Buttons)!
	steer_mode = (steer_mode + 1) % 2
	if _wheel_ctrl: _wheel_ctrl.visible = (steer_mode == 0)
	_btn_left_panel.visible = (steer_mode == 1)
	_btn_right_panel.visible = (steer_mode == 1)
	if steer_mode == 0:
		if _steer_mode_btn: _steer_mode_btn.text = "التوجيه: مقود سحب دائري"
		if _top_steer_btn: _top_steer_btn.text = "مقود"
		show_toast("المقود الدائري — اسحب للّف واتركه يرجع للوسط", 2.4)
	else:
		if _steer_mode_btn: _steer_mode_btn.text = "التوجيه: أزرار ◀ ▶"
		if _top_steer_btn: _top_steer_btn.text = "أزرار ◀▶"
		show_toast("أزرار التوجيه ◀ ▶ — استجابة ناعمة وسريعة", 2.4)
	_clear_all_touch_fingers()

func _clear_all_touch_fingers() -> void:
	_steer_finger = -1
	_btn_left_finger = -1
	_btn_right_finger = -1
	_touch_steer_val = 0.0
	_btn_steer_ramp = 0.0
	if _btn_left_panel: _btn_left_panel.modulate = Color.WHITE
	if _btn_right_panel: _btn_right_panel.modulate = Color.WHITE

func show_toast(msg: String, duration: float = 3.6) -> void:
	if _toast_lbl and _toast_panel:
		_toast_lbl.text = msg
		_toast_panel.visible = true
		_toast_timer = duration

func clear_toast() -> void:
	_toast_timer = 0.0
	if _toast_panel:
		_toast_panel.visible = false

func _toggle_zen_mode() -> void:
	zen_mode = not zen_mode
	_hud_root.visible = not zen_mode
	_drawer_panel.visible = false
	_garage_modal.visible = false
	_travel_modal.visible = false
	_zen_restore_btn.visible = zen_mode

func set_car_title(_car_name: String) -> void:
	pass # Kept sky clean & uncluttered per user preference!

func set_camera_label(txt: String) -> void:
	if _cam_btn: _cam_btn.text = txt

func set_weather_label(txt: String) -> void:
	if _weather_btn: _weather_btn.text = txt

func set_time_label(txt: String) -> void:
	if _time_btn: _time_btn.text = txt

func set_cruise_active(active: bool, target_kmh: float) -> void:
	if _cruise_btn:
		_cruise_btn.text = ("%d" % int(round(target_kmh))) if active else "مثبت"
		var col := Color(0.12, 0.56, 0.34, 0.90) if active else Color(0.05, 0.09, 0.14, 0.70)
		_style_btn(_cruise_btn, col, 14, 18)

func set_low_range_active(active: bool) -> void:
	if _low4l_btn:
		var col := Color(0.76, 0.42, 0.08, 0.92) if active else Color(0.05, 0.09, 0.14, 0.70)
		_style_btn(_low4l_btn, col, 15, 18)

func set_lights_state(on: bool) -> void:
	if _lights_btn: _lights_btn.text = "الأضواء: تشغيل" if on else "الأضواء: إيقاف"

func set_music_state(_on: bool) -> void:
	pass

func set_sfx_state(on: bool) -> void:
	if _sfx_btn: _sfx_btn.text = "الأصوات: تشغيل" if on else "الأصوات: إيقاف"

func set_haptics_state(on: bool) -> void:
	if _haptics_btn: _haptics_btn.text = "اهتزاز اللمس: تشغيل" if on else "اهتزاز اللمس: إيقاف"

func set_steer_sens_label(lbl: String) -> void:
	if _steer_sens_btn: _steer_sens_btn.text = "حساسية التوجيه: " + lbl

func set_fov_label(fov_deg: float) -> void:
	if _fov_btn: _fov_btn.text = "زاوية %d°" % int(round(fov_deg))

func set_cam_free_state(auto_recenter: bool) -> void:
	if _cam_free_btn:
		_cam_free_btn.text = "عودة: تلقائي" if auto_recenter else "كاميرا: حرة ثابتة"

func update_telemetry(speed_kmh: float, gear: String, rpm_norm: float, altitude_m: float, zone_name: String, remain_km: float, health_pct: float = 100.0, abs_on: bool = false) -> void:
	if _speed_lbl: _speed_lbl.text = "%d" % int(round(speed_kmh))
	if _gear_lbl: _gear_lbl.text = gear
	if _abs_lbl: _abs_lbl.visible = abs_on
	if _rpm_fill:
		_rpm_fill.size.x = clampf(rpm_norm, 0.06, 1.0) * 182.0
		_rpm_fill.color = Color(0.96, 0.28, 0.22) if rpm_norm > 0.84 else Color(0.24, 0.90, 0.56)
	if _health_row and _health_fill and _health_lbl:
		var hp := clampf(health_pct, 0.0, 100.0)
		_health_row.visible = (hp < 98.0)
		if _health_row.visible:
			_health_lbl.text = "%d%%" % int(round(hp))
			_health_fill.size.x = maxf(4.0, (hp / 100.0) * 128.0)
			var hcol := Color(0.26, 0.90, 0.52) if hp >= 65.0 else (Color(0.98, 0.72, 0.16) if hp >= 35.0 else Color(0.96, 0.24, 0.20))
			_health_fill.color = hcol
			_health_lbl.add_theme_color_override("font_color", hcol)
	if _zone_lbl:
		var clean_z := zone_name.split("(")[0].strip_edges()
		_zone_lbl.text = clean_z
	if _alt_dist_lbl:
		var dist_txt := "وصلت الميدان ★" if remain_km <= 0.15 else ("%.1f كم" % remain_km)
		_alt_dist_lbl.text = "%d م • %s" % [int(round(altitude_m)), dist_txt]

func update_navigation(next_name: String, next_dist_m: float, fuel_dist_m: float) -> void:
	var nl := _hud_root.get_node_or_null("TopNavFuelPill/NavFuelLabel") as Label
	if nl == null:
		return
	var nd_txt := ("%d م" % int(round(next_dist_m))) if next_dist_m < 1000.0 else ("%.1f كم" % (next_dist_m / 1000.0))
	var fd_txt := ("%d م" % int(round(fuel_dist_m))) if fuel_dist_m < 1000.0 else ("%.1f كم" % (fuel_dist_m / 1000.0))
	var short_n := next_name
	if short_n.length() > 18:
		short_n = short_n.substr(0, 18)
	nl.text = "%s: %s  •  الوقود: %s" % [short_n, nd_txt, fd_txt]

func update_perf(fps: int, avg_ms: float, p95_ms: float, ram_mb: float, draw_calls: int, near_cells: int, hlod_cells: int, tot_cells: int, jolt_cols: int) -> void:
	if _perf_lbl and _perf_lbl.visible:
		_perf_lbl.text = "FPS:%d | %.1fms (P95:%.1f) | DC:%d | Cells:%d+%d/%d | Jolt:%d | RAM:%.0fMB" % [
			fps, avg_ms, p95_ms, draw_calls, near_cells, hlod_cells, tot_cells, jolt_cols, ram_mb
		]

func _is_modal_open() -> bool:
	return _drawer_panel.visible or _garage_modal.visible or _travel_modal.visible

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C: emit_signal("camera_cycled")
			KEY_R: emit_signal("reset_requested")
			KEY_K: emit_signal("cruise_toggled")
			KEY_L: emit_signal("headlights_toggled")
			KEY_F: emit_signal("weather_cycled")
			KEY_T: emit_signal("time_cycled")
			KEY_G: emit_signal("low_range_toggled")

	if event is InputEventScreenTouch:
		var idx: int = event.index
		var pos: Vector2 = event.position
		if event.pressed and not event.canceled:
			if not zen_mode and not _is_modal_open():
				if _gas_panel.get_global_rect().grow(8.0).has_point(pos):
					_gas_finger = idx; _touch_gas = 1.0; _gas_panel.modulate = Color(1.28, 1.28, 1.28); return
				if _brake_panel.get_global_rect().grow(8.0).has_point(pos):
					_brake_finger = idx; _touch_brake = 1.0; _brake_panel.modulate = Color(1.28, 1.28, 1.28); return
				if _hb_panel.get_global_rect().grow(6.0).has_point(pos):
					_hb_finger = idx; _hb_panel.modulate = Color(1.32, 1.32, 1.32); return
				if _horn_panel.get_global_rect().grow(8.0).has_point(pos):
					_horn_finger = idx; _horn_panel.modulate = Color(1.35, 1.35, 1.35); return
				if steer_mode == 0 and _wheel_ctrl and _wheel_ctrl.get_global_rect().grow(28.0).has_point(pos):
					_steer_finger = idx
					_wheel_anchor_x = pos.x
					_touch_steer_val = 0.0
					return
				if steer_mode == 1:
					if _btn_left_panel.get_global_rect().grow(8.0).has_point(pos):
						_btn_left_finger = idx; _btn_left_panel.modulate = Color(1.32, 1.32, 1.32); return
					if _btn_right_panel.get_global_rect().grow(8.0).has_point(pos):
						_btn_right_finger = idx; _btn_right_panel.modulate = Color(1.32, 1.32, 1.32); return

			if _orbit_finger == -1 and pos.y > 68.0 and not _is_modal_open():
				if _cruise_btn.get_global_rect().grow(6.0).has_point(pos) or _low4l_btn.get_global_rect().grow(6.0).has_point(pos):
					return
				_orbit_finger = idx
		else:
			if idx == _gas_finger: _gas_finger = -1; _touch_gas = 0.0; _gas_panel.modulate = Color.WHITE
			elif idx == _brake_finger: _brake_finger = -1; _touch_brake = 0.0; _brake_panel.modulate = Color.WHITE
			elif idx == _hb_finger: _hb_finger = -1; _hb_panel.modulate = Color.WHITE
			elif idx == _horn_finger: _horn_finger = -1; _horn_panel.modulate = Color.WHITE
			elif idx == _steer_finger: _steer_finger = -1; _touch_steer_val = 0.0
			elif idx == _btn_left_finger: _btn_left_finger = -1; _btn_left_panel.modulate = Color.WHITE
			elif idx == _btn_right_finger: _btn_right_finger = -1; _btn_right_panel.modulate = Color.WHITE
			elif idx == _orbit_finger: _orbit_finger = -1

	elif event is InputEventScreenDrag:
		var idx: int = event.index
		if idx == _steer_finger and steer_mode == 0:
			_update_wheel_from_x(event.position.x)
		elif idx == _orbit_finger:
			emit_signal("orbit_dragged", event.relative.x, event.relative.y)

func _update_wheel_from_x(global_x: float) -> void:
	# Ultra-responsive zero-lag wheel drag: relative to touch-down point with gentle 0.03 deadzone
	var dx := global_x - _wheel_anchor_x
	var raw := clampf(dx / 86.0, -1.0, 1.0)
	if absf(raw) < 0.03:
		_touch_steer_val = 0.0
	else:
		var adj := (absf(raw) - 0.03) / 0.97
		_touch_steer_val = signf(raw) * pow(adj, 1.18)

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0 and _toast_panel:
			_toast_panel.visible = false

	var kb_gas := 1.0 if (Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)) else 0.0
	var kb_brake := 1.0 if (Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) else 0.0
	var kb_left := 1.0 if (Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)) else 0.0
	var kb_right := 1.0 if (Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) else 0.0
	var kb_hb := Input.is_key_pressed(KEY_SPACE)
	var kb_horn := Input.is_key_pressed(KEY_H)

	# Crisp, responsive press buttons (no sluggishness, instant smooth release!)
	var btn_target := 0.0
	if _btn_left_finger != -1 or kb_left > 0.5: btn_target -= 1.0
	if _btn_right_finger != -1 or kb_right > 0.5: btn_target += 1.0

	if absf(btn_target) > 0.1:
		_btn_steer_ramp = move_toward(_btn_steer_ramp, btn_target, delta * 3.8)
	else:
		_btn_steer_ramp = move_toward(_btn_steer_ramp, 0.0, delta * 9.5)
	var eased_btn := signf(_btn_steer_ramp) * pow(absf(_btn_steer_ramp), 1.35)

	if _steer_finger != -1 and steer_mode == 0:
		steer_output = lerpf(steer_output, _touch_steer_val, 1.0 - exp(-26.0 * delta))
	elif absf(eased_btn) > 0.01:
		steer_output = eased_btn
	else:
		# Silky spring auto-center when finger lifts off the wheel!
		steer_output = lerpf(steer_output, 0.0, 1.0 - exp(-12.5 * delta))
		if absf(steer_output) < 0.004:
			steer_output = 0.0

	throttle_output = maxf(_touch_gas, kb_gas)
	brake_output = maxf(_touch_brake, kb_brake)
	handbrake_output = (_hb_finger != -1) or kb_hb
	horn_output = (_horn_finger != -1) or kb_horn

	if _wheel_ctrl and _wheel_ctrl.visible:
		_wheel_ctrl.set_wheel_norm(steer_output, _steer_finger != -1)
