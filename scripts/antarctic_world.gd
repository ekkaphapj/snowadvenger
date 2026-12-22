extends Node3D
class_name AntarcticWorld

signal world_load_progress(pct: float, ready: bool)

@export var cruiser: SnowCruiser
var is_world_ready: bool = false

# Environment & Lighting
var world_env: WorldEnvironment
var env_res: Environment
var sky_mat: ShaderMaterial
var sun_light: DirectionalLight3D
var aurora_fill_light: DirectionalLight3D
var snow_particles: GPUParticles3D
var snow_pm: ParticleProcessMaterial
var ground_drift_particles: GPUParticles3D

# Terrain & Crevasse Definitions
# Each crevasse: { z, half_width, bridge_x, bridge_half_width, depth }
var crevasses: Array[Dictionary] = [
	{"z": -420.0,  "half_w": 9.5,  "bridge_x": 14.0,  "bridge_hw": 11.0, "depth": 18.0},
	{"z": -820.0,  "half_w": 11.0, "bridge_x": -22.0, "bridge_hw": 11.5, "depth": 22.0},
	{"z": -1240.0, "half_w": 12.0, "bridge_x": 20.0,  "bridge_hw": 11.0, "depth": 24.0},
	{"z": -1660.0, "half_w": 11.5, "bridge_x": -16.0, "bridge_hw": 11.0, "depth": 22.0},
	{"z": -2040.0, "half_w": 10.5, "bridge_x": 8.0,   "bridge_hw": 11.5, "depth": 20.0},
]

# Scavengeable Supply Caches & 4 Walkable Abandoned Research Stations along the continent!
var caches: Array[Dictionary] = []
var abandoned_stations: Array[Dictionary] = []

# Walkable Supply Warehouse at Station Alpha (center: x=17.5, z=1.0, size: 14 x 16)
var warehouse_center: Vector3 = Vector3(17.5, 0.0, 1.0)
var warehouse_half: Vector2 = Vector2(7.0, 8.0)
var warehouse_door_pivot: Node3D
var warehouse_door_angle: float = 0.0
var warehouse_interactables: Array[Dictionary] = []

# Dynamic Weather state
var _weather_timer: float = 26.0
var _target_storm: float = 0.0
var _target_aurora: float = 0.65
var _was_in_blizzard: bool = false

# Dynamic Avalanches
var _avalanche_cooldown: float = 22.0
var _active_boulders: Array[Dictionary] = []
var _avalanche_active_timer: float = 0.0
var _avalanche_hit_this_wave: bool = false

# Active Parachute Flares
var _active_flares: Array[Dictionary] = []

# Shared Materials
var _mat_terrain: ShaderMaterial
var _mat_station: StandardMaterial3D
var _mat_station_orange: StandardMaterial3D
var _mat_window_glow: StandardMaterial3D
var _mat_dark_steel: StandardMaterial3D
var _mat_flag_red: StandardMaterial3D
var _mat_crate: StandardMaterial3D
var _mat_ice_boulder: StandardMaterial3D
var _mat_beacon_orange: StandardMaterial3D

var _noise: FastNoiseLite
var _detail_noise: FastNoiseLite

func _ready() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = 1939
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.0085
	_noise.fractal_octaves = 4

	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = 2026
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail_noise.frequency = 0.038
	_detail_noise.fractal_octaves = 2

	_create_materials()
	_setup_environment()
	# Build Chunk 0 + Station Alpha immediately so Title Screen appears without freezing Web browsers!
	_build_single_terrain_chunk(0)
	_build_station_alpha()
	_build_snowfall_particles()
	_sync_radar_static_data()

	GameState.request_sleep_skip.connect(_on_sleep_skip)
	_build_remaining_world_async()

func _build_remaining_world_async() -> void:
	# Progressively construct remaining 8 terrain chunks, stations, rocks & caches across frames so WebGL never hangs!
	var total_steps := 12.0
	var done_steps := 1.0
	world_load_progress.emit(done_steps / total_steps, false)

	for c in range(1, 9):
		await get_tree().process_frame
		_build_single_terrain_chunk(c)
		done_steps += 1.0
		world_load_progress.emit(done_steps / total_steps, false)

	await get_tree().process_frame
	_build_station_omega()
	_build_abandoned_stations()
	done_steps += 1.0
	world_load_progress.emit(done_steps / total_steps, false)

	await get_tree().process_frame
	await _scatter_alpine_rocks_async()
	done_steps += 1.0
	world_load_progress.emit(done_steps / total_steps, false)

	await get_tree().process_frame
	_build_trail_flags_and_bridges()
	_build_glacial_ice_formations()
	_build_supply_caches()
	_sync_radar_static_data()
	is_world_ready = true
	world_load_progress.emit(1.0, true)

func _create_materials() -> void:
	_mat_terrain = ShaderMaterial.new()
	_mat_terrain.shader = load("res://assets/shaders/terrain_snow.gdshader")
	# Real photographed Poly Haven 1K Snow & Alpine Cliff Rock PBR maps!
	_mat_terrain.set_shader_parameter("snow_albedo", load("res://assets/pbr/snow_02/diff.jpg"))
	_mat_terrain.set_shader_parameter("snow_normal", load("res://assets/pbr/snow_02/nor.jpg"))
	_mat_terrain.set_shader_parameter("rock_albedo", load("res://assets/pbr/rock_face_03/diff.jpg"))
	_mat_terrain.set_shader_parameter("rock_normal", load("res://assets/pbr/rock_face_03/nor.jpg"))
	_mat_terrain.set_shader_parameter("ice_albedo", load("res://assets/textures/ice_albedo.png"))
	_mat_terrain.set_shader_parameter("ice_normal", load("res://assets/textures/ice_normal.png"))
	_mat_terrain.set_shader_parameter("snow_scale", 0.08)
	_mat_terrain.set_shader_parameter("rock_scale", 0.065)

	var corr_diff = load("res://assets/pbr/corrugated_iron_02/diff.jpg")
	var corr_nor = load("res://assets/pbr/corrugated_iron_02/nor.jpg")
	var corr_rough = load("res://assets/pbr/corrugated_iron_02/rough.jpg")
	var metal_nor = load("res://assets/pbr/metal_plate/nor.jpg")

	_mat_station = StandardMaterial3D.new()
	if corr_diff: _mat_station.albedo_texture = corr_diff
	if corr_nor:
		_mat_station.normal_enabled = true
		_mat_station.normal_texture = corr_nor
		_mat_station.normal_scale = 1.15
	if corr_rough: _mat_station.roughness_texture = corr_rough
	_mat_station.metallic = 0.55
	_mat_station.uv1_triplanar = true
	_mat_station.uv1_scale = Vector3(0.35, 0.35, 0.35)

	_mat_station_orange = StandardMaterial3D.new()
	_mat_station_orange.albedo_color = Color(0.76, 0.28, 0.12)
	if metal_nor:
		_mat_station_orange.normal_enabled = true
		_mat_station_orange.normal_texture = metal_nor
	_mat_station_orange.roughness = 0.52
	_mat_station_orange.metallic = 0.35
	_mat_station_orange.uv1_triplanar = true

	_mat_window_glow = StandardMaterial3D.new()
	_mat_window_glow.albedo_color = Color(1.0, 0.85, 0.52)
	_mat_window_glow.emission_enabled = true
	_mat_window_glow.emission = Color(1.0, 0.72, 0.28)
	_mat_window_glow.emission_energy_multiplier = 1.9

	_mat_dark_steel = StandardMaterial3D.new()
	_mat_dark_steel.albedo_color = Color(0.18, 0.21, 0.25)
	if metal_nor:
		_mat_dark_steel.normal_enabled = true
		_mat_dark_steel.normal_texture = metal_nor
	_mat_dark_steel.metallic = 0.75
	_mat_dark_steel.roughness = 0.46
	_mat_dark_steel.uv1_triplanar = true

	_mat_flag_red = StandardMaterial3D.new()
	_mat_flag_red.albedo_color = Color(0.92, 0.18, 0.14)
	_mat_flag_red.emission_enabled = true
	_mat_flag_red.emission = Color(0.75, 0.12, 0.08)
	_mat_flag_red.emission_energy_multiplier = 0.45
	_mat_flag_red.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_crate = StandardMaterial3D.new()
	var wood_diff = load("res://assets/pbr/brown_planks_05/diff.jpg")
	if wood_diff: _mat_crate.albedo_texture = wood_diff
	_mat_crate.roughness = 0.78

	_mat_ice_boulder = StandardMaterial3D.new()
	_mat_ice_boulder.albedo_texture = load("res://assets/pbr/snow_02/diff.jpg")
	_mat_ice_boulder.normal_enabled = true
	_mat_ice_boulder.normal_texture = load("res://assets/pbr/snow_02/nor.jpg")
	_mat_ice_boulder.roughness = 0.58

	_mat_beacon_orange = StandardMaterial3D.new()
	_mat_beacon_orange.albedo_color = Color(1.0, 0.45, 0.1)
	_mat_beacon_orange.emission_enabled = true
	_mat_beacon_orange.emission = Color(1.0, 0.38, 0.05)
	_mat_beacon_orange.emission_energy_multiplier = 2.6

