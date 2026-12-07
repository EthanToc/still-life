class_name Props
extends RefCounted
## Builds furniture out of primitive meshes. Every prop faces +Z (its "front").
## Meshes are sized directly (never scaled) so the object-space texture and
## dither in pixel_lit.gdshader keep a constant texel size.

const SHADER := preload("res://shaders/pixel_lit.gdshader")

const LAYER_WORLD := 1
const LAYER_MIMIC := 2

# name: [base, alt, pattern]   patterns: 0 speckle 1 planks 2 stripes 3 tiles 4 flesh 5 weave
const MATS := {
	"wood": [Color(0.42, 0.28, 0.18), Color(0.33, 0.21, 0.13), 1],
	"wood_dark": [Color(0.27, 0.17, 0.11), Color(0.21, 0.13, 0.08), 1],
	"fabric_red": [Color(0.46, 0.19, 0.17), Color(0.38, 0.15, 0.14), 5],
	"fabric_green": [Color(0.27, 0.35, 0.24), Color(0.22, 0.29, 0.2), 5],
	"fabric_blue": [Color(0.22, 0.27, 0.38), Color(0.18, 0.22, 0.31), 5],
	"metal": [Color(0.5, 0.5, 0.48), Color(0.4, 0.4, 0.39), 0],
	"brass": [Color(0.58, 0.46, 0.24), Color(0.48, 0.37, 0.18), 0],
	"shade": [Color(0.8, 0.72, 0.56), Color(0.72, 0.64, 0.48), 5],
	"pot": [Color(0.36, 0.24, 0.17), Color(0.29, 0.19, 0.13), 0],
	"leaf": [Color(0.22, 0.38, 0.19), Color(0.13, 0.27, 0.12), 0],
	"card": [Color(0.6, 0.46, 0.29), Color(0.52, 0.4, 0.25), 0],
	"white": [Color(0.84, 0.84, 0.8), Color(0.76, 0.76, 0.72), 0],
	"black": [Color(0.07, 0.07, 0.08), Color(0.11, 0.11, 0.12), 0],
	"coat": [Color(0.5, 0.42, 0.3), Color(0.42, 0.35, 0.24), 5],
	"coat2": [Color(0.2, 0.22, 0.28), Color(0.16, 0.18, 0.23), 5],
	"wicker": [Color(0.6, 0.5, 0.32), Color(0.44, 0.35, 0.21), 5],
	"dust_sheet": [Color(0.66, 0.64, 0.58), Color(0.58, 0.56, 0.5), 5],
	"sheet": [Color(0.72, 0.7, 0.64), Color(0.64, 0.62, 0.57), 5],
	"eye": [Color(0.86, 0.84, 0.74), Color(0.74, 0.72, 0.64), 0],
	"pupil": [Color(0.15, 0.1, 0.1), Color(0.2, 0.12, 0.12), 0],
	"wall_living": [Color(0.5, 0.44, 0.33), Color(0.44, 0.38, 0.28), 2],
	"wall_kitchen": [Color(0.55, 0.53, 0.4), Color(0.5, 0.48, 0.36), 0],
	"wall_bed": [Color(0.33, 0.38, 0.42), Color(0.29, 0.33, 0.37), 2],
	"wall_bath": [Color(0.62, 0.66, 0.64), Color(0.5, 0.54, 0.53), 3],
	"wall_hall": [Color(0.45, 0.32, 0.27), Color(0.4, 0.28, 0.23), 2],
	"floor_wood": [Color(0.36, 0.24, 0.15), Color(0.28, 0.18, 0.11), 1],
	"floor_tile": [Color(0.58, 0.56, 0.5), Color(0.32, 0.3, 0.27), 3],
	"ceiling": [Color(0.4, 0.39, 0.36), Color(0.36, 0.35, 0.33), 0],
	"counter": [Color(0.7, 0.68, 0.62), Color(0.6, 0.58, 0.53), 0],
	"mouth": [Color(0.16, 0.03, 0.04), Color(0.08, 0.01, 0.02), 0],
	"flesh": [Color(0.46, 0.38, 0.36), Color(0.16, 0.09, 0.09), 4],
	# the farm
	"grass": [Color(0.2, 0.26, 0.15), Color(0.15, 0.2, 0.11), 0],
	"hedge": [Color(0.11, 0.19, 0.1), Color(0.07, 0.13, 0.07), 0],
	"gravel": [Color(0.46, 0.43, 0.38), Color(0.36, 0.34, 0.3), 0],
	"siding": [Color(0.62, 0.6, 0.54), Color(0.52, 0.5, 0.45), 1],
	"barn": [Color(0.42, 0.16, 0.12), Color(0.34, 0.12, 0.09), 1],
	"roof": [Color(0.24, 0.23, 0.24), Color(0.18, 0.17, 0.18), 3],
	"concrete": [Color(0.42, 0.42, 0.4), Color(0.36, 0.36, 0.34), 0],
	"steel": [Color(0.38, 0.4, 0.42), Color(0.3, 0.32, 0.34), 0],
	"glass": [Color(0.5, 0.58, 0.58), Color(0.4, 0.47, 0.47), 3],
	"straw_floor": [Color(0.42, 0.34, 0.2), Color(0.34, 0.27, 0.15), 5],
	"hay": [Color(0.7, 0.55, 0.24), Color(0.42, 0.31, 0.12), 5],
	"burlap": [Color(0.5, 0.42, 0.3), Color(0.42, 0.35, 0.24), 5],
	"tablecloth": [Color(0.74, 0.7, 0.62), Color(0.6, 0.3, 0.28), 2],
	"car": [Color(0.3, 0.34, 0.4), Color(0.25, 0.28, 0.33), 0],
	"paper": [Color(0.82, 0.78, 0.66), Color(0.74, 0.7, 0.58), 0],
	"wall_casey": [Color(0.4, 0.44, 0.36), Color(0.35, 0.39, 0.32), 2],
	"wall_attic": [Color(0.4, 0.32, 0.22), Color(0.33, 0.26, 0.17), 1],
	"soil": [Color(0.22, 0.16, 0.11), Color(0.17, 0.12, 0.08), 0],
	"tarp": [Color(0.24, 0.3, 0.26), Color(0.19, 0.24, 0.21), 5],
	"brick": [Color(0.38, 0.22, 0.17), Color(0.3, 0.17, 0.13), 3],
}

