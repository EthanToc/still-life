extends SceneTree
## Your hand reaches what the game lets you grab: standing 0.45 m back from
## a cupboard face, looking at it, the point you look at is within your
## arm's reach (Hands.in_reach) at every height things are grabbed at:
## standing for drawers from knee height up (you bend at the waist to look
## down), crouched for things on the floor.
##   godot --headless --path . --script res://tools/reach_check.gd
## Exits 1 if any height is out of reach.

const CASES := [
	# [height, crouched, what]
	[0.38, false, "garage chest, bottom drawer"],
	[0.44, false, "nightstand drawer"],
	[0.66, false, "desk drawer"],
	[0.79, false, "kitchen drawer"],
	[1.1, false, "door handle"],
	[1.35, false, "coat pocket"],
	[0.04, true, "a jar on the floor"],
]


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	Props.solid(world, Vector3(6, 0.1, 6), Vector3(0, -0.05, 0), Props.mat("floor_wood"))
	Props.solid(world, Vector3(2, 2.2, 0.6), Vector3(0, 1.1, -0.75), Props.mat("wood"))   # face at z = -0.45
	var p := Player.new()
	world.add_child(p)
	p.enabled = true
	var h := Hands.new(p)
	world.add_child(h)
	await physics_frame
	var bad := 0
	for c in CASES:
		p.reset(Vector3(0.12, 0.0, 0.0), 0.0)
		p.enabled = true
		var target := Vector3(0.0, c[0], -0.45)
		if c[2] == "a jar on the floor":
			target = Vector3(0.0, 0.04, -0.3)
		for i in 90:
			Input.action_press("crouch") if c[1] else Input.action_release("crouch")
			var eye := p.camera.global_position
			var d := target - eye
			p.yaw = atan2(-d.x, -d.z)
			p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
			await physics_frame
		var at := target if c[2] == "a jar on the floor" else h._aim_point()
		var dist := at.distance_to(h.shoulder(Hands.SHOULDER))
		var ok := h.in_reach(at)
		if not ok:
			bad += 1
		print("%-28s %.2f m  eye %.2f  shoulder to it %.2f m  %s" % [c[2], c[0], p.camera.global_position.y, dist, "ok" if ok else "OUT OF REACH"])
	Input.action_release("crouch")
	print("REACH CHECK %s" % ("OK" if bad == 0 else "FAILED (%d)" % bad))
	quit(1 if bad else 0)
