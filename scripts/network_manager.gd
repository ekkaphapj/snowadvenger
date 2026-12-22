extends Node

signal auth_succeeded(user: Dictionary)
signal auth_failed(msg: String)
signal auth_logged_out
signal room_joined(code: String, is_host: bool)
signal room_left
signal room_error(msg: String)
signal state_synced(room: Dictionary, players: Array)
signal driver_claim_result(accepted: bool, notice: String)
signal health_checked(ok: bool, msg: String)
signal remote_flare_launched(origin: Vector3, fwd: Vector3)

const CONFIG_PATH := "user://mp_config.cfg"
const DEFAULT_SERVER_URL := "https://snow-cruiser-coop-d1.ekapap-j.workers.dev"
const SYNC_INTERVAL := 0.28

var server_url: String = DEFAULT_SERVER_URL
var player_id: String = ""
var player_name: String = "Explorer"

# Phone + 4-digit PIN Authentication State (Cloudflare D1)
var is_logged_in: bool = false
var user_phone: String = ""
var saved_phone: String = ""
var user_best_distance: float = 0.0
var user_wins: int = 0

var is_multiplayer: bool = false
var is_host: bool = false
var room_code: String = ""
var driver_id: String = ""
var driver_name: String = ""
var last_event_id: int = 0
var is_local_sleeping: bool = false

var latest_room: Dictionary = {}
var latest_doors: Dictionary = {}
var latest_looted: Dictionary = {}
var all_players: Array = []
var remote_players: Array = []
var _last_seen_flare_id: int = 0
var _local_override_until_ms: Dictionary = {}

var _sync_http: HTTPRequest
var _action_http: HTTPRequest
var _sync_busy: bool = false
var _action_busy: bool = false
var _sync_timer: float = 0.0
var _action_queue: Array[Dictionary] = []

var local_pose: Dictionary = {
	"mode": 0, "lx": 0.65, "ly": 1.28, "lz": 0.10,
	"wx": 7.4, "wy": 0.0, "wz": 1.0, "yaw": 0.0,
	"anim": "idle", "room_name": "", "status_text": "", "is_sleeping": false
}
var local_vehicle: Dictionary = {}

func _ready() -> void:
	_load_config()
	_sync_http = HTTPRequest.new()
	_sync_http.timeout = 8.0
	add_child(_sync_http)
	_sync_http.request_completed.connect(_on_sync_completed)

	_action_http = HTTPRequest.new()
	_action_http.timeout = 8.0
	add_child(_action_http)
	_action_http.request_completed.connect(_on_action_completed)

func _load_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var saved_u := str(cfg.get_value("mp", "server_url", "")).strip_edges()
		if saved_u != "":
			server_url = saved_u
		player_name = str(cfg.get_value("mp", "player_name", "Explorer")).strip_edges()
		player_id = str(cfg.get_value("mp", "player_id", "")).strip_edges()
		saved_phone = str(cfg.get_value("auth", "saved_phone", "")).strip_edges()
	if server_url == "":
		server_url = DEFAULT_SERVER_URL
	if player_id == "":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		player_id = "p_%d_%d" % [Time.get_unix_time_from_system(), rng.randi_range(1000, 999999)]
		save_config()

func save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("mp", "server_url", server_url)
	cfg.set_value("mp", "player_name", player_name)
	cfg.set_value("mp", "player_id", player_id)
	cfg.set_value("auth", "saved_phone", saved_phone)
	cfg.save(CONFIG_PATH)

func _clean_url(raw: String) -> String:
	var u := raw.strip_edges()
	if u == "":
		u = DEFAULT_SERVER_URL
	while u.ends_with("/"):
		u = u.left(u.length() - 1)
	return u

func _digits_only(raw: String) -> String:
	var out := ""
	for i in range(raw.length()):
		var ch := raw.substr(i, 1)
		if ch >= "0" and ch <= "9":
			out += ch
	return out

