extends Node
## Dev only. `-- --ch1chain` plays chapter 1's whole puzzle chain by script
## (standing where you'd stand, using what you'd use, in order, wrong turns
## included) and prints PASS/FAIL for every step, then quits.
## `-- --ch1reveal --out=DIR` films the floor-lamp reveal from the player's
## eyes: wind the clock, the chime, turn round, catch it, it bolts.

var c: Node
var s: Ch1Story
var out := "/tmp/reveal"
var fails := 0
var frame := 0


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if "--introfilm" in OS.get_cmdline_user_args():
		DirAccess.make_dir_recursive_absolute(out)
		if "--introslow" in OS.get_cmdline_user_args():
			for i in 60:
				await _snap(0.5)
		for i in (30 * 32 if not "--introshort" in OS.get_cmdline_user_args() and not "--introslow" in OS.get_cmdline_user_args() else (30 * 4 if not "--introslow" in OS.get_cmdline_user_args() else 0)):
			await _snap(1.0 / 30.0)
		get_tree().quit()
		return
	await get_tree().create_timer(5.0).timeout
	s = c.story
	if "--ch1glimpse" in OS.get_cmdline_user_args():
		await _glimpse_film()
	elif "--ch1yard" in OS.get_cmdline_user_args():
		await _yard()
	elif "--ch1calm" in OS.get_cmdline_user_args():
		await _calm()
	elif "--crashstills" in OS.get_cmdline_user_args():
		await _crash_stills()
	elif "--ch1reveal" in OS.get_cmdline_user_args():
		await _reveal()
	else:
		await _chain()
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


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


## Close the paper if one is up (E), and run what it chains to.
func _put_down() -> void:
	for i in 3:
		if c.ui.reading:
			c._interact()
			await get_tree().process_frame


func _use(id: String) -> void:
	# what the player would do: take the right thing out of a pocket first
	for it in c.NEEDS.get(id, []):
		if c.has(it) and c._wants(id, it):
			c.equip(it)
			break
	c._use(id)
	await get_tree().process_frame
	await _put_down()


func _shot(name: String) -> void:
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("%s_%s.png" % [out, name])


## The quiet opening in real time: lights off, switches, then the startle,
## the gate and the power cut in order.
func _calm() -> void:
	var f: Dictionary = c.flags
	await _at(Vector3(0, 0.05, -2.0), Vector3(0, 1.0, -6.0))
	await _wait(0.5)
	ok(not f.get("startled", false) and not f.get("gate_closed", false), "nothing has happened yet")
	for sw in s.calm.switches:
		c._use(sw.id)
	ok(s.calm.lit_count() == s.calm.switches.size(), "every switch lights its room (%d)" % s.calm.switches.size())
	if c.hunt != null:
		var rooms_lit: Array = c.hunt.lit_rooms()
		ok(rooms_lit.size() >= 4 and rooms_lit.all(func(r): return r.has("switch")), "the creature can see which rooms are lit (%d)" % rooms_lit.size())
		c.hunt.cut_room_light(rooms_lit[0])
		ok(s.calm.lit_count() < s.calm.switches.size(), "and it can switch a room off")
		for sw2 in s.calm.switches:
			if not c.flags["lit"].has(sw2.light):
				c._use(sw2.id)
	c.player.global_position = Vector3(0, 0.05, -2.0)
	s.calm.f["lit"] = []
	s.calm.apply()
	ok(c.info.lights.all(func(l): return not l.node.visible), "with nothing switched on, every house light is off")
	ok(c.info.yard_lights.all(func(l): return not l.node.visible), "and so are the yard lights")
	ok(c.night > 0.99, "it is full night from the first frame")
	for sw in s.calm.switches:
		c._use(sw.id)
	ok(c.get_tree().get_nodes_in_group("calm_gated").size() >= 3, "the chain's hand-found things are set aside (%d)" % c.get_tree().get_nodes_in_group("calm_gated").size())
	ok(c.info.inter.any(func(it): return it.id == "hall_sketch") and c.info.inter.any(func(it): return it.id == "casey_arrow"), "the early finds exist: pencilled plan, Casey's arrow")
	ok(s._feed_led != null, "the generator's feed runs to a lamp over the steel door")
	ok(s.get_children().any(func(n): return n is Ch1Watcher and (n.glow != null or n._gone)), "the approach watcher found its window")
	ok(s._safe.code[0] == -1, "the safe reads no code before the startle")
	c._use("garage_door")
	ok(not f.get("garage_open", false) and not f.get("open_garage", false), "locked doors stay shut before the startle")
	s.startle()
	await _wait(0.3)
	await _shot("fakeout")
	await _wait(2.2)
	ok(c.get_tree().get_nodes_in_group("calm_gated").is_empty(), "the startle brings them back")
	ok(s._safe.code == [4, 7, 1, 9], "and the safe takes its code")
	ok(f.get("startled", false) and not f.get("power_cut", false), "the storm startles you first")
	await _wait(2.5)
	ok(f.get("gate_closed", false) and not f.get("power_cut", false), "then the gate shuts")
	await _wait(6.0)
	ok(f.get("power_cut", false), "then the power goes")
	ok(not s.blocked("chairs"), "puzzle things come alive after the startle")
	# a save and load keeps the switches
	print("DONE fails=", fails)


