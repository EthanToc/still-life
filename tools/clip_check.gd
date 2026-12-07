extends SceneTree
## Dev only: runs the rig rule over every frame of baked clips (the JSON
## that tools/blender/anim.py writes), and every step between frames.
##   godot --headless --path . --script res://tools/clip_check.gd -- <clip.json> [more...]
## Exits 1 if any frame breaks the rule.


func _init() -> void:
	var bad := 0
	for path in OS.get_cmdline_user_args():
		var clip = JSON.parse_string(FileAccess.get_file_as_string(path))
		if clip == null:
			print("%s: unreadable" % path)
			bad += 1
			continue
		var prev = null
		var shown := 0
		for i in clip.frames.size():
			var p: Dictionary = vec(clip.frames[i].pose)
			var errs := RigRules.check(p)
			if prev != null:
				errs += RigRules.check_step(prev, p)
			if not errs.is_empty():
				bad += 1
				if shown < 12:
					print("%s frame %d: %s" % [path.get_file(), i, ", ".join(errs)])
					shown += 1
			prev = p
		print("%s: %d frames checked" % [path.get_file(), clip.frames.size()])
	print("CLIP CHECK %s (%d bad frames)" % ["OK" if bad == 0 else "FAILED", bad])
	quit(1 if bad else 0)


## JSON arrays of three numbers back to Vector3, like the game's poses.
static func vec(v):
	if v is Array and v.size() == 3 and v.all(func(x): return x is float or x is int):
		return Vector3(v[0], v[1], v[2])
	if v is Array:
		return v.map(func(x): return vec(x))
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = vec(v[k])
		return d
	return v
