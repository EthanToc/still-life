class_name CreatureBody
extends Node3D
## The sitter's one fixed body: tall, gaunt and two-legged. It never changes
## size. It only bends its joints, spreads or furls the cloak of skin on its
## back, and recolours its hide.
##
##   legs     thigh, shin and a long foot, knees that bend the wrong amount
##   torso    a narrow ribcage with the ribs showing, and a small pelvis
##   spine    three segments, then a long two-part neck
##   head     a narrow skull, a jaw that can hang open, three milky eyes
##   arms     too long: the hands hang at its knees, three long fingers each
##   cloak    six long ribs off its shoulder blades with skin webbed between
##            them. Folded, it hangs down its back. Spread, it's a lamp shade,
##            a dust sheet, a coat, a bush, or a hood flared round its head.
##
## A pose is a set of joint positions (local space, front = +Z), see Poses.

const FINGERS := 3

var parts := {}        # region -> Array[MeshInstance3D]
var mats := {}         # region -> ShaderMaterial (per creature)
var web_mesh: MeshInstance3D
var eyes: Array = []
var pose: Dictionary = {}

var _chest: MeshInstance3D
var _belly: MeshInstance3D
var _ribs_l: Array = []
var _ribs_r: Array = []
var _spine: Array = []
var _neck: Array = []
var _skull: MeshInstance3D
var _jaw: MeshInstance3D
var _mouth: MeshInstance3D
var _arm: Array = [[], []]
var _leg: Array = [[], []]
var _fing: Array = [[], []]
var _cloak: Array = []


func _init() -> void:
	for region in ["torso", "spine", "head", "ribs", "web", "limbs", "hands"]:
		parts[region] = []
	_chest = _add("torso", _sphere())
	_belly = _add("torso", _sphere())
	for i in 3:
		_ribs_l.append(_add("torso", _cyl()))
		_ribs_r.append(_add("torso", _cyl()))
	for i in 3:
		_spine.append(_add("spine", _cyl()))
		_spine.append(_add("spine", _sphere()))  # a knuckle of vertebra at each joint
	for i in 2:
		_neck.append(_add("spine", _cyl()))
	_skull = _add("head", _sphere())
	_jaw = _add("head", _sphere())
	_mouth = MeshInstance3D.new()
	_mouth.mesh = _sphere().mesh
	_mouth.material_override = Props.mat("mouth")
	add_child(_mouth)
	for s in 2:
		for i in 3:  # upper arm, forearm, hand
			_arm[s].append(_add("limbs" if i < 2 else "hands", _cyl()))
		_arm[s].append(_add("limbs", _sphere()))  # elbow
		_arm[s].append(_add("limbs", _sphere()))  # wrist
		for f in FINGERS:
			_fing[s].append(_add("hands", _cyl()))
			_fing[s].append(_add("hands", _cyl()))
		for i in 3:  # thigh, shin, foot
			_leg[s].append(_add("limbs" if i < 2 else "hands", _cyl()))
		_leg[s].append(_add("limbs", _sphere()))  # knee
		_leg[s].append(_add("limbs", _sphere()))  # heel
	for i in 6:
		_cloak.append(_add("ribs", _cyl()))
	web_mesh = MeshInstance3D.new()
	# both sides are real faces; letting them cast shadows makes the back
	# face shadow the front one and the cloak goes black
	web_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(web_mesh)
	parts.web.append(web_mesh)
	for i in 3:
		var e := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.022
		s.height = 0.044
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
	c.radial_segments = 7
	c.rings = 1
	mi.mesh = c
	return mi


func _add(region: String, mi: MeshInstance3D) -> MeshInstance3D:
	add_child(mi)
	parts[region].append(mi)
	return mi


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

static func _seg(a: Vector3, b: Vector3, r: float, r2 := -1.0) -> Transform3D:
	var d := b - a
	var len := maxf(d.length(), 0.001)
	var y := d / len
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	var basis := Basis(x * r, y * len, z * (r if r2 < 0.0 else r2))
	return Transform3D(basis, (a + b) * 0.5)


