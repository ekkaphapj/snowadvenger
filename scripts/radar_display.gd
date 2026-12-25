extends Control
class_name RadarDisplay

var _sweep_angle: float = 0.0
var _redraw_in: float = 0.0
var _font: Font
@export var radar_range_m: float = 480.0

func _ready() -> void:
	_font = load("res://assets/fonts/ui_bold.ttf")

func _process(delta: float) -> void:
	_sweep_angle = fmod(_sweep_angle + delta * 1.85, TAU)
	_redraw_in -= delta
	if _redraw_in <= 0.0 and is_visible_in_tree():
		_redraw_in = 0.03
		queue_redraw()

func _draw() -> void:
	var sz := size
	if sz.x < 10.0 or sz.y < 10.0:
		return
	var center := sz * 0.5
	var radius := minf(sz.x, sz.y) * 0.44

	# Deep sci-fi cockpit radar glass background
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.06, 0.10, 0.96), true)
	draw_circle(center, radius, Color(0.03, 0.11, 0.15, 1.0))

	# Concentric range rings & crosshairs
	for f in [0.33, 0.66, 1.0]:
		draw_arc(center, radius * f, 0.0, TAU, 64, Color(0.10, 0.68, 0.62, 0.42 if f < 1.0 else 0.85), 2.0)
	draw_line(center - Vector2(radius, 0), center + Vector2(radius, 0), Color(0.10, 0.58, 0.55, 0.30), 1.5)
	draw_line(center - Vector2(0, radius), center + Vector2(0, radius), Color(0.10, 0.58, 0.55, 0.30), 1.5)

	# Rotating phosphor radar sweep cone
	var sweep_pts := PackedVector2Array([center])
	var cone_steps := 14
	for i in range(cone_steps + 1):
		var a := _sweep_angle - 0.55 * (float(i) / float(cone_steps))
		sweep_pts.append(center + Vector2(cos(a), sin(a)) * radius)
	draw_colored_polygon(sweep_pts, Color(0.12, 0.95, 0.72, 0.16))
	draw_line(center, center + Vector2(cos(_sweep_angle), sin(_sweep_angle)) * radius, Color(0.28, 1.0, 0.78, 0.85), 2.2)

	# Transform world relative delta into vehicle-relative radar coordinates
	# Forward (-Z rotated by heading) points UP (-Y on 2D radar)!
	var vpos := GameState.vehicle_pos
	var h := GameState.vehicle_heading_rad
	var cos_h := cos(h)
	var sin_h := sin(h)

	# Draw rotating N / E / S / W compass markers on radar rim
	var dirs := [
		{"lbl": "N", "wx": 0.0, "wz": -1.0, "col": Color(0.35, 1.0, 0.72)},
		{"lbl": "S", "wx": 0.0, "wz": 1.0,  "col": Color(0.55, 0.78, 0.88)},
		{"lbl": "E", "wx": 1.0, "wz": 0.0,  "col": Color(0.55, 0.78, 0.88)},
		{"lbl": "W", "wx": -1.0, "wz": 0.0, "col": Color(0.55, 0.78, 0.88)},
	]
	for d in dirs:
		var rx: float = d["wx"] * cos_h - d["wz"] * sin_h
		var ry: float = d["wx"] * sin_h + d["wz"] * cos_h
		var pt := center + Vector2(rx, ry) * (radius * 0.88)
		if _font:
			draw_string(_font, pt + Vector2(-5, 5), d["lbl"], HORIZONTAL_ALIGNMENT_CENTER, -1, int(maxf(radius * 0.13, 11.0)), d["col"])

	# 0. Plot Frozen Glacial Lakes (translucent deep sapphire ellipses!)
	for lk in GameState.radar_lakes:
		var ldx := float(lk["x"]) - vpos.x
		var ldz := float(lk["z"]) - vpos.z
		if Vector2(ldx, ldz).length() < radar_range_m * 1.15:
			var lpt := _world_to_radar(ldx, ldz, cos_h, sin_h, center, radius)
			var lrad := clampf(((float(lk["rx"]) + float(lk["rz"])) * 0.5) / radar_range_m * (radius * 0.90), 8.0, radius * 0.36)
			draw_circle(lpt, lrad, Color(0.08, 0.46, 0.78, 0.34))
			draw_arc(lpt, lrad, 0.0, TAU, 24, Color(0.28, 0.82, 1.0, 0.72), 1.5)

	# 1. Plot upcoming Glacial Crevasses (cyan horizontal fissure bar + bright green snow bridge dot!)
	for cr in GameState.radar_crevasses:
		var dz: float = float(cr["z"]) - vpos.z
		var dx_b: float = float(cr["bridge_x"]) - vpos.x
		if absf(dz) < radar_range_m:
			var r_left := _world_to_radar(-65.0 - vpos.x, dz, cos_h, sin_h, center, radius)
			var r_right := _world_to_radar(65.0 - vpos.x, dz, cos_h, sin_h, center, radius)
			draw_line(r_left, r_right, Color(0.18, 0.75, 1.0, 0.65), 2.5)
			var r_br := _world_to_radar(dx_b, dz, cos_h, sin_h, center, radius)
			draw_circle(r_br, maxf(radius * 0.045, 3.5), Color(0.28, 1.0, 0.55))

	# 2. Plot Abandoned Research Stations (gold diamond blips!)
	for st in GameState.radar_stations:
		var spos: Vector3 = st["pos"]
		var dx := spos.x - vpos.x
		var dz := spos.z - vpos.z
		var dist := Vector2(dx, dz).length()
		if dist < radar_range_m * 1.15:
			var pt := _world_to_radar(dx, dz, cos_h, sin_h, center, radius)
			var col := Color(0.45, 0.52, 0.56, 0.6) if st["looted"] else Color(1.0, 0.78, 0.18, 1.0)
			var s := maxf(radius * 0.055, 4.5)
			draw_colored_polygon(PackedVector2Array([
				pt + Vector2(0, -s), pt + Vector2(s, 0), pt + Vector2(0, s), pt + Vector2(-s, 0)
			]), col)

	# 3. Plot Active Avalanche Boulders (flashing bright red!)
	for bpos in GameState.radar_boulders:
		var pt := _world_to_radar(bpos.x - vpos.x, bpos.z - vpos.z, cos_h, sin_h, center, radius)
		draw_circle(pt, maxf(radius * 0.05, 4.0), Color(1.0, 0.22, 0.18, 0.95))

	# 4. Plot Destination Station Omega (bright pulsing emerald beacon clamped to rim!)
	var odx := 0.0 - vpos.x
	var odz := GameState.DESTINATION_Z - vpos.z
	var opt := _world_to_radar(odx, odz, cos_h, sin_h, center, radius, true)
	var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.008)
	draw_circle(opt, maxf(radius * 0.075, 5.5) * pulse, Color(0.20, 1.0, 0.65, 1.0))
	draw_arc(opt, maxf(radius * 0.11, 8.0), 0.0, TAU, 24, Color(0.30, 1.0, 0.72, 0.8), 1.8)

	# 5. Center Snow Cruiser Arrow (always pointing UP!)
	var a_sz := maxf(radius * 0.085, 6.0)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, -a_sz),
		center + Vector2(a_sz * 0.68, a_sz * 0.75),
		center + Vector2(0, a_sz * 0.35),
		center + Vector2(-a_sz * 0.68, a_sz * 0.75),
	]), Color(1.0, 0.32, 0.24, 1.0))

	# Top/bottom subtle telemetry readout on radar screen
	if _font and radius >= 55.0:
		var fsz := int(maxf(radius * 0.11, 11.0))
		draw_string(_font, Vector2(10, fsz + 6), "RADAR • OMEGA %.0fM" % GameState.distance_remaining, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.32, 1.0, 0.78))
		draw_string(_font, Vector2(10, sz.y - 8), "HDG %03d° | %.0f KM/H" % [int(fposmod(-GameState.vehicle_heading_deg, 360.0)), absf(GameState.current_speed_kmh)], HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.98, 0.84, 0.38))

func _world_to_radar(dx: float, dz: float, cos_h: float, sin_h: float, center: Vector2, radius: float, clamp_rim: bool = false) -> Vector2:
	var rx := dx * cos_h - dz * sin_h
	var ry := dx * sin_h + dz * cos_h
	var v := Vector2(rx, ry) / radar_range_m * (radius * 0.90)
	if v.length() > radius * 0.90:
		if clamp_rim:
			v = v.normalized() * (radius * 0.90)
		else:
			v = v.normalized() * (radius * 0.94)
	return center + v
