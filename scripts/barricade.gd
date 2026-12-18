class_name Barricade
extends Grabbable
## A heavy piece of furniture you can drag across a doorway, and back
## (Ethan, 2026-12-07: not free physics; a few hand-placed pieces, each
## sliding between two fixed spots, like checkpoints you open or close).
## Hold on and push or pull along its track: it moves slowly, and the scrape
## carries through the house. Across the doorway it bars the door (which
## must be shut first). The creature can still get through a barred door,
## but it takes a while, and it's loud.

const SPEED := 0.4           # m/s at most: heavy
const DEPTH := 0.48

var a := Vector3.ZERO        # clear of the doorway
var b := Vector3.ZERO        # across it
var t := 0.0                 # 0 clear .. 1 across
var v := 0.0                 # along the track, m/s (+ toward b)
var door: PhysDoor = null
var prop: Node3D
var _push := 0.0
var _scrape: AudioStreamPlayer3D
var _noise_t := 0.0
var _shape: BoxShape3D
var speed := SPEED
var loud := 1.0              # how far the scrape carries (x)
## Prompt words: [toward b, toward a] ("across the door", "clear")
var words := ["across the door", "clear"]
## Seen from further off, while it's across (b): "The feed bin's on a trapdoor."
var notice_text := ""


func notice() -> String:
	return notice_text if t > 0.45 else ""


static func make(parent: Node3D, clear_at: Vector3, block_at: Vector3, yaw: float, door_: PhysDoor, label_ := "the dresser", prop_: Node3D = null) -> Barricade:
	var bc := Barricade.new()
	bc.a = clear_at
	bc.b = block_at
	bc.door = door_
	bc.label = label_
	bc.verb = "Push"
	parent.add_child(bc)
	bc.global_position = clear_at
	bc.rotation.y = yaw
	bc.prop = prop_ if prop_ != null else Props.build("dresser")
	bc.add_child(bc.prop)
	for k in bc.prop.get_children():
		if k is CollisionObject3D:
			bc.tag(k)
	bc._shape = BoxShape3D.new()
	bc._shape.size = Vector3(1.0, 1.0, DEPTH)
	bc._scrape = HandSfx.loop(bc, "scrape_loop", 6.0)
	bc._scrape.position.y = 0.2
	if door_ != null:
		door_.bar = bc
	return bc


func save_state() -> Dictionary:
	return {"t": t}


func load_state(d: Dictionary) -> void:
	t = float(d.get("t", t))
	v = 0.0
	global_position = a.lerp(b, t)


func across() -> bool:
	return t > 0.85


func prompt() -> String:
	if held:
		return ""
	return ("Push " if t < 0.5 else "Drag ") + label + " " + (words[0] if t < 0.5 else words[1])


func hand_point() -> Vector3:
	return global_position + _grab_off


var _grab_off := Vector3(0, 0.9, 0)


func grab(at: Vector3, _cam: Camera3D) -> void:
	held = true
	# where your hand took it (it moves with the piece)
	_grab_off = at - global_position


func release() -> void:
	held = false
	_push = 0.0


## E (or a click): heave it all the way to the other spot in one go. A bit
## quicker than inching it by hand, and louder (you're throwing your weight
## at it).
var _auto := 0.0


func quick(_cam: Camera3D) -> void:
	_auto = -1.0 if t > 0.5 else 1.0


func drag(move: Vector3, _cam: Camera3D) -> void:
	var axis := (b - a).normalized()
	_push += move.dot(axis) * 0.6


## Shoved aside from the doorway by something big (the creature).
func knocked() -> void:
	t = 0.3
	v = 0.0
	global_position = a.lerp(b, t)
	HandSfx.play(self, "slam", global_position + Vector3(0, 0.6, 0), 2.0, 0.6, 7.0)
	make_noise(global_position, 12.0, "slam")


func _physics_process(delta: float) -> void:
	var length := a.distance_to(b)
	if held:
		var want := clampf(_push / maxf(delta, 0.001), -speed, speed)
		_push = 0.0
		v = lerpf(v, want, minf(delta * 6.0, 1.0))
	elif _auto != 0.0:
		v = lerpf(v, _auto * speed * 1.3, minf(delta * 4.0, 1.0))
	else:
		v = move_toward(v, 0.0, delta * 3.0)
	if absf(v) < 0.01 and _auto == 0.0:
		v = 0.0
		HandSfx.set_level(_scrape, 0.0)
		return
	var next := clampf(t + v * delta / maxf(length, 0.01), 0.0, 1.0)
	# an open door is in the way: shut it first
	if next > 0.55 and door != null and door.angle > 0.12 and v > 0.0:
		next = minf(t, 0.55)
		_auto = 0.0
		HandSfx.play(self, "bump", global_position + Vector3(0, 0.8, 0), -6.0, 0.6, 4.0)
		v = 0.0
	var p := a.lerp(b, next)
	if _hits_player(p):
		v = 0.0
		_auto = 0.0
		HandSfx.set_level(_scrape, 0.0)
		return
	if next == 0.0 or next == 1.0:
		_auto = 0.0
		if absf(v) > 0.15:
			HandSfx.play(self, "bump", p + Vector3(0, 0.5, 0), -6.0, 0.5, 4.0)
		v = 0.0
	t = next
	global_position = p
	var level := clampf(absf(v) / speed, 0.0, 1.0)
	HandSfx.set_level(_scrape, 0.3 + level * 0.7, -2.0)
	_scrape.pitch_scale = 0.85 + level * 0.2
	_noise_t -= delta
	if _noise_t <= 0.0:
		_noise_t = 0.4
		# furniture on floorboards: the whole house hears it
		make_noise(global_position, (5.0 + level * 4.0) * loud * (1.4 if _auto != 0.0 else 1.0), "scrape")


func _hits_player(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.collision_mask = 4
	q.transform = Transform3D(Basis(Vector3.UP, rotation.y), p + Vector3(0, 0.5, 0))
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
