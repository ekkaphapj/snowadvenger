extends Node3D
class_name Creature
## Polar bears and mammoths roam outside; the mutants lie in wait inside derelict buildings.

const KIND := {
	"polar_bear": {"name": "หมีขั้วโลก", "hp": 170.0, "walk": 1.25, "run": 6.4, "nwalk": 1.25, "nrun": 6.0, "dmg": 17.0, "every": 1.5, "reach": 2.3, "sight": 34.0, "r": 0.75, "sfx": "bear_roar", "flee": 0.28, "mutant": false,
		"hits": [[Vector3(0, 1.0, -0.6), 0.55, 1.0], [Vector3(0, 1.05, 0.25), 0.55, 1.0], [Vector3(0, 1.2, 1.0), 0.32, 1.3], [Vector3(0, 1.22, 1.42), 0.26, 2.4]]},
	"mammoth": {"name": "ช้างแมมมอธ", "hp": 780.0, "walk": 1.3, "run": 5.6, "nwalk": 1.35, "nrun": 4.6, "dmg": 34.0, "every": 2.2, "reach": 4.4, "sight": 15.0, "r": 1.6, "sfx": "mammoth_call", "flee": 0.0, "mutant": false,
		"hits": [[Vector3(0, 1.8, -0.8), 1.15, 1.0], [Vector3(0, 2.0, 0.3), 1.2, 1.0], [Vector3(0, 2.5, 1.55), 0.75, 1.9], [Vector3(0, 0.8, 0), 0.8, 0.7]]},
	"zombie_bear": {"name": "หมีซอมบี้กลายพันธุ์", "hp": 250.0, "walk": 1.0, "run": 4.7, "nwalk": 1.25, "nrun": 6.0, "dmg": 16.0, "every": 1.5, "reach": 2.2, "sight": 15.0, "r": 0.6, "sfx": "mutant_roar", "flee": 0.0, "mutant": true,
		"hits": [[Vector3(0, 1.0, -0.6), 0.5, 1.0], [Vector3(0, 1.05, 0.25), 0.55, 1.0], [Vector3(0, 1.2, 1.0), 0.3, 1.4], [Vector3(0, 1.22, 1.42), 0.27, 2.6]]},
	"zombie_seal": {"name": "แมวน้ำซอมบี้กลายพันธุ์", "hp": 130.0, "walk": 0.8, "run": 3.1, "nwalk": 0.8, "nrun": 2.4, "dmg": 11.0, "every": 1.3, "reach": 1.9, "sight": 13.0, "r": 0.5, "sfx": "mutant_roar", "flee": 0.0, "mutant": true,
		"hits": [[Vector3(0, 0.45, -0.6), 0.45, 0.9], [Vector3(0, 0.55, 0.15), 0.5, 1.0], [Vector3(0, 0.85, 0.9), 0.34, 2.2]]},
	# The horrors of the deep ice, run by Horror. truck: what one blow takes from the hull, the engine and the wheels.
	"stalker": {"name": "Frost Stalker", "hp": 190.0, "walk": 1.7, "run": 8.2, "nwalk": 1.6, "nrun": 7.0, "dmg": 15.0, "every": 1.35, "reach": 2.8, "sight": 62.0, "r": 0.8, "sfx": "stalk_shriek", "flee": 0.0, "mutant": true, "horror": true, "base": 1.12, "hit": 0.42, "truck": [0.9, 0.0, 1.3],
		"hits": [[Vector3(0, 1.45, -0.8), 0.36, 0.9], [Vector3(0, 1.52, 0.25), 0.42, 1.0], [Vector3(0, 1.35, 1.25), 0.27, 2.3], [Vector3(0, 0.7, 0.1), 0.42, 0.6]]},
	"wraith": {"name": "Blizzard Wraith", "hp": 260.0, "walk": 2.2, "run": 6.2, "nwalk": 2.2, "nrun": 5.4, "dmg": 20.0, "every": 1.7, "reach": 2.7, "sight": 66.0, "r": 0.6, "sfx": "wraith_wail", "flee": 0.0, "mutant": true, "horror": true, "base": 1.1, "hit": 0.45, "truck": [],
		"hits": [[Vector3(0, 1.0, -0.1), 0.34, 0.7], [Vector3(0, 1.95, 0), 0.42, 1.0], [Vector3(0, 2.6, 0.02), 0.25, 2.2]]},
	"burrower": {"name": "Ice Burrower", "hp": 620.0, "walk": 3.0, "run": 9.0, "nwalk": 2.4, "nrun": 5.0, "dmg": 28.0, "every": 1.7, "reach": 4.6, "sight": 74.0, "r": 1.5, "sfx": "burrow_screech", "flee": 0.0, "mutant": true, "horror": true, "base": 1.25, "hit": 0.55, "truck": [1.4, 1.8, 2.3],
		"hits": [[Vector3(0, 0.6, -1.4), 0.74, 0.7], [Vector3(0, 1.9, -0.4), 0.74, 1.0], [Vector3(0, 2.3, 0.7), 0.62, 1.0], [Vector3(0, 2.1, 1.5), 0.52, 2.0]]},
	"hollow_bear": {"name": "Hollow Bear", "hp": 980.0, "walk": 1.8, "run": 7.4, "nwalk": 2.2, "nrun": 9.0, "dmg": 34.0, "every": 1.75, "reach": 3.9, "sight": 70.0, "r": 1.4, "sfx": "hollow_roar", "flee": 0.0, "mutant": true, "horror": true, "base": 1.72, "hit": 0.45, "truck": [2.8, 1.2, 0.0],
		"hits": [[Vector3(0, 1.0, -0.6), 0.5, 1.0], [Vector3(0, 1.2, 0.3), 0.6, 1.0], [Vector3(0, 1.25, 1.0), 0.34, 1.3], [Vector3(0, 1.18, 1.44), 0.25, 2.2]]},
	"leviathan": {"name": "Glacier Leviathan", "hp": 3400.0, "walk": 3.0, "run": 8.0, "nwalk": 2.2, "nrun": 4.0, "dmg": 46.0, "every": 2.6, "reach": 6.6, "sight": 95.0, "r": 2.6, "sfx": "levi_roar", "flee": 0.0, "mutant": true, "horror": true, "base": 1.18, "hit": 0.80, "truck": [6.0, 2.0, 2.0],
		"hits": [[Vector3(0, 1.0, -2.6), 1.15, 0.8], [Vector3(0, 1.7, 0.3), 1.3, 1.0], [Vector3(0, 2.6, 2.4), 1.0, 1.2], [Vector3(0, 1.95, 3.3), 0.48, 2.4]]},
	"white_king": {"name": "The White King", "hp": 5200.0, "walk": 2.6, "run": 6.4, "nwalk": 2.8, "nrun": 5.4, "dmg": 42.0, "every": 2.3, "reach": 5.2, "sight": 130.0, "r": 1.4, "sfx": "king_roar", "flee": 0.0, "mutant": true, "horror": true, "base": 1.55, "hit": 0.65, "truck": [5.0, 2.0, 1.0],
		"hits": [[Vector3(0, 1.1, 0), 0.46, 0.7], [Vector3(0, 2.8, 0), 0.62, 1.0], [Vector3(0, 3.68, 0.15), 0.28, 2.4]]},
	# What lives in the caves, run by Dweller.
	"weaver": {"name": "แมงมุมน้ำแข็ง Ice Weaver", "hp": 95.0, "walk": 1.8, "run": 6.4, "nwalk": 1.3, "nrun": 4.2, "dmg": 9.0, "every": 1.0, "reach": 2.1, "sight": 26.0, "r": 0.5, "sfx": "weaver_hiss", "flee": 0.0, "mutant": true, "horror": true, "cave": true, "base": 1.0, "hit": 0.38, "truck": [],
		"hits": [[Vector3(0, 0.62, 0.35), 0.24, 1.6], [Vector3(0, 0.64, 0.05), 0.30, 1.0], [Vector3(0, 0.82, -0.70), 0.42, 1.0]]},
	"watcher": {"name": "ผู้เฝ้ามอง The Watcher", "hp": 420.0, "walk": 3.0, "run": 7.4, "nwalk": 3.0, "nrun": 7.0, "dmg": 36.0, "every": 1.6, "reach": 2.0, "sight": 60.0, "r": 0.5, "sfx": "watcher_sting", "flee": 0.0, "mutant": true, "horror": true, "cave": true, "base": 1.0, "hit": 0.40, "truck": [],
		"hits": [[Vector3(0, 0.55, 0), 0.42, 0.6], [Vector3(0, 1.60, 0), 0.32, 1.0], [Vector3(0, 2.62, 0.08), 0.20, 2.6]]},
	"listener": {"name": "ผู้ฟัง The Listener", "hp": 1700.0, "walk": 1.5, "run": 8.0, "nwalk": 1.6, "nrun": 6.6, "dmg": 48.0, "every": 1.5, "reach": 3.1, "sight": 4.0, "r": 0.9, "sfx": "listener_roar", "flee": 0.0, "mutant": true, "horror": true, "cave": true, "base": 1.15, "hit": 0.52, "truck": [],
		"hits": [[Vector3(0, 1.15, -0.8), 0.36, 0.9], [Vector3(0, 1.50, 0.15), 0.48, 1.0], [Vector3(0, 1.52, 1.12), 0.26, 2.2]]},
	"queen": {"name": "ราชินีใยน้ำแข็ง", "hp": 3000.0, "walk": 2.4, "run": 6.6, "nwalk": 2.0, "nrun": 5.4, "dmg": 30.0, "every": 1.7, "reach": 4.4, "sight": 90.0, "r": 1.3, "sfx": "queen_scream", "flee": 0.0, "mutant": true, "horror": true, "cave": true, "base": 1.75, "hit": 0.55, "truck": [],
		"hits": [[Vector3(0, 0.72, 0.1), 0.34, 0.8], [Vector3(0, 1.40, 0.36), 0.28, 1.2], [Vector3(0, 1.95, 0.45), 0.17, 2.4], [Vector3(0, 1.10, -1.05), 0.58, 0.9]]},
}

