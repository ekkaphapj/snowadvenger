class_name NetTrack
extends RefCounted
## Turns the positions that arrive a few times a second into steady movement: plays them back a moment
## late, on the sender's own clock, and carries on for a blink when one is missing.

const LATE := 0.20      # seconds behind the newest sample
const GUESS := 0.30     # how long to carry on without news

var samples: Array[Dictionary] = []  # {t, pos, yaw, extra}
var clock: float = 0.0
var pos: Vector3
var yaw: float = 0.0
var extra: Vector3               # anything else worth smoothing: pitch, roll, speed
var speed: float = 0.0           # over the ground, for the walking animation

func clear() -> void:
	samples.clear()

func add(t_ms: float, p: Vector3, y: float, e: Vector3 = Vector3.ZERO) -> void:
	var t := t_ms / 1000.0
	if not samples.is_empty():
		var last := samples[-1]
		if t < float(last["t"]) - 2.0 or p.distance_to(last["pos"]) > 9.0:
			samples.clear() # another clock, or carried somewhere else
		elif t <= float(last["t"]):
			return
	if samples.is_empty():
		clock = t - LATE
		pos = p
		yaw = y
		extra = e
	samples.append({"t": t, "pos": p, "yaw": y, "extra": e})
	if samples.size() > 24:
		samples.pop_front()

func step(delta: float) -> bool:
	if samples.is_empty():
		return false
	var behind := float(samples[-1]["t"]) - LATE - clock
	if absf(behind) > 1.5:
		clock += behind
	clock += delta * (1.0 + clampf(behind * 1.6, -0.35, 0.6))
	while samples.size() > 2 and float(samples[1]["t"]) < clock:
		samples.pop_front()
	var a := samples[0]
	var was := pos
	if samples.size() == 1:
		pos = pos.lerp(a["pos"], minf(1.0, delta * 9.0))
		yaw = lerp_angle(yaw, a["yaw"], minf(1.0, delta * 9.0))
		extra = extra.lerp(a["extra"], minf(1.0, delta * 9.0))
	else:
		var b := samples[1]
		var span := maxf(float(b["t"]) - float(a["t"]), 0.001)
		var k := clampf((clock - float(a["t"])) / span, 0.0, 1.0 + GUESS / span)
		var want: Vector3 = (a["pos"] as Vector3).lerp(b["pos"], k)
		pos = pos.lerp(want, minf(1.0, delta * 22.0))
		yaw = lerp_angle(yaw, lerp_angle(a["yaw"], b["yaw"], minf(k, 1.3)), minf(1.0, delta * 18.0))
		extra = extra.lerp((a["extra"] as Vector3).lerp(b["extra"], minf(k, 1.0)), minf(1.0, delta * 14.0))
	speed = lerpf(speed, Vector2(pos.x - was.x, pos.z - was.z).length() / maxf(delta, 0.001), minf(1.0, delta * 8.0))
	return true
