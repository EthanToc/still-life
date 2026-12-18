class_name CreatureBody
extends Node3D
## The sitter's one fixed body: tall, gaunt and two-legged. It never changes
## size. It only bends its joints, spreads or furls the cloak of skin on its
## back, and recolours its hide.
##
##   legs     thigh, shin and a long foot, knees that bend the wrong amount
##   torso    a narrow ribcage with the ribs showing, and a small pelvis
##   spine    three segments, then a long two-part neck
##   head     a narrow skull, a jaw that can hang open, two milky eyes
##   arms     too long: the hands hang at its knees, three long fingers each
##   cloak    six long ribs off its shoulder blades with skin webbed between
##            them. Folded, it hangs down its back. Spread, it's a coat, a
##            bush, or pulled right over itself as a sheet (see `sheet`).
##   frill    a ring of quills round the back of its skull with skin between.
##            Laid back along the neck it's a mane; flared forward it's a
##            lamp shade; flared flat it's a threat display.
##   spines   eight quills down its back that lie flat and rise in a ripple:
##            hackles when it's angry, fronds when it's a plant.
##   bladders five sacs it can blow up (belly, back, throat, both forearms):
##            the plant's pot, the armchair's seat, arms and backrest.
##
## A pose is a set of joint positions (local space, front = +Z), see Poses.

const FINGERS := 5

var parts := {}        # region -> Array[MeshInstance3D]
var mats := {}         # region -> ShaderMaterial (per creature)
var web_mesh: MeshInstance3D
var eyes: Array = []
## For eyeshine (the visuals side reads these): true while its eyes are
## open and on you (true form: watching, prowling, chasing); false folded
## into a disguise. eye_points() gives where the two eyes are, in world space.
var eyes_open := true   # mimic.gd / the viewer shut them for disguises
## Eyeshine needs the eyes uncovered (head not under cloth) and facing you.
var eyes_covered := false
var eye_fwd := Vector3.FORWARD   # where its head faces, world space
const COVERED := ["dust_sheet", "sheet", "hay", "burlap", "tablecloth"]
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
var _hand_web: Array = []
var _fpts: Array = [[], []]  # per hand: each finger's joints
var _rim: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _grip: Array = [Vector3.ZERO, Vector3.ZERO]
var _mane: Array = []
var _quills: Array = []
var _sacs: Array = []
var mane_mesh: MeshInstance3D
var sheet_mesh: MeshInstance3D
## The lantern organ: the throat bladder can light up from inside, a warm
## glow through stretched skin, a little too orange, swelling and fading
## with its breathing. A real light in the scene (pose key `glow` 0..1,
## `glow_pulse` 0 = held steady, 1 = breathing).
var glow_light: OmniLight3D
var _glow_mat: StandardMaterial3D
var _shade_mat: StandardMaterial3D
var _glow_t := 0.0
var glow_clock := -1.0  # dev: >= 0 drives the breathing instead of real time
const GLOW_SAC := 2
const GLOW_COLOR := Color(1.0, 0.56, 0.24)
const GLOW_BREATH := 4.6  # seconds per breath
# the sculpted body (art/creature, built by tools/blender/build_creature.py):
# one skinned mesh whose skeleton follows the pose. The primitives it
# replaces stay as the pose's bones but are hidden; the organs (cloak web,
# hand webs, frill, quills, bladders, sheet) are still built here.
const BODY_GLB := "res://art/creature/creature_body.glb"
const RIG_JSON := "res://art/creature/rig.json"
var _skel: Skeleton3D
var _sculpt: Node3D
var _sculpt_meshes: Array = []
var _bones: Array = []       # parent first: {i, name, parent, h0, len0, dir0, f0, rest}
var _rel := Transform3D.IDENTITY   # skeleton space -> body space
var _old: Array = []         # the primitives the sculpt replaces
var _arm_ch: Array = [[], []]
var _rib_pts: Array = []

const MANE := 9
const QUILLS := 8
const SACS := 5   # belly, back, throat, left forearm, right forearm
const SHEET_N := Vector2i(22, 20)


func _init() -> void:
	add_to_group("creature_bodies")
	for region in ["torso", "spine", "head", "ribs", "web", "limbs", "hands", "mane", "quills", "sacs", "sheet"]:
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
			_arm[s].append(_add("limbs" if i < 2 else "hands", _taper()))
		_arm[s].append(_add("limbs", _sphere()))  # elbow
		_arm[s].append(_add("limbs", _sphere()))  # wrist
		for f in FINGERS:
			_fing[s].append(_add("hands", _taper()))
			_fing[s].append(_add("hands", _taper()))
			_fing[s].append(_add("hands", _taper()))
		for i in 3:  # thigh, shin, foot
			_leg[s].append(_add("limbs" if i < 2 else "hands", _taper()))
		_leg[s].append(_add("limbs", _sphere()))  # knee
		_leg[s].append(_add("limbs", _sphere()))  # heel
	for i in 6:
		_cloak.append(_add("ribs", _taper()))
		_cloak.append(_add("ribs", _taper()))
	for s in 2:
		var hw := MeshInstance3D.new()
		hw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(hw)
		parts.hands.append(hw)
		_hand_web.append(hw)
	web_mesh = MeshInstance3D.new()
	# both sides are real faces; letting them cast shadows makes the back
	# face shadow the front one and the cloak goes black
	web_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(web_mesh)
	parts.web.append(web_mesh)
	for i in MANE:
		_mane.append(_add("mane", _cone()))
	mane_mesh = MeshInstance3D.new()
	mane_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mane_mesh)
	parts.mane.append(mane_mesh)
	for i in QUILLS:
		_quills.append(_add("quills", _cone()))
	for i in SACS:
		_sacs.append(_add("sacs", _sphere()))
	_sac_mesh(0.0)
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_mat.albedo_color = Color.BLACK
	_shade_mat = _glow_mat.duplicate()
	glow_light = OmniLight3D.new()
	glow_light.light_color = GLOW_COLOR
	glow_light.omni_range = 5.0
	glow_light.omni_attenuation = 1.6
	glow_light.shadow_enabled = true
	glow_light.light_energy = 0.0
	glow_light.visible = false
	add_child(glow_light)
	sheet_mesh = MeshInstance3D.new()
	add_child(sheet_mesh)
	parts.sheet.append(sheet_mesh)
	for i in 2:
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
	_setup_sculpt()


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


## A limb bone: thick at the joint it grows from, wasted toward the next.
func _taper() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.55
	c.bottom_radius = 1.0
	c.height = 1.0
	c.radial_segments = 7
	c.rings = 2
	mi.mesh = c
	return mi


func _cone() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.15
	c.bottom_radius = 1.0
	c.height = 1.0
	c.radial_segments = 5
	c.rings = 1
	mi.mesh = c
	return mi


func _add(region: String, mi: MeshInstance3D) -> MeshInstance3D:
	add_child(mi)
	parts[region].append(mi)
	return mi


## The organs take the material of the part they grow from unless a skin
## names them.
const SKIN_FALLBACK := {"mane": "head", "quills": "ribs", "sacs": "torso", "sheet": "web"}


