class_name Farm
extends RefCounted
## Chapter 1 greybox: the Penner farm inside its hedgerows. The yard with the
## gate and your car, the farmhouse (ground floor, upstairs, attic, cellar),
## and the barn, garage and greenhouse. Returns everything the chapter needs
## to hang its interactions on.
##
##   north (-z)          barn  (x -6..6, z -38..-28)
##                         |
##   greenhouse      farmhouse (x -6..6, z -12..0)       garage
##   (-26..-16,             porch                       (14..22, -8..0)
##    -14..-6)              drive
##                     car    gate (z 28)
##   south (+z)

const H := 2.6       # storey height, floor to ceiling
const UP := 2.8      # upstairs floor level
const ATTIC := 5.6   # attic floor level
const CELLAR := -2.6
const T := 0.2       # wall thickness

var root: Node3D
var info := {
	"inter": [],          # {id, pos, r, prompt}
	"lights": [],         # house lights {node, energy}
	"yard_lights": [],
	"doors": {},          # id -> {node, body}
	"likeness": {},       # id -> {eye, look, hide: [Node3D]}
	"glow": [],           # Walt's marks, only seen with the torch off
	"rooms": [],          # {id, rect, y0, y1, lit}
	"windows": [],        # {axis, c, a, b, y0, y1}: glazed openings (looks.gd)
	"start_pos": Vector3(4.2, 0.05, 19.0),
	"start_yaw": 0.25,
}


static func build(r: Node3D) -> Dictionary:
	var f := Farm.new()
	f.root = r
	f._yard()
	f._house()
	f._cellar()
	f._upstairs()
	f._attic()
	f._barn()
	f._garage()
	f._greenhouse()
	f._dressing()
	return f.info


# ------------------------------------------------------------ helpers

func m(n: String) -> ShaderMaterial:
	return Props.mat(n)


func boxc(size: Vector3, pos: Vector3, mat: String, collide := true) -> MeshInstance3D:
	var mi := Props.box(root, size, pos, m(mat))
	if collide:
		Props.collider(root, size, pos)
	return mi


## A floor/ceiling slab with its top at `ytop`, optionally with one
## rectangular hole [x0, z0, x1, z1]. `under` paints a ceiling underneath.
func slab(x0: float, z0: float, x1: float, z1: float, ytop: float, mat: String, hole := [], under := "", th := 0.2) -> void:
	var rects := []
	if hole.is_empty():
		rects.append([x0, z0, x1, z1])
	else:
		var hx0: float = hole[0]
		var hz0: float = hole[1]
		var hx1: float = hole[2]
		var hz1: float = hole[3]
		rects.append([x0, z0, x1, hz0])
		rects.append([x0, hz1, x1, z1])
		rects.append([x0, hz0, hx0, hz1])
		rects.append([hx1, hz0, x1, hz1])
	for r in rects:
		var w: float = r[2] - r[0]
		var d: float = r[3] - r[1]
		if w <= 0.01 or d <= 0.01:
			continue
		var c := Vector3((r[0] + r[2]) * 0.5, ytop - th * 0.5, (r[1] + r[3]) * 0.5)
		boxc(Vector3(w, th, d), c, mat)
		if under != "":
			Props.box(root, Vector3(w, 0.02, d), c - Vector3(0, th * 0.5 + 0.01, 0), m(under))


## A straight wall. axis "x" runs along X at z = c (neg skin faces -z, pos
## faces +z); axis "z" runs along Z at x = c (neg faces -x, pos faces +x).
## openings: [centre, width, bottom, top] measured from y0; bottom > 0 makes
## a window (still solid to walk into).
func wall(axis: String, c: float, a0: float, a1: float, y0: float, h: float, neg, pos, openings := []) -> void:
	var ops := openings.duplicate()
	ops.sort_custom(func(p, q): return p[0] < q[0])
	for o in ops:
		if o[2] <= 0.0:
			_casing(axis, c, o[0], o[1], y0 + o[3], neg, pos)
	var cur := a0
	for o in ops:
		var oa: float = o[0] - o[1] * 0.5
		var ob: float = o[0] + o[1] * 0.5
		_piece(axis, c, cur, oa, y0, y0 + h, neg, pos, true)
		var bot: float = o[2]
		var top: float = o[3]
		if bot > 0.0:
			info.windows.append({"axis": axis, "c": c, "a": oa, "b": ob, "y0": y0 + bot, "y1": y0 + top, "floor": y0})
			_piece(axis, c, oa, ob, y0, y0 + bot, neg, pos, true)
			# glass you can't climb through
			var gsize := Vector3(ob - oa, top - bot, T) if axis == "x" else Vector3(T, top - bot, ob - oa)
			var gc := Vector3((oa + ob) * 0.5, y0 + (bot + top) * 0.5, c) if axis == "x" else Vector3(c, y0 + (bot + top) * 0.5, (oa + ob) * 0.5)
			Props.collider(root, gsize, gc)
		if top < h:
			_piece(axis, c, oa, ob, y0 + top, y0 + h, neg, pos, true)
		cur = ob
	_piece(axis, c, cur, a1, y0, y0 + h, neg, pos, true)


func _piece(axis: String, c: float, a: float, b: float, ylo: float, yhi: float, neg, pos, collide: bool) -> void:
	if b - a < 0.01 or yhi - ylo < 0.01:
		return
	_trim(axis, c, a, b, ylo, neg, pos)
	var mid := (a + b) * 0.5
	var ym := (ylo + yhi) * 0.5
	var hh := yhi - ylo
	if axis == "x":
		if neg != null:
			Props.box(root, Vector3(b - a, hh, T * 0.5), Vector3(mid, ym, c - T * 0.25), m(neg))
		if pos != null:
			Props.box(root, Vector3(b - a, hh, T * 0.5), Vector3(mid, ym, c + T * 0.25), m(pos))
		if collide:
			Props.collider(root, Vector3(b - a, hh, T), Vector3(mid, ym, c))
	else:
		if neg != null:
			Props.box(root, Vector3(T * 0.5, hh, b - a), Vector3(c - T * 0.25, ym, mid), m(neg))
		if pos != null:
			Props.box(root, Vector3(T * 0.5, hh, b - a), Vector3(c + T * 0.25, ym, mid), m(pos))
		if collide:
			Props.collider(root, Vector3(T, hh, b - a), Vector3(c, ym, mid))


const FLOORS := [CELLAR, 0.0, UP, ATTIC]


func _papered(side) -> bool:
	return side != null and String(side).begins_with("wall_") and side != "wall_attic"


## A skirting board along the foot of a papered wall piece standing on a floor.
func _trim(axis: String, c: float, a: float, b: float, ylo: float, neg, pos) -> void:
	var on_floor := false
	for f in FLOORS:
		if absf(ylo - f) < 0.02:
			on_floor = true
	if not on_floor:
		return
	var hb := 0.14
	for side in [-1.0, 1.0]:
		if not _papered(neg if side < 0.0 else pos):
			continue
		var off: float = side * (T * 0.5 + 0.012)
		if axis == "x":
			Props.box(root, Vector3(b - a, hb, 0.024), Vector3((a + b) * 0.5, ylo + hb * 0.5, c + off), m("wood_dark"))
		else:
			Props.box(root, Vector3(0.024, hb, b - a), Vector3(c + off, ylo + hb * 0.5, (a + b) * 0.5), m("wood_dark"))


