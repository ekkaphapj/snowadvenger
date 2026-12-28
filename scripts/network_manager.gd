extends Node

signal auth_succeeded(user: Dictionary)
signal auth_failed(msg: String)
signal auth_logged_out
signal room_joined(code: String, is_host: bool)
signal room_left
signal room_error(msg: String)
signal player_moved(p: Dictionary)           # one friend, straight from the server
signal vehicle_moved(v: Dictionary)
signal state_synced(room: Dictionary, players: Array)
signal driver_claim_result(accepted: bool, notice: String)
signal health_checked(ok: bool, msg: String)
signal remote_flare_launched(origin: Vector3, fwd: Vector3)

const CONFIG_PATH := "user://mp_config.cfg"
const DEFAULT_SERVER_URL := "https://snow-cruiser-coop-d1.ekapap-j.workers.dev"
const SESSION_KEY := "snow_cruiser_session"
const SYNC_INTERVAL := 0.12        # crewmates in the room: smooth shared movement
const FULL_EVERY := 5              # one sync in this many asks for everything, the others only send
const SYNC_INTERVAL_SOLO := 2.0    # alone in the room: nobody to show movement to
const SYNC_INTERVAL_HTTP := 0.5    # fallback when WebSocket is blocked (each sync is a billed request)
const WS_CONNECT_TIMEOUT := 6.0
const WS_REPLY_TIMEOUT := 6.0
const WS_MAX_FAILURES := 3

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

# Live room connection. Falls back to HTTP polling if it cannot be opened.
var _ws: WebSocketPeer
var _ws_closing: WebSocketPeer # still polled so the last messages and the close handshake go out
var _ws_timer: float = 0.0
var _ws_failures: int = 0
var _pending_actions: int = 0

# Fuel and damage this client has used up while in charge of the vehicle, as a running
# total since joining. The server subtracts what it has not counted yet and acknowledges
# the total, so the local value is always: server value - (total - acknowledged).
var vehicle_owner_id: String = ""
var _drained: Dictionary = {"fuel": 0.0, "hull": 0.0, "engine": 0.0, "tires": 0.0}

var held: String = "" # the weapon in the hands, aimed or not, and how high; see PlayerController
var local_pose: Dictionary = {
	"mode": 0, "lx": 0.65, "ly": 1.28, "lz": 0.10,
	"wx": 7.4, "wy": 0.0, "wz": 1.0, "yaw": 0.0,
	"anim": "idle", "room_name": "", "status_text": "", "is_sleeping": false
}
var local_vehicle: Dictionary = {}

func _ready() -> void:
	_load_config()
	_recall_vehicle()
	GameState.music_on = recall("music") != "0"
	GameState.steps_on = recall("steps") != "0"
	if recall("picture") in ["sharp", "fast"]:
		GameState.picture = recall("picture")
	_sync_http = HTTPRequest.new()
	_sync_http.timeout = 8.0
	add_child(_sync_http)
	_sync_http.request_completed.connect(_on_sync_completed)

	_action_http = HTTPRequest.new()
	_action_http.timeout = 8.0
	add_child(_action_http)
	_action_http.request_completed.connect(_on_action_completed)

func _load_config() -> void:
	var session := ""
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var saved_u := str(cfg.get_value("mp", "server_url", "")).strip_edges()
		if saved_u != "":
			server_url = saved_u
		player_name = str(cfg.get_value("mp", "player_name", "Explorer")).strip_edges()
		player_id = str(cfg.get_value("mp", "player_id", "")).strip_edges()
		saved_phone = str(cfg.get_value("auth", "saved_phone", "")).strip_edges()
		session = str(cfg.get_value("auth", "session", ""))
	if OS.has_feature("web"):
		# localStorage is written at once, while user:// reaches the disk a little later, so it wins
		# (otherwise a player who logs out and closes the page would still be logged in next time).
		var kept := _web_read(SESSION_KEY)
		if kept != "none":
			session = kept
	_restore_session(session)
	if server_url == "":
		server_url = DEFAULT_SERVER_URL
	if player_id == "":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		player_id = "p_%d_%d" % [Time.get_unix_time_from_system(), rng.randi_range(1000, 999999)]
		save_config()

