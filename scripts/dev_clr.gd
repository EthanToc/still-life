extends Node
func _ready():
	var c = get_parent()
	for i in 400: await get_tree().physics_frame
	var space = c.get_world_3d().direct_space_state
	for n in c.world.get_children():
		if n is SmashWindow and n.win.floor < 0.5:
			for side in [1.0, -1.0]:
				var out: Vector3 = -n._normal * side
				for dist in [0.9, 1.3]:
					var pos: Vector3 = Vector3(n._centre.x, n.win.floor, n._centre.z) + out * dist
					var q := PhysicsShapeQueryParameters3D.new()
					var cap := CapsuleShape3D.new(); cap.radius = 0.28; cap.height = 1.7
					q.shape = cap
					q.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.95, 0))
					q.collision_mask = 1
					var hits = space.intersect_shape(q, 8)
					var names := []
					for h in hits:
						var col = h.collider
						names.append(str(col.name) + "@" + str(col.global_position.snappedf(0.1)))
					print("CLR win ", n._centre.snappedf(0.1), " going ", out, " to ", dist, " blocked by ", names)
	get_tree().quit()
