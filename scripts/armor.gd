class_name Armor
extends RefCounted
## The three polar armour suits of the expedition truck: how they look, on people and on their rack.
## What wearing one does is in GameState. All of it comes from the battery: a flat suit is only a coat of paint.

const COUNT := 3
const FAST := 1.3        # walking and running outside
const TOUGH := 0.45      # share of every blow that still gets through
const TIRING := 0.5      # its motors do half the walking: stamina lasts twice as long
const HUNGRY := 0.5      # and so does a meal
# The battery, in percent per second. It fills up only on the rack inside a truck.
const USE_OUT := 0.50    # in the cold
const USE_IN := 0.06     # inside, warm
const USE_RUN := 0.35    # on top, while running
const USE_BLOW := 0.35   # for every point of a blow
const CHARGE := 1.6

const PALE := Color(0.60, 0.64, 0.68)
const DARK := Color(0.055, 0.062, 0.075)
const TRIM := Color(0.90, 0.30, 0.03)
const GLOW := Color(0.25, 0.85, 1.0)
const VISOR := Color(0.03, 0.10, 0.14)

# Where the joints of the two bodies are while they stand with their arms out (left side; the right mirrors it).
const JOINTS := {
	"m": {"Pelvis": Vector3(0, 0.895, 0), "Spine1": Vector3(0, 1.168, -0.009), "Spine2": Vector3(0, 1.321, -0.02), "Neck": Vector3(0, 1.521, -0.012), "Head": Vector3(0, 1.587, 0.008),
		"UpperArm": Vector3(0.21, 1.428, -0.025), "Forearm": Vector3(0.416, 1.23, -0.019), "Hand": Vector3(0.588, 1.046, 0.081), "Thigh": Vector3(0.088, 0.895, 0), "Calf": Vector3(0.109, 0.497, 0.016), "Foot": Vector3(0.117, 0.102, -0.015), "k": 1.0},
	"f": {"Pelvis": Vector3(0, 0.923, 0), "Spine1": Vector3(0, 1.168, -0.004), "Spine2": Vector3(0, 1.289, -0.018), "Neck": Vector3(0, 1.454, -0.052), "Head": Vector3(0, 1.522, -0.056),
		"UpperArm": Vector3(0.172, 1.38, -0.061), "Forearm": Vector3(0.359, 1.21, -0.063), "Hand": Vector3(0.524, 1.063, 0.031), "Thigh": Vector3(0.088, 0.923, 0), "Calf": Vector3(0.104, 0.499, -0.032), "Foot": Vector3(0.118, 0.1, -0.063), "k": 0.92},
}

static var _meshes: Dictionary = {}
static var _paint: StandardMaterial3D
static var _light: StandardMaterial3D

static func _materials() -> void:
	if _paint:
		return
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = false
	_paint.metallic = 0.25
	_paint.roughness = 0.38
	_light = StandardMaterial3D.new()
	_light.albedo_color = GLOW
	_light.emission_enabled = true
	_light.emission = GLOW
	_light.emission_energy_multiplier = 1.8

