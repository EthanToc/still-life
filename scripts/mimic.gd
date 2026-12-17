class_name Mimic
extends Node3D
## A sitter: one creature that poses as furniture. Being watched discourages
## it from moving. Most of the time it slips unseen into an empty spot closer
## to the player, folding its body into whatever fits there. Close enough and
## unwatched, it charges (you hear it), and if you still don't look, it gets
## you. Sometimes it has an errand: it unfolds and crawls in its own shape to
## a light switch or the breaker. Catch it at that and it freezes, half
## unfolded, then refolds on the spot, bolts, or comes for you.
##
## Hunts: now and then, or when you've provoked it, it groans, drops the act
## and searches the house in its own shape. You hear it walking. It follows
## noises (lures), checks hiding places it has learned you use, and chases you
## if it sees you. When the hunt is over it goes silent and folds itself into
## a new spot, and you have to work out where.

enum State { HIDING, CHARGING, POUNCING, GONE, CRAWLING, CAUGHT_OUT, REFOLDING, CHASING, HUNTING, WATCHING }

const MAX_HOP := 5.5      # it creeps prop by prop, never across the whole house
const CRAWL_SPEED := 2.0
const SNEAK_SPEED := 1.6   # moving between disguises: careful, nearly silent
const BOLT_SPEED := 3.8
const CHASE_SPEED := 3.35 # faster than walking, a touch slower than running
const HUNT_SPEED := 1.7   # a prowl: still slower than you walk
const CHASE_MIN := 14.0    # a chase lasts at least this long
const CHASE_GIVE_UP := 9.0 # seconds without seeing or hearing you before it quits
const CHASE_MAX := 35.0
const LOPE_SPEED := 3.4    # going to find you from a long way off, unseen and unheard
const LOPE_AWAY := 14.0    # ...while it's further than this from you

var game: Node
var kind := ""
var spot := -1
var state := State.HIDING
var mats := {}
var body: Node3D
var creature: CreatureBody
var motion: CreatureMotion   # springs, planted feet, grabbing hands, doorways
var collider: StaticBody3D
var tick := 0.0
var charge_t := 0.0
var close_unseen := 0.0
var t := 0.0
var inspect_t := 0.0   # time you've studied it up close in this spot
var inspected := false
var glance_t := 0.0    # time you've looked at it from a distance
var growl: AudioStreamPlayer3D
var voice: AudioStreamPlayer3D
var steps: AudioStreamPlayer3D

# errands and chases
var errand := ""          # "switch", "breaker", "hide"
var errand_room: Dictionary = {}
var path: PackedVector3Array = PackedVector3Array()
var path_i := 0
var speed := CRAWL_SPEED
var act_t := 0.0
var lost_t := 0.0
var chase_t := 0.0
var repath_t := 0.0
var target_spot := -1
var refold_kind := ""
var _from_pose: Dictionary = {}
var _gather: Dictionary = {}
var _blend := 1.0
## Coming out of a disguise the hide drains back to flesh in blotches over
## the first part of the unfold, while the body comes out of the shape.
var _unskin := false
const UNSKIN := 0.5
var _landed := 0
var _unfurled := 0
var heat := 0.0           # how hard you've been staring at it (never shown)
var _twitch_cd := 0.0
var _sag := 0.0
var _seed := randf() * 100.0
# it doesn't walk like a machine: now and then it stops dead mid-stride and
# holds, then goes on. Its head moves in snaps, not sweeps.
var _hold := 0.0
var _look := 0.0
var _look_to := 0.0

# hunting
var hunt_wind := 0.0      # the groan before a hunt
var hunt_t := 0.0
var listen_t := 0.0
var goal_kind := ""       # "search", "noise", "sound", "look_in"
var goal_id := ""
var quiet := false        # sneaking back into hiding: no footsteps
var _last_room = null
var _refold_yaw := INF
var _last_seen := Vector3.ZERO
var _felt := {}           # hiding places it's run a hand over this hunt
## The touch probe (senses doc): at a hiding place it reaches in and feels
## for you, slowly enough to watch. Miss, brush (freeze, then it strikes)
## or found. Holding your breath at the back of the spot gets you through
## one probe; the next probe of the same spot reaches the back.
var _probe := {}
var _probe_t := 0.0
var _probe_held := 0.0
var _probe_scrape := 0.0
var _strike_t := -1.0
var _probed := {}         # spots probed this hunt
var probes_on := {}       # spots probed this night (count)
## Watching (Ethan, 2026-12-07): it slips to a dark doorway near you and
## just watches, eyes catching your light. Put the beam on it and it bolts,
## or tries to fold into something right there, in front of you.
var watch_t := 0.0
const PROBE_SECS := 3.8
## The behaviour tree that decides what it does each frame (MimicTree), and
## what it sensed this frame, for the tree's leaves.
var brain_tree: BeehaveTree
# its own ways (FarmHunt.runs): legs of `path` it travels out of sight
var run_segs: Array = []   # [entry index, exit index, run] (FarmHunt.last_runs)
var in_run := false
var _run: Dictionary = {}
var _run_snd := 0.0
var _run_wait := 0.0
var _dt := 0.0
var _seen := false
var _dist := 0.0
var _bail := false
var _face := INF          # a way it turns to while it stands still
## Going through a window (WindowWays/WindowVault): smashing in a chase, or
## crawling through one that's already broken. It drives the body itself.
var vault: WindowVault = null


func setup(g: Node) -> void:
	game = g
	t = randf() * 10.0
	growl = _voice(game.snd["growl"], 3.0)
	voice = _voice(null, 4.0)
	steps = _voice(game.snd["step"], 3.0)
	steps.pitch_scale = 0.55
	tick = game.move_interval * randf_range(1.0, 1.5)


