class_name FarSites
extends RefCounted
## The strange places far out on the ice: a brood of stalkers, the whispering stones, a lost convoy, a relay
## station to hold, a ship where there is no sea, the thing below Aurora Lake, and the White King's court.
## Only the scenery and the things that can be touched; what happens there is in Missions.

static var _mats: Dictionary = {}

static func _mat(id: String) -> StandardMaterial3D:
	if _mats.has(id):
		return _mats[id]
	var m := StandardMaterial3D.new()
	match id:
		"stone":
			m.albedo_color = Color(0.045, 0.05, 0.06)
			m.roughness = 0.35
		"glyph", "egg", "core":
			var c: Color = {"glyph": Color(0.35, 0.85, 1.0), "egg": Color(0.30, 0.75, 0.55), "core": Color(0.55, 0.9, 1.0)}[id]
			m.albedo_color = c * 0.5
			m.roughness = 0.25
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = {"glyph": 4.0, "egg": 0.9, "core": 5.0}[id]
		"dead": # a stone that has gone quiet
			m.albedo_color = Color(0.10, 0.11, 0.12)
		"flesh":
			m.albedo_color = Color(0.17, 0.09, 0.09)
			m.roughness = 0.4
		"bone":
			m.albedo_color = Color(0.62, 0.58, 0.48)
			m.roughness = 0.7
		"rust":
			m.albedo_color = Color(0.20, 0.085, 0.045)
			m.roughness = 0.95
		"hull":
			m.albedo_color = Color(0.10, 0.045, 0.04)
			m.roughness = 0.85
		"upper":
			m.albedo_color = Color(0.34, 0.36, 0.36)
			m.roughness = 0.8
	_mats[id] = m
	return m

static func _ice() -> Material:
	return Creature._material("white_king", "ice")

## Height of the ground below a point of a site, in the site's own space.
static func _y(w: AntarcticWorld, n: Node3D, x: float, z: float) -> float:
	var g := n.to_global(Vector3(x, 0, z))
	return w.get_terrain_height(g.x, g.z) - n.global_position.y

static func _spire(w: AntarcticWorld, n: Node3D, x: float, z: float, tall: float, wide: float, lean: Vector2, k: int, mat: Material = null) -> void:
	var mi := w._add_mesh(n, Scenery.ice_cluster(60 + k % 9), Vector3(x, _y(w, n, x, z) - 0.4, z), mat if mat else _ice(), k * 53.0)
	mi.rotation_degrees.x = lean.y
	mi.rotation_degrees.z = lean.x
	mi.scale = Vector3(wide, tall, wide)

static func _bend(points: PackedVector3Array, r0: float, r1: float) -> ArrayMesh:
	# A curved, tapering limb: ribs, roots, tusks.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 7
	for i in range(points.size() - 1):
		for k in range(N):
			for q in [[0, k], [1, k], [0, k + 1], [0, k + 1], [1, k], [1, k + 1]]:
				var j: int = i + q[0]
				var t := (points[mini(j + 1, points.size() - 1)] - points[maxi(j - 1, 0)]).normalized()
				var s := t.cross(Vector3(0.3, 0.2, 0.9)).normalized()
				var u := s.cross(t)
				var a := TAU * (int(q[1]) % N) / N
				var d := s * cos(a) + u * sin(a)
				st.set_normal(d)
				st.add_vertex(points[j] + d * lerpf(r0, r1, float(j) / (points.size() - 1)))
	return st.commit()

