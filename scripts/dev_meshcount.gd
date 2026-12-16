extends Node
## Dev only: `-- --meshcount` prints how many mesh instances the chapter holds, by mesh type, then quits.

func _ready() -> void:
	await get_tree().create_timer(4.0).timeout
	var by := {}
	var total := 0
	for mi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var k: String = (mi as MeshInstance3D).mesh.get_class() if (mi as MeshInstance3D).mesh else "none"
		by[k] = int(by.get(k, 0)) + 1
		total += 1
	print("MESHCOUNT total=", total, " ", by)
	get_tree().quit()
