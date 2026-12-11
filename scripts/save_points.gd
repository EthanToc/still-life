class_name SavePoints
extends Node
## Saving in chapter 1 (Ethan chose both, 2026-12-07):
##   journal     Casey's journal, found in her bag. Sit down at a few quiet
##               places (her bed, Walt's desk, the mudroom bench) and write
##               in it: about three seconds with your head down, torch on the
##               page. Anything coming for you breaks it off and nothing is
##               saved, like the save phones in Alien: Isolation.
##   checkpoint  each time a puzzle is solved (a mark in MARKS comes true)
##               the game saves by itself, without a word, once you're safe.
##   F6          carry on from the last save (journal or checkpoint).
## Added by chapter.gd; the saving itself is SaveGame.

const WRITE_SECS := 3.0
## Where you can sit and write: id, where, prompt.
const SPOTS := [
	["journal_bed", Vector3(-4.0, 3.35, -1.4), "Sit on Casey's bed and write"],
	["journal_desk", Vector3(4.6, 0.85, -7.9), "Sit at Walt's desk and write"],
	["journal_bench", Vector3(-5.55, 0.55, -13.4), "Sit on the boot bench and write"],
]
## A solved puzzle, as the item it gives or the flag it sets. Add new
## puzzles here and they get a checkpoint.
## A tool that gets used up needs its "done" flag here too, or the count
## would drop when it's spent and the next checkpoint would be missed.
const MARKS := ["item:cellar_key", "item:bolt_cutters", "item:claw_hammer",
	"flag:open_back", "flag:open_storm", "flag:open_attic", "flag:wound", "flag:light_on", "flag:open_garage", "flag:open_barn", "flag:crawled",
	"item:garage_key", "item:spark_plug", "flag:plugged", "item:fuel_can", "flag:fueled",
	"item:shovel", "item:breaker_handle", "flag:handle_fitted", "flag:gen_on", "flag:steel_open"]
## Lines Casey's journal gets, in your hand, one per save.
const LINES := [
	"Got here. Nobody home. Casey's bed made like a hotel's.",
	"The gate shut on its own. Power's gone. Writing this so someone knows.",
	"I keep counting things in this house. They keep coming out different.",
	"Something walks over the boards when I'm under them. I'm not the only one moving.",
	"If you find this: I came for Casey. I'm still looking.",
]

const _CHASE := preload("res://scripts/chase_fx.gd")
var c: Node
var writing := ""          # spot id while you write
var _t := 0.0
var _marks := 0
var _pending := false      # a checkpoint waiting for a safe moment
var _lines := 0


func _ready() -> void:
	c = get_parent()
	for s in SPOTS:
		c.info.inter.append({"id": s[0], "pos": s[1], "r": 1.6, "prompt": s[2]})
	_marks = _count_marks()
	_lines = int(c.flags.get("journal_lines", 0))
	if SaveGame.exists() and not c.has_node("Opening"):   # not over the drive in
		c.ui.say("F6 (or Esc, then \"Go back to your last save\"): carry on from your last save.", 6.0)


func has_journal() -> bool:
	return c.has("journal")


## Sit down and write (from Chapter._use).
func use(id: String) -> void:
	if writing != "":
		return
	if not has_journal():
		c.ui.say("A quiet place to sit. You've nothing to write in.", 3.0)
		return
	if _danger():
		c.ui.say("Not now. Not with that out there.", 2.5)
		return
	writing = id
	_t = 0.0
	c.player.enabled = false
	c.ui.say("You sit, open Casey's journal and write...", WRITE_SECS)
	c._play(c.snd.cloth, -10.0)


func _process(delta: float) -> void:
	if writing != "":
		_t += delta
		if _danger():
			_stop("Something moves. You snap the journal shut. Nothing written.")
			return
		if _t >= WRITE_SECS:
			var line: String = LINES[mini(_lines, LINES.size() - 1)]
			_lines += 1
			c.flags["journal_lines"] = _lines   # the pause menu shows them
			var ok: bool = c.save_game()
			_stop(("\"" + line + "\"  (Saved)") if ok else "The pen won't write. (Couldn't save)")
		return
	var n := _count_marks()
	if n != _marks:
		_pending = _pending or n > _marks
		_marks = n
	if _pending and not _danger() and not c.ui.reading and c.player.enabled:
		_pending = false
		c.save_game()


func _stop(text: String) -> void:
	writing = ""
	c.player.enabled = true
	c.ui.say(text, 4.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6:
		if SaveGame.exists():
			c.load_game()
		else:
			c.ui.say("No save yet. Write in Casey's journal, or solve something.", 3.0)


func _count_marks() -> int:
	var n := 0
	for m in MARKS:
		var k: String = m.substr(5)
		if (m.begins_with("item:") and c.has(k)) or (m.begins_with("flag:") and c.flags.get(k, false)):
			n += 1
	return n


## Something coming for you: a chase, or the creature out of hiding and close.
func _danger() -> bool:
	var me: Vector3 = c.player.global_position
	for n in c.get_children():
		if n.get_script() == _CHASE and not (n.state in ["idle", "lost"]):
			return true
	var hunt = c.get("hunt")
	if hunt != null and hunt.state == FarmHunt.PLAYING:
		for m in hunt.mimics:
			if m.state in [Mimic.State.CHASING, Mimic.State.CHARGING] \
					or (m.state == Mimic.State.HUNTING and m.global_position.distance_to(me) < 20.0):
				return true
	for b in get_tree().get_nodes_in_group("creature_bodies"):
		if b is Node3D and b.is_visible_in_tree() and (b as Node3D).global_position.distance_to(me) < 8.0 and b.get("eyes_open"):
			return true
	return false
