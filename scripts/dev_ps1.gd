extends Node
## Dev only: the creature in its disguise spots, under each look to try
## (GameSettings: ps1, tight_torch, edge_dither, clutter, skin_match, lens),
## torch-lit and in the dark, and how much of the frame it shows up in.
## `godot -- --ps1look --nohunt --freezefilm --out=DIR [--only=cfg1,cfg2]`
## Each view is saved twice (creature there / creature hidden) and diffed at
## the game's own size: `footprint` = share of the frame that changed more than
## 6% in luminance, `contrast` = mean luminance change over that footprint.
## Writes DIR/metrics.csv.

var c: Node
var out := "/tmp/ps1look"
var body: CreatureBody
var only: Array = []

const CONFIGS := {
	"_warm": {},
	"0_current": {},
	"1_ps1": {"ps1": true},
	"2_tight_torch": {"tight_torch": true},
	"3_edge_dither": {"edge_dither": true},
	"4_clutter": {"clutter": true},
	"5_skin_match": {"skin_match": true},
	"6_lens": {"lens": true},
	"7_all": {"ps1": true, "tight_torch": true, "edge_dither": true, "clutter": true, "skin_match": true, "lens": true},
}
# kind, spot position (farm.gd _spot), height to look at
const SPOTS := [
	["lamp", Vector3(5.1, 0, -1.1), 1.25],
	["coat_rack", Vector3(0.75, 0, -1.4), 1.25],
	["armchair", Vector3(5.2, 0, -2.2), 0.5],
	["plant", Vector3(2.8, 0, -4.5), 1.0],
]


func _ready() -> void:
	c = get_parent()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	_run()


func _apply_cfg(cfg: Dictionary) -> void:
	GameSettings.ps1 = cfg.get("ps1", false)
	GameSettings.tight_torch = cfg.get("tight_torch", false)
	GameSettings.edge_dither = cfg.get("edge_dither", false)
	GameSettings.clutter = cfg.get("clutter", false)
	GameSettings.skin_match = cfg.get("skin_match", false)
	GameSettings.lens = cfg.get("lens", false)
	GameSettings.apply()


func _shot(name: String, wait := 0.5) -> Image:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var img := get_tree().root.get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	return img


func _run() -> void:
	await get_tree().create_timer(12.0).timeout
	c.flags.open = true
	c.flags.gate_closed = true
	c.flags.power_cut = true
	c._set_power(false)
	c.night = 1.0
	c.t = 999.0
	c.ui.visible = false
	var p: Player = c.player
	body = CreatureBody.new()
	c.world.add_child(body)
	var csv := FileAccess.open(out + "/metrics.csv", FileAccess.WRITE)
	csv.store_line("config,spot,light,footprint_pct,contrast")
	for cfg_name in CONFIGS:
		if not only.is_empty() and not (cfg_name in only) and cfg_name != "_warm":
			continue
		_apply_cfg(CONFIGS[cfg_name])
		for sp in SPOTS:
			var kind: String = sp[0]
			var pos: Vector3 = sp[1]
			# the spot's view point
			var view := pos + Vector3(-3.0, 0.05, 0.0)
			for s in c.info.spots:
				if (s.pos as Vector3).distance_to(pos) < 0.01:
					view = s.view
					view.y += 0.05
			body.set_skin(Poses.skin(kind))
			body.set_disguise(kind)
			body.eyes_open = false
			for m in body.all_mats():
				m.set_shader_parameter("flesh_cut", -1000.0)
			body.apply(Poses.get_pose(kind))
			var f := view - pos
			f.y = 0.0
			body.global_position = pos
			body.rotation.y = atan2(f.x, f.z)
			for light in ["torch", "dark"]:
				p.global_position = view
				p.velocity = Vector3.ZERO
				var to := pos + Vector3(0, sp[2], 0) - (view + Vector3(0, 1.6, 0))
				p.yaw = atan2(-to.x, -to.z)
				p.pitch = atan2(to.y, Vector2(to.x, to.z).length())
				p.light_on = light == "torch"
				p.cooldown = 0.0
				c.dark_adapt = 0.0 if light == "torch" else 1.0
				RenderingServer.global_shader_parameter_set("dark_adapt", c.dark_adapt)
				body.visible = true
				await get_tree().create_timer(2.0).timeout
				p._snap_flashlight()
				var a := await _shot("%s__%s_%s" % [cfg_name, kind, light], 0.7)
				body.visible = false
				var b := await _shot("%s__%s_%s_empty" % [cfg_name, kind, light], 0.2)
				body.visible = true
				var m := _diff(a, b)
				csv.store_line("%s,%s,%s,%.2f,%.3f" % [cfg_name, kind, light, m[0], m[1]])
				csv.flush()
	csv.close()
	get_tree().quit()


func _diff(a: Image, b: Image) -> Array:
	a = a.duplicate()
	b = b.duplicate()
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	a.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	b.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	var n := 0
	var sum := 0.0
	for y in 180:
		for x in 320:
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var d := absf(ca.get_luminance() - cb.get_luminance())
			if d > 0.06:
				n += 1
				sum += d
	return [100.0 * n / (320.0 * 180.0), sum / maxf(n, 1)]
