class_name SaveGame
extends RefCounted
## One saved journey per account, written by itself while playing alone. It holds the truck, what is in it, the team
## and how far the story has come; after loading everybody is on board where the truck stood.
## Playing together needs none: the shared room and the friends in it remember.

const VERSION := 1
const PATH := "user://journey.json"
const PLAIN := ["fuel", "reserve_fuel", "food", "spare_parts", "spare_tires", "medkits", "flares", "hull_integrity", "engine_integrity", "tire_integrity",
	"crew_health", "crew_warmth", "crew_hunger", "crew_stamina", "ammo_carried", "locker_ammo", "armory", "rounds", "rack_power", "time_of_day",
	"distance_traveled", "expedition_elapsed_sec", "storms_survived", "avalanches_dodged", "caches_scavenged", "repairs_made", "creatures_killed", "crew_lost"]

static func _key() -> String:
	return "snowcruiser_journey_" + (NetworkManager.user_phone if NetworkManager.user_phone != "" else "guest")

static func write(main: Node) -> void:
	var gs := GameState
	if NetworkManager.is_multiplayer or gs.phase != gs.Phase.PLAYING or gs.down_for > 0.0 or gs.crew_health < 8.0 or not main.all_ready:
		return
	var c: SnowCruiser = main.cruiser
	var d := {"v": VERSION, "truck": gs.vehicle, "at": [c.global_position.x, c.global_position.z, c.heading_rad], "when": int(Time.get_unix_time_from_system()), "story": main.missions.snapshot(), "left": maxf(0.0, c.global_position.z - gs.DESTINATION_Z)}
	for k in PLAIN:
		d[k] = gs.get(k)
	d["loadout"] = gs.loadout
	d["locker"] = gs.locker_weapons
	# whatever is in the arms goes back into the truck with everybody
	d["carried"] = gs.carried.map(func(i): return [i["type"], i["amount"]])
	var team: Array = []
	for m in main.crew.members:
		if m.recruited and m.alive:
			team.append([m.data["id"], m.health, m.hunger, m.stamina, m.weapon, m.trust])
	d["team"] = team
	var taken: Array = []
	for b in main.world.buildings:
		for l in b.loot:
			if l["taken"]:
				taken.append(l["id"])
	for st in main.world.abandoned_stations:
		for k in ["fuel", "food", "gear"]:
			if st[k + "_looted"]:
				taken.append(st["id"] + ":" + k)
	for i in range(main.world.caches.size()):
		if main.world.caches[i]["looted"]:
			taken.append("cache:%d" % i)
	d["taken"] = taken
	var txt := JSON.stringify(d)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try{localStorage.setItem('%s',%s)}catch(e){}" % [_key(), JSON.stringify(txt)])
	else:
		var all := _file()
		all[_key()] = txt
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(all))

static func _file() -> Dictionary:
	if FileAccess.file_exists(PATH):
		var p = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if p is Dictionary:
			return p
	return {}

static func read() -> Dictionary:
	var txt := ""
	if OS.has_feature("web"):
		var r = JavaScriptBridge.eval("(function(){try{return localStorage.getItem('%s')||''}catch(e){return ''}})()" % _key())
		txt = str(r) if r != null else ""
	else:
		txt = str(_file().get(_key(), ""))
	if txt == "":
		return {}
	var d = JSON.parse_string(txt)
	if not d is Dictionary or int(d.get("v", 0)) != VERSION or not d.has("story"):
		return {}
	return _whole(d)

static func clear() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try{localStorage.removeItem('%s')}catch(e){}" % _key())
	else:
		var all := _file()
		all.erase(_key())
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(all))

## JSON knows no whole numbers; magazines and crates do.
static func _whole(v: Variant) -> Variant:
	if v is float and v == floorf(v) and absf(v) < 1.0e15:
		return int(v)
	if v is Array:
		return v.map(func(x): return _whole(x))
	if v is Dictionary:
		var o := {}
		for k in v:
			o[k] = _whole(v[k])
		return o
	return v

static func words(d: Dictionary) -> String:
	return "เล่นต่อ  •  อีก %d ม. ถึง Omega  •  หัวใจน้ำแข็ง %d/3" % [int(d.get("left", 2400)), (d["story"].get("flags", []) as Array).filter(func(f): return f in Depths.HEART.values()).size()]

## Called right after a new expedition has begun, to turn it into the saved one.
static func apply(d: Dictionary, main: Node) -> void:
	var gs := GameState
	for k in PLAIN:
		if d.has(k):
			gs.set(k, d[k])
	gs.crew_health = maxf(gs.crew_health, 70.0)
	gs.crew_warmth = maxf(gs.crew_warmth, 70.0)
	gs.crew_hunger = maxf(gs.crew_hunger, 45.0)
	gs.crew_stamina = maxf(gs.crew_stamina, 60.0)
	gs.hull_integrity = maxf(gs.hull_integrity, 25.0)
	gs.fuel = maxf(gs.fuel, 15.0)
	gs.loadout.assign(d.get("loadout", []))
	if gs.loadout.is_empty():
		gs.loadout.append({"id": "knife", "mag": 1})
	gs.locker_weapons.assign(d.get("locker", []))
	while gs.rack_power.size() < Armor.COUNT:
		gs.rack_power.append(60.0)
	for i in d.get("carried", []):
		gs.store_supply(str(i[0]), float(i[1]))
	var w: AntarcticWorld = main.world
	var taken: Array = d.get("taken", [])
	for b in w.buildings:
		for l in b.loot:
			if l["id"] in taken:
				l["taken"] = true
				l["node"].visible = false
	for st in w.abandoned_stations:
		for k in ["fuel", "food", "gear"]:
			if st["id"] + ":" + k in taken:
				st[k + "_looted"] = true
				st[k + "_node"].visible = false
	for i in range(w.caches.size()):
		if "cache:%d" % i in taken:
			w.caches[i]["looted"] = true
			w.caches[i]["light"].visible = false
			w.caches[i]["bulb"].visible = false
	var c: SnowCruiser = main.cruiser
	var at: Array = d["at"]
	c.global_position = Vector3(at[0], w.get_terrain_height(at[0], at[1]), at[1])
	c.heading_rad = float(at[2])
	c._snap_to_terrain(1.0)
	gs.vehicle_pos = c.global_position
	gs.distance_remaining = maxf(0.0, c.global_position.z - gs.DESTINATION_Z)
	for t in d.get("team", []):
		for m in main.crew.members:
			if m.data["id"] == t[0]:
				m.come_aboard(t)
	main.missions.restore(d["story"], false)
	gs.set_player_mode(gs.PlayerMode.ON_FOOT_IN_CRUISER)
	main.player.cruiser_local_pos = c.plan["beside_bed"]
	main.player.yaw = 0.0
	w._sync_radar_static_data()
	gs.woke_up.emit("ตื่นนอนบนรถสำรวจ")
	gs.notify("เล่นต่อจากที่บันทึกไว้ เกมบันทึกให้เองตลอดทาง", "good")
