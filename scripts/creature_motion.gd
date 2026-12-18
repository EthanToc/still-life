class_name CreatureMotion
extends RefCounted
## How the sitter's body really moves, between the pose the AI asks for and
## the joints. Nothing snaps: every part chases the asked-for pose on its
## own spring (quick out of a hold, a small overshoot, a settle), the hips
## first and the fingertips last. Then the body meets the house:
##   feet     planted on the floor where they land; one steps when the body
##            has walked away from it, so they never slide. The gait clock
##            (`phase`) runs off the steps, so the lurch, the bob and the arm
##            swing follow the feet.
##   hands    reach out to walls, door jambs, corners and table tops it
##            passes close to. Sometimes a hand grips and hangs on while the
##            body goes by (always in a doorway: it pulls itself through),
##            sometimes it drags along the surface, sometimes it leaves it.
##            `feel()` sends a hand to search a spot (a wardrobe door, the
##            edge of a bed) and stroke over it.
##   doorways it folds its back ribs down flat and ducks to fit through a
##            narrow gap, then unfurls them on the far side with a shudder.
##   things   a hand trails over table tops and chair backs it passes; a
##            lamp, a coat rack or a table it brushes or leans on rocks on
##            its base and settles. `events` says what it touched, for sounds.
## The result keeps the rig rule: chains are sprung as directions and
## rebuilt at exact lengths, and no joint moves faster than its muscles.
## Follows tools/blender/anim.py (the baked clips use the same springs).

## (speed Hz, damping (<1 overshoots), response) per part
const SPRING := {
	"pelvis": Vector3(1.6, 0.9, 0.0), "spine": Vector3(2.0, 0.75, 0.5),
	"neck": Vector3(3.5, 0.55, 1.4), "head": Vector3(3.5, 0.55, 1.4),
	"arms": Vector3(2.4, 0.6, 0.8), "legs": Vector3(2.6, 0.8, 0.3),
	"fingers": Vector3(5.0, 0.45, 2.0), "ribs": Vector3(2.8, 0.5, 1.0),
	"sacs": Vector3(1.2, 0.45, 0.0), "jaw": Vector3(6.0, 0.35, 1.0),
	"frill": Vector3(3.0, 0.5, 1.0), "other": Vector3(3.0, 0.7, 0.5),
}
## Walking: the gait itself is fast, so the trunk and limbs follow it closely.
const GAIT := {
	"pelvis": Vector3(6.0, 0.8, 0.0), "spine": Vector3(5.0, 0.7, 0.3),
	"arms": Vector3(4.0, 0.55, 0.6), "legs": Vector3(8.0, 0.8, 0.0),
}
## The strike: no wind-up, a dart, overshooting at you.
const STRIKE := {
	"pelvis": Vector3(4.0, 0.7, 0.0), "spine": Vector3(5.0, 0.6, 0.5),
	"neck": Vector3(8.0, 0.4, 1.2), "head": Vector3(8.0, 0.4, 1.2),
	"arms": Vector3(7.0, 0.45, 1.0), "legs": Vector3(5.0, 0.7, 0.3),
	"fingers": Vector3(9.0, 0.4, 1.5), "ribs": Vector3(5.0, 0.45, 1.2),
	"jaw": Vector3(9.0, 0.35, 1.0), "frill": Vector3(6.0, 0.45, 1.0),
}
const MAX_STEP := 0.092       # m per 1/60 s (the rig rule allows 0.1)
const CHAINS := {"spine": [Poses.SPINE, Poses.SPINE, Poses.SPINE], "neck": [Poses.NECK, Poses.NECK],
	"arms.0": [Poses.UPPER, Poses.FORE, Poses.HAND], "arms.1": [Poses.UPPER, Poses.FORE, Poses.HAND],
	"legs.0": [Poses.THIGH, Poses.SHIN, Poses.FOOT], "legs.1": [Poses.THIGH, Poses.SHIN, Poses.FOOT]}
const WORLD := 1              # walls and furniture (Props.LAYER_WORLD)
const SHOULDER_H := 1.35      # where it feels for walls
const DOOR_W := 1.5           # narrower than this, it folds up to get through
## Props it can rock by brushing past or leaning on (Props.build names the
## node after its type), and how far a knock rocks them (rad/s).
const ROCKS := {"lamp": 1.4, "coat_rack": 1.5, "plant": 0.9, "phone_table": 0.7, "table": 0.35,
	"coffee_table": 0.4, "armchair": 0.15, "laundry": 0.5, "sink": 0.1, "tv": 0.3}
const SOFT := ["plant", "armchair", "laundry"]

var body: CreatureBody
var pose := {}
var phase := 0.0              # the gait clock, advanced by the steps
var landed := 0               # footfalls so far (for footstep sounds)
var squeeze := 0.0            # 0 open .. 1 folded tight in a doorway
var unfurled := 0             # times it has unfurled out of a doorway (for sounds)
var events: Array = []        # [what, where, prop]: "knock", "touch", "scrape", "squeeze" (the owner plays them and clears it)

