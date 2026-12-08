class_name FarmHunt
extends Node3D
## The creature loose on the farm, outdoors (chapter 1). It runs the same
## Mimic as the night demo (behaviour tree, senses, learning brain, hunts and
## chases); this node is the "game" it asks about the world, built from the
## farm's nav graph, spots and lights instead of the old house's.
##
## For now it keeps to the yard and the outbuildings (barn, garage,
## greenhouse, coop, woodshed): it stalks round the house, presses up to the
## doors and windows, but doesn't come in. Run inside and it loses you.
##
## It arrives once the power's gone and you step outside. Caught = the grab
## scare, then back to your last journal entry or checkpoint.
##
## Chapter wiring: chapter.gd adds it; `-- --nohunt` leaves it out; F12
## switches it off and on while you play.
## Dev: `-- --hunt` lets it in at once (no wait for the power cut).

const PLAYING := 1
const CAUGHT := 2
## Rooms that are the house itself: it won't go in (yet).
const HOUSE := ["hall", "dining", "kitchen", "living", "study", "bath", "cellar", "crawlspace",
	"landing", "casey", "orla", "sewing", "bath_up", "attic", "root_cellar", "stair_foot", "coal_room",
	"mudroom", "back_stair", "pantry", "back_bedroom", "back_stair_up", "eaves", "tunnel"]
const SEE_RANGE := 13.0
const SEE_HALF_ANGLE := 27.0
const WALL_CUT := 0.4
const ARRIVE_DIST := 16.0   # it first turns up at least this far from you
const HUNT_EVERY := 70.0
const HUNT_LENGTH := 20.0

var c                      # the chapter
var info: Dictionary
var state := 0
var player: Player
var hud = self             # Mimic calls hud.say
var snd := {}
var spots: Array = []      # yard spots only ({room, pos, kinds, view})
var spot_owner := {}
var rooms: Array = []      # yard zones the hunt searches: {id, rect}
var hides: Array = []
var mimics: Array = []
var brain := Brain.new()
var director: Director
var router = null
var fx := {"breaker": Vector3.ZERO, "porch": Vector3.ZERO}
var astar := AStar3D.new()
var nav_pos := {}
var night := 0
var agitation := 1.0
var move_interval := 12.0
var charge_time := 1.8
var close_grace := 1.5
var pounce_range := 2.0
var touch_range := 1.0
var power_on := false      # no switches or breaker errands out here
var max_hop := 9.0         # cover is further apart outdoors than in a house
var watch_cd := 40.0
var anger := 0.0
var hunt_cd := 50.0
var since_hunt := 0.0
var sounds: Array = []
var last_heard := Vector3.ZERO
var last_heard_kind := ""
var suspicion := {}
var raining := false       # set by Rain: it hears less, you hear it less
var flash := 0.0           # lightning: for a moment everything outside is lit
var _ray := PhysicsRayQueryParameters3D.new()
var _grass: Array = []     # Rect2s of tall grass
var _entry := {}           # spot index -> nav id it walks in from
var _yaw_hist := []
var _turn_cd := 0.0
var _armed := false        # it's on the farm


func setup(chapter) -> void:
	c = chapter
	info = c.info
	player = c.player
	snd = {
		"growl": Sfx.recorded("growl", Sfx.growl()), "creak": Sfx.recorded("creak", Sfx.creak()),
		"shift": Sfx.recorded("shift", Sfx.shift()), "shriek": Sfx.recorded("shriek", Sfx.shriek()),
		"click": Sfx.click(), "step": Sfx.recorded("step", Sfx.step()), "hiss": Sfx.recorded("hiss", Sfx.hiss()),
		"call": Sfx.recorded("call", Sfx.hunt_call()), "cloth": Sfx.recorded("cloth", Sfx.cloth(), "house"),
		"gasp": Sfx.recorded("gasp", Sfx.gasp(), "player"),
	}
	_grass = info.get("grass", [])
	fx.porch = info.get("porch", Vector3.ZERO)
	# the yard's half of the nav graph
	var ids := {}
	for name in info.nav.points:
		var p: Vector3 = info.nav.points[name]
		if absf(p.y) > 0.1 or _in_house(p):
			continue
		var id := ids.size()
		ids[name] = id
		astar.add_point(id, p)
		nav_pos[id] = p
	for l in info.nav.links:
		if ids.has(l[0]) and ids.has(l[1]):
			astar.connect_points(ids[l[0]], ids[l[1]])
	# a zone round each yard waypoint, for the hunt to search
	for name in ids:
		var p: Vector3 = info.nav.points[name]
		rooms.append({"id": name, "rect": Rect2(p.x - 2.5, p.z - 2.5, 5.0, 5.0), "lit": false})
	for s in info.spots:
		if s.room == "yard" or s.room in ["barn", "garage", "greenhouse", "coop", "woodshed"]:
			spots.append(s)
	for h in info.hides:
		if not (h.room in HOUSE):
			hides.append({"id": h.id, "room": h.room, "pos": h.pos, "check": h.pos})
	player.made_sound.connect(make_sound)
	director = Director.new()
	add_child(director)
	director.setup(self)
	state = PLAYING


