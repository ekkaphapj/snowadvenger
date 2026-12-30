extends Node3D
class_name SnowCruiser

@export var world_ref: Node3D

# Vehicle physics parameters
var velocity_fwd: float = 0.0
var steer_angle: float = 0.0
var crew: CrewManager
var auto_driver: CrewMember = null # a companion at the wheel
var auto_stop_z: float = -INF
var auto_where: String = ""
var heading_rad: float = 0.0
var current_pitch: float = 0.0
var current_roll: float = 0.0
var wheel_spin: float = 0.0
var shake_trauma: float = 0.0
var turret: Turret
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
var _cockpit_display: CockpitDisplay
var _display_timer: float = 0.0
var _mat_seat: Material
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
var warm_up_interior: bool = false # see Main._warm_up_rest()
var _track_inst: MeshInstance3D
var _track_points_l: Array[Vector3] = []
var _track_points_r: Array[Vector3] = []
var _last_track_pos: Vector3 = Vector3(9999, 0, 9999)

# Shared Materials
var _mat_hull: ShaderMaterial
var _mat_dish: Material
var _mat_accent: Material
var _mat_yellow: Material
var _mat_glass: StandardMaterial3D
var _mat_glass_ext: ShaderMaterial
var _mat_rubber: Material
var _mat_void: StandardMaterial3D
var _mat_trim: Material
var _mat_tail_light: StandardMaterial3D
var _mat_lamp: StandardMaterial3D
var _mat_beacon: StandardMaterial3D
var _mat_dash_glow: StandardMaterial3D
var _mat_rim: Material
var _mat_dark_metal: Material
var _mat_int_white: Material
var _mat_door_frame: Material
var _mat_cab_trim: Material
var _mat_solar: StandardMaterial3D

var control: ControlRoom          # cameras and gauges on the upper deck
var _glass_parts: Array[MeshInstance3D] = []
var _furnished: bool = false

const FP_PITCH_DEG: float = -7.0 # resting view: road in the middle, instruments along the bottom edge
const DECK1_Y: float = 1.28
const DECK2_Y: float = 3.85
# Staircase between the decks (cruiser-local). It climbs towards the front (-Z).
const STAIR_X_MIN: float = -1.73
const STAIR_X_MAX: float = -0.57
const STAIR_Z_BOTTOM: float = 0.25
const STAIR_Z_TOP: float = -2.25

func _ready() -> void:
	_create_materials()
	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	kind = "" # nothing yet
	set_vehicle(GameState.vehicle)
	GameState.interior_action_performed.connect(func(_id): _update_spare_tire_visuals())
	_build_camera()
	_build_track_ribbon()

	GameState.player_mode_changed.connect(_on_player_mode_changed)
	GameState.camera_view_changed.connect(func(v):
		if GameState.player_mode == GameState.PlayerMode.DRIVING:
			cam_yaw_offset = 0.0
			cam_pitch_deg = FP_PITCH_DEG if v == GameState.CameraView.FIRST_PERSON else 15.0
	)
	NetworkManager.driver_claim_result.connect(_on_driver_claim_result)
	GameState.touch_interact_pressed.connect(_on_touch_exit_seat)
	GameState.touch_flare_pressed.connect(_on_touch_flare)
	GameState.armor_changed.connect(show_suits)
	GameState.touch_lights_pressed.connect(_on_touch_lights)

# ------------------------------------------------------------------ which vehicle
# Each truck is built once below its own node and kept, so changing one's mind on the menu is instant.
const PARTS := ["body", "door_pivot", "_interior_root", "_glass_root", "_glass_parts", "steering_wheel_node", "stove_fire_light", "_cockpit_display", "_radar_vp",
	"wheels", "front_wheel_pivots", "spare_tire_meshes", "headlights", "cabin_lights", "beacon_light", "snow_spray_l", "snow_spray_r", "exhaust_particles",
	"interior_doors", "interior_box_colliders", "interior_circle_colliders", "interior_interactables", "control", "turret", "_furnished", "_mat_hull", "suits"]

var kind: String = "polar"
var plan: Dictionary = Vehicles.LIST["polar"]
var body: Node3D
var busy: bool = false       # the inside of a vehicle is being built
var _built: Dictionary = {}  # kind -> the parts named above
var _may_furnish: bool = false
var suits: Array[MeshInstance3D] = [] # armour on the rack; the ones in use are hidden

func set_vehicle(k: String) -> void:
	# Swaps the truck. Whoever is aboard has to get out first (see CrewManager.reset).
	if k == kind and body != null:
		return
	if body != null:
		var kept := {}
		for n in PARTS:
			kept[n] = get(n)
		_built[kind] = kept
		body.visible = false
		body.process_mode = Node.PROCESS_MODE_DISABLED
		snow_spray_l.emitting = false
		snow_spray_r.emitting = false
	kind = k
	plan = Vehicles.of(k)
	door_angle = 0.0
	if _built.has(k):
		for n in PARTS:
			set(n, _built[k][n])
		body.visible = true
		body.process_mode = Node.PROCESS_MODE_INHERIT
	else:
		_build_body()
	_glass_ready = false
	_cabin_order.clear()
	_last_cabin_lp = Vector3(INF, INF, INF)
	_update_interior_visibility()
	if _may_furnish and not _furnished:
		await build_interior()

func _build_body() -> void:
	for n in ["_glass_parts", "wheels", "front_wheel_pivots", "spare_tire_meshes", "headlights", "cabin_lights", "interior_doors", "interior_box_colliders", "interior_circle_colliders", "interior_interactables", "suits"]:
		var empty: Array = get(n).duplicate() # keeps the element type
		empty.clear()
		set(n, empty)
	for n in ["door_pivot", "steering_wheel_node", "stove_fire_light", "_cockpit_display", "_radar_vp", "control", "turret"]:
		set(n, null)
	_furnished = false
	body = Node3D.new()
	body.name = "Body_" + kind
	visual_root.add_child(body)
	_interior_root = Node3D.new() # furnished later, see build_interior()
	_interior_root.name = "Interior"
	_interior_root.visible = false
	body.add_child(_interior_root)
	if kind == "rover":
		_mat_hull = Scenery.shader_material("res://assets/shaders/cruiser_metal.gdshader", {"paint_color": Color(0.66, 0.615, 0.54), "frost_amount": 0.30, "panels": Vector2(4.3, 9.1), "ledges": Vector2(5.62, 4.50), "detail_leather": load("res://assets/life/detail_leather.webp"), "detail_wood": load("res://assets/life/detail_wood.webp")})
		RoverBody.exterior(self)
	else:
		_mat_hull = Scenery.shader_material("res://assets/shaders/cruiser_metal.gdshader", {"paint_color": Color(0.33, 0.375, 0.42), "frost_amount": 0.42, "detail_leather": load("res://assets/life/detail_leather.webp"), "detail_wood": load("res://assets/life/detail_wood.webp")})
		CruiserBody.exterior(self)
	_glass_root = Scenery.merge(body, _glass_parts, "Glass", 0.0, false)
	_build_wheels()
	_build_lights_and_particles()

