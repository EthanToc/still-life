class_name SafeDial
extends Grabbable
## A combination lock with four number wheels (Ethan, 2026-12-10). Hold the
## left mouse on a wheel and drag the mouse up or down to roll its number,
## like a briefcase lock. The view swings onto the lock and zooms in so the
## digits read through the low-res film look. Nothing advances by itself:
## each wheel keeps whatever you leave it on, even if you walk away. It opens
## when the wheels read the code, once you let go of the wheel.

var radius := 0.05
var code: Array = [4, 7, 1, 9]
var on_open := Callable()
var on_grab := Callable()
var open := false
var wheels: Array = [0.0, 0.0, 0.0, 0.0]   # fractional position of each wheel
var _labels: Array = []                    # per wheel: 3 Label3Ds (above, mid, below)
var _sel := 0                   # the wheel under the marker
var _px := 1.5
var _rolling := false
var _marker: Node3D
var _zoom: Tween
var _view: Tween
var _cam: Camera3D
var _base_fov := 75.0

const SPACING := 0.034          # between wheels
const ROW := 0.036              # vertical gap between numbers on a wheel
const PER_DIGIT := 0.016        # metres of mouse per number
const ZOOM_FOV := 24.0


static func make(parent: Node, hub: Vector3, out: Vector3, r: float, code_: Array, mat: Material) -> SafeDial:
	var d := SafeDial.new()
	d.radius = r
	d.code = code_
	d.label = "the combination lock"
	d.verb = "Roll"
	parent.add_child(d)
	d.global_position = hub
	d.look_at(hub - out, Vector3.UP if absf(out.y) < 0.9 else Vector3.FORWARD)   # local +z = out, +x = your right
	d._build(mat)
	return d


func _build(mat: Material) -> void:
	var n := code.size()
	wheels.resize(n)
	for i in n:
		wheels[i] = 0.0
	var w := SPACING * n + 0.03
	Props.box(self, Vector3(w, 0.13, 0.03), Vector3(0, 0, 0.015), Props.mat("steel"))     # the housing
	for i in n:
		var x := (i - (n - 1) * 0.5) * SPACING
		Props.box(self, Vector3(SPACING - 0.004, 0.115, 0.012), Vector3(x, 0, 0.034), Props.mat("wood_dark"))   # the wheel face
		var row: Array = []
		for k in 3:
			var t := Label3D.new()
			t.pixel_size = 0.0007
			t.font_size = 64
			t.outline_size = 0
			t.shaded = false
			t.position = Vector3(x, 0, 0.042)
			add_child(t)
			row.append(t)
		_labels.append(row)
	_refresh()
	_marker = Props.box(self, Vector3(SPACING - 0.006, 0.006, 0.006), Vector3(0, -0.07, 0.04), Props.mat("white"))
	_marker.visible = false
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_GRAB
	body.collision_mask = 0
	add_child(body)
	tag(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w + 0.08, 0.2, 0.1)   # generous: the dresser under it never wins
	cs.shape = bs
	cs.position = Vector3(0, 0, 0.05)
	body.add_child(cs)


func digit(i: int) -> int:
	return posmod(int(floor(wheels[i] + 0.5)), 10)


func digits() -> Array:
	var r: Array = []
	for i in wheels.size():
		r.append(digit(i))
	return r


func prompt() -> String:
	if open:
		return ""
	return "Hold a wheel and move the mouse up or down. Mouse left/right picks a wheel. E or right click: step back" if held else "Click: crouch in front of the lock"


func _refresh() -> void:
	for i in _labels.size():
		var p: float = wheels[i]
		var base := floori(p + 0.5)
		var frac := p - base           # -0.5..0.5
		for k in 3:
			var off := k - 1           # row above(+), mid, below(-)
			var t: Label3D = _labels[i][k]
			var num := posmod(base + off, 10)
			var pos := float(off) - frac    # in rows, 0 = window centre
			t.text = str(num)
			t.position.y = pos * ROW
			var a := clampf(1.0 - absf(pos) * 0.75, 0.0, 1.0)
			t.modulate = Color(0.86, 0.8, 0.62, a) if absf(pos) < 0.5 else Color(0.5, 0.46, 0.36, a * 0.7)
			t.visible = absf(pos) < 1.15


