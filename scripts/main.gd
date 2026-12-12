extends Node3D
## Still Life: house-sit for Mrs Penner for five nights. Keep to her list.
## Something in the house is pretending to be furniture, and it only moves
## when you can't see it.

enum { TITLE, PLAYING, CAUGHT, NIGHT_DONE, WON }

const HOUR_SECS := 25.0          # 12 AM to 6 AM = 150 s per night
const SEE_RANGE := 12.5
const SEE_HALF_ANGLE := 27.0     # flashlight cone, degrees
const PORCH_RANGE := 2.0         # the porch light lets you see near the door
const BURST_HALF_ANGLE := 42.0
const BURST_RANGE := 9.0
const USE_RANGE := 1.9
const ROOM_VIEW_HALF_ANGLE := 45.0  # in a lit room you can see most of your view

# One creature. Each night it gets faster and bolder, never more numerous.
# interval = seconds between moves while unseen, charge = warning before it
# strikes, grace = how long it tolerates you near it with your back turned.
const NIGHTS := [
	{"interval": 15.0, "charge": 2.0, "bursts": 3, "grace": 1.8},
	{"interval": 12.5, "charge": 1.8, "bursts": 3, "grace": 1.5},
	{"interval": 10.0, "charge": 1.6, "bursts": 2, "grace": 1.3},
	{"interval": 8.0, "charge": 1.4, "bursts": 2, "grace": 1.1},
	{"interval": 6.5, "charge": 1.25, "bursts": 2, "grace": 0.9},
]

# Mrs Penner's list. Same every night, each task once, in a set window
# (hours after midnight).
const LIST := [
	{"id": "chairs", "text": "Count the chairs before bed. There are four.", "start": 0.0, "end": 1.5},
	{"id": "phone", "text": "I'll ring at a quarter to one. Pick up.", "start": 0.75, "end": 1.75},
	{"id": "clock", "text": "Wind the hall clock at two. Don't let it stop.", "start": 2.0, "end": 3.0},
	{"id": "porch", "text": "Never let the porch light go out.", "start": 3.6, "end": 4.6},
	{"id": "knock", "text": "If someone knocks before six, don't answer.", "start": 5.15, "end": 5.85},
]

const FAIL_TEXT := {
	"chairs": "You never finished counting. Somewhere a chair creaks, as if sat in.",
	"phone": "The ringing stops. You didn't pick up. Something in the house heard it too.",
	"clock": "The clock stops. The house is very quiet now.",
	"porch": "The porch stays dark. It's bolder in the dark.",
}
const DONE_TEXT := {
	"phone": "\"Did you count them? ...Good. Don't count them again.\" She hangs up.",
	"clock": "You wind it. The ticking carries on.",
	"porch": "Breaker reset. The porch light hums back on.",
}
const PROMPTS := {"phone": "[E] pick up", "clock": "[E] wind the clock",
	"porch": "[E] reset the breaker", "knock": "[E] open the door"}
const COUNT := ["One.", "Two.", "Three.", "Four.", "Five.", "Six."]

# Hunts: now and then (and sooner when you've provoked it) it drops the act
# and searches the house openly. Seconds between hunts, per night.
const HUNT_EVERY := [80.0, 68.0, 58.0, 50.0, 44.0]
const HUNT_LENGTH := [16.0, 18.0, 20.0, 22.0, 24.0]
const LURE_SECS := 14.0

var state := TITLE
var night := 0
var elapsed := 0.0
var bursts := 0
var agitation := 1.0
var move_interval := 12.0
var charge_time := 2.0
var close_grace := 1.5
var pounce_range := 2.0
var touch_range := 1.0   # this close (or touching) = caught, even while looking

var player: Player
var hud: Hud
var snd := {}
var spots := []
var spot_owner := {}
var fx := {}
var start_pos := Vector3.ZERO
var start_yaw := 0.0
var mimics := []
var spawn_times := []
var caught_by := ""
var tasks := {}           # id -> "waiting" | "active" | "done" | "missed"
var chairs_seen := []
var extra_chair := false
var porch_on := true
var porch_light: OmniLight3D
var loops := {}           # looping sound players by id
var _ray := PhysicsRayQueryParameters3D.new()
var brain := Brain.new()
var rooms: Array = []
var router: SoundRouter
var director: Director
var room_lights := {}     # room id -> OmniLight3D
var room_on := {}         # room id -> switch position
var power_on := true      # the breaker
var astar := AStar3D.new()
var nav_pos := {}         # astar id -> position
var dark_adapt := 0.0     # how used to the dark your eyes are
var _yaw_hist := []       # recent yaw samples, to notice quick look-behinds
var _turn_cd := 0.0
var anger := 0.0          # provocation: flares, catching it, missed tasks
var hunt_cd := 0.0        # time until the next hunt
var watch_cd := 30.0      # time until it may stand and watch you again
var since_hunt := 0.0
var things := {}          # real props you can change (dust sheets, laundry)
var usables: Array = []
var hides: Array = []
var used := {}            # usable id -> true once used tonight (sheets, laundry)
var banned := {}          # room id -> disguise kinds that no longer fit there
var noises := {}          # lure id -> {pos, t, trusted, player}


