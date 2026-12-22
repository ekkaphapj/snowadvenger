extends Node3D

var world: AntarcticWorld
var cruiser: SnowCruiser
var player: PlayerController
var ui: GameUI

# Live 3D Remote Crewmate Avatars for Co-op Multiplayer (Cloudflare D1!)
var _remote_avatars: Dictionary = {} # player_id -> { root, anim_player, label, mode, target_pos, target_yaw, in_cruiser }
var _human_scene: PackedScene
var _ui_bold_font: Font

func _boot_stage(stage: int) -> void:
	# Tells the web loading page (web/shell.html) how far we are, then lets the browser draw it.
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.bootStage && window.bootStage(%d)" % stage)
	await get_tree().process_frame
	await get_tree().process_frame

func _ready() -> void:
	# Built in steps so phones show progress instead of freezing on a finished progress bar.
	get_viewport().disable_3d = true # nothing worth drawing until the scene is complete
	await _boot_stage(1)
	_human_scene = load("res://assets/models/explorer_human.glb")
	_ui_bold_font = load("res://assets/fonts/ui_bold.ttf")

	world = AntarcticWorld.new()
	world.name = "AntarcticWorld"
	add_child(world)
	await _boot_stage(2)

	cruiser = SnowCruiser.new()
	cruiser.name = "SnowCruiser"
	cruiser.world_ref = world
	add_child(cruiser)
	world.cruiser = cruiser
	await _boot_stage(3)

	player = PlayerController.new()
	player.name = "ExplorerPlayer"
	player.world_ref = world
	player.cruiser_ref = cruiser
	add_child(player)

	ui = GameUI.new()
	ui.name = "GameUI"
	add_child(ui)

	world.world_load_progress.connect(ui.set_world_load_progress)
	ui.set_world_load_progress(1.0 if world.is_world_ready else 0.10, world.is_world_ready)

	_reset_entities_to_alpha()

	GameState.request_restart.connect(_on_restart)
	GameState.phase_changed.connect(_on_phase_changed)
	NetworkManager.room_joined.connect(_on_coop_room_joined)
	NetworkManager.room_left.connect(_clear_remote_avatars)
	NetworkManager.state_synced.connect(_on_coop_state_synced)
	await _boot_stage(4)
	get_viewport().disable_3d = false
	await _boot_stage(5)

func _reset_entities_to_alpha() -> void:
	var start_y := world.get_terrain_height(0.0, 0.0)
	cruiser.reset_to_start(Vector3(0.0, start_y, 0.0))
	player.reset_to_station_alpha()

func _on_phase_changed(new_phase: int) -> void:
	if new_phase == GameState.Phase.PLAYING and GameState.distance_traveled < 1.0 and not NetworkManager.is_multiplayer:
		world.reset_world()
		_reset_entities_to_alpha()

func _on_restart() -> void:
	if NetworkManager.is_multiplayer:
		NetworkManager.leave_room()
	world.reset_world()
	_reset_entities_to_alpha()
	GameState.start_new_expedition()

func _on_coop_room_joined(code: String, is_host_flag: bool) -> void:
	world.reset_world()
	_reset_entities_to_alpha()
	GameState.start_new_expedition()
	if not is_host_flag:
		# Spawn joining crewmate right inside the team's Snow Cruiser Deck 1 Entry Hall!
		var r: Dictionary = NetworkManager.latest_room
		if not r.is_empty():
			cruiser.global_position = Vector3(float(r.get("vx", 0.0)), float(r.get("vy", 0.0)), float(r.get("vz", 0.0)))
			cruiser.heading_rad = float(r.get("heading", 0.0))
			cruiser.visual_root.rotation = Vector3(float(r.get("pitch", 0.0)), cruiser.heading_rad, float(r.get("roll", 0.0)))
		player.cruiser_local_pos = cruiser.get_interior_entry_local_pos()
		GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_IN_CRUISER)
		GameState.notify("เข้าร่วมทีมสำรวจห้อง [%s] สำเร็จ! คุณอยู่บนรถ Snow Cruiser ร่วมกับทีมแล้ว" % code, "good")
	else:
		GameState.notify("สร้างห้อง Co-op [%s] สำเร็จ! แชร์รหัส '%s' ให้เพื่อนมาร่วมทีมขับรถ/ซ่อม/ทำอาหารได้เลย" % [code, code], "good")
	if not GameState.mobile_controls_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _clear_remote_avatars() -> void:
	for pid in _remote_avatars:
		var av: Dictionary = _remote_avatars[pid]
		if is_instance_valid(av["root"]):
			av["root"].queue_free()
	_remote_avatars.clear()

func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim_player(c)
		if r:
			return r
	return null

