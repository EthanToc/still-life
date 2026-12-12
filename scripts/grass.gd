class_name Grass
extends RefCounted
## Patches of tall winter grass, about knee to waist high: something
## crouched in it is half hidden, and the grass parts and shivers round it
## as it moves (shaders/grass.gdshader). No collision. Each patch is one
## MultiMesh of clumps, so a few hundred clumps cost a single draw.

const SHADER := preload("res://shaders/grass.gdshader")
static var _mat: ShaderMaterial
static var _clumps := []


## Fill the rectangle x0..x1, z0..z1 (floor at y) with clumps, about
## `per_m2` of them a square metre, the same every run for the same seed.
static func patch(root: Node3D, x0: float, z0: float, x1: float, z1: float, y := 0.0, per_m2 := 2.6, seed := 1, height := 1.0) -> MultiMeshInstance3D:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
		for i in 3:
			_clumps.append(_clump(i))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n := int((x1 - x0) * (z1 - z0) * per_m2)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _clumps[seed % _clumps.size()]
	mm.instance_count = n
	for i in n:
		var p := Vector3(rng.randf_range(x0, x1), y, rng.randf_range(z0, z1))
		# thinner and shorter towards the edges of the patch, so it doesn't
		# end in a hard wall of grass
		var ex := minf(p.x - x0, x1 - p.x)
		var ez := minf(p.z - z0, z1 - p.z)
		var edge := clampf(minf(ex, ez) / 0.9, 0.35, 1.0)
		var s := rng.randf_range(0.8, 1.15) * edge * height
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.0, s, 1.0))
		mm.set_instance_transform(i, Transform3D(b, p))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


## One clump: nine blades from a small root, each a thin bent strip of
## three segments, leaning out at its own angle. UV.y 0 at the root, 1 at
## the tip; COLOR.r a per-blade tone.
static func _clump(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + variant * 13
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in 9:
		var a := rng.randf() * TAU
		var lean := rng.randf_range(0.08, 0.45)
		var hgt := rng.randf_range(0.75, 1.25)
		var wid := rng.randf_range(0.025, 0.045)
		var base := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.12)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x)
		var tone := rng.randf()
		var pts := []
		for k in 4:
			var t := k / 3.0
			var c := base + out * lean * t * t * hgt + Vector3(0, hgt * t, 0)
			var w := wid * (1.0 - t * 0.85)
			pts.append([c - side * w, c + side * w, t])
		for k in 3:
			var p0: Array = pts[k]
			var p1: Array = pts[k + 1]
			# COLOR.g: which edge of the blade (0 left, 1 right); COLOR.b: its
			# half width x10 at that height, so the shader can slim blades
			# that come right up to the camera
			var w0: float = wid * (1.0 - float(p0[2]) * 0.85)
			var w1: float = wid * (1.0 - float(p1[2]) * 0.85)
			for v in [[p0[0], p0[2], 0.0, w0], [p0[1], p0[2], 1.0, w0], [p1[1], p1[2], 1.0, w1], [p0[0], p0[2], 0.0, w0], [p1[1], p1[2], 1.0, w1], [p1[0], p1[2], 0.0, w1]]:
				st.set_color(Color(tone, v[2], v[3] * 10.0))
				st.set_uv(Vector2(0, v[1]))
				st.set_normal(out)
				st.add_vertex(v[0])
	return st.commit()


## Who is pushing through the grass: slot 0 the player, 1 the creature.
## strength 0 turns a slot off.
static func push(slot: int, pos: Vector3, strength := 1.0) -> void:
	RenderingServer.global_shader_parameter_set("grass_push_a" if slot == 0 else "grass_push_b", Vector4(pos.x, pos.y, pos.z, strength))
