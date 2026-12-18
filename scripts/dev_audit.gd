extends Node
## Dev only: whole-map audit of props and dressing, run inside the real chapter
## (so drawers, doors, pickups and puzzle items are all in place).
##   godot --headless --path . -- --audit [--out=DIR]
##   godot --rendering-driver opengl3 --path . -- --audit --auditshots --out=DIR
## Writes DIR/audit.json and DIR/audit.md; with --shots also DIR/shot_NN.png for
## the worst findings (tools/audit_sheet.py makes a contact sheet of them).
##
## Every mesh becomes an oriented box. Checks:
##   hung    wall dressing (pictures, mirrors, shelves) whose back is not on a wall
##           face: floating (gap), or sunk into the wall
##   clip    two props whose boxes cut into each other (different props only)
##   floor   a prop that floats above, or sinks into, the floor it stands on
##   doorway something inside a doorway's walking space
##   spot    something inside a creature disguise spot's body column
##   nav     dressing without collision inside a nav point's walking column
##   door    a hinged door that can't open far because something is in its swing
## Walls, floors and ceilings (built before Farm.dress_from) are the "shell".

var c: Node
var out := "user://audit"
var shots := false

const SHELL_MATS := ["siding", "ceiling", "roof", "concrete", "grass", "gravel", "barn", "soil", "straw_floor"]
const HUNG_MAX_THIN := 0.12      # wall dressing is thinner than this
const HUNG_MIN_Y := 0.35         # and its bottom is at least this above the floor
const GAP_TOL := 0.03            # floating further than this off a wall
const SINK_TOL := 0.02           # buried deeper than this (of its own thickness)
const CLIP_TOL := 0.04           # boxes cut in deeper than this
const CLIP_TOL_BIG := 0.08       # both pieces are chunky furniture

var items: Array = []            # {mi, c, ax, h, aabb, group, idx, shell, mat, dress}
var findings: Array = []
var pic_views: Array = []        # {c, nrm, label}: every hung picture, for the contact sheet
var _grid := {}


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	shots = "--auditshots" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _run() -> void:
	await get_tree().create_timer(4.0 if not shots else 6.0).timeout
	_collect()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--probe="):
			var v := a.substr(8).split(",")
			var q := Vector3(float(v[0]), float(v[1]), float(v[2]))
			for i in _near(AABB(q - Vector3.ONE * 0.8, Vector3.ONE * 1.6)):
				print("probe: ", "SHELL " if items[i].shell else "      ", "base " if items[i].base else "dress ", _desc(items[i]), "  path=", items[i].mi.get_path())
	_check_hung()
	_check_clip()
	_check_floor()
	_check_windows()
	_check_pictures()
	_check_doorways()
	_check_spots_nav()
	_check_doors()
	_write()
	if shots:
		await _shoot()
	get_tree().quit()


# ------------------------------------------------------------ geometry

func _obb(mi: MeshInstance3D) -> Dictionary:
	var a := mi.mesh.get_aabb()
	var gt := mi.global_transform
	var ax: Array = []
	var h := Vector3.ZERO
	for i in 3:
		var col := gt.basis[i]
		var l := col.length()
		ax.append(col / maxf(l, 0.000001))
		h[i] = a.size[i] * 0.5 * l
	var ctr := gt * a.get_center()
	var ext := Vector3.ZERO
	for i in 3:
		ext += (ax[i] as Vector3).abs() * h[i]
	return {"c": ctr, "ax": ax, "h": h, "aabb": AABB(ctr - ext, ext * 2.0)}


func _under(n: Node, t) -> bool:
	var p := n
	while p:
		if is_instance_of(p, t):
			return true
		p = p.get_parent()
	return false


