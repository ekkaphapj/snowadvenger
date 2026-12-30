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
const POOL := {"tracer": 8, "chunk": 16, "puff": 30, "flash": 5, "shell": 8}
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
	_quake(delta)
	_move_spikes(delta)
	_move_webs(delta)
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
	var big := {"shotgun": 1.25, "rifle": 1.15, "carbine": 0.80, "pistol": 0.62, "mg": 1.9, "cannon": 3.4, "fifty": 1.9, "launcher": 0.9, "hmg": 1.05}.get(id, 0.8) as float
	var near := 0.55 if first else 1.0 # so close to the eye
	_spawn("flash", muzzle + dir * 0.05, Vector3.ONE * randf_range(0.42, 0.56) * big * near, 0.05, Vector3.ZERO, Color(1.0, 0.86, 0.62))
	_spawn("flash", muzzle + dir * 0.1, Vector3.ONE * 1.5 * big * near, 0.05, Vector3.ZERO, Color(0.55, 0.32, 0.12), 0.0, 4)
	_puff("smoke", muzzle + dir * 0.22, 0.13 * big, 0.55, dir * 1.7 + Vector3(0, 0.25, 0), 0.34, 2.6)
	if not id in ["carbine", "hmg", "mg"] or randf() < 0.4:
		_puff("smoke", muzzle + dir * 0.45, 0.17 * big, 0.95, dir * 1.0 + Vector3(randf_range(-0.2, 0.2), 0.35, 0), 0.22, 2.8)

## The empty case jumps out to the right.
func drop_case(id: String, at: Vector3, right: Vector3) -> void:
	var size: Vector3 = {"shotgun": Vector3(0.020, 0.062, 0.020), "rifle": Vector3(0.012, 0.052, 0.012), "carbine": Vector3(0.0095, 0.043, 0.0095), "pistol": Vector3(0.0115, 0.022, 0.0115), "fifty": Vector3(0.021, 0.10, 0.021), "launcher": Vector3(0.040, 0.05, 0.040), "hmg": Vector3(0.012, 0.050, 0.012)}[id]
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
		var blocked := (_ground(eye, d, best) if far > 200.0 or w.has("blast") else 1.0) * best
		blocked = minf(blocked, world.trace(eye, eye + d * best) * best)
		if blocked < best - 0.15:
			target = null
			best = blocked
		var egg := Missions.I.egg_on_ray(eye, d, best) if Missions.I else Vector2(best, -1)
		if egg.y >= 0.0:
			target = null
			best = egg.x
			Missions.I.part_done("nest", int(egg.y))
		var knot := Depths.I.node_on_ray(eye, d, best) if Depths.I else Vector2(best, -1)
		if knot.y >= 0.0:
			target = null
			best = knot.x
			hit_any = true
			Depths.I.hit_node(int(knot.y), float(w["dmg"]))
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
		if w.has("blast"):
			explode(end, float(w["blast"][0]), float(w["blast"][1]), shooter, target)
	for c in hits:
		c.take_hit(hits[c], shooter)
	_blast(id, muzzle, dir, shooter == player and GameState.camera_view == GameState.CameraView.FIRST_PERSON)
	var dist := player.global_position.distance_to(muzzle)
	AudioManager.play_shot(w["sfx"], dist)
	GameState.shot_fired.emit(muzzle)
	if SharedWorld.I:
		SharedWorld.I.shot(id, muzzle, dir)
	return hit_any

# How far along the ray (0..1) the snow is met.
func _ground(from: Vector3, dir: Vector3, far: float) -> float:
	var step := clampf(far / 90.0, 1.0, 4.0)
	var t := step
	while t < far:
		var p := from + dir * t
		if p.y < world.get_terrain_height(p.x, p.z) and world.building_at(p) == null:
			var a := t - step
			for i in range(5):
				var m := (a + t) * 0.5
				var q := from + dir * m
				if q.y < world.get_terrain_height(q.x, q.z):
					t = m
				else:
					a = m
			return a / far
		t += step
	return 1.0

# ------------------------------------------------------------------ big things
func explosion(at: Vector3, r: float) -> void:
	_spawn("flash", at + Vector3(0, 0.6, 0), Vector3.ONE * r * 1.5, 0.09, Vector3.ZERO, Color(1.0, 0.84, 0.55))
	_spawn("flash", at + Vector3(0, 0.8, 0), Vector3.ONE * r * 3.4, 0.12, Vector3.ZERO, Color(0.8, 0.42, 0.14), 0.0, 4)
	for i in range(7):
		var v := Vector3(randf_range(-1, 1), randf_range(0.5, 1.6), randf_range(-1, 1)) * r * 0.9
		_puff("snow" if i % 2 else "smoke", at + v * 0.2, r * 0.42, randf_range(1.0, 1.7), v, 0.85, 1.9)
	for i in range(8):
		_spawn("chunk", at, Vector3.ONE * randf_range(0.08, 0.22), randf_range(0.7, 1.1), Vector3(randf_range(-1, 1), randf_range(0.8, 2.0), randf_range(-1, 1)) * 6.0, COL["snow"])
	var d := player.global_position.distance_to(at)
	AudioManager.play_sfx("blast", 1.0 - d * 0.055, randf_range(0.92, 1.08))
	shake(at, 0.2 + r * 0.06)

