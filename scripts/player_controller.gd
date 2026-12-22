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
var carried_props: Dictionary = {}

# Walking & Look state
var yaw: float = 0.0
var pitch: float = -0.06
var cruiser_local_pos: Vector3 = Vector3(0.65, 1.28, 0.1)
var _was_driving: bool = false
var _lmb_held: bool = false
var _rmb_held: bool = false
var _current_interact: Dictionary = {}

func _ready() -> void:
	_build_realistic_human()
	_build_camera()
	GameState.player_mode_changed.connect(_on_player_mode_changed)
	GameState.camera_view_changed.connect(_on_camera_view_changed)
	GameState.phase_changed.connect(_on_phase_changed)
	GameState.touch_interact_pressed.connect(_on_touch_interact)
	GameState.touch_lights_pressed.connect(_on_touch_lights)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var res := _find_anim_player(c)
		if res:
			return res
	return null

func _build_realistic_human() -> void:
	body_root = Node3D.new()
	body_root.name = "ExplorerBody"
	add_child(body_root)

	var scene: PackedScene = load("res://assets/models/explorer_human.glb")
	if scene:
		human_model = scene.instantiate()
		# Mixamo Soldier.glb is ~1.78m tall and faces +Z; face forward along -Z cleanly
		human_model.rotation.y = 0.0
		body_root.add_child(human_model)
		anim_player = _find_anim_player(human_model)
		if anim_player:
			for aname in anim_player.get_animation_list():
				var low := str(aname).to_lower()
				var anim := anim_player.get_animation(aname)
				if anim:
					anim.loop_mode = Animation.LOOP_LINEAR
				if "idle" in low:
					_anim_idle = aname
				elif "walk" in low:
					_anim_walk = aname
				elif "run" in low:
					_anim_run = aname
			if _anim_idle != "":
				anim_player.play(_anim_idle)
				_current_anim = _anim_idle

	# Realistic 3D Carried Supply Props from Poly Haven!
	carried_root = Node3D.new()
	carried_root.position = Vector3(0.0, 1.02, -0.45)
	body_root.add_child(carried_root)

	var prop_defs := {
		"fuel":   {"path": "res://assets/models/metal_jerrycan/metal_jerrycan.gltf", "scale": Vector3(0.95, 0.95, 0.95)},
		"food":   {"path": "res://assets/models/ammo_box/ammo_box.gltf", "scale": Vector3(0.85, 0.85, 0.85)},
		"parts":  {"path": "res://assets/models/metal_tool_chest/metal_tool_chest.gltf", "scale": Vector3(0.75, 0.75, 0.75)},
		"medkit": {"path": "res://assets/models/medical_box/medical_box.gltf", "scale": Vector3(0.95, 0.95, 0.95)},
		"tire":   {"path": "res://assets/models/cruiser/cruiser_wheel.glb", "scale": Vector3(0.32, 0.32, 0.32)},
	}
	for k in prop_defs:
		var ps: PackedScene = load(prop_defs[k]["path"])
		if ps:
			var inst: Node3D = ps.instantiate()
			inst.scale = prop_defs[k]["scale"]
			inst.visible = false
			carried_root.add_child(inst)
			carried_props[k] = inst

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 64.0
	camera.near = 0.08
	camera.far = 950.0
	add_child(camera)

	# Explorer's Personal Headlamp Flashlight for walking out in the pitch-black Antarctic night!
	headlamp = SpotLight3D.new()
	headlamp.light_color = Color(0.95, 0.96, 1.0)
	headlamp.light_energy = 7.5
	headlamp.spot_range = 42.0
	headlamp.spot_angle = 36.0
	headlamp.spot_attenuation = 0.72
	headlamp.light_volumetric_fog_energy = 2.0
	camera.add_child(headlamp)

func reset_to_station_alpha() -> void:
	var sx := 7.4
	var sz := 1.0
	var sy := world_ref.get_terrain_height(sx, sz) if world_ref else 0.0
	global_position = Vector3(sx, sy, sz)
	yaw = -PI * 0.5
	pitch = -0.05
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
	GameState.headlights_on = not GameState.headlights_on
	AudioManager.play_sfx("click")
	GameState.notify("ไฟหน้ารถ: " + ("เปิด" if GameState.headlights_on else "ปิด"), "info")

func _input(event: InputEvent) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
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
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_held = mb.pressed
	elif event is InputEventMouseMotion:
		if not GameState.mobile_controls_enabled and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _lmb_held or _rmb_held):
			var mm := event as InputEventMouseMotion
			yaw -= mm.relative.x * 0.0040
			pitch = clampf(pitch - mm.relative.y * 0.0036, deg_to_rad(-65.0), deg_to_rad(58.0))

