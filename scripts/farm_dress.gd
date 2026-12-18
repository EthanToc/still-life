class_name FarmDress
extends RefCounted
## The furnishing and dressing pass over the farmhouse: furniture and clutter,
## curtains, pendant shades on the ceiling lights, a light tint per room, and
## water stains / peeling paper. Everything is built from primitives like the
## rest of the farm. Called once from Farm.build, after the nav graph exists.
## Solid pieces keep clear of the nav links (tools/farm_check.gd checks).

const UP := 2.8

var f: Farm
var rng := RandomNumberGenerator.new()


static func run(farm: Farm) -> void:
	var d := FarmDress.new()
	d.f = farm
	d.rng.seed = 5821
	d.dress()


func dress() -> void:
	_hall()
	_dining()
	_kitchen()
	_living()
	_study()
	_bath()
	_casey()
	_orla()
	_sewing()
	_bath_up()
	_landing()
	_garage()
	_barn()
	_greenhouse()
	_rear()
	_curtains()
	_cobwebs()
	_tints()
	Fixtures.build_all(f.info)
	_grime()
	_spots()
	_tidy_decals()


# ------------------------------------------------------------ helpers

func m(n: String) -> ShaderMaterial:
	return Props.mat(n)


## Materials of loose dressing boxes that are baked into the static meshes. Not
## the decals (stain, peel, mold: pruned near openings), dust sheets or glass.
const MERGE_MATS := ["wood", "wood_dark", "paper", "fabric_red", "fabric_green", "fabric_blue", "coat", "coat2", "tablecloth", "brass", "metal", "black", "shade", "white"]


