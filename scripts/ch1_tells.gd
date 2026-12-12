class_name Ch1Tells
## The main chain's objects tell on themselves (Ethan, 2026-12-08: things
## you can use should read in the world, like the loose brick's odd colour).
## Each gets an off colour, wear where hands go, or scuffs and spill around
## it. Built once by Ch1Story; the nodes that change with the story (the
## bolt cutters, the fifth switch handle, the 1966 album) come back in the
## dictionary so Ch1Story can hide or show them.

static func build(world: Node3D) -> Dictionary:
	var m := func(n: String): return Props.mat(n)
	var paint: Material = Tells.white()
	var steel: Material = m.call("steel")
	var brass: Material = m.call("brass")
	var dark: Material = m.call("black")
	var wood: Material = m.call("wood_dark")
	var red: Material = Tells.mat("tell_red", Color(0.62, 0.12, 0.08), Color(0.5, 0.09, 0.06))
	var oil: Material = Tells.mat("oil", Color(0.05, 0.045, 0.04), Color(0.08, 0.07, 0.06))
	var worn: Material = Tells.mat("worn_steel", Color(0.78, 0.78, 0.74), Color(0.66, 0.66, 0.62))
	var out := {}
	var C: float = Farm.CELLAR
	var A: float = Farm.ATTIC

	# --- garage pegboard (face at x 17.82, facing -x): every tool hung in
	# its own white outline... except the drill, hung in the saw's. Bolt
	# cutters are the one you can take.
	var pb := Node3D.new()
	world.add_child(pb)
	pb.position = Vector3(17.82, 0, -5.0)
	pb.rotation.y = -PI * 0.5      # local +x runs along the board (world +z), local +z faces out (-x)
	var outline := func(cz: float, cy: float, w: float, h: float):
		# four thin white strokes round a w x h box centred at (cz, cy)
		for s in [-1.0, 1.0]:
			Props.box(pb, Vector3(w + 0.03, 0.018, 0.004), Vector3(cz, cy + s * h * 0.5, 0.004), paint)
			Props.box(pb, Vector3(0.018, h + 0.03, 0.004), Vector3(cz + s * w * 0.5, cy, 0.004), paint)
	# hammer
	outline.call(-0.95, 1.6, 0.12, 0.38)
	Props.box(pb, Vector3(0.035, 0.34, 0.03), Vector3(-0.95, 1.56, 0.02), wood)
	Props.box(pb, Vector3(0.12, 0.05, 0.04), Vector3(-0.95, 1.74, 0.03), steel)
	# the saw's long outline, with the hand drill hung in it
	outline.call(-0.4, 1.75, 0.6, 0.16)
	Props.cyl(pb, 0.06, 0.06, 0.02, Vector3(-0.55, 1.76, 0.03), steel, 10).rotation.x = PI * 0.5
	Props.box(pb, Vector3(0.36, 0.025, 0.025), Vector3(-0.32, 1.74, 0.03), steel)
	Props.box(pb, Vector3(0.025, 0.08, 0.025), Vector3(-0.55, 1.83, 0.04), wood)
	# wrench
	outline.call(-0.35, 1.2, 0.36, 0.08)
	Props.box(pb, Vector3(0.32, 0.035, 0.02), Vector3(-0.35, 1.2, 0.02), steel)
	# plane
	outline.call(0.2, 1.25, 0.28, 0.1)
	Props.box(pb, Vector3(0.24, 0.07, 0.06), Vector3(0.2, 1.25, 0.04), wood)
	# the bolt cutters: long red handles, their outline stays when taken
	outline.call(0.75, 1.45, 0.16, 0.8)
	var cut := Node3D.new()
	pb.add_child(cut)
	for s in [-1.0, 1.0]:
		Props.box(cut, Vector3(0.03, 0.55, 0.03), Vector3(0.75 + s * 0.035, 1.33, 0.03), red, Vector3(0, 0, s * 0.06))
	Props.box(cut, Vector3(0.07, 0.2, 0.035), Vector3(0.75, 1.72, 0.03), steel)
	out.cutters = cut
	# a rag and a pale clean patch under the drill: it was hung there lately
	Props.box(pb, Vector3(0.2, 0.12, 0.003), Vector3(-0.4, 1.75, 0.002), Tells.mat("card_clean", Color(0.86, 0.8, 0.66), Color(0.8, 0.74, 0.6)))

	# --- hall clock (face on x -0.65, facing +x): a brass keyhole with the
	# black lacquer scratched pale all round it from years of winding
	# after the power cut a gear is missing: a bare spindle in a dark socket,
	# a pale ring where the gear used to sit
	var gap: Array = []
	gap.append(Props.cyl(world, 0.075, 0.075, 0.004, Vector3(-0.648, 1.53, -1.2), dark, 14))
	gap[0].rotation.z = PI * 0.5
	gap.append(Props.cyl(world, 0.014, 0.014, 0.04, Vector3(-0.66, 1.53, -1.2), brass, 8))
	gap[1].rotation.z = PI * 0.5
	for k in 12:
		var ra := TAU * k / 12.0
		gap.append(Props.box(world, Vector3(0.003, 0.012, 0.012), Vector3(-0.647, 1.53 + sin(ra) * 0.085, -1.2 + cos(ra) * 0.085), Tells.pale(), Vector3(ra, 0, 0)))
	out.clock_gap = gap
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in 9:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.03, 0.06)
		Props.box(world, Vector3(0.003, 0.004, rng.randf_range(0.02, 0.05)),
				Vector3(-0.646, 1.53 + sin(a) * r, -1.2 + cos(a) * r), Tells.pale(), Vector3(a, 0, 0))

	# --- generator (box at 2.0, C, -10.6; front face z -10.15): red fuel
	# cap on top with a dark spill round it, a worn T-handle on its cord,
	# an oil stain on the floor in front
	Props.cyl(world, 0.07, 0.07, 0.05, Vector3(2.45, C + 1.025, -10.6), red, 10)
	Props.cyl(world, 0.16, 0.18, 0.004, Vector3(2.45, C + 1.002, -10.6), oil, 12)
	Props.box(world, Vector3(0.16, 0.035, 0.035), Vector3(1.75, C + 0.72, -10.12), red)
	Props.box(world, Vector3(0.006, 0.006, 0.08), Vector3(1.75, C + 0.72, -10.13), dark)
	Props.box(world, Vector3(0.26, 0.16, 0.004), Vector3(1.75, C + 0.72, -10.149), worn)
	# a dry fuel gauge on the front: needle on the red
	var gauge := Props.cyl(world, 0.07, 0.07, 0.008, Vector3(2.3, C + 0.78, -10.15), Tells.pale(), 14)
	gauge.rotation.x = PI * 0.5
	Props.box(world, Vector3(0.05, 0.016, 0.004), Vector3(2.25, C + 0.78, -10.158), red)
	var piv := Node3D.new()
	world.add_child(piv)
	piv.position = Vector3(2.3, C + 0.78, -10.16)
	Props.box(piv, Vector3(0.006, 0.055, 0.004), Vector3(0, 0.027, 0), dark)
	piv.rotation.z = 1.15
	out.needle = piv
	# the spark plug's socket on top: an empty hex hole, the lead hanging loose over the edge
	var sock := Node3D.new()
	world.add_child(sock)
	sock.position = Vector3(1.7, C + 1.0, -10.4)
	Props.cyl(sock, 0.03, 0.03, 0.02, Vector3(0, 0.01, 0), steel, 6)
	Props.cyl(sock, 0.016, 0.016, 0.022, Vector3(0, 0.012, 0), dark, 8)
	var lead := Node3D.new()
	world.add_child(lead)
	lead.position = Vector3(1.7, C + 1.0, -10.4)
	Props.box(lead, Vector3(0.012, 0.012, 0.28), Vector3(0, -0.02, 0.14), dark, Vector3(0.5, 0, 0))
	Props.cyl(lead, 0.02, 0.02, 0.04, Vector3(0, -0.14, 0.24), dark, 8)
	out.lead = lead
	var plug_in := Node3D.new()
	world.add_child(plug_in)
	plug_in.position = Vector3(1.7, C + 1.0, -10.4)
	Props.cyl(plug_in, 0.014, 0.014, 0.04, Vector3(0, 0.03, 0), brass, 8)
	Props.cyl(plug_in, 0.02, 0.02, 0.025, Vector3(0, 0.06, 0), dark, 8)
	plug_in.visible = false
	out.plug_in = plug_in
	Props.cyl(world, 0.22, 0.26, 0.004, Vector3(2.3, C + 0.003, -9.95), Tells.mat("oil_floor", Color(0.16, 0.13, 0.1), Color(0.2, 0.17, 0.13)), 12)

	# --- breaker panel (front face z -11.775): five switches; four
	# handles, and the fifth's square stub inside a ring of bright worn paint
	for k in 5:
		var px := 4.16 + k * 0.12
		if k == 4:
			Props.box(world, Vector3(0.09, 0.12, 0.004), Vector3(px, C + 1.5, -11.772), worn)
			Props.box(world, Vector3(0.03, 0.03, 0.03), Vector3(px, C + 1.5, -11.76), steel)
			var h := Props.box(world, Vector3(0.035, 0.09, 0.05), Vector3(px, C + 1.53, -11.75), dark)
			h.visible = false
			out.fifth = h
		else:
			Props.box(world, Vector3(0.035, 0.09, 0.05), Vector3(px, C + 1.53, -11.75), dark)
		Props.box(world, Vector3(0.09, 0.025, 0.004), Vector3(px, C + 1.38, -11.772), paint)   # its label strip

	# --- barn winch (box at 2.0, 0.2, -27.6): the rope it hauled the loft
	# ladder up with, a bright worn crank, scuffs in the straw round it
	var top := Vector3(2.0, 0.42, -51.6)
	var lad := Vector3(2.9, 3.0, -51.85)
	var mid := (top + lad) * 0.5
	var rope := Props.box(world, Vector3(0.025, 0.025, top.distance_to(lad)), mid, Tells.mat("rope", Color(0.72, 0.62, 0.42), Color(0.6, 0.5, 0.34)))
	rope.look_at_from_position(mid, lad, Vector3.UP)
	out.rope = rope
	Tells.scrapes(world, Vector3(2.5, 0, -51.0), Vector3(2.7, 0, -51.9), 0.02, [-0.12, 0.12], 21)

	# --- greenhouse: the big pot was dragged from its ring to where it
	# stands now; the drag lines and spilt soil show which way
	Tells.scrapes(world, Vector3(-11.4, 0, -8.85), Vector3(-10.6, 0, -6.4), 0.02, [-0.18, 0.18], 22)
	Tells.crumbs(world, Vector3(-11.3, 0.02, -8.5), 0.25, 12, Tells.mat("soil", Color(0.22, 0.16, 0.1), Color(0.17, 0.12, 0.08)), 23)

	# --- attic trunk (front face z -9.725): four brass number wheels,
	# rubbed bright, with scratches round them
	for k in 4:
		var wx := 1.73 + k * 0.18
		var wl := Props.cyl(world, 0.05, 0.05, 0.03, Vector3(wx, A + 0.38, -9.71), brass, 10)
		wl.rotation.x = PI * 0.5
		for s in 3:
			Props.box(world, Vector3(0.05, 0.003, 0.003), Vector3(wx + rng.randf_range(-0.05, 0.05), A + 0.3 + rng.randf_range(-0.03, 0.02), -9.722), Tells.pale(), Vector3(0, 0, rng.randf_range(-0.5, 0.5)))
	# --- the 1966 album: first on the shelf, a pale spine, pulled out a
	# finger's width, dust wiped off the shelf in front of it
	var alb := Props.box(world, Vector3(0.06, 0.3, 0.28), Vector3(-2.95, A + 0.9, -11.5), Tells.mat("album66", Color(0.82, 0.76, 0.6), Color(0.72, 0.66, 0.5)))
	out.album = alb
	Props.box(world, Vector3(0.12, 0.004, 0.06), Vector3(-2.93, A + 1.402, -11.47), Tells.pale())

	# --- the steel door (face z -0.16): a scraped arc on the cellar floor
	# where it has dragged open before, and a bright worn handle bar
	for k in 6:
		var a := -0.2 + k * 0.28
		var p := Vector3(2.4 - 0.6 + cos(a) * 0.9, C + 0.004, -0.16 - sin(a) * 0.9)
		Props.box(world, Vector3(0.04, 0.003, 0.24), p, Tells.pale(), Vector3(0, a, 0))
	return out