func _voice(stream: AudioStream, unit: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.unit_size = unit
	p.position.y = 0.6
	add_child(p)
	return p


func moving() -> bool:
	return state in [State.CRAWLING, State.CAUGHT_OUT, State.REFOLDING, State.CHASING, State.HUNTING, State.WATCHING]


func height() -> float:
	return 0.75 if moving() else Props.HEIGHT.get(kind, 1.0)


var _bait: Glint = null


func _set_kind(k: String) -> void:
	if k == kind and body != null:
		return
	kind = k
	if body == null:
		body = Node3D.new()
		add_child(body)
		creature = CreatureBody.new()
		body.add_child(creature)
		motion = CreatureMotion.new(creature)
	if collider != null:
		collider.queue_free()
	# the same body, refolded and reskinned
	creature.set_skin(Poses.skin(kind))
	# as a coat on a rack it holds something shiny in a "pocket": bait. A coat
	# that wasn't there before, glinting, should make you think twice.
	if _bait != null:
		_bait.queue_free()
		_bait = null
	if kind == "coat_rack":
		_bait = Glint.attach(self, Vector3(0.14, 1.15, 0.16))
	motion.snap(Poses.get_pose(kind))
	mats = creature.mats
	var fp: Array = Poses.FOOTPRINT[kind]
	collider = Props.collider(body, fp[0], fp[1], Props.LAYER_MIMIC)
	collider.set_meta("hit", self)   # something thrown at it (Carry._on_hit)
	for m in mats.values():
		m.set_shader_parameter("flesh_cut", Props.FLESH_CUT.get(kind, -0.1))


func place_at(i: int, k := "") -> void:
	# leaving a spot where you looked right at it and walked on: that worked
	if spot >= 0 and glance_t > 0.8 and not inspected:
		game.brain.on_fooled(kind)
	inspect_t = 0.0
	inspected = false
	glance_t = 0.0
	if vault != null:
		vault.abort()
		vault = null
	_release_spot()
	spot = i
	game.spot_owner[i] = self
	var s: Dictionary = game.spots[i]
	if k == "":
		var ks: Array = game.allowed_kinds(i)
		k = game.brain.pick_kind(ks if not ks.is_empty() else s.kinds)
	_set_kind(k)
	_unskin = false
	creature.set_flesh_mix(0.0)
	heat = 0.0
	_sag = 0.0
	set_exposed(0.0)
	global_position = s.pos
	var d: Vector3 = s.view - s.pos
	d.y = 0.0
	rotation.y = atan2(d.x, d.z)
	motion.snap(Poses.get_pose(kind))
	for m in mats.values():
		m.set_shader_parameter("mimic_origin", global_position)
		m.set_shader_parameter("mimic_face", d.normalized())


func _release_spot() -> void:
	if spot >= 0 and game.spot_owner.get(spot) == self:
		game.spot_owner.erase(spot)
	spot = -1


func set_exposed(v: float) -> void:
	for m in mats.values():
		m.set_shader_parameter("flesh_all", v)


func _process(delta: float) -> void:
	t += delta
	if body != null and state != State.POUNCING:
		# barely-there breathing: a tell if you stare long enough. Under a
		# hard stare it holds its breath (the first warning).
		var b := 0.0 if heat > 0.35 and state == State.HIDING else 0.006
		body.scale = Vector3(1.0, 1.0 + b * sin(t * 1.8), 1.0)
		for m in mats.values():
			m.set_shader_parameter("pulse", 0.5 + 0.5 * sin(t * 1.8))
	if game.state != game.PLAYING:
		return
	var seen: bool = game.is_mimic_seen(self)
	var dist: float = game.flat_dist(global_position, game.player.global_position)
	# another floor is another room entirely: the cellar under your feet is
	# not "close" (that was the grab that played through the basement ceiling)
	if absf(global_position.y - game.player.global_position.y) > 1.6:
		dist += 20.0
	_tick_audio(delta)
	_tick_trail(delta)
	# walk right up to it, or bump into it, and it takes you, watched or not
	# (hidden, you're behind a door or under a bed: only its probe finds you)
	if state != State.POUNCING and state != State.GONE and dist < game.touch_range and game.player.hidden == "" and not in_run and vault == null and _can_grab():
		game.on_pounce(self)
		return
	if vault != null:
		_vault_tick(delta)
		return
	if _check_stuck(delta, seen):
		return
	# what it does this frame: the behaviour tree in scripts/ai/mimic_tree.gd,
	# whose leaves are the bt_* methods below
	_dt = delta
	_seen = seen
	_dist = dist
	if brain_tree == null:
		brain_tree = MimicTree.build(self)
		add_child(brain_tree)
	_bail = false
	brain_tree.tick()
	if _bail:
		return   # a branch that ends the frame early (no disguise/eyes/body sounds update)
	# disguised: its shadow is the thing's, not its own (see set_disguise)
	var dk := ""
	if state in [State.HIDING, State.CHARGING]:
		dk = kind
	elif state == State.REFOLDING and _blend > 0.85:
		dk = refold_kind
	creature.set_disguise(dk)
	creature.eyes_open = state in [State.WATCHING, State.CRAWLING, State.HUNTING, State.CHASING, State.CAUGHT_OUT, State.CHARGING]
	_hear_body()


# ------------------------------------------------------------ never wedged

const STUCK_BASH := 4.0     # no progress this long: it bursts whatever's in the way
const STUCK_RESET := 8.0    # still no progress: it gives up and re-hides somewhere unseen
var _stuck_pos := Vector3.INF
var _stuck_t := 0.0


## It walks a route on its own feet: a door that won't give, a doorway it
## can't fit, a bad link. If it makes no headway for a few seconds, it breaks
## the door down, and failing that it quietly turns up folded into another
## spot out of your sight. Returns true when it has taken the frame.
func _check_stuck(delta: float, seen: bool) -> bool:
	_door_idle(delta)
	var walking: bool = state in [State.CRAWLING, State.HUNTING, State.CHASING] and not in_run \
		and path_i < path.size() and listen_t <= 0.0 and _hold <= 0.0 \
		and _probe.is_empty() and _strike_t < 0.0 and hunt_wind <= 0.0
	if not walking:
		_stuck_t = 0.0
		_stuck_pos = Vector3.INF
		return false
	if _stuck_pos == Vector3.INF or global_position.distance_to(_stuck_pos) > 0.5:
		_stuck_pos = global_position
		_stuck_t = 0.0
		return false
	_stuck_t += delta
	if _stuck_t > STUCK_BASH and _stuck_t - delta <= STUCK_BASH:
		if game.has_method("_note"):
			game._note("STUCK at %s (door %s): bursting through" % [global_position.snapped(Vector3.ONE * 0.1), _door != null])
		if _door != null and is_instance_valid(_door):
			_door.bash()
		# and step on past the waypoint it's wedged on
		if path_i < path.size() - 1:
			path_i += 1
	if _stuck_t > STUCK_RESET and (not seen or _stuck_t > STUCK_RESET + 12.0):
		_stuck_t = 0.0
		_stuck_pos = Vector3.INF
		_unstick()
		return true
	return false


var _idle_t := 0.0
var _idle_pos := Vector3.INF


## Standing still in a doorway for more than a couple of seconds (anything
## but folded up as a prop): it steps clear, so it never plugs the way.
func _door_idle(delta: float) -> void:
	if in_run or not game.has_method("doorway_near") or state in [State.HIDING, State.REFOLDING, State.POUNCING, State.GONE, State.CHARGING]:
		_idle_t = 0.0
		return
	if _idle_pos != Vector3.INF and global_position.distance_to(_idle_pos) < 0.12 and game.doorway_near(global_position):
		_idle_t += delta
	else:
		_idle_t = 0.0
		_idle_pos = global_position
		return
	if _idle_t < 2.5:
		return
	_idle_t = 0.0
	var out: Vector3 = game.clear_point(global_position)
	if game.has_method("_note"):
		game._note("parked in a doorway at %s: stepping clear" % global_position.snapped(Vector3.ONE * 0.1))
	match state:
		State.HUNTING:
			_go(out, "search")
		State.CHASING:
			_last_seen = out
			path = game.path_between(global_position, out)
			path_i = 0
			run_segs = []
		State.WATCHING:
			watch_t = 0.0
		State.CRAWLING, State.CAUGHT_OUT:
			var s := _hide_spot(global_position, 0.0, true)
			if s >= 0:
				errand = "hide"
				target_spot = s
				_start_path(game.spots[s].pos, SNEAK_SPEED)


## Out of your sight, away from you: folds into a spot that isn't in view.
func _unstick() -> void:
	var you: Vector3 = game.player.global_position
	var cands := []
	for i in game.spots.size():
		if not game.spot_usable(i):
			continue
		var p: Vector3 = game.spots[i].pos
		if p.distance_to(you) < 7.0 or game.is_spot_seen(p):
			continue
		cands.append([p.distance_to(global_position) + randf() * 4.0, i])
	if cands.is_empty():
		return
	cands.sort_custom(func(a, b): return a[0] < b[0])
	if game.has_method("_note"):
		game._note("STUCK for good: re-hiding at spot %d" % cands[0][1])
	if state == State.CHASING:
		game.on_chase_ended()
	elif state == State.HUNTING:
		game.on_hunt_ended()
	growl.stop()
	_door = null
	abort_run()
	place_at(cands[0][1])
	state = State.HIDING
	errand = ""
	path = PackedVector3Array()
	path_i = 0
	run_segs = []
	tick = game.move_interval


# ------------------------------------------------------------ the tree's leaves
# Checks (bt_is_*, bt_seen...) only look. Actions return true when this
# frame's thinking is done, false to let the tree try the next branch.

func bt_is_hiding() -> bool: return state == State.HIDING
func bt_is_charging() -> bool: return state == State.CHARGING
func bt_is_crawling() -> bool: return state == State.CRAWLING
func bt_is_caught_out() -> bool: return state == State.CAUGHT_OUT
func bt_is_refolding() -> bool: return state == State.REFOLDING
func bt_is_chasing() -> bool: return state == State.CHASING
func bt_is_hunting() -> bool: return state == State.HUNTING
func bt_is_watching() -> bool: return state == State.WATCHING
func bt_seen() -> bool: return _seen
func bt_hunt_winding() -> bool: return hunt_wind > 0.0
func bt_move_due() -> bool: return tick <= 0.0
func bt_seen_on_errand() -> bool: return _seen and errand != "hide"


## The groan before a hunt; when it's done, the hunt starts.
func bt_wind_hunt() -> bool:
	hunt_wind -= _dt
	if hunt_wind <= 0.0:
		_start_hunt()
	_bail = true
	return true


## Being stared at: holds its breath, then may give up the spot. Done if
## that moved it on.
func bt_stare_down() -> bool:
	_stare(_dt, _seen, _dist)
	_bail = state != State.HIDING
	return _bail


func bt_hold_still() -> bool:
	close_unseen = 0.0
	_bail = true
	return true


## Unwatched: the move timer runs (twice as fast in the dark once it has
## learned that), and close enough for long enough it charges.
func bt_close_in() -> bool:
	var boost := 1.0
	if game.brain.has("dark") and (not game.player.beam_on()):
		boost = 2.0
	tick -= _dt * game.agitation * boost
	if _dist < game.pounce_range:
		close_unseen += _dt
		if close_unseen > game.close_grace:
			_start_charge()
			_bail = true
			return true
	else:
		close_unseen = 0.0
	return false


func bt_reset_move_timer() -> bool:
	tick = game.move_interval * randf_range(0.75, 1.25)
	return true


func bt_errand() -> bool: return _maybe_errand()
func bt_go_watch() -> bool: return _maybe_watch()


## It has been far from you too long (FarmHunt.lost_you): it goes to find
## you. See _relocate.
func bt_lost_you() -> bool: return game.has_method("lost_you") and game.lost_you(self)
func bt_relocate() -> bool: return _relocate()


func bt_creep() -> bool:
	creep()
	return true


func bt_wait() -> bool: return true


## Caught in the light mid-charge: it holds still again.
func bt_freeze_in_light() -> bool:
	growl.stop()
	state = State.HIDING
	close_unseen = -1.5
	tick = game.move_interval
	_bail = true
	return true


func bt_charge_on() -> bool:
	charge_t -= _dt
	if charge_t <= 0.0:
		if _can_grab():
			game.on_pounce(self)
		else:
			charge_t = 0.2   # not in the same space as you (a wall, a floor): no grab
	return true


func bt_caught_out() -> bool:
	_caught_out()
	_bail = true
	return true


func bt_follow_path() -> bool:
	_follow_path(_dt)
	return true


## Frozen, half unfolded, eyes on you.
func bt_frozen() -> bool:
	act_t -= _dt
	if _fleeing_now() and _dist > 2.0 and game.brain.on_fled():
		_note_flee()
		if _pursue(_dist):
			return true
	if act_t <= 0.0:
		_after_caught(_dist)
	return true


## Crouch over the spot, curl up, swell, drag the skin over (the same fold
## as the viewer); the hide changes in blotches at the end.
func bt_refold() -> bool:
	var delta := _dt
	_blend = minf(_blend + delta / (4.5 if not _gather.is_empty() else 4.0), 1.0)
	var s: Dictionary = game.spots[target_spot]
	global_position = global_position.lerp(s.pos, minf(delta * 1.5, 1.0))
	if _refold_yaw != INF:
		rotation.y = lerp_angle(rotation.y, _refold_yaw, minf(delta * 4.0, 1.0))
	motion.drive(delta, CreatureBody.fold(_from_pose, Poses.get_pose(refold_kind), _blend, _gather))
	set_exposed(0.0)
	# the hide blotches in facing the room, the back staying flesh
	# (Props.FLESH_CUT), aimed as place_at will aim it when it settles
	var face: Vector3 = s.view - s.pos
	face.y = 0.0
	for m in mats.values():
		m.set_shader_parameter("mimic_origin", global_position)
		m.set_shader_parameter("mimic_face", face.normalized())
	creature.set_flesh_mix(1.0 - smoothstep(0.72, 1.0, _blend))
	if _blend >= 1.0:
		state = State.HIDING
		tick = game.move_interval
		kind = ""  # force a full re-skin and new collider
		if game.spot_owner.get(target_spot) == self:
			game.spot_owner.erase(target_spot)
		place_at(target_spot, refold_kind)
		target_spot = -1
		_refold_yaw = INF
		errand = ""
		if quiet:
			quiet = false
			game.on_hunt_ended()
	return true


func bt_chase() -> bool:
	_chase(_dt, _dist)
	return true


func bt_hunt() -> bool:
	_hunt(_dt)
	return true


## Only the middle of the beam counts: the spill just catches its eyes.
func bt_watch() -> bool:
	_watch(_dt, game.is_mimic_seen(self, 15.0), _dist)
	return true


## What its body bumped and leaned on this frame (CreatureMotion.events):
## a lamp rocking on its base, a table knocked, its ribs scraping a door frame.
func _hear_body() -> void:
	if motion == null or motion.events.is_empty():
		return
	for e in motion.events:
		var hush := -8.0 if quiet else 0.0
		match e[0]:
			"knock":
				game.play_at(game.snd["creak"], e[1], -3.0 + hush)
			"touch":
				game.play_at(game.snd["cloth"], e[1], -6.0 + hush)
			"squeeze":
				game.play_at(game.snd["creak"], e[1], -5.0 + hush)
			"scrape":
				game.play_at(game.snd["cloth"], e[1], -12.0 + hush)
	motion.events.clear()


# ------------------------------------------------------------ ordinary creeping

func _start_charge() -> void:
	state = State.CHARGING
	charge_t = game.charge_time
	growl.play()


## Slip into a free, unwatched spot. It stalks smartly: it heads for where
## you will have to go (the next task on the list) as much as for you, and
## likes spots behind your back. When it leaves, the "prop" it was simply
## isn't there any more, and the only clue is a soft shift where it used to be.
func creep() -> void:
	# out on the farm its cover is further apart (FarmHunt.max_hop)
	var hop: float = game.max_hop if "max_hop" in game else MAX_HOP
	if "far_t" in game and game.far_t >= game.far_after():
		hop *= 2.0   # lost you: longer hops toward where you are
	if not _creep(hop, 0.5):
		_creep(hop * 1.7, -0.5, 4.0)  # boxed in: take a longer way round


func _creep(max_hop: float, min_gain: float, min_dist := 1.4) -> bool:
	var me: Vector3 = global_position
	var you: Vector3 = game.player.global_position
	var lure: Vector3 = game.lure_point()
	var here_you: float = game.flat_dist(me, you)
	var here_lure: float = game.flat_dist(me, lure)
	var facing: Vector3 = game.player.forward()
	var cands := []
	for i in game.spots.size():
		if not game.spot_usable(i):
			continue
		var s: Dictionary = game.spots[i]
		var pd: float = game.flat_dist(s.pos, you)
		var ld: float = game.flat_dist(s.pos, lure)
		if pd < min_dist or s.pos.distance_to(me) > max_hop:
			continue
		var amb: float = game.ambush_bonus(s.pos) if game.has_method("ambush_bonus") else 0.0
		if amb < 0.25 and pd >= here_you - min_gain and ld >= here_lure - min_gain:
			continue
		if game.is_spot_seen(s.pos):
			continue
		var route_w := 1.4 if game.brain.has("route") else 0.8
		var cost: float = s.pos.distance_to(me) * 0.5 + ld * route_w + pd * 0.4 + randf() * 1.5
		var to: Vector3 = s.pos - you
		to.y = 0.0
		var dot := to.normalized().dot(Vector3(facing.x, 0, facing.z).normalized())
		if game.brain.has("sides"):
			if absf(dot) < 0.45:
				cost -= 1.5  # it learned you check behind you: comes in from the side
		elif dot < 0.0:
			cost -= 1.5
		cost -= amb * 5.0  # waits where you tend to go next
		cands.append([cost, i])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	# it walks there for real, so it only picks a spot it can reach by a
	# route you can't see right now
	for c in cands:
		var route: PackedVector3Array = game.path_between(me, game.spots[c[1]].pos)
		if game.get("last_unreachable") == true:
			continue   # behind a shut door or a wall: never through it
		if _route_hidden(me, route):
			_sneak_to(c[1], route)
			return true
	return false


## True if no point along the route is in your view at the moment.
func _route_hidden(from: Vector3, route: PackedVector3Array) -> bool:
	var a := from
	for b in route:
		var n := maxi(1, int(a.distance_to(b) / 0.6))
		for k in n + 1:
			var p := a.lerp(b, float(k) / n)
			if game.is_point_seen(p + Vector3(0, 0.8, 0)):
				return false
		a = b
	return true


# ------------------------------------------------------------ going to find you

## Lost you for a long while: the director leashes it to roughly where you
## are, and it goes there. Unfolds (the one soft shift), then lopes while
## it's a long way off you and creeps once it's close, by its own ways where
## they're quicker, and folds into a spot a sensible distance from you. The
## whole way has to be out of your sight, or it doesn't go.
func _relocate() -> bool:
	game.leash("lost you")
	var cand: Array = game.relocate_spots(self)
	if game.has_method("_note"):
		game._note("relocate: %d candidate spots" % cand.size())
	for i in cand.slice(0, 8):
		var route: PackedVector3Array = game.path_between(global_position, game.spots[i].pos, true)
		var segs: Array = game.last_runs.duplicate()
		if game.get("last_unreachable") == true:
			continue
		if route.is_empty() or not _route_hidden_runs(global_position, route, segs):
			continue
		game.on_relocate(self, i, route)
		game.play_at(game.snd["shift"], global_position + Vector3(0, 0.5, 0), -3.0)
		_start_path(game.spots[i].pos, SNEAK_SPEED)
		path = route
		run_segs = segs
		errand = "relocate"
		target_spot = i
		game.spot_owner[i] = self
		return true
	if "_reloc_cd" in game:
		game._reloc_cd = 6.0   # nowhere it can get to unseen just now: try again shortly
	return false


## Like _route_hidden, but the legs inside its own ways don't count (you
## can't see into a wall); their mouths do.
func _route_hidden_runs(from: Vector3, route: PackedVector3Array, segs: Array) -> bool:
	var a := from
	for k in route.size():
		var b := route[k]
		var inside := false
		for sg in segs:
			if k > sg[0] and k < sg[1]:
				inside = true
		if not inside:
			var n := maxi(1, int(a.distance_to(b) / 0.6))
			for j in n + 1:
				if game.is_point_seen(a.lerp(b, float(j) / n) + Vector3(0, 0.8, 0)):
					return false
		a = b
	return true


## A leg of the path inside one of its own ways: out of sight, at the way's
## own pace, every scrape and drag coming from exactly where it is. At the
## far mouth it waits, quiet, until nobody's looking, then climbs out (the
## last leg, walked as usual). True when this frame's step is done here.
func _run_leg(delta: float) -> bool:
	if run_segs.is_empty():
		return false
	var sg = null
	for x in run_segs:
		if path_i > x[0] and path_i <= x[1]:
			sg = x
	if sg == null:
		if in_run:
			_emerge()
		return false
	var r: Dictionary = sg[2]
	if path_i == sg[1]:
		# the mouth: out, if nobody's watching it or standing in it
		if not in_run:
			return false
		var out := path[path_i]
		var you: Vector3 = game.player.global_position
		if game.is_point_seen(global_position + Vector3(0, 0.6, 0)) or game.is_point_seen(out + Vector3(0, 0.8, 0)) \
				or (you.distance_to(out) < 1.2 and game.player.hidden == ""):
			_run_wait += delta
			_run_sounds(delta, r, true)
			return true
		_emerge()
		return false
	if not in_run:
		_enter_run(r)
	var target := path[path_i]
	var to := target - global_position
	var step := float(r.speed) * delta
	if to.length() <= step:
		global_position = target
		path_i += 1
	else:
		global_position += to / to.length() * step
		if Vector2(to.x, to.z).length() > 0.05:
			rotation.y = atan2(to.x, to.z)
	_run_sounds(delta, r, false)
	return true


func _enter_run(r: Dictionary) -> void:
	in_run = true
	_run = r
	_run_wait = 0.0
	_run_snd = 0.4
	game.play_at(game.snd[r.snd], global_position + Vector3(0, 0.6, 0), -4.0)
	visible = false
	if collider != null:
		collider.collision_layer = 0
	if game.has_method("on_run"):
		game.on_run(self, r, true)


func _emerge() -> void:
	if not in_run:
		return
	var r := _run
	in_run = false
	_run = {}
	visible = true
	if collider != null:
		collider.collision_layer = Props.LAYER_MIMIC
	game.play_at(game.snd[r.snd], global_position + Vector3(0, 0.6, 0), -4.0)
	if game.has_method("on_run"):
		game.on_run(self, r, false)


## At the near side of a window on its path: start through it.
func _maybe_vault() -> bool:
	if vault != null:
		return true
	if path_i <= 0 or path_i >= path.size() or not game.has_method("window_leg"):
		return false
	var a := path[path_i - 1]
	var b := path[path_i]
	var w = game.window_leg(a, b)
	if w == null or game.flat_dist(global_position, a) > 0.6:
		return false
	_door = null
	vault = WindowVault.new(self, w, a, b, state == State.CHASING)
	return true


func _vault_tick(delta: float) -> void:
	# driven off it (the flare), or grabbed you, or folded away: out of the frame
	if not (state in [State.CHASING, State.HUNTING, State.CRAWLING]):
		vault.abort()
		vault = null
		return
	if vault.tick(delta):
		vault = null
		path_i = mini(path_i + 1, path.size())
		_from_pose = creature.pose
		_blend = 0.6
		_landed = motion.landed
		_unfurled = motion.unfurled
		repath_t = 0.0
		_stuck_pos = Vector3.INF
		_stuck_t = 0.0
	_hear_body()


## Back out of whatever way it was in, where it is (dev resets, re-hiding).
func abort_run() -> void:
	if vault != null:
		vault.abort()
		vault = null
	in_run = false
	_run = {}
	run_segs = []
	visible = true
	if collider != null:
		collider.collision_layer = Props.LAYER_MIMIC


## In the wall, under the boards, behind the hedge: a scrape now and then,
## from where it really is. Waiting at a mouth, slower and softer.
func _run_sounds(delta: float, r: Dictionary, waiting: bool) -> void:
	_run_snd -= delta
	if _run_snd > 0.0:
		return
	_run_snd = randf_range(2.2, 4.0) if waiting else randf_range(0.9, 1.6)
	game.play_at(game.snd[r.snd], global_position + Vector3(0, 0.4, 0), -14.0 if waiting else -8.0)


## Unfold, walk the route on soft feet, and fold into the new spot. The old
## "prop" is simply gone; the soft shift as it unfolds is the only sound.
func _sneak_to(i: int, route: PackedVector3Array) -> void:
	game.play_at(game.snd["shift"], global_position + Vector3(0, 0.5, 0), -3.0)
	errand = "sneak"
	target_spot = i
	_start_path(game.spots[i].pos, SNEAK_SPEED)
	path = route
	run_segs = []
	# hold the spot so nothing else takes it on the way
	game.spot_owner[i] = self


# ------------------------------------------------------------ errands

## Now and then, if you've got lights on, it goes to put them out.
func _maybe_errand() -> bool:
	var chance := 0.14 + (0.25 if game.brain.has("switches") else 0.0)
	if randf() > chance or not game.power_on:
		return false
	var lit: Array = game.lit_rooms()
	if lit.is_empty():
		return false
	# prefer the light you're standing in
	var room = game.room_at(game.player.global_position)
	if room == null or not (room in lit):
		room = lit.pick_random()
	var target: Vector3
	if randf() < 0.3 and game.fx.breaker != Vector3.ZERO:
		errand = "breaker"
		target = game.fx.breaker
	else:
		errand = "switch"
		errand_room = room
		target = room.switch
	target = game.stand_point(target)
	if game.is_point_seen(target + Vector3(0, 0.5, 0)):
		return false
	_start_path(target, CRAWL_SPEED)
	return true


## Sometimes, instead of moving to a new disguise, it goes to stand in a
## dark doorway near you and watches. It only picks a doorway it can reach
## without being seen, in a room with the light off, that can see you.
## Each time you catch it at it, it watches from further back.
func _maybe_watch() -> bool:
	if game.watch_cd > 0.0 or game.player.hidden != "" or randf() > 0.3 \
			or (game.director != null and not game.director.can_watch()):
		return false
	var eye: Vector3 = game.player.camera.global_position
	var you = game.room_at(eye)
	var far: float = 4.0 + minf(0.8 * game.brain.uses.get("caught_watching", 0), 3.0)
	var picks := []
	for id in game.nav_pos:
		var q0: Vector3 = game.nav_pos[id]
		var r = game.room_at(q0)
		if r == you or game.room_lit(r):
			continue
		# from the doorway node, edge toward you until it can just see you
		# round the frame, staying out of your room
		var step: Vector3 = Vector3(eye.x - q0.x, 0, eye.z - q0.z).normalized() * 0.25
		for k in 7:
			var q: Vector3 = q0 + step * k
			if game.room_at(q) == you and you != null:
				break
			var d: float = game.flat_dist(q, eye)
			if d < far or d > far + 5.0:
				break
			if game.has_line_of_sight(q + Vector3(0, 1.6, 0)):
				if not game.is_point_seen(q + Vector3(0, 1.0, 0)):
					picks.append(q)
				break
	if picks.is_empty():
		return false
	game.watch_cd = randf_range(50.0, 80.0)
	errand = "watch"
	_start_path(picks.pick_random(), SNEAK_SPEED)
	return true


## The director wants a breather: break off and go "backstage", into a
## disguise far from you. A chase isn't broken off.
func withdraw() -> void:
	if in_run:
		return   # it's in one of its own ways: it comes out where it was going
	match state:
		State.HUNTING:
			hunt_t = 0.0
		State.WATCHING:
			watch_t = 0.0
		State.CRAWLING:
			if errand == "watch":
				var s := _hide_spot(global_position, 0.0, true)
				errand = "hide"
				target_spot = s
				_start_path(game.spots[s].pos if s >= 0 else global_position, SNEAK_SPEED)


func _watch(delta: float, seen: bool, dist: float) -> void:
	watch_t -= delta
	_blend = minf(_blend + delta / 0.8, 1.0)
	set_exposed(1.0)
	var to: Vector3 = game.player.global_position - global_position
	rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(delta * 3.0, 1.0))
	# stock still but for the head, now and then cocking to one side
	var p := Poses.listen(sin(t * 0.37) * 0.15, 0.2 + 0.15 * sin(t * 0.23))
	motion.drive(delta, CreatureBody.blend(_from_pose, p, _blend) if _blend < 1.0 else p, 1.0)
	if seen:
		game.brain.on_trick("caught_watching")
		game.on_caught_in_act()
		# near something it could pass for, it tries to become it right
		# there, in your light. Otherwise (and more, the more you catch it)
		# it bolts.
		var near_spot := -1
		for i in game.spots.size():
			if game.spot_usable(i) and global_position.distance_to(game.spots[i].pos) < 2.2:
				near_spot = i
				break
		var blend_chance: float = 0.6 - 0.12 * game.brain.uses.get("caught_watching", 0)
		if near_spot >= 0 and randf() < blend_chance:
			_begin_refold(near_spot)
		else:
			game.play_at(game.snd["hiss"], global_position + Vector3(0, 1.4, 0))
			var s := _hide_spot(global_position, 0.0, true)
			errand = "hide"
			target_spot = s
			state = State.CRAWLING
			_start_path(game.spots[s].pos if s >= 0 else global_position, BOLT_SPEED)
		return
	if dist < 3.0 or watch_t <= 0.0:
		# you came too close, or it's seen enough: it slips away
		var s := _hide_spot(global_position, 0.0, true)
		errand = "hide"
		target_spot = s
		state = State.CRAWLING
		_start_path(game.spots[s].pos if s >= 0 else global_position, SNEAK_SPEED)


