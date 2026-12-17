class_name Foliage
extends RefCounted
## Leafy things that look like leaves, not balls: irregular clumps packed in
## tiers over a hedge or a tree crown, in three greens so a hedge reads as
## many leaves catching light differently (Ethan 2026-12-16: hedges and
## outdoor models much better). One MultiMesh per green, so a whole hedgerow
## is three draw calls.

const GREENS := ["leaf_a", "leaf_b", "leaf_c"]
static var _clump: ArrayMesh


## A low-poly clump with its vertices pushed about, so no two silhouettes are
## a perfect sphere (built once, shared).
static func clump_mesh() -> ArrayMesh:
	if _clump != null:
		return _clump
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 0.9
	sm.radial_segments = 7
	sm.rings = 4
	var arr := sm.get_mesh_arrays()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var seen := {}
	for i in verts.size():
		var key := Vector3(snappedf(verts[i].x, 0.001), snappedf(verts[i].y, 0.001), snappedf(verts[i].z, 0.001))
		if not seen.has(key):
			seen[key] = Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.1, 0.1), rng.randf_range(-0.12, 0.12))
		verts[i] += seen[key]
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = null
	_clump = ArrayMesh.new()
	_clump.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	# flat shading from the displaced faces
	var st := SurfaceTool.new()
	st.create_from(_clump, 0)
	st.generate_normals()
	_clump = st.commit()
	return _clump


## Add `xforms` (clump transforms, unit = ~1 m across) split over three greens.
static func add(parent: Node3D, xforms: Array) -> void:
	var buckets := [[], [], []]
	for i in xforms.size():
		buckets[i % 3].append(xforms[i])
	for g in 3:
		var list: Array = buckets[g]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = clump_mesh()
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = Props.mat(GREENS[g])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


## Foliage over a straight hedge a to b, `h` tall, `th` thick: tiers of
## clumps on both faces and along the top, ragged at the ends.
static func hedge(parent: Node3D, a: Vector3, b: Vector3, h: float, th := 1.6, seed := 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7919 + int(a.x * 13.0) + int(a.z * 29.0)
	var d := b - a
	var len := d.length()
	var dir := d / maxf(len, 0.001)
	var side := Vector3(-dir.z, 0, dir.x)
	var xf: Array = []
	var steps := int(len / 0.7)
	for i in steps + 1:
		var t := float(i) / maxi(steps, 1)
		var base := a.lerp(b, t)
		# tiers up the faces
		var tiers := int(h / 0.75)
		for k in tiers:
			var y := 0.4 + k * (h - 0.8) / maxf(tiers - 1, 1) + rng.randf_range(-0.12, 0.12)
			for sgn in [-1.0, 1.0]:
				var off: float = sgn * (th * 0.5 + rng.randf_range(-0.12, 0.1))
				var s := rng.randf_range(0.85, 1.5)
				var p: Vector3 = base + side * off + dir * rng.randf_range(-0.3, 0.3) + Vector3(0, y, 0)
				xf.append(_t(p, s, rng))
		# the ragged crown
		for j in 2:
			var s2 := rng.randf_range(1.2, 1.9)
			var p2: Vector3 = base + side * rng.randf_range(-th * 0.3, th * 0.3) + Vector3(0, h - 0.3 + rng.randf_range(-0.2, 0.45), 0)
			xf.append(_t(p2, s2, rng))
	add(parent, xf)


## A broadleaf tree: tapering trunk with a few limbs, and a crown of clumps.
static func tree(parent: Node3D, at: Vector3, height := 7.0, seed := 1, collide := true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 104729
	var root := Node3D.new()
	parent.add_child(root)
	root.position = at
	var bark := Props.mat("bark")
	Props.cyl(root, 0.2 * height / 7.0, 0.36 * height / 7.0, height * 0.55, Vector3(0, height * 0.275, 0), bark, 7)
	var xf: Array = []
	var limbs := 4 + rng.randi() % 3
	for i in limbs:
		var ang := TAU * i / limbs + rng.randf() * 0.6
		var lean := Vector3(cos(ang), 0, sin(ang))
		var top := Vector3(0, height * rng.randf_range(0.5, 0.62), 0)
		var tip := top + lean * height * rng.randf_range(0.2, 0.3) + Vector3(0, height * rng.randf_range(0.18, 0.28), 0)
		var dd := tip - top
		var limb := Props.cyl(root, 0.05 * height / 7.0, 0.11 * height / 7.0, dd.length(), (top + tip) * 0.5, bark, 5)
		limb.look_at_from_position(root.to_global((top + tip) * 0.5), root.to_global(tip), Vector3.UP)
		limb.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		# leaf masses along the limb, thick near the tip and ragged at the edge:
		# many small clumps with gaps, so the sky shows through the crown
		for k in 16:
			var along := rng.randf_range(0.35, 1.0)
			var c := top.lerp(tip, along) + Vector3(rng.randf_range(-1.4, 1.4), rng.randf_range(-0.5, 1.3), rng.randf_range(-1.4, 1.4)) * height / 7.0 * (0.4 + along)
			xf.append(_t(c, rng.randf_range(0.8, 1.5) * height / 7.0, rng))
	add(root, xf)
	if collide:
		Props.collider(root, Vector3(0.6, height * 0.5, 0.6), Vector3(0, height * 0.25, 0))


static func _t(p: Vector3, s: float, rng: RandomNumberGenerator) -> Transform3D:
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.9, 1.25), s * rng.randf_range(0.7, 1.0), s * rng.randf_range(0.9, 1.25)))
	return Transform3D(b, p)
