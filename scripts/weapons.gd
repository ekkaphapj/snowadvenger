class_name Weapons
extends RefCounted
## Weapon data and models. One long gun, one pistol and one knife can be carried at a time.

const ORDER: Array[String] = ["shotgun", "rifle", "carbine", "pistol", "knife"]
# muzzle, eject: from the right hand's grip. sight: height of the sights above it. butt: length of the stock behind it.
const DEF := {
	"shotgun": {"name": "ปืนลูกซอง 12 เกจ", "short": "ลูกซอง", "slot": 0, "ammo": "12g", "mag": 6, "dmg": 17.0, "pellets": 8, "rate": 0.85, "reload": 0.52, "range": 26.0, "spread": 3.6, "auto": false, "kick": 1.0, "sfx": "gun_shotgun", "muzzle": Vector3(0, 0.100, -0.80), "eject": Vector3(0.02, 0.083, -0.199), "sight": 0.122, "butt": 0.225, "zoom": 50.0, "two": true},
	"rifle":   {"name": "ไรเฟิลล่าสัตว์ .308", "short": "ไรเฟิล", "slot": 0, "ammo": "308", "mag": 5, "dmg": 115.0, "pellets": 1, "rate": 1.35, "reload": 2.7, "range": 190.0, "spread": 0.12, "auto": false, "kick": 0.95, "sfx": "gun_rifle", "muzzle": Vector3(0, 0.081, -0.80), "eject": Vector3(0.02, 0.085, -0.175), "sight": 0.130, "butt": 0.27, "zoom": 15.0, "two": true},
	"carbine": {"name": "ปืนไรเฟิลอัตโนมัติ 5.56", "short": "อัตโนมัติ", "slot": 0, "ammo": "556", "mag": 30, "dmg": 26.0, "pellets": 1, "rate": 0.095, "reload": 2.2, "range": 110.0, "spread": 1.0, "auto": true, "kick": 0.30, "sfx": "gun_carbine", "muzzle": Vector3(0, 0.082, -0.63), "eject": Vector3(0.02, 0.093, -0.10), "sight": 0.1445, "butt": 0.221, "zoom": 44.0, "two": true},
	"pistol":  {"name": "ปืนพก .45", "short": "ปืนพก", "slot": 1, "ammo": "9mm", "mag": 12, "dmg": 24.0, "pellets": 1, "rate": 0.20, "reload": 1.6, "range": 55.0, "spread": 0.8, "auto": false, "kick": 0.55, "sfx": "gun_pistol", "muzzle": Vector3(0, 0.069, -0.20), "eject": Vector3(0.015, 0.070, -0.052), "sight": 0.0833, "butt": 0.0, "zoom": 50.0, "two": false},
	"knife":   {"name": "มีดเดินป่า", "short": "มีด", "slot": 2, "ammo": "", "mag": 1, "dmg": 48.0, "pellets": 0, "rate": 0.55, "reload": 0.0, "range": 2.3, "spread": 0.0, "auto": true, "kick": 0.0, "sfx": "", "muzzle": Vector3(0, 0, -0.24), "eject": Vector3.ZERO, "sight": 0.0, "butt": 0.0, "zoom": 64.0, "two": false},
}
const AMMO := {
	"9mm": {"name": "กระสุนปืนพก", "box": 24, "carry": 60},
	"12g": {"name": "ลูกซอง 12 เกจ", "box": 12, "carry": 36},
	"308": {"name": "กระสุน .308", "box": 10, "carry": 30},
	"556": {"name": "กระสุน 5.56", "box": 60, "carry": 180},
}
const SLOTS := ["ปืนยาว", "ปืนสั้น", "มีด"]

static var _mats: Dictionary = {}

static func material(id: String) -> StandardMaterial3D:
	if not _mats.has(id):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/life/gun_%s_col.webp" % id)
		m.albedo_color = Color(1.35, 1.35, 1.38) # snow all around throws a lot of light
		var orm: Texture2D = load("res://assets/life/gun_%s_orm.webp" % id)
		m.metallic = 0.85
		m.metallic_texture = orm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.roughness_texture = orm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.normal_enabled = true
		m.normal_texture = load("res://assets/life/gun_%s_nor.webp" % id)
		_mats[id] = m
	return _mats[id]

static func arms_material(color: Color) -> ShaderMaterial:
	var key := "arms" + str(color)
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/arms.gdshader")
		for k in ["col", "nor", "orm"]:
			m.set_shader_parameter(k, load("res://assets/life/arms_%s.webp" % k))
		m.set_shader_parameter("cloth_color", color)
		_mats[key] = m
	return _mats[key]

static func make_model(id: String) -> MeshInstance3D:
	# Grip at the origin, barrel towards -Z.
	var scene: Node = (load("res://assets/life/gun_%s.glb" % id) as PackedScene).instantiate()
	var src: MeshInstance3D = scene if scene is MeshInstance3D else scene.find_children("*", "MeshInstance3D", true, false)[0]
	var mi := MeshInstance3D.new()
	mi.mesh = src.mesh
	mi.material_override = material(id)
	mi.visibility_range_end = 60.0
	scene.free()
	return mi

## The detailed gun in a pair of gloved hands, for the first-person view. Children: Body, Slide, Mag, ArmR, ArmL.
static func make_view(id: String, color: Color) -> Node3D:
	var n: Node3D = (load("res://assets/life/fp_%s.glb" % id) as PackedScene).instantiate()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = arms_material(color) if str(mi.name).begins_with("Arm") else material(id)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2.0
	return n
