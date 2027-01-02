class_name WorldDebug
extends RefCounted
## The commands of the debug console (DebugConsole) that ask or change something in the world. Moved out of world.gd
## (S7-12); `w` is that world. What changes the world works only on the host, and mostly only in debug builds.

const World := preload("res://scripts/world/world.gd")

var w: World


func _init(world: World) -> void:
	w = world


func register(console: DebugConsole) -> void:
	console.add_command("time", cmd_time)
	console.add_command("christmas", cmd_christmas)
	console.add_command("sleigh", cmd_sleigh)
	console.add_command("lantern", cmd_lantern)
	console.add_command("tower", cmd_tower)
	console.add_command("story", cmd_story)
	console.add_command("heart", cmd_heart)
	console.add_command("grove", cmd_grove)
	console.add_command("landmarks", cmd_landmarks)
	console.add_command("found", cmd_found)
	console.add_command("hearts", cmd_hearts)
	console.add_command("raid", cmd_raid)
	console.add_command("thief", cmd_thief)
	console.add_command("ship", cmd_ship)
	console.add_command("king", cmd_king)
	console.add_command("lightspire", cmd_lightspire)
	console.add_command("storm", cmd_storm)
	console.add_command("deep", cmd_deep)
	console.add_command("cold", cmd_cold)
	console.add_command("sand", cmd_sand)
	console.add_command("under", cmd_under)
	console.add_command("fight", cmd_fight)
	console.add_command("arms", cmd_arms)
	console.add_command("town", cmd_town)
	console.add_command("hurt", cmd_hurt)
	console.add_command("hunger", cmd_hunger)
	console.add_command("mist", cmd_mist)
	console.add_command("weather", cmd_weather)
	console.add_command("wildlife", func() -> String: return Strings.t("debug.wildlife", w.wildlife.showing()))
	console.add_command("shadow", cmd_shadow)
	console.add_command("shadows", cmd_shadows)
	console.add_command("flow", cmd_flow)
	console.add_command("graphics", func(args: PackedStringArray) -> String:
		if args.is_empty():
			return Strings.t("debug.graphics", {"level": Strings.t(GraphicsQuality.LABELS[GraphicsQuality.current()])})
		if not GraphicsQuality.LEVELS.has(args[0]):
			return Strings.t("debug.graphics.usage")
		GraphicsQuality.save(args[0])
		w.apply_graphics(args[0])
		return Strings.t("debug.graphics", {"level": Strings.t(GraphicsQuality.LABELS[args[0]])}))
	console.add_command("lights", func() -> String:
		if w.block_lights == null:
			return Strings.t("debug.lights.none")
		return Strings.t("debug.lights", {"known": w.block_lights.chooser.count, "lit": w.block_lights.lit_cells().size(),
			"pool": w.block_lights.data.pool, "strength": roundi(w.block_lights.data.strength_at(w.day_night.clock.hour) * 100.0)}))
	console.add_command("pet", cmd_pet)
	console.add_command("pets", cmd_pets)
	console.add_command("wild", cmd_wild)
	console.add_command("npc", cmd_npc)
	console.add_command("village", cmd_village)
	console.add_command("music", cmd_music)
	console.add_command("jeep", cmd_jeep)
	console.add_command("stones", cmd_stones)
	console.add_command("seq", func() -> String:
		return Strings.t("debug.seq", {"seq": w.building.edit_log.seq, "count": w.building.edit_log.edit_count()}))
	console.add_command("hash", func() -> String:
		return Strings.t("debug.hash", {"hash": w.building.edit_log.checksum(), "seq": w.building.edit_log.seq}))
	if OS.is_debug_build():
		console.add_command("dropnext", cmd_drop_next)
		console.add_command("drop", cmd_drop)
		console.add_command("grow", cmd_grow)
		console.add_command("bloom", cmd_bloom)
		console.add_command("vane", cmd_vane)
		console.add_command("plane", cmd_plane)
		console.add_command("airfield", cmd_airfield)
		console.add_command("rebuild", cmd_rebuild)
		console.add_command("spawnpet", cmd_spawnpet)
		console.add_command("tamepet", cmd_tamepet)


## /jeep says where the nearest one is; on the host in debug builds, `/jeep here` brings one (each time the next)
## and `/jeep mend` mends the nearest.
func cmd_jeep(args: PackedStringArray) -> String:
	var jeep := w.jeeps.nearest(w.local_player.global_position if w.local_player != null else Vector3.ZERO)
	if args.size() > 0 and jeep.is_host and OS.is_debug_build() and w.local_player != null:
		if args[0] == "here":
			var empty := w.jeeps.jeeps.filter(func(j: JeepSync) -> bool: return j.seats == [0, 0])
			if empty.is_empty():
				return Strings.t("jeep.full")
			empty.sort_custom(func(a: JeepSync, b: JeepSync) -> bool:  # the furthest away
				return a.motion.pos.distance_squared_to(w.local_player.global_position) > b.motion.pos.distance_squared_to(w.local_player.global_position))
			jeep = empty[0]
			jeep.motion.place(w.local_player.global_position - w.local_player.global_basis.z * 4.0 + Vector3(0, 1, 0), w.local_player.rotation.y)
		elif args[0] == "mend":
			jeep.parts = jeep.rules.parts.duplicate()
			jeep.found = true
			jeep._state_changed()
	var at: Vector3 = jeep.shown.pos
	return Strings.t("debug.jeep", {"x": floori(at.x), "y": floori(at.y), "z": floori(at.z), "missing": jeep.list_items(jeep.rules.missing(jeep.parts))})