var _s := {}                  # path -> [y, yd, xp]
var _hist := {}               # path -> [[t, target], ...] for the root-to-tip lag
var _clock := 0.0
var _prev := {}               # last frame as shown
var _sprung := {}             # last frame as the springs left it
var _feet_w := 0.0
var _hands_w := 0.0
var _vel := Vector3.ZERO
var _last_pos := Vector3.INF
var _plant: Array = [Vector3.ZERO, Vector3.ZERO]
var _from: Array = [Vector3.ZERO, Vector3.ZERO]
var _to: Array = [Vector3.ZERO, Vector3.ZERO]
var _sw: Array = [-1.0, -1.0]  # swing progress, -1 = planted
var _dur: Array = [0.3, 0.3]
var _since_step := 0.0
var _grip: Array = [null, null]
var _grip_n: Array = [Vector3.ZERO, Vector3.ZERO]
var _grip_at: Array = [Vector3.ZERO, Vector3.ZERO]   # kept while the hand lets go
var _drag: Array = [false, false]      # sliding along the surface, not gripping it
var _drag_w: Array = [0.0, 0.0]        # how much the hand lies as dragging (eased)
var _drag_t: Array = [0.0, 0.0]        # how long it keeps dragging before it lifts the hand
var _scraped: Array = [0.0, 0.0]       # distance dragged since the last scrape sound
var _feel_at := Vector3.ZERO           # a spot it's searching with one hand (feel())
var _feel_n := Vector3.ZERO
var _feel_t := 0.0
var _feel_hand := 0
var _grip_w: Array = [0.0, 0.0]
var _grip_cd: Array = [0.0, 0.0]
var _squeeze_to := 0.0
var _rock := {}               # prop node -> {base, a, v, cd}
var _clear_t := 1.0
var _shudder := 0.0


func _init(b: CreatureBody) -> void:
	body = b


# ------------------------------------------------------------ driving it

## Put the body straight into `p` (it was already there: a disguise, a
## teleport). Springs come to rest and the feet plant where they are.
func snap(p: Dictionary) -> void:
	var flat := _to_dirs(_flatten(p))
	_s.clear()
	_hist.clear()
	for k in flat:
		_s[k] = [flat[k], flat[k] * 0.0, flat[k]]
	_prev = _flatten(p)
	_sprung = _prev.duplicate()
	_feet_w = 0.0
	_hands_w = 0.0
	_grip = [null, null]
	_grip_w = [0.0, 0.0]
	squeeze = 0.0
	_squeeze_to = 0.0
	_clear_t = 1.0
	_last_pos = Vector3.INF
	body.apply(p)
	pose = body.pose
	_plant_here()


## One frame: the body chases `target`. `feet` 1 = standing on its feet
## (plant them, step, reach for walls); 0 = the pose places them itself (a
## disguise, a crouch). `springs` overrides parts' springs (GAIT, STRIKE).
func drive(delta: float, target: Dictionary, feet := 0.0, springs := {}) -> Dictionary:
	if _s.is_empty():
		snap(target)
		return pose
	var dt := clampf(delta, 1.0 / 240.0, 1.0 / 20.0)
	_clock += dt
	var g := body.global_transform
	if _last_pos != Vector3.INF:
		var v := (g.origin - _last_pos) / dt
		v.y = 0.0
		_vel = _vel.lerp(v, minf(dt * 12.0, 1.0))
	_last_pos = g.origin
	_feet_w = move_toward(_feet_w, feet, dt * 2.5)
	_hands_w = move_toward(_hands_w, feet, dt * 2.5)
	_doorway(dt, g)
	_brush(dt, g)
	var want := _squeezed(target) if squeeze > 0.001 else target
	if _shudder > 0.0:
		want = _shake(want)
	var flat := _to_dirs(_flatten(want))
	var out := {}
	for k in flat:
		var x = _lagged(k, flat[k])
		if not _s.has(k):
			_s[k] = [x, x * 0.0, x]
		var prm: Vector3 = springs.get(_part(k), SPRING[_part(k)])
		out[k] = _spring(_s[k], x, prm, dt)
	var most := MAX_STEP * dt * 60.0
	out = _enforce(_from_dirs(out))
	if not _sprung.is_empty():
		out = _limit(out, _sprung, most)
	_sprung = out
	var p: Dictionary = _unflatten(want, out)
	if _feet_w > 0.0:
		_feet(dt, g, p)
	if _hands_w > 0.0:
		_hands(dt, g, p)
	if _feet_w > 0.0 or _hands_w > 0.0:
		# the feet and hands, too, move no faster than its muscles
		var f := _limit(_flatten(p), _prev, most * 0.95)
		p = _unflatten(want, f)
	_prev = _flatten(p)
	body.apply(p)
	pose = p
	return p


