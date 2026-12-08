class_name Car
extends RefCounted
## Your car: a boxy 70s sedan built from primitives, outside and in, until
## the modelled one (props thread, Blender) replaces it. Everything the
## opening drive needs hangs off the returned dictionary, so a modelled car
## only has to provide the same nodes:
##   node        the car (front is local +z, wheels on the ground at y 0)
##   eye         the driver's eye (a Marker3D; left-hand drive, local +x)
##   door        the driver's door, hinged at its front edge
##   wheel       the steering wheel (turns about its local z)
##   wheels      the four road wheels (roll about local x)
##   lamps       headlights + dash lamp (off until switched on)
##   shell       the parts that block the view from the driver's seat
##               (windscreen glass): hidden while you're inside

const LEN := 4.6
const WID := 1.8


static func build(parent: Node3D) -> Dictionary:
	var m := func(n: String): return Props.mat(n)
	var car := Node3D.new()
	car.name = "Car"
	parent.add_child(car)
	var body: Material = m.call("car")
	var dark: Material = m.call("black")
	var chrome: Material = m.call("steel")
	var seat: Material = m.call("fabric_red")
	# the hull: sill to waist, a long hood and a trunk deck
	Props.box(car, Vector3(WID, 0.5, LEN), Vector3(0, 0.55, 0), body)
	Props.box(car, Vector3(WID - 0.04, 0.1, 1.45), Vector3(0, 0.84, 1.5), body, Vector3(0.04, 0, 0))
	Props.box(car, Vector3(WID - 0.04, 0.1, 1.05), Vector3(0, 0.84, -1.75), body)
	# bumpers, grille, lights
	for z in [LEN * 0.5 + 0.04, -LEN * 0.5 - 0.04]:
		Props.box(car, Vector3(WID + 0.06, 0.12, 0.1), Vector3(0, 0.42, z), chrome)
	Props.box(car, Vector3(1.0, 0.22, 0.03), Vector3(0, 0.64, LEN * 0.5 + 0.005), dark)
	var white: Material = m.call("white")
	var red: Material = m.call("fabric_red")
	for x in [-0.66, 0.66]:
		Props.box(car, Vector3(0.28, 0.16, 0.03), Vector3(x, 0.66, LEN * 0.5 + 0.01), white)
		Props.box(car, Vector3(0.3, 0.12, 0.03), Vector3(x, 0.66, -LEN * 0.5 - 0.01), red)
	# the cabin: roof, pillars, the windscreen frame
	Props.box(car, Vector3(1.5, 0.06, 1.5), Vector3(0, 1.5, -0.5), body)
	for s in [-1.0, 1.0]:
		var x: float = s * 0.73
		Props.blade(car, Vector3(x, 0.9, 0.72), Vector3(-s * 0.03, 0.54, -0.55).normalized(), 0.78, 0.07, body)   # A
		Props.box(car, Vector3(0.06, 0.62, 0.1), Vector3(x, 1.2, -0.45), body)                                     # B
		Props.blade(car, Vector3(x, 0.9, -1.4), Vector3(-s * 0.02, 0.54, 0.4).normalized(), 0.68, 0.12, body)       # C
	var shell: Array = []
	var glass := Props.box(car, Vector3(1.42, 0.02, 0.74), Vector3(0, 1.17, 0.44), m.call("glass"), Vector3(-0.83, 0, 0))
	shell.append(glass)
	# inside: dashboard with its hood over the dials, a bench seat, mirror
	Props.box(car, Vector3(1.56, 0.2, 0.38), Vector3(0, 0.85, 0.68), dark)
	Props.box(car, Vector3(0.62, 0.07, 0.2), Vector3(0.38, 0.98, 0.6), dark)              # the cowl over the dials
	for k in 2:
		var dial := Props.cyl(car, 0.06, 0.06, 0.01, Vector3(0.3 + k * 0.17, 0.92, 0.5), white, 12)
		dial.rotation.x = PI * 0.5 + 0.25
	Props.box(car, Vector3(1.5, 0.12, 0.55), Vector3(0, 0.55, -0.15), seat)              # bench
	Props.box(car, Vector3(1.5, 0.55, 0.12), Vector3(0, 0.88, -0.45), seat, Vector3(-0.15, 0, 0))
	Props.box(car, Vector3(0.2, 0.05, 0.03), Vector3(0, 1.36, 0.45), chrome)             # mirror
	# the steering wheel: a ring of short spokes on a column
	var wheel := Node3D.new()
	car.add_child(wheel)
	wheel.position = Vector3(0.38, 0.96, 0.36)
	wheel.rotation.x = -0.45
	for i in 18:
		var a := TAU * i / 18.0
		Props.box(wheel, Vector3(0.07, 0.022, 0.022), Vector3(cos(a) * 0.19, sin(a) * 0.19, 0), dark, Vector3(0, 0, a + PI * 0.5))
	for a in [PI * 0.5, PI * 1.25, PI * 1.75]:
		Props.box(wheel, Vector3(0.17, 0.02, 0.015), Vector3(cos(a) * 0.09, sin(a) * 0.09, 0), chrome, Vector3(0, 0, a))
	Props.cyl(car, 0.025, 0.025, 0.35, Vector3(0.38, 0.86, 0.5), dark, 6).rotation.x = PI * 0.5 - 0.45
	# the driver's door: its own panel, hinged at the front edge
	var door := Node3D.new()
	car.add_child(door)
	door.position = Vector3(WID * 0.5, 0.3, 0.55)
	Props.box(door, Vector3(0.05, 0.6, 1.0), Vector3(0.0, 0.3, -0.5), body)
	Props.box(door, Vector3(0.04, 0.05, 1.0), Vector3(0.0, 0.62, -0.5), chrome)
	# road wheels
	var wheels: Array = []
	for wx in [-0.82, 0.82]:
		for wz in [-1.4, 1.4]:
			var w := Node3D.new()
			car.add_child(w)
			w.position = Vector3(wx, 0.33, wz)
			Props.cyl(w, 0.33, 0.33, 0.22, Vector3.ZERO, dark, 12).rotation.z = PI * 0.5
			Props.cyl(w, 0.17, 0.17, 0.23, Vector3.ZERO, chrome, 8).rotation.z = PI * 0.5
			wheels.append(w)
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
	eye.position = Vector3(0.38, 1.3, -0.2)
	Props.collider(car, Vector3(WID + 0.1, 1.5, LEN + 0.1), Vector3(0, 0.75, 0))
	return {"node": car, "eye": eye, "door": door, "wheel": wheel, "wheels": wheels, "lamps": lamps, "shell": shell}
