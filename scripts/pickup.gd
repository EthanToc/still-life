class_name Pickup
extends Grabbable
## A small thing you take by hand: reach in and click it (or E). It goes in
## your pocket and is gone from the world. Usually sits in a drawer, a
## cupboard or on a shelf, so you have to open something to get at it.

var on_take := Callable()
var _body: StaticBody3D


## Set aside until the startle (Ch1Calm): out of sight, out of reach.
func set_gated(on: bool) -> void:
	visible = not on
	for b in find_children("*", "StaticBody3D", true, false):
		b.collision_layer = 0 if on else LAYER_GRAB


static func make(parent: Node, label_: String, size: Vector3, mat: Material, on_take_: Callable, shape := "box") -> Pickup:
	var p := Pickup.new()
	p.label = label_
	p.verb = "Take"
	p.on_take = on_take_
	if parent != null:
		parent.add_child(p)
	var cs_size := size
	match shape:
		"cyl":
			Props.cyl(p, size.x * 0.5, size.x * 0.5, size.y, Vector3(0, size.y * 0.5, 0), mat, 8)
			cs_size = Vector3(size.x, size.y, size.x)
		"cyl_flat":
			Props.cyl(p, size.x * 0.5, size.x * 0.5, size.y, Vector3(0, size.x * 0.5, 0), mat, 8).rotation.z = PI * 0.5
			cs_size = Vector3(size.y, size.x, size.x)
		_:
			Props.box(p, size, Vector3(0, size.y * 0.5, 0), mat)
	var b := StaticBody3D.new()
	b.collision_layer = LAYER_GRAB
	b.collision_mask = 0
	p.add_child(b)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	# a little more than the thing itself: small things are fiddly in the dark
	bs.size = cs_size + Vector3(0.05, 0.05, 0.05)
	cs.shape = bs
	cs.position = Vector3(0, cs_size.y * 0.5, 0)
	b.add_child(cs)
	p.tag(b)
	# a key item catches your torch
	Glint.attach(p, Vector3(0, cs_size.y + 0.015, 0))
	return p


func grab(_at: Vector3, _cam: Camera3D) -> void:
	_take()


func quick(_cam: Camera3D) -> void:
	_take()


func _take() -> void:
	if is_queued_for_deletion():
		return
	HandSfx.play(get_parent(), "latch", global_position, -18.0, 0.6, 2.0)
	SaveGame.taken.append(persist_key())
	if on_take.is_valid():
		on_take.call()
	queue_free()