## The walking pose at this speed, on the gait clock the feet keep: slow
## and stooped when it prowls, bent nearly double when it runs. `look` and
## `twitch` are its signs of life (Poses.life).
func walk_pose(speed: float, look := 0.0, twitch := 0.0) -> Dictionary:
	var stride := stride_for(speed)
	var lean := clampf((speed - 1.5) * 0.3, 0.0, 0.6)
	return Poses.walk(phase, stride if speed > 0.05 else 0.0, lean, look, twitch)


static func stride_for(speed: float) -> float:
	return 0.3 if speed < 1.8 else (0.4 if speed < 3.0 else 0.46)


# ------------------------------------------------------------ springs

static func _spring(st: Array, x, prm: Vector3, dt: float):
	var k1 := prm.y / (PI * prm.x)
	var k2 := 1.0 / pow(TAU * prm.x, 2.0)
	var k3 := prm.z * prm.y / (TAU * prm.x)
	var xd = (x - st[2]) / dt
	st[2] = x
	var k2s := maxf(k2, maxf(dt * dt / 2.0 + dt * k1 / 2.0, dt * k1))
	st[0] = st[0] + st[1] * dt
	st[1] = st[1] + (x + xd * k3 - st[0] - st[1] * k1) * (dt / k2s)
	return st[0]


## The target as it was `lag` seconds ago: the hips lead, the tips follow.
func _lagged(k: String, x):
	var lag := _lag(k)
	if lag <= 0.0:
		return x
	if not _hist.has(k):
		_hist[k] = []
	var h: Array = _hist[k]
	h.append([_clock, x])
	while h.size() > 2 and h[1][0] < _clock - 0.45:
		h.pop_front()
	var at := _clock - lag
	for i in range(h.size() - 1, -1, -1):
		if h[i][0] <= at:
			return h[i][1]
	return h[0][1]


static func _head(k: String) -> String:
	var i := k.find(".")
	return k if i < 0 else k.substr(0, i)


static func _part(k: String) -> String:
	var h := _head(k)
	match h:
		"spine":
			return "pelvis" if k == "spine.0" else "spine"
		"neck", "arms", "legs", "jaw":
			return h
		"head_dir", "head_up":
			return "head"
		"spread", "curl", "hand_web":
			return "fingers"
		"cloak", "cloak_o", "cloak_len", "rib_curl", "web_reach", "web_sag", "web_mask":
			return "ribs"
		"chest_fwd", "chest_r", "belly_r":
			return "spine"
	if h.begins_with("sac"):
		return "sacs"
	if h.begins_with("mane") or h.begins_with("quill"):
		return "frill"
	return "other"


static func _lag(k: String) -> float:
	var parts := k.split(".")
	var h := parts[0]
	var i := int(parts[parts.size() - 1]) if parts.size() > 1 else 0
	match h:
		"spine":
			return 0.04 * i
		"neck":
			return 0.12 + 0.03 * i
		"head_dir", "head_up":
			return 0.2
		"arms":
			return 0.1 + 0.05 * i
		"legs":
			return 0.02 * i
		"spread", "curl", "hand_web":
			return 0.3
		"cloak":
			return 0.12 + 0.03 * i
		"cloak_o", "cloak_len", "rib_curl", "web_reach", "web_sag", "web_mask", "jaw":
			return 0.15
	if h.begins_with("sac"):
		return 0.25
	if h.begins_with("mane") or h.begins_with("quill"):
		return 0.3
	return 0.0


# ------------------------------------------------------------ pose <-> flat

static func _flatten(p: Dictionary) -> Dictionary:
	var out := {}
	_flat_in(p, "", out)
	return out


static func _flat_in(v, key: String, out: Dictionary) -> void:
	if v is Dictionary:
		for k in v:
			_flat_in(v[k], k if key == "" else key + "." + k, out)
	elif v is Array:
		for i in v.size():
			_flat_in(v[i], key + "." + str(i), out)
	elif v is Vector3 or v is float:
		out[key] = v
	elif v is int:
		out[key] = float(v)


## A pose shaped like `like` with the values from `flat`.
static func _unflatten(like: Dictionary, flat: Dictionary) -> Dictionary:
	return _unflat_in(like, "", flat)


static func _unflat_in(v, key: String, flat: Dictionary):
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _unflat_in(v[k], k if key == "" else key + "." + k, flat)
		return d
	if v is Array:
		var a := []
		for i in v.size():
			a.append(_unflat_in(v[i], key + "." + str(i), flat))
		return a
	return flat.get(key, v)


## Chains as a root and one direction per bone, so springing them never
## swings an elbow through a shoulder.
static func _to_dirs(flat: Dictionary) -> Dictionary:
	var out := flat.duplicate()
	for c in CHAINS:
		for i in range(1, (CHAINS[c] as Array).size() + 1):
			var a: Vector3 = flat["%s.%d" % [c, i - 1]]
			var b: Vector3 = flat["%s.%d" % [c, i]]
			out["%s.%d" % [c, i]] = (b - a).normalized()
	return out


