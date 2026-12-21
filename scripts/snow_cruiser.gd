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
var steering_wheel_node: Node3D
var heater_glow_mat: StandardMaterial3D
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

# Driving / Title Camera (Player owns its own camera when on foot!)
var camera: Camera3D
var cam_yaw_offset: float = 0.0
var cam_pitch_deg: float = 15.0
var cam_distance: float = 19.0
var _mouse_dragging: bool = false

# Snow tracks system
var _track_mesh: ImmediateMesh
var _track_inst: MeshInstance3D
var _track_points_l: Array[Vector3] = []
var _track_points_r: Array[Vector3] = []
var _last_track_pos: Vector3 = Vector3(9999, 0, 9999)

# Shared Materials
var _mat_hull_red: StandardMaterial3D
var _mat_yellow: StandardMaterial3D
var _mat_glass: StandardMaterial3D
var _mat_dash_glow: StandardMaterial3D
var _mat_tire: StandardMaterial3D
var _mat_rim: StandardMaterial3D
var _mat_dark_metal: StandardMaterial3D
var _mat_int_wall: StandardMaterial3D
var _mat_int_floor: StandardMaterial3D
var _mat_int_green: StandardMaterial3D
var _mat_int_wood: StandardMaterial3D
var _mat_int_bunk: StandardMaterial3D
var _mat_int_sofa: StandardMaterial3D
var _mat_int_white: StandardMaterial3D
var _mat_crate: StandardMaterial3D

# Walkable Interior Interactables (local to visual_root!)
var interior_interactables: Array[Dictionary] = []

func _ready() -> void:
	_create_materials()
	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	_build_walkable_hull_and_rooms()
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
	GameState.touch_interact_pressed.connect(_on_touch_exit_seat)
	GameState.touch_flare_pressed.connect(_on_touch_flare)
	GameState.touch_lights_pressed.connect(_on_touch_lights)

func _create_materials() -> void:
	# Real photographed Poly Haven 1K PBR Materials!
	var metal_nor = load("res://assets/pbr/metal_plate/nor.jpg")
	var metal_rough = load("res://assets/pbr/metal_plate/rough.jpg")
	var wood_diff = load("res://assets/pbr/brown_planks_05/diff.jpg")
	var wood_nor = load("res://assets/pbr/brown_planks_05/nor.jpg")
	var wood_rough = load("res://assets/pbr/brown_planks_05/rough.jpg")
	var leather_diff = load("res://assets/pbr/brown_leather/diff.jpg")
	var leather_nor = load("res://assets/pbr/brown_leather/nor.jpg")
	var leather_rough = load("res://assets/pbr/brown_leather/rough.jpg")

	_mat_hull_red = StandardMaterial3D.new()
	_mat_hull_red.albedo_color = Color(0.56, 0.08, 0.10)
	_mat_hull_red.normal_enabled = true
	if metal_nor: _mat_hull_red.normal_texture = metal_nor
	if metal_rough: _mat_hull_red.roughness_texture = metal_rough
	_mat_hull_red.normal_scale = 0.65
	_mat_hull_red.metallic = 0.42
	_mat_hull_red.roughness = 0.58
	_mat_hull_red.uv1_triplanar = true
	_mat_hull_red.uv1_scale = Vector3(0.45, 0.45, 0.45)

	_mat_yellow = StandardMaterial3D.new()
	_mat_yellow.albedo_color = Color(0.88, 0.66, 0.12)
	_mat_yellow.normal_enabled = true
	if metal_nor: _mat_yellow.normal_texture = metal_nor
	_mat_yellow.normal_scale = 0.45
	_mat_yellow.roughness = 0.45
	_mat_yellow.metallic = 0.25
	_mat_yellow.uv1_triplanar = true
	_mat_yellow.uv1_scale = Vector3(0.5, 0.5, 0.5)

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.albedo_color = Color(0.76, 0.88, 0.96, 0.11)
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

	_mat_tire = StandardMaterial3D.new()
	_mat_tire.albedo_color = Color(0.13, 0.14, 0.15)
	_mat_tire.roughness = 0.90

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
	_mat_int_wall.albedo_color = Color(0.62, 0.66, 0.64)
	if metal_nor:
		_mat_int_wall.normal_enabled = true
		_mat_int_wall.normal_texture = metal_nor
		_mat_int_wall.normal_scale = 0.25
	_mat_int_wall.roughness = 0.72
	_mat_int_wall.uv1_triplanar = true
	_mat_int_wall.uv1_scale = Vector3(0.5, 0.5, 0.5)

	_mat_int_floor = StandardMaterial3D.new()
	if wood_diff: _mat_int_floor.albedo_texture = wood_diff
	if wood_nor:
		_mat_int_floor.normal_enabled = true
		_mat_int_floor.normal_texture = wood_nor
	if wood_rough: _mat_int_floor.roughness_texture = wood_rough
	_mat_int_floor.uv1_triplanar = true
	_mat_int_floor.uv1_scale = Vector3(0.45, 0.45, 0.45)

	_mat_int_green = StandardMaterial3D.new()
	_mat_int_green.albedo_color = Color(0.22, 0.40, 0.30)
	if metal_nor:
		_mat_int_green.normal_enabled = true
		_mat_int_green.normal_texture = metal_nor
	_mat_int_green.metallic = 0.52
	_mat_int_green.roughness = 0.45

	_mat_int_wood = StandardMaterial3D.new()
	if wood_diff: _mat_int_wood.albedo_texture = wood_diff
	if wood_nor:
		_mat_int_wood.normal_enabled = true
		_mat_int_wood.normal_texture = wood_nor
	_mat_int_wood.roughness = 0.65
	_mat_int_wood.uv1_triplanar = true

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

	_mat_crate = StandardMaterial3D.new()
	if wood_diff: _mat_crate.albedo_texture = wood_diff
	_mat_crate.albedo_color = Color(0.90, 0.78, 0.62)
	_mat_crate.roughness = 0.72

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
	cm.radial_segments = 24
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

