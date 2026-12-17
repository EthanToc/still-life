extends Node
## Dev: every link the creature walks (nav graph, gates open, window ways)
## tested against the walls (`-- --hunt --navcheck`). A link it walks in a
## straight line must not pass through anything solid at hip or chest height,
## except a door leaf (it opens those) or a window pane (WindowWays). Its own
## hidden ways (chutes, under the floor, round the hedge) and links between
## floors (stairs, ladders, drops) are skipped. Prints NAVBAD lines and a
## NAVCHECK summary; exits non-zero if anything walks through a wall.

func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	_run()


func _run() -> void:
	var c := get_parent()
	await _wait(420)
	var h: FarmHunt = c.hunt
	# shut: from the yard to a spot inside the locked garage (Ethan watched it
	# walk through the wall into the garage, 2026-12-16)
	var g_in := Vector3(12.5, 0, -3.0)
	var route := h.path_between(Vector3(13.0, 0, 2.5), g_in)
	var inside := false
	for q in route:
		if q.x > 6.1 and q.x < 17.9 and q.z > -8.9 and q.z < -1.1:
			inside = true
	print("NAVLOCKED garage from the yard: unreachable %s, walks inside %s" % [h.last_unreachable, inside])
	var locked_bad := 1 if inside else 0
	# every shortcut open, every window broken: the worst case
	for g in h._gated:
		c.flags["open_" + g[2]] = true
	var st = c.get("story")
	if st != null:
		for fn in ["_open_garage", "_open_rollup", "_open_barn"]:
			if st.has_method(fn):
				st.call(fn, true)
	h._refresh_gates()
	while not h._windows_built:
		await _wait(10)
	await _wait(5)
	var space := h.get_world_3d().direct_space_state
	for id in c.info.doors:
		var d: Dictionary = c.info.doors[id]
		if d.has("body") and d.body != null:
			doors.append(d.body)
	var bad := 0
	var n := 0
	var ids := h.astar.get_point_ids()
	var names := {}
	for nm in c.info.nav.points:
		names[c.info.nav.points[nm]] = nm
	for a in ids:
		for b in h.astar.get_point_connections(a):
			if b < a and h.astar.are_points_connected(b, a):
				continue   # each two-way link once
			var pa: Vector3 = h.nav_pos[a]
			var pb: Vector3 = h.nav_pos[b]
			if absf(pa.y - pb.y) > 0.3:
				continue   # stairs, ladders, drops
			var way = h.windows.way_for_leg(pa, pb)
			if way != null:
				continue
			n += 1
			var why := _blocked(space, pa, pb)
			if why != "":
				bad += 1
				print("NAVBAD %s -> %s  %s" % [names.get(pa, str(pa.snapped(Vector3.ONE * 0.01))), names.get(pb, str(pb.snapped(Vector3.ONE * 0.01))), why])
	bad += locked_bad
	print("NAVCHECK links %d bad %d" % [n, bad])
	get_tree().quit(1 if bad > 0 else 0)


## What's in the way of a straight walk from a to b, or "".
func _blocked(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> String:
	for hgt in [0.5, 1.3]:
		var from: Vector3 = a + Vector3.UP * float(hgt)
		var to: Vector3 = b + Vector3.UP * float(hgt)
		var ex := []
		for k in 8:
			var q := PhysicsRayQueryParameters3D.create(from, to, 1)
			q.exclude = ex
			q.hit_back_faces = false
			var r: Dictionary = space.intersect_ray(q)
			if r.is_empty():
				break
			var col: Object = r.collider
			if _passable(col):
				ex.append(r.rid)
				continue
			return "hits %s at %s (h %.1f)" % [_name(col), (r.position as Vector3).snapped(Vector3.ONE * 0.01), hgt]
	return ""


var doors := []   # the chapter's scripted doors (Farm.door): it only goes once they're open


func _passable(col: Object) -> bool:
	if col in doors:
		return true
	var n := col as Node
	while n != null:
		if n is PhysDoor or n is SmashWindow or n is Hideaway:
			return true
		if n.has_meta("hit") and n.get_meta("hit") is SmashWindow:
			return true
		if n.has_meta("grab"):
			return true   # loose things: a chair, a tin (it shoves past)
		n = n.get_parent()
	return false


func _name(col: Object) -> String:
	var n := col as Node
	var cs := n.get_child(0) as CollisionShape3D if n.get_child_count() > 0 else null
	var sz := (cs.shape as BoxShape3D).size if cs != null and cs.shape is BoxShape3D else Vector3.ZERO
	return "%s (%s) box %s at %s" % [n.name, n.get_parent().name if n.get_parent() != null else "", sz, (n as Node3D).global_position.snapped(Vector3.ONE * 0.01)]
