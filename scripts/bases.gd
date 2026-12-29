class_name Bases
extends RefCounted
## Floor plans: the two-storey research centre at Alpha, and the derelict laboratories with a cellar.

static func _std(col: Color, tex: String = "", scale_v: float = 0.35, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if tex != "":
		if ResourceLoader.exists("res://assets/pbr/%s/diff.jpg" % tex) and tex != "metal_plate":
			m.albedo_texture = load("res://assets/pbr/%s/diff.jpg" % tex)
		m.normal_enabled = true
		m.normal_texture = load("res://assets/pbr/%s/nor.jpg" % tex)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * scale_v
	return m

static func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

# ------------------------------------------------------------------ furniture
static func _desk(b: Building, m: Dictionary, p: Vector3, yaw: float, screen: bool = true, solid: bool = true) -> void:
	var g := Node3D.new()
	g.position = p
	g.rotation_degrees.y = yaw
	b.interior.add_child(g)
	b.box(g, Vector3(1.5, 0.05, 0.75), Vector3(0, 0.74, 0), m["wood"])
	for x in [-0.7, 0.7]:
		b.box(g, Vector3(0.05, 0.72, 0.7), Vector3(x, 0.36, 0), m["steel"])
	b.box(g, Vector3(0.42, 0.5, 0.6), Vector3(0.45, 0.47, 0), m["white"])
	if screen:
		b.box(g, Vector3(0.62, 0.38, 0.03), Vector3(-0.15, 1.06, -0.22), m["black"])
		if m["screen"] != m["black"]:
			Decor.pic(g, ["scr1", "scr2", "scr3"][int(absf(p.x * 3.0 + p.z)) % 3], Vector3(-0.15, 1.06, -0.196), 0.57, "z+", "glow", 0, 0.33)
		b.box(g, Vector3(0.06, 0.14, 0.06), Vector3(-0.15, 0.82, -0.23), m["black"])
		b.box(g, Vector3(0.44, 0.02, 0.15), Vector3(-0.15, 0.775, 0.08), m["black"])
	b.box(g, Vector3(0.22, 0.03, 0.30), Vector3(0.42, 0.78, 0.1), m["paper"])
	if solid:
		var s := Vector3(1.5, 1.2, 0.75) if absf(fmod(yaw, 180.0)) < 45.0 else Vector3(0.75, 1.2, 1.5)
		b.solid(s, p + Vector3(0, 0.6, 0))

static func _bed(b: Building, m: Dictionary, p: Vector3, along_x: bool, cloth: Material, bunk: bool = false) -> void:
	for y in ([0.0, 1.25] if bunk else [0.0]):
		var s := Vector3(2.0, 0.22, 0.95) if along_x else Vector3(0.95, 0.22, 2.0)
		b.box(b.interior, s, p + Vector3(0, y + 0.34, 0), m["steel"])
		b.box(b.interior, s * Vector3(0.97, 0.8, 0.95), p + Vector3(0, y + 0.52, 0), cloth)
		b.box(b.interior, Vector3(0.36, 0.12, 0.6) if along_x else Vector3(0.6, 0.12, 0.36), p + (Vector3(-0.75, y + 0.66, 0) if along_x else Vector3(0, y + 0.66, -0.75)), m["white"])
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var h := 2.0 if bunk else 0.7
			b.box(b.interior, Vector3(0.06, h, 0.06), p + (Vector3(x * 0.98, h * 0.5, z * 0.45) if along_x else Vector3(x * 0.45, h * 0.5, z * 0.98)), m["steel"])
	b.solid(Vector3(2.0, 1.0, 0.95) if along_x else Vector3(0.95, 1.0, 2.0), p + Vector3(0, 0.5, 0))

static func _shelf(b: Building, m: Dictionary, p: Vector3, along_x: bool, length: float, seed_v: int, tidy: bool = true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var d := 0.5
	for y in [0.12, 0.75, 1.38, 2.0]:
		b.box(b.interior, Vector3(length, 0.04, d) if along_x else Vector3(d, 0.04, length), p + Vector3(0, y, 0), m["steel"])
		var q := -length * 0.5 + 0.3
		while q < length * 0.5 - 0.2:
			var w := rng.randf_range(0.22, 0.42)
			if rng.randf() < (0.85 if tidy else 0.4) and y < 1.9:
				var h := rng.randf_range(0.2, 0.42)
				var mat: Material = [m["crate"], m["white"], m["green"], m["orange"]][rng.randi() % 4]
				b.box(b.interior, Vector3(w, h, 0.36) if along_x else Vector3(0.36, h, w), p + (Vector3(q, y + 0.02 + h * 0.5, 0) if along_x else Vector3(0, y + 0.02 + h * 0.5, q)), mat, false, Vector3(0, 0.0 if tidy else rng.randf_range(-20, 20), 0))
			q += w + 0.1
	for s in [-0.5, 0.5]:
		for e in [-0.5, 0.5]:
			b.box(b.interior, Vector3(0.05, 2.05, 0.05), p + (Vector3(s * length, 1.02, e * d) if along_x else Vector3(e * d, 1.02, s * length)), m["steel"])
	b.solid(Vector3(length, 2.0, d) if along_x else Vector3(d, 2.0, length), p + Vector3(0, 1.0, 0))

static func _bench(b: Building, m: Dictionary, p: Vector3, along_x: bool, length: float, seed_v: int) -> void:
	# Laboratory worktop with glassware and a microscope.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	b.box(b.interior, Vector3(length, 0.06, 0.8) if along_x else Vector3(0.8, 0.06, length), p + Vector3(0, 0.9, 0), m["black"])
	b.box(b.interior, Vector3(length - 0.1, 0.86, 0.68) if along_x else Vector3(0.68, 0.86, length - 0.1), p + Vector3(0, 0.44, 0), m["white"])
	var q := -length * 0.5 + 0.35
	while q < length * 0.5 - 0.25:
		var o := Vector3(q, 0.93, rng.randf_range(-0.2, 0.2)) if along_x else Vector3(rng.randf_range(-0.2, 0.2), 0.93, q)
		match rng.randi() % 4:
			0:
				b.cyl(b.interior, 0.05, 0.22, p + o + Vector3(0, 0.11, 0), m["liquid_blue"], Vector3.ZERO, 8)
			1:
				b.cyl(b.interior, 0.08, 0.14, p + o + Vector3(0, 0.07, 0), m["liquid_green"], Vector3.ZERO, 8)
			2: # microscope
				b.box(b.interior, Vector3(0.18, 0.03, 0.22), p + o + Vector3(0, 0.015, 0), m["black"])
				b.box(b.interior, Vector3(0.05, 0.3, 0.05), p + o + Vector3(0, 0.16, -0.07), m["steel"])
				b.cyl(b.interior, 0.03, 0.2, p + o + Vector3(0, 0.3, 0.02), m["black"], Vector3(25, 0, 0), 8)
			3:
				b.box(b.interior, Vector3(0.32, 0.24, 0.26), p + o + Vector3(0, 0.12, 0), m["white"])
				b.box(b.interior, Vector3(0.2, 0.1, 0.27), p + o + Vector3(0, 0.15, 0.0), m["screen"])
		q += rng.randf_range(0.35, 0.6)
	b.solid(Vector3(length, 1.1, 0.8) if along_x else Vector3(0.8, 1.1, length), p + Vector3(0, 0.55, 0))

static func _gun(weapon: String) -> Node3D:
	return Weapons.make_model(weapon)

static func _rack(b: Building, m: Dictionary, p: Vector3, face: float, guns: Array) -> void:
	var g := Node3D.new()
	g.position = p
	g.rotation_degrees.y = face
	b.add_child(g)
	b.box(g, Vector3(2.6, 1.7, 0.08), Vector3(0, 1.35, -0.06), m["paper"] if m.has("frost") else Decor.mat("birch"))
	for y in [0.75, 1.95]:
		b.box(g, Vector3(2.6, 0.06, 0.2), Vector3(0, y, 0.04), m["wood"] if m.has("frost") else Decor.mat("dark"))
	Scenery.merge_below(g)
	for i in range(guns.size()):
		var w := _gun(guns[i])
		w.position = Vector3(-0.95 + i * 0.62, 1.0, 0.06)
		w.rotation_degrees = Vector3(90, 0, 0)
		g.add_child(w)

static func _ceiling_light(b: Building, m: Dictionary, p: Vector3, along_x: bool = true) -> void:
	b.box(b.interior, Vector3(1.4, 0.05, 0.3) if along_x else Vector3(0.3, 0.05, 1.4), p, m["lamp"])

static func _band(b: Building, half: Vector2, y: float, h: float, mat: Material) -> void:
	# A strip around the outside of the walls.
	for s in [-1.0, 1.0]:
		b.box(b.shell, Vector3(half.x * 2.0 + 0.5, h, 0.2), Vector3(0, y, s * (half.y + 0.17)), mat)
		b.box(b.shell, Vector3(0.2, h, half.y * 2.0 + 0.2), Vector3(s * (half.x + 0.17), y, 0), mat)

static func _window(b: Building, m: Dictionary, axis: int, at: float, c: float, y: float, out: float, w: float = 1.5, h: float = 1.15) -> void:
	# Lit glass outside, frosted pane inside.
	for side in [out, -out]:
		if side != out and not m.has("frost"):
			var at_in: float = at + side * (Building.WALL * 0.5 + 0.047)
			var plain: bool = y > 4.0 and ((axis == 1 and at > 0.0 and c > 0.0) or (axis == 0 and at > 0.0 and c > -4.0 and c != 2.5)) # the bedrooms have frames of their own
			Station.window(b, Vector3(c, y, at_in) if axis == 0 else Vector3(at_in, y, c), Vector3(0, 0, side) if axis == 0 else Vector3(side, 0, 0), w, h, not plain)
			continue
		var par: Node3D = b.shell if side == out else b.interior
		var off: float = at + side * (Building.WALL * 0.5 + 0.02)
		b.box(par, Vector3(w + 0.16, h + 0.16, 0.06) if axis == 0 else Vector3(0.06, h + 0.16, w + 0.16), Vector3(c, y, off) if axis == 0 else Vector3(off, y, c), m["dark"])
		b.box(par, Vector3(w, h, 0.1) if axis == 0 else Vector3(0.1, h, w), Vector3(c, y, off) if axis == 0 else Vector3(off, y, c), m["window"] if side == out else m["frost"])

static func materials(world: AntarcticWorld, ruined: bool, o: Vector3) -> Dictionary:
	var m := {
		"dark": world._mat_dark_steel, "window": world._mat_window_glow, "orange_ext": world._mat_module_orange, "white_ext": world._mat_module_white,
		"steel": _std(Color(0.46, 0.49, 0.52), "", 1, 0.45, 0.5),
		"black": _std(Color(0.05, 0.055, 0.065), "", 1, 0.5),
		"wood": _std(Color(0.78, 0.62, 0.46), "brown_planks_05", 0.5, 0.65),
		"crate": world._mat_crate,
		"paper": _std(Color(0.93, 0.93, 0.9)),
		"green": _std(Color(0.22, 0.38, 0.28)),
		"orange": _std(Color(0.78, 0.36, 0.12)),
		"blue_cloth": _std(Color(0.18, 0.30, 0.52), "", 1, 0.95),
		"red_cloth": _std(Color(0.55, 0.20, 0.22), "", 1, 0.95),
		"screen": _glow(Color(0.25, 0.7, 0.95), 1.1),
		"liquid_blue": _glow(Color(0.2, 0.5, 0.95), 0.5),
		"liquid_green": _glow(Color(0.3, 0.9, 0.35), 0.6),
		"blood": _std(Color(0.16, 0.012, 0.015), "", 1, 0.35),
	}
	if ruined:
		var lv := Vector2(0.15, 3.5)
		m["wall"] = Decor.surface(0, o, lv, 3.0, 1.0, [Color(0.60, 0.64, 0.58), Color(0.25, 0.37, 0.34), Color(0.50, 0.20, 0.10)])
		m["floor"] = Decor.surface(1, o, lv, 3.0, 1.0, [Color(0.50, 0.52, 0.50), Color(0.33, 0.38, 0.38), Color.BLACK], 0.6, 0.5)
		m["ceil"] = Decor.surface(2, o, lv, 3.0, 1.0, [Color(0.55, 0.55, 0.50), Color.WHITE, Color.WHITE])
		m["white"] = _std(Color(0.52, 0.53, 0.50), "", 1, 0.8)
		m["lamp"] = _glow(Color(1.0, 0.16, 0.08), 1.6)
		m["frost"] = _std(Color(0.55, 0.66, 0.74), "", 1, 0.5)
		m["window"] = _std(Color(0.16, 0.20, 0.25), "", 1, 0.25)
		m["screen"] = m["black"]
		var tank := ShaderMaterial.new()
		tank.shader = load("res://scripts/tank.gdshader")
		m["specimen"] = tank
	else:
		var lv := Vector2(0.3, 3.7)
		m["wall"] = Decor.surface(0, o, lv, 3.16, 0.0, [Color(0.86, 0.86, 0.82), Color(0.42, 0.54, 0.56), Color(0.80, 0.38, 0.12)])
		m["floor"] = Decor.surface(1, o, lv, 3.16, 0.0, [Color(0.74, 0.75, 0.73), Color(0.52, 0.60, 0.62), Color.BLACK], 0.6, 0.28)
		m["ceil"] = Decor.surface(2, o, lv, 3.16, 0.0, [Color(0.90, 0.90, 0.88), Color.WHITE, Color.WHITE])
		for k in ["wall", "floor", "ceil"]:
			m[k].set_shader_parameter("station", true)
		m["white"] = _std(Color(0.88, 0.89, 0.88), "", 1, 0.5)
		m["lamp"] = _glow(Color(1.0, 0.96, 0.88), 1.8)
		m["steel"] = Decor.mat("steel")
	return m

# ------------------------------------------------------------------ research centre, two storeys
static func build_hq(world: AntarcticWorld, origin: Vector3) -> Building:
	var b := Building.new()
	b.name = "ResearchCentre"
	b.title = "ศูนย์วิจัย Alpha"
	world.add_child(b)
	b.global_position = origin
	var m := materials(world, false, origin)
	var g := 0.3
	var u := 3.7
	var h := 3.16
	b.outer = Rect2(-10, -12, 20, 24)
	b.storeys = u
	var hole := Rect2(-9.9, 3.0, 2.3, 6.0)
	b.floor_slab(Rect2(-10, -12, 20, 24), g, m["floor"], [], 0.4)
	b.floor_slab(Rect2(-10, -12, 20, 24), u, m["wood"], [hole], 0.24)
	# suspended ceiling below the upper floor, and the roof
	for r: Rect2 in [Rect2(-10, -12, 20, 15), Rect2(-7.6, 3, 17.6, 6), Rect2(-10, 9, 20, 3)]:
		b.box(b.interior, Vector3(r.size.x, 0.04, r.size.y), Vector3(r.get_center().x, u - 0.27, r.get_center().y), m["ceil"])
	b.box(b.interior, Vector3(20, 0.04, 24), Vector3(0, u + h, 0), m["ceil"])
	var roof := Vector3(20.6, 0.4, 24.6)
	b.box(b.shell, roof, Vector3(0, u + h + 0.25, 0), m["dark"])
	b.slabs.append(AABB(Vector3(-10, u + h + 0.05, -12), Vector3(20, 0.4, 24)))

	# outside walls: orange below, white above
	for lv in [[g, m["orange_ext"], u - g], [u, m["white_ext"], h + 0.1]]:
		var y: float = lv[0]
		var gap: Array = [[0.0, 2.4, 2.6]] if y < 1.0 else []
		for side: float in [-1.0, 1.0]:
			b.wall(1, side * 10.0, -12, 12, y, lv[2], lv[1], gap if side > 0.0 else [], b.shell)
			b.wall(0, side * 12.0, -10, 10, y, lv[2], lv[1], [], b.shell)
			# painted lining on the inside
			b.wall(0, side * 11.88, -9.9, 9.9, y, lv[2] - 0.2, m["wall"], [], null, 0.05)
			b.wall(1, side * 9.88, -11.9, 11.9, y, lv[2] - 0.2, m["wall"], gap if side > 0.0 else [], null, 0.05)
	_band(b, Vector2(10.0, 12.0), u - 0.1, 0.35, m["dark"])
	_band(b, Vector2(10.0, 12.0), 0.05, 0.5, m["dark"])
	for x in [-10.0, 10.0]:
		for z in [-12.0, 12.0]:
			b.box(b.shell, Vector3(0.5, u + h, 0.5), Vector3(x, (u + h) * 0.5, z), m["dark"])
	for z in [-9.5, -6.5, -3.5, 3.5, 6.5, 9.5]:
		_window(b, m, 1, 10.0, z, u + 1.6, 1.0)
		_window(b, m, 1, 10.0, z, g + 1.6, 1.0)
	for x in [-7.5, -2.5, 2.5, 7.5]:
		for zz: float in [-12.0, 12.0]:
			_window(b, m, 0, zz, x, u + 1.6, signf(zz))
			if not (zz > 0.0 and x < -4.0):
				_window(b, m, 0, zz, x, g + 1.6, signf(zz))
	_window(b, m, 1, -10.0, 0.0, u + 1.6, -1.0)

	# entrance: canopy, sign, lamp
	b.box(b.shell, Vector3(2.6, 0.18, 4.0), Vector3(11.2, 3.25, 0), m["dark"])
	for z in [-1.85, 1.85]:
		b.cyl(b.shell, 0.07, 3.2, Vector3(12.3, 1.6, z), m["dark"])
	b.box(b.shell, Vector3(2.8, 0.2, 3.4), Vector3(11.3, 0.1, 0), m["floor"])
	b.floors.append({"rect": Rect2(10, -1.7, 2.7, 3.4), "y": 0.2, "holes": []})
	b.door("hq_main", "ประตูศูนย์วิจัย", 1, 10.0, 0.0, g, 2.3, 2.5, m["orange_ext"], m["dark"])
	b.band = Decor.mat("steel")
	var trim := Decor.mat("trim")
	b.gate_in = Vector3(8.6, g, 0)
	b.gate_out = Vector3(12.9, 0.2, 0)

	# ---- ground floor
	var c := 1.5 # half width of the corridor
	b.wall(0, -c, -10, 10, g, h + 0.2, m["wall"], [[5.0, 1.3, 2.2], [-2.5, 1.1, 2.2], [-7.5, 1.1, 2.2]])
	b.wall(0, c, -4, 10, g, h + 0.2, m["wall"], [[5.5, 1.3, 2.2], [-1.5, 1.1, 2.2]])
	b.wall(1, 0.0, -12, -c, g, h + 0.2, m["wall"])
	b.wall(1, -5.0, -12, -c, g, h + 0.2, m["wall"])
	b.wall(1, 1.0, c, 12, g, h + 0.2, m["wall"])
	b.wall(1, -4.0, c, 12, g, h + 0.2, m["wall"])
	b.door("dining", "ห้องอาหารรวม", 0, -c, 5.0, g, 1.25, 2.15, m["white"], trim)
	b.door("store", "ห้องเก็บเสบียง", 0, -c, -2.5, g, 1.05, 2.15, m["white"], trim)
	b.door("medical", "ห้องพยาบาล", 0, -c, -7.5, g, 1.05, 2.15, m["white"], trim)
	b.door("lab", "ห้องทดลอง", 0, c, 5.5, g, 1.25, 2.15, m["white"], trim)
	b.door("armory", "ห้องเก็บอาวุธ", 0, c, -1.5, g, 1.05, 2.15, m["white"], trim)
	for s in [["ห้องอาหารรวม", 5.0, -c, 0.0], ["ห้องเก็บเสบียง", -2.5, -c, 0.0], ["ห้องพยาบาล", -7.5, -c, 0.0], ["ห้องทดลอง", 5.5, c, 180.0], ["ห้องเก็บอาวุธ", -1.5, c, 180.0]]:
		b.sign3d(s[0], Vector3(s[1], g + 2.5, s[2] + (0.13 if s[3] == 0.0 else -0.13)), s[3])
	b.sign3d("ขึ้นชั้น 2: ห้องทำงาน • ห้องนอน", Vector3(-8.75, g + 2.55, 2.6), 180.0, 0.0052)
	b.rooms.append_array([
		{"rect": Rect2(-10, -c, 20, 2 * c), "y": g, "name": "ศูนย์วิจัย Alpha • โถงทางเดินชั้น 1"}, {"rect": Rect2(0, -12, 10, 10.5), "y": g, "name": "ศูนย์วิจัย Alpha • ห้องอาหารรวม"},
		{"rect": Rect2(-5, -12, 5, 10.5), "y": g, "name": "ศูนย์วิจัย Alpha • ห้องเก็บเสบียง"}, {"rect": Rect2(-10, -12, 5, 10.5), "y": g, "name": "ศูนย์วิจัย Alpha • ห้องพยาบาล"},
		{"rect": Rect2(1, c, 9, 10.5), "y": g, "name": "ศูนย์วิจัย Alpha • ห้องทดลอง"}, {"rect": Rect2(-4, c, 5, 10.5), "y": g, "name": "ศูนย์วิจัย Alpha • ห้องเก็บอาวุธ"},
		{"rect": Rect2(-10, c, 6, 10.5), "y": g, "name": "ศูนย์วิจัย Alpha • โถงบันได"}, {"rect": Rect2(-10, c, 6, 10.5), "y": u, "name": "ศูนย์วิจัย Alpha • โถงบันไดชั้น 2"},
		{"rect": Rect2(-10, -c, 20, 2 * c), "y": u, "name": "ศูนย์วิจัย Alpha • โถงทางเดินชั้น 2"}, {"rect": Rect2(5, -12, 5, 10.5), "y": u, "name": "ศูนย์วิจัย Alpha • ห้องทำงานฝ่ายอุตุนิยม"},
		{"rect": Rect2(0, -12, 5, 10.5), "y": u, "name": "ศูนย์วิจัย Alpha • ห้องทำงานฝ่ายธรณี"}, {"rect": Rect2(-5, -12, 5, 10.5), "y": u, "name": "ศูนย์วิจัย Alpha • ห้องประชุม"},
		{"rect": Rect2(-10, -12, 5, 10.5), "y": u, "name": "ศูนย์วิจัย Alpha • ห้องหัวหน้าสถานี"}, {"rect": Rect2(3, c, 7, 10.5), "y": u, "name": "ศูนย์วิจัย Alpha • ห้องนอนชาย"},
		{"rect": Rect2(-4, c, 7, 10.5), "y": u, "name": "ศูนย์วิจัย Alpha • ห้องนอนหญิง"},
	])
	# the corridors and bedrooms upstairs have vinyl on the floor, like downstairs
	for q: Rect2 in [Rect2(-9.86, -1.4, 19.72, 2.8), Rect2(-7.5, 1.4, 3.4, 10.45), Rect2(-9.86, 1.4, 2.36, 1.55), Rect2(-9.86, 9.05, 2.36, 2.8), Rect2(-3.9, 1.6, 6.8, 10.25), Rect2(3.1, 1.6, 6.76, 10.25), Rect2(-9.86, -11.85, 19.72, 10.25)]:
		b.box(b.interior, Vector3(q.size.x, 0.006, q.size.y), Vector3(q.get_center().x, u + 0.001, q.get_center().y), m["floor"])

	# dining hall: two long tables, serving counter, stove
	for tz in [-5.0, -8.4]:
		Station.table(b, Vector3(5.0, g, tz), 4.6, 1.0)
		for lx in [-1.25, 1.25]:
			Station.pendant(b, Vector3(5.0 + lx, g + 1.92, tz), "orange")
		for i in range(4):
			var cx := 3.3 + i * 1.13
			Decor.chair(b.interior, Vector3(cx, g, tz - 0.70), 0.0, ["ember", "fjord"][i % 2])
			Decor.chair(b.interior, Vector3(cx, g, tz + 0.70), 180.0, ["fjord", "ember"][i % 2])
	Station.cupboards(b, Vector3(5.6, g, -11.2), 0.0, 7.0, 0.98, 0.72, "steel", "birch")
	Decor.gear(b.interior, "coffee", Vector3(2.45, g + 1.0, -11.30), Vector3.ZERO)
	Decor.gear(b.interior, "kettle", Vector3(2.92, g + 1.0, -11.12), Vector3(0, 35, 0), {"seat": "ember"})
	Station.pennants(b, Vector3(0.15, g + 2.92, -2.9), Vector3(9.8, g + 2.92, -10.2), 24)
	Station.skis(b, Vector3(0.13, g + 1.02, -9.25), 90.0, "ember", 0.0)
	Station.skis(b, Vector3(0.13, g + 1.02, -9.95), 90.0, "fjord", 0.0)
	for i in range(5):
		b.cyl(b.interior, 0.17, 0.2 + 0.05 * (i % 3), Vector3(3.5 + i * 1.1, g + 1.12, -11.25), Decor.mat(["steel", "ember", "dark"][i % 3]))
	b.prop(b.interior, "boombox", Vector3(8.6, g + 1.0, -11.2), 20.0)
	b.prop(b.interior, "modern_wooden_cabinet", Vector3(0.45, g, -9.6), 90.0, 0.9)
	b.solid(Vector3(0.6, 1.0, 1.8), Vector3(0.45, g + 0.5, -9.6))
	for x in [3.0, 7.0]:
		for z in [-4.5, -8.6]:
			Station.ceiling_light(b, Vector3(x, g + h - 0.05, z))
	b.stations.append({"id": "canteen", "pos": Vector3(5.2, g, -10.4), "r": 2.0})
	for tz in [-5.0, -8.4]: # every chair has a plate in front of it
		for i in range(4):
			for s: float in [-1.0, 1.0]:
				var cx := 3.3 + i * 1.13
				b.stations.append({"id": "seat", "kind": "sit", "pos": Vector3(cx, g, tz + s * 1.25), "r": 1.05, "place": Vector3(cx, g, tz + s * 0.65), "yaw": 180.0 if s > 0.0 else 0.0})

	# food and equipment store
	Station.rack(b, Vector3(-4.6, g, -7.0), 90.0, 8.0, 3)
	Station.rack(b, Vector3(-0.42, g, -7.6), -90.0, 6.6, 9)
	Station.climbing(b, Vector3(-0.12, g + 1.75, -3.1), -90.0)
	Station.pulk(b, Vector3(-3.95, g, -11.05), 90.0)
	b.prop(b.interior, "barrel_03", Vector3(-1.9, g, -11.35), 10.0, 1.2)
	b.prop(b.interior, "barrel_03", Vector3(-1.1, g, -11.35), 80.0, 1.2)
	b.solid(Vector3(1.75, 1.1, 0.9), Vector3(-1.5, g + 0.5, -11.35))
	Station.ceiling_light(b, Vector3(-2.5, g + h - 0.05, -6.5), false)
	b.stations.append({"id": "supply", "pos": Vector3(-2.5, g, -8.0), "r": 2.2})

	# medical room
	Station.ward_bed(b, Vector3(-9.2, g, -4.2), "ember")
	Station.ward_bed(b, Vector3(-9.2, g, -7.2), "fjord")
	for z in [-4.2, -7.2]:
		b.stations.append({"id": "hq_bed", "kind": "lie", "pos": Vector3(-8.7, g, z), "r": 1.6, "place": Vector3(-9.2, g, z), "yaw": 0.0})
	Station.bench(b, Vector3(-7.4, g, -11.3), 0.0, 4.2, 5, "clinic")
	b.prop(b.interior, "medical_box", Vector3(-5.7, g + 0.95, -11.3), 0.0, 1.3)
	Decor.box(b.interior, Vector3(0.03, 0.98, 0.98), Vector3(-5.12, g + 1.8, -6.0), "white")
	Decor.box(b.interior, Vector3(0.04, 0.70, 0.22), Vector3(-5.13, g + 1.8, -6.0), "red")
	Decor.box(b.interior, Vector3(0.04, 0.22, 0.70), Vector3(-5.13, g + 1.8, -6.0), "red")
	Station.ceiling_light(b, Vector3(-7.5, g + h - 0.05, -6.5), false)
	b.stations.append({"id": "clinic", "pos": Vector3(-7.4, g, -10.2), "r": 2.0})

	# laboratory
	Station.bench(b, Vector3(5.5, g, 11.2), 180.0, 8.2, 21, "lab")
	Station.bench(b, Vector3(5.5, g, 7.0), 0.0, 4.6, 34, "lab")
	Station.bench(b, Vector3(1.55, g, 7.4), 90.0, 5.4, 41, "lab")
	Station.ice_store(b, Vector3(9.35, g, 6.1), 3.8)
	for z in [4.4, 9.0]:
		Station.ceiling_light(b, Vector3(5.5, g + h - 0.05, z))

	# armoury
	_rack(b, m, Vector3(-3.84, g, 6.2), 90.0, ["fifty", "rifle", "shotgun", "carbine"])
	_rack(b, m, Vector3(-3.84, g, 9.4), 90.0, ["launcher", "hmg", "carbine", "pistol"])
	Station.rack(b, Vector3(0.6, g, 7.5), -90.0, 6.0, 77, true)
	b.prop(b.interior, "ammo_box", Vector3(-1.9, g, 11.3), 10.0, 2.6)
	b.prop(b.interior, "ammo_box", Vector3(-0.9, g, 11.3), -8.0, 2.6)
	b.solid(Vector3(2.2, 0.7, 0.8), Vector3(-1.4, g + 0.35, 11.3))
	Station.ceiling_light(b, Vector3(-1.5, g + h - 0.05, 6.5), false)
	b.stations.append({"id": "armory", "pos": Vector3(-2.6, g, 7.6), "r": 2.6})

	# stairs to the upper floor
	b.stairs(hole, 1, g, u, m["steel"], m["steel"])
	b.solid(Vector3(0.1, 3.0, 5.0), Vector3(-7.6, g + 1.5, 6.4))
	b.box(b.interior, Vector3(0.06, 1.7, 3.0), Vector3(-7.58, g + 0.85, 7.5), m["wall"])
	b.box(b.interior, Vector3(2.3, u - g - 0.3, 0.1), Vector3(-8.75, (u + g) * 0.5 - 0.2, 9.0), m["wall"])
	b.solid(Vector3(2.3, 2.6, 0.1), Vector3(-8.75, g + 1.3, 9.0))
	b.rail(1, -7.55, 3.0, 9.0, u, Decor.mat("steel"))
	b.rail(0, 2.95, -9.9, -7.5, u, Decor.mat("steel"))
	b.prop(b.interior, "mid_century_lounge_chair", Vector3(-5.0, g, 10.6), 200.0)
	b.prop(b.interior, "coffee_table_round_01", Vector3(-6.2, g, 10.6), 0.0, 0.8)

	# ---- upper floor
	b.wall(0, -c, -10, 10, u, h, m["wall"], [[7.5, 1.1, 2.2], [2.5, 1.1, 2.2], [-2.5, 1.1, 2.2], [-7.5, 1.1, 2.2]])
	b.wall(0, c, -4, 10, u, h, m["wall"], [[6.5, 1.1, 2.2], [-0.5, 1.1, 2.2]])
	for x in [5.0, 0.0, -5.0]:
		b.wall(1, x, -12, -c, u, h, m["wall"])
	b.wall(1, 3.0, c, 12, u, h, m["wall"])
	b.wall(1, -4.0, c, 12, u, h, m["wall"])
	for d in [["met", "ห้องทำงานฝ่ายอุตุนิยม", -c, 7.5], ["geo", "ห้องทำงานฝ่ายธรณี", -c, 2.5], ["meeting", "ห้องประชุม", -c, -2.5], ["chief", "ห้องหัวหน้าสถานี", -c, -7.5], ["men", "ห้องนอนชาย", c, 6.5], ["women", "ห้องนอนหญิง", c, -0.5]]:
		b.door(d[0], d[1], 0, d[2], d[3], u, 1.05, 2.15, m["white"], trim)
		b.sign3d(d[1], Vector3(d[3], u + 2.5, d[2] + (0.13 if d[2] < 0.0 else -0.13)), 0.0 if d[2] < 0.0 else 180.0)
	for ox in [7.5, 2.5]:
		Station.desk(b, Vector3(ox - 1.2, u, -9.6), 0.0, "scr1" if ox > 5.0 else "scr2")
		Station.desk(b, Vector3(ox + 1.3, u, -9.6), 0.0, "scr2" if ox > 5.0 else "scr1")
		Station.desk(b, Vector3(ox + 1.3, u, -5.6), 0.0, "scr3")
		for cx in [ox - 1.35, ox + 1.15]:
			Decor.gear(b.interior, "office", Vector3(cx, u, -8.80), Vector3(0, 180, 0), {"seat": "fjord"})
		Decor.gear(b.interior, "office", Vector3(ox + 1.15, u, -4.80), Vector3(0, 180, 0), {"seat": "fjord"})
		Station.still_life(Station.cupboards(b, Vector3(ox - 0.2, u, -11.55), 0.0, 3.6), 3.6, 0.86, 1 if ox > 5.0 else 3)
		Station.ceiling_light(b, Vector3(ox, u + h - 0.05, -7.0), false)
	b.solid(Vector3(1.15, 0.9, 4.4), Vector3(-2.5, u + 0.45, -7.0))
	Decor.box(b.interior, Vector3(1.42, 0.045, 3.1), Vector3(-2.5, u + 0.755, -7.0), "birch")
	Decor.box(b.interior, Vector3(0.34, 0.004, 3.3), Vector3(-2.5, u + 0.779, -7.0), "fjord")
	for s: float in [-1.0, 1.0]:
		Decor.cyl(b.interior, 0.71, 0.0445, Vector3(-2.5, u + 0.755, -7.0 + s * 1.55), "birch", Vector3.ZERO, 36)
		Decor.cyl(b.interior, 0.055, 0.70, Vector3(-2.5, u + 0.38, -7.0 + s * 1.2), "steel", Vector3.ZERO, 16)
		Decor.cyl(b.interior, 0.36, 0.03, Vector3(-2.5, u + 0.02, -7.0 + s * 1.2), "steel", Vector3.ZERO, 24)
		Station.pendant(b, Vector3(-2.5, u + 1.90, -7.0 + s * 0.95), "orange")
	Station.raft(b, Vector3(-2.5, u + h - 0.10, -7.0), 2.1, 5.2)
	Station.still_life(Station.cupboards(b, Vector3(-2.5, u, -11.58), 0.0, 3.0), 3.0, 0.86, 2)
	Decor.gear(b.interior, "coffee", Vector3(-1.42, u + 0.88, -11.60), Vector3.ZERO, {}, 0.9)
	for i in range(3):
		Decor.gear(b.interior, "office", Vector3(-3.46, u, -8.4 + i * 1.4), Vector3(0, 90, 0), {"seat": "ember"})
		Decor.gear(b.interior, "office", Vector3(-1.54, u, -8.4 + i * 1.4), Vector3(0, -90, 0), {"seat": "ember"})
	Decor.screen(b.interior, "scr2", Vector3(-0.14, u + 1.75, -8.3), 2.1, "x-")
	for x in [-4.2, -0.8]:
		Station.ceiling_light(b, Vector3(x, u + h - 0.05, -7.0), false)
	Station.desk(b, Vector3(-7.5, u, -9.4), 180.0, "", 1.9, "wood")
	for x in [-8.05, -6.95]: # for whoever has been sent for
		Decor.chair(b.interior, Vector3(x, u, -8.25), 180.0, "fjord")
	Station.sofa(b, Vector3(-9.42, u, -4.25), 90.0, 1.9, "fjord")
	b.prop(b.interior, "coffee_table_round_01", Vector3(-8.35, u, -4.25), 0.0, 0.7)
	Station.climbing(b, Vector3(-5.12, u + 1.75, -4.2), -90.0)
	Station.raft(b, Vector3(-7.5, u + h - 0.10, -9.6), 2.4, 2.6)
	b.prop(b.interior, "mid_century_lounge_chair", Vector3(-7.5, u, -10.6), 0.0)
	b.prop(b.interior, "modern_wooden_cabinet", Vector3(-9.6, u, -6.5), 90.0, 0.9)
	b.solid(Vector3(0.6, 1.0, 1.8), Vector3(-9.6, u + 0.5, -6.5))
	b.prop(b.interior, "desk_lamp_arm_01", Vector3(-8.0, u + 0.77, -9.4), 0.0)
	Station.ceiling_light(b, Vector3(-7.5, u + h - 0.05, -6.5), false)
	for i in range(4):
		b.box(b.interior, Vector3(0.5, 1.9, 0.6), Vector3(3.4, u + 0.95, 8.8 + i * 0.68), Decor.mat("birch"), true)
		b.box(b.interior, Vector3(0.5, 1.9, 0.6), Vector3(-3.6, u + 0.95, 8.8 + i * 0.68), Decor.mat("birch"), true)
	for x in [8.8, 1.84]: # six beds in the two bedrooms
		for i in range(3):
			b.stations.append({"id": "hq_bed", "kind": "lie", "pos": Vector3(x - 0.7, u, 4.2 + i * 2.9), "r": 1.75, "place": Vector3(x, u, 4.2 + i * 2.9), "yaw": -90.0})
	b.prop(b.interior, "mid_century_lounge_chair", Vector3(-5.0, u, 10.4), 200.0)

	b.lamp(Vector3(5, g + 2.7, -6.5), Color(1.0, 0.93, 0.80), 1.5, 9.5)
	b.lamp(Vector3(5.5, g + 2.7, 6.6), Color(0.90, 0.96, 1.0), 1.6, 9.5)
	b.lamp(Vector3(-5, g + 2.7, -5.5), Color(1.0, 0.95, 0.86), 1.4, 9.0)
	b.lamp(Vector3(-4.6, g + 2.7, 4.5), Color(1.0, 0.95, 0.86), 1.4, 9.5)
	b.lamp(Vector3(5, u + 2.7, -5.5), Color(1.0, 0.95, 0.86), 1.4, 9.5)
	b.lamp(Vector3(-5, u + 2.7, -5.5), Color(1.0, 0.95, 0.86), 1.4, 9.5)
	b.lamp(Vector3(5, u + 2.7, 5.5), Color(1.0, 0.86, 0.68), 1.2, 9.5)
	b.lamp(Vector3(-4.5, u + 2.7, 5.0), Color(1.0, 0.90, 0.76), 1.3, 9.5)

	# roof: snow, dome, dish
	var snow := MeshInstance3D.new()
	snow.mesh = Scenery.snow_blanket(Vector2(20.4, 24.4), 0.45, 12)
	snow.material_override = world._mat_snow
	snow.position = Vector3(0, u + h + 0.42, 0)
	b.shell.add_child(snow)

	Decor.dress_hq(b, g, u)

	# what the staff do all day. yaw 0 looks towards +z
	b.add_spot(Vector3(8.65, u, -4.85), 180.0, "sit", "เฝ้าวิทยุ")
	b.add_spot(Vector3(3.65, u, -4.85), 180.0, "sit", "ทำงานเอกสาร")
	b.add_spot(Vector3(-7.5, u, -10.40), 0.0, "sit", "ทำงานหัวหน้า")
	b.add_spot(Vector3(-4.7, g + 0.15, 5.9), 0.0, "walk", "ออกกำลังกาย")
	b.add_spot(Vector3(-5.05, g, 10.45), 200.0, "sit", "พักผ่อน")
	b.add_spot(Vector3(-3.05, g, 8.9), -90.0, "work", "ซ่อมของ")
	b.add_spot(Vector3(5.56, g, -9.05), 0.0, "sit", "กินข้าว")
	b.add_spot(Vector3(6.7, g, -4.35), 180.0, "sit", "กินข้าว")
	b.add_spot(Vector3(3.6, u, 0.5), 200.0, "idle", "ยืนพัก")
	b.add_spot(Vector3(4.43, g, -4.35), 180.0, "sit", "กินข้าว")
	b.add_spot(Vector3(5.56, g, -5.65), 0.0, "sit", "กินข้าว")
	b.add_spot(Vector3(4.43, g, -9.05), 0.0, "sit", "กินข้าว")
	b.add_spot(Vector3(6.4, g, -10.4), 180.0, "work", "ทำอาหาร")
	b.add_spot(Vector3(5.0, g, 10.35), 0.0, "work", "ทำงานทดลอง")
	b.add_spot(Vector3(6.4, g, 6.2), 0.0, "work", "ทำงานทดลอง")
	b.add_spot(Vector3(2.4, g, 7.0), -90.0, "work", "ทำงานทดลอง")
	b.add_spot(Vector3(-2.9, g, 6.2), -90.0, "work", "ตรวจปืน")
	b.add_spot(Vector3(-3.5, g, -6.0), -90.0, "work", "นับเสบียง")
	b.add_spot(Vector3(-7.4, g, -10.4), 180.0, "work", "จัดยา")
	b.add_spot(Vector3(6.15, u, -8.85), 180.0, "sit", "ทำงานเอกสาร")
	b.add_spot(Vector3(8.65, u, -8.85), 180.0, "sit", "ทำงานเอกสาร")
	b.add_spot(Vector3(3.65, u, -8.85), 180.0, "sit", "วิเคราะห์แผนที่")
	b.add_spot(Vector3(-3.4, u, -7.0), 90.0, "sit", "ประชุม")
	b.add_spot(Vector3(-1.6, u, -5.6), -90.0, "sit", "ประชุม")
	b.add_spot(Vector3(2.0, g, 0.7), 180.0, "idle", "ยืนพัก")
	b.add_spot(Vector3(-3.0, g, 0.6), 160.0, "idle", "ยืนพัก")
	b.add_spot(Vector3(8.8, u + 0.26, 7.1), -90.0, "idle", "นอนพัก", true)
	b.add_spot(Vector3(1.8, u + 0.26, 7.1), -90.0, "idle", "นอนพัก", true)

	var pts: Array = [b.gate_out, b.gate_in]
	for x in [6.8, 5.0, 2.0, -0.5, -2.5, -4.6, -7.5]:
		pts.append(Vector3(x, g, 0))
		pts.append(Vector3(x, u, 0))
	pts.append_array([
		Vector3(5.5, g, 0.6), Vector3(-1.5, g, 0.6),
		Vector3(5.0, g, -2.6), Vector3(5.0, g, -3.1), Vector3(2.2, g, -3.2), Vector3(8.2, g, -3.2), Vector3(2.2, g, -6.7), Vector3(8.2, g, -6.7), Vector3(4.43, g, -6.72), Vector3(6.7, g, -6.72), Vector3(2.2, g, -10.2), Vector3(8.2, g, -10.2), Vector3(5.2, g, -10.35),
		Vector3(-2.5, g, -2.6), Vector3(-2.5, g, -6.0), Vector3(-2.5, g, -9.8), Vector3(-7.5, g, -2.6), Vector3(-7.3, g, -6.0), Vector3(-7.3, g, -9.9),
		Vector3(5.5, g, 2.6), Vector3(5.5, g, 4.6), Vector3(2.7, g, 4.2), Vector3(8.3, g, 4.0), Vector3(2.7, g, 9.2), Vector3(5.0, g, 9.2), Vector3(8.3, g, 9.2), Vector3(8.3, g, 6.6),
		Vector3(-1.5, g, 2.6), Vector3(-1.6, g, 6.0), Vector3(-1.6, g, 9.8),
		Vector3(-8.75, g, 1.0), Vector3(-8.75, g, 2.5), Vector3(-8.75, u, 9.5), Vector3(-6.0, u, 9.7), Vector3(-6.0, u, 5.0), Vector3(-6.0, u, 1.5), Vector3(-6.0, g, 2.5), Vector3(-6.0, g, 8.5),
		Vector3(7.5, u, -0.6), Vector3(7.5, u, -2.6), Vector3(6.4, u, -4.0), Vector3(6.3, u, -7.6), Vector3(8.7, u, -7.7), Vector3(2.5, u, -0.6), Vector3(2.5, u, -2.6), Vector3(1.4, u, -4.0), Vector3(1.3, u, -7.6), Vector3(3.7, u, -7.7),
		Vector3(-8.8, u, -8.3), Vector3(-8.8, u, -10.4), Vector3(-6.0, g, 9.6),
		Vector3(-2.5, u, -2.6), Vector3(-2.5, u, -3.8), Vector3(-4.35, u, -3.8), Vector3(-0.65, u, -3.8), Vector3(-7.5, u, -2.6), Vector3(-7.5, u, -7.6),
		Vector3(6.5, u, 0.6), Vector3(6.5, u, 2.6), Vector3(6.6, u, 7.1), Vector3(-0.5, u, 0.6), Vector3(-0.5, u, 2.6), Vector3(-0.4, u, 7.1),
	])
	b.finish(pts)
	return b

# ------------------------------------------------------------------ derelict laboratory with a cellar
static func build_ruin(world: AntarcticWorld, origin: Vector3, id: String, title: String, side: float, stock: Array, seed_v: int, drop: float) -> Building:
	# The cellar sits on the ground and the snow has drifted up to the main floor above it.
	var b := Building.new()
	b.name = "Ruin_" + id
	b.title = title
	world.add_child(b)
	b.global_position = origin
	var m := materials(world, true, origin)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var lo := 0.15
	var g := 3.5
	var h := 3.0
	b.outer = Rect2(-9, -10, 18, 20)
	var hole := Rect2(-8.8, 3.0, 2.2, 5.8)
	b.floor_slab(b.outer, lo, m["floor"], [], 0.5)
	b.floor_slab(b.outer, g, m["floor"], [hole], 0.3)
	b.box(b.interior, Vector3(18, 0.05, 20), Vector3(0, g + h, 0), m["ceil"])
	b.box(b.shell, Vector3(18.6, 0.4, 20.6), Vector3(0, g + h + 0.25, 0), m["dark"])
	b.slabs.append(AABB(Vector3(-9, g + h + 0.05, -10), Vector3(18, 0.4, 20)))
	_band(b, Vector2(9.0, 10.0), g - 0.15, 0.3, m["dark"])
	var ext: Material = world._mat_station
	var gap := [[0.0, 2.4, 2.5]]
	for s: float in [-1.0, 1.0]:
		b.wall(1, s * 9.0, -10, 10, -2.4, g + 2.4, world._mat_dark_steel, [], b.shell)
		b.wall(0, s * 10.0, -9, 9, -2.4, g + 2.4, world._mat_dark_steel, [], b.shell)
		b.wall(1, s * 9.0, -10, 10, g, h + 0.1, ext, gap if s == side else [], b.shell)
		b.wall(0, s * 10.0, -9, 9, g, h + 0.1, ext, [], b.shell)
		for y in [lo, g]:
			b.wall(1, s * 8.88, -9.9, 9.9, y, h, m["wall"], gap if (s == side and y > 1.0) else [], null, 0.05)
			b.wall(0, s * 9.88, -8.9, 8.9, y, h, m["wall"], [], null, 0.05)
		for z in [-7.0, -3.8, 3.8, 7.0]:
			_window(b, m, 1, s * 9.0, z, g + 1.6, s)
	for x in [-6.0, 0.0, 6.0]:
		_window(b, m, 0, -10.0, x, g + 1.6, -1.0)
		_window(b, m, 0, 10.0, x, g + 1.6, 1.0)
	for x in [-9.0, 9.0]:
		for z in [-10.0, 10.0]:
			b.box(b.shell, Vector3(0.45, g + h + 2.0, 0.45), Vector3(x, (g + h) * 0.5 - 1.0, z), m["orange_ext"])

	# long ramp up to the entrance
	var run := 11.0
	var rr := Rect2(9.0 if side > 0.0 else -9.0 - run, -1.6, run, 3.2)
	b.stairs(rr, 0, g if side > 0.0 else drop, drop if side > 0.0 else g, m["steel"], m["orange_ext"], b.shell)
	b.fence(Vector3(run, 9.0, 0.1), Vector3(rr.get_center().x, 0.6, 1.62))
	b.fence(Vector3(run, 9.0, 0.1), Vector3(rr.get_center().x, 0.6, -1.62))
	b.door("main", "ประตู" + title, 1, side * 9.0, 0.0, g, 2.3, 2.4, m["orange_ext"], m["dark"], false)
	b.gate_in = Vector3(side * 7.6, g, 0)
	b.gate_out = Vector3(side * 20.6, drop, 0)
	b.sign3d(title, Vector3(side * 7.0, g + 2.45, 0), 90.0 * -side, 0.006, Color(1.0, 0.5, 0.4))

	# ---- main floor
	var c := 1.5
	b.wall(0, -c, -9, 9, g, h, m["wall"], [[4.5, 1.3, 2.2], [-4.5, 1.3, 2.2]])
	b.wall(0, c, -3, 9, g, h, m["wall"], [[6.0, 1.3, 2.2], [0.0, 1.3, 2.2]])
	b.wall(1, 0.0, -10, -c, g, h, m["wall"], [[-7.5, 1.3, 2.2]])
	b.wall(1, 3.0, c, 10, g, h, m["wall"])
	b.wall(1, -3.0, c, 10, g, h, m["wall"])
	# ---- cellar
	b.wall(0, -c, -9, 9, lo, h + 0.1, m["wall"], [[4.5, 1.4, 2.2], [-4.5, 1.4, 2.2]])
	b.wall(0, c, -3, 9, lo, h + 0.1, m["wall"], [[6.0, 1.3, 2.2], [0.0, 1.3, 2.2]])
	b.wall(1, 0.0, -10, -c, lo, h + 0.1, m["wall"])
	b.wall(1, 3.0, c, 10, lo, h + 0.1, m["wall"])
	b.wall(1, -3.0, c, 10, lo, h + 0.1, m["wall"])
	for d in [["office", "ห้องทำงาน", -c, 4.5, g], ["lab", "ห้องทดลอง", -c, -4.5, g], ["dorm", "ห้องนอน", c, 6.0, g], ["clinic", "ห้องพยาบาล", c, 0.0, g],
			["power", "ห้องเครื่องปั่นไฟ", -c, 4.5, lo], ["specimen", "ห้องตัวอย่างทดลอง", -c, -4.5, lo], ["armory", "คลังอาวุธ", c, 6.0, lo], ["store", "ห้องเสบียงใต้ดิน", c, 0.0, lo]]:
		b.door(d[0], d[1], 0, d[2], d[3], d[4], 1.25, 2.15, m["steel"], m["dark"])
		b.sign3d(d[1], Vector3(d[3], d[4] + 2.42, d[2] + (0.13 if d[2] < 0.0 else -0.13)), 0.0 if d[2] < 0.0 else 180.0, 0.0056, Color(1.0, 0.62, 0.42))
	b.rooms.append_array([
		{"rect": Rect2(-9, -c, 18, 3), "y": g, "name": title + " • ทางเดินชั้นบน"}, {"rect": Rect2(0, -10, 9, 8.5), "y": g, "name": title + " • ห้องทำงานร้าง"}, {"rect": Rect2(-9, -10, 9, 8.5), "y": g, "name": title + " • ห้องทดลองร้าง"},
		{"rect": Rect2(3, c, 6, 8.5), "y": g, "name": title + " • ห้องนอนร้าง"}, {"rect": Rect2(-3, c, 6, 8.5), "y": g, "name": title + " • ห้องพยาบาลร้าง"}, {"rect": Rect2(-9, c, 6, 8.5), "y": g, "name": title + " • บันไดลงใต้ดิน"},
		{"rect": Rect2(-9, -c, 18, 3), "y": lo, "name": title + " • ทางเดินใต้ดิน"}, {"rect": Rect2(0, -10, 9, 8.5), "y": lo, "name": title + " • ห้องเครื่องปั่นไฟใต้ดิน"}, {"rect": Rect2(-9, -10, 9, 8.5), "y": lo, "name": title + " • ห้องตัวอย่างทดลอง"},
		{"rect": Rect2(3, c, 6, 8.5), "y": lo, "name": title + " • คลังอาวุธใต้ดิน"}, {"rect": Rect2(-3, c, 6, 8.5), "y": lo, "name": title + " • ห้องเสบียงใต้ดิน"}, {"rect": Rect2(-9, c, 6, 8.5), "y": lo, "name": title + " • บันไดใต้ดิน"},
	])
	b.stairs(hole, 1, g, lo, m["steel"], m["orange"])
	b.solid(Vector3(0.1, 4.4, 4.6), Vector3(-6.55, lo + 2.2, 5.5))
	b.box(b.interior, Vector3(0.06, 1.5, 2.6), Vector3(-6.58, lo + 0.75, 4.4), m["wall"])
	b.box(b.interior, Vector3(2.2, 2.6, 0.1), Vector3(-7.7, lo + 1.3, 3.0), m["wall"])
	b.solid(Vector3(2.2, 2.6, 0.1), Vector3(-7.7, lo + 1.3, 3.0))
	b.rail(1, -6.55, 3.0, 8.8, g, m["orange"])
	b.rail(0, 8.85, -8.8, -6.5, g, m["orange"])

	# wreckage on the main floor
	_desk(b, m, Vector3(6.6, g, -8.6), 0.0)
	_desk(b, m, Vector3(2.4, g, -5.0), 90.0)
	_desk(b, m, Vector3(7.8, g, -4.6), 90.0)
	Decor.gear(b.interior, "chair", Vector3(5.6, g + 0.02, -6.4), Vector3(0, 40, 0), {"seat": "fjord", "white": "plate"})
	_shelf(b, m, Vector3(3.6, g, -9.55), true, 3.0, seed_v + 1, false)
	_bench(b, m, Vector3(-5.0, g, -9.3), true, 5.6, seed_v + 2)
	_bench(b, m, Vector3(-4.6, g, -5.6), true, 3.6, seed_v + 3)
	b.prop(b.interior, "modern_wooden_cabinet", Vector3(-8.6, g, -4.4), 90.0, 0.9)
	b.solid(Vector3(0.6, 1.0, 1.8), Vector3(-8.6, g + 0.5, -4.4))
	_bed(b, m, Vector3(7.8, g, 4.0), true, m["green"], true)
	_bed(b, m, Vector3(7.8, g, 8.6), true, m["red_cloth"])
	_bed(b, m, Vector3(-2.3, g, 5.0), false, m["white"])
	_bed(b, m, Vector3(2.3, g, 8.2), false, m["white"])
	b.prop(b.interior, "barrel_stove", Vector3(3.7, g, 9.2), 200.0)
	# cellar: generator, tanks with things in them, stores
	b.box(b.interior, Vector3(2.8, 1.5, 1.4), Vector3(4.6, lo + 0.75, -8.6), m["green"], true)
	b.cyl(b.interior, 0.3, 2.0, Vector3(4.6, lo + 1.7, -8.6), m["steel"], Vector3(0, 0, 90))
	b.cyl(b.interior, 0.12, 1.4, Vector3(5.7, lo + 2.2, -8.6), m["dark"])
	for i in range(3):
		b.prop(b.interior, "barrel_03", Vector3(8.2, lo, -8.8 + i * 1.0), i * 50.0, 1.25)
	b.solid(Vector3(0.9, 1.1, 3.0), Vector3(8.2, lo + 0.5, -7.8))
	for i in range(4):
		var tx := -8.0 + (i % 2) * 5.6
		var tz := -8.9 + float(i / 2) * 3.6
		var tank := b.cyl(b.interior, 0.62, 2.1, Vector3(tx, lo + 1.3, tz), m["specimen"] if i != 1 else m["frost"], Vector3.ZERO, 24)
		if i != 1: # the shape inside turns with whoever looks at it, so the tanks stay separate
			tank.set_meta("keep", true)
			tank.visibility_range_end = 40.0
		for yy in [0.13, 2.42]:
			b.cyl(b.interior, 0.74, 0.26, Vector3(tx, lo + yy, tz), m["dark"], Vector3.ZERO, 16)
		b.solid(Vector3(1.3, 2.6, 1.3), Vector3(tx, lo + 1.3, tz))
	_bench(b, m, Vector3(-5.2, lo, -9.35), true, 2.4, seed_v + 6)
	_shelf(b, m, Vector3(-2.65, lo, 6.4), false, 5.0, seed_v + 4, false)
	_shelf(b, m, Vector3(2.65, lo, 6.4), false, 5.0, seed_v + 5, false)
	_shelf(b, m, Vector3(8.6, lo, 6.0), false, 6.0, seed_v + 7, false)
	b.box(b.interior, Vector3(1.8, 0.9, 0.9), Vector3(5.2, lo + 0.45, 9.3), m["steel"], true)
	Decor.dress_ruin(b, lo, g, side, rng)
	# fallen ceiling panels
	for i in range(0):
		var y := g if i % 2 == 0 else lo
		var p := Vector3(rng.randf_range(-8.0, 8.0), y + 0.006 + i * 0.0004, rng.randf_range(-1.2, 1.2) if i % 3 else rng.randf_range(-9.0, 9.0))
		if hole.grow(0.8).has_point(Vector2(p.x, p.z)):
			continue
		b.cyl(b.interior, rng.randf_range(0.2, 0.7), 0.006, p, m["blood"], Vector3.ZERO, 10)
		if i % 4 == 1:
			b.box(b.interior, Vector3(rng.randf_range(1.0, 2.4), 0.005, 0.24), p + Vector3(0.8, 0.001, 0), m["blood"], false, Vector3(0, rng.randf_range(-30, 30), 0))
	for i in range(7):
		var y := g if i % 2 == 0 else lo
		b.box(b.interior, Vector3(0.6, 0.025, 0.6), Vector3(rng.randf_range(-7.0, 7.5), y + 0.05, rng.randf_range(-1.0, 1.0)), Decor.mat("cream"), false, Vector3(rng.randf_range(-6, 6), rng.randf() * 180.0, rng.randf_range(-6, 6)))
	for x in [-5.0, 2.0, 6.5]:
		_ceiling_light(b, m, Vector3(x, g + h - 0.06, 0))
		_ceiling_light(b, m, Vector3(x, lo + h - 0.05, 0))

	b.lamp(Vector3(4.5, g + 2.5, -0.5), Color(1.0, 0.42, 0.26), 1.3, 9.0)
	b.lamp(Vector3(-4.5, g + 2.5, -4.0), Color(0.70, 0.85, 1.0), 0.9, 9.0)
	b.lamp(Vector3(3.0, g + 2.5, 5.6), Color(1.0, 0.60, 0.35), 0.9, 8.0)
	b.lamp(Vector3(4.0, lo + 2.4, -2.0), Color(1.0, 0.14, 0.08), 1.7, 10.0)
	b.lamp(Vector3(-5.2, lo + 1.6, -6.8), Color(0.30, 1.0, 0.35), 2.0, 8.0)
	b.lamp(Vector3(2.6, lo + 2.4, 4.6), Color(1.0, 0.20, 0.10), 1.3, 9.0)

	# snow against the walls, up to the main floor
	for d in [[Vector3(-side * 9.1, -1.0, 0), 22.0, -90.0 * side, 9.0], [Vector3(0, -1.0, 10.1), 19.0, 0.0, 8.0], [Vector3(0, -1.0, -10.1), 19.0, 180.0, 8.0]]:
		var mi := MeshInstance3D.new()
		mi.mesh = Scenery.snow_drift(d[1], 3.9, d[3], int(absf(d[2])) + seed_v)
		mi.material_override = world._mat_snow
		mi.position = d[0]
		mi.rotation_degrees.y = d[2]
		b.shell.add_child(mi)
		# Too deep to wade through
		var out := Vector3(sin(deg_to_rad(d[2])), 0, cos(deg_to_rad(d[2])))
		var deep: float = d[3] * 0.62
		b.fence(Vector3(d[1] - 3.0, 12.0, deep) if absf(out.z) > 0.5 else Vector3(deep, 12.0, d[1] - 3.0), d[0] + out * deep * 0.5)
	for z in [-6.2, 6.2]:
		var mi := MeshInstance3D.new()
		mi.mesh = Scenery.snow_drift(9.5, 2.6, 6.0, int(z) + 60)
		mi.material_override = world._mat_snow
		mi.position = Vector3(side * 9.1, -1.0, z)
		mi.rotation_degrees.y = 90.0 * side
		b.shell.add_child(mi)
		b.fence(Vector3(3.7, 12.0, 6.0), mi.position + Vector3(side * 1.85, 0, 0))
	var snow := MeshInstance3D.new()
	snow.mesh = Scenery.snow_blanket(Vector2(18.4, 20.4), 0.8, seed_v)
	snow.material_override = world._mat_snow
	snow.position = Vector3(0, g + h + 0.42, 0)
	b.shell.add_child(snow)

	# things worth carrying home
	var places := [Vector3(1.0, g + 0.02, -8.9), Vector3(-6.6, g + 0.93, -9.3), Vector3(4.2, g, 5.6), Vector3(0.0, g, 9.0), Vector3(7.0, lo, -5.0), Vector3(2.2, lo, -8.8), Vector3(1.0, lo, -5.6),
		Vector3(0.0, lo, 8.8), Vector3(-0.8, lo, 9.1), Vector3(0.9, lo, 6.8), Vector3(4.6, lo + 0.9, 9.3), Vector3(5.7, lo + 0.9, 9.3), Vector3(4.0, lo, 7.8), Vector3(-5.0, lo + 0.93, -9.35)]
	for i in range(mini(stock.size(), places.size())):
		var it: Array = stock[i]
		b.add_loot("%s_%d" % [id, i], it[0], it[1], it[2], places[i], loot_model(it[0]))
	b.lairs.assign([Vector3(-4.5, g, -7.4), Vector3(5.0, g, 7.0), Vector3(0.0, g, 4.0), Vector3(-1.0, lo, -7.5), Vector3(4.5, lo, -4.0), Vector3(4.6, lo, 3.6), Vector3(-6.0, lo, -0.2)])

	var pts: Array = [b.gate_in, Vector3(side * 9.6, g, 0), Vector3(side * 19.4, drop, 0), b.gate_out]
	for y in [g, lo]:
		for x in [6.0, 4.5, 2.2, 0.0, -2.4, -4.5]:
			pts.append(Vector3(x, y, 0))
		pts.append_array([Vector3(4.5, y, -2.7), Vector3(-4.5, y, -2.7), Vector3(6.0, y, 2.7), Vector3(0.0, y, 2.7)])
	pts.append_array([
		Vector3(4.6, g, -6.8), Vector3(1.2, g, -7.5), Vector3(-1.2, g, -7.5), Vector3(4.8, g, -8.4), Vector3(-1.6, g, -4.4), Vector3(-7.6, g, -7.4), Vector3(-4.6, g, -7.5), Vector3(-7.3, g, -3.2), Vector3(5.4, g, 6.2), Vector3(4.4, g, 8.4), Vector3(0.0, g, 5.8), Vector3(0.0, g, 8.6),
		Vector3(-5.4, g, 0.6), Vector3(-7.7, g, 1.6), Vector3(-7.7, g, 2.5), Vector3(-7.7, lo, 9.3), Vector3(-5.0, lo, 9.3), Vector3(-5.0, lo, 5.0), Vector3(-5.0, lo, 1.6), Vector3(-5.0, g, 2.6), Vector3(-5.0, g, 7.5),
		Vector3(4.5, lo, -6.4), Vector3(1.6, lo, -6.4), Vector3(6.6, lo, -5.4), Vector3(-1.0, lo, -7.2), Vector3(-1.0, lo, -3.0), Vector3(-5.2, lo, -7.2), Vector3(-5.2, lo, -4.0), Vector3(6.0, lo, 5.6), Vector3(5.2, lo, 7.8), Vector3(0.0, lo, 5.6), Vector3(0.0, lo, 8.0),
	])
	b.finish(pts)
	return b

static func loot_model(type: String) -> Node3D:
	var n := Node3D.new()
	var parts: Array = []
	match type.get_slice(":", 0):
		"fuel": parts = [["metal_jerrycan", 1.3]]
		"food": parts = [["ammo_box", 2.0]]
		"parts": parts = [["metal_tool_chest", 1.1]]
		"medkit": parts = [["medical_box", 1.4]]
		"flare": parts = [["ammo_box", 1.4]]
		"ammo", "cannon": parts = [["ammo_box", 1.5]]
		"weapon":
			var g := Weapons.make_model(type.get_slice(":", 1))
			g.rotation_degrees = Vector3(0, 60, 90)
			g.position.y = 0.05
			n.add_child(g)
	for p in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = load("res://assets/props/%s.res" % p[0])
		mi.scale = Vector3.ONE * p[1]
		mi.visibility_range_end = 40.0
		n.add_child(mi)
	return n
