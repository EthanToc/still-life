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
