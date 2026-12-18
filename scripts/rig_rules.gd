class_name RigRules
extends RefCounted
## The rig rule (Ethan, 2026-12-07): the sitter is ONE connected body.
## Bones never stretch, parts never detach or jump, every joint has a range
## it can't go past (hyper-flexible, but limited and the same every time),
## bladders have a top size and stay attached at their root, and skin only
## stretches between real anchors. Every disguise is built inside these
## limits. `check(p)` lists what a pose breaks; tools/rig_check.gd runs it
## on every pose and every frame of every fold and unfold.

const TOL := 0.012          # bone length drift allowed (m)
const MAX_STEP := 0.1       # most any joint may move between 1/60 s frames (6 m/s: as fast as its strike)

## Joint ranges, in degrees of bend between the two bones that meet there.
const ROM := {
	"spine": 80.0,      # between neighbouring spine segments
	"neck_base": 135.0, # top spine segment -> first neck segment
	"neck": 95.0,       # between neck segments
	"head": 115.0,      # last neck segment -> face direction
	"hip": 175.0,       # pelvis-down -> thigh (it can fold its legs up past its chest)
	"knee": 172.0,      # thigh -> shin (folds flat, no further)
	"ankle": 165.0,     # shin -> foot
	"elbow": 178.0,     # folds the forearm flat back on the upper arm
	"wrist": 130.0,     # forearm -> hand
}
## Where the limbs and neck join the trunk: at most this far from the joint.
const ROOT_REACH := {"hip": 0.26, "shoulder": 0.34, "neck": 0.01, "mantle": 0.3}
## Scalars and their ranges.
const RANGES := {
	"jaw": [0.0, 1.0], "cloak_len": [0.28, 1.45], "rib_curl": [-0.7, 1.0],
	"web_reach": [0.0, 1.0], "web_sag": [0.0, 0.6], "sheet": [0.0, 1.0],
	"mane": [0.0, 1.15], "mane_len": [0.1, 0.4], "quills": [0.0, 1.1], "quill_len": [0.1, 0.4],
	"sac_box": [0.0, 1.0], "sheet_drop": [0.8, 3.0], "sheet_ragged": [0.0, 1.0],
	"glow": [0.0, 1.0], "glow_pulse": [0.0, 1.0],
}
## Biggest each bladder can blow up: longest radius (m) and volume (the
## product of its three radii): belly, back, throat, forearms. (Scalar
## ranges allow 0.02 of muscle overshoot past the mark.)
const SAC_MAX_R := [0.56, 0.56, 0.36, 0.36, 0.36]
const SAC_MAX_V := [0.07, 0.07, 0.014, 0.014, 0.014]
## A bladder grows out of its root: its centre is at most this much further
## from the root than its own largest radius.
const SAC_SLACK := 0.12
## The skin pulled over as a sheet can't reach further from the mantle root
## than the mantle ribs plus an arm can carry it.
const SHEET_REACH := 1.5


static func _deg(a: Vector3, b: Vector3) -> float:
	if a.length() < 1e-5 or b.length() < 1e-5:
		return 0.0
	return rad_to_deg(a.angle_to(b))


