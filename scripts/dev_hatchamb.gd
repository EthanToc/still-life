extends Node
## Dev: the creature under a trapdoor, lid ajar (`-- --hatchamb --out=DIR`,
## needs a real renderer). Logs HATCHAMB lines and takes pictures.

var out := "/tmp/hatchamb"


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
	await _wait(6)
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out + "/" + name + ".png")


func _run() -> void:
	var c := get_parent()
	await _wait(420)
	var h: FarmHunt = c.hunt
	await _wait(60)
	var m: Mimic = h.mimics[0]
	var p: Player = c.player
	c.flags.power_cut = true
	p.enabled = true
	p.light_on = true
	p.battery = 1.0
	p.drain = 0.0
	var under := Vector3(-5.2, Farm.CRAWL_Y, -5.05)
	m.global_position = under
	m.state = Mimic.State.HUNTING
	m.goal_kind = "ambush"
	m._amb_waiting = true
	m._amb_hatch = "dining"
	m._amb_spot = under
	m._amb_door = Vector3(-5.2, 0, -5.05)
	m._amb_t = 60.0
	m.hunt_t = 60.0
	h.hatch_ambush_begin(m, "dining")
	await _wait(240)
	print("HATCHAMB lid ", c.info.hatches.dining.node.rotation.z, " armed ", h.hatch_amb._armed, " state ", Mimic.State.keys()[m.state])
	# look at the slit from the east, torch on it
	p.global_position = Vector3(-3.3, 0.05, -5.05)
	p.velocity = Vector3.ZERO
	var eye := p.global_position + Vector3(0, 1.55, 0)
	var d := Vector3(-4.93, -0.04, -5.05) - eye
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await _wait(30)
	await _snap("slit_eyes")
	print("HATCHAMB eyes visible ", h.hatch_amb._eyes.visible)
	# creep across it crouched, moving
	p.crouch_on = true
	p.bot_on = true
	p.global_position = Vector3(-6.0, 0.05, -5.05)
	p.yaw = -PI * 0.5
	p.pitch = 0.0
	p.bot_input = Vector2(0, -1)
	for i in (0 if "--skipcreep" in OS.get_cmdline_user_args() else 240):
		await get_tree().physics_frame
		if i % 40 == 0:
			print("HATCHAMB creeping x=", p.global_position.x, " speed ", p.velocity.length(), " on_t ", h.hatch_amb._on_t)
	p.bot_input = Vector2.ZERO
	print("HATCHAMB after creeping across: armed ", h.hatch_amb._armed, " hunt state ", h.state)
	p.bot_on = false
	p.crouch_on = false
	p.global_position = Vector3(-5.2, 0.05, -5.05)
	await _wait(120)
	print("HATCHAMB after standing on it: armed ", h.hatch_amb._armed, " hunt state ", h.state, " (CAUGHT=", FarmHunt.CAUGHT, ")")
	get_tree().quit()