## A box with no collision.
func b(size: Vector3, pos: Vector3, mat: String, rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	if parent == null and mat in MERGE_MATS:
		f.sbox(size, pos, mat, rot)
		return null
	return Props.box(parent if parent else f.root, size, pos, m(mat), rot)


func cy(r_top: float, r_bot: float, h: float, pos: Vector3, mat: String, parent: Node3D = null, segs := 10) -> MeshInstance3D:
	return Props.cyl(parent if parent else f.root, r_top, r_bot, h, pos, m(mat), segs)


## An empty node standing on the floor at `pos`, front towards +Z turned by yaw.
func node(pos: Vector3, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	f.root.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	return n


func solid(n: Node3D, size: Vector3, centre: Vector3) -> void:
	Props.collider(n, size, centre)


func pick(a: Array):
	return a[rng.randi() % a.size()]


## Rows of books on one shelf, in coloured runs with the odd gap and leaner.
func books(n: Node3D, x0: float, x1: float, y: float, z: float, gap_h: float) -> void:
	var x := x0
	while x < x1 - 0.06:
		if rng.randf() < 0.15:
			x += rng.randf_range(0.05, 0.14)
			continue
		var w := minf(rng.randf_range(0.1, 0.24), x1 - x)
		var h := minf(rng.randf_range(0.17, 0.3), gap_h - 0.04)
		var mat: String = pick(["fabric_red", "fabric_green", "fabric_blue", "wood_dark", "card", "coat2", "pot"])
		b(Vector3(w, h, 0.17), Vector3(x + w * 0.5, y + h * 0.5, z), mat, Vector3.ZERO, n)
		x += w + 0.01
		if rng.randf() < 0.12 and x < x1 - 0.15:
			# one leaning on the last
			b(Vector3(0.04, h, 0.16), Vector3(x + 0.06, y + h * 0.5, z), pick(["fabric_red", "card"]), Vector3(0, 0, 0.28), n)
			x += 0.14


func bookcase(pos: Vector3, yaw: float, w: float, h: float, d: float, shelves := 4) -> Node3D:
	var n := node(pos, yaw)
	b(Vector3(0.03, h, d), Vector3(-w * 0.5 + 0.015, h * 0.5, 0), "wood_dark", Vector3.ZERO, n)
	b(Vector3(0.03, h, d), Vector3(w * 0.5 - 0.015, h * 0.5, 0), "wood_dark", Vector3.ZERO, n)
	b(Vector3(w, h, 0.02), Vector3(0, h * 0.5, -d * 0.5 + 0.01), "wood_dark", Vector3.ZERO, n)
	var gap := (h - 0.1) / shelves
	for k in shelves + 1:
		var y := 0.08 + k * gap
		b(Vector3(w - 0.04, 0.03, d - 0.02), Vector3(0, y, 0.0), "wood", Vector3.ZERO, n)
		if k < shelves:
			books(n, -w * 0.5 + 0.05, w * 0.5 - 0.05, y + 0.015, -0.02, gap)
	solid(n, Vector3(w, h, d), Vector3(0, h * 0.5, 0))
	return n


func trunk(pos: Vector3, yaw: float) -> void:
	var n := node(pos, yaw)
	# an open box with a lid you lift (FurnitureFill / PhysLid)
	FurnitureFill.chest(n, 0.9, 0.36, 0.5, "wood_dark", "wood", FurnitureFill.ROOM_THROW, ["fabric_red", "sheet", "paper", "fabric_blue"], 0.1)
	for x in [-0.3, 0.3]:
		b(Vector3(0.05, 0.3, 0.012), Vector3(x, 0.2, 0.256), "brass", Vector3.ZERO, n)
	b(Vector3(0.06, 0.08, 0.03), Vector3(0, 0.34, 0.26), "brass", Vector3.ZERO, n)


func cabinet(pos: Vector3, yaw: float, w: float, h: float, d: float, mat: String, drawers: int, theme := "study") -> Node3D:
	var n := node(pos, yaw)
	# its drawers open (FurnitureFill); a tall wooden one only below the glazing
	if mat == "metal":
		FurnitureFill.drawers_on(n, w, h, d, drawers, theme, mat)
	elif h > 1.0:
		FurnitureFill.drawers_on(n, w, 0.72, d, 2, theme, mat)
	else:
		FurnitureFill.drawers_on(n, w, h, d, drawers, theme, mat)
	if mat == "metal":
		b(Vector3(w, h, d), Vector3(0, h * 0.5, 0), mat, Vector3.ZERO, n)
		# (no painted-on fronts or handles: the real drawers are the fronts)
	else:
		Cc0.kenney(n, "cabinetBedDrawer", Vector3(w, h, d), Vector3(0, h * 0.5, 0))
	solid(n, Vector3(w, h, d), Vector3(0, h * 0.5, 0))
	return n


func umbrella_stand(pos: Vector3) -> void:
	var n := node(pos)
	cy(0.12, 0.1, 0.5, Vector3(0, 0.25, 0), "pot", n, 10)
	for k in 3:
		var a := k * 2.1
		var u := b(Vector3(0.022, 0.85, 0.022), Vector3(cos(a) * 0.03, 0.62, sin(a) * 0.03), "black", Vector3(sin(a) * 0.12, 0, -cos(a) * 0.12), n)
		Props.sphere(n, 0.03, u.position + Vector3(0, 0.43, 0), m("wood_dark"))
	solid(n, Vector3(0.26, 0.6, 0.26), Vector3(0, 0.3, 0))


func tub(pos: Vector3, yaw: float) -> void:
	var n := node(pos, yaw)
	n.add_child(Props.build("tub"))   # modelled in tools/blender/build_farm_props.py


## A shower curtain hung half across, pooled in folds: a standing shape.
func tub_curtain(x: float, z: float, along_z := false) -> void:
	for k in 4:
		var o := Vector3(x, 1.05, z)
		var fold := Vector3(0.0, 0.0, 0.0)
		fold.x = (k - 1.5) * 0.17 if not along_z else (0.0 if k % 2 == 0 else 0.03)
		fold.z = (0.0 if k % 2 == 0 else 0.03) if not along_z else (k - 1.5) * 0.17
		b(Vector3(0.2 if not along_z else 0.015, 1.5, 0.015 if not along_z else 0.2), o + fold, "sheet", Vector3(0, 0, 0.02 * (k - 1.5)))
	b(Vector3(0.9 if not along_z else 0.02, 0.02, 0.02 if not along_z else 0.9), Vector3(x, 1.82, z), "metal")


func dress_form(pos: Vector3, yaw: float, cloth: String) -> void:
	var n := node(pos, yaw)
	for a in [0.0, 2.1, 4.2]:
		b(Vector3(0.3, 0.025, 0.04), Vector3(cos(a) * 0.12, 0.02, sin(a) * 0.12), "wood_dark", Vector3(0, -a, 0), n)
	cy(0.02, 0.02, 0.9, Vector3(0, 0.47, 0), "wood_dark", n, 6)
	cy(0.12, 0.17, 0.5, Vector3(0, 1.1, 0), cloth, n, 10)
	cy(0.15, 0.12, 0.12, Vector3(0, 1.43, 0), cloth, n, 10)
	b(Vector3(0.42, 0.07, 0.16), Vector3(0, 1.5, 0), cloth, Vector3.ZERO, n)
	cy(0.04, 0.05, 0.08, Vector3(0, 1.58, 0), cloth, n, 8)
	Props.sphere(n, 0.025, Vector3(0, 1.66, 0), m("brass"))
	solid(n, Vector3(0.44, 1.7, 0.36), Vector3(0, 0.85, 0))


func sheeted_piano(pos: Vector3, yaw: float) -> void:
	var n := node(pos, yaw)
	n.add_child(Props.build("piano"))   # modelled in tools/blender/build_farm_props.py


func stove(pos: Vector3, yaw: float) -> void:
	var n := node(pos, yaw)
	Cc0.model(n, "stove", Vector3(0.64, 0.93, 0.64), Vector3(0, 0.465, 0))
	solid(n, Vector3(0.64, 0.95, 0.64), Vector3(0, 0.47, 0))


## Pictures that are somebody's, not just frames: tall or wide, hung at
## uneven heights, one a little crooked.
func frame(pos: Vector3, yaw: float, w: float, h: float, tilt := 0.0) -> void:
	var n := node(pos, yaw)
	n.rotation.z = tilt
	n.position = pos
	Cc0.frame(n, w, h)


func lamp_small(pos: Vector3) -> void:
	Cc0.model(f.root, "oil_lamp", Vector3(0.17, 0.44, 0.17), pos + Vector3(0, 0.22, 0))


## Stains, peeling paper and mould are placed by hand along the walls; drop any
## that landed across a doorway, a window or a hung picture (tools: dev_audit).
func _tidy_decals() -> void:
	var decal := [m("peel"), m("mold"), m("stain")]
	var keep_out: Array[AABB] = []
	for d in f.info.doorways:
		keep_out.append(_opening(d.axis, d.c, d.centre - d.width * 0.5 - 0.05, d.centre + d.width * 0.5 + 0.05, d.y0, d.top + 0.05))
	for w in f.info.windows:
		keep_out.append(_opening(w.axis, w.c, w.a - 0.05, w.b + 0.05, w.y0 - 0.05, w.y1 + 0.05))
	# walls that were taken out when the rooms merged (great room, kitchen-dining): decals left there floated
	keep_out.append(AABB(Vector3(1.7, -0.1, -5.0), Vector3(3.8, 3.0, 0.2)))
	keep_out.append(AABB(Vector3(-5.0, -0.1, -6.1), Vector3(2.8, 3.0, 0.22)))
	keep_out.append(AABB(Vector3(-1.7, 0.9, -8.7), Vector3(0.4, 0.5, 0.4)))   # a stain on nothing, beside the stairs
	for fr in f.root.find_children("frame_*", "Node3D", true, false):
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in fr.find_children("*", "MeshInstance3D", true, false):
			var bb := mi.global_transform * mi.mesh.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
		if not first:
			keep_out.append(box.grow(0.03))
	var n := 0
	for mi in f.root.get_children():
		if not (mi is MeshInstance3D) or not (mi.material_override in decal):
			continue
		var mesh: Mesh = mi.mesh
		var bb: AABB = mi.global_transform * mesh.get_aabb()
		if bb.size.y < 0.1 or minf(bb.size.x, bb.size.z) > 0.3:
			continue  # floor stains stay
		for k in keep_out:
			if k.intersects(bb):
				mi.queue_free()
				n += 1
				break


func _opening(axis: String, c: float, a0: float, a1: float, y0: float, y1: float) -> AABB:
	if axis == "x":
		return AABB(Vector3(a0, y0, c - 0.3), Vector3(a1 - a0, y1 - y0, 0.6))
	return AABB(Vector3(c - 0.3, y0, a0), Vector3(0.6, y1 - y0, a1 - a0))


# ------------------------------------------------------------ rooms

func _hall() -> void:
	umbrella_stand(Vector3(-0.95, 0.0, -1.75))
	# a rail of coats by the door, behind the boots
	b(Vector3(0.04, 0.05, 1.0), Vector3(-1.12, 1.72, -0.55), "wood_dark")
	for k in 3:
		var z := -0.28 - k * 0.27
		b(Vector3(0.1, 0.78 - k * 0.06, 0.26), Vector3(-1.04, 1.3 - k * 0.03, z), "coat" if k != 1 else "coat2", Vector3(0, 0, 0.03))
		b(Vector3(0.02, 0.05, 0.02), Vector3(-1.1, 1.69, z), "brass")
	# a mirror and a barometer on the east wall, a runner of dust
	b(Vector3(0.03, 0.74, 0.5), Vector3(-1.165, 1.55, -9.4), "wood_dark")
	b(Vector3(0.036, 0.66, 0.42), Vector3(-1.162, 1.55, -9.4), "glass")
	cy(0.12, 0.12, 0.03, Vector3(1.08, 1.6, -5.8), "brass", null, 12).rotation.z = PI * 0.5
	b(Vector3(0.03, 0.2, 0.2), Vector3(1.1, 1.6, -5.8), "paper")
	frame(Vector3(1.09, 1.55, -8.4), -PI * 0.5, 0.4, 0.5, 0.04)
	frame(Vector3(1.09, 1.5, -9.2), -PI * 0.5, 0.26, 0.32)


func _dining() -> void:
	# sideboard on the north wall, with what's left on it
	var sb := cabinet(Vector3(-4.95, 0, -5.675), 0.0, 1.6, 0.9, 0.45, "wood", 2, "kitchen")
	b(Vector3(1.0, 0.012, 0.28), Vector3(0, 0.906, 0.0), "tablecloth", Vector3.ZERO, sb)
	cy(0.05, 0.035, 0.28, Vector3(-0.55, 1.04, 0.0), "glass", sb, 8)
	Cc0.model(sb, "brass_pot", Vector3(0.24, 0.18, 0.24), Vector3(0.1, 0.99, 0.0))
	for x in [0.5, 0.64]:
		cy(0.012, 0.016, 0.24, Vector3(x, 1.02, 0.02), "brass", sb, 6)
	# the shrouded piano under its sheet, a stool beside it
	sheeted_piano(Vector3(-5.55, 0, -0.95), PI * 0.5)
	cy(0.17, 0.17, 0.05, Vector3(-4.85, 0.48, -0.75), "fabric_red")
	cy(0.03, 0.03, 0.46, Vector3(-4.85, 0.23, -0.75), "wood_dark", null, 6)
	# a low hutch under the clock end of the south wall
	var hu := cabinet(Vector3(-2.2, 0, -0.325), PI, 1.0, 1.3, 0.45, "wood_dark", 3, "kitchen")
	b(Vector3(0.9, 0.5, 0.02), Vector3(0, 1.0, 0.24), "glass", Vector3.ZERO, hu)
	# the table, laid for no-one
	b(Vector3(0.28, 0.006, 1.6), Vector3(-3.6, 0.775, -3.0), "tablecloth", Vector3(0, PI * 0.5, 0))
	for x in [-4.15, -3.1]:
		for z in [-3.3, -2.7]:
			cy(0.1, 0.09, 0.012, Vector3(x, 0.785, z), "white", null, 10)
	for x in [-3.95, -3.3]:
		cy(0.014, 0.018, 0.26, Vector3(x, 0.9, -3.0), "brass", null, 6)
	Cc0.model(f.root, "pot", Vector3(0.28, 0.13, 0.2), Vector3(-3.62, 0.835, -3.1))
	# a mirror and two pictures; one hangs wrong
	frame(Vector3(-5.88, 1.5, -4.35), PI * 0.5, 0.5, 0.7, -0.05)   # not over the west window (z -3.6..-2.4)
	frame(Vector3(-1.6, 1.7, -5.88), 0.0, 0.3, 0.4)   # clear of the kitchen door's casing


func _kitchen() -> void:
	stove(Vector3(-5.59, 0, -9.0), PI * 0.5)
	Cc0.model(f.root, "pot", Vector3(0.26, 0.16, 0.2), Vector3(-5.59, 1.01, -8.9))
	# wall cupboards over the counter
	FurnitureFill.wall_cupboard(f.root, Vector3(-3.4, 0, -11.74), 2.4, 1.625, 2.275, 0.3, 3)   # real doors, shelves inside
	# pots hung on the wall by the stove, a chair pushed in
	for k in 3:
		Cc0.model(f.root, "brass_pot", Vector3(0.14 + 0.02 * k, 0.18, 0.2), Vector3(-5.78, 1.55, -9.9 + k * 0.28), PI * 0.5)
	f._chair(Vector3(-5.35, 0, -10.5), PI * 0.5)
	var lp := f.prop("laundry", Vector3(-1.6, 0, -7.9), 0.0)
	lp.rotation.y = 0.5
	f.prop("plant", Vector3(-1.75, 0, -6.7), 0.3)
	# a sack of something and a crate by the fridge
	Cc0.model(f.root, "carton", Vector3(0.4, 0.34, 0.3), Vector3(-1.62, 0.17, -11.55), 0.4)
	frame(Vector3(-1.32, 1.6, -9.0), PI * 0.5, 0.3, 0.38)


func _living() -> void:
	bookcase(Vector3(1.475, 0, -0.45), PI * 0.5, 0.8, 1.8, 0.35)   # clear of the wide opening (z -0.9..-3.7)
	# the sofa's throw and cushions
	b(Vector3(0.62, 0.05, 0.55), Vector3(3.2, 0.5, -0.8), "fabric_green", Vector3(0, 0.2, 0.06))
	for x in [2.85, 4.35]:
		b(Vector3(0.4, 0.38, 0.12), Vector3(x, 0.62, -0.58), pick(["fabric_blue", "coat", "fabric_green"]), Vector3(0.0, 0.1, 0.12))
	# a dead fire's mantel on the east wall under the pictures
	b(Vector3(0.2, 0.05, 0.9), Vector3(5.78, 1.2, -1.0), "wood_dark")
	Cc0.model(f.root, "vase", Vector3(0.14, 0.26, 0.14), Vector3(5.78, 1.355, -0.7))
	Cc0.model(f.root, "clock", Vector3(0.12, 0.17, 0.3), Vector3(5.78, 1.31, -1.2), -PI * 0.5)
	# a footstool and a basket of wool
	cy(0.19, 0.2, 0.28, Vector3(4.3, 0.14, -1.55), "fabric_red", null, 10)
	Cc0.model(f.root, "basket", Vector3(0.42, 0.2, 0.32), Vector3(2.4, 0.1, -4.55))
	for k in 3:
		Props.sphere(f.root, 0.07, Vector3(2.32 + k * 0.08, 0.24 + (k % 2) * 0.02, -4.55), m(pick(["fabric_red", "fabric_blue", "shade"])))


func _study() -> void:
	bookcase(Vector3(1.375, 0, -8.2), PI * 0.5, 1.3, 1.95, 0.3)
	cabinet(Vector3(1.525, 0, -8.2), PI * 0.5, 0.6, 1.3, 0.42, "metal", 3)
	# Walt's chair, his lamp and ledger on the desk
	f._chair(Vector3(4.6, 0, -7.65), PI)
	lamp_small(Vector3(5.1, 0.78, -8.55))
	b(Vector3(0.3, 0.035, 0.22), Vector3(3.95, 0.8, -8.4), "fabric_red", Vector3(0, 0.3, 0))
	cy(0.1, 0.1, 0.18, Vector3(3.8, 0.87, -8.65), "glass", null, 12)
	# a rug, a waste basket, a map pinned over the desk
	b(Vector3(1.8, 0.012, 1.2), Vector3(4.3, 0.018, -7.2), "fabric_green")
	cy(0.12, 0.09, 0.28, Vector3(5.2, 0.14, -7.85), "wicker", null, 10)
	frame(Vector3(4.6, 1.6, -8.88), 0.0, 0.8, 0.55)
	frame(Vector3(3.6, 1.7, -8.88), 0.0, 0.3, 0.4, -0.04)
	Cc0.model(f.root, "carton", Vector3(0.45, 0.5, 0.5), Vector3(5.5, 0.25, -6.9))


func _bath() -> void:
	tub(Vector3(4.8, 0, -9.485), PI)
	tub_curtain(5.3, -9.78)
	f.prop("laundry", Vector3(4.3, 0, -11.45), 0.8)
	b(Vector3(0.5, 0.06, 0.3), Vector3(2.0, 0.01, -10.2), "fabric_blue")   # bath mat
	b(Vector3(0.5, 0.65, 0.025), Vector3(4.4, 1.8, -11.86), "glass")        # mirror over the sink (was by the door: the door hit it)
	b(Vector3(0.56, 0.71, 0.02), Vector3(4.4, 1.8, -11.875), "wood_dark")


func _casey() -> void:
	var y := UP
	bookcase(Vector3(-5.75, y, -4.55), PI * 0.5, 0.9, 1.6, 0.3, 4)
	trunk(Vector3(-4.6, y, -2.78), 0.0)
	# rug, posters, a jacket over the chair
	b(Vector3(1.6, 0.012, 1.1), Vector3(-4.2, y + 0.018, -3.9), "fabric_blue")
	frame(Vector3(-4.82, y + 1.55, -5.88), 0.0, 0.5, 0.7)
	frame(Vector3(-4.2, y + 1.65, -5.88), 0.0, 0.4, 0.3, 0.05)
	frame(Vector3(-2.3, y + 1.5, -0.12), PI, 0.6, 0.45)   # not over the window (x -4.2..-3.0)
	b(Vector3(0.12, 0.5, 0.36), Vector3(-3.0, y + 0.72, -1.35), "coat", Vector3(0.2, 0, 0))
	b(Vector3(0.3, 0.05, 0.22), Vector3(-2.7, y + 0.78, -0.45), "paper", Vector3(0, 0.2, 0))   # their notebook


func _orla() -> void:
	var y := UP
	f.prop("coat_rack", Vector3(-1.62, y, -11.55), PI * 0.5)
	b(Vector3(0.015, 1.1, 0.55), Vector3(-5.88, y + 1.2, -11.0), "glass")    # a long mirror leaned on the wall
	b(Vector3(0.025, 1.18, 0.62), Vector3(-5.895, y + 1.2, -11.0), "wood_dark")
	b(Vector3(1.4, 0.012, 1.0), Vector3(-3.4, y + 0.018, -9.0), "fabric_red")
	trunk(Vector3(-4.5, y, -6.3), PI)   # against the far wall: it stood in front of the lockbox
	frame(Vector3(-3.4, y + 1.7, -11.88), 0.0, 0.5, 0.4)
	frame(Vector3(-1.32, y + 1.6, -8.5), PI * 0.5, 0.3, 0.4, -0.03)
	cy(0.1, 0.07, 0.2, Vector3(-3.3, y + 0.65, -11.7), "glass", null, 10)


func _sewing() -> void:
	var y := UP
	dress_form(Vector3(2.15, y, -0.95), 0.6, "coat")
	dress_form(Vector3(5.45, y, -3.9), -2.6, "sheet")
	f.prop("lamp", Vector3(1.75, y, -6.6), 0.0)
	b(Vector3(0.4, 1.8, 1.2), Vector3(5.68, y + 0.9, -2.6), "wood_dark")
	for k in 6:
		b(Vector3(0.36, 0.24, 0.3), Vector3(5.64, y + 0.25 + k * 0.28, -2.2 - (k % 3) * 0.32), pick(["fabric_red", "fabric_green", "fabric_blue", "shade", "coat"]))
	Props.collider(f.root, Vector3(0.45, 1.8, 1.2), Vector3(5.68, y + 0.9, -2.6))
	b(Vector3(1.0, 0.012, 1.0), Vector3(3.4, y + 0.018, -4.6), "fabric_green")
	frame(Vector3(3.0, y + 1.6, -7.88), 0.0, 0.5, 0.4)


func _bath_up() -> void:
	var y := UP
	tub(Vector3(4.8, y, -8.52), 0.0)
	tub_curtain(5.3, -8.25 - 0.0)
	f.prop("laundry", Vector3(4.2, y, -11.4), 2.0)
	b(Vector3(0.5, 0.65, 0.025), Vector3(2.9, y + 1.8, -11.86), "glass")
	b(Vector3(0.56, 0.71, 0.02), Vector3(2.9, y + 1.8, -11.875), "wood_dark")


func _landing() -> void:
	var y := UP
	b(Vector3(0.7, 0.012, 3.0), Vector3(0.3, y + 0.018, -2.8), "fabric_red")
	b(Vector3(0.7, 0.012, 2.4), Vector3(0.45, y + 0.018, -9.2), "fabric_red")
	frame(Vector3(1.09, y + 1.6, -4.7), -PI * 0.5, 0.4, 0.5, 0.03)
	frame(Vector3(1.09, y + 1.6, -6.2), -PI * 0.5, 0.26, 0.34)
	frame(Vector3(-1.09, y + 1.6, -4.4), PI * 0.5, 0.3, 0.4)
	cy(0.1, 0.1, 0.03, Vector3(1.08, y + 1.9, -7.4), "brass", null, 12).rotation.z = PI * 0.5   # a wall clock, stopped
	b(Vector3(0.03, 0.13, 0.01), Vector3(1.065, y + 1.93, -7.4), "black")


# ------------------------------------------------------------ the shell

## Curtains on the main house's windows, on the room side.
func _curtains() -> void:
	var mats := ["fabric_red", "fabric_green", "fabric_blue", "coat", "fabric_red", "coat2"]
	var i := 0
	for w in f.info.windows:
		var c: float = w.c
		var a: float = w.a
		var bb: float = w.b
		var axis: String = w.axis
		var ok := false
		if axis == "x" and (is_equal_approx(c, 0.0) or is_equal_approx(c, -12.0) or is_equal_approx(c, -17.2)) and a >= -6.01 and bb <= 6.01:
			ok = true
		if axis == "z" and (is_equal_approx(c, -6.0) or is_equal_approx(c, 6.0)) and a >= -17.21 and bb <= 0.01:
			ok = true
		if not ok:
			continue
		var mid := (a + bb) * 0.5
		var width := bb - a
		var sgn := 1.0   # which way is the room
		if axis == "x":
			sgn = -1.0 if is_equal_approx(c, 0.0) else 1.0
		else:
			sgn = 1.0 if is_equal_approx(c, -6.0) else -1.0
		var off := sgn * (T * 0.5 + 0.06)
		var mat: String = mats[i % mats.size()]
		i += 1
		var top: float = w.y1 + 0.14
		var bot: float = w.y0 - 0.3
		var hgt := top - bot
		var ymid := (top + bot) * 0.5
		var drawn := 0.3 + (0.05 if i % 3 == 0 else 0.0)
		for side in [-1.0, 1.0]:
			for fold in 2:
				var span := drawn * 0.5
				var along: float = mid + side * (width * 0.5 + 0.12 - span * (0.5 + fold) + 0.0)
				var depth: float = off + sgn * 0.02 * fold
				var sz := Vector3(span * 0.9, hgt, 0.04)
				var pos := Vector3(along, ymid, c + depth)
				if axis == "z":
					sz = Vector3(0.04, hgt, span * 0.9)
					pos = Vector3(c + depth, ymid, along)
				# furniture under or in front of the window: hang the curtain above it,
				# or leave it out if it would be hidden
				var low := _curtain_floor(AABB(pos - sz * 0.5, sz), bot, top)
				if low > ymid:
					continue
				if low > bot:
					sz.y = top - low
					pos.y = (top + low) * 0.5
				# hung from its top edge, so it can sway (scripts/world_tells.gd)
				var pivot := Node3D.new()
				f.root.add_child(pivot)
				pivot.position = Vector3(pos.x, pos.y + sz.y * 0.5, pos.z)
				b(sz, Vector3(0, -sz.y * 0.5, 0), mat, Vector3.ZERO, pivot)
				if not f.info.has("sway"):
					f.info["sway"] = []
				f.info.sway.append({"node": pivot, "kind": "curtain", "n": Vector3.RIGHT if axis == "x" else Vector3.BACK,
					"ang": 0.0, "vel": 0.0, "k": 16.0, "c": 1.6, "gain": 1.0, "hang": sz.y})
		var rod := Vector3(width + 0.7, 0.025, 0.025)
		var rp := Vector3(mid, top + 0.05, c + off)
		if axis == "z":
			rod = Vector3(0.025, 0.025, width + 0.7)
			rp = Vector3(c + off, top + 0.05, mid)
		b(rod, rp, "brass")


const T := 0.2


## Cobwebs in the ceiling corners of the rooms nobody uses: thin pale strands,
## one pixel wide. They hang from their corner and stir with the air (doors,
## anything passing close), so one that's moving tells you something moved.
func _cobwebs() -> void:
	var want := {"attic": 3, "cellar": 2, "eaves": 2, "root_cellar": 2, "coal_room": 2, "back_bedroom": 1, "orla": 1,
		"sewing": 1, "pantry": 1, "stair_foot": 1}
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.74, 0.73, 0.68, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.vertex_color_use_as_albedo = true
	var corner_i := 0
	for r in f.info.rooms:
		if not want.has(r.id):
			continue
		var rect: Rect2 = r.rect
		var ins := T * 0.5 + 0.02
		var xs := [rect.position.x + ins, rect.end.x - ins]
		var zs := [rect.position.y + ins, rect.end.y - ins]
		for k in int(want[r.id]):
			corner_i += 1 + int(rng.randi() % 3)
			var sx: float = 1.0 if corner_i % 2 == 0 else -1.0
			var sz: float = 1.0 if (corner_i / 2) % 2 == 0 else -1.0
			var cx: float = xs[0] if sx > 0.0 else xs[1]
			var cz: float = zs[0] if sz > 0.0 else zs[1]
			var corner := Vector3(cx, float(r.y1) - 0.02, cz)
			var pivot := Node3D.new()
			f.root.add_child(pivot)
			pivot.position = corner
			var mi := MeshInstance3D.new()
			mi.mesh = _web_mesh(Vector3(sx, 0, 0), Vector3(0, 0, sz), 0.35 + rng.randf() * 0.25)
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(mi)
			if not f.info.has("sway"):
				f.info["sway"] = []
			var ax := Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5).normalized()
			f.info.sway.append({"node": pivot, "kind": "web", "n": ax, "ang": 0.0, "vel": 0.0, "k": 34.0, "c": 0.9, "gain": 1.6, "hang": 0.4})


## Corner web as lines: strands fanning across the ceiling and both walls from
## the corner, joined by sagging arcs. `ex`, `ez` point away from the corner
## along the two walls' ceiling edges.
func _web_mesh(ex: Vector3, ez: Vector3, radius: float) -> ArrayMesh:
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var down := Vector3.DOWN
	var faces := [[ex, ez, 1.0], [ex, down, 0.7], [ez, down, 0.7]]
	for fc in faces:
		var u: Vector3 = fc[0]
		var v: Vector3 = fc[1]
		var rr: float = radius * float(fc[2])
		var n := -(u + v).normalized()
		var strands := 5
		var ring_a := 0.45
		var ring_b := 0.78
		for si in strands:
			var a := (si / float(strands - 1)) * PI * 0.5
			var dir := (u * cos(a) + v * sin(a)).normalized()
			var jitter := 0.85 + rng.randf() * 0.2
			pts.append(Vector3.ZERO)
			pts.append(dir * rr * jitter)
		for ring in [ring_a, ring_b]:
			for si in strands - 1:
				var a0 := (si / float(strands - 1)) * PI * 0.5
				var a1 := ((si + 1) / float(strands - 1)) * PI * 0.5
				var p0: Vector3 = (u * cos(a0) + v * sin(a0)).normalized() * rr * ring
				var p1: Vector3 = (u * cos(a1) + v * sin(a1)).normalized() * rr * ring
				var mid: Vector3 = (p0 + p1) * 0.5 * 0.9 + Vector3.DOWN * 0.03 * ring
				pts.append(p0)
				pts.append(mid)
				pts.append(mid)
				pts.append(p1)
	for i in pts.size():
		cols.append(Color(1, 1, 1, 1))
		norms.append(Vector3.DOWN)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
	return mesh


## Highest top of any standing prop that cuts into a curtain strip's footprint
## (between `bot` and `top`), or `bot` when nothing does.
func _curtain_floor(strip: AABB, bot: float, top: float) -> float:
	var low := bot
	var foot := AABB(Vector3(strip.position.x, bot, strip.position.z), Vector3(strip.size.x, top - bot, strip.size.z)).grow(0.01)
	for mi in f.root.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3.mesh == null:
			continue
		var bb := m3.global_transform * m3.mesh.get_aabb()
		if bb.size.x > 3.0 or bb.size.z > 3.0 or bb.size.y > 2.0 or bb.size.y < 0.05:
			continue  # walls, floors, skirting, decals
		var mname := m3.material_override
		if mname == m("brass") or mname == m("peel") or mname == m("mold") or mname == m("stain"):
			continue
		if foot.intersects(bb) and bb.end.y > low and bb.end.y < top:
			low = bb.end.y + 0.01
	for e in f._sb_log:
		var bb2: AABB = e.aabb
		if bb2.size.x > 3.0 or bb2.size.z > 3.0 or bb2.size.y > 2.0 or bb2.size.y < 0.05 or e.mat == "brass":
			continue
		if foot.intersects(bb2) and bb2.end.y > low and bb2.end.y < top:
			low = bb2.end.y + 0.01
	return low


const TINTS := {
	"hall": Color(1.0, 0.78, 0.52), "dining": Color(1.0, 0.84, 0.64), "kitchen": Color(0.92, 0.96, 0.72),
	"living": Color(1.0, 0.72, 0.46), "study": Color(0.84, 0.92, 0.62), "bath": Color(0.78, 0.9, 1.0),
	"landing": Color(0.95, 0.82, 0.66), "casey": Color(0.86, 0.84, 1.0), "orla": Color(1.0, 0.72, 0.62),
	"sewing": Color(1.0, 0.92, 0.62), "bath_up": Color(0.72, 0.92, 0.9),
	"mudroom": Color(0.9, 0.95, 0.78), "pantry": Color(1.0, 0.85, 0.58), "back_stair": Color(0.95, 0.82, 0.66),
	"back_bedroom": Color(0.9, 0.84, 1.0), "back_stair_up": Color(0.95, 0.82, 0.66), "eaves": Color(1.0, 0.78, 0.52),
}


## Each room its own colour of light, so you know where you are at a glance.
func _tints() -> void:
	for l in f.info.lights:
		var n: OmniLight3D = l.node
		var p := n.position
		for r in f.info.rooms:
			var rect: Rect2 = r.rect
			if rect.has_point(Vector2(p.x, p.z)) and p.y > r.y0 and p.y < r.y1 and TINTS.has(r.id):
				n.light_color = TINTS[r.id]


# ------------------------------------------------------------ wear and grime

## Water stains creeping down from the ceiling corners, paper peeling at the
## seams, scuffs and dirt by the doors.
func _grime() -> void:
	# [wall axis, plane, along, floor y, inward sign]
	var stains := [
		["x", -6.0 + 0.0, -1.9, 0.0], ["x", -12.0, -5.2, 0.0], ["z", 6.0, -10.6, 0.0], ["z", -6.0, -9.9, 0.0],
		["z", -6.0, -0.9, UP], ["x", 0.0, 4.6, UP], ["z", 6.0, -3.2, UP], ["x", -12.0, -3.0, UP],
		["z", -1.2, -7.4, 0.0], ["x", -5.0, 5.0, 0.0], ["x", -9.0, 3.8, 0.0],
	]
	for s in stains:
		_stain(s[0], s[1], s[2], s[3])
	# peeling paper: curled strips at the seams
	var peels := [
		["x", -6.0, -5.9, 0.0, 1.0], ["z", -6.0, -0.5, 0.0, -1.0], ["x", -12.0, 5.9, 0.0, 1.0], ["z", 6.0, -9.2, 0.0, 1.0],
		["z", -6.0, -11.6, UP, 1.0], ["x", 0.0, 5.7, UP, 1.0], ["z", 6.0, -0.8, UP, -1.0], ["z", -6.0, -5.5, UP, -1.0],
		["x", -5.0, 4.9, 0.0, 1.0], ["x", -8.6, -1.5, 0.0, 1.0],
	]
	for p in peels:
		_peel(p[0], p[1], p[2], p[3])
	# dirt tracked in by the doors, boot marks, a spill in the kitchen
	for p in [Vector3(0.0, 0.0, -0.8), Vector3(0.3, 0.0, -1.5), Vector3(-0.2, 0.0, -2.3)]:
		b(Vector3(rng.randf_range(0.3, 0.6), 0.003, rng.randf_range(0.3, 0.5)), p + Vector3(0, 0.022, 0), "stain", Vector3(0, rng.randf_range(0, 3), 0))
	b(Vector3(0.7, 0.003, 0.5), Vector3(-3.0, 0.017, -9.8), "stain", Vector3(0, 0.4, 0))
	b(Vector3(0.9, 0.003, 0.4), Vector3(-3.6, UP + 0.017, -9.2), "stain", Vector3(0, 1.0, 0))


## One stain on the room side of a wall: a ceiling blotch with a dribble.
func _stain(axis: String, c: float, along: float, y0: float) -> void:
	var inward := _room_side(axis, c, along)
	var top := y0 + 2.6
	var off: float = inward * (0.1 + 0.014)
	var parts := [[0.0, 0.0, 0.7, 0.4], [0.18, -0.1, 0.5, 0.35], [-0.2, -0.04, 0.4, 0.3]]
	for pr in parts:
		var sz := Vector3(pr[2], pr[3], 0.004)
		var pos := Vector3(along + pr[0], top - 0.2 + pr[1], c + off)
		if axis == "z":
			sz = Vector3(0.004, pr[3], pr[2])
			pos = Vector3(c + off, top - 0.2 + pr[1], along + pr[0])
		b(sz, pos, "stain", Vector3(0, 0, rng.randf_range(-0.2, 0.2)) if axis == "x" else Vector3(rng.randf_range(-0.2, 0.2), 0, 0))
	var drip := rng.randf_range(0.6, 1.3)
	var dsz := Vector3(0.07, drip, 0.004)
	var dpos := Vector3(along + 0.1, top - 0.4 - drip * 0.5, c + off)
	if axis == "z":
		dsz = Vector3(0.004, drip, 0.07)
		dpos = Vector3(c + off, top - 0.4 - drip * 0.5, along + 0.1)
	b(dsz, dpos, "stain")


func _peel(axis: String, c: float, along: float, y0: float) -> void:
	var inward := _room_side(axis, c, along)
	var off: float = inward * (0.1 + 0.03)
	var h := rng.randf_range(0.5, 0.9)
	var y := y0 + 1.7 - h * 0.5 + rng.randf_range(-0.3, 0.3)
	var sz := Vector3(0.2, h, 0.01)
	var pos := Vector3(along, y, c + off)
	var rot := Vector3(0.0, 0.0, 0.0)
	if axis == "x":
		rot = Vector3(-inward * 0.35, 0, rng.randf_range(-0.1, 0.1))
	else:
		sz = Vector3(0.01, h, 0.2)
		pos = Vector3(c + off, y, along)
		rot = Vector3(rng.randf_range(-0.1, 0.1), 0, inward * 0.35)
	b(sz, pos, "peel", rot)
	var pz := pos
	if axis == "x":
		pz.z = c + inward * 0.104
		b(Vector3(0.22, h, 0.004), pz, "mold")
	else:
		pz.x = c + inward * 0.104
		b(Vector3(0.004, h, 0.22), pz, "mold")


## Which side of a wall plane the room is, from the position along it.
func _room_side(axis: String, c: float, along: float) -> float:
	if axis == "x":
		# walls along x at z = c: stand a little to the middle of the house
		if is_equal_approx(c, 0.0):
			return -1.0
		if is_equal_approx(c, -12.0):
			return 1.0
		if is_equal_approx(c, -5.0) or is_equal_approx(c, -9.0):
			return 1.0
		if is_equal_approx(c, -8.6):
			return 1.0
		return 1.0
	if is_equal_approx(c, -6.0):
		return 1.0
	if is_equal_approx(c, 6.0):
		return -1.0
	return -1.0


# ------------------------------------------------------------ for the creature

## Places beside the new real lamps, plants, racks and chairs where it can
## stand in as a second one, and corners the new furniture makes.
func _spots() -> void:
	f._spot("greenhouse", Vector3(-16.2, 0, -7.4), ["plant", "lamp", "scarecrow"], Vector3(-11.0, 0, -7.5))
	f._spot("garage", Vector3(15.4, 0, -2.3), ["laundry", "tarp"], Vector3(13.0, 0, -3.0))
	f._spot("barn", Vector3(-1.9, 0, -53.6), ["laundry", "feed_sack"], Vector3(0.0, 0, -48.5))
	f._spot("kitchen", Vector3(-2.85, 0, -6.75), ["plant", "lamp", "laundry"], Vector3(-3.6, 0, -9.5))
	f._spot("study", Vector3(5.55, 0, -7.2), ["coat_rack", "lamp", "plant"], Vector3(3.0, 0, -6.5))
	f._spot("sewing", Vector3(2.4, UP, -1.9), ["lamp", "coat_rack", "plant"], Vector3(4.0, UP, -4.2))
	f._spot("sewing", Vector3(2.4, UP, -6.8), ["lamp", "plant", "laundry"], Vector3(4.2, UP, -4.0))
	f._spot("bath_up", Vector3(5.5, UP, -9.9), ["laundry", "plant"], Vector3(2.8, UP, -10.0))
	f._spot("bath", Vector3(5.5, 0, -10.2), ["laundry", "plant"], Vector3(2.6, 0, -10.5))
	f._spot("casey", Vector3(-5.5, UP, -3.3), ["laundry", "plant"], Vector3(-3.0, UP, -3.3))


# ------------------------------------------------------------ outbuildings

## A plain shelving unit with tins, jars and boxes along it.
func shelving(pos: Vector3, yaw: float, w: float, h: float, d: float, shelves := 4) -> void:
	var n := node(pos, yaw)
	b(Vector3(0.04, h, d), Vector3(-w * 0.5 + 0.02, h * 0.5, 0), "wood_dark", Vector3.ZERO, n)
	b(Vector3(0.04, h, d), Vector3(w * 0.5 - 0.02, h * 0.5, 0), "wood_dark", Vector3.ZERO, n)
	b(Vector3(w, h, 0.02), Vector3(0, h * 0.5, -d * 0.5 + 0.01), "wood", Vector3.ZERO, n)
	var gap := (h - 0.1) / shelves
	for k in shelves + 1:
		var y := 0.08 + k * gap
		b(Vector3(w - 0.06, 0.03, d - 0.02), Vector3(0, y, 0.0), "wood", Vector3.ZERO, n)
		if k == shelves:
			continue
		var x := -w * 0.5 + 0.1
		while x < w * 0.5 - 0.12:
			var kind := rng.randi() % 3
			var sz := rng.randf_range(0.08, 0.18)
			if kind == 0:
				cy(sz * 0.5, sz * 0.5, sz * 1.2, Vector3(x, y + 0.015 + sz * 0.6, 0.0), pick(["metal", "fabric_green", "pot", "brass"]), n, 8)
			elif kind == 1:
				b(Vector3(sz * 1.3, sz * 1.1, d * 0.6), Vector3(x, y + 0.015 + sz * 0.55, 0.0), pick(["card", "wood", "coat"]), Vector3.ZERO, n)
			else:
				var bh := minf(sz * 2.2, gap - 0.05)
				t("bottle" if sz < 0.13 else "bottle_b", Vector3(sz * 0.7, bh, sz * 0.7), Vector3(x, y + 0.015 + bh * 0.5, 0.0), Vector3.ZERO, n)
			x += sz + rng.randf_range(0.04, 0.16)
	solid(n, Vector3(w, h, d), Vector3(0, h * 0.5, 0))


## A downloaded model loose in the world or on `parent` (Cc0.thing).
func t(mname: String, size: Vector3, pos: Vector3, rot := Vector3.ZERO, parent: Node3D = null) -> void:
	Cc0.thing(parent if parent else f.root, mname, size, pos, rot)


func drum(pos: Vector3, mat: String) -> void:
	var n := node(pos)
	Cc0.model(n, "barrel", Vector3(0.58, 0.85, 0.58), Vector3(0, 0.425, 0))
	solid(n, Vector3(0.58, 0.85, 0.58), Vector3(0, 0.425, 0))


func crate_stack(pos: Vector3, yaw: float, n_high := 2) -> void:
	var n := node(pos, yaw)
	for k in n_high:
		var c := Node3D.new()
		n.add_child(c)
		c.position = Vector3(rng.randf_range(-0.02, 0.02), k * 0.3, 0)
		c.rotation.y = rng.randf_range(-0.1, 0.1)
		Cc0.model(c, "crate", Vector3(0.52, 0.3, 0.42), Vector3(0, 0.15, 0), PI * 0.5)
	solid(n, Vector3(0.52, n_high * 0.3, 0.42), Vector3(0, n_high * 0.15, 0))


func _garage() -> void:
	# the south wall: shelving, drums, a stack of tyres, a mower
	shelving(Vector3(13.8, 0, -1.3), PI, 2.2, 1.9, 0.4)
	drum(Vector3(16.9, 0, -1.55), "fabric_green")
	drum(Vector3(16.25, 0, -1.4), "metal")
	var tn := node(Vector3(10.75, 0, -1.65))
	for k in 3:
		t("tyre", Vector3(0.68, 0.68, 0.2), Vector3(rng.randf_range(-0.02, 0.02), 0.1 + k * 0.2, 0), Vector3(PI * 0.5, k * 0.9, 0), tn)
	solid(tn, Vector3(0.7, 0.6, 0.7), Vector3(0, 0.3, 0))
	# petrol cans by the drums, a dustbin against the far wall
	t("jerrycan", Vector3(0.34, 0.46, 0.17), Vector3(15.6, 0.23, -1.3), Vector3(0, 0.15, 0))
	t("jerrycan", Vector3(0.34, 0.46, 0.17), Vector3(15.2, 0.23, -1.28), Vector3(0, -0.1, 0))
	var ash := node(Vector3(17.45, 0, -6.3), -PI * 0.5)
	t("ash_can", Vector3(0.7, 0.85, 0.5), Vector3(0, 0.425, 0), Vector3.ZERO, ash)
	solid(ash, Vector3(0.7, 0.85, 0.5), Vector3(0, 0.425, 0))
	var mw := node(Vector3(12.0, 0, -1.65), 0.3)
	mw.add_child(Props.build("mower"))
	# a ladder against the east wall, jerry cans and a tarp heap, crates
	for z in [-7.15, -7.65]:
		b(Vector3(0.04, 2.3, 0.05), Vector3(17.75, 1.15, z), "wood", Vector3(0, 0, 0.1))
	for k in 7:
		b(Vector3(0.03, 0.03, 0.5), Vector3(17.77 - k * 0.0, 0.3 + k * 0.3, -7.4), "wood")
	crate_stack(Vector3(17.4, 0, -8.5), 0.0, 3)
	# on Walt's bench: tins, a vice, a jar of nails
	t("oil_tin", Vector3(0.12, 0.2, 0.15), Vector3(11.55, 1.0, -8.55), Vector3(0, 0.3, 0))
	t("oil_can", Vector3(0.24, 0.22, 0.1), Vector3(11.85, 1.01, -8.65), Vector3(0, -0.4, 0))
	t("toolbox", Vector3(0.4, 0.3, 0.27), Vector3(12.85, 1.05, -8.55), Vector3(0, 0.12, 0))
	t("vice", Vector3(0.2, 0.28, 0.34), Vector3(13.4, 1.04, -8.3))
	cy(0.06, 0.06, 0.16, Vector3(12.4, 0.98, -8.7), "glass", null, 8)
	b(Vector3(1.2, 0.012, 0.9), Vector3(13.2, 0.012, -4.9), "stain")      # oil under the truck
	b(Vector3(0.5, 0.012, 0.4), Vector3(11.0, 0.012, -2.6), "stain", Vector3(0, 0.6, 0))
	frame(Vector3(14.5, 1.6, -8.88), 0.0, 0.5, 0.35)     # a calendar from a feed merchant
	frame(Vector3(15.2, 1.7, -0.92), PI, 0.3, 0.4, 0.05)


func _barn() -> void:
	# along the south wall over the bench: tool outlines, a harness, a lantern hook
	b(Vector3(1.8, 0.05, 0.05), Vector3(-3.6, 1.65, -46.12), "wood_dark")
	t("handsaw", Vector3(0.06, 0.2, 0.66), Vector3(-4.3, 1.5, -46.13), Vector3(0, PI * 0.5, -0.12))
	t("axe", Vector3(0.05, 0.66, 0.22), Vector3(-3.8, 1.34, -46.13), Vector3(0, PI * 0.5, 0.06))
	t("sledge", Vector3(0.24, 0.95, 0.09), Vector3(-3.35, 1.2, -46.14), Vector3(0, 0, -0.05))
	t("crowbar", Vector3(0.04, 0.6, 0.14), Vector3(-2.95, 1.36, -46.12), Vector3(0, PI * 0.5, 0.08))
	b(Vector3(0.5, 0.45, 0.06), Vector3(-2.6, 1.35, -46.12), "coat2")                 # a horse collar
	t("oil_tin", Vector3(0.12, 0.2, 0.15), Vector3(-4.4, 1.0, -46.95), Vector3(0, 0.5, 0))
	t("oil_can", Vector3(0.24, 0.22, 0.1), Vector3(-3.85, 1.01, -46.95), Vector3(0, 2.6, 0))
	t("vice", Vector3(0.2, 0.28, 0.34), Vector3(-2.65, 1.04, -47.2), Vector3(0, PI, 0))
	# a wheelbarrow, milk cans under the loft, a feed barrel
	var wb := node(Vector3(-2.8, 0, -52.6), 0.5)
	b(Vector3(0.6, 0.3, 0.8), Vector3(0, 0.45, 0.1), "metal", Vector3(0.12, 0, 0), wb)
	cy(0.17, 0.17, 0.06, Vector3(0, 0.17, 0.55), "black", wb, 10).rotation.z = PI * 0.5
	b(Vector3(0.03, 0.03, 0.9), Vector3(-0.28, 0.5, -0.55), "wood", Vector3.ZERO, wb)
	b(Vector3(0.03, 0.03, 0.9), Vector3(0.28, 0.5, -0.55), "wood", Vector3.ZERO, wb)
	solid(wb, Vector3(0.7, 0.6, 1.5), Vector3(0, 0.35, -0.1))
	for k in 3:
		var mc := node(Vector3(-1.3 + k * 0.45, 0, -55.4))
		cy(0.14, 0.17, 0.6, Vector3(0, 0.3, 0), "metal", mc, 10)
		cy(0.09, 0.14, 0.12, Vector3(0, 0.66, 0), "metal", mc, 10)
		solid(mc, Vector3(0.36, 0.72, 0.36), Vector3(0, 0.36, 0))
	var br := node(Vector3(-5.5, 0, -47.1))
	Cc0.model(br, "barrel", Vector3(0.64, 0.9, 0.64), Vector3(0, 0.45, 0))
	solid(br, Vector3(0.64, 0.9, 0.64), Vector3(0, 0.45, 0))
	# a pitchfork on the west wall: tines and all
	b(Vector3(0.035, 1.8, 0.035), Vector3(-5.82, 0.95, -53.0), "wood", Vector3(0, 0, -0.08))
	for k in 3:
		b(Vector3(0.025, 0.28, 0.025), Vector3(-5.86 + 0.0, 1.95, -53.0 + (k - 1) * 0.06), "steel", Vector3(0, 0, -0.08))
	b(Vector3(0.03, 0.03, 0.2), Vector3(-5.86, 1.82, -53.0), "steel")
	# stalls: troughs and trodden hay
	for zc in [-55.0, -52.75, -50.25, -47.5]:
		b(Vector3(0.35, 0.3, 1.2), Vector3(5.7, 0.55, zc), "wood_dark")
		b(Vector3(1.0, 0.1, 1.0), Vector3(4.9, 0.06, zc), "hay", Vector3(0, rng.randf_range(0, 1), 0))
	for k in 6:
		b(Vector3(rng.randf_range(0.5, 1.0), 0.02, rng.randf_range(0.4, 0.8)), Vector3(rng.randf_range(-4.0, -2.4), 0.02, rng.randf_range(-54.0, -50.0)), "hay", Vector3(0, rng.randf_range(0, 3), 0))
	b(Vector3(1.0, 0.012, 0.8), Vector3(-1.0, 0.012, -48.0), "stain", Vector3(0, 0.3, 0))


func _greenhouse() -> void:
	# pots and dead stalks on the long bench, a second bench on the south side
	for k in 8:
		var x := -14.6 + k * 0.62
		Cc0.model(f.root, "planter", Vector3(0.2, 0.16, 0.2), Vector3(x, 0.88, -11.0 + rng.randf_range(-0.1, 0.1)))
		for j in 3:
			b(Vector3(0.012, rng.randf_range(0.2, 0.5), 0.012), Vector3(x + rng.randf_range(-0.04, 0.04), 1.1, -11.0 + rng.randf_range(-0.04, 0.04)), "wood_dark", Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)))
	var bn := node(Vector3(-15.2, 0, -4.65))
	b(Vector3(2.4, 0.06, 0.5), Vector3(0, 0.78, 0), "wood", Vector3.ZERO, bn)
	for x in [-1.1, 1.1]:
		b(Vector3(0.06, 0.78, 0.46), Vector3(x, 0.39, 0), "wood", Vector3.ZERO, bn)
	for k in 5:
		t("planter", Vector3(0.2, 0.17, 0.2), Vector3(-0.9 + k * 0.45, 0.89, 0), Vector3(0, k * 1.3, 0), bn)
	solid(bn, Vector3(2.4, 0.82, 0.5), Vector3(0, 0.41, 0))
	# rain barrel in the corner, soil sacks, a watering can
	var rb := node(Vector3(-16.4, 0, -11.35))
	Cc0.model(rb, "barrel", Vector3(0.76, 0.95, 0.76), Vector3(0, 0.475, 0))
	solid(rb, Vector3(0.76, 0.95, 0.76), Vector3(0, 0.475, 0))
	for k in 3:
		t("sack", Vector3(0.36, 0.22, 0.54), Vector3(-16.2, 0.11 + k * 0.2, -10.3), Vector3(0, PI * 0.5 + 0.1 * k, 0))
	Props.collider(f.root, Vector3(0.55, 0.64, 0.4), Vector3(-16.2, 0.32, -10.3))
	t("watering_can", Vector3(0.22, 0.26, 0.46), Vector3(-9.75, 0.93, -11.0), Vector3(0, PI * 0.5, 0))
	t("trowel", Vector3(0.1, 0.07, 0.34), Vector3(-10.35, 0.835, -10.75), Vector3(0, 0.9, 0))
	# hanging planters, dead, on chains from the roof bars
	for hp in [Vector3(-8.6, 0, -4.8), Vector3(-8.6, 0, -11.2), Vector3(-15.5, 0, -4.9), Vector3(-12.0, 0, -4.8)]:
		b(Vector3(0.012, 0.6, 0.012), Vector3(hp.x, 2.05, hp.z), "metal")
		cy(0.16, 0.1, 0.14, Vector3(hp.x, 1.7, hp.z), "pot", null, 8)
		for j in 4:
			b(Vector3(0.014, 0.5, 0.014), Vector3(hp.x + rng.randf_range(-0.12, 0.12), 1.4, hp.z + rng.randf_range(-0.12, 0.12)), "hay", Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5)))
	# dried leaves, moss on the brick sills, a broken pane's glass on the floor
	for k in 7:
		var lx := rng.randf_range(-16.5, -7.8)
		var lz := rng.randf_range(-11.6, -4.4)
		if Vector2(lx, lz).distance_to(Vector2(-11.6, -9.2)) < 1.4:
			continue
		b(Vector3(rng.randf_range(0.3, 0.7), 0.012, rng.randf_range(0.3, 0.6)), Vector3(lx, 0.02, lz), "hay", Vector3(0, rng.randf_range(0, 3), 0))
	for k in 5:
		b(Vector3(rng.randf_range(0.4, 0.9), 0.35, 0.01), Vector3(-16.0 + k * 2.2, 0.4, -4.09), "mold")
	b(Vector3(0.4, 0.01, 0.3), Vector3(-9.2, 0.03, -5.4), "glass", Vector3(0, 0.5, 0.05))


