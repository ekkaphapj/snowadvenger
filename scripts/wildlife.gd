extends Node3D
class_name Wildlife
## Decides which animals are about. A fixed pool is reused, so nothing is loaded in the middle of play.

const POOL := {"polar_bear": 3, "mammoth": 3, "zombie_bear": 3, "zombie_seal": 3}

var world: AntarcticWorld
var cruiser: SnowCruiser
var player: PlayerController
var pool: Array[Creature] = []

var _check_in: float = 8.0
var _raid_in: float = 90.0
var _lairs: Dictionary = {} # building or station id -> [[kind, local position], ...], drawn once per expedition
var _awake: Dictionary = {}
var _seen: Dictionary = {}

func build() -> void:
	for k in POOL:
		for i in range(POOL[k]):
			var c := Creature.new()
			c.name = "%s_%d" % [k, i]
			add_child(c)
			c.setup(k, world)
			pool.append(c)
	GameState.shot_fired.connect(func(at: Vector3):
		for c in pool:
			if c.alive:
				c.alert(at))

func alive() -> Array[Creature]:
	var out: Array[Creature] = []
	for c in pool:
		if c.alive:
			out.append(c)
	return out

func reset() -> void:
	for c in pool:
		c.despawn()
	_check_in = 10.0
	_raid_in = 90.0
	_awake.clear()
	_seen.clear()
	_lairs.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for b in world.ruins:
		var list: Array = []
		var places := b.lairs.duplicate()
		places.shuffle()
		for i in range(rng.randi_range(3, 4)):
			list.append(["zombie_bear" if (i % 2 == 0) else "zombie_seal", places[i]])
		_lairs[b] = list
	for st in world.abandoned_stations:
		# The first station on the road is always empty; deeper ones usually are not.
		var chance := 0.0 if float(st["center"].z) > -700.0 else 0.72
		if rng.randf() < chance:
			_lairs[st["id"]] = [["zombie_seal" if rng.randf() < 0.6 else "zombie_bear", Vector3(rng.randf_range(-1.5, 1.5), 0.3, rng.randf_range(-3.0, 3.0))]]

func _free(kind: String) -> Creature:
	for c in pool:
		if c.kind == kind and not c.alive and not c.visible:
			return c
	return null

func add(kind: String, at: Vector3, facing: float) -> Creature:
	var c := _free(kind)
	if c:
		c.spawn(at, facing)
	return c

func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	var focus := player.global_position
	for c in pool:
		if c.visible and not c.keep and (not c.info["mutant"] or (c.home == null and c.home_station.is_empty())) and Vector2(c.global_position.x - focus.x, c.global_position.z - focus.z).length() > 175.0:
			c.despawn()
	_wake_lairs(focus)
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = randf_range(9.0, 17.0)
		_maybe_spawn(focus)
	_watch_cruiser(delta)
	# How close the nearest hunter is decides the music.
	var near := 0.0
	var here := GameState.vehicle_pos if GameState.player_mode == GameState.PlayerMode.DRIVING else focus
	for c in pool:
		if c.alive and c.state in ["hunt", "raid"]:
			near = maxf(near, 1.0 - c.global_position.distance_to(here) / 48.0)
	GameState.danger = near

func _wake_lairs(focus: Vector3) -> void:
	for b in world.ruins:
		_wake(b, b, {}, b.global_position, focus)
	for st in world.abandoned_stations:
		if _lairs.has(st["id"]):
			_wake(st["id"], null, st, st["center"], focus)

func _wake(key, b: Building, st: Dictionary, centre: Vector3, focus: Vector3) -> void:
	var d := Vector2(centre.x - focus.x, centre.z - focus.z).length()
	if d < 62.0 and not _awake.has(key):
		var made: Array = []
		for l in _lairs[key]:
			var c := add(l[0], centre + l[1], randf() * TAU)
			if c:
				c.home = b
				c.home_station = st
				made.append([c, l])
		_awake[key] = made
	elif d > 95.0 and _awake.has(key):
		# Whatever is still alive will be there next time.
		var left: Array = []
		for m in _awake[key]:
			var c: Creature = m[0]
			if c.alive:
				left.append(m[1])
			if c.alive or c.visible:
				c.despawn()
		_lairs[key] = left
		_awake.erase(key)

func _maybe_spawn(focus: Vector3) -> void:
	var deep := clampf(-focus.z / 2400.0, 0.0, 1.0)
	if focus.z > -170.0 or focus.z < GameState.DESTINATION_Z + 90.0:
		return
	var wild := 0
	for c in pool:
		if c.visible and not c.info["mutant"]:
			wild += 1
	var on_foot := GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE
	if wild >= 1 + int(deep * 3.0) + (1 if on_foot else 0) or randf() > 0.55 + deep * 0.35:
		return
	var a := randf() * TAU
	var dist := randf_range(48.0, 75.0)
	if not on_foot: # out on the plain ahead of the cruiser
		a = PI * 1.5 + randf_range(-1.1, 1.1)
		dist = randf_range(80.0, 130.0)
	var p := focus + Vector3(cos(a) * dist, 0, sin(a) * dist)
	if world.is_in_crevasse(p.x, p.z) or world.is_sheltered(p) or absf(p.x - world.get_corridor_center_x(p.z)) > 95.0:
		return
	p.y = world.get_terrain_height(p.x, p.z)
	var face := randf() * TAU
	if focus.z < -420.0 and randf() < 0.42:
		if add("mammoth", p, face) and randf() < 0.55:
			var q := p + Vector3(7.0, 0, 4.0)
			q.y = world.get_terrain_height(q.x, q.z)
			add("mammoth", q, face)
	else:
		add("polar_bear", p, face)

# A cruiser with nobody on board attracts animals.
func _watch_cruiser(delta: float) -> void:
	if GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE or cruiser.global_position.z > -250.0:
		_raid_in = randf_range(70.0, 130.0)
		return
	if player.global_position.distance_to(cruiser.global_position) < 28.0:
		return
	_raid_in -= delta
	if _raid_in > 0.0:
		return
	_raid_in = randf_range(90.0, 160.0)
	var side := 1.0 if randf() < 0.5 else -1.0
	var p := cruiser.global_position + Vector3(side * 42.0, 0, randf_range(-16.0, 16.0))
	if world.is_sheltered(p) or world.is_in_crevasse(p.x, p.z):
		return
	p.y = world.get_terrain_height(p.x, p.z)
	var c := add("polar_bear", p, 0.0)
	if c == null:
		return
	c.raid_target = cruiser.visual_root.to_global(Vector3(3.6 * side, 0.4, 2.0))
	c._set_state("raid")
	if Combat.I.crew.guards().is_empty():
		GameState.notify("มีสัตว์กำลังมุ่งไปที่รถ และไม่มีใครเฝ้า! รีบกลับไปที่รถ", "danger")

func on_raid_hit(c: Creature) -> void:
	GameState.wear_vehicle(0.0, 5.0)
	AudioManager.play_sfx("impact", -10.0)
	AudioManager.play_at("claw_metal", c.global_position, -2.0, 60.0)
	if randf() < 0.4 and GameState.food > 0 and Combat.I.crew.guards().is_empty():
		GameState.food -= 1
		GameState.notify("%sตะปบรถเสียหายและคาบเสบียงไป 1 ชุด!" % c.info["name"], "danger")
	else:
		GameState.notify("%sกำลังตะปบตัวถังรถ! (ตัวถัง %.0f%%)" % [c.info["name"], GameState.hull_integrity], "danger")