# ==============================================================
# AUTHENTICATION: PHONE NUMBER + 4-DIGIT PIN (Cloudflare D1)
# ==============================================================
func auth_login(phone_raw: String, pin_raw: String) -> void:
	var phone := _digits_only(phone_raw)
	var pin := pin_raw.strip_edges()
	if phone.length() < 9 or phone.length() > 15:
		auth_failed.emit("กรุณากรอกเบอร์โทรศัพท์ 9-15 หลัก (เช่น 0812345678)")
		return
	if pin.length() != 4 or _digits_only(pin).length() != 4:
		auth_failed.emit("กรุณากรอกรหัส PIN ตัวเลข 4 หลักเท่านั้น")
		return

	var u := _clean_url(server_url)
	var req := HTTPRequest.new()
	req.timeout = 10.0
	add_child(req)
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if code == 200 and typeof(parsed) == TYPE_DICTIONARY and bool(parsed.get("ok", false)):
			_apply_auth_user(parsed.get("user", {}))
		else:
			var msg := str(parsed.get("error", "เข้าสู่ระบบไม่สำเร็จ (HTTP %d)" % code)) if typeof(parsed) == TYPE_DICTIONARY else ("เชื่อมต่อเซิร์ฟเวอร์ไม่ได้ (HTTP %d)" % code)
			auth_failed.emit(msg)
	)
	var payload := JSON.stringify({"phone": phone, "pin": pin})
	var err := req.request(u + "/api/auth/login", ["Content-Type: application/json"], HTTPClient.METHOD_POST, payload)
	if err != OK:
		req.queue_free()
		auth_failed.emit("ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ Cloudflare D1 ได้")

func auth_register(phone_raw: String, pin_raw: String, display_name_raw: String) -> void:
	var phone := _digits_only(phone_raw)
	var pin := pin_raw.strip_edges()
	var dname := display_name_raw.strip_edges()
	if phone.length() < 9 or phone.length() > 15:
		auth_failed.emit("กรุณากรอกเบอร์โทรศัพท์ 9-15 หลัก (เช่น 0812345678)")
		return
	if pin.length() != 4 or _digits_only(pin).length() != 4:
		auth_failed.emit("กรุณากรอกรหัส PIN ตัวเลข 4 หลักเท่านั้น")
		return

	var u := _clean_url(server_url)
	var req := HTTPRequest.new()
	req.timeout = 10.0
	add_child(req)
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if code == 200 and typeof(parsed) == TYPE_DICTIONARY and bool(parsed.get("ok", false)):
			_apply_auth_user(parsed.get("user", {}))
		else:
			var msg := str(parsed.get("error", "สมัครสมาชิกไม่สำเร็จ (HTTP %d)" % code)) if typeof(parsed) == TYPE_DICTIONARY else ("เชื่อมต่อเซิร์ฟเวอร์ไม่ได้ (HTTP %d)" % code)
			auth_failed.emit(msg)
	)
	var payload := JSON.stringify({"phone": phone, "pin": pin, "display_name": dname})
	var err := req.request(u + "/api/auth/register", ["Content-Type: application/json"], HTTPClient.METHOD_POST, payload)
	if err != OK:
		req.queue_free()
		auth_failed.emit("ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ Cloudflare D1 ได้")

func _apply_auth_user(u_dict: Dictionary) -> void:
	is_logged_in = true
	user_phone = str(u_dict.get("phone", ""))
	saved_phone = user_phone
	player_name = str(u_dict.get("display_name", "Explorer"))
	player_id = "u_" + user_phone
	user_wins = int(u_dict.get("expeditions_won", 0))
	user_best_distance = float(u_dict.get("best_distance", 0.0))
	save_config()
	auth_succeeded.emit(u_dict)

func auth_logout() -> void:
	leave_room()
	is_logged_in = false
	user_phone = ""
	auth_logged_out.emit()