func build_interior() -> void:
	# Everything inside, and the parts of the vehicle that only matter once somebody is playing.
	_may_furnish = true
	busy = true
	await get_tree().process_frame
	Decor.in_truck = true
	if kind == "rover":
		RoverBody.rooms(self)
	else:
		CruiserBody.rooms(self)
		_register_stations()
	Decor.in_truck = false
	turret = Turret.new()
	turret.cruiser = self
	body.add_child(turret)
	turret.position = plan["turret"]
	Scenery.forget_slabs()
	var keep: Array = [steering_wheel_node, control]
	for d in interior_doors:
		Scenery.merge_below(d["pivot"], [], "Merged", 0.0, false)
		keep.append(d["pivot"])
	keep.append_array(spare_tire_meshes)
	keep.append_array(suits)
	Scenery.merge_below(_interior_root, keep, "Rooms", 0.0, false)
	for n in [steering_wheel_node] + suits:
		if n is GeometryInstance3D:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif n:
			for mi in n.find_children("*", "GeometryInstance3D", true, false):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for l in cabin_lights:
		l.set_meta("full", l.light_energy)
	_last_cabin_lp = Vector3(INF, INF, INF)
	_furnished = true
	_glass_ready = false
	_update_spare_tire_visuals()
	show_suits()
	_update_interior_visibility()
	await get_tree().process_frame
	busy = false

func show_suits() -> void:
	var free := GameState.suits_free()
	for i in range(suits.size()):
		suits[i].visible = i < free
	_show_charge()

func _show_charge() -> void:
	for i in range(mini(suits.size(), GameState.rack_power.size())):
		(suits[i].material_override as ShaderMaterial).set_shader_parameter("charge", GameState.rack_power[i] * 0.01)

func floor_y(deck: int) -> float:
	return Vehicles.F if kind == "rover" else (DECK1_Y if deck == 1 else DECK2_Y)

func _snow_mat() -> StandardMaterial3D:
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.91, 0.94, 0.98)
	snow.roughness = 0.8
	return snow

func _create_materials() -> void:
	_mat_glass_ext = Scenery.shader_material("res://assets/shaders/glass_exterior.gdshader")

	# outside, under the sky
	_mat_accent = Decor.finish([Color(0.95, 0.27, 0.04), 0.34, 0.0, "paint"], 0.0)
	_mat_yellow = Decor.finish([Color(0.95, 0.42, 0.04), 0.30, 0.0, "paint"], 0.0)
	_mat_rubber = Decor.finish([Color(0.030, 0.031, 0.034), 0.72, 0.0, "leather"], 0.0)
	_mat_void = _plain(Color(0.006, 0.006, 0.007), 1.0)
	_mat_void.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_trim = Decor.finish([Color(0.060, 0.068, 0.078), 0.42, 0.2, "leather"], 0.0)
	_mat_int_white = Decor.finish([Color(0.80, 0.82, 0.82), 0.40, 0.0, "paint"], 0.0)
	_mat_dish = Decor.finish([Color(0.34, 0.36, 0.38), 0.38, 0.5, "brushed"], 0.0)
	_mat_solar = _plain(Color(0.012, 0.03, 0.09), 0.12)
	_mat_solar.metallic = 0.4
	_mat_rim = Decor.finish([Color(0.62, 0.65, 0.68), 0.30, 0.8, "brushed"], 0.0)
	_mat_dark_metal = Decor.finish([Color(0.085, 0.095, 0.11), 0.42, 0.6, "leather"], 0.0)
	# inside
	_mat_seat = Decor.finish(Decor.LOOK["hide"], 2.0)
	_mat_door_frame = Decor.finish(Decor.LOOK["satin"], 2.0)
	_mat_cab_trim = Decor.finish([Color(0.115, 0.125, 0.14), 0.62, 0.0, "leather"], 2.0)

	_mat_tail_light = _lit(Color(0.9, 0.05, 0.03), Color(1.0, 0.06, 0.02), 1.6)
	_mat_lamp = _lit(Color(1.0, 0.95, 0.85), Color(1.0, 0.90, 0.72), 1.5)
	_mat_beacon = _lit(Color(1.0, 0.40, 0.08), Color(1.0, 0.36, 0.05), 2.6)
	_mat_dash_glow = _lit(Color(1.0, 0.80, 0.40), Color(1.0, 0.68, 0.24), 1.4)
	heater_glow_mat = _lit(Color(1.0, 0.42, 0.12), Color(1.0, 0.36, 0.06), 1.8)

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.albedo_color = Color(0.05, 0.09, 0.12, 0.07) # dark tint: stays clear when lamps or the sun hit it
	_mat_glass.metallic_specular = 0.25
	_mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_glass.roughness = 0.04
	_mat_glass.cull_mode = BaseMaterial3D.CULL_DISABLED

