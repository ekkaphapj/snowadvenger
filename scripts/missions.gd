extends Node3D
class_name Missions
## The expedition's story and the jobs that turn up along the way.
## The main line always runs; every expedition also draws some of the side jobs, so no two trips are the same.

static var I: Missions

const SITES := { # z along the road, distance from its middle
	"plane": [-820.0, -44.0], "mast": [-1010.0, -42.0], "herd": [-1290.0, -52.0],
	"satellite": [-1405.0, 44.0], "den": [-1760.0, 40.0], "ice": [-910.0, 13.0],
	"nest": [-765.0, 42.0], "choir": [-1130.0, 46.0], "convoy": [-1355.0, -44.0], "uplink": [-1625.0, 42.0], "ship": [-2148.0, 50.0],
	"leviathan": [-1845.0, 27.0], "throne": [-2270.0, -36.0], "grove": [-1262.0, 50.0],
}
const ALWAYS := ["uplink", "leviathan", "grove"] # these are never left out
const HOLD := 85.0                      # seconds the relay station has to be held
const HQ_NAME := "ศูนย์ Alpha (วิทยุ)"

var world: AntarcticWorld
var cruiser: SnowCruiser
var player: PlayerController
var wildlife: Wildlife
var crew: CrewManager
var main: Node
var depths: Depths
var draw: int = 0                      # decides the jobs, the combination and the song of this expedition
var next_draw: int = 0                 # the same again, for a saved journey
var _save_in: float = 30.0

var main_step: int = 0
var code: String = ""                  # safe combination, written in the K-7 log
var has_log: bool = false
var has_serum: bool = false
var side: Array[Dictionary] = []       # drawn for this expedition
var score: int = 0
var finished: Array[String] = []

var _spots: Dictionary = {}            # id -> world position
var _props: Dictionary = {}            # id -> node that is taken away
var _log_node: Node3D
var _safe_node: Node3D
var _tick: float = 0.0
var _follow: Dictionary = {}           # what the tracker shows: {title, pos, text, part}
var _boss: Creature
var _herd: Array = []
var _story: Dictionary = {}
var _hum: float = 0.0
var _alarm: float = 0.0
var _parts: Dictionary = {}            # id -> the things that can be touched there, one by one
var _done_parts: Dictionary = {}       # id -> which of them are finished
var _king: Creature
var _king_dead: bool = false
var _prog_in: float = 0.0
var _heart: Node3D

func build() -> void:
	I = self
	GameState.touch_missions_pressed.connect(open_list)
	for id in SITES:
		var z: float = SITES[id][0]
		var x := world.get_corridor_center_x(z) + float(SITES[id][1])
		_spots[id] = Vector3(x, world.get_terrain_height(x, z), z)
	_build_plane(_spots["plane"])
	_build_mast(_spots["mast"])
	_build_satellite(_spots["satellite"])
	_build_den(_spots["den"])
	_build_drill(_spots["ice"])
	_build_story_props()
	_build_far_sites()
	depths = Depths.new()
	depths.name = "Depths"
	depths.world = world
	depths.player = player
	depths.wildlife = wildlife
	depths.cruiser = cruiser
	depths.missions = self
	add_child(depths)
	depths.build()

func _build_far_sites() -> void:
	for id in ["nest", "choir", "convoy", "uplink", "ship", "leviathan", "throne", "grove"]:
		var n := _site(_spots[id], {"nest": 180.0, "convoy": 6.0}.get(id, 0.0))
		match id:
			"nest": _parts[id] = FarSites.nest(world, n)
			"choir": _parts[id] = FarSites.choir(world, n)
			"convoy": _parts[id] = FarSites.convoy(world, n)
			"uplink": _parts[id] = FarSites.uplink(world, n)
			"ship":
				FarSites.ship(world, n)
				var c: Vector3 = _spots[id]
				world.furniture.append({"r": Rect2(c.x - 5.2, c.z - 21.0, 10.4, 41.0), "node": null})
				world.wall_boxes.append(AABB(c + Vector3(-4.6, -3.0, -18.0), Vector3(9.2, 10.0, 37.0)))
				_spots[id] = c + Vector3(-7.0, 0, 2.0)
			"leviathan": FarSites.buoy(world, n)
			"grove": _parts[id] = FarSites.grove(world, n)
			"throne": FarSites.throne(world, n)
		_heart = n.get_node("Heart") if id == "choir" else _heart
		var skip: Array = [n.get_node("Heart")] if id == "choir" else []
		_done(n, skip + (_parts.get(id, []) if id != "uplink" else _parts[id]))
	for id in ["ship"]:
		_spots[id].y = world.get_terrain_height(_spots[id].x, _spots[id].z)

# ------------------------------------------------------------------ places
func _site(at: Vector3, yaw: float = 0.0) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = at
	n.rotation_degrees.y = yaw
	return n

func _done(n: Node3D, skip: Array = []) -> void:
	Scenery.merge_below(n, skip, "Merged", 260.0)

func _rock(n: Node3D, at: Vector3, s: float, turn: float) -> void:
	var g := n.to_global(at)
	var y := world.get_terrain_height(g.x, g.z) - n.global_position.y
	world._add_mesh(n, load("res://assets/terrain/rock.res"), Vector3(at.x, y + at.y, at.z), world._mat_rock, turn).scale = Vector3.ONE * s

func _build_plane(at: Vector3) -> void:
	var n := _site(at, 24.0)
	var body: Material = world._mat_module_white
	var red: Material = world._mat_module_orange
	var dark: Material = world._mat_dark_steel
	# Cargo plane, broken in two behind the wing
	world._add_cyl(n, 1.7, 8.5, Vector3(0, 1.1, -2.0), body, Vector3(90, 0, 4))
	world._add_cyl(n, 1.72, 0.7, Vector3(0, 1.1, 0.6), red, Vector3(90, 0, 4))
	var nose := SphereMesh.new()
	nose.radius = 1.7
	nose.height = 3.9
	nose.radial_segments = 20
	nose.rings = 8
	world._add_mesh(n, nose, Vector3(0, 1.1, -6.2), body).rotation_degrees.x = 90.0
	world._add_box(n, Vector3(2.2, 0.7, 1.0), Vector3(0, 2.2, -6.6), dark, Vector3(-24, 0, 0))
	for s: float in [-1.0, 1.0]:
		world._add_box(n, Vector3(9.0, 0.28, 2.5), Vector3(s * 5.6, 1.9 - (0.9 if s > 0.0 else -0.5), -2.2), body, Vector3(0, s * 7.0, -9.0 if s > 0.0 else -4.0))
		world._add_cyl(n, 0.62, 2.6, Vector3(s * 4.3, 1.5 - (0.6 if s > 0.0 else -0.3), -3.3), dark, Vector3(90, 0, 0))
		world._add_box(n, Vector3(0.14, 2.6, 0.24), Vector3(s * 4.3, 1.5 - (0.6 if s > 0.0 else -0.3), -4.7), dark, Vector3(0, 0, s * 35.0))
	world._add_cyl(n, 1.35, 6.0, Vector3(3.4, 0.9, 7.2), body, Vector3(84, 32, 0))
	world._add_box(n, Vector3(0.24, 3.4, 2.2), Vector3(4.9, 3.0, 9.6), red, Vector3(-12, 32, 10))
	world._add_box(n, Vector3(5.6, 0.2, 1.4), Vector3(4.9, 1.9, 9.6), body, Vector3(0, 32, 10))
	for i in range(9):
		var a := i * 2.4
		world._add_box(n, Vector3(0.9 + (i % 3) * 0.4, 0.1, 0.7), Vector3(cos(a) * (3.0 + i * 0.7), 0.12, 3.0 + sin(a) * (2.0 + i * 0.4)), body if i % 2 else dark, Vector3(i * 9.0, i * 47.0, i * 6.0))
	for c in [Vector3(-2.6, 0.4, 4.4), Vector3(-1.4, 0.4, 5.4)]:
		world._add_box(n, Vector3(0.9, 0.8, 0.9), c, world._mat_crate, Vector3(0, c.x * 20.0, 0))
	world._add_mesh(n, Scenery.snow_drift(9.0, 1.4, 3.6, 71), Vector3(0, -0.1, -8.6), world._mat_snow, 180.0)
	world._add_mesh(n, Scenery.snow_drift(8.0, 1.2, 3.0, 72), Vector3(-1.7, -0.1, -2.0), world._mat_snow, -90.0)
	var box := Node3D.new()
	n.add_child(box)
	box.position = Vector3(1.2, 0.3, 3.6)
	world._add_box(box, Vector3(0.6, 0.4, 0.42), Vector3.ZERO, red)
	world._add_box(box, Vector3(0.62, 0.1, 0.44), Vector3.ZERO, body)
	_props["plane"] = box
	_done(n, [box])
	_spots["plane"] = box.global_position

