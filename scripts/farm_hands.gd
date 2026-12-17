class_name FarmHands
extends RefCounted
## Chapter 1's things you handle physically (Ethan, 2026-12-07: Amnesia-
## style interaction): a real door in every door-sized gap of the farm's
## buildings, drawers that slide out of the kitchen counter, Walt's desk,
## Orla's nightstand and the garage chest, the bathroom cabinet's door,
## pockets in the coats on the racks, and a few jars and tins to carry or
## throw. What you find in them goes through `c._take(id)`.

const CORRIDORS := ["hall", "landing", "back_stair", "back_stair_up", "stair_foot"]
## How far open each door starts, in order: some wide, some ajar, some shut.
## Fixed, so the farm is the same every time.
const START := [1.45, 0.0, 0.35, 1.5, 0.0, 1.3, 0.0, 0.6, 1.45, 0.4]


## Stop every door short of the pictures and lamps it would swing through
## (dressing has no colliders), once everything is built.
static func _fit_doors(world: Node3D) -> void:
	await world.get_tree().physics_frame
	await world.get_tree().physics_frame
	await world.get_tree().physics_frame
	PhysDoor.fit_to_dressing(world)


static func build(c: Node, world: Node3D, info: Dictionary, all_open := false) -> void:
	var noise := func(pos: Vector3, reach: float, kind: String): c.player.made_sound.emit(pos, reach, kind)
	_doors(world, info, all_open)
	_fit_doors(world)
	_storage(c, world)
	FurnitureFill.build(c, world)   # every other drawer and cupboard
	_pockets(c, world)
	_carry(world)
	_barricades(world)
	_hideaways(c, world)
	FarmPuzzles.build(c, world, info, noise)
	for g in Grabbable.all:
		g.noise = noise


static func _room_at(info: Dictionary, p: Vector3) -> String:
	for r in info.rooms:
		if r.rect.has_point(Vector2(p.x, p.z)) and p.y > r.y0 - 0.3 and p.y < r.y1:
			return r.id
	return ""


static func _doors(world: Node3D, info: Dictionary, all_open: bool) -> void:
	var n := 0
	var wood := Props.mat("wood")
	for dw in info.doorways:
		var width: float = dw.width
		var h: float = dw.top - dw.y0
		if width > 1.25 or width < 0.6 or h < 1.8:
			continue  # barn and shed openings, low hatches
		var mid: Vector3
		if dw.axis == "x":
			mid = Vector3(dw.centre, dw.y0, dw.c)
		else:
			mid = Vector3(dw.c, dw.y0, dw.centre)
		# the shortcuts already have their own locked doors
		var taken := false
		for id in info.doors:
			var dn: Node3D = info.doors[id].node
			var dp := dn.global_position
			if Vector2(dp.x - mid.x, dp.z - mid.z).length() < 0.7 and absf(dp.y - mid.y) < 2.5:
				taken = true
		if taken:
			continue
		var along := Vector3(1, 0, 0) if dw.axis == "x" else Vector3(0, 0, 1)
		var across := Vector3(0, 0, 1) if dw.axis == "x" else Vector3(1, 0, 0)
		var hinge := mid - along * width * 0.5 + Vector3(0, 0.005, 0)
		# open into the room, not out into a corridor; outside doors open in
		var a := _room_at(info, mid + across * 0.7 + Vector3(0, 1, 0))
		var b := _room_at(info, mid - across * 0.7 + Vector3(0, 1, 0))
		var into_pos := true
		if a == "" and b != "":
			into_pos = false
		elif a in CORRIDORS and b != "" and not (b in CORRIDORS):
			into_pos = false
		# swing +1 opens toward -z (x walls) or +x (z walls)
		var swing := 1.0
		if dw.axis == "x":
			swing = -1.0 if into_pos else 1.0
		else:
			swing = 1.0 if into_pos else -1.0
		var open: float = START[n % START.size()]
		# the front door stands ajar when you arrive: nobody answered, so you go in
		if dw.axis == "x" and absf(dw.c) < 0.2 and absf(dw.centre) < 0.2 and absf(dw.y0) < 0.1:
			open = 0.5
		if all_open:
			open = 1.5
		# the greenhouse door is glazed
		var leaf := wood
		if dw.axis == "z" and absf(dw.c + 6.0) < 0.1 and absf(dw.centre + 7.3) < 0.1:
			leaf = Props.mat("glass")
		var d := PhysDoor.make(world, hinge, along, width - 0.04, h - 0.03, swing, leaf, open)
		d.name = "Door_%d" % n
		n += 1
	info["phys_doors"] = n