func _start_path(target: Vector3, spd: float) -> void:
	path = game.path_between(global_position, target)
	path_i = 0
	run_segs = []
	speed = spd
	_release_spot()
	_unskin = state == State.HIDING
	if state == State.HIDING:
		# unfold out of the disguise: a shuffle you might just hear
		game.play_at(game.snd["creak"], global_position + Vector3(0, 0.5, 0), -2.0)
	state = State.CRAWLING
	set_exposed(0.0 if _unskin else 1.0)
	_from_pose = creature.pose
	_blend = 0.0


func _follow_path(delta: float) -> void:
	_blend = minf(_blend + delta / 0.4, 1.0)
	if _hold > 0.0:
		_hold -= delta
		_animate_gait(delta, 0.0)
		return
	var lost: bool = "far_t" in game and game.far_t >= game.far_after()
	if (errand == "relocate" or (errand == "sneak" and lost)) and not in_run:
		# a long way off you: it lopes, then slows to a creep as it gets near
		var far: bool = game.flat_dist(global_position, game.player.global_position) > LOPE_AWAY
		speed = LOPE_SPEED if far else SNEAK_SPEED
	if speed < 2.5 and _blend >= 1.0 and randf() < delta * 0.3 and not in_run:
		_hold = randf_range(0.5, 1.8)
	if _run_leg(delta):
		return
	if _maybe_vault():
		return
	if path_i >= path.size():
		_arrive()
		return
	var target := path[path_i]
	var to := target - global_position
	to.y = 0.0
	if to.length() > 0.05 and _door_in_way(to.normalized(), delta):
		_animate_gait(delta, 0.0)
		return
	var step := speed * delta
	if to.length() <= step:
		global_position = Vector3(target.x, _floor_y(target), target.z)
		path_i += 1
	else:
		_advance(target, step)
		var want := atan2(to.x, to.z)
		rotation.y = lerp_angle(rotation.y, want, minf(delta * 8.0, 1.0))
	_animate_gait(delta, speed)


