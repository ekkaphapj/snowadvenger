extends Node3D
class_name PlayerController

@export var world_ref: AntarcticWorld
@export var cruiser_ref: SnowCruiser

var camera: Camera3D
var headlamp: SpotLight3D
var body_root: Node3D
var human_model: Node3D
var anim_player: AnimationPlayer
var _anim_idle: String = ""
var _anim_walk: String = ""
var _anim_run: String = ""
var _current_anim: String = ""

var carried_root: Node3D
var _carry_key: String = ""
var _carry_nodes: Array[MeshInstance3D] = []
var carried_props: Dictionary = {}

# Walking & Look state
var yaw: float = 0.0
var pitch: float = -0.06
var cruiser_local_pos: Vector3 = Vector3(0.65, 1.28, 0.1)
var _was_driving: bool = false
var _lmb_held: bool = false
var _rmb_held: bool = false
var _current_interact: Dictionary = {}

# Weapons
var crew: CrewManager
var _pose: ArmPose
var _guns: Dictionary = {}       # id -> model in the hands, seen from behind
var _slung: Dictionary = {}      # id -> model on the back, the thigh or the belt
var view: ViewModel              # the weapon and the arms in first person
var _aim: float = 0.0            # 1 = looking through the sights
var _held: String = ""
var _pace: float = 0.0
var _climb: float = 0.0          # how far recoil has pushed the view up
var _beat: int = 0               # next sound of the reload
var _look_was: Vector2
var _far: float = 1100.0         # how far the camera sees out of doors
var _cool: float = 0.0
var _reload_left: float = 0.0
var _trigger_ready: bool = true
var _kick: float = 0.0
var _combat_time: float = 0.0    # keeps the body turned towards the aim for a moment
var aim_target: Creature = null

func _ready() -> void:
	_build_realistic_human()
	_build_camera()
	GameState.player_mode_changed.connect(_on_player_mode_changed)
	GameState.camera_view_changed.connect(_on_camera_view_changed)
	GameState.phase_changed.connect(_on_phase_changed)
	GameState.touch_interact_pressed.connect(_on_touch_interact)
	GameState.touch_lights_pressed.connect(_on_touch_lights)
	GameState.touch_door_pressed.connect(toggle_cruiser_door)
	NetworkManager.look_changed.connect(rebuild_look)
	GameState.touch_team_pressed.connect(func():
		if crew: crew.team_menu())
	GameState.touch_reload_pressed.connect(reload)
	GameState.touch_armor_pressed.connect(toggle_armor)
	GameState.armor_changed.connect(func():
		Armor.dress(human_model, NetworkManager.look["g"], GameState.armor == 1)
		_paint_arms())
	GameState.touch_drop_pressed.connect(drop_carried)
	GameState.touch_weapon_pressed.connect(GameState.next_weapon)

func rebuild_look() -> void:
	# The chosen face, hair and suit. Animations and hand poses hang on the skeleton, so they are made anew.
	if human_model:
		body_root.remove_child(human_model)
		human_model.queue_free()
	var look := NetworkManager.look
	human_model = Looks.build(look)
	human_model.rotation.y = PI # the people face +z, the player walks towards -z
	body_root.add_child(human_model)
	anim_player = Looks.add_animations(human_model, look["g"])
	if GameState.armor == 1:
		Armor.dress(human_model, look["g"], true)
	_anim_idle = "idle"
	_anim_walk = "walk"
	_anim_run = "run"
	_current_anim = "idle"
	anim_player.play("idle")
	_pose = ArmPose.new()
	Looks.skeleton(human_model).add_child(_pose)
	_pose.setup()
	_guns.clear()
	_slung.clear()
	for id in Weapons.ORDER:
		_guns[id] = Weapons.make_model(id)
		_guns[id].visible = false
		human_model.add_child(_guns[id])
	if view:
		_paint_arms()

func _paint_arms() -> void:
	view.paint(Color(0.155, 0.168, 0.185) if GameState.armor == 1 else Looks.SUIT_COLORS[NetworkManager.look["suit"]])

# Where a weapon hangs while it is not in the hands: bone, way the barrel points, way the sights point, grip.
const SLING := [
	["Bip01 Spine2", Vector3(0.36, 0.93, -0.05), Vector3(-0.93, 0.36, 0.0), Vector3(-0.045, 1.02, -0.160)],
	["Bip01 R Thigh", Vector3(0.0, -1.0, 0.05), Vector3(0, 0.05, 1.0), Vector3(-0.205, 0.90, -0.02)],
	["Bip01 L Thigh", Vector3(0.0, -1.0, 0.10), Vector3(0, 0.10, 1.0), Vector3(0.185, 0.95, 0.03)],
]

func _show_slung(held: String) -> void:
	var worn: Array = GameState.loadout.map(func(w): return w["id"])
	for id in Weapons.ORDER:
		var on: bool = id in worn and id != held
		if on and not _slung.has(id):
			var where: Array = SLING[Weapons.DEF[id]["slot"]]
			var sk := Looks.skeleton(human_model)
			var hook := BoneAttachment3D.new()
			hook.bone_name = where[0]
			sk.add_child(hook)
			var gun := Weapons.make_model(id)
			var at := Transform3D(Basis.looking_at(where[1], where[2]), where[3])
			gun.transform = sk.get_bone_global_rest(sk.find_bone(where[0])).affine_inverse() * at
			hook.add_child(gun)
			_slung[id] = gun
		if _slung.has(id):
			_slung[id].visible = on

func _build_realistic_human() -> void:
	body_root = Node3D.new()
	body_root.name = "ExplorerBody"
	add_child(body_root)

	rebuild_look()

	# Realistic 3D Carried Supply Props from Poly Haven!
	carried_root = Node3D.new()
	carried_root.position = Vector3(0.0, 1.02, -0.45)
	body_root.add_child(carried_root)

	var prop_defs := {
		"fuel":   {"path": "res://assets/props/metal_jerrycan.res", "scale": Vector3(0.95, 0.95, 0.95)},
		"food":   {"path": "res://assets/props/ammo_box.res", "scale": Vector3(0.85, 0.85, 0.85)},
		"parts":  {"path": "res://assets/props/metal_tool_chest.res", "scale": Vector3(0.75, 0.75, 0.75)},
		"medkit": {"path": "res://assets/props/medical_box.res", "scale": Vector3(0.95, 0.95, 0.95)},
		"tire":   {"path": "", "scale": Vector3(0.38, 0.38, 0.38)},
	}
	for k in prop_defs:
		var res: Resource = load(prop_defs[k]["path"]) if k != "tire" else CruiserBody.wheel_mesh(cruiser_ref)
		var inst: Node3D
		if res is PackedScene:
			inst = res.instantiate()
		else:
			inst = MeshInstance3D.new()
			inst.mesh = res
		inst.scale = prop_defs[k]["scale"]
		inst.visible = false
		carried_root.add_child(inst)
		carried_props[k] = inst
	for k in [["flare", "ammo_box", 1.2], ["ammo", "ammo_box", 1.5], ["cannon", "ammo_box", 1.7], ["weapon", "ammo_box", 1.9]]:
		var mi := MeshInstance3D.new()
		mi.mesh = load("res://assets/props/%s.res" % k[1])
		mi.scale = Vector3.ONE * float(k[2])
		mi.visible = false
		carried_root.add_child(mi)
		carried_props[k[0]] = mi

func _show_carried() -> void:
	# Two things in the arms and the third on the back; a tyre fills the arms by itself.
	var key := ""
	for c in GameState.carried:
		key += str(c["type"]) + "|"
	if key == _carry_key:
		return
	_carry_key = key
	for n in _carry_nodes:
		n.queue_free()
	_carry_nodes.clear()
	var kinds: Array = GameState.carried.map(func(c): return str(c["type"]).get_slice(":", 0))
	kinds.sort_custom(func(a, b): return a == "tire" and b != "tire")
	var front := 1 if "tire" in kinds else 2
	_stack(kinds.slice(0, front), false)
	_stack(kinds.slice(front), true)

func _stack(kinds: Array, on_back: bool) -> void:
	var top := 0.0
	for i in range(kinds.size()):
		var n := _carry_copy(kinds[i])
		var box: AABB = n.transform * n.mesh.get_aabb()
		if on_back: # flat against the shoulders
			n.position += Vector3(-box.get_center().x, 0.02 - box.position.y, 0.45 + 0.19 - box.position.z)
			box = n.transform * n.mesh.get_aabb()
		if i > 0:
			n.position.y += top - box.position.y + 0.01
			top += box.size.y
		else:
			top = box.end.y

func _carry_copy(kind: String) -> MeshInstance3D:
	var n: MeshInstance3D = carried_props[kind].duplicate()
	n.visible = true
	carried_root.add_child(n)
	_carry_nodes.append(n)
	return n

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 64.0
	camera.near = 0.08
	camera.far = 1100.0
	add_child(camera)

	# Explorer's Personal Headlamp Flashlight for walking out in the pitch-black Antarctic night!
	headlamp = SpotLight3D.new()
	headlamp.light_color = Color(0.95, 0.96, 1.0)
	headlamp.light_energy = 5.5
	headlamp.spot_range = 42.0
	headlamp.spot_angle = 36.0
	headlamp.spot_attenuation = 0.72
	headlamp.light_volumetric_fog_energy = 2.0
	camera.add_child(headlamp)

	view = ViewModel.new()
	camera.add_child(view)
	_paint_arms()

func wake_in_bedroom() -> void:
	# Beside one of the three beds of the men's or the women's room, facing the door side.
	var x := 7.15 if str(NetworkManager.look.get("g", "m")) == "m" else 0.15
	var at := world_ref.hq.global_position + Vector3(x, 3.7, 4.2 + 2.9 * (randi() % 3))
	at.y = world_ref.get_floor_height_for_player(at)
	_end_act()
	GameState.riding = false
	GameState.at_desk = false
	global_position = at
	GameState.player_world_pos = at
	yaw = PI * 0.5
	pitch = -0.04
	camera.global_position = at + Vector3(0.8, 1.8, 0)

