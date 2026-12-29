class_name RoverBody
extends RefCounted
## The rover: a bonneted 8x8 for three people, all on one floor above the wheels.
## Cab, control desk with radar behind the driver, galley, stores, and a cabin with three bunks.
## Built with the parts and materials of CruiserBody and SnowCruiser; positions of seats and stations are in Vehicles.

const F := Vehicles.F
const WINDOWS := [[1.75, 2.60], [2.72, 3.57], [3.69, 4.42]]              # living room, both sides; y 3.30 to 3.95
const BUNK_WINDOWS := [[7.45, 8.20], [8.32, 9.07]]                      # behind the bunks
const DARK_WINDOWS := [[-2.75, -2.00], [-1.88, -1.13], [4.98, 5.73], [5.85, 6.60]] # equipment stands behind these
const WY := [3.30, 3.95]
const X := 2.50      # half the width outside
const ROOF := 4.55   # where the raised part begins
const TOP := 5.62
const ARCH := [1.02, 1.62, 8.78, 9.36, 1.22, 2.58] # rear wheel opening: z low front, z high front, z high back, z low back, y low, y high

# ------------------------------------------------------------------ shapes
static func _flat(quads: Array) -> ArrayMesh:
	# Flat panels, each given as four corners, clockwise seen from outside.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in quads:
		st.set_smooth_group(-1)
		for i in ([0, 1, 2, 0, 2, 3] if q.size() == 4 else [0, 1, 2]):
			st.add_vertex(q[i])
	st.generate_normals()
	return st.commit()

static func _quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, out: Vector3) -> Array:
	# Turns the corners round if the panel would face away from `out`.
	return [a, b, d, e] if (b - a).cross(d - a).dot(out) < 0.0 else [e, d, b, a]

## A solid whose outline in (z, y) is swept across the vehicle from x0 to x1.
static func _prism(outline: PackedVector2Array, x0: float, x1: float) -> ArrayMesh:
	var q: Array = []
	var mid := Vector2.ZERO
	for p in outline:
		mid += p / outline.size()
	for i in range(outline.size()):
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var m := (a + b) * 0.5 - mid
		var n := (b - a).orthogonal()
		if n.dot(m) < 0.0:
			n = -n
		q.append(_quad(Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, b.y, b.x), Vector3(0, n.y, n.x)))
	for x in [x0, x1]:
		var ix := Geometry2D.triangulate_polygon(outline)
		for t in range(0, ix.size(), 3):
			var tri: Array = [ix[t], ix[t + 1], ix[t + 2]].map(func(k): return Vector3(x, outline[k].y, outline[k].x))
			var out := Vector3(signf(x - (x0 + x1) * 0.5), 0, 0)
			if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(out) > 0.0:
				tri.reverse()
			q.append(tri)
	return _flat(q)

## An angular black mudguard along an outline of (z, y) points, open below.
static func _guard(p: Node3D, line: PackedVector2Array, x0: float, x1: float, thick: float, mat: Material) -> void:
	var inner := PackedVector2Array()
	for i in range(line.size()):
		var a := line[maxi(i - 1, 0)]
		var b := line[mini(i + 1, line.size() - 1)]
		var n := (b - a).normalized().orthogonal()
		inner.append(line[i] + n * thick * (1.0 if n.y > 0.0 else -1.0))
	for i in range(line.size() - 1):
		CruiserBody._mi(p, _prism(PackedVector2Array([line[i], line[i + 1], inner[i + 1], inner[i]]), minf(x0, x1), maxf(x0, x1)), mat)

static func _hatch(c: SnowCruiser, p: Node3D, s: float, z: float, y: float, l: float, h: float, latches: Array = [], x: float = X) -> void:
	# A cover in the side: a dark joint, a panel on top of it, and black latches at the given (z, y) offsets.
	c._add_box(p, Vector3(0.012, h, l), Vector3(s * (x + 0.002), y, z), c._mat_rubber)
	c._add_box(p, Vector3(0.022, h - 0.035, l - 0.035), Vector3(s * (x + 0.004), y, z), c._mat_hull)
	for k in latches:
		c._add_box(p, Vector3(0.03, 0.085, 0.12), Vector3(s * (x + 0.014), y + k[1], z + k[0]), c._mat_rubber)
		c._add_box(p, Vector3(0.036, 0.03, 0.06), Vector3(s * (x + 0.016), y + k[1], z + k[0]), c._mat_trim)

static func _window(c: SnowCruiser, p: Node3D, s: float, z0: float, z1: float, y0: float, y1: float, x: float, real: bool) -> void:
	# A deep black frame with a sliding pane; blind ones have a dark board behind the glass.
	var z := (z0 + z1) * 0.5
	var y := (y0 + y1) * 0.5
	var l := z1 - z0
	var h := y1 - y0
	var depth := (x - 2.24) if real else 0.06
	var at := s * (x - depth * 0.5 + 0.025)
	for k: float in [-1.0, 1.0]:
		c._add_box(p, Vector3(depth + 0.02, 0.075, l + 0.13), Vector3(at, y + k * (h * 0.5 + 0.028), z), c._mat_rubber)
		c._add_box(p, Vector3(depth + 0.02, h + 0.12, 0.075), Vector3(at, y, z + k * (l * 0.5 + 0.028)), c._mat_rubber)
	c._add_box(p, Vector3(0.035, h, 0.035), Vector3(s * (x + 0.012), y, z), c._mat_rubber)
	if real:
		c._glass_parts.append(c._add_box(c.body, Vector3(0.02, h, l), Vector3(s * (x - 0.01), y, z), c._mat_glass))
	else:
		c._add_box(p, Vector3(0.02, h, l), Vector3(s * (x + 0.002), y, z), c._mat_glass_ext)

static func _round_lamp(c: SnowCruiser, p: Node3D, at: Vector3, r: float, depth: float) -> void:
	c._add_cyl(p, r, depth, at, c._mat_rubber, Vector3(90, 0, 0))
	c._add_cyl(p, r * 0.96, 0.03, at + Vector3(0, 0, -depth * 0.5), c._mat_rim, Vector3(90, 0, 0))
	c._add_cyl(p, r * 0.84, 0.03, at + Vector3(0, 0, -depth * 0.5 - 0.012), c._mat_lamp, Vector3(90, 0, 0))

