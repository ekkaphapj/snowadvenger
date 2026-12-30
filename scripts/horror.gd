extends Creature
class_name Horror
## The six horrors of the deep ice. The further from the centre, the worse what comes out of the snow,
## and most of them are not afraid of the truck at all.
##   stalker      circles out of reach in the storm, then rushes in
##   wraith       fades into the drifting snow and comes back somewhere else; its cold bites at a distance
##   burrower     travels below the snow and breaks out beside its prey
##   hollow_bear  roars, then charges; rams the truck
##   leviathan    lives under the ice of a lake
##   white_king   commands the storm, raises spikes of ice and calls stalkers

const RISE := {"burrower": 4.4, "leviathan": 6.4} # how deep it goes
const REST := {"stalker": 3.5, "wraith": 2.2, "burrower": 2.6, "hollow_bear": 6.0, "leviathan": 5.0, "white_king": 3.0, "weaver": 1.3, "watcher": 2.6, "listener": 3.0, "queen": 2.2}
const BOUT := {"stalker": 3, "wraith": 2, "burrower": 3, "hollow_bear": 5, "leviathan": 3, "white_king": 6, "weaver": 2, "watcher": 1, "listener": 4, "queen": 3} # blows before it draws back

var veil: float = 0.0          # 1: under the snow, or lost in the mist
var lake: Dictionary = {}      # where the leviathan lives
var called: bool = false       # drawn by a mission: does not mind the hour
var leaving: bool = false      # its hour is over
var asleep: bool = false       # waits until somebody comes near, or it is hurt

var _veil_to: float = 0.0
var _model: Node3D
var _own: Array[BaseMaterial3D] = [] # the wraith fades, so its materials are not shared
var _mound: Node3D
var _blows: int = 0
var _side: float = 1.0
var _pain: float = 0.0         # taken since it last drew back
var _cast_in: float = 6.0
var _call_in: float = 14.0
var _puff_in: float = 0.0
var _fury: float = 0.0

func setup(k: String, w: AntarcticWorld, source: PackedScene = null) -> void:
	super.setup(k, w, source)
	_model = get_child(0)
	if k == "wraith":
		for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
			if mi == _crown: continue
			for i in range(mi.mesh.get_surface_count()):
				var original := mi.get_active_material(i)
				var m: StandardMaterial3D = _hide if original == _hide else original.duplicate()
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH # it breaks up into snow
				mi.set_surface_override_material(i, m)
				_own.append(m)
	if RISE.has(k):
		_mound = Node3D.new()
		add_child(_mound)
		var mi := MeshInstance3D.new()
		if k == "burrower":
			mi.mesh = Scenery.snow_drift(4.6, 0.95, 3.0, 5)
			mi.material_override = w._mat_snow
			mi.position.y = -0.15
		else: # a shadow moving below the ice
			var q := PlaneMesh.new()
			q.size = Vector2(9.0, 17.0)
			var m := StandardMaterial3D.new()
			m.albedo_texture = load("res://assets/life/puff.webp")
			m.albedo_color = Color(0.01, 0.05, 0.09, 0.85)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mi.mesh = q
			mi.material_override = m
			mi.position.y = 0.12
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mound.add_child(mi)

func set_form(form: int) -> void:
	var before := _form
	super.set_form(form)
	if kind == "wraith" and before != _form:
		var m := _crown.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
		m.albedo_color.a = 1.0 - veil * 0.94
		_crown.material_override = m

func spawn(at: Vector3, facing: float) -> void:
	super.spawn(at, facing)
	veil = 1.0 if kind != "stalker" and kind != "hollow_bear" and kind != "white_king" else 0.0
	_veil_to = veil
	_blows = 0
	_pain = 0.0
	_side = 1.0 if randf() < 0.5 else -1.0
	_cast_in = 6.0
	_call_in = 14.0
	_fury = 0.0
	asleep = false
	leaving = false
	called = false
	lake = {}
	_show_veil()

func despawn() -> void:
	super.despawn()
	if kind == "white_king":
		world.king_storm = 0.0

## It knows that somebody is there.
func wake() -> void:
	asleep = false
	_anger = 70.0
	_think_in = 0.0

