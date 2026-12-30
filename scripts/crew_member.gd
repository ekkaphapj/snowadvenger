extends Node3D
class_name CrewMember
## A person from the research centre. Once recruited they eat, sleep, freeze, fight and help like the player.

const WALK := 1.35     # natural speed of the walk and run cycles
const RUN := 3.2
const CARRY_PROPS := {"fuel": ["metal_jerrycan", 1.0], "food": ["ammo_box", 1.6], "parts": ["metal_tool_chest", 0.8], "medkit": ["medical_box", 1.0], "flare": ["ammo_box", 1.2], "ammo": ["ammo_box", 1.4], "cannon": ["ammo_box", 1.7], "weapon": ["ammo_box", 1.8]}

var data: Dictionary
var mgr: CrewManager
var world: AntarcticWorld
var cruiser: SnowCruiser

var alive: bool = true
var recruited: bool = false
var aboard: bool = false
var health: float = 100.0
var warmth: float = 95.0
var hunger: float = 90.0
var stamina: float = 95.0

var trust: float = 40.0          # how much they trust the player
var memories: Array = []         # {what, detail, at, told}, see CrewBrain
var passenger: bool = false      # rescued on the way, rides along to Omega
var hideout := Vector3(INF, 0, 0) # where a survivor is waiting
var order: String = "follow"   # standing order: follow, wait, guard, load, scavenge, drive
var task: String = "routine"   # what they are doing this moment
var weapon: Dictionary = {}    # {id, mag}
var carrying: Dictionary = {}  # {type, amount, label}
var yaw: float = 0.0
var lp: Vector3                # position inside the cruiser
var busy_until: float = 0.0    # talking to the player

var _model: Node3D
var _clothes: MeshInstance3D   # everyday clothes, worn at the research centre
var _suit: MeshInstance3D      # expedition suit, worn everywhere else
var _ap: AnimationPlayer
var _anim: String = ""
var _pose: ArmPose
var _gun_node: Node3D
var _crate: MeshInstance3D
var _bubble: Label3D
var _bubble_left: float = 0.0
var _spot: Dictionary = {}
var _timer: float = 0.0
var _path := PackedVector3Array()
var _goal := Vector3(INF, INF, INF)
var _stuck: float = 0.0
var _last_pos: Vector3
var _moving: float = 0.0
var _crumb: int = -1
var _shoot_in: float = 0.0
var _reload: float = 0.0
var _blind: float = 0.0
var _target: Creature
var _think: float = 0.0
var _job: Dictionary = {}
var _steps: Dictionary = {}
var _sack: Array = []          # loot collected on this trip
var armored: bool = false      # one of the three suits from the truck
var suit_power: float = 100.0  # its battery
var escort: int = STAYS         # does this one get off the truck with the player?
var _spare_bed: bool = false
var _seated: bool = false      # at the table of the truck
var _need: String = ""         # eat, sleep, heal, warm
var _hurt_flash: float = 0.0
var _pump_at: float = 0.0

static var _mats: Dictionary = {}

# ------------------------------------------------------------------ run by another player's game, see SharedWorld
const MOVES := ["idle", "walk", "run", "sit", "work", "talk", "crouch"]
const STAYS := 0   # waits aboard: what everybody does unless told otherwise
const ONCE := 1    # called over by radio: until they are back in the truck
const ALWAYS := 2  # goes along every time
const ORDERS := ["follow", "wait", "guard", "load", "scavenge", "drive", "operate", "dine", "return"]
const GUNS := ["", "pistol", "shotgun", "rifle", "carbine", "hmg", "fifty", "launcher"]
var puppet: bool = false
var owner_id: String = ""      # the player who invited them, when that is somebody else
var news_at: int = 0
var busy_with: String = ""     # the friend they are talking to
var _track := NetTrack.new()
var _net_move: Array = ["idle", 1.0]
var _net_aim: bool = false

func row(i: int) -> Array:
	var p := position if aboard else global_position
	var bits := (1 if recruited else 0) + (2 if aboard else 0) + (4 if armored else 0) + (8 if not carrying.is_empty() else 0) + (16 if _model.rotation.x < -0.8 and alive else 0) + (32 if alive else 0) + (64 if _target else 0)
	return [i, bits, snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), snappedf(yaw, 0.01), maxi(0, MOVES.find(_anim)), snappedf(_ap.speed_scale, 0.01),
		snappedf(_model.position.y, 0.01), snappedf(_model.position.z, 0.01), maxi(0, GUNS.find(str(weapon.get("id", "")))), int(health), int(warmth), int(hunger), int(stamina), maxi(0, ORDERS.find(order)), int(suit_power)]

func follow_row(from: String, r: Array, ts: float) -> void:
	var bits := int(r[1])
	if not puppet:
		if not _spot.is_empty():
			_spot["by"] = ""
			_spot = {}
		_path.clear()
		_target = null
		_track.clear()
	puppet = true
	news_at = Time.get_ticks_msec()
	recruited = bits & 1 != 0
	owner_id = from if recruited else ""
	if recruited:
		hideout = Vector3(INF, 0, 0) # a friend found them
	if aboard != (bits & 2 != 0):
		aboard = not aboard
		reparent(cruiser.visual_root if aboard else mgr, false)
		_track.clear()
	set_armor(bits & 4 != 0)
	if (bits & 8 != 0) == carrying.is_empty():
		if carrying.is_empty():
			carrying = {"type": "food", "amount": 0, "label": ""}
			_crate.mesh = load("res://assets/props/ammo_box.res")
			_crate.scale = Vector3.ONE * 1.6
			_crate.position.y = 0.88
		else:
			drop_load()
	var gun: String = GUNS[int(r[10])]
	if gun != str(weapon.get("id", "")):
		weapon = {} if gun == "" else {"id": gun, "mag": 1}
		_set_gun(gun)
	_net_aim = bits & 64 != 0
	_net_move = [MOVES[int(r[6])], r[7]]
	health = r[11]
	warmth = r[12]
	hunger = r[13]
	stamina = r[14]
	order = ORDERS[int(r[15])]
	if r.size() > 16:
		suit_power = r[16]
	if bits & 32 == 0:
		if alive:
			alive = false
			_fall()
		return
	_model.rotation = Vector3(-PI * 0.5 if bits & 16 != 0 else 0.0, 0, 0)
	_model.position = Vector3(0, r[8], r[9])
	_track.add(ts, Vector3(r[2], r[3], r[4]), r[5])