func _ready() -> void:
	if get_viewport() == get_tree().root and not ("--shots" in OS.get_cmdline_user_args()):
		get_tree().set_meta("boot_scene", "res://main.tscn")
		get_tree().change_scene_to_file.call_deferred("res://boot.tscn")
		return
	randomize()
	snd = {
		# creature sounds take recorded layers from res://audio/creature/ when
		# there are any (see docs/audio_sources.md), else the synth
		"growl": Sfx.recorded("growl", Sfx.growl()), "creak": Sfx.recorded("creak", Sfx.creak()),
		"shift": Sfx.recorded("shift", Sfx.shift()), "shriek": Sfx.recorded("shriek", Sfx.shriek()),
		"scream": Sfx.scream(), "drone": Sfx.drone(), "burst": Sfx.recorded("flare", Sfx.burst(), "player"), "pop": Sfx.pop(),
		"click": Sfx.click(), "ring": Sfx.recorded_loop("ring", Sfx.ring()), "tick": Sfx.recorded_loop("tick", Sfx.tick()),
		"knock": Sfx.recorded_loop("knock", Sfx.knock()), "step": Sfx.recorded("step", Sfx.step()),
		"hiss": Sfx.recorded("hiss", Sfx.hiss()), "call": Sfx.recorded("call", Sfx.hunt_call()),
		"cloth": Sfx.recorded("cloth", Sfx.cloth(), "house"),
		"lure_radio": Sfx.recorded_loop("radio", Sfx.radio()), "lure_kettle": Sfx.recorded_loop("kettle", Sfx.kettle()),
		"lure_alarm": Sfx.recorded_loop("alarm", Sfx.alarm()), "lure_phone": Sfx.recorded_loop("dial", Sfx.dial_tone()),
		"gasp": Sfx.recorded("gasp", Sfx.gasp(), "player"),
	}
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.BLACK
	env.ambient_light_energy = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var world := Node3D.new()
	world.name = "House"
	add_child(world)
	var info := House.build(world)
	spots = info.spots
	fx = info.stations
	start_pos = info.start_pos
	start_yaw = info.start_yaw
	rooms = info.rooms
	things = info.things
	usables = info.usables
	hides = info.hides
	for r in rooms:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.86, 0.66)
		l.light_energy = 1.5
		l.omni_range = 7.5 if r.id != "hall" else 9.0
		l.shadow_enabled = true
		l.visible = false
		world.add_child(l)
		l.global_position = r.light
		room_lights[r.id] = l
		room_on[r.id] = false
	var ids := {}
	for name in info.nav.points.keys():
		var id := ids.size()
		ids[name] = id
		astar.add_point(id, info.nav.points[name])
		nav_pos[id] = info.nav.points[name]
	for link in info.nav.links:
		astar.connect_points(ids[link[0]], ids[link[1]])

	porch_light = OmniLight3D.new()
	porch_light.light_color = Color(1.0, 0.8, 0.5)
	porch_light.light_energy = 1.3
	porch_light.omni_range = 2.2
	porch_light.shadow_enabled = true
	world.add_child(porch_light)
	porch_light.global_position = fx.porch
	for id in ["ring", "tick", "knock"]:
		var p := AudioStreamPlayer3D.new()
		p.stream = snd[id]
		p.unit_size = 2.5 if id == "tick" else 5.0
		world.add_child(p)
		loops[id] = p
	loops.ring.global_position = fx.phone
	loops.tick.global_position = fx.clock
	loops.knock.global_position = fx.door

	player = Player.new()
	add_child(player)
	add_child.call_deferred(load("res://scripts/looks.gd").new())
	player.reset(start_pos, start_yaw)
	player.burst_requested.connect(burst)
	player.click_bursts = true
	player.interact_requested.connect(interact)
	player.made_sound.connect(make_sound)
	_hands_setup(world)

	# the house at night under the drone: fridge, room tone, wind on the walls, settling
	var amb := Ambience.new()
	add_child(amb)
	amb.setup(player)
	var drone := AudioStreamPlayer.new()
	drone.stream = snd["drone"]
	drone.volume_db = -12.0
	drone.autoplay = true
	add_child(drone)
	router = SoundRouter.new()
	add_child(router)
	router.setup(self, drone)
	director = Director.new()
	add_child(director)
	director.setup(self)

	hud = Hud.new()
	add_child(hud)
	hud.show_screen("STILL LIFE",
		"You're house-sitting for Mrs Penner. She left a list.\n" +
		"Something here pretends to be furniture. It can't move\n" +
		"while you can see it. If a thing is gone, or one too many...\n\n" +
		"WASD move  Shift run  C/Ctrl crouch  E use  F light  Tab list\n" +
		"Click or Q: overcharge the light (last resort)\n\n" +
		"Click to begin" + ("\n(It remembers you. Backspace to make it forget.)" if not brain.unlocks.is_empty() else ""))

	if "--shots" in OS.get_cmdline_user_args():
		add_child(preload("res://scripts/dev_shots.gd").new())
	if "--doordemo" in OS.get_cmdline_user_args():
		add_child(load("res://scripts/dev_door.gd").new())
	if "--wardrobedemo" in OS.get_cmdline_user_args():
		add_child(load("res://scripts/dev_wardrobe.gd").new())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--motion="):
			add_child(load("res://scripts/dev_motion.gd").new())