func _build_mast(at: Vector3) -> void:
	var n := _site(at)
	world._add_mesh(n, Scenery.lattice_mast(15.0, 1.2, 0.3), Vector3(0, 0, -2.0), world._mat_module_orange)
	world._add_box(n, Vector3(2.6, 2.3, 2.0), Vector3(-2.8, 1.1, -2.4), world._mat_station)
	world._add_box(n, Vector3(2.8, 0.16, 2.2), Vector3(-2.8, 2.3, -2.4), world._mat_dark_steel)
	world._add_box(n, Vector3(1.0, 1.5, 0.5), Vector3(0.4, 0.8, -0.8), world._mat_dark_steel)
	world._add_box(n, Vector3(0.7, 0.4, 0.06), Vector3(0.4, 1.25, -0.52), world._mat_window_glow)
	var d := world._add_mesh(n, Scenery.dish(0.9), Vector3(0, 11.0, -1.5), world._mat_module_white)
	d.rotation_degrees = Vector3(20, 30, 0)
	for a in [30.0, 150.0, 270.0]:
		var foot := Vector3(cos(deg_to_rad(a)) * 7.0, 0.1, -2.0 + sin(deg_to_rad(a)) * 7.0)
		var mid := (foot + Vector3(0, 12.0, -2.0)) * 0.5
		var w := world._add_cyl(n, 0.025, foot.distance_to(Vector3(0, 12.0, -2.0)), mid, world._mat_dark_steel)
		w.look_at_from_position(n.to_global(mid), n.to_global(Vector3(0, 12.0, -2.0)), Vector3.RIGHT)
		w.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	_done(n)
	_spots["mast"] = at + Vector3(0.4, 0, 0.6)

func _build_satellite(at: Vector3) -> void:
	var n := _site(at, -30.0)
	# A scorched crater, with the satellite lying in it
	for i in range(11):
		var a := i * TAU / 11.0
		_rock(n, Vector3(cos(a) * 4.6, -0.28, sin(a) * 4.6), 0.5 + (i % 3) * 0.16, i * 71.0)
	world._add_cyl(n, 4.0, 0.08, Vector3(0, 0.05, 0), world._mat_dark_steel)
	world._add_cyl(n, 0.85, 2.2, Vector3(0, 0.9, 0), world._mat_module_orange, Vector3(62, 0, 18))
	world._add_box(n, Vector3(3.6, 0.06, 1.2), Vector3(2.0, 0.9, 1.0), world._mat_dark_steel, Vector3(8, 20, 24))
	world._add_box(n, Vector3(2.4, 0.06, 1.2), Vector3(-1.8, 0.35, -1.0), world._mat_dark_steel, Vector3(-4, 40, -14))
	var core := Node3D.new()
	n.add_child(core)
	core.position = Vector3(-0.5, 0.35, 1.7)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.3, 1.0, 0.5)
	glow.emission_enabled = true
	glow.emission = Color(0.2, 1.0, 0.4)
	glow.emission_energy_multiplier = 3.0
	world._add_cyl(core, 0.16, 0.5, Vector3.ZERO, glow, Vector3(80, 20, 0))
	_props["satellite"] = core
	_done(n, [core])
	_spots["satellite"] = core.global_position

func _build_den(at: Vector3) -> void:
	var n := _site(at, -90.0)
	# A ring of rock and ice around a hollow full of bones
	for i in range(9):
		var a := deg_to_rad(20.0 + i * 40.0)
		if i == 2:
			continue # the way in
		var s := 2.6 + (i % 3) * 0.9
		_rock(n, Vector3(cos(a) * 8.5, -s * 0.55, sin(a) * 8.5), s * 0.9, i * 57.0)
	for i in range(14):
		var a := i * 2.1
		world._add_cyl(n, 0.05, 0.7 + (i % 4) * 0.2, Vector3(cos(a) * (1.0 + i * 0.35), 0.1, sin(a) * (1.0 + i * 0.35)), world._mat_module_white, Vector3(88, i * 50.0, i * 13.0))
	_done(n)

func _build_drill(at: Vector3) -> void:
	var n := _site(at)
	for a in [0.0, 120.0, 240.0]:
		var foot := Vector3(sin(deg_to_rad(a)) * 1.1, 0, cos(deg_to_rad(a)) * 1.1)
		var leg := world._add_cyl(n, 0.045, 2.7, foot * 0.5 + Vector3(0, 1.25, 0), world._mat_module_orange)
		leg.look_at_from_position(n.to_global(foot * 0.5 + Vector3(0, 1.25, 0)), n.to_global(Vector3(0, 2.5, 0)), Vector3.RIGHT)
		leg.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	world._add_cyl(n, 0.07, 2.5, Vector3(0, 1.2, 0), world._mat_dark_steel)
	world._add_box(n, Vector3(0.4, 0.5, 0.4), Vector3(0, 2.2, 0), world._mat_dark_steel)
	world._add_box(n, Vector3(0.9, 0.5, 0.6), Vector3(1.6, 0.25, 0.4), world._mat_crate, Vector3(0, 25, 0))
	world._add_box(n, Vector3(0.05, 2.2, 0.05), Vector3(-1.7, 1.1, 0), world._mat_dark_steel)
	world._add_box(n, Vector3(0.8, 0.45, 0.03), Vector3(-1.3, 1.95, 0), world._mat_flag_red)
	_done(n)

func _build_story_props() -> void:
	# The log lies on the bench of the specimen room at K-7; the safe stands in the store at ZERO.
	_log_node = Node3D.new()
	world.ruins[0].add_child(_log_node)
	_log_node.position = Vector3(-4.3, 1.12, -9.25)
	world._add_box(_log_node, Vector3(0.34, 0.06, 0.24), Vector3.ZERO, world._mat_flag_red, Vector3(0, 18, 0))
	world._add_box(_log_node, Vector3(0.31, 0.065, 0.21), Vector3(0, 0.004, 0), world._mat_module_white, Vector3(0, 18, 0))
	_safe_node = Node3D.new()
	var zero: Building = world.ruins[1]
	zero.interior.add_child(_safe_node)
	_safe_node.position = Vector3(7.9, 0.15, -5.0)
	world._add_box(_safe_node, Vector3(0.9, 1.3, 0.9), Vector3(0, 0.65, 0), world._mat_dark_steel)
	world._add_box(_safe_node, Vector3(0.05, 1.1, 0.74), Vector3(-0.46, 0.65, 0), world._mat_station)
	world._add_cyl(_safe_node, 0.14, 0.08, Vector3(-0.52, 0.8, 0), world._mat_module_orange, Vector3(0, 0, 90))
	Scenery.merge_below(_safe_node)