# Things to remember are written twice, to localStorage and to a one-year cookie: some in-app browsers
# throw away one of the two when they close.
func _web_read(key: String) -> String:
	return str(JavaScriptBridge.eval("(function(k){try{var v=localStorage.getItem(k);if(v!==null)return v}catch(e){}try{var m=document.cookie.match('(?:^|; )'+k+'=([^;]*)');if(m)return decodeURIComponent(m[1])}catch(e){}return 'none'})('%s')" % key))

func _web_write(key: String, value: String) -> void:
	JavaScriptBridge.eval("(function(k,v){try{localStorage.setItem(k,v)}catch(e){}try{document.cookie=k+'='+encodeURIComponent(v)+';max-age=31536000;path=/;SameSite=Lax'}catch(e){}try{if(v&&navigator.storage&&navigator.storage.persist)navigator.storage.persist()}catch(e){}})('%s',%s)" % [key, JSON.stringify(value)])

signal look_changed
var just_registered: bool = false
var look: Dictionary = Looks.default_look()
var look_chosen: bool = false # false until this account has been to the changing room

func _look_key() -> String:
	return "snowcruiser_look_" + (user_phone if user_phone != "" else "guest")

# A few words over the radio travel in the player's status line, so the server needs no change.
var _radio_text: String = ""
var _radio_n: int = 0
var _radio_heard: Dictionary = {}

func radio_out(txt: String) -> void:
	_radio_n += 1
	_radio_text = "~%d|%s" % [_radio_n, txt]
	GameState.chat_line.emit(player_name + " (วิทยุ)", txt, false)

# ------------------------------------------------------------------ the shared world, see SharedWorld
signal world_news(from: String, d: Dictionary)
var _heard: Dictionary = {}        # player id -> [clock of their last pose, when it came]

func others_here() -> bool:
	return is_multiplayer and _ws_is_open() and not remote_players.is_empty()

func tell(d: Dictionary) -> void:
	if others_here():
		_ws.send_text(JSON.stringify({"t": "w", "player_id": player_id, "d": d}))

func _note_heard(p: Dictionary) -> void:
	var id := str(p.get("player_id", ""))
	var ts := float(p.get("ts", 0.0))
	if ts > 0.0 and (not _heard.has(id) or _heard[id][0] != ts):
		_heard[id] = [ts, Time.get_ticks_msec()]

## Somebody sitting on this seat of the truck: their player record, or nothing.
func sitting_at(at: Vector3) -> Dictionary:
	for p in remote_players:
		if int(p.get("mode", 0)) == GameState.PlayerMode.ON_FOOT_IN_CRUISER and str(p.get("anim", "")).begins_with("sit") \
			and Vector3(float(p.get("lx", 0.0)), float(p.get("ly", 0.0)), float(p.get("lz", 0.0))).distance_to(at) < 0.6:
			return p
	return {}

func friend_near(at: Vector3) -> String:
	var p := sitting_at(at)
	return "" if p.is_empty() else str(p.get("name", "เพื่อน"))

## Whoever has been in the room longest comes first; the server lists them in that order.
func rank(id: String) -> int:
	for i in range(all_players.size()):
		if str(all_players[i].get("player_id", "")) == id:
			return i
	return 999

## The first player who is really there (a game in a hidden browser tab stands still), out of those `fits` allows.
func lead(fits: Callable = Callable()) -> String:
	for p in all_players:
		var id := str(p.get("player_id", ""))
		if id == player_id:
			if fits.is_null() or fits.call(local_pose):
				return id
		elif _heard.has(id) and Time.get_ticks_msec() - int(_heard[id][1]) < 4000 and (fits.is_null() or fits.call(p)):
			return id
	return ""