## A door casing (two jambs and a head) on each papered side of a doorway.
func _casing(axis: String, c: float, centre: float, width: float, top_y: float, neg, pos) -> void:
	var w := 0.07
	var y0 := top_y - 2.1 if top_y > 1.9 else top_y - 1.0
	for f in FLOORS:
		if top_y > f and top_y - f < 2.4:
			y0 = f
	var h := top_y - y0
	for side in [-1.0, 1.0]:
		if not _papered(neg if side < 0.0 else pos):
			continue
		var off: float = side * (T * 0.5 + 0.014)
		for e in [-1.0, 1.0]:
			var at: float = centre + e * (width * 0.5 + w * 0.5)
			if axis == "x":
				Props.box(root, Vector3(w, h + w, 0.028), Vector3(at, y0 + (h + w) * 0.5, c + off), m("wood_dark"))
			else:
				Props.box(root, Vector3(0.028, h + w, w), Vector3(c + off, y0 + (h + w) * 0.5, at), m("wood_dark"))
		if axis == "x":
			Props.box(root, Vector3(width + w * 2.0, w, 0.028), Vector3(centre, top_y + w * 0.5, c + off), m("wood_dark"))
		else:
			Props.box(root, Vector3(0.028, w, width + w * 2.0), Vector3(c + off, top_y + w * 0.5, centre), m("wood_dark"))


## Steps from (z_start, y_start) to (z_end, y_end) between x0 and x1, with a
## smooth ramp underneath for the walker.
func stairs(x0: float, x1: float, z_start: float, z_end: float, y_start: float, y_end: float, mat: String, solid := true) -> void:
	var dz := z_end - z_start
	var dy := y_end - y_start
	var n := int(ceil(absf(dy) / 0.19))
	for i in n:
		var za := z_start + dz * float(i) / n
		var zb := z_start + dz * float(i + 1) / n
		var ytop := y_start + dy * float(i + 1) / n if dy > 0.0 else y_start + dy * float(i) / n
		var ybot := minf(y_start, y_end)
		if not solid:
			ybot = ytop - 0.22  # open treads: room underneath
		var hh := maxf(ytop - ybot, 0.04)
		Props.box(root, Vector3(x1 - x0, hh, absf(zb - za)), Vector3((x0 + x1) * 0.5, ybot + hh * 0.5, (za + zb) * 0.5), m(mat))
	var L := sqrt(dz * dz + dy * dy)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(x1 - x0, 0.1, L)
	cs.shape = sh
	body.add_child(cs)
	root.add_child(body)
	body.rotation.x = atan2(-dy, dz)
	body.position = Vector3((x0 + x1) * 0.5, (y_start + y_end) * 0.5 + 0.0, (z_start + z_end) * 0.5)


func light(pos: Vector3, energy := 1.4, rng := 7.0, col := Color(1.0, 0.86, 0.66), house := true) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = not house
	# generous bias: no acne checker on walls the lamp grazes
	l.shadow_bias = 0.12
	l.shadow_normal_bias = 2.0
	root.add_child(l)
	l.global_position = pos
	if house:
		info.lights.append({"node": l, "energy": energy})
	return l


func inter(id: String, pos: Vector3, prompt: String, r := 1.8) -> void:
	info.inter.append({"id": id, "pos": pos, "r": r, "prompt": prompt})


func prop(type: String, pos: Vector3, yaw := 0.0) -> Node3D:
	var p := Props.build(type)
	p.position = pos
	p.rotation.y = yaw
	root.add_child(p)
	return p


## A door that blocks until the chapter opens it.
func door(id: String, pos: Vector3, size: Vector3, mat := "wood_dark") -> void:
	var n := Node3D.new()
	root.add_child(n)
	n.position = pos
	Props.box(n, size, Vector3.ZERO, m(mat))
	var b := Props.collider(n, size, Vector3.ZERO)
	info.doors[id] = {"node": n, "body": b}


func room(id: String, x0: float, z0: float, x1: float, z1: float, y0: float) -> void:
	info.rooms.append({"id": id, "rect": Rect2(x0, z0, x1 - x0, z1 - z0), "y0": y0, "y1": y0 + H})


# ------------------------------------------------------------ yard

