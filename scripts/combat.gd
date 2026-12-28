extends Node3D
class_name Combat
## Bullets, their effects, and the list of who can be attacked.

static var I: Combat

var world: AntarcticWorld
var cruiser: SnowCruiser
var player: PlayerController
var wildlife: Wildlife
var crew: CrewManager

var _fx: Array[Dictionary] = []  # {node, kind, left, life, size, vel, grow, col, spin}
var _next: Dictionary = {}
const POOL := {"tracer": 8, "chunk": 10, "puff": 14, "flash": 5, "shell": 8}
const COL := {"blood": Color(0.26, 0.02, 0.02), "snow": Color(0.93, 0.96, 1.0), "smoke": Color(0.62, 0.64, 0.68)}
const BRASS := Color(0.80, 0.58, 0.24)

func _ready() -> void:
	I = self
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	var quad := QuadMesh.new()
	var case := CylinderMesh.new()
	case.top_radius = 0.5
	case.bottom_radius = 0.5
	case.height = 1.0
	case.radial_segments = 8
	case.rings = 1
	var mesh := {"tracer": BoxMesh.new(), "chunk": ball, "puff": quad, "flash": quad, "shell": case}
	for kind in POOL:
		_next[kind] = 0
		for i in range(POOL[kind]):
			var m := StandardMaterial3D.new()
			match kind:
				"tracer":
					m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					m.albedo_color = Color(1.0, 0.86, 0.55)
				"shell":
					m.albedo_color = BRASS
					m.metallic = 0.9
					m.roughness = 0.35
				"puff", "flash":
					m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
					m.billboard_keep_scale = true
					m.albedo_texture = load("res://assets/life/%s.webp" % ("puff" if kind == "puff" or i == 4 else "muzzle_flash"))
					if kind == "flash":
						m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
						if i < 4: # one picture each
							m.uv1_scale = Vector3(0.25, 0.5, 1)
							m.uv1_offset = Vector3(0.25 * i, 0, 0)
			var n := MeshInstance3D.new()
			n.mesh = mesh[kind]
			n.material_override = m
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.visible = false
			add_child(n)
			_fx.append({"node": n, "mat": m, "kind": kind, "left": 0.0, "life": 1.0, "size": Vector3.ONE, "vel": Vector3.ZERO, "grow": 0.0, "col": Color.WHITE, "spin": Vector3.ZERO})

func _process(delta: float) -> void:
	for f in _fx:
		if f["left"] <= 0.0:
			continue
		f["left"] -= delta
		var n: MeshInstance3D = f["node"]
		if f["left"] <= 0.0:
			n.visible = false
			continue
		var part: float = f["left"] / f["life"]
		match f["kind"]:
			"chunk":
				f["vel"] += Vector3(0, -7.0, 0) * delta
				n.position += f["vel"] * delta
				n.scale = f["size"] * part
			"puff":
				f["vel"] *= 1.0 - minf(1.0, delta * 3.2)
				n.position += f["vel"] * delta
				n.scale = f["size"] * (1.0 + f["grow"] * (1.0 - part * part))
				var c: Color = f["col"]
				f["mat"].albedo_color = Color(c.r, c.g, c.b, c.a * part * part)
			"shell":
				f["vel"] += Vector3(0, -9.8, 0) * delta
				n.position += f["vel"] * delta
				n.rotation += f["spin"] * delta
				if n.position.y < f["grow"]: # the ground
					n.position.y = f["grow"]
					f["vel"] = Vector3(f["vel"].x * 0.3, -f["vel"].y * 0.25, f["vel"].z * 0.3)
					f["spin"] *= 0.3

func _spawn(kind: String, pos: Vector3, size: Vector3, life: float, vel: Vector3 = Vector3.ZERO, col: Color = Color.WHITE, grow: float = 0.0, pick: int = -1) -> MeshInstance3D:
	var first := 0
	for k in POOL:
		if k == kind:
			break
		first += POOL[k]
	if pick < 0:
		_next[kind] = (_next[kind] + 1) % (4 if kind == "flash" else int(POOL[kind]))
		pick = _next[kind]
	var f := _fx[first + pick]
	var n: MeshInstance3D = f["node"]
	n.global_position = pos
	n.rotation = Vector3.ZERO
	n.scale = size
	n.visible = true
	f["left"] = life
	f["life"] = life
	f["size"] = size
	f["vel"] = vel
	f["grow"] = grow
	f["col"] = col
	if kind != "shell" and kind != "tracer":
		f["mat"].albedo_color = col
	return n

func _light() -> float:
	# Dust and smoke are drawn without lighting, so they are dimmed by hand at night and indoors.
	return clampf(0.16 + world.sun_light.light_energy * 0.60, 0.16, 0.95) if not (GameState.in_ruin or GameState.in_hq) else 0.42

func _puff(kind: String, pos: Vector3, size: float, life: float, vel: Vector3, alpha: float, grow: float) -> void:
	var c: Color = COL[kind] * _light()
	c.a = alpha
	_spawn("puff", pos, Vector3.ONE * size, life, vel, c, grow)

func _tracer(from: Vector3, to: Vector3) -> void:
	var len := from.distance_to(to)
	if len < 2.0:
		return
	var dir := (to - from) / len
	var part := minf(len * 0.6, 9.0) # a streak on its way, not a beam
	var at := from + dir * (part * 0.5 + randf() * (len - part))
	var t := _spawn("tracer", at, Vector3(0.012, 0.012, part), 0.045)
	if absf(dir.y) < 0.98:
		t.look_at(to, Vector3.UP)
	t.scale = Vector3(0.012, 0.012, part)

