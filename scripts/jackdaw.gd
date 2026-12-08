class_name Jackdaw
extends Node3D
## A jackdaw nesting on a barn crossbeam, out of reach. Something small and
## brass glints in the nest (jackdaws steal shiny things). Hit the nest with
## something thrown and the bird bursts out screeching (the loudest thing on
## the farm: the creature comes), the nest tips and the key drops to the floor.

var nest: Node3D
var bird: Node3D
var key_mesh: Node3D
var floor_y := 0.0
var gone := false
var on_drop := Callable()      # (key: Pickup) once the key lands, so the chapter can save it
var noise := Callable()        # (pos, reach, kind)
var make_key := Callable()     # () -> Pickup: the key you can take
var _wings: Array = []
var _fly_t := -1.0
var _path: Array = []
var _idle_t := 4.0
var _head: Node3D
var _glint: Glint


static func make(parent: Node3D, beam_top: Vector3, floor_y_: float) -> Jackdaw:
	var j := Jackdaw.new()
	parent.add_child(j)
	j.global_position = beam_top
	j.floor_y = floor_y_
	j._build()
	return j


func _build() -> void:
	nest = Node3D.new()
	add_child(nest)
	var twig := Props.mat("hay")
	var dark := Props.mat("wood_dark")
	var cup := Props.sphere(nest, 0.22, Vector3(0, 0.06, 0), twig)
	cup.scale = Vector3(1.0, 0.55, 1.0)
	for k in 7:
		var a := TAU * k / 7.0
		var st := Props.box(nest, Vector3(0.3, 0.015, 0.015), Vector3(cos(a) * 0.16, 0.08, sin(a) * 0.16), dark)
		st.rotation = Vector3(randf_range(-0.4, 0.4), -a + randf_range(-0.6, 0.6), randf_range(-0.3, 0.3))
	# the tells, for anyone who looks down before they look up: white lime
	# down the beam's face and splashed on the floor, twigs and straw dropped
	# under it, a wisp hanging off the beam
	var drop := floor_y + 0.02 - global_position.y   # on top of the barn's straw layer
	Tells.splats(self, Vector3(0, drop, 0.1), 0.5, 14, 21)
	Tells.crumbs(self, Vector3(0.1, drop, 0.2), 0.45, 10, twig, 22)
	Tells.splats(self, Vector3(0.2, -0.005, 0.0), 0.12, 4, 23)
	for k in 3:
		var lime := Props.box(self, Vector3(0.025, randf_range(0.06, 0.14), 0.003), Vector3(-0.15 + k * 0.17, -0.1, 0.103), Tells.white())
		lime.rotation.z = randf_range(-0.2, 0.2)
	for k in 3:
		var wisp := Props.box(nest, Vector3(0.012, 0.012, randf_range(0.18, 0.3)), Vector3(0.05 * k - 0.05, -0.02, 0.2), twig)
		wisp.rotation = Vector3(-1.1 + k * 0.2, randf_range(-0.4, 0.4), 0)
	# the glint on the rim: a little brass key
	key_mesh = Props.box(nest, Vector3(0.06, 0.012, 0.022), Vector3(0.14, 0.15, 0.06), Props.mat("brass"))
	key_mesh.rotation.y = 0.7
	_glint = Glint.attach(nest, key_mesh.position + Vector3(0, 0.02, 0))
	# something to hit (thrown things only: it's out of the walker's way)
	var b := StaticBody3D.new()
	b.collision_layer = Grabbable.LAYER_GRAB
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.8, 0.5, 0.8)       # forgiving: a near miss still startles it
	cs.shape = bs
	cs.position = Vector3(0, 0.2, 0)
	b.add_child(cs)
	nest.add_child(b)
	b.set_meta("hit", self)
	b.set_meta("notice", self)
	# the bird: grey nape, black body, a pale eye
	bird = Node3D.new()
	add_child(bird)
	bird.position = Vector3(-0.05, 0.16, 0)
	var black := Props.mat("black")
	var body := Props.sphere(bird, 0.09, Vector3(0, 0.06, 0), black)
	body.scale = Vector3(1.0, 0.9, 1.7)
	var tail := Props.box(bird, Vector3(0.07, 0.02, 0.14), Vector3(0, 0.05, 0.16), black)
	tail.rotation.x = -0.3
	_head = Node3D.new()
	bird.add_child(_head)
	_head.position = Vector3(0, 0.15, -0.1)
	Props.sphere(_head, 0.055, Vector3.ZERO, Props.mat("metal"))
	Props.box(_head, Vector3(0.02, 0.02, 0.06), Vector3(0, -0.01, -0.07), black)
	for s in [-1.0, 1.0]:
		Props.sphere(_head, 0.012, Vector3(s * 0.04, 0.01, -0.03), Props.mat("paper"))
		var w := Node3D.new()
		bird.add_child(w)
		w.position = Vector3(s * 0.07, 0.09, 0.0)
		Props.box(w, Vector3(0.2, 0.012, 0.16), Vector3(s * 0.1, 0, 0.02), black)
		w.rotation.z = s * 0.15
		_wings.append([w, s])


