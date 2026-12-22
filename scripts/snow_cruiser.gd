extends Node3D
class_name SnowCruiser

@export var world_ref: Node3D

# Vehicle physics parameters
var velocity_fwd: float = 0.0
var steer_angle: float = 0.0
var heading_rad: float = 0.0
var current_pitch: float = 0.0
var current_roll: float = 0.0
var wheel_spin: float = 0.0
var shake_trauma: float = 0.0
var crevasse_recover_cooldown: float = 0.0

# Visual & Animated Nodes
var visual_root: Node3D
var door_pivot: Node3D
var door_angle: float = 0.0
var _interior_root: Node3D
var _glass_root: Node3D
var _glass_ready: bool = false
var _lamp_strength: float = 1.0 # outside lamps are barely visible in daylight
var _radar_vp: SubViewport
var steering_wheel_node: Node3D
var heater_glow_mat: StandardMaterial3D
var stove_fire_light: OmniLight3D
var cockpit_led_mats: Array[StandardMaterial3D] = []
var wheels: Array[Node3D] = []
var front_wheel_pivots: Array[Node3D] = []
var spare_tire_meshes: Array[Node3D] = []
var headlights: Array[SpotLight3D] = []
var cabin_lights: Array[OmniLight3D] = []
var beacon_light: OmniLight3D
var snow_spray_l: GPUParticles3D
var snow_spray_r: GPUParticles3D
var exhaust_particles: GPUParticles3D

# 7 Animated Interior Room Doors: { id, name, deck, z, x_center, pivot, open, angle }
var interior_doors: Array[Dictionary] = []
# Solid Interior Obstacles per deck so player NEVER clips through spare tires or furniture!
# Box: { deck, min_x, max_x, min_z, max_z }
var interior_box_colliders: Array[Dictionary] = []
# Circle: { deck, x, z, r, check_tires }
var interior_circle_colliders: Array[Dictionary] = []
# Interactive stations inside the 2 decks
var interior_interactables: Array[Dictionary] = []

# Driving / Title Camera
var camera: Camera3D
var cam_yaw_offset: float = 0.0
var cam_pitch_deg: float = 15.0
var cam_distance: float = 21.5
var _mouse_dragging: bool = false

# Snow tracks system
var _track_mesh: ImmediateMesh
var _track_inst: MeshInstance3D
var _track_points_l: Array[Vector3] = []
var _track_points_r: Array[Vector3] = []
var _last_track_pos: Vector3 = Vector3(9999, 0, 9999)

# Shared Materials
var _mat_hull_red: Material
var _mat_yellow: StandardMaterial3D
var _mat_glass: StandardMaterial3D
var _mat_glass_ext: ShaderMaterial
var _mat_rubber: StandardMaterial3D
var _mat_canvas: StandardMaterial3D
var _mat_tail_light: StandardMaterial3D
var _mat_dash_glow: StandardMaterial3D
var _mat_rim: StandardMaterial3D
var _mat_dark_metal: StandardMaterial3D
var _mat_int_wall: StandardMaterial3D
var _mat_int_floor: StandardMaterial3D
var _mat_int_green: StandardMaterial3D
var _mat_int_wood: StandardMaterial3D
var _mat_int_rug: StandardMaterial3D
var _mat_int_bunk: StandardMaterial3D
var _mat_int_sofa: StandardMaterial3D
var _mat_int_white: StandardMaterial3D
var _mat_door_steel: StandardMaterial3D
var _mat_rib_steel: StandardMaterial3D
var _mat_copper_pipe: StandardMaterial3D
var _mat_valve_red: StandardMaterial3D
var _mat_led_cyan: StandardMaterial3D
var _mat_led_amber: StandardMaterial3D
var _mat_led_green: StandardMaterial3D
var _mat_led_red: StandardMaterial3D

const DECK1_Y: float = 1.28
const DECK2_Y: float = 3.85

func _ready() -> void:
	_create_materials()
	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	_build_double_decker_hull_and_rooms()
	_build_exterior_details()
	_optimize_meshes()
	_build_wheels()
	_build_lights_and_particles()
	_build_camera()
	_build_track_ribbon()

	GameState.interior_action_performed.connect(func(_id): _update_spare_tire_visuals())
	GameState.player_mode_changed.connect(_on_player_mode_changed)
	GameState.camera_view_changed.connect(func(v):
		if GameState.player_mode == GameState.PlayerMode.DRIVING:
			cam_yaw_offset = 0.0
			cam_pitch_deg = -7.0 if v == GameState.CameraView.FIRST_PERSON else 15.0
	)
	NetworkManager.driver_claim_result.connect(_on_driver_claim_result)
	GameState.touch_interact_pressed.connect(_on_touch_exit_seat)
	GameState.touch_flare_pressed.connect(_on_touch_flare)
	GameState.touch_lights_pressed.connect(_on_touch_lights)