const Crowns = preload("res://scripts/monster_crowns.gd")
var _crown: MeshInstance3D
var _hide: StandardMaterial3D
var _form := -1
static var _materials: Dictionary = {}

var kind: String
var info: Dictionary
var hp: float = 100.0
var alive: bool = false
var state: String = "wander"   # wander, warn, hunt, raid, flee, dead
var home: Building = null      # mutants stay with their building
var home_station: Dictionary = {}
var target: Node = null
var raid_target: Vector3
var world: AntarcticWorld
var yaw: float = 0.0
var ap: AnimationPlayer

var _anim: String = ""
var _next_hit: float = 0.0
var _hit_at: float = -1.0
var _think_in: float = 0.0
var _goal: Vector3
var _path := PackedVector3Array()
var _path_in: float = 0.0
var _state_time: float = 0.0
var _speed: float = 0.0
var _roar_cd: float = 0.0
var _anger: float = 0.0
var _curious: float = 0.0
var raid_hits: int = 0

func setup(k: String, w: AntarcticWorld, source: PackedScene = null) -> void:
	kind = k
	info = KIND[k]
	world = w
	if not source:
		source = load("res://assets/life/%s.glb" % k)
	var scene := source.instantiate() as Node3D
	add_child(scene)
	var mi: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	for i in range(mi.mesh.get_surface_count()):
		var part := mi.mesh.surface_get_material(i).resource_name
		var mat := _material(k, part)
		if part == "hide" and k in Crowns.TINT:
			# One writable tint per animal, all textures remain shared.
			_hide = mat.duplicate()
			mat = _hide
		mi.set_surface_override_material(i, mat)
	mi.visibility_range_end = 190.0 if not k in ["leviathan", "white_king"] else 420.0
	if info["mutant"] and not info.has("cave"):
		_crown = Crowns.attach(scene, k)
		set_form(0)
	ap = scene.find_children("*", "AnimationPlayer", true, false)[0]
	for a in ["idle", "walk", "run"]:
		ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED

