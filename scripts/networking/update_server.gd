class_name UpdateServer
extends Node
## S5-37 (host): hands the packaged game to guests who have an older one (GameUpdate). On TCP, on the number the game
## itself uses on UDP. This little protocol must stay the same for ever: old versions talk to new ones with it.
##
##   guest  "HAVEN-UPDATE ASK\n"   host  the signed note as one line (or an empty line: nothing to hand on)
##   guest  "HAVEN-UPDATE GET\n"   host  the bytes of Haven.pck
##
## Only addresses on a home network are answered, and there is nothing else to ask for.

const HELLO := "HAVEN-UPDATE "
const MOST_GUESTS := 8
## Bytes a guest is sent per frame at most, so hosting stays smooth.
const PER_FRAME := 192 * 1024
const IDLE_SECONDS := 20.0

## {note, pack} (GameUpdate.offer), or {}.
var offer: Dictionary = {}

var _tcp := TCPServer.new()
var _guests: Array[Dictionary] = []  # {peer, line, file, left, rest, idle}


## Starts answering on `port`. The world works without it.
func open(port: int) -> Error:
	var err := _tcp.listen(port)
	if err != OK:
		print("UpdateServer: cannot listen on port %d: guests with an older version need the zip" % port)
	return err


func _exit_tree() -> void:
	_tcp.stop()
	for g in _guests:
		(g.peer as StreamPeerTCP).disconnect_from_host()
	_guests.clear()


func _process(delta: float) -> void:
	while _tcp.is_listening() and _tcp.is_connection_available():
		var p := _tcp.take_connection()
		if _guests.size() >= MOST_GUESTS or not LanGames.is_home_address(p.get_connected_host().trim_prefix("::ffff:")):
			p.disconnect_from_host()
			continue
		_guests.append({"peer": p, "line": "", "file": null, "left": 0, "rest": PackedByteArray(), "idle": 0.0})
	for g in _guests.duplicate():
		if not _serve(g, delta):
			(g.peer as StreamPeerTCP).disconnect_from_host()
			_guests.erase(g)


## False when done with guest `g`.
func _serve(g: Dictionary, delta: float) -> bool:
	var p: StreamPeerTCP = g.peer
	p.poll()
	g.idle += delta
	if p.get_status() != StreamPeerTCP.STATUS_CONNECTED or g.idle > IDLE_SECONDS:
		return false
	var n := mini(p.get_available_bytes(), 64)
	if n > 0 and g.file == null:
		g.line += (p.get_data(n)[1] as PackedByteArray).get_string_from_ascii()
		if (g.line as String).length() > 64:
			return false
	while g.file == null and (g.line as String).contains("\n"):
		var said: String = (g.line as String).get_slice("\n", 0).strip_edges()
		g.line = (g.line as String).substr((g.line as String).find("\n") + 1)
		g.idle = 0.0
		if said == HELLO + "ASK":
			p.put_data((str(offer.get("note", "")) + "\n").to_utf8_buffer())
		elif said == HELLO + "GET" and not offer.is_empty():
			var f := FileAccess.open(offer.pack, FileAccess.READ)
			if f == null:
				return false
			g.file = f
			g.left = f.get_length()
		else:
			return false
	if g.file != null:
		if (g.rest as PackedByteArray).is_empty() and g.left > 0:
			g.rest = (g.file as FileAccess).get_buffer(mini(g.left, PER_FRAME))
			g.left -= (g.rest as PackedByteArray).size()
			if (g.rest as PackedByteArray).is_empty():
				return false
		if not (g.rest as PackedByteArray).is_empty():
			var sent := p.put_partial_data(g.rest)
			if sent[0] != OK:
				return false
			if int(sent[1]) > 0:
				g.idle = 0.0
				g.rest = (g.rest as PackedByteArray).slice(int(sent[1]))
	return true  # (the guest closes the line when it has everything)
