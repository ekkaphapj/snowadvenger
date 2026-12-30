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
	# Synchronous fallback kept for direct callers; Main._load_rest uses load_rest_async().
	_load_rest_loops()
	var sfx_map := _rest_sfx_map()
	for k in sfx_map:
		var res = load(sfx_map[k])
		if res:
			_sfx_streams[k] = res
	_load_rest_music()

func load_rest_async() -> void:
	# Spreads loading ~80 QOA WAVs across frames so single-threaded Web WASM stays responsive.
	_load_rest_loops()
	var sfx_map := _rest_sfx_map()
	var slice := Time.get_ticks_usec()
	for k in sfx_map:
		var res = load(sfx_map[k])
		if res:
			_sfx_streams[k] = res
		if Time.get_ticks_usec() - slice >= 12000:
			await get_tree().process_frame
			slice = Time.get_ticks_usec()
	_load_rest_music()

func _load_rest_loops() -> void:
	if _blizzard_player == null:
		_blizzard_player = _make_loop_player("res://assets/audio/blizzard_loop.wav", -60.0)
	if _engine_player == null:
		_engine_player = _make_loop_player("res://assets/audio/engine_loop.wav", -60.0)

	if _cave_player == null:
		_cave_player = _make_loop_player("res://assets/audio/cave_loop.wav", -60.0)
		_fall_player = _make_loop_player("res://assets/audio/cave_fall.wav", -60.0)

var _cave_player: AudioStreamPlayer
var _fall_player: AudioStreamPlayer

func _rest_sfx_map() -> Dictionary:
	var sfx_map := {
		"avalanche": "res://assets/audio/avalanche_rumble.wav",
		"repair": "res://assets/audio/repair_clang.wav",
		"scavenge": "res://assets/audio/scavenge_pickup.wav",
		"eat": "res://assets/audio/eat_warm.wav",
		"flare": "res://assets/audio/flare_fire.wav",
		"impact": "res://assets/audio/impact_thud.wav",
		"victory": "res://assets/audio/victory_chime.wav",
		"gun_echo": "res://assets/audio/gun_echo.wav",
		"gun_room": "res://assets/audio/gun_room.wav",
		"gun_far": "res://assets/audio/gun_far.wav",
		"dry": "res://assets/audio/dry.wav",
		"bear_roar": "res://assets/audio/bear_roar.wav",
		"mutant_roar": "res://assets/audio/mutant_roar.wav",
		"mammoth_call": "res://assets/audio/mammoth_call.wav",
		"hit_flesh": "res://assets/audio/hit_flesh.wav",
		"hurt": "res://assets/audio/hurt.wav",
		"door_slam": "res://assets/audio/door_slam.wav",
	}
	for n in ["bear_growl", "bear_huff", "mutant_growl", "mutant_scream", "mutant_click", "seal_moan", "mammoth_rumble", "howl_far", "claw_metal",
			"step_giant", "step_snow0", "step_snow1", "step_snow2", "step_snow3", "step_snow4", "step_floor0", "step_floor1", "step_floor2", "step_floor3", "step_floor4", "step_metal0", "step_metal1", "step_metal2", "step_metal3", "step_metal4", "radar_ping", "radio_in", "armor_on", "armor_off",
			"gun_pistol0", "gun_pistol1", "gun_pistol2", "gun_shotgun0", "gun_shotgun1", "gun_shotgun2", "gun_rifle0", "gun_rifle1", "gun_rifle2", "gun_carbine0", "gun_carbine1", "gun_carbine2",
			"mag_out", "mag_in", "bolt_home", "pistol_out", "pistol_in", "slide_home", "shell_in", "shell_in2", "pump", "bolt", "draw", "draw_small", "knife_swing", "knife_swing2", "knife_hit",
			"stalk_click", "stalk_shriek", "wraith_wail", "wraith_hiss", "burrow_rumble", "burrow_screech", "hollow_roar", "levi_song", "levi_roar", "king_roar", "king_voice", "ice_crack", "ice_spikes",
			"gun_mg0", "gun_mg1", "gun_mg2", "gun_cannon0", "blast", "shell_load", "gun_fifty0", "gun_fifty1", "gun_launcher0", "gun_launcher1", "gun_lmg0", "gun_lmg1",
			"weaver_chitter", "weaver_hiss", "queen_scream", "queen_song", "watcher_scrape", "watcher_sting", "listener_click", "listener_roar", "listener_breath", "crystal0", "crystal_wrong", "ice_heart", "gate_open", "web_snap"]:
		sfx_map[n] = "res://assets/audio/%s.wav" % n
	return sfx_map

func _load_rest_music() -> void:
	for n in MUSIC:
		if _music.has(n):
			continue
		var p := AudioStreamPlayer.new()
		var tune: AudioStreamWAV = load("res://assets/audio/music_%s.wav" % n)
		tune.loop_mode = AudioStreamWAV.LOOP_FORWARD
		tune.loop_begin = 0
		tune.loop_end = int(tune.get_length() * tune.mix_rate)
		p.stream = tune
		p.volume_db = SILENT
		add_child(p)
		_music[n] = p

# ------------------------------------------------------------------ music
const MUSIC := {"road": -13.0, "home": -14.0, "hunt": -10.0} # loudness of each piece
const SILENT := -60.0
var _music: Dictionary = {}
var _tense: float = 0.0
var _howl_in: float = 40.0

