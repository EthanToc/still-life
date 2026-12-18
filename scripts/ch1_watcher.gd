class_name Ch1Watcher
extends Node
## The watcher on the approach (Ethan, 2026-12-16, Puppet Combo pacing research:
## far-off figures that are gone when you get close). As you walk up the drive an
## upstairs front window glows, warm, as if someone were home. Come near, or look
## away and be a little closer, and it is dark. Once. Nothing else happens; the
## house is quiet and the lights are off when you step in.
## Only on a fresh quiet opening (flags.calm, not yet startled).

const NEAR := 8.0       # always out inside this
const FAR := 22.0       # may go out, if you are not looking, inside this

var c: Node
var glow: MeshInstance3D
var _gone := false
var _t := 0.0


func setup(chapter: Node) -> void:
	c = chapter
	if c.flags.get("startled", false) or c.flags.get("watcher_done", false):
		queue_free()
		return
	# an upstairs window in the front wall, nearest the middle
	var best = null
	for w in c.info.windows:
		if w.axis != "x" or absf(w.c) > 0.8 or absf(float(w.floor) - Farm.UP) > 0.3:
			continue
		var mid: float = (w.a + w.b) * 0.5
		if best == null or absf(mid) < absf((best.a + best.b) * 0.5):
			best = w
	if best == null:
		queue_free()
		return
	var wid: float = (best.b - best.a) * 0.7
	var hei: float = (best.y1 - best.y0) * 0.7
	glow = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(wid, hei)
	glow.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.72, 0.38)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.62, 0.28)
	m.emission_energy_multiplier = 1.4
	glow.material_override = m
	c.world.add_child(glow)
	# just inside the glass, facing the drive (+z)
	glow.global_position = Vector3((best.a + best.b) * 0.5, (best.y0 + best.y1) * 0.5, best.c - 0.1)
	glow.rotation.y = 0.0


func _process(delta: float) -> void:
	if _gone or glow == null or not is_instance_valid(c) or c.player == null:
		return
	_t += delta
	var eye: Vector3 = c.player.camera.global_position
	var d := eye.distance_to(glow.global_position)
	var out := d < NEAR
	if not out and d < FAR:
		var to: Vector3 = (glow.global_position - eye) / maxf(d, 0.01)
		out = c.player.forward().dot(to) < 0.2    # you looked away
	if c.flags.get("startled", false) or _t > 240.0:
		out = true
	if out and _t > 2.0:
		_gone = true
		c.flags["watcher_done"] = true
		glow.queue_free()
		glow = null