static func _from_dirs(flat: Dictionary) -> Dictionary:
	var out := flat.duplicate()
	for c in CHAINS:
		var lens: Array = CHAINS[c]
		for i in range(1, lens.size() + 1):
			var d: Vector3 = flat["%s.%d" % [c, i]]
			if d.length() < 1e-5:
				d = Vector3.DOWN
			out["%s.%d" % [c, i]] = (out["%s.%d" % [c, i - 1]] as Vector3) + d.normalized() * lens[i - 1]
	return out


## Exact bone lengths, the neck on the chest, limbs and mantle on the trunk,
## scalars in their ranges.
static func _enforce(f: Dictionary) -> Dictionary:
	var rom: Dictionary = RigRules.ROM
	_rechain(f, "spine", Vector3.ZERO, [0.0, rom.spine, rom.spine])
	var pelvis: Vector3 = f["spine.0"]
	var chest: Vector3 = f["spine.3"]
	f["neck.0"] = chest
	_rechain(f, "neck", chest - (f["spine.2"] as Vector3), [rom.neck_base, rom.neck])
	if f.has("head_dir"):
		var nd: Vector3 = (f["neck.2"] as Vector3) - f["neck.1"]
		f["head_dir"] = _cap(nd, f["head_dir"], rom.head)
	for s in 2:
		for c in [["legs", pelvis, RigRules.ROOT_REACH.hip - 0.01], ["arms", chest, RigRules.ROOT_REACH.shoulder - 0.01]]:
			var key := "%s.%d" % [c[0], s]
			var r0: Vector3 = f[key + ".0"]
			var d: Vector3 = r0 - c[1]
			if d.length() > c[2]:
				f[key + ".0"] = (c[1] as Vector3) + d.normalized() * c[2]
			if c[0] == "legs":
				_rechain(f, key, pelvis - chest, [rom.hip, rom.knee, rom.ankle])
			else:
				_rechain(f, key, Vector3.ZERO, [0.0, rom.elbow, rom.wrist])
	if f.has("cloak_o"):
		var d: Vector3 = (f["cloak_o"] as Vector3) - chest
		if d.length() > RigRules.ROOT_REACH.mantle - 0.01:
			f["cloak_o"] = chest + d.normalized() * (RigRules.ROOT_REACH.mantle - 0.01)
	for k in f:
		var h := _head(k)
		if RigRules.RANGES.has(h) and f[k] is float:
			f[k] = clampf(f[k], RigRules.RANGES[h][0], RigRules.RANGES[h][1])
		elif h == "spread":
			f[k] = clampf(f[k], 0.0, 1.6)
		elif h == "curl":
			f[k] = clampf(f[k], 0.0, 1.2)
		elif h == "hand_web" or h == "web_mask":
			f[k] = clampf(f[k], 0.0, 1.0)
		elif h == "sac_r":
			var i := int(k.get_slice(".", 1))
			var r: Vector3 = f[k]
			f[k] = r.clamp(Vector3.ONE * 0.005, Vector3.ONE * RigRules.SAC_MAX_R[i])
	for k in ["head_dir", "head_up", "chest_fwd"]:
		if f.has(k):
			f[k] = (f[k] as Vector3).normalized()
	return f


## Re-lay chain `c` from its root at exact lengths, each joint bent no
## further than its range (`rom[i]` degrees between bone i and the one
## before it; the first bone against `before`, if given).
static func _rechain(f: Dictionary, c: String, before := Vector3.ZERO, rom := []) -> void:
	var lens: Array = CHAINS[c]
	var prev := before
	for i in range(1, lens.size() + 1):
		var a: Vector3 = f["%s.%d" % [c, i - 1]]
		var d: Vector3 = (f["%s.%d" % [c, i]] as Vector3) - a
		d = d.normalized() if d.length() > 1e-5 else Vector3.DOWN
		if i - 1 < rom.size() and rom[i - 1] > 0.0 and prev.length() > 1e-5:
			d = _cap(prev, d, rom[i - 1])
		f["%s.%d" % [c, i]] = a + d * lens[i - 1]
		prev = d


## `d` turned back toward `from` until the angle between them is inside
## `lim` degrees (less a hair of margin).
static func _cap(from: Vector3, d: Vector3, lim: float) -> Vector3:
	var a := rad_to_deg(from.angle_to(d))
	var most := lim - 2.0
	if a <= most:
		return d
	return CreatureBody.swing(from.normalized(), d.normalized(), most / a) * d.length()


