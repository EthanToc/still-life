class_name FPArms
extends Node3D
## Your own arms in first person (art/player/arms.glb, built by
## tools/blender/build_arms.py). The right hand holds the flashlight; the
## left does what `Hands` does: it comes up when you look at something you
## could take hold of, goes out to the handle, the drawer, the jar while you
## hold on, works about in a pocket, swings through a throw, and both come
## up in front of your face when something has hold of you.
##
## Each hand is placed (wrist, which way the fingers point, the back of the
## hand), the arm reaches it with a two-bone bend, and the fingers curl
## joint by joint. Everything is in the camera's space; the arms lag a
## little behind fast turns of the head, so they have weight.

const ARMS := "res://art/player/arms.glb"
const RIG := "res://art/player/arms_rig.json"
const TORCH := "res://art/player/flashlight.glb"
const PALM_GAP := 0.015   # the palm sits this far under a carried thing
const UPPER := 0.32
const FORE := 0.3
# fingers: thumb, index, middle, ring, pinky
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]
const BEND := [0.9, 1.25, 1.45, 1.0]   # how far each joint (and the next) folds at curl 1, radians

var player: Player
var hands: Hands
var _skel: Skeleton3D
var _rel_inv := Transform3D()
var _rel := Transform3D()
var _bones := {}        # name -> {i, parent, h0, d0, u0, rest}
var _order: Array = []  # names, parents first
const TORCH_REST := Vector3(-0.08, 0.06, -1)
## The fist round the torch: fingers point down and a little ahead, the back of
## the hand faces right, so the curl closes round a barrel that runs forward
## through the palm (fingers wrap across the barrel, not along it).
const GRIP_F := Vector3(0.2, -0.85, -0.45)
const GRIP_U := Vector3(0.92, 0.25, -0.2)
const GRIP_ALONG := 0.072   # from the wrist along the fingers to the barrel
const GRIP_PALM := 0.04     # and down into the palm
const GRIP_AT := Vector3(0.12, -0.2, -0.3)   # where the torch sits in the fist (camera space)
var _torch: Node3D
var _spill: OmniLight3D
var _gauge: MeshInstance3D       # the charge lamp on the torch casing
var _gauge_mat: StandardMaterial3D
# per hand (0 left, 1 right): smoothed wrist, finger direction, back of hand, curls
var _w := [Vector3.ZERO, Vector3.ZERO]
var _f := [Vector3.FORWARD, Vector3.FORWARD]
var _u := [Vector3.UP, Vector3.UP]
var _c := [[0.3, 0.3, 0.3, 0.3, 0.3], [0.3, 0.3, 0.3, 0.3, 0.3]]
var _t := 0.0
var _last_basis := Basis()
var _sway := Vector3.ZERO
var _throw := 0.0
var _carried: Carry = null
var _tool: Node3D = null       # the model of what's in the left hand (Hands.tool)
var _tool_id := ""
var _tool_kind := ""
var _fresh := true
## Dev: hold the left hand in one state ("ready", "door", "pocket", "carry",
## "throw", "grabbed", "rest") with what it holds at `demo_at` (camera space).
var demo := ""
var demo_at := Vector3(-0.05, -0.1, -0.5)
var last_want := {}     # bone -> [head, dir, up] it was last put at (camera space)


