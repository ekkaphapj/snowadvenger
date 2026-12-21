extends Control
class_name MobileControls

var _font_bold: Font
var _joy_touch_id: int = -1
var _look_touch_id: int = -1
var _joy_center: Vector2 = Vector2(205, 710)
var _joy_knob: Vector2 = Vector2(205, 710)
const JOY_RADIUS: float = 132.0

# Driving pedal / steer held states (so multi-touch steering + gas works 100% smoothly!)
var _steer_left_held: bool = false
var _steer_right_held: bool = false
var _gas_held: bool = false
var _rev_held: bool = false

# Walking UI
var _btn_interact: Button
# Dedicated Driving Pedals & Steer Pads (10x easier on phones!)
var _btn_steer_l: Button
var _btn_steer_r: Button
var _btn_gas: Button
var _btn_rev: Button
var _btn_exit_seat: Button

# Large Easy-Tap Top Utility Pills
var _btn_view: Button
var _btn_lowgear: Button
var _btn_heater: Button
var _btn_lights: Button
var _btn_flare: Button

var _all_buttons: Array[Button] = []

func _ready() -> void:
	_font_bold = load("res://assets/fonts/ui_bold.ttf")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_buttons()
	GameState.phase_changed.connect(func(_p): _update_visibility())
	GameState.mobile_controls_toggled.connect(func(_e): _update_visibility())
	_update_visibility()

func _style_btn(bg: Color, border: Color, rad: int = 22) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

func _make_btn(txt: String, col: Color, anchor_preset: int, pos_off: Vector2, sz: Vector2, font_sz: int = 22) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	if _font_bold:
		b.add_theme_font_override("font", _font_bold)
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", Color(0.99, 0.99, 1.0))
	b.add_theme_stylebox_override("normal", _style_btn(col, col.lightened(0.42)))
	b.add_theme_stylebox_override("hover", _style_btn(col.lightened(0.14), Color(1, 1, 1)))
	b.add_theme_stylebox_override("pressed", _style_btn(col.darkened(0.18), Color(1.0, 0.92, 0.42)))

	b.set_anchors_preset(anchor_preset)
	b.offset_left = pos_off.x
	b.offset_top = pos_off.y
	b.offset_right = pos_off.x + sz.x
	b.offset_bottom = pos_off.y + sz.y
	add_child(b)
	_all_buttons.append(b)
	return b

