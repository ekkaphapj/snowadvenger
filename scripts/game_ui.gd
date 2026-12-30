extends CanvasLayer
class_name GameUI

var _font_reg: Font
var _font_bold: Font

# Root layer containers
var _frost_rect: TextureRect
var _crosshair: ColorRect
var _title_panel: Control
var _login_box: VBoxContainer
var _play_menu_box: VBoxContainer
var _login_phone_input: LineEdit
var _login_pin_input: LineEdit
var _login_name_row: VBoxContainer
var _login_name_input: LineEdit
var _login_btn_submit: Button
var _login_btn_switch: Button
var _login_status_lbl: Label
var _login_is_register: bool = false
var _lbl_user_welcome: Label
var _btn_start: Button
var _btn_coop: Button
var _coop_status_lbl: Label
var _coop_hud_panel: PanelContainer
var _coop_hud_lbl: Label
var _hud_root: Control
var _end_panel: Control

# HUD widgets
var _lbl_location: Label
var _lbl_distance: Label
var _lbl_weather: Label
var _lbl_temps: Label
var _progress_bar: ProgressBar
var _bar_fuel: ProgressBar
var _bar_warmth: ProgressBar
var _bar_hunger: ProgressBar
var _bar_stamina: ProgressBar
var _bar_health: ProgressBar
var _bar_hull: ProgressBar
var _hud_radar_panel: PanelContainer
var _vit_panel: PanelContainer
var _mode_panel: PanelContainer
var _btn_touch_toggle: Button
var _mobile_controls: MobileControls
var _sleep_overlay: ColorRect
var _sleep_label: Label
var _lbl_mode_title: Label
var _lbl_speed_or_cam: Label
var _lbl_controls_hint: Label
var _avalanche_banner: PanelContainer
var _interact_banner: PanelContainer
var _door_btn: Button
var _lbl_interact_main: Label
var _lbl_interact_sub: Label
var _js_ui: JavaScriptObject   # HTML forms in web/shell.html (real inputs, so phone keyboards open)
var _js_action: JavaScriptObject
var control_panel: ControlPanel
var gun_view: GunView
var crew_ui: CrewUI
var look_editor: LookEditor
var _btn_look: Button
var _title_card: PanelContainer
var _top_panel: PanelContainer
var _carry_banner: PanelContainer
var _lbl_carry: Label
var _notif_box: VBoxContainer

# End screen widgets
var _end_title: Label
var _end_reason: Label
var _end_stats: Label

func _ready() -> void:
	GameState.touch_menu_pressed.connect(open_menu)
	if GameState.is_web:
		var kept := str(JavaScriptBridge.eval("(function(){try{return localStorage.getItem('snowcruiser_look_speed')||''}catch(e){return ''}})()"))
		if kept.is_valid_float():
			GameState.look_speed = clampf(float(kept), 0.4, 2.0)
	_font_reg = load("res://assets/fonts/ui_regular.ttf")
	_font_bold = load("res://assets/fonts/ui_bold.ttf")

	_apply_ui_scale()
	get_window().size_changed.connect(_on_window_resized)
	_build_frost_overlay()
	_build_title_screen()
	_build_hud()
	_build_end_screen()

	GameState.phase_changed.connect(_on_phase_changed)
	GameState.notification_added.connect(_on_notification)
	GameState.avalanche_warning.connect(_on_avalanche_warning)
	GameState.interact_prompt_changed.connect(_on_interact_prompt)
	GameState.sleep_transition_started.connect(_on_sleep_transition)
	GameState.mobile_controls_toggled.connect(func(_e): _apply_mobile_layout())
	NetworkManager.room_joined.connect(func(_c, _h):
		if _js_ui: _js_ui.hide()
		_coop_ready()
		_refresh_coop_hud())
	NetworkManager.room_left.connect(_refresh_coop_hud)
	NetworkManager.state_synced.connect(func(_r, _p): _refresh_coop_hud())
	NetworkManager.room_error.connect(func(msg):
		_coop_ready()
		_coop_status_lbl.text = str(msg)
		_coop_status_lbl.visible = true)
	GameState.player_down.connect(_on_player_down)
	GameState.woke_up.connect(_on_woke_up)
	GameState.music_changed.connect(func(_on): _mark_music())
	NetworkManager.auth_succeeded.connect(_on_auth_succeeded)
	NetworkManager.auth_failed.connect(_on_auth_failed)
	NetworkManager.auth_logged_out.connect(_on_auth_logged_out)
	_connect_web_forms()
	if NetworkManager.is_logged_in: # remembered from the last visit
		_on_auth_succeeded(NetworkManager.session_user())

	_on_phase_changed(GameState.phase)

# Phones get larger text and buttons: the 1600x900 layout would shrink to less than half size there.
func _apply_ui_scale() -> void:
	var win := get_window()
	var f := 1.0
	if GameState.mobile_controls_enabled:
		var css := Vector2(win.size) / maxf(1.0, DisplayServer.screen_get_scale() if GameState.is_web else 1.0)
		if css.x > 50.0 and css.y > 50.0:
			var want := remap(clampf(minf(css.x, css.y), 430.0, 760.0), 430.0, 760.0, 0.82, 1.0)
			if css.x >= css.y:
				want = minf(want, minf(css.y / 440.0, css.x / 860.0))
			else:
				want = minf(want, css.x / 680.0)
			f = maxf(1.0, want / minf(css.x / 1600.0, css.y / 900.0))
	if not is_equal_approx(win.content_scale_factor, f):
		win.content_scale_factor = f

func _on_window_resized() -> void:
	_apply_ui_scale()
	_apply_mobile_layout.call_deferred()

func _connect_web_forms() -> void:
	if not OS.has_feature("web"):
		return
	_js_ui = JavaScriptBridge.get_interface("snowUI")
	if not _js_ui:
		return
	_js_action = JavaScriptBridge.create_callback(_on_web_form)
	_js_ui.onAction = _js_action
	_show_login_form()

func _show_login_form() -> void:
	if _js_ui and not NetworkManager.is_logged_in and GameState.phase == GameState.Phase.TITLE:
		_title_card.visible = false
		_js_ui.showLogin(NetworkManager.saved_phone)

func _on_web_form(args: Array) -> void:
	var a: Array[String] = []
	for v in args:
		a.append(str(v))
	a.resize(4)
	match a[0]:
		"login":
			NetworkManager.auth_login(a[1], a[2])
		"register":
			NetworkManager.auth_register(a[1], a[2], a[3])

