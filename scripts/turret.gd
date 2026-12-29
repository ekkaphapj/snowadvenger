class_name Turret
extends Node3D
## The gun on the roof. Two weapons on one mount: a heavy machine gun for whatever is close, and a cannon
## for single aimed shots far away. Whoever sits in the control room (or the driver) aims it through GunView;
## a companion on duty at the desk fires it to protect the truck and the people outside.
## Only one player can hold it at a time; the others see where it points and what it does.

const LOW := deg_to_rad(-78.0)
const HIGH := deg_to_rad(48.0)
const COOL := 0.30      # heat lost per second
const WARM := 0.021     # heat gained per shot

var cruiser: SnowCruiser
var mode: String = "mg"      # or "cannon"
var aim_yaw: float = 0.0     # relative to the truck, 0 = straight ahead
var aim_pitch: float = 0.0
var heat: float = 0.0
var jammed: bool = false     # too hot, wait
var loading: float = 0.0     # seconds until the next shell is in
var auto_on: bool = true
var cam: Camera3D
var target: Creature         # under the sights
var zoomed: bool = false

var _head: Node3D
var _gun: Node3D
var _next: float = 0.0
var _kick: float = 0.0
var _friend: String = ""
var _friend_at: int = -100000
var _tell_in: float = 0.0
var _spent: Dictionary = {}
var _spent_in: float = 0.0
var _mark: Creature          # what the companion is shooting at
var _look_in: float = 0.0
var _burst: float = 0.0
var _said: float = -100.0

func _ready() -> void:
	var n: Node3D = (load("res://assets/life/turret.glb") as PackedScene).instantiate()
	add_child(n)
	_head = n.find_child("Head", true, false)
	_gun = n.find_child("Gun", true, false)
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.metallic = 0.45
		m.roughness = 0.45
		mi.material_override = m
	cam = Camera3D.new()
	cam.near = 0.12
	cam.far = 900.0
	cam.top_level = true
	add_child(cam)

func reset() -> void:
	aim_yaw = 0.0
	aim_pitch = 0.0
	heat = 0.0
	jammed = false
	loading = 0.0
	mode = "mg"
	auto_on = true
	_mark = null
	_friend = ""
	_friend_at = -100000

# ------------------------------------------------------------------ who holds it
func friend_name() -> String:
	if Time.get_ticks_msec() - _friend_at > 1600:
		return ""
	for p in NetworkManager.remote_players:
		if str(p.get("player_id", "")) == _friend:
			return str(p.get("name", "เพื่อน"))
	return ""

func friend_aims(from: String, y: float, p: float, companion: bool = false) -> void:
	if companion: # a friend's companion: any player may take over
		if not GameState.gunning:
			aim_yaw = y
			aim_pitch = p
		return
	_friend = from
	_friend_at = Time.get_ticks_msec()
	aim_yaw = y
	aim_pitch = p

# ------------------------------------------------------------------ geometry
func _basis_of(y: float, p: float) -> Basis:
	return global_basis.orthonormalized() * Basis(Vector3.UP, y) * Basis(Vector3.RIGHT, p)

func direction() -> Vector3:
	return -_basis_of(aim_yaw, aim_pitch).z

func muzzle() -> Vector3:
	return _gun.to_global(Vector3(0.10, -0.01, -2.62) if mode == "cannon" else Vector3(-0.155, 0.045, -1.9))

## Looking steeply down, the sight slides out to the edge of the roof: there is no blind spot beside the truck.
func eye() -> Vector3:
	var pivot := global_position + global_basis.y.normalized() * 1.62
	var d := Vector2(-sin(aim_yaw), -cos(aim_yaw))
	var edge := 30.0
	if absf(d.x) > 0.001:
		edge = minf(edge, (2.7 + position.x * signf(-d.x)) / absf(d.x))
	if absf(d.y) > 0.001:
		edge = minf(edge, ((position.z + 8.4) if d.y < 0.0 else (10.4 - position.z)) / absf(d.y))
	var clear := -atan2(1.35, edge)
	var out := smoothstep(0.0, 1.0, clampf((clear - aim_pitch) / 0.28, 0.0, 1.0)) * edge
	var side := _basis_of(aim_yaw, 0.0)
	return pivot - side.z * (out - 0.30) - side.x * 0.34