func provoke(who: Node) -> void:
	if sealed():
		return
	wake()
	if who:
		target = who

## The king cannot be woken, or hurt, before the hearts are in their places.
func sealed() -> bool:
	return kind == "white_king" and Depths.I != null and not Depths.I.gate_ready()

func alert(at: Vector3) -> void:
	if sealed():
		return
	if alive and global_position.distance_to(at) < 70.0:
		_anger = maxf(_anger, 25.0)
		if asleep and global_position.distance_to(at) < 45.0:
			wake()

## Its hour is over: it draws back into the snow and is gone.
func leave() -> void:
	leaving = true
	target = null
	_set_state("flee")
	if kind == "wraith" or RISE.has(kind):
		_veil_to = 1.0

# ------------------------------------------------------------------ in and out of sight
func hidden_away() -> bool:
	return veil > 0.6

func _show_veil() -> void:
	if RISE.has(kind):
		_model.position.y = -float(RISE[kind]) * veil
		_model.visible = veil < 0.99
		_mound.visible = veil > 0.25 and alive
	elif kind == "wraith":
		var a := 1.0 - veil * 0.94
		(_crown.material_override as StandardMaterial3D).albedo_color.a = a
		for m in _own:
			m.albedo_color.a = a

func _move_veil(delta: float) -> void:
	if absf(veil - _veil_to) < 0.001:
		return
	var was := veil
	veil = move_toward(veil, _veil_to, delta * {"burrower": 2.6, "leviathan": 1.5}.get(kind, 1.6))
	_show_veil()
	if RISE.has(kind) and was > 0.8 and veil <= 0.8: # breaking out
		Combat.I.burst_snow(global_position, 2.2 if kind == "burrower" else 4.5)
		AudioManager.play_at("ice_crack", global_position, 2.0, 120.0, 0.8 if kind == "leviathan" else 1.1)
		Combat.I.shake(global_position, 0.75 if kind == "leviathan" else 0.45)

func ray_hit(from: Vector3, dir: Vector3, far: float) -> Vector2:
	return Vector2(-1, 1) if hidden_away() else super.ray_hit(from, dir, far)

func centre() -> Vector3:
	return super.centre() - Vector3(0, float(RISE.get(kind, 0.0)) * veil, 0)

func _more() -> Array:
	return [snappedf(_veil_to, 0.1), 1 if asleep else 0]

func follow_row(r: Array, ts: float) -> void:
	super.follow_row(r, ts)
	if r.size() > 12:
		_veil_to = r[11]
		asleep = int(r[12]) == 1

func _follow(delta: float) -> void:
	super._follow(delta)
	_everywhere(delta)

func take_over() -> void:
	# The game that ran it has gone; it carries on from here, on the same prey and with the same wounds.
	remote = false
	_goal = global_position
	if kind == "leviathan":
		for l in world.frozen_lakes:
			if lake.is_empty() or absf(float(l["z"]) - global_position.z) < absf(float(lake["z"]) - global_position.z):
				lake = l
	if not asleep:
		wake()

## What happens on every screen, whoever runs it.
func _everywhere(delta: float) -> void:
	if state == "dead":
		_veil_to = 0.0
		if kind == "white_king":
			world.king_storm = 0.0
	_move_veil(delta)
	if not alive:
		return
	if kind == "white_king":
		world.king_storm = 0.0 if asleep else 0.86
	_puff_in -= delta
	if _puff_in <= 0.0:
		_puff_in = 0.16 if veil > 0.5 else 0.34
		if kind == "burrower" and veil > 0.5 and _anim != "idle":
			Combat.I.burst_snow(global_position + Vector3(randf_range(-0.9, 0.9), 0.5, randf_range(-0.9, 0.9)), 0.7, true)
		elif kind == "wraith" and not asleep:
			Combat.I.mist(global_position + Vector3(randf_range(-0.7, 0.7), randf_range(0.3, 2.4), randf_range(-0.7, 0.7)), 1.5)
	if kind == "wraith" and GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and not GameState.suit_live():
		var d := global_position.distance_to(GameState.player_world_pos)
		if d < 9.0: # the cold that goes before it
			GameState.crew_warmth = maxf(0.0, GameState.crew_warmth - (9.0 - d) * 0.34 * delta)