# ------------------------------------------------------------------ the brood
static func nest(w: AntarcticWorld, n: Node3D) -> Array:
	for i in range(15):
		var a := deg_to_rad(28.0 + i * 21.8)
		if absf(angle_difference(a, 0.0)) < 0.5:
			continue
		var r := 10.5 + (i % 3) * 1.1
		_spire(w, n, cos(a) * r, sin(a) * r, 5.0 + (i * 7) % 5, 3.6, Vector2(cos(a) * 24.0, -sin(a) * 24.0), i)
	for i in range(6): # what is left of something very large
		var z := -5.5 + i * 2.1
		for s in [-1.0, 1.0]:
			var p := PackedVector3Array()
			for k in range(7):
				var q := k / 6.0 * 2.2
				p.append(Vector3(s * sin(q) * 4.4, _y(w, n, s * 2.0, z) - 0.6 + (1.0 - cos(q)) * 2.9, z + sin(q) * 0.5))
			w._add_mesh(n, _bend(p, 0.24, 0.06), Vector3.ZERO, _mat("bone"))
	var out: Array = []
	for i in range(5):
		var a := i * TAU / 5.0 + 0.5
		var r := 3.6 if i % 2 else 5.4
		var at := Vector3(cos(a) * r, 0, sin(a) * r)
		at.y = _y(w, n, at.x, at.z)
		for k in range(5):
			var b := k * TAU / 5.0 + i
			w._add_mesh(n, _bend(PackedVector3Array([at + Vector3(0, 0.55, 0), at + Vector3(cos(b) * 0.65, 0.42, sin(b) * 0.65), at + Vector3(cos(b) * 1.3, -0.05, sin(b) * 1.3)]), 0.13, 0.03), Vector3.ZERO, _mat("flesh"))
		var egg := Node3D.new()
		n.add_child(egg)
		egg.position = at + Vector3(0, 0.72, 0)
		var sm := SphereMesh.new()
		sm.radius = 0.52
		sm.height = 1.5
		sm.radial_segments = 14
		sm.rings = 8
		w._add_mesh(egg, sm, Vector3.ZERO, _mat("egg"))
		for k in range(4):
			var b := k * TAU / 4.0
			w._add_mesh(egg, _bend(PackedVector3Array([Vector3(cos(b) * 0.30, -0.70, sin(b) * 0.30), Vector3(cos(b) * 0.55, 0.0, sin(b) * 0.55), Vector3(cos(b) * 0.28, 0.62, sin(b) * 0.28), Vector3(0, 0.80, 0)]), 0.07, 0.03), Vector3.ZERO, _mat("flesh"))
		out.append(egg)
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 1.0, 0.75)
	l.light_energy = 2.2
	l.omni_range = 15.0
	l.position = Vector3(0, 2.5, 0)
	w._fade_light(l, 110.0, 30.0)
	n.add_child(l)
	return out

# ------------------------------------------------------------------ the whispering stones
static func choir(w: AntarcticWorld, n: Node3D) -> Array:
	var out: Array = []
	for i in range(8):
		var a := i * TAU / 8.0 + 0.2
		var p := Vector3(cos(a) * 9.5, 0, sin(a) * 9.5)
		p.y = _y(w, n, p.x, p.z)
		var tall := 6.5 + (i * 5) % 4
		var cm := CylinderMesh.new()
		cm.top_radius = 0.42
		cm.bottom_radius = 0.95
		cm.height = tall
		cm.radial_segments = 4
		cm.rings = 1
		var s := w._add_mesh(n, cm, p + Vector3(0, tall * 0.5 - 0.6, 0), _mat("stone"), rad_to_deg(-a) + 45.0)
		s.rotation_degrees.z = (i % 3 - 1) * 3.0
		w._add_mesh(n, Scenery.snow_drift(4.0, 0.8, 1.6, 90 + i), p + Vector3(0, -0.1, 0), w._mat_snow, i * 40.0)
		if i % 2:
			continue
		var g := Node3D.new() # its glowing marks, on the side towards the middle
		n.add_child(g)
		g.position = p
		g.rotation.y = -a - PI * 0.5
		for k in range(5):
			var y := 0.9 + k * 0.72
			w._add_box(g, Vector3([0.34, 0.12, 0.44, 0.2, 0.3][k], 0.09, 0.05), Vector3([0.0, 0.12, 0.0, -0.1, 0.05][k], y, 0.86 - y * 0.075), _mat("glyph"))
			w._add_box(g, Vector3(0.07, 0.42, 0.05), Vector3([-0.12, 0.05, 0.14, 0.0, -0.08][k], y + 0.2, 0.85 - y * 0.075), _mat("glyph"))
		out.append(g)
	var heart := Node3D.new()
	heart.name = "Heart"
	n.add_child(heart)
	heart.position = Vector3(0, _y(w, n, 0, 0) + 3.2, 0)
	for s in [1.0, -1.0]:
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = 0.55
		c.height = 1.3
		c.radial_segments = 5
		w._add_mesh(heart, c, Vector3(0, 0.65 * s, 0), _mat("core")).rotation_degrees.x = 0.0 if s > 0.0 else 180.0
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 0.85, 1.0)
	l.light_energy = 3.0
	l.omni_range = 18.0
	w._fade_light(l, 120.0, 30.0)
	heart.add_child(l)
	return out

