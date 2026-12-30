extends Node

enum Phase { TITLE, PLAYING, GAME_OVER, VICTORY }
enum PlayerMode { ON_FOOT_OUTSIDE, ON_FOOT_IN_CRUISER, DRIVING }
enum CameraView { FIRST_PERSON, THIRD_PERSON }
enum Weather { CLEAR, SNOWING, BLIZZARD, AURORA }

signal phase_changed(new_phase: int)
signal player_mode_changed(new_mode: int)
signal camera_view_changed(new_view: int)
signal notification_added(text: String, kind: String)
signal avalanche_warning(active: bool)
signal interact_prompt_changed(visible: bool, prompt_text: String, sub_text: String)
signal interior_action_performed(action_id: String)
signal sleep_transition_started(hours: float)
signal touch_interact_pressed
signal touch_flare_pressed
signal touch_lights_pressed
signal mobile_controls_toggled(enabled: bool)
signal request_restart
signal exit_requested                 # back to the title screen
signal request_sleep_skip(hours: float)
signal desk_lost()                      # somebody else had the chair first
signal control_requested()
signal panel_requested(title: String, text: String, options: Array) # options: [label, Callable, enabled]
signal chat_line(speaker: String, text: String, female: bool)
signal player_hurt(amount: float)
signal shot_fired(at: Vector3)
signal player_down(reason: String)       # shared game: out for a few seconds, then respawn_now
signal respawn_now
signal woke_up(words: String)
signal music_changed(on: bool)
signal armor_changed()                 # a suit was put on, taken off or hung back
signal touch_armor_pressed
signal vehicle_chosen(kind: String)
signal touch_door_pressed
signal touch_team_pressed
signal touch_drop_pressed
signal touch_menu_pressed
signal touch_missions_pressed
signal touch_reload_pressed
signal touch_weapon_pressed

const DESTINATION_Z: float = -2400.0
const MAX_CARGO_KG: float = 2500.0
const MAX_FUEL_TANK: float = 200.0

var phase: int = Phase.TITLE
var down_for: float = 0.0               # seconds until a fallen player in a shared game wakes up again
var danger: float = 0.0                 # 0..1: something is hunting nearby (drives the music)
var music_on: bool = true
var vehicle: String = "polar"            # see Vehicles.LIST
var player_mode: int = PlayerMode.ON_FOOT_OUTSIDE
var camera_view: int = CameraView.THIRD_PERSON
var game_over_reason: String = ""

# Prevent same-frame E-key double-toggle between entering & exiting driver's seat!
var mode_switch_lock_until_ms: int = 0

# Vehicle Cargo & Supplies
var fuel: float = 95.0
var reserve_fuel: float = 25.0
var food: int = 4
var spare_parts: int = 3
var spare_tires: int = 1
var medkits: int = 1
var flares: int = 2

# Weapons. The player carries a long gun, a pistol and a knife; the rest hang in the cruiser's gun locker.
var loadout: Array[Dictionary] = []      # {id, mag}
var weapon_slot: int = -1                # -1 = holstered
var ammo_carried: Dictionary = {}
var locker_weapons: Array[Dictionary] = []
var locker_ammo: Dictionary = {}
var armory: Dictionary = {}             # what is left on the racks at the research centre
var fire_held: bool = false              # touch fire button
var is_aiming: bool = false
var aim_held: bool = false               # touch: looking through the sights
var aim_amount: float = 0.0
var through_scope: bool = false
var sights_on_target: bool = false
var look_speed: float = 1.0              # camera speed chosen in the menu
var objective: String = ""               # one line about the mission being followed
var armor: int = 0                     # the player's armour suit: 0 on the rack, 1 worn, 2 folded on the back
var armor_power: float = 100.0        # battery of that suit, percent
var rack_power: Array = [100.0, 100.0, 100.0] # batteries of the suits hanging in the truck
var armor_others: int = 0              # suits worn by companions and other players
var creatures_killed: int = 0
var crew_lost: int = 0
var npc_driving: bool = false
var in_hq: bool = false                  # warm and safe
var in_cave: String = ""                # which of the caves, well away from the daylight
var webbed: float = 0.0                 # seconds until the threads let go
var in_ruin: bool = false                # out of the wind, but cold and dark
signal gun_wanted()                      # the driver reaches for the gun on the roof
signal picture_changed()
var picture: String = "auto"             # auto, sharp or fast: see QualityGovernor
var steps_on: bool = true              # footsteps can be turned off in the menu
var riding: bool = false               # sitting beside the driver
var at_desk: bool = false              # sitting in the control room
var gunning: bool = false              # looking through the sights of the gun on the roof
var rounds: Dictionary = {}            # ammunition for that gun: {"mg", "shell"}
var ui_modal: bool = false               # a dialogue or menu is open
var hurt_by: String = ""
var _hurt_recent: float = 0.0

# Carried item in hands
const MAX_CARRY := 3
var carried: Array[Dictionary] = []  # what the player holds, up to MAX_CARRY of {type, label, amount}
var carrying_type: String:           # the one picked up last; "" with empty hands
	get: return "" if carried.is_empty() else str(carried[-1]["type"])
var carrying_label: String:          # everything held, for the screen
	get: return _carry_summary()

# Vehicle Integrity (0..100)
var hull_integrity: float = 100.0
var engine_integrity: float = 100.0
var tire_integrity: float = 100.0

# Crew Survival (0..100)
var crew_health: float = 100.0
var crew_warmth: float = 96.0
var crew_hunger: float = 95.0
var crew_stamina: float = 100.0 # Energy / Fatigue!

