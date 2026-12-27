extends SkeletonModifier3D
class_name ArmPose
## Puts the hands on a gun or a crate after the walk animation has moved the body.

var arms: Array = []        # [upper, fore, hand] bone ids: right, left
var space: Node3D           # hand targets are given in this node's coordinates
var poles := [Vector3(-0.55, -1.0, -0.25), Vector3(0.55, -1.0, -0.25)] # where the elbows point
var right := Vector3.ZERO
var left := Vector3.ZERO
var weight: float = 0.0
var want: float = 0.0

func setup(names: Array, frame: Node3D) -> void:
	space = frame
	var sk := get_skeleton()
	for a in names:
		arms.append([sk.find_bone(a[0]), sk.find_bone(a[1]), sk.find_bone(a[2])])

func _process_modification_with_delta(delta: float) -> void:
	weight = move_toward(weight, want, delta * 6.0)
	if weight <= 0.01 or arms.is_empty():
		return
	var sk := get_skeleton()
	var to_sk := sk.global_transform.affine_inverse() * space.global_transform
	_reach(sk, arms[0], to_sk * right, to_sk.basis * poles[0])
	_reach(sk, arms[1], to_sk * left, to_sk.basis * poles[1])

func _reach(sk: Skeleton3D, ids: Array, goal: Vector3, pole: Vector3) -> void:
	if ids[0] < 0 or ids[1] < 0 or ids[2] < 0:
		return
	var up := sk.get_bone_global_pose(ids[0])
	var fo := sk.get_bone_global_pose(ids[1])
	var ha := sk.get_bone_global_pose(ids[2])
	goal = ha.origin.lerp(goal, weight)
	var l1 := up.origin.distance_to(fo.origin)
	var l2 := fo.origin.distance_to(ha.origin)
	var to := goal - up.origin
	var d := clampf(to.length(), absf(l1 - l2) * 1.02, (l1 + l2) * 0.995)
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
	sk.set_bone_global_pose(ids[1], fo)