## One step of `step` metres toward `target` across the floor. Between
## floors (stairs, a ladder, a drop) its height follows the slope of the
## leg it's on, so it climbs as it goes instead of popping up at the end.
func _advance(target: Vector3, step: float) -> void:
	var to := target - global_position
	var flat := Vector2(to.x, to.z)
	var d := flat.length()
	if d < 0.0001:
		return
	global_position += Vector3(flat.x, 0.0, flat.y) / d * step
	var ty := _floor_y(target)
	if absf(ty - global_position.y) > 0.001:
		global_position.y = move_toward(global_position.y, ty, absf(ty - global_position.y) * minf(step / d, 1.0))


## The floor height a waypoint stands on (the old house had only one).
func _floor_y(p: Vector3) -> float:
	return p.y if "multi_floor" in game and game.multi_floor else 0.0


## Doors (Amnesia-style, PhysDoor): a shut or half-shut door in its way
## stops it. It lays a hand on the leaf and pushes, slowly and quietly
## when it's sneaking, hard when it's hunting or chasing. If you're holding
## the door shut it strains against you (thumps, the door shudders in your
## hands); hunting, it smashes through after a couple of seconds; sneaking,
## it gives up and goes another way. It never closes a door behind itself:
## a door left ajar that you shut is a trace that it came through.
var _door: PhysDoor = null
var _door_t := 0.0
var _door_thump := 0.0


func _door_in_way(dir: Vector3, delta: float) -> bool:
	var d := PhysDoor.blocking(global_position + Vector3(0, 0.1, 0), global_position + dir * 0.75)
	if d == null:
		_door = null
		_door_t = 0.0
		return false
	if d != _door:
		_door = d
		_door_t = 0.0
		_door_thump = 0.0
	_door_t += delta
	var angry := state == State.CHASING or state == State.HUNTING
	# a hand flat on the door, as it feels for the gap
	if motion != null and fmod(_door_t, 0.8) < delta:
		var tip := d.tip()
		var mid := d.global_position.lerp(tip, 0.75) + Vector3(0, 1.2, 0)
		var n := global_position - mid
		n.y = 0.0
		motion.feel(mid, n.normalized(), 0.8)
	if d.held or d.barred():
		_door_thump -= delta
		if _door_thump <= 0.0:
			_door_thump = randf_range(0.35, 0.7) if angry else randf_range(0.9, 1.6)
			d.shove(1.6 if angry else 0.6)
			HandSfx.play(game, "shove", d.tip() + Vector3(0, 1.0, 0), -2.0 if angry else -10.0, randf_range(0.8, 1.0), 5.0)
			if game.player != null:
				game.player.shake = maxf(game.player.shake, 0.35 if angry else 0.15)
		# furniture across it takes longer to shift than your arms
		if angry and _door_t > (5.5 if d.barred() else 2.2):
			d.bash()
		elif not angry and _door_t > 3.5:
			# something is holding it. It lets go and goes another way.
			_door_t = 0.0
			withdraw()
		return true
	# pushing it open: a creak if it hurries
	d.shove((5.0 if angry else 1.4) * delta)
	return true