## Looking up at it from the floor.
func notice() -> String:
	return "" if gone else "A jackdaw's nest, up on the beam. Something in it glints."


## A thrown thing hit the nest.
func hit_by(_thing: Node, speed: float) -> void:
	if gone or speed < 1.5:
		return
	startle()


func startle() -> void:
	if gone:
		return
	gone = true
	HandSfx.play(self, "screech", global_position + Vector3(0, 0.3, 0), 6.0, 1.0, 14.0)
	if noise.is_valid():
		noise.call(global_position, 30.0, "screech")
	# it bursts out toward the barn doors and away into the dark
	var p0 := bird.global_position
	_path = [p0, p0 + Vector3(0.4, 0.5, 0.8), Vector3(0.0, 3.2, -21.6), Vector3(0.0, 5.0, -16.0), Vector3(-3.0, 9.0, -6.0)]
	_fly_t = 0.0
	# the nest tips over the beam's edge
	var tw := create_tween()
	tw.tween_property(nest, "rotation:x", 1.2, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(nest, "position:z", 0.12, 0.35)
	tw.tween_callback(_drop_key)


func _drop_key() -> void:
	var from := key_mesh.global_position
	key_mesh.visible = false
	_glint.on = false
	var spin := Node3D.new()
	get_parent().add_child(spin)
	spin.global_position = from
	Props.box(spin, Vector3(0.06, 0.012, 0.022), Vector3.ZERO, Props.mat("brass"))
	var land := Vector3(from.x + 0.25, floor_y + 0.01, from.z + 0.35)
	# your eyes follow it down to where it lands
	if Glint.player != null and is_instance_valid(Glint.player):
		Glint.player.nudge_to(land, 1.0)
	var tw := create_tween()
	tw.tween_property(spin, "global_position", land, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(spin, "rotation", Vector3(7.0, 4.0, 2.0), 0.75)
	tw.tween_callback(func():
		spin.queue_free()
		HandSfx.play(get_parent(), "clink", land, -4.0, 1.6, 4.0)
		_lay_key(land))


## The key on the floor where it fell (also used when loading a save).
func _lay_key(at: Vector3) -> void:
	if not make_key.is_valid():
		return
	var k: Pickup = make_key.call()
	get_parent().add_child(k)
	k.global_position = at
	if on_drop.is_valid():
		on_drop.call(k)


## Loading a save where it's already flown: no bird, nest tipped, the key on
## the floor if you hadn't picked it up.
func set_gone(key_taken: bool) -> void:
	gone = true
	bird.visible = false
	nest.rotation.x = 1.2
	nest.position.z = 0.12
	key_mesh.visible = false
	_glint.on = false
	if not key_taken:
		var from := key_mesh.global_position
		_lay_key(Vector3(from.x + 0.25, floor_y + 0.01, from.z + 0.35))


func _process(delta: float) -> void:
	if _fly_t >= 0.0:
		_fly_t += delta
		var seg := 0.55
		var i := int(_fly_t / seg)
		if i >= _path.size() - 1:
			bird.visible = false
			_fly_t = -1.0
			set_process(false)
			return
		var k := fmod(_fly_t, seg) / seg
		var a: Vector3 = _path[i]
		var b: Vector3 = _path[i + 1]
		bird.global_position = a.lerp(b, k)
		var d := b - a
		bird.global_rotation.y = atan2(-d.x, -d.z) + PI
		for w in _wings:
			w[0].rotation.z = w[1] * sin(_fly_t * 38.0) * 1.0
		return
	if gone:
		return
	# alive on the nest: the head flicks round, and now and then it calls
	_idle_t -= delta
	if _idle_t <= 0.0:
		_idle_t = randf_range(2.5, 7.0)
		var tw := create_tween()
		tw.tween_property(_head, "rotation:y", randf_range(-1.2, 1.2), 0.08)
		if randf() < 0.4:
			HandSfx.play(self, "caw", global_position + Vector3(0, 0.3, 0), -10.0, randf_range(0.9, 1.1), 6.0)