# Low-stat warning throttle timers
var _warn_stamina_cd: float = 0.0
var _warn_hunger_cd: float = 0.0
var _warn_warmth_cd: float = 0.0

# Vehicle controls state
var heater_level: int = 1 # 0=OFF, 1=LOW, 2=MED, 3=HIGH
var headlights_on: bool = true
var low_gear: bool = false
var cruiser_door_open: bool = false
var warehouse_door_open: bool = false
var current_speed_kmh: float = 0.0
var vehicle_pos: Vector3 = Vector3.ZERO
var vehicle_heading_rad: float = 0.0
var vehicle_heading_deg: float = 0.0
var player_world_pos: Vector3 = Vector3.ZERO
var is_in_warehouse: bool = false
var is_in_abandoned_station: bool = false
var current_room_name: String = "ลานศูนย์วิจัย Alpha"

# Mobile / Touch Controls State (multi-touch joystick + drag look + buttons)
var mobile_controls_enabled: bool = false
var touch_move: Vector2 = Vector2.ZERO
var touch_look_delta: Vector2 = Vector2.ZERO
var touch_sprint_or_low_gear: bool = false
var touch_brake: bool = false
var current_interact_visible: bool = false
var current_interact_text: String = ""

# True on web builds. Desktop runs can preview the same settings with: godot --path . -- --web-profile
var is_web: bool = OS.has_feature("web") or "--web-profile" in OS.get_cmdline_user_args()
var is_mobile: bool = OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile") or "--mobile-profile" in OS.get_cmdline_user_args()

# Set by web/shell.html after the browser ran out of graphics memory: 1 or 2 = draw less from the start.
var lite: int = 0

func _ready() -> void:
	# Auto-enable touch controls on phones, tablets, or touchscreens!
	# iPads report themselves as a Mac, so ask for touch points.
	if OS.has_feature("web") and bool(JavaScriptBridge.eval("/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1")):
		is_mobile = true
	if OS.has_feature("web"):
		lite = int(JavaScriptBridge.eval("window.snowLite|0"))
	if is_mobile:
		# The first pictures are drawn while everything is being uploaded: the worst moment for a tablet to
		# also hold a full size multisampled view. QualityGovernor sets the real values once the menu is up.
		get_viewport().scaling_3d_scale = 0.5
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	mobile_controls_enabled = (
		is_mobile or
		DisplayServer.is_touchscreen_available() or
		OS.has_feature("mobile") or
		OS.has_feature("web_android") or
		OS.has_feature("web_ios")
	)

func choose_vehicle(k: String, keep: bool = true) -> void:
	# `keep` is false when joining a friend whose team is using the other truck.
	vehicle = Vehicles.clean(k)
	if keep:
		NetworkManager.remember_vehicle(vehicle)
	vehicle_chosen.emit(vehicle)

func set_music(on: bool) -> void:
	music_on = on
	NetworkManager.remember("music", "1" if on else "0")
	music_changed.emit(on)

func set_look_speed(v: float) -> void:
	look_speed = v
	if is_web:
		JavaScriptBridge.eval("try{localStorage.setItem('snowcruiser_look_speed','%.2f')}catch(e){}" % v)

func consume_touch_look() -> Vector2:
	var d := touch_look_delta
	touch_look_delta = Vector2.ZERO
	return d

func set_mobile_controls(enabled: bool) -> void:
	mobile_controls_enabled = enabled
	touch_move = Vector2.ZERO
	touch_look_delta = Vector2.ZERO
	touch_sprint_or_low_gear = false
	touch_brake = false
	mobile_controls_toggled.emit(enabled)

# Environment & Weather
var weather: int = Weather.CLEAR
var storm_intensity: float = 0.0
var aurora_intensity: float = 0.65
var outside_temp: float = -20.0
var cabin_temp: float = 18.0
var time_of_day: float = 9.5

# Radar live tracking references (populated by AntarcticWorld)
var radar_stations: Array[Dictionary] = []    # {pos: Vector3, name: String, looted: bool}
var radar_crevasses: Array[Dictionary] = []   # {z: float, bridge_x: float}
var radar_lakes: Array[Dictionary] = []       # {x: float, z: float, rx: float, rz: float, name: String}
var radar_boulders: Array[Vector3] = []       # Active avalanche boulder world positions

# Expedition Progress & Stats
var distance_traveled: float = 0.0
var distance_remaining: float = 2400.0
var expedition_elapsed_sec: float = 0.0
var storms_survived: int = 0
var avalanches_dodged: int = 0
var caches_scavenged: int = 0
var repairs_made: int = 0
var active_avalanche: bool = false

func get_current_weight_kg() -> float:
	return (
		(fuel + reserve_fuel) * 3.5 +
		food * 22.0 +
		spare_parts * 30.0 +
		spare_tires * 190.0 +
		medkits * 25.0 +
		flares * 15.0 +
		locker_weapons.size() * 5.0
	)

func get_weight_ratio() -> float:
	return clampf(get_current_weight_kg() / MAX_CARGO_KG, 0.25, 1.25)

func set_phase(new_phase: int) -> void:
	if phase == new_phase:
		return
	phase = new_phase
	phase_changed.emit(phase)

func can_switch_mode() -> bool:
	return Time.get_ticks_msec() >= mode_switch_lock_until_ms

func set_picture(p: String) -> void:
	if p in ["auto", "sharp", "fast"]:
		picture = p
		NetworkManager.remember("picture", p)
		picture_changed.emit()

func set_steps(on: bool) -> void:
	steps_on = on
	NetworkManager.remember("steps", "1" if on else "0")

