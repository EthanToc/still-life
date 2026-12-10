class_name FarmBelief
extends RefCounted
## What the creature believes about where you are, and where you'll be.
##
## It never sees through walls. It knows only what it has learned of your
## habits (where you spend time, which way you tend to go next) and what
## it hears or sees. From that it keeps a guess per room:
##  - the guess drifts to neighbouring rooms as time passes (you move);
##  - a room it has searched and found empty drops, so it moves on;
##  - rooms you're never in fade (habit decays slowly, so they come back
##    if you start using them again);
##  - a sound or a sighting piles belief where it came from;
##  - walking into a room it had written off makes it realise it was
##    wrong: its guess flattens and it goes back over the places it
##    stopped looking at.
## Where you tend to walk next, it waits (see ambush_bonus).

const SPREAD := 0.07          # share of a room's belief that drifts to its neighbours each step
const STEP := 0.5
const HABIT_LIFE := 420.0     # seconds for your habits to fade to nothing
const NEW_ROOM := 8.0
const RECENT_PULL := 0.008    # per step, toward rooms you've just been in
const RECENT_LIFE := 150.0         # seconds you've spent in a room before it counts as one of yours

# kept across the reload a catch causes: it remembers you
static var habit := {}        # room id -> seconds you've spent there (fading)
static var trans := {}        # "from>to" -> times you went that way (fading)

var game
var belief := {}              # room id -> weight, sums to 1
var searched := {}            # room id -> seconds since it last searched
var adj := {}                 # room id -> [room id]
var ids: Array = []
var recent := {}              # room id -> seconds since you were last in it (the director's sense of you)
var surprised := 0.0          # shows in the overlay for a few seconds
var _acc := 0.0
var _last := ""
var _last_move := ""
var _since := 0.0


func setup(g) -> void:
	game = g
	for r in game.rooms:
		ids.append(r.id)
		adj[r.id] = []
		searched[r.id] = 60.0
	# rooms are neighbours where a path joins them
	for pid in game.nav_pos:
		var a = game.room_at(game.nav_pos[pid])
		if a == null:
			continue
		for q in game.astar.get_point_connections(pid):
			var b = game.room_at(game.nav_pos[q])
			if b != null and b.id != a.id and not (b.id in adj[a.id]):
				adj[a.id].append(b.id)
				if not (a.id in adj[b.id]):
					adj[b.id].append(a.id)
	for g2 in game._gated:
		var ra = game.room_at(game.nav_pos[g2[0]])
		var rb = game.room_at(game.nav_pos[g2[1]])
		if ra != null and rb != null and ra.id != rb.id:
			if not (rb.id in adj[ra.id]):
				adj[ra.id].append(rb.id)
			if not (ra.id in adj[rb.id]):
				adj[rb.id].append(ra.id)
	for id in ids:
		belief[id] = 1.0 / maxf(ids.size(), 1)


## It first turns up after the lamp reveal: it knows you went out to put the
## power back, so it starts out guessing the yard and the rooms by the window.
func seed_arrival() -> void:
	var yard: Array = []
	for r in game.rooms:
		if r.has("yard"):
			yard.append(r.id)
	for id in yard:
		belief[id] += 0.6 / maxf(yard.size(), 1)
	for id in ["living", "hall"]:
		if belief.has(id):
			belief[id] += 0.15
	_norm()


## Called every frame with the room you're in.
func tick(delta: float, you) -> void:
	for id in searched:
		searched[id] += delta
	surprised = maxf(surprised - delta, 0.0)
	for k in recent:
		recent[k] += delta
	if you != null:
		recent[you.id] = 0.0
		habit[you.id] = habit.get(you.id, 0.0) + delta
		if you.id != _last:
			_enter(you.id)
	var fade := 1.0 - delta / HABIT_LIFE
	for k in habit.keys():
		habit[k] *= fade
	for k in trans.keys():
		trans[k] *= fade
	_acc += delta
	if _acc >= STEP:
		_acc = 0.0
		_diffuse()
		_listen()


func _enter(id: String) -> void:
	if _last != "":
		var key := _last + ">" + id
		trans[key] = trans.get(key, 0.0) + 1.0
	# a room it had stopped believing in, that you hardly ever use: it was wrong
	var new_to_it: bool = habit.get(id, 0.0) < NEW_ROOM
	if new_to_it and belief.get(id, 0.0) < 0.5 / maxf(ids.size(), 1) and _since > 20.0:
		_flatten(0.4)
		surprised = 6.0
	_last = id
	_since = 0.0


