class_name Ch1Calm
extends RefCounted
## Chapter 1's quiet opening (Ethan, 2026-12-14): you arrive, the front door
## stands open, nobody is home. The power is on but every light is off, and
## each room has a wall switch by its door. Flicking them on is the first
## thing you do, and it makes the house feel safe. Only once you've lived
## there a while does the storm startle you (thunder, a slam overhead), the
## gate shuts, and the power goes. Until then nothing in the house asks to
## be solved: the puzzle things are inert (Ch1Story.blocked asks PRE_BLOCK).
##
## State lives in chapter.flags: `calm` (this playthrough uses switches),
## `lit` (indices into info.lights that are switched on), `startled`.

## Interactables that belong to the puzzle chain: dead to the eye until the
## startle, no prompt and no glint.
const PRE_BLOCK := ["chairs", "bureau", "phone", "clock", "clock_key", "calendar", "polaroid_1",
	"likeness_dining", "casey_desk", "sitter_letter", "albums", "trunk", "pegboard", "hammer",
	"potting_bench", "winch", "fuel_can", "gh_ring", "spade",
	"generator", "breaker", "panel", "steel_door", "foot_door", "pantry_shelves"]

## The locked doors (garage, roll-up, barn) are NOT in that list: Puppet Combo shows you
## the obstacle long before the tool (Nun Massacre's barbed-wire pit, the glass door), so
## they are examinable from the start and only say what is wrong. Ch1Story.use keeps them
## shut until the startle.
const SHOW_LOCKED := ["garage_door", "rollup_door", "barn_door"]

## Hand-found chain items, set aside until the startle.
const PRE_TAKE := ["cellar_key", "sketch", "stubs", "money_note", "spark_plug"]
## True while a new game's pickups are being built (the quiet opening is on).
static var gating := true

## How long you must have been indoors before the storm may start.
const MIN_INDOORS := 100.0       # with most rooms lit
const MAX_INDOORS := 240.0       # whatever you're doing
const UPSTAIRS_AFTER := 60.0     # having been upstairs
const LIT_ENOUGH := 4            # lights on for "the house feels safe"

var c: Node
var info: Dictionary
var switches: Array = []        # {light index, pos, id}
var _t := 0.0                   # seconds indoors, before the startle
var _sched := false


func setup(chapter: Node) -> void:
	c = chapter
	info = c.info
	var f: Dictionary = c.flags
	f["calm"] = true
	if not f.has("lit"):
		f["lit"] = []
	_place_switches()
	apply()
	# the chain's things stay set aside until the startle; saves past it skip this
	if f.get("startled", false) or not f.get("calm", false):
		release()


var f: Dictionary:
	get: return c.flags


## Every house light starts off; the ones in `lit` are on. Lights without a
## switch (nowhere to put one) stay on, so nothing is ever stuck dark.
func apply() -> void:
	var lit: Array = f.get("lit", [])
	for i in info.lights.size():
		var n: Node3D = info.lights[i].node
		n.visible = lit.has(i)     # Ethan 2026-12-16: every light starts off, no exceptions
	# the yard stays dark too: it is absolutely night (the generator brings them)
	if not f.get("gen_on", false):
		for l in info.yard_lights:
			l.node.visible = false


## Whether a house light node is meant to be on (the power flicker asks).
func wants_on(node: Node3D) -> bool:
	if not f.get("calm", false):
		return true
	var lit: Array = f.get("lit", [])
	for s in switches:
		if info.lights[s.light].node == node:
			return lit.has(s.light)
	return false


func lit_count() -> int:
	return (f.get("lit", []) as Array).size()


func is_switch(id: String) -> bool:
	return id.begins_with("sw_")


## Press a wall switch. Returns true (always ours).
func use(id: String) -> bool:
	var i := int(id.substr(3))
	var s = null
	for x in switches:
		if x.light == i:
			s = x
	if s == null:
		return true
	c._play(c.snd.click, -4.0, s.pos)
	var power: bool = not f.get("power_cut", false) or f.get("gen_on", false)
	if not power:
		return true    # dead: the click does nothing
	var lit: Array = f.get("lit", [])
	if lit.has(i):
		lit.erase(i)
	else:
		lit.append(i)
	f["lit"] = lit
	var n: Node3D = info.lights[i].node
	n.visible = lit.has(i)
	return true


## Called every frame by the story while the startle hasn't happened.
## Returns true on the frame the startle should begin.
func tick(delta: float, p: Vector3) -> bool:
	if f.get("startled", false) or f.get("power_cut", false):
		return false
	if not c._indoors():
		return false
	_t += delta
	if _t > MAX_INDOORS:
		return true
	if p.y > 2.0 and _t > UPSTAIRS_AFTER and lit_count() >= 2:
		return true
	return _t > MIN_INDOORS and lit_count() >= LIT_ENOUGH


