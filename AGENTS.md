# Agent Rules: Elemental Clans (working title)

Read this before every task. Give each agent ONE ticket plus this file.

## Architecture
- Godot 4.4.x, GDScript. Voxel Tools is used for meshing/streaming only.
- World = deterministic terrain from a shared seed + a host-owned edit log
  (chunk_id -> list of {pos, block_id}). Clients never mutate the world locally; they send
  requests, the host validates, applies, and broadcasts deltas.
- The HOST is authoritative for: world edits, inventory, pet state, quest state.
- AI dialogue NEVER mutates game state. It returns {line, emotion, intent} only.

## Hard rules
- Pets never permanently die or get permanently lost. Every pet state needs a recovery path
  and a test (see tests/test_pet_state_machine.gd, including the fuzz test).
- The sandbox must work with zero quests and zero AI. Optional systems stay optional.
- All AI calls go through DialogueService -> NPCDialogueProvider. Never call Gemini or HTTP
  from gameplay code. Never send temperature/top_p/top_k (deprecated for current models).
- Never commit secrets. The API key lives in config/secrets.cfg (git-ignored) or GEMINI_API_KEY.
- Never change TerrainGenerator output casually: edits are stored on top of it. If you must, bump TerrainGenerator.VERSION and regenerate the golden values in tests/test_terrain.gd.
- Terrain code runs on many threads: never read a `const` Array there (by index or in a `for`), it can give the wrong entry in Godot 4.4. Use a typed `static var`.
- Every save file carries format_version. Add a migration step whenever a format changes.
- Content (recipes, NPCs, quests) lives in data/ as JSON. Player-facing text goes in data/strings.json.
- Log the source and license of every asset in ASSETS.md BEFORE committing it.
- Original IP only: no names, creatures, or lore from Narnia, LOTR, or any other work.
  (tests/test_dialogue.gd scans NPC data for a list of forbidden words; extend it when adding content.)
- Christian themes stay subtle: atmosphere, stewardship, hope, light vs. encroaching shadow.
  No preaching in NPC lines. Family-friendly always.

## Working style
- One system per module; communicate through signals and small interfaces.
- Comment public interfaces. Every networked feature gets a test or a debug command.
- Small commits. Each ticket has acceptance criteria; do not expand scope.
- Run `./run_tests.sh` (set GODOT=/path/to/godot; JOBS=4 runs the same tests in parallel) before every commit. It must exit 0.