func _yard() -> void:
	# ground, with the house's footprint cut out for the cellar stairs to work
	slab(-60, -60, 60, 50, 0.0, "grass", [-6.0, -12.0, 6.0, 0.0])
	# the drive, from the gate to the porch
	Props.box(root, Vector3(3.6, 0.02, 26.0), Vector3(0, 0.01, 15.0), m("gravel"))
	Props.box(root, Vector3(14.0, 0.02, 5.0), Vector3(6.0, 0.01, 24.0), m("gravel"))
	# hedgerows: too tall to see over, the walls of the map
	var hx0 := -34.0
	var hx1 := 34.0
	var hz0 := -44.0
	var hz1 := 29.0
	var hh := 3.6
	_hedge(Vector3(hx0, 0, hz0), Vector3(hx1, 0, hz0), hh)
	_hedge(Vector3(hx0, 0, hz0), Vector3(hx0, 0, hz1), hh)
	_hedge(Vector3(hx1, 0, hz0), Vector3(hx1, 0, hz1), hh)
	_hedge(Vector3(hx0, 0, hz1), Vector3(-3.4, 0, hz1), hh)
	_hedge(Vector3(3.4, 0, hz1), Vector3(hx1, 0, hz1), hh)
	# the lane outside the gate: a short dead end in the dark
	_hedge(Vector3(-3.4, 0, hz1), Vector3(-3.4, 0, 40), hh)
	_hedge(Vector3(3.4, 0, hz1), Vector3(3.4, 0, 40), hh)
	_hedge(Vector3(-3.4, 0, 40), Vector3(3.4, 0, 40), hh)
	# the gate: two tall leaves on steel posts, open when you arrive
	for s in [-1.0, 1.0]:
		boxc(Vector3(0.3, 4.2, 0.3), Vector3(s * 3.2, 2.1, hz1), "steel")
		var leaf := Node3D.new()
		root.add_child(leaf)
		leaf.position = Vector3(s * 3.05, 0, hz1)
		var w := 3.0
		for k in 7:
			Props.box(leaf, Vector3(0.05, 3.8, 0.05), Vector3(-s * (0.1 + k * w / 6.5), 1.95, 0), m("steel"))
		for yb in [0.2, 1.9, 3.8]:
			Props.box(leaf, Vector3(w, 0.08, 0.06), Vector3(-s * w * 0.5, yb, 0), m("steel"))
		var col := Props.collider(leaf, Vector3(w, 3.9, 0.15), Vector3(-s * w * 0.5, 1.95, 0))
		leaf.rotation.y = s * -1.45  # swung open, inward
		info["gate_" + ("l" if s < 0.0 else "r")] = {"node": leaf, "body": col, "side": s}
	# keypad on a post just inside
	boxc(Vector3(0.15, 1.3, 0.15), Vector3(4.2, 0.65, 27.4), "steel")
	Props.box(root, Vector3(0.22, 0.3, 0.1), Vector3(4.2, 1.35, 27.32), m("black"))
	var led := light(Vector3(4.2, 1.45, 27.2), 0.6, 1.2, Color(0.3, 1.0, 0.4), false)
	info.keypad_led = led
	inter("keypad", Vector3(4.2, 1.35, 27.2), "Use the keypad")
	inter("gate", Vector3(0, 1.4, 28.0), "Look at the gate", 2.6)
	# your car, parked in the yard
	var car := Node3D.new()
	root.add_child(car)
	car.position = Vector3(6.0, 0, 22.5)
	car.rotation.y = 0.15
	Props.box(car, Vector3(1.8, 0.75, 4.4), Vector3(0, 0.65, 0), m("car"))
	Props.box(car, Vector3(1.6, 0.6, 2.2), Vector3(0, 1.3, -0.2), m("car"))
	Props.box(car, Vector3(1.5, 0.45, 0.04), Vector3(0, 1.32, 0.91), m("black"))
	for wx in [-0.85, 0.85]:
		for wz in [-1.4, 1.4]:
			Props.cyl(car, 0.33, 0.33, 0.25, Vector3(wx, 0.33, wz), m("black")).rotation.z = PI * 0.5
	Props.collider(car, Vector3(1.9, 1.6, 4.5), Vector3(0, 0.8, 0))
	inter("car", Vector3(5.2, 1.0, 22.0), "Your car")
	# a yard lamp on a pole by the drive
	boxc(Vector3(0.12, 4.0, 0.12), Vector3(2.4, 2.0, 7.0), "wood_dark")
	Props.box(root, Vector3(0.4, 0.15, 0.3), Vector3(2.4, 4.0, 6.85), m("metal"))
	info.yard_lights.append({"node": light(Vector3(2.4, 3.8, 6.8), 1.6, 10.0, Color(1.0, 0.8, 0.55), false), "energy": 1.6})
	# the coal chute hatch on the east side of the house
	boxc(Vector3(0.9, 0.3, 0.9), Vector3(6.6, 0.15, -2.0), "steel")
	info.chute_out = Vector3(7.4, 0.05, -2.0)


func _hedge(a: Vector3, b: Vector3, h: float) -> void:
	var d := b - a
	var len := d.length()
	var mid := (a + b) * 0.5
	var size := Vector3(len + 1.6, h, 1.6) if absf(d.x) > absf(d.z) else Vector3(1.6, h, len + 1.6)
	boxc(size, mid + Vector3(0, h * 0.5, 0), "hedge")
	# lumpy top so it reads as a hedge, not a wall
	var n := int(len / 2.2)
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		Props.sphere(root, 1.0 + fmod(i * 0.37, 0.5), p + Vector3(0, h - 0.2 + fmod(i * 0.61, 0.4), 0), m("hedge"))


# ------------------------------------------------------------ farmhouse: ground floor

func _house() -> void:
	# floor, with the cellar stairwell cut out
	slab(-6.0, -12.0, 6.0, 0.0, 0.0, "floor_wood", [-1.1, -7.8, -0.1, -4.6])
	room("hall", -1.2, -12.0, 1.2, 0.0, 0.0)
	room("dining", -6.0, -6.0, -1.2, 0.0, 0.0)
	room("kitchen", -6.0, -12.0, -1.2, -6.0, 0.0)
	room("living", 1.2, -5.0, 6.0, 0.0, 0.0)
	room("study", 1.2, -9.0, 6.0, -5.0, 0.0)
	room("bath", 1.2, -12.0, 6.0, -9.0, 0.0)
	Props.box(root, Vector3(2.4, 0.02, 12.0), Vector3(0, 0.011, -6.0), m("floor_tile"))
	Props.box(root, Vector3(4.8, 0.02, 6.0), Vector3(-3.6, 0.011, -9.0), m("floor_tile"))
	# outside walls (siding out, paper in), with the front door and windows
	var win := 0.9
	var pin := "wall_living"
	wall("x", 0.0, -6.0, 6.0, 0.0, H, pin, "siding", [[0.0, 1.1, 0.0, 2.1], [-3.6, 1.2, win, 2.0], [3.6, 1.2, win, 2.0]])
	wall("x", -12.0, -6.0, 6.0, 0.0, H, "siding", pin, [[-3.6, 1.0, win, 2.0]])
	wall("z", -6.0, -12.0, 0.0, 0.0, H, "siding", pin, [[-3.0, 1.2, win, 2.0], [-9.0, 1.0, win, 2.0]])
	wall("z", 6.0, -12.0, 0.0, 0.0, H, pin, "siding", [[-2.5, 1.2, win, 2.0], [-7.0, 1.2, win, 2.0]])
	_paper_rooms(0.0, {"s": [[0.0, 1.1, 0.0, 2.1], [-3.6, 1.2, win, 2.0], [3.6, 1.2, win, 2.0]], "n": [[-3.6, 1.0, win, 2.0]],
		"w": [[-3.0, 1.2, win, 2.0], [-9.0, 1.0, win, 2.0]], "e": [[-2.5, 1.2, win, 2.0], [-7.0, 1.2, win, 2.0]]},
		{"dining": "wall_living", "kitchen": "wall_kitchen", "hall": "wall_hall", "living": "wall_living", "study": "wall_bed", "bath": "wall_bath"})
	# hall walls: west side doors to dining and kitchen, east to living, study, bath
	wall("z", -1.2, -12.0, 0.0, 0.0, H, "wall_kitchen", "wall_hall", [[-3.0, 1.0, 0.0, 2.1], [-10.5, 1.0, 0.0, 2.1]])
	wall("z", 1.2, -12.0, 0.0, 0.0, H, "wall_hall", "wall_living", [[-2.5, 1.0, 0.0, 2.1], [-7.0, 1.0, 0.0, 2.1], [-10.5, 0.9, 0.0, 2.1]])
	wall("x", -6.0, -6.0, -1.2, 0.0, H, "wall_kitchen", "wall_living", [[-3.0, 1.0, 0.0, 2.1]])
	wall("x", -5.0, 1.2, 6.0, 0.0, H, "wall_hall", "wall_living", [[3.6, 1.0, 0.0, 2.1]])
	wall("x", -9.0, 1.2, 6.0, 0.0, H, "wall_bath", "wall_hall", [])
	# stairs up: west half of the hall, rising north
	# stairs up: west half of the hall, rising north, boxed in on the hall
	# side. Underneath them, behind a low door at the back, the cellar
	# stairs go down the other way.
	stairs(-1.1, -0.1, -4.2, -8.6, 0.0, UP, "wood_dark", false)
	wall("z", -0.1, -8.6, -4.2, 0.0, UP, "wall_hall", "wall_hall", [])
	boxc(Vector3(0.06, 0.9, 4.4), Vector3(-0.08, UP * 0.5 + 0.45 + 0.1, -6.4), "wood_dark")
	wall("x", -8.6, -1.2, -0.1, 0.0, UP, "wall_hall", "wall_hall", [[-0.65, 0.8, 0.0, 2.05]])
	door("cellar", Vector3(-0.65, 1.02, -8.62), Vector3(0.8, 2.05, 0.06))
	inter("cellar_door", Vector3(-0.65, 1.1, -8.75), "A low door behind the stairs")
	stairs(-1.1, -0.1, -7.8, -4.6, 0.0, CELLAR, "wood_dark")
	# porch
	boxc(Vector3(5.0, 0.04, 2.4), Vector3(0, 0.02, 1.2), "wood", false)
	boxc(Vector3(5.4, 0.12, 2.8), Vector3(0, 2.75, 1.3), "roof", false)
	for px in [-2.4, 2.4]:
		boxc(Vector3(0.12, 2.6, 0.12), Vector3(px, 1.3, 2.3), "wood")
	var porch := light(Vector3(0.9, 2.3, 0.4), 1.0, 4.0, Color(1.0, 0.78, 0.5), false)
	info.yard_lights.append({"node": porch, "energy": 1.0})
	info.porch = Vector3(0, 0, 1.2)
	# ceiling lights, one a room
	for r in [["hall", Vector3(0, 2.4, -3.0)], ["hall", Vector3(0, 2.4, -10.0)], ["dining", Vector3(-3.6, 2.4, -3.0)],
			["kitchen", Vector3(-3.0, 2.4, -9.0)], ["living", Vector3(3.6, 2.4, -2.5)], ["study", Vector3(3.6, 2.4, -7.0)],
			["bath", Vector3(3.6, 2.4, -10.5)]]:
		light(r[1], 1.3, 6.5)
	_ground_furniture()


