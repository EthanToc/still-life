class_name Poses
extends RefCounted
## How the sitter holds its one tall body: walking, stalking, rearing to
## strike, and folded into each piece of furniture. Front = +Z.
##
## Bone lengths are the same in every pose (`report()` prints them):
##   spine 3 x 0.24, neck 2 x 0.15, thigh 0.62, shin 0.6, foot 0.24,
##   upper arm 0.56, forearm 0.56, hand 0.2 (+ fingers 0.25).
## Standing up straight it is about 2.3 m tall. It almost never does.

const SPINE := 0.24
const NECK := 0.15
const THIGH := 0.62
const SHIN := 0.6
const FOOT := 0.24
const UPPER := 0.56
const FORE := 0.56
const HAND := 0.2
const CLOAK := 0.75


# ------------------------------------------------------------ helpers

## Walk a chain from `start` along directions, each step a fixed length.
static func _chain(start: Vector3, dirs: Array, seg: float) -> Array:
	var pts := [start]
	var p := start
	for d in dirs:
		p = p + (d as Vector3).normalized() * seg
		pts.append(p)
	return pts


## Two-bone reach from `a` toward `target`, the middle joint pushed toward
## `pole`. Returns [a, mid, end] with exact bone lengths.
static func ik(a: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> Array:
	var d := target - a
	var len := clampf(d.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var dir := d.normalized() if d.length() > 0.001 else Vector3.DOWN
	var x := (l1 * l1 - l2 * l2 + len * len) / (2.0 * len)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var p := pole - dir * pole.dot(dir)
	if p.length() < 0.001:
		p = dir.cross(Vector3.RIGHT)
	p = p.normalized()
	return [a, a + dir * x + p * h, a + dir * len]


static func leg(hip: Vector3, ankle: Vector3, knee_pole: Vector3, foot_dir: Vector3) -> Array:
	var c := ik(hip, ankle, THIGH, SHIN, knee_pole)
	c.append((c[2] as Vector3) + foot_dir.normalized() * FOOT)
	return c


static func arm(shoulder: Vector3, wrist: Vector3, elbow_pole: Vector3, hand_dir: Vector3) -> Array:
	var c := ik(shoulder, wrist, UPPER, FORE, elbow_pole)
	c.append((c[2] as Vector3) + hand_dir.normalized() * HAND)
	return c


## The parts every pose shares; poses override what they need.
static func _base(spine: Array, neck_dirs: Array) -> Dictionary:
	var chest: Vector3 = spine[3]
	return {
		"spine": spine,
		"neck": _chain(chest, neck_dirs, NECK),
		"chest_fwd": Vector3(0, 0, 1),
		"chest_r": Vector3(0.17, 0.22, 0.12),
		"belly_r": Vector3(0.12, 0.1, 0.09),
		"head_dir": (neck_dirs[1] as Vector3).normalized(),
		"head_up": Vector3.UP,
		"jaw": 0.0,
		"spread": [0.35, 0.35],
		"curl": [0.4, 0.4],
		"web_sag": 0.15,
		"cloak_len": CLOAK,
		"cloak_o": chest + Vector3(0, -0.05, -0.12),
		# organs, all put away: frill laid back, spines flat, bladders
		# emptied to wattles, no sheet
		"mane": 0.0, "mane_ang": 0.6, "mane_len": 0.32,
		"quills": 0.0, "quill_up": 0.4, "quill_fan": 0.3, "quill_len": 0.22,
		"sac_off": [Vector3(0, 0.06, 0.1), Vector3(0, -0.12, -0.12), Vector3(0, -0.06, 0.06), Vector3.ZERO, Vector3.ZERO],
		"sac_r": [Vector3(0.05, 0.04, 0.035), Vector3(0.05, 0.06, 0.03), Vector3(0.04, 0.035, 0.035), Vector3(0.025, 0.04, 0.025), Vector3(0.025, 0.04, 0.025)],
		"sac_box": 0.0,
		"sheet": 0.0,
		# disguises keep the full mantle web and can open the hand webs;
		# the true-form poses override these
		"web_reach": 1.0, "rib_curl": 0.0, "hand_web": [0.0, 0.0],
		"web_mask": [1.0, 1.0, 1.0, 1.0, 1.0],
		"sheet_box": [Vector3(-0.45, 0, -0.4), Vector3(0.45, 0, 0.4)],
		"sheet_drop": 2.2, "sheet_ragged": 0.0,
		"glow": 0.0, "glow_pulse": 1.0,
	}


## Its own shape: the six ribs up off its back and splayed like the bones
## of a burst umbrella, uneven, hooked over at the ends, skin torn back to
## the roots. `open` 0 = half raised, 1 = fanned right out.
static func _ribs_flayed(open := 0.0) -> Array:
	# wide to both sides and up past the head, so they break its outline
	# from the front: a crown of bone round a thin body
	const JIT := [0.1, -0.07, 0.05, -0.12, 0.09, -0.05]
	var r := []
	for i in 6:
		var a: float = (i - 2.5) * (0.42 + 0.14 * open) + JIT[i]
		r.append(Vector3(sin(a) * (1.25 + open * 0.4), 0.55 + cos(a) * 0.55 - (0.18 if i == 4 else 0.0), -0.35 + open * 0.15))
	return r


static func _flayed(p: Dictionary, open := 0.0) -> void:
	p.cloak = _ribs_flayed(open)
	p.cloak_len = 1.35
	p.web_reach = 0.22
	p.rib_curl = 0.6
	p.web_sag = 0.4


## Six cloak ribs folded down its back.
static func _cloak_folded(open := 0.0) -> Array:
	var r := []
	for i in 6:
		var a := (i - 2.5) * (0.12 + 0.25 * open)
		r.append(Vector3(sin(a) * (0.6 + open), -1.0 + open * 0.6, -0.3 - open * 0.4))
	return r


# ------------------------------------------------------------ moving

## Upright on two legs, stooped, head pushed forward and low, arms hanging
## to its knees. `phase` drives the gait (0 = standing), `stride` is how far
## each foot swings, `lean` tips it forward (it runs bent nearly double).
## `look` turns its head (radians), `twitch` adds small jerks to the neck.
static func walk(phase: float, stride := 0.32, lean := 0.0, look := 0.0, twitch := 0.0) -> Dictionary:
	var moving := stride > 0.01
	var bob := absf(sin(phase)) * 0.05 if moving else 0.0
	var sway := sin(phase) * 0.04 if moving else 0.0
	var pelvis := Vector3(sway, 1.06 - bob - lean * 0.18, 0)
	var spine := _chain(pelvis, [Vector3(0, 1, 0.3 + lean), Vector3(0, 1, 0.55 + lean * 1.5), Vector3(0, 0.7, 0.8 + lean * 2.0)], SPINE)
	# the head hangs lower than its shoulders, pushed forward, face still up
	var nd := [Vector3(0, 0.05 - lean * 0.2, 1), Vector3(sin(look) * 0.8, -0.85 + twitch * 0.3, cos(look))]
	var p := _base(spine, nd)
	p.head_dir = Vector3(sin(look), -0.1 + twitch * 0.4, cos(look)).normalized()
	p.jaw = 0.15 + absf(twitch) * 0.3
	p.head_up = Vector3(sin(twitch * 2.0) * 0.3, 1, 0).normalized()
	var chest: Vector3 = spine[3]
	p.chest_fwd = Vector3(0, -0.3, 1)
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		var ph := phase + (PI if s > 0.0 else 0.0)
		var swing := cos(ph) * stride
		var lift := maxf(sin(ph), 0.0) * (0.12 + stride * 0.3) if moving else 0.0
		var hip := pelvis + Vector3(s * 0.13, -0.03, 0)
		var ankle := Vector3(s * 0.17, 0.1 + lift, swing + lean * 0.1)
		# feet roll: toe down as the foot lifts, flat on the ground
		var toe := Vector3(s * 0.15, -0.3 - lift * 2.0, 1)
		legs.append(leg(hip, ankle, Vector3(s * 0.15, 0, 1), toe))
		# shoulders hunched up high, above the hanging head
		var sh := chest + Vector3(s * 0.2, 0.07, -0.07)
		# long arms swing a little behind the legs, loose at the wrist
		var armswing := -cos(ph - 0.5) * stride * 0.7
		var wrist := sh + Vector3(s * 0.1, -1.02 + lean * 0.25, 0.12 + armswing + lean * 0.3)
		arms.append(arm(sh, wrist, Vector3(s * 0.3, 0, -1), Vector3(s * 0.05, -1, 0.15 + armswing)))
	p.legs = legs
	p.arms = arms
	p.curl = [0.5, 0.5]
	_flayed(p, 0.0)
	return p


## Small signs of life layered on any moving pose, so it never moves like a
## machine: the head drifts and checks around, and every so often the neck
## jerks. Returns Vector2(look, twitch) for walk().
static func life(t: float, seed := 0.0) -> Vector2:
	var look := sin(t * 0.7 + seed) * 0.35 + sin(t * 1.9 + seed * 2.0) * 0.12
	var k := sin(t * 2.3 + seed) * sin(t * 0.41 + seed * 3.0)
	var twitch := pow(maxf(k, 0.0), 6.0) * 2.5 * signf(sin(t * 13.0))
	return Vector2(look, clampf(twitch, -1.0, 1.0))


## Gait speed isn't even: it lurches through each step and hangs at the
## end of it. Multiply the phase rate by this.
static func hitch(phase: float) -> float:
	return 1.0 + 0.45 * sin(phase * 2.0 - 0.6)


## Old name for the gait.
static func crawl(phase: float, stride := 0.32, _lift := 0.16) -> Dictionary:
	return walk(phase, stride)


## Standing still, listening, head tilted. `look` turns the head.
static func listen(look: float, tilt: float) -> Dictionary:
	var p := walk(0.0, 0.0, -0.1, look, 0.0)
	p.head_up = Vector3(sin(tilt), 1, 0).normalized()
	p.spread = [0.6, 0.5]
	return p


## Reared up to strike. Not a scarecrow with its arms out: it rises to its
## full height, then folds forward over you from the hips, so the head comes
## down at your face on its long neck. The arms reach for you low and wide
## with every finger spread, the jaw hangs, and the cloak comes up and
## forward round its shoulders like a hood, so it fills the doorway.
static func rear() -> Dictionary:
	var pelvis := Vector3(0, 1.2, -0.1)
	var spine := _chain(pelvis, [Vector3(0, 1, 0.35), Vector3(0, 0.8, 0.9), Vector3(0, 0.2, 1)], SPINE)
	var p := _base(spine, [Vector3(0.05, -0.2, 1), Vector3(-0.1, -0.7, 1)])
	p.jaw = 1.0
	p.head_dir = Vector3(-0.05, -0.15, 1)
	p.head_up = Vector3(0.45, 1, 0).normalized()  # the head cocked over
	p.chest_fwd = Vector3(0, -0.6, 1)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		legs.append(leg(pelvis + Vector3(s * 0.14, -0.03, 0), Vector3(s * 0.26, 0.1, -0.25 + s * 0.12), Vector3(s * 0.2, 0, 1), Vector3(s * 0.2, -0.3, 1)))
		var sh := chest + Vector3(s * 0.21, 0.04, -0.06)
		# one arm higher than the other: never symmetrical
		var reach := Vector3(s * 0.62, -0.35 + (0.22 if s > 0 else 0.0), 0.75)
		arms.append(arm(sh, sh + reach, Vector3(s * 1.0, 0.4, -0.3), Vector3(s * 0.25, -0.2, 1)))
	p.legs = legs
	p.arms = arms
	p.spread = [1.5, 1.2]
	p.curl = [0.25, 0.45]
	# the cloak: up off the back and wrapped forward round the shoulders
	var cl := []
	for i in 6:
		var a := PI * (0.05 + 0.9 * i / 5.0)
		cl.append(Vector3(cos(a) * 1.4, sin(a) * 0.9 + 0.15, 0.2))
	p.cloak = cl
	p.cloak_len = 0.85
	p.cloak_o = chest + Vector3(0, 0.08, -0.14)
	p.web_sag = 0.3
	p.cloak_len = 1.4
	p.web_reach = 0.25
	p.rib_curl = 0.9
	# frill half-raised and ragged behind the head, hackles up, throat sac
	p.mane = 0.35
	p.mane_ang = 1.15
	p.mane_len = 0.36
	p.quills = 1.0
	p.quill_up = 0.7
	p.quill_fan = 0.45
	p.quill_len = 0.3
	p.sac_r[2] = Vector3(0.08, 0.07, 0.07)
	p.sac_off[2] = Vector3(0, -0.1, 0.06)
	return p


## Standing at full height in the dark, doing nothing: slack, shoulders up
## round its ears, head hung forward and turned a little too far, hands
## hanging below its knees. The pose it holds when it's watching you.
static func stand(look := 0.35) -> Dictionary:
	var pelvis := Vector3(0, 1.12, 0)
	var spine := _chain(pelvis, [Vector3(0.02, 1, 0.12), Vector3(0, 1, 0.35), Vector3(0, 0.6, 0.85)], SPINE)
	var p := _base(spine, [Vector3(0, 0.1, 1), Vector3(sin(look) * 0.7, -0.9, cos(look))])
	p.head_dir = Vector3(sin(look), -0.05, cos(look)).normalized()
	p.head_up = Vector3(-0.35, 1, 0).normalized()
	p.jaw = 0.35
	p.chest_fwd = Vector3(0, -0.25, 1)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		legs.append(leg(pelvis + Vector3(s * 0.13, -0.03, 0), Vector3(s * 0.15, 0.1, s * 0.05), Vector3(s * 0.1, 0, 1), Vector3(s * 0.12, -0.3, 1)))
		var sh := chest + Vector3(s * 0.2, 0.1, -0.08)
		var wrist := sh + Vector3(s * 0.12, -1.06 + (0.06 if s > 0 else 0.0), 0.18)
		arms.append(arm(sh, wrist, Vector3(s * 0.3, 0, -1), Vector3(s * 0.04, -1, 0.1)))
	p.legs = legs
	p.arms = arms
	p.spread = [0.5, 0.3]
	p.curl = [0.2, 0.55]
	_flayed(p, 0.2)
	return p


## Crouched low over the spot it means to become: haunches down, back
## hunched, both hands planted wide on the floor with the webs open, and
## the ribs raised and fanned over its back ready to carry the skin.
## The step between standing and every low disguise.
static func gather() -> Dictionary:
	var pelvis := Vector3(0, 0.5, -0.15)
	var spine := _chain(pelvis, [Vector3(0, 0.7, 0.7), Vector3(0, 0.15, 1), Vector3(0, -0.45, 1)], SPINE)
	var p := _base(spine, [Vector3(0.1, -0.5, 1), Vector3(0.25, -1, 0.5)])
	p.head_dir = Vector3(0.3, -0.8, 0.6).normalized()
	p.head_up = Vector3(0.4, 0.3, 1).normalized()
	p.chest_fwd = Vector3(0, -0.8, 1)
	p.jaw = 0.15
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		# knees up past the hips, splayed like a frog's
		legs.append(leg(pelvis + Vector3(s * 0.13, -0.03, 0), Vector3(s * 0.34, 0.1, -0.05 + s * 0.04), Vector3(s * 0.9, 0.4, 0.5), Vector3(s * 0.3, -0.3, 1)))
		var sh := chest + Vector3(s * 0.2, 0.05, -0.05)
		arms.append(arm(sh, Vector3(s * 0.5, 0.1, 0.55 + (0.08 if s > 0 else 0.0)), Vector3(s * 1.0, 0.5, -0.2), Vector3(s * 0.2, -1, 0.6)))
	p.legs = legs
	p.arms = arms
	p.spread = [1.3, 1.1]
	p.curl = [0.15, 0.3]
	p.hand_web = [0.6, 0.5]
	_flayed(p, 0.7)
	p.cloak_len = 1.1
	p.web_reach = 0.5
	p.rib_curl = 0.4
	return p


## The crouch it goes through on the way into `kind`, or {} if it folds
## straight into it standing up.
static func gather_for(kind: String) -> Dictionary:
	if kind in ["hay_bale", "feed_sack", "covered_table", "laundry", "armchair", "lure", "tarp"]:
		return gather()
	return {}


# ------------------------------------------------------------ disguises

## Blow bladder i up to radii `r`, centred at `centre` (rig space).
static func _sac(p: Dictionary, i: int, centre: Vector3, r: Vector3) -> void:
	var off: Array = (p.sac_off as Array).duplicate()
	var rs: Array = (p.sac_r as Array).duplicate()
	off[i] = centre - CreatureBody.sac_anchor(p, i)
	rs[i] = r
	p.sac_off = off
	p.sac_r = rs


static func get_pose(kind: String) -> Dictionary:
	match kind:
		"lamp": return lamp()
		"plant": return plant()
		"coat_rack": return coat_rack()
		"armchair": return armchair()
		"laundry": return laundry()
		"hay_bale": return hay_bale()
		"feed_sack": return feed_sack()
		"covered_table": return covered_table()
		"scarecrow": return scarecrow()
		"tarp": return tarp()
		"hide_corner": return hide_corner()
		"hide_door": return hide_door()
		"hide_under": return hide_under()
		"prone": return prone()
		"prone_reach": return prone(0.0, 1.0)
		"lamp_lit": return lamp_lit()
		"wall_light": return wall_light()
		"lure": return lure()
	return lamp()


static func skin(kind: String) -> Dictionary:
	match kind:
		"lamp", "lamp_lit":
			return {"torso": "brass", "spine": "brass", "limbs": "brass", "hands": "brass",
				"head": "shade", "ribs": "brass", "web": "brass", "mane": "shade", "quills": "brass", "sacs": "brass"}
		"plant":
			return {"torso": "pot", "spine": "pot", "limbs": "pot", "hands": "leaf",
				"head": "leaf", "ribs": "leaf", "web": "leaf", "mane": "leaf", "quills": "leaf", "sacs": "pot"}
		"coat_rack":
			return {"torso": "coat", "spine": "wood", "limbs": "wood", "hands": "wood",
				"head": "coat", "ribs": "coat", "web": "coat", "mane": "coat2", "quills": "wood", "sacs": "coat"}
		"armchair":
			return {"torso": "dust_sheet", "spine": "dust_sheet", "limbs": "dust_sheet",
				"hands": "dust_sheet", "head": "dust_sheet", "ribs": "dust_sheet", "web": "dust_sheet",
				"mane": "dust_sheet", "quills": "dust_sheet", "sacs": "dust_sheet", "sheet": "dust_sheet"}
		"laundry":
			return {"torso": "sheet", "spine": "sheet", "limbs": "fabric_red", "hands": "fabric_red",
				"head": "sheet", "ribs": "sheet", "web": "sheet", "sacs": "sheet", "sheet": "sheet"}
		"scarecrow":
			# old coat over the trunk and arms, sacking head under a straw
			# hat (the frill), straw for hands, legs the colour of the post
			return {"torso": "coat", "spine": "coat", "limbs": "coat", "hands": "hay",
				"head": "burlap", "ribs": "coat", "web": "coat", "mane": "wicker", "quills": "hay", "sacs": "coat"}
		"hay_bale", "feed_sack", "covered_table", "tarp":
			var mat: String = {"hay_bale": "hay", "feed_sack": "burlap", "covered_table": "tablecloth", "tarp": "tarp"}[kind]
			var d := {}
			for r in ["torso", "spine", "limbs", "hands", "head", "ribs", "web", "mane", "quills", "sacs", "sheet"]:
				d[r] = mat
			return d
		"wall_light":
			# its hide takes the wallpaper; the swollen throat is the glass
			var d := {}
			for r in ["torso", "spine", "limbs", "hands", "head", "ribs", "web", "mane", "quills", "sheet"]:
				d[r] = "wall_hall"
			d["sacs"] = "shade"
			return d
	return {}


## Floor lamp: stands bolt upright and at its full height, legs straight and
## pressed together into the pole, its long feet turned out as the base, arms
## straight down its sides. The cloak's six ribs hang down round the legs as
## a sleeve, the head bows into the top and the frill flares round it as the
## shade, level. The real lamp (tools/blender/build_props.py) is turned to
## this body's own outline.
static func lamp() -> Dictionary:
	var pelvis := Vector3(0, 1.27, 0)
	var spine := _chain(pelvis, [Vector3.UP, Vector3.UP, Vector3.UP], SPINE)
	var p := _base(spine, [Vector3(0, 1, 0.15), Vector3(0, -0.2, 1)])
	p.head_dir = Vector3(0, -1, 0.0)
	p.head_up = Vector3(0, 0, -1)
	p.chest_r = Vector3(0.1, 0.2, 0.08)
	p.belly_r = Vector3(0.07, 0.08, 0.06)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		legs.append(leg(pelvis + Vector3(s * 0.03, -0.03, 0), Vector3(s * 0.025, 0.035, 0), Vector3(0, 0, 1), Vector3(s * 1.0, -0.15, s * 0.35)))
		var sh := chest + Vector3(s * 0.07, -0.08, -0.03)
		arms.append(arm(sh, Vector3(s * 0.05, 0.8, -0.02), Vector3(s * 0.2, 0, -1), Vector3(0, -1, 0)))
	p.legs = legs
	p.arms = arms
	p.spread = [0.0, 0.0]
	p.curl = [0.0, 0.0]
	# the cloak hangs down round the legs, a sleeve to the knees
	var cl := []
	for i in 6:
		var a := TAU * i / 6.0
		cl.append(Vector3(cos(a) * 0.075, -1.0, sin(a) * 0.075))
	p.cloak = cl
	p.cloak_len = 1.4
	p.cloak_o = chest + Vector3(0, 0.02, 0)
	p.web_sag = 0.0
	# the frill flares down round its bowed head: the shade. Its three
	# eyes hang where the bulb would be.
	p.mane = 1.0
	p.mane_ang = 0.62
	p.mane_len = 0.38
	# a bladder half way down blown into the turned knob of the column
	_sac(p, 0, Vector3(0, 1.19, 0), Vector3(0.085, 0.085, 0.085))
	return p


## Its own light (anglerfish): the throat bladder blown up into a ball and
## lit from inside, warm and a little too orange, breathing. These are the
## disguises that are light sources. Rare: it only does it in the dark.

## A floor lamp that's ON: the throat swells under the bowed head inside
## the shade where the bulb would be. Tells: no cord, the power is off, and
## the light swells and dims with its breathing.
static func lamp_lit() -> Dictionary:
	var p := lamp()
	var a := CreatureBody.sac_anchor(p, CreatureBody.GLOW_SAC)
	_sac(p, CreatureBody.GLOW_SAC, a + Vector3(0, -0.1, 0.05), Vector3(0.075, 0.085, 0.075))
	p.glow = 1.0
	p.glow_pulse = 1.0
	return p


## A wall light (porch light, landing sconce): flattened on the wall with
## its throat blown out into a glass globe at head height. Held dead still,
## steady light, no breathing (on a wall it's a still image). Tells: no
## fitting, no switch, the wrong colour of light.
static func wall_light() -> Dictionary:
	var p := wall_flat()
	p.head_dir = Vector3(-0.65, 0.0, -0.76)  # a touch less turned, so it can get there
	var a := CreatureBody.sac_anchor(p, CreatureBody.GLOW_SAC)
	_sac(p, CreatureBody.GLOW_SAC, a + Vector3(0.02, -0.06, 0.1), Vector3(0.095, 0.11, 0.095))
	p.glow = 0.85
	p.glow_pulse = 0.0
	return p


## The lure: crouched low in the dark with its ribs folded flat, head down
## by the floor and the lit throat hanging under its jaw. From across a
## dark room it's a lamp or a candle someone left on the floor. Its face
## is right above it, lit from below, if you walk close enough to see.
static func lure() -> Dictionary:
	var p := gather()
	p.cloak = _cloak_folded(0.0)
	p.cloak_len = 0.75
	p.web_reach = 1.0
	p.rib_curl = 0.0
	p.jaw = 0.05
	var a := CreatureBody.sac_anchor(p, CreatureBody.GLOW_SAC)
	_sac(p, CreatureBody.GLOW_SAC, a + Vector3(0, -0.12, 0.06), Vector3(0.07, 0.08, 0.07))
	p.glow = 0.45
	p.glow_pulse = 1.0
	return p


## Big floor plant, a stout palm in a round-bellied pot: squats right down,
## its belly bladder blown up round its hips as the pot, its knees drawn
## straight up beside its chest as two cut cane stumps, its long arms up and
## back as two thin canes with the fingers spread as fans of leaves, and the
## cloak spread up round them as the star of broad leaves. Head tucked in the
## middle. The real plant (tools/blender/build_props.py) is made to this.
## Its tell: the real pot stands in a saucer.
static func plant() -> Dictionary:
	var pelvis := Vector3(0, 0.22, -0.05)
	var spine := _chain(pelvis, [Vector3(0, 1, 0.05), Vector3(0, 1, 0), Vector3(0, 1, -0.05)], SPINE)
	var p := _base(spine, [Vector3(0, 0.2, 1), Vector3(0, -1, 0.3)])
	p.head_dir = Vector3(0, -1, -0.2)
	p.head_up = Vector3(0, 0, -1)
	# the soft torso squats down into a round pot shape round its folded legs
	p.chest_r = Vector3(0.15, 0.16, 0.14)
	p.belly_r = Vector3(0.16, 0.14, 0.15)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		# knees drawn straight up the chest inside the urn's neck, feet tucked
		# up off the floor inside the belly: nothing pokes out of the pot
		legs.append(leg(pelvis + Vector3(s * 0.11, -0.03, 0), Vector3(s * 0.13, 0.2, 0.11), Vector3(s * 0.2, 1, 0), Vector3(-s * 0.5, 0.3, -0.4)))
	var targets := [Vector3(-0.14, 0.48, 0.05), Vector3(0.13, 0.5, -0.04)]
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var sh := chest + Vector3(s * 0.2, -0.05, -0.02)
		arms.append(arm(sh, chest + targets[i], Vector3(s * 0.25, 0.3, -1.0), Vector3(s * 0.3, 1, 0)))
	p.legs = legs
	p.arms = arms
	p.spread = [1.3, 1.2]
	p.curl = [0.0, 0.05]
	var cl := []
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		# the real plant's leaves rise, then arch out and over, wide
		cl.append(Vector3(cos(a), 0.85, sin(a)))
	p.cloak = cl
	p.cloak_len = 0.95
	p.cloak_o = chest + Vector3(0, -0.1, 0)
	p.rib_curl = 0.2
	p.web_sag = 0.5
	# blows its belly bladder up round its folded legs into the pot: taut,
	# flat-topped and straight-sided like the real clay pot
	_sac(p, 0, Vector3(0, 0.28, -0.02), Vector3(0.26, 0.28, 0.26))
	p.sac_box = 0.45
	# hand webs spread: two broad leaves low in the foliage
	p.hand_web = [1.0, 1.0]
	p.spread = [1.3, 1.3]
	return p


## Coat rack with an old coat thrown over it: stands as the lamp does (the
## pole), its head bowed on top as the knob and the frill opened flat round
## it as the brim of a hat hung on the rack. The cloak's ribs hang down round its
## shoulders and chest with the skin between: the coat, draped over the top.
## Its arms hang just outside it with the forearm bladders blown up long
## round them: the sleeves. The real rack (tools/blender/build_props.py) is
## made to this. Its tell: the long fingers hanging out of the cuffs.
static func coat_rack() -> Dictionary:
	var p := lamp()
	var chest: Vector3 = p.spine[3]
	p.curl = [0.15, 0.15]
	p.spread = [0.0, 0.0]
	# the crown: the frill opened flat and short round the bowed skull
	p.mane = 1.0
	p.mane_ang = PI * 0.5
	p.mane_len = 0.15
	# the coat: the ribs hang round it from the top, skin between
	var cl := []
	for i in 6:
		var a := TAU * i / 6.0 + PI / 6.0
		cl.append(Vector3(cos(a) * 0.3, -1.0, sin(a) * 0.2 + 0.03))
	p.cloak = cl
	p.cloak_len = 1.15
	p.cloak_o = chest + Vector3(0, 0.04, 0.03)
	p.web_reach = 1.0
	p.rib_curl = 0.0
	p.web_sag = 0.04
	# arms just outside the coat, the forearm bladders blown up round them
	var arms := []
	for s in [-1.0, 1.0]:
		var sh := chest + Vector3(s * 0.08, -0.08, -0.02)
		arms.append(arm(sh, Vector3(s * 0.25, 0.86, 0.03), Vector3(s * 0.25, 0, -1), Vector3(s * 0.08, -1, 0)))
	p.arms = arms
	for i in [3, 4]:
		var fa: Array = arms[i - 3]
		var mid: Vector3 = ((fa[1] as Vector3) + fa[2]) * 0.5
		_sac(p, i, mid + Vector3(0, -0.02, 0.0), Vector3(0.062, 0.22, 0.062))
	return p


## Armchair: kneels with its shins flat along the floor (the seat), leans its
## back into the backrest, folds its arms forward as the armrests with the
## hands down to the floor as front legs, and throws the cloak over the lot:
## the dust sheet.
static func armchair() -> Dictionary:
	var pelvis := Vector3(0, 0.42, -0.2)
	var spine := _chain(pelvis, [Vector3(0, 1, -0.55), Vector3(0, 1, -0.4), Vector3(0, 1, -0.1)], SPINE)
	var p := _base(spine, [Vector3(0, -0.2, 1), Vector3(0, -1, 0.4)])
	p.head_dir = Vector3(0, -1, 0.3)
	p.head_up = Vector3(0, 0, -1)
	p.chest_r = Vector3(0.2, 0.2, 0.1)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		var hip := pelvis + Vector3(s * 0.16, -0.03, 0)
		legs.append(leg(hip, Vector3(s * 0.22, 0.07, -0.3), Vector3(0, -0.2, 1), Vector3(0, -0.1, -1)))
		var sh := chest + Vector3(s * 0.24, -0.05, 0)
		arms.append(arm(sh, Vector3(s * 0.4, 0.4, 0.3), Vector3(s * 0.3, 1, -0.4), Vector3(0, -1, 0.1)))
	p.legs = legs
	p.arms = arms
	p.spread = [0.5, 0.5]
	p.curl = [0.2, 0.2]
	p.cloak = _cloak_folded()
	p.cloak_len = 0.4
	p.cloak_o = chest + Vector3(0, 0.0, -0.1)
	# it blows its bladders up into the cushions of a chair: belly the seat,
	# back the backrest, a forearm sac along each arm for the armrests...
	_sac(p, 0, Vector3(0, 0.25, 0.03), Vector3(0.37, 0.19, 0.35))
	_sac(p, 1, Vector3(0, 0.74, -0.3), Vector3(0.39, 0.29, 0.1))
	_sac(p, 3, Vector3(-0.39, 0.5, 0.02), Vector3(0.085, 0.13, 0.35))
	_sac(p, 4, Vector3(0.39, 0.5, 0.02), Vector3(0.085, 0.13, 0.35))
	# the throat sac blown up flat across the top of the back: with the
	# hands propped up at its ends they are the wings of a wing chair
	_sac(p, 2, Vector3(0, 0.96, -0.3), Vector3(0.36, 0.1, 0.085))
	for s in 2:
		var sx := -1.0 if s == 0 else 1.0
		var sh: Vector3 = chest + Vector3(sx * 0.24, -0.05, 0)
		p.arms[s] = arm(sh, Vector3(sx * 0.39, 0.76, -0.16), Vector3(sx, 0.2, -0.2), Vector3(0, 0.45, 1))
	# ...then pulls the skin of its cloak over the lot as the dust sheet,
	# big enough to spill out over the floor round it like the real one's
	p.sac_box = 1.0
	p.sheet = 1.0
	p.sheet_box = [Vector3(-0.58, 0, -0.5), Vector3(0.58, 0, 0.6)]
	p.sheet_ragged = 1.0
	p.sheet_drop = 3.0
	p.sheet_ragged = 1.0
	return p


## Laundry pile: lies curled on its side, knees to chest, and drapes the
## cloak over the heap. Arms flop out like sleeves.
static func _curled() -> Dictionary:
	var pelvis := Vector3(0.25, 0.18, 0)
	var spine := _chain(pelvis, [Vector3(-1, 0.05, 0.25), Vector3(-1, 0.05, -0.1), Vector3(-0.8, 0.0, -0.6)], SPINE)
	var p := _base(spine, [Vector3(0, 0.0, -1), Vector3(0.6, -0.1, -1)])
	p.head_dir = Vector3(0.5, -0.4, -1)
	p.head_up = Vector3(0, 0, 1)
	p.chest_fwd = Vector3(0, 0, 1)
	p.chest_r = Vector3(0.18, 0.15, 0.13)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		var hip := pelvis + Vector3(0, -0.02 + s * 0.05, s * 0.1)
		legs.append(leg(hip, Vector3(0.05, 0.08 + 0.05 * s, 0.25 * s + 0.15), Vector3(-1, 0, 0.6), Vector3(0.6, 0, s * 0.4)))
		var sh := chest + Vector3(0, 0.03 * s, 0.18 * s)
		arms.append(arm(sh, sh + Vector3(0.35, -0.08, 0.55 * s), Vector3(-0.5, 0.5, s), Vector3(0.5, -0.2, s * 0.5)))
	p.legs = legs
	p.arms = arms
	p.spread = [0.3, 0.3]
	p.curl = [0.6, 0.6]
	var cl := []
	for i in 6:
		var a := TAU * i / 5.0 + 0.4
		cl.append(Vector3(cos(a), -0.35, sin(a)))
	p.cloak = cl
	p.cloak_len = 0.62
	p.cloak_o = chest + Vector3(0.12, 0.17, 0.06)
	p.web_sag = 0.18
	return p


## Laundry pile: curled on its side under its own skin pulled loose over
## it like a dropped sheet, three soft bladders blown up unevenly beneath
## for the lumps of clothes. No limbs out: nothing that reads as a body.
static func laundry() -> Dictionary:
	var p := _curled()
	_sac(p, 0, Vector3(0.16, 0.17, 0.08), Vector3(0.3, 0.18, 0.27))
	_sac(p, 1, Vector3(-0.34, 0.13, -0.1), Vector3(0.28, 0.14, 0.25))
	_tuck_arms(p, Vector3(0.1, 0.18, 0.0))
	_sac(p, 3, CreatureBody.sac_anchor(p, 3) + Vector3(0.0, 0.07, 0.08), Vector3(0.2, 0.13, 0.14))
	p.sac_box = 0.0
	p.sheet = 1.0
	p.sheet_box = [Vector3(-0.66, 0, -0.42), Vector3(0.5, 0, 0.42)]
	p.sheet_drop = 1.2
	p.sheet_ragged = 1.0
	return p


## The disguise kit: a curled or crouched body, one or two bladders blown up
## for bulk, and the skin of the mantle pulled over the lot. Each one leaves
## one tell: the bladder under the skin still breathes, very slowly.

## Fold both arms in against the body so the hands end near `at`.
static func _tuck_arms(p: Dictionary, at: Vector3) -> void:
	var arms := []
	for s in 2:
		var sh: Vector3 = p.arms[s][0]
		var side := -1.0 if s == 0 else 1.0
		arms.append(arm(sh, at + Vector3(side * 0.12, 0, 0), Vector3(side, 0.3, 0.2), Vector3(-side * 0.3, -1, 0)))
	p.arms = arms
	p.curl = [1.0, 1.0]


## Hay bale on the barn floor: curled on its side like the laundry pile,
## belly and back sacs blown up square into one block, skin pulled tight.
static func hay_bale() -> Dictionary:
	var p := _curled()
	_sac(p, 0, Vector3(0.0, 0.25, 0.0), Vector3(0.52, 0.24, 0.24))
	_sac(p, 1, Vector3(0.0, 0.25, 0.0), Vector3(0.5, 0.22, 0.22))
	p.sac_box = 1.0
	p.sheet = 1.0
	p.sheet_box = [Vector3(-0.56, 0, -0.27), Vector3(0.56, 0, 0.27)]
	_tuck_arms(p, Vector3(0.15, 0.2, 0.0))
	return p


## A sack of feed slumped against the wall: knelt and folded forward over
## its knees, the belly sac blown round and heavy, skin tied off at the top
## where its neck should be.
static func feed_sack() -> Dictionary:
	var p := _curled()
	_sac(p, 0, Vector3(0.0, 0.36, 0.0), Vector3(0.27, 0.36, 0.22))
	p.sac_box = 0.25
	p.sheet = 1.0
	p.sheet_box = [Vector3(-0.3, 0, -0.25), Vector3(0.3, 0, 0.25)]
	_tuck_arms(p, Vector3(0.0, 0.25, 0.0))
	# one hand pushed up through the middle and clenched: the tied-off neck
	var sh: Vector3 = p.arms[1][0]
	var arms: Array = (p.arms as Array).duplicate()
	arms[1] = arm(sh, Vector3(0.0, 0.66, 0.0), Vector3(0.3, 0.2, 1), Vector3(0, 1, 0))
	p.arms = arms
	_sac(p, 4, CreatureBody.sac_anchor(p, 4) + Vector3(0, 0.1, 0), Vector3(0.09, 0.08, 0.08))
	return p


## A little side table under a cloth: sits down hunched with its knees up,
## back bowed forward so its shoulders are at table height, head tucked
## down underneath, and blows the back bladder out flat and round across
## its shoulders as the top. The skin hangs from the top to the floor.
static func covered_table() -> Dictionary:
	var pelvis := Vector3(0, 0.16, -0.18)
	var spine := _chain(pelvis, [Vector3(0, 1, 0.25), Vector3(0, 0.8, 0.6), Vector3(0, 0.1, 1)], SPINE)
	var p := _base(spine, [Vector3(0, -1, 0.3), Vector3(0, -1, -0.2)])
	p.head_dir = Vector3(0, -0.6, -1).normalized()
	p.head_up = Vector3(0, 0.2, -1).normalized()
	p.chest_fwd = Vector3(0, -0.2, 1)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		legs.append(leg(pelvis + Vector3(s * 0.13, -0.03, 0), Vector3(s * 0.2, 0.06, 0.24), Vector3(s * 0.3, 1, 0.6), Vector3(s * 0.2, -0.4, 1)))
		var sh := chest + Vector3(s * 0.2, 0.0, -0.06)
		# hands down to the floor at the front corners: two of the legs
		arms.append(arm(sh, Vector3(s * 0.26, 0.08, 0.36), Vector3(s * 1.0, 0.3, -0.3), Vector3(0, -1, 0.1)))
	p.legs = legs
	p.arms = arms
	p.spread = [0.2, 0.2]
	p.curl = [0.3, 0.3]
	p.cloak = _cloak_folded(0.3)
	p.cloak_len = 0.6
	p.cloak_o = chest + Vector3(0, 0.05, -0.1)
	_sac(p, 1, chest + Vector3(0, 0.07, -0.15), Vector3(0.3, 0.035, 0.3))
	p.sac_box = 0.0
	p.sheet = 1.0
	var c: Vector3 = chest + Vector3(0, 0, -0.15)
	p.sheet_box = [Vector3(c.x - 0.34, 0, c.z - 0.34), Vector3(c.x + 0.34, 0, c.z + 0.34)]
	return p


## Scarecrow out in the field: bolt upright like the lamp, legs pressed
## together into the post, arms straight out from the shoulders along an
## invisible crossbar with the hands hanging limp off the ends, head hung
## forward on its chest. The ribs fold down its back and the web hangs off
## them as the tails of an old coat; the frill opens flat round the skull
## as the brim of a hat; the belly bladder fills the coat out like stuffing.
## It barely has to fold: it's the one thing outside already its shape.
static func scarecrow() -> Dictionary:
	var pelvis := Vector3(0, 1.29, 0)
	var spine := _chain(pelvis, [Vector3.UP, Vector3(0, 1, 0.04), Vector3(0, 1, 0.08)], SPINE)
	var p := _base(spine, [Vector3(0, 1, 0.35), Vector3(0, -0.3, 1)])
	p.head_dir = Vector3(0.12, -0.75, 0.65).normalized()
	p.head_up = Vector3(0, 0.65, 0.75).normalized()
	p.chest_r = Vector3(0.15, 0.2, 0.1)
	p.chest_fwd = Vector3(0, -0.1, 1)
	p.jaw = 0.05
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		legs.append(leg(pelvis + Vector3(s * 0.04, -0.03, 0), Vector3(s * 0.04, 0.05, 0.02), Vector3(0, 0, 1), Vector3(s * 0.15, -0.35, 1)))
		var sh := chest + Vector3(s * 0.2, -0.02, -0.04)
		# one arm droops a little lower than the other, like a stuffed sleeve
		var wrist := sh + Vector3(s * 1.1, -0.1 - (0.05 if s > 0 else 0.0), 0.02)
		arms.append(arm(sh, wrist, Vector3(0, -1, -0.3), Vector3(s * 0.15, -1, 0.05)))
	p.legs = legs
	p.arms = arms
	p.spread = [0.25, 0.2]
	p.curl = [0.45, 0.6]
	var cl := []
	for i in 6:
		var a := TAU * i / 6.0 + PI / 6.0
		cl.append(Vector3(cos(a) * 0.32, -1.0, sin(a) * 0.22 + 0.02))
	p.cloak = cl
	p.cloak_len = 0.85
	p.cloak_o = chest + Vector3(0, 0.02, 0.0)
	p.web_reach = 1.0
	p.web_sag = 0.08
	p.rib_curl = 0.0
	p.mane = 1.0
	p.mane_ang = PI * 0.5
	p.mane_len = 0.17
	_sac(p, 0, CreatureBody.sac_anchor(p, 0) + Vector3(0, 0.1, 0.06), Vector3(0.16, 0.2, 0.1))
	# the forearm bladders stuff the sleeves out along the bar
	for i in [3, 4]:
		var fa: Array = arms[i - 3]
		_sac(p, i, ((fa[1] as Vector3) + fa[2]) * 0.5 + Vector3(0, 0.01, 0), Vector3(0.2, 0.055, 0.055))
	p.sac_box = 0.0
	return p


## A tarpaulin thrown over a woodpile or a machine: curled low like the
## laundry pile but longer, both big bladders blown up into two uneven
## humps, the skin pulled over the lot and hanging stiff at the edges.
static func tarp() -> Dictionary:
	var p := _curled()
	_sac(p, 0, Vector3(0.22, 0.27, 0.04), Vector3(0.42, 0.27, 0.32))
	_sac(p, 1, Vector3(-0.4, 0.22, -0.04), Vector3(0.4, 0.22, 0.3))
	_tuck_arms(p, Vector3(0.1, 0.2, 0.0))
	p.sac_box = 0.45
	p.sheet = 1.0
	p.sheet_box = [Vector3(-0.78, 0, -0.42), Vector3(0.62, 0, 0.42)]
	p.sheet_drop = 1.0
	p.sheet_ragged = 0.25
	return p


# ------------------------------------------------------------ the mantle

## How it carries the six back ribs, like a peacock with its tail:
##   folded     laid flat down its back, skin drawn in: from the front it
##              is just a tall thin thing walking about on two legs
##   spiky      raised bare and splayed, skin torn back to the roots
##   mane       fanned right out with the skin spread to the tips: one
##              huge round ruff behind its head
##   sectioned  fanned, but only some gaps spread (`mask`, 5 gaps), the
##              rest bare: a broken, sectioned mane
const RIB_MODES := ["folded", "spiky", "mane", "sectioned"]
const SECTIONS := [[1.0, 0.0, 1.0, 0.0, 1.0], [0.0, 1.0, 1.0, 1.0, 0.0], [1.0, 1.0, 0.0, 1.0, 1.0], [0.0, 0.0, 1.0, 0.0, 0.0]]


static func ribs_mode(p: Dictionary, mode: String, mask: Array = SECTIONS[0]) -> void:
	match mode:
		"folded":
			p.cloak = _cloak_folded(0.0)
			p.cloak_len = 0.75
			p.web_reach = 0.15
			p.rib_curl = 0.1
			p.web_sag = 0.1
			p.web_mask = [1.0, 1.0, 1.0, 1.0, 1.0]
		"spiky":
			_flayed(p, 0.55)
			p.web_reach = 0.0
			p.rib_curl = 0.25
			p.web_mask = [0.0, 0.0, 0.0, 0.0, 0.0]
		"mane", "sectioned":
			# a full fan, round behind the head and shoulders, tips straight
			var cl := []
			for i in 6:
				var a := PI * (0.08 + 0.84 * i / 5.0)
				cl.append(Vector3(cos(a) * 1.2, sin(a) * 1.0 + 0.25, -0.25))
			p.cloak = cl
			p.cloak_len = 1.3
			p.web_reach = 1.0
			p.rib_curl = 0.05
			p.web_sag = 0.12
			p.web_mask = [1.0, 1.0, 1.0, 1.0, 1.0] if mode == "mane" else mask.duplicate()


# ------------------------------------------------------------ hiding

## Not every time a disguise: sometimes it just hides, in its own skin,
## somewhere you didn't look. Wall behind it = -Z, open room = +Z. Each one
## leaves a tell for anyone who checks corners: the hand you can see, a rib
## tip over its shoulder, and the breathing.
const HIDES := ["hide_corner", "hide_door", "hide_under"]


## Crammed into the corner beside a doorway: sat with its back to the wall,
## knees up to its chest, head pushed down between them, one arm round its
## shins. Tells: the other hand flat on the floor beside it with every long
## finger spread, and two rib tips sticking up past its shoulders.
static func hide_corner() -> Dictionary:
	var pelvis := Vector3(0, 0.2, -0.12)
	var spine := _chain(pelvis, [Vector3(0, 1, 0.05), Vector3(0, 1, 0.2), Vector3(0, 0.55, 0.85)], SPINE)
	var p := _base(spine, [Vector3(0, -0.4, 1), Vector3(0, -1, 0.25)])
	p.head_dir = Vector3(0, -0.85, 0.5).normalized()
	p.head_up = Vector3(0, 0.5, 1).normalized()
	p.chest_fwd = Vector3(0, -0.5, 1)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		legs.append(leg(pelvis + Vector3(s * 0.12, -0.03, 0), Vector3(s * 0.15, 0.06, 0.3), Vector3(s * 0.2, 1, 0.6), Vector3(s * 0.15, -0.3, 1)))
		var sh := chest + Vector3(s * 0.2, 0.0, -0.06)
		if s < 0:
			# round the shins
			arms.append(arm(sh, Vector3(0.1, 0.38, 0.42), Vector3(-1, 0, 0.3), Vector3(1, -0.2, 0.1)))
		else:
			# the tell: flat on the floor beside it, fingers splayed
			arms.append(arm(sh, Vector3(0.45, 0.05, 0.12), Vector3(1, 0.3, -0.3), Vector3(0.5, -0.25, 0.6)))
	p.legs = legs
	p.arms = arms
	p.spread = [0.2, 1.4]
	p.curl = [0.9, 0.1]
	var cl := []
	for i in 6:
		var a := (i - 2.5) * 0.22
		if i == 1 or i == 4:
			cl.append(Vector3(sin(a) * 0.6, 1.0, -0.25))   # the two that show
		else:
			cl.append(Vector3(sin(a) * 0.5, -1.0, -0.35))
	p.cloak = cl
	p.cloak_len = 0.7
	p.cloak_o = chest + Vector3(0, -0.04, -0.12)
	p.web_reach = 0.25
	p.rib_curl = 0.5
	p.web_sag = 0.3
	return p


## Stood flat to the wall beside a doorway, where the door would swing back
## over it: tall, thin, legs together, ribs folded flat down its back, head
## turned along the wall toward the gap. Tell: one hand up by its face with
## its long fingers curled round the edge of the door frame (at local +X).
static func hide_door() -> Dictionary:
	var pelvis := Vector3(0, 1.12, -0.16)
	var spine := _chain(pelvis, [Vector3(0, 1, 0), Vector3(0, 1, 0.02), Vector3(0, 1, 0.06)], SPINE)
	var p := _base(spine, [Vector3(0.1, 1, 0.1), Vector3(0.6, 0.15, 0.5)])
	p.head_dir = Vector3(0.75, -0.1, 0.4).normalized()
	p.head_up = Vector3(0, 1, 0)
	p.chest_fwd = Vector3(0, 0, 1)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		legs.append(leg(pelvis + Vector3(s * 0.12, -0.03, 0), Vector3(s * 0.08, 0.06, -0.13), Vector3(0, 0, 1), Vector3(s * 0.1, -0.3, 1)))
		var sh := chest + Vector3(s * 0.2, 0.0, -0.02)
		if s > 0:
			# up past its face to the frame, fingers hooked round the edge
			arms.append(arm(sh, Vector3(0.5, 1.82, -0.1), Vector3(0.3, -1, -0.5), Vector3(0.5, 0.1, 0.8)))
		else:
			arms.append(arm(sh, Vector3(-0.24, 0.98, -0.14), Vector3(-0.3, 0, -1), Vector3(-0.05, -1, 0.05)))
	p.legs = legs
	p.arms = arms
	p.spread = [0.1, 0.3]
	p.curl = [0.2, 1.1]
	p.cloak = _cloak_folded(0.0)
	p.cloak_len = 0.75
	p.cloak_o = chest + Vector3(0, -0.04, -0.1)
	p.web_reach = 1.0
	p.web_sag = 0.1
	return p


## Under the bed, flat on its belly with its ribcage squeezed down to fit,
## knees out to the sides like a frog. Tell: one arm stretched out the end
## so its long fingers lie on the floor just past the edge of the bed.
static func hide_under() -> Dictionary:
	var pelvis := Vector3(0, 0.09, -0.5)
	var spine := _chain(pelvis, [Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0.02, 1)], SPINE)
	var p := _base(spine, [Vector3(0, 0.02, 1), Vector3(0, -0.05, 1)])
	p.head_dir = Vector3(0, -0.1, 1).normalized()
	p.head_up = Vector3(0, 1, 0.1).normalized()
	p.chest_fwd = Vector3(0, -1, 0.1)
	p.chest_r = Vector3(0.2, 0.08, 0.15)
	p.belly_r = Vector3(0.12, 0.06, 0.09)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		legs.append(leg(pelvis + Vector3(s * 0.12, 0.0, 0), Vector3(s * 0.5, 0.05, -0.95), Vector3(s * 1.0, 0.15, 0.2), Vector3(s * 0.2, 0.0, -1)))
		var sh := chest + Vector3(s * 0.2, 0.0, -0.02)
		if s > 0:
			arms.append(arm(sh, Vector3(0.24, 0.04, 1.02), Vector3(0.6, 0.3, 0), Vector3(0.05, -0.15, 1)))
		else:
			arms.append(arm(sh, Vector3(-0.32, 0.05, 0.32), Vector3(-1, 0.2, -0.2), Vector3(0.2, -0.2, 1)))
	p.legs = legs
	p.arms = arms
	p.spread = [0.3, 1.2]
	p.curl = [0.6, 0.15]
	var cl := []
	for i in 6:
		var a := (i - 2.5) * 0.2
		cl.append(Vector3(sin(a), 0.02, -1))
	p.cloak = cl
	p.cloak_len = 0.6
	p.cloak_o = chest + Vector3(0, 0.05, -0.1)
	p.web_reach = 1.0
	p.web_sag = 0.05
	return p


## Crawling under the floorboards: belly a hand off the dirt, ribs folded
## flat down its back, elbows and knees splayed out to the sides like a
## lizard's so its whole height stays under 0.65 m. `phase` drives the crawl
## (diagonal pairs, like a newt: left hand with right foot). It is slow like
## this, every limb has to find room. `reach` 0..1 takes the right arm off
## the dirt and straight up (through a trapdoor overhead), and at the top
## the hand turns over and lays its fingers flat on the floor above, out
## in front of it.
## Where the middle of a trapdoor must be (rig space, body facing +Z) for
## prone(_, reach) to pass the whole arm through it without touching the boards.
const REACH_HOLE := Vector3(0.33, 0.0, 0.2)


static func prone(phase := 0.0, reach := 0.0) -> Dictionary:
	var moving := phase != 0.0
	var sway := sin(phase) * 0.05 if moving else 0.0
	var pelvis := Vector3(sway, 0.24, -0.5)
	# reaching, it rears its chest up off the dirt on the other elbow
	var spine := _chain(pelvis, [Vector3(-sway, 0.12, 1), Vector3(-sway, 0.06 + reach * 0.2, 1), Vector3(0, 0.04 + reach * 0.6, 1)], SPINE)
	var up := reach * 0.6
	var p := _base(spine, [Vector3(0, 0.05 + up * 0.5, 1), Vector3(0, -0.1 + up, 1)])
	p.head_dir = Vector3(0, -0.1 + up, 1).normalized()
	p.head_up = Vector3(0, 1, 0.1 - up).normalized()
	p.chest_fwd = Vector3(0, -1, 0.15)
	p.chest_r = Vector3(0.2, 0.09, 0.15)
	p.belly_r = Vector3(0.12, 0.07, 0.09)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		# diagonal pairs: this side's foot moves with the other side's hand
		var ph: float = phase + (PI if s > 0 else 0.0)
		var swing := sin(ph) * 0.22 if moving else 0.0
		var lift := maxf(cos(ph), 0.0) * 0.06 if moving else 0.0
		# knees out flat to the sides, not up: they'd hit the joists
		legs.append(leg(pelvis + Vector3(s * 0.12, 0.0, 0), Vector3(s * 0.62, 0.06 + lift, -0.78 + swing), Vector3(s * 0.3, -0.3, 1), Vector3(s * 0.25, 0.02, -1)))
		var sh := chest + Vector3(s * 0.2, 0.0, -0.02)
		var hswing := -swing
		var hlift := maxf(-cos(ph), 0.0) * 0.06 if moving else 0.0
		var planted := Vector3(s * 0.44, 0.07 + hlift, chest.z + 0.38 + hswing)
		if s > 0 and reach > 0.0:
			# up through the hatch; past half way the wrist bends and the
			# fingers come down flat on the boards above
			# first straight up, forearm out into the room, fingers spread
			# feeling the air; then over and down, the hand laid flat on
			# the boards beside the hole with its fingers out across them
			var top_a := sh + Vector3(0.05, 1.07, 0.1)
			# wrist just above the boards (floor level is 1.0 m above the
			# dirt), elbow folded back under them so nothing goes through
			var top_b := Vector3(sh.x + 0.1, 1.04, sh.z + 0.25)
			var w := planted.lerp(top_a, smoothstep(0.0, 0.6, reach)).lerp(top_b, smoothstep(0.65, 1.0, reach))
			var hd := Vector3(0.5, -0.25, 0.6).lerp(Vector3(0, 1, 0.1), smoothstep(0.0, 0.3, reach)).lerp(Vector3(0.25, -0.05, 1), smoothstep(0.65, 1.0, reach))
			arms.append(arm(sh, w, Vector3(0.3, -0.4, -1).lerp(Vector3(0, -0.6, -1), smoothstep(0.65, 1.0, reach)), hd))
		else:
			arms.append(arm(sh, planted, Vector3(s * 0.3, 0.2, -1), Vector3(s * 0.3, -0.1, 1)))
	p.legs = legs
	p.arms = arms
	p.spread = [0.6, 0.8 + reach * 0.8]
	p.hand_web = [0.0, reach * 0.8]  # the reaching hand opens into its paddle
	p.curl = [0.3, 0.3 - reach * 0.2]
	var cl := []
	for i in 6:
		var a := (i - 2.5) * 0.2
		cl.append(Vector3(sin(a) * 0.9, 0.08, -1))
	p.cloak = cl
	p.cloak_len = 0.62
	p.cloak_o = chest + Vector3(0, 0.05, -0.1)
	p.web_reach = 1.0
	p.web_sag = 0.05
	return p


## Flattened against a wall (wall behind it, room in front = +Z): stands
## spread like something pinned there, arms up and out, legs apart, the head
## turned into the corner and the cloak spread flat around its shoulders.
static func wall_flat() -> Dictionary:
	var z := 0.07
	var pelvis := Vector3(0, 1.08, z)
	var spine := _chain(pelvis, [Vector3.UP, Vector3.UP, Vector3(-0.1, 1, 0)], SPINE)
	var p := _base(spine, [Vector3(-0.6, 1, 0), Vector3(-1, 0.3, 0)])
	p.head_dir = Vector3(-0.3, 0, -1)
	p.head_up = Vector3(-0.3, 1, 0)
	p.chest_r = Vector3(0.18, 0.22, 0.06)
	p.belly_r = Vector3(0.12, 0.1, 0.05)
	var chest: Vector3 = spine[3]
	var legs := []
	var arms := []
	for s in [-1.0, 1.0]:
		legs.append(leg(pelvis + Vector3(s * 0.14, -0.03, 0), Vector3(s * 0.46, 0.14, z), Vector3(s * 1.0, 0.3, 0), Vector3(s * 0.6, -0.4, 0)))
		var sh := chest + Vector3(s * 0.21, -0.05, 0)
		arms.append(arm(sh, sh + Vector3(s * 0.72, 0.5, 0), Vector3(s * 0.2, -1, 0), Vector3(s * 0.5, 1, 0)))
	p.legs = legs
	p.arms = arms
	p.spread = [1.2, 1.2]
	p.curl = [0.0, 0.0]
	var cl := []
	for i in 6:
		var a := PI * (-0.25 + 1.5 * i / 5.0)
		cl.append(Vector3(cos(a), sin(a), 0))
	p.cloak = cl
	p.cloak_len = 0.7
	p.cloak_o = chest + Vector3(0, 0.0, 0)
	p.web_sag = 0.08
	return p


## Prints bone lengths per pose, to keep the body honest.
static func report() -> void:
	for k in ["lamp", "plant", "coat_rack", "armchair", "laundry", "walk", "rear", "wall"]:
		var p: Dictionary
		match k:
			"walk": p = walk(0.7)
			"rear": p = rear()
			"wall": p = wall_flat()
			_: p = get_pose(k)
		var l := []
		for c in p.legs + p.arms:
			l.append("%.2f/%.2f" % [(c[0] as Vector3).distance_to(c[1]), (c[1] as Vector3).distance_to(c[2])])
		var top := 0.0
		for c in p.arms:
			top = maxf(top, (c[3] as Vector3).y)
		print("%s: limbs %s head y %.2f hands y %.2f" % [k, l, (p.neck[2] as Vector3).y, top])


## Collision footprint per disguise: [size, centre].
const FOOTPRINT := {
	"lamp": [Vector3(0.45, 2.0, 0.45), Vector3(0, 1.0, 0)],
	"plant": [Vector3(0.8, 1.95, 0.8), Vector3(0, 0.975, 0)],
	"coat_rack": [Vector3(0.62, 2.2, 0.5), Vector3(0, 1.1, 0)],
	"armchair": [Vector3(0.95, 1.0, 0.85), Vector3(0, 0.5, -0.05)],
	"laundry": [Vector3(0.9, 0.5, 0.8), Vector3(0, 0.25, 0)],
	"scarecrow": [Vector3(0.45, 2.1, 0.4), Vector3(0, 1.05, 0)],
	"tarp": [Vector3(1.4, 0.6, 0.85), Vector3(-0.08, 0.3, 0)],
	"hay_bale": [Vector3(1.1, 0.8, 0.6), Vector3(0, 0.4, 0)],
	"feed_sack": [Vector3(0.6, 0.8, 0.5), Vector3(0, 0.4, 0)],
	"covered_table": [Vector3(1.0, 0.9, 0.7), Vector3(0, 0.45, 0)],
	"hide_corner": [Vector3(0.7, 1.0, 0.7), Vector3(0, 0.5, 0.05)],
	"hide_door": [Vector3(0.6, 2.0, 0.4), Vector3(0, 1.0, -0.1)],
	"hide_under": [Vector3(0.9, 0.2, 1.4), Vector3(0, 0.1, -0.3)],
	"lamp_lit": [Vector3(0.45, 2.0, 0.45), Vector3(0, 1.0, 0)],
	"wall_light": [Vector3(1.6, 2.0, 0.25), Vector3(0, 1.0, 0.1)],
	"lure": [Vector3(0.9, 0.8, 1.0), Vector3(0, 0.4, 0.1)],
}
## Disguises that give off their own light.
const LIGHTS := ["lamp_lit", "wall_light", "lure"]
