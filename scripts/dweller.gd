class_name Dweller
extends Horror
## What lives in the caves. None of them leaves its cave, and each is dangerous in its own way:
##   weaver    hangs from the roof on a thread until somebody walks below; quick, and never alone
##   watcher   a statue. It cannot move while anybody looks at it
##   listener  blind. It goes to whatever it hears: running, shots, a struck crystal
##   queen     beyond reach in her web until the hearts of the hive are cut out

const HANG := {"weaver": 6.5, "queen": 13.0}
const GAZE := 0.80               # cosine of half the angle in which a watcher counts as looked at

var hang: float = 0.0            # how far above the floor it is when it hangs
var patrol: Array[Vector3] = []  # the listener's round
var heard_at: Vector3
var grove := Vector3(INF, 0, 0)  # out of doors: the wood it stays in
var alarm: float = 0.0           # it is following a sound

var _thread: MeshInstance3D
var _bout: int = 0
var _seen: bool = false
var _gaze_in: float = 0.0
var _moved: float = 0.0          # how far the watcher has come since it was last looked at
var _sting_in: float = 0.0
var _scrape_in: float = 0.0
var _step_to: int = 0
var _spit_in: float = 6.0
var _brood_in: float = 9.0
var _rain_in: float = 0.0
var _phase: int = 0
var _up_for: float = 0.0
var _landed: bool = true

func setup(k: String, w: AntarcticWorld, source: PackedScene = null) -> void:
	super.setup(k, w, source)
	if HANG.has(k):
		_thread = MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.012 if k == "weaver" else 0.05
		c.bottom_radius = c.top_radius
		c.height = 1.0
		c.radial_segments = 4
		c.rings = 0
		_thread.mesh = c
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.45, 0.55, 0.68)
		_thread.material_override = m
		_thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_thread.visible = false
		add_child(_thread)

func spawn(at: Vector3, facing: float) -> void:
	super.spawn(at, facing)
	for c in world.caves.values():
		if c.near(at + Vector3(0, 0.3, 0)):
			home = c
	hang = minf(float(HANG.get(kind, 0.0)), (home as Cave).headroom(at) - 1.6) if home else 0.0
	hang = maxf(hang, 0.0)
	veil = 0.0
	_veil_to = 0.0
	alarm = 0.0
	grove = Vector3(INF, 0, 0)
	patrol.clear()
	_bout = 0
	_seen = false
	_moved = 0.0
	_step_to = 0
	_spit_in = 5.0
	_brood_in = 9.0
	_phase = 0
	_up_for = 0.0
	_landed = true
	_show_veil()

## It waits below the roof.
func hang_up() -> void:
	veil = 1.0
	_veil_to = 1.0
	asleep = true
	_landed = false
	_show_veil()

func wake() -> void:
	super.wake()
	if HANG.has(kind) and _up_for <= 0.0:
		_veil_to = 0.0

# ------------------------------------------------------------------ on its thread
func hidden_away() -> bool:
	return false

func lift() -> float:
	return hang * veil

func _show_veil() -> void:
	if _model == null:
		return
	_model.position.y = lift() / maxf(scale.y, 0.01)
	if _thread:
		_thread.visible = veil > 0.03 and alive and home != null
		if _thread.visible:
			var top := (home as Cave).headroom(global_position) if home else hang + 2.0
			var len_ := maxf(0.1, top - lift())
			_thread.scale = Vector3(1.0 / scale.x, len_ / scale.y, 1.0 / scale.z)
			_thread.position.y = (lift() + len_ * 0.5) / scale.y

func _move_veil(delta: float) -> void:
	if absf(veil - _veil_to) < 0.001:
		return
	var was := veil
	veil = move_toward(veil, _veil_to, delta * (1.7 if _veil_to < veil else 0.55))
	_show_veil()
	if was > 0.0 and veil <= 0.0:
		_landed = true
		Combat.I.burst_snow(global_position, 0.7 if kind == "weaver" else 2.4, kind == "weaver")
		AudioManager.play_at("step_floor0" if kind == "weaver" else "ice_crack", global_position, 0.0, 60.0, 0.7)
		if kind == "queen":
			Combat.I.shake(global_position, 0.8)

