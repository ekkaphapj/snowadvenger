class_name GunView
extends Control
## Looking through the sights of the gun on the roof. The mouse or the right thumb aims.
## The machine gun fires as long as the trigger is held; the cannon fires single shots and has a stronger glass.

var host: GameUI
var turret: Turret
var from_desk: bool = false

var _font: Font
var _zones: Dictionary = {}
var _fingers: Dictionary = {}   # index -> "aim" or the button
var _held: bool = false
var _boxes: Dictionary = {}
var _opened: int = 0
var _flash: float = 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_font = load("res://assets/fonts/ui_bold.ttf")
	GameState.phase_changed.connect(func(_p): close())
	GameState.player_mode_changed.connect(func(_m): close())
	GameState.player_hurt.connect(func(_a): _flash = 0.5)

func open(t: Turret, desk: bool) -> void:
	if visible or t == null or GameState.phase != GameState.Phase.PLAYING:
		return
	var other := t.friend_name()
	if other != "":
		GameState.notify("%s กำลังใช้ปืนรถอยู่" % other, "warn")
		return
	turret = t
	from_desk = desk
	visible = true
	_opened = Time.get_ticks_msec()
	_held = false
	_fingers.clear()
	GameState.gunning = true
	GameState.ui_modal = true
	t.sight()
	t.cam.fov = 66.0
	t.cam.current = true
	_only_me(true)
	if not GameState.mobile_controls_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func close() -> void:
	if not visible:
		return
	visible = false
	_only_me(false)
	_held = false
	turret.zoomed = false
	GameState.gunning = false
	GameState.ui_modal = false
	var c: Camera3D = turret.cruiser.camera if GameState.player_mode == GameState.PlayerMode.DRIVING else host.crew_ui.player.camera
	c.current = true

## Everything else on the screen steps aside; messages and voices stay.
func _only_me(on: bool) -> void:
	for n: CanvasItem in host._hud_root.get_children().filter(func(o): return o is CanvasItem and o != host._notif_box) + [host._mobile_controls]:
		n.modulate.a = 0.0 if on else 1.0
	host.crew_ui.self_modulate.a = 0.0 if on else 1.0

func _back() -> void:
	AudioManager.play_sfx("click")
	var desk := from_desk
	close()
	if desk and GameState.at_desk or desk and GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER:
		host.control_panel.open(turret.cruiser.control)

func _swap() -> void:
	turret.mode = "cannon" if turret.mode == "mg" else "mg"
	turret.zoomed = false
	AudioManager.play_sfx("shell_load" if turret.mode == "cannon" else "bolt_home", -6.0)

func _look(by: Vector2, touch: bool) -> void:
	turret.turn(by * (0.0042 if touch else 0.0021) * GameState.look_speed * turret.cam.fov / 60.0)

# ------------------------------------------------------------------ input
func _input(event: InputEvent) -> void:
	if not visible:
		return
	var touch := GameState.mobile_controls_enabled
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E, KEY_G: _back() if Time.get_ticks_msec() - _opened > 250 else null
			KEY_Q, KEY_TAB: _swap()
			KEY_1: turret.mode = "mg"
			KEY_2: turret.mode = "cannon"
			KEY_F: _toggle_auto()
			_:
				if event.keycode == KEY_ESCAPE:
					_back()
				else:
					return
		get_viewport().set_input_as_handled()
	elif touch and event is InputEventScreenTouch:
		_finger(event.index, event.position, event.pressed)
		get_viewport().set_input_as_handled()
	elif touch and event is InputEventScreenDrag:
		if _fingers.get(event.index, "") in ["aim", "fire"]:
			_look(event.relative, true)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if touch:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_finger(99, event.position, event.pressed)
		else:
			match event.button_index:
				MOUSE_BUTTON_LEFT:
					if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
						Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
					elif Time.get_ticks_msec() - _opened > 250:
						_held = event.pressed
				MOUSE_BUTTON_RIGHT: turret.zoomed = event.pressed
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
					if event.pressed: _swap()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if touch:
			if _fingers.get(99, "") in ["aim", "fire"]:
				_look(event.relative, true)
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_look(event.relative, false)
		get_viewport().set_input_as_handled()

func _finger(i: int, at: Vector2, down: bool) -> void:
	if not down:
		if _fingers.get(i, "") == "fire":
			_held = _fingers.keys().any(func(k): return k != i and _fingers[k] == "fire")
		_fingers.erase(i)
		return
	var hit := "aim"
	for id in _zones:
		if (_zones[id] as Rect2).grow(5.0).has_point(at):
			hit = id
	_fingers[i] = hit
	match hit:
		"fire": _held = true
		"swap": _swap()
		"zoom": turret.zoomed = not turret.zoomed
		"auto": _toggle_auto()
		"back":
			if Time.get_ticks_msec() - _opened > 250:
				_back()

