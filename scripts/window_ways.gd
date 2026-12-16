class_name WindowWays
extends RefCounted
## The creature and the ground-floor windows (Ethan, 2026-12-16: "smash out
## the window and crawl through to try and get to you instead of going the
## easy route, which shows its desperation").
##
## Every ground-floor pane (SmashWindow) is a way between the room and the
## yard, shut while the glass is whole. Two ways it gets used:
##   - a DIVE: in a chase, when you're on the far side of a window and the
##     door route is a long way round, it goes straight at the glass, puts
##     its arms through it and hauls itself through the frame. Rare (one a
##     chase, a long cooldown, never while it's easing off) and readable (the
##     smash is the loudest thing in the house, and it comes right at you).
##   - a SHORTCUT: a window that's broken (by you or by it) stays broken, and
##     from then on it's a link in its nav graph like a door, costed for the
##     crawl, so it uses it whenever it's really quicker, and always crawls
##     through it on the frame (WindowVault), never walks through the wall.

const DIVE_NEAR := 8.0        # it has to be this close to the glass to go for it
const DIVE_SAVES := 5.0       # ...and the window has to save this many metres
const DIVE_RATIO := 0.6       # ...and be at most this share of the door route
const DIVE_COOLDOWN := 180.0  # seconds between dives (a stalker: this is a rare, desperate moment)
const DIVE_EASED := 300.0     # ...when it's easing off you
const CRAWL_COST := 3.0       # the crawl, in metres of walking, on top of the gap
const SIDE := 0.85            # where it stands either side of the wall to go through

var hunt                       # FarmHunt
var ways: Array = []           # {sw, ia, ib, pa, pb, linked}
var cooldown := 30.0           # none in the first half minute of the hunt
var committed = null           # the way it's diving for right now
var _commit_t := 0.0
var dives := 0
var _by_leg := {}              # Vector2i(ia, ib) -> way, both directions


func setup(h) -> void:
	hunt = h


## Find the panes (SmashWindow, made by FarmPuzzles) and give each ground
## floor one two points in the graph, one each side of the wall. A side with
## no room to stand in (a counter under the sill, a wall of the greenhouse)
## leaves the window out.
func build() -> void:
	var world: Node = hunt.c.get("world")
	if world == null:
		return
	var space: PhysicsDirectSpaceState3D = hunt.get_world_3d().direct_space_state
	for n in world.get_children():
		if not (n is SmashWindow):
			continue
		var sw: SmashWindow = n
		if float(sw.win.floor) > 0.5 or float(sw.win.floor) < -0.5:
			continue   # upstairs: "a long way down", and the cellar has none
		var c := Vector3(sw._centre.x, float(sw.win.floor), sw._centre.z)
		var pa := _stand(space, c, sw._normal)
		var pb := _stand(space, c, -sw._normal)
		if pa == Vector3.INF or pb == Vector3.INF:
			continue
		var na: int = hunt._node_for(pa)
		var nb: int = hunt._node_for(pb)
		if na < 0 or nb < 0 or na == nb:
			continue
		# not much use if both sides already sit on one walk (it's a gap
		# between two rooms of the yard, not a way into the house)
		if hunt.room_at(pa) == hunt.room_at(pb):
			continue
		var ia: int = hunt.astar.get_available_point_id()
		hunt.astar.add_point(ia, pa)
		hunt.nav_pos[ia] = pa
		var ib: int = hunt.astar.get_available_point_id()
		hunt.astar.add_point(ib, pb)
		hunt.nav_pos[ib] = pb
		hunt.astar.connect_points(ia, na)
		hunt.astar.connect_points(ib, nb)
		# and to every other waypoint it can walk straight to from there
		# (the room's own points, the yard's nearest), so it doesn't go the
		# long way round a room to reach its own window
		_join_seen(space, ia, pa)
		_join_seen(space, ib, pb)
		hunt.astar.cost[Vector2i(mini(ia, ib), maxi(ia, ib))] = pa.distance_to(pb) + CRAWL_COST
		var w := {"sw": sw, "ia": ia, "ib": ib, "pa": pa, "pb": pb, "linked": false}
		ways.append(w)
		_by_leg[Vector2i(ia, ib)] = w
		_by_leg[Vector2i(ib, ia)] = w
	refresh()


