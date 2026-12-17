extends Node
## Dev: the open-farm fog (`-- --foglook --nohunt --out=DIR`). Stills of the fog
## standing still, with the torch, after walking through it (the trail), and
## with a stand-in for the creature moving through it. Prints the frame time.

var c
var out := "/tmp"


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	_run()


func _shot(name: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _fog() -> FarmFog:
	for n in c.world.find_children("*", "FarmFog", true, false):
		return n
	return null


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(2.0).timeout
	c.ui.visible = false
	c.t = 300.0
	c.night = 1.0
	var p: Player = c.player
	p.global_position = Vector3(-2.0, 0.05, -22.0)
	p.yaw = 0.0
	p.pitch = 0.0
	p.light_on = true
	p.battery = 1.0
	p.drain = 0.0
	var f := _fog()
	print("FOG node ", f, " puffs ", GameSettings.fog_puffs)
	await get_tree().create_timer(3.0).timeout
	await _shot("fog_torch")
	p.light_on = false
	await _shot("fog_dark")
	p.light_on = true
	# porch light and windows: stand in the yard, torch off, house lamps on
	c.flags.power_cut = false
	p.global_position = Vector3(0.0, 0.05, 6.0)
	p.yaw = 0.0
	p.light_on = false
	await get_tree().create_timer(1.5).timeout
	for l in c.info.yard_lights + c.info.lights:
		l.node.visible = true
	await get_tree().create_timer(0.5).timeout
	print("FOGLAMPS ", f.lamps_found, " lights ", c.info.lights.size(), " yard ", c.info.yard_lights.size(), " pc ", c.flags.get("power_cut"))
	for l in c.info.yard_lights:
		print("YL ", l.node.light_energy, " ", l.node.visible, " ", l.node.global_position)
	await _shot("fog_porch")
	p.light_on = true
	p.global_position = Vector3(-2.0, 0.05, -22.0)
	# walk a line (teleport in steps so the trail forms), then turn and look back
	for i in 40:
		p.global_position = Vector3(-2.0, 0.05, -22.0 - i * 0.12)
		await get_tree().create_timer(0.05).timeout
	p.yaw = PI
	await _shot("fog_trail")
	# a stand-in creature walking across, 5 m ahead
	var fake := Node3D.new()
	c.world.add_child(fake)
	f.debug_node = fake
	p.yaw = 0.0
	for i in 60:
		fake.global_position = Vector3(-6.0 + i * 0.1, 0.0, -31.0)
		await get_tree().create_timer(0.05).timeout
	await _shot("fog_creature")
	for i in 30:
		await get_tree().create_timer(0.05).timeout
	await _shot("fog_creature_still")
	# the gap: the same still creature 4 m ahead, fog pushed aside by it moving, then not
	for i in 40:
		fake.global_position = Vector3(-3.0 + i * 0.05, 0.0, -26.0)
		await get_tree().create_timer(0.05).timeout
	await _shot("gap_moving")
	f.debug_node = null
	await get_tree().create_timer(0.4).timeout
	await _shot("gap_off")
	# cost: wall time per frame at each preset's puff count (software GL here, so only relative)
	for n in [0, 70, 160, 280]:
		GameSettings.fog_puffs = n
		await get_tree().create_timer(0.5).timeout
		var t0 := Time.get_ticks_usec()
		for i in 20:
			await RenderingServer.frame_post_draw
		print("FOGCOST puffs %d: %.1f ms/frame" % [n, (Time.get_ticks_usec() - t0) / 20000.0])
	get_tree().quit()
