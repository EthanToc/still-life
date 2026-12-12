extends Node
## Dev only: save/load round trip. `godot -- --savetest`
## Changes things (a door forced, a hatch up, the power cut, a drawer out, a
## battery taken, a jar moved, you upstairs), saves, rebuilds the chapter
## from the save and checks each came back. Prints SAVETEST OK or FAIL lines.

var c: Node


func _ready() -> void:
	c = get_parent()
	_run()


func _run() -> void:
	await get_tree().create_timer(8.0).timeout
	if "--journal" in OS.get_cmdline_user_args():
		await _journal()
		get_tree().quit()
		return
	if get_tree().has_meta("savetest_expect"):
		_check(get_tree().get_meta("savetest_expect"))
		get_tree().quit()
		return
	c._open_back()
	c._open_hatch("dining")
	c.flags.gate_closed = true
	c.flags.power_cut = true
	c._set_power(false)
	c._give("crank", "Clock crank", "item")
	var drawer: PhysDrawer = null
	var jar: Carry = null
	var pick: Pickup = null
	for g in Grabbable.all:
		if g is PhysDrawer and drawer == null:
			drawer = g
		elif g is Carry and jar == null:
			jar = g
		elif g is Pickup and pick == null:
			pick = g
	drawer.x = 0.3
	jar.body.global_position += Vector3(0.4, 0.5, 0.0)
	var pick_key := pick.persist_key()
	pick._take()
	c.player.global_position = Vector3(0.5, 2.85, -8.0)
	c.player.yaw = 1.0
	await get_tree().create_timer(1.5).timeout
	var expect := {
		"drawer": [drawer.persist_key(), drawer.x], "jar": [jar.persist_key(), jar.body.global_position],
		"pick": pick_key, "pos": c.player.global_position, "items": c.items.size(),
		"batteries": c.batteries, "back_door": _door_angle("back"),
	}
	print("SAVETEST saving: ", expect)
	if not c.save_game():
		print("SAVETEST FAIL: could not write")
		get_tree().quit()
		return
	get_tree().set_meta("savetest_expect", expect)
	c.load_game()


func _door_angle(_id: String) -> float:
	# the back door is the PhysDoor nearest its frame
	var best: PhysDoor = null
	for d in PhysDoor.doors:
		if best == null or d.global_position.distance_to(Vector3(-2.0, 0, -17.0)) < best.global_position.distance_to(Vector3(-2.0, 0, -17.0)):
			best = d
	return best.angle if best != null else -1.0


func _check(e: Dictionary) -> void:
	var fails := []
	if not c.flags.get("open_back", false) or not c.flags.get("open_hatch_dining", false):
		fails.append("flags")
	if not c.flags.get("power_cut", false) or (c.info.lights[0].node as Light3D).visible:
		fails.append("power")
	if not c.has("crank") or c.items.size() != e.items:
		fails.append("items %d vs %d" % [c.items.size(), e.items])
	if c.player.global_position.distance_to(e.pos) > 0.3:
		fails.append("player at %s, saved %s" % [c.player.global_position, e.pos])
	var got_drawer := false
	var got_jar := false
	for g in Grabbable.all:
		if g.persist_key() == e.drawer[0]:
			got_drawer = absf(g.x - e.drawer[1]) < 0.02
		if g.persist_key() == e.jar[0]:
			got_jar = g.body.global_position.distance_to(e.jar[1]) < 0.15
		if g is Pickup and g.persist_key() == e.pick and not g.is_queued_for_deletion():
			fails.append("taken pickup is back")
	if not got_drawer:
		fails.append("drawer")
	if not got_jar:
		fails.append("jar")
	if absf(_door_angle("back") - float(e.back_door)) > 0.1:
		fails.append("back door angle %.2f vs %.2f" % [_door_angle("back"), e.back_door])
	print("SAVETEST " + ("OK" if fails.is_empty() else "FAIL: " + ", ".join(fails)))


## `--savetest --journal [--out=DIR]`: each place to write, looked at from
## where you'd stand (screenshots), a write that finishes, one broken off by a
## chase, and a checkpoint from a solved puzzle.
func _journal() -> void:
	var out := "/tmp/journal"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var sp: SavePoints = c.save_points
	SaveGame.erase()
	c.flags.gate_closed = true
	c.t = 30.0
	c.player.light_on = true
	for s in SavePoints.SPOTS:
		var at: Vector3 = s[1]
		var stand := at + Vector3(0, 0, 0)
		# stand 1.1 m off, on the open side, eyes on it
		var best := Vector3.ZERO
		for d in [Vector3(1.1, 0, 0), Vector3(-1.1, 0, 0), Vector3(0, 0, 1.1), Vector3(0, 0, -1.1)]:
			var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.6, 0), at + Vector3(0, 0.6, 0) + d)
			if c.player.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				best = d
				break
		stand = at + best
		stand.y = (3.0 if at.y > 2.0 else 0.2)
		c.player.global_position = stand
		c.player.velocity = Vector3.ZERO
		var to := at - (stand + Vector3(0, 1.5, 0))
		c.player.yaw = atan2(-to.x, -to.z)
		c.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await get_tree().create_timer(1.0).timeout
		print("SAVETEST spot ", s[0], " prompt='", c.ui.prompt.text, "' focus=", c.focus.id if c.focus != null else "none")
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/%s.png" % [out, s[0]])
	# without the journal
	sp.use("journal_desk")
	print("SAVETEST no journal: writing=", sp.writing, " saved=", SaveGame.exists())
	c._give("journal", "Casey's journal", "item")
	sp.use("journal_desk")
	await get_tree().create_timer(SavePoints.WRITE_SECS + 0.5).timeout
	print("SAVETEST wrote: saved=", SaveGame.exists(), " say='", c.ui.message.text, "'")
	SaveGame.erase()
	# broken off by a chase
	var fx: Node = null
	for n in c.get_children():
		if n.get_script() == load("res://scripts/chase_fx.gd"):
			fx = n
	sp.use("journal_desk")
	await get_tree().create_timer(1.0).timeout
	fx._arm()
	fx._start("chase")
	await get_tree().create_timer(3.0).timeout
	print("SAVETEST interrupted: writing='", sp.writing, "' saved=", SaveGame.exists(), " player enabled=", c.player.enabled)
	fx.state = "idle"
	await get_tree().create_timer(0.5).timeout
	# checkpoint
	c._give("cellar_key", "Cellar key", "item")
	await get_tree().create_timer(0.5).timeout
	print("SAVETEST checkpoint: saved=", SaveGame.exists())
	var ok: bool = SaveGame.exists()
	SaveGame.erase()
	print("SAVETEST JOURNAL " + ("OK" if ok else "FAIL"))