func _plain(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _lit(c: Color, e: Color, power: float) -> StandardMaterial3D:
	var m := _plain(c, 0.5)
	m.emission_enabled = true
	m.emission = e
	m.emission_energy_multiplier = power
	return m

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if mat == _mat_hull or mat == _mat_glass or mat == _mat_glass_ext or (mat is ShaderMaterial and (mat.shader.resource_path.ends_with("room.gdshader") or mat.shader.resource_path.ends_with("room_cabin.gdshader"))):
		var bm := BoxMesh.new() # panels that must meet without a visible joint
		bm.size = size
		mi.mesh = bm
	else:
		mi.mesh = Scenery.slab(size, clampf(minf(size.x, minf(size.y, size.z)) * 0.38, 0.003, 0.05) if mat == _mat_seat else -1.0)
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
	cm.radial_segments = 10 if radius < 0.03 else 20
	cm.rings = 0
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _spawn_prop(parent: Node3D, prop: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> void:
	# Light meshes made from assets/models by tools/bake_props.gd
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/props/%s.res" % prop)
	mi.set_meta("prop", true)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	parent.add_child(mi)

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

func _add_room_sign(txt: String, pos: Vector3, yaw_deg: float, px_sz: float = 0.0052) -> void:
	var lb := Label3D.new()
	lb.text = txt
	lb.font = load("res://assets/fonts/ui_bold.ttf")
	lb.font_size = 48
	lb.pixel_size = px_sz / 2.0
	lb.modulate = Color(0.95, 0.97, 1.0)
	lb.outline_size = 10
	lb.outline_modulate = Color(0.04, 0.06, 0.10)
	lb.double_sided = false
	lb.position = pos
	lb.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	_interior_root.add_child(lb)

func _add_partition_with_door(door_id: String, door_name: String, deck: int, bz: float, fwd_sign: String, back_sign: String, door_x: float = 0.0, wall_h: float = 2.41, wall: Material = null) -> void:
	var fy := floor_y(deck)
	var w := 1.18
	var h := 2.08
	var p := _interior_root
	if wall == null:
		wall = CruiserBody.partition_material()
	var l := door_x - w * 0.5
	var r := door_x + w * 0.5
	_add_box(p, Vector3(l + 2.26, wall_h, 0.12), Vector3((l - 2.26) * 0.5, fy + wall_h * 0.5, bz), wall)
	_add_box(p, Vector3(2.26 - r, wall_h, 0.12), Vector3((r + 2.26) * 0.5, fy + wall_h * 0.5, bz), wall)
	_add_box(p, Vector3(w, wall_h - h, 0.12), Vector3(door_x, fy + (h + wall_h) * 0.5, bz), wall)
	for x in [l, r]:
		_add_box(p, Vector3(0.09, h + 0.06, 0.18), Vector3(x, fy + h * 0.5, bz), _mat_door_frame)
	_add_box(p, Vector3(w + 0.18, 0.09, 0.18), Vector3(door_x, fy + h + 0.03, bz), _mat_door_frame)
	_add_box(p, Vector3(w, 0.03, 0.18), Vector3(door_x, fy + 0.010, bz), Decor.mat("steel"))
	var led_mat := _lit(Color(1.0, 0.35, 0.16), Color(1.0, 0.26, 0.10), 2.4)
	_add_box(p, Vector3(0.05, 0.16, 0.16), Vector3(r + 0.13, fy + 1.20, bz), led_mat)
	_add_room_sign(fwd_sign, Vector3(door_x, fy + h + 0.20, bz + 0.075), 0.0, 0.0050)
	_add_room_sign(back_sign, Vector3(door_x, fy + h + 0.20, bz - 0.075), 180.0, 0.0050)

	# White door with a round window, a steel band and a lever handle
	var pivot := Node3D.new()
	pivot.position = Vector3(l + 0.05, fy, bz)
	p.add_child(pivot)
	var dw := w - 0.10
	_add_box(pivot, Vector3(dw, h - 0.05, 0.06), Vector3(dw * 0.5, h * 0.5, 0.0), Decor.mat("plate"))
	_add_box(pivot, Vector3(dw, 0.20, 0.068), Vector3(dw * 0.5, 1.02, 0.0), Decor.mat("steel"))
	_add_box(pivot, Vector3(dw, 0.26, 0.068), Vector3(dw * 0.5, 0.16, 0.0), Decor.mat("steel"))
	_add_cyl(pivot, 0.21, 0.09, Vector3(dw * 0.5, 1.56, 0.0), _mat_door_frame, Vector3(90, 0, 0))
	_add_cyl(pivot, 0.165, 0.10, Vector3(dw * 0.5, 1.56, 0.0), Decor.mat("ice"), Vector3(90, 0, 0))
	for z in [-0.06, 0.06]:
		_add_cyl(pivot, 0.012, 0.15, Vector3(dw - 0.14, 1.02, z), Decor.mat("dark"), Vector3(0, 0, 90))
		_add_box(pivot, Vector3(0.05, 0.18, 0.02), Vector3(dw - 0.08, 1.02, z * 0.7), Decor.mat("dark"))

	interior_doors.append({
		"id": door_id, "name": door_name, "deck": deck, "z": bz, "x_center": door_x, "half_w": w * 0.5,
		"pos": Vector3(door_x, fy + 1.1, bz), "pivot": pivot, "led_mat": led_mat, "open": false, "angle": 0.0
	})

func _add_solid_box(deck: int, min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	interior_box_colliders.append({"deck": deck, "min_x": min_x, "max_x": max_x, "min_z": min_z, "max_z": max_z})

func _register_stations() -> void:
	interior_interactables = [
		# Deck 1 Stations
		{"id": "cruiser_door_in", "deck": 1, "pos": Vector3(2.0, DECK1_Y + 0.8, 0.10),   "radius": 2.1},
		{"id": "armor",           "deck": 1, "pos": Vector3(1.40, DECK1_Y + 0.8, 0.85),  "radius": 1.0},
		{"id": "gun_locker",      "deck": 1, "pos": Vector3(1.9, DECK1_Y + 0.8, -1.40),  "radius": 1.5},
		{"id": "workbench",       "deck": 1, "pos": Vector3(0.9, DECK1_Y + 0.8, -3.70),  "radius": 2.4},
		{"id": "galley",          "deck": 1, "pos": Vector3(-0.9, DECK1_Y + 0.8, 2.65),  "radius": 2.2},
		{"id": "medkit",          "deck": 1, "pos": Vector3(1.0, DECK1_Y + 0.8, 5.48),   "radius": 2.2},
		{"id": "storage",         "deck": 1, "pos": Vector3(-0.8, DECK1_Y + 0.8, 7.65),  "radius": 2.2},
		{"id": "spare_tire",      "deck": 1, "pos": Vector3(0.0, DECK1_Y + 0.8, 7.75),   "radius": 1.9},
		# Deck 2 Stations
		{"id": "drive_seat",      "deck": 2, "pos": Vector3(0.0, DECK2_Y + 0.8, -5.55),  "radius": 2.4},
		{"id": "co_seat",         "deck": 2, "pos": Vector3(1.38, DECK2_Y + 0.8, -5.00),  "radius": 1.05},
		{"id": "radio_chart",     "deck": 2, "pos": Vector3(1.0, DECK2_Y + 0.8, -1.65),  "radius": 2.2},
		{"id": "control",         "deck": 2, "pos": Vector3(-1.0, DECK2_Y + 0.8, 3.05),  "radius": 1.7},
		{"id": "heater",          "deck": 2, "pos": Vector3(1.3, DECK2_Y + 0.8, 2.50),   "radius": 1.5},
		{"id": "bunk",            "deck": 2, "pos": Vector3(-0.8, DECK2_Y + 0.8, 6.55),  "radius": 2.2},
	]

func _sweep_dash(profile: PackedVector2Array, half_width: float, with_uv: bool) -> ArrayMesh:
	# Sweeps a (z, y) profile sideways along a gentle arc that wraps around the driver.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	for p in range(profile.size() - 1):
		st.set_smooth_group(p)
		for i in range(segs):
			var q: Array[Vector3] = []
			var uv: Array[Vector2] = []
			for c in [[i, p], [i + 1, p], [i, p + 1], [i + 1, p + 1]]:
				var u := float(c[0]) / segs
				var x := lerpf(-half_width, half_width, u)
				q.append(Vector3(x, profile[c[1]].y, profile[c[1]].x + 0.10 * x * x))
				uv.append(Vector2(u, float(c[1]) / (profile.size() - 1)))
			for v in [0, 1, 2, 1, 3, 2]:
				if with_uv:
					st.set_uv(uv[v])
				st.add_vertex(q[v])
	st.generate_normals()
	return st.commit()

func _build_cockpit(base_y: float) -> void:
	var shell := Decor.finish([Color(0.070, 0.076, 0.086), 0.55, 0.0, "leather"], 2.0)
	var trim := Decor.mat("steel")
	var accent := StandardMaterial3D.new()
	accent.albedo_color = Color(0.10, 0.45, 0.55)
	accent.emission_enabled = true
	accent.emission = Color(0.20, 0.80, 1.0)
	accent.emission_energy_multiplier = 0.9

	# Low wraparound dashboard. Its top stays well under the driver's line of sight.
	var dash := MeshInstance3D.new()
	dash.mesh = _sweep_dash(PackedVector2Array([
		Vector2(-7.62, 0.58), Vector2(-7.08, 0.74), Vector2(-7.00, 0.73), # cowl and brow over the glass
		Vector2(-6.80, 0.43), Vector2(-6.80, 0.38), Vector2(-6.98, 0.30), Vector2(-7.10, 0.0),
	]), 2.24, false)
	dash.material_override = shell
	dash.position.y = base_y
	_interior_root.add_child(dash)
	var strip := MeshInstance3D.new()
	strip.mesh = _sweep_dash(PackedVector2Array([Vector2(-6.796, 0.412), Vector2(-6.796, 0.400)]), 2.20, false)
	strip.material_override = accent
	strip.position.y = base_y
	_interior_root.add_child(strip)

	# One continuous instrument display set into the slope facing the driver
	_radar_vp = SubViewport.new()
	_radar_vp.size = Vector2i(1800, 300) if not GameState.is_mobile else Vector2i(1200, 200)
	_radar_vp.disable_3d = true
	_radar_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	body.add_child(_radar_vp)
	_cockpit_display = CockpitDisplay.new()
	_cockpit_display.size = Vector2(_radar_vp.size)
	_radar_vp.add_child(_cockpit_display)
	var screen := StandardMaterial3D.new()
	screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen.albedo_texture = _radar_vp.get_texture()
	screen.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var glass := MeshInstance3D.new()
	glass.mesh = _sweep_dash(PackedVector2Array([Vector2(-6.972, 0.705), Vector2(-6.796, 0.441)]), 0.95, true)
	glass.material_override = screen
	glass.position.y = base_y
	_interior_root.add_child(glass)

	# Slim armrest with two levers between the seats
	_add_box(_interior_root, Vector3(0.22, 0.07, 0.62), Vector3(0.69, base_y + 0.56, -5.95), shell)
	_add_box(_interior_root, Vector3(0.10, 0.50, 0.40), Vector3(0.69, base_y + 0.28, -5.95), shell)
	for lz: float in [-6.08, -5.88]:
		_add_cyl(_interior_root, 0.012, 0.13, Vector3(0.69, base_y + 0.65, lz), trim, Vector3(-14, 0, 0))
		_add_cyl(_interior_root, 0.026, 0.05, Vector3(0.69, base_y + 0.72, lz - 0.017), shell, Vector3(-14, 0, 0))

	# Two bucket seats
	for cx: float in [0.0, 1.38]:
		_add_cyl(_interior_root, 0.07, 0.40, Vector3(cx, base_y + 0.20, -5.52), trim)
		_add_box(_interior_root, Vector3(0.50, 0.12, 0.50), Vector3(cx, base_y + 0.45, -5.50), _mat_seat, Vector3(-4, 0, 0))
		_add_box(_interior_root, Vector3(0.46, 0.76, 0.11), Vector3(cx, base_y + 0.86, -5.21), _mat_seat, Vector3(9, 0, 0))
		_add_box(_interior_root, Vector3(0.28, 0.17, 0.09), Vector3(cx, base_y + 1.36, -5.13), _mat_seat, Vector3(9, 0, 0))
		_add_box(_interior_root, Vector3(0.18, 0.10, 0.03), Vector3(cx, base_y + 1.25, -5.15), trim, Vector3(9, 0, 0))
		_add_box(_interior_root, Vector3(0.30, 0.60, 0.13), Vector3(cx, base_y + 0.86, -5.21), _mat_accent, Vector3(9, 0, 0))
		_add_box(_interior_root, Vector3(0.27, 0.57, 0.14), Vector3(cx, base_y + 0.86, -5.21), _mat_seat, Vector3(9, 0, 0))
		for side: float in [-1.0, 1.0]:
			_add_box(_interior_root, Vector3(0.09, 0.15, 0.48), Vector3(cx + side * 0.25, base_y + 0.49, -5.50), _mat_seat, Vector3(-4, 0, 0))
			_add_box(_interior_root, Vector3(0.09, 0.62, 0.17), Vector3(cx + side * 0.235, base_y + 0.82, -5.24), _mat_seat, Vector3(9, 0, 0))

	# Steering yoke: open at the top so it never covers the display
	steering_wheel_node = Node3D.new()
	steering_wheel_node.position = Vector3(0.0, base_y + 0.55, -6.50)
	steering_wheel_node.rotation_degrees = Vector3(-24, 0, 0)
	steering_wheel_node.set_meta("grip", Vector2(0.165, 0.02))
	_interior_root.add_child(steering_wheel_node)
	steering_wheel_node.set_meta("pull", 0.36)
	_add_cyl(steering_wheel_node, 0.030, 0.66, Vector3(0.0, 0.0, -0.33), trim, Vector3(90, 0, 0))
	_add_box(steering_wheel_node, Vector3(0.30, 0.045, 0.035), Vector3(0.0, -0.01, 0.0), shell)
	_add_box(steering_wheel_node, Vector3(0.10, 0.075, 0.045), Vector3.ZERO, trim)
	for side: float in [-1.0, 1.0]:
		_add_cyl(steering_wheel_node, 0.021, 0.18, Vector3(side * 0.165, 0.03, 0.0), shell, Vector3(0, 0, side * 10))
		_add_box(steering_wheel_node, Vector3(0.014, 0.05, 0.046), Vector3(side * 0.163, 0.02, 0.0), accent)

func _update_interior_visibility() -> void:
	var show := false
	match GameState.player_mode:
		GameState.PlayerMode.ON_FOOT_IN_CRUISER:
			show = not (GameState.riding and GameState.camera_view == GameState.CameraView.THIRD_PERSON)
		GameState.PlayerMode.DRIVING:
			show = GameState.camera_view == GameState.CameraView.FIRST_PERSON
		GameState.PlayerMode.ON_FOOT_OUTSIDE:
			show = GameState.cruiser_door_open and GameState.player_world_pos.distance_to(global_position) < 13.0
	if GameState.phase == GameState.Phase.TITLE or GameState.gunning:
		show = false
	show = (show or warm_up_interior) and _furnished
	# From inside, a turned wheel would poke through the floor.
	var rolling := warm_up_interior or not (show and GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE)
	if wheels[0].visible != rolling:
		for w in wheels:
			w.visible = rolling
	if _interior_root.visible == show and _glass_ready:
		return
	_glass_ready = true
	_interior_root.visible = show
	for g in _glass_root.get_children():
		g.material_override = _mat_glass if show else _mat_glass_ext
	_display_timer = 0.0

func get_track_material() -> Material:
	return _track_inst.material_override

func set_exterior_light(day_factor: float, sky_tint: Color) -> void:
	_mat_glass_ext.set_shader_parameter("lamp_glow", lerpf(1.05, 0.22, day_factor))
	_mat_glass_ext.set_shader_parameter("sky_tint", sky_tint)
	_lamp_strength = lerpf(1.0, 0.06, day_factor)

func _build_wheels() -> void:
	for z: float in plan["axles"]:
		for side: float in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.position = Vector3(side * float(plan["track"]), CruiserBody.WHEEL_R, z)
			body.add_child(pivot)
			if z < 0.0:
				front_wheel_pivots.append(pivot)
			var m := MeshInstance3D.new()
			m.mesh = CruiserBody.wheel_mesh(self)
			pivot.add_child(m)
			wheels.append(m)

func _build_lights_and_particles() -> void:
	var lamps: Vector3 = plan["lamps"]
	for hx: float in [-lamps.x, lamps.x]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(hx, lamps.y, lamps.z)
		sl.rotation_degrees = Vector3(-8.5, 0.0, 0.0)
		sl.light_color = Color(1.0, 0.90, 0.70)
		sl.light_energy = 28.0
		sl.spot_range = 115.0
		sl.spot_angle = 38.0
		sl.spot_attenuation = 0.68
		sl.shadow_enabled = not GameState.is_web
		sl.shadow_bias = 0.06
		sl.light_volumetric_fog_energy = 3.8
		body.add_child(sl)
		headlights.append(sl)

	beacon_light = OmniLight3D.new()
	beacon_light.position = plan["beacon"]
	beacon_light.light_color = Color(1.0, 0.40, 0.10)
	beacon_light.light_energy = 4.2
	beacon_light.omni_range = 22.0
	beacon_light.light_volumetric_fog_energy = 2.6
	body.add_child(beacon_light)

	snow_spray_l = _create_snow_spray(Vector3(-float(plan["track"]), 0.4, 8.6))
	snow_spray_r = _create_snow_spray(Vector3(float(plan["track"]), 0.4, 8.6))
	exhaust_particles = _create_exhaust_particles(plan["exhaust"])

func _create_snow_spray(pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.amount = 36
	p.lifetime = 0.85
	p.emitting = false
	var pm := Scenery.particle_material()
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
	body.add_child(p)
	return p

func _create_exhaust_particles(pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.amount = 20
	p.lifetime = 1.4
	p.emitting = true
	var pm := Scenery.particle_material()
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
	body.add_child(p)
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
	stop_autopilot()
	auto_stop_z = -INF
	global_position = start_pos
	velocity_fwd = 0.0
	steer_angle = 0.0
	heading_rad = 0.0
	current_pitch = 0.0
	current_roll = 0.0
	shake_trauma = 0.0
	if turret:
		turret.reset()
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
		GameState.current_room_name = "ห้องขับรถ (กำลังขับ)"
		cam_yaw_offset = 0.0
		cam_pitch_deg = FP_PITCH_DEG if GameState.camera_view == GameState.CameraView.FIRST_PERSON else 15.0

func _on_driver_claim_result(accepted: bool, _notice: String) -> void:
	# Someone else took the seat first: stand up again instead of steering a vehicle we do not control.
	if not accepted and auto_driver:
		var who := auto_driver
		stop_autopilot()
		who.stop_driving()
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
	return plan["entry"]

func get_cockpit_stand_local_pos() -> Vector3:
	return plan["stand"]

func get_deck_for_y(local_y: float) -> int:
	return 2 if local_y >= 2.65 and plan["decks"] == 2 else 1

func cabin_box(lp: Vector3) -> Array:
	# How far the camera behind somebody's shoulder may go: [front, back, ceiling]
	if kind == "rover":
		return [-4.9, 9.3, Vehicles.F + (2.20 if lp.z < 1.35 else 2.80)]
	return [-5.85, 9.35, 3.55] if get_deck_for_y(lp.y) == 1 and not is_on_stairs(lp) else [-7.05, 8.15, 6.12]

func get_room_name_at_local_pos(lp: Vector3) -> String:
	if kind == "rover":
		if lp.z < -3.2: return "ห้องขับรถ"
		elif lp.z < -0.35 and lp.x < 0.45: return "ห้องควบคุมและเรดาร์"
		elif lp.z < 1.35: return "โถงทางเข้าและตู้อาวุธ"
		elif lp.z < 4.65: return "ห้องครัวและโต๊ะกินข้าว"
		elif lp.z < 6.95: return "ห้องเก็บเสบียงและอุปกรณ์"
		return "ห้องนอน 3 เตียง"
	if is_on_stairs(lp):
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
		elif lp.z < 4.85: return "ชั้น 2: ห้องควบคุมระบบรถและกล้องวงจรปิด"
		else: return "ชั้น 2: ห้องนอนชั้นบน (Captain's Bunk Quarters)"

func toggle_interior_door(door: Dictionary) -> void:
	door["open"] = not door["open"]
	AudioManager.play_sfx("click")
	if NetworkManager.is_multiplayer:
		var did := str(door["id"])
		NetworkManager.mark_local_override("door:" + did)
		NetworkManager.send_action("toggle_door", {"door_id": did})
	GameState.notify("%s: %sแล้ว" % [door["name"], "เปิด" if door["open"] else "ปิด"], "info")

func is_on_stairs(lp: Vector3) -> bool:
	return plan["decks"] == 2 and (lp.x > STAIR_X_MIN - 0.10 and lp.x < STAIR_X_MAX and lp.z >= STAIR_Z_TOP - 0.05 and lp.z <= STAIR_Z_BOTTOM + 0.05
		and lp.y > DECK1_Y + 0.05 and lp.y < DECK2_Y - 0.05)

func resolve_interior_walk(old_pos: Vector3, new_pos: Vector3) -> Vector3:
	var p := new_pos
	var on_width: bool = plan["decks"] == 2 and p.x > STAIR_X_MIN - 0.10 and p.x < STAIR_X_MAX
	var on_stairs := is_on_stairs(old_pos)
	var entering_bottom := old_pos.y < 2.2 and on_width and p.z <= STAIR_Z_BOTTOM + 0.05 and p.z >= STAIR_Z_BOTTOM - 0.45
	var entering_top := old_pos.y > 3.1 and on_width and p.z >= STAIR_Z_TOP and p.z <= STAIR_Z_TOP + 0.45

	if on_stairs or entering_bottom or entering_top:
		if p.z > STAIR_Z_BOTTOM + 0.05:
			p.y = DECK1_Y
			old_pos.y = DECK1_Y
		elif p.z < STAIR_Z_TOP:
			p.y = DECK2_Y
			old_pos.y = DECK2_Y
		else:
			p.x = clampf(p.x, STAIR_X_MIN + 0.14, STAIR_X_MAX - 0.14)
			var t := clampf((STAIR_Z_BOTTOM - p.z) / (STAIR_Z_BOTTOM - STAIR_Z_TOP), 0.0, 1.0)
			p.y = lerpf(DECK1_Y, DECK2_Y, t)
			return p

	var deck := get_deck_for_y(old_pos.y)
	p.y = floor_y(deck)

	# Hull exterior limits per deck
	p.x = clampf(p.x, -1.95, 1.95)
	if kind == "rover":
		p.z = clampf(p.z, -4.75, 9.35)
	elif deck == 1:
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
		NetworkManager.send_action("toggle_door", {"door_id": "exterior", "open": GameState.cruiser_door_open})
	GameState.notify("ประตูรถ: " + ("เปิด" if GameState.cruiser_door_open else "ปิด"), "info")

func is_point_inside_exterior_box(world_p: Vector3) -> bool:
	var lp := visual_root.to_local(world_p)
	return absf(lp.x) < 3.15 and lp.z > -8.9 and lp.z < 11.1 and lp.y < 7.6

func push_outside_hull(world_p: Vector3, more: float = 0.0) -> Vector3: # more: for something wide
	var lp := visual_root.to_local(world_p)
	if absf(lp.x) < 2.85 + more and lp.z > -8.6 - more and lp.z < 10.8 + more:
		var dx := 2.95 + more - absf(lp.x)
		var dz_front := absf(lp.z - (-8.7 - more))
		var dz_back := absf(lp.z - (10.9 + more))
		if dx < minf(dz_front, dz_back):
			lp.x = (2.95 + more) * (1.0 if lp.x >= 0.0 else -1.0)
		elif dz_front < dz_back:
			lp.z = -8.7 - more
		else:
			lp.z = 10.9 + more
		var wp := visual_root.to_global(lp)
		wp.y = world_p.y
		return wp
	return world_p

## The nearest point of the hull, for whatever wants to tear at it.
func hull_point(world_p: Vector3) -> Vector3:
	var lp := visual_root.to_local(world_p)
	return visual_root.to_global(Vector3(clampf(lp.x, -2.9, 2.9), 0.4, clampf(lp.z, -8.6, 10.8)))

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

	if GameState.gunning:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G:
		GameState.gun_wanted.emit()
	elif event.is_action_pressed("toggle_lights"):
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
	var origin := global_position + Vector3(0, plan["beacon"].y + 0.2, 0)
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
		GameState.notify("ลุกจากเบาะคนขับแล้ว — เดินในรถ หรือให้เพื่อนผลัดขึ้นขับแทนได้", "info")
	else:
		GameState.notify("กรุณากดเบรกให้รถหยุดก่อนลุกจากเบาะคนขับ!", "warn")

func _on_touch_flare() -> void:
	if GameState.phase == GameState.Phase.PLAYING and GameState.player_mode == GameState.PlayerMode.DRIVING:
		_launch_flare()

func _on_touch_lights() -> void:
	if GameState.phase == GameState.Phase.PLAYING and GameState.player_mode == GameState.PlayerMode.DRIVING:
		GameState.toggle_headlights()

var _last_cabin_lp: Vector3 = Vector3(INF, INF, INF)
var _cabin_order: Array[OmniLight3D] = []

func _cockpit_visible_to_player() -> bool:
	if warm_up_interior or GameState.player_mode == GameState.PlayerMode.DRIVING:
		return true
	if GameState.player_mode != GameState.PlayerMode.ON_FOOT_IN_CRUISER:
		return false
	var lp := visual_root.to_local(GameState.player_world_pos)
	if kind == "rover":
		return lp.z < -1.0
	return lp.y >= 2.65 and lp.z < -1.5

func _update_cabin_lights(delta: float) -> void:
	if not _interior_root.visible or cabin_lights.size() <= 4:
		return
	var lp: Vector3
	if warm_up_interior:
		lp = plan["seat"]
	elif GameState.player_mode == GameState.PlayerMode.DRIVING:
		lp = plan["seat"]
	elif GameState.player_mode == GameState.PlayerMode.ON_FOOT_IN_CRUISER:
		lp = visual_root.to_local(GameState.player_world_pos)
	else:
		lp = plan["entry"]
	var snap := _cabin_order.is_empty()
	if _cabin_order.size() != cabin_lights.size() or lp.distance_squared_to(_last_cabin_lp) > 0.16:
		_last_cabin_lp = lp
		_cabin_order = cabin_lights.duplicate()
		_cabin_order.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool:
			var da := absf(a.position.z - lp.z) + (24.0 if absf(a.position.y - lp.y - 1.5) > 2.2 else 0.0)
			var db := absf(b.position.z - lp.z) + (24.0 if absf(b.position.y - lp.y - 1.5) > 2.2 else 0.0)
			return da < db)
	var step := 1.0 if snap else minf(1.0, delta * 9.0)
	for i in range(_cabin_order.size()):
		var l: OmniLight3D = _cabin_order[i]
		var full: float = float(l.get_meta("full", l.light_energy))
		var target := full if i < 4 else 0.0
		if absf(l.light_energy - target) > 0.01:
			l.light_energy = lerpf(l.light_energy, target, step)
		else:
			l.light_energy = target
		l.visible = l.light_energy > 0.03

func _process(delta: float) -> void:
	_update_interior_visibility()
	_update_cabin_lights(delta)
	_display_timer -= delta
	if _cockpit_display and _interior_root.visible and _display_timer <= 0.0 and _cockpit_visible_to_player():
		_display_timer = 0.05 # 20 updates a second is plenty for instruments
		_cockpit_display.queue_redraw()
		_radar_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# Animate exterior boarding door!
	if door_pivot:
		var target_d := deg_to_rad(-108.0) if GameState.cruiser_door_open else 0.0
		if absf(door_angle - target_d) > 0.001:
			door_angle = lerpf(door_angle, target_d, delta * 7.5)
			door_pivot.rotation.y = door_angle

	# Smoothly animate all 7 armored bulkhead hatch doors + green/red status LEDs!
	if _interior_root.visible:
		for d in interior_doors:
			var is_open := bool(d["open"])
			var t_a := deg_to_rad(95.0) if is_open else 0.0
			if absf(float(d["angle"]) - t_a) > 0.001:
				d["angle"] = lerpf(float(d["angle"]), t_a, delta * 8.0)
				d["pivot"].rotation.y = float(d["angle"])
			if d.has("led_mat") and d.get("_led_open", null) != is_open:
				d["_led_open"] = is_open
				var lm: StandardMaterial3D = d["led_mat"]
				lm.albedo_color = Color(0.20, 0.98, 0.52) if is_open else Color(1.0, 0.30, 0.14)
				lm.emission = Color(0.12, 0.92, 0.44) if is_open else Color(1.0, 0.22, 0.08)

	# Cozy flickering stove firelight!
	var t_f := Time.get_ticks_msec() * 0.001
	if stove_fire_light and _interior_root.visible:
		var flk := 0.85 + 0.15 * sin(t_f * 13.0) + 0.08 * cos(t_f * 23.0)
		stove_fire_light.light_energy = (0.35 + float(GameState.heater_level) * 0.95) * flk
	if heater_glow_mat and _interior_root.visible:
		heater_glow_mat.emission_energy_multiplier = float(GameState.heater_level) * 1.15

	var pulse := 0.40 + 0.60 * pow(0.5 + 0.5 * sin(t_f * 4.5), 2.0)
	beacon_light.light_energy = ((1.6 + 4.4 * pulse) if GameState.headlights_on else 0.5) * _lamp_strength
	if _interior_root.visible and GameState.player_mode != GameState.PlayerMode.ON_FOOT_OUTSIDE:
		beacon_light.light_energy *= 0.12 # the roof shields the people inside
	var high_beam := GameState.is_night_time() or GameState.storm_intensity > 0.25 or GameState.time_of_day < 6.8 or GameState.time_of_day > 17.2
	var allow_hl_shadow: bool = (not GameState.is_web) and high_beam and (world_ref == null or not bool(world_ref.get("lean")))
	for hl in headlights:
		hl.visible = GameState.headlights_on and (GameState.fuel > 0.05 or GameState.phase == GameState.Phase.TITLE)
		hl.light_energy = 13.0 if high_beam else 2.0
		if hl.shadow_enabled != allow_hl_shadow:
			hl.shadow_enabled = allow_hl_shadow

	var engine_running := (GameState.fuel > 0.05 and (GameState.player_mode == GameState.PlayerMode.DRIVING or auto_driver != null or GameState.phase == GameState.Phase.TITLE))
	exhaust_particles.emitting = engine_running

	if GameState.phase == GameState.Phase.PLAYING and NetworkManager.is_multiplayer and not NetworkManager.is_local_driver() and not NetworkManager.is_vehicle_owner():
		_apply_remote_cruiser_state(delta)
	elif GameState.phase == GameState.Phase.PLAYING and (GameState.player_mode == GameState.PlayerMode.DRIVING or auto_driver != null):
		_update_driving(delta)
	else:
		# Nobody at the wheel. In a shared game one player still answers for the truck: it must come to rest there,
		# not play back its own last report, or it would "drive on" for ever with its doors shut.
		_track_owner = ""
		velocity_fwd = move_toward(lerpf(velocity_fwd, 0.0, minf(1.0, delta * 4.0)), 0.0, delta * 0.5)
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

	_turn_wheel()
	if _interior_root.visible and Engine.get_process_frames() % 20 == 0:
		_show_charge()
	_update_camera(delta)
	GameState.vehicle_pos = global_position
	GameState.vehicle_heading_rad = heading_rad
	GameState.vehicle_heading_deg = rad_to_deg(heading_rad)

func _turn_wheel() -> void:
	# The wheel in the cab. Straight ahead it is never quite still: the driver keeps correcting for the ground.
	if steering_wheel_node:
		# Somebody else at the wheel has it pulled out on its column, to where their arms reach.
		# In front of our own eyes it stays low, clear of the instruments.
		if not steering_wheel_node.has_meta("home"):
			steering_wheel_node.set_meta("home", steering_wheel_node.position)
		steering_wheel_node.position = steering_wheel_node.get_meta("home") + (Vector3.ZERO if GameState.player_mode == GameState.PlayerMode.DRIVING else steering_wheel_node.basis.z * float(steering_wheel_node.get_meta("pull")))
		var t := Time.get_ticks_msec() * 0.001
		var busy := (sin(t * 1.9) * 0.6 + sin(t * 3.7 + 1.0) * 0.4) * 0.055 * clampf(absf(velocity_fwd) / 6.0, 0.0, 1.0)
		steering_wheel_node.rotation.z = steer_angle * 2.4 + busy

func _apply_remote_cruiser_state(delta: float) -> void:
	var r: Dictionary = NetworkManager.latest_room
	if r.is_empty():
		return
	var was := heading_rad
	if NetworkManager.vehicle_owner_id != _track_owner: # another driver, another clock
		_track_owner = NetworkManager.vehicle_owner_id
		_track.clear()
	_track.add(float(r.get("vts", 0.0)), Vector3(float(r.get("vx", global_position.x)), float(r.get("vy", global_position.y)), float(r.get("vz", global_position.z))),
		float(r.get("heading", heading_rad)), Vector3(float(r.get("pitch", 0.0)), float(r.get("roll", 0.0)), float(r.get("speed", 0.0))))
	if _track.step(delta):
		# Taking over from our own steering: ease into it rather than jump.
		global_position = _track.pos if global_position.distance_to(_track.pos) > 12.0 else global_position.lerp(_track.pos, minf(1.0, delta * 16.0))
		heading_rad = lerp_angle(heading_rad, _track.yaw, minf(1.0, delta * 16.0))
		current_pitch = lerpf(current_pitch, _track.extra.x, minf(1.0, delta * 16.0))
		current_roll = lerpf(current_roll, _track.extra.y, minf(1.0, delta * 16.0))
		velocity_fwd = _track.extra.z
	visual_root.rotation = Vector3(current_pitch, heading_rad, current_roll)
	wheel_spin -= (velocity_fwd / CruiserBody.WHEEL_R) * delta
	for w in wheels:
		w.rotation.x = wheel_spin
	# How far the driver has turned the wheel shows in how fast the truck comes round.
	var seen := 0.0
	if absf(velocity_fwd) > 0.6 and delta > 0.0:
		seen = clampf(angle_difference(was, heading_rad) / delta / (1.12 * clampf(absf(velocity_fwd) / 4.0, 0.15, 1.0)) * signf(velocity_fwd), -0.44, 0.44)
	steer_angle = lerpf(steer_angle, seen, minf(1.0, delta * 5.0))
	for fp in front_wheel_pivots:
		fp.rotation.y = steer_angle * (0.75 if fp.position.z < -5.0 else 0.5)
	var spd := absf(velocity_fwd)
	snow_spray_l.emitting = spd > 2.2
	snow_spray_r.emitting = spd > 2.2
	GameState.current_speed_kmh = velocity_fwd * 3.6
	GameState.distance_remaining = maxf(0.0, global_position.z - GameState.DESTINATION_Z)
	_update_tracks()
	if global_position.distance_to(Vector3(0.0, global_position.y, GameState.DESTINATION_Z)) < 36.0:
		GameState.trigger_victory()

var _track := NetTrack.new()
var _track_owner: String = ""

## On the move with somebody at the wheel.
func rolling() -> bool:
	var driven := GameState.player_mode == GameState.PlayerMode.DRIVING or auto_driver != null or (NetworkManager.is_multiplayer and NetworkManager.driver_id != "")
	return driven and absf(GameState.current_speed_kmh) > 6.0

func start_autopilot(who: CrewMember) -> void:
	auto_driver = who
	GameState.npc_driving = true

func stop_autopilot() -> void:
	if auto_driver and NetworkManager.is_multiplayer and NetworkManager.is_local_driver() and GameState.player_mode != GameState.PlayerMode.DRIVING:
		NetworkManager.driver_id = ""
		NetworkManager.driver_name = ""
		NetworkManager.mark_local_override("driver")
		NetworkManager.send_action("release_driver")
	auto_driver = null
	GameState.npc_driving = false
	steer_angle = 0.0

func _road_x(z: float) -> float:
	# The middle of the valley, and the bridge wherever there is a crevasse.
	var x: float = world_ref.get_corridor_center_x(z)
	for cr in world_ref.crevasses:
		var near: float = 1.0 - smoothstep(26.0, 85.0, absf(z - float(cr["z"])))
		if near > 0.0:
			x = lerpf(x, float(cr["bridge_x"]), near)
	return x

func _autopilot() -> Vector3:
	# x: throttle, y: steering, z: brake
	var speed := absf(velocity_fwd)
	var p := global_position
	if GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE or GameState.fuel <= 0.05 or (SharedWorld.I and SharedWorld.I.friends().any(func(f): return not f.aboard)):
		return Vector3(0, 0, 1) # wait for whoever got off
	if p.z <= maxf(auto_stop_z, world_ref.gate_shut + 40.0) + maxf(1.0, speed * speed / 26.0):
		if speed < 0.4:
			var who := auto_driver
			stop_autopilot()
			who.stop_driving()
			who.say("drive_arrive")
			GameState.notify("ถึงจุดแวะแล้ว: " + auto_where, "good")
		return Vector3(0, 0, 1)
	var tz := p.z - (13.0 + speed * 1.0)
	var to := Vector2(_road_x(tz) - p.x, tz - p.z)
	var err := wrapf(atan2(-to.x, -to.y) - heading_rad, -PI, PI)
	var want := 13.5 * float(auto_driver.data["drive"])
	want *= clampf(1.15 - absf(err) * 1.6, 0.3, 1.0)
	want *= lerpf(1.0, 0.55, GameState.storm_intensity)
	for cr in world_ref.crevasses:
		var ahead := p.z - float(cr["z"])
		if ahead > -20.0 and ahead < 60.0:
			want = minf(want, 7.0)
	if GameState.active_avalanche:
		want = 18.0
	for b in GameState.radar_boulders: # let a boulder roll past
		var d: Vector3 = b - p
		if d.z < -4.0 and d.z > -26.0 and absf(d.x) < 14.0:
			want = 0.0
	return Vector3(clampf((want - velocity_fwd) * 0.8, 0.0, 1.0), clampf(err * 2.4, -1.0, 1.0), 1.0 if velocity_fwd > want + 2.5 else 0.0)

func _update_driving(delta: float) -> void:
	crevasse_recover_cooldown = maxf(0.0, crevasse_recover_cooldown - delta)

	var tlook := GameState.consume_touch_look() if auto_driver == null else Vector2.ZERO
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
	if auto_driver:
		var cmd := _autopilot()
		throttle = cmd.x
		steer_in = cmd.y
		braking = cmd.z > 0.0
		GameState.low_gear = false

	var has_fuel := GameState.fuel > 0.05
	var engine_factor := lerpf(0.30, 1.0, GameState.engine_integrity / 100.0) * (0.35 if GameState.hull_integrity <= 0.5 else 1.0) # limping home
	var tire_factor := lerpf(0.38, 1.0, GameState.tire_integrity / 100.0)
	var weight_penalty := lerpf(1.06, 0.84, clampf(GameState.get_weight_ratio() - 0.3, 0.0, 1.0))

	var max_fwd := (10.5 if GameState.low_gear else 18.5) * engine_factor * tire_factor * weight_penalty
	var max_rev := -7.5 * engine_factor
	var accel := (11.5 if GameState.low_gear else 8.2) * engine_factor * weight_penalty

	var fwd_vec := Vector3(-sin(heading_rad), 0.0, -cos(heading_rad))
	var slope_grad := 0.0
	var h_here := global_position.y
	if world_ref and world_ref.has_method("get_terrain_height"):
		h_here = world_ref.get_terrain_height(global_position.x, global_position.z)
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
			GameState.notify("น้ำมันถังหลักหมด! ไปที่ห้องเก็บเสบียงในรถเพื่อถ่ายน้ำมันสำรอง", "danger")
	else:
		velocity_fwd -= slope_resistance * 0.55 * delta
		velocity_fwd = move_toward(velocity_fwd, 0.0, snow_drag * delta)

	velocity_fwd = clampf(velocity_fwd, max_rev, max_fwd)

	steer_angle = lerpf(steer_angle, steer_in * 0.44, delta * (3.6 if on_lake else 6.5))
	var turn_authority := clampf(absf(velocity_fwd) / 4.0, 0.0, 1.0)
	var dir_sign := 1.0 if velocity_fwd >= -0.05 else -1.0
	heading_rad += steer_angle * (0.94 if on_lake else 1.12) * turn_authority * dir_sign * delta

	var step := Vector3(-sin(heading_rad), 0.0, -cos(heading_rad)) * velocity_fwd * delta
	var next_pos := global_position + step

	if next_pos.z > -16.0 and next_pos.z < 22.0:
		next_pos.x = clampf(next_pos.x, -5.6, 6.8)
	else:
		next_pos.x = clampf(next_pos.x, -155.0, 155.0)

	if world_ref and world_ref.has_method("get_terrain_height"):
		var next_h: float = world_ref.get_terrain_height(next_pos.x, next_pos.z)
		var step_slope := (next_h - h_here) / maxf(step.length(), 0.01)
		if step_slope > 0.72:
			if absf(velocity_fwd) > 5.0:
				GameState.apply_damage(6.0, 3.0, 4.0, "ชนหน้าผาหินแข็ง! ตัวถังและช่วงล่างได้รับความเสียหาย")
				add_trauma(0.5)
			velocity_fwd *= -0.25
		else:
			next_pos.z = clampf(next_pos.z, GameState.DESTINATION_Z - 35.0, 50.0)
			if next_pos.z < world_ref.gate_shut + 11.0 and next_pos.z < global_position.z:
				next_pos.z = maxf(global_position.z, world_ref.gate_shut + 11.0) if global_position.z < world_ref.gate_shut + 14.0 else next_pos.z
				if velocity_fwd > 1.0:
					velocity_fwd *= 0.4
					GameState.notify("ประตู Omega ปิดอยู่ ต้องวางหัวใจน้ำแข็งครบ 3 ดวง และล้มราชา", "warn")
			if world_ref.vehicle_blocked(next_pos) and not world_ref.vehicle_blocked(global_position):
				if absf(velocity_fwd) > 4.0:
					GameState.apply_damage(4.0, 1.0, 1.0, "รถชนอาคาร! ถอยแล้วอ้อมไป")
					add_trauma(0.4)
				velocity_fwd *= -0.3
			else:
				global_position.x = next_pos.x
				global_position.z = next_pos.z

		if world_ref.has_method("is_in_crevasse") and world_ref.is_in_crevasse(global_position.x, global_position.z):
			if crevasse_recover_cooldown <= 0.0:
				crevasse_recover_cooldown = 3.0
				add_trauma(0.9)
				GameState.apply_damage(24.0, 14.0, 22.0, "รถตกลงในรอยแยกเหวน้ำแข็ง! ใช้กว้านฉุกเฉินดึงขึ้นขอบเหว")
				velocity_fwd = 0.0
				var safe_pt: Vector3 = world_ref.get_nearest_safe_point(global_position)
				global_position.x = safe_pt.x
				global_position.z = safe_pt.z

	_snap_to_terrain(minf(1.0, delta * 8.0))

	wheel_spin -= (velocity_fwd / CruiserBody.WHEEL_R) * delta
	for w in wheels:
		w.rotation.x = wheel_spin
	for fp in front_wheel_pivots:
		fp.rotation.y = steer_angle * (0.75 if fp.position.z < -5.0 else 0.5)

	var speed_abs := absf(velocity_fwd)
	snow_spray_l.emitting = speed_abs > 2.2
	snow_spray_r.emitting = speed_abs > 2.2
	GameState.current_speed_kmh = velocity_fwd * 3.6
	GameState.distance_traveled += speed_abs * delta
	GameState.distance_remaining = maxf(0.0, global_position.z - GameState.DESTINATION_Z)
	if world_ref and world_ref.has_method("get_biome_name_at"):
		var bname: String = world_ref.get_biome_name_at(global_position.x, global_position.z)
		if auto_driver == null:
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
	_track_points_l.append(global_position - right * (float(plan["track"]) - 0.17) + Vector3(0, 0.14, 0))
	_track_points_r.append(global_position + right * (float(plan["track"]) - 0.17) + Vector3(0, 0.14, 0))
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
		# The explorer truck stands to the right of the menu on wide screens, above it on tall ones.
		var view := get_viewport().get_visible_rect().size
		var tall := view.x < view.y
		var phone := GameState.is_mobile or GameState.mobile_controls_enabled
		var angle := -0.47 + sin(orbit_t) * 0.04
		var away := 27.0 if tall else (27.0 if phone else 19.0)
		var target_cam := global_position + Vector3(sin(angle) * away, 3.4, -cos(angle) * away)
		if camera.global_position.distance_to(target_cam) > 40.0:
			camera.global_position = target_cam
		camera.global_position = camera.global_position.lerp(target_cam, minf(1.0, delta * 3.0))
		var side := (global_position - target_cam).cross(Vector3.UP).normalized()
		var beside := 0.0 if tall else away * tan(deg_to_rad(32.0)) * view.x / view.y * (0.50 if phone else 0.27)
		camera.look_at(global_position + Vector3(0, 1.0 if tall else 3.4, 0) - side * beside, Vector3.UP)
		return

	if GameState.player_mode != GameState.PlayerMode.DRIVING:
		return

	if not GameState.gunning:
		camera.current = true

	if GameState.camera_view == GameState.CameraView.FIRST_PERSON:
		# Elevated 2nd-Deck Command Cockpit View!
		camera.fov = 74.0
		var eye_pos := visual_root.to_global(plan["eye"])
		var fwd_dir := (-visual_root.global_transform.basis.z).rotated(visual_root.global_transform.basis.y, cam_yaw_offset)
		var pitch_clamped := clampf(cam_pitch_deg, -24.0, 14.0)
		var look_pt := eye_pos + fwd_dir * 24.0 + visual_root.global_transform.basis.y * (tan(deg_to_rad(pitch_clamped)) * 24.0)
		camera.global_position = eye_pos + shake_vec * 0.35
		if eye_pos.distance_squared_to(look_pt) > 0.01:
			camera.look_at(look_pt, visual_root.global_transform.basis.y)
		if not _mouse_dragging and absf(velocity_fwd) > 2.0:
			cam_yaw_offset = lerpf(cam_yaw_offset, 0.0, delta * 2.0)
			cam_pitch_deg = lerpf(cam_pitch_deg, FP_PITCH_DEG, delta * 2.0)
	else:
		camera.fov = 64.0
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
