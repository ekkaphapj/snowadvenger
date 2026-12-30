extends Node3D

var world: AntarcticWorld
var cruiser: SnowCruiser
var player: PlayerController
var ui: GameUI
var crew: CrewManager
var wildlife: Wildlife
var missions: Missions

# Live 3D Remote Crewmate Avatars for Co-op Multiplayer (Cloudflare D1!)
var shared: SharedWorld
var _remote_avatars: Dictionary = {} # player_id -> { root, anim_player, label, mode, target_pos, target_yaw, in_cruiser }
var _ui_bold_font: Font
var all_ready: bool = false # the second half of the game has been downloaded and built

func _boot_stage(stage: int) -> void:
	# Tells the web loading page (web/shell.html) how far we are, then lets the browser draw it.
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.bootStage && window.bootStage(%d)" % stage)
	await get_tree().process_frame

func _ready() -> void:
	# Built in steps so phones show progress instead of freezing on a finished progress bar.
	get_viewport().disable_3d = true # nothing worth drawing until the scene is complete
	await _boot_stage(1)
	# Keep the network busy while the renderer compiles the first view.
	if OS.has_feature("web") and not ResourceLoader.exists("res://assets/life/suit_m.glb"):
		JavaScriptBridge.eval("window.queueCast('%s')" % _cast_file())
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
	ui = GameUI.new()
	ui.name = "GameUI"
	add_child(ui)
	GameState.vehicle_chosen.connect(func(k): # only the outside exists yet
		if not all_ready and not cruiser.busy and GameState.phase == GameState.Phase.TITLE: cruiser.set_vehicle(k))
	ui.set_world_load_progress(0.0, false)
	await _boot_stage(3)
	cruiser.reset_to_start(Vector3(0.0, world.get_terrain_height(0.0, 0.0), 0.0))
	await _boot_stage(4)
	governor = QualityGovernor.new()
	governor.world = world
	add_child(governor) # first: the shaders depend on whether the 3D view is scaled
	get_viewport().disable_3d = false
	# The first picture takes the longest: draw it while the loading page still covers the screen.
	await get_tree().process_frame
	await get_tree().process_frame
	await _boot_stage(5)
	governor.start()
	governor.settle(3600.0) # judged once everything is loaded, see _warm_up_rest()
	_load_rest()

var governor: QualityGovernor

func _cast_file() -> String:
	return "cast_mobile.pck" if GameState.is_mobile or GameState.lite > 0 else "cast.pck"

func _mount_pack(file: String, start: float, weight: float) -> bool:
	while true:
		var part = JavaScriptBridge.eval("window.restPack('%s')" % file)
		if part != null and float(part) >= 2.0:
			break
		ui.set_world_load_progress(start + clampf(float(part), 0.0, 1.0) * weight, false)
		await get_tree().create_timer(0.05).timeout
	if not ProjectSettings.load_resource_pack("/tmp/" + file):
		push_error(file + " could not be opened")
		return false
	return true