# ------------------------------------------------------------------ starting over needs everybody's yes
# Asked and answered through the status text that travels with every player:
# "^ask:<number>:<vehicle>", and back "^ok:<id of who asked>:<number>" or "^no:...".
signal restart_asked(by: String, vehicle: String)
signal restart_settled(text: String)
var vote: String = ""
var _vote_left: float = 0.0
var _vote_n: int = 0
var _vote_for: Dictionary = {}     # the question on this player's screen: {id, n}

func asking() -> bool:
	return vote.begins_with("^ask")

func ask_restart(vehicle: String) -> void:
	if asking():
		return
	_vote_n = randi() % 9000 + 1000
	vote = "^ask:%d:%s" % [_vote_n, vehicle]
	_vote_left = 40.0
	_vote_for.clear()
	if not remote_players.is_empty():
		GameState.notify("ขอเริ่มเกมใหม่แล้ว รอเพื่อนกดตกลงให้ครบทุกคน", "info")
	_count_votes()

func answer_restart(yes: bool) -> void:
	if _vote_for.is_empty():
		return
	vote = "^%s:%s:%d" % ["ok" if yes else "no", str(_vote_for["id"]).left(8), int(_vote_for["n"])]
	_vote_left = 45.0

func _status(p: Dictionary) -> PackedStringArray:
	return str(p.get("status_text", "")).split(":")

func votes() -> Vector2i: # yes so far, out of
	var me := player_id.left(8)
	var yes := 0
	for p in remote_players:
		var s := _status(p)
		if s[0] == "^ask" or (s.size() == 3 and s[0] == "^ok" and s[1] == me and int(s[2]) == _vote_n):
			yes += 1
	return Vector2i(yes + 1, remote_players.size() + 1)

func _settle(text: String) -> void:
	vote = ""
	_vote_for.clear()
	restart_settled.emit(text)
	if text != "":
		GameState.notify(text, "warn")

func _count_votes() -> void:
	if asking():
		var me := player_id.left(8)
		var first := true
		for p in remote_players:
			var s := _status(p)
			if s.size() == 3 and s[0] == "^no" and s[1] == me and int(s[2]) == _vote_n:
				_settle("%s ยังไม่อยากเริ่มใหม่ เล่นต่อกันก่อนนะ" % str(p.get("name", "เพื่อน")))
				return
			if s[0] == "^ask" and str(p.get("player_id", "")) < player_id:
				first = false # both asked: one of the two does it
		var v := votes()
		if v.x >= v.y and first:
			var truck := vote.get_slice(":", 2)
			_settle("")
			send_action("finish") # the server only starts over when the old journey is finished
			send_action("new_expedition", {"vehicle": truck})
		return
	for p in remote_players:
		var s := _status(p)
		if s.size() == 3 and s[0] == "^ask":
			var id := str(p.get("player_id", ""))
			if _vote_for.get("id", "") != id or int(_vote_for.get("n", 0)) != int(s[1]):
				_vote_for = {"id": id, "n": int(s[1])}
				vote = ""
				restart_asked.emit(str(p.get("name", "เพื่อน")), s[2])
			return
	if not _vote_for.is_empty(): # withdrawn, refused by somebody, or too late
		_settle("")

func _hear_radio(p: Dictionary) -> void:
	var t := str(p.get("status_text", ""))
	var id := str(p.get("player_id", ""))
	if t.begins_with("~") and _radio_heard.get(id, "") != t:
		_radio_heard[id] = t
		GameState.chat_line.emit(str(p.get("name", "เพื่อน")) + " (วิทยุ)", t.get_slice("|", 1), false)
		AudioManager.play_sfx("radio_in", -8.0)

func remember(key: String, value: String) -> void:
	if OS.has_feature("web"):
		_web_write("snowcruiser_" + key, value)
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	cfg.set_value("kept", key, value)
	cfg.save(CONFIG_PATH)

func recall(key: String) -> String:
	if OS.has_feature("web"):
		var v := _web_read("snowcruiser_" + key)
		if v != "none":
			return v
	var cfg := ConfigFile.new()
	return str(cfg.get_value("kept", key, "")) if cfg.load(CONFIG_PATH) == OK else ""