## Material set for a disguise: each region copies one household material.
func set_skin(region_mats: Dictionary) -> void:
	# a head wrapped in cloth can't see out, so its eyes can't shine
	eyes_covered = region_mats.get("head", "") in COVERED
	mats.clear()
	for region in parts.keys():
		var name: String = region_mats.get(region, region_mats.get(SKIN_FALLBACK.get(region, ""), "flesh"))
		var m := Props.new_mat(name)
		m.set_shader_parameter("is_mimic", 1.0)
		m.set_shader_parameter("texel_size", 0.04)
		mats[region] = m
		for mi in parts[region]:
			mi.material_override = m
	# the sculpt's surfaces are named for their region (creature_torso ...)
	for mi in _sculpt_meshes:
		for k in mi.mesh.get_surface_count():
			var sm: Material = mi.mesh.surface_get_material(k)
			var r := (sm.resource_name if sm else "").trim_prefix("creature_")
			if parts.has(r):
				# its own copy: the organs of that region have no modelled
				# positions to pin their texture to
				if not mats.has("sculpt_" + r):
					var m: ShaderMaterial = mats[r].duplicate()
					m.set_shader_parameter("sculpt", 1.0)
					mats["sculpt_" + r] = m
				mi.set_surface_override_material(k, mats["sculpt_" + r])
			elif r == "mouth":
				mi.set_surface_override_material(k, Props.mat("mouth"))
			else:  # eyes and teeth
				mi.set_surface_override_material(k, Props.mat("eye"))


# ------------------------------------------------------------ disguise shadows
## Folded into a disguise, its real body would throw spiky rib and limb
## shadows up the walls and give it away (Ethan, 2026-12-07). So while it's
## disguised the body casts none, and a plain shadow stand-in shaped like
## the thing it's pretending to be casts them instead. Its own glow lights
## through the stand-in like a bulb in a shade. The one wrong detail a sharp
## eye might catch: a single long finger still throws its shadow.
var disguise := ""
var _shadow_proxy: Node3D


func set_disguise(kind: String) -> void:
	if kind == disguise:
		return
	disguise = kind
	if _shadow_proxy != null:
		_shadow_proxy.queue_free()
		_shadow_proxy = null
	var on := kind == ""
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stack: Array = get_children()
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and n != web_mesh and n != mane_mesh and not (n in _hand_web):
			(n as MeshInstance3D).cast_shadow = mode
		stack.append_array(n.get_children())
	if on:
		return
	# the tell: one finger of the right hand
	var tell: MeshInstance3D = _fing[1][_fing[1].size() - 1]
	tell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_shadow_proxy = _make_proxy(kind)
	if _shadow_proxy != null:
		add_child(_shadow_proxy)


static func _shadow_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	parent.add_child(mi)


static func _cyl_m(rt: float, rb: float, h: float, caps := true) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = 12
	c.cap_top = caps
	c.cap_bottom = caps
	return c