func _build_walkable_hull_and_rooms() -> void:
	# Mount sculpted smooth high-poly curved icebreaker prow, rounded rear cowl, curved wheel arches & roof fairings!
	var shell_node := _spawn_gltf(visual_root, "res://assets/models/cruiser/cruiser_curved_shell.glb", Vector3.ZERO)
	if shell_node:
		_apply_pbr_to_curved_shell(shell_node)

	# === LOWER SLED CHASSIS & REAL WOOD PLANK FLOOR ===
	_add_box(visual_root, Vector3(5.0, 0.32, 14.4), Vector3(0.0, 1.09, 0.3), _mat_hull_red)
	_add_box(visual_root, Vector3(4.65, 0.08, 12.2), Vector3(0.0, 1.26, 1.4), _mat_int_floor)
	_add_box(visual_root, Vector3(5.0, 2.5, 0.28), Vector3(0.0, 2.55, 7.65), _mat_hull_red)

	# === LEFT EXTERIOR & INTERIOR WALL (-X = -2.45) WITH OBSERVATION WINDOWS ===
	_add_box(visual_root, Vector3(0.24, 1.15, 15.6), Vector3(-2.45, 1.82, 0.1), _mat_hull_red) # Lower solid hull
	_add_box(visual_root, Vector3(0.28, 0.26, 15.7), Vector3(-2.46, 1.95, 0.1), _mat_yellow)   # Iconic yellow stripe!
	_add_box(visual_root, Vector3(0.24, 0.62, 15.6), Vector3(-2.45, 3.82, 0.1), _mat_hull_red) # Upper wall beam
	# Window mullions along left wall (creating large clear observation windows for Living, Dining, Sleeping!)
	for mz in [-7.2, -4.1, -1.0, 2.1, 5.1, 7.8]:
		_add_box(visual_root, Vector3(0.26, 1.35, 0.55), Vector3(-2.45, 2.95, mz), _mat_hull_red)
	_add_box(visual_root, Vector3(0.08, 1.25, 14.2), Vector3(-2.45, 2.95, 0.2), _mat_glass)

	# === RIGHT EXTERIOR WALL (+X = +2.45) WITH WALK-IN DOORWAY AT z in [-0.7, +0.9] ===
	# Front section (z = -7.7 .. -0.7)
	_add_box(visual_root, Vector3(0.24, 1.15, 7.0), Vector3(2.45, 1.82, -4.2), _mat_hull_red)
	_add_box(visual_root, Vector3(0.28, 0.26, 7.0), Vector3(2.46, 1.95, -4.2), _mat_yellow)
	_add_box(visual_root, Vector3(0.24, 0.62, 7.0), Vector3(2.45, 3.82, -4.2), _mat_hull_red)
	for mz in [-7.2, -4.1, -1.0]:
		_add_box(visual_root, Vector3(0.26, 1.35, 0.55), Vector3(2.45, 2.95, mz), _mat_hull_red)
	_add_box(visual_root, Vector3(0.08, 1.25, 6.2), Vector3(2.45, 2.95, -4.1), _mat_glass)

	# Rear section (z = +0.9 .. +7.9)
	_add_box(visual_root, Vector3(0.24, 1.15, 7.0), Vector3(2.45, 1.82, 4.4), _mat_hull_red)
	_add_box(visual_root, Vector3(0.28, 0.26, 7.0), Vector3(2.46, 1.95, 4.4), _mat_yellow)
	_add_box(visual_root, Vector3(0.24, 0.62, 7.0), Vector3(2.45, 3.82, 4.4), _mat_hull_red)
	for mz in [1.15, 2.4, 5.1, 7.8]:
		_add_box(visual_root, Vector3(0.26, 1.35, 0.55), Vector3(2.45, 2.95, mz), _mat_hull_red)
	_add_box(visual_root, Vector3(0.08, 1.25, 6.4), Vector3(2.45, 2.95, 4.5), _mat_glass)

	# Doorway header above entry hatch (z in [-0.7, +0.9])
	_add_box(visual_root, Vector3(0.28, 0.62, 1.65), Vector3(2.45, 3.82, 0.1), _mat_hull_red)
	# Exterior Boarding Steps leading up to the entry door!
	_add_box(visual_root, Vector3(0.55, 0.12, 1.5), Vector3(2.85, 0.85, 0.1), _mat_dark_metal)
	_add_box(visual_root, Vector3(0.55, 0.12, 1.5), Vector3(3.15, 0.45, 0.1), _mat_dark_metal)

	# === ANIMATED HINGED CRUISER ENTRY DOOR (+X = 2.45, z = -0.7 .. +0.9) ===
	door_pivot = Node3D.new()
	door_pivot.position = Vector3(2.48, 1.25, -0.68)
	visual_root.add_child(door_pivot)
	_add_box(door_pivot, Vector3(0.16, 2.25, 1.56), Vector3(0.0, 1.12, 0.78), _mat_hull_red)
	_add_box(door_pivot, Vector3(0.20, 0.26, 1.58), Vector3(0.0, 0.70, 0.78), _mat_yellow)
	_add_box(door_pivot, Vector3(0.18, 0.72, 0.76), Vector3(0.0, 1.58, 0.78), _mat_glass)
	_add_box(door_pivot, Vector3(0.28, 0.14, 0.26), Vector3(0.04, 1.05, 1.38), _mat_rim) # Steel handle

	# === ROOF DECK & ELEVATED CONTROL CABIN ===
	# Main roof over Living, Dining, Sleeping, Storage (z = -4.2 .. +8.1)
	_add_box(visual_root, Vector3(5.12, 0.24, 12.3), Vector3(0.0, 4.15, 1.95), _mat_hull_red)
	# Elevated Cockpit Roof (z = -7.6 .. -4.0)
	_add_box(visual_root, Vector3(4.95, 0.22, 3.7), Vector3(0.0, 4.78, -5.8), _mat_hull_red)
	# Cockpit side risers connecting main roof to elevated roof
	_add_box(visual_root, Vector3(0.24, 0.75, 3.6), Vector3(-2.38, 4.35, -5.8), _mat_hull_red)
	_add_box(visual_root, Vector3(0.24, 0.75, 3.6), Vector3(2.38, 4.35, -5.8), _mat_hull_red)
	_add_box(visual_root, Vector3(4.95, 0.75, 0.22), Vector3(0.0, 4.45, -4.02), _mat_hull_red)

	# 3 Iconic Front Panoramic Clear Glass Windshields + Crimson Pillars!
	for px in [-2.35, -0.82, 0.82, 2.35]:
		_add_box(visual_root, Vector3(0.22, 1.95, 0.25), Vector3(px, 3.72, -7.62), _mat_hull_red, Vector3(-12, 0, 0))
	_add_box(visual_root, Vector3(4.7, 1.75, 0.08), Vector3(0.0, 3.72, -7.62), _mat_glass, Vector3(-12, 0, 0))
	# White double expedition brow stripes on cabin nose!
	_add_box(visual_root, Vector3(5.04, 0.09, 0.35), Vector3(0.0, 2.75, -7.82), _mat_int_white)
	_add_box(visual_root, Vector3(5.04, 0.07, 0.35), Vector3(0.0, 2.55, -7.82), _mat_int_white)

	# Roof Cargo Rails, Antenna & Twin Exhausts
	_add_box(visual_root, Vector3(0.08, 0.24, 10.5), Vector3(-2.25, 4.38, 1.8), _mat_dark_metal)
	_add_box(visual_root, Vector3(0.08, 0.24, 10.5), Vector3(2.25, 4.38, 1.8), _mat_dark_metal)
	_add_cyl(visual_root, 0.045, 2.8, Vector3(-1.85, 5.5, -3.2), _mat_rim)
	for ex in [-2.05, 2.05]:
		_add_cyl(visual_root, 0.11, 1.4, Vector3(ex, 4.65, -3.5), _mat_dark_metal)
	# Twin Front Headlight Housings
	for hx in [-1.55, 1.55]:
		_add_cyl(visual_root, 0.26, 0.32, Vector3(hx, 2.15, -8.25), _mat_rim, Vector3(90, 0, 0))
		_add_cyl(visual_root, 0.20, 0.10, Vector3(hx, 2.15, -8.38), _mat_dash_glow, Vector3(90, 0, 0))
	# Red Roof Beacon
	var mat_beacon := StandardMaterial3D.new()
	mat_beacon.albedo_color = Color(1.0, 0.22, 0.12)
	mat_beacon.emission_enabled = true
	mat_beacon.emission = Color(1.0, 0.18, 0.08)
	mat_beacon.emission_energy_multiplier = 2.4
	_add_cyl(visual_root, 0.20, 0.30, Vector3(0.0, 5.02, -5.8), mat_beacon)

	# ==========================================================
	# 5 WALKABLE INTERIOR ROOMS (Connected by Open Center Hallway!)
	# ==========================================================
	# Interior room partition frames (open center doorway width 1.5m + crisp Thai room signs!)
	var door_signs := [
		{"z": -3.95, "fwd": "ห้องขับรถ (COCKPIT)", "back": "ห้องนั่งเล่น"},
		{"z": -0.75, "fwd": "ห้องนั่งเล่น (LIVING)", "back": "ห้องอาหารและครัว"},
		{"z": 2.35,  "fwd": "ห้องอาหาร (DINING)", "back": "ห้องนอน"},
		{"z": 5.10,  "fwd": "ห้องนอน (SLEEPING)", "back": "ห้องเก็บเสบียงและช่าง"},
	]
	for ds in door_signs:
		var bz: float = ds["z"]
		_add_box(visual_root, Vector3(1.55, 2.75, 0.12), Vector3(-1.55, 2.65, bz), _mat_int_wall)
		_add_box(visual_root, Vector3(1.55, 2.75, 0.12), Vector3(1.55, 2.65, bz), _mat_int_wall)
		_add_box(visual_root, Vector3(1.65, 0.45, 0.12), Vector3(0.0, 3.82, bz), _mat_int_wall)
		_add_room_sign(ds["fwd"], Vector3(0.0, 3.82, bz + 0.09), 0.0)
		_add_room_sign(ds["back"], Vector3(0.0, 3.82, bz - 0.09), 180.0)

	# Exterior Doorway Sign so player sees the Cruiser boarding door immediately!
	_add_room_sign("ประตูขึ้นรถ SNOW CRUISER", Vector3(2.65, 3.82, 0.1), 90.0)

	# --- ROOM 1: ห้องขับรถล้ำสมัย (FUTURISTIC SCI-FI CONTROL COCKPIT: z = -7.5 .. -4.0, floor y = 2.05) ---
	_add_box(visual_root, Vector3(4.6, 0.18, 3.55), Vector3(0.0, 1.96, -5.75), _mat_int_floor)
	# 3 interior stairs stepping up from Living Room to Cockpit
	_add_box(visual_root, Vector3(1.4, 0.26, 0.36), Vector3(0.0, 1.38, -3.55), _mat_int_wood)
	_add_box(visual_root, Vector3(1.4, 0.26, 0.36), Vector3(0.0, 1.64, -3.85), _mat_int_wood)
	_add_box(visual_root, Vector3(1.4, 0.26, 0.36), Vector3(0.0, 1.90, -4.15), _mat_int_wood)

	_build_scifi_cockpit_console()

	# Driver (center panoramic view) & Navigator Captain Chairs
	for cx in [0.0, 1.38]:
		_add_box(visual_root, Vector3(0.68, 0.14, 0.62), Vector3(cx, 2.52, -5.58), _mat_int_sofa)
		_add_box(visual_root, Vector3(0.68, 0.78, 0.14), Vector3(cx, 2.92, -5.28), _mat_int_sofa)
		_add_box(visual_root, Vector3(0.42, 0.20, 0.14), Vector3(cx, 3.38, -5.28), _mat_dark_metal) # Headrest
		_add_cyl(visual_root, 0.09, 0.45, Vector3(cx, 2.28, -5.58), _mat_dark_metal)

	# --- ROOM 2: ห้องนั่งเล่น (LIVING ROOM / LOUNGE: z = -3.9 .. -0.8) ---
	# Real Poly Haven Mid-Century Lounge Chairs on Left + Low Coffee Table + Real Cast-Iron Barrel Stove Heater on Right!
	_spawn_gltf(visual_root, "res://assets/models/mid_century_lounge_chair/mid_century_lounge_chair.gltf", Vector3(-1.55, 1.30, -2.95), Vector3(0, 75, 0), Vector3(1.05, 1.05, 1.05))
	_spawn_gltf(visual_root, "res://assets/models/mid_century_lounge_chair/mid_century_lounge_chair.gltf", Vector3(-1.55, 1.30, -1.75), Vector3(0, 105, 0), Vector3(1.05, 1.05, 1.05))
	_add_box(visual_root, Vector3(0.65, 0.08, 1.25), Vector3(-0.75, 1.72, -2.35), _mat_int_wood)
	_add_cyl(visual_root, 0.10, 0.24, Vector3(-0.75, 1.88, -2.35), _mat_dash_glow)
	# Real Poly Haven Cast-Iron Barrel Stove Heater + warm glowing firebox light!
	_spawn_gltf(visual_root, "res://assets/models/barrel_stove/barrel_stove.gltf", Vector3(1.65, 1.30, -2.35), Vector3(0, -90, 0), Vector3(1.05, 1.05, 1.05))
	var stove_light := OmniLight3D.new()
	stove_light.position = Vector3(1.42, 1.75, -2.35)
	stove_light.light_color = Color(1.0, 0.45, 0.12)
	stove_light.light_energy = 1.6
	stove_light.omni_range = 4.2
	visual_root.add_child(stove_light)

	# --- ROOM 3: ห้องอาหารและครัว (DINING & GALLEY ROOM: z = -0.7 .. +2.3) ---
	_add_box(visual_root, Vector3(0.92, 0.92, 2.6), Vector3(-1.82, 1.76, 0.80), _mat_int_white)
	_add_box(visual_root, Vector3(0.58, 0.62, 2.6), Vector3(-1.98, 3.25, 0.80), _mat_int_white)
	_add_cyl(visual_root, 0.22, 0.24, Vector3(-1.62, 2.34, 0.65), _mat_dash_glow)
	# Real Poly Haven Wooden Dining Table & Chairs!
	_spawn_gltf(visual_root, "res://assets/models/dining_table/dining_table.gltf", Vector3(1.52, 1.30, 1.55), Vector3(0, 90, 0), Vector3(0.62, 0.95, 0.68))
	_spawn_gltf(visual_root, "res://assets/models/dining_chair_02/dining_chair_02.gltf", Vector3(0.92, 1.30, 1.55), Vector3(0, 90, 0), Vector3(0.95, 0.95, 0.95))

	# --- ROOM 4: ห้องนอน (SLEEPING QUARTERS: z = +2.4 .. +5.0) ---
	_add_box(visual_root, Vector3(1.15, 0.22, 2.25), Vector3(-1.68, 1.66, 3.70), _mat_int_bunk)
	_add_box(visual_root, Vector3(0.65, 0.14, 0.42), Vector3(-1.68, 1.84, 2.85), _mat_int_white)
	_add_box(visual_root, Vector3(1.15, 0.22, 2.25), Vector3(-1.68, 2.66, 3.70), _mat_int_bunk)
	_add_box(visual_root, Vector3(0.65, 0.14, 0.42), Vector3(-1.68, 2.84, 2.85), _mat_int_white)
	for post_z in [2.62, 4.78]:
		_add_cyl(visual_root, 0.055, 2.2, Vector3(-1.12, 2.35, post_z), _mat_int_wood)
	# Right side: Wardrobe Shelf + Real Poly Haven Medical Box!
	_add_box(visual_root, Vector3(0.75, 0.95, 1.35), Vector3(1.88, 1.78, 3.75), _mat_int_wood)
	_spawn_gltf(visual_root, "res://assets/models/medical_box/medical_box.gltf", Vector3(1.75, 2.26, 3.75), Vector3(0, -90, 0), Vector3(1.25, 1.25, 1.25))

	# --- ROOM 5: ห้องเก็บเสบียงและซ่อมบำรุง (STORAGE, FUEL & MACHINE SHOP: z = +5.1 .. +7.8) ---
	# Real Poly Haven Jerrycans, Ammo Supply Crates & Metal Tool Chest!
	_spawn_gltf(visual_root, "res://assets/models/ammo_box/ammo_box.gltf", Vector3(-1.55, 1.30, 6.25), Vector3(0, 15, 0), Vector3(1.35, 1.35, 1.35))
	_spawn_gltf(visual_root, "res://assets/models/metal_jerrycan/metal_jerrycan.gltf", Vector3(-1.15, 1.30, 5.65), Vector3(0, 35, 0), Vector3(1.25, 1.25, 1.25))
	_spawn_gltf(visual_root, "res://assets/models/metal_jerrycan/metal_jerrycan.gltf", Vector3(-1.65, 1.30, 5.65), Vector3(0, -15, 0), Vector3(1.25, 1.25, 1.25))
	_spawn_gltf(visual_root, "res://assets/models/metal_tool_chest/metal_tool_chest.gltf", Vector3(1.65, 1.30, 6.15), Vector3(0, -90, 0), Vector3(1.15, 1.15, 1.15))
	# Rear Tail Center: 2 Giant Sculpted Spare Tires (using real cruiser_wheel.glb!)
	for ti in range(2):
		var st_holder := Node3D.new()
		st_holder.position = Vector3(0.0, 1.54 + ti * 0.56, 7.05)
		visual_root.add_child(st_holder)
		var w_inst := _spawn_gltf(st_holder, "res://assets/models/cruiser/cruiser_wheel.glb", Vector3.ZERO, Vector3(0, 0, 90), Vector3(0.56, 0.56, 0.56))
		if w_inst:
			spare_tire_meshes.append(w_inst)

	# Real Hanging Industrial Ceiling Lamps + Warm Tungsten Lights across all 5 rooms!
	for lz in [-5.6, -2.3, 0.8, 3.7, 6.3]:
		var lamp_y := 3.98 if lz > -4.0 else 4.62
		_spawn_gltf(visual_root, "res://assets/models/hanging_industrial_lamp/hanging_industrial_lamp.gltf", Vector3(0.0, lamp_y, lz), Vector3.ZERO, Vector3(0.65, 0.65, 0.65))
		var cl := OmniLight3D.new()
		cl.position = Vector3(0.0, lamp_y - 0.35, lz)
		cl.light_color = Color(1.0, 0.82, 0.54)
		cl.light_energy = 1.45
		cl.omni_range = 6.2
		visual_root.add_child(cl)
		cabin_lights.append(cl)

	# Register all walkable interior interaction points (in visual_root local coordinates!)
	interior_interactables = [
		{"id": "drive_seat", "pos": Vector3(-0.4, 2.8, -5.6), "radius": 2.4},
		{"id": "heater",     "pos": Vector3(1.4, 2.0, -2.35), "radius": 2.2},
		{"id": "galley",     "pos": Vector3(-1.3, 2.0, 0.85), "radius": 2.3},
		{"id": "cruiser_door_in", "pos": Vector3(2.1, 2.0, 0.1), "radius": 2.1},
		{"id": "bunk",       "pos": Vector3(-1.1, 2.0, 3.70), "radius": 2.2},
		{"id": "medkit",     "pos": Vector3(1.3, 2.1, 3.75),  "radius": 2.1},
		{"id": "storage",    "pos": Vector3(-1.1, 2.0, 6.10), "radius": 2.3},
		{"id": "workbench",  "pos": Vector3(1.2, 2.0, 6.20),  "radius": 2.2},
		{"id": "spare_tire", "pos": Vector3(0.0, 1.9, 6.95),  "radius": 2.1},
	]