func set_player_mode(new_mode: int) -> void:
	if player_mode == new_mode:
		return
	mode_switch_lock_until_ms = Time.get_ticks_msec() + 380
	player_mode = new_mode
	player_mode_changed.emit(player_mode)

func toggle_camera_view() -> void:
	camera_view = CameraView.FIRST_PERSON if camera_view == CameraView.THIRD_PERSON else CameraView.THIRD_PERSON
	camera_view_changed.emit(camera_view)
	AudioManager.play_sfx("click")
	var label := "มุมมองบุคคลที่ 1 (First-Person)" if camera_view == CameraView.FIRST_PERSON else "มุมมองบุคคลที่ 3 (Third-Person)"
	notify("เปลี่ยนมุมกล้อง: " + label, "info")

func start_new_expedition() -> void:
	fuel = 100.0
	reserve_fuel = 25.0
	food = 4
	spare_parts = 3
	spare_tires = 1
	medkits = 1
	flares = 2
	carried.clear()
	down_for = 0.0
	danger = 0.0
	npc_driving = false
	ui_modal = false

	hull_integrity = 100.0
	engine_integrity = 100.0
	tire_integrity = 100.0

	crew_health = 100.0
	crew_warmth = 96.0
	crew_hunger = 95.0
	crew_stamina = 100.0
	_warn_stamina_cd = 0.0
	_warn_hunger_cd = 0.0
	_warn_warmth_cd = 0.0

	loadout.clear()
	loadout.append({"id": "knife", "mag": 1}) # always on the belt
	weapon_slot = -1
	ammo_carried = {"9mm": 0, "12g": 0, "308": 0, "556": 0, "762": 0, "50": 0, "40mm": 0}
	locker_weapons.clear()
	locker_ammo = {"9mm": 24, "12g": 0, "308": 0, "556": 0, "762": 0, "50": 0, "40mm": 0}
	locker_weapons.append({"id": "pistol", "mag": 12})
	armory = {"pistol": 3, "shotgun": 2, "rifle": 2, "carbine": 2, "hmg": 1, "fifty": 1, "launcher": 1}
	armor = 0
	riding = false
	at_desk = false
	gunning = false
	rounds = {"mg": 150, "shell": 6}
	armor_others = 0
	armor_power = 100.0
	rack_power = [100.0, 100.0, 100.0]
	armor_changed.emit()
	fire_held = false
	is_aiming = false
	aim_held = false
	creatures_killed = 0
	crew_lost = 0
	in_hq = false
	in_ruin = false
	in_cave = ""
	webbed = 0.0
	hurt_by = ""
	_hurt_recent = 0.0

	heater_level = 1
	headlights_on = true
	low_gear = false
	cruiser_door_open = false
	warehouse_door_open = false
	is_in_warehouse = false
	is_in_abandoned_station = false
	current_speed_kmh = 0.0
	cabin_temp = 18.0
	outside_temp = -18.0
	time_of_day = 8.5
	weather = Weather.CLEAR
	storm_intensity = 0.0
	aurora_intensity = 0.0

	distance_traveled = 0.0
	distance_remaining = absf(DESTINATION_Z)
	expedition_elapsed_sec = 0.0
	storms_survived = 0
	avalanches_dodged = 0
	caches_scavenged = 0
	repairs_made = 0
	active_avalanche = false
	game_over_reason = ""
	current_room_name = "ลานศูนย์วิจัย Alpha"

	mode_switch_lock_until_ms = 0
	set_player_mode(PlayerMode.ON_FOOT_OUTSIDE)
	set_phase(Phase.PLAYING)
	notify("อรุณสวัสดิ์! เดินลงไปชั้น 1 ชวนเพื่อนร่วมทีม หยิบอาวุธ แล้วขนเสบียงขึ้นรถไป Station Omega", "info")

func suits_free() -> int:
	return maxi(0, Armor.COUNT - armor_others - (1 if armor != 0 else 0))

func set_armor(state: int) -> void:
	if armor != state:
		if armor == 0:
			armor_power = take_suit()
			_armor_told = 0 if armor_power > 25.0 else 1
		elif state == 0:
			hang_suit(armor_power)
		armor = state
		armor_changed.emit()

## Worn, and with power left: only then does it do anything.
func suit_live() -> bool:
	return armor == 1 and armor_power > 0.0

## The best charged one comes off the rack.
func take_suit(tell: bool = true) -> float:
	if tell:
		NetworkManager.tell({"e": "suit"})
	if rack_power.is_empty():
		return 60.0
	var best: float = rack_power.max()
	rack_power.erase(best)
	return best

func hang_suit(power: float, tell: bool = true) -> void:
	if tell:
		NetworkManager.tell({"e": "suit", "p": snappedf(power, 0.1)})
	if rack_power.size() < Armor.COUNT:
		rack_power.append(power)

func rack_text() -> String:
	var l := rack_power.map(func(v): return "%d%%" % int(v))
	return "ชาร์จ " + " ".join(l) if not l.is_empty() else "ไม่มีชุดแขวนอยู่"

var _armor_told: int = 0
var _rack_wrong: float = 0.0

func _suits(delta: float, outdoors: bool) -> void:
	for i in range(rack_power.size()):
		if rack_power[i] < 100.0:
			rack_power[i] = minf(100.0, rack_power[i] + Armor.CHARGE * delta)
	# Players who come and go may leave the count wrong for a moment; put it right if it stays so.
	_rack_wrong = _rack_wrong + delta if rack_power.size() != suits_free() else 0.0
	if _rack_wrong > 4.0:
		if rack_power.size() > suits_free():
			rack_power.erase(rack_power.min())
		else:
			rack_power.append(50.0)
	if armor == 1 and armor_power > 0.0:
		use_suit((Armor.USE_OUT if outdoors else Armor.USE_IN) * delta)

