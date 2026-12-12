class_name TitleScene
extends Node3D
## Behind the title: the Penner farm at dusk, seen from the driver's seat of
## your car (the modelled one, Car.build) where you've just pulled up in the
## yard. The window frame, wheel and dash frame the house; the view breathes a little, the porch lamp
## buzzes, and now and then a light in the house goes out and comes back.
## The same farm as chapter 1 (Farm.build), built again for the title, and
## freed when the game starts (screen.gd).

var cam: Camera3D
var _eye: Vector3
var _target: Vector3
var _t := 0.0
var _flick := 6.0
var _lamps: Array = []


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.09, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.33, 0.44)
	env.ambient_light_energy = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = env.background_color
	env.fog_density = 0.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var world := Node3D.new()
	add_child(world)
	var info: Dictionary = Farm.build(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.68, 0.48)
	sun.light_energy = 0.24
	sun.shadow_enabled = false
	sun.rotation = Vector3(-0.2, -2.3, 0)
	add_child(sun)
	RenderingServer.global_shader_parameter_set("dark_adapt", 0.0)
	RenderingServer.global_shader_parameter_set("flash_pos", Vector3(0, -1000, 0))
	for n in world.find_children("*", "OmniLight3D", true, false):
		_lamps.append(n)
	# the driver's seat of the modelled car (Car.build), glass hidden like
	# in the opening drive, the dash lamp on; looking half out of the side
	# window at the house, the wheel and dash low on the right
	var car: Dictionary = info.car
	for g in car.shell:
		g.visible = false
	if not car.lamps.is_empty():
		car.lamps[car.lamps.size() - 1].visible = true
	_eye = car.eye.global_position
	var basis: Basis = car.node.global_transform.basis
	var ahead := basis.z.normalized()
	var side := basis.x.normalized()
	# the porch, through the driver's window, the windscreen pillar at the edge
	var porch: Vector3 = info.get("porch", Vector3(0, 0, 1.2))
	_target = porch + Vector3(0, 1.5, 0) + ahead * 1.5
	cam = Camera3D.new()
	cam.fov = 66.0
	cam.near = 0.03
	cam.far = 60.0
	add_child(cam)
	cam.position = _eye
	cam.look_at(_target)


func _process(delta: float) -> void:
	_t += delta
	# sitting still, breathing
	cam.position = _eye + Vector3(sin(_t * 0.31) * 0.008, sin(_t * 0.9) * 0.004, 0)
	cam.look_at(_target + Vector3(sin(_t * 0.17) * 0.12, sin(_t * 0.23) * 0.05, 0))
	# a light in the house goes out, and comes back
	_flick -= delta
	if _flick <= 0.0 and not _lamps.is_empty():
		_flick = randf_range(7.0, 14.0)
		var l: Light3D = _lamps.pick_random()
		if is_instance_valid(l) and l.visible:
			var e := l.light_energy
			var tw := create_tween()
			tw.tween_property(l, "light_energy", 0.0, 0.05)
			tw.tween_interval(randf_range(0.4, 1.6))
			tw.tween_property(l, "light_energy", e, 0.08)
