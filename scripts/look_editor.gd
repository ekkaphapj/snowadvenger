extends Control
class_name LookEditor
## The changing room: sex, face, hairstyle, hair colour and suit colour, with a live figure to look at.

var host: GameUI

var _look: Dictionary
var _view: SubViewport
var _stand: Node3D
var _figure: Node3D
var _picture: TextureRect
var _camera: Camera3D
var _values: Dictionary = {}
var _swatches: Dictionary = {}
var _boxes: BoxContainer
var _panel: PanelContainer
var _turn: float = 0.35
var _dragging := false
var _cancel: Button
var _playing := false # opened from the menu in the middle of a game
var _close: float = 0.0 # 0 = whole figure, 1 = the face

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.07, 0.12, 0.94)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	resized.connect(_arrange)
	GameState.phase_changed.connect(func(_p): # the expedition ended, or everybody starts over
		if visible and _playing: _leave())

func open() -> void:
	if _view == null:
		_build()
	_look = NetworkManager.look.duplicate()
	_cancel.visible = NetworkManager.look_chosen
	_playing = GameState.phase == GameState.Phase.PLAYING
	if _playing: # the walking and shooting keys rest meanwhile
		GameState.ui_modal = true
		GameState.fire_held = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	visible = true
	_close = 0.0
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_arrange()
	_refresh()

func _finish(keep: bool) -> void:
	AudioManager.play_sfx("victory" if keep else "click", -10.0)
	var changed := _look != NetworkManager.look
	if (keep and changed) or not NetworkManager.look_chosen:
		NetworkManager.set_look(_look)
	if keep and changed and _playing:
		GameState.notify("เปลี่ยนตัวละครแล้ว" + (" เพื่อนในห้องเห็นเหมือนกัน" if NetworkManager.is_multiplayer else ""), "good")
	_leave()

func _leave() -> void:
	visible = false
	_dragging = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if not _playing:
		return
	_playing = false
	GameState.ui_modal = false
	if not GameState.mobile_controls_enabled and GameState.phase == GameState.Phase.PLAYING and GameState.player_mode != GameState.PlayerMode.DRIVING:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_TAB]:
		_finish(false)
		get_viewport().set_input_as_handled()

func _build() -> void:
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.size = Vector2i(420, 640)
	add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.70, 0.78, 0.90)
	env.environment.ambient_light_energy = 0.75
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, 28, 0)
	sun.light_energy = 0.85
	sun.light_color = Color(1.0, 0.96, 0.9)
	_view.add_child(sun)
	_stand = Node3D.new()
	_view.add_child(_stand)
	_camera = Camera3D.new()
	_camera.fov = 30.0
	_view.add_child(_camera)

	_boxes = BoxContainer.new()
	_boxes.add_theme_constant_override("separation", 14)
	add_child(_boxes)
	_picture = TextureRect.new()
	_picture.texture = _view.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picture.mouse_filter = Control.MOUSE_FILTER_STOP
	_picture.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton:
			_dragging = e.pressed
		elif e is InputEventMouseMotion and _dragging:
			_turn += e.relative.x * 0.012)
	_boxes.add_child(_picture)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", host._panel_style(Color(0.05, 0.10, 0.17, 0.95), Color(0.95, 0.70, 0.25, 0.8), 14, 16))
	_boxes.add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(vb)
	vb.add_child(host._make_label("แต่งตัวนักสำรวจของคุณ", 24, Color(1.0, 0.88, 0.45), true))
	var sexes := HBoxContainer.new()
	sexes.add_theme_constant_override("separation", 8)
	vb.add_child(sexes)
	for g in [["m", "ผู้ชาย"], ["f", "ผู้หญิง"]]:
		var b := host._make_button(g[1], Color(0.16, 0.36, 0.54), 20)
		b.custom_minimum_size = Vector2(0, 54)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_look["g"] = g[0]
			_changed(0.6))
		sexes.add_child(b)
		_values[g[0]] = b
	_row(vb, "face", "หน้าตา", Looks.FACES, 1.0)
	_row(vb, "hair", "ทรงผม", 6, 1.0)
	_colors(vb, "hc", "สีผม", Looks.HAIR_COLORS, 1.0)
	_colors(vb, "suit", "สีชุด", Looks.SUIT_COLORS, 0.0)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	vb.add_child(bottom)
	_cancel = host._make_button("ยกเลิก", Color(0.30, 0.34, 0.40), 19)
	_cancel.custom_minimum_size = Vector2(100, 60)
	_cancel.pressed.connect(_finish.bind(false))
	bottom.add_child(_cancel)
	var dice := host._make_button("สุ่ม", Color(0.34, 0.26, 0.50), 19)
	dice.custom_minimum_size = Vector2(84, 60)
	dice.pressed.connect(func():
		_look = {"g": ["m", "f"].pick_random(), "face": randi() % Looks.FACES, "hair": randi() % 6, "hc": randi() % Looks.HAIR_COLORS.size(), "suit": randi() % Looks.SUIT_COLORS.size()}
		_changed(0.0))
	bottom.add_child(dice)
	var ok := host._make_button("ใช้ตัวละครนี้", Color(0.14, 0.56, 0.38), 22)
	ok.custom_minimum_size = Vector2(0, 60)
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok.pressed.connect(_finish.bind(true))
	bottom.add_child(ok)