func sight() -> void:
	var b := _basis_of(aim_yaw, aim_pitch)
	cam.global_transform = Transform3D(b, eye())
	var want := (9.0 if zoomed else 26.0) if mode == "cannon" else (36.0 if zoomed else 66.0)
	cam.fov = lerpf(cam.fov, want, 0.25)

func turn(by: Vector2) -> void:
	aim_yaw = wrapf(aim_yaw - by.x, -PI, PI)
	aim_pitch = clampf(aim_pitch - by.y, LOW, HIGH)

# ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	_next = maxf(0.0, _next - delta)
	loading = maxf(0.0, loading - delta)
	heat = maxf(0.0, heat - COOL * delta)
	if jammed and heat <= 0.02:
		jammed = false
	_kick = lerpf(_kick, 0.0, minf(1.0, delta * 9.0))
	_head.rotation.y = lerp_angle(_head.rotation.y, aim_yaw, minf(1.0, delta * 14.0))
	_gun.rotation.x = lerp_angle(_gun.rotation.x, clampf(aim_pitch, deg_to_rad(-24.0), HIGH), minf(1.0, delta * 14.0))
	_gun.position.z = _kick * 0.30
	if GameState.phase != GameState.Phase.PLAYING:
		return
	_report(delta)
	if GameState.gunning:
		sight()
		_find()
		_tell_in -= delta
		if _tell_in <= 0.0:
			_tell_in = 0.2
			NetworkManager.tell({"e": "gun", "y": snappedf(aim_yaw, 0.01), "p": snappedf(aim_pitch, 0.01)})
	elif friend_name() == "":
		_auto(delta)

func _find() -> void:
	target = null
	var from := cam.global_position
	var dir := direction()
	var limit := deg_to_rad(4.5 if GameState.mobile_controls_enabled else 0.8)
	if zoomed or mode == "cannon":
		limit *= 0.5
	for c in Combat.I.wildlife.alive():
		if c is Horror and (c as Horror).hidden_away():
			continue
		var h := c.ray_hit(from, dir, 460.0)
		var to := c.centre() - from
		var off := 0.0 if h.x >= 0.0 else maxf(0.0, dir.angle_to(to) - atan2(0.8 * c.scale.x, to.length()))
		if off < limit:
			limit = off
			target = c

## Fires if it can. Returns whether a round left the barrel.
func shoot(who: Node, dir: Vector3 = Vector3.ZERO, spread: float = 1.0) -> bool:
	var w: Dictionary = Weapons.DEF[mode]
	var k := "mg" if mode == "mg" else "shell"
	if _next > 0.0 or jammed or loading > 0.0:
		return false
	if int(GameState.rounds.get(k, 0)) <= 0:
		AudioManager.play_sfx("dry", -6.0)
		_next = 0.5
		return false
	_spend(k, 1)
	_next = float(w["rate"])
	var from := eye()
	if dir == Vector3.ZERO:
		dir = direction()
		if target and GameState.mobile_controls_enabled: # a thumb is not a mouse
			dir = (target.centre() - from).normalized()
	Combat.I.fire(mode, from, dir, muzzle(), who, spread)
	_kick = maxf(_kick, 1.0 if mode == "cannon" else 0.22)
	if mode == "mg":
		heat += WARM
		if heat >= 1.0:
			jammed = true
			AudioManager.play_sfx("dry", 0.0, 0.7)
	else:
		loading = float(w["rate"])
		Combat.I.shake(cruiser.global_position, 0.35)
		get_tree().create_timer(1.0).timeout.connect(func(): AudioManager.play_sfx("shell_load", -9.0))
	return true

# ------------------------------------------------------------------ ammunition, the same number for everybody aboard
func _spend(k: String, n: int) -> void:
	GameState.rounds[k] = maxi(0, int(GameState.rounds[k]) - n)
	_spent[k] = int(_spent.get(k, 0)) - n

func _report(delta: float) -> void:
	_spent_in -= delta
	if _spent.is_empty() or _spent_in > 0.0:
		return
	_spent_in = 0.6
	_spent["e"] = "rounds"
	NetworkManager.tell(_spent)
	_spent = {}

