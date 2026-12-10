extends Node
## Dev: wind the hall clock and watch the cellar key fall, then pick it up
## (`-- --keycheck --out=DIR`, needs a real renderer, e.g. xvfb).

var out := "/tmp/key"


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


func _run() -> void:
	var c := get_parent()
	await _wait(420)
	var p: Player = c.player
	p.enabled = true
	p.light_on = true
	p.global_position = Vector3(0.6, 0.05, -1.2)
	p.yaw = PI * 0.5
	p.pitch = -0.85
	await _wait(5)
	c.story._wound()
	await _wait(12)
	await _snap("falling")
	await _wait(50)
	await _snap("lying")
	print("KEY lying ", c.has("cellar_key"))
	c._use("clock_key")
	await _wait(30)
	await _snap("taken")
	print("KEY taken ", c.has("cellar_key"))
	get_tree().quit()