func _setup_environment() -> void:
	world_env = WorldEnvironment.new()
	env_res = Environment.new()
	env_res.background_mode = Environment.BG_SKY

	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://assets/shaders/sky_antarctic.gdshader")
	sky.sky_material = sky_mat
	env_res.sky = sky

	# Haunting, Beautiful Polar Night Atmosphere (The Thing / The Long Dark night mood!)
	var is_web := OS.has_feature("web")
	var is_mobile_web := OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile")
	if is_mobile_web:
		get_viewport().scaling_3d_scale = 0.85
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	env_res.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env_res.ambient_light_sky_contribution = 0.78
	env_res.ambient_light_energy = 0.42 if is_web else 0.34
	env_res.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_res.tonemap_exposure = 1.04
	env_res.ssao_enabled = not is_web
	env_res.ssao_radius = 1.6
	env_res.ssao_intensity = 2.0
	env_res.ssil_enabled = not is_web
	env_res.ssil_intensity = 0.65

	# Crisp ghostly night bloom so aurora, headlights, beacons & flares glow eerily in the dark!
	env_res.glow_enabled = not is_web
	env_res.glow_intensity = 0.62
	env_res.glow_bloom = 0.22
	env_res.glow_hdr_threshold = 0.95

	# Deep Midnight Blue-Black Mist + Volumetric Fog (makes headlights & beacons slice through the darkness!)
	env_res.fog_enabled = true
	env_res.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env_res.fog_light_color = Color(0.032, 0.062, 0.115)
	env_res.fog_density = 0.0046
	env_res.fog_sky_affect = 0.58

	env_res.volumetric_fog_enabled = not is_web
	env_res.volumetric_fog_density = 0.0105
	env_res.volumetric_fog_albedo = Color(0.16, 0.25, 0.38)
	env_res.volumetric_fog_emission = Color(0.008, 0.015, 0.030)
	env_res.volumetric_fog_anisotropy = 0.65
	env_res.volumetric_fog_length = 170.0

	world_env.environment = env_res
	add_child(world_env)

	# Crisp Low-Angle Polar Moonlight casting long, dramatic sculpted shadows across snowdrifts, ridges & Cruiser!
	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-19.0, -38.0, 0.0)
	sun_light.light_color = Color(0.60, 0.80, 1.0)
	sun_light.light_energy = 0.62 if is_web else 0.56
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.06
	sun_light.shadow_normal_bias = 2.2
	sun_light.directional_shadow_max_distance = 220.0 if is_web else 280.0
	add_child(sun_light)

	# Subtle Opposite-Side Aurora Rim Fill Light (no shadows = zero perf cost, turns dark snow hollows rich polar teal-blue!)
	aurora_fill_light = DirectionalLight3D.new()
	aurora_fill_light.rotation_degrees = Vector3(-28.0, 142.0, 0.0)
	aurora_fill_light.light_color = Color(0.24, 0.82, 0.78)
	aurora_fill_light.light_energy = 0.24
	aurora_fill_light.shadow_enabled = false
	add_child(aurora_fill_light)

# ==============================================================
# ANALYTICAL + NOISE ANTARCTIC TERRAIN FUNCTION
# ==============================================================
func get_corridor_center_x(z: float) -> float:
	# Smooth scenic expedition valley winding between mountain peaks
	var station_fade := smoothstep(0.0, 140.0, absf(z)) * smoothstep(0.0, 140.0, absf(z - GameState.DESTINATION_Z))
	var wander := sin(z * 0.0042) * 34.0 + cos(z * 0.0085) * 14.0
	return wander * station_fade

func _crevasse_factor(x: float, z: float) -> Dictionary:
	# Returns { depth_cut, ice_mask, in_chasm }
	var max_cut := 0.0
	var ice_mask := 0.0
	var in_chasm := false
	for cr in crevasses:
		var dz := absf(z - float(cr["z"]))
		# Jagged wavy fissure along X
		var wave_z := sin(x * 0.075 + float(cr["z"]) * 0.1) * 5.2
		var adj_dz := absf((z + wave_z) - float(cr["z"]))
		var hw := float(cr["half_w"])
		if adj_dz < hw * 1.45:
			# Check if on the safe snow/ice bridge!
			var bx := float(cr["bridge_x"])
			var bhw := float(cr["bridge_hw"])
			var bridge_dist := absf(x - bx)
			var bridge_smooth := smoothstep(bhw - 2.5, bhw + 3.5, bridge_dist)
			var profile := 1.0 - smoothstep(hw * 0.25, hw * 1.15, adj_dz)
			var cut := profile * bridge_smooth * float(cr["depth"])
			if cut > max_cut:
				max_cut = cut
			var im := clampf((1.0 - smoothstep(hw * 0.55, hw * 1.4, adj_dz)) * (0.35 + 0.65 * bridge_smooth), 0.0, 1.0)
			ice_mask = maxf(ice_mask, im)
			if cut > 4.2:
				in_chasm = true
	return {"cut": max_cut, "ice": ice_mask, "in_chasm": in_chasm}

func get_terrain_height(x: float, z: float) -> float:
	# Station flat pads around Alpha (0, 0) and Omega (0, -2400)
	var dist_alpha := Vector2(x, z).length()
	var dist_omega := Vector2(x, z - GameState.DESTINATION_Z).length()
	var pad_flat := smoothstep(32.0, 75.0, dist_alpha) * smoothstep(38.0, 88.0, dist_omega)

	var cx := get_corridor_center_x(z)
	var dist_from_corridor := absf(x - cx)

	# Rolling polar ice dunes & ridges along the valley floor
	var base_rolls := (_noise.get_noise_2d(x * 0.7, z * 0.7) * 0.5 + 0.5) * 14.0
	var detail_snow := _detail_noise.get_noise_2d(x, z) * 1.45

	# Dramatic mid-continent mountain pass ascent (peaks around z = -1350)
	var pass_elevation := exp(-pow((z + 1350.0) / 560.0, 2.0)) * 26.0

	# Towering jagged Antarctic mountain walls flanking both sides of the valley!
	var wall_t := clampf((dist_from_corridor - 44.0) / 135.0, 0.0, 1.8)
	var ridge_noise := 1.0 - absf(_noise.get_noise_2d(x * 1.45 + 120.0, z * 1.35))
	var mountains := pow(wall_t, 1.85) * (48.0 + 72.0 * ridge_noise)

	var h := (base_rolls + detail_snow + pass_elevation + mountains) * pad_flat

	# Carve deep glacial crevasses!
	var cr := _crevasse_factor(x, z)
	h -= float(cr["cut"])
	return h

func is_in_crevasse(x: float, z: float) -> bool:
	var cr := _crevasse_factor(x, z)
	return bool(cr["in_chasm"])

func get_nearest_safe_point(pos: Vector3) -> Vector3:
	# Find the crevasse we fell into and winch onto its bridge edge!
	for cr in crevasses:
		if absf(pos.z - float(cr["z"])) < 26.0:
			var safe_z := float(cr["z"]) + (float(cr["half_w"]) + 10.0)
			return Vector3(float(cr["bridge_x"]), get_terrain_height(float(cr["bridge_x"]), safe_z), safe_z)
	var cx := get_corridor_center_x(pos.z + 14.0)
	return Vector3(cx, get_terrain_height(cx, pos.z + 14.0), pos.z + 14.0)

func _build_single_terrain_chunk(c: int) -> void:
	# Build 1 of 9 terrain chunks spanning z = +110 down to -2560, x = -245..+245
	# Lighter vertex density on WebGL for 3.4x faster load & smooth browser/mobile FPS!
	var z_start := 110.0
	var z_end := -2560.0
	var num_chunks := 9
	var chunk_len := (z_start - z_end) / float(num_chunks)

	var x_min := -245.0
	var x_max := 245.0
	var is_web := OS.has_feature("web")
	var nx := 44 if is_web else 76
	var nz := 40 if is_web else 72
	var dx := (x_max - x_min) / float(nx)

	var cz0 := z_start - c * chunk_len
	var cz1 := cz0 - chunk_len
	var dz := (cz1 - cz0) / float(nz)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Precompute grid heights & vertex colors
	var heights: PackedFloat32Array = PackedFloat32Array()
	var colors: PackedColorArray = PackedColorArray()
	heights.resize((nx + 1) * (nz + 1))
	colors.resize((nx + 1) * (nz + 1))

	for iz in range(nz + 1):
		var wz := cz0 + iz * dz
		var cx := get_corridor_center_x(wz)
		for ix in range(nx + 1):
			var wx := x_min + ix * dx
			var idx := iz * (nx + 1) + ix
			heights[idx] = get_terrain_height(wx, wz)
			var cr := _crevasse_factor(wx, wz)
			var trail := 1.0 - smoothstep(5.0, 18.0, absf(wx - cx))
			colors[idx] = Color(float(cr["ice"]), trail, 0.0, 1.0)

	for iz in range(nz):
		for ix in range(nx):
			var i00 := iz * (nx + 1) + ix
			var i10 := i00 + 1
			var i01 := (iz + 1) * (nx + 1) + ix
			var i11 := i01 + 1

			var x0 := x_min + ix * dx
			var x1 := x0 + dx
			var z0 := cz0 + iz * dz
			var z1 := z0 + dz

			var v00 := Vector3(x0, heights[i00], z0)
			var v10 := Vector3(x1, heights[i10], z0)
			var v01 := Vector3(x0, heights[i01], z1)
			var v11 := Vector3(x1, heights[i11], z1)

			# Triangle 1 (CCW facing +Y since z1 < z0)
			st.set_color(colors[i00]); st.add_vertex(v00)
			st.set_color(colors[i01]); st.add_vertex(v01)
			st.set_color(colors[i10]); st.add_vertex(v10)

			# Triangle 2
			st.set_color(colors[i10]); st.add_vertex(v10)
			st.set_color(colors[i01]); st.add_vertex(v01)
			st.set_color(colors[i11]); st.add_vertex(v11)

	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "TerrainChunk_%d" % c
	mi.mesh = mesh
	mi.material_override = _mat_terrain
	add_child(mi)

# ==============================================================
# RESEARCH STATIONS (ALPHA START & OMEGA DESTINATION)
# ==============================================================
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

func _add_sign3d(parent: Node3D, txt: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, col: Color = Color(1.0, 0.90, 0.48), px_size: float = 0.0068) -> Label3D:
	var lb := Label3D.new()
	lb.text = txt
	lb.font = load("res://assets/fonts/ui_bold.ttf")
	lb.font_size = 38
	lb.pixel_size = px_size
	lb.modulate = col
	lb.outline_size = 8
	lb.outline_modulate = Color(0.05, 0.09, 0.15)
	lb.position = pos
	lb.rotation_degrees = rot_deg
	parent.add_child(lb)
	return lb