func _panel_style(bg: Color, border: Color = Color(0.35, 0.62, 0.82, 0.45), radius: int = 10, pad: int = 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad - 2
	sb.content_margin_bottom = pad - 2
	return sb

func _make_label(text: String, size: int = 16, col: Color = Color(0.93, 0.96, 1.0), bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if bold and _font_bold:
		l.add_theme_font_override("font", _font_bold)
	elif _font_reg:
		l.add_theme_font_override("font", _font_reg)
	return l

func _make_button(text: String, accent: Color = Color(0.16, 0.44, 0.68), font_size: int = 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	if _font_bold:
		b.add_theme_font_override("font", _font_bold)
	b.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	b.add_theme_stylebox_override("normal", _panel_style(accent, accent.lightened(0.35), 8, 12))
	b.add_theme_stylebox_override("hover", _panel_style(accent.lightened(0.16), Color(0.85, 0.96, 1.0), 8, 12))
	b.add_theme_stylebox_override("pressed", _panel_style(accent.darkened(0.18), Color(1.0, 0.85, 0.45), 8, 12))
	return b

func _make_bar(fill_col: Color, min_w: float = 165.0, h: float = 14.0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.custom_minimum_size = Vector2(min_w, h)
	pb.show_percentage = false
	pb.max_value = 100.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.11, 0.18, 0.9)
	bg.set_corner_radius_all(5)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(5)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb

func _build_frost_overlay() -> void:
	# Crisp procedural edge-only crystalline frost vignette (keeps center 85% of screen 100% razor-sharp!)
	_frost_rect = TextureRect.new()
	_frost_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frost_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var img := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	_frost_rect.texture = ImageTexture.create_from_image(img)
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float frost_amount : hint_range(0.0, 1.0) = 0.0;
float h21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}
void fragment() {
	vec2 d = abs(UV - vec2(0.5)) * 2.0;
	float edge = max(d.x, d.y);
	float corner = length(max(d - vec2(0.72), vec2(0.0))) * 2.2;
	float crystal = h21(floor(UV * vec2(220.0, 130.0))) * 0.25 + 0.75;
	float mask = smoothstep(0.84, 1.04, edge + corner * 0.35) * crystal;
	COLOR = vec4(0.76, 0.90, 1.0, clamp(mask * frost_amount * 0.42, 0.0, 0.38));
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	# get_shader_parameter() returns null until a value is set, even if the shader has a default.
	sm.set_shader_parameter("frost_amount", 0.0)
	_frost_rect.material = sm
	_frost_rect.visible = false
	add_child(_frost_rect)

func _build_title_screen() -> void:
	_title_panel = Control.new()
	_title_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_title_panel)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.10, 0.17, 0.86), Color(0.88, 0.68, 0.22, 0.80), 14, 26))
	card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_title_card = card
	card.resized.connect(func(): _fit_card.call_deferred(card, card, true))
	_title_panel.resized.connect(func(): _fit_card.call_deferred(card, card, true))
	var touch := GameState.mobile_controls_enabled
	if touch:
		card.grow_vertical = Control.GROW_DIRECTION_BEGIN
		card.offset_left = 28.0
		card.offset_top = -20.0
		card.offset_bottom = -20.0
		card.custom_minimum_size = Vector2(600, 0)
	else:
		card.grow_vertical = Control.GROW_DIRECTION_BEGIN
		card.offset_left = 48.0
		card.offset_top = -36.0
		card.offset_bottom = -36.0
		card.custom_minimum_size = Vector2(610, 0)
	_title_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	if not touch: # a phone on its side has no room for it
		vb.add_child(_make_label("EXPEDITION 1939 • ANTARCTICA", 14, Color(0.95, 0.78, 0.32), true))
	vb.add_child(_make_label("ANTARCTIC SNOW CRUISER", 32 if touch else 36, Color(0.98, 0.99, 1.0), true))

	# === PHONE + 4-DIGIT PIN LOGIN / REGISTER GATE (Cloudflare D1) ===
	_login_box = VBoxContainer.new()
	_login_box.add_theme_constant_override("separation", 8)
	vb.add_child(_login_box)

	_login_box.add_child(_make_label("[LOGIN] เข้าสู่ระบบนักสำรวจด้วยเบอร์โทร + รหัส PIN 4 หลัก (Cloudflare D1)", 15, Color(0.55, 0.92, 1.0), true))

	var phone_pin_row := HBoxContainer.new()
	phone_pin_row.add_theme_constant_override("separation", 10)
	_login_box.add_child(phone_pin_row)

	var ph_col := VBoxContainer.new()
	ph_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph_col.add_theme_constant_override("separation", 4)
	ph_col.add_child(_make_label("เบอร์โทรศัพท์:", 13, Color(0.92, 0.88, 0.62), true))
	_login_phone_input = _make_line_edit("เช่น 0812345678", NetworkManager.saved_phone)
	_login_phone_input.max_length = 15
	_login_phone_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PHONE
	ph_col.add_child(_login_phone_input)
	phone_pin_row.add_child(ph_col)

	var pin_col := VBoxContainer.new()
	pin_col.custom_minimum_size = Vector2(180, 0)
	pin_col.add_theme_constant_override("separation", 4)
	pin_col.add_child(_make_label("รหัส PIN 4 หลัก:", 13, Color(0.92, 0.88, 0.62), true))
	_login_pin_input = _make_line_edit("••••", "")
	_login_pin_input.secret = true
	_login_pin_input.max_length = 4
	_login_pin_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_login_pin_input.text_submitted.connect(func(_t): _submit_auth())
	pin_col.add_child(_login_pin_input)
	phone_pin_row.add_child(pin_col)

	_login_name_row = VBoxContainer.new()
	_login_name_row.add_theme_constant_override("separation", 4)
	_login_name_row.visible = false
	_login_name_row.add_child(_make_label("ชื่อนักสำรวจที่แสดงในเกม (ไม่กรอกได้):", 13, Color(0.92, 0.88, 0.62), true))
	_login_name_input = _make_line_edit("เช่น กัปตันต้น / Somchai", "")
	_login_name_input.max_length = 24
	_login_name_input.text_submitted.connect(func(_t): _submit_auth())
	_login_name_row.add_child(_login_name_input)
	_login_box.add_child(_login_name_row)

	var auth_btn_row := HBoxContainer.new()
	auth_btn_row.add_theme_constant_override("separation", 10)
	_login_box.add_child(auth_btn_row)

	_login_btn_submit = _make_button("  เข้าสู่ระบบ (Login)  >>  ", Color(0.14, 0.56, 0.38), 17)
	_login_btn_submit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_login_btn_submit.pressed.connect(_submit_auth)
	auth_btn_row.add_child(_login_btn_submit)

	_login_btn_switch = _make_button("สมัครสมาชิกใหม่", Color(0.16, 0.36, 0.54), 15)
	_login_btn_switch.pressed.connect(_toggle_auth_mode)
	auth_btn_row.add_child(_login_btn_switch)

	_login_status_lbl = _make_label("กรอกเบอร์โทรและ PIN 4 หลักเพื่อเข้าสู่เกม (สมาชิกใหม่กดปุ่ม 'สมัครสมาชิกใหม่')", 13, Color(0.76, 0.88, 0.96))
	_login_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_login_box.add_child(_login_status_lbl)

	# === PLAY MENU (UNLOCKED AFTER LOGIN!) ===
	_play_menu_box = VBoxContainer.new()
	_play_menu_box.add_theme_constant_override("separation", 10)
	_play_menu_box.visible = false
	vb.add_child(_play_menu_box)

	var user_row := HBoxContainer.new()
	user_row.add_theme_constant_override("separation", 10)
	_play_menu_box.add_child(user_row)
	_lbl_user_welcome = _make_label("ยินดีต้อนรับ", 18 if touch else 15, Color(0.45, 0.96, 0.72), true)
	_lbl_user_welcome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_user_welcome.clip_text = true
	var btn_logout := _make_button("ออกจากระบบ", Color(0.32, 0.22, 0.24), 18 if touch else 13)
	btn_logout.pressed.connect(func():
		AudioManager.play_sfx("click")
		NetworkManager.auth_logout()
	)
	user_row.add_child(_lbl_user_welcome)
	_btn_look = _make_button("เปลี่ยนตัวละคร", Color(0.60, 0.36, 0.08), 18 if touch else 14)
	_btn_look.pressed.connect(func():
		AudioManager.play_sfx("click")
		look_editor.open()
	)
	user_row.add_child(_btn_look)
	user_row.add_child(_music_button(18 if touch else 13))
	user_row.add_child(btn_logout)

	if not touch:
		_play_menu_box.add_child(_make_label(
			"สวมบทนักสำรวจขั้วโลก ณ ศูนย์วิจัย Alpha — ขนน้ำมันและอาหารขึ้นรถ\nขับคนเดียวหรือร่วมทีมกับเพื่อนผลัดกันขับ ซ่อมเครื่องยนต์ และทำอาหารข้ามทวีปแอนตาร์กติกา",
			14, Color(0.82, 0.90, 0.97)
		))

	# Which truck: it stands beside the menu while one chooses.
	_lbl_truck = _make_label("", 17 if touch else 14, Color(0.95, 0.84, 0.52))
	_lbl_truck.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_play_menu_box.add_child(_lbl_truck)
	var trucks := HBoxContainer.new()
	trucks.add_theme_constant_override("separation", 10)
	_play_menu_box.add_child(trucks)
	for k in Vehicles.LIST:
		var b := _make_button(Vehicles.LIST[k]["short"], Color(0.13, 0.22, 0.30), 22 if touch else 17)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 62 if touch else 46)
		b.pressed.connect(func():
			AudioManager.play_sfx("click")
			GameState.choose_vehicle(k))
		trucks.add_child(b)
		_truck_btns[k] = b
	GameState.vehicle_chosen.connect(func(_k): _mark_truck())
	_mark_truck()

	_btn_start = _make_button("  กำลังเตรียมภูมิประเทศแอนตาร์กติกา...  ", Color(0.74, 0.16, 0.18), 25 if touch else 19)
	_btn_start.disabled = true
	_btn_start.pressed.connect(func():
		AudioManager.play_sfx("click")
		NetworkManager.leave_room()
		GameState.start_new_expedition()
		if not GameState.mobile_controls_enabled:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	_play_menu_box.add_child(_btn_start)

	_btn_continue = _make_button("เล่นต่อ", Color(0.14, 0.52, 0.36), 22 if touch else 17)
	_btn_continue.visible = false
	_btn_continue.clip_text = true
	_btn_continue.pressed.connect(func():
		AudioManager.play_sfx("click")
		_btn_continue.disabled = true
		crew_ui.crew.get_parent().continue_journey())
	_play_menu_box.add_child(_btn_continue)
	_play_menu_box.move_child(_btn_continue, _btn_start.get_index())
	if touch:
		_btn_continue.custom_minimum_size.y = 66.0

	_btn_coop = _make_button(COOP_TEXT, Color(0.12, 0.44, 0.56), 22 if touch else 17)
	if touch:
		_btn_start.custom_minimum_size.y = 74.0
		_btn_coop.custom_minimum_size.y = 62.0
	_btn_coop.disabled = true
	_btn_coop.pressed.connect(func():
		AudioManager.play_sfx("click")
		_btn_coop.disabled = true
		_btn_coop.text = "  กำลังเข้าห้อง...  "
		NetworkManager.enter_room())
	_play_menu_box.add_child(_btn_coop)
	_coop_status_lbl = _make_label("", 16 if touch else 13, Color(1.0, 0.55, 0.42))
	_coop_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coop_status_lbl.visible = false
	_play_menu_box.add_child(_coop_status_lbl)

var _btn_continue: Button
var _btn_reload: Button

## Shown when there is a journey to go on with.
func _offer_saved() -> void:
	if _btn_continue == null or not world_ready:
		return
	var d := SaveGame.read()
	_btn_continue.visible = not d.is_empty()
	_btn_continue.disabled = false
	if _btn_reload:
		_btn_reload.visible = not d.is_empty() and GameState.phase == GameState.Phase.GAME_OVER and not NetworkManager.is_multiplayer
		_btn_reload.disabled = false
	if not d.is_empty():
		_btn_continue.text = "  " + SaveGame.words(d) + "  "

var _truck_btns: Dictionary = {}
var _lbl_truck: Label
var _btn_other: Button

func _mark_truck() -> void:
	for k in _truck_btns:
		_truck_btns[k].modulate = Color(1.0, 1.0, 1.0) if k == GameState.vehicle else Color(0.72, 0.76, 0.80)
		_truck_btns[k].text = ("• " if k == GameState.vehicle else "") + str(Vehicles.LIST[k]["short"])
		var col := Color(0.62, 0.40, 0.08) if k == GameState.vehicle else Color(0.13, 0.22, 0.30)
		for st in ["normal", "hover", "pressed", "disabled"]:
			var box: StyleBoxFlat = _truck_btns[k].get_theme_stylebox(st).duplicate()
			box.bg_color = col.lightened(0.10 if st == "hover" else 0.0)
			_truck_btns[k].add_theme_stylebox_override(st, box)
	_lbl_truck.text = "เลือกรถ: %s — %s" % [Vehicles.of(GameState.vehicle)["name"], Vehicles.of(GameState.vehicle)["text"]]
	if _btn_other:
		_btn_other.text = "รอบหน้าใช้: %s (กดเพื่อเปลี่ยน)" % Vehicles.of(GameState.vehicle)["short"]

func set_vehicle_busy(on: bool) -> void:
	# The inside of a truck takes a moment to fit out the first time.
	for k in _truck_btns:
		_truck_btns[k].disabled = on
	_btn_start.disabled = on or not world_ready
	_btn_coop.disabled = on or not world_ready
	if world_ready:
		_btn_start.text = "  กำลังเตรียมรถ...  " if on else START_TEXT

const COOP_TEXT := "  เล่นหลายคน (ทุกคนอยู่ห้องเดียวกัน)  "
const START_TEXT := "  เริ่มภารกิจคนเดียว (Solo Expedition)  >>  "

func _toggle_auth_mode() -> void:
	AudioManager.play_sfx("click")
	_login_is_register = not _login_is_register
	_login_name_row.visible = _login_is_register
	if _login_is_register:
		_login_btn_submit.text = "  ยืนยันสมัครสมาชิก (Register)  >>  "
		_login_btn_switch.text = "มีบัญชีแล้ว? เข้าสู่ระบบ"
		_login_status_lbl.text = "ตั้งเบอร์โทรและรหัส PIN 4 หลักใหม่ เพื่อบันทึกบัญชีลง Cloudflare D1"
		_login_status_lbl.add_theme_color_override("font_color", Color(0.76, 0.90, 1.0))
	else:
		_login_btn_submit.text = "  เข้าสู่ระบบ (Login)  >>  "
		_login_btn_switch.text = "สมัครสมาชิกใหม่"
		_login_status_lbl.text = "กรอกเบอร์โทรและรหัส PIN 4 หลักเพื่อเข้าสู่เกม"
		_login_status_lbl.add_theme_color_override("font_color", Color(0.76, 0.88, 0.96))

func _submit_auth() -> void:
	AudioManager.play_sfx("click")
	_login_btn_submit.disabled = true
	_login_status_lbl.text = "กำลังเชื่อมต่อ Cloudflare D1 เพื่อตรวจสอบบัญชี..."
	_login_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
	if _login_is_register:
		NetworkManager.auth_register(_login_phone_input.text, _login_pin_input.text, _login_name_input.text)
	else:
		NetworkManager.auth_login(_login_phone_input.text, _login_pin_input.text)

func _on_auth_succeeded(user: Dictionary) -> void:
	_login_btn_submit.disabled = false
	_login_pin_input.text = ""
	_login_box.visible = false
	_play_menu_box.visible = true
	_title_card.visible = true
	_offer_saved()
	if _js_ui: _js_ui.hide()
	if NetworkManager.just_registered and not NetworkManager.look_chosen: # only once, straight after signing up
		if world_ready: look_editor.open()
		else: _wants_look = true # as soon as the wardrobe has been downloaded
	var dname := str(user.get("display_name", NetworkManager.player_name))
	var ph := str(user.get("phone", NetworkManager.user_phone))
	var wins := int(user.get("expeditions_won", 0))
	var best := float(user.get("best_distance", 0.0))
	_lbl_user_welcome.text = "%s (%s) | ชนะ %d ครั้ง • สถิติ %.0f ม." % [dname, ph, wins, best]

func _on_auth_failed(msg: String) -> void:
	if _js_ui: _js_ui.status(msg, "bad")
	_login_btn_submit.disabled = false
	_login_status_lbl.text = "" + msg
	_login_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.36))