func _on_coop_state_synced(_room: Dictionary, _players: Array) -> void:
	var seen: Dictionary = {}
	for p in NetworkManager.remote_players:
		var pid := str(p.get("player_id", ""))
		if pid == "":
			continue
		seen[pid] = true
		var pmode := int(p.get("mode", 1))
		var in_cruiser := (pmode == GameState.PlayerMode.ON_FOOT_IN_CRUISER or pmode == GameState.PlayerMode.DRIVING)

		if not _remote_avatars.has(pid):
			var root := Node3D.new()
			root.name = "CrewAvatar_" + pid.left(8)
			var ap: AnimationPlayer = null
			if _human_scene:
				var mdl: Node3D = _human_scene.instantiate()
				root.add_child(mdl)
				ap = _find_anim_player(mdl)
				if ap:
					for an in ap.get_animation_list():
						var anim := ap.get_animation(an)
						if anim:
							anim.loop_mode = Animation.LOOP_LINEAR
			var lb := Label3D.new()
			lb.font = _ui_bold_font
			lb.font_size = 26
			lb.pixel_size = 0.0052
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.modulate = Color(0.45, 0.96, 1.0)
			lb.outline_size = 7
			lb.outline_modulate = Color(0.03, 0.06, 0.12)
			lb.position = Vector3(0.0, 2.08, 0.0)
			root.add_child(lb)

			var parent_node: Node = cruiser.visual_root if in_cruiser else world
			parent_node.add_child(root)
			_remote_avatars[pid] = {
				"root": root, "ap": ap, "label": lb,
				"in_cruiser": in_cruiser, "cur_anim": "",
				"target_pos": Vector3.ZERO, "target_yaw": 0.0
			}

		var av: Dictionary = _remote_avatars[pid]
		var root_node: Node3D = av["root"]
		if bool(av["in_cruiser"]) != in_cruiser:
			av["in_cruiser"] = in_cruiser
			var new_parent: Node = cruiser.visual_root if in_cruiser else world
			root_node.reparent(new_parent, false)

		if pmode == GameState.PlayerMode.DRIVING:
			av["target_pos"] = Vector3(0.0, SnowCruiser.DECK2_Y + 0.05, -5.58)
			av["target_yaw"] = 0.0
		elif in_cruiser:
			av["target_pos"] = Vector3(float(p.get("lx", 0.55)), float(p.get("ly", 1.28)), float(p.get("lz", 0.10)))
			av["target_yaw"] = float(p.get("yaw", 0.0))
		else:
			av["target_pos"] = Vector3(float(p.get("wx", 7.4)), float(p.get("wy", 0.0)), float(p.get("wz", 1.0)))
			av["target_yaw"] = float(p.get("yaw", 0.0))

		var role_tag := ""
		if pmode == GameState.PlayerMode.DRIVING or pid == NetworkManager.driver_id:
			role_tag = " [ขับรถ]"
		elif int(p.get("is_sleeping", 0)) == 1:
			role_tag = " [นอนพัก]"
		else:
			var rn := str(p.get("room_name", ""))
			if "เครื่องยนต์" in rn: role_tag = " [ห้องเครื่อง]"
			elif "ครัว" in rn: role_tag = " [ห้องครัว]"
			elif "นอน" in rn: role_tag = " [ห้องนอน]"
			elif "พยาบาล" in rn: role_tag = " [ห้องพยาบาล]"
			elif "เสบียง" in rn: role_tag = " [ห้องเสบียง]"
		av["label"].text = str(p.get("name", "Crew")) + role_tag

		var ap_node: AnimationPlayer = av["ap"]
		if ap_node:
			var want := str(p.get("anim", "idle")).to_lower()
			var best_an := ""
			for an in ap_node.get_animation_list():
				if want in str(an).to_lower():
					best_an = an
					break
			if best_an != "" and best_an != str(av["cur_anim"]):
				ap_node.play(best_an, 0.2)
				av["cur_anim"] = best_an

	# Remove avatars for disconnected players
	for pid in _remote_avatars.keys():
		if not seen.has(pid):
			var av: Dictionary = _remote_avatars[pid]
			if is_instance_valid(av["root"]):
				av["root"].queue_free()
			_remote_avatars.erase(pid)

func _process(delta: float) -> void:
	for pid in _remote_avatars:
		var av: Dictionary = _remote_avatars[pid]
		var r: Node3D = av["root"]
		if is_instance_valid(r):
			r.position = r.position.lerp(av["target_pos"], clampf(delta * 8.5, 0.0, 1.0))
			r.rotation.y = lerp_angle(r.rotation.y, float(av["target_yaw"]), clampf(delta * 9.0, 0.0, 1.0))