static func _box_m(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _ball_m(r: Vector3) -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = r.x
	sm.height = r.y * 2.0
	return sm


## Stand-in shapes, in the pose's space (front = +Z).
func _make_proxy(kind: String) -> Node3D:
	var n := Node3D.new()
	n.name = "ShadowProxy"
	var model := "lamp" if kind == "lamp_lit" else kind
	if model in PROXY_SCALE:
		# the real thing's own mesh: its shadow is exactly the real one's
		n.add_child(Props.model_shadow(model))
	else:
		_shadow_shapes(n, kind)
	if n.get_child_count() == 0:
		# wall light, lure, hiding: nothing it pretends to be throws much
		n.free()
		return null
	# inside its own skin, so the stand-in never shades the surface you
	# actually see: a real mesh is pulled in narrower than it is tall (its
	# shadow on a wall keeps its height and outline), the plain shapes all
	# round (low, soft things most of all)
	n.scale = PROXY_SCALE.get(model, Vector3.ONE * 0.8)
	# but a lamp's shade stays full size: the fake's frill is the real
	# shade's own shape (Poses.lamp), and is shaded by it as the real shade
	# shades itself, dark under the brim
	var shade := n.find_child("shade", true, false) as Node3D
	if shade != null:
		shade.scale = Vector3.ONE / n.scale
	return n


const PROXY_SCALE := {"lamp": Vector3(0.7, 0.94, 0.7), "plant": Vector3(0.75, 0.92, 0.75),
	"coat_rack": Vector3(0.6, 0.94, 0.6), "scarecrow": Vector3(0.85, 0.94, 0.6)}


## Plain stand-in shapes for the disguises with no modelled mesh, and for
## the armchair: pulled in toward its middle, the real one's backrest would
## come forward through the seat and shade it, and a covered chair throws a
## low blob anyway.
static func _shadow_shapes(n: Node3D, kind: String) -> void:
	match kind:
		"armchair":
			_shadow_mesh(n, _box_m(Vector3(0.82, 0.44, 0.76)), Vector3(0, 0.22, 0.02))
			_shadow_mesh(n, _box_m(Vector3(0.82, 0.62, 0.2)), Vector3(0, 0.72, -0.31))
		"laundry":
			_shadow_mesh(n, _ball_m(Vector3(0.42, 0.22, 0.42)), Vector3(0, 0.16, 0))
		"hay_bale":
			_shadow_mesh(n, _box_m(Vector3(0.9, 0.42, 0.5)), Vector3(0, 0.21, 0))
		"feed_sack":
			_shadow_mesh(n, _ball_m(Vector3(0.3, 0.38, 0.3)), Vector3(0, 0.36, 0))
		"covered_table":
			_shadow_mesh(n, _box_m(Vector3(0.7, 0.04, 0.55)), Vector3(0, 0.68, 0))
		"tarp":
			_shadow_mesh(n, _ball_m(Vector3(0.7, 0.3, 0.4)), Vector3(-0.08, 0.2, 0))
			_shadow_mesh(n, _cyl_m(0.38, 0.42, 0.66), Vector3(0, 0.34, 0))


func eye_points() -> Array:
	var out := []
	for e in eyes:
		out.append((e as Node3D).global_position)
	return out


func all_mats() -> Array:
	return mats.values()


# ------------------------------------------------------------ the sculpt

func _setup_sculpt() -> void:
	if not ResourceLoader.exists(BODY_GLB) or not FileAccess.file_exists(RIG_JSON):
		return
	var info = JSON.parse_string(FileAccess.get_file_as_string(RIG_JSON))
	_sculpt = (load(BODY_GLB) as PackedScene).instantiate()
	add_child(_sculpt)
	var stack: Array = [_sculpt]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			_skel = n
		elif n is MeshInstance3D:
			_sculpt_meshes.append(n)
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		stack.append_array(n.get_children())
	if _skel == null:
		_sculpt.queue_free()
		return
	# Godot 4.7's glTF import leaves the meshes' skeleton path empty, and an
	# unbound mesh draws in its modelling pose whatever the bones do: bind
	# every mesh to the skeleton by hand.
	for mi in _sculpt_meshes:
		(mi as MeshInstance3D).skeleton = (mi as MeshInstance3D).get_path_to(_skel)
	var n: Node = _skel
	while n != self:
		_rel = (n as Node3D).transform * _rel
		n = n.get_parent()
	# where each bone sits in the pose the mesh was modelled in
	var rest: Dictionary = _vec(info.rest)
	var arms := [rest.arms[0], rest.arms[1]]
	var fp := [finger_points(0, arms[0], rest.spread[0], rest.curl[0]),
		finger_points(1, arms[1], rest.spread[1], rest.curl[1])]
	var pts := bone_points(rest, arms, fp, rib_points(rest))
	var depth := {}
	var order := []
	for i in _skel.get_bone_count():
		var d := 0
		var q := _skel.get_bone_parent(i)
		while q >= 0:
			d += 1
			q = _skel.get_bone_parent(q)
		order.append([d, i])
	order.sort()
	for e in order:
		var i: int = e[1]
		var nm := _skel.get_bone_name(i).replace("_R", ".R").replace("_L", ".L")
		if not pts.has(nm):
			continue
		var h: Vector3 = pts[nm][0]
		var t: Vector3 = pts[nm][1]
		_bones.append({"i": i, "name": nm, "parent": _skel.get_bone_parent(i), "h0": h,
			"len0": maxf(h.distance_to(t), 0.001), "dir0": (t - h).normalized(),
			"f0": _bone_frame(nm, rest, h, t), "rest": _rel * _skel.get_bone_global_rest(i)})
	for mi in [_chest, _belly, _skull, _jaw, _mouth] + _ribs_l + _ribs_r + _spine + _neck + _cloak + eyes:
		_old.append(mi)
	for s in 2:
		_old.append_array(_arm[s] + _fing[s] + _leg[s])


## Bones whose whole frame the pose gives (the rest only swing from their
## parent toward where they point now).
func _bone_frame(nm: String, p: Dictionary, h: Vector3, t: Vector3) -> Basis:
	if nm == "spine_0":
		var up := (t - h).normalized()
		var fwd: Vector3 = p.chest_fwd
		return _frame(fwd - up * fwd.dot(up), up)
	if nm == "head":
		return head_frames(p)[1]
	if nm == "jaw":
		return head_frames(p)[2]
	return Basis()


## Moves the skeleton so every bone lies along the pose's joints: each bone
## turns as its parent did, then swings onto its new direction; the bones
## that change length (collarbones, hips, back ribs) stretch along themselves.
func _drive_sculpt(pts: Dictionary, p: Dictionary) -> void:
	var rel_inv := _rel.affine_inverse()
	var rot := {}
	var glob := {}   # skeleton space (the skeleton's own global poses update late)
	for b in _bones:
		var h: Vector3 = pts[b.name][0]
		var t: Vector3 = pts[b.name][1]
		var r: Basis
		var f0: Basis = b.f0
		if f0 != Basis():
			r = _bone_frame(b.name, p, h, t) * f0.transposed()
		else:
			var pr: Basis = rot.get(b.parent, Basis())
			var d0: Vector3 = (pr * b.dir0).normalized()
			var d := (t - h).normalized()
			r = _arc(d0, d) * pr
		rot[b.i] = r
		var k: float = h.distance_to(t) / b.len0 - 1.0
		var u: Vector3 = b.dir0
		var m := r * Basis(Vector3.RIGHT + u * u.x * k, Vector3.UP + u * u.y * k, Vector3.BACK + u * u.z * k)
		var g: Transform3D = rel_inv * Transform3D(m, h - m * (b.h0 as Vector3)) * (b.rest as Transform3D)
		glob[b.i] = g
		var pg: Transform3D = glob.get(b.parent, Transform3D()) if b.parent >= 0 else Transform3D()
		_skel.set_bone_pose(b.i, pg.affine_inverse() * g)


## The shortest turn taking unit vector a onto b.
static func _arc(a: Vector3, b: Vector3) -> Basis:
	var axis := a.cross(b)
	var s := axis.length()
	if s < 1e-5:
		if a.dot(b) > 0.0:
			return Basis()
		axis = a.cross(Vector3.UP) if absf(a.y) < 0.9 else a.cross(Vector3.RIGHT)
		return Basis(axis.normalized(), PI)
	return Basis(axis / s, atan2(s, a.dot(b)))


## Skull centre, its frame and the jaw's frame, as the pose places them.
static func head_frames(p: Dictionary) -> Array:
	var hb := _frame(p.head_dir, p.head_up)
	var hc: Vector3 = (p.neck[2] as Vector3) + hb.z * 0.05 + hb.y * 0.04
	var jb := hb * Basis(Vector3.RIGHT, deg_to_rad(8.0 + 50.0 * float(p.get("jaw", 0.0))))
	return [hc, hb, jb]


## Root, middle and tip of each back rib before anything holds them.
static func rib_points(p: Dictionary) -> Array:
	var mo: Vector3 = p.cloak_o
	var curl: float = p.get("rib_curl", 0.0)
	var cf: Vector3 = _frame(p.chest_fwd, Vector3.UP).z
	var out := []
	for i in 6:
		var d := (p.cloak[i] as Vector3).normalized()
		var mid: Vector3 = mo + d * p.cloak_len * 0.6
		var hook := (d + (cf - d * d.dot(cf)) * curl * 1.4 + Vector3.DOWN * curl * 0.5).normalized()
		out.append([mo, mid, mid + hook * p.cloak_len * 0.45])
	return out


## Head and tail of every bone of the sculpt's skeleton (names as
## tools/blender/build_creature.py bone_list gives them).
static func bone_points(p: Dictionary, arms: Array, fpts: Array, ribs: Array) -> Dictionary:
	var sp: Array = p.spine
	var nk: Array = p.neck
	var hf := head_frames(p)
	var hb: Basis = hf[1]
	var jb: Basis = hf[2]
	var hinge: Vector3 = (hf[0] as Vector3) - hb.y * 0.07
	var out := {}
	for i in 3:
		out["spine_%d" % i] = [sp[i], sp[i + 1]]
	for i in 2:
		out["neck_%d" % i] = [nk[i], nk[i + 1]]
	out["head"] = [nk[2], (nk[2] as Vector3) + hb.z * 0.22]
	out["jaw"] = [hinge, hinge + jb.z * 0.16]
	for s in 2:
		var sfx := ".R" if s == 0 else ".L"
		var a: Array = arms[s]
		var g: Array = p.legs[s]
		out["clavicle" + sfx] = [sp[3], a[0]]
		out["upperarm" + sfx] = [a[0], a[1]]
		out["forearm" + sfx] = [a[1], a[2]]
		out["hand" + sfx] = [a[2], a[3]]
		for f in FINGERS:
			for k in 3:
				out["finger_%d_%d%s" % [f, k, sfx]] = [fpts[s][f][k], fpts[s][f][k + 1]]
		out["hip" + sfx] = [sp[0], g[0]]
		out["thigh" + sfx] = [g[0], g[1]]
		out["shin" + sfx] = [g[1], g[2]]
		out["foot" + sfx] = [g[2], g[3]]
	for i in ribs.size():
		out["rib_%d_0" % i] = [ribs[i][0], ribs[i][1]]
		out["rib_%d_1" % i] = [ribs[i][1], ribs[i][2]]
	return out


## JSON arrays of three numbers back to Vector3.
static func _vec(v):
	if v is Array and v.size() == 3 and v.all(func(x): return x is float or x is int):
		return Vector3(v[0], v[1], v[2])
	if v is Array:
		return v.map(func(x): return _vec(x))
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _vec(v[k])
		return d
	return v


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
	var hf := head_frames(p)
	var hc: Vector3 = hf[0]
	var hb: Basis = hf[1]
	var jb: Basis = hf[2]
	var jaw: float = p.jaw
	_skull.transform = _ball(hc, Vector3(0.085, 0.11, 0.15), hb)
	_jaw.transform = _ball(hc - hb.y * 0.07 + jb.z * 0.05, Vector3(0.062, 0.028, 0.13), jb)
	_mouth.transform = _ball(hc - hb.y * (0.04 + 0.05 * jaw) + hb.z * 0.06, Vector3(0.055, 0.02 + 0.05 * jaw, 0.08), hb)
	# two eyes, close together, high on the long face
	var eo := [Vector3(-0.042, 0.035, 0.13), Vector3(0.042, 0.035, 0.13)]
	for i in 2:
		eyes[i].position = hc + hb * eo[i]
	if is_inside_tree():
		eye_fwd = (global_transform.basis * hb.z).normalized()
	for s in 2:
		_arm_ch[s] = p.arms[s]
		_limb(_arm[s], p.arms[s], 0.042, 0.03)
		_fingers(s, p.arms[s], p.spread[s], p.curl[s])
		_limb(_leg[s], p.legs[s], 0.062, 0.036)
	for s in 2:
		_build_hand_web(s, p.get("hand_web", [0.0, 0.0])[s])
	# bladders and the sheet first: while it pulls the skin over itself the
	# ribs and hands hold the sheet's edge (see _place_sheet)
	_place_sacs(cb, p)
	_place_sheet(p)
	var pull := _pull_weight(p)
	if pull > 0.0:
		for s in 2:
			var sh: Vector3 = p.arms[s][0]
			var side := -1.0 if s == 0 else 1.0
			var g: Vector3 = _grip[s]
			var out := Vector3(g.x - sh.x, 0.0, g.z - sh.z).normalized()
			var held := Poses.arm(sh, g, Vector3(side * 0.6, 1.0, 0.0), out + Vector3.DOWN * 0.8)
			var ch := _chain_blend(p.arms[s], held, pull)
			_arm_ch[s] = ch
			_limb(_arm[s], ch, 0.042, 0.03)
			_fingers(s, ch, lerpf(p.spread[s], 0.9, pull), lerpf(p.curl[s], 0.9, pull))
			_build_hand_web(s, lerpf(p.get("hand_web", [0.0, 0.0])[s], 0.0, pull))
	# the mantle: six long grafted ribs off the shoulder blades, each in two
	# lengths that hook over at the end. Skin only reaches `web_reach` of
	# the way up them; past that they're bare, flayed spines.
	var mo: Vector3 = p.cloak_o
	var tips := []
	_rib_pts = rib_points(p)
	for i in 6:
		var mid: Vector3 = _rib_pts[i][1]
		var tip: Vector3 = _rib_pts[i][2]
		if pull > 0.0:
			# the rib reaches out over its body and holds the sheet's edge
			var rim: Vector3 = _rim[i]
			mid = mid.lerp(mo.lerp(rim, 0.5) + Vector3.UP * 0.14, pull)
			tip = tip.lerp(rim, pull)
		tips.append(tip)
		_rib_pts[i] = [mo, mid, tip]
		_cloak[i * 2].transform = _seg(mo, mid, 0.026)
		_cloak[i * 2 + 1].transform = _seg(mid, tip, 0.014)
	var reach: float = p.get("web_reach", 1.0)
	var wt := []
	for i in 6:
		var mid: Vector3 = (_cloak[i * 2] as MeshInstance3D).transform.origin * 2.0 - mo
		var tip: Vector3 = tips[i]
		wt.append(mo.lerp(mid, minf(reach / 0.6, 1.0)) if reach <= 0.6 else mid.lerp(tip, (reach - 0.6) / 0.4))
	_build_web(mo, wt, p.web_sag, p.get("web_mask", [1.0, 1.0, 1.0, 1.0, 1.0]))
	_place_mane(hc, hb, p)
	_place_quills(cb, p)
	# once the skin is pulled right over, nothing underneath shows through
	# (no finger or knee poking out of the cloth)
	var under: bool = p.sheet > 0.92
	for region in parts.keys():
		if region == "sheet":
			continue
		for mi in parts[region]:
			if mi == web_mesh or (mi in _hand_web):
				continue
			mi.visible = not under
	if under:
		web_mesh.visible = false
		for hw in _hand_web:
			hw.visible = false
	for e in eyes:
		e.visible = not under
	_mouth.visible = not under
	if _skel != null:
		for mi in _old:
			mi.visible = false
		_sculpt.visible = not under
		_drive_sculpt(bone_points(p, _arm_ch, _fpts, _rib_pts), p)


# ------------------------------------------------------------ organs

## The frill: quills on a ring round the back of the skull. `mane` 0 lays
## them back down the neck, 1 flares them round the face to `mane_ang`
## from the face direction (small = a lamp shade, ~1.5 = a ruff). They
## open one after another from the crown, so it reads as a muscle working.
func _place_mane(hc: Vector3, hb: Basis, p: Dictionary) -> void:
	var m: float = p.mane
	var ang: float = p.mane_ang
	var ln: float = p.mane_len
	var ringc := hc - hb.z * 0.05 + hb.y * 0.02
	var roots := []
	var tips := []
	for i in MANE:
		var a := TAU * i / MANE + PI * 0.5
		var radial := (hb.x * cos(a) + hb.y * sin(a)).normalized()
		var root := ringc + radial * 0.12
		var folded := (-hb.z + radial * 0.22).normalized()
		var flared := (hb.z * cos(ang) + radial * sin(ang)).normalized()
		# crown first, chin last
		var order := (1.0 - sin(a)) * 0.5
		var mi := clampf(minf(m * 1.6 - order * 0.6, m), 0.0, 1.4)
		var d := swing(folded, flared, mi)
		var l := ln * lerpf(0.55, 1.0, minf(mi, 1.0))
		roots.append(root)
		tips.append(root + d * l)
		_mane[i].transform = _seg(root, root + d * l, 0.012)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in MANE:
		var j := (i + 1) % MANE
		var a0: Vector3 = roots[i]
		var a1: Vector3 = roots[j]
		var b0: Vector3 = tips[i]
		var b1: Vector3 = tips[j]
		# skin hangs a little slack between quills
		var mid := (b0 + b1) * 0.5
		mid = mid.lerp((a0 + a1) * 0.5, 0.12)
		for tri in [[a0, b0, mid], [a0, mid, a1], [a1, mid, b1]]:
			var nrm: Vector3 = ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
			for v in tri:
				st.set_normal(-nrm)
				st.add_vertex(v)
			for k in [0, 2, 1]:
				st.set_normal(nrm)
				st.add_vertex(tri[k])
	mane_mesh.mesh = st.commit()


## Spines down the back, pelvis to neck. `quills` raises them in a ripple
## from the base up. Erect, they stand out of the back tipped by
## `quill_up` (0 straight back, 1 straight up) and fanned left and right
## by `quill_fan`.
func _place_quills(cb: Basis, p: Dictionary) -> void:
	var chain: Array = (p.spine as Array) + [p.neck[1]]
	var down := ((chain[0] as Vector3) - (chain[3] as Vector3)).normalized()
	var q: float = p.quills
	for i in QUILLS:
		var f := float(i) / (QUILLS - 1) * (chain.size() - 1)
		var k := mini(int(f), chain.size() - 2)
		var at: Vector3 = (chain[k] as Vector3).lerp(chain[k + 1], f - k)
		var root := at - cb.z * 0.05
		var side := -1.0 if i % 2 == 0 else 1.0
		var rest := (down * 0.9 - cb.z * 0.25 + cb.x * side * 0.1).normalized()
		var up: float = p.quill_up
		var erect: Vector3 = (-cb.z * (1.0 - up) + cb.y * up + cb.x * side * p.quill_fan).normalized()
		var qi := clampf(minf(q * 1.7 - float(i) / QUILLS * 0.7, q), 0.0, 1.4)
		var l: float = float(p.quill_len) * (0.55 + 0.45 * sin(PI * (i + 1) / (QUILLS + 1)))
		l *= lerpf(0.45, 1.0, minf(qi, 1.0))
		_quills[i].transform = _seg(root, root + swing(rest, erect, qi) * l, 0.014)


## The bladders, each hung off a bone, offset by `sac_off[i]` (rig space)
## and blown up to radii `sac_r[i]`.
static func sac_anchor(p: Dictionary, i: int) -> Vector3:
	match i:
		0: return p.spine[0]
		1: return p.spine[3]
		2: return p.neck[1]
	var arm: Array = p.arms[i - 3]
	return ((arm[1] as Vector3) + arm[2]) * 0.5


func _sac_centres(p: Dictionary) -> Array:
	var off: Array = p.sac_off
	var c := []
	for i in SACS:
		c.append(sac_anchor(p, i) + off[i])
	return c


var _sac_box := -1.0


## Blown-up bladders are taut: rounder than a ball at the sides, flatter
## on top. `box` 0 = round in plan (a pot), 1 = square in plan (a cushion).
func _sac_mesh(box: float) -> void:
	if absf(box - _sac_box) < 0.02:
		return
	_sac_box = box
	var eh := lerpf(2.4, 5.0, box)  # in plan
	var ev := lerpf(2.0, 4.0, box)  # top to bottom: round till it squares off
	var nu := 14
	var nv := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for j in nv + 1:
		var row := []
		var v := lerpf(-PI * 0.5, PI * 0.5, float(j) / nv)
		for i in nu + 1:
			var u := TAU * i / nu
			var cv := _sgnpow(cos(v), 2.0 / ev)
			row.append(Vector3(cv * _sgnpow(cos(u), 2.0 / eh), _sgnpow(sin(v), 2.0 / ev), cv * _sgnpow(sin(u), 2.0 / eh)))
		pts.append(row)
	for j in nv:
		for i in nu:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][i + 1]
			var c: Vector3 = pts[j + 1][i]
			var d: Vector3 = pts[j + 1][i + 1]
			for tri in [[a, b, c], [b, d, c]]:
				for q in tri:
					st.set_normal((q as Vector3).normalized())
					st.add_vertex(q)
	var mesh := st.commit()
	for m in _sacs:
		m.mesh = mesh


