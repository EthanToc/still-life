extends Node
class_name Ch1Glimpse
## The first sight of it (Ethan, 2026-12-08): with the power out, you're
## outside and a lamp in the sitting room window comes on by itself. You
## watch the lamp stand up out of its own shape and walk away into the house.
## After this the creature is loose: flags.reveal_done (and flags.glimpsed)
## start the in-house roaming and the outdoor hunt.
signal done

const LAMP_AT := Vector3(5.2, 0.0, -2.5)   # right behind the sitting room's east window
const PATH := [Vector3(5.2, 0, -2.5), Vector3(4.5, 0, -3.5), Vector3(3.6, 0, -4.3)]

var c: Node
var body: CreatureBody
var light: OmniLight3D
var _lamp: Node3D


func play(chapter: Node, lamp_prop: Node3D) -> void:
	c = chapter
	_lamp = lamp_prop
	if _lamp != null:
		_lamp.visible = false
	body = CreatureBody.new()
	c.world.add_child(body)
	body.global_position = LAMP_AT
	body.rotation.y = PI * 0.5
	body.set_skin(Poses.skin("lamp"))
	body.set_disguise("lamp")
	body.apply(Poses.lamp())
	body.eyes_open = false
	for m in body.all_mats():
		m.set_shader_parameter("flesh_cut", -1000.0)
		m.set_shader_parameter("mimic_origin", body.global_position)
		m.set_shader_parameter("mimic_face", Vector3(-1, 0, 0))
	body.set_flesh_mix(0.0)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.45)
	light.light_energy = 0.0
	light.omni_range = 6.5
	c.world.add_child(light)
	light.global_position = LAMP_AT + Vector3(-0.5, 1.5, 0)
	var tw := create_tween()
	# the lamp clicks on, flickers, steadies
	tw.tween_callback(func():
		c._play(c.snd.click, 0.0, LAMP_AT)
		c.ui.say("A light has come on in the sitting room window. The power's out.", 5.0)
		c.player.nudge_to(LAMP_AT + Vector3(0, 1.0, 0), 1.0))
	for k in [0.9, 0.2, 0.7, 0.3, 1.0]:
		tw.tween_property(light, "light_energy", k * 2.6, 0.08)
		tw.tween_interval(0.12)
	tw.tween_interval(2.6)
	# it stands up out of the lamp: the old shape comes apart
	tw.tween_callback(func():
		c._play(c.snd.creak, 0.0, LAMP_AT)
		Stinger.scripted_first(c, c.world))
	tw.tween_method(_unfold, 0.0, 1.0, 3.2)
	tw.tween_interval(0.5)
	# and walks off into the house, taking the light with it
	tw.tween_method(_walk, 0.0, 1.0, 3.6)
	tw.tween_callback(_end)


func _unfold(u: float) -> void:
	body.set_flesh_mix(smoothstep(0.0, 0.35, u))
	body.apply(CreatureBody.blend_bones(Poses.lamp(), Poses.listen(0.0, 0.1), u, CreatureBody.UNFOLD))
	light.light_energy = lerpf(2.6, 1.6, u)


func _walk(t: float) -> void:
	var f := t * float(PATH.size() - 1)
	var i := mini(int(f), PATH.size() - 2)
	var a: Vector3 = PATH[i]
	var b: Vector3 = PATH[i + 1]
	body.global_position = a.lerp(b, f - i)
	body.rotation.y = lerp_angle(body.rotation.y, atan2(b.x - a.x, b.z - a.z), 0.15)
	body.apply(Poses.walk(t * 9.0, 0.42, 0.5, 0.0, 0.0))
	light.light_energy = lerpf(1.6, 0.0, t)


func _end() -> void:
	body.queue_free()
	light.queue_free()
	done.emit()
	queue_free()
