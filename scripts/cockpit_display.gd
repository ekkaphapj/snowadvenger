class_name CockpitDisplay
extends Control
# The single wide instrument panel in the cockpit: speed, navigation scope, vehicle condition.
# Drawn at a 6:1 ratio into a SubViewport and shown on the curved dashboard glass.

const LINE := Color(0.45, 0.88, 1.0)
const DIM := Color(0.45, 0.70, 0.85, 0.34)
const TEXT := Color(0.90, 0.97, 1.0)
const LABEL := Color(0.56, 0.74, 0.86)
const WARN := Color(1.0, 0.70, 0.22)
const DANGER := Color(1.0, 0.30, 0.24)
const SCOPE_RANGE_M := 420.0
const TOP_SPEED_KMH := 70.0

var _bold: Font = load("res://assets/fonts/ui_bold.ttf")
var _regular: Font = load("res://assets/fonts/ui_regular.ttf")
var _u: float = 1.0 # one design unit; the layout is 1200 x 200 units

func _text(pos: Vector2, s: String, px: float, col: Color, font: Font = _bold, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		width = 240.0
		pos.x -= 120.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		width = 240.0
		pos.x -= 240.0
	draw_string(font, pos * _u, s, align, width * _u if width > 0.0 else -1.0, int(px * _u), col)

func _draw() -> void:
	_u = size.x / 1200.0
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.008, 0.018, 0.030))
	_draw_speed(Vector2(215, 112))
	_draw_scope(Vector2(600, 100), 90.0)
	_draw_condition(Vector2(800, 34))
	for x in [405.0, 755.0]:
		draw_line(Vector2(x, 45) * _u, Vector2(x, 155) * _u, Color(LINE, 0.12), 1.5 * _u)