## A small "find" in a drawer or cupboard: something you take by hand.
static func _thing(c: Node, holder, at: Vector3, label: String, size: Vector3, mat: String, id: String, shape := "box") -> void:
	var p := Pickup.make(null, label, size, Props.mat(mat), func(): c._take(id), shape)
	# the quiet opening: the chain's things aren't there to find until the startle
	if Ch1Calm.gating and id in Ch1Calm.PRE_TAKE:
		p.set_gated(true)
		p.add_to_group("calm_gated")
	if holder is PhysDrawer:
		holder.hold(p, at)
	else:
		holder.add_child(p)
		p.position = at


## Stuff that is just there to make a drawer feel like a drawer.
static func _junk(holder, at: Vector3, size: Vector3, mat: String) -> void:
	var n := Node3D.new()
	Props.box(n, size, Vector3(0, size.y * 0.5, 0), Props.mat(mat))
	if holder is PhysDrawer:
		holder.hold(n, at)
	else:
		holder.add_child(n)
		n.position = at


static func _storage(c: Node, world: Node3D) -> void:
	var wood := Props.mat("wood")
	var dark := Props.mat("wood_dark")
	var up: float = Farm.UP
	# kitchen: the drawer in the counter under the window
	var kd := PhysDrawer.make(world, Vector3(-3.4, 0.79, -11.3), Vector3(0, 0, 1), 0.6, 0.14, 0.48, wood, "the kitchen drawer")
	# (the hall clock's gear is in Walt's desk drawer, not here: one source only)
	_thing(c, kd, Vector3(0.15, 0, -0.1), "a battery", Vector3(0.035, 0.07, 0.0), "metal", "bat:drawer", "cyl_flat")
	_junk(kd, Vector3(0.05, 0, -0.32), Vector3(0.12, 0.03, 0.06), "card")       # matches
	_junk(kd, Vector3(-0.15, 0, -0.33), Vector3(0.22, 0.012, 0.03), "metal")    # cutlery
	_junk(kd, Vector3(-0.12, 0, -0.28), Vector3(0.2, 0.012, 0.025), "metal")
	# Walt's desk in the study
	var dd := PhysDrawer.make(world, Vector3(4.95, 0.66, -8.0), Vector3(0, 0, 1), 0.5, 0.12, 0.5, dark, "the desk drawer")
	_thing(c, dd, Vector3(-0.1, 0, -0.15), "the cheque stubs", Vector3(0.16, 0.03, 0.08), "paper", "stubs")
	_thing(c, dd, Vector3(0.12, 0, -0.2), "a folded sketch", Vector3(0.12, 0.01, 0.16), "white", "sketch")
	_thing(c, dd, Vector3(-0.12, 0, -0.1), "a heavy key", Vector3(0.1, 0.012, 0.1), "brass", "cellar_key", "cyl_flat")   # Walt's cellar key (Ethan 2026-12-16: not behind the clock glass)
	_junk(dd, Vector3(0.0, 0, -0.38), Vector3(0.16, 0.02, 0.02), "black")       # pencil
	# Orla's nightstand
	var nd := PhysDrawer.make(world, Vector3(-3.3, up + 0.44, -11.5), Vector3(0, 0, 1), 0.38, 0.12, 0.34, dark, "the nightstand drawer")
	_thing(c, nd, Vector3(0.1, 0, -0.1), "a battery", Vector3(0.035, 0.07, 0.0), "metal", "bat:nightstand", "cyl_flat")
	_thing(c, nd, Vector3(-0.1, 0, -0.05), "a folded note", Vector3(0.1, 0.01, 0.13), "white", "money_note")
	_junk(nd, Vector3(-0.07, 0, -0.17), Vector3(0.13, 0.04, 0.18), "black")     # Bible
	_junk(nd, Vector3(0.08, 0, -0.24), Vector3(0.1, 0.02, 0.04), "glass")       # glasses
	# the garage: a chest of drawers, each painted with a tool's outline
	var gd := []
	for row in [0.68, 0.38]:
		for col in [-2.9, -1.9]:
			gd.append(PhysDrawer.make(world, Vector3(17.0, row, col), Vector3(-1, 0, 0), 0.9, 0.26, 0.6, dark, "a drawer"))
	_thing(c, gd[0], Vector3(0.2, 0, -0.18), "a battery", Vector3(0.035, 0.07, 0.0), "metal", "bat:garage_drawers", "cyl_flat")
	_junk(gd[0], Vector3(-0.2, 0, -0.3), Vector3(0.3, 0.005, 0.05), "white")
	_junk(gd[1], Vector3(0.0, 0, -0.3), Vector3(0.12, 0.05, 0.12), "metal")     # a tin of nails
	_junk(gd[2], Vector3(0.1, 0, -0.25), Vector3(0.35, 0.005, 0.08), "white")
	c.info.garage_drawers = gd   # Ch1Story paints the tools on them, puts the spark plug in the drill's
	# the downstairs bathroom: a medicine cabinet with a door, over the sink
	var cab := Node3D.new()
	world.add_child(cab)
	cab.position = Vector3(5.82, 1.5, -10.6)
	var cd := 0.15
	Props.box(cab, Vector3(0.02, 0.5, 0.58), Vector3(cd * 0.5 - 0.01, 0, 0), dark)
	for s in [-1.0, 1.0]:
		Props.box(cab, Vector3(cd, 0.5, 0.02), Vector3(0, 0, s * 0.28), dark)
		Props.box(cab, Vector3(cd, 0.02, 0.58), Vector3(0, s * 0.24, 0), dark)
	Props.box(cab, Vector3(cd, 0.015, 0.54), Vector3(0, 0.0, 0), dark)          # shelf
	# solid at the back only, so the hand can reach in past the shelf edge
	Props.collider(cab, Vector3(0.04, 0.5, 0.58), Vector3(cd * 0.5 - 0.02, 0, 0))
	var cupboard := PhysDoor.make(world, Vector3(5.82 - cd * 0.5 - 0.015, 1.255, -10.6 - 0.29), Vector3(0, 0, 1), 0.58, 0.49, -1.0, Props.mat("glass"), 0.0, true)
	cupboard.label = "the cabinet"
	cupboard.max_open = 1.9
	_thing(c, cab, Vector3(-0.02, -0.23, -0.12), "a battery", Vector3(0.035, 0.07, 0.0), "metal", "bat:bath_cabinet", "cyl")
	_thing(c, cab, Vector3(-0.02, -0.23, 0.06), "a battery", Vector3(0.035, 0.07, 0.0), "metal", "bat:bath_cabinet_2", "cyl")
	_junk(cab, Vector3(0.0, 0.01, -0.15), Vector3(0.05, 0.1, 0.05), "white")      # aspirin
	_junk(cab, Vector3(0.0, 0.01, 0.1), Vector3(0.04, 0.12, 0.04), "fabric_red")  # curlers