# ------------------------------------------------------------------ a new expedition
func reset() -> void:
	main_step = 0
	has_log = false
	has_serum = false
	score = 0
	finished.clear()
	_story.clear()
	_boss = null
	_herd.clear()
	_alarm = 0.0
	_king = null
	_king_dead = false
	_done_parts.clear()
	world.king_storm = 0.0
	for id in _parts:
		for p in _parts[id]:
			if id == "choir":
				_light_stone(p, true)
			elif id == "uplink":
				(p as MeshInstance3D).material_override = FarSites._mat("dead")
			else:
				p.visible = true
	GameState.objective = ""
	# Friends in the same room get the same jobs and the same combination.
	var rng := RandomNumberGenerator.new()
	draw = next_draw if next_draw != 0 else randi() % 1000000 + 1
	next_draw = 0
	rng.seed = draw
	if NetworkManager.is_multiplayer:
		rng.seed = hash(NetworkManager.room_code)
	depths.reset(rng)
	_save_in = 30.0
	code = "%d%d%d%d" % [rng.randi() % 10, rng.randi() % 10, rng.randi() % 10, rng.randi() % 10]
	_log_node.visible = true
	for k in _props:
		_props[k].visible = true
	side.clear()
	var pool := [
		{"id": "plane", "title": "กล่องดำเครื่องบินตก", "text": "เครื่องบินขนส่งตกข้างทาง หากล่องดำสีส้มแดงใกล้ซาก แล้วรีบออกมา หมีได้กลิ่นแล้ว", "reward": "น้ำมัน 60 ลิตร อะไหล่ 3", "call": "ได้รับสัญญาณขอความช่วยเหลือจากเครื่องบินขนส่ง เลยไปทางซ้ายของเส้นทาง ช่วยไปเก็บกล่องดำที", "danger": 2},
		{"id": "ice", "title": "เจาะแกนน้ำแข็งกลางทะเลสาบ", "text": "เริ่มเครื่องเจาะ แล้วยืนคุมใกล้ ๆ จนเสร็จ ระวังสิ่งที่อยู่ใต้น้ำแข็ง", "reward": "คะแนนวิจัยสูง ยา 2", "call": "ทะเลสาบข้างหน้ามีแท่นเจาะน้ำแข็งค้างอยู่ ถ้าได้แกนน้ำแข็งกลับมา เราจะรู้ว่าสารรั่วมานานแค่ไหน", "danger": 3},
		{"id": "mast", "title": "ซ่อมเสาวิทยุ", "text": "ซ่อมตู้ควบคุมใต้เสา ใช้เวลาสักพัก ป้องกันตัวเองให้ได้ระหว่างซ่อม", "reward": "กระสุนครบทุกชนิด พลุ 2", "call": "เสาวิทยุฝั่งซ้ายดับไปแล้ว ซ่อมให้หน่อย เสียงซ่อมอาจเรียกหมีมา เตรียมปืนไว้ด้วย", "danger": 3},
		{"id": "herd", "title": "ถ่ายภาพฝูงแมมมอธ", "text": "เข้าใกล้ฝูงแมมมอธไม่เกิน 38 เมตร แล้วเล็งกล้องค้างไว้ ห้ามใกล้กว่า 12 เมตร และห้ามยิง", "reward": "คะแนนวิจัยสูง อาหาร 6", "call": "ดาวเทียมเห็นฝูงแมมมอธทางซ้าย! ไม่มีใครเคยถ่ายภาพใกล้ ๆ ได้เลย ลองดูไหม อย่าให้มันตกใจนะ", "danger": 1},
		{"id": "satellite", "title": "แกนพลังงานดาวเทียม", "text": "หยิบแกนเรืองแสงข้างซากดาวเทียม รังสีแรงมาก เข้าเร็วออกเร็ว", "reward": "น้ำมัน 80 ลิตร พลุ 3", "call": "ดาวเทียมตกทางขวา แกนพลังงานยังใช้ได้ แต่รังสีรุนแรง อย่าอยู่ใกล้เกินยี่สิบวินาที", "danger": 2},
		{"id": "den", "title": "ล่าเขี้ยวน้ำแข็ง", "text": "หมีกลายพันธุ์ตัวยักษ์ในโขดหินทางขวา ใช้ไรเฟิลหรือลูกซอง ไปกับเพื่อนจะดีกว่า", "reward": "ปืนไรเฟิลอัตโนมัติ ยา 3 คะแนนสูงมาก", "call": "ระวังโขดหินทางขวาข้างหน้า มีหมีกลายพันธุ์ตัวยักษ์ เราเรียกมันว่าเขี้ยวน้ำแข็ง ถ้ากำจัดได้ ทางนี้จะปลอดภัย", "danger": 5},
	]
	pool.append_array([
		{"id": "nest", "title": "เผารังอสูร", "text": "ทำลายไข่เรืองแสงให้ครบ 5 ฟอง ยิงหรือเข้าไปทุบก็ได้ แม่ของมันจะออกมาเรื่อย ๆ", "reward": "กระสุน 7.62 และลูกระเบิด 40 มม.", "call": "ทางขวาข้างหน้ามีรังของ Frost Stalker ไข่กำลังจะฟัก ถ้าปล่อยไว้ทั้งทวีปจะเต็มไปด้วยพวกมัน เผาให้หมด!", "danger": 3},
		{"id": "choir", "title": "วงหินกระซิบ", "text": "ดับแสงบนเสาหิน 4 ต้นให้ครบใน 60 วินาที แยกกันไปคนละต้นจะเร็วกว่า ระหว่างนั้นพายุและ Blizzard Wraith จะมา", "reward": "ยา 3 กระสุน .50 คะแนนสูง", "call": "มีวงเสาหินสีดำอยู่ทางขวา ไม่มีใครรู้ว่าใครสร้าง มันเรียกพายุได้! ดับแสงให้ครบทุกต้น แล้วอย่าฟังเสียงกระซิบนะ", "danger": 4},
		{"id": "convoy", "title": "ขบวนรถที่หายไป", "text": "เก็บลังกระสุนปืนรถ 3 ลังจากซากรถ เดินเบา ๆ มีบางอย่างอยู่ใต้หิมะ", "reward": "กระสุนปืนรถจำนวนมาก อะไหล่ 4", "call": "เจอสัญญาณขบวนรถที่หายไปเมื่อสามปีก่อน อยู่ทางซ้าย ข้างในมีกระสุนปืนรถ แต่ทำไมรถถึงพลิกคว่ำทั้งขบวน...", "danger": 4},
		{"id": "uplink", "title": "รักษาสถานีส่งสัญญาณ", "text": "เปิดเครื่องส่ง แล้วป้องกันให้ครบเวลา พวกมันจะบุกมาเป็นระลอก จอดรถใกล้ ๆ แล้วให้คนในรถยิงปืนคุ้มกัน", "reward": "กระสุนปืนรถ ยา 2 คะแนนสูงมาก", "call": "ต้องส่งข้อมูลการกลายพันธุ์ออกไปให้ได้! เปิดสถานีทางขวาแล้วรักษาไว้จนส่งเสร็จ สัญญาณจะเรียกพวกมันมาหมด เตรียมปืนรถให้พร้อม", "danger": 5},
		{"id": "ship", "title": "เรือผีกลางน้ำแข็ง", "text": "ตัดช่องที่ข้างเรือเพื่อเข้าห้องเก็บของ อยู่ใกล้ ๆ จนเสร็จ ระวังเจ้าของเรือคนใหม่", "reward": "เครื่องยิงระเบิด น้ำมัน 80 ลิตร", "call": "เห็นเรือตัดน้ำแข็งทางขวาไหม ทะเลอยู่ห่างไปสามร้อยกิโล มันมาอยู่ตรงนี้ได้ยังไง... ในเรือน่าจะมีอาวุธ", "danger": 5},
		{"id": "leviathan", "title": "อสูรใต้ทะเลสาบ", "text": "เปิดทุ่นเสียงกลางทะเลสาบแสงเหนือเพื่อเรียก Glacier Leviathan ขึ้นมา แล้วช่วยกันล้มมัน ใช้ปืนใหญ่ประจำรถ กลางคืนและตอนพายุมันจะขึ้นมาเอง", "reward": "ไรเฟิลหนัก .50 น้ำมัน 100 ลิตร อะไหล่ 6 คะแนนสูงสุด", "call": "โซนาร์จับเงาขนาดยักษ์ใต้ทะเลสาบแสงเหนือ! ถ้าข้ามตอนกลางวันเงียบ ๆ มันอาจไม่ตื่น แต่ถ้ากล้าพอ มีทุ่นเสียงอยู่กลางทะเลสาบ", "danger": 5},
		{"id": "grove", "title": "ป่าโคมวิญญาณ", "text": "เก็บดวงไฟวิญญาณ 6 ดวงในป่าต้นไม้ดำ รูปปั้นในป่าจะขยับเข้ามาเมื่อไม่มีใครมอง อย่าหันหลังให้พวกมัน", "reward": "กระสุน .50 ยา 2 คะแนนสูง", "call": "ทางขวามีป่า... ทั้งที่ทวีปนี้ไม่มีต้นไม้มาสามสิบล้านปีแล้ว ในป่ามีดวงไฟลอยอยู่ แล้วก็มีคนยืนนิ่ง ๆ หลายคน... เดี๋ยวนะ นั่นใช่คนหรือเปล่า", "danger": 4},
	])
	for i in range(4): # some are left out each time
		var k := rng.randi() % pool.size()
		while pool[k]["id"] in ALWAYS:
			k = (k + 1) % pool.size()
		pool.remove_at(k)
	for d in pool:
		d["pos"] = _spots[d["id"]]
		d["state"] = "hidden" # hidden, open, busy, done, missed
		d["part"] = 0.0
		d["wave"] = 0
		side.append(d)
	side.sort_custom(func(a, b): return a["pos"].z > b["pos"].z)

func add_rescue(who: CrewMember, at: Vector3, where: String) -> void:
	# Someone is waiting for help at a derelict station.
	side.append({"id": "rescue_" + str(who.data["id"]), "title": "ช่วยผู้รอดชีวิต", "text": "มีคนติดอยู่ใน%s เข้าไปคุย ช่วยรักษาหรือให้อาหาร แล้วพาขึ้นรถไปด้วยกัน" % where,
		"reward": "คะแนนสูง และได้เพื่อนร่วมทางอีกคน", "call": "จับสัญญาณวิทยุอ่อน ๆ ได้จาก%s... มีคนยังมีชีวิตอยู่! ช่วยเขาด้วย" % where, "danger": 2,
		"pos": at, "state": "hidden", "part": 0.0, "wave": 0, "who": who})
	side.sort_custom(func(a, b): return a["pos"].z > b["pos"].z)

# ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	_run_side(delta)
	_save_in -= delta
	if _save_in <= 0.0:
		_save_in = 30.0
		SaveGame.write(main)
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.4
	_main_line()
	_open_and_close()
	_choose_tracker()

func radio(txt: String) -> void:
	GameState.chat_line.emit(HQ_NAME, txt, true)
	AudioManager.play_sfx("radio_in", -10.0)

func _once(key: String) -> bool:
	if _story.has(key):
		return false
	_story[key] = true
	return true

