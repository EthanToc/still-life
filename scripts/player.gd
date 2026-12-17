class_name Player
extends CharacterBody3D
## First-person walker with a flashlight.
## F toggles the light (no battery). Left click or Q overcharges it: a blinding
## burst that drives the creature off and burns the bulb out for FLASH_COOLDOWN
## seconds, so you're in the dark and exposed while it warms back up.

signal burst_requested
signal interact_requested
signal made_sound(pos: Vector3, reach: float, kind: String)

# set after the game warps the cursor, so the jump isn't read as a look
var skip_motion := false
## Set by the level: wading through a cornfield, say.
var speed_scale := 1.0
const WALK := 2.3
const RUN := 3.6
const CREEP := 1.1     # crouched (C or Ctrl): slow, low and nearly silent
const CRAWL := 1.4     # on your belly under the floor (faster than it can follow)
const SCRAMBLE := 1.8  # crawling with Shift: quicker, and loud on the boards above
const FOV := 72.0
const LAYER_PLAYER := 4
const FLASH_COOLDOWN := 12.0  # seconds the torch is dead after an overcharge flash
const AFTERIMAGE_SECS := 9.0   # how long the ghost of the flash stays on your sight
const COOLDOWN_GLOW := 4.0    # the last of those seconds: the bulb warms back up

var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var arms_drive := false    # FpArms sets the beam from the torch in the hand each frame
var torch_shake := Basis()
var fear_shake := Basis()   # the hand shaking from fear (scripts/immersion.gd), on top of torch_shake
var step_player: AudioStreamPlayer
var click_player: AudioStreamPlayer
## What's underfoot: "wood", "grass", "dirt" or "mud" (the level sets it).
## Each takes recorded steps from res://audio/player/step_<surface>_N.wav.
var surface := "wood"
var _steps := {}
var _fizz: AudioStreamPlayer

var enabled := false
var bot_on := false        # dev: the test menu's bot drives the body
var bot_input := Vector2.ZERO
var bot_run := false
var fly := false          # dev: noclip flight (creature test menu)
var light_on := true
var cooldown := 0.0       # seconds left before the torch works again after a flash
var yaw := 0.0
var pitch := 0.0
var bob_t := 0.0
var shake := 0.0
var blind := 0.0
var _last_step := 0
var _flicker_t := 0.0
var _base_col := Color(0, 0, 0, 0)
var _dip := false
var _flare := 0.0
var _white: ColorRect
var _after_rect: TextureRect
var _after_mat: ShaderMaterial
var _after_t := 0.0
var hidden := ""          # id of the hiding place you're in, or ""
var walk_in := false      # hidden by shutting yourself in (a wardrobe): you still move
var _hide_yaw := 0.0
## A view nudge (nudge_to): your eyes eased toward something that just
## happened, about a second, then the mouse is yours again. Any real mouse
## movement cancels it at once.
var _nudge_t := -1.0
var _nudge_len := 1.0
var _nudge_from := Vector2.ZERO
var _nudge_to := Vector2.ZERO
var _eye_h := 1.55
var crouched := false
var crouch_on := false    # C / Ctrl toggles crouch (holding it works too)
## Hiding: hold C / Ctrl to hold your breath and shrink to the back of the
## spot. About 6 s of air; run out and you gasp, which is loud.
var holding := false
var breath := 1.0
const BREATH_HOLD := 6.0
const BREATH_BACK := 4.0
var _crouch := 0.0
var _bend := 0.0   # bent over at the waist to look at something low (0..1)
## Your hands (Hands): doors, drawers, pockets, things to carry. While they
## hold something, the mouse moves the hand instead of your eyes.
var hands = null
var crawling := false
var crawl_hold := false   # under the floor: you only crawl while C is held (set by the chapter)
var _pop := 0.0           # the head's step up or down, eased out so a change of posture isn't a jump
var _shape: CollisionShape3D
var _scrape: AudioStreamPlayer


