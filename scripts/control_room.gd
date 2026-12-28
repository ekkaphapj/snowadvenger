class_name ControlRoom
extends Node3D
## The control room on the upper deck: four cameras around the vehicle, gauges for everything that can
## run out or break, and the pump and repair controls. A companion who is good with engines can be
## posted here, and in co-op a friend can sit down at the console. See also ControlPanel.

const CAMS := [
	{"name": "หน้ารถ", "pos": Vector3(0.0, 6.35, -8.15), "yaw": 0.0, "pitch": -20.0},
	{"name": "ท้ายรถ", "pos": Vector3(-0.4, 6.15, 10.02), "yaw": 180.0, "pitch": -20.0},
	{"name": "ด้านซ้าย", "pos": Vector3(-2.88, 5.95, 2.6), "yaw": 90.0, "pitch": -20.0},
	{"name": "ด้านขวา", "pos": Vector3(2.88, 5.95, 2.6), "yaw": -90.0, "pitch": -20.0},
]
const SEAT := Vector3(-1.10, SnowCruiser.DECK2_Y, 3.05)
const RANGE := 65.0

var cruiser: SnowCruiser
var views: Array[SubViewport] = []
var panel_open: bool = false
var seen: Array[Dictionary] = []   # {c, name, dir, far, hostile}

var _cams: Array[Camera3D] = []
var _gauge_vp: SubViewport
var _frame: int = 0
var _next: int = 0
var _tick: float = 0.0
var _warned: Dictionary = {}

func build(at: Vector3) -> void:
	# `at`: middle of the screen wall, which faces +x
	var size := Vector2i(384, 216) if GameState.is_mobile else Vector2i(640, 360)
	var n := 0
	for d in CAMS:
		var vp := SubViewport.new()
		vp.size = size
		vp.scaling_3d_scale = 0.99 # same shaders as the main view
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 82.0
		cam.near = 0.1
		cam.far = 240.0
		vp.add_child(cam)
		cam.current = true
		views.append(vp)
		_cams.append(cam)
		_screen(vp.get_texture(), at + Vector3(0.05, 0.31 - 0.59 * int(n / 2), 0.98 - 0.98 * (n % 2)), 0.93, 0.53, d["name"])
		n += 1
	_gauge_vp = SubViewport.new()
	_gauge_vp.size = Vector2i(800, 1000)
	_gauge_vp.size_2d_override = Vector2i(400, 500)
	_gauge_vp.size_2d_override_stretch = true
	_gauge_vp.disable_3d = true
	_gauge_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_gauge_vp)
	var g := Gauges.new()
	g.size = Vector2(400, 500)
	g.room = self
	_gauge_vp.add_child(g)
	_screen(_gauge_vp.get_texture(), at + Vector3(0.05, 0.015, -0.98), 0.90, 1.12, "")

func _screen(tex: Texture2D, at: Vector3, w: float, h: float, label: String) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = at
	mi.rotation_degrees.y = 90.0
	add_child(mi)
	if label != "":
		var lb := Label3D.new()
		lb.text = label
		lb.font = load("res://assets/fonts/ui_bold.ttf")
		lb.font_size = 48
		lb.pixel_size = 0.0012
		lb.outline_size = 10
		lb.double_sided = false
		lb.position = at + Vector3(0.006, h * 0.5 - 0.04, 0.0)
		lb.rotation_degrees.y = 90.0
		add_child(lb)

func watched() -> bool:
	# Is somebody in front of the screens?
	if panel_open:
		return true
	if GameState.player_mode != GameState.PlayerMode.ON_FOOT_IN_CRUISER or GameState.phase != GameState.Phase.PLAYING:
		return false
	var p := cruiser.visual_root.to_local(GameState.player_world_pos)
	return p.y > 3.0 and p.z > 1.1 and p.z < 4.95

func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		_look_around()
		if watched():
			_gauge_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not watched():
		return
	# One camera at a time, like a real multiplexer: it costs a fraction of a second view of the world.
	_frame += 1
	if _frame % (5 if GameState.is_mobile else 3) == 0:
		_next = (_next + 1) % CAMS.size()
		var d: Dictionary = CAMS[_next]
		var basis := cruiser.visual_root.global_basis.orthonormalized() * Basis.from_euler(Vector3(deg_to_rad(d["pitch"]), deg_to_rad(d["yaw"]), 0))
		_cams[_next].global_transform = Transform3D(basis, cruiser.visual_root.to_global(d["pos"]))
		views[_next].render_target_update_mode = SubViewport.UPDATE_ONCE

func camera(i: int) -> Camera3D:
	return _cams[i]