func _main_line() -> void:
	var gs := GameState
	var z := cruiser.global_position.z
	match main_step:
		0:
			if gs.expedition_elapsed_sec > 4.0 and _once("hello"):
				radio("ยินดีต้อนรับสู่ภารกิจสำรวจขั้วโลก! ทีมที่ออกไปก่อนเงียบหายทุกทีม เตรียมอาหาร ปืน และเพื่อนร่วมทางให้พร้อม")
			if (gs.food >= 8 and (gs.locker_weapons.size() + gs.guns_carried()) >= 2) or z < -140.0:
				_next_step("เตรียมตัวก่อนออกเดินทาง", 100, "พร้อมแล้วก็ออกเดินทางได้ ขับไปให้ถึงสถานี Bravo ก่อนนะ")
		1:
			if z < -535.0:
				_next_step("ถึงสถานี Bravo", 150, "ข้างหน้าทางขวาคือศูนย์วิจัย K-7 ชั้นใต้ดินมีบันทึกของ ดร.วรวุฒิ เราต้องรู้ให้ได้ว่าเขาทดลองอะไร")
		2:
			if has_log:
				_next_step("บันทึกลับของ K-7", 400, "ในบันทึกบอกว่าประตู Omega ถูกผนึกไว้ ต้องใช้หัวใจน้ำแข็ง 3 ดวงจากใต้ภูเขา ดวงแรกอยู่ในถ้ำคริสตัลทางขวา ส่วนเซรุ่มอยู่ในตู้นิรภัยที่ ZERO รหัส " + " ".join(code.split("")))
			elif z < -1000.0:
				_next_step("", 0, "ข้าม K-7 มาแล้วสินะ ไม่เป็นไร แต่มีข่าวร้าย ประตู Omega ถูกผนึก ต้องใช้หัวใจน้ำแข็ง 3 ดวง ดวงแรกอยู่ในถ้ำคริสตัลทางขวามือ")
		3:
			if depths.has("c_heart"):
				_next_step("", 0, "หัวใจดวงแรกอยู่กับคุณแล้ว ดวงที่สองอยู่ในนครใต้ภูเขาทางซ้าย เลยเสาวิทยุและป่าไป คนที่นั่นทิ้งเมืองไว้พร้อมกับรูปปั้นของตัวเอง")
		4:
			if depths.has("b_heart"):
				_next_step("", 0, "ได้ดวงที่สองแล้ว! ก่อนถึงดวงสุดท้าย แวะศูนย์วิจัย ZERO เอาเซรุ่มในตู้นิรภัย" + (" รหัสคือ " + " ".join(code.split("")) if has_log else ""))
		5:
			if has_serum:
				_next_step("เซรุ่มจากศูนย์วิจัย ZERO", 700, "เยี่ยมมาก! เซรุ่มหลอดนี้ช่วยได้ทั้งทวีป เหลือหัวใจดวงสุดท้าย อยู่ในรังราชินีทางซ้ายก่อนถึง Omega")
			elif z < -2150.0 or depths.has("h_heart"):
				_next_step("", 0, "ไม่ได้เซรุ่มมาก็ยังไม่สาย ที่เหลือคือหัวใจดวงสุดท้าย ในรังราชินีทางซ้าย")
		6:
			if depths.has("h_heart"):
				_next_step("", 0, "ครบสามดวงแล้ว!! เอาไปวางที่แท่นหน้าประตู Omega พักผ่อน เติมกระสุนปืนรถให้เต็มก่อนนะ เพราะราชาจะตื่น")
		7:
			if depths.gate_ready():
				_next_step("ปลุกประตู Omega", 400, "")
		8:
			if _king_dead:
				_next_step("โค่น The White King", 2000, "ราชาล้มแล้ว... พายุสงบทั้งทวีป! ไม่มีใครเคยทำได้มาก่อน")
				if depths._mine_to_say():
					depths.raise("g_open")
	if z < -2040.0 and _once("king"):
		radio("ระวัง! พายุข้างหน้าไม่ใช่พายุธรรมดา มีบางอย่างหลับอยู่กลางวงน้ำแข็งทางซ้ายก่อนถึง Omega มันคือราชาของพวกมัน The White King! มันจะตื่นเมื่อหัวใจครบสามดวง")
		if not wildlife.following() and not _king_dead:
			_king = wildlife.add("white_king", _spots["throne"], PI * 0.5)
			if _king:
				_king.keep = true
				(_king as Horror).asleep = not depths.gate_ready()
	if not _king_dead:
		for c in wildlife.pool:
			if c.kind == "white_king" and c.visible and c.state == "dead":
				_king_dead = true

func _next_step(title: String, points: int, words: String) -> void:
	main_step += 1
	if points > 0:
		_win(title, points, "")
	radio(words)

func _win(title: String, points: int, reward: String) -> void:
	score += points
	finished.append(title)
	AudioManager.play_sfx("victory", -8.0)
	GameState.notify("ภารกิจสำเร็จ: %s (+%d คะแนน)%s" % [title, points, "" if reward == "" else " ได้ " + reward], "good")

func _open_and_close() -> void:
	var here := cruiser.global_position
	for m in side:
		if m["state"] == "hidden" and here.z - float(m["pos"].z) < (230.0 if m["id"] != "leviathan" else 150.0):
			m["state"] = "open"
			radio(m["call"])
			GameState.notify("ภารกิจใหม่: " + str(m["title"]), "warn")
			_prepare(m)
			world._sync_radar_static_data()
			return # one call at a time
		if m["state"] in ["open", "busy"] and float(m["pos"].z) - here.z > 260.0:
			m["state"] = "missed"
			_let_go(m)
			GameState.notify("ผ่านจุดภารกิจ %s ไปแล้ว" % m["title"], "info")

func _let_go(m: Dictionary) -> void:
	if m["id"] == "choir":
		world.king_storm = 0.0
	if m["id"] == "grove":
		for c in wildlife.pool:
			if c.kind == "watcher" and c.visible and c.home == null and not c.remote:
				c.despawn()
	if m["id"] == "leviathan":
		for c in wildlife.pool:
			if c.kind == "leviathan" and not c.remote and c.alive:
				c.keep = false
	for c in (_herd if m["id"] == "herd" else ([_boss] if m["id"] == "den" else [])):
		if is_instance_valid(c):
			c.keep = false
			c.home_station = {}

func _make_room(kind: String) -> void:
	# Animals wandering far away give up their place.
	for c in wildlife.pool:
		if c.kind == kind and c.visible and not c.keep and c.home == null and c.home_station.is_empty() and c.global_position.distance_to(player.global_position) > 60.0:
			c.despawn()

## Figures among the trees of the grove.
func _grove_walkers(n: int) -> void:
	if wildlife.following():
		NetworkManager.tell({"e": "grove", "n": n})
		return
	for i in range(n):
		for t in range(8):
			var a := randf() * TAU
			var p: Vector3 = _spots["grove"] + Vector3(cos(a), 0, sin(a)) * randf_range(8.0, 15.0)
			p.y = world.get_terrain_height(p.x, p.z)
			if p.distance_to(player.global_position) < 7.0:
				continue
			var c := wildlife.add("watcher", p, randf() * TAU) as Dweller
			if c:
				c.keep = true
				c.grove = _spots["grove"]
			break

func _prepare(m: Dictionary) -> void:
	match m["id"]:
		"grove":
			if not wildlife.following():
				_grove_walkers(1)
		"herd":
			if wildlife.following():
				return
			_make_room("mammoth")
			for i in range(3):
				var p: Vector3 = m["pos"] + Vector3(i * 6.0 - 6.0, 0, (i % 2) * 7.0)
				p.y = world.get_terrain_height(p.x, p.z)
				var c := wildlife.add("mammoth", p, 1.2 + i)
				if c:
					c.keep = true
					_herd.append(c)
		"leviathan":
			if wildlife.following():
				return
			var c := wildlife.add("leviathan", m["pos"] + Vector3(-34.0, 0, -16.0), 0.0) as Horror
			if c:
				c.lake = world.frozen_lakes[1]
				c.keep = true
				c.asleep = true
		"den":
			if wildlife.following():
				return
			_make_room("zombie_bear")
			_boss = wildlife.add("zombie_bear", m["pos"], -PI * 0.5)
			if _boss:
				_boss.make_boss("เขี้ยวน้ำแข็ง", m["pos"])

func _choose_tracker() -> void:
	# A job close by comes first, otherwise the story.
	var gs := GameState
	var here := player.global_position if gs.player_mode == gs.PlayerMode.ON_FOOT_OUTSIDE else cruiser.global_position
	var best := {}
	var bd := 170.0
	for m in side:
		if m["state"] in ["open", "busy"]:
			var d := Vector2(m["pos"].x - here.x, m["pos"].z - here.z).length()
			if d < bd or m["state"] == "busy":
				bd = d if m["state"] != "busy" else 0.0
				best = {"title": m["title"], "pos": m["pos"], "text": m["text"], "part": m["part"] if m["state"] == "busy" else -1.0}
	if best.is_empty():
		best = main_goal()
	_follow = best
	var line: String = best["title"]
	if best["pos"] != Vector3.ZERO:
		var d := Vector2(best["pos"].x - here.x, best["pos"].z - here.z).length()
		if d > 6.0:
			line += " • %.0f ม." % d
	if float(best["part"]) >= 0.0:
		line += " • %d%%" % int(float(best["part"]) * 100.0)
	gs.objective = line