func centre() -> Vector3:
	return global_position + global_basis * (info["hits"][1][0] as Vector3) + Vector3(0, lift(), 0)

func ray_hit(from: Vector3, dir: Vector3, far: float) -> Vector2:
	return _ray(from - Vector3(0, lift(), 0), dir, far)

func _follow(delta: float) -> void:
	super._follow(delta)
	if home == null:
		for c in world.caves.values():
			if c.near(global_position + Vector3(0, 0.3, 0)):
				home = c
				hang = clampf((home as Cave).headroom(global_position) - 1.6, 0.0, float(HANG.get(kind, 0.0)))

func take_over() -> void:
	remote = false
	_goal = global_position
	if not asleep and kind != "listener":
		wake()

func _more() -> Array:
	return [snappedf(_veil_to, 0.1), 1 if asleep else 0]

# ------------------------------------------------------------------ on every screen
func _everywhere(delta: float) -> void:
	if state == "dead":
		_veil_to = 0.0
	_move_veil(delta)
	if not alive:
		return
	_sting_in = maxf(0.0, _sting_in - delta)
	match kind:
		"watcher":
			_moved += _went(delta)
			if _moved > 2.5 and _sting_in <= 0.0 and GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
				var cam := get_viewport().get_camera_3d()
				if cam and global_position.distance_to(GameState.player_world_pos) < 9.0 and _looks(cam.global_position, -cam.global_basis.z, 0.82):
					_moved = 0.0
					_sting_in = 9.0
					AudioManager.play_sfx("watcher_sting", -5.0)
					GameState.crew_stamina = maxf(0.0, GameState.crew_stamina - 3.0)
		"listener":
			pass

var _last_at: Vector3
func _went(_delta: float) -> float:
	var d := global_position.distance_to(_last_at)
	_last_at = global_position
	if d > 0.012:
		_scrape_in -= d
		if _scrape_in <= 0.0:
			_scrape_in = 3.4
			AudioManager.play_at("watcher_scrape", global_position, -2.0, 34.0, randf_range(0.9, 1.1))
	return d if d < 3.0 else 0.0

func _sounds(delta: float, moved: float) -> void:
	if kind == "watcher":
		return
	if asleep and kind != "listener":
		return
	super._sounds(delta, moved)

# ------------------------------------------------------------------ decisions
func _can_reach(p: Dictionary) -> bool:
	var pos: Vector3 = p["pos"]
	if home == null:
		return grove.x < INF and Vector2(pos.x - grove.x, pos.z - grove.z).length() < 21.0
	return (home.covers(pos) or pos.distance_to(home.global_position) < 7.0)

func _nearest() -> Dictionary:
	var best := {}
	var bd := INF
	for p in Combat.I.prey():
		if _can_reach(p):
			var d: float = (p["pos"] as Vector3).distance_to(global_position)
			if d < bd:
				bd = d
				best = {"who": p["who"], "pos": p["pos"], "d": d}
	return best

func _think() -> void:
	var near := _nearest()
	var d: float = near.get("d", INF)
	match kind:
		"weaver":
			if asleep:
				if d < 8.5:
					wake()
				return
			if state == "flee" and _state_time < 1.3:
				return
			if near.is_empty() or d > (60.0 if _anger > 0.0 else 26.0):
				target = null
				if state != "wander":
					_set_state("wander")
					_goal = global_position
				return
			target = near["who"]
			if state != "hunt":
				_set_state("hunt")
		"watcher":
			if asleep or near.is_empty():
				target = null
				return
			if state == "flee" and _state_time < 2.6:
				return
			target = near["who"]
			if state != "hunt":
				_set_state("hunt")
		"listener":
			if not near.is_empty() and d < 1.9: # close enough to feel its breath
				target = near["who"]
				alarm = maxf(alarm, 2.0)
				heard_at = near["pos"]
			elif target != null and (d > 4.0 or alarm <= 0.0):
				target = null
			if alarm > 0.0 and state != "hunt":
				_set_state("hunt")
			elif alarm <= 0.0 and state == "hunt":
				_set_state("wander")
		"queen":
			if asleep:
				return
			if near.is_empty():
				target = null
				return
			target = near["who"]
			if state != "hunt":
				_set_state("hunt")