func setup(p: Player, h: Hands) -> void:
	player = p
	hands = h
	name = "FPArms"
	p.camera.add_child(self)
	process_priority = 60   # after the player and the chase shake: the beam is driven from the hand
	var inst: Node3D = (load(ARMS) as PackedScene).instantiate()
	add_child(inst)
	_skel = inst.find_children("*", "Skeleton3D", true, false)[0]
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		# Godot 4.7's glTF import can leave the skeleton path empty (see
		# CreatureBody), and then the arms draw in their T-pose rest whatever
		# pose they're given. Bind every mesh to the rig by hand.
		m.skeleton = m.get_path_to(_skel)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.extra_cull_margin = 2.0
		for i in m.mesh.get_surface_count():
			var mat := Props.new_mat(m.mesh.surface_get_material(i).resource_name)
			mat.set_shader_parameter("sculpt", 1.0)
			# a finer weave than the house's: a hand is a few texels wide otherwise
			mat.set_shader_parameter("texel_size", 0.01)
			m.set_surface_override_material(i, mat)
	_torch = (load(TORCH) as PackedScene).instantiate()
	add_child(_torch)
	for mi in _torch.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in m.mesh.get_surface_count():
			m.set_surface_override_material(i, Props.mat(m.mesh.surface_get_material(i).resource_name))
	# the charge lamp on the casing: green when full, amber, red, out. You read
	# it by glancing down at the torch (no meter on the screen)
	_gauge_mat = StandardMaterial3D.new()
	_gauge_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_gauge_mat.emission_enabled = true
	_gauge = MeshInstance3D.new()
	var bulb := SphereMesh.new()
	bulb.radius = 0.0065
	bulb.height = 0.013
	bulb.radial_segments = 8
	bulb.rings = 4
	_gauge.mesh = bulb
	_gauge.material_override = _gauge_mat
	_gauge.position = Vector3(0, 0.031, 0.045)
	_gauge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_torch.add_child(_gauge)
	# the beam's own spill: lights the hand that holds it, and the other one
	# when it comes near
	_spill = OmniLight3D.new()
	_spill.omni_range = 0.45
	_spill.light_energy = 0.12
	_spill.light_color = Color(1.0, 0.92, 0.78)
	_spill.shadow_enabled = false
	add_child(_spill)
	_rel = global_transform.affine_inverse() * _skel.global_transform
	_rel_inv = _rel.affine_inverse()
	var rig: Array = JSON.parse_string(FileAccess.get_file_as_string(RIG))
	for b in rig:
		var i := _skel.find_bone(b.name)
		var h0 := _v(b.head)
		var d0 := (_v(b.tail) - h0).normalized()
		_bones[b.name] = {"i": i, "parent": b.parent, "h0": h0, "d0": d0, "u0": _v(b.up), "head": h0,
			"tail": _v(b.tail), "rest": _skel.get_bone_global_rest(i)}
		_order.append(b.name)
	_last_basis = p.camera.global_transform.basis


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func _frame(d: Vector3, u: Vector3) -> Basis:
	var y := d.normalized()
	var z := (u - y * u.dot(y)).normalized()
	return Basis(y.cross(z), y, z)


# ------------------------------------------------------------ what each hand wants

