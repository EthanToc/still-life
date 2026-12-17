class_name Farm
extends RefCounted
## Chapter 1 greybox: the Penner farm inside its hedgerows. The yard with the
## gate and your car, the farmhouse (ground floor, upstairs, attic, cellar)
## with its rear wing, and the barn, garage and greenhouse, all within a
## short dash of each other. Returns everything the chapter needs to hang its
## interactions on, plus the creature's nav graph and spots (`nav`, `spots`,
## `hides`).
##
##   hedge x -22..22, z -60..15
##   north (-z)   coop      barn (x -6..6, z -56..-46, through a cornfield)     woodshed
##                            |  tunnel (cellar -> barn trapdoor)
##                 bulkhead  rear wing (z -17.2..-12): mudroom | back stair | pantry
##   greenhouse  farmhouse (x -6..6, z -12..0) = breezeway = garage
##   (-17..-7,              porch                            (10..18, -9..-1)
##    -12..-4)              drive
##                     car    gate (z 15)
##   south (+z)
##
## Shortcuts, each locked from one side until you open it once:
##   back door (mudroom, nailed: claw hammer from the garage bench),
##   storm doors (root cellar bulkhead, chained outside: bolt cutters, pegboard),
##   foot door (back stair foot -> main cellar, bolted on the cellar side),
##   attic hatch (bolted above: crawl in from the eaves storage),
##   Orla's wardrobe (false back, pushed through from Casey's closet),
##   laundry chute (upstairs bath -> coal room, one way, always).

const H := 2.6       # storey height, floor to ceiling
const UP := 2.8      # upstairs floor level
const ATTIC := 5.6   # attic floor level
const CELLAR := -2.6
const T := 0.2       # wall thickness
const REAR := -17.2  # the rear wing's north wall (main house ends at z -12)
const STEP_Z0 := -12.8  # back stair flights run from here...
const STEP_Z1 := -16.3  # ...to here (landing beyond, to REAR)
## The gate stands 35 m out: from it a long gravel drive runs in past the
## car to the porch.
const GATE_Z := 35.0
const HEDGE := [-22.0, -60.0, 22.0, 35.0]  # x0, z0, x1, z1
# the crawlspace under the dining room and kitchen (the cellar only runs
# under the east half): dirt floor CRAWL_Y, floorboards overhead at -0.2
const CRAWL := [-6.0, -12.0, -1.2, 0.0]
const CRAWL_Y := -1.0
const HATCH_DINING := [-5.55, -5.4, -4.85, -4.7]
const HATCH_KITCHEN := [-4.95, -8.95, -4.25, -8.25]
const HATCH_RUG := [-4.0, -1.6, -3.3, -0.9]   # dining room, south end, by the nest below
const ROOT_GAP_X := -1.85   # the gap in the wall between the crawlspace and the root cellar
const VENT_Z := -1.5     # the vent in the west foundation wall
const HOLE_Z := -10.0    # the gap in the stem wall, down into the cellar
## The lane you drive in on: its centre line from the gate out into the
## dark, between tall hedges. Only the opening drive goes all the way.
const LANE := [Vector3(0, 0, 35.0), Vector3(0, 0, 47.0), Vector3(-2.0, 0, 58.0), Vector3(-6.5, 0, 70.0),
	Vector3(-10.0, 0, 83.0), Vector3(-11.0, 0, 98.0), Vector3(-11.0, 0, 112.0)]
const CAR_AT := Vector3(6.4, 0, 30.5)
## A scarecrow at the lane's verge: the first thing your lamps pick out.
const SCARE_AT := Vector3(-12.3, 0, 86.0)

var root: Node3D
var _lane_seed := 900
var info := {
	"wall_boxes": [],     # {aabb, mat} of the merged wall pieces (what a wall is made of)
	"inter": [],          # {id, pos, r, prompt}
	"lights": [],         # house lights {node, energy}
	"yard_lights": [],
	"doors": {},          # id -> {node, body}
	"likeness": {},       # id -> {eye, look, hide: [Node3D]}
	"glow": [],           # Walt's marks, only seen with the torch off
	"rooms": [],          # {id, rect, y0, y1, lit}
	"windows": [],        # {axis, c, a, b, y0, y1}: glazed openings (looks.gd)
	"start_pos": Vector3(5.9, 0.05, 29.1),   # beside your car's door
	"start_yaw": 0.1,
	"gate_pos": Vector3(0, 1.5, 35.0),
	"nav": {"points": {}, "links": []},  # creature waypoints; a link's 3rd entry names the shortcut that must be open
	"spots": [],          # {pos, kinds, view, room}: where it can sit as a prop, flatten or hide
	"hatches": {},        # id -> {node, body, block, hole: [x0, z0, x1, z1]}: crawlspace trapdoors
	"cracks": [],         # light between the floorboards, seen from the crawlspace
	"crawl": {},          # crawlspace data: rect, floor y, entry points
	"hides": [],          # {id, room, pos}: where the player can hide (for when the AI moves in)
	"doorways": [],       # {axis, c, centre, width, y0, top}: door-sized gaps (FarmHands hangs doors in them)
	"grass": [],          # Rect2 (x, z) of each tall-grass patch: low in it, you're hard to see
}


## Child count of the world when the structure was done: everything after it is
## dressing (tools: scripts/dev_audit.gd).
static var dress_from := 0


static func build(r: Node3D) -> Dictionary:
	var f := Farm.new()
	f.root = r
	f._yard()
	f._house()
	f._cellar()
	f._crawlspace()
	f._upstairs()
	f._attic()
	f._barn()
	f._garage()
	f._greenhouse()
	f._rear_wing()
	f._links()
	f._bulkhead()
	f._tunnel()
	f._yard_cover()
	f._outdoor()
	f._cornfield()
	f._dressing()
	f._creature_data()
	f._flush_static()
	dress_from = r.get_child_count()
	FarmDress.run(f)
	FarmSky.add(r)
	return f.info


# ------------------------------------------------------------ helpers

func m(n: String) -> ShaderMaterial:
	return Props.mat(n)


func boxc(size: Vector3, pos: Vector3, mat: String, collide := true) -> void:
	sbox(size, pos, mat)
	if collide:
		Props.collider(root, size, pos)


# ------------------------------------------------------------ merged static boxes
# Plain structural boxes (walls, trim, floors) are not made one node each: they
# are gathered here and baked into one mesh per material per 8 m chunk. The
# object-space texture is baked in too (vertex UV/UV2/COLOR, the shader's
# "sculpt" path), so every box textures exactly as a loose box would.

var _sb := {}   # "mat|cx|cy|cz" -> {"mat": name, "v": PackedVector3Array, "n": ..., "uv", "uv2", "col", "i"}
const _FACES := [
	[Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0), 0.0],
	[Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0), 0.0],
	[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), 0.5],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), 0.5],
	[Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 1, 0), 1.0],
	[Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0), 1.0],
]


func sbox(size: Vector3, pos: Vector3, mat: String, rot := Vector3.ZERO) -> void:
	var key := "%s|%d|%d|%d" % [mat, floori(pos.x / 8.0), floori(pos.y / 4.0), floori(pos.z / 8.0)]
	if not _sb.has(key):
		_sb[key] = {"mat": mat, "v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(),
			"uv2": PackedVector2Array(), "col": PackedColorArray(), "i": PackedInt32Array()}
	var d: Dictionary = _sb[key]
	var basis := Basis.from_euler(rot)
	var h := size * 0.5
	for fc in _FACES:
		var n: Vector3 = fc[0]
		var u: Vector3 = fc[1]
		var v: Vector3 = fc[2]
		var base: int = d.v.size()
		for corner in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			var lp: Vector3 = (n + u * corner[0] + v * corner[1]) * h
			d.v.append(pos + basis * lp)
			d.n.append(basis * n)
			d.uv.append(Vector2(lp.x, 1.0 - lp.y))
			d.uv2.append(Vector2(lp.z, 0.0))
			d.col.append(Color(1.0, fc[3], 0.0, 1.0))
		# wound so the face looks along n whatever the handedness of (u, v)
		var flip := u.cross(v).dot(n) < 0.0
		for k in ([0, 2, 1, 0, 3, 2] if not flip else [0, 1, 2, 0, 2, 3]):
			d.i.append(base + k)
	if mat.begins_with("wall_") or mat == "siding":
		info.wall_boxes.append({"aabb": AABB(pos - size.abs() * 0.5, size.abs()), "mat": mat})


## Bakes what sbox gathered into meshes. Call once, before the dressing.
func _flush_static() -> void:
	var mats := {}
	for key in _sb:
		var d: Dictionary = _sb[key]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = d.v
		arr[Mesh.ARRAY_NORMAL] = d.n
		arr[Mesh.ARRAY_TEX_UV] = d.uv
		arr[Mesh.ARRAY_TEX_UV2] = d.uv2
		arr[Mesh.ARRAY_COLOR] = d.col
		arr[Mesh.ARRAY_INDEX] = d.i
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if not mats.has(d.mat):
			var sm := Props.new_mat(d.mat)
			sm.set_shader_parameter("sculpt", 1.0)
			mats[d.mat] = sm
		var mi := MeshInstance3D.new()
		mi.name = "Static_" + String(d.mat)
		mi.mesh = mesh
		mi.material_override = mats[d.mat]
		root.add_child(mi)
	_sb.clear()


## A floor/ceiling slab with its top at `ytop`, optionally with holes:
## one [x0, z0, x1, z1] or a list of them. `under` paints a ceiling underneath.
func slab(x0: float, z0: float, x1: float, z1: float, ytop: float, mat: String, hole := [], under := "", th := 0.2) -> void:
	var holes := []
	if not hole.is_empty():
		holes = hole if hole[0] is Array else [hole]
	var xs := [x0, x1]
	var zs := [z0, z1]
	for h in holes:
		for v in [h[0], h[2]]:
			if v > x0 and v < x1 and not xs.has(v):
				xs.append(v)
		for v in [h[1], h[3]]:
			if v > z0 and v < z1 and not zs.has(v):
				zs.append(v)
	xs.sort()
	zs.sort()
	var rects := []
	for j in zs.size() - 1:
		var run := []  # merge solid cells along x
		for i in xs.size() - 1:
			var cx: float = (xs[i] + xs[i + 1]) * 0.5
			var cz: float = (zs[j] + zs[j + 1]) * 0.5
			var solid := true
			for h in holes:
				if cx > h[0] and cx < h[2] and cz > h[1] and cz < h[3]:
					solid = false
					break
			if solid:
				if run.is_empty():
					run = [xs[i], zs[j], xs[i + 1], zs[j + 1]]
				else:
					run[2] = xs[i + 1]
			elif not run.is_empty():
				rects.append(run)
				run = []
		if not run.is_empty():
			rects.append(run)
	for r in rects:
		var w: float = r[2] - r[0]
		var d: float = r[3] - r[1]
		if w <= 0.01 or d <= 0.01:
			continue
		var c := Vector3((r[0] + r[2]) * 0.5, ytop - th * 0.5, (r[1] + r[3]) * 0.5)
		boxc(Vector3(w, th, d), c, mat)
		if under != "":
			sbox(Vector3(w, 0.02, d), c - Vector3(0, th * 0.5 + 0.01, 0), under)


## A straight wall. axis "x" runs along X at z = c (neg skin faces -z, pos
## faces +z); axis "z" runs along Z at x = c (neg faces -x, pos faces +x).
## openings: [centre, width, bottom, top] measured from y0; bottom > 0 makes
## a window (still solid to walk into).
## A thin skin (lino, painted ceiling) over x0..x1, z0..z1 at height y, with
## a rectangular hole [hx0, hz0, hx1, hz1] left open (stairwells).
func _sheet_cut(x0: float, z0: float, x1: float, z1: float, y: float, mat: String, h: Array) -> void:
	for r in [[x0, z0, h[0], z1], [h[2], z0, x1, z1], [h[0], z0, h[2], h[1]], [h[0], h[3], h[2], z1]]:
		if r[2] - r[0] > 0.01 and r[3] - r[1] > 0.01:
			sbox(Vector3(r[2] - r[0], 0.02, r[3] - r[1]), Vector3((r[0] + r[2]) * 0.5, y, (r[1] + r[3]) * 0.5), mat)


func wall(axis: String, c: float, a0: float, a1: float, y0: float, h: float, neg, pos, openings := []) -> void:
	var ops := openings.duplicate()
	ops.sort_custom(func(p, q): return p[0] < q[0])
	for o in ops:
		if o[2] <= 0.0:
			_casing(axis, c, o[0], o[1], y0 + o[3], neg, pos)
			info.doorways.append({"axis": axis, "c": c, "centre": o[0], "width": o[1], "y0": y0, "top": y0 + o[3]})
	var cur := a0
	for o in ops:
		var oa: float = o[0] - o[1] * 0.5
		var ob: float = o[0] + o[1] * 0.5
		_piece(axis, c, cur, oa, y0, y0 + h, neg, pos, true)
		var bot: float = o[2]
		var top: float = o[3]
		if bot > 0.0:
			info.windows.append({"axis": axis, "c": c, "a": oa, "b": ob, "y0": y0 + bot, "y1": y0 + top, "floor": y0})
			_window_trim(axis, c, oa, ob, y0 + bot, y0 + top, neg, pos)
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
	_crown(axis, c, a, b, ylo, yhi, neg, pos)
	var mid := (a + b) * 0.5
	var ym := (ylo + yhi) * 0.5
	var hh := yhi - ylo
	if axis == "x":
		if neg != null:
			sbox(Vector3(b - a, hh, T * 0.5), Vector3(mid, ym, c - T * 0.25), neg)
		if pos != null:
			sbox(Vector3(b - a, hh, T * 0.5), Vector3(mid, ym, c + T * 0.25), pos)
		if collide:
			Props.collider(root, Vector3(b - a, hh, T), Vector3(mid, ym, c))
	else:
		if neg != null:
			sbox(Vector3(T * 0.5, hh, b - a), Vector3(c - T * 0.25, ym, mid), neg)
		if pos != null:
			sbox(Vector3(T * 0.5, hh, b - a), Vector3(c + T * 0.25, ym, mid), pos)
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
			sbox(Vector3(b - a, hb, 0.024), Vector3((a + b) * 0.5, ylo + hb * 0.5, c + off), "wood_dark")
			sbox(Vector3(b - a, 0.025, 0.036), Vector3((a + b) * 0.5, ylo + hb + 0.012, c + off + side * 0.006), "wood_dark")
		else:
			sbox(Vector3(0.024, hb, b - a), Vector3(c + off, ylo + hb * 0.5, (a + b) * 0.5), "wood_dark")
			sbox(Vector3(0.036, 0.025, b - a), Vector3(c + off + side * 0.006, ylo + hb + 0.012, (a + b) * 0.5), "wood_dark")


## Crown moulding where a papered wall piece meets its ceiling: a deep cove
## strip and a thin lower fillet, so the corner reads as built, not butted.
func _crown(axis: String, c: float, a: float, b: float, ylo: float, yhi: float, neg, pos) -> void:
	if absf((yhi - ylo) - H) > 0.02:
		return
	var on_floor := false
	for f in FLOORS:
		if absf(ylo - f) < 0.02:
			on_floor = true
	if not on_floor:
		return
	for side in [-1.0, 1.0]:
		if not _papered(neg if side < 0.0 else pos):
			continue
		var off1: float = side * (T * 0.5 + 0.022)
		var off2: float = side * (T * 0.5 + 0.01)
		if axis == "x":
			sbox(Vector3(b - a, 0.09, 0.044), Vector3((a + b) * 0.5, yhi - 0.045, c + off1), "wood_dark")
			sbox(Vector3(b - a, 0.025, 0.02), Vector3((a + b) * 0.5, yhi - 0.105, c + off2), "wood_dark")
		else:
			sbox(Vector3(0.044, 0.09, b - a), Vector3(c + off1, yhi - 0.045, (a + b) * 0.5), "wood_dark")
			sbox(Vector3(0.02, 0.025, b - a), Vector3(c + off2, yhi - 0.105, (a + b) * 0.5), "wood_dark")


