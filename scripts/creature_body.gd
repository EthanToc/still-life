class_name CreatureBody
extends Node3D
## The sitter's one fixed body. It never changes shape or size: it only bends
## its joints, flattens and spreads its soft parts, and recolours its hide.
##
##   torso   a soft sack (squashes and stretches, keeps its rough volume)
##   spine   three segments ending in the head
##   hood    six ribs fanning out of the head, with skin webbed between them
##   limbs   four arms of two segments each, ending in broad padded hands
##   eyes    three, on the back of the head
##
## A pose is a set of joint positions (local space, front = +Z) plus which
## household material each region is imitating. Poses can be blended, so the
## body can unfold from one disguise to another.

const SEG := 8  # ribs / web resolution

var parts := {}        # region -> Array[MeshInstance3D]
var mats := {}         # region -> ShaderMaterial (per creature)
var flesh_mat: ShaderMaterial
var web_mesh: MeshInstance3D
var eyes: Array = []
var pose: Dictionary = {}
var eyes_front := false  # when it drops the act, its eyes face where it is going


func _init() -> void:
	flesh_mat = Props.new_mat("flesh")
	for region in ["torso", "spine", "head", "ribs", "web", "limbs", "hands"]:
		parts[region] = []
	_add("torso", _sphere())
	for i in 3:
		_add("spine", _cyl())
		_add("spine", _sphere())  # knuckle at each joint
	_add("head", _sphere())
	for i in 6:
		_add("ribs", _cyl())
	for i in 4:
		_add("limbs", _cyl())
		_add("limbs", _sphere())  # elbow knuckle
		_add("limbs", _cyl())
		_add("hands", _sphere())
	web_mesh = MeshInstance3D.new()
	# both sides are real faces; letting them cast shadows makes the back
	# face shadow the front one and the hood goes black
	web_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(web_mesh)
	parts.web.append(web_mesh)
	for i in 3:
		var e := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.028
		s.height = 0.056
		s.radial_segments = 8
		s.rings = 4
		e.mesh = s
		e.material_override = Props.mat("eye")
		add_child(e)
		eyes.append(e)


func _sphere() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 12
	s.rings = 6
	mi.mesh = s
	return mi


func _cyl() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 1.0
	c.bottom_radius = 1.0
	c.height = 1.0
	c.radial_segments = 8
	c.rings = 1
	mi.mesh = c
	return mi


func _add(region: String, mi: MeshInstance3D) -> void:
	add_child(mi)
	parts[region].append(mi)


## Material set for a disguise: each region copies one household material.
func set_skin(region_mats: Dictionary) -> void:
	for region in parts.keys():
		var name: String = region_mats.get(region, "flesh")
		var m := Props.new_mat(name)
		m.set_shader_parameter("is_mimic", 1.0)
		m.set_shader_parameter("texel_size", 0.04)
		mats[region] = m
		for mi in parts[region]:
			mi.material_override = m


func all_mats() -> Array:
	return mats.values()


# ------------------------------------------------------------ placing parts

static func _basis_along(a: Vector3, b: Vector3, r: float) -> Transform3D:
	var d := b - a
	var len := maxf(d.length(), 0.001)
	var y := d / len
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	var basis := Basis(x * r, y * len, z * r)
	return Transform3D(basis, (a + b) * 0.5)


static func _ellipsoid(c: Vector3, r: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(r), c)


## Apply a pose (see Poses). Missing regions keep their last placement.
func apply(p: Dictionary) -> void:
	pose = p
	var torso: MeshInstance3D = parts.torso[0]
	torso.transform = _ellipsoid(p.torso_c, p.torso_r)
	var sp: Array = p.spine
	for i in 3:
		parts.spine[i * 2].transform = _basis_along(sp[i], sp[i + 1], p.spine_r)
		parts.spine[i * 2 + 1].transform = _ellipsoid(sp[i], Vector3.ONE * p.spine_r * 1.35)
	var head: Vector3 = sp[3]
	parts.head[0].transform = _ellipsoid(head, p.head_r)
	var tips: Array = []
	for i in 6:
		var tip: Vector3 = head + (p.ribs[i] as Vector3).normalized() * p.rib_len
		tips.append(tip)
		parts.ribs[i].transform = _basis_along(head, tip, p.rib_r)
	_build_web(head, tips, p.web_sag)
	for i in 4:
		var l: Array = p.limbs[i]
		parts.limbs[i * 3].transform = _basis_along(l[0], l[1], p.limb_r)
		parts.limbs[i * 3 + 1].transform = _ellipsoid(l[1], Vector3.ONE * p.limb_r * 1.3)
		parts.limbs[i * 3 + 2].transform = _basis_along(l[1], l[2], p.limb_r * 0.85)
		parts.hands[i].transform = _ellipsoid(l[2], p.hand_r)
	# eyes sit on the back of the head (local -Z), wherever the head is
	var hr: Vector3 = p.head_r
	var offs := [Vector3(-0.05, 0.02, 0), Vector3(0.0, -0.03, 0), Vector3(0.05, 0.02, 0)]
	for i in 3:
		var z := hr.z + 0.006
		eyes[i].position = head + offs[i] * Vector3(hr.x / 0.12, hr.y / 0.1, 1.0) + Vector3(0, 0, z if eyes_front else -z)