# Visuals only. The pool slot, combat data and animated skeleton stay the same.
func set_form(form: int) -> void:
	if not _crown or form == _form:
		return
	_form = form if _hide and form > 0 and form <= Crowns.TINT[kind].size() else 0
	_crown.mesh = Crowns.design(kind, _form)
	if _hide:
		var color := _material(kind, "hide").albedo_color
		if _form != 0:
			color = Crowns.TINT[kind][_form - 1]
		color.a = _hide.albedo_color.a
		_hide.albedo_color = color

static func _material(k: String, part: String) -> StandardMaterial3D:
	var key := k + part if part == "hide" else part
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	if part == "hide":
		m.albedo_texture = load("res://assets/life/%s_col.webp" % k)
		m.normal_enabled = true
		m.normal_texture = load("res://assets/life/%s_nor.webp" % k)
		m.roughness = 0.9
		if k == "mammoth":
			m.albedo_color = Color(1.9, 1.75, 1.6)
		elif KIND[k].has("horror"):
			m.albedo_color = {"stalker": Color(0.84, 0.86, 0.92), "wraith": Color(0.50, 0.58, 0.68), "burrower": Color(0.56, 0.56, 0.60), "hollow_bear": Color(0.80, 0.82, 0.88), "leviathan": Color(0.60, 0.68, 0.78), "white_king": Color(0.62, 0.70, 0.80), "weaver": Color(0.95, 1.0, 1.08), "queen": Color(1.0, 1.0, 1.06), "watcher": Color(0.85, 0.88, 0.95), "listener": Color(0.86, 0.80, 0.82)}[k]
			m.roughness = 0.52
			m.normal_scale = 1.28
			m.rim_enabled = true
			m.rim = 0.29
			m.rim_tint = 0.7
			if ResourceLoader.exists("res://assets/life/%s_glow.webp" % k):
				m.emission_enabled = true
				m.emission_texture = load("res://assets/life/%s_glow.webp" % k)
				m.emission_energy_multiplier = 2.4
		elif k == "zombie_bear" or k == "zombie_seal":
			m.albedo_color = Color(1.12, 1.04, 1.08)
			m.normal_scale = 1.32
			m.roughness = 0.6
			m.emission_enabled = true
			m.emission_texture = load("res://assets/life/%s_glow.webp" % k)
			m.emission_energy_multiplier = 1.75
	else:
		m.albedo_color = {"gloss_black": Color(0.02, 0.02, 0.02), "claw": Color(0.08, 0.07, 0.06), "bone": Color(0.78, 0.72, 0.58), "ivory": Color(0.88, 0.80, 0.64), "glow_eye": Color(1.0, 0.22, 0.04), "claw2": Color(0.16, 0.15, 0.15), "ice": Color(0.34, 0.56, 0.70), "eye_blue": Color(0.45, 0.85, 1.0)}[part]
		m.roughness = 0.35
		if part == "ice":
			m.roughness = 0.12
			m.metallic_specular = 0.9
			m.rim_enabled = true
			m.rim = 0.8
		if part == "eye_blue":
			m.emission_enabled = true
			m.emission = Color(0.25, 0.75, 1.0)
			m.emission_energy_multiplier = 7.0
		if part == "glow_eye":
			m.emission_enabled = true
			m.emission = Color(1.0, 0.2, 0.02)
			m.emission_energy_multiplier = 6.0
	_materials[key] = m
	return m

