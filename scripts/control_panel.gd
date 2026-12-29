class_name ControlPanel
extends Control
## Sitting at the console: the four cameras, the gauges, and buttons for the pump, repairs and lights.
## At the rover's desk there are four pages: cameras, radar, the building alongside, and the radio.

var host: GameUI
var room: ControlRoom

var _feeds: Array[TextureRect] = []
var _side: VBoxContainer
var _bars: Array = []
var _info: Label
var _fuel: Button
var _fix: Button
var _heat: Button
var _lamp: Button
var _close: Button
var _font: Font
var _tabs: HBoxContainer
var _page: String = "cams"
var _scope: ScanDisplay
var _radio: VBoxContainer
var _radio_grid: GridContainer
var _radio_log: Label
var _radio_words: Array[String] = []
var _radio_keys: String = ""
var _made_for: ControlRoom

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_font = load("res://assets/fonts/ui_bold.ttf")
	resized.connect(_arrange)
	GameState.phase_changed.connect(func(_p): close())
	GameState.player_mode_changed.connect(func(_m): close())
	GameState.chat_line.connect(func(who: String, txt: String, _f: bool): _heard(who + ": " + txt))
	GameState.notification_added.connect(func(txt: String, _k: String):
		if visible: _heard(txt))

func open(r: ControlRoom) -> void:
	room = r
	if _made_for != r: # the other truck has another desk
		for n in get_children():
			remove_child(n)
			n.queue_free()
		_feeds.clear()
		_bars.clear()
		_build()
		_made_for = r
	_show_page("radar" if room.radar else "cams")
	room.panel_open = true
	visible = true
	GameState.ui_modal = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_arrange()

func close() -> void:
	if not visible:
		return
	visible = false
	room.panel_open = false
	host.crew_ui.player.leave_desk()
	GameState.ui_modal = false
	if not GameState.mobile_controls_enabled and GameState.phase == GameState.Phase.PLAYING and GameState.player_mode != GameState.PlayerMode.DRIVING:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build() -> void:
	var back := ColorRect.new()
	back.color = Color(0.015, 0.03, 0.05, 0.97)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	for i in range(4):
		var t := TextureRect.new()
		t.texture = room.views[i].get_texture()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.clip_contents = true
		add_child(t)
		_feeds.append(t)
		var over := Marks.new()
		over.panel = self
		over.index = i
		over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		t.add_child(over)
	if room.radar:
		_build_pages()
	_build_tabs()
	_side = VBoxContainer.new()
	_side.add_theme_constant_override("separation", 7)
	add_child(_side)
	var fs := 19 if GameState.mobile_controls_enabled else 18
	for r in ControlRoom.rows():
		var row := HBoxContainer.new()
		var a: Label = host._make_label(r[0], fs, Color(0.85, 0.92, 0.97), true)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b: Label = host._make_label("", fs, Color.WHITE, true)
		row.add_child(a)
		row.add_child(b)
		_side.add_child(row)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 10)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(1, 1, 1, 0.12)
		bg.set_corner_radius_all(4)
		var fill := StyleBoxFlat.new()
		fill.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		_side.add_child(bar)
		_bars.append([b, bar, fill])
	_info = host._make_label("", fs - 2, Color(0.75, 0.88, 0.96))
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_side.add_child(_info)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_side.add_child(grid)
	_fuel = _button(grid, Color(0.72, 0.42, 0.06), func(): GameState.refuel_from_reserve())
	_fix = _button(grid, Color(0.12, 0.44, 0.62), func(): GameState.repair_smart())
	_heat = _button(grid, Color(0.62, 0.22, 0.12), func(): GameState.cycle_heater())
	_lamp = _button(grid, Color(0.36, 0.38, 0.14), func(): GameState.toggle_headlights())
	_close = _button(_side, Color(0.28, 0.33, 0.40), close)
	_close.text = "ลุกจากห้องควบคุม"

func _build_pages() -> void:
	_scope = ScanDisplay.new()
	_scope.room = room
	_scope.clip_contents = true
	add_child(_scope)
	_radio = VBoxContainer.new()
	_radio.add_theme_constant_override("separation", 8)
	add_child(_radio)
	_radio_log = host._make_label("", 18, Color(0.80, 0.95, 0.88))
	_radio_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_radio_log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_radio_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_radio_log.clip_text = true
	_radio.add_child(_radio_log)
	_radio_grid = GridContainer.new()
	_radio_grid.columns = 2
	_radio_grid.add_theme_constant_override("h_separation", 8)
	_radio_grid.add_theme_constant_override("v_separation", 8)
	_radio.add_child(_radio_grid)

