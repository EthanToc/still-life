class_name FurnitureFill
extends RefCounted
## Ethan (2026-12-11): (nearly) every drawer and cupboard opens, and you have
## to search them all. Most hold dull clutter (cutlery, cloth, papers,
## string); some hold throwables (cups, plates, jars) to lob as noise
## lures. Puzzle finds stay where they are: this only adds the rest.
##
## Furniture builders register a spec while the house is built (no scene
## tree yet); FarmHands calls `build` once it stands and the specs become
## PhysDrawers and PhysDoors. Contents are chosen from the furniture's
## position, so the house is the same every run.

## Blocks the walker only (not hands, not rigid bodies): the open front of
## a floor cupboard, so you can't stroll into it.
const LAYER_BLOCK := 64

static var specs: Array = []

const CUP := {"label": "a cup", "size": Vector3(0.08, 0.09, 0.08), "mat": "white", "glass": true}
const MUG := {"label": "a mug", "size": Vector3(0.085, 0.1, 0.085), "mat": "white", "glass": true}
const PLATE := {"label": "a plate", "size": Vector3(0.22, 0.02, 0.22), "mat": "white", "glass": true}
const SAUCER := {"label": "a saucer", "size": Vector3(0.14, 0.015, 0.14), "mat": "white", "glass": true}
const JAR := {"label": "a jar", "size": Vector3(0.09, 0.13, 0.09), "mat": "glass", "glass": true}
const TUMBLER := {"label": "a tumbler", "size": Vector3(0.07, 0.11, 0.07), "mat": "glass", "glass": true}
const TIN := {"label": "a tin", "size": Vector3(0.09, 0.1, 0.09), "mat": "metal", "glass": false}
const CANDLESTICK := {"label": "a candlestick", "size": Vector3(0.06, 0.16, 0.06), "mat": "brass", "glass": false}
const KITCHEN_THROW := [CUP, MUG, PLATE, SAUCER, JAR, TUMBLER, TIN, CUP, PLATE]
const ROOM_THROW := [TUMBLER, CANDLESTICK, SAUCER, TIN, JAR]


static func _rng(p: Vector3) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d,%d,%d" % [roundi(p.x * 20.0), roundi(p.y * 20.0), roundi(p.z * 20.0)])
	return r


# ------------------------------------------------------------ registering

## Drawers across the front of a solid piece of furniture (a Kenney cabinet
## and the like): `count` stacked, each the width of the piece.
static func drawers_on(n: Node3D, w: float, h: float, d: float, count: int, theme: String, mat := "wood") -> void:
	specs.append({"kind": "drawers", "n": n, "w": w, "h": h, "d": d, "count": count, "theme": theme, "mat": mat})


## A kitchen counter you can open: a row of three drawers over three cupboards.
static func counter(root: Node3D, pos: Vector3, w := 2.4, h := 0.9, d := 0.6) -> Node3D:
	var n := Node3D.new()
	root.add_child(n)
	n.position = pos
	var body := "wood"
	Props.box(n, Vector3(w, 0.04, d), Vector3(0, h - 0.02, 0), Props.mat("counter"))
	Props.collider(n, Vector3(w, 0.04, d), Vector3(0, h - 0.02, 0))
	# the drawer row: a solid face with the drawers set into it
	Props.box(n, Vector3(w - 0.04, 0.2, 0.3), Vector3(0, h - 0.14, -d * 0.5 + 0.17), Props.mat("wood_dark"))
	Props.collider(n, Vector3(w - 0.04, 0.2, 0.3), Vector3(0, h - 0.14, -d * 0.5 + 0.17))
	Props.box(n, Vector3(w - 0.04, 0.2, 0.02), Vector3(0, h - 0.14, d * 0.5 - 0.02), Props.mat(body))
	hollow(n, w, 0.0, h - 0.24, d, 3, [0.36], "kitchen", true)
	specs.append({"kind": "drawers_row", "n": n, "w": w, "y": h - 0.14, "d": d, "xs": [-0.8, 0.8], "theme": "kitchen"})
	return n


## Wall cupboards: a long box hung on the wall with a door for each bay.
static func wall_cupboard(root: Node3D, pos: Vector3, w: float, y0: float, y1: float, d: float, doors: int) -> Node3D:
	var n := Node3D.new()
	root.add_child(n)
	n.position = pos
	hollow(n, w, y0, y1, d, doors, [(y0 + y1) * 0.5], "kitchen", false)
	return n


