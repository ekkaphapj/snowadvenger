class_name Weapons
extends RefCounted
## Gun data and models.

const ORDER: Array[String] = ["pistol", "shotgun", "rifle", "carbine"]
const DEF := {
	"pistol":  {"name": "ปืนพก 9 มม.", "short": "ปืนพก", "ammo": "9mm", "mag": 12, "dmg": 22.0, "pellets": 1, "rate": 0.26, "reload": 1.4, "range": 55.0, "spread": 0.8, "auto": false, "kick": 0.018, "sfx": "gun_pistol", "muzzle": Vector3(0, 0.055, -0.19), "two": false},
	"shotgun": {"name": "ปืนลูกซอง 12 เกจ", "short": "ลูกซอง", "ammo": "12g", "mag": 6, "dmg": 17.0, "pellets": 8, "rate": 0.85, "reload": 2.4, "range": 26.0, "spread": 3.6, "auto": false, "kick": 0.055, "sfx": "gun_shotgun", "muzzle": Vector3(0, 0.06, -0.73), "two": true},
	"rifle":   {"name": "ไรเฟิลล่าสัตว์ .308", "short": "ไรเฟิล", "ammo": "308", "mag": 5, "dmg": 115.0, "pellets": 1, "rate": 1.25, "reload": 2.3, "range": 190.0, "spread": 0.15, "auto": false, "kick": 0.05, "sfx": "gun_rifle", "muzzle": Vector3(0, 0.058, -0.86), "two": true},
	"carbine": {"name": "ปืนไรเฟิลอัตโนมัติ 5.56", "short": "อัตโนมัติ", "ammo": "556", "mag": 30, "dmg": 26.0, "pellets": 1, "rate": 0.105, "reload": 2.0, "range": 110.0, "spread": 1.1, "auto": true, "kick": 0.012, "sfx": "gun_carbine", "muzzle": Vector3(0, 0.05, -0.52), "two": true},
}
const AMMO := {
	"9mm": {"name": "กระสุน 9 มม.", "box": 24, "carry": 60},
	"12g": {"name": "ลูกซอง 12 เกจ", "box": 12, "carry": 36},
	"308": {"name": "กระสุน .308", "box": 10, "carry": 30},
	"556": {"name": "กระสุน 5.56", "box": 60, "carry": 180},
}

static var _mat: StandardMaterial3D

static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.metallic = 0.35
		_mat.roughness = 0.42
	return _mat

static func make_model(id: String) -> MeshInstance3D:
	# Grip at the origin, barrel towards -Z.
	var scene: Node = (load("res://assets/life/gun_%s.glb" % id) as PackedScene).instantiate()
	var src: MeshInstance3D = scene if scene is MeshInstance3D else scene.find_children("*", "MeshInstance3D", true, false)[0]
	var mi := MeshInstance3D.new()
	mi.mesh = src.mesh
	mi.material_override = material()
	mi.visibility_range_end = 60.0
	scene.free()
	return mi
