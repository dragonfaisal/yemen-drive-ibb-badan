class_name HudController
extends CanvasLayer

## Clean, Zero-Overlap Scenic-First Arabic Mobile HUD for Yemen Drive v2.0
## - Live Telemetry (Speed, Gear D1-D6/4L/R/H, RPM Bar, Altitude, Current Village, Distance to Dalal)
## - Live GPS Mini-Map Radar + 1-Tap Fast Travel Modal (إب / نقيل بعدان / حيسان / شلال الضوج / شوط الفرس / دلال)
## - 6-Car Yemeni Garage Modal (شاص 79 / حبة وربع / لاندكروزر صالون / هايلوكس / باص هايس / كورولا)
## - True Multi-Touch: Slider / Buttons / Phone Tilt (Gyro), Gas, Brake, 4L, Cruise, Handbrake (جلنط), Horn (بوري)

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

var steer_mode: int = 0 # 0 = مقود سحب دائري (الافتراضي — مثل مدين), 1 = أزرار ◀ ▶, 2 = سلايدر, 3 = ميلان الهاتف
var zen_mode: bool = false

# Independent multi-touch finger indices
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
var _gyro_steer: float = 0.0
var _toast_timer: float = 0.0

var minimap: MinimapControl

var _hud_root: Control
var _speed_lbl: Label
var _gear_lbl: Label
var _abs_lbl: Label
var _rpm_fill: ColorRect
var _health_fill: ColorRect
var _health_lbl: Label
var _zone_lbl: Label
var _alt_dist_lbl: Label
var _car_name_lbl: Label
var _perf_lbl: Label
var _toast_panel: PanelContainer
var _toast_lbl: Label

var _cam_btn: Button
var _top_time_btn: Button
var _weather_btn: Button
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
var _lights_btn: Button
var _music_btn: Button
var _sfx_btn: Button
var _haptics_btn: Button
var _zen_restore_btn: Button

var _wheel_ctrl: SteeringWheelControl
var _steer_pad: Panel
var _steer_thumb: Panel
var _btn_left_panel: Panel
var _btn_right_panel: Panel
var _gas_panel: Panel
var _brake_panel: Panel
var _hb_panel: Panel
var _horn_panel: Panel

func _ready() -> void:
	_build_ui()

func _make_glass(bg: Color, radius: int = 16, border: Color = Color(1, 1, 1, 0.24)) -> StyleBoxFlat:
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
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _style_btn(btn: Button, bg: Color = Color(0.06, 0.09, 0.13, 0.74), font_sz: int = 16) -> void:
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	btn.add_theme_stylebox_override("normal", _make_glass(bg, 14))
	btn.add_theme_stylebox_override("hover", _make_glass(bg.lightened(0.14), 14))
	btn.add_theme_stylebox_override("pressed", _make_glass(Color(0.15, 0.56, 0.36, 0.90), 14))
	btn.focus_mode = Control.FOCUS_NONE

