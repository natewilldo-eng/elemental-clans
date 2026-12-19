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
| C -> H | `req_edit` | x, y, z, block_id | Host takes the player id from `multiplayer.get_remote_sender_id()`. Never trust an id in the payload. Pass the player's server-side position as `player_pos` to enforce reach. |
| H -> all | `edit_delta` | delta dict from `request_edit()` | Includes the host's own edits. |
| H -> C | `edit_rejected` | error string | Client plays a "nope" sound / reverts any predicted block. Phase 1 has no prediction: wait for the echo. |
| C -> H | `hello` | protocol_version, display_name | Host rejects mismatched protocol versions with a readable message. |
| H -> C | `snapshot_packet` | one entry of `snapshot_packets()` | Header first, then edit packets, in order. |
| C -> H | `resync` | have_seq | Host answers with `edits_since(have_seq)` as `edit_delta`s, or a full snapshot if that returns null. |

## Join sequence (late join)
1. Client connects and sends `hello`.
2. In ONE frame, host (a) calls `snapshot_packets()` and (b) adds the peer to the `edit_delta` broadcast set.
   This guarantees the joiner receives every edit made after the snapshot.
3. Host streams the packets. Client state = `DOWNLOADING`: incoming `edit_delta`s go into a buffer.
4. Client calls `WorldEditLog.from_packets()`. On error: show a message, disconnect, or request again.
5. Client applies the buffered deltas with `apply_delta()`. Duplicates (seq <= snapshot seq) are ignored automatically.
6. Client state = `LIVE`: build chunks from seed + edits, spawn the player.

## Errors and edge cases
- `apply_delta()` returns `need_resync: true` on gaps or malformed deltas -> send `resync(seq)`.
- Host drops edit requests above a sane rate (suggest 30/s per player) and logs it.
- Host disconnect: clients show "host left" and return to the menu (the host's save is the source of truth).
- Protocol or save-format changes bump their version numbers; never change meaning silently.

## Debug commands worth adding
- `/seq` prints the local seq and edit count. `/hash` prints a checksum of `_flat()` so two machines can compare worlds.
- `/dropnext` (debug builds): host skips sending the next delta to one client, to exercise the resync path on real machines.
