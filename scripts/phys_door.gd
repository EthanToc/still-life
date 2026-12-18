class_name PhysDoor
extends Grabbable
## A hinged door you swing by hand. Ease it a crack to peek through, hold it
## shut against something on the other side, or fling it and hear it slam.
## The leaf is solid (world layer): it stops you, it muffles sound and blocks
## sight for the creature, and the creature's hands find it like any wall.
##
## The node sits on the hinge; local +x runs along the closed leaf. `angle`
## is how far open (0 shut .. max_open), toward the `swing` side.
## Small ones (cupboards) use the same code with `small = true`.

const FRICTION := 2.6        # free swing dies away over a fraction of a second
const SLAM_W := 2.6          # rad/s into the frame: a slam
const MAX_W := 7.0

static var doors: Array = []

var width := 0.9
var height := 2.05
var swing := 1.0
var max_open := 1.7
var angle := 0.0
var w := 0.0                 # angular velocity, rad/s (+ = opening)
var small := false
var yaw0 := 0.0
var leaf: AnimatableBody3D
var box: BoxShape3D
var _grab_local := Vector3.ZERO
var _push := 0.0             # angle your hand asked for since last tick
var _shove := 0.0            # from the other side (the creature)
var _creak: AudioStreamPlayer3D
var _noise_t := 0.0
var _was_shut := true
var _pitch := 1.0
var strain := 0.0            # 0..1: how hard something is pushing on it now
var opened_by_it := false    # last opened by the creature (a trace)
## Ethan (2026-12-16): a door you shut, found open later, is a trace that it
## came through. You shut it (by hand or E); when the creature next pushes it
## open, the hinges give a long, slow groan however carefully it goes, and
## it's left wide (Mimic._door_in_way pushes until it's out of the way).
var shut_by_you := false
var _its_reopening := false
var _auto := -1.0            # E: swinging itself to this angle (-1 = no)
var _auto_w := 0.0           # how fast (0 = the E speed)
var _slice: BoxShape3D
var bar = null               # a Barricade that can be dragged across it


## Barred shut by furniture dragged across it.
func barred() -> bool:
	return bar != null and is_instance_valid(bar) and bar.across()


func _limit() -> float:
	return 0.04 if barred() else max_open


## A door hinged at `hinge` (floor level for doors), leaf running along
## `along` (horizontal) when shut.
static func make(parent: Node, hinge: Vector3, along: Vector3, w_: float, h_: float, swing_: float, mat: Material, open := 0.0, small_ := false) -> PhysDoor:
	var d := PhysDoor.new()
	d.width = w_
	d.height = h_
	d.swing = swing_
	d.small = small_
	d.angle = open
	d.yaw0 = atan2(-along.z, along.x)
	parent.add_child(d)
	d.global_position = hinge
	d._build(mat)
	return d


func save_state() -> Dictionary:
	return {"angle": angle, "by_it": opened_by_it}


func load_state(d: Dictionary) -> void:
	angle = float(d.get("angle", angle))
	opened_by_it = bool(d.get("by_it", false))
	w = 0.0
	_was_shut = angle < 0.05


func _enter_tree() -> void:
	super()
	doors.append(self)


func _exit_tree() -> void:
	super()
	doors.erase(self)


func _build(mat: Material) -> void:
	label = "the cupboard" if small else "the door"
	verb = "Open"
	_pitch = randf_range(0.8, 1.15) if not small else randf_range(1.3, 1.7)
	var th := 0.025 if small else 0.045
	leaf = AnimatableBody3D.new()
	leaf.sync_to_physics = false
	leaf.collision_layer = 1 if not small else LAYER_GRAB
	leaf.collision_mask = 0
	add_child(leaf)
	var cs := CollisionShape3D.new()
	box = BoxShape3D.new()
	box.size = Vector3(width, height, th)
	cs.shape = box
	cs.position = Vector3(width * 0.5, height * 0.5, 0)
	leaf.add_child(cs)
	tag(leaf)
	Props.box(leaf, Vector3(width, height, th), Vector3(width * 0.5, height * 0.5, 0), mat)
	if not small:
		# panels, so it reads as a door and you can see it move in the dark
		var dark := Props.mat("wood_dark")
		for side in [-1.0, 1.0]:
			for py in [0.55, 1.45]:
				# a raised panel: a wide shallow border with a smaller one set on it
				Props.box(leaf, Vector3(width * 0.66, 0.64, 0.01), Vector3(width * 0.5, py, side * (th * 0.5 + 0.003)), dark)
				Props.box(leaf, Vector3(width * 0.5, 0.48, 0.02), Vector3(width * 0.5, py, side * (th * 0.5 + 0.007)), dark)
	var brass := Props.mat("brass")
	var kh := height * 0.5 if small else 1.0
	for side in [-1.0, 1.0]:
		Props.sphere(leaf, 0.028 if not small else 0.014, Vector3(width - 0.08, kh, side * (th * 0.5 + 0.03)), brass)
	_creak = HandSfx.loop(self, "creak_loop", 2.5 if small else 4.0)
	_creak.position = Vector3(0, height * 0.5, 0)
	_apply()
	if not small:
		_settle_start.call_deferred()