## Skin stretched between neighbouring ribs (a closed fan), both sides.
func _build_web(head: Vector3, tips: Array, sag: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := tips.size()
	for i in n:
		var a: Vector3 = tips[i]
		var b: Vector3 = tips[(i + 1) % n]
		var mid := (a + b) * 0.5
		mid = mid.lerp(head, sag)
		for tri in [[head, a, mid], [head, mid, b], [head, mid, a], [head, b, mid]]:
			var nrm: Vector3 = ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
			# Godot's front faces wind clockwise, so the normal points the other way
			for v in tri:
				st.set_normal(-nrm)
				st.add_vertex(v)
	web_mesh.mesh = st.commit()


## Blend two poses (t = 0 gives a, 1 gives b). Used to unfold between disguises.
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k in a.keys():
		out[k] = _lerp_any(a[k], b[k], t)
	return out


static func _lerp_any(a, b, t: float):
	if a is Vector3:
		return a.lerp(b, t)
	if a is float:
		return lerpf(a, b, t)
	if a is Array:
		var r := []
		for i in a.size():
			r.append(_lerp_any(a[i], b[i], t))
		return r
	return b if t > 0.5 else a


## Blend like a skeleton, not a morph: chains keep their bone lengths and
## swing joint by joint. `stagger` maps a pose key to Vector2(start, end)
## inside 0..1, so parts can move in sequence (hands first, hood last...).
static func blend_bones(a: Dictionary, b: Dictionary, t: float, stagger := {}) -> Dictionary:
	var out := {}
	for k in a.keys():
		var tt := t
		if stagger.has(k):
			var w: Vector2 = stagger[k]
			tt = clampf((t - w.x) / maxf(w.y - w.x, 0.001), 0.0, 1.0)
		tt = smoothstep(0.0, 1.0, tt)
		if k == "spine":
			out[k] = _chain_blend(a[k], b[k], tt)
		elif k == "limbs":
			var ls := []
			for i in (a[k] as Array).size():
				ls.append(_chain_blend(a[k][i], b[k][i], tt))
			out[k] = ls
		elif k == "ribs":
			var rs := []
			for i in (a[k] as Array).size():
				rs.append(swing((a[k][i] as Vector3).normalized(), (b[k][i] as Vector3).normalized(), tt))
			out[k] = rs
		else:
			out[k] = _lerp_any(a[k], b[k], tt)
	return out


static func _chain_blend(pa: Array, pb: Array, t: float) -> Array:
	var p: Vector3 = (pa[0] as Vector3).lerp(pb[0], t)
	var pts := [p]
	for i in pa.size() - 1:
		var da: Vector3 = pa[i + 1] - pa[i]
		var db: Vector3 = pb[i + 1] - pb[i]
		var len := lerpf(da.length(), db.length(), t)
		p = p + swing(da.normalized(), db.normalized(), t) * len
		pts.append(p)
	return pts


## Rotate unit vector a toward b by fraction t (safe for opposite vectors).
static func swing(a: Vector3, b: Vector3, t: float) -> Vector3:
	var axis := a.cross(b)
	if axis.length() < 0.001:
		if a.dot(b) > 0.0:
			return a
		axis = a.cross(Vector3.UP)
		if axis.length() < 0.001:
			axis = a.cross(Vector3.RIGHT)
	return a.rotated(axis.normalized(), a.angle_to(b) * t)