## No joint outruns its muscles: any that moved too far this frame is
## pulled back toward where it was.
static func _limit(f: Dictionary, prev: Dictionary, most: float) -> Dictionary:
	for _round in 5:
		var moved := false
		for c in CHAINS:
			for i in (CHAINS[c] as Array).size() + 1:
				var k := "%s.%d" % [c, i]
				var d: Vector3 = (f[k] as Vector3) - prev[k]
				if d.length() > most:
					f[k] = (prev[k] as Vector3) + d * (most / d.length())
					moved = true
		f = _enforce(f)
		if not moved:
			break
	return f


# ------------------------------------------------------------ feet

func _plant_here() -> void:
	if not body.is_inside_tree() or pose.is_empty():
		return
	var g := body.global_transform
	for s in 2:
		_plant[s] = g * (pose.legs[s][2] as Vector3)
		_plant[s].y = g.origin.y + 0.1
		_sw[s] = -1.0


## Plant, step and lift: the legs are laid from the hips to where the feet
## really are on the floor.
func _feet(dt: float, g: Transform3D, p: Dictionary) -> void:
	var gi := g.affine_inverse()
	var speed := _vel.length()
	var stride := stride_for(speed)
	var ground := g.origin.y + 0.1
	_since_step += dt
	var mid_z := ((p.legs[0][2] as Vector3).z + (p.legs[1][2] as Vector3).z) * 0.5
	for s in 2:
		var a: Vector3 = p.legs[s][2]
		var home := g * Vector3(a.x, 0.0, mid_z)
		home.y = ground
		if _sw[s] >= 0.0:
			_sw[s] = minf(_sw[s] + dt / _dur[s], 1.0)
			phase += PI * dt / _dur[s]
			if _sw[s] >= 1.0:
				_plant[s] = _to[s]
				_sw[s] = -1.0
				landed += 1
			continue
		var off: Vector3 = _plant[s] - home
		off.y = 0.0
		var other := 1 - s
		var reach := stride * 1.1 if speed > 0.2 else 0.1
		# it steps when the body has left the foot behind, the other foot
		# is down (running, it's already in the air: the other foot is half
		# way), and the last step has had a moment to land. A foot about to
		# be torn off the end of the leg steps whatever the other is doing.
		var other_down: bool = _sw[other] < 0.0 or (speed > 2.2 and _sw[other] > 0.5)
		var hip := g * (p.legs[s][0] as Vector3)
		var torn: bool = hip.distance_to(_plant[s]) > (Poses.THIGH + Poses.SHIN) * 0.97
		if (off.length() > reach and other_down and _since_step > 0.06) or torn:
			# uneven: some steps hang, some are snatched
			var dur := clampf(0.55 * stride / maxf(speed, 0.5), 0.12, 0.42) * randf_range(0.85, 1.25)
			var lead: Vector3 = _vel * dur * 0.5
			if speed > 0.2:
				lead += _vel.normalized() * stride * 0.6
			_from[s] = _plant[s]
			_to[s] = home + lead
			_to[s].y = ground
			# a foot can't swing faster than the muscles move it (RigRules.MAX_STEP)
			var span: float = (_to[s] as Vector3).distance_to(_from[s])
			_dur[s] = clampf(maxf(dur, span / (MAX_STEP * 50.0)), 0.12, 0.6)
			_sw[s] = 0.0
			_since_step = 0.0
			# the gait clock: foot 0 swings in (0, pi), foot 1 in (pi, 2 pi)
			var base := floorf(phase / TAU) * TAU + (0.0 if s == 0 else PI)
			if base < phase - PI * 0.5:
				base += TAU
			phase = base
	for s in 2:
		var at: Vector3 = _plant[s]
		var lift := 0.0
		if _sw[s] >= 0.0:
			var u: float = _sw[s]
			var e := u * u * (3.0 - 2.0 * u)
			at = (_from[s] as Vector3).lerp(_to[s], e)
			lift = sin(PI * u) * (0.1 + stride * 0.25)
			at.y += lift
		var lg: Array = p.legs[s]
		var hip: Vector3 = lg[0]
		var knee_pole: Vector3 = (lg[1] as Vector3) - hip
		var foot_dir: Vector3 = (lg[3] as Vector3) - lg[2]
		if lift > 0.0:
			foot_dir = foot_dir + Vector3.DOWN * lift * 3.0
		else:
			foot_dir.y = minf(foot_dir.y, -0.05)
		var ik := Poses.leg(hip, gi * at, knee_pole, foot_dir)
		p.legs[s] = CreatureBody._chain_blend(lg, ik, _feet_w)


# ------------------------------------------------------------ hands

func _space() -> PhysicsDirectSpaceState3D:
	return body.get_world_3d().direct_space_state if body.is_inside_tree() else null


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, WORLD)
	return space.intersect_ray(q)


