extends Node3D
class_name AntarcticWorld

# Area covered by the baked terrain. tools/bake_terrain.gd uses the same values.
const TERRAIN_X_HALF: float = 330.0
const TERRAIN_Z_NORTH: float = 240.0
const TERRAIN_Z_SOUTH: float = -2640.0
const TERRAIN_CHUNKS: int = 20
const BAY_Z := -600.0 # the frozen bay, on the left of the road (see SeaIce)
const BAY_Y := 0.0
const HMAP_MIN: float = -32.0
const HMAP_SPAN: float = 288.0

var bay_centre: Vector2

signal world_load_progress(pct: float, ready: bool)

@export var cruiser: SnowCruiser
var is_world_ready: bool = false

# Environment & Lighting
var world_env: WorldEnvironment
var env_res: Environment
# Without the glow the renderer keeps no colours brighter than white, and sunlit snow would turn into one flat
# patch. The light is then turned down a little and the picture developed brighter instead.
var lean: bool = false:
	set(v):
		lean = v
		if env_res:
			env_res.tonemap_white = 1.0 if v else 4.0
var shadow_reach: float = 1.0: # shorter on slow machines, see QualityGovernor
	set(v):
		shadow_reach = v
		if sun_light:
			sun_light.directional_shadow_max_distance = (95.0 if GameState.is_mobile else (130.0 if GameState.is_web else 240.0)) * v
var sky_mat: ShaderMaterial
var sun_light: DirectionalLight3D
var aurora_fill_light: DirectionalLight3D
var snow_particles: GPUParticles3D
var king_storm: float = 0.0 # the White King calls the wind, see Horror
var snow_pm: ParticleProcessMaterial
var ground_drift_particles: GPUParticles3D

# Terrain, Frozen Lakes & Crevasse Definitions
# Each crevasse: { z, half_w, bridge_x, bridge_hw, depth }
var crevasses: Array[Dictionary] = [
	{"z": -440.0,  "half_w": 9.5,  "bridge_x": 14.0,  "bridge_hw": 11.0, "depth": 19.0},
	{"z": -1200.0, "half_w": 11.5, "bridge_x": -18.0, "bridge_hw": 11.5, "depth": 25.0},
	{"z": -1460.0, "half_w": 12.0, "bridge_x": 20.0,  "bridge_hw": 11.0, "depth": 27.0},
	{"z": -1680.0, "half_w": 11.0, "bridge_x": -16.0, "bridge_hw": 11.0, "depth": 23.0},
	{"z": -2090.0, "half_w": 10.5, "bridge_x": 8.0,   "bridge_hw": 11.5, "depth": 21.0},
]

# 2 Scenic Frozen Glacial Lakes nestled in wide icy basins (x is computed along corridor in _ready!)
var frozen_lakes: Array[Dictionary] = [
	{"name": "ทะเลสาบน้ำแข็ง Mirror Lake", "dx": -12.0, "x": 0.0, "z": -910.0, "rx": 70.0, "rz": 108.0, "y": 1.6},
	{"name": "ทะเลสาบแสงเหนือ Aurora Lake", "dx": 14.0, "x": 0.0, "z": -1845.0, "rx": 74.0, "rz": 98.0, "y": 2.6},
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
# Buildings people can walk through (see building.gd)
var hq: Building
var ruins: Array[Building] = []
var caves: Dictionary = {}          # "crystal", "city", "hive" -> Cave
var gate_shut: float = -INF         # nobody passes this line before the gate of Omega is open
var _cave_k: float = 0.0            # how far from daylight the player is
var _cave_look: Array = Cave.LOOK["crystal"]
var buildings: Array[Building] = []
var furniture: Array[Dictionary] = []      # solid things in the stores and small stations: {r, node}
var wall_boxes: Array[AABB] = []          # stores and small stations, for sight lines and bullets
var dropped: Array[Dictionary] = []       # things put down on the way
var _box_doors: Array[Dictionary] = []    # {aabb, open: Callable}
var _homely: float = 0.0                  # 1 = in the lit rooms of the research centre
var _dark: float = 0.0                    # 1 = deep inside a derelict building

var _weather_timer: float = 26.0
var _target_storm: float = 0.0
var _target_aurora: float = 0.65
var _was_in_blizzard: bool = false
var _flags_root: Node3D
var _lamp_strength: float = 1.0
var warm_up_building: Building = null # see Main._warm_up_rest()
var _night_lights: Array = [] # [light, full energy]; dimmed by day
var _warehouse_lights: Array[OmniLight3D] = []
var _last_sky_state: Vector4 = Vector4(-1.0, 0.0, 0.0, 0.0)
var _last_reflection_state: Vector4 = Vector4(-1.0, 0.0, 0.0, 0.0)

# Dynamic Avalanches
var _avalanche_cooldown: float = 22.0
var _active_boulders: Array[Dictionary] = []
var _avalanche_active_timer: float = 0.0
var _avalanche_hit_this_wave: bool = false
var _boulder_mesh: SphereMesh
var _boulder_cloud_process: ParticleProcessMaterial
var _boulder_cloud_quad: QuadMesh

# Active Parachute Flares
var _active_flares: Array[Dictionary] = []

# Shared Materials
var _mat_terrain: ShaderMaterial
var _mat_rock: ShaderMaterial
var _mat_ice: ShaderMaterial
var _mat_snow: StandardMaterial3D
var _mat_module_orange: ShaderMaterial
var _mat_module_white: ShaderMaterial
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
var _ridge_noise: FastNoiseLite
var _hm_bytes: PackedByteArray = PackedByteArray()
var _hm_w: int = 0
var _hm_h: int = 0
var _hm_inv_sx: float = 0.0
var _hm_inv_sz: float = 0.0

func _fade_light(l: OmniLight3D, begin: float, length: float = 25.0) -> void:
	l.distance_fade_enabled = true
	l.distance_fade_begin = begin
	l.distance_fade_length = length

func _load_heightmap() -> void:
	if not _hm_bytes.is_empty():
		return
	if not ResourceLoader.exists("res://assets/terrain/heightmap.res"):
		return
	var img = load("res://assets/terrain/heightmap.res")
	if img is Image and img.get_format() == Image.FORMAT_RG8:
		_hm_w = img.get_width()
		_hm_h = img.get_height()
		_hm_bytes = img.get_data()
		_hm_inv_sx = float(_hm_w) / (TERRAIN_X_HALF * 2.0)
		_hm_inv_sz = float(_hm_h) / (TERRAIN_Z_NORTH - TERRAIN_Z_SOUTH)

func _ready() -> void:
	setup_terrain_functions()
	_create_materials()
	_setup_environment()
	# Only the snow around the departure pad: enough for the title screen. The rest is in a second
	# download (tools/split_pack.py) and follows in build_rest().
	for c in range(3):
		_load_terrain_chunk(c)
	_build_snowfall_particles()

func setup_terrain_functions() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = 1939
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.0085
	_noise.fractal_octaves = 4

	_ridge_noise = FastNoiseLite.new()
	_ridge_noise.seed = 1911
	_ridge_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_ridge_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge_noise.frequency = 0.0052
	_ridge_noise.fractal_octaves = 5
	_ridge_noise.fractal_gain = 0.46

	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = 2026
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail_noise.frequency = 0.038
	_detail_noise.fractal_octaves = 2

	# Position frozen glacial lakes cleanly along the winding expedition corridor
	for lk in frozen_lakes:
		lk["x"] = get_corridor_center_x(float(lk["z"])) + float(lk["dx"])
	bay_centre = Vector2(get_corridor_center_x(BAY_Z) - 135.0, BAY_Z)

func build_rest() -> void:
	_load_heightmap()
	_create_rest_materials()
	await get_tree().process_frame
	_build_station_alpha()
	GameState.request_sleep_skip.connect(_on_sleep_skip)
	NetworkManager.state_synced.connect(_on_coop_state_synced)
	NetworkManager.remote_flare_launched.connect(_on_remote_flare_launched)
	await get_tree().process_frame
	# Everything else is spread over several frames so the browser stays responsive.
	var total_steps := 1.0 + ceilf(TERRAIN_CHUNKS / 4.0) + 6.0
	var done_steps := 1.0
	world_load_progress.emit(done_steps / total_steps, false)

	for c in range(3, TERRAIN_CHUNKS):
		if c % 4 == 0:
			await get_tree().process_frame
			done_steps += 1.0
			world_load_progress.emit(done_steps / total_steps, false)
		_load_terrain_chunk(c)

	await get_tree().process_frame
	_build_station_omega()
	done_steps += 1.0
	world_load_progress.emit(done_steps / total_steps, false)

	await get_tree().process_frame
	_build_abandoned_stations()
	done_steps += 1.0
	world_load_progress.emit(done_steps / total_steps, false)

	await get_tree().process_frame
	_build_ruins()
	for d in [["crystal", "ถ้ำคริสตัลกระซิบ"], ["city", "นครใต้น้ำแข็ง"], ["hive", "รังราชินีใยน้ำแข็ง"]]:
		await get_tree().process_frame
		var c := Cave.new()
		c.setup(self, d[0], d[1])
		caves[d[0]] = c
		buildings.append(c)
	done_steps += 1.0
	world_load_progress.emit(done_steps / total_steps, false)

	await get_tree().process_frame
	SeaIce.build(self)
	_collect_wall_boxes()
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
	_last_sky_state = Vector4(-9, 0, 0, 0) # light everything that has just been added
	is_world_ready = true
	world_load_progress.emit(1.0, true)

func _create_materials() -> void:
	_mat_terrain = Scenery.shader_material("res://assets/shaders/terrain_snow.gdshader", {
		"macro_map": load("res://assets/terrain/macro_map.png"),
		"macro_rect": Vector4(-TERRAIN_X_HALF, TERRAIN_Z_SOUTH, 0.5 / TERRAIN_X_HALF, 1.0 / (TERRAIN_Z_NORTH - TERRAIN_Z_SOUTH)),
		"snow_normal": load("res://assets/pbr/snow_02/nor.jpg"),
		"rock_albedo": load("res://assets/pbr/rock_face_03/diff.jpg"),
		"rock_normal": load("res://assets/pbr/rock_face_03/nor.jpg"),
	})
	var dl = load("res://assets/life/detail_leather.webp")
	var dw = load("res://assets/life/detail_wood.webp")
	_mat_module_orange = Scenery.shader_material("res://assets/shaders/cruiser_metal.gdshader", {"paint_color": Color(0.80, 0.27, 0.08), "frost_amount": 0.45, "detail_leather": dl, "detail_wood": dw})
	_mat_module_white = Scenery.shader_material("res://assets/shaders/cruiser_metal.gdshader", {"paint_color": Color(0.72, 0.74, 0.74), "frost_amount": 0.45, "detail_leather": dl, "detail_wood": dw})
	_mat_snow = StandardMaterial3D.new()
	_mat_snow.albedo_color = Color(0.91, 0.94, 0.98)
	_mat_snow.roughness = 0.8
	_mat_snow.normal_enabled = true
	_mat_snow.normal_texture = load("res://assets/pbr/snow_02/nor.jpg")
	_mat_snow.normal_scale = 0.6
	_mat_snow.uv1_triplanar = true
	_mat_snow.uv1_scale = Vector3(0.4, 0.4, 0.4)

func _create_rest_materials() -> void:
	_mat_rock = Scenery.shader_material("res://assets/shaders/snow_capped.gdshader", {
		"albedo_tex": load("res://assets/models/boulder_01/textures/boulder_01_diff_1k.jpg"),
		"normal_tex": load("res://assets/models/boulder_01/textures/boulder_01_nor_gl_1k.jpg"),
	})
	_mat_ice = Scenery.shader_material("res://assets/shaders/glacier_ice.gdshader")

	var corr_diff = load("res://assets/pbr/corrugated_iron_02/diff.jpg")
	var corr_nor = load("res://assets/pbr/corrugated_iron_02/nor.jpg")
	var metal_nor = load("res://assets/pbr/metal_plate/nor.jpg")

	_mat_station = StandardMaterial3D.new()
	if corr_diff: _mat_station.albedo_texture = corr_diff
	if corr_nor:
		_mat_station.normal_enabled = true
		_mat_station.normal_texture = corr_nor
		_mat_station.normal_scale = 1.15
	_mat_station.albedo_color = Color(0.92, 0.96, 1.0)
	_mat_station.metallic = 0.25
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
	_mat_window_glow.emission_energy_multiplier = 1.25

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

	_prepare_avalanche_assets()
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

	# Reflections come from a small sky map that is refreshed only when the light changes.
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL # one small step per frame
	sky_mat.set_shader_parameter("fx_noise", Scenery.fx_noise())
	sky_mat.set_shader_parameter("aurora_steps", 6 if GameState.is_mobile else (9 if GameState.is_web else 14))

	var is_web := GameState.is_web
	env_res.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_res.ambient_light_sky_contribution = 0.0
	env_res.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env_res.tonemap_white = 4.0
	env_res.ssao_enabled = not is_web
	env_res.ssao_radius = 1.6
	env_res.ssao_intensity = 1.6

	env_res.glow_enabled = not GameState.is_mobile
	env_res.glow_intensity = 0.55
	env_res.glow_bloom = 0.0
	env_res.glow_hdr_threshold = 1.0

	# A little more depth in the picture. Phones skip it: there it would be an extra pass over the whole screen.
	env_res.adjustment_enabled = not GameState.is_mobile
	env_res.adjustment_contrast = 1.09
	env_res.adjustment_saturation = 1.07

	env_res.fog_enabled = true
	env_res.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env_res.fog_sky_affect = 0.0

	env_res.volumetric_fog_enabled = not is_web
	env_res.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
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
	sun_light.shadow_normal_bias = 2.0
	sun_light.shadow_blur = 1.4
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if is_web else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	shadow_reach = 1.0
	add_child(sun_light)

	# Subtle Opposite-Side Aurora Rim Fill Light (no shadows = zero perf cost, turns dark snow hollows rich polar teal-blue!)
	aurora_fill_light = DirectionalLight3D.new()
	aurora_fill_light.rotation_degrees = Vector3(-28.0, 142.0, 0.0)
	aurora_fill_light.light_color = Color(0.24, 0.82, 0.78)
	aurora_fill_light.light_energy = 0.24
	aurora_fill_light.shadow_enabled = false
	aurora_fill_light.light_specular = 0.0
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

func _lake_factor(x: float, z: float) -> Dictionary:
	# Returns { mask, blend, y, name } for our 2 organic-shore Frozen Glacial Lakes
	var best_mask := 0.0
	var best_blend := 0.0
	var best_y := 0.0
	var best_name := ""
	for lk in frozen_lakes:
		var lx := float(lk["x"])
		var lz := float(lk["z"])
		var rx := float(lk["rx"])
		var rz := float(lk["rz"])
		var dx := (x - lx) / rx
		var dz := (z - lz) / rz
		var r2 := dx * dx + dz * dz
		if r2 < 1.85:
			# Subtle natural organic shoreline wiggle
			var shore_wave := sin(z * 0.038 + x * 0.026) * 0.08 + cos(x * 0.044 - z * 0.022) * 0.05
			var d := sqrt(r2) + shore_wave
			var blend := 1.0 - smoothstep(0.76, 1.24, d)
			var mask := 1.0 - smoothstep(0.78, 1.02, d)
			if blend > best_blend:
				best_blend = blend
				best_y = float(lk["y"])
			if mask > best_mask:
				best_mask = mask
				best_name = str(lk["name"])
	return {"mask": best_mask, "blend": best_blend, "y": best_y, "name": best_name}

func bay_blend(x: float, z: float) -> float:
	# 1 on the sea ice, 0 ashore
	var u := absf(x - bay_centre.x) / 105.0
	var v := absf(z - bay_centre.y) / 135.0
	if u > 1.4 or v > 1.4:
		return 0.0
	return 1.0 - smoothstep(0.74, 1.24, pow(pow(u, 2.6) + pow(v, 2.6), 1.0 / 2.6))

func lead_at(x: float, z: float) -> float:
	# Metres of open water from the nearest edge; negative on the ice. Same as lead() in sea_ice.gdshader.
	var u := x - bay_centre.x
	var v := z - bay_centre.y
	if absf(u) > 80.0 or absf(v) > 112.0:
		return -10.0
	var w := (27.0 + 9.0 * sin(v * 0.045 + 1.0) + 5.0 * sin(v * 0.11) + 2.2 * sin(v * 0.31 + u * 0.05)) * maxf(0.0, 1.0 - v * v / 12500.0)
	var crack := 2.6 * smoothstep(-75.0, -20.0, u) * (1.0 - smoothstep(20.0, 72.0, u)) - absf(v + 46.0 - 0.32 * u - 3.0 * sin(u * 0.13))
	return maxf(w - absf(u - 14.0 - 10.0 * sin(v * 0.028)), crack)

func get_terrain_mesh_height(x: float, z: float) -> float:
	# What tools/bake_terrain.gd builds: below the sea ice the ground is out of sight.
	return get_terrain_height_exact(x, z) - 2.2 * smoothstep(0.72, 0.98, bay_blend(x, z))

func is_on_frozen_lake(x: float, z: float) -> bool:
	var lk := _lake_factor(x, z)
	return float(lk["mask"]) > 0.35

func get_biome_name_at(x: float, z: float) -> String:
	var lk := _lake_factor(x, z)
	if float(lk["mask"]) > 0.35:
		return str(lk["name"]) + " (พื้นน้ำแข็งลื่น!)"
	if bay_blend(x, z) > 0.6:
		return "ทะเลน้ำแข็ง (ระวังร่องน้ำ!)"
	if Vector2(x, z).length() < 60.0:
		return "ศูนย์วิจัย Station Alpha"
	if Vector2(x, z - GameState.DESTINATION_Z).length() < 90.0:
		return "ที่ราบสูง Station Omega"
	for cr in crevasses:
		if absf(z - float(cr["z"])) < 42.0:
			return "แนวเหวน้ำแข็งลึก (ระวังรอยแยก!)"
	if z < -1120.0 and z > -1690.0:
		return "เทือกเขาสูงแอนตาร์กติกา (ระวังหิมะถล่ม!)"
	if (z < -300.0 and z > -770.0) or (z < -1700.0 and z > -2140.0):
		return "ที่ราบน้ำแข็งกว้าง (Antarctic Plains)"
	return "ทุ่งหิมะแอนตาร์กติกา"

func get_terrain_height(x: float, z: float) -> float:
	if not _hm_bytes.is_empty():
		var gx := (x + TERRAIN_X_HALF) * _hm_inv_sx - 0.5
		var gz := (z - TERRAIN_Z_SOUTH) * _hm_inv_sz - 0.5
		if gx >= 0.0 and gx < float(_hm_w - 1) and gz >= 0.0 and gz < float(_hm_h - 1):
			var ix := int(gx)
			var iz := int(gz)
			var fx := gx - float(ix)
			var fz := gz - float(iz)
			var i00 := (iz * _hm_w + ix) << 1
			var h00 := float((_hm_bytes[i00] << 8) | _hm_bytes[i00 + 1])
			var h10 := float((_hm_bytes[i00 + 2] << 8) | _hm_bytes[i00 + 3])
			var i01 := i00 + (_hm_w << 1)
			var h01 := float((_hm_bytes[i01] << 8) | _hm_bytes[i01 + 1])
			var h11 := float((_hm_bytes[i01 + 2] << 8) | _hm_bytes[i01 + 3])
			var hq := lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)
			var h := HMAP_MIN + hq * (HMAP_SPAN / 65535.0)
			for m in _mounds:
				if absf(z - m.z) < 20.0 and absf(x - m.x) < 24.0:
					h = maxf(h, _mound_height(m, x, z))
			return h
	return get_terrain_height_exact(x, z)