# ------------------------------------------------------------------ the companion at the desk
func gunner() -> CrewMember:
	var op := cruiser.control.operator() if cruiser.control else null
	return op if op and not op.puppet and op.position.distance_to(cruiser.plan["console"]) < 0.5 else null

## Is there something to fire, and may the operator use it?
func loaded() -> bool:
	return auto_on and int(GameState.rounds.get("mg", 0)) + int(GameState.rounds.get("shell", 0)) > 0

func _auto(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.35
		var who := gunner()
		_mark = _choose() if who and auto_on and int(GameState.rounds["mg"]) + int(GameState.rounds["shell"]) > 0 else null
	if _mark == null or not _mark.alive or _mark is Horror and (_mark as Horror).hidden_away():
		_mark = null
		_burst = 0.0
		return
	var who := gunner()
	if who == null:
		return
	var big := float(_mark.info["hp"]) > 600.0 and _mark.hp > 260.0 and _mark.global_position.distance_to(cruiser.global_position) > 13.0
	for q in Combat.I.prey():
		if (q["pos"] as Vector3).distance_to(_mark.centre()) < 9.0:
			big = false # too close to one of ours for a shell
	mode = "cannon" if big and int(GameState.rounds["shell"]) > 0 or int(GameState.rounds["mg"]) <= 0 else "mg"
	if loading > 0.0 and mode == "cannon" and int(GameState.rounds["mg"]) > 0:
		mode = "mg"
		loading = maxf(0.0, loading) # the shell is loaded while the machine gun works
	var from := eye()
	var want := (_mark.centre() - from).normalized()
	var l := global_basis.orthonormalized().inverse() * want
	var y := atan2(-l.x, -l.z)
	var p := asin(clampf(l.y, -1.0, 1.0))
	aim_yaw = wrapf(rotate_toward(aim_yaw, y, delta * 2.6), -PI, PI)
	aim_pitch = clampf(move_toward(aim_pitch, p, delta * 1.8), LOW, HIGH)
	_tell_in -= delta
	if _tell_in <= 0.0:
		_tell_in = 0.25
		NetworkManager.tell({"e": "gun", "y": snappedf(aim_yaw, 0.01), "p": snappedf(aim_pitch, 0.01), "n": 1})
	if absf(angle_difference(aim_yaw, y)) > 0.05 or absf(aim_pitch - p) > 0.05:
		return
	if _in_the_way(from, want, from.distance_to(_mark.centre())):
		return
	_burst += delta
	if mode == "mg" and fmod(_burst, 1.5) > 0.85: # short bursts
		return
	var skill: float = clampf(float(who.data["aim"]), 0.3, 1.0)
	var was := loading
	if mode == "mg":
		loading = 0.0
	if shoot(who, want, 1.0 + (1.0 - skill) * 3.5) and GameState.expedition_elapsed_sec - _said > 25.0:
		_said = GameState.expedition_elapsed_sec
		who.speak("ป้อมปืนยิงคุ้มกันให้แล้ว! อย่าขวางแนวปืนนะ")
	if mode == "mg":
		loading = was

## Whatever threatens somebody most, within sight.
func _choose() -> Creature:
	var best: Creature = null
	var bd := 1.0e9
	var people := Combat.I.prey()
	for c in Combat.I.wildlife.alive():
		if c.kind == "mammoth" and c.state != "hunt" or not c.state in (["hunt", "raid", "stalk", "flee", "warn"] if c is Horror else ["hunt", "raid"]) or c.home != null or c is Horror and (c as Horror).hidden_away():
			continue
		var d := c.global_position.distance_to(cruiser.global_position)
		if d > 150.0:
			continue
		for p in people:
			d = minf(d, (p["pos"] as Vector3).distance_to(c.global_position))
		if d < bd and Combat.I.world.trace(eye(), c.centre(), true) > 0.95:
			bd = d
			best = c
	return best

func _in_the_way(from: Vector3, dir: Vector3, far: float) -> bool:
	for p in Combat.I.prey():
		var to: Vector3 = p["pos"] + Vector3(0, 1.0, 0) - from
		var along := to.dot(dir)
		if along > 0.0 and along < far + 3.0 and (to - dir * along).length() < (1.4 if mode == "mg" else 2.0):
			return true
		if mode == "cannon" and to.distance_to(dir * far) < 7.5:
			return true
	return false
