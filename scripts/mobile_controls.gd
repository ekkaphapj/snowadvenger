extends Control
class_name MobileControls
## Touch controls and the compact phone/tablet HUD.
## Every finger is tracked by its own index, so steering, pedals and camera work at the same time
## (Button nodes only ever see the first finger).

const JOY_RADIUS := 105.0
const M := 16.0            # margin from the screen edge
const PILL := Vector2(98, 58)
const STEER_SIZE := Vector2(330, 140)
const GAS_SIZE := Vector2(150, 176)
const BRAKE_SIZE := Vector2(136, 140)
const VITALS_SIZE := Vector2(256, 88)

const C_BLUE := Color(0.10, 0.30, 0.47, 0.72)
const C_GREEN := Color(0.10, 0.52, 0.31, 0.80)
const C_RED := Color(0.68, 0.15, 0.15, 0.78)
const C_ORANGE := Color(0.80, 0.44, 0.08, 0.88)
const C_DARK := Color(0.04, 0.10, 0.17, 0.72)

var prompt_banner: Control # tapping the on-screen prompt also interacts
var _font: Font
var _touches: Dictionary = {}  # finger index -> role
var _pressed_zone: Dictionary = {} # finger index -> tapped button id
var _zones: Dictionary = {}    # id -> {rect, label, col}
var _steer_rect: Rect2
var _pedal_gas: Rect2
var _pedal_brake: Rect2
var _joy_center := Vector2.ZERO
var _joy_knob := Vector2.ZERO
var _look_home := Vector2.ZERO  # camera stick
var _look_radius := 92.0
var _look_stick := Vector2.ZERO # -1..1
var _steer := 0.0
var _pedal := 0
var _was_driving := false
var _styles: Dictionary = {}
var _fs_cache: Dictionary = {}
var _layout_sig: Array = []
var _redraw_tick: float = 0.0
var _dirty := true

func _ready() -> void:
	_font = load("res://assets/fonts/ui_bold.ttf")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(func(): _layout_sig.clear(); _dirty = true)
	GameState.phase_changed.connect(func(_p): _update_visibility())
	GameState.mobile_controls_toggled.connect(func(_e): _update_visibility())
	GameState.player_down.connect(func(_r): _update_visibility())
	GameState.woke_up.connect(func(_r): _update_visibility())
	_update_visibility()

func _update_visibility() -> void:
	visible = GameState.phase == GameState.Phase.PLAYING and GameState.mobile_controls_enabled and GameState.down_for <= 0.0
	_release_all()
	_layout_sig.clear()
	_dirty = true
	queue_redraw()

func _notification(what: int) -> void:
	# A call or app switch can swallow the finger-up event: never leave the throttle stuck.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_all()

func _release_all() -> void:
	_touches.clear()
	_pressed_zone.clear()
	_look_stick = Vector2.ZERO
	_steer = 0.0
	_pedal = 0
	GameState.touch_move = Vector2.ZERO
	GameState.touch_brake = false
	GameState.fire_held = false
	_dirty = true

func _driving() -> bool:
	return GameState.player_mode == GameState.PlayerMode.DRIVING

