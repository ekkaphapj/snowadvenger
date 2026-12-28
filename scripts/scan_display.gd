class_name ScanDisplay
extends Control
## The rover's radar, and the floor plan of the building it is parked beside with everything alive in it.

var room: ControlRoom
var mode: String = "auto"  # "radar", "scan", or "auto": the building while there is one alongside
var _f: Font = load("res://assets/fonts/ui_bold.ttf")
var _beat: float = 0.0

const BAD := Color(1.0, 0.32, 0.24)
const GOOD := Color(0.35, 0.95, 0.60)
const WILD := Color(1.0, 0.80, 0.30)
const LINE := Color(0.30, 0.85, 0.75)

func showing() -> String:
	return ("scan" if not room.scan.is_empty() else "radar") if mode == "auto" else mode

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.012, 0.035, 0.040))
	if room == null:
		return
	if showing() == "scan":
		_draw_scan()
	else:
		_draw_radar()

func _t(at: Vector2, txt: String, px: float, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, w: float = -1.0) -> void:
	draw_string(_f, at, txt, align, w, int(px), col)

func _draw_radar() -> void:
	var u := minf(size.x, size.y) / 400.0
	var c := Vector2(size.x * 0.5, size.y * 0.5 + 8.0 * u)
	var r := minf(size.x, size.y) * 0.5 - 34.0 * u
	var far: float = room.sees
	var sc := r / far
	draw_circle(c, r, Color(0.02, 0.085, 0.080))
	for k in [50.0, 100.0, 150.0]:
		draw_arc(c, k * sc, 0.0, TAU, 56, Color(LINE, 0.28), 1.5 * u)
		_t(c + Vector2(3.0 * u, -k * sc - 3.0 * u), "%d" % k, 13 * u, Color(LINE, 0.55))
	draw_arc(c, r, 0.0, TAU, 72, Color(LINE, 0.75), 2.5 * u)
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(LINE, 0.18), u)
	draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(LINE, 0.18), u)
	var a := fmod(Time.get_ticks_msec() * 0.0014, TAU)
	var fan := PackedVector2Array([c])
	for i in range(11):
		fan.append(c + Vector2.from_angle(a - i * 0.06) * r)
	draw_colored_polygon(fan, Color(0.2, 1.0, 0.7, 0.13))
	draw_line(c, fan[1], Color(0.35, 1.0, 0.75, 0.8), 2.0 * u)
	var vr := room.cruiser.visual_root
	var at := func(p: Vector3) -> Vector2:
		var l := vr.to_local(p)
		return c + Vector2(l.x, l.z).limit_length(far) * sc
	for s in room.places():
		var q: Vector2 = at.call(s["pos"])
		if vr.global_position.distance_to(s["pos"]) < far:
			var h: Vector2 = Vector2(s["half"]) * sc
			draw_rect(Rect2(q - h, h * 2.0), Color(0.55, 0.75, 0.9, 0.35))
			draw_rect(Rect2(q - h, h * 2.0), Color(0.65, 0.85, 1.0, 0.8), false, 1.5 * u)
			_t(q + Vector2(-90 * u, -h.y - 5 * u), s["short"], 14 * u, Color(0.75, 0.88, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 180 * u)
			var inside := room.seen.filter(func(e): return e["indoors"] and is_instance_valid(e["c"]) and e["c"].global_position.distance_to(s["pos"]) < 16.0).size()
			if inside:
				_t(q + Vector2(-90 * u, h.y + 17 * u), "ในตึก %d ตัว" % inside, 15 * u, BAD, HORIZONTAL_ALIGNMENT_CENTER, 180 * u)
	for p in room.people():
		if not p["aboard"] and vr.global_position.distance_to(p["pos"]) < far:
			var q: Vector2 = at.call(p["pos"])
			draw_circle(q, 5.5 * u, GOOD)
			_t(q + Vector2(9 * u, 5 * u), p["name"], 15 * u, GOOD)
	var blink := int(Time.get_ticks_msec() / 350) % 2 == 0
	for s in room.seen:
		if not is_instance_valid(s["c"]):
			continue
		var q: Vector2 = at.call(s["c"].global_position)
		var col: Color = BAD if s["hostile"] else WILD
		if s["indoors"]:
			draw_circle(q, 3.5 * u, col) # named on the scan page
			continue
		draw_circle(q, 6.5 * u, col)
		if s["hostile"] and blink:
			draw_arc(q, 12.0 * u, 0.0, TAU, 20, col, 2.0 * u)
		_t(q + Vector2(-80 * u, 24 * u), "%s %.0f ม." % [s["name"], s["far"]], 15 * u, col, HORIZONTAL_ALIGNMENT_CENTER, 160 * u)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -11) * u, c + Vector2(7, 9) * u, c + Vector2(-7, 9) * u]), Color.WHITE)
	_t(Vector2(12, 26) * u, "เรดาร์สัตว์ร้าย", 21 * u, Color(0.75, 1.0, 0.9))
	var n := room.seen.filter(func(s): return s["hostile"]).size()
	_t(Vector2(size.x - 212 * u, 26 * u), "อันตราย %d ตัว" % n if n else "ปลอดภัย", 20 * u, BAD if n else GOOD, HORIZONTAL_ALIGNMENT_RIGHT, 200 * u)