## An empty carcass (back, ends, partitions, top, bottom, shelves) with a
## door per bay. Local +z is the front; origin on the floor, centred.
static func hollow(n: Node3D, w: float, y0: float, y1: float, d: float, doors: int, shelf_ys: Array, theme: String, block: bool) -> void:
	var dark := Props.mat("wood_dark")
	var t := 0.02
	var hh := y1 - y0
	var cy := (y0 + y1) * 0.5
	Props.box(n, Vector3(w, hh, t), Vector3(0, cy, -d * 0.5 + t * 0.5), dark)
	Props.collider(n, Vector3(w, hh, t), Vector3(0, cy, -d * 0.5 + t * 0.5))
	for i in doors + 1:
		var x := -w * 0.5 + t * 0.5 + (w - t) * i / doors
		Props.box(n, Vector3(t, hh, d), Vector3(x, cy, 0), dark)
		Props.collider(n, Vector3(t, hh, d), Vector3(x, cy, 0))
	for y in [y0 + t * 0.5, y1 - t * 0.5]:
		Props.box(n, Vector3(w, t, d), Vector3(0, y, 0), dark)
		Props.collider(n, Vector3(w, t, d), Vector3(0, y, 0))
	for y in shelf_ys:
		Props.box(n, Vector3(w - 2 * t, t, d - 2 * t), Vector3(0, y, 0), dark)
		Props.collider(n, Vector3(w - 2 * t, t, d - 2 * t), Vector3(0, y, 0))
	if block:
		Props.collider(n, Vector3(w, hh, 0.14), Vector3(0, cy, d * 0.5 - 0.07), LAYER_BLOCK)
	specs.append({"kind": "doors", "n": n, "w": w, "y0": y0, "y1": y1, "d": d, "doors": doors, "shelves": shelf_ys, "theme": theme})


# ------------------------------------------------------------ building

static func build(c: Node, world: Node3D) -> void:
	var todo := specs
	specs = []
	for s in todo:
		if not is_instance_valid(s.n) or not s.n.is_inside_tree():
			continue
		match s.kind:
			"drawers":
				_drawers(world, s)
			"drawers_row":
				_row(world, s)
			"doors":
				_doors(world, s)
	# loose furniture props
	for p in world.get_children():
		match String(p.get_meta("prop", "")):
			"dresser":
				_drawers(world, {"n": p, "w": 1.0, "h": 1.0, "d": 0.48, "count": 3, "theme": "bedroom", "mat": "wood"})
			"phone_table":
				_drawers(world, {"n": p, "w": 0.45, "h": 0.78, "d": 0.45, "count": 1, "theme": "hall", "mat": "wood"})


static func _drawers(world: Node3D, s: Dictionary) -> void:
	var n: Node3D = s.n
	var count: int = s.count
	for k in count:
		var y: float = s.h * (k + 0.5) / count
		var dh := clampf(s.h / count - 0.07, 0.1, 0.22)
		var dw := clampf(s.w - 0.1, 0.3, 0.9)
		var front: Vector3 = n.global_transform * Vector3(0, y, s.d * 0.5)
		var out: Vector3 = n.global_transform.basis.z.normalized()
		var d := PhysDrawer.make(world, front, out, dw, dh, s.d * 0.9, Props.mat("steel" if s.mat == "metal" else s.mat), "a drawer")
		fill_drawer(world, d, s.theme, front)


static func _row(world: Node3D, s: Dictionary) -> void:
	var n: Node3D = s.n
	for x in s.xs:
		var front: Vector3 = n.global_transform * Vector3(x, s.y, s.d * 0.5)
		var d := PhysDrawer.make(world, front, n.global_transform.basis.z.normalized(), 0.6, 0.14, 0.48, Props.mat("wood"), "a drawer")
		fill_drawer(world, d, s.theme, front)


static func _item_at(r: RandomNumberGenerator, d: PhysDrawer, size: Vector3) -> Vector3:
	var hx := maxf(d.w_ * 0.5 - 0.06 - size.x * 0.5, 0.0)
	var z0 := -0.08 - size.z * 0.5
	var z1 := -d.depth + 0.06 + size.z * 0.5
	return Vector3(r.randf_range(-hx, hx), 0.0, r.randf_range(minf(z0, z1), maxf(z0, z1)))


static func _bit(d: PhysDrawer, r: RandomNumberGenerator, size: Vector3, mat: String, at := Vector3(INF, 0, 0)) -> void:
	var n := Node3D.new()
	Props.box(n, size, Vector3(0, size.y * 0.5, 0), Props.mat(mat))
	d.hold(n, _item_at(r, d, size) if at.x == INF else at)
	n.rotation.y = r.randf_range(-0.5, 0.5)


