# Pinned Versions

| Component   | Version        | Notes |
|-------------|----------------|-------|
| Godot       | 4.4.1-stable   | Tests run headless on this exact build. |
| Voxel Tools | 1.4.1 (GDExtension, release tag `v1.4.1x`) | From https://github.com/Zylann/godot_voxel/releases/tag/v1.4.1x, installed in `addons/zylann.voxel/`. Needs Godot 4.4.1+. Windows binaries are x86_64 only: on Windows ARM64 use the x64 Godot editor (it runs under Windows' x64 emulation), not the arm64 build. |
| Gemini model| gemini-3.8-flash (default, configurable) | Checked 2026-12-19. Sampling params (temperature/top_p/top_k) are deprecated and intentionally not sent. Re-check model names before release. |

Update this file whenever any of these change.