func _collect() -> void:
	var world: Node3D = c.world
	var kids := world.get_children()
	var gidx := {}
	for i in kids.size():
		gidx[kids[i]] = i
	var matname := {}
	for k in Props._cache:
		matname[Props._cache[k]] = k
	for mi: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		if mi.mesh is PlaneMesh or mi.mesh is QuadMesh or mi.mesh is TextMesh:
			continue
		if _under(mi, PhysDoor) or _under(mi, Mimic) or _under(mi, CreatureBody) or _under(mi, CPUParticles3D):
			continue
		var top: Node = mi
		while top.get_parent() != world and top.get_parent() != null:
			top = top.get_parent()
		var o := _obb(mi)
		var ex: Vector3 = o.h
		if maxf(ex.x, maxf(ex.y, ex.z)) > 6.0 and top != mi:
			continue  # sky, ground, fog volumes
		var dims := [ex.x, ex.y, ex.z]
		dims.sort()
		if dims[1] < 0.0005:
			continue  # lines and points
		o["mi"] = mi
		o["group"] = top
		o["idx"] = gidx.get(top, 999999)
		var hs: Vector3 = o.h
		var sd := [hs.x * 2.0, hs.y * 2.0, hs.z * 2.0]
		sd.sort()
		var pre: bool = o.idx < Farm.dress_from and top == mi
		o["mat"] = matname.get(mi.material_override, "")
		var mname: String = o.mat
		o["shell"] = pre and sd[0] <= 0.35 and sd[1] >= 0.3 and sd[2] >= 0.6 and (mname.begins_with("wall_") or mname.begins_with("floor_") or mname in SHELL_MATS)
		o["base"] = pre
		o["mat"] = matname.get(mi.material_override, "")
		o["thin"] = sd[0]
		items.append(o)
	for i in items.size():
		var a: AABB = items[i].aabb
		var x0 := int(floorf(a.position.x / 2.0))
		var x1 := int(floorf(a.end.x / 2.0))
		var z0 := int(floorf(a.position.z / 2.0))
		var z1 := int(floorf(a.end.z / 2.0))
		for x in range(x0, x1 + 1):
			for z in range(z0, z1 + 1):
				var key := Vector2i(x, z)
				if not _grid.has(key):
					_grid[key] = []
				_grid[key].append(i)
	_group_boxes()
	var mc := {}
	for o in items:
		if o.shell:
			mc[o.mat] = mc.get(o.mat, 0) + 1
	print("audit shell mats: ", mc)
	print("audit: ", items.size(), " meshes, ", items.filter(func(o): return o.shell).size(), " shell")


var gbox := {}   # group node -> merged AABB of its meshes


func _group_boxes() -> void:
	for it: Dictionary in items:
		var g: Node = it.group
		gbox[g] = it.aabb if not gbox.has(g) else gbox[g].merge(it.aabb)


## Skirting and picture rails: low, long, hardly a finger thick.
func _trim(o: Dictionary) -> bool:
	return o.thin <= 0.03 and (o.aabb.end.y < 0.25 and o.base == false and o.aabb.size.y <= 0.2)


func _stick(o: Dictionary) -> bool:
	# a rod, post, handle or pin: two dimensions under 5 cm
	var d := [o.h.x * 2.0, o.h.y * 2.0, o.h.z * 2.0]
	d.sort()
	return d[1] < 0.05


func _near(a: AABB, margin := 0.0) -> Array:
	var seen := {}
	var res := []
	var ag := a.grow(margin)
	for x in range(int(floorf(ag.position.x / 2.0)), int(floorf(ag.end.x / 2.0)) + 1):
		for z in range(int(floorf(ag.position.z / 2.0)), int(floorf(ag.end.z / 2.0)) + 1):
			for i in _grid.get(Vector2i(x, z), []):
				if not seen.has(i):
					seen[i] = true
					if items[i].aabb.intersects(ag):
						res.append(i)
	return res


## SAT penetration depth of two oriented boxes (<= 0 when apart) and the axis.
func _pen(a: Dictionary, b: Dictionary) -> Array:
	var t: Vector3 = b.c - a.c
	var best := 1e9
	var best_ax := Vector3.UP
	var axes: Array = []
	axes.append_array(a.ax)
	axes.append_array(b.ax)
	for i in 3:
		for j in 3:
			var x: Vector3 = (a.ax[i] as Vector3).cross(b.ax[j])
			if x.length() > 0.001:
				axes.append(x.normalized())
	for ax: Vector3 in axes:
		var ra := 0.0
		var rb := 0.0
		for i in 3:
			ra += absf((a.ax[i] as Vector3).dot(ax)) * a.h[i]
			rb += absf((b.ax[i] as Vector3).dot(ax)) * b.h[i]
		var d := ra + rb - absf(t.dot(ax))
		if d <= 0.0:
			return [d, ax]
		if d < best:
			best = d
			best_ax = ax
	return [best, best_ax]