func _build_ui() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	# 1. Top-Left Telemetry Card (Speed + Gear + ABS + RPM + Vehicle Integrity + Zone + Altitude/Distance)
	var telem := PanelContainer.new()
	telem.position = Vector2(18, 16)
	telem.add_theme_stylebox_override("panel", _make_glass(Color(0.05, 0.08, 0.12, 0.74), 18))
	telem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(telem)

	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 3)
	telem.add_child(tv)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	tv.add_child(row1)

	_speed_lbl = Label.new()
	_speed_lbl.text = "0 كم/س"
	_speed_lbl.add_theme_font_size_override("font_size", 28)
	_speed_lbl.add_theme_color_override("font_color", Color(1.0, 0.99, 0.94))
	row1.add_child(_speed_lbl)

	_gear_lbl = Label.new()
	_gear_lbl.text = "D1"
	_gear_lbl.add_theme_font_size_override("font_size", 24)
	_gear_lbl.add_theme_color_override("font_color", Color(0.32, 0.94, 0.62))
	row1.add_child(_gear_lbl)

	_abs_lbl = Label.new()
	_abs_lbl.text = "ABS"
	_abs_lbl.add_theme_font_size_override("font_size", 14)
	_abs_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.18))
	_abs_lbl.visible = false
	row1.add_child(_abs_lbl)

	# Smooth RPM Tachometer Bar
	var rpm_bg := ColorRect.new()
	rpm_bg.custom_minimum_size = Vector2(218, 6)
	rpm_bg.color = Color(1, 1, 1, 0.16)
	tv.add_child(rpm_bg)

	_rpm_fill = ColorRect.new()
	_rpm_fill.size = Vector2(36, 6)
	_rpm_fill.color = Color(0.26, 0.88, 0.56)
	rpm_bg.add_child(_rpm_fill)

	# Compact Vehicle Integrity Bar (سلامة المركبة)
	var h_row := HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 6)
	tv.add_child(h_row)

	_health_lbl = Label.new()
	_health_lbl.text = "سلامة 100%"
	_health_lbl.add_theme_font_size_override("font_size", 12)
	_health_lbl.add_theme_color_override("font_color", Color(0.45, 0.96, 0.66))
	h_row.add_child(_health_lbl)

	var h_bg := ColorRect.new()
	h_bg.custom_minimum_size = Vector2(138, 6)
	h_bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h_bg.color = Color(1, 1, 1, 0.16)
	h_row.add_child(h_bg)

	_health_fill = ColorRect.new()
	_health_fill.size = Vector2(138, 6)
	_health_fill.color = Color(0.26, 0.90, 0.52)
	h_bg.add_child(_health_fill)

	_zone_lbl = Label.new()
	_zone_lbl.text = "1. مثلث المواصلات (بداية المسار)"
	_zone_lbl.add_theme_font_size_override("font_size", 15)
	_zone_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.42))
	tv.add_child(_zone_lbl)

	_alt_dist_lbl = Label.new()
	_alt_dist_lbl.text = "1,903 م  •  1.6 كم ← نهاية المقطع"
	_alt_dist_lbl.add_theme_font_size_override("font_size", 14)
	_alt_dist_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 0.98))
	tv.add_child(_alt_dist_lbl)

	# Live GPS Mini-Map cleanly below telemetry card (zero overlap!)
	minimap = MinimapControl.new()
	minimap.position = Vector2(18, 188)
	minimap.size = Vector2(168, 92)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(minimap)

	# Top-Center Active Car & Open-World Route Badge
	_car_name_lbl = Label.new()
	_car_name_lbl.text = "تويوتا شاص 79 • مثلث المواصلات ← المجد ← تاج إب ← شلال إب ← النقيل ← الميدان"
	_car_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_car_name_lbl.anchor_left = 0.5
	_car_name_lbl.anchor_right = 0.5
	_car_name_lbl.offset_left = -310
	_car_name_lbl.offset_right = 310
	_car_name_lbl.offset_top = 12
	_car_name_lbl.offset_bottom = 40
	_car_name_lbl.add_theme_font_size_override("font_size", 14)
	_car_name_lbl.add_theme_color_override("font_color", Color(1.0, 0.99, 0.96, 0.95))
	_car_name_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.72))
	_car_name_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_car_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_car_name_lbl)

	# Permanent visible OSM + Overture + GlobalBuildingAtlas attribution
	var osm_lbl := Label.new()
	osm_lbl.text = "بيانات الخريطة © OpenStreetMap (ODbL) • Overture Maps • GlobalBuildingAtlas"
	osm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	osm_lbl.anchor_left = 0.5
	osm_lbl.anchor_right = 0.5
	osm_lbl.offset_left = -260
	osm_lbl.offset_right = 260
	osm_lbl.offset_top = 36
	osm_lbl.offset_bottom = 54
	osm_lbl.add_theme_font_size_override("font_size", 11)
	osm_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 0.98, 0.72))
	osm_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.80))
	osm_lbl.add_theme_constant_override("shadow_offset_y", 1)
	osm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(osm_lbl)

	# Celebratory Fuel Checkpoint & Event Toast Banner (top-center below perf bar)
	_toast_panel = PanelContainer.new()
	_toast_panel.anchor_left = 0.5; _toast_panel.anchor_right = 0.5
	_toast_panel.offset_left = -240; _toast_panel.offset_right = 240
	_toast_panel.offset_top = 86; _toast_panel.offset_bottom = 126
	_toast_panel.add_theme_stylebox_override("panel", _make_glass(Color(0.06, 0.34, 0.20, 0.92), 16, Color(0.98, 0.84, 0.32, 0.85)))
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_toast_panel)

	_toast_lbl = Label.new()
	_toast_lbl.text = ""
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 15)
	_toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.98, 0.88))
	_toast_panel.add_child(_toast_lbl)

	# 2. Top-Right Action Bar (Garage, Fast Travel, Camera, Time, Weather, Settings ☰)
	var top_right := HBoxContainer.new()
	top_right.anchor_left = 1.0
	top_right.anchor_right = 1.0
	top_right.offset_left = -580
	top_right.offset_right = -16
	top_right.offset_top = 14
	top_right.offset_bottom = 58
	top_right.alignment = BoxContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("separation", 6)
	_hud_root.add_child(top_right)

	var garage_btn := Button.new()
	garage_btn.text = "الجراج"
	_style_btn(garage_btn, Color(0.58, 0.34, 0.08, 0.84), 15)
	garage_btn.pressed.connect(func():
		_travel_modal.visible = false
		_drawer_panel.visible = false
		_garage_modal.visible = not _garage_modal.visible
	)
	top_right.add_child(garage_btn)

	var map_btn := Button.new()
	map_btn.text = "المحطات"
	_style_btn(map_btn, Color(0.10, 0.36, 0.24, 0.84), 15)
	map_btn.pressed.connect(func():
		_garage_modal.visible = false
		_drawer_panel.visible = false
		_travel_modal.visible = not _travel_modal.visible
	)
	top_right.add_child(map_btn)

	_cam_btn = Button.new()
	_cam_btn.text = "كاميرا"
	_style_btn(_cam_btn, Color(0.06, 0.09, 0.13, 0.74), 15)
	_cam_btn.pressed.connect(func(): emit_signal("camera_cycled"))
	top_right.add_child(_cam_btn)

	_top_time_btn = Button.new()
	_top_time_btn.text = "صباح إب"
	_style_btn(_top_time_btn, Color(0.24, 0.18, 0.34, 0.78), 14)
	_top_time_btn.pressed.connect(func(): emit_signal("time_cycled"))
	top_right.add_child(_top_time_btn)

	_weather_btn = Button.new()
	_weather_btn.text = "صافي"
	_style_btn(_weather_btn, Color(0.08, 0.20, 0.28, 0.78), 14)
	_weather_btn.pressed.connect(func(): emit_signal("weather_cycled"))
	top_right.add_child(_weather_btn)

	var menu_btn := Button.new()
	menu_btn.text = "☰"
	_style_btn(menu_btn, Color(0.06, 0.09, 0.13, 0.80), 19)
	menu_btn.pressed.connect(func():
		_garage_modal.visible = false
		_travel_modal.visible = false
		_drawer_panel.visible = not _drawer_panel.visible
	)
	top_right.add_child(menu_btn)

	_build_settings_drawer()
	_build_garage_modal()
	_build_travel_modal()

	# 3. Bottom-Left Steering: NEW DEFAULT Madyan-Style Draggable Circular Steering Wheel!
	_wheel_ctrl = SteeringWheelControl.new()
	_wheel_ctrl.name = "DraggableSteeringWheel"
	_wheel_ctrl.anchor_top = 1.0
	_wheel_ctrl.anchor_bottom = 1.0
	_wheel_ctrl.offset_left = 34
	_wheel_ctrl.offset_right = 204
	_wheel_ctrl.offset_top = -196
	_wheel_ctrl.offset_bottom = -26
	_wheel_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wheel_ctrl.visible = true
	_hud_root.add_child(_wheel_ctrl)

	# Alternative Slider Pad (steer_mode == 2)
	_steer_pad = Panel.new()
	_steer_pad.anchor_top = 1.0
	_steer_pad.anchor_bottom = 1.0
	_steer_pad.offset_left = 24
	_steer_pad.offset_right = 324
	_steer_pad.offset_top = -128
	_steer_pad.offset_bottom = -28
	_steer_pad.add_theme_stylebox_override("panel", _make_glass(Color(0.05, 0.08, 0.12, 0.56), 28))
	_steer_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steer_pad.visible = false
	_hud_root.add_child(_steer_pad)

	var track := ColorRect.new()
	track.position = Vector2(34, 47)
	track.size = Vector2(232, 6)
	track.color = Color(1, 1, 1, 0.24)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steer_pad.add_child(track)

	var center_tick := ColorRect.new()
	center_tick.position = Vector2(148, 34)
	center_tick.size = Vector2(4, 32)
	center_tick.color = Color(1, 1, 1, 0.52)
	center_tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steer_pad.add_child(center_tick)

	_steer_thumb = Panel.new()
	_steer_thumb.size = Vector2(68, 68)
	_steer_thumb.position = Vector2(116, 16)
	_steer_thumb.add_theme_stylebox_override("panel", _make_glass(Color(0.20, 0.78, 0.50, 0.90), 34, Color(1, 1, 1, 0.85)))
	_steer_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steer_pad.add_child(_steer_thumb)

	# Alternative Press-Button Steering (◀ ▶, steer_mode == 1)
	_btn_left_panel = _make_touch_pad("◀", Vector2(24, -148), Vector2(148, -30), Color(0.06, 0.10, 0.15, 0.78), false, 34)
	_btn_right_panel = _make_touch_pad("▶", Vector2(208, -148), Vector2(332, -30), Color(0.06, 0.10, 0.15, 0.78), false, 34)
	_btn_left_panel.visible = false
	_btn_right_panel.visible = false

	# 4. Bottom-Right Clean Zero-Overlap Driving Strip + Pedals (wide 34px Brake/Gas gap!)
	# Upper auxiliary strip (well above pedals with clean 24px gap!)
	_cruise_btn = Button.new()
	_cruise_btn.text = "مثبت"
	_cruise_btn.anchor_left = 1.0; _cruise_btn.anchor_right = 1.0; _cruise_btn.anchor_top = 1.0; _cruise_btn.anchor_bottom = 1.0
	_cruise_btn.offset_left = -326; _cruise_btn.offset_right = -244; _cruise_btn.offset_top = -238; _cruise_btn.offset_bottom = -190
	_style_btn(_cruise_btn, Color(0.06, 0.10, 0.15, 0.76), 15)
	_cruise_btn.pressed.connect(func(): emit_signal("cruise_toggled"))
	_hud_root.add_child(_cruise_btn)

	_low4l_btn = Button.new()
	_low4l_btn.text = "4L"
	_low4l_btn.anchor_left = 1.0; _low4l_btn.anchor_right = 1.0; _low4l_btn.anchor_top = 1.0; _low4l_btn.anchor_bottom = 1.0
	_low4l_btn.offset_left = -232; _low4l_btn.offset_right = -170; _low4l_btn.offset_top = -238; _low4l_btn.offset_bottom = -190
	_style_btn(_low4l_btn, Color(0.06, 0.10, 0.15, 0.76), 16)
	_low4l_btn.pressed.connect(func(): emit_signal("low_range_toggled"))
	_hud_root.add_child(_low4l_btn)

	_horn_panel = _make_touch_pad("بوري", Vector2(-156, -238), Vector2(-94, -190), Color(0.32, 0.24, 0.08, 0.78), true, 15)
	_hb_panel = _make_touch_pad("جلنط", Vector2(-84, -238), Vector2(-24, -190), Color(0.46, 0.14, 0.14, 0.78), true, 15)

	# Large ergonomic Gas & Brake Pedals with clear 34px separation
	_brake_panel = _make_touch_pad("فرامل\nR", Vector2(-326, -166), Vector2(-190, -30), Color(0.60, 0.14, 0.14, 0.76), true, 22)
	_gas_panel = _make_touch_pad("بنزين\n▲", Vector2(-156, -166), Vector2(-24, -30), Color(0.10, 0.52, 0.28, 0.80), true, 22)

	# Subtle Zen Restore Button
	_zen_restore_btn = Button.new()
	_zen_restore_btn.text = "إظهار الواجهة"
	_zen_restore_btn.anchor_left = 1.0; _zen_restore_btn.anchor_right = 1.0
	_zen_restore_btn.offset_left = -156; _zen_restore_btn.offset_right = -18; _zen_restore_btn.offset_top = 16; _zen_restore_btn.offset_bottom = 58
	_style_btn(_zen_restore_btn, Color(0.05, 0.08, 0.12, 0.52), 15)
	_zen_restore_btn.visible = false
	_zen_restore_btn.pressed.connect(_toggle_zen_mode)
	add_child(_zen_restore_btn)