static func _sgnpow(x: float, e: float) -> float:
	return signf(x) * pow(absf(x), e)


func _place_sacs(cb: Basis, p: Dictionary) -> void:
	_sac_mesh(p.sac_box)
	var c := _sac_centres(p)
	for i in SACS:
		var r: Vector3 = p.sac_r[i]
		r = Vector3(maxf(r.x, 0.012), maxf(r.y, 0.012), maxf(r.z, 0.012))
		_sacs[i].transform = _ball(c[i], r)
	_place_glow(c[GLOW_SAC], p)


func _place_glow(at: Vector3, p: Dictionary) -> void:
	var g: float = p.get("glow", 0.0)
	var lit := g > 0.005
	glow_light.visible = lit
	var sac: MeshInstance3D = _sacs[GLOW_SAC]
	sac.material_overlay = _glow_mat if lit else null
	# a frill spread round it is a lampshade with the light coming through
	var shade: bool = lit and p.get("mane", 0.0) > 0.3
	mane_mesh.material_overlay = _shade_mat if shade else null
	# the light sits in the bladder; the bladder itself must not shade it
	# (and disguised, nothing of the body throws a shadow at all)
	sac.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if (lit or disguise != "") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not lit:
		return
	glow_light.position = at
	var k := g * glow_level(p.get("glow_pulse", 1.0))
	glow_light.light_energy = 1.7 * k
	_glow_mat.albedo_color = GLOW_COLOR * (0.85 * k)
	_shade_mat.albedo_color = GLOW_COLOR * (0.3 * k)


