class_name FarmPuzzles
## Chapter 1's physical puzzles (Ethan's starter set, 2026-12-08). Each one
## is a different motion, and each makes a noise to plan around:
##   the jackdaw     throw something at its nest in the barn rafters: it
##                   bursts out screeching and the glovebox key drops
##   the feed bin    drag it, slowly and loudly, off the barn trapdoor
##   the loose brick work it out of the coal room wall: Casey's note behind
##   the windows     smash one (hammer, or throw something) and climb through

## Built from FarmHands.build. `noise` is (pos, reach, kind).
static func build(c: Node, world: Node3D, info: Dictionary, noise: Callable) -> void:
	_jackdaw(c, world, info, noise)
	_feed_bin(c, world, info)
	_brick(c, world)
	_windows(c, world, info)


static func _jackdaw(c: Node, world: Node3D, info: Dictionary, noise: Callable) -> void:
	# a crossbeam over the front half of the barn, and the nest on it
	Props.box(world, Vector3(12.0, 0.2, 0.2), Vector3(0.0, 4.15, -25.5), Props.mat("wood_dark"))
	var j := Jackdaw.make(world, Vector3(-1.5, 4.25, -25.5), 0.0)
	j.noise = noise
	j.make_key = func() -> Pickup:
		return Pickup.make(null, "a small brass key", Vector3(0.07, 0.015, 0.03), Props.mat("brass"), func(): c._take("glovebox_key"))
	j.on_drop = func(_k): c.flags["jackdaw_gone"] = true
	info["jackdaw"] = j
	# something to throw, near at hand: a horseshoe on Walt's bench, stones by the doors
	Carry.make(world, Vector3(-2.9, 0.95, -23.1), "a horseshoe", Vector3(0.12, 0.025, 0.11), Props.mat("metal"), false, "box")
	Carry.make(world, Vector3(1.9, 0.08, -22.5), "a stone", Vector3(0.1, 0.08, 0.09), Props.mat("concrete"), false, "box")
	Carry.make(world, Vector3(-1.95, 0.08, -22.6), "a stone", Vector3(0.09, 0.07, 0.11), Props.mat("concrete"), false, "box")


static func _feed_bin(c: Node, world: Node3D, info: Dictionary) -> void:
	var prop := Node3D.new()
	var steel := Props.mat("steel")
	Props.box(prop, Vector3(1.0, 0.82, 0.8), Vector3(0, 0.41, 0), steel)
	Props.box(prop, Vector3(1.04, 0.06, 0.84), Vector3(0, 0.85, 0), Props.mat("metal"))      # lid
	Props.box(prop, Vector3(0.3, 0.04, 0.04), Vector3(0, 0.9, 0.35), Props.mat("wood_dark")) # handle
	Props.box(prop, Vector3(0.5, 0.18, 0.005), Vector3(0, 0.55, 0.402), Props.mat("paper"))  # FEED stencil
	var body := Props.collider(prop, Vector3(1.0, 0.9, 0.8), Vector3(0, 0.45, 0))
	var bin := Barricade.make(world, Vector3(3.75, 0.0, -23.0), Vector3(2.4, 0.0, -23.0), 0.0, null, "the feed bin", prop)
	bin.tag(body)
	body.set_meta("notice", bin)
	bin.notice_text = "The feed bin is standing on a trapdoor."
	bin.words = ["back over the trapdoor", "off the trapdoor"]
	bin.speed = 0.22            # full of feed: inch by inch
	bin.loud = 1.6              # steel on boards: it carries across the yard
	bin.t = 1.0
	# (the barn floor's straw layer tops out at 0.02)
	# the tell: it's been dragged before. Pale scrapes in the boards along
	# its track, and spilled feed where it sits now
	Tells.scrapes(world, Vector3(1.9, 0, -23.0), Vector3(4.2, 0, -23.0), 0.02, [-0.36, -0.3, 0.3, 0.37], 11)
	Tells.crumbs(world, Vector3(2.4, 0.02, -22.45), 0.4, 18, Props.mat("hay"), 12)
	bin.global_position = bin.b
	info["feed_bin"] = bin


static func _brick(c: Node, world: Node3D) -> void:
	var y: float = Farm.CELLAR
	var face := Vector3(6.0 - Farm.T * 0.5, y + 1.25, -14.9)
	var lb := LooseBrick.make(world, face, Vector3(-1, 0, 0))
	# grit under it where someone has worked it before (Casey), and a pale
	# scratch either side where the edge of a knife went in
	Tells.crumbs(world, Vector3(face.x - 0.16, y, -14.9), 0.14, 14)
	for dz in [-0.13, 0.13]:
		Props.box(world, Vector3(0.004, 0.06, 0.012), Vector3(face.x - 0.014, y + 1.25, -14.9 + dz), Tells.crumb())
	lb.behind = func() -> Node3D:
		var p := Pickup.make(null, "a folded note", Vector3(0.09, 0.012, 0.06), Props.mat("paper"), func(): c._take("casey_brick"))
		return p


## The windows that break, each a new way in or out: the mudroom's two
## (north to the yard, west to the side of the house, the back door being
## nailed shut), the study's east window (out to the garage breezeway) and
## the living room's front window (out on to the porch).
const WINDOWS := [["x", Farm.REAR, -4.6], ["z", -6.0, -14.6], ["z", 6.0, -7.0], ["x", 0.0, 3.6]]


static func _windows(c: Node, world: Node3D, info: Dictionary) -> void:
	for want in WINDOWS:
		for w in info.windows:
			if w.axis == want[0] and absf(w.c - want[1]) < 0.01 and absf((w.a + w.b) * 0.5 - want[2]) < 0.01 and absf(w.floor) < 0.01:
				var sw := SmashWindow.make(world, w)
				sw.has_tool = func(): return c.has("claw_hammer")
				sw.say = func(text: String): c.ui.say(text, 4.0)
				sw.climb = func(to: Vector3): c._fade_to(to)
				sw.hook_up()
