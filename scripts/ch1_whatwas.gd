class_name Ch1WhatWas
extends Node
## "What was that?" (Ethan, 2026-12-11). After a catch by something that had
## been standing in the room disguised, the retry opens with a short memory:
## a cut to where it stood, still the thing it pretended to be, then it
## unfolds, then back to you. So a death teaches what to look for. FarmHunt
## stores `what_was_that` in the tree's meta when you're caught (kind, where,
## which way it faced); the chapter starts this node when a save loads.
## Only scares where it was disguised in plain sight (ambush, wall).

## Off (Ethan, 2026-12-11): it felt like a killcam. Kept for reference.
const ENABLED := false
const HOLD := 0.8
const UNFOLD := 1.1
const LOOK := 0.6

var c: Node
var body: CreatureBody
var cam: Camera3D
var kind := ""


static func note(tree: SceneTree, scare: String, m: Node) -> void:
	if not ENABLED or scare not in ["ambush", "wall"] or m.kind == "":
		return
	tree.set_meta("what_was_that", {"kind": m.kind, "pos": m.global_position, "yaw": m.rotation.y})


## Called by the chapter after a load; does nothing if there's no memory.
static func maybe(chapter: Node) -> void:
	var tree := chapter.get_tree()
	if not tree.has_meta("what_was_that"):
		return
	var d: Dictionary = tree.get_meta("what_was_that")
	tree.remove_meta("what_was_that")
	var n := Ch1WhatWas.new()
	chapter.add_child(n)
	n.run(chapter, d)


func run(chapter: Node, d: Dictionary) -> void:
	c = chapter
	kind = d.kind
	var at: Vector3 = d.pos
	await get_tree().create_timer(1.6).timeout
	if not is_inside_tree() or c.ui.reading:
		queue_free()
		return
	c.player.enabled = false
	var tw := create_tween()
	tw.tween_property(c.ui.fade, "color:a", 1.0, 0.25)
	await tw.finished
	body = CreatureBody.new()
	c.world.add_child(body)
	body.global_position = at
	body.rotation.y = float(d.yaw)
	body.set_skin(Poses.skin(kind))
	body.set_disguise(kind)
	var from: Dictionary = Poses.get_pose(kind)
	body.apply(from)
	body.eyes_open = false
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -1000.0)
		m.set_shader_parameter("mimic_origin", at)
		m.set_shader_parameter("mimic_face", Vector3(0, 0, 1).rotated(Vector3.UP, float(d.yaw)))
	body.set_flesh_mix(0.0)
	# a camera from where you stood, at head height, looking at it
	var from_p: Vector3 = c.player.global_position + Vector3(0, 1.5, 0)
	cam = Camera3D.new()
	c.world.add_child(cam)
	var look_at_p := at + Vector3(0, 0.9, 0)
	var dir := (from_p - look_at_p)
	dir.y = 0.0
	if dir.length() > 4.0:
		dir = dir.normalized() * 4.0
	cam.global_position = Vector3(look_at_p.x + dir.x, from_p.y, look_at_p.z + dir.z)
	cam.fov = c.player.camera.fov
	cam.look_at(look_at_p)
	cam.current = true
	# the memory is lit: a cold lamp-less glow, so you can see what it was
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.75, 0.85, 1.0)
	lamp.light_energy = 3.0
	lamp.omni_range = 7.0
	cam.add_child(lamp)
	lamp.position = Vector3(0.3, 0.5, -0.5)
	var tw2 := create_tween()
	tw2.tween_property(c.ui.fade, "color:a", 0.0, 0.2)
	await get_tree().create_timer(LOOK + HOLD).timeout
	var u := 0.0
	body.eyes_open = true
	while u < 1.0 and is_inside_tree():
		u = minf(u + get_process_delta_time() / UNFOLD, 1.0)
		body.set_flesh_mix(smoothstep(0.0, 0.5, u))
		body.apply(CreatureBody.blend_bones(from, Poses.listen(0.0, 0.1), u, CreatureBody.UNFOLD))
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	var tw3 := create_tween()
	tw3.tween_property(c.ui.fade, "color:a", 1.0, 0.3)
	await tw3.finished
	body.queue_free()
	cam.queue_free()
	c.player.camera.current = true
	c.player.enabled = true
	var tw4 := create_tween()
	tw4.tween_property(c.ui.fade, "color:a", 0.0, 0.6)
	c.ui.say("It was the %s." % kind.replace("_", " "), 3.5)
	queue_free()