func _create_materials() -> void:
	var metal_nor = load("res://assets/pbr/metal_plate/nor.jpg")
	var metal_rough = load("res://assets/pbr/metal_plate/rough.jpg")
	var wood_diff = load("res://assets/pbr/brown_planks_05/diff.jpg")
	var wood_nor = load("res://assets/pbr/brown_planks_05/nor.jpg")
	var wood_rough = load("res://assets/pbr/brown_planks_05/rough.jpg")
	var leather_diff = load("res://assets/pbr/brown_leather/diff.jpg")
	var leather_nor = load("res://assets/pbr/brown_leather/nor.jpg")
	var leather_rough = load("res://assets/pbr/brown_leather/rough.jpg")

	_mat_hull_red = Scenery.shader_material("res://assets/shaders/cruiser_metal.gdshader", {"paint_color": Color(0.62, 0.055, 0.045), "frost_amount": 0.60})
	_mat_glass_ext = Scenery.shader_material("res://assets/shaders/glass_exterior.gdshader")

	_mat_yellow = StandardMaterial3D.new()
	_mat_yellow.albedo_color = Color(0.90, 0.60, 0.09)
	_mat_yellow.roughness = 0.45
	_mat_yellow.metallic = 0.10

	_mat_rubber = StandardMaterial3D.new()
	_mat_rubber.albedo_color = Color(0.05, 0.05, 0.055)
	_mat_rubber.roughness = 0.9

	_mat_canvas = StandardMaterial3D.new()
	_mat_canvas.albedo_color = Color(0.36, 0.34, 0.24)
	_mat_canvas.roughness = 0.95

	_mat_tail_light = StandardMaterial3D.new()
	_mat_tail_light.albedo_color = Color(0.9, 0.05, 0.03)
	_mat_tail_light.emission_enabled = true
	_mat_tail_light.emission = Color(1.0, 0.06, 0.02)
	_mat_tail_light.emission_energy_multiplier = 1.6

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.albedo_color = Color(0.76, 0.88, 0.96, 0.12)
	_mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_glass.roughness = 0.04
	_mat_glass.metallic = 0.18
	_mat_glass.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_dash_glow = StandardMaterial3D.new()
	_mat_dash_glow.albedo_color = Color(1.0, 0.80, 0.40)
	_mat_dash_glow.emission_enabled = true
	_mat_dash_glow.emission = Color(1.0, 0.68, 0.24)
	_mat_dash_glow.emission_energy_multiplier = 1.4

	heater_glow_mat = StandardMaterial3D.new()
	heater_glow_mat.albedo_color = Color(1.0, 0.42, 0.12)
	heater_glow_mat.emission_enabled = true
	heater_glow_mat.emission = Color(1.0, 0.36, 0.06)
	heater_glow_mat.emission_energy_multiplier = 1.8

	_mat_rim = StandardMaterial3D.new()
	_mat_rim.albedo_color = Color(0.64, 0.68, 0.72)
	if metal_nor:
		_mat_rim.normal_enabled = true
		_mat_rim.normal_texture = metal_nor
	_mat_rim.metallic = 0.78
	_mat_rim.roughness = 0.36

	_mat_dark_metal = StandardMaterial3D.new()
	_mat_dark_metal.albedo_color = Color(0.16, 0.18, 0.21)
	if metal_nor:
		_mat_dark_metal.normal_enabled = true
		_mat_dark_metal.normal_texture = metal_nor
	_mat_dark_metal.metallic = 0.68
	_mat_dark_metal.roughness = 0.48
	_mat_dark_metal.uv1_triplanar = true

	_mat_int_wall = StandardMaterial3D.new()
	_mat_int_wall.albedo_color = Color(0.22, 0.26, 0.31) # Heavy battleship gunmetal steel bulkheads!
	if metal_nor:
		_mat_int_wall.normal_enabled = true
		_mat_int_wall.normal_texture = metal_nor
		_mat_int_wall.normal_scale = 0.65
	if metal_rough:
		_mat_int_wall.roughness_texture = metal_rough
	_mat_int_wall.metallic = 0.68
	_mat_int_wall.roughness = 0.46
	_mat_int_wall.uv1_triplanar = true
	_mat_int_wall.uv1_scale = Vector3(0.55, 0.55, 0.55)

	_mat_int_floor = StandardMaterial3D.new()
	_mat_int_floor.albedo_color = Color(0.16, 0.19, 0.23) # Industrial steel diamond-plate deck floor!
	if metal_nor:
		_mat_int_floor.normal_enabled = true
		_mat_int_floor.normal_texture = metal_nor
		_mat_int_floor.normal_scale = 0.90
	if metal_rough:
		_mat_int_floor.roughness_texture = metal_rough
	_mat_int_floor.metallic = 0.74
	_mat_int_floor.roughness = 0.44
	_mat_int_floor.uv1_triplanar = true
	_mat_int_floor.uv1_scale = Vector3(0.65, 0.65, 0.65)

	_mat_rib_steel = StandardMaterial3D.new()
	_mat_rib_steel.albedo_color = Color(0.11, 0.13, 0.16) # Heavy dark structural steel hull I-beam ribs!
	if metal_nor:
		_mat_rib_steel.normal_enabled = true
		_mat_rib_steel.normal_texture = metal_nor
	_mat_rib_steel.metallic = 0.82
	_mat_rib_steel.roughness = 0.36
	_mat_rib_steel.uv1_triplanar = true

	_mat_copper_pipe = StandardMaterial3D.new()
	_mat_copper_pipe.albedo_color = Color(0.76, 0.44, 0.24) # Brushed copper coolant & steam pipes!
	_mat_copper_pipe.metallic = 0.88
	_mat_copper_pipe.roughness = 0.26

	_mat_valve_red = StandardMaterial3D.new()
	_mat_valve_red.albedo_color = Color(0.78, 0.14, 0.12) # Red industrial valve wheels & lock levers!
	_mat_valve_red.metallic = 0.42
	_mat_valve_red.roughness = 0.36

	_mat_int_green = StandardMaterial3D.new()
	_mat_int_green.albedo_color = Color(0.16, 0.34, 0.26) # Heavy military diesel-machinery enamel!
	if metal_nor:
		_mat_int_green.normal_enabled = true
		_mat_int_green.normal_texture = metal_nor
	_mat_int_green.metallic = 0.58
	_mat_int_green.roughness = 0.42

	_mat_int_wood = StandardMaterial3D.new()
	if wood_diff: _mat_int_wood.albedo_texture = wood_diff
	if wood_nor:
		_mat_int_wood.normal_enabled = true
		_mat_int_wood.normal_texture = wood_nor
	_mat_int_wood.albedo_color = Color(0.54, 0.40, 0.30) # Oiled dark walnut accent trim only!
	_mat_int_wood.roughness = 0.58
	_mat_int_wood.uv1_triplanar = true
	_mat_int_wood.uv1_scale = Vector3(0.45, 0.45, 0.45)

	_mat_door_steel = StandardMaterial3D.new()
	_mat_door_steel.albedo_color = Color(0.28, 0.33, 0.39) # Submarine-style armored bulkhead hatch steel!
	if metal_nor:
		_mat_door_steel.normal_enabled = true
		_mat_door_steel.normal_texture = metal_nor
		_mat_door_steel.normal_scale = 0.75
	_mat_door_steel.metallic = 0.74
	_mat_door_steel.roughness = 0.38
	_mat_door_steel.uv1_triplanar = true

	_mat_int_rug = StandardMaterial3D.new()
	_mat_int_rug.albedo_color = Color(0.11, 0.13, 0.15) # Heavy ribbed black anti-slip rubber walkway mat!
	if metal_nor:
		_mat_int_rug.normal_enabled = true
		_mat_int_rug.normal_texture = metal_nor
		_mat_int_rug.normal_scale = 0.95
	_mat_int_rug.roughness = 0.92
	_mat_int_rug.uv1_triplanar = true
	_mat_int_rug.uv1_scale = Vector3(1.2, 1.2, 1.2)

	_mat_led_cyan = StandardMaterial3D.new()
	_mat_led_cyan.albedo_color = Color(0.18, 0.94, 1.0)
	_mat_led_cyan.emission_enabled = true
	_mat_led_cyan.emission = Color(0.10, 0.86, 1.0)
	_mat_led_cyan.emission_energy_multiplier = 2.4

	_mat_led_amber = StandardMaterial3D.new()
	_mat_led_amber.albedo_color = Color(1.0, 0.74, 0.16)
	_mat_led_amber.emission_enabled = true
	_mat_led_amber.emission = Color(1.0, 0.62, 0.10)
	_mat_led_amber.emission_energy_multiplier = 2.2

	_mat_led_green = StandardMaterial3D.new()
	_mat_led_green.albedo_color = Color(0.22, 0.98, 0.56)
	_mat_led_green.emission_enabled = true
	_mat_led_green.emission = Color(0.12, 0.92, 0.46)
	_mat_led_green.emission_energy_multiplier = 2.4

	_mat_led_red = StandardMaterial3D.new()
	_mat_led_red.albedo_color = Color(1.0, 0.24, 0.20)
	_mat_led_red.emission_enabled = true
	_mat_led_red.emission = Color(1.0, 0.16, 0.12)
	_mat_led_red.emission_energy_multiplier = 2.4

	_mat_int_bunk = StandardMaterial3D.new()
	_mat_int_bunk.albedo_color = Color(0.64, 0.34, 0.28)
	if leather_nor:
		_mat_int_bunk.normal_enabled = true
		_mat_int_bunk.normal_texture = leather_nor
		_mat_int_bunk.normal_scale = 0.45
	_mat_int_bunk.roughness = 0.90

	_mat_int_sofa = StandardMaterial3D.new()
	if leather_diff: _mat_int_sofa.albedo_texture = leather_diff
	if leather_nor:
		_mat_int_sofa.normal_enabled = true
		_mat_int_sofa.normal_texture = leather_nor
	if leather_rough: _mat_int_sofa.roughness_texture = leather_rough
	_mat_int_sofa.uv1_triplanar = true

	_mat_int_white = StandardMaterial3D.new()
	_mat_int_white.albedo_color = Color(0.84, 0.85, 0.82)
	if metal_nor:
		_mat_int_white.normal_enabled = true
		_mat_int_white.normal_texture = metal_nor
		_mat_int_white.normal_scale = 0.22
	_mat_int_white.roughness = 0.46

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 20
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _spawn_gltf(parent: Node3D, path: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> Node3D:
	var ps: PackedScene = load(path)
	if not ps:
		return null
	var inst: Node3D = ps.instantiate()
	inst.position = pos
	inst.rotation_degrees = rot_deg
	inst.scale = scl
	parent.add_child(inst)
	return inst

func _apply_pbr_to_curved_shell(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh and mi.mesh.get_surface_count() >= 1:
			mi.set_surface_override_material(0, _mat_hull_red)
		if mi.mesh and mi.mesh.get_surface_count() >= 2:
			mi.set_surface_override_material(1, _mat_yellow)
	for c in node.get_children():
		_apply_pbr_to_curved_shell(c)

func _add_room_sign(txt: String, pos: Vector3, yaw_deg: float, px_sz: float = 0.0052) -> void:
	var lb := Label3D.new()
	lb.text = txt
	lb.font = load("res://assets/fonts/ui_bold.ttf")
	lb.font_size = 24
	lb.pixel_size = px_sz
	lb.modulate = Color(1.0, 0.88, 0.42)
	lb.outline_size = 6
	lb.outline_modulate = Color(0.04, 0.06, 0.10)
	lb.double_sided = false
	lb.position = pos
	lb.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	visual_root.add_child(lb)

func _add_mech_panel(pos: Vector3, rot_y_deg: float, screen_mat: StandardMaterial3D, has_valve: bool = true) -> void:
	# Wall-mounted industrial telemetry / breaker / pressure control box with glowing buttons & gauges!
	var p := Node3D.new()
	p.position = pos
	p.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	visual_root.add_child(p)
	# Steel armored box chassis + yellow safety stripe top
	_add_box(p, Vector3(0.86, 0.92, 0.14), Vector3(0.0, 0.0, 0.0), _mat_rib_steel)
	_add_box(p, Vector3(0.82, 0.05, 0.15), Vector3(0.0, 0.43, 0.01), _mat_yellow)
	# Recessed backlit telemetry display screen
	_add_box(p, Vector3(0.42, 0.24, 0.03), Vector3(-0.16, 0.22, 0.075), screen_mat)
	# Twin circular analog pressure gauges with white dial faces
	for gx: float in [0.18, 0.34]:
		_add_cyl(p, 0.075, 0.04, Vector3(gx, 0.24, 0.075), _mat_rim, Vector3(90, 0, 0))
		_add_cyl(p, 0.058, 0.045, Vector3(gx, 0.24, 0.080), _mat_int_white, Vector3(90, 0, 0))
		_add_box(p, Vector3(0.012, 0.05, 0.02), Vector3(gx + 0.01, 0.25, 0.10), _mat_valve_red, Vector3(0, 0, -28))
	# 2 rows x 4 illuminated mechanical push-buttons & circuit breakers!
	var leds: Array[StandardMaterial3D] = [_mat_led_green, _mat_led_cyan, _mat_led_amber, _mat_led_red]
	for r in range(2):
		for c in range(4):
			var lx := -0.28 + c * 0.14
			var ly := -0.04 - r * 0.12
			_add_box(p, Vector3(0.075, 0.045, 0.045), Vector3(lx, ly, 0.075), leds[(r * 2 + c) % 4])
	# Heavy mechanical toggle levers + optional red pressure shutoff wheel
	for lx: float in [-0.24, -0.08, 0.08]:
		_add_cyl(p, 0.014, 0.11, Vector3(lx, -0.32, 0.085), _mat_rim, Vector3(38, 0, 0))
	if has_valve:
		_add_cyl(p, 0.12, 0.03, Vector3(0.28, -0.22, 0.12), _mat_valve_red, Vector3(90, 0, 0))
		_add_cyl(p, 0.035, 0.09, Vector3(0.28, -0.22, 0.08), _mat_rim, Vector3(90, 0, 0))
		_add_box(p, Vector3(0.22, 0.022, 0.022), Vector3(0.28, -0.22, 0.135), _mat_valve_red)
		_add_box(p, Vector3(0.022, 0.22, 0.022), Vector3(0.28, -0.22, 0.135), _mat_valve_red)

func _add_hull_rib(deck: int, rz: float) -> void:
	# Heavy riveted steel structural hull frame arching across walls & ceiling!
	var fy := DECK1_Y if deck == 1 else DECK2_Y
	var ceil_y := 3.66 if deck == 1 else 6.26
	var h := ceil_y - fy
	_add_box(visual_root, Vector3(0.14, h, 0.16), Vector3(-2.30, fy + h * 0.5, rz), _mat_rib_steel)
	# The boarding doorway is on the right side of deck 1 (z -0.7 to 0.9): no post there.
	var in_doorway := deck == 1 and rz > -0.8 and rz < 1.0
	if not in_doorway:
		_add_box(visual_root, Vector3(0.14, h, 0.16), Vector3(2.30, fy + h * 0.5, rz), _mat_rib_steel)
	_add_box(visual_root, Vector3(4.68, 0.14, 0.18), Vector3(0.0, ceil_y - 0.05, rz), _mat_rib_steel)
	# Diagonal corner gusset braces
	_add_box(visual_root, Vector3(0.42, 0.12, 0.14), Vector3(-2.12, ceil_y - 0.24, rz), _mat_rib_steel, Vector3(0, 0, 42))
	_add_box(visual_root, Vector3(0.42, 0.12, 0.14), Vector3(2.12, ceil_y - 0.24, rz), _mat_rib_steel, Vector3(0, 0, -42))

func _add_pressure_tank(pos: Vector3, tank_mat: Material) -> void:
	_add_cyl(visual_root, 0.22, 1.15, pos + Vector3(0, 0.58, 0), tank_mat)
	_add_cyl(visual_root, 0.24, 0.07, pos + Vector3(0, 0.30, 0), _mat_rib_steel)
	_add_cyl(visual_root, 0.24, 0.07, pos + Vector3(0, 0.88, 0), _mat_rib_steel)
	_add_cyl(visual_root, 0.07, 0.18, pos + Vector3(0, 1.22, 0), _mat_copper_pipe)
	_add_cyl(visual_root, 0.11, 0.03, pos + Vector3(0, 1.32, 0), _mat_valve_red)

func _add_partition_with_door(door_id: String, door_name: String, deck: int, bz: float, fwd_sign: String, back_sign: String, door_x: float = 0.0) -> void:
	var floor_y := DECK1_Y if deck == 1 else DECK2_Y
	var wall_h := 2.45
	var door_w := 1.18
	var door_h := 2.08

	# Heavy gunmetal steel bulkhead walls around the armored hatch doorway
	var left_edge := -2.35
	var right_edge := 2.35
	var d_left := door_x - door_w * 0.5
	var d_right := door_x + door_w * 0.5

	var lw := d_left - left_edge
	if lw > 0.08:
		_add_box(visual_root, Vector3(lw, wall_h, 0.14), Vector3(left_edge + lw * 0.5, floor_y + wall_h * 0.5, bz), _mat_int_wall)
		_add_box(visual_root, Vector3(lw, 0.10, 0.16), Vector3(left_edge + lw * 0.5, floor_y + 0.06, bz), _mat_rib_steel)
	var rw := right_edge - d_right
	if rw > 0.08:
		_add_box(visual_root, Vector3(rw, wall_h, 0.14), Vector3(d_right + rw * 0.5, floor_y + wall_h * 0.5, bz), _mat_int_wall)
		_add_box(visual_root, Vector3(rw, 0.10, 0.16), Vector3(d_right + rw * 0.5, floor_y + 0.06, bz), _mat_rib_steel)

	# Armored steel hatch frame collar, overhead lintel & yellow safety threshold strip!
	var hdr_h := wall_h - door_h
	_add_box(visual_root, Vector3(door_w + 0.16, hdr_h, 0.16), Vector3(door_x, floor_y + door_h + hdr_h * 0.5, bz), _mat_int_wall)
	_add_box(visual_root, Vector3(0.11, door_h, 0.20), Vector3(d_left, floor_y + door_h * 0.5, bz), _mat_rib_steel)
	_add_box(visual_root, Vector3(0.11, door_h, 0.20), Vector3(d_right, floor_y + door_h * 0.5, bz), _mat_rib_steel)
	_add_box(visual_root, Vector3(door_w + 0.16, 0.09, 0.20), Vector3(door_x, floor_y + door_h + 0.03, bz), _mat_rib_steel)
	_add_box(visual_root, Vector3(door_w, 0.045, 0.22), Vector3(door_x, floor_y + 0.02, bz), _mat_yellow) # Hazard floor threshold

	# Live door status indicator lamp (Green=Open, Red/Amber=Sealed) cleanly beside hatch frame!
	var led_mat := StandardMaterial3D.new()
	led_mat.albedo_color = Color(1.0, 0.35, 0.16)
	led_mat.emission_enabled = true
	led_mat.emission = Color(1.0, 0.26, 0.10)
	led_mat.emission_energy_multiplier = 2.4
	_add_box(visual_root, Vector3(0.14, 0.06, 0.24), Vector3(d_right + 0.18, floor_y + door_h - 0.12, bz), led_mat)

	# Clean compact stenciled room nameplates (ZERO overlapping text!)
	_add_room_sign(fwd_sign, Vector3(door_x, floor_y + door_h + 0.21, bz + 0.11), 0.0, 0.0048)
	_add_room_sign(back_sign, Vector3(door_x, floor_y + door_h + 0.21, bz - 0.11), 180.0, 0.0048)

	# Submarine-Style Armored Steel Bulkhead Hatch Door with Circular Porthole & Red Locking Wheel!
	var pivot := Node3D.new()
	pivot.position = Vector3(d_left + 0.05, floor_y, bz)
	visual_root.add_child(pivot)
	var dw := door_w - 0.10
	var dh := door_h - 0.04
	_add_box(pivot, Vector3(dw, dh, 0.08), Vector3(dw * 0.5, dh * 0.5, 0.0), _mat_door_steel)
	# Heavy reinforcement cross-ribs on hatch face
	_add_box(pivot, Vector3(dw - 0.08, 0.08, 0.11), Vector3(dw * 0.5, 0.42, 0.0), _mat_rib_steel)
	_add_box(pivot, Vector3(dw - 0.08, 0.08, 0.11), Vector3(dw * 0.5, 1.05, 0.0), _mat_rib_steel)
	_add_box(pivot, Vector3(dw - 0.10, 0.05, 0.11), Vector3(dw * 0.5, 0.14, 0.0), _mat_yellow) # Safety bottom bar
	# Circular Armored Porthole Viewport
	_add_cyl(pivot, 0.25, 0.12, Vector3(dw * 0.5, 1.54, 0.0), _mat_rib_steel, Vector3(90, 0, 0))
	_add_cyl(pivot, 0.19, 0.13, Vector3(dw * 0.5, 1.54, 0.0), _mat_glass, Vector3(90, 0, 0))
	# Red Mechanical Handwheel Lock mounted on BOTH sides of bulkhead hatch!
	for z_side: float in [-0.09, 0.09]:
		_add_cyl(pivot, 0.13, 0.028, Vector3(dw - 0.24, 1.05, z_side), _mat_valve_red, Vector3(90, 0, 0))
		_add_box(pivot, Vector3(0.24, 0.024, 0.026), Vector3(dw - 0.24, 1.05, z_side), _mat_valve_red)
		_add_box(pivot, Vector3(0.024, 0.24, 0.026), Vector3(dw - 0.24, 1.05, z_side), _mat_valve_red)
		_add_cyl(pivot, 0.038, 0.08, Vector3(dw - 0.24, 1.05, z_side * 0.5), _mat_rim, Vector3(90, 0, 0))
	# Forged Steel Door Hinges
	for hy: float in [0.42, 1.62]:
		_add_cyl(pivot, 0.036, 0.18, Vector3(0.01, hy, 0.05), _mat_rib_steel)

	interior_doors.append({
		"id": door_id,
		"name": door_name,
		"deck": deck,
		"z": bz,
		"x_center": door_x,
		"half_w": door_w * 0.5,
		"pos": Vector3(door_x, floor_y + 1.1, bz),
		"pivot": pivot,
		"led_mat": led_mat,
		"open": false,
		"angle": 0.0
	})

func _add_solid_box(deck: int, min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	interior_box_colliders.append({"deck": deck, "min_x": min_x, "max_x": max_x, "min_z": min_z, "max_z": max_z})

func _build_double_decker_hull_and_rooms() -> void:
	interior_doors.clear()
	interior_box_colliders.clear()
	interior_circle_colliders.clear()
	interior_interactables.clear()

	# Mount sculpted smooth curved prow, curved rear tail cowl, semicircular wheel arches & upper roof fairings!
	var shell_node := _spawn_gltf(visual_root, "res://assets/models/cruiser/cruiser_curved_shell.glb", Vector3.ZERO)
	if shell_node:
		_apply_pbr_to_curved_shell(shell_node)

	# ==============================================================
	# LOWER DECK (ชั้น 1: floor y = 1.28, ceiling y = 3.74, z = -6.0 .. +9.7)
	# ==============================================================
	_add_box(visual_root, Vector3(5.0, 0.30, 16.8), Vector3(0.0, 1.10, 1.45), _mat_hull_red)
	_add_box(visual_root, Vector3(4.65, 0.08, 15.6), Vector3(0.0, 1.26, 1.85), _mat_int_floor)
	_add_box(visual_root, Vector3(1.12, 0.02, 12.2), Vector3(0.10, 1.31, 2.2), _mat_int_rug) # Deck 1 runner rug
	# Closed Front Lower Engine Bulkhead & Rear Hull Wall (z = +9.68, behind spare tires!)
	_add_box(visual_root, Vector3(4.85, 2.55, 0.25), Vector3(0.0, 2.55, -6.10), _mat_hull_red)
	_add_box(visual_root, Vector3(4.95, 2.65, 0.28), Vector3(0.0, 2.55, 9.72), _mat_hull_red)

	# Lower Deck Left Wall (-X = -2.45) + Armored Steel Interior Liner + Yellow Stripe + Windows
	_add_box(visual_root, Vector3(0.24, 1.15, 16.2), Vector3(-2.45, 1.82, 1.6), _mat_hull_red)
	_add_box(visual_root, Vector3(0.08, 1.08, 15.2), Vector3(-2.30, 1.82, 1.8), _mat_int_wall)
	_add_box(visual_root, Vector3(0.28, 0.26, 16.4), Vector3(-2.46, 1.95, 1.6), _mat_yellow)
	_add_box(visual_root, Vector3(0.24, 0.56, 16.2), Vector3(-2.45, 3.55, 1.6), _mat_hull_red)
	for mz: float in [-5.8, -2.38, 1.25, 4.10, 6.85, 9.55]:
		_add_box(visual_root, Vector3(0.26, 1.15, 0.50), Vector3(-2.45, 2.85, mz), _mat_hull_red)
	_add_box(visual_root, Vector3(0.08, 1.05, 15.0), Vector3(-2.45, 2.85, 1.8), _mat_glass)

	# Lower Deck Right Wall (+X = +2.45) with Exterior Entry Doorway at z in [-0.7, +0.9]
	_add_box(visual_root, Vector3(0.24, 1.15, 6.0), Vector3(2.45, 1.82, -3.7), _mat_hull_red)
	_add_box(visual_root, Vector3(0.08, 1.08, 5.2), Vector3(2.30, 1.82, -3.5), _mat_int_wall)
	_add_box(visual_root, Vector3(0.28, 0.26, 6.0), Vector3(2.46, 1.95, -3.7), _mat_yellow)
	_add_box(visual_root, Vector3(0.24, 0.56, 6.0), Vector3(2.45, 3.55, -3.7), _mat_hull_red)
	_add_box(visual_root, Vector3(0.26, 1.15, 0.50), Vector3(2.45, 2.85, -5.8), _mat_hull_red)
	_add_box(visual_root, Vector3(0.26, 1.15, 0.50), Vector3(2.45, 2.85, -2.38), _mat_hull_red)
	_add_box(visual_root, Vector3(0.08, 1.05, 5.0), Vector3(2.45, 2.85, -3.5), _mat_glass)

	_add_box(visual_root, Vector3(0.24, 1.15, 8.9), Vector3(2.45, 1.82, 5.35), _mat_hull_red)
	_add_box(visual_root, Vector3(0.08, 1.08, 8.5), Vector3(2.30, 1.82, 5.35), _mat_int_wall)
	_add_box(visual_root, Vector3(0.28, 0.26, 8.9), Vector3(2.46, 1.95, 5.35), _mat_yellow)
	_add_box(visual_root, Vector3(0.24, 0.56, 8.9), Vector3(2.45, 3.55, 5.35), _mat_hull_red)
	for mz: float in [1.25, 4.10, 6.85, 9.55]:
		_add_box(visual_root, Vector3(0.26, 1.15, 0.50), Vector3(2.45, 2.85, mz), _mat_hull_red)
	_add_box(visual_root, Vector3(0.08, 1.05, 8.3), Vector3(2.45, 2.85, 5.4), _mat_glass)

	# Exterior Entry Airlock Frame, Steel Steps & Animated Armored Hatch
	_add_box(visual_root, Vector3(0.28, 0.56, 1.65), Vector3(2.45, 3.55, 0.1), _mat_hull_red)
	_add_box(visual_root, Vector3(0.55, 0.12, 1.5), Vector3(2.85, 0.85, 0.1), _mat_dark_metal)
	_add_box(visual_root, Vector3(0.55, 0.12, 1.5), Vector3(3.15, 0.45, 0.1), _mat_dark_metal)
	_add_room_sign("AIRLOCK • ประตูขึ้นรถ", Vector3(2.68, 3.55, 0.1), 90.0, 0.0062)

	door_pivot = Node3D.new()
	door_pivot.position = Vector3(2.48, 1.25, -0.68)
	visual_root.add_child(door_pivot)
	_add_box(door_pivot, Vector3(0.16, 2.02, 1.56), Vector3(0.0, 1.01, 0.78), _mat_hull_red)
	_add_box(door_pivot, Vector3(0.20, 0.26, 1.58), Vector3(0.0, 0.70, 0.78), _mat_yellow)
	_add_box(door_pivot, Vector3(0.18, 0.65, 0.76), Vector3(0.0, 1.48, 0.78), _mat_glass_ext)
	_add_cyl(door_pivot, 0.16, 0.04, Vector3(-0.11, 1.02, 1.28), _mat_valve_red, Vector3(0, 0, 90))
	_add_box(door_pivot, Vector3(0.28, 0.14, 0.26), Vector3(0.04, 0.98, 1.38), _mat_rim)

	# ==============================================================
	# UPPER DECK FLOOR & STAIRWELL CUTOUT (ชั้น 2: floor y = 3.85, ceiling y = 6.32)
	# ==============================================================
	_add_box(visual_root, Vector3(4.85, 0.18, 5.25), Vector3(0.0, 3.76, -4.98), _mat_int_floor)
	_add_box(visual_root, Vector3(3.20, 0.18, 3.40), Vector3(0.82, 3.76, -0.65), _mat_int_floor)
	_add_box(visual_root, Vector3(4.85, 0.18, 7.40), Vector3(0.0, 3.76, 4.75), _mat_int_floor)
	_add_box(visual_root, Vector3(4.95, 0.22, 1.35), Vector3(0.0, 3.82, 9.10), _mat_hull_red)
	# Ribbed dark industrial rubber runner mat on Upper Deck!
	_add_box(visual_root, Vector3(1.05, 0.02, 7.2), Vector3(0.25, 3.87, 3.8), _mat_int_rug)

	# === INDUSTRIAL STEEL COMPANIONWAY STAIRCASE (Deck 1 y=1.28 -> Deck 2 y=3.85) ===
	var num_steps := 10
	for si in range(num_steps):
		var t := (float(si) + 0.5) / float(num_steps)
		var sy := lerpf(DECK1_Y, DECK2_Y, t)
		var sz := lerpf(0.95, -2.25, t)
		# Dark forged steel tread + safety-yellow anti-slip front nose strip!
		_add_box(visual_root, Vector3(1.16, 0.09, 0.34), Vector3(-1.42, sy - 0.04, sz), _mat_rib_steel)
		_add_box(visual_root, Vector3(1.14, 0.03, 0.045), Vector3(-1.42, sy + 0.005, sz + 0.16), _mat_yellow)
	# Twin heavy sloped steel I-beam stringer rails along both sides of stairs!
	for sx: float in [-1.98, -0.86]:
		_add_box(visual_root, Vector3(0.08, 0.22, 4.15), Vector3(sx, 2.50, -0.65), _mat_rib_steel, Vector3(38.8, 0, 0))
	# Industrial tubular yellow safety handrails along stairwell on Upper Deck!
	_add_box(visual_root, Vector3(0.06, 0.06, 3.30), Vector3(-0.78, DECK2_Y + 0.94, -0.55), _mat_yellow)
	_add_box(visual_root, Vector3(0.045, 0.045, 3.30), Vector3(-0.78, DECK2_Y + 0.50, -0.55), _mat_dark_metal)
	for pz: float in [-2.15, -1.10, 0.0, 1.05]:
		_add_cyl(visual_root, 0.035, 0.94, Vector3(-0.78, DECK2_Y + 0.47, pz), _mat_dark_metal)
	_add_box(visual_root, Vector3(1.50, 0.06, 0.06), Vector3(-1.52, DECK2_Y + 0.94, 1.05), _mat_yellow)
	# Compact Staircase Metal Signs positioned cleanly AWAY from door signs (ZERO overlap!)
	_add_room_sign("▲ DECK 2 • ชั้น 2", Vector3(-1.42, DECK1_Y + 1.85, 0.85), 0.0, 0.0046)
	_add_room_sign("▼ DECK 1 • ชั้น 1", Vector3(-1.42, DECK2_Y + 1.35, -2.28), 180.0, 0.0046)
	# Under-stair Industrial Steel Guard Rail & Hydraulic Pump Manifold on Deck 1!
	_add_box(visual_root, Vector3(0.06, 0.06, 2.55), Vector3(-0.78, DECK1_Y + 0.90, -1.02), _mat_yellow)
	_add_box(visual_root, Vector3(0.05, 0.05, 2.55), Vector3(-0.78, DECK1_Y + 0.46, -1.02), _mat_rib_steel)
	for spz: float in [-2.22, -1.40, -0.58, 0.22]:
		_add_cyl(visual_root, 0.035, 0.92, Vector3(-0.78, DECK1_Y + 0.46, spz), _mat_rib_steel)
	_add_pressure_tank(Vector3(-1.48, DECK1_Y, -1.55), _mat_int_green)
	_add_pressure_tank(Vector3(-1.48, DECK1_Y, -0.95), _mat_int_green)
	_add_solid_box(1, -2.35, -0.78, -2.30, 0.35)
	_add_solid_box(2, -0.92, -0.68, -2.10, 1.15)
	_add_solid_box(2, -2.35, -0.78, 0.95, 1.20)

	# === UPPER DECK EXTERIOR WALLS, ARMORED INTERIOR LINERS & STRUCTURAL RIBS ===
	for side: float in [-1.0, 1.0]:
		var wx: float = side * 2.42
		_add_box(visual_root, Vector3(0.22, 0.95, 16.0), Vector3(wx, DECK2_Y + 0.48, 0.45), _mat_hull_red)
		_add_box(visual_root, Vector3(0.08, 0.90, 15.4), Vector3(side * 2.28, DECK2_Y + 0.48, 0.45), _mat_int_wall)
		_add_box(visual_root, Vector3(0.26, 0.14, 16.1), Vector3(side * 2.44, DECK2_Y + 0.20, 0.45), _mat_int_white)
		_add_box(visual_root, Vector3(0.22, 0.48, 16.0), Vector3(wx, DECK2_Y + 2.24, 0.45), _mat_hull_red)
		for mz: float in [-7.4, -3.85, -1.2, 1.25, 4.85, 8.25]:
			_add_box(visual_root, Vector3(0.24, 1.15, 0.48), Vector3(wx, DECK2_Y + 1.48, mz), _mat_hull_red)
		_add_box(visual_root, Vector3(0.08, 1.12, 15.2), Vector3(wx, DECK2_Y + 1.48, 0.45), _mat_glass)

	# Upper Deck Rear Observation Wall (z = +8.40) with Armored Frame & Panoramic Window!
	_add_box(visual_root, Vector3(4.85, 0.95, 0.24), Vector3(0.0, DECK2_Y + 0.48, 8.40), _mat_hull_red)
	_add_box(visual_root, Vector3(4.65, 0.90, 0.08), Vector3(0.0, DECK2_Y + 0.48, 8.26), _mat_int_wall)
	_add_box(visual_root, Vector3(4.85, 0.48, 0.24), Vector3(0.0, DECK2_Y + 2.24, 8.40), _mat_hull_red)
	_add_box(visual_root, Vector3(4.55, 1.05, 0.08), Vector3(0.0, DECK2_Y + 1.48, 8.40), _mat_glass)

	# Upper Deck Armored Steel Roof + Structural Hull Ribs & Overhead Copper Pipe Runs on BOTH Decks!
	_add_box(visual_root, Vector3(4.95, 0.24, 16.2), Vector3(0.0, 6.38, 0.40), _mat_hull_red)
	_add_box(visual_root, Vector3(4.65, 0.08, 15.6), Vector3(0.0, 6.26, 0.40), _mat_int_wall)
	for rz: float in [-5.2, -3.5, 0.1, 2.7, 5.4, 8.1]:
		_add_hull_rib(1, rz)
	for rz: float in [-5.5, -2.6, 0.1, 2.9, 6.4]:
		_add_hull_rib(2, rz)
	# Continuous Overhead Copper Coolant Pipes & Dark Armored Power Conduits running down BOTH Decks!
	for side: float in [-1.0, 1.0]:
		_add_cyl(visual_root, 0.045, 15.2, Vector3(side * 2.16, 3.46, 1.8), _mat_copper_pipe, Vector3(90, 0, 0))
		_add_cyl(visual_root, 0.032, 15.2, Vector3(side * 2.16, 3.34, 1.8), _mat_rib_steel, Vector3(90, 0, 0))
		_add_cyl(visual_root, 0.045, 15.2, Vector3(side * 2.14, 6.06, 0.4), _mat_copper_pipe, Vector3(90, 0, 0))
		_add_cyl(visual_root, 0.032, 15.2, Vector3(side * 2.14, 5.94, 0.4), _mat_rib_steel, Vector3(90, 0, 0))

	# 3 Iconic Front Panoramic Clear Windshields on Upper Deck Cockpit (z = -7.65)!
	for px in [-2.35, -0.82, 0.82, 2.35]:
		_add_box(visual_root, Vector3(0.22, 2.05, 0.25), Vector3(px, DECK2_Y + 1.45, -7.62), _mat_hull_red, Vector3(-12, 0, 0))
	_add_box(visual_root, Vector3(4.70, 1.85, 0.08), Vector3(0.0, DECK2_Y + 1.45, -7.62), _mat_glass, Vector3(-12, 0, 0))
	# White double speed stripes across cockpit brow
	_add_box(visual_root, Vector3(5.02, 0.09, 0.35), Vector3(0.0, DECK2_Y + 0.45, -7.82), _mat_int_white)
	_add_box(visual_root, Vector3(5.02, 0.07, 0.35), Vector3(0.0, DECK2_Y + 0.26, -7.82), _mat_int_white)

	# Roof Rails, Antenna, Twin Exhausts, Headlight Housings & Crimson Roof Beacon
	_add_box(visual_root, Vector3(0.08, 0.24, 14.5), Vector3(-2.15, 6.60, 0.6), _mat_dark_metal)
	_add_box(visual_root, Vector3(0.08, 0.24, 14.5), Vector3(2.15, 6.60, 0.6), _mat_dark_metal)
	_add_cyl(visual_root, 0.045, 2.8, Vector3(-1.85, 7.65, -3.2), _mat_rim)
	for ex in [-2.05, 2.05]:
		_add_cyl(visual_root, 0.11, 1.5, Vector3(ex, 6.85, -3.5), _mat_dark_metal)
	for hx in [-1.55, 1.55]:
		_add_cyl(visual_root, 0.26, 0.32, Vector3(hx, 2.15, -8.30), _mat_rim, Vector3(90, 0, 0))
		_add_cyl(visual_root, 0.20, 0.10, Vector3(hx, 2.15, -8.44), _mat_dash_glow, Vector3(90, 0, 0))
	var mat_beacon := StandardMaterial3D.new()
	mat_beacon.albedo_color = Color(1.0, 0.22, 0.12)
	mat_beacon.emission_enabled = true
	mat_beacon.emission = Color(1.0, 0.18, 0.08)
	mat_beacon.emission_energy_multiplier = 2.8
	_add_cyl(visual_root, 0.20, 0.30, Vector3(0.0, 6.65, -5.8), mat_beacon)

	# ==============================================================
	# 7 SWINGING INTERIOR ROOM DOORS (4 on Deck 1, 3 on Deck 2!)
	# ==============================================================
	# Deck 1 Doors (d1_engine placed at z=-2.38 completely past the staircase!)
	_add_partition_with_door("d1_engine",  "ประตูห้องเครื่องยนต์",   1, -2.38, "ห้องเครื่องยนต์ (ENGINE)", "โถงทางเข้า/บันได", 0.35)
	_add_partition_with_door("d1_galley",  "ประตูห้องครัวและอาหาร", 1, 1.25,  "โถงทางเข้า/บันได", "ห้องครัวและอาหาร (GALLEY)", 0.10)
	_add_partition_with_door("d1_medbay",  "ประตูห้องพยาบาล/แล็บ",  1, 4.10,  "ห้องครัวและอาหาร", "ห้องพยาบาลและแล็บ (MEDBAY)", 0.0)
	_add_partition_with_door("d1_cargo",   "ประตูห้องเก็บเสบียง",   1, 6.85,  "ห้องพยาบาลและแล็บ", "ห้องเก็บเสบียงและยางอะไหล่", 0.0)

	# Deck 2 Doors
	_add_partition_with_door("d2_cockpit", "ประตูห้องขับรถ",        2, -3.85, "ห้องขับรถ (COCKPIT)", "ห้องแผนที่และบันได", 0.0)
	_add_partition_with_door("d2_lounge",  "ประตูห้องนั่งเล่น",      2, 1.25,  "ห้องแผนที่และบันได", "ห้องนั่งเล่นชมแสงเหนือ", 0.20)
	_add_partition_with_door("d2_bunk",    "ประตูห้องนอนชั้นบน",     2, 4.85,  "ห้องนั่งเล่นชมแสงเหนือ", "ห้องนอนชั้นบน (BUNK)", 0.0)

	# ==============================================================
	# DECK 1 MECHANICAL EQUIPMENT, CONTROL PANELS & SOLID COLLIDERS
	# ==============================================================
	# Entry Airlock Pressurization & Cabin Power Panel right inside Entry Hall!
	_add_mech_panel(Vector3(1.62, DECK1_Y + 1.42, 1.14), 180.0, _mat_led_cyan, true)
	_add_mech_panel(Vector3(1.68, DECK1_Y + 1.42, -2.26), 0.0, _mat_led_amber, true)

	# 1A. Engine & Diesel-Electric Generator Bay (Deck 1, z = -5.8 .. -2.38)
	_add_box(visual_root, Vector3(1.18, 1.05, 2.65), Vector3(-1.55, DECK1_Y + 0.54, -4.15), _mat_int_green)
	for cz: float in [-5.0, -4.4, -3.8, -3.2]:
		_add_cyl(visual_root, 0.16, 0.34, Vector3(-1.55, DECK1_Y + 1.20, cz), _mat_rim)
		_add_cyl(visual_root, 0.055, 1.25, Vector3(-1.95, DECK1_Y + 1.75, cz), _mat_copper_pipe) # Vertical exhaust risers!
	_add_cyl(visual_root, 0.36, 0.26, Vector3(-1.55, DECK1_Y + 0.65, -2.75), _mat_rib_steel, Vector3(90, 0, 0)) # Flywheel housing
	_add_mech_panel(Vector3(0.0, DECK1_Y + 1.42, -5.92), 0.0, _mat_led_amber, true) # Main Engine Telemetry & Breaker Wall
	_add_solid_box(1, -2.25, -0.85, -5.55, -2.75)
	_spawn_gltf(visual_root, "res://assets/models/metal_tool_chest/metal_tool_chest.gltf", Vector3(1.65, DECK1_Y + 0.02, -3.95), Vector3(0, -90, 0), Vector3(1.18, 1.18, 1.18))
	_spawn_gltf(visual_root, "res://assets/models/metal_jerrycan/metal_jerrycan.gltf", Vector3(1.55, DECK1_Y + 0.02, -5.05), Vector3(0, -35, 0), Vector3(1.30, 1.30, 1.30))
	_add_solid_box(1, 1.05, 2.30, -5.45, -3.10)

	# 1B. Expedition Steel Galley & Mess Hall (Deck 1, z = +1.25 .. +4.10)
	_add_box(visual_root, Vector3(0.92, 0.90, 2.25), Vector3(-1.82, DECK1_Y + 0.45, 2.68), _mat_rib_steel)
	_add_box(visual_root, Vector3(0.96, 0.08, 2.28), Vector3(-1.82, DECK1_Y + 0.92, 2.68), _mat_rim) # Stainless steel galley worktop!
	_add_box(visual_root, Vector3(0.56, 0.54, 2.25), Vector3(-1.98, DECK1_Y + 1.92, 2.68), _mat_door_steel) # Steel overhead lockers
	_add_cyl(visual_root, 0.20, 0.22, Vector3(-1.62, DECK1_Y + 1.06, 2.55), _mat_dash_glow)
	_add_mech_panel(Vector3(1.58, DECK1_Y + 1.42, 1.36), 0.0, _mat_led_green, true) # Water-recycler & galley steam panel
	_add_solid_box(1, -2.35, -1.25, 1.45, 3.90)
	_spawn_gltf(visual_root, "res://assets/models/dining_table/dining_table.gltf", Vector3(1.55, DECK1_Y + 0.02, 2.68), Vector3(0, 90, 0), Vector3(0.62, 0.95, 0.68))
	_spawn_gltf(visual_root, "res://assets/models/dining_chair_02/dining_chair_02.gltf", Vector3(0.96, DECK1_Y + 0.02, 2.68), Vector3(0, 90, 0), Vector3(0.95, 0.95, 0.95))
	_add_solid_box(1, 0.85, 2.30, 2.00, 3.35)

	# 1C. Medbay & Cryo-Ice Core Science Lab (Deck 1, z = +4.10 .. +6.85)
	_add_box(visual_root, Vector3(0.88, 0.90, 2.05), Vector3(-1.80, DECK1_Y + 0.45, 5.48), _mat_rib_steel)
	_add_box(visual_root, Vector3(0.92, 0.06, 2.08), Vector3(-1.80, DECK1_Y + 0.91, 5.48), _mat_rim)
	var mat_ice_sample := StandardMaterial3D.new()
	mat_ice_sample.albedo_color = Color(0.25, 0.92, 1.0)
	mat_ice_sample.emission_enabled = true
	mat_ice_sample.emission = Color(0.18, 0.85, 1.0)
	mat_ice_sample.emission_energy_multiplier = 2.2
	for iz: float in [5.05, 5.48, 5.90]:
		_add_cyl(visual_root, 0.09, 0.54, Vector3(-1.68, DECK1_Y + 1.20, iz), mat_ice_sample)
		_add_cyl(visual_root, 0.12, 0.06, Vector3(-1.68, DECK1_Y + 1.48, iz), _mat_rib_steel)
	_add_mech_panel(Vector3(-1.55, DECK1_Y + 1.42, 4.22), 0.0, _mat_led_cyan, false) # Cryo-Lab & Biometric Scanner Console
	_add_pressure_tank(Vector3(1.88, DECK1_Y, 4.48), _mat_led_cyan) # Pressurized Medical O2 Tank!
	_add_solid_box(1, -2.35, -1.28, 4.35, 6.60)
	_add_box(visual_root, Vector3(0.82, 0.90, 1.65), Vector3(1.82, DECK1_Y + 0.45, 5.65), _mat_door_steel)
	_spawn_gltf(visual_root, "res://assets/models/medical_box/medical_box.gltf", Vector3(1.72, DECK1_Y + 0.92, 5.65), Vector3(0, -90, 0), Vector3(1.35, 1.35, 1.35))
	_add_solid_box(1, 1.30, 2.35, 4.35, 6.55)

	# 1D. Cargo Bay, Fuel Manifold & Hydraulic Spare Tire Hoist Bay (Deck 1, z = +6.85 .. +9.55)
	_add_box(visual_root, Vector3(3.8, 0.14, 0.18), Vector3(0.0, 3.55, 8.68), _mat_yellow) # Overhead yellow tire-hoist gantry I-beam!
	_add_cyl(visual_root, 0.035, 1.15, Vector3(0.0, 2.95, 8.68), _mat_rim) # Hoist winch cable
	_add_mech_panel(Vector3(-1.55, DECK1_Y + 1.42, 6.96), 0.0, _mat_led_amber, true) # Fuel Transfer Pump & Hydraulic Hoist Control!
	_spawn_gltf(visual_root, "res://assets/models/ammo_box/ammo_box.gltf", Vector3(-1.60, DECK1_Y + 0.02, 7.85), Vector3(0, 15, 0), Vector3(1.65, 1.65, 1.65))
	_spawn_gltf(visual_root, "res://assets/models/metal_jerrycan/metal_jerrycan.gltf", Vector3(-1.35, DECK1_Y + 0.02, 7.25), Vector3(0, 35, 0), Vector3(1.30, 1.30, 1.30))
	_add_solid_box(1, -2.35, -0.95, 7.05, 8.45)
	_spawn_gltf(visual_root, "res://assets/models/metal_jerrycan/metal_jerrycan.gltf", Vector3(1.55, DECK1_Y + 0.02, 7.55), Vector3(0, -20, 0), Vector3(1.30, 1.30, 1.30))
	_spawn_gltf(visual_root, "res://assets/models/ammo_box/ammo_box.gltf", Vector3(1.60, DECK1_Y + 0.02, 8.20), Vector3(0, -10, 0), Vector3(1.55, 1.55, 1.55))
	_add_solid_box(1, 1.00, 2.35, 7.20, 8.65)
	# 2 Giant Sculpted Spare Tires SEATED 100% INSIDE REAR BAY (z=8.68, scale=0.47 -> radius=0.70m, back edge=9.38 < 9.60 wall!)
	for ti in range(2):
		var st_holder := Node3D.new()
		st_holder.position = Vector3(0.0, DECK1_Y + 0.24 + ti * 0.46, 8.68)
		visual_root.add_child(st_holder)
		var w_inst := _spawn_gltf(st_holder, "res://assets/models/cruiser/cruiser_wheel.glb", Vector3.ZERO, Vector3(0, 0, 90), Vector3(0.47, 0.47, 0.47))
		if w_inst:
			spare_tire_meshes.append(w_inst)
	interior_circle_colliders.append({"deck": 1, "x": 0.0, "z": 8.68, "r": 1.04, "check_tires": true})

	# ==============================================================
	# DECK 2 MECHANICAL CONSOLES, FURNITURE & SOLID COLLIDERS
	# ==============================================================
	# 2A. Upper Futuristic Sci-Fi Command Cockpit (Deck 2, z = -7.5 .. -3.85)
	_build_scifi_cockpit_console(DECK2_Y)
	for cx: float in [0.0, 1.38]:
		_add_box(visual_root, Vector3(0.68, 0.14, 0.62), Vector3(cx, DECK2_Y + 0.48, -5.58), _mat_int_sofa)
		_add_box(visual_root, Vector3(0.68, 0.78, 0.14), Vector3(cx, DECK2_Y + 0.88, -5.28), _mat_int_sofa)
		_add_box(visual_root, Vector3(0.42, 0.20, 0.14), Vector3(cx, DECK2_Y + 1.34, -5.28), _mat_dark_metal)
		_add_cyl(visual_root, 0.09, 0.45, Vector3(cx, DECK2_Y + 0.24, -5.58), _mat_dark_metal)
	_add_solid_box(2, -2.35, 2.35, -7.60, -6.25)

	# 2B. Upper Navigation Chart Desk & Polar Telemetry Rack (Deck 2, z = -3.85 .. +1.25)
	_add_box(visual_root, Vector3(0.92, 0.85, 2.05), Vector3(1.76, DECK2_Y + 0.43, -1.65), _mat_rib_steel)
	_add_box(visual_root, Vector3(0.62, 0.03, 0.96), Vector3(1.68, DECK2_Y + 0.87, -1.65), _mat_led_cyan) # Backlit Tactical Radar Map!
	_spawn_gltf(visual_root, "res://assets/models/desk_lamp_arm_01/desk_lamp_arm_01.gltf", Vector3(1.88, DECK2_Y + 0.87, -1.05), Vector3(0, -120, 0), Vector3(1.0, 1.0, 1.0))
	_spawn_gltf(visual_root, "res://assets/models/boombox/boombox.gltf", Vector3(1.78, DECK2_Y + 0.87, -2.30), Vector3(0, -85, 0), Vector3(1.05, 1.05, 1.05))
	_add_mech_panel(Vector3(1.58, DECK2_Y + 1.42, -3.72), 0.0, _mat_led_cyan, false) # Satellite & Long-Range Radio Telemetry Rack
	_add_mech_panel(Vector3(1.58, DECK2_Y + 1.42, 1.12), 180.0, _mat_led_green, true) # Cabin Environmental Master Panel
	_add_solid_box(2, 1.22, 2.35, -2.75, -0.55)

	# 2C. Upper Panoramic Observation Lounge & Expedition Hearth Stove (Deck 2, z = +1.25 .. +4.85)
	_spawn_gltf(visual_root, "res://assets/models/mid_century_lounge_chair/mid_century_lounge_chair.gltf", Vector3(-1.52, DECK2_Y + 0.02, 2.30), Vector3(0, 68, 0), Vector3(1.05, 1.05, 1.05))
	_spawn_gltf(visual_root, "res://assets/models/mid_century_lounge_chair/mid_century_lounge_chair.gltf", Vector3(-1.52, DECK2_Y + 0.02, 3.65), Vector3(0, 112, 0), Vector3(1.05, 1.05, 1.05))
	_spawn_gltf(visual_root, "res://assets/models/coffee_table_round_01/coffee_table_round_01.gltf", Vector3(-0.72, DECK2_Y + 0.02, 2.98), Vector3.ZERO, Vector3(0.85, 0.85, 0.85))
	_add_solid_box(2, -2.35, -0.35, 1.85, 4.25)
	_spawn_gltf(visual_root, "res://assets/models/barrel_stove/barrel_stove.gltf", Vector3(1.62, DECK2_Y + 0.02, 2.60), Vector3(0, -100, 0), Vector3(1.05, 1.05, 1.05))
	# Vertical armored steel chimney flue pipe rising from stove straight through the steel ceiling!
	_add_cyl(visual_root, 0.11, 1.65, Vector3(1.62, DECK2_Y + 1.60, 2.60), _mat_rib_steel)
	_add_cyl(visual_root, 0.16, 0.08, Vector3(1.62, 6.20, 2.60), _mat_copper_pipe)
	_add_mech_panel(Vector3(1.55, DECK2_Y + 1.42, 4.72), 180.0, _mat_led_amber, true) # Thermal Distribution & Heater Valve Console!
	for lx: float in [1.45, 1.65, 1.85]:
		_add_cyl(visual_root, 0.08, 0.55, Vector3(lx, DECK2_Y + 0.10, 3.35), _mat_int_wood, Vector3(90, 10, 0))
	_add_solid_box(2, 1.15, 2.35, 2.05, 3.85)
	stove_fire_light = OmniLight3D.new()
	stove_fire_light.position = Vector3(1.25, DECK2_Y + 0.65, 2.65)
	stove_fire_light.light_color = Color(1.0, 0.48, 0.16)
	stove_fire_light.light_energy = 2.4
	stove_fire_light.omni_range = 6.5
	stove_fire_light.shadow_enabled = not GameState.is_web
	visual_root.add_child(stove_fire_light)

	# 2D. Upper Armored Crew Bunk Quarters & Life-Support Bay (Deck 2, z = +4.85 .. +8.25)
	_add_box(visual_root, Vector3(1.22, 0.10, 2.20), Vector3(-1.68, DECK2_Y + 0.28, 6.55), _mat_rib_steel) # Steel bunk frame
	_add_box(visual_root, Vector3(1.16, 0.20, 2.12), Vector3(-1.68, DECK2_Y + 0.42, 6.55), _mat_int_bunk)
	_add_box(visual_root, Vector3(0.65, 0.14, 0.42), Vector3(-1.68, DECK2_Y + 0.58, 5.75), _mat_int_white)
	_add_box(visual_root, Vector3(1.22, 0.10, 2.20), Vector3(-1.68, DECK2_Y + 1.28, 6.55), _mat_rib_steel)
	_add_box(visual_root, Vector3(1.16, 0.20, 2.12), Vector3(-1.68, DECK2_Y + 1.42, 6.55), _mat_int_bunk)
	_add_box(visual_root, Vector3(0.65, 0.14, 0.42), Vector3(-1.68, DECK2_Y + 1.58, 5.75), _mat_int_white)
	for post_z: float in [5.50, 7.60]:
		_add_cyl(visual_root, 0.05, 2.35, Vector3(-1.08, DECK2_Y + 1.18, post_z), _mat_rib_steel)
	_add_cyl(visual_root, 0.09, 0.18, Vector3(-2.15, DECK2_Y + 0.96, 5.75), _mat_dash_glow)
	_add_cyl(visual_root, 0.09, 0.18, Vector3(-2.15, DECK2_Y + 1.96, 5.75), _mat_dash_glow)
	_add_mech_panel(Vector3(1.55, DECK2_Y + 1.42, 4.98), 0.0, _mat_led_cyan, true) # Crew Cabin Life-Support & O2 Monitor!
	_add_solid_box(2, -2.35, -1.02, 5.38, 7.75)
	_spawn_gltf(visual_root, "res://assets/models/modern_wooden_cabinet/modern_wooden_cabinet.gltf", Vector3(1.74, DECK2_Y + 0.02, 6.55), Vector3(0, -90, 0), Vector3(0.85, 0.85, 0.85))
	_add_solid_box(2, 1.25, 2.35, 5.75, 7.45)

	# ==============================================================
	# WARM COZY PENDANT LAMPS ACROSS BOTH DECKS!
	# ==============================================================
	var is_web := GameState.is_web
	var lamp_defs := [
		# Deck 1 Lamps (Warm amber tungsten caged bulbs + cool cyan cryo-lab light contrasting dark gunmetal steel!)
		{"y": 3.62, "z": -3.7, "col": Color(1.0, 0.78, 0.44), "e": 2.25, "sh": false},
		{"y": 3.62, "z": -0.2, "col": Color(1.0, 0.82, 0.50), "e": 2.15, "sh": false},
		{"y": 3.62, "z": 2.65, "col": Color(1.0, 0.80, 0.48), "e": 2.35, "sh": not is_web},
		{"y": 3.62, "z": 5.45, "col": Color(0.76, 0.94, 1.0), "e": 2.15, "sh": false},
		{"y": 3.62, "z": 8.20, "col": Color(1.0, 0.78, 0.46), "e": 2.25, "sh": false},
		# Deck 2 Lamps
		{"y": 6.26, "z": -4.6, "col": Color(0.84, 0.94, 1.0), "e": 1.65, "sh": false},
		{"y": 6.20, "z": -1.6, "col": Color(1.0, 0.80, 0.48), "e": 2.20, "sh": false},
		{"y": 6.20, "z": 3.00, "col": Color(1.0, 0.74, 0.42), "e": 2.15, "sh": not is_web},
		{"y": 6.20, "z": 6.55, "col": Color(1.0, 0.74, 0.40), "e": 2.10, "sh": false},
	]
	for ld in lamp_defs:
		var ly: float = ld["y"]
		var lz: float = ld["z"]
		_spawn_gltf(visual_root, "res://assets/models/hanging_industrial_lamp/hanging_industrial_lamp.gltf", Vector3(0.15, ly, lz), Vector3.ZERO, Vector3(0.55, 0.55, 0.55))
		var cl := OmniLight3D.new()
		cl.position = Vector3(0.15, ly - 0.35, lz)
		cl.light_color = ld["col"]
		cl.light_energy = float(ld["e"])
		cl.omni_range = 5.4
		cl.shadow_enabled = bool(ld["sh"])
		visual_root.add_child(cl)
		cabin_lights.append(cl)

	# Register all 10 interior stations across Deck 1 & Deck 2!
	interior_interactables = [
		# Deck 1 Stations
		{"id": "cruiser_door_in", "deck": 1, "pos": Vector3(2.0, DECK1_Y + 0.8, 0.10),   "radius": 2.1},
		{"id": "workbench",       "deck": 1, "pos": Vector3(0.9, DECK1_Y + 0.8, -3.70),  "radius": 2.4},
		{"id": "galley",          "deck": 1, "pos": Vector3(-0.9, DECK1_Y + 0.8, 2.65),  "radius": 2.2},
		{"id": "medkit",          "deck": 1, "pos": Vector3(1.0, DECK1_Y + 0.8, 5.48),   "radius": 2.2},
		{"id": "storage",         "deck": 1, "pos": Vector3(-0.8, DECK1_Y + 0.8, 7.65),  "radius": 2.2},
		{"id": "spare_tire",      "deck": 1, "pos": Vector3(0.0, DECK1_Y + 0.8, 7.75),   "radius": 1.9},
		# Deck 2 Stations
		{"id": "drive_seat",      "deck": 2, "pos": Vector3(0.0, DECK2_Y + 0.8, -5.55),  "radius": 2.4},
		{"id": "radio_chart",     "deck": 2, "pos": Vector3(1.0, DECK2_Y + 0.8, -1.65),  "radius": 2.2},
		{"id": "heater",          "deck": 2, "pos": Vector3(1.0, DECK2_Y + 0.8, 2.65),   "radius": 2.2},
		{"id": "bunk",            "deck": 2, "pos": Vector3(-0.8, DECK2_Y + 0.8, 6.55),  "radius": 2.2},
	]

func _build_scifi_cockpit_console(base_y: float) -> void:
	var mat_console := StandardMaterial3D.new()
	mat_console.albedo_color = Color(0.09, 0.11, 0.14)
	mat_console.metallic = 0.72
	mat_console.roughness = 0.34

	var mat_cyan := StandardMaterial3D.new()
	mat_cyan.albedo_color = Color(0.16, 0.92, 1.0)
	mat_cyan.emission_enabled = true
	mat_cyan.emission = Color(0.12, 0.88, 1.0)
	mat_cyan.emission_energy_multiplier = 2.0

	var mat_emerald := StandardMaterial3D.new()
	mat_emerald.albedo_color = Color(0.20, 1.0, 0.62)
	mat_emerald.emission_enabled = true
	mat_emerald.emission = Color(0.16, 0.95, 0.56)
	mat_emerald.emission_energy_multiplier = 1.9

	var mat_amber := StandardMaterial3D.new()
	mat_amber.albedo_color = Color(1.0, 0.72, 0.16)
	mat_amber.emission_enabled = true
	mat_amber.emission = Color(1.0, 0.65, 0.12)
	mat_amber.emission_energy_multiplier = 1.9

	var mat_red_led := StandardMaterial3D.new()
	mat_red_led.albedo_color = Color(1.0, 0.22, 0.18)
	mat_red_led.emission_enabled = true
	mat_red_led.emission = Color(1.0, 0.18, 0.14)
	mat_red_led.emission_energy_multiplier = 2.2

	cockpit_led_mats = [mat_cyan, mat_emerald, mat_amber, mat_red_led]

	_add_box(visual_root, Vector3(4.35, 0.72, 0.92), Vector3(0.0, base_y + 0.38, -7.02), mat_console)
	_add_box(visual_root, Vector3(4.32, 0.14, 0.65), Vector3(0.0, base_y + 0.82, -7.08), mat_console, Vector3(24, 0, 0))
	_add_box(visual_root, Vector3(0.75, 0.72, 1.45), Vector3(-1.82, base_y + 0.44, -6.20), mat_console, Vector3(0, 18, 0))
	_add_box(visual_root, Vector3(0.75, 0.72, 1.45), Vector3(1.82, base_y + 0.44, -6.20), mat_console, Vector3(0, -18, 0))
	_add_box(visual_root, Vector3(4.28, 0.028, 0.04), Vector3(0.0, base_y + 0.75, -6.56), mat_cyan)

	var radar_vp := SubViewport.new()
	_radar_vp = radar_vp
	radar_vp.size = Vector2i(256 if GameState.is_web else 384, 256 if GameState.is_web else 384)
	radar_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	radar_vp.transparent_bg = false
	add_child(radar_vp)

	var radar_ctrl := RadarDisplay.new()
	radar_ctrl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	radar_ctrl.position = Vector2.ZERO
	radar_ctrl.size = Vector2(radar_vp.size.x, radar_vp.size.y)
	radar_vp.add_child(radar_ctrl)

	var mat_radar_screen := StandardMaterial3D.new()
	mat_radar_screen.albedo_texture = radar_vp.get_texture()
	mat_radar_screen.emission_enabled = true
	mat_radar_screen.emission_texture = radar_vp.get_texture()
	mat_radar_screen.emission_energy_multiplier = 1.45
	mat_radar_screen.roughness = 0.08
	mat_radar_screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_add_box(visual_root, Vector3(0.72, 0.56, 0.10), Vector3(0.0, base_y + 1.00, -6.92), mat_console, Vector3(-24, 0, 0))
	var radar_quad := MeshInstance3D.new()
	var rqm := QuadMesh.new()
	rqm.size = Vector2(0.64, 0.48)
	radar_quad.mesh = rqm
	radar_quad.material_override = mat_radar_screen
	radar_quad.position = Vector3(0.0, base_y + 1.01, -6.86)
	radar_quad.rotation_degrees = Vector3(-24, 0, 0)
	visual_root.add_child(radar_quad)

	var mat_left_scr := StandardMaterial3D.new()
	mat_left_scr.albedo_color = Color(0.04, 0.16, 0.22)
	mat_left_scr.emission_enabled = true
	mat_left_scr.emission = Color(0.10, 0.72, 0.92)
	mat_left_scr.emission_energy_multiplier = 1.15
	_add_box(visual_root, Vector3(0.92, 0.44, 0.09), Vector3(-1.02, base_y + 0.96, -6.86), mat_console, Vector3(-22, 16, 0))
	_add_box(visual_root, Vector3(0.84, 0.36, 0.04), Vector3(-1.00, base_y + 0.97, -6.82), mat_left_scr, Vector3(-22, 16, 0))
	for bi in range(4):
		_add_box(visual_root, Vector3(0.62 - bi * 0.08, 0.032, 0.02), Vector3(-1.02, base_y + 1.06 - bi * 0.065, -6.79), cockpit_led_mats[bi % 3], Vector3(-22, 16, 0))

	var mat_right_scr := StandardMaterial3D.new()
	mat_right_scr.albedo_color = Color(0.14, 0.10, 0.04)
	mat_right_scr.emission_enabled = true
	mat_right_scr.emission = Color(0.92, 0.58, 0.14)
	mat_right_scr.emission_energy_multiplier = 1.05
	_add_box(visual_root, Vector3(0.92, 0.44, 0.09), Vector3(1.02, base_y + 0.96, -6.86), mat_console, Vector3(-22, -16, 0))
	_add_box(visual_root, Vector3(0.84, 0.36, 0.04), Vector3(1.00, base_y + 0.97, -6.82), mat_right_scr, Vector3(-22, -16, 0))
	for bi in range(5):
		var bar_h := 0.08 + float((bi * 37) % 10) * 0.018
		_add_box(visual_root, Vector3(0.08, bar_h, 0.02), Vector3(0.76 + bi * 0.12, base_y + 0.91, -6.78), mat_emerald if bi < 3 else mat_amber, Vector3(-22, -16, 0))

	for row in range(2):
		for col in range(14):
			var bx := -1.55 + col * 0.24
			if absf(bx) < 0.24:
				continue
			var by := base_y + 0.78 + row * 0.06
			var bz := -6.66 - row * 0.10
			var m_led: StandardMaterial3D = cockpit_led_mats[(col + row * 2) % cockpit_led_mats.size()]
			_add_box(visual_root, Vector3(0.09, 0.032, 0.06), Vector3(bx, by, bz), m_led, Vector3(24, 0, 0))

	for s_i in range(6):
		_add_box(visual_root, Vector3(0.08, 0.03, 0.08), Vector3(-1.58, base_y + 0.82, -6.45 + s_i * 0.16), cockpit_led_mats[s_i % 4])
		_add_box(visual_root, Vector3(0.08, 0.03, 0.08), Vector3(1.58, base_y + 0.82, -6.45 + s_i * 0.16), cockpit_led_mats[(s_i + 1) % 4])
	for tx in [0.56, 0.68]:
		_add_cyl(visual_root, 0.022, 0.28, Vector3(tx, base_y + 0.88, -6.62), _mat_rim, Vector3(-18, 0, 0))
		_add_box(visual_root, Vector3(0.09, 0.055, 0.06), Vector3(tx, base_y + 1.01, -6.58), mat_amber)

	_add_box(visual_root, Vector3(3.4, 0.24, 0.55), Vector3(0.0, base_y + 2.30, -6.92), mat_console, Vector3(28, 0, 0))
	for oc in range(10):
		var ox := -1.25 + oc * 0.28
		_add_box(visual_root, Vector3(0.09, 0.03, 0.05), Vector3(ox, base_y + 2.20, -6.78), cockpit_led_mats[oc % 4], Vector3(28, 0, 0))

	steering_wheel_node = Node3D.new()
	steering_wheel_node.position = Vector3(0.0, base_y + 0.80, -6.38)
	steering_wheel_node.rotation_degrees = Vector3(22, 0, 0)
	visual_root.add_child(steering_wheel_node)
	_add_box(steering_wheel_node, Vector3(0.56, 0.065, 0.055), Vector3(0.0, -0.06, 0.0), mat_console)
	_add_box(steering_wheel_node, Vector3(0.075, 0.30, 0.06), Vector3(-0.27, 0.06, 0.0), mat_console, Vector3(0, 0, -8))
	_add_box(steering_wheel_node, Vector3(0.075, 0.30, 0.06), Vector3(0.27, 0.06, 0.0), mat_console, Vector3(0, 0, 8))
	_add_cyl(steering_wheel_node, 0.085, 0.06, Vector3(0.0, -0.04, 0.02), mat_cyan, Vector3(90, 0, 0))
	_add_box(steering_wheel_node, Vector3(0.05, 0.04, 0.07), Vector3(-0.26, 0.12, 0.02), mat_amber)
	_add_box(steering_wheel_node, Vector3(0.05, 0.04, 0.07), Vector3(0.26, 0.12, 0.02), mat_emerald)

func _build_exterior_details() -> void:
	# --- Rear face: the side players look at for most of the drive ---
	# Window mullions and frame
	for mx: float in [-2.28, -0.76, 0.76, 2.28]:
		_add_box(visual_root, Vector3(0.12, 1.10, 0.30), Vector3(mx, DECK2_Y + 1.48, 8.42), _mat_hull_red)
	# Cargo hatch with frame, hinges and handle
	_add_box(visual_root, Vector3(2.30, 1.95, 0.10), Vector3(-0.55, 2.62, 9.90), _mat_dark_metal)
	_add_box(visual_root, Vector3(2.12, 1.77, 0.12), Vector3(-0.55, 2.62, 9.93), _mat_hull_red)
	_add_box(visual_root, Vector3(0.06, 1.70, 0.14), Vector3(-0.55, 2.62, 9.95), _mat_dark_metal)
	for hx: float in [-1.52, 0.42]:
		for hy: float in [2.05, 3.15]:
			_add_box(visual_root, Vector3(0.30, 0.10, 0.18), Vector3(hx, hy, 9.95), _mat_rim)
	for hx: float in [-0.67, -0.43]:
		_add_box(visual_root, Vector3(0.05, 0.42, 0.10), Vector3(hx, 2.55, 10.03), _mat_rim)
	# Ladder up to the roof
	for lx: float in [1.35, 1.85]:
		_add_box(visual_root, Vector3(0.06, 2.55, 0.06), Vector3(lx, 2.75, 10.02), _mat_rim)
		_add_box(visual_root, Vector3(0.06, 2.75, 0.06), Vector3(lx, 5.25, 8.72), _mat_rim)
	for i in range(8):
		_add_box(visual_root, Vector3(0.50, 0.045, 0.05), Vector3(1.60, 1.70 + i * 0.32, 10.02), _mat_rim)
		_add_box(visual_root, Vector3(0.50, 0.045, 0.05), Vector3(1.60, 4.15 + i * 0.32, 8.72), _mat_rim)
	# Tail lights, bumper, tow hooks and mud flaps
	for side: float in [-1.0, 1.0]:
		_add_box(visual_root, Vector3(0.34, 0.50, 0.10), Vector3(side * 2.18, 1.86, 9.90), _mat_dark_metal)
		_add_box(visual_root, Vector3(0.24, 0.20, 0.12), Vector3(side * 2.18, 1.96, 9.92), _mat_tail_light)
		_add_box(visual_root, Vector3(0.24, 0.12, 0.12), Vector3(side * 2.18, 1.74, 9.92), _mat_yellow)
		_add_box(visual_root, Vector3(0.22, 0.30, 0.30), Vector3(side * 1.2, 1.18, 10.0), _mat_dark_metal)
		_add_box(visual_root, Vector3(1.00, 1.05, 0.05), Vector3(side * 2.62, 0.95, 7.55), _mat_rubber)
	_add_box(visual_root, Vector3(5.10, 0.26, 0.26), Vector3(0.0, 1.20, 9.98), _mat_dark_metal)
	# Rolled canvas and shovels on the step above the hatch
	_add_cyl(visual_root, 0.24, 2.6, Vector3(-0.75, 4.18, 9.10), _mat_canvas, Vector3(0, 0, 90))
	for rx: float in [-1.6, -0.75, 0.1]:
		_add_cyl(visual_root, 0.25, 0.07, Vector3(rx, 4.18, 9.10), _mat_rubber, Vector3(0, 0, 90))

	# --- Roof rack with expedition cargo ---
	for rz: float in [-2.2, 0.0, 2.2, 4.4, 6.6]:
		_add_box(visual_root, Vector3(4.40, 0.07, 0.10), Vector3(0.0, 6.62, rz), _mat_dark_metal)
	for i in range(9):
		for side: float in [-1.0, 1.0]:
			_add_box(visual_root, Vector3(0.05, 0.36, 0.05), Vector3(side * 2.15, 6.72, -2.6 + i * 1.28), _mat_dark_metal)
	for side: float in [-1.0, 1.0]:
		_add_box(visual_root, Vector3(0.06, 0.06, 10.4), Vector3(side * 2.15, 6.90, 2.5), _mat_dark_metal)
	_add_box(visual_root, Vector3(1.7, 0.75, 2.2), Vector3(-0.95, 7.02, 1.1), _mat_canvas)
	_add_box(visual_root, Vector3(1.3, 0.55, 1.6), Vector3(-0.95, 7.60, 1.0), _mat_canvas, Vector3(0, 7, 0))
	for sz: float in [0.5, 1.7]:
		_add_box(visual_root, Vector3(1.74, 0.79, 0.07), Vector3(-0.95, 7.02, sz), _mat_rubber)
	_add_box(visual_root, Vector3(1.5, 0.85, 1.5), Vector3(0.95, 7.07, 3.6), _mat_int_wood, Vector3(0, -4, 0))
	_add_box(visual_root, Vector3(1.1, 0.62, 1.2), Vector3(0.95, 6.95, 1.6), _mat_int_wood, Vector3(0, 6, 0))
	for i in range(3):
		_add_box(visual_root, Vector3(0.24, 0.62, 0.48), Vector3(-1.55 + i * 0.42, 6.97, 5.0), _mat_yellow)
		_add_box(visual_root, Vector3(0.06, 0.08, 0.30), Vector3(-1.55 + i * 0.42, 7.31, 5.0), _mat_dark_metal)
	_add_mesh(Scenery.snow_blanket(Vector2(1.5, 1.5), 0.20, 5), Vector3(0.95, 7.50, 3.6))
	_add_mesh(Scenery.snow_blanket(Vector2(1.3, 1.6), 0.20, 9), Vector3(-0.95, 7.88, 1.0))

	# --- Front: bumper, grille and winch ---
	_add_box(visual_root, Vector3(4.6, 0.30, 0.30), Vector3(0.0, 1.18, -8.62), _mat_dark_metal)
	for i in range(7):
		_add_box(visual_root, Vector3(0.07, 0.62, 0.10), Vector3(-0.66 + i * 0.22, 2.12, -8.70), _mat_dark_metal)
	_add_cyl(visual_root, 0.17, 0.9, Vector3(0.0, 1.45, -8.72), _mat_rim, Vector3(0, 0, 90))

func _add_mesh(mesh: Mesh, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.91, 0.94, 0.98)
	snow.roughness = 0.8
	mi.material_override = snow
	visual_root.add_child(mi)

func _optimize_meshes() -> void:
	# The vehicle is assembled from well over a thousand small parts. Merge everything that never
	# moves, and keep the furnished interior separate so it is drawn only when it can be seen.
	var moving: Array = [door_pivot, steering_wheel_node]
	for d in interior_doors:
		moving.append(d["pivot"])
	for t in spare_tire_meshes:
		moving.append(t)
	var all: Array[MeshInstance3D] = []
	Scenery.collect_meshes(visual_root, moving, all)
	var outside: Array[MeshInstance3D] = []
	var glass: Array[MeshInstance3D] = []
	var inside: Array[MeshInstance3D] = []
	for mi in all:
		if mi.material_override == _mat_glass:
			glass.append(mi)
			continue
		var xf := mi.transform
		var n := mi.get_parent()
		while n != visual_root:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var box := xf * mi.mesh.get_aabb()
		var fits_inside := box.position.x > -2.40 and box.end.x < 2.40 and box.position.y > 1.18 and box.end.y < 6.34 and box.position.z > -7.7 and box.end.z < 9.6
		if fits_inside and mi.material_override != _mat_hull_red:
			inside.append(mi)
		else:
			outside.append(mi)
	Scenery.merge(visual_root, outside, "Exterior")
	_glass_root = Scenery.merge(visual_root, glass, "Glass", 0.0, false)
	_interior_root = Scenery.merge(visual_root, inside, "Interior", 0.0, false)
	for d in interior_doors:
		Scenery.merge_below(d["pivot"])
		d["pivot"].reparent(_interior_root)
	steering_wheel_node.reparent(_interior_root)
	for t in spare_tire_meshes:
		t.get_parent().reparent(_interior_root)
	for l in cabin_lights:
		l.reparent(_interior_root)
	stove_fire_light.reparent(_interior_root)
	for c in visual_root.get_children():
		if c is Label3D and absf(c.position.x) < 2.4:
			c.reparent(_interior_root)
	_update_interior_visibility()

func _update_interior_visibility() -> void:
	var show := false
	match GameState.player_mode:
		GameState.PlayerMode.ON_FOOT_IN_CRUISER:
			show = true
		GameState.PlayerMode.DRIVING:
			show = GameState.camera_view == GameState.CameraView.FIRST_PERSON
		GameState.PlayerMode.ON_FOOT_OUTSIDE:
			show = GameState.cruiser_door_open and GameState.player_world_pos.distance_to(global_position) < 13.0
	if GameState.phase == GameState.Phase.TITLE:
		show = false
	if _interior_root.visible == show and _glass_ready:
		return
	_glass_ready = true
	_interior_root.visible = show
	for g in _glass_root.get_children():
		g.material_override = _mat_glass if show else _mat_glass_ext
	_radar_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show else SubViewport.UPDATE_DISABLED

func set_exterior_light(day_factor: float, sky_tint: Color) -> void:
	_mat_glass_ext.set_shader_parameter("lamp_glow", lerpf(1.05, 0.22, day_factor))
	_mat_glass_ext.set_shader_parameter("sky_tint", sky_tint)
	_lamp_strength = lerpf(1.0, 0.06, day_factor)

func _build_wheels() -> void:
	var wheel_coords := [
		Vector3(-2.62, 1.48, -3.55),
		Vector3(2.62, 1.48, -3.55),
		Vector3(-2.62, 1.48, 5.55),
		Vector3(2.62, 1.48, 5.55),
	]
	for i in range(4):
		var pivot := Node3D.new()
		pivot.position = wheel_coords[i]
		visual_root.add_child(pivot)
		if i < 2:
			front_wheel_pivots.append(pivot)
		var spin_node := Node3D.new()
		pivot.add_child(spin_node)
		wheels.append(spin_node)
		_spawn_gltf(spin_node, "res://assets/models/cruiser/cruiser_wheel.glb", Vector3.ZERO)

func _build_lights_and_particles() -> void:
	for hx in [-1.55, 1.55]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(hx, 2.25, -8.50)
		sl.rotation_degrees = Vector3(-8.5, 0.0, 0.0)
		sl.light_color = Color(1.0, 0.90, 0.70)
		sl.light_energy = 28.0
		sl.spot_range = 115.0
		sl.spot_angle = 38.0
		sl.spot_attenuation = 0.68
		sl.shadow_enabled = not GameState.is_web
		sl.shadow_bias = 0.06
		sl.light_volumetric_fog_energy = 3.8
		visual_root.add_child(sl)
		headlights.append(sl)

	beacon_light = OmniLight3D.new()
	beacon_light.position = Vector3(0.0, 6.95, -5.8)
	beacon_light.light_color = Color(1.0, 0.16, 0.10)
	beacon_light.light_energy = 4.2
	beacon_light.omni_range = 22.0
	beacon_light.light_volumetric_fog_energy = 2.6
	visual_root.add_child(beacon_light)

	snow_spray_l = _create_snow_spray(Vector3(-2.55, 0.5, 7.2))
	snow_spray_r = _create_snow_spray(Vector3(2.55, 0.5, 7.2))
	exhaust_particles = _create_exhaust_particles(Vector3(-2.05, 7.65, -3.5))

func _create_snow_spray(pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.amount = 36
	p.lifetime = 0.85
	p.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.55, 1.0)
	pm.spread = 28.0
	pm.initial_velocity_min = 3.5
	pm.initial_velocity_max = 7.5
	pm.gravity = Vector3(0, -6.5, 0)
	pm.scale_min = 0.7
	pm.scale_max = 1.9
	pm.color = Color(0.92, 0.96, 1.0, 0.7)
	p.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = load("res://assets/textures/smoke_puff.png")
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	qm.material = sm
	p.draw_pass_1 = qm
	visual_root.add_child(p)
	return p

func _create_exhaust_particles(pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.amount = 20
	p.lifetime = 1.4
	p.emitting = true
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1.0, 0.4)
	pm.spread = 18.0
	pm.initial_velocity_min = 1.8
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0, 0.5, 0)
	pm.scale_min = 0.45
	pm.scale_max = 1.35
	pm.color = Color(0.55, 0.58, 0.64, 0.40)
	p.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.8, 0.8)
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = load("res://assets/textures/smoke_puff.png")
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	qm.material = sm
	p.draw_pass_1 = qm
	visual_root.add_child(p)
	return p

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 64.0
	camera.near = 0.15
	camera.far = 1100.0
	add_child(camera)
	camera.current = true

func _build_track_ribbon() -> void:
	_track_mesh = ImmediateMesh.new()
	_track_inst = MeshInstance3D.new()
	_track_inst.mesh = _track_mesh
	_track_inst.top_level = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.50, 0.60, 0.74, 0.50)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_track_inst.material_override = mat
	add_child(_track_inst)