## Hands take hold of walls, jambs and corners it brushes past, hang on as
## the body goes by and let go behind it.
func _hands(dt: float, g: Transform3D, p: Dictionary) -> void:
	var space := _space()
	if space == null:
		return
	var gi := g.affine_inverse()
	var fwd := g.basis.z.normalized()
	var up := Vector3.UP
	var moving := _vel.length() > 0.25
	for s in 2:
		var side := g.basis.x.normalized() * (-1.0 if s == 0 else 1.0)
		var ar: Array = p.arms[s]
		var sh: Vector3 = g * (ar[0] as Vector3)
		var feel := Vector3(sh.x, g.origin.y + SHOULDER_H, sh.z)
		_grip_cd[s] = maxf(_grip_cd[s] - dt, 0.0)
		if _feel_t > 0.0 and s == _feel_hand:
			_feel_hand_to(s, dt)
		elif _grip[s] != null:
			if _drag[s]:
				_slide(s, dt, space, feel, side, fwd, g)
			if _grip[s] != null:
				var gp: Vector3 = _grip[s]
				var behind := (sh - gp).dot(fwd)
				if behind > 0.45 or sh.distance_to(gp) > Poses.UPPER + Poses.FORE + Poses.HAND or _hands_w < 0.5:
					_let_go(s)
		elif moving and _grip_cd[s] <= 0.0 and _hands_w > 0.5:
			# close by: a jamb or corner it's passing, a wall it's hugging
			for dir in [(side * 0.55 + fwd * 0.85).normalized(), side]:
				var hit := _ray(space, feel, feel + dir * (0.95 if dir != side else 0.9))
				if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.5:
					_take(s, hit)
					break
			# or the top of something waist high beside it: a table, a
			# chair back, a counter. Fingers trail over it.
			if _grip[s] == null:
				var over := feel + side * 0.5 + fwd * 0.3
				var hit := _ray(space, over, Vector3(over.x, g.origin.y + 0.45, over.z))
				if not hit.is_empty() and (hit.normal as Vector3).y > 0.7 and (hit.position as Vector3).y < g.origin.y + 1.2:
					_take(s, hit)
		_grip_w[s] = move_toward(_grip_w[s], 1.0 if _grip[s] != null else 0.0, dt * 6.0)
		if _grip[s] != null:
			_drag_w[s] = move_toward(_drag_w[s], 1.0 if _drag[s] else 0.0, dt * 4.0)
		var dw: float = _drag_w[s]
		var w: float = _grip_w[s] * _hands_w
		if w <= 0.0:
			continue
		var gp: Vector3 = _grip_at[s]
		var n: Vector3 = _grip_n[s]
		# palm flat on the wall, fingers wrapped round the edge; dragged, the
		# hand lies back, fingertips trailing over the surface behind it
		var wrist_w := gp + n * lerpf(0.12, 0.1, dw) + up * 0.1 - fwd * lerpf(0.05, -0.08, dw)
		var hand_w := (-n * lerpf(0.7, 0.55, dw) + fwd * lerpf(0.6, -0.6, dw) - up * lerpf(0.2, 0.35, dw)).normalized()
		var sx := -1.0 if s == 0 else 1.0
		var reach := Poses.arm(ar[0], gi * wrist_w, Vector3(sx, 0.4, -0.6), gi.basis * hand_w)
		# the wrist only bends so far (RigRules ROM.wrist): the hand turns
		# back toward the line of the forearm
		var fore: Vector3 = ((reach[2] as Vector3) - reach[1]).normalized()
		var hd: Vector3 = ((reach[3] as Vector3) - reach[2]).normalized()
		var bend := rad_to_deg(fore.angle_to(hd))
		if bend > 118.0:
			hd = CreatureBody.swing(fore, hd, 118.0 / bend)
			reach[3] = (reach[2] as Vector3) + hd * Poses.HAND
		var e := w * w * (3.0 - 2.0 * w)
		p.arms[s] = CreatureBody._chain_blend(ar, reach, e)
		var cu: Array = (p.curl as Array).duplicate()
		var sp: Array = (p.spread as Array).duplicate()
		cu[s] = lerpf(cu[s], lerpf(0.9, 0.3, dw), e)
		sp[s] = lerpf(sp[s], lerpf(1.2, 0.9, dw), e)
		p.curl = cu
		p.spread = sp


## Lay hand `s` on what the ray hit; if it's a prop, it rocks under the
## hand. Not every time: sometimes it passes the wall by. In a doorway it
## always grips (it pulls itself through); elsewhere it as often drags the
## hand along as grips.
func _take(s: int, hit: Dictionary) -> void:
	var door := _squeeze_to > 0.5
	if not door and randf() < 0.3:
		_grip_cd[s] = randf_range(0.8, 2.0)
		return
	_drag[s] = not door and randf() < 0.65
	_drag_t[s] = randf_range(1.2, 4.0)
	_scraped[s] = 0.0
	_grip[s] = hit.position + hit.normal * 0.04
	_grip_at[s] = _grip[s]
	_grip_n[s] = hit.normal
	var prop := _prop_of(hit.collider)
	if prop != null:
		_knock(prop, (hit.position as Vector3) - prop.global_position, 0.5, "touch")


