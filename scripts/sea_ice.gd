class_name SeaIce
extends RefCounted
## The frozen bay beside the road between Alpha and K-7, with an icebreaker working its way through it.

static func build(world: AntarcticWorld) -> void:
	var c := world.bay_centre
	var sheet := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(290, 360)
	sheet.mesh = pm
	sheet.material_override = Scenery.shader_material("res://scripts/sea_ice.gdshader", {"centre": c, "grain": load("res://assets/life/grime.webp")})
	sheet.position = Vector3(c.x, AntarcticWorld.BAY_Y, c.y)
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(sheet)
	_ship(world, Vector3(c.x + 14.0, AntarcticWorld.BAY_Y, c.y + 26.0), 158.0)

static func _mat(c: Color, rough: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

static func _ship(world: AntarcticWorld, at: Vector3, yaw: float) -> void:
	var p := Node3D.new()
	p.name = "Icebreaker"
	p.position = at
	p.rotation_degrees.y = yaw
	world.add_child(p)
	var red := _mat(Color(0.84, 0.17, 0.03), 0.5)
	var cream := _mat(Color(0.80, 0.66, 0.42))
	var white := _mat(Color(0.86, 0.87, 0.86))
	var dark := _mat(Color(0.05, 0.06, 0.07))
	var deck := _mat(Color(0.20, 0.28, 0.24), 0.9)
	# hull: cross sections from stern to bow, bow towards -z
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := [[25.0, 4.6, 3.6, 4.0], [23.5, 5.4, 4.6, 4.0], [10.0, 6.0, 5.5, 4.0], [-8.0, 6.0, 5.4, 4.2], [-16.0, 5.3, 4.2, 5.2], [-22.0, 3.7, 2.1, 5.9], [-26.0, 1.7, 0.5, 6.4], [-28.0, 0.12, 0.05, 6.7]]
	for i in range(rows.size() - 1):
		for s: float in [-1.0, 1.0]:
			var a: Array = rows[i]
			var b: Array = rows[i + 1]
			var rake: float = 2.6 * smoothstep(-14.0, -28.0, b[0])
			var rake_a: float = 2.6 * smoothstep(-14.0, -28.0, a[0])
			var q := [Vector3(s * a[2], -0.4, a[0] + rake_a), Vector3(s * b[2], -0.4, b[0] + rake), Vector3(s * a[1], a[3], a[0]), Vector3(s * b[1], b[3], b[0])]
			for v in ([0, 1, 2, 1, 3, 2] if s < 0.0 else [0, 2, 1, 1, 2, 3]):
				st.add_vertex(q[v])
	for v in [Vector3(-3.6, -0.4, 25), Vector3(-4.6, 4.0, 25), Vector3(3.6, -0.4, 25), Vector3(3.6, -0.4, 25), Vector3(-4.6, 4.0, 25), Vector3(4.6, 4.0, 25)]:
		st.add_vertex(v)
	st.generate_normals()
	world._add_mesh(p, st.commit(), Vector3.ZERO, red)
	for d in [[Vector3(10.6, 0.2, 20.5), Vector3(0, 3.55, 14.5)], [Vector3(11.0, 0.2, 13.0), Vector3(0, 3.75, -2.0)], [Vector3(9.0, 0.2, 9.0), Vector3(0, 4.7, -12.5)], [Vector3(5.0, 0.2, 6.0), Vector3(0, 5.5, -19.5)]]:
		world._add_box(p, d[0], d[1], deck)
	# accommodation block, bridge, mast and funnels
	for d in [[Vector3(9.6, 2.7, 11.5), Vector3(0, 5.4, -4.5)], [Vector3(8.8, 2.5, 9.5), Vector3(0, 8.0, -5.0)], [Vector3(8.0, 2.4, 7.0), Vector3(0, 10.4, -5.6)], [Vector3(10.6, 2.3, 4.0), Vector3(0, 12.7, -7.0)], [Vector3(3.2, 1.4, 2.6), Vector3(0, 14.5, -5.8)], [Vector3(7.0, 2.4, 5.0), Vector3(0, 5.0, 4.6)]]:
		world._add_box(p, d[0], d[1], cream)
	for d in [[Vector3(10.7, 0.8, 4.1), Vector3(0, 12.95, -7.0)], [Vector3(9.7, 0.45, 10.6), Vector3(0, 5.7, -4.5)], [Vector3(8.9, 0.45, 8.6), Vector3(0, 8.3, -5.0)], [Vector3(8.1, 0.45, 6.2), Vector3(0, 10.7, -5.6)]]:
		world._add_box(p, d[0], d[1], dark)
	for i in range(9):
		for y in [5.7, 8.3, 10.7]:
			for s: float in [-1.0, 1.0]:
				world._add_box(p, Vector3(0.3, 0.6, 0.55), Vector3(s * (4.8 if y < 6.0 else (4.42 if y < 9.0 else 4.02)), y, -9.2 + i * 1.12), cream)
	for s: float in [-1.0, 1.0]:
		world._add_box(p, Vector3(1.6, 4.4, 2.2), Vector3(s * 2.6, 10.6, 0.4), red)
		world._add_box(p, Vector3(1.7, 0.6, 2.3), Vector3(s * 2.6, 12.9, 0.4), dark)
		world._add_box(p, Vector3(1.5, 1.3, 5.0), Vector3(s * 5.2, 8.2, 1.0), red) # lifeboats
		world._add_cyl(p, 0.16, 7.5, Vector3(s * 3.6, 7.2, 23.0), cream, Vector3(16, 0, 0))
	world._add_box(p, Vector3(7.6, 0.4, 0.5), Vector3(0, 10.8, 24.0), cream)
	world._add_cyl(p, 0.22, 8.0, Vector3(0, 18.5, -5.4), white)
	world._add_box(p, Vector3(4.0, 0.2, 0.25), Vector3(0, 19.0, -5.4), white)
	world._add_box(p, Vector3(2.6, 0.35, 0.3), Vector3(0, 16.6, -6.0), white)
	world._add_cyl(p, 0.9, 1.0, Vector3(0, 16.0, -4.6), white)
	world._add_cyl(p, 0.5, 5.0, Vector3(3.6, 6.4, 12.0), cream) # deck crane
	world._add_box(p, Vector3(0.6, 0.6, 11.0), Vector3(3.6, 9.4, 15.2), cream, Vector3(-14, 0, 0))
	for i in range(5):
		world._add_box(p, Vector3(2.3, 2.1, 4.6), Vector3(-3.4 + (i % 3) * 2.6, 4.7, 11.0 + (i / 3) * 5.4), [white, red, deck, cream, white][i])
	for z in range(12):
		for s: float in [-1.0, 1.0]:
			world._add_box(p, Vector3(0.06, 0.9, 0.06), Vector3(s * 5.7, 4.4, 23.0 - z * 1.9), white)
	for s: float in [-1.0, 1.0]:
		world._add_box(p, Vector3(0.06, 0.06, 22.0), Vector3(s * 5.7, 4.85, 12.6), white)
	Scenery.merge_below(p)