func _load_rest() -> void:
	var split := OS.has_feature("web") and not ResourceLoader.exists("res://assets/life/suit_m.glb")
	if split:
		if not await _mount_pack("world.pck", 0.0, 0.28):
			return
	await AudioManager.load_rest_async()
	world.world_load_progress.connect(func(p, _r): ui.set_world_load_progress(0.28 + 0.30 * p, false))
	await world.build_rest()
	if split:
		if not await _mount_pack(_cast_file(), 0.58, 0.24):
			return
	else:
		await TextureDiet.animals(get_tree())
	await cruiser.build_interior()
	await TextureDiet.everything(get_tree())

	player = PlayerController.new()
	player.name = "ExplorerPlayer"
	player.world_ref = world
	player.cruiser_ref = cruiser
	add_child(player)

	await get_tree().process_frame
	wildlife = Wildlife.new()
	wildlife.name = "Wildlife"
	wildlife.world = world
	wildlife.cruiser = cruiser
	wildlife.player = player
	add_child(wildlife)
	shared = SharedWorld.new()
	shared.name = "SharedWorld"
	shared.main = self
	shared.wildlife = wildlife
	shared.player = player
	add_child(shared)
	shared.shot_seen.connect(friend_shot)
	await wildlife.build()
	await TextureDiet.everything(get_tree())
	await get_tree().process_frame
	crew = CrewManager.new()
	crew.name = "Crew"
	crew.world = world
	crew.cruiser = cruiser
	crew.player = player
	crew.wildlife = wildlife
	shared.crew = crew
	add_child(crew)
	await crew.build()
	await TextureDiet.everything(get_tree())
	player.crew = crew
	cruiser.crew = crew
	var combat := Combat.new()
	combat.name = "Combat"
	combat.world = world
	combat.cruiser = cruiser
	combat.player = player
	combat.wildlife = wildlife
	combat.crew = crew
	add_child(combat)
	missions = Missions.new()
	missions.name = "Missions"
	missions.world = world
	missions.cruiser = cruiser
	missions.player = player
	missions.wildlife = wildlife
	missions.crew = crew
	missions.main = self
	add_child(missions)
	missions.build()
	ui.set_world_load_progress(0.96, false)
	await get_tree().process_frame
	ui.crew_ui.crew = crew
	ui.crew_ui.player = player

	await TextureDiet.everything(get_tree())
	_reset_entities_to_alpha()

	GameState.request_restart.connect(_on_restart)
	GameState.exit_requested.connect(_on_exit)
	GameState.vehicle_chosen.connect(_on_vehicle_chosen)
	GameState.respawn_now.connect(_on_respawn)
	NetworkManager.player_moved.connect(_on_player_moved)
	if cruiser.kind != GameState.vehicle: # changed while the rest was still loading
		await cruiser.set_vehicle(GameState.vehicle)
	GameState.phase_changed.connect(_on_phase_changed)
	NetworkManager.room_joined.connect(_on_coop_room_joined)
	NetworkManager.room_left.connect(_clear_remote_avatars)
	NetworkManager.state_synced.connect(_on_coop_state_synced)
	all_ready = true
	if OS.has_feature("web"):
		JavaScriptBridge.eval("performance.mark('snow-world-ready')")
	ui.set_world_load_progress(1.0, true)
	_warm_up_rest()