func save_user_progress(dist: float, won: bool) -> void:
	if not is_logged_in or user_phone == "":
		return
	var u := _clean_url(server_url)
	var req := HTTPRequest.new()
	req.timeout = 8.0
	add_child(req)
	req.request_completed.connect(func(_r, _c, _h, _b): req.queue_free())
	var payload := JSON.stringify({"phone": user_phone, "distance": dist, "won": won})
	if req.request(u + "/api/auth/save_progress", ["Content-Type: application/json"], HTTPClient.METHOD_POST, payload) != OK:
		req.queue_free()

# ==============================================================
# CO-OP MULTIPLAYER (Cloudflare D1)
# ==============================================================
func is_local_driver() -> bool:
	if not is_multiplayer:
		return true
	return driver_id == player_id

func can_local_claim_driver() -> bool:
	if not is_multiplayer:
		return true
	return driver_id == "" or driver_id == player_id

func test_server(url_raw: String) -> void:
	var u := _clean_url(url_raw)
	if not u.begins_with("http://") and not u.begins_with("https://"):
		health_checked.emit(false, "กรุณาใส่ URL ที่ขึ้นต้นด้วย https://")
		return
	server_url = u
	save_config()
	var req := HTTPRequest.new()
	req.timeout = 8.0
	add_child(req)
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		if code == 200:
			var parsed = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY and bool(parsed.get("ok", false)):
				health_checked.emit(true, "เชื่อมต่อ Cloudflare D1 Server สำเร็จ! พร้อมสร้างหรือเข้าห้อง Co-op")
				return
		health_checked.emit(false, "เชื่อมต่อไม่ได้ (HTTP %d) — ตรวจสอบ URL ของ Cloudflare Worker" % code)
	)
	var err := req.request(u + "/api/health", [], HTTPClient.METHOD_GET)
	if err != OK:
		req.queue_free()
		health_checked.emit(false, "ไม่สามารถส่งคำขอเชื่อมต่อไปยังเซิร์ฟเวอร์ได้")

func create_room(url_raw: String, p_name: String) -> void:
	var u := _clean_url(url_raw)
	server_url = u
	player_name = p_name.strip_edges()
	if player_name == "":
		player_name = "Explorer"
	save_config()

	var payload := JSON.stringify({"player_id": player_id, "name": player_name})
	var req := HTTPRequest.new()
	req.timeout = 10.0
	add_child(req)
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if code == 200 and typeof(parsed) == TYPE_DICTIONARY and bool(parsed.get("ok", false)):
			is_multiplayer = true
			is_host = true
			room_code = str(parsed.get("code", ""))
			last_event_id = 0
			_apply_snapshot(parsed)
			room_joined.emit(room_code, true)
		else:
			var msg := str(parsed.get("error", "สร้างห้องไม่สำเร็จ (HTTP %d)" % code)) if typeof(parsed) == TYPE_DICTIONARY else ("สร้างห้องไม่สำเร็จ (HTTP %d)" % code)
			room_error.emit(msg)
	)
	var err := req.request(u + "/api/rooms/create", ["Content-Type: application/json"], HTTPClient.METHOD_POST, payload)
	if err != OK:
		req.queue_free()
		room_error.emit("ไม่สามารถเชื่อมต่อ Cloudflare Server ได้")

func join_room(url_raw: String, p_name: String, code_raw: String) -> void:
	var u := _clean_url(url_raw)
	var rc := code_raw.strip_edges().to_upper()
	if rc == "":
		room_error.emit("กรุณากรอกรหัสห้อง 4 ตัวก่อนกดเข้าร่วม")
		return
	server_url = u
	player_name = p_name.strip_edges()
	if player_name == "":
		player_name = "Crewmate"
	save_config()

	var payload := JSON.stringify({"player_id": player_id, "name": player_name, "code": rc})
	var req := HTTPRequest.new()
	req.timeout = 10.0
	add_child(req)
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if code == 200 and typeof(parsed) == TYPE_DICTIONARY and bool(parsed.get("ok", false)):
			is_multiplayer = true
			is_host = false
			room_code = str(parsed.get("code", rc))
			last_event_id = 0
			_apply_snapshot(parsed)
			room_joined.emit(room_code, false)
		else:
			var msg := str(parsed.get("error", "เข้าห้องไม่สำเร็จ (HTTP %d)" % code)) if typeof(parsed) == TYPE_DICTIONARY else ("เข้าห้องไม่สำเร็จ (HTTP %d)" % code)
			room_error.emit(msg)
	)
	var err := req.request(u + "/api/rooms/join", ["Content-Type: application/json"], HTTPClient.METHOD_POST, payload)
	if err != OK:
		req.queue_free()
		room_error.emit("ไม่สามารถเชื่อมต่อ Cloudflare Server ได้")