func _ready() -> void:
	collision_layer = LAYER_PLAYER
	collision_mask = 1 | 2 | 64   # 64: the open fronts of floor cupboards
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	_shape = cs

	head = Node3D.new()
	head.position.y = 1.55
	add_child(head)
	camera = Camera3D.new()
	camera.fov = GameSettings.fov
	camera.near = 0.05
	camera.far = 140.0
	head.add_child(camera)

	flashlight = SpotLight3D.new()
	flashlight.top_level = true
	flashlight.light_color = Color(1.0, 0.93, 0.8)
	flashlight.light_energy = 3.2
	flashlight.spot_range = 32.0
	flashlight.spot_angle = 27.0
	flashlight.spot_attenuation = 0.9
	flashlight.spot_angle_attenuation = 0.6
	flashlight.shadow_enabled = true
	add_child(flashlight)

	step_player = AudioStreamPlayer.new()
	step_player.stream = Sfx.step()
	step_player.volume_db = -14.0 + Mix.FOOTSTEP
	add_child(step_player)
	for s in ["wood", "grass", "dirt", "mud"]:
		_steps[s] = Sfx.recorded("step_" + s, step_player.stream, "player")
	_scrape = AudioStreamPlayer.new()
	_scrape.stream = Sfx.recorded("crawl", Sfx.scrape(), "player")
	_scrape.volume_db = -10.0
	add_child(_scrape)
	var fx := CanvasLayer.new()
	fx.layer = 90
	add_child(fx)
	_after_rect = TextureRect.new()
	_after_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_after_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_after_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_after_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_after_mat = ShaderMaterial.new()
	_after_mat.shader = preload("res://shaders/afterimage.gdshader")
	_after_rect.material = _after_mat
	fx.add_child(_after_rect)
	_white = ColorRect.new()
	_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	_white.color = Color(1, 1, 1, 0)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(_white)
	click_player = AudioStreamPlayer.new()
	click_player.stream = Sfx.recorded("click", Sfx.click(), "player")
	click_player.volume_db = -8.0
	add_child(click_player)
	# the bulb fizzing as it browns out (recorded only: no synth for it)
	_fizz = AudioStreamPlayer.new()
	_fizz.stream = Sfx.recorded("fizz", null, "player")
	_fizz.volume_db = -10.0
	add_child(_fizz)


func reset(pos: Vector3, facing_yaw: float) -> void:
	set_crawl(false)
	global_position = pos
	velocity = Vector3.ZERO
	yaw = facing_yaw
	pitch = 0.0
	rotation.y = yaw
	head.rotation.x = pitch
	shake = 0.0
	blind = 0.0
	if hidden != "":
		unhide(pos)
	crouch_on = false
	_flare = 0.0
	cooldown = 0.0
	_after_t = 0.0
	light_on = true
	_snap_flashlight()


## True when the beam is actually lighting things.
func beam_on() -> bool:
	return light_on and cooldown <= 0.0 and not _dip


func _snap_flashlight() -> void:
	flashlight.global_transform = _flashlight_target()


func _flashlight_target() -> Transform3D:
	return camera.global_transform.translated_local(Vector3(0.14, -0.16, 0.0))


