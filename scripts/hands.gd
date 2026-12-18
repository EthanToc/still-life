class_name Hands
extends Node
## Your hands, Amnesia-style. Look at something you can take hold of (a
## door, a drawer, a cupboard, a coat pocket, a jar) and hold the left mouse
## button: while you hold on, the mouse moves your hand instead of your eyes
## (pull back to open toward you, push away, sweep sideways). Let go to let
## go. Right click throws what you're carrying. E does a quick, rougher
## version of the same thing (louder: you're hurrying).
##
## The player script routes the mouse here (`player.hands`). Everything you
## move makes noise through `noise` (pos, reach, kind), the same events the
## creature hears your footsteps by.

const REACH := 2.1         # how far your eyes look for something to take hold of (the floor, from standing)
## How far your hand gets from your shoulder (FPArms' arm, palm and fingers):
## only what it can really reach can be taken hold of.
const ARM := 0.8
const SHOULDER := Vector3(-0.19, -0.27, 0.08)   # the left one, from your eyes, turned with your body (not your head)
const MOUSE := 0.0024        # metres of hand travel per pixel of mouse
const MASK := 1 | 2 | Grabbable.LAYER_GRAB | 32   # 32: broken windows (hand only)

var player: Player
var focus: Grabbable = null
var focus_mimic: Node = null     # a "coat" that is not a coat
var held: Grabbable = null
var tool := ""                  # what Chapter.equipped has in your hand (FPArms shows it)
var noise := Callable()
## (mimic): you put your hand on it. The game decides what happens.
var touched := Callable()
## (text): first-time hint, shown once per kind of thing
var hint := Callable()
var _hinted := {}
## Dev scripts drive the hand without a real mouse button held.
var sim := false


func _init(p: Player) -> void:
	player = p
	p.hands = self


func _ready() -> void:
	# the arms you see doing it (and the flashlight in your other hand)
	FPArms.new().setup(player, self)


func holding() -> bool:
	return held != null


## The mouse belongs to the hand, not the eyes, right now.
func steals_look() -> bool:
	return held != null and not held.looks_while_held


## Something important you're looking at but can't reach (yet): a line
## telling you it matters ("Something glints in the nest"). Colliders carry a
## "notice" meta: a String, or an object with notice() -> String ("" = none).
const NOTICE_RANGE := 9.0
var notice := ""


func _look_notice() -> void:
	notice = ""
	var cam := player.camera
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * NOTICE_RANGE, MASK)
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not (hit.collider as Object).has_meta("notice"):
		return
	var n = hit.collider.get_meta("notice")
	if n is String:
		notice = n
	elif is_instance_valid(n) and n.has_method("notice"):
		notice = n.notice()


func prompt_text() -> String:
	if held != null:
		return ""
	if focus_mimic != null:
		return "Search the coat"
	if focus != null:
		return focus.prompt()
	return ""


## Ethan (2026-12-08): anything you can use works with E or a click. A quick
## tap of the left button does what E does (swing the door, slide the
## drawer, take, rummage); holding on and moving the mouse is the slow,
## quiet hand. A tapped (or E'd) carryable stays in your hand until you
## click again.
const TAP_MS := 260
const TAP_PX := 14.0
var _press_ms := 0
var _travel := 0.0
var _sticky := false


func press() -> bool:
	_press_ms = Time.get_ticks_msec()
	_travel = 0.0
	if held is SafeDial and _sticky:
		held.click_in()    # at the lock: this click takes hold of a wheel
		return true
	if held != null and _sticky:
		release()          # put the carried thing down
		return true
	if focus_mimic != null:
		if touched.is_valid():
			touched.call(focus_mimic)
		return true
	if focus == null or not is_instance_valid(focus):
		return false
	held = focus
	held.noise = noise
	held.grab(_aim_point(), player.camera)
	if not held.let_go.is_connected(_on_let_go):
		held.let_go.connect(_on_let_go)
	_first_hint(held)
	if not is_instance_valid(held) or held.is_queued_for_deletion():
		held = null
	elif held is SafeDial and not (held as SafeDial).open:
		_sticky = true     # a click puts you at the lock until E or right click
	return true


## The left button comes up.
func click_up() -> void:
	if held == null or not is_instance_valid(held) or _sticky:
		return
	var tap := Time.get_ticks_msec() - _press_ms < TAP_MS and _travel < TAP_PX
	if tap and held is Carry:
		_sticky = true     # stays in your hand: click again to put it down
		return
	var g := held
	var still := g.held
	release()
	if tap and still and is_instance_valid(g) and not g.is_queued_for_deletion():
		g.noise = noise
		g.quick(player.camera)


func release() -> void:
	if held != null and is_instance_valid(held):
		held.release()
	held = null
	_sticky = false


func throw() -> bool:
	if held is SafeDial:
		release()          # right click steps back from the lock
		return true
	if held is Carry:
		var c: Carry = held
		held = null
		_sticky = false
		c.throw(player.camera)
		return true
	return false


func quick() -> bool:
	if held != null and _sticky:
		release()          # E again puts it down
		return true
	if held != null:
		return false
	if focus is Carry and is_instance_valid(focus):
		press()
		_sticky = true
		return true
	if focus_mimic != null:
		if touched.is_valid():
			touched.call(focus_mimic)
		return true
	if focus == null or not is_instance_valid(focus):
		return false
	focus.noise = noise
	focus.quick(player.camera)
	_first_hint(focus)
	return true


func drag_mouse(rel: Vector2) -> void:
	if held == null or not is_instance_valid(held):
		held = null
		return
	_travel += rel.length()
	var cam := player.camera
	var right := cam.global_transform.basis.x
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	right.y = 0.0
	right = right.normalized()
	held.drag((right * rel.x - fwd * rel.y) * MOUSE, cam)