func _row(parent: Node, key: String, label: String, count: int, zoom: float) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	var l := host._make_label(label, 18)
	l.custom_minimum_size = Vector2(72, 0)
	h.add_child(l)
	for d in [-1, 1]:
		var b := host._make_button("<" if d < 0 else ">", Color(0.16, 0.44, 0.68), 24)
		b.custom_minimum_size = Vector2(64, 52)
		b.pressed.connect(func():
			_look[key] = posmod(int(_look[key]) + d, count)
			_changed(zoom))
		if d > 0:
			var v := host._make_label("", 19, Color.WHITE, true)
			v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(v)
			_values[key] = v
		h.add_child(b)

func _colors(parent: Node, key: String, label: String, list: Array, zoom: float) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	parent.add_child(h)
	var l := host._make_label(label, 18)
	l.custom_minimum_size = Vector2(72, 0)
	h.add_child(l)
	_swatches[key] = []
	for i in range(list.size()):
		var b := Button.new()
		b.custom_minimum_size = Vector2(38, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			_look[key] = i
			_changed(zoom))
		h.add_child(b)
		_swatches[key].append(b)

func _changed(zoom: float) -> void:
	AudioManager.play_sfx("click", -8.0)
	_close = zoom
	_refresh()

func _refresh() -> void:
	if _figure:
		_stand.remove_child(_figure)
		_figure.queue_free()
	_figure = Looks.build(_look)
	_stand.add_child(_figure)
	Looks.add_animations(_figure, _look["g"]).play("idle")
	_values["face"].text = "แบบที่ %d" % (int(_look["face"]) + 1)
	_values["hair"].text = Looks.HAIR_STYLES[_look["g"]][_look["hair"]]
	for g in ["m", "f"]:
		_values[g].modulate = Color.WHITE if _look["g"] == g else Color(0.62, 0.66, 0.72)
		_values[g].add_theme_color_override("font_color", Color(1.0, 0.9, 0.5) if _look["g"] == g else Color(0.85, 0.9, 0.95))
	for key in _swatches:
		var list: Array = Looks.HAIR_COLORS if key == "hc" else Looks.SUIT_COLORS
		for i in range(list.size()):
			var on: bool = int(_look[key]) == i
			var sb := StyleBoxFlat.new()
			var c: Color = list[i]
			sb.bg_color = c if key == "suit" else Color(minf(c.r * 1.6, 1.0), minf(c.g * 1.6, 1.0), minf(c.b * 1.6, 1.0))
			sb.set_corner_radius_all(9)
			sb.set_border_width_all(4 if on else 1)
			sb.border_color = Color.WHITE if on else Color(1, 1, 1, 0.25)
			for st in ["normal", "hover", "pressed"]:
				_swatches[key][i].add_theme_stylebox_override(st, sb)

func _arrange() -> void:
	if _boxes == null or not visible:
		return
	var tall := size.x < size.y
	_boxes.vertical = tall
	_boxes.position = Vector2(14, 10)
	_boxes.size = size - Vector2(28, 20)
	_panel.custom_minimum_size = Vector2(0 if tall else minf(470.0, size.x * 0.54), 0)
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER if not tall else Control.SIZE_SHRINK_END

func _process(delta: float) -> void:
	if not visible or _view == null:
		return
	var box := _picture.size * get_window().content_scale_factor
	var want := Vector2i(clampi(int(box.x), 120, 900), clampi(int(box.y), 160, 1200))
	if (_view.size - want).length() > 3:
		_view.size = want
	if not _dragging:
		_turn = lerpf(_turn, sin(Time.get_ticks_msec() * 0.0006) * 0.7, minf(1.0, delta * 0.7))
	_stand.rotation.y = _turn
	var aim := Vector3(0, lerpf(0.92, 1.60 if _look["g"] == "f" else 1.67, _close), 0)
	var far := lerpf(3.9, 1.35, _close)
	if _view.size.x < _view.size.y * 0.5:
		far *= 1.35
	_camera.position = _camera.position.lerp(aim + Vector3(0, 0.05, far), minf(1.0, delta * 6.0)) if _camera.position != Vector3.ZERO else aim + Vector3(0, 0.05, far)
	_camera.look_at(Vector3(0, _camera.position.y - 0.05, 0))