func take_over() -> void:
	# From now on this game decides what they do.
	puppet = false
	owner_id = ""
	_net_aim = false
	lp = position
	_path.clear()
	_job = {}
	_sack.clear()
	drop_load()
	_need = ""
	_timer = 0.0
	task = "" if recruited else "routine"
	order = "follow"
	_stand_up()

func _puppet(delta: float) -> void:
	if _track.step(delta):
		if aboard:
			position = _track.pos
			lp = position
		else:
			global_position = _track.pos
		yaw = _track.yaw
		rotation = Vector3(0, yaw, 0)
	if _bubble_left > 1.0 and _net_move[0] == "idle" and _model.rotation.x == 0.0:
		play("talk")
	else:
		play(_net_move[0], _net_move[1])
	if _track.speed > 0.6 and aboard == (GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE):
		AudioManager.walk_steps(_ap, _steps, global_position, mgr.player.surface_at(global_position, aboard), -24.0)
	_update_hands(0.0)

func hear_say(txt: String, radio: bool) -> void:
	_bubble.text = txt
	_bubble_left = clampf(2.2 + txt.length() * 0.06, 3.0, 8.0)
	var near := global_position.distance_to(mgr.player.global_position) < (12.0 if radio else 5.0)
	if near or radio:
		GameState.chat_line.emit(str(data["name"]) + ("" if near else " (วิทยุ)"), txt, data["female"])

func setup(d: Dictionary, m: CrewManager) -> void:
	data = CrewData.with_skills(d)
	mgr = m
	world = m.world
	cruiser = m.cruiser
	name = d["id"]
	var g := "f" if d["female"] else "m"
	if d.has("look"):
		_model = Looks.build(d["look"]) # lives in the suit
	else:
		_model = (load("res://assets/life/%s.glb" % d["id"]) as PackedScene).instantiate()
		for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
			for i in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(i, _material(d["id"], mi.mesh.surface_get_material(i).resource_name == "hair"))
			mi.visibility_range_end = 120.0
			if mi.name == "Body":
				_clothes = mi
		_suit = Looks.wear_suit(_model, g, Looks.SUIT_COLORS[int(d.get("suit", 0))])
		_suit.visible = false
	add_child(_model)
	_ap = Looks.add_animations(_model, g)
	_pose = ArmPose.new()
	Looks.skeleton(_model).add_child(_pose)
	_pose.setup()
	_crate = MeshInstance3D.new()
	_crate.position = Vector3(0, 0.95, 0.42)
	_crate.visible = false
	_model.add_child(_crate)
	_bubble = Label3D.new()
	_bubble.font = load("res://assets/fonts/ui_bold.ttf")
	_bubble.font_size = 30
	_bubble.pixel_size = 0.0048
	_bubble.outline_size = 9
	_bubble.outline_modulate = Color(0.02, 0.05, 0.10)
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.width = 460.0
	_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_bubble.offset = Vector2(0, 10)
	_bubble.position.y = 1.98
	_bubble.visibility_range_begin = 3.0 # close by the subtitles are enough
	_bubble.visibility_range_end = 22.0
	add_child(_bubble)
	# Invisible HQ staff and unvisited survivors never tick. Suspend only their visual rig.
	visibility_changed.connect(_sync_rig)
	reset()

func _sync_rig() -> void:
	_model.process_mode = Node.PROCESS_MODE_INHERIT if is_visible_in_tree() else Node.PROCESS_MODE_DISABLED

static func _material(id: String, hair: bool) -> StandardMaterial3D:
	var key := id + ("h" if hair else "")
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/life/%s_tex.webp" % id)
		m.roughness = 0.85
		if hair:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.45
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]

func reset() -> void:
	if get_parent() != mgr and is_inside_tree():
		reparent(mgr, false)
	set_armor(false)
	puppet = false
	owner_id = ""
	busy_with = ""
	_net_aim = false
	_track.clear()
	alive = true
	recruited = false
	passenger = false
	escort = STAYS
	_seated = false
	_spare_bed = false
	hideout = Vector3(INF, 0, 0)
	trust = 40.0
	memories.clear()
	aboard = false
	busy_until = 0.0
	health = 100.0
	warmth = 95.0
	hunger = randf_range(80.0, 95.0)
	stamina = randf_range(85.0, 98.0)
	order = "follow"
	task = "routine"
	_need = ""
	_job = {}
	weapon = {}
	_set_gun("")
	_sack.clear()
	drop_load()
	_spot = {}
	_timer = 0.0
	_target = null
	_path.clear()
	_bubble_left = 0.0
	_model.rotation = Vector3.ZERO
	_model.position = Vector3.ZERO
	visible = false

# ------------------------------------------------------------------ looks
func _dress() -> void:
	if armored and Engine.get_process_frames() % 30 == 0:
		Armor.show_power(_model, suit_power)
	if _suit == null:
		return
	var out := aboard or armored or not world.hq.covers(global_position, 0.2)
	if _suit.visible != out:
		_suit.visible = out
		_clothes.visible = not out

func set_armor(on: bool) -> void:
	if armored == on:
		return
	armored = on
	if not puppet:
		if on:
			suit_power = GameState.take_suit()
		else:
			GameState.hang_suit(suit_power)
	if _suit:
		_dress()
	Armor.dress(_model, "f" if data["female"] else "m", on)
	GameState.armor_changed.emit()

func play(a: String, speed: float = 1.0) -> void:
	if _anim != a:
		_anim = a
		_ap.play(a, 0.25)
	_ap.speed_scale = speed

func _set_gun(id: String) -> void:
	if _gun_node:
		_gun_node.queue_free()
		_gun_node = null
	if id != "":
		_gun_node = Weapons.make_model(id)
		_model.add_child(_gun_node)

func _update_hands(aim_pitch: float) -> void:
	_crate.visible = not carrying.is_empty()
	var armed := _gun_node != null and carrying.is_empty() and not aboard
	if _gun_node:
		_gun_node.visible = armed
	_pose.gun = _gun_node
	_pose.hold = ArmPose.BOX if _crate.visible else (str(weapon["id"]) if armed else "")
	if aboard and alive and order == "drive" and position.distance_to(cruiser.plan["seat"]) < 0.3:
		_pose.wheel = cruiser.steering_wheel_node
		_pose.hold = ArmPose.WHEEL
	_pose.aiming = _target != null or _net_aim
	_pose.pitch = aim_pitch
	_pose.busy = 0.0 if _reload <= 0.0 or not armed else clampf(1.0 - _reload / (maxf(1.5, float(Weapons.DEF[weapon["id"]]["reload"])) * 1.25), 0.02, 0.98)

func say(key: String, extra: Dictionary = {}) -> void:
	var list: Array = CrewData.LINES[key]
	speak(list[randi() % list.size()], extra)

