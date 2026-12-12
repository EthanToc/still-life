extends Node
## Dev only: films the tense-moment pieces as PNG sequences for clips.
## `godot --rendering-driver opengl3 --fixed-fps 30 -- --tense --part=torch|ladder|truck|window|dark --out=DIR [--open]`
## Then: ffmpeg -framerate 30 -i DIR/%04d.png out.mp4

var c: Node
var p: Player
var out := "/tmp/tense"
var part := "torch"
var n := 0


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--part="):
			part = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(k: int, rec := false, every := 1) -> void:
	for i in k:
		await get_tree().physics_frame
		if rec and i % every == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%04d.png" % [out, n])
			n += 1


func _at(pos: Vector3, look: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	var d := look - (pos + Vector3(0, 1.55, 0))
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await _frames(3)
	p._snap_flashlight()


func _look(look: Vector3, k: int, rec := true) -> void:
	var d := look - p.camera.global_position
	var y1 := atan2(-d.x, -d.z)
	var p1 := atan2(d.y, Vector2(d.x, d.z).length())
	var y0 := p.yaw
	var p0 := p.pitch
	for i in k:
		var t := smoothstep(0.0, 1.0, float(i + 1) / k)
		p.yaw = lerp_angle(y0, y1, t)
		p.pitch = lerpf(p0, p1, t)
		await _frames(1, rec)


func _run() -> void:
	await get_tree().create_timer(7.5).timeout
	p = c.player
	c.ui.title_card("", "", 0.01)
	p.enabled = true
	p.light_on = true
	p.drain = 0.0
	p.battery = 1.0
	if "--smooth" in OS.get_cmdline_user_args():
		GameSettings.smooth_light = true
		GameSettings.apply()
	c.t = 140.0
	c.flags.gate_closed = true
	match part:
		"torch":
			await _torch()
		"ladder":
			await _ladder()
		"truck":
			await _truck()
		"window":
			await _window()
		"dark":
			await _dark()
		"look":
			await _look_shots()
	print("TENSE done ", part, " frames=", n)
	get_tree().quit()


## Looking around the hall with the torch: quick turns, then a slow sweep.
func _torch() -> void:
	await _at(Vector3(0.0, 0.05, -3.0), Vector3(0.0, 1.2, -9.0))
	await _frames(20, true, 2)
	for lk in [Vector3(-5, 1.2, -5), Vector3(5, 1.2, -5), Vector3(0, 1.2, -10), Vector3(4, 0.8, -1), Vector3(-4, 0.4, -1)]:
		await _look(lk, 14)
		await _frames(10, true, 2)
	await _look(Vector3(-5, 1.2, -6), 60)


func _ladder() -> void:
	c.story.open_all()
	await _at(Vector3(3.5, 0.05, -51.0), Vector3(2.3, 0.6, -51.6))
	await _frames(20, true, 3)
	var w: CrankWheel = c.story._winch
	w.grab(Vector3.ZERO, p.camera)
	w.spin_out()
	await _look(Vector3(2.9, 2.0, -51.85), 60)
	await _frames(300, true, 3)
	await _frames(40, true, 3)


func _truck() -> void:
	c.story.open_all()
	await _at(Vector3(17.1, 0.05, -5.0), Vector3(17.8, 1.45, -5.0))
	await _frames(15, true, 2)
	c._use("pegboard")
	await _frames(45, true, 2)
	p.global_position = Vector3(17.1, 0.05, -2.4)
	await _look(Vector3(10.4, 1.2, -5.0), 24)
	await _frames(260, true, 3)


func _window() -> void:
	c.story.open_all()
	var tin := Carry.make(c.world, Vector3(0, 1.0, 0), "a tin", Vector3(0.08, 0.1, 0.08), Props.mat("metal"))
	await _at(Vector3(-4.6, 0.05, -15.6), Vector3(-4.6, 1.5, -17.2))
	await _frames(20, true, 2)
	tin.body.global_position = p.camera.global_position + Vector3(0, -0.15, -0.5)
	await _frames(3)
	tin.grab(Vector3.ZERO, p.camera)
	await _frames(8, true, 2)
	tin.throw(p.camera)
	await _frames(70, true, 2)


## Stills only: items in a dark room, torch on them and off.
func _dark() -> void:
	c.story.open_all()
	# three small things on the bench, as they'd be in the dark
	for k in 3:
		var it := Pickup.make(c.world, "a thing", Vector3(0.06, 0.12, 0.06), Props.mat("metal"), func(): pass, "cyl")
		it.global_position = Vector3(11.7 + k * 0.45, 0.9, -8.45)
	var spots := [["bench", Vector3(12.2, 0.05, -7.5), Vector3(12.2, 0.9, -8.45)], ["pegboard", Vector3(16.0, 0.05, -5.0), Vector3(17.8, 1.45, -5.0)]]
	for sp in spots:
		await _at(sp[1], sp[2])
		await _frames(20)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_torch.png" % [out, sp[0]])
		p.light_on = false
		await _frames(120)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_off.png" % [out, sp[0]])
		p.light_on = true
		await _frames(10)


## Stills for comparing the dithered and smooth light.
func _look_shots() -> void:
	var views := [["hall", Vector3(0.0, 0.05, -3.0), Vector3(0.0, 1.2, -9.0)], ["pegboard", Vector3(17.1, 0.05, -5.0), Vector3(17.8, 1.45, -5.0)],
		["garage", Vector3(11.0, 0.05, -2.0), Vector3(15.0, 1.0, -7.0)]]
	for v in views:
		await _at(v[1], v[2])
		await _frames(25)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, v[0]])
