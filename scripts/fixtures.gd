class_name Fixtures
extends RefCounted
## Every house, porch, yard and barn light gets a visible fixture built round
## the light itself: a cord to the ceiling, a bulb exactly where the light
## shines from, a shade (or bare bulb, or hood) that glows, and a faint halo.
## The fixture is a child of the light node, so it goes dark with the power
## cut, the circuit switches and the flicker, and the light never has to move
## (circuits are chosen by the light's height).
##
## Ethan, 2026-12-11: "the lights in rooms don't actually look like the light's
## coming from them".

const BULB_R := 0.055

static var _halo_tex: GradientTexture2D


## kind: "shade" (paper shade, open at the bottom), "bare" (a bulb on a cord),
## "hood" (a metal hood over the bulb, for the yard lamp).
static func add(light: Light3D, ceil_y: float, kind := "shade") -> void:
	var root := Node3D.new()
	root.name = "Fixture"
	light.add_child(root)
	var glow := light.light_color.lerp(Color(1, 1, 1), 0.45)
	var cord_top := ceil_y - light.position.y
	var shade_top := 0.0
	match kind:
		"shade":
			shade_top = 0.09
			_cone(root, 0.05, 0.19, 0.15, 0.015, glow * 0.62, false, 14)   # the shade, lit from inside
			_cone(root, 0.048, 0.183, 0.145, 0.016, glow * 1.0, true, 14)  # its bright inner face
		"hood":
			shade_top = 0.07
			_cone(root, 0.05, 0.3, 0.12, 0.01, Color(0.16, 0.16, 0.17), false, 10)
			_cone(root, 0.048, 0.285, 0.115, 0.011, glow, true, 10)
		_:
			shade_top = 0.1
			var sock := Props.cyl(root, 0.026, 0.026, 0.07, Vector3(0, 0.075, 0), Props.mat("black"), 8)
			sock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# bulb: unshaded so it reads as the source
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = glow.lerp(Color(1, 1, 1), 0.55)
	var bulb := Props.sphere(root, BULB_R, Vector3.ZERO, bm)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# cord and ceiling rose
	var cl := cord_top - shade_top
	if cl > 0.04:
		var cord := Props.box(root, Vector3(0.012, cl, 0.012), Vector3(0, shade_top + cl * 0.5, 0), Props.mat("black"))
		cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind != "hood":
			var rose := Props.cyl(root, 0.06, 0.06, 0.025, Vector3(0, cord_top - 0.0125, 0), Props.mat("black"), 10)
			rose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a small soft halo round the bulb (billboard, additive, hidden behind walls)
	var halo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	halo.mesh = q
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_texture = _halo()
	hm.albedo_color = Color(glow.r, glow.g, glow.b, 0.5)
	hm.no_depth_test = false
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)


static func _halo() -> GradientTexture2D:
	if _halo_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.9))
		g.set_color(1, Color(1, 1, 1, 0.0))
		g.add_point(0.25, Color(1, 1, 1, 0.35))
		_halo_tex = GradientTexture2D.new()
		_halo_tex.gradient = g
		_halo_tex.fill = GradientTexture2D.FILL_RADIAL
		_halo_tex.fill_from = Vector2(0.5, 0.5)
		_halo_tex.fill_to = Vector2(1.0, 0.5)
		_halo_tex.width = 32
		_halo_tex.height = 32
	return _halo_tex


## An open-bottomed cone, centred `y` above the bulb. Unshaded so it glows.
static func _cone(parent: Node3D, r_top: float, r_bot: float, h: float, y: float, col: Color, inner: bool, segs: int) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	c.cap_bottom = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	if inner:
		mat.cull_mode = BaseMaterial3D.CULL_FRONT   # only the inside faces show
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = mat
	mi.position = Vector3(0, y + h * 0.5 - 0.06, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## Called once the house is dressed: picks each light's fixture by where it is.
static func build_all(info: Dictionary) -> void:
	var done := {}
	var all: Array = []
	for l in info.lights + info.yard_lights:
		all.append(l.node)
	if info.has("barn_lamp") and info.barn_lamp is Light3D:
		all.append(info.barn_lamp)
	for n in all:
		if done.has(n) or not (n is Light3D):
			continue
		done[n] = true
		var l: Light3D = n
		var p := l.position
		if l == info.get("keypad_led"):
			continue
		if p.y < 0.0:                               # cellar: bare bulb under the floor joists
			add(l, 0.0, "bare")
		elif p.y > 6.0:                             # attic: bulb off the ridge
			add(l, p.y + 0.45, "bare")
		elif p.x > 6.4:                             # garage: bare bulbs, tall room
			add(l, 3.2, "bare")
		elif p.z > 0.0 and p.y > 3.5:               # the yard lamp: hood on the pole top
			add(l, p.y + 0.2, "hood")
		elif p.z > -1.0 and p.y < 2.7 and absf(p.x) < 3.0 and p.z > 0.0:
			add(l, 2.69, "shade")                   # porch, under the porch roof
		elif p.z < -40.0:                           # barn work lamp, hung from a rafter
			add(l, 3.2, "bare")
		elif p.y > Farm.UP:
			add(l, Farm.UP + Farm.H, "shade")
		else:
			add(l, Farm.H, "shade")