## Fill one drawer. `theme` picks the kind of clutter.
static func fill_drawer(world: Node3D, d: PhysDrawer, theme: String, key_pos: Vector3) -> void:
	var r := _rng(key_pos)
	var kinds: Array
	match theme:
		"kitchen":
			kinds = ["cutlery", "cloth", "stash", "string", "cutlery", "empty", "stash", "tins"]
		"bedroom":
			kinds = ["cloth", "papers", "empty", "cloth", "sewing", "stash", "cloth", "papers"]
		"hall":
			kinds = ["papers", "string", "empty", "stash"]
		_:
			kinds = ["papers", "empty", "stash", "string", "cloth"]
	match kinds[r.randi() % kinds.size()]:
		"cutlery":
			for i in r.randi_range(3, 6):
				_bit(d, r, Vector3(0.2, 0.012, 0.025), "metal")
		"cloth":
			for i in r.randi_range(1, 3):
				_bit(d, r, Vector3(0.28, 0.04 + 0.03 * i, 0.22), ["fabric_red", "sheet", "fabric_blue", "tablecloth"][r.randi() % 4])
		"papers":
			for i in r.randi_range(1, 3):
				_bit(d, r, Vector3(0.2, 0.006 + 0.006 * i, 0.27), "paper")
		"string":
			_bit(d, r, Vector3(0.06, 0.04, 0.06), "card")
			_bit(d, r, Vector3(0.09, 0.02, 0.05), "metal")
			_bit(d, r, Vector3(0.1, 0.03, 0.06), "black")
		"sewing":
			_bit(d, r, Vector3(0.05, 0.05, 0.05), "fabric_red")
			_bit(d, r, Vector3(0.14, 0.01, 0.02), "metal")
			_bit(d, r, Vector3(0.18, 0.03, 0.14), "fabric_green")
		"tins":
			_bit(d, r, Vector3(0.1, 0.05, 0.1), "metal")
			_bit(d, r, Vector3(0.07, 0.04, 0.07), "card")
		"stash":
			var pool: Array = KITCHEN_THROW if theme == "kitchen" else ROOM_THROW
			for i in r.randi_range(1, 2):
				var item: Dictionary = pool[r.randi() % pool.size()]
				var sz: Vector3 = item.size
				var at := _item_at(r, d, sz)
				at.x += (i - 0.5) * 0.12 if i > 0 else 0.0
				DrawerStash.make(d, world, at, item)
			if r.randf() < 0.5:
				_bit(d, r, Vector3(0.18, 0.02, 0.1), "sheet")
		_:
			if r.randf() < 0.3:
				_bit(d, r, Vector3(0.02, 0.012, 0.15), "wood")   # a stray pencil


static func _doors(world: Node3D, s: Dictionary) -> void:
	var n: Node3D = s.n
	var t := 0.02
	var bay: float = (s.w - t) / s.doors - t
	var hh: float = s.y1 - s.y0 - 2.0 * t
	var tf := n.global_transform
	var r := _rng(tf.origin + Vector3(0, s.y0, 0))
	for i in s.doors:
		var x0: float = -s.w * 0.5 + t + (s.w - t) * i / s.doors
		var hinge := tf * Vector3(x0, s.y0 + t, s.d * 0.5 + 0.015)
		var along := tf.basis.x.normalized()
		var dr := PhysDoor.make(world, hinge, along, bay - 0.01, hh - 0.01, -1.0, Props.mat("wood"), 0.0, true)
		dr.label = "the cupboard"
		dr.max_open = 1.9
		_stock(world, n, s, x0, bay, r)


## What's in one bay: on each shelf, a mix of throwables and dull clutter.
static func _stock(world: Node3D, n: Node3D, s: Dictionary, x0: float, bay: float, r: RandomNumberGenerator) -> void:
	var levels: Array = [s.y0 + 0.02] + s.shelves.map(func(y): return y + 0.01)
	levels = levels.slice(0, levels.size())
	for ly: float in levels:
		var top: float = float(s.y1) - 0.03
		# the level's headroom: up to the next shelf or the top
		var room: float = top - ly
		for sh: float in s.shelves:
			if sh > ly:
				room = minf(room, sh - ly)
		if room < 0.14:
			continue
		var roll := r.randf()
		var xm := x0 + bay * 0.5
		if roll < 0.45:
			# crockery and the like: real things you can throw
			var pool: Array = KITCHEN_THROW
			for i in r.randi_range(1, 3):
				var item: Dictionary = pool[r.randi() % pool.size()]
				var sz: Vector3 = item.size
				if sz.y + 0.02 > room:
					continue
				var lx := xm + r.randf_range(-bay * 0.5 + 0.1, bay * 0.5 - 0.1)
				var lz := r.randf_range(-s.d * 0.5 + 0.1, s.d * 0.5 - 0.12)
				var wp: Vector3 = n.global_transform * Vector3(lx, ly + sz.y * 0.5 + 0.004, lz)
				Carry.make(world, wp, item.label, sz, Props.mat(item.mat), bool(item.glass), "cyl")
		elif roll < 0.7:
			# folded cloths or a stack of papers
			var mat: String = ["fabric_blue", "sheet", "fabric_red", "paper"][r.randi() % 4]
			var hgt := minf(0.07 + r.randf() * 0.08, room - 0.03)
			var b := Props.box(n, Vector3(0.3, hgt, 0.22), Vector3(xm + r.randf_range(-0.1, 0.1), ly + hgt * 0.5, r.randf_range(-0.05, 0.05)), Props.mat(mat))
			b.rotation.y = r.randf_range(-0.3, 0.3)
		elif roll < 0.85:
			# a pot or a tin sitting there (visual: too heavy to bother with)
			var rad := 0.1
			Props.cyl(n, rad, rad, minf(0.14, room - 0.03), Vector3(xm, ly + minf(0.14, room - 0.03) * 0.5, r.randf_range(-0.05, 0.05)), Props.mat("pot" if r.randf() < 0.5 else "metal"), 10)
		# else: empty
