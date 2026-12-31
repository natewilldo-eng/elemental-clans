extends "res://tests/base_test.gd"

## T3: hello handshake checks, menu input, strings, spawn points, and local vs remote players.
## The real two-peer connection is exercised by running two copies (see docs/EDIT_PROTOCOL.md).

const MM := preload("res://scripts/autoload/multiplayer_manager.gd")
const Menu := preload("res://scripts/ui/main_menu.gd")
const ID_A := "a1b2c3d4e5f60718"
const ID_B := "ffeeddccbbaa9988"


func test_hello_accepts_only_the_same_protocol_version() -> void:
	assert_eq(MM.check_hello(MM.PROTOCOL_VERSION, ID_A, []), {})
	for bad in [MM.PROTOCOL_VERSION + 1, 0, -1, "1", null, 1.5, [1]]:
		var r := MM.check_hello(bad, ID_A, [])
		assert_eq(r.get("key"), "net.version_mismatch", "refuses %s" % str(bad))
		assert_eq(r.params.host, str(MM.PROTOCOL_VERSION))


func test_hello_needs_a_player_id_not_already_in_the_game() -> void:
	for bad in [null, "", "short", 12345678, "has space in it", "x".repeat(65), "caf\u00e9-caf\u00e9-caf\u00e9"]:
		assert_eq(MM.check_hello(MM.PROTOCOL_VERSION, bad, []).get("key"), "net.bad_player_id", "refuses %s" % str(bad))
	assert_eq(MM.check_hello(MM.PROTOCOL_VERSION, ID_A, [ID_B]), {}, "a different player is fine")
	assert_eq(MM.check_hello(MM.PROTOCOL_VERSION, ID_A, [ID_B, ID_A]).get("key"), "net.same_player",
		"the same copy of the game cannot join twice")
	# A version mismatch is reported first, so an older game gets the readable version message.
	assert_eq(MM.check_hello(MM.PROTOCOL_VERSION + 1, null, []).get("key"), "net.version_mismatch")
	for key in ["net.bad_player_id", "net.same_player"]:
		assert_true(Strings.has(key), key)


func test_player_id_is_made_once_and_kept() -> void:
	var old_path := GameSettings.path
	var old_override := GameSettings.override_id
	GameSettings.path = "user://test_settings_player_id.cfg"
	GameSettings.override_id = ""
	DirAccess.remove_absolute(GameSettings.path)
	var first := GameSettings.local_player_id()
	assert_true(GameSettings.is_valid_id(first), first)
	assert_eq(GameSettings.local_player_id(), first, "the same ID every time")
	assert_true(GameSettings.new_id() != first, "a new ID is random")
	GameSettings.override_id = ID_B
	assert_eq(GameSettings.local_player_id(), ID_B, "--player-id wins")
	GameSettings.override_id = "bad id"
	assert_eq(GameSettings.local_player_id(), first, "an unusable override is ignored")
	DirAccess.remove_absolute(GameSettings.path)
	GameSettings.path = old_path
	GameSettings.override_id = old_override



func test_the_player_name_is_kept_between_launches() -> void:
	var old_path := GameSettings.path
	GameSettings.path = "user://test_settings_player_name.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	assert_eq(GameSettings.saved_name(), "", "nothing saved yet")
	var first: Menu = Menu.new()
	first._build()
	assert_eq(first._name_edit.text, Strings.t("ui.default_player_name"), "the default the first time")
	first._name_edit.text = "  Ada  "
	first._remember_name()
	first.free()
	assert_eq(GameSettings.saved_name(), "Ada")
	var next: Menu = Menu.new()
	next._build()
	assert_eq(next._name_edit.text, "Ada", "the menu offers the saved name next launch")
	next._name_edit.text = "   "
	next._remember_name()
	assert_eq(GameSettings.saved_name(), "Ada", "a blank name does not replace it")
	next._name_edit.text = "Testing2"
	next._name_from_cmdline = true
	next._remember_name()
	assert_eq(GameSettings.saved_name(), "Ada", "a --name= from the command line is not saved")
	next.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	GameSettings.path = old_path