func _set_state(s: String) -> void:
	if kind == "watcher": # without a voice
		state = s
		_state_time = 0.0
		_path.clear()
		_path_in = 0.0
		return
	super._set_state(s)

func provoke(who: Node) -> void:
	if kind == "listener":
		if who is Node3D:
			hear((who as Node3D).global_position, INF)
		return
	super.provoke(who)

func alert(at: Vector3) -> void:
	if not alive:
		return
	if kind == "listener":
		hear(at, 60.0)
	elif kind == "weaver" and global_position.distance_to(at) < 14.0:
		wake()

## A sound at a place, and how far it carries.
func hear(at: Vector3, loud: float) -> void:
	if kind != "listener" or not alive or remote or home == null or not home.covers(at) or global_position.distance_to(at) > loud:
		return
	heard_at = at
	if alarm <= 0.0:
		_path.clear()
		_state_time = 0.0
	alarm = 7.0

func take_hit(amount: float, from: Node) -> void:
	if not alive:
		return
	if kind == "queen" and (asleep or veil > 0.5):
		if from is PlayerController and _sting_in <= 0.0:
			_sting_in = 4.0
			GameState.notify("ใยน้ำแข็งบังราชินีไว้ กระสุนไม่ถึง!" + (" ทำลายหัวใจรังให้ครบก่อน" if asleep else ""), "warn")
		return
	if kind == "watcher":
		amount *= 0.45 # stone
	var was := asleep
	var before := hp
	if remote:
		_hurt_plain(amount, from) # passed on to whoever runs it
		return
	_hurt_plain(amount, from)
	if was and alive:
		wake()
	if kind == "listener" and from is Node3D:
		hear((from as Node3D).global_position, INF)
	if kind == "queen" and alive:
		var full: float = info["hp"]
		var p := 1 if hp < full * 0.66 else 0
		p = 2 if hp < full * 0.33 else p
		if p > _phase and before > hp:
			_phase = p
			_climb()

func _climb() -> void:
	_up_for = 8.5
	_rain_in = 1.6
	_landed = false
	_veil_to = 1.0
	_hit_at = -1.0
	AudioManager.play_at("queen_scream", global_position, 3.0, 120.0)
	GameState.notify("ราชินีปีนกลับขึ้นใย! ระวังน้ำแข็งหล่นจากเพดาน", "danger")

func _shot_from_truck() -> void:
	pass

# ------------------------------------------------------------------ movement
func _looks(from: Vector3, dir: Vector3, cosine: float) -> bool:
	var to := centre() + Vector3(0, 0.4, 0) - from
	if to.length() > 48.0 or to.normalized().dot(dir) < cosine:
		return false
	return world.trace(from, from + to) > 0.96 or world.trace(from, global_position + Vector3(0, 0.9, 0)) > 0.96

func _looked_at() -> bool:
	# Everybody's eyes count; companions are too frightened to help.
	var pl: PlayerController = Combat.I.player
	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and GameState.down_for <= 0.0:
		if _looks(pl.camera.global_position, -pl.camera.global_basis.z, GAZE):
			return true
	if NetworkManager.is_multiplayer:
		for p in NetworkManager.remote_players:
			if int(p.get("mode", 1)) == GameState.PlayerMode.ON_FOOT_OUTSIDE and not str(p.get("anim", "")).begins_with("down"):
				var y := float(p.get("yaw", 0.0))
				var at := Vector3(float(p.get("wx", 0.0)), float(p.get("wy", 0.0)) + 1.6, float(p.get("wz", 0.0)))
				if _looks(at, Vector3(-sin(y), 0, -cos(y)), GAZE - 0.06):
					return true
	return false

func _act(delta: float) -> void:
	match kind:
		"weaver": _act_weaver(delta)
		"watcher": _act_watcher(delta)
		"listener": _act_listener(delta)
		"queen": _act_queen(delta)
	if is_instance_valid(target) and veil < 0.05 and not asleep: # nobody stands inside anybody else
		var off := global_position - _target_pos()
		off.y = 0.0
		var room: float = 0.55 * float(info["reach"])
		if off.length() < room:
			var to := global_position + (off.normalized() if off.length() > 0.05 else Vector3(sin(yaw), 0, cos(yaw))) * minf(delta * 5.0, room)
			if home == null or home.covers(to) and (home as Cave).wall_far(to) > 0.35:
				global_position.x = to.x
				global_position.z = to.z