func leave_room() -> void:
	if is_multiplayer and is_local_driver():
		send_action("release_driver")
	is_multiplayer = false
	is_host = false
	room_code = ""
	driver_id = ""
	driver_name = ""
	all_players.clear()
	remote_players.clear()
	latest_room.clear()
	latest_doors.clear()
	latest_looted.clear()
	_last_seen_flare_id = 0
	_local_override_until_ms.clear()
	_action_queue.clear()
	room_left.emit()

func mark_local_override(key: String, duration_ms: int = 850) -> void:
	_local_override_until_ms[key] = Time.get_ticks_msec() + duration_ms

func has_local_override(key: String) -> bool:
	return Time.get_ticks_msec() < int(_local_override_until_ms.get(key, 0))

func send_action(action_name: String, payload: Dictionary = {}) -> void:
	if not is_multiplayer or room_code == "":
		return
	_action_queue.append({"action": action_name, "payload": payload})
	_pump_action_queue()

func _pump_action_queue() -> void:
	if _action_busy or _action_queue.is_empty() or not is_multiplayer:
		return
	var item: Dictionary = _action_queue.pop_front()
	_action_busy = true
	var body := JSON.stringify({
		"player_id": player_id,
		"name": player_name,
		"action": item["action"],
		"payload": item["payload"],
		"last_event_id": last_event_id
	})
	var err := _action_http.request(
		"%s/api/rooms/%s/action" % [server_url, room_code],
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		body
	)
	if err != OK:
		_action_busy = false

