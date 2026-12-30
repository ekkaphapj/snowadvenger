class_name ControlRoom
extends Node3D
## The control room on the upper deck: four cameras around the vehicle, gauges for everything that can
## run out or break, and the pump and repair controls. A companion who is good with engines can be
## posted here, and in co-op a friend can sit down at the console. See also ControlPanel.
## The rover's desk also has a radar that sees much further than the cameras, and scans buildings: see ScanDisplay.

const SCAN_REACH := 60.0   # metres from the vehicle to the wall of a building

var cruiser: SnowCruiser
var views: Array[SubViewport] = []
var panel_open: bool = false
var seen: Array[Dictionary] = []   # {c, name, dir, far, hostile}

var cams: Array = []               # from Vehicles
var sees: float = 65.0
var radar: bool = false
var scan: Dictionary = {}          # the building alongside: {place, part 0..1, marks: [{at, level, bad, name}]}

var feeds_open: bool = true        # the desk shows the cameras, not the radar or the radio
var _mount: Basis = Basis.IDENTITY
var _walls: Array[MeshInstance3D] = []
var _cams: Array[Camera3D] = []
var _radar_vp: SubViewport
var _scan_view: ScanDisplay
var _told: Dictionary = {}         # what was reported about each building
var _gauge_vp: SubViewport
var _gauges: Gauges
var _frame: int = 0
var _next: int = 0
var _tick: float = 0.0
var _warned: Dictionary = {}

func build(at: Vector3) -> void:
	# `at`: middle of the screen wall, which faces +x
	var size := Vector2i(384, 216) if GameState.is_mobile else Vector2i(576, 324)
	cams = cruiser.plan["cams"]
	sees = cruiser.plan["sees"]
	radar = cruiser.plan["radar"]
	var n := 0
	for d in cams:
		var vp := SubViewport.new()
		vp.size = size
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.scaling_3d_scale = 0.99 # same shaders as the main view
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 82.0
		cam.near = 0.1
		cam.far = 150.0
		vp.add_child(cam)
		cam.current = true
		views.append(vp)
		_cams.append(cam)
		if not radar:
			_walls.append(_screen(vp.get_texture(), at + Vector3(0.05, 0.31 - 0.59 * int(n / 2), 0.98 - 0.98 * (n % 2)), 0.93, 0.53, d["name"]))
		elif n < 2: # the other two are shown at the desk only
			_walls.append(_screen(vp.get_texture(), at + Vector3(0.05, 0.31 - 0.59 * n, 0.98), 0.93, 0.53, d["name"]))
		n += 1
	_gauge_vp = SubViewport.new()
	_gauge_vp.size = Vector2i(800, 1000)
	_gauge_vp.size_2d_override = Vector2i(400, 500)
	_gauge_vp.size_2d_override_stretch = true
	_gauge_vp.disable_3d = true
	_gauge_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_gauge_vp)
	_gauges = Gauges.new()
	_gauges.size = Vector2(400, 500)
	_gauges.room = self
	_gauge_vp.add_child(_gauges)
	_screen(_gauge_vp.get_texture(), at + Vector3(0.05, 0.015, -0.98), 0.90, 1.12, "")
	if radar:
		_radar_vp = SubViewport.new()
		_radar_vp.size = Vector2i(512, 640) if GameState.is_mobile else Vector2i(768, 960)
		_radar_vp.disable_3d = true
		_radar_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_radar_vp)
		_scan_view = ScanDisplay.new()
		_scan_view.room = self
		_scan_view.size = Vector2(_radar_vp.size)
		_radar_vp.add_child(_scan_view)
		_screen(_radar_vp.get_texture(), at + Vector3(0.05, 0.015, 0.0), 0.90, 1.12, "")

