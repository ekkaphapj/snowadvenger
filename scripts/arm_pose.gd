extends SkeletonModifier3D
class_name ArmPose
## Holds things after the walk animation has moved the body: the shoulders turn, the gun comes up to the cheek,
## and the hands close around it. Everything is worked out in the model's own space (the people face +z).

const BOX := "box"
const WHEEL := "wheel"
# In the space of the steering wheel (its face towards +z): the hands at a quarter to three, thumbs on the spokes.
const RIM := [[Vector3(0.022, 0, 0.012), Vector3(-0.10, 0.10, -1), Vector3(-1, 0, -0.05)], [Vector3(-0.022, 0, 0.012), Vector3(0.10, 0.10, -1), Vector3(1, 0, -0.05)]]
# In the gun's space (barrel towards -z): palm centre, way the fingers point, way the palm faces.
const RIGHT := {
	"shotgun": [Vector3(0.029, 0.034, -0.074), Vector3(-0.10, -0.565, -0.825), Vector3(-1, 0, 0.10)],
	"rifle": [Vector3(0.029, 0.020, -0.014), Vector3(-0.10, -0.52, -0.85), Vector3(-1, 0, 0.10)],
	"carbine": [Vector3(0.026, 0.014, 0.010), Vector3(-0.10, -0.35, -0.94), Vector3(-1, 0, 0.10)],
	"hmg": [Vector3(0.026, 0.014, 0.010), Vector3(-0.10, -0.35, -0.94), Vector3(-1, 0, 0.10)],
	"fifty": [Vector3(0.026, 0.014, 0.010), Vector3(-0.10, -0.35, -0.94), Vector3(-1, 0, 0.10)],
	"launcher": [Vector3(0.026, 0.014, 0.010), Vector3(-0.10, -0.35, -0.94), Vector3(-1, 0, 0.10)],
	"pistol": [Vector3(0.024, 0.008, 0.012), Vector3(-0.10, -0.29, -0.95), Vector3(-1, 0, 0.10)],
	"knife": [Vector3(0.022, -0.002, 0.050), Vector3(-0.10, -0.98, 0.0), Vector3(-1, 0.10, 0)],
}
const LEFT := {
	"shotgun": [Vector3(0, 0.022, -0.42), Vector3(0.80, 0.10, -0.58), Vector3(-0.12, 1, 0)],
	"rifle": [Vector3(0, 0.022, -0.36), Vector3(0.80, 0.10, -0.58), Vector3(-0.12, 1, 0)],
	"carbine": [Vector3(0, 0.034, -0.29), Vector3(0.80, 0.10, -0.58), Vector3(-0.12, 1, 0)],
	"hmg": [Vector3(0, 0.034, -0.35), Vector3(0.80, 0.10, -0.58), Vector3(-0.12, 1, 0)],
	"fifty": [Vector3(0, 0.034, -0.38), Vector3(0.80, 0.10, -0.58), Vector3(-0.12, 1, 0)],
	"launcher": [Vector3(0, 0.030, -0.37), Vector3(0.80, 0.10, -0.58), Vector3(-0.12, 1, 0)],
	"pistol": [Vector3(-0.030, -0.016, -0.026), Vector3(0.42, -0.28, -0.86), Vector3(1, 0.10, 0.34)],
}

var wheel: Node3D           # the steering wheel; its "grip" says how far out and how high the hands are
var gun: Node3D             # moved along with the hands, a child of the model
var hold: String = ""       # "", BOX or a weapon
var aiming: bool = false
var pitch: float = 0.0      # up or down
var kick: float = 0.0       # 1 = the moment of a hard shot
var swing: float = 0.0      # 1..0 while a knife goes through the air
var busy: float = 0.0       # 0..1 through a reload

var _arms: Array = []       # [upper, fore, hand, finger, thumb] right, left
var _spine: Array[int] = []
var _head: int = -1
var _weight: float = 0.0
var _up: float = 0.0
var _last: String = ""

func setup() -> void:
	var sk := get_parent() as Skeleton3D # not in the scene yet, so get_skeleton() would say nothing
	for s in ["R", "L"]:
		_arms.append(["UpperArm", "Forearm", "Hand", "Finger1", "Finger0"].map(func(b): return sk.find_bone("Bip01 %s %s" % [s, b])))
	_spine = [sk.find_bone("Bip01 Spine1"), sk.find_bone("Bip01 Spine2")]
	_head = sk.find_bone("Bip01 Head")

func grip_basis(dir: Vector3) -> Basis:
	return Basis.looking_at(dir.normalized(), Vector3.UP)