func remember_vehicle(k: String) -> void:
	if OS.has_feature("web"):
		_web_write("snowcruiser_vehicle", k)
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	cfg.set_value("vehicle", "kind", k)
	cfg.save(CONFIG_PATH)

func _recall_vehicle() -> void:
	var k := _web_read("snowcruiser_vehicle") if OS.has_feature("web") else ""
	if not Vehicles.LIST.has(k):
		var cfg := ConfigFile.new()
		k = str(cfg.get_value("vehicle", "kind", "")) if cfg.load(CONFIG_PATH) == OK else ""
	GameState.vehicle = Vehicles.clean(k)

func load_look() -> void:
	# Each account keeps its own explorer on this device.
	var raw := ""
	if OS.has_feature("web"):
		raw = _web_read(_look_key())
		if raw.length() != 5:
			raw = ""
	if raw == "":
		var cfg := ConfigFile.new()
		if cfg.load(CONFIG_PATH) == OK:
			raw = str(cfg.get_value("look", _look_key(), ""))
	look_chosen = raw.length() == 5
	set_look(Looks.unpack(raw), false)

func set_look(l: Dictionary, keep: bool = true) -> void:
	look = Looks.clean(l)
	if keep:
		look_chosen = true
		if OS.has_feature("web"):
			_web_write(_look_key(), Looks.pack(look))
		save_config()
		_send_look()
	look_changed.emit()

func _send_look() -> void:
	# Kept with the account too, so the same explorer appears on the player's other devices.
	if not is_logged_in:
		return
	var req := HTTPRequest.new()
	req.timeout = 10.0
	add_child(req)
	req.request_completed.connect(func(_a, _b, _c, _d): req.queue_free())
	if req.request(_clean_url(server_url) + "/api/auth/look", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"phone": user_phone, "look": Looks.pack(look)})) != OK:
		req.queue_free()

func save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH) # keep what other accounts saved here
	cfg.set_value("look", _look_key(), Looks.pack(look) if look_chosen else "")
	cfg.set_value("mp", "server_url", server_url)
	cfg.set_value("mp", "player_name", player_name)
	cfg.set_value("mp", "player_id", player_id)
	cfg.set_value("auth", "saved_phone", saved_phone)
	var session := JSON.stringify(session_user()) if is_logged_in else ""
	cfg.set_value("auth", "session", session)
	cfg.save(CONFIG_PATH)
	if OS.has_feature("web"):
		_web_write(SESSION_KEY, session)

# The remembered login: profile only, never the PIN.
func session_user() -> Dictionary:
	return {"phone": user_phone, "display_name": player_name, "expeditions_won": user_wins, "best_distance": user_best_distance}

func _restore_session(raw: String) -> void:
	if raw == "":
		return
	var u = JSON.parse_string(raw)
	if typeof(u) != TYPE_DICTIONARY or _digits_only(str(u.get("phone", ""))).length() < 9:
		return
	_set_user(u)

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
			_apply_auth_user(parsed.get("user", {}), true)
		else:
			var msg := str(parsed.get("error", "สมัครสมาชิกไม่สำเร็จ (HTTP %d)" % code)) if typeof(parsed) == TYPE_DICTIONARY else ("เชื่อมต่อเซิร์ฟเวอร์ไม่ได้ (HTTP %d)" % code)
			auth_failed.emit(msg)
	)
	var payload := JSON.stringify({"phone": phone, "pin": pin, "display_name": dname})
	var err := req.request(u + "/api/auth/register", ["Content-Type: application/json"], HTTPClient.METHOD_POST, payload)
	if err != OK:
		req.queue_free()
		auth_failed.emit("ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ Cloudflare D1 ได้")

