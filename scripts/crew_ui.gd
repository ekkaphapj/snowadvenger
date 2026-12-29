extends Control
class_name CrewUI
## Conversation panel, subtitles, companions' condition, ammunition and the sights.

const MISSION_Y := 62.0

var crew: CrewManager
var player: PlayerController
var host: GameUI

var _panel: PanelContainer
var _title: Label
var _text: Label
var _scroll: ScrollContainer
var _grid: GridContainer
var _options: Array = []
var _sub: PanelContainer
var _sub_lbl: RichTextLabel
var _sub_left: float = 0.0
var _hurt: float = 0.0
var _font: Font
var _opened: float = 0.0
var _sb_slot_on: StyleBoxFlat
var _sb_slot_off: StyleBoxFlat
var _sb_mission: StyleBoxFlat
var _sb_member_bad: StyleBoxFlat
var _sb_member_ok: StyleBoxFlat
var _redraw_tick: float = 0.0
var _last_cam_xf: Transform3D = Transform3D.IDENTITY
var _marker_key: Vector3 = Vector3(INF, INF, INF)
var _marker_y: float = 0.0

func _ready() -> void:
	_font = load("res://assets/fonts/ui_bold.ttf")
	_sb_slot_on = host._panel_style(Color(0.45, 0.25, 0.05, 0.88), Color(1.0, 0.8, 0.3), 10, 8)
	_sb_slot_off = host._panel_style(Color(0.05, 0.10, 0.17, 0.80), Color(0.35, 0.62, 0.85, 0.4), 10, 8)
	_sb_mission = host._panel_style(Color(0.10, 0.07, 0.02, 0.82), Color(1.0, 0.76, 0.32, 0.7), 10, 8)
	_sb_member_bad = host._panel_style(Color(0.30, 0.05, 0.05, 0.85), Color(1.0, 0.4, 0.3), 10, 8)
	_sb_member_ok = host._panel_style(Color(0.05, 0.10, 0.17, 0.80), Color(0.42, 0.74, 0.94, 0.45), 10, 8)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_sub = PanelContainer.new()
	_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub.add_theme_stylebox_override("panel", host._panel_style(Color(0.02, 0.05, 0.09, 0.78), Color(0.55, 0.80, 0.95, 0.35), 10, 12))
	_sub_lbl = RichTextLabel.new()
	_sub_lbl.bbcode_enabled = true
	_sub_lbl.fit_content = true
	_sub_lbl.scroll_active = false
	_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub_lbl.add_theme_font_override("normal_font", load("res://assets/fonts/ui_regular.ttf"))
	_sub_lbl.add_theme_font_override("bold_font", _font)
	_sub.add_child(_sub_lbl)
	_sub.visible = false
	add_child(_sub)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", host._panel_style(Color(0.04, 0.09, 0.15, 0.95), Color(0.95, 0.78, 0.30, 0.8), 14, 18))
	_panel.visible = false
	add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_panel.add_child(vb)
	_title = host._make_label("", 22, Color(1.0, 0.88, 0.45), true)
	_text = host._make_label("", 18, Color(0.93, 0.96, 1.0))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_title)
	vb.add_child(_text)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	_scroll.add_child(_grid)

	GameState.panel_requested.connect(open)
	GameState.chat_line.connect(_on_line)
	GameState.player_hurt.connect(func(a: float): _hurt = clampf(_hurt + 0.35 + a * 0.012, 0.0, 0.9))
	GameState.phase_changed.connect(func(_p):
		close()
		_sub.visible = false
		_hurt = 0.0
		_redraw_tick = 0.0
		queue_redraw())

