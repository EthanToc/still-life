extends Node
## Dev only (night demo): you hold the living room door shut while it hunts
## down the hall toward you. It pushes, thumps against your hands, then
## smashes through. `godot -- --night --doordemo [--write-movie x.avi --fixed-fps 30]`

var g: Node


func _ready() -> void:
	g = get_parent()
	_run()


func _frames(n: int) -> void:
	for i in n:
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
	var p: Player = g.player
	p.enabled = true
	p.light_on = true
	p.drain = 0.0
	var door: PhysDoor = null
	for d in PhysDoor.doors:
		if d.global_position.distance_to(Vector3(-1.0, 0, -4.6)) < 0.2:
			door = d
	door.angle = 0.0
	door._apply()
	p.reset(Vector3(-2.15, 0.05, -3.0), 0.0)
	var eye := p.global_position + Vector3(0, 1.55, 0)
	var look := Vector3(-1.0, 1.1, -3.55) - eye
	p.yaw = atan2(-look.x, -look.z)
	p.pitch = atan2(look.y, Vector2(look.x, look.z).length())
	p.battery = 1.0
	await _frames(20)
	var barred := "--barred" in OS.get_cmdline_user_args()
	if barred:
		# a dresser dragged across it instead of your hands on it
		var bc := Barricade.make(g.get_node("House"), Vector3(-1.4, 0, -2.6), Vector3(-1.4, 0, -4.0), -PI * 0.5, door)
		bc.noise = g.make_sound
		bc.t = 1.0
		bc.global_position = bc.b
		p.reset(Vector3(-3.2, 0.05, -2.6), 0.0)
		var lk := Vector3(-1.2, 1.1, -4.0) - (p.global_position + Vector3(0, 1.55, 0))
		p.yaw = atan2(-lk.x, -lk.z)
		p.pitch = atan2(lk.y, Vector2(lk.x, lk.z).length())
	else:
		g.hands.sim = true
		g.hands._physics_process(0.0)
		print("focus: ", g.hands.prompt_text())
		g.hands.press()
	# it comes down the hall, hunting
	var m := Mimic.new()
	g.add_child(m)
	m.setup(g)
	m.place_at(0, "coat_rack")
	m._release_spot()
	m.global_position = Vector3(0.0, 0, 1.5)
	g.mimics.append(m)
	await _frames(2)
	m._start_hunt()
	m.hunt_t = 60.0
	m._go(Vector3(-3.5, 0, -4.0), "sound")
	var t := 0
	while t < (560 if barred else 330) and g.state == g.PLAYING:
		# you lean on it: push the door back shut
		if g.hands.held == door:
			var v := door.hand_point() - door.global_position
			v.y = 0.0
			var tangent := door.swing * Vector3(v.z, 0, -v.x)
			door.drag(-tangent.normalized() * 0.004, p.camera)
		await get_tree().physics_frame
		t += 1
		if t % 30 == 0:
			print("t=%d door angle %.2f held=%s mimic %s state %d" % [t, door.angle, door.held, m.global_position, m.state])
	await _frames(60)
	get_tree().quit()
