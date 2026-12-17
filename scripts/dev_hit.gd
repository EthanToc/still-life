extends Node
## Dev: throw a tin at the creature while it's disguised, and at the lit lamp
## (`-- --hunt --hitcheck`). Logs HIT lines: it should drop the act and chase.

func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _throw_at(c: Node, target: Vector3) -> Carry:
	var p: Player = c.player
	var eye := p.camera.global_position
	var d := target - eye
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await _wait(3)
	var tin := Carry.make(c.world, p.camera.global_position - p.camera.global_basis.z * 0.6, "a tin", Vector3(0.08, 0.12, 0.08), Props.mat("metal"))
	await _wait(2)
	tin.grab(tin.body.global_position, p.camera)
	await _wait(2)
	tin.throw(p.camera)
	return tin


func _run() -> void:
	var c := get_parent()
	await _wait(420)
	var h: FarmHunt = c.hunt
	while h.mimics.is_empty():
		await _wait(10)
	var m: Mimic = h.mimics[0]
	var p: Player = c.player
	h.god = true
	# 1: disguised as a lamp in the living room, you by the hall door
	var spot := -1
	for i in h.spots.size():
		if "lamp" in h.spots[i].kinds and h.spots[i].room == "living":
			spot = i
			break
	m.place_at(spot, "lamp")
	m.state = Mimic.State.HIDING
	m.tick = 999.0
	p.global_position = m.global_position + Vector3(-3.0, 0.05, -0.5)
	p.velocity = Vector3.ZERO
	await _wait(20)
	print("HIT before: ", Mimic.State.keys()[m.state], " as ", m.kind)
	await _throw_at(c, m.global_position + Vector3(0, 1.1, 0))
	await _wait(60)
	print("HIT disguised -> ", Mimic.State.keys()[m.state])
	# 2: the lit lamp after the power cut
	m.place_at(h.spots.size() - 1)
	m.state = Mimic.State.HIDING
	var light := Ch1Light.new()
	c.add_child(light)
	light.setup(c, false)
	p.global_position = Ch1Light.LAMP_AT + Vector3(-4.0, 0.05, 2.5)
	p.velocity = Vector3.ZERO
	await _wait(20)
	print("HIT light before: ", light.state)
	await _throw_at(c, Ch1Light.LAMP_AT + Vector3(0, 1.2, 0))
	for i in 120:
		await _wait(1)
		if not is_instance_valid(light) or light.state == "done":
			break
	await _wait(5)
	print("HIT lit lamp -> handed over; creature ", Mimic.State.keys()[m.state])
	get_tree().quit()


func _ready() -> void:
	_run()
