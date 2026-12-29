class_name CrewBrain
extends RefCounted
## What people remember about you, how much they trust you, and how they judge the situation.
## Everything said here is worked out from the state of the expedition, not picked at random.

const GOOD := {"saved": 16, "healed": 12, "mission": 8, "rescued": 30, "fed": 5, "chat": 2}
const BAD := {"left": -14, "death": -12, "ignored": -4}

static func feel(m: CrewMember, what: String, detail: String = "") -> void:
	m.trust = clampf(m.trust + float(GOOD.get(what, BAD.get(what, 0))), 0.0, 100.0)
	if what != "chat":
		m.memories.append({"what": what, "detail": detail, "at": GameState.expedition_elapsed_sec, "told": false})
		if m.memories.size() > 12:
			m.memories.pop_front()

static func bond(m: CrewMember) -> String:
	for r in [[80.0, "ไว้ใจคุณสุดชีวิต"], [60.0, "ไว้ใจคุณมาก"], [35.0, "เริ่มสนิทกัน"], [15.0, "ยังไม่ค่อยรู้จัก"]]:
		if m.trust >= r[0]:
			return r[1]
	return "ไม่ค่อยไว้ใจคุณ"

static func greeting(m: CrewMember) -> String:
	# Something unspoken between you comes first.
	for i in range(m.memories.size() - 1, -1, -1):
		var e: Dictionary = m.memories[i]
		if e["told"] or GameState.expedition_elapsed_sec - float(e["at"]) < 12.0:
			continue
		e["told"] = true
		match e["what"]:
			"saved": return "เมื่อกี้ถ้าคุณไม่ยิง%sตัวนั้น {i}คงไม่ได้ยืนอยู่ตรงนี้แล้ว ขอบคุณจริง ๆ {p}" % e["detail"]
			"healed": return "แผลดีขึ้นเยอะเลย ขอบคุณที่เอายาให้{p} {i}ไม่ลืมหรอก"
			"left": return "เมื่อกี้คุณขับออกไปโดยไม่รอ{i}... คราวหน้าขอร้องล่ะ อย่าทำแบบนั้นอีกนะ{p}"
			"death": return "{i}ยังทำใจเรื่อง%sไม่ได้เลย... เราต้องระวังกันให้มากกว่านี้นะ{p}" % e["detail"]
			"mission": return "เรื่อง%sเมื่อกี้ เราทำได้ดีมากเลยนะ{p} {i}ภูมิใจจริง ๆ" % e["detail"]
			"rescued": return "ถ้าคุณไม่เข้ามาเจอ{i} ป่านนี้คงกลายเป็นน้ำแข็งไปแล้ว ขอบคุณมาก{p}"
	var h := int(GameState.time_of_day)
	if m.recruited:
		if m.health < 45.0: return "{i}เจ็บอยู่นะ แต่ยังพอไหว... มีอะไรหรือเปล่า{q}"
		if m.warmth < 40.0: return "หนาวจนพูดแทบไม่ออกแล้ว{p} ว่ามาเร็ว ๆ นะ"
		if m.hunger < 30.0: return "ถ้าเป็นเรื่องกินข้าว {i}ตอบตกลงทันทีเลย{p}"
		if m.trust > 70.0: return "ว่าไง{q} จะไปไหน{i}ไปด้วยทั้งนั้น"
		return ["มีอะไรให้ช่วยไหม{q}", "ว่ามาได้เลย{p}", "หืม? ว่าไง{q}"].pick_random()
	if h >= 21 or h < 5:
		return "ดึกแล้วยังไม่นอนอีกเหรอ{q} มีอะไรให้ช่วยไหม"
	return m.data["hello"].pick_random()

