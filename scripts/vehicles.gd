class_name Vehicles
extends RefCounted
## The two expedition trucks: what sets them apart, and where everything is inside each of them.
## Positions are in the vehicle's own space; the front is -Z and the boarding door is always at (2.5, 0, 0.1).
## CruiserBody builds "polar", RoverBody builds "rover".

const A := 1.28  # floors of the two-storey truck
const B := 3.85
const F := 2.10  # the single floor of the rover, above its wheels
const E := PI * 0.5

const LIST := {
	"polar": {
		"name": "POLAR EXPLORER", "short": "รถบ้าน 2 ชั้น", "text": "กว้างขวาง มีห้องเครื่อง ห้องพยาบาล และห้องนอนแยกชั้น",
		"wear": 1.0, "parts": 8, "decks": 1 + 1,
		"entry": Vector3(0.65, A, 0.1), "exit": Vector3(1.35, A, 0.1), "stand": Vector3(0.0, B, -4.65), "seat": Vector3(0.0, B, -5.55), "seat2": Vector3(1.38, B, -5.55), "stand2": Vector3(1.10, B, -4.60),
		"eye": Vector3(0.0, B + 1.42, -5.70), "hold": Vector3(-0.1, A, 7.35), "console": Vector3(-1.10, B, 3.05), "watch": [1.1, 4.95, 3.0],
		"stove": [Vector3(0.75, B, 2.65), E], "cook": [Vector3(-0.25, A, 2.65), -E], "heal": [Vector3(0.45, A, 5.48), E], "fix": [Vector3(0.32, A, -3.70), E],
		"beside_bed": Vector3(0.1, B, 6.55), "beds": [[Vector3(-1.62, B, 8.30), 0.62], [Vector3(-1.62, B, 8.30), 1.62]],
		"spots": [
			{"pos": Vector3(0.75, B, 2.65), "yaw": E, "anim": "idle"}, {"pos": Vector3(0.55, B, -1.65), "yaw": E, "anim": "work"},
			{"pos": Vector3(-1.0, B, 3.6), "yaw": -E, "anim": "idle"}, {"pos": Vector3(1.15, B, -4.45), "yaw": PI, "anim": "idle"},
			{"pos": Vector3(-0.25, A, 2.65), "yaw": -E, "anim": "idle"},
		],
		"by_table": Vector3(0.62, A, 2.69), "table": [[Vector3(1.42, A + 0.05, 1.80), 0.0], [Vector3(1.42, A + 0.05, 3.58), PI], [Vector3(1.95, A + 0.05, 1.80), 0.0], [Vector3(1.95, A + 0.05, 3.58), PI]],
		"walls": {1: [[-2.38, 0.35], [1.25, 0.10], [4.10, 0.0], [6.85, 0.0]], 2: [[-3.85, 0.0], [1.25, 0.20], [4.85, 0.0]]},
		"cams": [
			{"name": "หน้ารถ", "pos": Vector3(0.0, 6.35, -8.15), "yaw": 0.0, "pitch": -20.0},
			{"name": "ท้ายรถ", "pos": Vector3(-0.4, 6.15, 10.02), "yaw": 180.0, "pitch": -20.0},
			{"name": "ด้านซ้าย", "pos": Vector3(-2.88, 5.95, 2.6), "yaw": 90.0, "pitch": -20.0},
			{"name": "ด้านขวา", "pos": Vector3(2.88, 5.95, 2.6), "yaw": -90.0, "pitch": -20.0},
		],
		"sees": 65.0, "radar": false, "axles": [-6.25, -3.75, 4.90, 7.40], "track": 2.72,
		"lamps": Vector3(1.72, 2.25, -9.15), "beacon": Vector3(0.0, 7.05, -5.6), "exhaust": Vector3(-2.25, 7.5, -4.25), "button": Vector3(2.95, 0.0, 1.62), "turret": Vector3(-0.75, 6.66, 5.05),
		"warm": [[Vector3(0.6, 2.8, 8.6), Vector3(0, 2.4, 0)], [Vector3(0.2, 5.4, 7.6), Vector3(0, 5.2, -7)], [Vector3(0, 5.3, -5.7), Vector3(0, 4.6, -12)]],
	},
	"rover": {
		"name": "ROVER 8X8", "short": "รถลุย 3 ที่นั่ง", "text": "อึด พังยาก มีเรดาร์จับสัตว์ร้ายและเครื่องสแกนตึก",
		"wear": 0.35, "parts": 3, "decks": 1,
		"entry": Vector3(0.65, F, 0.1), "exit": Vector3(0.95, F, 0.1), "stand": Vector3(0.0, F, -3.40), "seat": Vector3(-0.95, F, -4.12), "seat2": Vector3(0.95, F, -4.12), "stand2": Vector3(0.45, F, -3.35),
		"eye": Vector3(-0.95, F + 1.42, -4.28), "hold": Vector3(0.0, F, 6.1), "console": Vector3(-1.12, F, -1.73), "watch": [-5.0, 1.3, 1.5],
		"stove": [Vector3(-1.0, F, 0.70), -E], "cook": [Vector3(-1.0, F, 2.70), -E], "heal": [Vector3(-0.85, F, 5.20), -E], "fix": [Vector3(0.85, F, 5.15), E],
		"beside_bed": Vector3(-0.1, F, 8.2), "beds": [[Vector3(-1.65, F, 10.1), 0.56], [Vector3(-1.65, F, 10.1), 1.40]],
		"spots": [
			{"pos": Vector3(-1.0, F, 0.70), "yaw": -E, "anim": "idle"}, {"pos": Vector3(0.95, F, -1.9), "yaw": E, "anim": "work"},
			{"pos": Vector3(0.15, F, -3.45), "yaw": PI, "anim": "idle"}, {"pos": Vector3(0.0, F, 3.0), "yaw": E, "anim": "idle"},
			{"pos": Vector3(0.85, F, 5.9), "yaw": E, "anim": "work"},
		],
		"by_table": Vector3(0.62, F, 2.92), "table": [[Vector3(1.45, F + 0.05, 1.86), 0.0], [Vector3(1.45, F + 0.05, 3.98), PI], [Vector3(1.98, F + 0.05, 1.86), 0.0], [Vector3(1.98, F + 0.05, 3.98), PI]],
		"walls": {1: [[1.35, 0.0], [6.95, 0.0]]},
		"cams": [
			{"name": "หน้ารถ", "pos": Vector3(0.0, 4.72, -5.98), "yaw": 0.0, "pitch": -17.0},
			{"name": "ท้ายรถ", "pos": Vector3(-0.6, 5.35, 10.05), "yaw": 180.0, "pitch": -20.0},
			{"name": "ด้านซ้าย", "pos": Vector3(-2.72, 4.62, 1.2), "yaw": 90.0, "pitch": -18.0},
			{"name": "ด้านขวา", "pos": Vector3(2.72, 4.62, 1.2), "yaw": -90.0, "pitch": -18.0},
		],
		"sees": 170.0, "radar": true, "axles": [-6.20, 2.70, 5.20, 7.70], "track": 2.14,
		"lamps": Vector3(1.30, 2.40, -8.15), "beacon": Vector3(0.0, 5.05, -4.2), "exhaust": Vector3(-1.9, 0.95, 10.1), "button": Vector3(2.95, 0.0, 1.10), "turret": Vector3(-0.10, 5.62, 4.62),
		"warm": [[Vector3(0.3, 3.9, 1.0), Vector3(-0.4, 3.0, -6)], [Vector3(0.2, 4.2, 9.2), Vector3(0, 3.0, 2)], [Vector3(-0.95, 3.5, -4.3), Vector3(-0.6, 2.9, -10)]],
	},
}

static func of(kind: String) -> Dictionary:
	return LIST[kind]

static func clean(kind: String) -> String:
	return kind if LIST.has(kind) else "polar"