## Flat boards round a window on both faces of the wall: side boards, a head
## with an overhang, and an apron under the sill. Looks only, no colliders.
func _window_trim(axis: String, c: float, oa: float, ob: float, ylo: float, yhi: float, neg, pos) -> void:
	var bw := 0.1
	var wid := ob - oa
	for side in [-1.0, 1.0]:
		var face = neg if side < 0.0 else pos
		if face == null:
			continue
		var mt := "wood_dark" if _papered(face) else "white"
		var off: float = side * (T * 0.5 + 0.016)
		for e in [-1.0, 1.0]:
			var at: float = (oa + ob) * 0.5 + e * (wid * 0.5 + bw * 0.5)
			_trim_box(axis, c + off, at, bw, 0.032, ylo - 0.02, yhi + bw + 0.02, mt)
		_trim_box(axis, c + off + side * 0.012, (oa + ob) * 0.5, wid + bw * 2.0 + 0.06, 0.056, yhi, yhi + bw * 0.8, mt)
		if not _papered(face):
			# outside: a sloped-looking sill board that sticks out
			_trim_box(axis, c + off + side * 0.03, (oa + ob) * 0.5, wid + bw * 2.0, 0.1, ylo - 0.05, ylo, mt)
		else:
			_trim_box(axis, c + off, (oa + ob) * 0.5, wid + bw * 0.6, 0.034, ylo - 0.2, ylo - 0.07, mt)


## One board of trim: `a_c` along the wall, `w` wide along it, `d` deep, y0 to y1.
func _trim_box(axis: String, at_c: float, a_c: float, w: float, d: float, y0: float, y1: float, mat: String) -> void:
	var pos := Vector3(a_c, (y0 + y1) * 0.5, at_c) if axis == "x" else Vector3(at_c, (y0 + y1) * 0.5, a_c)
	var size := Vector3(w, y1 - y0, d) if axis == "x" else Vector3(d, y1 - y0, w)
	sbox(size, pos, mat)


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
				sbox(Vector3(w, h + w, 0.028), Vector3(at, y0 + (h + w) * 0.5, c + off), "wood_dark")
			else:
				sbox(Vector3(0.028, h + w, w), Vector3(c + off, y0 + (h + w) * 0.5, at), "wood_dark")
		if axis == "x":
			sbox(Vector3(width + w * 2.0, w, 0.028), Vector3(centre, top_y + w * 0.5, c + off), "wood_dark")
		else:
			sbox(Vector3(0.028, w, width + w * 2.0), Vector3(c + off, top_y + w * 0.5, centre), "wood_dark")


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
		# the mass under the treads is solid too (the walker's ramp below is only a
		# thin plate): a block that stops 0.25 under each tread top, just below the plate
		if solid:
			var ctop := ytop - 0.25
			if ctop - ybot > 0.03:
				Props.collider(root, Vector3(x1 - x0, ctop - ybot, absf(zb - za)), Vector3((x0 + x1) * 0.5, (ctop + ybot) * 0.5, (za + zb) * 0.5))
	if not info.has("stairs"):
		info["stairs"] = []
	info.stairs.append({"x0": x0, "x1": x1, "zs": z_start, "ze": z_end, "ys": y_start, "ye": y_end, "solid": solid})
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
	# (and the storm doors' well behind the rear wing)
	slab(-60, -80, 60, 50, 0.0, "grass", [[-6.0, REAR, 6.0, 0.0], [-5.1, -20.5, -3.9, REAR], [-7.0, VENT_Z - 0.5, -6.0, VENT_Z + 0.5]])
	# the drive, from the gate to the porch
	Props.box(root, Vector3(3.6, 0.02, 32.8), Vector3(0, 0.01, 18.8), m("gravel"))
	Props.box(root, Vector3(10.0, 0.02, 4.6), Vector3(5.0, 0.01, 30.4), m("gravel"))
	# the long way in: a hedge-free verge of grass either side, fence posts and a
	# lamp half way, so the walk has something to look at
	for zz in range(6, 34, 4):
		for sx in [-2.6, 2.6]:
			var fp := Props.decor("fence_bay" if zz < 30 else "fence_post")   # tools/blender/build_farm_props.py
			fp.position = Vector3(sx, 0.0, float(zz))
			fp.rotation.y = sin(zz * 1.7 + sx) * 0.08
			root.add_child(fp)
	info.yard_lights.append({"node": light(Vector3(-2.4, 3.8, 20.0), 1.4, 10.0, Color(1.0, 0.8, 0.55), false), "energy": 1.4})
	boxc(Vector3(0.12, 4.0, 0.12), Vector3(-2.4, 2.0, 20.2), "wood_dark")
	# hedgerows: too tall to see over, the walls of the map
	var hx0: float = HEDGE[0]
	var hx1: float = HEDGE[2]
	var hz0: float = HEDGE[1]
	var hz1: float = HEDGE[3]
	var hh := 3.6
	_hedge(Vector3(hx0, 0, hz0), Vector3(hx1, 0, hz0), hh)
	_hedge(Vector3(hx0, 0, hz0), Vector3(hx0, 0, hz1), hh)
	_hedge(Vector3(hx1, 0, hz0), Vector3(hx1, 0, hz1), hh)
	_hedge(Vector3(hx0, 0, hz1), Vector3(-3.4, 0, hz1), hh)
	_hedge(Vector3(3.4, 0, hz1), Vector3(hx1, 0, hz1), hh)
	_lane(hh)
	# old trees in the yard along the drive, the way a real farm has them
	for tp in [[Vector3(-12.0, 0, 9.0), 8.5], [Vector3(13.0, 0, 11.0), 7.5], [Vector3(-15.0, 0, 3.0), 9.0], [Vector3(16.0, 0, 5.0), 8.0]]:
		Foliage.tree(root, tp[0], tp[1], int(tp[0].x * 7.0 + tp[0].z), true)
	# the gate: two tall leaves on steel posts, open when you arrive
	for s in [-1.0, 1.0]:
		boxc(Vector3(0.3, 4.2, 0.3), Vector3(s * 3.2, 2.1, hz1), "steel")
		var leaf := Node3D.new()
		root.add_child(leaf)
		leaf.position = Vector3(s * 3.05, 0, hz1)
		var w := 3.0
		var bars := Props.decor("gate_leaf")   # modelled; built for -X, mirrored for the other side
		bars.scale.x = s
		leaf.add_child(bars)
		var col := Props.collider(leaf, Vector3(w, 3.9, 0.15), Vector3(-s * w * 0.5, 1.95, 0))
		leaf.rotation.y = s * -1.45  # swung open, inward
		info["gate_" + ("l" if s < 0.0 else "r")] = {"node": leaf, "body": col, "side": s}
	# keypad on a post just inside
	var pad := Props.decor("keypad")
	pad.position = Vector3(4.2, 0, hz1 - 1.6)
	root.add_child(pad)
	Props.collider(root, Vector3(0.15, 1.3, 0.15), Vector3(4.2, 0.65, hz1 - 1.6))
	var led := light(Vector3(4.2, 1.45, hz1 - 1.8), 0.6, 1.2, Color(0.3, 1.0, 0.4), false)
	info.keypad_led = led
	inter("keypad", Vector3(4.2, 1.35, hz1 - 1.8), "Use the keypad")
	inter("gate", Vector3(0, 1.4, hz1 - 1.0), "Gate", 2.6)
	# your car, pulled in on the gravel beside the drive, nose to the east,
	# the driver's door toward the house (the opening drive ends here)
	var car: Dictionary = Car.build(root)
	car.node.position = CAR_AT + Vector3(0, 0.05, 0)   # tyres were 80 mm into the gravel
	car.node.rotation.y = PI * 0.5
	info.car = car
	inter("car", Vector3(6.4, 1.0, 29.5), "Your car")
	# a yard lamp on a pole by the drive
	boxc(Vector3(0.12, 4.0, 0.12), Vector3(2.4, 2.0, 7.0), "wood_dark")
	Props.box(root, Vector3(0.4, 0.15, 0.3), Vector3(2.4, 4.0, 6.85), m("metal"))
	info.yard_lights.append({"node": light(Vector3(2.4, 3.8, 6.8), 1.6, 10.0, Color(1.0, 0.8, 0.55), false), "energy": 1.6})
	# the coal chute hatch on the east side of the house
	boxc(Vector3(0.9, 0.3, 0.9), Vector3(6.6, 0.15, -10.5), "steel")
	info.chute_out = Vector3(7.4, 0.05, -10.5)


func _hedge(a: Vector3, b: Vector3, h: float) -> void:
	var d := b - a
	var len := d.length()
	var mid := (a + b) * 0.5
	var size := Vector3(len + 1.6, h, 1.6) if absf(d.x) > absf(d.z) else Vector3(1.6, h, len + 1.6)
	boxc(size, mid + Vector3(0, h * 0.5, 0), "hedge")
	# leaves over the box: tiers of irregular clumps, three greens (Foliage)
	Foliage.hedge(root, a, b, h, 1.6, 3)


## The lane: gravel between two tall hedges that wind away from the gate,
## telephone poles carrying the line in, a mailbox by the gate, a few trees
## standing up over the hedges. A dead end out past the last bend.
func _lane(hh: float) -> void:
	slab(-40, 50, 25, 130, 0.0, "grass")
	var pts: Array = LANE
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var d := (b - a).normalized()
		var side := Vector3(-d.z, 0, d.x)
		var ext := 0.0 if i == 0 else 1.2
		for sgn in [-1.0, 1.0]:
			# Ethan 2026-12-16: the road runs through a cornfield, not hedges. The
			# wall stays (invisible, solid); the corn stands in front of and behind it.
			_seg(a + side * sgn * 3.4 - d * ext, b + side * sgn * 3.4 + d * 1.2, hh, "hedge", 1.6, false)
		var steps := int(a.distance_to(b) / 1.6) + 1
		for k in steps:
			var p := a.lerp(b, float(k) / steps)
			for sx in [-1.0, 1.0]:
				_lane_seed += 1
				var x0: float = p.x + (2.2 if sx > 0.0 else -9.0)
				Grass.patch(root, x0, p.z - 0.8, x0 + 6.8, p.z + 0.8, 0.0, 6.5, _lane_seed, 2.6)
		# the gravel, and the grass strip down its middle
		var mid := (a + b) * 0.5
		var yaw := atan2(d.x, d.z)
		Props.box(root, Vector3(3.2, 0.02, a.distance_to(b) + 1.0), mid + Vector3(0, 0.012, 0), m("gravel"), Vector3(0, yaw, 0))
		Props.box(root, Vector3(0.5, 0.025, a.distance_to(b) + 1.0), mid + Vector3(0, 0.014, 0), m("grass"), Vector3(0, yaw, 0))
	var last: Vector3 = pts[pts.size() - 1]
	_seg(last + Vector3(-3.6, 0, 0), last + Vector3(3.6, 0, 0), hh, "hedge", 1.6)
	# the line in: poles along the east side of the lane, the wire sagging between
	var poles := [Vector3(4.6, 0, 42.0), Vector3(3.2, 0, 54.0), Vector3(-1.0, 0, 66.0), Vector3(-5.2, 0, 78.0), Vector3(-7.4, 0, 91.0), Vector3(-8.0, 0, 105.0)]
	for i in poles.size():
		var p: Vector3 = poles[i]
		Props.cyl(root, 0.11, 0.14, 7.0, p + Vector3(0, 3.5, 0), m("wood_dark"), 6)
		Props.box(root, Vector3(1.2, 0.1, 0.1), p + Vector3(0, 6.6, 0), m("wood_dark"))
		if i > 0:
			var q: Vector3 = poles[i - 1]
			for off in [-0.5, 0.5]:
				var a2 := q + Vector3(off, 6.65, 0)
				var b2 := p + Vector3(off, 6.65, 0)
				var mid2 := (a2 + b2) * 0.5 - Vector3(0, 0.35, 0)
				Props.blade(root, a2, (mid2 - a2).normalized(), a2.distance_to(mid2), 0.02, m("black"))
				Props.blade(root, mid2, (b2 - mid2).normalized(), mid2.distance_to(b2), 0.02, m("black"))
	prop("scarecrow", SCARE_AT, -PI * 0.5)
	# a mailbox on a post, just outside the gate
	Props.box(root, Vector3(0.1, 1.1, 0.1), Vector3(4.6, 0.55, 36.4), m("wood_dark"))
	Props.box(root, Vector3(0.24, 0.24, 0.48), Vector3(4.6, 1.2, 36.4), m("metal"))
	# trees standing up over the hedges
	for t in [Vector3(-8.0, 0, 50.0), Vector3(6.0, 0, 61.0), Vector3(-13.0, 0, 64.0), Vector3(1.0, 0, 77.0),
			Vector3(-17.0, 0, 80.0), Vector3(-4.0, 0, 94.0), Vector3(-17.0, 0, 102.0), Vector3(9.0, 0, 46.0)]:
		Props.cyl(root, 0.22, 0.32, 6.0, t + Vector3(0, 3.0, 0), m("wood_dark"), 6)
		Props.sphere(root, 2.6, t + Vector3(0.4, 6.6, 0.2), m("hedge"))
		Props.sphere(root, 2.0, t + Vector3(-1.2, 5.6, -0.6), m("hedge"))


## A straight run of hedge (or wall) from a to b at any angle, solid.
func _seg(a: Vector3, b: Vector3, h: float, mat: String, th: float, visual := true) -> void:
	var d := b - a
	var n := Node3D.new()
	root.add_child(n)
	n.position = (a + b) * 0.5
	n.rotation.y = atan2(d.x, d.z)
	var len := d.length()
	if visual:
		Props.box(n, Vector3(th, h, len), Vector3(0, h * 0.5, 0), m(mat))
	Props.collider(n, Vector3(th, h, len), Vector3(0, h * 0.5, 0))
	if not visual:
		return
	var k := int(len / 2.2)
	for i in k:
		var p := Vector3(0, h - 0.2 + fmod(i * 0.61, 0.4), -len * 0.5 + (i + 0.5) * len / k)
		Props.sphere(n, 1.0 + fmod(i * 0.37, 0.5), p, m(mat))


# ------------------------------------------------------------ farmhouse: ground floor