func _diffuse() -> void:
	_since += STEP
	var nb := {}
	for id in ids:
		nb[id] = belief[id] * (1.0 - SPREAD)
	for id in ids:
		var n: Array = adj[id]
		if n.is_empty():
			nb[id] += belief[id] * SPREAD
			continue
		for o in n:
			nb[o] += belief[id] * SPREAD / n.size()
	# what it has learned of you pulls it back toward your usual rooms
	var tot := 0.0
	for k in habit:
		tot += habit[k]
	if tot > 1.0:
		for id in ids:
			nb[id] += 0.012 * habit.get(id, 0.0) / tot
	# and a faint pull to where you've been lately: it has a feel for which
	# part of the farm you're working in (weaker while it's easing off)
	var lean := RECENT_PULL * (0.4 if game._easing else 1.0)
	for id in recent:
		if nb.has(id) and recent[id] < RECENT_LIFE:
			nb[id] += lean * exp(-recent[id] / (RECENT_LIFE * 0.4))
	belief = nb
	_norm()


## The director's leash: you're round about this room. Piles belief there and,
## a little less, on the rooms next door, so it knows the area, not the spot.
func hint(id: String, k: float) -> void:
	if not belief.has(id):
		return
	belief[id] += 0.6 * k
	for o in adj[id]:
		belief[o] += 0.3 * k / maxf(adj[id].size(), 1) + 0.05 * k
	_norm()


func _norm() -> void:
	var s := 0.0
	for id in ids:
		s += belief[id]
	if s <= 0.0001:
		for id in ids:
			belief[id] = 1.0 / ids.size()
		return
	for id in ids:
		belief[id] /= s


## Everything it can hear or see of you right now.
func _listen() -> void:
	for m in game.mimics:
		if m.state == Mimic.State.CHASING:
			continue
		if game.mimic_sees_player(m):
			clue(game.player.global_position, 1.5)
			continue
		var h: Dictionary = game.heard_by(m)
		if not h.is_empty():
			clue(h.pos, 0.35)


func clue(pos: Vector3, strength: float) -> void:
	var r = game.room_at(pos)
	if r == null:
		return
	belief[r.id] += strength
	# and the rooms either side, a little
	for o in adj[r.id]:
		belief[o] += strength * 0.15
	_norm()


## It looked and found nothing.
func searched_room(id: String) -> void:
	if not belief.has(id):
		return
	searched[id] = 0.0
	belief[id] *= 0.12
	_norm()


func _flatten(amount: float) -> void:
	for id in ids:
		belief[id] = lerpf(belief[id], 1.0 / ids.size(), amount)
	for id in ids:
		# the places it stopped looking get a little extra
		belief[id] += 0.15 * clampf(searched[id] / 180.0, 0.0, 1.0) / ids.size()
	_norm()


## How much it fancies searching this room: belief, plus a pull to
## anywhere it hasn't looked for a while.
func room_weight(id: String) -> float:
	var n := float(maxi(ids.size(), 1))
	var stale := clampf(searched.get(id, 60.0) / 150.0, 0.0, 1.0)
	return 0.25 + belief.get(id, 0.0) * n * 0.8 + stale * 0.5


## Where you usually go from the room you're in (room id and share), the
## likeliest first. Empty until it has seen you do a few trips.
func likely_next(from: String) -> Array:
	var out := []
	var tot := 0.0
	for o in adj.get(from, []):
		var t: float = trans.get(from + ">" + o, 0.0)
		if t > 0.0:
			out.append([o, t])
			tot += t
	if tot < 2.0:
		return []
	for e in out:
		e[1] /= tot
	out.sort_custom(func(a, b): return a[1] > b[1])
	return out


## 0..1: how good a place this is to wait if it wants you to run into it,
## judged from where you are and where you tend to go next. Never in the room
## you're standing in, never close.
func ambush_bonus(pos: Vector3, easing: bool) -> float:
	var r = game.room_at(pos)
	if r == null or game.player == null:
		return 0.0
	var you = game.room_at(game.player.global_position)
	if you == null or r.id == you.id:
		return 0.0
	if game.flat_dist(pos, game.player.global_position) < 5.0:
		return 0.0
	var best := 0.0
	for e in likely_next(you.id):
		if e[0] == r.id:
			best = maxf(best, e[1])
	# and the rooms you pass through most overall
	var mx := 1.0
	for k in habit:
		mx = maxf(mx, habit[k])
	best = maxf(best, 0.5 * habit.get(r.id, 0.0) / mx)
	return best * (0.4 if easing else 1.0)


func top(n := 3) -> String:
	var l := []
	for id in ids:
		l.append([belief[id], id])
	l.sort_custom(func(a, b): return a[0] > b[0])
	var s := []
	for e in l.slice(0, n):
		s.append("%s %.0f%%" % [e[1], e[0] * 100.0])
	return ", ".join(s)