func _warm_up_rest() -> void:
	# The graphics driver prepares a shader the first time something is drawn, which used to freeze
	# the game when play started and whenever something new came into view. While the player is on
	# the menu, look at every kind of place once through a tiny hidden camera.
	var vp := SubViewport.new()
	vp.size = Vector2i(160, 90)
	vp.msaa_3d = get_viewport().msaa_3d # match main viewport MSAA so Vulkan/Forward+ warms the real pipeline
	vp.scaling_3d_scale = 0.5 # scaled views use the same shaders as the main one
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	var cam := Camera3D.new()
	cam.far = 1100.0
	vp.add_child(cam)
	cam.current = true
	var samples := world.make_warm_up_samples(cruiser.get_track_material())
	var om := GameState.DESTINATION_Z
	var ab: Vector3 = world.abandoned_stations[0]["center"]
	var wh := world.warehouse_center
	# People, animals and guns, standing in for the real ones
	var cast := Node3D.new()
	add_child(cast)
	var models: Array[Node] = []
	for m in crew.members:
		models.append(m.get_child(0))
	for k in Wildlife.POOL:
		for c in wildlife.pool:
			if c.kind == k:
				models.append(c.get_child(0))
				break
	for i in range(models.size()):
		var d: Node3D = models[i].duplicate(0)
		d.position = Vector3((i % 7) * 1.3 - 3.9, 0, -2.4 * (i / 7))
		for mi in d.find_children("*", "MeshInstance3D", true, false):
			mi.visible = true # everyday clothes and suits alike
		cast.add_child(d)
	# Warm the first-person arms/weapon shader with the starter pistol only; heavier rifles/shotguns lazy-load on pickup.
	player.view.prepare("pistol")
	await get_tree().process_frame
	var hands: Node3D = player.view._models["pistol"].duplicate(0)
	hands.visible = true
	hands.position = Vector3(0, 1.2, 4.5)
	cast.add_child(hands)
	for k in Combat.POOL:
		for f in Combat.I._fx:
			if f["kind"] == k:
				var d: MeshInstance3D = f["node"].duplicate(0)
				d.visible = true
				d.scale = Vector3.ONE * 0.4
				cast.add_child(d)
				d.position = Vector3(cast.get_child_count() % 5 - 2.0, 1.8, 3.0)
				break
	# Only the hidden camera sees the stand-ins, in case play has already begun.
	const BACKSTAGE := 1 << 18
	for r in [samples, cast]:
		for v in r.find_children("*", "VisualInstance3D", true, false):
			if not v is Light3D:
				v.layers = BACKSTAGE
	for c: Camera3D in [player.camera, cruiser.camera]:
		c.cull_mask &= ~BACKSTAGE
	var hq := world.hq.global_position
	var ruin := world.ruins[0].global_position
	var pass_x := world.get_corridor_center_x(-1400.0)
	# camera, look-at, show the cruiser interior
	var views := [
		[Vector3(3, 4, -32), Vector3(0, 2, -52), false],
		[Vector3(9, 3, 12), Vector3(0, 2, -4), false],
		[hq + Vector3(9, 2, 0), hq + Vector3(0, 1.4, 0), false, world.hq],
		[hq + Vector3(1.6, 2.2, -2.6), hq + Vector3(5, 1, -8), false, world.hq],
		[hq + Vector3(6, 5.6, 2.4), hq + Vector3(6, 4.6, 9), false, world.hq],
		[world.caves["crystal"].poi["song0"] + Vector3(0, 3, 2), world.caves["crystal"].poi["song2"], false, world.caves["crystal"]],
		[world.caves["city"].poi["fire0"] + Vector3(0, 3, -6), world.caves["city"].poi["fire0"] + Vector3(0, 1, 0), false, world.caves["city"]],
		[world.caves["hive"].poi["heart"] + Vector3(-9, 4, -4), world.caves["hive"].poi["queen"] + Vector3(0, 4, 0), false, world.caves["hive"]],
		cruiser.plan["warm"][0] + [true],
		cruiser.plan["warm"][1] + [true],
		cruiser.plan["warm"][2] + [true],
		[wh + Vector3(5, 2.6, 6), wh + Vector3(-1, 1, -2), false],
		[Vector3(pass_x, 60, -1395), Vector3(world.get_corridor_center_x(-1500.0), 30, -1500), false],
		[Vector3(pass_x, 60, -1500), Vector3(world.get_corridor_center_x(-1441.0), 20, -1441), false],
		[ab + Vector3(9, 4, 9), ab, false],
		[Vector3(world.get_corridor_center_x(-850.0), 14, -790), Vector3(world.get_corridor_center_x(-880.0), 2, -880), false],
		[Vector3(20, 14, om + 55.0), Vector3(0, 4, om), false],
		[Vector3(world.bay_centre.x + 118.0, 7, world.bay_centre.y + 10.0), Vector3(world.bay_centre.x, 3, world.bay_centre.y), false],
		[ruin + Vector3(-24, 5, -6), ruin + Vector3(-6, 4, 0), false],
		[ruin + Vector3(-7, 5, 0), ruin + Vector3(4, 4.6, 0), false, world.ruins[0]],
		[ruin + Vector3(-4.5, 1.9, -2.4), ruin + Vector3(-5, 1, -8), false, world.ruins[0]],
	]
	for i in range(views.size()):
		# Faster on the title menu so QualityGovernor starts judging promptly; gentler if play has already begun.
		# (The research centre comes early in the list: it is the first place anyone walks into.)
		await get_tree().create_timer(0.08 if GameState.phase == GameState.Phase.TITLE else 0.30).timeout
		var v: Array = views[i]
		cam.global_position = v[0]
		cam.look_at(v[1])
		if not v[2] and i != 1: # not where the title camera could see them
			samples.global_position = v[0] + (v[1] - v[0]).normalized() * 6.0
		cruiser.warm_up_interior = v[2]
		world.warm_up_building = v[3] if v.size() > 3 else null
		cast.visible = i in [0, 2, 19]
		if cast.visible:
			cast.global_position = v[0] + (v[1] - v[0]).normalized() * 9.0 - Vector3(0, 1.4, 0)
		await get_tree().process_frame
		if v.size() > 3: # the lamps come on a moment later
			await get_tree().process_frame
			await get_tree().process_frame
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
	cruiser.warm_up_interior = false
	world.warm_up_building = null
	governor.ready_to_judge()
	cast.queue_free()
	samples.queue_free()
	vp.queue_free()

