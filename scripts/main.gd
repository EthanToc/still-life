extends Node3D
## Still Life: survive five nights in a dark house while things that pose as
## furniture creep closer whenever you are not looking at them.

enum { TITLE, PLAYING, CAUGHT, NIGHT_DONE, WON }

const HOUR_SECS := 25.0          # 12 AM to 6 AM = 150 s per night
const SEE_RANGE := 12.5
const SEE_HALF_ANGLE := 29.0     # flashlight cone, degrees
const PHOTO_RANGE := 9.0
const CHORE_DEADLINE := 25.0

# One creature. Each night it gets faster and bolder, never more numerous.
# interval = seconds between moves while unseen, charge = warning before it
# strikes, grace = how long it tolerates you standing near it unwatched.
const NIGHTS := [
	{"interval": 15.0, "charge": 2.0, "film": 6, "chore_gap": 28.0, "grace": 1.8},
	{"interval": 12.5, "charge": 1.8, "film": 6, "chore_gap": 25.0, "grace": 1.5},
	{"interval": 10.0, "charge": 1.6, "film": 5, "chore_gap": 22.0, "grace": 1.3},
	{"interval": 8.0, "charge": 1.4, "film": 5, "chore_gap": 19.0, "grace": 1.1},
	{"interval": 6.5, "charge": 1.25, "film": 4, "chore_gap": 16.0, "grace": 0.9},
]