static func _ball(c: Vector3, r: Vector3, basis := Basis.IDENTITY) -> Transform3D:
	return Transform3D(basis * Basis.from_scale(r), c)


## Basis with +Z along `fwd` and +Y as close to `up` as it can be.
static func _frame(fwd: Vector3, up: Vector3) -> Basis:
	var z := fwd.normalized()
	var x := up.cross(z)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)


## Apply a pose (see Poses).
func apply(p: Dictionary) -> void:
	pose = p
	var sp: Array = p.spine
	var pelvis: Vector3 = sp[0]
	var chest: Vector3 = sp[3]
	var up := (chest - pelvis).normalized()
	var fwd: Vector3 = p.chest_fwd
	var cb := _frame(fwd - up * fwd.dot(up), up)
	# ribcage hangs just below the top of the spine, slightly in front of it
	var cr: Vector3 = p.chest_r
	var cc: Vector3 = chest - up * cr.y * 0.75 + cb.z * cr.z * 0.45
	_chest.transform = _ball(cc, cr, cb)
	_belly.transform = _ball(pelvis + up * 0.06, p.belly_r, cb)
	# three ribs a side, standing out of the skin
	for i in 3:
		var y := cr.y * (0.45 - i * 0.4)
		for s in [-1.0, 1.0]:
			var a := cc + cb * Vector3(s * cr.x * 0.6, y, -cr.z * 0.6)
			var b := cc + cb * Vector3(s * cr.x * 0.95, y - cr.y * 0.15, cr.z * 0.55)
			var rib: MeshInstance3D = (_ribs_l if s < 0 else _ribs_r)[i]
			rib.transform = _seg(a, b, 0.011)
	for i in 3:
		_spine[i * 2].transform = _seg(sp[i], sp[i + 1], 0.04)
		_spine[i * 2 + 1].transform = _ball(sp[i + 1], Vector3.ONE * 0.05)
	var nk: Array = p.neck
	for i in 2:
		_neck[i].transform = _seg(nk[i], nk[i + 1], 0.03)
	# the head: a long narrow skull, face along head_dir
	var hb := _frame(p.head_dir, p.head_up)
	var hc: Vector3 = (nk[2] as Vector3) + hb.z * 0.05 + hb.y * 0.04
	_skull.transform = _ball(hc, Vector3(0.085, 0.11, 0.15), hb)
	var jaw: float = p.jaw
	var jb := hb * Basis(Vector3.RIGHT, deg_to_rad(8.0 + 50.0 * jaw))
	_jaw.transform = _ball(hc - hb.y * 0.07 + jb.z * 0.05, Vector3(0.062, 0.028, 0.13), jb)
	_mouth.transform = _ball(hc - hb.y * (0.04 + 0.05 * jaw) + hb.z * 0.06, Vector3(0.055, 0.02 + 0.05 * jaw, 0.08), hb)
	# three eyes, close together, high on the long face
	var eo := [Vector3(-0.042, 0.035, 0.13), Vector3(0.042, 0.035, 0.13), Vector3(0.0, 0.072, 0.12)]
	for i in 3:
		eyes[i].position = hc + hb * eo[i]
	for s in 2:
		_limb(_arm[s], p.arms[s], 0.038, 0.026)
		_fingers(s, p.arms[s], p.spread[s], p.curl[s])
		_limb(_leg[s], p.legs[s], 0.058, 0.034)
	var mo: Vector3 = p.cloak_o
	var tips := []
	for i in 6:
		var tip: Vector3 = mo + (p.cloak[i] as Vector3).normalized() * p.cloak_len
		tips.append(tip)
		_cloak[i].transform = _seg(mo, tip, 0.016)
	_build_web(mo, tips, p.web_sag)


