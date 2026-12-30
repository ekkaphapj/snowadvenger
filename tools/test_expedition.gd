extends Node
## Run after --import: godot --headless --fixed-fps 60 tools/test_expedition.tscn

func _ready() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	for i in range(400):
		if game.all_ready: break
		await get_tree().process_frame
	if not game.all_ready:
		push_error("Expedition did not load")
		get_tree().quit(1)
		return
	print("Ready in ", Engine.get_process_frames(), " frames at ", Time.get_ticks_msec(), " ms")
	var missions: Missions = game.missions
	var wildlife: Wildlife = game.wildlife
	assert(wildlife.pool.size() == 24)
	for c in wildlife.pool:
		assert((c._crown != null) == c.info["mutant"])
		if c._crown:
			assert(c._crown.mesh.get_surface_count() == 1)
			assert(c._crown.get_parent().bone_idx >= 0)
	for test in [["nest", "stalker", 0], ["choir", "wraith", 1], ["convoy", "burrower", 1],
			["uplink", "stalker", 1], ["uplink", "hollow_bear", 1], ["ship", "stalker", 2]]:
		var k: String = test[1]
		var at: Vector3 = missions._spots[test[0]]
		missions.attack([k], at, 24.0, game.player)
		var c := wildlife.alive().filter(func(a): return a.kind == k)[0] as Horror
		assert(c._form == test[2])
		assert(c.info == Creature.KIND[k] and c.hp == c.info["hp"])
		var row := c.row(c.get_index())
		var peer := wildlife._free(k) as Horror
		peer.follow_row(row, 1.0)
		assert(peer._form == c._form and peer._crown.mesh == c._crown.mesh)
		assert(peer.veil == c.veil and row.size() == 13)
		if k == "wraith":
			c.veil = 0.0
			c._show_veil()
			assert(c._crown.material_override.albedo_color.a == 1.0)
			assert(peer._crown.material_override.albedo_color.a < 0.1)
		peer.despawn()
		c.despawn()
		c.spawn(at, 0.0)
		assert(c._form == 0)
		assert(c._hide.albedo_color.r == Creature._material(k, "hide").albedo_color.r)
		c.despawn()
	missions._prepare({"id": "den", "pos": missions._spots["den"]})
	assert(missions._boss._form == 1 and missions._boss.hp == 640.0)
	assert(missions._boss.row(0)[10] == 7)
	for m in game.crew.members:
		m.visible = false
		assert(not m._model.can_process())
		m.visible = true
		assert(m._model.can_process())
	GameState.start_new_expedition()
	for i in range(650):
		await get_tree().process_frame
	assert(GameState.phase == GameState.Phase.PLAYING)
	# Let the audio thread release its streams before the test process exits.
	AudioManager.process_mode = Node.PROCESS_MODE_DISABLED
	game.process_mode = Node.PROCESS_MODE_DISABLED
	for player in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	await get_tree().create_timer(0.2).timeout
	print("PASS expedition, forms, pool reuse, network rows and crew visibility")
	get_tree().quit()
