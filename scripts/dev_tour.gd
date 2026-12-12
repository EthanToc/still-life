extends Node
## Dev only: walks the chapter 1 greybox and saves screenshots.
## `godot -- --ch1tour --open --out=DIR`

var c: Node
var out := "user://tour"


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _at(pos: Vector3, yaw: float, pitch := 0.0) -> void:
	var p: Player = c.player
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.pitch = pitch
	for i in 4:
		await get_tree().physics_frame


func _shot(name: String, wait := 0.2) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _walk(from: Vector3, yaw: float, secs: float) -> Vector3:
	await _at(from, yaw)
	Input.action_press("move_forward")
	await get_tree().create_timer(secs).timeout
	Input.action_release("move_forward")
	await get_tree().create_timer(0.3).timeout
	return c.player.global_position


func _walks() -> void:
	print("upstairs: ", await _walk(Vector3(-0.6, 0.05, -3.4), 0.0, 3.5))
	print("downstairs: ", await _walk(Vector3(-0.6, 2.85, -9.6), PI, 3.5))
	if get_parent().info.has("landing_chair"): get_parent()._move_landing_chair()
	print("landing walkway past the stairwell (should reach z > -1.5): ", await _walk(Vector3(0.5, 2.85, -10.0), PI, 4.0))
	c.flags.erase("open")
	print("cellar door shut (should stop ~z -9.0): ", await _walk(Vector3(-0.65, 0.05, -10.5), PI, 2.0))
	c._open_door("cellar")
	await get_tree().create_timer(1.0).timeout
	print("through cellar door and down (should reach y ~ -2.6): ", await _walk(Vector3(-0.6, 0.05, -10.0), PI, 5.0))
	print("back up the cellar stairs (should reach y ~0, z < -8.6): ", await _walk(Vector3(-0.6, -2.55, -4.0), 0.0, 6.0))
	print("into barn (should reach z < -23): ", await _walk(Vector3(0.0, 0.05, -19.0), 0.0, 3.0))
	print("out the gate (should stop at ~z 14): ", await _walk(Vector3(0.0, 0.05, 10.0), PI, 3.0))
	print("through front door: ", await _walk(Vector3(0.0, 0.05, 3.0), 0.0, 2.5))
	print("into garage (should reach x > 11): ", await _walk(Vector3(7.0, 0.05, -5.0), -PI * 0.5, 2.5))
	print("into greenhouse (should reach x < -8): ", await _walk(Vector3(-6.5, 0.05, -8.0), PI * 0.5, 2.0))
	# --- the rear wing and its shortcuts
	print("hall into the back stair strip (z < -12.2): ", await _walk(Vector3(0.0, 0.05, -10.6), 0.0, 1.0))
	print("up the back stair (y ~2.8, z < -16.3): ", await _walk(Vector3(0.6, 0.05, -12.3), 0.0, 3.0))
	print("down the cellar flight (y ~-2.6, z < -16.3): ", await _walk(Vector3(-0.6, 0.05, -12.3), 0.0, 3.0))
	print("foot door bolted (should stop z ~ -12.3): ", await _walk(Vector3(0.6, -2.55, -13.5), PI, 1.5))
	print("into the mudroom (x < -2): ", await _walk(Vector3(0.0, 0.05, -12.4), PI * 0.5, 1.5))
	print("back door nailed (should stop z ~ -16.8): ", await _walk(Vector3(-2.6, 0.05, -15.0), 0.0, 2.0))
	print("kitchen into mudroom (z < -12.5): ", await _walk(Vector3(-5.3, 0.05, -10.8), 0.0, 1.2))
	print("study into bath (z < -9.4): ", await _walk(Vector3(2.2, 0.05, -8.0), 0.0, 1.0))
	print("storm doors chained, from outside (on top, y ~0 or blocked): ", await _walk(Vector3(-4.5, 0.05, -21.5), PI, 1.5))
	print("tunnel to the barn end (z < -23): ", await _walk(Vector3(2.4, -2.55, -16.0), 0.0, 3.5))
	# --- crawlspace (vent and hatches still shut)
	print("walk over the shut kitchen trapdoor (y ~0, z < -9.4): ", await _walk(Vector3(-4.6, 0.05, -7.4), 0.0, 1.0))
	c.player.set_crawl(true)
	var t0 := Vector3(-3.0, -0.95, -1.0)
	var e := await _walk(t0, 0.0, 3.0)
	print("crawl 3 s under the dining room (y ~-1, ~4 m at 1.4 m/s): ", e, " moved %.2f" % t0.distance_to(e), " crawling ", c.player.crawling)
	c.player.set_crawl(true)
	print("vent shut (should stop x ~ -5.6): ", await _walk(Vector3(-4.6, -0.95, -1.5), PI * 0.5, 1.5))
	c.player.set_crawl(true)
	e = await _walk(Vector3(-2.6, -0.95, -10.0), -PI * 0.5, 2.5)
	print("crawl east out the stem-wall gap, drop into the cellar (y ~-2.6, x > -1.1): ", e, " crawling ", c.player.crawling)
	c._open_shortcuts()
	await get_tree().create_timer(1.2).timeout
	print("back door open, out (z < -17.6): ", await _walk(Vector3(-2.6, 0.05, -15.5), 0.0, 2.0))
	print("storm doors open, down the steps (y ~ -2.6): ", await _walk(Vector3(-4.5, 0.05, -21.0), PI, 3.0))
	print("foot door open, into main cellar (z > -11.5): ", await _walk(Vector3(0.6, -2.55, -13.5), PI, 1.5))
	print("root cellar out the bulkhead (y ~0, z < -20.3): ", await _walk(Vector3(-4.5, -2.55, -16.4), 0.0, 3.5))
	print("Casey's closet through the wardrobe into Orla's room (z < -6.6): ", await _walk(Vector3(-3.4, 2.85, -4.8), 0.0, 1.5))
	await get_tree().create_timer(1.0).timeout
	print("open kitchen trapdoor is kerbed (should stop z ~ -7.7): ", await _walk(Vector3(-4.6, 0.05, -7.0), 0.0, 1.0))
	c.player.set_crawl(true)
	print("vent open, into the well (x < -6.3): ", await _walk(Vector3(-4.6, -0.95, -1.5), PI * 0.5, 2.0))
	c._use("crawl_vent")
	await get_tree().create_timer(1.5).timeout
	print("out through the vent (on the grass, y ~0, crawling false): ", c.player.global_position, " ", c.player.crawling)
	c._use("kitchen_hatch")
	await get_tree().create_timer(1.5).timeout
	print("down the kitchen trapdoor (y ~-1, crawling): ", c.player.global_position, " ", c.player.crawling)


