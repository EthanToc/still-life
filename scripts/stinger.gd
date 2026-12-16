class_name Stinger
extends Node
## Horror stingers for sighting the creature (Ethan, 2026-12-16): a swell or
## hit in your head the moment you actually see it. Recorded layers only
## (tools/audio_build/sting.mjs, audio/sting/), no synthesis.
##
## Rules (pacing doc: rare, truthful, never a free tell):
## - fires on what the PLAYER sees, never on proximity: the creature must be in
##   view (beam on it, the same test the AI uses) and in a form that is not a
##   disguise (HIDING never counts, so an unnoticed prop stays unnoticed)
## - the very first sighting is the big one (once per save); later sightings
##   are quiet, far apart, and softer the further away it is
## - "catch" = caught mid-move (short, sharp), "tell" = a stared-at disguise
##   gives itself away; both only when you are looking
## - one global cooldown so two never stack, and none while it is already
##   chasing you (the chase has its own score)

const SEE_HOLD := 0.3        # seconds in view before it registers
const GAP := 25.0            # between any two stingers
const SIGHT_GAP := 90.0      # between ordinary sightings
const VOL := {"first": -1.0, "catch": -3.0, "sight": -3.0, "tell": -4.0}
const TRUE_FORM := [Mimic.State.WATCHING, Mimic.State.HUNTING, Mimic.State.CRAWLING, Mimic.State.CHARGING]

var game: FarmHunt
var _since := 999.0
var _since_sight := 999.0
var _seen_t := {}
var _prev := {}
var _streams := {}


func setup(g: FarmHunt) -> void:
	game = g


func tick(delta: float) -> void:
	_since += delta
	_since_sight += delta
	for m in game.mimics:
		if not is_instance_valid(m):
			continue
		var was: int = _prev.get(m, -1)
		_prev[m] = m.state
		if game.player.hidden != "" or m.in_run:
			_seen_t[m] = 0.0
			continue
		var seen := game.is_mimic_seen(m)
		# a stared-at disguise gives itself away (hiding, then not, with you looking)
		if seen and was == Mimic.State.HIDING and m.state in [Mimic.State.CHASING, Mimic.State.HUNTING]:
			_fire("tell", m)
		if seen and m.state in TRUE_FORM:
			_seen_t[m] = _seen_t.get(m, 0.0) + delta
			if _seen_t[m] >= SEE_HOLD:
				_fire("first" if not _had_first() else "sight", m)
		else:
			_seen_t[m] = 0.0


## Caught in the act (FarmHunt.on_caught_in_act): only if you are looking.
func caught(m: Mimic = null) -> void:
	for x in game.mimics:
		if is_instance_valid(x) and (m == null or x == m) and x.state == Mimic.State.CAUGHT_OUT:
			if game.is_mimic_seen(x) and game.player.hidden == "":
				_fire("catch", x)
			return


func _had_first() -> bool:
	return bool(game.c.flags.get("sting_first", false))


func _fire(kind: String, m: Mimic) -> void:
	if _since < GAP:
		return
	if kind == "sight":
		if _since_sight < SIGHT_GAP or m.state == Mimic.State.CHASING:
			return
	if kind == "tell" and not _had_first():
		kind = "first"
	if kind == "first":
		game.c.flags["sting_first"] = true
	_since = 0.0
	if kind != "catch":
		_since_sight = 0.0
	var d: float = game.player.camera.global_position.distance_to(m.global_position + Vector3(0, 0.8, 0))
	var db: float = VOL[kind] - (0.0 if kind in ["first", "catch"] else clampf((d - 5.0) * 0.5, 0.0, 6.0))
	var p := AudioStreamPlayer.new()
	p.stream = _stream(kind)
	if p.stream == null:
		p.queue_free()
		return
	p.volume_db = db - (3.0 if game.raining else 0.0)
	p.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	game._note("stinger: " + kind)


func _stream(kind: String) -> AudioStream:
	if not _streams.has(kind):
		_streams[kind] = Sfx.recorded(kind, null, "sting")
	return _streams[kind]


## The scripted sightings (the lamp unfolding in the window, the hall lamp you
## catch half out of its shape): the strongest one, once per save.
static func scripted_first(chapter: Node, parent: Node) -> void:
	if chapter.flags.get("sting_first", false):
		return
	chapter.flags["sting_first"] = true
	var st: AudioStream = Sfx.recorded("first", null, "sting")
	if st == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.volume_db = VOL["first"]
	p.bus = &"Effects" if AudioServer.get_bus_index("Effects") >= 0 else &"Master"
	parent.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