func repeat_radar(at: Vector3, w: float, h: float, rot: Vector3) -> void:
	# The same picture once more, on the dashboard: the middle part of the upright screen.
	var mi := _screen(_radar_vp.get_texture(), at, w, h, "")
	mi.rotation_degrees = rot
	var m: StandardMaterial3D = mi.material_override
	var part := (h / w) * 0.8 # of the height of the 4:5 picture
	m.uv1_scale = Vector3(1.0, part, 1.0)
	m.uv1_offset = Vector3(0.0, (1.0 - part) * 0.5, 0.0)

func _screen(tex: Texture2D, at: Vector3, w: float, h: float, label: String) -> MeshInstance3D:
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
	return mi

func watched() -> bool:
	# Is somebody in front of the screens?
	if panel_open:
		return true
	if GameState.player_mode != GameState.PlayerMode.ON_FOOT_IN_CRUISER or GameState.phase != GameState.Phase.PLAYING:
		return false
	var p := cruiser.visual_root.to_local(GameState.player_world_pos)
	var w: Array = cruiser.plan["watch"]
	return p.y > w[2] and p.z > w[0] and p.z < w[1]

func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		_look_around()
		if watched():
			_gauges.queue_redraw()
			_gauge_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_frame += 1
	if radar and _frame % 3 == 0 and not panel_open and (watched() or cruiser._interior_root.visible and GameState.player_mode == GameState.PlayerMode.DRIVING):
		_scan_view.queue_redraw()
		_radar_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not watched():
		return
	# One camera in every frame, in turn: the pictures keep moving and every frame costs the same.
	# They hang in stabilised mounts, so the bumps under the wheels do not shake them.
	var level := Basis(Vector3.UP, cruiser.heading_rad)
	_mount = level if _mount == Basis.IDENTITY else _mount
	var now := cruiser.visual_root.global_basis.orthonormalized()
	_mount = _mount.slerp(now, 1.0 - exp(-delta * 2.5)).orthonormalized()
	if GameState.is_mobile and _frame % 2 == 1:
		return
	var shown := _shown()
	if shown.is_empty():
		return
	_next = (_next + 1) % shown.size()
	var i: int = shown[_next]
	var d: Dictionary = cams[i]
	var turn := Basis(Vector3.UP, cruiser.heading_rad) * (Basis(Vector3.UP, _mount.get_euler().y).inverse() * _mount) # no lag when turning
	_cams[i].global_transform = Transform3D(turn * Basis.from_euler(Vector3(deg_to_rad(d["pitch"]), deg_to_rad(d["yaw"]), 0)), cruiser.visual_root.to_global(d["pos"]))
	views[i].render_target_update_mode = SubViewport.UPDATE_ONCE

## The cameras whose picture can be seen right now.
func _shown() -> Array:
	if panel_open:
		return range(cams.size()) if feeds_open else []
	var eye := get_viewport().get_camera_3d()
	var out: Array = []
	for i in range(_walls.size()):
		if eye and eye.is_position_in_frustum(_walls[i].global_position) or eye and eye.is_position_in_frustum(_walls[i].to_global(Vector3(0.45, 0, 0))) or eye and eye.is_position_in_frustum(_walls[i].to_global(Vector3(-0.45, 0, 0))):
			out.append(i)
	return out

func camera(i: int) -> Camera3D:
	return _cams[i]

func _look_around() -> void:
	seen.clear()
	var crew := cruiser.crew
	if crew == null:
		return
	for c in crew.wildlife.alive():
		var far: float = c.global_position.distance_to(cruiser.global_position)
		if far < sees:
			var l := cruiser.visual_root.to_local(c.global_position)
			var dir := "ด้านขวา" if l.x > 0.0 else "ด้านซ้าย"
			if l.z < -9.0 and absf(l.x) < -l.z:
				dir = "หน้ารถ"
			elif l.z > 10.0 and absf(l.x) < l.z:
				dir = "ท้ายรถ"
			seen.append({"c": c, "name": c.info["name"], "dir": dir, "far": far, "hostile": c.kind != "mammoth", "indoors": radar and cruiser.world_ref.is_sheltered(c.global_position)})
	seen.sort_custom(func(a, b): return a["far"] < b["far"])
	if radar:
		_scan_building(crew)
	# A friend at the console sees it: the driver hears about it.
	if NetworkManager.is_multiplayer and GameState.player_mode == GameState.PlayerMode.DRIVING and operator_name() != "":
		var s := fresh_contact()
		if not s.is_empty():
			GameState.notify("%s ที่จอควบคุม: %s %s เห็น%s %.0f ม." % [operator_name(), "เรดาร์" if radar else "กล้อง", s["dir"], s["name"], s["far"]], "warn")

