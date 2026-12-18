extends Node
## Dev: drop through the dining trapdoor, pull it shut, crawl, climb out
## (`-- --crawlcheck --out=DIR`, needs a real renderer, e.g. xvfb).

var out := "/tmp/crawl"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _snap(name: String, frames := 8) -> void:
	for i in frames:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("CRAWL snap ", name)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _run() -> void:
	var c := get_parent()
	await _wait(420)
	var p: Player = c.player
	p.enabled = true
	p.light_on = true
	p.global_position = Vector3(-4.2, 0.05, -4.2)
	p.velocity = Vector3.ZERO
	await _wait(5)
	c._use("dining_hatch")        # opens the lid
	await _wait(60)
	print("CRAWL open ", c.flags.get("open_hatch_dining"), " crawling ", p.crawling)
	c._use("dining_hatch")        # drop
	await _wait(10)
	await _snap("mid_drop", 5)
	await _wait(60)
	print("CRAWL after drop pos ", p.global_position, " crawling ", p.crawling, " enabled ", p.enabled)
	p.pitch = 0.5
	await _snap("under_open")
	c._use("dining_lid")
	await _wait(60)
	print("CRAWL shut flag ", c.flags.get("open_hatch_dining"))
	await _snap("under_shut")
	# crawl: no input -> lies still; C held -> moves
	var p0 := p.global_position
	await _wait(30)
	print("CRAWL still moved ", p.global_position.distance_to(p0))
	p.pitch = 0.0
	Input.action_press("crouch")
	await _wait(60)
	Input.action_release("crouch")
	print("CRAWL held moved ", p.global_position.distance_to(p0))
	await _snap("crawling")
	p.global_position = Vector3(-5.2, -0.95, -4.2)
	await _wait(10)
	c._use("dining_hatch_up")     # pushes it open and climbs out
	await _wait(150)
	print("CRAWL out pos ", p.global_position, " crawling ", p.crawling, " enabled ", p.enabled, " open ", c.flags.get("open_hatch_dining"))
	await _snap("climbed_out")
	# the gap into the root cellar and back
	c._use("rug_hatch")
	await _wait(60)
	p.global_position = Vector3(-1.85, -2.55, -13.2)
	p.velocity = Vector3.ZERO
	await _wait(10)
	p.yaw = PI
	p.pitch = 0.5
	await _snap("root_gap_view")
	c._use("root_gap")
	await _wait(120)
	print("CRAWL root up ", p.global_position, " crawling ", p.crawling, " enabled ", p.enabled)
	await _snap("root_up")
	c._use("crawl_root")
	await _wait(130)
	print("CRAWL root down ", p.global_position, " crawling ", p.crawling, " enabled ", p.enabled)
	await _snap("root_down")
	# third hatch, from above
	p.global_position = Vector3(-2.85, 0.05, -1.25)
	await _wait(10)
	c._use("rug_hatch")
	await _wait(60)
	print("CRAWL rug open ", c.flags.get("open_hatch_rug"))
	c._use("rug_hatch")
	await _wait(80)
	print("CRAWL rug pos ", p.global_position, " crawling ", p.crawling)
	# the east gap: up from the cellar and back down
	p.global_position = Vector3(-0.6, -2.55, -10.0)
	p.velocity = Vector3.ZERO
	await _wait(10)
	c._use("crawl_hole")   # the grille first
	c._use("crawl_hole")
	await _wait(150)
	print("CRAWL east up ", p.global_position, " crawling ", p.crawling, " enabled ", p.enabled)
	c._use("crawl_hole_down")
	await _wait(150)
	print("CRAWL east down ", p.global_position, " crawling ", p.crawling, " enabled ", p.enabled)
	print("CRAWL done")
	get_tree().quit()
