class_name WindowVault
extends RefCounted
## The creature going through a window (WindowWays): a performance on the
## frame itself, never a walk through the wall.
##
## Smashing (a dive in a chase): it crouches at the glass, a hiss, and drives
## both arms through the pane. Then, or straight away at a broken window,
## its hands take the jambs and stay there, fingers round the wood, while
## the body hauls in after them: a foot up on the sill, the trunk folded flat
## and long through the gap with its ribs laid down its back, head first.
## Past the wall the hands let go one at a time and reach down the far side
## to the floor, the legs come through last folded up the wrong way with the
## knees jutting at the top of the frame, it drops onto its hands and feet,
## and unfurls on the far side with a shudder.
##
## Every sound is the size of the motion that makes it (Ethan's rule): the
## smash is enormous, a hand on the jamb is a tick of nails, the body's
## weight on the frame a creak, glass crunches under a knee, palms pat the
## floor, the feet come down heavy.
##
## Drives Mimic's root and pose itself; the springs in CreatureMotion keep
## it fluid. Hands and feet are set by IK onto points in the world, so they
## stay where they took hold while the body moves past them.

var m                          # Mimic
var w: Dictionary              # WindowWays entry
var sw: SmashWindow
var smash := false
var t := 0.0
var length := 0.0
var done := false
var out := Vector3.FORWARD     # the way it's going through
var lat := Vector3.RIGHT
var o := Vector3.ZERO          # the window's centre at floor level
var from := Vector3.ZERO
var to := Vector3.ZERO
var sill := 0.9
var top := 2.0
var hw := 0.55
var pace := 1.0                # 1 in a chase; slower, careful, when it's not
var _keys: Array = []          # [t, s, h, pitch]: the pelvis through the gap
var _cues: Array = []          # [t, callable], fired once each
var _foot0: Array = []         # where each foot stood when it started


const S_SPRINGS := {
	"pelvis": Vector3(4.0, 0.85, 0.0), "spine": Vector3(4.5, 0.75, 0.3),
	"neck": Vector3(5.0, 0.6, 1.0), "head": Vector3(5.0, 0.6, 1.0),
	"arms": Vector3(9.0, 0.9, 0.0), "legs": Vector3(8.0, 0.9, 0.0),
	"fingers": Vector3(7.0, 0.5, 1.5), "ribs": Vector3(3.5, 0.5, 1.0),
}


func _init(mimic, way: Dictionary, a: Vector3, b: Vector3, chasing: bool) -> void:
	m = mimic
	w = way
	sw = way.sw
	from = a
	to = b
	smash = not sw.broken
	pace = 1.0 if chasing else 1.3
	var win: Dictionary = sw.win
	var fl: float = win.floor
	o = Vector3(sw._centre.x, fl, sw._centre.z)
	sill = float(win.y0) - fl
	top = float(win.y1) - fl
	hw = (float(win.b) - float(win.a)) * 0.5
	out = (b - a)
	out.y = 0.0
	out = out.normalized()
	# square to the wall: the window's own normal, pointing the way it goes
	var n: Vector3 = sw._normal
	out = n if n.dot(out) > 0.0 else -n
	lat = Vector3.UP.cross(out).normalized()
	var ns: float = (a - o).dot(out)          # where it starts (negative: this side)
	var fs: float = (b - o).dot(out)
	var hp := sill + 0.27                      # the pelvis just clears the sill
	# the pelvis, through the gap: [time, along, height, pitch]
	if smash:
		_keys = [[0.0, ns, 1.0, 0.3], [0.28, ns + 0.05, 0.86, 0.7], [0.52, ns + 0.25, 0.98, 0.75],
			[0.85, -0.62, 0.84, 0.85], [1.35, -0.45, hp, 1.4], [1.95, 0.02, hp + 0.02, 1.45],
			[2.4, 0.55, 0.72, 1.15], [2.85, fs, 1.0, 0.35]]
	else:
		# a broken frame: it reaches first, feels the teeth, then goes in
		_keys = [[0.0, ns, 1.0, 0.3], [0.45, -0.62, 0.86, 0.85], [0.95, -0.45, hp, 1.4],
			[1.55, 0.02, hp + 0.02, 1.45], [2.0, 0.55, 0.72, 1.15], [2.45, fs, 1.0, 0.35]]
	for k in _keys:
		k[0] *= pace
	length = _keys.back()[0]
	_cues = _make_cues()
	var g: Transform3D = m.creature.global_transform
	var p: Dictionary = m.creature.pose
	_foot0 = [g * (p.legs[0][2] as Vector3), g * (p.legs[1][2] as Vector3)]
	for i in 2:
		_foot0[i].y = fl + 0.1
	m.rotation.y = atan2(out.x, out.z)
	if m.game.has_method("_note"):
		m.game._note("WINDOW %s through %s" % ["dive" if smash else "crawl", m.game._where(o)])