## Something dangerous that has not been called out yet.
func fresh_contact() -> Dictionary:
	var now := GameState.expedition_elapsed_sec
	for s in seen:
		if s["hostile"] and not s["indoors"] and now - float(_warned.get(s["c"], -100.0)) > 35.0:
			_warned[s["c"]] = now
			if radar and GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE:
				AudioManager.play_sfx("radar_ping", -10.0)
			return s
	return {}

## Who is looking after the vehicle: a companion, a friend online, or nobody.
func operator_name() -> String:
	var op := operator()
	if op:
		return str(op.data["name"])
	return NetworkManager.friend_near(cruiser.plan["console"])

## A companion, ours or a friend's, on the chair.
func companion_at_desk() -> String:
	if cruiser.crew:
		for m in cruiser.crew.members:
			if m.alive and m.recruited and m.aboard and m.position.distance_to(cruiser.plan["console"]) < 0.4:
				return str(m.data["name"])
	return ""

# ------------------------------------------------------------------ the rover's radar
## Everything with walls: {id, name, short, pos, half, levels: [{y, name, rooms}], building, station}
func places() -> Array:
	if not _places.is_empty():
		return _places
	var w: AntarcticWorld = cruiser.world_ref
	for b in w.buildings:
		if b is Cave:
			continue
		var ys: Array = []
		for r in b.rooms:
			if not ys.any(func(y): return absf(y - float(r["y"])) < 0.5):
				ys.append(float(r["y"]))
		ys.sort()
		ys.reverse() # the upper floor first
		var mid := b.outer.get_center()
		var levels: Array = []
		for k in range(ys.size()):
			var rects: Array = []
			for r in b.rooms:
				if absf(ys[k] - float(r["y"])) < 0.5:
					rects.append(Rect2((r["rect"] as Rect2).position - mid, (r["rect"] as Rect2).size))
			levels.append({"y": ys[k], "rooms": rects, "name": ("ชั้นบน" if k == 0 else "ใต้ดิน") if b != w.hq else ("ชั้น 2" if k == 0 else "ชั้น 1")})
		var t := "ศูนย์วิจัย Alpha" if b == w.hq else b.title
		_places.append({"id": b, "name": t, "short": t, "pos": b.global_position + Vector3(mid.x, 0, mid.y), "half": b.outer.size * 0.5, "levels": levels})
	for st in w.abandoned_stations:
		var half := Vector2(st["half_w"], st["half_d"])
		_places.append({"id": st["id"], "name": st["name"], "short": str(st["name"]).replace("สถานีวิจัยทิ้งร้าง ", "สถานี "), "pos": st["center"], "half": half, "levels": [{"y": 0.3, "name": "", "rooms": [Rect2(-half, half * 2.0)]}]})
	return _places

var _places: Array = []

func _gap(p: Dictionary) -> float:
	# From the vehicle to the nearest wall
	var d := cruiser.global_position - Vector3(p["pos"])
	var h: Vector2 = p["half"]
	return Vector2(maxf(absf(d.x) - h.x, 0.0), maxf(absf(d.z) - h.y, 0.0)).length()

func nearest_place() -> Dictionary:
	var best := {}
	for p in places():
		var g := _gap(p)
		if best.is_empty() or g < best["far"]:
			best = {"name": p["name"], "far": g, "place": p}
	return best