func _process_modification_with_delta(delta: float) -> void:
	if hold != "":
		_last = hold
	kick = lerpf(kick, 0.0, minf(1.0, delta * 9.0))
	swing = move_toward(swing, 0.0, delta * 2.4)
	_weight = move_toward(_weight, 1.0 if hold != "" else 0.0, delta * 6.0)
	_up = move_toward(_up, 1.0 if aiming and busy <= 0.0 else 0.0, delta * 6.5)
	if _weight <= 0.01 or _arms.is_empty() or _last == "":
		return
	var sk := get_skeleton()
	if _last == BOX:
		_reach(sk, 0, Vector3(-0.24, 1.08, 0.42), Basis.IDENTITY, false, Vector3(-0.55, -1.0, -0.25), 0.0)
		_reach(sk, 1, Vector3(0.24, 1.08, 0.42), Basis.IDENTITY, false, Vector3(0.55, -1.0, -0.25), 0.0)
		return
	if _last == WHEEL:
		_drive(sk)
		return
	var u := smoothstep(0.0, 1.0, _up)
	var long: bool = Weapons.DEF[_last]["two"]
	var knife := _last == "knife"
	# The chest: the left shoulder comes forward behind a long gun, and the upper body leans into the shot.
	var turn := (lerpf(-0.10, -0.52, u) if long else (lerpf(0.10, 0.35, sin(swing * PI)) if knife else -0.06 * u)) * _weight
	var lean := (0.10 * u - pitch * 0.62 * u + 0.04 - kick * 0.10) * _weight
	var stoop := Basis(Vector3.UP, turn * 0.5) * Basis(Vector3.RIGHT, lean * 0.5)
	for b in _spine:
		var p := sk.get_bone_global_pose(b)
		p.basis = stoop * p.basis
		sk.set_bone_global_pose(b, p)
	var h := sk.get_bone_global_pose(_head)
	var look := Basis(Vector3.FORWARD, -0.20 * u) if long else Basis.IDENTITY # the cheek comes down to the stock
	h.basis = look * Basis(Vector3.UP, -turn) * Basis(Vector3.RIGHT, -lean - pitch * u * 0.8 + (0.12 * u if long else 0.0)) * h.basis
	sk.set_bone_global_pose(_head, h)

	# Where the gun is.
	var rs := sk.get_bone_global_pose(_arms[0][0]).origin
	var d: Dictionary = Weapons.DEF[_last]
	var fwd := Vector3(0, sin(pitch), cos(pitch))
	var above := Vector3(0, cos(pitch), -sin(pitch))
	var up_at: Vector3
	var low_at: Vector3
	var low_dir: Vector3
	if long:
		up_at = Vector3(rs.x + 0.095, rs.y + 0.055, rs.z + 0.045) + fwd * float(d["butt"]) + above * (0.115 - float(d["sight"]) + 0.02)
		low_at = Vector3(rs.x + 0.065, rs.y - 0.315, rs.z + 0.17)
		low_dir = Vector3(0.50, -0.42, 0.76)
	elif knife:
		var s := sin(swing * PI)
		up_at = Vector3(rs.x + 0.02 + s * 0.30, rs.y - 0.20 + s * 0.14, rs.z + 0.30 + s * 0.26)
		low_at = up_at
		fwd = Vector3(0.10 + s * 0.8, 0.42 - s * 0.30, 0.85).normalized()
		low_dir = fwd
	else:
		up_at = Vector3(rs.x + 0.17, rs.y + 0.045, rs.z + 0.08) + fwd * 0.44
		low_at = Vector3(rs.x + 0.13, rs.y - 0.30, rs.z + 0.30)
		low_dir = Vector3(0.10, -0.62, 0.78)
	var dir := (low_dir.normalized().slerp(fwd, u)).normalized()
	var at := low_at.lerp(up_at, u)
	if busy > 0.0: # tipped towards the eyes while the other hand works
		var k := sin(clampf(busy, 0.0, 1.0) * PI)
		dir = (dir + Vector3(0.10, 0.45, 0) * k).normalized()
		at += Vector3(0.05, 0.05, 0.04) * k
	at += -dir * kick * 0.045 + Vector3(0, 0.010 * kick, 0)
	var b := grip_basis((dir + Vector3(0, 0.10 * kick, 0)).normalized())
	if gun:
		gun.transform = Transform3D(b, at)
	_hand(sk, 0, RIGHT[_last], at, b, Vector3(-0.75, -0.80, -0.20).lerp(Vector3(-0.85, -0.62, 0.0), u if long else 0.0))
	if not knife:
		var g: Array = LEFT[_last]
		var c: Vector3 = g[0]
		if busy > 0.05 and busy < 0.95: # to the magazine, away with it and back
			c += Vector3(-0.02, -0.10 - 0.10 * absf(sin(busy * TAU)), 0.16 if long else 0.02)
		elif long: # as far along the fore-end as this arm can reach
			var ls := sk.get_bone_global_pose(_arms[1][0]).origin
			while c.z < -0.20 and (at + b * c).distance_to(ls) > 0.555:
				c.z += 0.02
		_hand(sk, 1, [c, g[1], g[2]], at, b, Vector3(0.45, -1.0, 0.10))