static func _coat(world: Node3D, near: Vector3) -> Node3D:
	for n in world.get_children():
		if n is Node3D and n.get_meta("prop", "") == "coat_rack" and (n as Node3D).global_position.distance_to(near) < 0.3:
			for k in n.get_children():
				if k is MeshInstance3D and (k as MeshInstance3D).mesh is CapsuleMesh:
					return k
	return null


static func _pockets(c: Node, world: Node3D) -> void:
	# the hall: Casey's coat, still on the rack by the front door
	var hall := Vector3(0.85, 0, -0.6)
	Pocket.make(world, hall + Vector3(-0.1, 1.05, 0.08), "the coat's pockets", func(): c._take("coat_hall"), _coat(world, hall))
	# the mudroom: Walt's work coat
	var mud := Vector3(-1.7, 0, -16.7)
	Pocket.make(world, mud + Vector3(-0.1, 1.05, 0.08), "the coat's pockets", func(): c._take("coat_mud"), _coat(world, mud))


static func _carry(world: Node3D) -> void:
	var glass := Props.mat("glass")
	var metal := Props.mat("metal")
	Carry.make(world, Vector3(-2.6, 0.98, -11.62), "the jar", Vector3(0.1, 0.15, 0.1), glass, true)
	Carry.make(world, Vector3(-2.45, 0.97, -11.5), "the jar", Vector3(0.09, 0.12, 0.09), glass, true)
	Carry.make(world, Vector3(-4.1, 0.9, -3.25), "the bottle", Vector3(0.07, 0.24, 0.07), glass, true)
	Carry.make(world, Vector3(12.9, 0.97, -8.6), "the tin", Vector3(0.09, 0.12, 0.09), metal)
	Carry.make(world, Vector3(13.2, 0.97, -8.45), "the tin", Vector3(0.09, 0.12, 0.09), metal)