func _build_settings_drawer() -> void:
	_drawer_panel = PanelContainer.new()
	_drawer_panel.anchor_left = 1.0; _drawer_panel.anchor_right = 1.0
	_drawer_panel.offset_left = -290; _drawer_panel.offset_right = -18; _drawer_panel.offset_top = 70; _drawer_panel.offset_bottom = 490
	_drawer_panel.visible = false
	_drawer_panel.add_theme_stylebox_override("panel", _make_glass(Color(0.05, 0.08, 0.12, 0.92), 16))
	_hud_root.add_child(_drawer_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_drawer_panel.add_child(scroll)

	var dv := VBoxContainer.new()
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 6)
	scroll.add_child(dv)

	_time_btn = Button.new()
	_time_btn.text = "الوقت: صباح إب"
	_style_btn(_time_btn, Color(0.16, 0.24, 0.36, 0.85), 14)
	_time_btn.pressed.connect(func(): emit_signal("time_cycled"))
	dv.add_child(_time_btn)

	_steer_mode_btn = Button.new()
	_steer_mode_btn.text = "التوجيه: مقود سحب دائري"
	_style_btn(_steer_mode_btn, Color(0.12, 0.18, 0.24, 0.85), 14)
	_steer_mode_btn.pressed.connect(_on_cycle_steer_mode)
	dv.add_child(_steer_mode_btn)

	_steer_sens_btn = Button.new()
	_steer_sens_btn.text = "حساسية التوجيه: متوازن"
	_style_btn(_steer_sens_btn, Color(0.12, 0.18, 0.24, 0.85), 14)
	_steer_sens_btn.pressed.connect(func(): emit_signal("steer_sens_cycled"))
	dv.add_child(_steer_sens_btn)

	# Adjustable Free Driver Camera Section (كاميرا سائق حرة قابلة للضبط)
	var cam_hdr := Label.new()
	cam_hdr.text = "— ضبط كاميرا السائق الحرة —"
	cam_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cam_hdr.add_theme_font_size_override("font_size", 13)
	cam_hdr.add_theme_color_override("font_color", Color(0.98, 0.86, 0.42))
	dv.add_child(cam_hdr)

	var seat_row := HBoxContainer.new()
	seat_row.add_theme_constant_override("separation", 4)
	dv.add_child(seat_row)

	var up_b := Button.new(); up_b.text = "مقعد ▲"; up_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(up_b, Color(0.12, 0.22, 0.30, 0.88), 13)
	up_b.pressed.connect(func(): emit_signal("seat_height_changed", 0.04))
	seat_row.add_child(up_b)

	var dn_b := Button.new(); dn_b.text = "مقعد ▼"; dn_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(dn_b, Color(0.12, 0.22, 0.30, 0.88), 13)
	dn_b.pressed.connect(func(): emit_signal("seat_height_changed", -0.04))
	seat_row.add_child(dn_b)

	var fwd_b := Button.new(); fwd_b.text = "أمام"; fwd_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(fwd_b, Color(0.12, 0.22, 0.30, 0.88), 13)
	fwd_b.pressed.connect(func(): emit_signal("seat_depth_changed", 0.05))
	seat_row.add_child(fwd_b)

	var bck_b := Button.new(); bck_b.text = "خلف"; bck_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(bck_b, Color(0.12, 0.22, 0.30, 0.88), 13)
	bck_b.pressed.connect(func(): emit_signal("seat_depth_changed", -0.05))
	seat_row.add_child(bck_b)

	var cam_row2 := HBoxContainer.new()
	cam_row2.add_theme_constant_override("separation", 4)
	dv.add_child(cam_row2)

	_fov_btn = Button.new(); _fov_btn.text = "زاوية 74°"; _fov_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(_fov_btn, Color(0.14, 0.24, 0.34, 0.88), 13)
	_fov_btn.pressed.connect(func(): emit_signal("fov_cycled"))
	cam_row2.add_child(_fov_btn)

	_cam_free_btn = Button.new(); _cam_free_btn.text = "عودة: تلقائي"; _cam_free_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(_cam_free_btn, Color(0.14, 0.28, 0.24, 0.88), 13)
	_cam_free_btn.pressed.connect(func(): emit_signal("cam_free_toggled"))
	cam_row2.add_child(_cam_free_btn)

	var rec_b := Button.new(); rec_b.text = "توسيط"
	_style_btn(rec_b, Color(0.24, 0.20, 0.14, 0.88), 13)
	rec_b.pressed.connect(func(): emit_signal("cam_recentered"))
	cam_row2.add_child(rec_b)

	_lights_btn = Button.new()
	_lights_btn.text = "الأضواء: إيقاف"
	_style_btn(_lights_btn, Color(0.12, 0.18, 0.24, 0.85), 14)
	_lights_btn.pressed.connect(func(): emit_signal("headlights_toggled"))
	dv.add_child(_lights_btn)

	_music_btn = Button.new()
	_music_btn.text = "الموسيقى: محذوفة (خفة)"
	_music_btn.visible = false
	dv.add_child(_music_btn)

	_sfx_btn = Button.new()
	_sfx_btn.text = "الأصوات: تشغيل"
	_style_btn(_sfx_btn, Color(0.10, 0.28, 0.20, 0.85), 14)
	_sfx_btn.pressed.connect(func(): emit_signal("sfx_toggled"))
	dv.add_child(_sfx_btn)

	_haptics_btn = Button.new()
	_haptics_btn.text = "اهتزاز اللمس: تشغيل"
	_style_btn(_haptics_btn, Color(0.10, 0.28, 0.20, 0.85), 14)
	_haptics_btn.pressed.connect(func(): emit_signal("haptics_toggled"))
	dv.add_child(_haptics_btn)

	var rep_btn := Button.new()
	rep_btn.text = "إصلاح السيارة (100%)"
	_style_btn(rep_btn, Color(0.12, 0.36, 0.22, 0.90), 14)
	rep_btn.pressed.connect(func():
		_drawer_panel.visible = false
		emit_signal("repair_requested")
	)
	dv.add_child(rep_btn)

	var reset_btn := Button.new()
	reset_btn.text = "إعادة السيارة للطريق"
	_style_btn(reset_btn, Color(0.38, 0.24, 0.08, 0.88), 14)
	reset_btn.pressed.connect(func():
		_drawer_panel.visible = false
		emit_signal("reset_requested")
	)
	dv.add_child(reset_btn)

	var perf_btn := Button.new()
	perf_btn.text = "مراقب الأداء: تشغيل"
	_style_btn(perf_btn, Color(0.14, 0.22, 0.28, 0.88), 14)
	perf_btn.pressed.connect(func():
		if _perf_lbl:
			_perf_lbl.visible = not _perf_lbl.visible
			perf_btn.text = "مراقب الأداء: تشغيل" if _perf_lbl.visible else "مراقب الأداء: إيقاف"
	)
	dv.add_child(perf_btn)

	var zen_btn := Button.new()
	zen_btn.text = "وضع التصوير (إخفاء الواجهة)"
	_style_btn(zen_btn, Color(0.16, 0.16, 0.24, 0.88), 14)
	zen_btn.pressed.connect(_toggle_zen_mode)
	dv.add_child(zen_btn)

	# Live On-Device Performance Diagnostics Badge (VISIBLE BY DEFAULT for direct S22 Ultra verification!)
	_perf_lbl = Label.new()
	_perf_lbl.text = "FPS: -- | Frame: --ms (P95 --) | DC: -- | Cells: -- | Jolt: -- | RAM: -- MB"
	_perf_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_perf_lbl.anchor_left = 0.5; _perf_lbl.anchor_right = 0.5
	_perf_lbl.offset_left = -380; _perf_lbl.offset_right = 380
	_perf_lbl.offset_top = 56; _perf_lbl.offset_bottom = 80
	_perf_lbl.add_theme_font_size_override("font_size", 13)
	_perf_lbl.add_theme_color_override("font_color", Color(0.45, 0.98, 0.70))
	_perf_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.92))
	_perf_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_perf_lbl.visible = true
	_perf_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_perf_lbl)