func reset_to_start(start_pos: Vector3) -> void:
	global_position = start_pos
	velocity_fwd = 0.0
	steer_angle = 0.0
	heading_rad = 0.0
	current_pitch = 0.0
	current_roll = 0.0
	shake_trauma = 0.0
	cam_yaw_offset = 0.0
	_track_points_l.clear()
	_track_points_r.clear()
	_last_track_pos = Vector3(9999, 0, 9999)
	_track_mesh.clear_surfaces()
	for d in interior_doors:
		d["open"] = false
		d["angle"] = 0.0
	_update_spare_tire_visuals()
	_snap_to_terrain(1.0)

func _on_player_mode_changed(new_mode: int) -> void:
	if new_mode == GameState.PlayerMode.DRIVING:
		camera.current = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		GameState.cruiser_door_open = false
		GameState.current_room_name = "ชั้น 2: ห้องขับรถ (กำลังขับ Snow Cruiser)"
		cam_yaw_offset = 0.0
		cam_pitch_deg = -7.0 if GameState.camera_view == GameState.CameraView.FIRST_PERSON else 15.0

func _on_driver_claim_result(accepted: bool, _notice: String) -> void:
	# Someone else took the seat first: stand up again instead of steering a vehicle we do not control.
	if not accepted and GameState.player_mode == GameState.PlayerMode.DRIVING and not NetworkManager.is_local_driver():
		velocity_fwd = 0.0
		GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_IN_CRUISER)