func _gap() -> float:
	var t := _target_pos()
	return Vector2(t.x - global_position.x, t.z - global_position.z).length()

func _back_off(far: float, v: float, delta: float) -> void:
	if _state_time < 0.05 or _goal.distance_to(global_position) < 1.0:
		var off := global_position - (_target_pos() if is_instance_valid(target) else global_position + Vector3(1, 0, 0))
		off.y = 0.0
		var to := global_position + off.normalized().rotated(Vector3.UP, 0.7 * _side) * far
		_goal = to if home == null or home.covers(to) and (home as Cave).wall_far(to) > 0.5 else global_position + off.normalized().rotated(Vector3.UP, -1.2 * _side) * far * 0.5
	_run_to(_goal, v, delta)

func _act_weaver(delta: float) -> void:
	if asleep or veil > 0.05:
		_play("idle", 1.4)
		return
	match state:
		"hunt":
			var d := _gap()
			if _hit_at >= 0.0 or d < float(info["reach"]) and absf(_target_pos().y - global_position.y) < 2.4:
				_face(_target_pos(), delta * 9.0)
				var due := _hit_at
				_strike(delta)
				if due >= 0.0 and _hit_at < 0.0:
					_bout += 1
					if _bout >= 2:
						_bout = 0
						_side = -_side
						_set_state("flee")
				return
			_run_to(_target_pos(), float(info["run"]) * (1.45 if d > 2.6 and d < 6.5 else 1.0), delta)
		"flee":
			_back_off(7.0, float(info["run"]), delta)
		_:
			_wander(delta)

func _wander(delta: float) -> void:
	if global_position.distance_to(_goal) < 1.0 or _state_time > 9.0:
		_state_time = 0.0
		_goal = _wander_goal() if randf() < 0.6 else global_position
	if global_position.distance_to(_goal) > 1.0:
		_run_to(_goal, info["walk"], delta)
	else:
		_speed = 0.0
		_play("idle", 1.0)

func _act_watcher(delta: float) -> void:
	_gaze_in -= delta
	if _gaze_in <= 0.0:
		_gaze_in = 0.08
		_seen = not asleep and _looked_at()
	if asleep:
		_play("idle", 0.0)
		return
	if _seen and _hit_at < 0.0:
		_speed = 0.0
		ap.speed_scale = 0.0
		if is_instance_valid(target) and _gap() < 4.2 and _anim != "attack":
			_anim = "attack"
			ap.play("attack", 0.0)
			ap.seek(0.30, true)
			ap.speed_scale = 0.0
		return
	if target == null or not is_instance_valid(target):
		_play("idle", 0.0)
		return
	if state == "flee":
		_back_off(12.0, float(info["run"]), delta)
		return
	if _hit_at >= 0.0 or _gap() < float(info["reach"]):
		_face(_target_pos(), 1.0)
		if _hit_at < 0.0 and _next_hit <= 0.0:
			_anim = ""
		var due := _hit_at
		_strike(delta)
		if due >= 0.0 and _hit_at < 0.0:
			_side = -_side
			_set_state("flee")
		return
	_speed = maxf(_speed, 3.0)
	_run_to(_target_pos(), float(info["run"]), delta)