# ------------------------------------------------------------------ outside
static func exterior(c: SnowCruiser) -> void:
	var p := Node3D.new()
	p.name = "Outside"
	c.body.add_child(p)
	var paint := c._mat_hull
	var dark := c._mat_dark_metal
	var black := c._mat_rubber
	var trim := c._mat_trim
	var rim := c._mat_rim
	var r := CruiserBody.WHEEL_R

	# ---- chassis
	for s: float in [-1.0, 1.0]:
		c._add_box(p, Vector3(0.24, 0.36, 17.0), Vector3(s * 0.70, 1.20, 1.0), black)
	c._add_box(p, Vector3(3.3, 0.10, 14.6), Vector3(0, 1.98, 2.4), black)
	for z: float in c.plan["axles"]:
		c._add_cyl(p, 0.14, 3.9, Vector3(0, r, z), black, Vector3(0, 0, 90))
		c._add_cyl(p, 0.32, 0.52, Vector3(0.1, r - 0.05, z), black, Vector3(90, 0, 0))
		for s: float in [-1.0, 1.0]:
			for i in range(3):
				c._add_box(p, Vector3(0.12, 0.05, 1.5 - i * 0.36), Vector3(s * 1.15, 0.92 + i * 0.07, z), black)
			c._add_cyl(p, 0.075, 0.85, Vector3(s * 1.45, 1.45, z + 0.25), c._mat_yellow, Vector3(14, 0, 0)) # shock absorbers

	# ---- the living box: lower walls with the long opening for three wheels
	var a0: float = ARCH[0]
	var a3: float = ARCH[3]
	for s: float in [-1.0, 1.0]:
		var x := s * (X - 0.05)
		var lower := [[-3.0, a0]] if s < 0.0 else [[-3.0, -0.50], [0.70, a0]]
		for w in lower:
			c._add_box(p, Vector3(0.10, WY[0] - 1.22, w[1] - w[0]), Vector3(x, (WY[0] + 1.22) * 0.5, (w[0] + w[1]) * 0.5), paint)
		c._add_box(p, Vector3(0.10, WY[0] - 1.22, 9.90 - a3), Vector3(x, (WY[0] + 1.22) * 0.5, (9.90 + a3) * 0.5), paint)
		c._add_box(p, Vector3(0.10, WY[0] - ARCH[5], a3 - a0), Vector3(x, (WY[0] + ARCH[5]) * 0.5, (a0 + a3) * 0.5), paint)
		for w in [[ARCH[0], ARCH[1]], [ARCH[3], ARCH[2]]]: # the sloping corners of the opening
			CruiserBody._mi(p, _prism(PackedVector2Array([Vector2(w[0], ARCH[4]), Vector2(w[1], ARCH[5]), Vector2(w[0], ARCH[5])]), minf(x - 0.05, x + 0.05), maxf(x - 0.05, x + 0.05)), paint)
		# window band
		var holes: Array = (WINDOWS + (BUNK_WINDOWS if s < 0.0 else [])).map(func(w): return [1, w[0], w[1], WY[0], WY[1]])
		if s < 0.0:
			CruiserBody._side(c, p, x, 0.10, WY[0], ROOF, -3.0, 9.90, holes, paint)
		else:
			c._add_box(p, Vector3(0.10, ROOF - WY[0], 2.50), Vector3(x, (ROOF + WY[0]) * 0.5, -1.75), paint)
			c._add_box(p, Vector3(0.10, ROOF - 4.15, 1.20), Vector3(x, (ROOF + 4.15) * 0.5, 0.10), paint)
			CruiserBody._side(c, p, x, 0.10, WY[0], ROOF, 0.70, 9.90, holes, paint)
		for w in WINDOWS:
			_window(c, p, s, w[0], w[1], WY[0], WY[1], X, true)
		for w in BUNK_WINDOWS:
			_window(c, p, s, w[0], w[1], WY[0], WY[1], X, s < 0.0)
		for w in DARK_WINDOWS:
			_window(c, p, s, w[0], w[1], WY[0], WY[1], X, false)
		# trim lines
		c._add_box(p, Vector3(0.05, 0.05, 12.9), Vector3(s * (X + 0.01), ROOF - 0.05, 3.45), trim)
		c._add_box(p, Vector3(0.09, 0.09, 7.0), Vector3(s * (X + 0.03), 3.05, 6.3), paint)
		c._add_box(p, Vector3(0.10, 0.02, 7.0), Vector3(s * (X + 0.03), 3.00, 6.3), black)
		for w in [[-3.0, a0], [a3, 9.9]]:
			c._add_box(p, Vector3(0.05, 0.12, w[1] - w[0]), Vector3(s * (X - 0.03), 1.24, (w[0] + w[1]) * 0.5), black)
		# hatches, louvres and small lamps
		_hatch(c, p, s, 9.62, 2.45, 0.42, 1.05, [[0.0, 0.30]])
		_hatch(c, p, s, 0.86 if s < 0.0 else 0.0, 2.78 if s < 0.0 else -9.0, 0.30, 0.42, [[0.0, 0.0]])
		for z in ([-2.62, -1.72] if s > 0.0 else [-2.62, -1.80, -0.42]):
			_hatch(c, p, s, z, 2.25, 0.62, 1.55 if absf(z + 1.75) > 0.2 else 1.30, [[-0.20, 0.40], [-0.20, -0.35]])
		for i in range(6):
			c._add_box(p, Vector3(0.035, 0.03, 1.25), Vector3(s * (X + 0.012), 2.72 + i * 0.045, 6.9), black)
			c._add_box(p, Vector3(0.035, 0.03, 0.42), Vector3(s * (X + 0.012), 2.72 + i * 0.045, 2.25), black)
		for z in [-2.35, 2.2, 5.4, 8.7]:
			c._add_cyl(p, 0.062, 0.07, Vector3(s * (X + 0.02), 4.28, z), black, Vector3(0, 0, 90))
			c._add_cyl(p, 0.045, 0.09, Vector3(s * (X + 0.02), 4.28, z), c._mat_dash_glow, Vector3(0, 0, 90))
		for q in [Vector2(1.18, 2.86), Vector2(9.72, 3.30), Vector2(-4.70, 2.90)]:
			c._add_box(p, Vector3(0.05, 0.07, 0.15), Vector3(s * ((X if q.x > -3.0 else 2.36) + 0.01), q.y, q.x), c._mat_yellow)
		# running board
		c._add_box(p, Vector3(0.46, 0.10, 5.45), Vector3(s * 2.52, 1.14, -1.80), rim)
		c._add_box(p, Vector3(0.05, 0.24, 5.45), Vector3(s * 2.74, 1.05, -1.80), rim, Vector3(0, 0, s * -18.0))
		for i in range(17):
			c._add_box(p, Vector3(0.36, 0.012, 0.10), Vector3(s * 2.52, 1.195, -4.35 + i * 0.32), dark)
	# black guards over the wheels
	for s: float in [-1.0, 1.0]:
		var g := PackedVector2Array([Vector2(ARCH[0], ARCH[4]), Vector2(ARCH[1], ARCH[5]), Vector2(ARCH[2], ARCH[5]), Vector2(ARCH[3], ARCH[4])])
		_guard(p, g, s * 1.72, s * 2.70, 0.09, black)
		c._add_box(p, Vector3(0.06, 0.16, ARCH[2] - ARCH[1] + 0.1), Vector3(s * 2.68, ARCH[5] - 0.01, (ARCH[1] + ARCH[2]) * 0.5), black)
		c._add_box(p, Vector3(0.05, 1.5, 8.2), Vector3(s * 1.70, 1.85, 5.2), c._mat_void) # inner wing
		for i in range(12):
			c._add_cyl(p, 0.022, 0.05, Vector3(s * 2.715, ARCH[5] - 0.01, 1.85 + i * 0.61), rim, Vector3(0, 0, 90))
		c._add_box(p, Vector3(0.74, 1.05, 0.05), Vector3(s * 2.12, 1.02, 9.55), black) # mud flaps
	c._add_box(p, Vector3(4.9, 3.33, 0.10), Vector3(0, 2.885, 9.85), paint) # back wall
	c._add_box(p, Vector3(4.9, 0.10, 4.4), Vector3(0, ROOF, -0.90), paint)  # front roof
	c._add_box(p, Vector3(4.9, 0.10, 0.10), Vector3(0, 1.26, 9.86), black)

	# ---- raised rear roof with sloping sides
	var z0 := 0.05
	var z1 := 1.25
	var z2 := 9.90
	var z3 := 9.55
	var tx := 2.08
	var q: Array = []
	for s: float in [-1.0, 1.0]:
		q.append(_quad(Vector3(s * X, ROOF, z0), Vector3(s * X, ROOF, z2), Vector3(s * tx, TOP, z3), Vector3(s * tx, TOP, z1), Vector3(s, 0.4, 0)))
	q.append(_quad(Vector3(-X, ROOF, z0), Vector3(X, ROOF, z0), Vector3(tx, TOP, z1), Vector3(-tx, TOP, z1), Vector3(0, 0.5, -1)))
	q.append(_quad(Vector3(-X, ROOF, z2), Vector3(X, ROOF, z2), Vector3(tx, TOP, z3), Vector3(-tx, TOP, z3), Vector3(0, 0.5, 1)))
	q.append(_quad(Vector3(-tx, TOP, z1), Vector3(tx, TOP, z1), Vector3(tx, TOP, z3), Vector3(-tx, TOP, z3), Vector3.UP))
	CruiserBody._mi(p, _flat(q), paint)
	var lean := rad_to_deg(atan2(TOP - ROOF, z1 - z0))
	for x in [-0.98, 0.98]: # solar panels lie on the slope
		c._add_box(p, Vector3(1.72, 0.05, 1.36), Vector3(x, (ROOF + TOP) * 0.5 + 0.05, (z0 + z1) * 0.5 - 0.02), c._mat_solar, Vector3(-lean, 0, 0))
		for k in range(4):
			c._add_box(p, Vector3(0.015, 0.06, 1.36), Vector3(x - 0.64 + k * 0.43, (ROOF + TOP) * 0.5 + 0.052, (z0 + z1) * 0.5 - 0.02), rim, Vector3(-lean, 0, 0))

	# ---- boarding door
	for z in [-0.55, 0.75]:
		c._add_box(p, Vector3(0.10, 2.80, 0.10), Vector3(X, 2.80, z), black)
	c._add_box(p, Vector3(0.10, 0.10, 1.40), Vector3(X, 4.19, 0.10), black)
	c._add_box(p, Vector3(0.40, 0.06, 1.05), Vector3(2.82, 0.72, 0.10), rim)
	for z in [-0.36, 0.56]:
		c._add_box(p, Vector3(0.05, 0.46, 0.05), Vector3(2.72, 0.92, z), black)
	c._add_cyl(p, 0.022, 1.5, Vector3(X + 0.10, 2.9, 0.90), rim)
	var by: float = c.plan["button"].z
	c._add_box(p, Vector3(0.05, 0.34, 0.20), Vector3(X + 0.02, 2.02, by - 0.10), black)
	c._add_cyl(p, 0.040, 0.05, Vector3(X + 0.05, 2.09, by - 0.10), c._mat_accent, Vector3(0, 0, 90))
	c._add_cyl(p, 0.040, 0.05, Vector3(X + 0.05, 1.96, by - 0.10), c._mat_tail_light, Vector3(0, 0, 90))
	c.door_pivot = Node3D.new()
	c.door_pivot.position = Vector3(X - 0.05, 0.0, -0.49)
	c.body.add_child(c.door_pivot)
	c._add_box(c.door_pivot, Vector3(0.11, 2.66, 1.18), Vector3(0, 2.80, 0.59), paint)
	c._add_box(c.door_pivot, Vector3(0.14, 0.86, 0.50), Vector3(0, 3.46, 0.62), black)
	c._add_box(c.door_pivot, Vector3(0.15, 0.72, 0.36), Vector3(0, 3.46, 0.62), c._mat_glass_ext)
	c._add_box(c.door_pivot, Vector3(0.05, 0.62, 0.05), Vector3(0.09, 2.75, 1.04), black)
	c._add_box(c.door_pivot, Vector3(0.13, 0.05, 1.10), Vector3(0, 2.36, 0.59), c._mat_accent)
	for y in [1.85, 2.9, 3.9]:
		c._add_box(c.door_pivot, Vector3(0.16, 0.20, 0.07), Vector3(0, y, 0.03), black)
	Station.window(null, Vector3(-0.0765, 3.46, 0.62), Vector3(-1, 0, 0), 0.36, 0.72, false, c.door_pivot) # from inside: the ice, not the lamp-lit pane people see from outside
	Scenery.merge_below(c.door_pivot)

	_cab(c, p, paint, black, trim, rim, dark)

	# ---- back: a tall cargo door, the ladder, a heavy bumper
	c._add_box(p, Vector3(2.72, 3.02, 0.03), Vector3(-0.72, 2.95, 9.90), black)
	c._add_box(p, Vector3(2.68, 2.98, 0.04), Vector3(-0.72, 2.95, 9.90), paint)
	c._add_box(p, Vector3(0.05, 0.95, 0.10), Vector3(-1.85, 2.75, 9.97), black)
	c._add_box(p, Vector3(0.14, 0.20, 0.05), Vector3(0.28, 1.75, 9.93), black)
	for y in [2.0, 3.0, 4.0]:
		c._add_box(p, Vector3(0.10, 0.22, 0.07), Vector3(0.66, y, 9.93), black)
	c._add_box(p, Vector3(0.50, 0.09, 0.08), Vector3(-0.2, 5.28, 9.70), c._mat_tail_light)
	for x in [1.42, 1.98]:
		c._add_cyl(p, 0.030, 3.35, Vector3(x, 3.05, 10.06), rim)
		c._add_cyl(p, 0.030, 1.35, Vector3(x, 5.32, 9.84), rim, Vector3(-18, 0, 0))
		c._add_cyl(p, 0.030, 0.62, Vector3(x, 5.98, 9.36), rim, Vector3(90, 0, 0))
	for i in range(13):
		c._add_cyl(p, 0.022, 0.56, Vector3(1.70, 1.62 + i * 0.32, 10.06 if i < 10 else 10.06 - (i - 9) * 0.11), rim, Vector3(0, 0, 90))
	CruiserBody._mi(p, _prism(PackedVector2Array([Vector2(9.86, 1.10), Vector2(10.30, 1.22), Vector2(10.30, 1.66), Vector2(10.12, 1.74), Vector2(9.86, 1.74)]), -2.52, 2.52), black)
	c._add_box(p, Vector3(0.80, 0.34, 0.05), Vector3(0, 1.44, 10.31), trim)
	for s: float in [-1.0, 1.0]:
		var k := 0
		for m: Material in [c._mat_yellow, c._mat_tail_light, c._mat_lamp]:
			c._add_cyl(p, 0.105, 0.05, Vector3(s * (2.28 - k * 0.27), 1.46, 10.31), rim, Vector3(90, 0, 0))
			c._add_cyl(p, 0.088, 0.06, Vector3(s * (2.28 - k * 0.27), 1.46, 10.32), m, Vector3(90, 0, 0))
			k += 1
		c._add_box(p, Vector3(0.10, 0.24, 0.16), Vector3(s * 1.05, 1.58, 10.36), rim)
		c._add_cyl(p, 0.075, 0.05, Vector3(s * 1.05, 1.42, 10.42), rim, Vector3(0, 0, 90))
	c._add_box(p, Vector3(0.18, 0.20, 0.60), Vector3(0, 1.05, 10.25), black)
	c._add_cyl(p, 0.06, 0.18, Vector3(0, 1.22, 10.50), rim)
	c._add_cyl(p, 0.07, 0.55, Vector3(-1.9, 0.95, 10.0), rim, Vector3(90, 0, 0)) # exhaust

	# ---- roof: rails, air conditioning, boxes, aerials, spare wheels
	for s: float in [-1.0, 1.0]:
		c._add_cyl(p, 0.030, 8.1, Vector3(s * 1.98, 5.96, 5.35), rim, Vector3(90, 0, 0))
		c._add_cyl(p, 0.022, 8.1, Vector3(s * 1.98, 5.80, 5.35), rim, Vector3(90, 0, 0))
		for i in range(7):
			c._add_cyl(p, 0.024, 0.36, Vector3(s * 1.98, 5.79, 1.35 + i * 1.33), rim)
		c._add_cyl(p, 0.028, 2.7, Vector3(s * 2.24, 4.88, -1.45), rim, Vector3(90, 0, 0))
		for i in range(4):
			c._add_cyl(p, 0.022, 0.32, Vector3(s * 2.24, 4.73, -2.75 + i * 0.87), rim)
	c._add_cyl(p, 0.030, 3.96, Vector3(0, 5.96, 1.32), rim, Vector3(0, 0, 90))
	c._add_cyl(p, 0.030, 2.9, Vector3(-0.53, 5.96, 9.38), rim, Vector3(0, 0, 90))
	c._add_cyl(p, 0.028, 4.48, Vector3(0, 4.88, -2.80), rim, Vector3(0, 0, 90))
	CruiserBody._mi(p, _prism(PackedVector2Array([Vector2(5.7, TOP), Vector2(5.95, 6.28), Vector2(7.65, 6.38), Vector2(7.85, TOP)]), -1.05, 1.05), c._mat_int_white)
	for i in range(5):
		c._add_box(p, Vector3(1.1, 0.05, 0.04), Vector3(0, 5.78 + i * 0.10, 5.70 + i * 0.035), black)
		for s: float in [-1.0, 1.0]:
			c._add_box(p, Vector3(0.03, 0.05, 0.75), Vector3(s * 1.055, 5.88 + i * 0.08, 6.7), black)
	c._add_box(p, Vector3(1.3, 0.34, 1.1), Vector3(-1.05, 5.79, 8.6), c._mat_int_white)
	c._add_box(p, Vector3(1.0, 0.30, 0.9), Vector3(0.95, 5.77, 8.7), dark)
	c._add_box(p, Vector3(1.25, 0.36, 1.5), Vector3(-1.05, 5.80, 3.0), dark)
	c._add_box(p, Vector3(1.28, 0.05, 1.53), Vector3(-1.05, 5.86, 3.0), black)
	c._add_box(p, Vector3(1.0, 0.26, 1.7), Vector3(0.95, 5.75, 2.9), c._mat_int_white)
	for z in [4.35, 4.95]:
		c._add_box(p, Vector3(0.36, 0.44, 0.17), Vector3(1.4, TOP + 0.22, z), c._mat_accent) # fuel cans; the good ones arrive with the second download
		c._add_box(p, Vector3(0.26, 0.05, 0.05), Vector3(1.44, TOP + 0.48, z), c._mat_accent)
		c._add_cyl(p, 0.035, 0.07, Vector3(1.27, TOP + 0.47, z), black)
	c._add_box(p, Vector3(1.5, 0.30, 0.80), Vector3(-1.2, 4.75, -2.25), black)
	c._add_box(p, Vector3(0.7, 0.42, 0.55), Vector3(0.95, 4.81, -2.35), dark)
	for i in range(3): # a searchlight and its motor
		c._add_cyl(p, 0.10 - i * 0.02, 0.12, Vector3(0.0, 4.66 + i * 0.11, -2.2), black)
	_round_lamp(c, p, Vector3(0.0, 5.02, -2.25), 0.17, 0.26)
	var dome := SphereMesh.new() # the radar
	dome.radius = 0.40
	dome.height = 0.60
	dome.radial_segments = 20
	dome.rings = 8
	CruiserBody._mi(p, dome, c._mat_int_white, Vector3(1.15, 5.80, 1.75))
	c._add_cyl(p, 0.40, 0.22, Vector3(1.15, 5.73, 1.75), black)
	c._add_cyl(p, 0.018, 2.4, Vector3(-2.05, 5.85, -2.6), black)
	c._add_cyl(p, 0.018, 1.7, Vector3(2.05, 5.50, -2.6), black)
	c._add_cyl(p, 0.015, 1.5, Vector3(-1.9, 6.3, 1.6), black)
	c._add_cyl(p, 0.13, 0.20, Vector3(0.0, 4.72, -4.2), c._mat_beacon)
	for z in [2.2, 8.9]:
		CruiserBody._mi(p, Scenery.snow_blanket(Vector2(3.9, 1.0), 0.07, int(z + 40.0)), c._snow_mat(), Vector3(0, TOP - 0.01, z))
	for d in c.plan["cams"]:
		var at: Vector3 = d["pos"]
		c._add_box(p, Vector3(0.18, 0.14, 0.18), at + Vector3(0, 0.09, 0), black)
		c._add_cyl(p, 0.08, 0.09, at + Vector3(0, -0.01, 0), trim)
	Scenery.merge_below(p)
	for i in range(2): # spare wheels lie on the front roof
		var w := CruiserBody._mi(c.body, CruiserBody.wheel_mesh(c), null, Vector3(-0.95 + i * 1.9, 4.80, -0.95), Vector3(0, 0, 90))
		w.scale = Vector3.ONE * 0.68
		c.spare_tire_meshes.append(w)
	for s: float in [-1.0, 1.0]:
		var lb := Label3D.new()
		lb.text = "ROVER 8X8  •  ALPHA 3"
		lb.font = load("res://assets/fonts/ui_bold.ttf")
		lb.font_size = 64
		lb.pixel_size = 0.0044
		lb.outline_size = 0
		lb.modulate = Color(0.10, 0.10, 0.11)
		lb.double_sided = false
		lb.position = Vector3(s * (X + 0.012), 2.82, 4.30)
		lb.rotation_degrees.y = 90.0 * s
		c.body.add_child(lb)
	c._glass_ready = false

