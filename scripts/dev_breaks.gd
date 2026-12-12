extends Node
## Dev only. `-- --ch1breaks` probes chapter 1 for sequence breaks and
## softlocks, printing PASS/FAIL per case, then quits. Companion to dev_chain.

var c: Node
var s: Ch1Story
var fails := 0


func _ready() -> void:
	c = get_parent()
	await get_tree().create_timer(5.0).timeout
	s = c.story
	await _run()
	print("RESULT: %d failed" % fails)
	get_tree().quit()


func ok(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if not cond:
		fails += 1


func _at(pos: Vector3, look: Vector3) -> void:
	var p: Player = c.player
	p.global_position = pos
	p.velocity = Vector3.ZERO
	var to := look - (pos + Vector3(0, 1.6, 0))
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	for i in 3:
		await get_tree().physics_frame


func _focus_id() -> String:
	c._find_focus()
	return "" if c.focus == null else String(c.focus.id)


func _run() -> void:
	c.player.drain = 0.0
	if c.hunt != null:
		c.hunt.god = true
	# the crawlspace's grille must not be knocked out from the crawl side
	var wall_x: float = Farm.CRAWL[2]
	c.player.set_crawl(true)
	var bad := []
	for dx in [0.2, 0.4, 0.7, 1.0, 1.4]:
		for dz in [-0.3, 0.0, 0.3]:
			for lookdy in [-0.3, 0.0, 0.3]:
				await _at(Vector3(wall_x - dx, Farm.CRAWL_Y + 0.05, Farm.HOLE_Z + dz), Vector3(wall_x + 0.3, Farm.CRAWL_Y + 0.5 + lookdy, Farm.HOLE_Z))
				var id := _focus_id()
				if id == "crawl_hole":
					bad.append([dx, dz, lookdy])
	print("  crawl-side spots that offered the cellar-side gap: ", bad.size(), " ", bad.slice(0, 4))
	ok(bad.is_empty(), "from the crawlspace you can't reach the cellar-side grille knock-out")
	c.player.set_crawl(false)
	# the coal room is open from the barn tunnel / back stair, and it backs
	# onto the cellar's north wall: nothing of the cellar's is usable through it
	var thru := []
	for sx in [2.0, 3.0, 4.0, 4.6]:
		for sz in [-12.4, -12.8, -13.4]:
			var tgt: Vector3 = Vector3(sx, Farm.CELLAR + 1.3, -11.7)
			await _at(Vector3(sx, Farm.CELLAR + 0.05, sz), tgt)
			var id2 := _focus_id()
			if id2 in ["generator", "panel", "breaker", "farm_map"]:
				thru.append([sx, sz, id2])
	print("  coal-room spots that reach the cellar's things through the wall: ", thru.size(), " ", thru.slice(0, 4))
	ok(thru.is_empty(), "nothing in the cellar can be used through its north wall")
	# positive controls: the right side still works
	await _at(Vector3(-0.6, Farm.CELLAR + 0.05, Farm.HOLE_Z), Vector3(Farm.CRAWL[2] - 0.1, Farm.CELLAR + 1.5, Farm.HOLE_Z))
	ok(_focus_id() == "crawl_hole", "from the cellar the gap is there to use")
	await _at(Vector3(4.4, Farm.CELLAR + 0.05, -10.6), Vector3(4.4, Farm.CELLAR + 1.4, -11.7))
	ok(_focus_id() == "panel", "from inside the cellar the panel is there to use")
	# the hall clock's gear has one home: Walt's study desk
	var gears := 0
	for g in Grabbable.all:
		if g is Pickup and (g.label == "the brass crank" or g.label == "a brass gear"):
			gears += 1
	ok(gears == 1, "one gear for the hall clock (found %d)" % gears)
	await _checkpoints()
	await _car_matrix()


## Checkpoints: the count of solved marks must never fall when something is
## spent, or the next puzzle's checkpoint is swallowed.
func _checkpoints() -> void:
	var sp: SavePoints = c.save_points
	c.items = c.items.filter(func(it): return it.id != "fuel_can" and it.id != "spark_plug" and it.id != "breaker_handle")
	c.flags.erase("fueled")
	c.flags.erase("plugged")
	c.flags.erase("handle_fitted")
	var n0 := sp._count_marks()
	c._give("fuel_can", "Fuel can", "item")
	var n1 := sp._count_marks()
	c.items = c.items.filter(func(it): return it.id != "fuel_can")
	c.flags.fueled = true
	var n2 := sp._count_marks()
	ok(n1 == n0 + 1 and n2 == n1, "pouring the petrol in doesn't lower the checkpoint count")
	c._give("spark_plug", "Spark plug", "item")
	c.items = c.items.filter(func(it): return it.id != "spark_plug")
	c.flags.plugged = true
	c._give("breaker_handle", "Switch handle", "item")
	c.items = c.items.filter(func(it): return it.id != "breaker_handle")
	c.flags.handle_fitted = true
	ok(sp._count_marks() == n0 + 3, "plug and handle count the same way (%d)" % (sp._count_marks() - n0))
	for k in ["fueled", "plugged", "handle_fitted"]:
		c.flags.erase(k)


## The car as the alternative way out must never eat what the generator
## needs, nor leave you worse off.
func _car_matrix() -> void:
	var f: Dictionary = c.flags
	f.gate_closed = true
	f.erase("car_tried")
	c.items = c.items.filter(func(it): return it.id != "fuel_can" and it.id != "spark_plug")
	c.player.global_position = c.info.car.node.global_position + Vector3(1.5, 0, 0)
	s._car()
	ok(f.get("ending", "") == "" and not c.has("fuel_can"), "empty-handed: the car is dead and nothing changes")
	c._give("fuel_can", "Fuel can", "item")
	s._car()
	s._car()
	ok(f.get("ending", "") == "" and c.has("fuel_can"), "fuel only: dead, and the petrol stays in your pocket")
	# the generator took the petrol; the plug is in a pocket
	c.items = c.items.filter(func(it): return it.id != "fuel_can")
	f.fueled = true
	c._give("spark_plug", "Spark plug", "item")
	s._car()
	s._car()
	ok(f.get("ending", "") == "" and c.has("spark_plug"), "petrol in the generator: the car stays dead and keeps nobody's plug")
	f.erase("fueled")
	# both in pockets, one E is only an ask; the second E is the way out
	c._give("fuel_can", "Fuel can", "item")
	s._car()
	ok(f.get("ending", "") == "" and c.has("fuel_can") and c.has("spark_plug"), "both parts: the first E only asks")
	c.hunt.god = false
	s._car()
	ok(f.get("ending", "") == "car" and not c.has("fuel_can"), "the second E drives out")
	if c.hunt != null:
		ok(c.hunt.state != FarmHunt.PLAYING, "once you're driving out the creature can't pull you back to a save")