func _unhandled_input(event: InputEvent) -> void:
	# CAPTURED normally; CONFINED_HIDDEN is the fallback when a host (the
	# editor's embedded Game view) won't capture the mouse
	if not enabled or Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		return
	if event is InputEventMouseMotion:
		if skip_motion:
			skip_motion = false
			return
		var rel: Vector2 = event.screen_relative
		if rel == Vector2.ZERO:
			rel = event.relative * 4.0
		_look(rel)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			if hands != null:
				hands.click_up()
		else:
			_press()
	elif event.is_action_pressed("grab"):
		_press()      # right trigger on a pad: the left mouse button
	elif event.is_action_released("grab"):
		if hands != null:
			hands.click_up()
	elif event.is_action_pressed("throw") and hands != null and hands.throw():
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and hands != null and hands.throw():
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("burst"):
		burst_requested.emit()
	elif event.is_action_pressed("crouch") and not event.is_echo():
		if hidden == "" or walk_in:
			crouch_on = not crouch_on
	elif event.is_action_pressed("sprint") and GameSettings.sprint_toggle and not event.is_echo():
		sprint_on = not sprint_on
	elif event.is_action_released("flashlight") and GameSettings.torch_hold:
		light_on = false
		click_player.play()
	elif event.is_action_pressed("flashlight"):
		if GameSettings.torch_hold:
			if event.is_echo():
				return
			light_on = true
		else:
			light_on = not light_on
		click_player.play()
		made_sound.emit(global_position, 2.2, "click")
	elif event.is_action_pressed("interact"):
		if hands == null or not hands.quick():
			interact_requested.emit()


## Turn the view by `rel` mouse pixels (a mouse move, or the right stick's push this frame).
func _look(rel: Vector2) -> void:
	if hands != null and hands.steals_look():
		hands.drag_mouse(rel)
		return
	if _nudge_t >= 0.0 and rel.length() > 2.0:
		_nudge_t = -1.0   # you looked yourself: it's yours
	var sens := GameSettings.look_speed()
	yaw -= rel.x * sens
	pitch = clampf(pitch - rel.y * sens * (-1.0 if GameSettings.invert_y else 1.0), -1.35, 1.35)
	if hidden != "" and not walk_in:
		# you can only look out the way the gap faces
		yaw = _hide_yaw + clampf(angle_difference(_hide_yaw, yaw), -0.9, 0.9)
		pitch = clampf(pitch, -0.5, 0.4)


## The left mouse button / right trigger: grab, or use what you're looking at.
func _press() -> void:
	if hands == null or not hands.press():
		# a click works like E on anything you can use (Ethan); the
		# night demo keeps its click-to-burst
		if click_bursts:
			burst_requested.emit()
		else:
			interact_requested.emit()
	# a paper this opened mustn't take the same click and close again
	get_viewport().set_input_as_handled()


var sprint_on := false   # run toggled on (GameSettings.sprint_toggle)


func _sprinting() -> bool:
	return sprint_on if GameSettings.sprint_toggle else Input.is_action_pressed("sprint")


var click_bursts := false   # night demo: left click overcharges the torch


## Ease the view toward `point` over `secs` (Ethan: nudge the player toward
## what just happened: a key dropping, a sound outside). Small turns are
## quicker; nothing happens while you're hiding, in a menu or holding a
## door, or with the setting off. Returns true if it nudged.
func nudge_to(point: Vector3, secs := 0.9) -> bool:
	if not GameSettings.nudge or not enabled or hidden != "" or (hands != null and hands.steals_look()):
		return false
	var to := point - camera.global_position
	if to.length() < 0.2:
		return false
	var want := Vector2(atan2(-to.x, -to.z), clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.2, 1.2))
	var turn := absf(angle_difference(yaw, want.x)) + absf(want.y - pitch)
	if turn < 0.12:
		return false   # you're already looking at it
	_nudge_from = Vector2(yaw, pitch)
	_nudge_to = want
	_nudge_len = secs * clampf(turn / 1.6, 0.45, 1.0)
	_nudge_t = 0.0
	return true


func _tick_nudge(delta: float) -> void:
	if _nudge_t < 0.0:
		return
	_nudge_t += delta
	var u := smoothstep(0.0, 1.0, minf(_nudge_t / _nudge_len, 1.0))
	yaw = _nudge_from.x + angle_difference(_nudge_from.x, _nudge_to.x) * u
	pitch = lerpf(_nudge_from.y, _nudge_to.y, u)
	if _nudge_t >= _nudge_len:
		_nudge_t = -1.0


