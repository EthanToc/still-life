extends Node
## Dev: climb through every ground-floor window, both ways, and check you can
## walk away afterwards (`-- --windowcheck`). Logs WINDOW lines.

func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	_run()


func _run() -> void:
	var c := get_parent()
	await _wait(420)
	var p: Player = c.player
	p.enabled = true
	var wins := []
	for n in c.world.get_children():
		if n is SmashWindow and n.win.floor < 0.5:
			wins.append(n)
	print("WINDOW count ", wins.size())
	for sw in wins:
		sw._break(false)
		for side in [1.0, -1.0]:
			var cen: Vector3 = sw._centre
			var start: Vector3 = Vector3(cen.x, sw.win.floor + 0.05, cen.z) + sw._normal * side * 0.9
			p.global_position = start
			p.velocity = Vector3.ZERO
			p.enabled = true
			await _wait(10)
			sw._act()
			await _wait(200)
			var end := p.global_position
			var ok_state: bool = p.enabled and not sw.climbing and p.is_physics_processing()
			# can you walk off in every direction?
			var best := 0.0
			var after := p.global_position
			p.bot_on = true
			for dir in [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]:
				var p0 := p.global_position
				p.bot_input = dir
				await _wait(40)
				best = maxf(best, p.global_position.distance_to(p0))
			p.bot_on = false
			p.bot_input = Vector2.ZERO
			print("WINDOW ", "%.1f,%.1f" % [cen.x, cen.z], " side ", side, " ended ", end, " state_ok ", ok_state, " crossed ", signf((end - cen).dot(sw._normal)) != side, " moved ", "%.2f" % best, " y ", "%.2f" % after.y)
	print("WINDOW done")
	get_tree().quit()