func _build_garage_modal() -> void:
	_garage_modal = PanelContainer.new()
	_garage_modal.anchor_left = 0.5; _garage_modal.anchor_right = 0.5
	_garage_modal.anchor_top = 0.5; _garage_modal.anchor_bottom = 0.5
	_garage_modal.offset_left = -240; _garage_modal.offset_right = 240
	_garage_modal.offset_top = -205; _garage_modal.offset_bottom = 205
	_garage_modal.visible = false
	_garage_modal.add_theme_stylebox_override("panel", _make_glass(Color(0.05, 0.08, 0.12, 0.94), 20, Color(0.95, 0.78, 0.28, 0.55)))
	_hud_root.add_child(_garage_modal)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_garage_modal.add_child(v)

	var title := Label.new()
	title.text = "جراج أشهر سيارات اليمن — اختر سيارتك"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.42))
	v.add_child(title)

	var specs := YemenGarage.get_specs()
	for i in range(specs.size()):
		var sp := specs[i]
		var idx := i
		var b := Button.new()
		b.text = "%s  —  %s" % [str(sp["name"]), str(sp["subtitle"])]
		_style_btn(b, Color(0.10, 0.16, 0.22, 0.88), 15)
		b.pressed.connect(func():
			_garage_modal.visible = false
			emit_signal("vehicle_selected", idx)
		)
		v.add_child(b)

	var close_b := Button.new()
	close_b.text = "إغلاق"
	_style_btn(close_b, Color(0.40, 0.14, 0.14, 0.88), 15)
	close_b.pressed.connect(func(): _garage_modal.visible = false)
	v.add_child(close_b)