## The hand lifts off; a while before it reaches for anything again, so it
## never paws at the wall.
func _let_go(s: int) -> void:
	_grip[s] = null
	_drag[s] = false
	_grip_cd[s] = randf_range(0.6, 1.8)


## A dragging hand keeps to the surface beside the shoulder, a little
## ahead, sliding as the body walks. It lifts off where the surface ends,
## or when it has dragged long enough.
func _slide(s: int, dt: float, space: PhysicsDirectSpaceState3D, feel: Vector3, side: Vector3, fwd: Vector3, g: Transform3D) -> void:
	_drag_t[s] -= dt
	var n: Vector3 = _grip_n[s]
	var hit: Dictionary
	if n.y > 0.7:
		var over := feel + side * 0.5 + fwd * 0.2
		hit = _ray(space, over, Vector3(over.x, g.origin.y + 0.45, over.z))
	else:
		var from := feel + fwd * 0.2
		hit = _ray(space, from, from - n * 1.0)
	if hit.is_empty() or (hit.normal as Vector3).dot(n) < 0.8 or _drag_t[s] <= 0.0:
		_let_go(s)
		return
	var to: Vector3 = hit.position + hit.normal * 0.04
	if n.y <= 0.7:
		to.y = (_grip[s] as Vector3).y  # it keeps its height on the wall
	var was: Vector3 = _grip[s]
	_grip[s] = was.lerp(to, minf(dt * 8.0, 1.0))
	_grip_at[s] = _grip[s]
	_scraped[s] += was.distance_to(_grip[s])
	if _scraped[s] > 0.7:
		_scraped[s] = 0.0
		events.append(["scrape", _grip[s], ""])


## Search a spot with one hand for `secs` seconds: it lays the hand there
## and strokes it slowly over the surface (a wardrobe door, a bed's edge).
## `n` is the surface's outward normal.
func feel(at: Vector3, n: Vector3, secs: float) -> void:
	var g := body.global_transform
	_feel_at = at
	_feel_n = n.normalized()
	_feel_t = secs
	_feel_hand = 0 if (at - g.origin).dot(g.basis.x) < 0.0 else 1
	events.append(["touch", at, ""])


func _feel_hand_to(s: int, dt: float) -> void:
	_feel_t -= dt
	var t := Vector3.UP.cross(_feel_n).normalized()
	var stroke := t * sin(_clock * 1.3) * 0.18 + Vector3.UP * sin(_clock * 0.7) * 0.05
	_grip[s] = _feel_at + _feel_n * 0.04 + stroke
	_grip_at[s] = _grip[s]
	_grip_n[s] = _feel_n
	_drag[s] = false
	if _feel_t <= 0.0:
		_let_go(s)


# ------------------------------------------------------------ things in the room

static func _prop_of(collider) -> Node3D:
	if collider is Node and collider.get_parent() is Node3D and ROCKS.has(collider.get_parent().get_meta("prop", "")):
		return collider.get_parent()
	return null


## Whatever its hips and shoulders brush past gets knocked.
func _brush(dt: float, g: Transform3D) -> void:
	_settle_rocks(dt)
	var space := _space()
	if space == null or _feet_w < 0.5 or _vel.length() < 0.2:
		return
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.5
	q.shape = ball
	q.collision_mask = WORLD
	for h in [0.85, 1.45]:
		q.transform = Transform3D(Basis(), g.origin + Vector3.UP * h)
		for r in space.intersect_shape(q, 6):
			var prop := _prop_of(r.collider)
			if prop != null:
				_knock(prop, prop.global_position - g.origin, 1.0, "knock")


## Rock `prop` away from `push` (a horizontal direction), `force` 0..1.
func _knock(prop: Node3D, push: Vector3, force: float, what: String) -> void:
	var r: Dictionary = _rock.get(prop, {})
	if r.get("cd", 0.0) > 0.0:
		return
	if r.is_empty():
		r = {"base": prop.basis, "a": Vector3.ZERO, "v": Vector3.ZERO}
		_rock[prop] = r
	push.y = 0.0
	if push.length() < 0.01:
		push = Vector3.FORWARD
	# tip over the base, away from it
	var axis := Vector3.UP.cross(push.normalized())
	var kind: String = prop.get_meta("prop")
	r.v += axis * ROCKS[kind] * force
	r.cd = 0.9
	events.append([what if not (kind in SOFT) else "touch", prop.global_position + Vector3.UP * 0.8, kind])


## Rocked props swing back to rest on their base.
func _settle_rocks(dt: float) -> void:
	for prop in _rock.keys():
		if not is_instance_valid(prop):
			_rock.erase(prop)
			continue
		var r: Dictionary = _rock[prop]
		r.cd = maxf(r.cd - dt, 0.0)
		# about 3 wobbles a second, dying away
		r.v += (-355.0 * (r.a as Vector3) - 7.0 * (r.v as Vector3)) * dt
		r.a += (r.v as Vector3) * dt
		var a: Vector3 = r.a
		if a.length() < 0.0005 and (r.v as Vector3).length() < 0.005 and r.cd <= 0.0:
			prop.basis = r.base
			_rock.erase(prop)
			continue
		prop.basis = (Basis(a.normalized(), a.length()) if a.length() > 1e-6 else Basis()) * (r.base as Basis)


