class_name FarmHunt
extends Node3D
## The creature loose on the farm in chapter 1, house and yard alike. It runs
## the night demo's Mimic (Beehave tree, senses, learning brain, hunts,
## chases); this node is the "game" it asks about the world, built from the
## farm's nav graph (every floor, shortcuts as you open them), its spots
## (a free place beside each real lamp, plant, chair... plus corners and
## door edges) and its hiding places (the wardrobes you walk into).
##
## It turns up after the lamp reveal (Ch1Story), once the hall's second
## lamp has bolted. Caught = the grab scare, then back to your last journal
## entry or checkpoint.
##
## Fair, learnable, scary (pacing doc, /still-life-pacing.md):
## - every sound it makes comes from where it really is; it calls before a
##   hunt; it breathes (and one finger shadow shows) while disguised
## - the Director keeps a guaranteed quiet after every peak, and after a
##   catch you come back to a breather; three catches in five minutes or eight
##   minutes without progress and it eases off (slower to move, slower to
##   strike, more forgiving up close)
##
## Playtest tools: F11 = the overlay (its state, what it sees and hears, the
## tension director); Shift+F11 = see it through walls; F12 = switch it off
## and on. Every change of state goes to user://creature_log.txt.
## `-- --nohunt` leaves it out; `-- --hunt` lets it in at once.

const PLAYING := 1
const CAUGHT := 2
const SEE_RANGE := 22.0
const SEE_HALF_ANGLE := 27.0
const WALL_CUT := 0.4
const ARRIVE_DIST := 14.0     # it first turns up at least this far from you
const ARRIVE_AFTER := 25.0    # seconds of quiet after the reveal before it's loose
const HUNT_EVERY := 140.0   # Ethan 2026-12-12: more aggressive (was 300 s); the rest is stalking, noise, flee and lost-you triggers
const HUNT_LENGTH := 38.0
const FLOORS := [Farm.CELLAR, 0.0, Farm.UP, Farm.ATTIC]
const LOG_PATH := "user://creature_log.txt"
# Lost you (Ethan's playtest, 2026-12-08: too easy to stay away from it).
# Further than FAR_DIST from you for FAR_AFTER seconds with no sight or sound
# of you, and the director (like Alien: Isolation's) tells it roughly where
# you are, and it goes there: out of sight, fast, by its own ways if they're
# quicker (Farm._creature_ways). Never in a breather, slower and further
# off when it's easing.
const FAR_DIST := 13.0
const FAR_AFTER := 18.0
const FAR_AFTER_EASED := 32.0
const RELOCATE_NEAR := 6.0     # it folds up at least this far from you (8 when easing)
const RELOCATE_FAR := 12.0

## Catches this session (msec), kept across the reload a catch causes.
static var deaths: Array = []

var c                      # the chapter
var info: Dictionary
var state := 0
var player: Player
var hud = self             # Mimic calls hud.say
var router = self          # Director asks router.route(pos): can you hear that spot?
var snd := {}
var spots: Array = []
var spot_owner := {}
var rooms: Array = []      # house rooms and outbuildings {id, rect, y, y1}, then yard zones
var hides: Array = []
var _door_pts: Array = []   # nav points that sit in doorways
var belief: FarmBelief      # where it thinks you are (learned habits, sounds, what it has searched)
var mimics: Array = []
var brain := Brain.new()
var director: Director
var hatch_amb: HatchAmbush     # the creature lying in wait under a trapdoor
var windows := WindowWays.new()  # the ground-floor panes: smashed through in a chase, crawled through once broken
var _windows_built := false
var fx := {"breaker": Vector3.ZERO, "porch": Vector3.ZERO}
var astar := RunStar.new()
var runs: Array = []       # its own ways (Farm._creature_ways), with a/b as nav ids
var last_runs: Array = []  # the runs in the last path_between: [entry index, exit index, run]
## The last path_between couldn't reach its goal (a shut door, a wall: the
## garage from the yard while it's locked). The path it gave stops at the
## nearest point it CAN reach, on its own side; it never walks the last leg
## through the wall (Ethan saw it walk into the garage through the wall,
## 2026-12-16). Mimic skips spots it can't reach.
var last_unreachable := false
var far_t := 0.0           # seconds it has been far from you with no sight or sound of you
var _reloc_cd := 0.0
var _hunt_far := false     # this hunt started with it a long way off you
var nav_pos := {}
var multi_floor := true    # Mimic: waypoints carry their floor's height
var night := 0
var agitation := 1.25
var move_interval := 8.0
var bursts := 2          # overcharge flashes left (torch has no battery; the cooldown is the cost)
const BURST_HALF_ANGLE := 42.0
const BURST_RANGE := 9.0
var charge_time := 1.8
var close_grace := 1.1
var pounce_range := 2.0
var touch_range := 1.0
## Switch errands (Ethan 2026-12-16: the creature turns your wall switches off):
## only while the house has power and you have lit a room. No breaker errands.
var power_on: bool:
	get:
		var st = c.get("story")
		if st == null or st.calm == null or not c.flags.get("reveal_done", false):
			return false
		var live: bool = not c.flags.get("power_cut", false) or c.flags.get("gen_on", false)
		return live and st.calm.lit_count() > 0
var max_hop := 7.0         # cover is further apart outdoors than in the old house
var watch_cd := 40.0
var anger := 0.0
var stinger: Stinger
var hunt_cd := 35.0
var since_hunt := 0.0
var sounds: Array = []
var last_heard := Vector3.ZERO
var last_heard_kind := ""
var suspicion := {}
var raining := false       # set by Rain: it hears less, you hear it less
var flash := 0.0           # lightning: for a moment everything outside is lit
var _ray := PhysicsRayQueryParameters3D.new()
var _grass: Array = []
var _gated: Array = []     # [id_a, id_b, gate, oneway, connected]
var _gate_t := 0.0
var _yaw_hist := []
var _turn_cd := 0.0
var _armed := false
var god := false          # dev (creature test menu): grabs happen but don't end the run
## What happened this load, for the playtest log and the bot runs (tools/botruns.sh)
var stats := {"catches": [], "chases": 0, "hunts": 0}
var _god_cd := 0.0
var _arrive_t := -1.0
var _ease_t := 0.0
var _easing := false
var _overlay: Label
var _xray: MeshInstance3D
var _last_line := ""
var _log: FileAccess
var _clock := 0.0


## The nav graph, with a cost per link: its own ways cost the time they take.
class RunStar extends AStar3D:
	var cost := {}

	func _compute_cost(a: int, b: int) -> float:
		var k := Vector2i(mini(a, b), maxi(a, b))
		if cost.has(k):
			return cost[k]
		return get_point_position(a).distance_to(get_point_position(b))

	func _estimate_cost(a: int, b: int) -> float:
		return get_point_position(a).distance_to(get_point_position(b)) * 0.4