## The most useful thing to do next, in order of danger.
static func advice(m: CrewMember) -> String:
	var gs := GameState
	var c: CrewManager = m.mgr
	for a in c.wildlife.alive():
		if a.state in ["hunt", "raid"] and a.global_position.distance_to(c.player.global_position) < 45.0:
			return "ตอนนี้%sกำลังมา! หันหน้าสู้แล้วถอยหาที่กำบังก่อน อย่าวิ่งหันหลัง" % a.info["name"]
	if gs.crew_warmth < 35.0: return "คุณตัวเย็นมากแล้ว{p} เข้าไปในรถ ปิดประตู แล้วยืนข้างฮีตเตอร์ชั้นสองก่อนทำอย่างอื่น"
	if gs.crew_health < 45.0: return ("ใช้ยาที่ห้องพยาบาลท้ายรถก่อนเลย{p} เรามีเหลือ %d กล่อง" % gs.medkits) if gs.medkits > 0 else "เลือดคุณน้อยมาก แต่ยาหมดแล้ว{p} พักในรถอุ่น ๆ กินให้อิ่ม แล้วเลี่ยงการสู้ไปก่อน"
	if gs.fuel < 35.0:
		return "น้ำมันเหลือ %.0f ลิตร{p} เติมจากถังสำรองที่มีอยู่ %.0f ลิตรก่อนรถจะดับกลางทาง" % [gs.fuel, gs.reserve_fuel] if gs.reserve_fuel > 0.0 else "น้ำมันเหลือ %.0f ลิตรและไม่มีสำรองแล้ว{p} ต้องแวะ%s หาน้ำมันให้ได้" % [gs.fuel, _next_place(c)]
	var worst := minf(gs.engine_integrity, minf(gs.hull_integrity, gs.tire_integrity))
	if worst < 50.0:
		var part := "เครื่องยนต์" if worst == gs.engine_integrity else ("ตัวถัง" if worst == gs.hull_integrity else "ล้อ")
		return "%sเหลือแค่ %.0f%% {p} " % [part, worst] + ("ซ่อมตอนนี้เลย มีอะไหล่ %d ชุด หรือจะสั่ง{i}ซ่อมก็ได้" % gs.spare_parts if gs.spare_parts > 0 else "แต่ไม่มีอะไหล่ ขับช้า ๆ แล้วหาอะไหล่ที่%s" % _next_place(c))
	if gs.storm_intensity > 0.5: return "พายุแรงขนาดนี้รอในรถดีที่สุด{p} ถ้าจำเป็นต้องขับ ใช้เกียร์ต่ำกับเปิดไฟ แล้วดูเรดาร์แทนตา"
	for cr in c.world.crevasses:
		var ahead := c.cruiser.global_position.z - float(cr["z"])
		if ahead > 10.0 and ahead < 160.0:
			return "อีก %.0f เมตรมีเหวน้ำแข็ง{p} สะพานอยู่ค่อนไปทาง%s ชะลอให้ต่ำกว่า 25 กม./ชม. ก่อนข้าม" % [ahead, "ขวา" if float(cr["bridge_x"]) > c.cruiser.global_position.x else "ซ้าย"]
	if gs.crew_hunger < 40.0 and gs.food > 0: return "กินข้าวก่อนดีไหม{q} ท้องว่างแล้วแรงจะหมดไว เรามีอาหาร %d ชุด" % gs.food
	if gs.food < 4: return "อาหารเหลือ %d ชุดเอง{p} น่าจะไม่พอถึง Omega แวะ%s ก่อนเถอะ" % [gs.food, _next_place(c)]
	if gs.crew_stamina < 35.0: return "คุณดูล้าแล้ว{p} นอนสักงีบ ระหว่างนั้นให้{i}หรืออีกคนขับแทนก็ได้"
	if c.away_from_base() and gs.locker_weapons.is_empty() and gs.guns_carried() == 0: return "เราไม่มีปืนเลยนะ{p} อย่าเดินไกลจากรถ แล้วลองหาปืนในศูนย์วิจัยร้าง"
	if Missions.I:
		var t := Missions.I.marker()
		if not t.is_empty() and str(t["text"]) != "":
			return "เรื่องสำคัญตอนนี้คือ%s{p} %s" % ["ภารกิจของเรา" if int(gs.expedition_elapsed_sec) % 2 else "งานตรงหน้า", t["text"]]
	return "ทุกอย่างเรียบร้อยดี{p} ขับต่อไปเรื่อย ๆ เหลืออีก %.0f เมตรถึง Omega" % gs.distance_remaining

