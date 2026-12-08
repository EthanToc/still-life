class_name Car
extends RefCounted
## Your car: an old four-door sedan, modelled outside and in
## (art/props/car.glb, built by tools/blender/build_car.py). Everything the
## opening drive needs hangs off the returned dictionary:
##   node        the car (front is local +z, wheels on the ground at y 0)
##   eye         the driver's eye (a Marker3D; left-hand drive, local +x)
##   door        the driver's door, hinged at its front edge
##   wheel       the steering wheel (turns about its local z)
##   wheels      the four road wheels (roll about local x)
##   lamps       headlights + dash lamp (off until switched on)
##   shell       the parts that block the view from the driver's seat
##               (the glass): hidden while you're inside

const LEN := 4.6
const WID := 1.8
## the column's rake: the wheel leans back towards the driver
const WHEEL_TILT := -0.45

static var _scene: PackedScene


static func build(parent: Node3D) -> Dictionary:
	var car := Node3D.new()
	car.name = "Car"
	parent.add_child(car)
	if _scene == null:
		_scene = load("res://art/props/car.glb")
	var model: Node3D = _scene.instantiate()
	car.add_child(model)
	# every surface takes the game's own material of its name (Props.MATS)
	var shell: Array = []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var mname: String = mesh.surface_get_material(i).resource_name.get_slice(".", 0)
			(mi as MeshInstance3D).set_surface_override_material(i, Props.mat(mname))
		if mi.name.begins_with("glass"):
			shell.append(mi)
	var wheel: Node3D = model.find_child("steering", true, false)
	wheel.rotation.x = WHEEL_TILT
	var wheels: Array = []
	for n in ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]:
		wheels.append(model.find_child(n, true, false))
	var lamps: Array = []
	for x in [-0.66, 0.66]:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.9, 0.7)
		l.light_energy = 4.0
		l.spot_range = 30.0
		l.spot_angle = 26.0
		l.spot_attenuation = 0.7
		l.visible = false
		car.add_child(l)
		l.position = Vector3(x, 0.66, LEN * 0.5 + 0.1)
		l.rotation = Vector3(-0.07, PI, 0)
		lamps.append(l)
	# the dash lamps: a faint amber wash so the wheel and dials read
	var dash := OmniLight3D.new()
	dash.light_color = Color(1.0, 0.7, 0.4)
	dash.light_energy = 0.22
	dash.omni_range = 0.9
	car.add_child(dash)
	dash.position = Vector3(0.38, 0.95, 0.4)
	lamps.append(dash)
	var eye := Marker3D.new()
	car.add_child(eye)
	eye.position = Vector3(0.38, 1.18, -0.08)
	Props.collider(car, Vector3(WID + 0.1, 1.5, LEN + 0.1), Vector3(0, 0.75, 0))
	return {"node": car, "eye": eye, "door": model.find_child("door", true, false), "wheel": wheel,
		"wheels": wheels, "lamps": lamps, "shell": shell}