func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func hour() -> float:
	return elapsed / HOUR_SECS


# ---------------------------------------------------------------- nights

func start_night(n: int) -> void:
	night = n
	var cfg: Dictionary = NIGHTS[n]
	for m in mimics:
		m.queue_free()
	mimics.clear()
	spot_owner.clear()
	elapsed = 0.0
	bursts = cfg.bursts
	agitation = 1.0
	move_interval = cfg.interval
	charge_time = cfg.charge
	close_grace = cfg.grace
	tasks = {}
	for t in LIST:
		tasks[t.id] = "waiting"
	chairs_seen = []
	extra_chair = false
	power_on = true
	for r in rooms:
		room_on[r.id] = false
	_reset_things()
	anger = 0.0
	since_hunt = 0.0
	hunt_cd = HUNT_EVERY[n] * randf_range(0.6, 0.8)
	_set_porch(true)
	_stop_loops()
	loops.tick.play()
	player.reset(start_pos, start_yaw)
	player.enabled = true
	hud.red.color.a = 0.0
	hud.hide_screen()
	hud.say("Night %d" % (n + 1), 3.0)
	spawn_times = [0.0]
	brain.reset_night()
	state = PLAYING
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if Bg.may_grab() else Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	hud.white.color.a = player.blind * 0.95
	_adapt_eyes(delta)
	if state != PLAYING:
		return
	elapsed += delta
	_watch_player(delta)
	_tick_noises(delta)
	_tick_sounds(delta)
	_tick_suspicion(delta)
	_tick_hunts(delta)
	while not spawn_times.is_empty() and elapsed >= spawn_times[0]:
		spawn_times.pop_front()
		_spawn()
	_update_list()
	_update_hud()
	if elapsed >= HOUR_SECS * 6.0:
		_night_done()


func _spawn() -> void:
	var options := []
	for i in spots.size():
		if not spot_usable(i):
			continue
		if flat_dist(spots[i].pos, player.global_position) > 9.0 and not is_spot_seen(spots[i].pos):
			options.append(i)
	if options.is_empty():
		return
	var m := Mimic.new()
	add_child(m)
	m.setup(self)
	m.place_at(options.pick_random())
	mimics.append(m)


func _stop_loops() -> void:
	for p in loops.values():
		p.stop()
	for id in noises.keys():
		stop_noise(id, false)


func _night_done() -> void:
	player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_stop_loops()
	var learned := "\n".join(brain.end_night())
	if learned != "":
		learned = "\n\n" + learned
	if night >= NIGHTS.size() - 1:
		state = WON
		hud.show_screen("6:00 AM", "Mrs Penner comes home. She counts the chairs.\nShe smiles at you for a long time." + learned + "\n\nClick to play again")
	else:
		state = NIGHT_DONE
		hud.show_screen("6:00 AM", ("Night %d survived." % (night + 1)) + learned + "\n\nClick to continue")


func _lose(title: String, text: String, fade := 0.5) -> void:
	if director != null:
		director.on_death()
	state = CAUGHT
	player.enabled = false
	player.shake = 1.0
	play_at(snd["scream"], player.camera.global_position)
	_stop_loops()
	var tw := create_tween()
	tw.tween_interval(0.25)
	tw.tween_property(hud.red, "color:a", 0.85, fade)
	tw.tween_callback(func():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.show_screen(title, text + "\n\nClick to try night %d again" % (night + 1)))


func on_pounce(m: Mimic) -> void:
	if state != PLAYING:
		return
	caught_by = m.kind
	m.pounce_at(player.camera)
	_lose("CAUGHT", "It was the %s." % caught_by.replace("_", " "))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_BACKSPACE and state == TITLE:
		brain.forget()
		hud.subtitle.text = hud.subtitle.text.replace("\n(It remembers you. Backspace to make it forget.)", "\n(It has forgotten you.)")
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		match state:
			TITLE, WON:
				start_night(0)
			NIGHT_DONE:
				start_night(night + 1)
			CAUGHT:
				if hud.screen.visible:
					start_night(night)
			PLAYING:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if Bg.may_grab() else Input.MOUSE_MODE_VISIBLE


# ---------------------------------------------------------------- seeing

## Can the player see this point right now? It has to be lit (by your beam,
## or by the porch light near the door), in front of you, and not blocked.
## need_beam = false skips the lighting test (used by the overcharge flare).
func is_point_seen(p: Vector3, half_angle := SEE_HALF_ANGLE, max_range := SEE_RANGE, need_beam := true) -> bool:
	var cam := player.camera
	var o := cam.global_position
	var to := p - o
	var d := to.length()
	if d > max_range or d < 0.001:
		return false
	var c := player.forward().dot(to / d)
	var lit := false
	if not need_beam or player.beam_on():
		lit = c >= cos(deg_to_rad(half_angle))
	if not lit and porch_on and power_on and p.distance_to(fx.porch) < PORCH_RANGE + 1.0:
		lit = c >= cos(deg_to_rad(34.0))
	if not lit and dark_adapt > 0.6 and d < 3.5:
		lit = c >= cos(deg_to_rad(40.0))  # eyes used to the dark: close shapes only
	if not lit and room_lit(room_at(p)):
		lit = c >= cos(deg_to_rad(ROOM_VIEW_HALF_ANGLE))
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


