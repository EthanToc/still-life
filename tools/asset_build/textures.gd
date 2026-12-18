extends SceneTree
## Turns the downloaded CC0 colour maps into small grey detail textures
## (16 texels per metre, mean 0.5). The game keeps its own palette: the shader
## multiplies a material's colour by twice the texture's grey.
## godot --headless --path <project> --script res://tools/asset_build/textures.gd -- <download folder>

const SPREAD := 0.1   # how strong the detail is, unless assets.json says


func _initialize() -> void:
	var src: String = OS.get_cmdline_user_args()[0]
	var list: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/asset_build/assets.json"))
	DirAccess.make_dir_recursive_absolute("res://art/cc0/tex")
	for name in list.textures:
		var im := Image.load_from_file("%s/tex/%s.jpg" % [src, name])
		var px := int(round(float(list.textures[name].metres) * 16.0))
		im.resize(px, px, Image.INTERPOLATE_LANCZOS)
		var lum := PackedFloat32Array()
		var mean := 0.0
		for y in px:
			for x in px:
				var v := im.get_pixel(x, y).get_luminance()
				lum.append(v)
				mean += v
		mean /= lum.size()
		var dev := 0.0
		for v in lum:
			dev += (v - mean) * (v - mean)
		dev = maxf(sqrt(dev / lum.size()), 0.001)
		var out := Image.create(px, px, false, Image.FORMAT_L8)
		for i in lum.size():
			var v := clampf(0.5 + (lum[i] - mean) * float(list.textures[name].get("spread", SPREAD)) / dev, 0.08, 0.85)
			out.set_pixel(i % px, i / px, Color(v, v, v))
		out.save_png("res://art/cc0/tex/%s.png" % name)
		print(name, " ", px)
	quit()
