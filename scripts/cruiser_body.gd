class_name CruiserBody
extends RefCounted
## The expedition truck: an eight-wheeled cab-over chassis carrying a two-storey living box.
## exterior() is all the title screen needs; rooms() furnishes the inside once the second download is in.
## Rooms, doors and stations stay where SnowCruiser's walking and crew code expects them.

const WINDOWS := [ # deck, z from, z to, y from, y to; on both sides
	[1, 2.00, 2.70, 2.34, 2.90], [1, 2.86, 3.56, 2.34, 2.90], [1, 5.10, 5.95, 2.34, 2.90],
	[2, -3.20, -2.45, 4.92, 5.62], [2, -1.95, -1.20, 4.92, 5.62], [2, 5.60, 6.30, 4.92, 5.62], [2, 6.50, 7.20, 4.92, 5.62],
]
const CAB_WINDOWS := [[2, -7.02, -5.92, 4.74, 5.88], [2, -5.62, -4.55, 4.74, 5.88]]
const AXLES := [-6.25, -3.75, 4.90, 7.40]
const WHEEL_R := 1.16

# ------------------------------------------------------------------ parts
static func _mi(p: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot
	p.add_child(m)
	return m

## A long side wall with holes for the windows. x is the middle of the wall.
static func _side(c: SnowCruiser, p: Node3D, x: float, thick: float, y0: float, y1: float, z0: float, z1: float, holes: Array, mat: Material) -> void:
	var hs := holes.filter(func(h): return h[1] >= z0 and h[2] <= z1)
	if hs.is_empty():
		c._add_box(p, Vector3(thick, y1 - y0, z1 - z0), Vector3(x, (y0 + y1) * 0.5, (z0 + z1) * 0.5), mat)
		return
	var a: float = hs[0][3]
	var b: float = hs[0][4]
	c._add_box(p, Vector3(thick, a - y0, z1 - z0), Vector3(x, (y0 + a) * 0.5, (z0 + z1) * 0.5), mat)
	c._add_box(p, Vector3(thick, y1 - b, z1 - z0), Vector3(x, (y1 + b) * 0.5, (z0 + z1) * 0.5), mat)
	var z := z0
	for h in hs + [[0, z1, z1]]:
		if h[1] - z > 0.01:
			c._add_box(p, Vector3(thick, b - a, h[1] - z), Vector3(x, (a + b) * 0.5, (z + h[1]) * 0.5), mat)
		z = h[2]

## Sweeps a (z, y) outline across the width of the cab; the corners curve back.
static func _nose(profile: PackedVector2Array, half: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs := [-1.0, -0.975, -0.90, -0.78, -0.4, 0.4, 0.78, 0.90, 0.975, 1.0]
	var back := [0.50, 0.24, 0.07, 0.0, -0.04, -0.04, 0.0, 0.07, 0.24, 0.50]
	for j in range(profile.size() - 1):
		st.set_smooth_group(j)
		for i in range(xs.size() - 1):
			var q: Array[Vector3] = []
			for k: Array in [[i, j], [i + 1, j], [i, j + 1], [i + 1, j + 1]]:
				q.append(Vector3(xs[k[0]] * half, profile[k[1]].y, profile[k[1]].x + back[k[0]]))
			for v in [0, 2, 1, 1, 2, 3]:
				st.add_vertex(q[v])
	st.generate_normals()
	return st.commit()

static func _lathe(profile: PackedVector2Array, sides: int) -> ArrayMesh:
	# (x along the axle, radius)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(profile.size() - 1):
		st.set_smooth_group(j)
		for i in range(sides):
			var q: Array[Vector3] = []
			for k: Array in [[i, j], [i + 1, j], [i, j + 1], [i + 1, j + 1]]:
				var a: float = TAU * float(k[0]) / sides
				q.append(Vector3(profile[k[1]].x, cos(a) * profile[k[1]].y, sin(a) * profile[k[1]].y))
			for v in [0, 2, 1, 1, 2, 3]:
				st.add_vertex(q[v])
	st.generate_normals()
	return st.commit()

## A mudguard: a rounded lip swept over the wheel. `s`: which side of the vehicle.
static func _arch(s: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := WHEEL_R + 0.24
	var pr := [Vector2(0.0, 0.0), Vector2(0.36, 0.0), Vector2(0.42, -0.05), Vector2(0.44, -0.03), Vector2(0.44, 0.05), Vector2(0.40, 0.09), Vector2(0.0, 0.10)] # outwards, up
	var steps := 26
	for j in range(pr.size() - 1):
		st.set_smooth_group(j)
		for i in range(steps):
			var q: Array[Vector3] = []
			for k: Array in [[i, j], [i + 1, j], [i, j + 1], [i + 1, j + 1]]:
				var a := deg_to_rad(-12.0 + 204.0 * float(k[0]) / steps)
				var o: Vector2 = pr[k[1]]
				q.append(Vector3(s * o.x, sin(a) * (r + o.y), cos(a) * (r + o.y)))
			for v in ([0, 1, 2, 1, 3, 2] if s < 0.0 else [0, 2, 1, 1, 2, 3]):
				st.add_vertex(q[v])
	st.generate_normals()
	return st.commit()

static var _wheel: Dictionary = {} # by kind of vehicle

## One all-terrain wheel, axle along x, the same from both sides.
static func wheel_mesh(c: SnowCruiser) -> ArrayMesh:
	if _wheel.has(c.kind):
		return _wheel[c.kind]
	var ring := c._mat_accent if c.kind == "polar" else c._mat_rim
	var dish := c._mat_dish if c.kind == "polar" else c._mat_dark_metal
	var made: ArrayMesh
	var root := Node3D.new()
	var r := WHEEL_R
	var w := 0.33
	_mi(root, _lathe(PackedVector2Array([Vector2(-w * 0.80, r * 0.60), Vector2(-w, r * 0.72), Vector2(-w, r * 0.90), Vector2(-w * 0.78, r * 0.965), Vector2(w * 0.78, r * 0.965), Vector2(w, r * 0.90), Vector2(w, r * 0.72), Vector2(w * 0.80, r * 0.60)]), 36), c._mat_rubber)
	for i in range(22): # chunky lugs, alternating left and right
		var a := TAU * i / 22.0
		for s: float in [-1.0, 1.0]:
			var b := a + (0.0 if s > 0.0 else TAU / 44.0)
			var lug := c._add_box(root, Vector3(w * 0.88, 0.085, 0.17), Vector3.ZERO, c._mat_rubber)
			lug.transform = Transform3D(Basis(Vector3.RIGHT, b) * Basis(Vector3.UP, s * 0.28), Vector3(s * w * 0.50, cos(b) * r * 0.968, sin(b) * r * 0.968))
			var side := c._add_box(root, Vector3(0.05, 0.16, 0.13), Vector3.ZERO, c._mat_rubber)
			side.transform = Transform3D(Basis(Vector3.RIGHT, b), Vector3(s * w * 0.98, cos(b) * r * 0.885, sin(b) * r * 0.885))
	_mi(root, _lathe(PackedVector2Array([Vector2(-w * 0.80, r * 0.535), Vector2(-w * 0.94, r * 0.575), Vector2(-w * 0.86, r * 0.62)]), 36), ring)
	_mi(root, _lathe(PackedVector2Array([Vector2(w * 0.86, r * 0.62), Vector2(w * 0.94, r * 0.575), Vector2(w * 0.80, r * 0.535)]), 36), ring)
	_mi(root, _lathe(PackedVector2Array([Vector2(-w * 0.70, 0.0), Vector2(-w * 0.70, r * 0.16), Vector2(-w * 0.40, r * 0.22), Vector2(-w * 0.34, r * 0.46), Vector2(-w * 0.82, r * 0.54)]), 24), dish)
	_mi(root, _lathe(PackedVector2Array([Vector2(w * 0.82, r * 0.54), Vector2(w * 0.34, r * 0.46), Vector2(w * 0.40, r * 0.22), Vector2(w * 0.70, r * 0.16), Vector2(w * 0.70, 0.0)]), 24), dish)
	c._add_cyl(root, r * 0.15, w * 1.52, Vector3.ZERO, c._mat_rim, Vector3(0, 0, 90))
	for i in range(10):
		var a := TAU * i / 10.0
		c._add_cyl(root, 0.028, w * 0.92, Vector3(0, cos(a) * r * 0.29, sin(a) * r * 0.29), c._mat_rim, Vector3(0, 0, 90))
	Scenery.merge_below(root)
	for m in root.find_children("*", "MeshInstance3D", true, false):
		made = m.mesh
		break
	if made.get_surface_count() < 2: # merge_below made one mesh per material
		var all := ArrayMesh.new()
		for m in root.find_children("*", "MeshInstance3D", true, false):
			for s in range(m.mesh.get_surface_count()):
				all.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.mesh.surface_get_arrays(s))
				all.surface_set_material(all.get_surface_count() - 1, m.material_override if m.material_override else m.mesh.surface_get_material(s))
		made = all
	root.free()
	_wheel[c.kind] = made
	return made

# ------------------------------------------------------------------ outside
static func exterior(c: SnowCruiser) -> void:
	var p := Node3D.new()
	p.name = "Outside"
	c.body.add_child(p)
	var paint := c._mat_hull
	var dark := c._mat_dark_metal
	var black := c._mat_rubber
	var trim := c._mat_trim

	# ---- chassis: rails, axles, tanks and lockers between the wheels
	c._add_box(p, Vector3(4.9, 0.26, 16.2), Vector3(0, 1.11, 1.75), dark)
	for s: float in [-1.0, 1.0]:
		c._add_box(p, Vector3(0.22, 0.34, 17.6), Vector3(s * 0.75, 0.86, 0.6), black)
		c._add_box(p, Vector3(0.75, 0.78, 4.4), Vector3(s * 2.12, 0.80, 1.55 if s < 0.0 else 2.75), dark)
		for i in range(3 if s < 0.0 else 2):
			c._add_box(p, Vector3(0.03, 0.62, 1.18), Vector3(s * 2.51, 0.80, 0.20 + i * 1.32 + (0.0 if s < 0.0 else 1.9)), trim)
			c._add_box(p, Vector3(0.03, 0.05, 0.20), Vector3(s * 2.54, 0.96, 0.20 + i * 1.32 + (0.0 if s < 0.0 else 1.9)), c._mat_rim)
		c._add_cyl(p, 0.36, 1.5, Vector3(s * 2.08, 0.82, -1.70), c._mat_rim, Vector3(90, 0, 0)) # fuel tank
		for z in [-2.15, -1.25]:
			c._add_cyl(p, 0.375, 0.07, Vector3(s * 2.08, 0.82, z), black, Vector3(90, 0, 0))
	for z: float in AXLES:
		c._add_cyl(p, 0.13, 4.6, Vector3(0, WHEEL_R, z), black, Vector3(0, 0, 90))
		c._add_cyl(p, 0.30, 0.5, Vector3(0.1, WHEEL_R - 0.05, z), black, Vector3(90, 0, 0))
		for s: float in [-1.0, 1.0]:
			for i in range(3): # leaf springs
				c._add_box(p, Vector3(0.12, 0.05, 1.7 - i * 0.4), Vector3(s * 1.15, 0.80 + i * 0.07, z), black)

	# ---- living box
	for s: float in [-1.0, 1.0]:
		if s < 0.0:
			_side(c, p, s * 2.56, 0.12, 1.22, 3.86, -4.05, 9.90, WINDOWS.filter(func(w): return w[0] == 1), paint)
		else: # the boarding door is on this side
			_side(c, p, s * 2.56, 0.12, 1.22, 3.86, -4.05, -0.72, [], paint)
			_side(c, p, s * 2.56, 0.12, 1.22, 3.86, 0.92, 9.90, WINDOWS.filter(func(w): return w[0] == 1), paint)
			c._add_box(p, Vector3(0.12, 0.54, 1.64), Vector3(2.56, 3.59, 0.10), paint)
		_side(c, p, s * 2.64, 0.12, 3.92, 6.40, -4.05, 9.90, WINDOWS.filter(func(w): return w[0] == 2), paint)
		c._add_box(p, Vector3(0.20, 0.07, 13.95), Vector3(s * 2.62, 3.89, 2.925), black) # shadow line between the storeys
		c._add_box(p, Vector3(0.05, 0.10, 13.95), Vector3(s * 2.63, 1.27, 2.925), black)
		c._add_box(p, Vector3(0.012, 0.045, 13.95), Vector3(s * 2.706, 6.12, 2.925), c._mat_accent)
		for z in [-4.0, 9.86]: # corner profiles
			c._add_box(p, Vector3(0.14, 2.62, 0.14), Vector3(s * 2.58, 2.54, z), trim)
			c._add_box(p, Vector3(0.14, 2.50, 0.14), Vector3(s * 2.66, 5.15, z), trim)
		for w in WINDOWS:
			_window(c, p, s, w, 2.62 if w[0] == 1 else 2.70)
		# seams, vents, latches and small hatches
		for z in [1.45, 4.35, 7.10]:
			if s < 0.0 or z > 1.0:
				c._add_box(p, Vector3(0.012, 2.55, 0.02), Vector3(s * 2.623, 2.55, z), black)
			c._add_box(p, Vector3(0.012, 2.40, 0.02), Vector3(s * 2.703, 5.16, z), black)
		for h in [[-2.9, 2.0, 0.9, 0.55], [7.95, 2.0, 1.3, 0.8]]:
			c._add_box(p, Vector3(0.025, h[3], h[2]), Vector3(s * 2.628, h[1], h[0]), trim)
			for k in [-0.3, 0.3]:
				c._add_box(p, Vector3(0.05, 0.11, 0.07), Vector3(s * 2.645, h[1] + h[3] * 0.36, h[0] + k * h[2]), c._mat_rim)
		for i in range(6):
			c._add_box(p, Vector3(0.03, 0.035, 0.95), Vector3(s * 2.71, 4.55 + i * 0.09, 3.05), black)
		c._add_box(p, Vector3(0.24, 0.22, 4.6), Vector3(s * 2.74, 3.55, 6.25), c._mat_rim) # rolled awning
		c._add_box(p, Vector3(0.26, 0.05, 4.62), Vector3(s * 2.75, 3.45, 6.25), black)
		c._add_box(p, Vector3(0.14, 0.07, 0.46), Vector3(s * 2.70, 3.42, 1.35), black) # porch light
		c._add_box(p, Vector3(0.10, 0.04, 0.40), Vector3(s * 2.72, 3.375, 1.35), c._mat_dash_glow)
	c._add_box(p, Vector3(5.24, 5.18, 0.12), Vector3(0, 3.81, 9.84), paint) # back
	c._add_box(p, Vector3(5.62, 0.16, 14.45), Vector3(0, 6.48, 2.95), trim)
	c._add_box(p, Vector3(5.50, 0.10, 14.30), Vector3(0, 6.60, 2.95), paint)

	# ---- boarding door and steps
	c._add_box(p, Vector3(0.06, 2.24, 0.09), Vector3(2.64, 2.30, -0.76), black)
	c._add_box(p, Vector3(0.06, 2.24, 0.09), Vector3(2.64, 2.30, 0.96), black)
	c._add_box(p, Vector3(0.06, 0.09, 1.80), Vector3(2.64, 3.40, 0.10), black)
	for st in [[2.86, 0.86], [3.14, 0.46]]:
		c._add_box(p, Vector3(0.42, 0.06, 1.45), Vector3(st[0], st[1], 0.10), dark)
		c._add_box(p, Vector3(0.04, 0.05, 1.45), Vector3(st[0] + 0.20, st[1] + 0.02, 0.10), c._mat_accent)
	for z in [-0.60, 0.80]:
		c._add_box(p, Vector3(0.75, 0.05, 0.05), Vector3(2.98, 0.64, z), black, Vector3(0, 0, -52))
	c._add_cyl(p, 0.022, 1.3, Vector3(2.76, 2.2, 1.12), c._mat_rim)
	# door buttons beside the opening
	c._add_box(p, Vector3(0.05, 0.34, 0.22), Vector3(2.645, 1.62, 1.62), black)
	c._add_box(p, Vector3(0.05, 0.28, 0.16), Vector3(2.66, 1.62, 1.62), c._mat_rim)
	c._add_cyl(p, 0.042, 0.04, Vector3(2.69, 1.68, 1.62), c._mat_accent, Vector3(0, 0, 90))
	c._add_cyl(p, 0.042, 0.04, Vector3(2.69, 1.56, 1.62), c._mat_tail_light, Vector3(0, 0, 90))
	c.door_pivot = Node3D.new()
	c.door_pivot.position = Vector3(2.55, 0.0, -0.70)
	c.body.add_child(c.door_pivot)
	c._add_box(c.door_pivot, Vector3(0.12, 2.10, 1.60), Vector3(0, 2.30, 0.80), paint)
	c._add_box(c.door_pivot, Vector3(0.15, 0.62, 0.52), Vector3(0, 2.80, 0.86), black)
	c._add_box(c.door_pivot, Vector3(0.16, 0.50, 0.40), Vector3(0, 2.80, 0.86), c._mat_glass_ext)
	Station.window(null, Vector3(-0.0815, 2.80, 0.86), Vector3(-1, 0, 0), 0.40, 0.50, false, c.door_pivot) # the view from inside
	c._add_box(c.door_pivot, Vector3(0.17, 0.05, 1.44), Vector3(0, 1.87, 0.80), c._mat_accent)
	c._add_box(c.door_pivot, Vector3(0.22, 0.20, 0.09), Vector3(0, 2.33, 1.44), c._mat_rim)
	Scenery.merge_below(c.door_pivot)

	# ---- cab
	for s: float in [-1.0, 1.0]:
		_side(c, p, s * 2.44, 0.10, 1.62, 6.26, -7.12, -4.05, CAB_WINDOWS, paint)
		_window(c, p, s, CAB_WINDOWS[0], 2.49)
		_window(c, p, s, CAB_WINDOWS[1], 2.49)
		c._add_box(p, Vector3(0.10, 2.85, 0.52), Vector3(s * 2.44, 3.05, -7.34), paint)
		c._add_box(p, Vector3(0.10, 2.80, 0.60), Vector3(s * 2.42, 3.00, -7.86), paint)
		c._add_box(p, Vector3(0.12, 1.98, 0.20), Vector3(s * 2.42, 5.33, -7.28), paint, Vector3(-14.5, 0, 0)) # windscreen pillar
		for z in [-7.10, -5.77, -4.42]:
			c._add_box(p, Vector3(0.012, 3.0, 0.02), Vector3(s * 2.495, 3.2, z), black)
		for z in [-6.10, -4.72]:
			c._add_box(p, Vector3(0.05, 0.07, 0.30), Vector3(s * 2.51, 4.42, z), black)
		c._add_box(p, Vector3(0.05, 0.34, 0.62), Vector3(s * 2.50, 3.95, -5.05), black) # air intake
		c._add_box(p, Vector3(0.10, 0.62, 0.30), Vector3(s * 2.92, 5.30, -7.36), black) # mirrors
		c._add_box(p, Vector3(0.08, 0.30, 0.26), Vector3(s * 2.90, 4.78, -7.36), black)
		c._add_box(p, Vector3(0.45, 0.05, 0.06), Vector3(s * 2.68, 5.62, -7.32), black)
		c._add_box(p, Vector3(0.45, 0.05, 0.06), Vector3(s * 2.68, 4.70, -7.32), black)
		# side steps below the cab door
		c._add_box(p, Vector3(0.34, 0.06, 0.62), Vector3(s * 2.62, 2.62, -5.0), dark)
	c._add_box(p, Vector3(4.86, 0.14, 3.2), Vector3(0, 6.30, -5.62), paint)
	c._add_box(p, Vector3(4.9, 0.10, 0.9), Vector3(0, 6.40, -4.45), paint, Vector3(9, 0, 0))
	_mi(p, _nose(PackedVector2Array([Vector2(-7.98, 4.40), Vector2(-8.20, 4.30), Vector2(-8.46, 3.95), Vector2(-8.60, 3.1), Vector2(-8.62, 2.2), Vector2(-8.52, 1.62)]), 2.47), paint)
	_mi(p, _nose(PackedVector2Array([Vector2(-7.56, 6.40), Vector2(-7.90, 6.34), Vector2(-7.96, 6.20), Vector2(-7.60, 6.10)]), 2.50), black) # sun visor
	c._add_box(p, Vector3(4.3, 0.05, 0.42), Vector3(0, 4.39, -7.72), black) # cowl under the windscreen
	c._glass_parts.append(_mi(c.body, _nose(PackedVector2Array([Vector2(-7.56, 6.16), Vector2(-7.99, 4.41)]), 2.44), c._mat_glass))
	for x in [-0.9, 0.7]: # wipers
		c._add_box(p, Vector3(1.15, 0.03, 0.03), Vector3(x + 0.3, 4.60, -8.03), black, Vector3(0, 0, 9))
	# grille
	c._add_box(p, Vector3(3.10, 1.52, 0.06), Vector3(0, 3.18, -8.62), black)
	for i in range(3):
		c._add_box(p, Vector3(3.18 - i * 0.10, 0.10, 0.12), Vector3(0, 3.78 - i * 0.48, -8.68), trim, Vector3(-18, 0, 0))
		for k in range(13):
			c._add_box(p, Vector3(0.05, 0.26, 0.05), Vector3(-1.38 + k * 0.23, 3.55 - i * 0.48, -8.655), dark, Vector3(0, 0, 24 if (k + i) % 2 else -24))
	c._add_cyl(p, 0.27, 0.06, Vector3(0, 3.55, -8.74), c._mat_rim, Vector3(90, 0, 0)) # our own badge: a compass star
	c._add_cyl(p, 0.225, 0.07, Vector3(0, 3.55, -8.745), black, Vector3(90, 0, 0))
	for a in [0.0, 60.0, 120.0]:
		c._add_box(p, Vector3(0.05, 0.40, 0.03), Vector3(0, 3.55, -8.79), c._mat_accent, Vector3(0, 0, a))
	# bumper, lamps, winch
	_mi(p, _nose(PackedVector2Array([Vector2(-8.60, 2.34), Vector2(-8.92, 2.22), Vector2(-9.00, 1.70), Vector2(-8.86, 1.18), Vector2(-8.40, 1.02)]), 2.62), black)
	c._add_box(p, Vector3(2.9, 0.42, 0.05), Vector3(0, 1.12, -8.78), c._mat_rim, Vector3(-38, 0, 0))
	c._add_cyl(p, 0.13, 0.8, Vector3(0, 1.72, -9.02), c._mat_rim, Vector3(0, 0, 90))
	for s: float in [-1.0, 1.0]:
		c._add_box(p, Vector3(0.86, 0.42, 0.10), Vector3(s * 1.72, 1.86, -8.99), dark)
		c._add_box(p, Vector3(0.36, 0.28, 0.06), Vector3(s * 1.52, 1.88, -9.05), c._mat_lamp)
		c._add_box(p, Vector3(0.30, 0.28, 0.06), Vector3(s * 1.92, 1.88, -9.05), c._mat_lamp)
		for k in range(3):
			c._add_box(p, Vector3(0.90, 0.02, 0.02), Vector3(s * 1.72, 1.76 + k * 0.12, -9.10), black)
		c._add_box(p, Vector3(0.10, 0.10, 0.10), Vector3(s * 2.36, 1.88, -8.72), c._mat_yellow)
		c._add_box(p, Vector3(0.12, 0.26, 0.20), Vector3(s * 0.95, 1.30, -9.02), c._mat_accent) # tow hooks
	# roof bar with four spotlights
	c._add_cyl(p, 0.045, 4.2, Vector3(0, 6.80, -7.42), black, Vector3(0, 0, 90))
	for s: float in [-1.0, 1.0]:
		c._add_cyl(p, 0.045, 0.55, Vector3(s * 2.12, 6.58, -7.42), black, Vector3(0, 0, s * 8))
		c._add_cyl(p, 0.045, 3.3, Vector3(s * 2.18, 6.72, -5.80), black, Vector3(88, 0, 0))
	for x in [-1.35, -0.48, 0.48, 1.35]:
		c._add_cyl(p, 0.19, 0.16, Vector3(x, 6.99, -7.46), black, Vector3(90, 0, 0))
		c._add_cyl(p, 0.16, 0.05, Vector3(x, 6.99, -7.55), c._mat_lamp, Vector3(90, 0, 0))

	# ---- wheel arches
	for z: float in AXLES:
		for s: float in [-1.0, 1.0]:
			_mi(p, _lathe(PackedVector2Array([Vector2(0.0, WHEEL_R + 0.24), Vector2(0.001, 0.0)]), 28), c._mat_void, Vector3(s * 2.632, WHEEL_R + 0.06, z))
			_mi(p, _arch(s), black, Vector3(s * 2.58, WHEEL_R + 0.06, z))
			for a in [18.0, 54.0, 90.0, 126.0, 162.0]:
				var q := Vector3(s * 2.99, WHEEL_R + 0.06 + sin(deg_to_rad(a)) * (WHEEL_R + 0.275), z + cos(deg_to_rad(a)) * (WHEEL_R + 0.275))
				c._add_cyl(p, 0.018, 0.09, q, c._mat_rim, Vector3(0, 0, 90))
	for s: float in [-1.0, 1.0]:
		c._add_box(p, Vector3(0.70, 0.95, 0.04), Vector3(s * 2.70, 0.95, 8.86), black) # mud flaps

	# ---- back
	c._add_box(p, Vector3(2.5, 2.1, 0.05), Vector3(-0.75, 2.72, 9.92), black)
	c._add_box(p, Vector3(2.4, 2.0, 0.07), Vector3(-0.75, 2.72, 9.93), trim)
	c._add_box(p, Vector3(0.05, 1.9, 0.09), Vector3(-0.75, 2.72, 9.94), black)
	for x in [-1.72, 0.22]:
		for y in [2.1, 3.3]:
			c._add_box(p, Vector3(0.26, 0.09, 0.14), Vector3(x, y, 9.96), c._mat_rim)
	for x in [-0.88, -0.62]:
		c._add_box(p, Vector3(0.05, 0.46, 0.10), Vector3(x, 2.62, 10.0), c._mat_rim)
	for x in [1.35, 1.85]:
		c._add_cyl(p, 0.028, 5.2, Vector3(x, 4.05, 10.04), c._mat_rim)
	for i in range(15):
		c._add_cyl(p, 0.02, 0.5, Vector3(1.60, 1.60 + i * 0.34, 10.04), c._mat_rim, Vector3(0, 0, 90))
	c._add_box(p, Vector3(5.2, 0.30, 0.24), Vector3(0, 1.10, 9.96), black)
	for s: float in [-1.0, 1.0]:
		c._add_box(p, Vector3(0.30, 0.95, 0.06), Vector3(s * 2.36, 1.95, 9.93), black)
		c._add_box(p, Vector3(0.22, 0.42, 0.07), Vector3(s * 2.36, 2.14, 9.94), c._mat_tail_light)
		c._add_box(p, Vector3(0.22, 0.16, 0.07), Vector3(s * 2.36, 1.80, 9.94), c._mat_yellow)
		c._add_box(p, Vector3(0.22, 0.14, 0.07), Vector3(s * 2.36, 1.62, 9.94), c._mat_rim)
	c._add_box(p, Vector3(1.7, 0.62, 0.05), Vector3(-0.75, 5.25, 9.92), trim)
	for i in range(5):
		c._add_box(p, Vector3(1.5, 0.05, 0.06), Vector3(-0.75, 5.05 + i * 0.10, 9.94), black)

	# ---- roof: solar panels, heater units, satellite dome, aerials
	for i in range(4):
		c._add_box(p, Vector3(1.9, 0.05, 1.5), Vector3(-1.35, 6.73, -2.3 + i * 1.62), c._mat_solar)
		c._add_box(p, Vector3(1.96, 0.03, 1.56), Vector3(-1.35, 6.70, -2.3 + i * 1.62), c._mat_rim)
	for z in [-2.0, 1.4]:
		c._add_box(p, Vector3(1.1, 0.34, 1.5), Vector3(1.25, 6.80, z), c._mat_int_white)
		c._add_box(p, Vector3(1.0, 0.06, 1.3), Vector3(1.25, 6.99, z), black)
	var dome := SphereMesh.new()
	dome.radius = 0.62
	dome.height = 1.24
	dome.radial_segments = 20
	dome.rings = 8
	_mi(p, dome, c._mat_int_white, Vector3(1.2, 6.95, 4.6))
	c._add_cyl(p, 0.62, 0.30, Vector3(1.2, 6.78, 4.6), black)
	c._add_box(p, Vector3(3.6, 0.42, 2.2), Vector3(0.0, 6.84, 7.9), dark) # roof box
	for z in [7.2, 8.6]:
		c._add_box(p, Vector3(3.64, 0.46, 0.08), Vector3(0.0, 6.85, z), black)
	c._add_cyl(p, 0.03, 2.6, Vector3(-2.35, 7.8, -3.6), c._mat_rim)
	c._add_cyl(p, 0.03, 1.8, Vector3(2.35, 7.4, -3.6), c._mat_rim)
	c._add_cyl(p, 0.10, 1.7, Vector3(-2.25, 6.6, -4.25), c._mat_rim) # exhaust stack
	c._add_cyl(p, 0.17, 0.26, Vector3(0.0, 6.52, -5.6), c._mat_beacon)
	for z in [-3.2, 9.0]:
		var snow := Scenery.snow_blanket(Vector2(4.6, 1.2), 0.10, int(z + 20.0))
		_mi(p, snow, c._snow_mat(), Vector3(0, 6.66, z))
	# four cameras for the control room
	for d in c.plan["cams"]:
		var at: Vector3 = d["pos"]
		c._add_box(p, Vector3(0.20, 0.16, 0.20), at + Vector3(0, 0.10, 0), c._mat_int_white)
		c._add_cyl(p, 0.09, 0.10, at + Vector3(0, -0.02, 0), black)

	Scenery.merge_below(p)
	for s: float in [-1.0, 1.0]:
		var lb := Label3D.new()
		lb.text = "POLAR EXPLORER 8X8"
		lb.font = load("res://assets/fonts/ui_bold.ttf")
		lb.font_size = 64
		lb.pixel_size = 0.0068
		lb.outline_size = 0
		lb.modulate = Color(0.86, 0.88, 0.90)
		lb.double_sided = false
		lb.position = Vector3(s * 2.716, 4.36, 6.4)
		lb.rotation_degrees.y = 90.0 * s
		c.body.add_child(lb)
	c._glass_ready = false

static func _window(c: SnowCruiser, p: Node3D, s: float, w: Array, x: float) -> void:
	var y: float = (w[3] + w[4]) * 0.5
	var z: float = (w[1] + w[2]) * 0.5
	var h: float = w[4] - w[3]
	var l: float = w[2] - w[1]
	var depth := x - 2.24 # the sill reaches the lining inside
	for k: float in [-1.0, 1.0]:
		c._add_box(p, Vector3(depth, 0.05, l + 0.10), Vector3(s * (x - depth * 0.5 + 0.03), y + k * (h * 0.5 + 0.015), z), c._mat_rubber)
		c._add_box(p, Vector3(depth, h + 0.10, 0.05), Vector3(s * (x - depth * 0.5 + 0.03), y, z + k * (l * 0.5 + 0.015)), c._mat_rubber)
	c._glass_parts.append(c._add_box(c.body, Vector3(0.03, h, l), Vector3(s * (x - 0.03), y, z), c._mat_glass))

# ------------------------------------------------------------------ inside
static func rooms(c: SnowCruiser) -> void:
	var p := c._interior_root
	var d1 := SnowCruiser.DECK1_Y
	var d2 := SnowCruiser.DECK2_Y
	var wall := partition_material()
	var floor_m := _room(1, [Color(0.25, 0.27, 0.30), Color(0.20, 0.22, 0.25), Color.BLACK])
	var ceil_m := _room(2, [Color(0.88, 0.89, 0.89), Color.WHITE, Color.WHITE])
	# floors and ceilings
	c._add_box(p, Vector3(4.65, 0.06, 15.6), Vector3(0, 1.25, 1.85), floor_m)
	for f in [[4.85, 0.0, 5.25, -4.98], [2.92, 0.96, 3.40, -0.65], [4.85, 0.0, 7.40, 4.75]]:
		c._add_box(p, Vector3(f[0], 0.16, f[2]), Vector3(f[1], 3.77, f[3]), floor_m)
		c._add_box(p, Vector3(f[0], 0.02, f[2]), Vector3(f[1], 3.68, f[3]), ceil_m)
	c._add_box(p, Vector3(4.65, 0.02, 1.5), Vector3(0, 3.68, 9.0), ceil_m)
	c._add_box(p, Vector3(4.65, 0.05, 12.4), Vector3(0, 6.28, 2.1), ceil_m)
	c._add_box(p, Vector3(4.65, 0.05, 3.6), Vector3(0, 6.24, -5.8), ceil_m)
	for f in [[1, 9.6], [1, -5.95], [2, 8.24]]:
		c._add_box(p, Vector3(4.65, 2.44, 0.06), Vector3(0, (d1 if f[0] == 1 else d2) + 1.20, f[1]), wall)
	# side linings
	for s: float in [-1.0, 1.0]:
		var one := WINDOWS.filter(func(w): return w[0] == 1)
		if s < 0.0:
			_side(c, p, s * 2.28, 0.06, d1, 3.68, -5.95, 9.6, one, wall)
		else:
			_side(c, p, s * 2.28, 0.06, d1, 3.68, -5.95, -0.72, [], wall)
			_side(c, p, s * 2.28, 0.06, d1, 3.68, 0.92, 9.6, one, wall)
			c._add_box(p, Vector3(0.06, 0.34, 1.64), Vector3(2.28, 3.51, 0.10), wall)
			for z in [-0.74, 0.94]:
				c._add_box(p, Vector3(0.36, 2.40, 0.06), Vector3(2.40, 2.48, z), c._mat_door_frame)
			c._add_box(p, Vector3(0.36, 0.06, 1.70), Vector3(2.40, 3.36, 0.10), c._mat_door_frame)
		_side(c, p, s * 2.28, 0.06, d2, 6.28, -3.85, 8.24, WINDOWS.filter(func(w): return w[0] == 2), wall)
		_side(c, p, s * 2.28, 0.06, d2, 6.24, -7.10, -3.85, CAB_WINDOWS, c._mat_cab_trim)
		# cable duct and LED line along both ceilings
		for y in [3.60, 6.18]:
			c._add_box(p, Vector3(0.24, 0.11, 13.6 if y > 5.0 else 15.0), Vector3(s * 2.14, y, 2.1 if y > 5.0 else 1.85), c._mat_door_frame)
			c._add_box(p, Vector3(0.03, 0.03, 13.4 if y > 5.0 else 14.8), Vector3(s * 2.00, y - 0.045, 2.1 if y > 5.0 else 1.85), Decor.mat("lens"))

	_stairs(c, p)
	# doors: id, name, deck, z, sign towards +z, sign towards -z, x
	c._add_partition_with_door("d1_engine", "ประตูห้องเครื่องยนต์", 1, -2.38, "ห้องเครื่องยนต์", "โถงทางเข้า", 0.35)
	c._add_partition_with_door("d1_galley", "ประตูห้องครัว", 1, 1.25, "โถงทางเข้า", "ห้องครัว", 0.10)
	c._add_partition_with_door("d1_medbay", "ประตูห้องพยาบาล", 1, 4.10, "ห้องครัว", "ห้องพยาบาล", 0.0)
	c._add_partition_with_door("d1_cargo", "ประตูห้องเก็บเสบียง", 1, 6.85, "ห้องพยาบาล", "ห้องเก็บเสบียง", 0.0)
	c._add_partition_with_door("d2_cockpit", "ประตูห้องขับรถ", 2, -3.85, "ห้องขับรถ", "ห้องแผนที่", 0.0)
	c._add_partition_with_door("d2_lounge", "ประตูห้องควบคุม", 2, 1.25, "ห้องแผนที่", "ห้องควบคุม", 0.20)
	c._add_partition_with_door("d2_bunk", "ประตูห้องนอน", 2, 4.85, "ห้องควบคุม", "ห้องนอน", 0.0)

	_engine_room(c, p, d1)
	_hall(c, p, d1)
	_galley(c, p, d1)
	_medbay(c, p, d1)
	_hold(c, p, d1)
	c._build_cockpit(d2)
	c._add_solid_box(2, -2.35, 2.35, -7.60, -6.25)
	_chart_room(c, p, d2)
	_control_room(c, p, d2)
	_bunks(c, p, d2)

	_fittings(c, p)
	# ceiling lights
	for ld in [[3.64, -3.7, 1.0], [3.64, -0.2, 1.0], [3.64, 2.65, 1.0], [3.64, 5.45, 1.05], [3.64, 8.0, 0.9], [6.20, -5.0, 0.55], [6.22, -1.4, 1.0], [6.22, 3.0, 0.62], [6.22, 6.55, 0.85]]:
		c._add_box(p, Vector3(0.95, 0.03, 0.16), Vector3(0.30, ld[0], ld[1]), Decor.mat("white"))
		c._add_box(p, Vector3(0.88, 0.02, 0.10), Vector3(0.30, ld[0] - 0.012, ld[1]), Decor.mat("lens"))
		var l := OmniLight3D.new()
		l.position = Vector3(0.25, ld[0] - 0.35, ld[1])
		l.light_color = Color(1.0, 0.93, 0.84) if ld[1] != 5.45 else Color(0.90, 0.97, 1.0)
		l.light_energy = 2.1 * ld[2]
		l.omni_range = 5.4
		c._interior_root.add_child(l)
		c.cabin_lights.append(l)
	var dark: Array = []
	for b in c.interior_box_colliders:
		dark.append([Rect2(b["min_x"], b["min_z"], b["max_x"] - b["min_x"], b["max_z"] - b["min_z"]), (d1 if b["deck"] == 1 else d2) + 0.012, 0.42])
	Decor.contact_shadows(p, dark, Rect2(-2.24, -5.9, 4.48, 15.4))

static func _room(part: int, colours: Array) -> ShaderMaterial:
	return Decor.cabin_surface(part, Vector2(1.28, 3.85), 2.40, colours, false)

static var _wall_mat: ShaderMaterial

static func partition_material() -> ShaderMaterial:
	if _wall_mat == null:
		_wall_mat = _room(0, [Color(0.86, 0.87, 0.86), Color(0.36, 0.42, 0.47), Color(0.90, 0.42, 0.10)])
	return _wall_mat

static func _stairs(c: SnowCruiser, p: Node3D) -> void:
	var x0 := SnowCruiser.STAIR_X_MIN
	var x1 := SnowCruiser.STAIR_X_MAX
	var z0 := SnowCruiser.STAIR_Z_BOTTOM
	var z1 := SnowCruiser.STAIR_Z_TOP
	var d1 := SnowCruiser.DECK1_Y
	var d2 := SnowCruiser.DECK2_Y
	var x := (x0 + x1) * 0.5
	var mid := Vector3(x, (d1 + d2) * 0.5, (z0 + z1) * 0.5)
	var rise := d2 - d1
	var run := z0 - z1
	var length := sqrt(rise * rise + run * run)
	var rot := Vector3(rad_to_deg(atan2(rise, run)), 0, 0)
	for i in range(10):
		var t := (i + 0.5) / 10.0
		var at := Vector3(x, lerpf(d1, d2, t), lerpf(z0, z1, t))
		c._add_box(p, Vector3(x1 - x0, 0.05, 0.28), at - Vector3(0, 0.025, 0), Decor.mat("wood"))
		c._add_box(p, Vector3(x1 - x0, 0.055, 0.03), at + Vector3(0, -0.02, 0.14), Decor.mat("orange"))
	for sx: float in [x0 - 0.03, x1 + 0.03]:
		c._add_box(p, Vector3(0.05, 0.22, length), Vector3(sx, mid.y - 0.08, mid.z), Decor.mat("dark"), rot)
		c._add_cyl(p, 0.025, length, Vector3(sx, mid.y + 0.90, mid.z), Decor.mat("steel"), rot + Vector3(90, 0, 0))
		for t in [0.04, 0.35, 0.65, 0.96]:
			c._add_cyl(p, 0.016, 0.92, Vector3(sx, lerpf(d1, d2, t) + 0.45, lerpf(z0, z1, t)), Decor.mat("steel"))
	# rails around the opening upstairs, and a cupboard under the steps
	var rx := x1 + 0.09
	for y in [0.94, 0.50]:
		c._add_cyl(p, 0.025, 3.2, Vector3(rx, d2 + y, -0.55), Decor.mat("steel"), Vector3(90, 0, 0))
		c._add_cyl(p, 0.025, 1.78, Vector3(-1.38, d2 + y, 1.05), Decor.mat("steel"), Vector3(0, 0, 90))
		c._add_cyl(p, 0.025, 0.5, Vector3(-2.02, d2 + y, -2.30), Decor.mat("steel"), Vector3(0, 0, 90))
	for z in [-2.12, -1.10, 0.0, 1.05]:
		c._add_cyl(p, 0.022, 0.94, Vector3(rx, d2 + 0.47, z), Decor.mat("steel"))
	c._add_box(p, Vector3(1.10, 1.50, 0.90), Vector3(x, d1 + 0.75, -1.82), Decor.mat("white"))
	for k in [-0.27, 0.27]:
		c._add_box(p, Vector3(0.51, 1.40, 0.02), Vector3(x + k, d1 + 0.75, -1.36), Decor.mat("cream"))
		c._add_box(p, Vector3(0.02, 0.18, 0.03), Vector3(x + k * 0.25, d1 + 0.85, -1.34), Decor.mat("steel"))
	c._add_solid_box(1, -2.35, x1, -2.30, z0 - 0.25)
	c._add_solid_box(2, rx - 0.06, rx + 0.06, -2.00, 1.15)
	c._add_solid_box(2, -2.35, rx, 0.95, 1.20)
	c._add_solid_box(2, -2.35, x0 - 0.08, -2.34, 1.0)
	c._add_room_sign("ขึ้นชั้น 2", Vector3(x, d1 + 2.20, 1.08), 0.0, 0.0046)
	c._add_room_sign("ลงชั้น 1", Vector3(x, d2 + 2.12, -2.28), 180.0, 0.0046)

static func _cupboards(p: Node3D, at: Vector3, size: Vector3, n: int, face: float, id: String = "cream") -> void:
	# A row of cupboard doors along z, facing +x (face 1) or -x (face -1)
	Decor.box(p, size, at, "white")
	for i in range(n):
		var l := size.z / n
		var z := at.z - size.z * 0.5 + (i + 0.5) * l
		Decor.box(p, Vector3(0.02, size.y - 0.06, l - 0.03), Vector3(at.x + face * (size.x * 0.5 + 0.008), at.y, z), id)
		Decor.box(p, Vector3(0.03, 0.025, 0.14), Vector3(at.x + face * (size.x * 0.5 + 0.03), at.y + size.y * (0.5 if at.y < 2.0 or (at.y > 3.9 and at.y < 4.6) else -0.5) - signf(1.0 if at.y < 2.0 or (at.y > 3.9 and at.y < 4.6) else -1.0) * 0.10, z), "steel")

static func _engine_room(c: SnowCruiser, p: Node3D, y: float) -> void:
	# A straight-six diesel with covers off, a tool wall and a bench
	Decor.box(p, Vector3(1.16, 0.22, 2.75), Vector3(-1.55, y + 0.14, -4.15), "dark")
	Decor.box(p, Vector3(0.80, 0.55, 2.35), Vector3(-1.55, y + 0.52, -4.15), "steel")
	Decor.box(p, Vector3(0.52, 0.26, 2.25), Vector3(-1.55, y + 0.92, -4.15), "orange")
	for i in range(6):
		var z := -5.10 + i * 0.38
		Decor.cyl(p, 0.045, 0.10, Vector3(-1.55, y + 1.09, z), "dark")
		Decor.cyl(p, 0.05, 0.42, Vector3(-1.98, y + 0.95, z), "steel", Vector3(0, 0, 58))
		Decor.cyl(p, 0.012, 0.36, Vector3(-1.32, y + 1.00, z), "red", Vector3(0, 0, 60), 6)
	Decor.cyl(p, 0.10, 2.3, Vector3(-2.10, y + 0.86, -4.15), "clay", Vector3(90, 0, 0))
	Decor.cyl(p, 0.10, 1.45, Vector3(-2.10, y + 1.60, -5.20), "steel")
	Decor.cyl(p, 0.21, 0.24, Vector3(-1.95, y + 1.25, -3.35), "dark", Vector3(90, 0, 0)) # turbo
	Decor.cyl(p, 0.14, 0.28, Vector3(-1.95, y + 1.25, -3.15), "steel", Vector3(90, 0, 0))
	Decor.cyl(p, 0.30, 0.09, Vector3(-1.55, y + 0.55, -2.90), "dark", Vector3(90, 0, 0))
	Decor.cyl(p, 0.13, 0.10, Vector3(-1.25, y + 0.85, -2.90), "steel", Vector3(90, 0, 0))
	Decor.box(p, Vector3(1.7, 1.15, 0.12), Vector3(0.0, y + 1.45, -5.86), "dark")
	Decor.pic(p, "panel", Vector3(-0.42, y + 1.50, -5.80), 0.78, "z+")
	Decor.pic(p, "scr1", Vector3(0.42, y + 1.62, -5.80), 0.66, "z+", "glow")
	c._add_solid_box(1, -2.25, -0.85, -5.55, -2.75)
	Decor.box(p, Vector3(0.62, 0.05, 2.3), Vector3(1.94, y + 0.92, -4.30), "wood")
	_cupboards(p, Vector3(1.98, y + 0.45, -4.30), Vector3(0.54, 0.88, 2.24), 4, -1.0, "red")
	Decor.box(p, Vector3(0.02, 0.95, 2.2), Vector3(2.235, y + 1.55, -4.30), "dark") # tool board
	for i in range(9):
		var z := -5.25 + i * 0.235
		if i % 3 == 0:
			Decor.box(p, Vector3(0.03, 0.34, 0.05), Vector3(2.21, y + 1.55, z), "steel")
			Decor.box(p, Vector3(0.05, 0.07, 0.15), Vector3(2.21, y + 1.74, z), "dark")
		elif i % 3 == 1:
			Decor.cyl(p, 0.016, 0.38, Vector3(2.21, y + 1.55, z), "steel", Vector3.ZERO, 6)
			Decor.cyl(p, 0.045, 0.03, Vector3(2.21, y + 1.74, z), "steel", Vector3(0, 0, 90), 8)
		else:
			Decor.cyl(p, 0.010, 0.24, Vector3(2.21, y + 1.48, z), "steel", Vector3.ZERO, 6)
			Decor.cyl(p, 0.022, 0.13, Vector3(2.21, y + 1.66, z), "red", Vector3.ZERO, 8)
	Decor.box(p, Vector3(0.22, 0.16, 0.20), Vector3(1.86, y + 1.02, -3.45), "green") # vice
	Decor.tossed(p, "metal_jerrycan", Vector3(1.95, y + 0.95, -5.15), Vector3(0, 30, 0), 0.8)
	c._add_solid_box(1, 1.62, 2.30, -5.45, -3.10)
	Decor.pipes(p, Vector3(-1.9, y + 2.18, -5.8), Vector3(-1.9, y + 2.18, -2.5), 3)
	Decor.extinguisher(p, Vector3(1.35, y, -2.45), "z-")

static func _hall(c: SnowCruiser, p: Node3D, y: float) -> void:
	c.suits = Armor.rack(p, Vector3(0.98, y, 0.93), 0.49, 28.0)
	c._add_solid_box(1, 0.78, 2.35, 0.78, 1.30)
	c._add_room_sign("ชุดเกราะ", Vector3(1.47, y + 2.16, 1.18), 180.0)
	Decor.box(p, Vector3(1.5, 0.014, 1.5), Vector3(1.45, y + 0.012, 0.10), "dark") # mat
	Decor.pic(p, "exit", Vector3(2.245, y + 2.22, 0.10), 0.52, "x-", "glow")
	# gun cabinet with a rail of rifles
	Decor.box(p, Vector3(0.08, 1.35, 1.20), Vector3(2.20, y + 1.15, -1.50), "dark")
	for r in [0.52, 1.78]:
		Decor.box(p, Vector3(0.24, 0.05, 1.22), Vector3(2.10, y + r, -1.50), "steel")
	for i in range(3):
		var g := Weapons.make_model(["rifle", "shotgun", "carbine"][i])
		g.position = Vector3(2.08, y + 0.92, -1.84 + i * 0.34)
		g.rotation_degrees = Vector3(90, 0, 0)
		p.add_child(g)
	c._add_room_sign("ตู้ปืน", Vector3(2.22, y + 1.94, -1.50), -90.0)

static func _fittings(c: SnowCruiser, p: Node3D) -> void:
	# The small things that make a cabin: switches, sockets, vents, speakers, blinds, grab handles, lashing rails.
	for d in c.interior_doors:
		var y := SnowCruiser.DECK1_Y if d["deck"] == 1 else SnowCruiser.DECK2_Y
		var r: float = d["x_center"] + d["half_w"]
		for s: float in [-1.0, 1.0]:
			Decor.box(p, Vector3(0.09, 0.13, 0.018), Vector3(r + 0.30, y + 1.30, d["z"] + s * 0.068), "plate")
			Decor.box(p, Vector3(0.035, 0.055, 0.02), Vector3(r + 0.28, y + 1.30, d["z"] + s * 0.074), "white")
			Decor.box(p, Vector3(0.035, 0.055, 0.02), Vector3(r + 0.32, y + 1.30, d["z"] + s * 0.074), "white")
			Decor.box(p, Vector3(0.16, 0.09, 0.018), Vector3(r + 0.34, y + 0.32, d["z"] + s * 0.068), "dark")
			for k in [-0.035, 0.035]:
				Decor.cyl(p, 0.024, 0.02, Vector3(r + 0.34 + k, y + 0.32, d["z"] + s * 0.072), "trim", Vector3(90, 0, 0), 14)
	for v in [[1, -4.4], [1, 0.35], [1, 2.1], [1, 6.2], [2, -2.4], [2, 2.0], [2, 5.7]]: # fresh air and a loudspeaker
		var top: float = 3.665 if v[0] == 1 else 6.25
		Decor.cyl(p, 0.17, 0.02, Vector3(1.05, top, v[1]), "plate", Vector3.ZERO, 24)
		for k in range(3):
			Decor.cyl(p, 0.135 - k * 0.04, 0.018, Vector3(1.05, top - 0.012 - k * 0.006, v[1]), "dark" if k % 2 == 0 else "plate", Vector3.ZERO, 24)
		Decor.cyl(p, 0.055, 0.035, Vector3(-0.75, top - 0.01, float(v[1]) + 0.3), "white", Vector3.ZERO, 20)
		Decor.cyl(p, 0.010, 0.012, Vector3(-0.75, top - 0.032, float(v[1]) + 0.3), "red", Vector3.ZERO, 8)
	for w in WINDOWS: # a bright liner frame, and a blind rolled up above it
		var z: float = (w[1] + w[2]) * 0.5
		var l: float = w[2] - w[1]
		for s: float in [-1.0, 1.0]:
			for k: float in [-1.0, 1.0]:
				Decor.box(p, Vector3(0.035, 0.05, l + 0.17), Vector3(s * 2.24, (w[3] + w[4]) * 0.5 + k * ((w[4] - w[3]) * 0.5 + 0.045), z), "trim")
				Decor.box(p, Vector3(0.035, w[4] - w[3] + 0.06, 0.05), Vector3(s * 2.24, (w[3] + w[4]) * 0.5, z + k * (l * 0.5 + 0.045)), "trim")
			Decor.cyl(p, 0.034, l + 0.16, Vector3(s * 2.205, float(w[4]) + 0.085, z), "grey", Vector3(90, 0, 0), 14)
			Decor.box(p, Vector3(0.012, 0.09, l - 0.02), Vector3(s * 2.215, float(w[4]) + 0.02, z), "grey")
			Decor.cyl(p, 0.008, l, Vector3(s * 2.215, float(w[4]) - 0.03, z), "steel", Vector3(90, 0, 0), 8)
	# hall: door button, handrails and the instructions beside the opening
	var y1 := SnowCruiser.DECK1_Y
	Decor.box(p, Vector3(0.05, 0.36, 0.13), Vector3(2.215, y1 + 1.42, 1.075), "dark")
	Decor.cyl(p, 0.036, 0.05, Vector3(2.18, y1 + 1.50, 1.075), "green", Vector3(0, 0, 90), 18)
	Decor.cyl(p, 0.036, 0.05, Vector3(2.18, y1 + 1.36, 1.075), "red", Vector3(0, 0, 90), 18)
	for z in [-0.83, 1.00]:
		Decor.cyl(p, 0.017, 0.85, Vector3(2.14, y1 + 1.05 if z < 0.0 else y1 + 0.62, z), "orange", Vector3.ZERO, 12)
	# lashing rails in the hold, conduits in the engine room
	for s: float in [-1.0, 1.0]:
		for h in [0.45, 1.20]:
			Decor.box(p, Vector3(0.02, 0.05, 1.7), Vector3(s * 2.235, y1 + h, 7.9), "steel")
	for k in range(3):
		Decor.cyl(p, 0.018, 3.2, Vector3(2.20, y1 + 2.02 + k * 0.055, -4.2), ["orange", "dark", "steel"][k], Vector3(90, 0, 0), 10)
	# cab: overhead console, door cards, sun visors, floor mats, pedals, a flask
	var y2 := SnowCruiser.DECK2_Y
	Decor.box(p, Vector3(1.9, 0.13, 0.42), Vector3(0.5, y2 + 2.27, -6.72), "satin")
	Decor.pic(p, "panel", Vector3(0.05, y2 + 2.265, -6.505), 0.62, "z+", "pic", 0, 0.105)
	Decor.pic(p, "scr1", Vector3(0.95, y2 + 2.265, -6.505), 0.20, "z+", "glow", 0, 0.10)
	for x in [-0.95, 1.95]:
		Decor.box(p, Vector3(0.62, 0.22, 0.03), Vector3(x if x < 0.0 else 1.78, y2 + 2.16, -6.98), "grey", Vector3(-28, 0, 0))
	for s: float in [-1.0, 1.0]:
		Decor.box(p, Vector3(0.05, 0.62, 2.35), Vector3(s * 2.235, y2 + 0.50, -5.35), "hide")
		Decor.box(p, Vector3(0.12, 0.06, 1.10), Vector3(s * 2.17, y2 + 0.74, -5.55), "satin")
		Decor.box(p, Vector3(0.03, 0.05, 0.26), Vector3(s * 2.13, y2 + 0.62, -5.95), "chrome")
		Decor.box(p, Vector3(0.03, 0.025, 2.35), Vector3(s * 2.215, y2 + 0.83, -5.35), "orange")
		Decor.cyl(p, 0.10, 0.02, Vector3(s * 2.205, y2 + 0.36, -5.0), "dark", Vector3(0, 0, 90), 20)
		Decor.cyl(p, 0.016, 0.42, Vector3(s * 2.15, y2 + 1.45, -7.02), "orange", Vector3(-14, 0, 0), 12)
	for x in [0.0, 1.38]:
		Decor.box(p, Vector3(0.70, 0.014, 0.85), Vector3(x, y2 + 0.012, -6.25), "dark")
	for k in range(3):
		Decor.box(p, Vector3(0.085, 0.13, 0.025), Vector3(-0.17 + k * 0.17, y2 + 0.17, -6.93), "steel", Vector3(-32, 0, 0))
	for s: float in [-1.0, 1.0]: # air vents in the dash
		for k in range(4):
			Decor.box(p, Vector3(0.26, 0.012, 0.03), Vector3(s * 1.42, y2 + 0.50 + k * 0.034, -6.57 + k * 0.012), "satin", Vector3(-30, -s * 14.0, 0))
	Decor.cyl(p, 0.036, 0.22, Vector3(0.69, y2 + 0.70, -5.72), "steel", Vector3.ZERO, 16)
	Decor.cyl(p, 0.038, 0.05, Vector3(0.69, y2 + 0.83, -5.72), "red", Vector3.ZERO, 16)
	# outside, now that the pictures are here: flag, number plates, notices
	for s: float in [-1.0, 1.0]:
		var f := "x+" if s > 0.0 else "x-"
		Decor.pic(p, "flag", Vector3(s * 2.702, 5.86, -3.45), 0.42, f)
		Decor.pic(p, "label", Vector3(s * 2.640, 1.86, 7.95), 0.30, f)

static func _galley(c: SnowCruiser, p: Node3D, y: float) -> void:
	_cupboards(p, Vector3(-1.94, y + 0.45, 2.68), Vector3(0.62, 0.88, 2.55), 5, 1.0, "white")
	Decor.box(p, Vector3(0.68, 0.045, 2.58), Vector3(-1.92, y + 0.915, 2.68), "wood")
	_cupboards(p, Vector3(-2.06, y + 2.06, 2.68), Vector3(0.38, 0.52, 2.55), 5, 1.0, "wood")
	Decor.box(p, Vector3(0.03, 0.015, 2.4), Vector3(-1.90, y + 1.79, 2.68), "lens")
	Decor.box(p, Vector3(0.44, 0.02, 0.60), Vector3(-1.92, y + 0.945, 2.05), "steel") # sink
	Decor.box(p, Vector3(0.34, 0.01, 0.48), Vector3(-1.90, y + 0.957, 2.05), "dark")
	Decor.cyl(p, 0.014, 0.28, Vector3(-2.12, y + 1.08, 2.05), "steel", Vector3.ZERO, 8)
	Decor.cyl(p, 0.012, 0.18, Vector3(-2.04, y + 1.21, 2.05), "steel", Vector3(0, 0, 90), 8)
	Decor.box(p, Vector3(0.46, 0.012, 0.62), Vector3(-1.90, y + 0.945, 2.95), "dark") # hob
	for z in [2.80, 3.10]:
		Decor.cyl(p, 0.105, 0.006, Vector3(-1.90, y + 0.955, z), "red")
	Decor.cyl(p, 0.10, 0.15, Vector3(-1.90, y + 1.03, 2.80), "steel")
	Decor.cyl(p, 0.105, 0.02, Vector3(-1.90, y + 1.11, 2.80), "dark")
	Decor.box(p, Vector3(0.34, 0.27, 0.46), Vector3(-2.02, y + 1.08, 3.68), "dark")
	Decor.pic(p, "scr1", Vector3(-1.85, y + 1.08, 3.68), 0.28, "x+", "glow")
	c._add_solid_box(1, -2.35, -1.55, 1.40, 3.96)
	# dinette: two padded benches and a table
	for z in [1.72, 3.66]:
		Decor.box(p, Vector3(1.20, 0.42, 0.42), Vector3(1.62, y + 0.21, z), "wood")
		Decor.box(p, Vector3(1.20, 0.11, 0.44), Vector3(1.62, y + 0.47, z), "rug2")
		Decor.box(p, Vector3(1.20, 0.50, 0.10), Vector3(1.62, y + 0.80, z + (-0.20 if z < 2.0 else 0.20)), "rug2")
	Decor.box(p, Vector3(1.10, 0.05, 0.86), Vector3(1.66, y + 0.76, 2.69), "wood")
	Decor.cyl(p, 0.05, 0.74, Vector3(1.75, y + 0.38, 2.69), "steel")
	for d in [[1.35, 2.45, "white"], [1.55, 2.92, "clay"], [1.95, 2.60, "navy"]]:
		Decor.cyl(p, 0.038, 0.09, Vector3(d[0], y + 0.83, d[1]), d[2], Vector3.ZERO, 10)
	Decor.ball(p, Vector3(0.28, 0.10, 0.28), Vector3(1.72, y + 0.82, 2.72), "wood")
	for k in range(3):
		Decor.ball(p, Vector3(0.085, 0.085, 0.085), Vector3(1.72 + cos(k * 2.1) * 0.06, y + 0.87, 2.72 + sin(k * 2.1) * 0.06), ["red", "orange", "green"][k])
	Decor.pic(p, "photo2", Vector3(2.245, y + 1.95, 2.78), 0.62, "x-", "pic", 0, 0.01)
	Decor.pic(p, "menu", Vector3(1.45, y + 1.72, 4.02), 0.44, "z-", "pic", 0, 0, "wood")
	c._add_solid_box(1, 1.00, 2.35, 1.48, 3.92)

static func _medbay(c: SnowCruiser, p: Node3D, y: float) -> void:
	_cupboards(p, Vector3(-1.95, y + 0.45, 5.48), Vector3(0.60, 0.88, 2.30), 4, 1.0, "white")
	Decor.box(p, Vector3(0.66, 0.04, 2.34), Vector3(-1.93, y + 0.915, 5.48), "steel")
	_cupboards(p, Vector3(-2.08, y + 2.02, 5.48), Vector3(0.34, 0.50, 2.30), 4, 1.0, "ice")
	Decor.box(p, Vector3(0.03, 0.015, 2.2), Vector3(-1.93, y + 1.76, 5.48), "lens")
	for i in range(3):
		Decor.cyl(p, 0.055, 0.34, Vector3(-1.95, y + 1.12, 4.62 + i * 0.17), "ice")
		Decor.cyl(p, 0.065, 0.03, Vector3(-1.95, y + 1.30, 4.62 + i * 0.17), "dark")
	Decor.cyl(p, 0.09, 0.03, Vector3(-1.92, y + 0.95, 5.45), "dark") # microscope
	Decor.cyl(p, 0.022, 0.26, Vector3(-1.98, y + 1.08, 5.45), "white", Vector3(0, 0, 14))
	Decor.cyl(p, 0.030, 0.16, Vector3(-1.92, y + 1.20, 5.45), "dark", Vector3(0, 0, -28))
	Decor.desk_screen(p, "scr4", Vector3(-2.02, y + 0.94, 6.22), "x+")
	c._add_solid_box(1, -2.35, -1.58, 4.30, 6.66)
	# examination bed with a monitor and a drip
	Decor.box(p, Vector3(0.74, 0.52, 1.75), Vector3(1.86, y + 0.28, 5.62), "white")
	Decor.box(p, Vector3(0.76, 0.13, 1.85), Vector3(1.86, y + 0.62, 5.62), "cloth")
	Decor.ball(p, Vector3(0.52, 0.16, 0.34), Vector3(1.86, y + 0.74, 6.28), "white")
	Decor.box(p, Vector3(0.78, 0.03, 0.75), Vector3(1.86, y + 0.70, 5.15), "white")
	Decor.screen(p, "scr4", Vector3(2.20, y + 1.55, 4.55), 0.44, "x-")
	Decor.cyl(p, 0.012, 1.8, Vector3(1.34, y + 0.90, 6.58), "steel", Vector3.ZERO, 6)
	Decor.box(p, Vector3(0.12, 0.19, 0.05), Vector3(1.34, y + 1.70, 6.58), "ice")
	Decor.pic(p, "eye", Vector3(1.35, y + 1.60, 6.77), 0.40, "z-", "pic", 0, 0, "white")
	Decor.box(p, Vector3(0.34, 0.34, 0.03), Vector3(1.35, y + 1.62, 4.20), "white")
	Decor.box(p, Vector3(0.24, 0.075, 0.04), Vector3(1.35, y + 1.62, 4.205), "red")
	Decor.box(p, Vector3(0.075, 0.24, 0.04), Vector3(1.35, y + 1.62, 4.205), "red")
	c._add_solid_box(1, 1.40, 2.35, 4.55, 6.62)

static func _hold(c: SnowCruiser, p: Node3D, y: float) -> void:
	# Shelving either side, drums for the spare fuel, wheels at the back
	for s: float in [-1.0, 1.0]:
		var x := s * 1.92
		for h in [0.10, 0.78, 1.46, 2.10]:
			Decor.box(p, Vector3(0.62, 0.04, 1.62), Vector3(x, y + h, 7.88), "steel")
		for z in [7.10, 8.66]:
			for dx in [-0.28, 0.28]:
				Decor.box(p, Vector3(0.04, 2.15, 0.04), Vector3(x + dx, y + 1.07, z), "dark")
		for i in range(8):
			var h: float = [0.12, 0.80, 1.48][i % 3]
			var q := Vector3(x, y + h + 0.20, 7.34 + (i / 3) * 0.52)
			var id: String = ["orange", "wood", "green", "white", "navy", "wood", "orange", "cream"][i]
			Decor.box(p, Vector3(0.50, 0.40, 0.44), q, id, Vector3(0, (i % 4) * 3.0 - 4.0, 0))
			if id in ["wood", "white", "cream"]:
				Decor.pic(p, "label", q + Vector3(-s * 0.262, 0, 0), 0.20, "x-" if s > 0.0 else "x+")
			else:
				Decor.box(p, Vector3(0.52, 0.03, 0.46), q + Vector3(0, 0.12, 0), "dark")
		c._add_solid_box(1, minf(x - 0.33, x + 0.33), maxf(x - 0.33, x + 0.33), 7.06, 8.70)
	Decor.box(p, Vector3(3.0, 0.10, 0.12), Vector3(0, y + 2.28, 8.68), "orange")
	Decor.box(p, Vector3(0.24, 0.24, 0.24), Vector3(0, y + 2.16, 8.68), "dark")
	Decor.cyl(p, 0.012, 0.8, Vector3(0, y + 1.72, 8.68), "steel", Vector3.ZERO, 6)
	for ti in range(2):
		var holder := Node3D.new()
		holder.position = Vector3(0.0, y + 0.24 + ti * 0.44, 8.72)
		holder.rotation_degrees.z = 90.0
		c._interior_root.add_child(holder)
		var w := MeshInstance3D.new()
		w.mesh = wheel_mesh(c)
		w.scale = Vector3.ONE * 0.60
		holder.add_child(w)
		c.spare_tire_meshes.append(w)
	c.interior_circle_colliders.append({"deck": 1, "x": 0.0, "z": 8.72, "r": 0.98, "check_tires": true})

static func _chart_room(c: SnowCruiser, p: Node3D, y: float) -> void:
	_cupboards(p, Vector3(1.88, y + 0.43, -1.65), Vector3(0.74, 0.84, 2.20), 4, -1.0, "wood")
	Decor.box(p, Vector3(0.82, 0.045, 2.26), Vector3(1.85, y + 0.875, -1.65), "wood")
	Decor.pic(p, "map", Vector3(1.80, y + 0.902, -1.40), 1.05, "y+", "pic", 90.0)
	Decor.cyl(p, 0.035, 0.42, Vector3(1.62, y + 0.93, -2.42), "cream", Vector3(90, 24, 0))
	Decor.cyl(p, 0.10, 0.02, Vector3(1.60, y + 0.91, -0.78), "clay")
	Decor.box(p, Vector3(0.36, 0.42, 0.60), Vector3(2.02, y + 1.12, -2.42), "dark") # radio
	Decor.pic(p, "panel", Vector3(1.835, y + 1.12, -2.42), 0.52, "x-", "pic", 0, 0.36)
	Decor.screen(p, "scr2", Vector3(1.55, y + 1.62, -3.75), 0.95, "z+")
	Decor.pic(p, "map", Vector3(1.60, y + 1.62, 1.17), 1.02, "z-", "pic", 0, 0, "wood")
	Decor.box(p, Vector3(1.0, 0.012, 2.6), Vector3(0.45, y + 0.012, -1.4), "rug2")
	c._add_solid_box(2, 1.46, 2.35, -2.80, -0.50)

static func _control_room(c: SnowCruiser, p: Node3D, y: float) -> void:
	# Left: the console with camera screens. Right: heater, breakers and servers.
	Decor.box(p, Vector3(0.68, 0.05, 2.90), Vector3(-1.90, y + 0.78, 3.05), "dark")
	Decor.box(p, Vector3(0.50, 0.75, 0.40), Vector3(-1.98, y + 0.39, 1.82), "white")
	Decor.box(p, Vector3(0.50, 0.75, 0.40), Vector3(-1.98, y + 0.39, 4.28), "white")
	Decor.box(p, Vector3(0.03, 0.02, 2.86), Vector3(-1.555, y + 0.765, 3.05), "lens")
	Decor.box(p, Vector3(0.07, 1.36, 2.94), Vector3(-2.21, y + 1.52, 3.05), "dark") # the screen wall
	for i in range(3):
		Decor.box(p, Vector3(0.17, 0.018, 0.44), Vector3(-1.74, y + 0.815, 2.18 + i * 0.86), "white")
		Decor.box(p, Vector3(0.13, 0.008, 0.40), Vector3(-1.74, y + 0.827, 2.18 + i * 0.86), "dark")
	Decor.box(p, Vector3(0.18, 0.10, 0.44), Vector3(-1.98, y + 0.85, 3.92), "steel", Vector3(0, 0, -24))
	Decor.pic(p, "panel", Vector3(-1.86, y + 0.93, 3.92), 0.36, "x+", "pic", 0, 0.12)
	Decor.cyl(p, 0.036, 0.09, Vector3(-1.66, y + 0.85, 4.10), "orange", Vector3.ZERO, 10)
	Decor.cyl(p, 0.007, 0.26, Vector3(-1.80, y + 0.93, 1.96), "dark", Vector3(0, 0, -30), 6) # microphone
	Decor.ball(p, Vector3(0.05, 0.05, 0.05), Vector3(-1.73, y + 1.04, 1.96), "dark")
	# operator's chair
	Decor.cyl(p, 0.26, 0.03, Vector3(-1.10, y + 0.05, 3.05), "dark")
	Decor.cyl(p, 0.035, 0.40, Vector3(-1.10, y + 0.24, 3.05), "steel")
	Decor.box(p, Vector3(0.46, 0.09, 0.46), Vector3(-1.10, y + 0.46, 3.05), "navy")
	Decor.box(p, Vector3(0.09, 0.60, 0.44), Vector3(-0.84, y + 0.82, 3.05), "navy", Vector3(0, 0, -7))
	Decor.box(p, Vector3(0.07, 0.16, 0.26), Vector3(-0.79, y + 1.20, 3.05), "orange", Vector3(0, 0, -7))
	c._add_solid_box(2, -2.35, -1.55, 1.55, 4.55)
	# heater
	Decor.box(p, Vector3(0.56, 1.05, 0.95), Vector3(1.94, y + 0.54, 2.60), "white")
	Decor.box(p, Vector3(0.02, 0.46, 0.78), Vector3(1.655, y + 0.36, 2.60), "dark")
	for i in range(6):
		c._add_box(p, Vector3(0.02, 0.022, 0.74), Vector3(1.64, y + 0.20 + i * 0.066, 2.60), c.heater_glow_mat)
	Decor.pic(p, "panel", Vector3(1.655, y + 0.84, 2.60), 0.52, "x-", "pic", 0, 0.24)
	Decor.cyl(p, 0.09, 1.35, Vector3(2.02, y + 1.72, 2.60), "steel")
	# fuel valves and breakers
	Decor.box(p, Vector3(0.10, 0.80, 0.62), Vector3(2.20, y + 1.62, 1.72), "steel")
	Decor.pic(p, "panel", Vector3(2.145, y + 1.62, 1.72), 0.54, "x-", "pic", 0, 0.70)
	for i in range(3):
		Decor.cyl(p, 0.035, 1.05, Vector3(2.14, y + 0.62, 1.52 + i * 0.18), ["red", "orange", "steel"][i])
		Decor.cyl(p, 0.075, 0.025, Vector3(2.05, y + 0.78, 1.52 + i * 0.18), "red", Vector3(0, 0, 90))
	for z in [3.55, 4.18]:
		Decor.box(p, Vector3(0.62, 2.02, 0.60), Vector3(1.92, y + 1.02, z), "dark")
		Decor.pic(p, "rack", Vector3(1.605, y + 1.04, z), 0.52, "x-", "glow", 0, 1.86)
	c._add_solid_box(2, 1.58, 2.35, 1.42, 4.52)
	c.stove_fire_light = OmniLight3D.new()
	c.stove_fire_light.position = Vector3(1.30, y + 0.45, 2.60)
	c.stove_fire_light.light_color = Color(1.0, 0.50, 0.20)
	c.stove_fire_light.omni_range = 3.5
	c.stove_fire_light.shadow_enabled = false
	c._interior_root.add_child(c.stove_fire_light)
	c.control = ControlRoom.new()
	c.control.cruiser = c
	c._interior_root.add_child(c.control)
	c.control.build(Vector3(-2.165, y + 1.52, 3.05))

static func _bunks(c: SnowCruiser, p: Node3D, y: float) -> void:
	Decor.box(p, Vector3(1.26, 0.40, 2.36), Vector3(-1.62, y + 0.21, 6.55), "wood")
	for h in [0.50, 1.50]:
		Decor.box(p, Vector3(1.20, 0.18, 2.24), Vector3(-1.62, y + h, 6.55), "white")
		Decor.box(p, Vector3(1.24, 0.06, 1.25), Vector3(-1.62, y + h + 0.10, 6.98), "rug2" if h < 1.0 else "clay")
		Decor.box(p, Vector3(1.25, 0.065, 0.32), Vector3(-1.62, y + h + 0.105, 6.20), "cream")
		Decor.ball(p, Vector3(0.66, 0.20, 0.42), Vector3(-1.62, y + h + 0.17, 5.68), "white")
		Decor.cyl(p, 0.045, 0.10, Vector3(-2.16, y + h + 0.55, 5.62), "lens", Vector3.ZERO, 12, 0.03)
	Decor.box(p, Vector3(1.26, 0.10, 2.36), Vector3(-1.62, y + 1.36, 6.55), "wood")
	for z in [5.38, 7.72]:
		Decor.box(p, Vector3(1.26, 2.05, 0.05), Vector3(-1.62, y + 1.03, z), "wood")
	for k in range(5):
		Decor.cyl(p, 0.016, 0.34, Vector3(-0.97, y + 0.45 + k * 0.27, 7.35), "steel", Vector3(90, 0, 0), 6)
	for z in [7.18, 7.52]:
		Decor.cyl(p, 0.018, 1.55, Vector3(-0.97, y + 0.80, z), "steel", Vector3.ZERO, 6)
	for i in range(6): # curtain drawn aside
		Decor.cyl(p, 0.045, 0.80, Vector3(-0.97, y + 0.98, 5.48 + i * 0.07), "cloth", Vector3.ZERO, 8)
	c._add_solid_box(2, -2.35, -0.95, 5.32, 7.78)
	# desk and wardrobe
	Decor.box(p, Vector3(0.60, 0.05, 1.15), Vector3(1.95, y + 0.75, 5.75), "wood")
	Decor.box(p, Vector3(0.56, 0.72, 0.36), Vector3(1.96, y + 0.37, 6.12), "white")
	Decor.pic(p, "books", Vector3(2.20, y + 0.93, 5.45), 0.46, "x-", "pic", 0, 0.26)
	Decor.cyl(p, 0.035, 0.09, Vector3(1.85, y + 0.82, 6.0), "white", Vector3.ZERO, 10)
	Decor.box(p, Vector3(0.24, 0.02, 0.32), Vector3(1.86, y + 0.785, 5.66), "white", Vector3(0, 12, 0))
	_cupboards(p, Vector3(1.94, y + 1.05, 7.25), Vector3(0.62, 2.08, 1.25), 2, -1.0, "wood")
	Decor.pic(p, "photo2", Vector3(1.40, y + 1.55, 4.95), 0.72, "z+", "pic", 0, 0, "wood")
	Decor.box(p, Vector3(1.1, 0.012, 1.9), Vector3(0.25, y + 0.012, 6.5), "rug2")
	Decor.box(p, Vector3(0.98, 0.004, 1.78), Vector3(0.25, y + 0.020, 6.5), "cream")
	c._add_solid_box(2, 1.60, 2.35, 5.15, 7.92)