var keep: bool = false        # part of a mission: stays although the player is far away
var boss: bool = false

func make_boss(title: String, den: Vector3) -> void:
	info = info.duplicate()
	info["name"] = title
	info["hp"] = 640.0
	info["dmg"] = 24.0
	info["reach"] = 3.2
	info["run"] = 5.4
	info["sight"] = 30.0
	hp = info["hp"]
	set_form(1)
	boss = true
	keep = true
	scale = Vector3.ONE * 1.55
	home_station = {"center": den, "reach": 46.0}

func provoke(who: Node) -> void:
	_anger = 40.0
	target = who
	_set_state("hunt")

# ------------------------------------------------------------------ run by another player's game, see SharedWorld
const STATES := ["wander", "warn", "hunt", "raid", "flee", "dead", "stalk", "dive"]
const MOVES := ["idle", "walk", "run", "attack", "roar", "die"]
var remote: bool = false
var _track := NetTrack.new()
var _strikes: int = 0
var _net_move: String = "idle"
var _net_speed: float = 1.0

# Bits 0 and 1 are the original boss and keep flags. Higher bits only select a visual.
func row(i: int) -> Array:
	var p := global_position
	return [i, snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), snappedf(yaw, 0.01), STATES.find(state), MOVES.find(_anim), snappedf(ap.speed_scale, 0.01), int(ceilf(hp)), _strikes, (1 if boss else 0) + (2 if keep else 0) + (maxi(_form, 0) << 2)] + _more()

func _more() -> Array: # what only some kinds have to tell
	return []

func follow_row(r: Array, ts: float) -> void:
	var at := Vector3(r[1], r[2], r[3])
	if not visible or not remote:
		spawn(at, r[4])
		remote = true
		_strikes = int(r[9])
	if int(r[10]) & 1 != 0 and not boss:
		make_boss("เขี้ยวน้ำแข็ง", at)
	set_form((int(r[10]) >> 2) & 3)
	keep = int(r[10]) & 2 != 0
	hp = float(r[8])
	var s: String = STATES[int(r[5])]
	if s != state:
		_set_state(s)
		if s == "dead":
			alive = false
			_play("die", 1.0)
			AudioManager.play_at(info["sfx"], global_position, -2.0, 75.0, 0.72)
	_net_move = MOVES[maxi(0, int(r[6]))]
	_net_speed = r[7]
	if int(r[9]) != _strikes:
		_strikes = int(r[9])
		_anim = ""
		_play("attack", 1.0)
	_track.add(ts, at, r[4])

