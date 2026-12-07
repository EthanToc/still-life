extends Node
## Dev only (night demo): Amnesia-style wardrobe hiding. You open the
## bedroom wardrobe (one door by hand, one with E), step in among the coats,
## turn round and pull both doors to, and watch through the crack. It comes
## hunting, eases a door open and reaches in while you hold your breath.
## `godot -- --night --wardrobedemo [--held] [--write-movie x.avi --fixed-fps 30]`
## --held: you keep a hand on the door, so it feels you pulling.

var g: Node
var p: Player
var h: Hands


func _ready() -> void:
	g = get_parent()
	_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _look(at: Vector3) -> void:
	var d := at - (p.global_position + Vector3(0, 1.55, 0))
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())


func _turn(look: Vector3, n: int) -> void:
	var d := look - p.camera.global_position
	var y1 := atan2(-d.x, -d.z)
	var p1 := atan2(d.y, Vector2(d.x, d.z).length())
	var y0 := p.yaw
	var p0 := p.pitch
	for i in n:
		var k := smoothstep(0.0, 1.0, float(i + 1) / n)
		p.yaw = lerp_angle(y0, y1, k)
		p.pitch = lerpf(p0, p1, k)
		await get_tree().physics_frame


func _walk(to: Vector3, n: int) -> void:
	for i in n:
		var d := to - p.global_position
		d.y = 0.0
		var v := d.normalized() * minf(Player.WALK * 0.7, d.length() * 30.0) if d.length() > 0.02 else Vector3.ZERO
		p.velocity = Vector3(v.x, p.velocity.y, v.z)
		p.move_and_slide()
		p._lean_on_doors(v)
		p.bob_t += 0.1
		await get_tree().physics_frame


## Hand on `door`, then move it toward open (+) or shut (-) for n frames.
func _swing(door: PhysDoor, dir: float, n: int, speed := 0.006) -> void:
	for i in n:
		if h.held != door:
			break
		var v := door.hand_point() - door.global_position
		v.y = 0.0
		var tangent := door.swing * Vector3(v.z, 0, -v.x)
		door.drag(tangent.normalized() * speed * dir, p.camera)
		await get_tree().physics_frame


func _run() -> void:
	await _frames(3)
	g.start_night(0)
	for m in g.mimics:
		m.queue_free()
	g.mimics.clear()
	g.spawn_times.clear()
	g.move_interval = 99999.0
	g.close_grace = 99999.0
	p = g.player
	h = g.hands
	h.sim = true
	p.enabled = true
	p.light_on = true
	p.drain = 0.0
	p.battery = 1.0
	var hw: Hideaway = null
	for x in Hideaway.all:
		if x.id == "wardrobe":
			hw = x
	var left: PhysDoor = hw.doors[0]
	var right: PhysDoor = hw.doors[1]
	var front := hw.global_position
	var out := hw.global_basis.z
	var side := hw.global_basis.x
	p.reset(front + out * 1.5, 0.0)
	_look(front + Vector3(0, 1.2, 0))
	await _frames(25)
	# one door by hand, eased open
	await _turn(left.global_position + side * 0.42 + Vector3(0, 1.1, 0), 15)
	h._physics_process(0.0)
	print("focus: ", h.prompt_text())
	h.press()
	await _swing(left, 1.0, 45, 0.02)
	h.release()
	# the other with E
	await _turn(right.global_position - side * 0.42 + Vector3(0, 1.1, 0), 12)
	h._physics_process(0.0)
	print("E on: ", h.prompt_text())
	h.quick()
	await _frames(35)
	print("doors open: %.2f %.2f" % [left.angle, right.angle])
	# in among the coats
	await _turn(front - out * 0.6 + Vector3(0, 1.3, 0), 10)
	await _walk(front - out * 0.62, 50)
	print("inside: ", hw.contains(p.global_position), " at ", p.global_position)
	# turn round and pull them to
	await _turn(left.global_transform * Vector3(0.4, 1.05, 0), 25)
	h._physics_process(0.0)
	print("from inside: ", h.prompt_text())
	h.press()
	await _swing(left, -1.0, 60, 0.02)
	h.release()
	await _turn(right.global_transform * Vector3(0.4, 1.05, 0), 18)
	h._physics_process(0.0)
	print("from inside: ", h.prompt_text())
	h.press()
	await _swing(right, -1.0, 60, 0.02)
	h.release()
	await _frames(10)
	print("doors: %.2f %.2f hidden=%s walk_in=%s" % [left.angle, right.angle, p.hidden, p.walk_in])
	# look out through the crack
	await _turn(front + out * 3.0 + Vector3(0, 1.4, 0), 20)
	p.light_on = false
	await _frames(40)
	# it comes hunting, and it's going to look in here
	var m := Mimic.new()
	g.add_child(m)
	m.setup(g)
	m.place_at(0, "coat_rack")
	m._release_spot()
	m.global_position = front + out * 5.0
	g.mimics.append(m)
	await _frames(2)
	m._start_hunt()
	m.hunt_t = 60.0
	var hd = g.hide_by_id("wardrobe")
	m._go(hd.check, "sound")
	var held := "--held" in OS.get_cmdline_user_args()
	var t := 0
	var probing := false
	while t < 520 and g.state == g.PLAYING:
		if not probing and g.flat_dist(m.global_position, hd.check) < 0.7:
			probing = true
			m._start_probe(hd)
			if held:
				await _turn(left.global_transform * Vector3(0.45, 1.1, 0) - out * 0.03, 6)
				h._physics_process(0.0)
				print("grab: ", h.prompt_text(), " ", h.press())
			else:
				Input.action_press("crouch")
		if probing and m._probe.is_empty():
			Input.action_release("crouch")
		await get_tree().physics_frame
		t += 1
		if t % 30 == 0:
			print("t=%d mimic %s dist %.2f probing=%s doors %.2f %.2f hidden=%s holding=%s state=%d" % [t, m.global_position, g.flat_dist(m.global_position, hd.check), not m._probe.is_empty(), left.angle, right.angle, p.hidden, p.holding, g.state])
	Input.action_release("crouch")
	print("end: state=%d (PLAYING=%d)" % [g.state, g.PLAYING])
	await _frames(40)
	get_tree().quit()