func _update_spare_tire_visuals() -> void:
	for i in range(spare_tire_meshes.size()):
		spare_tire_meshes[i].visible = (i < GameState.spare_tires)

func add_trauma(amount: float) -> void:
	shake_trauma = minf(1.0, shake_trauma + amount)

func get_exterior_door_world_pos() -> Vector3:
	return visual_root.to_global(Vector3(3.15, 1.35, 0.1))

func get_interior_entry_local_pos() -> Vector3:
	return Vector3(0.65, DECK1_Y, 0.1)

func get_cockpit_stand_local_pos() -> Vector3:
	return Vector3(0.0, DECK2_Y, -4.65)

func get_deck_for_y(local_y: float) -> int:
	return 2 if local_y >= 2.65 else 1

func get_room_name_at_local_pos(lp: Vector3) -> String:
	if lp.x < -0.78 and lp.z >= -2.35 and lp.z <= 1.05 and lp.y > DECK1_Y + 0.25 and lp.y < DECK2_Y - 0.25:
		return "บันไดเชื่อมชั้น 1 - ชั้น 2 (Staircase)"
	var deck := get_deck_for_y(lp.y)
	if deck == 1:
		if lp.z < -2.38: return "ชั้น 1: ห้องเครื่องยนต์ดีเซล (Engine Bay)"
		elif lp.z < 1.25: return "ชั้น 1: โถงทางเข้าและบันไดขึ้นชั้น 2"
		elif lp.z < 4.10: return "ชั้น 1: ห้องครัวและห้องอาหาร (Galley & Dining)"
		elif lp.z < 6.85: return "ชั้น 1: ห้องพยาบาลและแล็บน้ำแข็ง (Medbay & Lab)"
		else: return "ชั้น 1: ห้องเก็บเสบียงและยางอะไหล่ (Cargo & Tires)"
	else:
		if lp.z < -3.85: return "ชั้น 2: ห้องขับรถล้ำสมัย (Command Cockpit)"
		elif lp.z < 1.25: return "ชั้น 2: ห้องแผนที่และวิทยุนำทาง (Chart Room)"
		elif lp.z < 4.85: return "ชั้น 2: ห้องนั่งเล่นชมแสงเหนือและเตาผิง (Sky Lounge)"
		else: return "ชั้น 2: ห้องนอนชั้นบน (Captain's Bunk Quarters)"