static func _cab(c: SnowCruiser, p: Node3D, paint: Material, black: Material, trim: Material, rim: Material, dark: Material) -> void:
	# cab sides with one long window, the door, and the bonnet in front of the windscreen
	var cx := 2.36
	for s: float in [-1.0, 1.0]:
		var x := s * (cx - 0.05)
		CruiserBody._side(c, p, x, 0.10, 2.55, ROOF, -5.55, -3.0, [[1, -5.30, -4.42, 3.22, 4.18], [1, -4.28, -3.62, 3.22, 4.18]], paint)
		_window(c, p, s, -5.30, -4.42, 3.22, 4.18, cx, true)
		_window(c, p, s, -4.28, -3.62, 3.22, 4.18, cx, true)
		c._add_box(p, Vector3(0.10, 1.35, 1.75), Vector3(x, 1.90, -3.88), paint)
		c._add_box(p, Vector3(0.13, 3.33, 0.10), Vector3(s * 2.42, 2.885, -3.0), paint)
		for z in [-4.98, -3.42]:
			c._add_box(p, Vector3(0.012, 2.9, 0.022), Vector3(s * (cx + 0.004), 3.02, z), black)
		c._add_box(p, Vector3(0.05, 0.08, 0.30), Vector3(s * (cx + 0.02), 2.92, -3.68), black)
		CruiserBody._mi(p, _prism(PackedVector2Array([Vector2(-5.55, 2.95), Vector2(-5.86, 2.95), Vector2(-5.60, 4.55), Vector2(-5.45, 4.55)]), minf(x - 0.05, x + 0.05), maxf(x - 0.05, x + 0.05)), paint)
		# mirrors on two arms
		c._add_box(p, Vector3(0.16, 0.78, 0.36), Vector3(s * 2.84, 3.72, -5.62), black)
		c._add_box(p, Vector3(0.13, 0.62, 0.02), Vector3(s * 2.84, 3.78, -5.43), c._mat_glass_ext)
		c._add_box(p, Vector3(0.03, 0.06, 0.20), Vector3(s * 2.925, 3.46, -5.66), c._mat_yellow)
		for y in [3.30, 4.12]:
			c._add_box(p, Vector3(0.52, 0.06, 0.07), Vector3(s * 2.60, y, -5.55), black)
		c._add_cyl(p, 0.020, 1.0, Vector3(s * (cx + 0.07), 3.55, -3.32), rim)
		# wings
		CruiserBody._mi(p, _prism(PackedVector2Array([Vector2(-5.50, 2.55), Vector2(-5.50, 3.02), Vector2(-6.80, 2.94), Vector2(-7.42, 2.76), Vector2(-7.66, 2.50), Vector2(-7.66, 2.30), Vector2(-7.30, 2.55)]), minf(s * 1.42, s * 2.32), maxf(s * 1.42, s * 2.32)), paint)
		_guard(p, PackedVector2Array([Vector2(-7.82, 1.35), Vector2(-7.22, 2.50), Vector2(-5.20, 2.50), Vector2(-4.55, 1.22)]), s * 1.50, s * 2.72, 0.10, black)
		c._add_box(p, Vector3(0.06, 0.17, 2.15), Vector3(s * 2.70, 2.50, -6.21), black)
		c._add_box(p, Vector3(0.05, 1.5, 3.0), Vector3(s * 1.52, 1.75, -6.25), c._mat_void)
		for z in [-7.0, -6.5, -5.95, -5.4]:
			c._add_cyl(p, 0.022, 0.05, Vector3(s * 2.735, 2.50, z), rim, Vector3(0, 0, 90))
		CruiserBody._mi(p, _prism(PackedVector2Array([Vector2(-5.10, 2.55), Vector2(-4.50, 1.30), Vector2(-4.50, 2.55)]), minf(x - 0.05, x + 0.05), maxf(x - 0.05, x + 0.05)), paint)
	# roof with a visor
	c._add_box(p, Vector3(4.72, 0.12, 2.75), Vector3(0, 4.58, -4.25), paint)
	CruiserBody._mi(p, _prism(PackedVector2Array([Vector2(-5.55, 4.52), Vector2(-5.98, 4.44), Vector2(-5.98, 4.54), Vector2(-5.60, 4.68), Vector2(-5.40, 4.68)]), -2.40, 2.40), paint)
	for x in [-1.9, -1.3, -0.44, 0.0, 0.44, 1.3, 1.9]:
		c._add_box(p, Vector3(0.20, 0.07, 0.05), Vector3(x, 4.60, -5.92), c._mat_yellow, Vector3(-20, 0, 0))
	for i in range(5):
		_round_lamp(c, p, Vector3(-1.24 + i * 0.62, 4.94, -5.52), 0.225, 0.20)
		c._add_box(p, Vector3(0.06, 0.22, 0.06), Vector3(-1.24 + i * 0.62, 4.72, -5.46), black)
	c._add_cyl(p, 0.03, 3.1, Vector3(0, 4.76, -5.42), black, Vector3(0, 0, 90))
	# split windscreen
	for s: float in [-1.0, 1.0]:
		c._glass_parts.append(CruiserBody._mi(c.body, _flat([_quad(Vector3(s * 0.06, 3.00, -5.86), Vector3(s * 2.26, 3.00, -5.78), Vector3(s * 2.22, 4.50, -5.55), Vector3(s * 0.06, 4.50, -5.62), Vector3(0, 0, -1))]), c._mat_glass))
		c._add_box(p, Vector3(1.15, 0.028, 0.028), Vector3(s * 1.20, 3.12, -5.885), black, Vector3(0, 0, s * 5.0)) # wipers
		c._add_box(p, Vector3(0.45, 0.028, 0.028), Vector3(s * 0.85, 3.07, -5.92), black, Vector3(0, 0, s * 12.0))
		c._add_box(p, Vector3(0.10, 1.56, 0.12), Vector3(s * 2.26, 3.74, -5.68), black, Vector3(-8.5, 0, 0))
	c._add_box(p, Vector3(0.12, 1.56, 0.10), Vector3(0, 3.74, -5.76), black, Vector3(-8.5, 0, 0))
	c._add_box(p, Vector3(4.6, 0.08, 0.16), Vector3(0, 2.99, -5.86), black)
	c._add_box(p, Vector3(4.6, 0.10, 0.10), Vector3(0, 4.50, -5.62), black)
	# bonnet
	CruiserBody._mi(p, CruiserBody._nose(PackedVector2Array([Vector2(-6.36, 3.09), Vector2(-6.60, 3.08), Vector2(-7.40, 2.98), Vector2(-7.86, 2.80), Vector2(-8.04, 2.50), Vector2(-8.06, 1.72)]), 1.62), paint)
	c._add_box(p, Vector3(3.18, 0.05, 0.62), Vector3(0, 3.07, -6.12), paint)
	for s: float in [-1.0, 1.0]:
		c._add_box(p, Vector3(0.05, 1.35, 1.95), Vector3(s * 1.58, 2.35, -6.62), paint)
		c._add_box(p, Vector3(0.10, 0.03, 1.45), Vector3(s * 0.85, 3.075, -6.60), black, Vector3(-3.5, 0, 0)) # louvres
		c._add_box(p, Vector3(0.05, 0.16, 0.06), Vector3(s * 1.30, 3.06, -7.35), black)
		_round_lamp(c, p, Vector3(s * 1.26, 2.40, -8.04), 0.29, 0.22)
		_round_lamp(c, p, Vector3(s * 1.86, 2.42, -7.72), 0.17, 0.20)
		c._add_box(p, Vector3(0.30, 0.09, 0.05), Vector3(s * 1.94, 2.16, -7.76), c._mat_yellow)
	# upright bars in a rounded frame, and our own compass star
	c._add_box(p, Vector3(1.86, 0.98, 0.08), Vector3(0, 2.34, -8.11), rim)
	c._add_box(p, Vector3(1.76, 0.88, 0.10), Vector3(0, 2.34, -8.11), black)
	for i in range(13):
		c._add_box(p, Vector3(0.045, 0.86, 0.07), Vector3(-0.78 + i * 0.13, 2.34, -8.15), dark)
	c._add_box(p, Vector3(1.76, 0.06, 0.09), Vector3(0, 2.34, -8.16), rim)
	c._add_cyl(p, 0.17, 0.06, Vector3(0, 2.34, -8.20), rim, Vector3(90, 0, 0))
	c._add_cyl(p, 0.14, 0.07, Vector3(0, 2.34, -8.205), black, Vector3(90, 0, 0))
	for a in [0.0, 60.0, 120.0]:
		c._add_box(p, Vector3(0.035, 0.24, 0.03), Vector3(0, 2.34, -8.24), c._mat_accent, Vector3(0, 0, a))
	# steel bumper with a winch, hooks and a bar of light
	CruiserBody._mi(p, CruiserBody._nose(PackedVector2Array([Vector2(-7.95, 1.86), Vector2(-8.52, 1.80), Vector2(-8.62, 1.42), Vector2(-8.36, 1.02), Vector2(-7.9, 0.98)]), 2.62), black)
	c._add_box(p, Vector3(2.5, 0.40, 0.05), Vector3(0, 0.98, -8.28), rim, Vector3(-42, 0, 0))
	c._add_box(p, Vector3(1.15, 0.17, 0.09), Vector3(0, 1.72, -8.66), black)
	c._add_box(p, Vector3(1.06, 0.10, 0.06), Vector3(0, 1.72, -8.70), c._mat_lamp)
	c._add_box(p, Vector3(0.52, 0.17, 0.10), Vector3(0, 1.40, -8.70), rim)
	c._add_cyl(p, 0.055, 0.36, Vector3(0, 1.40, -8.76), black, Vector3(0, 0, 90))
	c._add_cyl(p, 0.045, 1.5, Vector3(0, 2.02, -8.52), black, Vector3(0, 0, 90))
	for s: float in [-1.0, 1.0]:
		c._add_cyl(p, 0.045, 0.34, Vector3(s * 0.82, 1.90, -8.50), black, Vector3(0, 0, s * 32.0))
		c._add_box(p, Vector3(0.09, 0.26, 0.16), Vector3(s * 1.08, 1.44, -8.70), rim)
		c._add_cyl(p, 0.08, 0.045, Vector3(s * 1.08, 1.28, -8.76), rim, Vector3(0, 0, 90))
		c._add_box(p, Vector3(0.24, 0.12, 0.07), Vector3(s * 1.85, 1.52, -8.60), c._mat_lamp)
		c._add_box(p, Vector3(0.30, 0.18, 0.05), Vector3(s * 1.85, 1.52, -8.58), trim)