func _layout() -> void:
	var vs := size
	var tall := vs.x < vs.y
	_zones.clear()
	var x := vs.x - M - PILL.x
	var step := PILL.x + 8.0
	var driving := _driving()
	var outside := GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE
	var door := ["ปิดประตู" if GameState.cruiser_door_open else "เปิดประตู", C_ORANGE if GameState.cruiser_door_open else C_BLUE]
	# Seldom needed things (view, lights, heater, camera speed) live in the menu.
	_zone("menu", Rect2(Vector2(x, 12), PILL), "เมนู", C_BLUE)
	_zone("team", Rect2(Vector2(x - step, 12), PILL), "ทีม", C_GREEN)
	_zone("missions", Rect2(Vector2(x - step * 2.0, 12), PILL), "ภารกิจ", C_ORANGE)
	if driving:
		_look_radius = 84.0 if tall else 66.0
		_steer_rect = Rect2(Vector2(M, vs.y - M - STEER_SIZE.y), STEER_SIZE)
		_pedal_gas = Rect2(vs - Vector2(M, M) - GAS_SIZE, GAS_SIZE)
		_pedal_brake = Rect2(Vector2(_pedal_gas.position.x - 10.0 - BRAKE_SIZE.x, vs.y - M - BRAKE_SIZE.y), BRAKE_SIZE)
		_look_home = Vector2(vs.x - M - _look_radius - 8.0, _pedal_gas.position.y - 14.0 - _look_radius)
		var y := 78.0 if tall else _look_home.y - PILL.y * 0.5 - 33.0
		var cx := x if tall else _look_home.x - _look_radius - 14.0 - PILL.x
		_zone("low", Rect2(Vector2(cx, y), PILL), "เกียร์ต่ำ", C_ORANGE if GameState.touch_sprint_or_low_gear else C_BLUE)
		_zone("exit", Rect2(Vector2(cx - step, y), PILL), "ลุกจากที่", C_BLUE)
		_zone("gun", Rect2(Vector2(cx, y + 66.0) if tall else Vector2(cx - step, y + 66.0), PILL), "ปืนรถ", C_RED)
		var under := Vector2(cx - step * 2.0, y) if tall else Vector2(cx, y + 66.0)
		if absf(GameState.current_speed_kmh) < 6.0:
			_zone("door", Rect2(under, PILL), door[0], door[1])
		else:
			_zone("flare", Rect2(under, PILL), "พลุ %d" % GameState.flares, C_RED)
		return
	_look_radius = JOY_RADIUS if tall else 92.0
	_look_home = vs - Vector2(M + _look_radius + 6.0, M + _look_radius + 6.0)
	var stick_left := _look_home.x - _look_radius
	# The interact button sits beside the camera stick: a short slide of the same thumb.
	var sz := Vector2(178, 142) if tall else Vector2(150, 112)
	var at := Vector2((M + JOY_RADIUS * 2.0 + 10.0 + stick_left - sz.x) * 0.5, vs.y - M - sz.y - 20.0) if tall else Vector2(stick_left - 12.0 - sz.x, vs.y - M - sz.y)
	_zone("interact", Rect2(at, sz), "", C_ORANGE if GameState.current_interact_visible else Color(0.16, 0.24, 0.33, 0.5))
	var row := 78.0
	if not outside or GameState.player_world_pos.distance_to(GameState.vehicle_pos) < 8.5:
		var big := Vector2(sz.x, 66)
		if GameState.cruiser_door_open and (not outside or GameState.active_weapon().is_empty()):
			_zone("door", Rect2(at - Vector2(0, big.y + 12.0), big), "ปิดประตูรถ", C_ORANGE) # within reach of the thumb while it stands open
		else:
			_zone("door", Rect2(Vector2(x, row), PILL), door[0], door[1])
	if not outside or GameState.armor != 0:
		_zone("armor", Rect2(Vector2(x - step * 2.0, row), PILL), "ถอดเกราะ" if GameState.armor == 1 else "ใส่เกราะ", C_GREEN if GameState.armor == 1 else C_BLUE)
	if outside and GameState.carrying_type != "":
		_zone("drop", Rect2(Vector2(x - step, row), PILL), "วาง %d/%d" % [GameState.carried.size(), GameState.MAX_CARRY], C_BLUE)
	elif outside and not GameState.loadout.is_empty():
		var w := GameState.active_weapon()
		_zone("weapon", Rect2(Vector2(x - step, row), PILL), "หยิบอาวุธ" if w.is_empty() else str(Weapons.DEF[w["id"]]["short"]), C_BLUE if w.is_empty() else C_ORANGE)
		if not w.is_empty():
			# One trigger for each hand: aim with the right thumb and shoot with the left, or slide on the trigger itself.
			var top := _look_home.y - _look_radius
			var f := 150.0 if tall else 112.0
			_zone("fire", Rect2(Vector2(vs.x - M - f, top - 12.0 - f) if tall else Vector2(stick_left - 12.0 - f, at.y - 10.0 - f), Vector2(f, f)), "ยิง", C_RED)
			_zone("fire2", Rect2(Vector2(M + 8.0, vs.y - M - JOY_RADIUS * 2.0 - 30.0 - 84.0), Vector2(118, 84)), "ยิง", C_RED)
			var blade: bool = w["id"] == "knife"
			if not blade:
				var rl := Rect2(Vector2(vs.x - M - f - 10.0 - PILL.x, top - 12.0 - PILL.y) if tall else Vector2(x, top - 10.0 - PILL.y), PILL)
				_zone("aim", Rect2(rl.position - Vector2(0, PILL.y + 10.0), PILL), "เล็ง", C_ORANGE if GameState.aim_held else C_BLUE)
			if not blade: _zone("reload", Rect2(Vector2(vs.x - M - f - 10.0 - PILL.x, top - 12.0 - PILL.y) if tall else Vector2(x, top - 10.0 - PILL.y), PILL), "บรรจุ", C_BLUE)

