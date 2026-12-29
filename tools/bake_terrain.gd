extends SceneTree
# Bakes the terrain meshes and lighting map used by the game.
#
#   godot --headless --path . -s res://tools/bake_terrain.gd
#   godot --headless --path . --import
#
# Run it after changing get_terrain_height(), lakes, crevasses or the corridor in antarctic_world.gd.
# Fine spacing where people drive and walk, coarser out on the mountains.

const MAP_SIZE := Vector2i(336, 1472)

var world # untyped: autoloads are not ready when this script is compiled

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	world = load("res://scripts/antarctic_world.gd").new()
	world.setup_terrain_functions()
	DirAccess.make_dir_recursive_absolute("res://assets/terrain")
	var t := Time.get_ticks_msec()
	var heightmap_only := OS.get_cmdline_user_args().has("--heightmap-only")
	_bake_map(heightmap_only)
	print("lighting + height map: %d ms" % (Time.get_ticks_msec() - t))
	if not heightmap_only:
		var tris := 0
		for c in range(world.TERRAIN_CHUNKS):
			tris += _bake_chunk(c)
		_bake_rock()
		print("terrain: %d triangles before LOD" % tris)
	world.free()
	quit()

func _columns() -> PackedFloat32Array:
	var xs := PackedFloat32Array()
	var x := 0.0
	while x < world.TERRAIN_X_HALF:
		xs.append(x)
		x += 3.8 if x < 80.0 else (7.0 if x < 170.0 else 12.0)
	xs.append(world.TERRAIN_X_HALF)
	var out := PackedFloat32Array()
	for i in range(xs.size() - 1, 0, -1):
		out.append(-xs[i])
	out.append_array(xs)
	return out