func _build_wheels() -> void:
	# Mount 4 Sculpted High-Poly Pneumatic Giant Snow Cruiser Wheels (cruiser_wheel.glb)!
	var wheel_coords := [
		Vector3(-2.62, 1.48, -3.55), # Front Left
		Vector3(2.62, 1.48, -3.55),  # Front Right
		Vector3(-2.62, 1.48, 3.95),  # Rear Left
		Vector3(2.62, 1.48, 3.95),   # Rear Right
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
	# Powerful twin polar night halogen beams slicing through dark volumetric mist!
	for hx in [-1.55, 1.55]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(hx, 2.25, -8.45)
		sl.rotation_degrees = Vector3(-8.5, 0.0, 0.0)
		sl.light_color = Color(1.0, 0.90, 0.70)
		sl.light_energy = 28.0
		sl.spot_range = 115.0
		sl.spot_angle = 38.0
		sl.spot_attenuation = 0.68
		sl.light_volumetric_fog_energy = 3.8
		visual_root.add_child(sl)
		headlights.append(sl)

	# Eerie crimson pulsing roof beacon casting red glow across night snowdrifts
	beacon_light = OmniLight3D.new()
	beacon_light.position = Vector3(0.0, 5.25, -5.8)
	beacon_light.light_color = Color(1.0, 0.16, 0.10)
	beacon_light.light_energy = 4.2
	beacon_light.omni_range = 22.0
	beacon_light.light_volumetric_fog_energy = 2.6
	visual_root.add_child(beacon_light)

	snow_spray_l = _create_snow_spray(Vector3(-2.55, 0.5, 5.5))
	snow_spray_r = _create_snow_spray(Vector3(2.55, 0.5, 5.5))
	exhaust_particles = _create_exhaust_particles(Vector3(-2.05, 5.45, -3.5))

func _create_snow_spray(pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.amount = 48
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
	p.amount = 22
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
	camera.far = 900.0
	add_child(camera)
	camera.current = true

func _build_track_ribbon() -> void:
	_track_mesh = ImmediateMesh.new()
	_track_inst = MeshInstance3D.new()
	_track_inst.mesh = _track_mesh
	_track_inst.top_level = true
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.72, 0.84, 0.55)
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
	_update_spare_tire_visuals()
	_snap_to_terrain(1.0)

func _build_scifi_cockpit_console() -> void:
	# Sleek wrap-around sci-fi Arctic Command Console with 3 live/glowing monitors, live 3D Radar, and 40+ backlit buttons!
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

	# Main Lower Console Desk + Angled Side Wing Consoles
	_add_box(visual_root, Vector3(4.35, 0.72, 0.92), Vector3(0.0, 2.42, -7.02), mat_console)
	_add_box(visual_root, Vector3(4.32, 0.14, 0.65), Vector3(0.0, 2.86, -7.08), mat_console, Vector3(24, 0, 0))
	# Angled Side Wings wrapping around cockpit!
	_add_box(visual_root, Vector3(0.75, 0.72, 1.45), Vector3(-1.82, 2.48, -6.20), mat_console, Vector3(0, 18, 0))
	_add_box(visual_root, Vector3(0.75, 0.72, 1.45), Vector3(1.82, 2.48, -6.20), mat_console, Vector3(0, -18, 0))
	# Glowing Cyan Ambient Accent Strip along dashboard brow
	_add_box(visual_root, Vector3(4.28, 0.028, 0.04), Vector3(0.0, 2.79, -6.56), mat_cyan)

	# === LIVE 3D RADAR SCREEN (SubViewport -> ViewportTexture on Center Cockpit Monitor!) ===
	var radar_vp := SubViewport.new()
	radar_vp.size = Vector2i(384, 384)
	radar_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	radar_vp.transparent_bg = false
	add_child(radar_vp)

	var radar_ctrl := RadarDisplay.new()
	radar_ctrl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	radar_ctrl.position = Vector2.ZERO
	radar_ctrl.size = Vector2(384, 384)
	radar_vp.add_child(radar_ctrl)

	var mat_radar_screen := StandardMaterial3D.new()
	mat_radar_screen.albedo_texture = radar_vp.get_texture()
	mat_radar_screen.emission_enabled = true
	mat_radar_screen.emission_texture = radar_vp.get_texture()
	mat_radar_screen.emission_energy_multiplier = 1.45
	mat_radar_screen.roughness = 0.08
	mat_radar_screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Center Radar Housing + Live Screen (Right above/beside the steering yoke!)
	_add_box(visual_root, Vector3(0.72, 0.56, 0.10), Vector3(0.0, 3.04, -6.92), mat_console, Vector3(-24, 0, 0))
	var radar_quad := MeshInstance3D.new()
	var rqm := QuadMesh.new()
	rqm.size = Vector2(0.64, 0.48)
	radar_quad.mesh = rqm
	radar_quad.material_override = mat_radar_screen
	radar_quad.position = Vector3(0.0, 3.05, -6.86)
	radar_quad.rotation_degrees = Vector3(-24, 0, 0)
	visual_root.add_child(radar_quad)

	# === LEFT & RIGHT HIGH-TECH TELEMETRY SCREENS ===
	var mat_left_scr := StandardMaterial3D.new()
	mat_left_scr.albedo_color = Color(0.04, 0.16, 0.22)
	mat_left_scr.emission_enabled = true
	mat_left_scr.emission = Color(0.10, 0.72, 0.92)
	mat_left_scr.emission_energy_multiplier = 1.15
	_add_box(visual_root, Vector3(0.92, 0.44, 0.09), Vector3(-1.02, 3.00, -6.86), mat_console, Vector3(-22, 16, 0))
	_add_box(visual_root, Vector3(0.84, 0.36, 0.04), Vector3(-1.00, 3.01, -6.82), mat_left_scr, Vector3(-22, 16, 0))
	# Telemetry bars on Left Screen
	for bi in range(4):
		_add_box(visual_root, Vector3(0.62 - bi * 0.08, 0.032, 0.02), Vector3(-1.02, 3.10 - bi * 0.065, -6.79), cockpit_led_mats[bi % 3], Vector3(-22, 16, 0))

	var mat_right_scr := StandardMaterial3D.new()
	mat_right_scr.albedo_color = Color(0.14, 0.10, 0.04)
	mat_right_scr.emission_enabled = true
	mat_right_scr.emission = Color(0.92, 0.58, 0.14)
	mat_right_scr.emission_energy_multiplier = 1.05
	_add_box(visual_root, Vector3(0.92, 0.44, 0.09), Vector3(1.02, 3.00, -6.86), mat_console, Vector3(-22, -16, 0))
	_add_box(visual_root, Vector3(0.84, 0.36, 0.04), Vector3(1.00, 3.01, -6.82), mat_right_scr, Vector3(-22, -16, 0))
	for bi in range(5):
		var bar_h := 0.08 + float((bi * 37) % 10) * 0.018
		_add_box(visual_root, Vector3(0.08, bar_h, 0.02), Vector3(0.76 + bi * 0.12, 2.95, -6.78), mat_emerald if bi < 3 else mat_amber, Vector3(-22, -16, 0))

	# === 36+ ILLUMINATED BACKLIT COCKPIT BUTTONS & TOGGLE SWITCHES ON CONSOLE ===
	for row in range(2):
		for col in range(14):
			var bx := -1.55 + col * 0.24
			if absf(bx) < 0.24:
				continue # Leave clean space for steering column
			var by := 2.82 + row * 0.06
			var bz := -6.66 - row * 0.10
			var m_led: StandardMaterial3D = cockpit_led_mats[(col + row * 2) % cockpit_led_mats.size()]
			_add_box(visual_root, Vector3(0.09, 0.032, 0.06), Vector3(bx, by, bz), m_led, Vector3(24, 0, 0))

	# Side Wing Rocker Switches & Throttle Levers!
	for s_i in range(6):
		_add_box(visual_root, Vector3(0.08, 0.03, 0.08), Vector3(-1.58, 2.86, -6.45 + s_i * 0.16), cockpit_led_mats[s_i % 4])
		_add_box(visual_root, Vector3(0.08, 0.03, 0.08), Vector3(1.58, 2.86, -6.45 + s_i * 0.16), cockpit_led_mats[(s_i + 1) % 4])
	# Dual Heavy Sci-Fi Throttle & Torque Levers on Right Console
	for tx in [0.56, 0.68]:
		_add_cyl(visual_root, 0.022, 0.28, Vector3(tx, 2.92, -6.62), _mat_rim, Vector3(-18, 0, 0))
		_add_box(visual_root, Vector3(0.09, 0.055, 0.06), Vector3(tx, 3.05, -6.58), mat_amber)

	# === OVERHEAD COCKPIT SWITCH BANK (Above the 3 Windshields!) ===
	_add_box(visual_root, Vector3(3.4, 0.24, 0.55), Vector3(0.0, 4.54, -6.92), mat_console, Vector3(28, 0, 0))
	for oc in range(10):
		var ox := -1.25 + oc * 0.28
		_add_box(visual_root, Vector3(0.09, 0.03, 0.05), Vector3(ox, 4.44, -6.78), cockpit_led_mats[oc % 4], Vector3(28, 0, 0))

	# === FUTURISTIC MULTI-BUTTON STEERING YOKE ===
	steering_wheel_node = Node3D.new()
	steering_wheel_node.position = Vector3(0.0, 2.84, -6.38)
	steering_wheel_node.rotation_degrees = Vector3(22, 0, 0)
	visual_root.add_child(steering_wheel_node)
	_add_box(steering_wheel_node, Vector3(0.56, 0.065, 0.055), Vector3(0.0, -0.06, 0.0), mat_console)
	_add_box(steering_wheel_node, Vector3(0.075, 0.30, 0.06), Vector3(-0.27, 0.06, 0.0), mat_console, Vector3(0, 0, -8))
	_add_box(steering_wheel_node, Vector3(0.075, 0.30, 0.06), Vector3(0.27, 0.06, 0.0), mat_console, Vector3(0, 0, 8))
	_add_cyl(steering_wheel_node, 0.085, 0.06, Vector3(0.0, -0.04, 0.02), mat_cyan, Vector3(90, 0, 0))
	_add_box(steering_wheel_node, Vector3(0.05, 0.04, 0.07), Vector3(-0.26, 0.12, 0.02), mat_amber)
	_add_box(steering_wheel_node, Vector3(0.05, 0.04, 0.07), Vector3(0.26, 0.12, 0.02), mat_emerald)

func _add_room_sign(txt: String, pos: Vector3, yaw_deg: float) -> void:
	var lb := Label3D.new()
	lb.text = txt
	lb.font = load("res://assets/fonts/ui_bold.ttf")
	lb.font_size = 30
	lb.pixel_size = 0.008
	lb.modulate = Color(1.0, 0.92, 0.56)
	lb.outline_size = 6
	lb.outline_modulate = Color(0.06, 0.10, 0.16)
	lb.position = pos
	lb.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	visual_root.add_child(lb)

func _on_player_mode_changed(new_mode: int) -> void:
	if new_mode == GameState.PlayerMode.DRIVING:
		camera.current = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		GameState.cruiser_door_open = false
		GameState.current_room_name = "ห้องขับรถ (กำลังขับ Snow Cruiser)"
		cam_yaw_offset = 0.0
		cam_pitch_deg = -7.0 if GameState.camera_view == GameState.CameraView.FIRST_PERSON else 15.0

func _update_spare_tire_visuals() -> void:
	for i in range(spare_tire_meshes.size()):
		spare_tire_meshes[i].visible = (i < GameState.spare_tires)

func add_trauma(amount: float) -> void:
	shake_trauma = minf(1.0, shake_trauma + amount)

func get_exterior_door_world_pos() -> Vector3:
	return visual_root.to_global(Vector3(3.15, 1.35, 0.1))

func get_interior_entry_local_pos() -> Vector3:
	return Vector3(0.55, 1.28, 0.1)

func get_interior_floor_y(local_z: float) -> float:
	# Smooth ramp up the 3 cockpit steps from z = -3.4 to -4.3!
	if local_z <= -4.25:
		return 2.05
	elif local_z < -3.35:
		var t := clampf((-3.35 - local_z) / 0.90, 0.0, 1.0)
		return lerpf(1.28, 2.05, t)
	return 1.28

func get_room_name_at_local_z(local_z: float) -> String:
	if local_z < -3.95: return "ห้องขับรถ (Control Cabin)"
	elif local_z < -0.75: return "ห้องนั่งเล่น (Living Room)"
	elif local_z < 2.35: return "ห้องอาหารและครัว (Dining & Galley)"
	elif local_z < 5.10: return "ห้องนอน (Sleeping Quarters)"
	else: return "ห้องเก็บเสบียงและช่าง (Storage & Workshop)"

func clamp_interior_walk(local_pos: Vector3) -> Vector3:
	var p := local_pos
	p.z = clampf(p.z, -6.25, 6.75)
	# Constrain X inside hallway doorways at partition bulkheads!
	var near_bulkhead := (
		absf(p.z - (-3.95)) < 0.34 or
		absf(p.z - (-0.75)) < 0.34 or
		absf(p.z - 2.35) < 0.34 or
		absf(p.z - 5.10) < 0.34
	)
	if near_bulkhead:
		p.x = clampf(p.x, -0.58, 0.58)
	else:
		p.x = clampf(p.x, -1.65, 1.65)
	p.y = get_interior_floor_y(p.z)
	return p

func toggle_door() -> void:
	GameState.cruiser_door_open = not GameState.cruiser_door_open
	AudioManager.play_sfx("click")
	GameState.notify("ประตูรถ Snow Cruiser: " + ("เปิด" if GameState.cruiser_door_open else "ปิด"), "info")

func is_point_inside_exterior_box(world_p: Vector3) -> bool:
	var lp := visual_root.to_local(world_p)
	return absf(lp.x) < 2.85 and absf(lp.z) < 8.4

func push_outside_hull(world_p: Vector3) -> Vector3:
	var lp := visual_root.to_local(world_p)
	if absf(lp.x) < 2.85 and absf(lp.z) < 8.4:
		var dx := 2.95 - absf(lp.x)
		var dz := 8.5 - absf(lp.z)
		if dx < dz:
			lp.x = 2.95 * (1.0 if lp.x >= 0.0 else -1.0)
		else:
			lp.z = 8.5 * (1.0 if lp.z >= 0.0 else -1.0)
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
			cam_distance = clampf(cam_distance - 1.5, 12.0, 30.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_distance = clampf(cam_distance + 1.5, 12.0, 30.0)
	elif event is InputEventMouseMotion and (_mouse_dragging or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		cam_yaw_offset -= event.relative.x * 0.0045
		if GameState.camera_view == GameState.CameraView.FIRST_PERSON:
			cam_yaw_offset = clampf(cam_yaw_offset, -1.1, 1.1)
			cam_pitch_deg = clampf(cam_pitch_deg - event.relative.y * 0.14, -18.0, 22.0)
		else:
			cam_pitch_deg = clampf(cam_pitch_deg + event.relative.y * 0.16, 6.0, 42.0)

	if event.is_action_pressed("toggle_lights"):
		GameState.headlights_on = not GameState.headlights_on
		AudioManager.play_sfx("click")
		GameState.notify("ไฟหน้ารถ: " + ("เปิด" if GameState.headlights_on else "ปิด"), "info")
	elif event.is_action_pressed("toggle_heater"):
		GameState.cycle_heater()
	elif event.is_action_pressed("launch_flare"):
		_launch_flare()
	elif event.is_action_pressed("interact"):
		if not GameState.can_switch_mode():
			return
		# Stand up from driver's seat to walk around inside the Snow Cruiser!
		get_viewport().set_input_as_handled()
		if absf(velocity_fwd) < 4.5:
			velocity_fwd = 0.0
			AudioManager.play_sfx("click")
			GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_IN_CRUISER)
			GameState.notify("ลุกจากเบาะคนขับแล้ว — เดินสำรวจห้องนั่งเล่น ห้องอาหาร ห้องนอน และห้องเก็บเสบียงได้", "info")
		else:
			GameState.notify("กรุณาชะลอรถให้เกือบหยุด (กด Space เบรก) ก่อนลุกจากเบาะคนขับ!", "warn")

func _launch_flare() -> void:
	if GameState.flares <= 0:
		GameState.notify("ไม่มีพลุส่องสว่างเหลือแล้ว!", "warn")
		return
	GameState.flares -= 1
	AudioManager.play_sfx("flare")
	GameState.notify("ยิงพลุส่องสว่างขึ้นฟ้าแล้ว!", "good")
	if world_ref and world_ref.has_method("spawn_flare"):
		world_ref.spawn_flare(global_position + Vector3(0, 5.2, 0), -visual_root.global_transform.basis.z)

func _process(delta: float) -> void:
	# Animate exterior boarding door!
	if door_pivot:
		var target_d := deg_to_rad(-108.0) if GameState.cruiser_door_open else 0.0
		door_angle = lerpf(door_angle, target_d, delta * 7.5)
		door_pivot.rotation.y = door_angle

	# Heater grille glow brightness
	if heater_glow_mat:
		heater_glow_mat.emission_energy_multiplier = float(GameState.heater_level) * 1.15

	# Roof beacon & headlights
	var t := Time.get_ticks_msec() * 0.001
	var pulse := 0.40 + 0.60 * pow(0.5 + 0.5 * sin(t * 4.5), 2.0)
	beacon_light.light_energy = (1.6 + 4.4 * pulse) if GameState.headlights_on else 0.5
	for hl in headlights:
		hl.visible = GameState.headlights_on and (GameState.fuel > 0.05 or GameState.phase == GameState.Phase.TITLE)

	var engine_running := (GameState.fuel > 0.05 and (GameState.player_mode == GameState.PlayerMode.DRIVING or GameState.phase == GameState.Phase.TITLE))
	exhaust_particles.emitting = engine_running

	if GameState.phase == GameState.Phase.PLAYING and GameState.player_mode == GameState.PlayerMode.DRIVING:
		_update_driving(delta)
	else:
		velocity_fwd = lerpf(velocity_fwd, 0.0, delta * 4.0)
		GameState.current_speed_kmh = velocity_fwd * 3.6
		snow_spray_l.emitting = false
		snow_spray_r.emitting = false

	_update_camera(delta)
	GameState.vehicle_pos = global_position
	GameState.vehicle_heading_rad = heading_rad
	GameState.vehicle_heading_deg = rad_to_deg(heading_rad)

func _on_touch_exit_seat() -> void:
	if GameState.phase != GameState.Phase.PLAYING or GameState.player_mode != GameState.PlayerMode.DRIVING:
		return
	if not GameState.can_switch_mode():
		return
	if absf(velocity_fwd) < 4.5:
		velocity_fwd = 0.0
		AudioManager.play_sfx("click")
		GameState.set_player_mode(GameState.PlayerMode.ON_FOOT_IN_CRUISER)
		GameState.notify("ลุกจากเบาะคนขับแล้ว — เดินสำรวจห้องในรถได้", "info")
	else:
		GameState.notify("กรุณากดเบรกให้รถหยุดก่อนลุกจากเบาะคนขับ!", "warn")

func _on_touch_flare() -> void:
	if GameState.phase == GameState.Phase.PLAYING and GameState.player_mode == GameState.PlayerMode.DRIVING:
		_launch_flare()

func _on_touch_lights() -> void:
	if GameState.phase == GameState.Phase.PLAYING and GameState.player_mode == GameState.PlayerMode.DRIVING:
		GameState.headlights_on = not GameState.headlights_on
		AudioManager.play_sfx("click")
		GameState.notify("ไฟหน้ารถ: " + ("เปิด" if GameState.headlights_on else "ปิด"), "info")

func _update_driving(delta: float) -> void:
	crevasse_recover_cooldown = maxf(0.0, crevasse_recover_cooldown - delta)

	# Touch camera drag while driving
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

	var slope_resistance := slope_grad * (5.0 if GameState.low_gear else 11.5)
	var snow_drag := 1.45 + GameState.storm_intensity * 0.65

	if braking:
		velocity_fwd = move_toward(velocity_fwd, 0.0, 18.0 * delta)
	elif has_fuel and absf(throttle) > 0.05:
		velocity_fwd += (throttle * accel - slope_resistance) * delta
		var burn := (0.34 + absf(throttle) * 0.42 + maxf(slope_grad, 0.0) * 0.6) * GameState.get_weight_ratio()
		if GameState.low_gear:
			burn *= 1.22
		GameState.fuel = maxf(0.0, GameState.fuel - burn * delta)
		if GameState.fuel <= 0.05 and GameState.reserve_fuel > 1.0:
			GameState.notify("น้ำมันถังหลักหมด! กด [E] ลุกไปถ่ายน้ำมันสำรองใน 'ห้องเก็บเสบียง'", "danger")
	else:
		velocity_fwd -= slope_resistance * 0.55 * delta
		velocity_fwd = move_toward(velocity_fwd, 0.0, snow_drag * delta)

	velocity_fwd = clampf(velocity_fwd, max_rev, max_fwd)

	steer_angle = lerpf(steer_angle, steer_in * 0.44, delta * 6.5)
	if steering_wheel_node:
		steering_wheel_node.rotation.z = steer_angle * 2.4
	var turn_authority := clampf(absf(velocity_fwd) / 4.0, 0.0, 1.0)
	var dir_sign := 1.0 if velocity_fwd >= -0.05 else -1.0
	heading_rad += steer_angle * 1.12 * turn_authority * dir_sign * delta

	var step := Vector3(-sin(heading_rad), 0.0, -cos(heading_rad)) * velocity_fwd * delta
	var next_pos := global_position + step

	# Avoid driving straight through Station Alpha buildings/warehouse!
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

	if speed_abs > 1.5:
		GameState.tire_integrity = maxf(0.0, GameState.tire_integrity - 0.030 * speed_abs * delta)
		GameState.engine_integrity = maxf(0.0, GameState.engine_integrity - 0.016 * speed_abs * delta)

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
		# Unobstructed heroic front-left 3/4 view showcasing the curved Snow Cruiser, pneumatic tires, and Supply Warehouse!
		var angle := -0.62 + sin(orbit_t) * 0.16
		var target_cam := global_position + Vector3(sin(angle) * 16.5, 3.6, -cos(angle) * 16.5)
		camera.global_position = camera.global_position.lerp(target_cam, delta * 3.0)
		camera.look_at(global_position + Vector3(1.2, 2.5, -1.0), Vector3.UP)
		return

	if GameState.player_mode != GameState.PlayerMode.DRIVING:
		return

	camera.current = true

	if GameState.camera_view == GameState.CameraView.FIRST_PERSON:
		# === 1st-PERSON SCI-FI COCKPIT VIEW showing the live 3D Radar, Glowing Console & 3 Windshields! ===
		var eye_pos := visual_root.to_global(Vector3(0.0, 3.44, -5.68))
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
		# === 3rd-PERSON CHASE CAMERA ===
		if not _mouse_dragging and absf(velocity_fwd) > 2.0:
			cam_yaw_offset = lerpf(cam_yaw_offset, 0.0, delta * 1.4)
		var total_yaw := heading_rad + cam_yaw_offset
		var pitch_rad := deg_to_rad(clampf(cam_pitch_deg, 6.0, 42.0))
		var offset := Vector3(
			sin(total_yaw) * cos(pitch_rad),
			sin(pitch_rad),
			cos(total_yaw) * cos(pitch_rad)
		) * cam_distance
		var desired_pos := global_position + Vector3(0, 3.8, 0) + offset
		if world_ref and world_ref.has_method("get_terrain_height"):
			var cam_ground: float = world_ref.get_terrain_height(desired_pos.x, desired_pos.z) + 1.8
			desired_pos.y = maxf(desired_pos.y, cam_ground)
		camera.global_position = camera.global_position.lerp(desired_pos, delta * 5.8) + shake_vec
		var look_ahead := global_position + Vector3(-sin(heading_rad) * 4.0, 3.2, -cos(heading_rad) * 4.0)
		camera.look_at(look_ahead, Vector3.UP)