## Stills of the outdoor models: hedges, yard trees, the drive.
func _yard() -> void:
	c.flags.startled = true
	c.flags.gate_closed = true
	c.night = 0.9
	c.player.light_on = true
	c.player.battery = 1.0
	c.player.drain = 0.0
	var views := [["hedge", Vector3(-12, 0.05, 8), Vector3(-17, 2.0, 13)], ["tree", Vector3(-5, 0.05, 6), Vector3(-12, 3.0, 9)], ["crown", Vector3(-8, 0.05, 5), Vector3(-12, 6.5, 9)],
		["drive", Vector3(0, 0.05, 13), Vector3(0, 1.5, 0)], ["hedge2", Vector3(10, 0.05, 8), Vector3(22, 2.0, 0)]]
	for v in views:
		await _at(v[1], v[2])
		await _wait(0.6)
		await _shot(v[0])
	print("DONE")


func _chain() -> void:
	var f: Dictionary = c.flags
	c.player.drain = 0.0
	c.player.battery = 1.0
	c.player.light_on = true
	# arrival
	await _at(Vector3(0, 0.05, 2.0), Vector3(0, 1.0, -3.0))
	await _wait(0.5)
	ok(not f.get("gate_closed", false), "the gate stays open while you arrive")
	ok(not c.info.lights[0].node.visible, "the house lights start off")
	ok(s.blocked("chairs") and s.blocked("bureau") and s.blocked("generator"), "puzzle things are inert before the startle")
	# the wall switches work and light the room
	var sw0: Dictionary = s.calm.switches[0]
	c._use(sw0.id)
	ok(c.info.lights[sw0.light].node.visible, "a wall switch turns its light on")
	c._use(sw0.id)
	ok(not c.info.lights[sw0.light].node.visible, "and off again")
	ok(s.calm.switches.size() >= 7, "every ground room has a switch (%d)" % s.calm.switches.size())
	# (the timed startle has its own run: `-- --ch1calm`)
	f.startled = true
	s.unlock_safe()
	c._close_gate()
	await _wait(1.3)
	var to_gate: Vector3 = c.info.gate_pos - c.player.camera.global_position
	ok(c.player.forward().dot(to_gate.normalized()) > 0.9 or c._indoors(), "your view is eased round to the closing gate (outdoors only)")
	print("  goal: ", s.goal())
	await _use("chairs")
	ok(c.ui.message.text.contains("Seven"), "seven chairs before the power cut")
	# sequence breaks closed (walkthrough audit): the clock won't take the
	# crank before the cut; the crawlspace gap is grilled from below
	await _use("clock")
	ok(not c.has("cellar_key"), "before the power cut: no key lying about")
	ok(s._grille != null and not f.get("grille_out", false), "a grille blocks the crawlspace gap into the cellar")
	await _use("crawl_grille")
	ok(s._grille != null, "it won't budge from the crawlspace side")
	await _use("bureau")
	await _wait(2.5)
	ok(f.get("power_cut", false), "the power dies at the bureau")
	print("  goal: ", s.goal())
	# upstairs: the lamp is placed, Casey's desk
	await _at(Vector3(-3.0, Farm.UP + 0.05, -1.6), Vector3(-3.0, Farm.UP + 0.8, -0.5))
	await _wait(0.3)
	ok(not f.get("lamp_placed", false), "no second lamp yet: it waits for the phone call")
	await _use("casey_desk")
	ok(c.has("polaroid_gh") and c.has("casey_notes"), "Casey's desk: notebook pages and the greenhouse Polaroid")
	await _use("sitter_letter")
	ok(c.has("sitter_1987"), "the 1987 sitter's letter")
	# back down: the phone rings
	await _at(Vector3(0.0, 0.05, -9.0), Vector3(0.8, 0.9, -10.0))
	await _wait(6.5)
	ok(s._ring.playing, "back downstairs, the dead phone rings")
	print("  goal: ", s.goal())
	await _use("phone")
	ok(f.get("phone_answered", false), "answered: ticking down the line")
	await _wait(0.3)
	ok(f.get("lamp_placed", false) and s.reveal != null, "after the call a second tall lamp stands in the hall")
	print("  goal: ", s.goal())
	await _use("chairs")
	ok(c.ui.message.text.contains("Eight"), "eight chairs after the power cut")
	await _use("clock")
	ok(not c.has("cellar_key"), "the clock holds nothing: the key isn't behind its glass")
	c._take("coat_hall")
	ok(c.has("cellar_key") and f.get("key_taken", false), "the cellar key, from the coat pocket Casey left in the hall")
	await _at(Vector3(0.0, 0.05, -2.0), Vector3(-0.8, 1.2, -3.9))
	await _wait(0.5)
	ok(s.reveal != null and s.reveal.started(), "with the key in your pocket, the hall lamp starts to come apart as you pass through")
	print("  goal: ", s.goal())
	# some time later a light comes on in the sitting room
	ok(s._light_t > 60.0, "the light waits a few minutes after the power cut")
	s._light_t = 0.5
	await _at(Vector3(0.0, 0.05, -8.0), Vector3(0.8, 1.2, -10.0))
	await _wait(1.5)
	ok(f.get("light_on", false) and s.light != null, "a light comes on in the sitting room")
	await _at(Vector3(6.0, 0.05, 6.0), Vector3(5.4, 1.2, -2.95))
	await _wait(0.5)
	await _shot("light_outside")
	ok(not f.get("reveal_done", false), "from outside it does nothing: it waits for you to walk in")
	if c.hunt != null:
		c.hunt.god = true   # the rest of the test teleports about
	await _at(Vector3(2.0, 0.05, -2.4), Vector3(5.4, 1.2, -2.95))
	await _wait(1.0)
	await _shot("light_unfold")
	await _wait(2.0)
	await _shot("light_up")
	await _wait(2.0)
	ok(f.get("reveal_done", false) and s.light == null, "walk in: it stands up, turns to you, and the real creature takes over")
	if c.hunt != null:
		print("  mimic state: ", c.hunt.mimics[0].state if not c.hunt.mimics.is_empty() else -1)
		ok(not c.hunt.mimics.is_empty() and not c.hunt.mimics[0].bt_is_chasing() and c.hunt.mimics[0].state != Mimic.State.HIDING, "it goes looking for you: no automatic chase")
	# cellar
	await _use("cellar_door")
	await _at(Vector3(2.0, Farm.CELLAR + 0.05, -9.2), Vector3(2.0, Farm.CELLAR + 0.6, -10.6))
	await _use("generator")
	ok(f.get("saw_gen", false), "the generator: dry, no spark plug")
	print("  goal: ", s.goal())
	await _use("steel_door")
	ok(not f.get("steel_open", false), "the steel door is shut")
	# the nail beside the generator, the shut garage, the chained barn
	await _at(Vector3(-2.8, Farm.UP + 0.05, -7.4), Vector3(-1.8, Farm.UP + 1.0, -7.35))
	ok(s._safe != null and not s._safe.open, "a lockbox on Orla's dresser")
	c._take("money_note")
	ok(c.has("money_note"), "Orla's note about the money box")
	c.ui.reading = false; c.player.enabled = true
	await _use("calendar")
	s._safe.set_digits([1, 2, 3, 4])
	ok(not c.has("garage_key"), "a wrong code leaves the lockbox shut")
	var bats: int = c.batteries
	s._safe.set_digits([4, 7, 1, 9])
	ok(c.batteries == bats + 2, "the lockbox gives two batteries")
	ok(c.has("garage_key"), "the garage key")
	print("  goal: ", s.goal())
	await _at(Vector3(8.6, 0.05, -5.0), Vector3(10.0, 1.2, -5.0))
	c.equip("")
	c._use("garage_door")
	await get_tree().process_frame
	ok(not f.get("open_garage", false), "the garage key in a pocket: the door stays shut")
	await _use("garage_door")
	ok(f.get("open_garage", false), "the key in hand opens the garage")
	c.equip("")
	c._use("rollup_door")
	await get_tree().process_frame
	ok(not f.get("open_rollup", false), "the car door is chained: no cutters yet")
	await _wait(6.0)
	# garage: bolt cutters and the plug (the pegboard is behind the shut door)
	await _use("pegboard")
	ok(c.ui.message.text.contains("PLUGS") and c.has("bolt_cutters"), "pegboard: bolt cutters, chalk says plugs")
	await _use("rollup_door")
	ok(f.get("open_rollup", false) and c.has("bolt_cutters"), "cutters cut the car door's chain and are kept")
	await _wait(3.0)
	ok(c.info.garage_drawers[1].label.contains("drill"), "the drill drawer is labelled")
	c._take("spark_plug")
	ok(c.has("spark_plug"), "the spark plug from the drill drawer")
	# barn: chained until the cutters
	await _at(Vector3(0.0, 0.05, -44.5), Vector3(0.0, 1.2, -46.0))
	c.equip("")
	c._use("barn_door")
	await get_tree().process_frame
	ok(not f.get("open_barn", false), "the barn is chained: no cutters in hand")
	await _use("barn_door")
	ok(f.get("open_barn", false) and c.has("bolt_cutters"), "cutters open the barn and are kept")
	await _wait(1.8)
	await _at(Vector3(2.0, 0.05, -50.4), Vector3(2.0, 0.4, -51.6))
	await _use("winch")
	await _wait(3.0)
	await _wait(5.0)
	ok(f.get("ladder_down", false) and absf(s._ladder.position.y) < 0.05, "the winch lowers the loft ladder")
	await _use("loft_ladder")
	await _wait(1.0)
	ok(c.player.global_position.y > 2.9, "up the ladder into the loft")
	await _use("fuel_can")
	ok(c.has("fuel_can"), "the fuel can")
	await _use("loft_down")
	await _wait(1.0)
	ok(c.player.global_position.y < 0.5, "back down the ladder")
	# greenhouse: dig needs the spade, from the mudroom
	await _at(Vector3(-10.5, 0.05, -8.0), Vector3(-11.6, 0.3, -9.2))
	await _use("gh_ring")
	ok(not c.has("breaker_handle"), "no spade: the ring is packed too hard to scrape")
	await _at(Vector3(4.6, Farm.UP + 0.05, -13.6), Vector3(5.75, Farm.UP + 0.3, -13.6))
	await _use("spade")
	ok(c.has("shovel"), "the spade in the eaves storage")
	await _at(Vector3(-10.5, 0.05, -8.0), Vector3(-11.6, 0.3, -9.2))
	await _use("gh_ring")
	ok(c.has("breaker_handle"), "dig in the ring: Casey's tin, the switch handle")
	await _at(Vector3(-8.0, 0.05, -7.6), Vector3(-12.5, 0.6, -8.0))
	c.ui.hold_photo("polaroid_gh", c.photos.polaroid_gh.tex, c.photos.polaroid_gh.caption)
	await _wait(0.3)
	print("  lined up (optional): ", f.get("lined_up_gh", false))
	await _shot("greenhouse_lined_up")
	c.ui.lower_photo()
	await _use("gh_ring")
	ok(c.has("breaker_handle"), "Casey's tin: the switch handle")
	# the car: it won't start, and it takes the generator's fuel and plug
	await _at(Vector3(5.6, 0.05, 9.5), Vector3(6.4, 1.0, 9.5))
	ok(c.has("fuel_can") and c.has("spark_plug"), "both parts are in your pockets")
	var keep_items: Array = c.items.duplicate()
	f.gate_open = true   # (the gate has its own check, below)
	await _use("car")
	ok(f.get("ending", "") == "" and s._car_arm > 0.0, "the car: first E only asks")
	f.gate_open = false
	s._car_arm = 0.0   # walked away, it lapsed
	await _use("car")
	ok(f.get("ending", "") == "", "a second E long after is just a new ask")
	# softlock check: use the fuel in the generator instead, then try the car
	c.items = keep_items.filter(func(it): return it.id != "spark_plug")
	await _use("car")
	await _use("car")
	ok(f.get("ending", "") == "" and c.ui.message.text.contains("spark plug"), "only fuel: the car says it wants a plug, nothing is used up")
	c.items = keep_items
	# attic
	await _use("albums")
	ok(c.has("album_1966"), "the 1966 likeness album")
	s._open_mode("trunk")
	await _shot("trunk")
	s._close_mode()
	s.set_wheels([7, 1, 2, 1])
	ok(not f.get("trunk_open", false), "today's counts don't open the trunk")
	s.set_wheels([6, 0, 1, 2])
	await _use("trunk")
	ok(c.has("wiring") and c.has("carbon"), "1966's counts open it: wiring map and the 1958 carbon")
	print("  goal: ", s.goal())
	# back to the cellar
	await _at(Vector3(2.0, Farm.CELLAR + 0.05, -9.2), Vector3(2.0, Farm.CELLAR + 0.6, -10.6))
	await _use("generator")
	await _use("generator")
	ok(f.get("fueled", false) and f.get("plugged", false), "fuel in, plug in")
	for i in 3:
		await _use("generator")
	ok(f.get("gen_on", false), "three pulls and it runs")
	await _at(Vector3(4.0, Farm.CELLAR + 0.05, -10.4), Vector3(4.4, Farm.CELLAR + 1.5, -11.85))
	await _shot("panel")
	c.ui.goal = s.goal()
	c.ui.show_inventory(c.items)
	await _shot("pockets")
	c.ui.hide_inventory()
	await _wait(1.0)
	ok(c.info.lights[0].node.visible, "the house lights are back")
	ok(c.info.keypad_led.visible and not f.get("gate_open", false), "the gate keypad wakes with the generator, still shut")
	print("  goal: ", s.goal())
	c.equip("")   # not in hand: the pockets alone must be enough (Ethan's playthrough)
	c._use("panel")
	await get_tree().process_frame
	await _put_down()
	ok(f.get("handle_fitted", false), "the handle fits the fifth")
	await _use("panel")   # throw it
	ok(f.get("steel_open", false), "generator running + the fifth: the steel door draws back")
	await _wait(4.5)
	await _at(Vector3(2.4, Farm.CELLAR + 0.05, -1.2), Vector3(2.4, Farm.CELLAR + 1.0, 0.5))
	await _use("steel_door")
	ok(c.has("polaroid_last"), "Casey's last Polaroid on the top step")
	await _wait(0.5)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "_last_polaroid.png")
	# saving: everything above survives a save and a load
	var st: Dictionary = c.save_state()
	ok(st.flags.get("steel_open", false) and st.flags.get("gen_on", false), "the chain is in the save")
	# the early way out: both parts + E twice (last, it ends the chapter)
	await _at(Vector3(5.6, 0.05, 9.5), Vector3(6.4, 1.0, 9.5))
	c._give("fuel_can", "Fuel can", "item")
	c._give("spark_plug", "Spark plug", "item")
	f.gate_open = false
	s._car_arm = 0.0
	await _use("car")
	ok(not f.get("gate_open", false) and f.get("ending", "") == "", "gate still shut: the car won't go")
	await _use("keypad")
	ok(f.get("gate_open", false), "the keypad opens the gate once the generator runs")
	await _use("car")
	await _use("car")
	ok(f.get("ending", "") == "car" and not c.has("fuel_can"), "E twice with fuel and plug: you drive out through the gate")
	ok(f.get("record", {}).get("ending", "") == "car", "the ending is recorded")
	print("RESULT: %d failed" % fails)


