class_name SaveGame
## Saving and loading chapter 1 (the pattern Cogito uses: each part of the
## game writes its own state into one dictionary and reads it back).
##
##   chapter    Chapter.save_state() / load_state(): story flags, what you
##              carry, batteries, the time of night, where you stand.
##   your hands every Grabbable (doors, drawers, cupboards, things you can
##              carry) by a key made from where it is in the house:
##              Grabbable.save_state() / load_state().
##
## Loading rebuilds the chapter from scratch, replays what the flags say has
## happened (doors forced, hatches up, the power gone) without the sounds,
## then puts every door, drawer and jar back. One slot: user://chapter1.save.
## New things that need saving: give the chapter a flag, or give the
## Grabbable save_state/load_state.

const PATH := "user://chapter1.save"
const VERSION := 1

## Pickups taken by hand this playthrough (their keys): gone again on load.
static var taken: Array = []


static func exists() -> bool:
	return FileAccess.file_exists(PATH)


## Delete the save (the manual journal saves and the auto checkpoints both
## live in this one slot). With `everything` it also forgets what the
## creature learned (user://still_life_brain.json) and what you found
## (user://playthrough.cfg). `brain` is a running game's Brain, if any.
static func delete(everything := false, brain = null) -> void:
	taken = []
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	if everything:
		for p in ["user://playthrough.cfg", "user://still_life_brain.json"]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		if brain != null and brain.has_method("forget"):
			brain.forget()


static func write(chapter: Node) -> bool:
	var grabs := {}
	for g in Grabbable.all:
		if is_instance_valid(g) and g.is_inside_tree():
			var s: Dictionary = g.save_state()
			if not s.is_empty():
				grabs[g.persist_key()] = s
	var data := {
		"version": VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"chapter": chapter.save_state(),
		"grabs": grabs,
		"taken": taken,
	}
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		push_warning("SaveGame: can't write " + PATH)
		return false
	f.store_string(JSON.stringify(_encode(data), "\t"))
	return true


static func read() -> Dictionary:
	if not exists():
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not d is Dictionary or int(d.get("version", 0)) != VERSION:
		return {}
	return _decode(d)


## Put every Grabbable back as the save had it. Call after the chapter has
## replayed its flags (a forced door only becomes a PhysDoor then).
static func restore_grabs(data: Dictionary) -> void:
	var grabs: Dictionary = data.get("grabs", {})
	taken = (data.get("taken", []) as Array).duplicate()
	for g in Grabbable.all.duplicate():
		if (g is Pickup or g is DrawerStash) and is_instance_valid(g) and g.persist_key() in taken:
			g.queue_free()
			continue
		if is_instance_valid(g) and grabs.has(g.persist_key()):
			g.load_state(grabs[g.persist_key()])


static func erase() -> void:
	if exists():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


# JSON has no vectors: store them as tagged arrays and turn them back.
static func _encode(v):
	if v is Vector3:
		return {"_v3": [v.x, v.y, v.z]}
	if v is Dictionary:
		var o := {}
		for k in v:
			if v[k] is Callable or v[k] is Object:
				continue
			o[k] = _encode(v[k])
		return o
	if v is Array:
		return v.map(func(e): return _encode(e))
	return v


static func _decode(v):
	if v is Dictionary:
		if v.has("_v3"):
			return Vector3(v._v3[0], v._v3[1], v._v3[2])
		var o := {}
		for k in v:
			o[k] = _decode(v[k])
		return o
	if v is Array:
		return v.map(func(e): return _decode(e))
	return v
