class_name Player
extends CharacterBody3D
## First-person walker with a flashlight and an instant camera.
## Hold right mouse to raise the camera (zooms in), left click to take a photo.

signal photo_requested
signal interact_requested

const SENS := 0.0022
const WALK := 2.3
const RUN := 3.6
const RAISED_SPEED := 1.3
const FOV := 72.0
const ZOOMS := [42.0, 30.0, 20.0]
const LAYER_PLAYER := 4

var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var flash: OmniLight3D
var step_player: AudioStreamPlayer

var enabled := false
var raised := false
var force_raise := false  # used by the screenshot script
var zoom_i := 0
var yaw := 0.0
var pitch := 0.0
var bob_t := 0.0
var shake := 0.0
var _last_step := 0


func _ready() -> void:
	collision_layer = LAYER_PLAYER
	collision_mask = 1 | 2
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)

	head = Node3D.new()
	head.position.y = 1.55
	add_child(head)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.05
	camera.far = 40.0
	head.add_child(camera)

	flashlight = SpotLight3D.new()
	flashlight.top_level = true
	flashlight.light_color = Color(1.0, 0.93, 0.8)
	flashlight.light_energy = 3.2
	flashlight.spot_range = 13.0
	flashlight.spot_angle = 27.0
	flashlight.spot_attenuation = 0.9
	flashlight.spot_angle_attenuation = 0.6
	flashlight.shadow_enabled = true
	add_child(flashlight)


	flash = OmniLight3D.new()
	flash.light_color = Color(1, 1, 1)
	flash.light_energy = 0.0
	flash.omni_range = 9.0
	flash.shadow_enabled = true
	camera.add_child(flash)
	flash.position = Vector3(0, 0.1, -0.2)

	step_player = AudioStreamPlayer.new()
	step_player.stream = Sfx.step()
	step_player.volume_db = -14.0
	add_child(step_player)


func reset(pos: Vector3, facing_yaw: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	yaw = facing_yaw
	pitch = 0.0
	raised = false
	rotation.y = yaw
	head.rotation.x = pitch
	camera.fov = FOV
	shake = 0.0
	_snap_flashlight()


func _snap_flashlight() -> void:
	flashlight.global_transform = _flashlight_target()


func _flashlight_target() -> Transform3D:
	return camera.global_transform.translated_local(Vector3(0.14, -0.16, 0.0))


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var sens := SENS * (camera.fov / FOV)
		yaw -= event.screen_relative.x * sens
		pitch = clampf(pitch - event.screen_relative.y * sens, -1.35, 1.35)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if raised:
					photo_requested.emit()
			MOUSE_BUTTON_WHEEL_UP:
				zoom_i = mini(zoom_i + 1, ZOOMS.size() - 1)
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom_i = maxi(zoom_i - 1, 0)
	elif event.is_action_pressed("interact"):
		interact_requested.emit()


func _physics_process(delta: float) -> void:
	raised = enabled and (force_raise or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))
	rotation.y = yaw
	head.rotation.x = pitch
	var input := Vector2.ZERO
	if enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var speed := WALK
	if raised:
		speed = RAISED_SPEED
	elif Input.is_action_pressed("sprint"):
		speed = RUN
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var target := dir * speed
	velocity.x = move_toward(velocity.x, target.x, 20.0 * delta)
	velocity.z = move_toward(velocity.z, target.z, 20.0 * delta)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	move_and_slide()

	var hspeed := Vector2(velocity.x, velocity.z).length()
	if hspeed > 0.3:
		bob_t += delta * hspeed * 2.6
		var step_i := int(bob_t / PI)
		if step_i != _last_step:
			_last_step = step_i
			step_player.pitch_scale = randf_range(0.8, 1.1)
			step_player.play()
	head.position.y = 1.55 + sin(bob_t * 2.0) * 0.025 * minf(hspeed, 1.0)


func _process(delta: float) -> void:
	var want_fov: float = ZOOMS[zoom_i] if raised else FOV
	camera.fov = lerpf(camera.fov, want_fov, minf(delta * 10.0, 1.0))
	flashlight.global_transform = flashlight.global_transform.interpolate_with(
		_flashlight_target(), minf(delta * 14.0, 1.0))
	flash.light_energy = maxf(flash.light_energy - delta * 40.0, 0.0)
	shake = maxf(shake - delta * 1.5, 0.0)
	camera.h_offset = randf_range(-1, 1) * shake * 0.08
	camera.v_offset = randf_range(-1, 1) * shake * 0.08


func fire_flash() -> void:
	flash.light_energy = 6.0


func forward() -> Vector3:
	return -camera.global_transform.basis.z
