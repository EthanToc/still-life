class_name Carry
extends Grabbable
## Something you can pick up and carry: hold the left button and it hangs
## in front of you, following your eyes; let go and it drops; right click
## while holding it to throw it. Where it lands it makes a noise, and the
## creature goes to sounds: a thrown jar is a lure.

var body: RigidBody3D
var glass := false
## (Ethan, 2026-12-08) Glass smashes when it's thrown into something, or
## falls far (off a high shelf); then it's gone, and whatever was in it lies
## in the glass. A tin with something in it pops its lid instead.
## `contents` () -> Node3D (a Pickup) or null when there's nothing (left).
var contents := Callable()
var gone := false
var spilled := false
var _thrown := false
var _knock_cd := 0.0
## Things up out of reach that a throw knocks down (FarmPuzzles._knock_downs).
static var knockables: Array = []
var _fell := false     # knocked off something high: the landing breaks it
var knock_r := 0.0     # > 0: a thrown thing passing this close knocks it off
var _last_v := Vector3.ZERO
var _land_cd := 0.0
var _cam: Camera3D
var half := Vector3(0.05, 0.05, 0.05)   # half the size of it (FPArms cups the hand under it)


static func make(parent: Node3D, pos: Vector3, label_: String, size: Vector3, mat: Material, glass_ := false, shape := "cyl") -> Carry:
	var c := Carry.new()
	c.label = label_
	c.verb = "Pick up"
	c.glass = glass_
	c.looks_while_held = true
	parent.add_child(c)
	var b := RigidBody3D.new()
	b.collision_layer = LAYER_GRAB
	b.collision_mask = 1 | LAYER_GRAB | Props.LAYER_MIMIC   # the creature, disguised or not, can be hit
	b.mass = 0.6
	b.contact_monitor = true
	b.max_contacts_reported = 2
	b.continuous_cd = true
	b.can_sleep = true
	c.add_child(b)
	b.global_position = pos
	c.home = pos
	var cs := CollisionShape3D.new()
	if shape == "cyl":
		var cy := CylinderShape3D.new()
		cy.radius = size.x * 0.5
		cy.height = size.y
		cs.shape = cy
		Props.cyl(b, size.x * 0.5, size.x * 0.5, size.y, Vector3.ZERO, mat, 10)
	else:
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		Props.box(b, size, Vector3.ZERO, mat)
	b.add_child(cs)
	c.body = b
	c.half = size * 0.5
	c.tag(b)
	b.body_entered.connect(c._on_hit)
	b.sleeping = true
	Glint.glow(c)
	return c


## Carried things move, so their key is where they started (set in make()).
var home := Vector3.ZERO


func persist_key() -> String:
	var p := home.snapped(Vector3.ONE * 0.05)
	return "%s@%.2f,%.2f,%.2f" % [label, p.x, p.y, p.z]


func _note_key() -> void:
	pass


func save_state() -> Dictionary:
	return {"pos": body.global_position, "rot": body.global_rotation, "gone": gone, "spilled": spilled}


func load_state(d: Dictionary) -> void:
	var xf := Transform3D(Basis.from_euler(d.get("rot", body.global_rotation)), d.get("pos", body.global_position))
	_place(xf)
	# a body made this same frame (a reload) ignores the node's new position
	# and goes back to where it was built: put it again after the first physics step
	get_tree().physics_frame.connect(func(): _place(xf), CONNECT_ONE_SHOT)
	if bool(d.get("gone", false)):
		_smash(false)
	elif bool(d.get("spilled", false)) and not spilled:
		_spill(false)


func _place(xf: Transform3D) -> void:
	if not is_instance_valid(body) or held:
		return
	body.global_transform = xf
	PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.sleeping = true


## Where it rides in your camera's space: in reach of the left hand, which
## is cupped under it (FpArms "carry"), clear of the torch in the right.
func hold_local() -> Vector3:
	return Vector3(-0.1 - clampf(half.x - 0.06, 0.0, 0.2), -0.24 + half.y + FPArms.PALM_GAP, -0.46 - maxf(half.z - 0.08, 0.0))


func hand_point() -> Vector3:
	return body.global_position


func grab(_at: Vector3, cam: Camera3D) -> void:
	held = true
	_thrown = false
	_fell = false
	_cam = cam
	body.sleeping = false
	body.gravity_scale = 0.0
	body.angular_damp = 6.0


func release() -> void:
	if not held:
		return
	held = false
	body.gravity_scale = 1.0
	body.angular_damp = 0.0
	body.linear_velocity *= 0.5


## Thrown from your hand, hard.
func throw(cam: Camera3D) -> void:
	release()
	body.linear_velocity = -cam.global_transform.basis.z * 7.5 + Vector3.UP * 1.2
	body.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	_thrown = true
	make_noise(cam.global_position, 1.5, "throw")


func quick(cam: Camera3D) -> void:
	pass


