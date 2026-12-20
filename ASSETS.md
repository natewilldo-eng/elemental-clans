# Asset Log

Every non-code asset (models, textures, sounds, fonts, music) must be listed here
with its source and license BEFORE it is committed. No unlicensed assets.

| File | Source (URL / author) | License | Commercial use OK? | Date added |
|------|-----------------------|---------|--------------------|------------|
| addons/zylann.voxel/ (Voxel Tools 1.4.1 GDExtension) | https://github.com/Zylann/godot_voxel/releases/tag/v1.4.1x (Marc Gilleron) | MIT (addons/zylann.voxel/LICENSE.md) | Yes (keep license notice) | 2026-12-19 |

## Generated in code (no asset files)
These are made by the game's own scripts at startup, so they are original and need no license:
block textures (`scripts/systems/building/block_textures.gd`, including the Spike 3 birch, pine and elderwood bark and leaves, moss, fern, glowcap and the three new saplings), the night-sky stars
(`scripts/world/day_night.gd`), the pets' box models (`scripts/world/pet_body.gd`, shaped by `data/pets/*.json`: the cat in eight coats, and from Spike 3 the meadow hopper, the moss puff and the wild dog, all original designs), the NPC figures (`scripts/world/npc_body.gd`), the memory stone (`scripts/networking/memory_sync.gd`), the wall carving (`scripts/networking/structure_sync.gd`), the glide kite (`scripts/player/player_controller.gd`), the item pictures in the hotbar and inventory (`scripts/ui/item_icons.gd`, drawn from the block textures plus small drawings, including the clover sprig) and the block/landing sound effects (`scripts/systems/effects/block_sfx.gd`).