func _bake_chunk(c: int) -> int:
	var xs := _columns()
	var length: float = (world.TERRAIN_Z_NORTH - world.TERRAIN_Z_SOUTH) / world.TERRAIN_CHUNKS
	var z0: float = world.TERRAIN_Z_NORTH - c * length
	var rows := int(ceil(length / 4.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var w := xs.size()
	# Rows -1 and rows+1 are skirts that hide cracks between neighbouring levels of detail.
	for r in range(-1, rows + 2):
		var z := z0 - length * clampf(float(r) / rows, 0.0, 1.0)
		var drop := 7.0 if (r < 0 or r > rows) else 0.0
		for x in xs:
			st.set_color(world.get_terrain_masks(x, z))
			var e := 1.5
			var n := Vector3(world.get_terrain_mesh_height(x - e, z) - world.get_terrain_mesh_height(x + e, z), 2.0 * e, world.get_terrain_mesh_height(x, z - e) - world.get_terrain_mesh_height(x, z + e))
			st.set_normal(n.normalized())
			st.add_vertex(Vector3(x, world.get_terrain_mesh_height(x, z) - drop, z))
	for r in range(rows + 2):
		for i in range(w - 1):
			var a := r * w + i
			for k in [a, a + w, a + 1, a + 1, a + w, a + w + 1]:
				st.add_index(k)
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	im.generate_lods(60.0, 60.0, [])
	ResourceSaver.save(im.get_mesh(), "res://assets/terrain/chunk_%02d.res" % c, ResourceSaver.FLAG_COMPRESS)
	return (rows + 2) * (w - 1) * 2

func _bake_rock() -> void:
	# The scanned boulder has 66k triangles; the game uses a light version with the same normal map.
	var src: Node = load("res://assets/models/boulder_01/boulder_01.gltf").instantiate()
	var mesh: Mesh = src.find_children("*", "MeshInstance3D", true, false)[0].mesh
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(0))
	im.generate_lods(60.0, 60.0, [])
	var pick := PackedInt32Array()
	for l in range(im.get_surface_lod_count(0)):
		pick = im.get_surface_lod_indices(0, l)
		if pick.size() / 3 < 700:
			break
	var arrays := mesh.surface_get_arrays(0)
	arrays[Mesh.ARRAY_INDEX] = pick
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.deindex() # drops the vertices this level does not use
	st.index()
	ResourceSaver.save(st.commit(), "res://assets/terrain/rock.res", ResourceSaver.FLAG_COMPRESS)
	print("rock: %d triangles" % (pick.size() / 3))
	src.free()

func _bake_map(heightmap_only: bool = false) -> void:
	# 224x960 (~3m spacing, finer than the 3.8x4.0m visual terrain mesh) keeps heightmap.res compact (~390 KB) while O(1) fast.
	var hx := 224
	var hz := 960
	var hstep := Vector2(world.TERRAIN_X_HALF * 2.0 / hx, (world.TERRAIN_Z_NORTH - world.TERRAIN_Z_SOUTH) / hz)
	var hb := PackedByteArray()
	hb.resize(hx * hz * 2)
	var h_min := INF
	var h_max := -INF
	var inv_span: float = 65535.0 / world.HMAP_SPAN
	for iz in range(hz):
		var z: float = world.TERRAIN_Z_SOUTH + (iz + 0.5) * hstep.y
		for ix in range(hx):
			var hv: float = world.get_terrain_height_exact(-world.TERRAIN_X_HALF + (ix + 0.5) * hstep.x, z)
			h_min = minf(h_min, hv)
			h_max = maxf(h_max, hv)
			var q := clampi(int(round((hv - world.HMAP_MIN) * inv_span)), 0, 65535)
			var o := (iz * hx + ix) << 1
			hb[o] = q >> 8
			hb[o + 1] = q & 255
	var hsave := Image.create_from_data(hx, hz, false, Image.FORMAT_RG8, hb)
	ResourceSaver.save(hsave, "res://assets/terrain/heightmap.res", ResourceSaver.FLAG_COMPRESS)
	print("heightmap.res %dx%d range: [%.2f, %.2f] (bounds [%.1f, %.1f])" % [hx, hz, h_min, h_max, world.HMAP_MIN, world.HMAP_MIN + world.HMAP_SPAN])
	if heightmap_only:
		return
	var sx := MAP_SIZE.x
	var sz := MAP_SIZE.y
	var step := Vector2(world.TERRAIN_X_HALF * 2.0 / sx, (world.TERRAIN_Z_NORTH - world.TERRAIN_Z_SOUTH) / sz)
	var h := PackedFloat32Array()
	h.resize(sx * sz)
	for iz in range(sz):
		var z: float = world.TERRAIN_Z_SOUTH + (iz + 0.5) * step.y
		for ix in range(sx):
			h[iz * sx + ix] = world.get_terrain_height_exact(-world.TERRAIN_X_HALF + (ix + 0.5) * step.x, z)
	# Openness: how high a point sits compared with its surroundings, at two scales.
	var near := _blur(h, sx, sz, 3)
	var far := _blur(h, sx, sz, 10)
	var img := Image.create(sx, sz, false, Image.FORMAT_RGB8)
	for iz in range(sz):
		for ix in range(sx):
			var i := iz * sx + ix
			var dx := (h[iz * sx + mini(ix + 1, sx - 1)] - h[iz * sx + maxi(ix - 1, 0)]) / (2.0 * step.x)
			var dz := (h[mini(iz + 1, sz - 1) * sx + ix] - h[maxi(iz - 1, 0) * sx + ix]) / (2.0 * step.y)
			var n := Vector3(-dx, 1.0, -dz).normalized()
			var open := 0.5 + (h[i] - near[i]) * 0.55 + (h[i] - far[i]) * 0.05
			img.set_pixel(ix, iz, Color(n.x * 0.5 + 0.5, n.z * 0.5 + 0.5, clampf(open, 0.0, 1.0)))
	img.save_png("res://assets/terrain/macro_map.png")

func _blur(src: PackedFloat32Array, sx: int, sz: int, r: int) -> PackedFloat32Array:
	var tmp := src.duplicate()
	var out := src.duplicate()
	for iz in range(sz):
		var sum := 0.0
		for k in range(-r, r + 1):
			sum += src[iz * sx + clampi(k, 0, sx - 1)]
		for ix in range(sx):
			tmp[iz * sx + ix] = sum / (2 * r + 1)
			sum += src[iz * sx + mini(ix + r + 1, sx - 1)] - src[iz * sx + maxi(ix - r, 0)]
	for ix in range(sx):
		var sum := 0.0
		for k in range(-r, r + 1):
			sum += tmp[clampi(k, 0, sz - 1) * sx + ix]
		for iz in range(sz):
			out[iz * sx + ix] = sum / (2 * r + 1)
			sum += tmp[mini(iz + r + 1, sz - 1) * sx + ix] - tmp[maxi(iz - r, 0) * sx + ix]
	return out