func _physics_process(delta: float) -> void:
	_tick_nudge(delta)
	if enabled and not bot_on and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE and InputMap.has_action("look_left"):
		# the right stick looks (squared, so small pushes aim finely)
		var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.2)
		if stick != Vector2.ZERO:
			_look(stick * stick.length() * GameSettings.STICK_PX * GameSettings.pad_sens * delta)
	rotation.y = yaw
	head.rotation.x = pitch
	if walk_in:
		_breathe(delta)
	elif hidden != "":
		velocity = Vector3.ZERO
		_breathe(delta)
		# shrunk back into the far corner while you hold it
		head.position = head.position.lerp(Vector3(0, _eye_h - (0.12 if holding else 0.0), 0.18 if holding else 0.0), minf(delta * 6.0, 1.0))
		return
	var input := Vector2.ZERO
	if bot_on:
		input = bot_input
	elif enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# hold Alt: A / D lean round a corner instead of stepping
	var lean_want := 0.0
	if enabled and not crawling and Input.is_action_pressed("lean"):
		lean_want = input.x
		input.x = 0.0
	if crawling and crawl_hold and enabled and not bot_on:
		# lying under the boards: hold C and you pull yourself forward on your
		# own (steer with the mouse, S drags you back); let go and you lie still
		if Input.is_action_pressed("crouch"):
			if input.y <= 0.0:
				input.y = -1.0
		else:
			input = Vector2.ZERO
	if input == Vector2.ZERO:
		sprint_on = false
	crouched = (enabled or bot_on) and (crouch_on or (not bot_on and Input.is_action_pressed("crouch")))
	var speed := CREEP if crouched else (RUN if (bot_run if bot_on else _sprinting()) else WALK)
	if crawling:
		crouched = false
		crouch_on = false
		speed = SCRAMBLE if _sprinting() else CRAWL
	speed *= speed_scale
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var target := dir * speed
	if fly:
		var fd := head.global_transform.basis * Vector3(input.x, 0, input.y)
		velocity = fd.normalized() * speed * 2.5 if input != Vector2.ZERO else Vector3.ZERO
		move_and_slide()
		return
	velocity.x = move_toward(velocity.x, target.x, 20.0 * delta)
	velocity.z = move_toward(velocity.z, target.z, 20.0 * delta)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	_lean_on_doors(target)

	var hspeed := Vector2(velocity.x, velocity.z).length()
	if hspeed > 0.3:
		bob_t += delta * hspeed * 2.6
		var step_i := int(bob_t / PI)
		if step_i != _last_step:
			_last_step = step_i
			if crawling:
				# elbows and knees dragging through dirt and old nails
				_scrape.pitch_scale = randf_range(0.8, 1.2)
				_scrape.volume_db = -4.0 if hspeed > CRAWL + 0.2 else -10.0
				_scrape.play()
			else:
				step_player.stream = _steps.get(surface, step_player.stream)
				step_player.pitch_scale = randf_range(0.8, 1.1)
				step_player.volume_db = (-14.0 if crouched else 0.0) + Mix.FOOTSTEP
				step_player.play()
	_crouch = move_toward(_crouch, 1.0 if crouched else 0.0, delta * 4.0)
	if crawling:
		# head low, rolling side to side with each pull forward
		_pop = move_toward(_pop, 0.0, delta * 3.0)
		head.position.y = 0.45 + _pop + sin(bob_t) * 0.02 * GameSettings.bob * minf(hspeed, 1.0)
		head.rotation.z = sin(bob_t) * 0.04 * GameSettings.bob * minf(hspeed, 1.0)
		head.position.z = 0.0
	else:
		# looking well down you bend at the waist: head lower and forward, so
		# a low drawer is in arm's reach (Hands.in_reach) without crouching
		_bend = move_toward(_bend, smoothstep(0.45, 1.1, -pitch) * (1.0 - 0.6 * _crouch), delta * 2.5)
		_pop = move_toward(_pop, 0.0, delta * 3.0)
		head.position.y = lerpf(1.55, 0.95, _crouch) - 0.42 * _bend + _pop + sin(bob_t * 2.0) * 0.025 * GameSettings.bob * minf(hspeed, 1.0)
		head.position.z = -0.22 * _bend
	_do_lean(lean_want, delta)