## Walking on its own feet (CreatureMotion plants them and keeps the gait
## clock): slow and stooped when it prowls, bent nearly double when it runs,
## folding up to get through doorways.
func _animate_gait(delta: float, spd: float) -> void:
	var l := Poses.life(t, _seed)
	var look := l.x
	# when you're in front of it, its head turns to follow you
	var to: Vector3 = game.player.global_position - global_position
	var ang := angle_difference(rotation.y, atan2(to.x, to.z))
	if to.length() < 9.0 and absf(ang) < 1.6:
		look = lerpf(look, clampf(ang, -1.0, 1.0), 0.8)
	# snap: pick a new heading for the head only when it's far off, then get
	# there in a tenth of a second
	if absf(look - _look_to) > 0.35 or randf() < delta * 0.5:
		_look_to = look
	_look = move_toward(_look, _look_to, delta * 9.0)
	look = _look
	var p := motion.walk_pose(spd, look, l.y)
	var want := CreatureBody.blend(_from_pose, p, _blend, CreatureBody.UNFOLD) if _blend < 1.0 else p
	if _unskin:
		creature.set_flesh_mix(smoothstep(0.0, UNSKIN, _blend))
		if _blend >= UNSKIN:
			_unskin = false
			set_exposed(1.0)
	motion.drive(delta, want, smoothstep(0.6, 1.0, _blend), CreatureMotion.GAIT)
	if motion.landed != _landed:
		_landed = motion.landed
		if not quiet:
			# walking, searching, it's careful: soft pads you only catch
			# close by. Only running, the chase, does it come down heavy.
			var running := state == State.CHASING or spd >= CHASE_SPEED - 0.1
			steps.volume_db = 0.0 if running else (-24.0 if errand == "sneak" else (-21.0 if errand == "relocate" else -15.0))
			steps.pitch_scale = randf_range(0.5, 0.62) * (1.0 if running else 1.15)
			steps.play()
	if motion.unfurled != _unfurled:
		# through a doorway: the ribs snap back open behind it
		_unfurled = motion.unfurled
		game.play_at(game.snd["shift"], global_position + Vector3(0, 1.6, 0), -6.0 if quiet else 0.0)


func _arrive() -> void:
	match errand:
		"switch":
			game.cut_room_light(errand_room)
		"breaker":
			game.cut_power()
	if errand == "switch" or errand == "breaker":
		# then off to hide somewhere near
		var s := _hide_spot(global_position, 6.0, false)
		if s >= 0:
			errand = "hide"
			target_spot = s
			_start_path(game.spots[s].pos, CRAWL_SPEED)
			return
	if errand == "watch":
		errand = ""
		state = State.WATCHING
		watch_t = randf_range(8.0, 14.0)
		_from_pose = creature.pose
		_blend = 0.0
		return
	if target_spot >= 0 and game.flat_dist(global_position, game.spots[target_spot].pos) > 1.5:
		# it couldn't get there (a door shut on the way): no folding into a
		# spot on the far side of a wall
		if game.spot_owner.get(target_spot) == self:
			game.spot_owner.erase(target_spot)
		target_spot = -1
	if (errand == "sneak" or errand == "hide" or errand == "relocate") and target_spot >= 0 \
			and (game.spot_usable(target_spot) or game.spot_owner.get(target_spot) == self):
		_begin_refold(target_spot)
		return
	_settle()


## Fold into the spot it walked to: body first, then the organs (FOLD).
func _begin_refold(i: int) -> void:
	game.spot_owner[i] = self
	state = State.REFOLDING
	target_spot = i
	refold_kind = game.brain.pick_kind(game.allowed_kinds(i))
	creature.set_skin(Poses.skin(refold_kind))
	mats = creature.mats
	set_exposed(1.0)
	_from_pose = creature.pose
	_gather = Poses.gather_for(refold_kind)
	_blend = 0.0
	var d: Vector3 = game.spots[i].view - game.spots[i].pos
	_refold_yaw = atan2(d.x, d.z)


## Back into a disguise at the end of an errand or a bolt.
func _settle() -> void:
	var s := target_spot if target_spot >= 0 and game.spot_usable(target_spot) else _hide_spot(global_position, 99.0, false)
	target_spot = -1
	errand = ""
	if quiet:
		quiet = false
		game.on_hunt_ended()
	state = State.HIDING
	tick = game.move_interval
	if s >= 0:
		place_at(s)


func _hide_spot(near: Vector3, within: float, far_from_player: bool) -> int:
	var best := -1
	var best_d := INF
	for i in game.spots.size():
		if not game.spot_usable(i):
			continue
		var p: Vector3 = game.spots[i].pos
		if game.is_spot_seen(p):
			continue
		var d := near.distance_to(p)
		if far_from_player:
			d = -game.flat_dist(p, game.player.global_position)
		elif d > within:
			continue
		if d < best_d:
			best_d = d
			best = i
	return best


# ------------------------------------------------------------ caught in the act

func _caught_out() -> void:
	if target_spot >= 0 and game.spot_owner.get(target_spot) == self:
		game.spot_owner.erase(target_spot)
	errand = ""
	state = State.CAUGHT_OUT
	# the more you've run from it, the quicker it knows what it's looking at
	act_t = clampf(1.3 - 0.1 * game.brain.flee_habit, 0.9, 1.3)
	game.play_at(game.snd["hiss"], global_position + Vector3(0, 0.6, 0))
	game.on_caught_in_act()


## Running away the moment you see it, fast and straight away from it.
func _fleeing_now() -> bool:
	var v: Vector3 = game.player.velocity
	v.y = 0.0
	if v.length() < 1.8:
		return false
	var away: Vector3 = game.player.global_position - global_position
	away.y = 0.0
	return away.length() > 0.1 and v.normalized().dot(away.normalized()) > 0.5


func _note_flee() -> void:
	if game.has_method("_note"):
		game._note("it: you ran (habit %.1f) at %.1f m" % [game.brain.flee_habit, _dist])


## "Walking away works" is something it learns to stop believing. Each time
## you run the moment you see it, it commits a little more to what a runner
## gives off (a loud, straight line): from 2 flees it follows you if you're
## near; from 3 it goes after your sound and trail (it hunts, tailing you);
## from 5 it chases you from across the room. Up to date with a fair
## streak: the habit wears off, and it's capped when you're struggling.
func _pursue(dist: float) -> bool:
	var h: float = game.brain.flee_habit
	if "_easing" in game and game._easing:
		h = minf(h, 2.0)
	if h < 2.0:
		return false
	var why := ""
	if dist < 5.0 or (h < 3.0 and dist < 12.0) or (h >= 5.0 and dist < 16.0):
		_start_chase()
		why = "chasing the runner"
	else:
		_start_hunt()
		hunt_t = maxf(hunt_t, 25.0)
		alert = 1.2
		_last_ear = game.player.global_position
		_go(game.player.global_position, "track")
		growl.play()
		why = "following the runner's sound and trail"
	if game.has_method("_note"):
		game._note("it: %s (habit %.1f)" % [why, h])
	return true


## After the stare: refold right there (pretending you didn't see that),
## bolt for somewhere dark, or, if you're close, come for you.
func _after_caught(dist: float) -> void:
	if _fleeing_now() and dist > 2.0 and game.brain.on_fled():
		_note_flee()
	if _fleeing_now() and dist > 2.0 and _pursue(dist):
		return
	var near_spot := -1
	for i in game.spots.size():
		if game.spot_usable(i) and global_position.distance_to(game.spots[i].pos) < 2.5:
			near_spot = i
			break
	if dist < 4.5:
		state = State.CHASING
		_last_seen = game.player.global_position
		chase_t = 0.0
		lost_t = 0.0
		repath_t = 0.0
		growl.play()
		game.on_chase_started()
	elif near_spot >= 0 and randf() < 0.6:
		state = State.REFOLDING
		target_spot = near_spot
		refold_kind = game.brain.pick_kind(game.allowed_kinds(near_spot))
		creature.set_skin(Poses.skin(refold_kind))
		mats = creature.mats
		set_exposed(1.0)
		_from_pose = creature.pose
		_gather = Poses.gather_for(refold_kind)
		_blend = 0.0
	else:
		var s := _hide_spot(global_position, 0.0, true)
		errand = "hide"
		target_spot = s
		state = State.CRAWLING  # already unfolded: no shuffle
		_start_path(game.spots[s].pos if s >= 0 else global_position, BOLT_SPEED)


func _chase(delta: float, dist: float) -> void:
	chase_t += delta
	repath_t -= delta
	# it keeps tracking you while it can see you, or hear you, and runs to
	# where it last had you when it can't
	var me := global_position
	var has_you: bool = game.mimic_sees_player(self) or (dist < 7.0 and \
		(game.has_line_of_sight(me + Vector3(0, 1.4, 0)) or game.has_line_of_sight(me + Vector3(0, 0.6, 0))))
	if not has_you and game.mimic_hears_player(self):
		has_you = true
	if has_you and game.player.hidden == "":
		lost_t = 0.0
		_last_seen = game.player.global_position
	else:
		lost_t += delta
	if repath_t <= 0.0:
		repath_t = 0.4
		var goal_moved: bool = path.is_empty() or game.flat_dist(path[path.size() - 1], _last_seen) > 0.8 \
			or absf(_floor_y(path[path.size() - 1]) - _floor_y(_last_seen)) > 1.0
		if goal_moved:
			path = game.path_between(me, _last_seen)
			# you're on the far side of a window and the way round is long:
			# it may go straight through the glass (rare; WindowWays)
			if lost_t < 2.0 and game.has_method("dive_path"):
				var dp: PackedVector3Array = game.dive_path(me, _last_seen)
				if not dp.is_empty():
					path = dp
			path_i = 0
			run_segs = []
			# don't turn back for a doorway it's already standing in
			while path_i < path.size() - 1 and game.flat_dist(path[path_i], me) < 0.45:
				path_i += 1
	var searching := false
	if _maybe_vault():
		return
	if path_i < path.size():
		var target := path[path_i]
		var to := target - me
		to.y = 0.0
		var step := CHASE_SPEED * delta
		if to.length() > 0.05 and _door_in_way(to.normalized(), delta):
			pass
		elif to.length() <= step:
			path_i += 1
		else:
			_advance(target, step)
			rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(delta * 10.0, 1.0))
	elif lost_t > 0.0:
		searching = true
	if searching:
		# at the spot it last had you: stops, head swinging, listening
		var p := Poses.listen(sin(t * 1.6) * 1.0, sin(t * 2.1) * 0.4)
		motion.drive(delta, p, 1.0)
		_from_pose = p
		_blend = 0.0
	else:
		_blend = minf(_blend + delta / 0.35, 1.0)
		_animate_gait(delta, CHASE_SPEED)
	# only once you've really lost it, for a good while, does it give up,
	# and then it goes quiet and walks off to fold up somewhere new
	if (lost_t > CHASE_GIVE_UP and chase_t > CHASE_MIN) or chase_t > CHASE_MAX:
		growl.stop()
		game.on_chase_ended()
		errand = ""
		_from_pose = creature.pose
		_blend = 0.0
		_end_hunt()
		state = State.CRAWLING


