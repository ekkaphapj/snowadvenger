extends SceneTree
# Turns the detailed furniture and equipment models into light single meshes for the game.
#
#   godot --headless --path . -s res://tools/bake_props.gd
#
# The source models are kept in assets/models but are left out of the web build.
# Run this after adding or changing a prop, and list new ones below.

const BUDGET := 1300 # triangles per prop
const PROPS := [
	"ammo_box", "barrel_03", "barrel_stove", "boombox", "coffee_table_round_01", "desk_lamp_arm_01",
	"dining_chair_02", "dining_table", "hanging_industrial_lamp", "medical_box", "metal_jerrycan",
	"metal_tool_chest", "mid_century_lounge_chair", "modern_wooden_cabinet",
]

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/props")
	for p in PROPS:
		_bake(p)
	quit()

func _bake(prop: String) -> void:
	var src: Node3D = load("res://assets/models/%s/%s.gltf" % [prop, prop]).instantiate()
	root.add_child(src)
	var parts: Array = []
	var total := 0
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		for s in range(mi.mesh.get_surface_count()):
			var n: int = mi.mesh.surface_get_array_index_len(s) / 3
			parts.append([mi, s, n])
			total += n
	var out: ArrayMesh = null
	var kept := 0
	for part in parts:
		var mi: MeshInstance3D = part[0]
		var arrays: Array = mi.mesh.surface_get_arrays(part[1])
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		im.generate_lods(60.0, 60.0, [])
		var target := maxf(120.0, BUDGET * float(part[2]) / total)
		var best: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for l in range(im.get_surface_lod_count(0)):
			var lod := im.get_surface_lod_indices(0, l)
			if absf(lod.size() / 3.0 - target) < absf(best.size() / 3.0 - target):
				best = lod
		arrays[Mesh.ARRAY_INDEX] = best
		kept += best.size() / 3
		var st := SurfaceTool.new()
		st.create_from_arrays(arrays)
		st.deindex() # drops the vertices this level does not use
		var placed := SurfaceTool.new()
		placed.append_from(st.commit(), 0, src.global_transform.affine_inverse() * mi.global_transform)
		placed.index()
		placed.set_material(_light_material(mi.mesh.surface_get_material(part[1])))
		out = placed.commit(out, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	ResourceSaver.save(out, "res://assets/props/%s.res" % prop, ResourceSaver.FLAG_COMPRESS)
	print("%s: %d -> %d triangles" % [prop, total, kept])
	src.free()

func _light_material(src: Material) -> Material:
	# Colour and normal maps stay. The packed roughness/metal/occlusion map becomes plain numbers.
	var m: BaseMaterial3D = src.duplicate()
	m.resource_path = ""
	if m.roughness_texture:
		var img: Image = m.roughness_texture.get_image()
		if img.is_compressed():
			img.decompress()
		img.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		var avg := img.get_pixel(0, 0)
		m.roughness = clampf(avg.g, 0.3, 0.95)
		m.metallic = avg.b * 0.6
	m.roughness_texture = null
	m.metallic_texture = null
	m.ao_enabled = false
	m.ao_texture = null
	return m