## 1 at the top of a breath; the low point is the tell.
func glow_level(pulse: float) -> float:
	var b := 0.5 + 0.5 * sin(_glow_t * TAU / GLOW_BREATH)
	return lerpf(1.0, 0.62 + 0.38 * b * b, clampf(pulse, 0.0, 1.0))


func _process(dt: float) -> void:
	if glow_light.visible and not pose.is_empty():
		_glow_t = glow_clock if glow_clock >= 0.0 else _glow_t + dt
		var k: float = pose.get("glow", 0.0) * glow_level(pose.get("glow_pulse", 1.0))
		glow_light.light_energy = 1.7 * k
		_glow_mat.albedo_color = GLOW_COLOR * (0.85 * k)
		_shade_mat.albedo_color = GLOW_COLOR * (0.3 * k)


## Pulls the cloak's skin over everything as a sheet: a grid over
## `sheet_box` that settles onto whatever is under it (the bladders mostly)
## and falls to the floor at the edges. `sheet` 0..1 unrolls it out of
## the cloak root.
func _place_sheet(p: Dictionary) -> void:
	var s: float = p.sheet
	sheet_mesh.visible = s > 0.01
	web_mesh.visible = s < 0.85
	for r in _cloak:
		r.visible = s < 0.85
	if s <= 0.01:
		return
	var box: Array = p.sheet_box
	var lo: Vector3 = box[0]
	var hi: Vector3 = box[1]
	var nx := SHEET_N.x
	var nz := SHEET_N.y
	var cell := (hi.x - lo.x) / (nx - 1)
	# what's under the sheet: blown-up sacs as soft boxes, the rest as balls
	var sacs := _sac_centres(p)
	var balls := [_chest.transform, _belly.transform, _skull.transform]
	for s2 in 2:
		balls.append(_arm[s2][3].transform)
		balls.append(_leg[s2][3].transform)
	var h := PackedFloat32Array()
	h.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			var x := lerpf(lo.x, hi.x, float(ix) / (nx - 1))
			var z := lerpf(lo.z, hi.z, float(iz) / (nz - 1))
			var top := 0.0
			for i in SACS:
				var c: Vector3 = sacs[i]
				var r: Vector3 = p.sac_r[i]
				if r.x < 0.03:
					continue
				var u := absf(x - c.x) / r.x
				var v := absf(z - c.z) / r.z
				var k := 1.0 - pow(u, 4.0) - pow(v, 4.0)
				if k > 0.0:
					top = maxf(top, c.y + r.y * pow(k, 0.25))
			for t: Transform3D in balls:
				var inv := t.affine_inverse()
				var o := inv * Vector3(x, 0, z)
				var d := inv.basis * Vector3.UP
				var a := d.dot(d)
				var b := 2.0 * o.dot(d)
				var cc := o.dot(o) - 1.0
				var disc := b * b - 4.0 * a * cc
				if disc > 0.0:
					top = maxf(top, (-b + sqrt(disc)) / (2.0 * a))
			if ix == 0 or iz == 0 or ix == nx - 1 or iz == nz - 1:
				top = 0.012
			h[iz * nx + ix] = top + 0.02
	# cloth tents between high points and falls steeply off the edges
	var drop := cell * float(p.get("sheet_drop", 2.2))
	for it in 5:
		for iz in range(1, nz - 1):
			for ix in range(1, nx - 1):
				var m := maxf(maxf(h[iz * nx + ix - 1], h[iz * nx + ix + 1]), maxf(h[(iz - 1) * nx + ix], h[(iz + 1) * nx + ix]))
				h[iz * nx + ix] = maxf(h[iz * nx + ix], m - drop)
	# The skin is pulled out from the root of the mantle over its own body:
	# what's been reached lies on the shape underneath, the rest is bunched
	# up along the edge being pulled, held a little up off the body by the
	# ribs and the hands, until it comes down over the sides to the floor.
	var root: Vector3 = p.cloak_o
	var r2 := Vector2(root.x, root.z)
	var e := smoothstep(0.0, 1.0, s)
	var rmax := 0.0
	for cx in [lo.x, hi.x]:
		for cz in [lo.z, hi.z]:
			rmax = maxf(rmax, r2.distance_to(Vector2(cx, cz)))
	var rr := e * rmax * 1.02
	var rag: float = p.get("sheet_ragged", 0.0)
	var centre_x := (lo.x + hi.x) * 0.5
	var centre_z := (lo.z + hi.z) * 0.5
	var lift := 0.16 * sin(PI * e)
	var pts := PackedVector3Array()
	pts.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			var x := lerpf(lo.x, hi.x, float(ix) / (nx - 1))
			var z := lerpf(lo.z, hi.z, float(iz) / (nz - 1))
			var q := Vector2(x, z)
			var dd := r2.distance_to(q)
			if dd <= rr:
				var at := Vector3(x, h[iz * nx + ix], z)
				if rag > 0.0 and (ix == 0 or iz == 0 or ix == nx - 1 or iz == nz - 1):
					# a dropped cloth's hem isn't a straight line
					var k := fposmod(sin(ix * 12.9898 + iz * 78.233) * 43758.5453, 1.0)
					at = at.lerp(Vector3(centre_x, at.y, centre_z), rag * (0.04 + 0.12 * k))
				pts[iz * nx + ix] = at
			else:
				var qe := r2 + (q - r2) / dd * rr
				pts[iz * nx + ix] = Vector3(qe.x, _h_at(h, lo, hi, qe) + lift, qe.y)
	# where the ribs and hands hold the edge
	var reach := func(dir: Vector2) -> Vector3:
		var t := rr
		for ax in 2:
			if absf(dir[ax]) > 0.001:
				var lim: float = ((hi.x if ax == 0 else hi.z) if dir[ax] > 0.0 else (lo.x if ax == 0 else lo.z))
				t = minf(t, maxf((lim - r2[ax]) / dir[ax], 0.0))
		var qe := r2 + dir * t
		return Vector3(qe.x, _h_at(h, lo, hi, qe) + lift + 0.03, qe.y)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		_rim[i] = reach.call(Vector2(cos(a), sin(a)))
	for s2 in 2:
		var sh: Vector3 = p.arms[s2][0]
		var d := Vector2(sh.x, sh.z) - r2
		if d.length() < 0.05:
			d = Vector2(-1.0 if s2 == 0 else 1.0, 0.3)
		_grip[s2] = reach.call(d.normalized())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in nz - 1:
		for ix in nx - 1:
			var a := pts[iz * nx + ix]
			var b := pts[iz * nx + ix + 1]
			var c := pts[(iz + 1) * nx + ix]
			var d := pts[(iz + 1) * nx + ix + 1]
			for tri in [[a, b, c], [b, d, c]]:
				var nrm: Vector3 = ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
				for v in tri:
					st.set_normal(-nrm)
					st.add_vertex(v)
	sheet_mesh.mesh = st.commit()