## Distance along dir from p to the first box surface of o (0 if inside), or -1.
func _ray(p: Vector3, dir: Vector3, o: Dictionary) -> float:
	var rel: Vector3 = p - o.c
	var t0 := -1e9
	var t1 := 1e9
	for i in 3:
		var ax: Vector3 = o.ax[i]
		var po := rel.dot(ax)
		var d := dir.dot(ax)
		var hh: float = o.h[i]
		if absf(d) < 0.000001:
			if absf(po) > hh:
				return -1.0
		else:
			var ta := (-hh - po) / d
			var tb := (hh - po) / d
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
	if t0 > t1 or t1 < 0.0:
		return -1.0
	return maxf(t0, 0.0)


func _room(p: Vector3) -> String:
	var best := ""
	var info: Dictionary = c.info
	for r in info.rooms:
		if r.rect.has_point(Vector2(p.x, p.z)) and p.y > r.y0 - 0.3 and p.y < r.y1:
			best = r.id
	return best if best != "" else "outside"


func _desc(o: Dictionary) -> String:
	var g: Node = o.group
	var gn := String(g.name)
	if g == o.mi:
		gn = "loose"
	var hs: Vector3 = o.h * 2.0
	return "%s %s %.2fx%.2fx%.2f @(%.2f,%.2f,%.2f)" % [gn, o.mat, hs.x, hs.y, hs.z, o.c.x, o.c.y, o.c.z]


func _add(kind: String, sev: int, pos: Vector3, text: String, extra := {}) -> void:
	var f := {"kind": kind, "sev": sev, "pos": pos, "room": _room(pos), "text": text}
	f.merge(extra)
	findings.append(f)


# ------------------------------------------------------------ checks

func _floor_y(p: Vector3) -> float:
	# top of the highest floor slab under p that is at or below p.y + 0.3
	var best := -99.0
	for i in _near(AABB(Vector3(p.x - 0.05, -5, p.z - 0.05), Vector3(0.1, 20, 0.1))):
		var o: Dictionary = items[i]
		if not o.shell or o.aabb.size.y > 0.36 or o.aabb.size.x < 0.5 or o.aabb.size.z < 0.5:
			continue
		var top: float = o.aabb.end.y
		if top <= p.y + 0.1 and top > best and Rect2(o.aabb.position.x, o.aabb.position.z, o.aabb.size.x, o.aabb.size.z).has_point(Vector2(p.x, p.z)):
			best = top
	return best


func _check_hung() -> void:
	for it: Dictionary in items:
		if it.shell or it.thin > HUNG_MAX_THIN:
			continue
		var hs: Vector3 = it.h
		# thin axis
		var ti := 0
		for i in 3:
			if hs[i] < hs[ti]:
				ti = i
		var n: Vector3 = it.ax[ti]
		if absf(n.y) > 0.5:
			continue  # lies flat: a rug, a tabletop sheet, a shelf board
		var other: Array = []
		for i in 3:
			if i != ti:
				other.append(i)
		var w: float = hs[other[0]] * 2.0
		var h2: float = hs[other[1]] * 2.0
		if maxf(w, h2) < 0.2 or maxf(w, h2) > 3.5 or minf(w, h2) < 0.08:
			continue
		var gb: AABB = gbox[it.group]
		var gfy := _floor_y(gb.get_center())
		if gfy > -50.0 and gb.position.y - gfy < 0.35 and it.group != it.mi:
			continue  # part of something that stands on the floor
		var fy0 := _floor_y(it.c)
		if fy0 > -50.0 and it.aabb.position.y - fy0 < HUNG_MIN_Y:
			continue
		# sample a 3x3 grid on the face, cast both ways to shell boxes
		var best_gap := [1e9, 1e9]
		var hits := [0, 0]
		for u in [-0.8, 0.0, 0.8]:
			for v in [-0.8, 0.0, 0.8]:
				var p: Vector3 = it.c + (it.ax[other[0]] as Vector3) * hs[other[0]] * u + (it.ax[other[1]] as Vector3) * hs[other[1]] * v
				for s in 2:
					var dir: Vector3 = n if s == 0 else -n
					var bd := 1e9
					for j in _near(AABB(p - Vector3.ONE * 0.4, Vector3.ONE * 0.8)):
						var so: Dictionary = items[j]
						if not so.shell:
							continue
						var d := _ray(p, dir, so)
						if d >= 0.0 and d < bd:
							bd = d
					if bd < 1e8:
						hits[s] += 1
						best_gap[s] = minf(best_gap[s], bd)
		var side := 0 if hits[0] > hits[1] or (hits[0] == hits[1] and best_gap[0] <= best_gap[1]) else 1
		var thick: float = hs[ti]
		var gap: float = best_gap[side] - thick  # back face to the wall face (negative: buried)
		var desc := _desc(it)
		if hits[side] == 0:
			_add("hung", 3, it.c, "no wall behind it: " + desc, {"o": it.mi})
		elif gap > GAP_TOL:
			_add("hung", 2 if gap > 0.08 else 1, it.c, "floats %.0f mm off the wall: %s" % [gap * 1000.0, desc], {"o": it.mi})
		elif hits[side] >= 1 and gap < -(SINK_TOL + thick * 1.5):
			# centre line is further into the wall than the whole thickness: part-buried
			_add("hung", 2, it.c, "sunk %.0f mm into the wall: %s" % [-gap * 1000.0, desc], {"o": it.mi})
		elif hits[side] < 6 and hits[side] > 0 and best_gap[side] < 0.3:
			_add("hung", 1, it.c, "only %d/9 samples touch a wall (wall ends or window?): %s" % [hits[side], desc], {"o": it.mi})


