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
var _bars: Array = []          # the glazing bars across the middle (they go too)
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
		glass_body.set_meta("notice", self)
	_dress(best if best < 1.0 else 0.01)
	for n in get_tree().root.find_children("Moonlight", "Node3D", true, false):
		for m in n.get_children():
			if m is MeshInstance3D and (m as Node3D).global_position.distance_to(_centre) < 0.05:
				if (m as MeshInstance3D).mesh is QuadMesh:
					pane = m
				else:
					_bars.append(m)


## The tell: these panes are already cracked (a spider of cracks off one
## corner, a strip of old tape across it) and the putty has fallen out, so
## they read as the weak ones before you've tried them.
var _cracks: Node3D


func _dress(thick: float) -> void:
	_cracks = Node3D.new()
	add_child(_cracks)
	var along := Vector3.RIGHT if win.axis == "x" else Vector3.BACK
	var wid: float = win.b - win.a
	var hgt: float = win.y1 - win.y0
	var hit := _centre + along * wid * 0.2 - Vector3.UP * hgt * 0.18
	for side in [-1.0, 1.0]:
		var face: Vector3 = _normal * side * (thick * 0.5 + 0.004)
		Tells.glass_cracks(_cracks, hit + face, _normal * side, minf(wid, hgt) * 0.45, 8, 40)
		var tape := Props.box(_cracks, Vector3(0.05, minf(hgt, 0.5) * 0.7, 0.002), Vector3.ZERO, Props.mat("card"))
		tape.global_position = hit + face * 1.4 + along * 0.05
		tape.global_rotation = Vector3(0, 0 if win.axis == "x" else PI * 0.5, 0.5)
	# bare frame where the putty's gone: pale wood along the bottom edge
	var strip := Props.box(_cracks, Vector3(wid * 0.8, 0.02, thick + 0.03), Vector3.ZERO, Tells.pale())
	strip.global_position = _centre - Vector3.UP * (hgt * 0.5 - 0.012)
	strip.global_rotation.y = 0.0 if win.axis == "x" else PI * 0.5


func notice() -> String:
	return "" if broken else "The glass is cracked, and loose in its frame."


func save_state() -> Dictionary:
	return {"broken": true} if broken else {}


func load_state(d: Dictionary) -> void:
	if bool(d.get("broken", false)) and not broken:
		_break(false)


func prompt() -> String:
	if held:
		return ""
	if not broken and has_tool.is_valid() and has_tool.call():
		return "Smash it with the hammer"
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
		# thrown from across the room: look at what you did
		if Glint.player != null and is_instance_valid(Glint.player):
			Glint.player.nudge_to(_centre, 0.8)


func _break(fresh: bool) -> void:
	broken = true
	if _cracks != null:
		_cracks.visible = false
	if pane != null:
		pane.visible = false
	if glass_body != null:
		# you can still put your hand to the empty frame to climb through
		glass_body.collision_layer = 32   # hand ray only: thrown things fly through
	_shards = Node3D.new()
	add_child(_shards)
	var g := Props.mat("glass")
	# the thin bars across the middle snap: stubs left at the frame, splinters below
	for b in _bars:
		(b as Node3D).visible = false
	var wood := Props.mat("wood_dark")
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
	for k in 4:
		var e := -1.0 if k < 2 else 1.0
		var stub := Props.box(_shards, Vector3(0.03, 0.06, 0.03) if k % 2 == 0 else Vector3(0.06, 0.03, 0.03), Vector3.ZERO, wood)
		stub.global_position = _centre + (Vector3.UP * e * (hgt * 0.5 - 0.08) if k % 2 == 0 else along * e * (wid * 0.5 - 0.08))
		stub.global_rotation.z = randf_range(-0.3, 0.3)
	for side in [-1.0, 1.0]:
		for k in 2:
			var sp := Props.box(_shards, Vector3(0.03, 0.025, randf_range(0.2, 0.4)), Vector3.ZERO, wood)
			sp.global_position = Vector3(_centre.x, win.floor + 0.015, _centre.z) + along * randf_range(-0.4, 0.4) * wid + _normal * side * randf_range(0.2, 0.7)
			sp.global_rotation.y = randf() * TAU
		for k in 9:
			var sh := Props.box(_shards, Vector3(randf_range(0.03, 0.09), 0.004, randf_range(0.03, 0.08)), Vector3.ZERO, g)
			sh.global_position = Vector3(_centre.x, win.floor + 0.005, _centre.z) + along * randf_range(-0.5, 0.5) * wid + _normal * side * randf_range(0.15, 0.9)
			sh.global_rotation.y = randf() * TAU
	if fresh:
		HandSfx.play(self, "shatter", _centre, 6.0, randf_range(0.9, 1.05), 10.0)
		make_noise(_centre, 22.0, "smash")


