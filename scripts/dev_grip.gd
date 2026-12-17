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
	var jar := Carry.make(c.world, p.global_position + Vector3(0, 1.0, -0.8), "a jar", Vector3(0.1, 0.15, 0.1), Props.mat("glass"), true)
	var box := Carry.make(c.world, p.global_position + Vector3(0.5, 1.0, -0.8), "a box", Vector3(0.22, 0.12, 0.16), Props.mat("metal"), false, "box")
	var lamp := OmniLight3D.new()
	lamp.omni_range = 6.0
	lamp.light_energy = 2.5
	p.camera.add_child(lamp)
	var what := {"jar": jar, "box": box}
	for w in what:
		var k: Carry = what[w]
		k.body.global_position = p.camera.global_position + Vector3(0, -0.3, -0.6)
		for i in 3:
			await get_tree().physics_frame
		k.grab(Vector3.ZERO, p.camera)
		p.hands.held = k
		p.hands._sticky = true
		for i in 40:
			await get_tree().physics_frame
		print("CARRYDBG ", w, " local=", p.camera.to_local(k.body.global_position), " held=", k.held, " hands.held=", p.hands.held, " want=", k.hold_local())
		await _shot("k_%s_view" % w)
		var cam := Camera3D.new()
		p.camera.add_child(cam)
		cam.fov = 40.0
		cam.near = 0.02
		var tgt := p.camera.to_global(k.hold_local())
		var vs := {"side": Vector3(-0.7, -0.15, -0.5), "front": Vector3(-0.1, -0.1, -1.0), "above": Vector3(-0.1, 0.35, -0.3)}
		for v in vs:
			cam.position = vs[v]
			cam.look_at(tgt, Vector3.UP)
			cam.make_current()
			await _shot("k_%s_%s" % [w, v])
		cam.queue_free()
		p.camera.make_current()
		k.release()
		p.hands.held = null
		k.body.global_position = Vector3(50, -5, 0)
	get_tree().quit()