## The reveal, filmed from your eyes at 15 fps of game time.
func _reveal() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var f: Dictionary = c.flags
	f.gate_closed = true
	c._power_cut()
	await _wait(3.0)
	c.player.drain = 0.0
	c.player.battery = 1.0
	c.player.light_on = true
	c.player.enabled = false
	c._give("crank", "Clock crank", "item")
	# you go up, the lamp arrives
	await _at(Vector3(0, Farm.UP + 0.05, -6.0), Vector3(0, Farm.UP + 1.0, -9.0))
	await _wait(0.3)
	# come down the hall from the stairs' foot, see it: just a lamp
	await _at(Vector3(0.4, 0.05, -0.6), Vector3(-0.82, 1.3, -3.95))
	for i in 20:
		await _snap()
	# turn to the clock and wind it
	await _turn(Vector3(-0.2, 0.05, -1.4), Vector3(-0.82, 1.3, -3.95), Vector3(-0.9, 1.45, -1.2), 12)
	c._use("clock")
	for i in 45:   # 3 s of chime with your back to it
		await _snap()
	# glance back
	await _turn(Vector3(-0.2, 0.05, -1.4), Vector3(-0.9, 1.45, -1.2), Vector3(-0.82, 1.4, -3.95), 7)
	for i in 50:
		var b = c.story.reveal.body if c.story.reveal != null else null
		if b != null and c.story.reveal.state == "run":
			var tgt: Vector3 = b.global_position + Vector3(0, 1.1, 0)
			var p: Player = c.player
			var to := tgt - p.camera.global_position
			p.yaw = lerp_angle(p.yaw, atan2(-to.x, -to.z), 0.25)
		await _snap()
	print("reveal frames: ", frame, " state at end: ", "gone" if c.story.reveal == null else c.story.reveal.state)


