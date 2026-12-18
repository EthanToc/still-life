class_name Ch1Teach
extends RefCounted
## The porch (Ethan, 2026-12-11): the first minute teaches your hands before
## anything scary happens, in the world and without a word of tutorial. The
## front door is shut (drag it), a small table by it has a drawer (open it),
## in the drawer is a cup (pick it up, throw it), and a tin sits on a ledge
## over the door, out of reach (knock it down with the cup). The tin has a
## folded note under it. The first-use hints in Hands carry the only text.

const TABLE := Vector3(-1.7, 0.0, 0.55)
const LEDGE := Vector3(1.75, 2.0, 0.2)
const CUP := {"label": "a cup", "size": Vector3(0.08, 0.09, 0.08), "mat": "white", "glass": false}


static func build(c: Node, world: Node3D) -> void:
	var wood := Props.mat("wood")
	# the little table, back against the house wall
	Props.box(world, Vector3(0.8, 0.04, 0.5), TABLE + Vector3(0, 0.8, 0), wood)
	for lx in [-0.36, 0.36]:
		for lz in [-0.21, 0.21]:
			Props.box(world, Vector3(0.04, 0.78, 0.04), TABLE + Vector3(lx, 0.39, lz), wood)
	Props.collider(world, Vector3(0.8, 0.8, 0.5), TABLE + Vector3(0, 0.4, 0))
	var front := TABLE + Vector3(0, 0.7, 0.25)
	var d := PhysDrawer.make(world, front, Vector3(0, 0, 1), 0.6, 0.12, 0.4, Props.mat("wood_dark"), "the drawer")
	DrawerStash.make(d, world, Vector3(0.0, 0.0, -0.2), CUP)
	# the ledge and the tin, over the door and out of reach
	Props.box(world, Vector3(0.5, 0.04, 0.2), LEDGE, wood)
	Props.collider(world, Vector3(0.5, 0.04, 0.2), LEDGE)
	var tin := Carry.make(world, LEDGE + Vector3(0, 0.1, 0), "the milk tin", Vector3(0.12, 0.15, 0.12), Props.mat("metal"))
	tin.knock_r = 0.32
	Carry.knockables.append(tin)
	tin.contents = func() -> Node3D:
		if c.flags.has("porch_note"):
			return null
		return Pickup.make(null, "a folded note", Vector3(0.09, 0.012, 0.06), Props.mat("paper"), func(): c._take("porch_note"))
	tin.body.set_meta("notice", "A tin on the ledge, out of reach.")
	Glint.attach(tin.body, Vector3(0, 0.09, 0))
