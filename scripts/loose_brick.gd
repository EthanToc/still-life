class_name LooseBrick
extends Grabbable
## A brick that isn't mortared in. Hold on and work it side to side (move
## the mouse about, like rummaging): it grinds out a little at a time. E
## yanks at it, faster and louder. Once it's out it's a brick in your hand
## (carry it, throw it), and whatever was hidden behind it is there to take.
##
## The node sits on the wall face at the brick's centre; local -z points out
## of the wall into the room.

const WORK := 0.0011          # progress per pixel of mouse travel (about 3-4 s)
const SIZE := Vector3(0.22, 0.075, 0.11)

var progress := 0.0
var out := false
var brick: MeshInstance3D
var hole: MeshInstance3D
var behind := Callable()      # () -> Node3D: what's in the hole (placed at the hole)
var _grind: AudioStreamPlayer3D
var _rate := 0.0
var _noise_t := 0.0
var _body: StaticBody3D


static func make(parent: Node3D, face: Vector3, out_dir: Vector3, label_ := "a loose brick") -> LooseBrick:
	var b := LooseBrick.new()
	b.label = label_
	b.verb = "Work loose"
	parent.add_child(b)
	b.global_position = face
	b.global_rotation.y = atan2(-out_dir.x, -out_dir.z)
	b._build()
	return b


func _build() -> void:
	# a patch of old brick in the wall, so this one reads as a brick
	var bm := Props.mat("brick")
	var mortar := Props.mat("concrete")
	Props.box(self, Vector3(0.82, 0.5, 0.012), Vector3(0, 0, -0.004), mortar)
	for row in range(-3, 4):
		var off := 0.0 if row % 2 == 0 else 0.12
		for col in range(-2, 2):
			var x := col * 0.24 + off
			if row == 0 and absf(x) < 0.05:
				continue  # that's the loose one
			if absf(x) > 0.3:
				continue
			Props.box(self, Vector3(0.22, 0.065, 0.02), Vector3(x, row * 0.075, -0.012), bm)
	# the dark behind it (only shows once it's out)
	hole = Props.box(self, Vector3(SIZE.x - 0.01, SIZE.y - 0.01, 0.005), Vector3(0, 0, -0.011), Props.mat("black"))
	hole.visible = false
	brick = Props.box(self, SIZE, Vector3(0, 0, -0.03 + SIZE.z * 0.5 - 0.02), Tells.mat("brick_odd", Color(0.74, 0.52, 0.32), Color(0.64, 0.44, 0.27), 3))
	brick.position.z = -0.045
	_body = StaticBody3D.new()
	_body.collision_layer = LAYER_GRAB
	_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.34, 0.18, 0.12)
	cs.shape = bs
	cs.position = Vector3(0, 0, -0.05)
	_body.add_child(cs)
	add_child(_body)
	tag(_body)
	_body.set_meta("notice", "One brick sits proud of the others.")
	_grind = HandSfx.loop(self, "slide_loop", 2.5)


func save_state() -> Dictionary:
	return {"progress": progress, "out": out}


func load_state(d: Dictionary) -> void:
	progress = float(d.get("progress", progress))
	if bool(d.get("out", false)) and not out:
		_come_out(false)
	_show()


func prompt() -> String:
	if held or out:
		return ""
	return ("Work loose " if progress < 0.05 else "Keep working at ") + label


func grab(_at: Vector3, _cam: Camera3D) -> void:
	held = true


func release() -> void:
	held = false


func drag(move: Vector3, _cam: Camera3D) -> void:
	_work(move.length() / 0.0025, 1.0)


## E: yank at it. Quicker, and it scrapes loud.
func quick(_cam: Camera3D) -> void:
	_work(380.0, 2.2)


func hand_point() -> Vector3:
	return brick.global_position


func _work(px: float, loud: float) -> void:
	if out:
		return
	_rate += px * loud
	progress += px * WORK
	_show()
	if progress >= 1.0:
		_come_out(true)


func _show() -> void:
	brick.position.z = -0.045 - clampf(progress, 0.0, 1.0) * 0.06
	brick.position.x = sin(progress * 60.0) * 0.006


func _come_out(fresh: bool) -> void:
	out = true
	held = false
	let_go.emit()
	brick.visible = false
	hole.visible = true
	_body.collision_layer = 0
	HandSfx.set_level(_grind, 0.0)
	# the brick, in the room now: something to carry, or throw
	var at := brick.global_position + global_basis.z * -0.12
	var c := Carry.make(get_parent(), at, "the brick", SIZE, Props.mat("brick"), false, "box")
	c.noise = noise
	if fresh:
		c.body.sleeping = false
		c.body.linear_velocity = global_basis.z * -0.6 + Vector3(0, 0.3, 0)
		HandSfx.play(self, "thud", global_position, -6.0, 0.8, 3.0)
		make_noise(global_position, 4.0, "thud")
	if behind.is_valid():
		var thing: Node3D = behind.call()
		if thing != null:
			add_child(thing)
			thing.position = Vector3(0, -SIZE.y * 0.5 + 0.005, -0.02)


func _process(delta: float) -> void:
	# grinding while you work it; the creature hears it a few metres off
	var level := clampf(_rate / maxf(delta, 0.001) / 2600.0, 0.0, 1.0)
	_rate = 0.0
	HandSfx.set_level(_grind, level, -4.0)
	_grind.pitch_scale = 1.7 + level * 0.3
	_noise_t -= delta
	if level > 0.2 and _noise_t <= 0.0:
		_noise_t = 0.5
		make_noise(global_position, 2.0 + level * 4.0, "scrape")
