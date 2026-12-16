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
	_audit_fronts()
	if "--views" in OS.get_cmdline_user_args():
		await _views()
		get_tree().quit()
		return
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


## One shot of each cluster of drawers, lids and cupboard doors, all opened.
func _views() -> void:
	var seen := []
	var n := 0
	for g in Grabbable.all:
		if not (g is PhysDrawer or g is PhysLid or (g is PhysDoor and g.small)):
			continue
		var gp: Vector3 = g.global_position
		var far := true
		for q in seen:
			if q.distance_to(gp) < 1.3:
				far = false
		if not far:
			continue
		seen.append(gp)
		for o in Grabbable.all:
			if o.global_position.distance_to(gp) > 1.3 or ("--solo" in OS.get_cmdline_user_args() and o != g):
				continue
			if o is PhysDrawer:
				o._auto = o.travel
			elif o is PhysLid:
				o.v = 3.0
			elif o is PhysDoor and o.small:
				o._auto = 1.6
		var out: Vector3 = g.global_transform.basis.z
		if g is PhysDoor:
			out = Vector3(0, 0, 1).rotated(Vector3.UP, g.yaw0)
		var look := gp + Vector3(0, 0.1, 0)
		var best := gp
		var free := -1.0
		for sgn in [1.0, -1.0]:
			var cand: Vector3 = gp + out * sgn * 1.3
			cand.y = gp.y - fposmod(gp.y, 3.0) if false else 0.0
			best = cand if sgn > 0.0 else best
		await _at(Vector3(gp.x + out.x * (0.8 if "--solo" in OS.get_cmdline_user_args() else 1.2), _floor_y(gp.y), gp.z + out.z * (0.8 if "--solo" in OS.get_cmdline_user_args() else 1.2)) + Vector3(0, 0.05, 0), look)
		await _snap("v%02d_%s_%d_%d" % [n, g.get_class().to_lower() if false else (g.label.replace(" ", "_")), roundi(gp.x), roundi(gp.z)])
		n += 1


func _floor_y(y: float) -> float:
	# upstairs floors sit at Farm.UP (and the attic above): the highest one below y
	var best := 0.0
	for f in [0.0, Farm.UP, Farm.ATTIC]:
		if f <= y + 0.3 and f > best:
			best = f
	return best


## Is the open side of each drawer, lid and cupboard actually open air (and
## the other side solid)? Catches a piece facing into its wall.
func _audit_fronts() -> void:
	var space := p.get_world_3d().direct_space_state
	var bad := 0
	for g in Grabbable.all:
		if not (g is PhysDrawer or g is PhysLid or (g is PhysDoor and g.small)):
			continue
		var out: Vector3
		var at: Vector3 = g.global_position
		if g is PhysDoor:
			at = g.global_transform * Vector3(g.width * 0.5, g.height * 0.5, 0)
			out = Vector3(0, 0, 1).rotated(Vector3.UP, g.yaw0)
		else:
			out = g.global_transform.basis.z.normalized()
			if g is PhysLid:
				at += Vector3(0, 0.1, 0)
			if g is PhysDrawer:
				at = g.tray.global_position
		var a := _solid(space, at + out * 0.25)
		var b := _solid(space, at - out * 0.25)
		if g is PhysDoor:
			if a or b:
				print("FILL BAD door faces a wall at ", at, " front=", a, " back=", b)
				bad += 1
		elif a:
			print("FILL BAD front blocked: ", g.label, " at ", g.global_position)
			bad += 1
	print("FILL audit done, suspect=%d" % bad)


func _solid(space: PhysicsDirectSpaceState3D, pos: Vector3) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = pos
	q.collision_mask = 1
	return not space.intersect_point(q, 1).is_empty()
