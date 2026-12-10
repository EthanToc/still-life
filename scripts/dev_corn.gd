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
	c.story._open_barn(true)
	var views := [
		["living_door", Vector3(3.5, 0.05, -4.2), Vector3(6.5, 1.3, -4.2)],
		["corridor", Vector3(6.6, 0.05, -4.8), Vector3(10.0, 1.3, -5.0)],
		["kitchen_gh", Vector3(-3.0, 0.05, -7.3), Vector3(-9.0, 1.2, -7.3)],
		["gh_in", Vector3(-8.0, 0.05, -7.3), Vector3(-12.0, 1.0, -8.5)],
		["barn_doors", Vector3(0.0, 0.05, -41.0), Vector3(0.0, 2.0, -46.0)],
		["barn_side", Vector3(6.0, 0.05, -42.0), Vector3(-2.5, 2.0, -46.0)],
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