func _build_travel_modal() -> void:
	_travel_modal = PanelContainer.new()
	_travel_modal.anchor_left = 0.5; _travel_modal.anchor_right = 0.5
	_travel_modal.anchor_top = 0.5; _travel_modal.anchor_bottom = 0.5
	_travel_modal.offset_left = -240; _travel_modal.offset_right = 240
	_travel_modal.offset_top = -225; _travel_modal.offset_bottom = 225
	_travel_modal.visible = false
	_travel_modal.add_theme_stylebox_override("panel", _make_glass(Color(0.05, 0.08, 0.12, 0.94), 20, Color(0.28, 0.90, 0.58, 0.55)))
	_hud_root.add_child(_travel_modal)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_travel_modal.add_child(v)

	var title := Label.new()
	title.text = "محطات الطريق الحقيقية (انتقال سريع)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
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
		_style_btn(b, Color(0.10, 0.22, 0.18, 0.88), 14)
		b.pressed.connect(func():
			_travel_modal.visible = false
			emit_signal("landmark_selected", lm_id)
		)
		v.add_child(b)

	var close_b := Button.new()
	close_b.text = "إغلاق"
	_style_btn(close_b, Color(0.40, 0.14, 0.14, 0.88), 15)
	close_b.pressed.connect(func(): _travel_modal.visible = false)
	v.add_child(close_b)

