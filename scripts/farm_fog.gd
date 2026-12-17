class_name FarmFog
extends Node3D
## Volumetric-looking fog for the open farm (the renderer has no real volume
## fog). A MultiMesh of soft camera-facing puffs, wrapped round the camera in
## shaders/farm_fog.gdshader. Everything walking through it shoves the puffs
## aside and swirls them: you, the creature, and a short trail behind each
## that heals as the fog drifts back, so a gap with nothing visibly making it
## is a tell. Puff count follows the graphics preset (GameSettings.fog_puffs).
## Added by FarmSky.

const SHADER := preload("res://shaders/farm_fog.gdshader")
const MAX_PUFFS := 280
const BOX := 48.0           # side of the square of fog round you, metres
const TRAIL := 5            # old positions kept behind each walker
const TRAIL_STEP := 0.3     # seconds between them
const TRAIL_LIFE := 1.8

var mat: ShaderMaterial
var mm: MultiMesh
var chapter: Node
var debug_node: Node3D       # dev: stands in for the creature
var lamps_found := 0
var _pushes := PackedVector4Array()
var _trails := [[], []]     # [player, creature]: arrays of [Vector3, age]
var _trail_t := 0.0
var _last_pos := [Vector3.ZERO, Vector3.ZERO]
var _speed := [0.0, 0.0]


func _ready() -> void:
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	_pushes.resize(12)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = MAX_PUFFS
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var box := BOX
	mat.set_shader_parameter("box", BOX)
	for i in MAX_PUFFS:
		var r := rng.randf()
		var size := rng.randf_range(3.2, 6.5)
		# thickest near the ground, a few wisps up high
		var y := 0.15 + r * r * 2.6
		var pos := Vector3(rng.randf() * box, y, rng.randf() * box)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
		mm.set_instance_custom_data(i, Color(rng.randf(), size, 0.0, 0.0))
	mm.visible_instance_count = clampi(GameSettings.fog_puffs, 0, MAX_PUFFS)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1000, -10, -1000), Vector3(2000, 40, 2000))   # the shader moves them
	add_child(mi)


func _process(dt: float) -> void:
	if chapter == null:
		var w := get_parent().get_parent() if get_parent() else null
		var c = w.get_parent() if w else null
		if c == null or not ("night" in c) or not ("player" in c):
			return
		chapter = c
	var want := clampi(GameSettings.fog_puffs, 0, MAX_PUFFS)
	if mm.visible_instance_count != want:
		mm.visible_instance_count = want
	visible = want > 0
	var p: Player = chapter.player
	mat.set_shader_parameter("night", chapter.night)
	mat.set_shader_parameter("torch_on", 1.0 if (p and p.beam_on()) else 0.0)
	if p and p.camera:
		var t := p.camera.global_transform
		mat.set_shader_parameter("torch_pos", t.origin)
		mat.set_shader_parameter("torch_dir", -t.basis.z)
	# who is walking through it
	var pos: Array = [Vector3.ZERO, Vector3.ZERO]
	var live: Array = [false, false]
	if p:
		pos[0] = p.global_position
		live[0] = true
	var m := _creature()
	if m != null:
		pos[1] = m.global_position
		live[1] = true
	_trail_t -= dt
	var drop := _trail_t <= 0.0
	if drop:
		_trail_t = TRAIL_STEP
	for k in 2:
		var tr: Array = _trails[k]
		for e in tr:
			e[1] += dt
		while not tr.is_empty() and tr[0][1] > TRAIL_LIFE:
			tr.pop_front()
		if not live[k]:
			_speed[k] = 0.0
			continue
		var v: float = (pos[k] - _last_pos[k]).length() / maxf(dt, 0.001)
		_last_pos[k] = pos[k]
		_speed[k] = lerpf(_speed[k], clampf(v / 2.0, 0.0, 1.0), 1.0 - exp(-dt * 6.0))
		if drop and _speed[k] > 0.1:
			tr.append([pos[k], 0.0])
			while tr.size() > TRAIL:
				tr.pop_front()
	# slot layout: [0] player, [1..5] player trail, [6] creature, [7..11] its trail
	for k in 2:
		var o := k * 6
		var strength: float = 0.0
		if live[k]:
			# you always part it a little; the creature hollows it more when it moves,
			# and still leaves a faint pocket when it stands perfectly still
			strength = 1.0 if k == 0 else (0.3 + 0.7 * _speed[k])
		_pushes[o] = Vector4(pos[k].x, pos[k].y, pos[k].z, strength)
		var tr: Array = _trails[k]
		for i in TRAIL:
			if i < tr.size():
				var e = tr[i]
				var fade: float = 1.0 - e[1] / TRAIL_LIFE
				var w: float = fade * 0.8 * (1.0 if k == 0 else 0.8)
				_pushes[o + 1 + i] = Vector4(e[0].x, e[0].y, e[0].z, w)
			else:
				_pushes[o + 1 + i] = Vector4.ZERO
	mat.set_shader_parameter("pushes", _pushes)
	_lamps(p)


## The creature's body, wherever it is now (null when there is none).
func _creature() -> Node3D:
	if debug_node != null:
		return debug_node
	var h = chapter.get("hunt")
	if h == null or h.mimics.is_empty():
		return null
	var m = h.mimics[0]
	if m == null or not is_instance_valid(m):
		return null
	return m


## The nearest lit lamps, so the porch light and the house's windows glow in
## the fog round them. Yard lamps count more than lamps behind walls.
func _lamps(p: Player) -> void:
	if p == null:
		return
	var eye := p.global_position
	var found: Array = []
	var all: Array = []
	for l in chapter.info.lights:
		all.append([l.node, 0.55])
	for l in chapter.info.yard_lights:
		all.append([l.node, 1.0])
	var bl = chapter.info.get("barn_lamp")
	if bl is Light3D:
		all.append([bl, 1.0])
	for e in all:
		var n = e[0]
		if not is_instance_valid(n) or not (n is OmniLight3D) or not n.is_visible_in_tree() or n.light_energy <= 0.05:
			continue
		var d: float = n.global_position.distance_to(eye)
		if d > 30.0:
			continue
		found.append([d, n, e[1]])
	found.sort_custom(func(a, b): return a[0] < b[0])
	lamps_found = found.size()
	var lamps := PackedVector4Array()
	var glow := PackedFloat32Array()
	lamps.resize(6)
	glow.resize(6)
	for i in 6:
		if i < found.size():
			var n: OmniLight3D = found[i][1]
			lamps[i] = Vector4(n.global_position.x, n.global_position.y, n.global_position.z, n.omni_range * 1.3)
			glow[i] = clampf(n.light_energy, 0.0, 1.6) * found[i][2]
		else:
			lamps[i] = Vector4.ZERO
			glow[i] = 0.0
	mat.set_shader_parameter("lamps", lamps)
	mat.set_shader_parameter("lamp_glow", glow)
