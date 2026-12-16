class_name MenuMusic
extends AudioStreamPlayer
## The title-menu song (audio/music/menu.ogg): fades in when the title opens and
## out when the game starts. Silent if the file is missing. It stops before the
## chapter's own ambience takes over.

const PATH := "res://audio/music/menu.ogg"
const LEVEL_DB := -14.0

var _tw: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(PATH):
		stream = load(PATH)
		if stream is AudioStreamOggVorbis:
			stream.loop = true
	volume_db = -60.0


func fade_in(secs := 4.0) -> void:
	if stream == null or playing:
		return
	volume_db = -60.0
	play()
	_fade(LEVEL_DB, secs)


func fade_out(secs := 2.5) -> void:
	if not playing:
		return
	_fade(-60.0, secs)
	_tw.tween_callback(stop)


func _fade(to_db: float, secs: float) -> void:
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "volume_db", to_db, secs)
