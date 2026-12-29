class_name Radio
extends RefCounted
## Talking from the rover's desk: to headquarters, to companions outside, and to friends online.

const HQ := Color(0.12, 0.40, 0.52)
const TEAM := Color(0.16, 0.44, 0.28)
const FRIENDS := Color(0.48, 0.30, 0.10)
const CALLS := ["กลับรถด่วน มีสัตว์ร้ายใกล้เข้ามา", "รอบรถปลอดภัย ลุยต่อได้", "รออยู่ที่รถ พร้อมออกเดินทาง", "ขอความช่วยเหลือที่รถด่วน"]

## [label, what it does, colour]
static func options(crew: CrewManager) -> Array:
	var out: Array = [
		["ศูนย์: ขอเส้นทาง", route.bind(crew), HQ],
		["ศูนย์: ถามภารกิจ", mission, HQ],
		["ศูนย์: ถามอากาศ", weather.bind(crew), HQ],
	]
	for m in crew.team():
		if not m.aboard:
			out.append(["%s: รายงานตัว" % m.data["name"], report.bind(crew, m), TEAM])
			out.append(["%s: กลับรถ" % m.data["name"], recall.bind(crew, m), TEAM])
	if NetworkManager.is_multiplayer:
		for i in range(CALLS.size()):
			out.append(["ถึงเพื่อน: " + CALLS[i], call_friends.bind(CALLS[i]), FRIENDS])
	return out

static func route(crew: CrewManager) -> void:
	var c := crew.cruiser.global_position
	var txt := "จากตำแหน่งรถ เหลืออีก %.0f เมตรถึง Omega" % GameState.distance_remaining
	var s := crew.next_stop()
	if not s.is_empty():
		txt += " จุดแวะถัดไปคือ %s อีก %.0f เมตร" % [s["name"], c.z - float(s["pos"].z)]
	for cr in crew.world.crevasses:
		var ahead := c.z - float(cr["z"])
		if ahead > 0.0 and ahead < 420.0:
			var dx := float(cr["bridge_x"]) - c.x
			txt += " ระวังเหวข้างหน้า %.0f เมตร สะพานอยู่ค่อนทาง%s %.0f เมตร" % [ahead, "ขวา" if dx > 0.0 else "ซ้าย", absf(dx)]
			break
	Missions.I.radio(txt)

static func mission() -> void:
	var g := Missions.I.main_goal()
	var txt: String = "%s — %s" % [g["title"], g["text"]]
	for m in Missions.I.side:
		if m["state"] in ["open", "busy"]:
			txt += " ส่วนงานเสริมตอนนี้คือ " + str(m["title"])
			break
	Missions.I.radio(txt)

static func weather(crew: CrewManager) -> void:
	var gs := GameState
	var now := "ท้องฟ้าเปิด" if gs.storm_intensity < 0.15 else ("หิมะตก" if gs.storm_intensity < 0.55 else "พายุหิมะกำลังแรง")
	var txt := "ตอนนี้%s ข้างนอก %.0f องศา" % [now, gs.outside_temp]
	if crew.world._weather_timer < 60.0:
		txt += " คาดว่าอากาศจะเปลี่ยนในอีกราว %d วินาที" % (int(crew.world._weather_timer / 10.0) * 10 + 10)
	if gs.time_of_day > 15.0 and gs.time_of_day < 18.6:
		txt += " อีกไม่นานจะมืดแล้ว"
	Missions.I.radio(txt)

static func report(crew: CrewManager, m: CrewMember) -> void:
	var far := m.global_position.distance_to(crew.cruiser.global_position)
	var txt := "{i}%s ห่างรถ %.0f เมตร" % [{"scavenge": "กำลังค้นของ", "load": "กำลังขนของ", "guard": "เฝ้าอยู่ข้างนอก"}.get(m.order, "กำลังเดินกลับรถ"), far]
	if m.health < 50.0: txt += " บาดเจ็บอยู่"
	elif m.warmth < 40.0: txt += " เริ่มหนาวแล้ว"
	else: txt += " สบายดี"
	var near := crew.wildlife.alive().filter(func(c): return c.kind != "mammoth" and c.global_position.distance_to(m.global_position) < 30.0)
	txt += "{p} มีเสียงแปลก ๆ แถวนี้" if not near.is_empty() else "{p}"
	m.speak(txt)

static func recall(crew: CrewManager, m: CrewMember) -> void:
	crew.send_back(m)

static func call_friends(txt: String) -> void:
	NetworkManager.radio_out(txt)

## Asked over the radio from outside: what does the radar show around the player?
static func ask_radar(crew: CrewManager, m: CrewMember) -> void:
	var p := crew.player.global_position
	var far_seen: float = 1000.0 if crew.cruiser.kind == "rover" else 90.0 # cameras do not reach as far as the radar
	var near := crew.wildlife.alive().filter(func(c): return c.kind != "mammoth" and c.global_position.distance_to(p) < 120.0 and c.global_position.distance_to(crew.cruiser.global_position) < far_seen)
	if near.is_empty():
		m.speak("รอบตัวคุณไม่มีอะไรเลย{p} ปลอดภัย")
		return
	near.sort_custom(func(a, b): return a.global_position.distance_to(p) < b.global_position.distance_to(p))
	var c: Creature = near[0]
	m.speak("เห็นสัตว์ร้าย %d ตัว{p} ใกล้สุดคือ%s ทาง%s %.0f เมตร" % [near.size(), c.info["name"], crew._dir_word(c.global_position), c.global_position.distance_to(p)])