# ---------------------------------------------------------------- the light

## Overcharge burst: drives it off, but it's loud, it blinds you, and it
## comes back angrier. A last resort.
func burst() -> void:
	if state != PLAYING:
		return
	if bursts <= 0:
		hud.say("No charge left.", 1.5)
		return
	bursts -= 1
	director.add(0.35)
	brain.on_burst()
	player.fire_burst()
	play_at(snd["burst"], player.camera.global_position)
	agitation += 0.1
	var hit := false
	for m in mimics:
		if m.state != Mimic.State.POUNCING and is_mimic_seen(m, BURST_HALF_ANGLE, BURST_RANGE, false):
			m.repel()
			hit = true
	anger += 1.0 if hit else 0.35
	if hit:
		agitation += 0.25
		hud.say("Something shrieks and scrambles off into the dark. It sounded angry.", 3.0)
	else:
		hud.say("The flare dies. Nothing there.", 2.0)


# ---------------------------------------------------------------- the list

func _set_porch(on: bool) -> void:
	porch_on = on
	_refresh_lights()


func _update_list() -> void:
	var h := hour()
	for t in LIST:
		var id: String = t.id
		if tasks[id] == "waiting" and h >= t.start:
			tasks[id] = "active"
			_begin(id)
		elif tasks[id] == "active" and h >= t.end:
			_end(id)
	if tasks.chairs == "active":
		_count_chairs()


func _begin(id: String) -> void:
	match id:
		"phone":
			loops.ring.play()
		"clock":
			loops.tick.pitch_scale = 0.8
			hud.say("The hall clock is slowing down.", 2.5)
		"porch":
			_set_porch(false)
			play_at(snd["pop"], fx.porch)
		"knock":
			loops.knock.play()


## The window passed without it being done.
func _end(id: String) -> void:
	if id == "knock":
		tasks[id] = "done"
		loops.knock.stop()
		return
	match id:
		"phone":
			loops.ring.stop()
		"clock":
			loops.tick.stop()
	tasks[id] = "missed"
	agitation += 0.4
	anger += 1.0
	hud.say(FAIL_TEXT[id], 3.5)


func _complete(id: String) -> void:
	tasks[id] = "done"
	brain.on_task_done()
	director.on_progress()
	match id:
		"phone":
			loops.ring.stop()
		"clock":
			loops.tick.pitch_scale = 1.0
		"porch":
			_set_porch(true)
	play_at(snd["click"], player.camera.global_position)
	make_sound(player.global_position, 3.0, "task")
	hud.say(DONE_TEXT.get(id, ""), 4.0)


func _count_chairs() -> void:
	var eye := player.camera.global_position
	for i in fx.chairs.size():
		if i in chairs_seen:
			continue
		var c: Vector3 = fx.chairs[i]
		if eye.distance_to(c) < 6.0 and is_point_seen(c):
			chairs_seen.append(i)
			hud.say(COUNT[_chair_total() - 1], 1.5)
	# if it is posing as a chair, it gets counted too
	for m in mimics:
		if not extra_chair and m.kind == "armchair" and m.state == Mimic.State.HIDING \
				and eye.distance_to(m.global_position) < 6.0 and is_mimic_seen(m):
			extra_chair = true
			hud.say(COUNT[_chair_total() - 1], 1.5)
	if chairs_seen.size() >= fx.chairs.size():
		tasks.chairs = "done"
		brain.on_task_done()
		hud.say("Five. You count again. Four." if extra_chair else "Four chairs. Good.", 4.0)


func _chair_total() -> int:
	return chairs_seen.size() + (1 if extra_chair else 0)


func _fixture_for(id: String) -> Vector3:
	match id:
		"phone": return fx.phone
		"clock": return fx.clock
		"porch": return fx.breaker
		"knock": return fx.door
	return Vector3(INF, INF, INF)


func _near_task() -> String:
	for id in ["phone", "clock", "porch", "knock"]:
		if tasks.get(id) == "active" and player.camera.global_position.distance_to(_fixture_for(id)) < USE_RANGE:
			return id
	return ""


func interact() -> void:
	if state != PLAYING:
		return
	if player.hidden != "" and not player.walk_in:
		_unhide()
		return
	var eye := player.camera.global_position
	if not power_on and eye.distance_to(fx.breaker) < USE_RANGE:
		power_on = true
		_refresh_lights()
		play_at(snd["click"], fx.breaker)
		if tasks.get("porch") == "active":
			_complete("porch")
		else:
			hud.say("The power comes back on.", 2.0)
		return
	var sw = _near_switch()
	if sw != null and _near_task() == "":
		room_on[sw.id] = not room_on[sw.id]
		_refresh_lights()
		play_at(snd["click"], sw.switch)
		if not power_on:
			hud.say("Nothing. The power's off.", 2.0)
		elif room_on[sw.id]:
			_flush(sw)
		return
	var id := _near_task()
	if id == "knock":
		_lose("YOU ANSWERED", "She told you not to.", 0.15)
		return
	elif id != "":
		_complete(id)
		return
	var h = _near_hide()
	if h != null:
		_hide(h)
		return
	var u = _near_usable()
	if u != null:
		_use(u)


