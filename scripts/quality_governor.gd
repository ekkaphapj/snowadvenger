extends Node
class_name QualityGovernor
## Keeps the frame rate up by changing how many pixels the 3D view renders. Menus, text and
## buttons always stay at full resolution, and nothing in the game itself is touched.

const WINDOW_SEC := 2.0
const SLOW_MS := 21.0      # below about 48 frames a second
const FAST_MS := 17.6
const SMALLEST := 0.5

var _full: float = 1.0     # scale that fits this screen's pixel budget
var _time: float = 0.0
var _frames: int = 0
var _trial_ms: float = 0.0 # frame time before the last reduction, while its effect is being checked
var _undo_scale: float = 1.0
var _undo_msaa: int = 0
var _locked: bool = false  # lowering the resolution does not help here (e.g. a phone capped at 30 fps)
var _retry: float = 24.0    # seconds of smooth play before a sharper picture is tried again
var _smooth: float = 0.0
var _raised: bool = false
var _settle: float = 1.0
var _started: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().size_changed.connect(_fit_screen)
	_fit_screen()

func _fit_screen() -> void:
	# Phone screens have three device pixels per point: far more than the 3D view needs.
	var px := float(get_window().size.x) * float(get_window().size.y)
	var budget := 1.75e6 if GameState.is_mobile else (3.4e6 if GameState.is_web else 5.0e6)
	# Never exactly 1 on phones: Godot uses other shaders for an unscaled view, and switching
	# between the two during play would mean preparing all of them again.
	var most := 0.85 if GameState.is_mobile else 1.0
	_full = clampf(sqrt(budget / maxf(px, 1.0)), SMALLEST, most)
	if not _started:
		return
	_set_scale(_full)
	get_viewport().msaa_3d = _best_msaa() as Viewport.MSAA
	_trial_ms = 0.0
	_locked = false
	_smooth = 0.0
	_retry = 24.0

func _best_msaa() -> int:
	return Viewport.MSAA_2X if GameState.is_mobile else Viewport.MSAA_4X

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

func _set_scale(s: float) -> void:
	get_viewport().scaling_3d_scale = s
	_settle = maxf(_settle, 0.6)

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
	var vp := get_viewport()
	if _trial_ms > 0.0:
		var helped := ms < _trial_ms * 0.94
		_trial_ms = 0.0
		if not helped:
			# The limit is somewhere else, so give the sharper picture back.
			vp.msaa_3d = _undo_msaa as Viewport.MSAA
			_set_scale(_undo_scale)
			_locked = true
			return
	if ms > SLOW_MS:
		_smooth = 0.0
		if _raised: # that was too much after all
			_retry *= 3.0
		_raised = false
		if _locked:
			return
		if vp.msaa_3d == Viewport.MSAA_DISABLED and vp.scaling_3d_scale <= SMALLEST + 0.01:
			return
		_trial_ms = ms
		_undo_scale = vp.scaling_3d_scale
		_undo_msaa = vp.msaa_3d
		if vp.msaa_3d != Viewport.MSAA_DISABLED:
			vp.msaa_3d = (Viewport.MSAA_2X if vp.msaa_3d == Viewport.MSAA_4X else Viewport.MSAA_DISABLED) as Viewport.MSAA
			_settle = 0.6
		else:
			_set_scale(maxf(SMALLEST, vp.scaling_3d_scale * (0.72 if ms > 33.0 else 0.85)))
	elif ms < FAST_MS and (vp.scaling_3d_scale < _full - 0.01 or vp.msaa_3d < _best_msaa()):
		_smooth += WINDOW_SEC
		if _smooth >= _retry:
			_smooth = 0.0
			_raised = true
			_locked = false
			if vp.scaling_3d_scale < _full - 0.01:
				_set_scale(minf(_full, vp.scaling_3d_scale * 1.18))
			else:
				vp.msaa_3d = (vp.msaa_3d + 1) as Viewport.MSAA
				_settle = 0.6