func _process(delta: float) -> void:
	super._process(delta)
	if not remote and visible:
		_everywhere(delta)

# ------------------------------------------------------------------ decisions
func _can_reach(p: Dictionary) -> bool:
	var pos: Vector3 = p["pos"]
	if world.is_sheltered(pos):
		return false
	return lake.is_empty() or _on_lake(pos)

func _on_lake(p: Vector3) -> bool:
	return Vector2((p.x - float(lake["x"])) / float(lake["rx"]), (p.z - float(lake["z"])) / float(lake["rz"])).length() < 0.86

func _truck_far() -> float:
	return Vector2(raid_target.x - global_position.x, raid_target.z - global_position.z).length()

## 0 leave it alone; otherwise how much rather than a person on foot (metres of head start).
func _wants_truck() -> bool:
	if (info["truck"] as Array).is_empty() or GameState.vehicle_pos.z > -260.0:
		return false
	raid_target = Combat.I.cruiser.hull_point(global_position)
	if not lake.is_empty() and not _on_lake(raid_target):
		return false
	return _truck_far() < float(info["sight"]) * (1.7 if _anger > 0.0 else 1.0)

func _think() -> void:
	if leaving:
		var near := INF
		for p in (SharedWorld.I.everyone() if SharedWorld.I else ([GameState.player_world_pos] as Array[Vector3])):
			near = minf(near, p.distance_to(global_position))
		if near > 75.0 or _state_time > 25.0 or kind == "wraith" and veil > 0.98:
			despawn()
		return
	var angry := _anger > 0.0
	if state == "flee" or state == "dive":
		if _state_time > float(REST[kind]) * (0.6 if _fury > 0.0 else 1.0):
			_blows = 0
			_pain = 0.0
			_set_state("wander")
		else:
			return
	var best: Node = null
	var bd := INF
	for p in Combat.I.prey():
		if not _can_reach(p):
			continue
		var d: float = (p["pos"] as Vector3).distance_to(global_position)
		if d < bd and d < float(info["sight"]) * (1.9 if angry else 1.0):
			bd = d
			best = p["who"]
	var truck := _wants_truck()
	if asleep and sealed():
		return
	if asleep:
		if (bd < 55.0 or truck and _truck_far() < 60.0) and (kind != "leviathan" or GameState.is_night_time() or GameState.storm_intensity > 0.42):
			wake()
			_set_state("warn")
		return
	if best == null and not truck:
		target = null
		if state in ["hunt", "raid", "stalk", "warn"]:
			_set_state("wander")
			_goal = global_position
		if RISE.has(kind):
			_veil_to = 1.0
		return
	if state == "warn" and _state_time < 1.7:
		return
	if truck and (best == null or _truck_far() + (40.0 if kind == "stalker" else 20.0) < bd):
		target = null
		if state != "raid":
			_set_state("raid")
		return
	target = best
	match kind:
		"stalker":
			if state == "wander":
				_set_state("stalk")
				_side = -_side
			elif state == "stalk" and (_state_time > 5.5 or _pain > 0.0 or bd < 7.0):
				_set_state("hunt")
			elif state == "raid":
				_set_state("hunt")
		"hollow_bear":
			if state in ["wander", "raid"]:
				_set_state("warn" if bd > 9.0 and state == "wander" else "hunt")
			elif state == "warn":
				_set_state("hunt")
		_:
			if state != "hunt":
				_set_state("hunt")

func _shot_from_truck() -> void:
	_anger = 40.0

func take_hit(amount: float, from: Node) -> void:
	if hidden_away():
		return
	if sealed():
		if from is PlayerController and _puff_in <= 0.0:
			GameState.notify("น้ำแข็งผนึกราชาไว้ ยิงไม่เข้า ต้องวางหัวใจน้ำแข็งครบ 3 ดวงก่อน", "warn")
		return
	var before := hp
	super.take_hit(amount, from)
	if remote or not alive:
		return
	asleep = false
	_pain += before - hp
	var full: float = info["hp"]
	if kind == "white_king":
		_fury = 1.0 if hp < full * 0.4 else 0.0
	# Hurt enough, the wraith dissolves and the diggers go back under.
	if kind in ["wraith", "burrower", "leviathan"] and state != "dive" and _pain > full * {"wraith": 0.28, "burrower": 0.30, "leviathan": 0.16}[kind]:
		_draw_back()