# ------------------------------------------------------------------ inside
static var _wall: ShaderMaterial

static func _room(part: int, colours: Array) -> ShaderMaterial:
	return Decor.cabin_surface(part, Vector2(F, 90.0), 2.40, colours, true)

static func rooms(c: SnowCruiser) -> void:
	var p := c._interior_root
	_wall = _room(0, [Color(0.50, 0.52, 0.49), Color(0.155, 0.175, 0.140), Color(0.03, 0.03, 0.03)])
	var floor_m := _room(1, [Color(0.17, 0.18, 0.18), Color(0.13, 0.14, 0.14), Color.BLACK])
	var ceil_m := _room(2, [Color(0.40, 0.42, 0.41), Color.WHITE, Color.WHITE])
	c._add_box(p, Vector3(3.98, 0.06, 15.5), Vector3(-0.37, F - 0.03, 1.85), floor_m)
	c._add_box(p, Vector3(0.74, 0.06, 5.35), Vector3(1.99, F - 0.03, -3.225), floor_m) # open above the steps
	c._add_box(p, Vector3(0.74, 0.06, 8.85), Vector3(1.99, F - 0.03, 5.175), floor_m)
	c._add_box(p, Vector3(0.90, 0.04, 1.40), Vector3(2.0, 1.44, 0.10), c._mat_dark_metal)
	c._add_box(p, Vector3(4.72, 0.04, 7.0), Vector3(0, F + 2.34, -2.15), ceil_m)      # low ceiling in front
	c._add_box(p, Vector3(3.92, 0.04, 8.3), Vector3(0, F + 2.98, 5.48), ceil_m)
	c._add_box(p, Vector3(4.6, 0.70, 0.06), Vector3(0, F + 2.68, 1.36), _wall)
	c._add_box(p, Vector3(4.66, 3.05, 0.06), Vector3(0, F + 1.50, 9.62), _wall)
	for s: float in [-1.0, 1.0]:
		var holes: Array = (WINDOWS + (BUNK_WINDOWS if s < 0.0 else [])).map(func(w): return [1, w[0], w[1], WY[0], WY[1]])
		if s < 0.0:
			CruiserBody._side(c, p, s * 2.28, 0.06, F, ROOF, -3.05, 9.6, holes, _wall)
		else:
			c._add_box(p, Vector3(0.06, ROOF - F, 2.52), Vector3(2.28, (ROOF + F) * 0.5, -1.79), _wall)
			c._add_box(p, Vector3(0.06, ROOF - 4.12, 1.24), Vector3(2.28, (ROOF + 4.12) * 0.5, 0.10), _wall)
			CruiserBody._side(c, p, s * 2.28, 0.06, F, ROOF, 0.72, 9.6, holes, _wall)
		c._add_box(p, Vector3(0.05, 0.74, 8.3), Vector3(s * 2.10, F + 2.72, 5.48), ceil_m, Vector3(0, 0, s * 27.0)) # the slope of the roof
		CruiserBody._side(c, p, s * 2.22, 0.06, F, F + 2.34, -5.62, -3.05, [[1, -5.30, -4.42, 3.22, 4.18], [1, -4.28, -3.62, 3.22, 4.18]], c._mat_cab_trim)
		c._add_box(p, Vector3(0.12, F + 2.0, 0.06), Vector3(s * 2.26, F + 1.0, -3.04), c._mat_cab_trim)
	_frame(c, p)
	_doorway(c, p)
	c._add_partition_with_door("r_living", "ประตูห้องพักผ่อน", 1, 1.35, "โถงทางเข้า", "ครัว", 0.0, 2.36, _wall)
	c._add_partition_with_door("r_bunk", "ประตูห้องนอน", 1, 6.95, "ห้องเก็บของ", "ห้องนอน", 0.0, 2.98, _wall)
	_cockpit(c, p)
	_control_desk(c, p)
	_armoury(c, p)
	_galley(c, p)
	_stores(c, p)
	_bunks(c, p)
	for ld in [[2.31, -4.3, 0.55], [2.31, -1.7, 0.85], [2.31, 0.3, 0.75], [2.95, 2.9, 1.1], [2.95, 5.7, 1.1], [2.95, 8.2, 0.9]]:
		for x in [-0.42, 0.42]:
			c._add_box(p, Vector3(0.10, 0.03, 1.10), Vector3(x, F + ld[0], ld[1]), Decor.mat("dark"))
			c._add_box(p, Vector3(0.055, 0.03, 1.04), Vector3(x, F + ld[0] - 0.012, ld[1]), Decor.mat("lens"))
		var l := OmniLight3D.new()
		l.position = Vector3(0.0, F + ld[0] - 0.40, ld[1])
		l.light_color = Color(1.0, 0.94, 0.86)
		l.light_energy = 2.0 * ld[2]
		l.omni_range = 5.2
		p.add_child(l)
		c.cabin_lights.append(l)
	var dark: Array = []
	for b in c.interior_box_colliders:
		dark.append([Rect2(b["min_x"], b["min_z"], b["max_x"] - b["min_x"], b["max_z"] - b["min_z"]), F + 0.012, 0.45])
	Decor.contact_shadows(p, dark, Rect2(-2.24, -5.0, 4.48, 14.5))
	c.interior_interactables.append_array([
		{"id": "co_seat", "deck": 1, "pos": Vector3(0.90, F + 0.8, -3.70), "radius": 1.05},
		{"id": "drive_seat", "deck": 1, "pos": Vector3(-0.55, F + 0.8, -4.00), "radius": 1.25},
		{"id": "control", "deck": 1, "pos": Vector3(-1.0, F + 0.8, -1.73), "radius": 1.5},
		{"id": "armor", "deck": 1, "pos": Vector3(1.30, F + 0.8, 0.95), "radius": 0.95},
		{"id": "gun_locker", "deck": 1, "pos": Vector3(1.5, F + 0.8, -1.95), "radius": 1.3},
		{"id": "heater", "deck": 1, "pos": Vector3(-1.7, F + 0.8, 0.70), "radius": 1.25},
		{"id": "cruiser_door_in", "deck": 1, "pos": Vector3(1.6, F + 0.8, 0.10), "radius": 1.5},
		{"id": "galley", "deck": 1, "pos": Vector3(-1.1, F + 0.8, 2.75), "radius": 1.6},
		{"id": "medkit", "deck": 1, "pos": Vector3(-1.45, F + 0.8, 5.15), "radius": 1.35},
		{"id": "storage", "deck": 1, "pos": Vector3(-1.2, F + 0.8, 6.30), "radius": 1.45},
		{"id": "workbench", "deck": 1, "pos": Vector3(1.45, F + 0.8, 5.10), "radius": 1.35},
		{"id": "spare_tire", "deck": 1, "pos": Vector3(1.45, F + 0.8, 6.35), "radius": 1.3},
		{"id": "bunk", "deck": 1, "pos": Vector3(-0.8, F + 0.8, 8.25), "radius": 1.7},
	])