## Climbing through: you put your hands on the sill, get a knee up into the
## frame, duck your head under the top, and drop down the other side. All in
## first person, about a second and a half; glass crunches under you.
var climbing := false


func _climb() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or climbing:
		return
	var pl := cam.get_parent()
	while pl != null and not (pl is Player):
		pl = pl.get_parent()
	if pl == null:
		if climb.is_valid():
			climb.call(Vector3(_centre.x, win.floor + 0.05, _centre.z))
		return
	_vault(pl)


var _pl: Player


func _process(_delta: float) -> void:
	# the player's own tick is paused while you climb: keep the view on the tween
	if climbing and _pl != null:
		_pl.rotation.y = _pl.yaw
		_pl.head.rotation.x = _pl.pitch


func _vault(pl: Player) -> void:
	climbing = true
	_pl = pl
	var side := signf((pl.global_position - _centre).dot(_normal))
	if side == 0.0:
		side = 1.0
	var out := -_normal * side                   # the way you're going
	var floor_y: float = win.floor
	var sill: float = win.y0 - floor_y           # sill height above the floor
	var c := Vector3(_centre.x, floor_y, _centre.z)
	var to := c + out * 0.9
	pl.enabled = false
	pl.set_physics_process(false)
	var layer := pl.collision_layer
	var mask := pl.collision_mask
	pl.collision_mask = 0
	pl.velocity = Vector3.ZERO
	var face := atan2(-out.x, -out.z)
	var head := pl.head
	var tw := create_tween()
	# square up to it, close to the wall
	tw.tween_property(pl, "yaw", pl.yaw + angle_difference(pl.yaw, face), 0.25)
	tw.parallel().tween_property(pl, "pitch", -0.35, 0.25)
	tw.parallel().tween_property(pl, "global_position", c - out * 0.38, 0.25)
	# hands on the sill, a knee up: you rise and lean in, head ducked under the top
	tw.tween_callback(func(): _crunch(-14.0))
	tw.tween_property(pl, "global_position", c - out * 0.12 + Vector3(0, sill - 0.35, 0), 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(head, "position:y", 1.05, 0.4)
	tw.parallel().tween_property(pl, "pitch", -0.6, 0.4)
	# crouched in the frame, glass under your knee
	tw.tween_callback(func(): _crunch(-8.0))
	tw.tween_property(pl, "global_position", c + out * 0.2 + Vector3(0, sill - 0.3, 0), 0.35)
	tw.parallel().tween_property(head, "position:y", 0.9, 0.35)
	tw.parallel().tween_property(pl, "pitch", -0.85, 0.35)
	# swing your legs over and drop
	tw.tween_property(pl, "global_position", to + Vector3(0, 0.05, 0), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(head, "position:y", 1.2, 0.3)
	tw.tween_callback(func():
		HandSfx.play(self, "thud", to, -8.0, 0.8, 3.0)
		make_noise(to, 3.0, "land"))
	# and stand up
	tw.tween_property(head, "position:y", 1.55, 0.3).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(pl, "pitch", -0.1, 0.3)
	tw.tween_callback(func():
		pl.collision_layer = layer
		pl.collision_mask = mask
		pl.set_physics_process(true)
		pl.enabled = true
		climbing = false)


func _crunch(db: float) -> void:
	HandSfx.play(self, "clink", _centre, db, randf_range(1.3, 1.7), 3.0)
	make_noise(_centre, 3.0, "glass")