func toggle_interior_door(door: Dictionary) -> void:
	door["open"] = not door["open"]
	AudioManager.play_sfx("click")
	if NetworkManager.is_multiplayer:
		var did := str(door["id"])
		NetworkManager.mark_local_override("door:" + did)
		NetworkManager.send_action("toggle_door", {"door_id": did})
	GameState.notify("%s: %sแล้ว" % [door["name"], "เปิด" if door["open"] else "ปิด"], "info")

func resolve_interior_walk(old_pos: Vector3, new_pos: Vector3) -> Vector3:
	var p := new_pos
	var on_stairs := (old_pos.x < -0.80 and old_pos.z >= -2.32 and old_pos.z <= 1.08 and old_pos.y > DECK1_Y + 0.05 and old_pos.y < DECK2_Y - 0.05)
	var entering_stairs_bottom := (old_pos.y < 2.2 and p.x < -0.82 and p.z <= 1.12 and p.z >= 0.45)
	var entering_stairs_top := (old_pos.y > 3.1 and p.x < -0.82 and p.z >= -2.42 and p.z <= -1.85)

	if on_stairs or entering_stairs_bottom or entering_stairs_top:
		# Smoothly walk up/down the wooden staircase!
		if p.z > 1.05:
			p.y = DECK1_Y
		elif p.z < -2.30:
			p.y = DECK2_Y
		else:
			p.x = clampf(p.x, -1.96, -0.88)
			var t := clampf((0.95 - p.z) / 3.20, 0.0, 1.0)
			p.y = lerpf(DECK1_Y, DECK2_Y, t)
			return p

	var deck := get_deck_for_y(old_pos.y)
	p.y = DECK1_Y if deck == 1 else DECK2_Y

	# Hull exterior limits per deck
	p.x = clampf(p.x, -1.95, 1.95)
	if deck == 1:
		p.z = clampf(p.z, -5.65, 9.25)
	else:
		p.z = clampf(p.z, -6.20, 7.95)

	# Enforce partition walls & CLOSED interior doors!
	for d in interior_doors:
		if int(d["deck"]) != deck:
			continue
		var bz: float = d["z"]
		var crossed := (old_pos.z < bz and p.z >= bz - 0.24) or (old_pos.z > bz and p.z <= bz + 0.24) or absf(p.z - bz) < 0.24
		if crossed:
			var in_door_gap := absf(p.x - float(d["x_center"])) < (float(d["half_w"]) - 0.16)
			if not (bool(d["open"]) and in_door_gap):
				# Block cleanly against closed door or partition wall!
				if old_pos.z < bz:
					p.z = minf(p.z, bz - 0.25)
				else:
					p.z = maxf(p.z, bz + 0.25)

	# Enforce SOLID furniture AABB colliders (player radius ~ 0.22)!
	var r_pad := 0.22
	for box in interior_box_colliders:
		if int(box["deck"]) != deck:
			continue
		var min_x: float = float(box["min_x"]) - r_pad
		var max_x: float = float(box["max_x"]) + r_pad
		var min_z: float = float(box["min_z"]) - r_pad
		var max_z: float = float(box["max_z"]) + r_pad
		if p.x > min_x and p.x < max_x and p.z > min_z and p.z < max_z:
			var dl := absf(p.x - min_x)
			var dr := absf(max_x - p.x)
			var dt := absf(p.z - min_z)
			var db := absf(max_z - p.z)
			var m := minf(minf(dl, dr), minf(dt, db))
			if m == dl: p.x = min_x
			elif m == dr: p.x = max_x
			elif m == dt: p.z = min_z
			else: p.z = max_z

	# Enforce SOLID Spare Tire circular collider so player NEVER walks through tires!
	for cc in interior_circle_colliders:
		if int(cc["deck"]) != deck:
			continue
		if bool(cc["check_tires"]) and GameState.spare_tires <= 0:
			continue
		var diff := Vector2(p.x - float(cc["x"]), p.z - float(cc["z"]))
		var min_r: float = float(cc["r"])
		if diff.length() < min_r:
			var dir := diff.normalized() if diff.length() > 0.001 else Vector2(0.0, -1.0)
			p.x = float(cc["x"]) + dir.x * min_r
			p.z = float(cc["z"]) + dir.y * min_r

	return p