# ------------------------------------------------------------------ a wood where no tree can grow
static func grove(w: AntarcticWorld, n: Node3D) -> Array:
	var out: Array = []
	var bark := Cave.rock(Color(0.085, 0.08, 0.09))
	var still := Node3D.new()
	n.add_child(still)
	for i in range(26):
		var a := i * 2.39996
		var r := 3.5 + sqrt(i / 26.0) * 15.0
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		p.y = _y(w, n, p.x, p.z)
		var tall := 6.0 + (i * 7) % 5
		var lean := Vector3(sin(i * 1.7), 0, cos(i * 2.3)) * 1.1
		w._add_mesh(still, _bend(PackedVector3Array([p + Vector3(0, -0.6, 0), p + Vector3(0, tall * 0.35, 0) + lean * 0.5, p + Vector3(0, tall * 0.7, 0) - lean * 0.2, p + Vector3(0, tall, 0) + lean]), 0.30, 0.05), Vector3.ZERO, bark)
		for k in range(5): # bare branches, like hands
			var b := a + k * 2.1
			var y := tall * (0.42 + k * 0.11)
			var from := p + Vector3(0, y, 0) + lean * 0.2
			var d := Vector3(cos(b), 0, sin(b)) * (2.3 - k * 0.25)
			w._add_mesh(still, _bend(PackedVector3Array([from, from + d * 0.45 + Vector3(0, 0.25, 0), from + d * 0.8 + Vector3(0, 0.9, 0), from + d + Vector3(0, 1.9, 0)]), 0.10, 0.02), Vector3.ZERO, bark)
		if i % 4 == 0:
			w._add_mesh(still, Scenery.ice_cluster(80 + i % 7), p + Vector3(0.5, -0.3, 0.3), _ice(), i * 40.0).scale = Vector3(1.2, 1.5, 1.2)
	Scenery.merge_below(still, [], "Wood", 260.0)
	var m := Scenery.shader_material("res://assets/shaders/flame.gdshader", {"col": Color(0.12, 0.95, 0.62)})
	for i in range(6):
		var a := i * TAU / 6.0 + 0.5
		var r := 6.0 + (i % 3) * 4.2
		var g := Node3D.new()
		n.add_child(g)
		g.position = Vector3(cos(a) * r, 0, sin(a) * r)
		g.position.y = _y(w, n, g.position.x, g.position.z)
		var q := QuadMesh.new()
		q.size = Vector2(0.85, 1.35)
		q.center_offset = Vector3(0, 0.5, 0)
		w._add_mesh(g, q, Vector3(0, 1.0, 0), m).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var l := OmniLight3D.new()
		l.light_color = Color(0.35, 1.0, 0.75)
		l.light_energy = 1.6
		l.omni_range = 8.0
		l.position.y = 1.5
		w._fade_light(l, 90.0, 20.0)
		g.add_child(l)
		out.append(g)
	return out

# ------------------------------------------------------------------ the convoy that never arrived
static func convoy(w: AntarcticWorld, n: Node3D) -> Array:
	for i in range(3):
		var t := Node3D.new()
		n.add_child(t)
		var z := -13.0 + i * 12.5
		var x: float = [0.0, 2.6, -1.2][i]
		t.position = Vector3(x, _y(w, n, x, z) - 0.35, z)
		t.rotation_degrees = Vector3([4.0, -9.0, 3.0][i], [8.0, -24.0, 14.0][i], [-7.0, 26.0, 5.0][i])
		var paint: Material = w._mat_module_orange if i != 1 else _mat("rust")
		w._add_box(t, Vector3(2.5, 1.0, 5.4), Vector3(0, 1.1, 0), w._mat_dark_steel)
		w._add_box(t, Vector3(2.4, 1.7, 1.9), Vector3(0, 2.3, -1.7), paint)
		w._add_box(t, Vector3(2.0, 0.7, 0.06), Vector3(0, 2.6, -2.68), _mat("stone"))
		w._add_box(t, Vector3(2.4, 1.1, 3.1), Vector3(0, 2.0, 1.1), paint)
		for s in [-1.0, 1.0]:
			w._add_box(t, Vector3(0.7, 0.95, 5.6), Vector3(s * 1.35, 0.55, 0), _mat("stone"))
			for k in range(4):
				w._add_cyl(t, 0.42, 0.74, Vector3(s * 1.36, 0.52, -1.95 + k * 1.3), _mat("rust"), Vector3(0, 0, 90))
		for k in range(4): # claw marks
			w._add_box(t, Vector3(0.04, 1.0, 0.09), Vector3(1.23, 2.1, 0.4 + k * 0.32), _mat("stone"), Vector3(24, 0, 0))
		w._add_mesh(n, Scenery.snow_drift(8.0, 1.5, 3.2, 40 + i), Vector3(x - 1.8, _y(w, n, x - 1.8, z) - 0.15, z), w._mat_snow, 90.0)
	var out: Array = []
	for q in [Vector2(4.4, -15.0), Vector2(6.4, 0.6), Vector2(3.4, 13.0)]:
		var c := Node3D.new()
		n.add_child(c)
		c.position = Vector3(q.x, _y(w, n, q.x, q.y) + 0.32, q.y)
		w._add_box(c, Vector3(1.2, 0.62, 0.8), Vector3.ZERO, w._mat_station, Vector3(0, q.y * 7.0, 0))
		w._add_box(c, Vector3(1.23, 0.10, 0.83), Vector3(0, 0.12, 0), w._mat_module_orange, Vector3(0, q.y * 7.0, 0))
		out.append(c)
	return out