## [wrist, finger direction, back of hand, curls[5], how fast it gets there]
func _want(s: int) -> Array:
	var sx := -1.0 if s == 0 else 1.0
	var grabbed := demo == "grabbed" or (demo == "" and not player.enabled and player.hidden == "")
	if grabbed:
		# something has hold of you: both hands up in front of your face,
		# fingers spread, shoving at it
		var shove := sin(_t * 17.0 + s * 2.0) * 0.025
		return [Vector3(sx * 0.13, -0.13 + shove, -0.27 + shove), Vector3(sx * 0.1, 0.45, -1), Vector3(0, 0.2, 1),
			[0.1, 0.05, 0.1, 0.15, 0.2], 14.0]
	if s == 1:
		# the flashlight, gripped in a fist, thumb along the top
		var low := 0.0 if player.light_on else 0.05
		# the wrist swings after a turn of the head: the hand's aim lags with it,
		# and the beam is the torch's, so it lags the same way
		var gf := (GRIP_F.normalized() + Vector3(_sway.x, _sway.y, 0) * 5.0).normalized()
		var gu := GRIP_U.normalized()
		gu = (gu - gf * gu.dot(gf)).normalized()
		var wrist := GRIP_AT + Vector3(0, -low, 0) - gf * GRIP_ALONG + gu * GRIP_PALM   # the torch is under the curled fingers
		return [wrist, gf, gu, [0.55, 1.0, 1.0, 1.0, 1.0], 10.0]
	var held: Grabbable = hands.held if hands != null and is_instance_valid(hands.held) else null
	var kind := demo
	if kind == "":
		if _throw > 0.0:
			kind = "throw"
		elif held is Pocket:
			kind = "pocket"
		elif held is Carry:
			kind = "carry"
			_carried = held
		elif held != null:
			kind = "door"
		elif hands != null and hands.tool != "":
			kind = "tool"
		elif hands != null and (hands.focus != null or hands.focus_mimic != null):
			kind = "ready"
	_tool_kind = kind
	var to: Vector3 = demo_at if demo != "" else (to_local(held.hand_point()) if held != null else Vector3.ZERO)
	var n := Vector3.BACK   # the face it's on, toward you (camera space)
	if kind in ["door", "pocket"]:
		# the hand goes onto the surface you took hold of, where you took it
		var hit := _surface(to)
		if not hit.is_empty():
			to = hit[0]
			n = hit[1]
	var sh: Vector3 = to_local(hands.shoulder(_bones["L_upper"].h0)) if hands != null else _bones["L_upper"].h0
	if (to - sh).length() > (UPPER + FORE) * 0.97:
		to = sh + (to - sh).normalized() * (UPPER + FORE) * 0.97
	var fwd := (to - sh).normalized()
	match kind:
		"throw":
			# the swing through a throw: up, out, fingers flung open
			var k := 1.0 - (_throw if demo == "" else fmod(_t, 1.0))
			return [Vector3(-0.12, -0.2 + 0.1 * sin(k * PI), -0.3 - 0.25 * sin(k * PI)), Vector3(0.1, 0.4, -1),
				Vector3(0, 1, 0.2), [0.1, 0.05, 0.05, 0.1, 0.1], 22.0]
		"pocket":
			# rummaging: the hand works about inside, fingers groping
			var r := Vector3(sin(_t * 7.0) * 0.025, sin(_t * 5.3) * 0.02, cos(_t * 6.1) * 0.02)
			var g := 0.45 + 0.35 * sin(_t * 9.0)
			return [to + r - fwd * 0.04 - n * 0.03, fwd + Vector3(0, -0.4, 0), Vector3(0.3, 1, 0), [g, g, 1.0 - g, g, 1.0 - g], 30.0, true]
		"carry":
			# carried: the palm cupped under it, fingers up over its front edge,
			# thumb up its side. Where the hand goes follows the thing itself
			var hy: float = _carried.half.y if _carried != null else 0.05
			var hz: float = _carried.half.z if _carried != null else 0.05
			var palm := to - Vector3(0, hy + PALM_GAP, 0)
			var hf := Vector3(0.08, 0.12, -1).normalized()
			# fingers fold up round the front when it's small; flat beneath it when it's big
			var wrap := clampf(1.0 - (hz - 0.04) * 9.0, 0.25, 0.95)
			return [palm - hf * 0.045, hf, Vector3(0, -1, 0), [0.7, wrap, wrap, wrap * 0.95, wrap * 0.9], 30.0, true]
		"door":
			# a door, a drawer: the palm flat on it where you took hold,
			# fingers up its face and hooked, pressing in; it stays there
			# as the thing moves
			var along := (Vector3.UP * 0.7 + fwd * 0.3)
			along = (along - n * along.dot(n)).normalized()
			return [to + n * 0.028 - along * 0.07, along, n, [0.35, 0.4, 0.45, 0.5, 0.55], 40.0, true]
		"tool":
			# a key or a tool out of your pocket (Chapter.equip), gripped in
			# the fist the way the other hand grips the torch
			return [Vector3(-0.15, -0.21, -0.27), Vector3(0.1, 0.12, -1), Vector3(-0.95, 0.35, 0.1),
				[0.55, 0.9, 1.0, 1.0, 1.0], 9.0]
		"ready":
			# something you could take hold of: the hand comes up, ready
			return [Vector3(-0.13, -0.24, -0.33), Vector3(0.12, 0.15, -1), Vector3(0.15, 1, 0.2), [0.15, 0.1, 0.15, 0.2, 0.25], 7.0]
	# nothing to do: down at your side, out of sight
	return [Vector3(-0.21, -0.55, -0.12), Vector3(0, -0.4, -1), Vector3(0.6, 0.2, 0.6), [0.35, 0.35, 0.4, 0.45, 0.5], 6.0]


