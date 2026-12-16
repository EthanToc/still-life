extends Node
## Dev only: stills of the torch hand from a few head angles and zoom levels.
## `godot --rendering-driver opengl3 -- --grip --out=DIR`
var c: Node
var p: Player
var out := "/tmp/grip"


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _shot(nm: String) -> void:
	for i in 6:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, nm])


func _run() -> void:
	await get_tree().create_timer(7.5).timeout
	p = c.player
	c.ui.title_card("", "", 0.01)
	p.enabled = true
	p.light_on = true
	p.drain = 0.0
	p.battery = 1.0
	c.t = 140.0
	p.global_position = Vector3(0.0, 0.05, -3.0)
	p.yaw = 0.0
	p.pitch = 0.0
	await _shot("a_normal")
	p.pitch = -0.3
	await _shot("b_down")
	p.pitch = -0.1
	var cam := Camera3D.new()
	p.camera.add_child(cam)
	cam.fov = 28.0
	cam.near = 0.02
	var tgt := Vector3(0.14, -0.2, -0.3)
	var views := {"side": Vector3(0.6, -0.12, -0.3), "top": Vector3(0.2, 0.25, -0.3), "front": Vector3(0.1, -0.15, -0.8), "palm": Vector3(-0.2, -0.2, -0.3)}
	for k in views:
		cam.position = views[k]
		cam.look_at(cam.global_position + (p.camera.global_transform * tgt - cam.global_position), Vector3.UP)
		cam.make_current()
		await _shot("v_" + k)
	get_tree().quit()