func _check_clip() -> void:
	var seen := {}
	for i in items.size():
		var a: Dictionary = items[i]
		if a.shell:
			continue
		for j in _near(a.aabb):
			if j <= i:
				continue
			var b: Dictionary = items[j]
			if b.shell or a.group == b.group:
				continue
			if a.base and b.base:
				continue
			if _stick(a) or _stick(b) or _trim(a) or _trim(b):
				continue
			if a.group == a.mi and b.group == b.mi and absi(a.idx - b.idx) <= 8:
				continue
			var r := _pen(a, b)
			var d: float = r[0]
			var thin_a: float = a.thin
			var thin_b: float = b.thin
			var thinner := minf(thin_a, thin_b)
			var tol := CLIP_TOL if thinner <= HUNG_MAX_THIN else CLIP_TOL_BIG
			if d < tol:
				continue
			# flat floor covers (rugs, mats, paper on a desk) are meant to lie under things
			if thinner < 0.06 and d <= thinner + 0.01:
				continue
			var key := "%d-%d" % [a.group.get_instance_id() if a.group != a.mi else i, b.group.get_instance_id() if b.group != b.mi else j]
			if seen.has(key):
				continue
			seen[key] = true
			var mid: Vector3 = (a.c + b.c) * 0.5
			var wall_dressing: bool = (a.thin <= HUNG_MAX_THIN and absf((a.ax[0] as Vector3).y) < 0.5) or (b.thin <= HUNG_MAX_THIN)
			_add("clip", 3 if thinner <= HUNG_MAX_THIN else 2, mid, "%.0f mm: %s  <->  %s" % [d * 1000.0, _desc(a), _desc(b)], {"o": a.mi, "o2": b.mi, "wd": wall_dressing})


## Something else's top sits just under this point (a cushion on a sofa).
func _supported(p: Vector3, g: Node) -> bool:
	for j in _near(AABB(p - Vector3(0.05, 0.4, 0.05), Vector3(0.1, 0.45, 0.1))):
		var o: Dictionary = items[j]
		if o.group == g:
			continue
		var top: float = o.aabb.end.y
		if top > p.y - 0.3 and top < p.y + 0.06 and o.aabb.position.x < p.x and o.aabb.end.x > p.x and o.aabb.position.z < p.z and o.aabb.end.z > p.z:
			return true
	return false


func _check_floor() -> void:
	# whole props: group boxes by top-level node (loose meshes by themselves)
	var groups := {}
	for it: Dictionary in items:
		if it.shell or it.base and it.group == it.mi:
			continue
		var g: Node = it.group
		if not groups.has(g):
			groups[g] = {"aabb": it.aabb, "first": it}
		else:
			groups[g].aabb = groups[g].aabb.merge(it.aabb)
	for g in groups:
		var a: AABB = groups[g].aabb
		if a.size.x > 6.0 or a.size.z > 6.0:
			continue
		var cen := Vector3(a.get_center().x, a.position.y, a.get_center().z)
		var fy := _floor_y(cen)
		if fy < -50.0:
			continue
		var gap := a.position.y - fy
		if gap > 0.05 and gap < 0.3 and not _supported(cen, g):
			_add("floor", 2, cen, "floats %.0f mm above the floor: %s" % [gap * 1000.0, _desc(groups[g].first)], {"o": groups[g].first.mi})
		elif gap < -0.06 and gap > -0.5:
			_add("floor", 2, cen, "sunk %.0f mm into the floor: %s" % [-gap * 1000.0, _desc(groups[g].first)], {"o": groups[g].first.mi})