func speak(txt: String, extra: Dictionary = {}) -> void:
	txt = CrewData.fill(txt, data["female"], extra)
	_bubble.text = txt
	_bubble_left = clampf(2.2 + txt.length() * 0.06, 3.0, 8.0)
	_share_words(txt, recruited)
	mgr.on_speech(self, txt)

func murmur(txt: String) -> void:
	_share_words(CrewData.fill(txt, data["female"]), false)
	# Talk between other people: seen above their heads, and only heard close by.
	txt = CrewData.fill(txt, data["female"])
	_bubble.text = txt
	_bubble_left = clampf(2.4 + txt.length() * 0.06, 3.0, 7.0)
	if global_position.distance_to(mgr.player.global_position) < 5.0:
		GameState.chat_line.emit(str(data["name"]), txt, data["female"])

func _share_words(txt: String, radio: bool) -> void:
	if not puppet and NetworkManager.others_here():
		NetworkManager.tell({"e": "say", "n": mgr.members.find(self), "x": txt, "r": radio})

func body_pos() -> Vector3:
	return global_position

func title() -> String:
	return "%s (%s)" % [data["name"], data["job"]]

func activity() -> String:
	if not alive: return "เสียชีวิต"
	match _need:
		"eat": return "กินข้าว"
		"sleep": return "นอนหลับ"
		"heal": return "ทำแผล"
		"warm": return "ผิงไฟให้อุ่น"
	if _target: return "กำลังสู้!"
	match order:
		"wait": return "รออยู่"
		"return": return "กำลังกลับไปที่รถ"
		"guard": return "ซ่อมรถ" if task == "repair" else "นั่งแผงควบคุม"
		"load": return "ขนเสบียงขึ้นรถ"
		"scavenge": return "ค้นหาเสบียง"
		"drive": return "ขับรถ"
		"dine": return "นั่งรอที่โต๊ะกินข้าว"
		"operate": return "ซ่อมรถ" if task == "repair" else ("นั่งแผงควบคุม" if aboard else "กำลังไปที่แผงควบคุม")
	if task == "repair": return "ซ่อมรถ"
	if task == "cook": return "ทำอาหาร"
	if aboard:
		return "อยู่ในรถ (จะลงไปกับคุณ)" if escort == ALWAYS else "รอในรถ"
	return "คุ้มกันคุณ" if escort != STAYS else "ตามคุณมา"

# ------------------------------------------------------------------ needs
func needs(delta: float) -> void:
	# The same rules as GameState.update_survival().
	var gs := GameState
	var in_hq := world.hq.near(global_position)
	var b := world.building_at(global_position)
	var sheltered := aboard or b != null or world.is_sheltered(global_position)
	var alpha := Vector2(global_position.x, global_position.z).length() < 55.0
	var felt := gs.cabin_temp
	if not aboard:
		if in_hq: felt = 21.0
		elif sheltered and alpha: felt = 15.0
		elif b: felt = maxf(gs.outside_temp + 24.0, 1.0)
		elif sheltered: felt = maxf(gs.outside_temp + 18.0, -4.0)
		elif alpha: felt = gs.outside_temp + 10.0
		else: felt = gs.outside_temp
	var suit := armored and suit_power > 0.0
	if suit:
		suit_power = maxf(0.0, suit_power - (Armor.USE_IN if sheltered and alpha or aboard else Armor.USE_OUT) * delta)
		if suit_power <= 0.0:
			speak("แบตเกราะหมดแล้ว{p} ขอกลับไปชาร์จที่รถหน่อย")
	if felt < 4.0 and suit:
		pass
	elif felt < 4.0:
		warmth = maxf(0.0, warmth - clampf((4.0 - felt) * 0.12, 0.3, 4.8) * delta)
	elif felt > 10.0:
		warmth = minf(100.0, warmth + clampf((felt - 10.0) * 0.25, 0.6, 3.6) * delta)
	var drain := 0.07
	if not sheltered:
		drain = 0.45 if alpha else 0.75 + gs.storm_intensity * 1.6
	elif not aboard and not alpha:
		drain = 0.28
	elif order == "drive" and task == "drive":
		drain = 0.26
	if suit:
		drain *= Armor.TIRING
	if _need != "sleep":
		stamina = maxf(0.0, stamina - drain * delta)
	hunger = maxf(0.0, hunger - (0.24 if not sheltered else (0.17 if gs.vehicle_pos.z < -30.0 else 0.05)) * (Armor.HUNGRY if suit else 1.0) * delta)
	var hp := 0.0
	if stamina <= 0.5 and not sheltered: hp += 3.0
	if warmth <= 1.0: hp += 3.0
	elif warmth < 15.0: hp += 0.5
	if hunger <= 1.0: hp += 1.0
	if hp > 0.0:
		health = maxf(0.0, health - hp * delta)
		if hp > 2.0 and mgr.may_say(self, "freezing", 14.0):
			say("freezing_in" if aboard else "freezing")
	elif warmth > 55.0 and hunger > 40.0:
		health = minf(100.0, health + (0.5 if mgr.has_medic() else 0.2) * delta)
	if health <= 0.0:
		die()

func hurt(amount: float, by: Creature) -> void:
	if not alive:
		return
	if puppet:
		NetworkManager.tell({"e": "nhurt", "n": mgr.members.find(self), "a": snappedf(amount, 0.1), "c": by.get_index()})
		return
	if armored and suit_power > 0.0:
		suit_power = maxf(0.0, suit_power - amount * Armor.USE_BLOW)
		amount *= Armor.TOUGH
	if hideout.x != INF and mgr.player.global_position.distance_to(global_position) > 24.0:
		return # they have kept hidden this long; nothing finds them before we come
	health = maxf(0.0, health - amount * (0.45 if data.has("look") else 1.05 - 0.09 * data["levels"][CrewData.FIGHT])) # survivors are tough
	AudioManager.play_sfx("hurt", -8.0, 1.25 if data["female"] else 0.95)
	_hurt_flash = 0.4
	if mgr.may_say(self, "hurt", 5.0):
		say("hurt")
	if _target == null:
		_target = by
	if health <= 0.0:
		die()

func die() -> void:
	if not alive:
		return
	alive = false
	speak(CrewData.LINES["die"][0])
	set_armor(false)
	drop_load()
	_pose.hold = ""
	if order == "drive":
		cruiser.stop_autopilot()
	_fall()
	mgr.on_death(self)

func _fall() -> void:
	_pose.hold = ""
	play("idle", 0.0)
	var tw := create_tween()
	tw.tween_property(_model, "rotation:x", -PI * 0.5, 0.9).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_model, "position:y", 0.14, 0.9)

