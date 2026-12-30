# Block-Edit Network Protocol (Spike 1)

Logic lives in `scripts/systems/building/world_edit_log.gd` (WorldEditLog). The networking layer
only moves its dictionaries. Godot high-level multiplayer (ENet), host = server = also a player.
All messages below are RPCs on the **reliable, ordered** channel.

## Roles
- **Host** owns the authoritative `WorldEditLog`. Only the host calls `request_edit()`.
- **Client** keeps a mirror `WorldEditLog` and only calls `apply_delta()` / `from_packets()`.
- Terrain is never sent. Every peer regenerates it from `world_seed`.

## Messages
| Direction | RPC | Payload | Notes |
|-----------|-----|---------|-------|
| C -> H | `req_edit` | x, y, z, block_id, held | `held`: the slot of what they hold (S6-2: its tool sets how fast a block may break, and wears). Host takes the player id from `multiplayer.get_remote_sender_id()`. Never trust an id in the payload. Pass the player's server-side position as `player_pos` to enforce reach. |
| H -> all | `edit_delta` | delta dict from `request_edit()` | Includes the host's own edits, and edits the world makes itself (saplings growing into trees: `by` is 0). |
| H -> C | `edit_rejected` | error string | Client plays a "nope" sound / reverts any predicted block. Phase 1 has no prediction: wait for the echo. |
| H -> C | `inventory_sync` | Inventory.to_dict() | The host keeps every player's inventory; it sends the owner a copy after each change (and on join, with the starter kit). Clients only display it. |
| C -> H | `req_move_slot` | from, to, amount | The inventory screen: move slot `from`, or only `amount` of it (S7-21; 0: all; a part never swaps), onto `to` in the sender's own inventory (into an empty slot, onto the same item as far as it stacks, or swapping). Slots 0-8 are the hotbar. Counts against the 30-a-second edit limit. A refused move is answered with `inventory_sync` so the screen shows the truth. |
| C -> H | `req_toggle` | x, y, z | S4-2: open or shut the door (both halves) or gate at (x, y, z). Since S5-6 (protocol 34) also picks a ripe berry bush there: the host gives 2 to 4 berries and leaves the bush unripe (`no_space` when they don't fit). Checked like an edit: joined, well-formed, within the edit rate and reach. The host flips the blocks with ordinary edits, so everyone gets them as `edit_delta`s; a refusal comes back as `edit_rejected` (`not_a_door`, `out_of_reach`, `too_fast`). |
| C -> H | `req_work` | cell, held slot | S6-21 (protocol 56): a right click with a shovel (grass or dirt to path, path to dirt) or a builder's hammer (turn the block a quarter), a bucket (S21-1: fill it at this water, or pour it out in this open cell). Checked like an edit; refused with `no_use`, `no_room`. |
| C -> H | `hello` | protocol_version, {name, id} | Host rejects mismatched protocol versions with a readable message. `id` is the player ID (a random ID each copy of the game makes once and keeps in user://settings.cfg; `--player-id=ID` overrides it for testing two copies on one PC). The host refuses a missing or malformed ID, and an ID already in the game ("someone is already playing from this copy"), unless that one was playing from the same address: then its game crashed, and the new one takes its place. Owners are matched by ID, never by name (protocol 10). The protocol version also covers the terrain: `TERRAIN_VERSION` must equal `TerrainGenerator.VERSION` (tested), so players on different terrain are refused. A peer that sends no `hello` within 10 s is disconnected. |
| H -> C | `welcome` | protocol_version, world_seed, terrain_version, closed_catacombs (protocol 47: ids of the city squares with no halls under them in this world, S5-36; protocol 59: and of the hedge mazes that are not there, S7-9; and of the caves, S8-2) | Hello accepted. The client builds terrain from `world_seed` with the world's `terrain_version` (an old world keeps the terrain it was made with; a version this game cannot build is refused with a readable message, protocol 11); the host then spawns the client's player. |
| H -> C | `rejected` | string key, params | Hello refused (e.g. `net.version_mismatch`). The client shows `data/strings.json[key]` and returns to the menu; the host disconnects it 0.5 s later. |
| H -> C | `snapshot_packet` | one entry of `snapshot_packets()` | Header first, then edit packets, in order. |
| C -> H | `resync` | have_seq | Host answers with `edits_since(have_seq)` as `edit_delta`s, or a full snapshot if that returns null. At most one answer per player per second; the client asks again if the gap is still there after 2 s. |
| H -> C | `resync_done` | (none) | Ends a delta answer to `resync`. (A snapshot answer needs no end marker: the header says how many packets follow.) |
| C -> H | `request_hour` | (none) | DayNight: sent once the client's world is ready. The host answers with `sync_hour` and then re-sends it every `sync_seconds` (data/day_night.json). |
| H -> C | `sync_hour` | hour (0-24), day, weather ("", rain, storm, fog or clear) | DayNight: the host's time of day. Since S5-10 (protocol 37) also the day number, which the weather is worked out from, and the weather if the host set it with /weather (rain, fog, clear, or empty: as it comes). The client takes it and keeps running its own clock between syncs. |
| owner -> all | `landing_effect` | strength (0-1) | Player node RPC (unreliable): dust and a thud where a player made a soft landing. Cosmetic only. |
| C -> H | `req_craft` | recipe_id | CraftSync: the host crafts from its copy of that player's inventory (data/recipes.json). Workbench recipes need a workbench block within 4 blocks of where the host sees the player. At most 10 per second. The changed inventory follows as `inventory_sync`. |
| H -> C | `craft_result` | recipe_id, error | "" when the craft worked, else a Crafter error code (missing_items, missing_station, no_space, ...). Only to the player who asked. |
| C -> H | `req_open_chest` | key | StructureSync: a structure chest ("watchtower/chest"). The host checks this player has not had it yet, the player stands within 5.5 blocks of it and has room for all of it, then adds the loot to that player's inventory. |
| H -> C | `chest_result` | key, error, items, first | "" and the loot when it opened (`first`: the name of whoever found it before them, or ""), else opened / too_far / no_space / unknown. Only to the player who asked. |
| H -> C | `chest_state` | keys | The chests this player has emptied, sent when they join. Every player gets every chest once (S5-30, protocol 44; saved by player ID). |
| H -> C | `pet_poses` | [[id, pos, yaw, pose, speed], ...] | PetSync, 10 times a second (unreliable), only the pets within 64 blocks of that player. pose: walk, idle, sit, lie or away (lost: not drawn). The host moves every pet; clients only draw them (protocol 13). |
| H -> C | `pet_state` | id, species, name, state, sitting, owner, wild, coat | When a pet appears or changes, and every pet to a player who joins (with a pose). A new id makes the pet appear on the client, drawn as its species (data/pets). owner: the name of the player whose cat it is, or "". The host matches the owner by player ID and sends their current name. | state "home" (protocol 93): it lives at home and does not come along (S23-1).
| H -> C | `pet_removed` | id | A wild creature faded out: nobody is within 112 blocks of its home. Only wild creatures are ever removed (protocol 14). |
| C -> H | `req_pet_command` | id, command, arg | From the Pets panel: follow, stay, home, rename (arg: the name), give (arg: the peer), accept, decline. The host checks the sender owns the pet (or was offered it), that names pass the word filter, and that the new owner has room (3 pets each). Answers come as private `pet_event`s (protocol 15). |
| C -> H | `req_pet_calm` | (none) | About once a second while the player stands near a patient creature with nothing in hand. The host checks they are near and have hardly moved, and counts the time (unreliable). |
| H -> C | `pet_offer` | id, from | Another player offers you their pet; answer with `req_pet_command` accept or decline. |
| H -> C | `pet_players` | [[peer, name], ...] | Who is in the world (to give a pet to), sent on every join and leave. |
| H -> all | `pet_event` | id, kind, player | injured, lost, spirit_return, recovering, recovered, stay, follow, comfort, claimed or treat: each peer shows the message from data/strings.json. player: who did it, or "". |
| C -> H | `req_pet_interact` | id, item | E on a pet (id: which one). The host checks the player is within 5.5 blocks. item "" asks it to stay or come along, or comforts it (heals) when hurt. item "catnip" (the selected hotbar item) is taken from the sender's inventory, comforts the cat and makes it the sender's if it is nobody's yet (for good: later treats from others change nothing). It follows its owner whenever they are in the world. A sender without one gets nothing. |
| C -> H | `req_talk` | key | NpcSync: E on an NPC (key "<structure>:<marker>", e.g. "watchtower:keeper"). The host checks the player is within 6 blocks of where the NPC is at the shared hour (NPCs walk a daily route worked out from the clock on every peer, so their positions are never sent), one question at a time and at most one a second. It asks DialogueService for a line (AI if configured, else the NPC's scripted lines). |
| H -> C | `npc_line` | key, line, emotion | The answer, to the asking player only. Flavor text: it changes nothing in the game. |
| C -> H | `req_memory_answer` | key, words, helped | MemorySync: the words a player picked for a memory stone (key "<structure>/<marker>", e.g. "watchtower/stone"). The host checks the player is within 5.5 blocks and tries at most every 1.5 s, then checks the words against what that stone asks of this player now (S5-41: MemoryDrill, from their set). `helped`: they read the verse again first. |
| C -> H / H -> C | `req_memory_progress` / `memory_progress` | none / [verse IDs], [{id, step, charm}], stones solved (S6-29) | S5-23: which verses this player has remembered, and the set they are learning (S5-41): asked for on entering the world, and sent again when one is added. |
| H -> C | `memory_result` | key, error, correct, charm, {step, moved, wrong} | The answer, to that player only: the keepsake given, how far the verse is now, and which words were wrong. Wrong words cost nothing. |
| H -> C | `memory_paint` | [paint ids] | S5-38: paints for the jeep, won by remembering enough verses (data/jeep_paints.json, `verses`). |
| H -> all | `memory_bloom` | key, player | Right words: sparkles at the stone. The flowers themselves arrive as ordinary edits (player id 0), so they are saved and reach late joiners. |
| C -> H | `req_enchant` | slot, id | EnchantSync (S6-3): one more rank of enchantment `id` on the tool in that slot, at a workbench or in an enchanted grove. The answer is `enchant_result(item, id, rank, error, gift)`. |
| C -> H | `req_mend` | slot | CraftSync (S6-2): mend the tool in that slot, at a workbench. The answer is `mend_result(item, error)`; the pack comes with `inventory_sync`. |
| C -> H | `req_booklet` | - | BookletSync (S6-1): sent once the peer's world is ready. The host answers with `booklet_now` (the whole record), and from then on sends `booklet_now` or `booklet_counts` (only the numbers) at most once a second, when something is new. |
| C -> H | `req_compass` | - | CompassSync (S4-14): sent once the peer's world is ready. The host answers with `compass_known` and the roster, and sends it roster updates from then on. |
| H -> C | `compass_known` | ids | The landmarks this player (by player ID) has found before in this world. |
| H -> C | `compass_found` | id | This player has just come within reach of landmark `id` (the host checks every player's position twice a second). Saved with the world as `discoveries`. |
| H -> all | `compass_roster` | {peer: [name, colour]} | Who is in the game, for the dots on the compass bar; sent again when someone joins or leaves. Colours come from player IDs. |
| H -> C | `compass_home` | at | Where the bed this player last slept in is, or null (none, or broken). Sent when it changes. |
| C -> H | `req_place` | - | PlaceSync: sent once the peer's world is ready: where did I leave off? |
| H -> C | `place_is` | at, yaw | There (made safe: out of blocks, down from the air), or null for the spawn. Saved with the world as `places`. |
| C -> H | `placed` | - | I stand there now. Only from here on does the host remember where this player is. |
| C -> H | `req_health` | - | HealthSync (S4-15): sent once the peer's world is ready. The host answers with `health_now` (full hearts for someone new). |
| C -> H | `req_fall` | speed | This player landed at `speed` m/s; sent only for a fall that costs hearts (Hearts.fall_points). The host believes speeds up to 80 and ignores it in a Peaceful world. |
| H -> C | `health_now` | points, cause, peaceful | This player's points (half hearts, 0-10) and why: join, fall, refill, wake, debug. `peaceful`: the world never takes hearts (hide them). |
| H -> C | `fainted_now` | - | Out of hearts: the daze begins (no walking for 3 s). |
| H -> C | `wake_at` | at | The daze is over: stand at `at` (on the bed this player last slept in, if it is still there) or, when null, at your spawn. Hearts are full again; nothing is lost. |
| C -> H | `req_drive_off` | id, forward | ShadowSync (S4-15): a left click with gloomwisp `id` in reach ahead (instead of breaking). The host checks the player is within 4.5 blocks and facing it (40 degrees), at most 4 swings a second. The Dawn Lens (`req_use_tool`, light) also drives off every gloomwisp within 9 blocks. |
| H -> all | `shadows_now` | [[id, position, alpha, fading, kind], ...] | About 10 a second (unreliable): the gloomwisps to draw. Late joiners get the next one. |
| C -> H | `req_jeep` | - | JeepSync (S5-14): sent once the peer's world is ready. Answered with `jeep_state` and `jeep_stands`. |
| C -> H | `req_jeep_use` | - | E at the jeep or in it: put in missing parts from the inventory, get in, or get out. The host checks reach, the inventory and the seats. |
| C -> H | `req_jeep_drive` | throttle, steer, brake | The driver's keys, 20 a second (unreliable). Ignored from anyone else; let go after half a second of silence. |
| C -> H | `req_jeep_leave` | - | This player was taken elsewhere (woke in their bed): their seat is free. |
| C -> H | `req_jeep_paint` | paint id, or "" for its own green | S5-38 (protocol 47): paint this mended jeep. The host checks that the player has won that paint and stands beside it. |
| H -> all | `jeep_state` | parts, found, driver, passenger, pets (three ids, "" for an empty place), paint | Whenever any of it changes, and to late joiners. |
| H -> all | `jeep_pose` | position, yaw, pitch, roll, speed | 20 a second while it moves (unreliable). `jeep_stands` (protocol 42) says the same, but is sure to arrive: once when it stops, and to late joiners. |
| H -> C | `jeep_out` | position | They are out of the jeep, standing there. |
| H -> C | `jeep_event` | kind, params | A message for the player (JeepSync.EVENTS). |
| H -> C | `shadow_nudge` | impulse | A gloomwisp reached this player: their own peer pushes them back (as with `air_push`). The half heart it takes arrives as `health_now` (cause "shadow"). |
| C -> H | `req_use_tool` | item, forward | ElementSync: a right click holding an elemental tool (`tool` in data/items.json), looking along `forward`. The host checks the player has the tool and its cooldown (Air 0.7 s, Light 2 s). |
| H -> C | `use_failed` | error | The use was refused (malformed, not_a_tool, no_tool, no_player, too_fast). |
| H -> C | `air_push` | impulse, player | To the player a gust caught (the nearest player or the cat within 6 blocks, in a cone ahead). Their own peer moves them, as with walking; the host moves the cat. |
| H -> all | `air_gust` | origin, forward | Streaks of wind, drawn everywhere (unreliable: only an effect). |
| H -> all | `light_shone` | origin | The Dawn Lens. Every peer makes carvings within 8 blocks of `origin` glow for 90 s (StructureSync.reveal_near). |
| sync | `Player.gliding` | bool | Set by the gliding player's own peer, copied to everyone by the player's MultiplayerSynchronizer: a kite shows over gliding players. |
| C -> H | `req_reward` | wish: the prize a parent has chosen for the task, or "" (S18-8) | RewardSync (S3-15): a parent approved a real-world task on this player's computer. The host adds a prize drawn from data/prizes.json (S5-18) to that player's pack, at most 10 per player ID per day (the PIN is checked on the player's computer, which the host cannot see). |
| H -> C | `reward_result` | error, item, count | "" and the prize when it arrived, else no_space, too_many or no_player. |
| (UDP 7778-7780) | `HAVEN?` / {haven, id, name, players, max, port, protocol} | | S5-25, LanGames: outside the game's own connection: the main menu asks the home network which games there are; a host answers. |
| H -> C | `players_shown` | {peer: [name, look, worn]} | MultiplayerManager (protocol 40): who is in the game and how they look, when someone joins or leaves. `look` is nine numbers, one for each of PlayerLook.PARTS (since protocol 47: eyes, boy or girl, hair style and outfit too); each player sends their own in `hello` and the host checks it. `worn` (protocol 41): ids of the accessories they have on, from the host's own list. |
| C -> H | `req_accessories`, `req_wear` | (none); id, on | AccessorySync (S5-19, protocol 41): my world is ready; put an accessory on or take it off (the host checks it is theirs). |
| H -> C | `accessories_owned` | owned, worn, paints (S5-38) | That player's own accessories, when they change. They are won only as task prizes: `reward_result` and `parent_prize` then name `wear:<id>`, or `paint:<id>` for a jeep paint. |
| C -> H | `req_storage_open`, `req_storage_move`, `req_storage_send`, `req_storage_tidy`, `req_storage_stow` (S20-1), `req_storage_close` | cell; from, to, amount (0: all); from; (none) | StorageSync (S5-27, protocol 43; a double chest has 54 slots, the left half's first: S19-1, protocol 88): look in a chest; move a slot (0-35 the pack, 36-62 the chest); send a stack across; done. The host checks reach and rate each time. |
| C -> H | `req_travel` / `answer` | to, kind / from, yes | TravelSync (S5-35, protocol 46): go to a player ("go") or bring them here ("bring"); who is asked says yes or no. The host's own player does not ask. |
| H -> C | `asked` / `go_to` / `told` | from, name, kind / at, yaw / key, name | TravelSync: somebody asks you (0: no more); stand there now; what became of it. |
| H -> all | `sprouted` | cell | CharmSync (S15-6, protocol 85): a Sprout Charm was spent there (`req_work`): sparkles. What grew arrives as ordinary edits. |
| H -> C | `lamps_now` | peers | CharmSync (S5-33, protocol 46): who carries a Lamp Charm. Sent when it changes and on joining. |
| H -> C | `folk_here` | keys, came | Homecoming (S5-32, protocol 45): every mended place ("lighthouse/lamp", "bridge_ruin/deck") somebody has come back to; `came`: the one just now, or "". Sent on joining and at each arrival. Who they are and where they stand follow from the seed and the clock. |
| H -> C | `storage_now`, `storage_shut` | cell, contents; why | What is in the chest, to everyone looking in it, at each change; it shut (too far, gone). |
| C -> H | `req_bag` | slot, or -1 | EditSync (S6-13, protocol 55): put on the pack in that slot, or take off the one worn. Answered with `inventory_sync` (`bag`, and its slots after the usual 36); `players_shown` carries what everyone has on their back. |
| C -> H | `req_characters`, `req_become` | (none); index | CharacterSync (S6-11, protocol 54): who has played here and is away; "I am that one". |
| H -> C | `characters_now`, `become`, `character_told` | names; player ID, name, look; key, name | IDs are never listed. `become` is sent only after the person at the host has said yes; the guest then joins again with that ID. |
| C -> H | `req_christmas`, `req_trim`, `req_present_look`, `req_present_put`, `req_present_label`, `req_present_back` | (none); cell, item; cell; cell, slot; cell, name, words; cell | ChristmasSync (S6-10, protocol 54): is it the season; hang something on a tree; look in, fill, label or empty a present (the host checks reach, whose it is and both packs). |
| H -> C | `christmas_now`, `present_now`, `christmas_told` | on, {cell: label}, whether it snows (S18-4); cell, {items, to, words, names}; what, params | At each change and on asking; one's own present; a message. |
| C -> H | `req_villages`, `req_give` | (none); resident key, favor number | VillageSync (S6-9, protocol 53): which favors are asked; hand over what one asks for (the host checks reach, the number and both packs). |
| H -> C | `villages_now`, `give_refused` | {village id: [favor number, asked now]}; why | At each change. What the favor is follows from the seed. |
| C -> H | `req_sleigh`, `req_sleigh_use`, `req_deer` | none / none / index | SleighSync (S7-0, protocol 58): how the Christmas sleigh stands; E at it; E at a reindeer |
| H -> C | `sleigh_state`, `sleigh_told` | {pos, yaw, parts, found, deer: [[state, pos, yaw]]} or {} / what, params | How it stands; a message |
| C -> H, H -> C | `req_ride_leave` / `ride_state` | none / {riders: [peer or 0 x 4], at: seconds since it left} or {} | SleighRide (S8-7, protocol 66): climbing out; who rides (climbing in is `req_sleigh_use`). `sleigh_state` also has `last` (its last evening) and `had` (you had your present) |
| C -> H | `req_cast` / `req_reel` | the open cell over the water / none | FishingSync (S8-9, protocol 66): a right click with a fishing rod |
| H -> C | `line_out` / `line_bite` / `line_in` | peer, where the float lies / peer / peer, item ("": nothing) | everyone sees the lines |
| H -> C | `fishing_told` | what (FishingSync.TOLD) | a message |
| H -> C | `deer_at` | index, pos, yaw, speed | A reindeer somebody leads, 10 times a second (unreliable) |
| C -> H | `req_lantern`, `req_lantern_use`, `req_lantern_hand` | none / village id / none | LanternSync (S7-10, protocol 59): how the Lantern Walk stands; E at a village's light; E at whoever carries one. The host answers with `lantern_state` (also twice a second while a light is carried) (S8-5: with `song`: [village id, seconds since its people were called]) and `lantern_told` |
| C -> H | `req_tape`, `req_tapes` | cell, slot, piece heard / none | TapeSync (S7-6, protocol 58): E at a tape player; a guest who is ready asks for all |
| H -> C | `tapes_now`, `tape_now`, `tape_told` | [[cell, tape, seconds]] / cell, tape, seconds / what, tape | Which tape is in each player and how far it has played (-1: stopped); a message |
| C -> H | `req_eat` | slot, item | FoodSync (S7-5, protocol 57): eat the dish in that slot. Refused (`meal_refused`: `full`, `no_item`) if it would do nothing or has moved. |
| H -> C | `meal_now` | left, item | What the player has left of what they ate: `{"quick": seconds, "warm": seconds}`. Each peer counts it down by itself. |
| C -> H | `req_trades`, `req_swap` | (none); resident key, offer, day | TradeSync (S8-1, protocol 65): a guest who is ready asks; make that offer as it was on that day (the host checks the day, reach, what is left and both sides of the pack). |
| H -> C | `trades_now`, `swap_done` | day, {"village/person/offer": times made}, [villages with a stall]; why ("" = made) | At each change, a new day too. What the offers are follows from the seed and the day. |
| C -> H | `req_hunger` | - | HungerSync (S7-20): sent once the peer's world is ready. |
| H -> C | `hunger_now` | halves | What this player has left in their stomach (0-10), whenever that changes. At 0 their own peer walks slower. The half hearts it costs arrive as `health_now` (cause "hunger"). |
| C -> H | `req_hand` | to, slot, item, whole | GiveSync (S6-19, protocol 56): hand one of what is in my slot, or the whole stack, to player `to`. The host checks that both play, are near each other, and that `item` is still in the slot, then moves it in one step; what does not fit stays. |
| H -> C | `handed`, `not_handed` | peer, item, n, giving; why | To both players: what changed hands. To the giver: why not (`too_far`, `no_space`, `changed`). |
| C -> H | `req_sit`, `req_rise`, `req_seats` | cell; (none); (none) | SeatSync (S6-8, protocol 52): sit on the chair there (the host checks reach and that it is free); get up; who sits? |
| H -> C | `seats_now` | [[peer, cell], ...] | Everyone who sits, at each change. |
| C -> H | `req_sign_write`, `req_signs` | cell, text; (none) | SignSync (S6-8): write on the sign there ("" wipes it; the host tidies the text and checks reach and kind words); all signs, please. |
| C -> H | `req_waystones`, `req_waystone_name`, `req_waystone_tie` | (none); cell, text; cell, on | WaystoneSync (S7-13): the names and my ties, please; name the waystone there; tie my compass to it or let it go. |
| H -> C | `waystones_now`, `waystone_now`, `waystone_ties`, `waystone_refused` | [[cell, name], ...]; cell, name; [cell, ...]; why | Names go to everyone, ties only to their own player. |
| C -> H | `req_map`, `req_map_flag` | (none); place or null | MapSync (S20-2, protocol 89): all that has been seen of the land, please; put my flag there (x, z), or take it away. |
| H -> C | `map_all`, `map_seen`, `map_flag` | [[tile x, tile z, 64 bits], ...]; the same for tiles that changed; place or null | What has been seen goes to everyone who asked, a flag only to its own player. |
| C -> H | `req_boats`, `req_boat_launch`, `req_boat_use`, `req_boat_take`, `req_boat_leave` | (none); slot, cell, yaw; id; id; (none) | BoatSync (S7-18, protocol 61): all boats, please; launch the one in my slot on the water there; E: get in or out; take up the empty one; I was taken elsewhere. The host checks reach, the water, the seats and the inventory. |
| C -> H | `req_boat_row` | throttle, steer | The rower's keys, 20 a second (unreliable). Ignored from anyone else; let go after half a second of silence. |
| H -> C | `boat_now`, `boat_gone` | id, position, yaw, rower, passenger, pet; id | A boat, at each change and to late joiners; it was taken up. |
| H -> C | `boat_pose`, `boat_stands` | id, position, yaw, speed | 20 a second while it moves (unreliable); once when it rests (sure to arrive). |
| C→H | `req_wreck()` | a guest who is ready asks | ShipSync (S18-5) |
| H→C | `wreck_now(origin, turned, fresh)` | when the Mist Captain's wreck comes ashore, and on asking; its blocks are world edits | ShipSync |
| C→H | `req_hook(id)` | right click on a sled: hook it behind the one next to it, or unhook it | SledSync (S18-3) |
| H→C | `sled_hooked(id, behind)` | at each change and to late joiners; 0: behind none | SledSync |
| C→H | `req_runs()` | a guest who is ready asks for the boards | SledRuns (S18-3) |
| H→C | `runs_now(list)`, `run_clock(state)`, `run_done(name, seconds, best, kind, mine)` | the fastest of each run and one's own best; the rider's clock; to everybody at the finish | SledRuns: the host alone keeps the time |
| C→H | `req_scoop(cell, slot)`, `req_throw(slot, dir)` | snow taken from a block, into that slot if it is empty; the snowball in that slot thrown | SnowSync (S18-2, protocol 87). The host checks reach, snow and pace |
| H→C | `ball_thrown(id, by, from, speed)`, `ball_burst(id, at, who, by)`, `snow_told(what)` | `by` 0: somebody of a village; `who`: the player it hit, or 0 | SnowSync: every peer flies the same arc; the host alone says what is hit |
| both | the same `boat` messages, on the node `SledSync` | as above; the steering counts as rowing | SledSync (S15-4, protocol 84): sleds. `boat_event` kinds: SledSync.TOLD. |
| H -> C | `boat_out`, `boat_event` | position; kind | You are out of it, standing there; a message (BoatSync.EVENTS). |
| H -> C | `tree_falls` | cut, way, 1 or 2 wide, how far down, blocks [x, y, z, id, ...] from the cut | TreeFaller (S7-19, protocol 62): this tree tips over now. Only for looks: its blocks go, and its logs land, as ordinary `edit_delta`s. |
| H -> C | `signs_now`, `sign_now`, `sign_refused` | [[cell, text], ...]; cell, text; why | What signs say. |
| C -> H | `req_pet_care`, `req_fill_bowl`, `req_pet_cares` | id, what, item; x, y, z, item; (none) | PetCareSync (S6-5, protocol 51): feed, brush, stroke, ball, dress or undress (item: the slot); food into a bowl; tell me how every pet is. The host checks reach, the item, and who owns the pet for dressing. |
| H -> C | `pet_care`, `care_event`, `ball_thrown` | id, shown; id, kind, player, item; id, from, to | How a pet is (food, company, coat in fifths, its wish, bond level, neck, head) when that changes; something to say and show; a ball to draw. |
| C -> H | `req_trails`, `req_read` | (none); id, note | TrailSync (S6-4, protocol 49): tell me how far the trails have been followed; I have read the newest note of one (the host checks reach). |
| H -> C | `trail_state` | {id: notes read} | Every trail begun, on joining. |
| H -> C | `trail_read` | id, notes read, player name | Somebody has read a note: the next post (or the chest) is there. |
| C -> H | `req_puzzles`, `req_turn` | (none); key, mirror | PuzzleSync (S5-11, protocol 39): tell me about the light puzzles; turn a mirror one step (the host checks reach). |
| H -> C | `puzzle_state` | {key: {steps, solved}} | What changed, or every touched puzzle on joining. (S11-6: also the singing stones once they are woken.) |
| C -> H | `req_ring` | key, stone | Ring a pillar of the singing stones, or have the post hum (-1). The host checks they stand by it. |
| H -> C | `rang` | key, stone, right | It rang; how many notes of the tune are right (-1: a wrong one). |
| C -> H | `req_heart`, `req_heart_use` | come or go back; a lamp (0 to 3), the great lamp (4), the torn page (5), or a light raised against the Snuffer (6) | HeartSync (S13-1, S13-2; protocol 77; `heart_knock`: he or a shade knocks this player back): the story's last scene, in a hall of no blocks. The host answers with `heart_come` (where the hall hangs, where to stand), `heart_told` (who answers in the dark, the creatures there, who is inside), `heart_state` (ten times a second) or `heart_no` |
| H -> C | `compass_rumors` | landmark ids, the new one or "" | CompassSync (S12-4, protocol 75): every place this player has only heard of. Sent when somebody tells them of one, when one is found, and on joining. Protocol 75 also syncs PlayerController.diving. |
| H -> C | `town_now` | id of the old square, {name, middle, folk: [[number, work, legs of their day, [where they lie, towards their feet] or []]], sees}, number of who has just come or -1 | TownSync (S15-1, S15-2, protocol 83): a restored town as it is now; sent when it changes and to whoever joins. Names, faces and lines follow from the seed. Its people swap as village people do (`req_swap` with their key). |
| C -> H | `req_ending`, `req_iron_door` | - | EndingSync (S17-1, protocol 86): my world is ready; I should like to go through the Snuffer's iron door. |
| H -> C | `ending_state`, `ending_no`, `ending_prize`, `heart_back` | EndingSync.state(), what; why; his belt too?, pack full?; a place | S17-1: how the end of the story stands; the door stays shut for you; the thanks are yours; whoever leaves the hall now comes out there. |
| C -> H | `req_king_steer`, `req_king_swat` | a direction; the number of a guard | KingSync (S14-3, protocol 81): I throw the light of the mirror I stand at that way (or set it up again), or swing at a stone guard. |
| H -> C | `king_told`, `king_home`, `king_state`, `king_knock`, `king_out`, `king_prize` | what; is he there?; hall id, HollowKing.state(); an impulse; a place; his crown too?, pack full? | S14-3: news of him; whether he sits on his throne; the fight, ten a second to those near; he, the ring or a guard has reached this player; he has won and they stand outside his gate; the prize is theirs. `welcome` also names his halls that are not in this world (terrain 13). |
| C -> H | `req_lightspire`, `req_kindle` | -; spire | S22-1 (protocol 90): which spires of Lightspire burn?; give this one's heartstone its eight light shards. |
| H -> C | `lightspire_now`, `lightspire_told` | which burn ("l0" to "l5"), which is waking (-1: none), seconds left; what | S22-1: at each change, and on asking; a word for this player alone. Every peer works out the bright land itself. `welcome` carries the same words among its ids of things that are closed, so that a guest's first land is right. |
| C -> H | `req_swing`, `req_guard`, `req_step`, `req_loose` | way looked, strong?; up?; -; way looked, how far drawn (0..1) | S22-2 (protocol 91): what I do with a light blade, a shield, my feet, a bow. The host checks that I have it, and works out what it strikes from where I stand. |
| H -> C | `combat_state`, `combat_events`, `combat_arrow`, `combat_shield`, `combat_knock`, `combat_waves` | CrystalFight.state(); [[what, id, where], ...]; id, from, velocity, by; power, broken?; impulse, half hearts; spire, wave, of, left | S22-2: the crystal creatures, twelve a second to those near; what happened to them; an arrow flies (every peer works out its way until an event ends it); what my shield can still take; I was struck; how far the fight for a spire is. `lightspire_now` says -1.0 seconds while it is fought for. |
| C -> H | `req_ship_steer`, `req_ship_swat` | a direction; the number of a hand or ball of fog | ShipSync (S14-2, protocol 80): I turn the great lamp that way (fifteen a second while the button is down), or swing at something. |
| H -> C | `ship_told`, `ship_state`, `ship_prize` | what; MistShip.state(); his spyglass too?, pack full? | S14-2: news of his night; where his ship, the beam, the hands and the balls of fog are, ten a second to those near; the prize is theirs. |
| C -> H | `req_thief_grab`, `req_thief_swat` | (none); the number of a magpie | ThiefSync (S14-1, protocol 79): I lay hold of the Bell Thief, or swing at a magpie. |
| H -> C | `thief_told`, `thief_state`, `thief_push`, `thief_prize` | what; BellChase.state(); an impulse; a hand bell too?, pack full? | S14-1: news of his night; where he, his magpies and the bells are, ten a second to those near; a magpie pushes this player; the village's thanks are theirs. |
| C -> H | `req_field`, `req_field_read`, `req_field_hold`, `req_field_use` | (none); (none); a winch or a brake; a drum or a pin | AirfieldSync (S20-3, protocol 89): how far Larkfield has got, please; I have opened the paper plane; I hold this, a few times a second for as long as I do (unreliable); one turn or one blow. |
| H -> C | `field_state`, `field_work`, `field_post` | state, what has just happened; how the winches, drums, brakes and pins stand; village, line, mine?, day | S20-3: where the airfield is and which jobs are done; the work of the moment; a letter has come down in a village (S20-6). |
| C -> H | `req_baron_fire` | from, direction | BaronSync (S20-5): I fire a flare. The host checks where I am and how often. |
| H -> C | `baron_told`, `baron_state`, `baron_prize` | what; SkyBaron.state(); his goggles too?, pack full? | S20-5: news of his evening; where his airship, the hawks and the flares are, ten a second to those near (unreliable); something from his hold is theirs. |
| both | `jeep_*`, `req_jeep*` | as for the jeeps | PlaneSync (S20-4): the planes use the jeeps' messages, each at its own node. The third key of `req_jeep_drive` is up (1) or down (-1) instead of the brake. |
| H -> all | `bell_rung` | origin | S14-1 (ElementSync): somebody rings a hand bell there. |
| C -> H | `req_raid_flare`, `req_raid_swing` | (none); the number of a shade | RaidSync (S13-4, protocol 78): I raise my light against the Snuffer out in the valley, or swing at one of his shades. |
| H -> C | `raid_told`, `raid_state`, `raid_knock`, `raid_prize` | what; NightRaid.state(); an impulse; first time?, pack full? | S13-4: news of his night (everybody); where he is and what he does, ten a second to those within RaidSync.SEEN; he or a shade knocks this player back; what he dropped is theirs. |
| C -> H | `req_story` | (none) | StorySync (S10-1, protocol 73): this guest's world is ready. The host answers with `story_state` if the story has begun (S11-4: with `sites`, the lamps beyond the lane, and `homes`, whose people have come home). |
| C -> H | `req_story_read` | (none) | S10-1: I have opened the letter. The host checks that they stand by it. |
| H -> C | `story_state` | {city, letter, read, lit}, what | S10-1: how far The Last Small Light has got; `what` has just happened ("" for a guest who joins). Each peer works out the valley from the seed and the city. |
| C -> H | `req_parent_state` | (none) | ParentSync (S5-18, protocol 38): this guest's world is ready. The host starts (or picks up) its clock, kept by player ID. |
| H -> C | `parent_state` | {on, phase, left, task, number, total, minutes, codes, salt, nonce} | The host's parent controls for this guest, when something changes and every 10 s. `on` false: the guest's own settings hold. |
| C -> H | `req_break_entry` | proof, code | What was typed on the guest's break screen: sha256(nonce:PIN hash) and the salted hash of an unlock code. The PIN and codes are never sent as typed, and each nonce is used once. (A short PIN could still be guessed by someone recording the family's network: this keeps honest players honest, no more.) |
| H -> C | `break_entry_result` | result, locked | "", wrong or locked (with the seconds left). |
| H -> C | `parent_prize` | error, item, count | A finished task's prize from the host, or no_space (tried again). |

## Join sequence (late join)
0. Client loads the world scene while connecting (before `welcome`), so its PlayerSpawner exists when
   the host starts replicating players. Players: MultiplayerSpawner + one MultiplayerSynchronizer per
   player (position, body yaw, head pitch); each peer is the authority of its own player node, named
   after its peer id. Implemented in `scripts/autoload/multiplayer_manager.gd` (PROTOCOL_VERSION) and
   `scripts/networking/player_spawner.gd`.
1. Client connects and sends `hello`.
2. In ONE frame, host (a) calls `snapshot_packets()` and (b) adds the peer to the `edit_delta` broadcast set.
   This guarantees the joiner receives every edit made after the snapshot.
   (Implementation: `hello` adds the peer to `MultiplayerManager.players`, the broadcast set, and emits
   `peer_joined`; EditSync sends the snapshot from that signal, in the same call.)
3. Host streams the packets. Client state = `DOWNLOADING`: incoming `edit_delta`s go into a buffer.
4. Client calls `WorldEditLog.from_packets()`. On error: show a message, disconnect, or request again.
5. Client applies the buffered deltas with `apply_delta()`. Duplicates (seq <= snapshot seq) are ignored automatically.
   The client starts generating terrain only now, so no chunk is ever built without the downloaded edits.
6. Client state = `LIVE`: build chunks from seed + edits, spawn the player.

## Errors and edge cases
- `apply_delta()` returns `need_resync: true` on gaps or malformed deltas -> send `resync(seq)`.
- Host drops edit requests above a sane rate (suggest 30/s per player) and logs it. Implemented in
  `scripts/networking/edit_sync.gd` (EditSync), which also checks reach from the sender's player
  position on the host, never from the client.
- Host disconnect: clients show "host left" and return to the menu (the host's save is the source of truth).
- Protocol or save-format changes bump their version numbers; never change meaning silently.

## Debug commands worth adding
- `/seq` prints the local seq and edit count. `/hash` prints a checksum of `_flat()` so two machines can compare worlds.
- `/dropnext` (debug builds): host skips sending the next delta to one client, to exercise the resync path on real machines.
  Usage: `/dropnext` (first client) or `/dropnext <peer_id>`; then make an edit and compare `/hash`.
- Two copies on one PC: run the game with `-- --host` in one and `-- --join=127.0.0.1` in the other
  (also `--port=N`, `--name=NAME`). From a shell:
  `godot --path . -- --host --name=Ana` and `godot --path . -- --join=127.0.0.1 --name=Ben`.

## Updates (S5-37)

Not part of the game's RPCs, because it has to work between different versions: a TCP connection to the game's port
number. The guest sends `HAVEN-UPDATE ASK` (one line) and gets the signed note as one line (empty: nothing), or
`HAVEN-UPDATE GET` and gets the bytes of Haven.pck. See `UpdateServer`, `UpdateClient` and `GameUpdate`. Never change
this: packages already out there speak it.