func _play_music(delta: float) -> void:
	# One piece fades into the other: at the centre, on the road, and when something is after you.
	_tense = maxf(_tense - delta * 0.12, GameState.danger)
	var want := "road"
	if GameState.phase == GameState.Phase.PLAYING:
		if _tense > 0.35: want = "hunt"
		elif GameState.in_hq: want = "home"
		elif GameState.in_cave != "": want = "" # only the cave itself
	for n in _music:
		var p: AudioStreamPlayer = _music[n]
		var on: bool = n == want and GameState.music_on
		if on and not p.playing:
			p.play()
		p.volume_db = move_toward(p.volume_db, MUSIC[n] if on else SILENT, delta * (26.0 if on else 15.0))
		if not on and p.playing and p.volume_db <= SILENT + 1.0:
			p.stop()

# ------------------------------------------------------------------ in the world
func play_at(sound: String, at: Vector3, vol_db: float = -4.0, reach: float = 40.0, pitch: float = 1.0) -> void:
	# Fainter with distance, and dull through the walls of the vehicle.
	var d := at.distance_to(GameState.player_world_pos if GameState.player_mode != GameState.PlayerMode.DRIVING else GameState.vehicle_pos)
	if d > reach:
		return
	var db := vol_db - 26.0 * pow(d / reach, 0.8)
	if GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE:
		db -= 9.0
	play_sfx(sound, db, pitch * randf_range(0.93, 1.07))

# When the feet touch the ground, as a part of each animation.
const TOUCH := {"walk": [0.34, 0.83], "run": [0.43, 0.91]}
var _last_step: int = -1

## Call every frame for somebody who walks: a soft step when a foot comes down. `state` remembers where they were.
func walk_steps(ap: AnimationPlayer, state: Dictionary, at: Vector3, surface: String, db: float) -> void:
	if not GameState.steps_on or ap == null or not TOUCH.has(ap.current_animation):
		return
	var part := fposmod(ap.current_animation_position / maxf(ap.current_animation_length, 0.01), 1.0)
	var was: float = state.get("step_at", part)
	state["step_at"] = part
	var now := Time.get_ticks_msec()
	for t: float in TOUCH[ap.current_animation]:
		if (was < t and part >= t) or (part < was - 0.5 and (part >= t or was < t)):
			if now - int(state.get("step_ms", 0)) < 300: # quick feet: one sound for every other step
				return
			state["step_ms"] = now
			var n := randi() % 5
			if n == _last_step:
				n = (n + 1) % 5
			_last_step = n
			play_at("step_%s%d" % [surface, n], at, db, 12.0)
			return

func _night_sounds(delta: float) -> void:
	_howl_in -= delta
	if _howl_in <= 0.0:
		_howl_in = randf_range(55.0, 130.0)
		if GameState.phase == GameState.Phase.PLAYING and (GameState.is_night_time() or GameState.in_ruin) and not GameState.in_hq:
			play_sfx("howl_far", randf_range(-20.0, -14.0) - (6.0 if GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE else 0.0), randf_range(0.82, 1.05))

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
	_play_music(delta)
	_night_sounds(delta)
	if _cave_player:
		var deep := GameState.phase == GameState.Phase.PLAYING and GameState.in_cave != ""
		_cave_player.volume_db = move_toward(_cave_player.volume_db, -7.0 if deep else -60.0, delta * (30.0 if deep else 22.0))
		_fall_player.volume_db = move_toward(_fall_player.volume_db, -4.0 if deep and Depths.I and Depths.I._fall > 0.0 else -60.0, delta * 40.0)
	_blizzard_player.volume_db = lerpf(_blizzard_player.volume_db, target_bliz_db, delta * 2.5)

	# Diesel engine sound
	var active_engine := (GameState.phase == GameState.Phase.PLAYING) and GameState.fuel > 0.05 and (GameState.player_mode == GameState.PlayerMode.DRIVING or GameState.npc_driving or GameState.heater_level > 0)
	var speed_ratio := clampf(absf(GameState.current_speed_kmh) / 38.0, 0.0, 1.0)
	var target_eng_db := (-16.0 + speed_ratio * 8.0 + (inside_muffle * 0.35)) if active_engine else -55.0
	var target_pitch := 0.78 + speed_ratio * 0.62 + (0.14 if GameState.low_gear else 0.0)
	_engine_player.volume_db = lerpf(_engine_player.volume_db, target_eng_db, delta * 4.0)
	_engine_player.pitch_scale = lerpf(_engine_player.pitch_scale, target_pitch, delta * 4.5)

var _echo_at: int = 0
var _take: int = 0

const TAKES := {"gun_cannon": 1, "gun_fifty": 2, "gun_launcher": 2, "gun_lmg": 2}

func play_shot(sound: String, dist: float) -> void:
	# Up close the gun itself; further away only the boom. The mountains or the walls answer.
	var heavy := sound in ["gun_rifle", "gun_shotgun", "gun_fifty", "gun_cannon"]
	var inside := GameState.in_ruin or GameState.in_hq or GameState.is_in_warehouse
	var muffled := -9.0 if GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE and not GameState.gunning else 0.0
	var near := 1.0 - clampf((dist - 12.0) / 55.0, 0.0, 1.0)
	if near > 0.05 and muffled == 0.0:
		var n: int = TAKES.get(sound, 3)
		_take = (_take + 1 + randi() % 2) % 3 # never the same recording twice in a row
		play_sfx(sound + str(_take % n), linear_to_db(near) + (1.0 if heavy else -1.5) - dist * 0.10, randf_range(0.955, 1.045))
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