func _reset_entities_to_alpha() -> void:
	if world.is_world_ready:
		wildlife.reset()
		crew.reset()
		missions.reset()
		crew.hide_survivors()
	var start_y := world.get_terrain_height(0.0, 0.0)
	cruiser.reset_to_start(Vector3(0.0, start_y, 0.0))
	player.reset_to_station_alpha()

func _on_phase_changed(new_phase: int) -> void:
	if new_phase == GameState.Phase.PLAYING:
		governor.settle(4.0)
	if new_phase == GameState.Phase.PLAYING and GameState.distance_traveled < 1.0 and not NetworkManager.is_multiplayer and not _loading:
		world.reset_world()
		_reset_entities_to_alpha()
		GameState.woke_up.emit("ตื่นนอนที่ศูนย์วิจัย Alpha")

func _on_vehicle_chosen(k: String) -> void:
	if GameState.phase == GameState.Phase.TITLE:
		await _use_vehicle(k)
	# After an expedition the new truck is brought out when the next one starts.

func _use_vehicle(k: String) -> void:
	if cruiser.kind == k:
		return
	crew.reset()
	ui.set_vehicle_busy(true)
	governor.settle(4.0)
	await cruiser.set_vehicle(k)
	ui.set_vehicle_busy(false)

## The saved journey, from the title or after it went wrong.
func continue_journey() -> void:
	var d := SaveGame.read()
	if d.is_empty():
		return
	NetworkManager.leave_room()
	GameState.choose_vehicle(str(d["truck"]), false)
	await _use_vehicle(GameState.vehicle)
	missions.next_draw = int((d["story"] as Dictionary).get("draw", 0))
	_loading = true
	GameState.set_phase(GameState.Phase.TITLE)
	GameState.start_new_expedition()
	_loading = false
	missions.next_draw = int((d["story"] as Dictionary).get("draw", 0))
	world.reset_world()
	_reset_entities_to_alpha()
	SaveGame.apply(d, self)
	if not GameState.mobile_controls_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

var _loading: bool = false

func _on_restart() -> void:
	if NetworkManager.is_multiplayer: # the whole team starts over together
		NetworkManager.ask_restart(GameState.vehicle)
		return
	await _use_vehicle(GameState.vehicle)
	world.reset_world()
	_reset_entities_to_alpha()
	GameState.start_new_expedition()
	GameState.woke_up.emit("ตื่นนอนที่ศูนย์วิจัย Alpha")

func _on_exit() -> void:
	SaveGame.write(self)
	NetworkManager.save_user_progress(GameState.distance_traveled, false)
	NetworkManager.leave_room()
	GameState.start_new_expedition() # everything back to how it was before the journey
	world.reset_world()
	_reset_entities_to_alpha()
	GameState.set_phase(GameState.Phase.TITLE)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_coop_room_joined(_code: String, _created: bool) -> void:
	_clear_remote_avatars()
	GameState.vehicle = Vehicles.clean(str(NetworkManager.latest_room.get("vehicle", "polar")))
	await _use_vehicle(GameState.vehicle)
	world.reset_world()
	_reset_entities_to_alpha()
	GameState.start_new_expedition()
	NetworkManager.apply_latest() # the team's supplies, not a new expedition's
	var r: Dictionary = NetworkManager.latest_room
	cruiser.global_position = Vector3(float(r.get("vx", 0.0)), float(r.get("vy", 0.0)), float(r.get("vz", 0.0)))
	if absf(cruiser.global_position.x) < 0.01 and absf(cruiser.global_position.z) < 0.01:
		cruiser.global_position.y = world.get_terrain_height(0.0, 0.0)
	cruiser.heading_rad = float(r.get("heading", 0.0))
	cruiser.visual_root.rotation = Vector3(float(r.get("pitch", 0.0)), cruiser.heading_rad, float(r.get("roll", 0.0)))
	_wake_player()
	var n := NetworkManager.all_players.size()
	GameState.notify("เข้าห้องรวมแล้ว " + ("มีเพื่อนอยู่ %d คน" % (n - 1) if n > 1 else "คุณเป็นคนแรก เพื่อนที่กดเล่นหลายคนจะมาเจอกันที่นี่"), "good")
	if not GameState.mobile_controls_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _wake_player() -> void:
	# In the bedroom at the centre or, once the team is on the road, on board.
	GameState.carried.clear()
	if NetworkManager.is_multiplayer and cruiser.global_position.z < -150.0:
		player.cruiser_local_pos = cruiser.plan["beside_bed"]
		player.yaw = 0.0
		GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_IN_CRUISER)
		GameState.woke_up.emit("ตื่นนอนบนรถสำรวจ")
	else:
		GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_OUTSIDE)
		player.wake_in_bedroom()
		GameState.woke_up.emit("ตื่นนอนที่ศูนย์วิจัย Alpha")

