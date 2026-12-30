extends Node3D
class_name Wildlife
## Decides which animals are about. A fixed pool is reused, so nothing is loaded in the middle of play.

const POOL := {"polar_bear": 3, "mammoth": 3, "zombie_bear": 3, "zombie_seal": 3, "stalker": 4, "wraith": 2, "burrower": 2, "hollow_bear": 2, "leviathan": 1, "white_king": 1, "weaver": 5, "watcher": 4, "listener": 1, "queen": 1}
# Where each horror begins to roam (metres from the centre), how often it is chosen, and when it comes out:
# "storm" only in a blizzard, "night" only in the dark, "dark" in either, "" at any hour.
const ROAM := {"stalker": [500.0, 1.2, "dark"], "wraith": [900.0, 1.6, "storm"], "burrower": [1230.0, 0.9, ""], "hollow_bear": [1450.0, 1.5, "night"]}

## Is this the hour of that kind?
static func abroad(k: String) -> bool:
	if not ROAM.has(k):
		return true
	var storm := GameState.storm_intensity > 0.42
	var night := GameState.is_night_time()
	match str(ROAM[k][2]):
		"storm": return storm
		"night": return night
		"dark": return storm or night
	return true

var world: AntarcticWorld
var cruiser: SnowCruiser
var player: PlayerController
var pool: Array[Creature] = []

var _check_in: float = 8.0
var _raid_in: float = 90.0
var _horror_in: float = 50.0
var _told: Dictionary = {}     # when a blow against the truck was last reported
var _lairs: Dictionary = {} # building or station id -> [[kind, local position], ...], drawn once per expedition
var _awake: Dictionary = {}
var _seen: Dictionary = {}

func build() -> void:
	var slice := Time.get_ticks_usec()
	for k in POOL:
		var source: PackedScene = load("res://assets/life/%s.glb" % k)
		for i in range(POOL[k]):
			var c: Creature = Dweller.new() if Creature.KIND[k].has("cave") else (Horror.new() if Creature.KIND[k].has("horror") else Creature.new())
			c.name = "%s_%d" % [k, i]
			add_child(c)
			c.setup(k, world, source)
			pool.append(c)
			if Time.get_ticks_usec() - slice >= 5000:
				await get_tree().process_frame
				slice = Time.get_ticks_usec()
	GameState.shot_fired.connect(func(at: Vector3):
		if not following():
			heard(at))

func heard(at: Vector3) -> void:
	for c in pool:
		if c.alive:
			c.alert(at)

# ------------------------------------------------------------------ the same animals for everybody, see SharedWorld
func following() -> bool:
	return SharedWorld.I != null and SharedWorld.I.following

func rows() -> Array:
	var out: Array = []
	for i in range(pool.size()):
		if pool[i].visible:
			out.append(pool[i].row(i))
	return out

func apply(list: Array, ts: float) -> void:
	var here: Dictionary = {}
	for r in list:
		var i := int(r[0])
		if i >= 0 and i < pool.size():
			here[i] = true
			pool[i].follow_row(r, ts)
	for i in range(pool.size()):
		if pool[i].visible and not here.has(i):
			pool[i].despawn()

## Somebody else takes the animals over, or this game does.
func change_hands(to_others: bool) -> void:
	_awake.clear()
	if to_others:
		for c in pool:
			c.despawn()
		return
	for c in pool:
		if c.visible and c.remote:
			c.take_over()
			if c.alive and c.info["mutant"] and (c.home or not c.home_station.is_empty()):
				var key = c.home if c.home else c.home_station["id"]
				if not _awake.has(key):
					_awake[key] = []
				_awake[key].append([c, [c.kind, c.global_position - (c.home.global_position if c.home else c.home_station["center"])]])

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
	_horror_in = 50.0
	_told.clear()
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
	if following():
		return null
	var c := _free(kind)
	if c == null: # the snow has already covered the oldest of the dead
		for q in pool:
			if q.kind == kind and not q.alive and q._state_time > 1.5 and (c == null or q._state_time > c._state_time):
				c = q
		if c:
			c.despawn()
	if c:
		c.spawn(at, facing)
	return c