# A station stands level with the highest corner of its site. On a slope the others would hang in the air, so
# snow is banked up below and around it, with a ramp to the door. Everybody walks and drives on it like on the rest.
const MOUND_HALF := Vector2(5.2, 5.6)
var _mounds: PackedVector4Array = [] # x, height of the floor, z, the side the door is on

func _mound_height(m: Vector4, x: float, z: float) -> float:
	var dx := x - m.x
	var dz := z - m.z
	var out := Vector2(maxf(0.0, absf(dx) - MOUND_HALF.x), maxf(0.0, absf(dz) - MOUND_HALF.y)).length()
	var bank := m.y + 0.06 - out * 0.60
	if out > 0.0:
		bank += _detail_noise.get_noise_2d(x * 9.0, z * 9.0) * 0.30 * minf(1.0, out * 0.5)
	var k := dx * m.w - MOUND_HALF.x # how far out of the door
	if k > -1.0:
		bank = maxf(bank, m.y + 0.19 - maxf(0.0, k - 2.0) * 0.46 - maxf(0.0, absf(dz) - 1.8) * 0.58)
	return bank

func _build_mound(m: Vector4) -> void:
	const STEP := 0.55
	var nx := int(44.0 / STEP)
	var nz := int(36.0 / STEP)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var index := PackedInt32Array()
	var up := PackedFloat32Array() # how far the bank rises above the ground there
	var pts := PackedVector3Array()
	var own := _mounds
	_mounds = [] # the ground as it was
	for iz in range(nz + 1):
		for ix in range(nx + 1):
			var x := m.x + (ix - nx * 0.5) * STEP
			var z := m.z + (iz - nz * 0.5) * STEP
			var ground := get_terrain_height(x, z)
			var top := _mound_height(m, x, z)
			up.append(top - ground)
			pts.append(Vector3(x - m.x, maxf(top, ground - 0.35) - m.y, z - m.z))
	_mounds = own
	index.resize(up.size())
	index.fill(-1)
	var n := 0
	for iz in range(nz):
		for ix in range(nx):
			var i := iz * (nx + 1) + ix
			if maxf(maxf(up[i], up[i + 1]), maxf(up[i + nx + 1], up[i + nx + 2])) < 0.0:
				continue
			for k in [i, i + 1, i + nx + 1, i + 1, i + nx + 2, i + nx + 1]:
				if index[k] < 0:
					index[k] = n
					n += 1
					# Alpha: how much of the shading still comes from the ground below (see terrain_snow.gdshader)
					st.set_color(Color(0, 0, 0, 1.0 - smoothstep(0.0, 0.5, up[k])))
					st.add_vertex(pts[k])
				st.add_index(index[k])
	if n == 0:
		return
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Mound"
	mi.mesh = st.commit()
	mi.material_override = _mat_terrain
	mi.position = Vector3(m.x, m.y, m.z)
	mi.visibility_range_end = 700.0
	add_child(mi)

## A drift that follows the ground it lies on, instead of a level one.
func _add_drift_on_slope(root: Node3D, length: float, height: float, depth: float, pos: Vector3, yaw_deg: float) -> void:
	var src := Scenery.snow_drift(length, height, depth, int(absf(pos.x * 11.0 + pos.z * 5.0 + yaw_deg)))
	var a := src.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var turn := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for p in v:
		var q := root.position + pos + turn * p
		p.y += get_terrain_height(q.x, q.z) - root.position.y - 0.04 - pos.y
		st.set_color(Color(0, 0, 0, 0))
		st.add_vertex(p)
	for i in a[Mesh.ARRAY_INDEX]:
		st.add_index(i)
	st.generate_normals()
	_add_mesh(root, st.commit(), pos, _mat_terrain, yaw_deg) # the same snow as the ground

func get_terrain_height_exact(x: float, z: float) -> float:
	# Station flat pads around Alpha (0, 0) and Omega (0, -2400)
	var dist_alpha := Vector2(x, z).length()
	var dist_omega := Vector2(x, z - GameState.DESTINATION_Z).length()
	var pad_flat := smoothstep(32.0, 75.0, dist_alpha) * smoothstep(38.0, 88.0, dist_omega)

	var cx := get_corridor_center_x(z)
	var dist_from_corridor := absf(x - cx)

	# Smooth Multi-Biome Weights along the 2,400 m continent (az = distance south from Alpha):
	var az := -z
	# 1. Wide Flat Ice Plains (z in -300..-760 and -1700..-2120)
	var plains_north := smoothstep(240.0, 370.0, az) * (1.0 - smoothstep(680.0, 820.0, az))
	var plains_south := smoothstep(1660.0, 1760.0, az) * (1.0 - smoothstep(2040.0, 2170.0, az))
	var plains_w := clampf(plains_north + plains_south, 0.0, 1.0)
	# 2. Towering Alpine Mountain Pass (peaks dramatically around z = -1400)
	var mtn_w := exp(-pow((z + 1400.0) / 340.0, 2.0))

	# Rolling polar ice dunes (very gentle on wide plains, bolder in foothills & mountain pass!)
	var roll_amp := lerpf(13.0, 3.6, plains_w)
	var base_rolls := (_noise.get_noise_2d(x * 0.7, z * 0.7) * 0.5 + 0.5) * roll_amp
	var detail_snow := _detail_noise.get_noise_2d(x, z) * lerpf(1.45, 0.55, plains_w)

	# Dramatic mid-continent mountain pass ascent (peaks around z = -1400)
	var pass_elevation := mtn_w * 32.0

	# Flanking Antarctic Mountain Walls: push far back on open Plains, tower sharply in Mountain Pass!
	var corridor_half_w := lerpf(44.0, 108.0, plains_w)
	corridor_half_w = lerpf(corridor_half_w, 34.0, mtn_w * 0.85)
	var wall_t := clampf((dist_from_corridor - corridor_half_w) / 132.0, 0.0, 1.9)
	var ridge := _ridge_noise.get_noise_2d(x, z) * 0.5 + 0.5
	var mtn_scale := lerpf(0.80, 1.45, mtn_w) * lerpf(1.0, 0.52, plains_w)
	var rise := pow(wall_t, 1.7)
	rise = rise / (1.0 + 0.42 * rise) # steep at first, levelling out into a ridge line instead of a wall
	var mountains := rise * (12.0 + 92.0 * ridge) * mtn_scale

	# Close off both ends of the valley, beyond where anyone can drive.
	var end_t := clampf(maxf(z - 75.0, GameState.DESTINATION_Z - 85.0 - z) / 130.0, 0.0, 1.4)
	mountains = maxf(mountains, pow(end_t, 1.7) * (10.0 + 62.0 * ridge))

	var h := (base_rolls + detail_snow + pass_elevation + mountains) * pad_flat

	# Smoothly flatten into scenic Frozen Glacial Lake basins!
	var lk := _lake_factor(x, z)
	if float(lk["blend"]) > 0.001:
		h = lerpf(h, float(lk["y"]), float(lk["blend"]))

	var bay := bay_blend(x, z)
	if bay > 0.001:
		h = lerpf(h, BAY_Y, bay)
		if bay > 0.3:
			h = maxf(h, BAY_Y)

	# Carve deep glacial crevasses!
	var cr := _crevasse_factor(x, z)
	h -= float(cr["cut"])
	return h

func is_in_crevasse(x: float, z: float) -> bool:
	if lead_at(x, z) > 0.0:
		return true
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

func get_terrain_masks(x: float, z: float) -> Color:
	# r = crevasse ice, g = packed trail, b = lake ice (read by terrain_snow.gdshader)
	var lake := float(_lake_factor(x, z)["mask"])
	var trail := (1.0 - smoothstep(4.0, 13.0, absf(x - get_corridor_center_x(z)))) * (1.0 - lake)
	return Color(float(_crevasse_factor(x, z)["ice"]), trail, lake, 1.0)

func _load_terrain_chunk(c: int) -> void:
	# Meshes and the lighting map are baked from get_terrain_height() by tools/bake_terrain.gd.
	# Run that tool again after changing any terrain function.
	var mi := MeshInstance3D.new()
	mi.name = "TerrainChunk_%d" % c
	mi.mesh = load("res://assets/terrain/chunk_%02d.res" % c)
	mi.material_override = _mat_terrain
	if GameState.is_web:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # relief is already in the lighting map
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
	# The default is 64 sides and 4 rings: 768 triangles for every thin pole.
	cm.radial_segments = 8 if r < 0.09 else (16 if r < 0.5 else 32)
	cm.rings = 0
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, yaw_deg: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees.y = yaw_deg
	parent.add_child(mi)
	return mi