# ------------------------------------------------------------ doorways

## Feels ahead for a gap narrower than DOOR_W; `squeeze` follows (folding
## in a fraction of a second, opening again once it's through).
func _doorway(dt: float, g: Transform3D) -> void:
	var space := _space()
	var narrow := false
	if space != null and _feet_w > 0.5:
		var fwd := g.basis.z.normalized()
		var side := g.basis.x.normalized()
		if _vel.length() > 0.2:
			fwd = _vel.normalized()
			side = Vector3.UP.cross(fwd).normalized()
		# a gap in a wall: the feelers either side of its path hit the wall
		# while the one down the middle goes through. Looking ahead to fold
		# in time, and behind until the ribs are clear of the frame.
		var c: Vector3 = g.origin + Vector3.UP * 1.3
		for dir in [fwd, -fwd]:
			var far := 1.7 if dir == fwd else 0.9
			var mid := _ray(space, c, c + dir * far)
			var lh := _ray(space, c + side * DOOR_W * 0.55, c + side * DOOR_W * 0.55 + dir * far)
			var rh := _ray(space, c - side * DOOR_W * 0.55, c - side * DOOR_W * 0.55 + dir * far)
			if not lh.is_empty() and not rh.is_empty() and mid.is_empty():
				narrow = true
				break
		# standing in the gap itself
		if not narrow:
			var l := _ray(space, c, c + side * DOOR_W)
			var r := _ray(space, c, c - side * DOOR_W)
			narrow = not l.is_empty() and not r.is_empty() and (l.position as Vector3).distance_to(r.position) < DOOR_W
	# it only opens once it has been clear for a moment
	_clear_t = 0.0 if narrow else _clear_t + dt
	var was := _squeeze_to
	_squeeze_to = 1.0 if _clear_t < 0.3 else 0.0
	if was < 0.5 and _squeeze_to > 0.5:
		events.append(["squeeze", g.origin + Vector3.UP * 1.8, ""])
	if was > 0.5 and _squeeze_to < 0.5:
		unfurled += 1
		_shudder = 1.0
	# folds fast, holds while it's through, opens a beat later
	squeeze = move_toward(squeeze, _squeeze_to, dt * (3.0 if narrow else 1.8))
	_shudder = maxf(_shudder - dt * 1.6, 0.0)


## The pose folded up for a doorway: ribs laid down its back, ducked
## forward from the hips. Coming out, the ribs flick past open and settle.
func _squeezed(target: Dictionary) -> Dictionary:
	var p := target.duplicate()
	var f := {}
	Poses.ribs_mode(f, "folded")
	var e := squeeze * squeeze * (3.0 - 2.0 * squeeze)
	var cl := []
	for i in 6:
		cl.append((target.cloak[i] as Vector3).lerp(f.cloak[i], e))
	p.cloak = cl
	for k in ["cloak_len", "web_reach", "rib_curl", "web_sag"]:
		p[k] = lerpf(target[k], f[k], e)
	# duck: the trunk, head, arms and mantle tip forward round the pelvis
	var pelvis: Vector3 = target.spine[0]
	var rot := Basis(Vector3.RIGHT, 0.4 * e)
	var dip := Vector3.DOWN * 0.08 * e
	var tip := func(v: Vector3) -> Vector3: return pelvis + rot * (v - pelvis) + dip
	var sp := [(pelvis + dip)]
	for i in range(1, 4):
		sp.append(tip.call(target.spine[i]))
	p.spine = sp
	p.neck = (target.neck as Array).map(func(v): return tip.call(v))
	p.arms = (target.arms as Array).map(func(ch): return (ch as Array).map(func(v): return tip.call(v)))
	p.legs = (target.legs as Array).map(func(ch): return [(ch[0] as Vector3) + dip, ch[1], ch[2], ch[3]])
	p.cloak_o = tip.call(target.cloak_o)
	for k in ["head_dir", "head_up", "chest_fwd"]:
		p[k] = rot * (target[k] as Vector3)
	return p


## Out of the doorway the ribs flick open and shiver before they settle.
func _shake(p: Dictionary) -> Dictionary:
	var q := p.duplicate()
	var cl := []
	for i in 6:
		var d: Vector3 = p.cloak[i]
		var j := sin(_clock * 38.0 + i * 1.7) * 0.18 * _shudder
		cl.append(d + Vector3(j, absf(j) * 0.5, 0.0) + d.normalized() * 0.2 * _shudder)
	q.cloak = cl
	return q
