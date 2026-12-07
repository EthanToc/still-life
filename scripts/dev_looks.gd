extends Node
## Dev only: the same handful of views every time, saved as the window shows
## them (film look included), for before/after comparisons of visual work.
## `godot -- --looks --out=DIR [--nofilm]`

var c: Node
var out := "user://looks"


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _at(pos: Vector3, yaw: float, pitch := 0.0) -> void:
	var p: Player = c.player
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.pitch = pitch
	for i in 6:
		await get_tree().physics_frame
	p._snap_flashlight()


func _shot(name: String, wait := 0.4) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _run() -> void:
	await get_tree().create_timer(5.0).timeout
	var p: Player = c.player
	c.ui.visible = false
	await _shot("00_arrival")
	p.light_on = false
	await _at(Vector3(0.2, 0.05, -1.0), 0.0)
	await _shot("01_hall_lamps")
	await _at(Vector3(-3.6, 0.05, -0.7), 0.0, -0.25)
	await _shot("02_dining_lamps")
	await _at(Vector3(3.6, 0.05, -1.4), 0.6)
	await _shot("03_living_lamps")
	await _at(Vector3(-2.5, 0.05, -9.0), PI * 0.5)
	await _shot("04_kitchen_lamps")
	# night falls and the power goes
	c.night = 1.0
	c.t = 999.0
	c.flags.power_cut = true
	c._set_power(false)
	p.light_on = true
	await _at(Vector3(-3.6, 0.05, -0.7), 0.0, -0.25)
	await _shot("05_dining_torch", 1.0)
	await _at(Vector3(-0.6, 0.05, -3.4), 0.0, 0.35)
	await _shot("06_stairs_torch")
	await _at(Vector3(3.6, 0.05, -1.4), 0.6, -0.15)
	await _shot("07_living_torch")
	await _at(Vector3(-2.0, 2.85, -2.0), PI * 0.5)
	await _shot("08_caseys_room_torch")
	await _at(Vector3(-2.0, -2.55, -9.0), -PI * 0.6)
	await _shot("09_cellar_torch")
	await _at(Vector3(0.0, 0.05, -29.5), 0.4)
	await _shot("10_barn_torch")
	p.light_on = false
	await _at(Vector3(4.5, 0.05, -4.0), PI, -0.2)
	await _shot("11_living_torch_off", 5.0)
	await _at(Vector3(-4.5, 0.05, -9.5), PI * 0.5, -0.2)
	await _shot("12_kitchen_torch_off", 1.0)
	await _at(Vector3(-0.5, 0.05, -10.5), -PI * 0.5)
	await _shot("13_bathroom_torch_off", 1.0)
	get_tree().quit()