func _process(delta: float) -> void:
	if player == null or _skel == null:
		return
	_t += delta
	visible = player.hidden == "" and not (hands != null and hands.held is SafeDial)   # the lock fills the view: the hand stays out of the way
	if not visible:
		return
	# looking steeply down your own shoulders hang into view as cut-off stumps:
	# with nothing in either hand, just don't draw the arms (the beam keeps working)
	var idle := demo == "" and hands != null and hands.held == null and hands.focus == null and hands.focus_mimic == null
	var down := -player.camera.global_transform.basis.z.y < -0.82   # past ~55 degrees down
	_skel.get_parent().visible = not (idle and down)
	_torch.visible = not (idle and down)
	# a throw just happened? (the jar you carried left your hand at speed)
	if _carried != null and (hands.held != _carried):
		if is_instance_valid(_carried) and _carried.body.linear_velocity.length() > 2.5:
			_throw = 1.0
		_carried = null
	_throw = maxf(_throw - delta * 2.6, 0.0)
	# the arms trail a fast turn of the head a little
	var cb := player.camera.global_transform.basis
	var turn := (_last_basis.inverse() * cb).get_euler()
	_last_basis = cb
	_sway = _sway.lerp(Vector3(-turn.y, turn.x, 0) * 0.6, minf(delta * 10.0, 1.0))
	_sway = _sway.lerp(Vector3.ZERO, minf(delta * 6.0, 1.0))
	var bob := Vector3(sin(player.bob_t) * 0.006, absf(cos(player.bob_t)) * 0.008, 0)
	for s in 2:
		var w := _want(s)
		var k := 1.0 if _fresh else minf(delta * (w[4] as float), 1.0)
		# a hand on something stays on it: no sway, no bob
		var off := Vector3.ZERO if w.size() > 5 else Vector3(_sway.x * 0.35, _sway.y * 0.35, 0) + bob
		_w[s] = (_w[s] as Vector3).lerp((w[0] as Vector3) + off, k)
		_f[s] = (_f[s] as Vector3).lerp((w[1] as Vector3).normalized(), k).normalized()   # not slerp: it complained its axis wasn't unit, 700x a run
		_u[s] = (_u[s] as Vector3).lerp((w[2] as Vector3).normalized(), k).normalized()
		var c: Array = _c[s]
		for j in 5:
			c[j] = lerpf(c[j], w[3][j], minf(delta * 12.0, 1.0) if not _fresh else 1.0)
	_fresh = false
	_pose()
	_place_torch()
	_place_tool()


## The surface at camera-space point `p`: [point, normal toward you], both
## in camera space, or [] if the ray from your eye finds nothing near it.
func _surface(p: Vector3) -> Array:
	if demo != "":
		return [p, Vector3(0, 0, 1)]
	var from := player.camera.global_position
	var at := to_global(p)
	var q := PhysicsRayQueryParameters3D.create(from, from + (at - from) * 1.15, Hands.MASK)
	q.exclude = [player.get_rid()]
	var h := player.get_world_3d().direct_space_state.intersect_ray(q)
	if h.is_empty() or (h.position as Vector3).distance_to(at) > 0.4:
		return []
	return [to_local(h.position), (global_transform.basis.inverse() * (h.normal as Vector3)).normalized()]


# ------------------------------------------------------------ the rig

func _pose() -> void:
	var want := {}   # bone -> [head, dir, up]
	for s in 2:
		var side := "L" if s == 0 else "R"
		var sx := -1.0 if s == 0 else 1.0
		var S: Vector3 = to_local(hands.shoulder(_bones[side + "_upper"].h0)) if hands != null else _bones[side + "_upper"].h0
		var W: Vector3 = _w[s]
		var hf: Vector3 = _f[s]
		var hu: Vector3 = _u[s]
		hu = (hu - hf * hu.dot(hf)).normalized()
		# two-bone reach; the elbow drops down and out
		var d := W - S
		var dist := clampf(d.length(), 0.08, (UPPER + FORE) * 0.999)
		var dir := d.normalized()
		W = S + dir * dist
		var pole := Vector3(sx * 0.7, -1.0, 0.25)
		var perp := (pole - dir * pole.dot(dir)).normalized()
		var ca := clampf((UPPER * UPPER + dist * dist - FORE * FORE) / (2.0 * UPPER * dist), -1.0, 1.0)
		var E := S + dir * UPPER * ca + perp * UPPER * sqrt(1.0 - ca * ca)
		want[side + "_upper"] = [S, E - S, (-perp).lerp(hu, 0.2)]
		want[side + "_fore"] = [E, W - E, (-perp).lerp(hu, 0.7)]
		want[side + "_hand"] = [W, hf, hu]
		var hb := _frame(hf, hu)
		var hand: Dictionary = _bones[side + "_hand"]
		var hb0 := _frame(hand.d0, hand.u0)
		var rot := hb * hb0.transposed()
		var c: Array = _c[s]
		for fi in 5:
			var f: String = FINGERS[fi]
			var b1: Dictionary = _bones["%s_%s1" % [side, f]]
			var head: Vector3 = W + rot * ((b1.h0 as Vector3) - (hand.h0 as Vector3))
			var fd: Vector3 = rot * (b1.d0 as Vector3)
			var fu: Vector3 = rot * (b1.u0 as Vector3)
			var axis := fu.cross(fd)   # turning fd about this folds it toward the palm
			axis = axis.normalized() if axis.length_squared() > 1e-8 else Vector3.RIGHT   # never a zero axis (it spammed the log)
			for k in 3:
				var nm := "%s_%s%d" % [side, f, k + 1]
				var b: Dictionary = _bones[nm]
				var ang: float = c[fi] * (BEND[k] if fi > 0 else BEND[k + 1] * 0.7)
				var q := Basis(axis, ang)
				fd = q * fd
				fu = q * fu
				want[nm] = [head, fd, fu]
				head = head + fd * (b.h0 as Vector3).distance_to(b.tail)
	last_want = want
	var glob := {}
	for nm in _order:
		var b: Dictionary = _bones[nm]
		var w: Array = want[nm]
		var r := _frame(w[1], w[2]) * _frame(b.d0, b.u0).transposed()
		var m := Transform3D(r, (w[0] as Vector3) - r * (b.h0 as Vector3))
		var g: Transform3D = _rel_inv * m * _rel * (b.rest as Transform3D)
		glob[nm] = g
		var pg: Transform3D = glob[b.parent] if b.parent != null else Transform3D()
		_skel.set_bone_pose(b.i, pg.affine_inverse() * g)