func _on_action_completed(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_action_busy = false
	if code == 200 and is_multiplayer:
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY and bool(parsed.get("ok", false)):
			var accepted := bool(parsed.get("accepted", true))
			var notice := str(parsed.get("notice", ""))
			_local_override_until_ms.clear()
			_apply_snapshot(parsed)
			if not accepted and notice != "":
				GameState.notify(notice, "warn")
			if str(parsed.get("room", {}).get("driver_id", "")) == player_id or not accepted:
				driver_claim_result.emit(accepted, notice)
	_pump_action_queue()

func _process(delta: float) -> void:
	if not is_multiplayer or room_code == "" or GameState.phase != GameState.Phase.PLAYING:
		return
	_sync_timer -= delta
	if _sync_timer <= 0.0 and not _sync_busy:
		_sync_timer = SYNC_INTERVAL
		_do_sync()

func _do_sync() -> void:
	_sync_busy = true
	local_pose["is_sleeping"] = is_local_sleeping
	var body_dict: Dictionary = {
		"player_id": player_id,
		"name": player_name,
		"last_event_id": last_event_id,
		"player": local_pose
	}
	if is_local_driver() or (driver_id == "" and is_host):
		body_dict["vehicle"] = local_vehicle

	var err := _sync_http.request(
		"%s/api/rooms/%s/sync" % [server_url, room_code],
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		JSON.stringify(body_dict)
	)
	if err != OK:
		_sync_busy = false

func _on_sync_completed(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_sync_busy = false
	if not is_multiplayer or code != 200:
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY and bool(parsed.get("ok", false)):
		_apply_snapshot(parsed)

func _apply_snapshot(snap: Dictionary) -> void:
	var r = snap.get("room", {})
	if typeof(r) == TYPE_DICTIONARY and not r.is_empty():
		latest_room = r
		driver_id = str(r.get("driver_id", ""))
		driver_name = str(r.get("driver_name", ""))

		if not is_local_driver():
			GameState.fuel = float(r.get("fuel", GameState.fuel))
			GameState.hull_integrity = float(r.get("hull", GameState.hull_integrity))
			GameState.engine_integrity = float(r.get("engine", GameState.engine_integrity))
			GameState.tire_integrity = float(r.get("tires", GameState.tire_integrity))
			GameState.weather = int(r.get("weather", GameState.weather))
			GameState.storm_intensity = float(r.get("storm_intensity", GameState.storm_intensity))
			GameState.aurora_intensity = float(r.get("aurora_intensity", GameState.aurora_intensity))
			if r.has("time_of_day"):
				GameState.time_of_day = float(r.get("time_of_day", GameState.time_of_day))
		else:
			GameState.fuel = maxf(GameState.fuel, float(r.get("fuel", GameState.fuel)))
			GameState.hull_integrity = maxf(GameState.hull_integrity, float(r.get("hull", GameState.hull_integrity)))
			GameState.engine_integrity = maxf(GameState.engine_integrity, float(r.get("engine", GameState.engine_integrity)))
			GameState.tire_integrity = maxf(GameState.tire_integrity, float(r.get("tires", GameState.tire_integrity)))

		if not has_local_override("supplies"):
			GameState.reserve_fuel = float(r.get("reserve_fuel", GameState.reserve_fuel))
			GameState.food = int(r.get("food", GameState.food))
			GameState.spare_parts = int(r.get("spare_parts", GameState.spare_parts))
			GameState.spare_tires = int(r.get("spare_tires", GameState.spare_tires))
			GameState.medkits = int(r.get("medkits", GameState.medkits))
			GameState.flares = int(r.get("flares", GameState.flares))
		if not has_local_override("heater_level"):
			GameState.heater_level = int(r.get("heater_level", GameState.heater_level))
		if not has_local_override("headlights_on"):
			GameState.headlights_on = int(r.get("headlights_on", 1)) == 1
		if not has_local_override("door:exterior"):
			GameState.cruiser_door_open = int(r.get("cruiser_door_open", 0)) == 1

		var dp = JSON.parse_string(str(r.get("doors_json", "{}")))
		if typeof(dp) == TYPE_DICTIONARY:
			latest_doors = dp

		var lp = JSON.parse_string(str(r.get("looted_json", "{}")))
		if typeof(lp) == TYPE_DICTIONARY:
			latest_looted = lp

		var fjson := str(r.get("last_flare_json", ""))
		if fjson != "":
			var fp = JSON.parse_string(fjson)
			if typeof(fp) == TYPE_DICTIONARY:
				var fid := int(fp.get("id", 0))
				if fid > _last_seen_flare_id:
					var first_init := (_last_seen_flare_id == 0 and last_event_id == 0)
					_last_seen_flare_id = fid
					if not first_init and str(fp.get("by", "")) != player_id:
						var origin := Vector3(float(fp.get("ox", 0.0)), float(fp.get("oy", 7.2)), float(fp.get("oz", 0.0)))
						var fwd := Vector3(float(fp.get("fx", 0.0)), float(fp.get("fy", 0.0)), float(fp.get("fz", -1.0)))
						remote_flare_launched.emit(origin, fwd)

	var plist = snap.get("players", [])
	if typeof(plist) == TYPE_ARRAY:
		all_players = plist
		remote_players.clear()
		for p in plist:
			if typeof(p) == TYPE_DICTIONARY and str(p.get("player_id", "")) != player_id:
				remote_players.append(p)

	var evs = snap.get("events", [])
	if typeof(evs) == TYPE_ARRAY:
		var is_first := (last_event_id == 0)
		for ev in evs:
			if typeof(ev) == TYPE_DICTIONARY:
				var eid := int(ev.get("id", 0))
				if eid > last_event_id:
					last_event_id = eid
					if not is_first:
						var msg := str(ev.get("message", ""))
						if msg != "":
							GameState.notify(msg, "good")

	state_synced.emit(latest_room, all_players)
