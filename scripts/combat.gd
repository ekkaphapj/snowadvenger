extends Node3D
class_name Combat
## Bullets, their effects, and the list of who can be attacked.

static var I: Combat

var world: AntarcticWorld
var cruiser: SnowCruiser
var player: PlayerController
var wildlife: Wildlife
var crew: CrewManager

var _fx: Array[Dictionary] = [] # {node, left, life, kind}
var _fx_next: int = 0
var _mats: Dictionary = {}

func _ready() -> void:
	I = self
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	var bar := BoxMesh.new()
	for k in [["flash", Color(1.0, 0.78, 0.35), 5.0], ["tracer", Color(1.0, 0.85, 0.5), 3.0], ["snow", Color(0.9, 0.94, 1.0), 0.0], ["blood", Color(0.30, 0.02, 0.02), 0.0], ["spark", Color(1.0, 0.7, 0.3), 3.0]]:
		var m := StandardMaterial3D.new()
		m.albedo_color = k[1]
		if k[2] > 0.0:
			m.emission_enabled = true
			m.emission = k[1]
			m.emission_energy_multiplier = k[2]
		_mats[k[0]] = m
	for i in range(28):
		var n := MeshInstance3D.new()
		n.mesh = bar if i < 8 else ball
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible = false
		add_child(n)
		_fx.append({"node": n, "left": 0.0, "life": 1.0, "size": Vector3.ONE, "vel": Vector3.ZERO})

func _process(delta: float) -> void:
	for f in _fx:
		if f["left"] <= 0.0:
			continue
		f["left"] -= delta
		var n: MeshInstance3D = f["node"]
		if f["left"] <= 0.0:
			n.visible = false
			continue
		if f["vel"] != Vector3.ZERO:
			f["vel"] += Vector3(0, -6.0, 0) * delta
			n.position += f["vel"] * delta
			n.scale = f["size"] * (f["left"] / f["life"])

func _spawn(kind: String, pos: Vector3, size: Vector3, life: float, vel: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var from := 0 if kind == "tracer" else 8
	var count := 8 if kind == "tracer" else 20
	_fx_next += 1
	var f := _fx[from + _fx_next % count]
	var n: MeshInstance3D = f["node"]
	n.material_override = _mats[kind]
	n.global_position = pos
	n.rotation = Vector3.ZERO
	n.scale = size
	n.visible = true
	f["left"] = life
	f["life"] = life
	f["size"] = size
	f["vel"] = vel
	return n

func warm_up(at: Vector3) -> void:
	for k in ["flash", "snow", "blood", "tracer"]:
		_spawn(k, at, Vector3.ONE * 0.3, 1.0)

## Fires one shot. `eye` is where the aim is judged from, `muzzle` where the flash appears.
func fire(id: String, eye: Vector3, dir: Vector3, muzzle: Vector3, shooter: Node, spread_mul: float = 1.0) -> bool:
	var w: Dictionary = Weapons.DEF[id]
	var hit_any := false
	var hits: Dictionary = {}
	for i in range(int(w["pellets"])):
		var s: float = deg_to_rad(float(w["spread"]) * spread_mul)
		var d := (dir + Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))).normalized()
		var far: float = w["range"]
		var target: Creature = null
		var best := far
		var mul := 1.0
		for c in wildlife.alive():
			var h: Vector2 = c.ray_hit(eye, d, best)
			if h.x >= 0.0 and h.x < best:
				best = h.x
				mul = h.y
				target = c
		var blocked := world.trace(eye, eye + d * best) * best
		if blocked < best - 0.15:
			target = null
			best = blocked
		var end := eye + d * best
		if target:
			hit_any = true
			var fall := clampf(1.25 - best / far * 0.7, 0.45, 1.0)
			hits[target] = float(hits.get(target, 0.0)) + float(w["dmg"]) * mul * fall
			for k in range(2):
				_spawn("blood", end, Vector3.ONE * randf_range(0.08, 0.18), 0.45, Vector3(randf_range(-1, 1), randf_range(0.6, 2.0), randf_range(-1, 1)) - d)
		elif best < far - 0.5:
			_spawn("snow", end - d * 0.05, Vector3.ONE * 0.16, 0.35, Vector3(0, 1.6, 0) - d * 0.8)
		if i < 3:
			var len := muzzle.distance_to(end)
			if len > 1.0:
				var t := _spawn("tracer", (muzzle + end) * 0.5, Vector3(0.018, 0.018, len * 0.8), 0.05)
				if absf(d.y) < 0.98:
					t.look_at(end, Vector3.UP)
				t.scale = Vector3(0.018, 0.018, len * 0.8)
	for c in hits:
		c.take_hit(hits[c], shooter)
	_spawn("flash", muzzle, Vector3.ONE * (0.16 if not w["two"] else 0.24), 0.05)
	var dist := player.global_position.distance_to(muzzle)
	AudioManager.play_shot(w["sfx"], dist)
	GameState.shot_fired.emit(muzzle)
	if SharedWorld.I:
		SharedWorld.I.shot(id, muzzle, dir)
	return hit_any

## Somebody else fired: what it looks and sounds like from here.
func show_shot(id: String, muzzle: Vector3, dir: Vector3) -> void:
	if not Weapons.DEF.has(id):
		return
	var w: Dictionary = Weapons.DEF[id]
	var far: float = w["range"]
	var len := maxf(1.0, world.trace(muzzle, muzzle + dir * far) * far)
	var t := _spawn("tracer", muzzle + dir * len * 0.5, Vector3(0.018, 0.018, len * 0.8), 0.05)
	if absf(dir.y) < 0.98:
		t.look_at(muzzle + dir * len, Vector3.UP)
	t.scale = Vector3(0.018, 0.018, len * 0.8)
	_spawn("flash", muzzle, Vector3.ONE * 0.22, 0.05)
	AudioManager.play_shot(w["sfx"], player.global_position.distance_to(muzzle))

## Everyone an animal could go for: [{pos, who}]. `who` is the player controller or a crew member.
func prey() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if GameState.phase == GameState.Phase.PLAYING and GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and GameState.crew_health > 0.0 and GameState.down_for <= 0.0:
		out.append({"pos": player.global_position, "who": player})
	if SharedWorld.I:
		for f in SharedWorld.I.friends():
			if not f.aboard and not f.down:
				out.append({"pos": f.global_position, "who": f})
	for n in crew.members:
		if not n.recruited and n.hideout.x != INF:
			continue # well hidden
		if n.alive and not n.aboard:
			out.append({"pos": n.global_position, "who": n})
	return out