func explode(at: Vector3, r: float, dmg: float, shooter: Node, struck: Creature = null) -> void:
	explosion(at, r)
	if Missions.I:
		Missions.I.eggs_near(at, r)
	if Depths.I:
		Depths.I.nodes_near(at, r, dmg)
	for c in wildlife.alive():
		if c == struck:
			continue
		var gap := maxf(0.0, c.centre().distance_to(at) - 1.0 * c.scale.x)
		if gap < r and not (c is Horror and (c as Horror).hidden_away()):
			c.take_hit(dmg * (1.0 - gap / r * 0.75), shooter)

func burst_snow(at: Vector3, size: float, small: bool = false) -> void:
	for i in range(1 if small else 7):
		var v := Vector3(randf_range(-1, 1), randf_range(0.8, 2.0), randf_range(-1, 1)) * (0.5 if small else size)
		_puff("snow", at + v * 0.25, size * (0.8 if small else 0.55), randf_range(0.7, 1.4), v, 0.75, 1.8)
	if not small:
		for i in range(8):
			_spawn("chunk", at, Vector3.ONE * randf_range(0.10, 0.30) * minf(size, 3.0) * 0.6, randf_range(0.8, 1.2), Vector3(randf_range(-1, 1), randf_range(1.0, 2.0), randf_range(-1, 1)) * 3.0 * sqrt(size), COL["snow"])

func mist(at: Vector3, size: float) -> void:
	_puff("snow", at, size, 1.5, Vector3(randf_range(-0.4, 0.4), 0.15, randf_range(-0.4, 0.4)), 0.16, 1.0)

var _shaking: float = 0.0

## The ground trembles: more the closer it is.
func shake(at: Vector3, amount: float) -> void:
	var here := player.global_position if GameState.player_mode != GameState.PlayerMode.DRIVING else GameState.vehicle_pos
	_shaking = minf(1.0, maxf(_shaking, amount * clampf(1.25 - here.distance_to(at) / 60.0, 0.0, 1.0)))

func _quake(delta: float) -> void:
	if _shaking <= 0.0:
		return
	_shaking = maxf(0.0, _shaking - delta * 1.3)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var t := Time.get_ticks_msec() * 0.03
		cam.h_offset = sin(t * 1.9) * _shaking * _shaking * 0.22
		cam.v_offset = cos(t * 2.4) * _shaking * _shaking * 0.22

# ------------------------------------------------------------------ the White King's spikes
var _spikes: Array[Dictionary] = []

func _make_spikes() -> void:
	var ice: Material = Creature._material("white_king", "ice")
	var ring := StandardMaterial3D.new()
	ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.albedo_color = Color(0.35, 0.85, 1.0, 0.85)
	ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tm := TorusMesh.new()
	tm.inner_radius = 2.75
	tm.outer_radius = 3.0
	tm.rings = 28
	tm.ring_segments = 4
	for i in range(6):
		var n := Node3D.new()
		add_child(n)
		n.visible = false
		var r := MeshInstance3D.new()
		r.mesh = tm
		r.material_override = ring
		r.scale.y = 0.3
		n.add_child(r)
		var s := MeshInstance3D.new()
		s.mesh = Scenery.ice_cluster(40 + i)
		s.material_override = ice
		n.add_child(s)
		_spikes.append({"node": n, "ring": r, "ice": s, "t": -1.0, "done": true})

## A ring shows where they will come up; a moment later they do.
func raise_spikes(spots: Array, tell: bool, fall: bool = false) -> void:
	if tell:
		NetworkManager.tell({"e": "spikes", "p": spots.map(func(p): return [snappedf(p.x, 0.1), snappedf(p.z, 0.1), snappedf(p.y, 0.1)]), "d": 1 if fall else 0})
	if _spikes.is_empty():
		_make_spikes()
	for p in spots:
		var best: Dictionary = _spikes[0]
		for s in _spikes:
			if s["t"] < 0.0:
				best = s
				break
		var at := Vector3(p.x, world.get_floor_height_for_player(p + Vector3(0, 0.4, 0)) if fall else world.get_terrain_height(p.x, p.z), p.z)
		best["fall"] = fall
		best["t"] = 0.0
		best["done"] = false
		best["node"].global_position = at
		best["node"].visible = true
		best["ring"].visible = true
		best["ice"].visible = false

