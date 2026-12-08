class_name Rain
extends Node3D
## The rain (chapter 1, from when you take the bolt cutters out of the
## garage). Heavy rain round you that only your torch really picks out,
## thicker fog, mud underfoot (Ambience.raining), and lightning that lights
## the whole yard for a blink, with the thunder after it.
##
## Out in it the creature is only ever a shape: its hide goes near black
## and wet, so you get its eyes in the torch (looks.gd eyeshine) and its
## silhouette against the fog when the sky flashes. The rain covers your
## feet and its (FarmHunt.raining).
##
## Dev: `-- --rain` starts it at once.

const FOG := 0.17             # the dry night's is 0.035; ~12 m to a dim shape, ~25 m to nothing
const TORCH_RANGE := 8.0      # the beam dies in the rain (dry: 13)
const DARK_FLESH := Color(0.05, 0.045, 0.05)
const DARK_HIDE := Color(0.08, 0.08, 0.09)

var c                         # the chapter
var on := false
var wet := 0.0                # 0 dry .. 1 pouring
var _drops: CPUParticles3D
var _flash_t := 0.0
var _next := 8.0
var _thunder_at := -1.0
var _thunder: AudioStreamPlayer
var _base_fog := 0.035
var _torch_range := -1.0
var blind := 0.0              # 0..1: how much of the moon / night vision the storm takes outside
var _flesh := {}              # material -> [flesh_color, flesh_dark, hide_grey] as they were


func setup(chapter) -> void:
	c = chapter
	_base_fog = c.env.fog_density
	_drops = CPUParticles3D.new()
	_drops.amount = 2200
	_drops.lifetime = 0.75
	_drops.preprocess = 0.75
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_drops.emission_box_extents = Vector3(11.0, 0.5, 11.0)
	_drops.direction = Vector3(0.08, -1.0, 0.03)
	_drops.spread = 3.0
	_drops.gravity = Vector3(0, -9.0, 0)
	_drops.initial_velocity_min = 11.0
	_drops.initial_velocity_max = 13.0
	_drops.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.42)
	var m := StandardMaterial3D.new()
	# lit: the drops show where a light falls on them (your torch, the
	# barn lamp, the lightning) and are all but invisible elsewhere
	m.albedo_color = Color(0.75, 0.8, 0.9, 0.32)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shadow_receive = false   # (no shadows on the drops)
	q.material = m
	_drops.mesh = q
	_drops.emitting = false
	_drops.visible = false
	add_child(_drops)
	_thunder = AudioStreamPlayer.new()
	_thunder.stream = Sfx.recorded("thunder", null, "ambience")
	add_child(_thunder)


func start() -> void:
	if on:
		return
	on = true
	c.flags.rain = true
	c.ambience.raining = true
	c.ambience.auto_thunder = false   # ours, in step with the lightning
	_next = randf_range(4.0, 7.0)


func _process(delta: float) -> void:
	if not on and c.flags.get("rain", false):
		start()
	# the bolt cutters off the pegboard: the sky opens while you're in the
	# garage, and you hear it on the roof before you step out into it
	if not on and c.flags.get("rain_due", false):
		start()
		c.ui.say("The sky opens. Rain, all at once, hammering every roof.", 3.5)
	if not on and "--rain" in OS.get_cmdline_user_args() and c.t > 2.0:
		start()
	wet = move_toward(wet, 1.0 if on else 0.0, delta / 5.0)
	var outside: bool = not c._indoors()
	# no moon in the storm and no adapting to it: outside, only the torch and
	# the lightning show you anything (indoors the house keeps its moon)
	blind = move_toward(blind, wet if outside else 0.0, delta * 1.5)
	_drops.visible = wet > 0.3 and outside
	_drops.emitting = _drops.visible
	_drops.global_position = c.player.global_position + Vector3(0, 8.5, 0) + c.player.velocity * 0.6
	c.env.fog_density = lerpf(_base_fog, FOG, wet)
	if _torch_range < 0.0:
		_torch_range = c.player.flashlight.spot_range
	c.player.flashlight.spot_range = lerpf(_torch_range, TORCH_RANGE, wet)
	var hunt = c.get("hunt")
	if hunt != null:
		hunt.raining = wet > 0.5
	_darken(wet)
	if on:
		_next -= delta
		if _next <= 0.0:
			_next = randf_range(14.0, 32.0)
			_strike()
	if _flash_t > 0.0:
		_flash_t -= delta
		# a double flicker, then gone
		var k := 1.0 if (_flash_t > 0.22 or (_flash_t > 0.05 and _flash_t < 0.14)) else 0.0
		# the sky and the fog go pale, so anything standing in the yard is a
		# black cut-out against them
		c.env.fog_light_color = c.env.background_color.lerp(Color(0.62, 0.68, 0.85), k)
		c.env.background_color = c.env.background_color.lerp(Color(0.5, 0.55, 0.7), k * 0.9)
		c.sun.light_energy = maxf(c.sun.light_energy, k * 1.4)
		c.sun.light_color = Color(0.7, 0.78, 1.0)
		c.env.ambient_light_energy = maxf(c.env.ambient_light_energy, k * 0.35)
	if _thunder_at >= 0.0:
		_thunder_at -= delta
		if _thunder_at < 0.0 and _thunder.stream != null:
			_thunder.volume_db = (0.0 if outside else -8.0) + randf_range(-3.0, 1.0)
			_thunder.play()


## A bolt on cue (the power cut, the glimpse in the window): flash and
## thunder without starting the rain.
func strike() -> void:
	_flash_t = 0.32
	_thunder_at = randf_range(0.3, 1.2)
	var hunt = c.get("hunt")
	if hunt != null:
		hunt.flash = 0.3


## Lightning: the yard lit end to end for a third of a second. Near ones
## crack straight after; far ones roll in a couple of seconds later.
func _strike() -> void:
	_flash_t = 0.32
	_thunder_at = randf_range(0.3, 2.6)
	var hunt = c.get("hunt")
	if hunt != null:
		hunt.flash = 0.3


## Wet and dark: the creature's flesh and hide go close to black in the rain,
## so it reads as a shape, not a thing you can make out.
func _darken(k: float) -> void:
	for b in get_tree().get_nodes_in_group("creature_bodies"):
		for mt in b.all_mats():
			var m: ShaderMaterial = mt
			if not _flesh.has(m):
				# unset uniforms read back as null: those are the shader's defaults
				var o0 = m.get_shader_parameter("flesh_color")
				var o1 = m.get_shader_parameter("flesh_dark")
				var o2 = m.get_shader_parameter("hide_grey")
				_flesh[m] = [o0 if o0 is Color else Color(0.5, 0.43, 0.4), o1 if o1 is Color else Color(0.17, 0.1, 0.1),
					o2 if o2 is Color else Color(0.47, 0.45, 0.44)]
			var o: Array = _flesh[m]
			m.set_shader_parameter("flesh_color", (o[0] as Color).lerp(DARK_FLESH, k * 0.85))
			m.set_shader_parameter("flesh_dark", (o[1] as Color).lerp(DARK_FLESH, k * 0.85))
			m.set_shader_parameter("hide_grey", (o[2] as Color).lerp(DARK_HIDE, k * 0.8))