func take_over() -> void:
	# This game runs the animal from here on.
	remote = false
	_goal = global_position
	if not info["mutant"] or boss:
		if boss:
			home_station = {"id": "den", "center": global_position, "reach": 46.0}
		return
	for b in world.ruins:
		if b.near(global_position, 6.0):
			home = b
	if home == null:
		var st := world.get_abandoned_station_containing(global_position)
		if not st.is_empty():
			home_station = st

func _follow(delta: float) -> void:
	_state_time += delta
	_roar_cd = maxf(0.0, _roar_cd - delta)
	var was := global_position
	if _track.step(delta):
		global_position = _track.pos
		yaw = _track.yaw
		rotation = Vector3(0, yaw, 0)
	if state == "dead":
		return
	var b := world.building_at(global_position, 1.0)
	if b:
		b.visitors.append(global_position)
	if _net_move != "attack":
		_play(_net_move, _net_speed)
	_sounds(delta, was.distance_to(global_position))

func spawn(at: Vector3, facing: float) -> void:
	remote = false
	_strikes = 0
	_track.clear()
	info = KIND[kind]
	set_form(0)
	keep = false
	boss = false
	scale = Vector3.ONE * float(info.get("base", 1.0))
	hp = info["hp"]
	alive = true
	state = "wander"
	target = null
	home = null
	home_station = {}
	_goal = at
	_path.clear()
	_anger = 0.0
	_hit_at = -1.0
	_next_hit = 0.0
	_roar_cd = 0.0
	raid_hits = 0
	_state_time = 0.0
	yaw = facing
	global_position = at
	rotation = Vector3(0, yaw, 0)
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_play("idle", 1.0)

func despawn() -> void:
	alive = false
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED

func ray_hit(from: Vector3, dir: Vector3, far: float) -> Vector2:
	return _ray(from, dir, far)

func _ray(from: Vector3, dir: Vector3, far: float) -> Vector2:
	# x: distance or -1, y: damage multiplier
	if (global_position - from).length() > far + 4.0:
		return Vector2(-1, 1)
	var best := Vector2(-1, 1)
	var b := global_basis
	for h in info["hits"]:
		var c: Vector3 = global_position + b * (h[0] as Vector3) - from
		var t := c.dot(dir)
		if t < 0.0:
			continue
		var r: float = float(h[1]) * scale.x
		var off := c.length_squared() - t * t
		if off < r * r:
			var d := maxf(0.0, t - sqrt(r * r - off))
			if best.x < 0.0 or d < best.x or float(h[2]) > best.y:
				best = Vector2(d if best.x < 0.0 else minf(best.x, d), maxf(float(h[2]), best.y if best.x >= 0.0 else 0.0))
	return best

func centre() -> Vector3:
	return global_position + global_basis * (info["hits"][1][0] as Vector3)

func take_hit(amount: float, from: Node) -> void:
	_hurt_plain(amount, from)

func _hurt_plain(amount: float, from: Node) -> void:
	if not alive:
		return
	if remote:
		AudioManager.play_sfx("hit_flesh", -8.0)
		NetworkManager.tell({"e": "hit", "c": get_index(), "a": snappedf(amount, 0.1), "n": Combat.I.crew.members.find(from) if from is CrewMember else -1})
		return
	hp -= amount
	if from is PlayerController or (from is CrewMember and not from.puppet):
		AudioManager.play_sfx("hit_flesh", -8.0)
	_anger = 25.0
	if hp <= 0.0:
		_die(from)
		return
	if float(info["flee"]) > 0.0 and hp < float(info["hp"]) * float(info["flee"]) and state != "flee":
		_set_state("flee")
		return
	if from is PlayerController and GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE or (from is CrewMember or from is FriendBody) and from.aboard:
		_shot_from_truck()
		return
	if from is Node3D and state != "flee":
		target = from
		if state != "hunt":
			_set_state("hunt")

func _shot_from_truck() -> void:
	if state != "raid" and state != "flee":
		_set_state("flee" if not info["mutant"] else "hunt")