## Every plate: [bone, centre, half size, colour, roundness (0 box .. 1 egg), long axis, taper]
static func _plates(j: Dictionary) -> Array:
	var k: float = j["k"]
	var s2: Vector3 = j["Spine2"]
	var up := Vector3.UP
	var out: Array = [
		["Pelvis", j["Pelvis"] + Vector3(0, 0.055, 0.017), Vector3(0.238, 0.055, 0.198) * k, DARK, 0.45, up, 0.0],
		["Pelvis", j["Pelvis"] + Vector3(0, 0.055, 0.212 * k), Vector3(0.055, 0.040, 0.020), TRIM, 0.35, up, 0.0],
		["Spine1", (j["Pelvis"] + s2) * 0.5 + Vector3(0, 0.02, 0.018), Vector3(0.226, 0.130, 0.192) * k, DARK, 0.6, up, 0.0],
		["Spine2", s2 + Vector3(0, 0.050, 0.022), Vector3(0.235, 0.165, 0.200) * k, PALE, 0.55, up, 0.10],
		["Spine2", s2 + Vector3(0, 0.075, 0.172 * k), Vector3(0.155, 0.090, 0.066) * k, DARK, 0.45, up, 0.08],
		["Spine2", s2 + Vector3(0, -0.060, 0.182 * k), Vector3(0.130, 0.034, 0.044) * k, TRIM, 0.40, up, 0.0],
		["Spine2", s2 + Vector3(0, 0.085, 0.234 * k), Vector3(0.050, 0.016, 0.012), GLOW, 0.35, up, 0.0],
		["Spine2", j["Neck"] + Vector3(0, -0.030, 0.012), Vector3(0.156, 0.062, 0.158) * k, DARK, 0.75, up, -0.12],
		["Spine2", s2 + Vector3(0, 0.02, -0.225 * k), Vector3(0.170, 0.200, 0.078) * k, DARK, 0.35, up, 0.0],
		["Spine2", s2 + Vector3(0, 0.06, -0.302 * k), Vector3(0.022, 0.090, 0.012), GLOW, 0.35, up, 0.0],
		["Head", j["Head"] + Vector3(0, 0.108, 0.008), Vector3(0.140, 0.170, 0.166) * lerpf(k, 1.0, 0.6), PALE, 0.85, up, 0.0],
		["Head", j["Head"] + Vector3(0, 0.108, 0.075), Vector3(0.118, 0.070, 0.113) * lerpf(k, 1.0, 0.6), VISOR, 0.65, up, 0.0],
		["Head", j["Head"] + Vector3(0, 0.030, 0.118), Vector3(0.060, 0.034, 0.050), DARK, 0.5, up, 0.0],
		["Head", j["Head"] + Vector3(0, 0.255, -0.010), Vector3(0.020, 0.028, 0.105), TRIM, 0.45, up, 0.0],
	]
	for s: float in [-1.0, 1.0]:
		var side := "L " if s > 0.0 else "R "
		var at := func(n: String) -> Vector3: return (j[n] as Vector3) * Vector3(s, 1, 1)
		var ua: Vector3 = at.call("UpperArm")
		var fa: Vector3 = at.call("Forearm")
		var ha: Vector3 = at.call("Hand")
		var th: Vector3 = at.call("Thigh")
		var ca: Vector3 = at.call("Calf")
		var fo: Vector3 = at.call("Foot")
		var arm := (ua - fa).normalized()
		var fore := (fa - ha).normalized()
		var leg := (th - ca).normalized()
		var shin := (ca - fo).normalized()
		out.append_array([
			["Head", j["Head"] + Vector3(s * 0.128 * k, 0.110, 0.0), Vector3(0.016, 0.045, 0.045), DARK, 0.6, up, 0.0],
			["Head", j["Head"] + Vector3(s * 0.100 * k, 0.205, 0.108), Vector3(0.020, 0.012, 0.022), GLOW, 0.4, up, 0.0],
			["Spine2", s2 + Vector3(s * 0.095, -0.03, -0.290 * k), Vector3(0.044, 0.155, 0.044) * k, TRIM, 0.7, up, 0.0],
			["Pelvis", j["Pelvis"] + Vector3(s * 0.226 * k, -0.035, 0.02), Vector3(0.036, 0.100, 0.112) * k, PALE, 0.4, up, 0.12],
			[side + "UpperArm", ua + Vector3(s * 0.030, 0.012, 0), Vector3(0.114, 0.100, 0.124) * k, PALE, 0.7, (up * 1.2 + arm).normalized(), -0.10],
			[side + "UpperArm", ua + Vector3(s * 0.030, 0.012, 0) - arm * 0.066, Vector3(0.110, 0.018, 0.120) * k, TRIM, 0.6, (up * 1.2 + arm).normalized(), 0.0],
			[side + "UpperArm", ua.lerp(fa, 0.60), Vector3(0.098, ua.distance_to(fa) * 0.30, 0.103) * Vector3(k, 1, k), DARK, 0.6, arm, 0.0],
			[side + "Forearm", fa, Vector3(0.090, 0.072, 0.096) * k, DARK, 0.8, arm, 0.0],
			[side + "Forearm", fa.lerp(ha, 0.56), Vector3(0.086, fa.distance_to(ha) * 0.40, 0.092) * Vector3(k, 1, k), PALE, 0.5, fore, 0.14],
			[side + "Forearm", fa.lerp(ha, 0.90), Vector3(0.070, 0.016, 0.078) * k, TRIM, 0.5, fore, 0.0],
			[side + "Hand", ha - fore * 0.045, Vector3(0.056, 0.056, 0.066) * k, DARK, 0.6, fore, 0.0],
			["%sThigh" % side, th.lerp(ca, 0.46) + Vector3(s * 0.018, 0, 0.008), Vector3(0.118, th.distance_to(ca) * 0.34, 0.146) * Vector3(k, 1, k), PALE, 0.5, leg, 0.12],
			["%sThigh" % side, th.lerp(ca, 0.80), Vector3(0.104, 0.055, 0.118) * k, DARK, 0.7, leg, 0.0],
			["%sCalf" % side, ca + Vector3(0, -0.005, 0.078), Vector3(0.074, 0.078, 0.052) * k, TRIM, 0.6, up, 0.0],
			["%sCalf" % side, ca.lerp(fo, 0.50), Vector3(0.104, ca.distance_to(fo) * 0.37, 0.118) * Vector3(k, 1, k), PALE, 0.5, shin, 0.06],
			["%sCalf" % side, ca.lerp(fo, 0.88), Vector3(0.088, 0.045, 0.100) * k, DARK, 0.6, shin, 0.0],
			["%sFoot" % side, Vector3(fo.x + s * 0.010, 0.066, fo.z + 0.050), Vector3(0.092, 0.070, 0.190) * k, DARK, 0.45, up, -0.12],
		])
	return out