## Leaning: the head slides sideways (up to LEAN_DIST, less if a wall is in
## the way) and tilts. Ease it back when you let go.
const LEAN_DIST := 0.38
var lean := 0.0


func _do_lean(want: float, delta: float) -> void:
	lean = move_toward(lean, want, delta * 3.5)
	var reach := LEAN_DIST
	if absf(lean) > 0.01:
		var from := global_position + Vector3(0, head.position.y, 0)
		var side := global_basis.x * signf(lean)
		var q := PhysicsRayQueryParameters3D.create(from, from + side * (LEAN_DIST + 0.18), 1)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			reach = clampf(from.distance_to(hit.position) - 0.18, 0.0, LEAN_DIST)
	head.position.x = lean * reach
	if not crawling:
		head.rotation.z = -lean * 0.14


## Down on your belly (in the crawlspace) or back up. The body shrinks to
## 0.6 m so it fits under the joists.
func set_crawl(on: bool) -> void:
	if on == crawling or _shape == null:
		return
	crawling = on
	_pop = head.position.y - (0.45 if on else 1.55)
	var cap := _shape.shape as CapsuleShape3D
	cap.height = 0.6 if on else 1.7
	_shape.position.y = 0.3 if on else 0.85
	head.position.y = (0.45 if on else 1.55) + _pop


## Hidden: hold C to hold your breath (in a wardrobe C also crouches you
## down among the coats).
func _breathe(delta: float) -> void:
	var want := enabled and Input.is_action_pressed("crouch") and breath > 0.0
	if want:
		breath = maxf(breath - delta / BREATH_HOLD, 0.0)
		if breath <= 0.0:
			want = false
			made_sound.emit(global_position, 6.0, "gasp")
			breath = -0.35  # a beat before you can hold it again
	else:
		breath = minf(breath + delta / BREATH_BACK, 1.0)
	holding = want and breath > 0.0


## Shut yourself in somewhere (or step back out): you keep your feet.
func set_walk_in(id: String) -> void:
	hidden = id
	walk_in = id != ""
	if not walk_in:
		holding = false


## Squeeze into a hiding place: you stop moving, your light goes off, and you
## can only look out through the gap.
func hide_in(id: String, eye: Vector3, facing_yaw: float) -> void:
	hidden = id
	collision_layer = 0
	collision_mask = 0
	global_position = Vector3(eye.x, 0.0, eye.z)
	_eye_h = eye.y
	yaw = facing_yaw
	_hide_yaw = facing_yaw
	pitch = 0.0
	velocity = Vector3.ZERO
	if light_on:
		light_on = false
		click_player.play()
	head.position.y = _eye_h


func unhide(at: Vector3) -> void:
	if walk_in:
		set_walk_in("")
		return
	hidden = ""
	holding = false
	head.position = Vector3(0, 1.55, 0)
	collision_layer = LAYER_PLAYER
	collision_mask = 1 | 2 | 64   # 64: the open fronts of floor cupboards
	global_position = Vector3(at.x, 0.05, at.z)
	_eye_h = 1.55
	head.position.y = 1.55


## How loud you are right now (0 still, 1 walking, 2 running).
func noise() -> float:
	if hidden != "":
		return 0.0
	var hs := Vector2(velocity.x, velocity.z).length()
	if hs < 0.3:
		return 0.0
	if crawling:
		return 1.5 if hs > CRAWL + 0.2 else 0.6
	if crouched:
		return 0.5
	return 2.0 if hs > WALK + 0.4 else 1.0