## When each thing happens (seconds, before `pace`), keyed to the limbs.
func _times() -> Dictionary:
	if smash:
		return {"punch": 0.3, "break": 0.42, "grip0": 0.62, "grip1": 0.7, "sill": 1.0, "let0": 1.45,
			"let1": 1.62, "palm0": 1.75, "palm1": 1.92, "legs": 1.75, "land": 2.35, "rise": 2.55}
	return {"punch": -1.0, "break": -1.0, "grip0": 0.3, "grip1": 0.42, "sill": 0.6, "let0": 1.05,
		"let1": 1.22, "palm0": 1.35, "palm1": 1.52, "legs": 1.35, "land": 1.95, "rise": 2.15}


func _make_cues() -> Array:
	var tm := _times()
	var g = m.game
	var cues := []
	var head := func() -> Vector3: return o + Vector3.UP * (sill + 0.6)
	if smash:
		# a hiss at the glass: you get one beat to read what's coming
		cues.append([0.05, func(): g.play_at(g.snd["hiss"], head.call() - out * 0.3, -4.0)])
		cues.append([tm["break"], func(): _break()])
	else:
		cues.append([0.15, func(): g.play_at(g.snd["breath"], head.call() - out * 0.4, -12.0)])
	for s in 2:
		cues.append([tm["grip%d" % s], func(): g.play_at(g.snd["nails"], _jamb(s), -13.0)])
		cues.append([tm["palm%d" % s], func(): HandSfx.play(g, "thud", _palm(s), -16.0, 1.5, 3.0)])
	cues.append([tm["sill"], func():
		g.play_at(g.snd["creak"], o + Vector3.UP * sill, -7.0)
		_crunch(-10.0)])
	cues.append([tm["legs"] + 0.2, func(): _crunch(-12.0)])
	cues.append([tm["land"], func():
		HandSfx.play(g, "thud", o + out * 0.45, -5.0, 0.7, 4.0)
		_crunch(-14.0)])
	cues.append([tm["rise"] + 0.1, func():
		# the ribs flick open behind it, a shudder
		g.play_at(g.snd["shift"], o + out * 0.8 + Vector3.UP * 1.6, -4.0)
		m.motion._shudder = 1.0])
	for c in cues:
		c[0] *= pace
	return cues


func _crunch(db: float) -> void:
	if sw.broken:
		HandSfx.play(m.game, "clink", o + Vector3.UP * sill, db, randf_range(1.3, 1.8), 3.0)


func _break() -> void:
	if sw.broken:
		return
	sw.smash_by_it()
	m.growl.play()
	var g = m.game
	if g.player != null:
		g.player.shake = maxf(g.player.shake, 0.55)
	if "director" in g and g.director != null:
		g.director.add(0.35)


func _jamb(s: int) -> Vector3:
	var e := -1.0 if s == 0 else 1.0
	return o - out * 0.13 + Vector3.UP * (sill + 0.48 + (0.06 if s == 1 else 0.0)) + lat * e * (hw - 0.06)


func _palm(s: int) -> Vector3:
	var e := -1.0 if s == 0 else 1.0
	return o + out * (0.78 + 0.06 * s) + lat * e * 0.27 + Vector3.UP * 0.04


## The pelvis key at time `tt`: Catmull-Rom through the keys, so it flows.
func _key(tt: float) -> Vector3:
	var n := _keys.size()
	var i := 0
	while i < n - 2 and tt > _keys[i + 1][0]:
		i += 1
	var k1: Array = _keys[i]
	var k2: Array = _keys[i + 1]
	var u := clampf((tt - k1[0]) / maxf(k2[0] - k1[0], 0.001), 0.0, 1.0)
	var k0: Array = _keys[maxi(i - 1, 0)]
	var k3: Array = _keys[mini(i + 2, n - 1)]
	var v := Vector3.ZERO
	for j in 3:
		var p0: float = k0[j + 1]
		var p1: float = k1[j + 1]
		var p2: float = k2[j + 1]
		var p3: float = k3[j + 1]
		v[j] = 0.5 * (2.0 * p1 + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u * u * u)
	return v


