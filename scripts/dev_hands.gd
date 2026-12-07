extends Node
## Dev only: a scripted run through the hand interactions on the farm, for
## a video. Easing the front door open a crack and peeking, pushing it wide,
## sliding the kitchen drawer out and taking the crank, rummaging a coat,
## throwing a jar, slamming a door.
## `godot -- --hands [--part=door|drawer|coat|jar|slam] --write-movie x.avi --fixed-fps 30`

var c: Node
var p: Player
var h: Hands
var part := ""


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = a.substr(7)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _at(pos: Vector3, look: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	var eye := pos + Vector3(0, 1.55, 0)
	var d := look - eye
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	await _frames(2)
	p._snap_flashlight()


## Turn the head smoothly to look at `look` over `n` frames.
func _turn(look: Vector3, n: int) -> void:
	var eye := p.camera.global_position
	var d := look - eye
	var y1 := atan2(-d.x, -d.z)
	var p1 := atan2(d.y, Vector2(d.x, d.z).length())
	var y0 := p.yaw
	var p0 := p.pitch
	for i in n:
		var k := smoothstep(0.0, 1.0, float(i + 1) / n)
		p.yaw = lerp_angle(y0, y1, k)
		p.pitch = lerpf(p0, p1, k)
		await get_tree().physics_frame


## Walk toward `to` (flat) over `n` frames.
## Walk toward `to` (flat) for `n` frames, colliding like the real walker:
## a door that isn't open far enough stops you.
func _walk(to: Vector3, n: int) -> void:
	for i in n:
		var d := to - p.global_position
		d.y = 0.0
		var v := d.normalized() * minf(Player.WALK, d.length() * 30.0) if d.length() > 0.02 else Vector3.ZERO
		p.velocity = Vector3(v.x, p.velocity.y, v.z)
		p.move_and_slide()
		p._lean_on_doors(v)
		p.bob_t += 0.12
		await get_tree().physics_frame


func _drag(rel: Vector2, n: int) -> void:
	for i in n:
		h.drag_mouse(rel)
		await get_tree().physics_frame


func _run() -> void:
	await get_tree().create_timer(7.5).timeout
	p = c.player
	h = c.hands
	h.sim = true
	h._hinted = {"door": 1, "drawer": 1, "pocket": 1, "carry": 1}
	c.ui.title_card("", "", 0.01)
	p.enabled = true
	p.light_on = true
	p.drain = 0.0
	p.battery = 1.0
	c.t = 140.0
	c.flags.gate_closed = true
	if part == "" or part == "door":
		await _door()
	if part == "push":
		await _push()
	if part == "bar":
		await _bar()
	if part == "e":
		await _e()
	if part == "" or part == "drawer":
		await _drawer()
	if part == "" or part == "coat":
		await _coat()
	if part == "" or part == "jar":
		await _jar()
	if part == "" or part == "slam":
		await _slam()
	get_tree().quit()


func _door() -> void:
	# on the porch, the front door shut
	await _at(Vector3(0.15, 0.05, 1.8), Vector3(0.35, 1.1, 0.0))
	await _frames(20)
	await _walk(Vector3(0.2, 0, 0.7), 20)
	h._physics_process(0.0)
	h.press()
	# ease it: a crack, and hold there
	await _drag(Vector2(0, -2.2), 40)
	await _drag(Vector2.ZERO, 10)
	h.release()
	await _turn(Vector3(-0.2, 1.4, -3.0), 25)
	await _frames(30)
	await _turn(Vector3(0.35, 1.0, -0.2), 15)
	h._physics_process(0.0)
	h.press()
	# push it the rest of the way, wide enough to walk through
	await _drag(Vector2(0, -7.0), 55)
	h.release()
	await _frames(20)
	var front: PhysDoor = null
	for d in PhysDoor.doors:
		if d.global_position.distance_to(Vector3(-0.55, 0, 0)) < 0.3:
			front = d
	print("front door open %.2f rad" % (front.angle if front != null else -1.0))
	await _walk(Vector3(0.3, 0, -1.8), 70)
	print("walked to ", p.global_position)
	await _frames(10)


## No hands: walk into the shut front door and lean it open with your body.
func _push() -> void:
	await _at(Vector3(0.25, 0.05, 1.8), Vector3(0.25, 1.4, -2.0))
	await _frames(20)
	await _walk(Vector3(0.25, 0, -1.8), 110)
	print("pushed through to ", p.global_position)
	await _frames(20)


## Shut the living room door, drag the dresser across it, then try the door
## from the hall: it opens a finger's width and hits the furniture.
func _bar() -> void:
	var bc: Barricade = null
	for g in Grabbable.all:
		if g is Barricade and g.label == "the dresser":
			bc = g
	bc.door.angle = 0.0
	bc.door._apply()
	await _at(Vector3(2.6, 0.05, -1.7), bc.global_position + Vector3(0, 0.7, 0))
	await _frames(20)
	h._physics_process(0.0)
	print("bar focus ", h.prompt_text())
	h.press()
	# push it along its track toward the doorway
	var axis := (bc.b - bc.a).normalized()
	for i in 220:
		bc.drag(axis * 0.02, p.camera)
		await get_tree().physics_frame
	h.release()
	print("dresser across: ", bc.across(), " t=%.2f" % bc.t)
	await _frames(20)
	# round to the hall and lean on the door
	await _at(Vector3(0.0, 0.05, -2.5), Vector3(1.2, 1.2, -2.5))
	await _frames(10)
	await _walk(Vector3(1.6, 0, -2.5), 40)
	print("door angle after leaning on it: %.2f, you at %s" % [bc.door.angle, p.global_position])
	await _frames(20)


## E on things: the quick, noisy way.
func _e() -> void:
	var heard := []
	p.made_sound.connect(func(pos, reach, kind): heard.append("%s %.1f" % [kind, reach]))
	await _at(Vector3(0.2, 0.05, 1.0), Vector3(0.35, 1.1, 0.0))
	await _frames(10)
	h._physics_process(0.0)
	print("E on: ", h.prompt_text())
	h.quick()
	await _frames(90)
	var front: PhysDoor = h.focus if h.focus is PhysDoor else null
	for d in PhysDoor.doors:
		if d.global_position.distance_to(Vector3(-0.55, 0, 0)) < 0.3:
			front = d
	print("front door after E: %.2f rad; heard %s" % [front.angle, heard])
	heard.clear()
	await _at(Vector3(-3.4, 0.05, -10.62), Vector3(-3.4, 0.8, -11.28))
	await _frames(10)
	h._physics_process(0.0)
	print("E on: ", h.prompt_text())
	h.quick()
	await _frames(60)
	h._physics_process(0.0)
	print("after E: %s; heard %s" % [h.prompt_text(), heard])


func _drawer() -> void:
	await _at(Vector3(-3.4, 0.05, -10.62), Vector3(-3.4, 0.8, -11.28))
	await _frames(20)
	h._physics_process(0.0)
	h.press()
	await _drag(Vector2(0, 3.0), 40)
	h.release()
	await _take_near("the brass crank")
	await _frames(25)
	await _take_near("a battery")
	await _frames(40)


func _take_near(label: String) -> void:
	var best: Pickup = null
	for g in Grabbable.all:
		if g is Pickup and g.label == label and g.global_position.distance_to(p.global_position) < 2.0:
			best = g
	if best == null:
		print("no pickup ", label)
		return
	var at := best.global_position + Vector3(0, 0.02, 0)
	await _turn(at, 15)
	# looking down you bend at the waist, so your eyes move: aim again
	for k in 24:
		await _frames(3)
		var cam0 := p.camera
		var d := (at - cam0.global_position).normalized()
		var f := -cam0.global_transform.basis.z
		# face it from where you stand (bending moves your eyes forward)
		p.yaw = atan2(-(at.x - p.global_position.x), -(at.z - p.global_position.z))
		p.pitch = clampf(p.pitch + asin(clampf(d.y, -1, 1)) - asin(clampf(f.y, -1, 1)), -1.35, 1.35)
	# fine-tune like a hand would: nudge the look until it's on the thing
	var p0 := p.pitch
	for dp in [0.0, -0.04, -0.08, -0.12, -0.16, -0.2, 0.04, 0.08, 0.12]:
		p.pitch = p0 + dp
		await _frames(2)
		h._physics_process(0.0)
		if h.focus is Pickup:
			break
	print("take focus ", h.prompt_text())
	h.press()
	h.release()


func _coat() -> void:
	await _at(Vector3(0.55, 0.05, -1.25), Vector3(0.75, 1.05, -0.52))
	await _frames(15)
	h._physics_process(0.0)
	print("coat focus ", h.prompt_text())
	h.press()
	for i in 80:
		h.drag_mouse(Vector2(sin(i * 0.7) * 9.0, cos(i * 0.9) * 7.0))
		await get_tree().physics_frame
	h.release()
	await _frames(50)


func _jar() -> void:
	await _at(Vector3(-2.6, 0.05, -10.9), Vector3(-2.6, 0.98, -11.62))
	await _frames(15)
	h._physics_process(0.0)
	h.press()
	await _frames(10)
	await _turn(Vector3(-4.0, 1.5, -7.0), 25)
	await _frames(10)
	var jar = h.held
	h.throw()
	await _frames(60)
	if jar is Carry:
		print("jar landed at ", jar.body.global_position)


func _slam() -> void:
	# a hall door: grab it and fling it shut
	var best: PhysDoor = null
	var bd := INF
	for d in PhysDoor.doors:
		if d.small or d.angle < 0.8:
			continue
		var dd: float = d.global_position.distance_to(Vector3(-1.2, 0, -3.0))
		if dd < bd:
			bd = dd
			best = d
	if best == null:
		return
	var tip := best.tip() + Vector3(0, 1.0, 0)
	var n := (tip - best.global_position)
	n.y = 0
	var side := Vector3(n.z, 0, -n.x).normalized() * best.swing
	var stand := tip - n.normalized() * 0.35 + side * 0.85
	await _at(Vector3(stand.x, 0.05, stand.z), tip)
	await _frames(15)
	best.grab(best.tip() + Vector3(0, 1.0, 0) - n.normalized() * 0.1, p.camera)
	await _frames(2)
	# fling it closed: a hard sweep of the hand toward the frame
	for i in 6:
		var v := best.hand_point() - best.global_position
		v.y = 0.0
		var tangent := best.swing * Vector3(v.z, 0, -v.x)
		best.drag(-tangent.normalized() * 0.09, p.camera)
		await get_tree().physics_frame
	best.release()
	print("slam w=", best.w, " angle=", best.angle)
	await _frames(70)
	print("after angle=", best.angle)
