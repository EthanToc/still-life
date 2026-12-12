extends Node
## Dev only: `-- --focuscheck [--out=FILE]` (headless works).
## For EVERY interactable the chapter has (notes, puzzle pieces, doors, switches),
## finds a spot where a real player body can stand (capsule clear of furniture and
## walls, on a real floor) within reach, looks at it and asks the chapter what the
## crosshair would pick. Fails when the thing can't be stood in front of (buried in
## furniture, behind a wall) or when the prompt would go to a different object.

var c: Node
var fails := 0
var checked := 0


func _ready() -> void:
	c = get_parent()
	_run()


func _levels() -> Array:
	return [0.0, Farm.UP, Farm.CELLAR, Farm.CRAWL_Y, Farm.ATTIC, 2.75]


func _floor_at(x: float, z: float, ref_y: float) -> Variant:
	var space: PhysicsDirectSpaceState3D = c.player.get_world_3d().direct_space_state
	var best = null
	for lv in _levels():
		if lv > ref_y + 0.4 or lv < ref_y - 3.3:
			continue
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, lv + 1.0, z), Vector3(x, lv - 0.5, z), 1)
		q.exclude = [c.player.get_rid()]
		var h := space.intersect_ray(q)
		if not h.is_empty() and absf(h.position.y - lv) < 0.07:
			if best == null or lv > best:
				best = lv
	return best


func _fits(pos: Vector3) -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.26
	cap.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.transform = Transform3D(Basis(), pos + Vector3(0, 0.92, 0))
	q.collision_mask = 1 | 2 | 64
	q.exclude = [c.player.get_rid()]
	return c.player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	await get_tree().physics_frame
	var p: Player = c.player
	p.enabled = false
	c.flags.gate_closed = true
	var seen := {}
	for it in c.info.inter.duplicate():
		if seen.has(it.id):
			continue
		seen[it.id] = true
		checked += 1
		var ok_pos = false
		var wrong := ""
		var target: Vector3 = it.pos
		for rad in [0.6, 0.8, 1.0, 1.25, 1.5]:
			if rad > it.r:
				break
			for k in 16:
				var a := TAU * k / 16.0
				var x: float = target.x + cos(a) * rad
				var z: float = target.z + sin(a) * rad
				var lv = _floor_at(x, z, target.y)
				if lv == null:
					continue
				var feet := Vector3(x, lv + 0.02, z)
				if not _fits(feet):
					continue
				p.global_position = feet
				p.velocity = Vector3.ZERO
				var eye: Vector3 = feet + Vector3(0, 1.55, 0)
				var to: Vector3 = target - eye
				p.yaw = atan2(-to.x, -to.z)
				p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
				await get_tree().physics_frame
				c._find_focus()
				if c.focus != null and c.focus.id == it.id:
					ok_pos = true
					break
				elif c.focus != null and wrong == "":
					wrong = c.focus.id
			if ok_pos:
				break
		if not ok_pos:
			fails += 1
			print("FAIL  %s at %s (%s): %s" % [it.id, it.pos, it.prompt, ("prompt goes to '%s'" % wrong) if wrong != "" else "no standing spot with it in focus"])
	print("focuscheck: %d interactables, %d problems" % [checked, fails])
	get_tree().quit(1 if fails > 0 else 0)