func _zone(id: String, r: Rect2, label: String, col: Color) -> void:
	_zones[id] = {"rect": r, "label": label, "col": col}

func _zone_at(pt: Vector2) -> String:
	for id in _zones:
		if (_zones[id]["rect"] as Rect2).grow(4.0).has_point(pt):
			return id
	return ""

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if GameState.ui_modal:
		if not _touches.is_empty():
			_release_all()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_finger_down(event.index, event.position)
		else:
			_finger_up(event.index)
	elif event is InputEventScreenDrag:
		_finger_move(event.index, event.position, event.relative)
	# A real mouse (touch laptop or desktop test); mouse events made from touches are skipped.
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_finger_down(99, event.position)
		else:
			_finger_up(99)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _touches.has(99):
		_finger_move(99, event.position, event.relative)

func _sync_layout() -> bool:
	var driving := _driving()
	var outside := GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE
	var near_truck := not outside or GameState.player_world_pos.distance_squared_to(GameState.vehicle_pos) < 72.25
	var w := GameState.active_weapon()
	var sig := [
		int(size.x), int(size.y), GameState.player_mode, GameState.cruiser_door_open,
		near_truck, GameState.armor, GameState.carrying_type, GameState.carried.size(),
		GameState.loadout.size(), str(w.get("id", "")), GameState.aim_held,
		GameState.current_interact_visible, GameState.touch_sprint_or_low_gear,
		absf(GameState.current_speed_kmh) < 6.0 if driving else false,
		GameState.flares if driving else 0,
	]
	if sig == _layout_sig and not _zones.is_empty():
		return false
	_layout_sig = sig
	_layout()
	return true

func _finger_down(idx: int, pt: Vector2) -> void:
	_sync_layout()
	_dirty = true
	var id := _zone_at(pt)
	if id == "" and not _driving() and prompt_banner and prompt_banner.visible and prompt_banner.get_global_rect().has_point(pt):
		id = "interact"
	if id.begins_with("fire"):
		_touches[idx] = "fire"
		_pressed_zone[idx] = id
		GameState.fire_held = true
		return
	if id == "" and pt.distance_to(_look_home) < _look_radius + 24.0 and not _touches.values().has("cam"):
		_touches[idx] = "cam"
		_set_look(pt)
		return
	if id != "":
		_touches[idx] = "tap"
		_pressed_zone[idx] = id
		_tap(id)
		return
	if _driving():
		if _steer_rect.grow(26.0).has_point(pt):
			_touches[idx] = "steer"
			_set_steer(pt)
			return
		if _pedal_gas.merge(_pedal_brake).grow(14.0).has_point(pt) and (_pedal_gas.grow(14.0).has_point(pt) or _pedal_brake.grow(14.0).has_point(pt)):
			_touches[idx] = "pedal"
			_set_pedal(pt)
			return
	elif pt.x < size.x * 0.45 and pt.y > size.y * 0.32 and not _touches.values().has("joy"):
		_touches[idx] = "joy"
		_joy_center = pt
		_joy_knob = pt
		return
	_touches[idx] = "look"

