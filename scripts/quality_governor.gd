extends Node
class_name QualityGovernor
## Keeps the frame rate up without letting the picture turn blurred: the costly extras go first, the number of
## pixels only after that and never below what still looks sharp. Menus and text always stay at full resolution.

const WINDOW_SEC := 2.0
const SLOW_MS := 23.5      # below about 43 frames a second
const FAST_MS := 17.6
# scale (of what fits this screen), multisampling, glow and depth of colour, how far shadows reach
const LADDER := [
	[1.00, Viewport.MSAA_4X, true, 1.00],
	[1.00, Viewport.MSAA_2X, true, 1.00],
	[1.00, Viewport.MSAA_2X, false, 0.70],
	[0.88, Viewport.MSAA_2X, false, 0.70],
	[0.78, Viewport.MSAA_2X, false, 0.60],
	[0.70, Viewport.MSAA_2X, false, 0.55],
	[0.66, Viewport.MSAA_DISABLED, false, 0.50],
	[0.56, Viewport.MSAA_DISABLED, false, 0.50],
]
const LAST := {"auto": 6, "sharp": 1, "fast": 7}

var world: AntarcticWorld
var level: int = 0
var _full: float = 1.0     # scale that fits this screen's pixel budget
var _time: float = 0.0
var _frames: int = 0
var _trial_ms: float = 0.0 # frame time before the last reduction, while its effect is being checked
var _undo: int = 0
var _chain: bool = false   # one small reduction did not show yet; the next one is judged together with it
var _locked: bool = false  # drawing less does not help here (e.g. a phone capped at 30 fps)
var _retry: float = 16.0    # seconds of smooth play before a better picture is tried again
var _smooth: float = 0.0
var _raised: bool = false
var _settle: float = 1.0
var _started: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().size_changed.connect(_fit_screen)
	GameState.picture_changed.connect(_fit_screen)
	_fit_screen()

func _first() -> int:
	# Phones begin with two samples and without the glow; "fast" begins low for everybody.
	if GameState.lite > 0: # this device already ran out of graphics memory once
		return LADDER.size() - 1 if GameState.lite > 1 else 6
	return 4 if GameState.picture == "fast" else (2 if GameState.is_mobile else 0)

func _last() -> int:
	return maxi(int(LAST[GameState.picture]), _first())

func _fit_screen() -> void:
	# Phone screens have three device pixels per point: far more than the 3D view needs.
	var px := float(get_window().size.x) * float(get_window().size.y)
	var budget := 1.35e6 if GameState.is_mobile else (2.9e6 if GameState.is_web else 5.0e6)
	if GameState.picture == "sharp":
		budget *= 1.35
	_full = clampf(sqrt(budget / maxf(px, 1.0)), 0.5, 0.82 if GameState.is_mobile else 1.0)
	if not _started:
		return
	_trial_ms = 0.0
	_locked = false
	_smooth = 0.0
	_retry = 16.0
	_go(_first())

func start() -> void:
	_started = true
	_fit_screen()

func ready_to_judge() -> void:
	_settle = 2.0

func settle(sec: float) -> void:
	# The world is still loading or has just changed completely: slow frames now say nothing about this device.
	_settle = maxf(_settle, sec)
	_time = 0.0
	_frames = 0

func _go(to: int) -> void:
	level = clampi(to, 0, LADDER.size() - 1)
	var l: Array = LADDER[level]
	var vp := get_viewport()
	var rich: bool = l[2] and not GameState.is_mobile
	# Without the glow never exactly 1: Godot then draws straight to the screen with other shaders, and
	# switching between the two during play would mean preparing all of them again.
	var scale_3d := clampf(_full * float(l[0]), 0.45, 1.0 if rich else 0.95)
	vp.scaling_3d_scale = scale_3d
	# On desktop Forward+, FSR 2.2 gives crisper temporal AA & upscaling than MSAA + bilinear whenever scaled.
	if not GameState.is_web and scale_3d < 0.99:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.msaa_3d = Viewport.MSAA_DISABLED
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.msaa_3d = l[1]
	if world and world.env_res:
		world.env_res.glow_enabled = rich
		world.env_res.adjustment_enabled = rich
		if not GameState.is_web:
			world.env_res.volumetric_fog_enabled = rich
			world.env_res.ssao_enabled = rich
		world.lean = not rich
		world.shadow_reach = float(l[3]) if not GameState.is_mobile else maxf(0.62, float(l[3]))
	_settle = maxf(_settle, 0.7)

func _process(delta: float) -> void:
	if not _started:
		return
	if delta > 0.25: # tab in the background, or loading
		_time = 0.0
		_frames = 0
		_settle = maxf(_settle, 0.6)
		return
	if _settle > 0.0:
		_settle -= delta
		return
	_time += delta
	_frames += 1
	if _time < WINDOW_SEC or _frames < 8:
		return
	var ms := _time * 1000.0 / _frames
	_time = 0.0
	_frames = 0
	_judge(ms)

func _judge(ms: float) -> void:
	if _trial_ms > 0.0:
		var helped := ms < _trial_ms * 0.95
		_chain = not helped and level - _undo < 2
		if not _chain:
			_trial_ms = 0.0
		if not helped and not _chain:
			# The limit is somewhere else, so give the better picture back.
			_go(_undo)
			_locked = true
			return
	if ms > SLOW_MS:
		_smooth = 0.0
		if _raised: # that was too much after all
			_retry *= 3.0
		_raised = false
		if _locked or level >= _last():
			return
		if not _chain:
			_trial_ms = ms
			_undo = level
		_chain = false
		_go(mini(level + (3 if ms > 45.0 else 2 if ms > 28.0 else 1), _last()))
	elif ms < FAST_MS and level > _first():
		_smooth += WINDOW_SEC
		if _smooth >= _retry:
			_smooth = 0.0
			_raised = true
			_locked = false
			_go(level - 1)
