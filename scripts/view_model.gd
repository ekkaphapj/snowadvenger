extends Node3D
class_name ViewModel
## The weapon and the player's own arms in first person: sway, steps, recoil, aiming, reloading.

const SCALE := 0.72 # nearer and smaller: the same picture, but it does not reach through walls
# Where the grip is, seen from the eye: at the hip, and while running.
const HIP := {"shotgun": Vector3(0.115, -0.215, -0.33), "rifle": Vector3(0.115, -0.215, -0.31), "carbine": Vector3(0.105, -0.225, -0.32), "hmg": Vector3(0.115, -0.235, -0.32), "fifty": Vector3(0.125, -0.245, -0.30), "launcher": Vector3(0.115, -0.235, -0.34), "pistol": Vector3(0.075, -0.165, -0.46), "knife": Vector3(0.20, -0.20, -0.42)}

var id: String = ""
var aim: float = 0.0         # 0 at the hip, 1 through the sights
var reload_at: float = -1.0  # 0..1, or -1
var color: Color = Color.WHITE

var _models: Dictionary = {}
var _off: Vector3            # recoil, a damped spring
var _off_v: Vector3
var _rot: Vector3
var _rot_v: Vector3
var _lag: Vector2
var _step: float = 0.0
var _raise: float = 0.0      # 1 = just drawn
var _since: float = 9.0      # seconds after the last shot
var _slash: float = 0.0
var _side: float = 1.0
var _run: float = 0.0
var _block: float = 0.0

func _ready() -> void:
	scale = Vector3.ONE * SCALE

func paint(c: Color) -> void:
	color = c
	for m in _models.values():
		for n in ["ArmR", "ArmL"]:
			var a := m.get_node_or_null(n) as MeshInstance3D
			if a:
				a.material_override = Weapons.arms_material(c)

func take(new_id: String) -> void:
	if new_id == id:
		return
	if _models.has(id):
		_models[id].visible = false
	id = new_id
	reload_at = -1.0
	_raise = 1.0
	_since = 9.0
	_slash = 0.0
	if id == "":
		return
	prepare(id)
	_models[id].visible = true

func prepare(w: String) -> void:
	if not _models.has(w):
		_models[w] = Weapons.make_view(w, color)
		_models[w].visible = false
		add_child(_models[w])

func shot(k: float) -> void:
	_since = 0.0
	var soft := lerpf(1.0, 0.55, aim)
	_off_v += Vector3(randf_range(-0.12, 0.12) * k, 0.35 * k, 2.6 * k) * soft
	_rot_v += Vector3(5.2 * k, randf_range(-1.0, 1.0) * k, randf_range(-2.2, 2.2) * k) * soft

func slash() -> void:
	_slash = 1.0
	_side = -_side

func muzzle() -> Vector3:
	return global_transform * (Weapons.DEF[id]["muzzle"] as Vector3) if id != "" else global_position

func eject() -> Vector3:
	return global_transform * (Weapons.DEF[id]["eject"] as Vector3)

func scoped() -> bool:
	return id in ["rifle", "fifty"] and aim > 0.92 and _since > 0.10

