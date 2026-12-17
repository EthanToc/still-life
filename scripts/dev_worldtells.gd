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
