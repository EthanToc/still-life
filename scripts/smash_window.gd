class_name SmashWindow
extends Grabbable
## A window you can break: with the claw hammer in your hand (hold on, or
## E), or by throwing something hard at it. Breaking glass is the loudest
## thing you can do in the house: the creature hears it from anywhere. Once
## it's broken it's a way through: climb out (or in).

var win: Dictionary            # an entry of Farm info.windows
var glass_body: StaticBody3D   # the solid pane (world layer until broken)
var pane: Node3D               # the moonlit glass (looks.gd), hidden once broken
var broken := false
var has_tool := Callable()     # () -> bool: the claw hammer
var say := Callable()          # (text)
var climb := Callable()        # (to: Vector3)
var _shards: Node3D
var _centre := Vector3.ZERO
var _normal := Vector3.ZERO


static func make(parent: Node3D, w: Dictionary) -> SmashWindow:
	var sw := SmashWindow.new()
	sw.win = w
	sw.label = "the window"
	sw.verb = "Smash"
	parent.add_child(sw)
	var mid_a: float = (w.a + w.b) * 0.5
	var mid_y: float = (w.y0 + w.y1) * 0.5
	sw._centre = Vector3(mid_a, mid_y, w.c) if w.axis == "x" else Vector3(w.c, mid_y, mid_a)
	sw._normal = Vector3.BACK if w.axis == "x" else Vector3.RIGHT
	sw.global_position = sw._centre
	return sw


## Find the pane's collider and moonlit glass, once the house is built.
func hook_up() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var q := PhysicsPointQueryParameters3D.new()
	q.position = _centre
	q.collision_mask = 1
	# the pane: the thinnest solid there (a wall skin may overlap it)
	var best := 99.0
	for r in get_world_3d().direct_space_state.intersect_point(q, 8):
		if r.collider is StaticBody3D and not r.collider.has_meta("grab"):
			var cs = (r.collider as Node).get_child(0)
			if cs is CollisionShape3D and cs.shape is BoxShape3D:
				var sz: Vector3 = cs.shape.size
				var span := sz.x if win.axis == "x" else sz.z
				var mn := minf(sz.x, sz.z)
				if absf(span - (win.b - win.a)) < 0.05 and mn < best:
					best = mn
					glass_body = r.collider
	if OS.is_debug_build() and glass_body == null:
		push_warning("SmashWindow: no pane at %s" % _centre)
	if glass_body != null:
		tag(glass_body)
		glass_body.set_meta("hit", self)
	for n in get_tree().root.find_children("Moonlight", "Node3D", true, false):
		for m in n.get_children():
			if m is MeshInstance3D and (m as MeshInstance3D).mesh is QuadMesh and (m as Node3D).global_position.distance_to(_centre) < 0.05:
				pane = m


func save_state() -> Dictionary:
	return {"broken": true} if broken else {}


func load_state(d: Dictionary) -> void:
	if bool(d.get("broken", false)) and not broken:
		_break(false)


func prompt() -> String:
	if held:
		return ""
	return "Climb through the window" if broken else "Smash the window"


func grab(_at: Vector3, _cam: Camera3D) -> void:
	held = false   # nothing to hold: it's one action either way
	_act()


func quick(_cam: Camera3D) -> void:
	_act()


func _act() -> void:
	if broken:
		_climb()
	elif has_tool.is_valid() and has_tool.call():
		_break(true)
	elif say.is_valid():
		say.call("Old glass, but thick. You'd want something heavy in your hand, or something to throw.")


## Something thrown into it, hard enough.
func hit_by(_thing: Node, speed: float) -> void:
	if not broken and speed > 3.5:
		_break(true)


func _break(fresh: bool) -> void:
	broken = true
	if pane != null:
		pane.visible = false
	if glass_body != null:
		# you can still put your hand to the empty frame to climb through
		glass_body.collision_layer = 32   # hand ray only: thrown things fly through
	_shards = Node3D.new()
	add_child(_shards)
	var g := Props.mat("glass")
	var along := Vector3.RIGHT if win.axis == "x" else Vector3.BACK
	var wid: float = win.b - win.a
	var hgt: float = win.y1 - win.y0
	# jagged teeth left in the frame, and glass on the sill and the floor both sides
	for k in 7:
		var s := randf_range(-0.5, 0.5)
		var tooth := Props.box(_shards, Vector3(randf_range(0.05, 0.12), randf_range(0.08, 0.22), 0.006), Vector3.ZERO, g)
		var edge := -1.0 if k % 2 == 0 else 1.0
		tooth.global_position = _centre + along * s * wid + Vector3.UP * edge * (hgt * 0.5 - 0.1)
		tooth.global_rotation = Vector3(0, 0 if win.axis == "x" else PI * 0.5, randf_range(-0.6, 0.6))
	for side in [-1.0, 1.0]:
		for k in 9:
			var sh := Props.box(_shards, Vector3(randf_range(0.03, 0.09), 0.004, randf_range(0.03, 0.08)), Vector3.ZERO, g)
			sh.global_position = Vector3(_centre.x, win.floor + 0.005, _centre.z) + along * randf_range(-0.5, 0.5) * wid + _normal * side * randf_range(0.15, 0.9)
			sh.global_rotation.y = randf() * TAU
	if fresh:
		HandSfx.play(self, "shatter", _centre, 6.0, randf_range(0.9, 1.05), 10.0)
		make_noise(_centre, 22.0, "smash")


func _climb() -> void:
	if not climb.is_valid():
		return
	var cam := get_viewport().get_camera_3d()
	var side := signf((cam.global_position - _centre).dot(_normal)) if cam != null else 1.0
	var to := Vector3(_centre.x, win.floor + 0.05, _centre.z) - _normal * side * 0.9
	HandSfx.play(self, "clink", _centre, -12.0, 1.4, 3.0)
	make_noise(_centre, 3.0, "glass")
	climb.call(to)