static func _bolts(p: Node3D, a: Vector3, b: Vector3, n: int) -> void:
	for i in range(n):
		Decor.ball(p, Vector3.ONE * 0.022, a.lerp(b, (i + 0.5) / n), "steel")

static func _label(c: SnowCruiser, txt: String, at: Vector3, yaw: float, px: float = 0.0046) -> void:
	c._add_room_sign(txt, at, yaw, px)

static func _frame(c: SnowCruiser, p: Node3D) -> void:
	# What makes it a working vehicle: a roll cage in plain sight, cable trays, wheel boxes, lashing rails, grab bars.
	for z in [-3.05, -0.62, 0.86, 3.05, 4.62, 5.78, 8.22]:
		var top := F + (2.30 if z < 1.35 else 2.94)
		var wide := 2.20 if z < 1.35 else 1.86
		Decor.cyl(p, 0.038, wide * 2.0, Vector3(0, top - 0.02, z), "dark", Vector3(0, 0, 90), 14)
		for s: float in [-1.0, 1.0]:
			if z < 1.35:
				if z != -0.62 or s < 0.0:
					Decor.cyl(p, 0.038, 0.62, Vector3(s * 2.19, F + 2.02, z), "dark", Vector3.ZERO, 14)
			else:
				Decor.cyl(p, 0.038, 0.78, Vector3(s * 2.03, F + 2.62, z), "dark", Vector3(0, 0, s * 27.0), 14)
				Decor.cyl(p, 0.038, 0.40, Vector3(s * 2.20, F + 2.10, z), "dark", Vector3.ZERO, 14)
			Decor.box(p, Vector3(0.10, 0.10, 0.10), Vector3(s * (wide - 0.02), top - 0.03, z), "orange")
	for s: float in [-1.0, 1.0]:
		c._add_box(p, Vector3(0.62, 0.44, 5.7), Vector3(s * 1.97, F + 0.22, 1.42 + 2.80), c._mat_dark_metal) # over the wheels
		c._add_box(p, Vector3(0.62, 0.44, 2.6), Vector3(s * 1.97, F + 0.22, 8.30), c._mat_dark_metal)
		Decor.box(p, Vector3(0.20, 0.05, 8.1), Vector3(s * 1.62, F + 2.86, 5.45), "dark")
		for k in range(3):
			Decor.cyl(p, 0.016, 8.1, Vector3(s * (1.56 + k * 0.05), F + 2.90, 5.45), ["orange", "dark", "red"][k], Vector3(90, 0, 0), 8)
		Decor.cyl(p, 0.020, 4.2, Vector3(s * 1.05, F + 2.16, -0.95), "orange", Vector3(90, 0, 0), 12) # overhead grab bar
		for z in [-2.9, -0.95, 1.0]:
			Decor.box(p, Vector3(0.03, 0.16, 0.05), Vector3(s * 1.05, F + 2.24, z), "dark")
	for w in WINDOWS + BUNK_WINDOWS:
		for s: float in [-1.0, 1.0]:
			if s > 0.0 and w in BUNK_WINDOWS:
				continue
			var z: float = (w[0] + w[1]) * 0.5
			var l: float = w[1] - w[0]
			for k: float in [-1.0, 1.0]:
				Decor.box(p, Vector3(0.05, 0.055, l + 0.12), Vector3(s * 2.24, (WY[0] + WY[1]) * 0.5 + k * 0.35, z), "dark")
				Decor.box(p, Vector3(0.05, 0.75, 0.055), Vector3(s * 2.24, (WY[0] + WY[1]) * 0.5, z + k * (l * 0.5 + 0.03)), "dark")
			_bolts(p, Vector3(s * 2.21, WY[1] + 0.025, w[0]), Vector3(s * 2.21, WY[1] + 0.025, w[1]), 5)
	Decor.box(p, Vector3(1.10, 0.014, 5.3), Vector3(0, F + 0.010, 4.15), "dark") # rubber walkway
	for s: float in [-1.0, 1.0]:
		Decor.box(p, Vector3(0.03, 0.016, 5.3), Vector3(s * 0.56, F + 0.012, 4.15), "yellow")

static func _doorway(c: SnowCruiser, p: Node3D) -> void:
	# Two steps down to the boarding door
	for z in [-0.56, 0.76]:
		c._add_box(p, Vector3(0.86, 0.92, 0.06), Vector3(2.02, F - 0.36, z), c._mat_dark_metal)
		c._add_box(p, Vector3(0.22, 2.08, 0.06), Vector3(2.36, F + 1.02, z), c._mat_door_frame)
	c._add_box(p, Vector3(0.22, 0.06, 1.30), Vector3(2.36, F + 2.04, 0.10), c._mat_door_frame)
	for st in [[1.86, F - 0.24], [2.20, F - 0.50]]:
		Decor.box(p, Vector3(0.36, 0.05, 1.24), Vector3(st[0], st[1], 0.10), "steel")
		Decor.box(p, Vector3(0.03, 0.055, 1.24), Vector3(st[0] + 0.18, st[1], 0.10), "yellow")
	Decor.box(p, Vector3(0.10, 0.02, 1.24), Vector3(1.60, F + 0.008, 0.10), "yellow")
	c._add_solid_box(1, 1.62, 2.35, -0.70, 0.86)
	for z in [-0.62, 0.82]:
		Decor.cyl(p, 0.022, 1.20, Vector3(1.66, F + 0.85, z), "orange", Vector3.ZERO, 14)
	Decor.box(p, Vector3(0.05, 0.36, 0.13), Vector3(2.215, F + 1.42, 1.04), "dark")
	Decor.cyl(p, 0.036, 0.05, Vector3(2.18, F + 1.50, 1.04), "green", Vector3(0, 0, 90), 18)
	Decor.cyl(p, 0.036, 0.05, Vector3(2.18, F + 1.36, 1.04), "red", Vector3(0, 0, 90), 18)
	Decor.pic(p, "exit", Vector3(2.235, F + 2.16, 0.10), 0.42, "x-", "glow")
	c.suits = Armor.rack(p, Vector3(0.96, F, 1.05), 0.48, 28.0)
	c._add_solid_box(1, 0.78, 2.35, 0.90, 1.42)
	_label(c, "ชุดเกราะ", Vector3(1.44, F + 2.14, 1.31), 180.0, 0.0042)
	# heater opposite the door
	Decor.box(p, Vector3(0.52, 0.98, 1.05), Vector3(-1.98, F + 0.50, 0.70), "olive")
	Decor.box(p, Vector3(0.02, 0.44, 0.86), Vector3(-1.715, F + 0.34, 0.70), "dark")
	for i in range(6):
		c._add_box(p, Vector3(0.02, 0.022, 0.82), Vector3(-1.70, F + 0.18 + i * 0.066, 0.70), c.heater_glow_mat)
	Decor.pic(p, "panel", Vector3(-1.715, F + 0.80, 0.70), 0.52, "x+", "pic", 0, 0.24)
	Decor.cyl(p, 0.085, 1.30, Vector3(-2.06, F + 1.64, 0.92), "steel")
	Decor.box(p, Vector3(0.05, 0.62, 0.42), Vector3(-2.22, F + 1.50, 0.42), "steel")
	Decor.pic(p, "map", Vector3(-1.45, F + 1.52, 1.27), 0.95, "z-", "pic", 0, 0, "dark")
	c._add_solid_box(1, -2.35, -1.68, 0.14, 1.30)
	c.stove_fire_light = OmniLight3D.new()
	c.stove_fire_light.position = Vector3(-1.35, F + 0.45, 0.70)
	c.stove_fire_light.light_color = Color(1.0, 0.50, 0.20)
	c.stove_fire_light.omni_range = 3.2
	p.add_child(c.stove_fire_light)