## Each room's own wallpaper on the inside of the outside walls, around the
## doors and windows.
func _paper_rooms(y: float, ops: Dictionary, papers: Dictionary) -> void:
	var off := T * 0.5 + 0.004
	for r in info.rooms:
		if not papers.has(r.id) or absf(r.y0 - y) > 0.01:
			continue
		var rect: Rect2 = r.rect
		var mat: String = papers[r.id]
		if rect.end.y >= -0.01:
			_strip("x", -off, rect.position.x, rect.end.x, y, ops.s, mat)
		if rect.position.y <= -11.99:
			_strip("x", -12.0 + off, rect.position.x, rect.end.x, y, ops.n, mat)
		if rect.position.x <= -5.99:
			_strip("z", -6.0 + off, rect.position.y, rect.end.y, y, ops.w, mat)
		if rect.end.x >= 5.99:
			_strip("z", 6.0 - off, rect.position.y, rect.end.y, y, ops.e, mat)


func _strip(axis: String, c: float, a0: float, a1: float, y0: float, ops: Array, mat: String) -> void:
	var cur := a0
	var sorted := ops.filter(func(o): return o[0] > a0 and o[0] < a1)
	sorted.sort_custom(func(p, q): return p[0] < q[0])
	for o in sorted:
		var oa: float = o[0] - o[1] * 0.5
		var ob: float = o[0] + o[1] * 0.5
		_sheet(axis, c, cur, oa, y0, y0 + H, mat)
		_sheet(axis, c, oa, ob, y0, y0 + o[2], mat)
		_sheet(axis, c, oa, ob, y0 + o[3], y0 + H, mat)
		cur = ob
	_sheet(axis, c, cur, a1, y0, y0 + H, mat)


func _sheet(axis: String, c: float, a: float, b: float, ylo: float, yhi: float, mat: String) -> void:
	if b - a < 0.01 or yhi - ylo < 0.01:
		return
	if axis == "x":
		Props.box(root, Vector3(b - a, yhi - ylo, 0.008), Vector3((a + b) * 0.5, (ylo + yhi) * 0.5, c), m(mat))
	else:
		Props.box(root, Vector3(0.008, yhi - ylo, b - a), Vector3(c, (ylo + yhi) * 0.5, (a + b) * 0.5), m(mat))


func _ground_furniture() -> void:
	# kitchen: fridge with the house rules, table, the drawer
	prop("fridge", Vector3(-1.8, 0, -11.4), PI)
	inter("fridge", Vector3(-1.8, 1.3, -11.0), "Read the note on the fridge")
	boxc(Vector3(2.4, 0.9, 0.6), Vector3(-3.4, 0.45, -11.6), "counter")
	inter("drawer", Vector3(-3.4, 0.85, -11.2), "Kitchen drawer")
	# downstairs bathroom: a medicine cabinet over the sink
	boxc(Vector3(0.12, 0.5, 0.6), Vector3(5.92, 1.5, -10.6), "wood_dark")
	inter("bath_cabinet", Vector3(5.7, 1.5, -10.6), "Bathroom cabinet")
	# dining room: seven chairs round the table, the 1989 likeness on the wall
	prop("table", Vector3(-3.6, 0, -3.0))
	var chairs := []
	var cpos := [Vector3(-4.6, 0, -3.6), Vector3(-3.6, 0, -3.8), Vector3(-2.6, 0, -3.6),
		Vector3(-4.6, 0, -2.4), Vector3(-3.6, 0, -2.2), Vector3(-2.6, 0, -2.4), Vector3(-5.4, 0, -3.0)]
	for i in cpos.size():
		var p: Vector3 = cpos[i]
		var ch := _chair(p, atan2(-3.6 - p.x, -3.0 - p.z))
		chairs.append(ch)
	inter("chairs", Vector3(-3.6, 0.9, -3.0), "Count the chairs", 2.4)
	_frame(Vector3(-3.6, 1.6, -5.88), 0.0, 0.5, 0.4)
	inter("likeness_dining", Vector3(-3.6, 1.6, -5.8), "The likeness on the wall")
	inter("polaroid_1", Vector3(-3.2, 0.82, -3.0), "A Polaroid on the table")
	Props.box(root, Vector3(0.1, 0.005, 0.12), Vector3(-3.2, 0.785, -3.0), m("white"))
	info.likeness["dining_1989"] = {"eye": Vector3(-3.6, 1.55, -0.6), "look": Vector3(-3.6, 0.7, -4.5), "hide": [chairs[6]]}
	# hall: the clock, the bureau with its envelopes, the phone
	boxc(Vector3(0.5, 2.0, 0.35), Vector3(-0.9, 1.0, -1.2), "wood_dark")
	Props.cyl(root, 0.15, 0.15, 0.03, Vector3(-0.72, 1.6, -1.2), m("white")).rotation.z = PI * 0.5
	inter("clock", Vector3(-0.7, 1.5, -1.2), "The hall clock")
	boxc(Vector3(0.45, 0.9, 1.2), Vector3(0.9, 0.45, -3.6), "wood")
	for k in 3:
		_frame(Vector3(1.07, 1.35 + k * 0.32, -3.6 + (k - 1) * 0.35), -PI * 0.5, 0.22, 0.17)
	inter("bureau", Vector3(0.8, 1.0, -3.6), "Envelopes on the bureau")
	prop("phone_table", Vector3(0.85, 0, -10.0), -PI * 0.5)
	inter("phone", Vector3(0.8, 0.9, -10.0), "The telephone")
	prop("coat_rack", Vector3(0.85, 0, -0.6))
	# living room
	prop("sofa", Vector3(3.6, 0, -0.9), PI)
	prop("armchair", Vector3(5.2, 0, -3.6), -PI * 0.5)
	prop("lamp", Vector3(5.4, 0, -0.5))
	prop("plant", Vector3(1.8, 0, -4.4))
	prop("coffee_table", Vector3(3.6, 0, -2.3))
	# a little side table under a cloth, by the window
	Props.cyl(root, 0.3, 0.34, 0.68, Vector3(2.0, 0.34, -0.6), m("tablecloth"), 14)
	Props.collider(root, Vector3(0.6, 0.7, 0.6), Vector3(2.0, 0.35, -0.6))
	# study: Walt's desk
	boxc(Vector3(1.6, 0.78, 0.8), Vector3(4.6, 0.39, -8.4), "wood_dark")
	inter("desk", Vector3(4.6, 0.9, -8.0), "Walt's desk")
	prop("dresser", Vector3(5.6, 0, -5.8), -PI * 0.5)
	# bath
	prop("toilet", Vector3(5.5, 0, -11.5), -PI * 0.5)
	prop("sink", Vector3(3.0, 0, -11.7))