func _apply_auth_user(u_dict: Dictionary, fresh: bool = false) -> void:
	just_registered = fresh
	_set_user(u_dict)
	var kept := str(u_dict.get("look", ""))
	if kept.length() == 5:
		look_chosen = true
		look = Looks.unpack(kept)
		if OS.has_feature("web"):
			_web_write(_look_key(), kept)
		look_changed.emit()
	elif look_chosen:
		_send_look() # made before accounts could keep it
	save_config()
	auth_succeeded.emit(u_dict)

func _set_user(u_dict: Dictionary) -> void:
	is_logged_in = true
	user_phone = str(u_dict.get("phone", ""))
	saved_phone = user_phone
	player_name = str(u_dict.get("display_name", "Explorer"))
	player_id = "u_" + user_phone
	user_wins = int(u_dict.get("expeditions_won", 0))
	user_best_distance = float(u_dict.get("best_distance", 0.0))
	load_look()

func auth_logout() -> void:
	leave_room()
	is_logged_in = false
	user_phone = ""
	save_config()
	auth_logged_out.emit()

func save_user_progress(dist: float, won: bool) -> void:
	if not is_logged_in or user_phone == "":
		return
	user_best_distance = maxf(user_best_distance, dist)
	user_wins += 1 if won else 0
	save_config()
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

func is_vehicle_owner() -> bool:
	# True for the one client that simulates the vehicle (driver, or a stand-in while the seat is empty).
	if not is_multiplayer:
		return true
	if vehicle_owner_id != "":
		return vehicle_owner_id == player_id
	return driver_id == player_id or (driver_id == "" and is_host)

func record_drain(key: String, amount: float) -> void:
	if is_multiplayer and amount > 0.0:
		_drained[key] += amount

func claim_driver_seat() -> void:
	# Take the wheel at once; the server confirms or refuses through driver_claim_result.
	mark_local_override("driver", 3000)
	driver_id = player_id
	driver_name = player_name
	vehicle_owner_id = player_id
	send_action("claim_driver")

func _reset_live_session() -> void:
	_close_ws()
	_ws_failures = 0
	_pending_actions = 0
	_sync_timer = 0.0
	_sync_busy = false
	vehicle_owner_id = ""
	for k in _drained:
		_drained[k] = 0.0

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

## Everybody shares one room: walk in, whether or not somebody is there already.
var entering: bool = false
var epoch: float = 0.0          # changes when the team starts a new expedition

