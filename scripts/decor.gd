class_name Decor
extends RefCounted
## What makes rooms look lived in, or abandoned in a hurry: pictures and notices, kitchen and laboratory gear,
## pipes, plants, hanging suits; and in the derelict places papers, claw marks, icicles and fallen ceilings.
## Everything here is merged with the rest of the building, so it costs a handful of draw calls.

const UV := {"map": Rect2(0, 0, 384, 256), "white": Rect2(384, 0, 384, 192), "cork": Rect2(768, 0, 320, 224), "photo1": Rect2(1088, 0, 224, 150), "photo2": Rect2(1312, 0, 224, 150), "period": Rect2(1536, 0, 300, 180), "exit": Rect2(384, 192, 192, 56), "flag": Rect2(576, 192, 100, 62), "label": Rect2(676, 192, 84, 62), "scr1": Rect2(1088, 150, 192, 128), "scr2": Rect2(1280, 150, 192, 128), "scr3": Rect2(1536, 180, 192, 128), "scr4": Rect2(1728, 180, 192, 128), "safety": Rect2(0, 256, 192, 270), "bear": Rect2(192, 256, 192, 270), "rack": Rect2(384, 256, 160, 320), "books": Rect2(544, 256, 224, 112), "panel": Rect2(544, 368, 224, 170), "eye": Rect2(768, 224, 140, 210), "menu": Rect2(908, 224, 176, 210), "target": Rect2(768, 434, 170, 170), "clock": Rect2(1836, 0, 150, 150), "ext": Rect2(938, 434, 110, 150), "blind": Rect2(1088, 278, 160, 160), "bio": Rect2(1248, 278, 190, 220), "hands": Rect2(0, 600, 288, 360), "claw": Rect2(290, 600, 220, 300), "splat": Rect2(512, 610, 300, 300), "graf1": Rect2(820, 620, 420, 130), "graf2": Rect2(820, 756, 420, 190), "papers": Rect2(1250, 520, 320, 320), "crack": Rect2(1576, 320, 300, 300), "frost": Rect2(1576, 630, 460, 200), "leaf": Rect2(1576, 836, 190, 180), "graf3": Rect2(1250, 850, 320, 150)}
const FACE := {"x+": Vector3(0, 90, 0), "x-": Vector3(0, -90, 0), "z+": Vector3.ZERO, "z-": Vector3(0, 180, 0), "y+": Vector3(-90, 0, 0)}

static var _m: Dictionary = {}
static var in_truck: bool = false # materials made while this is set mirror the vehicle's cabin

# colour, roughness, metal, finish
const LOOK := {
	"trim": [Color(0.66, 0.68, 0.70), 0.34, 0.25, "paint"], "birch": [Color(0.70, 0.53, 0.35), 0.46, 0.0, "wood"],
	"taupe": [Color(0.40, 0.35, 0.29), 1.0, 0.0, "cloth"], "tan": [Color(0.60, 0.45, 0.30), 1.0, 0.0, "cloth"],
	"grey": [Color(0.40, 0.40, 0.41), 1.0, 0.0, "cloth"], "pack": [Color(0.055, 0.062, 0.055), 0.9, 0.0, "cloth"],
	"yellow": [Color(0.92, 0.60, 0.04), 0.42, 0.0, "paint"], "steel": [Color(0.62, 0.64, 0.66), 0.30, 0.75, "brushed"],
	"dark": [Color(0.060, 0.064, 0.072), 0.46, 0.0, "leather"], "white": [Color(0.86, 0.865, 0.85), 0.34, 0.0, "paint"],
	"red": [Color(0.66, 0.07, 0.05), 0.28, 0.0, "paint"], "orange": [Color(0.88, 0.34, 0.06), 0.55, 0.0, "paint"],
	"navy": [Color(0.07, 0.11, 0.20), 0.85, 0.0, "cloth"], "green": [Color(0.16, 0.36, 0.24), 0.42, 0.0, "paint"],
	"olive": [Color(0.165, 0.200, 0.120), 0.50, 0.0, "paint"],
	"clay": [Color(0.55, 0.30, 0.18), 0.8, 0.0, "leather"], "cloth": [Color(0.52, 0.70, 0.74), 0.95, 0.0, "cloth"],
	"rug": [Color(0.42, 0.12, 0.11), 1.0, 0.0, "cloth"], "rug2": [Color(0.16, 0.24, 0.34), 1.0, 0.0, "cloth"],
	"cream": [Color(0.72, 0.68, 0.58), 0.95, 0.0, "cloth"], "wood": [Color(0.46, 0.28, 0.155), 0.42, 0.0, "wood"],
	"hide": [Color(0.085, 0.088, 0.095), 0.52, 0.0, "leather"], "satin": [Color(0.165, 0.185, 0.205), 0.40, 0.15, "paint"],
	"ember": [Color(0.66, 0.235, 0.055), 0.95, 0.0, "cloth"], "fjord": [Color(0.115, 0.225, 0.330), 0.95, 0.0, "cloth"],
	"gold": [Color(0.80, 0.50, 0.08), 0.20, 0.55, "brushed"], "alu": [Color(0.70, 0.72, 0.74), 0.42, 0.55, "brushed"],
	"chrome": [Color(0.80, 0.82, 0.84), 0.12, 0.95, "brushed"], "plate": [Color(0.70, 0.71, 0.70), 0.38, 0.0, "paint"],
}
const FINISH := { # relief map, repeats per metre, depth, tint in hollows and on ridges
	"paint": ["detail_leather", Vector2(5, 5), 0.10, Vector2(0.975, 1.02)],
	"wood": ["detail_wood", Vector2(0.8, 2.1), 0.22, Vector2(0.60, 1.22)],
	"cloth": ["detail_cloth", Vector2(3.2, 3.2), 0.85, Vector2(0.62, 1.16)],
	"brushed": ["detail_wood", Vector2(0.5, 7.0), 0.10, Vector2(0.86, 1.08)],
	"leather": ["detail_leather", Vector2(6, 6), 0.50, Vector2(0.80, 1.14)],
}

static func finish(look: Array, indoor: float) -> ShaderMaterial:
	var f: Array = FINISH[look[3]]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/finish.gdshader")
	m.set_shader_parameter("tint", look[0])
	m.set_shader_parameter("rough", look[1])
	m.set_shader_parameter("metal", look[2])
	m.set_shader_parameter("repeat", f[1])
	m.set_shader_parameter("relief", f[2])
	m.set_shader_parameter("shade", f[3])
	m.set_shader_parameter("indoor", indoor)
	m.set_shader_parameter("detail", load("res://assets/life/%s.webp" % f[0]))
	return m

static var _level: float = 1.0

static func set_level(v: float) -> void:
	if absf(v - _level) < 0.03 and not (v == 1.0 and _level != 1.0):
		return
	_level = v
	for k in _m:
		if _m[k] is ShaderMaterial:
			_m[k].set_shader_parameter("level", v)

static func mat(id: String) -> Material:
	var key := id + "@truck" if in_truck and LOOK.has(id) else id
	if _m.has(key):
		return _m[key]
	if LOOK.has(id):
		_m[key] = finish(LOOK[id], 2.0 if in_truck else 1.0)
		return _m[key]
	var atlas := "res://assets/life/decor.webp" if GameState.is_mobile else "res://assets/life/decor_hd.webp"
	var m := StandardMaterial3D.new()
	match id:
		"pic", "stain", "glow":
			m.albedo_texture = load(atlas)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m.roughness = 0.7
			if id == "stain":
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.roughness = 0.5
			elif id == "glow":
				m.albedo_color = Color(0.25, 0.25, 0.25)
				m.roughness = 0.25
				m.emission_enabled = true
				m.emission_texture = m.albedo_texture
				m.emission_energy_multiplier = 1.15
		"leaf":
			m.albedo_texture = load(atlas)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.4
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.7
		"shadow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.vertex_color_use_as_albedo = true
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.render_priority = -1
		"foil":
			m.albedo_color = Color(0.84, 0.83, 0.80)
			m.metallic = 0.30
			m.roughness = 0.34
			m.normal_enabled = true
			m.normal_texture = load("res://assets/pbr/snow_02/nor.jpg")
			m.normal_scale = 2.0
			m.uv1_triplanar = true
			m.uv1_scale = Vector3(2.2, 2.2, 2.2)
		"plank":
			m.albedo_color = Color(0.62, 0.50, 0.40)
			m.albedo_texture = load("res://assets/pbr/brown_planks_05/diff.jpg")
			m.roughness = 0.9
		"outside":
			var v := ShaderMaterial.new()
			v.shader = load("res://scripts/outside.gdshader")
			v.set_shader_parameter("land", load("res://assets/life/outside.webp"))
			v.set_shader_parameter("grime", load("res://assets/life/grime.webp"))
			_m[id] = v
			return v
		"core": m.albedo_color = Color(0.66, 0.85, 0.95); m.roughness = 0.08; m.emission_enabled = true; m.emission = Color(0.16, 0.38, 0.52); m.emission_energy_multiplier = 0.45
		"led": m.albedo_color = Color(0.92, 0.96, 1.0); m.emission_enabled = true; m.emission = Color(0.90, 0.95, 1.0); m.emission_energy_multiplier = 1.7
		"glass":
			m.albedo_color = Color(0.80, 0.92, 0.96, 0.30)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"liquid": m.albedo_color = Color(0.10, 0.42, 0.75); m.roughness = 0.1; m.emission_enabled = true; m.emission = Color(0.05, 0.22, 0.42); m.emission_energy_multiplier = 0.5
		"screen": m.albedo_color = Color(0.05, 0.20, 0.28); m.roughness = 0.2; m.emission_enabled = true; m.emission = Color(0.20, 0.72, 0.95); m.emission_energy_multiplier = 0.9
		"ice": m.albedo_color = Color(0.70, 0.85, 0.95); m.roughness = 0.12
		"snow": m.albedo_color = Color(0.88, 0.92, 0.97); m.roughness = 0.95
		"lens": m.albedo_color = Color(1.0, 0.93, 0.8); m.emission_enabled = true; m.emission = Color(1.0, 0.85, 0.6); m.emission_energy_multiplier = 1.6
	_m[id] = m
	return m

