class_name Carry
extends Grabbable
## Something you can pick up and carry: hold the left button and it hangs
## in front of you, following your eyes; let go and it drops; right click
## while holding it to throw it. Where it lands it makes a noise, and the
## creature goes to sounds: a thrown jar is a lure.

var body: RigidBody3D
var glass := false
var _last_v := Vector3.ZERO
var _land_cd := 0.0
var _cam: Camera3D
var _hold_d := 0.85


static func make(parent: Node3D, pos: Vector3, label_: String, size: Vector3, mat: Material, glass_ := false, shape := "cyl") -> Carry:
	var c := Carry.new()
	c.label = label_
	c.verb = "Pick up"
	c.glass = glass_
	c.looks_while_held = true
	parent.add_child(c)
	var b := RigidBody3D.new()
	b.collision_layer = LAYER_GRAB
	b.collision_mask = 1 | LAYER_GRAB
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
	c.tag(b)
	b.body_entered.connect(c._on_hit)
	b.sleeping = true
	return c


## Carried things move, so their key is where they started (set in make()).
var home := Vector3.ZERO


func persist_key() -> String:
	var p := home.snapped(Vector3.ONE * 0.05)
	return "%s@%.2f,%.2f,%.2f" % [label, p.x, p.y, p.z]


func _note_key() -> void:
	pass


func save_state() -> Dictionary:
	return {"pos": body.global_position, "rot": body.global_rotation}


func load_state(d: Dictionary) -> void:
	body.global_position = d.get("pos", body.global_position)
	body.global_rotation = d.get("rot", body.global_rotation)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.sleeping = true


func hand_point() -> Vector3:
	return body.global_position


func grab(_at: Vector3, cam: Camera3D) -> void:
	held = true
	_cam = cam
	body.sleeping = false
	body.gravity_scale = 0.0
	body.angular_damp = 6.0
	_hold_d = clampf(cam.global_position.distance_to(body.global_position), 0.6, 1.0)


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
	make_noise(cam.global_position, 1.5, "throw")


func quick(cam: Camera3D) -> void:
	pass


func _physics_process(delta: float) -> void:
	_land_cd = maxf(_land_cd - delta, 0.0)
	if held and _cam != null:
		var want := _cam.global_position - _cam.global_transform.basis.z * _hold_d + Vector3(0, -0.12, 0)
		body.linear_velocity = (want - body.global_position) * 14.0
	_last_v = body.linear_velocity


func _on_hit(other: Node) -> void:
	var speed := _last_v.length()
	# things that react to being hit (a window, a bird's nest)
	if not held and other != null and other.has_meta("hit"):
		var h = other.get_meta("hit")
		if is_instance_valid(h):
			h.hit_by(self, speed)
	if held or _land_cd > 0.0 or speed < 0.9:
		return
	_land_cd = 0.25
	var db := -16.0 + minf(speed, 8.0) * 2.6
	HandSfx.play(self, "clink" if glass else "thud", body.global_position, db, randf_range(0.85, 1.2), 4.0)
	make_noise(body.global_position, 1.5 + speed * 1.3, "thud")