var state := TITLE
var night := 0
var elapsed := 0.0
var film := 0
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
var stations := []
var start_pos := Vector3.ZERO
var start_yaw := 0.0
var mimics := []
var spawn_times := []
var chore_timer := 0.0
var photo_cd := 0.0
var caught_by := ""
var _ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	randomize()
	snd = {
		"growl": Sfx.growl(), "creak": Sfx.creak(), "shift": Sfx.shift(), "shriek": Sfx.shriek(),
		"shutter": Sfx.shutter(), "scream": Sfx.scream(), "drone": Sfx.drone(),
		"phone": Sfx.ring(), "kettle": Sfx.kettle(), "breaker": Sfx.buzz(), "tap": Sfx.water(),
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
	start_pos = info.start_pos
	start_yaw = info.start_yaw
	for s in info.stations:
		var p := AudioStreamPlayer3D.new()
		p.stream = snd[s.id]
		p.unit_size = 5.0
		p.max_db = 0.0
		world.add_child(p)
		p.global_position = s.pos
		s["player"] = p
		s["active"] = false
		s["left"] = 0.0
		stations.append(s)

	player = Player.new()
	add_child(player)
	player.reset(start_pos, start_yaw)
	player.photo_requested.connect(take_photo)
	player.interact_requested.connect(interact)

	var drone := AudioStreamPlayer.new()
	drone.stream = snd["drone"]
	drone.volume_db = -12.0
	drone.autoplay = true
	add_child(drone)

	hud = Hud.new()
	add_child(hud)
	hud.show_screen("STILL LIFE",
		"Something in this house is pretending to be furniture.\n" +
		"If a thing is where it shouldn't be, or gone from where it was...\n" +
		"It only moves when you aren't looking.\n\n" +
		"WASD move   Shift run   E use   Hold RMB raise camera\n" +
		"LMB photo (the flash drives them off)   Wheel zoom\n\n" +
		"Click to begin")

	if "--shots" in OS.get_cmdline_user_args():
		var dev := preload("res://scripts/dev_shots.gd").new()
		add_child(dev)


func flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---------------------------------------------------------------- nights

func start_night(n: int) -> void:
	night = n
	var cfg: Dictionary = NIGHTS[n]
	for m in mimics:
		m.queue_free()
	mimics.clear()
	spot_owner.clear()
	for s in stations:
		s.active = false
		s.player.stop()
	elapsed = 0.0
	film = cfg.film
	agitation = 1.0
	move_interval = cfg.interval
	charge_time = cfg.charge
	close_grace = cfg.grace
	chore_timer = 10.0
	player.reset(start_pos, start_yaw)
	player.enabled = true
	hud.red.color.a = 0.0
	hud.hide_screen()
	hud.say("Night %d" % (n + 1), 3.0)
	spawn_times = [0.0]
	state = PLAYING
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if state != PLAYING:
		hud.viewfinder.visible = false
		return
	elapsed += delta
	photo_cd -= delta
	while not spawn_times.is_empty() and elapsed >= spawn_times[0]:
		spawn_times.pop_front()
		_spawn()
	_update_chores(delta)
	_update_hud()
	if elapsed >= HOUR_SECS * 6.0:
		_night_done()


func _spawn() -> void:
	var options := []
	for i in spots.size():
		if spot_owner.has(i):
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


func _night_done() -> void:
	player.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for s in stations:
		s.player.stop()
	if night >= NIGHTS.size() - 1:
		state = WON
		hud.show_screen("6:00 AM", "You made it through all five nights.\nThe furniture is very still.\n\nClick to play again")
	else:
		state = NIGHT_DONE
		hud.show_screen("6:00 AM", "Night %d survived.\nTomorrow it will be faster, and bolder.\n\nClick to continue" % (night + 1))


func on_pounce(m: Mimic) -> void:
	if state != PLAYING:
		return
	state = CAUGHT
	caught_by = m.kind
	player.enabled = false
	player.shake = 1.0
	m.pounce_at(player.camera)
	play_at(snd["scream"], player.camera.global_position)
	for s in stations:
		s.player.stop()
	var tw := create_tween()
	tw.tween_interval(0.25)
	tw.tween_property(hud.red, "color:a", 0.85, 0.5)
	tw.tween_callback(func():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.show_screen("CAUGHT", "It was the %s.\n\nClick to try night %d again" % [caught_by.replace("_", " "), night + 1]))


func _unhandled_input(event: InputEvent) -> void:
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
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------------------------------------------------------------- seeing

func is_point_seen(p: Vector3, half_angle := SEE_HALF_ANGLE, max_range := SEE_RANGE) -> bool:
	var cam := player.camera
	var o := cam.global_position
	var to := p - o
	var d := to.length()
	if d > max_range or d < 0.001:
		return false
	if player.forward().dot(to / d) < cos(deg_to_rad(half_angle)):
		return false
	_ray.from = o
	_ray.to = p
	_ray.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


func is_mimic_seen(m: Mimic, half_angle := SEE_HALF_ANGLE, max_range := SEE_RANGE) -> bool:
	var base := m.global_position
	return is_point_seen(base + Vector3(0, 0.35, 0), half_angle, max_range) \
		or is_point_seen(base + Vector3(0, m.height() * 0.85, 0), half_angle, max_range)


func is_spot_seen(pos: Vector3) -> bool:
	return is_point_seen(pos + Vector3(0, 0.35, 0)) or is_point_seen(pos + Vector3(0, 1.0, 0))


# ---------------------------------------------------------------- camera

func _frame_half_angle() -> float:
	return player.camera.fov * 0.5 * 0.9


func take_photo() -> void:
	if state != PLAYING or photo_cd > 0.0:
		return
	if film <= 0:
		hud.say("Out of film.", 1.5)
		return
	film -= 1
	photo_cd = 1.0
	play_at(snd["shutter"], player.camera.global_position)
	var in_frame := []
	for m in mimics:
		if m.state != Mimic.State.POUNCING and is_mimic_seen(m, _frame_half_angle(), PHOTO_RANGE):
			in_frame.append(m)
	# the photo shows what is really there
	for m in in_frame:
		m.set_exposed(1.0)
	player.fire_flash()
	hud.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	hud.visible = true
	for m in in_frame:
		m.set_exposed(0.0)
	hud.show_photo(ImageTexture.create_from_image(img))
	hud.white.color.a = 0.7
	for m in in_frame:
		m.repel()
	if in_frame.is_empty():
		hud.say("Just furniture." if film > 0 else "Just furniture. That was your last shot.", 2.0)
	else:
		hud.say("Something shrieks and scrambles away in the dark.", 2.5)


# ---------------------------------------------------------------- chores

func _update_chores(delta: float) -> void:
	chore_timer -= delta
	if chore_timer <= 0.0:
		chore_timer = NIGHTS[night].chore_gap * randf_range(0.8, 1.2)
		var idle := stations.filter(func(s): return not s.active)
		if not idle.is_empty():
			var s: Dictionary = idle.pick_random()
			s.active = true
			s.left = CHORE_DEADLINE
			s.player.play()
	for s in stations:
		if not s.active:
			continue
		s.left -= delta
		if s.left <= 0.0:
			s.active = false
			s.player.stop()
			agitation += 0.35
			hud.say("The noise carries through the house. They're stirring.", 3.0)
			for m in mimics:
				if m.state == Mimic.State.HIDING and not is_mimic_seen(m):
					m.creep()


func _near_station():
	for s in stations:
		if s.active and player.camera.global_position.distance_to(s.pos) < 1.9:
			return s
	return null


func interact() -> void:
	var s = _near_station()
	if s == null:
		return
	s.active = false
	s.player.stop()
	hud.say(s.done, 3.0)


# ---------------------------------------------------------------- hud

func _update_hud() -> void:
	var hours := int(elapsed / HOUR_SECS)
	var mins := int(fmod(elapsed, HOUR_SECS) / HOUR_SECS * 60.0)
	var h := 12 if hours == 0 else hours
	hud.clock.text = "Night %d   %d:%02d AM" % [night + 1, h, mins]
	hud.film.text = "Film %d" % film
	var lines := []
	for s in stations:
		if s.active:
			lines.append("%s  %ds" % [s.label, ceili(s.left)])
	hud.chores.text = "\n".join(lines)
	var near = _near_station()
	hud.prompt.text = "[E] deal with it" if near != null else ""
	hud.viewfinder.visible = player.raised
	hud.crosshair.visible = not player.raised
	if player.raised:
		hud.zoom_text = "%dx" % (player.zoom_i + 1)
		var f := 0.0
		for m in mimics:
			if m.state == Mimic.State.HIDING and is_mimic_seen(m, _frame_half_angle(), PHOTO_RANGE):
				var d := flat_dist(m.global_position, player.global_position)
				f = maxf(f, 0.2 + 0.5 * (1.0 - d / PHOTO_RANGE))
		hud.flicker = lerpf(hud.flicker, f, 0.1)


## Where the creature expects you to go next: an active chore, else you.
func lure_point() -> Vector3:
	var best = null
	for st in stations:
		if st.active and (best == null or st.left < best.left):
			best = st
	return best.pos if best != null else player.global_position


func play_at(stream: AudioStream, pos: Vector3, db := 0.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = db
	p.unit_size = 5.0
	add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