func open(title: String, text: String, options: Array) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	var mob := GameState.mobile_controls_enabled
	_options = options
	_title.text = title
	_text.text = text
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var vs := size
	var w := minf(vs.x - 28.0, 760.0 if mob else 700.0)
	_grid.columns = 2 if options.size() > 3 and w > 520.0 else 1
	var row_h := (48.0 if options.size() > 10 else 54.0) if mob else 44.0
	for i in range(options.size()):
		var last := i == options.size() - 1
		var b := host._make_button(("" if mob else "%d. " % (i + 1)) + str(options[i][0]), Color(0.30, 0.34, 0.40) if last else Color(0.12, 0.38, 0.58), 19 if mob else 16)
		b.custom_minimum_size = Vector2(0, row_h)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_pick.bind(i))
		_grid.add_child(b)
	var rows := ceili(float(options.size()) / _grid.columns)
	var room := vs.y - 24.0 - (90.0 if text == "" else 130.0)
	_scroll.custom_minimum_size = Vector2(0, minf(rows * (row_h + 8.0), room))
	_text.custom_minimum_size = Vector2(w - 40.0, 0) # a wrapped label needs to know its width
	_panel.custom_minimum_size = Vector2(w, 0)
	_panel.size = Vector2(w, 0)
	_panel.visible = true
	_opened = Time.get_ticks_msec() * 0.001
	GameState.ui_modal = true
	GameState.fire_held = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_place_panel()

func _place_panel() -> void:
	_panel.size.y = 0.0 # shrink to the contents
	_panel.position = Vector2((size.x - _panel.size.x) * 0.5, (size.y - _panel.size.y) * (0.5 if GameState.mobile_controls_enabled else 0.72))

func close() -> void:
	_panel.visible = false
	GameState.ui_modal = false

func _pick(i: int) -> void:
	# The tap that opened the panel must not also choose something.
	if i >= _options.size() or Time.get_ticks_msec() * 0.001 - _opened < 0.18:
		return
	var act: Callable = _options[i][1]
	AudioManager.play_sfx("click")
	close()
	act.call()
	if not GameState.ui_modal and not GameState.mobile_controls_enabled and GameState.phase == GameState.Phase.PLAYING and GameState.player_mode != GameState.PlayerMode.DRIVING:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if not _panel.visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_T:
		_pick(_options.size() - 1)
		get_viewport().set_input_as_handled()
	elif event.keycode >= KEY_1 and event.keycode <= KEY_9:
		_pick(event.keycode - KEY_1)
		get_viewport().set_input_as_handled()

func _on_line(who: String, txt: String, female: bool) -> void:
	var mob := GameState.mobile_controls_enabled
	var fs := 20 if mob else 18
	_sub_lbl.add_theme_font_size_override("normal_font_size", fs)
	_sub_lbl.add_theme_font_size_override("bold_font_size", fs)
	_sub_lbl.text = "[b][color=%s]%s:[/color][/b] %s" % ["#ffb3c7" if female else "#9fd8ff", who, txt]
	_sub_left = clampf(2.6 + txt.length() * 0.065, 3.5, 9.0)

func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	var had_hurt := _hurt > 0.01
	_hurt = maxf(0.0, _hurt - delta * 0.9)
	_sub_left -= delta
	var want_sub := _sub_left > 0.0 and not _panel.visible
	if _sub.visible != want_sub:
		_sub.visible = want_sub
	if _sub.visible:
		var mob := GameState.mobile_controls_enabled
		var w := minf(size.x - 40.0, 470.0 if mob else 720.0)
		if mob and size.x >= size.y and size.x < 1150.0:
			w = 388.0
		# The text needs its width before it can tell its height, and the box must be shrunk again by hand:
		# otherwise it keeps the height of the narrowest layout it ever had, a tall empty frame across the screen.
		if _sub_lbl.custom_minimum_size.x != w - 24.0:
			_sub_lbl.custom_minimum_size.x = w - 24.0
		var tall := _sub.get_combined_minimum_size().y
		if _sub.size.x != w or absf(_sub.size.y - tall) > 0.5:
			_sub.size = Vector2(w, tall)
		var pos := Vector2((size.x - w) * 0.5, size.y * 0.36 if mob else size.y - 206.0 - tall)
		if mob and size.x < size.y:
			pos.y = size.y * 0.46
		elif mob and size.x < 1150.0: # a phone on its side: between the sticks, clear of every button
			pos = Vector2(258.0, size.y * 0.43)
		if GameState.gunning: # clear of the sights
			pos = Vector2((size.x - w) * 0.5, 74.0 if size.x > size.y else 130.0)
		_sub.position = pos
	if _panel.visible:
		_place_panel()
	_redraw_tick -= delta
	var live := had_hurt or GameState.is_aiming or GameState.through_scope
	if not live and Missions.I != null and not GameState.ui_modal and GameState.player_mode != GameState.PlayerMode.ON_FOOT_IN_CRUISER:
		var cam := get_viewport().get_camera_3d()
		if cam and not cam.global_transform.is_equal_approx(_last_cam_xf):
			_last_cam_xf = cam.global_transform
			live = true
	if live or _redraw_tick <= 0.0:
		_redraw_tick = 0.12
		queue_redraw()