# ------------------------------------------------------------ the flare, the strike

## Hit by the overcharge flare: it shrieks and flees somewhere far and dark.
func repel() -> void:
	if state == State.POUNCING or state == State.GONE:
		return
	growl.stop()
	if state == State.CHASING:
		game.on_chase_ended()
	hunt_wind = 0.0
	quiet = false
	steps.unit_size = 3.0
	state = State.HIDING
	close_unseen = 0.0
	tick = game.move_interval * (0.6 if game.brain.has("flare") else 1.5)
	var flee_dist := 4.5 if game.brain.has("flare") else 7.0
	var far := []
	for i in game.spots.size():
		if not game.spot_usable(i):
			continue
		var s: Dictionary = game.spots[i]
		if game.flat_dist(s.pos, game.player.global_position) > flee_dist and not game.is_spot_seen(s.pos):
			far.append(i)
	game.play_at(game.snd["shriek"], global_position + Vector3(0, 0.8, 0))
	if not far.is_empty():
		place_at(far.pick_random())


## The strike: it rears up out of whatever it was, opens, and lunges.
func pounce_at(cam: Camera3D) -> void:
	state = State.POUNCING
	growl.stop()
	_release_spot()
	set_exposed(1.0)
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var start := cam.global_position + fwd * 1.9
	start.y = 0.0
	global_position = start
	look_at(Vector3(cam.global_position.x, 0, cam.global_position.z), Vector3.UP, true)
	var from := creature.pose
	var tw := create_tween()
	tw.tween_method(func(k): motion.drive(get_process_delta_time(), CreatureBody.blend(from, Poses.rear(), k), 0.0, CreatureMotion.STRIKE), 0.0, 1.0, 0.22)
	var end := cam.global_position + fwd * 0.35
	end.y = 0.0
	tw.tween_property(self, "global_position", end, 0.14).set_ease(Tween.EASE_IN)


# ------------------------------------------------------------ hunting

## The groan first, from wherever it is. A couple of seconds later it unfolds.
func begin_hunt() -> void:
	hunt_wind = 2.2
	voice.stream = game.snd["call"]
	voice.unit_size = 14.0
	voice.play()


func _start_hunt() -> void:
	_start_path(global_position, HUNT_SPEED)
	state = State.HUNTING
	errand = ""
	hunt_t = game.hunt_length()
	listen_t = 0.8
	steps.unit_size = 3.0
	_last_room = game.room_at(global_position)
	_felt.clear()
	_probed.clear()
	_probe = {}
	_strike_t = -1.0
	_amb_waiting = false
	game.on_hunt_started()
	_pick_goal()


func _hunt(delta: float) -> void:
	hunt_t -= delta
	_blend = minf(_blend + delta / 0.6, 1.0)
	if in_run:
		# in one of its own ways: nothing to do but get through it
		hunt_t = maxf(hunt_t, 0.5)
		_run_leg(delta)
		return
	_amb_cd -= delta
	if goal_kind == "ambush" and not _amb_waiting and path_i >= path.size():
		_amb_waiting = true
		_amb_t = 45.0 if _amb_hatch != "" else 25.0
		lunge_t = -1.0
		if _amb_hatch != "" and game.has_method("hatch_ambush_begin"):
			game.hatch_ambush_begin(self, _amb_hatch)
		_breath_t = 2.0
		_frame_t = 3.0
		if game.has_method("_note"):
			game._note("it: lying in wait beside the doorway at %s" % game._where(_amb_door))
	if _amb_waiting:
		hunt_t = maxf(hunt_t, 5.0)
		if _ambush_wait(delta):
			return
	if game.mimic_sees_player(self):
		_start_chase()
		return
	if hunt_t <= 0.0:
		_end_hunt()
		return
	if _strike_t >= 0.0:
		# it touched something that wasn't the house. A beat, then it strikes.
		_strike_t -= delta
		if _strike_t < 0.0:
			game.on_found_hiding(self)
		return
	if not _probe.is_empty():
		_probe_tick(delta)
		return
	# breathing: if you're hidden right by it and not holding your breath
	var hid: String = game.player.hidden
	if hid != "" and not game.player.holding:
		var hh = game.hide_by_id(hid)
		if hh != null and game.flat_dist(global_position, hh.check) < 1.6:
			game.suspect(hid, delta * 0.4)
	# something new to go after?
	if game.has_method("heard_by"):
		if _graded_hearing(delta):
			return
	elif goal_kind != "sound" and game.mimic_hears_player(self):
		# one wet click, a beat with its head turned, then it goes
		game.play_at(game.snd["click"], global_position + Vector3(0, 1.7, 0), -8.0)
		game.suspect_near(game.last_heard, 0.5)
		_go(game.last_heard, "sound")
		listen_t = 0.6
		_face = atan2(game.last_heard.x - global_position.x, game.last_heard.z - global_position.z)
	var n: Dictionary = game.trusted_noise()
	if not n.is_empty() and not (goal_kind == "noise" and goal_id == n.id):
		_go(game.stand_point(n.pos), "noise", n.id)
	if listen_t > 0.0:
		# stops and listens, head swaying
		listen_t -= delta
		if _face != INF:
			rotation.y = lerp_angle(rotation.y, _face, minf(delta * 4.0, 1.0))
		var p := Poses.listen(sin(t * 0.9) * 0.8, sin(t * 1.3) * 0.35)
		motion.drive(delta, CreatureBody.blend(_from_pose, p, _blend) if _blend < 1.0 else p, 1.0)
		return
	_face = INF
	if _run_leg(delta):
		return
	if _maybe_vault():
		return
	if path_i >= path.size():
		_hunt_arrive()
		return
	if _feel_hide(false):
		return
	var target := path[path_i]
	var to := target - global_position
	to.y = 0.0
	var spd: float = HUNT_SPEED * (1.0 + 0.08 * game.night) * (1.5 if goal_kind == "sound" else (1.3 if goal_kind == "track" else 1.0))
	if goal_kind == "search" and game.flat_dist(global_position, game.player.global_position) > LOPE_AWAY + 2.0:
		spd *= 1.7   # a long way off you: it covers the ground, still on soft feet
	if to.length() > 0.05 and _door_in_way(to.normalized(), delta):
		_animate_gait(delta, 0.0)
		return
	var step := spd * delta
	if to.length() <= step:
		global_position = Vector3(target.x, _floor_y(target), target.z)
		path_i += 1
	else:
		_advance(target, step)
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(delta * 6.0, 1.0))
	_animate_gait(delta, spd)


func _go(target: Vector3, kind_: String, id := "") -> void:
	# a hunting creature never stops in a doorway: it stops short of it
	if game.has_method("doorway_near") and game.doorway_near(target) and kind_ != "look_in":
		target = game.clear_point(target)
	# far to go: it may take its own ways (chutes, under the floor, round the hedge)
	var long_way: bool = "runs" in game and kind_ == "search" and game.flat_dist(global_position, target) > 15.0
	if long_way:
		path = game.path_between(global_position, target, true)
		run_segs = game.last_runs.duplicate()
	else:
		path = game.path_between(global_position, target)
		run_segs = []
	path_i = 0
	goal_kind = kind_
	goal_id = id
	listen_t = 0.0


func _hunt_arrive() -> void:
	if game.has_method("note_searched") and goal_kind in ["search", "look_in"]:
		game.note_searched(game.room_at(global_position))
	match goal_kind:
		"noise":
			game.stop_noise(goal_id, true)  # it switches the thing off
		"look_in":
			var lh = game.hide_by_id(goal_id)
			if lh != null and lh.has("feel"):
				_start_probe(lh)
				return
	if _feel_hide(goal_kind == "look_in"):
		_pick_goal()
		return
	listen_t = randf_range(1.0, 2.0)
	_pick_goal()


## Passing a wardrobe or a bed, it sometimes stops and runs a hand over it:
## the slats of the door, the edge of the mattress, feeling for you. Once
## a hunt each. `sure`: it came here to look.
func _feel_hide(sure: bool) -> bool:
	for h in game.hides:
		if _felt.has(h.id) or not h.has("feel"):
			continue
		if game.flat_dist(global_position, h.check) > 0.7:
			continue
		_felt[h.id] = true
		if not sure and randf() > 0.6:
			continue
		var to: Vector3 = h.feel - global_position
		_face = atan2(to.x, to.z)
		listen_t = randf_range(2.4, 3.4)
		motion.feel(h.feel, h.feel_n, listen_t - 0.4)
		return true
	return false


func _hideaway(id: String) -> Hideaway:
	for hw in Hideaway.all:
		if hw.id == id:
			return hw
	return null


func _start_probe(h: Dictionary) -> void:
	_probe = h
	_probed[h.id] = true
	_probe_t = 0.0
	_probe_held = 0.0
	_probe_scrape = 0.0
	var to: Vector3 = h.feel - global_position
	_face = atan2(to.x, to.z)
	motion.feel(h.feel, h.feel_n, PROBE_SECS)
	# a wardrobe you walk into: it eases a door open and reaches in
	var hw := _hideaway(h.id)
	if hw != null:
		hw.creature_peek(global_position)
	if game.player.hidden == h.id and probes_on.get(h.id, 0) == 0:
		game.hud.say("Hold C to hold your breath.", 2.5)


func _probe_tick(delta: float) -> void:
	var h := _probe
	_probe_t += delta
	rotation.y = lerp_angle(rotation.y, _face, minf(delta * 4.0, 1.0))
	var p := Poses.listen(0.0, 0.25)
	motion.drive(delta, CreatureBody.blend(_from_pose, p, _blend) if _blend < 1.0 else p, 1.0)
	# nails on wood, every so often, from right where its hand is
	_probe_scrape -= delta
	if _probe_scrape <= 0.0:
		_probe_scrape = randf_range(0.5, 0.9)
		game.play_at(game.snd["cloth"], h.feel, -2.0)
	var inside: bool = game.player.hidden == h.id
	if inside:
		# you've a hand on the door, holding it to: it feels the pull
		var hwi := _hideaway(h.id)
		if hwi != null and hwi.held_shut() and _probe_t > 0.6:
			_end_probe(true)
			return
		if game.player.holding:
			_probe_held += delta
		# a gasp or the torch, and it has you
		var gasped: bool = game.sounds.any(func(e): return e.kind == "gasp")
		if gasped or game.player.light_on:
			_end_probe(true)
			return
	if _probe_t < PROBE_SECS:
		return
	var brushed := false
	if inside:
		var saw_you: bool = game.suspicion.get(h.id, 0.0) >= 0.99
		var again: bool = probes_on.get(h.id, 0) >= 1
		brushed = saw_you or again or _probe_held < PROBE_SECS * 0.7
	_end_probe(brushed)