func _die(from: Node) -> void:
	alive = false
	_set_state("dead")
	_play("die", 1.0)
	if from is FriendBody or (from is CrewMember and from.puppet):
		AudioManager.play_at(info["sfx"], global_position, -2.0, 75.0, 0.72)
		NetworkManager.tell({"e": "kill", "c": get_index(), "by": from.pid if from is FriendBody else from.owner_id, "n": Combat.I.crew.members.find(from) if from is CrewMember else -1})
		return
	GameState.creatures_killed += 1
	AudioManager.play_sfx(info["sfx"], -8.0 if not info.has("horror") else -3.0, 0.72)
	Combat.I.crew.on_creature_killed(self, from)

func alert(at: Vector3) -> void:
	# A gunshot nearby.
	if alive and state == "wander" and global_position.distance_to(at) < (26.0 if info["mutant"] else 45.0):
		if info["mutant"] or kind == "polar_bear":
			_anger = maxf(_anger, 8.0)
			_think_in = 0.0
			if info["mutant"] and (home == null or home.near(at, 2.0)):
				_goal = at # come and see what made that noise
				_curious = 14.0
				_state_time = 0.0
				_path.clear()
		elif randf() < 0.6:
			_set_state("flee")

func _set_state(s: String) -> void:
	state = s
	_state_time = 0.0
	_path.clear()
	_path_in = 0.0
	if s == "warn" or (s == "hunt" and _roar_cd <= 0.0):
		_roar_cd = 7.0
		AudioManager.play_at("mutant_scream" if kind == "zombie_bear" and randf() < 0.6 else ("seal_moan" if kind == "zombie_seal" and randf() < 0.5 else info["sfx"]), global_position, -2.0, 75.0)

# What it sounds like when nothing special is happening: calm, and on the hunt.
const VOICE := {
	"polar_bear": [["bear_huff"], ["bear_growl", "bear_huff"]], "mammoth": [["mammoth_rumble"], ["mammoth_rumble"]],
	"zombie_bear": [["mutant_click", "mutant_growl"], ["mutant_growl", "mutant_scream"]], "zombie_seal": [["mutant_click", "seal_moan"], ["seal_moan", "mutant_growl"]],
	"stalker": [["stalk_click"], ["stalk_click", "stalk_shriek"]], "wraith": [["wraith_wail"], ["wraith_hiss", "wraith_wail"]], "burrower": [["burrow_rumble"], ["burrow_screech", "burrow_rumble"]],
	"hollow_bear": [["bear_growl"], ["hollow_roar", "bear_growl"]], "leviathan": [["levi_song"], ["levi_roar", "levi_song"]], "white_king": [["king_voice"], ["king_roar", "king_voice"]],
	"weaver": [["weaver_chitter"], ["weaver_chitter", "weaver_hiss"]], "watcher": [["watcher_scrape"], ["watcher_scrape"]], "listener": [["listener_click", "listener_breath"], ["listener_roar", "listener_breath"]], "queen": [["queen_song"], ["queen_scream", "weaver_hiss"]],
}
var _voice_in: float = 4.0
var _stride: float = 0.0

func _sounds(delta: float, moved: float) -> void:
	_voice_in -= delta
	if _voice_in <= 0.0:
		var angry := state in ["hunt", "raid", "warn"]
		_voice_in = randf_range(2.2, 4.5) if angry else randf_range(6.0, 14.0)
		AudioManager.play_at((VOICE[kind][1 if angry else 0] as Array).pick_random(), global_position, -3.0 if angry else -7.0, 60.0 if kind == "mammoth" else (85.0 if info.has("horror") else 42.0), 1.8 if kind == "mammoth" else 1.0)
	_stride += moved
	if _stride > (1.9 if kind in ["mammoth", "white_king", "hollow_bear"] else 1.1):
		_stride = 0.0
		if kind in ["wraith", "burrower", "leviathan", "weaver", "watcher"]:
			return
		if kind in ["mammoth", "white_king", "hollow_bear", "listener", "queen"]:
			AudioManager.play_at("step_giant", global_position, -3.0, 45.0)
		elif kind != "zombie_seal":
			AudioManager.play_at("step_floor%d" % (randi() % 3) if home or not home_station.is_empty() else "step_snow%d" % (randi() % 4), global_position, -7.0, 24.0, 0.68)

func _play(a: String, speed: float) -> void:
	if _anim != a:
		_anim = a
		ap.play(a, 0.22)
	ap.speed_scale = speed