## One rounded plate; `bone` < 0 leaves the skinning out.
static func _add(st: SurfaceTool, base: int, c: Vector3, half: Vector3, col: Color, r: float, axis: Vector3, taper: float, bone: int) -> int:
	var sides := 14
	var rings := 8
	var z := (Vector3(0, 0, 1) - axis * axis.z).normalized()
	var bas := Basis(axis.cross(z).normalized(), axis, z)
	var bend := func(v: float, e: float) -> float: return signf(v) * pow(absf(v), e)
	for i in range(rings + 1):
		var a := PI * (float(i) / rings - 0.5)
		for k in range(sides):
			var b := TAU * k / sides
			var p := Vector3(bend.call(cos(a), r) * bend.call(cos(b), r), bend.call(sin(a), r), bend.call(cos(a), r) * bend.call(sin(b), r))
			var q := 2.0 - r
			var n := Vector3(bend.call(cos(a), q) * bend.call(cos(b), q) / half.x, bend.call(sin(a), q) / half.y, bend.call(cos(a), q) * bend.call(sin(b), q) / half.z).normalized()
			var t := 1.0 + taper * p.y
			p = p * half * Vector3(t, 1, t)
			st.set_normal(bas * n)
			st.set_color(col)
			if bone >= 0:
				st.set_bones(PackedInt32Array([bone, 0, 0, 0]))
				st.set_weights(PackedFloat32Array([1, 0, 0, 0]))
			st.add_vertex(c + bas * p)
	for i in range(rings):
		for k in range(sides):
			var o := base + i * sides
			var k2 := (k + 1) % sides
			for v in [o + k, o + k2, o + sides + k, o + k2, o + sides + k2, o + sides + k]:
				st.add_index(v)
	return base + (rings + 1) * sides

static func _build(j: Dictionary, bones: Dictionary) -> ArrayMesh:
	_materials()
	var mesh := ArrayMesh.new()
	for lit in [false, true]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 0
		for pl in _plates(j):
			if (pl[3] == GLOW) == lit:
				n = _add(st, n, pl[1], pl[2], pl[3], pl[4], pl[5], pl[6], int(bones.get(pl[0], -1)) if not bones.is_empty() else -1)
		st.set_material(_light if lit else _paint)
		st.commit(mesh)
	return mesh

## Puts the armour over somebody's expedition suit, or takes it off again.
static func dress(model: Node3D, gender: String, on: bool) -> void:
	var sk := Looks.skeleton(model)
	var mi: MeshInstance3D = sk.get_node_or_null("Armor")
	if mi == null and on:
		var suit: MeshInstance3D = sk.get_node("Suit")
		var key := "worn_" + gender
		if not _meshes.has(key):
			var bones := {}
			for i in range(suit.skin.get_bind_count()):
				bones[str(suit.skin.get_bind_name(i)).trim_prefix("Bip01 ")] = i
			_meshes[key] = _build(JOINTS[gender], bones)
		mi = MeshInstance3D.new()
		mi.name = "Armor"
		mi.mesh = _meshes[key]
		mi.skin = suit.skin
		mi.visibility_range_end = 130.0
		sk.add_child(mi)
		mi.skeleton = NodePath("..")
	if mi:
		mi.visible = on
	var head := sk.get_node_or_null("Head") as MeshInstance3D # closed helmet: hair and face are not drawn
	if head:
		head.visible = not on

## The rack inside a truck; returns the suits, so that the ones in use can be hidden.
static func rack(p: Node3D, at: Vector3, step: float, turn: float) -> Array[MeshInstance3D]:
	if not _meshes.has("rack"):
		var j: Dictionary = JOINTS["m"].duplicate()
		j["Forearm"] = j["UpperArm"] + Vector3(0.045, -0.28, 0.0)
		j["Hand"] = j["Forearm"] + Vector3(0.0, -0.25, 0.05)
		_meshes["rack"] = _build(j, {})
	var out: Array[MeshInstance3D] = []
	for i in range(COUNT):
		var x := at.x + i * step
		Decor.box(p, Vector3(step - 0.05, 0.05, 0.44), Vector3(x, at.y + 0.025, at.z), "dark")
		Decor.box(p, Vector3(step - 0.10, 0.012, 0.03), Vector3(x, at.y + 0.055, at.z - 0.19), "orange")
		Decor.box(p, Vector3(0.05, 1.50, 0.04), Vector3(x, at.y + 0.80, at.z + 0.20), "steel")
		Decor.box(p, Vector3(0.24, 0.05, 0.05), Vector3(x, at.y + 1.44, at.z + 0.18), "steel")
		var mi := MeshInstance3D.new()
		mi.mesh = _meshes["rack"]
		mi.position = Vector3(x, at.y + 0.055, at.z)
		mi.rotation_degrees.y = 180.0 + turn
		mi.scale = Vector3.ONE * 0.93
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.add_child(mi)
		out.append(mi)
	return out
