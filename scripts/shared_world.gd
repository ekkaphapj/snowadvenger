class_name SharedWorld
extends Node
## Everybody in the shared room meets the same animals and the same companions.
##
## Animals: the player who has been in the room longest (the "lead") runs them; the others are told where
## they are and show them. Companions: whoever invited them runs them, the staff at the centre are run by the
## lead among those inside it. Everything travels as "w" messages, which the server only passes on:
##   {ts, c: [animals], n: [people]}   several times a second
##   {e: "...", ...}                   something that happened, see _event()
## With an older server nothing arrives, and every game runs its own animals as before.

const EVERY := 0.12
const CAPACITY := 3 # people one truck takes along

static var I: SharedWorld

signal shot_seen(from: String, weapon: String)

var main: Node
var wildlife: Wildlife
var crew: CrewManager
var player: PlayerController
var following: bool = false     # somebody else runs the animals
var _news_at: int = -100000
var _send_in: float = 0.0
var _quiet: float = 0.0
var _shot_at: int = 0
var _company: int = 0
var _story_in: float = 0.0

func _ready() -> void:
	I = self
	NetworkManager.world_news.connect(_on_news)
	NetworkManager.room_left.connect(func(): _news_at = -100000)

func friend(pid: String) -> FriendBody:
	var av = main._remote_avatars.get(pid)
	return av["root"] if av != null and is_instance_valid(av["root"]) else null

func friends() -> Array[FriendBody]:
	var out: Array[FriendBody] = []
	for pid in main._remote_avatars:
		var f := friend(pid)
		if f:
			out.append(f)
	return out

## Where the players are: on foot, or in the truck.
func everyone() -> Array[Vector3]:
	var out: Array[Vector3] = [player.global_position]
	for f in friends():
		out.append(f.global_position)
	return out

## Players and companions who travel together.
func headcount() -> int:
	return (NetworkManager.remote_players.size() if NetworkManager.is_multiplayer else 0) + 1 + crew.members.filter(func(m): return m.recruited and m.alive and not m.passenger).size()

func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING or not crew:
		return
	var nm := NetworkManager
	var follow := nm.others_here() and nm.lead() != nm.player_id and Time.get_ticks_msec() - _news_at < 3000
	if follow != following:
		following = follow
		wildlife.change_hands(follow)
	_adopt()
	if not nm.others_here():
		return
	_send_in -= delta
	_quiet += delta
	if _send_in > 0.0:
		return
	_send_in = EVERY
	if nm.remote_players.size() != _company: # somebody new hears how much ammunition is left
		_company = nm.remote_players.size()
		if nm.lead() == nm.player_id:
			nm.tell({"e": "rounds", "all": GameState.rounds})
			_story_in = 1.5
	if _story_in > 0.0:
		_story_in -= EVERY
		if _story_in <= 0.0:
			nm.tell({"e": "story", "s": Missions.I.snapshot()})
	var d := {}
	if nm.lead() == nm.player_id and not follow:
		var rows := wildlife.rows()
		if not rows.is_empty() or _quiet > 0.9:
			d["c"] = rows # at least once a second, so that the others know somebody runs the animals
			_quiet = 0.0
	var people := []
	var host_staff := _staff_lead() == nm.player_id and nm.remote_players.any(func(p): return _in_hq(p))
	for i in range(crew.members.size()):
		var m := crew.members[i]
		if not m.puppet and (m.recruited or (host_staff and not m.data.has("look"))):
			people.append(m.row(i))
	if not people.is_empty():
		d["n"] = people
	if not d.is_empty():
		d["ts"] = Time.get_ticks_msec()
		nm.tell(d)

func _in_hq(p: Dictionary) -> bool:
	return int(p.get("mode", 1)) == GameState.PlayerMode.ON_FOOT_OUTSIDE and crew.world.hq.near(Vector3(float(p.get("wx", 0.0)), 0, float(p.get("wz", 0.0))), 9.0)

func _staff_lead() -> String:
	return NetworkManager.lead(_in_hq)

## Companions whose player has gone stay with the team.
func _adopt() -> void:
	var nm := NetworkManager
	for i in range(crew.members.size()):
		var m := crew.members[i]
		if not m.puppet:
			continue
		var old := Time.get_ticks_msec() - m.news_at
		if m.recruited:
			var gone := not nm.is_multiplayer or not nm.remote_players.any(func(p): return str(p.get("player_id", "")) == m.owner_id)
			if (gone or old > 9000) and (not nm.is_multiplayer or nm.lead() == nm.player_id):
				m.take_over()
				nm.tell({"e": "take", "n": i})
		elif old > 2500:
			m.take_over()

func _on_news(from: String, d: Dictionary) -> void:
	if GameState.phase != GameState.Phase.PLAYING or not crew:
		return
	if d.has("e"):
		_event(from, d)
		return
	var nm := NetworkManager
	var ts := float(d.get("ts", 0))
	if d.has("c") and nm.rank(from) < nm.rank(nm.player_id):
		_news_at = Time.get_ticks_msec()
		if following:
			wildlife.apply(d["c"], ts)
	for r in d.get("n", []):
		var i := int(r[0])
		if i < 0 or i >= crew.members.size():
			continue
		var m := crew.members[i]
		var hired := int(r[1]) & 1 != 0
		if not m.puppet:
			if m.recruited:
				if not hired or nm.rank(from) > nm.rank(nm.player_id):
					continue # mine
			elif not hired and _staff_lead() == nm.player_id:
				continue
		elif m.recruited and not hired:
			continue # an older message; "drop" says when somebody leaves the team
		m.follow_row(from, r, ts)