func _chair(p: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	root.add_child(n)
	n.position = p
	n.rotation.y = yaw
	Props.box(n, Vector3(0.42, 0.05, 0.42), Vector3(0, 0.45, 0), m("wood"))
	Props.box(n, Vector3(0.42, 0.5, 0.05), Vector3(0, 0.72, -0.19), m("wood"))
	for lx in [-0.18, 0.18]:
		for lz in [-0.18, 0.18]:
			Props.box(n, Vector3(0.04, 0.45, 0.04), Vector3(lx, 0.225, lz), m("wood"))
	Props.collider(n, Vector3(0.44, 0.9, 0.44), Vector3(0, 0.45, 0))
	return n


func _frame(pos: Vector3, yaw: float, w: float, h: float) -> void:
	var n := Node3D.new()
	root.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	Props.box(n, Vector3(w, h, 0.03), Vector3.ZERO, m("wood_dark"))
	Props.box(n, Vector3(w - 0.06, h - 0.06, 0.035), Vector3.ZERO, m("paper"))


# ------------------------------------------------------------ cellar

func _cellar() -> void:
	var y := CELLAR
	slab(-6.0, -12.0, 6.0, 0.0, y, "concrete")
	# its ceiling is the underside of the ground floor; paint it
	Props.box(root, Vector3(12.0, 0.02, 12.0), Vector3(0, -0.21, -6.0), m("ceiling"))
	wall("x", 0.0, -6.0, 6.0, y, H, "concrete", null, [])
	wall("x", -12.0, -6.0, 6.0, y, H, null, "concrete", [])
	wall("z", -6.0, -12.0, 0.0, y, H, null, "concrete", [])
	wall("z", 6.0, -12.0, 0.0, y, H, "concrete", null, [])
	room("cellar", -6.0, -12.0, 6.0, 0.0, y)
	# stair rail on the open side
	boxc(Vector3(0.06, 1.0, 3.2), Vector3(-0.05, y + 0.5 + 1.3, -6.2), "wood_dark", false)
	# generator, breaker panel, coal bin, the steel door behind it
	boxc(Vector3(1.4, 1.0, 0.9), Vector3(2.0, y + 0.5, -10.6), "metal")
	Props.cyl(root, 0.18, 0.18, 0.5, Vector3(1.4, y + 1.25, -10.6), m("metal"))
	inter("generator", Vector3(2.0, y + 1.0, -10.1), "The generator")
	boxc(Vector3(0.7, 0.9, 0.15), Vector3(4.4, y + 1.5, -11.85), "steel")
	inter("breaker", Vector3(4.4, y + 1.5, -11.6), "The breaker panel")
	boxc(Vector3(2.2, 1.1, 1.6), Vector3(4.6, y + 0.55, -1.6), "black")
	Props.box(root, Vector3(1.2, 2.2, 0.06), Vector3(2.4, y + 1.1, -0.13), m("steel"))
	inter("steel_door", Vector3(2.4, y + 1.2, -0.4), "A steel door")
	inter("chute", Vector3(5.6, y + 1.6, -2.0), "The coal chute", 2.2)
	Props.box(root, Vector3(0.9, 0.9, 0.6), Vector3(5.6, y + 2.1, -2.0), m("steel"))
	# a single bulb, on the house circuit
	light(Vector3(0, y + 2.3, -6.0), 1.0, 8.0)
	# Walt's glow marks: little painted arrows from the stairs to the generator
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.45, 0.9, 0.4)
	for p in [Vector3(-0.4, y + 0.01, -3.9), Vector3(0.5, y + 0.01, -5.3), Vector3(1.1, y + 0.01, -6.8),
			Vector3(1.5, y + 0.01, -8.3), Vector3(1.9, y + 0.01, -9.7)]:
		var mk := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.18, 0.18)
		mk.mesh = pm
		mk.material_override = mat
		root.add_child(mk)
		mk.position = p
		mk.rotation.y = PI * 0.25
		mk.visible = false
		info.glow.append(mk)


# ------------------------------------------------------------ upstairs