func _physics_process(delta: float) -> void:
	_land_cd = maxf(_land_cd - delta, 0.0)
	_knock_cd = maxf(_knock_cd - delta, 0.0)
	if held and _cam != null:
		body.linear_velocity = (_cam.to_global(hold_local()) - body.global_position) * 14.0
		# it sits upright and square to you, on the palm, not tumbling
		var yaw := _cam.global_rotation.y
		var q := (Basis.from_euler(Vector3(0, yaw, 0)) * body.global_basis.inverse()).get_rotation_quaternion()
		var ang := q.get_angle()
		if ang > PI:
			ang -= TAU
		body.angular_velocity = q.get_axis() * ang * 10.0 if ang > 0.001 else Vector3.ZERO
	_last_v = body.linear_velocity
	# a throw passing close by a knockable thing knocks it off: contacts
	# alone miss small fast things
	if _thrown and not held and not gone and _last_v.length() > 2.5:
		for k in knockables:
			if k != self and is_instance_valid(k) and not k.gone and not k.held \
					and k.body.global_position.distance_to(body.global_position) < k.knock_r:
				k.knocked(_last_v)


func _on_hit(other: Node) -> void:
	var speed := _last_v.length()
	# things that react to being hit (a window, a bird's nest)
	if not held and other != null and other.has_meta("hit"):
		var h = other.get_meta("hit")
		if is_instance_valid(h):
			h.hit_by(self, speed)
	if gone:
		return
	# a thrown thing hitting something else loose (a jar on a high shelf, a
	# tin on a ledge): it's knocked off, toward you, and falls
	if other != null and other.has_meta("grab"):
		var k = other.get_meta("grab")
		if k is Carry and k != self and is_instance_valid(k) and not k.gone:
			if _thrown and not held and speed > 2.5 and not k.held:
				k.knocked(_last_v)
			elif k._thrown and not k.held and not held and k._last_v.length() > 2.5 and _last_v.length() < 1.0:
				knocked(k._last_v)   # (whichever of the two hears the contact first)
	# glass: thrown into something, or dropped from high up (not just let go of)
	if glass and not held and ((_thrown and speed > 3.5) or (_fell and speed > 2.5) or speed > 6.0):
		_smash(true)
		return
	if not held and not spilled and not glass and contents.is_valid() and (speed > 3.0 or (_fell and speed > 2.0)):
		_spill(true)
	if speed > 0.9 and speed < 2.0:
		_thrown = false
	if held or _land_cd > 0.0 or speed < 0.9:
		return
	_land_cd = 0.25
	var db := -16.0 + minf(speed, 8.0) * 2.6
	HandSfx.play(self, "clink" if glass else "thud", body.global_position, db, randf_range(0.85, 1.2), 4.0)
	make_noise(body.global_position, 1.5 + speed * 1.3, "thud")


## Hit by something thrown: off it goes, back the way the throw came (off
## the shelf rather than into the wall behind it), and it lands hard.
func knocked(by: Vector3) -> void:
	if _knock_cd > 0.0:
		return
	_knock_cd = 0.5
	_fell = true
	var back := Vector3(-by.x, 0.0, -by.z)
	if back.length() < 0.01:
		back = Vector3.FORWARD
	body.sleeping = false
	body.linear_velocity = back.normalized() * 1.3 + Vector3.UP * 1.4
	body.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))
	_thrown = true
	HandSfx.play(self, "clink" if glass else "thud", body.global_position, -8.0, 1.1, 4.0)


## Where it's lying (or would land): the floor under it.
func _floor_at(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.1, p + Vector3.DOWN * 4.0, 1)
	q.exclude = [body.get_rid()]
	var h := body.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position if not h.is_empty() else p


## Glass breaking: a crash the creature hears across the house, glass on
## the floor, and what was inside lying in it.
func _smash(fresh: bool) -> void:
	if gone and fresh:
		return
	gone = true
	var at := _floor_at(body.global_position)
	if fresh:
		HandSfx.play(self, "shatter", body.global_position, 0.0, randf_range(1.25, 1.45), 7.0)
		make_noise(body.global_position, 16.0, "smash")
	var g := Props.mat("glass")
	for k in 7:
		var sh := Props.box(self, Vector3(randf_range(0.015, 0.05), 0.004, randf_range(0.015, 0.04)), Vector3.ZERO, g)
		sh.global_position = at + Vector3(randf_range(-0.22, 0.22), 0.003, randf_range(-0.22, 0.22))
		sh.global_rotation.y = randf() * TAU
	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 0
	body.visible = false
	_spill(fresh, at)


func _spill(fresh: bool, at = null) -> void:
	spilled = true
	if not contents.is_valid():
		return
	var p: Node3D = contents.call()
	if p == null:
		return
	get_parent().add_child(p)
	var floor_p: Vector3 = at if at != null else _floor_at(body.global_position)
	p.global_position = floor_p + Vector3(0.12, 0.0, 0.05)
	if fresh and not glass:
		HandSfx.play(self, "clink", floor_p, -6.0, 0.8, 4.0)