func toggle_door() -> void:
	GameState.cruiser_door_open = not GameState.cruiser_door_open
	AudioManager.play_sfx("click")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("door:exterior")
		NetworkManager.send_action("toggle_door", {"door_id": "exterior"})
	GameState.notify("ประตูรถ Snow Cruiser: " + ("เปิด" if GameState.cruiser_door_open else "ปิด"), "info")

func is_point_inside_exterior_box(world_p: Vector3) -> bool:
	var lp := visual_root.to_local(world_p)
	return absf(lp.x) < 2.85 and lp.z > -8.6 and lp.z < 10.8

func push_outside_hull(world_p: Vector3) -> Vector3:
	var lp := visual_root.to_local(world_p)
	if absf(lp.x) < 2.85 and lp.z > -8.6 and lp.z < 10.8:
		var dx := 2.95 - absf(lp.x)
		var dz_front := absf(lp.z - (-8.7))
		var dz_back := absf(lp.z - 10.9)
		if dx < minf(dz_front, dz_back):
			lp.x = 2.95 * (1.0 if lp.x >= 0.0 else -1.0)
		elif dz_front < dz_back:
			lp.z = -8.7
		else:
			lp.z = 10.9
		var wp := visual_root.to_global(lp)
		wp.y = world_p.y
		return wp
	return world_p