func _on_auth_logged_out() -> void:
	_login_btn_submit.disabled = false
	_login_pin_input.text = ""
	_play_menu_box.visible = false
	_login_box.visible = true
	_login_status_lbl.text = "ออกจากระบบแล้ว — กรอกเบอร์โทรและ PIN 4 หลักเพื่อเข้าสู่ระบบใหม่"
	_show_login_form()
	_login_status_lbl.add_theme_color_override("font_color", Color(0.78, 0.88, 0.98))

func _make_line_edit(placeholder: String, init_text: String = "") -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.text = init_text
	le.custom_minimum_size = Vector2(0, 40)
	if _font_reg:
		le.add_theme_font_override("font", _font_reg)
	le.add_theme_font_size_override("font_size", 15)
	le.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	le.add_theme_stylebox_override("normal", _panel_style(Color(0.08, 0.14, 0.22, 0.96), Color(0.34, 0.64, 0.85, 0.65), 8, 10))
	return le

var world_ready: bool = false
var _wants_look: bool = false

func set_world_load_progress(pct: float, is_ready: bool) -> void:
	if not _btn_start:
		return
	world_ready = is_ready
	_btn_look.disabled = not is_ready
	if is_ready and _wants_look:
		_wants_look = false
		look_editor.open()
	if is_ready:
		_btn_start.disabled = false
		_btn_start.text = START_TEXT
		_offer_saved()
		if _btn_coop:
			_btn_coop.disabled = false
	else:
		_btn_start.disabled = true
		_btn_start.text = "  กำลังโหลดส่วนที่เหลือ %d%%  " % int(roundf(clampf(pct, 0.0, 0.99) * 100.0))
		if _btn_coop:
			_btn_coop.disabled = true