## Height of the settled sheet at a point (bilinear over the grid).
static func _h_at(h: PackedFloat32Array, lo: Vector3, hi: Vector3, q: Vector2) -> float:
	var nx := SHEET_N.x
	var nz := SHEET_N.y
	var fx := clampf((q.x - lo.x) / maxf(hi.x - lo.x, 0.001), 0.0, 1.0) * (nx - 1)
	var fz := clampf((q.y - lo.z) / maxf(hi.z - lo.z, 0.001), 0.0, 1.0) * (nz - 1)
	var ix := mini(int(fx), nx - 2)
	var iz := mini(int(fz), nz - 2)
	var tx := fx - ix
	var tz := fz - iz
	var a := lerpf(h[iz * nx + ix], h[iz * nx + ix + 1], tx)
	var b := lerpf(h[(iz + 1) * nx + ix], h[(iz + 1) * nx + ix + 1], tx)
	return lerpf(a, b, tz)


## How hard the ribs and hands are holding the sheet's edge right now.
static func _pull_weight(p: Dictionary) -> float:
	var s: float = p.get("sheet", 0.0)
	return smoothstep(0.02, 0.14, s) * (1.0 - smoothstep(0.8, 0.92, s))


## The hide changing colour in blotches as it settles (1 = all flesh).
func set_flesh_mix(x: float) -> void:
	for m in all_mats():
		m.set_shader_parameter("flesh_mix", x)


## A chain [root, mid, end, tip]: two long bones with knuckles, then the
## hand or foot.
func _limb(m: Array, c: Array, r1: float, r2: float) -> void:
	# wasted bones between swollen knuckle joints
	m[0].transform = _seg(c[0], c[1], r1)
	m[1].transform = _seg(c[1], c[2], r2)
	m[2].transform = _seg(c[2], c[3], r2 * 0.9, r2 * 0.5)
	m[3].transform = _ball(c[1], Vector3.ONE * r1 * 0.95)
	m[4].transform = _ball(c[2], Vector3.ONE * r2 * 1.05)