func _drive(sk: Skeleton3D) -> void:
	if not is_instance_valid(wheel) or not wheel.is_inside_tree():
		return
	var rim := (sk.global_transform.affine_inverse() * wheel.global_transform).orthonormalized()
	var grip: Vector2 = wheel.get_meta("grip", Vector2(0.19, 0.0))
	var at: Array[Vector3] = []
	var far := 0.0
	for side in range(2):
		at.append(rim * Vector3(grip.x * (1.0 - side * 2.0), grip.y, 0.0))
		var wrist: Vector3 = rim * (Vector3(grip.x * (1.0 - side * 2.0), grip.y, 0.0) + (RIM[side][0] as Vector3) + Vector3(0, 0, 0.074))
		far = maxf(far, sk.get_bone_global_pose(_arms[side][0]).origin.distance_to(wrist))
	# Lean forward as far as it takes to reach the wheel with bent elbows, and follow it a little with the shoulders.
	var lean := clampf((far - 0.46) / 0.42, 0.0, 0.42) * _weight
	var turn := clampf(wheel.rotation.z, -1.0, 1.0) * 0.10 * _weight
	var stoop := Basis(Vector3.UP, turn * 0.5) * Basis(Vector3.RIGHT, lean * 0.5)
	for b in _spine:
		var p := sk.get_bone_global_pose(b)
		p.basis = stoop * p.basis
		sk.set_bone_global_pose(b, p)
	var h := sk.get_bone_global_pose(_head)
	h.basis = Basis(Vector3.UP, turn * 1.5) * Basis(Vector3.RIGHT, -lean) * h.basis
	sk.set_bone_global_pose(_head, h)
	for side in range(2):
		_hand(sk, side, RIM[side], at[side], rim.basis, Vector3(-0.55 + side * 1.10, -1.0, -0.15))

func _hand(sk: Skeleton3D, side: int, g: Array, at: Vector3, b: Basis, pole: Vector3) -> void:
	var f: Vector3 = (b * (g[1] as Vector3)).normalized()
	var p: Vector3 = b * (g[2] as Vector3)
	p = (p - f * p.dot(f)).normalized()
	var palm: Vector3 = at + b * (g[0] as Vector3)
	_reach(sk, side, palm - f * 0.074 - p * 0.016, Basis(f, p, f.cross(p)), true, pole, 1.15)

func _reach(sk: Skeleton3D, side: int, goal: Vector3, turn: Basis, turned: bool, pole: Vector3, curl: float) -> void:
	var ids: Array = _arms[side]
	if ids[0] < 0 or ids[2] < 0:
		return
	var up := sk.get_bone_global_pose(ids[0])
	var fo := sk.get_bone_global_pose(ids[1])
	var ha := sk.get_bone_global_pose(ids[2])
	var free := ha.basis.get_rotation_quaternion()
	goal = ha.origin.lerp(goal, _weight)
	var l1 := up.origin.distance_to(fo.origin)
	var l2 := fo.origin.distance_to(ha.origin)
	var to := goal - up.origin
	var d := clampf(to.length(), absf(l1 - l2) * 1.02, (l1 + l2) * 0.998)
	var dir := to.normalized()
	pole = pole.normalized()
	pole = (pole - dir * pole.dot(dir)).normalized()
	var ca := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var elbow := up.origin + dir * l1 * ca + pole * l1 * sqrt(1.0 - ca * ca)
	var q := Quaternion((fo.origin - up.origin).normalized(), (elbow - up.origin).normalized())
	up.basis = Basis(q) * up.basis
	sk.set_bone_global_pose(ids[0], up)
	fo = sk.get_bone_global_pose(ids[1])
	ha = sk.get_bone_global_pose(ids[2])
	q = Quaternion((ha.origin - fo.origin).normalized(), (up.origin + dir * d - fo.origin).normalized())
	fo.basis = Basis(q) * fo.basis
	if turned:
		# Half of the wrist's roll happens in the forearm.
		var ax := (up.origin + dir * d - fo.origin).normalized()
		var have := fo.basis * (sk.get_bone_rest(ids[2]).basis.y)
		var want := turn.y
		have = (have - ax * have.dot(ax)).normalized()
		want = (want - ax * want.dot(ax)).normalized()
		fo.basis = Basis(ax, clampf(have.signed_angle_to(want, ax), -1.6, 1.6) * 0.5 * _weight) * fo.basis
	sk.set_bone_global_pose(ids[1], fo)
	if not turned:
		return
	ha = sk.get_bone_global_pose(ids[2])
	ha.basis = Basis(free.slerp(turn.get_rotation_quaternion(), _weight)).scaled(ha.basis.get_scale())
	sk.set_bone_global_pose(ids[2], ha)
	if ids[3] >= 0:
		var fi := sk.get_bone_global_pose(ids[3])
		fi.basis = Basis(turn.z, curl * _weight) * fi.basis
		sk.set_bone_global_pose(ids[3], fi)