static func check(p: Dictionary) -> Array:
	var bad := []
	var sp: Array = p.spine
	# --- bone lengths
	for i in 3:
		_len(bad, "spine %d" % i, sp[i], sp[i + 1], Poses.SPINE)
	var nk: Array = p.neck
	for i in 2:
		_len(bad, "neck %d" % i, nk[i], nk[i + 1], Poses.NECK)
	for s in 2:
		var lg: Array = p.legs[s]
		_len(bad, "thigh %d" % s, lg[0], lg[1], Poses.THIGH)
		_len(bad, "shin %d" % s, lg[1], lg[2], Poses.SHIN)
		_len(bad, "foot %d" % s, lg[2], lg[3], Poses.FOOT)
		var ar: Array = p.arms[s]
		_len(bad, "upper arm %d" % s, ar[0], ar[1], Poses.UPPER)
		_len(bad, "forearm %d" % s, ar[1], ar[2], Poses.FORE)
		_len(bad, "hand %d" % s, ar[2], ar[3], Poses.HAND)
	# --- attachment
	var pelvis: Vector3 = sp[0]
	var chest: Vector3 = sp[3]
	if (nk[0] as Vector3).distance_to(chest) > ROOT_REACH.neck:
		bad.append("neck detached from chest by %.2f m" % (nk[0] as Vector3).distance_to(chest))
	for s in 2:
		var h: float = (p.legs[s][0] as Vector3).distance_to(pelvis)
		if h > ROOT_REACH.hip:
			bad.append("hip %d %.2f m from pelvis" % [s, h])
		var sh: float = (p.arms[s][0] as Vector3).distance_to(chest)
		if sh > ROOT_REACH.shoulder:
			bad.append("shoulder %d %.2f m from chest" % [s, sh])
	var mo: float = (p.cloak_o as Vector3).distance_to(chest)
	if mo > ROOT_REACH.mantle:
		bad.append("mantle root %.2f m from chest" % mo)
	# --- joint ranges
	for i in 2:
		_rom(bad, "spine bend %d" % i, (sp[i + 1] as Vector3) - sp[i], (sp[i + 2] as Vector3) - sp[i + 1], ROM.spine)
	_rom(bad, "neck base", chest - sp[2], (nk[1] as Vector3) - nk[0], ROM.neck_base)
	_rom(bad, "neck bend", (nk[1] as Vector3) - nk[0], (nk[2] as Vector3) - nk[1], ROM.neck)
	_rom(bad, "head turn", (nk[2] as Vector3) - nk[1], p.head_dir, ROM.head)
	var down := pelvis - chest
	for s in 2:
		var lg: Array = p.legs[s]
		_rom(bad, "hip %d" % s, down, (lg[1] as Vector3) - lg[0], ROM.hip)
		_rom(bad, "knee %d" % s, (lg[1] as Vector3) - lg[0], (lg[2] as Vector3) - lg[1], ROM.knee)
		_rom(bad, "ankle %d" % s, (lg[2] as Vector3) - lg[1], (lg[3] as Vector3) - lg[2], ROM.ankle)
		var ar: Array = p.arms[s]
		_rom(bad, "elbow %d" % s, (ar[1] as Vector3) - ar[0], (ar[2] as Vector3) - ar[1], ROM.elbow)
		_rom(bad, "wrist %d" % s, (ar[2] as Vector3) - ar[1], (ar[3] as Vector3) - ar[2], ROM.wrist)
	for s in 2:
		if p.spread[s] < -0.02 or p.spread[s] > 1.6:
			bad.append("finger spread %d = %.2f" % [s, p.spread[s]])
		if p.curl[s] < -0.02 or p.curl[s] > 1.2:
			bad.append("finger curl %d = %.2f" % [s, p.curl[s]])
		var hw: float = p.get("hand_web", [0.0, 0.0])[s]
		if hw < -0.02 or hw > 1.02:
			bad.append("hand web %d = %.2f" % [s, hw])
	for k in RANGES:
		if p.has(k):
			var v: float = p[k]
			if v < RANGES[k][0] - 0.02 or v > RANGES[k][1] + 0.02:
				bad.append("%s = %.2f (range %.2f..%.2f)" % [k, v, RANGES[k][0], RANGES[k][1]])
	# --- bladders: top size, grown from their root
	for i in CreatureBody.SACS:
		var r: Vector3 = p.sac_r[i]
		if maxf(r.x, maxf(r.y, r.z)) > SAC_MAX_R[i] + 0.001 or r.x * r.y * r.z > SAC_MAX_V[i] * 1.01:
			bad.append("bladder %d too big %s (max radius %.2f, volume %.3f)" % [i, r, SAC_MAX_R[i], SAC_MAX_V[i]])
		var off: float = (p.sac_off[i] as Vector3).length()
		var big := maxf(r.x, maxf(r.y, r.z))
		if off > big + SAC_SLACK:
			bad.append("bladder %d floats %.2f m off its root (radius %.2f)" % [i, off, big])
	# --- the light is made in the throat bladder: no glow without it blown up
	var gr: Vector3 = p.sac_r[CreatureBody.GLOW_SAC]
	if p.get("glow", 0.0) > 0.05 and minf(gr.x, minf(gr.y, gr.z)) < 0.045 * p.glow:
		bad.append("glowing with the throat bladder empty (%s)" % gr)
	# --- skin only between anchors
	if p.sheet > 0.01:
		var box: Array = p.sheet_box
		var o := Vector2((p.cloak_o as Vector3).x, (p.cloak_o as Vector3).z)
		for cx in [(box[0] as Vector3).x, (box[1] as Vector3).x]:
			for cz in [(box[0] as Vector3).z, (box[1] as Vector3).z]:
				if o.distance_to(Vector2(cx, cz)) > SHEET_REACH:
					bad.append("sheet corner %.2f m from mantle root" % o.distance_to(Vector2(cx, cz)))
	return bad


## Parts that jump between consecutive frames (1/60 s apart).
static func check_step(a: Dictionary, b: Dictionary) -> Array:
	var bad := []
	var worst := 0.0
	var at := ""
	for k in ["spine", "neck"]:
		for i in (a[k] as Array).size():
			var d: float = (a[k][i] as Vector3).distance_to(b[k][i])
			if d > worst:
				worst = d
				at = "%s %d" % [k, i]
	for k in ["arms", "legs"]:
		for s in 2:
			for i in (a[k][s] as Array).size():
				var d: float = (a[k][s][i] as Vector3).distance_to(b[k][s][i])
				if d > worst:
					worst = d
					at = "%s %d joint %d" % [k, s, i]
	for i in CreatureBody.SACS:
		var d: float = ((a.sac_off[i] as Vector3) - (b.sac_off[i] as Vector3)).length()
		if d > worst:
			worst = d
			at = "bladder %d" % i
	if worst > MAX_STEP:
		bad.append("%s jumps %.2f m in one frame" % [at, worst])
	return bad


static func _len(bad: Array, name: String, a: Vector3, b: Vector3, want: float) -> void:
	var l := a.distance_to(b)
	if absf(l - want) > TOL:
		bad.append("%s is %.3f m (should be %.3f)" % [name, l, want])


static func _rom(bad: Array, name: String, a: Vector3, b: Vector3, lim: float) -> void:
	var d := _deg(a, b)
	if d > lim:
		bad.append("%s bent %.0f deg (limit %.0f)" % [name, d, lim])