func _add_cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _build_station_alpha() -> void:
	var root := Node3D.new()
	root.name = "StationAlpha"
	var base_y := get_terrain_height(0.0, 0.0)
	root.position = Vector3(0.0, base_y, 0.0)
	add_child(root)

	# Main Elevated Antarctic Research Habitat (left of departure pad)
	_add_box(root, Vector3(16.0, 4.6, 10.5), Vector3(-19.5, 3.6, 2.0), _mat_station)
	_add_box(root, Vector3(16.4, 0.55, 10.9), Vector3(-19.5, 6.0, 2.0), _mat_station_orange)
	for sx in [-26.0, -19.5, -13.0]:
		for sz in [-2.0, 6.0]:
			_add_cyl(root, 0.35, 2.6, Vector3(sx, 1.0, sz), _mat_dark_steel)
	for wz in [-1.0, 2.0, 5.0]:
		_add_box(root, Vector3(0.2, 1.6, 2.0), Vector3(-11.42, 4.0, wz), _mat_window_glow)

	# Fuel Silos & Radio Tower on Left Side
	for fz in [12.0, 16.5]:
		_add_cyl(root, 2.0, 6.5, Vector3(-16.0, 3.2, fz), _mat_station_orange)
		_add_cyl(root, 2.06, 0.4, Vector3(-16.0, 4.6, fz), _mat_dark_steel)

	_add_cyl(root, 0.32, 24.0, Vector3(-24.0, 12.0, 14.0), _mat_station_orange)
	_add_cyl(root, 1.5, 0.4, Vector3(-24.0, 21.0, 14.0), _mat_dark_steel, Vector3(60, 0, 0))
	_add_cyl(root, 0.45, 0.45, Vector3(-24.0, 24.3, 14.0), _mat_beacon_orange)

	# === WALKABLE SUPPLY WAREHOUSE (โรงเก็บเสบียง — Right of Snow Cruiser!) ===
	_build_supply_warehouse(root, base_y)

	# Warm station courtyard floodlights
	for lx in [-11.5, 9.5]:
		_add_cyl(root, 0.14, 7.5, Vector3(lx, 3.7, -11.5), _mat_dark_steel)
		var l := OmniLight3D.new()
		l.position = Vector3(lx, 7.6, -11.5)
		l.light_color = Color(1.0, 0.80, 0.48)
		l.light_energy = 4.6
		l.omni_range = 34.0
		root.add_child(l)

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

func _scatter_alpine_rocks_async() -> void:
	# Scatter real photoscanned rugged Poly Haven rock crags progressively across frames!
	var is_web := OS.has_feature("web")
	var ps1: PackedScene = load("res://assets/models/boulder_01/boulder_01.gltf")
	if not ps1:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 193901
	var rocks_root := Node3D.new()
	rocks_root.name = "AlpineRockCrags"
	add_child(rocks_root)

	var z := -45.0
	var z_step := 74.0 if is_web else 52.0
	var spawned := 0
	while z > GameState.DESTINATION_Z + 45.0:
		var cx := get_corridor_center_x(z)
		for side: float in [-1.0, 1.0]:
			var rx: float = cx + side * rng.randf_range(30.0, 95.0)
			var rz := z + rng.randf_range(-16.0, 16.0)
			if is_in_crevasse(rx, rz):
				continue
			var too_close_station := false
			for st in abandoned_stations:
				var sc: Vector3 = st["center"]
				if Vector2(rx - sc.x, rz - sc.z).length() < 18.0:
					too_close_station = true
					break
			if too_close_station:
				continue
			var ry := get_terrain_height(rx, rz) - 0.6
			var s := rng.randf_range(2.2, 6.8)
			var inst: Node3D = ps1.instantiate()
			inst.position = Vector3(rx, ry, rz)
			inst.rotation_degrees = Vector3(rng.randf_range(-12, 12), rng.randf_range(0, 360), rng.randf_range(-12, 12))
			inst.scale = Vector3(s, s * rng.randf_range(0.7, 1.35), s)
			rocks_root.add_child(inst)
			spawned += 1
			if is_web and spawned % 12 == 0:
				await get_tree().process_frame
		z -= z_step

func _build_glacial_ice_formations() -> void:
	# 1-Draw-Call MultiMeshInstance3D scattering 160 sculptural translucent blue-ice spires along valley walls & crevasse rims!
	var rng := RandomNumberGenerator.new()
	rng.seed = 90913
	var transforms: Array[Transform3D] = []

	var z := -35.0
	while z > GameState.DESTINATION_Z + 35.0:
		var cx := get_corridor_center_x(z)
		for side: float in [-1.0, 1.0]:
			var ix: float = cx + side * rng.randf_range(22.0, 72.0)
			var iz := z + rng.randf_range(-14.0, 14.0)
			if is_in_crevasse(ix, iz):
				continue
			var iy := get_terrain_height(ix, iz) - 0.55
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.28, 0.28), rng.randf_range(0.0, TAU), rng.randf_range(-0.26, 0.26)))
			var sc := Vector3(rng.randf_range(1.2, 3.4), rng.randf_range(2.2, 6.8), rng.randf_range(1.0, 2.8))
			transforms.append(Transform3D(b.scaled(sc), Vector3(ix, iy, iz)))
		z -= 38.0

	for cr in crevasses:
		var cz := float(cr["z"])
		var bx := float(cr["bridge_x"])
		var bhw := float(cr["bridge_hw"])
		for k in range(10):
			var ix := rng.randf_range(-85.0, 85.0)
			if absf(ix - bx) < bhw + 3.0:
				continue
			var iz := cz + (float(cr["half_w"]) + 2.2) * (1.0 if k % 2 == 0 else -1.0)
			var iy := get_terrain_height(ix, iz) - 0.4
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.0, TAU), rng.randf_range(-0.35, 0.35)))
			var sc := Vector3(rng.randf_range(0.9, 2.4), rng.randf_range(1.8, 5.2), rng.randf_range(0.9, 2.2))
			transforms.append(Transform3D(b.scaled(sc), Vector3(ix, iy, iz)))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = transforms.size()
	var pm := PrismMesh.new()
	pm.size = Vector3(1.5, 2.4, 1.3)
	mm.mesh = pm
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])

	var mat_ice_spire := StandardMaterial3D.new()
	mat_ice_spire.albedo_color = Color(0.62, 0.88, 1.0)
	mat_ice_spire.albedo_texture = load("res://assets/textures/ice_albedo.png")
	mat_ice_spire.normal_enabled = true
	mat_ice_spire.normal_texture = load("res://assets/textures/ice_normal.png")
	mat_ice_spire.roughness = 0.16
	mat_ice_spire.metallic = 0.08
	mat_ice_spire.emission_enabled = true
	mat_ice_spire.emission = Color(0.08, 0.34, 0.56)
	mat_ice_spire.emission_energy_multiplier = 0.42

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "GlacialIceSpires"
	mmi.multimesh = mm
	mmi.material_override = mat_ice_spire
	add_child(mmi)

