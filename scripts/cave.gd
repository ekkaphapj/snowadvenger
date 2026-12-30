class_name Cave
extends Building
## A cave below the mountains. Instead of boxes it has two height fields, the floor and the roof, and a third that
## says how far the nearest wall is; all three are made by tools/caves and lie on the same grid.
## Everything a Building can be asked works here too, so people, animals, bullets and the camera need to know nothing new.

const ROOM := 0.34 # how close to the rock a person can stand

static var _mats: Dictionary = {}

var id: String
var world: AntarcticWorld
var side: float = 1.0
var zones: Array = []
var poi: Dictionary = {}          # name -> place in the world
var tint: Color

var _x0: float
var _z0: float
var _c: float
var _nx: int
var _nz: int
var _floor: PackedFloat32Array
var _roof: PackedFloat32Array
var _walk: PackedFloat32Array
var _zone: PackedByteArray
var _snow: MeshInstance3D

const LOOK := { # rock, pale, veins; what the air looks like a long way off; light between the lamps
	"crystal": [Color(0.16, 0.34, 0.50), Color(0.66, 0.84, 0.95), Color(0.0, 0.0, 0.0), Color(0.010, 0.030, 0.060), Color(0.30, 0.55, 0.95)],
	"city": [Color(0.13, 0.16, 0.20), Color(0.50, 0.60, 0.68), Color(0.0, 0.0, 0.0), Color(0.008, 0.012, 0.022), Color(0.36, 0.46, 0.70)],
	"hive": [Color(0.15, 0.10, 0.20), Color(0.50, 0.46, 0.62), Color(0.75, 0.16, 0.62), Color(0.022, 0.008, 0.030), Color(0.55, 0.38, 0.80)],
}

static func _shader(file: String, set_: Dictionary) -> ShaderMaterial:
	return Scenery.shader_material("res://assets/shaders/%s.gdshader" % file, set_)

## Hewn stone for what stands on its own: walls, doors, dead trees.
static func rock(c: Color) -> ShaderMaterial:
	var k := "rock" + c.to_html()
	if not _mats.has(k):
		_mats[k] = _shader("cave_thing", {"tint": c, "rough": 0.8, "bump": 0.8, "dim": 0.012, "bumps": load("res://assets/pbr/rock_face_03/nor.jpg")})
	return _mats[k]

func _material(part: String) -> Material:
	var key := id + part if part == "wall" else part
	if _mats.has(key):
		return _mats[key]
	var l: Array = LOOK[id]
	var m: Material
	match part:
		"wall": m = _shader("cave_wall", {"mouth": global_position, "turn": side, "deep": l[0], "pale": l[1], "vein": l[2], "bumps": load("res://assets/pbr/rock_face_03/nor.jpg")})
		"crystal", "glyph", "egg": m = _shader("cave_glow", {"solid": 0.0 if part == "crystal" else (1.0 if part == "glyph" else 0.55), "beat": 1.0 if part == "egg" else 0.35})
		"snow": m = world._mat_terrain
		_: m = _shader("cave_thing", {"tint": {"stone": Color(0.27, 0.29, 0.33), "ice": Color(0.45, 0.68, 0.85), "flesh": Color(0.30, 0.13, 0.24), "bone": Color(0.70, 0.64, 0.52), "web": Color(0.80, 0.84, 0.92), "cocoon": Color(0.62, 0.62, 0.68)}[part],
			"rough": {"stone": 0.75, "ice": 0.12, "flesh": 0.35}.get(part, 0.8), "bumps": load("res://assets/pbr/rock_face_03/nor.jpg"), "bump": 0.8 if part in ["stone", "flesh"] else 0.0})
	_mats[key] = m
	return m