# ------------------------------------------------------------------ carrying
func pick_up(type: String, amount: float, label: String) -> void:
	carrying = {"type": type, "amount": amount, "label": label}
	var p: Array = CARRY_PROPS[type.get_slice(":", 0)]
	_crate.mesh = load("res://assets/props/%s.res" % p[0])
	_crate.scale = Vector3.ONE * float(p[1])
	_crate.position.y = 0.88
	AudioManager.play_sfx("scavenge", -10.0)

func drop_load() -> void:
	carrying = {}
	if _crate:
		_crate.visible = false

# ------------------------------------------------------------------ getting about
func _arrived(to: Vector3, within: float) -> bool:
	var p := lp if aboard else global_position
	return Vector2(p.x - to.x, p.z - to.z).length() < within and absf(p.y - to.y) < 1.3

func go(to: Vector3, run: bool, delta: float, within: float = 0.35) -> bool:
	# Returns true on arrival. `to` is a world position, or a cruiser position while aboard.
	if _arrived(to, within):
		_moving = 0.0
		return true
	if _goal.distance_to(to) > 0.8 or _path.is_empty():
		_goal = to
		_path = mgr.plan_inside(lp, to) if aboard else mgr.plan(global_position, to)
		_stuck = 0.0
	_walk(run, delta)
	return false

func _walk(run: bool, delta: float) -> void:
	var p := lp if aboard else global_position
	while _path.size() > 1 and Vector2(_path[0].x - p.x, _path[0].z - p.z).length() < 0.35 and absf(_path[0].y - p.y) < 1.6:
		_path.remove_at(0)
	if _path.is_empty():
		return
	var to := _path[0]
	var flat := Vector3(to.x - p.x, 0, to.z - p.z)
	var tired := 0.7 if stamina < 15.0 or health < 25.0 else 1.0
	var speed := (4.6 if run and carrying.is_empty() else 2.7) * tired * (Armor.FAST if armored and (puppet or suit_power > 0.0) else 1.0)
	if aboard:
		speed = 1.7
	var step := flat.limit_length(speed * delta)
	var q := p + step
	if aboard:
		mgr.open_cabin_doors(p, to)
		q.y = mgr.cabin_floor(q, p.y)
		lp = q
		position = lp
	else:
		mgr.open_doors(p, self)
		q = world.resolve_people(p, q, 0.24)
		q = cruiser.push_outside_hull(q)
		q.y = lerpf(p.y, world.get_floor_height_for_player(q), minf(1.0, delta * 14.0))
		global_position = q
	if flat.length() > 0.02:
		_turn(atan2(flat.x, flat.z), delta * 9.0)
	var real := Vector2(q.x - p.x, q.z - p.z).length() / maxf(delta, 0.0001)
	_moving = lerpf(_moving, real, minf(1.0, delta * 10.0))
	if real > 0.6 and aboard == (GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE):
		AudioManager.walk_steps(_ap, _steps, global_position, mgr.player.surface_at(global_position, aboard), -24.0)
	if real < speed * 0.25:
		_stuck += delta
		if _stuck > 1.6:
			_stuck = 0.0
			if _path.size() > 1 or flat.length() > 0.5:
				# Something is in the way and no detour helped: step to the next point of the route.
				var n := to
				if not aboard:
					n.y = world.get_floor_height_for_player(to)
					global_position = n
				else:
					lp = n
				_path.clear()
	else:
		_stuck = maxf(0.0, _stuck - delta)

func _turn(want: float, amount: float) -> void:
	yaw = lerp_angle(yaw, want, clampf(amount, 0.0, 1.0))
	rotation = Vector3(0, yaw, 0)

func face(p: Vector3, amount: float) -> void:
	var d := p - (lp if aboard else global_position)
	if Vector2(d.x, d.z).length() > 0.05:
		_turn(atan2(d.x, d.z), amount)

func stand_at(p: Vector3, y: float) -> void:
	global_position = p
	yaw = y
	rotation = Vector3(0, yaw, 0)
	_path.clear()

## Straight into the truck, as somebody who was already with the team. t: [id, health, hunger, stamina, weapon, trust]
func come_aboard(t: Array) -> void:
	leave_spot()
	recruited = true
	passenger = false
	hideout = Vector3(INF, 0, 0)
	order = "follow"
	escort = STAYS
	task = ""
	health = maxf(40.0, float(t[1]))
	hunger = maxf(40.0, float(t[2]))
	stamina = maxf(40.0, float(t[3]))
	warmth = 90.0
	weapon = t[4]
	trust = float(t[5])
	aboard = true
	if get_parent() != cruiser.visual_root:
		reparent(cruiser.visual_root, false)
	lp = cruiser.get_interior_entry_local_pos()
	position = lp
	_path.clear()
	_stow_gun()

func board(delta: float) -> void:
	if aboard:
		return
	var at := cruiser.visual_root.to_global(Vector3(3.75, 0, 0.1))
	at.y = world.get_floor_height_for_player(at)
	if go(at, true, delta, 0.9):
		mgr.open_truck()
		mgr.door_by_crew = true
		if cruiser.door_angle < -1.0 and absf(cruiser.velocity_fwd) < 3.0:
			aboard = true
			reparent(cruiser.visual_root, false)
			lp = cruiser.get_interior_entry_local_pos()
			position = lp
			_hang_suit() # the rack is right inside the door
			if escort == ONCE:
				escort = STAYS
			_path.clear()
			_stow_gun()

func leave(delta: float) -> void:
	if not aboard:
		return
	if go(cruiser.plan["exit"], false, delta, 0.5):
		_suit_for_outside()
		mgr.open_truck()
		mgr.door_by_crew = true
		if cruiser.door_angle < -1.0:
			aboard = false
			var at := cruiser.visual_root.to_global(Vector3(3.75, 0, 0.1))
			reparent(mgr, false)
			at.y = world.get_floor_height_for_player(at)
			global_position = at
			yaw = cruiser.heading_rad + PI * 0.5
			_path.clear()
			_take_gun()

func _go_out(delta: float, work: bool) -> void:
	# Nobody steps outside half frozen, half asleep, or unarmed in front of a bear.
	if mgr.danger_outside() and not mgr.can_arm():
		_cabin_life(delta)
		return
	if work:
		if warmth < 62.0:
			_need = "warm"
			return
		if stamina < 38.0:
			_need = "sleep"
			say("sleepy")
			return
	_spot = {}
	task = ""
	leave(delta)

