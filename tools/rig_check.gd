extends SceneTree
## Rig rule check. Run:
##   godot --headless --path . --script res://tools/rig_check.gd
## Checks every pose and every frame (60 fps) of every fold and unfold
## against RigRules. Prints each break and exits 1 if there are any.

const DISGUISES := ["lamp", "plant", "coat_rack", "armchair", "laundry", "hay_bale", "feed_sack", "covered_table"]


func _init() -> void:
	var fails := 0
	var poses := {
		"stand": Poses.stand(), "listen": Poses.listen(0.6, 0.3), "rear": Poses.rear(),
		"gather": Poses.gather(), "wall_flat": Poses.wall_flat(),
	}
	for i in 8:
		poses["walk %d" % i] = Poses.walk(TAU * i / 8.0, 0.32, 0.0, 0.3, 0.2)
		poses["run %d" % i] = Poses.walk(TAU * i / 8.0, 0.5, 0.6, 0.0, 0.0)
	for k in DISGUISES + Poses.HIDES:
		poses[k] = Poses.get_pose(k)
	for name in poses:
		var bad := RigRules.check(poses[name])
		fails += _report("pose " + name, bad)
	# every fold and unfold, frame by frame
	var stand := Poses.stand()
	for k in DISGUISES:
		var to: Dictionary = Poses.get_pose(k)
		var g := Poses.gather_for(k)
		var secs := 4.5 if not g.is_empty() else 4.0
		fails += _clip("fold into " + k, func(u: float) -> Dictionary: return CreatureBody.fold(stand, to, u, g), secs)
		fails += _clip("unfold out of " + k, func(u: float) -> Dictionary: return CreatureBody.unfold(to, stand, u, g), 2.2)
	# going into a hiding place: a plain blend from standing
	for k in Poses.HIDES:
		var hp: Dictionary = Poses.get_pose(k)
		fails += _clip("into " + k, func(u: float) -> Dictionary: return CreatureBody.blend(stand, hp, u), 2.2)
		fails += _clip("out of " + k, func(u: float) -> Dictionary: return CreatureBody.blend(hp, stand, u), 1.2)
	print("rig check: %d problem(s)" % fails if fails > 0 else "rig check: all poses and folds inside the rig rules")
	quit(1 if fails > 0 else 0)


func _clip(name: String, f: Callable, secs: float) -> int:
	var n := int(secs * 60.0)
	var prev := {}
	var seen := {}
	var count := 0
	for i in n + 1:
		var p: Dictionary = f.call(float(i) / n)
		var bad := RigRules.check(p)
		if not prev.is_empty():
			bad += RigRules.check_step(prev, p)
		for b in bad:
			# report each kind of break once per clip, with the first frame
			var key: String = (b as String).get_slice(" ", 0) + (b as String).get_slice(" ", 1)
			if not seen.has(key):
				seen[key] = true
				print("  %s @ %.0f%%: %s" % [name, 100.0 * i / n, b])
				count += 1
		prev = p
	return count


func _report(name: String, bad: Array) -> int:
	for b in bad:
		print("  %s: %s" % [name, b])
	return bad.size()