func _add_roof_snow(parent: Node3D, size: Vector2, pos: Vector3, thickness: float = 0.42) -> void:
	_add_mesh(parent, Scenery.snow_blanket(size, thickness, int(absf(pos.x * 7.0 + pos.z * 13.0 + size.x))), pos, _mat_snow)

func _add_drift(parent: Node3D, length: float, height: float, depth: float, pos: Vector3, yaw_deg: float) -> void:
	_add_mesh(parent, Scenery.snow_drift(length, height, depth, int(absf(pos.x * 11.0 + pos.z * 5.0 + yaw_deg))), pos, _mat_snow, yaw_deg)

func _add_multimesh(mesh: Mesh, mat: Material, transforms: Array[Transform3D], mm_name: String) -> void:
	# One draw call per ~240 m stretch of the route, so whatever is behind the camera is skipped.
	var groups: Dictionary = {}
	for xf in transforms:
		var g := int(-xf.origin.z / 240.0)
		if not groups.has(g):
			groups[g] = []
		groups[g].append(xf)
	for g in groups:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = groups[g].size()
		for i in range(mm.instance_count):
			mm.set_instance_transform(i, groups[g][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d" % [mm_name, g]
		mmi.multimesh = mm
		mmi.material_override = mat
		add_child(mmi)

func _collect_props(node: Node, out: Array[MeshInstance3D]) -> void:
	# Meshes that belong to imported models (crates, lamps, tools...).
	for c in node.get_children():
		if c.has_meta("prop"):
			out.append(c)
		else:
			_collect_props(c, out)

func _build_habitat_module(root: Node3D, center: Vector3, size: Vector3, mat: Material) -> void:
	# Raised living module: panelled walls, lit windows, stilts with bracing, snow on the roof.
	_add_box(root, size, center, mat)
	_add_box(root, Vector3(size.x + 0.3, 0.30, size.z + 0.3), center + Vector3(0, size.y * 0.5, 0), _mat_dark_steel)
	_add_box(root, Vector3(size.x + 0.2, 0.35, size.z + 0.2), center - Vector3(0, size.y * 0.5, 0), _mat_dark_steel)
	_add_roof_snow(root, Vector2(size.x, size.z), center + Vector3(0, size.y * 0.5 + 0.15, 0))
	var n := int(size.x / 2.6)
	for i in range(n):
		var wx := center.x - size.x * 0.5 + (i + 0.5) * size.x / n
		for zs in [-1.0, 1.0]:
			var wz: float = center.z + zs * (size.z * 0.5)
			_add_box(root, Vector3(1.25, 0.95, 0.14), Vector3(wx, center.y + 0.35, wz), _mat_dark_steel)
			_add_box(root, Vector3(1.02, 0.72, 0.20), Vector3(wx, center.y + 0.35, wz), _mat_window_glow)
	var leg := center.y - size.y * 0.5
	var bays := maxi(1, int(size.x / 5.0))
	for zs in [-0.42, 0.42]:
		for i in range(bays + 1):
			var lx := center.x + (float(i) / bays - 0.5) * size.x * 0.88
			_add_cyl(root, 0.17, leg + 0.6, Vector3(lx, leg * 0.5 - 0.3, center.z + zs * size.z), _mat_dark_steel)
			_add_cyl(root, 0.55, 0.12, Vector3(lx, 0.08, center.z + zs * size.z), _mat_dark_steel)

func _build_stairs(root: Node3D, top: Vector3, dir: Vector3, width: float) -> void:
	# Open steel steps with handrails from `top` down to the snow, heading along `dir`.
	var steps := int(top.y / 0.24)
	var side := dir.cross(Vector3.UP)
	var yaw := rad_to_deg(atan2(dir.x, dir.z))
	for i in range(steps):
		_add_box(root, Vector3(width, 0.05, 0.30), top + dir * (i + 0.5) * 0.30 - Vector3(0, (i + 1) * 0.24, 0), _mat_dark_steel, Vector3(0, yaw, 0))
	var run := dir * steps * 0.30 - Vector3(0, steps * 0.24, 0)
	var pitch := rad_to_deg(atan2(0.24, 0.30))
	for ss in [-0.5, 0.5]:
		for hy in [0.0, 0.95]:
			_add_box(root, Vector3(0.06, 0.06, run.length()), top + run * 0.5 + side * ss * width + Vector3(0, hy, 0), _mat_module_orange if hy > 0.5 else _mat_dark_steel, Vector3(pitch, yaw, 0))
		for i in range(0, steps + 1, 4):
			_add_box(root, Vector3(0.05, 0.95, 0.05), top + run * (float(i) / steps) + side * ss * width + Vector3(0, 0.47, 0), _mat_dark_steel)

func _build_station_alpha() -> void:
	var root := Node3D.new()
	root.name = "StationAlpha"
	var base_y := get_terrain_height(0.0, 0.0)
	root.position = Vector3(0.0, base_y, 0.0)
	add_child(root)

	# The two-storey research centre, left of the departure pad (see Bases.build_hq)
	hq = Bases.build_hq(self, Vector3(-22.0, base_y, 0.0))
	buildings.append(hq)

	# Radar dome and satellite dish on its roof
	var dome := SphereMesh.new()
	dome.radius = 1.9
	dome.height = 3.8
	dome.radial_segments = 24
	dome.rings = 12
	_add_mesh(root, dome, Vector3(-28.0, 9.0, -7.0), _mat_module_white)
	_add_cyl(root, 1.3, 0.9, Vector3(-28.0, 7.6, -7.0), _mat_dark_steel)
	_add_cyl(root, 0.09, 1.8, Vector3(-17.5, 8.2, 8.0), _mat_dark_steel)
	var dish := _add_mesh(root, Scenery.dish(1.3), Vector3(-17.5, 9.3, 8.0), _mat_module_white)
	dish.rotation_degrees = Vector3(-32, 40, 0)
	_add_sign3d(root, "ศูนย์วิจัย ALPHA", Vector3(-11.68, 4.22, 0.0), Vector3(0, 90, 0), Color(1.0, 0.92, 0.6), 0.013)

	# Fuel tanks in cradles, radio mast, fuel drums and a stack of cargo
	for fz in [14.0, 17.4]:
		var tank := CapsuleMesh.new()
		tank.radius = 1.35
		tank.height = 8.0
		var t := _add_mesh(root, tank, Vector3(-17.0, 2.0, fz), _mat_module_white)
		t.rotation_degrees = Vector3(0, 0, 90)
		for cx in [-2.4, 2.4]:
			_add_box(root, Vector3(0.35, 1.7, 2.3), Vector3(-17.0 + cx, 0.75, fz), _mat_dark_steel)
			_add_cyl(root, 1.40, 0.16, Vector3(-17.0 + cx, 2.0, fz), _mat_module_orange, Vector3(0, 0, 90))
	_add_mesh(root, Scenery.lattice_mast(26.0, 1.5, 0.35), Vector3(-27.0, -0.2, 14.0), _mat_module_orange)
	_add_cyl(root, 0.30, 0.45, Vector3(-27.0, 26.0, 14.0), _mat_beacon_orange)
	for b in [Vector3(-11.6, 0, 13.2), Vector3(-10.8, 0, 13.9), Vector3(-11.7, 0, 14.3), Vector3(-10.7, 0, 12.9)]:
		_spawn_prop(root, "barrel_03", b, Vector3(0, b.z * 90.0, 0), Vector3(1.25, 1.25, 1.25))
	for c in [[Vector3(-13.0, 0.7, -14.5), 8.0], [Vector3(-14.6, 0.7, -14.9), -6.0], [Vector3(-13.7, 2.1, -14.6), 22.0]]:
		_add_box(root, Vector3(1.4, 1.4, 1.4), c[0], _mat_crate, Vector3(0, c[1], 0))
	_add_roof_snow(root, Vector2(1.4, 1.4), Vector3(-13.7, 2.8, -14.6), 0.22)

	# Wind-packed drifts and a flag line beside the pad
	_add_drift(root, 13.0, 1.5, 4.0, Vector3(-17.0, 0.0, 19.2), 0.0)
	_add_drift(root, 12.0, 1.5, 3.0, Vector3(-25.0, 0.0, -12.2), 180.0)
	for i in range(5):
		_add_cyl(root, 0.035, 2.4, Vector3(-7.6, 1.2, -16.0 - i * 5.0), _mat_dark_steel)
		_add_box(root, Vector3(0.02, 0.34, 0.55), Vector3(-7.6, 2.2, -15.7 - i * 5.0), _mat_flag_red)

	# === WALKABLE SUPPLY WAREHOUSE (โรงเก็บเสบียง — Right of Snow Cruiser!) ===
	_build_supply_warehouse(root, base_y)

	# Warm station courtyard floodlights
	for lx in [-10.2, 9.5]:
		if lx > 0.0:
			_add_cyl(root, 0.09, 7.5, Vector3(lx, 3.7, -11.5), _mat_dark_steel)
		else: # an arm from the corner of the research centre, so nothing stands in front of the cruiser
			_add_cyl(root, 0.06, 2.3, Vector3(lx - 1.0, 7.45, -11.5), _mat_dark_steel, Vector3(0, 0, 90))
		_add_box(root, Vector3(0.9, 0.22, 0.5), Vector3(lx - signf(lx) * 0.3, 7.5, -11.5), _mat_dark_steel)
		_add_box(root, Vector3(0.75, 0.06, 0.38), Vector3(lx - signf(lx) * 0.3, 7.37, -11.5), _mat_window_glow)
		var l := OmniLight3D.new()
		l.position = Vector3(lx, 7.6, -11.5)
		l.light_color = Color(1.0, 0.86, 0.66)
		l.light_energy = 2.0
		l.omni_range = 34.0
		_fade_light(l, 95.0, 30.0)
		root.add_child(l)
		_night_lights.append([l, 2.0])

	var wh := root.get_node("SupplyWarehouse")
	Scenery.merge_below(root, [wh], "Station")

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

func _scatter_alpine_rocks_async() -> void:
	# Snow-capped boulders in loose groups along the foot of the slopes.
	var rng := RandomNumberGenerator.new()
	rng.seed = 193901
	var xforms: Array[Transform3D] = []
	var z := -45.0
	while z > GameState.DESTINATION_Z + 45.0:
		for side: float in [-1.0, 1.0]:
			var gx: float = get_corridor_center_x(z) + side * rng.randf_range(30.0, 105.0)
			var gz := z + rng.randf_range(-18.0, 18.0)
			var big := rng.randf_range(2.4, 6.4)
			for k in range(rng.randi_range(2, 5)):
				var s := big if k == 0 else big * rng.randf_range(0.18, 0.5)
				var a := rng.randf() * TAU
				var r := 0.0 if k == 0 else big * rng.randf_range(0.9, 1.7)
				var p := Vector2(gx + cos(a) * r, gz + sin(a) * r)
				if is_in_crevasse(p.x, p.y) or is_on_frozen_lake(p.x, p.y) or bay_blend(p.x, p.y) > 0.35 or _is_near_station(p, 18.0):
					continue
				var b := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2)))
				b = b.scaled(Vector3(s, s * rng.randf_range(0.7, 1.35), s))
				xforms.append(Transform3D(b, Vector3(p.x, get_terrain_height(p.x, p.y) - 0.12 * s, p.y)))
		z -= 48.0
	await get_tree().process_frame
	_add_multimesh(load("res://assets/terrain/rock.res"), _mat_rock, xforms, "Rocks")

func _is_near_station(p: Vector2, radius: float) -> bool:
	for id in Missions.SITES:
		var s: Array = Missions.SITES[id]
		if id != "ice" and p.distance_to(Vector2(get_corridor_center_x(s[0]) + float(s[1]), s[0])) < radius:
			return true
	for st in abandoned_stations:
		var c: Vector3 = st["center"]
		if p.distance_to(Vector2(c.x, c.z)) < radius:
			return true
	for b in ruins:
		if b.reach.grow(radius - 4.0).has_point(p - Vector2(b.position.x, b.position.z)):
			return true
	for id in caves:
		if p.distance_to(Vector2(caves[id].position.x + caves[id].side * 5.0, caves[id].position.z)) < radius + 3.0:
			return true
	if absf(p.y - Depths.GATE) < 9.0:
		return true
	return false