func _apply() -> void:
	rotation = Vector3(0, yaw0 + swing * angle, 0)


func is_shut() -> bool:
	return angle < 0.03


func prompt() -> String:
	if held:
		return ""
	return ("Open " if angle < 0.25 else "Close ") + label


## Swing itself to `to` at `speed` rad/s (the creature's slow hand).
func ease_to(to: float, speed: float) -> void:
	_auto = clampf(to, 0.0, _limit())
	_auto_w = speed


## The leaf's free edge, in the world.
func tip() -> Vector3:
	return global_transform * Vector3(width, 0, 0)


func hand_point() -> Vector3:
	return leaf.global_transform * _grab_local


func grab(at: Vector3, cam: Camera3D) -> void:
	held = true
	_auto = -1.0
	_grab_local = leaf.global_transform.affine_inverse() * at
	# Ethan: the whole leaf is one thing to take hold of, anywhere you look
	# at it. Your hand lands where you looked, kept off the hinge (no
	# leverage there) and at a height a hand can be (not the top edge or the
	# floor), so wherever you grabbed it, it comes with you.
	_grab_local.x = clampf(_grab_local.x, width * 0.45, width - 0.04)
	if not small:
		_grab_local.y = clampf(_grab_local.y, 0.75, 1.45)


func release() -> void:
	held = false
	_push = 0.0


func drag(move: Vector3, _cam: Camera3D) -> void:
	var p := hand_point()
	var v := p - global_position
	v.y = 0.0
	var r2 := maxf(v.length_squared(), 0.04)
	# the way the hand point goes as the door opens
	var tangent := swing * Vector3(v.z, 0, -v.x)
	_push += move.dot(tangent) / r2


## E: the quick, careless way. It swings all the way open (or shut) at an
## ordinary pace, and the hinges creak for the creature to hear. Dragging
## it by hand is the quiet way.
func quick(_cam: Camera3D) -> void:
	_auto_w = 0.0
	if barred() and angle < 0.35 and angle >= _limit() - 0.02:
		HandSfx.play(self, "bump", tip() + Vector3(0, 1.0, 0), -4.0, 0.55, 5.0)
		make_noise(tip(), 4.0, "door")
		_tell_barred()
		return
	_auto = minf(max_open, _limit()) * 0.92 if angle < 0.35 else 0.0


## Something pushing from the other side, adding `dw` rad/s toward open.
## Held, most of it goes into your arms.
func shove(dw: float, by_it := true) -> void:
	_shove += dw
	strain = minf(strain + absf(dw) * 0.8, 1.0)
	if by_it:
		opened_by_it = true
		if shut_by_you and not held and angle < 0.3:
			shut_by_you = false
			_its_reopening = true


## Leaned on by a body moving at `v` (m/s) touching it at `at`: it swings
## to keep out of the way, a little ahead of the body so you don't snag.
func body_push(v: Vector3, at: Vector3) -> void:
	if held or small:
		return
	_auto = -1.0
	var r := at - global_position
	r.y = 0.0
	var r2 := maxf(r.length_squared(), 0.09)
	var tangent := swing * Vector3(r.z, 0, -r.x)
	var dw := v.dot(tangent) / r2 * 1.25
	if absf(dw) > absf(w) or signf(dw) != signf(w):
		w = lerpf(w, dw, 0.6)
	if dw > 0.05 and barred() and angle >= _limit() - 0.02:
		_tell_barred()


## Smashed open: out of your hands, flung wide, loud.
func bash() -> void:
	if held:
		held = false
		let_go.emit()
	w = MAX_W
	opened_by_it = true
	if barred():
		bar.knocked()
	HandSfx.play(self, "slam", tip() + Vector3(0, 1.0, 0), 4.0, 0.8, 7.0)
	make_noise(tip(), 14.0, "slam")


