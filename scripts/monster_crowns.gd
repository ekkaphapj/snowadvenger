extends RefCounted
## One shared mesh per design. Points are in the original rig's rest space (+Z forward).
## The attachment follows the head through attacks, dives and death without per-frame script work.
const BONE := Color("e9d8b4")
const ICE := Color("96e1f3")
const ROOT := Color("241c2a")
const INK := Color("101421")
const EMBER := Color("ff4819")
const FROST := Color("39dcff")
const VENOM := Color("c4ff42")
const TINT := {
	"stalker": [Color(0.44, 0.72, 0.96), Color(0.51, 0.64, 0.46)],
	"wraith": [Color(0.61, 0.35, 0.74)],
	"burrower": [Color(0.78, 0.38, 0.34)],
	"hollow_bear": [Color(0.4, 0.36, 0.48)],
	"zombie_bear": [Color(0.74, 0.91, 0.77)],
}
static var _meshes := {}
var _surface := SurfaceTool.new()
var _vertices := 0
var _light: Color

static func attach(model: Node3D, kind: String) -> MeshInstance3D:
	var sk := Looks.skeleton(model)
	var anchor := BoneAttachment3D.new()
	sk.add_child(anchor)
	anchor.bone_name = "s5" if kind == "burrower" else "head"
	var node := MeshInstance3D.new()
	node.name = "Crown"
	node.transform = sk.get_bone_global_rest(anchor.bone_idx).affine_inverse()
	node.visibility_range_end = 110.0 if kind in ["leviathan", "white_king"] else 65.0
	anchor.add_child(node)
	return node

static func design(kind: String, form: int) -> ArrayMesh:
	var key := kind + str(form)
	if not _meshes.has(key):
		_meshes[key] = new()._build(kind, form)
	return _meshes[key]

func _build(kind: String, form: int) -> ArrayMesh:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_light = FROST
	for s in [-1.0, 1.0]:
		match kind:
			"stalker": _stalker(s, form)
			"hollow_bear", "zombie_bear": _bear(s, kind == "zombie_bear", form)
			"wraith": _wraith(s, form)
			"leviathan": _leviathan(s)
			"white_king": _king(s)
			"zombie_seal": _seal(s)
	if kind == "burrower":
		_burrower(form)
	# One material for dark roots, polished tips and luminous organs. UV.x selects emission.
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color.BLACK, _light])
	var strip := GradientTexture1D.new()
	strip.gradient = gradient
	strip.width = 8
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.29
	m.emission_enabled = true
	m.emission_texture = strip
	m.emission_energy_multiplier = 2.7
	m.texture_repeat = false
	_surface.set_material(m)
	return _surface.commit()