func update(delta: float, look: Vector2, speed: float, sprinting: bool, blocked: float, empty: bool) -> void:
	visible = id != ""
	if not visible:
		return
	delta = minf(delta, 0.05)
	_since += delta
	_raise = move_toward(_raise, 0.0, delta * 3.2)
	_run = move_toward(_run, 1.0 if sprinting and speed > 1.0 and aim < 0.2 and reload_at < 0.0 else 0.0, delta * 4.5)
	_block = lerpf(_block, blocked, minf(1.0, delta * 9.0))
	for i in 2: # two small steps keep the springs steady at a low frame rate
		var h := delta * 0.5
		_off_v += (-_off * 260.0 - _off_v * 24.0) * h
		_off += _off_v * h
		_rot_v += (-_rot * 210.0 - _rot_v * 20.0) * h
		_rot += _rot_v * h
	_lag = _lag.lerp(look.limit_length(0.06), minf(1.0, delta * 10.0))
	_step += delta * speed * 1.75
	var calm := 1.0 - aim * 0.86
	var t := Time.get_ticks_msec() * 0.001
	var stride := clampf(speed / 4.0, 0.0, 1.4)
	var at: Vector3 = (HIP[id] as Vector3).lerp(Vector3(0, -float(Weapons.DEF[id]["sight"]) - (0.012 if id == "shotgun" else 0.0), -0.24 if id != "pistol" else -0.44), aim if id != "knife" else 0.0)
	var win := get_viewport().get_visible_rect().size
	if win.x < win.y: # an upright phone sees a narrow slice: hold everything further away
		at += Vector3(-at.x * 0.45, 0.02 * (1.0 - aim), lerpf(-0.24, -0.34, aim))
	var r := Vector3(0, 0.035, 0) * (1.0 - aim)
	at += Vector3(sin(_step) * 0.010, -absf(cos(_step)) * 0.012, 0) * stride * calm
	at += Vector3(sin(t * 0.9) * 0.0022, sin(t * 1.7) * 0.0032, 0) * calm
	r += Vector3(0, 0, sin(_step) * 0.014) * stride * calm
	at += Vector3(-_lag.x, _lag.y, 0) * 0.55 * calm
	r += Vector3(_lag.y * 1.3, -_lag.x * 1.6, -_lag.x * 2.0) * calm
	# Running: the gun across the chest. Close to a wall: pulled back and up.
	var long: bool = Weapons.DEF[id]["two"]
	at += (Vector3(-0.02, -0.03, 0.05) if long else Vector3(0, -0.06, 0.04)) * _run
	r += (Vector3(-0.20, 0.72, 0.22) if long else Vector3(-0.35, 0.15, 0)) * _run
	at += Vector3(0.0, -0.05, 0.16) * _block
	r += Vector3(0.75, 0.20, 0.0) * _block * (1.0 if long else 0.5)
	var e := _raise * _raise
	at += Vector3(0.05, -0.34, 0.05) * e
	r += Vector3(-0.9, 0.25, 0.3) * e
	var arm_r := Vector3.ZERO
	var arm_l := Vector3.ZERO
	var slide := Vector3.ZERO
	var mag := Vector3.ZERO
	var turn_r := Vector3.ZERO
	var spin := 0.0 # the drum
	match id:
		"shotgun":
			var k := _wave(_since, 0.26, 0.42, 0.50, 0.66)
			slide.z = 0.088 * k
			arm_l.z = 0.088 * k
			r += Vector3(0.05, 0, -0.10) * k
			at += Vector3(0, -0.012, 0.012) * k
			if reload_at >= 0.0:
				var s := sin(reload_at * PI)
				arm_l += Vector3(-0.02, -0.06 - 0.14 * (1.0 - s), 0.22)
		"rifle":
			var lift := _wave(_since, 0.36, 0.48, 0.86, 0.98)
			var back := _wave(_since, 0.48, 0.62, 0.72, 0.86)
			slide = Vector3(0, 0.008 * lift, 0.088 * back)
			arm_r = Vector3(0.030, 0.030, 0.0) * lift + Vector3(0, 0, 0.088) * back
			r += Vector3(0.05, 0.05, -0.16) * lift
			at += Vector3(-0.02, -0.02, 0.0) * lift
		"hmg":
			slide.z = 0.040 * _wave(_since, 0.0, 0.015, 0.03, 0.06)
		"fifty":
			slide.z = 0.075 * _wave(_since, 0.0, 0.03, 0.07, 0.16)
			r += Vector3(0.05, 0, 0) * _wave(_since, 0.0, 0.06, 0.12, 0.55)
		"launcher":
			if _since < 0.5:
				spin = -PI / 3.0 * (1.0 - _wave(_since, -1.0, -0.5, 0.06, 0.34))
		"carbine":
			slide.z = 0.045 * _wave(_since, 0.0, 0.015, 0.03, 0.06)
		"pistol":
			slide.z = 0.036 * (1.0 if empty and _since > 0.02 else _wave(_since, 0.0, 0.02, 0.045, 0.09))
		"knife":
			_slash = move_toward(_slash, 0.0, delta * 2.3)
			var w := 1.0 - _slash
			var cut := sin(clampf(w * 1.5, 0.0, 1.0) * PI) if _slash > 0.0 else 0.0
			var pull := _wave(w, 0.0, 0.14, 0.18, 0.40) if _slash > 0.0 else 0.0
			at += Vector3(-0.20 * _side, 0.10, -0.16) * cut + Vector3(0.10 * _side, 0.06, 0.08) * pull
			r += Vector3(0.10, 0.95 * _side, 1.1 * _side) * cut + Vector3(0.3, -0.5 * _side, 0) * pull
			r += Vector3(0.45, 0.42, -0.35)
	if reload_at >= 0.0 and id in ["pistol", "carbine", "rifle", "hmg", "fifty", "launcher"]:
		var a := reload_at
		var tip := _wave(a, 0.0, 0.14, 0.80, 0.98)
		r += Vector3(0.24, 0.10, -0.42) * tip
		at += Vector3(-0.03, 0.045, 0.02) * tip
		var to_mag: Vector3 = {"carbine": Vector3(0, -0.10, 0.15), "rifle": Vector3(0, -0.06, 0.20), "pistol": Vector3(0, -0.09, 0.03), "hmg": Vector3(0, -0.09, 0.21), "fifty": Vector3(0, -0.07, 0.25), "launcher": Vector3(0, -0.07, 0.21)}[id]
		arm_l = to_mag * _wave(a, 0.02, 0.14, 0.66, 0.82) + Vector3(-0.05, -0.34, 0.06) * _wave(a, 0.18, 0.34, 0.42, 0.58)
		if a > 0.16 and a < 0.62:
			mag = Vector3(-0.05, -0.34, 0.06) * _wave(a, 0.18, 0.34, 0.42, 0.58)
		if id != "rifle" and a > 0.70: # the bolt runs home
			slide.z = maxf(slide.z if id == "pistol" and a < 0.86 else 0.0, 0.0)
		r.x += 0.10 * _wave(a, 0.56, 0.60, 0.62, 0.70)
	r += _rot
	at += _off * 0.5
	position = at * SCALE
	rotation = r
	var m: Node3D = _models[id]
	m.visible = not scoped()
	_put(m, "Slide", slide, Vector3(0, 0, 0.9 * _wave(_since, 0.36, 0.48, 0.86, 0.98)) if id == "rifle" else Vector3.ZERO)
	_put(m, "Mag", mag, Vector3(0, 0, spin))
	_put(m, "ArmR", arm_r, turn_r)
	_put(m, "ArmL", arm_l, Vector3.ZERO)

func _put(m: Node3D, part: String, at: Vector3, turn: Vector3) -> void:
	var n := m.get_node_or_null(part) as Node3D
	if n:
		if turn.z != 0.0: # the bolt handle turns around the bolt
			var axis := Vector3(0, 0.081, 0)
			var b := Basis(Vector3.FORWARD, -turn.z)
			n.transform = Transform3D(b, axis - b * axis + at)
		else:
			n.transform = Transform3D(Basis.IDENTITY, at)

func _wave(x: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, x) * (1.0 - smoothstep(c, d, x))