# ------------------------------------------------------------------ the relay station
static func uplink(w: AntarcticWorld, n: Node3D) -> Array:
	var g := _y(w, n, 0, 0)
	w._add_mesh(n, Scenery.lattice_mast(11.0, 1.6, 0.6), Vector3(0, g - 0.3, 0), w._mat_module_white)
	var d := w._add_mesh(n, Scenery.dish(2.5), Vector3(0, g + 11.0, 0), w._mat_module_white)
	d.rotation_degrees = Vector3(-52, 30, 0)
	w._add_box(n, Vector3(2.2, 1.6, 1.3), Vector3(2.6, _y(w, n, 2.6, 0) + 0.7, 0), w._mat_module_orange)
	w._add_box(n, Vector3(1.0, 0.55, 0.06), Vector3(2.6, _y(w, n, 2.6, 0) + 1.05, 0.67), w._mat_window_glow)
	for i in range(4): # snow walls to stand behind
		var a := i * TAU / 4.0 + 0.6
		var p := Vector3(cos(a) * 8.5, 0, sin(a) * 8.5)
		p.y = _y(w, n, p.x, p.z)
		for k in range(4):
			for h in range(2):
				w._add_box(n, Vector3(1.15, 0.5, 0.6), p + Vector3(-sin(a), 0, cos(a)) * (k * 1.18 - 1.75 + (h % 2) * 0.35) + Vector3(0, 0.15 + h * 0.5, 0), w._mat_snow, Vector3(0, 90.0 - rad_to_deg(a), 0))
	var out: Array = []
	for i in range(4):
		var a := i * TAU / 4.0
		var p := Vector3(cos(a) * 12.0, 0, sin(a) * 12.0)
		p.y = _y(w, n, p.x, p.z)
		w._add_cyl(n, 0.07, 2.4, p + Vector3(0, 1.1, 0), w._mat_dark_steel)
		var lamp := w._add_cyl(n, 0.16, 0.34, p + Vector3(0, 2.4, 0), _mat("dead"))
		out.append(lamp)
	return out

