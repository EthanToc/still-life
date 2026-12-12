class_name PhysDrawer
extends Grabbable
## A drawer you pull out by hand. Drag the mouse toward you to slide it out,
## away to push it in. Slow is quiet; yanked, the runners rasp and it bangs
## at the end. Whatever is inside (`tray`) rides out with it.
##
## The node sits at the middle of the drawer front when shut, local +z
## pointing out of the furniture.

var w_ := 0.5
var h_ := 0.14
var depth := 0.45
var travel := 0.38
var x := 0.0          # how far out
var v := 0.0          # m/s
var tray: AnimatableBody3D
var _push := 0.0
var _slide: AudioStreamPlayer3D
var _noise_t := 0.0
var _auto := -1.0     # E: sliding itself to this x (-1 = no)


func save_state() -> Dictionary:
	return {"x": x}


func load_state(d: Dictionary) -> void:
	x = float(d.get("x", x))
	v = 0.0


static func make(parent: Node, front: Vector3, out: Vector3, w: float, h: float, d: float, mat: Material, label_ := "the drawer") -> PhysDrawer:
	var dr := PhysDrawer.new()
	dr.w_ = w
	dr.h_ = h
	dr.depth = d
	dr.travel = d * 0.82
	dr.label = label_
	parent.add_child(dr)
	dr.global_position = front
	dr.rotation.y = atan2(out.x, out.z)
	dr._build(mat)
	return dr


func _build(mat: Material) -> void:
	verb = "Open"
	tray = AnimatableBody3D.new()
	tray.sync_to_physics = false
	tray.collision_layer = LAYER_GRAB
	tray.collision_mask = 0
	add_child(tray)
	tag(tray)
	var th := 0.018
	var inside := Props.mat("wood_dark")
	# the opening: a dark panel that stays put, just proud of the furniture's own
	# face, so the model's painted-on drawer front and handle behind don't show
	# through when the real drawer slides out (Ethan 2026-12-12: it looked like
	# pulling a drawer out of a drawer)
	Props.box(self, Vector3(w_ + 0.03, h_ + 0.03, 0.008), Vector3(0, 0, -0.002), Props.mat("black"))
	# front, proud of the carcass by a hair; the box behind it
	Props.box(tray, Vector3(w_, h_, th), Vector3(0, 0, -th * 0.5 + 0.012), mat)
	Props.box(tray, Vector3(w_ - 0.04, th, depth), Vector3(0, -h_ * 0.5 + 0.02, -depth * 0.5), inside)
	for sx in [-1.0, 1.0]:
		Props.box(tray, Vector3(th, h_ - 0.03, depth), Vector3(sx * (w_ * 0.5 - 0.02 - th * 0.5), -0.01, -depth * 0.5), inside)
	Props.box(tray, Vector3(w_ - 0.04, h_ - 0.03, th), Vector3(0, -0.01, -depth + th * 0.5), inside)
	Props.sphere(tray, 0.018, Vector3(0, 0.01, 0.03), Props.mat("brass"))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	# a little bigger than the front: easy to catch the handle in the dark
	bs.size = Vector3(w_ + 0.04, h_ + 0.02, 0.06)
	cs.shape = bs
	cs.position = Vector3(0, -0.01, 0.015)
	tray.add_child(cs)
	# the bottom, so the hand finds the drawer when you look into it
	var cs2 := CollisionShape3D.new()
	var b2 := BoxShape3D.new()
	b2.size = Vector3(w_, 0.02, depth)
	cs2.shape = b2
	cs2.position = Vector3(0, -h_ * 0.5 + 0.02, -depth * 0.5)
	tray.add_child(cs2)
	_slide = HandSfx.loop(self, "slide_loop", 2.5)


## Put something in the drawer (it rides with it). `at` is local to the
## drawer: x across, z back from the front (negative), y from the bottom.
func hold(n: Node3D, at: Vector3) -> void:
	tray.add_child(n)
	n.position = Vector3(at.x, -h_ * 0.5 + 0.03 + at.y, at.z)


func prompt() -> String:
	if held:
		return ""
	return ("Hold and drag to open " if x < travel * 0.4 else "Hold and drag to close ") + label


func hand_point() -> Vector3:
	return tray.global_position


func grab(_at: Vector3, _cam: Camera3D) -> void:
	held = true
	_auto = -1.0


func release() -> void:
	held = false
	_push = 0.0


func drag(move: Vector3, _cam: Camera3D) -> void:
	var out := global_transform.basis.z.normalized()
	_push += move.dot(out)


## Ethan (2026-12-10): E or a tap does NOT slam a drawer open or shut (a
## missed item in an open drawer shut it). Drawers only move by hand-drag.
func quick(_cam: Camera3D) -> void:
	pass


func _physics_process(delta: float) -> void:
	if held:
		var want := clampf(_push / maxf(delta, 0.001), -2.5, 2.5)
		_push = 0.0
		v = lerpf(v, want, minf(delta * 25.0, 1.0))
	elif _auto >= 0.0:
		v = signf(_auto - x) * 0.9
		if absf(_auto - x) < 0.01:
			_auto = -1.0
	else:
		v *= exp(-5.0 * delta)
	if absf(v) < 0.005:
		v = 0.0
		HandSfx.set_level(_slide, 0.0)
		return
	var next := x + v * delta
	var speed := absf(v)
	if next <= 0.0 or next >= travel:
		next = clampf(next, 0.0, travel)
		if speed > 0.5:
			HandSfx.play(self, "bump", tray.global_position, -10.0 + speed * 5.0, randf_range(0.9, 1.2), 3.0)
			make_noise(tray.global_position, 1.0 + speed * 3.5, "drawer")
		v = 0.0
	x = next
	tray.position.z = x
	var level := clampf((speed - 0.08) / 0.9, 0.0, 1.0)
	HandSfx.set_level(_slide, level, -8.0)
	_noise_t -= delta
	if level > 0.3 and _noise_t <= 0.0:
		_noise_t = 0.4
		make_noise(tray.global_position, 1.0 + level * 3.0, "drawer")