## 0..1 over [a, b] seconds of the (unpaced) timeline, eased.
func _w(a: float, b: float) -> float:
	var tt := t / pace
	return smoothstep(a, b, tt)


## One frame. True when it's through and standing on the far side.
func tick(delta: float) -> bool:
	t += delta
	for c in _cues:
		if c[0] >= 0.0 and t >= c[0]:
			c[0] = -1.0
			(c[1] as Callable).call()
	var k := _key(minf(t, length))
	var pelvis_w := o + out * k.x + Vector3.UP * k.y
	# the root sits a metre under the pelvis (where Poses puts it)
	m.global_position = pelvis_w - Vector3.UP * 1.0
	m.rotation.y = atan2(out.x, out.z)
	var p := _pose(k.z)
	m.motion.drive(delta, p, 0.0, S_SPRINGS)
	m.creature.set_disguise("")
	m.creature.eyes_open = true
	if t >= length:
		finish()
		return true
	return false


## Put it down on the far side, on its feet.
func finish() -> void:
	done = true
	m.global_position = Vector3(to.x, o.y, to.z)
	m.rotation.y = atan2(out.x, out.z)


## Cut short (driven off by the flare, a dev reset): out of the frame on
## whichever side its body is mostly on.
func abort() -> void:
	if done:
		return
	done = true
	var k := _key(minf(t, length))
	var side := to if k.x > 0.0 else from
	m.global_position = Vector3(side.x, o.y, side.z)


# ------------------------------------------------------------ the body