func surface_at(p: Vector3, aboard: bool) -> String:
	if aboard:
		return "metal" if cruiser_ref.kind == "rover" else "floor"
	if world_ref.is_point_inside_warehouse(p) or not world_ref.get_abandoned_station_containing(p).is_empty():
		return "floor"
	var b := world_ref.building_at(p)
	return "floor" if b and b.covers(p) and not (b is Cave and (b as Cave).depth(p) < 0.3) else "snow"

var _step_state: Dictionary = {}

func _steps(moved: float, sprinting: bool, aboard: bool) -> void:
	if moved > 0.002:
		AudioManager.walk_steps(anim_player, _step_state, global_position, surface_at(global_position, aboard), -13.0 if sprinting else -16.0)

func reset_to_station_alpha() -> void:
	wake_in_bedroom()
	_reload_left = 0.0
	_cool = 0.0
	cruiser_local_pos = cruiser_ref.get_interior_entry_local_pos() if cruiser_ref else Vector3(0.5, 1.28, 0.1)
	_update_visibility()

func _on_phase_changed(new_phase: int) -> void:
	if new_phase == GameState.Phase.PLAYING:
		_on_player_mode_changed(GameState.player_mode)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_player_mode_changed(new_mode: int) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	if new_mode == GameState.PlayerMode.DRIVING:
		_was_driving = true
		_lmb_held = false
		_rmb_held = false
		body_root.visible = false
		GameState.interact_prompt_changed.emit(false, "", "")
	elif new_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER:
		camera.current = true
		if _was_driving and cruiser_ref:
			cruiser_local_pos = cruiser_ref.get_cockpit_stand_local_pos()
			yaw = 0.0
		_was_driving = false
		if not GameState.mobile_controls_enabled:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_update_visibility()
	elif new_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
		_was_driving = false
		camera.current = true
		if not GameState.mobile_controls_enabled:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_update_visibility()

func _on_camera_view_changed(_new_view: int) -> void:
	_update_visibility()

func _update_visibility() -> void:
	if GameState.player_mode == GameState.PlayerMode.DRIVING:
		body_root.visible = false
	else:
		body_root.visible = (GameState.camera_view == GameState.CameraView.THIRD_PERSON)

func _on_touch_interact() -> void:
	if GameState.phase != GameState.Phase.PLAYING or GameState.player_mode == GameState.PlayerMode.DRIVING:
		return
	if not GameState.can_switch_mode():
		return
	_trigger_current_interact()

func _on_touch_lights() -> void:
	if GameState.phase != GameState.Phase.PLAYING or GameState.player_mode == GameState.PlayerMode.DRIVING:
		return
	GameState.toggle_headlights()

func _input(event: InputEvent) -> void:
	if GameState.phase != GameState.Phase.PLAYING or GameState.ui_modal:
		_lmb_held = false
		return
	if GameState.player_mode == GameState.PlayerMode.DRIVING:
		_lmb_held = false
		_rmb_held = false
		return

	# Handle mouse-look in _input() so HUD panels NEVER block camera rotation inside or outside the cruiser!
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_lmb_held = mb.pressed
			if mb.pressed and not GameState.mobile_controls_enabled and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				# Ignore clicks on top-left touch toggle button
				if not (mb.position.x < 210.0 and mb.position.y < 62.0):
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
					_trigger_ready = false # this click only grabs the mouse
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_held = mb.pressed
	elif event is InputEventMouseMotion:
		if not GameState.mobile_controls_enabled and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _lmb_held or _rmb_held):
			var mm := event as InputEventMouseMotion
			yaw -= mm.relative.x * 0.0040 * _look_mul()
			pitch = clampf(pitch - mm.relative.y * 0.0036 * _look_mul(), deg_to_rad(-65.0), deg_to_rad(58.0))

