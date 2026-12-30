class_name Scenery
extends RefCounted
# Builders for static scenery, plus the mesh merging that keeps draw calls low.

static var _fx_noise: Texture2D

static func fx_noise() -> Texture2D:
	if _fx_noise == null:
		_fx_noise = load("res://assets/textures/fx_noise.png")
	return _fx_noise

static func particle_material() -> ParticleProcessMaterial:
	# No GPUParticlesAttractor3D nodes in this world. Keep gravity and wind,
	# but don't generate the unused attractor force path for each emitter.
	var material := ParticleProcessMaterial.new()
	material.attractor_interaction_enabled = false
	return material

static func shader_material(path: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("fx_noise", fx_noise())
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

# ------------------------------------------------------------------ merging
static func collect_meshes(node: Node, skip: Array, out: Array[MeshInstance3D]) -> void:
	if skip.has(node):
		return
	if node is MeshInstance3D and node.mesh:
		out.append(node)
	for c in node.get_children():
		collect_meshes(c, skip, out)

static func merge(parent: Node3D, meshes: Array[MeshInstance3D], merged_name: String, visible_to: float = 0.0, shadows: bool = true) -> Node3D:
	# Replaces many small meshes with one mesh per material. `meshes` must sit below `parent`.
	var by_material: Dictionary = {}
	for mi in meshes:
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != parent:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		for s in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.material_override
			if mat == null:
				mat = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if not by_material.has(mat):
				by_material[mat] = []
			var part: Mesh = mi.mesh
			var part_surface := s
			if part is ArrayMesh and part.surface_get_array_index_len(s) == 0:
				# SurfaceTool drops unindexed parts once an indexed one joins the same mesh.
				var ix := SurfaceTool.new()
				ix.create_from(part, s)
				ix.index()
				part = ix.commit()
				part_surface = 0
			by_material[mat].append([part, part_surface, xf])
	var root := Node3D.new()
	root.name = merged_name
	parent.add_child(root)
	for mat in by_material:
		var st := SurfaceTool.new()
		for part in by_material[mat]:
			st.append_from(part[0], part[1], part[2])
		var inst := MeshInstance3D.new()
		inst.mesh = st.commit()
		inst.material_override = mat
		inst.visibility_range_end = visible_to
		if not shadows:
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(inst)
	for mi in meshes:
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	return root

static func merge_below(parent: Node3D, skip: Array = [], merged_name: String = "Merged", visible_to: float = 0.0, shadows: bool = true) -> Node3D:
	var list: Array[MeshInstance3D] = []
	collect_meshes(parent, skip, list)
	return merge(parent, list, merged_name, visible_to, shadows)

# ------------------------------------------------------------------ meshes
static var _slab_sign: PackedVector3Array
static var _slab_inset: PackedVector3Array
static var _slab_index: PackedInt32Array
static var _slabs: Dictionary = {}

static func slab(size: Vector3, bevel: float = -1.0) -> Mesh:
	# A box whose edges are rounded by shading: as few corners as an ordinary box, but every edge catches the light.
	var least := minf(size.x, minf(size.y, size.z))
	if bevel < 0.0:
		bevel = clampf(least * 0.22, 0.0015, 0.014)
	bevel = minf(bevel, least * 0.45)
	var key := Vector4(size.x, size.y, size.z, bevel)
	if _slabs.has(key):
		return _slabs[key]
	if _slab_index.is_empty():
		_prepare_slab()
	var v := PackedVector3Array()
	v.resize(24)
	var half := size * 0.5
	for i in range(24):
		v[i] = _slab_sign[i] * (half - _slab_inset[i] * bevel)
	var n := PackedVector3Array()
	n.resize(24)
	for i in range(24):
		n[i] = _slab_sign[i] * (Vector3.ONE - _slab_inset[i])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_INDEX] = _slab_index
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_slabs[key] = m
	return m

static func forget_slabs() -> void:
	_slabs.clear()

