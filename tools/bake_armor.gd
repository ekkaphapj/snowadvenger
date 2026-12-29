extends SceneTree
# Turns the plates worked out by tools/life/armor.py into meshes: assets/life/armor_m.res, armor_f.res and armor_rack.res
#
#   python3 tools/life/armor.py armor.json
#   godot --headless --path . -s res://tools/bake_armor.gd -- /path/to/armor.json

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	for key in data:
		var d: Dictionary = data[key]
		var bones := {}
		if key != "rack":
			var suit: MeshInstance3D = (load("res://assets/life/suit_%s.glb" % key) as PackedScene).instantiate().find_children("*", "MeshInstance3D", true, false)[0]
			for i in range(suit.skin.get_bind_count()):
				bones[str(suit.skin.get_bind_name(i)).trim_prefix("Bip01 ")] = i
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array(d["p"].map(func(q): return Vector3(q[0], q[1], q[2])))
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array(d["n"].map(func(q): return Vector3(q[0], q[1], q[2])))
		a[Mesh.ARRAY_COLOR] = PackedColorArray(d["c"].map(func(q): return Color(q[0], q[1], q[2], q[3])))
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array(d["u"].map(func(q): return Vector2(q[0], q[1])))
		var ix := PackedInt32Array()
		for t in range(0, d["i"].size(), 3): # the engine wants them the other way round
			ix.append_array([int(d["i"][t]), int(d["i"][t + 2]), int(d["i"][t + 1])])
		a[Mesh.ARRAY_INDEX] = ix
		if key != "rack":
			var b := PackedInt32Array()
			var w := PackedFloat32Array()
			for n in d["b"]:
				b.append_array([bones[n], 0, 0, 0])
				w.append_array([1.0, 0.0, 0.0, 0.0])
			a[Mesh.ARRAY_BONES] = b
			a[Mesh.ARRAY_WEIGHTS] = w
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if key == "rack" else 0) # (a compressed mesh does not follow a skeleton)
		im.generate_lods(40.0, 40.0, [])
		var mesh := im.get_mesh()
		print(key, " ", ix.size() / 3, " triangles, ", im.get_surface_lod_count(0), " levels ", range(im.get_surface_lod_count(0)).map(func(l): return im.get_surface_lod_indices(0, l).size() / 3))
		ResourceSaver.save(mesh, "res://assets/life/armor_%s.res" % key, ResourceSaver.FLAG_COMPRESS)
	quit()