func setup(chapter) -> void:
	c = chapter
	info = c.info
	player = c.player
	stinger = Stinger.new()
	stinger.setup(self)
	add_child(stinger)
	snd = {
		"growl": Sfx.recorded("growl", Sfx.growl()), "creak": Sfx.recorded("creak", Sfx.creak()),
		"shift": Sfx.recorded("shift", Sfx.shift()), "shriek": Sfx.recorded("shriek", Sfx.shriek()),
		"click": Sfx.click(), "step": Sfx.recorded("step", Sfx.step()), "hiss": Sfx.recorded("hiss", Sfx.hiss()),
		"call": Sfx.recorded("call", Sfx.hunt_call()), "cloth": Sfx.recorded("cloth", Sfx.cloth(), "house"),
		"gasp": Sfx.recorded("gasp", Sfx.gasp(), "player"), "breath": Sfx.recorded("breath", Sfx.hiss()),
		"nails": Sfx.recorded("nails", Sfx.scrape()), "drag": Sfx.recorded("drag", Sfx.scrape()),
		"brush": Sfx.recorded("cloth", Sfx.cloth(), "house"),
	}
	_grass = info.get("grass", [])
	fx.porch = info.get("porch", Vector3.ZERO)
	_build_nav()
	for name in info.nav.points:
		var dp: Vector3 = info.nav.points[name]
		if str(name).ends_with("door") and absf(dp.y - Farm.CRAWL_Y) > 0.05:
			_door_pts.append(dp)
	for r in info.rooms:
		if r.id != "crawlspace":
			rooms.append({"id": r.id, "rect": r.rect, "y": r.y0, "y1": r.y1, "lit": false})
	for name in info.nav.points:
		var p: Vector3 = info.nav.points[name]
		if absf(p.y) < 0.1 and _farm_room(p) == null:
			rooms.append({"id": "yard_" + name, "rect": Rect2(p.x - 2.5, p.z - 2.5, 5.0, 5.0), "y": 0.0, "y1": 3.0, "lit": false, "yard": true})
	for s in info.spots:
		if s.room != "crawlspace":
			spots.append(s)
	for h in info.hides:
		if h.room in ["yard", "woodshed", "coop"]:
			hides.append({"id": h.id, "room": h.room, "pos": h.pos, "check": h.pos})
	# the wardrobes and closets you shut yourself in: it can run a hand
	# over them, ease a door and reach in (Mimic._start_probe)
	for hw in Hideaway.all:
		var rr = room_at(hw.check_point())
		hides.append({"id": hw.id, "room": rr.id if rr != null else "", "pos": hw.check_point(),
			"check": hw.check_point(), "feel": hw.feel_point(), "feel_n": hw.feel_normal()})
	belief = FarmBelief.new()
	belief.setup(self)
	player.made_sound.connect(make_sound)
	player.burst_requested.connect(burst)
	hatch_amb = HatchAmbush.new()
	add_child(hatch_amb)
	hatch_amb.setup(self)
	director = Director.new()
	add_child(director)
	director.setup(self)
	# caught a moment ago? You come back to a breather, and if it keeps
	# happening it eases off
	var now := Time.get_ticks_msec()
	for t in deaths:
		director._deaths.append(-(now - int(t)) / 1000.0)
	if not deaths.is_empty() and now - int(deaths.back()) < 180000:
		director.force_relax()
	_log = FileAccess.open(LOG_PATH, FileAccess.READ_WRITE if FileAccess.file_exists(LOG_PATH) else FileAccess.WRITE)
	if _log != null:
		_log.seek_end()
		_log.store_line("--- chapter loaded %s (catches this session: %d)" % [Time.get_datetime_string_from_system(), deaths.size()])
	_make_overlay()
	var dbg: Node = load("res://scripts/creature_debug.gd").new()
	add_child(dbg)
	dbg.setup(self)
	state = PLAYING


func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func say(text: String, secs := 2.5) -> void:
	c.ui.say(text, secs)


func in_grass(p: Vector3) -> bool:
	for r in _grass:
		if (r as Rect2).has_point(Vector2(p.x, p.z)):
			return true
	return false


# ------------------------------------------------------------ the map

func _build_nav() -> void:
	var prone: Array = info.nav.get("crawl", [])
	var ids := {}
	for name in info.nav.points:
		var p: Vector3 = info.nav.points[name]
		if name in prone or absf(p.y - Farm.CRAWL_Y) < 0.05:
			continue   # prone under the floor: not for this body yet
		var id := ids.size()
		ids[name] = id
		astar.add_point(id, p)
		nav_pos[id] = p
	var ways: Array = info.nav.get("oneway", [])
	for l in info.nav.links:
		if not (ids.has(l[0]) and ids.has(l[1])):
			continue
		var a: int = ids[l[0]]
		var b: int = ids[l[1]]
		var one := false
		for o in ways:
			if (o[0] == l[0] and o[1] == l[1]) or (o[0] == l[1] and o[1] == l[0]):
				one = true
				a = ids[o[0]]
				b = ids[o[1]]
		var gate: String = l[2] if l.size() > 2 else ""
		if gate == "":
			astar.connect_points(a, b, not one)
		else:
			_gated.append([a, b, gate, one, false])
	# a one-way drop that isn't among the links (the chutes)
	for o in ways:
		if ids.has(o[0]) and ids.has(o[1]) and not astar.are_points_connected(ids[o[0]], ids[o[1]], false):
			var listed := false
			for l in info.nav.links:
				if (l[0] == o[0] and l[1] == o[1]) or (l[0] == o[1] and l[1] == o[0]):
					listed = true
			if not listed:
				astar.connect_points(ids[o[0]], ids[o[1]], false)
	# its own ways: joined only while it plans a route that may use them
	for r in info.nav.get("runs", []):
		if not (ids.has(r.a) and ids.has(r.b)):
			continue
		var run: Dictionary = r.duplicate()
		run.ia = ids[r.a]
		run.ib = ids[r.b]
		var pts: Array = [info.nav.points[r.a]] + r.pts + [info.nav.points[r.b]]
		var l := 0.0
		for k in range(1, pts.size()):
			l += (pts[k] as Vector3).distance_to(pts[k - 1])
		run.length = l
		# what it costs, in metres of careful walking (Mimic.SNEAK_SPEED)
		astar.cost[Vector2i(mini(run.ia, run.ib), maxi(run.ia, run.ib))] = l * Mimic.SNEAK_SPEED / float(r.speed) + 2.0
		runs.append(run)
	_refresh_gates()


## Shortcuts work for it once you've opened them (chapter flags open_<gate>).
func _refresh_gates() -> void:
	for g in _gated:
		var open: bool = c.flags.get("open_" + g[2], false)
		if open != g[4]:
			g[4] = open
			if open:
				astar.connect_points(g[0], g[1], not g[3])
			else:
				astar.disconnect_points(g[0], g[1], not g[3])


func _farm_room(p: Vector3):
	for r in info.rooms:
		if r.id != "crawlspace" and (r.rect as Rect2).has_point(Vector2(p.x, p.z)) and p.y > r.y0 - 0.5 and p.y < r.y1:
			return r
	return null


## The room it (or you) is in: a house room or outbuilding, else the yard
## zone round the nearest yard waypoint.
func room_at(p: Vector3):
	var best = null
	var best_d := 6.0
	for r in rooms:
		if r.has("yard"):
			if absf(p.y) > 1.0:
				continue
			var cc := (r.rect as Rect2).get_center()
			var d := flat_dist(p, Vector3(cc.x, 0, cc.y))
			if d < best_d:
				best_d = d
				best = r
		elif (r.rect as Rect2).has_point(Vector2(p.x, p.z)) and p.y > r.y - 0.5 and p.y < r.y1:
			return r
	return best