func _ready() -> void:
	# entry points: the nearest yard waypoint with a clear walk to each spot
	await get_tree().physics_frame
	for i in spots.size():
		_entry[i] = _clear_node(spots[i].pos)


func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func say(text: String, secs := 2.5) -> void:
	c.ui.say(text, secs)


func _in_house(p: Vector3) -> bool:
	for r in info.rooms:
		if r.id in HOUSE and (r.rect as Rect2).has_point(Vector2(p.x, p.z)) and p.y > r.y0 - 0.5 and p.y < r.y1:
			return true
	return false


func player_in_house() -> bool:
	return _in_house(player.global_position)


func in_grass(p: Vector3) -> bool:
	for r in _grass:
		if (r as Rect2).has_point(Vector2(p.x, p.z)):
			return true
	return false


## F12: switch it off (and back on) while you look round or test something.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F12:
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


# ------------------------------------------------------------ arrival

func _process(delta: float) -> void:
	if state != PLAYING:
		return
	flash = maxf(flash - delta, 0.0)
	if not _armed:
		# one creature: while it's still the second lamp in the hall
		# (Ch1Story's reveal) it isn't out here yet
		if (c.flags.get("power_cut", false) or "--hunt" in OS.get_cmdline_user_args()) and not player_in_house() \
				and (c.flags.get("reveal_done", false) or "--hunt" in OS.get_cmdline_user_args()) \
				and player.global_position.y > -0.5 and c.t > 3.0:
			_arrive()
		return
	_watch_player(delta)
	_tick_sounds(delta)
	for id in suspicion.keys():
		suspicion[id] = maxf(suspicion[id] - delta / 90.0, 0.0)
	_tick_hunts(delta)


## It comes onto the farm: somewhere far off and out of sight, and you hear
## it call once.
func _arrive() -> void:
	var options := []
	for i in spots.size():
		if spot_usable(i) and flat_dist(spots[i].pos, player.global_position) > ARRIVE_DIST and not is_spot_seen(spots[i].pos):
			options.append(i)
	if options.is_empty():
		for i in spots.size():
			if spot_usable(i):
				options.append(i)
	if options.is_empty():
		return
	_armed = true
	var m := Mimic.new()
	add_child(m)
	m.setup(self)
	m.place_at(options.pick_random())
	mimics.append(m)
	if not c.flags.get("hunt_heard", false):
		c.flags.hunt_heard = true
		var far: Vector3 = m.global_position + Vector3(0, 1.6, 0)
		get_tree().create_timer(6.0).timeout.connect(func():
			if state == PLAYING:
				play_at(snd["call"], far, 4.0)
				get_tree().create_timer(2.5).timeout.connect(func(): say("Something out in the dark answered nothing.", 3.5)))


# ------------------------------------------------------------ seeing

func _lit_at(p: Vector3) -> bool:
	if flash > 0.0 and not _in_house(p):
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


## Can it see you? Not through the house's walls and windows. Low in the
## tall grass, only when it's nearly on you. Otherwise in front of it, a
## clear line, and your torch on, you in a lamp's pool (or the lightning),
## or close.
func mimic_sees_player(m: Mimic) -> bool:
	if player.hidden != "" or player_in_house():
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


func heard_by(m: Mimic) -> Dictionary:
	var best := {}
	var best_k := 0.0
	var n := player.noise()
	var wet := 0.6 if raining else 1.0   # the rain covers your feet
	if n > 0.0:
		var reach := (8.0 if n > 1.5 else (3.2 if n > 0.75 else 1.1)) * wet
		var k := audible(player.global_position, m.global_position, reach)
		if k > best_k:
			best_k = k
			best = {"pos": player.global_position, "kind": "steps"}
	for e in sounds:
		var k := audible(e.pos, m.global_position, e.reach * wet)
		if k > best_k:
			best_k = k
			best = e
	return best


func audible(from: Vector3, to: Vector3, reach: float) -> float:
	var d := flat_dist(from, to)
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
		director.add(0.03 * reach / 4.0)


func _tick_sounds(delta: float) -> void:
	for e in sounds:
		e.t -= delta
	sounds = sounds.filter(func(e): return e.t > 0.0)


func play_at(stream: AudioStream, pos: Vector3, db := 0.0) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = db - (4.0 if raining else 0.0)
	p.unit_size = 5.0
	add_child(p)
	p.global_position = pos
	if player_in_house():
		p.attenuation_filter_cutoff_hz = 1200.0   # through the walls
	p.finished.connect(p.queue_free)
	p.play()


# ------------------------------------------------------------ places

func room_at(p: Vector3):
	if _in_house(p):
		return null
	var best = null
	var best_d := 6.0
	for r in rooms:
		var d := flat_dist(p, Vector3((r.rect as Rect2).get_center().x, 0, (r.rect as Rect2).get_center().y))
		if d < best_d:
			best_d = d
			best = r
	return best


