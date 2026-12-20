# Haven (working title; formerly Elemental Clans)

Co-op voxel sandbox with permanent pets and living NPCs. LAN-first, commercial path later.
Design: docs/GAME_DESIGN.md. Current plan: docs/SPIKE2_PLAN.md.
See AGENTS.md for architecture and rules.

## Status
- [x] Pet state machine with never-permanent-loss recovery paths + tests
- [x] NPC dialogue pipeline (validator, scripted + Gemini providers, retry/fallback, limits) + tests
- [x] 3 NPCs with 24 fallback lines each
- [x] Spike 1 core logic: edit log (validation, deltas, late-join snapshots, resync) and versioned saves + tests
- [x] Items, inventory, data-driven crafting (7 recipes), deterministic terrain generator + tests
- [ ] Spike 1 in-engine: player, block placement, host/join, wiring (see docs/TICKETS_SPIKE1.md)
- [ ] Pet and NPCs placed in the world

## Run the tests
Install Godot 4.4.1 (see VERSIONS.md), then:

    GODOT=/path/to/godot ./run_tests.sh

Optional: test the real HTTP transport against a local mock server:

    python3 tools/mock_gemini_server.py 8765 &
    GEMINI_MOCK_URL=http://127.0.0.1:8765/v1beta GODOT=/path/to/godot ./run_tests.sh

## Try real Gemini dialogue (once you have a key)
    cp config/secrets.cfg.example config/secrets.cfg   # then add your key
In a scene script:

    var transport := GeminiHttpTransport.new(self)
    var provider := GeminiProvider.from_config_file("res://config/secrets.cfg", Callable(transport, "send"))
    var dialogue := DialogueService.new(provider)
    var npcs := NPCLoader.load_all()
    var reply: Dictionary = await dialogue.request_line(npcs["maren_ashgrove"], {"situation": "greet"}, "")
    print(reply)   # {line, emotion, intent, source: "ai" | "scripted", ...}

If `source` is "scripted", read `fallback_reason` to see why.