func _build_supply_warehouse(parent: Node3D, base_y: float) -> void:
	warehouse_center = Vector3(17.5, base_y, 1.0)
	var wh := Node3D.new()
	wh.name = "SupplyWarehouse"
	wh.position = Vector3(17.5, 0.0, 1.0)
	parent.add_child(wh)

	var mat_floor := StandardMaterial3D.new()
	mat_floor.albedo_texture = load("res://assets/pbr/concrete_floor_02/diff.jpg")
	mat_floor.normal_enabled = true
	mat_floor.normal_texture = load("res://assets/pbr/concrete_floor_02/nor.jpg")
	mat_floor.roughness_texture = load("res://assets/pbr/concrete_floor_02/rough.jpg")
	mat_floor.uv1_triplanar = true
	mat_floor.uv1_scale = Vector3(0.35, 0.35, 0.35)

	var mat_wood := StandardMaterial3D.new()
	mat_wood.albedo_texture = load("res://assets/pbr/brown_planks_05/diff.jpg")
	mat_wood.normal_enabled = true
	mat_wood.normal_texture = load("res://assets/pbr/brown_planks_05/nor.jpg")
	mat_wood.roughness = 0.75
	mat_wood.uv1_triplanar = true

	# Concrete Warehouse Floor + Ramp at Doorway
	_add_box(wh, Vector3(14.0, 0.26, 16.0), Vector3(0.0, 0.13, 0.0), mat_floor)
	_add_box(wh, Vector3(2.4, 0.18, 3.8), Vector3(-7.8, 0.09, 0.0), mat_floor)

	# Roof + Corrugated Steel Walls
	_add_box(wh, Vector3(14.6, 0.35, 16.6), Vector3(0.0, 5.15, 0.0), _mat_station)
	_add_box(wh, Vector3(14.8, 0.55, 16.8), Vector3(0.0, 4.95, 0.0), _mat_station_orange)

	_add_box(wh, Vector3(0.35, 5.0, 16.0), Vector3(6.9, 2.5, 0.0), _mat_station)
	_add_box(wh, Vector3(14.0, 5.0, 0.35), Vector3(0.0, 2.5, -7.9), _mat_station)
	_add_box(wh, Vector3(14.0, 5.0, 0.35), Vector3(0.0, 2.5, 7.9), _mat_station)

	_add_box(wh, Vector3(0.35, 5.0, 6.5), Vector3(-6.9, 2.5, -4.75), _mat_station)
	_add_box(wh, Vector3(0.35, 5.0, 6.5), Vector3(-6.9, 2.5, 4.75), _mat_station)
	_add_box(wh, Vector3(0.35, 1.8, 3.0), Vector3(-6.9, 4.1, 0.0), _mat_station)
	_add_box(wh, Vector3(0.45, 0.3, 3.6), Vector3(-7.0, 3.35, 0.0), _mat_beacon_orange)
	_add_sign3d(wh, "โรงเก็บเสบียง • SUPPLY DEPOT", Vector3(-7.18, 3.92, 0.0), Vector3(0, -90, 0), Color(1.0, 0.92, 0.55), 0.011)

	var porch_light := OmniLight3D.new()
	porch_light.position = Vector3(-8.2, 4.0, 0.0)
	porch_light.light_color = Color(1.0, 0.84, 0.52)
	porch_light.light_energy = 2.8
	porch_light.omni_range = 16.0
	wh.add_child(porch_light)

	warehouse_door_pivot = Node3D.new()
	warehouse_door_pivot.position = Vector3(-6.9, 0.25, -1.45)
	wh.add_child(warehouse_door_pivot)
	_add_box(warehouse_door_pivot, Vector3(0.18, 3.05, 2.9), Vector3(0.0, 1.52, 1.45), _mat_station_orange)
	_add_box(warehouse_door_pivot, Vector3(0.24, 0.8, 0.9), Vector3(0.0, 2.0, 1.45), _mat_window_glow)
	_add_box(warehouse_door_pivot, Vector3(0.32, 0.14, 0.32), Vector3(-0.04, 1.35, 2.65), _mat_dark_steel)

	# Real Poly Haven Hanging Industrial Lamps + Warm Interior Lights!
	for lz in [-4.0, 0.0, 4.0]:
		_spawn_gltf(wh, "res://assets/models/hanging_industrial_lamp/hanging_industrial_lamp.gltf", Vector3(0.5, 4.95, lz), Vector3.ZERO, Vector3(1.1, 1.1, 1.1))
		var il := OmniLight3D.new()
		il.position = Vector3(0.5, 4.1, lz)
		il.light_color = Color(1.0, 0.88, 0.68)
		il.light_energy = 3.2
		il.omni_range = 15.0
		wh.add_child(il)

	# === 6 REAL PHOTOREALISTIC POLY HAVEN SUPPLY STATIONS INSIDE WAREHOUSE ===
	warehouse_interactables.clear()

	# 1. Real Steel Fuel Drums & Jerrycans
	for fx in [2.3, 3.6, 4.9]:
		_spawn_gltf(wh, "res://assets/models/barrel_03/barrel_03.gltf", Vector3(fx, 0.26, -5.6), Vector3(0, fx * 40.0, 0), Vector3(1.25, 1.25, 1.25))
	_spawn_gltf(wh, "res://assets/models/metal_jerrycan/metal_jerrycan.gltf", Vector3(3.0, 0.26, -4.5), Vector3(0, 25, 0), Vector3(1.35, 1.35, 1.35))
	_add_sign3d(wh, "ถังน้ำมันดีเซล (+40L)", Vector3(3.6, 2.15, -5.6), Vector3(0, 0, 0))
	warehouse_interactables.append({
		"id": "wh_fuel",
		"pos": warehouse_center + Vector3(3.5, 1.2, -5.0),
		"prompt": "[E] หยิบถังน้ำมันดีเซล (+40 ลิตร)",
		"sub": "นำกลับไปวางใน 'ห้องเก็บเสบียง' บนรถ Snow Cruiser",
		"type": "fuel", "label": "ถังน้ำมันดีเซล (40L)", "amount": 40.0
	})

	# 2. Multi-Tier Industrial Shelf with Real Poly Haven Supply Crates
	for pz in [-2.6, 1.6]:
		_add_box(wh, Vector3(0.14, 2.8, 0.14), Vector3(4.65, 1.6, pz), _mat_dark_steel)
		_add_box(wh, Vector3(0.14, 2.8, 0.14), Vector3(6.15, 1.6, pz), _mat_dark_steel)
	for sy in [0.55, 1.42, 2.28]:
		_add_box(wh, Vector3(1.6, 0.08, 4.4), Vector3(5.4, sy, -0.5), _mat_dark_steel)
		for fz in [-1.8, -0.5, 0.8]:
			_spawn_gltf(wh, "res://assets/models/ammo_box/ammo_box.gltf", Vector3(5.35, sy + 0.04, fz), Vector3(0, -90, 0), Vector3(2.8, 2.8, 2.8))
	_add_sign3d(wh, "ชั้นเสบียงอาหาร (+4 ชุด)", Vector3(4.6, 3.15, -0.5), Vector3(0, -90, 0))
	warehouse_interactables.append({
		"id": "wh_food",
		"pos": warehouse_center + Vector3(4.2, 1.2, -0.5),
		"prompt": "[E] หยิบลังเสบียงอาหาร (+4 ชุด)",
		"sub": "ใช้ปรุงอาหารใน 'ห้องอาหาร' บนรถ Snow Cruiser",
		"type": "food", "label": "ลังเสบียงอาหาร (4 ชุด)", "amount": 4.0
	})

	# 3. Real Mechanic Workbench & Metal Tool Chest
	_add_box(wh, Vector3(1.8, 0.95, 4.0), Vector3(5.2, 0.74, 4.6), mat_wood)
	_spawn_gltf(wh, "res://assets/models/metal_tool_chest/metal_tool_chest.gltf", Vector3(5.1, 1.22, 4.1), Vector3(0, -90, 0), Vector3(1.3, 1.3, 1.3))
	_spawn_gltf(wh, "res://assets/models/metal_tool_chest/metal_tool_chest.gltf", Vector3(5.1, 1.22, 5.4), Vector3(0, -75, 0), Vector3(1.2, 1.2, 1.2))
	_add_sign3d(wh, "กล่องอะไหล่ซ่อมรถ (+3)", Vector3(4.8, 2.45, 4.6), Vector3(0, -90, 0))
	warehouse_interactables.append({
		"id": "wh_parts",
		"pos": warehouse_center + Vector3(4.0, 1.2, 4.6),
		"prompt": "[E] หยิบกล่องอะไหล่ซ่อมรถ (+3 ชุด)",
		"sub": "ใช้ซ่อมเครื่องยนต์ ตัวถัง และยางรถระหว่างทาง",
		"type": "parts", "label": "กล่องอะไหล่ซ่อมรถ (3 ชุด)", "amount": 3.0
	})

	# 4. Giant Sculpted Pneumatic Spare Tire Stand (cruiser_wheel.glb!)
	_spawn_gltf(wh, "res://assets/models/cruiser/cruiser_wheel.glb", Vector3(-1.5, 1.25, 6.2), Vector3(0, 90, 0), Vector3(0.75, 0.75, 0.75))
	_add_sign3d(wh, "ยางอะไหล่ยักษ์ (+1)", Vector3(-1.5, 2.75, 6.0), Vector3(0, 180, 0))
	warehouse_interactables.append({
		"id": "wh_tire",
		"pos": warehouse_center + Vector3(-1.5, 1.2, 5.2),
		"prompt": "[E] แบกยางอะไหล่ยักษ์ (+1 เส้น)",
		"sub": "นำไปเก็บไว้ช่องยางอะไหล่ท้ายรถ Snow Cruiser",
		"type": "tire", "label": "ยางอะไหล่ยักษ์ (1 เส้น)", "amount": 1.0
	})

	# 5. Real Poly Haven Medical Box Station
	_add_box(wh, Vector3(2.2, 0.95, 1.0), Vector3(-1.8, 0.74, -6.8), mat_wood)
	_spawn_gltf(wh, "res://assets/models/medical_box/medical_box.gltf", Vector3(-1.8, 1.22, -6.7), Vector3(0, 0, 0), Vector3(1.6, 1.6, 1.6))
	_add_sign3d(wh, "ตู้ปฐมพยาบาล (+1)", Vector3(-1.8, 2.35, -6.2), Vector3(0, 0, 0))
	warehouse_interactables.append({
		"id": "wh_med",
		"pos": warehouse_center + Vector3(-1.8, 1.2, -5.6),
		"prompt": "[E] หยิบชุดปฐมพยาบาล (+1 กล่อง)",
		"sub": "ช่วยฟื้นฟูสุขภาพเมื่อบาดเจ็บหรือหนาวจัด",
		"type": "medkit", "label": "ชุดปฐมพยาบาล (1 กล่อง)", "amount": 1.0
	})

	# 6. Quick-Load Expedition Manifest Table (Real Poly Haven Dining Table!)
	_spawn_gltf(wh, "res://assets/models/dining_table/dining_table.gltf", Vector3(-2.4, 0.26, 2.8), Vector3(0, 90, 0), Vector3(0.85, 1.0, 0.85))
	_add_box(wh, Vector3(0.65, 0.06, 0.85), Vector3(-2.4, 1.08, 2.8), _mat_window_glow)
	_add_sign3d(wh, "โต๊ะจัดเสบียงด่วน (ครบชุด)", Vector3(-2.4, 1.85, 2.8), Vector3(0, -90, 0), Color(0.45, 1.0, 0.72))
	warehouse_interactables.append({
		"id": "wh_quickload",
		"pos": warehouse_center + Vector3(-2.4, 1.2, 2.8),
		"prompt": "[E] ขนเสบียงชุดมาตรฐานขึ้นรถทันที (ด่วน)",
		"sub": "เติมน้ำมัน 260L, อาหาร 14, อะไหล่ 10, ยางอะไหล่ 2 เส้นขึ้นรถทันที",
		"type": "quickload", "label": "ชุดเสบียงมาตรฐาน", "amount": 1.0
	})

func get_warehouse_door_pos() -> Vector3:
	return warehouse_center + Vector3(-6.9, 1.4, 0.0)

func toggle_warehouse_door() -> void:
	GameState.warehouse_door_open = not GameState.warehouse_door_open
	AudioManager.play_sfx("click")
	GameState.notify("ประตูโรงเก็บเสบียง: " + ("เปิด" if GameState.warehouse_door_open else "ปิด"), "info")

func is_point_inside_warehouse(p: Vector3) -> bool:
	return (
		absf(p.x - warehouse_center.x) < warehouse_half.x - 0.25 and
		absf(p.z - warehouse_center.z) < warehouse_half.y - 0.25
	)

func resolve_warehouse_collision(old_pos: Vector3, new_pos: Vector3) -> Vector3:
	# Clean collision against the 4 walls of the Supply Warehouse, allowing passage through the open door!
	var cx := warehouse_center.x
	var cz := warehouse_center.z
	var min_x := cx - warehouse_half.x - 0.55
	var max_x := cx + warehouse_half.x + 0.55
	var min_z := cz - warehouse_half.y - 0.55
	var max_z := cz + warehouse_half.y + 0.55

	var in_z_door := absf(new_pos.z - cz) < 1.25
	var was_inside := is_point_inside_warehouse(old_pos)

	if was_inside:
		# Keep player cleanly inside interior walls, except exiting through open front door (-X)
		var out_p := new_pos
		if out_p.x < cx - warehouse_half.x + 0.55:
			if not (GameState.warehouse_door_open and in_z_door):
				out_p.x = cx - warehouse_half.x + 0.55
		out_p.x = minf(out_p.x, cx + warehouse_half.x - 0.65)
		out_p.z = clampf(out_p.z, cz - warehouse_half.y + 0.65, cz + warehouse_half.y - 0.65)
		return out_p
	else:
		# Outside: prevent walking through exterior walls except entering through open front door!
		if new_pos.x > min_x and new_pos.x < max_x and new_pos.z > min_z and new_pos.z < max_z:
			if GameState.warehouse_door_open and in_z_door and old_pos.x < cx - warehouse_half.x + 0.5:
				return new_pos
			# Push out along shallowest axis
			var d_left := absf(old_pos.x - min_x)
			var d_right := absf(old_pos.x - max_x)
			var d_top := absf(old_pos.z - min_z)
			var d_bot := absf(old_pos.z - max_z)
			var m := minf(minf(d_left, d_right), minf(d_top, d_bot))
			var res := new_pos
			if m == d_left: res.x = min_x
			elif m == d_right: res.x = max_x
			elif m == d_top: res.z = min_z
			else: res.z = max_z
			return res
		return new_pos

func get_floor_height_for_player(pos: Vector3) -> float:
	if is_point_inside_warehouse(pos):
		return warehouse_center.y + 0.26
	for st in abandoned_stations:
		if is_point_inside_abandoned_station(pos, st):
			return float(st["center"].y) + 0.26
	return get_terrain_height(pos.x, pos.z)

