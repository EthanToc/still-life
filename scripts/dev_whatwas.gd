extends Node
## Dev: `-- --whatwas` plays an ambush catch (the armchair) then the
## "what was that" memory, as in the retry. Record with --write-movie.
var c: Node

func _ready() -> void:
	c = get_parent()
	_run()

func _run() -> void:
	await get_tree().create_timer(4.0).timeout
	c.player.global_position = Vector3(3.4, 0.05, -3.0)
	c.player.yaw = 0.0
	c.player.light_on = true
	c.flags.power_cut = true
	c._set_power(false)
	await get_tree().create_timer(1.0).timeout
	var gs: Node = null
	for n in c.get_children():
		if n.get_script() == load("res://scripts/grab_scare.gd"):
			gs = n
	gs.play("ambush", func():
		c.player.global_position = Vector3(3.4, 0.05, -3.0)
		get_tree().set_meta("what_was_that", {"kind": "armchair", "pos": Vector3(5.1, 0.0, -1.9), "yaw": -PI * 0.5})
		c.ui.fade.color.a = 1.0
		Ch1WhatWas.maybe(c))
	await get_tree().create_timer(14.0).timeout
	get_tree().quit()