func _process(delta: float) -> void:
	if _base_col == Color(0, 0, 0, 0):
		_base_col = flashlight.light_color
	var _was_dip := _dip
	_dip = false
	var e := 3.2
	if cooldown > 0.0:
		# the bulb is burnt out by the flash; the last few seconds it glows
		# back, warm and stuttering, before it settles
		var was := cooldown
		cooldown = maxf(cooldown - delta, 0.0)
		var t := clampf(1.0 - cooldown / COOLDOWN_GLOW, 0.0, 1.0)   # 0 dead .. 1 recovered
		flashlight.light_color = _base_col.lerp(Color(1.0, 0.55, 0.2), (1.0 - t) * 0.85)
		if not light_on or cooldown > COOLDOWN_GLOW:
			e = 0.0
		else:
			_flicker_t -= delta
			if _flicker_t <= 0.0:
				_flicker_t = randf_range(0.05, 0.3)
				flashlight.set_meta("dip", randf() < 0.55 * (1.0 - t))
			e = 3.2 * t * t
			if flashlight.get_meta("dip", false) and not GameSettings.reduce_flicker:
				e *= 0.15
				if not _was_dip and _fizz.stream != null and not _fizz.playing:
					_fizz.play()
				_dip = true
		if was > 0.0 and cooldown <= 0.0:
			flashlight.set_meta("dip", false)
	else:
		flashlight.light_color = _base_col
	if not light_on:
		e = 0.0
	_tick_afterimage(delta)
	_flare = maxf(_flare - delta * 2.5, 0.0)
	flashlight.light_energy = e + _flare * 14.0
	flashlight.spot_angle = 27.0 + _flare * 20.0
	if arms_drive and hidden == "":
		arms_drive = false   # the hand has set it this frame
	else:
		flashlight.global_transform = flashlight.global_transform.interpolate_with(
			_flashlight_target(), minf(delta * 14.0, 1.0))
	shake = maxf(shake - delta * 1.5, 0.0)
	blind = maxf(blind - delta * 0.55, 0.0)
	camera.h_offset = randf_range(-1, 1) * shake * 0.08 * GameSettings.shake_amt
	camera.v_offset = randf_range(-1, 1) * shake * 0.08 * GameSettings.shake_amt


## Overcharge: a huge brief flare that also blinds you for a moment.
func fire_burst() -> void:
	cooldown = FLASH_COOLDOWN
	_flare = 1.0
	blind = 1.0
	shake = 0.5
	_burn_afterimage()


## The flash blinds you (white), then burns a ghost of what it lit onto your
## sight: the frame the torch had just drawn, shown as dark blots with a rim,
## fading over AFTERIMAGE_SECS.
func _burn_afterimage() -> void:
	if _after_rect == null:
		return
	# the last frame drawn is still the torch as it was a moment before the
	# flash: the lit circle and whatever stood in it
	var img := get_viewport().get_texture().get_image()
	_after_rect.texture = ImageTexture.create_from_image(img)
	_after_t = AFTERIMAGE_SECS


func _tick_afterimage(delta: float) -> void:
	_white.color.a = blind * 0.95
	if _after_t <= 0.0:
		_after_mat.set_shader_parameter("strength", 0.0)
		return
	_after_t = maxf(_after_t - delta, 0.0)
	var k := _after_t / AFTERIMAGE_SECS
	# nothing shows while you're still white-blind; it surfaces as that clears
	var seen := clampf(1.0 - blind * 1.3, 0.0, 1.0)
	_after_mat.set_shader_parameter("strength", seen * k * k * (0.85 + 0.15 * sin(_after_t * 5.0)))
	_after_mat.set_shader_parameter("wobble", _after_t)


func forward() -> Vector3:
	return -camera.global_transform.basis.z


## You have weight: walk into an unlocked door and it swings away from you,
## as fast as you're walking (creep and it eases open, run and it bangs).
## A door in your hand stays under your hand.
func _lean_on_doors(want: Vector3) -> void:
	if want.length() < 0.1:
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var o = c.get_collider()
		if o is Object and o.has_meta("grab"):
			var g = o.get_meta("grab")
			if g is PhysDoor:
				g.body_push(want, c.get_position())