func _rear() -> void:
	var y := UP
	# mudroom: a mat, boots, a bucket and mop, paint tins on a shelf over the freezer
	b(Vector3(1.0, 0.012, 0.6), Vector3(-2.6, 0.026, -16.3), "fabric_red")
	t("boots", Vector3(0.32, 0.36, 0.3), Vector3(-5.5, 0.18, -14.4), Vector3(0, PI * 0.5, 0))
	var bk := node(Vector3(-5.55, 0, -15.5))
	Cc0.model(bk, "bucket", Vector3(0.36, 0.34, 0.36), Vector3(0, 0.17, 0))
	b(Vector3(0.03, 1.3, 0.03), Vector3(0.12, 0.7, 0.05), "wood", Vector3(0, 0, -0.15), bk)
	solid(bk, Vector3(0.36, 0.3, 0.36), Vector3(0, 0.15, 0))
	b(Vector3(1.1, 0.04, 0.25), Vector3(-2.4, 1.55, -12.22), "wood")   # beside, not across, the kitchen window (x -4.1..-3.1)
	for k in 4:
		cy(0.07, 0.07, 0.12, Vector3(-2.8 + k * 0.27, 1.63, -12.22), pick(["metal", "fabric_green", "fabric_red"]), null, 8)
	frame(Vector3(-5.88, 1.6, -15.4), PI * 0.5, 0.3, 0.4, 0.04)
	# pantry: jars along the front of the north shelves, onions, a barrel, crates
	for k in 8:
		var jar := Vector3(1.95 + k * 0.3, 1.0 + (k % 2) * 0.5, -16.7)
		if pick(["glass", "glass", "pot"]) == "pot":
			cy(0.05, 0.05, 0.16, jar, "pot", null, 8)
		else:
			t("bottle" if k % 3 else "bottle_b", Vector3(0.09, 0.26, 0.09), jar + Vector3(0, 0.05, 0))
	for k in 6:
		Props.sphere(f.root, 0.06, Vector3(2.4 + k * 0.07, 1.8 - (k % 2) * 0.1, -16.95), m("shade"))
	var bl := node(Vector3(4.7, 0, -13.0))
	Cc0.model(bl, "barrel", Vector3(0.64, 0.84, 0.64), Vector3(0, 0.42, 0))
	solid(bl, Vector3(0.64, 0.82, 0.64), Vector3(0, 0.41, 0))
	crate_stack(Vector3(4.4, 0, -16.35), 0.0, 2)
	# back bedroom: a dresser, a rug, a nightstand, pictures
	f.prop("dresser", Vector3(-5.65, y, -13.55), PI * 0.5)
	b(Vector3(1.6, 0.012, 1.2), Vector3(-4.6, y + 0.018, -15.0), "fabric_blue")
	cabinet(Vector3(-3.35, y, -16.85), 0.0, 0.4, 0.5, 0.4, "wood_dark", 1, "bedroom")
	frame(Vector3(-5.88, y + 1.6, -15.9), PI * 0.5, 0.34, 0.44)
	frame(Vector3(-2.0, y + 1.7, -17.08), 0.0, 0.5, 0.36, -0.04)   # between the two windows
	# eaves: a steamer trunk, rolled rug, suitcases, a stopped cot
	trunk(Vector3(3.8, y, -16.75), 0.0)
	cy(0.15, 0.15, 1.5, Vector3(1.55, y + 0.75, -15.5), "fabric_red", null, 10).rotation.z = 0.08
	Props.collider(f.root, Vector3(0.32, 1.5, 0.32), Vector3(1.55, y + 0.75, -15.5))
	for k in 2:
		var sc := node(Vector3(3.2, y + 0.09 + k * 0.18, -14.9), 0.2 * k)
		t("suitcase", Vector3(0.6 - k * 0.06, 0.4, 0.18), Vector3.ZERO, Vector3(-PI * 0.5, 0, 0), sc)
	Props.collider(f.root, Vector3(0.62, 0.36, 0.42), Vector3(3.2, y + 0.18, -14.9))
	b(Vector3(1.4, 0.012, 1.0), Vector3(3.2, y + 0.017, -14.0), "stain", Vector3(0, 0.3, 0))     # where the roof leaks