func _unhandled_input(event: InputEvent) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return

	if event.is_action_pressed("toggle_view"):
		GameState.toggle_camera_view()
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
		GameState.headlights_on = not GameState.headlights_on
		AudioManager.play_sfx("click")
		if NetworkManager.is_multiplayer:
			NetworkManager.send_action("toggle_lights")
		GameState.notify("ไฟหน้ารถ: " + ("เปิด" if GameState.headlights_on else "ปิด"), "info")

func _process(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		return

	if headlamp:
		headlamp.visible = (
			GameState.phase == GameState.Phase.PLAYING and
			GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and
			not GameState.is_in_warehouse and
			GameState.headlights_on
		)

	for k in carried_props:
		carried_props[k].visible = (k == GameState.carrying_type)

	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
		var tlook := GameState.consume_touch_look()
		if tlook != Vector2.ZERO:
			yaw -= tlook.x * 0.0052
			pitch = clampf(pitch - tlook.y * 0.0046, deg_to_rad(-65.0), deg_to_rad(58.0))
		_process_outside_walk(delta)
		_scan_outside_interactables()
	elif GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER:
		var tlook2 := GameState.consume_touch_look()
		if tlook2 != Vector2.ZERO:
			yaw -= tlook2.x * 0.0052
			pitch = clampf(pitch - tlook2.y * 0.0046, deg_to_rad(-65.0), deg_to_rad(58.0))
		_process_cruiser_interior_walk(delta)
		_scan_interior_interactables()

	# Publish live player pose for Cloudflare D1 Co-op Multiplayer!
	if NetworkManager.is_multiplayer:
		var anim_key := "idle"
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

func _get_walk_input() -> Vector2:
	var fwd := Input.get_axis("move_backward", "move_forward") + GameState.touch_move.y
	var strafe := Input.get_axis("turn_left", "turn_right") + GameState.touch_move.x
	var v := Vector2(strafe, fwd)
	if v.length() > 1.0:
		v = v.normalized()
	return v

func _update_human_animation(moving: bool, sprinting: bool) -> void:
	if not anim_player:
		return
	var target := _anim_idle
	if moving:
		target = _anim_run if (sprinting and _anim_run != "") else (_anim_walk if _anim_walk != "" else _anim_idle)
	if target != "" and target != _current_anim:
		anim_player.play(target, 0.18)
		_current_anim = target

func _process_outside_walk(delta: float) -> void:
	camera.current = true
	var inp := _get_walk_input()
	var sprinting := (Input.is_action_pressed("low_gear") or GameState.touch_sprint_or_low_gear) and GameState.carrying_type == "" and GameState.crew_stamina > 12.0
	var fatigue_mul := 0.58 if GameState.crew_stamina < 18.0 else 1.0
	var speed := (5.8 if sprinting else 3.6) * (0.82 if GameState.carrying_type != "" else 1.0) * fatigue_mul
	if sprinting and inp.length() > 0.1:
		GameState.crew_stamina = maxf(0.0, GameState.crew_stamina - 3.5 * delta)

	var fwd_vec := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right_vec := Vector3(cos(yaw), 0.0, -sin(yaw))
	var move := (fwd_vec * inp.y + right_vec * inp.x) * speed * delta

	var old_pos := global_position
	var next_pos := old_pos + move

	if world_ref:
		next_pos = world_ref.resolve_warehouse_collision(old_pos, next_pos)
		next_pos = world_ref.resolve_abandoned_stations_collision(old_pos, next_pos)
	if cruiser_ref:
		next_pos = cruiser_ref.push_outside_hull(next_pos)

	if world_ref:
		next_pos.y = world_ref.get_floor_height_for_player(next_pos)
		GameState.is_in_warehouse = world_ref.is_point_inside_warehouse(next_pos)
		var ab_st := world_ref.get_abandoned_station_containing(next_pos)
		GameState.is_in_abandoned_station = not ab_st.is_empty()
		if GameState.is_in_warehouse:
			GameState.current_room_name = "โรงเก็บเสบียง (Station Alpha Warehouse)"
		elif GameState.is_in_abandoned_station:
			GameState.current_room_name = str(ab_st["name"])
		elif next_pos.length() < 60.0:
			GameState.current_room_name = "ลานศูนย์วิจัย Alpha"
		else:
			GameState.current_room_name = "ทุ่งหิมะแอนตาร์กติกา (ภายนอกรถ — พลังงานลดเร็ว!)"

	global_position = next_pos
	GameState.player_world_pos = global_position

	var is_moving := move.length() > 0.002
	if is_moving:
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
		var dist := 2.75 if GameState.is_in_warehouse else 3.4
		var cam_dir := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch))
		var desired := head_pos + cam_dir * dist + Vector3(0.0, 0.30, 0.0)
		if world_ref and GameState.is_in_warehouse:
			var wc := world_ref.warehouse_center
			desired.x = clampf(desired.x, wc.x - 6.4, wc.x + 6.4)
			desired.z = clampf(desired.z, wc.z - 7.3, wc.z + 7.3)
			desired.y = clampf(desired.y, wc.y + 1.0, wc.y + 4.7)
		else:
			if cruiser_ref and cruiser_ref.is_point_inside_exterior_box(desired):
				# Pull camera closer to explorer's shoulder instead of clipping into Snow Cruiser hull!
				desired = head_pos + cam_dir * 1.65 + Vector3(0.0, 0.25, 0.0)
			if world_ref:
				desired.y = maxf(desired.y, world_ref.get_terrain_height(desired.x, desired.z) + 0.55)
		camera.global_position = camera.global_position.lerp(desired, delta * 14.0)
		camera.look_at(head_pos + Vector3(0, 0.05, 0), Vector3.UP)