static func _bucket_seat(c: SnowCruiser, p: Node3D, at: Vector3, face: float) -> void:
	# A suspension seat with a four-point harness. face: 0 looks forward, 90 to the left.
	var n := Node3D.new()
	n.position = at
	n.rotation_degrees.y = face
	p.add_child(n)
	Decor.box(n, Vector3(0.46, 0.05, 0.46), Vector3(0, 0.05, 0), "dark")
	for k in range(4): # bellows
		Decor.box(n, Vector3(0.36 - (k % 2) * 0.05, 0.07, 0.36 - (k % 2) * 0.05), Vector3(0, 0.12 + k * 0.07, 0), "dark")
	c._add_box(n, Vector3(0.52, 0.13, 0.52), Vector3(0, 0.46, 0), c._mat_seat, Vector3(4, 0, 0))
	c._add_box(n, Vector3(0.48, 0.78, 0.12), Vector3(0, 0.86, 0.27), c._mat_seat, Vector3(9, 0, 0))
	c._add_box(n, Vector3(0.28, 0.18, 0.10), Vector3(0, 1.36, 0.35), c._mat_seat, Vector3(9, 0, 0))
	for s: float in [-1.0, 1.0]:
		c._add_box(n, Vector3(0.10, 0.17, 0.48), Vector3(s * 0.26, 0.50, 0), c._mat_seat)
		c._add_box(n, Vector3(0.10, 0.62, 0.18), Vector3(s * 0.24, 0.82, 0.23), c._mat_seat, Vector3(9, 0, 0))
		Decor.box(n, Vector3(0.05, 0.72, 0.012), Vector3(s * 0.11, 0.90, 0.195), "orange", Vector3(9, 0, s * 4.0))
		Decor.box(n, Vector3(0.06, 0.05, 0.36), Vector3(s * 0.32, 0.70, 0.06), "dark")
	Decor.box(n, Vector3(0.09, 0.07, 0.03), Vector3(0, 0.62, 0.17), "steel")

static func _cockpit(c: SnowCruiser, p: Node3D) -> void:
	# A square, hard-wearing dashboard: instruments, a centre stack leaning to the driver, real switches.
	var shell := Decor.finish([Color(0.075, 0.080, 0.078), 0.62, 0.0, "leather"], 2.0)
	var accent := c._lit(Color(0.45, 0.28, 0.08), Color(1.0, 0.55, 0.15), 0.8)
	CruiserBody._mi(p, _prism(PackedVector2Array([Vector2(-5.80, 0.35), Vector2(-5.80, 0.90), Vector2(-5.36, 0.93), Vector2(-5.32, 0.89), Vector2(-5.14, 0.52), Vector2(-5.20, 0.35)]), -2.20, 2.20), shell, Vector3(0, F, 0))
	c._add_box(p, Vector3(4.40, 0.42, 0.10), Vector3(0, F + 0.18, -5.42), shell)
	c._add_box(p, Vector3(1.55, 0.05, 0.22), Vector3(-0.95, F + 0.945, -5.40), shell, Vector3(-6, 0, 0)) # hood over the instruments
	c._add_box(p, Vector3(4.36, 0.012, 0.014), Vector3(0, F + 0.505, -5.135), accent)
	Decor.box(p, Vector3(1.55, 0.03, 0.03), Vector3(1.30, F + 0.80, -5.20), "steel") # grab rail for the passenger
	for x in [0.62, 1.98]:
		Decor.box(p, Vector3(0.04, 0.05, 0.10), Vector3(x, F + 0.80, -5.24), "dark")
	# instruments, the same live display as the other truck
	c._radar_vp = SubViewport.new()
	c._radar_vp.size = Vector2i(1800, 300) if not GameState.is_mobile else Vector2i(1200, 200)
	c._radar_vp.disable_3d = true
	c._radar_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	c.body.add_child(c._radar_vp)
	c._cockpit_display = CockpitDisplay.new()
	c._cockpit_display.size = Vector2(c._radar_vp.size)
	c._radar_vp.add_child(c._cockpit_display)
	var lean := -rad_to_deg(atan2(0.18, 0.37))
	var on := Vector3(0, 0.030, 0.015)
	c._add_box(p, Vector3(1.50, 0.29, 0.03), Vector3(-0.95, F + 0.705, -5.232) , Decor.mat("dark"), Vector3(lean, 0, 0))
	_screen(p, c._radar_vp.get_texture(), Vector3(-0.95, F + 0.705, -5.232) + on, 1.44, 0.24, Vector3(lean, 0, 0))
	# round steering wheel
	c.steering_wheel_node = Node3D.new()
	c.steering_wheel_node.position = Vector3(-0.95, F + 0.60, -4.92)
	c.steering_wheel_node.rotation_degrees = Vector3(-42, 0, 0)
	p.add_child(c.steering_wheel_node)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.172
	ring.outer_radius = 0.210
	ring.rings = 36
	ring.ring_segments = 10
	CruiserBody._mi(c.steering_wheel_node, ring, shell, Vector3.ZERO, Vector3(90, 0, 0))
	c.steering_wheel_node.set_meta("pull", 0.30)
	c._add_cyl(c.steering_wheel_node, 0.032, 0.66, Vector3(0, 0, -0.33), shell, Vector3(90, 0, 0))
	c._add_cyl(c.steering_wheel_node, 0.058, 0.05, Vector3.ZERO, shell, Vector3(90, 0, 0))
	c._add_cyl(c.steering_wheel_node, 0.030, 0.055, Vector3.ZERO, c._mat_accent, Vector3(90, 0, 0))
	for a in [0.0, 180.0, 270.0]:
		var r := deg_to_rad(a)
		c._add_box(c.steering_wheel_node, Vector3(0.14, 0.035, 0.018), Vector3(cos(r), sin(r), 0) * 0.115, Decor.mat("steel"), Vector3(0, 0, a))
	c.steering_wheel_node.set_meta("grip", Vector2(0.191, 0.04))
	# centre console with levers and a row of guarded switches
	c._add_box(p, Vector3(0.44, 0.44, 1.05), Vector3(0.0, F + 0.22, -4.72), shell)
	Decor.box(p, Vector3(0.38, 0.02, 0.98), Vector3(0.0, F + 0.45, -4.72), "satin")
	for k in range(3):
		Decor.cyl(p, 0.012, 0.18, Vector3(-0.10 + k * 0.10, F + 0.54, -4.55), "steel", Vector3(-12, 0, 0), 8)
		Decor.ball(p, Vector3.ONE * 0.05, Vector3(-0.10 + k * 0.10, F + 0.635, -4.57), ["dark", "red", "yellow"][k])
	for k in range(2):
		Decor.cyl(p, 0.045, 0.10, Vector3(-0.09 + k * 0.18, F + 0.48, -4.32), "dark", Vector3.ZERO, 16)
	for k in range(9):
		Decor.box(p, Vector3(0.045, 0.02, 0.05), Vector3(0.36 + k * 0.075, F + 0.60, -5.155), "red" if k == 0 else "satin", Vector3(lean - 90.0, 0, 0))
	c._add_solid_box(1, -2.35, 2.35, -6.0, -5.12)
	c._add_solid_box(1, -0.24, 0.24, -5.3, -4.20)
	for x in [-0.95, 0.95]:
		_bucket_seat(c, p, Vector3(x, F, -4.10), 0.0)
		c._add_solid_box(1, x - 0.36, x + 0.36, -4.45, -3.72)
		Decor.box(p, Vector3(0.80, 0.014, 0.9), Vector3(x, F + 0.010, -4.80), "dark")
	for k in range(3):
		Decor.box(p, Vector3(0.085, 0.13, 0.025), Vector3(-1.12 + k * 0.17, F + 0.17, -5.33), "steel", Vector3(-32, 0, 0))
	# overhead: switch panel, radio, visors
	Decor.box(p, Vector3(2.5, 0.16, 0.55), Vector3(0, F + 2.24, -5.02), "satin")
	Decor.pic(p, "panel", Vector3(-0.55, F + 2.235, -4.74), 0.86, "z+", "pic", 0, 0.13)
	Decor.pic(p, "scr1", Vector3(0.55, F + 2.235, -4.74), 0.24, "z+", "glow", 0, 0.12)
	Decor.pic(p, "panel", Vector3(0.98, F + 2.235, -4.74), 0.40, "z+", "pic", 0, 0.12)
	for x in [-1.1, 1.1]:
		Decor.box(p, Vector3(0.78, 0.20, 0.025), Vector3(x, F + 2.20, -5.42), "grey", Vector3(-30, 0, 0))
	for s: float in [-1.0, 1.0]:
		Decor.box(p, Vector3(0.07, 0.78, 2.3), Vector3(s * 2.17, F + 0.62, -4.32), "satin") # door card
		Decor.box(p, Vector3(0.12, 0.07, 1.0), Vector3(s * 2.10, F + 0.80, -4.30), "dark")
		Decor.box(p, Vector3(0.03, 0.05, 0.24), Vector3(s * 2.08, F + 0.64, -4.75), "orange")
		Decor.cyl(p, 0.018, 0.52, Vector3(s * 2.12, F + 1.52, -5.50), "orange", Vector3(-8, 0, 0), 12)
		_bolts(p, Vector3(s * 2.125, F + 0.97, -5.4), Vector3(s * 2.125, F + 0.97, -3.2), 8)
	Decor.extinguisher(p, Vector3(1.95, F, -3.12), "z-")

static func _screen(p: Node3D, tex: Texture2D, at: Vector3, w: float, h: float, rot: Vector3) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return CruiserBody._mi(p, q, m, at, rot)

