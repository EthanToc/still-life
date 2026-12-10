extends Node
## Dev only. `-- --corn --out=DIR`: stills of the cornfield path to the barn.

func _ready() -> void:
	var c := get_parent()
	var out := "/tmp/corn"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(5.0).timeout
	c.player.light_on = true
	c.player.drain = 0.0
	var views := [
		["yard", Vector3(-1.0, 0.05, -19.5), Vector3(-1.0, 1.4, -30.0)],
		["path1", Vector3(-1.0, 0.05, -25.0), Vector3(6.5, 1.2, -31.0)],
		["path2", Vector3(6.5, 0.05, -34.5), Vector3(-6.5, 1.2, -39.5)],
		["door", Vector3(-6.5, 0.05, -41.5), Vector3(0.0, 1.5, -46.0)],
		["barn_front", Vector3(0.0, 0.05, -43.0), Vector3(0.0, 2.0, -46.0)],
		["off_path", Vector3(10.0, 0.05, -30.0), Vector3(2.0, 1.2, -36.0)],
	]
	for v in views:
		var p: Player = c.player
		p.global_position = v[1]
		var to: Vector3 = v[2] - (v[1] + Vector3(0, 1.6, 0))
		p.yaw = atan2(-to.x, -to.z)
		p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, v[0]])
	get_tree().quit()
