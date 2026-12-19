# Spike 1 Tickets (paste one at a time into Claude Code)

Prefix every ticket with:
> Read AGENTS.md and docs/EDIT_PROTOCOL.md first. Do only this ticket. Run ./run_tests.sh before finishing; it must exit 0. Do not change the behavior of WorldEditLog, WorldSave or PetStateMachine; if you think they need changing, stop and explain why instead.

**Setup (do by hand first):** pick the Voxel Tools release that supports Godot 4.4.x, install it into `addons/`, and record both versions in VERSIONS.md. If the pinned release needs a different Godot version, update VERSIONS.md, `.github/workflows/tests.yml`, and re-run the tests.

---

## T1: Flat blocky world + first-person player
Create `scenes/world/world.tscn` with a Voxel Tools blocky terrain (VoxelTerrain + VoxelMesherBlocky + a small VoxelBlockyLibrary with air, grass, dirt, stone) generated from an integer seed using the EXISTING `TerrainGenerator.block_at(seed, x, y, z)` (do not modify it; it is pinned by golden tests). A VoxelGeneratorScript wrapper should simply call it per voxel. Add `scenes/player/player.tscn`: first-person CharacterBody3D, WASD + mouse look + jump, gravity.
**Done when:** you can walk around the generated world and the same seed gives the same terrain on every run.

## T2: Local block place/break
Raycast from the camera (reach 6 blocks), highlight the targeted block, left-click breaks, right-click places the selected hotbar block (hotbar stub: keys 1-5 select grass, dirt, stone, planks, glass). Route every edit through ONE function, `BuildingController.request_edit(pos, block_id)`, which for now calls a local `WorldEditLog.request_edit()` and applies the returned delta to the VoxelTool. Never call VoxelTool.set_voxel from input code. Set `log.terrain_getter` to TerrainGenerator.block_at so redundant edits are rejected. Block ids come from data/items.json (ItemRegistry); the hotbar draws from `Inventory` (items are consumed on place, and a broken block adds `ItemRegistry.item_for_block(id)` to the host's inventory; creative mode can come later).
**Done when:** edits render, and `WorldEditLog.edit_count()` matches what you changed.

## T3: Host / join over ENet
Main menu with Host and Join (IP field, default port 7777; all strings from data/strings.json). `scripts/autoload/multiplayer_manager.gd` wraps ENetMultiplayerPeer, emits signals (peer_joined, peer_left, connection_failed). Players spawn via MultiplayerSpawner; positions via MultiplayerSynchronizer. Implement `hello` with a protocol version.
**Done when:** two machines on the LAN see each other's players moving; disconnects are handled without errors.

## T4: Synchronized edits
Implement `req_edit`, `edit_delta`, `edit_rejected` from docs/EDIT_PROTOCOL.md. On the host, `BuildingController` calls `WorldEditLog.request_edit(sender_id, pos, id, sender_server_position)`. Clients only apply deltas they receive. Add the `/seq` and `/hash` debug commands.
**Done when:** both players see each other's edits live, `/hash` matches on both machines, and a rejected edit (try building 50 blocks away) is refused.

## T5: Late join + resync
Implement the join sequence and `resync`. Add the `/dropnext` debug command.
**Done when:** a third machine joining mid-session sees the full world; after `/dropnext`, the affected client detects the gap, resyncs, and `/hash` matches again.

## T6: Save / load
Host saves with `WorldSave` every 2 minutes, on quit, and via a Save button, to `user://worlds/<name>.json`. A "Continue" menu option loads it (show a clear message on `newer_version` or `corrupt`). Pets are saved too (none exist yet: pass an empty array).
**Done when:** quit, relaunch, Continue, and the world is intact; deleting the main file still loads from the .bak.

---

## Already built and tested (do not rewrite)
WorldEditLog, WorldSave, TerrainGenerator, ItemRegistry, Inventory, Crafter, PetStateMachine, DialogueService + providers. Tickets only wire these into scenes and the network.

## After the gate (all six pass on real machines)
T6.5 (optional, small): crafting UI. A panel listing `Crafter.craftable_recipes()`, a Craft button that sends a host request, and a Workbench station check (player is within 4 blocks of a workbench block).\nT7: pet in the world (PetStateMachine drives a cat node: follow, injured, lost, spirit return; host-owned, replicated to clients).
T8: NPC placement + dialogue UI using DialogueService (host makes the Gemini call and sends the resulting line to the talking player).