func main_goal() -> Dictionary:
	var g := {"title": "", "pos": Vector3.ZERO, "text": "", "part": -1.0}
	if depths.fleeing() != "":
		return depths.goal(depths.fleeing())
	match main_step:
		0:
			var gs := GameState
			var guns := gs.locker_weapons.size() + gs.guns_carried()
			g["title"] = "เตรียมของ: อาหาร %d/8  ปืน %d/2" % [mini(gs.food, 8), mini(guns, 2)]
			g["text"] = "ขนอาหารขึ้นรถให้ครบ 8 ชุด และหาปืนเพิ่มจากห้องเก็บอาวุธในศูนย์วิจัย ชวนเพื่อนไปด้วยได้ 2 คน"
			g["pos"] = world.hq.global_position + world.hq.gate_out if guns < 2 else world.warehouse_center
		1:
			g["title"] = "ขับไปสถานี Bravo"
			g["text"] = "ออกเดินทางตามเส้นทางธงแดง ระวังเหวน้ำแข็งและหาสะพานข้าม"
			g["pos"] = Vector3(world.get_corridor_center_x(-560.0), 0, -560.0)
		2:
			g["title"] = "หาบันทึกลับใน K-7"
			g["text"] = "บันทึกปกแดงอยู่บนโต๊ะในห้องตัวอย่างทดลอง ชั้นใต้ดิน มีตู้กระจกเรืองแสงสีเขียว"
			g["pos"] = _log_node.global_position if world.ruins[0].covers(player.global_position) else world.ruins[0].global_position + world.ruins[0].gate_out
		3, 4, 6:
			var id: String = {3: "crystal", 4: "city", 6: "hive"}[main_step]
			g = depths.goal(id)
		5:
			g["title"] = "เปิดตู้นิรภัยใน ZERO" + (" รหัส " + code if has_log else "")
			g["text"] = "ตู้นิรภัยอยู่ในห้องเครื่องปั่นไฟ ชั้นใต้ดินของศูนย์วิจัย ZERO" + (" รหัสคือ " + code if has_log else " ไม่มีรหัส ต้องเดา ถ้าผิดสัญญาณจะดัง")
			g["pos"] = _safe_node.global_position if world.ruins[1].covers(player.global_position) else world.ruins[1].global_position + world.ruins[1].gate_out
		7:
			g["title"] = "วางหัวใจน้ำแข็งหน้าประตู Omega"
			g["text"] = "แท่นหินสามแท่นอยู่หน้าประตูยักษ์ วางหัวใจทีละดวง ทุกดวงจะเรียกพวกมันมา จอดรถใกล้ ๆ ให้คนยิงปืนรถคุ้มกัน เมื่อครบสามดวง ราชาจะตื่น"
			g["pos"] = Vector3(world.get_corridor_center_x(Depths.GATE), 0, Depths.GATE + 16.0)
			for i in range(3):
				if not depths.has("g_%d" % i):
					g["pos"] = depths._plinths[i].global_position
					break
		8:
			g["title"] = "โค่น The White King"
			g["text"] = "ราชาอสูรตื่นแล้ว ใช้ปืนใหญ่ประจำรถยิงจากไกล ๆ หลบวงแสงสีฟ้าบนพื้นเพราะหนามน้ำแข็งจะผุดขึ้นมา ล้มมันแล้วประตู Omega จะเปิด"
			g["pos"] = _king.global_position if is_instance_valid(_king) and _king.visible else _spots["throne"]
		_:
			g["title"] = "พาทุกคนไปให้ถึง Omega"
			g["text"] = "ปลายทางอยู่ข้างหน้าแล้ว"
			g["pos"] = Vector3(world.get_corridor_center_x(GameState.DESTINATION_Z), 0, GameState.DESTINATION_Z)
	return g

func marker() -> Dictionary:
	return _follow

# ------------------------------------------------------------------ jobs in progress
func _find(id: String) -> Dictionary:
	for m in side:
		if m["id"] == id:
			return m
	return {}

func _run_side(delta: float) -> void:
	var gs := GameState
	var on_foot := gs.player_mode == gs.PlayerMode.ON_FOOT_OUTSIDE
	var p := player.global_position
	for m in side:
		var st: String = m["state"]
		if st != "open" and st != "busy":
			continue
		var d := Vector2(m["pos"].x - p.x, m["pos"].z - p.z).length() if on_foot else INF
		match m["id"]:
			"mast", "ice", "ship", "uplink":
				if st == "busy" and d < _reach(m) and _mine(m):
					var before: float = m["part"]
					m["part"] = minf(1.0, before + delta / {"mast": 34.0, "ice": 26.0, "ship": 32.0, "uplink": HOLD}[m["id"]])
					_share_progress(m, delta)
					_hum -= delta
					if _hum <= 0.0:
						_hum = 1.7
						AudioManager.play_sfx("repair", -13.0, 0.8 if m["id"] == "ice" else 1.1)
					if m["id"] == "uplink":
						_hold_waves(m, before)
					elif m["id"] == "ship":
						if before < 0.30 and m["part"] >= 0.30: _attack(["stalker", "stalker"], m["pos"], 34.0)
						if before < 0.72 and m["part"] >= 0.72:
							AudioManager.play_sfx("hollow_roar", 0.0)
							gs.notify("มีบางอย่างพังประตูเรือออกมา!", "danger")
							_attack(["hollow_bear"], m["pos"] + Vector3(-6.0, 0, 26.0), 3.0)
					elif m["id"] == "mast":
						if before < 0.18 and m["part"] >= 0.18: _attack(["polar_bear"], m["pos"], 40.0)
						if before < 0.62 and m["part"] >= 0.62: _attack(["polar_bear", "polar_bear"], m["pos"], 44.0)
					elif before < 0.55 and m["part"] >= 0.55:
						AudioManager.play_sfx("impact", -3.0, 0.6)
						gs.notify("น้ำแข็งแตก! มีบางอย่างขึ้นมาจากข้างใต้!", "danger")
						_attack(["zombie_seal", "zombie_seal"], m["pos"], 9.0)
					if m["part"] >= 1.0:
						_complete(m)
			"choir":
				if st == "busy":
					m["left"] = float(m["left"]) - delta
					world.king_storm = 0.82
					if m["left"] <= 0.0:
						m["state"] = "open"
						_done_parts.erase("choir")
						for p2 in _parts["choir"]:
							_light_stone(p2, true)
						world.king_storm = 0.0
						gs.notify("ช้าไป! เสาหินสว่างขึ้นมาใหม่ทั้งหมด ลองอีกครั้ง", "warn")
			"leviathan":
				for c in wildlife.pool:
					if c.kind == "leviathan" and c.visible:
						if c.state == "dead" and _mine(m):
							_complete(m)
						elif c.alive and not (c as Horror).asleep:
							m["state"] = "busy"
							m["pos"] = c.global_position
							m["part"] = 1.0 - c.hp / float(c.info["hp"])
			"herd":
				if wildlife.following():
					_herd.assign(wildlife.alive().filter(func(c): return c.kind == "mammoth" and c.keep))
					if _herd.is_empty():
						continue # not told about them yet
				_herd = _herd.filter(func(c): return is_instance_valid(c) and c.alive)
				if _herd.is_empty():
					m["state"] = "missed"
					gs.notify("ฝูงแมมมอธหายไปแล้ว ภารกิจถ่ายภาพล้มเหลว", "warn")
					continue
				var c: Creature = _herd[0]
				m["pos"] = c.global_position
				if on_foot:
					var to := c.centre() - player.camera.global_position
					var ok := to.length() < 38.0 and to.length() > 12.0 and (-player.camera.global_basis.z).angle_to(to) < deg_to_rad(12.0) and c.state != "hunt"
					m["part"] = clampf(float(m["part"]) + (delta / 5.0 if ok else -delta / 12.0), 0.0, 1.0)
					m["state"] = "busy" if m["part"] > 0.0 else "open"
					if m["part"] >= 1.0:
						AudioManager.play_sfx("click", 2.0)
						_complete(m)
			"satellite":
				if d < 9.0:
					gs.crew_health = maxf(1.0, gs.crew_health - 2.4 * delta)
					_hum -= delta
					if _hum <= 0.0:
						_hum = 0.35 + d * 0.06
						AudioManager.play_sfx("dry", -6.0, 1.7)
					if _once("rad"):
						gs.notify("เครื่องวัดรังสีดัง! เลือดกำลังลด รีบหยิบแล้วออกมา", "danger")
			"den":
				if wildlife.following():
					var big := wildlife.pool.filter(func(c): return c.visible and c.boss)
					if not big.is_empty():
						_boss = big[0]
						m["pos"] = _boss.global_position
					continue # the game that runs it says when it is dead
				if _boss == null or not is_instance_valid(_boss):
					m["state"] = "missed"
				elif not _boss.alive:
					_complete(m)
				else:
					m["pos"] = _boss.global_position
			_:
				if m.has("who"):
					var w: CrewMember = m["who"]
					if not w.alive:
						m["state"] = "missed"
					elif w.recruited and w.aboard:
						_complete(m)
	if _alarm > 0.0:
		_alarm -= delta
	if is_instance_valid(_heart) and _heart.global_position.distance_to(p) < 150.0:
		_heart.rotation.y += delta * 0.9
		var t := Time.get_ticks_msec() * 0.001
		for e in _parts["nest"]:
			e.scale = Vector3.ONE * (1.0 + 0.05 * sin(t * 2.6 + e.position.x))