func _upstairs() -> void:
	var y := UP
	slab(-6.0, -12.0, 6.0, 0.0, y, "floor_wood", [-1.2, -8.6, -0.1, -4.2], "ceiling")
	room("landing", -1.2, -12.0, 1.2, 0.0, y)
	room("casey", -6.0, -6.0, -1.2, 0.0, y)
	room("orla", -6.0, -12.0, -1.2, -6.0, y)
	room("sewing", 1.2, -8.0, 6.0, 0.0, y)
	room("bath_up", 1.2, -12.0, 6.0, -8.0, y)
	var win := 0.9
	var pin := "wall_bed"
	wall("x", 0.0, -6.0, 6.0, y, H, pin, "siding", [[-3.6, 1.2, win, 2.0], [3.6, 1.2, win, 2.0]])
	# the landing window looks north, at the barn
	wall("x", -12.0, -6.0, 6.0, y, H, "siding", pin, [[0.0, 1.0, 0.9, 2.1], [-3.6, 1.0, win, 2.0]])
	wall("z", -6.0, -12.0, 0.0, y, H, "siding", pin, [[-3.0, 1.2, win, 2.0], [-9.0, 1.0, win, 2.0]])
	wall("z", 6.0, -12.0, 0.0, y, H, pin, "siding", [[-4.0, 1.2, win, 2.0]])
	_paper_rooms(y, {"s": [[-3.6, 1.2, win, 2.0], [3.6, 1.2, win, 2.0]], "n": [[0.0, 1.0, 0.9, 2.1], [-3.6, 1.0, win, 2.0]],
		"w": [[-3.0, 1.2, win, 2.0], [-9.0, 1.0, win, 2.0]], "e": [[-4.0, 1.2, win, 2.0]]},
		{"casey": "wall_casey", "orla": "wall_bed", "landing": "wall_hall", "sewing": "wall_living", "bath_up": "wall_bath"})
	wall("z", -1.2, -12.0, 0.0, y, H, "wall_casey", "wall_hall", [[-2.0, 1.0, 0.0, 2.1], [-10.2, 1.0, 0.0, 2.1]])
	wall("z", 1.2, -12.0, 0.0, y, H, "wall_hall", "wall_living", [[-3.0, 1.0, 0.0, 2.1], [-10.0, 0.9, 0.0, 2.1]])
	wall("x", -6.0, -6.0, -1.2, y, H, "wall_bed", "wall_casey", [])
	wall("x", -8.0, 1.2, 6.0, y, H, "wall_bath", "wall_living", [])
	# banister round the stairwell
	boxc(Vector3(0.06, 0.9, 4.4), Vector3(-0.08, y + 0.45, -6.4), "wood_dark")
	boxc(Vector3(1.1, 0.9, 0.06), Vector3(-0.65, y + 0.45, -4.2), "wood_dark")
	for r in [Vector3(0, y + 2.4, -2.0), Vector3(0, y + 2.4, -10.5), Vector3(-3.6, y + 2.4, -3.0), Vector3(-3.6, y + 2.4, -9.0),
			Vector3(3.6, y + 2.4, -4.0), Vector3(3.6, y + 2.4, -10.0)]:
		light(r, 1.2, 6.5)
	# Casey's room: bed, their bag
	prop("bed", Vector3(-4.6, y, -1.4), PI)
	boxc(Vector3(0.6, 0.35, 0.35), Vector3(-2.2, y + 0.175, -0.8), "fabric_blue")
	inter("casey_bag", Vector3(-2.2, y + 0.5, -0.9), "Casey's bag")
	# Orla's bedroom: bed, dresser with the inventories
	prop("bed", Vector3(-4.6, y, -10.6))
	prop("dresser", Vector3(-1.8, y, -7.0), PI * 0.5)
	inter("inventory", Vector3(-1.9, y + 1.0, -7.0), "A ledger on the dresser")
	boxc(Vector3(0.45, 0.55, 0.4), Vector3(-3.3, y + 0.275, -11.7), "wood_dark")
	inter("nightstand", Vector3(-3.3, y + 0.6, -11.4), "Orla's nightstand")
	# sewing room: the likeness camera on its marked feet
	Props.cyl(root, 0.02, 0.02, 1.3, Vector3(3.6, y + 0.65, -3.0), m("wood_dark"))
	boxc(Vector3(0.3, 0.3, 0.4), Vector3(3.6, y + 1.4, -3.0), "wood_dark", false)
	inter("camera", Vector3(3.6, y + 1.3, -3.0), "An old camera on a tripod")
	prop("armchair", Vector3(5.2, y, -6.8), -PI * 0.5)
	boxc(Vector3(1.4, 0.75, 0.7), Vector3(4.6, y + 0.375, -0.6), "wood")  # sewing table
	prop("boxes", Vector3(1.8, y, -7.3))
	prop("toilet", Vector3(5.5, y, -11.5), -PI * 0.5)
	prop("sink", Vector3(3.0, y, -11.7))
	# Casey's room: a desk under the window, a lamp, a chair
	boxc(Vector3(1.2, 0.75, 0.6), Vector3(-3.0, y + 0.375, -0.45), "wood")
	prop("lamp", Vector3(-5.5, y, -5.4))
	_chair(Vector3(-3.0, y, -1.1), PI)
	# Orla's room: a wardrobe and her chair by the window
	boxc(Vector3(1.2, 2.0, 0.6), Vector3(-5.6, y + 1.0, -7.0), "wood_dark")
	prop("armchair", Vector3(-5.2, y, -9.0), PI * 0.5)
	prop("plant", Vector3(-1.8, y, -11.4))
	# a chair on the landing that shouldn't be there
	# (in the corner by the window, clear of the walkway beside the stairwell)
	info["landing_chair"] = _chair(Vector3(-0.8, y, -11.3), 0.0)
	inter("landing_window", Vector3(0.0, y + 1.5, -11.7), "Look out of the window")
	# the attic hatch in the landing ceiling
	door("attic", Vector3(0, y + H - 0.03, -1.0), Vector3(0.9, 0.06, 0.9))
	inter("attic_hatch", Vector3(0, y + 2.2, -1.0), "The attic hatch", 1.9)
	info.attic_up = Vector3(0, ATTIC + 0.05, -2.2)
	info.attic_down = Vector3(0, y + 0.05, -1.8)


func _attic() -> void:
	var y := ATTIC
	slab(-6.0, -12.0, 6.0, 0.0, y, "wood", [-0.5, -1.5, 0.5, -0.5], "ceiling")
	room("attic", -6.0, -12.0, 6.0, 0.0, y)
	# gable roof over the whole house, a little headroom down the middle
	for s in [-1.0, 1.0]:
		var r := Props.box(root, Vector3(7.2, 0.15, 12.4), Vector3(s * 3.0, y + 1.6, -6.0), m("roof"))
		r.rotation.z = -s * 0.55
		var ri := Props.box(root, Vector3(7.0, 0.02, 12.0), Vector3(s * 3.0, y + 1.5, -6.0), m("wall_attic"))
		ri.rotation.z = -s * 0.55
	for z in [0.0, -12.0]:
		boxc(Vector3(12.0, 3.2, 0.15), Vector3(0, y + 1.6, z), "wall_attic")
	Props.collider(root, Vector3(0.2, 3.0, 12.0), Vector3(-4.0, y + 1.5, -6.0))
	Props.collider(root, Vector3(0.2, 3.0, 12.0), Vector3(4.0, y + 1.5, -6.0))
	# shelves of likeness albums, one a year, and Walt's trunk
	boxc(Vector3(2.2, 1.4, 0.35), Vector3(-2.0, y + 0.7, -11.6), "wood_dark")
	for k in 28:
		var hgt := 0.28 + fmod(k * 0.37, 0.06)
		Props.box(root, Vector3(0.06, hgt, 0.28), Vector3(-2.95 + k * 0.07, y + 0.75 + hgt * 0.5, -11.55), m("fabric_red" if k % 3 else "fabric_green"))
	inter("albums", Vector3(-2.0, y + 1.0, -11.3), "Likeness albums")
	boxc(Vector3(1.0, 0.55, 0.55), Vector3(2.0, y + 0.275, -10.0), "wood")
	inter("trunk", Vector3(2.0, y + 0.6, -9.6), "Walt's trunk")
	inter("attic_down", Vector3(0, y + 0.4, -1.0), "Climb down", 1.4)
	light(Vector3(0, y + 1.6, -6.0), 0.9, 7.0)


