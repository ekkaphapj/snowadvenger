extends Node3D
class_name CrewManager
## Everyone at the research centre, the two who may come along, and what they notice on the way.

var world: AntarcticWorld
var cruiser: SnowCruiser
var player: PlayerController
var wildlife: Wildlife
var members: Array[CrewMember] = []
var crumbs: Array[Dictionary] = []
var door_by_crew: bool = false
var found_something: bool = false
var wake_all: bool = false
var voice_on: bool = true

var _said: Dictionary = {}
var _notice_in: float = 4.0
var _chat_in: float = 40.0
var _banter: Array = []
var _door_time: float = 0.0
var _was_outside: bool = true
var _seen_kinds: Dictionary = {}
var _site_said: Dictionary = {}
var _was_night: bool = false
var _player_room: String = ""
var _medic_in: float = 0.0
var _last_storm: float = 0.0
var _idle_at_base: float = 0.0
var _gossip_in: float = 9.0
var _team_cache: Array = []
var _team_mask: int = -1

func build() -> void:
	var slice := Time.get_ticks_usec()
	for d in CrewData.PEOPLE + CrewData.LOST:
		var m := CrewMember.new()
		add_child(m)
		m.setup(d, self)
		members.append(m)
		if Time.get_ticks_usec() - slice >= 5000:
			await get_tree().process_frame
			slice = Time.get_ticks_usec()
	GameState.player_mode_changed.connect(_on_player_mode)
	GameState.avalanche_warning.connect(func(on: bool):
		if on: _anyone("avalanche", 10.0))
	GameState.request_sleep_skip.connect(func(_h):
		for m in team():
			if m.task != "drive": m.stamina = minf(100.0, m.stamina + 55.0)
			m.hunger = maxf(5.0, m.hunger - 8.0)
			m.health = minf(100.0, m.health + 15.0))

func reset() -> void:
	_own_choice.clear()
	_told_guard = false
	if cruiser.control:
		cruiser.control.reset()
	crumbs.clear()
	_said.clear()
	_seen_kinds.clear()
	_site_said.clear()
	_banter.clear()
	_was_outside = true
	for s in world.hq.spots:
		s["by"] = ""
	for m in members:
		m.reset()
	_idle_at_base = 0.0
	for m in members:
		if not m.data.has("look"):
			m.place_at_random_spot()