func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	# Clean Center Crosshair Dot for First/Third Person Walking
	_crosshair = ColorRect.new()
	_crosshair.color = Color(1.0, 1.0, 1.0, 0.78)
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.position = Vector2(-3, -3)
	_crosshair.custom_minimum_size = Vector2(6, 6)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_crosshair)

	# TOP CENTER: Current Room/Zone + Distance to Omega + Weather
	var top_panel := PanelContainer.new()
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.10, 0.17, 0.80), Color(0.42, 0.74, 0.94, 0.45), 10, 12))
	top_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_panel.position = Vector2(-330, 14)
	top_panel.custom_minimum_size = Vector2(660, 88)
	_top_panel = top_panel
	_hud_root.add_child(top_panel)

	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 5)
	top_panel.add_child(tvb)

	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 16)
	tvb.add_child(r1)
	_lbl_location = _make_label("ตำแหน่ง: ลานศูนย์วิจัย Alpha", 16, Color(0.98, 0.86, 0.40), true)
	_lbl_location.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_weather = _make_label("ฟ้าโปร่ง", 15, Color(0.68, 0.92, 1.0), true)
	_lbl_temps = _make_label("นอก -18°C | ในรถ +18°C", 14, Color(0.88, 0.94, 1.0))
	r1.add_child(_lbl_location)
	r1.add_child(_lbl_weather)
	r1.add_child(_lbl_temps)

	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 12)
	tvb.add_child(r2)
	_lbl_distance = _make_label("Station Omega อีก 2,400 ม.", 13, Color(0.75, 0.92, 0.86))
	_progress_bar = _make_bar(Color(0.28, 0.85, 0.68), 420.0, 11.0)
	_progress_bar.max_value = absf(GameState.DESTINATION_Z)
	_progress_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(_lbl_distance)
	r2.add_child(_progress_bar)

	# AVALANCHE WARNING BANNER
	_avalanche_banner = PanelContainer.new()
	_avalanche_banner.add_theme_stylebox_override("panel", _panel_style(Color(0.75, 0.10, 0.10, 0.92), Color(1.0, 0.82, 0.25), 10, 12))
	_avalanche_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_avalanche_banner.position = Vector2(-240, 112)
	_avalanche_banner.custom_minimum_size = Vector2(480, 48)
	_avalanche_banner.visible = false
	var av_lbl := _make_label("ระวังหิมะถล่มจากภูเขา!! เร่งเครื่องหรือหักหลบเดี๋ยวนี้!", 18, Color(1.0, 0.96, 0.82), true)
	av_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_avalanche_banner.add_child(av_lbl)
	_hud_root.add_child(_avalanche_banner)

	# TOP RIGHT: Toast Notification Feed
	_notif_box = VBoxContainer.new()
	_notif_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_notif_box.position = Vector2(-430, 16)
	_notif_box.custom_minimum_size = Vector2(414, 0)
	_notif_box.add_theme_constant_override("separation", 6)
	_notif_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_notif_box)

	# CENTER BOTTOM: Carrying Supply Pill
	_carry_banner = PanelContainer.new()
	_carry_banner.add_theme_stylebox_override("panel", _panel_style(Color(0.68, 0.34, 0.08, 0.92), Color(1.0, 0.84, 0.35), 10, 10))
	_carry_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_carry_banner.position = Vector2(-260, -182)
	_carry_banner.custom_minimum_size = Vector2(520, 40)
	_carry_banner.visible = false
	_lbl_carry = _make_label("", 15, Color(1.0, 0.98, 0.90), true)
	_lbl_carry.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_carry_banner.add_child(_lbl_carry)
	_hud_root.add_child(_carry_banner)

	# CENTER BOTTOM: Rich [E] Context Interaction Prompt (Tappable on Mobile too!)
	_interact_banner = PanelContainer.new()
	_interact_banner.add_theme_stylebox_override("panel", _panel_style(Color(0.06, 0.16, 0.24, 0.92), Color(0.95, 0.78, 0.28), 12, 12))
	_interact_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_interact_banner.position = Vector2(-280, -124)
	_interact_banner.custom_minimum_size = Vector2(560, 68)
	_interact_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interact_banner.visible = false
	var ivb := VBoxContainer.new()
	ivb.add_theme_constant_override("separation", 3)
	_interact_banner.add_child(ivb)
	_lbl_interact_main = _make_label("[E] โต้ตอบ", 18, Color(1.0, 0.90, 0.42), true)
	_lbl_interact_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_interact_sub = _make_label("", 13, Color(0.84, 0.92, 0.98))
	_lbl_interact_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ivb.add_child(_lbl_interact_main)
	ivb.add_child(_lbl_interact_sub)
	_hud_root.add_child(_interact_banner)

	# CENTER BOTTOM: close the vehicle's door, for as long as it stands open
	_door_btn = _make_button("[C]  ปิดประตูรถ", Color(0.80, 0.40, 0.06), 20)
	_door_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_door_btn.position = Vector2(-130, -318)
	_door_btn.custom_minimum_size = Vector2(260, 50)
	_door_btn.focus_mode = Control.FOCUS_NONE
	_door_btn.visible = false
	_door_btn.pressed.connect(func(): GameState.touch_door_pressed.emit())
	_hud_root.add_child(_door_btn)

	# BOTTOM LEFT (or TOP LEFT on Mobile): Vitals & Cargo Inventory Summary
	_vit_panel = PanelContainer.new()
	_vit_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vit_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.10, 0.17, 0.84), Color(0.35, 0.62, 0.85, 0.45), 12, 12))
	_vit_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_vit_panel.position = Vector2(18, -290)
	_vit_panel.custom_minimum_size = Vector2(330, 0)
	_vit_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hud_root.add_child(_vit_panel)

	var vroot := VBoxContainer.new()
	vroot.add_theme_constant_override("separation", 6)
	_vit_panel.add_child(vroot)

	var vgrid := GridContainer.new()
	vgrid.columns = 2
	vgrid.add_theme_constant_override("h_separation", 12)
	vgrid.add_theme_constant_override("v_separation", 6)
	vroot.add_child(vgrid)

	# About the explorer only. The vehicle's own gauges are at the control desk; the driver sees the two that matter for driving.
	_bar_warmth = _vital(vgrid, "ความอบอุ่น", Color(0.45, 0.86, 1.0), Color(0.32, 0.78, 0.98))
	_bar_hunger = _vital(vgrid, "ความอิ่ม", Color(0.98, 0.76, 0.48), Color(0.94, 0.58, 0.24))
	_bar_stamina = _vital(vgrid, "แรง (หมดต้องนอน)", Color(0.98, 0.90, 0.36), Color(0.95, 0.85, 0.22))
	_bar_health = _vital(vgrid, "บาดเจ็บ", Color(1.0, 0.62, 0.55), Color(0.92, 0.30, 0.26))
	_bar_armor = _vital(vgrid, "แบตชุดเกราะ", Color(0.45, 0.95, 0.90), Color(0.20, 0.80, 0.78))
	_bar_fuel = _vital(vgrid, "น้ำมันรถ", Color(0.98, 0.78, 0.28), Color(0.95, 0.68, 0.18))
	_bar_fuel.max_value = GameState.MAX_FUEL_TANK
	_bar_hull = _vital(vgrid, "สภาพรถ", Color(0.68, 0.92, 0.72), Color(0.42, 0.78, 0.52))

	# LIVE DRIVING HUD RADAR (Bottom-Right above Mode Card — shows Omega, Abandoned Stations, Crevasses!)
	_hud_radar_panel = PanelContainer.new()
	_hud_radar_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.02, 0.08, 0.12, 0.92), Color(0.20, 0.92, 0.72, 0.75), 12, 6))
	_hud_radar_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hud_radar_panel.position = Vector2(-248, -424)
	_hud_radar_panel.custom_minimum_size = Vector2(230, 214)
	_hud_radar_panel.visible = false
	var hud_radar := RadarDisplay.new()
	hud_radar.custom_minimum_size = Vector2(214, 200)
	_hud_radar_panel.add_child(hud_radar)
	_hud_root.add_child(_hud_radar_panel)

	# SLEEP TRANSITION FADE OVERLAY
	_sleep_overlay = ColorRect.new()
	_sleep_overlay.color = Color(0.02, 0.04, 0.08, 0.0)
	_sleep_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sleep_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sleep_overlay.visible = false
	_sleep_overlay.z_index = 60 # over subtitles, chips and hints
	var sc := CenterContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sleep_overlay.add_child(sc)
	_sleep_label = _make_label("กำลังนอนพักผ่อนในห้องนอน 3 ชั่วโมง... (+พลังงาน +ความอบอุ่น)", 26, Color(0.75, 0.92, 1.0), true)
	_sleep_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sc.add_child(_sleep_label)
	add_child(_sleep_overlay)

	# BOTTOM RIGHT: Mode, Speedometer & Camera Perspective Card (hidden when Mobile Touch buttons are active!)
	_mode_panel = PanelContainer.new()
	_mode_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.10, 0.17, 0.84), Color(0.88, 0.68, 0.22, 0.55), 12, 14))
	_mode_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_mode_panel.position = Vector2(-362, -198)
	_mode_panel.custom_minimum_size = Vector2(344, 180)
	_hud_root.add_child(_mode_panel)

	var mvb := VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 6)
	_mode_panel.add_child(mvb)

	_lbl_mode_title = _make_label("โหมดเดินเท้า", 20, Color(0.98, 0.84, 0.36), true)
	_lbl_speed_or_cam = _make_label("มุมมองบุคคลที่ 3 (Third-Person)", 15, Color(0.72, 0.92, 1.0), true)
	_lbl_controls_hint = _make_label("", 13, Color(0.82, 0.90, 0.96))
	_lbl_controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	mvb.add_child(_lbl_mode_title)
	mvb.add_child(_lbl_speed_or_cam)
	mvb.add_child(_lbl_controls_hint)

	# TOP-LEFT COMPACT TOUCH CONTROLS TOGGLE (Auto-ON on mobile/tablets, toggleable anytime!)
	_btn_touch_toggle = _make_button("ปุ่มสัมผัส: ปิด", Color(0.12, 0.24, 0.36, 0.85), 13)
	_btn_touch_toggle.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_btn_touch_toggle.position = Vector2(16, 14)
	_btn_touch_toggle.focus_mode = Control.FOCUS_NONE
	_btn_touch_toggle.pressed.connect(func():
		AudioManager.play_sfx("click")
		GameState.set_mobile_controls(not GameState.mobile_controls_enabled)
	)
	_hud_root.add_child(_btn_touch_toggle)
	var mb := _music_button(13)
	mb.position = Vector2(284, 14)
	_menu_btn = _make_button("เมนู  [Tab]", Color(0.16, 0.36, 0.54, 0.95), 13)
	_menu_btn.position = Vector2(186, 14)
	_menu_btn.focus_mode = Control.FOCUS_NONE
	_menu_btn.pressed.connect(open_menu)
	_hud_root.add_child(_menu_btn)
	NetworkManager.restart_asked.connect(_on_restart_asked)
	NetworkManager.restart_settled.connect(_on_restart_settled)
	_hud_root.add_child(mb)
	_armor_btn = _make_button("", Color(0.10, 0.36, 0.30, 0.9), 13)
	_armor_btn.position = Vector2(300, 50)
	_armor_btn.focus_mode = Control.FOCUS_NONE
	_armor_btn.pressed.connect(func(): GameState.touch_armor_pressed.emit())
	_hud_root.add_child(_armor_btn)
	_mark_music()

	# LIVE CO-OP CREW ROSTER HUD (Visible only in Multiplayer mode!)
	_coop_hud_panel = PanelContainer.new()
	_coop_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coop_hud_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.04, 0.12, 0.18, 0.86), Color(0.28, 0.88, 0.95, 0.75), 10, 10))
	_coop_hud_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_coop_hud_panel.position = Vector2(16, 60)
	_coop_hud_panel.custom_minimum_size = Vector2(275, 0)
	_coop_hud_panel.visible = false
	_coop_hud_lbl = _make_label("", 13, Color(0.84, 0.96, 1.0))
	_coop_hud_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coop_hud_panel.add_child(_coop_hud_lbl)
	_hud_root.add_child(_coop_hud_panel)

	# MULTI-TOUCH VIRTUAL JOYSTICK & MOBILE ACTION BUTTONS LAYER
	_mobile_controls = MobileControls.new()
	_mobile_controls.name = "MobileControls"
	_mobile_controls.prompt_banner = _interact_banner
	add_child(_mobile_controls)
	crew_ui = CrewUI.new()
	crew_ui.host = self
	add_child(crew_ui)
	control_panel = ControlPanel.new()
	control_panel.host = self
	add_child(control_panel)
	gun_view = GunView.new()
	gun_view.host = self
	add_child(gun_view)
	look_editor = LookEditor.new()
	look_editor.host = self
	add_child(look_editor) # last: nothing is drawn over it
	GameState.gun_wanted.connect(func(): gun_view.open(crew_ui.crew.cruiser.turret, false))
	GameState.desk_lost.connect(func(): control_panel.close())
	GameState.control_requested.connect(func():
		if GameState.phase == GameState.Phase.PLAYING and crew_ui.crew and crew_ui.player.sit_at_desk():
			control_panel.open(crew_ui.crew.cruiser.control))
	_apply_mobile_layout()

