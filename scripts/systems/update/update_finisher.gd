class_name UpdateFinisher
extends Node
## S5-37: in a game started from a fresh update: when it has run for a moment, puts it in the place of the old one
## (GameUpdate.finish). The old game may still be closing, so it tries a few times.

const AFTER := 4.0
const TRIES := 10

var _wait := AFTER
var _tries := 0


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 2.0
	_tries += 1
	var done := GameUpdate.finish(GameUpdate.folder(), GameUpdate.build(), GameUpdate.public_key())
	if done or _tries >= TRIES:
		print("UpdateFinisher: build %d %s" % [GameUpdate.build(), "is in place" if done else "could not be put in place: it is offered again next time"])
		queue_free()
