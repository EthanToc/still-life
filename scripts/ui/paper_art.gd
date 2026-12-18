class_name PaperArt
## Real paper for the menus and the notes: sheets drawn by shaders/paper.gdshader
## (fibres, yellowing, foxing, rules, folds, rings, torn edges) with a soft
## shadow, a little tilt and sometimes tape, and the fonts that go on them
## (art/fonts: typewriter, handwriting, scrawl). STYLES are the kinds of paper;
## NOTE_LOOK says which paper, hand and ink each note in the game is on.

const INK := Color(0.12, 0.1, 0.09)
const PENCIL := Color(0.27, 0.27, 0.28)
const BLUE_INK := Color(0.12, 0.16, 0.36)
const CARBON := Color(0.22, 0.26, 0.48)

## Kinds of paper: shader settings.
const STYLES := {
	"bond":     {"base": Color(0.88, 0.86, 0.79), "age": 0.45, "foxing": 0.5},
	"card":     {"base": Color(0.9, 0.88, 0.8), "age": 0.35, "foxing": 0.3, "rule": 7.0, "rule_top": 22.0, "fibre": 0.6},
	"letter":   {"base": Color(0.87, 0.84, 0.74), "age": 0.6, "foxing": 0.7, "folds_y": 2.0},
	"journal":  {"base": Color(0.86, 0.82, 0.7), "age": 0.4, "foxing": 0.3, "rule": 9.0, "rule_top": 22.0, "margin": 20.0},
	"notebook": {"base": Color(0.9, 0.88, 0.8), "age": 0.45, "foxing": 0.4, "rule": 9.0, "rule_top": 20.0, "margin": 18.0, "folds_x": 1.0},
	"graph":    {"base": Color(0.88, 0.88, 0.82), "age": 0.55, "foxing": 0.6, "grid": 6.0, "folds_x": 1.0, "folds_y": 1.0},
	"ledger":   {"base": Color(0.84, 0.82, 0.7), "age": 0.65, "foxing": 0.8, "rule": 9.0, "rule_top": 18.0, "margin": 30.0,
		"rule_col": Color(0.55, 0.42, 0.38, 0.5)},
	"postcard": {"base": Color(0.9, 0.87, 0.78), "age": 0.5, "foxing": 0.4, "fibre": 0.7},
	"carbon":   {"base": Color(0.9, 0.9, 0.87), "age": 0.3, "foxing": 0.2, "fibre": 1.4, "folds_y": 2.0},
	"slip":     {"base": Color(0.84, 0.86, 0.79), "age": 0.5, "foxing": 0.5, "torn": 1.0},
	"polaroid": {"base": Color(0.93, 0.92, 0.88), "age": 0.25, "foxing": 0.15, "fibre": 0.3},
	"rag":      {"base": Color(0.8, 0.76, 0.64), "age": 0.8, "foxing": 1.0, "ring": 1.0},
}

## Each note: paper, hand (typed / hand / scrawl / pencil), size, tilt, tape.
const NOTE_LOOK := {
	"postcard":    {"paper": "postcard", "hand": "hand", "w": 220, "h": 140, "tilt": -2.0, "stamp": true},
	"fridge":      {"paper": "card", "hand": "typed", "w": 210, "h": 150, "tilt": 1.2, "tape": true},
	"polaroid_1":  {"paper": "polaroid", "hand": "scrawl", "w": 130, "h": 150, "tilt": -3.0, "photo": true},
	"envelopes":   {"paper": "slip", "hand": "typed", "w": 220, "h": 130, "tilt": 0.8},
	"stubs":       {"paper": "ledger", "hand": "typed", "w": 220, "h": 130, "tilt": -1.0},
	"sketch":      {"paper": "graph", "hand": "pencil", "w": 220, "h": 150, "tilt": 1.5},
	"casey_bag":   {"paper": "slip", "hand": "typed", "w": 220, "h": 150, "tilt": -1.0},
	"casey_brick": {"paper": "notebook", "hand": "hand", "w": 200, "h": 150, "tilt": 2.0},
	"glovebox":    {"paper": "card", "hand": "scrawl", "w": 210, "h": 140, "tilt": -1.5},
	"inventory":   {"paper": "ledger", "hand": "hand", "w": 250, "h": 150, "tilt": 0.6},
	"casey_notes": {"paper": "notebook", "hand": "hand", "w": 260, "h": 172, "tilt": -0.8},
	"sitter_1987": {"paper": "letter", "hand": "hand", "w": 230, "h": 162, "tilt": 1.0},
	"album_1966":  {"paper": "rag", "hand": "hand", "w": 240, "h": 158, "tilt": -0.6},
	"wiring":      {"paper": "graph", "hand": "pencil", "w": 250, "h": 160, "tilt": 0.8},
	"carbon":      {"paper": "carbon", "hand": "carbon", "w": 250, "h": 164, "tilt": -0.5},
	"farm_map":    {"paper": "graph", "hand": "pencil", "w": 230, "h": 160, "tilt": 1.0},
	"money_note":  {"paper": "slip", "hand": "hand", "w": 220, "h": 140, "tilt": -1.2},
	"casey_tin":   {"paper": "rag", "hand": "typed", "w": 220, "h": 140, "tilt": 1.0},
}

static var _fonts := {}
static var _shader: Shader


static func font(kind: String) -> Font:
	if not _fonts.has(kind):
		var path: String = {"typed": "res://art/fonts/SpecialElite-Regular.ttf",
			"clean": "res://art/fonts/CourierPrime-Regular.ttf",
			"hand": "res://art/fonts/Caveat.ttf",
			"scrawl": "res://art/fonts/ReenieBeanie.ttf"}.get(kind, "res://art/fonts/SpecialElite-Regular.ttf")
		var f: FontFile = load(path)
		_fonts[kind] = f
	return _fonts[kind]