func _look_around() -> void:
	seen.clear()
	var crew := cruiser.crew
	if crew == null:
		return
	for c in crew.wildlife.alive():
		var far: float = c.global_position.distance_to(cruiser.global_position)
		if far < RANGE:
			var l := cruiser.visual_root.to_local(c.global_position)
			var dir := "ด้านขวา" if l.x > 0.0 else "ด้านซ้าย"
			if l.z < -9.0 and absf(l.x) < -l.z:
				dir = "หน้ารถ"
			elif l.z > 10.0 and absf(l.x) < l.z:
				dir = "ท้ายรถ"
			seen.append({"c": c, "name": c.info["name"], "dir": dir, "far": far, "hostile": c.kind != "mammoth"})
	seen.sort_custom(func(a, b): return a["far"] < b["far"])
	# A friend at the console sees it: the driver hears about it.
	if NetworkManager.is_multiplayer and GameState.player_mode == GameState.PlayerMode.DRIVING and operator_name() != "":
		var s := fresh_contact()
		if not s.is_empty():
			GameState.notify("%s ในห้องควบคุม: กล้อง%s เห็น%s %.0f ม." % [operator_name(), s["dir"], s["name"], s["far"]], "warn")

## Something dangerous that has not been called out yet.
func fresh_contact() -> Dictionary:
	var now := GameState.expedition_elapsed_sec
	for s in seen:
		if s["hostile"] and now - float(_warned.get(s["c"], -100.0)) > 35.0:
			_warned[s["c"]] = now
			return s
	return {}

## Who is looking after the vehicle: a companion, a friend online, or nobody.
func operator_name() -> String:
	if cruiser.crew:
		for m in cruiser.crew.team():
			if m.order == "operate" and m.aboard:
				return str(m.data["name"])
	for p in NetworkManager.remote_players:
		if "ห้องควบคุม" in str(p.get("room_name", "")):
			return str(p.get("name", "เพื่อน"))
	return ""

static func rows() -> Array:
	var gs := GameState
	return [
		["น้ำมันถังหลัก", gs.fuel / gs.MAX_FUEL_TANK, "%.0f ลิตร" % gs.fuel],
		["น้ำมันสำรอง", clampf(gs.reserve_fuel / 200.0, 0.0, 1.0), "%.0f ลิตร" % gs.reserve_fuel],
		["เครื่องยนต์", gs.engine_integrity / 100.0, "%.0f%%" % gs.engine_integrity],
		["ตัวถัง", gs.hull_integrity / 100.0, "%.0f%%" % gs.hull_integrity],
		["ล้อและช่วงล่าง", gs.tire_integrity / 100.0, "%.0f%%" % gs.tire_integrity],
	]

static func colour(v: float) -> Color:
	return Color(0.30, 0.90, 0.60) if v > 0.6 else (Color(1.0, 0.74, 0.22) if v > 0.3 else Color(1.0, 0.32, 0.24))

## The upright screen beside the cameras.
class Gauges extends Control:
	var room: ControlRoom
	var _f: Font = load("res://assets/fonts/ui_bold.ttf")

	func _ready() -> void:
		var t := Timer.new()
		t.wait_time = 0.5
		t.autostart = true
		t.timeout.connect(queue_redraw)
		add_child(t)

	func _draw() -> void:
		var gs := GameState
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.05, 0.08))
		draw_string(_f, Vector2(18, 38), "สภาพรถ", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color(0.75, 0.92, 1.0))
		var who := room.operator_name()
		draw_string(_f, Vector2(130, 38), "ผู้ดูแล: " + who if who != "" else "ไม่มีผู้ดูแล", HORIZONTAL_ALIGNMENT_RIGHT, 252, 20, Color(0.4, 0.95, 0.65) if who != "" else Color(1, 0.65, 0.3))
		var y := 62.0
		for r in ControlRoom.rows():
			draw_string(_f, Vector2(18, y + 22), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(0.85, 0.92, 0.97))
			draw_string(_f, Vector2(200, y + 22), r[2], HORIZONTAL_ALIGNMENT_RIGHT, 182, 21, Color.WHITE)
			draw_rect(Rect2(18, y + 31, 364, 13), Color(1, 1, 1, 0.12))
			draw_rect(Rect2(18, y + 31, 364.0 * clampf(r[1], 0.0, 1.0), 13), ControlRoom.colour(r[1]))
			y += 58.0
		draw_string(_f, Vector2(18, y + 24), "อะไหล่ %d   ในรถ %+.0f°   นอก %.0f°" % [gs.spare_parts, gs.cabin_temp, gs.outside_temp], HORIZONTAL_ALIGNMENT_LEFT, 364, 20, Color(0.75, 0.88, 0.96))
		y += 42.0
		if room.seen.is_empty():
			draw_string(_f, Vector2(18, y + 26), "รอบรถปลอดภัย", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.4, 0.95, 0.65))
		for s in room.seen.slice(0, 3):
			draw_string(_f, Vector2(18, y + 24), "%s • %s %.0f ม." % [s["dir"], s["name"], s["far"]], HORIZONTAL_ALIGNMENT_LEFT, 364, 20, Color(1.0, 0.45, 0.35) if s["hostile"] else Color(0.95, 0.88, 0.6))
			y += 27.0