## Indoor seconds so far (the little house sounds key off this).
func indoors_time() -> float:
	return _t


# ------------------------------------------------------------ switches

## A plate on the wall inside each room, just beside its first door. Rooms
## and doorways come from the farm's own data, so a moved wall moves the
## switch with it.
func _place_switches() -> void:
	var used := {}      # room id -> lights already given a switch in it
	for i in info.lights.size():
		var n: Node3D = info.lights[i].node
		var q: Vector3 = n.global_position
		var room = null
		for r in info.rooms:
			var rect: Rect2 = r.rect
			if rect.has_point(Vector2(q.x, q.z)) and q.y > r.y0 - 0.1 and q.y < r.y1 + 0.1:
				room = r
				break
		if room == null:
			continue
		var spots := _wall_spots(room)
		var k: int = used.get(room.id, 0)
		if spots.is_empty():
			continue
		used[room.id] = k + 1
		var sp: Dictionary = spots[k % spots.size()]
		var pos: Vector3 = sp.pos
		var id := "sw_%d" % i
		switches.append({"light": i, "pos": pos, "id": id})
		var face := Vector3(0.02, 0.11, 0.07) if sp.axis == "z" else Vector3(0.07, 0.11, 0.02)
		Props.box(c.world, face, pos, Props.mat("white"))
		info.inter.append({"id": id, "pos": pos, "r": 1.7, "prompt": "Light switch"})


## Candidate switch spots in a room: beside each doorway cut in the room's
## own walls, on the room side, 1.2 m up.
func _wall_spots(room: Dictionary) -> Array:
	var rect: Rect2 = room.rect
	var out: Array = []
	for dw in info.doorways:
		if absf(dw.y0 - room.y0) > 0.2:
			continue
		var wc: float = dw.c
		var ctr: float = dw.centre
		var half: float = dw.width * 0.5
		# which edge of the room is this wall? axis "z": wall at x = c, runs along z
		var inside := 0.0     # unit step into the room, across the wall
		var span := Vector2.ZERO
		if dw.axis == "z":
			span = Vector2(rect.position.y, rect.end.y)
			if absf(wc - rect.position.x) < 0.15:
				inside = 1.0
			elif absf(wc - rect.end.x) < 0.15:
				inside = -1.0
		else:
			span = Vector2(rect.position.x, rect.end.x)
			if absf(wc - rect.position.y) < 0.15:
				inside = 1.0
			elif absf(wc - rect.end.y) < 0.15:
				inside = -1.0
		if inside == 0.0 or ctr < span.x or ctr > span.y:
			continue
		# beside the door, whichever side has room for the plate
		var along := ctr + half + 0.3
		if along > span.y - 0.3:
			along = ctr - half - 0.3
		if along < span.x + 0.3:
			continue
		var off := 0.11 * inside
		var pos := Vector3(wc + off, room.y0 + 1.2, along) if dw.axis == "z" else Vector3(along, room.y0 + 1.2, wc + off)
		out.append({"pos": pos, "axis": dw.axis})
	return out


## Bring the set-aside things back (the startle, or a save past it).
func release() -> void:
	for n in c.get_tree().get_nodes_in_group("calm_gated"):
		if is_instance_valid(n):
			n.set_gated(false)
			n.remove_from_group("calm_gated")
	gating = false


## The fake-out: the lights drop, lightning shows something standing in the
## room with you, the lights come back and there is nothing. Only if there is a
## clear spot in front of you; else it is the thunder and the slam alone.
func fakeout() -> void:
	var eye: Vector3 = c.player.camera.global_position
	if eye.y > 2.0 or eye.y < 0.0:
		return
	var fwd: Vector3 = c.player.forward()
	var spot := Vector3.INF
	for cand in [Vector3(0, 0, -10.3), Vector3(0, 0, -1.6), Vector3(3.9, 0, -2.5), Vector3(-3.6, 0, -3.0), Vector3(-3.0, 0, -9.0)]:
		var at: Vector3 = cand + Vector3(0, 1.0, 0)
		var to: Vector3 = at - eye
		var d := to.length()
		if d < 2.5 or d > 9.5 or fwd.dot(to / d) < 0.55:
			continue
		if c._walled_off(eye, at, d):
			continue
		spot = cand
		break
	if spot == Vector3.INF:
		return
	var body := CreatureBody.new()
	c.world.add_child(body)
	body.global_position = spot
	body.rotation.y = atan2(eye.x - spot.x, eye.z - spot.z)
	body.set_skin(Poses.skin("lamp"))
	body.set_flesh_mix(1.0)
	body.apply(Poses.stand(0.0))
	body.visible = false
	var tw := c.create_tween()
	tw.tween_callback(func(): for l in info.lights: l.node.visible = false)
	tw.tween_interval(0.12)
	tw.tween_callback(func(): body.visible = true)
	tw.tween_interval(0.35)
	tw.tween_callback(func(): body.queue_free(); apply())