## Nobody has to be told: armour on before stepping out, and back on the rack to charge after climbing in.
func _suit_for_outside() -> void:
	if armored or GameState.rack_power.is_empty() or GameState.rack_power.max() < 10.0:
		return
	# The last one is left for the player, unless they are wearing theirs.
	if GameState.suits_free() <= (1 if GameState.armor == 0 else 0):
		return
	set_armor(true)
	mgr.count_suits()
	AudioManager.play_at("armor_on", global_position, -6.0, 14.0)

func _hang_suit() -> void:
	if not armored:
		return
	set_armor(false)
	mgr.count_suits()
	AudioManager.play_at("armor_off", global_position, -6.0, 14.0)

func _take_gun() -> void:
	# From the gun locker by the door, the best one there is ammunition for.
	if not weapon.is_empty() or not carrying.is_empty():
		return
	for id in ["fifty", "hmg", "rifle", "shotgun", "carbine", "pistol"]:
		for w in GameState.locker_weapons:
			if w["id"] == id and int(w["mag"]) + int(GameState.locker_ammo.get(Weapons.DEF[id]["ammo"], 0)) > 0:
				GameState.locker_weapons.erase(w)
				weapon = w
				_set_gun(id)
				return

func _stow_gun() -> void:
	if weapon.is_empty():
		return
	GameState.locker_weapons.append(weapon)
	weapon = {}
	_set_gun("")

# ------------------------------------------------------------------ every frame
func tick(delta: float) -> void:
	_bubble_left -= delta
	_bubble.visible = _bubble_left > 0.0
	_dress()
	if not alive:
		return
	if puppet:
		_puppet(delta)
		return
	_timer -= delta
	_moving = maxf(0.0, _moving - delta * 6.0)
	if recruited:
		needs(delta)
		if not alive:
			return
	var talking := busy_until > GameState.expedition_elapsed_sec
	if not talking:
		busy_with = ""
	var aim := 0.0
	if talking:
		var whom: Node3D = SharedWorld.I.friend(busy_with) if busy_with != "" else mgr.player
		if whom == null:
			whom = mgr.player
		if order == "dine" and _anim == "sit": # they talk from the chair
			pass
		else:
			face(cruiser.visual_root.to_local(whom.global_position) if aboard else whom.global_position, delta * 6.0)
			play("talk")
	elif not recruited:
		if hideout.x != INF:
			_wait_for_help(delta)
		else:
			_routine(delta)
	elif _fight(delta):
		aim = _aim_pitch()
	else:
		_live(delta)
	_animate(talking)
	_update_hands(aim)

func _animate(talking: bool) -> void:
	if _moving > 0.35:
		if _moving > 2.95:
			play("run", _moving / RUN)
		else:
			play("walk", _moving / WALK)
	elif not talking and _anim in ["walk", "run"]:
		play("talk" if _bubble_left > 1.0 else "idle")

func _rest_pose(a: String, lie: bool, y: float, feet: float = -0.85) -> void:
	# On a bed the standing pose is simply laid down.
	if lie:
		_model.rotation = Vector3(-PI * 0.5, 0, 0)
		_model.position = Vector3(0, y, feet)
	else:
		_model.rotation = Vector3.ZERO
		_model.position = Vector3(0, y, 0)
	play(a, 0.35 if lie else 1.0)

func _stand_up() -> void:
	if _model.rotation.x != 0.0 or _model.position != Vector3.ZERO:
		_model.rotation = Vector3.ZERO
		_model.position = Vector3.ZERO

func _wait_for_help(delta: float) -> void:
	# Curled up in a corner; looks up when somebody comes in.
	global_position = hideout
	play("crouch")
	if mgr.player.global_position.distance_to(hideout) < 7.0 and GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
		face(mgr.player.global_position, delta * 3.0)
		if mgr.may_say(self, "found", 25.0):
			speak("ใครน่ะ... ช่วย{i}ด้วย!")

# --- a normal day at the centre
func _routine(delta: float) -> void:
	if _spot.is_empty():
		_stand_up()
		var here: Vector3 = mgr.player.global_position - world.hq.global_position
		var free := world.hq.spots.filter(func(s): return s["by"] == "" and (s["pos"] as Vector3).distance_to(here) > 0.9)
		var total := 0.0
		for s in free:
			total += CrewBrain.spot_weight(data, s)
		var pick := randf() * total
		_spot = free[-1]
		for s in free:
			pick -= CrewBrain.spot_weight(data, s)
			if pick <= 0.0:
				_spot = s
				break
		_spot["by"] = data["id"]
		_timer = INF
	var at: Vector3 = world.hq.global_position + _spot["pos"]
	if _timer == INF:
		var reach := at
		if _spot["lie"]:
			reach = at + Vector3(-1.6 if _spot["pos"].x > 5.0 else -1.4, -0.28, 0)
		if go(reach, false, delta, 0.55):
			global_position = at if not _spot["lie"] else reach
			_turn(deg_to_rad(_spot["yaw"]), 1.0)
			if _spot["lie"]:
				global_position = at + Vector3(0, -0.28, 0)
			_rest_pose(_spot["anim"], _spot["lie"], 0.86 if _spot["lie"] else 0.0, 0.85)
			_timer = randf_range(25.0, 70.0)
	elif _timer <= 0.0:
		leave_spot()

func leave_spot() -> void:
	if _spot.is_empty():
		return
	_spot["by"] = ""
	_stand_up()
	if _spot["lie"]:
		global_position += Vector3(-1.5, 0, 0)
	_spot = {}
	_path.clear()

func place_at_random_spot() -> void:
	_spot = {}
	_routine(0.0)
	global_position = world.hq.global_position + _spot["pos"]
	if _spot["lie"]:
		leave_spot()
		_routine(0.0)
		global_position = world.hq.global_position + world.hq.gate_in