func test_refusal_message_is_readable() -> void:
	var r := MM.check_hello(9999, ID_A, [])
	var text := Strings.t(r.key, r.params)
	assert_true(text.contains("9999") and text.contains(str(MM.PROTOCOL_VERSION)), text)
	assert_false(text.contains("{"), "every placeholder filled: " + text)


func test_display_names_are_cleaned() -> void:
	assert_eq(MM.clean_name("  Ada  "), "Ada")
	assert_eq(MM.clean_name(""), Strings.t("ui.default_player_name"))
	assert_eq(MM.clean_name("   "), Strings.t("ui.default_player_name"))
	assert_eq(MM.clean_name("x".repeat(100)).length(), MM.MAX_NAME_LENGTH)
	assert_eq(MM.clean_name("a\nb\tc"), "abc")


func test_port_field_parsing() -> void:
	assert_eq(Menu.parse_port("7777"), 7777)
	assert_eq(Menu.parse_port(" 1 "), 1)
	assert_eq(Menu.parse_port("65535"), 65535)
	for bad in ["", "0", "65536", "-5", "77a", "7.5"]:
		assert_eq(Menu.parse_port(bad), -1, "rejects '%s'" % bad)


func test_every_string_key_used_in_scripts_exists() -> void:
	var re := RegEx.create_from_string("Strings\\.t\\(\"([a-z_.]+)\"")
	var keys := {}
	for path in _scripts("res://scripts"):
		for m in re.search_all(FileAccess.get_file_as_string(path)):
			keys[m.get_string(1)] = path
	assert_true(keys.size() >= 10, "found the menu and network keys (%d)" % keys.size())
	for k in keys:
		assert_true(Strings.has(k), "%s (used in %s) is missing from data/strings.json" % [k, keys[k]])
	# Keys the host sends to clients by name.
	assert_true(Strings.has("net.version_mismatch"))


func test_missing_string_shows_its_key() -> void:
	assert_eq(Strings.t("no.such.key"), "no.such.key")


func test_spawn_points_are_deterministic_and_above_ground() -> void:
	for id in [1, 2, 1234567, 2147483647]:
		var a := PlayerSpawner.spawn_point_for(12345, id)
		assert_eq(a, PlayerSpawner.spawn_point_for(12345, id))
		var gx := int(floor(a.x))
		var gz := int(floor(a.z))
		assert_eq(a.y, TerrainGenerator.height_at(12345, gx, gz) + 2.0, "two blocks above ground")
		assert_true(absf(a.x) < 5 and absf(a.z) < 5, "near the origin")


func _player(peer_name: String) -> CharacterBody3D:
	var p: CharacterBody3D = load("res://scenes/player/player.tscn").instantiate()
	p.name = peer_name
	host.add_child(p)
	return p


func test_the_menu_fits_and_shows_the_home_network_address() -> void:
	assert_eq(Menu.lan_addresses(PackedStringArray(["127.0.0.1", "fe80::1", "172.20.0.1", "10.0.0.4", "192.168.1.7", "169.254.3.3"])),
		PackedStringArray(["192.168.1.7", "10.0.0.4"]), "the likeliest first, two at most")
	assert_eq(Menu.lan_addresses(PackedStringArray(["127.0.0.1", "172.40.0.1", "8.8.8.8"])).size(), 0)
	var menu: Control = load("res://scenes/ui/main_menu.tscn").instantiate()
	host.add_child(menu)
	menu.open_settings()
	menu.open_character()
	await host.get_tree().process_frame
	assert_true(menu.find_child("Games", true, false) != null)
	var room := Vector2(1152, 648)  # the window the game opens in
	var column := (menu.find_child("Character", true, false) as Control).get_parent() as Control
	for c: Control in [column, menu.find_child("SettingsPanel", true, false), menu.find_child("CharacterPanel", true, false)]:
		var needs := c.get_combined_minimum_size()
		assert_true(needs.x <= room.x and needs.y <= room.y, "%s needs %s" % [c.name, needs])
	menu.free()