func _build_tabs() -> void:
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	add_child(_tabs)
	for t in ([["cams", "กล้อง"], ["radar", "เรดาร์"], ["scan", "สแกนตึก"], ["radio", "วิทยุ"]] if room.radar else []) + [["guns", "ปืนรถ"]]:
		var b := _button(_tabs, Color(0.14, 0.26, 0.30) if t[0] != "guns" else Color(0.60, 0.20, 0.10), _show_page.bind(t[0]) if t[0] != "guns" else _to_guns)
		b.text = t[1]
		b.set_meta("page", t[0])

## Up to the gun on the roof, and back to this desk afterwards.
func _to_guns() -> void:
	if room.cruiser.turret == null or room.cruiser.turret.friend_name() != "":
		GameState.notify("เพื่อนกำลังใช้ปืนรถอยู่", "warn")
		return
	visible = false
	room.panel_open = false
	host.gun_view.open(room.cruiser.turret, true)

func _show_page(id: String) -> void:
	_page = id
	if room:
		room.feeds_open = id == "cams"
	for f in _feeds:
		f.visible = id == "cams"
	if room.radar:
		_scope.visible = id in ["radar", "scan"]
		_scope.mode = id
		_radio.visible = id == "radio"
		for b in _tabs.get_children().filter(func(o): return o.get_meta("page") != "guns"):
			b.modulate = Color(1.35, 1.25, 0.75) if b.get_meta("page") == id else Color(0.80, 0.85, 0.88)
	_radio_keys = ""

func _heard(txt: String) -> void:
	_radio_words.append(txt)
	while _radio_words.size() > 6:
		_radio_words.pop_front()
	if _radio_log:
		_radio_log.text = "\n".join(_radio_words)

func _fill_radio() -> void:
	# Rebuilt when somebody leaves or comes aboard.
	var opt := Radio.options(room.cruiser.crew)
	var keys := ",".join(opt.map(func(o): return str(o[0])))
	if keys == _radio_keys:
		return
	_radio_keys = keys
	for n in _radio_grid.get_children():
		_radio_grid.remove_child(n)
		n.queue_free()
	for o in opt:
		var b := _button(_radio_grid, o[2], o[1])
		b.text = o[0]
	_arrange()

func _button(p: Control, c: Color, act: Callable) -> Button:
	var b: Button = host._make_button("", c, 18)
	b.custom_minimum_size = Vector2(0, 50)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.pressed.connect(func():
		AudioManager.play_sfx("click")
		act.call())
	p.add_child(b)
	return b

func _arrange() -> void:
	if _side == null or not visible:
		return
	var m := 12.0
	var tall := size.x < size.y
	var touch := GameState.is_mobile or GameState.mobile_controls_enabled
	var fs := (27 if tall else 18) if touch else 18
	_side.add_theme_constant_override("separation", (12 if tall else 3) if touch else 7)
	for l in _side.find_children("*", "Label", true, false):
		l.add_theme_font_size_override("font_size", fs - (2 if l == _info else 0))
	for b in _side.find_children("*", "Button", true, false):
		b.custom_minimum_size.y = (84.0 if tall else 46.0) if touch else 50.0
		b.add_theme_font_size_override("font_size", (28 if tall else 19) if touch else 18)
	for r in _bars:
		r[1].custom_minimum_size.y = (16.0 if tall else 8.0) if touch else 10.0
	var area := Rect2(m, m, size.x - m * 2.0, size.y * 0.40) if tall else Rect2(m, m, size.x - minf(400.0, size.x * 0.40) - m * 3.0, size.y - m * 2.0)
	var th := (72.0 if tall else 46.0) if touch else 46.0
	_tabs.position = area.position
	_tabs.size = Vector2(area.size.x, th)
	for b in _tabs.get_children() + (_radio_grid.get_children() if room.radar else []):
		b.custom_minimum_size.y = th
		b.add_theme_font_size_override("font_size", (25 if tall else 18) if touch else 17)
	if not room.radar:
		area = Rect2(area.position + Vector2(0, th + 8.0), area.size - Vector2(0, th + 8.0))
	else:
		_radio_log.add_theme_font_size_override("font_size", (23 if tall else 16) if touch else 17)
		area = Rect2(area.position + Vector2(0, th + 8.0), area.size - Vector2(0, th + 8.0))
		if tall:
			area.size.y += 60.0
		_scope.position = area.position
		_scope.size = area.size
		_radio.position = area.position
		_radio.size = area.size
	for i in range(4):
		var s := (area.size - Vector2(8, 8)) * 0.5
		_feeds[i].position = area.position + Vector2((s.x + 8.0) * (i % 2), (s.y + 8.0) * (i / 2))
		_feeds[i].size = s
	if tall:
		_side.position = Vector2(m, area.end.y + 16.0)
		_side.size = Vector2(size.x - m * 2.0, 0)
	else:
		_side.position = Vector2(area.end.x + m, m)
		_side.size = Vector2(size.x - area.end.x - m * 2.0, 0)