static func _door_near(p: Vector3) -> PhysDoor:
	var best: PhysDoor = null
	var bd := 1.2
	for d in PhysDoor.doors:
		if d.small:
			continue
		var mid: Vector3 = d.global_position.lerp(d.global_transform * Vector3(d.width, 0, 0), 0.5)
		var dd := Vector2(mid.x - p.x, mid.z - p.z).length() + absf(mid.y - p.y)
		if dd < bd:
			bd = dd
			best = d
	return best


## Heavy pieces you can drag across a doorway and back, on fixed tracks
## (Ethan: like checkpoints you open or close). Each starts clear.
static func _barricades(world: Node3D) -> void:
	var up: float = Farm.UP
	# kitchen, beside its door from the hall
	Barricade.make(world, Vector3(-1.55, 0, -9.25), Vector3(-1.55, 0, -10.5), -PI * 0.5, _door_near(Vector3(-1.2, 0, -10.5)), "the sideboard")
	# living room, beside its door from the hall
	Barricade.make(world, Vector3(1.55, 0, -5.9), Vector3(1.55, 0, -7.0), PI * 0.5, _door_near(Vector3(1.2, 0, -7.0)), "the dresser")
	# Orla's bedroom upstairs
	Barricade.make(world, Vector3(-1.55, up, -8.9), Vector3(-1.55, up, -10.2), -PI * 0.5, _door_near(Vector3(-1.2, up, -10.2)), "the chest of drawers")


## Wardrobes and closets you walk into and pull shut behind you: hidden
## while you're inside with every door to, looking out through the crack.
static func _hideaways(c: Node, world: Node3D) -> void:
	var U := Farm.UP
	# back bedroom: a deep old two-door wardrobe against the north wall
	Hideaway.wardrobe(world, Vector3(-2.2, U, Farm.REAR + 1.0), Vector3(0, 0, 1), "back_wardrobe", 1.2, 0.9, 2.1)
	# Casey's closet: a door on it now (its back is the false panel into Orla's)
	Hideaway.closet(world, Vector3(-3.4, U, -5.27), Vector3(0, 0, 1), "casey_closet", 0.9, 0.62, 2.05, false)
	# the garage: Walt's tall tool locker by the way in, and a paint cabinet
	# on the back wall. Somewhere to be when the truck goes off.
	Hideaway.closet(world, Vector3(10.1, 0, -7.6), Vector3(1, 0, 0), "garage_locker", 0.9, 0.7, 2.0, true)
	Hideaway.wardrobe(world, Vector3(16.0, 0, -8.05), Vector3(0, 0, 1), "garage_cabinet", 1.1, 0.8, 1.9)
	for hw in Hideaway.all:
		FurnitureFill.stock_hideaway(world, hw)
		hw.player = c.player
		hw.entered.connect(func(): c.player.set_walk_in(hw.id))
		hw.left.connect(func(): if c.player.hidden == hw.id: c.player.set_walk_in(""))