func _unhandled_input(event: InputEvent) -> void:
	if GameState.phase != GameState.Phase.PLAYING or GameState.player_mode != GameState.PlayerMode.DRIVING:
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_distance = clampf(cam_distance - 1.5, 13.0, 32.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_distance = clampf(cam_distance + 1.5, 13.0, 32.0)
	elif event is InputEventMouseMotion and (_mouse_dragging or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		cam_yaw_offset -= event.relative.x * 0.0045
		if GameState.camera_view == GameState.CameraView.FIRST_PERSON:
			cam_yaw_offset = clampf(cam_yaw_offset, -1.1, 1.1)
			cam_pitch_deg = clampf(cam_pitch_deg - event.relative.y * 0.14, -20.0, 18.0)
		else:
			cam_pitch_deg = clampf(cam_pitch_deg + event.relative.y * 0.16, 6.0, 42.0)

	if event.is_action_pressed("toggle_lights"):
		GameState.toggle_headlights()
	elif event.is_action_pressed("toggle_heater"):
		GameState.cycle_heater()
	elif event.is_action_pressed("launch_flare"):
		_launch_flare()
	elif event.is_action_pressed("interact"):
		if not GameState.can_switch_mode():
			return
		get_viewport().set_input_as_handled()
		if absf(velocity_fwd) < 4.5:
			velocity_fwd = 0.0
			AudioManager.play_sfx("click")
			if NetworkManager.is_multiplayer:
				NetworkManager.send_action("release_driver")
			GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_IN_CRUISER)
			GameState.notify("ลุกจากเบาะคนขับแล้ว — เดินเปิดประตูห้องต่างๆ หรือให้เพื่อนผลัดขึ้นขับแทนได้", "info")
		else:
			GameState.notify("กรุณาชะลอรถให้เกือบหยุด (กด Space เบรก) ก่อนลุกจากเบาะคนขับ!", "warn")

func _launch_flare() -> void:
	if GameState.flares <= 0:
		GameState.notify("ไม่มีพลุส่องสว่างเหลือแล้ว!", "warn")
		return
	GameState.flares -= 1
	AudioManager.play_sfx("flare")
	var origin := global_position + Vector3(0, 7.2, 0)
	var fwd := -visual_root.global_transform.basis.z
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("supplies")
		NetworkManager.send_action("launch_flare", {
			"ox": origin.x, "oy": origin.y, "oz": origin.z,
			"fx": fwd.x, "fy": fwd.y, "fz": fwd.z
		})
	GameState.notify("ยิงพลุส่องสว่างขึ้นฟ้าแล้ว!", "good")
	if world_ref and world_ref.has_method("spawn_flare"):
		world_ref.spawn_flare(origin, fwd)

func _on_touch_exit_seat() -> void:
	if GameState.phase != GameState.Phase.PLAYING or GameState.player_mode != GameState.PlayerMode.DRIVING:
		return
	if not GameState.can_switch_mode():
		return
	if absf(velocity_fwd) < 4.5:
		velocity_fwd = 0.0
		AudioManager.play_sfx("click")
		if NetworkManager.is_multiplayer:
			NetworkManager.send_action("release_driver")
		GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_IN_CRUISER)
		GameState.notify("ลุกจากเบาะคนขับแล้ว — เดินสำรวจชั้น 2 หรือให้เพื่อนผลัดขึ้นขับแทนได้", "info")
	else:
		GameState.notify("กรุณากดเบรกให้รถหยุดก่อนลุกจากเบาะคนขับ!", "warn")

func _on_touch_flare() -> void:
	if GameState.phase == GameState.Phase.PLAYING and GameState.player_mode == GameState.PlayerMode.DRIVING:
		_launch_flare()

func _on_touch_lights() -> void:
	if GameState.phase == GameState.Phase.PLAYING and GameState.player_mode == GameState.PlayerMode.DRIVING:
		GameState.toggle_headlights()

func _process(delta: float) -> void:
	_update_interior_visibility()
	# Animate exterior boarding door!
	if door_pivot:
		var target_d := deg_to_rad(-108.0) if GameState.cruiser_door_open else 0.0
		door_angle = lerpf(door_angle, target_d, delta * 7.5)
		door_pivot.rotation.y = door_angle

	# Smoothly animate all 7 armored bulkhead hatch doors + green/red status LEDs!
	for d in interior_doors:
		var is_open := bool(d["open"])
		var t_a := deg_to_rad(95.0) if is_open else 0.0
		d["angle"] = lerpf(float(d["angle"]), t_a, delta * 8.0)
		d["pivot"].rotation.y = float(d["angle"])
		if d.has("led_mat"):
			var lm: StandardMaterial3D = d["led_mat"]
			lm.albedo_color = Color(0.20, 0.98, 0.52) if is_open else Color(1.0, 0.30, 0.14)
			lm.emission = Color(0.12, 0.92, 0.44) if is_open else Color(1.0, 0.22, 0.08)

	# Cozy flickering stove firelight!
	var t_f := Time.get_ticks_msec() * 0.001
	if stove_fire_light:
		var flk := 0.85 + 0.15 * sin(t_f * 13.0) + 0.08 * cos(t_f * 23.0)
		stove_fire_light.light_energy = (0.35 + float(GameState.heater_level) * 0.95) * flk
	if heater_glow_mat:
		heater_glow_mat.emission_energy_multiplier = float(GameState.heater_level) * 1.15

	var pulse := 0.40 + 0.60 * pow(0.5 + 0.5 * sin(t_f * 4.5), 2.0)
	beacon_light.light_energy = ((1.6 + 4.4 * pulse) if GameState.headlights_on else 0.5) * _lamp_strength
	var high_beam := GameState.is_night_time() or GameState.storm_intensity > 0.25 or GameState.time_of_day < 6.8 or GameState.time_of_day > 17.2
	for hl in headlights:
		hl.visible = GameState.headlights_on and (GameState.fuel > 0.05 or GameState.phase == GameState.Phase.TITLE)
		hl.light_energy = 13.0 if high_beam else 2.0

	var engine_running := (GameState.fuel > 0.05 and (GameState.player_mode == GameState.PlayerMode.DRIVING or GameState.phase == GameState.Phase.TITLE))
	exhaust_particles.emitting = engine_running

	if GameState.phase == GameState.Phase.PLAYING and NetworkManager.is_multiplayer and not NetworkManager.is_local_driver():
		_apply_remote_cruiser_state(delta)
	elif GameState.phase == GameState.Phase.PLAYING and GameState.player_mode == GameState.PlayerMode.DRIVING:
		_update_driving(delta)
	else:
		velocity_fwd = lerpf(velocity_fwd, 0.0, delta * 4.0)
		GameState.current_speed_kmh = velocity_fwd * 3.6
		snow_spray_l.emitting = false
		snow_spray_r.emitting = false

	# Sync interior bulkhead door states from Cloudflare D1 in Multiplayer!
	if NetworkManager.is_multiplayer and not NetworkManager.latest_room.is_empty():
		var dp: Dictionary = NetworkManager.latest_doors
		if not dp.is_empty():
			for d in interior_doors:
				var did := str(d["id"])
				if dp.has(did) and not NetworkManager.has_local_override("door:" + did):
					d["open"] = bool(dp[did])
		if NetworkManager.is_vehicle_owner():
			NetworkManager.local_vehicle = {
				"vx": global_position.x, "vy": global_position.y, "vz": global_position.z,
				"heading": heading_rad, "speed": velocity_fwd,
				"pitch": current_pitch, "roll": current_roll,
				"fuel": GameState.fuel, "hull": GameState.hull_integrity,
				"engine": GameState.engine_integrity, "tires": GameState.tire_integrity,
				"weather": GameState.weather, "storm_intensity": GameState.storm_intensity,
				"aurora_intensity": GameState.aurora_intensity,
				"time_of_day": GameState.time_of_day
			}

	_update_camera(delta)
	GameState.vehicle_pos = global_position
	GameState.vehicle_heading_rad = heading_rad
	GameState.vehicle_heading_deg = rad_to_deg(heading_rad)