func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	var focus := player.global_position
	if following():
		_hunted(focus)
		return
	var all: Array[Vector3] = SharedWorld.I.everyone() if SharedWorld.I else ([focus] as Array[Vector3])
	for c in pool:
		if c.visible and not c.keep and (not c.info["mutant"] or (c.home == null and c.home_station.is_empty())) and _away(c.global_position, all) > 175.0:
			c.despawn()
	_wake_lairs(all)
	var outside := all.filter(func(p): return world.cave_at(p) == null) # nothing new gathers over people below the ground
	if not outside.is_empty():
		_check_in -= delta
		if _check_in <= 0.0:
			_check_in = randf_range(9.0, 17.0)
			_maybe_spawn(outside.pick_random())
		_send_horrors(delta, outside)
	_watch_cruiser(delta)
	_hunted(focus)

func _away(p: Vector3, all: Array[Vector3]) -> float:
	var best := INF
	for f in all:
		best = minf(best, Vector2(p.x - f.x, p.z - f.z).length())
	return best

func _hunted(focus: Vector3) -> void:
	# How close the nearest hunter is decides the music.
	var near := 0.0
	var here := GameState.vehicle_pos if GameState.player_mode == GameState.PlayerMode.DRIVING else focus
	for c in pool:
		if c.alive and c.state in ["hunt", "raid"]:
			near = maxf(near, 1.0 - c.global_position.distance_to(here) / 48.0)
	GameState.danger = near

func _wake_lairs(all: Array[Vector3]) -> void:
	for b in world.ruins:
		_wake(b, b, {}, b.global_position, all)
	for st in world.abandoned_stations:
		if _lairs.has(st["id"]):
			_wake(st["id"], null, st, st["center"], all)

func _wake(key, b: Building, st: Dictionary, centre: Vector3, all: Array[Vector3]) -> void:
	var d := _away(centre, all)
	if d < 62.0 and not _awake.has(key):
		var made: Array = []
		for l in _lairs.get(key, []):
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
	var on_foot := focus.distance_to(cruiser.global_position) > 14.0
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

# ------------------------------------------------------------------ the horrors
## The deeper into the ice, the sooner the next one comes and the worse it is.
func _send_horrors(delta: float, all: Array[Vector3]) -> void:
	var gs := GameState
	var focus := all[0]
	for p in all:
		if p.z < focus.z:
			focus = p
	if focus.z > -500.0 or focus.z < gs.DESTINATION_Z + 210.0:
		return
	var deep := clampf((-focus.z - 500.0) / 1700.0, 0.0, 1.0)
	var out := focus.distance_to(cruiser.global_position) > 14.0
	for c in pool: # daylight, or the end of the storm, sends them home
		if c is Horror and c.alive and not c.keep and not (c as Horror).called and not (c as Horror).leaving and not abroad(c.kind):
			(c as Horror).leave()
	_horror_in -= delta * (1.0 + gs.storm_intensity) * (1.35 if gs.is_night_time() else 1.0)
	if _horror_in > 0.0:
		return
	_horror_in = lerpf(80.0, 42.0, deep) * randf_range(0.8, 1.25)
	var about := pool.filter(func(c): return c.visible and c.alive and c is Horror and not c.keep and not c.info.has("cave")).size()
	if about >= 1 + int(deep * 2.4) + (1 if all.size() > 2 else 0) or gs.crew_health < 25.0 or world.is_sheltered(focus) and randf() < 0.5:
		return
	var kinds: Array = []
	var sum := 0.0
	for k in ROAM:
		if -focus.z > ROAM[k][0] and abroad(k) and (out or k != "wraith"):
			var w: float = float(ROAM[k][1]) * (1.0 + clampf((-focus.z - float(ROAM[k][0])) / 700.0, 0.0, 1.0) * 0.4)
			kinds.append([k, w])
			sum += w
	if kinds.is_empty():
		return
	var pick := randf() * sum
	for k in kinds:
		pick -= k[1]
		if pick <= 0.0:
			var list: Array = [k[0]]
			if k[0] == "stalker": # they hunt in packs further in
				for i in range(int(deep * 2.6)):
					list.append("stalker")
			summon(list, focus, 62.0 if k[0] != "burrower" else 46.0)
			return

