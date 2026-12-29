extends SceneTree
# Cuts tools/life/furniture.glb (made by furniture.py) into one light mesh per piece: assets/props/st_<name>.res
#
#   godot --headless --path . -s res://tools/bake_furniture.gd
#
# The surfaces keep the name of their material; Decor.gear() gives them the finish of the same name.

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var src: Node = load("res://tools/life/furniture.glb").instantiate()
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		var out: ArrayMesh = null
		var names: Array[String] = []
		for s in range(mi.mesh.get_surface_count()):
			names.append(mi.mesh.surface_get_material(s).resource_name)
			var a: Array = mi.mesh.surface_get_arrays(s)
			for k in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				a[k] = null
			if out == null:
				out = ArrayMesh.new()
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			out.surface_set_name(s, names[s])
		ResourceSaver.save(out, "res://assets/props/st_%s.res" % mi.name, ResourceSaver.FLAG_COMPRESS)
		print(mi.name, " ", names)
	src.free()
	quit()
