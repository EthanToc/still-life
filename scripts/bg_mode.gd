extends Node
## Autoload "Bg". `godot --audio-driver Dummy -- --bg ...` is for test and render
## runs on a PC somebody is using: no sound, no mouse capture, and a window that
## sits off screen and never takes focus. Frames still render, so stills work.
## Use --headless instead whenever nothing needs to be drawn.

var on := "--bg" in OS.get_cmdline_user_args()


func _enter_tree() -> void:
	if not on:
		return
	AudioServer.set_bus_mute(0, true)
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_MOUSE_PASSTHROUGH, true)
	DisplayServer.window_set_position(Vector2i(-10000, -10000))


## Every mouse capture or warp goes through this: false in a background run.
func may_grab() -> bool:
	return not on