func _process(_delta: float) -> void:
	if not visible:
		return
	if _page in ["radar", "scan"]:
		_scope.queue_redraw()
	elif _page == "radio":
		_fill_radio()
	var gs := GameState
	var rows := ControlRoom.rows()
	for i in range(rows.size()):
		_bars[i][0].text = rows[i][2]
		_bars[i][1].value = clampf(rows[i][1], 0.0, 1.0) * 100.0
		_bars[i][2].bg_color = ControlRoom.colour(rows[i][1])
	var who := room.operator_name()
	_info.text = "%s\nอะไหล่ %d ชุด • ในรถ %+.0f° • ข้างนอก %.0f°" % ["ผู้ดูแลรถ: " + who if who != "" else "ยังไม่มีผู้ดูแลประจำ", gs.spare_parts, gs.cabin_temp, gs.outside_temp] + "\nปืนรถ: ยิงรัว %d นัด • ปืนใหญ่ %d นัด" % [gs.rounds["mg"], gs.rounds["shell"]] + "\nอาหาร %d • ยา %d • ยาง %d • พลุ %d • หนัก %.0f กก." % [gs.food, gs.medkits, gs.spare_tires, gs.flares, gs.get_current_weight_kg()]
	_fuel.text = "เติมน้ำมัน"
	_fuel.disabled = gs.reserve_fuel <= 0.5 or gs.fuel >= gs.MAX_FUEL_TANK - 1.0
	_fix.text = "ซ่อม (%d)" % gs.spare_parts
	_fix.disabled = gs.spare_parts < 1 or minf(gs.engine_integrity, minf(gs.hull_integrity, gs.tire_integrity)) >= 98.0
	_heat.text = "ฮีตเตอร์: " + ["ปิด", "ต่ำ", "กลาง", "สูง"][gs.heater_level]
	_lamp.text = "ไฟหน้า: " + ("เปิด" if gs.headlights_on else "ปิด")

func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_E):
		close()
		get_viewport().set_input_as_handled()

## Frames, names, and a box around every animal in the picture.
class Marks extends Control:
	var panel: ControlPanel
	var index: int

	func _process(_d: float) -> void:
		if panel.visible:
			queue_redraw()

	func _draw() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f := panel._font
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.45, 0.75, 0.95, 0.5), false, 2.0)
		draw_rect(Rect2(6, 6, 112, 28), Color(0, 0, 0, 0.6))
		draw_string(f, Vector2(14, 27), panel.room.cams[index]["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
		if int(Time.get_ticks_msec() / 600) % 2 == 0:
			draw_circle(Vector2(size.x - 18, 20), 6.0, Color(1, 0.2, 0.15))
		var cam := panel.room.camera(index)
		var vs := Vector2(panel.room.views[index].size)
		var k := maxf(size.x / vs.x, size.y / vs.y)
		for s in panel.room.seen:
			var c: Creature = s["c"]
			if not is_instance_valid(c) or s["indoors"]:
				continue
			var at := c.centre()
			if cam.is_position_behind(at):
				continue
			var p := (cam.unproject_position(at) - vs * 0.5) * k + size * 0.5
			if not Rect2(Vector2.ZERO, size).has_point(p):
				continue
			var r := clampf(size.y * 1.5 / maxf(s["far"], 4.0), 12.0, size.y * 0.42)
			var col := Color(1.0, 0.3, 0.22) if s["hostile"] else Color(1.0, 0.85, 0.35)
			draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), col, false, 2.0)
			draw_string(f, Vector2(clampf(p.x - r, 4.0, size.x - 150.0), minf(p.y + r + 17.0, size.y - 6.0)), "%s %.0f ม." % [s["name"], s["far"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
