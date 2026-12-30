extends RefCounted
class_name TextureDiet
## Tablets and phones share a small graphics memory between everything the browser shows. Pictures nobody sees from
## close by are kept at half their size there; a device that already ran out once keeps all of them smaller.

const FOLDERS := ["res://assets/life", "res://assets/pbr", "res://assets/models"]
static var _kept: Dictionary = {} # path -> texture: stays loaded, or it would come back at full size
static var saved: int = 0          # bytes

static func animals(tree: SceneTree) -> void:
	# Before anything is built, one picture at a time, so that they are never all in memory at full size.
	if not GameState.is_mobile and GameState.lite == 0:
		return
	for k in Creature.KIND:
		var p := "res://assets/life/%s_col.webp" % k
		if ResourceLoader.exists(p):
			halve(p, 1024)
			await tree.process_frame

static func everything(tree: SceneTree) -> void:
	if GameState.lite == 0:
		return
	var least := 1024 if GameState.lite == 1 else 512
	var n := 0
	for f in FOLDERS:
		for p in _pictures(f):
			# The split web build already starts these at 512px. Native loads
			# them through animals() above. Neither should be halved twice in lite 2.
			if p.begins_with("res://assets/life/") and p.ends_with("_col.webp") and Creature.KIND.has(p.get_file().trim_suffix("_col.webp")):
				continue
			if ResourceLoader.has_cached(p) and halve(p, least):
				n += 1
				if n % 3 == 0:
					await tree.process_frame

static func _pictures(folder: String) -> Array[String]:
	var out: Array[String] = []
	for n in ResourceLoader.list_directory(folder):
		if n.ends_with("/"):
			out.append_array(_pictures(folder + "/" + n.trim_suffix("/")))
		elif n.get_extension() in ["webp", "jpg", "png"]:
			out.append(folder + "/" + n)
	return out

static func halve(path: String, least: int) -> bool:
	if _kept.has(path) or DisplayServer.get_name() == "headless":
		return false
	var t := load(path) as Texture2D
	if t == null or maxi(t.get_width(), t.get_height()) < least:
		return false
	var img := t.get_image()
	if img == null or img.is_empty():
		return false
	var alpha := t.has_alpha()
	if img.is_compressed() and img.decompress() != OK:
		return false
	var before := img.get_data_size()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8 if alpha else Image.FORMAT_RGB8)
	img.resize(maxi(4, img.get_width() / 2), maxi(4, img.get_height() / 2), Image.INTERPOLATE_BILINEAR)
	img.generate_mipmaps()
	# Everything already drawn with this picture goes on using it: only what is behind it changes.
	RenderingServer.texture_replace(t.get_rid(), RenderingServer.texture_2d_create(img))
	_kept[path] = t
	saved += before - img.get_data_size()
	return true