func _finger_move(idx: int, pt: Vector2, rel: Vector2) -> void:
	var role: String = _touches.get(idx, "")
	if role == "steer" or role == "pedal" or role == "joy" or role == "cam":
		_dirty = true
	match role:
		"steer":
			_set_steer(pt)
		"pedal":
			_set_pedal(pt)
		"joy":
			var d := (pt - _joy_center).limit_length(JOY_RADIUS)
			_joy_knob = _joy_center + d
			var v := d / JOY_RADIUS
			if v.length() < 0.12:
				v = Vector2.ZERO
			GameState.touch_move = Vector2(v.x, -v.y)
			GameState.touch_sprint_or_low_gear = -v.y > 0.85
		"cam":
			_set_look(pt)
		"look", "fire": # the thumb on the trigger can also aim
			# Positions are in UI units, so undo the UI scale to keep the same turn per centimetre.
			GameState.touch_look_delta += rel * 0.62 * GameState.look_speed * get_window().content_scale_factor

func _finger_up(idx: int) -> void:
	match _touches.get(idx, ""):
		"steer":
			_steer = 0.0
		"pedal":
			_pedal = 0
		"joy":
			GameState.touch_move = Vector2.ZERO
			GameState.touch_sprint_or_low_gear = false
		"fire":
			GameState.fire_held = false
		"cam":
			_look_stick = Vector2.ZERO
	_touches.erase(idx)
	_pressed_zone.erase(idx)
	_dirty = true

func _set_look(pt: Vector2) -> void:
	_look_stick = ((pt - _look_home) / _look_radius).limit_length(1.0)

func _turn_camera(delta: float) -> void:
	# Gentle near the middle for aiming, quicker at the rim; slower again while the sights are on something.
	var n := _look_stick.length()
	if n < 0.10:
		return
	var push := pow((n - 0.10) / 0.90, 1.7)
	var rate := _look_stick / n * push * Vector2(2.3, 1.35) * GameState.look_speed
	if GameState.sights_on_target:
		rate *= 0.5
	GameState.touch_look_delta += rate * delta / 0.0052

func _set_steer(pt: Vector2) -> void:
	var v := clampf((pt.x - _steer_rect.get_center().x) / (_steer_rect.size.x * 0.34), -1.0, 1.0)
	_steer = 0.0 if absf(v) < 0.10 else v

func _set_pedal(pt: Vector2) -> void:
	_pedal = 1 if pt.x > _pedal_gas.position.x - 5.0 else -1

func _tap(id: String) -> void:
	match id:
		"menu": GameState.touch_menu_pressed.emit()
		"missions": GameState.touch_missions_pressed.emit()
		"door": GameState.touch_door_pressed.emit()
		"team": GameState.touch_team_pressed.emit()
		"armor": GameState.touch_armor_pressed.emit()
		"weapon": GameState.touch_weapon_pressed.emit()
		"reload": GameState.touch_reload_pressed.emit()
		"aim": GameState.aim_held = not GameState.aim_held
		"drop": GameState.touch_drop_pressed.emit()
		"gun": GameState.gun_wanted.emit()
		"flare": GameState.touch_flare_pressed.emit()
		"exit", "interact": GameState.touch_interact_pressed.emit()
		"low":
			GameState.touch_sprint_or_low_gear = not GameState.touch_sprint_or_low_gear
			AudioManager.play_sfx("click")

