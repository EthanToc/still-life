class_name TitleScene
extends Node3D
## Behind the title: the Penner farm at dusk, seen from the driver's seat of
## your car where you've just pulled up in the yard. Dashboard, pillars and
## mirror frame the house; the view breathes a little, the porch lamp
## buzzes, and now and then a light in the house goes out and comes back.
## The same farm as chapter 1 (Farm.build), built again for the title, and
## freed when the game starts (screen.gd).

const EYE := Vector3(5.75, 1.22, 9.5)

var cam: Camera3D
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
	cam = Camera3D.new()
	cam.fov = 58.0
	cam.near = 0.03
	cam.far = 60.0
	add_child(cam)
	cam.position = EYE
	cam.look_at(info.get("porch", Vector3(0, 0, 1.2)) + Vector3(0.6, 1.6, 0))
	_car_inside()


## The inside of the car, round the camera: dash, wheel, pillars, roof edge
## and the mirror, all near-black against the dusk.
func _car_inside() -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.07, 0.06, 0.055)
	dark.roughness = 0.9
	var seat := Node3D.new()
	cam.add_child(seat)
	_box(seat, Vector3(2.4, 0.5, 0.9), Vector3(0, -0.5, -0.95), dark, -0.12)      # dash
	_box(seat, Vector3(2.6, 0.12, 1.0), Vector3(0, 0.62, -0.5), dark, 0.18)       # roof edge
	_box(seat, Vector3(0.1, 1.4, 0.1), Vector3(-0.74, 0.05, -0.95), dark, 0.0, 0.4)  # pillars
	_box(seat, Vector3(0.1, 1.4, 0.1), Vector3(0.84, 0.05, -0.95), dark, 0.0, -0.4)
	_box(seat, Vector3(0.22, 0.07, 0.02), Vector3(0.12, 0.43, -0.78), dark)        # mirror
	_box(seat, Vector3(0.02, 0.08, 0.02), Vector3(0.12, 0.5, -0.8), dark)
	var wheel := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.17
	tm.outer_radius = 0.2
	wheel.mesh = tm
	wheel.material_override = dark
	wheel.position = Vector3(-0.3, -0.36, -0.6)
	wheel.rotation = Vector3(1.15, 0, 0)
	seat.add_child(wheel)


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, tilt_x := 0.0, tilt_z := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = Vector3(tilt_x, 0, tilt_z)
	parent.add_child(mi)


func _process(delta: float) -> void:
	_t += delta
	# sitting still, breathing
	cam.position = EYE + Vector3(sin(_t * 0.31) * 0.012, sin(_t * 0.9) * 0.006, 0)
	cam.rotation.z = sin(_t * 0.23) * 0.004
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
