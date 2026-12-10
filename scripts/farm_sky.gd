class_name FarmSky
extends Node3D
## Outdoor depth: a dim horizon glow with a windbreak tree line against it
## (so the hedge tops, tree line and barn read as silhouettes), and thin
## drifting ground mist that glows in the torch beam. Added to the farm's
## world node by Farm.build.

const SKY := preload("res://shaders/farm_sky.gdshader")
const MIST := preload("res://shaders/farm_mist.gdshader")
const R_SKY := 110.0
const R_TREES := 100.0

var sky_mat: ShaderMaterial
var mists: Array[ShaderMaterial] = []
var chapter: Node


static func add(world: Node3D) -> void:
	var s := FarmSky.new()
	world.add_child(s)
	s._build()


func _build() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SKY
	var ring := MeshInstance3D.new()
	ring.mesh = _band(R_SKY, 48, func(_a): return 70.0, -20.0)
	ring.material_override = sky_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	# the tree line: tall windbreak poplars and firs, black against the glow
	var noise := FastNoiseLite.new()
	noise.seed = 31
	noise.frequency = 0.9
	var tm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, fog_disabled, cull_disabled;\nvoid fragment() { ALBEDO = vec3(0.004, 0.005, 0.007); }\n"
	tm.shader = sh
	var trees := MeshInstance3D.new()
	trees.mesh = _band(R_TREES, 360, func(a: float):
		var tooth := absf(fmod(a * 71.0, 1.0) * 2.0 - 1.0)
		var h := 15.0 + noise.get_noise_1d(a * 60.0) * 9.0 + tooth * 3.0
		if noise.get_noise_1d(a * 15.0 + 50.0) > 0.35:
			h += 10.0
		return h, -20.0)
	trees.material_override = tm
	trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trees)
	# mist: three thin layers at different heights, speeds and grains
	var layers := [[0.14, 0.18, Vector2(0.05, 0.02), 1.0], [0.45, 0.13, Vector2(-0.03, 0.045), 0.8], [0.85, 0.1, Vector2(0.02, -0.03), 0.6]]
	for l in layers:
		var mm := ShaderMaterial.new()
		mm.shader = MIST
		mm.set_shader_parameter("scale", l[1])
		mm.set_shader_parameter("drift", l[2])
		mm.set_shader_parameter("strength", l[3])
		mists.append(mm)
		var pm := PlaneMesh.new()
		pm.size = Vector2(110.0, 150.0)
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = mm
		mi.position = Vector3(0.0, l[0], -22.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## A ring wall of radius r from y0 up to height_of(angle).
func _band(r: float, segs: int, height_of: Callable, y0: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := float(i) / segs
		var a1 := float(i + 1) / segs
		var p0 := Vector3(cos(a0 * TAU) * r, 0, sin(a0 * TAU) * r)
		var p1 := Vector3(cos(a1 * TAU) * r, 0, sin(a1 * TAU) * r)
		var h0: float = height_of.call(a0)
		var h1: float = height_of.call(a1)
		var q := [p0 + Vector3(0, y0, 0), p1 + Vector3(0, y0, 0), p1 + Vector3(0, h1, 0), p0 + Vector3(0, h0, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
	return st.commit()


func _process(_dt: float) -> void:
	if chapter == null:
		var w := get_parent()
		chapter = w.get_parent() if w else null
		if chapter == null or not ("night" in chapter) or not ("player" in chapter):
			return
	var night: float = chapter.night
	sky_mat.set_shader_parameter("night", night)
	var p: Player = chapter.player
	var on: float = 1.0 if (p and p.beam_on()) else 0.0
	for mm in mists:
		mm.set_shader_parameter("night", night)
		mm.set_shader_parameter("torch_on", on)
		if p and p.camera:
			var t := p.camera.global_transform
			mm.set_shader_parameter("torch_pos", t.origin)
			mm.set_shader_parameter("torch_dir", -t.basis.z)
