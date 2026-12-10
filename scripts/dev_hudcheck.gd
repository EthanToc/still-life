extends Node
## Dev: pictures of the minimal HUD and the torch's charge lamp
## (`-- --hudcheck --out=DIR`, needs a real renderer, e.g. xvfb).

var out := "/tmp/hud"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _snap(name: String) -> void:
	for i in 6:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("HUDCHECK snap ", name)


func _run() -> void:
	var c := get_parent()
	for i in 420:
		await get_tree().physics_frame
	var p: Player = c.player
	p.enabled = true
	p.light_on = true
	p.drain = 0.0
	for b in [1.0, 0.45, 0.15]:
		p.battery = b
		p.pitch = 0.0
		await _snap("battery_%d_ahead" % int(b * 100))
		p.pitch = -0.75
		await _snap("battery_%d_down" % int(b * 100))
	p.pitch = 0.0
	c.ui.set_prompt("Open", true)
	c.ui.flash_save()
	c.ui.show_item("the crank")
	await get_tree().create_timer(0.8).timeout
	print("HUDCHECK ", c.ui.item_label.modulate, c.ui.item_label.text, c.ui._item_t, c.ui.save_icon.modulate, c.ui.layer, c.ui.visible, c.ui.item_label.get_global_rect())
	await _snap("hand_and_save")
	c.ui.set_prompt("Read the note")
	await _snap("dot")
	c.ui.set_prompt("")
	await _snap("clean")
	print("HUDCHECK done")
	get_tree().quit()
