extends Node
## Dev only (headless is fine): stand upright, look at a floor item, and check
## it can be taken. `godot --headless -- --reach`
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
	var op = c.get_node_or_null("Opening")
	if op != null:
		op._finish(false)
	p.enabled = true
	await _frames(30)
	var h: Hands = p.hands
	h.sim = true
	p.global_position = Vector3(0, 0.05, -3.0)
	p.yaw = 0.0
	await _frames(5)
	for dist in [0.5, 0.8, 1.0, 1.2, 1.5]:
		var jar := Carry.make(c.world, Vector3(0, 0.1, -3.0 - dist), "a jar", Vector3(0.1, 0.15, 0.1), Props.mat("glass"), true)
		jar.body.global_position = Vector3(0, 0.08, -3.0 - dist)
		await _frames(5)
		var d := jar.body.global_position - p.camera.global_position
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await _frames(4)
		print("REACH dist=", dist, " pitch=", snapped(p.pitch, 0.01), " focus=", h.focus, " is_jar=", h.focus == jar)
		jar.queue_free()
		await _frames(3)
	get_tree().quit()