# ==============================================================
# 4 WALKABLE ABANDONED RESEARCH STATIONS ALONG THE CONTINENT!
# ==============================================================
func _build_abandoned_stations() -> void:
	abandoned_stations.clear()
	var defs := [
		{"z": -560.0,  "dx": 28.0,  "name": "สถานีวิจัยทิ้งร้าง Bravo",   "fuel": 65.0, "food": 5, "parts": 4, "med": 1, "flares": 1},
		{"z": -1080.0, "dx": -28.0, "name": "สถานีวิจัยทิ้งร้าง Charlie", "fuel": 70.0, "food": 6, "parts": 4, "med": 1, "flares": 2},
		{"z": -1560.0, "dx": 28.0,  "name": "สถานีวิจัยทิ้งร้าง Delta",   "fuel": 75.0, "food": 6, "parts": 5, "med": 1, "flares": 1},
		{"z": -1960.0, "dx": -26.0, "name": "สถานีวิจัยทิ้งร้าง Echo",    "fuel": 65.0, "food": 5, "parts": 4, "med": 1, "flares": 2},
	]

	var mat_floor := StandardMaterial3D.new()
	mat_floor.albedo_texture = load("res://assets/pbr/concrete_floor_02/diff.jpg")
	mat_floor.normal_enabled = true
	mat_floor.normal_texture = load("res://assets/pbr/concrete_floor_02/nor.jpg")
	mat_floor.uv1_triplanar = true
	mat_floor.uv1_scale = Vector3(0.35, 0.35, 0.35)

	for d in defs:
		var z := float(d["z"])
		var dx := float(d["dx"])
		var x := get_corridor_center_x(z) + dx
		# Raise station foundation slightly above highest corner so snow never pokes through the interior floor!
		var y := maxf(
			maxf(get_terrain_height(x - 5.0, z - 5.0), get_terrain_height(x + 5.0, z - 5.0)),
			maxf(get_terrain_height(x - 5.0, z + 5.0), get_terrain_height(x + 5.0, z + 5.0))
		)
		var center := Vector3(x, y, z)
		# Door faces toward the expedition corridor (-X if station is on right side, +X if on left side!)
		var door_side := -1.0 if dx > 0.0 else 1.0
		var half_w := 5.2
		var half_d := 5.6

		var root := Node3D.new()
		root.name = str(d["name"])
		root.position = center
		add_child(root)

		# Concrete Floor + Step Ramp + Corrugated Roof & Walls
		_add_box(root, Vector3(half_w * 2.0, 0.30, half_d * 2.0), Vector3(0.0, 0.15, 0.0), mat_floor)
		_add_box(root, Vector3(2.2, 0.20, 3.2), Vector3(door_side * (half_w + 0.9), 0.10, 0.0), mat_floor)
		_add_box(root, Vector3(half_w * 2.1, 0.35, half_d * 2.1), Vector3(0.0, 4.45, 0.0), _mat_station)
		_add_box(root, Vector3(half_w * 2.14, 0.45, half_d * 2.14), Vector3(0.0, 4.25, 0.0), _mat_station_orange)

		# Back wall, North wall, South wall
		_add_box(root, Vector3(0.32, 4.3, half_d * 2.0), Vector3(-door_side * half_w, 2.15, 0.0), _mat_station)
		_add_box(root, Vector3(half_w * 2.0, 4.3, 0.32), Vector3(0.0, 2.15, -half_d), _mat_station)
		_add_box(root, Vector3(half_w * 2.0, 4.3, 0.32), Vector3(0.0, 2.15, half_d), _mat_station)

		# Front wall with 2.6m wide walkable doorway!
		_add_box(root, Vector3(0.32, 4.3, 4.3), Vector3(door_side * half_w, 2.15, -3.45), _mat_station)
		_add_box(root, Vector3(0.32, 4.3, 4.3), Vector3(door_side * half_w, 2.15, 3.45), _mat_station)
		_add_box(root, Vector3(0.32, 1.4, 2.6), Vector3(door_side * half_w, 3.60, 0.0), _mat_station)
		_add_box(root, Vector3(0.42, 0.25, 3.1), Vector3(door_side * (half_w + 0.06), 3.05, 0.0), _mat_beacon_orange)

		var sign_yaw := -90.0 if door_side < 0.0 else 90.0
		_add_sign3d(root, str(d["name"]), Vector3(door_side * (half_w + 0.25), 3.65, 0.0), Vector3(0, sign_yaw, 0), Color(1.0, 0.85, 0.35), 0.011)

		# Hinged Entrance Door
		var d_pivot := Node3D.new()
		d_pivot.position = Vector3(door_side * half_w, 0.25, -1.25)
		root.add_child(d_pivot)
		_add_box(d_pivot, Vector3(0.16, 2.75, 2.5), Vector3(0.0, 1.38, 1.25), _mat_station_orange)
		_add_box(d_pivot, Vector3(0.22, 0.72, 0.78), Vector3(0.0, 1.85, 1.25), _mat_window_glow)

		# Tall Blinking Distress Beacon Mast (visible through snowstorms!)
		_add_cyl(root, 0.22, 14.0, Vector3(-door_side * 3.8, 7.0, -4.0), _mat_station_orange)
		var b_bulb := _add_cyl(root, 0.45, 0.65, Vector3(-door_side * 3.8, 14.2, -4.0), _mat_beacon_orange)
		var bl := OmniLight3D.new()
		bl.position = Vector3(-door_side * 3.8, 14.5, -4.0)
		bl.light_color = Color(1.0, 0.50, 0.12)
		bl.light_energy = 11.0
		bl.omni_range = 65.0
		root.add_child(bl)

		# Sheltered Dim Emergency Lamp Inside
		_spawn_gltf(root, "res://assets/models/hanging_industrial_lamp/hanging_industrial_lamp.gltf", Vector3(0.0, 4.25, 0.0), Vector3.ZERO, Vector3(0.95, 0.95, 0.95))
		var in_light := OmniLight3D.new()
		in_light.position = Vector3(0.0, 3.4, 0.0)
		in_light.light_color = Color(1.0, 0.76, 0.42)
		in_light.light_energy = 2.6
		in_light.omni_range = 12.0
		root.add_child(in_light)

		# 3 Lootable Supply Zones inside the Abandoned Research Station!
		var back_x := -door_side * 3.2
		var fuel_prop := Node3D.new()
		fuel_prop.position = Vector3(back_x, 0.30, -3.2)
		root.add_child(fuel_prop)
		_spawn_gltf(fuel_prop, "res://assets/models/barrel_03/barrel_03.gltf", Vector3(0, 0, 0), Vector3(0, 20, 0), Vector3(1.2, 1.2, 1.2))
		_spawn_gltf(fuel_prop, "res://assets/models/metal_jerrycan/metal_jerrycan.gltf", Vector3(door_side * 1.1, 0, 0.4), Vector3(0, 45, 0), Vector3(1.3, 1.3, 1.3))
		_add_sign3d(fuel_prop, "ถังน้ำมัน (+%.0fL)" % float(d["fuel"]), Vector3(0, 1.9, 0), Vector3(0, sign_yaw, 0))

		var food_prop := Node3D.new()
		food_prop.position = Vector3(back_x, 0.30, 0.0)
		root.add_child(food_prop)
		_spawn_gltf(food_prop, "res://assets/models/dining_table/dining_table.gltf", Vector3(0, 0, 0), Vector3(0, 90, 0), Vector3(0.75, 0.95, 0.75))
		_spawn_gltf(food_prop, "res://assets/models/ammo_box/ammo_box.gltf", Vector3(0, 0.80, -0.35), Vector3(0, 15, 0), Vector3(2.4, 2.4, 2.4))
		_spawn_gltf(food_prop, "res://assets/models/ammo_box/ammo_box.gltf", Vector3(0, 0.80, 0.45), Vector3(0, -10, 0), Vector3(2.4, 2.4, 2.4))
		_add_sign3d(food_prop, "เสบียงอาหาร (+%d)" % int(d["food"]), Vector3(0, 1.9, 0), Vector3(0, sign_yaw, 0))

		var gear_prop := Node3D.new()
		gear_prop.position = Vector3(back_x, 0.30, 3.2)
		root.add_child(gear_prop)
		_spawn_gltf(gear_prop, "res://assets/models/metal_tool_chest/metal_tool_chest.gltf", Vector3(0, 0, -0.4), Vector3(0, sign_yaw, 0), Vector3(1.25, 1.25, 1.25))
		_spawn_gltf(gear_prop, "res://assets/models/medical_box/medical_box.gltf", Vector3(0, 0, 0.75), Vector3(0, sign_yaw, 0), Vector3(1.4, 1.4, 1.4))
		_add_sign3d(gear_prop, "อะไหล่ (+%d) & ยา (+%d)" % [int(d["parts"]), int(d["med"])], Vector3(0, 1.8, 0), Vector3(0, sign_yaw, 0))

		abandoned_stations.append({
			"name": str(d["name"]),
			"center": center,
			"half_w": half_w,
			"half_d": half_d,
			"door_side": door_side,
			"door_pos": center + Vector3(door_side * half_w, 1.4, 0.0),
			"door_pivot": d_pivot,
			"door_open": false,
			"door_angle": 0.0,
			"beacon_light": bl,
			"beacon_bulb": b_bulb,
			"in_light": in_light,
			"fuel_pos": center + Vector3(back_x, 1.2, -3.2),
			"food_pos": center + Vector3(back_x, 1.2, 0.0),
			"gear_pos": center + Vector3(back_x, 1.2, 3.2),
			"fuel_node": fuel_prop,
			"food_node": food_prop,
			"gear_node": gear_prop,
			"fuel_amt": float(d["fuel"]),
			"food_amt": int(d["food"]),
			"parts_amt": int(d["parts"]),
			"med_amt": int(d["med"]),
			"flares_amt": int(d["flares"]),
			"fuel_looted": false,
			"food_looted": false,
			"gear_looted": false,
		})

func is_point_inside_abandoned_station(p: Vector3, st: Dictionary) -> bool:
	var c: Vector3 = st["center"]
	return absf(p.x - c.x) < float(st["half_w"]) - 0.25 and absf(p.z - c.z) < float(st["half_d"]) - 0.25

func get_abandoned_station_containing(p: Vector3) -> Dictionary:
	for st in abandoned_stations:
		if is_point_inside_abandoned_station(p, st):
			return st
	return {}

