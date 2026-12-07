extends SceneTree
## Dev only: writes the creature as it is now, for the Blender model to be
## built against and compared with.
##   godot --headless --path . --script res://tools/dump_creature.gd -- --out=<dir>
## <dir>/joints_<pose>.json  every joint position of the pose (Godot space, metres)
## <dir>/current_<pose>.glb  the primitive body in that pose (shapes only)

const POSES := ["stand", "rear", "listen"]


func _init() -> void:
	var out := "user://creature_dump"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	for kind in POSES:
		var p: Dictionary
		match kind:
			"stand": p = Poses.stand(0.0)
			"rear": p = Poses.rear()
			"listen": p = Poses.listen(0.0, 0.0)
		var f := FileAccess.open(out + "/joints_%s.json" % kind, FileAccess.WRITE)
		f.store_string(JSON.stringify(_plain(p), "\t"))
		f.close()
		var body := CreatureBody.new()
		root.add_child(body)
		body.apply(p)
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_scene(body, state)
		if err == OK:
			err = doc.write_to_filesystem(state, out + "/current_%s.glb" % kind)
		print("%s: %s" % [kind, error_string(err)])
		body.queue_free()
	quit()


func _plain(v):
	if v is Vector3:
		return [v.x, v.y, v.z]
	if v is Array:
		var a := []
		for x in v:
			a.append(_plain(x))
		return a
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _plain(v[k])
		return d
	return v