func room_lit(_r) -> bool:
	return false


func lit_rooms() -> Array:
	return []


func cut_room_light(_r) -> void:
	pass


func cut_power() -> void:
	pass


func stand_point(p: Vector3) -> Vector3:
	return Vector3(p.x, 0, p.z)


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


func hide_by_id(id: String):
	for h in hides:
		if h.id == id:
			return h
	return null


func suspect(id: String, amount: float) -> void:
	suspicion[id] = clampf(suspicion.get(id, 0.0) + amount, 0.0, 1.0)


func suspect_near(pos: Vector3, amount: float, within := 3.0) -> void:
	for h in hides:
		if flat_dist(pos, h.check) < within:
			suspect(h.id, amount)


func spot_score(h: Dictionary, _sent_room) -> float:
	return suspicion.get(h.id, 0.0)


## The nearest yard waypoint it can walk straight to `p` from.
func _clear_node(p: Vector3) -> int:
	var best := -1
	var best_d := INF
	var space := get_world_3d().direct_space_state
	for id in nav_pos:
		var q: Vector3 = nav_pos[id]
		var d := flat_dist(p, q)
		if d >= best_d:
			continue
		var clear := true
		for h in [0.45, 1.3]:
			var rq := PhysicsRayQueryParameters3D.create(Vector3(q.x, h, q.z), Vector3(p.x, h, p.z), 1)
			if not space.intersect_ray(rq).is_empty():
				clear = false
				break
		if clear:
			best_d = d
			best = id
	return best if best >= 0 else astar.get_closest_point(Vector3(p.x, 0, p.z))


## Along the yard's paths. If you're in the house it goes as far as the
## nearest way in and no further.
func path_between(a: Vector3, b: Vector3) -> PackedVector3Array:
	var fb := Vector3(b.x, 0, b.z)
	if flat_dist(a, b) < 4.0 and not _in_house(b):
		var q := PhysicsRayQueryParameters3D.create(Vector3(a.x, 0.6, a.z), Vector3(b.x, 0.6, b.z), 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return PackedVector3Array([fb])
	var from := _clear_node(a)
	var to := _clear_node(b)
	var pts := astar.get_point_path(from, to)
	if not _in_house(b):
		pts.append(fb)
	return pts


# ------------------------------------------------------------ learning

func _watch_player(delta: float) -> void:
	brain.observe(delta, player.light_on, false)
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


# ------------------------------------------------------------ hunts

func _tick_hunts(delta: float) -> void:
	since_hunt += delta
	anger = maxf(anger - delta * 0.015, 0.0)
	watch_cd -= delta
	for m in mimics:
		if m.state == Mimic.State.HUNTING or m.hunt_wind > 0.0:
			return
	hunt_cd -= delta * (1.0 + anger * 0.6)
	if since_hunt < 22.0 or (hunt_cd > 0.0 and anger < 1.6):
		return
	for m in mimics:
		if m.state == Mimic.State.HIDING and not is_mimic_seen(m):
			if flat_dist(m.global_position, player.global_position) < 6.0:
				return
			if not director.can_hunt():
				hunt_cd = 10.0
				return
			m.begin_hunt()
			anger = 0.0
			hunt_cd = HUNT_EVERY * randf_range(0.85, 1.2)
			since_hunt = 0.0
			return


func hunt_length() -> float:
	return HUNT_LENGTH * randf_range(0.85, 1.15)


func on_hunt_started() -> void:
	player.shake = maxf(player.shake, 0.15)


func on_hunt_ended() -> void:
	since_hunt = 0.0


func on_caught_in_act() -> void:
	player.shake = maxf(player.shake, 0.25)
	anger += 0.8


func on_chase_started() -> void:
	player.shake = maxf(player.shake, 0.4)


func on_chase_ended() -> void:
	say("It's gone quiet.", 2.0)


# ------------------------------------------------------------ caught

func on_pounce(m: Mimic) -> void:
	_caught(m, "chase" if m.state == Mimic.State.CHASING else "ambush")


func on_found_hiding(m: Mimic) -> void:
	_caught(m, "hiding")


## The grab scare, then back to your last journal entry or checkpoint (or
## the start of the chapter, if you never wrote one).
func _caught(m: Mimic, scare: String) -> void:
	if state != PLAYING or player_in_house():
		return
	state = CAUGHT
	brain.save()
	m.visible = false
	m.set_process(false)
	var gs: Node = null
	for n in c.get_children():
		if n.get_script() == load("res://scripts/grab_scare.gd"):
			gs = n
	if gs == null:
		_restart()
		return
	gs.play(scare, _restart)


func _restart() -> void:
	if SaveGame.exists():
		c.load_game()
	else:
		get_tree().set_meta("boot_scene", "res://chapter1.tscn")
		get_tree().change_scene_to_file("res://boot.tscn")
