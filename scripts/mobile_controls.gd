extends Control
class_name MobileControls

var _font_bold: Font
var _joy_touch_id: int = -1
var _look_touch_id: int = -1
var _joy_center: Vector2 = Vector2(140, 740)
var _joy_knob: Vector2 = Vector2(140, 740)
const JOY_RADIUS: float = 76.0

var _btn_interact: Button
var _btn_view: Button
var _btn_sprint: Button
var _btn_brake: Button
var _btn_heater: Button
var _btn_lights: Button
var _btn_flare: Button
var _action_box: Control

func _ready() -> void:
	_font_bold = load("res://assets/fonts/ui_bold.ttf")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_buttons()
	GameState.phase_changed.connect(func(_p): _update_visibility())
	GameState.mobile_controls_toggled.connect(func(_e): _update_visibility())
	_update_visibility()

func _style_btn(bg: Color, border: Color, rad: int = 16) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _make_touch_btn(txt: String, col: Color, sz: Vector2, font_sz: int = 16) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = sz
	b.size = sz
	b.focus_mode = Control.FOCUS_NONE
	if _font_bold:
		b.add_theme_font_override("font", _font_bold)
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	b.add_theme_stylebox_override("normal", _style_btn(col, col.lightened(0.4)))
	b.add_theme_stylebox_override("hover", _style_btn(col.lightened(0.14), Color(1, 1, 1)))
	b.add_theme_stylebox_override("pressed", _style_btn(col.darkened(0.18), Color(1.0, 0.9, 0.4)))
	return b

func _build_buttons() -> void:
	_action_box = Control.new()
	_action_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_action_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_action_box)

	# Big Primary Interact / Drive / Exit Seat Button (Bottom-Right!)
	_btn_interact = _make_touch_btn("โต้ตอบ\n[E]", Color(0.76, 0.44, 0.10, 0.88), Vector2(118, 96), 17)
	_btn_interact.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_interact.position = Vector2(-142, -124)
	_btn_interact.pressed.connect(func(): GameState.touch_interact_pressed.emit())
	_action_box.add_child(_btn_interact)

	# 1st / 3rd Person Camera Toggle
	_btn_view = _make_touch_btn("มุมมอง\n1st/3rd", Color(0.14, 0.40, 0.62, 0.85), Vector2(100, 68), 14)
	_btn_view.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_view.position = Vector2(-254, -96)
	_btn_view.pressed.connect(func(): GameState.toggle_camera_view())
	_action_box.add_child(_btn_view)

	# Sprint / Low-Gear Toggle Button
	_btn_sprint = _make_touch_btn("วิ่ง", Color(0.20, 0.46, 0.34, 0.85), Vector2(100, 62), 15)
	_btn_sprint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_sprint.position = Vector2(-254, -170)
	_btn_sprint.pressed.connect(func():
		GameState.touch_sprint_or_low_gear = not GameState.touch_sprint_or_low_gear
		AudioManager.play_sfx("click")
	)
	_action_box.add_child(_btn_sprint)

	# Brake Hold Button (visible when driving!)
	_btn_brake = _make_touch_btn("เบรก", Color(0.74, 0.16, 0.16, 0.88), Vector2(118, 62), 16)
	_btn_brake.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_brake.position = Vector2(-142, -198)
	_btn_brake.button_down.connect(func(): GameState.touch_brake = true)
	_btn_brake.button_up.connect(func(): GameState.touch_brake = false)
	_action_box.add_child(_btn_brake)

	# Compact Utility Row above right cluster (Heater / Lights / Flare)
	_btn_heater = _make_touch_btn("ฮีตเตอร์", Color(0.62, 0.28, 0.12, 0.82), Vector2(82, 46), 13)
	_btn_heater.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_heater.position = Vector2(-276, -242)
	_btn_heater.pressed.connect(func(): GameState.cycle_heater())
	_action_box.add_child(_btn_heater)

	_btn_lights = _make_touch_btn("ไฟหน้า", Color(0.24, 0.38, 0.56, 0.82), Vector2(82, 46), 13)
	_btn_lights.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_lights.position = Vector2(-188, -242)
	_btn_lights.pressed.connect(func(): GameState.touch_lights_pressed.emit())
	_action_box.add_child(_btn_lights)

	_btn_flare = _make_touch_btn("ยิงพลุ", Color(0.76, 0.22, 0.14, 0.82), Vector2(76, 46), 13)
	_btn_flare.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_flare.position = Vector2(-100, -242)
	_btn_flare.pressed.connect(func(): GameState.touch_flare_pressed.emit())
	_action_box.add_child(_btn_flare)

func _update_visibility() -> void:
	visible = (GameState.phase == GameState.Phase.PLAYING and GameState.mobile_controls_enabled)
	if not visible:
		_joy_touch_id = -1
		_look_touch_id = -1
		GameState.touch_move = Vector2.ZERO
		GameState.touch_brake = false

