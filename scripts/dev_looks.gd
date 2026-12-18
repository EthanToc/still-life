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


func _eyes() -> void:
	# the creature standing in the living room's far corner, in the dark
	var p: Player = c.player
	var body := CreatureBody.new()
	c.world.add_child(body)
	body.global_position = Vector3(4.6, 0.0, -4.3)
	var me := Vector3(2.0, 0.05, -0.8)
	var f := (me - body.global_position)
	body.rotation.y = atan2(f.x, f.z)
	body.set_skin({})
	body.eyes_open = true
	body.apply(Poses.stand())
	var to := atan2(-(body.global_position.x - me.x), -(body.global_position.z - me.z))
	for k in [["a_on_it", -0.4], ["b_beside", -0.05], ["c_further", 0.35], ["d_far_off", 0.7], ["d_torch_off", 0.0]]:
		p.light_on = k[0] != "d_torch_off"
		await _at(me, to + k[1], -0.1)
		await _shot("eyes_" + k[0], 2.0)
	body.set_skin(Poses.skin("armchair"))
	body.apply(Poses.get_pose("armchair"))
	p.light_on = true
	await _at(me, to - 0.05, -0.1)
	await _shot("eyes_e_under_dust_sheet", 2.0)


func _run() -> void:
	await get_tree().create_timer(5.0).timeout
	var p: Player = c.player
	if "--chaserun" in OS.get_cmdline_user_args():
		# you run across the yard, looking back over your shoulder at it
		c.ui.visible = false
		c.t = 999.0
		var fx: Node = null
		for n in c.get_children():
			if n.get_script() == load("res://scripts/chase_fx.gd"):
				fx = n
		await _at(Vector3(-9.0, 0.05, 6.0), -PI * 0.5)
		p.light_on = true
		fx._arm()
		fx._start("chase")
		var me := Vector3(-9.0, 0.05, 6.0)
		var side: Camera3D = null
		if "--side" in OS.get_cmdline_user_args():
			# a camera off to its flank, to see the run's bend and stride
			side = Camera3D.new()
			side.fov = 50.0
			c.world.add_child(side)
			side.make_current()
			var lamp := OmniLight3D.new()
			lamp.omni_range = 9.0
			lamp.light_energy = 2.5
			side.add_child(lamp)
		for k in 48:
			for i in 6:
				me.x += 3.4 / 60.0
				p.global_position = me
				await get_tree().physics_frame
			var b: Vector3 = fx.body.global_position
			p.yaw = atan2(-(b.x - me.x), -(b.z - me.z))
			p.pitch = -0.05
			p._snap_flashlight()
			if side:
				side.global_position = b + Vector3(0.0, 1.2, 3.6)
				side.look_at(b + Vector3(0.0, 1.1, 0.0))
			if k % 4 == 3:
				await _shot("chaserun_%02d" % k, 0.0)
		get_tree().quit()
		return
	if "--chaseeyes" in OS.get_cmdline_user_args():
		c.ui.visible = false
		c.night = 1.0
		c.t = 999.0
		c.flags.power_cut = true
		c._set_power(false)
		var fx: Node = null
		for n in c.get_children():
			if n.get_script() == load("res://scripts/chase_fx.gd"):
				fx = n
		await _at(Vector3(0.0, 0.05, -2.0), PI)
		p.light_on = true
		fx._arm()
		fx._start("chase")
		for k in 6:
			await get_tree().create_timer(0.8).timeout
			var b: Vector3 = fx.body.global_position
			var me := p.global_position
			var yaw := atan2(-(b.x - me.x), -(b.z - me.z))
			await _at(me, yaw + [0.0, 0.6, 0.0, 0.9, 0.0, 0.5][k], 0.05)
			print("chase eyes ", k, " dist ", me.distance_to(b), " open ", fx.body.eyes_open, " fwd·cam ", fx.body.eye_fwd.dot((me - b).normalized()))
			await _shot("chase_%d" % k, 0.05)
		get_tree().quit()
		return
	if "--shadowflip" in OS.get_cmdline_user_args():
		# one fixed view of the dining table; only which lamps cast shadows changes
		c.ui.visible = false
		for n in c.get_children():
			if n.get_script() == load("res://scripts/looks.gd"):
				n.set_process(false)
		p.light_on = false
		var from := Vector3(0.0, 0.05, -3.0)
		await _at(from, PI * 0.5, -0.1)
		var lamps: Array = []
		for l in c.info.lights:
			l.node.visible = true
			lamps.append(l.node)
		lamps.sort_custom(func(a, b): return a.global_position.distance_to(Vector3(-3.6, 2.4, -3.0)) < b.global_position.distance_to(Vector3(-3.6, 2.4, -3.0)))
		var cfgs := {"none": [], "dining": [0], "half": [0], "other_two": [2, 3]}
		for k in cfgs:
			for i in lamps.size():
				lamps[i].shadow_enabled = i in cfgs[k]
				lamps[i].shadow_opacity = 0.5 if k == "half" else 1.0
			print("flip ", k, " lamps ", cfgs[k].map(func(i): return lamps[i].global_position))
			await _shot("flip_" + k, 0.8)
		get_tree().quit()
		return
	if "--shadowwalk" in OS.get_cmdline_user_args():
		# walk through the house turning your head; count how often any lamp's shadows flip
		c.ui.visible = false
		var ls: Array = []
		for l in c.info.lights:
			l.node.visible = true
			ls.append(l.node)
		var prev: Array = []
		var flips := 0
		var steps := 0
		for k in 48:
			var x := lerpf(5.0, -5.0, k / 47.0)
			var yaw := sin(k * 0.7) * 1.6 + PI * 0.5
			if "--inroom" in OS.get_cmdline_user_args():
				x = -3.6 + sin(k * 0.4) * 1.8
			await _at(Vector3(x, 0.05, -3.0 + sin(k * 0.3)), yaw, 0.0)
			await get_tree().create_timer(0.3 if "--inroom" not in OS.get_cmdline_user_args() else 0.4).timeout
			var now: Array = ls.map(func(n): return n.shadow_enabled)
			if k % 8 == 0:
				print("walk ", k, " shadowed ", ls.filter(func(n): return n.shadow_enabled).map(func(n): return n.global_position))
			if prev.size() > 0:
				for i in now.size():
					if now[i] != prev[i]:
						flips += 1
			prev = now
			steps += 1
		print("shadowwalk flips ", flips, " in ", steps, " steps")
		get_tree().quit()
		return
	if "--lightcheck" in OS.get_cmdline_user_args():
		# the dining table from a ring of spots: same table, so it should look equally lit
		c.ui.visible = false
		var tgt := Vector3(-3.6, 0.8, -3.0)
		if "--dark" in OS.get_cmdline_user_args():
			c.night = 1.0
			c.flags.power_cut = true
			c._set_power(false)
		p.light_on = true
		var k := 0
		var spots_far := [Vector3(0, 0.05, -3.0), Vector3(-0.8, 0.05, -2.0), Vector3(-0.8, 0.05, -4.2), Vector3(0.8, 0.05, -3.0), Vector3(-1.4, 0.05, -3.0), Vector3(0.0, 0.05, -1.5), Vector3(0.0, 0.05, -4.5), Vector3(-2.0, 0.05, -1.0)]
		var pitches := [0.0, 0.12, 0.0, 0.12, -0.05, 0.1, 0.0, 0.05]
		for a in spots_far:
			var from: Vector3 = a
			await _at(from, atan2(-(tgt.x - from.x), -(tgt.z - from.z)), pitches[k] if spots_far.size() == pitches.size() else -0.15)
			var n := 0
			for l in c.info.lights:
				if is_instance_valid(l.node) and l.node.is_visible_in_tree():
					n += 1
			var dl: Light3D = null
			for l in c.info.lights:
				l.node.visible = true
				if l.node.global_position.distance_to(Vector3(-3.6, 2.4, -3.0)) < 0.5:
					dl = l.node
			await get_tree().create_timer(0.6).timeout
			print("lightcheck ", k, " dining lamp shadowed: ", dl.shadow_enabled if dl else "?")
			await _shot("lc_%d" % k, 0.6)
			k += 1
		get_tree().quit()
		return
	if "--lamps" in OS.get_cmdline_user_args():
		# each kind of fixture, lit, seen from below and from across the room
		c.ui.visible = false
		var views := [
			["hall", Vector3(0, 0.05, -5.5), 0.0, 0.5, Vector3(0, 0.05, -3.0)],
			["dining", Vector3(-3.6, 0.05, -5.5), 0.0, 0.45, Vector3(-3.6, 0.05, -3.0)],
			["upstairs", Vector3(-3.6, 2.85, -6.0), 0.0, 0.4, Vector3(-3.6, 2.85, -3.0)],
			["garage", Vector3(9.0, 0.05, -8.0), 0.0, 0.4, Vector3(9.0, 0.05, -5.0)],
			["cellar", Vector3(0.0, -2.55, -3.0), 0.0, 0.3, Vector3(0.0, -2.55, -6.0)],
			["yard", Vector3(0.0, 0.05, 11.0), -PI * 0.5, 0.35, Vector3(2.4, 0.05, 7.0)],
			["porch", Vector3(0.0, 0.05, 4.5), 0.0, 0.3, Vector3(0.9, 0.05, 0.4)],
			["barn", Vector3(-3.6, 0.05, -44.0), PI, 0.3, Vector3(-3.6, 0.05, -47.3)],
		]
		for v in views:
			var at: Vector3 = v[1]
			var tgt: Vector3 = v[4]
			var yaw := atan2(-(tgt.x - at.x), -(tgt.z - at.z))
			p.light_on = false
			for lift in [0.4, 0.9]:
				await _at(at, yaw, lift)
				await _shot("lamp_%s_%d" % [v[0], int(lift * 10)], 1.0)
		get_tree().quit()
		return
	if "--grass" in OS.get_cmdline_user_args():
		c.ui.visible = false
		p.light_on = true
		var k := 0
		for pitch in [-1.4, -0.9, -0.5, 0.0]:
			await _at(Vector3(-19.0, 0.05, -15.0), 0.3, pitch)
			await _shot("grass_%d" % k, 0.5)
			k += 1
		# crouched in the middle of the patch, looking round and down
		Input.action_press("crouch")
		for v in [[-1.3, 0.0], [-0.7, 1.2], [-0.3, 2.4], [0.0, 3.6]]:
			await _at(Vector3(-19.0, 0.05, -16.5), v[1], v[0])
			await _shot("grass_%d" % k, 0.8)
			k += 1
		Input.action_release("crouch")
		get_tree().quit()
		return
	if "--eyes" in OS.get_cmdline_user_args():
		c.ui.visible = false
		c.night = 1.0
		c.t = 999.0
		c.flags.power_cut = true
		c._set_power(false)
		await _eyes()
		get_tree().quit()
		return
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
	for k in 3:
		await _at(Vector3(-2.0 - k * 0.6, 0.05, -8.0), PI * 0.5 + 0.5 - k * 0.35, -0.1)
		await _shot("06%s_kitchen_torch_grazing" % ["a", "b", "c"][k])
	await _at(Vector3(3.6, 0.05, -1.4), 0.6, -0.15)
	await _shot("07_living_torch")
	await _at(Vector3(-2.0, 2.85, -2.0), PI * 0.5)
	await _shot("08_caseys_room_torch")
	await _at(Vector3(-2.0, -2.55, -9.0), -PI * 0.6)
	await _shot("09_cellar_torch")
	await _at(Vector3(0.0, 0.05, -23.5), 0.4)
	await _shot("10_barn_torch")
	p.light_on = false
	await _at(Vector3(4.5, 0.05, -4.0), PI, -0.2)
	await _shot("11_living_torch_off", 5.0)
	await _at(Vector3(-4.5, 0.05, -9.5), PI * 0.5, -0.2)
	await _shot("12_kitchen_torch_off", 1.0)
	await _at(Vector3(0.6, 0.05, -10.5), -PI * 0.5)
	await _shot("13_bathroom_torch_off", 1.0)
	await _at(Vector3(0.75, 0.05, -10.4), -PI * 0.5 + 0.05)
	await _shot("13b_bathroom_torch_off_moved", 0.3)
	await _at(Vector3(1.8, 0.05, -2.2), -PI * 0.5 + 0.3)
	await _shot("15_living_from_hall_torch_off", 1.0)
	await _at(Vector3(-1.6, 2.85, -2.0), PI * 0.5 - 0.3)
	await _shot("16_upstairs_room_torch_off", 1.0)
	await _at(Vector3(12.0, 0.05, -4.0), -PI * 0.5)
	await _shot("14_garage_torch_off", 1.0)
	get_tree().quit()