func _make_touch_pad(title: String, tl: Vector2, br: Vector2, bg: Color, anchor_right_side: bool, font_sz: int = 20) -> Panel:
	var p := Panel.new()
	if anchor_right_side:
		p.anchor_left = 1.0
		p.anchor_right = 1.0
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = tl.x; p.offset_top = tl.y
	p.offset_right = br.x; p.offset_bottom = br.y
	p.add_theme_stylebox_override("panel", _make_glass(bg, 18))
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
	steer_mode = (steer_mode + 1) % 4
	if _wheel_ctrl: _wheel_ctrl.visible = (steer_mode == 0)
	_btn_left_panel.visible = (steer_mode == 1)
	_btn_right_panel.visible = (steer_mode == 1)
	_steer_pad.visible = (steer_mode == 2)
	match steer_mode:
		0:
			_steer_mode_btn.text = "التوجيه: مقود سحب دائري"
			show_toast("اسحب المقود للّف واتركه ليرجع للوسط تلقائياً")
		1:
			_steer_mode_btn.text = "التوجيه: أزرار ◀ ▶"
			show_toast("تم تفعيل التوجيه بالأزرار الناعمة ◀ ▶")
		2:
			_steer_mode_btn.text = "التوجيه: سلايدر ناعم"
			show_toast("تم تفعيل شريط التوجيه التناظري")
		_:
			_steer_mode_btn.text = "التوجيه: ميلان الهاتف"
			show_toast("تم تفعيل التوجيه بميلان الهاتف (جيروسكوب)")
	_steer_finger = -1; _btn_left_finger = -1; _btn_right_finger = -1
	_touch_steer_val = 0.0

