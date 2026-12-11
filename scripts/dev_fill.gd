extends Node
## Dev only: audits FurnitureFill (every drawer and cupboard) and snaps the
## kitchen and dining room with things open.
## `godot -- --fill [--out=DIR]`

var c: Node
var p: Player
var out := "/tmp/fill"


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _at(pos: Vector3, look: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	var d := look - (pos + Vector3(0, 1.55, 0))
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await _frames(3)
	p._snap_flashlight()


func _snap(name: String) -> void:
	await _frames(20)
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _run() -> void:
	await get_tree().create_timer(7.5).timeout
	p = c.player
	c.ui.title_card("", "", 0.01)
	p.enabled = true
	p.light_on = true
	p.drain = 0.0
	p.battery = 1.0
	var drawers := 0
	var doors := 0
	var stash := 0
	var carries := 0
	var bad := 0
	for g in Grabbable.all:
		if g is PhysDrawer:
			drawers += 1
		elif g is PhysDoor and g.small:
			doors += 1
		elif g is DrawerStash:
			stash += 1
		elif g is Carry:
			carries += 1
			if g.body.global_position.y < -0.1:
				bad += 1
	print("FILL drawers=%d cupboard_doors=%d stash=%d carry=%d fallen=%d" % [drawers, doors, stash, carries, bad])
	# open everything in the kitchen and dining room, look
	for g in Grabbable.all:
		if g is PhysDrawer and g.global_position.distance_to(Vector3(-3.4, 0.8, -11.3)) < 1.5:
			g._auto = g.travel
		if g is PhysDoor and g.small and g.global_position.distance_to(Vector3(-3.4, 1.0, -11.5)) < 2.0:
			g._auto = 1.6
	await _at(Vector3(-3.4, 0.05, -9.9), Vector3(-3.4, 0.9, -11.5))
	await _snap("kitchen_open")
	await _at(Vector3(-3.4, 0.05, -10.4), Vector3(-3.4, 1.9, -11.6))
	await _snap("wall_open")
	# walk into the open counter: the blocker must stop us
	p.global_position = Vector3(-3.4, 0.05, -10.9)
	for i in 60:
		p.velocity = Vector3(0, p.velocity.y, -1.5)
		p.move_and_slide()
		await get_tree().physics_frame
	print("FILL walk-in z=%.2f (counter front at -11.3)" % p.global_position.z)
	# take a stash item from a drawer by hand
	for g in Grabbable.all:
		if g is DrawerStash:
			g.noise = func(a, b, k): print("noise ", k)
			await _at(g.global_position + Vector3(0, 0.0, 0.0) + Vector3(0.3, -g.global_position.y + 0.05, 0.4), g.global_position)
			c.hands.sim = true
			c.hands.focus = g
			c.hands.press()
			await _frames(5)
			print("FILL took ", g.label, " held=", c.hands.held, " ", c.hands.held is Carry)
			break
	get_tree().quit()