func _process(delta: float) -> void:
	if remote:
		_follow(delta)
		return
	_state_time += delta
	_roar_cd = maxf(0.0, _roar_cd - delta)
	_anger = maxf(0.0, _anger - delta)
	_curious = maxf(0.0, _curious - delta)
	if home:
		home.visitors.append(global_position)
	if state == "dead":
		if _state_time > 45.0:
			position.y -= delta * 0.25
			if _state_time > 52.0:
				despawn()
		return
	if GameState.phase != GameState.Phase.PLAYING:
		return
	_think_in -= delta
	if _think_in <= 0.0:
		_think_in = randf_range(0.22, 0.34)
		_think()
	var was := global_position
	_act(delta)
	_sounds(delta, was.distance_to(global_position))

# ------------------------------------------------------------------ decisions
func _can_reach(p: Dictionary) -> bool:
	var pos: Vector3 = p["pos"]
	if info["mutant"]:
		if home:
			return home.near(pos, 9.0)
		if not home_station.is_empty():
			return pos.distance_to(home_station["center"]) < float(home_station.get("reach", 17.0))
		return true
	return not world.is_sheltered(pos)

func _think() -> void:
	if state == "flee":
		if _state_time > 14.0:
			_set_state("wander")
		return
	if state == "raid":
		if raid_hits >= 4 or _state_time > 60.0:
			_set_state("flee")
		else:
			for p in Combat.I.prey():
				if (p["pos"] as Vector3).distance_to(global_position) < 9.0 and _can_reach(p):
					target = p["who"]
					_set_state("hunt")
		return
	# The cruiser's bulk frightens animals.
	if not info["mutant"] and absf(GameState.current_speed_kmh) > 10.0 and GameState.vehicle_pos.distance_to(global_position) < 26.0:
		_set_state("flee")
		return
	var best: Node = null
	var bd := INF
	for p in Combat.I.prey():
		if not _can_reach(p):
			continue
		var pos: Vector3 = p["pos"]
		var d := pos.distance_to(global_position)
		var limit: float = float(info["sight"]) * (1.7 if _anger > 0.0 or state == "hunt" else 1.0)
		if d > limit or d >= bd:
			continue
		if d > 5.0 and state != "hunt" and world.trace(global_position + Vector3(0, 1.0, 0), pos + Vector3(0, 1.3, 0)) < 0.98:
			continue
		best = p["who"]
		bd = d
	if best == null:
		if state == "hunt" or state == "warn":
			_set_state("wander")
			_goal = global_position
		target = null
		return
	target = best
	if state == "wander":
		if info["mutant"] or bd < 11.0 or _anger > 0.0:
			_set_state("hunt")
		elif kind == "mammoth":
			_set_state("warn")
		else:
			_set_state("warn")
	elif state == "warn":
		# A bear sizes you up first; a mammoth only defends its space.
		if kind == "mammoth":
			if bd < 9.0: _set_state("hunt")
		elif _state_time > 3.2:
			_set_state("hunt")
	elif state == "hunt" and kind == "mammoth" and bd > 30.0 and _anger <= 0.0:
		_set_state("wander")

func _target_pos() -> Vector3:
	return (target as Node3D).global_position if is_instance_valid(target) else global_position

func _act(delta: float) -> void:
	var want := 0.0
	var to := global_position
	match state:
		"wander":
			if global_position.distance_to(_goal) < 1.2 or _state_time > 16.0:
				_state_time = 0.0
				_path.clear()
				if randf() < 0.45:
					_goal = global_position
				else:
					_goal = _wander_goal()
			if global_position.distance_to(_goal) > 1.2:
				to = _goal
				want = float(info["walk"]) if _curious <= 0.0 else float(info["run"]) * 0.7
		"warn":
			_face(_target_pos(), delta * 3.0)
			_play("roar" if _state_time < 1.6 else "idle", 1.0)
			return
		"flee":
			var away := global_position - (Combat.I.player.global_position if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE else GameState.vehicle_pos)
			away.y = 0.0
			to = global_position + away.normalized() * 12.0
			want = float(info["run"]) * 0.95
		"hunt":
			to = _target_pos()
			var d := Vector2(to.x - global_position.x, to.z - global_position.z).length()
			if d < float(info["reach"]) and absf(to.y - global_position.y) < 1.8:
				_face(to, delta * 7.0)
				_strike(delta)
				return
			want = info["run"]
		"raid":
			to = raid_target
			if Vector2(to.x - global_position.x, to.z - global_position.z).length() < 2.6:
				_face(GameState.vehicle_pos, delta * 5.0)
				_strike(delta)
				return
			want = info["run"]
	if _hit_at >= 0.0:
		_strike(delta)
		return
	_speed = move_toward(_speed, want, delta * 9.0)
	if _speed > 0.05 and to.distance_to(global_position) > 0.3:
		_step(to, delta)
	if _speed < 0.15:
		_play("idle", 1.0)
	elif _speed < float(info["walk"]) * 1.8:
		_play("walk", _speed / float(info["nwalk"]))
	else:
		_play("run", _speed / float(info["nrun"]))