func _end_probe(got_you: bool) -> void:
	var h := _probe
	_probe = {}
	probes_on[h.id] = probes_on.get(h.id, 0) + 1
	if got_you:
		_strike_t = 1.0
		return
	# nothing. It pulls its hand back, slowly, and moves on.
	var hw := _hideaway(h.id)
	if hw != null:
		hw.creature_release()
	game.suspicion[h.id] = minf(game.suspicion.get(h.id, 0.0), 0.15)
	listen_t = randf_range(0.8, 1.4)
	_pick_goal()


## Where next: the most suspicious hiding place it hasn't felt this hunt
## (in a slightly messy order, and sometimes one nobody's in), otherwise a
## room, leaning toward the one you're in (the director's nudge).
func _pick_goal() -> void:
	# sometimes, instead of searching, it lies in wait where you'll come through
	if _amb_cd <= 0.0 and game.has_method("pick_ambush") and not ("_easing" in game and game._easing) \
			and game.player.hidden == "" and randf() < 0.35:
		var a: Dictionary = game.pick_ambush(self)
		if not a.is_empty():
			_amb_door = a.door
			_amb_spot = a.spot
			_amb_hatch = a.get("hatch", "")
			_go(a.spot, "ambush")
			if game.has_method("_note"):
				game._note("it: going to wait at a doorway on your likely route (%s)" % game._where(a.door))
			return
	var you = game.room_at(game.player.global_position)
	var best := 0.0
	var scored := []
	for h in game.hides:
		if _probed.has(h.id) or not h.has("feel"):
			continue
		var sc: float = game.spot_score(h, you)
		scored.append([sc, h])
		best = maxf(best, sc)
	if not scored.is_empty():
		var pick = null
		if best >= 0.3 and randf() < best + 0.3:
			var near := scored.filter(func(e): return e[0] >= best - 0.15)
			pick = near[randi() % near.size()][1]
		elif randf() < 0.15:
			# it feels into places nobody's in too: no spot is ever safe
			pick = scored[randi() % scored.size()][1]
		if pick != null:
			_go(pick.check, "look_in", pick.id)
			return
	# a room it can't actually reach (behind a door you haven't opened) is no
	# goal: it would only walk to the shut door and stand there
	for attempt in 5:
		var total := 0.0
		var weights := []
		for r in game.rooms:
			var w := 1.0
			if game.has_method("room_weight"):
				# it only knows what it has learned and heard: no peeking at your room
				w = game.room_weight(r)
			elif r == you:
				w = 3.0
			if r == _last_room:
				w *= 0.3
			weights.append(w)
			total += w
		var pick := randf() * total
		var room = game.rooms[0]
		for i in game.rooms.size():
			pick -= weights[i]
			if pick <= 0.0:
				room = game.rooms[i]
				break
		_last_room = room
		var rect: Rect2 = room.rect
		var c := rect.get_center()
		var off := Vector2(randf_range(-0.3, 0.3) * rect.size.x, randf_range(-0.3, 0.3) * rect.size.y)
		var tgt := Vector3(c.x + off.x, room.get("y", 0.0), c.y + off.y)
		if attempt < 4 and game.has_method("doorway_near"):
			var route: PackedVector3Array = game.path_between(global_position, tgt)
			if game.get("last_unreachable") == true or route.is_empty() or game.flat_dist(route[route.size() - 1], tgt) > 5.0 or absf(route[route.size() - 1].y - tgt.y) > 1.5:
				continue
		_go(tgt, "search")
		return


func _start_chase() -> void:
	state = State.CHASING
	_last_seen = game.player.global_position
	chase_t = 0.0
	lost_t = 0.0
	repath_t = 0.0
	steps.unit_size = 3.0
	growl.play()
	game.on_chase_started()


## The hunt is over: it goes silent and creeps off to fold into a new spot,
## by a way that doesn't brush past you (it gave up on you; it shouldn't
## walk into you on the way out).
func _end_hunt() -> void:
	steps.unit_size = 3.0
	quiet = true
	var s := _away_spot()
	if s < 0:
		s = _hide_spot(global_position, 0.0, true)
	if s < 0:
		s = _hide_spot(global_position, 99.0, false)
	errand = "hide"
	target_spot = s
	_start_path(game.spots[s].pos if s >= 0 else global_position, CRAWL_SPEED)


## A spot away from you whose route keeps 3 m clear of you (once it's off
## its own doorstep), out of your view, about a dozen metres off.
func _away_spot() -> int:
	var you: Vector3 = game.player.global_position
	var cands := []
	for i in game.spots.size():
		if not game.spot_usable(i):
			continue
		var p: Vector3 = game.spots[i].pos
		if game.is_spot_seen(p) or p.distance_to(you) < 6.0:
			continue
		# not the far end of the map every time: somewhere it can come back
		# from, 10-14 m off, give or take
		var sc := absf(p.distance_to(you) - 12.0) + randf() * 3.0
		if game.has_method("ambush_bonus"):
			sc -= game.ambush_bonus(p) * 8.0  # it re-hides where you'll have to pass
		cands.append([sc, i])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for c in cands.slice(0, 8):
		var route: PackedVector3Array = game.path_between(global_position, game.spots[c[1]].pos)
		if game.get("last_unreachable") == true:
			continue
		var ok := true
		var a := global_position
		for b in route:
			var n := maxi(1, int(a.distance_to(b) / 0.5))
			for k in n + 1:
				var q := a.lerp(b, float(k) / n)
				if q.distance_to(global_position) > 2.0 and q.distance_to(you) < 3.0:
					ok = false
					break
			if not ok:
				break
			a = b
		if ok:
			return c[1]
	return -1


## A light snapped on in the room it's searching: it hisses and bolts.
func flush() -> void:
	if in_run:
		return
	game.play_at(game.snd["hiss"], global_position + Vector3(0, 0.6, 0))
	hunt_t = 0.0
	steps.unit_size = 3.0
	quiet = true
	var s := _hide_spot(global_position, 0.0, true)
	errand = "hide"
	target_spot = s
	_start_path(game.spots[s].pos if s >= 0 else global_position, BOLT_SPEED)


# ------------------------------------------------------------ being stared at

## A hidden meter: staring at it builds it, fast up close and barely from
## across the room; looking away cools it. You get warnings, never a bar:
## first it stops breathing, then it twitches, then the disguise starts to
## sag toward its real shape. Full, and it drops the act and comes at you.
func _stare(delta: float, seen: bool, dist: float) -> void:
	if seen:
		var close := clampf((8.0 - dist) / 6.5, 0.0, 1.0)
		heat += delta * (0.015 + 0.3 * close * close)
	else:
		heat = maxf(heat - delta * 0.12, 0.0)
	if heat > 0.6:
		_twitch_cd -= delta
		if _twitch_cd <= 0.0:
			_twitch_cd = randf_range(0.6, 1.6) * (1.6 - heat)
			# a small jerk inside the disguise, and a creak
			body.rotation.z = randf_range(-0.035, 0.035)
			body.position.y = randf_range(0.0, 0.02)
			game.play_at(game.snd["creak"], global_position + Vector3(0, 1.0, 0), -10.0)
	body.rotation.z = lerpf(body.rotation.z, 0.0, minf(delta * 6.0, 1.0))
	body.position.y = lerpf(body.position.y, 0.0, minf(delta * 6.0, 1.0))
	var want := clampf((heat - 0.78) / 0.22, 0.0, 1.0) * 0.3
	if absf(want - _sag) > 0.002:
		_sag = move_toward(_sag, want, delta * 0.2)
		motion.snap(CreatureBody.blend(Poses.get_pose(kind), Poses.listen(0.0, 0.2), _sag, CreatureBody.UNFOLD))
	if heat >= 1.0:
		_break_cover()


## Something thrown hits it (Ethan, 2026-12-16): it IS the monster, so a
## lamp you throw a tin at doesn't rock and settle. It flinches, shrieks and
## comes out of the shape at once, furious, and comes for you. Same if it's
## creeping or hunting in its own skin. Only a real throw counts (a thing
## that rolled into it, or one you just let go of, doesn't).
func hit_by(thing: Node, speed: float) -> void:
	if speed < 2.5 or not (thing is Carry and thing._thrown):
		return
	if state in [State.POUNCING, State.GONE, State.CHASING] or in_run or vault != null:
		return
	if game.has_method("_note"):
		game._note("HIT by %s at %.1f m/s while %s: furious" % [thing.label, speed, State.keys()[state]])
	var disguised := state in [State.HIDING, State.CHARGING, State.REFOLDING]
	# the flinch: the whole body jerks away from the hit before it opens
	body.rotation.z = randf_range(-0.09, 0.09)
	body.position.y = 0.04
	game.play_at(game.snd["shriek"], global_position + Vector3(0, 1.3, 0), 2.0)
	if game.player != null:
		game.player.shake = maxf(game.player.shake, 0.45)
	if "director" in game and game.director != null:
		game.director.add(0.3)
	if disguised:
		heat = 0.0
		_release_spot()
		set_exposed(1.0)
		_unskin = false
		creature.set_flesh_mix(1.0)
		_from_pose = creature.pose
		_blend = 0.0
		game.brain.on_inspected(kind)
	errand = ""
	_start_chase()


## It's had enough of being looked at.
func _break_cover() -> void:
	heat = 0.0
	_release_spot()
	set_exposed(1.0)
	_from_pose = creature.pose
	_blend = 0.0
	game.play_at(game.snd["hiss"], global_position + Vector3(0, 1.2, 0))
	game.brain.on_inspected(kind)
	_start_chase()


# ------------------------------------------------------------ the doorway ambush

