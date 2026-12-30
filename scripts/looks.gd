class_name Looks
extends RefCounted
## Builds people: a face, a hairstyle and an expedition suit in any colour, all on the same skeletons.

const HAIR_STYLES := {
	"m": ["สั้นเกรียน", "สั้นปัดข้าง", "หยักศก", "รากไทร", "ยาวมัดหลัง", "สั้นปล่อยหน้า"],
	"f": ["มัดมวย", "หางม้า", "บ๊อบยาว", "บ๊อบเฉียง", "หน้าม้า", "ยาวปล่อย"],
}
const FACES := 5
const HAIR_COLORS := [Color(0.075, 0.062, 0.060), Color(0.17, 0.115, 0.08), Color(0.30, 0.19, 0.115), Color(0.66, 0.50, 0.30), Color(0.44, 0.44, 0.46), Color(0.36, 0.10, 0.08)]
const HAIR_NAMES := ["ดำ", "น้ำตาลเข้ม", "น้ำตาล", "ทอง", "เทา", "แดง"]
const SUIT_COLORS := [Color(1.0, 0.50, 0.06), Color(0.85, 0.10, 0.09), Color(1.0, 0.78, 0.08), Color(0.10, 0.36, 0.80), Color(0.12, 0.52, 0.26), Color(0.88, 0.32, 0.55), Color(0.46, 0.26, 0.70), Color(0.86, 0.90, 0.94)]
const SUIT_NAMES := ["ส้ม", "แดง", "เหลือง", "น้ำเงิน", "เขียว", "ชมพู", "ม่วง", "ขาว"]

static var _cache: Dictionary = {}

static func default_look() -> Dictionary:
	return {"g": "m", "face": 0, "hair": 1, "hc": 0, "suit": 0}

static func clean(d: Variant) -> Dictionary:
	# Whatever was saved or sent, turned into something that can be built.
	var out := default_look()
	if d is Dictionary:
		if str(d.get("g", "m")) == "f":
			out["g"] = "f"
		for k in [["face", FACES], ["hair", 6], ["hc", HAIR_COLORS.size()], ["suit", SUIT_COLORS.size()]]:
			var v = d.get(k[0], out[k[0]])
			if v is int or v is float:
				out[k[0]] = clampi(int(v), 0, int(k[1]) - 1)
	return out

static func pack(d: Dictionary) -> String:
	return "%s%d%d%d%d" % [d["g"], d["face"], d["hair"], d["hc"], d["suit"]]

static func unpack(s: String) -> Dictionary:
	if s.length() != 5:
		return default_look()
	return clean({"g": s[0], "face": int(s[1]), "hair": int(s[2]), "hc": int(s[3]), "suit": int(s[4])})

static func _tex(n: String) -> Texture2D:
	return load("res://assets/life/%s.webp" % n)

static func _shader(key: String, base: String) -> ShaderMaterial:
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/person.gdshader")
	m.set_shader_parameter("base", _tex(base))
	_cache[key] = m
	return m

static func skin_material(face: String, hair: String = "", color: Color = Color.BLACK) -> ShaderMaterial:
	var m := _shader("s" + face + hair + str(color), face)
	if hair != "":
		m.set_shader_parameter("over", _tex(hair))
		m.set_shader_parameter("hair_color", color)
	return m

static func suit_material(color: Color) -> ShaderMaterial:
	var m := _shader("c" + str(color), "suit_col")
	m.set_shader_parameter("bumps", _tex("suit_nor"))
	m.set_shader_parameter("bump", 1.0)
	m.set_shader_parameter("dyed", 1.0)
	m.set_shader_parameter("cloth_color", color)
	return m

static func cards_material(tex: String, color: Color) -> StandardMaterial3D:
	var key := "h" + tex + str(color)
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = _tex(tex)
		m.albedo_color = Color(minf(color.r * 3.4, 1.3), minf(color.g * 3.4, 1.3), minf(color.b * 3.4, 1.3))
		m.roughness = 0.7
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.45
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cache[key] = m
	return _cache[key]

static func skeleton(model: Node3D) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]

# Keep one source per gender. Instantiating the same imported scenes for every
# survivor used to reopen them after the temporary source node was freed.
static var _suits := {}
static var _animations := {}

## Adds the suit to a person's own skeleton and returns it, so that it can be put on and taken off.
static func wear_suit(model: Node3D, gender: String, color: Color) -> MeshInstance3D:
	if not _suits.has(gender):
		var scene := (load("res://assets/life/suit_%s.glb" % gender) as PackedScene).instantiate()
		var src: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		_suits[gender] = [src.mesh, src.skin]
		scene.free()
	var mi := MeshInstance3D.new()
	mi.name = "Suit"
	mi.mesh = _suits[gender][0]
	mi.skin = _suits[gender][1]
	mi.set_surface_override_material(0, suit_material(color))
	mi.visibility_range_end = 130.0
	skeleton(model).add_child(mi)
	mi.skeleton = NodePath("..")
	return mi

static func add_animations(model: Node3D, gender: String) -> AnimationPlayer:
	if not _animations.has(gender):
		var lib := (load("res://assets/life/people_%s_anims.glb" % gender) as PackedScene).instantiate()
		var src: AnimationPlayer = lib.find_children("*", "AnimationPlayer", true, false)[0]
		for a in src.get_animation_list():
			src.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		_animations[gender] = {}
		for key in src.get_animation_library_list():
			_animations[gender][key] = src.get_animation_library(key)
		lib.free()
	var ap := AnimationPlayer.new()
	model.add_child(ap)
	for key in _animations[gender]:
		ap.add_animation_library(key, _animations[gender][key])
	return ap

## Someone in an expedition suit. The model faces +z.
static func build(look: Dictionary) -> Node3D:
	var g: String = look["g"]
	var style := "%s%d" % [g, look["hair"]]
	var model: Node3D = (load("res://assets/life/head_%s.glb" % style) as PackedScene).instantiate()
	var head: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
	var hc: Color = HAIR_COLORS[look["hc"]]
	for i in range(head.mesh.get_surface_count()):
		if head.mesh.surface_get_material(i).resource_name == "cards":
			head.set_surface_override_material(i, cards_material("cards_" + style, hc))
		else:
			head.set_surface_override_material(i, skin_material("face_%s%d" % [g, look["face"]], "hair_" + style, hc))
	head.visibility_range_end = 130.0
	wear_suit(model, g, SUIT_COLORS[look["suit"]])
	return model
