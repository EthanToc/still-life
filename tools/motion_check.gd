extends SceneTree
## CreatureMotion on a test stage: a wall with a doorway the house's size
## (1.2 m wide), walked through at a prowl, a hunt and a chase, a stop to
## listen on the far side, a walk along a wall, and a stop there to feel
## the wall with one hand. Every frame is checked against the rig rule,
## and it reports how far planted feet slid, whether it folded up for the
## door, whether its hands took hold of things or dragged along them, and
## whether a hand ever grabbed again straight after letting go (pawing).
##   godot --headless --path . --script res://tools/motion_check.gd
## Exits 1 if any frame breaks the rule or a foot slides.

const DT := 1.0 / 60.0


func _init() -> void:
	_run.call_deferred()


var world := Node3D.new()


func _wall(at: Vector3, size: Vector3) -> void:
	Props.collider(world, size, at)


func _run() -> void:
	seed(7)
	root.add_child(world)
	# a wall along x at z = 3 with a 1.2 m gap at x = 0, and a long wall at x = 1.1 past it
	_wall(Vector3(-3.6, 1.3, 3.0), Vector3(6.0, 2.6, 0.16))
	_wall(Vector3(3.6, 1.3, 3.0), Vector3(6.0, 2.6, 0.16))
	_wall(Vector3(1.1, 1.3, 9.0), Vector3(0.16, 2.6, 8.0))
	# a hall table to trail a hand over and a lamp to knock
	for pr in [["phone_table", Vector3(-0.75, 0, 6.0)], ["lamp", Vector3(-0.6, 0, 9.0)]]:
		var n := Props.build(pr[0])
		n.position = pr[1]
		world.add_child(n)
	var rig := Node3D.new()
	world.add_child(rig)
	var body := CreatureBody.new()
	rig.add_child(body)
	body.set_skin({})
	var m := CreatureMotion.new(body)
	m.snap(Poses.stand())
	await physics_frame
	await physics_frame
	var bad := 0
	var prev := {}
	var slid := 0.0
	var slid_at := 0.0
	var max_squeeze := 0.0
	var grips := 0
	var planted := [null, null]
	var held := [false, false]
	var touched := {}
	var dragged := 0.0
	var free_t := [9.0, 9.0]
	var pawed := 0
	var felt := false
	var t := 0.0
	# legs of the walk: [speed, distance, then listen seconds]
	for leg in [[1.45, 4.5, 1.5], [3.1, 4.0, 0.0], [1.6, 3.0, 2.5]]:
		var spd: float = leg[0]
		var go: float = leg[1]
		var walked := 0.0
		var listen: float = leg[2]
		while walked < go or listen > 0.0:
			t += DT
			var p: Dictionary
			if walked < go:
				rig.position += Vector3(0, 0, spd * DT)
				walked += spd * DT
				var l := Poses.life(t)
				p = m.drive(DT, m.walk_pose(spd, l.x, l.y), 1.0, CreatureMotion.GAIT)
			else:
				if spd < 2.0 and go < 3.5 and not felt:
					felt = true  # last stop: a hand searches the wall beside it
					m.feel(Vector3(1.0, 1.3, rig.position.z + 0.3), Vector3(-1, 0, 0), 2.0)
				listen -= DT
				p = m.drive(DT, Poses.listen(sin(t * 1.6), sin(t * 2.1) * 0.4), 1.0)
			await physics_frame
			var errs := RigRules.check(p)
			if not prev.is_empty():
				errs += RigRules.check_step(prev, p)
			if not errs.is_empty():
				bad += 1
				if bad <= 10:
					print("t=%.2f z=%.2f: %s" % [t, rig.position.z, ", ".join(errs)])
			prev = p
			max_squeeze = maxf(max_squeeze, m.squeeze)
			for e in m.events:
				if e[0] != "squeeze":
					if e[2] != "":
						touched[e[2]] = true
			m.events.clear()
			for s in 2:
				if m._grip[s] != null and not held[s]:
					grips += 1
					if free_t[s] < 0.5 and m._feel_t <= 0.0:
						pawed += 1
				if m._grip[s] == null:
					free_t[s] += DT
				else:
					free_t[s] = 0.0
					if m._drag[s]:
						dragged += DT
				held[s] = m._grip[s] != null
				# a planted foot stays where it landed
				var ankle: Vector3 = body.global_transform * (p.legs[s][2] as Vector3)
				if m._sw[s] < 0.0 and m._feet_w >= 1.0:
					if planted[s] != null:
						var sl := Vector2(ankle.x, ankle.z).distance_to(Vector2(planted[s].x, planted[s].z))
						if sl > slid:
							slid = sl
							slid_at = t
					else:
						planted[s] = ankle
				else:
					planted[s] = null
	print("frames %d, steps %d, folded for the door %.2f, grabs %d, dragged %.1f s, pawed %d, unfurls %d, worst foot slide %.3f m at t=%.2f, touched %s" % [int(t / DT), m.landed, max_squeeze, grips, dragged, pawed, m.unfurled, slid, slid_at, touched.keys()])
	var ok := bad == 0 and slid < 0.03 and max_squeeze > 0.9 and m.unfurled > 0 and touched.size() >= 2 and dragged > 0.5 and pawed == 0
	print("MOTION CHECK %s" % ("OK" if ok else "FAILED (%d bad frames)" % bad))
	quit(0 if ok else 1)