static var _cache := {}


static func mat(mname: String) -> ShaderMaterial:
	if not _cache.has(mname):
		_cache[mname] = new_mat(mname)
	return _cache[mname]


static func new_mat(mname: String) -> ShaderMaterial:
	var spec: Array = MATS[mname]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("base_color", spec[0])
	m.set_shader_parameter("alt_color", spec[1])
	m.set_shader_parameter("pattern", spec[2])
	return m


# ctx == null: shared materials. ctx is a Dictionary: per-instance copies (mimics).
static func _m(mname: String, ctx) -> ShaderMaterial:
	if ctx == null:
		return mat(mname)
	if not ctx.has(mname):
		ctx[mname] = new_mat(mname)
	return ctx[mname]


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = m
	parent.add_child(mi)
	return mi


## A flat strip (leaf, stem) from `from` along `dir`.
static func blade(parent: Node3D, from: Vector3, dir: Vector3, len: float, width: float, m: Material) -> MeshInstance3D:
	var y := dir.normalized()
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	var b := BoxMesh.new()
	b.size = Vector3(width, len, 0.02)
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = m
	mi.transform = Transform3D(Basis(x, y, z), from + y * len * 0.5)
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(parent, b, pos, m, rot)


static func cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, m: Material, segs := 10) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return _add(parent, c, pos, m)


static func sphere(parent: Node3D, r: float, pos: Vector3, m: Material, h := -1.0) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 if h < 0.0 else h
	s.radial_segments = 10
	s.rings = 6
	return _add(parent, s, pos, m)


