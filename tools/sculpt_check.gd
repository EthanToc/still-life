extends SceneTree
## The sculpted body follows the pose: in every pose, each bone of its
## skeleton starts on the pose's joint and points at the next one.
##   godot --headless --path . --script res://tools/sculpt_check.gd
## Exits 1 if a bone is more than 5 mm or 2 degrees off.


func _init() -> void:
	var body := CreatureBody.new()
	root.add_child(body)
	body.set_skin({})
	if body._skel == null:
		print("SCULPT CHECK FAILED: no sculpted body (art/creature/creature_body.glb not imported?)")
		quit(1)
		return
	var poses := {"stand": Poses.stand(), "listen": Poses.listen(0.6, 0.3), "rear": Poses.rear(),
		"gather": Poses.gather(), "walk": Poses.walk(1.0, 0.32), "run": Poses.walk(2.5, 0.5, 0.6)}
	for k in Poses.HIDES + ["lamp", "armchair", "covered_table"]:
		poses[k] = Poses.get_pose(k)
	var bad := 0
	var worst := [0.0, 0.0]
	for name in poses:
		var p: Dictionary = poses[name]
		body.apply(p)
		var pts := CreatureBody.bone_points(p, body._arm_ch, body._fpts, body._rib_pts)
		for b in body._bones:
			var g: Transform3D = body._rel * _global_pose(body._skel, b.i)
			var h: Vector3 = pts[b.name][0]
			var t: Vector3 = pts[b.name][1]
			var off := g.origin.distance_to(h)
			var ang := rad_to_deg(g.basis.y.angle_to(t - h))
			worst = [maxf(worst[0], off), maxf(worst[1], ang)]
			if off > 0.005 or ang > 2.0:
				bad += 1
				if bad <= 12:
					print("%s %s: %.1f mm off, %.1f deg" % [name, b.name, off * 1000.0, ang])
	print("%d bones, %d poses, worst %.2f mm %.2f deg" % [body._bones.size(), poses.size(), worst[0] * 1000.0, worst[1]])
	print("SCULPT CHECK %s" % ("OK" if bad == 0 else "FAILED (%d)" % bad))
	quit(1 if bad else 0)


## A bone's pose in skeleton space, built from the local poses. Godot 4.4+
## only refreshes get_bone_global_pose() on the skeleton's own update, which
## never runs inside this one-shot script.
static func _global_pose(s: Skeleton3D, i: int) -> Transform3D:
	var g := s.get_bone_pose(i)
	var q := s.get_bone_parent(i)
	while q >= 0:
		g = s.get_bone_pose(q) * g
		q = s.get_bone_parent(q)
	return g