func resolve_abandoned_stations_collision(old_pos: Vector3, new_pos: Vector3) -> Vector3:
	var cur := new_pos
	for st in abandoned_stations:
		var c: Vector3 = st["center"]
		var hw: float = st["half_w"]
		var hd: float = st["half_d"]
		var ds: float = st["door_side"]
		var door_open: bool = st["door_open"]
		var in_z_door := absf(cur.z - c.z) < 1.15
		var was_in := is_point_inside_abandoned_station(old_pos, st)
		if was_in:
			if ds < 0.0:
				if cur.x < c.x - hw + 0.55 and not (door_open and in_z_door):
					cur.x = c.x - hw + 0.55
				cur.x = minf(cur.x, c.x + hw - 0.65)
			else:
				if cur.x > c.x + hw - 0.55 and not (door_open and in_z_door):
					cur.x = c.x + hw - 0.55
				cur.x = maxf(cur.x, c.x - hw + 0.65)
			cur.z = clampf(cur.z, c.z - hd + 0.65, c.z + hd - 0.65)
		else:
			var min_x := c.x - hw - 0.55
			var max_x := c.x + hw + 0.55
			var min_z := c.z - hd - 0.55
			var max_z := c.z + hd + 0.55
			if cur.x > min_x and cur.x < max_x and cur.z > min_z and cur.z < max_z:
				var entering := door_open and in_z_door and ((ds < 0.0 and old_pos.x < c.x - hw + 0.5) or (ds > 0.0 and old_pos.x > c.x + hw - 0.5))
				if entering:
					continue
				var d_l := absf(old_pos.x - min_x)
				var d_r := absf(old_pos.x - max_x)
				var d_t := absf(old_pos.z - min_z)
				var d_b := absf(old_pos.z - max_z)
				var m := minf(minf(d_l, d_r), minf(d_t, d_b))
				if m == d_l: cur.x = min_x
				elif m == d_r: cur.x = max_x
				elif m == d_t: cur.z = min_z
				else: cur.z = max_z
	return cur

func loot_abandoned_station_item(st: Dictionary, slot: String) -> void:
	match slot:
		"fuel":
			if st["fuel_looted"]: return
			st["fuel_looted"] = true
			st["fuel_node"].visible = false
			var amt: float = st["fuel_amt"]
			var space_main := GameState.MAX_FUEL_TANK - GameState.fuel
			var to_main := minf(space_main, amt)
			GameState.fuel += to_main
			GameState.reserve_fuel += maxf(0.0, amt - to_main)
			AudioManager.play_sfx("scavenge")
			GameState.notify("เก็บน้ำมันดีเซลจาก %s +%.0f ลิตร!" % [st["name"], amt], "good")
		"food":
			if st["food_looted"]: return
			st["food_looted"] = true
			st["food_node"].visible = false
			GameState.food += int(st["food_amt"])
			AudioManager.play_sfx("scavenge")
			GameState.notify("เก็บเสบียงอาหารจาก %s +%d ชุด!" % [st["name"], int(st["food_amt"])], "good")
		"gear":
			if st["gear_looted"]: return
			st["gear_looted"] = true
			st["gear_node"].visible = false
			GameState.spare_parts += int(st["parts_amt"])
			GameState.medkits += int(st["med_amt"])
			GameState.flares += int(st["flares_amt"])
			AudioManager.play_sfx("scavenge")
			GameState.notify("เก็บอะไหล่ +%d, ยา +%d, พลุ +%d จาก %s!" % [int(st["parts_amt"]), int(st["med_amt"]), int(st["flares_amt"]), st["name"]], "good")
	if st["fuel_looted"] and st["food_looted"] and st["gear_looted"]:
		GameState.caches_scavenged += 1
		st["beacon_light"].visible = false
		st["beacon_bulb"].visible = false
	_sync_radar_static_data()

func _sync_radar_static_data() -> void:
	GameState.radar_crevasses.clear()
	for cr in crevasses:
		GameState.radar_crevasses.append({"z": float(cr["z"]), "bridge_x": float(cr["bridge_x"])})
	GameState.radar_stations.clear()
	for st in abandoned_stations:
		var all_looted: bool = st["fuel_looted"] and st["food_looted"] and st["gear_looted"]
		GameState.radar_stations.append({"pos": st["center"], "name": st["name"], "looted": all_looted})
	for c in caches:
		GameState.radar_stations.append({"pos": c["pos"], "name": c["name"], "looted": bool(c["looted"])})

func _build_station_omega() -> void:
	var root := Node3D.new()
	root.name = "StationOmega"
	var oz := GameState.DESTINATION_Z
	var base_y := get_terrain_height(0.0, oz)
	root.position = Vector3(0.0, base_y, oz)
	add_child(root)

	# Iconic Geodesic Antarctic Research Dome!
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 12.5
	sm.height = 16.0
	sm.radial_segments = 16
	sm.rings = 8
	dome.mesh = sm
	dome.material_override = _mat_station
	dome.position = Vector3(0.0, 1.5, -18.0)
	root.add_child(dome)

	# Glowing dome entry ring & windows
	_add_box(root, Vector3(8.5, 4.2, 5.5), Vector3(0.0, 2.2, -5.5), _mat_station_orange)
	_add_box(root, Vector3(5.4, 2.4, 0.3), Vector3(0.0, 2.4, -2.7), _mat_window_glow)

	# Flanking Science Labs
	for side in [-1.0, 1.0]:
		_add_box(root, Vector3(14.0, 4.8, 9.0), Vector3(side * 22.0, 3.2, -10.0), _mat_station)
		_add_box(root, Vector3(14.4, 0.6, 9.4), Vector3(side * 22.0, 5.8, -10.0), _mat_station_orange)
		_add_box(root, Vector3(11.0, 1.6, 0.25), Vector3(side * 22.0, 3.6, -5.4), _mat_window_glow)

	# Tall Omega Beacon Tower (visible from far away through snow!)
	_add_cyl(root, 0.45, 36.0, Vector3(16.0, 18.0, -22.0), _mat_station_orange)
	var beacon := OmniLight3D.new()
	beacon.position = Vector3(16.0, 36.5, -22.0)
	beacon.light_color = Color(0.25, 1.0, 0.68) # Emerald green arrival beacon!
	beacon.light_energy = 18.0
	beacon.omni_range = 120.0
	root.add_child(beacon)
	var mat_green_b := StandardMaterial3D.new()
	mat_green_b.albedo_color = Color(0.25, 1.0, 0.68)
	mat_green_b.emission_enabled = true
	mat_green_b.emission = Color(0.2, 1.0, 0.6)
	mat_green_b.emission_energy_multiplier = 4.5
	_add_cyl(root, 0.8, 1.2, Vector3(16.0, 36.4, -22.0), mat_green_b)

	# Illuminated Arrival Pad Ring (Goal Zone)
	for i in range(8):
		var a := i * TAU / 8.0
		var px := cos(a) * 14.0
		var pz := sin(a) * 14.0 + 10.0
		_add_cyl(root, 0.45, 0.8, Vector3(px, 0.4, pz), mat_green_b)
	var pad_light := OmniLight3D.new()
	pad_light.position = Vector3(0.0, 11.0, 8.0)
	pad_light.light_color = Color(0.55, 1.0, 0.82)
	pad_light.light_energy = 11.0
	pad_light.omni_range = 52.0
	root.add_child(pad_light)

func _build_trail_flags_and_bridges() -> void:
	# Expedition route marker flags along the corridor (lifesavers during whiteouts!)
	var z := -65.0
	while z > GameState.DESTINATION_Z + 80.0:
		var cx := get_corridor_center_x(z)
		var side := -14.0 if (int(absf(z) / 85.0) % 2 == 0) else 14.0
		var fx := cx + side
		if not is_in_crevasse(fx, z):
			_place_trail_flag(fx, z)
		z -= 85.0

	# Twin bright safety flags marking every Crevasse Ice Bridge entrance & exit!
	for cr in crevasses:
		var bx := float(cr["bridge_x"])
		var bhw := float(cr["bridge_hw"]) - 1.2
		var cz := float(cr["z"])
		var hw := float(cr["half_w"]) + 3.5
		_place_trail_flag(bx - bhw, cz + hw, true)
		_place_trail_flag(bx + bhw, cz + hw, true)
		_place_trail_flag(bx - bhw, cz - hw, true)
		_place_trail_flag(bx + bhw, cz - hw, true)

func _place_trail_flag(x: float, z: float, bright: bool = false) -> void:
	var y := get_terrain_height(x, z)
	var pole := Node3D.new()
	pole.position = Vector3(x, y, z)
	add_child(pole)
	_add_cyl(pole, 0.06, 4.2, Vector3(0, 2.0, 0), _mat_dark_steel)
	_add_box(pole, Vector3(1.15, 0.65, 0.06), Vector3(0.58, 3.65, 0), _mat_beacon_orange if bright else _mat_flag_red)

func _build_supply_caches() -> void:
	# 8 rich scavengeable outposts & air-drop supply caches along the continent!
	var defs := [
		{"z": -270.0,  "dx": -18.0, "name": "จุดเสบียงหน้าด่าน Alpha", "food": 4, "fuel": 40.0, "parts": 2, "med": 1, "flares": 1},
		{"z": -610.0,  "dx": 24.0,  "name": "ซากเลื่อนเสบียงร้าง", "food": 5, "fuel": 35.0, "parts": 3, "med": 0, "flares": 1},
		{"z": -980.0,  "dx": -22.0, "name": "กล่องทิ้งร่มฉุกเฉิน #1", "food": 4, "fuel": 50.0, "parts": 3, "med": 1, "flares": 2},
		{"z": -1380.0, "dx": 22.0,  "name": "สถานีตรวจอากาศร้าง", "food": 5, "fuel": 55.0, "parts": 4, "med": 1, "flares": 1},
		{"z": -1790.0, "dx": -20.0, "name": "ซากรถตีนตะขาบสำรวจ", "food": 4, "fuel": 60.0, "parts": 4, "med": 1, "flares": 2},
		{"z": -2150.0, "dx": 18.0,  "name": "กล่องทิ้งร่มฉุกเฉิน #2", "food": 5, "fuel": 45.0, "parts": 3, "med": 1, "flares": 1},
	]

	for d in defs:
		var z := float(d["z"])
		var x := get_corridor_center_x(z) + float(d["dx"])
		var y := get_terrain_height(x, z)

		var node := Node3D.new()
		node.position = Vector3(x, y, z)
		add_child(node)

		# Real Poly Haven Supply Crates, Steel Fuel Barrels, Jerrycans & Beacon Mast!
		_spawn_gltf(node, "res://assets/models/ammo_box/ammo_box.gltf", Vector3(0.0, 0.0, 0.0), Vector3(0, 15, 0), Vector3(2.0, 2.0, 2.0))
		_spawn_gltf(node, "res://assets/models/barrel_03/barrel_03.gltf", Vector3(-1.6, 0.0, -0.4), Vector3(0, 40, 0), Vector3(1.3, 1.3, 1.3))
		_spawn_gltf(node, "res://assets/models/barrel_03/barrel_03.gltf", Vector3(-1.6, 0.0, 0.9), Vector3(0, 120, 0), Vector3(1.3, 1.3, 1.3))
		_spawn_gltf(node, "res://assets/models/metal_jerrycan/metal_jerrycan.gltf", Vector3(1.5, 0.0, 0.5), Vector3(0, -25, 0), Vector3(1.6, 1.6, 1.6))
		# Tall glowing emergency beacon mast
		_add_cyl(node, 0.08, 6.0, Vector3(0, 3.0, -1.6), _mat_dark_steel)
		var b_bulb := _add_cyl(node, 0.32, 0.55, Vector3(0, 6.2, -1.6), _mat_beacon_orange)

		var bl := OmniLight3D.new()
		bl.position = Vector3(0, 6.4, -1.6)
		bl.light_color = Color(1.0, 0.45, 0.1)
		bl.light_energy = 5.5
		bl.omni_range = 28.0
		node.add_child(bl)

		var entry: Dictionary = d.duplicate()
		entry["pos"] = Vector3(x, y, z)
		entry["node"] = node
		entry["light"] = bl
		entry["bulb"] = b_bulb
		entry["looted"] = false
		caches.append(entry)