func _house() -> void:
	# floor, with the cellar stairwell cut out
	# (and the two crawlspace trapdoors: dining corner, kitchen floor)
	slab(-6.0, -12.0, 6.0, 0.0, 0.0, "floor_wood", [[-1.1, -7.8, -0.1, -4.6], HATCH_DINING, HATCH_KITCHEN, HATCH_RUG])
	room("hall", -1.2, -12.0, 1.2, 0.0, 0.0)
	room("dining", -6.0, -6.0, -1.2, 0.0, 0.0)
	room("kitchen", -6.0, -12.0, -1.2, -6.0, 0.0)
	room("living", 1.2, -5.0, 6.0, 0.0, 0.0)
	room("study", 1.2, -9.0, 6.0, -5.0, 0.0)
	room("bath", 1.2, -12.0, 6.0, -9.0, 0.0)
	# hall runner, cut round the cellar stairwell
	_sheet_cut(-1.2, -12.0, 1.2, 0.0, 0.011, "floor_tile", [-1.1, -7.8, -0.1, -4.6])
	# kitchen lino, cut round the trapdoor
	var hk: Array = HATCH_KITCHEN
	for r in [[-6.0, -12.0, hk[0], -6.0], [hk[2], -12.0, -1.2, -6.0], [hk[0], -12.0, hk[2], hk[1]], [hk[0], hk[3], hk[2], -6.0]]:
		Props.box(root, Vector3(r[2] - r[0], 0.02, r[3] - r[1]), Vector3((r[0] + r[2]) * 0.5, 0.011, (r[1] + r[3]) * 0.5), m("floor_tile"))
	# outside walls (siding out, paper in), with the front door and windows
	var win := 0.9
	var pin := "wall_living"
	wall("x", 0.0, -6.0, 6.0, 0.0, H, pin, "siding", [[0.0, 1.1, 0.0, 2.1], [-3.6, 1.2, win, 2.0], [3.6, 1.2, win, 2.0]])
	# the old back wall: now inside, between the house and the rear wing.
	# The kitchen's back window looks into the mudroom.
	wall("x", -12.0, -6.0, -1.2, 0.0, H, "wall_kitchen", pin, [[-3.6, 1.0, win, 2.0], [-5.3, 0.9, 0.0, 2.1]])
	wall("x", -12.0, -1.2, 1.2, 0.0, H, "wall_hall", pin, [[0.0, 1.0, 0.0, 2.1]])
	wall("x", -12.0, 1.2, 6.0, 0.0, H, "wall_kitchen", pin, [[2.4, 0.9, 0.0, 2.1]])
	wall("z", -6.0, -12.0, 0.0, 0.0, H, "siding", pin, [[-3.0, 1.2, win, 2.0], [-7.3, 1.0, 0.0, 2.1], [-9.0, 1.0, win, 2.0]])
	# (the garage is built onto this wall now: no windows on it, a door at -4.2)
	wall("z", 6.0, -12.0, 0.0, 0.0, H, pin, "siding", [[-4.2, 1.0, 0.0, 2.1]])
	_paper_rooms(0.0, {"s": [[0.0, 1.1, 0.0, 2.1], [-3.6, 1.2, win, 2.0], [3.6, 1.2, win, 2.0]], "n": [[-3.6, 1.0, win, 2.0], [-5.3, 0.9, 0.0, 2.1], [0.0, 1.0, 0.0, 2.1]],
		"w": [[-3.0, 1.2, win, 2.0], [-7.3, 1.0, 0.0, 2.1], [-9.0, 1.0, win, 2.0]], "e": [[-4.2, 1.0, 0.0, 2.1]]},
		{"dining": "wall_living", "kitchen": "wall_kitchen", "hall": "wall_hall", "living": "wall_living", "study": "wall_bed", "bath": "wall_bath"})
	# hall walls: west side doors to dining and kitchen, east to living, study, bath
	wall("z", -1.2, -12.0, 0.0, 0.0, H, "wall_kitchen", "wall_hall", [[-3.2, 3.0, 0.0, 2.1], [-10.5, 1.0, 0.0, 2.1]])
	wall("z", 1.2, -12.0, 0.0, 0.0, H, "wall_hall", "wall_living", [[-2.3, 2.8, 0.0, 2.1], [-7.0, 1.0, 0.0, 2.1], [-10.5, 0.9, 0.0, 2.1]])
	# kitchen and dining are one room: two stubs of wall, a 2.8 m gap between
	wall("x", -6.0, -6.0, -5.0, 0.0, H, "wall_kitchen", "wall_living", [])
	wall("x", -6.0, -2.2, -1.2, 0.0, H, "wall_kitchen", "wall_living", [])
	# living room and study are one great room: stubs, a chimney breast between
	wall("x", -5.0, 1.2, 1.7, 0.0, H, "wall_hall", "wall_living", [])
	wall("x", -5.0, 5.5, 6.0, 0.0, H, "wall_hall", "wall_living", [])
	boxc(Vector3(1.0, H, 0.8), Vector3(3.9, H * 0.5, -5.0), "wall_living")
	boxc(Vector3(1.4, 0.12, 0.5), Vector3(3.9, 0.06, -4.55), "concrete")
	# study <-> bath: a second way out of the study
	wall("x", -9.0, 1.2, 6.0, 0.0, H, "wall_bath", "wall_hall", [[2.4, 0.9, 0.0, 2.1]])
	# the bath is trimmed to 2.4 m wide: the rest is a back lobby with a door to the pantry
	wall("z", 3.6, -12.0, -9.0, 0.0, H, "wall_bath", "wall_bath", [[-10.5, 0.9, 0.0, 2.1]])
	# stairs up: west half of the hall, rising north
	# stairs up: west half of the hall, rising north, boxed in on the hall
	# side. Underneath them, behind a low door at the back, the cellar
	# stairs go down the other way.
	stairs(-1.1, -0.1, -4.2, -8.6, 0.0, UP, "wood_dark", false)
	_open_stair_side()
	wall("x", -8.6, -1.2, -0.1, 0.0, UP, "wall_hall", "wall_hall", [[-0.65, 0.8, 0.0, 2.05]])
	door("cellar", Vector3(-0.65, 1.02, -8.62), Vector3(0.8, 2.05, 0.06))
	inter("cellar_door", Vector3(-0.65, 1.1, -8.75), "Cellar door")
	stairs(-1.1, -0.1, -7.8, -4.6, 0.0, CELLAR, "wood_dark")
	# corner boards on the outside corners of the main house
	for cx in [-6.0, 6.0]:
		for cz in [0.0, -12.0]:
			if cz == -12.0:
				continue   # the rear wing is built onto the back
			var sx := signf(cx)
			boxc(Vector3(0.14, H, 0.14), Vector3(cx + sx * 0.0, H * 0.5, cz + 0.0), "white", false)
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
	inter("fridge", Vector3(-1.8, 1.3, -11.0), "Fridge note")
	FurnitureFill.counter(root, Vector3(-3.4, 0, -11.6))   # drawers over cupboards that open (FurnitureFill)
	# downstairs bathroom: a medicine cabinet over the sink
	# (its medicine cabinet over the sink is a real cupboard: FarmHands)
	# dining room: seven chairs round the table, the 1989 likeness on the wall
	var dtable := prop("table", Vector3(-3.6, 0, -3.0))
	# the table prop brings its own two end chairs; the seven below already stand there
	for kid in dtable.get_children():
		if kid.find_child("chair", true, false) != null:
			kid.queue_free()
	var chairs := []
	# tucked in close and bunched along the table so there's 1 m+ to walk round it
	var cpos := [Vector3(-4.3, 0, -3.62), Vector3(-3.6, 0, -3.66), Vector3(-2.9, 0, -3.62),
		Vector3(-4.3, 0, -2.38), Vector3(-3.6, 0, -2.34), Vector3(-2.9, 0, -2.38), Vector3(-4.6, 0, -3.0)]
	for i in cpos.size():
		var p: Vector3 = cpos[i]
		var ch := _chair(p, atan2(-3.6 - p.x, -3.0 - p.z))
		chairs.append(ch)
	inter("chairs", Vector3(-3.6, 0.9, -3.0), "Count the chairs", 2.4)
	# (beside the hall doorway, not over it: Ethan saw the door swing through it)
	_frame(Vector3(-5.5, 1.6, -5.88), 0.0, 0.5, 0.4)
	inter("likeness_dining", Vector3(-5.5, 1.6, -5.8), "Likeness")
	inter("polaroid_1", Vector3(-3.2, 0.82, -3.0), "Polaroid")
	Props.box(root, Vector3(0.1, 0.005, 0.12), Vector3(-3.2, 0.785, -3.0), m("white"))
	info.likeness["dining_1989"] = {"eye": Vector3(-3.6, 1.55, -0.6), "look": Vector3(-3.6, 0.7, -4.5), "hide": [chairs[6]]}
	# hall: the clock, the bureau with its envelopes, the phone
	boxc(Vector3(0.5, 2.0, 0.35), Vector3(-0.9, 1.0, -1.2), "wood_dark")
	Props.cyl(root, 0.15, 0.15, 0.03, Vector3(-0.64, 1.62, -1.2), m("white")).rotation.z = PI * 0.5
	inter("clock", Vector3(-0.7, 1.5, -1.2), "The hall clock")
	boxc(Vector3(0.45, 0.9, 1.2), Vector3(0.9, 0.45, -5.2), "wood")
	for k in 3:
		_frame(Vector3(1.07, 1.35 + k * 0.32, -5.2 + (k - 1) * 0.35), -PI * 0.5, 0.22, 0.17)
	inter("bureau", Vector3(0.8, 1.0, -5.2), "Envelopes")
	prop("phone_table", Vector3(0.85, 0, -9.4), -PI * 0.5)
	inter("phone", Vector3(0.8, 0.9, -9.4), "The telephone")
	prop("coat_rack", Vector3(0.85, 0, -0.6))
	# living room
	prop("sofa", Vector3(3.6, 0, -0.9), PI)
	prop("armchair", Vector3(5.1, 0, -1.9), -PI * 0.5)
	prop("lamp", Vector3(5.4, 0, -0.5))
	prop("plant", Vector3(1.8, 0, -4.4))
	prop("coffee_table", Vector3(3.6, 0, -2.3))
	# a little side table under a cloth, by the window
	Props.cyl(root, 0.3, 0.34, 0.68, Vector3(2.0, 0.34, -0.6), m("tablecloth"), 14)
	Props.collider(root, Vector3(0.6, 0.7, 0.6), Vector3(2.0, 0.35, -0.6))
	# study: Walt's desk
	boxc(Vector3(1.6, 0.78, 0.8), Vector3(4.6, 0.39, -8.4), "wood_dark")
	FurnitureFill.row_at(root, Vector3(4.6, 0, -8.4), 0.0, 0.8, 0.66, [-0.35], "study")   # (the puzzle drawer is the one at +0.35)
	prop("dresser", Vector3(5.6, 0, -5.8), -PI * 0.5)
	# bath
	prop("toilet", Vector3(5.5, 0, -11.5), -PI * 0.5)
	prop("sink", Vector3(4.4, 0, -11.7))