func _vital(grid: GridContainer, txt: String, ink: Color, fill: Color) -> ProgressBar:
	var l := _make_label(txt, 15, ink, true)
	var b := _make_bar(fill, 170.0, 15.0)
	b.set_meta("label", l)
	grid.add_child(l)
	grid.add_child(b)
	return b

static func vehicle_condition() -> float:
	return minf(GameState.hull_integrity, minf(GameState.engine_integrity, GameState.tire_integrity))

func _show_vital(b: ProgressBar, on: bool) -> void:
	b.visible = on
	b.get_meta("label").visible = on

func _refresh_coop_hud() -> void:
	if not _coop_hud_panel or not _coop_hud_lbl:
		return
	_coop_hud_panel.visible = NetworkManager.is_multiplayer and GameState.phase == GameState.Phase.PLAYING
	if not _coop_hud_panel.visible:
		return
	var phone := GameState.mobile_controls_enabled
	_coop_hud_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF if phone else TextServer.AUTOWRAP_WORD_SMART
	_coop_hud_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if phone else TextServer.OVERRUN_NO_TRIMMING
	if phone: # one line: a list would cover the messages on a small screen
		_coop_hud_lbl.text = "ออนไลน์ %d คน • ขับ: %s" % [maxi(1, NetworkManager.all_players.size()), NetworkManager.driver_name if NetworkManager.driver_name != "" else "ว่าง"]
		return
	var drv := NetworkManager.driver_name if NetworkManager.driver_name != "" else "ว่าง (ขึ้นขับได้!)"
	var lines: Array[String] = [
		"ออนไลน์ %d คน" % max(1, NetworkManager.all_players.size()),
		"คนขับตอนนี้: %s" % drv
	]
	for p in NetworkManager.all_players:
		if typeof(p) == TYPE_DICTIONARY:
			var nm := str(p.get("name", "Crew"))
			var tag := "กำลังขับรถ" if str(p.get("player_id", "")) == NetworkManager.driver_id else str(p.get("room_name", "ในรถ")).left(26)
			lines.append("• %s — %s" % [nm, tag])
	_coop_hud_lbl.text = "\n".join(lines)

func _place(c: Control, anchor: Vector2, r: Rect2, sc: float = 1.0) -> void:
	c.anchor_left = anchor.x; c.anchor_right = anchor.x
	c.anchor_top = anchor.y; c.anchor_bottom = anchor.y
	c.offset_left = r.position.x; c.offset_top = r.position.y
	c.offset_right = r.end.x; c.offset_bottom = r.end.y
	c.scale = Vector2(sc, sc)

func open_menu() -> void:
	# Everything that is not needed every minute, on buttons big enough for a thumb.
	var speeds := [["ช้า", 0.65], ["ปกติ", 1.0], ["เร็ว", 1.5]]
	var at := 1
	for i in 3:
		if is_equal_approx(speeds[i][1], GameState.look_speed): at = i
	var again := func(act: Callable) -> Callable:
		return func():
			act.call()
			open_menu()
	var view := "ในตัวละคร" if GameState.camera_view == GameState.CameraView.FIRST_PERSON else "จากด้านหลัง"
	GameState.panel_requested.emit("เมนู", "", [
		["เปลี่ยนตัวละคร: หน้าตา เพศ สีชุด", look_editor.open],
		["เริ่มเกมใหม่", _ask_new_game],
		["ออกจากเกม", _ask_exit],
		["มุมมอง: " + view, again.call(GameState.toggle_camera_view)],
		["ความเร็วกล้อง: " + str(speeds[at][0]), again.call(func(): GameState.set_look_speed(speeds[(at + 1) % 3][1]))],
		["ไฟ: " + ("เปิด" if GameState.headlights_on else "ปิด"), again.call(func(): GameState.touch_lights_pressed.emit())],
		["เพลง: " + ("เปิด" if GameState.music_on else "ปิด"), again.call(func(): GameState.set_music(not GameState.music_on))],
		["ภาพ: " + {"auto": "อัตโนมัติ", "sharp": "สวยสุด", "fast": "ลื่นสุด"}[GameState.picture], again.call(func(): GameState.set_picture({"auto": "sharp", "sharp": "fast", "fast": "auto"}[GameState.picture]))],
		["เสียงเดิน: " + ("เปิด" if GameState.steps_on else "ปิด"), again.call(func(): GameState.set_steps(not GameState.steps_on))],
		["ฮีตเตอร์รถ: ระดับ %d" % GameState.heater_level, again.call(GameState.cycle_heater)],
		["ยิงพลุ (เหลือ %d)" % GameState.flares, func(): GameState.touch_flare_pressed.emit()],
		["กลับไปเล่น", func(): pass],
	])

func _ask_new_game() -> void:
	var other := "polar" if GameState.vehicle == "rover" else "rover"
	var alone := NetworkManager.remote_players.is_empty()
	var go := func(k: String) -> void:
		if NetworkManager.is_multiplayer:
			NetworkManager.ask_restart(k)
			return
		GameState.choose_vehicle(k)
		GameState.request_restart.emit()
	GameState.panel_requested.emit("เริ่มเกมใหม่?", "เริ่มตั้งแต่ต้นที่ศูนย์วิจัย Alpha ของและระยะทางในรอบนี้จะหายไป" if alone else "เพื่อนออนไลน์ทุกคนต้องกดตกลงก่อน จึงจะเริ่มใหม่พร้อมกัน", [
		["เริ่มใหม่ รถคันเดิม", go.bind(GameState.vehicle)],
		["เริ่มใหม่ เปลี่ยนเป็น " + str(Vehicles.of(other)["name"]), go.bind(other)],
		["เล่นต่อ", func(): pass],
	])

