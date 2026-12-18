extends SceneTree
## Dev only: builds the chapter 1 farm and checks the creature's data.
##   godot --headless --path . --script res://tools/farm_check.gd [-- --dump=FILE.json]
## - every same-floor nav link is a clear straight line (doors open)
## - every nav point and spot has room for a body
## - every point is reachable from the porch with the shortcuts open, and
##   lists what each shortcut adds
## Exits 1 on any problem.

var bad := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var world := Node3D.new()
	root.add_child(world)
	var info: Dictionary = Farm.build(world)
	# open every door: links through them must then be clear
	for id in info.doors:
		info.doors[id].body.queue_free()
	info.storm.body.queue_free()
	info.vent.body.queue_free()
	for id in info.hatches:
		info.hatches[id].body.queue_free()
	for i in 3:
		await physics_frame
	var space := world.get_world_3d().direct_space_state
	var pts: Dictionary = info.nav.points
	# 1. straight links on one floor
	for l in info.nav.links:
		var a: Vector3 = pts[l[0]]
		var b: Vector3 = pts[l[1]]
		if absf(a.y - b.y) > 0.1:
			continue
		var low := absf(a.y - Farm.CRAWL_Y) < 0.05  # crawlspace: under the joists
		for h in ([0.3, 0.55] if low else [0.45, 1.3]):
			var q := PhysicsRayQueryParameters3D.create(a + Vector3(0, h, 0), b + Vector3(0, h, 0))
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				print("BLOCKED link %s -> %s at h %.2f, hit at %s" % [l[0], l[1], h, hit.position])
				bad += 1
				break
	# 1b. crawlspace lanes: its splayed body is ~1.6 m wide; sweep a flat
	# disc (r 0.78, knee height) along each one, ends excepted (it pulls
	# its limbs in at doorways, vents and walls)
	var disc := CylinderShape3D.new()
	disc.radius = 0.78
	disc.height = 0.24
	for l in info.nav.links:
		var a: Vector3 = pts[l[0]]
		var b: Vector3 = pts[l[1]]
		if absf(a.y - Farm.CRAWL_Y) > 0.05 or absf(b.y - Farm.CRAWL_Y) > 0.05:
			continue
		var L := a.distance_to(b)
		var t := 0.9
		while t < L - 0.9:
			var dq := PhysicsShapeQueryParameters3D.new()
			dq.shape = disc
			dq.transform = Transform3D(Basis(), a.lerp(b, t / L) + Vector3(0, 0.3, 0))
			var hits := space.intersect_shape(dq, 1)
			if not hits.is_empty():
				print("CRAMPED crawl lane %s -> %s at %.1f m" % [l[0], l[1], t])
				bad += 1
				break
			t += 0.2
	# 2. room for a body at each point and spot
	var sh := SphereShape3D.new()
	sh.radius = 0.22
	var check := func(label: String, p: Vector3) -> void:
		var low := absf(p.y - Farm.CRAWL_Y) < 0.05
		for h in ([0.25, 0.4] if low else [0.5, 1.2]):
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = sh
			sq.transform = Transform3D(Basis(), p + Vector3(0, h, 0))
			if not space.intersect_shape(sq, 1).is_empty():
				print("NO ROOM at %s %s (h %.1f)" % [label, p, h])
				bad += 1
				return
	for id in pts:
		check.call("point " + id, pts[id])
	for s in info.spots:
		if not String(s.kinds[0]).begins_with("hide_"):  # those press into walls and under beds
			check.call("spot %s %s" % [s.room, s.kinds], s.pos)
	for h in info.hides:
		pass  # hides are inside furniture by design
	# 3. reachability
	var all_open := _reach(info, true, "")
	for id in pts:
		if not all_open.has(id):
			print("UNREACHABLE with everything open: ", id)
			bad += 1
	var closed := _reach(info, false, "")
	print("reachable from the porch with every shortcut shut: %d of %d points" % [closed.size(), pts.size()])
	for g in ["back", "storm", "foot", "wardrobe", "attic", "vent"]:
		var r := _reach(info, false, g)
		print("  opening %-9s adds no points (it's a loop)" % g if r.size() == closed.size() else "  opening %s adds %d" % [g, r.size() - closed.size()])
	print("nav: %d points, %d links; %d creature spots; %d hides" % [pts.size(), info.nav.links.size(), info.spots.size(), info.hides.size()])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dump="):
			_dump(info, a.substr(7))
	# 4. nothing under a solid staircase can be walked into: points inside the mass
	# (0.3 under the tread line) must be inside a collider
	var under := 0
	for st in info.get("stairs", []):
		if not st.solid:
			continue
		var ybot := minf(st.ys, st.ye)
		for t in [0.1, 0.3, 0.5, 0.7, 0.9]:
			for fx in [0.1, 0.5, 0.9]:
				var yl: float = st.ys + (st.ye - st.ys) * t
				var y := yl - 0.3
				if y < ybot + 0.03:
					continue
				var q := PhysicsPointQueryParameters3D.new()
				q.position = Vector3(st.x0 + (st.x1 - st.x0) * fx, y, st.zs + (st.ze - st.zs) * t)
				q.collision_mask = 1
				if space.intersect_point(q, 1).is_empty():
					print("OPEN under stair at ", q.position)
					bad += 1
					under += 1
	print("stairs: ", info.get("stairs", []).size(), " flights, ", under, " open spots under solid ones")
	print("FARM CHECK: ", "OK" if bad == 0 else "%d problems" % bad)
	quit(1 if bad > 0 else 0)


func _reach(info: Dictionary, open_all: bool, also: String) -> Dictionary:
	var adj := {}
	for l in info.nav.links:
		var g: String = l[2]
		if g != "" and not open_all and g != also:
			continue
		adj[l[0]] = adj.get(l[0], []) + [l[1]]
		adj[l[1]] = adj.get(l[1], []) + [l[0]]
	for o in info.nav.oneway:
		adj[o[0]] = adj.get(o[0], []) + [o[1]]
	var seen := {"porch": true}
	var todo := ["porch"]
	while not todo.is_empty():
		var n: String = todo.pop_back()
		for m in adj.get(n, []):
			if not seen.has(m):
				seen[m] = true
				todo.append(m)
	return seen


## Rooms, nav, spots and interactions as JSON, for drawing the map.
func _dump(info: Dictionary, path: String) -> void:
	var v := func(p: Vector3) -> Array: return [p.x, p.y, p.z]
	var d := {"rooms": [], "points": {}, "links": info.nav.links, "oneway": info.nav.oneway, "spots": [], "inter": []}
	for r in info.rooms:
		d.rooms.append({"id": r.id, "x": r.rect.position.x, "z": r.rect.position.y, "w": r.rect.size.x, "d": r.rect.size.y, "y": r.y0})
	for id in info.nav.points:
		d.points[id] = v.call(info.nav.points[id])
	for s in info.spots:
		d.spots.append({"room": s.room, "kinds": s.kinds, "pos": v.call(s.pos)})
	for it in info.inter:
		d.inter.append({"id": it.id, "pos": v.call(it.pos)})
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