func _process(delta: float) -> void:
	if not visible:
		return
	_turn_camera(delta)
	var driving := _driving()
	if driving != _was_driving:
		_was_driving = driving
		_release_all()
		GameState.touch_sprint_or_low_gear = false
	if driving:
		GameState.touch_move = Vector2(_steer, float(_pedal))
		# Pressing reverse while rolling forward acts as the brake.
		GameState.touch_brake = _pedal < 0 and GameState.current_speed_kmh > 3.0
	elif not _touches.values().has("joy"):
		var home := Vector2(M + JOY_RADIUS + 22.0, size.y - M - JOY_RADIUS - 14.0)
		if _joy_center != home or _joy_knob != home:
			_joy_center = home
			_joy_knob = home
			_dirty = true
	if _sync_layout():
		_dirty = true
	_redraw_tick -= delta
	if _dirty or _redraw_tick <= 0.0:
		_dirty = false
		_redraw_tick = 0.14
		queue_redraw()

# ---------------------------------------------------------------- drawing

func _style(col: Color, down: bool = false) -> StyleBoxFlat:
	var key := [col, down]
	if not _styles.has(key):
		var sb := StyleBoxFlat.new()
		sb.bg_color = col.lightened(0.25) if down else col
		sb.border_color = Color(1.0, 0.92, 0.5) if down else Color(col.lightened(0.5), 0.75)
		sb.set_border_width_all(3 if down else 2)
		sb.set_corner_radius_all(18)
		_styles[key] = sb
	return _styles[key]

func _text(center: Vector2, txt: String, fs: int, max_w: float, col: Color = Color.WHITE) -> void:
	var key := "%s|%d|%d" % [txt, fs, int(max_w)]
	var fit: int = _fs_cache.get(key, -1)
	if fit < 0:
		fit = fs
		while fit > 13 and _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x > max_w:
			fit -= 1
		if _fs_cache.size() > 256:
			_fs_cache.clear()
		_fs_cache[key] = fit
	var y := center.y + (_font.get_ascent(fit) - _font.get_descent(fit)) * 0.5
	draw_string(_font, Vector2(center.x - max_w * 0.5, y), txt, HORIZONTAL_ALIGNMENT_CENTER, max_w, fit, col)

func _arrow(c: Vector2, dir: Vector2, s: float, col: Color) -> void:
	var n := dir.orthogonal()
	draw_colored_polygon(PackedVector2Array([c + dir * s, c - dir * s * 0.6 + n * s, c - dir * s * 0.6 - n * s]), col)

func _draw() -> void:
	if not visible or _zones.is_empty():
		return
	for id in _zones:
		var z: Dictionary = _zones[id]
		var r: Rect2 = z["rect"]
		draw_style_box(_style(z["col"], _pressed_zone.values().has(id)), r)
		if id == "interact":
			_draw_interact(r)
		elif id == "fire2":
			_text(r.get_center(), "แทง" if GameState.active_weapon().get("id", "") == "knife" else "ยิง", 30, r.size.x - 12.0)
		elif id == "fire":
			var w := GameState.active_weapon()
			if w.get("id", "knife") == "knife":
				_text(r.get_center(), "แทง", 40, r.size.x - 12.0)
			else:
				_text(r.get_center() - Vector2(0, 14), "ยิง", 40, r.size.x - 12.0)
				_text(r.get_center() + Vector2(0, 30), "%d / %d" % [w["mag"], GameState.ammo_carried[Weapons.DEF[w["id"]]["ammo"]]], 23, r.size.x - 12.0, Color(1.0, 0.95, 0.75))
		else:
			_text(r.get_center(), z["label"], 21, r.size.x - 12.0)
	_draw_status()
	if _driving():
		_draw_driving()
		_draw_look_stick()
	else:
		var on := _touches.values().has("joy")
		draw_circle(_joy_center, JOY_RADIUS, Color(0.04, 0.11, 0.19, 0.50 if on else 0.36))
		draw_arc(_joy_center, JOY_RADIUS, 0.0, TAU, 56, Color(0.42, 0.86, 1.0, 0.75), 3.0, true)
		draw_circle(_joy_knob, 46.0, Color(0.20, 0.78, 0.95, 0.85))
		if not on:
			_text(_joy_center, "เดิน", 22, 90.0, Color(0.02, 0.10, 0.16))
	_draw_look_stick()