func _ask_exit() -> void:
	GameState.panel_requested.emit("ออกจากเกม?", "เพื่อนยังเล่นต่อได้ และคุณกลับเข้ามาใหม่ได้ทุกเมื่อ" if NetworkManager.is_multiplayer else "กลับไปหน้าแรก เกมบันทึกให้แล้ว กลับมาเล่นต่อได้", [
		["ออกไปหน้าแรก", func(): GameState.exit_requested.emit()],
		["เล่นต่อ", func(): pass],
	])

var _asked: Array = [] # who wants to start over, and with which truck; shown as soon as no other panel is open

func _on_restart_asked(by: String, vehicle: String) -> void:
	_asked = [by, vehicle]
	AudioManager.play_sfx("radio_in", -6.0)

func _on_restart_settled(text: String) -> void:
	_asked = []
	if _vote_open:
		_vote_open = false
		crew_ui.close()
	if text != "" and GameState.phase != GameState.Phase.PLAYING:
		_end_reason.text = text

var _vote_open: bool = false

func _show_vote() -> void:
	if GameState.phase in [GameState.Phase.VICTORY, GameState.Phase.GAME_OVER]:
		if NetworkManager.asking():
			var v := NetworkManager.votes()
			_end_reason.text = "รอเพื่อนกดเล่นใหม่ให้ครบ (%d/%d คน)" % [v.x, v.y]
		elif not _asked.is_empty():
			_end_reason.text = "%s ขอเริ่มใหม่ กดปุ่ม เล่นใหม่อีกครั้ง เพื่อตกลง" % _asked[0]
		return
	if _asked.is_empty() or GameState.ui_modal or GameState.phase != GameState.Phase.PLAYING:
		return
	var by: String = _asked[0]
	var truck := str(Vehicles.of(Vehicles.clean(_asked[1]))["name"])
	_asked = []
	_vote_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var pick := func(yes: bool) -> void:
		_vote_open = false
		NetworkManager.answer_restart(yes)
		if yes:
			GameState.notify("ตกลงแล้ว รอเพื่อนคนอื่นให้ครบ", "good")
	GameState.panel_requested.emit("%s ขอเริ่มเกมใหม่" % by, "ถ้าทุกคนตกลง จะกลับไปเริ่มที่ศูนย์วิจัย Alpha พร้อมกันด้วยรถ " + truck, [
		["ตกลง เริ่มใหม่", pick.bind(true)],
		["ไม่ตกลง เล่นต่อ", pick.bind(false)],
	])

func _apply_mobile_layout() -> void:
	if not _coop_hud_panel:
		return
	_apply_ui_scale()
	var mob := GameState.mobile_controls_enabled
	var vs := get_viewport().get_visible_rect().size
	var tall := vs.x < vs.y
	_btn_touch_toggle.text = "ปุ่มสัมผัสมือถือ: เปิด" if mob else "ปุ่มสัมผัสมือถือ: ปิด"
	_btn_touch_toggle.visible = not GameState.is_mobile
	_menu_btn.visible = not mob
	_music_btns[-1].visible = not mob # on a phone it is in the menu
	_mode_panel.visible = not mob
	# MobileControls draws its own compact status, so the desktop panels step aside.
	_vit_panel.visible = not mob
	_top_panel.visible = not mob
	_lbl_interact_main.add_theme_font_size_override("font_size", 22 if mob else 18)
	_lbl_interact_sub.add_theme_font_size_override("font_size", 16 if mob else 13)
	_lbl_carry.add_theme_font_size_override("font_size", 18 if mob else 15)
	_coop_hud_lbl.add_theme_font_size_override("font_size", 16 if mob else 13)
	for l: Label in [_lbl_interact_main, _lbl_interact_sub, _lbl_carry]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if mob else TextServer.AUTOWRAP_OFF
	_interact_banner.grow_vertical = Control.GROW_DIRECTION_BEGIN if mob else Control.GROW_DIRECTION_END
	_carry_banner.grow_vertical = Control.GROW_DIRECTION_END
	if mob:
		var info := MobileControls.info_rect(vs)
		var mid_w := 440.0 if tall else clampf(vs.x - 640.0, 280.0, 440.0)
		_btn_touch_toggle.position = Vector2(14, 152)
		_place(_hud_radar_panel, Vector2.ZERO, Rect2(12, 252 if tall else 152, 230, 214), 0.58)
		_interact_banner.custom_minimum_size = Vector2(mid_w, 0)
		_carry_banner.custom_minimum_size = Vector2(mid_w, 0)
		_place(_interact_banner, Vector2(0.5, 1.0), Rect2(-mid_w * 0.5 - (0.0 if tall else 62.0), -440 if tall else -16, mid_w, 0))
		var toast_w := 440.0 if tall else info.size.x
		var toast_y := 304.0 if tall else info.end.y + 8.0
		var toast_x := 164.0 if tall else info.position.x
		_notif_box.custom_minimum_size = Vector2(toast_w, 0)
		_place(_notif_box, Vector2.ZERO, Rect2(toast_x, toast_y, toast_w, 0))
		_place(_carry_banner, Vector2(0.5, 0.5), Rect2(-mid_w * 0.5 + (0.0 if tall else 20.0), 20, mid_w, 0))
		_place(_avalanche_banner, Vector2(0.5, 0.38), Rect2(-240, 0, 480, 48))
		_place(_coop_hud_panel, Vector2(1.0, 0.0), Rect2(-276, 252 if tall else 144, 260, 0))
		_coop_hud_panel.custom_minimum_size = Vector2(260, 0)
	else:
		_btn_touch_toggle.position = Vector2(16, 14)
		_place(_vit_panel, Vector2(0.0, 1.0), Rect2(18, -18, 330, 0))
		_place(_hud_radar_panel, Vector2.ONE, Rect2(-248, -424, 230, 214))
		_interact_banner.custom_minimum_size = Vector2(560, 68)
		_carry_banner.custom_minimum_size = Vector2(520, 40)
		_notif_box.custom_minimum_size = Vector2(414, 0)
		_coop_hud_panel.custom_minimum_size = Vector2(275, 0)
		_place(_interact_banner, Vector2(0.5, 1.0), Rect2(-280, -124, 560, 68))
		_place(_carry_banner, Vector2(0.5, 1.0), Rect2(-260, -182, 520, 40))
		_place(_notif_box, Vector2(1.0, 0.0), Rect2(-430, 108, 414, 212))
		_place(_avalanche_banner, Vector2(0.5, 0.0), Rect2(-240, 112, 480, 48))
		_place(_coop_hud_panel, Vector2.ZERO, Rect2(16, 60, 275, 0))

## Keeps a whole card on a low screen, such as a phone held sideways.
func _fit_card(card: Control, what: Control, at_bottom: bool) -> void:
	var room := get_viewport().get_visible_rect().size.y - 16.0
	var k := clampf(room / maxf(card.size.y, 1.0), 0.6, 1.0)
	what.pivot_offset = Vector2(0, what.size.y) if at_bottom else Vector2(what.size.x * 0.5, 0.0 if k < 1.0 else what.size.y * 0.5)
	what.scale = Vector2.ONE * k

func _build_end_screen() -> void:
	_end_panel = Control.new()
	_end_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end_panel.visible = false
	add_child(_end_panel)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end_panel.add_child(center)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.10, 0.18, 0.92), Color(0.95, 0.78, 0.30, 0.8), 16, 28))
	card.custom_minimum_size = Vector2(620, 380)
	center.add_child(card)
	card.resized.connect(func(): _fit_card.call_deferred(card, center, false))
	center.resized.connect(func(): _fit_card.call_deferred(card, center, false))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	_end_title = _make_label("ภารกิจสำเร็จ!", 32, Color(0.45, 1.0, 0.72), true)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_reason = _make_label("", 20 if GameState.mobile_controls_enabled else 17, Color(0.92, 0.95, 1.0))
	_end_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_stats = _make_label("", 18 if GameState.mobile_controls_enabled else 15, Color(0.78, 0.88, 0.96))
	_end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var btn_retry := _make_button("  กลับไปศูนย์วิจัย Alpha (เล่นใหม่อีกครั้ง)  ", Color(0.74, 0.18, 0.18), 22 if GameState.mobile_controls_enabled else 18)
	if GameState.mobile_controls_enabled:
		btn_retry.custom_minimum_size.y = 76.0
	btn_retry.pressed.connect(func():
		AudioManager.play_sfx("click")
		GameState.request_restart.emit()
	)

	_btn_other = _make_button("", Color(0.16, 0.36, 0.54), 20 if GameState.mobile_controls_enabled else 15)
	if GameState.mobile_controls_enabled:
		_btn_other.custom_minimum_size.y = 64.0
	_btn_other.pressed.connect(func():
		AudioManager.play_sfx("click")
		GameState.choose_vehicle("polar" if GameState.vehicle == "rover" else "rover"))
	_mark_truck()

	vb.add_child(_end_title)
	vb.add_child(_end_reason)
	vb.add_child(_end_stats)
	_btn_reload = _make_button("  กลับไปจุดที่บันทึกล่าสุด  ", Color(0.14, 0.52, 0.36), 22 if GameState.mobile_controls_enabled else 18)
	if GameState.mobile_controls_enabled:
		_btn_reload.custom_minimum_size.y = 76.0
	_btn_reload.visible = false
	_btn_reload.pressed.connect(func():
		AudioManager.play_sfx("click")
		_btn_reload.disabled = true
		crew_ui.crew.get_parent().continue_journey())
	vb.add_child(_btn_reload)
	vb.add_child(btn_retry)
	vb.add_child(_btn_other)