func test_own_player_is_local() -> void:
	# Offline the unique id is 1, like the host.
	var p := _player("1")
	assert_true(p.is_local())
	assert_true(p.is_physics_processing())
	assert_true(p.get_node("Head/Camera3D").current)
	assert_false(p.get_node("Body").visible, "own body hidden from own camera")
	p.free()


func test_other_players_are_remote_copies() -> void:
	var p := _player("987654")
	assert_eq(p.get_multiplayer_authority(), 987654)
	assert_false(p.is_local())
	assert_false(p.is_physics_processing(), "remote copies do not simulate")
	assert_true(p.get_node_or_null("Head/Camera3D") == null, "no camera: we never see through their eyes")
	assert_true(p.get_node("Body").visible)
	await host.get_tree().process_frame
	assert_false(p.has_node("VoxelViewer"), "remote copies do not load terrain")
	p.free()


func test_spawner_spawns_the_host_player_offline() -> void:
	var root := Node3D.new()
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	host.add_child(root)
	var s := PlayerSpawner.new()
	s.world_seed = 12345
	s.spawn_path = NodePath("../Players")
	root.add_child(s)
	assert_true(players.has_node("1"), "single player spawns as peer 1")
	assert_eq((players.get_node("1") as Node3D).position, PlayerSpawner.spawn_point_for(12345, 1))
	s.spawn_player(1)
	assert_eq(players.get_child_count(), 1, "spawning twice is a no-op")
	s.despawn_player(1)
	await host.get_tree().process_frame
	assert_eq(players.get_child_count(), 0)
	root.free()


func _scripts(dir_path: String) -> Array:
	var out: Array = []
	var d := DirAccess.open(dir_path)
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir_path + "/" + f)
	for sub in d.get_directories():
		out.append_array(_scripts(dir_path + "/" + sub))
	return out


func test_welcome_needs_a_terrain_version_this_game_can_build() -> void:
	assert_eq(MM.check_welcome(MM.PROTOCOL_VERSION, TerrainGenerator.VERSION), "")
	assert_eq(MM.check_welcome(MM.PROTOCOL_VERSION, TerrainGenerator.OLDEST_SUPPORTED), "", "old worlds can be joined")
	for bad in [TerrainGenerator.VERSION + 1, TerrainGenerator.OLDEST_SUPPORTED - 1, null, "3"]:
		assert_eq(MM.check_welcome(MM.PROTOCOL_VERSION, bad), Strings.t("net.terrain_unsupported"), "refuses %s" % str(bad))
	assert_true(MM.check_welcome(MM.PROTOCOL_VERSION + 1, TerrainGenerator.VERSION).contains(str(MM.PROTOCOL_VERSION + 1)),
		"a protocol mismatch is reported first")


## Every RPC is sent with as many arguments as its function takes (a mismatch is only an error at
## run time, on the other player's game).
func test_rpc_calls_match_their_functions() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/autoload/multiplayer_manager.gd")
	for m in ["hello", "welcome", "rejected"]:
		var params := _top_level_args(RegEx.create_from_string("func %s\\(([^)]*)\\)" % m).search(src).get_string(1))
		var call := RegEx.create_from_string("%s\\.rpc_id\\(([^\\n]*)\\)\\s*$" % m)
		var sent := 0
		for line in src.split("\n"):
			var r := call.search(line.strip_edges())
			if r != null:
				sent = _top_level_args(r.get_string(1)) - 1  # minus the peer id
				assert_eq(sent, params, "%s: sent with %d arguments, takes %d" % [m, sent, params])
		assert_true(sent > 0, "%s is sent somewhere" % m)


## How many comma-separated arguments `s` has, not counting commas inside (), [] or {}.
func _top_level_args(s: String) -> int:
	var depth := 0
	var n := 1
	for c in s:
		if c in ["(", "[", "{"]:
			depth += 1
		elif c in [")", "]", "}"]:
			depth -= 1
		elif c == "," and depth == 0:
			n += 1
	return n