func _draw_look_stick() -> void:
	var on := _touches.values().has("cam")
	draw_circle(_look_home, _look_radius, Color(0.16, 0.10, 0.03, 0.46 if on else 0.32))
	draw_arc(_look_home, _look_radius, 0.0, TAU, 56, Color(1.0, 0.76, 0.32, 0.75), 3.0, true)
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_arrow(_look_home + d * (_look_radius - 15.0), d, 8.0, Color(1.0, 0.85, 0.5, 0.7))
	var k := _look_home + _look_stick * (_look_radius - 18.0)
	draw_circle(k, _look_radius * 0.42, Color(1.0, 0.72, 0.26, 0.88))
	_text(k, "กล้อง", 20, _look_radius * 0.8, Color(0.16, 0.09, 0.0))

func _draw_interact(r: Rect2) -> void:
	if GameState.current_interact_visible:
		_text(r.get_center() - Vector2(0, 14), "แตะ", 38, r.size.x - 20.0)
		_text(r.get_center() + Vector2(0, 34), "โต้ตอบ", 22, r.size.x - 20.0, Color(1.0, 0.95, 0.75))
	else:
		_text(r.get_center(), "โต้ตอบ", 24, r.size.x - 20.0, Color(1, 1, 1, 0.55))

func _draw_driving() -> void:
	# Steering: one wide pad, slide the thumb left or right for more or less lock.
	draw_style_box(_style(C_BLUE, _touches.values().has("steer")), _steer_rect)
	var c := _steer_rect.get_center()
	var reach := _steer_rect.size.x * 0.34
	draw_line(c - Vector2(reach, 0), c + Vector2(reach, 0), Color(1, 1, 1, 0.22), 6.0)
	_arrow(c - Vector2(reach + 22.0, 0), Vector2.LEFT, 24.0, Color(1, 1, 1, 1.0 if _steer < 0.0 else 0.6))
	_arrow(c + Vector2(reach + 22.0, 0), Vector2.RIGHT, 24.0, Color(1, 1, 1, 1.0 if _steer > 0.0 else 0.6))
	draw_circle(c + Vector2(_steer * (reach - 24.0), 0), 40.0, Color(0.20, 0.78, 0.95, 0.9))
	_text(c + Vector2(_steer * (reach - 24.0), 0), "เลี้ยว", 21, 76.0, Color(0.02, 0.10, 0.16))

	draw_style_box(_style(C_GREEN, _pedal > 0), _pedal_gas)
	_arrow(_pedal_gas.get_center() - Vector2(0, 26), Vector2.UP, 30.0, Color.WHITE)
	_text(_pedal_gas.get_center() + Vector2(0, 46), "เดินหน้า", 25, _pedal_gas.size.x - 14.0)
	draw_style_box(_style(C_RED, _pedal < 0), _pedal_brake)
	_arrow(_pedal_brake.get_center() - Vector2(0, 24), Vector2.DOWN, 24.0, Color.WHITE)
	_text(_pedal_brake.get_center() + Vector2(0, 32), "เบรก / ถอย", 22, _pedal_brake.size.x - 12.0)

	# The dashboard shows the speed in first person.
	if GameState.camera_view != GameState.CameraView.FIRST_PERSON:
		var p := Vector2((_steer_rect.end.x + _pedal_brake.position.x) * 0.5, size.y - 52.0)
		if size.x < size.y:
			p.y -= 150.0
		draw_style_box(_style(C_DARK), Rect2(p - Vector2(62, 36), Vector2(124, 74)))
		_text(p - Vector2(0, 10), "%.0f" % absf(GameState.current_speed_kmh), 38, 110.0)
		_text(p + Vector2(0, 22), "กม./ชม.", 16, 110.0, Color(0.75, 0.9, 1.0))