# ------------------------------------------------------------------ jobs for several people at once
## One game counts for everybody: the one that started it, or the first in the room if that player has gone.
func _mine(m: Dictionary) -> bool:
	var nm := NetworkManager
	if not nm.others_here():
		return true
	var who := str(m.get("owner", ""))
	if who != nm.player_id and not nm.remote_players.any(func(q): return str(q.get("player_id", "")) == who):
		return nm.lead() == nm.player_id
	return who == nm.player_id

## How far away the people who hold it may be. The relay station also counts those on the gun of the truck.
func _reach(m: Dictionary) -> float:
	if m["id"] != "uplink":
		return 8.0
	var near := Vector2(m["pos"].x - cruiser.global_position.x, m["pos"].z - cruiser.global_position.z).length() < 60.0
	return INF if near else 26.0

func _start(m: Dictionary, tell: bool = true) -> void:
	m["state"] = "busy"
	if tell:
		m["owner"] = NetworkManager.player_id
		NetworkManager.tell({"e": "job", "id": m["id"]})
	if m["id"] == "uplink":
		for l in _parts["uplink"]:
			(l as MeshInstance3D).material_override = FarSites._mat("glyph")
		GameState.notify("เครื่องส่งทำงานแล้ว! ป้องกันสถานีไว้ %.0f วินาที" % HOLD, "warn")
	elif m["id"] == "choir":
		m["left"] = 60.0

func started_by_friend(id: String, from: String) -> void:
	var m := _find(id)
	if m.is_empty() or m["state"] == "done":
		return
	m["owner"] = from
	_start(m, false)

func _share_progress(m: Dictionary, delta: float) -> void:
	_prog_in -= delta
	if _prog_in <= 0.0:
		_prog_in = 1.2
		NetworkManager.tell({"e": "prog", "id": m["id"], "p": snappedf(m["part"], 0.01)})

func progress_by_friend(id: String, part: float) -> void:
	var m := _find(id)
	if not m.is_empty() and m["state"] != "done":
		m["state"] = "busy"
		m["part"] = part

## Bigger teams meet more of them.
func _crowd() -> int:
	return clampi((NetworkManager.remote_players.size() if NetworkManager.is_multiplayer else 0), 0, 3)

func _hold_waves(m: Dictionary, before: float) -> void:
	for w in [[0.05, ["stalker", "stalker"], "พวกมันมาแล้ว! ระลอกแรก"], [0.30, ["burrower"], "พื้นสั่น! มีตัวอยู่ใต้หิมะ"], [0.52, ["stalker", "stalker", "hollow_bear"], "ระลอกสาม! หมียักษ์มาด้วย"], [0.78, ["burrower", "hollow_bear"], "ระลอกสุดท้าย! อดทนไว้"]]:
		if before < w[0] and float(m["part"]) >= w[0]:
			GameState.notify(w[2], "danger")
			var list: Array = w[1].duplicate()
			for i in range(_crowd()):
				list.append("stalker")
			_attack(list, m["pos"], 48.0)

func _light_stone(g: Node3D, on: bool) -> void:
	for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = FarSites._mat("glyph" if on else "dead")

## One egg, one stone or one crate is finished, here or by a friend.
func part_done(id: String, i: int, by_friend: bool = false) -> void:
	var m := _find(id)
	if m.is_empty() or not m["state"] in ["open", "busy"]:
		return
	if not _done_parts.has(id):
		_done_parts[id] = {}
	if _done_parts[id].has(i):
		return
	if not by_friend:
		NetworkManager.tell({"e": "part", "id": id, "i": i})
		if m["state"] == "open":
			m["owner"] = NetworkManager.player_id
	_done_parts[id][i] = true
	var n: Node3D = _parts[id][i]
	var count: int = _done_parts[id].size()
	var all: int = _parts[id].size()
	if m["state"] == "open":
		_start(m, false)
	m["part"] = float(count) / all
	match id:
		"nest":
			n.visible = false
			Combat.I.burst_snow(n.global_position, 1.0)
			AudioManager.play_at("hit_flesh", n.global_position, 2.0, 60.0, 0.7)
			AudioManager.play_at("stalk_shriek", n.global_position, -2.0, 90.0)
			if not by_friend:
				if count in [1, 3]: _attack(["stalker"], m["pos"], 30.0)
				elif count == 4: _attack(["stalker", "stalker"], m["pos"], 34.0)
		"choir":
			_light_stone(n, false)
			AudioManager.play_at("wraith_wail", n.global_position, 0.0, 90.0)
			if not by_friend and count in [1, 3]:
				_attack(["wraith"], m["pos"], 26.0)
		"grove":
			n.visible = false
			AudioManager.play_at("crystal0", n.global_position, 2.0, 60.0, 1.0 + count * 0.12)
			if not by_friend and count in [1, 2, 4]:
				_grove_walkers(1)
		"convoy":
			n.visible = false
			AudioManager.play_sfx("scavenge")
			if not by_friend:
				GameState.add_rounds("mg", 120)
				GameState.add_rounds("shell", 5)
				GameState.notify("เก็บลังกระสุนปืนรถ! ยิงรัว +120 ปืนใหญ่ +5 (%d/%d ลัง)" % [count, all], "good")
				if count == 1:
					AudioManager.play_sfx("burrow_rumble", 0.0)
					GameState.notify("พื้นใต้เท้ากำลังสั่น...", "danger")
				elif count == 2:
					_attack(["burrower"] if _crowd() == 0 else ["burrower", "burrower"], m["pos"], 24.0)
	if id != "convoy":
		GameState.notify("%s %d/%d" % [m["title"], count, all], "good")
	if count >= all and not by_friend:
		_complete(m)

## Eggs burst when they are shot. How far away the first one on this line is, and which.
func egg_on_ray(from: Vector3, dir: Vector3, far: float) -> Vector2:
	var m := _find("nest")
	if m.is_empty() or not m["state"] in ["open", "busy"] or from.distance_to(m["pos"]) > far + 12.0:
		return Vector2(far, -1)
	var best := Vector2(far, -1)
	for i in range(_parts["nest"].size()):
		var e: Node3D = _parts["nest"][i]
		if not e.visible:
			continue
		var to := e.global_position - from
		var t := to.dot(dir)
		if t > 0.0 and t < best.x and (to - dir * t).length() < 0.62:
			best = Vector2(t, i)
	return best

func eggs_near(at: Vector3, r: float) -> void:
	if not _find("nest").is_empty():
		for i in range(_parts["nest"].size()):
			if _parts["nest"][i].visible and _parts["nest"][i].global_position.distance_to(at) < r:
				part_done("nest", i)

func wake_leviathan() -> void:
	for c in wildlife.pool:
		if c.kind == "leviathan" and c.alive and not c.remote:
			(c as Horror).wake()

func _attack(kinds: Array, around: Vector3, far: float) -> void:
	if wildlife.following():
		NetworkManager.tell({"e": "attack", "k": kinds, "p": [around.x, around.y, around.z], "f": far})
		return
	attack(kinds, around, far, player)

func attack(kinds: Array, around: Vector3, far: float, whom: Node) -> void:
	for k in kinds:
		var a := randf() * TAU
		var p := around + Vector3(cos(a), 0, sin(a)) * far
		p.y = world.get_floor_height_for_player(p)
		var c := wildlife.add(k, p, 0.0)
		if c:
			c.provoke(whom if whom else player)
			if c is Horror:
				(c as Horror).called = true
				# Only mission waves at the Choir and beyond. Roaming packs and the early nest keep their look.
				if around.z <= SITES["choir"][0]:
					c.set_form(2 if k == "stalker" and around.z <= _spots["ship"].z else 1)

## A friend finished this one: the reward is already in the truck.
func done_by_friend(id: String) -> void:
	if id == "log":
		has_log = true
		_log_node.visible = false
		return
	if id == "serum":
		has_serum = true
		return
	var m := _find(id)
	if m.is_empty() or m["state"] == "done":
		return
	m["state"] = "done"
	m["part"] = 1.0
	if _props.has(id):
		_props[id].visible = false
	if id == "choir":
		world.king_storm = 0.0
	_win(m["title"], 150 + int(m["danger"]) * 90, m["reward"])
	world._sync_radar_static_data()

func _complete(m: Dictionary) -> void:
	NetworkManager.tell({"e": "mission", "id": m["id"]})
	var before := [GameState.fuel + GameState.reserve_fuel, GameState.food, GameState.spare_parts, GameState.medkits, GameState.flares]
	_reward(m)
	var now := [GameState.fuel + GameState.reserve_fuel, GameState.food, GameState.spare_parts, GameState.medkits, GameState.flares]
	var got: Array = []
	for i in range(5):
		if now[i] > before[i]:
			got.append({"type": ["fuel", "food", "parts", "medkit", "flare"][i], "amount": now[i] - before[i]})
	GameState.share_supplies(got, str(m["title"]))