func _draw_back() -> void:
	_blows = 0
	_pain = 0.0
	_side = -_side
	if kind in ["wraith", "burrower", "leviathan"]:
		_veil_to = 1.0
		_set_state("dive")
		if kind == "wraith":
			AudioManager.play_at("wraith_hiss", global_position, 0.0, 60.0)
	else:
		_set_state("flee")

func _set_state(s: String) -> void:
	super._set_state(s)
	if s in ["hunt", "raid", "warn"] and kind in ["leviathan", "white_king"]:
		Combat.I.shake(global_position, 0.35)

# ------------------------------------------------------------------ movement
func _act(delta: float) -> void:
	var gap: float = float(info["reach"])
	match state:
		"stalk": # a ring around the prey, just at the edge of the snowfall
			var c := _target_pos()
			var away := global_position - c
			away.y = 0.0
			var ring := away.normalized().rotated(Vector3.UP, 0.42 * _side) * 21.0
			_run_to(c + ring, float(info["run"]) * 0.62, delta)
		"dive":
			var to := _target_pos() if is_instance_valid(target) else GameState.vehicle_pos
			var off := (global_position - to)
			off.y = 0.0
			_run_to(to + off.normalized().rotated(Vector3.UP, 1.5 * _side) * (13.0 if kind != "leviathan" else 20.0), float(info["run"]) * 1.35, delta)
		"flee":
			var from := _target_pos() if is_instance_valid(target) else GameState.vehicle_pos
			var off := global_position - from
			off.y = 0.0
			if leaving:
				_run_to(global_position + off.normalized() * 15.0, float(info["run"]), delta)
				return
			_run_to(from + off.normalized().rotated(Vector3.UP, 0.5 * _side) * 27.0, float(info["run"]) * 0.85, delta)
		"warn":
			_face(_target_pos() if is_instance_valid(target) else GameState.vehicle_pos, delta * 3.0)
			_play("roar", 1.0)
		"hunt", "raid":
			var to := _target_pos() if state == "hunt" else raid_target
			var d := Vector2(to.x - global_position.x, to.z - global_position.z).length()
			if kind == "white_king" and _king(delta, to, d):
				return
			if kind == "wraith":
				_veil_to = 0.0 if d < 8.0 else 0.72
			elif RISE.has(kind):
				_veil_to = 0.0 if d < gap else (1.0 if d > gap * 1.8 else _veil_to)
			if _hit_at >= 0.0 or d < gap and absf(to.y - global_position.y) < 3.0:
				_face(to, delta * (6.0 if _hit_at < 0.0 else 2.0))
				if veil < 0.3:
					_strike(delta)
				else:
					_play("idle", 1.0)
				return
			var v: float = info["run"]
			if kind == "hollow_bear" and d > 6.0 and d < 26.0:
				v *= 1.35
			if kind == "stalker":
				v *= 1.12
			_run_to(to, v * (1.25 if _fury > 0.0 else 1.0), delta)
		_:
			if asleep:
				_play("idle", 0.7)
				return
			super._act(delta)

func _run_to(to: Vector3, want: float, delta: float) -> void:
	_speed = move_toward(_speed, want, delta * 11.0)
	if to.distance_to(global_position) > 0.5:
		_step(to, delta)
	_play("walk" if _speed < float(info["walk"]) * 1.7 else "run", _speed / float(info["nwalk"] if _speed < float(info["walk"]) * 1.7 else info["nrun"]))