func _draw_status() -> void:
	var o := Vector2(12, 12)
	# The explorer on the left; the driver also gets the two gauges that matter at the wheel.
	var left := [
		["อุ่น", GameState.crew_warmth / 100.0, Color(0.32, 0.78, 0.98)],
		["อิ่ม", GameState.crew_hunger / 100.0, Color(0.94, 0.58, 0.24)],
		["แรง", GameState.crew_stamina / 100.0, Color(0.95, 0.85, 0.22)],
	]
	var right: Array = []
	if GameState.crew_health < 98.5:
		right.append(["เจ็บ", GameState.crew_health / 100.0, Color(0.92, 0.30, 0.26)])
	if _driving():
		right.append(["น้ำมัน", GameState.fuel / GameState.MAX_FUEL_TANK, Color(0.95, 0.68, 0.18)])
		right.append(["รถ", GameUI.vehicle_condition() / 100.0, Color(0.42, 0.78, 0.62)])
	draw_style_box(_style(C_DARK), Rect2(o, VITALS_SIZE if not right.is_empty() else Vector2(130, VITALS_SIZE.y)))
	for i in left.size():
		_bar(o + Vector2(10, 9 + i * 25), left[i])
	for i in right.size():
		_bar(o + Vector2(134, 9 + i * 25), right[i])

	# Where am I, how far to go.
	var info := info_rect(size)
	draw_style_box(_style(C_DARK), info)
	_text(info.position + Vector2(info.size.x * 0.5, 18), GameState.current_room_name, 19, info.size.x - 20.0, Color(0.98, 0.86, 0.40))
	# The pads cover part of the dashboard, so first-person driving repeats the speed up here.
	var extra := "นอก %.0f°" % GameState.outside_temp
	if _driving() and GameState.camera_view == GameState.CameraView.FIRST_PERSON:
		extra = "%.0f กม./ชม." % absf(GameState.current_speed_kmh)
	_text(info.position + Vector2(info.size.x * 0.5, 41), "Omega อีก %.0f ม.  %s" % [GameState.distance_remaining, extra], 18, info.size.x - 20.0)
	var part := clampf(1.0 - GameState.distance_remaining / absf(GameState.DESTINATION_Z), 0.0, 1.0)
	var line := Rect2(info.position + Vector2(12, info.size.y - 9), Vector2(info.size.x - 24, 4))
	draw_rect(line, Color(1, 1, 1, 0.15))
	draw_rect(Rect2(line.position, Vector2(line.size.x * part, 4)), Color(0.28, 0.85, 0.68))
	if GameState.objective != "":
		_text(info.position + Vector2(info.size.x * 0.5, 64), GameState.objective, 17, info.size.x - 16.0, Color(1.0, 0.80, 0.42))

static func info_rect(vs: Vector2) -> Rect2:
	if vs.x < vs.y:
		return Rect2(12, 146, vs.x - 24.0, 88)
	var x0 := 12.0 + VITALS_SIZE.x + 10.0
	var x1 := vs.x - M - PILL.x * 3.0 - 16.0 - 10.0
	var w := minf(x1 - x0, 400.0)
	return Rect2((x0 + x1 - w) * 0.5, 12, w, 88)

func _bar(p: Vector2, d: Array) -> void:
	var part := clampf(d[1], 0.0, 1.0)
	var low := part < 0.25
	var col: Color = Color(1.0, 0.30, 0.25) if low else d[2]
	draw_string(_font, p + Vector2(0, 16), d[0], HORIZONTAL_ALIGNMENT_LEFT, 52, 16, col.lightened(0.45))
	var r := Rect2(p + Vector2(52, 5), Vector2(58, 12))
	draw_rect(r, Color(0, 0, 0, 0.5))
	draw_rect(Rect2(r.position, Vector2(r.size.x * part, r.size.y)), col)