## Module map
| Path | Purpose |
|------|---------|
| scripts/systems/pets/pet_state_machine.gd | Host-side pet logic: states, recovery, serialization |
| scripts/systems/pets/pet_species.gd | Pet species from data/pets/*.json (look, size, speeds, biome, taming) |
| scripts/world/pet_body.gd | A pet in the world: host physics, client smoothing |
| scripts/world/{pet_shape,pet_animator}.gd | S5-7, S9-2: a creature's parts built from its species of SoftShape's rounded shapes (shared meshes; PetShape.box and mesh make bevelled boxes for things), and how they move: legs, tail, ears, wings, gaze, blinking, breathing. Only looks, worked out on each peer |
| scripts/systems/pets/wild_spawner.gd | Where wild creatures live, from the seed, by biome (and height above the sea, S5-8) (pure functions) |
| scripts/systems/pets/pet_trust.gd | Taming progress per creature and player (patience, return, fetch); saved |
| scripts/systems/pets/pet_names.gd | Pet name rules and the family-friendly word filter (data/name_filter.json) |
| scripts/systems/pets/pet_care.gd, scripts/networking/pet_care_sync.gd, scripts/world/pet_extras.gd, data/pet_care.json | S6-5: caring for pets: food, company and coat, the bond, what they wear (pure rules, saved with the pet as `care`); the host doing it, bowls, finds, and what some creatures can do (S11-5: growl, scent, flame); the bubble, hearts and ball seen around a pet |
| scripts/systems/pets/pet_yard.gd | S23-1: pets that are not taken along (PetSync.MAX_ACTIVE come, MAX_OWNED in all) live at home round a pet post: which post, where they stand (pure functions); PetBrain.yard is their day, PetSync._home_step runs it (saved as `at_home`, state "home") |
| scripts/ui/pets_panel.gd | P: your pets; follow, stay, go home, rename, give |
| scripts/systems/npcs/dialogue_service.gd | The only entry point for NPC lines (retry + fallback + limits) |
| scripts/systems/npcs/npc_dialogue_provider.gd | Provider interface |
| scripts/systems/npcs/gemini_provider.gd | Gemini REST provider (transport is injectable) |
| scripts/systems/npcs/gemini_http_transport.gd | Real HTTP transport (HTTPRequest) |
| scripts/systems/npcs/scripted_provider.gd | Offline lines from data/npcs/*.json |
| scripts/systems/npcs/dialogue_validator.gd | Output validation / guardrails |
| scripts/systems/npcs/dialogue_context.gd | Allow-list + trim context sent to the model |
| scripts/systems/building/world_edit_log.gd | Host-authoritative edit log: validation, deltas, late-join snapshots, resync |
| scripts/systems/save/world_save.gd | Versioned crash-safe saves (.tmp/.bak), pet catch-up |
| docs/EDIT_PROTOCOL.md | Network messages and the join sequence |
| docs/TICKETS_SPIKE1.md | Ready-to-paste tickets T1-T8 |
| scripts/systems/building/terrain_generator.gd | Deterministic seed terrain (pure functions). Golden-value tested: changing it changes every world |
| scripts/world/wind_sound.gd | Wind high up (S4-7), made in code, louder the higher the local player stands |
| scripts/world/waterfall_effects.gd | Mist and rushing sound at each waterfall (S4-8); where waterfalls go is TerrainGenerator.waterfalls |
| scripts/systems/building/path_planner.gd | Worn paths, bridges and the old road (S4-9), from the seed; TerrainGenerator.height_at uses them |
| scripts/systems/building/glades.gd | Enchanted groves (S4-10), from the seed: silver ring, flower clearing, stone; the taming bonus |
| scripts/systems/building/regions.gd | S5-2 (terrain v6): places across the whole world, one to a 256-block square, from the seed; villages and lighthouses are only spots so far |
| scripts/systems/building/coast.gd | S5-3 (terrain v6): the sea bed, beaches, rocky shores, cliffs, stacks and sea caves, from the seed; what each is made of |
| scripts/systems/building/ruins.gd, data/structures/ruinwood | S5-4 (terrain v6): Ruinwood's old cities, from the seed: street grid, ruin pieces (turned, mirrored, mossy, vines) and the city hearts |
| scripts/systems/building/wilds.gd | S5-5 (terrain v6): ponds, logs, boulders, tall grass, bushes, reeds and the vines on cliffs, from the seed |
| scripts/systems/building/sky_islands.gd | S5-5 (terrain v6): floating rock near the Highlands, with its trees and springs |
| scripts/systems/building/grottoes.gd, scripts/world/grotto_effects.gd | S5-11 (terrain v7): hidden grottoes in the sea cliffs, from the seed; their glow-worms and glow |
| scripts/systems/building/catacombs.gd | S5-36 (terrain v9): the halls under Ruinwood's old cities, from the seed: stairwell, maze, lamps, sealed vault, walled-up room with messages only the Dawn Lens shows. Added to v8 worlds when opened, except where someone built (`closed_catacombs`) |
| scripts/systems/building/mazes.gd | S7-9 (terrain v10): hedge mazes in the open country, from the seed: exactly one way to the middle, a chest there. Added to v8 and v9 worlds when opened, except where someone built (`closed_mazes`). They keep clear of every spot a memory stone may stand on |
| scripts/systems/building/caves.gd | S8-2 (terrain v11): natural caves, from the seed: a mouth in a hump of rock, a winding passage, a great hall with a pool and glow-worms, skystone, a chest in the innermost chamber. Added to v8 to v10 worlds when opened, except where someone built (`closed_caves`) |
| scripts/systems/building/ores.gd | S8-12 (terrain v12): veins of coal and iron, from the seed, only where there was plain stone. `gives` in data/items.json: what a block gives when it is dug (coal ore: coal) |
| scripts/systems/building/cloudbells.gd | S8-13 (host): Cloudbells, the flowers of the sky islands and of nowhere else: one to an island, again some days after it is picked; world edits, not terrain (saved as `cloudbells`). Their charm: CharmSync.CLOUD, HealthSync.soft |
| scripts/world/lighthouse_light.gd | S5-11: a relit lighthouse's sweeping beams (lit by a light block on its stand: StructureSync.lamps) |
| scripts/systems/puzzles/light_beam.gd, scripts/networking/puzzle_sync.gd | S5-11: the mirror puzzles in the old city squares: how light goes, turning mirrors (host), saved as `puzzles`; which one a square has comes from its name (S7-11: data/light_puzzles.json, with prisms) |
| scripts/systems/puzzles/stone_song.gd | S11-6: the singing stones of the shrines ("song" markers): their tunes, from the place's name, and their sound; PuzzleSync does the rest (saved in `puzzles`) |
| scripts/systems/building/villages.gd, data/structures/village | S5-12 (terrain v8): villages: levelled ground, pieces turned to face a square, everyone's daily route |
| scripts/systems/npcs/village_people.gd, data/npcs/village/people.json | S5-12: who lives in a village, from templates and the seed (names, trades, looks, lines, places they know); never sent |
| data/npcs/village/manners.json | S16-1: what the people of villages and towns are like (VillagePeople.manners): deadpan, gloomy, a boaster, a gossip, a grump, ...; neighbours differ, tease each other by name and ask favors in character. What they wear for their trade: `gear` in data/accessories.json |
| scripts/networking/homecoming.gd, data/npcs/returning/people.json | S5-32: people come back to places that players mend (the lighthouse, the old bridge, the library, the watchtower): host decides and saves (`folk`), the rest is from the seed, the clock and the blocks |
| scripts/networking/travel_sync.gd, scripts/ui/travel_panel.gd | S5-35: T: going to another player or bringing them here: host decides, guests ask first (Y/N) |
| scripts/networking/charm_sync.gd | S5-33: what the memory stones' keepsakes do while carried: quick saplings, a glow that keeps the mist off, easier trust |
| scripts/systems/structures/repair_check.gd | S5-32: when a ruined building counts as repaired, in any style (the library, the watchtower's lookout): floor, walls, roof, lights; and where it is still open (StructureSync.show_gaps, S9-1) |
| scripts/systems/structures/place_goals.gd, scripts/ui/{goal_card,banner_card}.gd | S11-1: what is left to do where the player stands (pure functions of what StructureSync and PuzzleSync know) and the card that shows it; big moments one after another (BannerCard.announce), small news stays with InteractPrompt.show_message |
| scripts/world/soft_shape.gd | S8-17: smooth, rounded shapes (tapered, curved) that people are built from, as one mesh; simpler far off |
| scripts/systems/player/player_look.gd, scripts/ui/character_panel.gd | How a player looks (boy, girl or man, hair style, beard, outfit, and colours for skin, hair, eyes, top, trousers, boots; S5-40): saved per player, checked by the host, chosen in the main menu |
| BuildingController.{cut_around,host_work}, BlockLibrary.turned | S6-21: what a sickle, a shovel and a builder's hammer do besides breaking faster |
| scripts/world/held_tool.gd, scripts/player/hand_view.gd | S6-18: tools as shapes, held by the figures others see and by the player's own arm in front of the camera; swings in time with digging (BlockInteractor.swing, struck) |
| scripts/player/view_camera.gd | S8-15: F5: seeing yourself from behind or in front. Head/Camera3D stays the eyes, and everything that aims uses it; the viewport's current camera is only for what is drawn |
| scripts/world/{person_figure,player_body}.gd | The person that NPCs and players share, built of SoftShape's rounded shapes (S5-40, S8-17: boys and girls, hair styles, outfits, blinking, glancing about, knees and elbows); a player's body as others see it, with its name |
| scripts/systems/music/{music_maker,music_player}.gd, tools/make_music.gd, data/music | S5-22: Haven's own piano pieces: written in code, rendered once by the tool, played at random with long quiet between |
| scripts/ui/verses_panel.gd | S5-23: V: the verses you have remembered, and how many of all |
| scripts/networking/lan_games.gd | S5-25: finding games on the home network (the menu asks, hosts answer): UDP, name and count only |
| scripts/systems/vehicles/jeep_paints.gd, data/jeep_paints.json | S5-38: paint for the jeeps: won by finishing tasks or remembering verses, kept per player (AccessoryStore), put on from the O window beside a mended jeep |
| RepairCheck.square_missing, data/structures/ruinwood/heart.json ("repair") | S5-39: mending an old city square: paving, six columns, four lights; opens the wardens' chest, keeps the mist off, brings the street-wardens (Homecoming) |
| scripts/systems/update/{game_update,update_finisher}.gd, scripts/networking/{update_server,update_client}.gd, scripts/ui/update_panel.gd, tools/sign_update.gd | S5-37: the packaged game updates itself from the host's PC: signed notes, a small TCP protocol that must never change, installing beside the old files. The private key (config/update_signing.key) is never committed. Bump GameUpdate.ENGINE when Haven.exe or the voxel library changes |
| scripts/systems/booklet/booklet.gd, scripts/networking/booklet_sync.gd, scripts/ui/booklet_panel.gd, data/booklet.json | S6-1: B: the progress booklet: what each player has found, befriended, mended and made, badges, and the level it adds up to (worked out, never saved); the host keeps the records (saved as `booklets`) |
| scripts/systems/inventory/enchantments.gd, scripts/networking/enchant_sync.gd, data/enchantments.json | S6-3: enchantments for tools, bought with the points levels bring: what each does (pure functions), and the host doing it; kept in the inventory slot as `ench` |
| scripts/systems/trails/trails.gd, scripts/networking/trail_sync.gd, data/trails.json | S6-4: scavenger trails, from the seed (pure functions; slow the first time, so on a worker thread): posts with notes, riddles to the next place, a buried chest; how far each has been followed is shared and saved (`trails`) |
| scripts/ui/haven_look.gd | S7-17: how every window looks (parchment, leather buttons, dark slots with gold round the chosen one): HavenLook.dress(panel, margin); colours for text on paper are its constants |
| scripts/ui/{settings_panel,settings_window}.gd | S5-25: this player's settings, in the main menu and in a world (F2) with the way back to the menu |
| scripts/world/far_places.gd | S5-2: notes, chests, mist and glow of far places, made as a player comes near |
| scripts/world/far_land.{gd,gdshader} | S8-4: the hills, trees and sea beyond the loaded land, in the haze, from the seed: made a tile at a time on a worker thread; only looks |
| scripts/world/land_scout.gd | S22-3: where the land is loaded round for a player who flies or drives fast: ahead of them and near the ground, in a thin layer; a helper thread works out what comes next. FarLand shows through where the real land is not there yet |
| scripts/systems/structures/{structure,structure_placer}.gd | Hand-built structures from data/structures (overlay, turning) and where each stands: tower, nook, landmarks (S4-11) |
| scripts/world/glade_effects.gd | Each glade's dusk glow and night fireflies |
| scripts/systems/lights/{block_light_data,light_chooser}.gd | S4-12: which blocks give light (data/lights.json), dusk and dawn fade, choosing the nearest for the few real lights |
| scripts/world/block_lights.gd | The pool of real lights at night; light blocks from the generator (glowcaps, landmarks) and from edits |
| scripts/systems/graphics/graphics_quality.gd | S4-13: Low / Medium / High (saved per player): shadows, SSAO, view distance, clouds, water waves, lantern lights |
| scripts/systems/graphics/graphics_guard.gd | Notices a crashed graphics driver: saves, says so in a Windows message, closes (instead of a frozen picture and an endless log) |
| scripts/world/sky.gdshader | S4-13: the sky (gradient, sun glow, stars, drifting clouds); DayNight sets it from data/day_night.json |
| scripts/systems/compass/{landmarks,compass_math}.gd | S4-14: the places the compass can show (from the seed) and where things sit on the bar |
| scripts/networking/compass_sync.gd | S4-14: host finds landmarks per player ID (saved as `discoveries`), the roster for player dots |
| scripts/systems/map/map_drawing.gd, scripts/networking/map_sync.gd, scripts/ui/map_panel.gd | S20-2: M: the map: how the land looks on it (pure functions, on a worker thread) and which squares have been seen; the host keeping that for everybody, and each player's flag (saved as `map`); the window, which shows what the compass knows (kept tiles: user://maps) |
| scripts/ui/compass_bar.gd | S4-14: the compass bar: directions, found places, other players as dots, "Discovered" |
| scripts/systems/health/hearts.gd | S4-15: hearts rules: which falls cost what, refilling, the daze |
| scripts/systems/dangers/difficulty.gd, data/difficulty.json | S6-22: how hard the dangers are: Peaceful, Gentle, Normal, Bold (HealthSync.level, saved in `health`); F2 for whoever hosts |
| scripts/networking/health_sync.gd | S4-15: host keeps every player's hearts, the daze and waking at their bed (saved as `health`, with Peaceful) |
| scripts/networking/place_sync.gd | Host remembers where each player left off (saved as `places`) and puts them back there on joining |
| scripts/ui/hearts_bar.gd | S4-15: hearts over the hotbar, the hit flash (comfort: soft vignette), the daze fade |
| scripts/systems/dangers/dark_mist.gd | S4-15: where and when the dark mist gathers (seed, hour, light blocks), how it slows you; never sent |
| scripts/networking/mist_watch.gd | S4-15: host wears hearts down for players standing in the mist (not in Peaceful) |
| scripts/world/mist_banks.gd | S4-15: the mist banks you see, the closer fog inside it, slowing the local player |
| scripts/systems/dangers/shadow_rules.gd, data/shadows.json | S4-15: gloomwisps: the numbers, where one may appear, what a swing reaches, the nudge; S13-5: other kinds (`kinds`: stillshade, flit) |
| scripts/networking/shadow_sync.gd | S4-15: host spawns gloomwisps near players in the dark, drifts them, nudges and hurts, drives them off; never pets |
| scripts/world/shadow_view.gd | S4-15: gloomwisps as you see them (dark puffs, violet haze, pale eyes) and the swing at one |
| scripts/systems/vehicles/{jeep_rules,jeep_motion}.gd, data/jeep.json | S5-14: the jeep's numbers, parts and where it was abandoned; how it drives over blocks and halts for anyone (host) |
| scripts/networking/jeep_fleet.gd | S5-24: the world's four jeeps: each a JeepSync; nobody sits in two, none drives into another (saved as `jeeps`) |
| scripts/networking/jeep_sync.gd | S5-14: host owns one jeep: parts, seats, the pet riding along, rescue; every peer draws it and seats the riders (saved as `jeep`) |
| scripts/systems/wildlife/wildlife.gd | S5-9: birds, fish, butterflies and crabs: where, when and how they move, from the seed and the shared hour (pure functions; never sent) |
| scripts/world/wildlife_view.gd | S5-9: draws the wildlife near the camera (a MultiMesh each; cells worked out on a worker thread) and scatters it from players |
| scripts/systems/weather/weather.gd | S5-10: when it rains and when fog banks drift by, from the seed, day and hour (pure functions); what they do to the sky and fog |
| scripts/systems/weather/weather_events.gd, scripts/world/weather_events_view.gd | S6-24: storms, rainbows, nights of falling stars and the star that lands, from the seed (pure functions); how they look and sound |
| scripts/world/weather_view.gd | S5-10: rain that stops at roofs, leaves and water, snow on the peaks, fog banks, the sound of rain; only looks |
| scripts/world/light_shafts.gd | S5-10: shafts of light under the trees of a wood at golden hour, from the seed's trees (none at Low) |
| scripts/world/place_sounds.gd | S5-10: waves by the sea, birdsong by day, wind in Ruinwood's leaves; made in code on a worker thread |
| scripts/systems/vehicles/boat_motion.gd, scripts/networking/boat_sync.gd, scripts/world/boat_body.gd | S7-18: rowboats: how they go over water (host, on the blocks); launching, seats, a pet in the bow, taking one up (saved as `boats`); how they look, rock and sound |
| scripts/systems/vehicles/sled_motion.gd, scripts/networking/sled_sync.gd, scripts/world/sled_body.gd | S15-4: sleds, built on the rowboats (BoatSync): how they slide on snow (blocks of it, or after a snowfall: `snow_lies`) and hardly elsewhere (host, on the blocks); saved as `sleds`; how they look, tip, spray and sound |
| scripts/systems/snow/snowballs.gd, scripts/networking/snow_sync.gd, scripts/world/snowball_view.gd, data/snow.json | S18-2: snowballs: where snow can be scooped, how one flies and whom it hits (pure functions); the host doing it, villagers throwing back (never saved); how they look, and snow in the face. Snowmen's hats are blocks (FestiveShapes.HATS) |
| scripts/world/snow_tracks.{gd,gdshader}, scripts/world/snow_shape.gdshaderinc | S18-2: marks of boots, paws, runners and wheels in the snow, laid by each peer for whoever moves near its camera; only looks. The include is how high snow lies banked up (SnowDrifts uses it too) |
| scripts/networking/sled_runs.gd | S18-3: sled runs between a start and a finish flag (blocks): the host's clock for each rider, bests by player ID (saved as `sled_runs`). Sled trains (hooks, ropes, following the trail) are in SledSync |
| scripts/systems/story/shipwreck.gd, data/structures/story/wreck.json | S18-5: the Mist Captain's wreck: where it comes ashore (from the seed; slow, on a worker thread) and its blocks; ShipSync adds it, once (saved in `ship`) |
| scripts/world/jeep_body.gd | S5-14: how the jeep looks and sounds, all made in code |
| scripts/systems/building/plant_grower.gd | S5-6 (host): grass spreads onto bare dirt, hung vines grow down, picked berry bushes ripen; all as world edits |
| scripts/systems/building/farming.gd | S9-4: fields and crops: their blocks, stages, what they give, water near (pure functions). BuildingController hoes, waters and picks (host_work, host_pick); PlantGrower wets, dries and grows them |
| scripts/systems/building/sprouting.gd | S15-6: what a right click with a Sprout Charm makes grow (pure functions); BuildingController (host_work) does it and spends the charm |
| scripts/systems/npcs/village_growth.gd, scripts/ui/growth_panel.gd, data/village_growth.json, data/structures/village_new | S9-5: villages that grow: what each building takes, where it stands, how it is raised and who moves in (pure functions, from the seed and the place chosen); VillageSync is the host doing it (saved in `villages`); the board's window |
| scripts/systems/building/tree_faller.gd, scripts/world/tree_fall_view.gd | S6-15, S7-19: a cut tree tips over and its logs lie on the ground: which blocks are one tree (from the seed or the sapling) and where each log lands (host, as world edits); the fall as everyone sees it |
| scripts/systems/building/lightspire.gd, scripts/networking/lightspire_sync.gd, scripts/world/{lightspire_view.gd,spire_beam.gdshader} | S22-1 (terrain v14, docs/LIGHTSPIRE.md): Lightspire, the island in the first sea: its ground, spires, crystals and camps, from the seed and which spires burn (Lightspire.lit, replaced whole; pure functions). Added to v8 to v13 worlds when opened, unless someone changed something there (then the world stays v13); the host waking a spire (saved as `lightspire`), each peer repainting its land (BuildingController.repaint: no edits), /lightspire; the beams, motes and hum |
| scripts/systems/building/storm_isles.gd, scripts/world/{storm_winds,storm_view}.gd, scripts/world/{storm_wall,wind_lane,far_isle}.gdshader | S23-2 (terrain v15, docs/STORM_ISLES.md): the Storm Isles, six isles in the air where the great spire's beam points, from the seed (pure functions): their ground, camp, wind towers, rivers of wind, and how the storm throws back players and planes (PlaneMotion.wind). Added to v14 worlds when opened, unless somebody built up there (then the world stays v14); each peer carrying and catching its own player, the host bringing the pets (never sent), /storm; the isles from afar, the storm, the lightning |
| scripts/systems/story/storm_towers.gd, scripts/networking/storm_sync.gd, scripts/world/{storm_towers_view,storm_body}.gd | S23-3: waking the four wind towers of the Storm Isles: where everything for it is and how the gusts go (pure functions, from the seed and the shared clock); the host doing it: lightning and rods, sails, wheels, the fight at the Wreck (waves of CombatSync), saved as `storm`, /storm; the turning sails and all the rest as you see it, and right click; how boltlings and squalls look |
| scripts/systems/story/storm_kites.gd, scripts/systems/combat/gale_walker.gd, scripts/networking/wright_sync.gd, scripts/world/{storm_kites_view,gale_body}.gd | S23-4: the Stormwright on the Eye: the rules in the air (built on SkyBaron: flares, iron kites, his own) and of his walking machine (a foe of CrystalFight, fought as waves of CombatSync: EYE), one step at a time (pure); the host running both, the prize, and the storm that ends (StormSync.calm, saved in `storm`; what every peer goes by: StormIsles.eye_open, calm_on); how he, the kites and the machine look, and right click. /storm eye, wright, walker, calm |
| scripts/world/wind_chimes.gd, BlockLibrary.WIND_CHIMES, WEATHER_VANE, World.read_vane, data/pets/nimbuck.json | S23-4: what comes home from the Storm Isles: chimes to hear (each peer for itself), a vane that says what weather comes, and nimbucks, who live on the isles once it is calm (WildSpawner._on_isles) and let their person land softly (HealthSync.soft) |
| scripts/networking/{wind_towers,sail_sync}.gd, scripts/world/storm_murals.gd | S23-5: small wind towers (a block): the host keeps what weather each makes round it (saved as `wind_towers`; DayNight.local_weather, PlantGrower.tower_weather); wind sails on rowboats and planes (`sail`, saved with them; BoatMotion and PlaneMotion `boost`); the painted stones of the Storm Isles and the lights under the sea, only looks |
| scripts/systems/building/{earth_work,light_works}.gd | S22-6: the earth staff: which blocks go up or down (pure functions; BuildingController.host_work does it, `down` with Shift); doors and lifts of light: the host turns all that touch one another when light strikes near (`shine`), as world edits; lift_top carries players (PlayerController.lift) |
| scripts/systems/combat/{crystal_fight,light_weapons}.gd, scripts/networking/combat_sync.gd, scripts/world/{combat_view,crystal_body}.gd, scripts/systems/effects/combat_sfx.gd, data/combat.json | S22-2: fighting on Lightspire: the rules, one step at a time (pure but for `floor_at` and `wall`) and all numbers (by difficulty: Difficulty.crystal); the host running them: packs in the dark, waves while a spire wakes (LightspireSync.hold), who is struck, shards for everybody there (never saved), /fight, /arms; how the crystal creatures, arrows, drums and glow look and sound, and what the player here does with a weapon in hand (BlockInteractor leaves its clicks alone) |
| scripts/systems/combat/night_glass.gd, data/pets/glintfawn.json | S22-5: Lightspire's finale: what the Nightglass in the great spire does (rules, one step at a time, for CrystalFight; three stages, fought as waves of CombatSync), wardens (CrystalFight.WARDEN); the thanks, the beam and the land beyond (LightspireView), and glintfawns, who live there once it burns |
| scripts/systems/building/bucket.gd | S21-1: buckets: which water they take, where poured water comes to rest (pure functions); BuildingController (host_work) does it. One bucket is one block of FLOWING_WATER that stays put |
| scripts/systems/building/water_flow.gd | Flowing water (host): water runs into places opened next to it, as world edits of FLOWING_WATER; still water stays still |
| scripts/systems/inventory/{item_registry,inventory,crafter}.gd | Items, host-authoritative inventory, atomic data-driven crafting |
| scripts/util/json_util.gd | Shared JSON helpers (lenient ints, silent parse) |
| scripts/util/step_up.gd | Walking up onto low things (beds now, slabs and stairs later) for players and pets |
| scripts/systems/building/block_library.gd | Every block's look and shape; runs of ids for blocks that face a way (stairs, ladders, doors, fences, gates) |
| scripts/systems/building/digging.gd | How long breaking takes (data/digging.json) and how pickaxes, axes and shovels speed it up; they wear out (S6-2: `uses` and `mend` in data/items.json, `wear` in the inventory slot, CraftSync.handle_mend) |
| scripts/systems/building/{block_textures,clean_tiles}.gd | The block atlas, drawn in code; clean_tiles has the terrain and building tiles in the clean style (S5-1), with edges that match between variants |
| scripts/systems/building/biome_tint.gd, scripts/world/biome_tint_map.gd, data/biome_tints.json | S5-1: the colour of grass, moss and leaves by biome, from the seed; the map around the camera the block shader reads |
| data/items.json, data/recipes.json | Item and recipe definitions (block_id links an item to a WorldEditLog block id; every recipe has a `category`, S7-8: InventoryScreen.CATEGORIES) |
| data/npcs/*.json | NPC personas, knowledge, and 24 fallback lines each |
| data/verses/*.json | Memory stone verses (WEBBE, public domain): reference, exact text, level, blanks |
| scripts/systems/memory/{memory_challenge,stone_placer}.gd | A verse and its blanks; where stones stand in the open (pure functions of the seed) |
| scripts/systems/memory/memory_drill.gd | S5-41: learning verses by heart: each player's set of 6, whichever stone they stop at; 5 steps with fewer words left; what moves a verse on (pure functions, the same on host and guest) |
| scripts/networking/memory_sync.gd | Memory stones: host checks answers, blooms, first-time charms (saved by player ID) |
| scripts/networking/sleep_sync.gd | Beds and sleeping: host checks night, beds and who is in bed; skips to morning when all are |
| scripts/world/world_debug.gd | S7-12: the debug console's commands about the world (/time, /jeep, /found, ...): a new one goes here, not into world.gd |
| scripts/ui/frame_counter.gd | F3: where you are, and the frame counter (/fps); how to measure is in docs/PERFORMANCE.md |
| scripts/systems/break/break_time.gd | Break time set by a parent: PIN (hashed), play timer, break, the list of tasks with their time and unlock codes (S5-18), guests' clocks; user://parent.cfg only |
| scripts/ui/{break_screen,parent_panel}.gd | The break screen in the world; parent settings in the main menu |
| scripts/networking/parent_sync.gd | S5-18: the host's parent controls for every guest: their clock, breaks, tasks, codes and prizes |
| scripts/ui/parent_window.gd | S5-18: F4 while hosting: the parent settings and who is playing |
| scripts/systems/player/{accessories,accessory_store}.gd, scripts/networking/accessory_sync.gd, scripts/ui/wardrobe_panel.gd, data/accessories.json | S5-19: things to wear, won only by finishing tasks: what there is, who owns what (host's PC, by player ID, not in a world), O to put them on |
| scripts/ui/{host_screen,player_times}.gd | S5-20: the screen of a parent who hosts without playing (MultiplayerManager.keeping, World._setup_keeping), and the list of who is playing with its buttons |
| scripts/networking/storage_sync.gd, scripts/ui/storage_screen.gd | S5-27: the players' chests: the host keeps what is in them (saved as `storage`); the screen, shared live. S19-1: two side by side are a double chest: BuildingController.chest_beside joins them, each half keeps its own things (StorageSync.halves) |
| scripts/systems/npcs/favors.gd, scripts/networking/village_sync.gd, data/favors.json | S6-9: villages: favors (from the seed and how many were done), news of mended places, thanks, and what the square gains; host decides and saves (`villages`) |
| scripts/systems/npcs/trades.gd, scripts/networking/trade_sync.gd, scripts/ui/trade_panel.gd, data/trades.json | S8-1: swapping with village people: what each offers on which day, from the seed (pure functions; `worth` keeps it fair); the host making the swaps (saved as `trades`); the window (R) |
| scripts/systems/food/meals.gd, scripts/networking/food_sync.gd, scripts/ui/meal_bar.gd, data/foods.json | S6-28: eating: what each dish does (pure functions), the host doing it (never saved), and what is left of it over the hearts |
| scripts/systems/effects/eating_sfx.gd | S8-6: the sounds of eating, made in code; when each is heard is Meals.moments |
| scripts/systems/food/hunger.gd, scripts/networking/hunger_sync.gd, scripts/ui/hunger_bar.gd, data/hunger.json | S7-20: hunger: how it runs down and what an empty stomach costs, by difficulty (pure functions; Peaceful has none); the host keeping it by player ID (saved as `hunger`); the loaves over the hearts |
| scripts/systems/season/sleigh.gd, scripts/networking/sleigh_sync.gd, scripts/world/sleigh_view.gd, data/sleigh.json | S7-0: the Christmas sleigh: where it comes down, how reindeer follow (pure functions); the host doing it (saved in `christmas`); how it looks, sounds and flies |
| scripts/networking/sleigh_ride.gd | S8-7: riding in the sleigh: who sits in it and when it leaves (host); the way it flies is Sleigh.route, worked out on every peer |
| scripts/systems/season/lantern_walk.gd, scripts/networking/lantern_sync.gd, scripts/world/{lantern_view.gd,lantern_star.gdshader}, data/lantern_walk.json | S7-10: the Lantern Walk (Christmas): what dims a carried light and which villages it joins (pure functions); the host doing it (saved in `christmas`); the lamps, the gauge and the star over the first meadow |
| scripts/world/village_choir.gd | S8-5: the villagers' song at the end of the walk (LanternSync.song): the ways they go to the square and back (NpcSync.call_to), the sound (MusicMaker.make_choir) |
| scripts/systems/music/tapes.gd, scripts/networking/tape_sync.gd, data/tapes.json | S7-6: cassette tapes (what is on each) and tape players: the host keeps which tape is in each (saved as `tapes`), every peer plays those near it, in step |
| scripts/networking/give_sync.gd | S6-19: R hands what you hold to the player you look at: the host moves it between the inventories |
| scripts/networking/seat_sync.gd | S6-8: sitting on chairs: the host keeps who sits where; everyone sees it |
| scripts/systems/fishing/fishing.gd, scripts/networking/fishing_sync.gd, scripts/world/fishing_view.gd, data/fishing.json | S8-9: fishing: where, how long a bite takes and what it is (pure functions); the host doing it (never saved); the float, the line and the catch as everyone sees them |
| scripts/networking/waystone_sync.gd, scripts/ui/waystone_panel.gd | S7-13: waystones: the host keeps their names and which ones each player's compass is tied to (saved as `waystones`); the window to name and tie; the compass bar draws them |
| scripts/networking/sign_sync.gd, scripts/ui/sign_panel.gd | S6-8: signs: the host keeps and checks the words (saved as `signs`); each peer draws those near; the window to write in |
| scripts/systems/season/{christmas,festive_shapes}.gd, scripts/networking/christmas_sync.gd, scripts/ui/present_panel.gd, data/christmas.json | S6-10: the Christmas season (1 December to 5 January by the host's calendar): how its blocks look; the host putting it up and taking it down, trees, presents (saved as `christmas`), dressed villages; recipes with a `season` |
| scripts/world/snow_cover.gd | S6-10: snow lying on what is open to the sky, in the block shader; only looks. S15-3: it comes with a snowfall and melts the next morning (Christmas.lying) |
| scripts/world/snow_drifts.{gd,gdshader} | S15-5: snow banked up against the next step, so that snowy hills are soft slopes: which blocks have a bank (from what SnowCover knows); the shader gives it its shape. Only looks |
| scripts/networking/character_sync.gd, scripts/ui/character_switch.gd | S6-11: playing on as yourself from another computer: the guest says who they are (F2), the host says yes, and their copy takes that player ID; who has played here is saved as `characters` |
| Inventory.bag, ItemRegistry.room, Accessories.packs | S6-13: packs to wear: more slots at the end of the inventory while one is on (EditSync.handle_bag), and how they look on a back |
| scripts/systems/player/first_steps.gd, scripts/ui/{first_steps_card,panel_tabs}.gd, data/first_steps.json | S6-14: a new player's first steps, one at a time (this player's own settings); the tabs that lead from each panel to the others |
| scripts/systems/player/emotes.gd, scripts/ui/emote_card.gd | S9-3: G: waving, cheering, dancing, pointing: how each looks and how long it lasts (pure functions); the player sends which one (PlayerController.emote, synced), and each peer sees to who answers it (PlayerBody) |
| scripts/systems/story/silent_valley.gd, scripts/networking/story_sync.gd, scripts/world/silence_view.gd, data/story, data/structures/story | S10-1: The Last Small Light (docs/FIRST_REGION.md): which old city's land falls silent and how it is laid out, from the seed and what nobody has found or built near (pure functions; slow, on a worker thread); the host's letter, Orsa's cottage (world edits, once), the lamps lit (saved as `story`), and since S11-4 the lamps beyond the lane (SilentValley.SITES: a structure with a `task` marker each) and who comes home to them; S13-3: the Snuffer puts out a lamp nobody has visited for days (StorySync.put_out; Difficulty.relapse_days); how the grey, the mist and the silence look and sound. Orsa's words are always from data/story/valley.json, never the AI |
| scripts/systems/story/snuffer.gd, scripts/networking/heart_sync.gd, scripts/world/{heart_view,snuffer_body}.gd | S13-1, S13-2: the story's last scene, to try out (/heart): the fight with the Snuffer over four lamps, the dark, the answers, the dawn (pure rules, one step at a time); how he looks and moves; the host running it and who is inside (never saved); the hall (made of shapes, not blocks), how everything in it looks and sounds, and what it says |
| scripts/systems/story/iron_door.gd, scripts/networking/ending_sync.gd, scripts/world/dawn_view.gd | S17-1: the story's end: the passage and the iron door under the silent valley's city (pure functions; world edits, once), the host opening it once enough lamps burn, letting players through to HeartSync, and the morning after (saved as `ending`): the healed valley (SilenceView.sweep), everybody on the square, the lamp book, rematches; the door and the book as you see them |
| scripts/systems/story/night_raid.gd, scripts/networking/raid_sync.gd, scripts/world/raid_view.gd | S13-4: the nights when the Snuffer walks the silent valley to put out a lamp, to be caught at it: the rules, one step at a time (pure but for `floor_at`); the host bringing him (every Difficulty.raid_days nights, only while somebody is in the valley), what he drops, /raid; how he looks and sounds out there, and right click |
| scripts/systems/story/mist_ship.gd, scripts/networking/{ship_sync,thanks}.gd, scripts/world/{ship_view,ship_body}.gd, scripts/ui/spyglass_view.gd | S14-2: the Mist Captain (docs/VILLAINS.md): the rules of the night in the lamp room, one step at a time (pure); the host bringing him (every Difficulty.ship_days nights, only to a lighthouse that burns with somebody near; saved as `ship`), putting the lamp out if he wins, /ship; Thanks: the prizes, and what waits for room (ThiefSync too); the ship, the hands of mist, the beam (LighthouseLight.held) and the mouse; his spyglass (PlayerController.looking) |
| scripts/systems/npcs/{town_look,town_folk}.gd, scripts/networking/town_sync.gd, data/npcs/town | S15-1 (docs/TOWNS.md): old cities with a mended square come alive: what counts as a home, shop, garden and bridge, in any style, and how one walks between them (TownLook, on a worker thread, on a copy of the edits); who comes for it and their day (pure functions); who sleeps in which bed (S15-2; when and how: NpcSync.asleep, NpcBody.rest); the host looking after a change, one arrival a morning, the gardener's watering (saved as `towns`), /town |
| scripts/systems/building/throne_halls.gd | S14-3 (terrain v13): the Hollow King's hall under the Catacombs' maze, from the seed: gate, stair, throne room. Added to v8 to v12 worlds when opened, except where someone built (`closed_thrones`) |
| scripts/systems/story/hollow_king.gd, scripts/networking/king_sync.gd, scripts/world/{king_view,king_body}.gd | S14-3: the Hollow King (docs/VILLAINS.md): the rules of the fight with the four mirrors, one step at a time (pure); the host opening his gate once the old lamps burn, running the fight, showing everybody out if he wins, the crown (saved as `king`), /king; the crystal, mirrors, beams, guards, him and the mouse |
| scripts/systems/story/airfield.gd, scripts/networking/airfield_sync.gd, scripts/world/airfield_view.gd, data/story/airfield.json, data/structures/airfield | S20-3, S20-6: Larkfield, the second chapter (docs/AIRFIELD.md): where the abandoned airfield lies and what stands on it (pure functions; slow, on a worker thread); the host's paper plane, building it (world edits, once), its three jobs for two (winches; flags and drums; brakes and pins), its people, and the letters for the villages (saved as `airfield`), /airfield; the golden grass, kites, wires and hints |
| scripts/systems/vehicles/plane_motion.gd, scripts/networking/{plane_sync,plane_fleet}.gd, scripts/world/plane_body.gd, data/plane.json | S20-4: planes, built on the jeeps (JeepSync, JeepFleet): how they fly (host, on the blocks; never a crash); saved as `planes`, /plane; how they look and sound |
| scripts/systems/story/sky_baron.gd, scripts/networking/baron_sync.gd, scripts/world/baron_view.gd | S20-5: the Sky Baron: the rules of his evening over Larkfield, one step at a time (pure); the host bringing him (every Difficulty.baron_days days, saved with the airfield), the flares, the prize, /vane; the airship, hawks, searchlight, him on his kite, and right click |
| scripts/systems/story/bell_chase.gd, scripts/networking/thief_sync.gd, scripts/world/{thief_view,thief_body}.gd | S14-1: the Bell Thief (docs/VILLAINS.md): the rules of the chase over a village's roofs, one step at a time (pure but for `floor_at`); the host bringing him (every Difficulty.thief_days nights, only to a village somebody is in; saved as `thief`), where the roofs and the bells are (from the blocks), the thanks, /thief; the bells on the walls of every village, the man, his magpies, and left click. The hand bell is a tool of ElementSync |
| scripts/systems/story/breeze.gd, scripts/world/breeze_view.gd | S12-1: the breeze that leads to the next dark lamp in the silent valley, for the player here only (never sent): when it blows (straying, or standing still to call it; S12-6: outside the valley only by itself, to a rumored place nearby or a trail's next post: BreezeView.pick) and the way it takes over the land (pure functions); the leaves, the threads of wind and the gust |
| scripts/systems/health/breath.gd, scripts/networking/breath_watch.gd, scripts/ui/breath_bar.gd | S12-2: a breath under water: how long it lasts and what it costs when it is gone (pure functions); the host counts everybody's and wears hearts down, each peer its own for the bubbles over the loaves; never sent. Swimming fast (Shift) and the headfirst dive (S12-3: `diving`, synced) are in PlayerController; how they and the splash look is PlayerBody |
| scripts/systems/npcs/rumors.gd | S12-4: the caves, mazes and lighthouses village people have heard of, from the seed (pure functions; slow, on a worker thread). VillageSync has them told; CompassSync keeps who heard what (saved as `rumors`) and marks it until it is found |
| data/howto.json | S12-5: the questions and answers on the booklet's How to page (BookletPanel.HOWTO). Keep them true when a rule or key changes |
| scripts/networking/reward_sync.gd | Chore reward: the host gives a prize drawn from data/prizes.json (capped per day), or the one a parent has chosen for that task (S18-8: RewardSync.choices, BreakTime.next_prize) |
| tests/ | Headless tests; runner is tests/run_tests.gd |