func _build_glacial_ice_formations() -> void:
	# Broken seracs where ice really builds up: crevasse rims, lake shores and a few icefalls.
	var rng := RandomNumberGenerator.new()
	rng.seed = 90913
	var spots: Array[Vector3] = [] # x, z, size
	for cr in crevasses:
		var bridge := float(cr["bridge_x"])
		for side in [-1.0, 1.0]:
			var x := -110.0
			while x < 110.0:
				x += rng.randf_range(5.0, 15.0)
				if absf(x - bridge) < float(cr["bridge_hw"]) + 6.0:
					continue
				var rim := float(cr["z"]) - sin(x * 0.075 + float(cr["z"]) * 0.1) * 5.2
				spots.append(Vector3(x, rim + side * (float(cr["half_w"]) * 1.25 + rng.randf_range(0.0, 4.0)), rng.randf_range(1.2, 4.6)))
	for lk in frozen_lakes:
		for k in range(26):
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.98, 1.16)
			spots.append(Vector3(float(lk["x"]) + cos(a) * float(lk["rx"]) * r, float(lk["z"]) + sin(a) * float(lk["rz"]) * r, rng.randf_range(1.5, 6.5)))
	for q in [[-62, -70, 7.5], [-70, -58, 9.0], [-55, 66, 6.0], [-84, 20, 10.0], [-78, 34, 6.5], [58, 96, 3.2], [46, 104, 4.6], [-30, -104, 6.0]]: # icebergs held fast in the bay
		spots.append(Vector3(bay_centre.x + q[0], bay_centre.y + q[1], q[2]))
	for z: float in [-180.0, -330.0, -745.0, -1130.0, -1290.0, -1390.0, -1620.0, -1740.0, -2160.0, -2290.0]:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		for k in range(9):
			spots.append(Vector3(get_corridor_center_x(z) + side * rng.randf_range(38.0, 80.0), z + rng.randf_range(-16.0, 16.0), rng.randf_range(1.6, 7.5)))

	var by_variant: Array = [[], [], []]
	for i in range(spots.size()):
		var q := spots[i]
		# Keep the driving line clear.
		if absf(q.x - get_corridor_center_x(q.y)) < 20.0 or is_in_crevasse(q.x, q.y) or _is_near_station(Vector2(q.x, q.y), 16.0):
			continue
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(q.z * rng.randf_range(0.9, 1.5), q.z, q.z * rng.randf_range(0.9, 1.5)))
		by_variant[i % 3].append(Transform3D(b, Vector3(q.x, get_terrain_height(q.x, q.y) - 0.10 * q.z, q.y)))
	for v in range(3):
		var list: Array[Transform3D] = []
		list.assign(by_variant[v])
		_add_multimesh(Scenery.ice_cluster(31 + v * 7), _mat_ice, list, "Ice%d" % v)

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
	_add_box(wh, Vector3(14.8, 0.40, 16.8), Vector3(0.0, 4.95, 0.0), _mat_module_orange)
	_add_roof_snow(wh, Vector2(14.6, 16.6), Vector3(0.0, 5.32, 0.0), 0.6)
	_add_drift(wh, 15.0, 2.2, 5.0, Vector3(0.0, 0.0, 8.05), 0.0)
	_add_drift(wh, 14.0, 1.7, 4.0, Vector3(0.0, 0.0, -8.05), 180.0)
	_add_drift(wh, 5.6, 0.9, 2.2, Vector3(-7.05, 0.0, 5.2), -90.0)
	_add_drift(wh, 5.6, 0.8, 2.0, Vector3(-7.05, 0.0, -5.2), -90.0)
	for cz in [-7.95, 7.95]:
		for cx in [-6.95, 6.95]:
			_add_box(wh, Vector3(0.40, 5.0, 0.40), Vector3(cx, 2.5, cz), _mat_module_orange)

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
	porch_light.light_energy = 1.8
	porch_light.omni_range = 16.0
	_fade_light(porch_light, 70.0, 20.0)
	wh.add_child(porch_light)

	warehouse_door_pivot = Node3D.new()
	warehouse_door_pivot.position = Vector3(-6.9, 0.25, -1.45)
	wh.add_child(warehouse_door_pivot)
	_add_box(warehouse_door_pivot, Vector3(0.18, 3.05, 2.9), Vector3(0.0, 1.52, 1.45), _mat_module_orange)
	_add_box(warehouse_door_pivot, Vector3(0.24, 0.8, 0.9), Vector3(0.0, 2.0, 1.45), _mat_window_glow)
	_add_box(warehouse_door_pivot, Vector3(0.32, 0.14, 0.32), Vector3(-0.04, 1.35, 2.65), _mat_dark_steel)

	# Real Poly Haven Hanging Industrial Lamps + Warm Interior Lights!
	_warehouse_lights.clear()
	for lz in [-4.0, 0.0, 4.0]:
		_spawn_prop(wh, "hanging_industrial_lamp", Vector3(0.5, 4.95, lz), Vector3.ZERO, Vector3(1.1, 1.1, 1.1))
		var il := OmniLight3D.new()
		il.position = Vector3(0.5, 4.1, lz)
		il.light_color = Color(1.0, 0.88, 0.68)
		il.light_energy = 3.2
		il.omni_range = 15.0
		_fade_light(il, 30.0, 12.0)
		wh.add_child(il)
		_warehouse_lights.append(il)

	# === 6 REAL PHOTOREALISTIC POLY HAVEN SUPPLY STATIONS INSIDE WAREHOUSE ===
	warehouse_interactables.clear()

	# 1. Real Steel Fuel Drums & Jerrycans
	for fx in [2.3, 3.6, 4.9]:
		_spawn_prop(wh, "barrel_03", Vector3(fx, 0.26, -5.6), Vector3(0, fx * 40.0, 0), Vector3(1.25, 1.25, 1.25))
	_spawn_prop(wh, "metal_jerrycan", Vector3(3.0, 0.26, -4.5), Vector3(0, 25, 0), Vector3(1.35, 1.35, 1.35))
	_add_sign3d(wh, "ถังน้ำมันดีเซล (+40L)", Vector3(3.6, 2.15, -5.6), Vector3(0, 0, 0))
	warehouse_interactables.append({
		"id": "wh_fuel",
		"pos": warehouse_center + Vector3(3.5, 1.2, -4.5),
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
			_spawn_prop(wh, "ammo_box", Vector3(5.35, sy + 0.04, fz), Vector3(0, -90, 0), Vector3(2.8, 2.8, 2.8))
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
	_spawn_prop(wh, "metal_tool_chest", Vector3(5.1, 1.22, 4.1), Vector3(0, -90, 0), Vector3(1.3, 1.3, 1.3))
	_spawn_prop(wh, "metal_tool_chest", Vector3(5.1, 1.22, 5.4), Vector3(0, -75, 0), Vector3(1.2, 1.2, 1.2))
	_add_sign3d(wh, "กล่องอะไหล่ซ่อมรถ (+3)", Vector3(4.8, 2.45, 4.6), Vector3(0, -90, 0))
	warehouse_interactables.append({
		"id": "wh_parts",
		"pos": warehouse_center + Vector3(4.0, 1.2, 4.6),
		"prompt": "[E] หยิบกล่องอะไหล่ซ่อมรถ (+3 ชุด)",
		"sub": "ใช้ซ่อมเครื่องยนต์ ตัวถัง และยางรถระหว่างทาง",
		"type": "parts", "label": "กล่องอะไหล่ซ่อมรถ (3 ชุด)", "amount": 3.0
	})

	# 4. Giant Sculpted Pneumatic Spare Tire Stand
	_add_mesh(wh, CruiserBody.wheel_mesh(cruiser), Vector3(-1.5, 1.20, 6.2), null, 90.0)
	_add_sign3d(wh, "ยางอะไหล่ยักษ์ (+1)", Vector3(-1.5, 2.75, 6.0), Vector3(0, 180, 0))
	warehouse_interactables.append({
		"id": "wh_tire",
		"pos": warehouse_center + Vector3(-1.5, 1.2, 5.2),
		"prompt": "[E] แบกยางอะไหล่ยักษ์ (+1 เส้น)",
		"sub": "นำไปเก็บไว้ช่องยางอะไหล่ท้ายรถ Snow Cruiser",
		"type": "tire", "label": "ยางอะไหล่ยักษ์ (1 เส้น)", "amount": 1.0
	})

	# Rounds for the gun on the roof of the truck
	for i in range(2):
		var cx := 0.75 + i * 1.75
		for k in range(3):
			_add_box(wh, Vector3(1.15 - k * 0.12, 0.42, 0.62), Vector3(cx + (k % 2) * 0.05, 0.47 + k * 0.43, 6.95), _mat_station if i == 0 else _mat_dark_steel, Vector3(0, k * 4.0 - 3.0, 0))
			_add_box(wh, Vector3(1.17 - k * 0.12, 0.07, 0.10), Vector3(cx + (k % 2) * 0.05, 0.47 + k * 0.43, 6.62), _mat_module_orange, Vector3(0, k * 4.0 - 3.0, 0))
		var id: String = ["mg", "shell"][i]
		var r: Dictionary = Weapons.ROUNDS[id]
		_add_sign3d(wh, "%s (+%d)" % [r["name"], r["box"]], Vector3(cx, 2.15 + i * 0.35, 6.6), Vector3(0, 180, 0), Color(1.0, 0.82, 0.5), 0.0065)
		warehouse_interactables.append({
			"id": "wh_" + id, "pos": warehouse_center + Vector3(cx, 1.2, 6.0),
			"prompt": "[E] หยิบลัง%s (+%d นัด)" % [r["name"], r["box"]],
			"sub": "สำหรับปืนบนหลังคารถ วางที่ห้องเก็บเสบียงในรถ",
			"type": "cannon:" + id, "label": "ลัง" + str(r["name"]), "amount": float(r["box"])
		})

	# 5. Real Poly Haven Medical Box Station
	_add_box(wh, Vector3(2.2, 0.95, 1.0), Vector3(-1.8, 0.74, -6.8), mat_wood)
	_spawn_prop(wh, "medical_box", Vector3(-1.8, 1.22, -6.7), Vector3(0, 0, 0), Vector3(1.6, 1.6, 1.6))
	_add_sign3d(wh, "ตู้ปฐมพยาบาล (+1)", Vector3(-1.8, 2.35, -6.2), Vector3(0, 0, 0))
	warehouse_interactables.append({
		"id": "wh_med",
		"pos": warehouse_center + Vector3(-1.8, 1.2, -5.6),
		"prompt": "[E] หยิบชุดปฐมพยาบาล (+1 กล่อง)",
		"sub": "ช่วยฟื้นฟูสุขภาพเมื่อบาดเจ็บหรือหนาวจัด",
		"type": "medkit", "label": "ชุดปฐมพยาบาล (1 กล่อง)", "amount": 1.0
	})

	# 6. Quick-Load Expedition Manifest Table (Real Poly Haven Dining Table!)
	_spawn_prop(wh, "dining_table", Vector3(-2.4, 0.26, 2.8), Vector3(0, 90, 0), Vector3(0.85, 1.0, 0.85))
	_add_box(wh, Vector3(0.65, 0.06, 0.85), Vector3(-2.4, 1.08, 2.8), _mat_window_glow)
	_add_sign3d(wh, "โต๊ะจัดเสบียงด่วน (ครบชุด)", Vector3(-2.4, 1.85, 2.8), Vector3(0, -90, 0), Color(0.45, 1.0, 0.72))
	warehouse_interactables.append({
		"id": "wh_quickload",
		"pos": warehouse_center + Vector3(-2.4, 1.2, 2.8),
		"prompt": "[E] ขนเสบียงชุดมาตรฐานขึ้นรถทันที (ด่วน)",
		"sub": "เติมน้ำมัน 260L, อาหาร 14, อะไหล่ 10, ยางอะไหล่ 2 เส้นขึ้นรถทันที",
		"type": "quickload", "label": "ชุดเสบียงมาตรฐาน", "amount": 1.0
	})
	_furniture_solids(wh, wh.global_position, Vector2(6.4, 7.6), -1.0)
	_merge_warehouse(wh)

func _merge_warehouse(wh: Node3D) -> void:
	var props: Array[MeshInstance3D] = []
	_collect_props(wh, props)
	Scenery.merge(wh, props, "Props", 42.0, false)
	Scenery.merge_below(wh, [warehouse_door_pivot, wh.get_node("Props")], "Shell")

func get_warehouse_door_pos() -> Vector3:
	return warehouse_center + Vector3(-6.9, 1.4, 0.0)

func toggle_warehouse_door() -> void:
	GameState.warehouse_door_open = not GameState.warehouse_door_open
	AudioManager.play_sfx("click")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("door:warehouse")
		NetworkManager.send_action("toggle_door", {"door_id": "warehouse"})
	GameState.notify("ประตูโรงเก็บเสบียง: " + ("เปิด" if GameState.warehouse_door_open else "ปิด"), "info")

func toggle_abandoned_station_door(st: Dictionary) -> void:
	st["door_open"] = not bool(st["door_open"])
	AudioManager.play_sfx("click")
	if NetworkManager.is_multiplayer:
		var did := "ab_" + str(st["id"])
		NetworkManager.mark_local_override("door:" + did)
		NetworkManager.send_action("toggle_door", {"door_id": did})
	GameState.notify("%s: %sประตูแล้ว" % [st["name"], "เปิด" if st["door_open"] else "ปิด"], "info")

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
	for b in buildings:
		if b.near(pos):
			var y := b.floor_at(pos)
			if not is_nan(y):
				return y if b.covers(pos) else maxf(y, get_terrain_height(pos.x, pos.z))
	return get_terrain_height(pos.x, pos.z)

# ------------------------------------------------------------------ buildings with rooms
func _build_ruins() -> void:
	# Stock: [type, label, amount]. The first eight lie upstairs or by the generator, the rest deeper in the cellar.
	var defs := [
		{"id": "ruin_a", "z": -680.0, "dx": 54.0, "name": "ศูนย์วิจัยร้าง K-7", "seed": 7, "stock": [
			["ammo:9mm", "กระสุน 9 มม.", 24.0], ["medkit", "ชุดปฐมพยาบาล", 1.0], ["food", "ลังอาหารแห้ง", 4.0], ["medkit", "ชุดปฐมพยาบาล", 1.0], ["fuel", "ถังน้ำมันดีเซล", 45.0], ["fuel", "ถังน้ำมันดีเซล", 45.0], ["parts", "กล่องอะไหล่", 3.0],
			["food", "ลังอาหารแห้ง", 5.0], ["food", "ลังอาหารแห้ง", 4.0], ["flare", "กล่องพลุ", 2.0], ["weapon:hmg", "ปืนกลเบา 7.62", 1.0], ["ammo:12g", "ลูกซอง 12 เกจ", 18.0], ["ammo:762", "กระสุน 7.62", 100.0], ["medkit", "ชุดยาทดลอง", 1.0]]},
		{"id": "ruin_b", "z": -1960.0, "dx": 54.0, "name": "ศูนย์วิจัยร้าง ZERO", "seed": 23, "stock": [
			["ammo:556", "กระสุน 5.56", 60.0], ["medkit", "ชุดปฐมพยาบาล", 2.0], ["food", "ลังอาหารแห้ง", 5.0], ["medkit", "ชุดปฐมพยาบาล", 1.0], ["fuel", "ถังน้ำมันดีเซล", 50.0], ["fuel", "ถังน้ำมันดีเซล", 50.0], ["parts", "กล่องอะไหล่", 4.0],
			["food", "ลังอาหารแห้ง", 5.0], ["food", "ลังอาหารแห้ง", 5.0], ["flare", "กล่องพลุ", 2.0], ["weapon:fifty", "ไรเฟิลหนัก .50", 1.0], ["ammo:50", "กระสุน .50", 15.0], ["ammo:40mm", "ลูกระเบิด 40 มม.", 6.0], ["parts", "กล่องอะไหล่", 3.0]]},
	]
	for d in defs:
		var z: float = d["z"]
		var x := get_corridor_center_x(z) + float(d["dx"])
		var side := -signf(float(d["dx"]))
		var top := -INF
		for ix in range(-9, 10, 3):
			for iz in range(-10, 11, 4):
				top = maxf(top, get_terrain_height(x + ix, z + iz))
		var foot := get_terrain_height(x + side * 20.0, z)
		var b := Bases.build_ruin(self, Vector3(x, top, z), d["id"], d["name"], side, d["stock"], d["seed"], foot - top)
		# A red beacon that can be seen from the trail
		var mast := Vector3(-side * 6.5, 6.9, -7.5)
		_add_mesh(b.shell, Scenery.lattice_mast(12.0, 0.9, 0.25), mast, _mat_module_orange)
		_add_cyl(b.shell, 0.45, 0.65, mast + Vector3(0, 12.2, 0), _mat_beacon_orange)
		var bl := OmniLight3D.new()
		bl.position = mast + Vector3(0, 12.4, 0)
		bl.light_color = Color(1.0, 0.18, 0.08)
		bl.light_energy = 10.0
		bl.omni_range = 55.0
		_fade_light(bl, 160.0, 40.0)
		b.add_child(bl)
		_night_lights.append([bl, 10.0])
		ruins.append(b)
		buildings.append(b)

func _collect_wall_boxes() -> void:
	wall_boxes.clear()
	_box_doors.clear()
	var add := func(c: Vector3, hw: float, hd: float, h: float, side: float, gap: float, is_open: Callable):
		wall_boxes.append(AABB(c + Vector3(-hw, 0, -hd), Vector3(0.3, h, hd * 2.0)) if side > 0.0 else AABB(c + Vector3(hw - 0.3, 0, -hd), Vector3(0.3, h, hd * 2.0)))
		wall_boxes.append(AABB(c + Vector3(-hw, 0, -hd), Vector3(hw * 2.0, h, 0.3)))
		wall_boxes.append(AABB(c + Vector3(-hw, 0, hd - 0.3), Vector3(hw * 2.0, h, 0.3)))
		wall_boxes.append(AABB(c + Vector3(-hw, h, -hd), Vector3(hw * 2.0, 0.3, hd * 2.0)))
		var fx := side * hw - 0.15
		wall_boxes.append(AABB(c + Vector3(fx, 0, -hd), Vector3(0.3, h, hd - gap)))
		wall_boxes.append(AABB(c + Vector3(fx, 0, gap), Vector3(0.3, h, hd - gap)))
		wall_boxes.append(AABB(c + Vector3(fx, 2.9, -gap), Vector3(0.3, h - 2.9, gap * 2.0)))
		_box_doors.append({"aabb": AABB(c + Vector3(fx, 0, -gap), Vector3(0.3, 2.9, gap * 2.0)), "open": is_open})
	add.call(warehouse_center, warehouse_half.x, warehouse_half.y, 5.0, -1.0, 1.4, func(): return GameState.warehouse_door_open)
	for st in abandoned_stations:
		add.call(st["center"], st["half_w"], st["half_d"], 4.3, st["door_side"], 1.3, func(): return st["door_open"])

func drop_item(type: String, label: String, amount: float, at: Vector3) -> void:
	var n := Bases.loot_model(type)
	add_child(n)
	n.global_position = at
	dropped.append({"type": type, "label": label, "amount": amount, "pos": at, "node": n})

func building_at(p: Vector3, margin: float = 0.0) -> Building:
	for b in buildings:
		if b.near(p, margin):
			return b
	return null

func cave_at(p: Vector3) -> Cave:
	for id in caves:
		if caves[id].covers(p):
			return caves[id]
	return null

func is_sheltered(p: Vector3) -> bool:
	# Inside or right next to any building: animals stay out.
	if absf(p.x - warehouse_center.x) < warehouse_half.x + 1.0 and absf(p.z - warehouse_center.z) < warehouse_half.y + 1.0:
		return true
	for st in abandoned_stations:
		var c: Vector3 = st["center"]
		if absf(p.x - c.x) < 6.2 and absf(p.z - c.z) < 6.6:
			return true
	return building_at(p, 0.4) != null

func _furniture_solids(from: Node3D, c: Vector3, room: Vector2, door: float, owner_node: Node3D = null) -> void:
	# Shelves, benches, drums and tyres in a store: measured before their meshes are merged. `c`: middle of the room.
	for m: MeshInstance3D in from.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or m.has_meta("soft"):
			continue
		var b: AABB = m.global_transform * m.mesh.get_aabb()
		b.position -= c
		var mid := b.get_center()
		if b.position.y > 1.3 or b.end.y < 0.5 or absf(mid.x) > room.x or absf(mid.z) > room.y:
			continue # over the head, on the floor, or part of the walls
		if maxf(b.size.x, b.size.z) > 5.0 or b.size.x * b.size.z < 0.015:
			continue
		if mid.x * door > room.x - 1.6 and b.position.z < 1.0 and b.end.z > -1.0:
			continue # never in the doorway
		var r := Rect2(b.position.x + c.x, b.position.z + c.z, b.size.x, b.size.z)
		var i := furniture.size() - 1
		while i >= 0: # things too close together to walk between count as one
			if furniture[i]["node"] == owner_node and r.grow(0.6).intersects(furniture[i]["r"]):
				r = r.merge(furniture[i]["r"])
				furniture.remove_at(i)
				i = furniture.size()
			i -= 1
		furniture.append({"r": r, "node": owner_node})

func _clear_of_furniture(old_pos: Vector3, p: Vector3, radius: float) -> Vector3:
	var hit := false
	for i in range(3): # a corner between two things may take more than one push
		hit = false
		for f in furniture:
			var r: Rect2 = f["r"].grow(radius)
			if not r.has_point(Vector2(p.x, p.z)) or (f["node"] and not f["node"].visible):
				continue
			hit = true
			var push := [p.x - r.position.x, r.end.x - p.x, p.z - r.position.y, r.end.y - p.z]
			match push.find(push.min()):
				0: p.x = r.position.x - 0.001
				1: p.x = r.end.x + 0.001
				2: p.z = r.position.y - 0.001
				3: p.z = r.end.y + 0.001
		if not hit:
			return p
	return Vector3(old_pos.x, p.y, old_pos.z) if hit else p

func resolve_people(old_pos: Vector3, new_pos: Vector3, radius: float = 0.3) -> Vector3:
	if lead_at(new_pos.x, new_pos.z) > -0.6 and lead_at(old_pos.x, old_pos.z) <= -0.6:
		return old_pos # the edge of the open water
	var p := resolve_warehouse_collision(old_pos, new_pos)
	p = resolve_abandoned_stations_collision(old_pos, p)
	p = _clear_of_furniture(old_pos, p, radius)
	for b in buildings:
		p = b.resolve(old_pos, p, radius)
	if gate_shut > -INF and (old_pos.z > gate_shut) != (p.z > gate_shut + (1.2 if old_pos.z > gate_shut else -1.2)):
		p.z = old_pos.z
	return p

func trace(a: Vector3, b: Vector3, ground: bool = false) -> float:
	# How far along a->b (0..1) a wall, a floor or the snow is met.
	var best := 1.0
	for bl in buildings:
		best = minf(best, bl.trace(a, b))
	var length := maxf(a.distance_to(b), 0.001)
	for w in wall_boxes:
		var hit = w.intersects_segment(a, b)
		if hit != null:
			best = minf(best, a.distance_to(hit) / length)
	for d in _box_doors:
		if not d["open"].call():
			var hit = (d["aabb"] as AABB).intersects_segment(a, b)
			if hit != null:
				best = minf(best, a.distance_to(hit) / length)
	if ground:
		var n := clampi(int(length * best / 2.5), 2, 40)
		for i in range(1, n + 1):
			var t := best * i / n
			var p := a.lerp(b, t)
			if building_at(p) == null and p.y < get_terrain_height(p.x, p.z):
				return best * (i - 0.5) / n
	return best

func vehicle_blocked(p: Vector3) -> bool:
	if lead_at(p.x, p.z) > -6.0:
		return true
	for b in buildings:
		if b.near(p, 3.4):
			return true
	for st in abandoned_stations:
		var c: Vector3 = st["center"]
		if absf(p.x - c.x) < 9.2 and absf(p.z - c.z) < 9.2:
			return true
	if Missions.I and absf(p.x - float(Missions.I._spots["ship"].x) - 7.0) < 9.5 and absf(p.z - float(Missions.SITES["ship"][0])) < 27.0:
		return true # the ghost ship
	return false

func _update_buildings(delta: float) -> void:
	var p := GameState.player_world_pos
	var on_foot := GameState.player_mode == GameState.PlayerMode.ON_FOOT_OUTSIDE and GameState.phase != GameState.Phase.TITLE
	var dark := 0.0
	var others: Array[Vector3] = []
	if SharedWorld.I:
		for f in SharedWorld.I.friends():
			if not f.aboard:
				others.append(f.global_position)
	for b in buildings:
		var close := b.near(p, 60.0)
		for o in others:
			if b.near(o, 60.0):
				close = true # its doors work for friends and animals over there too
				if b.near(o, 1.0):
					b.visitors.append(o)
		if not close and not b.interior.visible and b != warm_up_building:
			continue
		var active := (on_foot and b.near(p, 9.0)) or b == warm_up_building
		b.set_active(active)
		if on_foot and b.near(p, 1.0):
			b.visitors.append(p)
		b.tick(delta)
		if active:
			b.show_storey(INF if b == warm_up_building else p.y - b.global_position.y)
			# Only the lamps of this floor and the rooms around: a mesh can take eight lights at most.
			var l := (p if b != warm_up_building else b.global_position + Vector3(0, 1, 0)) - b.global_position
			var last_l: Vector3 = b.get_meta("_lamp_pos", Vector3(INF, INF, INF))
			var order: Array = b.get_meta("_lamp_order", [])
			if order.size() != b.lamps.size() or l.distance_squared_to(last_l) > 0.20:
				b.set_meta("_lamp_pos", l)
				order = b.lamps.duplicate()
				order.sort_custom(func(m, n): return _lamp_rank(m, l) < _lamp_rank(n, l))
				b.set_meta("_lamp_order", order)
			for i in range(order.size()):
				var on: bool = i < 5 and _lamp_rank(order[i], l) < 16.0
				var full: float = order[i].get_meta("full")
				var e := full if on else 0.0
				if b is Cave and on:
					e *= float(b.get_meta("dim", 1.0))
				elif b != hq and on:
					e *= 0.45 + 0.55 * clampf(sin(Time.get_ticks_msec() * 0.013 + i * 2.1) * 1.4 + sin(Time.get_ticks_msec() * 0.0031 + i) + 1.2, 0.0, 1.0)
				if absf(order[i].light_energy - e) > 0.01:
					order[i].light_energy = lerpf(order[i].light_energy, e, minf(1.0, delta * 8.0))
				else:
					order[i].light_energy = e
				order[i].visible = order[i].light_energy > 0.03
			if b != hq and b.covers(p):
				dark = 1.0 if p.y - b.global_position.y < 2.4 else 0.75
	_dark = move_toward(_dark, dark, delta * 1.6)
	var cave := cave_at(p) if on_foot else null
	if cave:
		_cave_look = Cave.LOOK[cave.id]
	_cave_k = move_toward(_cave_k, cave.depth(p) if cave else 0.0, delta * 0.9)
	GameState.in_cave = cave.id if cave and _cave_k > 0.25 else ""
	_homely = move_toward(_homely, 1.0 if GameState.in_hq and on_foot else 0.0, delta * 2.0)

func _lamp_rank(lamp: OmniLight3D, l: Vector3) -> float:
	return Vector2(lamp.position.x - l.x, lamp.position.z - l.z).length() + (30.0 if absf(lamp.position.y - l.y - 1.2) > 2.2 else 0.0)

# ==============================================================
# 4 WALKABLE ABANDONED RESEARCH STATIONS ALONG THE CONTINENT!
# ==============================================================
func _build_abandoned_stations() -> void:
	abandoned_stations.clear()
	var defs := [
		{"id": "st_bravo",   "z": -560.0,  "dx": 28.0,  "name": "สถานีวิจัยทิ้งร้าง Bravo",   "fuel": 65.0, "food": 5, "parts": 4, "med": 1, "flares": 1},
		{"id": "st_charlie", "z": -1080.0, "dx": -28.0, "name": "สถานีวิจัยทิ้งร้าง Charlie", "fuel": 70.0, "food": 6, "parts": 4, "med": 1, "flares": 2},
		{"id": "st_delta",   "z": -1560.0, "dx": 28.0,  "name": "สถานีวิจัยทิ้งร้าง Delta",   "fuel": 75.0, "food": 6, "parts": 5, "med": 1, "flares": 1},
		{"id": "st_echo",    "z": -1985.0, "dx": -26.0, "name": "สถานีวิจัยทิ้งร้าง Echo",    "fuel": 65.0, "food": 5, "parts": 4, "med": 1, "flares": 2},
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
		var mound := Vector4(x, y, z, door_side)
		_mounds.append(mound)
		_build_mound(mound)

		var root := Node3D.new()
		root.name = str(d["name"])
		root.position = center
		add_child(root)

		# Concrete Floor + Step Ramp + Corrugated Roof & Walls
		_add_box(root, Vector3(half_w * 2.0, 0.30, half_d * 2.0), Vector3(0.0, 0.15, 0.0), mat_floor)
		_add_box(root, Vector3(2.2, 0.20, 3.2), Vector3(door_side * (half_w + 0.9), 0.10, 0.0), mat_floor)
		_add_box(root, Vector3(half_w * 2.1, 0.35, half_d * 2.1), Vector3(0.0, 4.45, 0.0), _mat_station)
		_add_box(root, Vector3(half_w * 2.14, 0.30, half_d * 2.14), Vector3(0.0, 4.25, 0.0), _mat_module_orange)
		_add_roof_snow(root, Vector2(half_w * 2.1, half_d * 2.1), Vector3(0.0, 4.62, 0.0), 0.75)
		_add_drift_on_slope(root, 12.0, 2.9, 6.0, Vector3(-door_side * (half_w + 0.15), 0.0, 0.0), -90.0 * door_side)
		_add_drift_on_slope(root, 10.5, 2.0, 4.5, Vector3(0.0, 0.0, half_d + 0.15), 0.0)
		_add_drift_on_slope(root, 10.5, 1.5, 3.5, Vector3(0.0, 0.0, -half_d - 0.15), 180.0)
		for cz in [-half_d, half_d]:
			for cx in [-half_w, half_w]:
				_add_box(root, Vector3(0.42, 4.3, 0.42), Vector3(cx, 2.15, cz), _mat_module_orange)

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
		_add_box(d_pivot, Vector3(0.16, 2.75, 2.5), Vector3(0.0, 1.38, 1.25), _mat_module_orange)
		_add_box(d_pivot, Vector3(0.22, 0.72, 0.78), Vector3(0.0, 1.85, 1.25), _mat_window_glow)

		# Tall Blinking Distress Beacon Mast (visible through snowstorms!)
		_add_mesh(root, Scenery.lattice_mast(9.6, 0.9, 0.25), Vector3(-door_side * 3.8, 4.6, -4.0), _mat_module_orange)
		var b_bulb := _add_cyl(root, 0.45, 0.65, Vector3(-door_side * 3.8, 14.2, -4.0), _mat_beacon_orange)
		var bl := OmniLight3D.new()
		bl.position = Vector3(-door_side * 3.8, 14.5, -4.0)
		bl.light_color = Color(1.0, 0.50, 0.12)
		bl.light_energy = 11.0
		bl.omni_range = 65.0
		_fade_light(bl, 160.0, 40.0)
		root.add_child(bl)

		# Sheltered Dim Emergency Lamp Inside
		_spawn_prop(root, "hanging_industrial_lamp", Vector3(0.0, 4.25, 0.0), Vector3.ZERO, Vector3(0.95, 0.95, 0.95))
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
		_spawn_prop(fuel_prop, "barrel_03", Vector3(0, 0, 0), Vector3(0, 20, 0), Vector3(1.2, 1.2, 1.2))
		_spawn_prop(fuel_prop, "metal_jerrycan", Vector3(door_side * 1.1, 0, 0.4), Vector3(0, 45, 0), Vector3(1.3, 1.3, 1.3))
		_add_sign3d(fuel_prop, "ถังน้ำมัน (+%.0fL)" % float(d["fuel"]), Vector3(0, 1.9, 0), Vector3(0, sign_yaw, 0))

		var food_prop := Node3D.new()
		food_prop.position = Vector3(back_x, 0.30, 0.0)
		root.add_child(food_prop)
		_spawn_prop(food_prop, "dining_table", Vector3(0, 0, 0), Vector3(0, 90, 0), Vector3(0.75, 0.95, 0.75))
		_spawn_prop(food_prop, "ammo_box", Vector3(0, 0.80, -0.35), Vector3(0, 15, 0), Vector3(2.4, 2.4, 2.4))
		_spawn_prop(food_prop, "ammo_box", Vector3(0, 0.80, 0.45), Vector3(0, -10, 0), Vector3(2.4, 2.4, 2.4))
		_add_sign3d(food_prop, "เสบียงอาหาร (+%d)" % int(d["food"]), Vector3(0, 1.9, 0), Vector3(0, sign_yaw, 0))

		var gear_prop := Node3D.new()
		gear_prop.position = Vector3(back_x, 0.30, 3.2)
		root.add_child(gear_prop)
		_spawn_prop(gear_prop, "metal_tool_chest", Vector3(0, 0, -0.4), Vector3(0, sign_yaw, 0), Vector3(1.25, 1.25, 1.25))
		_spawn_prop(gear_prop, "medical_box", Vector3(0, 0, 0.75), Vector3(0, sign_yaw, 0), Vector3(1.4, 1.4, 1.4))
		_add_sign3d(gear_prop, "อะไหล่ (+%d) & ยา (+%d)" % [int(d["parts"]), int(d["med"])], Vector3(0, 1.8, 0), Vector3(0, sign_yaw, 0))

		var inner := Node3D.new()
		root.add_child(inner)
		Decor.dress_station(inner, door_side, half_w, half_d, abandoned_stations.size() + 1, center)
		Scenery.merge_below(inner, [], "Inner", 60.0, false)
		for prop: Node3D in [fuel_prop, food_prop, gear_prop]:
			_furniture_solids(prop, center, Vector2(half_w - 0.5, half_d - 0.5), door_side, prop)
		_furniture_solids(inner, center, Vector2(half_w - 0.5, half_d - 0.5), door_side)
		for prop in [fuel_prop, food_prop, gear_prop]:
			Scenery.merge_below(prop, [], "Props", 40.0, false)
		Scenery.merge_below(root, [d_pivot, fuel_prop, food_prop, gear_prop, b_bulb, inner], "Shell")
		in_light.distance_fade_enabled = true
		in_light.distance_fade_begin = 60.0
		in_light.distance_fade_length = 20.0

		abandoned_stations.append({
			"id": str(d["id"]),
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

## Every store along the way holds something for the gun on the roof, more of it further in.
func _find_rounds(z: float) -> void:
	var mg := 100 + int(-z / 600.0) * 40
	var shells := 3 + int(-z / 800.0)
	GameState.add_rounds("mg", mg)
	GameState.add_rounds("shell", shells)
	GameState.notify("เจอกระสุนปืนรถด้วย! ยิงรัว +%d ปืนใหญ่ +%d" % [mg, shells], "good")

func loot_abandoned_station_item(st: Dictionary, slot: String) -> void:
	var loot_id := "%s:%s" % [str(st["id"]), slot]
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
			if NetworkManager.is_multiplayer:
				NetworkManager.mark_local_override("supplies")
				NetworkManager.send_action("loot_world", {"loot_id": loot_id, "fuel": amt, "label": "%s (น้ำมัน +%.0fL)" % [st["name"], amt]})
			GameState.notify("เก็บน้ำมันดีเซลจาก %s +%.0f ลิตร!" % [st["name"], amt], "good")
		"food":
			if st["food_looted"]: return
			st["food_looted"] = true
			st["food_node"].visible = false
			GameState.food += int(st["food_amt"])
			AudioManager.play_sfx("scavenge")
			if NetworkManager.is_multiplayer:
				NetworkManager.mark_local_override("supplies")
				NetworkManager.send_action("loot_world", {"loot_id": loot_id, "food": int(st["food_amt"]), "label": "%s (อาหาร +%d)" % [st["name"], int(st["food_amt"])]})
			GameState.notify("เก็บเสบียงอาหารจาก %s +%d ชุด!" % [st["name"], int(st["food_amt"])], "good")
		"gear":
			if st["gear_looted"]: return
			st["gear_looted"] = true
			st["gear_node"].visible = false
			GameState.spare_parts += int(st["parts_amt"])
			GameState.medkits += int(st["med_amt"])
			GameState.flares += int(st["flares_amt"])
			_find_rounds(float(st["center"].z))
			AudioManager.play_sfx("scavenge")
			if NetworkManager.is_multiplayer:
				NetworkManager.mark_local_override("supplies")
				NetworkManager.send_action("loot_world", {
					"loot_id": loot_id,
					"parts": int(st["parts_amt"]),
					"medkits": int(st["med_amt"]),
					"flares": int(st["flares_amt"]),
					"label": "%s (อะไหล่/ยา/พลุ)" % st["name"]
				})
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
	GameState.radar_lakes.clear()
	for lk in frozen_lakes:
		GameState.radar_lakes.append({"x": float(lk["x"]), "z": float(lk["z"]), "rx": float(lk["rx"]), "rz": float(lk["rz"]), "name": str(lk["name"])})
	GameState.radar_stations.clear()
	for st in abandoned_stations:
		var all_looted: bool = st["fuel_looted"] and st["food_looted"] and st["gear_looted"]
		GameState.radar_stations.append({"pos": st["center"], "name": st["name"], "looted": all_looted})
	for b in ruins:
		GameState.radar_stations.append({"pos": b.global_position, "name": b.title, "looted": b.loot.all(func(l): return l["taken"])})
	for c in caches:
		GameState.radar_stations.append({"pos": c["pos"], "name": c["name"], "looted": bool(c["looted"])})
	if Missions.I:
		for m in Missions.I.side:
			if m["state"] in ["open", "busy"]:
				GameState.radar_stations.append({"pos": m["pos"], "name": "ภารกิจ: " + str(m["title"]), "looted": false})

func _build_station_omega() -> void:
	var root := Node3D.new()
	root.name = "StationOmega"
	var oz := GameState.DESTINATION_Z
	var base_y := get_terrain_height(0.0, oz)
	root.position = Vector3(0.0, base_y, oz)
	add_child(root)

	# Geodesic dome in a steel frame, half buried in drifts
	var sm := SphereMesh.new()
	sm.radius = 12.5
	sm.height = 21.0
	sm.radial_segments = 20
	sm.rings = 10
	_add_mesh(root, sm, Vector3(0.0, 0.5, -20.0), _mat_module_white)
	for band in range(5):
		var lat := deg_to_rad(6.0 + band * 17.0)
		var ring := TorusMesh.new()
		ring.outer_radius = cos(lat) * 12.62
		ring.inner_radius = ring.outer_radius - 0.24
		ring.rings = 40
		ring.ring_segments = 6
		_add_mesh(root, ring, Vector3(0.0, 0.5 + sin(lat) * 10.55, -20.0), _mat_dark_steel)
	for k in range(18):
		var a := TAU * k / 18.0
		if absf(angle_difference(a, PI * 0.5)) < 0.4:
			continue
		var r := 12.35
		var w := _add_box(root, Vector3(1.7, 1.0, 0.3), Vector3(cos(a) * r, 3.0, sin(a) * r - 20.0), _mat_window_glow)
		w.rotation.y = PI * 0.5 - a
	for a_deg in [35.0, 145.0, 200.0, 270.0, 340.0]:
		var a := deg_to_rad(a_deg)
		_add_drift(root, 13.0, 2.4, 5.0, Vector3(cos(a) * 11.8, -0.1, sin(a) * 11.8 - 20.0), 90.0 - a_deg)

	# Entrance hall with a lit doorway, and a laboratory wing on each side
	_add_box(root, Vector3(8.5, 4.4, 7.0), Vector3(0.0, 2.2, -6.4), _mat_module_orange)
	_add_roof_snow(root, Vector2(8.5, 7.0), Vector3(0.0, 4.4, -6.4), 0.5)
	_add_box(root, Vector3(4.6, 2.9, 0.3), Vector3(0.0, 1.6, -2.85), _mat_dark_steel)
	_add_box(root, Vector3(3.9, 2.4, 0.36), Vector3(0.0, 1.5, -2.85), _mat_window_glow)
	for side in [-1.0, 1.0]:
		_build_habitat_module(root, Vector3(side * 23.0, 4.2, -10.0), Vector3(15.0, 3.6, 7.0), _mat_module_orange if side < 0.0 else _mat_module_white)
		_add_box(root, Vector3(4.0, 2.4, 2.4), Vector3(side * 13.8, 4.0, -13.0), _mat_dark_steel)
	var dish := _add_mesh(root, Scenery.dish(2.6), Vector3(-24.0, 9.0, -10.0), _mat_module_white)
	dish.rotation_degrees = Vector3(-38, 25, 0)
	_add_cyl(root, 0.16, 2.4, Vector3(-24.0, 7.4, -10.0), _mat_dark_steel)
	_add_sign3d(root, "STATION OMEGA", Vector3(0.0, 3.85, -2.78), Vector3.ZERO, Color(1.0, 0.95, 0.75), 0.018)

	# Beacon tower, visible from far away through snow
	_add_mesh(root, Scenery.lattice_mast(36.0, 2.2, 0.4), Vector3(16.0, -0.3, -24.0), _mat_module_orange)
	var beacon := OmniLight3D.new()
	beacon.position = Vector3(16.0, 36.5, -24.0)
	beacon.light_color = Color(0.25, 1.0, 0.68) # Emerald green arrival beacon!
	beacon.light_energy = 18.0
	beacon.omni_range = 120.0
	_fade_light(beacon, 260.0, 60.0)
	root.add_child(beacon)
	var mat_green_b := StandardMaterial3D.new()
	mat_green_b.albedo_color = Color(0.25, 1.0, 0.68)
	mat_green_b.emission_enabled = true
	mat_green_b.emission = Color(0.2, 1.0, 0.6)
	mat_green_b.emission_energy_multiplier = 4.5
	_add_cyl(root, 0.8, 1.2, Vector3(16.0, 36.4, -24.0), mat_green_b)

	# Illuminated Arrival Pad Ring (Goal Zone)
	for i in range(8):
		var a := i * TAU / 8.0
		var px := cos(a) * 14.0
		var pz := sin(a) * 14.0 + 10.0
		_add_cyl(root, 0.16, 1.1, Vector3(px, 0.5, pz), _mat_dark_steel)
		_add_cyl(root, 0.20, 0.25, Vector3(px, 1.15, pz), mat_green_b)
	var pad_light := OmniLight3D.new()
	pad_light.position = Vector3(0.0, 11.0, 8.0)
	pad_light.light_color = Color(0.55, 1.0, 0.82)
	pad_light.light_energy = 5.0
	pad_light.omni_range = 52.0
	_fade_light(pad_light, 150.0, 40.0)
	root.add_child(pad_light)
	_night_lights.append([pad_light, 5.0])
	_night_lights.append([beacon, 9.0])
	Scenery.merge_below(root, [], "Station")

func _build_trail_flags_and_bridges() -> void:
	# Expedition route marker flags along the corridor (lifesavers during whiteouts!)
	_flags_root = Node3D.new()
	_flags_root.name = "TrailFlags"
	add_child(_flags_root)
	# One group per ~240 m, so only the flags in view are drawn.
	for g in range(int(-GameState.DESTINATION_Z / 240.0) + 1):
		_flags_root.add_child(Node3D.new())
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
	for g in _flags_root.get_children():
		Scenery.merge_below(g)

func _place_trail_flag(x: float, z: float, bright: bool = false) -> void:
	var y := get_terrain_height(x, z)
	var pole := Node3D.new()
	pole.position = Vector3(x, y, z)
	pole.rotation.z = sin(x * 3.1 + z) * 0.06
	_flags_root.get_child(clampi(int(-z / 240.0), 0, _flags_root.get_child_count() - 1)).add_child(pole)
	_add_cyl(pole, 0.045, 4.2, Vector3(0, 2.0, 0), _mat_dark_steel)
	_add_box(pole, Vector3(1.15, 0.65, 0.06), Vector3(0.58, 3.65, 0), _mat_beacon_orange if bright else _mat_flag_red)

func _build_supply_caches() -> void:
	# 8 rich scavengeable outposts & air-drop supply caches along the continent!
	var defs := [
		{"id": "cache_0", "z": -270.0,  "dx": -18.0, "name": "จุดเสบียงหน้าด่าน Alpha", "food": 4, "fuel": 40.0, "parts": 2, "med": 1, "flares": 1},
		{"id": "cache_1", "z": -650.0,  "dx": -24.0, "name": "ซากเลื่อนเสบียงที่ราบน้ำแข็ง", "food": 5, "fuel": 35.0, "parts": 3, "med": 0, "flares": 1},
		{"id": "cache_2", "z": -915.0,  "dx": 32.0,  "name": "กล่องทิ้งร่มริมทะเลสาบ #1", "food": 4, "fuel": 50.0, "parts": 3, "med": 1, "flares": 2},
		{"id": "cache_3", "z": -1340.0, "dx": 22.0,  "name": "สถานีตรวจอากาศช่องเขาสูง", "food": 5, "fuel": 55.0, "parts": 4, "med": 1, "flares": 1},
		{"id": "cache_4", "z": -1835.0, "dx": -30.0, "name": "ซากรถตีนตะขาบริมทะเลสาบแสงเหนือ", "food": 4, "fuel": 60.0, "parts": 4, "med": 1, "flares": 2},
		{"id": "cache_5", "z": -2210.0, "dx": 18.0,  "name": "กล่องทิ้งร่มฉุกเฉิน #2", "food": 5, "fuel": 45.0, "parts": 3, "med": 1, "flares": 1},
	]

	for d in defs:
		var z := float(d["z"])
		var x := get_corridor_center_x(z) + float(d["dx"])
		var y := get_terrain_height(x, z)

		var node := Node3D.new()
		node.position = Vector3(x, y, z)
		add_child(node)

		# Real Poly Haven Supply Crates, Steel Fuel Barrels, Jerrycans & Beacon Mast!
		_spawn_prop(node, "ammo_box", Vector3(0.0, 0.0, 0.0), Vector3(0, 15, 0), Vector3(2.0, 2.0, 2.0))
		_spawn_prop(node, "barrel_03", Vector3(-1.6, 0.0, -0.4), Vector3(0, 40, 0), Vector3(1.3, 1.3, 1.3))
		_spawn_prop(node, "barrel_03", Vector3(-1.6, 0.0, 0.9), Vector3(0, 120, 0), Vector3(1.3, 1.3, 1.3))
		_spawn_prop(node, "metal_jerrycan", Vector3(1.5, 0.0, 0.5), Vector3(0, -25, 0), Vector3(1.6, 1.6, 1.6))
		# Tall glowing emergency beacon mast
		_add_cyl(node, 0.06, 6.0, Vector3(0, 3.0, -1.6), _mat_dark_steel)
		_add_box(node, Vector3(1.3, 1.0, 1.0), Vector3(0.2, 0.45, -2.5), _mat_crate, Vector3(0, 12, 0))
		_add_roof_snow(node, Vector2(1.3, 1.0), Vector3(0.2, 0.95, -2.5), 0.2)
		_add_drift(node, 5.5, 0.9, 2.4, Vector3(-0.3, -0.05, -2.9), 180.0)
		var b_bulb := _add_cyl(node, 0.32, 0.55, Vector3(0, 6.2, -1.6), _mat_beacon_orange)

		var bl := OmniLight3D.new()
		bl.position = Vector3(0, 6.4, -1.6)
		bl.light_color = Color(1.0, 0.45, 0.1)
		bl.light_energy = 5.5
		bl.omni_range = 28.0
		_fade_light(bl, 120.0, 30.0)
		node.add_child(bl)
		_night_lights.append([bl, 5.5])

		var props: Array[MeshInstance3D] = []
		_collect_props(node, props)
		Scenery.merge(node, props, "Props", 110.0, false)
		Scenery.merge_below(node, [b_bulb, node.get_node("Props")], "Shell")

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
	var is_mob := GameState.is_mobile
	snow_particles.amount = 340 if is_mob else (620 if GameState.is_web else 1400)
	snow_particles.lifetime = 3.2
	snow_particles.visibility_aabb = AABB(Vector3(-70, -40, -70), Vector3(140, 80, 140))

	snow_pm = Scenery.particle_material()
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
	ground_drift_particles.amount = 65 if is_mob else (110 if GameState.is_web else 220)
	ground_drift_particles.lifetime = 2.6
	ground_drift_particles.visibility_aabb = AABB(Vector3(-55, -10, -55), Vector3(110, 22, 110))
	var gpm := Scenery.particle_material()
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

	for b in buildings:
		b.reset()
	for it in dropped:
		it["node"].queue_free()
	dropped.clear()
	_sync_radar_static_data()
	GameState.avalanche_warning.emit(false)
	GameState.active_avalanche = false

func _on_sleep_skip(_hours: float) -> void:
	# Sleeping lets a raging blizzard calm down into Clear Day or Aurora Night!
	if GameState.weather == GameState.Weather.BLIZZARD:
		GameState.storms_survived += 1
		var is_night := GameState.is_night_time()
		GameState.weather = GameState.Weather.AURORA if is_night else GameState.Weather.CLEAR
		_target_storm = 0.0
		_target_aurora = 0.95 if is_night else 0.0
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
	_find_rounds(float(c["pos"].z))
	AudioManager.play_sfx("scavenge")
	if NetworkManager.is_multiplayer:
		NetworkManager.mark_local_override("supplies")
		NetworkManager.send_action("loot_world", {
			"loot_id": str(c["id"]),
			"reserve_fuel": float(c["fuel"]),
			"food": int(c["food"]),
			"parts": int(c["parts"]),
			"medkits": int(c["med"]),
			"flares": int(c["flares"]),
			"label": str(c["name"])
		})
	_sync_radar_static_data()
	GameState.notify(
		"เก็บเสบียงจาก %s: อาหาร +%d | น้ำมันสำรอง +%.0fL | อะไหล่ +%d" % [c["name"], int(c["food"]), float(c["fuel"]), int(c["parts"])],
		"good"
	)

func _on_coop_state_synced(_room: Dictionary, _players: Array) -> void:
	var dp: Dictionary = NetworkManager.latest_doors
	if not dp.is_empty():
		if dp.has("warehouse") and not NetworkManager.has_local_override("door:warehouse"):
			GameState.warehouse_door_open = bool(dp["warehouse"])
		for st in abandoned_stations:
			var did := "ab_" + str(st["id"])
			if dp.has(did) and not NetworkManager.has_local_override("door:" + did):
				st["door_open"] = bool(dp[did])

	var lp: Dictionary = NetworkManager.latest_looted
	if not lp.is_empty():
		var radar_dirty := false
		for c in caches:
			var cid := str(c.get("id", ""))
			if cid != "" and bool(lp.get(cid, false)) and not bool(c["looted"]):
				c["looted"] = true
				c["light"].visible = false
				c["bulb"].visible = false
				radar_dirty = true
		for st in abandoned_stations:
			var sid := str(st.get("id", ""))
			if sid == "":
				continue
			if bool(lp.get(sid + ":fuel", false)) and not bool(st["fuel_looted"]):
				st["fuel_looted"] = true
				st["fuel_node"].visible = false
				radar_dirty = true
			if bool(lp.get(sid + ":food", false)) and not bool(st["food_looted"]):
				st["food_looted"] = true
				st["food_node"].visible = false
				radar_dirty = true
			if bool(lp.get(sid + ":gear", false)) and not bool(st["gear_looted"]):
				st["gear_looted"] = true
				st["gear_node"].visible = false
				radar_dirty = true
			if st["fuel_looted"] and st["food_looted"] and st["gear_looted"]:
				st["beacon_light"].visible = false
				st["beacon_bulb"].visible = false
		if radar_dirty:
			_sync_radar_static_data()

func _on_remote_flare_launched(origin: Vector3, fwd: Vector3) -> void:
	AudioManager.play_sfx("flare")
	spawn_flare(origin, fwd)

func _make_flare_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.35, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.28, 0.12)
	mat.emission_energy_multiplier = 8.0
	return mat

func spawn_flare(origin: Vector3, fwd: Vector3) -> void:
	var node := Node3D.new()
	node.position = origin
	add_child(node)

	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.42
	orb.mesh = sm
	orb.material_override = _make_flare_material()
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
		if absf(warehouse_door_angle - target_a) > 0.001:
			warehouse_door_angle = lerpf(warehouse_door_angle, target_a, delta * 7.0)
			warehouse_door_pivot.rotation.y = warehouse_door_angle
	if not _warehouse_lights.is_empty():
		var near_wh := GameState.player_world_pos.distance_squared_to(warehouse_center) < 1225.0 or (cruiser and cruiser.global_position.distance_squared_to(warehouse_center) < 1600.0)
		if _warehouse_lights[0].visible != near_wh:
			for wl in _warehouse_lights:
				wl.visible = near_wh

	var t_now := Time.get_ticks_msec() * 0.001
	var p_pos := GameState.player_world_pos
	var c_pos := cruiser.global_position if cruiser else p_pos
	for i in range(abandoned_stations.size()):
		var st := abandoned_stations[i]
		var sc: Vector3 = st["center"]
		if sc.distance_squared_to(p_pos) > 32400.0 and sc.distance_squared_to(c_pos) > 32400.0:
			continue
		var t_ang := deg_to_rad(105.0 * (-float(st["door_side"]))) if st["door_open"] else 0.0
		if absf(float(st["door_angle"]) - t_ang) > 0.001:
			st["door_angle"] = lerpf(float(st["door_angle"]), t_ang, delta * 7.0)
			st["door_pivot"].rotation.y = float(st["door_angle"])
		# Eerie slow distress beacon pulse & subtle derelict flickering interior lamp!
		var b_pulse := 0.35 + 0.65 * pow(0.5 + 0.5 * sin(t_now * 2.4 + float(i) * 1.7), 2.0)
		st["beacon_light"].light_energy = 14.0 * b_pulse * _lamp_strength
		var flk := 1.0 if sin(t_now * 19.0 + float(i) * 3.1) > -0.78 else 0.35
		st["in_light"].light_energy = 2.4 * flk

	# Sync live avalanche boulder positions for Cockpit & HUD Radar!
	GameState.radar_boulders.clear()
	for b in _active_boulders:
		if is_instance_valid(b["node"]):
			GameState.radar_boulders.append(b["node"].global_position)

	_update_buildings(delta)
	_update_weather(delta)
	_update_avalanches(delta)
	_update_flares(delta)

	if GameState.phase == GameState.Phase.PLAYING:
		GameState.update_survival(delta)

func _update_weather(delta: float) -> void:
	if GameState.phase == GameState.Phase.TITLE:
		# Showcase dramatic twilight/polar night with shimmering Aurora Borealis on the Title Screen!
		GameState.time_of_day = 21.6
		GameState.storm_intensity = lerpf(GameState.storm_intensity, 0.04, delta)
		GameState.aurora_intensity = lerpf(GameState.aurora_intensity, 1.0, delta)
		GameState.outside_temp = -24.0
		_apply_atmosphere_visuals(delta)
		return

	var is_night := GameState.is_night_time()
	var controls_weather := NetworkManager.is_vehicle_owner()

	# Calm, peaceful skies while preparing at Station Alpha (Daytime sun or Nighttime Aurora!)
	if cruiser and cruiser.global_position.z > -45.0:
		if controls_weather:
			GameState.weather = GameState.Weather.AURORA if is_night else GameState.Weather.CLEAR
			_target_storm = 0.0
			_target_aurora = 0.95 if is_night else 0.0
			GameState.storm_intensity = lerpf(GameState.storm_intensity, _target_storm, delta * 0.4)
			GameState.aurora_intensity = lerpf(GameState.aurora_intensity, _target_aurora, delta * 0.4)
		var base_alpha_t := -26.0 if is_night else -12.0
		GameState.outside_temp = lerpf(GameState.outside_temp, base_alpha_t, delta * 0.4)
		_apply_atmosphere_visuals(delta)
		return

	if controls_weather:
		# Automatically switch calm AURORA -> CLEAR at sunrise, or CLEAR -> AURORA when deep night falls!
		if GameState.weather == GameState.Weather.AURORA and not is_night:
			GameState.weather = GameState.Weather.CLEAR
			_target_storm = 0.0
			_target_aurora = 0.0
			GameState.notify("ดวงอาทิตย์ยามเช้าโผล่พ้นขอบฟ้า — เข้าสู่ช่วงอากาศสงบแจ่มใส", "info")
		elif GameState.weather == GameState.Weather.CLEAR and is_night and _target_aurora < 0.5:
			_target_aurora = 0.72

		_weather_timer -= delta
		if _weather_timer <= 0.0:
			var was_bliz := (GameState.weather == GameState.Weather.BLIZZARD)
			var was_calm := (GameState.weather == GameState.Weather.CLEAR or GameState.weather == GameState.Weather.AURORA)
			if was_bliz:
				GameState.storms_survived += 1
				if is_night:
					GameState.notify("พายุหิมะสงบลงแล้ว! ท้องฟ้ายามค่ำคืนเปิดโล่งพร้อมแสงเหนือ Aurora", "good")
				else:
					GameState.notify("พายุหิมะสงบลงแล้ว! แสงแดดและท้องฟ้าแจ่มใสกลับมาอีกครั้ง", "good")

			var roll := randf()
			if was_bliz:
				# Always reward surviving a blizzard with a true Calm period!
				if is_night:
					GameState.weather = GameState.Weather.AURORA
					_target_storm = 0.0
					_target_aurora = 1.0
					_weather_timer = randf_range(46.0, 58.0)
				else:
					GameState.weather = GameState.Weather.CLEAR
					_target_storm = 0.0
					_target_aurora = 0.0
					_weather_timer = randf_range(46.0, 58.0)
			elif was_calm:
				# Transition from Calm period into Snowing or a fierce Storm!
				if roll < 0.50:
					GameState.weather = GameState.Weather.SNOWING
					_target_storm = 0.42
					_target_aurora = 0.25 if is_night else 0.0
					_weather_timer = randf_range(30.0, 38.0)
					GameState.notify("หิมะเริ่มโปรยปรายและลมหนาวพัดแรงขึ้น อุณหภูมิลดลง", "warn")
				else:
					GameState.weather = GameState.Weather.BLIZZARD
					_target_storm = 0.96
					_target_aurora = 0.0
					_weather_timer = randf_range(34.0, 42.0)
					GameState.notify("พายุหิมะรุนแรงกำลังพัดถล่ม! เปิดไฟ [L] ยิงพลุ [F] และเร่งฮีตเตอร์ [H]", "danger")
			else:
				# From SNOWING -> either escalate to BLIZZARD or clear into a Calm period
				if roll < 0.55:
					GameState.weather = GameState.Weather.BLIZZARD
					_target_storm = 0.96
					_target_aurora = 0.0
					_weather_timer = randf_range(34.0, 42.0)
					GameState.notify("หิมะทวีความรุนแรงเป็นพายุหิมะ! ทัศนวิสัยต่ำมาก!", "danger")
				elif is_night:
					GameState.weather = GameState.Weather.AURORA
					_target_storm = 0.0
					_target_aurora = 1.0
					_weather_timer = randf_range(44.0, 56.0)
					GameState.notify("ลมสงบลงแล้ว — แสงเหนือ Aurora Borealis ส่องประกายเหนือทวีปแอนตาร์กติกา", "good")
				else:
					GameState.weather = GameState.Weather.CLEAR
					_target_storm = 0.0
					_target_aurora = 0.0
					_weather_timer = randf_range(44.0, 56.0)
					GameState.notify("หิมะหยุดตกแล้ว เข้าสู่ช่วงอากาศสงบและทัศนวิสัยแจ่มใส", "good")

		GameState.storm_intensity = lerpf(GameState.storm_intensity, maxf(_target_storm, king_storm), delta * 0.28)
		GameState.aurora_intensity = lerpf(GameState.aurora_intensity, _target_aurora, delta * 0.32)

	# Dynamic temperature based on Day/Night AND Calm/Storm state!
	var calm_temp := -30.0 if is_night else -12.0
	var storm_temp := -62.0 if is_night else -44.0
	var target_temp := lerpf(calm_temp, storm_temp, GameState.storm_intensity)
	if GameState.weather == GameState.Weather.AURORA and is_night:
		target_temp -= 4.0
	GameState.outside_temp = lerpf(GameState.outside_temp, target_temp, delta * 0.4)

	_apply_atmosphere_visuals(delta)

func _sky_rgb(c: Color) -> Vector3:
	# The web renderer hands sky colours to the shader unconverted.
	var l := c if RenderingServer.get_current_rendering_method() == "gl_compatibility" else c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)

func _apply_atmosphere_visuals(_delta: float) -> void:
	var s := GameState.storm_intensity
	var a := GameState.aurora_intensity

	# Continuous 24-hour Polar Day / Dawn / Dusk / Night solar arc!
	var sun_angle := (GameState.time_of_day - 6.0) / 24.0 * TAU
	var sun_elev := sin(sun_angle) # +1 at 12:00 noon, 0 at 06:00 & 18:00, -1 at 00:00
	var day_f := smoothstep(-0.18, 0.24, sun_elev)
	var twilight_f := exp(-pow(sun_elev / 0.22, 2.0))
	var night_f := 1.0 - smoothstep(-0.20, 0.14, sun_elev)

	var top_col := Color(0.008, 0.016, 0.050).lerp(Color(0.070, 0.215, 0.510), day_f)
	var hor_col := Color(0.050, 0.105, 0.190).lerp(Color(0.67, 0.80, 0.94), day_f)
	hor_col = hor_col.lerp(Color(0.80, 0.50, 0.42), twilight_f * 0.55 * (1.0 - s))
	var gnd_col := Color(0.03, 0.05, 0.09).lerp(Color(0.62, 0.72, 0.84), day_f)

	RenderingServer.global_shader_parameter_set(&"sky_time", fmod(Time.get_ticks_msec() * 0.001, 3600.0))
	# The colours only need an update when the light has moved.
	var sky_state := Vector4(day_f, twilight_f, s, a)
	if (sky_state - _last_sky_state).length() > 0.004:
		_last_sky_state = sky_state
		RenderingServer.global_shader_parameter_set(&"sky_top_color", _sky_rgb(top_col))
		RenderingServer.global_shader_parameter_set(&"sky_horizon_color", _sky_rgb(hor_col))
		RenderingServer.global_shader_parameter_set(&"sky_ground_color", _sky_rgb(gnd_col))
		RenderingServer.global_shader_parameter_set(&"sky_state", sky_state)
		if (sky_state - _last_reflection_state).length() > 0.05:
			_last_reflection_state = sky_state
			sky_mat.set_shader_parameter("refresh", Time.get_ticks_msec() * 0.001)
		_mat_terrain.set_shader_parameter("day_factor", day_f)
		_mat_terrain.set_shader_parameter("sky_tint", hor_col.lerp(top_col, 0.35))
		_mat_terrain.set_shader_parameter("aurora_bounce", a * night_f * (1.0 - s))
		if _mat_ice:
			_mat_ice.set_shader_parameter("day_factor", day_f)
		_lamp_strength = lerpf(1.0, 0.10, day_f)
		for nl in _night_lights:
			nl[0].light_energy = nl[1] * _lamp_strength
		if cruiser:
			cruiser.set_exterior_light(day_f, hor_col.lerp(top_col, 0.35))

	# The polar sun stays low, so drifts and ridges always throw long shadows.
	if day_f >= 0.30:
		var pitch_deg := lerpf(-8.0, -21.0, clampf(sun_elev, 0.0, 1.0))
		var yaw_deg := lerpf(-78.0, 78.0, clampf((GameState.time_of_day - 6.0) / 12.0, 0.0, 1.0))
		sun_light.rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)
	else:
		sun_light.rotation_degrees = Vector3(-24.0, -38.0, 0.0)

	var sun_col := Color(0.64, 0.77, 1.0).lerp(Color(1.0, 0.89, 0.74).lerp(Color(1.0, 0.55, 0.30), twilight_f * 0.8), day_f)
	sun_light.light_color = sun_col.lerp(Color(0.80, 0.86, 0.94), s)
	sun_light.light_energy = lerpf(lerpf(0.42, 1.06 if lean else 1.50, day_f), lerpf(0.10, 0.34, day_f), s)

	env_res.tonemap_exposure = lerpf(1.25, 1.0, day_f)
	env_res.ambient_light_color = Color(0.20, 0.28, 0.42).lerp(Color(0.46, 0.62, 0.90), day_f)
	env_res.ambient_light_energy = lerpf(0.50, 0.42, day_f) * lerpf(1.0, 1.3, s * day_f) * lerpf(1.0, 0.22, _dark)
	if _homely > 0.0:
		env_res.ambient_light_color = env_res.ambient_light_color.lerp(Color(0.92, 0.86, 0.78), _homely)
		env_res.ambient_light_energy = lerpf(env_res.ambient_light_energy, 0.37, _homely)
	if lean:
		env_res.ambient_light_energy *= lerpf(0.94, 0.86, day_f)
	Decor.set_level(lerpf(1.0, 0.10, _dark))
	aurora_fill_light.light_color = Color(0.25, 1.0, 0.62)
	aurora_fill_light.light_energy = 0.11 * a * night_f * (1.0 - s)
	# On the web it stays on at zero energy: hiding it by day would need a second set of shaders,
	# which costs far more loading time than the light itself costs to draw.
	aurora_fill_light.visible = GameState.is_web or aurora_fill_light.light_energy > 0.01

	env_res.fog_density = lerpf(lerpf(0.0016, 0.00125, day_f), lerpf(0.020, 0.017, day_f), s * s)
	env_res.fog_light_color = hor_col.lerp(Color(0.045, 0.065, 0.10).lerp(Color(0.66, 0.73, 0.82), day_f), s)
	# Never exactly zero: that switches every material to another shader and stalls the game at dusk.
	env_res.fog_sun_scatter = maxf(0.002, 0.20 * day_f * (1.0 - s))
	env_res.volumetric_fog_density = lerpf(lerpf(0.004, 0.0006, day_f), lerpf(0.020, 0.014, day_f), s)
	env_res.volumetric_fog_albedo = Color(0.20, 0.30, 0.45).lerp(Color(0.80, 0.86, 0.94), day_f)

	if _cave_k > 0.0: # below the mountains: no sun, and the air is the colour of what glows there
		var k := _cave_k
		sun_light.light_energy = lerpf(sun_light.light_energy, 0.0015, k)
		aurora_fill_light.light_energy *= 1.0 - k
		env_res.ambient_light_color = env_res.ambient_light_color.lerp(_cave_look[4], k)
		env_res.ambient_light_energy = lerpf(env_res.ambient_light_energy, 0.20, k)
		env_res.fog_light_color = env_res.fog_light_color.lerp(_cave_look[3], k)
		env_res.fog_density = lerpf(env_res.fog_density, 0.014, k)
		env_res.fog_sun_scatter = lerpf(env_res.fog_sun_scatter, 0.002, k)
		env_res.tonemap_exposure = lerpf(env_res.tonemap_exposure, 1.2, k)
		env_res.volumetric_fog_density = lerpf(env_res.volumetric_fog_density, 0.004, k)
	env_res.background_energy_multiplier = 1.0 - smoothstep(0.5, 0.95, _cave_k)
	snow_particles.visible = _cave_k < 0.4
	if ground_drift_particles:
		ground_drift_particles.visible = _cave_k < 0.4

	# Snowfall & Ground Drift intensify smoothly from Calm -> Snowing -> Raging Blizzard!
	snow_pm.direction = Vector3(lerpf(-0.18, -2.5, s), -1.0, lerpf(0.08, 0.65, s)).normalized()
	snow_pm.initial_velocity_min = lerpf(2.2, 16.5, s)
	snow_pm.initial_velocity_max = lerpf(4.4, 27.0, s)
	snow_particles.amount_ratio = clampf(0.04 + s * 0.96, 0.04, 1.0)
	if ground_drift_particles:
		ground_drift_particles.amount_ratio = clampf(0.12 + s * 0.88, 0.12, 1.0)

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

	# Trigger avalanches in the dramatic Alpine Mountain Pass canyon (z between -1050 and -1730)
	if GameState.phase != GameState.Phase.PLAYING or not cruiser:
		return
	if cruiser.global_position.z < -1050.0 and cruiser.global_position.z > -1730.0 and not is_on_frozen_lake(cruiser.global_position.x, cruiser.global_position.z):
		_avalanche_cooldown -= delta
		if _avalanche_cooldown <= 0.0 and _avalanche_active_timer <= 0.0:
			_trigger_avalanche()
			_avalanche_cooldown = randf_range(34.0, 52.0)

func _prepare_avalanche_assets() -> void:
	# Shared by every boulder and made during loading, so an avalanche does not stall the game.
	_boulder_mesh = SphereMesh.new()
	_boulder_mesh.radius = 1.0
	_boulder_mesh.height = 1.75
	_boulder_mesh.radial_segments = 14
	_boulder_mesh.rings = 8
	_boulder_cloud_process = Scenery.particle_material()
	_boulder_cloud_process.spread = 45.0
	_boulder_cloud_process.initial_velocity_min = 1.5
	_boulder_cloud_process.initial_velocity_max = 4.0
	_boulder_cloud_process.scale_min = 2.0
	_boulder_cloud_process.scale_max = 4.2
	_boulder_cloud_process.color = Color(0.95, 0.98, 1.0, 0.72)
	var qmat := StandardMaterial3D.new()
	qmat.albedo_texture = load("res://assets/textures/smoke_puff.png")
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_boulder_cloud_quad = QuadMesh.new()
	_boulder_cloud_quad.size = Vector2(2.2, 2.2)
	_boulder_cloud_quad.material = qmat

func _trigger_avalanche() -> void:
	_avalanche_active_timer = 7.5
	_avalanche_hit_this_wave = false
	GameState.active_avalanche = true
	GameState.avalanche_warning.emit(true)
	AudioManager.play_sfx("avalanche", -1.5)
	GameState.notify("ระวังหิมะถล่มจากไหล่เขา!! เร่งเครื่องหรือหักหลบก้อนน้ำแข็ง!", "danger")

	var side := -1.0 if randf() < 0.5 else 1.0
	var base_z := cruiser.global_position.z - randf_range(22.0, 48.0)

	# Spawn 8 tumbling ice & snow boulders cascading down the mountain slope!
	for k in range(8):
		var b_node := Node3D.new()
		var rad := randf_range(1.6, 3.1)
		var mi := MeshInstance3D.new()
		mi.mesh = _boulder_mesh
		mi.scale = Vector3.ONE * rad
		mi.material_override = _mat_ice_boulder
		b_node.add_child(mi)

		# Billowing white snow cloud trailing each avalanche boulder
		var cloud := GPUParticles3D.new()
		cloud.amount = 24
		cloud.lifetime = 0.9
		cloud.process_material = _boulder_cloud_process
		cloud.draw_pass_1 = _boulder_cloud_quad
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

func make_warm_up_samples(track_material: Material) -> Node3D:
	# One of everything that normally appears for the first time in the middle of play.
	# See Main._warm_up_rest().
	var root := Node3D.new()
	add_child(root)
	var ice := MeshInstance3D.new()
	ice.mesh = _boulder_mesh
	ice.material_override = _mat_ice_boulder
	root.add_child(ice)
	var cloud := GPUParticles3D.new()
	cloud.amount = 4
	cloud.lifetime = 0.9
	cloud.preprocess = 0.5
	cloud.process_material = _boulder_cloud_process
	cloud.draw_pass_1 = _boulder_cloud_quad
	root.add_child(cloud)
	var orb := MeshInstance3D.new()
	orb.mesh = _boulder_mesh
	orb.material_override = _make_flare_material()
	root.add_child(orb)
	var track := MeshInstance3D.new()
	track.mesh = _boulder_mesh
	track.material_override = track_material
	root.add_child(track)
	for w in Weapons.ORDER:
		root.add_child(Weapons.make_model(w))
	return root