func enter_room() -> void:
	if entering:
		return
	entering = true
	player_name = player_name.strip_edges()
	if player_name == "":
		player_name = "Explorer"
	var req := HTTPRequest.new()
	req.timeout = 12.0
	add_child(req)
	req.request_completed.connect(func(_res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		entering = false
		var parsed = JSON.parse_string(body.get_string_from_utf8()) if code > 0 else null
		if code == 200 and typeof(parsed) == TYPE_DICTIONARY and bool(parsed.get("ok", false)):
			var back := is_multiplayer # only reconnecting: stay where we are
			is_multiplayer = true
			room_code = str(parsed.get("code", "ALPHA"))
			is_host = str(parsed.get("room", {}).get("host_id", "")) == player_id
			_reset_live_session()
			var same := back and epoch == float(parsed.get("room", {}).get("epoch", 0.0))
			epoch = float(parsed.get("room", {}).get("epoch", 0.0))
			if not same:
				last_event_id = 0
			_apply_snapshot(parsed)
			if not same:
				room_joined.emit(room_code, bool(parsed.get("created", false)))
		elif is_multiplayer:
			_enter_again_in = 5.0
		elif code == 404:
			room_error.emit("เซิร์ฟเวอร์ยังเป็นรุ่นเก่า ให้เจ้าของเกมเปิดไฟล์ update_server.bat หนึ่งครั้ง")
		else:
			room_error.emit("เข้าห้องไม่ได้ ตรวจอินเทอร์เน็ตแล้วลองใหม่ (%d)" % code))
	var err := req.request(_clean_url(server_url) + "/api/rooms/enter", ["Content-Type: application/json"], HTTPClient.METHOD_POST,
		JSON.stringify({"player_id": player_id, "name": player_name, "vehicle": GameState.vehicle}))
	if err != OK:
		req.queue_free()
		entering = false
		room_error.emit("ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ได้")

var _enter_again_in: float = -1.0
var _ws_again_in: float = 0.0
var _syncs: int = 0

func leave_room() -> void:
	if is_multiplayer:
		send_action("leave")
	_reset_live_session()
	_enter_again_in = -1.0
	epoch = 0.0
	vote = ""
	_vote_for.clear()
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
	_radio_text = ""
	_radio_heard.clear()
	_heard.clear()
	room_left.emit()

func mark_local_override(key: String, duration_ms: int = 850) -> void:
	_local_override_until_ms[key] = Time.get_ticks_msec() + duration_ms

func has_local_override(key: String) -> bool:
	return Time.get_ticks_msec() < int(_local_override_until_ms.get(key, 0))

func send_action(action_name: String, payload: Dictionary = {}) -> void:
	if not is_multiplayer or room_code == "":
		return
	var item := {"action": action_name, "payload": payload}
	if _ws_is_open():
		_ws_send_action(item)
	else:
		_action_queue.append(item)
		if _ws == null:
			_pump_action_queue()

func _action_body(item: Dictionary) -> Dictionary:
	return {
		"player_id": player_id,
		"name": player_name,
		"action": item["action"],
		"payload": item["payload"],
		"last_event_id": last_event_id
	}

func _pump_action_queue() -> void:
	if _action_busy or _action_queue.is_empty() or not is_multiplayer:
		return
	var item: Dictionary = _action_queue.pop_front()
	_action_busy = true
	var err := _action_http.request(
		"%s/api/rooms/%s/action" % [server_url, room_code],
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		JSON.stringify(_action_body(item))
	)
	if err != OK:
		_action_busy = false

func _on_action_completed(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_action_busy = false
	if code == 200 and is_multiplayer:
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY and bool(parsed.get("ok", false)):
			_apply_action_reply(parsed, _action_queue.is_empty())
	_pump_action_queue()

func _apply_action_reply(parsed: Dictionary, is_last: bool) -> void:
	var accepted := bool(parsed.get("accepted", true))
	var notice := str(parsed.get("notice", ""))
	if is_last:
		# Nothing else on the way, so this snapshot already contains every local change.
		_local_override_until_ms.clear()
	_apply_snapshot(parsed)
	if not accepted and notice != "":
		GameState.notify(notice, "warn")
	if str(parsed.get("room", {}).get("driver_id", "")) == player_id or not accepted:
		driver_claim_result.emit(accepted, notice)

# ---------------------------------------------------------------- WebSocket
func _ws_is_open() -> bool:
	return _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN

func _open_ws() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 262144
	_ws_timer = 0.0
	var url := "%s/api/rooms/%s/ws" % [server_url.replace("https://", "wss://").replace("http://", "ws://"), room_code]
	if _ws.connect_to_url(url) != OK:
		_ws_failed()

func _close_ws() -> void:
	if _ws != null:
		if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.close()
			_ws_closing = _ws
		_ws = null

func _ws_failed() -> void:
	_ws = null
	_ws_failures += 1
	_sync_busy = false
	_pending_actions = 0
	_sync_timer = 1.0
	if _ws_failures >= WS_MAX_FAILURES:
		_pump_action_queue()

func _ws_send_action(item: Dictionary) -> void:
	var body := _action_body(item)
	body["t"] = "action"
	if _ws.send_text(JSON.stringify(body)) == OK:
		_pending_actions += 1

func _poll_ws(delta: float) -> void:
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_ws_timer += delta
			if _ws_timer > WS_CONNECT_TIMEOUT:
				_ws_failed()
		WebSocketPeer.STATE_OPEN:
			while not _action_queue.is_empty():
				_ws_send_action(_action_queue.pop_front())
			while _ws != null and _ws.get_available_packet_count() > 0:
				_ws_timer = 0.0
				_ws_failures = 0
				_on_ws_message(_ws.get_packet().get_string_from_utf8())
			if _sync_busy:
				_ws_timer += delta
				if _ws_timer > WS_REPLY_TIMEOUT:
					_ws_failed()
		WebSocketPeer.STATE_CLOSING:
			_ws_timer += delta
			if _ws_timer > 2.0:
				_ws_failed()
		WebSocketPeer.STATE_CLOSED:
			_ws_failed()

func _on_ws_message(raw: String) -> void:
	var msg = JSON.parse_string(raw)
	if typeof(msg) != TYPE_DICTIONARY:
		return
	if msg.get("t") == "w":
		if typeof(msg.get("d")) == TYPE_DICTIONARY:
			world_news.emit(str(msg.get("from", "")), msg["d"])
		return
	if msg.get("t") == "p":
		_friend_moved(msg)
		return
	if msg.get("t") == "state":
		if _pending_actions == 0:
			_apply_snapshot(msg)
		return
	if msg.get("t") == "sync":
		_sync_busy = false
	else:
		_pending_actions = maxi(0, _pending_actions - 1)
	if not bool(msg.get("ok", false)):
		if "not found" in str(msg.get("error", "")).to_lower(): # the room was cleared while we were away
			enter_room()
		return
	if msg.get("lite"):
		return
	if msg.get("t") == "sync":
		_apply_snapshot(msg)
	else:
		_apply_action_reply(msg, _pending_actions == 0 and _action_queue.is_empty())

func _friend_moved(msg: Dictionary) -> void:
	var p: Dictionary = msg.get("p", {})
	var id := str(p.get("player_id", ""))
	if id == "" or id == player_id:
		return
	var known := false
	for i in range(remote_players.size()):
		if str(remote_players[i].get("player_id", "")) == id:
			remote_players[i] = p
			known = true
	for i in range(all_players.size()):
		if typeof(all_players[i]) == TYPE_DICTIONARY and str(all_players[i].get("player_id", "")) == id:
			all_players[i] = p
	if not known:
		remote_players.append(p)
		all_players.append(p)
	_hear_radio(p)
	_note_heard(p)
	player_moved.emit(p)
	if msg.has("v") and not is_vehicle_owner():
		for k in ["vx", "vy", "vz", "heading", "speed", "pitch", "roll", "vts"]:
			latest_room[k] = msg["v"].get(k, latest_room.get(k, 0.0))
		vehicle_moved.emit(msg["v"])

func _process(delta: float) -> void:
	if is_multiplayer:
		if vote != "":
			_vote_left -= delta
			if _vote_left <= 0.0:
				if asking():
					_settle("เพื่อนยังตอบไม่ครบ ลองขอเริ่มใหม่อีกครั้ง")
				else:
					vote = ""
		_count_votes()
	if _enter_again_in > 0.0:
		_enter_again_in -= delta
		if _enter_again_in <= 0.0:
			enter_room()
	if _ws == null and _ws_failures >= WS_MAX_FAILURES: # on plain requests: try the live line again now and then
		_ws_again_in -= delta
		if _ws_again_in <= 0.0:
			_ws_again_in = 25.0
			_ws_failures = WS_MAX_FAILURES - 1
	if _ws_closing != null:
		_ws_closing.poll()
		if _ws_closing.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			_ws_closing = null
	if not is_multiplayer or room_code == "":
		return
	if _ws != null:
		_poll_ws(delta)
	if GameState.phase != GameState.Phase.PLAYING:
		return
	_sync_timer -= delta
	if _sync_timer > 0.0 or _sync_busy:
		return
	if _ws == null and _ws_failures < WS_MAX_FAILURES:
		_open_ws()
		return
	if _ws_is_open():
		_sync_timer = SYNC_INTERVAL if all_players.size() > 1 else SYNC_INTERVAL_SOLO
		_do_sync()
	elif _ws == null:
		_sync_timer = SYNC_INTERVAL_HTTP if all_players.size() > 1 else SYNC_INTERVAL_SOLO
		_do_sync()

func _do_sync() -> void:
	_sync_busy = true
	local_pose["is_sleeping"] = is_local_sleeping
	# The look travels with the animation name, so friends see it without any change on the server.
	local_pose["anim"] = str(local_pose.get("anim", "idle")).get_slice("|", 0) + "|" + Looks.pack(look) + ("|%d" % GameState.armor if GameState.armor != 0 or held != "" else "") + ("|" + held if held != "" else "")
	if vote != "":
		local_pose["status_text"] = vote
	elif _radio_text != "":
		local_pose["status_text"] = _radio_text
	var body_dict: Dictionary = {
		"player_id": player_id,
		"name": player_name,
		"last_event_id": last_event_id,
		"player": local_pose,
		"drain": _drained
	}
	local_pose["ts"] = Time.get_ticks_msec()
	if is_vehicle_owner():
		local_vehicle["ts"] = Time.get_ticks_msec()
		body_dict["vehicle"] = local_vehicle
	_syncs += 1
	if all_players.size() > 1 and _syncs % FULL_EVERY != 0 and _ws_is_open():
		body_dict["lite"] = 1

	if _ws_is_open():
		body_dict["t"] = "sync"
		_ws_timer = 0.0
		if _ws.send_text(JSON.stringify(body_dict)) != OK:
			_sync_busy = false
		return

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
	if is_multiplayer and code == 404:
		enter_room()
	if not is_multiplayer or code != 200:
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) == TYPE_DICTIONARY and bool(parsed.get("ok", false)):
		_apply_snapshot(parsed)

func _restart_shared() -> void:
	vote = ""
	_vote_for.clear()
	restart_settled.emit("")
	for k in _drained:
		_drained[k] = 0.0
	room_joined.emit(room_code, true)

func apply_latest() -> void:
	# start_new_expedition() has just filled in a fresh expedition: put the shared one back.
	_local_override_until_ms.clear()
	_apply_snapshot({"room": latest_room.duplicate(), "players": all_players.duplicate(), "drain_ack": {}})

func _apply_vehicle_condition(r: Dictionary, ack: Variant) -> void:
	var fields := {
		"fuel": "fuel", "hull": "hull_integrity", "engine": "engine_integrity", "tires": "tire_integrity"
	}
	for k in fields:
		if not r.has(k):
			continue
		var value := float(r[k])
		if typeof(ack) == TYPE_DICTIONARY:
			# Subtract what has been used since the total the server last counted.
			value = maxf(0.0, value - maxf(0.0, _drained[k] - float(ack.get(k, 0.0))))
		elif is_vehicle_owner():
			# Server older than "drain": it only knows final values, so keep the previous rule.
			value = maxf(float(GameState.get(fields[k])), value)
		GameState.set(fields[k], value)

func _apply_snapshot(snap: Dictionary) -> void:
	var r = snap.get("room", {})
	if typeof(r) == TYPE_DICTIONARY and not r.is_empty():
		latest_room = r
		is_host = str(r.get("host_id", "")) == player_id
		if epoch != 0.0 and float(r.get("epoch", epoch)) != epoch: # somebody started over: everyone goes back to the beginning
			epoch = float(r["epoch"])
			_restart_shared.call_deferred()
		if not has_local_override("driver"):
			driver_id = str(r.get("driver_id", ""))
			driver_name = str(r.get("driver_name", ""))
			vehicle_owner_id = str(r.get("vehicle_owner", ""))

		if not is_vehicle_owner():
			GameState.weather = int(r.get("weather", GameState.weather))
			GameState.storm_intensity = float(r.get("storm_intensity", GameState.storm_intensity))
			GameState.aurora_intensity = float(r.get("aurora_intensity", GameState.aurora_intensity))
			if r.has("time_of_day"):
				GameState.time_of_day = float(r.get("time_of_day", GameState.time_of_day))

		if not has_local_override("supplies"):
			_apply_vehicle_condition(r, snap.get("drain_ack"))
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
				_hear_radio(p)
				_note_heard(p)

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
