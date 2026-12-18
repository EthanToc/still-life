## Clutter round the creature's hiding spots (GameSettings.clutter, a look to
## try): crates, a bucket, sacks, a leaning broom, an umbrella stand, set to the
## sides and behind each spot (never across the way you look at it from), so
## the creature is one of several lumpy shapes in a dark corner. Meshes only,
## no colliders. Shapes echo its parts: tall thin things for ribs, round lumps
## for its bladders. Fixed layout (seeded per spot), the same every run.
extends RefCounted


static func build(chapter: Node, spots: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "HidingClutter"
	chapter.add_child(root)
	for i in spots.size():
		var sp: Dictionary = spots[i]
		var kinds: Array = sp.kinds
		# only the spots where it poses as a prop; corners and doors have their own cover
		if kinds.has("hide_corner") or kinds.has("hide_door") or kinds.has("hide_under"):
			continue
		var pos: Vector3 = sp.pos
		if pos.y < -1.0:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = 7919 * (i + 3)
		var to_view: Vector3 = sp.view - pos
		to_view.y = 0.0
		var fwd := to_view.normalized()
		var side := Vector3(fwd.z, 0.0, -fwd.x)
		var n := 3 + rng.randi() % 2
		for k in n:
			var lat := (0.75 + rng.randf() * 0.5) * (1.0 if k % 2 == 0 else -1.0)
			var back := -0.2 + rng.randf() * 0.5 - 0.6 * float(k / 2)
			var at := pos + side * lat + fwd * back
			at.y = pos.y
			_piece(root, rng.randi() % 5, at, rng.randf() * TAU)
	return root


static func _piece(root: Node3D, kind: int, at: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	root.add_child(n)
	n.position = at
	n.rotation.y = yaw
	match kind:
		0:   # crate, sometimes with a smaller one on top
			Props.box(n, Vector3(0.5, 0.4, 0.4), Vector3(0, 0.2, 0), Props.mat("wood"))
			if yaw > 3.0:
				Props.box(n, Vector3(0.34, 0.26, 0.3), Vector3(0.03, 0.53, 0), Props.mat("wood_dark"), Vector3(0, 0.4, 0))
		1:   # bucket
			Props.cyl(n, 0.2, 0.15, 0.34, Vector3(0, 0.17, 0), Props.mat("metal"))
		2:   # sack of feed, slumped
			Props.sphere(n, 0.26, Vector3(0, 0.2, 0), Props.mat("fabric_green"), 0.4)
		3:   # broom leaning on the wall: a long thin line, like one of its ribs
			Props.cyl(n, 0.015, 0.015, 1.5, Vector3(0, 0.72, 0.14), Props.mat("wood_dark"), 6).rotation.x = 0.18
			Props.box(n, Vector3(0.26, 0.2, 0.05), Vector3(0, 0.08, 0.02), Props.mat("fabric_red"))
		_:   # umbrella stand with two umbrellas
			Props.cyl(n, 0.13, 0.11, 0.5, Vector3(0, 0.25, 0), Props.mat("metal"))
			Props.cyl(n, 0.012, 0.012, 0.95, Vector3(0.03, 0.8, 0), Props.mat("wood_dark"), 5).rotation.z = 0.08
			Props.cyl(n, 0.012, 0.012, 0.9, Vector3(-0.04, 0.78, 0.02), Props.mat("wood_dark"), 5).rotation.z = -0.1