# --- fighting
func _fight(delta: float) -> bool:
	_shoot_in -= delta
	_reload -= delta
	_think -= delta
	if _think <= 0.0:
		_think = 0.3
		_target = mgr.threat_for(self)
	if _target == null or not _target.alive:
		_target = null
		return false
	if aboard:
		# Whoever is at the desk fires the gun on the roof (see Turret). Only with that empty does the guard
		# go out, and never against the horrors.
		if order in ["guard", "operate"] and cruiser.turret and not cruiser.turret.loaded() and not _target is Horror and _target.state == "raid" and warmth > 25.0 and mgr.can_arm():
			leave(delta)
			return true
		_target = null
		return false
	_stand_up()
	var d := global_position.distance_to(_target.global_position)
	if health < 30.0 and d > 3.5: # no use dying a hero
		_flee(delta, "badly_hurt")
		return true
	if weapon.is_empty():
		_flee(delta, "flee")
		return true
	var w: Dictionary = Weapons.DEF[weapon["id"]]
	if int(weapon["mag"]) <= 0 and _reload <= 0.0:
		var ammo: int = GameState.locker_ammo.get(w["ammo"], 0)
		if ammo <= 0:
			_flee(delta, "no_ammo")
			return true
		var take := mini(ammo, int(w["mag"]))
		GameState.locker_ammo[w["ammo"]] = ammo - take
		weapon["mag"] = take
		_reload = maxf(1.5, float(w["reload"])) * 1.25
		AudioManager.play_at("mag_in", global_position, -5.0, 25.0)
	if not carrying.is_empty():
		drop_load_here()
	if d < 5.0 and float(data["brave"]) < 0.95:
		var away := global_position + (global_position - _target.global_position).normalized() * 3.0
		var q := world.resolve_people(global_position, global_position + (away - global_position).limit_length(2.2 * delta), 0.24)
		q = cruiser.push_outside_hull(q)
		q.y = world.get_floor_height_for_player(q)
		global_position = q
	face(_target.global_position, delta * 8.0)
	play("idle")
	var eye := global_position + Vector3(0, 1.45, 0)
	var at := _target.centre()
	var clear := world.trace(eye, at) > 0.94
	if not clear:
		# Hold the aim for a moment in case it comes round the corner, then carry on.
		_blind += delta
		if _blind > 2.5:
			_target = null
			_think = 3.0
			_blind = 0.0
			return false
		return true
	_blind = 0.0
	if _reload <= 0.0 and _shoot_in <= 0.0 and d < float(w["range"]):
		var skill: float = minf(0.97, float(data["aim"]) + (trust - 40.0) * 0.002)
		_shoot_in = float(w["rate"]) + randf_range(0.35, 0.8) / skill
		if w["auto"]:
			_shoot_in = 0.12 if randf() < 0.72 else 0.9
		weapon["mag"] = int(weapon["mag"]) - 1
		var miss := deg_to_rad((1.0 - skill) * 5.0)
		var dir := (at - eye).normalized() + Vector3(randf_range(-miss, miss), randf_range(-miss, miss), randf_range(-miss, miss))
		_pose.kick = float(w["kick"])
		Combat.I.fire(weapon["id"], eye, dir.normalized(), _gun_node.global_transform * (w["muzzle"] as Vector3) if _gun_node else eye + dir.normalized() * 0.8, self)
	return true

func drop_load_here() -> void:
	# Keep it for later: the loot goes back on the list where it was found.
	for l in _sack:
		if not l.has("node"): # from our own stores
			var kind: PackedStringArray = str(l["type"]).split(":")
			if kind[0] == "weapon":
				GameState.armory[kind[1]] += 1
			continue
		l["taken"] = false
		l["claimed"] = false
		l["node"].visible = true
	_sack.clear()
	if _job.has("loot"):
		_job["loot"]["claimed"] = false
	_job = {}
	drop_load()

func _aim_pitch() -> float:
	if _target == null:
		return 0.0
	var v := _target.centre() - (global_position + Vector3(0, 1.42, 0))
	return atan2(v.y, Vector2(v.x, v.z).length())

func _flee(delta: float, line: String) -> void:
	if mgr.may_say(self, line, 8.0):
		say(line)
	if global_position.distance_to(cruiser.global_position) < 70.0:
		board(delta)
	else:
		go(mgr.player.global_position, true, delta, 1.5)

# --- living and working
func _live(delta: float) -> void:
	_check_needs()
	_mind_suit()
	if _seated and _need != "sleep" and (_need != "" or order != "dine"):
		_leave_table()
	if order != "dine" and _spot.has("by"):
		leave_spot()
	if _need != "":
		if _spot.has("by"):
			leave_spot()
		_satisfy(delta)
		return
	match order:
		"follow": _follow(delta)
		"wait": _wait(delta)
		"guard": _guard(delta)
		"load": _load(delta)
		"scavenge": _scavenge(delta)
		"drive": _drive(delta)
		"operate": _operate(delta)
		"dine": _dine(delta)
		"return": # to the truck, and wait there
			if aboard:
				order = "follow"
			else:
				board(delta)

## A flat suit goes on the rack to charge.
func _mind_suit() -> void:
	if not aboard:
		return
	if armored and suit_power < 15.0:
		set_armor(false)
		mgr.count_suits()
		speak("ขอถอดเกราะแขวนชาร์จก่อนนะ{p}")

## Sit down at the table and wait there: in the research centre while the player is about, otherwise in the truck.
func _dine(delta: float) -> void:
	if not aboard and GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and world.hq.near(global_position, 45.0) and Vector2(mgr.player.global_position.x, mgr.player.global_position.z).length() < 90.0:
		if _spot.is_empty() or not _spot.has("by"):
			var free := world.hq.spots.filter(func(s): return s["what"] == "กินข้าว" and s["by"] == "")
			if free.is_empty(): # somebody from the staff makes room
				for o in mgr.members:
					if not o.recruited and not o.puppet and o._spot.get("what", "") == "กินข้าว":
						o.leave_spot()
						return
				board(delta)
				return
			_spot = free[0]
			_spot["by"] = data["id"]
			_timer = INF
		_routine(delta)
		if _timer != INF: # on the chair: stay until told otherwise, and have a plate of something hot
			_timer = maxf(_timer, 30.0)
			hunger = minf(100.0, hunger + 2.0 * delta)
			stamina = minf(100.0, stamina + 0.5 * delta)
		return
	if _spot.has("by"):
		leave_spot()
	if not aboard:
		board(delta)
		return
	_to_table(delta)

func _to_table(delta: float) -> bool:
	if not _seated:
		var seats: Array = cruiser.plan["table"]
		var used := mgr.members.filter(func(o): return o != self and o.aboard and o.alive).map(func(o): return o.position)
		var k := 0
		for i in range(seats.size()):
			if not used.any(func(q): return q.distance_to(seats[i][0]) < 0.45):
				k = i
				break
		var side: Vector3 = cruiser.plan["by_table"]
		if not go(side, false, delta, 0.45):
			return false
		_seated = true
		lp = seats[k][0]
		position = lp
		_path.clear()
		_turn(seats[k][1], 1.0)
	play("sit")
	return true

func _leave_table() -> void:
	_seated = false
	lp = cruiser.plan["by_table"]
	position = lp
	_path.clear()
	play("idle")