func _check_windows() -> void:
	for w in c.info.windows:
		var along := Vector3(1, 0, 0) if w.axis == "x" else Vector3(0, 0, 1)
		var across := Vector3(0, 0, 1) if w.axis == "x" else Vector3(1, 0, 0)
		var wa: float = w.b - w.a
		var mid: Vector3 = along * (w.a + w.b) * 0.5 + across * w.c + Vector3(0, (w.y0 + w.y1) * 0.5, 0)
		var half := Vector3(wa * 0.5 - 0.05, (w.y1 - w.y0) * 0.5 - 0.05, 0.12)
		var box := {"c": mid, "ax": [along, Vector3.UP, across], "h": half}
		var ext := along.abs() * half.x + Vector3(0, half.y, 0) + across.abs() * half.z
		box["aabb"] = AABB(mid - ext, ext * 2.0)
		for j in _near(box.aabb):
			var o: Dictionary = items[j]
			if o.shell or _stick(o):
				continue
			var m: String = o.mat
			if m.begins_with("glass") or m.begins_with("fabric") or m in ["brass", "shade", "curtain", "paper", "black", "white"]:
				continue
			if _pen(box, o)[0] > 0.02:
				_add("window", 3, mid, "sits in a window opening: " + _desc(o), {"o": o.mi})


## Every hung picture (Cc0.frame): is it on a wall, clear of openings and of
## whatever else stands or hangs there?
func _check_pictures() -> void:
	var pics := {}
	for it: Dictionary in items:
		var n: Node = it.mi
		while n != null and n != c.world:
			if String(n.name).begins_with("frame_"):
				if not pics.has(n):
					pics[n] = []
				pics[n].append(it)
				break
			n = n.get_parent()
	for n in pics:
		var parts: Array = pics[n]
		var main: Dictionary = parts[0]
		for p in parts:
			if p.h.x * p.h.y * p.h.z > main.h.x * main.h.y * main.h.z:
				main = p
		var hs: Vector3 = main.h
		var ti := 0
		for i in 3:
			if hs[i] < hs[ti]:
				ti = i
		var nrm: Vector3 = main.ax[ti]
		var oth := []
		for i in 3:
			if i != ti:
				oth.append(i)
		var touch := 0
		var gap := 1e9
		for u in [-0.85, 0.0, 0.85]:
			for v in [-0.85, 0.0, 0.85]:
				var q: Vector3 = main.c + (main.ax[oth[0]] as Vector3) * hs[oth[0]] * u + (main.ax[oth[1]] as Vector3) * hs[oth[1]] * v
				var bd := 1e9
				for j in _near(AABB(q - Vector3.ONE * 0.2, Vector3.ONE * 0.4)):
					if not items[j].shell:
						continue
					for dir in [nrm, -nrm]:
						var d := _ray(q, dir, items[j])
						if d >= 0.0 and d < bd:
							bd = d
				if bd < 0.2:
					touch += 1
					gap = minf(gap, bd - hs[ti])
		var free := [0.0, 0.0]
		for sd in 2:
			var dirn: Vector3 = nrm if sd == 0 else -nrm
			var best := 3.0
			for j in _near(AABB(main.c - Vector3.ONE * 3.0, Vector3.ONE * 6.0)):
				if not items[j].shell:
					continue
				var d2 := _ray(main.c + dirn * (hs[ti] + 0.05), dirn, items[j])
				if d2 > 0.0 and d2 < best:
					best = d2
			free[sd] = best
		pic_views.append({"c": main.c, "nrm": nrm if free[0] >= free[1] else -nrm, "label": "%s %s" % [_room(main.c), n.name]})
		var tag := "%s %.2fx%.2f @(%.2f,%.2f,%.2f)" % [n.name, hs[oth[0]] * 2.0, hs[oth[1]] * 2.0, main.c.x, main.c.y, main.c.z]
		if touch < 9:
			_add("pic", 3 if touch < 6 else 2, main.c, "only %d/9 points on a wall (over a door, window or wall end): %s" % [touch, tag], {"o": main.mi})
		elif gap > 0.04:
			_add("pic", 2, main.c, "%.0f mm off the wall: %s" % [gap * 1000.0, tag], {"o": main.mi})
		# what else is in the same place
		var mine := {}
		for p in parts:
			mine[p.mi] = true
		var seen := {}
		for p in parts:
			for j in _near(p.aabb):
				var o: Dictionary = items[j]
				if o.shell or mine.has(o.mi) or _stick(o) or seen.has(o.group):
					continue
				if String(o.mat) in ["peel", "stain", "mold", "crack", "dust", "grime"]:
					# a stain or peel decal over a picture
					pass
				var r := _pen(p, o)
				if r[0] > 0.012:
					seen[o.group] = true
					_add("pic", 3, (p.c + o.c) * 0.5, "%s overlaps %.0f mm with %s" % [tag, r[0] * 1000.0, _desc(o)], {"o": main.mi, "o2": o.mi})


