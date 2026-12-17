extends Node
## Dev only. `-- --worldtells --nohunt --out=DIR`: stills of the world's tells
## (scripts/world_tells.gd): corn shaking where the creature pushes through it,
## dust from the ceiling under its feet upstairs, dust at your feet.

var c
var out := "/tmp/wt"


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _look(from: Vector3, at: Vector3) -> void:
	var p: Player = c.player
	p.global_position = from
	var to: Vector3 = at - (from + Vector3(0, 1.6, 0))
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	await get_tree().create_timer(5.0).timeout
	c.ui.visible = false
	c.player.light_on = true
	c.player.drain = 0.0
	c.flags.power_cut = true
	c.story._open_barn(true)
	var wt: WorldTells = c.get_node("WorldTells")
	if "--hedge" in OS.get_cmdline_user_args():
		var lamp := OmniLight3D.new()
		lamp.omni_range = 8.0
		lamp.light_energy = 2.0
		c.add_child(lamp)
		lamp.global_position = Vector3(-18.5, 3.0, -10.0)
		_look(Vector3(-15.5, 0.05, -9.0), Vector3(-20.0, 3.0, -10.0))
		for i in 3:
			wt._leaves(Vector3(-20.4, 3.3, -10.0 + i * 0.6))
		for t in [0.2, 0.6, 1.2, 1.8]:
			await get_tree().create_timer(0.4).timeout
			await _shot("hedge_%.1f" % t)
		get_tree().quit()
		return
	if "--prints" in OS.get_cmdline_user_args():
		await _prints(wt)
		get_tree().quit()
		return
	if "--sway" in OS.get_cmdline_user_args():
		await _sway()
		get_tree().quit()
		return
	# --- corn: the creature moving through it, 6 m ahead
	var r: Rect2 = c.info.corn[c.info.corn.size() / 2]
	print("WT corn rect ", r, " rects ", c.info.corn.size())
	var ctr := r.get_center()
	var me := Vector3(ctr.x, 0.05, ctr.y + 4.0)
	for k in 2:
		for i in 6:
			_look(me, Vector3(ctr.x, 1.0, ctr.y + 1.0))
			var pos := Vector3(ctr.x - 1.5 + 0.6 * i, 0.0, ctr.y + 1.0)
			Grass.push(1, pos, 0.0 if k == 0 else 1.0)
			await get_tree().create_timer(0.12).timeout
			if i % 2 == 0:
				await _shot("corn_%s_%d" % ["none" if k == 0 else "creature", i])
	Grass.push(1, Vector3(0, -100, 0), 0.0)
	# --- dust from the ceiling: it walks overhead, hall
	_look(Vector3(0.4, 0.05, -5.0), Vector3(0.4, 3.2, -7.5))
	c.player.light_on = true
	await get_tree().create_timer(0.5).timeout
	for i in 3:
		wt.ceiling_dust(Vector3(0.4 + 0.1 * i, Farm.UP, -7.0), 1.0)
		await get_tree().create_timer(0.3).timeout
	wt._burst(Vector3(0.4, 1.9, -7.2), 24, 0.6, Vector3.ZERO, 0.0, 3.0)
	for t in [0.2, 0.6, 1.2, 2.0]:
		await get_tree().create_timer(t if t == 0.2 else 0.5).timeout
		await _shot("dust_ceiling_%.1f" % t)
	# --- floor dust: crouch, then a bang on your floor
	_look(Vector3(0.4, 0.05, -5.0), Vector3(0.4, 0.2, -6.5))
	c.player.crouched = true
	await get_tree().create_timer(0.4).timeout
	await _shot("dust_crouch")
	c.player.made_sound.emit(Vector3(0.4, 0.2, -6.4), 16.0, "bang")
	for t in [0.3, 0.8]:
		await get_tree().create_timer(0.4).timeout
		await _shot("dust_bang_%.1f" % t)
	get_tree().quit()


## `--sway`: a curtain and a cobweb, at rest and then pushed by the air.
func _sway() -> void:
	var items: Array = c.info.sway
	var fill := OmniLight3D.new()    # dev only: so the stills can be read
	fill.omni_range = 9.0
	fill.light_energy = 1.6
	c.player.camera.add_child(fill)
	print("WT sway items ", items.size())
	var cur = null
	for it in items:
		if it.kind == "curtain" and it.node.global_position.y < 2.7 and it.node.global_position.y > 1.5:
			cur = it
			break
	var web = null
	for it in items:
		if it.kind == "web" and it.node.global_position.y > 6.0:
			web = it
			break
	for pair in [[cur, "curtain", 2.2], [web, "web", 1.6]]:
		var it = pair[0]
		var p: Vector3 = it.node.global_position
		print("WT ", pair[1], " at ", p)
		var d: float = pair[2]
		var dir := Vector3(0.0 - p.x, 0.0, -6.0 - p.z).normalized()
		var from := p + dir * d
		from.y = p.y - 2.55 if pair[1] == "web" else 0.05
		_look(from, p + Vector3(0, -0.2, 0))
		await get_tree().create_timer(0.6).timeout
		await _shot("sway_%s_rest" % pair[1])
		it.vel = 1.6 if pair[1] == "curtain" else 2.4
		for i in 3:
			await get_tree().create_timer(0.16).timeout
			print("WT ", pair[1], " ang ", snappedf(it.ang, 0.001))
			await _shot("sway_%s_%d" % [pair[1], i])


## `--prints`: your muddy boots walking in from the porch (real path: the
## player on mud, then boards), and a trail of its wet feet in the hall.
func _prints(wt: WorldTells) -> void:
	var fill := OmniLight3D.new()    # dev only: so the stills can be read
	fill.omni_range = 9.0
	fill.light_energy = 1.2
	c.player.camera.add_child(fill)
	var p: Player = c.player
	# its trail first: a dozen steps down the hall, then one print per few seconds older
	for i in 14:
		wt.prints.stamp(Vector3(0.1, 0.0, -1.0 - 0.5 * i), Vector3(0, 0, -1), 1.0 if i % 2 == 0 else -1.0, "foot", 0.95 - 0.02 * i)
	# you: step onto the yard mud, then walk in through the hall
	p.surface = "mud"
	wt._mud = 1.0
	p.global_position = Vector3(0.3, 0.05, 1.5)
	p.bot_on = true
	p.bot_input = Vector2(0, -1)
	p.yaw = 0.0
	var n0 := 0
	for k in 240:
		await get_tree().physics_frame
		p.surface = "wood" if p.global_position.z < -0.4 else "mud"
	p.bot_input = Vector2.ZERO
	var shown := 0
	for it in wt.prints._items:
		if it.node.visible and it.kind == "boot":
			shown += 1
	print("WT boot prints ", shown, " mud left ", snappedf(wt._mud, 0.01))
	_look(Vector3(0.1, 0.05, -0.2), Vector3(0.1, 0.0, -4.5))
	p.yaw = 0.0
	await get_tree().create_timer(0.4).timeout
	await _shot("prints_fresh")
	wt.prints._items[0].age = 0.0
	for it in wt.prints._items:
		if it.kind == "foot":
			it.age += 40.0
	await get_tree().create_timer(0.3).timeout
	await _shot("prints_drying")