func _check_needs() -> void:
	if _need != "" or not carrying.is_empty():
		return
	if not aboard:
		var alpha := Vector2(global_position.x, global_position.z).length() < 60.0
		if warmth < 28.0 or stamina < 14.0 or health < 28.0:
			# In a derelict building with the player: stay together unless it is really bad.
			if alpha and world.hq.near(global_position):
				return
			_need = "warm"
			say("cold" if warmth < 28.0 else ("wounded" if health < 28.0 else "sleepy"))
		return
	if task in ["repair", "cook"]:
		return
	if health < 55.0 and GameState.medkits > 0:
		_need = "heal"
		say("wounded")
	elif hunger < 32.0 and GameState.food > 0:
		_need = "eat"
		say("eat")
	elif hunger < 20.0 and mgr.may_say(self, "no_food", 60.0):
		say("no_food")
	elif stamina < 22.0:
		if order == "drive":
			say("drive_tired")
			mgr.driver_tired(self)
		else:
			say("sleepy")
		_need = "sleep"
	if _need != "":
		_timer = INF
		if task == "drive":
			cruiser.stop_autopilot()
			task = ""
			_stand_up()

func _satisfy(delta: float) -> void:
	if not aboard:
		_stand_up()
		board(delta)
		return
	match _need:
		"warm":
			if _at("stove", "idle", delta) and warmth > 72.0:
				_need = ""
				say("warm_again")
			elif stamina < 21.0 or (health < 54.0 and GameState.medkits > 0) or (hunger < 31.0 and GameState.food > 0):
				_need = "" # something else is more urgent
		"eat":
			if _at("cook", "work", delta):
				if _timer == INF:
					_timer = 7.0
				elif _timer <= 0.0:
					if GameState.food > 0:
						GameState.use_stock({"food": 1})
						hunger = minf(100.0, hunger + 50.0)
						stamina = minf(100.0, stamina + 18.0)
						warmth = minf(100.0, warmth + 18.0)
						AudioManager.play_sfx("eat", -10.0)
					_need = ""
		"heal":
			if _at("heal", "work", delta):
				if _timer == INF:
					_timer = 5.0
				elif _timer <= 0.0:
					if GameState.medkits > 0:
						GameState.use_stock({"medkits": 1})
						health = minf(100.0, health + maxf(50.0, 60.0 * mgr.best_heal()))
						say("healed")
					_need = ""
		"sleep":
			if _spare_bed:
				if _to_table(delta):
					stamina = minf(100.0, stamina + 1.5 * delta)
					if stamina > 80.0 or mgr.wake_all:
						_spare_bed = false
						_need = ""
						say("awake")
				return
			if _seated:
				_leave_table()
			var beside: Vector3 = cruiser.plan["beside_bed"]
			if _arrived(beside, 0.4) or _model.rotation.x != 0.0:
				if _model.rotation.x == 0.0:
					var beds: Array = cruiser.plan["beds"]
					if mgr.team().find(self) >= beds.size():
						_spare_bed = true # the bunks are taken: a nap at the table
						return
					var bed: Array = beds[maxi(0, mgr.team().find(self)) % beds.size()] # each has a bunk
					lp = bed[0]
					position = lp
					_turn(0.0, 1.0)
					_rest_pose("idle", true, bed[1])
				stamina = minf(100.0, stamina + 1.9 * delta)
				if warmth < 70.0: # under two blankets
					warmth += 1.4 * delta
				if stamina > 88.0 or (stamina > 45.0 and (hunger < 15.0 or mgr.wake_all)):
					_need = ""
					_stand_up()
					lp = beside
					position = lp
					_path.clear()
					say("awake")
			else:
				go(beside, false, delta, 0.3)
	if _need == "":
		_timer = 0.0

func _at(place: String, anim: String, delta: float) -> bool:
	return _sit(cruiser.plan[place][0], cruiser.plan[place][1], anim, delta)

func _sit(at: Vector3, facing: float, anim: String, delta: float) -> bool:
	if go(at, false, delta, 0.25):
		_turn(facing, delta * 8.0)
		play(anim)
		return true
	return false

func _cabin_life(delta: float) -> void:
	# Look out of the window, read the map, warm hands at the stove...
	if task in ["repair", "cook"]:
		_do_task(delta)
		return
	if mgr.wants_repair(self):
		return
	if _spot.is_empty() or _timer <= 0.0:
		var others: Array = mgr.members.filter(func(o): return o != self and o.aboard).map(func(o): return o._spot.get("pos"))
		var list := (cruiser.plan["spots"] as Array).filter(func(s): return not others.has(s["pos"]))
		_spot = list[randi() % list.size()].duplicate()
		_timer = randf_range(25.0, 60.0)
	_sit(_spot["pos"], _spot["yaw"], _spot["anim"], delta)

func _do_task(delta: float) -> void:
	if task == "repair":
		if _at("fix", "work", delta):
			if _job.is_empty():
				_job = {"left": 9.0 / float(data["fix"]) + 3.0, "clang": 0.0}
			_job["left"] -= delta
			_job["clang"] -= delta
			if _job["clang"] <= 0.0:
				_job["clang"] = 2.6
				AudioManager.play_sfx("repair", -14.0)
			if _job["left"] <= 0.0:
				_job = {}
				task = ""
				if mgr.finish_repair(self):
					say("repaired")
	elif task == "cook":
		if _at("cook", "work", delta):
			if _job.is_empty():
				_job = {"left": 6.0}
			_job["left"] -= delta
			if _job["left"] <= 0.0:
				_job = {}
				task = ""
				mgr.finish_cooking(self)

func _follow(delta: float) -> void:
	if GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE:
		if aboard:
			_cabin_life(delta)
		else:
			board(delta)
		return
	if aboard:
		if escort == STAYS:
			_cabin_life(delta)
		else:
			_go_out(delta, false)
		return
	# Back from wherever they were found or sent to: once at the truck, climb in and wait there.
	if escort == STAYS and mgr.away_from_base() and global_position.distance_to(cruiser.global_position) < 11.0:
		board(delta)
		return
	var p := mgr.player.global_position
	var gap := 1.9 + 0.9 * mgr.team().find(self)
	var d := Vector2(p.x - global_position.x, p.z - global_position.z).length()
	if d < gap and absf(p.y - global_position.y) < 1.0:
		if d < 0.9: # make way in narrow corridors
			var side := (global_position - p).normalized() * delta * 1.6
			var q := world.resolve_people(global_position, global_position + side, 0.24)
			global_position = cruiser.push_outside_hull(q)
		_crumb = -1
		if _anim != "talk" or _bubble_left <= 0.0:
			play("talk" if _bubble_left > 1.0 else "idle")
		face(p, delta * 2.5)
		return
	var run := d > 5.5
	if absf(p.y - global_position.y) < 0.7 and mgr.clear_walk(global_position, p):
		_crumb = -1
		_path = PackedVector3Array([p])
		_goal = p
		_walk(run, delta)
		return
	# Out of sight: follow the player's footprints.
	var c := mgr.next_crumb(global_position, _crumb)
	if c >= 0:
		_crumb = c
		var at: Vector3 = mgr.crumbs[c]["pos"]
		_path = PackedVector3Array([at])
		_goal = at
		_walk(run, delta)
	else:
		go(p, run, delta, gap)

