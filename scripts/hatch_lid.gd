class_name HatchLid
extends Grabbable
## A crawlspace trapdoor you lift by hand, like the doors and the chest lid:
## hold the mouse on it and pull toward you to raise it, push to lower it.
## Let go early and it drops with a thud the house hears; raised past a point
## it stays up. The chapter owns the open/shut state (open_hatch_* flags, the
## kerb, the light round the edges, what the creature can use); this only
## moves the lid and tells the chapter when it has left or reached the frame.
## Under it may be the creature (HatchAmbush): taking hold of the ring then
## springs it.

const STAY := 0.7
const OPEN_AT := 0.3     # past this the hatch counts as open
const MAX_OPEN := 1.75

var c: Node              # the chapter
var which := ""
var angle := 0.0
var v := 0.0
var _hd: Dictionary
var _w := 0.8
var _push := 0.0
var _moving := false
var _slam_cd := 0.0


func setup(chapter: Node, id: String) -> void:
	c = chapter
	which = id
	label = "the trapdoor"
	verb = "Lift"
	_hd = c.info.hatches[id]
	_w = float(_hd.hole[2] - _hd.hole[0])
	c.world.add_child(self)
	tag(_hd.body)


func persist_key() -> String:
	return "hatch_" + which


func prompt() -> String:
	if held:
		return ""
	return ("Hold and drag to lift " if not c.flags.get("open_hatch_" + which, false) else "Hold and drag to close ") + label


func hand_point() -> Vector3:
	return (_hd.node as Node3D).to_global(Vector3(_w - 0.1, 0.0, 0.0))


func grab(_at: Vector3, _cam: Camera3D) -> void:
	# the creature lying in wait under it: the ring was the wrong thing to take
	if not c.flags.get("open_hatch_" + which, false) and c.hunt != null and c.hunt.hatch_ambush_opened(which):
		held = false
		return
	held = true
	if _hd.has("tw") and _hd.tw != null:
		_hd.tw.kill()
		_hd.tw = null
	angle = (_hd.node as Node3D).rotation.z
	v = 0.0
	_push = 0.0
	_moving = true


func release() -> void:
	held = false
	_push = 0.0


func drag(move: Vector3, _cam: Camera3D) -> void:
	var toward: Vector3 = c.player.global_position - hand_point()
	toward.y = 0.0
	if toward.length() < 0.01:
		return
	_push += move.dot(toward.normalized())


func quick(_cam: Camera3D) -> void:
	# a tap heaves it all the way up, or lets it fall: the rough, loud way
	if _hd.has("tw") and _hd.tw != null:
		_hd.tw.kill()
		_hd.tw = null
	angle = (_hd.node as Node3D).rotation.z
	_moving = true
	v = 3.4 if angle < OPEN_AT else -3.4


func _physics_process(delta: float) -> void:
	_slam_cd = maxf(_slam_cd - delta, 0.0)
	if not _moving:
		return
	if held:
		var want := clampf(_push / maxf(delta, 0.001), -3.0, 3.0) * 1.5
		_push = 0.0
		v = lerpf(v, want, minf(delta * 20.0, 1.0))
	elif angle < STAY and angle > 0.0:
		v -= 9.0 * delta          # drops
	elif angle >= STAY:
		v *= exp(-4.0 * delta)
	else:
		v = maxf(v, 0.0) * exp(-4.0 * delta)
	if absf(v) < 0.003 and not held:
		if angle >= STAY or angle <= 0.0:
			_moving = false
		return
	var next := angle + v * delta
	var shut := false
	if next <= 0.0:
		next = 0.0
		shut = v < -0.8
		v = 0.0
	elif next >= MAX_OPEN:
		next = MAX_OPEN
		if v > 1.0 and _slam_cd <= 0.0:
			_slam_cd = 0.4
			HandSfx.play(self, "bump", hand_point(), -10.0, 0.8, 3.0)
			make_noise(hand_point(), 3.0, "lid")
		v = 0.0
	angle = next
	(_hd.node as Node3D).rotation.z = angle
	var open: bool = c.flags.get("open_hatch_" + which, false)
	if angle >= OPEN_AT and not open:
		c._open_hatch(which, false)
	elif angle <= 0.0 and open:
		c._close_hatch(which, false)
		if _slam_cd <= 0.0 and shut:
			_slam_cd = 0.4