func _join_seen(space: PhysicsDirectSpaceState3D, id: int, p: Vector3) -> void:
	var r = hunt.room_at(p)
	for other in hunt.nav_pos:
		if other == id or hunt.astar.are_points_connected(id, other):
			continue
		var q: Vector3 = hunt.nav_pos[other]
		if absf(q.y - p.y) > 0.3 or hunt.flat_dist(p, q) > 7.0:
			continue
		if r != null and not r.has("yard") and hunt.room_at(q) != r:
			continue
		var clear := true
		for hgt in [0.5, 1.3]:
			var rq := PhysicsRayQueryParameters3D.create(p + Vector3.UP * hgt, q + Vector3.UP * hgt, 1)
			if not space.intersect_ray(rq).is_empty():
				clear = false
				break
		if clear:
			hunt.astar.connect_points(id, other)


## Clear standing room `SIDE` (or a little more) out from the wall on the
## `n` side of the window at floor point `c`; INF if there's none.
func _stand(space: PhysicsDirectSpaceState3D, c: Vector3, n: Vector3) -> Vector3:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1
	for d in [SIDE, 1.05, 1.3]:
		var p: Vector3 = c + n * d
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 0.95, 0))
		if space.intersect_shape(q, 1).is_empty():
			return p
	return Vector3.INF


## Broken panes are open ways (checked with the shortcuts, once a second).
func refresh() -> void:
	for w in ways:
		var open: bool = is_instance_valid(w.sw) and w.sw.broken
		if open != w.linked:
			w.linked = open
			if open:
				hunt.astar.connect_points(w.ia, w.ib)
			else:
				hunt.astar.disconnect_points(w.ia, w.ib)


func tick(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	if committed != null:
		_commit_t -= delta
		if _commit_t <= 0.0 or (is_instance_valid(committed.sw) and committed.sw.broken):
			committed = null


## The window a leg of a path goes through (its two points, in order), or
## null. Mimic asks this before every leg it walks.
func way_for_leg(a: Vector3, b: Vector3):
	if ways.is_empty():
		return null
	for w in ways:
		if (a.distance_to(w.pa) < 0.05 and b.distance_to(w.pb) < 0.05) or (a.distance_to(w.pb) < 0.05 and b.distance_to(w.pa) < 0.05):
			return w
	return null


## In a chase: a route from `me` to `goal` through a window it would have to
## smash, if that's far quicker than the way round; else an empty path.
## Once it has picked one it sticks to it for a few seconds (no dithering in
## front of the glass).
func dive_path(me: Vector3, goal: Vector3) -> PackedVector3Array:
	if ways.is_empty():
		return PackedVector3Array()
	if committed != null and is_instance_valid(committed.sw) and not committed.sw.broken:
		return _through(committed, me, goal)
	if cooldown > 0.0 or hunt._easing:
		return PackedVector3Array()
	if absf(hunt._floor_of(me)) > 0.5 or absf(hunt._floor_of(goal)) > 0.5:
		return PackedVector3Array()
	var round_way: PackedVector3Array = hunt.path_between(me, goal)
	var round_len: float = hunt._route_len(me, round_way)
	var best = null
	var best_len := INF
	var best_path := PackedVector3Array()
	for w in ways:
		if w.linked or not is_instance_valid(w.sw):
			continue
		var near: Vector3 = w.pa if hunt.flat_dist(me, w.pa) < hunt.flat_dist(me, w.pb) else w.pb
		if hunt.flat_dist(me, near) > DIVE_NEAR:
			continue
		var p := _through(w, me, goal)
		if p.is_empty():
			continue
		var l: float = hunt._route_len(me, p) + CRAWL_COST
		if l < best_len:
			best_len = l
			best = w
			best_path = p
	if best == null or best_len > round_len - DIVE_SAVES or best_len > round_len * DIVE_RATIO:
		return PackedVector3Array()
	committed = best
	_commit_t = 8.0
	cooldown = DIVE_EASED if hunt._easing else DIVE_COOLDOWN
	dives += 1
	hunt._note("DIVE for the window at %s (%.0f m through it, %.0f m round)" % [hunt._where(best.sw._centre), best_len, round_len])
	return best_path


## The path from `me` to `goal` with window `w` open for this one search;
## empty if the best route doesn't use it after all.
func _through(w: Dictionary, me: Vector3, goal: Vector3) -> PackedVector3Array:
	var was: bool = hunt.astar.are_points_connected(w.ia, w.ib)
	if not was:
		hunt.astar.connect_points(w.ia, w.ib)
	var p: PackedVector3Array = hunt.path_between(me, goal)
	if not was:
		hunt.astar.disconnect_points(w.ia, w.ib)
	for k in range(1, p.size()):
		if way_for_leg(p[k - 1], p[k]) == w:
			return p
	return PackedVector3Array()