func _wander_goal() -> Vector3:
	if home:
		var spots := home.lairs
		return home.global_position + spots[randi() % spots.size()]
	if not home_station.is_empty():
		var c: Vector3 = home_station["center"]
		return c + Vector3(randf_range(-2.6, 2.6), 0.3, randf_range(-3.6, 3.6))
	var a := randf() * TAU
	var g := global_position + Vector3(cos(a), 0, sin(a)) * randf_range(8.0, 22.0)
	if world.is_in_crevasse(g.x, g.z) or world.is_sheltered(g):
		return global_position
	return g

func _step(to: Vector3, delta: float) -> void:
	_step_plain(to, delta)

func _step_plain(to: Vector3, delta: float) -> void:
	var next := to
	if home and (home.near(global_position, 1.0) or home.near(to, 1.0)):
		_path_in -= delta
		if _path.is_empty() or _path_in <= 0.0:
			_path_in = 0.7
			_path = home.path(global_position, to)
		while _path.size() > 1 and Vector2(_path[0].x - global_position.x, _path[0].z - global_position.z).length() < 0.45:
			_path.remove_at(0)
		if not _path.is_empty():
			next = _path[0]
	_face(next, delta * 5.0)
	var dir := Vector3(sin(yaw), 0, cos(yaw))
	var aim := next - global_position
	aim.y = 0.0
	# Slow down for sharp turns instead of circling the target.
	var turn := clampf(dir.dot(aim.normalized()), 0.12, 1.0)
	var old := global_position
	var p := old + dir * minf(_speed * turn * delta, aim.length())
	if not (home or not home_station.is_empty()):
		if world.is_in_crevasse(p.x, p.z):
			_goal = old
			if state != "hunt":
				_set_state("wander")
			return
	p = world.resolve_people(old, p, minf(float(info["r"]), 0.55 if info["mutant"] and not info.has("horror") else 1.6))
	p = Combat.I.cruiser.push_outside_hull(p, float(info["r"]) if info.has("horror") else 0.0)
	p.y = world.get_floor_height_for_player(p)
	p.y = lerpf(old.y, p.y, minf(1.0, delta * 12.0))
	global_position = p

func _face(p: Vector3, amount: float) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		yaw = lerp_angle(yaw, atan2(d.x, d.z), clampf(amount, 0.0, 1.0))
	rotation = Vector3(0, yaw, 0)

func _strike(delta: float) -> void:
	_strike_plain(delta)

func _strike_plain(delta: float) -> void:
	_speed = 0.0
	_next_hit -= delta
	if _hit_at < 0.0:
		if _next_hit <= 0.0:
			_anim = ""
			_play("attack", 1.0)
			_strikes = (_strikes + 1) % 16
			_hit_at = info.get("hit", 0.42 if kind != "mammoth" else 0.65)
			_next_hit = info["every"]
		elif not (ap.is_playing() and ap.current_animation == "attack"):
			_play("idle", 1.4)
		return
	_hit_at -= delta
	if _hit_at > 0.0:
		return
	_hit_at = -1.0
	if state == "raid":
		raid_hits += 1
		Combat.I.wildlife.on_raid_hit(self)
		NetworkManager.tell({"e": "raid", "c": get_index()})
		return
	if not is_instance_valid(target):
		return
	var tp := _target_pos()
	if Vector2(tp.x - global_position.x, tp.z - global_position.z).length() < float(info["reach"]) + 0.7 and absf(tp.y - global_position.y) < 2.4:
		var dmg: float = float(info["dmg"]) * randf_range(0.8, 1.2)
		if info.has("cave") and target is CrewMember: # companions cannot be expected to know the rules down there
			dmg *= 0.45
		if target is PlayerController:
			GameState.hurt(dmg, info["name"])
		elif target.has_method("hurt"):
			target.hurt(dmg, self)