func _blast(id: String, muzzle: Vector3, dir: Vector3, first: bool) -> void:
	var big := {"shotgun": 1.25, "rifle": 1.15, "carbine": 0.80, "pistol": 0.62}.get(id, 0.8) as float
	var near := 0.55 if first else 1.0 # so close to the eye
	_spawn("flash", muzzle + dir * 0.05, Vector3.ONE * randf_range(0.42, 0.56) * big * near, 0.05, Vector3.ZERO, Color(1.0, 0.86, 0.62))
	_spawn("flash", muzzle + dir * 0.1, Vector3.ONE * 1.5 * big * near, 0.05, Vector3.ZERO, Color(0.55, 0.32, 0.12), 0.0, 4)
	_puff("smoke", muzzle + dir * 0.22, 0.13 * big, 0.55, dir * 1.7 + Vector3(0, 0.25, 0), 0.34, 2.6)
	if id != "carbine" or randf() < 0.4:
		_puff("smoke", muzzle + dir * 0.45, 0.17 * big, 0.95, dir * 1.0 + Vector3(randf_range(-0.2, 0.2), 0.35, 0), 0.22, 2.8)

## The empty case jumps out to the right.
func drop_case(id: String, at: Vector3, right: Vector3) -> void:
	var size: Vector3 = {"shotgun": Vector3(0.020, 0.062, 0.020), "rifle": Vector3(0.012, 0.052, 0.012), "carbine": Vector3(0.0095, 0.043, 0.0095), "pistol": Vector3(0.0115, 0.022, 0.0115)}[id]
	var n := _spawn("shell", at, size, 1.6, right * randf_range(1.6, 2.4) + right.cross(Vector3.UP) * -randf_range(0.5, 1.1) + Vector3(0, randf_range(1.2, 1.9), 0), Color.WHITE, world.get_floor_height_for_player(at) + 0.02)
	var i := n.get_index()
	_fx[i]["spin"] = Vector3(randf_range(-22, 22), randf_range(-9, 9), randf_range(-22, 22))
	_fx[i]["mat"].albedo_color = Color(0.62, 0.05, 0.04) if id == "shotgun" else BRASS
	_fx[i]["mat"].metallic = 0.1 if id == "shotgun" else 0.9

func warm_up(at: Vector3) -> void:
	_spawn("tracer", at, Vector3.ONE * 0.1, 1.0)
	_spawn("chunk", at, Vector3.ONE * 0.1, 1.0, Vector3.ZERO, COL["blood"])
	_spawn("shell", at, Vector3.ONE * 0.1, 1.0)
	_spawn("puff", at, Vector3.ONE * 0.3, 1.0)
	_spawn("flash", at, Vector3.ONE * 0.3, 1.0)

## A cut or a thrust with the knife: the nearest animal in front of the hand.
func stab(eye: Vector3, dir: Vector3, shooter: Node3D) -> bool:
	var w: Dictionary = Weapons.DEF["knife"]
	var best: Creature = null
	var near: float = w["range"]
	for c in wildlife.alive():
		var to := c.centre() - eye
		var h := c.ray_hit(eye, dir, near)
		var gap: float = h.x if h.x >= 0.0 else to.length() - 1.0 * c.scale.x
		if gap < near and (h.x >= 0.0 or dir.angle_to(to) < 0.75):
			near = gap
			best = c
	if best == null or world.trace(eye, eye + dir * near) < 0.9:
		return false
	var at := eye + dir * maxf(near, 0.7)
	for k in range(3):
		_spawn("chunk", at, Vector3.ONE * randf_range(0.03, 0.07), 0.45, Vector3(randf_range(-1.4, 1.4), randf_range(0.4, 1.8), randf_range(-1.4, 1.4)), COL["blood"])
	AudioManager.play_sfx("knife_hit", -4.0, randf_range(0.94, 1.06))
	best.take_hit(float(w["dmg"]), shooter)
	return true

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
			if i < 3:
				_puff("blood", end, 0.16, 0.40, -d * 0.7 + Vector3(0, 0.4, 0), 0.75, 1.6)
				_spawn("chunk", end, Vector3.ONE * randf_range(0.03, 0.08), 0.45, Vector3(randf_range(-1, 1), randf_range(0.6, 2.0), randf_range(-1, 1)) - d, COL["blood"])
		elif best < far - 0.5 and i < 4:
			_puff("snow", end - d * 0.05, 0.22, 0.75, Vector3(randf_range(-0.3, 0.3), 1.7, randf_range(-0.3, 0.3)) - d * 0.6, 0.85, 2.4)
			_spawn("chunk", end - d * 0.05, Vector3.ONE * randf_range(0.02, 0.06), 0.55, Vector3(randf_range(-1, 1), randf_range(1.6, 3.0), randf_range(-1, 1)) - d, COL["snow"])
		if i < 3:
			_tracer(muzzle, end)
	for c in hits:
		c.take_hit(hits[c], shooter)
	_blast(id, muzzle, dir, shooter == player and GameState.camera_view == GameState.CameraView.FIRST_PERSON)
	var dist := player.global_position.distance_to(muzzle)
	AudioManager.play_shot(w["sfx"], dist)
	GameState.shot_fired.emit(muzzle)
	if SharedWorld.I:
		SharedWorld.I.shot(id, muzzle, dir)
	return hit_any

## Somebody else fired: what it looks and sounds like from here.
func show_shot(id: String, muzzle: Vector3, dir: Vector3) -> void:
	if not Weapons.DEF.has(id) or id == "knife":
		return
	var w: Dictionary = Weapons.DEF[id]
	var far: float = w["range"]
	var len := maxf(1.0, world.trace(muzzle, muzzle + dir * far) * far)
	_tracer(muzzle, muzzle + dir * len)
	_blast(id, muzzle, dir, false)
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