func grab(_at: Vector3, cam: Camera3D) -> void:
	held = true
	_rolling = false
	_px = float(wheels.size() - 1) * 0.5
	_sel = int(floor(_px))
	if on_grab.is_valid():
		on_grab.call()
	_frame(cam)
	_mark()


## A click while you're at the lock: take hold of the wheel under the marker.
func click_in() -> void:
	if not open:
		_rolling = true


func _process(_d: float) -> void:
	if _rolling and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_end_roll()


func _end_roll() -> void:
	_rolling = false
	_snap(_sel)
	check()


func _mark() -> void:
	if _marker != null:
		_marker.position.x = (_sel - (wheels.size() - 1) * 0.5) * SPACING
		_marker.visible = held and not open


## Swing the view onto the lock and zoom in, so the numbers read through the film look.
func _frame(cam: Camera3D) -> void:
	_cam = cam
	if _zoom == null or not _zoom.is_valid():
		_base_fov = cam.fov
	if _zoom:
		_zoom.kill()
	_zoom = create_tween()
	_zoom.tween_property(cam, "fov", ZOOM_FOV, 0.35).set_trans(Tween.TRANS_SINE)
	var pl := cam.get_parent().get_parent()
	if pl != null and "yaw" in pl and "pitch" in pl:
		var d := global_position + global_transform.basis.z * 0.03 - cam.global_position
		var ty := atan2(-d.x, -d.z)
		var tp := atan2(d.y, Vector2(d.x, d.z).length())
		ty = (pl.yaw as float) + wrapf(ty - (pl.yaw as float), -PI, PI)
		if _view:
			_view.kill()
		_view = create_tween().set_parallel(true)
		_view.tween_property(pl, "yaw", ty, 0.35).set_trans(Tween.TRANS_SINE)
		_view.tween_property(pl, "pitch", clampf(tp, -1.2, 1.2), 0.35).set_trans(Tween.TRANS_SINE)


func _unframe() -> void:
	if _cam == null or not is_instance_valid(_cam):
		return
	if _zoom:
		_zoom.kill()
	_zoom = create_tween()
	_zoom.tween_property(_cam, "fov", _base_fov, 0.3).set_trans(Tween.TRANS_SINE)


func drag(move: Vector3, cam: Camera3D) -> void:
	if open:
		return
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := cam.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	if not _rolling:
		_px = clampf(_px + move.dot(right) / 0.02, 0.0, wheels.size() - 1.0)
		_sel = int(floor(_px + 0.5))
		_mark()
		return
	var up_move := move.dot(fwd)          # mouse up = number rolls up
	if absf(up_move) < 0.0002:
		return
	var before := digit(_sel)
	wheels[_sel] += up_move / PER_DIGIT
	if digit(_sel) != before:
		HandSfx.play(self, "latch", global_position, -8.0, 1.5 + randf() * 0.2, 3.0)
		make_noise(global_position, 4.0, "tick")
	_refresh()


func release() -> void:
	held = false
	_rolling = false
	_unframe()
	for i in wheels.size():
		_snap(i)
	_mark()
	check()


func _snap(i: int) -> void:
	wheels[i] = float(floori(wheels[i] + 0.5))
	_refresh()


func quick(_cam: Camera3D) -> void:
	if not open:
		feel("It has to be rolled by hand.")


## Open if the wheels read the code. Called when you let go of a wheel.
func check() -> void:
	if open or digits() != code:
		return
	open = true
	if held:
		held = false     # Hands lets go of it; step back from the lock
		_rolling = false
		_unframe()
	_mark()
	HandSfx.play(self, "latch", global_position, 0.0, 0.8, 6.0)
	make_noise(global_position, 8.0, "tick")
	if on_open.is_valid():
		on_open.call()


## Put the wheels on these numbers and let go (tests call this directly).
func set_digits(ds: Array) -> void:
	for i in mini(ds.size(), wheels.size()):
		wheels[i] = float(ds[i])
	_refresh()
	check()


func save_state() -> Dictionary:
	return {"wheels": wheels.duplicate(), "open": open}


func load_state(d: Dictionary) -> void:
	var w: Array = d.get("wheels", [])
	for i in mini(w.size(), wheels.size()):
		wheels[i] = float(floori(float(w[i]) + 0.5))
	open = bool(d.get("open", false))
	_refresh()


func hand_point() -> Vector3:
	return global_transform * Vector3(0, 0, 0.04)
