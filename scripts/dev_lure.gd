extends Node
## Dev: show the coat-rack lure in Casey's room from three spots
## (`-- --lure --out=DIR`, needs a real renderer, e.g. xvfb).

var out := "/tmp/lure"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out + "/" + name + ".png")


func _look(from: Vector3, at: Vector3, name: String) -> void:
	var p: Player = get_parent().player
	p.global_position = from
	var to := at - (from + Vector3(0, 1.5, 0))
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	await _wait(8)
	await _snap(name)


func _run() -> void:
	var c := get_parent()
	await _wait(420)
	c.player.enabled = true
	c.player.light_on = true
	c.story._set_there(c.story._rack2, true)
	var r: Vector3 = c.story._rack2.global_position
	print("LURE at ", r)
	print("LURE overlap check done")
	await _look(Vector3(-2.2, Farm.UP + 0.05, -3.5), r + Vector3(0, 1.0, 0), "from_door")
	await _look(Vector3(-3.6, Farm.UP + 0.05, -3.5), r + Vector3(0, 1.0, 0), "close")
	await _look(Vector3(-4.6, Farm.UP + 0.05, -1.8), r + Vector3(0, 1.0, 0), "side")
	get_tree().quit()