func _on_respawn() -> void:
	GameState.crew_health = 85.0
	GameState.crew_warmth = maxf(GameState.crew_warmth, 90.0)
	GameState.crew_hunger = maxf(GameState.crew_hunger, 60.0)
	GameState.crew_stamina = maxf(GameState.crew_stamina, 80.0)
	GameState.set_armor(0) # it is back on the rack
	_wake_player()

func _clear_remote_avatars() -> void:
	for pid in _remote_avatars:
		var av: Dictionary = _remote_avatars[pid]
		if is_instance_valid(av["root"]):
			av["root"].queue_free()
	_remote_avatars.clear()

func _on_coop_state_synced(_room: Dictionary, _players: Array) -> void:
	var seen: Dictionary = {}
	for p in NetworkManager.remote_players:
		var pid := str(p.get("player_id", ""))
		if pid == "":
			continue
		seen[pid] = true
		var pmode := int(p.get("mode", 1))
		var in_cruiser := (pmode == GameState.PlayerMode.ON_FOOT_IN_CRUISER or pmode == GameState.PlayerMode.DRIVING)

		# Somebody who has just come in is announced before their first pose, which carries the look.
		var worn := str(p.get("anim", "")).get_slice("|", 1) if "|" in str(p.get("anim", "")) else ""
		if worn == "" and not _remote_avatars.has(pid):
			continue
		if worn != "" and _remote_avatars.has(pid) and _remote_avatars[pid]["look"] != worn:
			_remote_avatars[pid]["root"].queue_free()
			_remote_avatars.erase(pid)

		if not _remote_avatars.has(pid):
			var root := FriendBody.new()
			root.pid = pid
			root.name = "CrewAvatar_" + pid.left(8)
			var look := Looks.unpack(worn)
			var mdl := Looks.build(look)
			mdl.rotation.y = PI
			root.add_child(mdl)
			var ap := Looks.add_animations(mdl, look["g"])
			var pose := ArmPose.new()
			Looks.skeleton(mdl).add_child(pose)
			pose.setup()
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
				"model": mdl, "g": look["g"], "look": worn,
				"track": NetTrack.new(), "steps": {}, "mode": pmode,
				"pose": pose, "gun": ""
			}

		var av: Dictionary = _remote_avatars[pid]
		var root_node: FriendBody = av["root"]
		root_node.aboard = in_cruiser
		root_node.down = str(p.get("anim", "")).begins_with("down")
		if bool(av["in_cruiser"]) != in_cruiser:
			av["in_cruiser"] = in_cruiser
			var new_parent: Node = cruiser.visual_root if in_cruiser else world
			root_node.reparent(new_parent, false)
			av["track"].clear()

		_feed(av, p)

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
			var bits := str(p.get("anim", "idle")).split("|")
			var suit := bits.size() > 2 and bits[2] == "1"
			if suit != bool(av.get("suit", false)):
				av["suit"] = suit
				Armor.dress(av["model"], av["g"], suit)
			_arm_friend(av, bits[3] if bits.size() > 3 and pmode == GameState.PlayerMode.ON_FOOT_OUTSIDE else "")
			av["model"].transform = Transform3D(Basis(Vector3.UP, PI)) * (PlayerController.LYING if bits[0] == "lie" else (PlayerController.FALLEN if bits[0] == "down" else Transform3D.IDENTITY))
			var want := "sit" if pmode == GameState.PlayerMode.DRIVING else str(p.get("anim", "idle")).get_slice("|", 0).to_lower()
			if want in ["lie", "down"]:
				want = "idle"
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