func _move_spikes(delta: float) -> void:
	for s in _spikes:
		if s["t"] < 0.0:
			continue
		s["t"] += delta
		var t: float = s["t"]
		var n: Node3D = s["node"]
		var late: float = 1.25 if not s.get("fall", false) else 1.0
		if t < late:
			s["ring"].scale = Vector3.ONE * lerpf(0.25, 1.0 if not s.get("fall", false) else 0.7, t / late)
			if s.get("fall", false) and t > 0.62: # a piece of the roof on its way down
				s["ice"].visible = true
				s["ice"].rotation.x = PI
				s["ice"].scale = Vector3(1.7, 3.0, 1.7)
				s["ice"].position.y = 3.0 + 11.0 * (1.0 - (t - 0.62) / 0.38)
			continue
		if not s["done"]:
			s["done"] = true
			s["ring"].visible = false
			s["ice"].visible = true
			AudioManager.play_at("ice_spikes", n.global_position, 2.0, 90.0)
			burst_snow(n.global_position, 1.6)
			shake(n.global_position, 0.4)
			_spiked(n.global_position, s.get("fall", false))
		if s.get("fall", false):
			s["ice"].visible = false
			if t > 1.5:
				s["ice"].rotation.x = 0.0
				s["ice"].position.y = 0.0
				s["t"] = -1.0
				n.visible = false
			continue
		var up := minf(1.0, (t - 1.25) * 9.0) * clampf((4.6 - t) * 1.4, 0.0, 1.0)
		s["ice"].scale = Vector3(4.6, 5.2 * maxf(0.02, up), 4.6)
		if t > 4.7:
			s["t"] = -1.0
			n.visible = false

## Pieces of the roof come down on these places.
func icefall(spots: Array, tell: bool) -> void:
	raise_spikes(spots, tell, true)

# ------------------------------------------------------------------ the queen's web
var _webs: Array[Dictionary] = []

func web(from: Vector3, to: Vector3, tell: bool) -> void:
	if tell:
		NetworkManager.tell({"e": "web", "m": [snappedf(from.x, 0.1), snappedf(from.y, 0.1), snappedf(from.z, 0.1)], "p": [snappedf(to.x, 0.1), snappedf(to.y, 0.1), snappedf(to.z, 0.1)]})
	var n: MeshInstance3D
	for w in _webs:
		if w["t"] < 0.0:
			n = w["node"]
			_webs.erase(w)
			break
	if n == null:
		n = MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.32
		s.height = 0.64
		s.radial_segments = 10
		s.rings = 5
		n.mesh = s
		n.material_override = FarSites._mat("bone")
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
	n.visible = true
	n.global_position = from
	AudioManager.play_at("weaver_hiss", from, 2.0, 60.0, 0.7)
	_webs.append({"node": n, "from": from, "to": to, "t": 0.0, "for": maxf(0.35, from.distance_to(to) / 17.0)})

func _move_webs(delta: float) -> void:
	for w in _webs:
		if w["t"] < 0.0:
			continue
		w["t"] += delta / float(w["for"])
		var n: Node3D = w["node"]
		var t: float = minf(1.0, w["t"])
		n.global_position = (w["from"] as Vector3).lerp(w["to"], t) + Vector3(0, sin(t * PI) * 1.2, 0)
		if w["t"] < 1.0:
			continue
		w["t"] = -1.0
		n.visible = false
		var at: Vector3 = w["to"]
		AudioManager.play_at("web_snap", at, 0.0, 40.0)
		burst_snow(at, 0.8, true)
		if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and player.global_position.distance_to(at) < 1.9:
			GameState.webbed = 3.0
			GameState.hurt(6.0, "ราชินีใยน้ำแข็ง")
			GameState.notify("ติดใย! ขยับช้าลงชั่วครู่", "danger")

func _spiked(at: Vector3, fall: bool = false) -> void:
	# Every game looks after its own player, its own companions, and the truck if it answers for it.
	var flat := func(p: Vector3) -> float: return Vector2(p.x - at.x, p.z - at.z).length()
	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and flat.call(player.global_position) < (3.1 if not fall else 2.1) and absf(player.global_position.y - at.y) < 5.0:
		GameState.hurt(27.0 if not fall else 17.0, "The White King" if not fall else "น้ำแข็งที่หล่นจากเพดาน")
	for m in crew.members:
		if m.alive and not m.aboard and not m.puppet and m.hideout.x == INF and flat.call(m.global_position) < (3.1 if not fall else 2.1) and absf(m.global_position.y - at.y) < 5.0:
			var k := wildlife.pool.filter(func(c): return c.kind == ("white_king" if not fall else "queen"))
			m.hurt(22.0 if not fall else 9.0, k[0])
	if fall:
		return
	if flat.call(cruiser.hull_point(at)) < 2.4:
		GameState.wear_vehicle(0.0, 3.4, 1.2, 1.6)
		AudioManager.play_sfx("impact", -4.0)

## Somebody else fired: what it looks and sounds like from here.
func show_shot(id: String, muzzle: Vector3, dir: Vector3) -> void:
	if not Weapons.DEF.has(id) or id == "knife":
		return
	var w: Dictionary = Weapons.DEF[id]
	var far: float = w["range"]
	var len := maxf(1.0, world.trace(muzzle, muzzle + dir * far) * far)
	if far > 200.0 or w.has("blast"):
		len = minf(len, _ground(muzzle, dir, len) * len)
	if w.has("blast"):
		for c in wildlife.alive():
			var h := c.ray_hit(muzzle, dir, len)
			if h.x >= 0.0:
				len = minf(len, h.x)
		explosion(muzzle + dir * len, float(w["blast"][0]))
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