# ------------------------------------------------------------------ a ship, a long way from any sea
static func ship(w: AntarcticWorld, n: Node3D) -> void:
	# The hull is lofted from a few ribs; the bow points down the road (-z). It lies along the z axis so that it can be walked round.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ribs: Array = []
	for i in range(15):
		var t := i / 14.0
		var z := lerpf(-22.0, 20.0, t)
		var full := 1.0 - pow(1.0 - minf(1.0, t / 0.36), 2.2)
		if t > 0.86:
			full *= lerpf(1.0, 0.72, (t - 0.86) / 0.14)
		var deck := 6.2 + 2.6 * pow(1.0 - minf(1.0, t / 0.5), 2.0)
		var row := PackedVector3Array()
		for q in [[0.0, -3.0], [0.62, -2.4], [0.90, 0.2], [0.97, 3.0], [1.0, 1.0e9]]:
			row.append(Vector3(4.9 * full * float(q[0]) + (0.10 if q[0] > 0.0 else 0.0), minf(q[1], deck), z + (1.0 - full) * 0.35 * minf(q[1], deck) * -0.5))
		ribs.append(row)
	for s in [-1.0, 1.0]:
		for i in range(14):
			for k in range(4):
				var a: Vector3 = ribs[i][k]
				var b: Vector3 = ribs[i][k + 1]
				var c: Vector3 = ribs[i + 1][k]
				var d: Vector3 = ribs[i + 1][k + 1]
				for v: Vector3 in ([a, b, c, c, b, d] if s < 0.0 else [a, c, b, b, c, d]):
					st.add_vertex(Vector3(v.x * s, v.y, v.z))
	for i in range(14): # deck and stern
		var a: Vector3 = ribs[i][4]
		var c: Vector3 = ribs[i + 1][4]
		for v: Vector3 in [Vector3(-a.x, a.y - 0.5, a.z), Vector3(a.x, a.y - 0.5, a.z), Vector3(-c.x, c.y - 0.5, c.z), Vector3(-c.x, c.y - 0.5, c.z), Vector3(a.x, a.y - 0.5, a.z), Vector3(c.x, c.y - 0.5, c.z)]:
			st.add_vertex(v)
	for k in range(4):
		var a: Vector3 = ribs[14][k]
		var b: Vector3 = ribs[14][k + 1]
		for v: Vector3 in [Vector3(-a.x, a.y, a.z), Vector3(-b.x, b.y, b.z), a, a, Vector3(-b.x, b.y, b.z), b]:
			st.add_vertex(v)
	st.set_smooth_group(-1)
	st.generate_normals()
	var body := Node3D.new()
	n.add_child(body)
	var low := INF
	for q in [Vector2(0, -20), Vector2(0, 0), Vector2(0, 18), Vector2(-5, 0), Vector2(5, 0)]:
		low = minf(low, _y(w, n, q.x, q.y))
	body.position = Vector3(0, low + 0.6, 0)
	body.rotation_degrees.z = 7.0
	var hull := StandardMaterial3D.new()
	hull.albedo_color = Color(0.13, 0.05, 0.045)
	hull.roughness = 0.85
	hull.cull_mode = BaseMaterial3D.CULL_DISABLED
	w._add_mesh(body, st.commit(), Vector3.ZERO, hull)
	for s in [-1.0, 1.0]: # a white band and the rail
		w._add_box(body, Vector3(0.10, 0.45, 26.0), Vector3(s * 4.95, 5.4, 5.0), _mat("upper"))
		w._add_box(body, Vector3(0.05, 0.05, 26.0), Vector3(s * 4.8, 7.1, 5.0), _mat("rust"))
		for k in range(9):
			w._add_box(body, Vector3(0.05, 0.95, 0.05), Vector3(s * 4.8, 6.65, -7.0 + k * 3.1), _mat("rust"))
	w._add_box(body, Vector3(7.6, 3.0, 9.0), Vector3(0, 7.2, 9.0), _mat("upper"))
	w._add_box(body, Vector3(6.6, 2.6, 6.0), Vector3(0, 9.9, 8.2), _mat("upper"))
	w._add_box(body, Vector3(8.8, 2.0, 3.4), Vector3(0, 12.1, 7.0), _mat("upper"))
	for k in range(6):
		w._add_box(body, Vector3(1.05, 0.95, 0.08), Vector3(-3.2 + k * 1.28, 12.3, 5.28), _mat("stone") if k != 4 else w._mat_window_glow)
	for s in [-1.0, 1.0]:
		for k in range(4):
			w._add_box(body, Vector3(0.08, 0.6, 0.7), Vector3(s * 3.82, 7.7, 5.8 + k * 2.0), _mat("stone"))
	w._add_cyl(body, 1.15, 4.0, Vector3(0, 13.0, 11.2), _mat("rust"), Vector3(8, 0, 0))
	w._add_cyl(body, 1.2, 0.8, Vector3(0, 14.4, 11.4), _mat("stone"), Vector3(8, 0, 0))
	w._add_mesh(body, Scenery.lattice_mast(9.0, 0.8, 0.25), Vector3(0, 13.0, 7.0), _mat("rust"))
	w._add_cyl(body, 0.16, 11.0, Vector3(0, 8.4, -8.0), _mat("rust"), Vector3(-34, 0, 0))
	w._add_cyl(body, 0.03, 9.0, Vector3(0, 8.6, -12.5), _mat("stone"))
	for k in range(6): # torn plates round the hole in the side that faces the road
		var a := k * TAU / 6.0
		w._add_box(body, Vector3(0.10, 0.8, 0.55), Vector3(-5.0 + 0.1 * (k % 2), 2.9 + sin(a) * 1.5, 2.0 + cos(a) * 1.5), _mat("rust"), Vector3(rad_to_deg(-a) + 90.0, 0, 22))
	w._add_cyl(body, 1.42, 0.35, Vector3(-4.75, 2.9, 2.0), _mat("stone"), Vector3(0, 0, 90))
	for i in range(18): # the ice that lifted it
		var a := i * TAU / 18.0
		var x := cos(a) * (7.2 + (i % 3) * 0.7)
		var z := sin(a) * 24.0
		if x < -4.0 and absf(z - 2.0) < 5.0:
			continue
		_spire(w, n, x, z, 2.0 + (i * 5) % 4 * 0.7, 2.6, Vector2(cos(a) * -16.0, 0), i)