# ------------------------------------------------------------ outbuildings

func _shed(x0: float, z0: float, x1: float, z1: float, h: float, mat_out: String, mat_in: String, door_side: String, door_at: float, door_w: float) -> void:
	var ops_s := [[door_at, door_w, 0.0, h - 0.3]] if door_side == "s" else []
	var ops_n := [[door_at, door_w, 0.0, h - 0.3]] if door_side == "n" else []
	var ops_w := [[door_at, door_w, 0.0, h - 0.3]] if door_side == "w" else []
	var ops_e := [[door_at, door_w, 0.0, h - 0.3]] if door_side == "e" else []
	wall("x", z1, x0, x1, 0.0, h, mat_in, mat_out, ops_s)
	wall("x", z0, x0, x1, 0.0, h, mat_out, mat_in, ops_n)
	wall("z", x0, z0, z1, 0.0, h, mat_out, mat_in, ops_w)
	wall("z", x1, z0, z1, 0.0, h, mat_in, mat_out, ops_e)
	Props.box(root, Vector3(x1 - x0 + 0.6, 0.15, z1 - z0 + 0.6), Vector3((x0 + x1) * 0.5, h + 0.08, (z0 + z1) * 0.5), m("roof"))


func _barn() -> void:
	_shed(-6.0, -38.0, 6.0, -28.0, 5.2, "barn", "wood", "s", 0.0, 3.2)
	Props.box(root, Vector3(12.0, 0.02, 10.0), Vector3(0, 0.01, -33.0), m("straw_floor"))
	room("barn", -6.0, -38.0, 6.0, -28.0, 0.0)
	# the hayloft over the back half; the ladder's hauled up
	slab(-6.0, -38.0, 6.0, -34.0, 3.0, "wood")
	for k in 4:
		boxc(Vector3(1.1, 0.6, 0.5), Vector3(-4.0 + k * 1.3, 3.3, -36.5), "hay")
	boxc(Vector3(0.5, 0.6, 0.4), Vector3(3.5, 3.3, -35.0), "metal")  # the fuel can
	# Walt's bench and the lamp left burning over it (you see it from the landing)
	boxc(Vector3(2.4, 0.9, 0.7), Vector3(-3.6, 0.45, -29.0), "wood_dark")
	var lamp := light(Vector3(-3.6, 1.9, -29.3), 1.6, 8.0, Color(1.0, 0.82, 0.5), false)
	info.barn_lamp = lamp
	inter("barn_bench", Vector3(-3.6, 1.0, -29.3), "Walt's bench")
	boxc(Vector3(0.4, 0.4, 0.4), Vector3(2.0, 0.2, -33.6), "metal")  # winch
	# down on the barn floor: bales and feed sacks along the west stalls
	# (the kind of thing it can be)
	boxc(Vector3(1.1, 0.5, 0.5), Vector3(-5.2, 0.25, -32.0), "hay")
	boxc(Vector3(1.1, 0.5, 0.5), Vector3(-5.2, 0.25, -32.7), "hay")
	boxc(Vector3(1.1, 0.5, 0.5), Vector3(-5.2, 0.75, -32.35), "hay")
	for k in 3:
		var sk := Props.sphere(root, 0.27, Vector3(-5.3 + k * 0.62, 0.36, -30.5), m("burlap"), 0.72)
		sk.scale = Vector3(1.0, 1.0, 0.8)
		Props.collider(root, Vector3(0.5, 0.7, 0.45), Vector3(-5.3 + k * 0.62, 0.35, -30.5))
	inter("winch", Vector3(2.0, 0.8, -33.4), "A winch")
	# stalls along the east side
	for z in [-36.0, -33.5, -31.0]:
		boxc(Vector3(2.4, 1.3, 0.1), Vector3(4.8, 0.65, z), "wood")


func _garage() -> void:
	_shed(14.0, -8.0, 22.0, 0.0, 3.2, "siding", "concrete", "w", -4.0, 3.0)
	Props.box(root, Vector3(8.0, 0.02, 8.0), Vector3(18.0, 0.01, -4.0), m("concrete"))
	room("garage", 14.0, -8.0, 22.0, 0.0, 0.0)
	# Walt's truck, up on blocks
	var tr := Node3D.new()
	root.add_child(tr)
	tr.position = Vector3(18.0, 0.35, -4.0)
	tr.rotation.y = PI * 0.5
	Props.box(tr, Vector3(2.0, 0.9, 5.0), Vector3(0, 0.8, 0), m("fabric_green"))
	Props.box(tr, Vector3(1.9, 0.8, 1.8), Vector3(0, 1.6, -0.8), m("fabric_green"))
	for bx in [-0.8, 0.8]:
		for bz in [-1.6, 1.6]:
			Props.box(tr, Vector3(0.4, 0.35, 0.4), Vector3(bx, -0.175, bz), m("concrete"))
	Props.collider(tr, Vector3(2.1, 2.1, 5.1), Vector3(0, 1.0, 0))
	inter("truck", Vector3(17.0, 1.2, -4.0), "Walt's truck")
	# the pegboard with its painted outlines
	boxc(Vector3(0.05, 1.2, 2.4), Vector3(21.85, 1.5, -4.0), "card")
	inter("pegboard", Vector3(21.5, 1.5, -4.0), "Walt's pegboard")
	boxc(Vector3(0.8, 0.9, 2.0), Vector3(21.4, 0.45, -1.4), "wood_dark")
	inter("garage_drawers", Vector3(21.0, 0.9, -1.4), "A chest of drawers")