## The truck stands between it and where it wants to go: round the nearest corner.
func _round_truck(to: Vector3) -> Vector3:
	var vr := Combat.I.cruiser.visual_root
	if global_position.distance_to(vr.global_position) > 30.0:
		return to
	var a := vr.to_local(global_position)
	var b := vr.to_local(to)
	var r: float = float(info["r"]) + 0.1
	var box := Rect2(-2.9 - r, -8.6 - r, 5.8 + r * 2.0, 19.4 + r * 2.0)
	if not _crosses(box, a, b):
		return to
	var out := box.grow(0.9)
	var best := to
	var bd := INF
	for c: Vector2 in [out.position, out.end, Vector2(out.position.x, out.end.y), Vector2(out.end.x, out.position.y)]:
		var q := Vector3(c.x, a.y, c.y)
		var d := Vector2(a.x - c.x, a.z - c.y).length()
		if _crosses(box.grow(-0.2), a, q):
			d += 40.0
		d += Vector2(b.x - c.x, b.z - c.y).length()
		if d < bd and Vector2(a.x - c.x, a.z - c.y).length() > 1.0:
			bd = d
			best = vr.to_global(q)
	return best

static func _crosses(box: Rect2, a: Vector3, b: Vector3) -> bool:
	return AABB(Vector3(box.position.x, -1, box.position.y), Vector3(box.size.x, 2, box.size.y)).intersects_segment(Vector3(a.x, 0, a.z), Vector3(b.x, 0, b.z)) != null

func _step(to: Vector3, delta: float) -> void:
	if state != "raid":
		to = _round_truck(to)
	if not lake.is_empty(): # not beyond the shore
		var q := Vector2((to.x - float(lake["x"])) / float(lake["rx"]), (to.z - float(lake["z"])) / float(lake["rz"]))
		if q.length() > 0.84:
			q = q.normalized() * 0.84
			to = Vector3(float(lake["x"]) + q.x * float(lake["rx"]), to.y, float(lake["z"]) + q.y * float(lake["rz"]))
	if kind in ["wraith", "burrower"] and state != "wander": # a crack in the ice does not stop these
		_face(to, delta * 4.0)
		var aim := to - global_position
		aim.y = 0.0
		var p := global_position + Vector3(sin(yaw), 0, cos(yaw)) * minf(_speed * delta * clampf(Vector3(sin(yaw), 0, cos(yaw)).dot(aim.normalized()), 0.2, 1.0), aim.length())
		p = Combat.I.cruiser.push_outside_hull(world.resolve_people(global_position, p, 0.6), float(info["r"]))
		var y := world.get_terrain_height(p.x, p.z)
		p.y = lerpf(global_position.y, y if not world.is_in_crevasse(p.x, p.z) else maxf(y, global_position.y), minf(1.0, delta * 8.0))
		global_position = p
		return
	super._step(to, delta)

func _wander_goal() -> Vector3:
	if not lake.is_empty():
		var a := randf() * TAU
		return Vector3(float(lake["x"]) + cos(a) * float(lake["rx"]) * 0.6, global_position.y, float(lake["z"]) + sin(a) * float(lake["rz"]) * 0.6)
	if keep:
		return global_position
	return super._wander_goal()

func _strike(delta: float) -> void:
	var due := _hit_at
	super._strike(delta)
	if due >= 0.0 and _hit_at < 0.0: # that was one blow
		_blows += 1
		if kind in ["hollow_bear", "leviathan", "white_king"]:
			Combat.I.shake(global_position, 0.4)
		if _blows >= int(BOUT[kind]):
			_draw_back()

# ------------------------------------------------------------------ the king
func _king(delta: float, to: Vector3, d: float) -> bool:
	_cast_in -= delta * (1.6 if _fury > 0.0 else 1.0)
	_call_in -= delta
	if _call_in <= 0.0:
		_call_in = 26.0 if _fury <= 0.0 else 17.0
		if hp < float(info["hp"]) * 0.85:
			Combat.I.wildlife.summon(["stalker"] if _fury <= 0.0 else ["stalker", "stalker"], global_position, 16.0)
	if _state_time < 1.6 and _cast_in < 5.0 and _anim == "roar" and ap.is_playing():
		return true
	if _cast_in <= 0.0 and d > 8.0:
		_cast_in = randf_range(5.0, 7.0)
		_state_time = 0.0
		_face(to, 1.0)
		_anim = ""
		_play("roar", 1.4)
		var spots: Array = [to]
		for i in range(2 if _fury <= 0.0 else 4):
			var a := randf() * TAU
			spots.append(to + Vector3(cos(a), 0, sin(a)) * randf_range(4.0, 9.0))
		Combat.I.raise_spikes(spots, true)
		return true
	return false