func _chair(p: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	root.add_child(n)
	n.position = p
	n.rotation.y = yaw
	Cc0.kenney(n, "chair", Vector3(0.44, 0.95, 0.46), Vector3(0, 0.475, 0))
	Props.collider(n, Vector3(0.44, 0.9, 0.44), Vector3(0, 0.45, 0))
	return n


func _frame(pos: Vector3, yaw: float, w: float, h: float) -> void:
	var n := Node3D.new()
	root.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	Cc0.frame(n, w, h)


# ------------------------------------------------------------ cellar

func _cellar() -> void:
	var y := CELLAR
	slab(-6.0, -12.0, 6.0, 0.0, y, "concrete")
	# its ceiling is the underside of the ground floor; paint it
	_sheet_cut(-1.2, -12.0, 6.0, 0.0, -0.21, "ceiling", [-1.1, -7.8, -0.1, -4.6])
	wall("x", 0.0, -6.0, 6.0, y, H, "concrete", null, [])
	# the north wall: a door through to the foot of the back stair,
	# bolted on this side
	# (a gap in its west half, up under the floor: the crawlspace's way into
	# the root cellar, so that part is two walls, one stacked on the other)
	wall("x", -12.0, -1.2, 6.0, y, H, "concrete", "concrete", [[0.6, 0.9, 0.0, 2.1]])
	wall("x", -12.0, -6.0, -1.2, y, CRAWL_Y - CELLAR, "concrete", "concrete", [])
	wall("x", -12.0, -6.0, -1.2, CRAWL_Y, H - (CRAWL_Y - CELLAR), "concrete", "concrete", [[ROOT_GAP_X, 0.7, 0.0, 0.8]])
	door("foot", Vector3(0.6, y + 1.05, -11.86), Vector3(0.9, 2.1, 0.06), "wood")
	Props.box(root, Vector3(0.16, 0.05, 0.05), Vector3(0.95, y + 1.1, -11.8), m("steel"))  # the bolt
	inter("foot_door", Vector3(0.6, y + 1.1, -12.0), "Door", 1.9)
	# the west foundation wall: crawlspace behind it now (see _crawlspace),
	# with the vent out to the yard near the front
	wall("z", -6.0, -12.0, 0.0, y, CRAWL_Y - y, null, "concrete", [])
	wall("z", -6.0, -12.0, 0.0, CRAWL_Y, -CRAWL_Y, null, "concrete", [[VENT_Z, 0.75, 0.0, 0.7]])
	wall("z", 6.0, -12.0, 0.0, y, H, "concrete", null, [])
	room("cellar", -1.2, -12.0, 6.0, 0.0, y)
	# stair rail on the open side
	boxc(Vector3(0.06, 1.0, 3.2), Vector3(-0.05, y + 0.5 + 1.3, -6.2), "wood_dark", false)
	# generator, breaker panel, coal bin, the steel door behind it
	var gen := Props.decor("generator")   # modelled in tools/blender/build_farm_props.py, starter toward the stairs
	gen.position = Vector3(2.0, y, -10.6)
	root.add_child(gen)
	Props.collider(root, Vector3(1.4, 1.0, 0.9), Vector3(2.0, y + 0.5, -10.6))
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


# ------------------------------------------------------------ crawlspace

## Under the dining room and kitchen the house never got a cellar: a crawl
## space, 0.8 m from the dirt to the joists. Two trapdoors up into the rooms
## (dining corner, kitchen floor), a vent out to the yard at the front of the
## west wall, and a gap in the stem wall where you can drop down into the
## cellar. You crawl faster than it can: it has to fold its whole height into
## here. It makes up for that with reach.
func _crawlspace() -> void:
	var r: Array = CRAWL
	var y := CRAWL_Y
	var holes := [HATCH_DINING, HATCH_KITCHEN, HATCH_RUG]
	slab(r[0], r[1], r[2], r[3], y, "soil")
	# retaining wall to the cellar, and the stem wall above it with the gap
	wall("z", r[2], r[1], r[3], CELLAR, y - CELLAR, null, "concrete", [])
	wall("z", r[2], r[1], r[3], y, -y, "concrete", "concrete", [[HOLE_Z, 0.8, 0.0, -y]])
	# a few rough bricks fallen out of the stem wall, on the cellar floor
	for k in 3:
		Props.box(root, Vector3(0.22, 0.07, 0.11), Vector3(r[2] + 0.35 + k * 0.17, CELLAR + 0.035, HOLE_Z + 0.2 - k * 0.25), m("brick"), Vector3(0, k * 0.7, 0))
	inter("crawl_hole", Vector3(r[2] + 0.3, y - 0.2, HOLE_Z), "Gap", 1.6)
	# and back: from the crawlspace side, once the grille's out of it
	inter("crawl_hole_down", Vector3(r[2] - 0.35, y + 0.25, HOLE_Z), "Climb down", 1.4)
	# underside of the floorboards, joists across them
	slab(r[0], r[1], r[2], r[3], -0.2, "wood_dark", holes, "", 0.02)
	# joists run front to back, so looking along the crawlspace you see down
	# the bays between them to the far end
	var jx: float = r[0] + 0.35
	while jx < r[2] - 0.1:
		var clear := true
		for h in holes:
			if jx > h[0] - 0.06 and jx < h[2] + 0.06:
				clear = false
		if clear:
			Props.box(root, Vector3(0.05, 0.14, r[3] - r[1]), Vector3(jx, -0.29, (r[1] + r[3]) * 0.5), m("wood"))
		jx += 0.6
	# brick piers holding the floor up: cover to break its line of reach,
	# each kept 1 m or more off the creature's lanes (it's 1.6 m wide splayed;
	# farm_check sweeps them)
	for pz in [Vector2(-4.1, -3.0), Vector2(-1.7, -3.4), Vector2(-2.4, -6.6), Vector2(-1.6, -8.6), Vector2(-3.0, -11.4)]:
		boxc(Vector3(0.42, -0.2 - y, 0.42), Vector3(pz.x, (y - 0.2) * 0.5, pz.y), "brick")
	# lumber stacked in two corners: a gap behind each just big enough to lie in
	boxc(Vector3(1.3, 0.34, 0.3), Vector3(-5.2, y + 0.17, -10.9), "wood")
	boxc(Vector3(0.3, 0.34, 0.9), Vector3(-1.9, y + 0.17, -0.95), "wood")
	# junk: a rusted tin, a jar, a child's shoe
	Props.cyl(root, 0.06, 0.06, 0.12, Vector3(-3.0, y + 0.06, -8.4), m("metal"), 8)
	Props.cyl(root, 0.05, 0.05, 0.14, Vector3(-4.1, y + 0.03, -3.3), m("glass"), 8).rotation.z = PI * 0.5
	Props.box(root, Vector3(0.08, 0.06, 0.17), Vector3(-2.7, y + 0.03, -1.2), m("fabric_red"), Vector3(0, 0.6, 0))
	# someone's nest at the south end: sacking, tins, a torch-less hollow in the dirt
	Props.box(root, Vector3(0.8, 0.05, 0.55), Vector3(-4.3, y + 0.025, -0.5), m("fabric_red"), Vector3(0, 0.3, 0))
	Props.cyl(root, 0.05, 0.05, 0.11, Vector3(-3.7, y + 0.055, -0.45), m("metal"), 8)
	Props.cyl(root, 0.05, 0.05, 0.11, Vector3(-3.95, y + 0.055, -0.9), m("metal"), 8).rotation.z = 1.4
	Props.box(root, Vector3(0.14, 0.03, 0.1), Vector3(-4.7, y + 0.065, -0.4), m("wood"), Vector3(0, 0.5, 0))
	inter("crawl_root", Vector3(ROOT_GAP_X, y + 0.25, -11.6), "Gap", 1.5)
	inter("crawl_nest", Vector3(-4.3, y + 0.15, -0.5), "Nest", 1.3)
	# the light between the boards: warm while the house has power, a thin
	# grey when only the moon's in the windows. One shared material.
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(0.8, 0.58, 0.32)
	info.crack_mat = cm
	var rng := RandomNumberGenerator.new()
	rng.seed = 1958
	# boards run side to side; the gaps between them cross the bays
	var gz: float = r[1] + 0.1
	while gz < r[3] - 0.05:
		if rng.randf() < 0.5:
			var xa: float = r[0]
			while xa < r[2]:
				var L := rng.randf_range(0.3, 1.6)
				var xb := minf(xa + L, r[2])
				var mid := Vector3((xa + xb) * 0.5, -0.224, gz)
				var in_hole := false
				for h in holes:
					if gz > h[1] - 0.05 and gz < h[3] + 0.05 and xb > h[0] - 0.3 and xa < h[2] + 0.3:
						in_hole = true
				if not in_hole and rng.randf() < 0.65:
					info.cracks.append(Props.box(root, Vector3(xb - xa, 0.004, 0.02), mid, cm))
				xa = xb + rng.randf_range(0.2, 1.0)
		gz += 0.13
	# the trapdoors: a square of boards on hinges, light leaking round the edges
	for id in ["dining", "kitchen", "rug"]:
		var h: Array = HATCH_DINING if id == "dining" else (HATCH_KITCHEN if id == "kitchen" else HATCH_RUG)
		var w: float = h[2] - h[0]
		var d: float = h[3] - h[1]
		var hinge := Node3D.new()
		root.add_child(hinge)
		hinge.position = Vector3(h[0], 0.0, (h[1] + h[3]) * 0.5)  # hinged on the west edge
		Props.box(hinge, Vector3(w - 0.02, 0.05, d - 0.02), Vector3(w * 0.5, -0.025, 0), m("floor_wood"))
		Props.cyl(hinge, 0.04, 0.04, 0.012, Vector3(w - 0.1, 0.004, 0), m("metal"), 8)  # the ring
		var body := Props.collider(hinge, Vector3(w, 0.05, d), Vector3(w * 0.5, -0.025, 0))
		var rim := []
		for ez in [h[1], h[3]]:
			rim.append(Props.box(root, Vector3(w, 0.004, 0.016), Vector3(h[0] + w * 0.5, -0.224, ez), cm))
		for ex in [h[0], h[2]]:
			rim.append(Props.box(root, Vector3(0.016, 0.004, d), Vector3(ex, -0.224, (h[1] + h[3]) * 0.5), cm))
		info.cracks.append_array(rim)
		info.hatches[id] = {"node": hinge, "body": body, "hole": h, "rim": rim}
		var c := Vector3((h[0] + h[2]) * 0.5, 0.0, (h[1] + h[3]) * 0.5)
		inter(id + "_hatch", c + Vector3(0, 0.3, 0), "Trapdoor", 1.8)
		inter(id + "_hatch_up", c + Vector3(0, -0.5, 0), "Trapdoor", 1.1)
		# the lid itself, standing open on its hinge: pull it shut behind you
		inter(id + "_lid", Vector3(h[0] - 0.06, 0.35, c.z), "Close the trapdoor", 1.8)
	# the vent: a well dug down beside the foundation outside, grating over
	# it; the grille is screwed in from the inside
	var vz := VENT_Z
	slab(-7.0, vz - 0.5, -6.1, vz + 0.5, y, "soil")
	wall("z", -7.0, vz - 0.6, vz + 0.6, y, -y, null, "concrete", [])
	wall("x", vz - 0.5, -7.1, -6.1, y, -y, null, "concrete", [])
	wall("x", vz + 0.5, -7.1, -6.1, y, -y, "concrete", null, [])
	for k in 6:
		Props.box(root, Vector3(0.03, 0.03, 0.96), Vector3(-6.95 + k * 0.16, 0.0, vz), m("metal"))
	Props.collider(root, Vector3(0.95, 0.1, 1.0), Vector3(-6.55, -0.035, vz))
	var vent := Node3D.new()
	root.add_child(vent)
	vent.position = Vector3(-6.0, y + 0.35, vz)
	for k in 5:
		Props.box(vent, Vector3(0.03, 0.66, 0.025), Vector3(0, 0, -0.3 + k * 0.15), m("metal"))
	Props.box(vent, Vector3(0.03, 0.04, 0.74), Vector3(0, 0.31, 0), m("metal"))
	Props.box(vent, Vector3(0.03, 0.04, 0.74), Vector3(0, -0.31, 0), m("metal"))
	var vb := Props.collider(vent, Vector3(0.2, 0.7, 0.75), Vector3.ZERO)
	info.vent = {"node": vent, "body": vb}
	inter("crawl_vent", Vector3(-5.8, y + 0.35, vz), "Vent", 1.2)
	inter("vent_well", Vector3(-6.5, 0.2, vz), "Grating", 1.8)
	# rooms and entry points
	info.rooms.append({"id": "crawlspace", "rect": Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]), "y0": y, "y1": -0.2})
	info.crawl = {
		"rect": Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]), "y": y,
		"dining_in": Vector3(-5.2, y + 0.05, -4.2), "dining_out": Vector3(-4.3, 0.05, -4.2),
		"kitchen_in": Vector3(-4.6, y + 0.05, -7.6), "kitchen_out": Vector3(-3.8, 0.05, -8.6),
		"rug_in": Vector3(-3.65, y + 0.05, -1.25), "rug_out": Vector3(-2.85, 0.05, -1.25),
		"vent_in": Vector3(-5.5, y + 0.05, vz), "vent_out": Vector3(-7.5, 0.05, vz + 1.2),
		"hole_in": Vector3(r[2] - 0.7, y + 0.05, HOLE_Z),
	}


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
	# the old back wall: the landing window is a door to the back stair now
	wall("x", -12.0, -6.0, -1.2, y, H, "wall_bed", pin, [])
	wall("x", -12.0, -1.2, 1.2, y, H, "wall_hall", pin, [[0.0, 1.0, 0.0, 2.1]])
	wall("x", -12.0, 1.2, 6.0, y, H, "wall_attic", pin, [])
	wall("z", -6.0, -12.0, 0.0, y, H, "siding", pin, [[-3.0, 1.2, win, 2.0], [-9.0, 1.0, win, 2.0]])
	wall("z", 6.0, -12.0, 0.0, y, H, pin, "siding", [[-4.0, 1.2, win, 2.0]])
	_paper_rooms(y, {"s": [[-3.6, 1.2, win, 2.0], [3.6, 1.2, win, 2.0]], "n": [[0.0, 1.0, 0.0, 2.1]],
		"w": [[-3.0, 1.2, win, 2.0], [-9.0, 1.0, win, 2.0]], "e": [[-4.0, 1.2, win, 2.0]]},
		{"casey": "wall_casey", "orla": "wall_bed", "landing": "wall_hall", "sewing": "wall_living", "bath_up": "wall_bath"})
	wall("z", -1.2, -12.0, 0.0, y, H, "wall_casey", "wall_hall", [[-2.0, 1.0, 0.0, 2.1], [-10.2, 1.0, 0.0, 2.1]])
	wall("z", 1.2, -12.0, 0.0, y, H, "wall_hall", "wall_living", [[-3.0, 1.0, 0.0, 2.1], [-10.0, 0.9, 0.0, 2.1]])
	# Orla | Casey: the back of Orla's wardrobe is a door (see _links)
	wall("x", -6.0, -6.0, -1.2, y, H, "wall_bed", "wall_casey", [[-3.4, 0.9, 0.0, 2.0]])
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
	inter("inventory", Vector3(-1.9, y + 1.0, -6.6), "Ledger", 1.4)   # the far end: the lockbox sits at -7.35
	boxc(Vector3(0.45, 0.55, 0.4), Vector3(-3.3, y + 0.275, -11.7), "wood_dark")
	# sewing room: the likeness camera on its marked feet
	Props.cyl(root, 0.02, 0.02, 1.3, Vector3(3.6, y + 0.65, -3.0), m("wood_dark"))
	boxc(Vector3(0.3, 0.3, 0.4), Vector3(3.6, y + 1.4, -3.0), "wood_dark", false)
	inter("camera", Vector3(3.6, y + 1.3, -3.0), "Camera")
	prop("armchair", Vector3(5.2, y, -6.8), -PI * 0.5)
	boxc(Vector3(1.4, 0.75, 0.7), Vector3(4.6, y + 0.375, -0.6), "wood")  # sewing table
	prop("boxes", Vector3(1.8, y, -7.3))
	prop("toilet", Vector3(5.5, y, -11.5), -PI * 0.5)
	prop("sink", Vector3(3.0, y, -11.7))
	# Casey's room: a desk under the window, a lamp, a chair
	boxc(Vector3(1.2, 0.75, 0.6), Vector3(-3.0, y + 0.375, -0.45), "wood")
	FurnitureFill.row_at(root, Vector3(-3.0, y, -0.45), PI, 0.6, 0.63, [-0.28, 0.28], "bedroom", 0.45, 0.13)
	prop("lamp", Vector3(-5.5, y, -5.4))
	_chair(Vector3(-3.0, y, -1.1), PI)
	# Orla's room: a wardrobe and her chair by the window
	boxc(Vector3(1.2, 2.0, 0.6), Vector3(-5.6, y + 1.0, -7.0), "wood_dark")
	prop("armchair", Vector3(-5.4, y, -8.6), PI * 0.5)   # clear of the bed head (z -9.54)
	prop("plant", Vector3(-2.0, y, -8.3))   # beside the dresser, off to the left of the lockbox (was in front of it)
	# a chair on the landing that shouldn't be there
	# (in the corner by the window, clear of the walkway beside the stairwell)
	info["landing_chair"] = _chair(Vector3(-0.8, y, -11.3), 0.0)
	inter("landing_window", Vector3(-0.6, y + 1.5, REAR + 0.25), "Window")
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
	# the crawl space from the rear wing's eaves comes in through the gable
	Props.box(root, Vector3(0.7, 0.6, 0.04), Vector3(2.5, y + 0.4, -11.9), m("black"))
	inter("crawl_back", Vector3(2.5, y + 0.4, -11.7), "Crawl space", 1.6)
	info.attic_crawl = Vector3(2.5, y + 0.05, -10.8)
	light(Vector3(0, y + 1.6, -6.0), 0.9, 7.0)


# ------------------------------------------------------------ outbuildings

func _shed(x0: float, z0: float, x1: float, z1: float, h: float, mat_out: String, mat_in: String, door_side: String, door_at: float, door_w: float, flat_roof := true) -> void:
	var ops_s := [[door_at, door_w, 0.0, h - 0.3]] if door_side == "s" else []
	var ops_n := [[door_at, door_w, 0.0, h - 0.3]] if door_side == "n" else []
	var ops_w := [[door_at, door_w, 0.0, h - 0.3]] if door_side == "w" else []
	var ops_e := [[door_at, door_w, 0.0, h - 0.3]] if door_side == "e" else []
	wall("x", z1, x0, x1, 0.0, h, mat_in, mat_out, ops_s)
	wall("x", z0, x0, x1, 0.0, h, mat_out, mat_in, ops_n)
	wall("z", x0, z0, z1, 0.0, h, mat_out, mat_in, ops_w)
	wall("z", x1, z0, z1, 0.0, h, mat_in, mat_out, ops_e)
	if flat_roof:
		Props.box(root, Vector3(x1 - x0 + 0.6, 0.15, z1 - z0 + 0.6), Vector3((x0 + x1) * 0.5, h + 0.08, (z0 + z1) * 0.5), m("roof"))


func _barn() -> void:
	_shed(-6.0, -56, 6.0, -46, 5.2, "barn", "wood", "s", 0.0, 3.2, false)
	# the gambrel roof and gable ends (tools/blender/build_farm_props.py), door gable to the south
	var roof := Props.decor("barn_roof")
	roof.position = Vector3(0.0, 5.2, -51.0)
	root.add_child(roof)
	Props.box(root, Vector3(12.0, 0.02, 10.0), Vector3(0.0, 0.01, -51), m("straw_floor"))
	room("barn", -6.0, -56, 6.0, -46, 0.0)
	# the hayloft over the back half; the ladder's hauled up
	slab(-6.0, -56, 6.0, -52, 3.0, "wood")
	for k in 4:
		boxc(Vector3(1.1, 0.6, 0.5), Vector3(-4.0 + k * 1.3, 3.3, -54.5), "hay")
	Props.collider(root, Vector3(0.5, 0.6, 0.4), Vector3(3.5, 3.3, -53))  # the fuel can (Ch1Story draws it)
	# Walt's bench and the lamp left burning over it (you see it from the landing)
	boxc(Vector3(2.4, 0.9, 0.7), Vector3(-3.6, 0.45, -47), "wood_dark")
	FurnitureFill.row_at(root, Vector3(-3.6, 0, -47), PI, 0.7, 0.72, [-0.75, 0.0, 0.75], "tools", 0.65, 0.16)
	var lamp := light(Vector3(-3.6, 1.9, -47.3), 1.6, 8.0, Color(1.0, 0.82, 0.5), false)
	info.barn_lamp = lamp
	inter("barn_bench", Vector3(-3.6, 1.0, -47.3), "Walt's bench")
	boxc(Vector3(0.4, 0.4, 0.4), Vector3(2.0, 0.2, -51.6), "metal")  # winch
	# down on the barn floor: bales and feed sacks along the west stalls
	# (the kind of thing it can be)
	boxc(Vector3(1.1, 0.5, 0.5), Vector3(-5.2, 0.25, -50), "hay")
	boxc(Vector3(1.1, 0.5, 0.5), Vector3(-5.2, 0.25, -50.7), "hay")
	boxc(Vector3(1.1, 0.5, 0.5), Vector3(-5.2, 0.75, -50.35), "hay")
	for k in 3:
		var sk := Props.sphere(root, 0.27, Vector3(-5.3 + k * 0.62, 0.36, -48.5), m("burlap"), 0.72)
		sk.scale = Vector3(1.0, 1.0, 0.8)
		Props.collider(root, Vector3(0.5, 0.7, 0.45), Vector3(-5.3 + k * 0.62, 0.35, -48.5))
	inter("winch", Vector3(2.0, 0.8, -51.4), "A winch")
	# stalls along the east side
	for z in [-54, -51.5, -49]:
		boxc(Vector3(2.4, 1.3, 0.1), Vector3(4.8, 0.65, z), "wood")