func _draw_scan() -> void:
	var u := minf(size.x, size.y) / 400.0
	var s: Dictionary = room.scan
	_t(Vector2(12, 26) * u, "สแกนตึก", 21 * u, Color(0.75, 1.0, 0.9))
	if s.is_empty():
		for k in range(3):
			draw_arc(size * 0.5 - Vector2(0, 30 * u), (30.0 + k * 26.0) * u, PI * 1.2, PI * 1.8, 24, Color(LINE, 0.7 - k * 0.2), 4.0 * u)
		_t(Vector2(0, size.y * 0.5 + 40 * u), "จอดรถใกล้ตึกไม่เกิน %d ม. เพื่อสแกน" % int(ControlRoom.SCAN_REACH), 20 * u, Color(0.8, 0.92, 0.95), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		var next := room.nearest_place()
		if not next.is_empty():
			_t(Vector2(0, size.y * 0.5 + 72 * u), "ใกล้สุด: %s %.0f ม." % [next["name"], next["far"]], 18 * u, WILD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return
	_t(Vector2(110 * u, 26 * u), s["place"]["name"], 19 * u, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 122 * u)
	var part: float = s["part"]
	var levels: Array = s["place"]["levels"]
	var n := levels.size()
	var side := size.x > size.y * 1.15 and n > 1 # two floors next to each other on a wide screen
	var area := Rect2(14 * u, 44 * u, size.x - 28 * u, size.y - 96 * u)
	var half: Vector2 = s["place"]["half"]
	for i in range(n):
		var cell := area
		if n > 1:
			if side: cell = Rect2(area.position + Vector2(area.size.x * 0.5 * i, 0), area.size * Vector2(0.5, 1.0))
			else: cell = Rect2(area.position + Vector2(0, area.size.y * 0.5 * i), area.size * Vector2(1.0, 0.5))
		cell = cell.grow(-5 * u)
		var head := 18 * u if n > 1 else 0.0
		var sc := minf(cell.size.x / (half.x * 2.0), (cell.size.y - head) / (half.y * 2.0))
		var mid := cell.position + Vector2(cell.size.x * 0.5, head + (cell.size.y - head) * 0.5)
		if n > 1:
			_t(cell.position + Vector2(0, 14 * u), levels[i]["name"], 15 * u, Color(0.7, 0.88, 0.95), HORIZONTAL_ALIGNMENT_CENTER, cell.size.x)
		draw_rect(Rect2(mid - half * sc, half * sc * 2.0), Color(0.05, 0.13, 0.15))
		for rc: Rect2 in levels[i]["rooms"]:
			draw_rect(Rect2(mid + rc.position * sc, rc.size * sc), Color(LINE, 0.55), false, 1.5 * u)
		draw_rect(Rect2(mid - half * sc, half * sc * 2.0), LINE, false, 2.5 * u)
		if part < 1.0: # the beam passes over the building
			var x := mid.x - half.x * sc + half.x * sc * 2.0 * part
			draw_rect(Rect2(x - 14 * u, mid.y - half.y * sc, 14 * u, half.y * sc * 2.0), Color(0.3, 1.0, 0.8, 0.22))
			draw_line(Vector2(x, mid.y - half.y * sc), Vector2(x, mid.y + half.y * sc), Color(0.4, 1.0, 0.85), 2.0 * u)
		for m in s["marks"]:
			if m["level"] != i or (m["at"].x + half.x) / (half.x * 2.0) > part:
				continue
			var q: Vector2 = mid + Vector2(m["at"]) * sc
			var col: Color = BAD if m["bad"] else GOOD
			var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() * (0.009 if m["bad"] else 0.006) + m["at"].x)
			draw_circle(q, (8.0 + 7.0 * beat) * u, Color(col, 0.22))
			draw_circle(q, 5.5 * u, col)
	var bad: int = s["marks"].filter(func(m): return m["bad"]).size()
	var good: int = s["marks"].size() - bad
	var line := "กำลังสแกน %d%%" % int(part * 100.0)
	if part >= 1.0:
		line = "ไม่พบสิ่งมีชีวิต" if s["marks"].is_empty() else ("สัตว์ร้าย %d" % bad if bad else "") + ("   " if bad and good else "") + ("คน %d" % good if good else "")
	_t(Vector2(0, size.y - 20 * u), line, 22 * u, (BAD if bad else GOOD) if part >= 1.0 else Color(0.8, 0.95, 0.95), HORIZONTAL_ALIGNMENT_CENTER, size.x)