func _operate(delta: float) -> void:
	# At the console: watch the cameras, keep the tank topped up, and get up to mend what breaks.
	if not aboard:
		board(delta)
		return
	if task in ["repair", "cook"]:
		_stand_up()
		_do_task(delta)
		return
	if mgr.wants_repair(self):
		_job = {}
		return
	var seat: Vector3 = cruiser.plan["console"]
	if GameState.at_desk or NetworkManager.friend_near(seat) != "" or mgr.members.any(func(o): return o != self and o.alive and o.aboard and o.position.distance_to(seat) < 0.4): # the chair is taken
		_cabin_life(delta)
		return
	if not go(seat + Vector3(0.10, 0, 0.55), false, delta, 0.75):
		return
	lp = seat
	position = lp
	_turn(-PI * 0.5, 1.0)
	play("sit")
	var gs := GameState
	if gs.fuel < 110.0 and gs.expedition_elapsed_sec > _pump_at:
		_pump_at = gs.expedition_elapsed_sec + 12.0
		if gs.reserve_fuel > 0.5:
			if gs.refuel_from_reserve():
				say("pumped")
		elif gs.fuel < 60.0 and mgr.may_say(self, "no_reserve", 150.0):
			say("no_reserve")
	var c: Dictionary = cruiser.control.fresh_contact()
	if not c.is_empty():
		var out := gs.player_mode == gs.PlayerMode.ON_FOOT_OUTSIDE
		var at: Vector3 = c["c"].global_position
		var away := at.distance_to(mgr.player.global_position)
		if out and away < 90.0:
			say("radar_out" if cruiser.control.radar else "camera_out", {"what": c["name"], "dir": mgr._dir_word(at), "far": "%.0f" % away})
		else:
			say("radar" if cruiser.control.radar else "camera", {"cam": c["dir"], "what": c["name"], "far": "%.0f" % c["far"]})

func _wait(delta: float) -> void:
	if aboard:
		_cabin_life(delta)
	else:
		play("talk" if _bubble_left > 1.0 else "idle")

func _guard(delta: float) -> void:
	# Look after the truck: at the desk with the cameras and the radar, mending what breaks,
	# and out with a gun only when something attacks it (see _fight).
	_operate(delta)

func _load(delta: float) -> void:
	# Warehouse -> cruiser hold, up to three things at a time.
	if _sack.size() >= GameState.MAX_CARRY or (aboard and not _sack.is_empty()):
		_bring_home(delta)
		return
	if aboard:
		_go_out(delta, true)
		return
	if _job.is_empty():
		_job = mgr.next_warehouse_load(_sack)
		if _job.is_empty():
			if not _sack.is_empty():
				_bring_home(delta)
				return
			say("loaded")
			order = "follow"
			return
	if go(_job["pos"], true, delta, 0.9):
		face(_job["pos"], 1.0)
		pick_up(_job["type"], _job["amount"], _job["label"])
		_sack.append({"type": _job["type"], "amount": _job["amount"], "label": _job["label"]})
		_job = {}

func _bring_home(delta: float) -> void:
	if not aboard:
		board(delta)
		return
	if go(cruiser.plan["hold"], false, delta, 0.35):
		var bits: Array[String] = []
		var stored: Array = []
		var full := false
		for l in (_sack if not _sack.is_empty() else [carrying]):
			if GameState.store_supply(l["type"], l["amount"]):
				bits.append(l["label"])
				stored.append(l)
			else: # too heavy: it stays where it was found
				full = true
				if l.has("node"):
					l["taken"] = false
					l["claimed"] = false
					l["node"].visible = true
		if not bits.is_empty():
			GameState.share_supplies(stored, ", ".join(bits))
			GameState.notify("%s ขน %s ขึ้นรถแล้ว" % [data["name"], ", ".join(bits)], "good")
		_sack.clear()
		world._sync_radar_static_data()
		drop_load()
		_job = {}
		if full:
			say("full")
			order = "follow"

func _scavenge(delta: float) -> void:
	if not carrying.is_empty():
		# Up to three things per trip while still warm and awake enough.
		if _job.is_empty() and not aboard and _sack.size() < 3 and warmth > 45.0 and stamina > 30.0 and world.building_at(global_position):
			_job = mgr.next_loot(self)
			if not _job.has("ruin"):
				_job = {}
		if _job.is_empty():
			_bring_home(delta)
			return
	if _job.is_empty():
		_job = mgr.next_loot(self)
		if _job.is_empty():
			say("scavenged" if mgr.found_something else "nothing")
			order = "follow"
			return
		mgr.found_something = true
	if aboard:
		_go_out(delta, true)
		return
	if go(_job["pos"], true, delta, 1.1):
		if _job.has("loot"):
			var l: Dictionary = _job["loot"]
			if l["taken"]:
				_job = {}
				return
			l["taken"] = true
			l["node"].visible = false
			_sack.append(l)
			pick_up(l["type"], l["amount"], l["label"])
			_job = {}
		else:
			_job["take"].call()
			_job = {}

func _drive(delta: float) -> void:
	if not aboard:
		board(delta)
		return
	if GameState.player_mode == GameState.PlayerMode.DRIVING:
		order = "follow"
		task = ""
		_stand_up()
		cruiser.stop_autopilot()
		return
	var seat: Vector3 = cruiser.plan["seat"]
	if task != "drive":
		if not NetworkManager.can_local_claim_driver():
			speak("%s ขับอยู่แล้วนี่{q}" % NetworkManager.driver_name)
			order = "follow"
			return
		if go(cruiser.plan["stand"], false, delta, 0.35):
			task = "drive"
			if NetworkManager.is_multiplayer:
				NetworkManager.claim_driver_seat()
			lp = seat
			position = lp
			_path.clear()
			cruiser.start_autopilot(self)
	else:
		lp = seat
		position = lp
		_turn(PI, 1.0)
		_model.position = Vector3(0, 0, 0.15) # on the front of the seat, at the wheel
		play("sit")

func stop_driving() -> void:
	if task == "drive":
		task = ""
		_stand_up()
		lp = cruiser.plan["stand"]
		position = lp
		_path.clear()
	if order == "drive":
		order = "follow"
