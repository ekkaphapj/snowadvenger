extends Node3D
class_name Building
## A building with several floors that people, animals and the camera can move through.
## Everything is an axis-aligned box in local space; the node itself is never rotated.

const WALL := 0.2
const STEP_UP := 0.55

var title: String = ""
var outer: Rect2                       # footprint, local x/z
var solids: Array[AABB] = []           # walls and furniture
var fences: Array[AABB] = []           # railings: stop people, not bullets or sight
var reach: Rect2                       # footprint plus outside ramps and steps
var slabs: Array[AABB] = []            # floors and roof: stop bullets, sight and the camera
var floors: Array[Dictionary] = []     # {rect, y, holes}
var ramps: Array[Dictionary] = []      # {rect, axis, a, b}: height a at the low edge of the axis, b at the high edge
var doors: Array[Dictionary] = []
var rooms: Array[Dictionary] = []      # {rect, y, name}
var loot: Array[Dictionary] = []
var stations: Array[Dictionary] = []   # things to use: beds, canteen, weapon racks
var spots: Array[Dictionary] = []      # where the staff spend their day
var lairs: Array[Vector3] = []         # where mutants may be waiting
var band: Material                     # set for doors with a steel plate across them
var gate_in: Vector3                   # just inside / outside the main door
var gate_out: Vector3
var nav := AStar3D.new()
var shell: Node3D
var interior: Node3D
var lamps: Array[OmniLight3D] = []
var storeys: float = INF               # height of an upper floor; its rooms and those below are then drawn one or the other
var _rooms_low: Node3D
var _rooms_high: Node3D
var visitors: Array[Vector3] = []      # world positions near automatic doors, refilled every frame

func _init() -> void:
	shell = Node3D.new()
	interior = Node3D.new()
	add_child(shell)
	add_child(interior)

# ------------------------------------------------------------------ construction
func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, solid: bool = false, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	if solid:
		solids.append(AABB(pos - size * 0.5, size))
	return mi

func cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, sides: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 0
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi

func prop(parent: Node3D, prop_name: String, pos: Vector3, yaw: float = 0.0, scl: float = 1.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/props/%s.res" % prop_name)
	mi.position = pos
	mi.rotation_degrees.y = yaw
	mi.scale = Vector3.ONE * scl
	parent.add_child(mi)

func sign3d(txt: String, pos: Vector3, yaw: float, px: float = 0.0062, col: Color = Color(1.0, 0.92, 0.6)) -> void:
	var lb := Label3D.new()
	lb.text = txt
	lb.font = load("res://assets/fonts/ui_bold.ttf")
	lb.font_size = 38
	lb.pixel_size = px
	lb.modulate = col
	lb.outline_size = 8
	lb.outline_modulate = Color(0.05, 0.09, 0.15)
	lb.double_sided = false
	lb.position = pos
	lb.rotation_degrees.y = yaw
	lb.visibility_range_end = 45.0
	interior.add_child(lb)

func floor_slab(rect: Rect2, y: float, mat: Material, holes: Array = [], thick: float = 0.24, parent: Node3D = null) -> void:
	floors.append({"rect": rect, "y": y, "holes": holes})
	var pieces: Array[Rect2] = [rect]
	for h: Rect2 in holes:
		var next: Array[Rect2] = []
		for r in pieces:
			var c := r.intersection(h)
			if not c.has_area():
				next.append(r)
				continue
			if c.position.y > r.position.y + 0.01: next.append(Rect2(r.position, Vector2(r.size.x, c.position.y - r.position.y)))
			if c.end.y < r.end.y - 0.01: next.append(Rect2(Vector2(r.position.x, c.end.y), Vector2(r.size.x, r.end.y - c.end.y)))
			if c.position.x > r.position.x + 0.01: next.append(Rect2(Vector2(r.position.x, c.position.y), Vector2(c.position.x - r.position.x, c.size.y)))
			if c.end.x < r.end.x - 0.01: next.append(Rect2(Vector2(c.end.x, c.position.y), Vector2(r.end.x - c.end.x, c.size.y)))
		pieces = next
	for r in pieces:
		var c := r.get_center()
		var p := Vector3(c.x, y - thick * 0.5, c.y)
		box(parent if parent else interior, Vector3(r.size.x, thick, r.size.y), p, mat)
		slabs.append(AABB(p - Vector3(r.size.x, thick, r.size.y) * 0.5, Vector3(r.size.x, thick, r.size.y)))

## A wall along x (axis 0) or z (axis 1) from `a` to `b`. gaps: [centre, width, height] for open doorways.
func wall(axis: int, at: float, a: float, b: float, y: float, h: float, mat: Material, gaps: Array = [], parent: Node3D = null, t: float = WALL) -> void:
	var p := parent if parent else interior
	var cuts := gaps.duplicate()
	cuts.sort_custom(func(m, n): return m[0] < n[0])
	var from := a
	for g in cuts:
		_wall_piece(axis, at, from, g[0] - g[1] * 0.5, y, h, mat, p, t)
		_wall_piece(axis, at, g[0] - g[1] * 0.5, g[0] + g[1] * 0.5, y + g[2], h - g[2], mat, p, t)
		from = g[0] + g[1] * 0.5
	_wall_piece(axis, at, from, b, y, h, mat, p, t)

func _wall_piece(axis: int, at: float, a: float, b: float, y: float, h: float, mat: Material, p: Node3D, t: float) -> void:
	if b - a < 0.02 or h < 0.02:
		return
	var m := (a + b) * 0.5
	if axis == 0:
		box(p, Vector3(b - a, h, t), Vector3(m, y + h * 0.5, at), mat, true)
	else:
		box(p, Vector3(t, h, b - a), Vector3(at, y + h * 0.5, m), mat, true)

## Doorway with a hinged leaf. Interior doors swing open by themselves for anyone who walks up to them.
func door(id: String, label: String, axis: int, at: float, centre: float, y: float, w: float, h: float, mat: Material, frame: Material, auto: bool = true) -> void:
	var piv := Node3D.new()
	add_child(piv)
	var c := Vector3(centre, y, at) if axis == 0 else Vector3(at, y, centre)
	var along := Vector3(1, 0, 0) if axis == 0 else Vector3(0, 0, 1)
	piv.position = c - along * w * 0.5
	var leaf := Vector3(w, h, 0.07) if axis == 0 else Vector3(0.07, h, w)
	box(piv, leaf, along * w * 0.5 + Vector3(0, h * 0.5, 0), mat)
	var knob := Vector3(0.05, 0.16, 0.2) if axis == 0 else Vector3(0.2, 0.16, 0.05)
	var plate := Vector3(w - 0.12, 0.26, 0.085) if axis == 0 else Vector3(0.085, 0.26, w - 0.12)
	box(piv, plate, along * w * 0.5 + Vector3(0, 0.18, 0), frame)
	if band: # clinic-style: steel plate across the middle and a name plate
		box(piv, Vector3(w - 0.02, 0.22, 0.080) if axis == 0 else Vector3(0.080, 0.22, w - 0.02), along * w * 0.5 + Vector3(0, 1.0, 0), band)
		for q in [Vector3(0.30, 0.17, 0.085), Vector3(0.24, 0.11, 0.092)]:
			box(piv, q if axis == 0 else Vector3(q.z, q.y, q.x), along * w * 0.5 + Vector3(0, 1.62, 0), band if q.x > 0.28 else Decor.mat("white"))
	elif auto: # a little window
		box(piv, Vector3(0.34, 0.52, 0.082) if axis == 0 else Vector3(0.082, 0.52, 0.34), along * w * 0.5 + Vector3(0, 1.58, 0), frame)
		box(piv, Vector3(0.27, 0.45, 0.09) if axis == 0 else Vector3(0.09, 0.45, 0.27), along * w * 0.5 + Vector3(0, 1.58, 0), Decor.mat("ice"))
	box(piv, knob, along * (w - 0.14) + Vector3(0, 1.05, 0), frame)
	Scenery.merge_below(piv, [], "Merged", 0.0, not auto)
	for s in [-1.0, 1.0]:
		var jamb := Vector3(0.09, h + 0.09, WALL + 0.08) if axis == 0 else Vector3(WALL + 0.08, h + 0.09, 0.09)
		box(interior, jamb, c + along * s * (w * 0.5 + 0.03) + Vector3(0, h * 0.5, 0), frame)
	var lintel := Vector3(w + 0.15, 0.09, WALL + 0.08) if axis == 0 else Vector3(WALL + 0.08, 0.09, w + 0.15)
	box(interior, lintel, c + Vector3(0, h + 0.05, 0), frame)
	var thick := Vector3(w, h, 0.16) if axis == 0 else Vector3(0.16, h, w)
	doors.append({"id": id, "name": label, "axis": axis, "pos": c + Vector3(0, 1.1, 0), "aabb": AABB(c + Vector3(0, h * 0.5, 0) - thick * 0.5, thick),
		"pivot": piv, "open": false, "angle": 0.0, "auto": auto, "hold": 0.0})

## Steps along an axis between two heights, with a solid stringer on the open sides.
func stairs(rect: Rect2, axis: int, a: float, b: float, step_mat: Material, rail_mat: Material, parent: Node3D = null) -> void:
	ramps.append({"rect": rect, "axis": axis, "a": a, "b": b})
	var p := parent if parent else interior
	var run := rect.size.x if axis == 0 else rect.size.y
	var n := maxi(3, int(absf(b - a) / 0.22))
	for i in range(n):
		var t := (i + 0.5) / n
		var y := lerpf(a, b, t)
		var c := rect.get_center()
		if axis == 0: c.x = rect.position.x + run * t
		else: c.y = rect.position.y + run * t
		var size := Vector3(run / n + 0.03, 0.07, rect.size.y) if axis == 0 else Vector3(rect.size.x, 0.07, run / n + 0.03)
		box(p, size, Vector3(c.x, y - 0.035, c.y), step_mat)
	var pitch := rad_to_deg(atan2(b - a, run))
	var length := Vector2(run, b - a).length()
	for s in [0.0, 1.0]:
		var mid := (a + b) * 0.5
		var pos: Vector3
		var rot: Vector3
		var size: Vector3
		if axis == 0:
			pos = Vector3(rect.get_center().x, mid, rect.position.y + rect.size.y * s)
			rot = Vector3(0, 0, pitch)
			size = Vector3(length, 0.05, 0.05)
		else:
			pos = Vector3(rect.position.x + rect.size.x * s, mid, rect.get_center().y)
			rot = Vector3(-pitch, 0, 0)
			size = Vector3(0.05, 0.05, length)
		box(p, size, pos + Vector3(0, 0.92, 0), rail_mat, false, rot)
		box(p, size + (Vector3(0, 0.2, 0)), pos - Vector3(0, 0.08, 0), step_mat, false, rot)

func rail(axis: int, at: float, a: float, b: float, y: float, mat: Material, parent: Node3D = null) -> void:
	var p := parent if parent else interior
	var m := (a + b) * 0.5
	for hy in [0.5, 0.95]:
		box(p, Vector3(b - a, 0.05, 0.05) if axis == 0 else Vector3(0.05, 0.05, b - a), Vector3(m, y + hy, at) if axis == 0 else Vector3(at, y + hy, m), mat)
	var n := maxi(1, int((b - a) / 1.2))
	for i in range(n + 1):
		var q := lerpf(a, b, float(i) / n)
		box(p, Vector3(0.05, 0.95, 0.05), Vector3(q, y + 0.47, at) if axis == 0 else Vector3(at, y + 0.47, q), mat)
	fence(Vector3(b - a, 1.1, 0.08) if axis == 0 else Vector3(0.08, 1.1, b - a), Vector3(m, y + 0.55, at) if axis == 0 else Vector3(at, y + 0.55, m))

func solid(size: Vector3, centre: Vector3) -> void:
	solids.append(AABB(centre - size * 0.5, size))

func fence(size: Vector3, centre: Vector3) -> void:
	fences.append(AABB(centre - size * 0.5, size))

func lamp(pos: Vector3, col: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.visible = false
	l.set_meta("full", energy)
	add_child(l)
	lamps.append(l)
	return l

func add_loot(id: String, type: String, label: String, amount: float, pos: Vector3, model: Node3D) -> void:
	add_child(model)
	model.position = pos
	loot.append({"id": id, "type": type, "label": label, "amount": amount, "pos": pos, "node": model, "taken": false, "claimed": false})

func add_spot(pos: Vector3, yaw: float, anim: String, what: String, lie: bool = false) -> void:
	spots.append({"pos": pos, "yaw": yaw, "anim": anim, "what": what, "lie": lie, "by": ""})

## Call once after everything is placed: merges meshes and works out who can walk where.
func taken(at: Vector3) -> bool:
	# One of the staff is on this chair or bed.
	return spots.any(func(s): return s["by"] != "" and (s["pos"] as Vector3).distance_to(at) < 0.7)

func finish(points: Array) -> void:
	reach = outer
	for r in ramps:
		reach = reach.merge(r["rect"])
	for s in fences:
		reach = reach.merge(Rect2(s.position.x, s.position.z, s.size.x, s.size.z))
	for f in floors:
		reach = reach.merge(f["rect"])
	var dark: Array = []
	for s in solids:
		for f in floors:
			var y: float = f["y"]
			if absf(s.position.y - y) < 0.3 and s.size.y > 0.3 and (f["rect"] as Rect2).encloses(outer):
				dark.append([Rect2(s.position.x, s.position.z, s.size.x, s.size.z), y + 0.0045, 0.34 if s.size.y > 2.2 else 0.5])
				break
	Scenery.merge_below(shell)
	var labels: Array = []
	for c in interior.get_children():
		if c is Label3D or c.has_meta("keep"):
			labels.append(c)
	if storeys != INF:
		var all: Array[MeshInstance3D] = []
		Scenery.collect_meshes(interior, labels, all)
		var low: Array[MeshInstance3D] = []
		var high: Array[MeshInstance3D] = []
		for mi in all:
			var box_ := (interior.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
			var e := box_.end
			if e.z < -1.3 or (box_.position.z > 1.3 and box_.position.x > -4.12): # not in the halls, which are seen from both
				if box_.position.y > storeys - 0.01:
					high.append(mi)
				elif e.y < storeys - 0.2:
					low.append(mi)
		_rooms_low = Scenery.merge(interior, low, "RoomsLow", 0.0, false)
		_rooms_high = Scenery.merge(interior, high, "RoomsHigh", 0.0, false)
		labels.append_array([_rooms_low, _rooms_high])
	Scenery.merge_below(interior, labels, "Merged", 0.0, false)
	labels.erase(_rooms_low)
	labels.erase(_rooms_high)
	for c in labels:
		if c is GeometryInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Decor.contact_shadows(interior, dark, outer.grow(-0.1))
	for i in range(points.size()):
		nav.add_point(i, points[i])
	for i in range(points.size()):
		for j in range(i + 1, points.size()):
			var a: Vector3 = points[i]
			var b: Vector3 = points[j]
			if a.distance_to(b) < 11.5 and _walkable(a, b):
				nav.connect_points(i, j)

func _walkable(a: Vector3, b: Vector3) -> bool:
	# Both ends of a staircase are linked by hand through "ramp" points, everything else must be level.
	if absf(a.y - b.y) > 0.3:
		for r in ramps:
			var rect: Rect2 = (r["rect"] as Rect2).grow(0.9)
			if rect.has_point(Vector2(a.x, a.z)) and rect.has_point(Vector2(b.x, b.z)):
				return true
		return false
	var lift := Vector3(0, 0.7, 0)
	for list in [solids, fences]:
		for s: AABB in list:
			if s.grow(0.24).intersects_segment(a + lift, b + lift) != null:
				return false
	return true

func show_storey(y: float) -> void:
	# `y`: height of the viewer above the building's origin; INF shows everything.
	if _rooms_low:
		_rooms_low.visible = y == INF or y < storeys - 1.0
		_rooms_high.visible = y == INF or y >= storeys - 1.0

# ------------------------------------------------------------------ queries (world space)
func covers(p: Vector3, margin: float = 0.0) -> bool:
	return outer.grow(margin).has_point(Vector2(p.x - global_position.x, p.z - global_position.z))

func near(p: Vector3, margin: float = 0.0) -> bool:
	return reach.grow(margin).has_point(Vector2(p.x - global_position.x, p.z - global_position.z))

func is_inside(p: Vector3) -> bool:
	return covers(p, -0.1) and room_at(p) != ""

func room_at(p: Vector3) -> String:
	var l := p - global_position
	var best := ""
	var best_dy := 1.9
	for r in rooms:
		var dy := absf(l.y - float(r["y"]))
		if dy < best_dy and (r["rect"] as Rect2).has_point(Vector2(l.x, l.z)):
			best = r["name"]
			best_dy = dy
	return best

func floor_at(p: Vector3) -> float:
	# The highest surface that can be stepped on from here; NAN outside the building.
	var l := p - global_position
	var q := Vector2(l.x, l.z)
	var best := -INF
	var lowest := INF
	for f in floors:
		if not (f["rect"] as Rect2).has_point(q):
			continue
		var in_hole := false
		for h: Rect2 in f["holes"]:
			if h.has_point(q):
				in_hole = true
		if in_hole:
			continue
		var y: float = f["y"]
		lowest = minf(lowest, y)
		if y <= l.y + STEP_UP:
			best = maxf(best, y)
	for r in ramps:
		var rect: Rect2 = r["rect"]
		if not rect.has_point(q):
			continue
		var t := (q.x - rect.position.x) / rect.size.x if int(r["axis"]) == 0 else (q.y - rect.position.y) / rect.size.y
		var y := lerpf(r["a"], r["b"], t)
		lowest = minf(lowest, y)
		if y <= l.y + STEP_UP:
			best = maxf(best, y)
	if best == -INF:
		best = lowest
	return NAN if best == INF else best + global_position.y

func resolve(old_pos: Vector3, new_pos: Vector3, radius: float = 0.3, tall: float = 1.5) -> Vector3:
	if not near(new_pos, 1.0):
		return new_pos
	var travel := new_pos - old_pos
	var steps := clampi(int(travel.length() / 0.2) + 1, 1, 6)
	var o := global_position
	var p := old_pos - o
	for i in range(steps):
		var q := p
		p += travel / steps
		for s in solids:
			p = _push(s, q, p, radius, tall)
		for s in fences:
			p = _push(s, q, p, radius, tall)
		for d in doors:
			if not d["open"]:
				p = _push(d["aabb"], q, p, radius, tall)
	return p + o

func _push(s: AABB, was: Vector3, p: Vector3, r: float, tall: float) -> Vector3:
	if s.position.y > p.y + tall or s.end.y < p.y + 0.35:
		return p
	var x0 := s.position.x - r
	var x1 := s.end.x + r
	var z0 := s.position.z - r
	var z1 := s.end.z + r
	if p.x <= x0 or p.x >= x1 or p.z <= z0 or p.z >= z1:
		return p
	if was.x <= x0 + 0.001: p.x = x0
	elif was.x >= x1 - 0.001: p.x = x1
	elif was.z <= z0 + 0.001: p.z = z0
	elif was.z >= z1 - 0.001: p.z = z1
	else:
		var m := minf(minf(p.x - x0, x1 - p.x), minf(p.z - z0, z1 - p.z))
		if m == p.x - x0: p.x = x0
		elif m == x1 - p.x: p.x = x1
		elif m == p.z - z0: p.z = z0
		else: p.z = z1
	return p

## How far along a->b (0..1) something solid is met; 1.0 when the way is clear.
func trace(a: Vector3, b: Vector3, thick: float = 0.0) -> float:
	var la := a - global_position
	var lb := b - global_position
	if not reach.grow(1.0).intersects(Rect2(minf(la.x, lb.x), minf(la.z, lb.z), absf(lb.x - la.x) + 0.01, absf(lb.z - la.z) + 0.01)):
		return 1.0
	var best := 1.0
	var length := maxf(la.distance_to(lb), 0.001)
	for list in [solids, slabs]:
		for s: AABB in list:
			var hit = (s.grow(thick) if thick > 0.0 else s).intersects_segment(la, lb)
			if hit != null:
				best = minf(best, la.distance_to(hit) / length)
	for d in doors:
		if not d["open"]:
			var hit = (d["aabb"] as AABB).intersects_segment(la, lb)
			if hit != null:
				best = minf(best, la.distance_to(hit) / length)
	return best

func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var o := global_position
	var a := _nearest_point(from - o)
	var b := _nearest_point(to - o)
	var out := PackedVector3Array()
	if a < 0 or b < 0:
		out.append(to)
		return out
	for p in nav.get_point_path(a, b):
		out.append(p + o)
	# Skip the first point when it only leads backwards.
	if out.size() > 1 and _walkable(from - o, out[1] - o):
		out.remove_at(0)
	out.append(to)
	return out

func _nearest_point(l: Vector3) -> int:
	var best := -1
	var bd := INF
	for i in nav.get_point_ids():
		var p := nav.get_point_position(i)
		var d := Vector2(p.x - l.x, p.z - l.z).length() + absf(p.y - l.y) * 6.0
		if d < bd and (d < 1.2 or _walkable(l, p)):
			bd = d
			best = i
	return best if best >= 0 else nav.get_closest_point(l)

# ------------------------------------------------------------------ every frame
func tick(delta: float) -> void:
	for d in doors:
		if d["auto"]:
			var near := false
			var c: Vector3 = (d["pos"] as Vector3) + global_position
			for v in visitors:
				if absf(v.y + 1.1 - c.y) < 1.2 and Vector2(v.x - c.x, v.z - c.z).length() < 1.7:
					near = true
					break
			d["hold"] = 0.8 if near else maxf(0.0, float(d["hold"]) - delta)
			d["open"] = float(d["hold"]) > 0.0
		var want := deg_to_rad(-96.0) if d["open"] else 0.0
		if absf(float(d["angle"]) - want) > 0.001:
			d["angle"] = lerpf(d["angle"], want, minf(1.0, delta * 9.0))
			d["pivot"].rotation.y = d["angle"]
	visitors.clear()

func set_active(on: bool) -> void:
	if interior.visible == on:
		return
	interior.visible = on
	if not on:
		for l in lamps:
			l.visible = false

func reset() -> void:
	for l in loot:
		l["taken"] = false
		l["claimed"] = false
		l["node"].visible = true
	for d in doors:
		d["open"] = false
	for s in spots:
		s["by"] = ""
