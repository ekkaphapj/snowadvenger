class_name Depths
extends Node3D
## What happens in the caves and at the gate of Omega.
## Everything that has been done is a flag with a short name. Every game applies the same flags, so friends, people who
## join later and a saved game all find the same doors open. Only the game that runs the animals sends monsters.

static var I: Depths

const HEART := {"crystal": "c_heart", "city": "b_heart", "hive": "h_heart"}
const OUT := {"crystal": "c_out", "city": "b_out", "hive": "h_out"}
const GATE := -2322.0
const TONES := [1.0, 1.2599, 1.4983, 2.0]
const HUES := [Color(0.25, 0.6, 1.0), Color(0.68, 0.32, 1.0), Color(0.22, 1.0, 0.72), Color(1.0, 0.62, 0.2)]
const SONG := [3, 5]             # how long each verse is
const FALL := 62.0               # seconds until the hive has come down

# cave, where somebody has to walk, how near, what comes, where from
const AMBUSH := {
	"x_c1": ["crystal", "lairA", 8.0, ["mid", "lairA"]], "x_c2": ["crystal", "lairD", 6.0, ["lairD", "lairD"]], "x_c3": ["crystal", "lairC", 11.0, ["lairC"]],
	"x_h1": ["hive", "lairA", 8.5, ["lairA", "lairA"]], "x_h2": ["hive", "lairB", 6.0, ["lairB", "lairB"]], "x_h3": ["hive", "lairC", 6.0, ["lairC", "lairC"]], "x_h4": ["hive", "lairD", 5.0, ["lairD"]],
}

var world: AntarcticWorld
var player: PlayerController
var wildlife: Wildlife
var cruiser: SnowCruiser
var missions: Missions

var flags: Dictionary = {}
var song: Array[int] = []

var _stones: Array[Node3D] = []
var _hearts: Dictionary = {}     # cave -> node
var _fires: Array[Node3D] = []
var _nodes: Array[Node3D] = []
var _node_hp: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _doors: Dictionary = {}      # cave -> [node, AABB]
var _statues: Dictionary = {}    # name of the place -> node
var _cast: Dictionary = {}       # name -> creature, while its cave is awake
var _awake: Dictionary = {}      # cave -> seconds since somebody was there
var _tick: float = 0.0
var _tries: Array[int] = []
var _verse: int = 0
var _singing: float = -1.0
var _sung: int = 0
var _lighting: int = -1
var _light_t: float = 0.0
var _fall: float = 0.0
var _rock_in: float = 0.0
var _step_in: float = 0.0
var _ringing: Array = []         # crystals that were struck in the listener's room
var _beat_in: float = 0.0
var _gate: Node3D
var _leaves: Array[Node3D] = []
var _plinths: Array[Node3D] = []
var _gate_box: AABB
var _dimmed: float = 1.0

func build() -> void:
	I = self
	_build_crystal(world.caves["crystal"])
	_build_city(world.caves["city"])
	_build_hive(world.caves["hive"])
	_build_gate()