func _floor_of(p: Vector3) -> float:
	var best := 0.0
	for f in FLOORS:
		if absf(p.y - f) < absf(p.y - best):
			best = f
	return best


func room_lit(r) -> bool:
	if r == null:
		return false
	var cc := (r.rect as Rect2).get_center()
	return _lit_at(Vector3(cc.x, r.y + 1.4, cc.y))


func lit_rooms() -> Array:
	var out: Array = []
	var st = c.get("story")
	if st == null or st.calm == null:
		return out
	var lit: Array = c.flags.get("lit", [])
	for s in st.calm.switches:
		if not lit.has(s.light):
			continue
		var r = room_at(s.pos - Vector3(0, 0.3, 0))
		if r != null and not out.has(r):
			r["switch"] = s.pos
			out.append(r)
	return out


## It flicks off every lit switch in the room (a click you can hear).
func cut_room_light(r) -> void:
	var st = c.get("story")
	if st == null or st.calm == null or r == null:
		return
	var lit: Array = (c.flags.get("lit", []) as Array).duplicate()
	for s in st.calm.switches:
		if lit.has(s.light) and room_at(s.pos - Vector3(0, 0.3, 0)) == r:
			st.calm.use(s.id)


func cut_power() -> void:
	pass


func stand_point(p: Vector3) -> Vector3:
	return Vector3(p.x, _floor_of(p), p.z)


func lure_point() -> Vector3:
	return player.global_position


func trusted_noise() -> Dictionary:
	return {}


func stop_noise(_id: String, _by_it := false) -> void:
	pass


func allowed_kinds(i: int) -> Array:
	return spots[i].kinds


func spot_usable(i: int) -> bool:
	return not spot_owner.has(i)


## The nearest waypoint (on this floor) it can walk straight to `p` from;
## in a room, the nearest one in that room.
func _node_for(p: Vector3) -> int:
	var r = room_at(p)
	var fy := _floor_of(p)
	var best := -1
	var best_d := INF
	var space := get_world_3d().direct_space_state
	for id in nav_pos:
		var q: Vector3 = nav_pos[id]
		if absf(q.y - fy) > 0.6:
			continue
		var d := flat_dist(p, q)
		if d >= best_d:
			continue
		if r != null and not r.has("yard"):
			if room_at(q) != r:
				continue
		else:
			var clear := true
			for h in [0.45, 1.3]:
				var rq := PhysicsRayQueryParameters3D.create(Vector3(q.x, fy + h, q.z), Vector3(p.x, fy + h, p.z), 1)
				if not space.intersect_ray(rq).is_empty():
					clear = false
					break
			if not clear:
				continue
		best_d = d
		best = id
	return best if best >= 0 else astar.get_closest_point(p)


## Its own ways it may take right now: shut ones (a trapdoor or vent you
## haven't opened) no, and none you're in or right beside.
func run_open(r: Dictionary) -> bool:
	if r.has("gate") and not c.flags.get(r.gate, false):
		return false
	var you := player.global_position
	if r.get("crawl", false):
		var cr: Dictionary = info.get("crawl", {})
		if player.crawling or (cr.has("rect") and (cr.rect as Rect2).grow(3.0).has_point(Vector2(you.x, you.z)) and you.y < 0.5):
			return false
	for p in r.pts:
		if you.distance_to(p) < 2.5:
			return false
	return true