static func _next_place(c: CrewManager) -> String:
	var s := c.next_stop()
	return "%s ซึ่งอยู่อีก %.0f เมตร" % [s["name"], c.cruiser.global_position.z - float(s["pos"].z)] if not s.is_empty() else "จุดเสบียงข้างหน้า"

static func about_ahead(m: CrewMember) -> String:
	var c: CrewManager = m.mgr
	var s := c.next_stop()
	if s.is_empty():
		return "ข้างหน้าไม่มีที่ให้แวะแล้ว{p} เหลือแต่ Omega"
	var n := str(s["name"])
	var d := "อีก %.0f เมตรจะถึง%s{p} " % [c.cruiser.global_position.z - float(s["pos"].z), n]
	if "K-7" in n: return d + "ที่นั่นเคยทดลองให้สัตว์ทนหนาว ของดีอยู่ชั้นใต้ดิน แต่พวกที่ถูกทดลองก็ยังอยู่เหมือนกัน"
	if "ZERO" in n: return d + "ศูนย์ลับที่สุดในทวีป มีคลังอาวุธใต้ดิน ใครเข้าไปคนเดียวถือว่าบ้ามาก"
	if float(s["pos"].z) < -1000.0: return d + "โกดังแถวนี้มีข่าวว่ามีตัวกลายพันธุ์เข้าไปอยู่ เปิดประตูแล้วยืนฟังก่อนนะ"
	return d + "น่าจะพอมีเสบียงเหลืออยู่บ้าง ไม่ค่อยอันตราย"

