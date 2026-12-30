class_name Weapons
extends RefCounted
## Weapon data and models. One long gun, one pistol and one knife can be carried at a time.

const ORDER: Array[String] = ["shotgun", "rifle", "carbine", "hmg", "fifty", "launcher", "pistol", "knife"] # no two may begin with the same letter, see Main._arm_friend
const HEAVY := ["fifty", "launcher", "hmg"] # these three share one picture
# muzzle, eject: from the right hand's grip. sight: height of the sights above it. butt: length of the stock behind it.
const DEF := {
	"shotgun": {"name": "ปืนลูกซอง 12 เกจ", "short": "ลูกซอง", "slot": 0, "ammo": "12g", "mag": 6, "dmg": 17.0, "pellets": 8, "rate": 0.85, "reload": 0.52, "range": 26.0, "spread": 3.6, "auto": false, "kick": 1.0, "sfx": "gun_shotgun", "muzzle": Vector3(0, 0.100, -0.80), "eject": Vector3(0.02, 0.083, -0.199), "sight": 0.122, "butt": 0.225, "zoom": 50.0, "two": true},
	"rifle":   {"name": "ไรเฟิลล่าสัตว์ .308", "short": "ไรเฟิล", "slot": 0, "ammo": "308", "mag": 5, "dmg": 115.0, "pellets": 1, "rate": 1.35, "reload": 2.7, "range": 190.0, "spread": 0.12, "auto": false, "kick": 0.95, "sfx": "gun_rifle", "muzzle": Vector3(0, 0.081, -0.80), "eject": Vector3(0.02, 0.085, -0.175), "sight": 0.130, "butt": 0.27, "zoom": 15.0, "two": true},
	"carbine": {"name": "ปืนไรเฟิลอัตโนมัติ 5.56", "short": "อัตโนมัติ", "slot": 0, "ammo": "556", "mag": 30, "dmg": 26.0, "pellets": 1, "rate": 0.095, "reload": 2.2, "range": 110.0, "spread": 1.0, "auto": true, "kick": 0.30, "sfx": "gun_carbine", "muzzle": Vector3(0, 0.082, -0.63), "eject": Vector3(0.02, 0.093, -0.10), "sight": 0.1445, "butt": 0.221, "zoom": 44.0, "two": true},
	"hmg":     {"name": "ปืนกลเบา 7.62", "short": "ปืนกล", "slot": 0, "ammo": "762", "mag": 100, "dmg": 34.0, "pellets": 1, "rate": 0.085, "reload": 4.0, "range": 130.0, "spread": 1.2, "auto": true, "kick": 0.34, "sfx": "gun_lmg", "muzzle": Vector3(0, 0.094, -0.97), "eject": Vector3(0.03, 0.09, -0.13), "sight": 0.186, "butt": 0.30, "zoom": 46.0, "two": true},
	"fifty":   {"name": "ไรเฟิลหนัก .50", "short": "หนัก .50", "slot": 0, "ammo": "50", "mag": 5, "dmg": 330.0, "pellets": 1, "rate": 1.15, "reload": 3.4, "range": 300.0, "spread": 0.06, "auto": false, "kick": 1.35, "sfx": "gun_fifty", "muzzle": Vector3(0, 0.088, -1.29), "eject": Vector3(0.03, 0.10, -0.13), "sight": 0.180, "butt": 0.333, "zoom": 11.0, "two": true},
	"launcher": {"name": "เครื่องยิงระเบิด 40 มม.", "short": "ยิงระเบิด", "slot": 0, "ammo": "40mm", "mag": 6, "dmg": 110.0, "pellets": 1, "rate": 0.72, "reload": 3.6, "range": 95.0, "spread": 0.35, "auto": false, "kick": 1.0, "sfx": "gun_launcher", "muzzle": Vector3(0, 0.076, -0.58), "eject": Vector3(0.03, 0.08, -0.12), "sight": 0.196, "butt": 0.295, "zoom": 46.0, "two": true, "blast": [4.4, 170.0]},
	"pistol":  {"name": "ปืนพก .45", "short": "ปืนพก", "slot": 1, "ammo": "9mm", "mag": 12, "dmg": 24.0, "pellets": 1, "rate": 0.20, "reload": 1.6, "range": 55.0, "spread": 0.8, "auto": false, "kick": 0.55, "sfx": "gun_pistol", "muzzle": Vector3(0, 0.069, -0.20), "eject": Vector3(0.015, 0.070, -0.052), "sight": 0.0833, "butt": 0.0, "zoom": 50.0, "two": false},
	"knife":   {"name": "มีดเดินป่า", "short": "มีด", "slot": 2, "ammo": "", "mag": 1, "dmg": 48.0, "pellets": 0, "rate": 0.55, "reload": 0.0, "range": 2.3, "spread": 0.0, "auto": true, "kick": 0.0, "sfx": "", "muzzle": Vector3(0, 0, -0.24), "eject": Vector3.ZERO, "sight": 0.0, "butt": 0.0, "zoom": 64.0, "two": false},
	# The guns on the roof of the truck, see Turret
	"mg":      {"name": "ปืนกลหนัก 12.7", "short": "ยิงรัว", "slot": 9, "ammo": "", "mag": 1, "dmg": 25.0, "pellets": 1, "rate": 0.10, "reload": 0.0, "range": 240.0, "spread": 0.55, "auto": true, "kick": 0.25, "sfx": "gun_mg", "muzzle": Vector3.ZERO, "two": true},
	"cannon":  {"name": "ปืนใหญ่ 40 มม.", "short": "เล็งไกล", "slot": 9, "ammo": "", "mag": 1, "dmg": 330.0, "pellets": 1, "rate": 2.3, "reload": 0.0, "range": 460.0, "spread": 0.03, "auto": false, "kick": 1.0, "sfx": "gun_cannon", "muzzle": Vector3.ZERO, "two": true, "blast": [5.5, 190.0]},
}
const ROUNDS := {
	"mg": {"name": "กระสุนปืนกลรถ", "box": 200},
	"shell": {"name": "กระสุนปืนใหญ่", "box": 8},
}
const AMMO := {
	"9mm": {"name": "กระสุนปืนพก", "box": 24, "carry": 60},
	"12g": {"name": "ลูกซอง 12 เกจ", "box": 12, "carry": 36},
	"308": {"name": "กระสุน .308", "box": 10, "carry": 30},
	"556": {"name": "กระสุน 5.56", "box": 60, "carry": 180},
	"762": {"name": "กระสุน 7.62", "box": 100, "carry": 300},
	"50": {"name": "กระสุน .50", "box": 10, "carry": 25},
	"40mm": {"name": "ลูกระเบิด 40 มม.", "box": 6, "carry": 18},
}
const SLOTS := ["ปืนยาว", "ปืนสั้น", "มีด"]

static var _gun_meshes: Dictionary = {}
static var _mats: Dictionary = {}

static func material(id: String) -> StandardMaterial3D:
	if id in HEAVY:
		id = "heavy"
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
	if not _gun_meshes.has(id):
		var scene := (load("res://assets/life/gun_%s.glb" % id) as PackedScene).instantiate()
		var src: MeshInstance3D = scene if scene is MeshInstance3D else scene.find_children("*", "MeshInstance3D", true, false)[0]
		_gun_meshes[id] = src.mesh
		scene.free()
	var mi := MeshInstance3D.new()
	mi.mesh = _gun_meshes[id]
	mi.material_override = material(id)
	mi.visibility_range_end = 60.0
	return mi

## The detailed gun in a pair of gloved hands, for the first-person view. Children: Body, Slide, Mag, ArmR, ArmL.
static func make_view(id: String, color: Color) -> Node3D:
	var n: Node3D = (load("res://assets/life/fp_%s.glb" % id) as PackedScene).instantiate()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = arms_material(color) if str(mi.name).begins_with("Arm") else material(id)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2.0
	return n
