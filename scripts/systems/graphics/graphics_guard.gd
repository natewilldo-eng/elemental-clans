class_name GraphicsGuard
extends Node
## Notices when this PC's graphics driver has crashed (the "device" is lost). Nothing can be drawn after that, and
## Godot 4.4 cannot get it back: the picture stays frozen while the game writes errors until the disk is full. So: save
## as when the window is closed, say goodbye to the others, start on Low next time, say what happened in a plain
## Windows message (that needs no graphics) and close.
##
## Every CHECK_SECONDS it asks the driver for a tiny buffer, which a lost device refuses. Nothing to check without a
## RenderingDevice (headless, tests).

const CHECK_SECONDS := 2.0
## Refused this many times in a row: lost.
const STRIKES := 2

## Callable() -> bool: does the driver still answer? Tests replace it.
var probe: Callable = _driver_answers
## Callable(message: String): shows it (waiting until it is closed) and ends the game. Tests replace it.
var stop: Callable = _show_and_end

var _strikes := 0
var _since := 0.0
var _over := false


func _process(delta: float) -> void:
	_since += delta
	if _since >= CHECK_SECONDS:
		_since = 0.0
		check()


## Asks once. Returns true if the driver is lost (and has dealt with it).
func check() -> bool:
	if _over:
		return true
	_strikes = 0 if probe.call() else _strikes + 1
	if _strikes < STRIKES:
		return false
	_over = true
	push_error("GraphicsGuard: the graphics driver stopped answering; closing")
	var was_low := GraphicsQuality.current() == GraphicsQuality.LOW
	GraphicsQuality.save(GraphicsQuality.LOW)
	if is_inside_tree():
		get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)  # a host's world is saved, as on closing
		if multiplayer.has_multiplayer_peer():
			multiplayer.multiplayer_peer.close()  # the others need not wait for us
	stop.call(Strings.t("graphics.lost_on_low" if was_low else "graphics.lost"))
	return true


static func _driver_answers() -> bool:
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		return true
	var buffer := rd.storage_buffer_create(16)
	if not buffer.is_valid():
		return false
	rd.free_rid(buffer)
	return true


## (Killed, not quit: tidying up after a lost device can hang.)
static func _show_and_end(message: String) -> void:
	OS.alert(message, Strings.t("graphics.lost_title"))
	OS.kill(OS.get_process_id())
