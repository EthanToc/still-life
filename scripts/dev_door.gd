extends Node
## `-- --doorshot --out=DIR`: the cellar door shut, then unlocked and open, from the hall.
var c
var out := "/tmp/door"

func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(2.5).timeout
	c.ui.visible = false
	var p: Player = c.player
	p.light_on = true
	p.battery = 1.0
	p.drain = 0.0
	p.global_position = Vector3(-0.6, 0.05, -10.6)
	p.yaw = PI
	p.pitch = 0.0
	await _snap("shut")
	c.flags["open"] = true
	c._open_door("cellar")
	await get_tree().create_timer(0.5).timeout
	for d in PhysDoor.doors:
		if is_instance_valid(d) and d.global_position.distance_to(Vector3(-0.65, 0, -8.6)) < 1.0:
			d.w = 2.0
	for k in 6:
		await get_tree().create_timer(0.3).timeout
		for d in PhysDoor.doors:
			if is_instance_valid(d) and d.global_position.distance_to(Vector3(-0.65, 0, -8.6)) < 1.0:
				print("DOORT ", k, " angle ", d.angle, " w ", d.w, " hp ", d._hits_player(0.1), " hw ", d._hits_world(0.1), " phys ", d.is_physics_processing())
	await get_tree().create_timer(1.0).timeout
	for d in PhysDoor.doors:
		if is_instance_valid(d) and d.global_position.distance_to(Vector3(-0.65, 0, -8.6)) < 1.0:
			for a in [0.05, 0.3, 0.6, 1.0, 1.4]:
				var sl := BoxShape3D.new()
				sl.size = Vector3(d.width - PhysDoor.SLICE_IN - PhysDoor.SLICE_OUT, d.height - 0.25, 0.02)
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = sl
				q.collision_mask = 1
				q.exclude = [d.leaf.get_rid()]
				var b := Basis(Vector3.UP, d.yaw0 + d.swing * a)
				q.transform = Transform3D(b, d.global_position + b * Vector3(PhysDoor.SLICE_IN + (d.width - PhysDoor.SLICE_IN - PhysDoor.SLICE_OUT) * 0.5, d.height * 0.5, 0))
				var hits: Array = d.get_world_3d().direct_space_state.intersect_shape(q, 4)
				var names := []
				for h in hits:
					names.append(str(h.collider.get_path()) + " @" + str(h.collider.global_position.snapped(Vector3.ONE * 0.1)))
				print("DOORHIT ", a, " ", names)
			print("DOOR pos ", d.global_position, " angle ", d.angle, " max_open ", d.max_open, " swing ", d.swing, " width ", d.width, " yaw0 ", d.yaw0, " tip ", d.tip())
	var dd: PhysDoor = null
	for d in PhysDoor.doors:
		if is_instance_valid(d) and d.global_position.distance_to(Vector3(-0.65, 0, -8.6)) < 1.0:
			dd = d
	var tt := 0.0
	while dd.angle < dd.max_open - 0.35 and tt < 20.0:
		await get_tree().physics_frame
		dd.shove(1.4 / 60.0)
		tt += 1.0 / 60.0
	print("DOORPUSH calm creature takes ", tt, " s to get it to ", dd.angle)
	dd.angle = 0.75
	dd._apply()
	tt = 0.0
	while dd.angle < dd.max_open - 0.35 and tt < 20.0:
		await get_tree().physics_frame
		dd.shove(5.0 / 60.0)
		tt += 1.0 / 60.0
	print("DOORPUSH angry creature takes ", tt, " s to get it to ", dd.angle)
	await _snap("opened")
	p.global_position = Vector3(-0.6, 0.05, -9.6)
	await get_tree().create_timer(0.5).timeout
	await _snap("close")
	# down the stairs
	p.global_position = Vector3(-0.6, -2.4, -6.0)
	p.yaw = 0.0
	await get_tree().create_timer(0.5).timeout
	await _snap("below_looking_back")
	get_tree().quit()

func _snap(n: String) -> void:
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