static func _prepare_slab() -> void:
	for axis in range(3):
		for s: float in [-1.0, 1.0]:
			for u: float in [-1.0, 1.0]:
				for w: float in [-1.0, 1.0]:
					var g := Vector3.ZERO
					g[axis] = s
					g[(axis + 1) % 3] = u
					g[(axis + 2) % 3] = w
					var inset := Vector3.ONE
					inset[axis] = 0.0
					_slab_sign.append(g)
					_slab_inset.append(inset)
	var at := func(i: int) -> Vector3: return _slab_sign[i] * (Vector3.ONE - _slab_inset[i] * 0.2)
	var tri := func(i: int, j: int, k: int) -> void:
		var p: Vector3 = at.call(i)
		var q: Vector3 = at.call(j)
		var r: Vector3 = at.call(k)
		if (q - p).cross(r - p).dot(p + q + r) > 0.0: # Godot draws clockwise faces
			_slab_index.append_array([i, k, j])
		else:
			_slab_index.append_array([i, j, k])
	var find := func(axis: int, g: Vector3) -> int:
		for i in range(axis * 8, axis * 8 + 8):
			if _slab_sign[i] == g:
				return i
		return -1
	for f in range(6):
		tri.call(f * 4, f * 4 + 1, f * 4 + 2)
		tri.call(f * 4 + 1, f * 4 + 3, f * 4 + 2)
	for axis in range(3): # the edge strips running along each axis
		var b := (axis + 1) % 3
		var c := (axis + 2) % 3
		for s: float in [-1.0, 1.0]:
			for t: float in [-1.0, 1.0]:
				var lo := Vector3.ZERO
				lo[axis] = -1.0
				lo[b] = s
				lo[c] = t
				var hi := lo
				hi[axis] = 1.0
				tri.call(find.call(b, lo), find.call(c, lo), find.call(b, hi))
				tri.call(find.call(c, lo), find.call(c, hi), find.call(b, hi))
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var g := Vector3(x, y, z)
				tri.call(find.call(0, g), find.call(1, g), find.call(2, g))

static func snow_blanket(size: Vector2, thickness: float, seed_v: int, overhang: float = 0.18) -> ArrayMesh:
	# A soft, uneven layer of snow for roofs and ledges, sagging over the edges.
	var nx := clampi(int(size.x / 0.9), 4, 18)
	var nz := clampi(int(size.y / 0.9), 4, 18)
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 0.22
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var w := size + Vector2.ONE * overhang * 2.0
	for iz in range(nz + 3):
		for ix in range(nx + 3):
			var u := clampf(float(ix - 1) / nx, 0.0, 1.0)
			var v := clampf(float(iz - 1) / nz, 0.0, 1.0)
			var rim := ix == 0 or iz == 0 or ix == nx + 2 or iz == nz + 2
			var x := (u - 0.5) * w.x
			var z := (v - 0.5) * w.y
			var edge := minf(minf(u, 1.0 - u) * w.x, minf(v, 1.0 - v) * w.y)
			var h := thickness * (0.55 + 0.45 * smoothstep(0.0, 1.1, edge)) * (1.0 + 0.55 * noise.get_noise_2d(x, z))
			if rim:
				h = -0.10 - 0.16 * absf(noise.get_noise_2d(x * 3.0, z * 3.0 + 40.0))
			st.add_vertex(Vector3(x, h, z))
	var row := nx + 3
	for iz in range(nz + 2):
		for ix in range(nx + 2):
			var i := iz * row + ix
			for k in [i, i + 1, i + row, i + 1, i + row + 1, i + row]:
				st.add_index(k)
	st.generate_normals()
	return st.commit()

static func snow_drift(length: float, height: float, depth: float, seed_v: int) -> ArrayMesh:
	# Wedge of wind-packed snow lying against a wall. The wall is at z = 0; the drift tapers towards +z.
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.frequency = 0.16
	var nx := clampi(int(length / 0.9), 4, 24)
	var nz := 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for iz in range(nz + 1):
		for ix in range(nx + 1):
			var u := float(ix) / nx
			var v := float(iz) / nz
			var ends := smoothstep(0.0, 0.22, u) * smoothstep(1.0, 0.78, u)
			var top := height * ends * (0.75 + 0.6 * noise.get_noise_1d(u * length))
			var reach := depth * (0.35 + 0.65 * ends) * (1.0 + 0.35 * noise.get_noise_1d(u * length + 60.0))
			st.add_vertex(Vector3((u - 0.5) * length, top * pow(1.0 - v, 1.7) - 0.10 * v - 0.02, v * reach))
	for iz in range(nz):
		for ix in range(nx):
			var i := iz * (nx + 1) + ix
			for k in [i, i + 1, i + nx + 1, i + 1, i + nx + 2, i + nx + 1]:
				st.add_index(k)
	st.generate_normals()
	return st.commit()