## Room surfaces; `ruin` 0 is spotless, 1 has been empty for years.
static func surface(part: int, origin: Vector3, levels: Vector2, tall: float, ruin: float, colours: Array, cell: float = 0.6, gloss: float = 0.4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/room.gdshader")
	m.set_shader_parameter("part", part)
	m.set_shader_parameter("origin", origin)
	m.set_shader_parameter("levels", levels)
	m.set_shader_parameter("tall", tall)
	m.set_shader_parameter("dirt", ruin)
	m.set_shader_parameter("upper", colours[0])
	m.set_shader_parameter("lower", colours[1])
	m.set_shader_parameter("stripe", colours[2])
	m.set_shader_parameter("cell", cell)
	m.set_shader_parameter("gloss", gloss)
	m.set_shader_parameter("grime", load("res://assets/life/grime.webp"))
	m.set_shader_parameter("grain", load("res://assets/life/detail_wood.webp"))
	return m

## Vehicle cabin interior surfaces (dedicated lean shader without building branches).
static func cabin_surface(part: int, levels: Vector2, tall: float, colours: Array, rugged: bool = false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/room_cabin.gdshader")
	m.set_shader_parameter("part", part)
	m.set_shader_parameter("rugged", rugged)
	m.set_shader_parameter("levels", levels)
	m.set_shader_parameter("tall", tall)
	m.set_shader_parameter("upper", colours[0])
	m.set_shader_parameter("lower", colours[1])
	m.set_shader_parameter("stripe", colours[2])
	m.set_shader_parameter("grime", load("res://assets/life/grime.webp"))
	m.set_shader_parameter("detail_wood", load("res://assets/life/detail_wood.webp"))
	m.set_shader_parameter("detail_cloth", load("res://assets/life/detail_cloth.webp"))
	m.set_shader_parameter("detail_leather", load("res://assets/life/detail_leather.webp"))
	return m

# ------------------------------------------------------------------ parts
static func _put(p: Node3D, mesh: Mesh, pos: Vector3, mt: Material, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mt
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	p.add_child(mi)
	return mi

static func box(p: Node3D, size: Vector3, pos: Vector3, id: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	if id in ["plank", "shadow"]:
		var b := BoxMesh.new()
		b.size = size
		return _put(p, b, pos, mat(id), rot)
	# upholstery is plump, everything else has a fine edge
	var soft: bool = LOOK.has(id) and LOOK[id][3] in ["cloth"] or id == "hide"
	return _put(p, Scenery.slab(size, clampf(minf(size.x, minf(size.y, size.z)) * 0.34, 0.002, 0.045) if soft else -1.0), pos, mat(id), rot)

static func cyl(p: Node3D, r: float, h: float, pos: Vector3, id: String, rot: Vector3 = Vector3.ZERO, sides: int = 12, top: float = -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if top < 0.0 else top
	c.height = h
	c.radial_segments = maxi(sides, 20) if r > 0.06 and in_truck else sides
	c.rings = 0
	return _put(p, c, pos, mat(id), rot)

static func ball(p: Node3D, size: Vector3, pos: Vector3, id: String, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 14
	s.rings = 7
	return _put(p, s, pos, mat(id), rot, size)

static func pill(p: Node3D, r: float, h: float, pos: Vector3, id: String, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 3
	return _put(p, c, pos, mat(id), rot, scl)

## A picture from the atlas on a wall, a screen or the floor. `face`: which way it looks.
static func pic(p: Node3D, id: String, pos: Vector3, w: float, face: String, kind: String = "pic", tilt: float = 0.0, h: float = 0.0, frame: String = "") -> void:
	var r: Rect2 = UV[id]
	if h == 0.0:
		h = w * r.size.y / r.size.x
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var x := w * 0.5
	var y := h * 0.5
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-x, y, 0), Vector3(x, y, 0), Vector3(x, -y, 0), Vector3(-x, -y, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var u0 := (r.position + Vector2.ONE) / Vector2(2048, 1024)
	var u1 := (r.end - Vector2.ONE) / Vector2(2048, 1024)
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([u0, Vector2(u1.x, u0.y), u1, Vector2(u0.x, u1.y)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var basis := Basis.from_euler(FACE[face] * PI / 180.0) * Basis(Vector3.BACK, deg_to_rad(tilt))
	var mi := _put(p, mesh, Vector3.ZERO, mat(kind))
	mi.transform = Transform3D(basis, pos + basis.z * 0.012)
	if frame != "":
		_put(p, Scenery.slab(Vector3(w + 0.07, h + 0.07, 0.022)), Vector3.ZERO, mat(frame)).transform = Transform3D(basis, pos - basis.z * 0.0)

static func screen(p: Node3D, id: String, pos: Vector3, w: float, face: String, on: bool = true) -> void:
	# A flat monitor or television
	var r: Rect2 = UV[id]
	var h := w * r.size.y / r.size.x
	var basis := Basis.from_euler(FACE[face] * PI / 180.0)
	_put(p, Scenery.slab(Vector3(w + 0.05, h + 0.05, 0.04)), Vector3.ZERO, mat("dark")).transform = Transform3D(basis, pos)
	if on:
		pic(p, id, pos + basis.z * 0.012, w, face, "glow")

static func desk_screen(p: Node3D, id: String, pos: Vector3, face: String, on: bool = true) -> void:
	screen(p, id, pos + Vector3(0, 0.30, 0), 0.54, face, on)
	box(p, Vector3(0.05, 0.14, 0.05), pos + Vector3(0, 0.07, 0), "dark")
	box(p, Vector3(0.24, 0.015, 0.2), pos + Vector3(0, 0.01, 0), "dark")

static func plant(p: Node3D, pos: Vector3, s: float = 1.0) -> void:
	cyl(p, 0.13 * s, 0.30 * s, pos + Vector3(0, 0.15 * s, 0), "clay", Vector3.ZERO, 12, 0.18 * s)
	cyl(p, 0.16 * s, 0.02, pos + Vector3(0, 0.29 * s, 0), "dark")
	for i in range(3):
		pic_free(p, "leaf", pos + Vector3(0, 0.74 * s, 0), 0.95 * s, i * 60.0 + 15.0)

static func pic_free(p: Node3D, id: String, pos: Vector3, w: float, yaw: float) -> void:
	pic(p, id, Vector3.ZERO, w, "z+", "leaf")
	var mi: MeshInstance3D = p.get_child(p.get_child_count() - 1)
	mi.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), pos)

static func radiator(p: Node3D, pos: Vector3, along_x: bool) -> void:
	for i in range(9):
		var o := (i - 4) * 0.13
		box(p, Vector3(0.09, 0.55, 0.09) if along_x else Vector3(0.09, 0.55, 0.09), pos + (Vector3(o, 0.38, 0) if along_x else Vector3(0, 0.38, o)), "white")
	for y in [0.16, 0.60]:
		cyl(p, 0.025, 1.2, pos + Vector3(0, y, 0), "white", Vector3(0, 0, 90) if along_x else Vector3(90, 0, 0), 8)

static func suit_on_hook(p: Node3D, pos: Vector3, face: String, col: String = "orange") -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees = FACE[face]
	n.scale = Vector3(0.88, 0.94, 0.80)
	p.add_child(n)
	pill(n, 0.20, 0.74, Vector3(0, -0.36, 0.13), col, Vector3.ZERO, Vector3(1, 1, 0.55))
	pill(n, 0.205, 0.46, Vector3(0, -0.16, 0.13), "navy", Vector3.ZERO, Vector3(1.08, 0.75, 0.58))
	for s in [-1.0, 1.0]:
		pill(n, 0.075, 0.66, Vector3(s * 0.25, -0.40, 0.12), "navy" if col == "orange" else col, Vector3(0, 0, s * 7.0))
		pill(n, 0.10, 0.80, Vector3(s * 0.10, -0.98, 0.12), col, Vector3(0, 0, s * 1.5))
		box(n, Vector3(0.11, 0.10, 0.27), Vector3(s * 0.12, -1.60, 0.16), "dark")
		box(n, Vector3(0.11, 0.18, 0.12), Vector3(s * 0.12, -1.50, 0.10), "dark")
	box(n, Vector3(0.30, 0.04, 0.226), Vector3(0, -0.40, 0.13), "steel")
	box(n, Vector3(0.05, 0.05, 0.12), Vector3(0, 0.05, 0.06), "steel")

static func extinguisher(p: Node3D, pos: Vector3, face: String) -> void:
	var basis := Basis.from_euler(FACE[face] * PI / 180.0)
	cyl(p, 0.075, 0.42, pos + Vector3(0, 0.75, 0) + basis.z * 0.10, "red")
	cyl(p, 0.03, 0.10, pos + Vector3(0, 1.00, 0) + basis.z * 0.10, "dark")
	pic(p, "ext", pos + Vector3(0, 1.62, 0), 0.24, face)

static func pipes(p: Node3D, a: Vector3, b: Vector3, n: int = 2) -> void:
	# Along the ceiling, with brackets
	var along_x := absf(b.x - a.x) > absf(b.z - a.z)
	var l := a.distance_to(b)
	var side := Vector3(0, 0, 0.15) if along_x else Vector3(0.15, 0, 0)
	for i in range(n):
		cyl(p, 0.055 - i * 0.015, l, (a + b) * 0.5 + side * i, ["steel", "red", "white"][i % 3], Vector3(0, 0, 90) if along_x else Vector3(90, 0, 0), 10)
	for i in range(int(l / 2.4) + 1):
		var q := a.lerp(b, (i + 0.3) / (int(l / 2.4) + 1.0)) + side * (n - 1) * 0.5
		box(p, Vector3(0.05, 0.16, 0.15 * n + 0.06) if along_x else Vector3(0.15 * n + 0.06, 0.16, 0.05), q + Vector3(0, 0.02, 0), "dark")

## Furniture and equipment made for the station (tools/life/furniture.py). `as_`: what to put in place of a material,
## above all the colour of the upholstery, which is called "seat".
static func gear(p: Node3D, what: String, pos: Vector3, rot: Vector3 = Vector3.ZERO, as_: Dictionary = {}, s: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/props/st_%s.res" % what)
	for i in range(mi.mesh.get_surface_count()):
		var n: String = (mi.mesh as ArrayMesh).surface_get_name(i)
		mi.set_surface_override_material(i, mat(as_.get(n, "navy" if n == "seat" else n)))
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = Vector3.ONE * s
	p.add_child(mi)
	return mi

static func chair(p: Node3D, pos: Vector3, yaw: float = 0.0, cloth: String = "ember") -> void:
	gear(p, "chair", pos, Vector3(0, yaw, 0), {"seat": cloth})

static func stool(p: Node3D, pos: Vector3) -> void:
	gear(p, "stool", pos, Vector3(0, pos.x * 90.0, 0))

static func icicles(p: Node3D, rng: RandomNumberGenerator, a: Vector3, b: Vector3, n: int) -> void:
	for i in range(n):
		var l := rng.randf_range(0.10, 0.55)
		cyl(p, 0.0, l, a.lerp(b, rng.randf()) - Vector3(0, l * 0.5, 0), "ice", Vector3.ZERO, 5, l * 0.075)

static func cable(p: Node3D, a: Vector3, l: float, lean: float, yaw: float) -> void:
	var at := a
	var dir := Vector3(0, -1, 0)
	for i in range(4):
		dir = dir.rotated(Vector3.RIGHT.rotated(Vector3.UP, yaw), lean)
		var to := at + dir * l * 0.25
		var c := cyl(p, 0.013, l * 0.26, (at + to) * 0.5, "dark", Vector3.ZERO, 5)
		c.transform.basis = Basis(Quaternion(Vector3.DOWN, dir))
		at = to

static func tossed(p: Node3D, prop: String, pos: Vector3, rot: Vector3, s: float = 1.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/props/%s.res" % prop)
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = Vector3.ONE * s
	p.add_child(mi)

## Soft darkness where walls and furniture meet the floor. rects: [Rect2, height, strength]
static func contact_shadows(p: Node3D, rects: Array, clip: Rect2) -> void:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	for r in rects:
		var a: Rect2 = (r[0] as Rect2).grow(-0.05)
		var b: Rect2 = (r[0] as Rect2).grow(0.34)
		var y: float = r[1]
		var k := v.size()
		for q: Vector2 in [a.position, Vector2(a.end.x, a.position.y), a.end, Vector2(a.position.x, a.end.y)]:
			v.append(Vector3(clampf(q.x, clip.position.x, clip.end.x), y, clampf(q.y, clip.position.y, clip.end.y)))
			c.append(Color(0, 0, 0, r[2]))
		for q: Vector2 in [b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)]:
			v.append(Vector3(clampf(q.x, clip.position.x, clip.end.x), y, clampf(q.y, clip.position.y, clip.end.y)))
			c.append(Color(0, 0, 0, 0))
		for t in [[0, 1, 2], [0, 2, 3], [4, 5, 1], [4, 1, 0], [5, 6, 2], [5, 2, 1], [6, 7, 3], [6, 3, 2], [7, 4, 0], [7, 0, 3]]:
			for q in t:
				ix.append(k + q)
	if v.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := _put(p, mesh, Vector3.ZERO, mat("shadow"))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ------------------------------------------------------------------ the research centre
static func dress_hq(b: Building, g: float, u: float) -> void:
	var p := b.interior
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# corridor, ground floor
	pic(p, "map", Vector3(1.3, g + 1.65, -1.4), 1.6, "z+", "pic", 0, 0, "wood")
	pic(p, "cork", Vector3(8.0, g + 1.62, -1.4), 1.4, "z+")
	pic(p, "bear", Vector3(-5.0, g + 1.65, -1.4), 0.62, "z+", "pic", 0, 0, "dark")
	pic(p, "clock", Vector3(-0.35, g + 2.35, -1.4), 0.36, "z+", "pic", 0, 0, "dark")
	pic(p, "safety", Vector3(8.4, g + 1.65, 1.4), 0.62, "z-", "pic", 0, 0, "dark")
	pic(p, "exit", Vector3(9.84, g + 2.78, 0), 0.62, "x-", "glow")
	pic(p, "photo2", Vector3(-9.855, g + 1.7, 0), 1.6, "x+", "pic", 0, 0, "wood")
	extinguisher(p, Vector3(3.5, g, -1.4), "z+")
	extinguisher(p, Vector3(-3.1, u, 1.4), "z-")
	_corridor(p, g, [[5.0, -1], [-2.5, -1], [-7.5, -1], [5.5, 1], [-1.5, 1]])
	_corridor(p, u, [[7.5, -1], [2.5, -1], [-2.5, -1], [-7.5, -1], [6.5, 1], [-0.5, 1]])
	for i in range(4):
		suit_on_hook(p, Vector3(1.6 + i * 0.58, g + 1.98, 1.4), "z-", ["orange", "orange", "red", "orange"][i])
	box(p, Vector3(2.5, 0.09, 0.04), Vector3(2.47, g + 2.03, 1.375), "birch")
	Station.boot_bench(b, Vector3(2.47, g, 1.20), 2.5, 4)
	Station.skis(b, Vector3(2.72, g + 0.06, -1.36), 0.0, "ember")
	Station.skis(b, Vector3(-4.02, g + 0.06, -1.36), 0.0, "fjord")
	box(p, Vector3(1.5, 0.012, 1.7), Vector3(8.95, g + 0.006, 0), "dark") # door mat
	plant(p, Vector3(-9.4, g, -1.0), 1.15)
	# dining hall
	pic(p, "menu", Vector3(0.1, g + 1.7, -4.1), 0.95, "x+", "pic", 0, 0, "wood")
	pic(p, "photo1", Vector3(0.1, g + 1.75, -6.9), 1.5, "x+", "pic", 0, 0, "wood")
	screen(p, "scr2", Vector3(8.2, g + 1.95, -1.65), 1.3, "z-")
	box(p, Vector3(0.82, 1.9, 0.72), Vector3(1.15, g + 0.95, -11.42), "white")
	box(p, Vector3(0.83, 0.012, 0.73), Vector3(1.15, g + 1.25, -11.42), "dark")
	for y in [0.95, 1.5]:
		box(p, Vector3(0.03, 0.35, 0.04), Vector3(1.46, g + y, -11.04), "steel")
	b.solid(Vector3(0.82, 1.9, 0.72), Vector3(1.15, g + 0.95, -11.42))
	box(p, Vector3(1.7, 0.42, 0.75), Vector3(5.0, g + 2.25, -11.46), "steel")
	cyl(p, 0.17, 0.8, Vector3(5.0, g + 2.8, -11.55), "steel")
	for i in range(6): # pans on a rail
		cyl(p, 0.10 + 0.02 * (i % 3), 0.035, Vector3(3.72 + i * 0.27 if i < 2 else 5.4 + i * 0.27 - 0.4, g + 1.62, -11.78), "dark", Vector3(90, 0, 0))
	box(p, Vector3(0.52, 0.30, 0.38), Vector3(9.35, g + 1.16, -11.3), "steel") # microwave
	pic(p, "scr1", Vector3(9.28, g + 1.16, -11.105), 0.30, "z+", "glow")
	for i in range(9):
		var q := 3.1 + (i % 5) * 0.95
		cyl(p, 0.028, 0.15, Vector3(q, g + 0.86, -5.02 if i < 5 else -8.42), ["red", "green", "clay"][i % 3], Vector3.ZERO, 8, 0.016)
	for tz in [-5.0, -8.4]: # a hot plate at every chair
		for i in range(8):
			var c := Vector3(3.3 + (i % 4) * 1.13, g + 0.79, tz + (0.27 if i < 4 else -0.27))
			cyl(p, 0.135, 0.016, c + Vector3(0, 0.008, 0), "white", Vector3.ZERO, 18)
			ball(p, Vector3(0.13, 0.075, 0.12), c + Vector3(-0.045, 0.03, 0), "plate") # rice
			ball(p, Vector3(0.11, 0.045, 0.13), c + Vector3(0.05, 0.022, 0.01), ["orange", "clay", "yellow", "green"][posmod(i * 3 + int(tz), 4)]) # curry
			for k in range(3):
				ball(p, Vector3(0.03, 0.022, 0.03), c + Vector3(0.02 + k * 0.03, 0.048, -0.03 + 0.03 * (k % 2)), ["green", "red", "birch"][k])
			cyl(p, 0.034, 0.10, c + Vector3(0.19, 0.05, 0.02), ["navy", "red", "white", "green"][i % 4], Vector3.ZERO, 12)
		for x in [3.85, 6.1]: # a pot of soup and a basket of bread to share
			cyl(p, 0.11, 0.11, Vector3(x, g + 0.845, tz), "steel", Vector3.ZERO, 16)
			cyl(p, 0.10, 0.01, Vector3(x, g + 0.900, tz), "orange", Vector3.ZERO, 16)
			cyl(p, 0.12, 0.06, Vector3(x + 0.95, g + 0.82, tz), "birch", Vector3.ZERO, 14, 0.14)
			for k in range(4):
				pill(p, 0.032, 0.13, Vector3(x + 0.89 + k * 0.04, g + 0.87, tz - 0.02 + 0.03 * (k % 2)), "tan", Vector3(90, 25 * k, 0))
	for i in range(4): # trays on the serving counter
		var c := Vector3(3.5 + i * 1.2, g + 1.02, -10.98)
		box(p, Vector3(0.42, 0.03, 0.26), c, "steel")
		for k in range(6):
			ball(p, Vector3(0.10, 0.07, 0.09), c + Vector3(-0.13 + (k % 3) * 0.13, 0.04, -0.055 + 0.11 * (k / 3)), ["orange", "clay", "green", "tan"][i])
	for z in [-5.0, -8.4]:
		box(p, Vector3(0.15, 0.10, 0.10), Vector3(6.65, g + 0.84, z), "white")
		ball(p, Vector3(0.36, 0.13, 0.36), Vector3(4.05, g + 0.84, z), "wood")
		for k in range(5):
			ball(p, Vector3(0.09, 0.09, 0.09), Vector3(4.05 + cos(k * 1.3) * 0.09, g + 0.90, z + sin(k * 1.3) * 0.09), ["red", "green", "orange"][k % 3])
	cyl(p, 0.17, 0.95, Vector3(0.38, g + 0.48, -2.2), "white") # water cooler
	cyl(p, 0.14, 0.42, Vector3(0.38, g + 1.16, -2.2), "ice")
	b.solid(Vector3(0.36, 1.3, 0.36), Vector3(0.38, g + 0.65, -2.2))
	plant(p, Vector3(9.4, g, -2.1), 1.25)
	radiator(p, Vector3(9.78, g, -6.5), false)
	radiator(p, Vector3(9.78, g, -3.6), false)
	pipes(p, Vector3(0.3, g + 2.95, -10.9), Vector3(9.7, g + 2.95, -10.9), 2)
	# store
	for y in [0.98, 1.60]:
		for i in range(6):
			pic(p, "label", Vector3(-4.35, g + y, -10.4 + i * 1.3), 0.20, "x+")
			if i < 5:
				pic(p, "label", Vector3(-0.67, g + y, -10.4 + i * 1.3), 0.20, "x-")
	pic(p, "label", Vector3(-2.5, g + 1.75, -11.855), 1.1, "z+", "pic", 0, 0, "dark")
	for i in range(5):
		ball(p, Vector3(0.62, 0.30, 0.42), Vector3(-4.25 + (i % 2) * 0.12, g + 0.14 + (i / 2) * 0.25, -2.05 - (i % 2) * 0.45), "cream", Vector3(0, i * 23.0, 0))
	b.solid(Vector3(0.7, 0.8, 0.95), Vector3(-4.3, g + 0.4, -2.25))
	# medical room
	for i in range(11):
		cyl(p, 0.075, 1.75, Vector3(-9.78 + i * 0.13, g + 1.15, -5.7 + (0.03 if i % 2 else -0.03)), "cloth", Vector3.ZERO, 8)
	cyl(p, 0.015, 1.7, Vector3(-9.05, g + 2.06, -5.7), "steel", Vector3(0, 0, 90), 6)
	b.solid(Vector3(1.45, 1.9, 0.14), Vector3(-9.13, g + 1.0, -5.7))
	cyl(p, 0.013, 1.9, Vector3(-8.5, g + 0.95, -8.42), "steel", Vector3.ZERO, 6)
	cyl(p, 0.17, 0.03, Vector3(-8.5, g + 0.02, -8.42), "steel")
	box(p, Vector3(0.14, 0.22, 0.05), Vector3(-8.5, g + 1.75, -8.42), "ice")
	screen(p, "scr4", Vector3(-9.80, g + 1.55, -4.2), 0.50, "x+")
	screen(p, "scr4", Vector3(-9.80, g + 1.55, -7.2), 0.50, "x+")
	pic(p, "eye", Vector3(-5.1, g + 1.65, -3.5), 0.52, "x-", "pic", 0, 0, "white")
	box(p, Vector3(0.42, 1.85, 1.1), Vector3(-5.33, g + 0.93, -8.6), "white")
	box(p, Vector3(0.02, 1.0, 0.98), Vector3(-5.55, g + 1.3, -8.6), "ice")
	b.solid(Vector3(0.42, 1.85, 1.1), Vector3(-5.33, g + 0.93, -8.6))
	stool(p, Vector3(-8.2, g, -2.5))
	pic(p, "safety", Vector3(-9.3, g + 1.65, -1.6), 0.5, "z-", "pic", 0, 0, "white")
	# laboratory
	pic(p, "period", Vector3(5.0, g + 1.85, 11.855), 1.65, "z-", "pic", 0, 0, "wood")
	pic(p, "white", Vector3(1.1, g + 1.85, 7.4), 2.3, "x+", "pic", 0, 0, "steel")
	for d in [[Vector3(3.9, g + 0.93, 7.0), "z-", "scr1"], [Vector3(6.6, g + 0.93, 11.45), "z-", "scr3"], [Vector3(1.4, g + 0.93, 5.4), "x+", "scr1"]]:
		desk_screen(p, d[2], d[0], d[1])
	for q in [Vector3(4.6, g, 7.95), Vector3(6.4, g, 7.9), Vector3(3.2, g, 10.35), Vector3(7.6, g, 10.4)]:
		stool(p, q)
	for z in [2.0, 2.65]:
		box(p, Vector3(0.72, 1.95, 0.60), Vector3(9.48, g + 0.98, z), "dark")
		pic(p, "rack", Vector3(9.12, g + 1.0, z), 0.52, "x-", "glow", 0, 1.8)
	b.solid(Vector3(0.72, 1.95, 1.25), Vector3(9.48, g + 0.98, 2.32))
	for i in range(3):
		var q := Vector3(1.32 + i * 0.30, g, 2.0)
		cyl(p, 0.115, 1.25, q + Vector3(0, 0.63, 0), ["green", "orange", "steel"][i])
		ball(p, Vector3(0.23, 0.2, 0.23), q + Vector3(0, 1.26, 0), ["green", "orange", "steel"][i])
		cyl(p, 0.03, 0.14, q + Vector3(0, 1.40, 0), "steel", Vector3.ZERO, 6)
	b.solid(Vector3(0.95, 1.4, 0.3), Vector3(1.62, g + 0.7, 2.0))
	box(p, Vector3(1.5, 0.08, 0.72), Vector3(8.7, g + 1.95, 11.2), "white") # fume cupboard
	for x in [7.98, 9.42]:
		box(p, Vector3(0.05, 1.0, 0.72), Vector3(x, g + 1.44, 11.2), "white")
	box(p, Vector3(1.4, 0.42, 0.02), Vector3(8.7, g + 1.7, 10.86), "ice")
	cyl(p, 0.14, 1.0, Vector3(8.7, g + 2.5, 11.35), "steel")
	radiator(p, Vector3(9.78, g, 9.4), false)
	pipes(p, Vector3(1.4, g + 2.95, 9.3), Vector3(9.7, g + 2.95, 9.3), 3)
	# armoury
	pic(p, "target", Vector3(-0.25, g + 1.7, 11.855), 0.9, "z-")
	pic(p, "bear", Vector3(-3.1, g + 1.65, 1.6), 0.6, "z+", "pic", 0, 0, "dark")
	box(p, Vector3(0.5, 1.9, 1.5), Vector3(-3.6, g + 0.95, 3.1), "green")
	for i in range(4):
		box(p, Vector3(0.01, 1.8, 0.012), Vector3(-3.345, g + 0.95, 2.36 + i * 0.5), "dark")
		if i < 3:
			box(p, Vector3(0.02, 0.10, 0.03), Vector3(-3.34, g + 1.0, 2.78 + i * 0.5), "steel")
	b.solid(Vector3(0.5, 1.9, 1.5), Vector3(-3.6, g + 0.95, 3.1))
	# hall by the stairs: running machine, weights, somewhere to sit
	box(p, Vector3(0.78, 0.13, 1.75), Vector3(-4.7, g + 0.075, 6.0), "dark")
	box(p, Vector3(0.52, 0.012, 1.6), Vector3(-4.7, g + 0.147, 6.0), "navy")
	for s in [-0.36, 0.36]:
		cyl(p, 0.025, 1.15, Vector3(-4.7 + s, g + 0.65, 6.86), "steel", Vector3.ZERO, 8)
		cyl(p, 0.022, 0.6, Vector3(-4.7 + s, g + 1.05, 6.6), "steel", Vector3(90, 0, 0), 8)
	box(p, Vector3(0.78, 0.32, 0.06), Vector3(-4.7, g + 1.28, 6.88), "dark")
	pic(p, "scr3", Vector3(-4.7, g + 1.28, 6.85), 0.36, "z-", "glow")
	b.solid(Vector3(0.8, 1.4, 0.2), Vector3(-4.7, g + 0.7, 6.9))
	box(p, Vector3(1.3, 0.06, 0.34), Vector3(-4.75, g + 0.46, 8.3), "navy")
	for s in [-0.5, 0.5]:
		box(p, Vector3(0.05, 0.44, 0.3), Vector3(-4.75 + s, g + 0.22, 8.3), "steel")
	for i in range(3):
		for s in [-0.12, 0.12]:
			cyl(p, 0.075, 0.09, Vector3(-4.65 + i * 0.22, g + 0.56, 8.3 + s), "dark", Vector3(90, 0, 0), 8)
		cyl(p, 0.018, 0.3, Vector3(-4.65 + i * 0.22, g + 0.56, 8.3), "steel", Vector3(90, 0, 0), 6)
	b.solid(Vector3(1.3, 0.6, 0.36), Vector3(-4.75, g + 0.3, 8.3))
	pic(p, "photo2", Vector3(-4.1, g + 1.75, 4.2), 1.4, "x-", "pic", 0, 0, "wood")
	box(p, Vector3(2.6, 0.012, 1.9), Vector3(-5.7, g + 0.007, 10.6), "rug")
	box(p, Vector3(2.3, 0.004, 1.6), Vector3(-5.7, g + 0.015, 10.6), "cream")
	box(p, Vector3(2.1, 0.004, 1.4), Vector3(-5.7, g + 0.018, 10.6), "rug")
	plant(p, Vector3(-4.4, g, 11.5), 1.3)
	_bookcase(b, Vector3(-7.4, g, 11.66), 1.5)
	# ---- upper corridor
	pic(p, "photo1", Vector3(5.0, u + 1.65, -1.4), 1.3, "z+", "pic", 0, 0, "wood")
	pic(p, "photo2", Vector3(0.0, u + 1.65, -1.4), 1.3, "z+", "pic", 0, 0, "wood")
	pic(p, "cork", Vector3(-5.0, u + 1.6, -1.4), 1.3, "z+")
	pic(p, "flag", Vector3(3.0, u + 1.75, 1.4), 1.1, "z-", "pic", 0, 0, "wood")
	pic(p, "clock", Vector3(8.9, u + 1.9, 1.4), 0.36, "z-", "pic", 0, 0, "dark")
	plant(p, Vector3(9.45, u, -1.05), 1.2)
	plant(p, Vector3(9.45, u, 1.05), 1.2)
	# offices
	pic(p, "map", Vector3(5.1, u + 1.7, -6.2), 2.2, "x+", "pic", 0, 0, "wood")
	pic(p, "white", Vector3(0.1, u + 1.7, -6.4), 2.4, "x+", "pic", 0, 0, "steel")
	box(p, Vector3(0.62, 0.42, 0.30), Vector3(9.18, u + 0.98, -5.78), "dark") # the radio
	pic(p, "panel", Vector3(9.18, u + 0.98, -5.63), 0.52, "z+", "pic", 0, 0.38)
	cyl(p, 0.012, 0.28, Vector3(8.95, u + 0.91, -5.42), "dark", Vector3(20, 0, 0), 6)
	ball(p, Vector3(0.07, 0.07, 0.07), Vector3(8.95, u + 1.05, -5.37), "steel")
	cyl(p, 0.008, 0.9, Vector3(9.4, u + 1.6, -5.85), "steel", Vector3.ZERO, 5)
	for z in [-2.35, -2.98]:
		box(p, Vector3(0.70, 1.95, 0.60), Vector3(9.49, u + 0.98, z), "dark")
		pic(p, "rack", Vector3(9.14, u + 1.0, z), 0.52, "x-", "glow", 0, 1.8)
	b.solid(Vector3(0.70, 1.95, 1.25), Vector3(9.49, u + 0.98, -2.66))
	for x in [6.3, 1.3]:
		plant(p, Vector3(x - 0.9, u, -2.0), 1.0)
	# meeting room and the chief's office
	pic(p, "white", Vector3(-4.9, u + 1.7, -7.0), 2.6, "x+", "pic", 0, 0, "steel")
	pic(p, "map", Vector3(-0.1, u + 1.7, -4.5), 1.7, "x-", "pic", 0, 0, "birch")
	for i in range(5):
		cyl(p, 0.035, 0.09, Vector3(-2.9 + (i % 2) * 0.8, u + 0.83, -8.6 + i * 0.8), ["white", "clay", "navy"][i % 3], Vector3.ZERO, 8)
		pic(p, "label", Vector3(-2.75 + (i % 2) * 0.5, u + 0.79, -8.3 + i * 0.75), 0.24, "y+", "pic", 90.0 * (i % 2) + 8.0)
	pic(p, "map", Vector3(-5.1, u + 1.7, -7.8), 1.9, "x-", "pic", 0, 0, "wood")
	pic(p, "flag", Vector3(-9.855, u + 1.8, -9.6), 1.3, "x+", "pic", 0, 0, "wood")
	pic(p, "photo1", Vector3(-9.3, u + 1.7, -1.6), 0.9, "z-", "pic", 0, 0, "wood")
	_bookcase(b, Vector3(-5.9, u, -11.66), 1.4)
	box(p, Vector3(3.4, 0.012, 2.8), Vector3(-7.5, u + 0.007, -9.8), "rug")
	box(p, Vector3(3.1, 0.004, 2.5), Vector3(-7.5, u + 0.015, -9.8), "cream")
	box(p, Vector3(2.9, 0.004, 2.3), Vector3(-7.5, u + 0.018, -9.8), "rug")
	plant(p, Vector3(-9.4, u, -2.2), 1.2)
	# bedrooms
	for room in [[9.86, 3.1, 7.45], [2.9, -3.9, 0.45]]: # wall behind the beds, wall with the desks, beside the door
		var wx: float = room[0]
		var dx: float = room[1]
		for i in range(3):
			_single_bed(b, Vector3(wx - 1.06, u, 4.2 + i * 2.9))
		_desk_unit(b, Vector3(dx, u, 3.95))
		_backpack(p, Vector3(float(room[2]) + 0.32, u, 1.95))
		b.solid(Vector3(0.5, 0.9, 0.45), Vector3(float(room[2]) + 0.32, u + 0.45, 1.95))
		pic(p, "photo1", Vector3(dx, u + 1.75, 6.3), 0.95, "x+", "pic", 0, 0, "white")
		pic(p, "photo2" if dx > 0.0 else "bear", Vector3(dx, u + 1.75, 7.6), 0.75, "x+", "pic", 0, 0, "white")
		for x in [2.05, 4.35]: # light strips
			box(p, Vector3(0.10, 0.04, 2.9), Vector3(dx + x, u + 3.10, 4.4), "lens")
			box(p, Vector3(0.10, 0.04, 2.9), Vector3(dx + x, u + 3.10, 9.0), "lens")
		var at := Vector3(dx + 2.6, u + 0.010, 6.6) # ribbed rug
		box(p, Vector3(1.7, 0.012, 3.6), at, "taupe")
		for i in range(26):
			box(p, Vector3(1.62, 0.010, 0.05), at + Vector3(0, 0.006, -1.69 + i * 0.135), "cream")
		for k in range(3): # hooks by the door
			ball(p, Vector3(0.05, 0.05, 0.09), Vector3(float(room[2]) + 0.15 + k * 0.22, u + 1.72, 1.64), "steel")
	for z in [3.5, 6.5, 9.5]:
		_soft_window(p, Vector3(9.84, u + 1.6, z), false)
	for x in [7.5, 2.5, -2.5]:
		if x != 2.5:
			_soft_window(p, Vector3(x, u + 1.6, 11.84), true)

## Ducts wrapped in foil, cable trays, round lamps, and the small things beside every door.
static func _corridor(p: Node3D, y: float, openings: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(y * 10.0)
	for s: float in [-1.0, 1.0]:
		var last := Vector3(-9.8, y + 2.83, s * 0.98)
		for i in range(1, 15): # sagging a little between the straps
			var next := Vector3(-9.8 + i * 1.4, y + 2.83 + rng.randf_range(-0.035, 0.035), s * (0.98 + rng.randf_range(-0.05, 0.05)))
			_duct(p, last, next, 0.185 if s < 0.0 else 0.15)
			last = next
		box(p, Vector3(19.6, 0.05, 0.02), Vector3(0, y + 2.96, s * 0.36), "steel")
		box(p, Vector3(19.6, 0.05, 0.02), Vector3(0, y + 2.96, s * 0.60), "steel")
		for k in range(3):
			cyl(p, 0.013, 19.5, Vector3(0, y + 2.95, s * (0.41 + k * 0.06)), ["dark", "orange", "dark"][k], Vector3(0, 0, 90), 5)
		for i in range(27):
			box(p, Vector3(0.03, 0.015, 0.25), Vector3(-9.5 + i * 0.73, y + 2.94, s * 0.48), "steel")
	for i in range(5): # branches crossing over
		var x := -8.1 + i * 3.9
		var a := Vector3(x, y + 2.83, -0.98)
		var pts := [a, a + Vector3(0.45, 0.02, 0.42), a + Vector3(0.75, 0.04, 0.98), a + Vector3(1.05, 0.02, 1.52), a + Vector3(1.5, 0, 1.95)]
		for k in range(4):
			_duct(p, pts[k], pts[k + 1], 0.135)
	for i in range(9):
		box(p, Vector3(0.04, 0.04, 2.75), Vector3(-8.9 + i * 2.2, y + 3.04, 0), "dark")
	for i in range(7):
		var at := Vector3(-8.75 + i * 2.95, y + 2.66, 0)
		cyl(p, 0.27, 0.05, at + Vector3(0, 0.05, 0), "white", Vector3.ZERO, 20)
		ball(p, Vector3(0.48, 0.17, 0.48), at + Vector3(0, 0.02, 0), "lens")
		cyl(p, 0.02, 0.38, at + Vector3(0, 0.25, 0), "steel", Vector3.ZERO, 6)
	for o in openings:
		var s: float = o[1]
		var x: float = o[0] + 0.86
		box(p, Vector3(0.10, 0.12, 0.05), Vector3(x, y + 1.45, s * 1.385), "yellow")
		box(p, Vector3(0.08, 0.11, 0.03), Vector3(x, y + 1.18, s * 1.39), "white")

static func _duct(p: Node3D, a: Vector3, b: Vector3, r: float) -> void:
	var m := _put(p, _tube(), (a + b) * 0.5, mat("foil"))
	var y := (b - a).normalized()
	var x := y.cross(Vector3.UP).normalized()
	m.transform = Transform3D(Basis(x * r, y * ((b - a).length() + r * 0.35), x.cross(y) * r), (a + b) * 0.5)

static var _tube_mesh: ArrayMesh

static func _tube() -> ArrayMesh:
	# A metre of crumpled foil around a pipe of radius 1
	if _tube_mesh:
		return _tube_mesh
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i in range(8):
		for k in range(12):
			var a := TAU * k / 12.0
			var r := (0.90 if i in [0, 7] else 1.0) + rng.randf_range(-0.07, 0.07)
			st.add_vertex(Vector3(cos(a) * r, i / 7.0 - 0.5, sin(a) * r))
	for i in range(7):
		for k in range(12):
			var q := [i * 12 + k, i * 12 + (k + 1) % 12, i * 12 + 12 + k, i * 12 + 12 + (k + 1) % 12]
			for v in [q[0], q[1], q[2], q[1], q[3], q[2]]:
				st.add_index(v)
	st.generate_normals()
	_tube_mesh = st.commit()
	return _tube_mesh

static func _single_bed(b: Building, c: Vector3) -> void:
	# Along x, head against the wall on the +x side.
	var p := b.interior
	box(p, Vector3(2.0, 0.34, 1.0), c + Vector3(0, 0.19, 0), "birch")
	box(p, Vector3(1.96, 0.20, 0.94), c + Vector3(0, 0.44, 0), "white")
	box(p, Vector3(0.05, 0.98, 1.95), c + Vector3(1.03, 0.49, 0.42), "birch") # headboard, running behind the shelf
	pill(p, 0.13, 0.70, c + Vector3(0.70, 0.60, 0), "white", Vector3(90, 0, 0), Vector3(1.55, 1.0, 0.8))
	box(p, Vector3(1.35, 0.05, 1.02), c + Vector3(-0.28, 0.555, 0), "white")
	for d in [[0.72, -0.34, "grey", 0.592], [0.40, -0.66, "tan", 0.622]]: # blankets over the foot
		box(p, Vector3(d[0], 0.035, 1.05), c + Vector3(d[1], d[3], 0), d[2])
		for s: float in [-1.0, 1.0]:
			box(p, Vector3(d[0], 0.28, 0.03), c + Vector3(d[1], float(d[3]) - 0.13, s * (0.515 + (float(d[3]) - 0.592))), d[2])
	b.solid(Vector3(2.0, 0.8, 1.0), c + Vector3(0, 0.4, 0))
	var n := c + Vector3(0.78, 0, 0.88)
	box(p, Vector3(0.44, 0.04, 0.62), n + Vector3(0, 0.62, 0), "birch")
	box(p, Vector3(0.44, 0.04, 0.62), n + Vector3(0, 0.22, 0), "birch")
	box(p, Vector3(0.44, 0.62, 0.03), n + Vector3(0, 0.31, 0.30), "birch")
	cyl(p, 0.038, 0.24, n + Vector3(0.05, 0.76, 0.12), "dark")
	cyl(p, 0.036, 0.09, n + Vector3(-0.05, 0.685, -0.10), "trim")
	cyl(p, 0.09, 0.10, n + Vector3(0.12, 1.22, 0.05), "lens", Vector3(0, 0, 25), 14, 0.035)
	cyl(p, 0.010, 0.22, n + Vector3(0.20, 1.16, 0.05), "white", Vector3(0, 0, 50), 6)
	b.solid(Vector3(0.44, 0.7, 0.62), n + Vector3(0, 0.35, 0))

static func _desk_unit(b: Building, c: Vector3) -> void:
	# Against a wall on the -x side: desk, open shelves, cupboards above with a lamp underneath.
	var p := b.interior
	box(p, Vector3(0.03, 1.72, 2.5), c + Vector3(0.02, 1.46, 0), "birch")
	box(p, Vector3(0.66, 0.045, 2.5), c + Vector3(0.34, 0.75, 0), "birch")
	box(p, Vector3(0.62, 0.72, 0.62), c + Vector3(0.32, 0.36, 0.92), "white")
	box(p, Vector3(0.60, 0.72, 0.04), c + Vector3(0.31, 0.36, -1.22), "birch")
	for y in [0.10, 0.40]:
		box(p, Vector3(0.50, 0.03, 0.55), c + Vector3(0.27, y, -0.94), "birch")
		for k in range(2):
			box(p, Vector3(0.36, 0.14, 0.24), c + Vector3(0.27, y + 0.09, -1.06 + k * 0.27), ["navy", "grey"][k])
	box(p, Vector3(0.40, 0.86, 0.95), c + Vector3(0.21, 1.93, 0.76), "white")
	box(p, Vector3(0.40, 0.03, 0.97), c + Vector3(0.21, 1.49, 0.76), "birch")
	box(p, Vector3(0.40, 0.46, 0.75), c + Vector3(0.21, 2.13, -0.86), "white")
	for y in [1.90, 2.36]:
		box(p, Vector3(0.40, 0.03, 0.80), c + Vector3(0.21, y, -0.10), "birch")
	pic(p, "books", c + Vector3(0.24, 2.06, -0.10), 0.52, "x+", "pic", 0, 0.26)
	cyl(p, 0.075, 0.07, c + Vector3(0.24, 1.44, 0.62), "lens", Vector3.ZERO, 14, 0.03)
	for k in range(3): # belts and a cap on hooks
		box(p, Vector3(0.03, 0.42 - k * 0.09, 0.05), c + Vector3(0.05, 1.42 + k * 0.04, -0.62 + k * 0.13), ["dark", "grey", "pack"][k])
	box(p, Vector3(0.26, 0.015, 0.36), c + Vector3(0.42, 0.785, -0.35), "white", Vector3(0, 9, 0))
	cyl(p, 0.038, 0.25, c + Vector3(0.24, 0.90, 0.95), "dark")
	cyl(p, 0.04, 0.10, c + Vector3(0.30, 0.825, 0.68), "trim")
	for k in range(4):
		box(p, Vector3(0.22 - k * 0.015, 0.03, 0.30 - k * 0.02), c + Vector3(0.45, 0.79 + k * 0.031, 1.0), ["red", "navy", "cream", "dark"][k], Vector3(0, k * 5.0, 0))
	b.solid(Vector3(0.68, 1.1, 2.5), c + Vector3(0.34, 0.55, 0))
	# mesh office chair
	var q := c + Vector3(0.98, 0, -0.28)
	for k in range(5):
		box(p, Vector3(0.30, 0.03, 0.045), q + Vector3(cos(k * 1.257) * 0.15, 0.07, -sin(k * 1.257) * 0.15), "dark", Vector3(0, rad_to_deg(k * 1.257), 0))
	cyl(p, 0.028, 0.40, q + Vector3(0, 0.26, 0), "steel")
	box(p, Vector3(0.46, 0.07, 0.48), q + Vector3(0, 0.47, 0), "dark")
	box(p, Vector3(0.04, 0.56, 0.44), q + Vector3(0.25, 0.86, 0), "dark", Vector3(0, 0, -9))
	b.solid(Vector3(0.5, 0.9, 0.5), q + Vector3(0, 0.45, 0))

static func _backpack(p: Node3D, c: Vector3) -> void:
	pill(p, 0.20, 0.74, c + Vector3(0, 0.38, 0), "pack", Vector3(-7, 0, 0), Vector3(1.0, 1.0, 0.78))
	ball(p, Vector3(0.42, 0.20, 0.34), c + Vector3(0, 0.74, -0.02), "pack", Vector3(-7, 0, 0))
	box(p, Vector3(0.26, 0.34, 0.12), c + Vector3(0, 0.34, 0.16), "grey", Vector3(-7, 0, 0))
	for s: float in [-1.0, 1.0]:
		pill(p, 0.065, 0.34, c + Vector3(s * 0.21, 0.28, 0.02), "pack")
		box(p, Vector3(0.025, 0.62, 0.02), c + Vector3(s * 0.11, 0.46, 0.17), "dark", Vector3(-9, 0, 0))
		box(p, Vector3(0.03, 0.05, 0.02), c + Vector3(s * 0.11, 0.62, 0.185), "red")
	cyl(p, 0.036, 0.24, c + Vector3(-0.25, 0.42, 0.06), "dark")

static func _soft_window(p: Node3D, c: Vector3, along_x: bool) -> void:
	# A thick white frame with round corners, and a dark blind half pulled down.
	var w := 0.86
	var h := 0.68
	for s: float in [-1.0, 1.0]:
		var side := Vector3(s * w, 0, 0) if along_x else Vector3(0, 0, s * w)
		cyl(p, 0.075, h * 2.0, c + side, "white", Vector3.ZERO, 10)
		cyl(p, 0.075, w * 2.0, c + Vector3(0, s * h, 0), "white", Vector3(0, 0, 90) if along_x else Vector3(90, 0, 0), 10)
		for t: float in [-1.0, 1.0]:
			ball(p, Vector3(0.15, 0.15, 0.15), c + side + Vector3(0, t * h, 0), "white")
	var inward := Vector3(0, 0, -0.03) if along_x else Vector3(-0.03, 0, 0)
	box(p, Vector3(w * 1.86, 0.34, 0.03) if along_x else Vector3(0.03, 0.34, w * 1.86), c + inward + Vector3(0, h - 0.21, 0), "grey")
	for k in range(5):
		box(p, Vector3(w * 1.86, 0.012, 0.045) if along_x else Vector3(0.045, 0.012, w * 1.86), c + inward + Vector3(0, h - 0.08 - k * 0.065, 0), "dark")

static func _bookcase(b: Building, at: Vector3, w: float) -> void:
	var p := b.interior
	box(p, Vector3(w, 1.9, 0.34), at + Vector3(0, 0.95, 0), "wood")
	var face := "z-" if at.z > 0.0 else "z+"
	var out := -0.17 if at.z > 0.0 else 0.17
	for i in range(4):
		pic(p, "books", at + Vector3(0, 0.36 + i * 0.44, out), w - 0.1, face, "pic", 0, 0.34)
	b.solid(Vector3(w, 1.9, 0.34), at + Vector3(0, 0.95, 0))

# ------------------------------------------------------------------ derelict laboratories
static func dress_ruin(b: Building, lo: float, g: float, side: float, rng: RandomNumberGenerator) -> void:
	var p := b.interior
	var h := 3.0
	# writing on the walls, and what the inmates left there
	pic(p, "graf1", Vector3(0.0, g + 1.75, -1.4), 2.7, "z+", "stain")
	pic(p, "graf2", Vector3(2.9, lo + 1.75, 1.4), 2.3, "z-", "stain")
	pic(p, "graf3", Vector3(3.1, g + 1.8, 4.2), 1.7, "x+", "stain")
	for d in [[Vector3(6.9, g + 1.25, 1.4), "z-"], [Vector3(-2.9, g + 1.2, -1.4), "z+"], [Vector3(-0.1, g + 1.3, -5.0), "x-"], [Vector3(-6.2, lo + 1.2, -1.4), "z+"], [Vector3(2.9, lo + 1.25, 8.6), "x-"], [Vector3(0.1, lo + 1.3, -4.0), "x+"]]:
		pic(p, "hands", d[0], 0.62, d[1], "stain", rng.randf_range(-12, 12))
	for d in [[Vector3(-2.2, g + 1.4, 1.4), "z-"], [Vector3(2.0, lo + 1.3, -1.4), "z+"], [Vector3(-8.855, g + 1.4, -8.6), "x+"], [Vector3(-3.1, lo + 1.35, 5.0), "x-"], [Vector3(8.0, g + 1.5, -1.6), "z-"], [Vector3(-0.1, lo + 1.5, -7.6), "x-"]]:
		pic(p, "claw", d[0], rng.randf_range(0.65, 0.95), d[1], "stain", rng.randf_range(-35, 35))
	for d in [[Vector3(-7.4, g + 1.5, -1.6), "z-"], [Vector3(6.4, lo + 1.4, -1.6), "z-"], [Vector3(4.6, g + 1.5, 9.855), "z-"], [Vector3(0.1, g + 1.6, -3.4), "x+"], [Vector3(-1.5, lo + 1.5, 9.855), "z-"], [Vector3(-5.6, lo + 1.7, -9.855), "z+"]]:
		pic(p, "crack", d[0], rng.randf_range(1.4, 2.2), d[1], "stain", rng.randf() * 360.0)
	for d in [[Vector3(-1.4, lo + 1.7, -1.4), "z+", "bio", 0.62], [Vector3(-6.6, g + 1.65, -1.4), "z+", "bio", 0.55], [Vector3(2.2, g + 1.6, -1.4), "z+", "safety", 0.55], [Vector3(8.855 * side, g + 2.72, 0), "x-" if side > 0.0 else "x+", "exit", 0.55], [Vector3(0.1, g + 1.65, -8.9), "x+", "cork", 1.3], [Vector3(4.6, g + 1.7, -1.6), "z-", "map", 0.0], [Vector3(-2.9, g + 1.65, 3.6), "x+", "eye", 0.5], [Vector3(-4.7, g + 1.75, -9.855), "z+", "period", 1.5]]:
		if d[3] > 0.0:
			pic(p, d[2], d[0], d[3], d[1], "pic", rng.randf_range(-9, 9), 0, "dark" if d[2] != "bio" else "")
	for d in [[Vector3(5.2, g + 0.008, -6.9), 1.9], [Vector3(2.2, g + 0.008, -7.6), 1.5], [Vector3(-4.6, g + 0.008, -7.5), 1.8], [Vector3(0.4, g + 0.008, 4.4), 1.4], [Vector3(-1.2, g + 0.009, 0.3), 1.5], [Vector3(5.4, g + 0.008, 6.2), 1.4], [Vector3(-5.2, lo + 0.008, -5.6), 1.5], [Vector3(1.4, lo + 0.008, 0.4), 1.4], [Vector3(5.6, lo + 0.008, 7.0), 1.3]]:
		pic(p, "papers", d[0], d[1], "y+", "stain", rng.randf() * 360.0)
	for i in range(11):
		var y := g if i % 2 == 0 else lo
		var q := Vector3(rng.randf_range(-5.6, 8.0), y + 0.012 + i * 0.0006, rng.randf_range(-1.0, 1.0) if i % 3 else rng.randf_range(3.0, 8.5))
		if q.x > -6.0:
			pic(p, "splat", q, rng.randf_range(0.8, 1.9), "y+", "stain", rng.randf() * 360.0)
	pic(p, "splat", Vector3(-0.1, g + 1.3, -3.4), 1.3, "x-", "stain", 40.0)
	pic(p, "splat", Vector3(2.9, lo + 1.2, 5.2), 1.2, "x-", "stain", 200.0)
	# frost climbing up the outer walls, snow blown in, icicles
	for s in [-1.0, 1.0]:
		for z in [-7.0, 5.4]:
			pic(p, "frost", Vector3(s * 8.85, g + 0.62, z), 4.6, "x-" if s > 0.0 else "x+", "stain", 0, 1.25)
		pic(p, "frost", Vector3(4.6, g + 0.62, s * 9.85), 6.0, "z-" if s > 0.0 else "z+", "stain", 0, 1.25)
		pic(p, "frost", Vector3(-4.6, lo + 0.62, s * 9.85), 6.0, "z-" if s > 0.0 else "z+", "stain", 0, 1.25)
		icicles(p, rng, Vector3(s * 8.7, g + h - 0.02, -9.4), Vector3(s * 8.7, g + h - 0.02, 9.4), 16)
	icicles(p, rng, Vector3(-6.0, g + h - 0.02, -1.25), Vector3(8.6, g + h - 0.02, -1.25), 10)
	icicles(p, rng, Vector3(-6.0, lo + h, 1.25), Vector3(8.6, lo + h, 1.25), 12)
	for d in [[Vector3(side * 8.3, g, 1.25), Vector3(1.5, 0.45, 0.9)], [Vector3(side * 8.3, g, -1.25), Vector3(1.8, 0.35, 0.8)], [Vector3(8.6, g, -7.0), Vector3(0.9, 0.6, 1.8)], [Vector3(6.0, g, -9.75), Vector3(2.2, 0.5, 0.7)], [Vector3(-8.7, g, -7.0), Vector3(0.8, 0.5, 1.6)], [Vector3(0.0, g, 9.75), Vector3(1.8, 0.7, 0.8)], [Vector3(8.6, g, 6.4), Vector3(0.9, 0.5, 1.2)]]:
		ball(p, d[1], d[0], "snow")
	# the ceiling is coming down
	for i in range(9):
		var y := g + h if i % 2 == 0 else lo + h + 0.05
		var q := Vector3(rng.randf_range(-5.0, 7.6), y, rng.randf_range(-1.0, 1.0) if i % 3 else rng.randf_range(-8.0, -3.0))
		box(p, Vector3(0.6, 0.02, 0.6), q + Vector3(0, -0.24, 0), "cream", Vector3(rng.randf_range(35, 75), rng.randf() * 360.0, 0))
		cable(p, q + Vector3(0.2, 0, 0.1), rng.randf_range(0.5, 1.0), rng.randf_range(-0.35, 0.35), rng.randf() * TAU)
		cable(p, q + Vector3(-0.3, 0, -0.2), rng.randf_range(0.4, 0.8), rng.randf_range(-0.4, 0.4), rng.randf() * TAU)
	pipes(p, Vector3(-8.7, lo + h - 0.18, -1.2), Vector3(8.7, lo + h - 0.18, -1.2), 3)
	pipes(p, Vector3(-8.7, g + h - 0.2, 1.05), Vector3(8.7, g + h - 0.2, 1.05), 2)
	# boarded up from the inside
	for s in [-1.0, 1.0]:
		for z in [-7.0, 7.0]:
			for k in range(3):
				box(p, Vector3(0.04, 0.17, 2.0), Vector3(s * 8.78, g + 1.15 + k * 0.42, z), "plank", Vector3(rng.randf_range(-11, 11), 0, 0))
	for k in range(3): # planks torn off the dormitory door
		box(p, Vector3(1.5, 0.16, 0.035), Vector3(7.35 + k * 0.1, g + 0.30 + k * 0.32, 1.30 - k * 0.03), "plank", Vector3(0, 0, 24.0 - k * 19.0))
	# furniture left where it fell
	gear(p, "chair", Vector3(3.2, g + 0.24, -3.4), Vector3(90, 130, 0), {"seat": "fjord", "white": "plate"})
	gear(p, "chair", Vector3(-6.8, g + 0.24, -6.6), Vector3(80, 20, 40), {"seat": "fjord", "white": "plate"})
	gear(p, "chair", Vector3(5.0, g + 0.24, 8.9), Vector3(90, 250, 0), {"seat": "fjord", "white": "plate"})
	for x in [2.35, 5.75]:
		stool(p, Vector3(-x - 0.6, g, -4.7))
	for i in range(3): # lockers, one hanging open
		var z := 2.2 + i * 0.62
		box(p, Vector3(0.5, 1.9, 0.6), Vector3(3.36, g + 0.95, z), "green")
	box(p, Vector3(0.62, 1.8, 0.03), Vector3(3.92, g + 0.95, 3.76), "green", Vector3(0, -14, 0))
	b.solid(Vector3(0.52, 1.9, 1.86), Vector3(3.36, g + 0.95, 2.82))
	cyl(p, 0.013, 1.9, Vector3(1.6, g + 0.10, 6.1), "steel", Vector3(0, 40, 87), 6)
	box(p, Vector3(0.70, 1.95, 0.60), Vector3(8.45, g + 0.98, -2.1), "dark")
	pic(p, "rack", Vector3(8.10, g + 1.0, -2.1), 0.52, "x-", "pic", 0, 1.8)
	b.solid(Vector3(0.7, 1.95, 0.6), Vector3(8.45, g + 0.98, -2.1))
	# cellar: switchgear by the generator, tubes from the tanks, a cage that something broke out of
	box(p, Vector3(1.7, 1.7, 0.28), Vector3(1.6, lo + 1.05, -9.70), "green")
	pic(p, "panel", Vector3(1.6, lo + 1.25, -9.56), 1.45, "z+")
	for i in range(4):
		cable(p, Vector3(1.0 + i * 0.5, lo + h, -9.6), 1.15, 0.03 * (i - 1.5), 0.0)
	for i in range(4):
		var tx := -8.0 + (i % 2) * 5.6
		var tz := -8.9 + float(i / 2) * 3.6
		for s in [-0.3, 0.3]:
			cyl(p, 0.045, 0.6, Vector3(tx + s, lo + 2.80, tz), "dark", Vector3.ZERO, 8)
	for i in range(7):
		if i == 3 or i == 4:
			continue
		cyl(p, 0.022, 2.3, Vector3(-8.55 + i * 0.22, lo + 1.15, -2.35), "steel", Vector3(0, 0, 0 if i < 5 else 9), 6)
	for i in range(2):
		cyl(p, 0.022, 2.2, Vector3(-7.9 + i * 0.25, lo + 1.05, -2.15 + i * 0.1), "steel", Vector3(24 - i * 40, 0, 12), 6)
	cyl(p, 0.03, 1.6, Vector3(-7.9, lo + 2.3, -2.35), "steel", Vector3(0, 0, 90), 6)
	screen(p, "scr3", Vector3(-4.2, lo + 1.28, -9.6), 0.5, "z+") # still running after all this time
	desk_screen(p, "scr1", Vector3(-3.4, g + 0.93, -9.45), "z+", false)
	for i in range(3):
		tossed(p, "metal_jerrycan", Vector3(7.2 + i * 0.25, lo + (0.0 if i else 0.16), -9.2 + i * 0.5), Vector3(0 if i else 90, i * 70.0, 0), 1.1)

# ------------------------------------------------------------------ the four small stations
static func dress_station(p: Node3D, side: float, hw: float, hd: float, seed_v: int, origin: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var f := 0.30
	var x := hw - 0.17
	var z := hd - 0.17
	var lv := Vector2(f, 50.0)
	var wall := surface(0, origin, lv, 3.8, 0.75, [Color(0.60, 0.62, 0.58), Color(0.27, 0.36, 0.37), Color(0.55, 0.24, 0.10)])
	var floor_m := surface(1, origin, lv, 3.8, 0.8, [Color(0.50, 0.51, 0.50), Color(0.36, 0.40, 0.42), Color.BLACK], 0.6, 0.5)
	var ceil_m := surface(2, origin, lv, 3.8, 0.55, [Color(0.62, 0.62, 0.58), Color.WHITE, Color.WHITE])
	var slab := func(size: Vector3, at: Vector3, m: Material):
		var bm := BoxMesh.new()
		bm.size = size
		_put(p, bm, at, m)
	slab.call(Vector3(hw * 2.0 - 0.3, 0.012, hd * 2.0 - 0.3), Vector3(0, f + 0.004, 0), floor_m)
	slab.call(Vector3(hw * 2.0 - 0.3, 0.02, hd * 2.0 - 0.3), Vector3(0, 4.085, 0), ceil_m)
	slab.call(Vector3(0.03, 3.8, hd * 2.0 - 0.32), Vector3(-side * x, 2.2, 0), wall)
	for s in [-1.0, 1.0]:
		slab.call(Vector3(hw * 2.0 - 0.32, 3.8, 0.03), Vector3(0, 2.2, s * z), wall)
		slab.call(Vector3(0.03, 3.8, 4.1), Vector3(side * x, 2.2, s * 3.36), wall)
	f += 0.012
	var back := "x+" if side > 0.0 else "x-"
	var front := "x-" if side > 0.0 else "x+"
	var bx := -side * (x - 0.02)
	var fx := side * (x - 0.02)
	pic(p, "map", Vector3(bx, f + 1.95, 1.55), 1.7, back, "pic", 3.0, 0, "wood")
	pic(p, "cork", Vector3(bx, f + 1.95, -1.55), 1.3, back, "pic", -4.0)
	pic(p, "safety", Vector3(fx, f + 1.7, 1.9), 0.62, front, "pic", 5.0, 0, "dark")
	pic(p, ["graf1", "graf3", "graf2", "graf3"][seed_v % 4], Vector3(-side * 0.4, f + 2.0, -z + 0.02), 2.6, "z+", "stain")
	pic(p, "claw", Vector3(side * 2.6, f + 1.5, z - 0.02), 0.9, "z-", "stain", 20.0)
	pic(p, "hands", Vector3(fx, f + 1.35, -1.75), 0.62, front, "stain", 9.0)
	pic(p, "crack", Vector3(-side * 2.4, f + 2.0, z - 0.02), 2.2, "z-", "stain", rng.randf() * 360.0)
	pic(p, "splat", Vector3(side * 1.2, f + 0.012, -1.2), 1.5, "y+", "stain", rng.randf() * 360.0)
	pic(p, "papers", Vector3(-side * 1.2, f + 0.008, 1.9), 1.7, "y+", "stain", rng.randf() * 360.0)
	pic(p, "papers", Vector3(side * 1.6, f + 0.009, 2.4), 1.3, "y+", "stain", rng.randf() * 360.0)
	for s in [-1.0, 1.0]:
		pic(p, "frost", Vector3(-side * 1.0, f + 0.7, s * (z - 0.03)), 6.5, "z-" if s > 0.0 else "z+", "stain", 0, 1.4)
	# a camp bed made up on the floor in the corner, a table with a lamp, lockers
	box(p, Vector3(0.85, 0.12, 1.95), Vector3(side * 4.45, f + 0.07, 4.25), "navy")
	box(p, Vector3(0.80, 0.07, 1.2), Vector3(side * 4.45, f + 0.16, 3.95), "orange", Vector3(0, 6, 0))
	ball(p, Vector3(0.6, 0.18, 0.34), Vector3(side * 4.45, f + 0.20, 5.0), "cream")
	cyl(p, 0.07, 0.2, Vector3(side * 3.75, f + 0.10, 4.9), "lens")
	cyl(p, 0.085, 0.05, Vector3(side * 3.75, f + 0.22, 4.9), "dark")
	for i in range(4):
		cyl(p, 0.05, 0.11, Vector3(side * (3.4 - i * 0.16), f + 0.05, 5.2 - (i % 2) * 0.1), ["steel", "red", "steel", "green"][i], Vector3(90 if i == 2 else 0, 30, 0), 10)
	for i in range(3):
		box(p, Vector3(0.6, 1.9, 0.5), Vector3(side * (4.7 - i * 0.62), f + 0.95, -z + 0.28), "green")
	gear(p, "chair", Vector3(side * 1.9, f + 0.24, -3.4), Vector3(90, 60, 0), {"seat": "fjord", "white": "plate"})
	icicles(p, rng, Vector3(-hw + 0.4, 4.07, -z + 0.2), Vector3(hw - 0.4, 4.07, -z + 0.2), 14)
	icicles(p, rng, Vector3(-hw + 0.4, 4.07, z - 0.2), Vector3(hw - 0.4, 4.07, z - 0.2), 14)
	for i in range(4):
		cable(p, Vector3(rng.randf_range(-3, 3), 4.07, rng.randf_range(-4, 4)), rng.randf_range(0.5, 1.1), rng.randf_range(-0.35, 0.35), rng.randf() * TAU)
	for d in [[Vector3(side * 4.6, f, 1.75), Vector3(1.6, 0.6, 1.2)], [Vector3(side * 4.7, f, -1.8), Vector3(1.3, 0.45, 1.3)]]:
		ball(p, d[1], d[0], "snow")
	pipes(p, Vector3(-hw + 0.3, 3.75, z - 0.35), Vector3(hw - 0.3, 3.75, z - 0.35), 2)
	contact_shadows(p, [[Rect2(-side * 3.2 - 0.7, -4.0, 1.4, 1.6), f + 0.004, 0.45], [Rect2(-side * 3.2 - 0.5, -0.9, 1.0, 1.8), f + 0.004, 0.45], [Rect2(-side * 3.2 - 0.5, 2.4, 1.0, 1.7), f + 0.004, 0.45], [Rect2(side * 4.08 - 1.0, -z, 2.0, 0.55), f + 0.004, 0.5], [Rect2(side * 4.45 - 0.45, 3.25, 0.9, 2.0), f + 0.004, 0.45]], Rect2(-hw, -hd, hw * 2.0, hd * 2.0))
