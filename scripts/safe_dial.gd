class_name SafeDial
extends Grabbable
## A combination dial you turn by hand (Ethan, 2026-12-10): hold the left
## mouse on it and circle the mouse. Ten numbers round the dial; let go and
## the number under the pointer is set. Four numbers in a row open it, a
## wrong four clunk and start over. Quiet clicks, but not silent.

var radius := 0.05
var code: Array = [4, 7, 1, 9]
var on_open := Callable()
var on_grab := Callable()
var open := false
var angle := 0.0
var entered: Array = []
var _arm: Node3D
var _txt: Label3D
var _lean := 0.0
var _moved := false
var _num_shown := 0


static func make(parent: Node, hub: Vector3, out: Vector3, r: float, code_: Array, mat: Material) -> SafeDial:
	var d := SafeDial.new()
	d.radius = r
	d.code = code_
	d.label = "the dial"
	d.verb = "Turn"
	parent.add_child(d)
	d.global_position = hub
	d.look_at(hub - out, Vector3.UP if absf(out.y) < 0.9 else Vector3.FORWARD)   # local +z = out
	d._build(mat)
	return d


func _build(mat: Material) -> void:
	_arm = Node3D.new()
	add_child(_arm)
	Props.cyl(_arm, radius, radius, 0.025, Vector3(0, 0, 0.0125), mat, 16).rotation.x = PI * 0.5
	Props.box(_arm, Vector3(radius * 0.9, 0.012, 0.012), Vector3(radius * 0.45, 0, 0.03), Props.mat("white"))
	_txt = Label3D.new()
	_txt.pixel_size = 0.0011
	_txt.font_size = 40
	_txt.modulate = Color(0.78, 0.74, 0.62)
	_txt.no_depth_test = false
	_txt.position = Vector3(0, radius + 0.035, 0.02)
	_txt.visible = false
	add_child(_txt)
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_GRAB
	body.collision_mask = 0
	add_child(body)
	tag(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(radius * 2.0 + 0.3, radius * 2.0 + 0.3, 0.1)   # generous: the whole front of the lockbox, so the dresser under it never wins
	cs.shape = bs
	cs.position = Vector3(0, 0, 0.05)
	body.add_child(cs)


func number() -> int:
	return posmod(int(floor(angle / (TAU / 10.0) + 0.5)), 10)


func prompt() -> String:
	return "" if open else "Hold and circle the mouse: turn the dial"


func grab(_at: Vector3, _cam: Camera3D) -> void:
	held = true
	if entered.is_empty() and on_grab.is_valid():
		on_grab.call()
	_refresh()


func release() -> void:
	held = false
	if _moved and not open:
		enter(number())
	_moved = false
	_txt.visible = false


func quick(_cam: Camera3D) -> void:
	if not open:
		feel("It has to be turned by hand.")


func drag(move: Vector3, cam: Camera3D) -> void:
	if open:
		return
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := cam.global_transform.basis.x
	var screen_move := right * move.dot(right) + Vector3.UP * move.dot(fwd)
	var a := _arm.rotation.z
	var tan_w := global_transform.basis * Vector3(-sin(a), cos(a), 0.0)
	var d := screen_move.dot(tan_w.normalized()) / maxf(radius, 0.03) * 0.25
	if absf(d) < 0.0005:
		return
	_turn(clampf(d, -0.3, 0.3))


func _turn(d: float) -> void:
	var before := number()
	angle += d
	_arm.rotation.z = angle
	_moved = true
	if number() != before:
		HandSfx.play(self, "latch", global_position, -6.0, 1.3 + randf() * 0.2, 3.0)
		make_noise(global_position, 5.0, "tick")
	_refresh()


func _refresh() -> void:
	var parts: Array = []
	for e in entered:
		parts.append(str(e))
	parts.append("[%d]" % number())
	_txt.text = " ".join(parts)
	_txt.visible = held and not open


## Set a number (letting go of the dial does this; tests call it directly).
func enter(n: int) -> void:
	if open:
		return
	entered.append(n)
	HandSfx.play(self, "latch", global_position, 0.0, 0.8, 6.0)
	make_noise(global_position, 8.0, "tick")
	if entered.size() < code.size():
		_refresh()
		return
	if entered == code:
		open = true
		_txt.visible = false
		if on_open.is_valid():
			on_open.call()
	else:
		entered.clear()
		HandSfx.play(self, "latch", global_position, 3.0, 0.6, 6.0)
		make_noise(global_position, 12.0, "bang")
		feel("Nothing. The dial spins back.", 1.0)
		_refresh()


func hand_point() -> Vector3:
	return global_transform * Vector3(cos(angle) * radius, sin(angle) * radius, 0.03)