func _garage() -> void:
	# pulled in beside the house, joined to it by a roofed breezeway
	# (built onto the house's east wall: one 12 m bay and workshop from x 6, with
	# a house door at x 6 z -4.2 and the car door on the south wall)
	wall("x", -1.0, 6.0, 18.0, 0.0, 3.2, "concrete", "siding", [[9.0, 3.4, 0.0, 2.5]])
	wall("x", -9.0, 6.0, 18.0, 0.0, 3.2, "siding", "concrete", [])
	wall("z", 18.0, -9.0, -1.0, 0.0, 3.2, "concrete", "siding", [])
	Props.box(root, Vector3(12.6, 0.15, 8.6), Vector3(12.0, 3.28, -5.0), m("roof"))
	# the roll-up car door in the south wall: heave it up from inside (Ch1Story)
	door("rollup", Vector3(9.0, 1.25, -1.0), Vector3(3.4, 2.5, 0.1), "siding")
	var ru: Node3D = info.doors["rollup"].node
	for k in 8:
		Props.box(ru, Vector3(3.3, 0.05, 0.03), Vector3(0, -1.0 + k * 0.3, -0.07), m("wood_dark"))
	Props.box(ru, Vector3(0.14, 0.08, 0.06), Vector3(0, -1.15, -0.07), m("steel"))
	inter("rollup_door", Vector3(9.0, 1.1, -1.9), "The garage door", 1.9)
	Props.box(root, Vector3(8.0, 0.02, 8.0), Vector3(14.0, 0.01, -5.0), m("concrete"))
	room("garage", 6.0, -9.0, 18.0, -1.0, 0.0)
	# Walt's truck, up on blocks
	var tr := Node3D.new()
	root.add_child(tr)
	tr.name = "Truck"
	tr.position = Vector3(14.0, 0.35, -5.0)
	tr.rotation.y = PI * 0.5
	tr.add_child(Props.decor("truck"))   # modelled in tools/blender/build_farm_props.py
	for bx in [-0.8, 0.8]:
		for bz in [-1.6, 1.6]:
			Props.box(tr, Vector3(0.4, 0.35, 0.4), Vector3(bx, -0.175, bz), m("concrete"))
	Props.collider(tr, Vector3(2.1, 2.1, 5.1), Vector3(0, 1.0, 0))
	inter("truck", Vector3(13.2, 1.3, -3.8), "Walt's truck")   # the cab door, on the aisle side (was inside the truck body: never prompted)
	# the pegboard with its painted outlines
	boxc(Vector3(0.05, 1.2, 2.4), Vector3(17.85, 1.5, -5.0), "card")
	inter("pegboard", Vector3(17.5, 1.5, -5.0), "Walt's pegboard")
	boxc(Vector3(0.8, 0.9, 2.0), Vector3(17.4, 0.45, -2.4), "wood_dark")
	# Walt's bench along the back wall, the claw hammer left on it
	boxc(Vector3(2.4, 0.9, 0.7), Vector3(12.4, 0.45, -8.5), "wood_dark")
	FurnitureFill.row_at(root, Vector3(12.4, 0, -8.5), 0.0, 0.7, 0.72, [-0.75, 0.0, 0.75], "tools", 0.65, 0.16)
	# a claw hammer: wooden handle, steel head, the two claws curving back
	Props.box(root, Vector3(0.28, 0.028, 0.036), Vector3(11.98, 0.916, -8.4), m("wood"))
	Props.box(root, Vector3(0.045, 0.045, 0.085), Vector3(12.14, 0.924, -8.388), m("steel"))
	Props.box(root, Vector3(0.028, 0.026, 0.06), Vector3(12.132, 0.92, -8.455), m("steel"), Vector3(0, -0.3, 0))
	inter("hammer", Vector3(12.0, 1.0, -8.2), "Walt's bench")
	# the locked house door into the garage (Ch1Story's padlock; the garage key opens it)
	door("garage_in", Vector3(6.0, 1.05, -4.2), Vector3(1.0, 2.1, 0.06))
	info.doors["garage_in"].node.rotation.y = PI * 0.5
	light(Vector3(9.0, 2.6, -5.0), 0.9, 6.0)
	light(Vector3(14.0, 2.6, -5.0), 0.8, 6.0)


## The hall side of the stairs, open: a solid skirt up to the rail (the cellar
## stairwell runs underneath), then turned posts and a sloping handrail.
func _open_stair_side() -> void:
	boxc(Vector3(0.1, 1.0, 4.4), Vector3(-0.1, 0.5, -6.4), "wood_dark")
	Props.collider(root, Vector3(0.1, UP, 4.4), Vector3(-0.1, UP * 0.5, -6.4))
	var z := -4.2
	var rise := UP / 4.4
	for k in 14:
		z = -4.2 - 0.34 * k
		var y := (-4.2 - z) * rise
		if y < 1.0:
			continue
		Props.box(root, Vector3(0.05, 0.9, 0.05), Vector3(-0.1, y + 0.45, z), m("wood_dark"))
	var rail := Props.box(root, Vector3(0.07, 0.07, 4.9), Vector3(-0.1, UP * 0.5 + 0.9, -6.4), m("wood_dark"))
	rail.rotation.x = -atan(rise)


func _greenhouse() -> void:
	# a lean-to built right onto the house's west wall (the kitchen door at z -7.3)
	var x0 := -17.0
	var z0 := -12.0
	var x1 := -6.0
	var z1 := -4.0
	room("greenhouse", x0, z0, x1, z1, 0.0)
	Props.box(root, Vector3(x1 - x0, 0.02, z1 - z0), Vector3((x0 + x1) * 0.5, 0.01, (z0 + z1) * 0.5), m("soil"))
	# low brick walls with a frame of glazing bars above; you can see in
	wall("x", z1, x0, x1, 0.0, 0.8, "concrete", "concrete", [])
	wall("x", z0, x0, x1, 0.0, 0.8, "concrete", "concrete", [])
	wall("z", x0, z0, z1, 0.0, 0.8, "concrete", "concrete", [])
	var frame := Props.decor("greenhouse_frame")   # tools/blender/build_farm_props.py
	frame.position = Vector3((x0 + x1) * 0.5, 0.0, (z0 + z1) * 0.5)
	root.add_child(frame)
	# invisible glass: you can't walk through the panes
	Props.collider(root, Vector3(x1 - x0, 2.4, 0.1), Vector3((x0 + x1) * 0.5, 2.0, z0))
	Props.collider(root, Vector3(x1 - x0, 2.4, 0.1), Vector3((x0 + x1) * 0.5, 2.0, z1))
	Props.collider(root, Vector3(0.1, 2.4, z1 - z0), Vector3(x0, 2.0, (z0 + z1) * 0.5))
	for s in [-1.0, 1.0]:
		var r := Props.box(root, Vector3((x1 - x0) * 0.5 + 0.1, 0.04, z1 - z0), Vector3((x0 + x1) * 0.5 + s * (x1 - x0) * 0.25, 3.6, (z0 + z1) * 0.5), m("white"))
		r.rotation.z = -s * 0.4
	# benches of dead seedlings and the big plants
	boxc(Vector3(6.0, 0.8, 0.8), Vector3(-12.0, 0.4, -11.0), "wood")
	FurnitureFill.row_at(root, Vector3(-12.0, 0, -11.0), 0.0, 0.8, 0.66, [-2.0, -0.7, 0.7, 2.0], "tools", 0.8, 0.16)
	inter("potting_bench", Vector3(-12.0, 1.0, -10.6), "The potting bench")
	for p in [Vector3(-15.5, 0, -6.0), Vector3(-13.0, 0, -6.0), Vector3(-10.5, 0, -6.0), Vector3(-15.5, 0, -8.5)]:
		prop("plant", p)
	info.likeness["greenhouse"] = {"eye": Vector3(-8.0, 1.55, -8.0), "look": Vector3(-13.0, 0.6, -7.0), "hide": []}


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
	Cc0.thing(root, "boots", Vector3(0.3, 0.34, 0.28), Vector3(-0.78, 0.17, -0.35), Vector3(0, PI, 0))
	d.call(Vector3(0.24, 0.22, 0.36), Vector3(0.9, 1.01, -4.0), "wood_dark")
	d.call(Vector3(0.012, 0.12, 0.2), Vector3(0.775, 1.03, -4.0), "shade")
	Props.cyl(root, 0.025, 0.025, 0.02, Vector3(0.77, 0.96, -3.9), m("brass")).rotation.z = PI * 0.5
	# living room: pictures over the plant and the armchair, newspapers,
	# a vase and an ashtray on the coffee table
	_frame(Vector3(3.9, 1.6, -4.575), 0.0, 0.42, 0.52)   # on the chimney breast (the wall that was here is open now)
	_frame(Vector3(5.88, 1.6, -1.6), -PI * 0.5, 0.36, 0.44)
	for k in 4:
		d.call(Vector3(0.42, 0.012, 0.3), Vector3(5.55, 0.006 + k * 0.012, -2.55), "paper", Vector3(0, k * 0.21, 0))
	Props.cyl(root, 0.05, 0.035, 0.2, Vector3(3.3, 0.55, -2.3), m("pot"), 8)
	Props.cyl(root, 0.06, 0.06, 0.02, Vector3(3.95, 0.46, -2.2), m("glass"), 8)
	# kitchen: a calendar, a shelf of jars and plates, a kettle and a bread bin
	d.call(Vector3(0.012, 0.42, 0.3), Vector3(-5.89, 1.5, -9.2), "paper")
	d.call(Vector3(0.014, 0.12, 0.3), Vector3(-5.885, 1.66, -9.2), "fabric_red")
	# (on the west wall: the back wall has the door to the mudroom now)
	d.call(Vector3(0.24, 0.03, 1.4), Vector3(-5.78, 1.65, -11.0), "wood")
	for k in 4:
		Props.cyl(root, 0.05, 0.05, 0.16, Vector3(-5.76, 1.745, -11.5 + k * 0.17), m("glass" if k % 2 == 0 else "pot"), 8)
	for k in 3:
		d.call(Vector3(0.015, 0.22, 0.22), Vector3(-5.84, 1.78, -10.65 + k * 0.08), "white", Vector3(0, 0, 0.15))
	Cc0.thing(root, "jug", Vector3(0.26, 0.22, 0.17), Vector3(-2.6, 1.01, -11.6), Vector3(0, 0.4, 0))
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


# ------------------------------------------------------------ rear wing