## Where the creature expects you to go next: the fixture for the current task.
func lure_point() -> Vector3:
	var n := trusted_noise()
	if not n.is_empty():
		return n.pos
	for id in ["phone", "clock", "porch"]:
		if tasks.get(id) == "active":
			return _fixture_for(id)
	return player.global_position


# ---------------------------------------------------------------- hud

func _update_hud() -> void:
	var hours := int(elapsed / HOUR_SECS)
	var mins := int(fmod(elapsed, HOUR_SECS) / HOUR_SECS * 60.0)
	hud.clock.text = "Night %d   %d:%02d AM" % [night + 1, 12 if hours == 0 else hours, mins]
	var bars := int(ceil(player.battery * 10.0))
	hud.battery.text = "Light [%s%s]" % ["|".repeat(bars), ".".repeat(10 - bars)]
	hud.battery.modulate = Color(1, 0.5, 0.4) if player.battery < 0.2 else Color(1, 1, 1)
	hud.charges.text = "Charges " + "*".repeat(bursts)
	# only what needs doing now, unless you hold Tab to read the whole list
	var full := Input.is_key_pressed(KEY_TAB)
	var lines := []
	for t in LIST:
		var st: String = tasks[t.id]
		if not full and st != "active":
			continue
		var mark := "  "
		if st == "active":
			mark = "> "
		elif st == "done" and t.id != "knock":
			mark = "x "
		elif st == "missed":
			mark = "- "
		var extra := "  (%d)" % _chair_total() if t.id == "chairs" and st == "active" else ""
		lines.append(mark + t.text + extra)
	hud.list_lines.text = "\n".join(lines)
	var prompt: String = PROMPTS.get(_near_task(), "")
	if prompt == "":
		if not power_on and player.camera.global_position.distance_to(fx.breaker) < USE_RANGE:
			prompt = "[E] reset the breaker"
		elif _near_switch() != null:
			prompt = "[E] light switch"
		elif player.hidden != "" and not player.walk_in:
			prompt = "[E] get out"
		elif _near_hide() != null:
			prompt = _near_hide().prompt
		elif _near_usable() != null:
			prompt = _near_usable().prompt
		elif hands.prompt_text() != "":
			prompt = "[hold click] " + hands.prompt_text()
	hud.prompt.text = prompt


## Amnesia-style hands (Hands, PhysDoor, Pocket): real doors on the four
## room doorways, starting open; real pockets in the real coat racks. A
## "coat rack" that is the creature has pockets too, and a hand in them
## is a hand on it.
var hands: Hands


func _hands_setup(world: Node3D) -> void:
	hands = Hands.new(player)
	Glint.player = player
	add_child(hands)
	hands.noise = make_sound
	hands.hint = func(text: String): hud.say(text, 4.0)
	hands.touched = func(m): on_pounce(m)
	var wood := Props.mat("wood")
	for d in [[-1.0, -4.0, -1.0], [-1.0, 4.0, -1.0], [1.0, -3.0, 1.0], [1.0, 5.0, 1.0]]:
		var hinge := Vector3(d[0], 0.005, d[1] - House.GAP * 0.5)
		var door := PhysDoor.make(world, hinge, Vector3(0, 0, 1), House.GAP - 0.04, 2.07, d[2], wood, 1.5)
		door.noise = make_sound
	for hw in Hideaway.all:
		hw.player = player
		for d in hw.doors:
			d.noise = make_sound
		hw.entered.connect(_shut_in.bind(hw.id))
		hw.left.connect(func(): if player.walk_in and player.hidden == hw.id: player.set_walk_in(""))
	for n in world.get_children():
		if n is Node3D and n.get_meta("prop", "") == "coat_rack":
			var coat: Node3D = null
			for k in n.get_children():
				if k is MeshInstance3D and (k as MeshInstance3D).mesh is CapsuleMesh:
					coat = k
					break
			var pk := Pocket.make(world, (n as Node3D).global_position + Vector3(0, 1.05, 0), "the coat's pockets", func(): hud.say("Tissues, and a bus ticket from years ago.", 3.0), coat)
			pk.noise = make_sound