func use_suit(amount: float) -> void:
	armor_power = maxf(0.0, armor_power - amount)
	if armor_power <= 0.0 and _armor_told < 2:
		_armor_told = 2
		AudioManager.play_sfx("armor_off", -4.0)
		notify("แบตชุดเกราะหมด! ตอนนี้เหมือนไม่ได้ใส่ กลับไปถอดแขวนที่ราวในรถเพื่อชาร์จ", "danger")
	elif armor_power < 25.0 and _armor_told < 1:
		_armor_told = 1
		notify("แบตชุดเกราะเหลือ 25% ใกล้ต้องกลับไปชาร์จที่ราวในรถ", "warn")

func notify(text: String, kind: String = "info") -> void:
	notification_added.emit(text, kind)

func trigger_game_over(reason: String) -> void:
	if phase == Phase.GAME_OVER or phase == Phase.VICTORY:
		return
	if NetworkManager.is_multiplayer:
		_fall(reason)
		return
	game_over_reason = reason
	NetworkManager.save_user_progress(distance_traveled, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_phase(Phase.GAME_OVER)

func _fall(reason: String) -> void:
	# The others play on, so nobody is sent back to the menu.
	if down_for > 0.0:
		return
	crew_health = maxf(crew_health, 1.0)
	if crew_health > 5.0: # not us: the hull has given way
		if _warn_warmth_cd <= 0.0:
			_warn_warmth_cd = 20.0
			notify("ตัวถังรถพังหนัก รถวิ่งได้ช้ามาก รีบใช้อะไหล่ซ่อม", "danger")
		return
	down_for = 5.0
	if player_mode == PlayerMode.DRIVING:
		NetworkManager.send_action("release_driver")
		set_player_mode(PlayerMode.ON_FOOT_IN_CRUISER)
	player_down.emit(reason)

func trigger_victory() -> void:
	if phase == Phase.VICTORY:
		return
	if NetworkManager.is_multiplayer:
		NetworkManager.send_action("finish")
	AudioManager.play_sfx("victory")
	NetworkManager.save_user_progress(distance_traveled, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_phase(Phase.VICTORY)

func _carry_summary() -> String:
	var count := {}
	for c in carried:
		var what: String = str(c["label"]).get_slice(" (", 0)
		count[what] = int(count.get(what, 0)) + 1
	var bits: Array[String] = []
	for k in count:
		bits.append(str(k) + (" x%d" % count[k] if count[k] > 1 else ""))
	return ", ".join(bits)

func hands_full() -> bool:
	return carried.size() >= MAX_CARRY

func pickup_supply(item_type: String, label: String, amount: float) -> bool:
	if hands_full():
		notify("ถือครบ %d ชิ้นแล้ว นำไปวางที่ห้องเก็บเสบียงในรถก่อน" % MAX_CARRY, "warn")
		return false
	carried.append({"type": item_type, "label": label, "amount": amount})
	AudioManager.play_sfx("scavenge")
	var more := "หยิบเพิ่มได้อีก %d ชิ้น" % (MAX_CARRY - carried.size()) if not hands_full() else "ครบแล้ว นำไปวางที่ 'ห้องเก็บเสบียง' ในรถ"
	notify("หยิบ %s แล้ว (%d/%d) %s" % [label, carried.size(), MAX_CARRY, more], "good")
	return true

func store_supply(type: String, amount: float) -> bool:
	# Puts something into the cruiser's hold. Also used by the crew.
	var per_kg := {"fuel": 3.5, "food": 22.0, "parts": 30.0, "tire": 190.0, "medkit": 25.0, "flare": 15.0, "weapon": 5.0, "ammo": 0.0, "cannon": 0.0}
	var kind := type.get_slice(":", 0)
	var id := type.get_slice(":", 1)
	if get_current_weight_kg() + amount * float(per_kg[kind]) > MAX_CARGO_KG:
		notify("รถบรรทุกหนักเกินพิกัด 2,500 กก. แล้ว!", "warn")
		return false
	match kind:
		"fuel":
			var to_main := minf(MAX_FUEL_TANK - fuel, amount)
			fuel += to_main
			reserve_fuel += maxf(0.0, amount - to_main)
		"food": food += int(amount)
		"parts": spare_parts += int(amount)
		"medkit": medkits += int(amount)
		"flare": flares += int(amount)
		"weapon": locker_weapons.append({"id": id, "mag": int(Weapons.DEF[id]["mag"])})
		"cannon": add_rounds(id, int(amount))
		"ammo": locker_ammo[id] = int(locker_ammo.get(id, 0)) + int(amount)
		"tire":
			if spare_tires >= 2:
				notify("ช่องเก็บยางอะไหล่ท้ายรถเต็มแล้ว (สูงสุด 2 เส้น)", "warn")
				return false
			spare_tires += 1
	AudioManager.play_sfx("scavenge")
	return true

## Companions eat, bandage and mend from the shared stores too.
func use_stock(d: Dictionary) -> void:
	food = maxi(0, food - int(d.get("food", 0)))
	medkits = maxi(0, medkits - int(d.get("medkits", 0)))
	spare_parts = maxi(0, spare_parts - int(d.get("spare_parts", 0)))
	hull_integrity = minf(100.0, hull_integrity + float(d.get("hull", 0.0)))
	engine_integrity = minf(100.0, engine_integrity + float(d.get("engine", 0.0)))
	tire_integrity = minf(100.0, tire_integrity + float(d.get("tires", 0.0)))
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("supplies")
		NetworkManager.send_action("use_stock", d)

## Tells the others what has just been stored: [{type, amount}].
func share_supplies(stored: Array, label: String) -> void:
	if not NetworkManager.is_multiplayer or stored.is_empty():
		return
	NetworkManager.mark_local_override("supplies")
	var pl: Dictionary = {"label": label}
	var key := {"fuel": "fuel", "food": "food", "parts": "parts", "tire": "tires", "medkit": "medkits", "flare": "flares"}
	for c in stored:
		if key.has(c["type"]):
			var k: String = key[c["type"]]
			pl[k] = pl.get(k, 0) + (float(c["amount"]) if k == "fuel" else int(c["amount"]))
	NetworkManager.send_action("add_supplies", pl)

## Rounds for the gun on the roof, for everybody aboard.
func add_rounds(k: String, n: int) -> void:
	rounds[k] = int(rounds.get(k, 0)) + n
	NetworkManager.tell({"e": "rounds", k: n})

func deposit_carried_supply() -> bool:
	# Everything in hand goes into the hold; what does not fit stays in the hands.
	var stored: Array[Dictionary] = []
	var kept: Array[Dictionary] = []
	for c in carried:
		if store_supply(c["type"], c["amount"]):
			stored.append(c)
		else:
			kept.append(c)
	if stored.is_empty():
		return false
	carried = stored
	var deposited := carrying_label
	carried = kept
	share_supplies(stored, deposited)
	interior_action_performed.emit("deposit")
	notify("จัดเก็บ %s เข้าห้องเก็บเสบียงของรถเรียบร้อย!" % deposited, "good")
	return true

func quick_load_standard_kit() -> void:
	fuel = MAX_FUEL_TANK
	reserve_fuel = maxf(reserve_fuel, 60.0)
	food = max(food, 14)
	spare_parts = max(spare_parts, 10 if vehicle == "polar" else 4)
	spare_tires = 2
	medkits = max(medkits, 3)
	flares = max(flares, 4)
	if int(rounds["mg"]) < 600: add_rounds("mg", 600 - int(rounds["mg"]))
	if int(rounds["shell"]) < 20: add_rounds("shell", 20 - int(rounds["shell"]))
	AudioManager.play_sfx("scavenge")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("supplies")
		NetworkManager.send_action("quick_load")
	interior_action_performed.emit("quick_load")
	notify("ขนชุดเสบียงมาตรฐานขึ้นรถครบแล้ว! (น้ำมัน 260L, อาหาร %d, อะไหล่ %d, ยางอะไหล่ 2)" % [food, spare_parts], "good")

func update_survival(delta: float) -> void:
	if phase != Phase.PLAYING:
		return
	if down_for > 0.0:
		down_for -= delta
		if down_for <= 0.0:
			down_for = 0.0
			respawn_now.emit()
		return

	expedition_elapsed_sec += delta
	# Smooth 24-hour polar day/night cycle (~5.3 min per full cycle)
	time_of_day = fmod(time_of_day + delta * 0.075, 24.0)
	_warn_stamina_cd = maxf(0.0, _warn_stamina_cd - delta)
	_warn_hunger_cd = maxf(0.0, _warn_hunger_cd - delta)
	_warn_warmth_cd = maxf(0.0, _warn_warmth_cd - delta)

	# Heater fuel & cabin thermal balance
	var effective_heater := heater_level if fuel > 0.1 else 0
	var heater_burn_rates := [0.0, 0.07, 0.17, 0.32]
	if effective_heater > 0:
		wear_vehicle(heater_burn_rates[effective_heater] * delta)

	var insulation := lerpf(0.45, 1.0, hull_integrity / 100.0)
	if cruiser_door_open:
		insulation *= 0.62
	var heater_boost := float(effective_heater) * 20.0 * insulation
	var target_cabin_temp := clampf(outside_temp + 32.0 * insulation + heater_boost, -24.0, 24.0)
	cabin_temp = lerpf(cabin_temp, target_cabin_temp, delta * 0.35)

	var near_alpha := player_world_pos.length() < 55.0
	var outdoors_exposed := (player_mode == PlayerMode.ON_FOOT_OUTSIDE and not is_in_warehouse and not is_in_abandoned_station and not in_hq and not in_ruin)
	_hurt_recent = maxf(0.0, _hurt_recent - delta)

	# Ambient temperature felt by explorer
	var felt_temp := cabin_temp
	if player_mode == PlayerMode.ON_FOOT_OUTSIDE:
		if in_hq:
			felt_temp = 21.0
		elif is_in_warehouse:
			felt_temp = 15.0
		elif in_ruin:
			felt_temp = maxf(outside_temp + 24.0, 1.0)
		elif is_in_abandoned_station:
			felt_temp = maxf(outside_temp + 18.0, -4.0) # Sheltered out of the freezing wind
		elif near_alpha:
			felt_temp = outside_temp + 10.0
		else:
			felt_temp = outside_temp

	_suits(delta, outdoors_exposed or in_ruin or is_in_abandoned_station)

	# 1. WARMTH
	if felt_temp < 4.0 and suit_live():
		pass # heated from the inside
	elif felt_temp < 4.0:
		var chill_rate := clampf((4.0 - felt_temp) * 0.14, 0.35, 5.5)
		crew_warmth = maxf(0.0, crew_warmth - chill_rate * delta)
	elif felt_temp > 10.0:
		var warm_rate := clampf((felt_temp - 10.0) * 0.25, 0.6, 3.6)
		crew_warmth = minf(100.0, crew_warmth + warm_rate * delta)

	# 2. ENERGY / STAMINA (Drains FAST outdoors in freezing cold -> exhausted & fatal if you stay outside too long!)
	var energy_drain := 0.0
	if outdoors_exposed:
		# Being outside in Antarctica drains energy fast! Even at Alpha courtyard it drains gently so you don't linger forever.
		if near_alpha:
			energy_drain = 0.85
		else:
			energy_drain = 1.3 + (0.0 if suit_live() else storm_intensity * 2.6)
	elif is_in_abandoned_station or in_ruin:
		energy_drain = 0.55 if not in_ruin else 0.30
	elif in_hq:
		energy_drain = 0.03
	elif player_mode == PlayerMode.DRIVING:
		energy_drain = 0.32 if absf(current_speed_kmh) > 3.0 else 0.10
	elif player_mode == PlayerMode.ON_FOOT_IN_CRUISER:
		# Gently drains while awake inside, must sleep in Bunk Beds to recharge!
		energy_drain = 0.08

	if crew_hunger < 20.0:
		energy_drain *= 1.55
	if suit_live(): # it carries itself, and part of you
		energy_drain *= Armor.TIRING
	crew_stamina = maxf(0.0, crew_stamina - energy_drain * delta)

	# 3. HUNGER (Must cook & eat hot meals in the Snow Cruiser's Galley/Dining room!)
	var hunger_drain := 0.28 if outdoors_exposed else (0.20 if vehicle_pos.z < -30.0 else 0.08)
	if suit_live():
		hunger_drain *= Armor.HUNGRY
	crew_hunger = maxf(0.0, crew_hunger - hunger_drain * delta)

	# Proactive helpful alerts
	if crew_stamina < 25.0 and _warn_stamina_cd <= 0.0:
		_warn_stamina_cd = 14.0
		if outdoors_exposed:
			notify("[!] พลังงานกำลังจะหมดเพราะอยู่ข้างนอกนานเกินไป! รีบกลับเข้ารถทันที!", "danger")
		else:
			notify("[!] ร่างกายอ่อนเพลียมาก! เดินไป 'ห้องนอน' กด [E] เพื่อนอนพักผ่อน", "warn")
	if crew_hunger < 25.0 and _warn_hunger_cd <= 0.0:
		_warn_hunger_cd = 16.0
		notify("[!] หิวมากแล้ว! เดินไป 'ห้องอาหารและครัว' ในรถ กด [E] ทำอาหารร้อนกิน", "warn")
	if crew_warmth < 25.0 and _warn_warmth_cd <= 0.0:
		_warn_warmth_cd = 14.0
		notify("[หนาวจัด!] รีบเข้าในรถและเร่งฮีตเตอร์ [H] ด่วน!", "danger")

	# 4. HEALTH DRAIN & FATAL CONDITIONS
	var hp_drain := 0.0
	if crew_stamina <= 0.5:
		hp_drain += 4.2 if outdoors_exposed else 1.8
	if crew_warmth <= 1.0:
		hp_drain += 3.2
	elif crew_warmth < 15.0:
		hp_drain += 0.55
	if crew_hunger <= 1.0:
		hp_drain += 1.6

	if hp_drain > 0.0:
		crew_health = maxf(0.0, crew_health - hp_drain * delta)
	elif crew_health > 0.0 and crew_warmth > 60.0 and crew_hunger > 50.0 and crew_stamina > 30.0:
		crew_health = minf(100.0, crew_health + 0.22 * delta)

	if crew_health <= 0.0 and _hurt_recent > 0.0:
		trigger_game_over("คุณถูก%sทำร้ายจนเสียชีวิต (พกปืนและชวนเพื่อนไปด้วยจะปลอดภัยกว่า)" % hurt_by)
	elif crew_health <= 0.0:
		if crew_stamina <= 1.0 and outdoors_exposed and armor == 1 and armor_power <= 0.0:
			trigger_game_over("แบตชุดเกราะหมดกลางหิมะ คุณจึงหมดแรงและหนาวแข็ง ต้องกลับไปชาร์จชุดที่รถก่อนแบตหมด")
		elif crew_stamina <= 1.0 and outdoors_exposed:
			trigger_game_over("คุณอยู่ด้านนอกรถนานเกินไปจนพลังงานหมดและหนาวแข็งเสียชีวิตกลางหิมะ!")
		elif crew_stamina <= 1.0:
			trigger_game_over("ร่างกายอ่อนเพลียหมดแรงจนเสียชีวิต (ควรนอนพักในห้องนอนเป็นระยะ)")
		elif crew_warmth <= 5.0:
			trigger_game_over("นักสำรวจหนาวแข็งเสียชีวิตท่ามกลางความหนาวเหน็บของแอนตาร์กติกา")
		else:
			trigger_game_over("นักสำรวจอดอาหารเสียชีวิต (ควรทำอาหารกินในห้องครัวของรถเป็นระยะ)")
	elif hull_integrity <= 0.0:
		trigger_game_over("ตัวถังรถ Snow Cruiser เสียหายหนักจนไม่สามารถกันลมหนาวได้")

func wear_vehicle(fuel_used: float, hull_dmg: float = 0.0, engine_dmg: float = 0.0, tire_dmg: float = 0.0) -> void:
	# Every gradual or sudden loss goes through here so co-op can report it.
	# In co-op only the client simulating the vehicle applies it; the rest receive it from the server.
	if not NetworkManager.is_vehicle_owner():
		return
	var wear: float = Vehicles.of(vehicle)["wear"]
	hull_dmg *= wear
	engine_dmg *= wear
	tire_dmg *= wear
	fuel_used = minf(fuel_used, fuel)
	hull_dmg = minf(hull_dmg, hull_integrity)
	engine_dmg = minf(engine_dmg, engine_integrity)
	tire_dmg = minf(tire_dmg, tire_integrity)
	fuel -= fuel_used
	hull_integrity -= hull_dmg
	engine_integrity -= engine_dmg
	tire_integrity -= tire_dmg
	NetworkManager.record_drain("fuel", fuel_used)
	NetworkManager.record_drain("hull", hull_dmg)
	NetworkManager.record_drain("engine", engine_dmg)
	NetworkManager.record_drain("tires", tire_dmg)

func apply_damage(hull_dmg: float, engine_dmg: float, tire_dmg: float, reason: String = "") -> void:
	wear_vehicle(0.0, hull_dmg, engine_dmg, tire_dmg)
	AudioManager.play_sfx("impact")
	if reason != "":
		notify(reason, "danger")

# === INTERACTIVE ROOM ACTIONS ===
func cook_and_eat() -> bool:
	if food <= 0:
		notify("เสบียงอาหารหมดแล้ว! ต้องแวะค้นหาอาหารใน 'สถานีวิจัยทิ้งร้าง' ระหว่างทาง", "warn")
		return false
	food -= 1
	crew_hunger = minf(100.0, crew_hunger + 48.0)
	crew_stamina = minf(100.0, crew_stamina + 24.0)
	crew_warmth = minf(100.0, crew_warmth + 20.0)
	crew_health = minf(100.0, crew_health + 10.0)
	AudioManager.play_sfx("eat")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("supplies")
		NetworkManager.send_action("cook_and_eat")
	interior_action_performed.emit("eat")
	notify("ทำอาหารร้อนกินในห้องครัวแล้ว! (+48% ความอิ่ม, +24% พลังงาน, +20% ความอบอุ่น)", "good")
	return true

func repair_smart() -> bool:
	if engine_integrity >= 98.0 and hull_integrity >= 98.0 and tire_integrity >= 98.0:
		notify("สภาพรถทุกส่วนยังสมบูรณ์ดี 100%", "info")
		return false
	if spare_parts < 1:
		notify("อะไหล่ซ่อมรถหมดแล้ว! ค้นหาได้ตามสถานีวิจัยทิ้งร้าง", "warn")
		return false
	spare_parts -= 1
	repairs_made += 1
	AudioManager.play_sfx("repair")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("supplies")
		NetworkManager.send_action("repair_smart")
	if engine_integrity <= hull_integrity and engine_integrity <= tire_integrity:
		engine_integrity = minf(100.0, engine_integrity + 38.0)
		notify("ซ่อมเครื่องยนต์ดีเซลเรียบร้อย (เครื่องยนต์ %.0f%%)" % engine_integrity, "good")
	elif hull_integrity <= tire_integrity:
		hull_integrity = minf(100.0, hull_integrity + 38.0)
		notify("เชื่อมซ่อมตัวถังรถเรียบร้อย (ตัวถัง %.0f%%)" % hull_integrity, "good")
	else:
		tire_integrity = minf(100.0, tire_integrity + 38.0)
		notify("ปะซ่อมยางล้อยักษ์เรียบร้อย (ยาง %.0f%%)" % tire_integrity, "good")
	interior_action_performed.emit("repair")
	return true

func swap_spare_tire() -> bool:
	if tire_integrity >= 95.0:
		notify("ยางล้อปัจจุบันยังสภาพดีมาก", "info")
		return false
	if spare_tires <= 0:
		notify("ไม่มียางอะไหล่เหลือในช่องเก็บท้ายรถแล้ว!", "warn")
		return false
	spare_tires -= 1
	tire_integrity = 100.0
	repairs_made += 1
	AudioManager.play_sfx("repair")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("supplies")
		NetworkManager.send_action("swap_spare_tire")
	interior_action_performed.emit("swap_tire")
	notify("เปลี่ยนยางอะไหล่ยักษ์ใหม่เรียบร้อย (สภาพยาง 100%)", "good")
	return true

func refuel_from_reserve() -> bool:
	if reserve_fuel <= 0.5:
		notify("ไม่มีน้ำมันสำรองเหลือในถังเสริมแล้ว! แวะหาน้ำมันที่ 'สถานีวิจัยทิ้งร้าง'", "warn")
		return false
	if fuel >= MAX_FUEL_TANK - 1.0:
		notify("ถังน้ำมันหลักเต็มอยู่แล้ว", "info")
		return false
	var needed := MAX_FUEL_TANK - fuel
	var transfer := minf(needed, minf(reserve_fuel, 50.0))
	fuel += transfer
	reserve_fuel -= transfer
	AudioManager.play_sfx("scavenge")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("supplies")
		NetworkManager.send_action("refuel_from_reserve")
	interior_action_performed.emit("refuel")
	notify("ถ่ายน้ำมันสำรองเข้าถังหลัก +%.0f ลิตร" % transfer, "good")
	return true

func use_medkit() -> bool:
	if crew_health >= 98.0:
		notify("สุขภาพยังแข็งแรงดีอยู่", "info")
		return false
	if medkits <= 0:
		notify("ไม่มีชุดปฐมพยาบาลเหลือแล้ว!", "warn")
		return false
	medkits -= 1
	crew_health = minf(100.0, crew_health + 45.0)
	crew_warmth = minf(100.0, crew_warmth + 18.0)
	AudioManager.play_sfx("eat")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("supplies")
		NetworkManager.send_action("use_medkit")
	interior_action_performed.emit("medkit")
	notify("ใช้ชุดปฐมพยาบาลฟื้นฟูร่างกาย (+45% สุขภาพ)", "good")
	return true

func sleep_in_quarters() -> bool:
	# In Co-op Multiplayer, crewmates can sleep in bunks WHILE another player keeps driving!
	if not NetworkManager.is_multiplayer and not npc_driving and absf(current_speed_kmh) > 3.0:
		notify("กรุณาจอดรถให้สนิทก่อนนอนพักผ่อน!", "warn")
		return false
	var sleep_fuel := float(max(heater_level, 1)) * (1.5 if NetworkManager.is_multiplayer else 4.0)
	if fuel < sleep_fuel:
		notify("น้ำมันไม่พอเปิดฮีตเตอร์ระหว่างนอนพัก!", "warn")
		return false
	fuel = maxf(0.0, fuel - sleep_fuel)
	crew_stamina = minf(100.0, crew_stamina + 68.0)
	crew_health = minf(100.0, crew_health + 22.0)
	crew_hunger = maxf(0.0, crew_hunger - 10.0)
	crew_warmth = minf(100.0, crew_warmth + 28.0)
	AudioManager.play_sfx("eat")
	sleep_transition_started.emit(3.0)
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("supplies")
		NetworkManager.send_action("sleep_rest")
		notify("พักงีบในห้องนอนเรียบร้อย (+68% พลังงาน — พร้อมผลัดขึ้นขับรถต่อ!)", "good")
	else:
		time_of_day = fmod(time_of_day + 3.0, 24.0)
		request_sleep_skip.emit(3.0)
		notify("นอนหลับพักผ่อนในห้องนอน 3 ชั่วโมงแล้ว! (+68% พลังงาน, +22% สุขภาพ)", "good")
	interior_action_performed.emit("sleep")
	return true

func hurt(amount: float, by: String) -> void:
	if phase != Phase.PLAYING or down_for > 0.0:
		return
	if suit_live():
		use_suit(amount * Armor.USE_BLOW)
		amount *= Armor.TOUGH
		AudioManager.play_sfx("impact", -10.0, 1.7)
	hurt_by = by
	_hurt_recent = 6.0
	crew_health = maxf(0.0, crew_health - amount)
	AudioManager.play_sfx("hurt")
	player_hurt.emit(amount)

# === WEAPONS ===
func active_weapon() -> Dictionary:
	return loadout[weapon_slot] if weapon_slot >= 0 and weapon_slot < loadout.size() else {}

## The weapon carried in the place where this one would go, or {}.
func carried_like(id: String) -> Dictionary:
	for w in loadout:
		if Weapons.DEF[w["id"]]["slot"] == Weapons.DEF[id]["slot"]:
			return w
	return {}

func guns_carried() -> int:
	return loadout.filter(func(w): return w["id"] != "knife").size()

## Takes a weapon and returns the one it replaces, or {}.
func give_weapon(id: String, mag: int) -> Dictionary:
	var old := carried_like(id)
	loadout.erase(old)
	loadout.append({"id": id, "mag": mag})
	loadout.sort_custom(func(a, b): return Weapons.DEF[a["id"]]["slot"] < Weapons.DEF[b["id"]]["slot"])
	draw_weapon(Weapons.DEF[id]["slot"])
	return old

## Long gun 0, pistol 1, knife 2; the same again puts it away.
func draw_weapon(slot: int) -> void:
	for i in range(loadout.size()):
		if Weapons.DEF[loadout[i]["id"]]["slot"] == slot:
			weapon_slot = i
			return
	notify("ยังไม่มี%s หยิบได้จากห้องเก็บอาวุธในศูนย์วิจัย หรือตู้ปืนในรถ" % Weapons.SLOTS[slot], "info")

func add_ammo(id: String, amount: int) -> int:
	# Returns what did not fit in the pouches.
	var room: int = int(Weapons.AMMO[id]["carry"]) - int(ammo_carried.get(id, 0))
	var take := clampi(amount, 0, maxi(room, 0))
	ammo_carried[id] = int(ammo_carried.get(id, 0)) + take
	return amount - take

func next_weapon() -> void:
	if loadout.is_empty():
		notify("ยังไม่มีปืนติดตัว หยิบได้จากห้องเก็บอาวุธในศูนย์วิจัย หรือตู้ปืนท้ายรถ", "info")
		return
	weapon_slot = weapon_slot + 1 if weapon_slot + 1 < loadout.size() else -1
	if weapon_slot < 0:
		AudioManager.play_sfx("draw_small", -10.0, 0.9)

func cycle_heater() -> void:
	heater_level = (heater_level + 1) % 4
	AudioManager.play_sfx("click")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("heater_level")
		NetworkManager.send_action("cycle_heater")
	var names: Array[String] = ["ปิด", "ระดับต่ำ (ประหยัด)", "ระดับกลาง", "ระดับสูงสุด (ต้านพายุ)"]
	notify("ฮีตเตอร์ห้องโดยสาร: " + names[heater_level], "info")

func toggle_headlights() -> void:
	headlights_on = not headlights_on
	AudioManager.play_sfx("click")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("headlights_on")
		NetworkManager.send_action("toggle_lights")
	notify("ไฟหน้ารถ/ไฟฉาย: " + ("เปิด" if headlights_on else "ปิด"), "info")

func is_night_time() -> bool:
	return time_of_day < 5.8 or time_of_day >= 18.6

func get_day_night_label() -> String:
	if time_of_day >= 5.0 and time_of_day < 7.2:
		return "รุ่งอรุณ"
	elif time_of_day >= 7.2 and time_of_day < 16.8:
		return "กลางวัน"
	elif time_of_day >= 16.8 and time_of_day < 19.2:
		return "พลบค่ำ"
	else:
		return "กลางคืน"