func _apply_remote_cruiser_state(delta: float) -> void:
	var r: Dictionary = NetworkManager.latest_room
	if r.is_empty():
		return
	var target_pos := Vector3(float(r.get("vx", global_position.x)), float(r.get("vy", global_position.y)), float(r.get("vz", global_position.z)))
	global_position = global_position.lerp(target_pos, clampf(delta * 6.5, 0.0, 1.0))
	heading_rad = lerp_angle(heading_rad, float(r.get("heading", heading_rad)), clampf(delta * 6.5, 0.0, 1.0))
	current_pitch = lerpf(current_pitch, float(r.get("pitch", 0.0)), clampf(delta * 6.5, 0.0, 1.0))
	current_roll = lerpf(current_roll, float(r.get("roll", 0.0)), clampf(delta * 6.5, 0.0, 1.0))
	velocity_fwd = lerpf(velocity_fwd, float(r.get("speed", 0.0)), clampf(delta * 6.5, 0.0, 1.0))
	visual_root.rotation = Vector3(current_pitch, heading_rad, current_roll)
	wheel_spin -= (velocity_fwd / 1.48) * delta
	for w in wheels:
		w.rotation.x = wheel_spin
	var spd := absf(velocity_fwd)
	snow_spray_l.emitting = spd > 2.2
	snow_spray_r.emitting = spd > 2.2
	GameState.current_speed_kmh = velocity_fwd * 3.6
	GameState.distance_remaining = maxf(0.0, global_position.z - GameState.DESTINATION_Z)
	_update_tracks()

func _update_driving(delta: float) -> void:
	crevasse_recover_cooldown = maxf(0.0, crevasse_recover_cooldown - delta)

	var tlook := GameState.consume_touch_look()
	if tlook != Vector2.ZERO:
		cam_yaw_offset -= tlook.x * 0.0055
		if GameState.camera_view == GameState.CameraView.FIRST_PERSON:
			cam_yaw_offset = clampf(cam_yaw_offset, -1.1, 1.1)
			cam_pitch_deg = clampf(cam_pitch_deg - tlook.y * 0.16, -22.0, 14.0)
		else:
			cam_pitch_deg = clampf(cam_pitch_deg + tlook.y * 0.18, 6.0, 42.0)

	var throttle := clampf(Input.get_axis("move_backward", "move_forward") + GameState.touch_move.y, -1.0, 1.0)
	var steer_in := clampf(Input.get_axis("turn_right", "turn_left") - GameState.touch_move.x, -1.0, 1.0)
	var braking := Input.is_action_pressed("handbrake") or GameState.touch_brake
	GameState.low_gear = Input.is_action_pressed("low_gear") or GameState.touch_sprint_or_low_gear

	var has_fuel := GameState.fuel > 0.05
	var engine_factor := lerpf(0.30, 1.0, GameState.engine_integrity / 100.0)
	var tire_factor := lerpf(0.38, 1.0, GameState.tire_integrity / 100.0)
	var weight_penalty := lerpf(1.06, 0.84, clampf(GameState.get_weight_ratio() - 0.3, 0.0, 1.0))

	var max_fwd := (10.5 if GameState.low_gear else 18.5) * engine_factor * tire_factor * weight_penalty
	var max_rev := -7.5 * engine_factor
	var accel := (11.5 if GameState.low_gear else 8.2) * engine_factor * weight_penalty

	var fwd_vec := Vector3(-sin(heading_rad), 0.0, -cos(heading_rad))
	var slope_grad := 0.0
	if world_ref and world_ref.has_method("get_terrain_height"):
		var h_here: float = world_ref.get_terrain_height(global_position.x, global_position.z)
		var h_ahead: float = world_ref.get_terrain_height(global_position.x + fwd_vec.x * 3.5, global_position.z + fwd_vec.z * 3.5)
		slope_grad = clampf((h_ahead - h_here) / 3.5, -0.7, 0.7)

	var on_lake := false
	if world_ref and world_ref.has_method("is_on_frozen_lake"):
		on_lake = world_ref.is_on_frozen_lake(global_position.x, global_position.z)

	var slope_resistance := slope_grad * (5.0 if GameState.low_gear else 11.5)
	var snow_drag := (0.45 if on_lake else 1.45) + GameState.storm_intensity * 0.65

	if braking:
		velocity_fwd = move_toward(velocity_fwd, 0.0, (9.5 if on_lake else 18.0) * delta)
	elif has_fuel and absf(throttle) > 0.05:
		velocity_fwd += (throttle * accel * (0.86 if on_lake else 1.0) - slope_resistance) * delta
		var burn := (0.34 + absf(throttle) * 0.42 + maxf(slope_grad, 0.0) * 0.6) * GameState.get_weight_ratio()
		if GameState.low_gear:
			burn *= 1.22
		GameState.wear_vehicle(burn * delta)
		if GameState.fuel <= 0.05 and GameState.reserve_fuel > 1.0:
			GameState.notify("น้ำมันถังหลักหมด! ลงไปชั้น 1 ห้องเก็บเสบียงเพื่อถ่ายน้ำมันสำรอง", "danger")
	else:
		velocity_fwd -= slope_resistance * 0.55 * delta
		velocity_fwd = move_toward(velocity_fwd, 0.0, snow_drag * delta)

	velocity_fwd = clampf(velocity_fwd, max_rev, max_fwd)

	steer_angle = lerpf(steer_angle, steer_in * 0.44, delta * (3.6 if on_lake else 6.5))
	if steering_wheel_node:
		steering_wheel_node.rotation.z = steer_angle * 2.4
	var turn_authority := clampf(absf(velocity_fwd) / 4.0, 0.0, 1.0)
	var dir_sign := 1.0 if velocity_fwd >= -0.05 else -1.0
	heading_rad += steer_angle * (0.94 if on_lake else 1.12) * turn_authority * dir_sign * delta

	var step := Vector3(-sin(heading_rad), 0.0, -cos(heading_rad)) * velocity_fwd * delta
	var next_pos := global_position + step

	if next_pos.z > -16.0 and next_pos.z < 22.0:
		next_pos.x = clampf(next_pos.x, -8.5, 6.8)
	else:
		next_pos.x = clampf(next_pos.x, -155.0, 155.0)

	if world_ref and world_ref.has_method("get_terrain_height"):
		var next_h: float = world_ref.get_terrain_height(next_pos.x, next_pos.z)
		var curr_h: float = world_ref.get_terrain_height(global_position.x, global_position.z)
		var step_slope := (next_h - curr_h) / maxf(step.length(), 0.01)
		if step_slope > 0.72:
			if absf(velocity_fwd) > 5.0:
				GameState.apply_damage(6.0, 3.0, 4.0, "ชนหน้าผาหินแข็ง! ตัวถังและช่วงล่างได้รับความเสียหาย")
				add_trauma(0.5)
			velocity_fwd *= -0.25
		else:
			global_position.x = next_pos.x
			global_position.z = clampf(next_pos.z, GameState.DESTINATION_Z - 35.0, 50.0)

		if world_ref.has_method("is_in_crevasse") and world_ref.is_in_crevasse(global_position.x, global_position.z):
			if crevasse_recover_cooldown <= 0.0:
				crevasse_recover_cooldown = 3.0
				add_trauma(0.9)
				GameState.apply_damage(24.0, 14.0, 22.0, "รถตกลงในรอยแยกเหวน้ำแข็ง! ใช้กว้านฉุกเฉินดึงขึ้นขอบเหว")
				velocity_fwd = 0.0
				var safe_pt: Vector3 = world_ref.get_nearest_safe_point(global_position)
				global_position.x = safe_pt.x
				global_position.z = safe_pt.z

	_snap_to_terrain(delta * 8.0)

	wheel_spin -= (velocity_fwd / 1.48) * delta
	for w in wheels:
		w.rotation.x = wheel_spin
	for fp in front_wheel_pivots:
		fp.rotation.y = steer_angle * 0.9

	var speed_abs := absf(velocity_fwd)
	snow_spray_l.emitting = speed_abs > 2.2
	snow_spray_r.emitting = speed_abs > 2.2
	GameState.current_speed_kmh = velocity_fwd * 3.6
	GameState.distance_traveled += speed_abs * delta
	GameState.distance_remaining = maxf(0.0, global_position.z - GameState.DESTINATION_Z)
	if world_ref and world_ref.has_method("get_biome_name_at"):
		var bname: String = world_ref.get_biome_name_at(global_position.x, global_position.z)
		GameState.current_room_name = "ขับรถ • " + bname

	if speed_abs > 1.5:
		GameState.wear_vehicle(0.0, 0.0, 0.016 * speed_abs * delta, 0.030 * speed_abs * delta)

	_update_tracks()

	if global_position.distance_to(Vector3(0.0, global_position.y, GameState.DESTINATION_Z)) < 36.0:
		GameState.trigger_victory()

func _snap_to_terrain(lerp_w: float) -> void:
	if not world_ref or not world_ref.has_method("get_terrain_height"):
		return
	var h: float = world_ref.get_terrain_height(global_position.x, global_position.z)
	global_position.y = lerpf(global_position.y, h, clampf(lerp_w, 0.0, 1.0))

	var fwd := Vector3(-sin(heading_rad), 0.0, -cos(heading_rad))
	var right := Vector3(cos(heading_rad), 0.0, -sin(heading_rad))
	var hf: float = world_ref.get_terrain_height(global_position.x + fwd.x * 3.6, global_position.z + fwd.z * 3.6)
	var hb: float = world_ref.get_terrain_height(global_position.x - fwd.x * 3.6, global_position.z - fwd.z * 3.6)
	var hr: float = world_ref.get_terrain_height(global_position.x + right.x * 2.5, global_position.z + right.z * 2.5)
	var hl: float = world_ref.get_terrain_height(global_position.x - right.x * 2.5, global_position.z - right.z * 2.5)

	var target_pitch := atan2(hf - hb, 7.2)
	var target_roll := atan2(hl - hr, 5.0)
	current_pitch = lerpf(current_pitch, clampf(target_pitch, -0.45, 0.45), clampf(lerp_w, 0.0, 1.0))
	current_roll = lerpf(current_roll, clampf(target_roll, -0.35, 0.35), clampf(lerp_w, 0.0, 1.0))

	visual_root.rotation = Vector3(current_pitch, heading_rad, current_roll)

func _update_tracks() -> void:
	if global_position.distance_to(_last_track_pos) < 2.6:
		return
	_last_track_pos = global_position
	var right := Vector3(cos(heading_rad), 0.0, -sin(heading_rad))
	_track_points_l.append(global_position - right * 2.55 + Vector3(0, 0.14, 0))
	_track_points_r.append(global_position + right * 2.55 + Vector3(0, 0.14, 0))
	if _track_points_l.size() > 75:
		_track_points_l.pop_front()
		_track_points_r.pop_front()
	_track_mesh.clear_surfaces()
	if _track_points_l.size() < 2:
		return
	for pts in [_track_points_l, _track_points_r]:
		_track_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in range(pts.size()):
			var p: Vector3 = pts[i]
			var dir: Vector3 = (pts[min(i + 1, pts.size() - 1)] - pts[max(i - 1, 0)]).normalized()
			var side := dir.cross(Vector3.UP).normalized() * 0.50
			_track_mesh.surface_add_vertex(p - side)
			_track_mesh.surface_add_vertex(p + side)
		_track_mesh.surface_end()

func _update_camera(delta: float) -> void:
	shake_trauma = maxf(0.0, shake_trauma - delta * 1.45)
	var shake_mag := shake_trauma * shake_trauma * 0.45
	var t := Time.get_ticks_msec() * 0.028
	var shake_vec := Vector3(sin(t * 1.7), cos(t * 2.3), sin(t * 1.3)) * shake_mag

	if GameState.phase == GameState.Phase.TITLE:
		camera.current = true
		var orbit_t := Time.get_ticks_msec() * 0.00018
		var angle := -0.60 + sin(orbit_t) * 0.16
		var target_cam := global_position + Vector3(sin(angle) * 18.5, 4.6, -cos(angle) * 18.5)
		camera.global_position = camera.global_position.lerp(target_cam, minf(1.0, delta * 3.0))
		camera.look_at(global_position + Vector3(1.2, 3.6, 0.0), Vector3.UP)
		return

	if GameState.player_mode != GameState.PlayerMode.DRIVING:
		return

	camera.current = true

	if GameState.camera_view == GameState.CameraView.FIRST_PERSON:
		# Elevated 2nd-Deck Command Cockpit View!
		var eye_pos := visual_root.to_global(Vector3(0.0, DECK2_Y + 1.38, -5.68))
		var fwd_dir := (-visual_root.global_transform.basis.z).rotated(visual_root.global_transform.basis.y, cam_yaw_offset)
		var pitch_clamped := clampf(cam_pitch_deg, -24.0, 14.0)
		var look_pt := eye_pos + fwd_dir * 24.0 + visual_root.global_transform.basis.y * (tan(deg_to_rad(pitch_clamped)) * 24.0)
		camera.global_position = eye_pos + shake_vec * 0.35
		if eye_pos.distance_squared_to(look_pt) > 0.01:
			camera.look_at(look_pt, visual_root.global_transform.basis.y)
		if not _mouse_dragging and absf(velocity_fwd) > 2.0:
			cam_yaw_offset = lerpf(cam_yaw_offset, 0.0, delta * 2.0)
			cam_pitch_deg = lerpf(cam_pitch_deg, -7.0, delta * 2.0)
	else:
		if not _mouse_dragging and absf(velocity_fwd) > 2.0:
			cam_yaw_offset = lerpf(cam_yaw_offset, 0.0, delta * 1.4)
		var total_yaw := heading_rad + cam_yaw_offset
		var pitch_rad := deg_to_rad(clampf(cam_pitch_deg, 6.0, 42.0))
		var offset := Vector3(
			sin(total_yaw) * cos(pitch_rad),
			sin(pitch_rad),
			cos(total_yaw) * cos(pitch_rad)
		) * cam_distance
		var desired_pos := global_position + Vector3(0, 5.2, 0) + offset
		if world_ref and world_ref.has_method("get_terrain_height"):
			var cam_ground: float = world_ref.get_terrain_height(desired_pos.x, desired_pos.z) + 1.8
			desired_pos.y = maxf(desired_pos.y, cam_ground)
		camera.global_position = camera.global_position.lerp(desired_pos, minf(1.0, delta * 5.8)) + shake_vec
		var look_ahead := global_position + Vector3(-sin(heading_rad) * 4.0, 4.2, -cos(heading_rad) * 4.0)
		camera.look_at(look_ahead, Vector3.UP)