func _greenhouse() -> void:
	var x0 := -26.0
	var z0 := -14.0
	var x1 := -16.0
	var z1 := -6.0
	room("greenhouse", x0, z0, x1, z1, 0.0)
	Props.box(root, Vector3(x1 - x0, 0.02, z1 - z0), Vector3((x0 + x1) * 0.5, 0.01, (z0 + z1) * 0.5), m("soil"))
	# low brick walls with a frame of glazing bars above; you can see in
	wall("x", z1, x0, x1, 0.0, 0.8, "concrete", "concrete", [])
	wall("x", z0, x0, x1, 0.0, 0.8, "concrete", "concrete", [])
	wall("z", x0, z0, z1, 0.0, 0.8, "concrete", "concrete", [])
	wall("z", x1, z0, z1, 0.0, 0.8, "concrete", "concrete", [[-10.0, 1.2, 0.0, 0.8]])
	for z in range(int(z0), int(z1) + 1, 2):
		for x in [x0, x1]:
			boxc(Vector3(0.06, 2.4, 0.06), Vector3(x, 2.0, z), "white", false)
	for x in range(int(x0), int(x1) + 1, 2):
		for z in [z0, z1]:
			boxc(Vector3(0.06, 2.4, 0.06), Vector3(x, 2.0, z), "white", false)
	# invisible glass: you can't walk through the panes
	Props.collider(root, Vector3(x1 - x0, 2.4, 0.1), Vector3((x0 + x1) * 0.5, 2.0, z0))
	Props.collider(root, Vector3(x1 - x0, 2.4, 0.1), Vector3((x0 + x1) * 0.5, 2.0, z1))
	Props.collider(root, Vector3(0.1, 2.4, z1 - z0), Vector3(x0, 2.0, (z0 + z1) * 0.5))
	Props.collider(root, Vector3(0.1, 2.4, 3.4), Vector3(x1, 2.0, z0 + 1.7))
	Props.collider(root, Vector3(0.1, 2.4, 3.4), Vector3(x1, 2.0, z1 - 1.7))
	for s in [-1.0, 1.0]:
		var r := Props.box(root, Vector3(5.4, 0.04, z1 - z0), Vector3((x0 + x1) * 0.5 + s * 2.5, 3.6, (z0 + z1) * 0.5), m("white"))
		r.rotation.z = -s * 0.4
	# benches of dead seedlings and the big plants
	boxc(Vector3(6.0, 0.8, 0.8), Vector3(-21.0, 0.4, -13.0), "wood")
	inter("potting_bench", Vector3(-21.0, 1.0, -12.6), "The potting bench")
	for p in [Vector3(-24.5, 0, -8.0), Vector3(-22.0, 0, -8.0), Vector3(-19.5, 0, -8.0), Vector3(-24.5, 0, -10.5)]:
		prop("plant", p)
	info.likeness["greenhouse"] = {"eye": Vector3(-17.0, 1.55, -10.0), "look": Vector3(-22.0, 0.6, -9.0), "hide": []}


# ------------------------------------------------------------ set dressing

## 1950s clutter that makes the rooms look lived in. All of it flat on the
## floor, on the walls or on top of existing furniture, so the fixed layout,
## the paths and the creature's hiding spots don't change. No colliders.
func _dressing() -> void:
	var d := func(size: Vector3, pos: Vector3, mat: String, rot := Vector3.ZERO):
		return Props.box(root, size, pos, m(mat), rot)
	# rugs
	d.call(Vector3(0.7, 0.012, 3.2), Vector3(0.15, 0.018, -2.0), "fabric_red")
	d.call(Vector3(2.2, 0.012, 1.5), Vector3(3.6, 0.018, -2.3), "fabric_blue")
	d.call(Vector3(2.6, 0.012, 2.0), Vector3(-3.6, 0.018, -3.0), "fabric_green")
	d.call(Vector3(0.9, 0.012, 0.6), Vector3(3.0, 0.018, -11.0), "wicker")
	# hall: boots by the front door, a radio on the bureau
	for k in 2:
		d.call(Vector3(0.11, 0.24, 0.26), Vector3(-0.85 + k * 0.14, 0.12, -0.35), "black")
	d.call(Vector3(0.24, 0.22, 0.36), Vector3(0.9, 1.01, -4.0), "wood_dark")
	d.call(Vector3(0.012, 0.12, 0.2), Vector3(0.775, 1.03, -4.0), "shade")
	Props.cyl(root, 0.025, 0.025, 0.02, Vector3(0.77, 0.96, -3.9), m("brass")).rotation.z = PI * 0.5
	# living room: pictures over the plant and the armchair, newspapers,
	# a vase and an ashtray on the coffee table
	_frame(Vector3(2.2, 1.55, -4.88), 0.0, 0.42, 0.52)
	_frame(Vector3(5.2, 1.6, -4.88), 0.0, 0.6, 0.42)
	_frame(Vector3(5.88, 1.6, -1.6), -PI * 0.5, 0.36, 0.44)
	for k in 4:
		d.call(Vector3(0.42, 0.012, 0.3), Vector3(5.55, 0.006 + k * 0.012, -2.55), "paper", Vector3(0, k * 0.21, 0))
	Props.cyl(root, 0.05, 0.035, 0.2, Vector3(3.3, 0.55, -2.3), m("pot"), 8)
	Props.cyl(root, 0.06, 0.06, 0.02, Vector3(3.95, 0.46, -2.2), m("glass"), 8)
	# kitchen: a calendar, a shelf of jars and plates, a kettle and a bread bin
	d.call(Vector3(0.012, 0.42, 0.3), Vector3(-5.89, 1.5, -7.2), "paper")
	d.call(Vector3(0.014, 0.12, 0.3), Vector3(-5.885, 1.66, -7.2), "fabric_red")
	d.call(Vector3(1.4, 0.03, 0.24), Vector3(-5.1, 1.65, -11.78), "wood")
	for k in 4:
		Props.cyl(root, 0.05, 0.05, 0.16, Vector3(-5.6 + k * 0.17, 1.745, -11.76), m("glass" if k % 2 == 0 else "pot"), 8)
	for k in 3:
		d.call(Vector3(0.22, 0.22, 0.015), Vector3(-4.75 + k * 0.08, 1.78, -11.84), "white", Vector3(-0.15, 0, 0))
	Props.cyl(root, 0.08, 0.1, 0.18, Vector3(-2.6, 0.99, -11.6), m("metal"), 10)
	d.call(Vector3(0.36, 0.2, 0.26), Vector3(-4.2, 1.0, -11.62), "wood_dark")
	# study: a typewriter and loose papers on Walt's desk, a framed map
	d.call(Vector3(0.34, 0.1, 0.3), Vector3(4.3, 0.83, -8.45), "black")
	d.call(Vector3(0.3, 0.06, 0.012), Vector3(4.3, 0.91, -8.58), "paper", Vector3(-0.4, 0, 0))
	for k in 3:
		d.call(Vector3(0.21, 0.004, 0.29), Vector3(5.0 + k * 0.05, 0.782 + k * 0.004, -8.4), "paper", Vector3(0, 0.3 * k - 0.2, 0))
	_frame(Vector3(5.88, 1.55, -8.35), -PI * 0.5, 0.7, 0.5)
	# bathroom: a towel on the wall, a bar of soap
	d.call(Vector3(0.4, 0.55, 0.03), Vector3(4.2, 1.2, -11.86), "sheet")
	d.call(Vector3(0.08, 0.03, 0.05), Vector3(3.0, 0.92, -11.6), "white")
	# dining room: a wall clock and two more pictures
	Props.cyl(root, 0.16, 0.16, 0.04, Vector3(-1.32, 1.85, -1.6), m("wood_dark"), 14).rotation.z = PI * 0.5
	Props.cyl(root, 0.13, 0.13, 0.045, Vector3(-1.32, 1.85, -1.6), m("white"), 14).rotation.z = PI * 0.5
	_frame(Vector3(-5.88, 1.6, -5.0), PI * 0.5, 0.34, 0.42)
	_frame(Vector3(-5.88, 1.6, -1.2), PI * 0.5, 0.34, 0.42)
