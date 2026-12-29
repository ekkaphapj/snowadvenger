class_name Armor
extends RefCounted
## The three polar armour suits of the expedition truck: how they look, on people and on their rack.
## What wearing one does is in GameState. All of it comes from the battery: a flat suit is only a coat of paint.

const COUNT := 3
const FAST := 1.3        # walking and running outside
const TOUGH := 0.45      # share of every blow that still gets through
const TIRING := 0.5      # its motors do half the walking: stamina lasts twice as long
const HUNGRY := 0.5      # and so does a meal
# The battery, in percent per second. It fills up only on the rack inside a truck.
const USE_OUT := 0.50    # in the cold
const USE_IN := 0.06     # inside, warm
const USE_RUN := 0.35    # on top, while running
const USE_BLOW := 0.35   # for every point of a blow
const CHARGE := 1.6

const UNDER := Color(0.055, 0.060, 0.070) # what the expedition suit is dyed below the plates

static func _material(suit_color: Color, charge: float = 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/armor.gdshader")
	# The lights are the colour of the suit its owner chose, but always bright enough to be a light.
	var hue := Color.from_hsv(suit_color.h, 0.0 if suit_color.s < 0.12 else clampf(suit_color.s, 0.72, 0.94), 1.0)
	m.set_shader_parameter("glow", hue if hue.s > 0.0 else Color(0.72, 0.90, 1.0))
	m.set_shader_parameter("paint", Color.from_hsv(suit_color.h, suit_color.s, maxf(suit_color.v, 0.40)))
	m.set_shader_parameter("charge", charge)
	return m

## Puts the armour over somebody's expedition suit, or takes it off again.
static func dress(model: Node3D, gender: String, on: bool) -> void:
	var sk := Looks.skeleton(model)
	var suit: MeshInstance3D = sk.get_node("Suit")
	var mi: MeshInstance3D = sk.get_node_or_null("Armor")
	if mi == null and on:
		mi = MeshInstance3D.new()
		mi.name = "Armor"
		mi.mesh = load("res://assets/life/armor_%s.res" % gender)
		mi.skin = suit.skin
		mi.visibility_range_end = 130.0
		sk.add_child(mi)
		mi.skeleton = NodePath("..")
	if mi and on != bool(suit.get_meta("under", false)):
		suit.set_meta("under", on)
		if on:
			var own: ShaderMaterial = suit.get_surface_override_material(0)
			suit.set_meta("own", own)
			mi.material_override = _material(own.get_shader_parameter("cloth_color"))
			suit.set_surface_override_material(0, Looks.suit_material(UNDER))
		else:
			suit.set_surface_override_material(0, suit.get_meta("own"))
	if mi:
		mi.visible = on
	var head := sk.get_node_or_null("Head") as MeshInstance3D # closed helmet: hair and face are not drawn
	if head:
		head.visible = not on

## The lights and the gauge on somebody's armour follow its battery (percent).
static func show_power(model: Node3D, power: float) -> void:
	var mi := Looks.skeleton(model).get_node_or_null("Armor") as MeshInstance3D
	if mi and mi.visible and mi.material_override:
		mi.material_override.set_shader_parameter("charge", power * 0.01)

## The rack inside a truck; returns the suits, so that the ones in use can be hidden.
static func rack(p: Node3D, at: Vector3, step: float, turn: float) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for i in range(COUNT):
		var x := at.x + i * step
		Decor.box(p, Vector3(step - 0.05, 0.05, 0.44), Vector3(x, at.y + 0.025, at.z), "dark")
		Decor.box(p, Vector3(step - 0.10, 0.012, 0.03), Vector3(x, at.y + 0.055, at.z - 0.19), "orange")
		Decor.box(p, Vector3(0.05, 1.50, 0.04), Vector3(x, at.y + 0.80, at.z + 0.20), "steel")
		Decor.box(p, Vector3(0.24, 0.05, 0.05), Vector3(x, at.y + 1.44, at.z + 0.18), "steel")
		var mi := MeshInstance3D.new()
		mi.mesh = load("res://assets/life/armor_rack.res")
		mi.material_override = _material(Color(0.10, 0.62, 0.95))
		mi.position = Vector3(x, at.y + 0.055, at.z)
		mi.rotation_degrees.y = 180.0 + turn
		mi.scale = Vector3.ONE * 0.93
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.add_child(mi)
		out.append(mi)
	return out