func _check_doorways() -> void:
	for dw in c.info.doorways:
		var along := Vector3(1, 0, 0) if dw.axis == "x" else Vector3(0, 0, 1)
		var across := Vector3(0, 0, 1) if dw.axis == "x" else Vector3(1, 0, 0)
		var mid: Vector3 = (along * dw.centre + across * dw.c) + Vector3(0, dw.y0, 0)
		var half := Vector3(dw.width * 0.5 - 0.06, (dw.top - dw.y0 - 0.2) * 0.5, 0.45)
		var box := {"c": mid + Vector3(0, 0.1 + half.y, 0), "ax": [along, Vector3.UP, across], "h": Vector3(half.x, half.y, half.z)}
		var ext := (along.abs() * half.x) + Vector3(0, half.y, 0) + (across.abs() * half.z)
		box["aabb"] = AABB(box.c - ext, ext * 2.0)
		for j in _near(box.aabb):
			var o: Dictionary = items[j]
			if o.shell or _stick(o):
				continue
			var r := _pen(box, o)
			if r[0] > 0.03:
				# casing and lintel trim are base items hugging the frame
				if o.base and o.thin < 0.12:
					continue
				_add("doorway", 3, mid, "blocks doorway (%.0f mm in): %s" % [r[0] * 1000.0, _desc(o)], {"o": o.mi})


func _check_spots_nav() -> void:
	for sp in c.info.spots:
		var p: Vector3 = sp.pos
		var box := {"c": p + Vector3(0, 0.95, 0), "ax": [Vector3.RIGHT, Vector3.UP, Vector3.BACK], "h": Vector3(0.5, 0.85, 0.5)}
		box["aabb"] = AABB(box.c - box.h, box.h * 2.0)
		for j in _near(box.aabb):
			var o: Dictionary = items[j]
			if o.shell:
				continue
			var r := _pen(box, o)
			if r[0] > 0.1:
				_add("spot", 2, p, "inside the %s disguise spot (%.0f mm): %s" % [sp.room, r[0] * 1000.0, _desc(o)], {"o": o.mi})
	var pts: Dictionary = c.info.nav.points
	for id in pts:
		var p: Vector3 = pts[id]
		var box := {"c": p + Vector3(0, 0.9, 0), "ax": [Vector3.RIGHT, Vector3.UP, Vector3.BACK], "h": Vector3(0.3, 0.75, 0.3)}
		box["aabb"] = AABB(box.c - box.h, box.h * 2.0)
		for j in _near(box.aabb):
			var o: Dictionary = items[j]
			if o.shell or o.base:
				continue
			var r := _pen(box, o)
			if r[0] > 0.1:
				_add("nav", 1, p, "nav point %s is inside: %s" % [id, _desc(o)], {"o": o.mi})