func _process_cruiser_interior_walk(delta: float) -> void:
	if not cruiser_ref:
		return
	camera.current = true
	var inp := _get_walk_input()
	var speed := 3.1

	var fwd_local := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right_local := Vector3(cos(yaw), 0.0, -sin(yaw))
	var move_local := (fwd_local * inp.y + right_local * inp.x) * speed * delta

	cruiser_local_pos = cruiser_ref.resolve_interior_walk(cruiser_local_pos, cruiser_local_pos + move_local)
	GameState.current_room_name = cruiser_ref.get_room_name_at_local_pos(cruiser_local_pos)
	GameState.is_in_warehouse = false

	var vr := cruiser_ref.visual_root
	global_position = vr.to_global(cruiser_local_pos)
	GameState.player_world_pos = global_position

	var is_moving := move_local.length() > 0.002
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
		var on_stair_well := (cruiser_local_pos.x < -0.78 and cruiser_local_pos.z >= -2.35 and cruiser_local_pos.z <= 1.15)
		var min_cam_z := -5.85 if (cur_deck == 1 and not on_stair_well) else -7.05
		var max_cam_z := 9.35 if (cur_deck == 1 and not on_stair_well) else 8.15
		for d in cruiser_ref.interior_doors:
			if int(d["deck"]) != cur_deck:
				continue
			var bz: float = float(d["z"])
			if cruiser_local_pos.z > bz and bz + 0.24 > min_cam_z:
				min_cam_z = bz + 0.24
			elif cruiser_local_pos.z < bz and bz - 0.24 < max_cam_z:
				max_cam_z = bz - 0.24
		cam_local.z = clampf(cam_local.z, min_cam_z, max_cam_z)
		if cur_deck == 1 and not on_stair_well:
			cam_local.y = clampf(cam_local.y, cruiser_local_pos.y + 0.65, 3.55)
		else:
			cam_local.y = clampf(cam_local.y, cruiser_local_pos.y + 0.65, 6.12)
		camera.global_position = camera.global_position.lerp(vr.to_global(cam_local), delta * 18.0)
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
						"sub": it["sub"]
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
							"sub": str(st["name"]) + " — เติมเข้าถังรถ Snow Cruiser ทันที"
						}
				if not st["food_looted"]:
					var dfd := p.distance_to(st["food_pos"])
					if dfd < 2.8 and dfd < best_d:
						best_d = dfd
						best = {
							"kind": "ab_loot", "station": st, "slot": "food",
							"prompt": "[E] เก็บเสบียงอาหาร (+%d ชุด)" % int(st["food_amt"]),
							"sub": str(st["name"]) + " — นำกลับไปทำอาหารกินในรถ Snow Cruiser"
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

	if cruiser_ref:
		var cd_pos := cruiser_ref.get_exterior_door_world_pos()
		var cdist := p.distance_to(cd_pos)
		if cdist < 2.8 and cdist < best_d:
			best_d = cdist
			if not GameState.cruiser_door_open:
				best = {
					"kind": "cruiser_open",
					"prompt": "[E] เปิดประตูรถ Snow Cruiser",
					"sub": "เปิดประตูข้างรถเพื่อเดินเข้าไปในห้องโดยสาร"
				}
			else:
				best = {
					"kind": "cruiser_enter",
					"prompt": "[E] เดินขึ้นรถ Snow Cruiser",
					"sub": "เข้าสู่ห้องนั่งเล่น ห้องอาหาร ห้องนอน ห้องขับรถ และห้องเก็บเสบียง"
				}

	_apply_interact_prompt(best)

func _scan_interior_interactables() -> void:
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
				"sub": "กด E เพื่อเปิด/ปิดประตูห้องภายในรถ Snow Cruiser"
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
						sub = "ระหว่างนี้เดินลงไปซ่อมเครื่องยนต์ ทำอาหาร หรือนอนพักรอผลัดขับได้!"
					else:
						pr = "[E] นั่งขับรถ Snow Cruiser"
						sub = "ควบคุมรถออกจากศูนย์วิจัย Alpha สู่ Station Omega (กด V สลับมุมกล้อง 1st/3rd)"
				"radio_chart":
					pr = "[E] ตรวจวิทยุและแผนที่เส้นทาง (Navigation Chart)"
					sub = "สแกนระยะทางสถานีวิจัยร้างใกล้ที่สุดและพยากรณ์อากาศคืนนี้"
				"heater":
					var hnames: Array[String] = ["ปิด", "ต่ำ", "กลาง", "สูง"]
					pr = "[E] ปรับระดับฮีตเตอร์ห้องนั่งเล่น (ตอนนี้: %s)" % hnames[GameState.heater_level]
					sub = "อุณหภูมิในรถ %+.0f°C | อุณหภูมินอกรถ %.0f°C" % [GameState.cabin_temp, GameState.outside_temp]
				"galley":
					pr = "[E] ปรุงและรับประทานอาหารร้อน (เสบียงเหลือ %d)" % GameState.food
					sub = "เพิ่มความอิ่ม +44%, ความอบอุ่น +18%, ความสดชื่น +14%"
				"cruiser_door_in":
					if GameState.cruiser_door_open:
						pr = "[E] เดินลงจากรถ Snow Cruiser"
						sub = "ออกสู่ภายนอก (โรงเก็บเสบียง หรือทุ่งหิมะแอนตาร์กติกา)"
					else:
						pr = "[E] เปิดประตูรถ Snow Cruiser"
						sub = "เปิดประตูข้างรถก่อนเดินลงไปด้านนอก"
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
				"spare_tire":
					pr = "[E] เปลี่ยนยางอะไหล่ยักษ์ใหม่ (เหลือ %d เส้น)" % GameState.spare_tires
					sub = "สภาพยางปัจจุบัน %.0f%% -> ฟื้นเป็น 100%% ทันที" % GameState.tire_integrity
			best = {"kind": "interior", "id": id, "prompt": pr, "sub": sub}

	_apply_interact_prompt(best)

func _apply_interact_prompt(best: Dictionary) -> void:
	_current_interact = best
	if best.is_empty():
		GameState.current_interact_visible = false
		GameState.current_interact_text = ""
		GameState.interact_prompt_changed.emit(false, "", "")
	else:
		GameState.current_interact_visible = true
		GameState.current_interact_text = best["prompt"]
		GameState.interact_prompt_changed.emit(true, best["prompt"], best["sub"])

func _trigger_current_interact() -> void:
	if _current_interact.is_empty():
		return
	var kind: String = _current_interact["kind"]
	match kind:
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
			var st: Dictionary = _current_interact["station"]
			st["door_open"] = not st["door_open"]
			AudioManager.play_sfx("click")
			GameState.notify("%s: %sประตูแล้ว" % [st["name"], "เปิด" if st["door_open"] else "ปิด"], "info")
		"ab_loot":
			world_ref.loot_abandoned_station_item(_current_interact["station"], _current_interact["slot"])
		"cruiser_open":
			cruiser_ref.toggle_door()
		"cruiser_enter":
			AudioManager.play_sfx("click")
			cruiser_local_pos = cruiser_ref.get_interior_entry_local_pos()
			yaw = PI * 0.5
			GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_IN_CRUISER)
			GameState.notify("ขึ้นมาในรถ 2 ชั้นแล้ว! กด E เปิดประตูห้องต่างๆ หรือเดินขึ้นบันไดไปชั้น 2 เพื่อขับรถ", "info")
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
						NetworkManager.send_action("claim_driver")
						NetworkManager.driver_id = NetworkManager.player_id
						NetworkManager.driver_name = NetworkManager.player_name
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
				"cruiser_door_in":
					if not GameState.cruiser_door_open:
						cruiser_ref.toggle_door()
					else:
						AudioManager.play_sfx("click")
						var exit_wp := cruiser_ref.get_exterior_door_world_pos() + cruiser_ref.visual_root.global_transform.basis.x * 1.1
						exit_wp.y = world_ref.get_floor_height_for_player(exit_wp)
						global_position = exit_wp
						yaw = cruiser_ref.heading_rad - PI * 0.5
						GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_OUTSIDE)
						GameState.notify("เดินลงจากรถ Snow Cruiser แล้ว", "info")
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