func setup(w: AntarcticWorld, name_: String, label: String) -> void:
	world = w
	id = name_
	title = label
	name = "Cave_" + id
	var d: Resource = load("res://assets/caves/%s.res" % id)
	var o: Array = d.get_meta("origin")
	side = d.get_meta("side")
	tint = LOOK[id][3]
	w.add_child(self)
	global_position = Vector3(o[0], o[1], o[2])
	var g: Array = d.get_meta("grid")
	_x0 = g[0]
	_z0 = g[1]
	_c = g[2]
	_nx = int(g[3])
	_nz = int(g[4])
	_floor = _field(d, "floor")
	_roof = _field(d, "ceil")
	_walk = _field(d, "walk")
	_zone = d.get_meta("zone")
	zones = d.get_meta("zones")
	var far := _x0 + (_nx - 1) * _c
	outer = Rect2(_x0 if side > 0.0 else -far, _z0, far - _x0, (_nz - 1) * _c)
	reach = outer
	for p in d.get_meta("parts"):
		var mi := MeshInstance3D.new()
		mi.mesh = p[1]
		mi.material_override = _material(p[0])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if p[0] == "snow":
			shell.add_child(mi)
			_snow = mi
			mi.visibility_range_end = 260.0
		else:
			interior.add_child(mi)
	for l in d.get_meta("lamps"):
		lamp(Vector3(float(l[0]) * side, l[1], l[2]), Color(l[3], l[4], l[5]), l[6], l[7])
	for k in d.get_meta("poi"):
		var q: Array = d.get_meta("poi")[k]
		poi[k] = global_position + Vector3(float(q[0]) * side, q[1], q[2])
	for q in d.get_meta("pools"):
		_water(Vector3(float(q[0]) * side, q[1], q[2]), q[3])
	var pts: Array = d.get_meta("nav")
	for i in range(pts.size()):
		nav.add_point(i, Vector3(float(pts[i][0]) * side, pts[i][1], pts[i][2]))
	for e in d.get_meta("edges"):
		nav.connect_points(int(e[0]), int(e[1]))
	gate_out = Vector3(-3.5 * side, floor_local(-3.5, 0.0), 0.0)
	gate_in = Vector3(3.0 * side, floor_local(3.0, 0.0), 0.0)
	interior.visible = false
	_entrance()

func _field(d: Resource, k: String) -> PackedFloat32Array:
	var img: Image = (d.get_meta(k) as Image).duplicate()
	img.convert(Image.FORMAT_RF)
	return img.get_data().to_float32_array()

func _water(at: Vector3, r: float) -> void:
	var p := PlaneMesh.new()
	p.size = Vector2.ONE * r * 2.6
	var mi := MeshInstance3D.new()
	mi.mesh = p
	mi.position = at
	mi.material_override = _shader("cave_water", {})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	interior.add_child(mi)

## What can be seen of it from the road.
func _entrance() -> void:
	var ice := Creature._material("white_king", "ice")
	for i in range(10):
		var s := -1.0 if i % 2 else 1.0
		var x := 1.0 + int(i / 2) * 3.6
		var z := s * (5.0 + (i % 3) * 0.7)
		var g := Vector3(global_position.x + x * side, 0, global_position.z + z)
		var y := world.get_terrain_height(g.x, g.z) - global_position.y
		var tall := 3.0 + int(i / 2) * 1.25
		var mi := world._add_mesh(shell, Scenery.ice_cluster(80 + i % 7), Vector3(x * side, y - 0.5, z), ice if id != "city" else rock(Color(0.10, 0.10, 0.12)), i * 47.0)
		mi.scale = Vector3(3.0, tall, 3.0)
		mi.rotation_degrees.x = s * -13.0
	if id == "hive":
		for i in range(5): # ribs over the way in
			var x := 1.5 + i * 2.6
			var p := PackedVector3Array()
			for k in range(9):
				var a := lerpf(0.0, PI, k / 8.0)
				p.append(Vector3(x * side + sin(a) * 1.2, world.get_terrain_height(global_position.x + x * side, global_position.z) - global_position.y - 0.7 + sin(a) * (4.4 + i * 0.3), cos(a) * 4.7))
			world._add_mesh(shell, FarSites._bend(p, 0.30, 0.14), Vector3.ZERO, FarSites._mat("bone"))
	var l := OmniLight3D.new()
	l.light_color = {"crystal": Color(0.3, 0.75, 1.0), "city": Color(1.0, 0.35, 0.18), "hive": Color(0.85, 0.35, 1.0)}[id]
	l.light_energy = 3.0
	l.omni_range = 17.0
	l.position = Vector3(11.0 * side, 0.0, 0.0)
	world._fade_light(l, 150.0, 40.0)
	shell.add_child(l)
	Scenery.merge_below(shell, [_snow], "Entrance", 320.0, false)

# ------------------------------------------------------------------ the three fields
func _at(a: PackedFloat32Array, x: float, z: float) -> float:
	var u := clampf((x - _x0) / _c, 0.0, _nx - 1.001)
	var v := clampf((z - _z0) / _c, 0.0, _nz - 1.001)
	var i := int(u)
	var j := int(v)
	var k := j * _nx + i
	return lerpf(lerpf(a[k], a[k + 1], u - i), lerpf(a[k + _nx], a[k + _nx + 1], u - i), v - j)

func _zone_at(x: float, z: float) -> int:
	var i := int(round((x - _x0) / _c))
	var j := int(round((z - _z0) / _c))
	return 255 if i < 0 or j < 0 or i >= _nx or j >= _nz else _zone[j * _nx + i]

func floor_local(x: float, z: float) -> float:
	return _at(_floor, x, z)

## Metres of room between the floor and the roof at a place in the world.
func headroom(p: Vector3) -> float:
	var x := (p.x - global_position.x) * side
	var z := p.z - global_position.z
	return minf(30.0, _at(_roof, x, z) - _at(_floor, x, z))

