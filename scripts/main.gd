extends Node3D

var world: AntarcticWorld
var cruiser: SnowCruiser
var player: PlayerController
var ui: GameUI

func _ready() -> void:
	world = AntarcticWorld.new()
	world.name = "AntarcticWorld"
	add_child(world)

	cruiser = SnowCruiser.new()
	cruiser.name = "SnowCruiser"
	cruiser.world_ref = world
	add_child(cruiser)
	world.cruiser = cruiser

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

func _reset_entities_to_alpha() -> void:
	var start_y := world.get_terrain_height(0.0, 0.0)
	cruiser.reset_to_start(Vector3(0.0, start_y, 0.0))
	player.reset_to_station_alpha()

func _on_phase_changed(new_phase: int) -> void:
	if new_phase == GameState.Phase.PLAYING and GameState.distance_traveled < 1.0:
		world.reset_world()
		_reset_entities_to_alpha()

func _on_restart() -> void:
	world.reset_world()
	_reset_entities_to_alpha()
	GameState.start_new_expedition()