static func capsule(parent: Node3D, r: float, h: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 3
	return _add(parent, c, pos, m)


static func collider(parent: Node3D, size: Vector3, center: Vector3, layer := LAYER_WORLD) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = center
	body.add_child(cs)
	parent.add_child(body)
	return body


## A box with a collider, for walls, counters and other big solids.
static func solid(parent: Node3D, size: Vector3, pos: Vector3, m: Material) -> void:
	box(parent, size, pos, m)
	collider(parent, size, pos)


# Approximate height of each prop (used for visibility checks).
const HEIGHT := {
	"lamp": 2.0, "plant": 1.6, "armchair": 1.0, "coat_rack": 1.8, "boxes": 0.75, "laundry": 0.5,
}

# How far back (metres behind its centre, toward the wall) the hide gives way
# to flesh. Only the rear of each disguise is wrong, so from the front and
# most side angles it passes.
const FLESH_CUT := {
	"lamp": -0.12, "plant": -0.2, "armchair": -0.26, "coat_rack": -0.08, "boxes": -0.14, "laundry": -0.2,
}

# Where a mimic hides its three eyes on each body: the back, away from the front.
const EYES := {
	"lamp": [Vector3(-0.08, 1.6, -0.2), Vector3(0.0, 1.53, -0.24), Vector3(0.08, 1.6, -0.2)],
	"plant": [Vector3(-0.12, 1.06, -0.39), Vector3(0.0, 0.96, -0.42), Vector3(0.12, 1.06, -0.39)],
	"armchair": [Vector3(-0.15, 0.82, -0.42), Vector3(0.0, 0.72, -0.42), Vector3(0.15, 0.82, -0.42)],
	"coat_rack": [Vector3(-0.08, 1.42, -0.17), Vector3(0.0, 1.32, -0.19), Vector3(0.08, 1.42, -0.17)],
	"boxes": [Vector3(-0.12, 0.3, -0.22), Vector3(0.0, 0.22, -0.22), Vector3(0.12, 0.3, -0.22)],
}


static func build(type: String, ctx = null, layer := LAYER_WORLD) -> Node3D:
	var n := Node3D.new()
	n.name = type
	n.set_meta("prop", type)  # the name gets a number when there are two
	match type:
		"lamp":
			# a tall floor lamp: splayed feet, a thick turned column, a deep shade
			for i in 3:
				var a := TAU * i / 3.0
				blade(n, Vector3(0, 0.12, 0), Vector3(cos(a), -0.35, sin(a)), 0.3, 0.05, _m("brass", ctx))
			cyl(n, 0.06, 0.08, 1.6, Vector3(0, 0.85, 0), _m("brass", ctx), 8)
			sphere(n, 0.08, Vector3(0, 0.95, 0), _m("brass", ctx))
			cyl(n, 0.2, 0.38, 0.36, Vector3(0, 1.82, 0), _m("shade", ctx), 12)
			collider(n, Vector3(0.45, 2.0, 0.45), Vector3(0, 1.0, 0), layer)
		"plant":
			# a big floor plant: a tall pot, a few woody stems and a fan of
			# long leaves. A whole body could squat in the pot and fan out.
			cyl(n, 0.27, 0.2, 0.55, Vector3(0, 0.275, 0), _m("pot", ctx), 12)
			for st in [[-0.06, 0.04, -0.15], [0.07, -0.03, 0.12], [0.0, 0.06, 0.02]]:
				blade(n, Vector3(st[0], 0.5, st[1]), Vector3(st[2], 1, st[1]), 0.55, 0.03, _m("pot", ctx))
			for i in 7:
				var a := TAU * i / 7.0 + 0.2
				var d := Vector3(cos(a) * 0.55, 1.0, sin(a) * 0.55)
				blade(n, Vector3(0, 1.02, 0) + d.normalized() * 0.05, d, 0.72, 0.16, _m("leaf", ctx))
			for i in 5:
				var a := TAU * i / 5.0 + 0.9
				blade(n, Vector3(0, 1.0, 0), Vector3(cos(a) * 0.3, 1.0, sin(a) * 0.3), 0.45, 0.1, _m("leaf", ctx))
			collider(n, Vector3(0.8, 1.6, 0.8), Vector3(0, 0.8, 0), layer)
		"armchair":
			# Mrs Penner keeps her armchairs under dust sheets
			var f := _m("dust_sheet", ctx)
			box(n, Vector3(0.8, 0.42, 0.75), Vector3(0, 0.21, 0.02), f)
			box(n, Vector3(0.8, 0.62, 0.18), Vector3(0, 0.72, -0.31), f)
			box(n, Vector3(0.15, 0.24, 0.72), Vector3(-0.4, 0.54, 0.02), f)
			box(n, Vector3(0.15, 0.24, 0.72), Vector3(0.4, 0.54, 0.02), f)
			collider(n, Vector3(0.95, 1.0, 0.82), Vector3(0, 0.5, 0), layer)
		"coat_rack":
			cyl(n, 0.2, 0.22, 0.05, Vector3(0, 0.025, 0), _m("wood", ctx))
			cyl(n, 0.03, 0.03, 1.75, Vector3(0, 0.9, 0), _m("wood", ctx), 6)
			sphere(n, 0.05, Vector3(0, 1.8, 0), _m("wood", ctx))
			capsule(n, 0.16, 0.85, Vector3(-0.1, 1.28, 0.04), _m("coat", ctx))
			capsule(n, 0.14, 0.7, Vector3(0.12, 1.35, -0.02), _m("coat2", ctx))
			collider(n, Vector3(0.5, 1.85, 0.4), Vector3(0, 0.92, 0), layer)
		"boxes":
			box(n, Vector3(0.55, 0.4, 0.42), Vector3(0, 0.2, 0), _m("card", ctx))
			box(n, Vector3(0.42, 0.32, 0.36), Vector3(0.03, 0.56, 0.01), _m("card", ctx), Vector3(0, 0.25, 0))
			collider(n, Vector3(0.58, 0.75, 0.45), Vector3(0, 0.37, 0), layer)
		"laundry":
			# a real heap of washing, for the sitter to copy
			sphere(n, 0.38, Vector3(0, 0.16, 0), _m("sheet", ctx), 0.36)
			capsule(n, 0.07, 0.6, Vector3(-0.2, 0.2, 0.15), _m("fabric_red", ctx)).rotation = Vector3(0.3, 0.4, 1.4)
			capsule(n, 0.08, 0.7, Vector3(0.18, 0.28, -0.05), _m("fabric_blue", ctx)).rotation = Vector3(0.2, -0.6, 1.3)
			sphere(n, 0.2, Vector3(0.12, 0.33, 0.05), _m("sheet", ctx), 0.22)
			collider(n, Vector3(0.85, 0.45, 0.75), Vector3(0, 0.22, 0), layer)
		"sofa":
			var s := _m("fabric_red", ctx)
			box(n, Vector3(2.0, 0.42, 0.85), Vector3(0, 0.21, 0), s)
			box(n, Vector3(2.0, 0.5, 0.2), Vector3(0, 0.67, -0.33), s)
			box(n, Vector3(0.18, 0.22, 0.85), Vector3(-0.92, 0.53, 0), s)
			box(n, Vector3(0.18, 0.22, 0.85), Vector3(0.92, 0.53, 0), s)
			collider(n, Vector3(2.0, 0.9, 0.85), Vector3(0, 0.45, 0), layer)
		"coffee_table":
			box(n, Vector3(1.1, 0.06, 0.6), Vector3(0, 0.42, 0), _m("wood", ctx))
			for x in [-0.48, 0.48]:
				for z in [-0.24, 0.24]:
					box(n, Vector3(0.05, 0.4, 0.05), Vector3(x, 0.2, z), _m("wood", ctx))
			collider(n, Vector3(1.1, 0.45, 0.6), Vector3(0, 0.22, 0), layer)
		"tv":
			box(n, Vector3(1.3, 0.5, 0.42), Vector3(0, 0.25, 0), _m("wood_dark", ctx))
			box(n, Vector3(0.9, 0.6, 0.35), Vector3(0, 0.8, -0.02), _m("black", ctx))
			collider(n, Vector3(1.3, 1.1, 0.42), Vector3(0, 0.55, 0), layer)
		"fridge":
			box(n, Vector3(0.75, 1.85, 0.68), Vector3(0, 0.925, 0), _m("white", ctx))
			box(n, Vector3(0.04, 0.4, 0.04), Vector3(0.3, 1.2, 0.36), _m("metal", ctx))
			collider(n, Vector3(0.75, 1.85, 0.68), Vector3(0, 0.925, 0), layer)
		"table":
			box(n, Vector3(1.4, 0.06, 0.9), Vector3(0, 0.74, 0), _m("wood", ctx))
			for x in [-0.62, 0.62]:
				for z in [-0.38, 0.38]:
					box(n, Vector3(0.06, 0.72, 0.06), Vector3(x, 0.36, z), _m("wood", ctx))
			for side in [-1.0, 1.0]:
				box(n, Vector3(0.42, 0.05, 0.42), Vector3(0, 0.45, side * 0.72), _m("wood_dark", ctx))
				box(n, Vector3(0.42, 0.5, 0.05), Vector3(0, 0.72, side * 0.92), _m("wood_dark", ctx))
			collider(n, Vector3(1.4, 0.8, 1.9), Vector3(0, 0.4, 0), layer)
		"bed":
			# raised on legs: there's room to lie underneath
			box(n, Vector3(1.6, 0.14, 2.1), Vector3(0, 0.28, 0), _m("wood_dark", ctx))
			for lx in [-0.74, 0.74]:
				for lz in [-0.98, 0.98]:
					box(n, Vector3(0.08, 0.22, 0.08), Vector3(lx, 0.11, lz), _m("wood_dark", ctx))
			box(n, Vector3(1.62, 0.2, 0.02), Vector3(0, 0.38, 1.06), _m("sheet", ctx))
			box(n, Vector3(1.5, 0.15, 2.0), Vector3(0, 0.42, 0.02), _m("sheet", ctx))
			box(n, Vector3(1.6, 0.9, 0.08), Vector3(0, 0.45, -1.04), _m("wood_dark", ctx))
			box(n, Vector3(0.6, 0.12, 0.35), Vector3(-0.38, 0.55, -0.78), _m("white", ctx))
			box(n, Vector3(0.6, 0.12, 0.35), Vector3(0.38, 0.55, -0.78), _m("white", ctx))
			box(n, Vector3(1.55, 0.08, 1.2), Vector3(0, 0.53, 0.38), _m("fabric_blue", ctx))
			collider(n, Vector3(1.6, 0.6, 2.1), Vector3(0, 0.3, 0), layer)
		"dresser":
			box(n, Vector3(1.0, 1.0, 0.48), Vector3(0, 0.5, 0), _m("wood", ctx))
			for y in [0.22, 0.52, 0.82]:
				box(n, Vector3(0.9, 0.24, 0.02), Vector3(0, y, 0.25), _m("wood_dark", ctx))
			collider(n, Vector3(1.0, 1.0, 0.48), Vector3(0, 0.5, 0), layer)
		"toilet":
			box(n, Vector3(0.4, 0.4, 0.5), Vector3(0, 0.2, 0.05), _m("white", ctx))
			box(n, Vector3(0.45, 0.45, 0.2), Vector3(0, 0.62, -0.2), _m("white", ctx))
			collider(n, Vector3(0.45, 0.85, 0.65), Vector3(0, 0.42, 0), layer)
		"sink":
			box(n, Vector3(0.6, 0.85, 0.45), Vector3(0, 0.425, 0), _m("white", ctx))
			cyl(n, 0.02, 0.02, 0.2, Vector3(0, 0.95, -0.15), _m("metal", ctx), 6)
			collider(n, Vector3(0.6, 0.9, 0.45), Vector3(0, 0.45, 0), layer)
		"phone_table":
			box(n, Vector3(0.45, 0.04, 0.45), Vector3(0, 0.8, 0), _m("wood", ctx))
			box(n, Vector3(0.06, 0.78, 0.06), Vector3(0, 0.39, 0), _m("wood", ctx))
			box(n, Vector3(0.22, 0.08, 0.16), Vector3(0, 0.86, 0), _m("black", ctx))
			box(n, Vector3(0.24, 0.05, 0.06), Vector3(0, 0.93, -0.04), _m("black", ctx))
			collider(n, Vector3(0.45, 0.95, 0.45), Vector3(0, 0.47, 0), layer)
		_:
			push_warning("unknown prop " + type)
	return n


## Three milky eyes on the back of a mimic. Never part of the hide shader.
static func eyes(parent: Node3D, type: String) -> void:
	for p in EYES.get(type, []):
		sphere(parent, 0.032, p, mat("eye"))
		var back: Vector3 = p + Vector3(0, 0, -0.03)
		sphere(parent, 0.014, back, mat("pupil"))
