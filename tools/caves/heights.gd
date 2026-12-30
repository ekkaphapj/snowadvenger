extends SceneTree
# First step of the caves: the lie of the land around each entrance, for sculpt.py.
#   godot --headless --path . -s res://tools/caves/heights.gd -- <folder>
# Run it again, and the two steps after it, when the terrain has been baked anew.

const SITES := {"crystal": [1.0, -1035.0], "city": [-1.0, -1570.0], "hive": [-1.0, -2175.0]}

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var w = load("res://scripts/antarctic_world.gd").new()
	w.setup_terrain_functions()
	w._load_heightmap()
	for id in SITES:
		var side: float = SITES[id][0]
		var z0: float = SITES[id][1]
		var cx: float = w.get_corridor_center_x(z0)
		var f := FileAccess.open(OS.get_cmdline_user_args()[0].path_join("h_%s.bin" % id), FileAccess.WRITE)
		for v in [cx, side, z0]:
			f.store_float(v)
		for iz in range(161):
			for ix in range(241):
				f.store_float(w.get_terrain_height(cx + side * (ix - 20.0), z0 + iz - 80.0))
	w.free()
	quit()
