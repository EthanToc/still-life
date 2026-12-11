class_name PhysLid
extends Grabbable
## A hinged lid you lift by hand (chest freezer, trunk): hold it and pull the
## mouse toward you to raise it, push away to lower it. Let go early and it
## drops shut with a thud you can hear from the next room; raised past a
## point it stays up.
##
## The node sits at the middle of the hinge edge (the back, top edge of the
## box), local +z pointing out of the furniture toward the player.

const STAY := 0.7

var w_ := 1.0
var d_ := 0.5
var angle := 0.0
var max_open := 1.7
var v := 0.0
var leaf: AnimatableBody3D
var _push := 0.0
var _slam_cd := 0.0


static func make(parent: Node, hinge: Vector3, out: Vector3, w: float, d: float, thick: float, mat: Material, label_ := "the lid") -> PhysLid:
	var l := PhysLid.new()
	l.w_ = w
	l.d_ = d
	l.label = label_
	l.verb = "Lift"
	parent.add_child(l)
	l.global_position = hinge
	l.rotation.y = atan2(out.x, out.z)
	l._build(thick, mat)
	return l


func _build(thick: float, mat: Material) -> void:
	leaf = AnimatableBody3D.new()
	leaf.sync_to_physics = false
	leaf.collision_layer = LAYER_GRAB
	leaf.collision_mask = 0
	add_child(leaf)
	tag(leaf)
	Props.box(leaf, Vector3(w_, thick, d_), Vector3(0, thick * 0.5, d_ * 0.5), mat)
	Props.box(leaf, Vector3(0.1, 0.03, 0.03), Vector3(0, thick + 0.01, d_ - 0.05), Props.mat("brass"))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w_, thick + 0.06, d_)
	cs.shape = bs
	cs.position = Vector3(0, thick * 0.5, d_ * 0.5)
	leaf.add_child(cs)
	# nothing walks across the top of the box while the lid is up
	Props.collider(self, Vector3(w_, 0.02, d_), Vector3(0, -0.02, d_ * 0.5), 64)


func save_state() -> Dictionary:
	return {"angle": angle}


func load_state(d: Dictionary) -> void:
	angle = float(d.get("angle", angle))
	v = 0.0
	leaf.rotation.x = -angle


func prompt() -> String:
	if held:
		return ""
	return ("Hold and drag to open " if angle < 0.3 else "Hold and drag to close ") + label


func hand_point() -> Vector3:
	return leaf.to_global(Vector3(0, 0, d_))


func grab(_at: Vector3, _cam: Camera3D) -> void:
	held = true


func release() -> void:
	held = false
	_push = 0.0


func drag(move: Vector3, _cam: Camera3D) -> void:
	_push += move.dot(global_transform.basis.z.normalized())


func quick(_cam: Camera3D) -> void:
	# a tap lifts it all the way, or lets it fall: the rough, loud way
	if angle < 0.3:
		v = 3.0
	else:
		v = -3.0


func _physics_process(delta: float) -> void:
	_slam_cd = maxf(_slam_cd - delta, 0.0)
	if held:
		var want := clampf(_push / maxf(delta, 0.001), -3.0, 3.0) * 1.6
		_push = 0.0
		v = lerpf(v, want, minf(delta * 20.0, 1.0))
	elif angle < STAY and angle > 0.0:
		v -= 9.0 * delta          # drops
	elif angle >= STAY:
		v *= exp(-4.0 * delta)
	else:
		v = maxf(v, 0.0) * exp(-4.0 * delta)
	if absf(v) < 0.003 and not held:
		return
	var next := angle + v * delta
	if next <= 0.0:
		next = 0.0
		if v < -0.8 and _slam_cd <= 0.0:
			_slam_cd = 0.4
			HandSfx.play(self, "thud", leaf.global_position, -8.0 + minf(-v, 4.0) * 2.0, randf_range(0.8, 1.0), 4.0)
			make_noise(leaf.global_position, 4.0 + minf(-v, 4.0) * 3.0, "lid")
		v = 0.0
	elif next >= max_open:
		next = max_open
		if v > 1.0 and _slam_cd <= 0.0:
			_slam_cd = 0.4
			HandSfx.play(self, "bump", leaf.global_position, -10.0, 0.8, 3.0)
			make_noise(leaf.global_position, 3.0, "lid")
		v = 0.0
	angle = next
	leaf.rotation.x = -angle
