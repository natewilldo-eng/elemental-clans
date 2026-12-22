class_name LanGames
extends Node
## S5-25: finding games on the home network without typing an address. The main menu asks everyone on the network
## (a small broadcast every ASK_SECONDS); a PC hosting a world answers with its host's name, how many play and the
## port to join. A guest's PC only ever hears answers to its own question, so its firewall need not be opened.
##
##   question  "HAVEN?"                                  to UDP ports PORTS
##   answer    {haven, name, players, max, port, protocol}  as JSON, back to who asked
##
## Nothing else is told, and only to addresses on a home network. Joining is as ever: the host checks everything.

## The menu's list changed (`games`).
signal found_changed

const PORTS: Array[int] = [7778, 7779, 7780]
const ASK := "HAVEN?"
const ASK_SECONDS := 1.5
## A game not heard from for this long is gone.
const GONE_SECONDS := 5.0
const MOST_GAMES := 12
const MOST_BYTES := 512
## A host answers the same address at most this often (milliseconds).
const ANSWER_MSEC := 400

## HOST. Callable() -> Dictionary {name, players, max, port, protocol}. Set: answers questions; not set: asks.
var about: Callable
## MENU. "address:port" -> {address, port, name, players, max, protocol, age}.
var games: Dictionary = {}

var _udp := PacketPeerUDP.new()
var _since := 1000.0
var _last_answer: Dictionary = {}


func _ready() -> void:
	if about.is_valid():
		for port in PORTS:  # (the next one, if another copy on this PC has it)
			if _udp.bind(port) == OK:
				return
		print("LanGames: no free port: guests must type the address")
		set_process(false)
	else:
		_udp.set_broadcast_enabled(true)
		if _udp.bind(0) != OK:
			set_process(false)


func _exit_tree() -> void:
	_udp.close()


func _process(delta: float) -> void:
	if about.is_valid():
		_answer_all()
		return
	_since += delta
	if _since >= ASK_SECONDS:
		_since = 0.0
		for to in ask_addresses(IP.get_local_addresses()):
			for port in PORTS:
				if _udp.set_dest_address(to, port) == OK:
					_udp.put_packet(ASK.to_utf8_buffer())
	var changed := age(delta)
	while _udp.get_available_packet_count() > 0:
		var data := _udp.get_packet()
		changed = take_answer(data, _udp.get_packet_ip()) or changed
	if changed:
		found_changed.emit()


func _answer_all() -> void:
	for i in 32:
		if _udp.get_available_packet_count() <= 0:
			return
		var data := _udp.get_packet()
		var ip := _udp.get_packet_ip()
		var port := _udp.get_packet_port()
		var now := Time.get_ticks_msec()
		if data != ASK.to_utf8_buffer() or not is_home_address(ip) or now - int(_last_answer.get(ip, -100000)) < ANSWER_MSEC:
			continue
		if _last_answer.size() > 256:
			_last_answer.clear()
		_last_answer[ip] = now
		var d: Dictionary = about.call()
		d["haven"] = 1
		if _udp.set_dest_address(ip, port) == OK:
			_udp.put_packet(JSON.stringify(d).to_utf8_buffer())


## MENU. An answer from `ip`. True if the list looks different now.
func take_answer(data: PackedByteArray, ip: String) -> bool:
	if data.size() > MOST_BYTES or not is_home_address(ip):
		return false
	var d: Variant = JsonUtil.parse(data.get_string_from_utf8())
	if not d is Dictionary or JsonUtil.int_or(d.get("haven"), 0) != 1 or not d.get("name") is String:
		return false
	var port := JsonUtil.int_or(d.get("port"), 0)
	if port < 1 or port > 65535:
		return false
	var g := {"address": ip, "port": port, "name": (d.name as String).strip_escapes().left(24), "players": clampi(JsonUtil.int_or(d.get("players"), 1), 1, 99),
		"max": clampi(JsonUtil.int_or(d.get("max"), 1), 1, 99), "protocol": JsonUtil.int_or(d.get("protocol"), 0), "id": str(d.get("id", "")).left(32), "age": 0.0}
	# A PC with two networks (or this very PC) answers from several addresses: one line is enough.
	for key: String in games:
		if key != "%s:%d" % [ip, port] and g.id != "" and games[key].id == g.id:
			games[key].age = 0.0
			var same: bool = games[key].players == g.players
			games[key].players = g.players
			return not same
	var k := "%s:%d" % [ip, port]
	if not games.has(k) and games.size() >= MOST_GAMES:
		return false
	var before: Dictionary = games.get(k, {})
	games[k] = g
	return before.is_empty() or before.players != g.players or before.name != g.name


## MENU. Lets `delta` seconds pass. True if a game has gone.
func age(delta: float) -> bool:
	var gone := false
	for key: String in games.keys():
		games[key].age += delta
		if games[key].age > GONE_SECONDS:
			games.erase(key)
			gone = true
	return gone


## Where to ask: this PC, and everyone on each home network it is on.
static func ask_addresses(mine: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray(["127.0.0.1", "255.255.255.255"])
	for a in mine:
		if is_home_address(a) and not a.begins_with("127."):
			var all := a.substr(0, a.rfind(".")) + ".255"
			if not out.has(all):
				out.append(all)
	return out


## True for this PC and for addresses only a home network uses.
static func is_home_address(a: String) -> bool:
	var p := a.split(".")
	if p.size() != 4:
		return false
	return p[0] == "127" or p[0] == "10" or (p[0] == "192" and p[1] == "168") or (p[0] == "169" and p[1] == "254") \
		or (p[0] == "172" and p[1].to_int() >= 16 and p[1].to_int() <= 31)
