class_name Station
extends RefCounted
## What stands in the rooms of the research centre: windows on the ice, birch desks, expedition crates, laboratory benches.
## Everything takes the same floor space as the plain pieces it replaced, so nobody's way is blocked.

static func _group(b: Building, at: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.rotation_degrees.y = yaw
	b.interior.add_child(n)
	return n

static func _solid(b: Building, size: Vector3, at: Vector3, yaw: float) -> void:
	var turned := absf(fmod(absf(yaw), 180.0) - 90.0) < 45.0
	b.solid(Vector3(size.z, size.y, size.x) if turned else size, at + Vector3(0, size.y * 0.5, 0))

# ------------------------------------------------------------------ the building itself
## A pane that shows the country outside. `inward`: the way into the room. Deep insulated frame with a birch sill.
static func window(b: Building, c: Vector3, inward: Vector3, w: float, h: float, framed: bool, on: Node3D = null) -> void:
	var n := Node3D.new()
	n.position = c
	n.rotation_degrees.y = rad_to_deg(atan2(inward.x, inward.z))
	(on if on else b.interior).add_child(n)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var x := w * 0.5
	var y := h * 0.5
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-x, y, 0), Vector3(x, y, 0), Vector3(x, -y, 0), Vector3(-x, -y, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var pane := ArrayMesh.new()
	pane.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	Decor._put(n, pane, Vector3(0, 0, 0.012), Decor.mat("outside"))
	if not framed:
		return
	for s: float in [-1.0, 1.0]:
		Decor.box(n, Vector3(0.10, h + 0.20, 0.13), Vector3(s * (x + 0.05), 0, 0.065), "white")
		Decor.box(n, Vector3(w + 0.20, 0.10, 0.13), Vector3(0, s * (y + 0.05), 0.065), "white")
		Decor.box(n, Vector3(0.025, h, 0.035), Vector3(s * (x - 0.012), 0, 0.03), "dark")
		Decor.box(n, Vector3(w, 0.025, 0.035), Vector3(0, s * (y - 0.012), 0.03), "dark")
	Decor.box(n, Vector3(w + 0.34, 0.035, 0.20), Vector3(0, -y - 0.115, 0.10), "birch")
	Decor.box(n, Vector3(w + 0.10, 0.075, 0.085), Vector3(0, y + 0.02, 0.165), "fjord") # a rolled-up blind
	Decor.box(n, Vector3(0.03, 0.11, 0.03), Vector3(x + 0.045, -0.1, 0.14), "steel")

static func ceiling_light(b: Building, at: Vector3, along_x: bool = true) -> void:
	var n := _group(b, at, 0.0 if along_x else 90.0)
	Decor.box(n, Vector3(1.52, 0.06, 0.34), Vector3(0, 0.0, 0), "white")
	Decor.box(n, Vector3(1.42, 0.02, 0.24), Vector3(0, -0.026, 0), "led")

## Thin birch laths under the ceiling, with light between them.
static func raft(b: Building, at: Vector3, w: float, l: float) -> void:
	var p := b.interior
	var k := int(w / 0.16)
	for i in range(k):
		Decor.box(p, Vector3(0.05, 0.10, l), at + Vector3((i - (k - 1) * 0.5) * 0.16, 0, 0), "birch")
	for z: float in [-0.36, 0.36]:
		Decor.box(p, Vector3(w, 0.04, 0.05), at + Vector3(0, 0.06, l * z), "dark")

static func pendant(b: Building, at: Vector3, col: String) -> void:
	Decor.gear(b.interior, "pendant", at, Vector3.ZERO, {"seat": col})

static func pennants(b: Building, a: Vector3, z: Vector3, n: int) -> void:
	# Little flags on a line across the room, one for every nation that has wintered here.
	var p := b.interior
	var last := a
	var yaw := rad_to_deg(atan2(z.x - a.x, z.z - a.z)) + 90.0
	for i in range(1, n + 1):
		var t := float(i) / n
		var q := a.lerp(z, t) - Vector3(0, sin(t * PI) * 0.28, 0)
		var c := Decor.cyl(p, 0.006, last.distance_to(q), (last + q) * 0.5, "cream", Vector3.ZERO, 4)
		c.basis = Basis(Quaternion(Vector3.UP, (q - last).normalized()))
		var m := (last + q) * 0.5 - Vector3(0, 0.09, 0)
		Decor.box(p, Vector3(0.24, 0.16, 0.006), m, ["ember", "white", "fjord", "gold", "green", "red"][i % 6], Vector3(0, yaw, 0))
		if i % 3 == 0:
			Decor.box(p, Vector3(0.242, 0.045, 0.008), m, "white", Vector3(0, yaw, 0))
		elif i % 3 == 1:
			Decor.box(p, Vector3(0.05, 0.162, 0.008), m, ["fjord", "red"][i % 2], Vector3(0, yaw, 0))
		last = q

# ------------------------------------------------------------------ furniture
static func table(b: Building, at: Vector3, l: float, w: float) -> void:
	var p := b.interior
	Decor.box(p, Vector3(l, 0.040, w), at + Vector3(0, 0.755, 0), "birch")
	Decor.box(p, Vector3(l - 0.03, 0.030, w - 0.03), at + Vector3(0, 0.722, 0), "white")
	for x: float in [-1.0, 0.0, 1.0]:
		var q := at + Vector3(x * (l * 0.5 - 0.45), 0, 0)
		Decor.box(p, Vector3(0.07, 0.05, w - 0.16), q + Vector3(0, 0.685, 0), "steel")
		for s: float in [-1.0, 1.0]:
			Decor.cyl(p, 0.022, 0.70, q + Vector3(0, 0.345, s * (w * 0.5 - 0.20)), "steel", Vector3(s * -9.0, 0, 0), 10)
			Decor.box(p, Vector3(0.07, 0.02, 0.12), q + Vector3(0, 0.01, s * (w * 0.5 - 0.145)), "dark")
	b.solid(Vector3(l, 0.9, w), at + Vector3(0, 0.45, 0))

static func desk(b: Building, at: Vector3, yaw: float, pic: String, w: float = 1.5, wood: String = "birch") -> void:
	var n := _group(b, at, yaw)
	Decor.box(n, Vector3(w, 0.036, 0.75), Vector3(0, 0.748, 0), wood)
	for s: float in [-1.0, 1.0]:
		for z: float in [-0.30, 0.30]:
			Decor.cyl(n, 0.020, 0.73, Vector3(s * (w * 0.5 - 0.07), 0.365, z), "steel", Vector3(0, 0, 0), 10)
		Decor.box(n, Vector3(0.035, 0.035, 0.60), Vector3(s * (w * 0.5 - 0.07), 0.70, 0), "steel")
	Decor.box(n, Vector3(w - 0.2, 0.34, 0.016), Vector3(0, 0.54, -0.31), "fjord")
	Decor.box(n, Vector3(0.40, 0.56, 0.58), Vector3(w * 0.5 - 0.30, 0.40, -0.02), "white")
	for k in range(3):
		Decor.box(n, Vector3(0.375, 0.165, 0.014), Vector3(w * 0.5 - 0.30, 0.215 + k * 0.185, 0.275), "plate")
		Decor.box(n, Vector3(0.12, 0.014, 0.022), Vector3(w * 0.5 - 0.30, 0.275 + k * 0.185, 0.290), "steel")
	if pic != "":
		var at2 := Vector3(-0.15, 1.10, -0.20)
		Decor.box(n, Vector3(0.66, 0.40, 0.022), at2, "dark")
		Decor.pic(n, pic, at2 + Vector3(0, 0.004, 0.0), 0.63, "z+", "glow", 0, 0.365)
		Decor.box(n, Vector3(0.05, 0.22, 0.03), Vector3(-0.15, 0.86, -0.235), "steel")
		Decor.box(n, Vector3(0.24, 0.012, 0.17), Vector3(-0.15, 0.772, -0.22), "steel")
		Decor.box(n, Vector3(0.42, 0.016, 0.135), Vector3(-0.15, 0.775, 0.10), "dark")
		Decor.box(n, Vector3(0.38, 0.006, 0.10), Vector3(-0.15, 0.785, 0.10), "grey")
		Decor.ball(n, Vector3(0.06, 0.032, 0.10), Vector3(0.17, 0.778, 0.12), "dark")
	Decor.box(n, Vector3(0.21, 0.022, 0.29), Vector3(w * 0.5 - 0.25, 0.778, 0.10), "white", Vector3(0, 8, 0))
	Decor.box(n, Vector3(0.20, 0.020, 0.27), Vector3(w * 0.5 - 0.27, 0.799, 0.09), ["ember", "fjord"][int(absf(at.x * 2.0)) % 2], Vector3(0, -5, 0))
	Decor.cyl(n, 0.038, 0.09, Vector3(-w * 0.5 + 0.16, 0.811, 0.12), ["white", "ember", "green"][int(absf(at.x + at.z) * 2.0) % 3], Vector3.ZERO, 14)
	Decor.box(n, Vector3(0.08, 0.10, 0.08), Vector3(-w * 0.5 + 0.13, 0.816, -0.22), "steel") # pencils
	for k in range(4):
		Decor.cyl(n, 0.005, 0.13, Vector3(-w * 0.5 + 0.105 + k * 0.016, 0.90, -0.22 + 0.02 * (k % 2)), ["gold", "red", "fjord", "dark"][k], Vector3(k * 5.0 - 8.0, 0, 7.0 - k * 4.0), 5)
	_solid(b, Vector3(w, 1.2, 0.75), at, yaw)

## Low cupboards along a wall; the doors look towards +z before turning.
static func cupboards(b: Building, at: Vector3, yaw: float, l: float, h: float = 0.86, d: float = 0.44, top: String = "birch", face: String = "white") -> Node3D:
	var n := _group(b, at, yaw)
	Decor.box(n, Vector3(l, h - 0.10, d - 0.04), Vector3(0, h * 0.5 + 0.03, -0.01), face)
	Decor.box(n, Vector3(l - 0.06, 0.09, d - 0.10), Vector3(0, 0.045, -0.02), "dark")
	Decor.box(n, Vector3(l + 0.03, 0.035, d + 0.02), Vector3(0, h, 0), top)
	var k := maxi(1, roundi(l / 0.62))
	for i in range(k):
		var x := (i - (k - 1) * 0.5) * l / k
		Decor.box(n, Vector3(l / k - 0.018, h - 0.15, 0.016), Vector3(x, h * 0.5 + 0.03, d * 0.5 - 0.022), "plate" if face == "white" else face)
		Decor.box(n, Vector3(0.016, 0.13, 0.024), Vector3(x + (0.5 if i % 2 == 0 else -0.5) * (l / k - 0.09), h * 0.5 + 0.14, d * 0.5 - 0.004), "steel")
	_solid(b, Vector3(l, h + 0.05, d), at, yaw)
	return n

## What stands on a low cupboard, by turns.
static func still_life(n: Node3D, l: float, h: float, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var x := -l * 0.5 + 0.28
	var k := seed_v
	while x < l * 0.5 - 0.15:
		var q := Vector3(x, h + 0.018, rng.randf_range(-0.05, 0.05))
		match k % 6:
			0: # a globe
				Decor.cyl(n, 0.07, 0.02, q + Vector3(0, 0.01, 0), "wood", Vector3.ZERO, 14)
				Decor.ball(n, Vector3(0.24, 0.24, 0.24), q + Vector3(0, 0.17, 0), "fjord")
				Decor.ball(n, Vector3(0.20, 0.06, 0.20), q + Vector3(0, 0.055, 0), "white")
			1: # binders
				for i in range(6):
					Decor.box(n, Vector3(0.055, 0.30, 0.24), q + Vector3(i * 0.060 - 0.15, 0.15, -0.03), ["fjord", "white", "ember", "grey", "fjord", "gold"][(i + seed_v) % 6])
				x += 0.16
			2: Decor.plant(n, q, 0.62)
			3: # a sample of rock and one of ice under glass
				Decor.box(n, Vector3(0.26, 0.03, 0.18), q + Vector3(0, 0.015, 0), "birch")
				Decor.ball(n, Vector3(0.13, 0.10, 0.11), q + Vector3(-0.05, 0.07, 0), "taupe", Vector3(20, 40, 0))
				Decor.box(n, Vector3(0.07, 0.10, 0.07), q + Vector3(0.07, 0.08, 0), "core", Vector3(0, 25, 0))
			4: Decor.gear(n, "helmet", q + Vector3(0, 0.02, 0), Vector3(0, rng.randf_range(-30, 30), 0), {"seat": "white"})
			5: # a wind gauge waiting to go back on its mast
				Decor.cyl(n, 0.06, 0.02, q + Vector3(0, 0.01, 0), "dark")
				Decor.cyl(n, 0.012, 0.30, q + Vector3(0, 0.16, 0), "steel", Vector3.ZERO, 8)
				for i in range(3):
					var a := i * TAU / 3.0
					Decor.cyl(n, 0.006, 0.10, q + Vector3(cos(a) * 0.05, 0.31, sin(a) * 0.05), "steel", Vector3(0, -rad_to_deg(a), 90), 5)
					Decor.ball(n, Vector3(0.055, 0.055, 0.055), q + Vector3(cos(a) * 0.11, 0.31, sin(a) * 0.11), "ember")
		k += 1
		x += rng.randf_range(0.46, 0.62)

static func sofa(b: Building, at: Vector3, yaw: float, l: float, cloth: String) -> void:
	var n := _group(b, at, yaw)
	Decor.box(n, Vector3(l, 0.10, 0.78), Vector3(0, 0.20, 0), "birch")
	for s: float in [-1.0, 1.0]:
		for z: float in [-0.32, 0.32]:
			Decor.cyl(n, 0.022, 0.16, Vector3(s * (l * 0.5 - 0.08), 0.08, z), "birch", Vector3.ZERO, 8, 0.028)
		Decor.box(n, Vector3(0.12, 0.40, 0.76), Vector3(s * (l * 0.5 - 0.06), 0.42, 0), cloth)
		Decor.box(n, Vector3(l * 0.5 - 0.14, 0.17, 0.62), Vector3(s * (l * 0.25 - 0.06), 0.335, 0.05), cloth)
		Decor.box(n, Vector3(l * 0.5 - 0.14, 0.46, 0.17), Vector3(s * (l * 0.25 - 0.06), 0.62, -0.27), cloth, Vector3(-9, 0, 0))
	Decor.box(n, Vector3(0.42, 0.36, 0.13), Vector3(-l * 0.5 + 0.36, 0.60, -0.08), "ember", Vector3(-20, 14, 6))
	Decor.box(n, Vector3(0.62, 0.035, 0.80), Vector3(l * 0.5 - 0.42, 0.44, 0.03), "cream")
	_solid(b, Vector3(l, 0.85, 0.78), at, yaw)

# ------------------------------------------------------------------ stores
static func _crate(n: Node3D, c: Vector3, s: Vector3, kind: int) -> void:
	# `c`: middle of the base; the front looks towards +z
	match kind:
		0, 1: # aluminium case with ribs and catches
			Decor.box(n, s, c + Vector3(0, s.y * 0.5, 0), "alu")
			for y: float in [0.06, 0.70, 0.95]:
				Decor.box(n, Vector3(s.x + 0.008, 0.016, s.z + 0.008), c + Vector3(0, s.y * y, 0), "steel")
			for x: float in [-0.28, 0.28]:
				Decor.box(n, Vector3(0.05, 0.075, 0.016), c + Vector3(s.x * x, s.y * 0.72, s.z * 0.5 + 0.006), "dark")
			Decor.box(n, Vector3(minf(0.13, s.x * 0.4), 0.07, 0.006), c + Vector3(0, s.y * 0.36, s.z * 0.5 + 0.004), "ember")
		2, 3: # a box with a lid
			var col: String = ["ember", "fjord"][kind - 2]
			Decor.box(n, Vector3(s.x * 0.95, s.y * 0.84, s.z * 0.95), c + Vector3(0, s.y * 0.42, 0), "orange" if kind == 2 else "satin")
			Decor.box(n, Vector3(s.x, s.y * 0.15, s.z), c + Vector3(0, s.y * 0.90, 0), "dark" if kind == 2 else "orange")
			Decor.box(n, Vector3(0.14, 0.09, 0.006), c + Vector3(0, s.y * 0.44, s.z * 0.475 + 0.004), "white")
			if col == "":
				return
		4: # cardboard
			Decor.box(n, s, c + Vector3(0, s.y * 0.5, 0), "birch")
			Decor.box(n, Vector3(0.055, s.y + 0.004, s.z + 0.006), c + Vector3(0, s.y * 0.5, 0), "cream")
		5: # tins
			var k := maxi(2, int(s.x / 0.095))
			for i in range(k):
				var x := (i - (k - 1) * 0.5) * 0.094
				for r in range(2):
					Decor.cyl(n, 0.043, 0.115, c + Vector3(x, 0.058 + r * 0.118, s.z * 0.5 - 0.05), ["red", "green", "gold", "white"][(i + r) % 4 if s.y > 0.28 else (i / 2) % 4], Vector3.ZERO, 12)
		6: # a soft sack
			Decor.ball(n, Vector3(s.x, s.y * 0.95, s.z), c + Vector3(0, s.y * 0.44, 0), "cream")

## Steel uprights and orange beams, loaded for a winter. Length along x before turning, front towards +z.
static func rack(b: Building, at: Vector3, yaw: float, l: float, seed_v: int, ammo: bool = false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := _group(b, at, yaw)
	var bays := maxi(1, roundi(l / 2.0))
	for i in range(bays + 1):
		var x := (float(i) / bays - 0.5) * (l - 0.05)
		for z: float in [-0.23, 0.23]:
			Decor.box(n, Vector3(0.05, 2.12, 0.04), Vector3(x, 1.06, z), "fjord" if not ammo else "satin")
		Decor.box(n, Vector3(0.02, 0.03, 0.46), Vector3(x, 1.7, 0), "steel", Vector3(35, 0, 0))
	for y: float in [0.12, 0.75, 1.38, 2.0]:
		Decor.box(n, Vector3(l, 0.022, 0.46), Vector3(0, y + 0.004, 0), "alu")
		for z: float in [-0.24, 0.24]:
			Decor.box(n, Vector3(l, 0.055, 0.022), Vector3(0, y - 0.012, z), "orange" if not ammo else "steel")
		var x := -l * 0.5 + 0.10
		while x < l * 0.5 - 0.35:
			var w := rng.randf_range(0.30, 0.50)
			if x + w > l * 0.5 - 0.06:
				break
			var h := rng.randf_range(0.24, 0.46) if y < 1.9 else rng.randf_range(0.18, 0.34)
			var kind := rng.randi() % 7
			if rng.randf() < 0.92:
				if ammo:
					Decor.box(n, Vector3(w, h * 0.8, 0.38), Vector3(x + w * 0.5, y + 0.016 + h * 0.4, 0), ["olive", "olive", "satin", "alu"][kind % 4])
					Decor.box(n, Vector3(w + 0.008, 0.03, 0.388), Vector3(x + w * 0.5, y + 0.016 + h * 0.62, 0), "dark")
					Decor.box(n, Vector3(0.14, 0.05, 0.006), Vector3(x + w * 0.5, y + 0.016 + h * 0.30, 0.194), "gold")
				else:
					_crate(n, Vector3(x + w * 0.5, y + 0.016, rng.randf_range(-0.02, 0.02)), Vector3(w, h, 0.38), kind)
			x += w + rng.randf_range(0.03, 0.09)
	_solid(b, Vector3(l, 2.0, 0.5), at, yaw)

# ------------------------------------------------------------------ clinic and laboratory
static func ward_bed(b: Building, at: Vector3, blanket: String) -> void:
	# Head towards -z, like the plain bed before it: the mattress ends at the same height.
	var p := b.interior
	Decor.box(p, Vector3(0.86, 0.07, 1.98), at + Vector3(0, 0.38, 0), "white")
	Decor.box(p, Vector3(0.88, 0.17, 1.96), at + Vector3(0, 0.505, 0), "cloth")
	Decor.box(p, Vector3(0.94, 0.09, 1.16), at + Vector3(0, 0.575, 0.40), blanket)
	Decor.box(p, Vector3(0.945, 0.095, 0.16), at + Vector3(0, 0.578, -0.22), "white")
	Decor.box(p, Vector3(0.62, 0.13, 0.36), at + Vector3(0, 0.645, -0.74), "white", Vector3(8, 0, 0))
	for z: float in [-1.0, 1.0]:
		Decor.box(p, Vector3(0.90, 0.44 if z < 0.0 else 0.26, 0.035), at + Vector3(0, 0.74 if z < 0.0 else 0.62, z * 1.01), "birch")
		for x: float in [-0.42, 0.42]:
			Decor.cyl(p, 0.020, 0.80 if z < 0.0 else 0.62, at + Vector3(x, 0.52 if z < 0.0 else 0.43, z * 1.01), "steel", Vector3.ZERO, 10)
			Decor.cyl(p, 0.055, 0.03, at + Vector3(x, 0.055, z * 0.94), "dark", Vector3(0, 0, 90), 14)
	for y: float in [0.70, 0.84]:
		Decor.cyl(p, 0.013, 0.85, at + Vector3(0.46, y, -0.30), "steel", Vector3(90, 0, 0), 8)
	for z: float in [-0.70, 0.10]:
		Decor.cyl(p, 0.013, 0.42, at + Vector3(0.46, 0.63, z), "steel", Vector3.ZERO, 8)
	b.solid(Vector3(0.95, 1.0, 2.0), at + Vector3(0, 0.5, 0))

## Worktop with cupboards below; `kind` "lab" or "clinic" decides what stands on it.
static func bench(b: Building, at: Vector3, yaw: float, l: float, seed_v: int, kind: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := cupboards(b, at, yaw, l, 0.90, 0.78, "dark" if kind == "lab" else "steel")
	b.solids[-1].size.y = 1.1
	Decor.box(n, Vector3(l, 0.09, 0.02), Vector3(0, 0.96, -0.38), "white")
	var x := -l * 0.5 + 0.30
	var turn := seed_v
	while x < l * 0.5 - 0.22:
		var q := Vector3(x, 0.918, rng.randf_range(-0.12, 0.10))
		var gap := 0.42
		if kind == "clinic":
			match turn % 5:
				0: Decor.gear(n, "microscope", q, Vector3(0, rng.randf_range(-20, 20), 0))
				1:
					for i in range(5):
						Decor.cyl(n, 0.032, 0.12, q + Vector3(i * 0.075 - 0.15, 0.06, -0.12), ["white", "ember", "white", "green", "fjord"][i], Vector3.ZERO, 12)
						Decor.cyl(n, 0.025, 0.025, q + Vector3(i * 0.075 - 0.15, 0.13, -0.12), "white", Vector3.ZERO, 12)
				2:
					Decor.box(n, Vector3(0.34, 0.022, 0.24), q + Vector3(0, 0.012, 0), "steel")
					for i in range(4):
						Decor.box(n, Vector3(0.014, 0.008, 0.16), q + Vector3(i * 0.05 - 0.08, 0.028, 0), "chrome")
				3: Decor.gear(n, "centrifuge", q, Vector3.ZERO)
				4:
					Decor.box(n, Vector3(0.30, 0.19, 0.20), q + Vector3(0, 0.10, 0), "white")
					Decor.box(n, Vector3(0.15, 0.045, 0.006), q + Vector3(0, 0.11, 0.102), "red")
					Decor.box(n, Vector3(0.045, 0.15, 0.006), q + Vector3(0, 0.11, 0.102), "red")
			gap = 0.52
		else:
			match turn % 6:
				0:
					Decor.gear(n, "flask", q, Vector3.ZERO, {"liquid": "liquid"}, 1.25)
					Decor.gear(n, "beaker", q + Vector3(0.14, 0, 0.09), Vector3.ZERO, {"liquid": "gold"})
				1: Decor.gear(n, "microscope", q, Vector3(0, rng.randf_range(-25, 25), 0))
				2:
					Decor.gear(n, "tubes", q + Vector3(0, 0, -0.08), Vector3.ZERO, {"liquid": "gold"})
					Decor.gear(n, "flask", q + Vector3(-0.05, 0, 0.13), Vector3.ZERO, {"liquid": "green"})
				3:
					Decor.gear(n, "scope_screen", q + Vector3(0.05, 0, -0.10), Vector3.ZERO)
					gap = 0.62
				4:
					Decor.cyl(n, 0.085, 0.07, q + Vector3(0, 0.035, 0), "steel", Vector3.ZERO, 18)
					Decor.gear(n, "round", q + Vector3(0, 0.05, 0), Vector3.ZERO, {}, 1.2)
					Decor.cyl(n, 0.008, 0.46, q + Vector3(0.12, 0.23, -0.05), "steel", Vector3.ZERO, 6)
					Decor.cyl(n, 0.006, 0.14, q + Vector3(0.06, 0.24, -0.03), "steel", Vector3(0, 20, 90), 6)
				5:
					Decor.gear(n, "centrifuge", q + Vector3(0.05, 0, 0), Vector3.ZERO)
					gap = 0.50
		turn += 1
		x += gap + rng.randf_range(0.02, 0.16)

## Drilled ice lying in a lit cold cabinet. Front towards -x.
static func ice_store(b: Building, at: Vector3, l: float) -> void:
	var p := b.interior
	Decor.box(p, Vector3(0.06, 2.0, l), at + Vector3(0.33, 1.0, 0), "white")
	Decor.box(p, Vector3(0.70, 0.30, l), at + Vector3(0, 0.15, 0), "satin")
	Decor.box(p, Vector3(0.70, 0.22, l), at + Vector3(0, 1.99, 0), "white")
	Decor.box(p, Vector3(0.012, 0.05, l - 0.2), at + Vector3(-0.355, 1.96, 0), "orange")
	for i in range(4):
		Decor.box(p, Vector3(0.70, 1.60, 0.05), at + Vector3(0, 1.08, (i / 3.0 - 0.5) * (l - 0.05)), "white")
	for i in range(3):
		var z := (i - 1) * l / 3.0
		Decor.box(p, Vector3(0.03, 0.02, l / 3.0 - 0.12), at + Vector3(-0.22, 1.865, z), "led")
		for y: float in [0.36, 0.72, 1.08, 1.44]:
			Decor.box(p, Vector3(0.52, 0.02, l / 3.0 - 0.06), at + Vector3(0.04, y, z), "steel")
			for k in range(2):
				var q := at + Vector3(-0.10 + k * 0.24, y + 0.095, z)
				var cut := 0.30 + 0.12 * ((i + k + int(y * 3.0)) % 3)
				var full := l / 3.0 - 0.20
				Decor.cyl(p, 0.076, full * cut, q - Vector3(0, 0, full * (0.5 - cut * 0.5)), "core", Vector3(90, 0, 0), 18)
				Decor.cyl(p, 0.076, full * (0.97 - cut), q + Vector3(0, 0, full * (0.5 - (0.97 - cut) * 0.5)), "core", Vector3(90, 0, 0), 18)
			Decor.box(p, Vector3(0.006, 0.05, 0.16), at + Vector3(-0.225, y + 0.0, z - 0.3), "white")
		Decor.box(p, Vector3(0.012, 1.56, l / 3.0 - 0.08), at + Vector3(-0.335, 1.08, z), "glass")
		Decor.box(p, Vector3(0.03, 0.42, 0.025), at + Vector3(-0.36, 1.08, z + l / 6.0 - 0.12), "steel")
	b.solid(Vector3(0.7, 2.0, l), at + Vector3(0, 1.0, 0))

# ------------------------------------------------------------------ things for the ice
static func boot_bench(b: Building, at: Vector3, l: float, n: int) -> void:
	# Along x with its back to a wall on the +z side: boots below, helmets on the shelf over the suits.
	var p := b.interior
	Decor.box(p, Vector3(l, 0.04, 0.34), at + Vector3(0, 0.44, 0), "birch")
	for s: float in [-1.0, 0.0, 1.0]:
		Decor.box(p, Vector3(0.035, 0.42, 0.30), at + Vector3(s * (l * 0.5 - 0.06), 0.21, 0), "steel")
	Decor.box(p, Vector3(l, 0.03, 0.30), at + Vector3(0, 1.86, 0.03), "birch")
	for i in range(n):
		var x := (float(i) + 0.5) / n * (l - 0.2) - (l - 0.2) * 0.5
		Decor.gear(p, "boots", at + Vector3(x, 0.01, -0.02), Vector3(0, 180, 0), {"seat": ["ember", "fjord", "ember", "grey"][i % 4]})
		Decor.gear(p, "helmet", at + Vector3(x, 1.895, 0.02), Vector3(0, 180 + (i % 3 - 1) * 14, 0), {"seat": ["white", "orange", "white", "orange"][i % 4]})
	b.solid(Vector3(l, 0.46, 0.34), at + Vector3(0, 0.23, 0))

static func skis(b: Building, at: Vector3, yaw: float, cloth: String, tilt: float = 0.0) -> void:
	Decor.gear(b.interior, "skis", at, Vector3(0, yaw, tilt), {"seat": cloth})

static func climbing(b: Building, at: Vector3, yaw: float) -> void:
	# Two crossed axes over a coil of rope, on a board
	var n := _group(b, at, yaw)
	Decor.box(n, Vector3(0.95, 1.05, 0.03), Vector3(0, 0, 0.015), "birch")
	Decor.gear(n, "axe", Vector3(-0.02, 0.05, 0.055), Vector3(0, 0, 38))
	Decor.gear(n, "axe", Vector3(0.02, 0.05, 0.085), Vector3(0, 180, 38))
	Decor.gear(n, "rope", Vector3(0, -0.18, 0.05), Vector3.ZERO, {"seat": "ember"}, 0.9)

static func pulk(b: Building, at: Vector3, yaw: float) -> void:
	# A sledge, packed and lashed
	var n := _group(b, at, yaw)
	Decor.box(n, Vector3(0.62, 0.05, 1.50), Vector3(0, 0.09, 0), "orange")
	for s: float in [-1.0, 1.0]:
		Decor.box(n, Vector3(0.05, 0.16, 1.50), Vector3(s * 0.31, 0.15, 0), "orange", Vector3(0, 0, s * -12.0))
		Decor.box(n, Vector3(0.05, 0.03, 1.56), Vector3(s * 0.20, 0.03, 0), "dark")
	Decor.box(n, Vector3(0.62, 0.05, 0.30), Vector3(0, 0.17, 0.84), "orange", Vector3(-38, 0, 0))
	Decor.box(n, Vector3(0.50, 0.26, 0.62), Vector3(0, 0.25, -0.38), "alu")
	Decor.pill(n, 0.15, 0.56, Vector3(0, 0.27, 0.14), "fjord", Vector3(0, 0, 90))
	Decor.pill(n, 0.13, 0.54, Vector3(0, 0.25, 0.44), "ember", Vector3(0, 0, 90))
	for z: float in [-0.52, -0.24, 0.14, 0.44]:
		Decor.box(n, Vector3(0.56, 0.012, 0.03), Vector3(0, 0.395 if z < 0.0 else 0.415 - z * 0.05, z), "dark")
	_solid(b, Vector3(0.70, 0.5, 1.65), at, yaw)