func _toggle_auto() -> void:
	turret.auto_on = not turret.auto_on
	AudioManager.play_sfx("click")
	GameState.notify("ผู้ดูแลรถจะ%sยิงปืนรถคุ้มกันให้เอง" % ("" if turret.auto_on else "ไม่"), "info")

var _was_held: bool = false

func _process(delta: float) -> void:
	if not visible:
		return
	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE or turret.friend_name() != "" or turret.cruiser.turret != turret:
		close()
		return
	_flash = maxf(0.0, _flash - delta)
	turret.cam.current = true
	if _held and (turret.mode == "mg" or not _was_held):
		turret.shoot(host.crew_ui.player, Vector3.ZERO, 0.75 if turret.zoomed else 1.0)
	_was_held = _held
	queue_redraw()

# ------------------------------------------------------------------ the picture
func _text(at: Vector2, t: String, fs: int, c: Color = Color.WHITE, w: float = 300.0) -> void:
	draw_string_outline(_font, at - Vector2(w * 0.5, -fs * 0.36), t, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 6, Color(0, 0, 0, 0.75))
	draw_string(_font, at - Vector2(w * 0.5, -fs * 0.36), t, HORIZONTAL_ALIGNMENT_CENTER, w, fs, c)

func _style(c: Color) -> StyleBoxFlat:
	var key := c.to_html()
	if not _boxes.has(key):
		var s := StyleBoxFlat.new()
		s.bg_color = c
		s.set_corner_radius_all(14)
		s.set_border_width_all(2)
		s.border_color = Color(1, 1, 1, 0.30)
		_boxes[key] = s
	return _boxes[key]

func _draw() -> void:
	if turret == null:
		return
	var touch := GameState.mobile_controls_enabled
	var tall := size.x < size.y
	var c := size * 0.5
	var far := turret.mode == "cannon"
	var hot := turret.target != null
	var ink := Color(1.0, 0.32, 0.22) if hot else Color(0.62, 1.0, 0.84)
	# dark corners, as through an instrument
	var e := minf(size.x, size.y) * 0.10
	for r in [Rect2(0, 0, size.x, e * 0.5), Rect2(0, size.y - e * 0.5, size.x, e * 0.5)]:
		draw_rect(r, Color(0, 0.02, 0.03, 0.55))
	if far:
		var rad := minf(size.x, size.y) * 0.34
		draw_arc(c, rad, 0.0, TAU, 72, Color(ink, 0.55), 2.0, true)
		for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			draw_line(c + d * 12.0, c + d * rad, ink, 1.6)
		for i in range(1, 5):
			draw_line(c + Vector2(-9, rad * 0.17 * i), c + Vector2(9, rad * 0.17 * i), ink, 1.6)
			draw_line(c + Vector2(rad * 0.19 * i, -5), c + Vector2(rad * 0.19 * i, 5), ink, 1.6)
			draw_line(c + Vector2(-rad * 0.19 * i, -5), c + Vector2(-rad * 0.19 * i, 5), ink, 1.6)
		draw_circle(c, 2.4, ink)
	else:
		var gap := 16.0 + turret._kick * 40.0
		draw_arc(c, 34.0 + turret._kick * 40.0, 0.0, TAU, 40, Color(ink, 0.6), 2.0, true)
		for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + d * gap, c + d * (gap + 16.0), ink, 3.0)
		draw_circle(c, 2.6, ink)
	if hot:
		var t := turret.target
		var w := 210.0
		var at := Vector2(c.x - w * 0.5, c.y - minf(size.y * 0.20, 150.0))
		_text(Vector2(c.x, at.y - 14.0), "%s  %.0f ม." % [t.info["name"], t.global_position.distance_to(turret.cruiser.global_position)], 20 if not touch else 23, Color(1, 0.92, 0.86), 420.0)
		draw_rect(Rect2(at, Vector2(w, 9)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(at, Vector2(w * clampf(t.hp / float(t.info["hp"]), 0.0, 1.0), 9)), Color(0.95, 0.25, 0.2))
	_threats(c)
	# what is loaded, and the state of the truck
	var gs := GameState
	var k := "shell" if far else "mg"
	var left := int(gs.rounds.get(k, 0))
	var name: String = Weapons.DEF[turret.mode]["name"]
	var fs := (26 if tall else 22) if touch else 20
	var low := Vector2(c.x, size.y - (34.0 if not touch else (300.0 if tall else 40.0)))
	_text(low, "%s   %d นัด" % [name, left], fs + 4, Color(1, 0.86, 0.5) if left > 0 else Color(1, 0.35, 0.3), 520.0)
	var part: float = 1.0 - turret.loading / float(Weapons.DEF["cannon"]["rate"]) if far else 1.0 - clampf(turret.heat, 0.0, 1.0)
	var bar := Rect2(c.x - 110.0, low.y - fs - 22.0, 220.0, 8.0)
	draw_rect(bar, Color(0, 0, 0, 0.55))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * part, bar.size.y)), Color(1.0, 0.35, 0.2) if turret.jammed or far and part < 1.0 else Color(0.5, 0.95, 0.75))
	if turret.jammed:
		_text(bar.get_center() - Vector2(0, 24), "ปืนร้อนเกินไป รอสักครู่", fs, Color(1, 0.6, 0.4), 420.0)
	elif far and turret.loading > 0.0:
		_text(bar.get_center() - Vector2(0, 24), "กำลังบรรจุ", fs, Color(1, 0.8, 0.5), 300.0)
	_text(Vector2(c.x, 28.0), "ตัวถัง %.0f%%   เครื่อง %.0f%%   ล้อ %.0f%%" % [gs.hull_integrity, gs.engine_integrity, gs.tire_integrity], fs - 1, Color(1, 0.5, 0.4) if gs.hull_integrity < 40.0 else Color(0.85, 0.95, 1.0), 560.0)
	if touch:
		_buttons(tall, far)
	else:
		_text(Vector2(c.x, 56.0), "[คลิกซ้าย] ยิง   [คลิกขวา] ซูม   [Q] สลับยิงรัว/เล็งไกล   [F] ผู้ดูแลยิงเอง: %s   [E] กลับ" % ("เปิด" if turret.auto_on else "ปิด"), 16, Color(0.78, 0.88, 0.95), 900.0)
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.05, 0.02, _flash * 0.3))