func _on_let_go() -> void:
	held = null
	_sticky = false
	player.shake = maxf(player.shake, 0.6)


func _first_hint(g: Grabbable) -> void:
	if not hint.is_valid():
		return
	var k := "carry" if g is Carry else ("pocket" if g is Pocket else ("door" if g is PhysDoor else ("drawer" if g is PhysDrawer else "")))
	if k == "" or _hinted.has(k):
		return
	_hinted[k] = true
	match k:
		"door":
			hint.call("Hold left button, move mouse: pull or push.")
		"drawer":
			hint.call("Hold left button, pull back.")
		"pocket":
			hint.call("Hold left button, move mouse.")
		"carry":
			hint.call("Right click: throw.")


func _aim_point() -> Vector3:
	var cam := player.camera
	var from := cam.global_position
	var to := from - cam.global_transform.basis.z * REACH
	var q := PhysicsRayQueryParameters3D.create(from, to, MASK)
	q.exclude = [player.get_rid()]
	var h := player.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position if not h.is_empty() else to


func _physics_process(_delta: float) -> void:
	if held != null:
		if not is_instance_valid(held):
			held = null
		elif not player.enabled or (not _sticky and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_action_pressed("grab") and not DisplayServer.get_name() == "headless" and not sim):
			release()
		elif not held.held:
			held = null
			_sticky = false
		elif not (held is Carry) and not in_reach(held.hand_point(), 0.5 if (held is PhysDoor and not held.small) else (SMALL_SLACK if held is Pickup else 0.25)):
			# walked off, or it pulled away from you (a carried thing is in
			# your hand wherever you look, even straight up to throw)
			release()
		elif held is PhysDoor and not held.small:
			# your hand goes where you go: walk into it to push it open, back
			# off to pull it after you (the door weighs next to nothing)
			var v: Vector3 = player.velocity
			held.drag(Vector3(v.x, 0.0, v.z) * _delta, player.camera)
		return
	focus = null
	focus_mimic = null
	if not player.enabled or (player.hidden != "" and not player.walk_in):
		return
	_look_for()
	# a door is one thing you can take anywhere you look at it, as long as
	# some of it is within your arm (the hand goes to a part that is)
	if (focus != null or focus_mimic != null) and not in_reach(_focus_at, _slack_for(focus)):
		focus = null
		focus_mimic = null
	if focus == null and focus_mimic == null:
		_look_notice()
	else:
		notice = ""


## Within your arm's reach (plus `slack`), from your left shoulder.
## (Ethan 2026-12-17: take things off the floor standing, just by looking at
## them.) Looking down you stoop: the shoulder drops and comes forward as
## you bend, and small things (a pickup, a carryable) get a little extra.
const SMALL_SLACK := 0.4


func _slack_for(g) -> float:
	if g is PhysDoor and not g.small:
		return 0.45
	if g is Pickup or g is Carry:
		return SMALL_SLACK
	return 0.0


func stoop() -> float:
	return clampf((-player.pitch - 0.35) / 0.9, 0.0, 1.0)


func in_reach(p: Vector3, slack := 0.0) -> bool:
	return p.distance_to(shoulder(SHOULDER)) <= ARM + slack


## Where a shoulder is (offset from the eyes): it turns with your body, not
## with your head, so looking down doesn't bring it closer to the floor.
func shoulder(off: Vector3) -> Vector3:
	var s := stoop() if off.x < 0.0 else 0.0   # only the left (reaching) arm bends; the torch arm stays put
	var fwd := -player.global_transform.basis.z
	return player.camera.global_position + player.global_transform.basis * off + Vector3(0, -0.7 * s, 0) + fwd * 0.3 * s


var _focus_at := Vector3.ZERO


func _look_for() -> void:
	var cam := player.camera
	var from := cam.global_position
	var to := from - cam.global_transform.basis.z * REACH
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, MASK)
	q.exclude = [player.get_rid()]
	var h := space.intersect_ray(q)
	var hit_d := INF if h.is_empty() else from.distance_to(h.position)
	if not h.is_empty():
		var g = _grab_of(h.collider)
		if g != null:
			focus = g
			_focus_at = h.position
			# something small just inside an open drawer wins over the drawer
			if not (g is Pickup):
				var q3 := PhysicsRayQueryParameters3D.create(from, to, Grabbable.LAYER_GRAB)
				q3.exclude = [h.rid]
				var h3 := space.intersect_ray(q3)
				if not h3.is_empty() and from.distance_to(h3.position) < hit_d + 0.1:
					var g3 = _grab_of(h3.collider)
					if g3 is Pickup:
						focus = g3
						_focus_at = h3.position
			return
		var m := _mimic_of(h.collider)
		if m != null:
			focus_mimic = m
			_focus_at = h.position
			return
	# small things just behind a cupboard face or a shelf lip: forgive a few cm
	var q2 := PhysicsRayQueryParameters3D.create(from, to, Grabbable.LAYER_GRAB)
	var h2 := space.intersect_ray(q2)
	if not h2.is_empty() and from.distance_to(h2.position) < hit_d + 0.12:
		focus = _grab_of(h2.collider)
		_focus_at = h2.position


static func _grab_of(o) -> Grabbable:
	if o is Object and o.has_meta("grab"):
		var g = o.get_meta("grab")
		if is_instance_valid(g):
			return g
	return null


## A disguise you can put your hand on: only the coat rack has pockets to
## search, so only it invites a touch. Real coat racks have Pockets too.
static func _mimic_of(o) -> Node:
	var n: Node = o
	while n != null:
		if n is Mimic:
			var mm: Mimic = n
			return mm if mm.state == Mimic.State.HIDING and mm.kind == "coat_rack" else null
		n = n.get_parent()
	return null