## Somebody ran, or something rang: how far away it can be heard.
func noise(at: Vector3, loud: float) -> void:
	if following():
		NetworkManager.tell({"e": "noise", "p": [snappedf(at.x, 0.1), snappedf(at.y, 0.1), snappedf(at.z, 0.1)], "r": loud})
		return
	for c in pool:
		if c.kind == "listener" and c.alive:
			(c as Dweller).hear(at, loud)

## Puts horrors around a place and lets them know.
func summon(kinds: Array, around: Vector3, far: float) -> Array[Creature]:
	var out: Array[Creature] = []
	var a := randf() * TAU
	for k in kinds:
		for attempt in range(8):
			var p := around + Vector3(cos(a), 0, sin(a)) * far
			a += 0.5
			if world.is_sheltered(p) or world.is_in_crevasse(p.x, p.z) or absf(p.x - world.get_corridor_center_x(p.z)) > 105.0:
				continue
			p.y = world.get_terrain_height(p.x, p.z)
			var c := add(k, p, atan2(around.x - p.x, around.z - p.z))
			if c:
				(c as Horror).wake()
				out.append(c)
			break
	return out

# A cruiser with nobody on board attracts animals.
func _watch_cruiser(delta: float) -> void:
	if GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE or cruiser.global_position.z > -250.0:
		_raid_in = randf_range(70.0, 130.0)
		return
	if player.global_position.distance_to(cruiser.global_position) < 28.0:
		return
	if SharedWorld.I and SharedWorld.I.friends().any(func(f): return f.global_position.distance_to(cruiser.global_position) < 28.0):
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
	if Combat.I.crew.unguarded():
		GameState.notify("มีสัตว์กำลังมุ่งไปที่รถ และไม่มีใครเฝ้า! รีบกลับไปที่รถ", "danger")

func on_raid_hit(c: Creature) -> void:
	var t: Array = c.info.get("truck", [5.0, 0.0, 0.0])
	var k := 1.0 if not c is Horror else 1.0 / sqrt(float(cruiser.plan["wear"])) # even the rover feels these
	GameState.wear_vehicle(0.0, float(t[0]) * k, float(t[1]) * k, float(t[2]) * k)
	AudioManager.play_sfx("impact", -10.0 if not c is Horror else -3.0)
	AudioManager.play_at("claw_metal", c.global_position, -2.0, 60.0)
	if c is Horror:
		Combat.I.shake(c.global_position, 0.3 + float(t[0]) * 0.06)
		var now := GameState.expedition_elapsed_sec
		if now - float(_told.get(c.kind, -100.0)) > 5.0:
			_told[c.kind] = now
			GameState.notify("%s กำลังโจมตีรถ! ตัวถัง %.0f%%  เครื่อง %.0f%%  ล้อ %.0f%%" % [c.info["name"], GameState.hull_integrity, GameState.engine_integrity, GameState.tire_integrity], "danger")
	elif randf() < 0.4 and GameState.food > 0 and Combat.I.crew.unguarded() and not following():
		GameState.use_stock({"food": 1})
		GameState.notify("%sตะปบรถเสียหายและคาบเสบียงไป 1 ชุด!" % c.info["name"], "danger")
	else:
		GameState.notify("%sกำลังตะปบตัวถังรถ! (ตัวถัง %.0f%%)" % [c.info["name"], GameState.hull_integrity], "danger")