func _act_listener(delta: float) -> void:
	alarm = maxf(0.0, alarm - delta * (0.0 if state == "hunt" and global_position.distance_to(heard_at) > 2.6 and _state_time < 14.0 else 1.0))
	if state == "hunt":
		if is_instance_valid(target) and (_hit_at >= 0.0 or _gap() < float(info["reach"])):
			_face(_target_pos(), delta * 8.0)
			_strike(delta)
			return
		if _hit_at >= 0.0:
			_strike(delta)
			return
		if global_position.distance_to(heard_at) > 2.4:
			_run_to(heard_at, float(info["run"]), delta)
			return
		# Here it was. It feels about for whoever made the sound.
		var near := _nearest()
		if not near.is_empty() and float(near["d"]) < 3.4:
			target = near["who"]
			return
		_speed = 0.0
		rotation.y += sin(_state_time * 2.6) * delta * 1.2
		yaw = rotation.y
		_play("idle", 1.6)
		return
	if patrol.is_empty():
		_play("idle", 1.0)
		return
	if _state_time < 0.0:
		_speed = 0.0
		_play("idle", 1.0)
		return
	var to := patrol[_step_to % patrol.size()]
	if Vector2(to.x - global_position.x, to.z - global_position.z).length() < 1.2:
		_step_to += 1
		_state_time = -randf_range(1.5, 3.5) # stands and listens
		return
	_run_to(to, float(info["walk"]), delta)

func _act_queen(delta: float) -> void:
	if asleep:
		_play("idle", 0.8)
		return
	if _up_for > 0.0:
		_up_for -= delta
		_play("roar" if _up_for > 7.0 else "idle", 1.0)
		_rain_in -= delta
		if _rain_in <= 0.0 and _up_for > 1.6:
			_rain_in = 1.05
			var spots: Array = []
			for p in Combat.I.prey():
				if _can_reach(p) and spots.size() < 4:
					spots.append(p["pos"] + Vector3(randf_range(-1.4, 1.4), 0, randf_range(-1.4, 1.4)))
			for i in range(2):
				spots.append(home.global_position + Vector3((88.0 + randf_range(-11, 11)) * (home as Cave).side, -22.0, 8.0 + randf_range(-11, 11)))
			Combat.I.icefall(spots.filter(func(q): return home.covers(q + Vector3(0, 0.4, 0))), true)
		if _up_for <= 0.0:
			var near := _nearest()
			if not near.is_empty() and (home as Cave).headroom(near["pos"]) > 8.0: # and comes down where it hurts
				var a := randf() * TAU
				var to: Vector3 = near["pos"] + Vector3(cos(a), 0, sin(a)) * 4.0
				global_position = to if home.covers(to) and (home as Cave).wall_far(to) > 1.0 else near["pos"]
			_veil_to = 0.0
			Combat.I.icefall([global_position], true)
		return
	if veil > 0.05:
		_play("roar", 1.0)
		return
	if not is_instance_valid(target):
		_play("idle", 1.0)
		return
	_brood_in -= delta
	if _brood_in <= 0.0:
		_brood_in = 15.0
		if Depths.I:
			Depths.I.brood()
	_spit_in -= delta
	var d := _gap()
	if _spit_in <= 0.0 and d > 5.0 and _hit_at < 0.0:
		_spit_in = randf_range(5.0, 7.5)
		_anim = ""
		_play("roar", 1.6)
		_state_time = 0.0
		_speed = 0.0
		Combat.I.web(centre() + Vector3(0, 0.6, 0), _target_pos(), true)
		return
	if _anim == "roar" and ap.is_playing() and _state_time < 0.9:
		_face(_target_pos(), delta * 4.0)
		return
	if state == "flee":
		if _state_time > 2.2:
			_set_state("hunt")
		else:
			_back_off(11.0, float(info["run"]), delta)
		return
	if _hit_at >= 0.0 or d < float(info["reach"]) and absf(_target_pos().y - global_position.y) < 3.0:
		_face(_target_pos(), delta * (6.0 if _hit_at < 0.0 else 2.0))
		var due := _hit_at
		_strike(delta)
		if due >= 0.0 and _hit_at < 0.0:
			_bout += 1
			Combat.I.shake(global_position, 0.35)
			if _bout >= 3:
				_bout = 0
				_side = -_side
				_set_state("flee")
		return
	_run_to(_target_pos(), float(info["run"]) * (1.2 if _phase == 2 else 1.0), delta)

func _strike(delta: float) -> void:
	_strike_plain(delta)

func _step(to: Vector3, delta: float) -> void:
	_step_plain(to, delta)

func _wander_goal() -> Vector3:
	if home == null:
		return global_position
	for i in range(5):
		var a := randf() * TAU
		var g := global_position + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 8.0)
		if home.covers(g) and (home as Cave).wall_far(g) > 0.5:
			return g
	return global_position