func show_toast(msg: String, duration: float = 3.8) -> void:
	if _toast_lbl and _toast_panel:
		_toast_lbl.text = msg
		_toast_panel.visible = true
		_toast_timer = duration

func _toggle_zen_mode() -> void:
	zen_mode = not zen_mode
	_hud_root.visible = not zen_mode
	_drawer_panel.visible = false
	_garage_modal.visible = false
	_travel_modal.visible = false
	_zen_restore_btn.visible = zen_mode

func set_car_title(car_name: String) -> void:
	if _car_name_lbl:
		_car_name_lbl.text = car_name + "  •  مثلث المواصلات ← المجد ← تاج إب ← شلال إب ← النقيل ← الميدان"

func set_camera_label(txt: String) -> void:
	if _cam_btn: _cam_btn.text = txt

func set_weather_label(txt: String) -> void:
	if _weather_btn: _weather_btn.text = txt

func set_time_label(txt: String) -> void:
	if _time_btn: _time_btn.text = "الوقت: " + txt
	if _top_time_btn: _top_time_btn.text = txt

func set_cruise_active(active: bool, target_kmh: float) -> void:
	if _cruise_btn:
		_cruise_btn.text = ("%d" % int(round(target_kmh))) if active else "مثبت"
		var col := Color(0.14, 0.58, 0.34, 0.90) if active else Color(0.06, 0.10, 0.15, 0.76)
		_style_btn(_cruise_btn, col, 15)

func set_low_range_active(active: bool) -> void:
	if _low4l_btn:
		var col := Color(0.76, 0.42, 0.08, 0.92) if active else Color(0.06, 0.10, 0.15, 0.76)
		_style_btn(_low4l_btn, col, 16)

func set_lights_state(on: bool) -> void:
	if _lights_btn: _lights_btn.text = "الأضواء: تشغيل" if on else "الأضواء: إيقاف"

func set_music_state(on: bool) -> void:
	if _music_btn: _music_btn.text = "الموسيقى: تشغيل" if on else "الموسيقى: إيقاف"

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
	if _speed_lbl: _speed_lbl.text = "%d كم/س" % int(round(speed_kmh))
	if _gear_lbl: _gear_lbl.text = gear
	if _abs_lbl: _abs_lbl.visible = abs_on
	if _rpm_fill:
		_rpm_fill.size.x = clampf(rpm_norm, 0.06, 1.0) * 218.0
		_rpm_fill.color = Color(0.94, 0.28, 0.22) if rpm_norm > 0.84 else Color(0.26, 0.88, 0.56)
	if _health_fill and _health_lbl:
		var hp := clampf(health_pct, 0.0, 100.0)
		_health_lbl.text = "سلامة %d%%" % int(round(hp))
		_health_fill.size.x = maxf(4.0, (hp / 100.0) * 138.0)
		var hcol := Color(0.26, 0.90, 0.52) if hp >= 65.0 else (Color(0.98, 0.72, 0.16) if hp >= 35.0 else Color(0.96, 0.24, 0.20))
		_health_fill.color = hcol
		_health_lbl.add_theme_color_override("font_color", hcol)
	if _zone_lbl: _zone_lbl.text = zone_name
	if _alt_dist_lbl:
		var dist_txt := "وصلت الميدان — جبل بعدان ★" if remain_km <= 0.15 else ("%.2f كم ← الميدان" % remain_km)
		_alt_dist_lbl.text = "%d م  •  %s" % [int(round(altitude_m)), dist_txt]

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
		if event.pressed:
			if not zen_mode and not _is_modal_open():
				if _gas_panel.get_global_rect().grow(4.0).has_point(pos):
					_gas_finger = idx; _touch_gas = 1.0; _gas_panel.modulate = Color(1.25, 1.25, 1.25); return
				if _brake_panel.get_global_rect().grow(4.0).has_point(pos):
					_brake_finger = idx; _touch_brake = 1.0; _brake_panel.modulate = Color(1.25, 1.25, 1.25); return
				if _hb_panel.get_global_rect().grow(4.0).has_point(pos):
					_hb_finger = idx; _hb_panel.modulate = Color(1.3, 1.3, 1.3); return
				if _horn_panel.get_global_rect().grow(4.0).has_point(pos):
					_horn_finger = idx; _horn_panel.modulate = Color(1.3, 1.3, 1.3); return
				if steer_mode == 0 and _wheel_ctrl and _wheel_ctrl.get_global_rect().grow(22.0).has_point(pos):
					_steer_finger = idx
					_wheel_anchor_x = pos.x
					_touch_steer_val = 0.0
					return
				if steer_mode == 2 and _steer_pad.get_global_rect().grow(10.0).has_point(pos):
					_steer_finger = idx; _update_slider_from_x(pos.x); return
				if steer_mode == 1:
					if _btn_left_panel.get_global_rect().grow(4.0).has_point(pos):
						_btn_left_finger = idx; _btn_left_panel.modulate = Color(1.3, 1.3, 1.3); return
					if _btn_right_panel.get_global_rect().grow(4.0).has_point(pos):
						_btn_right_finger = idx; _btn_right_panel.modulate = Color(1.3, 1.3, 1.3); return

			if _orbit_finger == -1 and pos.y > 72.0 and not _is_modal_open():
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
		if idx == _steer_finger:
			if steer_mode == 0:
				_update_wheel_from_x(event.position.x)
			else:
				_update_slider_from_x(event.position.x)
		elif idx == _orbit_finger:
			emit_signal("orbit_dragged", event.relative.x, event.relative.y)