func _build_buttons() -> void:
	# === ON-FOOT BIG PRIMARY ACTION BUTTON (Bottom-Right — HUGE & Easy to Tap!) ===
	_btn_interact = _make_btn("โต้ตอบ\n[E]", Color(0.84, 0.48, 0.10, 0.92), Control.PRESET_BOTTOM_RIGHT, Vector2(-280, -195), Vector2(250, 145), 24)
	_btn_interact.pressed.connect(func(): GameState.touch_interact_pressed.emit())

	# === DEDICATED DRIVING CONTROLS (HUGE Left/Right Steer Pads + Gas/Reverse Pedals!) ===
	_btn_steer_l = _make_btn("<<\nซ้าย", Color(0.14, 0.36, 0.56, 0.88), Control.PRESET_BOTTOM_LEFT, Vector2(26, -195), Vector2(180, 160), 26)
	_btn_steer_l.button_down.connect(func(): _steer_left_held = true)
	_btn_steer_l.button_up.connect(func(): _steer_left_held = false)

	_btn_steer_r = _make_btn(">>\nขวา", Color(0.14, 0.36, 0.56, 0.88), Control.PRESET_BOTTOM_LEFT, Vector2(222, -195), Vector2(180, 160), 26)
	_btn_steer_r.button_down.connect(func(): _steer_right_held = true)
	_btn_steer_r.button_up.connect(func(): _steer_right_held = false)

	_btn_gas = _make_btn("คันเร่ง\nเดินหน้า", Color(0.14, 0.58, 0.34, 0.92), Control.PRESET_BOTTOM_RIGHT, Vector2(-225, -205), Vector2(198, 172), 26)
	_btn_gas.button_down.connect(func(): _gas_held = true)
	_btn_gas.button_up.connect(func(): _gas_held = false)

	_btn_rev = _make_btn("เบรก /\nถอยหลัง", Color(0.76, 0.16, 0.16, 0.90), Control.PRESET_BOTTOM_RIGHT, Vector2(-415, -172), Vector2(174, 138), 22)
	_btn_rev.button_down.connect(func(): _rev_held = true)
	_btn_rev.button_up.connect(func(): _rev_held = false)

	_btn_exit_seat = _make_btn("ลุกเดินในรถ", Color(0.76, 0.44, 0.10, 0.92), Control.PRESET_BOTTOM_RIGHT, Vector2(-225, -292), Vector2(198, 72), 20)
	_btn_exit_seat.pressed.connect(func(): GameState.touch_interact_pressed.emit())

	# === LARGE CLEAN UTILITY PILLS (Right Edge Mid/Top — Huge 20pt text, Zero Miss-Taps!) ===
	_btn_view = _make_btn("1st / 3rd", Color(0.14, 0.42, 0.66, 0.88), Control.PRESET_TOP_RIGHT, Vector2(-162, 18), Vector2(144, 68), 20)
	_btn_view.pressed.connect(func(): GameState.toggle_camera_view())

	_btn_lights = _make_btn("ไฟ / ไฟฉาย", Color(0.24, 0.40, 0.58, 0.86), Control.PRESET_TOP_RIGHT, Vector2(-318, 18), Vector2(146, 68), 19)
	_btn_lights.pressed.connect(func(): GameState.touch_lights_pressed.emit())

	_btn_heater = _make_btn("ฮีตเตอร์", Color(0.66, 0.30, 0.12, 0.86), Control.PRESET_TOP_RIGHT, Vector2(-162, 98), Vector2(144, 64), 19)
	_btn_heater.pressed.connect(func(): GameState.cycle_heater())

	_btn_lowgear = _make_btn("เกียร์ต่ำ", Color(0.20, 0.48, 0.36, 0.86), Control.PRESET_TOP_RIGHT, Vector2(-318, 98), Vector2(146, 64), 19)
	_btn_lowgear.pressed.connect(func():
		GameState.touch_sprint_or_low_gear = not GameState.touch_sprint_or_low_gear
		AudioManager.play_sfx("click")
	)

	_btn_flare = _make_btn("ยิงพลุ [F]", Color(0.80, 0.22, 0.14, 0.88), Control.PRESET_BOTTOM_RIGHT, Vector2(-415, -262), Vector2(174, 74), 20)
	_btn_flare.pressed.connect(func(): GameState.touch_flare_pressed.emit())

func _update_visibility() -> void:
	visible = (GameState.phase == GameState.Phase.PLAYING and GameState.mobile_controls_enabled)
	if not visible:
		_joy_touch_id = -1
		_look_touch_id = -1
		_steer_left_held = false
		_steer_right_held = false
		_gas_held = false
		_rev_held = false
		GameState.touch_move = Vector2.ZERO
		GameState.touch_brake = false

func _get_default_joy_center() -> Vector2:
	var vs := get_viewport_rect().size
	return Vector2(195.0, vs.y - 185.0)

func _is_point_on_any_button(pt: Vector2) -> bool:
	for b in _all_buttons:
		if b and b.visible and b.get_global_rect().has_point(pt):
			return true
	return false

func _input(event: InputEvent) -> void:
	if not visible:
		return

	var vs := get_viewport_rect().size
	var driving := (GameState.player_mode == GameState.PlayerMode.DRIVING)

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _is_point_on_any_button(st.position):
				return
			# When Walking: Left half = Huge Floating Analog Thumbstick!
			if not driving and st.position.x < vs.x * 0.46 and st.position.y > vs.y * 0.24 and _joy_touch_id == -1:
				_joy_touch_id = st.index
				_joy_center = st.position
				_joy_knob = st.position
				GameState.touch_move = Vector2.ZERO
			# Anywhere else open = Smooth Touch-Drag Camera Look!
			elif _look_touch_id == -1:
				_look_touch_id = st.index
		else:
			if st.index == _joy_touch_id:
				_joy_touch_id = -1
				_joy_center = _get_default_joy_center()
				_joy_knob = _joy_center
				GameState.touch_move = Vector2.ZERO
				GameState.touch_sprint_or_low_gear = false
			elif st.index == _look_touch_id:
				_look_touch_id = -1

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_touch_id and not driving:
			var delta_v := sd.position - _joy_center
			if delta_v.length() > JOY_RADIUS:
				delta_v = delta_v.normalized() * JOY_RADIUS
			_joy_knob = _joy_center + delta_v
			var norm := Vector2(delta_v.x / JOY_RADIUS, -delta_v.y / JOY_RADIUS)
			GameState.touch_move = norm
			# Auto-sprint smoothly when thumb is pushed past 85% forward!
			GameState.touch_sprint_or_low_gear = (norm.y > 0.85)
		elif sd.index == _look_touch_id:
			GameState.touch_look_delta += sd.relative * 1.25

