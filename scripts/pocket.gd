class_name Pocket
extends Grabbable
## A coat pocket to rummage through by hand: hold on and work the mouse
## about. It takes a few seconds of digging, and the rustle carries, so
## you're standing there, hands full of coat, back to the room.
## A coat on a rack might not be a coat (see Hands: touching the creature).

const DIG := 0.0022   # progress per pixel of mouse travel (a couple of seconds of rummaging)

var progress := 0.0
var found := false
var on_find := Callable()      # once, when your fingers close on something
var empty_text := ""
var coat: Node3D               # the coat mesh that sways while you dig
var glint: Glint
var _rustle: AudioStreamPlayer3D
var _dig_rate := 0.0
var _noise_t := 0.0
var _sway := 0.0
var _base_rot := Vector3.ZERO



func save_state() -> Dictionary:
	return {"found": found, "progress": progress}


func load_state(d: Dictionary) -> void:
	found = bool(d.get("found", found))
	if found and glint != null:
		glint.on = false
	progress = float(d.get("progress", progress))

static func make(parent: Node3D, pos: Vector3, label_: String, on_find_: Callable, coat_: Node3D = null) -> Pocket:
	var p := Pocket.new()
	p.label = label_
	p.verb = "Search"
	p.on_find = on_find_
	p.coat = coat_
	parent.add_child(p)
	p.global_position = pos
	var b := StaticBody3D.new()
	b.collision_layer = LAYER_GRAB
	b.collision_mask = 0
	p.add_child(b)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.42, 0.6, 0.42)
	cs.shape = bs
	b.add_child(cs)
	p.tag(b)
	p._rustle = HandSfx.loop(p, "rummage_loop", 2.0)
	# something in there catches the light, until you've found it
	p.glint = Glint.attach(p, Vector3(0.08, -0.05, 0.16))
	if coat_ != null:
		p._base_rot = coat_.rotation
	return p


func prompt() -> String:
	if held:
		return ""
	return ("Search " if not found else "Search again: ") + label


func grab(_at: Vector3, _cam: Camera3D) -> void:
	held = true


func release() -> void:
	held = false


func drag(move: Vector3, _cam: Camera3D) -> void:
	_dig(move.length() / 0.0025)


func quick(_cam: Camera3D) -> void:
	_dig(220.0)


func _dig(px: float) -> void:
	_dig_rate += px
	progress += px * DIG
	if progress >= 1.0 and not found:
		found = true
		if glint != null:
			glint.on = false
		if on_find.is_valid():
			on_find.call()


func _process(delta: float) -> void:
	var level := clampf(_dig_rate / 900.0, 0.0, 1.0)
	_dig_rate = maxf(_dig_rate - delta * 2400.0, 0.0)
	HandSfx.set_level(_rustle, level, -4.0)
	_sway = lerpf(_sway, level, minf(delta * 8.0, 1.0))
	if coat != null and is_instance_valid(coat):
		var t := Time.get_ticks_msec() * 0.001
		coat.rotation = _base_rot + Vector3(sin(t * 13.0) * 0.06, sin(t * 9.0) * 0.08, sin(t * 11.0) * 0.05) * _sway
	_noise_t -= delta
	if level > 0.2 and _noise_t <= 0.0:
		_noise_t = 0.5
		make_noise(global_position, 1.2 + level * 1.5, "cloth")