func play_at(stream: AudioStream, pos: Vector3, db := 0.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = db
	p.unit_size = 5.0
	add_child(p)
	# heard from the doorway it leaks through, muffled, if not in view
	var r: Array = router.route(pos) if router != null else [pos, 5000.0, 1.0]
	p.global_position = r[0]
	p.attenuation_filter_cutoff_hz = r[1]
	p.unit_size *= r[2]
	p.finished.connect(p.queue_free)
	p.play()


# ---------------------------------------------------------------- learning

## Feed the brain: how much you use the light, how often you whip round, and
## which disguises you walk up to and study versus glance at and pass.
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


# ---------------------------------------------------------------- rooms and lights

func room_at(p: Vector3):
	for r in rooms:
		if (r.rect as Rect2).has_point(Vector2(p.x, p.z)):
			return r
	return null


func room_lit(r) -> bool:
	return r != null and power_on and room_on.get(r.id, false)


func lit_rooms() -> Array:
	return rooms.filter(func(r): return room_lit(r))


func _refresh_lights() -> void:
	for r in rooms:
		room_lights[r.id].visible = room_lit(r)
	porch_light.visible = porch_on and power_on


func _near_switch():
	for r in rooms:
		if player.camera.global_position.distance_to(r.switch) < 1.5:
			return r
	return null


## The creature reached a switch. You hear the click, wherever you are.
func cut_room_light(r: Dictionary) -> void:
	if room_on.get(r.id, false):
		room_on[r.id] = false
		_refresh_lights()
		play_at(snd["click"], r.switch, 4.0)


func cut_power() -> void:
	if power_on:
		power_on = false
		_refresh_lights()
		play_at(snd["pop"], fx.breaker, 4.0)
		hud.say("Every light in the house goes out.", 2.5)


## A spot on the floor just in front of a wall fixture, inside its room.
func stand_point(p: Vector3) -> Vector3:
	var r = room_at(p)
	var flat := Vector3(p.x, 0, p.z)
	if r == null:
		return flat
	var c: Vector2 = (r.rect as Rect2).get_center()
	var dir := (Vector3(c.x, 0, c.y) - flat).normalized()
	return flat + dir * 0.55


func _nearest_node(p: Vector3, room) -> int:
	var best := -1
	var best_d := INF
	for id in nav_pos.keys():
		var q: Vector3 = nav_pos[id]
		if room != null and room_at(q) != room:
			continue
		var d := flat_dist(p, q)
		if d < best_d:
			best_d = d
			best = id
	if best < 0:
		return astar.get_closest_point(Vector3(p.x, 0, p.z))
	return best


## Route through the rooms (doors, the hall) from a to b.
func path_between(a: Vector3, b: Vector3) -> PackedVector3Array:
	var fb := Vector3(b.x, 0, b.z)
	var ra = room_at(a)
	var rb = room_at(b)
	if ra != null and ra == rb:
		return PackedVector3Array([fb])
	var pts := astar.get_point_path(_nearest_node(a, ra), _nearest_node(b, rb))
	pts.append(fb)
	return pts


func has_line_of_sight(p: Vector3) -> bool:
	_ray.from = player.camera.global_position
	_ray.to = p
	_ray.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


func on_caught_in_act() -> void:
	player.shake = maxf(player.shake, 0.25)
	anger += 0.8


func on_chase_started() -> void:
	player.shake = maxf(player.shake, 0.4)
	hud.say("RUN.", 1.2)


func on_chase_ended() -> void:
	hud.say("It's gone quiet.", 2.0)


## Your eyes. With the torch on (or in a lit room) they close down and the
## edges of the room fall to black. Torch off, and over a few seconds they
## open until shapes come back as dim grey. The flare undoes it at once.
func _adapt_eyes(delta: float) -> void:
	var bright := player.beam_on() or room_lit(room_at(player.global_position)) or player.blind > 0.1
	if bright:
		dark_adapt = maxf(dark_adapt - delta * 3.0, 0.0)
	else:
		dark_adapt = minf(dark_adapt + delta / 4.5, 1.0)
	RenderingServer.global_shader_parameter_set("dark_adapt", dark_adapt * dark_adapt)


# ---------------------------------------------------------------- hunts

## Counts down to the next hunt. Provoke it enough and it comes sooner.
func _tick_hunts(delta: float) -> void:
	since_hunt += delta
	anger = maxf(anger - delta * 0.015, 0.0)
	for m in mimics:
		if m.state == Mimic.State.HUNTING or m.hunt_wind > 0.0:
			return
	hunt_cd -= delta * (1.0 + anger * 0.6)
	watch_cd -= delta
	if elapsed < 25.0 or since_hunt < 22.0:
		return
	if hunt_cd > 0.0 and anger < 1.6:
		return
	for m in mimics:
		if m.state == Mimic.State.HIDING and not is_mimic_seen(m):
			# never starts a hunt right on top of you: it slips away first
			if flat_dist(m.global_position, player.global_position) < 6.0:
				var far: int = m._hide_spot(m.global_position, 0.0, true)
				if far < 0 or flat_dist(spots[far].pos, player.global_position) < 6.0:
					return
				m.place_at(far)
			if not director.can_hunt():
				hunt_cd = 10.0  # ask again in a bit
				return
			m.begin_hunt()
			anger = 0.0
			hunt_cd = HUNT_EVERY[night] * randf_range(0.85, 1.2)
			since_hunt = 0.0
			return


func hunt_length() -> float:
	return HUNT_LENGTH[night] * randf_range(0.85, 1.15)


func on_hunt_started() -> void:
	player.shake = maxf(player.shake, 0.15)


func on_hunt_ended() -> void:
	since_hunt = 0.0
	hud.say("It's gone quiet.", 2.5)


## Can it see you? Hidden, never (unless it looks in). Otherwise: in front of
## it, a clear line, and either your light is on, the room is lit, or you're close.
func mimic_sees_player(m: Mimic) -> bool:
	if player.hidden != "":
		return false
	var head := m.global_position + Vector3(0, 0.6, 0)
	var eye := player.camera.global_position
	var to := eye - head
	var d := to.length()
	if d > 10.0:
		return false
	var fwd := m.global_transform.basis.z
	var flat := Vector3(to.x, 0, to.z).normalized()
	if d > 2.2 and fwd.dot(flat) < cos(deg_to_rad(75.0)):
		return false
	var visible := player.beam_on() or room_lit(room_at(player.global_position)) or d < 4.0
	if not visible:
		return false
	return has_line_of_sight(head)


## Did it hear you? Every sound has a reach in the open (running 8 m,
## walking 3.2, creeping 1.1); each wall or shut door between cuts it to
## 40%. Besides your feet: the torch click, hiding-place creaks, things you
## use. It goes where the sound came from, not to you (`last_heard`).
const WALL_CUT := 0.4
var sounds: Array = []           # [{pos, reach, kind, t}]
var last_heard := Vector3.ZERO
var last_heard_kind := ""


func mimic_hears_player(m: Mimic) -> bool:
	var ev := heard_by(m)
	if ev.is_empty():
		return false
	last_heard = ev.pos
	last_heard_kind = ev.kind
	return true


## The loudest sound it can hear right now, or {}.
func heard_by(m: Mimic) -> Dictionary:
	var best := {}
	var best_k := 0.0
	var n := player.noise()
	if n > 0.0:
		var reach := 8.0 if n > 1.5 else (3.2 if n > 0.75 else 1.1)
		var k := audible(player.global_position, m.global_position, reach)
		if k > best_k:
			best_k = k
			best = {"pos": player.global_position, "kind": "steps"}
	for e in sounds:
		var k := audible(e.pos, m.global_position, e.reach)
		if k > best_k:
			best_k = k
			best = e
	return best


## > 0 if a sound with `reach` (m, in the open) made at `from` gets to `to`
## through whatever walls and doors are between: how far inside its reach.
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


## Something you did made a sound: it can hear it for half a second.
func make_sound(pos: Vector3, reach: float, kind: String) -> void:
	sounds.append({"pos": pos, "reach": reach, "kind": kind, "t": 0.5})
	if reach >= 4.0 and director != null:
		director.add(0.03 * reach / 4.0)
	if kind == "gasp":
		play_at(snd["gasp"], player.camera.global_position, 2.0)


# ---------------------------------------------------------------- suspicion
## How much each hiding place is under suspicion, 0..1, from evidence: it
## saw you go in (1), heard something by it (+0.5), it's been used on
## earlier nights (+0.1 a time, up to 0.4), it's in the room it was sent
## toward (+0.1). Evidence fades over about a minute and a half. It never
## knows where you are unless one of its senses told it.
var suspicion := {}
const SUSPICION_FADE := 1.0 / 90.0


func suspect(id: String, amount: float) -> void:
	suspicion[id] = clampf(suspicion.get(id, 0.0) + amount, 0.0, 1.0)


func suspect_near(pos: Vector3, amount: float, within := 3.0) -> void:
	for h in hides:
		if flat_dist(pos, h.check) < within:
			suspect(h.id, amount)


func spot_score(h: Dictionary, sent_room) -> float:
	var s: float = suspicion.get(h.id, 0.0)
	s += minf(0.1 * brain.uses.get("hide_" + h.id, 0), 0.4)
	if sent_room != null and sent_room.id == h.room:
		s += 0.1
	return s


func _tick_suspicion(delta: float) -> void:
	for id in suspicion.keys():
		suspicion[id] = maxf(suspicion[id] - SUSPICION_FADE * delta, 0.0)


func _tick_sounds(delta: float) -> void:
	for e in sounds:
		e.t -= delta
	sounds = sounds.filter(func(e): return e.t > 0.0)


## Turning a light on in the room it's hunting can scare it out, the first
## few times.
func _flush(r: Dictionary) -> void:
	for m in mimics:
		if m.state == Mimic.State.HUNTING and room_at(m.global_position) == r:
			brain.on_trick("flush")
			if randf() < brain.flush_chance():
				m.flush()
			else:
				hud.say("It doesn't even flinch.", 2.0)


# ---------------------------------------------------------------- lures

func _near_usable():
	var eye := player.camera.global_position
	var best = null
	var best_d := USE_RANGE
	for u in usables:
		if used.get(u.id, false) or noises.has(u.id):
			continue
		if u.id == "phone" and tasks.get("phone") == "active":
			continue
		var d := eye.distance_to(u.pos)
		if d < best_d:
			best_d = d
			best = u
	return best


func _use(u: Dictionary) -> void:
	match u.kind:
		"lure":
			start_noise(u.id, u.pos)
		"sheet":
			used[u.id] = true
			var chair: Node3D = things[u.id]
			for c in chair.get_children():
				if c is MeshInstance3D and c.material_override == Props.mat("dust_sheet"):
					c.material_override = Props.mat("fabric_green")
			play_at(snd["cloth"], u.pos)
			_ban(u.room, "armchair")
			# every sheet off: a sheeted chair anywhere is a giveaway
			if used.get("sheet_living", false) and used.get("sheet_bedroom", false):
				for r in rooms:
					_ban(r.id, "armchair")
			hud.say("Green velvet under the sheet. Now a covered chair would stand out.", 3.0)
		"laundry":
			used[u.id] = true
			things[u.id].visible = false
			for c in things[u.id].get_children():
				if c is CollisionObject3D:
					c.collision_layer = 0
			play_at(snd["cloth"], u.pos)
			_ban(u.room, "laundry")
			hud.say("You bundle it into the basket. One less heap to wonder about.", 3.0)


func _ban(room_id: String, kind: String) -> void:
	if not banned.has(room_id):
		banned[room_id] = []
	if not (kind in banned[room_id]):
		banned[room_id].append(kind)


## The disguises that still fit a spot, given what you've changed.
func allowed_kinds(i: int) -> Array:
	var s: Dictionary = spots[i]
	var r = room_at(s.pos)
	if r == null or not banned.has(r.id):
		return s.kinds
	return s.kinds.filter(func(k): return not (k in banned[r.id]))


func spot_usable(i: int) -> bool:
	return not spot_owner.has(i) and not allowed_kinds(i).is_empty()


func _reset_things() -> void:
	for id in used.keys():
		if id.begins_with("sheet_"):
			for c in things[id].get_children():
				if c is MeshInstance3D and c.material_override == Props.mat("fabric_green"):
					c.material_override = Props.mat("dust_sheet")
		elif id.begins_with("laundry_"):
			things[id].visible = true
			for c in things[id].get_children():
				if c is CollisionObject3D:
					c.collision_layer = 1
	used.clear()
	banned.clear()
	if player != null and player.hidden != "":
		_unhide()


## Switch something noisy on. Whether it falls for it is decided now, and
## gets less likely each time you use the same trick.
func start_noise(id: String, pos: Vector3) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = snd["lure_" + id]
	p.unit_size = 6.0
	add_child(p)
	p.global_position = pos
	p.play()
	noises[id] = {"id": id, "pos": pos, "t": LURE_SECS, "trusted": randf() < brain.lure_trust(id), "player": p}
	brain.on_trick("lure_" + id)
	play_at(snd["click"], pos)


func stop_noise(id: String, by_it := false) -> void:
	if not noises.has(id):
		return
	var n: Dictionary = noises[id]
	n.player.stop()
	n.player.queue_free()
	noises.erase(id)
	if by_it:
		# it found the noise and switched it off. You hear the click.
		play_at(snd["click"], n.pos, 4.0)


func _tick_noises(delta: float) -> void:
	for id in noises.keys():
		noises[id].t -= delta
		if noises[id].t <= 0.0:
			stop_noise(id)


## The most recent noise it believes, or {}.
func trusted_noise() -> Dictionary:
	var best := {}
	for n in noises.values():
		if n.trusted and (best.is_empty() or n.t > best.t):
			best = n
	return best


# ---------------------------------------------------------------- hiding

func _near_hide():
	for h in hides:
		if h.get("walk_in", false):
			continue
		if flat_dist(player.global_position, h.enter) < 0.9:
			return h
	return null


func _hide(h: Dictionary) -> void:
	# it watched you go in
	for m in mimics:
		if m.state in [Mimic.State.HUNTING, Mimic.State.CHASING] and mimic_sees_player(m):
			suspect(h.id, 1.0)
	brain.on_trick("hide_" + h.id)
	player.hide_in(h.id, h.eye, h.yaw)
	hud.set_hiding(h.look)
	play_at(snd["creak"], h.eye, -4.0)
	make_sound(h.eye, 4.0, "creak")


## Shut yourself in a wardrobe (walk-in hiding, no teleport).
func _shut_in(id: String) -> void:
	for m in mimics:
		if m.state in [Mimic.State.HUNTING, Mimic.State.CHASING] and mimic_sees_player(m):
			suspect(id, 1.0)
	brain.on_trick("hide_" + id)
	player.set_walk_in(id)


func _unhide() -> void:
	if player.walk_in:
		player.set_walk_in("")
		return
	for h in hides:
		if h.id == player.hidden:
			player.unhide(h.enter)
			play_at(snd["creak"], h.eye, -4.0)
			make_sound(h.eye, 4.0, "creak")
	hud.set_hiding("")


func hide_by_id(id: String):
	for h in hides:
		if h.id == id:
			return h
	return null


## It looked in and you were there.
func on_found_hiding(m: Mimic) -> void:
	if state != PLAYING:
		return
	var h = hide_by_id(player.hidden)
	if h != null and player.walk_in:
		# it tears the doors open on you
		for hw in Hideaway.all:
			if hw.id == h.id:
				hw.burst_open()
		player.set_walk_in("")
	elif h != null:
		player.unhide(h.enter)
	hud.set_hiding("")
	caught_by = m.kind
	m.pounce_at(player.camera)
	_lose("FOUND", "Its fingers found you.")