## Three storeys behind the old back wall (z -12 .. REAR): mudroom | back
## stair | pantry on the ground, root cellar | stair foot | coal room under
## them, back bedroom | stair | eaves storage over them. The back stair is two
## flights side by side: up on the east lane, down to the cellar on the west.
func _rear_wing() -> void:
	var z0 := REAR
	var z1 := -12.0
	var zc := (z0 + z1) * 0.5
	var win := 0.9
	# --- cellar
	var y := CELLAR
	slab(-6.0, z0, 6.0, z1, y, "concrete")
	Props.box(root, Vector3(4.9, 0.02, z1 - z0), Vector3(-3.55, -0.21, zc), m("ceiling"))
	Props.box(root, Vector3(6.05, 0.02, z1 - z0), Vector3(2.975, -0.21, zc), m("ceiling"))
	# out to the storm doors (west) and the tunnel to the barn (east)
	wall("x", z0, -6.0, 6.0, y, H, null, "concrete", [[-4.5, 1.0, 0.0, 2.0], [2.4, 1.2, 0.0, 2.0]])
	wall("z", -6.0, z0, z1, y, H, null, "concrete", [])
	wall("z", 6.0, z0, z1, y, H, "concrete", null, [])
	wall("z", -1.2, z0, z1, y, H, "concrete", "concrete", [[-16.75, 0.8, 0.0, 2.0]])
	wall("z", 1.2, z0, z1, y, H, "concrete", "concrete", [[-14.5, 0.9, 0.0, 2.0]])
	room("root_cellar", -6.0, z0, -1.2, z1, y)
	inter("root_gap", Vector3(ROOT_GAP_X, y + 1.9, z1 - 0.3), "Gap", 1.7)
	room("stair_foot", -1.2, z0, 1.2, z1, y)
	room("coal_room", 1.2, z0, 6.0, z1, y)
	# root cellar: shelves of jars, potato bins
	boxc(Vector3(2.8, 1.8, 0.4), Vector3(-3.8, y + 0.9, -12.35), "wood")
	for k in 11:
		Props.cyl(root, 0.05, 0.05, 0.16, Vector3(-5.0 + k * 0.25, y + 0.98 + (k % 3) * 0.55, -12.35), m("glass"), 6)
	boxc(Vector3(0.9, 0.7, 0.9), Vector3(-5.4, y + 0.35, -15.0), "wood")
	boxc(Vector3(0.9, 0.7, 0.9), Vector3(-5.4, y + 0.35, -14.0), "wood")
	light(Vector3(-3.6, y + 2.3, -14.6), 0.8, 6.0)
	# coal room: the heap under the laundry chute, the old bin
	Props.box(root, Vector3(0.7, 0.5, 0.7), Vector3(4.4, -0.45, -12.5), m("steel"))  # chute mouth
	var heap := Props.sphere(root, 0.9, Vector3(4.4, y, -12.9), m("black"), 0.5)
	heap.scale = Vector3(1.0, 1.0, 0.8)
	boxc(Vector3(1.6, 1.0, 1.2), Vector3(5.1, y + 0.5, -16.4), "black")
	inter("coal_bin", Vector3(5.1, y + 1.1, -15.7), "The coal bin")
	info.chute_land = Vector3(3.8, y + 0.05, -13.8)
	light(Vector3(3.6, y + 2.3, -14.6), 0.7, 6.0)
	# --- ground floor
	y = 0.0
	slab(-6.0, z0, 6.0, z1, y, "floor_wood", [-1.1, STEP_Z1, -0.05, STEP_Z0])
	Props.box(root, Vector3(4.8, 0.02, z1 - z0 - 0.1), Vector3(-3.6, 0.011, zc), m("floor_tile"))
	room("mudroom", -6.0, z0, -1.2, z1, y)
	room("back_stair", -1.2, z0, 1.2, z1, y)
	room("pantry", 1.2, z0, 6.0, z1, y)
	# outside: the back door and a window in the mudroom, a slit in the pantry
	wall("x", z0, -6.0, -1.2, y, H, "siding", "wall_kitchen", [[-2.6, 1.0, 0.0, 2.1], [-4.6, 1.0, win, 2.0]])
	wall("x", z0, -1.2, 1.2, y, H, "siding", "wall_hall", [])
	wall("x", z0, 1.2, 6.0, y, H, "siding", "wall_kitchen", [[3.6, 0.8, 1.2, 1.9]])
	wall("z", -6.0, z0, z1, y, H, "siding", "wall_kitchen", [[-14.6, 1.0, win, 2.0]])
	wall("z", 6.0, z0, z1, y, H, "wall_kitchen", "siding", [])
	# inside: both side rooms open off the strip at the foot of the stair
	wall("z", -1.2, z0, z1, y, H, "wall_kitchen", "wall_hall", [[-12.4, 0.75, 0.0, 2.1]])
	wall("z", 1.2, z0, z1, y, H, "wall_hall", "wall_kitchen", [[-12.4, 0.75, 0.0, 2.1]])
	# the back stair: up on the east lane, down to the cellar on the west,
	# a wall between them
	stairs(0.05, 1.1, STEP_Z0, STEP_Z1, 0.0, UP, "wood_dark")
	stairs(-1.1, -0.05, STEP_Z0, STEP_Z1, 0.0, CELLAR, "wood_dark")
	wall("z", 0.0, STEP_Z1, STEP_Z0, 0.0, UP, "wall_hall", "wall_hall", [])
	# the back door, nailed shut from inside: boards across it
	door("back", Vector3(-2.6, 1.05, z0 + 0.02), Vector3(1.0, 2.1, 0.06))
	var boards := Node3D.new()
	root.add_child(boards)
	for k in 3:
		Props.box(boards, Vector3(1.3, 0.14, 0.04), Vector3(-2.6, 0.5 + k * 0.6, z0 + 0.1), m("wood"), Vector3(0, 0, 0.12 * (k - 1)))
	info.back_boards = boards
	inter("back_door", Vector3(-2.6, 1.1, z0), "The back door", 1.9)
	info.back_out = Vector3(-2.6, 0.05, z0 - 1.2)
	# mudroom: boot bench, coats on hooks, the chest freezer, a coat stand
	boxc(Vector3(0.4, 0.45, 1.6), Vector3(-5.75, 0.225, -13.4), "wood")
	Props.box(root, Vector3(0.05, 0.05, 1.5), Vector3(-5.88, 1.75, -13.35), m("wood_dark"))   # stops short of the window
	for k in 3:
		Props.box(root, Vector3(0.14, 0.85, 0.4), Vector3(-5.78, 1.3, -12.8 - k * 0.55), m("coat"))
	var frz := Node3D.new()   # the chest freezer: a lid you lift (FurnitureFill)
	root.add_child(frz)
	frz.position = Vector3(-4.0, 0, -12.45)
	frz.rotation.y = PI
	FurnitureFill.chest(frz, 1.0, 0.8, 0.65, "white", "white", FurnitureFill.FRIDGE_THROW, ["white", "card", "fabric_blue"], 0.05)
	inter("freezer", Vector3(-4.0, 1.0, -12.9), "The chest freezer")
	prop("coat_rack", Vector3(-1.7, 0, -16.7))
	# pantry: shelves floor to ceiling, a tall broom cupboard you could stand in
	boxc(Vector3(0.4, 2.2, 3.6), Vector3(5.75, 1.1, -14.9), "wood")
	boxc(Vector3(1.6, 2.2, 0.4), Vector3(4.3, 1.1, z0 + 0.3), "wood")
	for k in 10:
		Props.box(root, Vector3(0.25, 0.22, 0.25), Vector3(5.7, 0.55 + (k % 4) * 0.5, -13.4 - k * 0.32), m("card"))
	FurnitureFill.tall_cupboard(root, Vector3(5.55, 0, -12.45), PI, 0.7, 2.1, 0.55)   # the broom cupboard: a door, shelves
	inter("pantry_shelves", Vector3(5.4, 1.2, -14.9), "Pantry shelves")
	for r in [Vector3(-3.6, 2.4, -14.6), Vector3(0.0, 2.4, -12.4), Vector3(3.6, 2.4, -14.6)]:
		light(r, 1.1, 6.0)
	# --- upstairs
	y = UP
	slab(-6.0, z0, 6.0, z1, y, "floor_wood", [0.05, STEP_Z1, 1.1, STEP_Z0], "ceiling")
	room("back_bedroom", -6.0, z0, -1.2, z1, y)
	room("back_stair_up", -1.2, z0, 1.2, z1, y)
	room("eaves", 1.2, z0, 6.0, z1, y)
	wall("x", z0, -6.0, -1.2, y, H, "siding", "wall_bed", [[-3.6, 1.2, win, 2.0]])
	# the window at the top of the back stair looks straight at the barn
	wall("x", z0, -1.2, 1.2, y, H, "siding", "wall_hall", [[-0.6, 0.9, 0.9, 2.0]])
	wall("x", z0, 1.2, 6.0, y, H, "siding", "wall_attic", [])
	wall("z", -6.0, z0, z1, y, H, "siding", "wall_bed", [[-14.6, 1.0, win, 2.0]])
	wall("z", 6.0, z0, z1, y, H, "wall_attic", "siding", [])
	wall("z", -1.2, z0, z1, y, H, "wall_bed", "wall_hall", [[-12.4, 0.75, 0.0, 2.1]])
	wall("z", 1.2, z0, z1, y, H, "wall_hall", "wall_attic", [[-12.4, 0.75, 0.0, 2.1]])
	# banister round the stairwell
	boxc(Vector3(0.06, 0.9, STEP_Z0 - STEP_Z1), Vector3(0.0, y + 0.45, (STEP_Z0 + STEP_Z1) * 0.5), "wood_dark")
	boxc(Vector3(1.05, 0.9, 0.06), Vector3(0.575, y + 0.45, STEP_Z0), "wood_dark")
	# its own flat roof, under the main gable
	slab(-6.0, z0, 6.0, z1, y + H + 0.2, "roof", [], "ceiling")
	Props.box(root, Vector3(12.6, 0.12, z1 - z0 + 0.3), Vector3(0, y + H + 0.26, zc - 0.15), m("roof"))
	# back bedroom: a stripped bed, a wardrobe, a lamp, a chair
	prop("bed", Vector3(-4.6, y, -16.0))
	# (the wardrobe is a walk-in Hideaway, built by FarmHands: you can shut yourself in)
	prop("lamp", Vector3(-5.5, y, -12.6))
	_chair(Vector3(-2.4, y, -13.6), -PI * 0.5)
	# eaves storage: boxes, an armchair under a sheet, the crawl panel in the
	# ceiling where the wing's roof meets the house's
	prop("boxes", Vector3(5.3, y, -16.5))
	prop("boxes", Vector3(5.3, y, -15.4), 0.4)
	prop("armchair", Vector3(2.2, y, -16.4))
	Props.box(root, Vector3(0.8, 0.04, 0.8), Vector3(4.0, y + H - 0.02, -13.2), m("wood_dark"))
	for k in 5:
		Props.box(root, Vector3(0.5, 0.04, 0.06), Vector3(4.0, y + 0.3 + k * 0.45, -12.2), m("wood"))
	Props.box(root, Vector3(0.05, 2.5, 0.06), Vector3(3.73, y + 1.25, -12.2), m("wood"))
	Props.box(root, Vector3(0.05, 2.5, 0.06), Vector3(4.27, y + 1.25, -12.2), m("wood"))
	inter("crawl_panel", Vector3(4.0, y + 2.1, -12.8), "Ceiling panel", 2.0)
	info.eaves_in = Vector3(4.0, y + 0.05, -13.4)
	for r in [Vector3(-3.6, y + 2.4, -14.6), Vector3(-0.6, y + 2.4, -14.6), Vector3(3.6, y + 2.4, -14.6)]:
		light(r, 1.0, 6.0)


# ------------------------------------------------------------ links

## The doors and drops that turn dead ends into loops.
func _links() -> void:
	var y := UP
	# Orla's wardrobe with a false back, and Casey's closet on the other side
	for zc in [-6.4, -5.6]:
		boxc(Vector3(0.06, 2.1, 0.6), Vector3(-3.88, y + 1.05, zc), "wood_dark")
		boxc(Vector3(0.06, 2.1, 0.6), Vector3(-2.92, y + 1.05, zc), "wood_dark")
		Props.box(root, Vector3(1.0, 0.06, 0.62), Vector3(-3.4, y + 2.1, zc), m("wood_dark"))
		Props.box(root, Vector3(0.9, 0.03, 0.03), Vector3(-3.4, y + 1.85, zc), m("metal"))
	for k in 3:
		Props.box(root, Vector3(0.22, 0.9, 0.28), Vector3(-3.7 + k * 0.3, y + 1.35, -6.42), m("coat"))
	door("wardrobe", Vector3(-3.4, y + 1.0, -6.0), Vector3(0.88, 2.0, 0.05))
	inter("wardrobe_door", Vector3(-3.4, y + 1.2, -6.0), "Wardrobe back", 1.5)
	# the laundry chute: a hatch in the upstairs bathroom's back wall
	Props.box(root, Vector3(0.5, 0.45, 0.04), Vector3(4.3, y + 1.1, -11.88), m("steel"))
	inter("laundry_chute", Vector3(4.3, y + 1.1, -11.8), "The laundry chute")


## The bulkhead: concrete steps up from the root cellar to a pair of storm
## doors in the yard, chained on the outside.
func _bulkhead() -> void:
	stairs(-5.0, -4.0, REAR - 0.1, -20.4, CELLAR, 0.0, "concrete")
	wall("z", -5.1, -20.5, REAR, CELLAR, -CELLAR + 0.35, "concrete", "concrete", [])
	wall("z", -3.9, -20.5, REAR, CELLAR, -CELLAR + 0.35, "concrete", "concrete", [])
	var zc := (REAR - 20.5) * 0.5
	var leaves := []
	for s in [-1.0, 1.0]:
		var leaf := Node3D.new()
		root.add_child(leaf)
		leaf.position = Vector3(-4.5 + s * 0.6, 0.38, zc)
		Props.box(leaf, Vector3(0.6, 0.05, 3.3), Vector3(-s * 0.3, 0, 0), m("barn"))
		Props.box(leaf, Vector3(0.06, 0.06, 3.3), Vector3(-s * 0.04, 0.04, 0), m("steel"))
		leaves.append(leaf)
	var chain := Props.box(root, Vector3(0.3, 0.06, 0.08), Vector3(-4.5, 0.44, -19.4), m("steel"))
	var body := Props.collider(root, Vector3(1.2, 0.42, 3.3), Vector3(-4.5, 0.21, zc))
	info.storm = {"leaves": leaves, "chain": chain, "body": body}
	inter("storm_doors", Vector3(-4.5, 0.3, -19.0), "The storm doors", 2.2)


## The one tunnel in chapter 1: from the coal room under the yard to a
## trapdoor in the barn floor.
func _tunnel() -> void:
	var y := CELLAR
	var zs := REAR
	var ze := -47.6
	slab(1.8, ze, 3.0, zs, y, "concrete")
	boxc(Vector3(1.4, 0.2, zs - ze), Vector3(2.4, y + 2.1, (zs + ze) * 0.5), "concrete")
	wall("z", 1.8, ze, zs, y, 2.0, null, "concrete", [])
	wall("z", 3.0, ze, zs, y, 2.0, "concrete", null, [])
	wall("x", ze, 1.7, 3.1, y, 2.0, null, "concrete", [])
	room("tunnel", 1.8, ze, 3.0, zs, y)
	for k in 6:
		Props.box(root, Vector3(0.5, 0.04, 0.05), Vector3(2.4, y + 0.3 + k * 0.4, ze + 0.12), m("metal"))
	inter("tunnel_ladder", Vector3(2.4, y + 1.6, ze + 0.3), "A ladder up", 1.9)
	info.tunnel_bottom = Vector3(2.4, y + 0.05, ze + 1.0)
	# the barn end: a trapdoor half under the straw
	Props.box(root, Vector3(0.9, 0.03, 0.9), Vector3(2.4, 0.025, ze + 0.6), m("wood_dark"))
	inter("barn_trap", Vector3(2.4, 0.3, ze + 0.6), "Trapdoor", 1.8)
	info.tunnel_top = Vector3(2.4, 0.05, ze - 0.5)


## Cover in the yard: places to duck behind on the dash between buildings.
func _yard_cover() -> void:
	# (the chicken coop and the woodshed are gone: nothing to do in them)
	# the tractor, left where it stopped
	_put("tractor", Vector3(14.0, 0, -15.0), 0.4)   # modelled in tools/blender/build_farm_props.py
	# the clothesline, west of the house, two sheets left out
	for px in [-14.0, -8.0]:
		boxc(Vector3(0.1, 2.0, 0.1), Vector3(px, 1.0, 3.0), "wood")
	Props.box(root, Vector3(6.0, 0.02, 0.02), Vector3(-11.0, 1.95, 3.0), m("white"))
	Props.box(root, Vector3(1.4, 1.3, 0.02), Vector3(-12.4, 1.3, 3.0), m("sheet"))
	Props.box(root, Vector3(1.2, 1.2, 0.02), Vector3(-9.6, 1.35, 3.0), m("sheet"))


# ------------------------------------------------------------ outside: things it can be

## Out in the yard it needs things its own size to stand in for: a real one
## of each with an empty place beside it (see the spots in _creature_data).
## Scarecrows in the corner of the field beside the barn and by the coop, hay bales
## and feed sacks either side of the barn door, tarps over a woodpile and
## the tractor's engine. And tall winter grass along the hedges, behind the
## barn and round the coop, that parts round anything moving through it.
func _outdoor() -> void:
	_put("scarecrow", Vector3(-9.0, 0, -33.8), 0.2)
	_put("scarecrow", Vector3(-17.5, 0, -21.0), 0.3)
	for b in [[Vector3(3.0, 0, -45.65), 0.0], [Vector3(3.0, 0.5, -45.65), 0.06], [Vector3(4.2, 0, -45.65), -0.04]]:
		_put("hay_bale", b[0], b[1])
	for s in [[Vector3(-2.4, 0, -45.6), 0.3], [Vector3(-3.0, 0, -45.6), -0.2]]:
		_put("feed_sack", s[0], s[1])
	_put("tarp", Vector3(14.6, 0, -24.6), 0.0)
	_put("tarp", Vector3(16.4, 0, -13.2), 0.5)
	for r in [[-20.6, -57.0, -17.5, 10.0], [18.6, -57.0, 20.6, 10.0], [-8.0, -58.8, 8.0, -56.4],
			[-17.5, -30.5, -8.5, -27.5], [-10.5, -27.5, -8.5, -22.0], [13.5, -34.8, 18.6, -27.5], [-16.0, 6.0, -12.0, 12.0]]:
		Grass.patch(root, r[0], r[1], r[2], r[3], 0.0, 2.6, int(absf(r[0] * 7.0 + r[1])) + 1)
		info.grass.append(Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]))



## The way to the barn: 20 m of corn, taller than you, with a crooked path
## cut through it (the path is also the creature's route; stray off it and
## you wade, slowly, and can't see a thing). `info.corn` = its rectangles,
## `info.corn_path` = the path's points from the yard to the barn door.
const CORN_PATH := [Vector2(-1.0, -21.0), Vector2(-1.0, -27.0), Vector2(6.5, -31.0), Vector2(6.5, -37.0),
	Vector2(-6.5, -39.5), Vector2(-6.5, -42.5), Vector2(0.0, -44.6)]