func _reward(m: Dictionary) -> void:
	m["state"] = "done"
	m["part"] = 1.0
	var gs := GameState
	var pts := 150 + int(m["danger"]) * 90
	match m["id"]:
		"plane":
			gs.store_supply("fuel", 60.0)
			gs.spare_parts += 3
			radio("ได้ข้อมูลกล่องดำแล้ว นักบินรายงานว่าเห็นแสงสีเขียวจาก ZERO ก่อนเครื่องดับ... น่ากลัวกว่าที่คิดนะ")
		"ice":
			gs.medkits += 2
			radio("แกนน้ำแข็งสวยมาก! มีสารเคมีจากแล็บปนอยู่ชั้นบนสุด แปลว่ามันเพิ่งรั่วมาไม่กี่ปีนี่เอง")
		"mast":
			for a in Weapons.AMMO:
				gs.locker_ammo[a] = int(gs.locker_ammo.get(a, 0)) + int(Weapons.AMMO[a]["box"])
			gs.flares += 2
			radio("สัญญาณกลับมาแล้ว! ชัดแจ๋วเลย ในตู้ซ่อมมีกระสุนสำรองของทีมเก่า เอาไปใช้ได้เลย")
		"herd":
			gs.food += 6
			for c in _herd:
				c.keep = false
			radio("โอ้โห ภาพนี้จะขึ้นปกวารสารทั่วโลกแน่ ๆ! ขอบคุณที่ไม่ทำร้ายพวกมันนะ")
		"satellite":
			gs.store_supply("fuel", 80.0)
			gs.flares += 3
			radio("แกนพลังงานเสถียรดี ต่อเข้ารถได้เลย รถจะวิ่งได้ไกลขึ้นอีกเยอะ รีบไปตรวจร่างกายด้วยนะ")
		"den":
			gs.locker_weapons.append({"id": "carbine", "mag": 30})
			gs.locker_ammo["556"] = int(gs.locker_ammo.get("556", 0)) + 90
			gs.medkits += 3
			radio("ล้มเขี้ยวน้ำแข็งได้จริง ๆ เหรอ! ทุกคนที่ศูนย์ปรบมือให้เลย ในถ้ำมันมีปืนของทีมเก่าอยู่ด้วย เอาไปใช้นะ")
		"nest":
			gs.locker_ammo["762"] = int(gs.locker_ammo.get("762", 0)) + 200
			gs.locker_ammo["40mm"] = int(gs.locker_ammo.get("40mm", 0)) + 12
			radio("ไข่หมดแล้ว! นับดูแล้วถ้ามันฟักพร้อมกัน พวกเราคงไม่รอดแน่ ในรังมีกระสุนของทีมที่หายไปด้วย เอาไปใช้นะ")
		"choir":
			world.king_storm = 0.0
			gs.medkits += 3
			gs.locker_ammo["50"] = int(gs.locker_ammo.get("50", 0)) + 20
			radio("พายุหยุดทันทีเลย... แปลว่าเสาพวกนี้เรียกพายุได้จริง ๆ แล้วใครเป็นคนสั่งมันกันแน่")
		"convoy":
			gs.spare_parts += 4
			radio("ได้กระสุนมาครบ! ในบันทึกรถคันแรกเขียนไว้แค่คำเดียวว่า 'มันอยู่ข้างใต้'")
		"grove":
			gs.medkits += 2
			gs.locker_ammo["50"] = int(gs.locker_ammo.get("50", 0)) + 15
			_let_go(m)
			radio("ดวงไฟพวกนั้น... เครื่องวัดบอกว่ามันมีชีพจร พาพวกเขาไป Omega ด้วยกันเถอะ พวกเขารอมานานแล้ว")
		"uplink":
			gs.medkits += 2
			gs.add_rounds("mg", 300)
			gs.add_rounds("shell", 14)
			for l in _parts["uplink"]:
				(l as MeshInstance3D).material_override = FarSites._mat("egg")
			radio("ส่งข้อมูลสำเร็จ! คนทั้งโลกรู้เรื่องที่นี่แล้ว พวกคุณสุดยอดมาก ในสถานีมีกระสุนปืนรถเหลืออยู่ เอาไปให้หมดเลย")
		"ship":
			gs.locker_weapons.append({"id": "launcher", "mag": 6})
			gs.locker_ammo["40mm"] = int(gs.locker_ammo.get("40mm", 0)) + 18
			gs.store_supply("fuel", 80.0)
			radio("สมุดบันทึกกัปตันเขียนว่า 'น้ำแข็งเดินได้ มันอุ้มเรือเราเข้ามาหาราชา'... ราชาอะไรกัน")
		"leviathan":
			for c in wildlife.pool:
				if c.kind == "leviathan":
					c.keep = false
			gs.locker_weapons.append({"id": "fifty", "mag": 5})
			gs.locker_ammo["50"] = int(gs.locker_ammo.get("50", 0)) + 25
			gs.store_supply("fuel", 100.0)
			gs.spare_parts += 6
			radio("ไม่อยากเชื่อ! พวกคุณล้มสัตว์ที่ใหญ่ที่สุดในทวีปได้! นักวิทยาศาสตร์ที่นี่ร้องไห้กันทั้งห้อง")
		_:
			radio("ดีใจที่สุดเลยที่ยังมีคนรอด ดูแลเขาให้ดี พาไปให้ถึง Omega นะ")
	_win(m["title"], pts, m["reward"])
	world._sync_radar_static_data()
	crew.on_mission_done(m)

# ------------------------------------------------------------------ what the player can press
func prompt(p: Vector3) -> Dictionary:
	var best := {}
	var deep := depths.prompt(p)
	if not deep.is_empty():
		deep["kind"] = "mission"
		return deep
	if main_step == 2 and _log_node.visible and p.distance_to(_log_node.global_position) < 2.3:
		return {"kind": "mission", "do": "log", "prompt": "[E] อ่านบันทึกลับ", "sub": "ปกแดงเปื้อนเลือด เขียนว่า ห้ามเปิดเผย", "d": 0.3}
	if not has_serum and p.distance_to(_safe_node.global_position + Vector3(-0.8, 0.8, 0)) < 2.2:
		return {"kind": "mission", "do": "safe", "prompt": "[E] เปิดตู้นิรภัย", "sub": "ต้องใช้รหัส 4 หลัก" + (" (%s)" % code if has_log else " ใส่ผิดสัญญาณจะดัง"), "d": 0.3}
	for m in side:
		if m["state"] != "open" and m["state"] != "busy":
			continue
		var d := Vector2(m["pos"].x - p.x, m["pos"].z - p.z).length()
		match m["id"]:
			"plane":
				if d < 2.4: best = {"do": "plane", "prompt": "[E] เก็บกล่องดำ", "sub": m["title"], "d": d}
			"satellite":
				if d < 2.4: best = {"do": "satellite", "prompt": "[E] หยิบแกนพลังงาน", "sub": "รังสีรุนแรง! หยิบแล้วรีบออกไป", "d": d}
			"mast":
				if d < 3.0 and m["state"] == "open": best = {"do": "mast", "prompt": "[E] เริ่มซ่อมเสาวิทยุ", "sub": "อยู่ใกล้ ๆ จนซ่อมเสร็จ เตรียมปืนไว้", "d": d}
			"ice":
				if d < 3.4 and m["state"] == "open": best = {"do": "ice", "prompt": "[E] เดินเครื่องเจาะน้ำแข็ง", "sub": "อยู่ใกล้ ๆ จนเจาะเสร็จ เตรียมปืนไว้", "d": d}
			"ship":
				if d < 3.6 and m["state"] == "open": best = {"do": "ship", "prompt": "[E] เริ่มตัดช่องข้างเรือ", "sub": "อยู่ใกล้ ๆ จนตัดเสร็จ เตรียมปืนไว้", "d": d}
			"uplink":
				if d < 4.4 and m["state"] == "open": best = {"do": "uplink", "prompt": "[E] เปิดเครื่องส่งสัญญาณ", "sub": "ต้องป้องกันไว้ %.0f วินาที จอดรถไว้ใกล้ ๆ ให้ปืนรถช่วยยิง" % HOLD, "d": d}
			"leviathan":
				var b: Vector3 = _spots["leviathan"]
				var far := Vector2(b.x - p.x, b.z - p.z).length()
				if far < 3.0 and m["state"] == "open": best = {"do": "leviathan", "prompt": "[E] เปิดทุ่นเสียงเรียกอสูร", "sub": "เตรียมปืนใหญ่ประจำรถให้พร้อมก่อน!", "d": far}
			"nest", "choir", "convoy", "grove":
				for i in range(_parts[m["id"]].size()):
					if _done_parts.get(m["id"], {}).has(i):
						continue
					var at: Vector3 = (_parts[m["id"]][i] as Node3D).global_position
					var near := Vector2(at.x - p.x, at.z - p.z).length()
					if near < 2.4 and (best.is_empty() or near < float(best["d"])):
						best = {"do": "part:%s:%d" % [m["id"], i], "prompt": {"nest": "[E] ทุบไข่ให้แตก", "choir": "[E] ดับแสงเสาหิน", "convoy": "[E] เก็บลังกระสุนปืนรถ", "grove": "[E] เก็บดวงไฟวิญญาณ"}[m["id"]], "sub": "%s %d/%d" % [m["title"], _done_parts.get(m["id"], {}).size(), _parts[m["id"]].size()], "d": near}
	if not best.is_empty():
		best["kind"] = "mission"
	return best