## Five fingers far too long (longer than the hand), three joints each,
## the middle ones longest, uneven like they were set by hand.
func _fingers(s: int, arm: Array, spread: float, curl: float) -> void:
	_fpts[s] = finger_points(s, arm, spread, curl)
	for f in FINGERS:
		var j: Array = _fpts[s][f]
		_fing[s][f * 3].transform = _seg(j[0], j[1], 0.009)
		_fing[s][f * 3 + 1].transform = _seg(j[1], j[2], 0.007)
		_fing[s][f * 3 + 2].transform = _seg(j[2], j[3], 0.005)


## Each finger's joints [base, knuckle, knuckle, end] for hand `s`.
static func finger_points(s: int, arm: Array, spread: float, curl: float) -> Array:
	var wrist: Vector3 = arm[2]
	var tip: Vector3 = arm[3]
	var d := (tip - wrist).normalized()
	var side := d.cross(Vector3.UP)
	if side.length() < 0.1:
		side = d.cross(Vector3.FORWARD)
	side = side.normalized()
	var bend := side.cross(d).normalized()
	const LEN := [0.7, 0.95, 1.0, 0.9, 0.6]
	var out := []
	for f in FINGERS:
		var a := (f - 2) * spread * 0.22
		var dir := d.rotated(bend, a)
		var base := tip + side * (f - 2) * 0.012 * (1.0 if s == 0 else -1.0)
		var l: float = LEN[f]
		var k := base + dir * 0.14 * l
		var dir2 := dir.rotated(side, curl * (0.8 + 0.1 * f))
		var k2 := k + dir2 * 0.12 * l
		var dir3 := dir2.rotated(side, curl * 0.9)
		var e := k2 + dir3 * 0.09 * l
		out.append([base, k, k2, e])
	return out


## Skin between the fingers. 0 = pulled right in (bare spindly bones),
## 1 = out to the last knuckle, so the hand turns into a round paddle.
func _build_hand_web(s: int, w: float) -> void:
	var hw: MeshInstance3D = _hand_web[s]
	hw.visible = w > 0.02
	if not hw.visible:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var f: Array = _fpts[s]
	for i in f.size() - 1:
		var a: Array = f[i]
		var b: Array = f[i + 1]
		# up each finger as far as the web reaches, in 3 steps
		var prev_a: Vector3 = a[0]
		var prev_b: Vector3 = b[0]
		for j in 3:
			var u := w * float(j + 1) / 3.0 * 3.0
			var pa := _along(a, u)
			var pb := _along(b, u)
			# the web's edge sags back between the knuckles
			if j == 2:
				var m := (pa + pb) * 0.5
				var back: Vector3 = (prev_a + prev_b) * 0.5
				pa = pa
				pb = pb
				for tri in [[prev_a, pa, m.lerp(back, 0.35)], [prev_a, m.lerp(back, 0.35), prev_b], [m.lerp(back, 0.35), pb, prev_b]]:
					_tri2(st, tri)
			else:
				for tri in [[prev_a, pa, pb], [prev_a, pb, prev_b]]:
					_tri2(st, tri)
			prev_a = pa
			prev_b = pb
	hw.mesh = st.commit()


static func _along(ch: Array, u: float) -> Vector3:
	var i := mini(int(u), 2)
	return (ch[i] as Vector3).lerp(ch[i + 1], clampf(u - i, 0.0, 1.0))


static func _tri2(st: SurfaceTool, tri: Array) -> void:
	var nrm: Vector3 = ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
	for v in tri:
		st.set_normal(-nrm)
		st.add_vertex(v)
	for k in [0, 2, 1]:
		st.set_normal(nrm)
		st.add_vertex(tri[k])


## Skin stretched between neighbouring cloak ribs (an open fan), both sides.
## `mask[i]` 0..1 is how far the skin between rib i and i+1 is spread out
## (0 = drawn right in to the root, so that gap shows bare ribs): the mane
## can open in sections, like a peacock choosing which feathers to show.
func _build_web(root: Vector3, tips: Array, sag: float, mask: Array = [1.0, 1.0, 1.0, 1.0, 1.0]) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in tips.size() - 1:
		var m: float = clampf(mask[i] if i < mask.size() else 1.0, 0.0, 1.0)
		if m < 0.03:
			continue
		var a: Vector3 = root.lerp(tips[i], m)
		var b: Vector3 = root.lerp(tips[i + 1], m)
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
	var out := _blend_raw(a, b, t, stagger)
	# Keep it one body: every limb and the neck stay rooted where they join
	# the spine, which swings on its own timing. (Blended on their own, a
	# neck that finishes early would leave the head on the floor while the
	# body was still standing.)
	var ts := _stag(t, stagger.get("spine", null))
	var sp: Array = out.spine
	var chest: Vector3 = sp[3]
	var pelvis: Vector3 = sp[0]
	out.neck = _reroot(out.neck, chest)
	for key in ["arms", "legs"]:
		var base_a: Vector3 = a.spine[3] if key == "arms" else a.spine[0]
		var base_b: Vector3 = b.spine[3] if key == "arms" else b.spine[0]
		var base: Vector3 = chest if key == "arms" else pelvis
		var ls := []
		for i in (out[key] as Array).size():
			var off: Vector3 = ((a[key][i][0] as Vector3) - base_a).lerp((b[key][i][0] as Vector3) - base_b, ts)
			ls.append(_reroot(out[key][i], base + off))
		out[key] = ls
	out.cloak_o = chest + ((a.cloak_o as Vector3) - a.spine[3]).lerp((b.cloak_o as Vector3) - b.spine[3], ts)
	return out


static func _stag(t: float, w) -> float:
	if w == null:
		return smoothstep(0.0, 1.0, t)
	return smoothstep(0.0, 1.0, clampf((t - w.x) / maxf(w.y - w.x, 0.001), 0.0, 1.0))


static func _reroot(ch: Array, root: Vector3) -> Array:
	var d: Vector3 = root - ch[0]
	var r := []
	for q in ch:
		r.append((q as Vector3) + d)
	return r


static func _blend_raw(a: Dictionary, b: Dictionary, t: float, stagger := {}) -> Dictionary:
	var out := {}
	for k in a.keys():
		var tt := t
		var over := 0.0
		if stagger.has(k):
			var w = stagger[k]
			tt = clampf((t - w.x) / maxf(w.y - w.x, 0.001), 0.0, 1.0)
			if w is Vector3:
				over = w.z
		if over > 0.0:
			# a muscle snapping a part into place: past the mark, then back
			var q := tt - 1.0
			tt = 1.0 + (over + 1.0) * q * q * q + over * q * q
		else:
			tt = smoothstep(0.0, 1.0, tt)
		if k in CHAINS:
			out[k] = _chain_blend(a[k], b[k], tt)
		elif k in CHAIN_LISTS:
			var ls := []
			var l1: float = Poses.UPPER if k == "arms" else Poses.THIGH
			var l2: float = Poses.FORE if k == "arms" else Poses.SHIN
			for i in (a[k] as Array).size():
				ls.append(_limb_blend(a[k][i], b[k][i], tt, l1, l2))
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