func _on_phase_changed(new_phase: int) -> void:
	_title_panel.visible = (new_phase == GameState.Phase.TITLE)
	_hud_root.visible = (new_phase == GameState.Phase.PLAYING)
	_end_panel.visible = (new_phase == GameState.Phase.GAME_OVER or new_phase == GameState.Phase.VICTORY)
	_refresh_coop_hud()
	if new_phase == GameState.Phase.VICTORY:
		SaveGame.clear()
	if new_phase != GameState.Phase.PLAYING:
		_offer_saved()

	if new_phase == GameState.Phase.VICTORY:
		_end_title.text = "ถึงศูนย์วิจัย STATION OMEGA สำเร็จ!"
		_end_title.add_theme_color_override("font_color", Color(0.42, 1.0, 0.72))
		_end_reason.text = "คุณนำรถฝ่าพายุหิมะ หุบเหว และหิมะถล่มข้ามทวีปได้อย่างปลอดภัย!"
		_update_end_stats()
	elif new_phase == GameState.Phase.GAME_OVER:
		_end_title.text = "ภารกิจล้มเหลวกลางทวีปแอนตาร์กติกา"
		_end_title.add_theme_color_override("font_color", Color(1.0, 0.36, 0.32))
		_end_reason.text = GameState.game_over_reason
		_update_end_stats()

func _update_end_stats() -> void:
	var mins := int(GameState.expedition_elapsed_sec) / 60
	var secs := int(GameState.expedition_elapsed_sec) % 60
	_end_stats.text = (
		"ระยะทางขับขี่รวม: %.0f เมตร  |  เวลาเดินทาง: %02d:%02d\n" +
		"ฝ่าพายุหิมะ: %d ครั้ง  |  หลบหิมะถล่ม: %d ครั้ง\n" +
		"เก็บจุดเสบียง: %d จุด  |  ซ่อมแซมรถ: %d ครั้ง\n" +
		"จัดการสัตว์ร้าย: %d ตัว  |  เพื่อนร่วมทีมที่สูญเสีย: %d คน\n%s"
	) % [
		GameState.distance_traveled, mins, secs,
		GameState.storms_survived, GameState.avalanches_dodged,
		GameState.caches_scavenged, GameState.repairs_made,
		GameState.creatures_killed, GameState.crew_lost, Missions.I.summary() if Missions.I else ""
	]

func _on_avalanche_warning(active: bool) -> void:
	_avalanche_banner.visible = active

func _coop_ready() -> void:
	_btn_coop.disabled = not world_ready
	_btn_coop.text = COOP_TEXT
	_coop_status_lbl.visible = false

var _fade: Tween

func _curtain(words: String, col: Color) -> void:
	if _fade: _fade.kill()
	_sleep_label.text = words
	_sleep_overlay.visible = true
	_sleep_overlay.color = col
	_sleep_overlay.modulate.a = 1.0
	_sleep_label.add_theme_font_size_override("font_size", 24)

func _on_player_down(reason: String) -> void:
	_curtain(reason + "\n\nกำลังพาคุณกลับมา รอสักครู่", Color(0.16, 0.01, 0.02, 0.0))
	_fade = create_tween()
	_fade.tween_property(_sleep_overlay, "color:a", 0.93, 0.8)

func _on_woke_up(words: String) -> void:
	# Eyes open slowly
	_curtain(words, Color(0.0, 0.0, 0.0, 1.0))
	_fade = create_tween()
	_fade.tween_interval(1.1)
	_fade.tween_property(_sleep_overlay, "modulate:a", 0.0, 1.6).set_ease(Tween.EASE_IN)
	_fade.tween_callback(func():
		_sleep_overlay.visible = false
		_sleep_overlay.modulate.a = 1.0)

func _mark_music() -> void:
	var on := GameState.music_on
	for b in _music_btns:
		b.text = ("เพลง: เปิด" if on else "เพลง: ปิด") + ("" if b == _music_btns[0] or GameState.is_mobile else "  [M]")

var _music_btns: Array[Button] = []
var _armor_btn: Button
var _bar_armor: ProgressBar
var _menu_btn: Button

func _music_button(size: int) -> Button:
	var b := _make_button("", Color(0.20, 0.26, 0.42, 0.9), size)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		AudioManager.play_sfx("click")
		GameState.set_music(not GameState.music_on))
	_music_btns.append(b)
	return b

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M and GameState.phase == GameState.Phase.PLAYING and not GameState.ui_modal:
		GameState.set_music(not GameState.music_on)

func _on_sleep_transition(hours: float) -> void:
	if _fade: _fade.kill()
	_sleep_overlay.modulate.a = 1.0
	_sleep_overlay.color = Color(0.02, 0.04, 0.08, 0.0)
	_sleep_label.text = "กำลังนอนพักผ่อนในห้องนอน %.0f ชั่วโมง... (+พลังงาน +ความอบอุ่น)" % hours
	_sleep_overlay.visible = true
	_sleep_overlay.color.a = 0.0
	var tw := create_tween()
	tw.tween_property(_sleep_overlay, "color:a", 0.92, 0.45)
	tw.tween_interval(0.95)
	tw.tween_property(_sleep_overlay, "color:a", 0.0, 0.55)
	tw.tween_callback(func(): _sleep_overlay.visible = false)

func _on_interact_prompt(vis: bool, prompt_text: String, sub_text: String) -> void:
	_interact_banner.visible = vis
	if vis:
		_lbl_interact_main.text = prompt_text.replace("[E] ", "") if GameState.mobile_controls_enabled else prompt_text
		_lbl_interact_sub.text = sub_text

func _without_emoji(text: String) -> String:
	# Notices from the co-op server start with emoji, which the game fonts cannot draw.
	var out := ""
	for i in range(text.length()):
		var c := text.unicode_at(i)
		if c < 0x2600 or (c > 0x27BF and c < 0x1F000 and c != 0xFE0F):
			out += text[i]
	return out.strip_edges()

func _on_notification(text: String, kind: String) -> void:
	var border_col := Color(0.35, 0.72, 0.95)
	if kind == "good": border_col = Color(0.32, 0.92, 0.58)
	elif kind == "warn": border_col = Color(0.98, 0.76, 0.24)
	elif kind == "danger": border_col = Color(1.0, 0.28, 0.24)

	var toast := PanelContainer.new()
	toast.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.10, 0.17, 0.88), border_col, 8, 10))
	var lbl := _make_label(_without_emoji(text), 17 if GameState.mobile_controls_enabled else 14, Color(0.96, 0.98, 1.0))
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.add_child(lbl)
	_notif_box.add_child(toast)

	# Take the oldest out of the box right away: queue_free() alone only acts at the end of the
	# frame, so the count would never drop and this loop would hang the game.
	var keep := 2 if GameState.mobile_controls_enabled else 4
	while _notif_box.get_child_count() > keep:
		var oldest := _notif_box.get_child(0)
		_notif_box.remove_child(oldest)
		oldest.queue_free()

	var tw := toast.create_tween() # ends together with the toast
	tw.tween_interval(5.5)
	tw.tween_property(toast, "modulate:a", 0.0, 0.6)
	tw.tween_callback(toast.queue_free)

var _frost_cur: float = 0.0
var _hud_tick: float = 0.0
var _last_weather_col_key: int = -1
var _vit_vis_mask: int = -1
var _last_hud_mode: int = -1
var _last_hud_cam: int = -1

func _set_lbl(lbl: Label, txt: String) -> void:
	if lbl.text != txt:
		lbl.text = txt

func _process(delta: float) -> void:
	_show_vote()
	var cold_factor := clampf((45.0 - GameState.crew_warmth) / 45.0, 0.0, 1.0)
	var storm_frost := GameState.storm_intensity * (0.35 if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE else 0.10)
	var target_frost := clampf(maxf(cold_factor * 0.75, storm_frost), 0.0, 0.85)
	if GameState.phase != GameState.Phase.PLAYING:
		target_frost = 0.0
	if _frost_rect and _frost_rect.material is ShaderMaterial:
		if absf(_frost_cur - target_frost) > 0.001 or _frost_cur > 0.004:
			_frost_cur = lerpf(_frost_cur, target_frost, minf(1.0, delta * 3.0))
			if _frost_cur < 0.004 and target_frost <= 0.004:
				_frost_cur = 0.0
			var show_frost := _frost_cur > 0.004
			_frost_rect.visible = show_frost
			if show_frost:
				(_frost_rect.material as ShaderMaterial).set_shader_parameter("frost_amount", _frost_cur)
		elif _frost_rect.visible:
			_frost_rect.visible = false

	if GameState.phase == GameState.Phase.PLAYING:
		_update_hud(delta)