func _physics_process(delta: float) -> void:
	if held:
		var want := clampf(_push / maxf(delta, 0.001), -MAX_W, MAX_W)
		_push = 0.0
		w = lerpf(w, want, minf(delta * 22.0, 1.0))
		# your arm takes most of a shove from the far side
		w += _shove * 0.3
	elif _auto >= 0.0:
		var to := _auto - angle
		w = signf(to) * (_auto_w if _auto_w > 0.0 else (1.4 if small else 1.8))
		if absf(to) < 0.04 or (_auto > 0.0 and angle >= _limit() - 0.01):
			_auto = -1.0
			w = signf(to) * 0.3
		w += _shove
	else:
		w *= exp(-(FRICTION * (2.0 if small else 1.0)) * delta)
		w += _shove
	_shove = 0.0
	strain = maxf(strain - delta * 2.0, 0.0)
	w = clampf(w, -MAX_W, MAX_W)
	if absf(w) < 0.01:
		w = 0.0
		HandSfx.set_level(_creak, 0.0)
		return
	var next := angle + w * delta
	var hit_shut := false
	var hit_open := false
	if next <= 0.0:
		next = 0.0
		hit_shut = true
	elif next >= _limit():
		next = _limit()
		hit_open = true
	# a door never swings through you: it stops against you
	if not small and _hits_player(next):
		w = 0.0
		HandSfx.set_level(_creak, 0.0)
		return
	# nor through furniture or a wall beside it: it bumps and stops
	if not small and next > angle and _hits_world(next):
		if absf(w) > 1.2:
			HandSfx.play(self, "bump", tip() + Vector3(0, height * 0.5, 0), -6.0, 0.7, 4.0)
			make_noise(tip(), 3.0, "door")
		w = 0.0
		_auto = -1.0
		HandSfx.set_level(_creak, 0.0)
		return
	var speed := absf(w)
	if hit_shut:
		if held or _auto >= 0.0:
			shut_by_you = true
		if speed > SLAM_W:
			HandSfx.play(self, "slam", tip() + Vector3(0, height * 0.5, 0), -2.0 if small else 2.0, _pitch * (1.6 if small else 1.0), 6.0)
			make_noise(tip(), (5.0 if small else 11.0) * minf(speed / SLAM_W, 1.4), "slam")
		elif speed > 0.15:
			HandSfx.play(self, "latch", tip() + Vector3(0, height * 0.5, 0), -8.0, _pitch, 3.0)
			make_noise(tip(), 1.6, "latch")
		w = 0.0
	elif hit_open:
		if speed > 2.0:
			HandSfx.play(self, "bump", tip() + Vector3(0, height * 0.5, 0), -4.0, 0.7, 4.0)
			make_noise(tip(), 4.0, "door")
		w = -w * 0.15
		if barred() and speed > 0.3:
			# it opens a finger's width and hits the furniture
			HandSfx.play(self, "bump", tip() + Vector3(0, 1.0, 0), -2.0, 0.55, 5.0)
			make_noise(tip(), 5.0, "door")
		if barred() and (held or _auto >= 0.0):
			_tell_barred()
	if _was_shut and next > 0.0 and not hit_shut:
		HandSfx.play(self, "latch", tip() + Vector3(0, height * 0.5, 0), -12.0, _pitch * 1.1, 3.0)
	_was_shut = next <= 0.0
	angle = next
	_apply()
	# the hinges: silent eased slowly, a groan when hurried
	var level := clampf((speed - 0.35) / 2.2, 0.0, 1.0)
	if _its_reopening:
		# the door you shut, easing open: a long low groan you can hear from
		# the next room, even when it's careful
		if next >= max_open - 0.45 or held:
			_its_reopening = false
		else:
			level = maxf(level, 0.32)
	HandSfx.set_level(_creak, level, -6.0 if small else 0.0)
	_creak.pitch_scale = _pitch * (0.85 + speed * 0.06)
	_noise_t -= delta
	if level > 0.15 and _noise_t <= 0.0:
		_noise_t = 0.35
		make_noise(tip(), 1.5 + level * 5.0, "door")


## You tried to open it and it stopped against the furniture across it:
## say what your hand feels, from your side of it.
func _tell_barred() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var n := global_basis.z           # the leaf's face normal (shut)
	var you := signf((cam.global_position - global_position).dot(n))
	var it := signf((bar.global_position - global_position).dot(n))
	if you == it:
		feel("It won't open: %s is across it." % bar.label)
	else:
		feel("It opens a finger's width and stops. Blocked from the other side: something heavy.")


## Would the leaf at `next` overlap anything solid other than itself and the
## frame it hangs in (a thin slice of it, clear of the hinge and the floor)?
## Kept clear of the hinge post and the latch jamb, which the leaf sits in.
const SLICE_IN := 0.16
const SLICE_OUT := 0.1


