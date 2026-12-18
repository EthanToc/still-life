extends Node
## Dev only (headless is fine): crawl from the crawlspace into the root cellar
## through the gap and report where you end up, and then again going up.
## `godot --headless -- --crawlexit`
var c: Node


func _ready() -> void:
	c = get_parent()
	_run()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _run() -> void:
	await get_tree().create_timer(4.0).timeout
	var p: Player = c.player
	c.ui.title_card("", "", 0.01)
	p.enabled = true
	var op = c.get_node_or_null("Opening")
	if op != null:
		op._finish(false)
	await _frames(30)
	var fy: float = c.info.crawl.y + 0.05
	p.global_position = Vector3(Farm.ROOT_GAP_X, fy, -11.4)
	p.set_crawl(true)
	await _frames(20)
	print("CRAWLEXIT start ", p.global_position)
	c._squeeze_through(false)
	for i in 6:
		await get_tree().create_timer(0.5).timeout
		print("CRAWLEXIT t=", (i + 1) * 0.5, " pos=", p.global_position, " crawling=", p.crawling, " floor=", p.is_on_floor(), " enabled=", p.enabled)
	await get_tree().create_timer(1.5).timeout
	print("CRAWLEXIT after ", p.global_position, " floor=", p.is_on_floor(), " cellar_y=", Farm.CELLAR)
	# walking into the gap crawling must stop at the wall, not drop you through
	p.global_position = Vector3(Farm.ROOT_GAP_X, fy, -11.5)
	p.set_crawl(true)
	p.velocity = Vector3.ZERO
	await _frames(10)
	for i in 60:
		p.velocity = Vector3(0, 0, -1.2)
		await get_tree().physics_frame
	print("CRAWLEXIT pushed into the gap: ", p.global_position, " crawling=", p.crawling)
	p.global_position = Vector3(Farm.ROOT_GAP_X, fy, -11.5)
	c._squeeze_through(true)
	await get_tree().create_timer(3.0).timeout
	print("CRAWLEXIT up ", p.global_position, " crawling=", p.crawling)
	# trapdoor by hand: pull it up, let it stay, push it shut
	var lid: HatchLid = null
	for n in Grabbable.all:
		if n is HatchLid and n.which == "dining":
			lid = n
	p.global_position = Vector3(1.5, 0.05, -6.0)
	await _frames(5)
	print("CRAWLEXIT lid found ", lid != null, " open=", c.flags.get("open_hatch_dining", false))
	lid.grab(Vector3.ZERO, p.camera)
	for i in 90:
		var toward: Vector3 = p.global_position - lid.hand_point()
		toward.y = 0.0
		lid.drag(toward.normalized() * 0.02, p.camera)
		await get_tree().physics_frame
	lid.release()
	await get_tree().create_timer(1.0).timeout
	print("CRAWLEXIT lid up angle=", lid.angle, " open=", c.flags.get("open_hatch_dining", false), " node=", c.info.hatches.dining.node.rotation.z)
	lid.grab(Vector3.ZERO, p.camera)
	for i in 120:
		var toward2: Vector3 = p.global_position - lid.hand_point()
		toward2.y = 0.0
		lid.drag(-toward2.normalized() * 0.02, p.camera)
		await get_tree().physics_frame
	lid.release()
	await get_tree().create_timer(1.0).timeout
	print("CRAWLEXIT lid down angle=", lid.angle, " open=", c.flags.get("open_hatch_dining", false), " node=", c.info.hatches.dining.node.rotation.z)
	# lifted a little then let go: it drops shut
	lid.grab(Vector3.ZERO, p.camera)
	for i in 20:
		var t3: Vector3 = p.global_position - lid.hand_point()
		t3.y = 0.0
		lid.drag(t3.normalized() * 0.02, p.camera)
		await get_tree().physics_frame
	lid.release()
	await get_tree().create_timer(1.5).timeout
	print("CRAWLEXIT lid dropped angle=", lid.angle, " open=", c.flags.get("open_hatch_dining", false))
	# the east stem-wall hole: crawl into it, then go through by the squeeze
	p.global_position = Vector3(Farm.CRAWL[2] - 0.7, fy, Farm.HOLE_Z)
	p.set_crawl(true)
	await _frames(10)
	for i in 80:
		p.velocity = Vector3(1.2, 0, 0)
		await get_tree().physics_frame
	print("CRAWLEXIT pushed into the east hole: ", p.global_position, " crawling=", p.crawling)
	p.global_position = Vector3(Farm.CRAWL[2] - 0.7, fy, Farm.HOLE_Z)
	c._squeeze_east(false)
	await get_tree().create_timer(2.5).timeout
	print("CRAWLEXIT east out ", p.global_position, " crawling=", p.crawling, " floor=", p.is_on_floor())
	c._squeeze_east(true)
	await get_tree().create_timer(3.0).timeout
	print("CRAWLEXIT east back ", p.global_position, " crawling=", p.crawling)
	get_tree().quit()