func _top() -> float:
	# Below the list of friends online, when there is one.
	return MISSION_Y + (host._coop_hud_panel.size.y + 8.0 if host._coop_hud_panel.visible else 0.0)

static func chips_rect(i: int) -> Rect2:
	return Rect2(12.0 + i * 130.0, 106.0, 126.0, 44.0)

func _draw() -> void:
	if GameState.phase != GameState.Phase.PLAYING or crew == null:
		return
	if _hurt > 0.01:
		# Red creeping in from the edges
		var c := Color(0.75, 0.02, 0.02, minf(0.8, _hurt))
		var n := Color(0.75, 0.02, 0.02, _hurt * 0.12)
		var e := minf(size.x, size.y) * 0.32
		var a := [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
		var b := [Vector2(e, e), Vector2(size.x - e, e), size - Vector2(e, e), Vector2(e, size.y - e)]
		for i in 4:
			var j := (i + 1) % 4
			draw_polygon(PackedVector2Array([a[i], a[j], b[j], b[i]]), PackedColorArray([c, c, n, n]))
		draw_rect(Rect2(b[0], b[2] - b[0]), n)
	var team := crew.team()
	var mob := GameState.mobile_controls_enabled
	for i in range(team.size()):
		_draw_member(team[i], i, mob)
	_draw_mission(mob, team.size())
	_draw_boss(mob)
	if GameState.through_scope:
		_draw_scope()
	elif GameState.is_aiming and not (GameState.camera_view == GameState.CameraView.FIRST_PERSON and player._aim > 0.4):
		var m := size * 0.5
		var col := Color(1.0, 0.25, 0.2) if player.aim_target else Color(1, 1, 1, 0.85)
		var gap := 9.0 + player._kick * 18.0 + player._pace * 1.4
		for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(m + d * gap, m + d * (gap + 11.0), col, 3.0)
		if player.aim_target:
			var c: Creature = player.aim_target
			var w := 150.0
			var p := Vector2(m.x - w * 0.5, m.y - 62.0)
			draw_string(_font, p + Vector2(0, -6), c.info["name"], HORIZONTAL_ALIGNMENT_CENTER, w, 17, Color(1, 0.9, 0.85))
			draw_rect(Rect2(p, Vector2(w, 7)), Color(0, 0, 0, 0.6))
			draw_rect(Rect2(p, Vector2(w * clampf(c.hp / float(c.info["hp"]), 0.0, 1.0), 7)), Color(0.95, 0.25, 0.2))
	if not mob and GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and (GameState.guns_carried() > 0 or GameState.weapon_slot >= 0) and not GameState.through_scope:
		var n := GameState.loadout.size()
		var o := Vector2(size.x - 14.0 - n * 122.0, size.y - (72.0 if GameState.weapon_slot >= 0 else 262.0))
		for i in range(n):
			var w: Dictionary = GameState.loadout[i]
			var on := i == GameState.weapon_slot
			var r := Rect2(o + Vector2(i * 122.0, 0), Vector2(118, 54))
			draw_style_box(_sb_slot_on if on else _sb_slot_off, r)
			draw_string(_font, r.position + Vector2(10, 21), "%d %s" % [Weapons.DEF[w["id"]]["slot"] + 1, Weapons.DEF[w["id"]]["short"]], HORIZONTAL_ALIGNMENT_LEFT, 102, 15, Color(1, 0.95, 0.8))
			draw_string(_font, r.position + Vector2(10, 44), "%d / %d" % [w["mag"], GameState.ammo_carried[Weapons.DEF[w["id"]]["ammo"]]] if w["id"] != "knife" else "ระยะประชิด", HORIZONTAL_ALIGNMENT_LEFT, 102, 18 if w["id"] != "knife" else 13)

## The two great ones: how much is left of them.
func _draw_boss(mob: bool) -> void:
	for c in crew.wildlife.pool:
		if not c.kind in ["leviathan", "white_king"] or not c.alive or (c as Horror).asleep or c.global_position.distance_to(GameState.player_world_pos) > 170.0:
			continue
		var w := minf(380.0, size.x * 0.5)
		var p := Vector2((size.x - w) * 0.5, 104.0 if not mob else (168.0 if size.x < size.y else 96.0))
		draw_string_outline(_font, p, c.info["name"], HORIZONTAL_ALIGNMENT_CENTER, w, 22, 7, Color(0, 0, 0, 0.8))
		draw_string(_font, p, c.info["name"], HORIZONTAL_ALIGNMENT_CENTER, w, 22, Color(0.75, 0.93, 1.0))
		draw_rect(Rect2(p + Vector2(0, 9), Vector2(w, 12)), Color(0, 0, 0, 0.65))
		draw_rect(Rect2(p + Vector2(0, 9), Vector2(w * clampf(c.hp / float(c.info["hp"]), 0.0, 1.0), 12)), Color(0.35, 0.78, 1.0))
		return

func _draw_scope() -> void:
	# The view through the rifle's telescope.
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.46
	var dark := Color(0, 0, 0, 1)
	draw_arc(c, r + size.length() * 0.5, 0.0, TAU, 96, dark, size.length(), true)
	draw_arc(c, r - 3.0, 0.0, TAU, 96, Color(0, 0, 0, 0.55), 10.0, true)
	var line := Color(0.02, 0.02, 0.03, 0.95)
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		draw_line(c + d * r * 0.34, c + d * r, line, 5.0)
		draw_line(c + d * 5.0, c + d * r * 0.34, line, 1.4)
	for i in range(1, 5):
		var y := c.y + r * 0.075 * i
		draw_line(Vector2(c.x - 7.0, y), Vector2(c.x + 7.0, y), line, 1.4)
	draw_circle(c, 2.2, Color(1.0, 0.15, 0.1) if player.aim_target else Color(0.8, 0.1, 0.05))

func _draw_mission(mob: bool, team_count: int) -> void:
	# What to do next, and a small marker on the spot.
	if Missions.I == null or GameState.ui_modal:
		return
	var t := Missions.I.marker()
	if t.is_empty():
		return
	if not mob and GameState.objective != "":
		var w := minf(460.0, _font.get_string_size(GameState.objective, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 78.0)
		var r := Rect2(16.0, _top() + team_count * 88.0, w, 36.0)
		draw_style_box(_sb_mission, r)
		draw_string(_font, r.position + Vector2(12, 24), GameState.objective, HORIZONTAL_ALIGNMENT_LEFT, w - 58.0, 17, Color(1.0, 0.88, 0.58))
		draw_string(_font, r.position + Vector2(w - 34.0, 24), "[J]", HORIZONTAL_ALIGNMENT_LEFT, 30, 15, Color(0.75, 0.85, 0.95))
	var at: Vector3 = t["pos"]
	var cam := get_viewport().get_camera_3d()
	if at == Vector3.ZERO or cam == null or GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER:
		return
	if at != _marker_key:
		_marker_key = at
		_marker_y = maxf(at.y, crew.world.get_terrain_height(at.x, at.z)) + 2.4
	at.y = _marker_y
	var d := cam.global_position.distance_to(at)
	if d < 7.0 or cam.is_position_behind(at):
		return
	var p := cam.unproject_position(at) / (get_viewport().get_visible_rect().size / size)
	if p.x < 30.0 or p.x > size.x - 30.0 or p.y < 110.0 or p.y > size.y - 60.0:
		return
	var c := Color(1.0, 0.78, 0.25, 0.9)
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -9), p + Vector2(9, 0), p + Vector2(0, 9), p + Vector2(-9, 0)]), c)
	draw_string_outline(_font, p + Vector2(-50, 27), "%.0f ม." % d, HORIZONTAL_ALIGNMENT_CENTER, 100, 15, 5, Color(0, 0, 0, 0.7))
	draw_string(_font, p + Vector2(-50, 27), "%.0f ม." % d, HORIZONTAL_ALIGNMENT_CENTER, 100, 15, c)