# Curved tapered growth, with a flared socket and dark ridges between the facets.
func _horn(a: Vector3, bend: Vector3, tip: Vector3, radius: float, tint: Color, lit: bool = false) -> void:
	var axis := (tip - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.92 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var first := _vertices
	const SIDES := 8
	for j in range(6):
		var t := j * 0.2
		var p := a.lerp(bend, t).lerp(bend.lerp(tip, t), t)
		var tangent := (bend - a).lerp(tip - bend, t).normalized()
		var r: float = radius * ([0.26, 0.84, 1.0, 0.94, 0.61, 0.02][j] if lit else [1.0, 0.98, 0.72, 0.51, 0.28, 0.012][j])
		for i in range(SIDES):
			var angle := TAU * i / SIDES
			var out := u * cos(angle) + v * sin(angle)
			var normal := tangent.cross(out.cross(tangent)).normalized()
			_surface.set_normal((normal + tangent * (t * 2.0 - 1.0 if lit else 0.21)).normalized())
			_surface.set_color(tint if lit else ROOT.lerp(tint, t * (1.0 if i % 2 else 0.72)))
			_surface.set_uv(Vector2(1.0 if lit else 0.0, 0.5))
			_surface.add_vertex(p + normal * r)
			_vertices += 1
			if j == 0: continue
			var x := first + (j - 1) * SIDES + i
			var y := first + (j - 1) * SIDES + (i + 1) % SIDES
			for index in [x, x + SIDES, y, y, x + SIDES, y + SIDES]:
				_surface.add_index(index)

func _eye(p: Vector3, s: float, r: float) -> void:
	var d := Vector3(s, 0.41, -0.58) * r
	_horn(p - d * 1.6, p, p + d * 1.6, r, INK)
	var q := p + Vector3(s * 0.54, 0.0, 0.68) * r
	_horn(q - d, q, q + d, r * 0.52, _light, true)

func _stalker(s: float, form: int) -> void:
	_light = [EMBER, FROST, VENOM][form]
	_eye(Vector3(s * 0.121, 1.474, 1.237), s, 0.055)
	for i in range(3):
		_horn(Vector3(s * 0.12, 1.52, 1.16 - i * 0.06), Vector3(s * 0.24, 1.63, 1.1 - i * 0.07),
			Vector3(s * (0.24 + i * 0.07), 1.87 - i * 0.105, 0.81 - i * 0.08), 0.054, BONE)
	if form == 1: # Rimehart: branching rack
		_horn(Vector3(s * 0.1, 1.55, 1.1), Vector3(s * 0.63, 1.86, 0.9), Vector3(s * 0.41, 2.43, 1.08), 0.105, ICE)
		for i in range(3):
			var q := Vector3(s * (0.32 + i * 0.065), 1.77 + i * 0.13, 1.01)
			_horn(q, q + Vector3(s * 0.26, 0.08, 0), q + Vector3(s * 0.23, 0.33, 0.1), 0.049, ICE)
	elif form == 2: # Shipwreck scavenger: a second pair of scythe jaws
		for i in range(2):
			_horn(Vector3(s * 0.1, 1.42, 1.18), Vector3(s * (0.58 - i * 0.16), 1.32 - i * 0.25, 1.67),
				Vector3(s * 0.045, 0.87 + i * 0.12, 1.83 - i * 0.2), 0.091 - i * 0.03, BONE)
		_eye(Vector3(s * 0.165, 1.55, 1.14), s, 0.038)

func _bear(s: float, infected: bool, form: int) -> void:
	_light = (VENOM if infected else EMBER) if form else (EMBER if infected else FROST)
	_eye(Vector3(s * 0.098, 1.276, 1.41), s, 0.058)
	for i in range(3):
		_horn(Vector3(s * 0.13, 1.20 + i * 0.045, 1.34), Vector3(s * 0.26, 1.05 + i * 0.09, 1.32),
			Vector3(s * (0.27 + i * 0.055), 0.95 + i * 0.15, 1.16 - i * 0.1), 0.052, BONE if infected else ICE)
	_horn(Vector3(s * 0.084, 1.17, 1.55), Vector3(s * 0.15, 1.03, 1.62), Vector3(s * 0.082, 0.89, 1.55), 0.044, BONE)
	if form and infected: # Den matriarch
		for i in range(4):
			var x := s * (0.06 + i * 0.045)
			_horn(Vector3(x, 1.29, 1.24), Vector3(x * 1.7, 1.57, 1.36), Vector3(x * 2.6, 1.91 - i * 0.13, 1.17), 0.075, BONE)
	elif form: # Ram skull
		_horn(Vector3(s * 0.1, 1.31, 1.21), Vector3(s * 0.64, 1.75, 1.05), Vector3(s * 0.61, 1.12, 1.51), 0.158, ICE)
		_horn(Vector3(s * 0.52, 1.374, 1.29), Vector3(s * 0.68, 1.05, 1.5), Vector3(s * 0.34, 1.11, 1.78), 0.085, BONE)

func _wraith(s: float, form: int) -> void:
	_light = Color("db54ff") if form else FROST
	_eye(Vector3(s * 0.047, 2.60, 0.073), s, 0.036)
	for i in range(3):
		_horn(Vector3(s * 0.095, 2.55, 0.065 - i * 0.04), Vector3(s * 0.22, 2.37, 0.19),
			Vector3(s * (0.06 + 0.08 * i), 2.13 + i * 0.07, 0.21), 0.047, ICE)
	if form: # Choir: broken radial halo
		for i in range(9):
			var d := Vector3(s * sin(0.14 + i * 0.32), cos(0.14 + i * 0.32), 0)
			var mid := Vector3(0, 2.58, -0.1)
			_horn(mid + d * 0.10, mid + d * 0.43, mid + d * (0.72 - 0.16 * (i % 2)) + Vector3.BACK * 0.15, 0.051, ICE)
			_horn(mid + d * 0.31, mid + d * 0.4, mid + d * 0.48, 0.028, _light, true)

func _burrower(form: int) -> void:
	_light = EMBER if form else Color("ff9136")
	var mouth := Vector3(0, 2.12, 1.45)
	var forward := Vector3(0, -0.31, 0.95)
	for i in range(12):
		var angle := TAU * i / 12
		var d := Vector3.RIGHT * cos(angle) + Vector3(0, 0.95, 0.31) * sin(angle)
		var p := mouth + d * 0.51
		_horn(p, p + d * 0.14 + forward * 0.19, p + forward * 0.32, 0.074, _light, true)
		if form or i % 3 == 0: # Maw: interlocking petals
			var reach := 0.87 if form and i % 2 == 0 else 0.51
			_horn(p - forward * 0.17, p + d * reach + forward * 0.4, p + forward * reach - d * 0.17, 0.135, BONE)

func _leviathan(s: float) -> void:
	for i in range(4):
		_eye(Vector3(s * (0.82 + i * 0.042), 2.56 + i * 0.12, 2.96 - i * 0.21), s, 0.15 - i * 0.019)
		_horn(Vector3(s * 0.55, 2.76, 2.81 - i * 0.24), Vector3(s * 1.58, 3.3 - i * 0.2, 2.26),
			Vector3(s * (1.86 + i * 0.16), 4.12 - 0.63 * i, 1.23), 0.23, ICE)
	_horn(Vector3(s * 0.63, 2.4, 3.27), Vector3(s * 1.15, 1.58, 3.83), Vector3(s * 0.39, 1.21, 3.54), 0.16, BONE)

func _king(s: float) -> void:
	_eye(Vector3(s * 0.069, 3.75, 0.29), s, 0.054)
	for i in range(4):
		var p := Vector3(s * (0.06 + i * 0.047), 3.82, 0.18 - i * 0.045)
		var q := Vector3(s * (0.26 + i * 0.24), 4.91 - i * 0.24, -0.16)
		_horn(p, p + Vector3(s * 0.48, 0.47, 0.0), q, 0.093, ICE)
		_horn(p, p + Vector3(s * 0.31, 0.24, 0.12), p.lerp(q, 0.42), 0.029, FROST, true)

func _seal(s: float) -> void:
	_light = VENOM
	_eye(Vector3(s * 0.153, 0.986, 0.974), s, 0.046)
	for i in range(4):
		_horn(Vector3(s * 0.142, 0.89, 0.92 - i * 0.05), Vector3(s * 0.35, 0.82, 1.2 - i * 0.13),
			Vector3(s * (0.23 + i * 0.09), 0.48 + i * 0.18, 1.34 - i * 0.27), 0.049, BONE)
