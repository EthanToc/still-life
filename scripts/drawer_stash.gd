class_name DrawerStash
extends Grabbable
## A throwable resting in a drawer or on a shelf: a cup, a plate, a jar. It
## rides with the drawer; take hold of it and it becomes a real Carry in
## your hand (throw it: noise lure). Not a Carry from the start because a
## rigid body can't ride a sliding tray.

var info := {}          # label, size, mat, glass, shape
var world: Node3D
var _local_mid := Vector3.ZERO


static func make(drawer: PhysDrawer, world_: Node3D, at: Vector3, item: Dictionary) -> DrawerStash:
	var s := DrawerStash.new()
	s.info = item
	s.world = world_
	s.label = item.label
	s.verb = "Pick up"
	var size: Vector3 = item.size
	var mat := Props.mat(item.mat)
	if item.get("shape", "cyl") == "cyl":
		Props.cyl(s, size.x * 0.5, size.x * 0.5, size.y, Vector3(0, size.y * 0.5, 0), mat, 10)
	else:
		Props.box(s, size, Vector3(0, size.y * 0.5, 0), mat)
	var b := StaticBody3D.new()
	b.collision_layer = LAYER_GRAB
	b.collision_mask = 0
	s.add_child(b)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(maxf(size.x, 0.08), maxf(size.y, 0.06), maxf(size.z, 0.08)) + Vector3(0.04, 0.04, 0.04)
	cs.shape = bs
	cs.position = Vector3(0, size.y * 0.5, 0)
	b.add_child(cs)
	s.tag(b)
	s._local_mid = Vector3(0, size.y * 0.5, 0)
	drawer.hold(s, at)
	return s


func grab(_at: Vector3, cam: Camera3D) -> void:
	_take(cam)


func quick(cam: Camera3D) -> void:
	_take(cam)


func _take(cam: Camera3D) -> void:
	if is_queued_for_deletion():
		return
	var pos := to_global(_local_mid)
	SaveGame.taken.append(persist_key())
	HandSfx.play(world, "latch", pos, -20.0, 0.7, 2.0)
	var size: Vector3 = info.size
	var c := Carry.make(world, pos, info.label, size, Props.mat(info.mat), bool(info.get("glass", false)), info.get("shape", "cyl"))
	c.noise = noise
	var p: Node = cam
	while p != null and not p is Player:
		p = p.get_parent()
	if p != null and (p as Player).hands != null:
		var h = (p as Player).hands
		h.held = c
		c.grab(pos, cam)
		if not c.let_go.is_connected(h._on_let_go):
			c.let_go.connect(h._on_let_go)
	queue_free()