## /airfield: where it is; `/airfield letter` (host, debug builds): the paper plane comes now; `/airfield <job>`: that job is done.
func cmd_airfield(args: PackedStringArray) -> String:
	if args.size() > 0:
		if not w.edit_sync.is_host:
			return Strings.t("debug.host_only")
		if args[0] == "letter":
			w.airfield.begin()
		elif Airfield.JOBS.has(args[0]) and not w.airfield.field.is_empty():
			w.airfield._finish(args[0])
	return "at %s, letter %s, jobs %s" % [w.airfield.at, w.airfield.letter, w.airfield.jobs]


## S20-5: /vane: the Sky Baron comes to Larkfield now, if you are there (host).
func cmd_vane(_args: PackedStringArray) -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	return Strings.t("debug.vane" if w.baron.begin(true) else "debug.vane_no")


## /plane (host, debug builds): puts a plane in front of you, the next one each time; `/plane mend` mends the nearest.
func cmd_plane(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host or w.local_player == null:
		return Strings.t("debug.host_only")
	var me := w.local_player.global_position
	if args.size() > 0 and args[0] == "mend":
		var p := w.planes.nearest(me)
		p.parts = p.rules.parts.duplicate()
		p.found = true
		p._state_changed()
		return "mended"
	for i in w.planes.jeeps.size():
		var p := w.planes.plane(i)
		if not p.placed:
			p.place_at(me - w.local_player.global_basis.z * 6.0 + Vector3(0, 0.5, 0), w.local_player.rotation.y)
			return "plane %d" % i
	return "all six stand somewhere"


## `/dropnext [peer_id]` (host, debug builds): the next edit is not sent to that client (default:
## the first one), which then detects the gap and resyncs.
func cmd_drop_next(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	var clients := w.edit_sync.clients()
	if clients.is_empty():
		return Strings.t("debug.no_clients")
	var id: int = clients[0]
	if args.size() > 0:
		if not args[0].is_valid_int() or not clients.has(args[0].to_int()):
			return Strings.t("debug.no_such_client", {"peer": args[0], "clients": ", ".join(clients.map(str))})
		id = args[0].to_int()
	w.edit_sync.drop_next(id)
	return Strings.t("debug.dropnext", {"peer": id})


## S6-10. Host: /christmas on makes it Christmas now, /christmas auto goes by the calendar again.
func cmd_christmas(args: PackedStringArray) -> String:
	if args.size() > 0:
		if not w.edit_sync.is_host:
			return Strings.t("debug.host_only")
		w.christmas.forced = args[0] == "on"
		w.christmas.tick()
	return Strings.t("debug.christmas", {"on": w.christmas.on})


## S7-10: /lantern says how the Lantern Walk stands. Host: /lantern done joins three villages at once, /lantern sing has the people of the nearest one sing.
func cmd_lantern(args: PackedStringArray) -> String:
	if args.size() > 0 and args[0] == "done":
		if not w.edit_sync.is_host:
			return Strings.t("debug.host_only")
		for id: String in w.villages.awake.keys() + ["one", "two", "three"]:
			if w.lantern.joined.size() < LanternWalk.villages() and not w.lantern.joined.has(id):
				w.lantern.joined.append(id)
		w.lantern._tell_all()
	if args.size() > 0 and args[0] == "sing" and w.edit_sync.is_host and not w.villages.awake.is_empty():
		w.lantern.sing(w.villages.awake.keys()[0])
	return Strings.t("debug.lantern", {"n": w.lantern.joined.size(), "who": w.lantern.carrier, "light": roundi(w.lantern.light * 100.0)})


## S10-1: /story says how far The Last Small Light has got. Host: /story letter brings the letter now.
func cmd_story(args: PackedStringArray) -> String:
	if args.size() > 0 and args[0] == "letter":
		if not w.edit_sync.is_host:
			return Strings.t("debug.host_only")
		w.story.begin()
	var gate: Variant = SilentValley.lamp_of(w.story.valley.doorstep) if not w.story.valley.is_empty() else "-"
	return Strings.t("debug.story", {"city": w.story.city, "letter": w.story.letter, "read": w.story.read, "lit": w.story.lit.size(), "gate": gate})


## S13-1: /heart: to the story's last scene, to try it (the host opens it, whoever else likes comes after); again: back.
func cmd_heart(_args: PackedStringArray) -> String:
	w.heart.ask(not w.heart.here())
	return ""


## S13-4: /raid: the Snuffer sets out for a lamp of the silent valley now, whatever the hour (host).
func cmd_raid(_args: PackedStringArray) -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	return Strings.t("debug.raid" if not w.story.valley.is_empty() and w.raids.begin(true) else "debug.raid_no")


## S14-2: /ship: the Mist Captain comes to the lighthouse you are at, whatever the hour (host).
func cmd_ship(_args: PackedStringArray) -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	return Strings.t("debug.ship" if w.ship.begin(true) else "debug.ship_no")


## S15-1: /town: whoever is on their way to a restored town is there now (host).
func cmd_town(_args: PackedStringArray) -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	return Strings.t("debug.town", {"n": w.towns.hurry()})


## S22-1: /lightspire: to the first spire's camp; /lightspire wake: the spire of the district you are in wakes (host).
func cmd_lightspire(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host or w.local_player == null:
		return Strings.t("debug.host_only")
	if not LightspireSync.exists():
		return Strings.t("debug.lightspire_no")
	if args.size() > 0 and args[0] == "wake":
		var at := w.local_player.global_position
		w.lightspire.begin(Lightspire.district(w.world_seed, floori(at.x), floori(at.z)))
	else:
		(w.local_player as PlayerController).respawn(Lightspire.camp_spot(w.world_seed, 0))
	return Strings.t("debug.lightspire")


## S23-2: /storm: to the camp on the landing isle of the Storm Isles; S23-3: /storm 1 to 4: to that isle; /storm wake: its tower turns (host).
## S23-4: /storm eye: all four turn, and you are on the Eye; /storm wright: he comes; /storm walker: he comes in his machine; /storm calm: it is over.
func cmd_storm(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host or w.local_player == null:
		return Strings.t("debug.host_only")
	if not StormIsles.exists():
		return Strings.t("debug.storm_no")
	if args.size() > 0 and args[0] == "wake":
		w.storm.wake(StormTowers.isle_of(w.world_seed, w.local_player.global_position))
	elif args.size() > 0 and args[0] in ["eye", "wright", "walker", "calm"]:
		for i in StormTowers.TOWERS:
			w.storm.wake(i)
		if not StormIsles.on_eye(w.world_seed, w.local_player.global_position):
			(w.local_player as PlayerController).respawn(StormIsles.back_on(w.world_seed, StormIsles.isles(w.world_seed)[StormIsles.EYE]))
		if args[0] == "wright":
			w.wright.begin()
		elif args[0] == "walker":
			w.storm.stir()
			w.combat.begin_waves(CombatSync.EYE)
		elif args[0] == "calm":
			w.storm.quiet()
	elif args.size() > 0 and args[0].is_valid_int() and args[0].to_int() in StormTowers.TOWERS:
		(w.local_player as PlayerController).respawn(StormIsles.back_on(w.world_seed, StormIsles.isles(w.world_seed)[args[0].to_int()]))
	else:
		(w.local_player as PlayerController).respawn(StormIsles.camp_spot(w.world_seed))
	return Strings.t("debug.storm")


## S24-1: /deep: to the raft over Bellhaven; /deep city: down to its square; /deep 1 to 4: to a place round it (S24-2); /deep win: the hammer of the
## place you are at; /deep bell: all four (host). S24-3: /deep salvor: he comes; /deep crab: in his crab.
func cmd_deep(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host or w.local_player == null:
		return Strings.t("debug.host_only")
	if not Bellhaven.exists():
		return Strings.t("debug.deep_no")
	var p := w.local_player as PlayerController
	var to := args[0] if args.size() > 0 else ""
	if to in ["1", "2", "3", "4"]:
		var i := to.to_int() - 1
		p.respawn(DeepPlaces.spot(w.world_seed, i) - Vector3(DeepPlaces.way(i).x, 0, DeepPlaces.way(i).y) * (12.0 if i != DeepPlaces.KELP else 27.0) + Vector3(0, 2, 0))
		return Strings.t("debug.deep")
	if to in ["win", "bell"]:
		for i in DeepPlaces.COUNT:
			if to == "bell" or DeepPlaces.at_site(w.world_seed, p.global_position.x, p.global_position.z, 24.0) == i:
				w.tides.win(i)
		return Strings.t("debug.deep")
	if to == "free":
		w.salvor.beaten = true
		w.salvor.changed.emit()
	if to in ["salvor", "crab"]:
		for i in DeepPlaces.COUNT:
			w.tides.win(i)
		w.tides.rang = true
		if not Bellhaven.deep_down(w.world_seed, p.global_position):
			p.respawn(DeepPlaces.spot(w.world_seed, DeepPlaces.HARBOUR) + Vector3(-DeepPlaces.way(DeepPlaces.HARBOUR).x, 0, -DeepPlaces.way(DeepPlaces.HARBOUR).y) * 12.0)
		if to == "crab":
			w.combat._reached[CombatSync.SALVAGE] = 1
		w.salvor.begin()
		return Strings.t("debug.deep")
	(w.local_player as PlayerController).respawn(Bellhaven.square_spot(w.world_seed) if args.size() > 0 and args[0] in ["city", "free"] else Bellhaven.raft_spot(w.world_seed))
	return Strings.t("debug.deep")


## S27-4: /sand spring: the spring runs at once (host).
## S27-3: /sand gilt [1 to 3]: Madam Gilt comes, from that stage on; /sand beaten: she is beaten (host).
## S27-1: /sand [1 or 2]: to a camp of Sandhallow, with a fan; /sand storm: one sets out now (host).
func cmd_sand(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host or w.local_player == null:
		return Strings.t("debug.host_only")
	if not Sandhallow.exists():
		return Strings.t("debug.sand_no")
	if args.size() > 0 and args[0] == "storm":
		w.sand.bring_storm()
		return Strings.t("debug.sand_storm")
	if args.size() > 0 and args[0] in ["win", "keys"]:
		for i in SandTrials.COUNT:
			if args[0] == "keys" or i == SandTrials.at_trial(w.world_seed, (w.local_player as PlayerController).global_position):
				w.dunes.win(i)
		return Strings.t("debug.sand_win")
	if args.size() > 0 and args[0] in ["gilt", "beaten", "spring"]:
		for i in SandTrials.COUNT:
			w.dunes.win(i)
		w.dunes.ready_now = true
		w.dunes._tell_state()
		if args[0] == "spring":
			w.gilt.beaten = true
			w.gilt._tell_state()
			w.spring.begin()
			w.spring.rising = 1.0
			return Strings.t("debug.sand")
		if args[0] == "beaten":
			w.gilt.fought(true)
			return Strings.t("debug.sand")
		if (w.local_player as PlayerController).global_position.distance_to(Borer.middle(w.world_seed)) > 32.0:
			(w.local_player as PlayerController).respawn(GiltSync.gong(w.world_seed) + Vector3(0, 0.5, 0) + Vector3(Sandhallow.face(w.world_seed).x, 0, Sandhallow.face(w.world_seed).y) * 2.0)
		if args.size() > 1 and args[1].is_valid_int():
			w.combat._reached[CombatSync.GILT] = clampi(args[1].to_int(), 1, Borer.WAVES) - 1
		w.gilt.begin()
		return Strings.t("debug.sand")
	if w.building.inventory.count(PalmFan.ITEM) == 0:
		w.building.inventory.add(PalmFan.ITEM, 1)
	(w.local_player as PlayerController).respawn(Sandhallow.camp_spot(w.world_seed, clampi(args[0].to_int() - 1, 0, 1) if args.size() > 0 else 0))
	return Strings.t("debug.sand")


## S25-1: /cold [1 to 4]: to a camp of Hoarfell, with a hook and a coat; /cold win: the piece of the step you are on; /cold beacon: all three (host).
## S25-3: /cold rime [1 to 3]: the Rimewarden comes, from that stage on; /cold lit: she is beaten, and the beacon burns.
func cmd_cold(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host or w.local_player == null:
		return Strings.t("debug.host_only")
	if not Hoarfell.exists():
		return Strings.t("debug.cold_no")
	if args.size() > 0 and args[0] in ["rime", "lit"]:
		for i in FrostTrials.COUNT:
			w.frost.win(i)
		w.frost.ready_now = true
		w.frost._tell_state()
		if args[0] == "lit":
			w.rime.light()
			return Strings.t("debug.cold")
		if not w.rime.on_top((w.local_player as PlayerController).global_position):
			(w.local_player as PlayerController).respawn(FrostTrials.beacon(w.world_seed) + Vector3(0, 0, 6))
		if args.size() > 1 and args[1].is_valid_int():
			w.combat._reached[CombatSync.RIME] = clampi(args[1].to_int(), 1, Rimewarden.WAVES) - 1
		w.rime.begin()
		return Strings.t("debug.cold")
	if args.size() > 0 and args[0] in ["win", "beacon"]:
		for i in FrostTrials.COUNT:
			if args[0] == "beacon" or i == FrostTrials.at_trial(w.world_seed, (w.local_player as PlayerController).global_position):
				w.frost.win(i)
		return Strings.t("debug.cold")
	for item: String in [Grapple.ITEM, Cold.COAT]:
		if w.building.inventory.count(item) == 0:
			w.building.inventory.add(item, 1)
	(w.local_player as PlayerController).respawn(Hoarfell.camp_spot(w.world_seed, clampi(args[0].to_int() - 1, 0, 3) if args.size() > 0 else 0))
	return Strings.t("debug.cold")


## S22-2: /fight: a pack comes up near you, where Lightspire is dark; /fight lancer: one lancer (host).
func cmd_fight(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host or w.local_player == null:
		return Strings.t("debug.host_only")
	var only := args[0] if args.size() > 0 and CrystalFight.KINDS.has(args[0]) else ""
	return Strings.t("debug.fight" if w.combat.pack(w.local_player.global_position, 1, only) > 0 else "debug.fight_no")


## S22-2: /arms: all the weapons of light, arrows and armour (host).
func cmd_arms(_args: PackedStringArray) -> String:
	var inv: Inventory = w.building.inventories.get(w.combat.local_peer)
	if not w.edit_sync.is_host or inv == null:
		return Strings.t("debug.host_only")
	for item: String in LightWeapons.HELD + [LightWeapons.ARMOR]:
		if inv.count(item) == 0:
			inv.add(item, 1)
	inv.add(LightWeapons.ARROW, 40)
	return Strings.t("debug.arms")


## S14-3: /king: in the halls under an old city: the Hollow King's gate opens, and he is at home (host).
func cmd_king(_args: PackedStringArray) -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	return Strings.t("debug.king" if w.story.me.is_valid() and w.king.call_him(w.story.me.call()) else "debug.king_no")


## S14-1: /thief: the Bell Thief comes to the village you are in, whatever the hour (host).
func cmd_thief(_args: PackedStringArray) -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	return Strings.t("debug.thief" if w.thief.begin(true) else "debug.thief_no")


## S7-0: /sleigh says where it is. Host: /sleigh new makes another one come down here.
func cmd_sleigh(args: PackedStringArray) -> String:
	if args.size() > 0 and args[0] == "new":
		if not w.edit_sync.is_host:
			return Strings.t("debug.host_only")
		w.sleigh._clear()
		w.sleigh.tick(0.0)
	return Strings.t("debug.sleigh", {"at": Vector3i(w.sleigh.pos) if w.sleigh.here else "-"})


## S5-10: /weather tells you today's weather and the next rain. Host: /weather rain, fog, clear or auto.
func cmd_weather(args: PackedStringArray) -> String:
	if args.size() > 0:
		if not w.edit_sync.is_host:
			return Strings.t("debug.host_only")
		if not args[0] in [Weather.RAIN, Weather.STORM, Weather.FOG, Weather.CLEAR, "auto"]:
			return Strings.t("debug.weather_usage")
		w.day_night.set_weather("" if args[0] == "auto" else args[0])
	var clock := w.day_night.clock
	var next := Weather.next(w.world_seed, Weather.RAIN, clock.day, clock.hour)
	return Strings.t("debug.weather", {"rain": roundi(w.day_night.weather_amount(Weather.RAIN) * 100.0), "fog": roundi(w.day_night.weather_amount(Weather.FOG) * 100.0),
		"days": int(next.get("day", clock.day)) - clock.day, "time": DayNight.format_hour(float(next.get("from", 0.0)))})


## /time shows the time of day; /time HOUR (host only, 0-24, e.g. 18.5) sets it for everyone.
func cmd_time(args: PackedStringArray) -> String:
	if args.size() > 0:
		if not w.edit_sync.is_host:
			return Strings.t("debug.host_only")
		if not args[0].is_valid_float():
			return Strings.t("debug.time_usage")
		w.day_night.set_hour(args[0].to_float())
	return Strings.t("debug.time", {"time": DayNight.format_hour(w.day_night.clock.hour)})


## /pet tells you how the cat is. Host, debug builds: /pet hurt (a bad fall), /pet lose (it wanders
## off), /pet home (a lost cat comes home now).
func cmd_pet(args: PackedStringArray) -> String:
	var cat := w.pet_sync.cat
	if cat == null or w.local_player == null:
		return Strings.t("debug.no_player")
	if args.size() > 0 and OS.is_debug_build():
		var brain := w.pet_sync.brain
		if brain == null:
			return Strings.t("debug.host_only")
		match args[0]:
			"hurt":
				brain.machine.apply_damage(brain.machine.max_health)
			"lose":
				brain.machine.mark_lost()
			"home":
				if brain.machine.state == PetStateMachine.State.LOST:
					brain.machine.tick(brain.machine.spirit_return_seconds)
			_:
				return Strings.t("debug.pet_usage")
	return Strings.t("debug.pet", {"name": w.pet_sync.pet_name, "state": w.pet_sync.state,
		"distance": roundi(cat.global_position.distance_to(w.local_player.global_position))})


## /pets: how many pets the world has and how many are near you. Host, debug builds: /pets spawn [N]
## [species] puts N (default 10, at most 20) new pets in a ring around you (they follow the host).
func cmd_pets(args: PackedStringArray) -> String:
	if w.local_player == null:
		return Strings.t("debug.no_player")
	var me := w.local_player.global_position
	if args.size() > 0 and args[0] == "spawn" and OS.is_debug_build():
		if not w.edit_sync.is_host:
			return Strings.t("debug.host_only")
		var n := clampi(args[1].to_int() if args.size() > 1 else 10, 1, 20)
		var sp := args[2] if args.size() > 2 else PetSync.DEFAULT_SPECIES
		var made := 0
		for i in n:
			var a := TAU * i / n
			if w.pet_sync.spawn_pet(sp, me + Vector3(cos(a) * 4.0, 1.0, sin(a) * 4.0), "%s %d" % [Strings.t(PetSync.species_for(sp).name_key), w.pet_sync.pets.size()]) != null:
				made += 1
		return Strings.t("debug.pets_spawned", {"count": made, "total": w.pet_sync.pets.size()})
	return w.pet_sync.roster_text()


## /spawnpet <species> [count] (debug builds, host): new pets of that kind around you, nobody's yet.
func cmd_spawnpet(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	var kinds: Array = PetSpecies.load_all().keys()
	kinds.sort()
	if args.is_empty() or not args[0] in kinds:
		return Strings.t("debug.spawnpet_usage", {"species": ", ".join(kinds)})
	return cmd_pets(PackedStringArray(["spawn", args[1] if args.size() > 1 else "1", args[0]]))


## /tamepet [name] (debug builds, host): the nearest wild creature (within 12 blocks) becomes yours.
func cmd_tamepet(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	if w.local_player == null:
		return Strings.t("debug.no_player")
	var r := w.pet_sync.tame_nearest(BuildingController.LOCAL_PLAYER_ID, w.local_player.global_position)
	if r.result == "none":
		return Strings.t("debug.tamepet_none")
	var p: PetSync.Pet = r.pet
	if r.result != "claimed":
		return Strings.t("pet.full", {"name": p.pet_name})
	if args.size() > 0:
		w.pet_sync.handle_command(BuildingController.LOCAL_PLAYER_ID, p.id, "rename", " ".join(args))
	return Strings.t("debug.tamepet", {"name": p.pet_name, "species": Strings.t(p.species.name_key), "id": p.id})


## /wild: how many wild creatures are about, and where the nearest one is.
func cmd_wild() -> String:
	if w.local_player == null:
		return Strings.t("debug.no_player")
	var me := w.local_player.global_position
	var best: PetSync.Pet = null
	var count := 0
	for p: PetSync.Pet in w.pet_sync.pets.values():
		if p.wild:
			count += 1
			if best == null or p.body.global_position.distance_to(me) < best.body.global_position.distance_to(me):
				best = p
	if best == null:
		return Strings.t("debug.wild_none")
	var spots := WildSpawner.spots_near(w.world_seed, me, PetSync.WILD_NEAR, WildSpawner.by_biome(PetSpecies.load_all())).size()
	var to := best.body.global_position - me
	return Strings.t("debug.wild", {"count": count, "spots": spots, "species": Strings.t(best.species.name_key),
		"distance": roundi(Vector2(to.x, to.z).length()), "direction": Strings.t(CompassMath.direction_key(to))})


## /npc says where each NPC is from you and where the last line came from (host: ai or scripted).
func cmd_npc() -> String:
	if w.local_player == null or w.npc_sync.residents.is_empty():
		return Strings.t("debug.no_player")
	var out: Array[String] = []
	for key: String in w.npc_sync.residents:
		var to: Vector3 = w.npc_sync.where(key).pos - w.local_player.global_position
		out.append(Strings.t("debug.npc", {"name": w.npc_sync.display_name(key), "distance": roundi(Vector2(to.x, to.z).length()),
			"direction": Strings.t(CompassMath.direction_key(to)), "source": w.npc_sync.last_source if w.npc_sync.last_source != "" else "-",
			"reason": w.npc_sync.last_fallback_reason}))
	return "\n".join(out)


## /music [next | off | 0-100]: what is playing; another piece now; how loud (S5-22).
func cmd_music(args: PackedStringArray) -> String:
	var a := args[0] if not args.is_empty() else ""
	if a == "next":
		w.music.next()
	elif a == "off" or a.is_valid_int():
		w.music.set_volume(0.0 if a == "off" else a.to_int() / 100.0)
	elif a != "":
		return "usage: /music [next | off | 0-100]"
	return "music %d%%, %s" % [roundi(w.music.volume * 100.0), w.music.playing if w.music.playing != "" else "quiet for %d s" % maxi(0, ceili(w.music.quiet))]


## /village [meadow|highlands|coast|ruinwood] [go]: the nearest village (of that kind); go (debug builds) puts
## you on its square.
func cmd_village(args: PackedStringArray) -> String:
	if w.local_player == null:
		return Strings.t("debug.no_player")
	var me := w.local_player.global_position
	var here := Vector2(me.x, me.z)
	var best := {}
	for v: Dictionary in Villages.near(w.world_seed, here, 3000.0):
		if (args.is_empty() or args[0] == "go" or args[0] == v.biome) and (best.is_empty() or here.distance_to(v.center) < here.distance_to(best.center)):
			best = v
	if best.is_empty():
		return Strings.t("debug.village.none")
	if args.has("go") and OS.is_debug_build():
		w.local_player.global_position = Vector3(best.center.x + 0.5, float(best.floor) + 2.0, best.center.y + 5.5)
		w.local_player.velocity = Vector3.ZERO
	return Strings.t("debug.village", {"name": VillagePeople.village_name(w.world_seed, best.center, best.biome), "x": best.center.x, "z": best.center.y,
		"distance": roundi(here.distance_to(best.center)), "direction": Strings.t(CompassMath.direction_key(Vector3(best.center.x - me.x, 0, best.center.y - me.z)))})


## `/bloom` (host, debug builds): every memory stone blooms as if its words were remembered.
func cmd_bloom() -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	var count := 0
	for key: String in w.memory.spots:
		count += w.memory.bloom(key)
	return Strings.t("debug.bloom", {"count": count})


## `/landmarks`: where each S4-11 landmark is from you. `/landmarks go <id>` (debug builds) takes you there
## (ids: library, bridge_ruin, shrine).
func cmd_landmarks(args: PackedStringArray) -> String:
	if w.local_player == null:
		return Strings.t("debug.no_player")
	var out: PackedStringArray = []
	for p: StructurePlacer.Placement in StructurePlacer.placements(w.world_seed):
		if not p.id in [StructurePlacer.LIBRARY, StructurePlacer.BRIDGE_RUIN, StructurePlacer.SHRINE, StructurePlacer.LIGHTHOUSE]:
			continue
		var name_text := Strings.t(p.structure.name_key)
		if args.size() == 2 and args[0] == "go" and args[1] == p.id and OS.is_debug_build():
			var top := p.origin.y + p.structure.size.y
			w.local_player.global_position = p.center() + Vector3(0, top - p.origin.y + 1, 0)
			w.local_player.velocity = Vector3.ZERO
			return Strings.t("debug.landmarks.go", {"name": name_text})
		var to := p.center() - w.local_player.global_position
		out.append(Strings.t("debug.landmarks.line", {"id": p.id, "name": name_text, "x": roundi(p.center().x), "z": roundi(p.center().z),
			"distance": roundi(Vector2(to.x, to.z).length()), "direction": Strings.t(CompassMath.direction_key(to))}))
	if not args.is_empty() and args[0] == "go":
		return Strings.t("debug.landmarks.usage")
	return "\n".join(out) if not out.is_empty() else Strings.t("debug.landmarks.none")


## `/rebuild` (host, debug builds): places the missing blocks of every ruin (the old stone bridge), as
## players would, so the celebration and the note can be seen.
func cmd_rebuild() -> String:
	if not w.edit_sync.is_host:
		return Strings.t("debug.host_only")
	var count := 0
	for key: String in w.structures.rebuilds:
		for cell: Vector3i in w.structures.rebuilds[key].cells:
			if not BuildingController.is_solid(w.building.block_at(cell)) and w.building.world_edit(cell, BlockLibrary.STONE_BRICKS).ok:
				count += 1
	return Strings.t("debug.rebuild", {"count": count})


## `/stones on|off`: shows or hides memory stones for this player (saved in GameSettings).
func cmd_stones(args: PackedStringArray) -> String:
	if args.size() == 1 and args[0] in ["on", "off"]:
		var on := args[0] == "on"
		GameSettings.set_value(GameSettings.SHOW_MEMORY_STONES, on)
		w.memory.set_stones_visible(on)
	elif not args.is_empty():
		return Strings.t("debug.stones.usage")
	return Strings.t("debug.stones", {"state": Strings.t("debug.stones.shown" if w.memory.stones_visible else "debug.stones.hidden")})


## /tower says where the watchtower is from you. /tower go (debug builds) puts you on its turret roof.
func cmd_tower(args: PackedStringArray) -> String:
	var places := StructurePlacer.placements(w.world_seed)
	if places.is_empty() or w.local_player == null:
		return Strings.t("debug.no_player")
	var p: StructurePlacer.Placement = places[0]
	var name_text := Strings.t(p.structure.name_key)
	if args.size() > 0 and args[0] == "go" and OS.is_debug_build():
		w.local_player.global_position = Vector3(p.origin) + Vector3(4.5, p.structure.size.y - 0.5, 4.5)
		w.local_player.velocity = Vector3.ZERO
		return Strings.t("debug.tower_go", {"name": name_text})
	var to := p.center() - w.local_player.global_position
	return Strings.t("debug.tower", {"name": name_text, "x": p.origin.x, "z": p.origin.z, "y": p.origin.y,
		"distance": roundi(Vector2(to.x, to.z).length()), "direction": Strings.t(CompassMath.direction_key(to))})


## /grove: where the Ancient Grove nearest the spawn is. /grove go (debug builds) takes you into it.
func cmd_grove(args: PackedStringArray) -> String:
	if w.local_player == null:
		return Strings.t("debug.no_player")
	if TerrainGenerator.version < 4:
		return Strings.t("debug.grove_none")
	var c := TerrainGenerator.first_grove_center(w.world_seed)
	var x := roundi(c.x)
	var z := roundi(c.y)
	if args.size() > 0 and args[0] == "go" and OS.is_debug_build():
		w.local_player.global_position = Vector3(x + 0.5, TerrainGenerator.height_at(w.world_seed, x, z) + 20.0, z + 0.5)
		w.local_player.velocity = Vector3.ZERO
		return Strings.t("debug.grove_go")
	var to := Vector3(x, 0, z) - w.local_player.global_position
	return Strings.t("debug.grove", {"x": x, "z": z, "distance": roundi(Vector2(to.x, to.z).length()),
		"direction": Strings.t(CompassMath.direction_key(to)), "here": roundi(w.day_night.grove_amount * 100.0)})


## `/shadow [stillshade|flit]` (host, debug builds): a gloomwisp (or one of the others) comes out of the dark 8 blocks ahead of you.
func cmd_shadow(args: PackedStringArray) -> String:
	if not (OS.is_debug_build() and w.edit_sync.is_host) or w.local_player == null:
		return Strings.t("debug.shadow.usage")
	if w.health.peaceful:
		return Strings.t("debug.hearts.peaceful")
	var ahead := -w.local_player.global_transform.basis.z
	ahead.y = 0
	var at := w.local_player.global_position + ahead.normalized() * 8.0 + Vector3(0, 1.3, 0)
	w.shadows.spawn(at, args[0] if args.size() > 0 and ShadowRules.KINDS.has(args[0]) else "")
	return Strings.t("debug.shadow")


## `/flow` (host): what the flowing water is doing.
func cmd_flow(_args: PackedStringArray) -> String:
	if w.water_flow == null:
		return Strings.t("debug.flow.host_only")
	return Strings.t("debug.flow", {"made": w.water_flow.made, "waiting": w.water_flow.queue.size(), "budget": w.water_flow.budget})


## `/shadows`: how many gloomwisps are about.
func cmd_shadows(_args: PackedStringArray) -> String:
	return Strings.t("debug.shadows", {"count": w.shadows.shown.size()})


## `/mist`: how thick the dark mist is where you stand, and how far out you are.
func cmd_mist(_args: PackedStringArray) -> String:
	if w.dark_mist == null or w.local_player == null:
		return Strings.t("debug.no_player")
	var pos := w.local_player.global_position + Vector3(0, 0.5, 0)
	return Strings.t("debug.mist", {"here": roundi(w.dark_mist.density(pos, w.day_night.clock.hour, w.mist_banks.lights, w.mist_banks.ranges) * 100.0),
		"bank": roundi(w.dark_mist.bank_at(pos.x, pos.z) * 100.0), "night": roundi(DarkMist.night_amount(w.day_night.clock.hour) * 100.0),
		"far": roundi(DarkMist.far_amount(pos.x, pos.z) * 100.0)})


## `/hearts`: your hearts now.
func cmd_hearts(_args: PackedStringArray) -> String:
	if w.health.peaceful:
		return Strings.t("debug.hearts.peaceful")
	return Strings.t("debug.hearts", {"points": w.health.points, "max": Hearts.MAX})


## `/hunger`: what is left in your stomach. `/hunger N` (host, debug builds): makes that N of 100.
func cmd_hunger(args: PackedStringArray) -> String:
	if args.size() == 1 and args[0].is_valid_int() and OS.is_debug_build() and w.edit_sync.is_host:
		w.hunger.kept[w.health._pid(w.hunger.local_peer)] = Hunger.clean([args[0].to_int(), 0, 0])
		w.hunger.tick(0.0)
	return Strings.t("debug.hunger", {"halves": w.hunger.halves, "max": Hunger.HALVES})


## `/hurt N` (host, debug builds): take N half hearts, to try the daze.
func cmd_hurt(args: PackedStringArray) -> String:
	if not (OS.is_debug_build() and w.edit_sync.is_host) or args.size() != 1 or not args[0].is_valid_int():
		return Strings.t("debug.hurt.usage")
	if w.health.peaceful:
		return Strings.t("debug.hearts.peaceful")
	return Strings.t("debug.hurt", {"points": w.health.hurt(w.health.local_peer, args[0].to_int(), "debug")})


## `/found`: the landmarks you have found. `/found all` (host, debug builds): find every one now.
func cmd_found(args: PackedStringArray) -> String:
	if w.compass == null:
		return Strings.t("debug.no_player")
	var total := maxi(w.compass.landmarks.size(), w.compass.found_landmarks().size())  # (v6 has no end of places)
	if args.size() > 0 and args[0] == "all" and OS.is_debug_build() and w.edit_sync.is_host:
		for l: Dictionary in w.compass.landmarks:
			var c: Vector2 = l.center
			w.compass.check_player(w.compass.local_peer, Vector3(c.x, 0, c.y))
		return Strings.t("debug.found.all", {"total": total})
	var names: Array = w.compass.found_landmarks().map(func(l: Dictionary) -> String: return Landmarks.name_of(w.world_seed, l))
	if names.is_empty():
		return Strings.t("debug.found.none", {"total": total})
	return Strings.t("debug.found", {"count": names.size(), "total": total, "names": ", ".join(names)})


## /grow (host, debug builds): every planted sapling grows into a tree now.
func cmd_grow() -> String:
	if w.grower == null:
		return Strings.t("debug.host_only")
	var count := w.grower.grow_all() + w.plants.grow_all()
	return Strings.t("debug.grow", {"count": count, "waiting": w.grower.waiting.size()})


## /drop [blocks]: lifts your player up (default 20 blocks) to try a soft landing. Every player
## should see the dust where you land.
func cmd_drop(args: PackedStringArray) -> String:
	if w.local_player == null:
		return Strings.t("debug.no_player")
	var blocks := 20
	if args.size() > 0 and args[0].is_valid_int():
		blocks = clampi(args[0].to_int(), 1, 100)
	w.local_player.global_position += Vector3.UP * blocks
	w.local_player.velocity = Vector3.ZERO
	return Strings.t("debug.drop", {"blocks": blocks})


## /under crystal, sea, ember, hole, crack, hall, sun: to the nearest of those.
func _to_country(p: PlayerController, what: String, at: Vector2) -> String:
	var best: Variant = null
	if what in ["hall", "sun"]:  # S28-3
		for h in DeepHolds.near(w.world_seed, at, 900.0) if what == "hall" else [DeepHolds.great(w.world_seed)] as Array[Dictionary]:
			if not h.is_empty() and (h.kind == DeepHolds.SUN) == (what == "sun") and (best == null or at.distance_squared_to(Vector2(h.center)) < at.distance_squared_to(Vector2(best.center))):
				best = h
		if best == null:
			return Strings.t("debug.under_no")
		p.respawn(Vector3(best.center.x + 6.5, int(best.floor) + 1.3, best.center.y + 0.5))
		return Strings.t(str(best.name_key))
	var q := Regions.square_of(floori(at.x), floori(at.y))
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var land := DeepLands.in_square(w.world_seed, q + Vector2i(dx, dz))
			if land.is_empty():
				continue
			var spots: Array = []
			if what == "hole":
				spots = land.holes.map(func(o: Dictionary) -> Vector2: return o.at)
			elif what == "crack":
				spots = land.cracks.map(func(o: Dictionary) -> Vector2: return o.at)
			elif land.kind == what:
				spots = [land.middle]
			for s: Vector2 in spots:
				var h := Underhaven.hollow(w.world_seed, int(s.x) + 7, int(s.y))
				if h.y > h.x + 8 and (what != "hole" or Underhaven.block_at(w.world_seed, int(s.x), Underhaven.hollow(w.world_seed, int(s.x), int(s.y)).x, int(s.y)) == TerrainGenerator.CRACKED_CRUST) and (best == null or at.distance_squared_to(s) < at.distance_squared_to(best)):
					best = s
	if best == null:
		return Strings.t("debug.under_no")
	var x := int(best.x) + 7
	var z := int(best.y)
	p.respawn(Vector3(x + 0.5, maxi(Underhaven.hollow(w.world_seed, x, z).x, Underhaven.LAKE) + 1.1, z + 0.5))
	return Strings.t("debug.under")


## S28-1: /under [1, 2, ...]: to the edge of the nearest (second nearest, ...) way down into Underhaven; /under down: to the bottom of the nearest; /under door: the
## stone at the bottom of Sandhallow's great hole sinks away (host).
func cmd_under(args: PackedStringArray) -> String:
	if not w.edit_sync.is_host or w.local_player == null:
		return Strings.t("debug.host_only")
	if not Underhaven.exists():
		return Strings.t("debug.under_no")
	var p := w.local_player as PlayerController
	if args.size() > 0 and args[0] == "door":
		w.spring.runs = true
		w.spring.go_down()
		p.respawn(Sandhallow.seal(w.world_seed) + Vector3(5, 1, 0))
		return Strings.t("debug.under")
	if args.size() > 0 and args[0] in ["lamps", "glede", "beaten"]:  # (S28-4)
		for kind in LampTrials.KINDS:
			if not kind in w.great_lamps.kinds():
				w.great_lamps.lit["k_" + kind] = kind
		w.great_lamps._tell_state()
		if args[0] == "beaten":
			w.glede.fought(true)
		elif args[0] == "glede" and w.glede.exists():
			if p.global_position.distance_to(GledeSync.middle(w.world_seed)) > 20.0:
				p.respawn(GledeSync.middle(w.world_seed) + Vector3(0, 0.3, 8))
			if args.size() > 1 and args[1].is_valid_int():
				w.combat._reached[CombatSync.GLEDE] = clampi(args[1].to_int(), 1, Lampeater.WAVES) - 1
			w.glede.begin()
		return Strings.t("debug.under")
	var at := Vector2(p.global_position.x, p.global_position.z)
	if args.size() > 0 and args[0] in DeepLands.KINDS + ["hole", "crack", "hall", "sun"]:  # (S28-2)
		return _to_country(p, args[0], at)
	var ways := DeepWays.near(w.world_seed, at, 700.0).filter(func(v: Dictionary) -> bool: return v.kind != "door")
	if ways.is_empty():
		return Strings.t("debug.under_no")
	ways.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return at.distance_squared_to(Vector2(a.center)) < at.distance_squared_to(Vector2(b.center)))
	var n := clampi(args[0].to_int() - 1, 0, ways.size() - 1) if args.size() > 0 else 0
	var way: Dictionary = ways[n]
	var x := int(way.center.x) + 11
	var z := int(way.center.y)
	var down: bool = args.size() > 0 and args[0] == "down"
	var y := Underhaven.hollow(w.world_seed, x, z).x if down else TerrainGenerator.height_at(w.world_seed, x, z)
	p.respawn(Vector3(x + 0.5, y + 1.1, z + 0.5))
	return Strings.t("debug.under")