## The flashlight sits in the right fist, and the beam comes out of it: the
## real SpotLight is driven from the torch's muzzle, so the light, the model
## and the hand all share the same sway and lag.
func _place_torch() -> void:
	var hf: Vector3 = _f[1]
	var hu: Vector3 = _u[1]
	var hb := _frame(hf, hu)
	# across the palm, under the curled fingers
	var grip: Vector3 = (_w[1] as Vector3) + hf * GRIP_ALONG - hb.z * GRIP_PALM
	# aim at a point out ahead of you, shifted by how far the hand has swung
	var far := Vector3(0, 0, -10) + (hf - GRIP_F.normalized()) * 10.0
	var dir := (player.torch_shake * player.fear_shake * (far - grip)).normalized()
	var muzzle := grip + dir * 0.13
	_torch.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), grip)
	_spill.position = grip + dir * 0.13
	_spill.visible = player.beam_on()
	_update_gauge()
	# the light's origin is the muzzle, but never inside a wall you're hugging
	var from := player.camera.global_position
	var at := to_global(muzzle)
	var q := PhysicsRayQueryParameters3D.create(from, at, Hands.MASK)
	q.exclude = [player.get_rid()]
	var h := player.get_world_3d().direct_space_state.intersect_ray(q)
	if not h.is_empty():
		at = h.position + (from - h.position).normalized() * 0.04
	var gd := (global_transform.basis * dir).normalized()
	player.flashlight.global_transform = Transform3D(Basis.looking_at(gd, Vector3.UP), at)
	player.arms_drive = true


## What you took out of your pockets, in the left fist (ItemModels, the
## same little models as the pockets view). Put away while that hand is busy
## with a door, a pocket, a jar.
func _place_tool() -> void:
	var id: String = hands.tool if hands != null else ""
	if id != _tool_id:
		_tool_id = id
		if _tool != null:
			_tool.queue_free()
			_tool = null
		if id != "":
			_tool = Node3D.new()
			var m := ItemModels.build(id)
			_tool.add_child(m)
			for mi in m.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_tool)
	if _tool == null:
		return
	_tool.visible = _tool_kind == "tool"
	var hb := _frame(_f[0], _u[0])
	var grip: Vector3 = (_w[0] as Vector3) + (_f[0] as Vector3) * 0.06 - hb.z * 0.03
	# the models stand upright in the pockets view: tip them so they point
	# out past the knuckles, toward what you're going to use them on
	_tool.transform = Transform3D(Basis.looking_at((_f[0] as Vector3) + Vector3(0, 0.35, 0), Vector3.UP), grip)


## Charge lamp: green (full) to amber to red, a stuttering red near the end,
## and dark when the battery is dead.
func _update_gauge() -> void:
	var b := player.battery
	var c := Color(0.15, 1.0, 0.3).lerp(Color(1.0, 0.65, 0.1), clampf(1.0 - b / 0.6, 0.0, 1.0))
	c = c.lerp(Color(1.0, 0.1, 0.05), clampf(1.0 - b / 0.2, 0.0, 1.0))
	var glow := 1.0 if b > 0.0 else 0.0
	if b < 0.15 and b > 0.0:
		glow = 0.5 + 0.5 * sin(_t * (6.0 + (0.15 - b) * 60.0))
	_gauge_mat.albedo_color = c * (0.08 + 0.92 * glow)
	_gauge_mat.emission = c
	_gauge_mat.emission_energy_multiplier = 1.2 * glow
