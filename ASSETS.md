# Asset Log

Every non-code asset (models, textures, sounds, fonts, music) must be listed here
with its source and license BEFORE it is committed. No unlicensed assets.

| File | Source (URL / author) | License | Commercial use OK? | Date added |
|------|-----------------------|---------|--------------------|------------|
| addons/zylann.voxel/ (Voxel Tools 1.4.1 GDExtension) | https://github.com/Zylann/godot_voxel/releases/tag/v1.4.1x (Marc Gilleron) | MIT (addons/zylann.voxel/LICENSE.md) | Yes (keep license notice) | 2026-12-19 |

## Generated in code (no asset files)
These are made by the game's own scripts at startup, so they are original and need no license:
block textures (`scripts/systems/building/block_textures.gd` and `clean_tiles.gd`, including the Spike 3 birch, pine and elderwood bark and leaves, moss, fern, glowcap, the three new saplings, the player bed's quilt and frame, the Sunrise Lantern, and the Spike 4 ladder, torch, door (and its mirrored handle), still water and the kiln, and the Spike 5 sea stone, shell sand, beach grass, driftwood, sea glass and surf, city stone (plain, mossy, carved), vines (plain and in flower), tall grass, reeds, bushes (with and without berries), water lilies and mossy fallen logs), the night-sky stars
(`scripts/world/day_night.gd`), the light shafts, waves, birdsong and rustling leaves (S5-10, `scripts/world/light_shafts.gd`, `light_shafts.gdshader` and `place_sounds.gd`), the rain, snow, fog banks and rain sound (S5-10, `scripts/world/weather_view.gd` and `rain.gdshader`), the wildlife (S5-9, `scripts/world/wildlife_view.gd` and `wildlife.gdshader`), the pets' models (`scripts/world/pet_shape.gd`, shaped by `data/pets/*.json`: the cat in eight coats, and from Spike 3 the meadow hopper, the moss puff and the wild dog, and from Spike 5 the tidewhisk, skerrel, vinetail and duskwing, all original designs), the jeep and its soft engine hum (`scripts/world/jeep_body.gd`, S5-14, an original design), the rowboat and the splash of its oars (`scripts/world/boat_body.gd`, S7-18, an original design), the creak of a falling tree (`scripts/world/tree_fall_view.gd`, S7-19), the NPC figures (`scripts/world/npc_body.gd`), the memory stone (`scripts/networking/memory_sync.gd`), the wall carving (`scripts/networking/structure_sync.gd`), the glide kite (`scripts/player/player_controller.gd`), the item pictures in the hotbar and inventory (`scripts/ui/item_icons.gd`, drawn from the block textures plus small drawings, including the clover sprig, the berries, the four memory stone charms, and the Spike 4 fence, gate, stairs, door, charcoal and the wooden and stone pickaxe, axe and shovel), the cracks on a block being broken (`scripts/player/dig_cracks.gd`, drawn in code) and the block/landing sound effects (`scripts/systems/effects/block_sfx.gd`).
- `docs/graphics_audit/*.jpg` (2026-12-24): screenshots of Haven for docs/GRAPHICS_AUDIT.md.
- `docs/look_sheet/*.jpg` (S5-0): screenshots of Haven with its code-generated textures, drawn in three styles to choose from.

- `data/music/silent_night.res`, `data/music/joy_to_the_world.res` (S6-16): two Christmas carols in the public domain, arranged and played by the project's own code (as below). "Silent Night": melody by Franz Xaver Gruber, 1818. "Joy to the World": the tune "Antioch", Lowell Mason, 1836-1848. No recordings, samples, words or modern arrangements used.
- `data/music/jingle_bells.res`, `data/music/deck_the_halls.res`, `data/music/the_first_noel.res`, `data/music/o_come_all_ye_faithful.res` (S7-6): four more carols in the public domain, arranged and played by the project's own code (as below). "Jingle Bells": James Lord Pierpont, 1857. "Deck the Halls": the Welsh tune "Nos Galan", printed 1794. "The First Noel": traditional, printed 1833. "O Come, All Ye Faithful": "Adeste Fideles", John Francis Wade, about 1743. No recordings or samples.
- `data/music/choir_silent_night.res` (S8-5): "Silent Night" (Franz Xaver Gruber, 1818, public domain) sung without words by voices made by the project's own code (`MusicMaker.make_choir`). No recordings or samples.
- `data/music/valley_tune.res` (S10-1) and `valley_tune_2`, `_3`, `_4` (S11-4: the same with more voices, `MusicMaker.VALLEY_MORE`): the tune of the silent valley, original, composed for the project and played by its own code (`MusicMaker.VALLEY`). No recordings, samples or existing melodies.
- The other `data/music/*.res` (S5-22): six original piano pieces, composed and played by the project's own code (`scripts/systems/music/music_maker.gd`, rendered with `tools/make_music.gd`). No recordings, samples or existing melodies.

## Text: Bible verses (S3-10)

| Asset | Source | License | Notes |
|-------|--------|---------|-------|
| `data/verses/*.json` (100 verses for the memory stones) | World English Bible, British Edition (WEBBE), https://ebible.org/eng-webbe/ (16 read 2026-12-20, 84 read 2026-12-22 and compared with the page by SHA-256) | Public domain ("The World English Bible British Edition is in the Public Domain. Copy freely.") | Wording exactly as published. For use on a stone a verse may start with a capital letter (Isaiah 40:31 "But", 2 Corinthians 5:7 "For", 1 Peter 5:7 "Casting") and an unmatched speech quotation mark is left off at its start or end (such as Matthew 5:14, Matthew 6:27, Joshua 1:9). Passages join their verses with a space. |