func member_index(m: CrewMember) -> int:
	return crew.members.find(m)

func _event(from: String, d: Dictionary) -> void:
	var nm := NetworkManager
	if d.has("to") and str(d["to"]) != nm.player_id:
		return
	var n := int(d.get("n", -1))
	var m: CrewMember = crew.members[n] if n >= 0 and n < crew.members.size() else null
	match str(d["e"]):
		"hurt":
			GameState.hurt(float(d["a"]), str(d["by"]))
		"nhurt":
			if m and not m.puppet:
				m.hurt(float(d["a"]), wildlife.pool[int(d["c"])])
		"hit":
			if not following:
				var c: Creature = wildlife.pool[int(d["c"])]
				c.take_hit(float(d["a"]), m if m else friend(from))
		"kill":
			var c: Creature = wildlife.pool[int(d["c"])]
			if m and not m.puppet:
				crew.on_creature_killed(c, m)
			elif not m and str(d["by"]) == nm.player_id:
				GameState.creatures_killed += 1
				crew.on_creature_killed(c, player)
		"raid":
			wildlife.on_raid_hit(wildlife.pool[int(d["c"])])
		"shot":
			var at := Vector3(d["m"][0], d["m"][1], d["m"][2])
			shot_seen.emit(from, str(d["w"]))
			Combat.I.show_shot(str(d["w"]), at, Vector3(d["d"][0], d["d"][1], d["d"][2]))
			if not following and str(d["w"]) != "knife":
				wildlife.heard(at)
		"attack":
			if not following:
				Missions.I.attack(d["k"], Vector3(d["p"][0], d["p"][1], d["p"][2]), float(d["f"]), friend(from))
		"spikes":
			Combat.I.raise_spikes(d["p"].map(func(q): return Vector3(q[0], q[2] if q.size() > 2 else 0.0, q[1])), false, int(d.get("d", 0)) == 1)
		"web":
			Combat.I.web(Vector3(d["m"][0], d["m"][1], d["m"][2]), Vector3(d["p"][0], d["p"][1], d["p"][2]), false)
		"noise":
			if not following:
				wildlife.noise(Vector3(d["p"][0], d["p"][1], d["p"][2]), float(d["r"]))
		"grove":
			if not following:
				Missions.I._grove_walkers(int(d["n"]))
		"deep":
			Depths.I.news(d)
		"story": # somebody who has been here longer says how far the story has come
			if nm.rank(from) < nm.rank(nm.player_id):
				Missions.I.restore(d["s"], true)
		"rounds":
			if d.has("all"):
				if nm.rank(from) < nm.rank(nm.player_id):
					GameState.rounds = {"mg": int(d["all"]["mg"]), "shell": int(d["all"]["shell"])}
			else:
				GameState.rounds["mg"] = maxi(0, int(GameState.rounds["mg"]) + int(d.get("mg", 0)))
				GameState.rounds["shell"] = maxi(0, int(GameState.rounds["shell"]) + int(d.get("shell", 0)))
		"gun":
			crew.cruiser.turret.friend_aims(from, float(d["y"]), float(d["p"]), d.has("n"))
		"alarm":
			if not following:
				Missions.I.sound_alarm(friend(from))
		"job":
			Missions.I.started_by_friend(str(d["id"]), from)
		"prog":
			Missions.I.progress_by_friend(str(d["id"]), float(d["p"]))
		"part":
			Missions.I.part_done(str(d["id"]), int(d["i"]), true)
		"wake":
			if not following:
				Missions.I.wake_leviathan()
		"mission":
			Missions.I.done_by_friend(str(d["id"]))
		"take":
			if m and (m.puppet or not m.recruited or nm.rank(from) < nm.rank(nm.player_id)):
				m.leave_spot()
				m.recruited = true
				m.puppet = true
				m.owner_id = from
				m.news_at = Time.get_ticks_msec()
		"drop":
			if m and m.puppet and m.owner_id == from:
				m.recruited = false
				m.owner_id = ""
		"hold":
			if m and not m.puppet:
				if not m.recruited:
					m.leave_spot()
				m.busy_with = from
				m.busy_until = GameState.expedition_elapsed_sec + float(d["s"])
		"suit": # one was taken off the rack, or hung back to charge
			if d.has("p"):
				GameState.hang_suit(clampf(float(d["p"]), 0.0, 100.0), false)
			else:
				GameState.take_suit(false)
		"say":
			if m:
				m.hear_say(str(d["x"]), bool(d.get("r", false)))

## A shot fired here, for the others to see and hear.
func shot(id: String, muzzle: Vector3, dir: Vector3) -> void:
	if not NetworkManager.others_here() or Time.get_ticks_msec() - _shot_at < 90:
		return
	_shot_at = Time.get_ticks_msec()
	NetworkManager.tell({"e": "shot", "w": id, "m": [snappedf(muzzle.x, 0.01), snappedf(muzzle.y, 0.01), snappedf(muzzle.z, 0.01)], "d": [snappedf(dir.x, 0.001), snappedf(dir.y, 0.001), snappedf(dir.z, 0.001)]})