func hide_survivors() -> void:
	# Two of the lost are still alive somewhere along the road: one in a small station, one in a laboratory.
	var rng := RandomNumberGenerator.new()
	rng.seed = Missions.I.draw + 17
	if NetworkManager.is_multiplayer: # everybody in the room looks for the same people in the same places
		rng.seed = hash(NetworkManager.room_code + "lost")
	var lost := members.filter(func(m): return m.data.has("look"))
	for i in range(lost.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var swap: CrewMember = lost[i]
		lost[i] = lost[j]
		lost[j] = swap
	var sts := world.abandoned_stations.filter(func(s): return float(s["center"].z) < -700.0)
	var st: Dictionary = sts[rng.randi() % sts.size()]
	wildlife._lairs.erase(st["id"])
	_hide(lost[0], st["center"] + Vector3(float(st["door_side"]) * (float(st["half_w"]) - 0.95), 0.26, float(st["half_d"]) - 0.95), str(st["name"]))
	var b: Building = world.ruins[rng.randi() % world.ruins.size()]
	var at := Vector3(5.7, 3.5, 9.2)
	wildlife._lairs[b] = wildlife._lairs[b].filter(func(l): return (l[1] as Vector3).distance_to(at) > 6.0)
	_hide(lost[1], b.global_position + at, b.title)

func _hide(m: CrewMember, at: Vector3, where: String) -> void:
	m.hideout = at
	m.global_position = at
	m.health = 55.0
	m.trust = 25.0
	Missions.I.add_rescue(m, at, where)

func team() -> Array:
	# Those this player invited; friends look after their own.
	var mask := 0
	var bit := 1
	for m in members:
		if m.recruited and m.alive and not m.puppet:
			mask |= bit
		bit <<= 1
	if mask == _team_mask:
		return _team_cache
	_team_mask = mask
	var out: Array = []
	for m in members:
		if m.recruited and m.alive and not m.puppet:
			out.append(m)
	_team_cache = out
	return out

func unguarded() -> bool:
	return guards().is_empty() and not members.any(func(m): return m.puppet and m.recruited and m.alive and m.aboard)

func full() -> bool:
	return SharedWorld.I.headcount() >= SharedWorld.CAPACITY

func open_truck() -> void:
	if GameState.cruiser_door_open:
		return
	if NetworkManager.is_multiplayer:
		cruiser.toggle_door()
	else:
		GameState.cruiser_door_open = true
		AudioManager.play_sfx("click", -8.0)

func guards() -> Array:
	return team().filter(func(m): return m.aboard or m.order == "guard" or m.global_position.distance_to(cruiser.global_position) < 14.0)

func has_medic() -> bool:
	return team().any(func(m): return m.data["medic"])

func best_heal() -> float:
	return team().reduce(func(a, m): return maxf(a, float(m.data["heal"])), 0.0)

func can_arm() -> bool:
	return GameState.locker_weapons.any(func(w): return int(w["mag"]) + int(GameState.locker_ammo.get(Weapons.DEF[w["id"]]["ammo"], 0)) > 0)

func danger_outside() -> bool:
	return wildlife.alive().any(func(c): return c.state in ["hunt", "raid"] and c.global_position.distance_to(cruiser.global_position) < 26.0)

func away_from_base() -> bool:
	return cruiser.global_position.z < -150.0

# ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	count_suits()
	var in_hq := world.hq.interior.visible
	for m in members:
		if m.recruited or not m.alive:
			m.visible = true
			if not m.aboard:
				var bd := world.building_at(m.global_position, 1.0)
				if bd:
					bd.visitors.append(m.global_position)
		elif m.hideout.x != INF:
			m.visible = m.global_position.distance_to(player.global_position) < 60.0
			if not m.visible:
				continue
		elif m.data.has("look"):
			m.visible = false
			continue
		else:
			m.visible = in_hq
			if not in_hq:
				continue
			world.hq.visitors.append(m.global_position)
		m.tick(delta)
	_drop_crumbs()
	_mind_the_door(delta)
	_medic_in -= delta
	_notice_in -= delta
	if _notice_in <= 0.0:
		_notice_in = 0.6
		if not team().is_empty():
			_notice()
	_base_life(delta, in_hq)
	_chat_in -= delta
	if _chat_in <= 0.0:
		_chat_in = randf_range(45.0, 95.0)
		_small_talk()
	for i in range(_banter.size() - 1, -1, -1):
		_banter[i][0] -= delta
		if _banter[i][0] <= 0.0:
			var b: Array = _banter[i]
			_banter.remove_at(i)
			if b[1].alive:
				if b.size() > 3: b[1].murmur(b[2])
				else: b[1].speak(b[2])

func _base_life(delta: float, in_hq: bool) -> void:
	# People at the centre talk to each other and greet whoever walks by.
	var gs := GameState
	if in_hq and gs.player_mode == gs.PlayerMode.ON_FOOT_OUTSIDE:
		_gossip_in -= delta
		if _gossip_in <= 0.0:
			_gossip_in = 2.0
			var staff := members.filter(func(m): return not m.puppet and not m.recruited and m.alive and m.visible and m.hideout.x == INF and m.busy_until < gs.expedition_elapsed_sec and not m._spot.get("lie", false))
			for m in staff:
				if m.global_position.distance_to(player.global_position) < 3.4 and may_say(m, "pass", 100.0):
					var h := gs.time_of_day
					m.face(player.global_position, 1.0)
					m.speak(CrewData.HELLO_PASSING["morning" if h > 5.0 and h < 10.0 else ("day" if h >= 10.0 and h < 17.0 else ("evening" if h >= 17.0 and h < 21.0 else "night"))].pick_random())
					return
			for a in staff:
				for o in staff:
					if a != o and a._moving < 0.1 and o._moving < 0.1 and a.global_position.distance_to(o.global_position) < 4.5 and may_say(a, "gossip", 60.0) and may_say(o, "gossip", 60.0):
						var line: String = CrewData.GOSSIP.pick_random()
						a.murmur(line.get_slice("|", 0))
						_banter.append([4.0, o, line.get_slice("|", 1), true])
						_gossip_in = randf_range(9.0, 18.0)
						return
	# Nobody likes standing about while the cruiser is still empty.
	if away_from_base() or gs.player_mode != gs.PlayerMode.ON_FOOT_OUTSIDE:
		_idle_at_base = 0.0
		return
	_idle_at_base += delta
	if _idle_at_base > 28.0 and (gs.food < 14 or gs.medkits < 3 or gs.spare_parts < cruiser.plan["parts"]) and gs.get_current_weight_kg() < gs.MAX_CARGO_KG - 160.0:
		_idle_at_base = 0.0
		for m in team():
			if m.order == "follow" and m._need == "" and m.trust > 30.0 and may_say(m, "load_self", 240.0) and not team().any(func(o): return o.order == "load"):
				m.order = "load"
				m.say("load_self")
				return

func _drop_crumbs() -> void:
	if GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE:
		crumbs.clear()
		return
	var p := player.global_position
	if crumbs.is_empty() or p.distance_to(crumbs[-1]["pos"]) > 0.55:
		if not crumbs.is_empty() and p.distance_to(crumbs[-1]["pos"]) > 6.0:
			crumbs.clear()
		crumbs.append({"pos": p})
		if crumbs.size() > 200:
			crumbs.pop_front()

func next_crumb(from: Vector3, cur: int) -> int:
	if crumbs.is_empty():
		return -1
	if cur < 0 or cur >= crumbs.size():
		for i in range(crumbs.size() - 1, -1, -2):
			var c: Vector3 = crumbs[i]["pos"]
			if c.distance_to(from) < 7.0 and absf(c.y - from.y) < 0.7 and clear_walk(from, c):
				return i
		return -1
	var at: Vector3 = crumbs[cur]["pos"]
	if Vector2(at.x - from.x, at.z - from.z).length() < 0.4:
		return mini(cur + 1, crumbs.size() - 1)
	return cur

func _mind_the_door(delta: float) -> void:
	# Whoever opened the cruiser door closes it again, and nobody lets the heat out for long.
	if not GameState.cruiser_door_open or (NetworkManager.is_multiplayer and not door_by_crew):
		_door_time = 0.0
		return
	_door_time += delta
	if GameState.npc_driving and absf(GameState.current_speed_kmh) > 2.0:
		_close_door()
		return
	var at := cruiser.get_exterior_door_world_pos()
	var busy := team().any(func(m): return (m.global_position.distance_to(at) < 3.2) and m._moving > 0.2)
	if busy or (GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and player.global_position.distance_to(at) < 3.4):
		_door_time = minf(_door_time, 1.0)
		return
	if door_by_crew and _door_time > 2.2:
		_close_door()
	elif _door_time > 16.0:
		var inside := team().filter(func(m): return m.aboard)
		if not inside.is_empty():
			inside[0].say("door")
			_close_door()

func _close_door() -> void:
	if NetworkManager.is_multiplayer:
		cruiser.toggle_door()
	GameState.cruiser_door_open = false
	door_by_crew = false
	AudioManager.play_sfx("door_slam", -10.0)

var _own_choice: Dictionary = {}

func _on_player_mode(mode: int) -> void:
	var outside := mode == GameState.PlayerMode.ON_FOOT_OUTSIDE
	if GameState.phase == GameState.Phase.PLAYING:
		if mode == GameState.PlayerMode.DRIVING:
			_man_the_console()
			for m in team():
				if m.order == "drive":
					cruiser.stop_autopilot()
					m.stop_driving()
				elif m.order in ["wait", "scavenge", "load"]:
					m.order = "follow"
		if outside and not _was_outside:
			_all_out()
		elif not outside and _was_outside:
			for m in team():
				if m.order == "wait":
					m.order = "follow"
	_was_outside = outside

func _man_the_console() -> void:
	# Whoever is best with engines goes to the control desk without being asked.
	var t := team().filter(func(m): return m.order == "follow" and m._need == "" and m.task == "" and m.escort == CrewMember.STAYS and not _own_choice.has(m))
	if t.is_empty() or team().any(func(m): return m.order in ["operate", "guard"]):
		return
	t.sort_custom(func(a, b): return a.data["levels"][CrewData.FIX] > b.data["levels"][CrewData.FIX])
	t[0].order = "operate"
	t[0].say("operate")

func _all_out() -> void:
	# Everybody waits aboard, except those who were told to come along.
	if away_from_base():
		_man_the_console()
	var t := team()
	for m in t:
		if m.order == "operate" and m.escort != CrewMember.STAYS:
			m.order = "follow"
	if away_from_base() and not _told_guard and not t.is_empty() and t.all(func(m): return m.order == "follow" and m.escort != CrewMember.STAYS):
		_told_guard = true
		GameState.notify("ทุกคนลงไปด้วย ไม่มีใครเฝ้ารถ (กดทีม แล้วเลือก \"นั่งแผงควบคุม\" ได้)", "info")

var _told_guard: bool = false

## Over the radio: come here. They stay until everybody is back in the truck.
func call_over(m: CrewMember) -> void:
	if m._need == "sleep" and m.stamina > 25.0: # up you get
		m._need = ""
		if m.aboard and m._model.rotation.x != 0.0:
			m._stand_up()
			m.lp = cruiser.plan["beside_bed"]
			m.position = m.lp
			m._path.clear()
	m.escort = maxi(m.escort, CrewMember.ONCE)
	give_order(m, "follow", "called" if m.global_position.distance_to(player.global_position) > 12.0 or m.aboard else "follow")

func send_back(m: CrewMember) -> void:
	m.escort = CrewMember.STAYS
	give_order(m, "return", "stay_in")

func take_along(m: CrewMember) -> void:
	m.escort = CrewMember.ALWAYS
	give_order(m, "follow", "escort")

# ------------------------------------------------------------------ routes
func _hull_blocks(a: Vector3, b: Vector3) -> bool:
	var la := cruiser.visual_root.to_local(a)
	var lb := cruiser.visual_root.to_local(b)
	la.y = 0.0
	lb.y = 0.0
	return AABB(Vector3(-3.15, -1, -9.0), Vector3(6.3, 2, 20.2)).intersects_segment(la, lb) != null

func clear_walk(a: Vector3, b: Vector3) -> bool:
	if a.distance_to(b) > 20.0 or _hull_blocks(a, b):
		return false
	var up := Vector3(0, 0.8, 0)
	if world.trace(a + up, b + up) < 0.97:
		return false
	for bl in world.buildings:
		if bl.near(a, 0.5) or bl.near(b, 0.5):
			if not bl._walkable(a - bl.global_position, b - bl.global_position):
				return false
	var mid := (a + b) * 0.5
	return not world.is_in_crevasse(mid.x, mid.z)

func _hut_at(p: Vector3) -> Dictionary:
	# Warehouse and small stations: one room, one door.
	if world.is_point_inside_warehouse(p):
		return {"c": world.warehouse_center, "side": -1.0, "hw": world.warehouse_half.x, "aisle": world.warehouse_center + Vector3(1.4, 0, 0)}
	for st in world.abandoned_stations:
		if world.is_point_inside_abandoned_station(p, st):
			return {"c": st["center"], "side": st["door_side"], "hw": st["half_w"]}
	return {}

func _around(a: Vector3, b: Vector3) -> PackedVector3Array:
	# Straight across the snow, round the cruiser if it is in the way.
	var out := PackedVector3Array()
	if _hull_blocks(a, b):
		var corner: Array[Vector3] = []
		for c in [Vector3(-4.0, 0, -9.9), Vector3(4.0, 0, -9.9), Vector3(4.0, 0, 12.0), Vector3(-4.0, 0, 12.0)]:
			corner.append(cruiser.visual_root.to_global(c))
		var best := INF
		var pick: Array = []
		for i in range(4):
			if _hull_blocks(a, corner[i]):
				continue
			if not _hull_blocks(corner[i], b):
				var l := a.distance_to(corner[i]) + corner[i].distance_to(b)
				if l < best:
					best = l
					pick = [corner[i]]
			for j in [(i + 1) % 4, (i + 3) % 4]:
				if not _hull_blocks(corner[j], b):
					var l := a.distance_to(corner[i]) + corner[i].distance_to(corner[j]) + corner[j].distance_to(b)
					if l < best:
						best = l
						pick = [corner[i], corner[j]]
		for c in pick:
			out.append(c)
	out.append(b)
	return out

func plan(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := world.building_at(from, 0.3)
	var b := world.building_at(to, 0.3)
	if a and a == b:
		return a.path(from, to)
	var ha := _hut_at(from)
	var hb := _hut_at(to)
	var out := PackedVector3Array()
	if not ha.is_empty() and not hb.is_empty() and ha["c"] == hb["c"]:
		out.append(to)
		return out
	var cur := from
	if a:
		out.append_array(a.path(from, a.global_position + a.gate_out))
		cur = a.global_position + a.gate_out
	elif not ha.is_empty():
		var door: Vector3 = ha["c"] + Vector3(float(ha["side"]) * float(ha["hw"]), 0, 0)
		if ha.has("aisle") and from.x > ha["aisle"].x - 3.5:
			out.append(ha["aisle"])
		out.append(door - Vector3(float(ha["side"]) * 1.2, 0, 0))
		cur = door + Vector3(float(ha["side"]) * 1.4, 0, 0)
		out.append(cur)
	var tail := PackedVector3Array()
	var entry := to
	if b:
		entry = b.global_position + b.gate_out
		tail = b.path(entry, to)
	elif not hb.is_empty():
		var door: Vector3 = hb["c"] + Vector3(float(hb["side"]) * float(hb["hw"]), 0, 0)
		entry = door + Vector3(float(hb["side"]) * 1.4, 0, 0)
		tail = PackedVector3Array([door - Vector3(float(hb["side"]) * 1.2, 0, 0), to])
		if hb.has("aisle"):
			tail.insert(1, hb["aisle"])
	out.append_array(_around(cur, entry))
	out.append_array(tail)
	return out

func open_doors(p: Vector3, _who: CrewMember) -> void:
	if not GameState.warehouse_door_open and p.distance_to(world.get_warehouse_door_pos()) < 2.4:
		GameState.warehouse_door_open = true
	for st in world.abandoned_stations:
		if not st["door_open"] and p.distance_to(st["door_pos"]) < 2.4:
			st["door_open"] = true
	for b in world.ruins:
		var d: Dictionary = b.doors[0]
		if not d["open"] and p.distance_to(b.global_position + d["pos"]) < 2.2:
			d["open"] = true

func plan_inside(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var da := cruiser.get_deck_for_y(from.y)
	var db := cruiser.get_deck_for_y(to.y)
	const D1 := SnowCruiser.DECK1_Y
	const D2 := SnowCruiser.DECK2_Y
	var cur := from
	if da != db:
		var up := db == 2
		_through(out, cur, Vector3(0.0, D1 if da == 1 else D2, 0.8 if up else -2.9), da)
		if up:
			out.append_array([Vector3(-0.3, D1, 0.75), Vector3(-1.15, D1, 0.72), Vector3(-1.15, D1, 0.25), Vector3(-1.15, D2, -2.25), Vector3(-1.15, D2, -2.75), Vector3(0.0, D2, -2.9)])
		else:
			out.append_array([Vector3(-1.15, D2, -2.75), Vector3(-1.15, D2, -2.25), Vector3(-1.15, D1, 0.25), Vector3(-1.15, D1, 0.72), Vector3(0.0, D1, 0.75)])
		cur = out[-1]
	_through(out, cur, to, db)
	return out

func _through(out: PackedVector3Array, a: Vector3, b: Vector3, deck: int) -> void:
	var walls: Array = cruiser.plan["walls"][deck].duplicate()
	var south := b.z > a.z
	if not south:
		walls.reverse()
	var y := cruiser.floor_y(deck)
	for w in walls:
		if (w[0] > a.z and w[0] < b.z) or (w[0] < a.z and w[0] > b.z):
			var s := 0.42 if south else -0.42
			out.append(Vector3(w[1], y, w[0] - s))
			out.append(Vector3(w[1], y, w[0] + s))
	out.append(b)

func cabin_floor(q: Vector3, y: float) -> float:
	if cruiser.plan["decks"] == 2 and q.x > SnowCruiser.STAIR_X_MIN and q.x < SnowCruiser.STAIR_X_MAX and q.z < 0.25 and q.z > -2.25:
		return lerpf(SnowCruiser.DECK1_Y, SnowCruiser.DECK2_Y, clampf((0.25 - q.z) / 2.5, 0.0, 1.0))
	return cruiser.floor_y(cruiser.get_deck_for_y(y))

func open_cabin_doors(p: Vector3, to: Vector3) -> void:
	var deck := cruiser.get_deck_for_y(p.y)
	for d in cruiser.interior_doors:
		if int(d["deck"]) == deck and not d["open"] and absf(float(d["z"]) - p.z) < 1.0 and (to.z - p.z) * (float(d["z"]) - p.z) >= 0.0:
			d["open"] = true

# ------------------------------------------------------------------ jobs
func next_warehouse_load(held: Array = []) -> Dictionary:
	# `held`: what the asker already has in the arms.
	var gs := GameState
	var have := {}
	for l in held:
		have[l["type"]] = float(have.get(l["type"], 0.0)) + float(l["amount"])
	if gs.get_current_weight_kg() > gs.MAX_CARGO_KG - 160.0:
		return {}
	var want := ""
	if gs.food + have.get("food", 0.0) < 14: want = "food"
	elif gs.fuel + gs.reserve_fuel + have.get("fuel", 0.0) < 255.0: want = "fuel"
	elif gs.medkits + have.get("medkit", 0.0) < 3: want = "medkit"
	elif gs.spare_parts + have.get("parts", 0.0) < cruiser.plan["parts"]: want = "parts"
	if want != "":
		for it in world.warehouse_interactables:
			if it["type"] == want:
				return {"type": want, "label": it["label"], "amount": float(it["amount"]), "pos": Vector3(it["pos"].x - 0.6, world.warehouse_center.y + 0.26, it["pos"].z)}
	# Then guns and ammunition from the armoury.
	var at := world.hq.global_position + Vector3(-2.4, 0.3, 6.6)
	for id in ["rifle", "shotgun"]:
		if gs.armory[id] > 0 and not have.has("weapon:" + id) and not gs.locker_weapons.any(func(w): return w["id"] == id) and not team().any(func(m): return m.weapon.get("id", "") == id):
			gs.armory[id] -= 1
			return {"type": "weapon:" + id, "label": Weapons.DEF[id]["name"], "amount": 1.0, "pos": at}
	for k in Weapons.ROUNDS:
		if int(gs.rounds[k]) + int(have.get("cannon:" + k, 0.0)) < int(Weapons.ROUNDS[k]["box"]) * 3:
			return {"type": "cannon:" + k, "label": "ลัง" + Weapons.ROUNDS[k]["name"], "amount": float(Weapons.ROUNDS[k]["box"]), "pos": at}
	for a in ["308", "12g"]:
		if int(gs.locker_ammo.get(a, 0)) + int(have.get("ammo:" + a, 0.0)) < int(Weapons.AMMO[a]["box"]) * 2:
			return {"type": "ammo:" + a, "label": Weapons.AMMO[a]["name"], "amount": float(Weapons.AMMO[a]["box"]) * 2.0, "pos": at}
	return {}

func site_near_cruiser(radius: float = 95.0) -> Dictionary:
	var c := cruiser.global_position
	var best := {}
	var bd := radius
	for b in world.ruins:
		var d := Vector2(b.global_position.x - c.x, b.global_position.z - c.z).length()
		if d < bd and b.loot.any(func(l): return not l["taken"]):
			bd = d
			best = {"name": b.title, "pos": b.global_position, "ruin": b}
	for st in world.abandoned_stations:
		var d := Vector2(st["center"].x - c.x, st["center"].z - c.z).length()
		if d < bd and not (st["fuel_looted"] and st["food_looted"] and st["gear_looted"]):
			bd = d
			best = {"name": st["name"], "pos": st["center"], "station": st}
	var ca := world.get_nearest_cache_near(c, bd)
	if not ca.is_empty():
		best = {"name": ca["name"], "pos": ca["pos"], "cache": ca}
	return best

func next_loot(who: CrewMember) -> Dictionary:
	var s := site_near_cruiser()
	if s.is_empty():
		return {}
	if s.has("ruin"):
		var b: Building = s["ruin"]
		for l in b.loot:
			if not l["taken"] and not l["claimed"]:
				l["claimed"] = true
				var at: Vector3 = b.global_position + l["pos"]
				at.y = b.floor_at(at + Vector3(0, 0.2, 0))
				return {"pos": at, "loot": l, "ruin": true}
		return {}
	if s.has("station"):
		var st: Dictionary = s["station"]
		for k in ["food", "fuel", "gear"]:
			if not st[k + "_looted"]:
				var p: Vector3 = st[k + "_pos"]
				return {"pos": Vector3(p.x + float(st["door_side"]) * 1.2, st["center"].y + 0.26, p.z), "take": func(): world.loot_abandoned_station_item(st, k)}
		return {}
	var cp: Vector3 = s["pos"]
	return {"pos": Vector3(cp.x, world.get_terrain_height(cp.x, cp.z), cp.z) + (who.global_position - cp).normalized() * 1.6, "take": func(): world.try_loot_cache_near(cp, 4.0)}

func wants_repair(m: CrewMember) -> bool:
	var gs := GameState
	if cruiser.turret and cruiser.turret._mark != null: # not while the gun is needed
		return false
	if gs.spare_parts <= 0 or m.stamina < 30.0 or team().any(func(o): return o.task == "repair"):
		return false
	if minf(minf(gs.engine_integrity, gs.hull_integrity), gs.tire_integrity) > (78.0 if m.order == "operate" else (68.0 if float(m.data["fix"]) > 1.2 else 50.0)):
		return false
	if m.order in ["operate", "guard"]: # the desk stays manned while somebody else has time
		for o in team():
			if o != m and o.aboard and o.order == "follow" and o._need == "" and o.task == "" and o.stamina > 30.0 and o.carrying.is_empty():
				m = o
				break
	m.task = "repair"
	m._job = {}
	m.say("repair")
	return true

func finish_repair(m: CrewMember) -> bool:
	var gs := GameState
	if gs.spare_parts <= 0:
		m.say("no_parts")
		return false
	gs.repairs_made += 1
	var add := 30.0 * float(m.data["fix"])
	var what := "ยางล้อ"
	if gs.engine_integrity <= gs.hull_integrity and gs.engine_integrity <= gs.tire_integrity:
		gs.use_stock({"spare_parts": 1, "engine": add})
		what = "เครื่องยนต์"
	elif gs.hull_integrity <= gs.tire_integrity:
		gs.use_stock({"spare_parts": 1, "hull": add})
		what = "ตัวถัง"
	else:
		gs.use_stock({"spare_parts": 1, "tires": add})
	gs.notify("%s ซ่อม%sแล้ว (+%.0f%%)" % [m.data["name"], what, add], "good")
	return true

func finish_cooking(m: CrewMember) -> void:
	var gs := GameState
	for who in team() + [null]:
		if gs.food <= 0:
			break
		if who == null:
			if gs.player_mode != gs.PlayerMode.ON_FOOT_OUTSIDE and gs.crew_hunger < 85.0:
				gs.use_stock({"food": 1})
				gs.crew_hunger = minf(100.0, gs.crew_hunger + 48.0)
				gs.crew_stamina = minf(100.0, gs.crew_stamina + 20.0)
				gs.crew_warmth = minf(100.0, gs.crew_warmth + 20.0)
				gs.notify("%s ทำอาหารร้อนให้คุณแล้ว (+48%% ความอิ่ม)" % m.data["name"], "good")
		elif who.aboard and who.hunger < 75.0:
			gs.use_stock({"food": 1})
			who.hunger = minf(100.0, who.hunger + 50.0)
			who.warmth = minf(100.0, who.warmth + 15.0)
	AudioManager.play_sfx("eat")
	m.say("cooked")

func driver_tired(m: CrewMember) -> void:
	cruiser.stop_autopilot()
	m.stop_driving()
	for o in team():
		if o != m and o.aboard and o.stamina > 45.0 and o._need == "":
			o.order = "drive"
			o.say("drive")
			return
	GameState.notify("ไม่มีคนขับแล้ว รถจอดอยู่ ไปขับต่อหรือรอเพื่อนตื่นก่อน", "warn")

# ------------------------------------------------------------------ danger
func threat_for(m: CrewMember) -> Creature:
	var best: Creature = null
	var bd := 42.0
	var escort := m.order == "follow" and m.recruited and not m.aboard and GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and m.global_position.distance_to(player.global_position) < 18.0
	for c in wildlife.alive():
		var d := c.global_position.distance_to(m.global_position)
		if escort: # what comes near the player is theirs to stop
			d = minf(d, c.global_position.distance_to(player.global_position) + 3.0)
		if d >= bd or absf(c.global_position.y - m.global_position.y) > 2.6:
			continue
		var angry := c.state in ["hunt", "raid"]
		if not angry and not (c.info["mutant"] and d < 15.0) and not (c.kind == "polar_bear" and c.state == "warn" and d < 16.0):
			continue
		if (d > 7.0 or not angry) and world.trace(m.global_position + Vector3(0, 1.4, 0), c.centre()) < 0.94:
			continue
		best = c
		bd = d
	return best

func on_creature_killed(_c: Creature, by: Node) -> void:
	if by is CrewMember:
		if may_say(by, "kill", 6.0): by.say("kill")
	elif by is PlayerController:
		for m in members:
			if m.recruited and m.alive and not m.puppet and not m.aboard and (_c.target == m or _c.global_position.distance_to(m.global_position) < 6.0):
				CrewBrain.feel(m, "saved", _c.info["name"])
				if may_say(m, "thanks_save", 20.0):
					m.say("thanks_save")
					return
		_anyone("kill_you", 6.0)

func on_death(m: CrewMember) -> void:
	GameState.crew_lost += 1
	GameState.notify("%s เสียชีวิตแล้ว" % m.data["name"], "danger")
	for o in team():
		CrewBrain.feel(o, "death", str(m.data["name"]))
		_banter.append([3.5, o, CrewData.LINES["mourn"][randi() % 2].replace("{name}", m.data["name"])])

# ------------------------------------------------------------------ talk
func may_say(m: CrewMember, key: String, gap: float) -> bool:
	var k := str(m.data["id"]) + key
	var now := GameState.expedition_elapsed_sec
	if now - float(_said.get(k, -999.0)) < gap:
		return false
	_said[k] = now
	return true

func _with_player(m: CrewMember) -> bool:
	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
		return not m.aboard and m.global_position.distance_to(player.global_position) < 18.0
	return m.aboard

func _anyone(key: String, gap: float, extra: Dictionary = {}) -> bool:
	var now := GameState.expedition_elapsed_sec
	if now - float(_said.get(key, -999.0)) < gap:
		return false
	var t := team().filter(func(m): return m._need != "sleep")
	if t.is_empty():
		return false
	var near := t.filter(_with_player)
	_said[key] = now
	(near if not near.is_empty() else t).pick_random().say(key, extra)
	return true

func on_speech(m: CrewMember, txt: String) -> void:
	var radio := m.recruited and not _with_player(m)
	GameState.chat_line.emit(str(m.data["name"]) + (" (วิทยุ)" if radio else ""), txt, m.data["female"])
	if voice_on and GameState.is_web:
		JavaScriptBridge.eval("window.speakThai && window.speakThai(%s,%f,%s)" % [JSON.stringify(txt), float(m.data["pitch"]), "true" if m.data["female"] else "false"])

func _dir_word(p: Vector3) -> String:
	var h := cruiser.heading_rad if GameState.player_mode == GameState.PlayerMode.DRIVING else player.yaw
	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER:
		h += cruiser.heading_rad
	var d := p - (cruiser.global_position if GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE else player.global_position)
	var f := Vector3(-sin(h), 0, -cos(h))
	var r := Vector3(cos(h), 0, -sin(h))
	if absf(d.dot(r)) > absf(d.dot(f)):
		return "ขวา" if d.dot(r) > 0.0 else "ซ้าย"
	return "ด้านหน้า" if d.dot(f) > 0.0 else "ด้านหลัง"

func _notice() -> void:
	var gs := GameState
	var out := gs.player_mode == gs.PlayerMode.ON_FOOT_OUTSIDE
	var here := player.global_position if out else cruiser.global_position
	# Animals first
	for c in wildlife.alive():
		var d := c.global_position.distance_to(here)
		if c.state == "raid" and c.global_position.distance_to(cruiser.global_position) < 40.0:
			var g := guards()
			if not g.is_empty() and may_say(g[0], "raid", 25.0):
				g[0].say("raid")
			continue
		if d > 46.0 or (_seen_kinds.has(c) and gs.expedition_elapsed_sec - _seen_kinds[c] < 40.0):
			continue
		var seen := team().any(func(m): return _with_player(m) and (d < 9.0 or world.trace(m.global_position + Vector3(0, 1.5, 0), c.centre()) > 0.9))
		if seen and _anyone("mutant" if c.info["mutant"] else ("bear" if c.kind == "polar_bear" else "mammoth"), 7.0, {"dir": _dir_word(c.global_position)}):
			_seen_kinds[c] = gs.expedition_elapsed_sec
			return
	if absf(gs.current_speed_kmh) > 6.0:
		for m in team():
			if not m.aboard and m.global_position.distance_to(cruiser.global_position) > 14.0 and may_say(m, "left", 9.0):
				m.order = "follow"
				m.say("left")
				CrewBrain.feel(m, "left")
				gs.notify("%s ยังไม่ได้ขึ้นรถ!" % m.data["name"], "warn")
		for cr in world.crevasses:
			var ahead := cruiser.global_position.z - float(cr["z"])
			if ahead > 25.0 and ahead < 120.0 and absf(cruiser.global_position.x - float(cr["bridge_x"])) > float(cr["bridge_hw"]) * 0.6:
				_anyone("crevasse", 14.0, {"side": "ขวา" if float(cr["bridge_x"]) > cruiser.global_position.x else "ซ้าย"})
				return
	# Wounded player and a doctor nearby
	if gs.crew_health < 45.0 and gs.medkits > 0 and _medic_in <= 0.0:
		for m in team():
			if m.data["medic"] and _with_player(m) and m._target == null:
				_medic_in = 40.0
				gs.use_stock({"medkits": 1})
				var up := 50.0 * float(m.data["heal"])
				gs.crew_health = minf(100.0, gs.crew_health + up)
				m.say("medic_you")
				gs.notify("%s ทำแผลให้คุณ (+%.0f%% เลือด, ใช้ยา 1 กล่อง)" % [m.data["name"], up], "good")
				return
	if gs.medkits > 0 and _medic_in <= 0.0:
		for m in team():
			for o in team():
				if m.data["medic"] and m != o and m.aboard and o.aboard and o.health < 60.0:
					_medic_in = 40.0
					gs.use_stock({"medkits": 1})
					o.health = minf(100.0, o.health + 50.0 * float(m.data["heal"]))
					m.say("patch_mate", {"name": o.data["name"]})
					return
	if gs.crew_warmth < 38.0 and _anyone("you_cold", 45.0): return
	if gs.crew_stamina < 28.0 and _anyone("you_tired", 60.0): return
	if gs.crew_hunger < 32.0 and gs.food > 0 and _anyone("you_hungry", 80.0): return
	var rising := gs.storm_intensity > _last_storm + 0.001
	_last_storm = gs.storm_intensity
	if rising and gs.storm_intensity > 0.3 and _anyone("storm", 120.0): return
	if gs.cabin_temp < 6.0 and gs.heater_level < 3 and gs.fuel > 15.0 and not gs.cruiser_door_open and team().any(func(m): return m.aboard and m.warmth < 70.0):
		if _anyone("heater", 40.0):
			gs.cycle_heater()
			return
	if gs.fuel < 40.0 and _anyone("fuel_low", 90.0): return
	if gs.engine_integrity < 45.0 and _anyone("engine_low", 90.0): return
	if gs.hull_integrity < 42.0 and _anyone("hull_low", 90.0): return
	var night := gs.is_night_time()
	if night and not _was_night and not gs.headlights_on: _anyone("night", 200.0)
	if night and gs.aurora_intensity > 0.6 and gs.storm_intensity < 0.1 and randf() < 0.02: _anyone("aurora", 400.0)
	_was_night = night
	if out:
		var b := world.building_at(player.global_position)
		if b and b != world.hq and b.covers(player.global_position):
			var low := player.global_position.y - b.global_position.y < 1.5
			var key := b.name + ("c" if low else "u")
			if not _site_said.has(key):
				if team().any(func(m): return _with_player(m)):
					_site_said[key] = true
					_anyone("cellar" if low else "ruin_in", 5.0)
	else:
		var s := site_near_cruiser(115.0)
		if not s.is_empty() and not _site_said.has(s["name"]) and away_from_base():
			_site_said[s["name"]] = true
			_anyone("site", 5.0, {"site": s["name"], "side": "ขวา" if (s["pos"] - cruiser.global_position).dot(cruiser.visual_root.global_basis.x) > 0.0 else "ซ้าย"})

func _small_talk() -> void:
	var t := team().filter(func(m): return _with_player(m) and m._need != "sleep" and m._target == null)
	if t.is_empty() or GameState.active_avalanche:
		return
	var a: CrewMember = t.pick_random()
	if t.size() > 1 and randf() < 0.6:
		var line: String = CrewData.LINES["banter"].pick_random()
		a.speak(line.get_slice("|", 0))
		_banter.append([4.2, t[1] if a == t[0] else t[0], line.get_slice("|", 1)])
	else:
		a.speak(a.data["chat"].pick_random())

# ------------------------------------------------------------------ conversations and orders
func nearest_to_talk() -> CrewMember:
	var best: CrewMember = null
	var bd := 2.4
	var inside := GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER
	for m in members:
		if not m.alive or not m.visible or m.aboard != inside or m._need == "sleep":
			continue
		var d := m.global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = m
	return best

func _hold(m: CrewMember, secs: float) -> void:
	if m.puppet:
		NetworkManager.tell({"e": "hold", "n": members.find(m), "s": secs})
		return
	m.busy_with = ""
	m.busy_until = GameState.expedition_elapsed_sec + secs

func talk_to(m: CrewMember) -> void:
	if not m.recruited and m.hideout.x == INF and not m.puppet:
		m.leave_spot()
		m._stand_up()
	_hold(m, 600.0)
	var hi := CrewBrain.greeting(m)
	m.speak(hi)
	_talk_menu(m, CrewData.fill(hi, m.data["female"]))

func _talk_menu(m: CrewMember, txt: String) -> void:
	if m.hideout.x != INF:
		_rescue_menu(m, txt)
		return
	var opt: Array = [["คุยเล่น", func(): _chat(m)]]
	if GameState.is_web:
		opt.append(["พิมพ์คุยเอง", func(): _type_to(m)])
	if m.recruited and m.puppet:
		pass # takes orders from the friend who invited them
	elif m.recruited:
		opt.append(["สั่งงาน", func(): order_menu(m)])
		opt.append(["ตอนนี้ควรทำอะไรดี?", func(): _answer(m, CrewBrain.advice(m))])
		if away_from_base():
			opt.append(["ข้างหน้ามีอะไรบ้าง?", func(): _answer(m, CrewBrain.about_ahead(m))])
		opt.append(["ไหวไหม? เป็นยังไงบ้าง", func(): _how_are_you(m)])
		if GameState.medkits > 0 and m.health < 85.0:
			opt.append(["ให้ยา (เหลือ %d)" % GameState.medkits, func(): _give(m, "med")])
	else:
		opt.append(["ชวนร่วมทีมไปสำรวจ", func(): _invite(m)])
		opt.append(["ถนัดอะไรบ้าง?", func(): _answer(m, m.data["skill"] + "\n" + CrewData.skill_line(m.data))])
	opt.append(["ลาก่อน", func(): _bye(m)])
	GameState.panel_requested.emit(m.title(), txt, opt)

func _answer(m: CrewMember, txt: String) -> void:
	m.speak(txt)
	_talk_menu(m, CrewData.fill(txt, m.data["female"]))

func _type_to(m: CrewMember) -> void:
	var t = JavaScriptBridge.eval("window.prompt(%s,'')" % JSON.stringify("พูดกับ " + str(m.data["name"])))
	if t == null or str(t).strip_edges() == "":
		_talk_menu(m, "...")
		return
	_answer(m, CrewBrain.reply(m, str(t)))

func _rescue_menu(m: CrewMember, txt: String) -> void:
	var gs := GameState
	var opt: Array = []
	if gs.medkits > 0:
		opt.append(["ทำแผลให้ (ใช้ยา 1 จาก %d)" % gs.medkits, func():
			gs.use_stock({"medkits": 1})
			_rescue(m, 90.0, 30.0)])
	if gs.food > 0:
		opt.append(["ให้อาหารร้อน (ใช้อาหาร 1 จาก %d)" % gs.food, func():
			gs.use_stock({"food": 1})
			_rescue(m, 70.0, 22.0)])
	opt.append(["ลุกไหวไหม ไปขึ้นรถกัน", func(): _rescue(m, 45.0, 10.0)])
	opt.append(["เกิดอะไรขึ้นที่นี่?", func(): _chat(m)])
	opt.append(["รอตรงนี้ก่อนนะ", func(): _hold(m, 0.5)])
	gs.panel_requested.emit(m.title(), txt, opt)

func _rescue(m: CrewMember, health: float, trust: float) -> void:
	m.hideout = Vector3(INF, 0, 0)
	m.health = health
	m.trust = 40.0 + trust
	CrewBrain.feel(m, "rescued")
	m.speak(m.data["yes"])
	AudioManager.play_sfx("victory", -12.0)
	m.passenger = full() # one more than the team has seats for
	m.recruited = true
	m.order = "follow"
	m.task = ""
	GameState.notify("%s มาด้วยแล้ว พาไปที่รถให้ได้! %s" % [m.data["name"], "เดินตามคุณกลับรถ แล้วจะรอในรถ"], "good")
	_hold(m, 1.5)

func on_mission_done(ms: Dictionary) -> void:
	for m in team():
		CrewBrain.feel(m, "mission", str(ms["title"]))
	_anyone("mission_done", 5.0)

func _chat(m: CrewMember) -> void:
	if may_say(m, "chat_trust", 50.0):
		CrewBrain.feel(m, "chat")
	var k: int = m.get_meta("chat", randi() % m.data["chat"].size())
	m.set_meta("chat", (k + 1) % m.data["chat"].size())
	_answer(m, m.data["chat"][k % m.data["chat"].size()])

func _bye(m: CrewMember) -> void:
	m.say("goodbye")
	_hold(m, 1.6)

func _how_are_you(m: CrewMember) -> void:
	var bits: Array[String] = []
	if m.health < 60.0: bits.append("เจ็บอยู่")
	if m.warmth < 50.0: bits.append("หนาวมาก")
	if m.hunger < 45.0: bits.append("หิวแล้ว")
	if m.stamina < 45.0: bits.append("ง่วงสุด ๆ")
	var t := "ยังสบายดี{p} ไปต่อได้" if bits.is_empty() else "ตอนนี้" + " ".join(bits) + "{p}"
	t += " {i}%s" % CrewBrain.bond(m)
	_answer(m, t + " (เลือด %.0f อุ่น %.0f อิ่ม %.0f แรง %.0f)" % [m.health, m.warmth, m.hunger, m.stamina])

func _give(m: CrewMember, _what: String) -> void:
	GameState.use_stock({"medkits": 1})
	m.health = minf(100.0, m.health + 50.0)
	CrewBrain.feel(m, "healed")
	_answer(m, CrewData.LINES["thanks"][0])

func _invite(m: CrewMember) -> void:
	if full():
		_answer(m, "รถไปได้คันละ %d คน ตอนนี้ครบแล้วนี่{q}" % SharedWorld.CAPACITY if NetworkManager.is_multiplayer else CrewData.LINES["refuse_full"][0])
		return
	var need: Array = m.data["need"]
	if not need.is_empty() and m.trust < 55.0: # friends come without conditions
		var have := 0.0
		match need[0]:
			"guns": have = GameState.locker_weapons.size() + GameState.guns_carried()
			_: have = float(GameState.get(need[0]))
		if have < float(need[1]):
			_answer(m, need[2])
			return
	m.speak(m.data["yes"])
	recruit(m)
	_hold(m, 2.5)

func recruit(m: CrewMember) -> void:
	if m.puppet:
		m.take_over()
	m.leave_spot()
	m.recruited = true
	NetworkManager.tell({"e": "take", "n": members.find(m)})
	m.order = "follow"
	m.escort = CrewMember.STAYS
	m.task = ""
	_own_choice.erase(m)
	AudioManager.play_sfx("victory", -12.0)
	GameState.notify("%s เข้าร่วมทีมแล้ว! (%d/%d คน)" % [m.data["name"], SharedWorld.I.headcount(), SharedWorld.CAPACITY], "good")
	if int(m.data["levels"][CrewData.FIX]) >= 4:
		GameState.notify("%s ซ่อมรถเก่ง เหมาะกับห้องควบคุมรถ" % m.data["name"], "info")

func dismiss(m: CrewMember) -> void:
	m.say("dismiss")
	m._stow_gun()
	m.recruited = false
	NetworkManager.tell({"e": "drop", "n": members.find(m)})
	m.order = "follow"
	m._need = ""
	m._job = {}
	m.drop_load()

func give_order(m: CrewMember, o: String, words: String = "") -> void:
	_hold(m, 0.8)
	if o == "follow":
		_own_choice.erase(m)
	else:
		if o in ["guard", "dine", "operate"]:
			m.escort = CrewMember.STAYS
		_own_choice[m] = true
	if m._spot.has("by"):
		m.leave_spot()
	if m.order == "drive":
		cruiser.stop_autopilot()
		m.stop_driving()
	if not m.carrying.is_empty() and o != "load" and o != "scavenge":
		m.drop_load_here()
	m._job = {}
	m.task = ""
	if o == "operate":
		_relieve(m)
	if o == "repair" or o == "cook":
		if not m.order in ["guard", "operate"]: # whoever looks after the truck goes on doing so afterwards
			m.order = "follow"
		if o == "repair":
			if minf(minf(GameState.engine_integrity, GameState.hull_integrity), GameState.tire_integrity) > 97.0:
				m.say("fine")
				return
			if GameState.spare_parts <= 0:
				m.say("no_parts")
				return
		m.task = o
	elif o == "rest":
		if not m.order in ["guard", "operate"]:
			m.order = "follow"
		m._need = "sleep"
		m._timer = INF
		m.say("sleepy")
		return
	else:
		m.order = o
		if o == "scavenge":
			found_something = false
	if words != "-": # "-": the answer is given elsewhere
		m.say(words if words != "" else o)

## One chair, one operator: whoever had it gets up, and a sleeper is woken.
func _relieve(m: CrewMember) -> void:
	for o in team():
		if o != m and o.order in ["operate", "guard"]:
			o.order = "follow"
			o._stand_up()
			_own_choice[o] = true
	if m._need == "sleep" and m.stamina > 25.0:
		m._need = ""
		if m.aboard and m._model.rotation.x != 0.0:
			m._stand_up()
			m.lp = cruiser.plan["beside_bed"]
			m.position = m.lp
			m._path.clear()
	var friend := NetworkManager.friend_near(cruiser.plan["console"])
	if GameState.at_desk or friend != "":
		GameState.notify("%sนั่งแผงควบคุมอยู่ พอลุกแล้ว %s จะเข้าไปนั่งแทน" % ["คุณ" if GameState.at_desk else friend + " ", m.data["name"]], "info")

func desk_words() -> String:
	return "ดูเรดาร์ วิทยุ ยิงปืนรถ" if cruiser.kind == "rover" else "ดูกล้อง วิทยุ ยิงปืนรถ"

func order_menu(m: CrewMember) -> void:
	_hold(m, 1.0)
	var gs := GameState
	var inside := gs.player_mode != gs.PlayerMode.ON_FOOT_OUTSIDE
	var opt: Array = []
	var beside: bool = not m.aboard and m.global_position.distance_to(player.global_position) < 12.0
	var on_duty: bool = m.order in ["operate", "guard"]
	if on_duty:
		opt.append(["ปืนรถ: %s" % ("ให้หยุดยิงเอง" if cruiser.turret.auto_on else "ให้ยิงคุ้มกันเอง"), func():
			cruiser.turret.auto_on = not cruiser.turret.auto_on
			m.speak("ได้{p} เห็นตัวไหนเข้ามาจะยิงทันที" if cruiser.turret.auto_on else "ได้{p} จะไม่ยิงจนกว่าจะสั่ง")])
		opt.append(["ลุกจากแผงควบคุม มาพัก", func():
			give_order(m, "follow", "stay_in")
			_own_choice[m] = true])
	else:
		opt.append([("ไปนั่งแผงควบคุม" if m.aboard else "ขึ้นรถไปนั่งแผงควบคุม") + " (%s)" % desk_words(), func(): give_order(m, "operate")])
	if inside or beside:
		opt.append(["ไปกับฉัน คอยคุ้มกัน" + (" (ตอนนี้)" if m.escort == CrewMember.ALWAYS else ""), func(): take_along(m)])
	else:
		opt.append(["วิทยุเรียกมาหาฉัน", func(): call_over(m)])
	if inside and m.escort == CrewMember.ALWAYS:
		opt.append(["ไม่ต้องลงไป รอในรถ", func():
			m.escort = CrewMember.STAYS
			give_order(m, "follow", "stay_in")])
	elif not inside and not m.aboard:
		opt.append(["กลับไปรอในรถ", func(): send_back(m)])
	if not inside:
		if not m.aboard:
			opt.append(["รอตรงนี้", func(): give_order(m, "wait")])
	else:
		var lv: Array = m.data["levels"]
		opt.append(["ขับรถให้หน่อย (ฝีมือ %d/5)" % lv[CrewData.DRIVE], func(): _drive_menu(m)])
		opt.append(["ซ่อมรถ (อะไหล่ %d)" % gs.spare_parts, func(): give_order(m, "repair")])
		opt.append(["ทำอาหารให้ทุกคน (อาหาร %d)" % gs.food, func(): give_order(m, "cook")])
		opt.append(["ไปนอนพัก", func(): give_order(m, "rest")])
		if m.aboard and (m.armored or gs.suits_free() > 0):
			opt.append(["ถอดชุดเกราะไปชาร์จ (แบต %d%%)" % int(m.suit_power) if m.armored else "ใส่ชุดเกราะ (ว่าง %d ชุด)" % gs.suits_free(), func(): suit_up(m, not m.armored)])
	if not inside and m.aboard and on_duty:
		opt.push_front(["วิทยุถาม: รอบตัวฉันมีอะไรบ้าง", func(): Radio.ask_radar(self, m)])
	opt.append(["ไปนั่งรอที่โต๊ะกินข้าว", func(): give_order(m, "dine")])
	if inside and m.order == "dine":
		opt.push_front(["ลุกมาได้แล้ว", func(): give_order(m, "follow")])
	if not away_from_base():
		opt.append(["ขนเสบียงและปืนขึ้นรถ", func(): give_order(m, "load")])
		if world.hq.near(m.global_position, 40.0) and not m.aboard:
			opt.append(["แยกกันตรงนี้ (ออกจากทีม)", func(): dismiss(m)])
	else:
		var s := site_near_cruiser()
		if not s.is_empty():
			opt.append(["ไปขนเสบียงจาก " + str(s["name"]), func(): give_order(m, "scavenge")])
	opt.append(["ไม่มีอะไร", func(): pass])
	gs.panel_requested.emit("สั่งงาน " + str(m.data["name"]), _status(m) + "\n" + CrewData.skill_line(m.data), opt)

func count_suits() -> void:
	# Worn by companions, and by the other players (the third part of what they send as their pose).
	var n := members.filter(func(m): return m.armored).size()
	for p in NetworkManager.remote_players:
		var bits := str(p.get("anim", "")).split("|")
		if bits.size() > 2 and bits[2] != "0":
			n += 1
	if n != GameState.armor_others:
		GameState.armor_others = n
		GameState.armor_changed.emit()

func suit_up(m: CrewMember, on: bool) -> void:
	if on and GameState.suits_free() <= 0:
		GameState.notify("ชุดเกราะมีคนใส่ครบ 3 ชุดแล้ว", "warn")
		return
	m.set_armor(on)
	count_suits()
	AudioManager.play_sfx("armor_on" if on else "armor_off")
	m.speak("ใส่แล้ว{p} อุ่นดีจัง วิ่งไวขึ้นแถมไม่ค่อยเหนื่อย" if on else "ถอดแล้ว{p} ค่อยเบาตัวหน่อย")

## At the rack: everybody aboard can be dressed from here.
func armor_menu(player: PlayerController) -> void:
	var gs := GameState
	var aboard := team().filter(func(m): return m.aboard)
	var opt: Array = [["ถอดชุดของฉัน" if gs.armor == 1 else "ใส่ชุดเกราะ", player.toggle_armor]]
	for m in aboard:
		opt.append([("ให้ %s ถอดชุด" if m.armored else "ให้ %s ใส่ชุด") % m.data["name"], func(): suit_up(m, not m.armored)])
	if not aboard.is_empty():
		var all: bool = gs.armor == 1 and aboard.all(func(m): return m.armored)
		opt.append(["ทุกคนถอดชุด" if all else "ทุกคนใส่ชุด", func():
			if (gs.armor == 1) == all:
				player.toggle_armor()
			for m in aboard:
				if m.armored == all:
					suit_up(m, not all)])
	opt.append(["ปิด", func(): pass])
	gs.panel_requested.emit("ราวชุดเกราะ (ว่าง %d/%d ชุด)" % [gs.suits_free(), Armor.COUNT], gs.rack_text() + "\nไม่หนาว วิ่งไวขึ้น ทนการโจมตีกว่าเท่าตัว เหนื่อยและหิวช้าลงครึ่งหนึ่ง\nใช้แบต: ถอดแขวนไว้ที่ราวจะชาร์จเอง ถ้าแบตหมดจะเหมือนไม่ได้ใส่", opt)

func next_stop() -> Dictionary:
	# The next place ahead on the road where something is left to find.
	var best := {}
	var bz := -INF
	var z := cruiser.global_position.z - 22.0
	for s in GameState.radar_stations:
		var p: Vector3 = s["pos"]
		if not s["looted"] and p.z < z and p.z > bz:
			bz = p.z
			best = s
	return best

func _drive_menu(m: CrewMember) -> void:
	var opt: Array = []
	var s := next_stop()
	if not s.is_empty():
		opt.append(["ไปจุดแวะถัดไป: %s (%.0f ม.)" % [s["name"], cruiser.global_position.z - float(s["pos"].z)], func(): _drive_to(m, float(s["pos"].z), s["name"])])
	opt.append(["ขับยาวไป Station Omega", func(): _drive_to(m, -INF, "Station Omega")])
	if cruiser.auto_driver:
		opt.append(["จอดรถก่อน", func(): stop_drive(m)])
	opt.append(["ยังไม่ต้อง", func(): pass])
	GameState.panel_requested.emit("ให้ %s ขับรถ" % m.data["name"], "ระหว่างนี้คุณเดินในรถ กินข้าว หรือนอนพักได้", opt)

func _drive_to(m: CrewMember, z: float, where: String) -> void:
	if GameState.player_mode == GameState.PlayerMode.DRIVING:
		GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_IN_CRUISER)
	for o in team():
		if o != m and o.order == "drive":
			o.stop_driving()
	cruiser.auto_stop_z = z
	cruiser.auto_where = where
	give_order(m, "drive")

func stop_drive(m: CrewMember) -> void:
	cruiser.stop_autopilot()
	for o in team():
		if o.order == "drive":
			o.stop_driving()
	m.say("drive_stop")

func _status(m: CrewMember) -> String:
	return "%s • เลือด %.0f  อุ่น %.0f  อิ่ม %.0f  แรง %.0f" % [m.activity(), m.health, m.warmth, m.hunger, m.stamina]

func team_menu() -> void:
	var t := team()
	if t.is_empty():
		GameState.notify("ยังไม่มีเพื่อนร่วมทีม เดินไปคุยและชวนคนในตึกศูนย์วิจัยได้ (รถไปได้ %d คน ตอนนี้มี %d คน)" % [SharedWorld.CAPACITY, SharedWorld.I.headcount()], "info")
		return
	var opt: Array = []
	var txt: Array[String] = []
	for m in t:
		txt.append("%s (%s): %s" % [m.data["name"], CrewData.best_at(m.data), _status(m)])
		opt.append(["สั่งงาน " + str(m.data["name"]), func(): order_menu(m)])
	if not t.any(func(m): return m.order in ["operate", "guard"]):
		for m in t:
			opt.append(["ให้ %s ไปนั่งแผงควบคุมรถ" % m.data["name"], func(): give_order(m, "operate")])
	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
		for m in t:
			if m.order != "follow" or m.aboard or m.global_position.distance_to(player.global_position) > 20.0:
				opt.append(["วิทยุเรียก %s มาหา" % m.data["name"], func(): call_over(m)])
			else:
				opt.append(["ให้ %s กลับไปรอในรถ" % m.data["name"], func(): send_back(m)])
		if t.size() > 1:
			opt.append(["เรียกทุกคนมาหา", func():
				for m in t: call_over(m)])
	if GameState.is_web:
		opt.append(["เสียงพูดของเพื่อน: " + ("เปิด" if voice_on else "ปิด"), func():
			voice_on = not voice_on
			team_menu()])
	opt.append(["ทุกคนไปนั่งรอที่โต๊ะกินข้าว", func():
		for m in t: give_order(m, "dine")])
	opt.append(["ปิด", func(): pass])
	GameState.panel_requested.emit("ทีมของคุณ (%d/%d คน)" % [SharedWorld.I.headcount(), SharedWorld.CAPACITY], "\n".join(txt), opt)