func _update_hud(delta: float = 0.0) -> void:
	# Seen from behind, the dot would sit on the explorer's own head: only show it to aim a gun.
	_crosshair.visible = GameState.player_mode != GameState.PlayerMode.DRIVING and (GameState.camera_view == GameState.CameraView.FIRST_PERSON or GameState.is_aiming) and GameState.aim_amount < 0.4
	if _avalanche_banner.visible:
		_avalanche_banner.modulate.a = 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.015)

	var driving := GameState.player_mode == GameState.PlayerMode.DRIVING
	var at_wheel := driving and GameState.camera_view == GameState.CameraView.FIRST_PERSON
	_hud_radar_panel.visible = driving and not at_wheel
	_mode_panel.visible = not at_wheel and not GameState.mobile_controls_enabled and not (GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and GameState.weapon_slot >= 0)
	_door_btn.visible = GameState.cruiser_door_open and not GameState.mobile_controls_enabled and (GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE or GameState.player_world_pos.distance_to(GameState.vehicle_pos) < 9.0)
	var on_foot := GameState.player_mode != GameState.PlayerMode.DRIVING
	_armor_btn.visible = not GameState.mobile_controls_enabled and on_foot and (GameState.armor != 0 or GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER)
	if _armor_btn.visible:
		var arm_txt := ("ถอดชาร์จ  [X]" if GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER else "ถอดชุดเกราะ  [X]") if GameState.armor == 1 else "ใส่ชุดเกราะ  [X]"
		if _armor_btn.text != arm_txt:
			_armor_btn.text = arm_txt
	_carry_banner.visible = (GameState.carrying_type != "")
	if _carry_banner.visible:
		_set_lbl(_lbl_carry, "ถือ %d/%d: %s%s" % [GameState.carried.size(), GameState.MAX_CARRY, GameState.carrying_label, "" if GameState.mobile_controls_enabled else "  •  [G] วางลงพื้น"])

	_hud_tick -= delta
	var mode_changed := GameState.player_mode != _last_hud_mode or GameState.camera_view != _last_hud_cam
	if _hud_tick > 0.0 and not mode_changed:
		return
	_hud_tick = 0.10
	_last_hud_mode = GameState.player_mode
	_last_hud_cam = GameState.camera_view

	if GameState.mobile_controls_enabled and get_viewport().get_visible_rect().size.x > get_viewport().get_visible_rect().size.y:
		# Leave room for the companions above the small radar.
		var crowded := crew_ui.crew != null and not crew_ui.crew.team().is_empty()
		var want_y := 200.0 if crowded else 152.0
		if _hud_radar_panel.position.y != want_y:
			_hud_radar_panel.position.y = want_y
			_hud_radar_panel.scale = Vector2.ONE * (0.42 if crowded else 0.58)

	if _top_panel.visible:
		_set_lbl(_lbl_location, "ตำแหน่ง: " + GameState.current_room_name)
		_set_lbl(_lbl_distance, "Station Omega อีก %.0f ม. (%.0f%%)" % [
			GameState.distance_remaining,
			clampf((1.0 - GameState.distance_remaining / absf(GameState.DESTINATION_Z)) * 100.0, 0.0, 100.0)
		])
		_progress_bar.value = absf(GameState.DESTINATION_Z) - GameState.distance_remaining

		var hr := int(floor(GameState.time_of_day)) % 24
		var mn := int(floor((GameState.time_of_day - floor(GameState.time_of_day)) * 60.0)) % 60
		var dn_lbl := GameState.get_day_night_label()
		var w_names: Array[String] = ["ช่วงสงบ • ฟ้าโปร่ง", "หิมะโปรย", "พายุหิมะรุนแรง!!", "ช่วงสงบ • แสงเหนือ Aurora"]
		_set_lbl(_lbl_weather, "%02d:%02d (%s) • %s" % [hr, mn, dn_lbl, w_names[GameState.weather]])
		var night_bit := 1 if GameState.is_night_time() else 0
		var w_key := GameState.weather * 2 + night_bit
		if w_key != _last_weather_col_key:
			_last_weather_col_key = w_key
			var w_cols: Array[Color] = [
				Color(1.0, 0.94, 0.68) if night_bit == 0 else Color(0.72, 0.86, 1.0),
				Color(0.76, 0.86, 0.98),
				Color(1.0, 0.42, 0.35),
				Color(0.36, 1.0, 0.74)
			]
			_lbl_weather.add_theme_color_override("font_color", w_cols[GameState.weather])
		_set_lbl(_lbl_temps, "นอก %.0f°C | ในรถ %+.0f°C" % [GameState.outside_temp, GameState.cabin_temp])

	if _vit_panel.visible:
		_bar_warmth.value = GameState.crew_warmth
		_bar_hunger.value = GameState.crew_hunger
		_bar_stamina.value = GameState.crew_stamina
		_bar_health.value = GameState.crew_health
		_bar_fuel.value = GameState.fuel
		_bar_hull.value = vehicle_condition()
		var show_hp := GameState.crew_health < 98.5
		_bar_armor.value = GameState.armor_power
		var vmask := (1 if show_hp else 0) | (2 if driving else 0) | (4 if GameState.armor != 0 else 0)
		if vmask != _vit_vis_mask:
			_vit_vis_mask = vmask
			_show_vital(_bar_health, show_hp)
			_show_vital(_bar_armor, GameState.armor != 0)
			_show_vital(_bar_fuel, driving)
			_show_vital(_bar_hull, driving)
			_vit_panel.size.y = 0.0
		if not GameState.mobile_controls_enabled:
			var want_scale := Vector2.ONE * (0.72 if at_wheel else 1.0)
			if _vit_panel.scale != want_scale or _vit_panel.pivot_offset.y != _vit_panel.size.y:
				_vit_panel.pivot_offset = Vector2(0.0, _vit_panel.size.y)
				_vit_panel.scale = want_scale
		elif _vit_panel.pivot_offset != Vector2.ZERO:
			_vit_panel.pivot_offset = Vector2.ZERO

	if _mode_panel.visible:
		var cam_str := "มุมมองบุคคลที่ 1 (1st-Person)" if GameState.camera_view == GameState.CameraView.FIRST_PERSON else "มุมมองบุคคลที่ 3 (3rd-Person)"
		if GameState.player_mode == GameState.PlayerMode.DRIVING:
			_set_lbl(_lbl_mode_title, "ขับรถ: %.0f กม./ชม.%s" % [absf(GameState.current_speed_kmh), " [เกียร์ต่ำ]" if GameState.low_gear else ""])
			_set_lbl(_lbl_speed_or_cam, cam_str + "  ([V] สลับ)")
			var ht_names: Array[String] = ["ปิด", "ต่ำ", "กลาง", "สูง"]
			_set_lbl(_lbl_controls_hint, "WASD: ขับ | Shift: เกียร์ต่ำ | Space: เบรก | E: ลุกเดินในรถ\n[H] ฮีตเตอร์: %s | [L] ไฟ: %s | [F] ยิงพลุ (%d) | [G] ปืนรถ" % [
				ht_names[GameState.heater_level], "เปิด" if GameState.headlights_on else "ปิด", GameState.flares
			])
		elif GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER:
			_set_lbl(_lbl_mode_title, "เดินในรถ " + str(Vehicles.of(GameState.vehicle)["name"]))
			_set_lbl(_lbl_speed_or_cam, cam_str + "  ([V] สลับ)")
			_set_lbl(_lbl_controls_hint, "WASD: เดิน | E: โต้ตอบ/คุย | C: เปิด/ปิดประตู | T: ทีม | X: เกราะ\n" + ("หน้าไปหลัง: ขับรถ/เรดาร์/ตู้ปืน/ครัว/เก็บของ/นอน" if GameState.vehicle == "rover" else "ชั้น 1: เครื่อง/ตู้ปืน/ครัว/พยาบาล/เสบียง | ชั้น 2: ขับรถ/แผนที่/ควบคุม/นอน"))
		else:
			_set_lbl(_lbl_mode_title, "เดินเท้าสำรวจ (On Foot)")
			_set_lbl(_lbl_speed_or_cam, cam_str + "  ([V] สลับ)")
			_set_lbl(_lbl_controls_hint, "WASD: เดิน | Shift: วิ่ง | E: โต้ตอบ/คุย/หยิบ | C: ประตูรถ | T: ทีม\nคลิกซ้าย: ยิง | คลิกขวา: เล็ง | 1 2 3: ปืนยาว/ปืนสั้น/มีด | R: บรรจุ | G: วางของ | X: เกราะ")