## Lying in wait beside a doorway frame, facing the opening. Tells: breath
## and now and then fingers on the frame, both placed in the room. If you see
## it, it withdraws (and won't do this again for a minute). If you come
## through with your back to it, one low breath, then it comes.
func _ambush_wait(delta: float) -> bool:
	if _amb_hatch != "":
		return _hatch_wait(delta)
	_amb_t -= delta
	var me := global_position
	var pp: Vector3 = game.player.global_position
	var d: float = game.flat_dist(me, pp)
	var door_d: float = game.flat_dist(pp, _amb_door)
	var to_door := _amb_door - me
	to_door.y = 0.0
	rotation.y = lerp_angle(rotation.y, atan2(to_door.x, to_door.z), minf(delta * 4.0, 1.0))
	# it eases out to peek when you're near, back to cover otherwise
	var peek: Vector3 = _amb_spot.lerp(_amb_door, 0.3 if (d < 8.0 and lunge_t < 0.0) else 0.0)
	if me.distance_to(Vector3(peek.x, me.y, peek.z)) > 0.05:
		_advance(Vector3(peek.x, peek.y, peek.z), minf(0.6 * delta, me.distance_to(peek)))
	motion.drive(delta, Poses.listen(sin(t * 0.9) * 0.5, sin(t * 1.3) * 0.25), 1.0)
	_breath_t -= delta
	if _breath_t <= 0.0 and d < 13.0:
		_breath_t = randf_range(2.5, 4.0)
		voice.stream = game.snd.get("breath", game.snd["hiss"])
		voice.unit_size = 4.0
		voice.volume_db = -15.0 + (4.0 if d < 5.0 else 0.0)
		voice.play()
	_frame_t -= delta
	if _frame_t <= 0.0 and d < 10.0:
		_frame_t = randf_range(5.0, 8.0)
		game.play_at(game.snd["nails"], _amb_door + Vector3(0, 1.2, 0), -14.0)
	var watched: bool = game.is_mimic_seen(self)
	if watched and d < 14.0:
		_amb_waiting = false
		_amb_cd = 60.0
		lunge_t = -1.0
		game.play_at(game.snd["hiss"], global_position + Vector3(0, 0.6, 0), -8.0)
		if game.has_method("_note"):
			game._note("it: seen at the doorway, withdrawing")
		_end_hunt()
		return true
	if _amb_t <= 0.0 or d > 26.0:
		_amb_waiting = false
		_amb_cd = 45.0
		goal_kind = ""
		_pick_goal()
		return true
	if lunge_t >= 0.0:
		lunge_t -= delta
		if lunge_t < 0.0:
			_amb_waiting = false
			_amb_cd = 60.0
			_start_chase()
		return true
	if door_d < 2.4 and d < 3.6 and game.has_line_of_sight(me + Vector3(0, 1.0, 0)):
		lunge_t = 0.8   # your back is to it: one low breath at the frame, then it comes
		voice.stream = game.snd.get("breath", game.snd["hiss"])
		voice.volume_db = -4.0
		voice.play()
		if game.has_method("_note"):
			game._note("it: you stepped through, back turned: lunging")
	return true


## Lying flat under a trapdoor (HatchAmbush does the lid, breath, eyes and the
## grab). It only has to keep still, and give up after a while.
func _hatch_wait(delta: float) -> bool:
	_amb_t -= delta
	var me := global_position
	if me.distance_to(_amb_spot) > 0.05:
		_advance(_amb_spot, minf(0.5 * delta, me.distance_to(_amb_spot)))
	motion.drive(delta, Poses.hide_under(), 1.0)
	var d: float = game.flat_dist(me, game.player.global_position)
	if _amb_t <= 0.0 or d > 30.0:
		_amb_waiting = false
		_amb_hatch = ""
		_amb_cd = 45.0
		goal_kind = ""
		_pick_goal()
	return true


# ------------------------------------------------------------ graded hearing

const ALERT_HEAR := 0.2         # it stops and turns its head
const ALERT_INVESTIGATE := 0.5  # it walks to where the noise was
const ALERT_TRACK := 0.9        # it follows you, a little behind
const ALERT_DECAY := 0.25
const TAIL_GAP := 6.5           # it keeps about this far back until it strikes
const TAIL_AGE := 2.5           # it follows the way you went, this many seconds behind

var alert := 0.0
var _amb_door := Vector3.ZERO   # lying in wait beside this doorway
var _amb_spot := Vector3.ZERO
var _amb_hatch := ""          # lying under this trapdoor (hatch_ambush.gd), not beside a doorway
var _amb_t := 0.0
var _amb_cd := 0.0
var _amb_waiting := false
var _frame_t := 3.0
var trail: Array = []     # [time, where you were], newest last
var tail_t := 0.0
var lunge_t := -1.0
var _trail_t := 0.0
var _tail_repath := 0.0
var _breath_t := 2.0
var _occl_t := 0.0
var _spooked := 0.0


func _can_grab() -> bool:
	return not game.has_method("can_grab") or game.can_grab(self)


func _tick_trail(delta: float) -> void:
	_trail_t -= delta
	if _trail_t > 0.0:
		return
	_trail_t = 0.4
	trail.append([t, game.player.global_position])
	if trail.size() > 40:
		trail.pop_front()


## Every sound it makes is placed in the room: walls and floors between you
## and it muffle and quieten it, so breathing through a wall is dull and
## close, not a bright voice from nowhere.
func _tick_audio(delta: float) -> void:
	_occl_t -= delta
	if _occl_t > 0.0 or not game.has_method("_walls_between"):
		return
	_occl_t = 0.2
	var ear: Vector3 = game.player.camera.global_position
	var walls: int = game._walls_between(ear, global_position + Vector3(0, 1.0, 0))
	if absf(global_position.y - ear.y) > 2.2:
		walls = maxi(walls, 1)
	var cutoff: float = [20500.0, 2400.0, 1000.0, 600.0][clampi(walls, 0, 3)]
	for p in [growl, voice, steps]:
		p.attenuation_filter_cutoff_hz = cutoff
		p.attenuation_filter_db = -18.0 if walls > 0 else -24.0
		p.max_db = 3.0 - 6.0 * walls


## How much of what it hears moves it: little noises are only heard, bigger
## ones are gone to look at, and a steady racket is followed. Quiet and
## hiding wear it down again. Returns true if it used the frame.
func _graded_hearing(delta: float) -> bool:
	var ev: Dictionary = game.heard_by(self)
	if not ev.is_empty():
		var loud: float = 1.0 if ev.kind == "steps" else 1.2
		alert = minf(alert + ev.get("k", 0.5) * loud * 1.6 * delta, 1.6)
		game.last_heard = ev.pos
		game.last_heard_kind = ev.kind
		_last_ear = ev.pos
	else:
		alert = maxf(alert - ALERT_DECAY * delta, 0.0)
	if _amb_waiting:
		return false   # it stays put and listens
	var tracking := goal_kind == "track"
	if tracking and alert < 0.3:
		tracking = false
		goal_kind = ""   # lost the thread: it'll go and look where it last had you
		tail_t = 0.0
		lunge_t = -1.0
		_go(_last_ear, "sound")
	if alert >= ALERT_TRACK and not tracking and game.player.hidden == "":
		_go(_last_ear, "track")
		tail_t = 0.0
		_tail_repath = 0.0
		game.play_at(game.snd["click"], global_position + Vector3(0, 1.7, 0), -8.0)
		return false
	if alert >= ALERT_INVESTIGATE and goal_kind not in ["sound", "track"]:
		game.play_at(game.snd["click"], global_position + Vector3(0, 1.7, 0), -8.0)
		game.suspect_near(_last_ear, 0.5)
		_go(_last_ear, "sound")
		listen_t = 0.5
		_face = atan2(_last_ear.x - global_position.x, _last_ear.z - global_position.z)
	elif alert >= ALERT_HEAR and listen_t <= 0.0 and goal_kind not in ["sound", "track"] and not ev.is_empty():
		# heard something: stops dead, head turned to it. That's all, for now.
		listen_t = 0.7
		_face = atan2(ev.pos.x - global_position.x, ev.pos.z - global_position.z)
	if tracking or goal_kind == "track":
		return _tail(delta)
	return false


var _last_ear := Vector3.ZERO


## Following from behind: it keeps to your trail a few metres back, holds
## still when you could see it, breathes where you can hear it, and only
## when your back is turned does it close the gap.
func _tail(delta: float) -> bool:
	tail_t += delta
	var me := global_position
	var pp: Vector3 = game.player.global_position
	var d: float = game.flat_dist(me, pp)
	if absf(me.y - pp.y) > 1.6:
		d += 20.0
	_breath_t -= delta
	if _breath_t <= 0.0 and d < 14.0:
		_breath_t = randf_range(2.8, 4.5)
		voice.stream = game.snd.get("breath", game.snd["hiss"])
		voice.unit_size = 4.0
		voice.volume_db = -14.0 + (4.0 if d < 5.0 else 0.0)
		voice.play()
	var watched: bool = _seen or game.is_mimic_seen(self)
	if lunge_t >= 0.0:
		lunge_t -= delta
		if watched and d > 3.0:
			lunge_t = -1.0   # you turned round: it doesn't
			_spooked = 3.0
		elif lunge_t < 0.0:
			_start_chase()
		return true
	if _spooked > 0.0:
		_spooked -= delta
	if watched and d < 12.0:
		# you've turned and it's in view: still as the house
		listen_t = 0.2
		_face = atan2(pp.x - me.x, pp.z - me.z)
		_spooked = 3.0
		return false
	if d <= TAIL_GAP + 1.0 and tail_t > 8.0 and _spooked <= 0.0 and game.player.hidden == "":
		var cam: Camera3D = game.player.camera
		var to := (me - cam.global_position)
		to.y = 0.0
		var facing_away := (-cam.global_transform.basis.z).dot(to.normalized()) < -0.2
		if facing_away and game.has_line_of_sight(me + Vector3(0, 1.0, 0)):
			lunge_t = 1.1   # one low wet breath at your neck, then it comes
			voice.stream = game.snd.get("breath", game.snd["hiss"])
			voice.volume_db = -4.0
			voice.play()
			return true
	_tail_repath -= delta
	if d <= TAIL_GAP:
		# near enough: waits at the corner, head swaying, until you move on
		listen_t = 0.2
		_face = atan2(pp.x - me.x, pp.z - me.z)
		return false
	if _tail_repath <= 0.0:
		_tail_repath = 1.0
		var goal: Vector3 = _last_ear
		for i in range(trail.size() - 1, -1, -1):
			if t - trail[i][0] >= TAIL_AGE:
				goal = trail[i][1]
				break
		# only re-route when the way you went has moved on, or it'd keep
		# restarting its own walk
		if goal_kind != "track" or path.is_empty() or game.flat_dist(path[path.size() - 1], goal) > 2.5:
			_go(goal, "track")
	return false
