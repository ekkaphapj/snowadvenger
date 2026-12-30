extends SceneTree
# Last step of the caves: turns what sculpt.py made into resources, and opens the snow above each entrance.
#   godot --headless --path . -s res://tools/caves/pack.gd -- <folder> crystal city hive
# The three terrain chunks with an entrance must be fresh from tools/bake_terrain.gd when this runs.

var _dir: String
var _raw: PackedByteArray

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0]
	var w = load("res://scripts/antarctic_world.gd").new()
	w.setup_terrain_functions()
	w._load_heightmap()
	DirAccess.make_dir_recursive_absolute("res://assets/caves")
	for n in args.slice(1):
		_pack(n, w)
	w.free()
	quit()

func _part(at: Array) -> PackedByteArray:
	return _raw.slice(int(at[0]), int(at[0]) + int(at[1]))

func _v3(at: Array) -> PackedVector3Array:
	return _part(at).to_vector3_array()

func _colors(at: Array) -> PackedColorArray:
	return _part(at).to_color_array()

func _pack(n: String, w) -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_dir.path_join(n + ".json")))
	_raw = FileAccess.get_file_as_bytes(_dir.path_join(n + ".dat"))
	var out := Resource.new()
	var parts: Array = []
	var tris := 0
	for s in d["surfaces"]:
		var a: Array = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _v3(s["v"])
		a[Mesh.ARRAY_NORMAL] = _v3(s["n"])
		a[Mesh.ARRAY_COLOR] = _colors(s["c"])
		a[Mesh.ARRAY_INDEX] = _part(s["i"]).to_int32_array()
		tris += a[Mesh.ARRAY_INDEX].size() / 3
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		parts.append([s["mat"], m])
	parts.append(["snow", _open_snow(d, w)])
	out.set_meta("parts", parts)
	for k in ["origin", "side", "grid", "zones", "lamps", "poi", "pools", "nav", "edges"]:
		out.set_meta(k, d[k])
	var nx := int(d["grid"][3])
	var nz := int(d["grid"][4])
	for k in ["floor", "ceil", "walk"]:
		var img := Image.create_from_data(nx, nz, false, Image.FORMAT_RF, _part(d[k]))
		img.convert(Image.FORMAT_RH)
		out.set_meta(k, img)
	out.set_meta("zone", _part(d["zone"]))
	ResourceSaver.save(out, "res://assets/caves/%s.res" % n, ResourceSaver.FLAG_COMPRESS)
	print("T cave %s: %d parts, %d triangles" % [n, parts.size(), tris])

func _open_snow(d: Dictionary, w) -> ArrayMesh:
	var o := Vector3(d["origin"][0], d["origin"][1], d["origin"][2])
	var side: float = d["side"]
	var g: Array = d["grid"]
	var c: float = g[2]
	var nx := int(g[3])
	var nz := int(g[4])
	var hole := _part(d["hole"])
	var len_: float = (w.TERRAIN_Z_NORTH - w.TERRAIN_Z_SOUTH) / w.TERRAIN_CHUNKS
	var path := "res://assets/terrain/chunk_%02d.res" % int((w.TERRAIN_Z_NORTH - o.z) / len_)
	var mesh: ArrayMesh = load(path)
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var spots := PackedVector2Array()
	for iz in range(nz):
		for ix in range(nx):
			if hole[iz * nx + ix]:
				var p := Vector2(o.x + side * (float(g[0]) + ix * c), o.z + float(g[1]) + iz * c)
				for q in [Vector2(0, 0), Vector2(c, 0), Vector2(-c, 0), Vector2(0, c), Vector2(0, -c)]:
					spots.append(p + q)
	var keep := PackedInt32Array()
	var gone: Array = []
	for i in range(0, idx.size(), 3):
		var t := [Vector2(v[idx[i]].x, v[idx[i]].z), Vector2(v[idx[i + 1]].x, v[idx[i + 1]].z), Vector2(v[idx[i + 2]].x, v[idx[i + 2]].z)]
		var hit := false
		if minf(t[0].distance_to(o_2(o)), t[1].distance_to(o_2(o))) < 45.0:
			for s in spots:
				if Geometry2D.point_is_inside_triangle(s, t[0], t[1], t[2]):
					hit = true
					break
		if hit:
			gone.append(t)
		else:
			keep.append_array([idx[i], idx[i + 1], idx[i + 2]])
	a[Mesh.ARRAY_INDEX] = keep
	for k in [Mesh.ARRAY_TANGENT]:
		a[k] = null
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	im.generate_lods(60.0, 60.0, [])
	ResourceSaver.save(im.get_mesh(), path, ResourceSaver.FLAG_COMPRESS)
	# a finer piece of snow between the opening and the triangles that are left
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var made := 0
	var low := _part(d["floor"]).to_float32_array()
	for iz in range(-6, nz + 6):
		for ix in range(-14, 60):
			var open := 0
			var on := false
			var q: Array = []
			var down: Array = []
			for k in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var jx: int = ix + k.x
				var jz: int = iz + k.y
				var p := Vector2(o.x + side * (float(g[0]) + jx * c), o.z + float(g[1]) + jz * c)
				q.append(p)
				if jx >= 0 and jx < nx and jz >= 0 and jz < nz and hole[jz * nx + jx]:
					open += 1
					down.append(low[jz * nx + jx] if w.get_terrain_height(p.x, p.y) - o.y - low[jz * nx + jx] < 0.55 else INF)
				else:
					down.append(INF)
			if open == 4 and down.has(INF): # the first steps down are still snow
				continue
			for t in gone:
				for p in q:
					on = on or Geometry2D.point_is_inside_triangle(p, t[0], t[1], t[2])
				if on:
					break
			if not on and open == 0:
				continue
			made += 1
			for k in ([0, 1, 2, 1, 3, 2] if side > 0.0 else [0, 2, 1, 1, 2, 3]):
				var p: Vector2 = q[k]
				var m: Color = w.get_terrain_masks(p.x, p.y)
				st.set_color(Color(m.r, m.g, m.b, 1.0))
				st.add_vertex(Vector3(p.x - o.x, minf(w.get_terrain_height(p.x, p.y) - o.y, down[k] + 0.03) + 0.05, p.y - o.z))
	st.index()
	st.generate_normals()
	print("T   %s: %d triangles of snow taken away, %d fine squares put in" % [path, gone.size(), made])
	return st.commit()

func o_2(o: Vector3) -> Vector2:
	return Vector2(o.x, o.z)