func _build_snowfall_particles() -> void:
	snow_particles = GPUParticles3D.new()
	snow_particles.name = "BlizzardSnow"
	var is_mob := OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile")
	snow_particles.amount = 340 if is_mob else (620 if OS.has_feature("web") else 1400)
	snow_particles.lifetime = 3.2
	snow_particles.visibility_aabb = AABB(Vector3(-70, -40, -70), Vector3(140, 80, 140))

	snow_pm = ParticleProcessMaterial.new()
	snow_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	snow_pm.emission_box_extents = Vector3(48.0, 16.0, 48.0)
	snow_pm.direction = Vector3(-0.6, -1.0, 0.3)
	snow_pm.spread = 22.0
	snow_pm.initial_velocity_min = 4.5
	snow_pm.initial_velocity_max = 9.0
	snow_pm.gravity = Vector3(-2.0, -3.5, 0.0)
	snow_pm.scale_min = 0.08
	snow_pm.scale_max = 0.20
	snow_pm.color = Color(0.76, 0.86, 0.98, 0.62)
	snow_particles.process_material = snow_pm

	var qm := QuadMesh.new()
	qm.size = Vector2(0.26, 0.26)
	var sm := StandardMaterial3D.new()
	sm.albedo_texture = load("res://assets/textures/snowflake.png")
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	qm.material = sm
	snow_particles.draw_pass_1 = qm
	add_child(snow_particles)

	# Low-lying wind-blown snow drift mist skimming over the Antarctic terrain (cinematic polar wind!)
	ground_drift_particles = GPUParticles3D.new()
	ground_drift_particles.name = "GroundSnowDrift"
	ground_drift_particles.amount = 65 if is_mob else (110 if OS.has_feature("web") else 220)
	ground_drift_particles.lifetime = 2.6
	ground_drift_particles.visibility_aabb = AABB(Vector3(-55, -10, -55), Vector3(110, 22, 110))
	var gpm := ParticleProcessMaterial.new()
	gpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	gpm.emission_box_extents = Vector3(36.0, 1.1, 36.0)
	gpm.direction = Vector3(-1.0, 0.05, 0.25)
	gpm.spread = 14.0
	gpm.initial_velocity_min = 6.0
	gpm.initial_velocity_max = 12.5
	gpm.gravity = Vector3(0.0, -0.3, 0.0)
	gpm.scale_min = 0.75
	gpm.scale_max = 1.65
	gpm.color = Color(0.76, 0.88, 1.0, 0.065)
	ground_drift_particles.process_material = gpm
	var gqm := QuadMesh.new()
	gqm.size = Vector2(1.4, 0.55)
	var gsm := StandardMaterial3D.new()
	gsm.albedo_texture = load("res://assets/textures/smoke_puff.png")
	gsm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gsm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	gsm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gsm.vertex_color_use_as_albedo = true
	gqm.material = gsm
	ground_drift_particles.draw_pass_1 = gqm
	add_child(ground_drift_particles)

func reset_world() -> void:
	_weather_timer = 28.0
	_target_storm = 0.0
	_target_aurora = 0.65
	_was_in_blizzard = false
	_avalanche_cooldown = 24.0
	_avalanche_active_timer = 0.0
	for b in _active_boulders:
		if is_instance_valid(b["node"]):
			b["node"].queue_free()
	_active_boulders.clear()
	for f in _active_flares:
		if is_instance_valid(f["node"]):
			f["node"].queue_free()
	_active_flares.clear()

	for c in caches:
		c["looted"] = false
		c["light"].visible = true
		c["bulb"].visible = true

	for st in abandoned_stations:
		st["door_open"] = false
		st["fuel_looted"] = false
		st["food_looted"] = false
		st["gear_looted"] = false
		st["fuel_node"].visible = true
		st["food_node"].visible = true
		st["gear_node"].visible = true
		st["beacon_light"].visible = true
		st["beacon_bulb"].visible = true

	_sync_radar_static_data()
	GameState.avalanche_warning.emit(false)
	GameState.active_avalanche = false

func _on_sleep_skip(_hours: float) -> void:
	# Sleeping lets a raging blizzard calm down into clearer weather or Aurora!
	if GameState.weather == GameState.Weather.BLIZZARD:
		GameState.storms_survived += 1
		GameState.weather = GameState.Weather.AURORA
		_target_storm = 0.08
		_target_aurora = 0.95
		_weather_timer = 48.0

func _unhandled_input(_event: InputEvent) -> void:
	pass

func try_loot_cache_near(pos: Vector3, max_dist: float = 16.0) -> bool:
	for i in range(caches.size()):
		var c := caches[i]
		if c["looted"]:
			continue
		if pos.distance_to(c["pos"]) < max_dist:
			_loot_cache(i)
			return true
	return false

func get_nearest_cache_near(pos: Vector3, max_dist: float = 16.0) -> Dictionary:
	for c in caches:
		if not c["looted"] and pos.distance_to(c["pos"]) < max_dist:
			return c
	return {}

func _loot_cache(idx: int) -> void:
	var c := caches[idx]
	if c["looted"]:
		return
	c["looted"] = true
	c["light"].visible = false
	c["bulb"].visible = false
	GameState.food += int(c["food"])
	GameState.reserve_fuel += float(c["fuel"])
	GameState.spare_parts += int(c["parts"])
	GameState.medkits += int(c["med"])
	GameState.flares += int(c["flares"])
	GameState.caches_scavenged += 1
	AudioManager.play_sfx("scavenge")
	GameState.notify(
		"เก็บเสบียงจาก %s: อาหาร +%d | น้ำมันสำรอง +%.0fL | อะไหล่ +%d" % [c["name"], int(c["food"]), float(c["fuel"]), int(c["parts"])],
		"good"
	)

func spawn_flare(origin: Vector3, fwd: Vector3) -> void:
	var node := Node3D.new()
	node.position = origin
	add_child(node)

	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.42
	orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.35, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.28, 0.12)
	mat.emission_energy_multiplier = 8.0
	orb.material_override = mat
	node.add_child(orb)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.42, 0.22)
	light.light_energy = 24.0
	light.omni_range = 105.0
	light.light_volumetric_fog_energy = 3.0
	node.add_child(light)

	_active_flares.append({
		"node": node,
		"vel": fwd * 14.0 + Vector3(0, 26.0, 0),
		"life": 18.0,
		"light": light
	})

func _process(delta: float) -> void:
	if cruiser:
		snow_particles.global_position = cruiser.global_position + Vector3(0, 16.0, 0)
		if ground_drift_particles:
			ground_drift_particles.global_position = cruiser.global_position + Vector3(0, 1.2, -10.0)

	# Smoothly swing Supply Warehouse & Abandoned Research Station doors!
	if warehouse_door_pivot:
		var target_a := deg_to_rad(105.0) if GameState.warehouse_door_open else 0.0
		warehouse_door_angle = lerpf(warehouse_door_angle, target_a, delta * 7.0)
		warehouse_door_pivot.rotation.y = warehouse_door_angle

	var t_now := Time.get_ticks_msec() * 0.001
	for i in range(abandoned_stations.size()):
		var st := abandoned_stations[i]
		var t_ang := deg_to_rad(105.0 * (-float(st["door_side"]))) if st["door_open"] else 0.0
		st["door_angle"] = lerpf(float(st["door_angle"]), t_ang, delta * 7.0)
		st["door_pivot"].rotation.y = float(st["door_angle"])
		# Eerie slow distress beacon pulse & subtle derelict flickering interior lamp!
		var b_pulse := 0.35 + 0.65 * pow(0.5 + 0.5 * sin(t_now * 2.4 + float(i) * 1.7), 2.0)
		st["beacon_light"].light_energy = 14.0 * b_pulse
		var flk := 1.0 if sin(t_now * 19.0 + float(i) * 3.1) > -0.78 else 0.35
		st["in_light"].light_energy = 2.4 * flk

	# Sync live avalanche boulder positions for Cockpit & HUD Radar!
	GameState.radar_boulders.clear()
	for b in _active_boulders:
		if is_instance_valid(b["node"]):
			GameState.radar_boulders.append(b["node"].global_position)

	_update_weather(delta)
	_update_avalanches(delta)
	_update_flares(delta)

	if GameState.phase == GameState.Phase.PLAYING:
		GameState.update_survival(delta)