func _draw_speed(c: Vector2) -> void:
	var speed := absf(GameState.current_speed_kmh)
	var a0 := deg_to_rad(158.0)
	var a1 := deg_to_rad(382.0)
	draw_arc(c * _u, 88.0 * _u, a0, a1, 48, DIM, 5.0 * _u, true)
	var f := clampf(speed / TOP_SPEED_KMH, 0.0, 1.0)
	if f > 0.01:
		draw_arc(c * _u, 88.0 * _u, a0, lerpf(a0, a1, f), 48, LINE, 7.0 * _u, true)
	_text(c + Vector2(0, 22), "%.0f" % speed, 80, TEXT, _bold, HORIZONTAL_ALIGNMENT_CENTER)
	_text(c + Vector2(0, 50), "km/h", 21, LABEL, _regular, HORIZONTAL_ALIGNMENT_CENTER)
	# Gear, beside the dial
	var gear := "D"
	if GameState.current_speed_kmh < -0.8:
		gear = "R"
	elif speed < 0.8:
		gear = "N"
	elif GameState.low_gear:
		gear = "L"
	_text(Vector2(352, 118), gear, 50, WARN if gear == "R" else LINE, _bold, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(352, 146), "GEAR", 17, LABEL, _regular, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(72, 118), "%+.0f°" % GameState.outside_temp, 32, TEXT, _bold, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(72, 146), "OUTSIDE", 17, LABEL, _regular, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_scope(c: Vector2, r: float) -> void:
	# Vehicle in the lower part, so most of the scope shows what lies ahead.
	var here := c + Vector2(0, r * 0.45)
	draw_circle(c * _u, r * _u, Color(0.02, 0.07, 0.10))
	for k in [0.5, 1.0]:
		draw_arc(here * _u, r * k * _u, PI, TAU, 32, Color(LINE, 0.13), 1.5 * _u, true)
	var h := GameState.vehicle_heading_rad
	var ch := cos(h)
	var sh := sin(h)
	var scale_px := r * 1.35 / SCOPE_RANGE_M
	var at := func(x: float, z: float) -> Vector2:
		var dx := x - GameState.vehicle_pos.x
		var dz := z - GameState.vehicle_pos.z
		return here + Vector2(dx * ch - dz * sh, dx * sh + dz * ch) * scale_px
	var inside := func(p: Vector2) -> bool: return p.distance_to(c) < r * 0.93

	for lk in GameState.radar_lakes:
		var p: Vector2 = at.call(float(lk["x"]), float(lk["z"]))
		var lr := minf(float(lk["rx"]) * scale_px, r * 0.93 - p.distance_to(c))
		if lr > 3.0:
			draw_circle(p * _u, lr * _u, Color(0.20, 0.55, 0.85, 0.30))
	for cr in GameState.radar_crevasses:
		var z := float(cr["z"])
		if absf(z - GameState.vehicle_pos.z) > SCOPE_RANGE_M * 1.2:
			continue
		# The fissure in red with a gap at the bridge: steer for the gap.
		var bx := float(cr["bridge_x"])
		for i in range(-7, 8):
			var x0 := i * 20.0
			if absf(x0 + 10.0 - bx) < 15.0:
				continue
			var p0: Vector2 = at.call(x0, z)
			var p1: Vector2 = at.call(x0 + 20.0, z)
			if inside.call(p0) and inside.call(p1):
				draw_line(p0 * _u, p1 * _u, Color(DANGER, 0.9), 3.5 * _u)
		var b: Vector2 = at.call(bx, z)
		if inside.call(b):
			draw_circle(b * _u, 5.0 * _u, Color(0.35, 1.0, 0.62))
	for st in GameState.radar_stations:
		if st["looted"]:
			continue
		var p: Vector2 = at.call(st["pos"].x, st["pos"].z)
		if inside.call(p):
			var s := 6.0
			draw_colored_polygon(PackedVector2Array([(p + Vector2(0, -s)) * _u, (p + Vector2(s, 0)) * _u, (p + Vector2(0, s)) * _u, (p + Vector2(-s, 0)) * _u]), WARN)
	for b in GameState.radar_boulders:
		var p: Vector2 = at.call(b.x, b.z)
		if inside.call(p):
			draw_circle(p * _u, 4.5 * _u, DANGER)

	draw_arc(c * _u, r * _u, 0.0, TAU, 72, Color(LINE, 0.55), 2.0 * _u, true)
	# Destination bearing on the rim
	var to := (at.call(0.0, GameState.DESTINATION_Z) - here as Vector2).normalized()
	var m := c + to * r
	var side := to.orthogonal() * 8.0
	draw_colored_polygon(PackedVector2Array([(m + to * 3.0) * _u, (m - to * 13.0 + side) * _u, (m - to * 13.0 - side) * _u]), Color(0.35, 1.0, 0.62))
	draw_colored_polygon(PackedVector2Array([(here + Vector2(0, -11)) * _u, (here + Vector2(8, 8)) * _u, (here + Vector2(0, 4)) * _u, (here + Vector2(-8, 8)) * _u]), TEXT)

	_text(Vector2(463, 96), "%.1f" % (GameState.distance_remaining / 1000.0), 36, TEXT, _bold, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(463, 122), "km", 19, LABEL, _regular, HORIZONTAL_ALIGNMENT_CENTER)
	var alert := ""
	if GameState.active_avalanche:
		alert = "AVALANCHE"
	elif GameState.weather == GameState.Weather.BLIZZARD:
		alert = "STORM"
	if alert != "":
		_text(Vector2(724, 106), alert.left(1) + alert.substr(1).to_lower(), 19, DANGER, _bold, HORIZONTAL_ALIGNMENT_CENTER)

func _draw_condition(o: Vector2) -> void:
	var rows := [
		["Fuel", GameState.fuel / GameState.MAX_FUEL_TANK, "%.0f L" % GameState.fuel],
		["Engine", GameState.engine_integrity / 100.0, "%.0f%%" % GameState.engine_integrity],
		["Hull", GameState.hull_integrity / 100.0, "%.0f%%" % GameState.hull_integrity],
		["Tires", GameState.tire_integrity / 100.0, "%.0f%%" % GameState.tire_integrity],
	]
	for i in range(rows.size()):
		var y := o.y + i * 41.0
		var f := clampf(rows[i][1], 0.0, 1.0)
		var col := DANGER if f < 0.2 else (WARN if f < 0.4 else LINE)
		_text(Vector2(o.x, y + 13), rows[i][0], 22, LABEL, _regular)
		draw_line(Vector2(o.x + 88, y + 6) * _u, Vector2(o.x + 268, y + 6) * _u, DIM, 6.0 * _u)
		draw_line(Vector2(o.x + 88, y + 6) * _u, Vector2(o.x + 88 + 180.0 * f, y + 6) * _u, col, 6.0 * _u)
		_text(Vector2(o.x + 360, y + 14), rows[i][2], 25, TEXT if f >= 0.4 else col, _bold, HORIZONTAL_ALIGNMENT_RIGHT)