static func _control_desk(c: SnowCruiser, p: Node3D) -> void:
	# Right behind the driver: a steel desk, a wall of screens and a rack of radios.
	var z := -1.73
	Decor.box(p, Vector3(0.70, 0.05, 2.90), Vector3(-1.90, F + 0.76, z), "satin")
	Decor.box(p, Vector3(0.04, 0.07, 2.90), Vector3(-1.545, F + 0.75, z), "yellow")
	for k in [-1.22, 1.22]:
		Decor.box(p, Vector3(0.56, 0.74, 0.40), Vector3(-1.96, F + 0.37, z + k), "olive")
		for i in range(3):
			Decor.box(p, Vector3(0.02, 0.19, 0.34), Vector3(-1.675, F + 0.14 + i * 0.23, z + k), "satin")
			Decor.box(p, Vector3(0.03, 0.03, 0.14), Vector3(-1.66, F + 0.19 + i * 0.23, z + k), "steel")
	Decor.box(p, Vector3(0.07, 1.40, 2.96), Vector3(-2.215, F + 1.50, z), "dark")
	for i in range(4):
		Decor.box(p, Vector3(0.10, 1.44, 0.03), Vector3(-2.20, F + 1.50, z - 1.47 + i * 0.98), "steel")
	for i in range(3):
		Decor.box(p, Vector3(0.17, 0.025, 0.44), Vector3(-1.72, F + 0.80, z - 0.92 + i * 0.86), "dark")
		Decor.box(p, Vector3(0.13, 0.010, 0.40), Vector3(-1.72, F + 0.815, z - 0.92 + i * 0.86), "satin")
	Decor.box(p, Vector3(0.22, 0.20, 0.50), Vector3(-2.02, F + 0.885, z + 1.10), "satin") # the radio
	Decor.pic(p, "panel", Vector3(-1.905, F + 0.885, z + 1.10), 0.46, "x+", "pic", 0, 0.17)
	Decor.cyl(p, 0.007, 0.30, Vector3(-1.86, F + 0.93, z + 0.72), "dark", Vector3(0, 0, -30), 6)
	Decor.ball(p, Vector3(0.055, 0.055, 0.055), Vector3(-1.78, F + 1.06, z + 0.72), "dark")
	Decor.cyl(p, 0.038, 0.10, Vector3(-1.64, F + 0.83, z - 1.25), "steel", Vector3.ZERO, 12)
	for s: float in [-1.0, 1.0]: # headset on its hook
		Decor.cyl(p, 0.05, 0.03, Vector3(-1.60, F + 0.60, z + 0.55 + s * 0.05), "dark", Vector3(90, 0, 0), 14)
	_bucket_seat(c, p, Vector3(-1.08, F, z), 90.0)
	c._add_solid_box(1, -2.35, -1.52, z - 1.48, z + 1.48)
	c._add_solid_box(1, -1.42, -0.74, z - 0.34, z + 0.34)
	_label(c, "ควบคุมรถ  •  เรดาร์  •  วิทยุ", Vector3(-2.12, F + 2.24, z), 90.0, 0.0040)
	c.control = ControlRoom.new()
	c.control.cruiser = c
	p.add_child(c.control)
	c.control.build(Vector3(-2.175, F + 1.48, z))
	# the driver sees the radar and the gauges too
	var lean := -rad_to_deg(atan2(0.18, 0.37))
	c._add_box(p, Vector3(0.52, 0.42, 0.04), Vector3(0.14, F + 0.80, -5.20), Decor.mat("dark"), Vector3(lean * 0.6, -14, 0))
	c.control.repeat_radar(Vector3(0.14, F + 0.80, -5.20) + Vector3(-0.006, 0.012, 0.024), 0.47, 0.37, Vector3(lean * 0.6, -14, 0))

static func _rack(p: Node3D, x: float, z0: float, z1: float, heights: Array, depth: float = 0.58) -> void:
	# Open steel shelving with a strap across the front of every shelf
	var s := signf(x)
	for h in heights:
		Decor.box(p, Vector3(depth, 0.035, z1 - z0), Vector3(x, F + h, (z0 + z1) * 0.5), "steel")
		Decor.box(p, Vector3(0.012, 0.035, z1 - z0), Vector3(x - s * depth * 0.5, F + h + 0.16, (z0 + z1) * 0.5), "orange")
	for z in [z0, z1]:
		for d in [-0.5, 0.5]:
			Decor.box(p, Vector3(0.04, float(heights[-1]) - 0.40, 0.04), Vector3(x + d * (depth - 0.04), F + 0.42 + (float(heights[-1]) - 0.40) * 0.5, z), "dark")

static func _case(p: Node3D, at: Vector3, size: Vector3, id: String, face: String, mark: String = "") -> void:
	# A hard transport case with ribs, latches and a label
	var s := -1.0 if face == "x-" else 1.0
	Decor.box(p, size, at, id)
	Decor.box(p, Vector3(size.x + 0.02, 0.025, size.z + 0.02), at + Vector3(0, size.y * 0.22, 0), "dark")
	for k in [-0.3, 0.3]:
		Decor.box(p, Vector3(0.03, 0.07, 0.05), at + Vector3(s * size.x * 0.5, size.y * 0.20, k * size.z), "steel")
	if mark != "":
		Decor.pic(p, mark, at + Vector3(s * (size.x * 0.5 + 0.002), -size.y * 0.14, 0), minf(0.17, size.z * 0.5), face)

static func _armoury(c: SnowCruiser, p: Node3D) -> void:
	# Weapons and ammunition, opposite the control desk
	Decor.box(p, Vector3(0.06, 1.30, 2.30), Vector3(2.22, F + 1.36, -1.95), "dark")
	for r in [1.02, 1.62]:
		Decor.box(p, Vector3(0.16, 0.05, 2.30), Vector3(2.13, F + r, -1.95), "steel")
	var i := 0
	for id in ["rifle", "carbine", "shotgun", "rifle", "carbine"]:
		var g := Weapons.make_model(id)
		g.position = Vector3(2.06, F + 1.22, -2.85 + i * 0.44)
		g.rotation_degrees = Vector3(90, 0, 0)
		p.add_child(g)
		Decor.box(p, Vector3(0.05, 0.05, 0.10), Vector3(2.06, F + 1.62, -2.85 + i * 0.44), "orange")
		i += 1
	Decor.box(p, Vector3(0.62, 0.04, 2.36), Vector3(1.96, F + 0.86, -1.95), "steel")
	Decor.box(p, Vector3(0.58, 0.82, 2.30), Vector3(1.96, F + 0.42, -1.95), "olive")
	for k in range(4):
		for h in [0.22, 0.62]:
			Decor.box(p, Vector3(0.02, 0.36, 0.53), Vector3(1.665, F + h, -2.81 + k * 0.573), "satin")
			Decor.box(p, Vector3(0.03, 0.03, 0.18), Vector3(1.65, F + h + 0.10, -2.81 + k * 0.573), "steel")
	for k in range(4):
		_case(p, Vector3(1.96, F + 0.97, -2.80 + k * 0.52), Vector3(0.30, 0.18, 0.36), ["olive", "pack", "olive", "orange"][k], "x-")
	for k in range(3):
		_case(p, Vector3(2.02, F + 2.06, -2.60 + k * 0.66), Vector3(0.40, 0.26, 0.56), "pack", "x-", "label")
	Decor.box(p, Vector3(0.46, 0.04, 2.20), Vector3(2.02, F + 1.90, -1.95), "steel")
	c._add_solid_box(1, 1.62, 2.35, -3.18, -0.72)
	_label(c, "อาวุธและกระสุน", Vector3(2.10, F + 1.79, -1.95), -90.0, 0.0042)

static func _galley(c: SnowCruiser, p: Node3D) -> void:
	# Steel kitchen on the left, a table for three on the right
	CruiserBody._cupboards(p, Vector3(-1.94, F + 0.46, 2.95), Vector3(0.62, 0.90, 2.90), 5, 1.0, "satin")
	Decor.box(p, Vector3(0.68, 0.045, 2.94), Vector3(-1.92, F + 0.925, 2.95), "steel")
	Decor.box(p, Vector3(0.44, 0.02, 0.56), Vector3(-1.92, F + 0.955, 2.05), "chrome")
	Decor.box(p, Vector3(0.34, 0.01, 0.46), Vector3(-1.90, F + 0.967, 2.05), "dark")
	Decor.cyl(p, 0.014, 0.28, Vector3(-2.12, F + 1.09, 2.05), "chrome", Vector3.ZERO, 8)
	Decor.cyl(p, 0.012, 0.18, Vector3(-2.04, F + 1.22, 2.05), "chrome", Vector3(0, 0, 90), 8)
	Decor.box(p, Vector3(0.48, 0.03, 0.66), Vector3(-1.90, F + 0.96, 3.02), "dark") # gas hob with a rail round it
	for z in [2.86, 3.18]:
		for k in range(4):
			Decor.box(p, Vector3(0.20, 0.012, 0.015), Vector3(-1.90, F + 0.985, z), "steel", Vector3(0, k * 45.0, 0))
	for z in [2.68, 3.36]:
		Decor.cyl(p, 0.010, 0.46, Vector3(-1.90, F + 1.05, z), "steel", Vector3(0, 0, 90), 8)
	Decor.cyl(p, 0.11, 0.16, Vector3(-1.90, F + 1.07, 2.86), "steel")
	Decor.cyl(p, 0.115, 0.02, Vector3(-1.90, F + 1.155, 2.86), "dark")
	Decor.cyl(p, 0.12, 0.04, Vector3(-1.90, F + 1.01, 3.18), "dark", Vector3.ZERO, 18)
	Decor.box(p, Vector3(0.03, 0.03, 0.22), Vector3(-1.90, F + 1.02, 3.36), "dark")
	Decor.box(p, Vector3(0.40, 0.30, 0.46), Vector3(-2.02, F + 1.10, 4.10), "satin")
	Decor.pic(p, "scr1", Vector3(-1.815, F + 1.10, 4.10), 0.28, "x+", "glow")
	# lockers under the roof with nets instead of doors
	for s: float in [-1.0, 1.0]:
		Decor.box(p, Vector3(0.36, 0.03, 2.86), Vector3(s * 2.02, F + 2.00, 2.98), "satin")
		for i in range(5):
			_case(p, Vector3(s * 2.04, F + 2.16, 1.82 + i * 0.58), Vector3(0.30, 0.27, 0.46), ["cream", "pack", "tan", "olive", "cream"][i], "x+" if s < 0.0 else "x-")
		Decor.box(p, Vector3(0.012, 0.03, 2.86), Vector3(s * 1.85, F + 2.13, 2.98), "orange")
		Decor.box(p, Vector3(0.012, 0.03, 2.86), Vector3(s * 1.85, F + 2.25, 2.98), "orange")
	Decor.box(p, Vector3(0.03, 0.015, 2.6), Vector3(-1.88, F + 1.975, 2.98), "lens")
	c._add_solid_box(1, -2.35, -1.55, 1.42, 4.46)
	for z in [1.78, 4.06]:
		Decor.box(p, Vector3(1.20, 0.42, 0.44), Vector3(1.66, F + 0.21, z), "olive")
		Decor.box(p, Vector3(1.20, 0.11, 0.46), Vector3(1.66, F + 0.47, z), "hide")
		Decor.box(p, Vector3(1.20, 0.52, 0.10), Vector3(1.66, F + 0.82, z + (-0.21 if z < 2.0 else 0.21)), "hide")
	Decor.box(p, Vector3(1.10, 0.05, 1.05), Vector3(1.70, F + 0.76, 2.92), "birch")
	Decor.box(p, Vector3(1.13, 0.035, 1.08), Vector3(1.70, F + 0.755, 2.92), "dark")
	Decor.cyl(p, 0.05, 0.74, Vector3(1.80, F + 0.38, 2.92), "steel")
	for d in [[1.35, 2.62, "steel"], [1.42, 3.20, "steel"], [1.98, 2.66, "orange"]]:
		Decor.cyl(p, 0.042, 0.09, Vector3(d[0], F + 0.83, d[1]), d[2], Vector3.ZERO, 12)
	Decor.cyl(p, 0.11, 0.05, Vector3(1.62, F + 0.81, 2.92), "steel", Vector3.ZERO, 18)
	Decor.box(p, Vector3(0.20, 0.03, 0.27), Vector3(1.92, F + 0.80, 3.18), "dark", Vector3(0, 16, 0))
	Decor.pic(p, "menu", Vector3(1.25, F + 1.62, 1.43), 0.40, "z+", "pic", 0, 0, "dark")
	c._add_solid_box(1, 1.02, 2.35, 1.52, 4.34)