func _corn_free(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for k in range(CORN_PATH.size() - 1):
		var c: Vector2 = Geometry2D.get_closest_point_to_segment(p, CORN_PATH[k], CORN_PATH[k + 1])
		if c.distance_to(p) < 1.15:
			return true
	return false


func _cornfield() -> void:
	var x0 := -15.0
	var x1 := 15.0
	var z0 := -44.4
	var z1 := -22.8
	info["corn"] = []
	info["corn_path"] = CORN_PATH
	var row := z0
	var seed := 400
	while row < z1:
		var z_hi := minf(row + 1.6, z1)
		var zc := (row + z_hi) * 0.5
		var start := x0
		var x := x0
		while x <= x1 + 0.01:
			var blocked := x > x1 or _corn_free(x, zc) or _corn_free(x, row) or _corn_free(x, z_hi)
			if blocked or x >= x1:
				if x - start > 0.7:
					seed += 1
					Grass.patch(root, start, row, x, z_hi, 0.0, 6.5, seed, 2.5)
					info.corn.append(Rect2(start, row, x - start, z_hi - row))
					info.grass.append(Rect2(start, row, x - start, z_hi - row))
				start = x + 0.5
			x += 0.5
		row = z_hi
	# stray cobs, a rag on a stake where the path turns, and a dead lantern
	Props.box(root, Vector3(0.05, 1.8, 0.05), Vector3(7.7, 0.9, -34.0), m("wood"))
	Props.box(root, Vector3(0.4, 0.5, 0.03), Vector3(7.7, 1.5, -33.97), m("fabric_red"), Vector3(0, 0, 0.2))

## One of the modelled things outside (scarecrow, hay bale, feed sack, tarp
## over a woodpile), each built around the creature folded into it
## (tools/blender/build_props.py), so its copy is the same size and shape.
func _put(type: String, pos: Vector3, yaw: float) -> void:
	var n := Props.build(type)
	root.add_child(n)
	n.position = pos
	n.rotation.y = yaw


# ------------------------------------------------------------ for the creature

func _p(id: String, x: float, y: float, z: float) -> void:
	info.nav.points[id] = Vector3(x, y, z)


func _l(a: String, b: String, gate := "") -> void:
	info.nav.links.append([a, b, gate])


func _spot(room_id: String, pos: Vector3, kinds: Array, view: Vector3) -> void:
	info.spots.append({"room": room_id, "pos": pos, "kinds": kinds, "view": view})


## The creature's own ways round the farm, too tight or too high for you:
## up and down the laundry chute inside the wall, in through the coal chute,
## along under the floor (only by the trapdoors and vent you've opened), and
## round the outside of the hedgerows through gaps at the bottom. It goes
## out of sight in one end and comes out of the other only when nobody's
## looking; everything it does in there you can hear, from where it really
## is (FarmHunt runs, Mimic._run_leg). `pts` = the way inside, mouth to
## mouth; `gate` = a chapter flag that must be set; `oneway` = a to b only;
## `snd` = what you hear (nails: in the walls, drag: under the floor,
## brush: the hedge).
func _creature_ways() -> void:
	var U := UP
	var C := CELLAR
	var Y := CRAWL_Y
	# gaps at the foot of the hedge, a stride in from it
	_p("hedge_w", -20.5, 0, 4.0); _p("hedge_nw", -20.5, 0, -24.0); _p("hedge_ne", 20.5, 0, -21.0); _p("hedge_e", 20.5, 0, -10.0)
	_l("hedge_w", "line"); _l("hedge_nw", "coop"); _l("hedge_ne", "woodshed"); _l("hedge_e", "yard_ne")
	var hx0: float = HEDGE[0] - 1.5
	var hx1: float = HEDGE[2] + 1.5
	var hz0: float = HEDGE[1] - 1.5
	info.nav.runs = [
		{"id": "laundry chute", "a": "coal", "b": "bath_up", "speed": 1.3, "snd": "nails",
			"pts": [Vector3(4.4, C + 0.3, -12.5), Vector3(4.35, 0.6, -12.0), Vector3(4.3, U + 0.4, -11.8)]},
		{"id": "coal chute", "a": "chute_out", "b": "cellar_chute", "speed": 1.4, "snd": "nails", "oneway": true,
			"pts": [Vector3(6.6, -0.2, -2.0), Vector3(5.6, C + 0.6, -2.0)]},
		{"id": "under the floor (vent)", "a": "cellar_w", "b": "vent_out", "speed": 1.0, "snd": "drag", "gate": "open_vent", "crawl": true,
			"pts": [Vector3(-1.8, Y, HOLE_Z), Vector3(-4.2, Y, -10.0), Vector3(-4.6, Y, -7.6), Vector3(-3.0, Y, -4.8), Vector3(-3.0, Y, -1.4), Vector3(-5.4, Y, VENT_Z)]},
		{"id": "under the floor (dining)", "a": "cellar_w", "b": "dining_w", "speed": 1.0, "snd": "drag", "gate": "open_hatch_dining", "crawl": true,
			"pts": [Vector3(-1.8, Y, HOLE_Z), Vector3(-4.2, Y, -10.0), Vector3(-4.6, Y, -7.6), Vector3(-5.0, Y, -4.2)]},
		{"id": "under the floor (kitchen)", "a": "cellar_w", "b": "kitchen_w", "speed": 1.0, "snd": "drag", "gate": "open_hatch_kitchen", "crawl": true,
			"pts": [Vector3(-1.8, Y, HOLE_Z), Vector3(-4.2, Y, -10.0), Vector3(-4.6, Y, -7.6)]},
		{"id": "round the hedge (west)", "a": "hedge_w", "b": "hedge_nw", "speed": 3.4, "snd": "brush",
			"pts": [Vector3(hx0, 0, 4.0), Vector3(hx0, 0, -24.0)]},
		{"id": "round the hedge (north)", "a": "hedge_nw", "b": "hedge_ne", "speed": 3.4, "snd": "brush",
			"pts": [Vector3(hx0, 0, -24.0), Vector3(hx0, 0, hz0), Vector3(hx1, 0, hz0), Vector3(hx1, 0, -21.0)]},
		{"id": "round the hedge (east)", "a": "hedge_ne", "b": "hedge_e", "speed": 3.4, "snd": "brush",
			"pts": [Vector3(hx1, 0, -21.0), Vector3(hx1, 0, -12.0)]},
	]


## Waypoints the creature walks between (each pair in a straight line on one
## floor, or a stair/ladder/drop between floors), where it can sit as a prop
## or flatten itself in the new rooms, and where the player can hide. A link
## with a gate only works once that shortcut is open (chapter flags
## "open_<gate>"); `oneway` links only go from the first to the second.
func _creature_data() -> void:
	var U := UP
	var C := CELLAR
	var A := ATTIC
	# --- yard
	_p("gate", 0, 0, 32.0); _p("porch", 0, 0, 2.2); _p("yard_e", 7.5, 0, 1.0); _p("breeze", 8.0, 0, -5.0); _p("living_e", 6.0, 0, -4.2); _p("kit_west", -5.3, 0, -7.3); _p("g_s", 14.0, 0, 1.2); _p("g_se", 19.4, 0, 0.8); _p("g_ne", 19.4, 0, -11.0); _p("g_n", 12.0, 0, -11.0); _p("gh_w1", -18.4, 0, -2.0); _p("gh_w2", -18.4, 0, -13.0)
	_p("garage", 12.5, 0, -3.0); _p("chute_out", 7.4, 0, -10.5); _p("yard_ne", 9.0, 0, -14.0)
	_p("woodshed", 11.0, 0, -23.0); _p("yard_n", -1.0, 0, -19.5); _p("barn_door", 0, 0, -45.0); _p("corn_0", -1.0, 0, -24.0); _p("corn_1", -1.0, 0, -27.0); _p("corn_2", 6.5, 0, -31.0); _p("corn_3", 6.5, 0, -37.0); _p("corn_4", -6.5, 0, -39.5); _p("corn_5", -6.5, 0, -42.5)
	_p("barn", 0, 0, -49.5); _p("barn_trap", 2.4, 0, -47.6); _p("storm_top", -4.5, 0, -21.3)
	_p("back_out", -2.6, 0, -18.4); _p("yard_nw", -9.0, 0, -18.0); _p("coop", -13.0, 0, -23.0)
	_p("yard_w2", -6.6, 0, -14.0); _p("gh_gap", -6.5, 0, -7.3); _p("greenhouse", -10.0, 0, -8.0)
	_p("gh_gap_s", -6.5, 0, -3.0); _p("yard_w", -9.0, 0, -1.0); _p("line", -11.0, 0, 5.0)
	_p("yard_ne2", 7.0, 0, -19.5); _p("yard_sw", -6.5, 0, 3.5)
	for k in [["gate", "porch"], ["porch", "yard_e"], ["chute_out", "yard_ne"], ["living", "living_e"], ["yard_e", "g_s"], ["g_s", "g_se"], ["g_se", "g_ne"], ["g_ne", "g_n"], ["g_n", "yard_ne"],
			["gh_gap_s", "yard_w"], ["yard_w", "gh_w1"], ["gh_w1", "gh_w2"], ["gh_w2", "yard_w2"],
			["yard_ne", "woodshed"], ["yard_ne", "yard_ne2"], ["yard_ne2", "yard_n"], ["yard_n", "corn_0"], ["corn_0", "corn_1"], ["corn_1", "corn_2"], ["corn_2", "corn_3"], ["corn_3", "corn_4"], ["corn_4", "corn_5"], ["corn_5", "barn_door"],
			["barn", "barn_trap"], ["yard_n", "back_out"], ["yard_n", "storm_top"], ["storm_top", "yard_nw"], ["yard_nw", "coop"],
			["yard_nw", "yard_w2"], ["kitchen", "kit_west"], ["kit_west", "gh_gap"], ["gh_gap", "greenhouse"],
			["yard_w", "yard_sw"], ["yard_sw", "porch"], ["yard_w", "line"], ["line", "gate"]]:
		_l(k[0], k[1])
	# the garage and the barn are shut until you open them (Ch1Story)
	_l("living_e", "breeze", "garage")
	_l("breeze", "yard_e", "rollup")
	_l("breeze", "garage")
	_l("barn_door", "barn", "barn")
	# --- ground floor
	_p("hall_s", 0.4, 0, -1.6); _p("stair_bot", -0.6, 0, -3.4); _p("hall_dd", 0.3, 0, -2.8); _p("hall_sd", 0.6, 0, -7.0)
	_p("hall_n", 0.4, 0, -10.5); _p("hall_back", 0, 0, -11.6); _p("cellar_top", -0.6, 0, -9.3)
	_p("dining_door", -1.7, 0, -3.0); _p("dining", -2.0, 0, -1.0); _p("dk_door", -3.0, 0, -5.4); _p("kitchen", -3.6, 0, -8.5)
	_p("kitchen_door", -1.7, 0, -10.5); _p("km_door", -5.3, 0, -11.6)
	_p("living_door", 1.7, 0, -2.5); _p("living", 2.6, 0, -3.6); _p("ls_door", 2.55, 0, -5.0); _p("ls_door2", 4.95, 0, -5.0); _p("ls_e", 4.95, 0, -3.8); _p("study_e", 4.95, 0, -6.3)
	_p("study", 2.6, 0, -6.6); _p("study_door", 1.7, 0, -7.0); _p("sb_door", 2.2, 0, -9.0)
	_p("bath", 2.4, 0, -10.2); _p("bath_door", 1.7, 0, -10.5)
	for k in [["porch", "hall_s"], ["hall_s", "stair_bot"], ["hall_s", "hall_dd"], ["hall_dd", "hall_sd"], ["hall_sd", "hall_n"],
			["hall_n", "hall_back"], ["hall_n", "cellar_top"], ["hall_dd", "dining_door"], ["dining_door", "dining"],
			["dining_door", "dk_door"], ["dk_door", "kitchen"], ["kitchen", "kitchen_door"], ["kitchen_door", "hall_n"],
			["kitchen", "km_door"], ["hall_dd", "living_door"], ["living_door", "living"], ["living", "ls_door"], ["living", "ls_e"], ["ls_e", "ls_door2"], ["ls_door2", "study_e"], ["study_e", "study"],
			["ls_door", "study"], ["study", "study_door"], ["study_door", "hall_sd"], ["study", "sb_door"], ["sb_door", "bath"],
			["bath", "bath_door"], ["bath_door", "hall_n"]]:
		_l(k[0], k[1])
	# --- rear wing, ground
	_p("back_strip", 0, 0, -12.4); _p("mud_door", -1.7, 0, -12.4); _p("mudroom", -3.2, 0, -14.4); _p("mud_s", -5.0, 0, -13.0)
	_p("back_in", -2.6, 0, -16.5); _p("pantry_door", 1.7, 0, -12.4); _p("pantry", 3.4, 0, -14.6)
	_p("back_up_bot", 0.6, 0, -12.4); _p("back_cellar_top", -0.6, 0, -12.4)
	for k in [["hall_back", "back_strip"], ["back_strip", "mud_door"], ["mud_door", "mudroom"], ["mudroom", "mud_s"],
			["mud_s", "km_door"], ["mudroom", "back_in"], ["back_strip", "pantry_door"], ["pantry_door", "pantry"],
			["back_strip", "back_up_bot"], ["back_strip", "back_cellar_top"]]:
		_l(k[0], k[1])
	_l("back_in", "back_out", "back")
	# --- cellars
	_p("cellar_bot", -0.6, C, -3.8); _p("cellar_c", 1.0, C, -6.0); _p("cellar_chute", 4.6, C, -3.0); _p("cellar_n", 0.6, C, -11.2)
	_p("foot_s", 0.6, C, -12.8); _p("foot_m", 0.6, C, -14.5); _p("foot_n", 0.3, C, -16.75); _p("back_cellar_bot", -0.6, C, -16.75)
	_p("root_door", -1.7, C, -16.75); _p("root", -3.6, C, -15.0); _p("storm_bot", -4.5, C, -16.6)
	_p("coal_door", 1.7, C, -14.5); _p("coal", 3.6, C, -14.6); _p("tunnel_s", 2.4, C, -16.6); _p("tunnel_n", 2.4, C, -46.6)
	for k in [["cellar_top", "cellar_bot"], ["cellar_bot", "cellar_c"], ["cellar_c", "cellar_chute"], ["cellar_c", "cellar_n"],
			["foot_s", "foot_m"], ["foot_m", "foot_n"], ["foot_n", "back_cellar_bot"], ["back_cellar_top", "back_cellar_bot"],
			["back_cellar_bot", "root_door"], ["root_door", "root"], ["root", "storm_bot"], ["foot_m", "coal_door"],
			["coal_door", "coal"], ["coal", "tunnel_s"], ["tunnel_s", "tunnel_n"], ["tunnel_n", "barn_trap"]]:
		_l(k[0], k[1])
	_l("cellar_n", "foot_s", "foot")
	_l("storm_bot", "storm_top", "storm")
	# --- upstairs
	_p("stair_top", -0.6, U, -9.4); _p("land_n", 0.5, U, -11.0); _p("land_m", 0.6, U, -6.4); _p("land_s", 0, U, -2.0)
	_p("casey_door", -1.7, U, -2.0); _p("casey", -3.0, U, -2.6); _p("wardrobe_c", -3.4, U, -5.2)
	_p("orla_door", -1.7, U, -10.2); _p("orla", -3.0, U, -8.8); _p("wardrobe_o", -3.4, U, -6.9)
	_p("sewing_door", 1.7, U, -3.0); _p("land_sd", 0.6, U, -3.0); _p("land_bd", 0.6, U, -10.0); _p("sewing", 3.0, U, -4.0); _p("bath_up_door", 1.7, U, -10.0); _p("bath_up", 3.0, U, -10.0)
	_p("back_strip_up", 0, U, -12.4); _p("back_hall_up", -0.6, U, -14.6); _p("back_up_top", 0.6, U, -16.8); _p("back_land", -0.6, U, -16.8)
	_p("bb_door", -1.7, U, -12.4); _p("back_bed", -3.4, U, -14.0); _p("eaves_door", 1.7, U, -12.4); _p("eaves", 3.6, U, -14.0)
	_p("attic_s", 0, A, -2.2); _p("attic_m", 3.0, A, -8.5); _p("attic_n", 3.0, A, -11.0)
	for k in [["stair_bot", "stair_top"], ["stair_top", "land_n"], ["land_n", "land_m"], 
			["land_s", "casey_door"], ["casey_door", "casey"], ["casey", "wardrobe_c"], ["land_n", "orla_door"],
			["orla_door", "orla"], ["orla", "wardrobe_o"], ["land_m", "land_sd"], ["land_sd", "land_s"], ["land_sd", "sewing_door"], ["sewing_door", "sewing"],
			["land_n", "land_bd"], ["land_bd", "bath_up_door"], ["bath_up_door", "bath_up"], ["land_n", "back_strip_up"],
			["back_strip_up", "back_hall_up"], ["back_hall_up", "back_land"], ["back_land", "back_up_top"], ["back_up_top", "back_up_bot"],
			["back_strip_up", "bb_door"], ["bb_door", "back_bed"], ["back_strip_up", "eaves_door"], ["eaves_door", "eaves"],
			["eaves", "attic_n"], ["attic_n", "attic_m"], ["attic_m", "attic_s"]]:
		_l(k[0], k[1])
	_l("wardrobe_c", "wardrobe_o", "wardrobe")
	_l("attic_s", "land_s", "attic")
	# --- the crawlspace: it can follow you in, but only at a crawl (nav.crawl
	# lists the points where it must go prone; CRAWL_SPEED in mimic terms is
	# slower than you on your belly). Up through either trapdoor, out the vent
	# once it's kicked out, down the gap into the cellar.
	var Y := CRAWL_Y
	_p("crawl_dh", -5.0, Y, -4.2); _p("crawl_m", -3.0, Y, -4.8); _p("crawl_s", -3.0, Y, -1.4)
	_p("crawl_kh", -4.6, Y, -7.6); _p("crawl_n", -4.2, Y, -10.0); _p("crawl_hole", -1.8, Y, HOLE_Z)
	_p("crawl_vent", -5.4, Y, VENT_Z); _p("cellar_w", -0.6, C, HOLE_Z); _p("vent_out", -7.5, 0, VENT_Z + 1.2)
	_p("dining_w", -4.3, 0, -4.4); _p("kitchen_w", -3.8, 0, -8.6)
	_p("rug_w", -2.85, 0, -1.25); _p("crawl_rug", -3.65, Y, -1.25)
	_p("crawl_root", ROOT_GAP_X, Y, -11.4); _p("root_gap", ROOT_GAP_X, C, -13.2)
	_l("dining", "rug_w")
	_l("rug_w", "crawl_rug", "hatch_rug"); _l("crawl_rug", "crawl_s")
	_l("crawl_hole", "crawl_root"); _l("crawl_root", "root_gap"); _l("root_gap", "root")
	for k in [["dining_w", "dk_door"], ["kitchen", "kitchen_w"],
			["crawl_dh", "crawl_m"], ["crawl_m", "crawl_s"], ["crawl_s", "crawl_vent"],
			["crawl_dh", "crawl_kh"], ["crawl_kh", "crawl_n"], ["crawl_n", "crawl_hole"], ["crawl_m", "crawl_kh"],
			["cellar_w", "cellar_n"], ["cellar_w", "cellar_c"], ["vent_out", "yard_sw"], ["vent_out", "gh_gap_s"],
			["crawl_hole", "cellar_w"]]:
		_l(k[0], k[1])
	# a shut trapdoor stops it too (chapter flags open_hatch_*)
	_l("dining_w", "crawl_dh", "hatch_dining")
	_l("kitchen_w", "crawl_kh", "hatch_kitchen")
	_l("crawl_vent", "vent_out", "vent")
	info.nav.crawl_speed = 0.8  # m/s prone; you crawl at 1.4 (1.8 scrambling)
	info.nav.crawl = ["crawl_dh", "crawl_m", "crawl_s", "crawl_kh", "crawl_n", "crawl_hole", "crawl_vent", "crawl_rug", "crawl_root"]
	# where its arm comes up through the floor: from under each trapdoor
	info.nav.reach = {"dining": "crawl_dh", "kitchen": "crawl_kh", "rug": "crawl_rug"}
	_spot("crawlspace", Vector3(-5.5, Y, -11.5), ["hide_under"], Vector3(-3.0, Y, -8.0))
	_spot("crawlspace", Vector3(-1.6, Y, -0.5), ["hide_under"], Vector3(-4.0, Y, -3.0))
	_spot("crawlspace", Vector3(-2.6, Y, -6.0), ["hide_under"], Vector3(-4.8, Y, -2.0))
	info.nav.oneway = [["bath_up", "coal"], ["cellar_chute", "chute_out"]]
	_creature_ways()
	# --- creature spots in the new rooms and the yard. Disguises where its
	# size fits; flattening beside doors and in the corners you only see once
	# you've turned; under the back bed.
	_spot("mudroom", Vector3(-5.5, 0, -16.6), ["lamp", "coat_rack", "laundry"], Vector3(-3.0, 0, -13.0))
	_spot("mudroom", Vector3(-1.75, 0, -15.4), ["laundry", "plant"], Vector3(-4.0, 0, -13.2))
	_spot("mudroom", Vector3(-1.45, 0, -13.35), ["hide_door"], Vector3(-4.5, 0, -13.35))
	_spot("mudroom", Vector3(-3.6, 0, -16.95), ["hide_door"], Vector3(-3.6, 0, -13.0))
	_spot("back_stair", Vector3(-0.6, 0, -16.9), ["hide_corner"], Vector3(-0.6, 0, -12.6))
	_spot("pantry", Vector3(1.55, 0, -16.8), ["hide_corner"], Vector3(4.0, 0, -12.6))
	_spot("pantry", Vector3(1.75, 0, -14.8), ["laundry", "plant"], Vector3(4.5, 0, -13.5))
	_spot("root_cellar", Vector3(-5.5, C, -16.7), ["laundry", "hide_corner"], Vector3(-1.9, C, -15.0))
	_spot("coal_room", Vector3(5.6, C, -12.5), ["hide_corner"], Vector3(1.9, C, -15.0))
	_spot("tunnel", Vector3(2.4, C, -47.2), ["hide_corner"], Vector3(2.4, C, -17.0))
	# the main house (for the hunt indoors after the lamp reveal): a free
	# place beside each real lamp, plant, coat stand and chair, so it can
	# stand in as a second one; flat beside the doors; in the corners
	_spot("living", Vector3(5.1, 0, -1.1), ["lamp", "coat_rack", "plant"], Vector3(2.5, 0, -3.0))
	_spot("living", Vector3(2.8, 0, -4.5), ["plant", "lamp", "laundry"], Vector3(3.5, 0, -1.0))
	_spot("hall", Vector3(0.75, 0, -1.4), ["coat_rack", "lamp"], Vector3(0.0, 0, -6.0))
	_spot("hall", Vector3(0.85, 0, -11.65), ["hide_corner"], Vector3(0.0, 0, -6.0))
	_spot("dining", Vector3(-5.6, 0, -0.4), ["hide_corner"], Vector3(-2.5, 0, -3.5))
	_spot("kitchen", Vector3(-5.6, 0, -6.4), ["hide_corner"], Vector3(-3.0, 0, -9.0))
	_spot("kitchen", Vector3(-1.45, 0, -9.55), ["hide_door"], Vector3(-4.5, 0, -9.55))
	_spot("study", Vector3(5.6, 0, -8.6), ["hide_corner"], Vector3(3.0, 0, -6.0))
	_spot("study", Vector3(1.55, 0, -6.2), ["hide_door"], Vector3(4.5, 0, -6.2))
	_spot("landing", Vector3(0.85, U, -0.4), ["hide_corner"], Vector3(0.0, U, -6.0))
	_spot("casey", Vector3(-1.45, U, -2.95), ["hide_door"], Vector3(-4.5, U, -2.95))
	_spot("orla", Vector3(-2.75, U, -11.35), ["plant", "lamp", "coat_rack"], Vector3(-3.5, U, -7.5))
	_spot("orla", Vector3(-5.6, U, -6.4), ["hide_corner"], Vector3(-3.0, U, -9.0))
	_spot("sewing", Vector3(5.6, U, -0.4), ["hide_corner"], Vector3(3.0, U, -4.0))
	_spot("sewing", Vector3(5.2, U, -5.6), ["armchair", "laundry"], Vector3(2.5, U, -5.6))
	_spot("cellar", Vector3(5.6, C, -0.4), ["hide_corner"], Vector3(2.0, C, -6.0))
	_spot("cellar", Vector3(5.3, C, -11.3), ["laundry", "hide_corner"], Vector3(2.0, C, -6.0))
	_spot("back_bedroom", Vector3(-4.6, U, -16.0), ["hide_under"], Vector3(-4.6, U, -12.8))
	_spot("back_bedroom", Vector3(-1.75, U, -14.6), ["lamp", "coat_rack", "plant"], Vector3(-4.5, U, -13.0))
	_spot("back_bedroom", Vector3(-1.45, U, -13.35), ["hide_door"], Vector3(-4.5, U, -13.35))
	_spot("back_stair_up", Vector3(-0.6, U, -16.9), ["hide_corner"], Vector3(-0.6, U, -12.6))
	_spot("eaves", Vector3(5.5, U, -12.7), ["lamp", "coat_rack", "plant", "laundry"], Vector3(2.0, U, -15.0))
	_spot("eaves", Vector3(1.45, U, -13.35), ["hide_door"], Vector3(4.5, U, -13.35))
	_spot("casey", Vector3(-1.6, U, -5.6), ["hide_corner"], Vector3(-4.0, U, -2.0))
	_spot("bath", Vector3(3.2, 0, -9.4), ["hide_door"], Vector3(3.2, 0, -11.4))
	_spot("barn", Vector3(-5.3, 0, -51.5), ["laundry", "hide_corner"], Vector3(0.0, 0, -47.0))
	_spot("yard", Vector3(-11.0, 0, 3.4), ["laundry"], Vector3(-11.0, 0, 8.0))
	_spot("yard", Vector3(11.0, 0, -23.6), ["hide_corner"], Vector3(11.0, 0, -19.0))
	_spot("yard", Vector3(-4.5, 0, -16.9), ["hide_door"], Vector3(-4.5, 0, -22.0))
	# outside: a free place beside each real thing it can stand in for
	_spot("yard", Vector3(-7.0, 0, -31.0), ["scarecrow"], Vector3(-8.0, 0, -25.0))
	_spot("yard", Vector3(-9.5, 0, -20.5), ["scarecrow"], Vector3(-11.0, 0, -15.0))
	_spot("yard", Vector3(5.4, 0, -45.5), ["hay_bale"], Vector3(3.0, 0, -41.0))
	_spot("yard", Vector3(-3.7, 0, -45.6), ["feed_sack"], Vector3(-1.0, 0, -42.0))
	_spot("yard", Vector3(14.6, 0, -22.8), ["tarp"], Vector3(12.0, 0, -19.0))
	_spot("yard", Vector3(16.8, 0, -16.8), ["tarp"], Vector3(12.0, 0, -18.0))
	# crouched down in the tall grass, in its own skin
	_spot("yard", Vector3(-19.4, 0, -24.0), ["hide_corner"], Vector3(-12.0, 0, -24.0))
	_spot("yard", Vector3(5.5, 0, -57.6), ["hide_corner"], Vector3(0.0, 0, -57.6))
	_spot("yard", Vector3(19.6, 0, -8.0), ["hide_corner"], Vector3(14.0, 0, -10.0))
	_spot("yard", Vector3(-9.5, 0, -25.0), ["hide_corner"], Vector3(-6.0, 0, -20.0))
	# round the house and the outbuildings, for the hunt on the farm: pressed
	# into the outside corners, down in the front and side grass
	_spot("yard", Vector3(6.55, 0, 0.55), ["hide_corner"], Vector3(9.0, 0, 4.0))
	_spot("yard", Vector3(-6.55, 0, 0.55), ["hide_corner"], Vector3(-9.0, 0, 4.0))
	_spot("yard", Vector3(6.55, 0, -17.75), ["hide_corner"], Vector3(9.0, 0, -20.0))
	_spot("yard", Vector3(9.45, 0, -1.55), ["hide_corner"], Vector3(6.0, 0, 2.0))
	_spot("yard", Vector3(-6.55, 0, -11.6), ["hide_corner"], Vector3(-4.0, 0, -14.0))
	_spot("yard", Vector3(8.55, 0, -24.6), ["hide_corner"], Vector3(6.0, 0, -21.0))
	_spot("yard", Vector3(6.55, 0, -22.45), ["hide_corner"], Vector3(9.0, 0, -19.0))
	_spot("yard", Vector3(-6.55, 0, -22.45), ["hide_corner"], Vector3(-9.0, 0, -19.0))
	_spot("yard", Vector3(-14.0, 0, 9.0), ["hide_corner"], Vector3(-8.0, 0, 8.0))
	_spot("yard", Vector3(19.6, 0, 2.0), ["hide_corner"], Vector3(12.0, 0, 2.0))
	_spot("yard", Vector3(-19.0, 0, -2.0), ["hide_corner"], Vector3(-12.0, 0, -2.0))
	_spot("yard", Vector3(-19.0, 0, -9.5), ["hide_corner"], Vector3(-12.0, 0, -6.0))
	# --- where the player can hide (for when the hunt comes to the farm)
	for h in [["pantry_cupboard", "pantry", Vector3(5.55, 0, -12.45)], ["back_wardrobe", "back_bedroom", Vector3(-2.2, U, -16.8)],
			["back_bed", "back_bedroom", Vector3(-4.6, U, -16.0)],
			["coop", "coop", Vector3(-13.0, 0, -25.5)], ["casey_closet", "casey", Vector3(-3.4, U, -5.6)],
			["grass_west", "yard", Vector3(-19.0, 0, -15.0)], ["grass_barn", "yard", Vector3(-1.0, 0, -57.6)],
			["grass_east", "yard", Vector3(19.6, 0, -20.0)], ["grass_coop", "yard", Vector3(-13.0, 0, -29.0)],
			["garage_locker", "garage", Vector3(10.55, 0, -7.6)], ["garage_cabinet", "garage", Vector3(16.0, 0, -8.5)],
			["crawl_nook_n", "crawlspace", Vector3(-5.2, CRAWL_Y, -11.4)], ["crawl_nook_s", "crawlspace", Vector3(-1.55, CRAWL_Y, -0.95)]]:
		info.hides.append({"id": h[0], "room": h[1], "pos": h[2]})