## The hand a note is written in: font, size (in game pixels) and ink.
static func hand(kind: String) -> Dictionary:
	match kind:
		"hand":
			return {"font": font("hand"), "size": 11, "ink": BLUE_INK, "spacing": -3}
		"scrawl":
			return {"font": font("scrawl"), "size": 13, "ink": INK, "spacing": -4}
		"pencil":
			return {"font": font("hand"), "size": 11, "ink": PENCIL, "spacing": -3}
		"carbon":
			return {"font": font("typed"), "size": 7, "ink": CARBON, "spacing": -1}
		_:
			return {"font": font("typed"), "size": 7, "ink": INK, "spacing": -1}


## A sheet of paper of `style`, `size` big, centred on `centre`, tilted
## `tilt` degrees, with its shadow. Returns the sheet (put text on it).
static func sheet(parent: Node, style: String, size: Vector2, centre: Vector2, tilt := 0.0,
		tape := false, seed := 1.0) -> ColorRect:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size = size
	holder.position = centre - size * 0.5
	holder.pivot_offset = size * 0.5
	holder.rotation_degrees = tilt
	parent.add_child(holder)
	# a soft shadow: a few widening, fainter rects
	for i in 4:
		var sh := ColorRect.new()
		var g := float(i + 1)
		sh.color = Color(0, 0, 0, 0.16 - i * 0.03)
		sh.position = Vector2(1.5, 2.5) - Vector2(g, g) * 0.6
		sh.size = size + Vector2(g, g) * 1.2
		sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(sh)
	var p := ColorRect.new()
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.material = material(style, size, seed)
	holder.add_child(p)
	if tape:
		for x in [size.x * 0.18, size.x * 0.82]:
			var t := ColorRect.new()
			t.color = Color(0.93, 0.9, 0.72, 0.55)
			t.size = Vector2(26, 9)
			t.pivot_offset = t.size * 0.5
			t.position = Vector2(x, 0) - t.size * 0.5
			t.rotation_degrees = -8.0 if x < size.x * 0.5 else 7.0
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(t)
	return p


static func material(style: String, size: Vector2, seed := 1.0) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://shaders/paper.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("seed", seed)
	var st: Dictionary = STYLES.get(style, STYLES.bond)
	for k in st:
		m.set_shader_parameter(k, st[k])
	return m


## Text on paper, in a hand: wraps to the width, shrinks a little until it
## fits the height. Returns the label.
static func write(on: Control, text: String, hand_kind: String, pos: Vector2, size: Vector2,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var h := hand(hand_kind)
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = size
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", h.font)
	l.add_theme_color_override("font_color", h.ink)
	l.add_theme_constant_override("line_spacing", h.spacing)
	var fs: int = h.size
	var f: Font = h.font
	while fs > 5 and f.get_multiline_string_size(text, align, size.x, fs, -1,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y \
			+ (text.count("\n") + 4) * h.spacing > size.y:
		fs -= 1
	l.add_theme_font_size_override("font_size", fs)
	on.add_child(l)
	# set the width after it's in: a Label sized before then can come out
	# one long line
	l.custom_minimum_size = Vector2(size.x, 0)
	l.size = size
	return l


## Casey's journal lying open: a worn leather cover, a stack of page edges,
## two ruled pages and the shade of the gutter. Returns [left, right] pages
## (each 146 x 158, put things on them).
static func journal(parent: Node, centre := Vector2(160, 90)) -> Array:
	var book := Control.new()
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book.size = Vector2(304, 170)
	book.position = centre - book.size * 0.5
	book.pivot_offset = book.size * 0.5
	book.rotation_degrees = -0.6
	parent.add_child(book)
	for i in 4:
		var sh := ColorRect.new()
		var g := float(i + 1)
		sh.color = Color(0, 0, 0, 0.2 - i * 0.04)
		sh.position = Vector2(2, 3) - Vector2(g, g) * 0.8
		sh.size = book.size + Vector2(g, g) * 1.6
		sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		book.add_child(sh)
	var cover := ColorRect.new()
	cover.size = book.size
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cm := material("bond", book.size, 4.0)
	cm.set_shader_parameter("base", Color(0.24, 0.15, 0.1))
	cm.set_shader_parameter("fibre", 2.5)
	cm.set_shader_parameter("age", 0.9)
	cm.set_shader_parameter("foxing", 0.0)
	cover.material = cm
	book.add_child(cover)
	# page edges peeking out under each page
	for side in [0, 1]:
		for k in 3:
			var e := ColorRect.new()
			e.color = Color(0.78, 0.74, 0.62).darkened(0.08 * k)
			e.size = Vector2(146, 158)
			e.position = Vector2(6 + side * 146 + (1 - side * 2) * -k * 0.8, 6 + k * 0.9)
			e.mouse_filter = Control.MOUSE_FILTER_IGNORE
			book.add_child(e)
	var pages := []
	for side in [0, 1]:
		var p := ColorRect.new()
		p.size = Vector2(146, 158)
		p.position = Vector2(6 + side * 146, 5)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := material("journal", p.size, 11.0 + side)
		m.set_shader_parameter("spine", -1.0 if side == 0 else 1.0)
		m.set_shader_parameter("margin", 0.0 if side == 0 else 16.0)
		p.material = m
		book.add_child(p)
		pages.append(p)
	return pages