func _pose(pitch: float) -> Dictionary:
	var g: Transform3D = m.creature.global_transform
	var gi := g.affine_inverse()
	var tm := _times()
	var rot := Basis(Vector3.RIGHT, pitch - 0.3)
	var pelvis := Vector3(0, 1.0, 0)
	# the trunk: the walking stoop, folded forward over the hips toward flat
	var dirs := [Vector3(0, 1, 0.3), Vector3(0, 1, 0.55), Vector3(0, 0.7, 0.8)]
	var sd := []
	for d in dirs:
		sd.append(rot * (d as Vector3))
	var spine := Poses._chain(pelvis, sd, Poses.SPINE)
	var flat := smoothstep(0.6, 1.4, pitch)
	# the head stays up and on where it's going, even as the trunk goes flat
	var look_up := lerpf(-0.6, 0.25, flat)
	var nd := [rot * Vector3(0, 0.05, 1), Vector3(0, look_up, 1)]
	var p: Dictionary = Poses._base(spine, nd)
	p.head_dir = Vector3(0, look_up * 0.6, 1).normalized()
	p.head_up = Vector3(0.15, 1, -look_up).normalized()
	p.chest_fwd = rot * Vector3(0, -0.3, 1)
	var punch := _w(tm["punch"] - 0.1, tm["punch"] + 0.15) * (1.0 - _w(tm["break"] + 0.05, tm["grip1"])) if smash else 0.0
	p.jaw = 0.25 + punch * 0.6 + _w(tm["land"] - 0.2, tm["land"]) * (1.0 - _w(tm["rise"], tm["rise"] + 0.4)) * 0.4
	# ribs: laid flat down its back for the gap, rotated with the trunk
	Poses.ribs_mode(p, "folded")
	var cl := []
	for c in p.cloak:
		cl.append(rot * (c as Vector3))
	p.cloak = cl
	p.cloak_o = (spine[3] as Vector3) + rot * Vector3(0, -0.05, -0.12)
	var chest: Vector3 = spine[3]
	# ---- arms
	var arms := []
	for s in 2:
		var e := -1.0 if s == 0 else 1.0
		var sh: Vector3 = chest + rot * Vector3(e * 0.2, 0.07, -0.07)
		# hanging, the way it walks
		var hang := sh + rot * Vector3(e * 0.1, -1.0, 0.2)
		var wrist := hang
		var hand := rot * Vector3(e * 0.05, -1, 0.15)
		var pole := Vector3(e * 0.4, 0.2, -1)
		# the punch: both arms straight through the pane, a hand's width apart
		if punch > 0.0:
			var gl := gi * (o - out * 0.02 + Vector3.UP * (sill + 0.52 + 0.08 * s) + lat * e * 0.2 + out * 0.25 * _w(tm["break"] - 0.05, tm["break"] + 0.05))
			wrist = wrist.lerp(gl, punch)
			hand = hand.lerp(gi.basis * out, punch)
		# on the jamb, fingers round the wood, until it lets go
		var grip := _w(tm["grip%d" % s] - 0.18, tm["grip%d" % s]) * (1.0 - _w(tm["let%d" % s], tm["let%d" % s] + 0.12))
		if grip > 0.0:
			var j := gi * _jamb(s)
			wrist = wrist.lerp(j - gi.basis * (lat * e * 0.04), grip)
			hand = hand.lerp(gi.basis * (out * 0.6 + lat * e * 0.8), grip)
			pole = pole.lerp(Vector3(e * 1.0, 0.6, -0.3), grip)
		# then down the far side, palm flat on the floor beyond the wall
		var palm := _w(tm["let%d" % s] + 0.05, tm["palm%d" % s]) * (1.0 - _w(tm["rise"], tm["rise"] + 0.35))
		if palm > 0.0:
			var pw := _palm(s)
			# over the sill, not through the wall: an arc up and out
			var arc := sin(PI * _w(tm["let%d" % s] + 0.05, tm["palm%d" % s])) * 0.35
			pw += Vector3.UP * arc
			wrist = wrist.lerp(gi * (pw + Vector3.UP * 0.1), palm)
			hand = hand.lerp(gi.basis * (out * 0.5 + Vector3.DOWN), palm)
			pole = pole.lerp(Vector3(e * 0.6, 0.5, -0.4), palm)
		arms.append(Poses.arm(sh, wrist, pole, hand))
	p.arms = arms
	p.spread = [lerpf(0.4, 1.2, punch), lerpf(0.4, 1.3, punch)]
	p.curl = [0.6, 0.6]
	# ---- legs
	var legs := []
	for s in 2:
		var e := -1.0 if s == 0 else 1.0
		var hip := pelvis + Vector3(e * 0.13, -0.03, 0)
		var ankle: Vector3 = gi * _foot0[s]
		var pole := Vector3(e * 0.15, 0, 1)
		var toe := Vector3(e * 0.15, -0.3, 1)
		# the right foot up onto the sill as it hauls in
		if s == 1:
			var up := _w(tm["sill"] - 0.25, tm["sill"]) * (1.0 - _w(tm["legs"], tm["legs"] + 0.15))
			if up > 0.0:
				var sp := o - out * 0.06 + lat * 0.16 + Vector3.UP * (sill + 0.03)
				var lift := sin(PI * _w(tm["sill"] - 0.25, tm["sill"])) * 0.25
				ankle = ankle.lerp(gi * (sp + Vector3.UP * lift), up)
		# through the frame last: folded up the wrong way, knees jutting at
		# the top of the gap, the feet dragged over the sill behind it
		var trail := _w(tm["legs"] - (0.15 if s == 0 else 0.0), tm["legs"] + 0.15) * (1.0 - _w(tm["land"] - 0.25, tm["land"]))
		if trail > 0.0:
			var pw: Vector3 = g * pelvis
			var along := (pw - o).dot(out)
			var tw := o + out * minf(along - 0.42, 0.45) + lat * e * 0.14 + Vector3.UP * (sill + 0.14)
			ankle = ankle.lerp(gi * tw, trail)
			pole = pole.lerp(Vector3(e * 0.1, 1.0, -0.6), trail)
			toe = toe.lerp(Vector3(0, -0.2, -1), trail)
		# down on the far side, then a step under itself as it stands
		var land := _w(tm["land"] - 0.25, tm["land"])
		if land > 0.0:
			var lw := o + out * (0.42 + 0.05 * s) + lat * e * 0.17
			var stand := _w(tm["rise"] + 0.1 * s, tm["rise"] + 0.3 + 0.1 * s)
			lw = lw.lerp(Vector3(to.x, o.y, to.z) + lat * e * 0.17, stand)
			lw.y = o.y + 0.1 + sin(PI * stand) * 0.12
			ankle = ankle.lerp(gi * lw, land)
		legs.append(Poses.leg(hip, ankle, pole, toe))
	p.legs = legs
	return p