func _update_weather(delta: float) -> void:
	if GameState.phase == GameState.Phase.TITLE:
		# Hauntingly beautiful Polar Night with glowing emerald/violet Aurora Borealis at Station Alpha!
		GameState.storm_intensity = lerpf(GameState.storm_intensity, 0.08, delta)
		GameState.aurora_intensity = lerpf(GameState.aurora_intensity, 1.0, delta)
		GameState.outside_temp = -28.0
		_apply_atmosphere_visuals(delta)
		return

	# Calm, eerie starlit & aurora night while preparing at Station Alpha
	if cruiser and cruiser.global_position.z > -45.0:
		GameState.weather = GameState.Weather.AURORA
		GameState.storm_intensity = lerpf(GameState.storm_intensity, 0.06, delta)
		GameState.aurora_intensity = lerpf(GameState.aurora_intensity, 0.92, delta)
		GameState.outside_temp = -26.0
		_apply_atmosphere_visuals(delta)
		return

	_weather_timer -= delta
	if _weather_timer <= 0.0:
		var was_bliz := (GameState.weather == GameState.Weather.BLIZZARD)
		if was_bliz:
			GameState.storms_survived += 1
			GameState.notify("พายุหิมะกลางคืนเริ่มซาลง แสงจันทร์และแสงเหนือกลับมาส่องสว่างอีกครั้ง", "good")

		var roll := randf()
		if was_bliz:
			if roll < 0.62:
				GameState.weather = GameState.Weather.AURORA
				_target_storm = 0.06
				_target_aurora = 1.0
				_weather_timer = 46.0
				GameState.notify("แสงเหนือสีมรกต-ม่วงพาดผ่านท้องฟ้าราตรีอันเงียบสงัด...", "info")
			else:
				GameState.weather = GameState.Weather.CLEAR
				_target_storm = 0.0
				_target_aurora = 0.45
				_weather_timer = 44.0
		elif roll < 0.38:
			GameState.weather = GameState.Weather.BLIZZARD
			_target_storm = 0.95
			_target_aurora = 0.0
			_weather_timer = 38.0
			GameState.notify("⚠️ พายุหิมะมืดมิดกำลังพัดถล่ม! เปิดไฟหน้ารถ [L] ยิงพลุ [F] และเร่งฮีตเตอร์ [H]", "danger")
		elif roll < 0.70:
			GameState.weather = GameState.Weather.SNOWING
			_target_storm = 0.45
			_target_aurora = 0.35
			_weather_timer = 36.0
			GameState.notify("หิมะเริ่มโปรยหนักในความมืด อุณหภูมิภายนอกดิ่งลง", "warn")
		else:
			GameState.weather = GameState.Weather.AURORA
			_target_storm = 0.08
			_target_aurora = 1.0
			_weather_timer = 45.0

	GameState.storm_intensity = lerpf(GameState.storm_intensity, _target_storm, delta * 0.25)
	GameState.aurora_intensity = lerpf(GameState.aurora_intensity, _target_aurora, delta * 0.3)

	var target_temp := lerpf(-26.0, -60.0, GameState.storm_intensity)
	if GameState.weather == GameState.Weather.AURORA:
		target_temp -= 6.0
	GameState.outside_temp = lerpf(GameState.outside_temp, target_temp, delta * 0.4)

	_apply_atmosphere_visuals(delta)

func _apply_atmosphere_visuals(_delta: float) -> void:
	var s := GameState.storm_intensity
	var a := GameState.aurora_intensity

	# Permanent Polar Night palette: Abyssal Indigo -> Ghostly Slate-Teal Horizon
	var top_moon := Color(0.010, 0.018, 0.045)
	var top_aur := Color(0.006, 0.016, 0.032)
	var hor_moon := Color(0.055, 0.105, 0.175)
	var hor_aur := Color(0.038, 0.115, 0.145)

	var top_col := top_moon.lerp(top_aur, a * 0.8)
	var hor_col := hor_moon.lerp(hor_aur, a * 0.75)

	sky_mat.set_shader_parameter("sky_top_color", top_col)
	sky_mat.set_shader_parameter("sky_horizon_color", hor_col)
	sky_mat.set_shader_parameter("storm_intensity", s)
	sky_mat.set_shader_parameter("aurora_intensity", a)
	sky_mat.set_shader_parameter("star_intensity", 0.95)

	# Crisp sculpting Polar Moonlight casting long shadows across snow dunes & glaciers!
	sun_light.light_energy = lerpf(0.62, 0.14, s)
	sun_light.light_color = Color(0.62, 0.82, 1.0).lerp(Color(0.32, 0.48, 0.72), s)
	if aurora_fill_light:
		aurora_fill_light.light_energy = lerpf(0.14, 0.34, a) * (1.0 - s * 0.75)
	if _mat_terrain:
		_mat_terrain.set_shader_parameter("aurora_bounce", a * (1.0 - s * 0.7))

	# Eerie midnight fog thickens dramatically during blizzards!
	env_res.fog_density = lerpf(0.0044, 0.0185, s * s)
	env_res.fog_light_color = hor_col.lerp(Color(0.045, 0.072, 0.115), s)
	env_res.volumetric_fog_density = lerpf(0.0095, 0.029, s)

	snow_pm.direction = Vector3(lerpf(-0.25, -2.4, s), -1.0, lerpf(0.1, 0.65, s)).normalized()
	snow_pm.initial_velocity_min = lerpf(3.5, 16.0, s)
	snow_pm.initial_velocity_max = lerpf(6.5, 26.0, s)
	snow_particles.amount_ratio = clampf(0.28 + s * 0.72, 0.25, 1.0)

func _update_avalanches(delta: float) -> void:
	# Update active tumbling snow/ice boulders
	for i in range(_active_boulders.size() - 1, -1, -1):
		var b := _active_boulders[i]
		b["life"] -= delta
		var node: Node3D = b["node"]
		if not is_instance_valid(node) or b["life"] <= 0.0:
			if is_instance_valid(node):
				node.queue_free()
			_active_boulders.remove_at(i)
			continue

		var pos: Vector3 = node.global_position + b["vel"] * delta
		pos.y = get_terrain_height(pos.x, pos.z) + float(b["radius"]) * 0.75
		node.global_position = pos
		node.rotate_x(delta * 4.2)
		node.rotate_z(delta * 3.1)

		# Check collision with Snow Cruiser!
		if cruiser and not b["hit"] and node.global_position.distance_to(cruiser.global_position + Vector3(0, 2.0, 0)) < float(b["radius"]) + 3.4:
			b["hit"] = true
			_avalanche_hit_this_wave = true
			cruiser.add_trauma(0.85)
			GameState.apply_damage(18.0, 10.0, 12.0, "ก้อนน้ำแข็งจากหิมะถล่มกระแทกตัวถังรถอย่างจัง!")

	if _avalanche_active_timer > 0.0:
		_avalanche_active_timer -= delta
		if cruiser:
			cruiser.add_trauma(delta * 0.35)
		if _avalanche_active_timer <= 0.0:
			GameState.active_avalanche = false
			GameState.avalanche_warning.emit(false)
			if not _avalanche_hit_this_wave and GameState.phase == GameState.Phase.PLAYING:
				GameState.avalanches_dodged += 1
				GameState.notify("หลบหิมะถล่มได้สำเร็จ! ขับต่อไปอย่างระมัดระวัง", "good")

	# Trigger avalanches in the dramatic Mountain Pass zones (z between -520 and -2120)
	if GameState.phase != GameState.Phase.PLAYING or not cruiser:
		return
	if cruiser.global_position.z < -520.0 and cruiser.global_position.z > -2120.0:
		_avalanche_cooldown -= delta
		if _avalanche_cooldown <= 0.0 and _avalanche_active_timer <= 0.0:
			_trigger_avalanche()
			_avalanche_cooldown = randf_range(34.0, 52.0)

func _trigger_avalanche() -> void:
	_avalanche_active_timer = 7.5
	_avalanche_hit_this_wave = false
	GameState.active_avalanche = true
	GameState.avalanche_warning.emit(true)
	AudioManager.play_sfx("avalanche", -1.5)
	GameState.notify("⚠️ ระวังหิมะถล่มจากไหล่เขา!! เร่งเครื่องหรือหักหลบก้อนน้ำแข็ง!", "danger")

	var side := -1.0 if randf() < 0.5 else 1.0
	var base_z := cruiser.global_position.z - randf_range(22.0, 48.0)

	# Spawn 8 tumbling ice & snow boulders cascading down the mountain slope!
	for k in range(8):
		var b_node := Node3D.new()
		var rad := randf_range(1.6, 3.1)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rad
		sm.height = rad * 1.75
		sm.radial_segments = 10
		sm.rings = 6
		mi.mesh = sm
		mi.material_override = _mat_ice_boulder
		b_node.add_child(mi)

		# Billowing white snow cloud trailing each avalanche boulder
		var cloud := GPUParticles3D.new()
		cloud.amount = 24
		cloud.lifetime = 0.9
		var cpm := ParticleProcessMaterial.new()
		cpm.spread = 45.0
		cpm.initial_velocity_min = 1.5
		cpm.initial_velocity_max = 4.0
		cpm.scale_min = 2.0
		cpm.scale_max = 4.2
		cpm.color = Color(0.95, 0.98, 1.0, 0.72)
		cloud.process_material = cpm
		var qm := QuadMesh.new()
		qm.size = Vector2(2.2, 2.2)
		var qmat := StandardMaterial3D.new()
		qmat.albedo_texture = load("res://assets/textures/smoke_puff.png")
		qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.material = qmat
		cloud.draw_pass_1 = qm
		b_node.add_child(cloud)

		var sx := cruiser.global_position.x + side * randf_range(68.0, 96.0)
		var sz := base_z + randf_range(-24.0, 24.0)
		var sy := get_terrain_height(sx, sz) + rad
		b_node.position = Vector3(sx, sy, sz)
		add_child(b_node)

		var vx := -side * randf_range(18.0, 27.0)
		var vz := randf_range(-3.0, 3.0)
		_active_boulders.append({
			"node": b_node,
			"vel": Vector3(vx, 0.0, vz),
			"radius": rad,
			"life": 8.0,
			"hit": false
		})

func _update_flares(delta: float) -> void:
	for i in range(_active_flares.size() - 1, -1, -1):
		var f := _active_flares[i]
		f["life"] -= delta
		var node: Node3D = f["node"]
		if not is_instance_valid(node) or f["life"] <= 0.0:
			if is_instance_valid(node):
				node.queue_free()
			_active_flares.remove_at(i)
			continue

		var vel: Vector3 = f["vel"]
		if vel.y > -2.5:
			vel.y -= 12.0 * delta # Rocket up then parachute slowly down!
		else:
			vel.y = -2.2
			vel.x *= 0.98
			vel.z *= 0.98
		f["vel"] = vel
		node.global_position += vel * delta
		# Gentle flicker
		f["light"].light_energy = 20.0 + sin(Time.get_ticks_msec() * 0.03) * 4.5 * minf(f["life"] / 3.0, 1.0)