func _process(_delta: float) -> void:
	if not visible:
		return

	var driving := (GameState.player_mode == GameState.PlayerMode.DRIVING)

	# Switch cleanly between On-Foot Thumbstick/Interact vs Dedicated Driving Pedals & Steer Pads!
	_btn_interact.visible = not driving
	_btn_steer_l.visible = driving
	_btn_steer_r.visible = driving
	_btn_gas.visible = driving
	_btn_rev.visible = driving
	_btn_exit_seat.visible = driving
	_btn_lowgear.visible = driving
	_btn_flare.visible = driving

	if driving:
		var steer_x := (-1.0 if _steer_left_held else 0.0) + (1.0 if _steer_right_held else 0.0)
		var gas_y := (1.0 if _gas_held else 0.0) + (-1.0 if _rev_held else 0.0)
		GameState.touch_move = Vector2(steer_x, gas_y)
		# Pressing reverse while moving forward smoothly acts as brake!
		GameState.touch_brake = (_rev_held and GameState.current_speed_kmh > 3.0)
		_btn_lowgear.text = "เกียร์ต่ำ: เปิด" if GameState.touch_sprint_or_low_gear else "เกียร์ต่ำ"
		var lg_col := Color(0.88, 0.54, 0.12, 0.94) if GameState.touch_sprint_or_low_gear else Color(0.20, 0.48, 0.36, 0.86)
		_btn_lowgear.add_theme_stylebox_override("normal", _style_btn(lg_col, lg_col.lightened(0.35)))
	else:
		_steer_left_held = false
		_steer_right_held = false
		_gas_held = false
		_rev_held = false
		GameState.touch_brake = false
		if _joy_touch_id == -1:
			_joy_center = _get_default_joy_center()
			_joy_knob = _joy_center

		# Show crisp context action label right on the big golden button!
		if GameState.current_interact_visible:
			var short_lbl := GameState.current_interact_text.replace("[E] ", "")
			if short_lbl.length() > 18:
				short_lbl = short_lbl.substr(0, 18) + "..."
			_btn_interact.text = "แตะเพื่อทำ:\n" + short_lbl
			_btn_interact.add_theme_stylebox_override("normal", _style_btn(Color(0.92, 0.56, 0.08, 0.96), Color(1.0, 0.94, 0.55)))
		else:
			_btn_interact.text = "โต้ตอบ\n[E]"
			_btn_interact.add_theme_stylebox_override("normal", _style_btn(Color(0.22, 0.32, 0.44, 0.65), Color(0.45, 0.62, 0.78, 0.7)))

	_btn_heater.text = "ฮีตเตอร์ (%d)" % GameState.heater_level
	_btn_lights.text = "ไฟ: เปิด" if GameState.headlights_on else "ไฟ: ปิด"
	queue_redraw()

func _draw() -> void:
	if not visible or GameState.player_mode == GameState.PlayerMode.DRIVING:
		return
	# Huge crisp translucent polar thumbstick for effortless thumb walking!
	draw_circle(_joy_center, JOY_RADIUS, Color(0.04, 0.11, 0.19, 0.48))
	draw_arc(_joy_center, JOY_RADIUS, 0.0, TAU, 56, Color(0.42, 0.86, 1.0, 0.78), 4.0)
	draw_arc(_joy_center, JOY_RADIUS * 0.45, 0.0, TAU, 36, Color(0.42, 0.86, 1.0, 0.28), 2.0)
	draw_circle(_joy_knob, 54.0, Color(0.20, 0.78, 0.95, 0.84))
	draw_arc(_joy_knob, 54.0, 0.0, TAU, 36, Color(0.95, 0.99, 1.0, 0.95), 3.0)
	if _font_bold:
		draw_string(_font_bold, _joy_center + Vector2(-46, JOY_RADIUS + 26), "เลื่อนเพื่อเดิน", HORIZONTAL_ALIGNMENT_CENTER, 92, 18, Color(0.86, 0.95, 1.0, 0.90))