func _turn(at: Vector3, a: Vector3, b: Vector3, n: int) -> void:
	for i in n:
		var u := smoothstep(0.0, 1.0, float(i + 1) / n)
		await _at(at, a.lerp(b, u))
		await _snap()


func _snap(dt := 1.0 / 15.0) -> void:
	await get_tree().create_timer(dt).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("%s/r_%04d.png" % [out, frame])
	frame += 1


## The lamp in the window, from the yard: frames every half second.
func _glimpse_film() -> void:
	c.flags.gate_closed = true
	c._power_cut()
	await _wait(3.0)
	var at: Vector3 = Vector3(9.5, 0.05, -2.5)
	await _at(at, Vector3(5.4, 1.3, -2.5))
	c.flags.glimpsed = true
	var g = load("res://scripts/ch1_glimpse.gd").new()
	c.story.add_child(g)
	g.play(c, c.story._prop_near("lamp", Ch1Glimpse.LAMP_AT))
	DirAccess.make_dir_recursive_absolute(out)
	for i in 28:
		await _wait(0.5)
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/g_%03d.png" % [out, i])


## Stills of the new opening's set pieces: `-- --crashstills --out=DIR`.
func _crash_stills() -> void:
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	c.player.light_on = true
	var op := Ch1Opening.new()
	op.c = c
	op._make_eyes()
	var sc: Vector3 = Farm.SCARE_AT
	for e in op._eyes:
		e.visible = true
	# the eyes as the lamps catch them, then the same spot from close
	await _at(sc + Vector3(10.0, 0.05, 4.0), sc + Vector3(0, 1.7, 0))
	await _wait(1.0)
	await _shot("1_eyes_far")
	await _at(sc + Vector3(5.0, 0.05, 2.0), sc + Vector3(0, 1.6, 0))
	await _shot("2_eyes_near")
	for e in op._eyes:
		e.visible = false
	await _shot("3_scarecrow_after")
	await _at(sc + Vector3(2.4, 0.05, 0.6), sc + Vector3(0, 1.2, 0))
	await _shot("4_scarecrow_close")
	# the prints and the wreck
	var at := Vector3(-2.0, 0, 64.0)
	Ch1Opening.place_wreck(c, at, Vector3(0.1, 0, -1.0).normalized())
	var sp: Vector3 = c.info.start_pos
	await _at(sp, at + Vector3(-1.5, 0.0, 0.0))
	await _shot("5_prints")
	await _at(sp + Vector3(0, 0, 3.0), c.info.car.node.global_position + Vector3(0, 0.8, 0))
	await _shot("6_wrecked_car")
	c.story._hood_use()
	await _wait(1.2)
	var cp: Vector3 = c.info.car.node.global_position + c.info.car.node.global_transform.basis.z * 3.2
	await _at(Vector3(cp.x, 0.05, cp.z), c.info.car.node.global_position + c.info.car.node.global_transform.basis.z * 1.5 + Vector3(0, 0.9, 0))
	await _shot("6b_hood_open")
	# torch glints on something you can pick up
	var cands: Array = []
	for g in Glint.all:
		var n: Node = g.get_parent()
		var shut := false
		while n != null:
			if n is PhysDrawer:
				shut = true
			n = n.get_parent()
		if not shut and g.on:
			cands.append(g)
			print("glint ", g.get_parent().name, " ", g.global_position)
	var shown := 0
	for g in cands:
		if shown >= 3:
			break
		var gp: Vector3 = g.global_position
		for off in [Vector3(0, 0.3, 1.4), Vector3(1.4, 0.3, 0), Vector3(-1.4, 0.3, 0), Vector3(0, 0.3, -1.4)]:
			if gp.y > 3.0 or gp.y < 0.0:
				break
			await _at(Vector3(gp.x + off.x * 1.2, 0.05, gp.z + off.z * 1.2), gp)
			await _wait(0.3)
			var a_: float = g._mat.albedo_color.a
			print("  alpha ", a_, " from ", off)
			if a_ > 0.01:
				# the flare is brief: poll each frame, shoot at its peak
				var best_a := 0.0
				for i in 240:
					await get_tree().process_frame
					best_a = maxf(best_a, g._mat.albedo_color.a)
					if g._mat.albedo_color.a > 0.45:
						await RenderingServer.frame_post_draw
						get_tree().root.get_texture().get_image().save_png("%s_7_glint_%d_peak.png" % [out, shown])
						print("  peak shot alpha ", g._mat.albedo_color.a)
						break
				await _at(Vector3(gp.x + off.x * 1.2, 0.05, gp.z + off.z * 1.2), gp)
				shown += 1
				break
	get_tree().quit()