## From a to b by the doors, stairs and yard paths; with `use_runs`, by its
## own ways too where they're quicker (last_runs says where they are in it).
func path_between(a: Vector3, b: Vector3, use_runs := false) -> PackedVector3Array:
	last_runs = []
	last_unreachable = false
	if use_runs and not runs.is_empty():
		return _path_with_runs(a, b)
	var fb := Vector3(b.x, _floor_of(b), b.z)
	var ra = room_at(a)
	var rb = room_at(b)
	if ra != null and ra == rb and not ra.has("yard"):
		return PackedVector3Array([fb])
	if absf(_floor_of(a) - fb.y) < 0.5 and flat_dist(a, b) < 4.0 and (ra == null or ra.has("yard")) and (rb == null or rb.has("yard")):
		var q := PhysicsRayQueryParameters3D.create(Vector3(a.x, fb.y + 0.6, a.z), Vector3(b.x, fb.y + 0.6, b.z), 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return PackedVector3Array([fb])
	var na := _node_for(a)
	var nb := _node_for(b)
	var pts := astar.get_point_path(na, nb)
	if pts.is_empty() and na != nb:
		return _short_of(na, b)
	pts.append(fb)
	return pts


## No way from node `na` to `b` as things stand: as near to `b` as it can
## get without going through anything (and marks last_unreachable).
func _short_of(na: int, b: Vector3) -> PackedVector3Array:
	last_unreachable = true
	var seen := {na: true}
	var todo := [na]
	var best := na
	var best_d := INF
	while not todo.is_empty():
		var i: int = todo.pop_back()
		var p: Vector3 = nav_pos[i]
		var d := flat_dist(p, b) + absf(p.y - b.y) * 4.0
		if d < best_d:
			best_d = d
			best = i
		for j in astar.get_point_connections(i):
			if not seen.has(j):
				seen[j] = true
				todo.append(j)
	return astar.get_point_path(na, best)


func _path_with_runs(a: Vector3, b: Vector3) -> PackedVector3Array:
	var fb := Vector3(b.x, _floor_of(b), b.z)
	var joined := []
	for r in runs:
		if run_open(r) and not astar.are_points_connected(r.ia, r.ib, false):
			astar.connect_points(r.ia, r.ib, not r.get("oneway", false))
			joined.append(r)
	var na := _node_for(a)
	var nb := _node_for(b)
	var ids := astar.get_id_path(na, nb)
	if ids.is_empty() and na != nb:
		var short := _short_of(na, b)
		for r in joined:
			astar.disconnect_points(r.ia, r.ib, not r.get("oneway", false))
		return short
	for r in joined:
		astar.disconnect_points(r.ia, r.ib, not r.get("oneway", false))
	var out := PackedVector3Array()
	for k in ids.size():
		if k > 0:
			for r in joined:
				var fwd: bool = ids[k - 1] == r.ia and ids[k] == r.ib
				var back: bool = ids[k - 1] == r.ib and ids[k] == r.ia and not r.get("oneway", false)
				if fwd or back:
					var inside: Array = r.pts.duplicate()
					if back:
						inside.reverse()
					var s := out.size() - 1
					for p in inside:
						out.append(p)
					last_runs.append([s, out.size(), r])
					break
		out.append(nav_pos[ids[k]])
	out.append(fb)
	return out


func hide_by_id(id: String):
	for h in hides:
		if h.id == id:
			return h
	return null


func suspect(id: String, amount: float) -> void:
	suspicion[id] = clampf(suspicion.get(id, 0.0) + amount, 0.0, 1.0)


func suspect_near(pos: Vector3, amount: float, within := 3.0) -> void:
	for h in hides:
		if flat_dist(pos, h.check) < within and absf(pos.y - (h.check as Vector3).y) < 1.5:
			suspect(h.id, amount)


## Is this spot in (or right at) a doorway? It must never stand in one.
func doorway_near(p: Vector3, r := 1.0) -> bool:
	for d in _door_pts:
		if absf(d.y - p.y) < 1.2 and flat_dist(d, p) < r:
			return true
	# the doors themselves, hinged or not yet unlocked
	for d in PhysDoor.doors:
		if is_instance_valid(d) and d.is_inside_tree() and not d.small:
			var mid: Vector3 = (d.global_position + d.tip()) * 0.5
			if absf(mid.y + d.height * 0.5 - p.y) < 2.0 and flat_dist(mid, p) < r:
				return true
	for id in info.doors:
		var n = info.doors[id].node
		if is_instance_valid(n) and n.is_inside_tree() and absf(n.global_position.y - p.y - 1.0) < 1.5 and flat_dist(n.global_position, p) < r:
			return true
	return false


## The nearest waypoint on this floor that isn't in a doorway.
func clear_point(p: Vector3) -> Vector3:
	var best := p
	var best_d := INF
	for id in nav_pos:
		var q: Vector3 = nav_pos[id]
		if absf(q.y - p.y) > 1.2 or doorway_near(q, 1.3):
			continue
		var d := flat_dist(p, q)
		if d < best_d:
			best_d = d
			best = q
	return best


## Mimic asks these when it chooses where to look and where to wait.
func room_weight(r) -> float:
	return belief.room_weight(r.id)


func note_searched(r) -> void:
	if r != null:
		belief.searched_room(r.id)


func ambush_bonus(pos: Vector3) -> float:
	return belief.ambush_bonus(pos, _easing)


func spot_score(h: Dictionary, sent_room) -> float:
	var s: float = suspicion.get(h.id, 0.0)
	s += minf(0.1 * brain.uses.get("hide_" + h.id, 0), 0.4)
	if sent_room != null and sent_room.id == h.room:
		s += 0.1
	return s


# ------------------------------------------------------------ the loop

## F11: playtest overlay. Shift+F11: see it through walls. F12: off / on.
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F11:
		if event.shift_pressed:
			_xray.visible = not _xray.visible
		else:
			_overlay.visible = not _overlay.visible
	elif event.keycode == KEY_F12:
		if state == PLAYING:
			state = 0
			for m in mimics:
				m.visible = false
				m.set_process(false)
				m.growl.stop()
				m.voice.stop()
			say("(The creature is switched off. F12 to let it loose again.)", 3.0)
		elif state == 0:
			state = PLAYING
			for m in mimics:
				m.visible = true
				m.set_process(true)
			say("(The creature is loose again.)", 2.0)


## The torch overcharge (Q / right shoulder): a blinding flash that drives it
## off. Loud, and the bulb is burnt out for Player.FLASH_COOLDOWN seconds
## afterwards, so you're in the dark and exposed. Only a few charges.
func burst() -> void:
	if state != PLAYING or player.hidden != "" or not player.enabled:
		return
	if player.cooldown > 0.0:
		return   # the bulb is still burnt out
	if bursts <= 0:
		say("No charge left.", 1.5)
		return
	bursts -= 1
	if director != null:
		director.add(0.35)
	brain.on_burst()
	player.fire_burst()
	play_at(Sfx.recorded("flare", Sfx.burst(), "player"), player.camera.global_position)
	make_sound(player.global_position, 30.0, "flash")
	for m in mimics:
		if m.state != Mimic.State.POUNCING and is_mimic_seen(m, BURST_HALF_ANGLE, BURST_RANGE, false):
			m.repel()


func _process(delta: float) -> void:
	_clock += delta
	_god_cd -= delta
	_draw_debug()
	if state != PLAYING:
		return
	flash = maxf(flash - delta, 0.0)
	belief.tick(delta, room_at(player.global_position))
	_gate_t -= delta
	if _gate_t <= 0.0:
		_gate_t = 1.0
		_refresh_gates()
		if not _windows_built:
			# the panes are made with the puzzles; by now they're in the world
			_windows_built = true
			windows.setup(self)
			windows.build()
		windows.refresh()
	windows.tick(delta)
	if not _armed:
		# one creature: until the hall's second lamp has bolted (Ch1Story's
		# reveal) it's busy being that lamp
		var dev := "--hunt" in OS.get_cmdline_user_args()
		if c.flags.get("reveal_done", false) or dev:
			if _arrive_t < 0.0:
				_arrive_t = 3.0 if dev else ARRIVE_AFTER
			_arrive_t -= delta
			if _arrive_t <= 0.0 and c.t > 3.0:
				_arrive()
		return
	_watch_player(delta)
	if stinger != null:
		stinger.tick(delta)
	_tick_sounds(delta)
	for id in suspicion.keys():
		suspicion[id] = maxf(suspicion[id] - delta / 90.0, 0.0)
	_tick_far(delta)
	_tick_hunts(delta)
	_ease(delta)
	_log_states()


## Struggling (three catches in five minutes, or eight minutes stuck): it
## moves less often, warns longer before it strikes and gives you more
## room up close. Back to normal once you're getting on.
func _ease(delta: float) -> void:
	_ease_t -= delta
	if _ease_t > 0.0:
		return
	_ease_t = 1.0
	var e: bool = director.struggling()
	if e != _easing:
		_easing = e
		_note("easing off" if e else "back to normal")
	# Ethan 2026-12-12 ("more aggressive"): easing is a nudge now, not a
	# retreat; it still warns a little longer before it strikes
	move_interval = 10.0 if e else 8.0
	charge_time = 2.2 if e else 1.8
	close_grace = 1.6 if e else 1.1
	agitation = 1.0 if e else 1.25


## It comes onto the farm: somewhere well away from you, out of sight and
## not in the room you're in, and you hear it call once.
func _arrive() -> void:
	var you = room_at(player.global_position)
	var options := []
	for i in spots.size():
		var sp: Dictionary = spots[i]
		if not spot_usable(i) or is_spot_seen(sp.pos) or (you != null and room_at(sp.pos) == you):
			continue
		if player.global_position.distance_to(sp.pos) > ARRIVE_DIST:
			options.append(i)
	if options.is_empty():
		for i in spots.size():
			if spot_usable(i) and not is_spot_seen(spots[i].pos):
				options.append(i)
	if options.is_empty():
		return
	_armed = true
	belief.seed_arrival()
	var m := Mimic.new()
	add_child(m)
	m.setup(self)
	m.place_at(options.pick_random())
	mimics.append(m)
	_note("arrived as %s at %s" % [m.kind, _where(m.global_position)])
	if not c.flags.get("hunt_heard", false):
		c.flags.hunt_heard = true
		var far: Vector3 = m.global_position + Vector3(0, 1.6, 0)
		get_tree().create_timer(4.0).timeout.connect(func():
			if state == PLAYING:
				play_at(snd["call"], far, 4.0))


## Chapter 1's lit-lamp beat hands the creature over (Ch1Light): it starts
## where the lamp stood, out of its disguise, and has just turned to look at
## you. It does NOT chase (Ethan, 2026-12-10): it goes looking for where you
## went, a hunt like any other (so if you're found in the open it comes for
## you, and a hiding spot gets probed), and when that's over it goes quiet
## and folds up somewhere you don't know. The Director gets a breather.
func ambush(pos: Vector3, yaw: float, angry := false) -> void:
	var m: Mimic = mimics[0] if not mimics.is_empty() else null
	if m == null:
		var best := -1
		var bd := INF
		for i in spots.size():
			if spot_usable(i) and spots[i].pos.distance_to(pos) < bd:
				bd = spots[i].pos.distance_to(pos)
				best = i
		if best < 0:
			return
		_armed = true
		belief.seed_arrival()
		m = Mimic.new()
		add_child(m)
		m.setup(self)
		m.place_at(best, "lamp")
		mimics.append(m)
	m.global_position = pos
	m.rotation.y = yaw
	if angry:
		# you threw something at it: no hunt, no breather. It comes for you.
		m.heat = 0.0
		m._release_spot()
		m.set_exposed(1.0)
		m.creature.set_flesh_mix(1.0)
		m._from_pose = m.creature.pose
		m._blend = 0.0
		m._start_chase()
		_note("ambush: the lit lamp was hit and came for you")
		return
	director.force_relax()
	m.heat = 0.0
	m._release_spot()
	m.set_exposed(1.0)
	m._from_pose = m.creature.pose
	m._blend = 0.0
	m._start_hunt()
	m.hunt_t = 24.0
	m.alert = 1.0
	m._last_ear = player.global_position
	m._go(player.global_position, "track")
	_note("ambush: the lit lamp stood up and went looking")


# ------------------------------------------------------------ seeing

func _lit_at(p: Vector3) -> bool:
	if flash > 0.0 and _farm_room(p) == null:
		return true
	var ls: Array = []
	for l in info.lights + info.yard_lights:
		ls.append(l.node)
	if info.has("barn_lamp") and info.barn_lamp is Light3D:
		ls.append(info.barn_lamp)
	for n in ls:
		var l: Light3D = n
		if not l.is_visible_in_tree() or l.light_energy <= 0.05:
			continue
		var r: float = (l as OmniLight3D).omni_range if l is OmniLight3D else 6.0
		if l.global_position.distance_to(p) < r * 0.6:
			return true
	return false


func is_point_seen(p: Vector3, half_angle := SEE_HALF_ANGLE, max_range := SEE_RANGE, need_beam := true) -> bool:
	var cam := player.camera
	var o := cam.global_position
	var to := p - o
	var d := to.length()
	if d > max_range or d < 0.001:
		return false
	var cs := player.forward().dot(to / d)
	var lit := false
	if not need_beam or player.beam_on():
		lit = cs >= cos(deg_to_rad(half_angle))
	if not lit and c.dark_adapt > 0.6 and d < 3.5:
		lit = cs >= cos(deg_to_rad(40.0))
	if not lit and _lit_at(p):
		lit = cs >= cos(deg_to_rad(45.0))
	if not lit:
		return false
	_ray.from = o
	_ray.to = p
	_ray.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


func is_mimic_seen(m: Mimic, half_angle := SEE_HALF_ANGLE, max_range := SEE_RANGE, need_beam := true) -> bool:
	if m.in_run:
		return false   # in the wall, under the floor, beyond the hedge
	var base := m.global_position
	return is_point_seen(base + Vector3(0, 0.35, 0), half_angle, max_range, need_beam) \
		or is_point_seen(base + Vector3(0, m.height() * 0.85, 0), half_angle, max_range, need_beam)


func is_spot_seen(pos: Vector3) -> bool:
	return is_point_seen(pos + Vector3(0, 0.35, 0)) or is_point_seen(pos + Vector3(0, 1.0, 0))


func has_line_of_sight(p: Vector3) -> bool:
	_ray.from = player.camera.global_position
	_ray.to = p
	_ray.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


## Can it see you? Shut in a wardrobe, no (only its hand finds you). Low in
## the tall grass, only when it's nearly on you. Otherwise in front of it,
## a clear line, and your torch on, you in a lamp's pool (or the
## lightning), or close.
func mimic_sees_player(m: Mimic) -> bool:
	if player.hidden != "" or m.in_run:
		return false
	var head := m.global_position + Vector3(0, 0.6, 0)
	var eye := player.camera.global_position
	var to := eye - head
	var d := to.length()
	var low: bool = player.crouched or player.crawling
	if low and in_grass(player.global_position) and d > 1.6:
		return false
	if d > (8.0 if raining else 10.0):
		return false
	var fwd := m.global_transform.basis.z
	var flat := Vector3(to.x, 0, to.z).normalized()
	if d > 2.2 and fwd.dot(flat) < cos(deg_to_rad(75.0)):
		return false
	if not (player.beam_on() or _lit_at(player.global_position) or d < 4.0):
		return false
	return has_line_of_sight(head)


# ------------------------------------------------------------ hearing

func mimic_hears_player(m: Mimic) -> bool:
	var ev := heard_by(m)
	if ev.is_empty():
		return false
	last_heard = ev.pos
	last_heard_kind = ev.kind
	return true


## The loudest thing it can hear: your feet (running 8 m, walking 3.2,
## creeping 1.1 in the open) or anything you made a sound with (doors,
## drawers, the winch, the generator...); every wall or floor between cuts
## it to 40%, except your footsteps through the floor (_steps_through_floor).
func heard_by(m: Mimic) -> Dictionary:
	var best := {}
	var best_k := 0.0
	var n := player.noise()
	var wet := 0.6 if raining and _farm_room(m.global_position) == null else 1.0
	if n > 0.0:
		var reach := (8.0 if n > 1.5 else (3.2 if n > 0.75 else 1.1)) * wet
		var k := audible(player.global_position, m.global_position, reach)
		if _farm_room(player.global_position) != null or _farm_room(m.global_position) != null:
			k = maxf(k, _steps_through_floor(player.global_position, m.global_position, reach))
		if k > best_k:
			best_k = k
			best = {"pos": player.global_position, "kind": "steps", "k": k}
	for e in sounds:
		var k := audible(e.pos, m.global_position, e.reach * wet)
		if k > best_k:
			best_k = k
			best = e.duplicate()
			best["k"] = k
	return best


## Footsteps on old boards carry up and down through the floor (Ethan's
## playtest 2026-12-12: it ignored him walking right under it). Counted as
## structure noise: the horizontal distance plus a metre per floor, the
## floor taking a little off rather than a wall's 60%, and only the walls
## on its own level between. Walking under it is heard about 2 m round;
## running carries much further; creeping still doesn't.
func _steps_through_floor(from: Vector3, to: Vector3, reach: float) -> float:
	var floors := roundi(absf(from.y - to.y) / Farm.UP)
	if floors < 1 or floors > 2:
		return 0.0
	var d := flat_dist(from, to) + 1.0 * floors
	var r := reach * 1.3 * pow(0.8, floors)
	var level := Vector3(from.x, to.y, from.z)
	if flat_dist(from, to) > 0.5:
		r *= pow(WALL_CUT, _walls_between(level + Vector3(0, 1.0, 0), to + Vector3(0, 1.0, 0)))
	return 1.0 - d / r if d < r else 0.0


## Can it take you from where it stands? Same floor, and nothing solid
## between its chest and yours (no grabbing through a wall or a ceiling).
func can_grab(m: Mimic) -> bool:
	var a := m.global_position + Vector3(0, 1.0, 0)
	var b := player.global_position + Vector3(0, 1.0, 0)
	if absf(a.y - b.y) > 1.6:
		return false
	return _walls_between(a, b) == 0


## A place to lie in wait, Bracken-style: beside a doorway frame, just inside
## the room, out of line of the door and further from you than the door is,
## in a room you tend to walk into next (belief.ambush_bonus: your habits
## and the way you usually go; no habit data just means a mild preference).
## Returns {spot, door} or {} when nothing suits. `force`: take the best
## whatever the score (dev scenarios).
func pick_ambush(m: Mimic, force := false) -> Dictionary:
	var pp := player.global_position
	var best := {}
	var best_s := 0.0
	for d in _door_pts:
		if absf(d.y - pp.y) > 1.2:
			continue
		var dd := flat_dist(d, pp)
		if dd < 5.0 or dd > 20.0:
			continue
		if force and _door_shut_near(d):
			continue   # (dev scenarios want a doorway the bot can walk straight through)
		for id in nav_pos:
			var q: Vector3 = nav_pos[id]
			if absf(q.y - d.y) > 0.6:
				continue
			var qd := flat_dist(q, d)
			if qd < 1.2 or qd > 3.8 or doorway_near(q, 1.3) or flat_dist(q, pp) < dd + 0.8:
				continue
			if is_spot_seen(q):
				continue
			var sc := ambush_bonus(q) + 0.15 + randf() * 0.1
			if sc > best_s:
				best_s = sc
				best = {"spot": q, "door": d}
	# or under a trapdoor you'll walk over, lid cracked: the same wait, in the floor
	for which in c.info.hatches:
		if c.flags.get("open_hatch_" + which, false):
			continue
		var hd: Array = c.info.hatches[which].hole
		var above := Vector3((hd[0] + hd[2]) * 0.5, 0.0, (hd[1] + hd[3]) * 0.5)
		var under := Vector3(above.x, Farm.CRAWL_Y, above.z)
		var hd_d := flat_dist(above, pp)
		if absf(pp.y) > 1.2 or hd_d < 5.0 or hd_d > 22.0 or is_spot_seen(above):
			continue
		var hs := ambush_bonus(above) + 0.2 + randf() * 0.1
		if hs > best_s:
			best_s = hs
			best = {"spot": under, "door": above, "hatch": which}
	if best.is_empty():
		return best
	# one it can really walk to
	var route := path_between(m.global_position, best.spot)
	if route.is_empty() or flat_dist(route[route.size() - 1], best.spot) > 2.0:
		return {}
	return best


func hatch_ambush_begin(m: Mimic, which: String) -> void:
	hatch_amb.begin(m, which)


func hatch_ambush_opened(which: String) -> bool:
	return hatch_amb != null and hatch_amb.on_opened(which)


func _door_shut_near(p: Vector3) -> bool:
	for dr in PhysDoor.doors:
		if is_instance_valid(dr) and dr.is_inside_tree() and not dr.small and dr.is_shut():
			var mid: Vector3 = (dr.global_position + dr.tip()) * 0.5
			if flat_dist(mid, p) < 1.8 and absf(mid.y + 1.0 - p.y) < 2.0:
				return true
	return false


func audible(from: Vector3, to: Vector3, reach: float) -> float:
	var d := from.distance_to(to)
	if d > reach:
		return 0.0
	var walls := _walls_between(from + Vector3(0, 1.0, 0), to + Vector3(0, 1.0, 0))
	var r := reach * pow(WALL_CUT, walls)
	return 1.0 - d / r if d < r else 0.0


func _walls_between(a: Vector3, b: Vector3) -> int:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	var n := 0
	var ex: Array[RID] = []
	while n < 3:
		q.exclude = ex
		var h := space.intersect_ray(q)
		if h.is_empty():
			break
		n += 1
		ex.append(h.rid)
	return n


func make_sound(pos: Vector3, reach: float, kind: String) -> void:
	sounds.append({"pos": pos, "reach": reach, "kind": kind, "t": 0.5})
	if reach >= 4.0 and director != null:
		director.add(0.03 * minf(reach, 12.0) / 4.0)


func _tick_sounds(delta: float) -> void:
	for e in sounds:
		e.t -= delta
	sounds = sounds.filter(func(e): return e.t > 0.0)


## Director: could you hear it from where it is? Close, and at most one wall.
func route(pos: Vector3) -> Array:
	var d := player.global_position.distance_to(pos)
	var k := 0.0
	if d < 8.0:
		k = 1.0 if _walls_between(player.camera.global_position, pos + Vector3(0, 1.0, 0)) <= 1 else 0.0
	return [pos, 5000.0, k]


## Its sounds come from exactly where it is (truthful cues), muffled
## through walls and floors.
func play_at(stream: AudioStream, pos: Vector3, db := 0.0) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = db - (4.0 if raining else 0.0)
	p.unit_size = 5.0
	add_child(p)
	p.global_position = pos
	var walls := _walls_between(player.camera.global_position, pos)
	if walls > 0:
		p.attenuation_filter_cutoff_hz = 2200.0 if walls == 1 else 900.0
	p.finished.connect(p.queue_free)
	p.play()


# ------------------------------------------------------------ learning

func _watch_player(delta: float) -> void:
	brain.observe(delta, player.light_on, room_lit(room_at(player.global_position)))
	_yaw_hist.append(player.yaw)
	if _yaw_hist.size() > 24:
		_yaw_hist.pop_front()
	_turn_cd -= delta
	if _turn_cd <= 0.0 and absf(angle_difference(_yaw_hist[0], player.yaw)) > 2.3:
		brain.on_quick_turn()
		_turn_cd = 1.0
	for m in mimics:
		if m.state != Mimic.State.HIDING or not is_mimic_seen(m):
			continue
		var d := player.camera.global_position.distance_to(m.global_position + Vector3(0, 0.8, 0))
		if d < 2.4:
			m.inspect_t += delta
			if m.inspect_t > 1.0 and not m.inspected:
				m.inspected = true
				brain.on_inspected(m.kind)
		elif d < 8.0:
			m.glance_t += delta


# ------------------------------------------------------------ lost you

## How long it has been far from you without a sight or sound of you. Up
## or down a floor counts as further.
func _tick_far(delta: float) -> void:
	_reloc_cd -= delta
	if mimics.is_empty():
		return   # removed from the test menu
	var m: Mimic = mimics[0]
	var you := player.global_position
	var d := flat_dist(m.global_position, you) + absf(m.global_position.y - you.y) * 2.0
	if d < FAR_DIST or m.state == Mimic.State.CHASING or mimic_sees_player(m) or not heard_by(m).is_empty():
		far_t = 0.0
	else:
		far_t += delta


func far_after() -> float:
	return FAR_AFTER_EASED if _easing else FAR_AFTER


## Has it been away from you long enough to go and look for you? Not in a
## breather (the director keeps that), not while you're watching it.
func lost_you(m: Mimic) -> bool:
	if far_t < far_after() or _reloc_cd > 0.0 or m.state != Mimic.State.HIDING:
		return false
	if director != null and director.phase in [Director.Phase.PEAK, Director.Phase.RELAX]:
		return false   # (BUILD, or the fade after a peak: it's out of sight and moving away anyway)
	return not is_mimic_seen(m)


## The director's leash: it gets told roughly where you are (your room and
## the ones round it, never the spot), more firmly the longer it's been lost.
func leash(why: String) -> void:
	var you = room_at(player.global_position)
	if you == null:
		return
	var k := clampf((far_t - far_after() * 0.5) / 60.0, 0.25, 1.0) * (0.75 if _easing else 1.0)
	belief.hint(you.id, k)
	_note("LEASH (%s): told it you're round %s (%.2f); it thinks %s" % [why, you.id, k, belief.top(3)])


## Where to go to find you: a free spot in the room it now believes you're
## in or one next to it, not in your room, out of your view, a sensible way
## off you, and preferably on your usual way through. Returns spot indices,
## best first.
func relocate_spots(m: Mimic) -> Array:
	var you := player.global_position
	var your_room = room_at(you)
	var near := RELOCATE_NEAR + (2.0 if _easing else 0.0)
	# the room: drawn from what it believes, squared so the likeliest wins most
	var total := 0.0
	var ws := []
	for id in belief.ids:
		var w: float = pow(belief.belief[id], 2.0)
		ws.append([id, w])
		total += w
	var pick := randf() * total
	var room_id: String = belief.ids[0]
	for e in ws:
		pick -= e[1]
		if pick <= 0.0:
			room_id = e[0]
			break
	var area: Array = [room_id] + belief.adj.get(room_id, [])
	var cands := []
	for i in spots.size():
		if not spot_usable(i):
			continue
		var p: Vector3 = spots[i].pos
		var r = room_at(p)
		if r == null or not (r.id in area) or (your_room != null and r.id == your_room.id):
			continue
		var d := flat_dist(p, you) + absf(p.y - you.y) * 2.0
		if d < near or d > RELOCATE_FAR + 6.0 or is_spot_seen(p):
			continue
		if flat_dist(p, m.global_position) < 6.0:
			continue
		var sc := absf(d - (near + 3.0)) + randf() * 3.0 - ambush_bonus(p) * 6.0
		if r.id == room_id:
			sc -= 2.0
		cands.append([sc, i])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var out := []
	for e in cands:
		out.append(e[1])
	return out


func on_relocate(m: Mimic, i: int, route: PackedVector3Array) -> void:
	_reloc_cd = 30.0
	far_t = 0.0
	var ways := []
	for r in last_runs:
		ways.append(r[2].id)
	_note("RELOCATE from %s to %s (%.0f m of route%s), %.0f m from you" % [_where(m.global_position), _where(spots[i].pos),
		_route_len(m.global_position, route), (", by " + ", ".join(ways)) if not ways.is_empty() else "",
		flat_dist(spots[i].pos, player.global_position)])


## Mimic: is the leg from a to b through a window? (its WindowWays entry)
func window_leg(a: Vector3, b: Vector3):
	return windows.way_for_leg(a, b)


## Mimic, in a chase: a way through a window it would smash, if it's far
## quicker than the way round (rare; see WindowWays).
func dive_path(me: Vector3, goal: Vector3) -> PackedVector3Array:
	return windows.dive_path(me, goal)


func on_run(m: Mimic, r: Dictionary, going_in: bool) -> void:
	_note("SHORTCUT %s %s at %s" % ["into" if going_in else "out of", r.id, _where(m.global_position)])


func _route_len(from: Vector3, route: PackedVector3Array) -> float:
	var l := 0.0
	var a := from
	for b in route:
		l += a.distance_to(b)
		a = b
	return l


# ------------------------------------------------------------ hunts

func _tick_hunts(delta: float) -> void:
	since_hunt += delta
	anger = maxf(anger - delta * 0.015, 0.0)
	watch_cd -= delta
	for m in mimics:
		if m.state == Mimic.State.HUNTING or m.hunt_wind > 0.0:
			return
	# lost you for a while: the next hunt comes sooner
	var lost := clampf(far_t / far_after(), 0.0, 1.0) * (0.5 if _easing else 1.0)
	hunt_cd -= delta * (1.0 + anger * 0.6 + lost)
	if since_hunt < 20.0 or (hunt_cd > 0.0 and anger < 1.6):
		return
	for m in mimics:
		if m.state == Mimic.State.HIDING and not is_mimic_seen(m):
			if player.global_position.distance_to(m.global_position) < 6.0:
				return
			if not director.can_hunt():
				hunt_cd = 10.0
				return
			if far_t > far_after() * 0.5:
				leash("hunt")
				_hunt_far = true
			else:
				_hunt_far = false
				# Ethan 2026-12-12: hunts lean your way (Alien: Isolation's
				# director); a nudge to your area, never your spot
				var you = room_at(player.global_position)
				if you != null:
					belief.hint(you.id, 0.2 if _easing else 0.35)
			m.begin_hunt()
			anger = 0.0
			hunt_cd = HUNT_EVERY * randf_range(0.85, 1.2) * (1.15 if _easing else 1.0)
			since_hunt = 0.0
			return


func hunt_length() -> float:
	return HUNT_LENGTH * randf_range(0.85, 1.15) * (0.9 if _easing else (1.35 if _hunt_far else 1.0))


func on_hunt_started() -> void:
	stats.hunts += 1
	player.shake = maxf(player.shake, 0.15)
	_note("hunt starts")


func on_hunt_ended() -> void:
	since_hunt = 0.0
	_note("hunt over")


func on_caught_in_act(m: Mimic = null) -> void:
	if stinger != null:
		stinger.caught(m)
	player.shake = maxf(player.shake, 0.25)
	anger += 0.8
	_note("caught in the act")


func on_chase_started() -> void:
	stats.chases += 1
	player.shake = maxf(player.shake, 0.4)
	_note("chase")


func on_chase_ended() -> void:
	_note("chase over")


# ------------------------------------------------------------ caught

func on_pounce(m: Mimic) -> void:
	_caught(m, "chase" if m.state == Mimic.State.CHASING else "ambush")


func on_found_hiding(m: Mimic) -> void:
	_caught(m, "hiding")


## The chapter is over (the car pulls out, you go down the steel stairs):
## nothing can grab you in the fade-out and send you back to a save.
func stand_down() -> void:
	if state != PLAYING:
		return
	state = 0
	for m in mimics:
		m.visible = false
		m.set_process(false)
		m.growl.stop()
		m.voice.stop()


## The grab scare, then back to your last journal entry or checkpoint (or
## the start of the chapter, if you never wrote one).
func _caught(m: Mimic, scare: String) -> void:
	if state != PLAYING:
		return
	if god:
		# still grabs, shown and logged, but you stay on your feet
		if _god_cd > 0.0:
			return
		_god_cd = 4.0
		_record_catch(m, scare)
		_note("GOD MODE: grabbed (%s) as %s at %s" % [scare, Mimic.State.keys()[m.state], _where(m.global_position)])
		say("(God mode: it had you - %s)" % scare, 2.5)
		player.shake = maxf(player.shake, 0.8)
		m.tick = 8.0
		m._end_hunt()
		return
	state = CAUGHT
	_record_catch(m, scare)
	deaths.append(Time.get_ticks_msec())
	_note("CAUGHT (%s) as %s at %s" % [scare, Mimic.State.keys()[m.state], _where(m.global_position)])
	brain.save()
	Ch1WhatWas.note(get_tree(), scare, m)   # the retry opens on what it was
	m.visible = false
	m.set_process(false)
	if player.walk_in:
		for hw in Hideaway.all:
			if hw.id == player.hidden:
				hw.burst_open()
		player.set_walk_in("")
	var gs: Node = null
	for n in c.get_children():
		if n.get_script() == load("res://scripts/grab_scare.gd"):
			gs = n
	if gs == null:
		_restart()
		return
	gs.play(scare, _restart)


## A lure that isn't the creature itself (the second coat rack in the hall,
## Ch1Story): your hand is in it and it has you. No Mimic needed.
func caught_by_lure() -> void:
	if state != PLAYING:
		return
	if god:
		say("(God mode: that coat rack was it)", 2.5)
		return
	state = CAUGHT
	deaths.append(Time.get_ticks_msec())
	_note("CAUGHT (lure) at the second coat rack")
	brain.save()
	var gs: Node = null
	for n in c.get_children():
		if n.get_script() == load("res://scripts/grab_scare.gd"):
			gs = n
	if gs == null:
		_restart()
		return
	gs.play("ambush", _restart)


func _record_catch(m: Mimic, scare: String) -> void:
	stats.catches.append({"t": snappedf(c.t, 0.1), "scare": scare, "as": Mimic.State.keys()[m.state],
		"where": _where(m.global_position), "chapter_step": c.story.goal() if c.story != null else ""})
	Playtest.event("caught", {"scare": scare, "as": Mimic.State.keys()[m.state], "where": _where(m.global_position)})


func _restart() -> void:
	if SaveGame.exists():
		c.load_game()
	else:
		get_tree().remove_meta("what_was_that")   # nothing to load it into
		get_tree().set_meta("boot_scene", "res://chapter1.tscn")
		get_tree().change_scene_to_file("res://boot.tscn")


# ------------------------------------------------------------ playtest tools

func _make_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 51
	# window resolution, outside the 320x180 game SubViewport: a layer on the
	# root window itself (a custom_viewport layer inside the game corrupted
	# memory at quit)
	get_tree().root.add_child.call_deferred(layer)
	tree_exiting.connect(layer.queue_free)
	_overlay = Label.new()
	_overlay.position = Vector2(8, 200)
	_overlay.add_theme_font_size_override("font_size", 12)
	_overlay.add_theme_color_override("font_color", Color(1.0, 0.75, 0.55))
	_overlay.add_theme_color_override("font_outline_color", Color.BLACK)
	_overlay.add_theme_constant_override("outline_size", 3)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.visible = false
	layer.add_child(_overlay)
	_xray = MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.25
	cap.height = 1.9
	_xray.mesh = cap
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.albedo_color = Color(1.0, 0.15, 0.1, 0.35)
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.no_depth_test = true
	_xray.material_override = mt
	_xray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_xray.visible = false
	add_child(_xray)


func _where(p: Vector3) -> String:
	var r = room_at(p)
	var rid: String = r.id if r != null else "outside"
	return "%s (%.1f, %.1f, %.1f)" % [rid, p.x, p.y, p.z]


func _draw_debug() -> void:
	var m: Mimic = mimics[0] if not mimics.is_empty() else null
	if _xray.visible and m != null:
		_xray.global_position = m.global_position + Vector3(0, 0.95, 0)
	if not _overlay.visible:
		return
	var lines := ["CREATURE  (F11 hide, Shift+F11 x-ray, F12 off/on)  log: %s" % ProjectSettings.globalize_path(LOG_PATH)]
	if state == 0:
		lines.append("switched off")
	if m == null:
		lines.append("not on the farm yet (%s)" % ("arrives in %.0f s" % _arrive_t if _arrive_t >= 0.0 else "waits for the lamp reveal"))
	else:
		var d := player.global_position.distance_to(m.global_position)
		var heard := heard_by(m)
		lines.append("%s  as %s  errand %s  goal %s %s" % [Mimic.State.keys()[m.state], m.kind,
			m.errand if m.errand != "" else "-", m.goal_kind if m.goal_kind != "" else "-", m.goal_id])
		lines.append("at %s   %.1f m from you" % [_where(m.global_position), d])
		lines.append("you see it: %s   it sees you: %s   it hears you: %s" % [
			"YES" if is_mimic_seen(m) else "no", "YES" if mimic_sees_player(m) else "no",
			("YES (%s)" % heard.get("kind", "")) if not heard.is_empty() else "no"])
		lines.append("alert %.2f (hear .2 / investigate .5 / track .9)   tailing %.0f s%s" % [m.alert, m.tail_t, "  LUNGE" if m.lunge_t >= 0.0 else ""])
		lines.append("stare heat %.2f   next move %.1f s   hunt left %.0f s   chase lost %.1f s" % [
			m.heat, m.tick, maxf(m.hunt_t, 0.0) if m.state == Mimic.State.HUNTING else 0.0,
			m.lost_t if m.state == Mimic.State.CHASING else 0.0])
	lines.append("next hunt in %.0f s (anger %.1f)   you: %s%s" % [maxf(hunt_cd, 0.0), anger,
		_where(player.global_position), ("  HIDDEN " + player.hidden) if player.hidden != "" else ""])
	lines.append("it thinks you're in: %s%s" % [belief.top(3), "   (WRONG-FOOTED)" if belief.surprised > 0.0 else ""])
	var nx: Array = belief.likely_next(room_at(player.global_position).id) if room_at(player.global_position) != null else []
	if not nx.is_empty():
		lines.append("it expects you next in %s (%.0f%%)" % [nx[0][0], nx[0][1] * 100.0])
	lines.append("catches this session %d   easing off: %s" % [deaths.size(), "YES" if _easing else "no"])
	var sus := []
	for id in suspicion:
		if suspicion[id] > 0.05:
			sus.append("%s %.2f" % [id, suspicion[id]])
	if not sus.is_empty():
		lines.append("suspects: " + ", ".join(sus))
	_overlay.text = "\n".join(lines)


func _log_states() -> void:
	if mimics.is_empty():
		return
	var m: Mimic = mimics[0]
	var line := "%s %s %s" % [Mimic.State.keys()[m.state], m.kind, m.errand]
	if line != _last_line:
		_last_line = line
		_note("%s as %s%s at %s, %.1f m from you" % [Mimic.State.keys()[m.state], m.kind,
			(" (" + m.errand + ")") if m.errand != "" else "", _where(m.global_position),
			player.global_position.distance_to(m.global_position)])


var decisions: Array = []   # recent lines for the test menu's decision log


func _note(text: String) -> void:
	decisions.append("%6.1f  %s" % [_clock, text])
	if decisions.size() > 60:
		decisions.pop_front()
	if _log != null:
		_log.store_line("%7.1f  %s" % [_clock, text])
		_log.flush()