static func ice_cluster(seed_v: int) -> ArrayMesh:
	# Broken seracs: a few leaning, faceted blocks. Unit height; the base is at y = 0.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for b in range(rng.randi_range(4, 6)):
		var main := b == 0
		var h := 1.0 if main else rng.randf_range(0.25, 0.70)
		var r := (0.30 if main else rng.randf_range(0.14, 0.26))
		var ang := rng.randf() * TAU
		var off := Vector3.ZERO if main else Vector3(cos(ang), 0, sin(ang)) * rng.randf_range(0.26, 0.55)
		var lean := Vector3(rng.randf_range(-0.16, 0.16), 0, rng.randf_range(-0.16, 0.16)) + off * 0.35
		var sides := rng.randi_range(5, 7)
		var rings: Array[PackedVector3Array] = []
		var cut := Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.7, 0.7))
		for lv in range(3):
			var t: float = [0.0, 0.55, 1.0][lv]
			var ring := PackedVector3Array()
			for s in range(sides):
				var a := (float(s) + rng.randf_range(-0.22, 0.22)) / sides * TAU
				var rr: float = r * [1.25, 1.0, 0.62][lv] * rng.randf_range(0.82, 1.15)
				var q := Vector3(cos(a) * rr, h * t, sin(a) * rr)
				if lv == 2:
					q.y += (q.x * cut.x + q.z * cut.z) * 1.1 # slanted break on top
				ring.append(q + off + lean * t * h + Vector3(0, -0.08 if lv == 0 else 0.0, 0))
			rings.append(ring)
		for lv in range(2):
			for s in range(sides):
				var s2 := (s + 1) % sides
				for q in [rings[lv][s], rings[lv + 1][s], rings[lv][s2], rings[lv][s2], rings[lv + 1][s], rings[lv + 1][s2]]:
					st.add_vertex(q)
		var top := Vector3.ZERO
		for q in rings[2]:
			top += q / sides
		for s in range(sides):
			for q in [rings[2][s], top, rings[2][(s + 1) % sides]]:
				st.add_vertex(q)
	st.generate_normals()
	return st.commit()

static func lattice_mast(height: float, base_w: float, top_w: float) -> ArrayMesh:
	# Triangulated steel mast built from thin bars, one mesh.
	var st := SurfaceTool.new()
	var bar := BoxMesh.new()
	bar.size = Vector3.ONE
	var add := func(a: Vector3, b: Vector3, w: float):
		var d := b - a
		var y := d.normalized()
		var x := y.cross(Vector3(0.31, 0.17, 0.93)).normalized()
		st.append_from(bar, 0, Transform3D(Basis(x * w, d, x.cross(y) * w), (a + b) * 0.5))
	var levels := int(height / maxf(1.1, base_w * 1.3))
	var corner := func(k: int, t: float) -> Vector3:
		var w := lerpf(base_w, top_w, t) * 0.58
		var a := TAU * k / 3.0 + 0.4
		return Vector3(cos(a) * w, height * t, sin(a) * w)
	for k in range(3):
		add.call(corner.call(k, 0.0), corner.call(k, 1.0), 0.09)
	for l in range(levels):
		var t0 := float(l) / levels
		var t1 := float(l + 1) / levels
		for k in range(3):
			add.call(corner.call(k, t1), corner.call((k + 1) % 3, t1), 0.05)
			add.call(corner.call(k if l % 2 == 0 else (k + 1) % 3, t0), corner.call((k + 1) % 3 if l % 2 == 0 else k, t1), 0.045)
	return st.commit()

static func dish(radius: float) -> ArrayMesh:
	# Parabolic antenna facing +Z, with a feed horn.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 20
	for side in [1.0, -1.0]:
		for r in range(4):
			for s in range(segs):
				var q: Array[Vector3] = []
				for c in [[r, s], [r + 1, s], [r, s + 1], [r + 1, s + 1]]:
					var rr: float = radius * c[0] / 4.0
					var a: float = TAU * c[1] / segs
					q.append(Vector3(cos(a) * rr, sin(a) * rr, rr * rr / radius * 0.42 - (0.04 if side < 0.0 else 0.0)))
				var order := [0, 2, 1, 1, 2, 3] if side > 0.0 else [0, 1, 2, 1, 3, 2]
				for i in order:
					st.add_vertex(q[i])
	st.generate_normals()
	var mesh := st.commit()
	return mesh