func _hits_world(next: float) -> bool:
	if _slice == null:
		_slice = BoxShape3D.new()
		_slice.size = Vector3(width - SLICE_IN - SLICE_OUT, height - 0.25, 0.02)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _slice
	q.collision_mask = 1
	q.exclude = [leaf.get_rid()]
	var b := Basis(Vector3.UP, yaw0 + swing * next)
	q.transform = Transform3D(b, global_position + b * Vector3(SLICE_IN + (width - SLICE_IN - SLICE_OUT) * 0.5, height * 0.5, 0))
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Set dressing has no colliders (pictures, wall lamps, trim, clutter), so
## _hits_world can't see it and a leaf would swing straight through. Once
## the house is built, sweep every door as far as the world lets it and stop
## it short of the first mesh it would pass through. Returns
## [[door, angle, mesh], ...] for what it found (for the dev audit).
## A hit early in the swing (< MIN_FIT) is a misplaced prop: it's reported,
## not fitted, so the door still opens enough to walk through.
const MIN_FIT := 0.9


static func fit_to_dressing(root: Node) -> Array:
	var meshes := []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.is_visible_in_tree():
			continue
		var bb := (m.global_transform * m.get_aabb()).abs()
		if bb.size.x > 1.6 or bb.size.z > 1.6 or bb.size.y > 2.4:
			continue
		var skip := false
		var n: Node = m
		while n != null:
			if n is PhysDoor or n is Player or n is Glint or n is Mimic or n is CreatureBody:
				skip = true
				break
			n = n.get_parent()
		if not skip:
			meshes.append([m, bb])
	var found := []
	for d in doors:
		var door: PhysDoor = d
		if not is_instance_valid(door) or not door.is_inside_tree() or door.small:
			continue   # (cupboard doors: their own shelves sit right behind them)
		var near := []
		for e in meshes:
			var bb: AABB = e[1]
			var c := bb.get_center()
			if Vector2(c.x - door.global_position.x, c.z - door.global_position.z).length() < door.width + 0.2 + bb.size.length() * 0.5 \
					and bb.position.y < door.global_position.y + door.height and bb.end.y > door.global_position.y + 0.02:
				near.append(e)
		if near.is_empty():
			continue
		var a := 0.04
		var hit_at := -1.0
		var hit_m: Node = null
		while a <= door.max_open + 0.001 and hit_at < 0.0:
			if door._hits_world(a):
				break
			var b := Basis(Vector3.UP, door.yaw0 + door.swing * a)
			for e in near:
				var bb: AABB = e[1]
				for xi in range(1, 11):
					for yi in range(1, 12):
						for z in [-0.025, 0.025]:
							if hit_at < 0.0 and bb.has_point(door.global_position + b * Vector3(door.width * xi / 10.0, door.height * yi / 12.0, z)):
								hit_at = a
								hit_m = e[0]
			a += 0.03
		if hit_at > 0.0:
			found.append([door, hit_at, hit_m])
			if hit_at >= MIN_FIT:
				door.max_open = minf(door.max_open, hit_at - 0.06)
				if door.angle > door.max_open:
					door.angle = door.max_open
					door._apply()
			elif OS.is_debug_build():
				push_warning("PhysDoor at %s swings through %s at %.2f rad: move it" % [door.global_position, hit_m.get_path(), hit_at])
	return found


## Hung ajar or open into something: ease it back until it's clear.
func _settle_start() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var moved := false
	while angle > 0.0 and _hits_world(angle):
		angle = maxf(angle - 0.05, 0.0)
		moved = true
	if moved:
		angle = maxf(angle - 0.03, 0.0)
		_apply()


func _hits_player(next: float) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = 4
	var b := Basis(Vector3.UP, yaw0 + swing * next)
	q.transform = Transform3D(b, global_position + b * Vector3(width * 0.5, height * 0.5, 0))
	q.margin = 0.02
	return not space.intersect_shape(q, 1).is_empty()


## Is a door in the way of a walk from `a` to `b` (flat)? The nearest one
## that blocks, or null. Doors swung wide are out of the way.
static func blocking(a: Vector3, b: Vector3) -> PhysDoor:
	var best: PhysDoor = null
	var best_d := INF
	for d in doors:
		if d.small or not d.is_inside_tree() or d.angle > d.max_open - 0.35:
			continue
		var h: Vector3 = d.global_position
		if absf(h.y - a.y) > 1.5:
			continue
		var t: Vector3 = d.tip()
		if _segments_cross(Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(h.x, h.z), Vector2(t.x, t.z)):
			var dd := a.distance_to((h + t) * 0.5)
			if dd < best_d:
				best_d = dd
				best = d
	return best


static func _segments_cross(p1: Vector2, p2: Vector2, q1: Vector2, q2: Vector2) -> bool:
	var r := p2 - p1
	var s := q2 - q1
	var den := r.cross(s)
	if absf(den) < 1e-6:
		return false
	var t := (q1 - p1).cross(s) / den
	var u := (q1 - p1).cross(r) / den
	return t >= 0.0 and t <= 1.0 and u >= -0.05 and u <= 1.05