func _buttons(tall: bool, far: bool) -> void:
	var f := 172.0 if tall else 132.0
	var b := Vector2(172, 92) if tall else Vector2(138, 66)
	var x := size.x - 16.0
	_zones = {
		"fire": Rect2(x - f, size.y - 18.0 - f, f, f),
		"zoom": Rect2(x - f - 12.0 - b.x, size.y - 18.0 - b.y, b.x, b.y),
		"swap": Rect2(x - f - 12.0 - b.x, size.y - 18.0 - b.y * 2.0 - 12.0, b.x, b.y),
		"back": Rect2(16, 14, b.x, b.y),
		"auto": Rect2(x - b.x, 14, b.x, b.y),
	}
	var look := {"fire": Color(0.72, 0.14, 0.10, 0.62), "zoom": Color(0.62, 0.40, 0.08, 0.7) if turret.zoomed else Color(0.08, 0.24, 0.36, 0.6), "swap": Color(0.10, 0.32, 0.44, 0.7), "back": Color(0.20, 0.25, 0.32, 0.7), "auto": Color(0.10, 0.40, 0.24, 0.7) if turret.auto_on else Color(0.20, 0.25, 0.32, 0.7)}
	var word := {"fire": "ยิง", "zoom": "ซูม", "swap": "ยิงรัว" if far else "เล็งไกล", "back": "กลับ", "auto": "ยิงเอง: " + ("เปิด" if turret.auto_on else "ปิด")}
	for id in _zones:
		draw_style_box(_style(look[id]), _zones[id])
		_text((_zones[id] as Rect2).get_center(), word[id], {"fire": 46, "auto": 24 if tall else 20}.get(id, 30 if tall else 25), Color.WHITE, (_zones[id] as Rect2).size.x)
	_text(Vector2(size.x * 0.22, size.y - (60.0 if not tall else 210.0)), "ลากนิ้วเพื่อเล็ง", 20, Color(1, 1, 1, 0.55))

## Arrows round the sights towards whatever is hunting.
func _threats(c: Vector2) -> void:
	var here := turret.cruiser.global_position
	var fwd := -turret.cam.global_basis.z
	var face := atan2(-fwd.x, -fwd.z)
	for t in Combat.I.wildlife.alive():
		if not t.state in ["hunt", "raid", "stalk", "warn", "dive"] or t.global_position.distance_to(here) > 130.0 or t.home != null:
			continue
		var d := t.global_position - here
		var a := angle_difference(face, atan2(-d.x, -d.z))
		if absf(a) < deg_to_rad(turret.cam.fov * 0.55):
			continue
		var way := Vector2(-sin(a), -cos(a))
		var p := c + way * minf(size.x, size.y) * 0.40
		var n := way.orthogonal()
		draw_colored_polygon(PackedVector2Array([p + way * 20.0, p + n * 13.0, p - n * 13.0]), Color(1.0, 0.30, 0.2, 0.9))
