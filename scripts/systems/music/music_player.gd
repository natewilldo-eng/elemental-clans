class_name MusicPlayer
extends Node
## S5-22: quiet music now and then: one of Haven's own pieces (data/music, written by MusicMaker) at random, then a
## long silence. No piece comes again before the others have been heard. Each player hears their own; nothing is
## sent. How loud is this player's setting (GameSettings.MUSIC_VOLUME, 0 is off).

const DIR := "res://data/music/"
## Seconds before the first piece, and of quiet between pieces: from, to.
const FIRST_GAP := Vector2(25.0, 60.0)
const GAP := Vector2(150.0, 360.0)
## How loud the music is at full volume (linear): under the sounds of the world.
const LOUDEST := 0.5
## Fading in, and out when it is stopped or turned off (seconds).
const FADE := 3.0

## The piece playing, or "".
var playing := ""
## Seconds of quiet left.
var quiet := 0.0
## 0..1, from the setting.
var volume := 0.5

## S6-16: it is the Christmas season: every other piece is a carol, beginning with one.
var christmas := false
## S7-6: a tape is playing near this player: whatever plays by itself fades away, and nothing begins.
var hushed := false
## S10-1: the same in the silent valley (SilenceView).
var silenced := false

var _carol_next := true
var _carols: Array[String] = []
var _bag: Array[String] = []
var _last := ""
var _last_carol := ""
var _level := 0.0
var _stopping := false
var _player := AudioStreamPlayer.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_child(_player)
	_player.finished.connect(_ended)
	_rng.randomize()
	volume = GameSettings.get_float(GameSettings.MUSIC_VOLUME, 0.0, 1.0)
	quiet = _rng.randf_range(FIRST_GAP.x, FIRST_GAP.y)


## Every piece there is.
static func pieces() -> Array[String]:
	var out: Array[String] = []
	for id: String in MusicMaker.PIECES:
		out.append(id)
	return out


## The carols (MusicMaker.CAROLS), heard only in the Christmas season.
static func carols() -> Array[String]:
	var out: Array[String] = []
	for id: String in MusicMaker.CAROLS:
		out.append(id)
	return out


## The next piece: all of them once in a random order before any comes again, and never the same twice running.
func pick() -> String:
	if christmas:
		_carol_next = not _carol_next
		if not _carol_next:
			if _carols.is_empty():
				_carols = _mixed(carols(), _last_carol)
			_last_carol = _carols.pop_back()
			return _last_carol
	if _bag.is_empty():
		_bag = _mixed(pieces(), _last)
	_last = _bag.pop_back()
	return _last


## `list` in a random order, `last` not at its end (which is taken first).
func _mixed(list: Array[String], last: String) -> Array[String]:
	for i in range(list.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var held := list[i]
		list[i] = list[j]
		list[j] = held
	if list[-1] == last:
		list.push_front(list.pop_back())
	return list


## Sets how loud (0..1) and remembers it.
func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	GameSettings.set_value(GameSettings.MUSIC_VOLUME, volume)


## Goes on to another piece now.
func next() -> void:
	quiet = 0.0
	_stopping = playing != ""


func _process(delta: float) -> void:
	if playing == "":
		quiet -= delta
		if quiet <= 0.0 and volume > 0.0 and not hushed and not silenced:
			_start(pick())
		return
	var target := 0.0 if _stopping or volume <= 0.0 or hushed or silenced else 1.0
	_level = move_toward(_level, target, delta / FADE)
	_player.volume_db = linear_to_db(maxf(_level * volume * LOUDEST, 0.0001))
	if _level <= 0.0 and target == 0.0:
		var again := quiet if _stopping else 0.0
		_player.stop()
		_ended()
		quiet = again if _stopping else quiet
		_stopping = false


func _start(id: String) -> void:
	var stream := load(DIR + id + ".res") as AudioStream
	if stream == null:
		quiet = GAP.x
		return
	playing = id
	_level = 0.0
	_stopping = false
	_player.stream = stream
	_player.volume_db = -80.0
	_player.play()


func _ended() -> void:
	playing = ""
	_player.stream = null
	quiet = _rng.randf_range(GAP.x, GAP.y)