func people() -> Array:
	# Everyone on our side: {name, pos, aboard}
	var out: Array = []
	for m in (cruiser.crew.members.filter(func(o): return o.recruited and o.alive) if cruiser.crew else []):
		out.append({"name": m.data["name"], "pos": m.global_position, "aboard": m.aboard})
	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
		out.append({"name": "คุณ", "pos": GameState.player_world_pos, "aboard": false})
	for p in NetworkManager.remote_players:
		if int(p.get("mode", 1)) == GameState.PlayerMode.ON_FOOT_OUTSIDE:
			out.append({"name": str(p.get("name", "เพื่อน")), "pos": Vector3(float(p.get("wx", 0.0)), float(p.get("wy", 0.0)), float(p.get("wz", 0.0))), "aboard": false})
	return out

func _scan_building(crew: CrewManager) -> void:
	var near := nearest_place()
	if near.is_empty() or float(near["far"]) > SCAN_REACH or absf(cruiser.velocity_fwd) > 0.8:
		scan = {}
		return
	var p: Dictionary = near["place"]
	if scan.is_empty() or not is_same(scan["place"]["id"], p["id"]):
		scan = {"place": p, "part": 0.0, "marks": []}
	scan["part"] = minf(1.0, float(scan["part"]) + 0.11)
	var marks: Array = []
	var put := func(at: Vector3, bad: bool, who: String) -> void:
		var l: Vector3 = at - Vector3(p["pos"])
		if absf(l.x) > p["half"].x or absf(l.z) > p["half"].y:
			return
		var best := 0
		for i in range(p["levels"].size()):
			if absf(l.y - float(p["levels"][i]["y"])) < absf(l.y - float(p["levels"][best]["y"])):
				best = i
		marks.append({"at": Vector2(l.x, l.z), "level": best, "bad": bad, "name": who})
	if crew.wildlife._awake.has(p["id"]):
		for c in crew.wildlife.alive():
			put.call(c.global_position, true, c.info["name"])
	else: # still asleep in there
		for l in crew.wildlife._lairs.get(p["id"], []):
			var o: Vector3 = p["id"].global_position if p["id"] is Building else p["pos"]
			put.call(o + l[1], true, "")
	for m in crew.members:
		if m.alive and not m.aboard and (m.recruited or m.passenger or m.hideout.x != INF or not m.data.has("look")):
			put.call(m.global_position if m.hideout.x == INF else m.hideout, false, m.data["name"])
	for o in people():
		if o["name"] == "คุณ" or not crew.members.any(func(m): return m.data["name"] == o["name"]):
			if not o["aboard"]:
				put.call(o["pos"], false, o["name"])
	scan["marks"] = marks
	if scan["part"] >= 1.0:
		_report(crew, p, marks)

func _report(crew: CrewManager, p: Dictionary, marks: Array) -> void:
	# Whoever sits at the desk says what is in there; without an operator the computer tells those on board.
	var bad := marks.filter(func(m): return m["bad"]).size()
	var strangers := marks.filter(func(m): return not m["bad"] and not people().any(func(o): return o["name"] == m["name"])).size()
	if p["id"] is Building and p["id"] == cruiser.world_ref.hq:
		return
	if _told.has(p["id"]):
		return
	var found := "ไม่พบสิ่งมีชีวิต"
	if bad or strangers:
		found = "พบ" + ("สัตว์ร้าย %d ตัว" % bad if bad else "") + (" และ" if bad and strangers else "") + ("คน %d คน" % strangers if strangers else "")
	var op := operator()
	if op:
		_told[p["id"]] = true
		op.say("scan", {"site": p["short"], "found": found})
	elif GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE:
		_told[p["id"]] = true
		AudioManager.play_sfx("click")
		GameState.notify("สแกน %s: %s" % [p["short"], found], "danger" if bad else "good")

func reset() -> void:
	_told.clear()
	_warned.clear()
	scan = {}

## The companion at the desk, if there is one.
func operator() -> CrewMember:
	if cruiser.crew:
		for m in cruiser.crew.members.filter(func(o): return o.recruited and o.alive):
			if m.order in ["operate", "guard"] and m.aboard:
				return m
	return null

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