func _update_wheel_from_x(global_x: float) -> void:
	# Smooth Madyan-style drag steering: relative to touch-down point so there is ZERO sudden jerk on touch!
	var dx := global_x - _wheel_anchor_x
	var raw := clampf(dx / 92.0, -1.0, 1.0)
	if absf(raw) < 0.04:
		_touch_steer_val = 0.0
	else:
		var adj := (absf(raw) - 0.04) / 0.96
		_touch_steer_val = signf(raw) * pow(adj, 1.28)

func _update_slider_from_x(global_x: float) -> void:
	var rect := _steer_pad.get_global_rect()
	var center_x := rect.position.x + rect.size.x * 0.5
	var half_w := maxf(24.0, rect.size.x * 0.42)
	var raw := clampf((global_x - center_x) / half_w, -1.0, 1.0)
	_touch_steer_val = signf(raw) * pow(absf(raw), 1.35)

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

	var btn_target := 0.0
	if _btn_left_finger != -1 or kb_left > 0.5: btn_target -= 1.0
	if _btn_right_finger != -1 or kb_right > 0.5: btn_target += 1.0

	if absf(btn_target) > 0.1:
		_btn_steer_ramp = move_toward(_btn_steer_ramp, btn_target, delta * 2.0)
	else:
		_btn_steer_ramp = move_toward(_btn_steer_ramp, 0.0, delta * 5.6)
	var eased_btn := signf(_btn_steer_ramp) * pow(absf(_btn_steer_ramp), 1.85)

	if steer_mode == 3:
		var acc := Input.get_accelerometer()
		var raw_tilt := clampf(acc.x / 5.5, -1.0, 1.0)
		if absf(raw_tilt) < 0.08:
			raw_tilt = 0.0
		_gyro_steer = lerpf(_gyro_steer, raw_tilt, 1.0 - exp(-9.0 * delta))
		steer_output = _gyro_steer if absf(eased_btn) < 0.05 else eased_btn
	elif _steer_finger != -1:
		steer_output = lerpf(steer_output, _touch_steer_val, 1.0 - exp(-18.0 * delta))
	elif absf(eased_btn) > 0.01:
		steer_output = eased_btn
	else:
		# Silky auto-center spring when player releases the steering wheel!
		steer_output = lerpf(steer_output, 0.0, 1.0 - exp(-10.5 * delta))
		if absf(steer_output) < 0.004:
			steer_output = 0.0

	throttle_output = maxf(_touch_gas, kb_gas)
	brake_output = maxf(_touch_brake, kb_brake)
	handbrake_output = (_hb_finger != -1) or kb_hb
	horn_output = (_horn_finger != -1) or kb_horn

	if _wheel_ctrl and _wheel_ctrl.visible:
		_wheel_ctrl.set_wheel_norm(steer_output, _steer_finger != -1)

	if _steer_thumb and _steer_pad:
		var pad_w := _steer_pad.size.x
		var target_x := pad_w * 0.5 - _steer_thumb.size.x * 0.5 + steer_output * (pad_w * 0.36)
		_steer_thumb.position.x = lerpf(_steer_thumb.position.x, target_x, 1.0 - exp(-16.0 * delta))