# ------------------------------------------------------------------ things that can be touched
func _lamp(at: Node3D, col: Color, e: float, r: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = e
	l.omni_range = r
	at.add_child(l)
	return l

func _lit(col: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col * 0.35
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	m.rim_enabled = true
	return m

func _gem(col: Color, tall: float) -> ShaderMaterial:
	return Scenery.shader_material("res://assets/shaders/cave_glow.gdshader", {"own": Vector3(col.r, col.g, col.b) * 1.5, "tall": tall, "beat": 0.2})

func _put(b: Cave, at: Vector3) -> Node3D:
	var n := Node3D.new()
	b.interior.add_child(n)
	n.global_position = at
	return n

func _heart(b: Cave, col: Color) -> void:
	var n := _put(b, b.poi["heart"] + Vector3(0, 0.0, 0))
	if b.id != "city":
		for i in range(3):
			world._add_cyl(n, 0.75 - i * 0.18, 0.3, Vector3(0, 0.1 + i * 0.28, 0), Cave.rock(Color(0.21, 0.23, 0.27)))
	var g := Node3D.new()
	g.name = "Gem"
	n.add_child(g)
	g.position = Vector3(0, 1.55, 0)
	for s in [1.0, -1.0]:
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = 0.26
		c.height = 0.52
		c.radial_segments = 6
		world._add_mesh(g, c, Vector3(0, 0.26 * s, 0), _lit(col, 4.5)).rotation_degrees.x = 0.0 if s > 0.0 else 180.0
	_lamp(g, col, 2.4, 9.0)
	_hearts[b.id] = n

func _build_crystal(b: Cave) -> void:
	for i in range(4):
		var n := _put(b, b.poi["song%d" % i])
		var mi := world._add_mesh(n, Scenery.ice_cluster(12 + i * 3), Vector3(0, -0.2, 0), _gem(HUES[i], 3.2), i * 77.0)
		mi.scale = Vector3(2.0, 3.0, 2.0)
		n.set_meta("mat", mi.material_override)
		n.set_meta("lamp", _lamp(n, HUES[i], 0.0, 13.0))
		(n.get_meta("lamp") as OmniLight3D).position.y = 2.2
		_stones.append(n)
	var m := _put(b, b.poi["mural"])
	var slab := world._add_box(m, Vector3(2.1, 2.7, 0.35), Vector3(0, 1.2, 0), Cave.rock(Color(0.21, 0.23, 0.27)), Vector3(-6, 0, 0))
	slab.name = "Slab"
	for i in range(4):
		world._add_box(m, Vector3(0.32, 0.32, 0.06), Vector3(-0.66 + i * 0.44, 1.55, 0.2), _lit(HUES[i], 2.2), Vector3(-6, 0, 45))
	for i in range(5):
		world._add_box(m, Vector3(1.2 - (i % 2) * 0.4, 0.05, 0.05), Vector3(0, 1.05 - i * 0.17, 0.21), FarSites._mat("glyph"))
	# the wall of ice in front of the heart
	var w := _put(b, b.poi["ice"])
	for i in range(9):
		var mi := world._add_mesh(w, Scenery.ice_cluster(30 + i), Vector3(-3.4 + i * 0.85, -0.5, (i % 2) * 0.5 - 0.2), Creature._material("white_king", "ice"), i * 61.0)
		mi.scale = Vector3(1.9, 4.6 + (i * 5) % 4 * 0.6, 1.9)
	_doors["crystal"] = [w, Vector3(8.0, 7.5, 1.3)]
	_heart(b, Color(0.35, 0.8, 1.0))
	_note(b, "note")
	b.add_loot("dc_1", "weapon:carbine", "ปืนไรเฟิลอัตโนมัติ 5.56", 1.0, b.poi["crate1"] - b.global_position, Bases.loot_model("weapon:carbine"))
	b.add_loot("dc_2", "ammo:556", "กระสุน 5.56", 120.0, b.poi["crate2"] - b.global_position, Bases.loot_model("ammo:556"))
	b.add_loot("dc_3", "medkit", "ชุดปฐมพยาบาล", 1.0, b.poi["camp"] - b.global_position, Bases.loot_model("medkit"))
	var tent := _put(b, b.poi["camp"] + Vector3(1.6 * b.side, 0, 1.4))
	for s in [-1.0, 1.0]:
		world._add_box(tent, Vector3(0.06, 1.9, 2.6), Vector3(s * 0.62, 0.75, 0), world._mat_module_orange, Vector3(0, 0, s * 38.0))
	world._add_box(tent, Vector3(0.8, 0.14, 1.9), Vector3(0, 0.1, 0), world._mat_dark_steel)

func _note(b: Cave, at: String) -> void:
	var n := _put(b, b.poi[at])
	world._add_box(n, Vector3(0.5, 0.55, 0.4), Vector3(0, 0.27, 0), world._mat_crate, Vector3(0, 20, 0))
	world._add_box(n, Vector3(0.30, 0.04, 0.22), Vector3(0, 0.57, 0), world._mat_flag_red, Vector3(0, 34, 0))
	_lamp(n, Color(1.0, 0.75, 0.45), 0.8, 4.0).position.y = 1.2

func _build_city(b: Cave) -> void:
	var mesh := _statue_mesh()
	var mat: Material = Creature._material("watcher", "hide")
	for k in b.poi:
		if not (str(k).begins_with("s") or str(k).begins_with("w")) or not str(k).substr(1).is_valid_int():
			continue
		var n := _put(b, b.poi[k])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.set_surface_override_material(0, mat)
		n.add_child(mi)
		var big := 2.1 if k in ["s8", "s9"] else 1.0
		mi.scale = Vector3.ONE * big
		var mid: Vector3 = {"s4": b.poi["fire0"], "w4": b.poi["fire0"], "s5": b.poi["fire1"], "w5": b.poi["fire1"], "s6": b.poi["heartwatch"], "s7": b.poi["heartwatch"], "w6": b.poi["heartwatch"], "w7": b.poi["heartwatch"], "s8": b.poi["note"] + Vector3(-9 * b.side, 0, -4), "s9": b.poi["note"] + Vector3(-9 * b.side, 0, -4)}.get(k, Vector3(b.poi[k].x, 0, b.global_position.z))
		var d: Vector3 = mid - b.poi[k]
		n.rotation.y = atan2(d.x, d.z)
		_statues[k] = n
		if big > 1.0:
			b.solid(Vector3(1.6, 5.0, 1.6), b.poi[k] - b.global_position + Vector3(0, 2.0, 0))
	for i in range(3):
		var f := _put(b, b.poi["fire%d" % i] + Vector3(0, 1.35, 0))
		var q := QuadMesh.new()
		q.size = Vector2(1.5, 2.2)
		q.center_offset = Vector3(0, 0.95, 0)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = Scenery.shader_material("res://assets/shaders/flame.gdshader")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.add_child(mi)
		_lamp(f, Color(1.0, 0.55, 0.22), 3.6, 15.0).position.y = 1.2
		f.visible = false
		_fires.append(f)
	var door := _put(b, b.poi["door"])
	world._add_box(door, Vector3(6.6, 7.4, 0.7), Vector3(0, 3.0, 0), Cave.rock(Color(0.21, 0.23, 0.27)))
	for i in range(3):
		var m := world._add_box(door, Vector3(0.7, 0.7, 0.1), Vector3(-1.4 + i * 1.4, 2.6 + (0.5 if i == 1 else 0.0), -0.38), FarSites._mat("dead"), Vector3(0, 0, 45))
		m.name = "Mark%d" % i
	_doors["city"] = [door, Vector3(6.8, 7.5, 1.0)]
	for i in range(2):
		var n := _put(b, b.poi["lure%d" % i])
		world._add_mesh(n, Scenery.ice_cluster(50 + i), Vector3(0, -0.2, 0), _gem(Color(0.75, 0.4, 1.0), 1.8), i * 80.0).scale = Vector3(1.3, 1.9, 1.3)
	_heart(b, Color(1.0, 0.25, 0.12))
	_note(b, "note")
	b.add_loot("db_1", "ammo:12g", "ลูกซอง 12 เกจ", 24.0, b.poi["crate1"] - b.global_position, Bases.loot_model("ammo:12g"))
	b.add_loot("db_2", "medkit", "ชุดปฐมพยาบาล", 2.0, b.poi["crate2"] - b.global_position, Bases.loot_model("medkit"))
	b.add_loot("db_3", "weapon:launcher", "เครื่องยิงระเบิด 40 มม.", 1.0, b.poi["crate3"] - b.global_position, Bases.loot_model("weapon:launcher"))

static var _statue: Mesh
func _statue_mesh() -> Mesh:
	if _statue == null:
		var s := (load("res://assets/life/watcher.glb") as PackedScene).instantiate()
		_statue = (s.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		s.free()
	return _statue

func _build_hive(b: Cave) -> void:
	for i in range(4):
		var n := _put(b, b.poi["node%d" % i])
		var g := Node3D.new()
		g.name = "Body"
		n.add_child(g)
		g.position.y = 1.25
		var s := SphereMesh.new()
		s.radius = 0.72
		s.height = 1.9
		s.radial_segments = 16
		s.rings = 9
		world._add_mesh(g, s, Vector3.ZERO, _lit(Color(1.0, 0.28, 0.62), 1.7))
		for k in range(7):
			var a := k * TAU / 7.0
			var c := cos(a)
			var z := sin(a)
			world._add_mesh(g, FarSites._bend(PackedVector3Array([Vector3(c * 0.35, 0.85, z * 0.35), Vector3(c * 0.78, 0.1, z * 0.78), Vector3(c * 0.9, -0.7, z * 0.9), Vector3(c * 1.9, -1.3, z * 1.9)]), 0.13, 0.05), Vector3.ZERO, FarSites._mat("flesh"))
		_lamp(g, Color(1.0, 0.35, 0.7), 2.2, 9.0)
		_nodes.append(n)
	_heart(b, Color(0.75, 0.35, 1.0))
	_note(b, "note")
	b.add_loot("dh_1", "ammo:762", "กระสุน 7.62", 200.0, b.poi["crate1"] - b.global_position, Bases.loot_model("ammo:762"))
	b.add_loot("dh_2", "medkit", "ชุดปฐมพยาบาล", 2.0, b.poi["crate2"] - b.global_position, Bases.loot_model("medkit"))
	b.add_loot("dh_3", "ammo:40mm", "ลูกระเบิด 40 มม.", 12.0, b.poi["crate3"] - b.global_position, Bases.loot_model("ammo:40mm"))

## The wall in front of Omega, from one mountain to the other.
func _build_gate() -> void:
	var cx := world.get_corridor_center_x(GATE)
	var y := world.get_terrain_height(cx, GATE)
	_gate = Node3D.new()
	add_child(_gate)
	_gate.global_position = Vector3(cx, y, GATE)
	var stone := Cave.rock(Color(0.21, 0.23, 0.27))
	var ice := Creature._material("white_king", "ice")
	var still := Node3D.new()
	_gate.add_child(still)
	for s in [-1.0, 1.0]:
		for i in range(19):
			var x: float = s * (12.0 + i * 5.2)
			var g := world.get_terrain_height(cx + x, GATE) - y
			var mi := world._add_mesh(still, Scenery.ice_cluster(60 + i % 9), Vector3(x, g - 1.5, (i % 3) * 1.2 - 1.2), ice, i * 53.0 + s * 20.0)
			mi.scale = Vector3(9.0, 13.0 + (i * 7) % 6 + (8.0 if i == 0 else 0.0), 7.0)
		world._add_box(still, Vector3(3.4, 17.0, 4.6), Vector3(s * 8.6, 7.0, 0), stone)
		world._add_box(still, Vector3(4.4, 1.6, 5.6), Vector3(s * 8.6, 0.2, 0), stone)
		world._add_box(still, Vector3(4.4, 1.4, 5.6), Vector3(s * 8.6, 15.0, 0), stone)
		for k in range(5):
			world._add_box(still, Vector3(0.9 if k % 2 else 1.6, 0.16, 0.12), Vector3(s * 8.6, 3.0 + k * 2.2, 2.36), FarSites._mat("glyph"))
	world._add_box(still, Vector3(21.5, 2.6, 4.8), Vector3(0, 15.6, 0), stone)
	for k in range(5):
		var c := world._add_mesh(still, Scenery.ice_cluster(70 + k), Vector3(-8.0 + k * 4.0, 16.4, 0), ice, k * 70.0)
		c.scale = Vector3(3.6, 5.0 + (2 - absi(k - 2)) * 2.4, 3.6)
	Scenery.merge_below(still, [], "Wall", 520.0)
	for s in [-1.0, 1.0]:
		var leaf := Node3D.new()
		_gate.add_child(leaf)
		leaf.set_meta("x", s * 3.5)
		leaf.position.x = s * 3.5
		world._add_box(leaf, Vector3(7.0, 14.6, 1.6), Vector3(0, 7.0, 0), stone)
		for k in range(4):
			world._add_box(leaf, Vector3(5.6 - k * 1.1, 0.14, 0.1), Vector3(0, 2.2 + k * 3.0, 0.84), FarSites._mat("glyph"))
		Scenery.merge_below(leaf, [], "Leaf", 520.0)
		_leaves.append(leaf)
	for i in range(3):
		var p := Node3D.new()
		_gate.add_child(p)
		var x: float = [-13.0, 13.0, 17.5][i]
		var z: float = [16.0, 16.0, 27.0][i]
		p.position = Vector3(x, world.get_terrain_height(cx + x, GATE + z) - y, z)
		for k in range(3):
			world._add_cyl(p, 1.0 - k * 0.24, 0.45, Vector3(0, 0.12 + k * 0.42, 0), stone)
		var gem := Node3D.new()
		gem.name = "Gem"
		p.add_child(gem)
		gem.position.y = 1.9
		var col: Color = [Color(0.35, 0.8, 1.0), Color(1.0, 0.25, 0.12), Color(0.75, 0.35, 1.0)][i]
		for s in [1.0, -1.0]:
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 0.3
			c.height = 0.6
			c.radial_segments = 6
			world._add_mesh(gem, c, Vector3(0, 0.3 * s, 0), _lit(col, 4.5)).rotation_degrees.x = 0.0 if s > 0.0 else 180.0
		var beam := world._add_cyl(gem, 0.10, 60.0, Vector3(0, 30.0, 0), _lit(col, 3.0))
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lamp(gem, col, 3.0, 14.0)
		gem.visible = false
		_plinths.append(p)
	_gate_box = AABB(Vector3(cx - 7.0, y - 3.0, GATE - 0.8), Vector3(14.0, 18.0, 1.6))
	world.wall_boxes.append(AABB(Vector3(cx - 110.0, y - 6.0, GATE - 1.5), Vector3(103.0, 22.0, 3.0)))
	world.wall_boxes.append(AABB(Vector3(cx + 7.0, y - 6.0, GATE - 1.5), Vector3(103.0, 22.0, 3.0)))

# ------------------------------------------------------------------ a new expedition
func reset(rng: RandomNumberGenerator) -> void:
	flags.clear()
	song.clear()
	for i in range(5):
		var k := rng.randi() % 4
		if i > 0 and k == song[i - 1]: # never the same one twice in a row
			k = (k + 1 + rng.randi() % 3) % 4
		song.append(k)
	_tries.clear()
	_verse = 0
	_singing = -1.0
	_lighting = -1
	_fall = 0.0
	_ringing.clear()
	_cast.clear()
	_awake.clear()
	for f in _fires:
		f.visible = false
	for i in range(4):
		_node_hp[i] = 260.0
		_nodes[i].visible = true
		_nodes[i].get_node("Body").visible = true
	for id in _hearts:
		_hearts[id].get_node("Gem").visible = id != "hive"
	for k in _statues:
		_statues[k].visible = true
	for i in range(3):
		(_doors["city"][0].get_node("Mark%d" % i) as MeshInstance3D).material_override = FarSites._mat("dead")
		_plinths[i].get_node("Gem").visible = false
	for id in _doors:
		_shut(id)
	for l in _leaves:
		l.position = Vector3(l.get_meta("x"), 0, 0)
	if not world.wall_boxes.has(_gate_box):
		world.wall_boxes.append(_gate_box)
	world.gate_shut = GATE
	_dim("city", 1.0)
	_dim("hive", 1.0)

func _shut(id: String) -> void:
	var b: Cave = world.caves[id]
	var n: Node3D = _doors[id][0]
	n.visible = true
	n.scale = Vector3.ONE
	n.global_position = b.poi["ice" if id == "crystal" else "door"]
	if not n.has_meta("box"):
		n.set_meta("box", b.barrier(n.global_position + Vector3(0, 0, 0), _doors[id][1]))
	elif not b.solids.has(n.get_meta("box")):
		b.solids.append(n.get_meta("box"))

func _open(id: String, live: bool) -> void:
	var b: Cave = world.caves[id]
	var n: Node3D = _doors[id][0]
	b.solids.erase(n.get_meta("box"))
	if not live:
		n.visible = false
		return
	AudioManager.play_at("gate_open" if id == "city" else "ice_crack", n.global_position, 4.0, 90.0)
	Combat.I.shake(n.global_position, 0.6)
	var t := create_tween()
	if id == "city":
		t.tween_property(n, "position:y", n.position.y + 6.6, 3.0)
	else:
		Combat.I.burst_snow(n.global_position + Vector3(0, 1.5, 0), 3.4)
		t.tween_property(n, "scale:y", 0.02, 1.1)
	t.tween_callback(func(): n.visible = false)

func _dim(id: String, k: float) -> void:
	var b: Cave = world.caves[id]
	for mi in b.interior.get_children():
		if mi is MeshInstance3D and mi.material_override is ShaderMaterial:
			mi.material_override.set_shader_parameter("dim", k)
	b.set_meta("dim", k)

# ------------------------------------------------------------------ flags
func has(f: String) -> bool:
	return flags.has(f)

func hearts() -> int:
	return HEART.values().filter(has).size()

func gate_ready() -> bool:
	return has("g_0") and has("g_1") and has("g_2")

func raise(f: String, tell: bool = true) -> void:
	if flags.has(f):
		return
	flags[f] = true
	if tell:
		NetworkManager.tell({"e": "deep", "f": f})
	_apply(f, true)
	missions.save_soon()

## Everything that is already done, from a saved game or from friends who have been here longer.
func restore(list: Array) -> void:
	for f in list:
		if not flags.has(f):
			flags[f] = true
			_apply(str(f), false)

func _apply(f: String, live: bool) -> void:
	match f:
		"c_song":
			_open("crystal", live)
			if live:
				GameState.notify("กำแพงน้ำแข็งแตกออก! ทางไปห้องหัวใจเปิดแล้ว", "good")
				missions.radio("ถ้ำตอบรับแล้ว! ข้างหลังกำแพงมีแสงเต้นเป็นจังหวะ... นั่นแหละหัวใจน้ำแข็งดวงแรก")
		"c_heart", "b_heart", "h_heart":
			var id: String = HEART.find_key(f)
			_hearts[id].get_node("Gem").visible = false
			if live:
				_took(id)
			elif id == "city":
				_dim("city", 0.16)
		"c_out", "b_out", "h_out":
			if live:
				var id: String = OUT.find_key(f)
				_fall = 0.0
				missions.win_deep({"crystal": "ถ้ำคริสตัลกระซิบ", "city": "นครใต้น้ำแข็ง", "hive": "รังราชินีใยน้ำแข็ง"}[id], {"crystal": 700, "city": 1000, "hive": 1500}[id], id)
			elif f == "h_out":
				_dim("hive", 0.5)
		"b_fire0", "b_fire1", "b_fire2":
			var i := int(f.right(1))
			_fires[i].visible = true
			(_doors["city"][0].get_node("Mark%d" % i) as MeshInstance3D).material_override = FarSites._mat("egg")
			if live:
				var n := 0
				for k in range(3):
					n += 1 if has("b_fire%d" % k) else 0
				AudioManager.play_at("flare", _fires[i].global_position, 0.0, 60.0, 0.7)
				GameState.notify("จุดไฟนิรันดร์แล้ว %d/3" % n, "good")
				if n == 1:
					missions.radio("เดี๋ยวนะ... เมื่อกี้รูปปั้นยืนอยู่ตรงนั้นหรือเปล่า? อย่าละสายตาจากพวกมัน!")
				if n >= 3 and _mine_to_say():
					raise("b_door")
		"b_door":
			_open("city", live)
			if live:
				GameState.notify("ประตูบัลลังก์เปิดแล้ว อยู่ด้านในสุดของห้องสะท้อนเสียง", "good")
		"h_node0", "h_node1", "h_node2", "h_node3":
			var i := int(f.right(1))
			_nodes[i].get_node("Body").visible = false
			if live:
				var n := 0
				for k in range(4):
					n += 1 if has("h_node%d" % k) else 0
				Combat.I.burst_snow(_nodes[i].global_position + Vector3(0, 1, 0), 1.6)
				AudioManager.play_at("web_snap", _nodes[i].global_position, 3.0, 60.0)
				AudioManager.play_sfx("queen_scream", -12.0, 1.1)
				GameState.notify("ทำลายหัวใจรัง %d/4" % n, "good")
				_send("weaver", [_nodes[i].global_position + Vector3(2.5, 0, 0), _nodes[i].global_position + Vector3(-2.0, 0, 1.5)], true)
				if n >= 4:
					missions.radio("ใยที่ห่อราชินีขาดหมดแล้ว! มันกำลังลงมา ระวังวงแสงบนพื้น แล้วอย่าหยุดเคลื่อนที่!")
		"h_queen":
			_hearts["hive"].get_node("Gem").visible = not has("h_heart")
			if live:
				GameState.notify("ราชินีล้มแล้ว! หัวใจน้ำแข็งอยู่กลางบัลลังก์", "good")
		"g_0", "g_1", "g_2":
			var i := int(f.right(1))
			_plinths[i].get_node("Gem").visible = true
			if live:
				AudioManager.play_at("crystal0", _plinths[i].global_position, 4.0, 120.0, [1.0, 0.75, 0.5][i])
				Combat.I.shake(_plinths[i].global_position, 0.6)
				var n := 0
				for k in range(3):
					n += 1 if has("g_%d" % k) else 0
				GameState.notify("วางหัวใจน้ำแข็ง %d/3" % n, "good")
				if not wildlife.following():
					missions.attack([["stalker", "stalker"], ["burrower", "stalker", "stalker"], ["hollow_bear"]][n - 1], _plinths[i].global_position, 46.0, player)
				if n == 3:
					missions.radio("หัวใจครบสามดวง! แต่... บัลลังก์ว่างเปล่า ราชาตื่นแล้ว! มันจะไม่ยอมให้ใครผ่านประตูไป!")
					if not wildlife.following():
						for c in wildlife.pool:
							if c.kind == "white_king" and c.alive:
								(c as Horror).wake()
		"g_open":
			world.gate_shut = -INF
			world.wall_boxes.erase(_gate_box)
			if live:
				AudioManager.play_sfx("gate_open", 2.0)
				Combat.I.shake(_gate.global_position, 0.9)
				var t := create_tween().set_parallel()
				for l in _leaves:
					t.tween_property(l, "position:y", -15.4, 5.0).set_trans(Tween.TRANS_SINE)
				missions.radio("ประตูเปิดแล้ว! Omega อยู่ข้างหน้านี่เอง ขับเข้าไปเลย ทุกคนรออยู่!")
			else:
				for l in _leaves:
					l.position.y = -15.4

## The heart is out of its place, and the cave knows it.
func _took(id: String) -> void:
	AudioManager.play_sfx("crystal_wrong", 0.0, 0.7)
	AudioManager.play_sfx("ice_crack", 2.0)
	Combat.I.shake(player.global_position, 0.7)
	var b: Cave = world.caves[id]
	match id:
		"crystal":
			GameState.notify("ได้หัวใจน้ำแข็งดวงแรก! ถ้ำทั้งถ้ำตื่นแล้ว หนีออกไป!", "danger")
			_send("weaver", [b.poi["drop"], b.poi["ice"] + Vector3(0, 0, 3), b.poi["song1"], b.poi["mid"]], true)
		"city":
			GameState.notify("ไฟในนครดับหมด! รูปปั้นทุกตัวตื่นแล้ว วิ่ง!", "danger")
			AudioManager.play_sfx("watcher_sting", 2.0, 0.8)
			var t := create_tween()
			t.tween_method(func(k: float): _dim("city", k), 1.0, 0.16, 2.2)
			_awake.erase("city") # they are all put out again, this time awake
		"hive":
			GameState.notify("รังกำลังถล่ม! หนีออกไปใน %.0f วินาที!" % FALL, "danger")
			_fall = FALL
			_send("weaver", [b.poi["e0"], b.poi["lairD"], b.poi["lairA"]], true)

func _mine_to_say() -> bool:
	return not NetworkManager.others_here() or NetworkManager.lead() == NetworkManager.player_id

# ------------------------------------------------------------------ monsters
func _send(kind: String, spots: Array, drop: bool = false) -> Array[Creature]:
	var out: Array[Creature] = []
	if wildlife.following():
		return out
	for at in spots:
		var p: Vector3 = at
		p.y = world.get_floor_height_for_player(p + Vector3(0, 0.4, 0))
		var c := wildlife.add(kind, p, randf() * TAU) as Dweller
		if c == null:
			break
		c.keep = true
		if drop:
			c.hang_up()
			c.wake()
		out.append(c)
	return out

## The queen calls for her children.
func brood() -> void:
	var b: Cave = world.caves["hive"]
	var n := wildlife.pool.filter(func(c): return c.kind == "weaver" and c.alive).size()
	if n < 3 + missions._crowd():
		_send("weaver", [b.poi[["e0", "e1", "e2", "e3"].pick_random()], b.poi[["e0", "e1", "e2", "e3"].pick_random()]], true)

func _people() -> Array:
	var out: Array = []
	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
		out.append(player.global_position)
	if SharedWorld.I:
		for f in SharedWorld.I.friends():
			if not f.aboard:
				out.append(f.global_position)
	return out

func _wake_caves(delta: float) -> void:
	var all := _people()
	for id in world.caves:
		var b: Cave = world.caves[id]
		var here := all.filter(func(p): return b.covers(p) and b.depth(p) > 0.05)
		if here.is_empty():
			if has(HEART[id]) and not has(OUT[id]):
				raise(OUT[id])
			if _awake.has(id):
				_awake[id] += delta
				if _awake[id] > 14.0:
					_awake.erase(id)
					for c in wildlife.pool:
						if c.visible and c.home == b:
							c.despawn()
					for k in _statues:
						if id == "city":
							_statues[k].visible = true
			continue
		if not _awake.has(id):
			_people_in(id, b)
		_awake[id] = 0.0
		_ambushes(id, b, here)
		if id == "city":
			_stir(b, here)

func _people_in(id: String, b: Cave) -> void:
	for c in wildlife.pool:
		if c.visible and c.home == b and c.state != "dead":
			c.despawn()
	match id:
		"city":
			_cast.clear()
			var all := has("b_heart")
			var list := ["w0", "w2", "w4", "w5"] if not all else ["w6", "w7", "w2", "w0"]
			for k in list:
				if has("x_" + k):
					continue
				var got := _send("watcher", [b.poi[k]])
				if got.is_empty():
					break
				var c := got[0] as Dweller
				c.asleep = not all
				var n: Node3D = _statues[k]
				c.yaw = n.rotation.y
				c.rotation.y = c.yaw
				n.visible = false
				_cast[k] = c
			if not has("x_listener"):
				var got := _send("listener", [b.poi["p2"]])
				if not got.is_empty():
					var c := got[0] as Dweller
					for i in range(5):
						c.patrol.append(b.poi["p%d" % i])
					_cast["listener"] = c
		"hive":
			if not has("h_queen"):
				var got := _send("queen", [b.poi["queen"]])
				if not got.is_empty():
					var c := got[0] as Dweller
					c.info = c.info.duplicate()
					c.info["hp"] = 4200.0 + 1200.0 * missions._crowd()
					c.hp = c.info["hp"]
					c.hang_up()
					_cast["queen"] = c

func _ambushes(id: String, b: Cave, here: Array) -> void:
	for k in AMBUSH:
		var a: Array = AMBUSH[k]
		if a[0] != id or has(k) or has(HEART[id]):
			continue
		if here.any(func(p): return p.distance_to(b.poi[a[1]]) < float(a[2])):
			raise(k)
			_send("weaver", (a[3] as Array).map(func(q): return b.poi[q] + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))), true)

## Which of the statues may move by now.
func _stir(b: Cave, here: Array) -> void:
	var deep := here.any(func(p): return (p.x - b.global_position.x) * b.side > 53.0)
	for k in _cast:
		var c = _cast[k]
		if not is_instance_valid(c) or not c.visible:
			continue
		if c.state == "dead":
			raise("x_" + str(k))
			continue
		if c.kind == "watcher" and c.asleep:
			if has("b_heart") or k in ["w0", "w2"] and (deep and has("b_fire0") or has("b_fire1") or has("b_fire0")) or k == "w4" and has("b_fire0") or k == "w5" and has("b_fire1"):
				c.asleep = false

# ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	var t := Time.get_ticks_msec() * 0.001
	var on_foot := GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE
	var p := player.global_position
	var b: Cave = world.cave_at(p) if on_foot else null
	if b:
		var g: Node3D = _hearts[b.id].get_node("Gem")
		g.rotation.y += delta * 1.1
		g.position.y = 1.55 + sin(t * 1.4) * 0.08
		_beat_in -= delta
		if g.visible and _beat_in <= 0.0 and p.distance_to(g.global_position) < 26.0:
			_beat_in = 2.4
			AudioManager.play_at("ice_heart", g.global_position, 0.0, 30.0)
		if b.id == "hive":
			for n in _nodes:
				n.get_node("Body").scale = Vector3.ONE * (1.0 + 0.07 * maxf(0.0, sin(t * 4.2)) * absf(sin(t * 2.1)))
		_footsteps(delta, b)
	_sing(delta)
	_ring(delta)
	if _lighting >= 0:
		_kindle(delta)
	if _fall > 0.0:
		_come_down(delta)
	for q in _plinths:
		q.get_node("Gem").rotation.y += delta
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.25
	if not wildlife.following():
		_wake_caves(0.25)
		if _cast.has("queen") and is_instance_valid(_cast["queen"]) and _cast["queen"].visible and _cast["queen"].home == world.caves["hive"]:
			var q: Dweller = _cast["queen"]
			if q.state == "dead":
				raise("h_queen")
			elif q.asleep and has("h_node0") and has("h_node1") and has("h_node2") and has("h_node3"):
				q.wake()
	else: # the statues that walk are not also standing in their places
		for k in _statues:
			var at: Vector3 = _statues[k].global_position
			if str(k).begins_with("w"):
				_statues[k].visible = not (_awake.has("city") or wildlife.pool.any(func(c): return c.kind == "watcher" and c.visible and c.alive)) or not k in (["w0", "w2", "w4", "w5"] if not has("b_heart") else ["w6", "w7", "w2", "w0"])

func _footsteps(delta: float, b: Cave) -> void:
	# What the listener hears of this player.
	if b.id != "city":
		return
	_step_in -= delta
	if _step_in > 0.0:
		return
	_step_in = 0.35
	var v := player._pace
	if v > 4.4:
		wildlife.noise(player.global_position, 21.0)
	elif v > 2.4:
		wildlife.noise(player.global_position, 6.5)

# ------------------------------------------------------------------ the singing crystals
func _flash(i: int) -> void:
	var n := _stones[i]
	var m: ShaderMaterial = n.get_meta("mat")
	var l: OmniLight3D = n.get_meta("lamp")
	AudioManager.play_at("crystal0", n.global_position, 5.0, 90.0, TONES[i])
	l.light_energy = 6.0
	var t := create_tween().set_parallel()
	t.tween_method(func(k: float): m.set_shader_parameter("dim", k), 7.0, 1.0, 0.9)
	t.tween_property(l, "light_energy", 0.0, 0.9)

func listen(tell: bool = true) -> void:
	if tell:
		NetworkManager.tell({"e": "deep", "l": 1})
	_tries.clear()
	_singing = 0.4
	_sung = 0

func _sing(delta: float) -> void:
	if _singing < 0.0:
		return
	_singing -= delta
	if _singing > 0.0:
		return
	if _sung < int(SONG[_verse]):
		_flash(song[_sung])
		_sung += 1
		_singing = 0.95
	else:
		_singing = -1.0
		if world.cave_at(player.global_position):
			GameState.notify("ตาคุณแล้ว แตะคริสตัลตามลำดับที่มันร้อง (%d เสียง)" % int(SONG[_verse]), "info")

func touch(i: int, tell: bool = true) -> void:
	if has("c_song") or _singing >= 0.0:
		return
	if tell:
		NetworkManager.tell({"e": "deep", "t": i})
	_flash(i)
	_tries.append(i)
	var k := _tries.size() - 1
	if _tries[k] != song[k]:
		_tries.clear()
		AudioManager.play_at("crystal_wrong", _stones[i].global_position, 5.0, 90.0)
		GameState.notify("เสียงเพี้ยน! ถ้ำโกรธแล้ว กลับไปฟังที่แผ่นหินอีกครั้ง", "danger")
		_send("weaver", [_stones[i].global_position + Vector3(2, 0, 2), _stones[(i + 1) % 4].global_position], true)
		return
	if _tries.size() < int(SONG[_verse]):
		return
	_tries.clear()
	if _verse + 1 < SONG.size():
		_verse += 1
		GameState.notify("ถูกต้อง! ฟังท่อนต่อไป", "good")
		listen(false)
		_singing = 1.8
		_send("weaver", [_stones[(i + 2) % 4].global_position], true)
	elif _mine_to_say():
		raise("c_song")

# ------------------------------------------------------------------ the eternal fires
func _kindle(delta: float) -> void:
	var at: Vector3 = world.caves["city"].poi["fire%d" % _lighting]
	if has("b_fire%d" % _lighting):
		_lighting = -1
		return
	if player.global_position.distance_to(at) > 3.6 or GameState.down_for > 0.0:
		_lighting = -1
		GameState.notify("อยู่ใกล้ ๆ กระถางไฟจนกว่าไฟจะติด", "warn")
		return
	var was := int(_light_t)
	_light_t += delta
	if int(_light_t) != was:
		AudioManager.play_sfx("bolt", -8.0, 1.4)
		Combat.I.mist(at + Vector3(0, 1.5, 0), 0.6)
	if _light_t >= 6.0:
		var i := _lighting
		_lighting = -1
		raise("b_fire%d" % i)

func progress() -> float:
	return _light_t / 6.0 if _lighting >= 0 else (_fall / FALL if _fall > 0.0 else -1.0)

func _ring(delta: float) -> void:
	for r in _ringing:
		r[1] -= delta
		r[2] -= delta
		if r[2] <= 0.0 and r[1] > 0.0:
			r[2] = 1.6
			AudioManager.play_at("crystal0", r[0], 2.0, 60.0, 0.63)
			if r[3]:
				wildlife.noise(r[0], 40.0)
	_ringing = _ringing.filter(func(r): return r[1] > 0.0)

func strike(i: int, tell: bool = true) -> void:
	if tell:
		NetworkManager.tell({"e": "deep", "s": i})
	_ringing.append([world.caves["city"].poi["lure%d" % i], 10.0, 2.2 if tell else 2.2, tell])

# ------------------------------------------------------------------ the hive comes down
func _come_down(delta: float) -> void:
	var b: Cave = world.caves["hive"]
	var was := _fall
	_fall = maxf(0.0, _fall - delta)
	var inside := GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and b.covers(player.global_position)
	if not inside:
		return
	Combat.I.shake(player.global_position, 0.28)
	_rock_in -= delta
	if _rock_in <= 0.0:
		_rock_in = lerpf(0.5, 1.1, _fall / FALL)
		var fwd := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
		var at := player.global_position + fwd * randf_range(1.0, 7.0) + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
		if b.covers(at):
			Combat.I.icefall([at], false)
		AudioManager.play_sfx("avalanche", -9.0, randf_range(0.7, 0.9)) if randf() < 0.18 else null
	for s in [45, 30, 15, 10, 5]:
		if was > s and _fall <= s:
			GameState.notify("เหลือ %d วินาที! ออกจากรัง!" % s, "danger")
	if _fall <= 0.0:
		GameState.hurt(55.0, "รังที่ถล่ม")
		if GameState.crew_health > 0.0:
			player.global_position = b.global_position + b.gate_out
			GameState.player_world_pos = player.global_position
			GameState.notify("ทีมช่วยขุดคุณออกมาจากหิมะได้ทัน!", "warn")

# ------------------------------------------------------------------ shots
## A heart of the hive on this line: how far away, and which.
func node_on_ray(from: Vector3, dir: Vector3, far: float) -> Vector2:
	var best := Vector2(far, -1)
	if world.cave_at(from) != world.caves["hive"]:
		return best
	for i in range(4):
		if has("h_node%d" % i):
			continue
		var to := _nodes[i].global_position + Vector3(0, 1.25, 0) - from
		var t := to.dot(dir)
		if t > 0.0 and t < best.x and (to - dir * t).length() < 0.95:
			best = Vector2(t, i)
	return best

func hit_node(i: int, dmg: float) -> void:
	_node_hp[i] -= dmg
	AudioManager.play_at("hit_flesh", _nodes[i].global_position, -2.0, 40.0)
	if _node_hp[i] <= 0.0:
		raise("h_node%d" % i)

func nodes_near(at: Vector3, r: float, dmg: float) -> void:
	for i in range(4):
		if not has("h_node%d" % i) and _nodes[i].global_position.distance_to(at) < r + 1.0:
			hit_node(i, dmg)

# ------------------------------------------------------------------ what the player can press
func prompt(p: Vector3) -> Dictionary:
	var b := world.cave_at(p)
	if b == null:
		return _gate_prompt(p)
	var near := func(k: String, r: float) -> bool: return p.distance_to(b.poi[k]) < r
	if near.call("heart", 2.7) and _hearts[b.id].get_node("Gem").visible:
		return {"do": "deep:heart:" + b.id, "prompt": "[E] หยิบหัวใจน้ำแข็ง", "sub": "หยิบแล้วต้องรีบหนีออกจากถ้ำ", "d": 0.4}
	if near.call("note", 2.2):
		return {"do": "deep:note:" + b.id, "prompt": "[E] อ่านบันทึก", "sub": "มีคนเคยมาถึงตรงนี้", "d": 1.0}
	match b.id:
		"crystal":
			if not has("c_song"):
				if near.call("mural", 2.6):
					return {"do": "deep:listen", "prompt": "[E] ฟังเพลงของถ้ำ", "sub": "จำลำดับแสงและเสียงของคริสตัล 4 สีรอบทะเลสาบ", "d": 0.6}
				for i in range(4):
					if near.call("song%d" % i, 2.6):
						return {"do": "deep:touch:%d" % i, "prompt": "[E] แตะคริสตัล%s" % ["สีฟ้า", "สีม่วง", "สีเขียว", "สีส้ม"][i], "sub": "ท่อนที่ %d • ถูกแล้ว %d/%d" % [_verse + 1, _tries.size(), int(SONG[_verse])], "d": 0.6}
		"city":
			for i in range(3):
				if not has("b_fire%d" % i) and near.call("fire%d" % i, 2.9):
					if _lighting == i:
						return {"do": "deep:none", "prompt": "กำลังจุดไฟ... %d%%" % int(_light_t / 6.0 * 100.0), "sub": "อยู่ใกล้ ๆ และคอยมองรูปปั้นไว้", "d": 0.5}
					return {"do": "deep:fire:%d" % i, "prompt": "[E] จุดไฟนิรันดร์", "sub": "ใช้เวลาครู่หนึ่ง อย่าละสายตาจากรูปปั้น", "d": 0.5}
			for i in range(2):
				if near.call("lure%d" % i, 2.2):
					return {"do": "deep:strike:%d" % i, "prompt": "[E] เคาะคริสตัลเสียง", "sub": "อีกสองวินาทีมันจะดังก้อง ล่อผู้ฟังมาทางนี้ แล้วรีบเดินหนี", "d": 0.8}
			if not has("b_door") and near.call("door", 3.4):
				return {"do": "deep:none", "prompt": "ประตูบัลลังก์ปิดอยู่", "sub": "ต้องจุดไฟนิรันดร์ให้ครบ 3 กระถาง", "d": 1.5}
		"hive":
			for i in range(4):
				if not has("h_node%d" % i) and near.call("node%d" % i, 2.8):
					return {"do": "deep:node:%d" % i, "prompt": "[E] ฟันหัวใจรัง", "sub": "หรือถอยไปยิงก็ได้ พวกมันจะลงมาจากเพดาน", "d": 0.5}
	return {}

func _gate_prompt(p: Vector3) -> Dictionary:
	if p.z > GATE + 45.0 or p.z < GATE - 10.0:
		return {}
	for i in range(3):
		if not has("g_%d" % i) and p.distance_to(_plinths[i].global_position) < 3.0:
			var f: String = HEART.values()[i]
			if has(f):
				return {"do": "deep:plinth:%d" % i, "prompt": "[E] วางหัวใจน้ำแข็ง", "sub": "พวกมันจะแห่กันมา เตรียมปืนรถให้พร้อม", "d": 0.5}
			return {"do": "deep:none", "prompt": "แท่นนี้ยังว่าง", "sub": "ต้องใช้หัวใจจาก" + ["ถ้ำคริสตัลกระซิบ", "นครใต้น้ำแข็ง", "รังราชินีใยน้ำแข็ง"][i], "d": 1.0}
	return {}

func use(what: String) -> void:
	var a := what.split(":")
	match a[1]:
		"heart": raise(HEART[a[2]])
		"listen":
			if _singing < 0.0:
				listen()
		"touch": touch(int(a[2]))
		"fire":
			_lighting = int(a[2])
			_light_t = 0.0
		"strike":
			if _ringing.is_empty():
				strike(int(a[2]))
		"node":
			AudioManager.play_sfx("knife_hit")
			hit_node(int(a[2]), 55.0)
		"plinth": raise("g_%d" % int(a[2]))
		"note": _read(a[2])

func _read(id: String) -> void:
	AudioManager.play_sfx("click")
	var txt: Array = {
		"crystal": ["บันทึกของหัวหน้าทีม 3", "คริสตัลพวกนี้ร้องเพลงได้จริง ๆ เราแตะตามลำดับที่มันร้อง แล้วกำแพงน้ำแข็งก็สั่น\nแต่ถ้าแตะผิด พวกแปดขาจะลงมาจากเพดาน เงยหน้ามองไว้เสมอ\nแผ่นหินริมทะเลสาบจะร้องให้ฟังกี่ครั้งก็ได้ ... ผมได้ยินมันร้องแม้ตอนหลับ"],
		"city": ["รอยสลักบนกระดาษเปื้อนเลือด", "กฎข้อหนึ่ง: รูปปั้นขยับไม่ได้ตราบใดที่มีคนมองมัน ถ้ามากันหลายคน ให้ผลัดกันเฝ้าคนละทาง\nกฎข้อสอง: ในห้องด้านในสุดมีบางอย่างที่ตาบอด มันได้ยินทุกก้าว อย่าวิ่ง อย่ายิง ใช้คริสตัลเสียงล่อมันไปอีกฝั่ง\nจุดไฟให้ครบสามกระถาง ประตูบัลลังก์จึงจะเปิด"],
		"hive": ["เทปบันทึกเสียงที่ยังทำงานอยู่", "\"...เธออยู่บนใยเหนือบัลลังก์ กระสุนเจาะไม่เข้าเลย ใยพวกนั้นต่อกับก้อนเนื้อที่เต้นได้สี่ก้อน ซ่อนอยู่ตามโพรงข้าง ๆ\nตัดให้ครบ แล้วเธอจะลงมาเอง... ฉันเห็นแล้วว่าทำไมทีมก่อนหน้าไม่มีใครกลับ พวกเขายังห้อยอยู่ตรงนี้ทุกคน\""],
	}[id]
	GameState.panel_requested.emit(txt[0], txt[1], [["เก็บไว้ในใจ", func(): pass]])

## A message from a friend's game.
func news(d: Dictionary) -> void:
	if d.has("f"):
		raise(str(d["f"]), false)
	elif d.has("l"):
		listen(false)
	elif d.has("t"):
		touch(int(d["t"]), false)
	elif d.has("s"):
		strike(int(d["s"]), false)

# ------------------------------------------------------------------ where to go next
## The cave the player is still in with its heart in hand.
func fleeing() -> String:
	var b := world.cave_at(player.global_position)
	return b.id if b and has(HEART[b.id]) and GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE else ""

func goal(id: String) -> Dictionary:
	var b: Cave = world.caves[id]
	var in_it := b.covers(player.global_position)
	var g := {"title": "", "pos": b.global_position, "text": "", "part": -1.0}
	match id:
		"crystal":
			g["title"] = "เข้าถ้ำคริสตัลกระซิบ" if not in_it else ("ฟังแผ่นหินริมทะเลสาบ" if not has("c_song") else "หยิบหัวใจน้ำแข็ง")
			g["text"] = "ปากถ้ำอยู่ทางขวาของเส้นทาง ลงไปให้ถึงทะเลสาบใต้ดิน ฟังเพลงที่แผ่นหิน แล้วแตะคริสตัล 4 สีตามลำดับ กำแพงน้ำแข็งจะเปิดทางไปหาหัวใจ"
			if in_it: g["pos"] = b.poi["heart"] if has("c_song") else b.poi["mural"]
		"city":
			var n := 0
			for i in range(3):
				if has("b_fire%d" % i): n += 1
			g["title"] = "เข้านครใต้น้ำแข็ง" if not in_it else ("จุดไฟนิรันดร์ %d/3" % n if n < 3 else "เข้าห้องบัลลังก์ หยิบหัวใจ")
			g["text"] = "นครโบราณอยู่ใต้ภูเขาทางซ้าย จุดไฟ 3 กระถาง: หอสวดซ้าย หอสวดขวา และห้องสะท้อนเสียงฝั่งโน้นของเหว อย่าละสายตาจากรูปปั้น และอย่าวิ่งในห้องสะท้อนเสียง"
			if in_it:
				g["pos"] = b.poi["heart"]
				for i in range(3):
					if not has("b_fire%d" % i):
						g["pos"] = b.poi["fire%d" % i]
						break
		"hive":
			var n := 0
			for i in range(4):
				if has("h_node%d" % i): n += 1
			g["title"] = "เข้ารังราชินีใยน้ำแข็ง" if not in_it else ("ทำลายหัวใจรัง %d/4" % n if n < 4 else ("ล้มราชินี" if not has("h_queen") else "หยิบหัวใจน้ำแข็ง"))
			g["text"] = "ปากรังอยู่ทางซ้ายของเส้นทาง ทำลายหัวใจรังสีชมพู 4 ก้อนในโพรงข้าง ๆ ราชินีจะลงมาจากใย ล้มเธอแล้วหยิบหัวใจน้ำแข็ง จากนั้นรังจะถล่ม ต้องหนีให้ทัน"
			if in_it:
				g["pos"] = b.poi["heart"]
				for i in range(4):
					if not has("h_node%d" % i):
						g["pos"] = b.poi["node%d" % i]
						break
	if has(HEART[id]) and in_it:
		g["title"] = "หนีออกจากถ้ำ!"
		g["pos"] = b.global_position
	if progress() >= 0.0 and in_it:
		g["part"] = progress()
	return g
