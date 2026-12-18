extends SceneTree
## Dev only: writes the creature's poses for the Blender tools
## (tools/blender): the model is built against them, the clips are timed
## between them, and the renders compare against them.
##   godot --headless --path . --script res://tools/dump_creature.gd -- --out=<dir>
## <dir>/joints_<pose>.json  every joint position of the pose (Godot space, metres)
## <dir>/current_<pose>.glb  the primitive body in that pose (shapes only)
##
## With --disguises (run it with a window, not --headless: the sculpt is
## skinned, and baking it needs the posed skeleton) it writes, for each
## disguisable prop, the whole body as the game draws it folded into that
## disguise, sculpt and organs, baked to plain meshes:
## <dir>/fold_<kind>.glb  one mesh per part, Godot space
## and its joints as above (--only=lamp,plant for some). tools/blender/build_props.py shapes each real
## prop around these.

const DISGUISES := ["lamp", "plant", "coat_rack", "armchair", "scarecrow", "laundry",
	"hay_bale", "feed_sack", "covered_table", "tarp"]


static func poses() -> Dictionary:
	return {
		"stand": Poses.stand(0.0),
		"rear": Poses.rear(),
		"listen": Poses.listen(0.0, 0.0),
		# the strike: listening the wrong way, the head snaps round to you
		"listen_away": Poses.listen(0.95, 0.2),
		"listen_you": Poses.listen(-0.05, -0.15),
	}


func _init() -> void:
	var out := "user://creature_dump"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	if "--disguises" in OS.get_cmdline_user_args():
		_disguises.call_deferred(out)
		return
	var all := poses()
	for kind in all:
		var p: Dictionary = all[kind]
		_joints(out, kind, p)
		var body := CreatureBody.new()
		root.add_child(body)
		body.apply(p)
		print("%s: %s" % [kind, error_string(_write(body, out + "/current_%s.glb" % kind))])
		body.queue_free()
	quit()


func _disguises(out: String) -> void:
	var only := DISGUISES
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
	for kind in only:
		var p: Dictionary = Poses.get_pose(kind)
		_joints(out, kind, p)
		var body := CreatureBody.new()
		root.add_child(body)
		body.apply(p)
		body.set_skin(Poses.skin(kind))
		for i in 3:
			await process_frame
		# the body as drawn: every visible mesh, skinned ones baked in pose
		var region_of := {}
		for r in body.parts:
			for mi in body.parts[r]:
				region_of[mi] = r
		var flat := Node3D.new()
		flat.name = "fold_" + kind
		var n := 0
		var stack: Array = [body]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			stack.append_array(node.get_children())
			if not (node is MeshInstance3D) or not (node as MeshInstance3D).is_visible_in_tree():
				continue
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			var skinned := not mi.skeleton.is_empty() and mi.get_node_or_null(mi.skeleton) != null
			var m := MeshInstance3D.new()
			m.mesh = mi.bake_mesh_from_current_skeleton_pose() if skinned else mi.mesh
			m.transform = body.global_transform.affine_inverse() * mi.global_transform
			m.name = "%s_%d" % [region_of.get(mi, "sculpt" if skinned else "organ"), n]
			flat.add_child(m)
			n += 1
		root.add_child(flat)
		print("%s: %d parts, %s" % [kind, n, error_string(_write(flat, out + "/fold_%s.glb" % kind))])
		flat.queue_free()
		body.queue_free()
		await process_frame
	quit()


func _joints(out: String, kind: String, p: Dictionary) -> void:
	var d := p.duplicate()
	# where each bladder sits, for building what a sheet is draped over
	d.sac_c = []
	for i in CreatureBody.SACS:
		d.sac_c.append(CreatureBody.sac_anchor(p, i) + (p.sac_off as Array)[i])
	var f := FileAccess.open(out + "/joints_%s.json" % kind, FileAccess.WRITE)
	f.store_string(JSON.stringify(_plain(d), "\t"))
	f.close()


func _write(node: Node, path: String) -> Error:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(node, state)
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	return err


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