## How it goes into a disguise on purpose: the body gets into position
## first, then the skin, then it blows up its bladders, raises its spines
## and last of all snaps its frill open, each past the mark and back.
const FOLD := {
	"neck": Vector2(0.1, 0.55), "head_dir": Vector2(0.15, 0.6), "head_up": Vector2(0.15, 0.6), "jaw": Vector2(0.0, 0.25),
	"legs": Vector2(0.05, 0.45), "belly_r": Vector2(0.05, 0.45),
	"spine": Vector2(0.05, 0.45), "chest_r": Vector2(0.05, 0.45), "chest_fwd": Vector2(0.05, 0.45),
	"arms": Vector2(0.15, 0.5), "spread": Vector2(0.2, 0.55), "curl": Vector2(0.2, 0.55),
	"hand_web": Vector3(0.5, 0.7, 0.6), "web_reach": Vector2(0.3, 0.6), "rib_curl": Vector2(0.3, 0.6),
	"cloak": Vector2(0.3, 0.6), "cloak_len": Vector2(0.3, 0.6), "cloak_o": Vector2(0.3, 0.6), "web_sag": Vector2(0.3, 0.6),
	"sac_off": Vector2(0.3, 0.88), "sac_box": Vector2(0.6, 0.9), "sac_r": Vector3(0.3, 0.9, 0.08),
	"sheet": Vector2(0.42, 0.93), "sheet_box": Vector2(0.3, 0.35),
	"quills": Vector3(0.55, 0.85, 1.0), "quill_up": Vector2(0.55, 0.7), "quill_fan": Vector2(0.55, 0.7), "quill_len": Vector2(0.55, 0.7),
	"mane": Vector3(0.75, 0.95, 2.0), "mane_ang": Vector2(0.7, 0.8), "mane_len": Vector2(0.7, 0.8),
	"glow": Vector2(0.9, 1.0), "glow_pulse": Vector2(0.9, 1.0),
}
## Coming out of one: the organs go first (frill, spines, bladders, the
## sheet back into the cloak), then the body stands up, the head last.
const UNFOLD := {
	"glow": Vector2(0.0, 0.06), "glow_pulse": Vector2(0.0, 0.06),
	"mane": Vector2(0.0, 0.18), "mane_ang": Vector2(0.0, 0.18), "mane_len": Vector2(0.0, 0.18),
	"hand_web": Vector2(0.0, 0.2), "web_reach": Vector2(0.1, 0.4), "rib_curl": Vector2(0.2, 0.5),
	"quills": Vector2(0.0, 0.25), "quill_up": Vector2(0.0, 0.25), "quill_fan": Vector2(0.0, 0.25), "quill_len": Vector2(0.0, 0.25),
	"sheet": Vector2(0.05, 0.3), "sheet_box": Vector2(0.28, 0.32),
	"sac_r": Vector2(0.05, 0.5), "sac_box": Vector2(0.05, 0.4), "sac_off": Vector2(0.05, 0.5),
	"legs": Vector2(0.3, 0.75), "belly_r": Vector2(0.3, 0.75),
	"spine": Vector2(0.35, 0.8), "chest_r": Vector2(0.35, 0.8), "chest_fwd": Vector2(0.35, 0.8),
	"arms": Vector2(0.4, 0.85), "spread": Vector2(0.4, 0.85), "curl": Vector2(0.4, 0.85),
	"cloak": Vector2(0.35, 0.9), "cloak_len": Vector2(0.35, 0.9), "cloak_o": Vector2(0.35, 0.9), "web_sag": Vector2(0.35, 0.9),
	"neck": Vector2(0.6, 1.0), "head_dir": Vector2(0.65, 1.0), "head_up": Vector2(0.65, 1.0), "jaw": Vector2(0.65, 1.0),
}


## Low disguises: it first crouches over the spot (ribs up, hands down),
## then curls into the shape, then works the organs. `u` 0..1.
const GATHER := {
	"neck": Vector2(0.15, 0.85), "head_dir": Vector2(0.2, 0.9), "head_up": Vector2(0.2, 0.9), "jaw": Vector2(0.0, 0.3),
	"spine": Vector2(0.1, 0.75), "chest_r": Vector2(0.1, 0.75), "chest_fwd": Vector2(0.1, 0.75),
	"legs": Vector2(0.15, 0.85), "arms": Vector2(0.3, 1.0), "spread": Vector2(0.5, 1.0), "curl": Vector2(0.5, 1.0),
	"cloak": Vector2(0.35, 1.0), "cloak_len": Vector2(0.35, 1.0), "web_reach": Vector2(0.35, 1.0), "rib_curl": Vector2(0.35, 1.0),
}
const GATHER_END := 0.3


static func fold(a: Dictionary, b: Dictionary, u: float, gather := {}) -> Dictionary:
	if gather.is_empty():
		return blend(a, b, u, FOLD)
	if u < GATHER_END:
		return blend(a, gather, u / GATHER_END, GATHER)
	return blend(gather, b, (u - GATHER_END) / (1.0 - GATHER_END), FOLD)


static func unfold(a: Dictionary, b: Dictionary, u: float, gather := {}) -> Dictionary:
	if gather.is_empty():
		return blend(a, b, u, UNFOLD)
	if u < 1.0 - GATHER_END:
		return blend(a, gather, u / (1.0 - GATHER_END), UNFOLD)
	return blend(gather, b, (u - 1.0 + GATHER_END) / GATHER_END, {})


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


## A limb moves like a limb: the hand or foot travels (in an arc round the
## root) and the elbow or knee follows by IK, bending toward a pole that
## turns from the old bend to the new one. Bones swung one by one can pass
## the elbow straight through itself; this can't.
static func _limb_blend(pa: Array, pb: Array, t: float, l1: float, l2: float) -> Array:
	var root: Vector3 = (pa[0] as Vector3).lerp(pb[0], t)
	var ea: Vector3 = (pa[2] as Vector3) - pa[0]
	var eb: Vector3 = (pb[2] as Vector3) - pb[0]
	var dir := swing(ea.normalized(), eb.normalized(), t)
	var reach := dir * lerpf(ea.length(), eb.length(), t)
	# carry the old bend round with the reach (so it never ends up pointing
	# along the limb and flips), then ease it toward the new bend
	var carried := _carry(_pole(pa).normalized(), ea.normalized(), dir)
	var pole := swing(carried, _pole(pb).normalized(), t)
	var c := Poses.ik(root, root + reach, l1, l2, pole)
	var da: Vector3 = (pa[3] as Vector3) - pa[2]
	var db: Vector3 = (pb[3] as Vector3) - pb[2]
	c.append((c[2] as Vector3) + swing(da.normalized(), db.normalized(), t) * lerpf(da.length(), db.length(), t))
	return c


## Rotate v by the rotation that takes unit a to unit b.
static func _carry(v: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var axis := a.cross(b)
	if axis.length() < 0.0001:
		return v
	return v.rotated(axis.normalized(), a.angle_to(b))


## Which way a two-bone limb bends: from the root-end line out to the joint.
static func _pole(ch: Array) -> Vector3:
	var a: Vector3 = ch[0]
	var e: Vector3 = (ch[2] as Vector3) - a
	var m: Vector3 = (ch[1] as Vector3) - a
	var d := e.normalized() if e.length() > 0.001 else Vector3.DOWN
	var p := m - d * m.dot(d)
	return p if p.length() > 0.001 else Vector3.FORWARD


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