func use(what: String) -> void:
	if what.begins_with("deep:"):
		depths.use(what)
		return
	if what.begins_with("part:"):
		part_done(what.get_slice(":", 1), int(what.get_slice(":", 2)))
		return
	match what:
		"log":
			has_log = true
			NetworkManager.tell({"e": "mission", "id": "log"})
			_log_node.visible = false
			AudioManager.play_sfx("click")
			GameState.panel_requested.emit("บันทึกลับของ ดร.วรวุฒิ", "วันที่ 41: สัตว์ทดลองทนความหนาวได้ถึงลบเก้าสิบ แต่มันจำพวกเราไม่ได้อีกแล้ว\nวันที่ 58: ตัวใหญ่สุดพังกรงออกไป เสียงมันอยู่ในท่อเหนือหัวผมตอนนี้\nวันที่ 60: ผมทำเซรุ่มแก้สำเร็จหนึ่งหลอด เก็บไว้ในตู้นิรภัยที่ ZERO รหัส %s ถ้าใครอ่านอยู่ ได้โปรดจบเรื่องนี้แทนผมที" % code, [["เก็บบันทึกไว้", func(): pass]])
		"safe": _open_safe()
		"plane":
			_props["plane"].visible = false
			_complete(_find("plane"))
			GameState.notify("หมีได้กลิ่นแล้ว! รีบกลับรถ", "danger")
			_attack(["polar_bear", "polar_bear"], player.global_position, 38.0)
		"satellite":
			_props["satellite"].visible = false
			_complete(_find("satellite"))
		"leviathan":
			_start(_find(what))
			AudioManager.play_sfx("radar_ping", 4.0, 0.5)
			AudioManager.play_sfx("levi_song", 2.0)
			GameState.notify("เสียงดังก้องลงไปใต้น้ำแข็ง... มันได้ยินแล้ว!", "danger")
			if wildlife.following():
				NetworkManager.tell({"e": "wake"})
			else:
				wake_leviathan()
		"mast", "ice", "ship", "uplink":
			_start(_find(what))
			AudioManager.play_sfx("repair")

func _open_safe() -> void:
	if _alarm > 0.0:
		GameState.notify("ตู้ล็อกตัวเองอยู่ รออีก %.0f วินาที" % _alarm, "warn")
		return
	var list: Array[String] = [code]
	while list.size() < 6:
		var c := "%d%d%d%d" % [randi() % 10, randi() % 10, randi() % 10, randi() % 10]
		if not list.has(c):
			list.append(c)
	list.shuffle()
	var opt: Array = []
	for c in list:
		opt.append([c, func(): _try_code(c)])
	opt.append(["ยังไม่เปิด", func(): pass])
	GameState.panel_requested.emit("ตู้นิรภัย", "เลือกรหัสที่ถูกต้อง" + (" ในบันทึกเขียนว่า " + code if has_log else " คุณไม่มีบันทึกจาก K-7 จึงต้องเดา"), opt)

func _try_code(c: String) -> void:
	if c == code:
		has_serum = true
		NetworkManager.tell({"e": "mission", "id": "serum"})
		AudioManager.play_sfx("door_slam", -6.0)
		GameState.medkits += 2
		GameState.share_supplies([{"type": "medkit", "amount": 2}], "เซรุ่ม")
		GameState.notify("ได้เซรุ่มแก้การกลายพันธุ์แล้ว! และยาอีก 2 กล่อง", "good")
	else:
		_alarm = 25.0
		AudioManager.play_sfx("mutant_roar", 0.0)
		GameState.notify("รหัสผิด! สัญญาณดังลั่น พวกมันกำลังมา!", "danger")
		if wildlife.following():
			NetworkManager.tell({"e": "alarm"})
		else:
			sound_alarm(player)

func sound_alarm(whom: Node) -> void:
	if whom == null:
		whom = player
	var b: Building = world.ruins[1]
	var c1 := wildlife.add("zombie_bear", b.global_position + Vector3(4.6, 0.15, 3.6), 0.0)
	if c1:
		c1.home = b
		c1.provoke(whom)
	for o in wildlife.alive():
		if o.home == b:
			o.provoke(whom)

# ------------------------------------------------------------------ the list on screen
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_J and GameState.phase == GameState.Phase.PLAYING and not GameState.ui_modal:
		open_list()

func open_list() -> void:
	var lines: Array[String] = []
	var g := main_goal()
	lines.append("ภารกิจหลัก: " + str(g["title"]))
	lines.append(str(g["text"]))
	var any := false
	for m in side:
		if m["state"] in ["open", "busy"]:
			any = true
			lines.append("• %s (อันตราย %d/5)\n   %s\n   รางวัล: %s" % [m["title"], m["danger"], m["text"], m["reward"]])
	if not any:
		lines.append("ยังไม่มีภารกิจเสริมแถวนี้ ศูนย์ Alpha จะวิทยุบอกเมื่อเข้าใกล้")
	lines.append("สำเร็จแล้ว %d ภารกิจ • %d คะแนน" % [finished.size(), score])
	GameState.panel_requested.emit("ภารกิจ", "\n".join(lines), [["กลับไปเล่น", func(): pass]])

# ------------------------------------------------------------------ how far the story has come
func save_soon() -> void:
	_save_in = minf(_save_in, 1.5)

func win_deep(title: String, points: int, id: String) -> void:
	_win(title, points, {"crystal": "ยา 2 กระสุนครบทุกชนิด", "city": "กระสุนปืนรถ น้ำมัน 40 ลิตร", "hive": "กระสุนปืนรถจำนวนมาก ยา 3"}[id])
	var gs := GameState
	match id: # every game counts this for itself, like the points
		"crystal":
			gs.medkits += 2
			for a in Weapons.AMMO:
				gs.locker_ammo[a] = int(gs.locker_ammo.get(a, 0)) + int(Weapons.AMMO[a]["box"])
		"city":
			gs.store_supply("fuel", 40.0)
			gs.rounds["mg"] = int(gs.rounds["mg"]) + 200
			gs.rounds["shell"] = int(gs.rounds["shell"]) + 8
		"hive":
			gs.medkits += 3
			gs.rounds["mg"] = int(gs.rounds["mg"]) + 400
			gs.rounds["shell"] = int(gs.rounds["shell"]) + 20
	crew.on_mission_done({"id": "deep", "title": title})

func snapshot() -> Dictionary:
	var jobs := {}
	for m in side:
		if m["state"] in ["done", "missed"]:
			jobs[m["id"]] = m["state"]
	return {"draw": draw, "step": main_step, "log": has_log, "serum": has_serum, "score": score, "won": finished, "jobs": jobs, "flags": depths.flags.keys(), "king": _king_dead, "told": _story.keys()}

func restore(d: Dictionary, from_friends: bool) -> void:
	has_log = has_log or bool(d.get("log", false))
	_log_node.visible = not has_log
	has_serum = has_serum or bool(d.get("serum", false))
	_king_dead = _king_dead or bool(d.get("king", false))
	score = maxi(score, int(d.get("score", 0)))
	if (d.get("won", []) as Array).size() > finished.size():
		finished.assign(d["won"])
	for k in d.get("told", []):
		if k != "king" or _king_dead: # he has to be put on his throne again
			_story[k] = true
	var jobs: Dictionary = d.get("jobs", {})
	for m in side:
		if jobs.has(m["id"]) and m["state"] != "done":
			m["state"] = jobs[m["id"]]
			if _props.has(m["id"]) and m["state"] == "done":
				_props[m["id"]].visible = false
	main_step = maxi(main_step, int(d.get("step", 0)))
	depths.restore(d.get("flags", []))
	if from_friends:
		world._sync_radar_static_data()

func summary() -> String:
	var rank := "นักเดินทาง"
	for r in [[900, "นักสำรวจ"], [2500, "ผู้กล้าแห่งน้ำแข็ง"], [5000, "ตำนานขั้วโลก"], [7500, "ผู้พิชิตราชาน้ำแข็ง"]]:
		if score >= r[0]:
			rank = r[1]
	var ending := ""
	if GameState.phase == GameState.Phase.VICTORY:
		ending = "เซรุ่มถึงมือทีมแพทย์แล้ว ขั้วโลกจะปลอดภัยอีกครั้ง" if has_serum else "คุณรอดมาได้ แต่ความลับของ ZERO ยังอยู่ใต้หิมะ"
	if _king_dead:
		ending = "The White King ล้มลงแล้ว พายุสงบทั้งทวีป " + ending
	return "ภารกิจสำเร็จ %d อย่าง • %d คะแนน • ฉายา %s\n%s" % [finished.size(), score, rank, ending]
