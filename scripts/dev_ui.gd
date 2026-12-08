extends Node
## Dev: walk the menus and take a picture of each (`-- --uitest --out=DIR`).
## Title, settings (top and keys), a key rebind and swap, the brightness
## check, then a new game: pockets, papers, a paper, the pause menu.
## Added by screen.gd; prints UITEST lines and quits.

var out := "/tmp/ui"
var s: Node   # screen.gd


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	s = get_parent()
	_run()


func _snap(name: String) -> void:
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("UITEST snap ", name)


func _key(code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	var u := e.duplicate()
	u.pressed = false
	Input.parse_input_event(u)
	await get_tree().process_frame
	await get_tree().process_frame


func _run() -> void:
	var m: Menus = s.menus
	GameSettings.calibrated = true
	s._show_title()
	await get_tree().create_timer(3.0).timeout
	await _snap("01_title")
	m._open_settings("title")
	await _snap("02_settings")
	# rebind Use to F (the torch's key): the torch should get E
	m.settings._wait_for("interact")
	await _snap("04_waiting")
	await _key(KEY_F)
	print("UITEST interact=", GameSettings.key_text("interact"), " flashlight=", GameSettings.key_text("flashlight"))
	await _snap("05_swapped")
	GameSettings.reset_keys()
	m.settings.close()
	m._open_bright("title")
	await _snap("06_brightness")
	m.bright._keep()
	m._start(false)
	await get_tree().create_timer(9.0).timeout
	var c = s.game
	c._give("cellar_key", "Cellar key", "item", "A heavy key, newer than the house.")
	c._give("fridge", "House rules (fridge)", "note")
	c._give("glovebox", "Walt's card (glovebox)", "note")
	c._give("casey_brick", "Casey's note (behind the brick)", "note")
	c._give("journal", "Casey's journal", "item", "Casey's journal, half full. Sit somewhere quiet to write in it (that saves).")
	c._give("claw_hammer", "Claw hammer", "item", "Walt's claw hammer. Good for pulling nails.")
	c._give("spark_plug", "Spark plug", "item", "A spark plug, still in its paper.")
	c._give("polaroid_1", "Casey's Polaroid: day 1", "photo")
	c.batteries = 2
	c._battery_item()
	await _key(KEY_TAB)
	await _snap("07_pockets")
	for k in 5:
		await _key(KEY_S)
		await _snap("08_pockets_%d" % k)
	await _key(KEY_ESCAPE)
	print("UITEST pockets closed=", not c.ui.inv_open, " paused=", get_tree().paused)
	await _key(KEY_J)
	await _snap("09_papers")
	await _key(KEY_S)
	await _key(KEY_E)
	await _snap("10_paper")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	print("UITEST archive closed=", not c.ui.archive.visible, " enabled=", c.player.enabled)
	await _key(KEY_ESCAPE)
	print("UITEST paused=", get_tree().paused)
	await _snap("11_pause")
	await _key(KEY_ESCAPE)
	print("UITEST resumed=", not get_tree().paused)
	# every paper, as the real thing
	for id in ["postcard", "fridge", "polaroid_1", "envelopes", "stubs", "sketch", "casey_bag",
			"casey_brick", "glovebox", "inventory", "casey_notes", "sitter_1987", "album_1966",
			"wiring", "carbon", "casey_tin"]:
		c._read(id)
		await _snap("p_" + id)
		c._interact()
	get_tree().quit()