func _run() -> void:
	await get_tree().create_timer(5.5).timeout
	if "--walks" in OS.get_cmdline_user_args():
		c._close_gate()
		await get_tree().create_timer(7.0).timeout
		await _walks()
		get_tree().quit()
		return
	var p: Player = c.player
	await _shot("00_arrival")
	await _at(Vector3(0, 0.05, 12.0), 0.0)
	await _shot("01_drive_to_house")
	await _at(Vector3(0.4, 0.05, 3.2), 0.0)
	await get_tree().create_timer(0.5).timeout
	await _at(Vector3(0.4, 0.05, 3.2), PI)
	await _shot("02_gate_closing", 3.0)
	await _shot("03_gate_shut", 4.0)
	await _at(Vector3(0.2, 0.05, -1.0), 0.0)
	await _shot("04_hall")
	await _at(Vector3(-3.6, 0.05, -0.7), 0.0, -0.25)
	await _shot("05_dining_seven_chairs")
	c._use("likeness_dining")
	c.items.back()
	c.ui.hold_photo("dining_1989", c.photos["dining_1989"].tex, c.photos["dining_1989"].caption)
	await _at(Vector3(-3.6, 0.05, -0.6), 0.0, -0.4)
	await _shot("06_likeness_held_up")
	c.ui.lower_photo()
	await _at(Vector3(-2.5, 0.05, -9.0), PI * 0.5)
	await _shot("07_kitchen")
	c._use("fridge")
	await _shot("08_reading_rules")
	c._interact()
	await _at(Vector3(3.0, 0.05, -6.8), -PI * 0.5)
	await _shot("09_study")
	await _at(Vector3(3.6, 0.05, -1.4), 0.6)
	await _shot("10_living")
	await _at(Vector3(0.0, 0.05, -2.8), -PI * 0.5)
	c._use("bureau")
	c._interact()
	await _shot("11_power_cut", 2.5)
	p.light_on = true
	await _at(Vector3(-0.6, 0.05, -3.4), 0.0, 0.35)
	await _shot("12_stairs_by_torch")
	await _at(Vector3(-0.6, 2.85, -14.8), 0.0, -0.05)
	p.light_on = false
	await _shot("13_landing_window_barn_light", 4.5)
	p.light_on = true
	await _at(Vector3(-2.0, 2.85, -2.0), PI * 0.5)
	await _shot("14_caseys_room")
	await _at(Vector3(-2.2, 2.85, -9.0), PI * 0.5)
	await _shot("15_orlas_room")
	await _at(Vector3(0.0, 5.65, -3.0), 0.0)
	await _shot("16_attic")
	await _at(Vector3(-0.4, 0.05, -10.8), PI + 0.1)
	c._open_door("cellar")
	await _shot("17_cellar_door_open", 1.0)
	await _at(Vector3(-2.0, -2.55, -9.0), -PI * 0.6)
	await _shot("18_cellar")
	p.light_on = false
	await _shot("19_cellar_glow_marks_torch_off", 4.5)
	p.light_on = true
	await _at(Vector3(0.0, 0.05, -18.6), 0.0)
	await _shot("20_barn_outside")
	await _at(Vector3(0.0, 0.05, -23.5), 0.4)
	await _shot("21_barn_inside")
	await _at(Vector3(8.0, 0.05, -5.0), -PI * 0.5)
	await _shot("22_garage")
	await _at(Vector3(-6.5, 0.05, -8.0), PI * 0.5)
	await _shot("23_greenhouse")
	await _at(Vector3(0.0, 0.05, 10.0), PI)
	await _shot("24_gate_at_night")
	await _at(Vector3(0.0, 0.05, -11.0), 0.0)
	await _shot("25_back_stair_from_hall")
	await _at(Vector3(-4.8, 0.05, -12.8), 0.5)
	await _shot("26_mudroom")
	await _at(Vector3(1.8, 2.85, -12.6), -PI * 0.5)
	await _shot("27_eaves")
	await _at(Vector3(-0.6, -2.55, -16.6), -PI * 0.5)
	await _shot("28_stair_foot")
	await _at(Vector3(2.4, -2.55, -17.6), 0.0)
	await _shot("29_tunnel")
	get_tree().quit()
