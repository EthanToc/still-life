class_name HatchAmbush
extends Node
## The creature lying in wait under a trapdoor (Ethan, 2026-12-10). It lifts
## the lid a finger's width and watches through the slit, breathing. No
## drips, no show: you hear it (heavy breath round the hatch), and if your
## torch finds the gap, two eyes catch the light. Walk across the boards over
## it and it takes you; creep over (crouched) and it lets you pass, for now.
## Lift the lid and you're looking at it.
## Driven by Mimic (_hatch_wait); FarmHunt owns this node.

const AJAR := 0.075           # lid angle (rad): a gap of ~5 cm at the free edge
const EYE_GAP := 0.16         # eyes' spacing

var hunt                      # FarmHunt
var c: Node                   # the chapter
var m: Mimic = null
var id := ""
var _hole: Array = []
var _armed := false
var _breath: AudioStreamPlayer3D
var _breath_t := 2.0
var _breaths := 0
var _eyes: Node3D
var _blink := 3.0
var _on_t := 0.0
var _sprung := false


func setup(h) -> void:
	hunt = h
	c = h.c
	_breath = AudioStreamPlayer3D.new()
	_breath.unit_size = 3.0
	_breath.max_db = 2.0
	add_child(_breath)
	_eyes = Node3D.new()
	_eyes.visible = false
	c.world.add_child(_eyes)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.92, 0.7)
	mat.no_depth_test = true
	mat.render_priority = 20
	for s in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.024
		sp.height = 0.048
		sp.radial_segments = 8
		sp.rings = 4
		mi.mesh = sp
		mi.material_override = mat
		mi.position = Vector3(0, 0, s * EYE_GAP * 0.5)
		_eyes.add_child(mi)


func is_active(which: String) -> bool:
	return _armed and id == which


## It's in place under `which`: the lid creeps up a finger's width.
func begin(mm: Mimic, which: String) -> void:
	if _armed:
		return
	var hd: Dictionary = c.info.hatches.get(which, {})
	if hd.is_empty() or c.flags.get("open_hatch_" + which, false):
		return
	m = mm
	id = which
	_hole = hd.hole
	_armed = true
	_sprung = false
	_on_t = 0.0
	_breath_t = 1.0
	_breaths = 0
	_blink = randf_range(3.0, 6.0)
	if hd.has("tw") and hd.tw != null:
		hd.tw.kill()
	var tw := create_tween()
	hd.tw = tw
	tw.tween_property(hd.node, "rotation:z", AJAR, 3.0).set_trans(Tween.TRANS_SINE)
	c._play(c.snd.creak, -22.0, hd.node.global_position)
	if hunt.has_method("_note"):
		hunt._note("it: lying under the %s trapdoor, lid ajar" % which)


## It gives up (or something else called it): the lid eases down again.
func end() -> void:
	if not _armed:
		return
	_armed = false
	_eyes.visible = false
	var hd: Dictionary = c.info.hatches.get(id, {})
	if not hd.is_empty() and not c.flags.get("open_hatch_" + id, false):
		if hd.has("tw") and hd.tw != null:
			hd.tw.kill()
		var tw := create_tween()
		hd.tw = tw
		tw.tween_property(hd.node, "rotation:z", 0.0, 1.6).set_trans(Tween.TRANS_SINE)
	m = null


## You lifted the lid and it was right there. True if that took the hatch.
func on_opened(which: String) -> bool:
	if not is_active(which):
		return false
	_spring()
	return true


func _spring() -> void:
	if _sprung or not _armed or m == null:
		return
	_sprung = true
	var hd: Dictionary = c.info.hatches[id]
	if hd.has("tw") and hd.tw != null:
		hd.tw.kill()
	var tw := create_tween()
	hd.tw = tw
	tw.tween_property(hd.node, "rotation:z", 1.7, 0.1)
	c.player.shake = maxf(c.player.shake, 0.8)
	var at: Vector3 = hd.node.global_position
	c._play(c.snd.knock, 6.0, at)
	var mm := m
	get_tree().create_timer(0.12).timeout.connect(func():
		if is_instance_valid(mm):
			hunt._caught(mm, "ambush"))
	_armed = false
	_eyes.visible = false


func _process(delta: float) -> void:
	if not _armed:
		return
	if m == null or not is_instance_valid(m) or not m._amb_waiting or m._amb_hatch != id \
			or m.state != Mimic.State.HUNTING or hunt.state != hunt.PLAYING:
		end()
		return
	var p: Player = c.player
	var zc: float = (_hole[1] + _hole[3]) * 0.5
	var xc: float = (_hole[0] + _hole[2]) * 0.5
	var floor_at := Vector3(xc, 0.0, zc)
	var pp := p.global_position
	var d := Vector2(pp.x - xc, pp.z - zc).length()
	# breath: slow, heavy, a held beat now and then; rasps up through the gap
	_breath_t -= delta
	if _breath_t <= 0.0 and d < 16.0:
		_breaths += 1
		_breath_t = randf_range(1.9, 2.8) + (1.8 if _breaths % 4 == 0 else 0.0)
		_breath.stream = hunt.snd.get("breath", hunt.snd["hiss"])
		_breath.global_position = floor_at + Vector3(0.1, 0.08, 0)
		_breath.volume_db = -5.0 if d < 4.0 else -9.0
		_breath.pitch_scale = randf_range(0.7, 0.85)
		_breath.play()
	# eyes in the slit, only where the torch is on the gap
	_blink -= delta
	var shut := _blink < 0.0 and _blink > -0.18
	if _blink < -0.18:
		_blink = randf_range(3.5, 7.0)
	var eye_at := Vector3(_hole[2] - 0.03, -0.03, zc)
	var cam: Vector3 = p.camera.global_position
	var to := eye_at - cam
	var dist := to.length()
	var seen := false
	if p.beam_on() and dist < 5.5 and not shut and p.hidden == "":
		var lit: float = (-p.flashlight.global_transform.basis.z).dot(to / maxf(dist, 0.01))
		seen = lit > 0.965
	_eyes.visible = seen
	if seen:
		_eyes.global_position = eye_at
	# you on the boards over it
	var on: bool = pp.x > _hole[0] - 0.3 and pp.x < _hole[2] + 0.3 and pp.z > _hole[1] - 0.3 and pp.z < _hole[3] + 0.3 \
		and pp.y > -0.3 and pp.y < 0.8 and p.hidden == ""
	if on:
		var speed := Vector2(p.velocity.x, p.velocity.z).length()
		if not p.crouched:
			_on_t += delta * (3.0 if speed > 0.5 else 1.0)
		elif speed < 0.15:
			_on_t += delta * 0.5     # crouched and still: it's thinking about it
		else:
			_on_t = maxf(_on_t - delta, 0.0)
		if _on_t >= 0.9:
			_spring()
	else:
		_on_t = maxf(_on_t - delta * 2.0, 0.0)