func _get_default_joy_center() -> Vector2:
	var vs := get_viewport_rect().size
	return Vector2(138.0, vs.y - 134.0)

func _is_point_on_any_button(pt: Vector2) -> bool:
	for b in [_btn_interact, _btn_view, _btn_sprint, _btn_brake, _btn_heater, _btn_lights, _btn_flare]:
		if b and b.visible and b.get_global_rect().has_point(pt):
			return true
	return false

func _input(event: InputEvent) -> void:
	if not visible:
		return

	var vs := get_viewport_rect().size

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _is_point_on_any_button(st.position):
				return
			# Left half bottom area = Virtual Analog Thumbstick!
			if st.position.x < vs.x * 0.44 and st.position.y > vs.y * 0.28 and _joy_touch_id == -1:
				_joy_touch_id = st.index
				_joy_center = st.position
				_joy_knob = st.position
				GameState.touch_move = Vector2.ZERO
			# Right open screen area = Smooth Touch Camera Look!
			elif st.position.x >= vs.x * 0.44 and _look_touch_id == -1:
				_look_touch_id = st.index
		else:
			if st.index == _joy_touch_id:
				_joy_touch_id = -1
				_joy_center = _get_default_joy_center()
				_joy_knob = _joy_center
				GameState.touch_move = Vector2.ZERO
			elif st.index == _look_touch_id:
				_look_touch_id = -1

	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_touch_id:
			var delta_v := sd.position - _joy_center
			if delta_v.length() > JOY_RADIUS:
				delta_v = delta_v.normalized() * JOY_RADIUS
			_joy_knob = _joy_center + delta_v
			# Convert screen delta (right=+X, up=-Y) to walk/drive (right=+X, forward=+Y)
			GameState.touch_move = Vector2(delta_v.x / JOY_RADIUS, -delta_v.y / JOY_RADIUS)
		elif sd.index == _look_touch_id:
			GameState.touch_look_delta += sd.relative

func _process(_delta: float) -> void:
	if not visible:
		return

	if _joy_touch_id == -1:
		_joy_center = _get_default_joy_center()
		_joy_knob = _joy_center

	var driving := (GameState.player_mode == GameState.PlayerMode.DRIVING)
	_btn_brake.visible = driving
	_btn_flare.visible = driving

	if driving:
		_btn_interact.text = "ลุกเดิน\nในรถ"
		_btn_sprint.text = "เกียร์ต่ำ\n(เปิด)" if GameState.touch_sprint_or_low_gear else "เกียร์ต่ำ"
	else:
		_btn_interact.text = "กดโต้ตอบ!\n[E]" if GameState.current_interact_visible else "โต้ตอบ\n[E]"
		_btn_sprint.text = "วิ่ง (เปิด)" if GameState.touch_sprint_or_low_gear else "วิ่ง"

	# Highlight interact button brightly when near an interactable door/crate/seat/stove!
	var inter_col := Color(0.92, 0.58, 0.10, 0.96) if (GameState.current_interact_visible or driving) else Color(0.28, 0.36, 0.46, 0.72)
	_btn_interact.add_theme_stylebox_override("normal", _style_btn(inter_col, Color(1.0, 0.92, 0.55) if GameState.current_interact_visible else inter_col.lightened(0.3)))

	var spr_col := Color(0.86, 0.54, 0.12, 0.92) if GameState.touch_sprint_or_low_gear else Color(0.18, 0.42, 0.34, 0.82)
	_btn_sprint.add_theme_stylebox_override("normal", _style_btn(spr_col, spr_col.lightened(0.35)))

	queue_redraw()

func _draw() -> void:
	if not visible:
		return
	# Draw frosted polar virtual thumbstick ring & cyan knob on left side!
	draw_circle(_joy_center, JOY_RADIUS, Color(0.05, 0.12, 0.20, 0.46))
	draw_arc(_joy_center, JOY_RADIUS, 0.0, TAU, 48, Color(0.45, 0.82, 0.96, 0.72), 3.0)
	draw_arc(_joy_center, JOY_RADIUS * 0.45, 0.0, TAU, 32, Color(0.45, 0.82, 0.96, 0.28), 1.5)
	draw_circle(_joy_knob, 30.0, Color(0.22, 0.78, 0.92, 0.82))
	draw_arc(_joy_knob, 30.0, 0.0, TAU, 32, Color(0.92, 0.98, 1.0, 0.9), 2.5)
	if _font_bold:
		var lbl := "ขับ / เลี้ยว" if GameState.player_mode == GameState.PlayerMode.DRIVING else "เดิน"
		draw_string(_font_bold, _joy_center + Vector2(-28, JOY_RADIUS + 20), lbl, HORIZONTAL_ALIGNMENT_CENTER, 56, 13, Color(0.82, 0.92, 0.98, 0.85))