## A chain [root, mid, end, tip]: two long bones with knuckles, then the
## hand or foot.
func _limb(m: Array, c: Array, r1: float, r2: float) -> void:
	m[0].transform = _seg(c[0], c[1], r1)
	m[1].transform = _seg(c[1], c[2], r2)
	m[2].transform = _seg(c[2], c[3], r2 * 0.8, r2 * 0.45)
	m[3].transform = _ball(c[1], Vector3.ONE * r1 * 1.35)
	m[4].transform = _ball(c[2], Vector3.ONE * r2 * 1.3)


## Three long fingers fanning out of the hand, each in two joints.
func _fingers(s: int, arm: Array, spread: float, curl: float) -> void:
	var wrist: Vector3 = arm[2]
	var tip: Vector3 = arm[3]
	var d := (tip - wrist).normalized()
	var side := d.cross(Vector3.UP)
	if side.length() < 0.1:
		side = d.cross(Vector3.FORWARD)
	side = side.normalized()
	var bend := side.cross(d).normalized()
	for f in FINGERS:
		var a := (f - 1) * spread * 0.45
		var dir := d.rotated(bend, a)
		var k := tip + dir * 0.13
		var dir2 := dir.rotated(side, curl * 1.2)
		var e := k + dir2 * 0.12
		_fing[s][f * 2].transform = _seg(tip, k, 0.011)
		_fing[s][f * 2 + 1].transform = _seg(k, e, 0.008)


## Skin stretched between neighbouring cloak ribs (an open fan), both sides.
func _build_web(root: Vector3, tips: Array, sag: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in tips.size() - 1:
		var a: Vector3 = tips[i]
		var b: Vector3 = tips[i + 1]
		var mid := ((a + b) * 0.5).lerp(root, sag)
		for tri in [[root, a, mid], [root, mid, b], [root, mid, a], [root, b, mid]]:
			var nrm: Vector3 = ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
			# Godot's front faces wind clockwise, so the normal points the other way
			for v in tri:
				st.set_normal(-nrm)
				st.add_vertex(v)
	web_mesh.mesh = st.commit()


# ------------------------------------------------------------ blending

const CHAINS := ["spine", "neck"]
const CHAIN_LISTS := ["arms", "legs"]
const DIR_LISTS := ["cloak"]
const DIRS := ["head_dir", "head_up", "chest_fwd"]


## Blend two poses (t = 0 gives a, 1 gives b) like a skeleton: chains keep
## their bone lengths and swing joint by joint. `stagger` maps a pose key to
## Vector2(start, end) inside 0..1 so parts can move in sequence.
static func blend(a: Dictionary, b: Dictionary, t: float, stagger := {}) -> Dictionary:
	var out := {}
	for k in a.keys():
		var tt := t
		if stagger.has(k):
			var w: Vector2 = stagger[k]
			tt = clampf((t - w.x) / maxf(w.y - w.x, 0.001), 0.0, 1.0)
		tt = smoothstep(0.0, 1.0, tt)
		if k in CHAINS:
			out[k] = _chain_blend(a[k], b[k], tt)
		elif k in CHAIN_LISTS:
			var ls := []
			for i in (a[k] as Array).size():
				ls.append(_chain_blend(a[k][i], b[k][i], tt))
			out[k] = ls
		elif k in DIR_LISTS:
			var rs := []
			for i in (a[k] as Array).size():
				rs.append(swing((a[k][i] as Vector3).normalized(), (b[k][i] as Vector3).normalized(), tt))
			out[k] = rs
		elif k in DIRS:
			out[k] = swing((a[k] as Vector3).normalized(), (b[k] as Vector3).normalized(), tt)
		else:
			out[k] = _lerp_any(a[k], b[k], tt)
	return out


## Old name, same thing.
static func blend_bones(a: Dictionary, b: Dictionary, t: float, stagger := {}) -> Dictionary:
	return blend(a, b, t, stagger)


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
