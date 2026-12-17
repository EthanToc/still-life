extends Node
## Dev only: `-- --doorcheck` sends a ray through the middle of every doorway (three heights) and
## prints any that hit something solid that is not a door, then quits.

func _ready() -> void:
	var c := get_parent()
	await get_tree().create_timer(5.0).timeout
	var space: PhysicsDirectSpaceState3D = c.player.get_world_3d().direct_space_state
	var bad := 0
	for d in c.info.doorways:
		var doors: Array = []
		for k in c.info.doors:
			doors.append(c.info.doors[k].body)
		for y in [d.y0 + 0.3, d.y0 + 1.0, d.top - 0.15]:
			var a := Vector3(d.centre, y, d.c - 0.7) if d.axis == "x" else Vector3(d.c - 0.7, y, d.centre)
			var b := Vector3(d.centre, y, d.c + 0.7) if d.axis == "x" else Vector3(d.c + 0.7, y, d.centre)
			var q := PhysicsRayQueryParameters3D.create(a, b, 1)
			var r := space.intersect_ray(q)
			if not r.is_empty():
				var col: Object = r.collider
				var isdoor := false
				for db in doors:
					if db == col or (col is Node and (col as Node).get_parent() == (db as Node).get_parent()):
						isdoor = true
				var pm := ""
				if col is PhysicsBody3D and (col as Node).has_meta("grab"):
					isdoor = true
				print("DOORCHECK %s c=%.1f centre=%.1f y=%.2f hit %s door=%s" % [d.axis, d.c, d.centre, y, col, isdoor])
				if not isdoor:
					bad += 1
	for x in [7.5, 8.0, 9.0, 10.0, 10.5]:
		for yy in [0.3, 1.0, 2.0]:
			var r2 := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, yy, 9.0), Vector3(x, yy, -0.7), 1))
			if not r2.is_empty():
				print("DOORCHECK approach x=%.1f y=%.1f blocked at %s by %s" % [x, yy, r2.position, r2.collider])
	print("DOORCHECK done blocked=", bad, " of ", c.info.doorways.size())
	get_tree().quit()