func wall_far(p: Vector3) -> float:
	return _at(_walk, (p.x - global_position.x) * side, p.z - global_position.z)

## 0 at the entrance, 1 where no daylight reaches.
func depth(p: Vector3) -> float:
	return smoothstep(4.0, 19.0, (p.x - global_position.x) * side) if covers(p) else 0.0

# ------------------------------------------------------------------ what a Building is asked
func near(p: Vector3, margin: float = 0.0) -> bool:
	var x := (p.x - global_position.x) * side
	var z := p.z - global_position.z
	if margin > 5.0:
		return x > _x0 - margin and x < _x0 + _nx * _c + margin and z > _z0 - margin and z < _z0 + _nz * _c + margin
	var on := _zone_at(x, z) != 255
	if not on and margin > 1.0:
		on = _zone_at(x + margin, z) != 255 or _zone_at(x, z + margin) != 255 or _zone_at(x, z - margin) != 255
	return on and p.y - global_position.y < _at(_roof, x, z) + 1.0

func covers(p: Vector3, _margin: float = 0.0) -> bool:
	if not near(p):
		return false
	var x := (p.x - global_position.x) * side
	var z := p.z - global_position.z
	return _at(_roof, x, z) - _at(_floor, x, z) > 0.25

func room_at(p: Vector3) -> String:
	if not covers(p):
		return ""
	var k := _zone_at((p.x - global_position.x) * side, p.z - global_position.z)
	return title if k == 255 else str(zones[k])

func floor_at(p: Vector3) -> float:
	return global_position.y + _at(_floor, (p.x - global_position.x) * side, p.z - global_position.z)

func resolve(old_pos: Vector3, new_pos: Vector3, radius: float = 0.3, tall: float = 1.5) -> Vector3:
	var was := covers(old_pos)
	var now := covers(new_pos)
	if not was and not now:
		return new_pos
	var p := super.resolve(old_pos, new_pos, radius, tall)
	var x := (p.x - global_position.x) * side
	if not was:
		# Over the edge of the way down: only where it is no more than a step.
		return p if absf(floor_at(p) - old_pos.y) < 0.9 else old_pos
	if x < 2.5:
		return p
	if not covers(p):
		return old_pos
	var want := ROOM * 0.6 if radius < 0.35 else ROOM
	for i in range(4):
		var w := wall_far(p)
		if w >= want:
			return p
		var e := 0.35
		var g := Vector3(wall_far(p + Vector3(e, 0, 0)) - wall_far(p - Vector3(e, 0, 0)), 0, wall_far(p + Vector3(0, 0, e)) - wall_far(p - Vector3(0, 0, e)))
		if g.length() < 0.001:
			return old_pos
		p += g.normalized() * (want - w + 0.01)
	return p if wall_far(p) > want * 0.4 else old_pos

func trace(a: Vector3, b: Vector3, thick: float = 0.0) -> float:
	var ia := near(a)
	if not ia and not near(b):
		return 1.0
	var best := super.trace(a, b, thick)
	var length := maxf(a.distance_to(b), 0.001)
	var n := clampi(int(length / 0.45) + 1, 2, 90)
	for i in range(1, n + 1):
		var t := float(i) / n
		if t >= best:
			break
		if _in_rock(a.lerp(b, t)):
			var lo := (i - 1.0) / n
			for k in range(3):
				var m := (lo + t) * 0.5
				if _in_rock(a.lerp(b, m)):
					t = m
				else:
					lo = m
			return lo
	return best

func _in_rock(p: Vector3) -> bool:
	var x := (p.x - global_position.x) * side
	var z := p.z - global_position.z
	if _zone_at(x, z) != 255:
		var y := p.y - global_position.y
		var f := _at(_floor, x, z)
		var r := _at(_roof, x, z)
		if r - f > 0.12 and y > f and y < r:
			return false
	return p.y < world.get_terrain_height(p.x, p.z) - 0.2

func _walkable(a: Vector3, b: Vector3) -> bool:
	var d := b - a
	var n := clampi(int(Vector2(d.x, d.z).length() / 0.45) + 1, 1, 60)
	for i in range(n + 1):
		var q := a + d * (float(i) / n)
		if q.x * side > 2.0 and _at(_walk, q.x * side, q.z) < 0.16:
			return false
	var lift := Vector3(0, 0.7, 0)
	for s in solids:
		if s.intersects_segment(a + lift, b + lift) != null:
			return false
	return true

func show_storey(_y: float) -> void:
	pass

## A wall of ice that closes a passage until something opens it. Turns with the side of the road.
func barrier(at: Vector3, size: Vector3) -> AABB:
	var l := at - global_position
	var b := AABB(l - Vector3(size.x * 0.5, 1.0, size.z * 0.5), size)
	solids.append(b)
	return b