## Free text typed by the player: finds what it is about and answers from the real situation.
static func reply(m: CrewMember, raw: String) -> String:
	var t := raw.strip_edges().to_lower()
	var has := func(words: Array) -> bool:
		return words.any(func(w): return w in t)
	if t == "": return "อยู่ ๆ ก็เงียบไป คิดอะไรอยู่เหรอ{q}"
	if m.recruited and has.call(["แผงควบคุม", "ห้องควบคุม", "เรดาร์", "เรด้า", "ปืนรถ", "ป้อมปืน", "เฝ้ารถ", "ดูแลรถ"]):
		m.mgr.give_order(m, "operate", "-")
		return CrewData.LINES["operate"].pick_random()
	if has.call(["ช่วยด้วย", "ทำไง", "ทำอะไรดี", "ควร", "แนะนำ", "ยังไงดี"]): return advice(m)
	if has.call(["ข้างหน้า", "ไปไหน", "ที่ไหน", "แวะ", "ทาง", "ไกล"]): return about_ahead(m)
	if has.call(["ขอบคุณ", "ขอบใจ", "thank"]):
		feel(m, "chat")
		return "ยินดีเสมอ{p} เราทีมเดียวกันนี่นา"
	if has.call(["รัก", "ชอบ", "แฟน", "น่ารัก", "สวย", "หล่อ"]): return "แหม ปากหวานนะ{p} แต่ขอรอดกลับบ้านกันก่อนเถอะ ค่อยว่ากัน"
	if has.call(["ขอโทษ", "โทษที"]):
		feel(m, "chat")
		return "ไม่เป็นไร{p} เรื่องแค่นี้เอง ไปต่อกันเถอะ"
	if has.call(["ชื่อ", "เป็นใคร", "ทำงานอะไร"]): return "{i}ชื่อ%s เป็น%s{p} %s" % [m.data["name"], m.data["job"], m.data["skill"]]
	if has.call(["หนาว", "อุณหภูมิ", "อากาศ", "พายุ"]): return "ข้างนอก %.0f องศา{p} %s" % [GameState.outside_temp, "พายุกำลังแรง อย่าเพิ่งออกไป" if GameState.storm_intensity > 0.4 else "ยังพอออกไปได้ แต่อย่านาน"]
	if has.call(["หิว", "ข้าว", "อาหาร", "กิน", "เสบียง"]): return "บนรถมีอาหาร %d ชุด{p} %s" % [GameState.food, "พอถึง Omega สบาย ๆ" if GameState.food > 9 else "ต้องประหยัดหน่อยแล้ว"]
	if has.call(["น้ำมัน", "รถ", "ซ่อม", "เครื่อง", "ล้อ"]): return "น้ำมัน %.0f ลิตร เครื่อง %.0f%% ตัวถัง %.0f%% ล้อ %.0f%% {p} " % [GameState.fuel, GameState.engine_integrity, GameState.hull_integrity, GameState.tire_integrity] + ("ยังวิ่งได้สบาย" if GameState.engine_integrity > 60.0 else "ควรซ่อมได้แล้ว")
	if has.call(["ปืน", "กระสุน", "ยิง", "อาวุธ"]): return "ในตู้ปืนบนรถมี %d กระบอก{p} ลูกซองใช้ในที่แคบ ไรเฟิลใช้ยิงไกล เล็งที่หัวจะคุ้มกระสุนที่สุด" % GameState.locker_weapons.size()
	if has.call(["หมี", "สัตว์", "ซอมบี้", "แมมมอธ", "ปีศาจ", "กลัว"]): return "พวกกลายพันธุ์ไวต่อเสียงปืนมาก{p} ยิงให้แม่น อย่ายิงรัว ส่วนแมมมอธอย่าเข้าใกล้เกินสิบเมตร"
	if has.call(["เซรุ่ม", "zero", "k-7", "k7", "ภารกิจ", "รหัส"]): return Missions.I.main_goal()["text"] if Missions.I else advice(m)
	if has.call(["เหนื่อย", "ง่วง", "นอน", "พัก"]): return "ไปนอนชั้นสองท้ายรถเถอะ{p} เดี๋ยว{i}ดูทางให้เอง"
	if has.call(["ไหวไหม", "สบายดี", "เป็นไง", "โอเค"]): return "เลือด %.0f อุ่น %.0f อิ่ม %.0f แรง %.0f {p} %s" % [m.health, m.warmth, m.hunger, m.stamina, "สบายมาก" if m.health > 60.0 and m.warmth > 50.0 else "ไม่ค่อยไหวเท่าไหร่"]
	if has.call(["บ้าน", "ครอบครัว", "คิดถึง", "เล่า", "เรื่อง"]): return m.data["chat"].pick_random()
	if has.call(["สวัสดี", "หวัดดี", "ดีจ้า", "ดีครับ", "ดีค่ะ", "hello", "hi"]): return greeting(m)
	if has.call(["ไป", "ตามมา", "มาด้วย"]) and m.recruited: return "ได้{p} กดปุ่มสั่งงานบอก{i}ได้เลยว่าจะให้ตามไปหรือเฝ้ารถ"
	return ["อืม เรื่องนั้น{i}ไม่แน่ใจเหมือนกัน{p} ลองถามเรื่องรถ เสบียง ทางข้างหน้า หรือถามว่าควรทำอะไรดีก็ได้", "{i}ฟังอยู่นะ{p} แต่ลมแรง ได้ยินไม่ค่อยชัด พูดอีกทีได้ไหม"].pick_random()

## Where somebody at the centre would rather be at this hour.
static func spot_weight(d: Dictionary, s: Dictionary) -> float:
	var h: float = GameState.time_of_day
	var what: String = s["what"]
	var w := 1.0
	if s["lie"]:
		return 14.0 if h >= 22.0 or h < 5.5 else 0.05
	if what == "กินข้าว":
		return 9.0 if (h > 6.0 and h < 8.5) or (h > 11.5 and h < 13.5) or (h > 17.5 and h < 19.5) else 0.4
	if what == "ยืนพัก" or what == "พักผ่อน":
		w = 1.6 if h > 19.0 else 0.8
	if what in d.get("likes", []):
		w = 7.0
	return w * (0.3 if h >= 22.0 or h < 5.5 else 1.0)