func _check_doors() -> void:
	# PhysDoor already stops each door short of dressing; what it reports and what
	# it stopped early are the doors that can't swing wide.
	var found := PhysDoor.fit_to_dressing(c.world)
	for e in found:
		var d: PhysDoor = e[0]
		var m: MeshInstance3D = e[2] if e[2] is MeshInstance3D else null
		var what := "something"
		if m != null:
			what = _desc(_obb(m).merged({"mi": m, "group": m.get_parent(), "mat": "", "c": m.global_position, "h": m.mesh.get_aabb().size * 0.5}))
		_add("door", 2 if e[1] < PhysDoor.MIN_FIT else 1, d.global_position + Vector3(0, 1, 0),
			"door %s at (%.1f,%.1f,%.1f) stops at %.0f deg: %s" % [d.name, d.global_position.x, d.global_position.y, d.global_position.z, rad_to_deg(e[1]), what])
	for d: PhysDoor in PhysDoor.doors:
		if is_instance_valid(d) and not d.small and d.max_open < 1.2:
			_add("door", 1, d.global_position + Vector3(0, 1, 0), "door %s limited to %.0f deg" % [d.name, rad_to_deg(d.max_open)])


# ------------------------------------------------------------ output

func _write() -> void:
	findings.sort_custom(func(a, b): return a.sev > b.sev or (a.sev == b.sev and a.room < b.room))
	var md := PackedStringArray()
	md.append("# Prop audit\n")
	var by := {}
	for f in findings:
		by[f.kind] = by.get(f.kind, 0) + 1
	md.append("%d meshes, %d findings: %s\n" % [items.size(), findings.size(), str(by)])
	var cur := ""
	var json := []
	for i in findings.size():
		var f: Dictionary = findings[i]
		f["id"] = i
		if f.kind != cur:
			cur = f.kind
			md.append("\n## %s\n" % cur)
		md.append("- [%d] #%d %s: %s" % [f.sev, i, f.room, f.text])
		var jf := {"id": i, "kind": f.kind, "sev": f.sev, "room": f.room, "pos": [f.pos.x, f.pos.y, f.pos.z], "text": f.text}
		json.append(jf)
	var fa := FileAccess.open(out.path_join("audit.md"), FileAccess.WRITE)
	fa.store_string("\n".join(md))
	fa.close()
	fa = FileAccess.open(out.path_join("audit.json"), FileAccess.WRITE)
	fa.store_string(JSON.stringify(json, "  "))
	fa.close()
	print("audit: ", findings.size(), " findings ", by, " -> ", ProjectSettings.globalize_path(out))


func _shoot() -> void:
	var p: Player = c.player
	c.ui.visible = false
	p.process_mode = Node.PROCESS_MODE_DISABLED
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.05
	c.add_child(cam)
	cam.make_current()
	var lamp := OmniLight3D.new()
	lamp.omni_range = 6.0
	lamp.light_energy = 3.0
	lamp.shadow_enabled = false
	cam.add_child(lamp)
	var pn := 0
	for v in pic_views:
		cam.global_position = v.c + v.nrm * 1.7
		cam.look_at(v.c, Vector3.UP)
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png(out.path_join("pic_%02d.png" % pn))
		pn += 1
	FileAccess.open(out.path_join("pics.txt"), FileAccess.WRITE).store_string("\n".join(pic_views.map(func(v): return v.label)))
	var n := 0
	for f: Dictionary in findings:
		if n >= 64 or f.sev < 3 or f.kind in ["spot", "nav", "floor", "door"] or f.room in ["outside", "barn", "garage", "greenhouse", "crawlspace"]:
			continue
		var tgt: Vector3 = f.pos
		var from := tgt + Vector3(0, 0.1, 1.4)
		# stand off along the face normal of the first item, towards the room
		if f.has("o") and is_instance_valid(f.o):
			var mi: MeshInstance3D = f.o
			var bs := mi.global_transform.basis
			var ti := 0
			var a := mi.mesh.get_aabb().size
			for i in 3:
				if a[i] * bs[i].length() < a[ti] * bs[ti].length():
					ti = i
			var nrm := bs[ti].normalized()
			if absf(nrm.y) > 0.5:
				nrm = Vector3.BACK
			var pick := nrm
			for cand in [nrm, -nrm]:
				var q: Vector3 = tgt + cand * 1.6
				var clear := true
				for j in _near(AABB(q - Vector3.ONE * 0.2, Vector3.ONE * 0.4)):
					if items[j].shell and _pen({"c": q, "ax": [Vector3.RIGHT, Vector3.UP, Vector3.BACK], "h": Vector3.ONE * 0.1}, items[j])[0] > 0.0:
						clear = false
				if clear:
					pick = cand
					break
			from = tgt + pick * 1.4
		cam.global_position = from
		cam.look_at(tgt, Vector3.UP)
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png(out.path_join("shot_%02d.png" % f.id))
		n += 1