func _worst(m: CrewMember) -> String:
	if m.health < 40.0: return "บาดเจ็บ!"
	if m.warmth < 32.0: return "หนาวมาก!"
	if m.hunger < 28.0: return "หิว!"
	if m.stamina < 24.0: return "เหนื่อยมาก!"
	return m.activity()

func _draw_member(m: CrewMember, i: int, mob: bool) -> void:
	var r: Rect2
	if mob:
		r = chips_rect(i)
		if size.x < size.y:
			r.position = Vector2(164.0 + i * 130.0, 252.0)
	else:
		r = Rect2(16, _top() + i * 88.0, 262, 80)
	var bad := m.health < 40.0 or m.warmth < 32.0
	draw_style_box(_sb_member_bad if bad else _sb_member_ok, r)
	var bars := [[m.health, Color(0.28, 0.86, 0.48)], [m.warmth, Color(0.32, 0.78, 0.98)], [m.hunger, Color(0.94, 0.58, 0.24)], [m.stamina, Color(0.95, 0.85, 0.22)]]
	if mob:
		draw_string(_font, r.position + Vector2(8, 17), "%s  %s" % [str(m.data["name"]).replace("ดร.", ""), _worst(m)], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 14.0, 13)
		for k in 4:
			var b := Rect2(r.position + Vector2(8 + k * 28.0, 26), Vector2(25, 9))
			draw_rect(b, Color(0, 0, 0, 0.55))
			draw_rect(Rect2(b.position, Vector2(b.size.x * bars[k][0] * 0.01, b.size.y)), bars[k][1])
	else:
		draw_string(_font, r.position + Vector2(12, 22), m.data["name"], HORIZONTAL_ALIGNMENT_LEFT, 110, 16, Color(1.0, 0.88, 0.5))
		draw_string(_font, r.position + Vector2(118, 22), _worst(m), HORIZONTAL_ALIGNMENT_RIGHT, 134, 13, Color(1.0, 0.6, 0.5) if bad else Color(0.75, 0.9, 1.0))
		var names := ["เลือด", "อุ่น", "อิ่ม", "แรง"]
		for k in 4:
			var b := Rect2(r.position + Vector2(48 + (k % 2) * 122.0, 34 + floorf(k / 2.0) * 20.0), Vector2(76, 9))
			draw_string(_font, b.position + Vector2(-36, 9), names[k], HORIZONTAL_ALIGNMENT_LEFT, 36, 12, Color(0.85, 0.93, 1.0))
			draw_rect(b, Color(0, 0, 0, 0.55))
			draw_rect(Rect2(b.position, Vector2(b.size.x * bars[k][0] * 0.01, b.size.y)), bars[k][1])