static func _stores(c: SnowCruiser, p: Node3D) -> void:
	# Left: medicine, then food. Right: tools and spares, then ammunition and gear. Everything labelled.
	Decor.box(p, Vector3(0.54, 1.50, 0.98), Vector3(-1.98, F + 1.18, 5.14), "white")
	for k in [-0.245, 0.245]:
		Decor.box(p, Vector3(0.02, 1.42, 0.46), Vector3(-1.70, F + 1.18, 5.14 + k), "plate")
		Decor.box(p, Vector3(0.03, 0.18, 0.02), Vector3(-1.685, F + 1.18, 5.14 + k * 0.16), "steel")
	Decor.box(p, Vector3(0.012, 0.10, 0.34), Vector3(-1.684, F + 1.62, 5.14), "red")
	Decor.box(p, Vector3(0.012, 0.34, 0.10), Vector3(-1.684, F + 1.62, 5.14), "red")
	for h in range(3):
		for k in range(4):
			Decor.box(p, Vector3(0.10, 0.12, 0.09), Vector3(-1.76, F + 0.74 + h * 0.34, 4.80 + k * 0.22), ["red", "white", "olive", "navy"][(h + k) % 4])
	_label(c, "ยาและปฐมพยาบาล", Vector3(-1.68, F + 2.04, 5.14), 90.0, 0.0038)
	_rack(p, -1.96, 5.74, 6.78, [0.46, 0.98, 1.50, 2.02])
	for i in range(8):
		var h: float = [0.48, 1.00, 1.52, 2.04][i / 2]
		_case(p, Vector3(-1.96, F + h + 0.18, 6.00 + (i % 2) * 0.52), Vector3(0.46, 0.32, 0.44), ["tan", "cream", "olive", "tan", "cream", "orange", "pack", "tan"][i], "x+", "label")
	_label(c, "เสบียงอาหาร", Vector3(-1.66, F + 2.52, 6.26), 90.0, 0.0042)
	c._add_solid_box(1, -2.35, -1.64, 4.60, 6.84)
	# bench with a vice, drawers of spares and a tool board
	Decor.box(p, Vector3(0.66, 0.05, 1.10), Vector3(1.95, F + 0.93, 5.16), "birch")
	Decor.box(p, Vector3(0.58, 0.48, 1.06), Vector3(1.97, F + 0.68, 5.16), "red")
	for i in range(3):
		Decor.box(p, Vector3(0.02, 0.13, 1.00), Vector3(1.675, F + 0.52 + i * 0.155, 5.16), "satin")
		Decor.box(p, Vector3(0.03, 0.02, 0.60), Vector3(1.66, F + 0.55 + i * 0.155, 5.16), "steel")
	Decor.box(p, Vector3(0.20, 0.15, 0.18), Vector3(1.84, F + 1.03, 4.82), "olive")
	Decor.box(p, Vector3(0.03, 0.95, 1.06), Vector3(2.225, F + 1.50, 5.16), "satin")
	for i in range(7):
		var z := 4.74 + i * 0.14
		Decor.cyl(p, 0.013, 0.30, Vector3(2.19, F + 1.52, z), "steel", Vector3.ZERO, 6)
		if i % 2:
			Decor.cyl(p, 0.024, 0.13, Vector3(2.19, F + 1.72, z), "red", Vector3.ZERO, 8)
		else:
			Decor.cyl(p, 0.040, 0.03, Vector3(2.19, F + 1.68, z), "steel", Vector3(0, 0, 90), 8)
	for i in range(3):
		_case(p, Vector3(2.02, F + 2.18, 4.80 + i * 0.36), Vector3(0.38, 0.24, 0.32), "red", "x-")
	Decor.box(p, Vector3(0.44, 0.03, 1.10), Vector3(2.02, F + 2.04, 5.16), "steel")
	_label(c, "อะไหล่และเครื่องมือ", Vector3(1.98, F + 1.98, 5.16), -90.0, 0.0036)
	_rack(p, 1.96, 5.80, 6.78, [0.46, 0.98, 1.50, 2.02])
	for i in range(6):
		var h: float = [0.48, 1.00, 1.52][i / 2]
		_case(p, Vector3(1.96, F + h + 0.16, 6.04 + (i % 2) * 0.50), Vector3(0.44, 0.28, 0.42), ["pack", "olive", "orange", "pack", "olive", "yellow"][i], "x-", "label")
	Decor.cyl(p, 0.15, 0.80, Vector3(1.94, F + 2.20, 6.28), "orange", Vector3(90, 0, 0), 18) # a rolled tent
	for z in [6.05, 6.52]:
		Decor.cyl(p, 0.156, 0.03, Vector3(1.94, F + 2.20, z), "dark", Vector3(90, 0, 0), 18)
	_label(c, "อุปกรณ์  •  ยางอะไหล่บนหลังคา", Vector3(1.66, F + 2.52, 6.28), -90.0, 0.0034)
	c._add_solid_box(1, 1.62, 2.35, 4.60, 6.84)
	# fuel cans lashed to the partition
	for x in [-1.18, 1.18]:
		Decor.tossed(p, "metal_jerrycan", Vector3(x, F + 0.01, 6.70), Vector3(0, 90, 0), 1.0)
	Decor.box(p, Vector3(0.40, 0.04, 0.02), Vector3(-1.18, F + 0.30, 6.52), "orange")
	Decor.box(p, Vector3(0.40, 0.04, 0.02), Vector3(1.18, F + 0.30, 6.52), "orange")

static func _bunks(c: SnowCruiser, p: Node3D) -> void:
	# Three bunks one above the other, three lockers opposite
	for z in [7.12, 9.52]:
		for x in [-2.20, -1.10]:
			Decor.box(p, Vector3(0.06, 2.72, 0.06), Vector3(x, F + 1.36, z), "dark")
	for i in range(3):
		var y: float = F + [0.46, 1.30, 2.10][i]
		Decor.box(p, Vector3(1.16, 0.05, 2.42), Vector3(-1.65, y - 0.10, 8.32), "dark")
		Decor.box(p, Vector3(1.06, 0.14, 2.32), Vector3(-1.65, y, 8.32), "grey")
		Decor.box(p, Vector3(1.10, 0.07, 1.45), Vector3(-1.65, y + 0.08, 8.74), ["olive", "rug2", "tan"][i])
		Decor.box(p, Vector3(1.11, 0.075, 0.26), Vector3(-1.65, y + 0.085, 8.02), "cream")
		Decor.ball(p, Vector3(0.60, 0.17, 0.38), Vector3(-1.65, y + 0.14, 7.40), "white")
		Decor.box(p, Vector3(0.03, 0.12, 1.30), Vector3(-1.09, y + 0.12, 8.72), "orange") # so nobody rolls out on a slope
		Decor.cyl(p, 0.035, 0.09, Vector3(-2.18, y + 0.42, 7.22), "lens", Vector3.ZERO, 12, 0.024)
		_label(c, str(i + 1), Vector3(-1.065, y + 0.0, 7.30), 90.0, 0.0060)
	for z in [7.62, 7.98]:
		Decor.cyl(p, 0.018, 2.05, Vector3(-1.04, F + 1.10, z), "steel", Vector3.ZERO, 8)
	for k in range(7):
		Decor.cyl(p, 0.015, 0.36, Vector3(-1.04, F + 0.26 + k * 0.28, 7.80), "steel", Vector3(90, 0, 0), 8)
	c._add_solid_box(1, -2.35, -1.02, 7.06, 9.60)
	for i in range(3):
		var z := 7.38 + i * 0.56
		Decor.box(p, Vector3(0.58, 1.96, 0.54), Vector3(1.97, F + 0.98, z), "olive")
		Decor.box(p, Vector3(0.02, 1.88, 0.49), Vector3(1.675, F + 0.98, z), "satin")
		Decor.box(p, Vector3(0.03, 0.14, 0.03), Vector3(1.66, F + 1.00, z + 0.17), "steel")
		for k in range(4):
			Decor.box(p, Vector3(0.012, 0.012, 0.26), Vector3(1.662, F + 1.66 + k * 0.045, z), "dark")
		_label(c, ["คนขับ", "ควบคุม", "ภารกิจ"][i], Vector3(1.655, F + 1.46, z), -90.0, 0.0030)
		Decor._put(p, Scenery.slab(Vector3(0.50, 0.28, 0.44)), Vector3(1.97, F + 2.11, z), Decor.mat(["pack", "tan", "pack"][i]))
	Decor.box(p, Vector3(0.56, 0.05, 0.62), Vector3(1.96, F + 0.78, 9.22), "birch")
	Decor.box(p, Vector3(0.50, 0.40, 0.56), Vector3(1.98, F + 0.60, 9.22), "satin")
	Decor.pic(p, "photo2", Vector3(2.235, F + 1.42, 9.20), 0.52, "x-", "pic", 0, 0, "dark")
	Decor.cyl(p, 0.036, 0.09, Vector3(1.86, F + 0.85, 9.05), "steel", Vector3.ZERO, 12)
	Decor.pic(p, "safety", Vector3(0.55, F + 1.55, 9.585), 0.50, "z-", "pic", 0, 0, "dark")
	Decor.box(p, Vector3(1.1, 0.012, 2.1), Vector3(0.25, F + 0.012, 8.2), "rug2")
	c._add_solid_box(1, 1.62, 2.35, 7.06, 9.60)
