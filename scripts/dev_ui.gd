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


func _focus() -> String:
	var f := get_viewport().gui_get_focus_owner()
	if f == null:
		f = s.ui_sub.gui_get_focus_owner()
	return (f.get("text") if f != null and f.get("text") != null else str(f)) if f != null else "none"


## A real click on a control of the sharp layer, from the window.
func _click(c: Control) -> void:
	var sc: float = s.screen.size.x / 320.0
	var at: Vector2 = s.screen.position + c.get_global_rect().get_center() * sc
	var mv := InputEventMouseMotion.new()
	mv.position = at
	mv.global_position = at
	Input.parse_input_event(mv)
	await get_tree().process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame


func _run() -> void:
	var m: Menus = s.menus
	GameSettings.calibrated = true
	s._show_title()
	await get_tree().create_timer(3.0).timeout
	await _snap("01_title")
	# keyboard: S moves down the title list, W back up
	var f0 := _focus()
	await _key(KEY_S)
	var f1 := _focus()
	await _key(KEY_W)
	print("UITEST title_ws=", f0, ">", f1, ">", _focus())
	# mouse: click Settings
	var sb: Button = null
	for b in m._title_buttons.get_children():
		if b.text == "Settings":
			sb = b
	await _click(sb)
	print("UITEST click_settings=", m.settings.visible)
	await _snap("02_settings")
	# keyboard in settings: the first slider has focus; D nudges it up, S moves on
	var before := GameSettings.sensitivity
	await _key(KEY_D)
	print("UITEST slider_d=", before, ">", GameSettings.sensitivity)
	await _key(KEY_A)
	await _key(KEY_S)
	print("UITEST settings_s=", _focus())
	# the keys page, by mouse
	await _click(m.settings._main_first.get_parent().get_parent().get_child(3).get_child(1))
	print("UITEST keys_page=", m.settings._keys.visible)
	await _snap("03_keys")
	m.settings._wait_for("interact")
	await _snap("04_waiting")
	await _key(KEY_F)
	print("UITEST interact=", GameSettings.key_text("interact"), " flashlight=", GameSettings.key_text("flashlight"))
	await _snap("05_swapped")
	GameSettings.reset_keys()
	await _key(KEY_ESCAPE)
	print("UITEST esc_keys_to_main=", m.settings._main.visible)
	await _key(KEY_ESCAPE)
	print("UITEST esc_settings_closed=", not m.settings.visible, " title=", m.title.visible)
	# gamepad: buttons and sticks reach the same actions as the keys
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_A
	jb.pressed = true
	Input.parse_input_event(jb)
	await get_tree().process_frame
	print("UITEST pad_A_interact=", Input.is_action_pressed("interact"))
	jb = jb.duplicate()
	jb.pressed = false
	Input.parse_input_event(jb)
	var jm := InputEventJoypadMotion.new()
	jm.axis = JOY_AXIS_LEFT_X
	jm.axis_value = 1.0
	Input.parse_input_event(jm)
	await get_tree().process_frame
	print("UITEST stick_right_move=", Input.get_action_strength("move_right") > 0.9)
	jm = jm.duplicate()
	jm.axis_value = 0.0
	Input.parse_input_event(jm)
	jm = InputEventJoypadMotion.new()
	jm.axis = JOY_AXIS_TRIGGER_RIGHT
	jm.axis_value = 1.0
	Input.parse_input_event(jm)
	await get_tree().process_frame
	print("UITEST trigger_grab=", Input.is_action_pressed("grab"))
	jm = jm.duplicate()
	jm.axis_value = 0.0
	Input.parse_input_event(jm)
	# the keys page in pad mode: rebind interact to X (swaps with the torch)
	m._open_settings("title")
	m.settings._show_keys()
	m.settings._pad_mode = true
	m.settings._refresh_keys()
	await _snap("06a_pad_keys")
	m.settings._wait_for("interact")
	jb = InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_X
	jb.pressed = true
	Input.parse_input_event(jb)
	await get_tree().process_frame
	print("UITEST pad_rebind interact=", GameSettings.pad_for("interact"), " torch=", GameSettings.pad_for("flashlight"))
	await _snap("06b_pad_swapped")
	GameSettings.reset_pad()
	m.settings._pad_mode = false
	m.settings._show_gfx()
	await _snap("06c_graphics")
	GameSettings.set_preset("low")
	print("UITEST preset_low=", GameSettings.quality, GameSettings.shadow_lights, GameSettings.haze)
	GameSettings.set_preset("high")
	m.settings.close()
	m.settings.close()
	m._open_bright("title")
	await _snap("06_brightness")
	m.bright._keep()
	# keyboard: S to New game, E picks it
	m._open_title()
	await _key(KEY_S) if m._title_buttons.get_child(0).visible else null
	print("UITEST before_new=", _focus())
	m._start(false)
	await get_tree().create_timer(18.0).timeout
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
	# delete save from the pause menu, with the "forget everything" box
	c.save_game()
	var pb: Button = m._pause_buttons.get_node("Delete")
	print("UITEST save_exists=", SaveGame.exists(), " delete_visible=", pb.visible)
	await _click(pb)
	await _snap("11b_delete")
	m._del_pause_all.button_pressed = true
	await _click(m._del_pause.get_child(2))
	print("UITEST deleted=", not SaveGame.exists(), " pause_back=", m._pause_buttons.visible,
		" delete_hidden=", not m._pause_buttons.get_node("Delete").visible)
	# brightness slider in settings acts on the film shader at once
	m._open_settings("pause")
	m.settings.on_apply.call()
	print("UITEST gamma=", s.mat.get_shader_parameter("gamma"), " setting=", GameSettings.brightness)
	m.settings.close()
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
