class_name CrankWheel
extends Grabbable
## A crank you turn by hand (Ethan, 2026-12-08): hold the left mouse on the
## handle and circle the mouse the way it turns. It only goes one way (a
## ratchet), and every quarter turn the pawl clacks: loud, so the creature
## hears. Slow and steady is no quieter here; that's the cost. E does it in
## one go, faster and louder still.
##
## Used for the hall clock (the brass crank fitted in its keyhole) and the
## barn winch. `progress` (0..1) is fed to `on_turn`; `on_done` fires once.
## The node sits at the hub, local +z pointing out at you.

var radius := 0.09
var turns := 3.0
var angle := 0.0           # radians turned so far
var on_turn := Callable()  # (progress: float)
var on_done := Callable()
var on_grab := Callable()   # () the moment you take hold: your eyes are locked on it from here
var click_reach := 18.0    # how far the creature hears each clack
var clack_sfx := "latch"   # what each clack sounds like (HandSfx)
var clack_db := 2.0
var clack_pitch := 0.9
var quick_pace := 0.6      # seconds per turn when E cranks it round
var on_clack := Callable() # (n: int) each quarter turn
var done := false
var _arm: Node3D
var _hand_pos := Vector2.ZERO   # where your hand is on the circle (screen units)
var _clacks := 0
var _dir := 0.0           # which way you turn it: whichever you start with
var _lean := 0.0


static func make(parent: Node, hub: Vector3, out: Vector3, r: float, n_turns: float, label_: String, mat: Material) -> CrankWheel:
	var cw := CrankWheel.new()
	cw.radius = r
	cw.turns = n_turns
	cw.label = label_
	cw.verb = "Turn"
	parent.add_child(cw)
	cw.global_position = hub
	cw.look_at(hub - out, Vector3.UP if absf(out.y) < 0.9 else Vector3.FORWARD)   # local +z = out
	cw._build(mat)
	return cw


func _build(mat: Material) -> void:
	_arm = Node3D.new()
	add_child(_arm)
	Props.cyl(_arm, 0.018, 0.018, 0.05, Vector3(0, 0, 0.025), mat, 8).rotation.x = PI * 0.5   # the shaft
	Props.box(_arm, Vector3(radius + 0.02, 0.022, 0.014), Vector3(radius * 0.5, 0, 0.05), mat)  # the arm
	Props.cyl(_arm, 0.014, 0.014, 0.06, Vector3(radius, 0, 0.08), Props.mat("wood_dark"), 8).rotation.x = PI * 0.5  # the knob
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_GRAB
	body.collision_mask = 0
	add_child(body)
	tag(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	# the whole disc the handle sweeps: easy to catch in the dark
	bs.size = Vector3(radius * 2.0 + 0.08, radius * 2.0 + 0.08, 0.12)
	cs.shape = bs
	cs.position = Vector3(0, 0, 0.06)
	body.add_child(cs)


## Start part-way round (someone's already been at it), without the noise.
func preset(n_turns: float) -> void:
	angle = n_turns * TAU
	_dir = 1.0
	_clacks = int(angle / (PI * 0.5))
	_arm.rotation.z = angle
	if on_turn.is_valid():
		on_turn.call(progress())


func progress() -> float:
	return clampf(angle / (turns * TAU), 0.0, 1.0)


func save_state() -> Dictionary:
	return {"angle": angle, "dir": _dir}


func load_state(d: Dictionary) -> void:
	angle = float(d.get("angle", 0.0))
	_dir = float(d.get("dir", _dir))
	_arm.rotation.z = angle * (_dir if _dir != 0.0 else 1.0)


func prompt() -> String:
	return "" if done else "Hold and circle the mouse: turn " + label


func grab(_at: Vector3, _cam: Camera3D) -> void:
	held = true
	_hand_pos = Vector2(cos(_arm.rotation.z), sin(_arm.rotation.z))
	if on_grab.is_valid():
		on_grab.call()


## Hands gives the mouse as a move on the floor plane (right = camera
## right, mouse up = away). Turn it back into screen motion and push the
## handle round by the part of it that follows the circle.
func drag(move: Vector3, cam: Camera3D) -> void:
	if done:
		return
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := cam.global_transform.basis.x
	var sx := move.dot(right)
	var sy := move.dot(fwd)        # mouse up
	var screen_move := right * sx + Vector3.UP * sy
	# tangent of the handle's tip, in the world
	var a := _arm.rotation.z
	var tan_w := global_transform.basis * Vector3(-sin(a), cos(a), 0.0)
	var d := screen_move.dot(tan_w.normalized()) / maxf(radius, 0.05) * 0.35
	if _dir == 0.0:
		# the first firm push picks the way it turns; the ratchet sets to it
		_lean += d
		if absf(_lean) > 0.25:
			_dir = signf(_lean)
		return
	d *= _dir
	if d <= 0.0:
		return                     # the ratchet holds it
	_turn(minf(d, 0.35))


func quick(_cam: Camera3D) -> void:
	spin_out()


## E: crank it round to the end in a hurry.
func spin_out() -> void:
	if done:
		return
	var tw := create_tween()
	var left := turns * TAU - angle
	tw.tween_method(func(a: float): _turn(a - angle), angle, angle + left, maxf(left / TAU * quick_pace, 0.3))


func _turn(d: float) -> void:
	angle += d
	_arm.rotation.z = angle * (_dir if _dir != 0.0 else 1.0)
	var n := int(angle / (PI * 0.5))
	while _clacks < n:
		_clacks += 1
		HandSfx.play(self, clack_sfx, global_position, clack_db, clack_pitch + randf() * 0.2, 9.0 if clack_db > 3.0 else 5.0)
		make_noise(global_position, click_reach, "bang")
		if on_clack.is_valid():
			on_clack.call(_clacks)
	if on_turn.is_valid():
		on_turn.call(progress())
	if not done and angle >= turns * TAU:
		done = true
		if on_done.is_valid():
			on_done.call()


func hand_point() -> Vector3:
	# follow the visible handle (it turns by angle * _dir), not the raw angle
	var a := _arm.rotation.z
	return global_transform * Vector3(cos(a) * radius, sin(a) * radius, 0.08)