func _unhandled_input(event: InputEvent) -> void:
	if GameState.phase != GameState.Phase.PLAYING or GameState.ui_modal:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_C: toggle_cruiser_door()
			KEY_T: crew.team_menu()
			KEY_R: reload()
			KEY_Q: GameState.next_weapon()
			KEY_1, KEY_2, KEY_3:
				var slot: int = event.physical_keycode - KEY_1
				var held := GameState.active_weapon()
				if not held.is_empty() and Weapons.DEF[held["id"]]["slot"] == slot:
					GameState.weapon_slot = -1
				else:
					GameState.draw_weapon(slot)
			KEY_X: toggle_armor()
			KEY_G: drop_carried()

	if event.is_action_pressed("toggle_view"):
		GameState.toggle_camera_view()
		return

	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_TAB or (event.keycode == KEY_ESCAPE and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		GameState.touch_menu_pressed.emit()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_lmb_held = false
		_rmb_held = false
		return

	if GameState.player_mode == GameState.PlayerMode.DRIVING:
		return

	if event.is_action_pressed("interact"):
		if not GameState.can_switch_mode():
			return
		get_viewport().set_input_as_handled()
		_trigger_current_interact()
	elif event.is_action_pressed("toggle_heater"):
		GameState.cycle_heater()
	elif event.is_action_pressed("toggle_lights"):
		GameState.toggle_headlights()

func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return

	if headlamp:
		# On the forehead, not at the camera: seen from behind it would light up the explorer's own back.
		headlamp.position = Vector3.ZERO
		if GameState.camera_view == GameState.CameraView.THIRD_PERSON and GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
			headlamp.global_position = global_position + Vector3(0, 1.66, 0) - camera.global_basis.z * 0.42
		var need_headlamp := GameState.is_night_time() or GameState.storm_intensity > 0.30 or GameState.time_of_day < 6.8 or GameState.time_of_day > 17.2
		headlamp.visible = (
			GameState.phase == GameState.Phase.PLAYING and
			GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and
			not GameState.is_in_warehouse and
			not GameState.in_hq and
			GameState.headlights_on and
			(need_headlamp or GameState.in_ruin)
		)

	_show_carried()
	if not _act.is_empty():
		GameState.consume_touch_look()
		_process_act(delta)
		_publish_pose()
		return
	_update_weapon(delta)

	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
		var tlook := GameState.consume_touch_look()
		if tlook != Vector2.ZERO:
			yaw -= tlook.x * 0.0052 * _look_mul()
			pitch = clampf(pitch - tlook.y * 0.0046 * _look_mul(), deg_to_rad(-65.0), deg_to_rad(58.0))
		_process_outside_walk(delta)
		_scan_outside_interactables()
	elif GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER:
		var tlook2 := GameState.consume_touch_look()
		if tlook2 != Vector2.ZERO:
			yaw -= tlook2.x * 0.0052
			pitch = clampf(pitch - tlook2.y * 0.0046, deg_to_rad(-65.0), deg_to_rad(58.0))
		_process_cruiser_interior_walk(delta)
		_scan_interior_interactables()

	_publish_pose()

func _publish_pose() -> void:
	if NetworkManager.is_multiplayer:
		var anim_key := "down" if GameState.down_for > 0.0 else "sit" if GameState.riding or GameState.at_desk else str(_act.get("kind", "idle"))
		if _current_anim == _anim_run and _anim_run != "":
			anim_key = "run"
		elif _current_anim == _anim_walk and _anim_walk != "":
			anim_key = "walk"
		NetworkManager.local_pose = {
			"mode": GameState.player_mode,
			"lx": cruiser_local_pos.x, "ly": cruiser_local_pos.y, "lz": cruiser_local_pos.z,
			"wx": global_position.x, "wy": global_position.y, "wz": global_position.z,
			"yaw": yaw, "anim": anim_key,
			"room_name": GameState.current_room_name,
			"status_text": "กำลังขับรถ" if GameState.player_mode == GameState.PlayerMode.DRIVING else "",
			"is_sleeping": NetworkManager.is_local_sleeping
		}

func toggle_cruiser_door() -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return
	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and global_position.distance_to(cruiser_ref.get_exterior_door_world_pos()) > 7.0:
		GameState.notify("อยู่ไกลจากประตูรถเกินไป", "warn")
		return
	if not GameState.cruiser_door_open and cruiser_ref.rolling():
		GameState.notify("จอดรถก่อนจึงเปิดประตูได้", "warn")
		return
	if GameState.cruiser_door_open:
		AudioManager.play_sfx("door_slam", -6.0)
	if crew:
		crew.door_by_crew = false
	cruiser_ref.toggle_door()

# ------------------------------------------------------------------ weapons
func toggle_armor() -> void:
	# On and off at the rack in the truck; outside it can be folded onto the back and put on again.
	if GameState.phase != GameState.Phase.PLAYING or GameState.down_for > 0.0 or not _act.is_empty():
		return
	if GameState.player_mode == GameState.PlayerMode.DRIVING:
		GameState.notify("ลุกจากที่นั่งคนขับก่อน จึงใส่หรือถอดชุดเกราะได้", "warn")
		return
	var aboard := GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER
	match GameState.armor:
		1:
			GameState.set_armor(0 if aboard else 2)
			AudioManager.play_sfx("armor_off")
			GameState.notify("แขวนชุดเกราะไว้ที่ราวแล้ว กำลังชาร์จ (%d%%)" % int(GameState.armor_power) if aboard else "ถอดชุดเกราะพับสะพายหลังไว้ กดใส่ได้อีกเมื่อต้องการ", "info")
		2:
			GameState.set_armor(1)
			AudioManager.play_sfx("armor_on")
			GameState.notify("ใส่ชุดเกราะแล้ว (แบต %d%%)" % int(GameState.armor_power), "good")
		_:
			if not aboard:
				GameState.notify("ชุดเกราะอยู่ในรถ ขึ้นไปใส่ในรถก่อน", "warn")
			elif GameState.suits_free() <= 0:
				GameState.notify("ชุดเกราะมีคนใส่ครบ 3 ชุดแล้ว", "warn")
			else:
				GameState.set_armor(1)
				AudioManager.play_sfx("armor_on")
				GameState.notify("ใส่ชุดเกราะแล้ว (แบต %d%%) ไม่หนาว วิ่งไว ทนขึ้น เหนื่อยและหิวช้าลง" % int(GameState.armor_power), "good")

# ------------------------------------------------------------------ sitting down to eat, lying down to sleep
const FALLEN := Transform3D(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(0, 0.16, 0.85))
const LYING := Transform3D(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(0, 0.84, 0.85)) # flat on the back, relative to someone facing +z
var _act: Dictionary = {} # kind, at, yaw, back (where to stand up), t

func _begin_act(s: Dictionary) -> void:
	_act = {"kind": s["kind"], "at": world_ref.hq.global_position + s["place"], "yaw": deg_to_rad(s["yaw"]) + PI, "back": global_position, "look": yaw, "t": 0.0, "done": 0}
	GameState.weapon_slot = -1
	_apply_interact_prompt({})
	body_root.visible = true
	carried_root.visible = false
	global_position = _act["at"]
	yaw = _act["yaw"]
	body_root.rotation = Vector3(0, yaw, 0)
	var lie: bool = _act["kind"] == "lie"
	human_model.transform = Transform3D(Basis(Vector3.UP, PI)) * (LYING if lie else Transform3D.IDENTITY)
	_current_anim = "idle" if lie else "sit"
	anim_player.play(_current_anim, 0.2)
	anim_player.speed_scale = 0.3 if lie else 1.0

func _end_act() -> void:
	if _act.is_empty():
		return
	global_position = _act["back"]
	yaw = _act["look"]
	_act = {}
	human_model.transform = Transform3D(Basis(Vector3.UP, PI))
	carried_root.visible = true
	_current_anim = ""
	_update_visibility()

func _process_act(delta: float) -> void:
	var a := _act
	a["t"] += delta
	var t: float = a["t"]
	var lie: bool = a["kind"] == "lie"
	if GameState.down_for > 0.0 or GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE:
		_end_act()
		return
	var face := Vector3(-sin(a["yaw"]), 0, -cos(a["yaw"])) # the way a seated person looks; a sleeper's feet point there too
	var side := Vector3(-face.z, 0, face.x)
	var focus: Vector3 = a["at"] + Vector3(0, 1.0, 0)
	var eye := focus + (face * 1.9 + side * 0.5 + Vector3(0, 1.25, 0) if lie else face * 1.7 + side * 1.0 + Vector3(0, 0.75, 0))
	eye = focus.lerp(eye, clampf(world_ref.trace(focus, eye) - 0.06, 0.2, 1.0))
	camera.current = true
	camera.global_position = camera.global_position.lerp(eye, minf(1.0, delta * 7.0))
	camera.look_at(focus, Vector3.UP)
	GameState.player_world_pos = global_position
	if lie:
		if a["done"] == 0 and t > 1.2:
			a["done"] = 1
			var f := GameState.fuel # the building has its own heating
			GameState.fuel = maxf(f, 20.0)
			GameState.sleep_in_quarters()
			GameState.crew_stamina = 100.0
			GameState.fuel = f
		if t > 3.0:
			_end_act()
	else:
		# Spoon by spoon; walking away early leaves the rest on the plate.
		GameState.crew_hunger = minf(100.0, GameState.crew_hunger + delta * 28.0)
		GameState.crew_warmth = minf(100.0, GameState.crew_warmth + delta * 12.0)
		GameState.crew_stamina = minf(100.0, GameState.crew_stamina + delta * 7.0)
		if t > 0.6 + 1.4 * a["done"]:
			a["done"] += 1
			AudioManager.play_sfx("eat", -4.0, 1.0 + 0.06 * a["done"])
		if (t > 3.6 and GameState.crew_hunger >= 99.5) or (t > 0.8 and _get_walk_input().length() > 0.4):
			if GameState.crew_hunger >= 99.5:
				GameState.notify("อิ่มแล้ว! พร้อมออกเดินทาง", "good")
			_end_act()

func _can_fight() -> bool:
	return GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and not GameState.ui_modal

func _look_mul() -> float:
	return camera.fov / 64.0 # slower through a telescope

# What is heard while reloading: part of the way through, sound.
const BEATS := {
	"rifle": [[0.02, "bolt"], [0.18, "mag_out"], [0.54, "mag_in"], [0.76, "bolt"]],
	"carbine": [[0.12, "mag_out"], [0.50, "mag_in"], [0.76, "bolt_home"]],
	"pistol": [[0.08, "pistol_out"], [0.48, "pistol_in"], [0.76, "slide_home"]],
	"hmg": [[0.10, "mag_out"], [0.46, "mag_in"], [0.60, "shell_in"], [0.80, "bolt_home"]],
	"fifty": [[0.12, "mag_out"], [0.52, "mag_in"], [0.78, "bolt_home"]],
	"launcher": [[0.08, "pistol_out"], [0.26, "shell_in"], [0.38, "shell_in2"], [0.50, "shell_in"], [0.62, "shell_in2"], [0.82, "shell_load"]],
	"shotgun": [[0.30, "shell_in"]],
}

func reload() -> void:
	var w := GameState.active_weapon()
	if w.is_empty() or w["id"] == "knife" or _reload_left > 0.0 or not _can_fight():
		return
	var d: Dictionary = Weapons.DEF[w["id"]]
	if int(w["mag"]) >= int(d["mag"]):
		return
	if int(GameState.ammo_carried.get(d["ammo"], 0)) <= 0:
		GameState.notify("%sหมดแล้ว! เติมได้ที่ตู้ปืนในรถหรือห้องเก็บอาวุธ" % Weapons.AMMO[d["ammo"]]["name"], "warn")
		return
	_reload_left = d["reload"]
	_beat = 0

func _update_reload(delta: float, w: Dictionary, d: Dictionary) -> void:
	_reload_left -= delta
	var part := 1.0 - maxf(0.0, _reload_left) / float(d["reload"])
	var beats: Array = BEATS[w["id"]]
	while _beat < beats.size() and part >= float(beats[_beat][0]):
		var snd: String = beats[_beat][1]
		if snd == "shell_in" and randf() < 0.5:
			snd = "shell_in2"
		AudioManager.play_sfx(snd, -7.0, randf_range(0.97, 1.03))
		_beat += 1
	if _reload_left > 0.0:
		return
	var one: bool = w["id"] == "shotgun" # shell by shell, and a shot may come in between
	var take := mini(1 if one else int(d["mag"]) - int(w["mag"]), int(GameState.ammo_carried[d["ammo"]]))
	GameState.ammo_carried[d["ammo"]] -= take
	w["mag"] = int(w["mag"]) + take
	if one:
		if int(w["mag"]) < int(d["mag"]) and int(GameState.ammo_carried[d["ammo"]]) > 0:
			_reload_left = d["reload"]
			_beat = 0
		else:
			AudioManager.play_sfx("pump", -6.0)
			view._since = 0.2
			_cool = 0.45

func _later(sec: float, id: String, act: Callable) -> void:
	# The action works a moment after the shot, if the same gun is still in the hands.
	get_tree().create_timer(sec, false).timeout.connect(func():
		if GameState.active_weapon().get("id", "") == id: act.call())

func _update_weapon(delta: float) -> void:
	_cool = maxf(0.0, _cool - delta)
	_kick = lerpf(_kick, 0.0, minf(1.0, delta * 9.0))
	_combat_time = maxf(0.0, _combat_time - delta)
	var w := GameState.active_weapon()
	var ready := _can_fight() and not w.is_empty() and GameState.carrying_type == "" and GameState.down_for <= 0.0 and _act.is_empty()
	var id: String = w["id"] if ready else ""
	var first := GameState.camera_view == GameState.CameraView.FIRST_PERSON
	GameState.is_aiming = ready and id != "knife"
	if id != _held:
		GameState.aim_held = false
		if id != "":
			AudioManager.play_sfx("draw" if Weapons.DEF[id]["two"] else "draw_small", -5.0)
			_cool = maxf(_cool, 0.32)
		_held = id
		_reload_left = 0.0
		_trigger_ready = false
	_show_slung(id)
	for g in Weapons.ORDER:
		_guns[g].visible = id == g and not first
	view.take(id if first else "")
	NetworkManager.held = "" if id == "" else id[0] + ("a" if _combat_time > 0.0 or _aim > 0.5 else "l") + str(clampi(roundi((pitch + 0.8) / 1.6 * 9.0), 0, 9))
	var trigger := (_lmb_held and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) or GameState.fire_held
	if not trigger:
		_trigger_ready = true
	if _pose:
		_pose.hold = ArmPose.BOX if GameState.carrying_type != "" else id
		_pose.gun = _guns.get(id)
		_pose.aiming = _combat_time > 0.0 or _aim > 0.3 or id == "knife"
		_pose.pitch = pitch
		_pose.busy = 0.0 if _reload_left <= 0.0 else clampf(1.0 - _reload_left / float(Weapons.DEF[id]["reload"]), 0.02, 0.98)
	if GameState.carrying_type != "" and trigger and _trigger_ready and _can_fight() and combat_near():
		_trigger_ready = false
		while not GameState.carried.is_empty():
			drop_carried()
		if GameState.weapon_slot < 0:
			GameState.weapon_slot = 0
	var want_aim := ready and id != "knife" and _reload_left <= 0.0 and _cool < 0.9 and (GameState.aim_held or (_rmb_held and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED))
	_aim = move_toward(_aim, 1.0 if want_aim else 0.0, delta * 5.5)
	GameState.aim_amount = _aim if first else _aim * 0.5
	GameState.through_scope = first and view.scoped()
	var zoom: float = float(Weapons.DEF[id]["zoom"]) if id != "" else 64.0
	if not first:
		zoom = maxf(zoom, 44.0)
	elif id in ["rifle", "fifty"] and not view.scoped():
		zoom = 50.0
	camera.fov = lerpf(64.0, zoom, smoothstep(0.0, 1.0, _aim)) if GameState.player_mode != GameState.PlayerMode.DRIVING else 64.0
	if _climb > 0.0: # the muzzle settles again
		var back := minf(_climb, delta * (0.05 + _climb * 4.0))
		_climb -= back
		pitch -= back * 0.75
	var turned := Vector2(wrapf(yaw - _look_was.x, -PI, PI), pitch - _look_was.y)
	_look_was = Vector2(yaw, pitch)
	if first:
		view.aim = smoothstep(0.0, 1.0, _aim)
		view.reload_at = -1.0 if _reload_left <= 0.0 else 1.0 - _reload_left / float(Weapons.DEF[id]["reload"])
		var blocked := 0.0
		if ready:
			var e := camera.global_position
			blocked = 1.0 - smoothstep(0.35, 0.95, world_ref.trace(e, e - camera.global_basis.z * 1.1) * 1.1)
		view.update(delta, turned, _pace, _pace > 4.6, blocked, not w.is_empty() and int(w["mag"]) <= 0)
	if not ready:
		_reload_left = 0.0
		aim_target = null
		GameState.sights_on_target = false
		return

	var d: Dictionary = Weapons.DEF[id]
	if _reload_left > 0.0:
		_update_reload(delta, w, d)
	var fwd := -camera.global_basis.z
	var head := global_position + Vector3(0, 1.55, 0)
	var eye := camera.global_position + fwd * maxf(0.0, (head - camera.global_position).dot(fwd))
	aim_target = _find_target(eye, fwd, float(d["range"]))
	GameState.sights_on_target = aim_target != null
	if not trigger or _cool > 0.0 or not (_trigger_ready or d["auto"]):
		return
	if _reload_left > 0.0:
		if id == "shotgun" and int(w["mag"]) > 0 and _trigger_ready:
			_reload_left = 0.0 # enough shells for now
		else:
			return
	_trigger_ready = false
	_combat_time = 2.0
	if id == "knife":
		_cool = d["rate"]
		view.slash()
		_pose.swing = 1.0
		AudioManager.play_sfx(["knife_swing", "knife_swing2"].pick_random(), -5.0, randf_range(0.94, 1.08))
		SharedWorld.I.shot(id, eye, fwd)
		_later(0.13, id, func(): Combat.I.stab(global_position + Vector3(0, 1.45, 0), -camera.global_basis.z, self))
		return
	if int(w["mag"]) <= 0:
		AudioManager.play_sfx("dry", -4.0)
		_cool = 0.35
		reload()
		return
	w["mag"] = int(w["mag"]) - 1
	_cool = d["rate"]
	var aim := fwd
	if aim_target and GameState.mobile_controls_enabled:
		aim = (aim_target.centre() - eye).normalized()
	var gun: Node3D = _guns[id]
	var muzzle := view.muzzle() if first else gun.global_transform * (d["muzzle"] as Vector3)
	var side := camera.global_basis.x
	Combat.I.fire(id, eye, aim, muzzle, self, lerpf(1.25 + _pace * 0.10, 0.30, _aim))
	view.shot(float(d["kick"]))
	_pose.kick = float(d["kick"])
	_kick = maxf(_kick, float(d["kick"]))
	var up := float(d["kick"]) * lerpf(0.040, 0.024, _aim)
	_climb += up
	pitch = clampf(pitch + up, deg_to_rad(-65.0), deg_to_rad(58.0))
	yaw += randf_range(-0.35, 0.35) * up
	var port := func(): Combat.I.drop_case(id, view.eject() if first else gun.global_transform * (d["eject"] as Vector3), side)
	match id:
		"shotgun":
			_later(0.24, id, func(): AudioManager.play_sfx("pump", -5.0, randf_range(0.97, 1.03)))
			_later(0.40, id, port)
		"rifle":
			_later(0.36, id, func(): AudioManager.play_sfx("bolt", -5.0, randf_range(0.97, 1.03)))
			_later(0.60, id, port)
		"launcher":
			pass # the cases stay in the drum
		_:
			port.call()
	if int(w["mag"]) <= 0:
		_later(0.35 if id != "rifle" else 1.0, id, reload)

func combat_near() -> bool:
	for c in Combat.I.wildlife.alive():
		if c.global_position.distance_to(global_position) < 30.0:
			return true
	return false

func _find_target(eye: Vector3, fwd: Vector3, far: float) -> Creature:
	# On a touch screen shots bend towards an animal near the middle of the view.
	var best: Creature = null
	var limit := deg_to_rad(11.0 if GameState.mobile_controls_enabled else 2.0)
	for c in Combat.I.wildlife.alive():
		var to := c.centre() - eye
		var dist := to.length()
		if dist > far:
			continue
		var off := maxf(0.0, fwd.angle_to(to) - atan2(0.6, dist))
		if off < limit and world_ref.trace(eye, c.centre()) > 0.93:
			limit = off
			best = c
	return best

func drop_carried() -> void:
	if GameState.carrying_type == "" or GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE:
		return
	var way := yaw + (GameState.carried.size() - 2) * 0.6 # side by side, not one inside the other
	var at := global_position + Vector3(-sin(way), 0, -cos(way)) * 0.8
	at = world_ref.resolve_people(global_position, at)
	at.y = world_ref.get_floor_height_for_player(at)
	var c: Dictionary = GameState.carried.pop_back()
	world_ref.drop_item(c["type"], c["label"], c["amount"], at)
	AudioManager.play_sfx("impact", -14.0)

func _pick_loot(type: String, label: String, amount: float) -> bool:
	# Ammunition goes into the pouches and a gun over the shoulder; everything else is carried in the hands.
	var kind := type.get_slice(":", 0)
	var id := type.get_slice(":", 1)
	if kind == "ammo":
		var left := GameState.add_ammo(id, int(amount))
		if left < int(amount):
			AudioManager.play_sfx("mag_in", -6.0)
			GameState.notify("เก็บ %s +%d" % [label, int(amount) - left], "good")
			if left > 0 and not GameState.hands_full():
				GameState.pickup_supply(type, label, left)
			return true
	elif kind == "weapon" and GameState.carried_like(id).is_empty():
		GameState.notify("ได้ %s แล้ว!%s" % [label, _gun_keys()], "good")
		GameState.give_weapon(id, int(Weapons.DEF[id]["mag"]))
		return true
	return GameState.pickup_supply(type, label, amount)

func _gun_keys() -> String:
	return "" if GameState.mobile_controls_enabled else " [คลิกซ้าย] ยิง  [คลิกขวา] เล็ง  [R] บรรจุ  [1][2][3] เลือกอาวุธ"

func armory_menu() -> void:
	var opt: Array = []
	for id in Weapons.ORDER:
		if int(GameState.armory.get(id, 0)) > 0 and GameState.carried_like(id).get("id", "") != id:
			opt.append(["พก %s (เหลือ %d)" % [Weapons.DEF[id]["name"], GameState.armory[id]], func():
				var old := GameState.give_weapon(id, int(Weapons.DEF[id]["mag"]))
				if not old.is_empty(): # the other one goes back on the rack
					GameState.armory[old["id"]] += 1
				GameState.armory[id] -= 1
				var a: String = Weapons.DEF[id]["ammo"]
				GameState.add_ammo(a, int(Weapons.AMMO[a]["box"]))
				GameState.notify("พก %s แล้ว!%s" % [Weapons.DEF[id]["name"], _gun_keys()], "good")
				armory_menu()])
	if GameState.guns_carried() > 0:
		opt.append(["เติมกระสุนให้เต็มกระเป๋า", func():
			for w in GameState.loadout:
				if w["id"] != "knife":
					GameState.add_ammo(Weapons.DEF[w["id"]]["ammo"], 999)
			AudioManager.play_sfx("mag_in", -6.0)
			armory_menu()])
	opt.append(["ยกปืนหรือลังกระสุนไปไว้ในรถ", _armory_carry_menu])
	opt.append(["ปิด", func(): pass])
	GameState.panel_requested.emit("ห้องเก็บอาวุธ", "พกติดตัวได้ 3 ชิ้น: ปืนยาว 1 ปืนสั้น 1 มีด 1 ที่เหลือยกไปเก็บในตู้ปืนของรถ เพื่อนจะหยิบไปใช้เองตอนลงจากรถ
" + _loadout_text(), opt)

func _armory_carry_menu() -> void:
	var opt: Array = []
	for id in ["shotgun", "rifle", "carbine", "hmg", "fifty", "launcher"]:
		if int(GameState.armory[id]) > 0:
			opt.append(["ยก %s" % Weapons.DEF[id]["name"], func():
				if GameState.pickup_supply("weapon:" + id, Weapons.DEF[id]["name"], 1.0):
					GameState.armory[id] -= 1])
	for a in Weapons.AMMO:
		opt.append(["ยกลัง%s (%d นัด)" % [Weapons.AMMO[a]["name"], int(Weapons.AMMO[a]["box"]) * 2], func():
			GameState.pickup_supply("ammo:" + a, "ลัง" + Weapons.AMMO[a]["name"], float(Weapons.AMMO[a]["box"]) * 2.0)])
	for k in Weapons.ROUNDS:
		opt.append(["ยกลัง%s (%d นัด)" % [Weapons.ROUNDS[k]["name"], Weapons.ROUNDS[k]["box"]], func():
			GameState.pickup_supply("cannon:" + k, "ลัง" + Weapons.ROUNDS[k]["name"], float(Weapons.ROUNDS[k]["box"]))])
	opt.append(["กลับ", armory_menu])
	GameState.panel_requested.emit("ยกของไปไว้ในรถ", "วางได้ที่ห้องเก็บเสบียงหรือตู้ปืนในรถ", opt)

func _loadout_text() -> String:
	var bits: Array[String] = []
	for w in GameState.loadout:
		if w["id"] == "knife":
			bits.append("มีด")
			continue
		var a: String = Weapons.DEF[w["id"]]["ammo"]
		bits.append("%s %d+%d" % [Weapons.DEF[w["id"]]["short"], w["mag"], GameState.ammo_carried[a]])
	return "ติดตัว: " + (", ".join(bits) if not bits.is_empty() else "ไม่มีปืน")

func locker_menu() -> void:
	var opt: Array = []
	var shown: Dictionary = {}
	for w in GameState.locker_weapons:
		if shown.has(w["id"]):
			continue
		shown[w["id"]] = true
		opt.append(["หยิบ %s" % Weapons.DEF[w["id"]]["name"], func():
			GameState.locker_weapons.erase(w)
			var old := GameState.give_weapon(w["id"], int(w["mag"]))
			if not old.is_empty():
				GameState.locker_weapons.append(old)
			_fill_from_locker()
			locker_menu()])
	if GameState.guns_carried() > 0:
		opt.append(["เติมกระสุนจากตู้", func():
			_fill_from_locker()
			locker_menu()])
		for w in GameState.loadout:
			if w["id"] == "knife":
				continue
			opt.append(["เก็บ %s เข้าตู้" % Weapons.DEF[w["id"]]["name"], func():
				var a: String = Weapons.DEF[w["id"]]["ammo"]
				GameState.loadout.erase(w)
				GameState.weapon_slot = -1
				GameState.locker_weapons.append(w)
				GameState.locker_ammo[a] = int(GameState.locker_ammo.get(a, 0)) + int(GameState.ammo_carried[a])
				GameState.ammo_carried[a] = 0
				AudioManager.play_sfx("click")
				locker_menu()])
	opt.append(["ปิด", func(): pass])
	var guns: Array[String] = []
	for w in GameState.locker_weapons:
		guns.append(Weapons.DEF[w["id"]]["short"])
	var shells: Array[String] = []
	for a in Weapons.AMMO:
		if int(GameState.locker_ammo.get(a, 0)) > 0:
			shells.append("%s %d" % [Weapons.AMMO[a]["name"], GameState.locker_ammo[a]])
	GameState.panel_requested.emit("ตู้ปืนในรถ", "ในตู้: %s\nกระสุน: %s\n%s" % [", ".join(guns) if not guns.is_empty() else "ว่าง", ", ".join(shells) if not shells.is_empty() else "ไม่มี", _loadout_text()], opt)

func _fill_from_locker() -> void:
	for w in GameState.loadout:
		if w["id"] == "knife":
			continue
		var a: String = Weapons.DEF[w["id"]]["ammo"]
		GameState.locker_ammo[a] = GameState.add_ammo(a, int(GameState.locker_ammo.get(a, 0)))
	AudioManager.play_sfx("mag_in", -6.0)

func _get_walk_input() -> Vector2:
	if GameState.ui_modal or GameState.down_for > 0.0:
		return Vector2.ZERO
	var fwd := Input.get_axis("move_backward", "move_forward") + GameState.touch_move.y
	var strafe := Input.get_axis("turn_left", "turn_right") + GameState.touch_move.x
	var v := Vector2(strafe, fwd)
	if v.length() > 1.0:
		v = v.normalized()
	return v

func _update_human_animation(moving: bool, sprinting: bool) -> void:
	if GameState.armor == 1 and Engine.get_process_frames() % 20 == 0:
		Armor.show_power(human_model, GameState.armor_power)
	if not anim_player:
		return
	var target := _anim_idle
	var jog := GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and not GameState.in_hq
	if moving:
		target = _anim_run if sprinting or jog else _anim_walk
	if target != "" and target != _current_anim:
		anim_player.play(target, 0.18)
		_current_anim = target
	# Steps keep up with the ground
	anim_player.speed_scale = 1.0 if not moving else (1.8 if sprinting else (1.12 if jog else 2.1)) * (1.18 if GameState.suit_live() else 1.0)

func _process_outside_walk(delta: float) -> void:
	if not GameState.gunning: camera.current = true
	var inp := _get_walk_input()
	var sprinting := (Input.is_action_pressed("low_gear") or GameState.touch_sprint_or_low_gear) and GameState.carrying_type == "" and GameState.crew_stamina > 12.0
	var fatigue_mul := 0.58 if GameState.crew_stamina < 18.0 else 1.0
	var suit := Armor.FAST if GameState.suit_live() else 1.0
	var speed := (5.8 if sprinting else 3.6) * suit * (0.82 if GameState.carrying_type != "" else 1.0) * fatigue_mul
	if GameState.webbed > 0.0:
		GameState.webbed -= delta
		speed *= 0.38
	if sprinting and inp.length() > 0.1:
		GameState.crew_stamina = maxf(0.0, GameState.crew_stamina - 3.5 * (Armor.TIRING if GameState.suit_live() else 1.0) * delta)
		if GameState.suit_live():
			GameState.use_suit(Armor.USE_RUN * delta)

	var fwd_vec := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right_vec := Vector3(cos(yaw), 0.0, -sin(yaw))
	var move := (fwd_vec * inp.y + right_vec * inp.x) * speed * delta

	var old_pos := global_position
	var next_pos := old_pos + move

	if world_ref:
		next_pos = world_ref.resolve_people(old_pos, next_pos)
	if cruiser_ref:
		next_pos = cruiser_ref.push_outside_hull(next_pos)

	if world_ref:
		next_pos.y = world_ref.get_floor_height_for_player(next_pos)
		GameState.is_in_warehouse = world_ref.is_point_inside_warehouse(next_pos)
		var ab_st := world_ref.get_abandoned_station_containing(next_pos)
		GameState.is_in_abandoned_station = not ab_st.is_empty()
		var bd := world_ref.building_at(next_pos)
		var room := bd.room_at(next_pos) if bd and bd.covers(next_pos) else ""
		GameState.in_hq = room != "" and bd == world_ref.hq
		GameState.in_ruin = room != "" and bd != world_ref.hq and not (bd is Cave and (bd as Cave).depth(next_pos) < 0.35)
		camera.far = lerpf(camera.far, 130.0 if GameState.in_cave != "" else _far, 0.1) if absf(camera.far - (130.0 if GameState.in_cave != "" else _far)) > 1.0 else camera.far
		if room != "":
			GameState.current_room_name = room
		elif GameState.is_in_warehouse:
			GameState.current_room_name = "โรงเก็บเสบียง (Station Alpha Warehouse)"
		elif GameState.is_in_abandoned_station:
			GameState.current_room_name = str(ab_st["name"])
		elif next_pos.length() < 60.0:
			GameState.current_room_name = "ลานศูนย์วิจัย Alpha"
		else:
			var bname := world_ref.get_biome_name_at(next_pos.x, next_pos.z)
			GameState.current_room_name = "%s (ภายนอกรถ)" % bname

	global_position = next_pos
	GameState.player_world_pos = global_position

	var is_moving := move.length() > 0.002
	var went := Vector2(next_pos.x - old_pos.x, next_pos.z - old_pos.z).length()
	_steps(went, sprinting, false)
	_pace = lerpf(_pace, went / maxf(delta, 0.001), minf(1.0, delta * 10.0))
	if _combat_time > 0.0 or _aim > 0.1:
		body_root.rotation.y = lerp_angle(body_root.rotation.y, yaw, delta * 16.0)
	elif is_moving:
		var target_body_yaw := atan2(-move.x, -move.z)
		body_root.rotation.y = lerp_angle(body_root.rotation.y, target_body_yaw, delta * 11.0)
	else:
		body_root.rotation.y = lerp_angle(body_root.rotation.y, yaw, delta * 6.0)
	_update_human_animation(is_moving, sprinting)

	var head_pos := global_position + Vector3(0.0, 1.62, 0.0)
	if GameState.camera_view == GameState.CameraView.FIRST_PERSON:
		camera.global_position = head_pos
		camera.rotation = Vector3(pitch, yaw, 0.0)
	else:
		var indoors := GameState.in_hq or GameState.in_ruin
		var dist := 2.75 if GameState.is_in_warehouse else (2.3 if indoors else 3.4)
		var cam_dir := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
		var desired := head_pos + cam_dir * dist + Vector3(0.0, 0.30 if not indoors else 0.12, 0.0)
		var look_at_pt := head_pos + Vector3(0, 0.05, 0)
		dist = lerpf(dist, dist * 0.62, _aim)
		desired = head_pos + cam_dir * dist + Vector3(0.0, 0.30 if not indoors else 0.12, 0.0)
		if GameState.is_aiming: # over the right shoulder, so the sights are clear of the body
			var shoulder := right_vec * 0.55
			desired += shoulder
			look_at_pt += shoulder
		if world_ref and GameState.is_in_warehouse:
			var wc := world_ref.warehouse_center
			desired.x = clampf(desired.x, wc.x - 6.4, wc.x + 6.4)
			desired.z = clampf(desired.z, wc.z - 7.3, wc.z + 7.3)
			desired.y = clampf(desired.y, wc.y + 1.0, wc.y + 4.7)
		else:
			if cruiser_ref and cruiser_ref.is_point_inside_exterior_box(desired):
				# Pull camera closer to explorer's shoulder instead of clipping into Snow Cruiser hull!
				for near in [1.65, 1.1, 0.6]:
					desired = head_pos + cam_dir * near + Vector3(0.0, 0.25, 0.0)
					if not cruiser_ref.is_point_inside_exterior_box(desired):
						break
			if world_ref:
				if indoors or world_ref.building_at(desired, 1.0):
					var free := world_ref.trace(head_pos, desired)
					if free < 1.0:
						desired = head_pos.lerp(desired, maxf(0.12, free - 0.16 / maxf(0.2, head_pos.distance_to(desired))))
				if not indoors and world_ref.building_at(desired) == null:
					desired.y = maxf(desired.y, world_ref.get_terrain_height(desired.x, desired.z) + 0.55)
		camera.global_position = camera.global_position.lerp(desired, minf(1.0, delta * (24.0 if GameState.is_aiming or indoors else 14.0)))
		if camera.global_position.distance_squared_to(look_at_pt) > 0.01:
			camera.look_at(look_at_pt, Vector3.UP)

func _place_taken(bd: Building, at: Vector3) -> bool:
	# A chair or bed in a building, used by the staff or by a friend.
	if bd.taken(at):
		return true
	var p := bd.global_position + at
	return crew.members.any(func(m): return m.puppet and m.visible and not m.aboard and m.global_position.distance_to(p) < 0.8) \
		or SharedWorld.I.friends().any(func(f): return not f.aboard and f.global_position.distance_to(p) < 0.7)

# --- the chair in the control room: one player at a time, and the others see who has it
func sit_at_desk() -> bool:
	var who := NetworkManager.friend_near(cruiser_ref.plan["console"])
	if who != "":
		GameState.notify("%s นั่งควบคุมอยู่ รอให้ลุกก่อน" % who, "warn")
		return false
	if cruiser_ref.control.companion_at_desk() == "": # otherwise look over their shoulder
		GameState.at_desk = true
		GameState.weapon_slot = -1
		cruiser_local_pos = cruiser_ref.plan["console"]
		yaw = PI * 0.5
	return true

func leave_desk() -> void:
	if GameState.at_desk:
		GameState.at_desk = false
		cruiser_local_pos = cruiser_ref.plan["console"] + Vector3(0.25, 0, 0.60)
		_current_anim = ""

## Two people sat down in the same moment: the one who came to the room first keeps the seat.
func _share_seat(at: Vector3) -> bool:
	var p := NetworkManager.sitting_at(at)
	if p.is_empty() or NetworkManager.rank(str(p.get("player_id", ""))) > NetworkManager.rank(NetworkManager.player_id):
		return true
	GameState.notify("%s นั่งก่อนแล้ว" % str(p.get("name", "เพื่อน")), "warn")
	return false

func _process_desk() -> void:
	var vr := cruiser_ref.visual_root
	cruiser_local_pos = cruiser_ref.plan["console"]
	global_position = vr.to_global(cruiser_local_pos)
	GameState.player_world_pos = global_position
	GameState.current_room_name = cruiser_ref.get_room_name_at_local_pos(cruiser_local_pos)
	yaw = PI * 0.5
	body_root.global_basis = vr.global_basis.rotated(vr.global_basis.y.normalized(), yaw)
	if _current_anim != "sit":
		_current_anim = "sit"
		anim_player.play("sit", 0.15)
		anim_player.speed_scale = 1.0
	camera.global_position = vr.to_global(cruiser_local_pos + Vector3(0, 1.25, 0))
	camera.look_at(vr.to_global(cruiser_local_pos + Vector3(-3.0, 1.25, 0)), vr.global_basis.y)
	if not _share_seat(cruiser_ref.plan["console"]):
		GameState.desk_lost.emit()

func _seat_taken() -> bool:
	return NetworkManager.friend_near(cruiser_ref.plan["seat2"]) != ""

func _start_riding() -> void:
	AudioManager.play_sfx("click")
	GameState.riding = true
	GameState.weapon_slot = -1
	yaw = 0.0
	pitch = deg_to_rad(-6.0)
	_update_visibility()

func _stop_riding() -> void:
	if not GameState.riding:
		return
	GameState.riding = false
	cruiser_local_pos = cruiser_ref.plan["stand2"]
	_current_anim = ""
	_update_visibility()

## Beside the driver: the view from the seat turns with the truck, the other view follows it from outside.
func _process_riding(delta: float) -> void:
	var vr := cruiser_ref.visual_root
	cruiser_local_pos = cruiser_ref.plan["seat2"]
	global_position = vr.to_global(cruiser_local_pos)
	GameState.player_world_pos = global_position
	GameState.current_room_name = cruiser_ref.get_room_name_at_local_pos(cruiser_local_pos)
	body_root.global_basis = vr.global_basis
	if _current_anim != "sit":
		_current_anim = "sit"
		anim_player.play("sit", 0.15)
		anim_player.speed_scale = 1.0
	if GameState.camera_view == GameState.CameraView.FIRST_PERSON:
		yaw = clampf(wrapf(yaw, -PI, PI), -2.2, 2.2)
		var eye: Vector3 = cruiser_ref.plan["eye"] + Vector3(cruiser_local_pos.x - float(cruiser_ref.plan["seat"].x), 0, 0)
		camera.global_position = vr.to_global(eye)
		camera.look_at(vr.to_global(eye + Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * 5.0), vr.global_basis.y)
		return
	var a := cruiser_ref.heading_rad + yaw
	var p := clampf(-pitch + 0.16, 0.08, 0.8)
	var at := cruiser_ref.global_position + Vector3(0, 3.4, 0)
	var eye := at + Vector3(sin(a) * cos(p), sin(p), cos(a) * cos(p)) * 17.0
	eye.y = maxf(eye.y, world_ref.get_terrain_height(eye.x, eye.z) + 1.8)
	camera.global_position = camera.global_position.lerp(eye, minf(1.0, delta * 8.0)) if camera.global_position.distance_to(eye) < 12.0 else eye
	camera.look_at(at, Vector3.UP)

func _process_cruiser_interior_walk(delta: float) -> void:
	if not cruiser_ref:
		return
	if not GameState.gunning: camera.current = true
	if GameState.at_desk:
		_process_desk()
		return
	if GameState.riding and not _share_seat(cruiser_ref.plan["seat2"]):
		_stop_riding()
	if GameState.riding:
		_process_riding(delta)
		return
	var inp := _get_walk_input()
	var speed := 3.1

	var fwd_local := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right_local := Vector3(cos(yaw), 0.0, -sin(yaw))
	var move_local := (fwd_local * inp.y + right_local * inp.x) * speed * delta

	cruiser_local_pos = cruiser_ref.resolve_interior_walk(cruiser_local_pos, cruiser_local_pos + move_local)
	GameState.current_room_name = cruiser_ref.get_room_name_at_local_pos(cruiser_local_pos)
	GameState.is_in_warehouse = false
	GameState.is_in_abandoned_station = false
	GameState.in_hq = false
	GameState.in_ruin = false

	var vr := cruiser_ref.visual_root
	global_position = vr.to_global(cruiser_local_pos)
	GameState.player_world_pos = global_position

	var is_moving := move_local.length() > 0.002
	_steps(move_local.length(), false, true)
	var body_local_yaw := yaw
	if is_moving:
		body_local_yaw = atan2(-move_local.x, -move_local.z)
	body_root.global_basis = vr.global_transform.basis.rotated(vr.global_transform.basis.y, body_local_yaw)
	_update_human_animation(is_moving, false)

	var local_eye := cruiser_local_pos + Vector3(0.0, 1.56, 0.0)
	if GameState.camera_view == GameState.CameraView.FIRST_PERSON:
		camera.global_position = vr.to_global(local_eye)
		var look_local := local_eye + Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * 5.0
		camera.look_at(vr.to_global(look_local), vr.global_transform.basis.y)
	else:
		# Keep 3rd-person interior camera cleanly inside the current room (never clipping behind a bulkhead wall or panel!)
		var cam_offset_local := Vector3(sin(yaw) * cos(pitch), -sin(pitch) + 0.14, cos(yaw) * cos(pitch)) * 1.48
		var cam_local := local_eye + cam_offset_local
		cam_local.x = clampf(cam_local.x, -2.02, 2.02)
		var cur_deck := cruiser_ref.get_deck_for_y(cruiser_local_pos.y)
		var room := cruiser_ref.cabin_box(cruiser_local_pos)
		var min_cam_z: float = room[0]
		var max_cam_z: float = room[1]
		for d in cruiser_ref.interior_doors:
			if int(d["deck"]) != cur_deck:
				continue
			var bz: float = float(d["z"])
			if cruiser_local_pos.z > bz and bz + 0.24 > min_cam_z:
				min_cam_z = bz + 0.24
			elif cruiser_local_pos.z < bz and bz - 0.24 < max_cam_z:
				max_cam_z = bz - 0.24
		cam_local.z = clampf(cam_local.z, min_cam_z, max_cam_z)
		cam_local.y = clampf(cam_local.y, cruiser_local_pos.y + 0.65, room[2])
		camera.global_position = camera.global_position.lerp(vr.to_global(cam_local), minf(1.0, delta * 18.0))
		camera.look_at(vr.to_global(local_eye), vr.global_transform.basis.y)

func _scan_outside_interactables() -> void:
	var best: Dictionary = {}
	var best_d := 999.0
	var p := global_position + Vector3(0, 1.0, 0)

	if world_ref:
		var wd := p.distance_to(world_ref.get_warehouse_door_pos())
		if wd < 3.2 and wd < best_d:
			best_d = wd
			best = {
				"kind": "wh_door",
				"prompt": "[E] ปิดประตูโรงเก็บเสบียง" if GameState.warehouse_door_open else "[E] เปิดประตูโรงเก็บเสบียง",
				"sub": "โรงเก็บเสบียง Station Alpha — เดินเข้าไปขนน้ำมันและเสบียง"
			}

		if GameState.is_in_warehouse:
			for it in world_ref.warehouse_interactables:
				var d := p.distance_to(it["pos"])
				if d < 2.8 and d < best_d:
					best_d = d
					best = {
						"kind": "wh_item",
						"item": it,
						"prompt": it["prompt"],
						"sub": it["sub"] if GameState.carried.is_empty() or it["type"] == "quickload" else "ถืออยู่ %d/%d ชิ้น%s" % [GameState.carried.size(), GameState.MAX_CARRY, "  •  เต็มมือแล้ว นำไปวางที่รถก่อน" if GameState.hands_full() else "  •  หยิบเพิ่มได้อีก"]
					}

		var cache := world_ref.get_nearest_cache_near(global_position, 6.5)
		if not cache.is_empty():
			var cd := p.distance_to(cache["pos"])
			if cd < best_d:
				best_d = cd
				best = {
					"kind": "cache",
					"prompt": "[E] สำรวจเก็บเสบียง: " + str(cache["name"]),
					"sub": "เก็บอาหาร น้ำมันสำรอง อะไหล่ และเวชภัณฑ์เข้าตัวรถ"
				}

		# Abandoned Research Station Doors & Interior Fuel/Food/Gear Stations!
		for st in world_ref.abandoned_stations:
			var dp: Vector3 = st["door_pos"]
			var dd := p.distance_to(dp)
			if dd < 3.0 and dd < best_d:
				best_d = dd
				best = {
					"kind": "ab_door",
					"station": st,
					"prompt": "[E] ปิดประตู " + str(st["name"]) if st["door_open"] else "[E] เปิดประตู " + str(st["name"]),
					"sub": "สถานีวิจัยทิ้งร้าง — เข้าไปค้นหาน้ำมันดีเซลและเสบียงอาหารเพิ่มเติม"
				}
			if world_ref.is_point_inside_abandoned_station(global_position, st):
				if not st["fuel_looted"]:
					var df := p.distance_to(st["fuel_pos"])
					if df < 2.8 and df < best_d:
						best_d = df
						best = {
							"kind": "ab_loot", "station": st, "slot": "fuel",
							"prompt": "[E] เก็บน้ำมันดีเซลสำรอง (+%.0f ลิตร)" % float(st["fuel_amt"]),
							"sub": str(st["name"]) + " — เติมเข้าถังรถ ทันที"
						}
				if not st["food_looted"]:
					var dfd := p.distance_to(st["food_pos"])
					if dfd < 2.8 and dfd < best_d:
						best_d = dfd
						best = {
							"kind": "ab_loot", "station": st, "slot": "food",
							"prompt": "[E] เก็บเสบียงอาหาร (+%d ชุด)" % int(st["food_amt"]),
							"sub": str(st["name"]) + " — นำกลับไปทำอาหารกินในรถ"
						}
				if not st["gear_looted"]:
					var dg := p.distance_to(st["gear_pos"])
					if dg < 2.8 and dg < best_d:
						best_d = dg
						best = {
							"kind": "ab_loot", "station": st, "slot": "gear",
							"prompt": "[E] เก็บอะไหล่ (+%d) ชุดปฐมพยาบาล (+%d) พลุ (+%d)" % [int(st["parts_amt"]), int(st["med_amt"]), int(st["flares_amt"])],
							"sub": str(st["name"])
						}

	# Research centre, derelict laboratories, things dropped on the ground, and people
	var bd := world_ref.building_at(global_position, 1.0)
	if bd:
		var o := bd.global_position
		var near: Dictionary = {}
		var near_d := 999.0
		for s in bd.stations:
			var d := p.distance_to(o + s["pos"] + Vector3(0, 1.0, 0))
			if d < float(s["r"]) and d < near_d:
				if s["id"] == "seat" and _place_taken(bd, s["place"]):
					continue
				near_d = d
				near = s
		if not near.is_empty() and near_d < best_d + 0.6:
			best_d = near_d
			best = _station_prompt(near["id"])
			best["station"] = near
			if near["id"] == "hq_bed" and _place_taken(bd, near["place"]):
				best = {"kind": "none", "prompt": "เตียงนี้มีคนนอนอยู่", "sub": "ไปเตียงอื่นที่ว่างได้"}
		for l in bd.loot:
			if l["taken"]:
				continue
			var at: Vector3 = o + l["pos"]
			var d := Vector2(at.x - p.x, at.z - p.z).length()
			if d < 1.9 and absf(at.y - global_position.y) < 1.6 and d < best_d:
				best_d = d
				best = {"kind": "ruin_loot", "loot": l, "prompt": "[E] หยิบ %s%s" % [l["label"], "" if float(l["amount"]) <= 1.0 else " (x%d)" % int(l["amount"])], "sub": bd.title + " — ขนกลับไปที่รถ หรือสั่งเพื่อนให้ช่วยขน"}
		if bd != world_ref.hq and not bd.doors.is_empty():
			var door: Dictionary = bd.doors[0]
			var d := p.distance_to(o + door["pos"])
			if d < 2.6 and d < best_d:
				best_d = d
				best = {"kind": "ruin_door", "door": door, "prompt": ("[E] ปิด" if door["open"] else "[E] เปิด") + str(door["name"]), "sub": "ข้างในมืดและอาจมีสัตว์กลายพันธุ์ พกปืนและไฟฉายไปด้วย"}
	for it in world_ref.dropped:
		var d := global_position.distance_to(it["pos"])
		if d < 1.8 and d < best_d:
			best_d = d
			best = {"kind": "dropped", "item": it, "prompt": "[E] หยิบ %s" % it["label"], "sub": "ของที่วางไว้"}
	if crew:
		var who := crew.nearest_to_talk()
		if who:
			var d := global_position.distance_to(who.global_position)
			if d < best_d + 0.5:
				best_d = d
				best = {"kind": "talk", "who": who, "prompt": "[E] คุยกับ %s" % who.data["name"], "sub": "%s  •  %s" % [who.data["job"], CrewData.best_at(who.data)] if not who.recruited else who.activity()}
	if Missions.I:
		var ms := Missions.I.prompt(global_position)
		if not ms.is_empty() and float(ms["d"]) < best_d:
			best_d = ms["d"]
			best = ms

	if cruiser_ref:
		var cd_pos := cruiser_ref.get_exterior_door_world_pos()
		var cdist := p.distance_to(cd_pos)
		if cdist < 2.8 and cdist < best_d:
			best_d = cdist
			best = {"kind": "cruiser_enter", "prompt": "[E] ขึ้นรถ", "sub": _door_hint()}

	_apply_interact_prompt(best)

func _door_hint() -> String:
	var act := "ปิด" if GameState.cruiser_door_open else "เปิด"
	return "ปุ่ม %sประตู อยู่ด้านขวา" % act if GameState.mobile_controls_enabled else "กด [C] เพื่อ%sประตูรถ" % act

## Through the boarding door. When it is shut it opens for you and falls shut behind you.
func _through_door() -> bool:
	if GameState.cruiser_door_open:
		AudioManager.play_sfx("click")
		return true
	if cruiser_ref.rolling():
		GameState.notify("รถกำลังวิ่งอยู่ รอให้จอดก่อน", "warn")
		return false
	AudioManager.play_sfx("door_slam", -8.0)
	return true

func _scan_interior_interactables() -> void:
	if GameState.riding:
		_apply_interact_prompt({"kind": "interior", "id": "ride", "prompt": "[E] ลุกจากที่นั่ง", "sub": "" if GameState.mobile_controls_enabled else "ขยับเมาส์เพื่อมองวิว  •  [V] มองจากนอกรถ"})
		return
	var best: Dictionary = {}
	var best_d := 999.0
	var lp := cruiser_local_pos + Vector3(0, 0.8, 0)
	var cur_deck := cruiser_ref.get_deck_for_y(cruiser_local_pos.y)

	# 1. Scan all 7 Animated Swinging Interior Room Doors on the current deck!
	for d in cruiser_ref.interior_doors:
		if int(d["deck"]) != cur_deck:
			continue
		var dd := lp.distance_to(d["pos"])
		if dd < 2.10 and dd < best_d:
			best_d = dd
			var is_open := bool(d["open"])
			best = {
				"kind": "interior_door",
				"door": d,
				"prompt": ("[E] ปิด" if is_open else "[E] เปิด") + str(d["name"]),
				"sub": "กด E เพื่อเปิด/ปิดประตูห้องภายในรถ"
			}

	# 2. Scan interactive stations on the current deck!
	for it in cruiser_ref.interior_interactables:
		if int(it["deck"]) != cur_deck:
			continue
		var d := lp.distance_to(it["pos"])
		if d < float(it["radius"]) and d < best_d:
			best_d = d
			var id: String = it["id"]
			var pr := ""
			var sub := ""
			match id:
				"drive_seat":
					if NetworkManager.is_multiplayer and not NetworkManager.can_local_claim_driver():
						pr = "[กำลังขับโดย: %s] รอผลัดเปลี่ยนคนขับ" % NetworkManager.driver_name
						sub = "ระหว่างนี้ซ่อมรถ ทำอาหาร หรือนอนพักรอผลัดขับได้!"
					else:
						pr = "[E] นั่งขับรถ"
						sub = "ควบคุมรถออกจากศูนย์วิจัย Alpha สู่ Station Omega (กด V สลับมุมกล้อง 1st/3rd)"
				"radio_chart":
					pr = "[E] ตรวจวิทยุและแผนที่เส้นทาง (Navigation Chart)"
					sub = "สแกนระยะทางสถานีวิจัยร้างใกล้ที่สุดและพยากรณ์อากาศคืนนี้"
				"control":
					var who: String = cruiser_ref.control.operator_name()
					pr = "[E] นั่งโต๊ะควบคุมและเรดาร์" if cruiser_ref.kind == "rover" else "[E] นั่งห้องควบคุมรถ"
					sub = ("เรดาร์ สแกนตึก วิทยุ กล้อง สภาพรถ" if cruiser_ref.kind == "rover" else "ดูกล้องรอบรถ เติมน้ำมัน ซ่อมรถ") + ("  •  ผู้ดูแล: " + who if who != "" else "")
					var sitter := NetworkManager.friend_near(cruiser_ref.plan["console"])
					if sitter != "":
						pr = "%s นั่งควบคุมอยู่" % sitter
						sub = "นั่งได้ทีละคน รอให้ลุกก่อน"
				"heater":
					var hnames: Array[String] = ["ปิด", "ต่ำ", "กลาง", "สูง"]
					pr = "[E] ปรับระดับฮีตเตอร์ (ตอนนี้: %s)" % hnames[GameState.heater_level]
					sub = "อุณหภูมิในรถ %+.0f°C | อุณหภูมินอกรถ %.0f°C" % [GameState.cabin_temp, GameState.outside_temp]
				"galley":
					pr = "[E] ปรุงและรับประทานอาหารร้อน (เสบียงเหลือ %d)" % GameState.food
					sub = "เพิ่มความอิ่ม +44%, ความอบอุ่น +18%, ความสดชื่น +14%"
				"cruiser_door_in":
					pr = "[E] ลงจากรถ"
					sub = _door_hint()
				"co_seat":
					if _seat_taken():
						pr = "มีคนนั่งอยู่แล้ว"
					else:
						pr = "[E] นั่งข้างคนขับ"
						sub = "นั่งชมวิวและช่วยดูทาง"
				"bunk":
					pr = "[E] นอนพักผ่อนในห้องนอน (3 ชั่วโมง)"
					sub = "ฟื้นความสดชื่น +55%, สุขภาพ +18% และรอให้พายุหิมะสงบ"
				"medkit":
					pr = "[E] ใช้ชุดปฐมพยาบาล (เหลือ %d กล่อง)" % GameState.medkits
					sub = "ฟื้นสุขภาพลูกเรือ +45% และความอบอุ่น +18%"
				"storage":
					if GameState.carrying_type != "":
						pr = "[E] วาง '%s' ลงในห้องเก็บเสบียง" % GameState.carrying_label
						sub = "น้ำหนักรถปัจจุบัน %.0f / 2,500 กก." % GameState.get_current_weight_kg()
					else:
						pr = "[E] ถ่ายน้ำมันสำรองเข้าถังหลัก (สำรองเหลือ %.0fL)" % GameState.reserve_fuel
						sub = "น้ำมันถังหลัก %.0f / 200L | อาหาร %d | อะไหล่ %d" % [GameState.fuel, GameState.food, GameState.spare_parts]
				"workbench":
					pr = "[E] ซ่อมบำรุงรถด้วยอะไหล่ (เหลือ %d ชุด)" % GameState.spare_parts
					sub = "เครื่องยนต์ %.0f%% | ตัวถัง %.0f%% | ยางล้อ %.0f%%" % [GameState.engine_integrity, GameState.hull_integrity, GameState.tire_integrity]
				"armor":
					pr = "[E] ราวชุดเกราะ (ว่าง %d/%d ชุด • %s)" % [GameState.suits_free(), Armor.COUNT, GameState.rack_text()]
					sub = "ไม่หนาว วิ่งไว ทนขึ้น แต่เหนื่อยและหิวไว" + ("" if GameState.mobile_controls_enabled else "  •  กด [X] ใส่/ถอดได้ทุกที่ในรถ")
				"gun_locker":
					pr = "[E] เปิดตู้ปืน (%d กระบอก)" % GameState.locker_weapons.size()
					sub = _loadout_text()
				"spare_tire":
					pr = "[E] เปลี่ยนยางอะไหล่ยักษ์ใหม่ (เหลือ %d เส้น)" % GameState.spare_tires
					sub = "สภาพยางปัจจุบัน %.0f%% -> ฟื้นเป็น 100%% ทันที" % GameState.tire_integrity
			best = {"kind": "interior", "id": id, "prompt": pr, "sub": sub}
	if crew:
		var who := crew.nearest_to_talk()
		if who and global_position.distance_to(who.global_position) < best_d + 0.2:
			best = {"kind": "talk", "who": who, "prompt": "[E] คุยกับ %s" % who.data["name"], "sub": who.activity()}

	_apply_interact_prompt(best)

func _station_prompt(id: String) -> Dictionary:
	match id:
		"seat": return {"kind": "hq", "id": id, "prompt": "[E] นั่งกินข้าว", "sub": "ข้าวร้อน ๆ ฟรี! อิ่มเต็มและอุ่นขึ้น"}
		"canteen": return {"kind": "hq", "id": id, "prompt": "[E] กินข้าวร้อน ๆ ที่โรงอาหาร", "sub": "ฟรี! อิ่มเต็ม อุ่นขึ้น ก่อนออกเดินทาง"}
		"supply": return {"kind": "hq", "id": id, "prompt": "[E] หยิบลังอาหาร (+3 ชุด)", "sub": "ห้องเก็บเสบียง — ขนไปไว้ในรถ"}
		"clinic": return {"kind": "hq", "id": id, "prompt": "[E] ทำแผลและตรวจร่างกาย", "sub": "ห้องพยาบาล — สุขภาพเต็ม 100%"}
		"armory": return {"kind": "hq", "id": id, "prompt": "[E] เลือกปืนและกระสุน", "sub": "ห้องเก็บอาวุธ — " + _loadout_text()}
	return {"kind": "hq", "id": id, "prompt": "[E] นอนพักบนเตียง", "sub": "นอน 3 ชั่วโมง ตื่นมาแรงเต็ม"}

func _use_station(id: String) -> void:
	match id:
		"canteen":
			GameState.crew_hunger = 100.0
			GameState.crew_warmth = 100.0
			GameState.crew_stamina = minf(100.0, GameState.crew_stamina + 25.0)
			AudioManager.play_sfx("eat")
			GameState.notify("อิ่มท้องแล้ว! พร้อมออกเดินทาง", "good")
		"supply":
			GameState.pickup_supply("food", "ลังอาหาร", 3.0)
		"clinic":
			GameState.crew_health = 100.0
			AudioManager.play_sfx("scavenge")
			GameState.notify("ตรวจร่างกายเรียบร้อย สุขภาพเต็ม 100%", "good")
		"armory":
			armory_menu()
		"seat", "hq_bed":
			_begin_act(_current_interact["station"])

var _last_prompt_vis: bool = false
var _last_prompt_main: String = ""
var _last_prompt_sub: String = ""

func _apply_interact_prompt(best: Dictionary) -> void:
	_current_interact = best
	var vis := not best.is_empty()
	var main_t := str(best["prompt"]) if vis else ""
	var sub_t := str(best["sub"]) if vis else ""
	GameState.current_interact_visible = vis
	GameState.current_interact_text = main_t
	if vis != _last_prompt_vis or main_t != _last_prompt_main or sub_t != _last_prompt_sub:
		_last_prompt_vis = vis
		_last_prompt_main = main_t
		_last_prompt_sub = sub_t
		GameState.interact_prompt_changed.emit(vis, main_t, sub_t)

func _trigger_current_interact() -> void:
	if GameState.down_for > 0.0 or _current_interact.is_empty():
		return
	var kind: String = _current_interact["kind"]
	match kind:
		"hq":
			_use_station(_current_interact["id"])
		"ruin_door":
			_current_interact["door"]["open"] = not _current_interact["door"]["open"]
			AudioManager.play_sfx("door_slam", -8.0)
		"ruin_loot":
			var l: Dictionary = _current_interact["loot"]
			if _pick_loot(l["type"], l["label"], l["amount"]):
				l["taken"] = true
				l["node"].visible = false
				world_ref._sync_radar_static_data()
		"dropped":
			var it: Dictionary = _current_interact["item"]
			if _pick_loot(it["type"], it["label"], it["amount"]):
				world_ref.dropped.erase(it)
				it["node"].queue_free()
		"mission":
			Missions.I.use(_current_interact["do"])
		"talk":
			crew.talk_to(_current_interact["who"])
		"wh_door":
			world_ref.toggle_warehouse_door()
		"wh_item":
			var it: Dictionary = _current_interact["item"]
			if it["type"] == "quickload":
				GameState.quick_load_standard_kit()
			else:
				GameState.pickup_supply(it["type"], it["label"], float(it["amount"]))
		"cache":
			world_ref.try_loot_cache_near(global_position, 7.5)
		"ab_door":
			world_ref.toggle_abandoned_station_door(_current_interact["station"])
		"ab_loot":
			world_ref.loot_abandoned_station_item(_current_interact["station"], _current_interact["slot"])
		"cruiser_enter":
			if not _through_door():
				return
			cruiser_local_pos = cruiser_ref.get_interior_entry_local_pos()
			yaw = PI * 0.5
			if GameState.armor == 2:
				GameState.set_armor(0)
			GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_IN_CRUISER)
			GameState.notify("ขึ้นมาในรถแล้ว! เดินไปหน้ารถเพื่อขับ หรือไปที่จอเรดาร์หลังคนขับ" if cruiser_ref.kind == "rover" else "ขึ้นมาในรถ 2 ชั้นแล้ว! กด E เปิดประตูห้องต่างๆ หรือเดินขึ้นบันไดไปชั้น 2 เพื่อขับรถ", "info")
		"interior_door":
			cruiser_ref.toggle_interior_door(_current_interact["door"])
		"interior":
			var id: String = _current_interact["id"]
			match id:
				"drive_seat":
					if NetworkManager.is_multiplayer:
						if not NetworkManager.can_local_claim_driver():
							GameState.notify("ขณะนี้ '%s' กำลังขับรถอยู่ รอให้เขาลุกจากเบาะก่อนผลัดขับ!" % NetworkManager.driver_name, "warn")
							return
						NetworkManager.claim_driver_seat()
					AudioManager.play_sfx("click")
					GameState.set_player_mode(GameState.PlayerMode.DRIVING)
					GameState.notify("นั่งประจำที่คนขับแล้ว! ใช้ WASD ขับรถ | V สลับมุมกล้อง 1st/3rd | E ลุกจากเบาะ", "info")
				"radio_chart":
					AudioManager.play_sfx("scavenge")
					var near_name := "Station Omega"
					var near_d := GameState.distance_remaining
					for st in GameState.radar_stations:
						if not st["looted"]:
							var dd: float = cruiser_ref.global_position.distance_to(st["pos"])
							if dd < near_d:
								near_d = dd
								near_name = str(st["name"])
					GameState.notify("วิทยุนำทาง: เหลือ %.0f ม. ถึง Omega | จุดเสบียงใกล้สุด: %s (%.0f ม.)" % [GameState.distance_remaining, near_name, near_d], "info")
				"ride":
					_stop_riding()
				"co_seat":
					if not _seat_taken():
						_start_riding()
				"cruiser_door_in":
					if _through_door():
						var exit_wp := cruiser_ref.get_exterior_door_world_pos() + cruiser_ref.visual_root.global_transform.basis.x * 1.1
						exit_wp.y = world_ref.get_floor_height_for_player(exit_wp)
						global_position = exit_wp
						yaw = cruiser_ref.heading_rad - PI * 0.5
						GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_OUTSIDE)
						GameState.notify("เดินลงจากรถแล้ว", "info")
				"control":
					AudioManager.play_sfx("click")
					GameState.control_requested.emit()
				"heater":
					GameState.cycle_heater()
				"galley":
					GameState.cook_and_eat()
				"bunk":
					GameState.sleep_in_quarters()
				"medkit":
					GameState.use_medkit()
				"storage":
					if GameState.carrying_type != "":
						GameState.deposit_carried_supply()
					else:
						GameState.refuel_from_reserve()
				"workbench":
					GameState.repair_smart()
				"spare_tire":
					GameState.swap_spare_tire()
				"armor":
					crew.armor_menu(self)
				"gun_locker":
					if GameState.carrying_type.get_slice(":", 0) in ["weapon", "ammo", "cannon"]:
						GameState.deposit_carried_supply()
					else:
						locker_menu()