## The weapon a friend is holding: first letter of its name, aimed or low, height of the aim.
func _arm_friend(av: Dictionary, code: String) -> void:
	var pose: ArmPose = av["pose"]
	var id := ""
	if code.length() == 3:
		for w in Weapons.ORDER:
			if w[0] == code[0]:
				id = w
		pose.aiming = code[1] == "a" or id == "knife"
		pose.pitch = int(code[2]) / 9.0 * 1.6 - 0.8
	if id != av["gun"]:
		av["gun"] = id
		if pose.gun:
			pose.gun.queue_free()
			pose.gun = null
		if id != "":
			pose.gun = Weapons.make_model(id)
			av["model"].add_child(pose.gun)
	pose.hold = id

func _hands_on_wheel(av: Dictionary) -> void:
	var pose: ArmPose = av["pose"]
	if av["mode"] == GameState.PlayerMode.DRIVING:
		pose.wheel = cruiser.steering_wheel_node
		pose.hold = ArmPose.WHEEL
	elif pose.hold == ArmPose.WHEEL:
		pose.hold = av["gun"]

func friend_shot(pid: String, id: String) -> void:
	if _remote_avatars.has(pid):
		var pose: ArmPose = _remote_avatars[pid]["pose"]
		if id == "knife":
			pose.swing = 1.0
			AudioManager.play_at("knife_swing", _remote_avatars[pid]["root"].global_position, -6.0, 14.0)
		else:
			if not id in ["mg", "cannon"]:
				pose.kick = float(Weapons.DEF[id]["kick"])

func _feed(av: Dictionary, p: Dictionary) -> void:
	var pmode := int(p.get("mode", 1))
	av["mode"] = pmode
	var at := Vector3(float(p.get("lx", 0.55)), float(p.get("ly", 1.28)), float(p.get("lz", 0.10)))
	var y := float(p.get("yaw", 0.0))
	if pmode == GameState.PlayerMode.DRIVING:
		at = cruiser.plan["seat"] + Vector3(0, 0.05, -0.15) # on the front of the seat, at the wheel
		y = 0.0
	elif pmode == GameState.PlayerMode.ON_FOOT_OUTSIDE:
		at = Vector3(float(p.get("wx", 7.4)), float(p.get("wy", 0.0)), float(p.get("wz", 1.0)))
	av["track"].add(float(p.get("ts", Time.get_ticks_msec())), at, y)

func _on_player_moved(p: Dictionary) -> void:
	var av = _remote_avatars.get(str(p.get("player_id", "")))
	if av == null or bool(av["in_cruiser"]) != (int(p.get("mode", 1)) != GameState.PlayerMode.ON_FOOT_OUTSIDE):
		_on_coop_state_synced({}, []) # somebody new, or stepping in or out
		return
	var worn := str(p.get("anim", "")).get_slice("|", 1) if "|" in str(p.get("anim", "")) else ""
	if worn != "" and worn != av["look"]:
		_on_coop_state_synced({}, []) # changed face or suit in the middle of the game: seen at once
		return
	_feed(av, p)

func _process(delta: float) -> void:
	for pid in _remote_avatars:
		var av: Dictionary = _remote_avatars[pid]
		var r: Node3D = av["root"]
		var tr: NetTrack = av["track"]
		if not is_instance_valid(r):
			continue
		_hands_on_wheel(av)
		if not tr.step(delta):
			continue
		r.position = tr.pos
		r.rotation.y = tr.yaw
		if tr.speed > 0.6 and av["mode"] != GameState.PlayerMode.DRIVING:
			AudioManager.walk_steps(av["ap"], av["steps"], r.global_position, player.surface_at(r.global_position, bool(av["in_cruiser"])), -20.0)
