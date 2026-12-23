class_name UpdateClient
extends Node
## S5-37 (guest): asks a host whether it has a newer game, and fetches it (UpdateServer, GameUpdate). Nothing is kept
## that is not signed and whole.

## The answer to ask(): what the host's note says (GameUpdate.read_note), or {} (no answer, nothing, or not signed).
signal answered(manifest: Dictionary)
## 0..1 while fetching.
signal progress(part: float)
## The files are saved (GameUpdate.new_pack), or `ok` is false.
signal fetched(ok: bool)

const ASK_SECONDS := 2.5
const STALL_SECONDS := 15.0

var key: CryptoKey
var dir := ""

var _peer: StreamPeerTCP
var _state := ""  # "", "ask", "get"
var _said := false
var _waited := 0.0
var _got := PackedByteArray()
var _note := ""
var _manifest: Dictionary = {}
var _address := ""
var _port := 0
var _file: FileAccess
var _bytes := 0


func ask(address: String, port: int) -> void:
	_address = address
	_port = port
	_connect_to("ask")


## Fetches what the last answer offered.
func fetch() -> void:
	if _manifest.is_empty():
		fetched.emit(false)
		return
	_file = FileAccess.open(_part(), FileAccess.WRITE)
	if _file == null:
		fetched.emit.call_deferred(false)
		return
	_bytes = 0
	_connect_to("get")


## Stops whatever it is doing, without a signal.
func stop() -> void:
	_state = ""
	if _peer != null:
		_peer.disconnect_from_host()
		_peer = null
	if _file != null:
		_file.close()
		_file = null
		DirAccess.remove_absolute(_part())


func _part() -> String:
	return GameUpdate.new_pack(dir, int(_manifest.build)) + ".part"


func _exit_tree() -> void:
	stop()


func _connect_to(state: String) -> void:
	if _peer != null:
		_peer.disconnect_from_host()
	_peer = StreamPeerTCP.new()
	_state = state
	_said = false
	_waited = 0.0
	_got = PackedByteArray()
	if _peer.connect_to_host(_address, _port) != OK:
		_fail.call_deferred()


func _process(delta: float) -> void:
	if _state == "":
		return
	_waited += delta
	_peer.poll()
	var status := _peer.get_status()
	if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE \
			or _waited > (ASK_SECONDS if _state == "ask" else STALL_SECONDS):
		_fail()
		return
	if status != StreamPeerTCP.STATUS_CONNECTED:
		return
	if not _said:
		_said = true
		_peer.put_data((UpdateServer.HELLO + ("ASK" if _state == "ask" else "GET") + "\n").to_ascii_buffer())
	var n := _peer.get_available_bytes()
	if n <= 0:
		return
	var data: PackedByteArray = _peer.get_data(n)[1]
	if _state == "ask":
		_got.append_array(data)
		var end := _got.find(10)
		if end >= 0:
			_note = _got.slice(0, end).get_string_from_utf8()
			_manifest = GameUpdate.read_note(_note, key)
			stop()
			answered.emit(_manifest)
		elif _got.size() > GameUpdate.MOST_NOTE:
			_fail()
		return
	_waited = 0.0
	_bytes += data.size()
	if _bytes > int(_manifest.size):
		_fail()
		return
	_file.store_buffer(data)
	progress.emit(float(_bytes) / float(_manifest.size))
	if _bytes == int(_manifest.size):
		_finish()


func _finish() -> void:
	_file.close()
	_file = null
	_state = ""
	_peer.disconnect_from_host()
	_peer = null
	var to := GameUpdate.new_pack(dir, int(_manifest.build))
	var ok: bool = FileAccess.get_sha256(_part()) == str(_manifest.sha256)
	if ok:
		var f := FileAccess.open(to + ".json", FileAccess.WRITE)
		ok = f != null and f.store_string(_note) and DirAccess.rename_absolute(_part(), to) == OK
	if not ok:
		DirAccess.remove_absolute(_part())
	fetched.emit(ok)


func _fail() -> void:
	var was := _state
	if was == "":
		return
	stop()
	if was == "ask":
		_manifest = {}
		answered.emit({})
	else:
		fetched.emit(false)