# ------------------------------------------------------------------ the buoy on Aurora Lake
static func buoy(w: AntarcticWorld, n: Node3D) -> void:
	w._add_cyl(n, 0.75, 0.5, Vector3(0, 0.2, 0), w._mat_module_orange)
	w._add_cyl(n, 0.32, 1.5, Vector3(0, 1.1, 0), w._mat_module_white)
	w._add_mesh(n, Scenery.lattice_mast(2.2, 0.5, 0.2), Vector3(0, 1.7, 0), w._mat_dark_steel)
	w._add_cyl(n, 0.16, 0.3, Vector3(0, 4.0, 0), _mat("core"))
	for i in range(3):
		var a := i * TAU / 3.0
		w._add_box(n, Vector3(0.5, 0.5, 0.35), Vector3(cos(a) * 1.5, 0.25, sin(a) * 1.5), w._mat_dark_steel, Vector3(0, i * 50.0, 0))
	for i in range(9): # cracks, and slabs that were pushed up from below
		var a := i * 0.75
		_spire(w, n, cos(a) * (6.0 + i * 0.4), sin(a) * (6.0 + i * 0.4), 0.9 + (i % 3) * 0.5, 2.0, Vector2(20, 10), i)

# ------------------------------------------------------------------ the court of the White King
static func throne(w: AntarcticWorld, n: Node3D) -> void:
	for i in range(13):
		var a := deg_to_rad(68.0 + i * 18.6) # open towards the road
		var r := 17.0 + (i % 2) * 3.0
		_spire(w, n, cos(a) * r, sin(a) * r, 9.0 + (i * 7) % 6 + (6.0 if i in [5, 6, 7] else 0.0), 5.0, Vector2(cos(a) * 9.0, -sin(a) * 9.0), i)
	var g := _y(w, n, -8.0, 0)
	w._add_box(n, Vector3(5.0, 1.0, 6.4), Vector3(-9.0, g + 0.1, 0), _ice(), Vector3(0, 4, 0))
	w._add_box(n, Vector3(3.6, 1.0, 5.0), Vector3(-9.6, g + 0.9, 0), _ice(), Vector3(0, -3, 0))
	w._add_box(n, Vector3(2.4, 1.6, 3.2), Vector3(-10.2, g + 2.0, 0), _ice())
	for s in [-1.0, 1.0]:
		w._add_box(n, Vector3(2.4, 1.1, 0.7), Vector3(-10.0, g + 3.2, s * 1.75), _ice())
		_spire(w, n, -11.6, s * 1.7, 10.0, 3.0, Vector2(6.0, s * -9.0), 3 if s > 0.0 else 5)
	_spire(w, n, -12.0, 0.0, 13.0, 4.4, Vector2(5, 0), 7)
	for i in range(7): # those who came before
		var a := deg_to_rad(110.0 + i * 24.0)
		var p := Vector3(cos(a) * 9.0, 0, sin(a) * 9.0)
		p.y = _y(w, n, p.x, p.z)
		w._add_cyl(n, 0.26, 1.2, p + Vector3(0, 0.6, 0), _mat("stone"), Vector3(i * 3.0 - 9.0, 0, 6))
		var head := SphereMesh.new()
		head.radius = 0.19
		head.height = 0.4
		head.radial_segments = 8
		head.rings = 5
		w._add_mesh(n, head, p + Vector3(0.08, 1.42, 0.04), _mat("stone"))
		_spire(w, n, p.x, p.z, 2.5, 1.7, Vector2.ZERO, i)
	for q in [Vector3(-8, 5, 0), Vector3(4, 3, 8)]:
		var l := OmniLight3D.new()
		l.light_color = Color(0.35, 0.75, 1.0)
		l.light_energy = 3.5
		l.omni_range = 24.0
		l.position = q
		w._fade_light(l, 150.0, 40.0)
		n.add_child(l)
