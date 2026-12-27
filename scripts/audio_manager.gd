extends Node

var _wind_player: AudioStreamPlayer
var _blizzard_player: AudioStreamPlayer
var _engine_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_streams: Dictionary = {}

func _ready() -> void:
	_wind_player = _make_loop_player("res://assets/audio/wind_loop.wav", -14.0)
	_sfx_streams["click"] = load("res://assets/audio/ui_click.wav")
	for i in range(20):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)

func load_rest() -> void:
	# The other sounds arrive with the second download (see Main._load_rest).
	_blizzard_player = _make_loop_player("res://assets/audio/blizzard_loop.wav", -60.0)
	_engine_player = _make_loop_player("res://assets/audio/engine_loop.wav", -60.0)

	var sfx_map := {
		"avalanche": "res://assets/audio/avalanche_rumble.wav",
		"repair": "res://assets/audio/repair_clang.wav",
		"scavenge": "res://assets/audio/scavenge_pickup.wav",
		"eat": "res://assets/audio/eat_warm.wav",
		"flare": "res://assets/audio/flare_fire.wav",
		"impact": "res://assets/audio/impact_thud.wav",
		"victory": "res://assets/audio/victory_chime.wav",
		"gun_pistol": "res://assets/audio/gun_pistol.wav",
		"gun_shotgun": "res://assets/audio/gun_shotgun.wav",
		"gun_rifle": "res://assets/audio/gun_rifle.wav",
		"gun_carbine": "res://assets/audio/gun_carbine.wav",
		"gun_echo": "res://assets/audio/gun_echo.wav",
		"gun_room": "res://assets/audio/gun_room.wav",
		"gun_far": "res://assets/audio/gun_far.wav",
		"reload": "res://assets/audio/reload.wav",
		"dry": "res://assets/audio/dry.wav",
		"bear_roar": "res://assets/audio/bear_roar.wav",
		"mutant_roar": "res://assets/audio/mutant_roar.wav",
		"mammoth_call": "res://assets/audio/mammoth_call.wav",
		"hit_flesh": "res://assets/audio/hit_flesh.wav",
		"hurt": "res://assets/audio/hurt.wav",
		"door_slam": "res://assets/audio/door_slam.wav",
	}
	for k in sfx_map:
		var res = load(sfx_map[k])
		if res:
			_sfx_streams[k] = res

func _make_loop_player(path: String, initial_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var res = load(path)
	if res is AudioStreamWAV:
		var wav: AudioStreamWAV = res.duplicate()
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		# Compute sample frames from byte length (16-bit mono = 2 bytes per frame)
		wav.loop_end = int(wav.data.size() / 2)
		p.stream = wav
	p.volume_db = initial_db
	add_child(p)
	if p.stream != null:
		p.play()
	return p

func _process(delta: float) -> void:
	# Dynamic wind & blizzard mix based on storm intensity + indoor/cabin muffling
	var is_indoors := (GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE) or GameState.is_in_warehouse or GameState.in_hq or GameState.in_ruin
	var inside_muffle := -8.0 if is_indoors else 0.0
	var s := GameState.storm_intensity

	var target_wind_db := lerpf(-18.0, -7.0, s) + inside_muffle
	var target_bliz_db := lerpf(-52.0, -4.5, clampf((s - 0.2) * 1.25, 0.0, 1.0)) + inside_muffle

	_wind_player.volume_db = lerpf(_wind_player.volume_db, target_wind_db, delta * 2.5)
	if _engine_player == null:
		return
	_blizzard_player.volume_db = lerpf(_blizzard_player.volume_db, target_bliz_db, delta * 2.5)

	# Diesel engine sound
	var active_engine := (GameState.phase == GameState.Phase.PLAYING) and GameState.fuel > 0.05 and (GameState.player_mode == GameState.PlayerMode.DRIVING or GameState.npc_driving or GameState.heater_level > 0)
	var speed_ratio := clampf(absf(GameState.current_speed_kmh) / 38.0, 0.0, 1.0)
	var target_eng_db := (-16.0 + speed_ratio * 8.0 + (inside_muffle * 0.35)) if active_engine else -55.0
	var target_pitch := 0.78 + speed_ratio * 0.62 + (0.14 if GameState.low_gear else 0.0)
	_engine_player.volume_db = lerpf(_engine_player.volume_db, target_eng_db, delta * 4.0)
	_engine_player.pitch_scale = lerpf(_engine_player.pitch_scale, target_pitch, delta * 4.5)

var _echo_at: int = 0

func play_shot(sound: String, dist: float) -> void:
	# Up close the gun itself; further away only the boom. The mountains or the walls answer.
	var heavy := sound in ["gun_rifle", "gun_shotgun"]
	var inside := GameState.in_ruin or GameState.in_hq or GameState.is_in_warehouse
	var muffled := -9.0 if GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE else 0.0
	var near := 1.0 - clampf((dist - 12.0) / 55.0, 0.0, 1.0)
	if near > 0.05 and muffled == 0.0:
		play_sfx(sound, linear_to_db(near) + (1.0 if heavy else -1.5) - dist * 0.10, randf_range(0.955, 1.045))
	if near < 0.75 or muffled < 0.0:
		play_sfx("gun_far", -4.0 + muffled - dist * 0.07, randf_range(0.92, 1.08) * (0.95 if heavy else 1.15))
	var now := Time.get_ticks_msec()
	if now - _echo_at > (160 if inside else 330): # a burst shares one echo
		_echo_at = now
		var db := (-7.0 if heavy else -11.0) + muffled - dist * 0.04
		play_sfx("gun_room" if inside else "gun_echo", db, randf_range(0.94, 1.06) * (0.96 if heavy else 1.08))

func play_sfx(name: String, vol_db: float = -4.0, pitch: float = 1.0) -> void:
	if not _sfx_streams.has(name):
		return
	for p in _sfx_players:
		if not p.playing:
			p.stream = _sfx_streams[name]
			p.volume_db = vol_db
			p.pitch_scale = pitch
			p.play()
			return
	_sfx_players[0].stream = _sfx_streams[name]
	_sfx_players[0].volume_db = vol_db
	_sfx_players[0].pitch_scale = pitch
	_sfx_players[0].play()
