# Spike 5: A Living, Lovely World (draft)

Built from a full review of `docs/GAME_DESIGN.md` (below) and the goals set on 2026-12-21: **more
refined textures, more biomes, richer landscapes and better creatures**. Spike 4 made the world big
and worth exploring; Spike 5 makes it look and feel alive, and adds the two biomes the design has
always promised: the **Coastal Reaches** and **Ruinwood**.

**The spike in one sentence:** walk from a meadow that now ripples with grass of many greens, through
a Ruinwood where old stone streets lie under the trees and a fox-like creature watches from an arch,
down to a sea cliff where birds wheel overhead, waves break on the sand and a sea cave hides a quiet
grotto.

Everything follows `AGENTS.md`. Pets never die and are never permanently lost (the sea included); the
sandbox works with zero quests and zero AI; content lives in `data/`; every new asset is logged in
`ASSETS.md` (textures stay generated in code, so there is nothing to license); original IP only.

## Review of the design doc (2026-12-21)
Where Haven stands against `docs/GAME_DESIGN.md` after Spikes 1-4. **Built** = there and working;
**Partly** = a first version; **Not yet** = nothing built.

| Design doc | Status | Notes |
|------------|--------|-------|
| Sunlit Meadows, Ancient Grove, Highlands & Peaks | Built | Three biomes, rivers and lakes, cliffs, the first peak. |
| Coastal Reaches, Ruinwood | Not yet | **This spike** (S5-3, S5-4). |
| Lightspire Regions | Not yet | "Later" in the design doc; not this spike. |
| Waterfalls, sheer cliffs, high peaks | Built | S4-7, S4-8. |
| Hanging gardens, floating rock, coastal cliffs and sea caves | Not yet | **This spike** (S5-3, S5-5). |
| Deep forests with god rays | Partly | Groves have mist and glow; no light shafts. **This spike** (S5-10). |
| Valleys with rivers players can redirect or bridge | Built | Rivers, bridges, flowing water (end of Spike 4). Water never drains yet. |
| Ruined cities half-reclaimed by nature | Not yet | Single ruins only (tower, library, bridge, shrine). Ruinwood is the city (S5-4). |
| Villages with NPCs | Not yet | Three NPCs near spawn only. **This spike** (S5-12). |
| A world that keeps surprising far from home | Partly | Biomes repeat across the world, but the eight landmarks all sit near spawn. **This spike** (the goal below, S5-2, S5-11, S5-12). |
| Hidden rooms, readable notes, murals, chests | Partly | The falls nook, library notes, a wall carving, chests. |
| Light and mirror puzzles | Not yet | A small one in the Ruinwood heart (S5-11). |
| Restorable ruins, blueprints | Not yet | Later. |
| Customizable avatar | Not yet | In the "later" list from Spike 4 (character design). |
| Walk, sprint, jump, climb, swim, glide | Built | Ladders, swimming, the glide kite. |
| "You're cold / need rest" feedback, weather | Not yet | Hearts and the daze exist (S4-15). Gentle weather is S5-10 (optional). |
| Blocks that fall, water that flows | Partly | Water flows; no falling sand or gravel. |
| Air and Light tools | Built | Breeze Fan, Dawn Lens. |
| Earth and Water tools | Not yet | Later (an open question below). |
| Plants regrow, trees replanted | Partly | Saplings grow; flowers and plants do not regrow. |
| Clay, crystals, lightstone | Partly | Skystone exists but has no use yet. |
| Crafting stations, tools, building blocks | Built | Workbench, kiln, everyday tools, stairs to doors. |
| Furniture, decor, simple machines, math study items | Partly / Not yet | Beds, lanterns, chests; nothing more yet. |
| Jeep, small plane | Not yet | The jeep comes right after S5-7 (S5-14); the plane is for Spike 6. |
| Pets that never die, bonding, dogs, cats, fantasy creatures | Built | Five species, trust, taming, the fuzz test. |
| Birds, pets that sense discoveries, cat-clan flavour | Not yet | Birds as wildlife this spike (S5-9). |
| NPC routines, memory, hybrid AI dialogue | Built | Three NPCs with daily routes. |
| Optional quests | Not yet | `data/quests/` is empty. Later. |
| Memory stones with real verses | Built | 16 verses, levels, charms. |
| LAN co-op | Built | Late join, saves, roster, compass dots. |
| Strong lighting, fog, per-biome palettes | Partly | Lights, sky, fog by biome. Textures are one palette for all biomes. **This spike** (S5-1). |

**What the review says:** the systems are mostly there. What is thin is the **look** (one 32-pixel
palette everywhere, box-shaped creatures with little movement), the **variety** (three biomes, no
sea, no city), and the **life** (no birds, no fish, nothing moving that is not a pet). That is
exactly where this spike goes.

## Second audit (2026-12-22, before the first LAN tests)
What `docs/GAME_DESIGN.md` asks for against the code after S5-20. Everything the first review marked **This spike** is built.

**Missing, and felt most when several play:**
- **Chests of your own, and handing things to each other.** Nothing in the game stores or passes on items (the design has
  "hauling materials" and shared building). Not in the design by name; found by this audit.

**Partly there:**
- NPCs "remember recent player actions": they know the hour and your pet, not what you built or did.
- Pets: no relationship that grows after taming, no fetch with your own pet, no sensing of discoveries.
- Skystone (the highlands' rare stone) has no use; no clay, no crystals.
- Picked flowers do not grow back (grass, vines, berries and saplings do). Berries cannot be eaten.
- Water never drains (S5-13); sand does not fall.
- Decorating: beds, lanterns, fences; no tables, chairs, shelves or signs.

**Nothing yet:** quests, ruins you restore for a reward (beyond the bridges), blueprints or sketches, math puzzles, Earth and
Water tools, simple machines, the small plane, boats, Lightspire Regions, "you're cold / need rest".

**Beyond the design:** parent controls and tasks, accessories, music, the compass, hearts and dangers, a hundred verses.

## How it maps to the design pillars
| Pillar | In this spike |
|--------|---------------|
| Sandbox first | Two new biomes full of new blocks to gather and build with (sea stone, shells, old city stone, vines). |
| Beauty and wonder | Richer textures, biome colours, light shafts in forests, waves, floating rocks, hanging gardens. |
| Safe companionship | Better-moving pets; new creatures to befriend; pets never drown in the sea or get lost in a city. |
| Meaningful interaction | Ruinwood's old streets tell a quiet story; a grotto and a lighthouse to find. |
| Gentle growth | A small light puzzle; stewardship in the Ruinwood (overgrown, not destroyed). |
| Family multiplayer | More places to say "meet me at the lighthouse". |
| Meaningful interaction | Villages with their own people, far from spawn, so a long trip ends somewhere friendly. |

## Goal: a world that keeps surprising you
However far you travel, new things keep turning up. Every biome, the coast, Ruinwood patches, landmarks
(ruins, groves, waterfalls, lighthouses, grottoes) and villages are spread across the **whole** world
from the seed, in regions, not only around spawn: each region of the world (about 512 by 512 blocks)
has its own share of places, the same on every peer, found by the compass as you go. Spawn keeps its
familiar first landmarks; the rest of the world is never empty of discoveries.

## What has to change first
- **Spike 3 and Spike 4 merged.** natewilldo-eng/elemental-clans#3, then the Spike 4 PR, merged into
  `main` before Spike 5 work begins.
- **One terrain version for the whole spike.** Coast, Ruinwood, floating rock and hanging gardens all
  change the terrain. They go into **one** new version, terrain v6, built up over S5-2 to S5-6 and
  released once (as v5 was in Spike 4). Old worlds keep their ground; golden values are written once.
- **Textures: new rows only at the end.** The atlas (`block_textures.gd`) adds rows only at the end so
  existing tiles keep their pictures; a refined tile replaces its picture but keeps its row.
- **The speed budget stays.** Steady 60 fps on the target laptop at Low, and at least 100 fps uncapped
  at every baseline spot (docs/PERFORMANCE.md). Richer textures, more creatures, wildlife and waves
  are measured against it. New baseline spots: a beach, the Ruinwood heart.

## Tickets (in order; each has a "done when")

### S5-0: The look we're aiming for
A **look sheet** for the family to choose from before any texture changes: the same five blocks
(grass, stone, bark, leaves, planks) drawn three ways, all generated in code: **as today**, **cleaner**
(flatter colour, crisp edges) and **more painterly** (soft colour shifts, brush-like detail). Plus two
creatures (the cat and a new one) drawn as today and with the S5-7 shapes. Shown in a debug scene and
as screenshots in this folder. This answers the design doc's open question "painterly vs. cleaner
voxel".
**Done when:** the family has picked a direction; the choice is written into this plan.
**Built (2026-12-21):** `LookStyles` draws grass, grass side, dirt, stone, bark, log end, leaves and planks in all three styles; the pictures are in `docs/look_sheet/` (swatches, a meadow and a grove in each style). **Choice (2026-12-21): cleaner.**

### S5-1: Refined textures and biome colours
Every terrain tile redrawn in the chosen style: more variety inside each tile, softer joins between
neighbours, a fourth variant per tile (VARIANTS 3 -> 4), grass that overhangs the block edge, stone
with veins and cracks, bark with rings and knots, leaves with depth. **Biome colours:** grass and
leaves are tinted by where they grow (meadow fresh green, grove deep green, highlands grey-green,
coast sandy green, Ruinwood mossy), blended smoothly at biome edges; the tint comes from the seed, so
every peer draws the same. Item icons follow the new tiles.
**Done when:** each terrain block has its new picture; biome tints blend without seams; the hotbar
icons match; the speed budget holds; tests cover the atlas size, tile wrap, and the tint being the
same for the same seed and position.
**Built (2026-12-21):** `CleanTiles` draws 26 terrain and building tiles in four variants whose edges match;
`BiomeTint` and `BiomeTintMap` colour the green (data/biome_tints.json). The coast and Ruinwood colours come
with those biomes (S5-3, S5-4). The look sheet's `LookStyles` and `/look` are retired; its pictures stay.
Stray tan lines along block edges are gone.

### S5-2: Terrain v6 groundwork
The biome map grows from three biomes to five: **coastlines** and seas that recur across the world (the
first sea a few hundred blocks from spawn, never too close) and **Ruinwood** patches between the meadow
and the Highlands, again and again as you travel. **Places by region:** a `regions` helper gives each
512-block region its landmarks, groves, waterfalls and village sites from the seed, so landmarks no
longer stop a few hundred blocks out; the compass learns them region by region. Smooth blends between biomes; no hard straight edges. Version 6 is selected for
new worlds only at the end of S5-6.
**Done when:** `biome_at` returns the five biomes from the seed; the nearest coast and Ruinwood are
within a sensible walk of spawn in every test seed; a trip of 3,000 blocks in any direction passes
new coast, Ruinwood and landmarks in every test seed; old worlds are unchanged; tests cover the biome
map.
**Built (2026-12-21), as a draft:** `TerrainGenerator.use_draft()` turns v6 on for tests and scripts only; new
worlds are still v5 until S5-6. Seas cover about a quarter of the world and the coast is a 50-block strip
beside them. `Regions` gives each 256-block square (four to a region) one place that suits its biome. Far
waterfalls, shrines, enchanted groves and Ancient Groves stand already and the compass finds them; villages
(S5-12), lighthouses (S5-11) and city hearts (S5-4) are chosen spots until their tickets build them. The sea
was on the map only until S5-3 carved it. A one-off like the library stays near spawn (its notes tell one story).
Also fixed: leaving a world while chunks were still loading hung until every queued one was made.

### S5-3: The Coastal Reaches
- **The sea:** open water to the horizon, with gentle waves (the S4-13 water shader) and a tide-line
  of foam on the sand.
- **Beaches and dunes**, **sea cliffs** with **sea stacks** standing off them, **tidal pools** on rocky
  shores.
- **Sea caves:** the first caves in Haven. Short tunnels into the cliffs at the waterline, lit by
  light from the entrance, some with a dry ledge and a small discovery.
- New blocks: sea stone, shell-studded sand, beach grass, driftwood (a log), sea glass (a rare find).
Pets swim to shore as in lakes; nothing in the sea harms anyone.
**Done when:** every test seed has a coast with beach, cliffs and at least one sea cave within a walk
of spawn; a player can swim in the sea and walk into a sea cave; tests cover where the coast, caves
and tidal pools go.
**Built (2026-12-21), in the v6 draft:** `Coast` carves the seas and shapes their shores: beaches with dunes,
rocky shores with tidal pools, and cliffs with stacks. Every world has all three, and a sea cave with a chest,
on the side of its first sea that faces spawn; more caves turn up along other cliffs. Foam is a block of its own
(SURF: water that only looks different). Beach 226 fps, cave 180 (High, uncapped). A v6 column takes about 1.4 to
1.8 times as long to work out as a v5 one, so far land loads more slowly: look at that again before S5-6.

### S5-4: Ruinwood
Forests grown through the streets of an old stone city: low broken walls, arches, paved plazas,
stairways leading nowhere, the stumps of towers, all overgrown with moss and vines, with old trees
growing up through them. Built from **ruin pieces** in `data/structures/ruinwood/` placed on an old
street grid from the seed (semi-procedural: hand-made pieces, generated layout). One **city heart**
per Ruinwood patch: a larger plaza with a fountain basin and a carved archway.
**Done when:** every Ruinwood patch has streets, walls and a city heart; no ruin piece floats or is
cut off by terrain; tests cover the street grid, piece placement and the city heart.

**Built (draft terrain, off until S5-6):** `Ruins`: streets on a 16-block grid, nine kinds of ruin piece on the
lots between, mirrored or turned, with moss and hanging vines, each on a foundation where the ground falls
away. A city heart in every patch with room for one (a sliver of Ruinwood, or one that is all lake shore, has
none): a levelled plaza with a fountain, a carved archway, a chest and a note; it shows on the compass once
found. New blocks: old city stone, mossy city stone, carved stone, vines (climbing them is S5-6).

### S5-5: Landscapes: floating rock, hanging gardens and the small things
- **Floating rock:** rare islands of stone and grass hanging in the air near Highlands cliffs, some
  with a tree or a waterfall spilling off the edge. Reachable by building up, the glide kite or the
  updraft.
- **Hanging gardens:** cliff faces in the Highlands and sea cliffs draped with vines and flowers.
- **Ground cover:** tall grass, bushes, reeds by water, fallen logs, boulders and meadow ponds, so the
  ground between landmarks is never empty.
**Done when:** each new feature appears in every test seed at the expected rarity; floating rock never
touches spawn or covers a landmark; tests cover where each one goes.

**Built (in the draft of terrain v6):** `scripts/systems/building/wilds.gd` (meadow ponds with reeds at
their edge, mossy fallen logs, boulders, tall grass, bushes, and vines in patches on Highlands and sea
cliffs, some in flower) and `sky_islands.gd` (floating rock: one by every world's first Highlands, always
with a tree, and about a dozen in 3 by 3 km; higher ground is always near enough to glide from, and some
have a spring that falls to the ground). New blocks: tall grass, reeds, leafy bush, mossy log, flowering
vines. Building over tall grass replaces it. Berries, climbing vines and lilies are S5-6. Measured
(Medium, 1152 by 648, Direct3D 12): meadow 107 fps, Ruinwood 120 (some land still loading), Highlands seen from the
first island **79**, under the target of 100: look at that, and at how fast new land loads, before S5-6.

### S5-6: New plants and blocks
**Grass spreads** (asked for by the family): bare dirt that is next to grass and open to the sky slowly
turns green again; the host does it, as world edits, a few blocks at a time. **Vines** (climbable, like ladders, and they grow down slowly), **reeds**, **beach grass**, **bushes
with berries** (berries regrow: the design's "plants regrow"), **water lilies**, and the new stones
(sea stone, old city stone, mossy city stone) with stairs and slabs. All in `data/items.json`, drawn
in code, crafted where it makes sense. Terrain v6 is switched on for new worlds here, and golden
values written once.
**Done when:** each can be gathered, placed and crafted where listed; vines can be climbed; berries
regrow; terrain v6 is live for new worlds; golden values are updated and old worlds unchanged.

**Built:** `PlantGrower` (host) spreads grass and moss, grows hung vines to 10 long and ripens berries
(4 to 8 minutes); it only touches places near an edit, so untouched land stays exactly its seed. Its waits
start again after Continue. Berries are picked with E or a right click (`req_toggle`), 2 to 4 at a time;
4 berries and a leafy bush make a new berry bush. Lilies lie on ponds and lake shallows and are laid by looking
at water. Terrain v6 is `TerrainGenerator.VERSION`, protocol 34; v3 to v5 worlds keep their land.
**Speed (Highlands, seed 12345, Medium, 1152 x 648, before the lilies and berries went in):** most of the cost
was 31 creatures doing full physics while resting; at rest they now check their footing four times a second.
v5 land 62-79 fps to 126-137, v6 land 71-78 to 98-113. Remembering trees and heights settles the view in 7.6 s
(v5) and 12.2 s (v6), from 19.4 s and 22.2 s. Measured again with everything in: v6 105-116 fps, settled in 12.8 s.

### S5-7: Creatures that move like creatures
Every species gets a better body and real movement, still built in code from `data/pets/*.json`:
- **Shapes:** more parts and rounder proportions (a head that is not a cube, paws, a snout or beak,
  tails in segments), chosen in the species data.
- **Movement:** legs that walk and run in step with speed, tails that sway, ears that twitch, heads
  that turn to look at you, breathing while asleep, a little hop when happy, shaking off water after
  a swim.
- **Faces:** eyes that blink and close when sleeping.
Applies to the cat, hopper, mosspuff, wild dog and cragling. Comfort view is unaffected (it is about
the camera). The pet state machine and its fuzz test do not change: this is how pets look, not what
they do.
**Done when:** all five species have the new shapes and movements on host and guest; the frame
budget holds with every pet in view; tests cover building each body from its data and the animation
choices for each state.
**Built (2026-12-22):** `PetShape` builds each creature from bevelled boxes, one mesh per part, shared by all of a
kind and coat; the species files gained `snout` and `feet`. `PetAnimator` moves them from the pose and speed
alone, so nothing new is sent and guests see the same. Each player sees a creature look at *them*. A happy hop
follows a treat, being tamed, a good fetch, a visit, getting well, and `follow`. 25 creatures in view (Medium,
1152 x 648): 86 fps, was 69; draws 411, was 914.

### S5-14: The jeep (moved up by the family: comes right after S5-7)
Found broken in a remote ruin (a Ruinwood plaza or a sea cave mouth): repaired with gathered parts,
then driven on the old road and open ground, with room for a second player and a pet. Shared in
multiplayer: the host owns its position. Never harms anyone (it stops for players and pets).
**Done when:** the jeep can be found, repaired, driven and shared; it is saved where it was left;
tests cover repair, seats and saving.
**Built (2026-12-22):** it stands in the old city nearest spawn (in worlds from before Ruinwood, by the library), found by
coming near; then it is on the compass. Parts are in `data/jeep.json` and may be put in a few at a time, by anyone. E gets in
(the first is the driver) and out; a following pet hops in the back, and other pets wait for their person. It climbs one block,
wades one deep, is faster on paths and the old road, and halts for players, creatures and villagers. From deep water or
under the world it is put back on dry ground. `/jeep` says where it is.

### S5-8: New creatures for the new biomes
Original designs, defined in `data/pets/` like the others, each with its own way of being tamed:
- **Coast:** a small, whiskered shore creature that dives for shells and brings them back (taming by
  fetch, thrown into the water), and a sea bird that perches on cliffs (befriended by patience).
- **Ruinwood:** a fox-like creature that slips between the old walls and only comes close to someone
  who visits on different days (taming by return), and a soft moth that glows faintly at dusk.
Names chosen by the family (the forbidden-word test is extended for them). Pets never die, never get
lost at sea or in the ruins, and every new state has a recovery path and a test.
**Done when:** each new creature lives in its biome, can be tamed by its method, follows its person
and goes home like the others; tests cover spawning by biome, taming and recovery.
**Built (2026-12-22):** working names, for the family to change: the **tidewhisk** (low shore; fetch: near water the stick
lands in it, it dives, and brings a piece of sea glass too; follows its person through water), the **skerrel** (sea bird,
4 blocks or more above the sea; patience; walks, and flies when it hurries), the **vinetail** (Ruinwood; three visits on
different days) and the **duskwing** (a moth, always on the wing; one flowering vine; glows from dusk and drifts to
lanterns). Winged ones drift down unhurt. Flying is how they look: they still move over the ground, so every
recovery path is the same as before. In a fetch from the water it only counts once it has been in it, and if it cannot
climb the bank it turns up beside the thrower. They appear only in worlds with a coast and Ruinwood (terrain v6).

### S5-9: Wildlife
Creatures that are not pets, just life: **birds** that cross the sky in small flocks and settle on
trees and roofs, **fish** that dart in lakes and the sea, **butterflies** over meadow flowers by day,
**crabs** on the beach. They are drawn by each peer from the seed and the shared hour (like the dark
mist: never sent), they scatter when you come close, and they never interact with pets or players.
**Done when:** each kind appears where and when it should on every peer alike; they scatter on
approach; the speed budget holds; tests cover where and when each appears.
**Built (2026-12-22):** butterflies by day over flowers in the meadow; crabs on sand near the sea, which scuttle off and
dig in; shoals of 3 to 5 fish in water at least 2 deep; flocks of 3 to 6 birds that sit on a treetop or a roof, fly over to
another and back, and circle up when someone comes near. What each peer sees is the same but for the scattering, which
each works out from the players it sees. Pick the flower, drain the pond or fell the tree and they go too (birds stay on
the wing). Half as many at Low. `/wildlife` says how many are in view.

### S5-10: Atmosphere
- **Light shafts** through forest canopies and in the grove at golden hour (cheap: angled glowing
  planes that fade with distance, scaled by graphics quality).
- **Biome palettes:** fog and sky colours for the coast (bright, salt-blue) and Ruinwood (green-gold,
  hazy).
- **Gentle weather (optional):** now and then a soft rain or a drifting fog bank, beautiful more often
  than not, shared by every peer from the seed and clock. Never harmful.
- **Sounds:** waves on the coast, birdsong by day, wind in the Ruinwood trees.
**Done when:** light shafts show in forests at golden hour and can be turned off at Low; the new
biomes have their own fog and sky; sounds play by place and time; tests cover the weather schedule
(if chosen) and the palettes.
**The rest built (2026-12-22):** shafts of light under the trees of woods, the grove and Ruinwood from 6 to 9:30 and 15:30 to
18:20 (not in rain, none at Low, gone with a felled tree); the coast is bright and salt-blue and Ruinwood green-gold and hazy
(data/day_night.json), and sunsets keep their colours; waves near the sea, a dawn chorus that quietens through the day and
hushes in rain, and wind in Ruinwood's leaves, all silent underground.
**Weather built (2026-12-22; the family chose it first):** about four
days in ten have a shower of 2.5 to 4.5 hours (two to four minutes), three in ten have fog banks early in the morning, never
both at once, and the first day is clear. Rain stops at roofs, leaves and water, and is quieter under cover; where the ground
is above 78 it is snow. It never hurts, slows or changes anything. sync_hour now carries the day too, so guests have the
host's weather (protocol 37). `/weather` tells you when it rains next; the host can set rain, fog, clear or auto.

### S5-11: New landmarks
- **The lighthouse ruin** on coastal headlands: climbable, with a lamp room that can be lit again
  with a lantern (it then shines at night for everyone and keeps the dark mist off the headland).
- **The grotto:** one sea cave that opens into a hidden pool lit by glowing growth.
- **The Ruinwood light puzzle:** in a city heart, three mirrors to turn (right click) so a beam of
  light from a gap in the wall reaches a carved stone; it brightens and a chest opens. The design's
  first light puzzle. Optional, never blocks anything.
Lighthouses and grottoes recur along coasts across the world, and every Ruinwood city heart has a
puzzle (S5-2's regions). Each landmark shows on the compass once found (S4-14).
**Done when:** each landmark stands in every test seed; the lighthouse can be relit and stays lit
(saved); the puzzle can be solved by any player and is saved; tests cover placement, relighting and
the puzzle.
**Built (2026-12-22), terrain version 7, protocol 39, saves format 14:** a lighthouse and a grotto by every first sea and
along the coasts of the world (new worlds: version 6 land has neither). A light block on the lamp's stand lights it, read
from the world's own blocks; mist keeps 60 blocks off. The light puzzle needs no blocks, so version 6 worlds have it too.

### S5-12: Villages and their people
Small villages spread across the world (one in about every few regions, never closer than a good walk
from spawn), each fitting its biome: timber houses in the meadow, stone cottages in the Highlands,
stilt houses on the coast, homes mended into old walls in Ruinwood. Each has a well or fountain, a
lantern-lit square, gardens, and **its own people**: three to five NPCs with names, daily routes,
work (a fisher, a baker, a stonemason, a beekeeper...) and fallback lines, made from **data
templates** in `data/npcs/village/` plus the seed, so every village is different and every peer sees
the same people. AI dialogue stays optional (scripted lines with zero AI) and never changes game
state. Villagers are friendly and know about the places nearby ("there's an old lighthouse past the
dunes"). Villages show on the compass once found and the dark mist never gathers in them. Trading
and quests stay later.
**Done when:** every test seed has villages beyond spawn in each biome type; each village has its
houses, square and people on host and guest alike; villagers walk their routes, talk (scripted and
AI) and mention nearby places; tests cover placement, the people made from templates (same seed,
same people), the forbidden-word scan on templates, and no mist in villages.
**Built (2026-12-22), terrain version 8:** new worlds only. Each village is put together from the pieces in
`data/structures/village` on ground levelled for it; its people come from `data/npcs/village/people.json`. No trading yet.
`/village [meadow|highlands|coast|ruinwood] [go]` finds the nearest.

### S5-13: Refinements carried over from Spike 4
Small things left from Spike 4: a pet near a gloomwisp hides behind its person; flowing water that
**drains** when its source is cut off; gloomwisp numbers tuned after family play (data/shadows.json);
the dark mist made a little darker if the family wants it.
**Done when:** each is done or deliberately dropped, with tests where it changes behaviour.

### S5-15: The progress booklet (proposed, asked for 2026-12-21)
A booklet each player can open, that fills in as they play: places found, creatures befriended, blocks
and things made, memory stones answered, and a page of small achievements. Entries not found yet show
as a faint outline, never as a chore list. The host keeps it, saved by player ID.
**Done when:** each kind of entry is recorded once and saved; the booklet opens and reads well with a
keyboard and mouse; achievements live in data/ as JSON; tests cover recording, saving
and joining late.

### S5-16: Levels and upgrades (proposed, asked for 2026-12-21)
Exploring, building, befriending and finding things earn experience and levels, which are spent on
upgrades. Nothing is lost by being dazed. The host counts and spends. **To decide first:** what levels
buy. Suggested: gentle things (faster digging, a longer glide), so nobody falls behind in co-op.
**Done when:** the upgrades are chosen; levels are earned, spent and saved; the host refuses a purchase
the player cannot pay for; tests cover earning, spending and saving.

### S5-17: Trails, mazes and puzzles (proposed, asked for 2026-12-21)
More depth for the places players find: **scavenger trails** (a note at one place hints at the next, and
the last one hides something worth the walk), an **overgrown maze** (perhaps in Ruinwood), and more
puzzles beside S5-11's mirrors. From the seed and data/, no AI needed. Always optional: the sandbox works
without them, nothing else is locked behind them, and finished ones go in the booklet (S5-15).
**Done when:** a trail can be followed from its first note to its end in every test seed; the maze can
always be solved; progress is saved and shared in co-op; tests cover each.

### S5-18: Parent controls for the whole game (asked for 2026-12-22; right after S5-10)
Today each PC has its own play timer, breaks, PIN and one task. The family wants the host's parent to set
them for everyone in the game:
- **One set of controls:** the host's timer, break length and tasks apply to every player who joins. The PIN
  stays on the host's PC (typed on a guest's break screen, only a one-time proof of it is sent).
- **A list of tasks**, not just one. Each finished task earns more play time (its own number of minutes); when
  that runs out the next task on the list comes up.
- **Unlock codes:** a task can have codes from the family's chore app, typed in by the parent. A code marks that task
  done with no PIN, and works once. The game never connects to the app.
- **Random prizes:** a finished task gives a prize picked at random from a list in data/, not always the
  Sunrise Lantern.
**Done when:** a guest's timer, break and tasks come from the host; tasks are served in order and each adds its
time; the parent approves on either PC; prizes are drawn by the host; tests cover all of it.
**Built (2026-12-22):** ParentSync keeps a clock per guest on the host. After the play time comes a break, then the first
task; each finished task gives its own play time and the next task follows straight on; after the last, a new round
starts with a break. Codes are kept only as hashes. While hosting, F4 opens the settings (with the PIN) with a list of who is
playing: approve, end a break, +10 minutes. With the host's controls off, each PC's own settings hold as before.

### S5-21: Player characters (asked for 2026-12-22, before the LAN package)
Each player picks colours for skin, hair, top, trousers and boots in the main menu ("Your character"), beside a figure
that shows them. Saved per player, seen by everyone, with a name above.
**Built (2026-12-22):** protocol 40. Players and villagers share one figure. Hair styles, faces and hats are for later.

### S5-22: Quiet music (asked for 2026-12-22, before the LAN package)
Original soft piano-style pieces inspired by classical music, made in code, with a lofi mood: one plays now and then at
random, fading in and out, with long quiet gaps between. A volume slider, down to off, saved per player.
**Done when:** the pieces play at random and never two at once; the slider works and is kept; nothing is sent over the
network; tests cover the choosing and the gaps.

### S5-23: More memory stones and verses (asked for 2026-12-22, before the LAN package)
Stones closer together, about 100 verses (public domain, exactly as published, easy to hard), and each player's
progress: how many of them they have remembered, and which.
**Done when:** about 100 verses load and are checked against their source; stones are met noticeably more often; each
player sees their own count and list, also as a guest; old saves keep what was remembered.

### S5-24: More than one jeep (asked for 2026-12-22, before the LAN package)
Several jeeps in a world, each found, mended and kept separately, so that players can drive at the same time.
**Done when:** two players each drive their own jeep at once; every jeep is saved; a world saved with one jeep keeps
it; rescue, seats and the pet's place work for each.
**Built (2026-12-22):** four jeeps, two in the nearest old city and one in each of the next two (JeepFleet). Save format 15.

### S5-25: Games found on your network, and settings in the game (asked for 2026-12-22, before the LAN package)
The main menu lists the games being hosted on the home network (world, host, players): click one to join, no address
to type. Typing one still works. In the world, a key opens this player's settings (music, view, graphics, stones).
**Done when:** a hosted game appears in another copy's list within a few seconds and goes away when it ends; games of
another version are marked; nothing but the name and count is told to the network; settings changed in the world take
effect at once.
**Built (2026-12-22):** LanGames (the menu asks, hosts answer: UDP 7778-7780); F2 in a world, with "Save and leave".

### S5-19: Accessories only tasks can earn (asked for 2026-12-22; needs character design, after this spike)
Hats, scarves, badges and the like for the player's own character, that can only be won by finishing tasks: never
found, crafted, traded or bought. They join S5-18's prize list once characters exist.
**Built (2026-12-22):** 16 accessories in five places (data/accessories.json), about two prizes in five until a player has
them all; O to put them on. Kept by player ID on the host's PC (user://accessories.json), so they carry over to new worlds.

### S5-20: Host without playing (asked for 2026-12-22; after S5-18)
A parent can keep a world open for the family without a character in it: a simple screen with who is playing, their
time left, and the task list to approve. Easy on the PC (nothing drawn behind it).
**Done when:** a world can be hosted with no player of its own; others play as usual; tasks are approved from the screen.
**Built (2026-12-22):** "Host without playing" in the main menu (the saved world, or a new one if there is none). Nothing is
drawn; the land is loaded around each guest instead (HostViewer) so pets have ground. The list is open to see; its buttons
need the PIN and lock again after 5 minutes. The window asks for attention when a task waits.

### S5-26: Ready for several players (review, 2026-12-22)
**Built (2026-12-22), protocol 42:** the land is loaded around every guest, so pets keep up far from the host; a player whose
game crashed can come straight back; slow PCs get more time to open a world; nothing hurts a player on a break and the night
does not wait for them; a parked jeep's place always arrives; an empty world shows "0 playing".

### S5-27: Chests (2026-12-22)
A chest from 8 planks at a workbench. It faces whoever places it, holds 27 stacks and opens with E or a right click.
Anyone may look in any chest, several at once, and all see each change. Click to pick up and put down, drag, or Shift + click to
send a stack across. The host keeps the contents and saves them with the world (save format 16). A chest with something in it
cannot be broken, so nothing is ever lost. Not here: handing things straight to another player, and locks.

Also mended: villagers never used the AI even with a key (the sender was let go at once), and the model's thinking cut its
lines off (now the least thinking, and more room).

### S5-28: PCs with basic graphics (first LAN test, 2026-12-22)
A guest with Intel UHD 620 graphics lost its graphics device (0x887a0005) while the world loaded: a frozen picture and a 1 GB
log. It then played well with Vulkan on Low. Now: everyone starts on Low until they choose; a lost device closes the game with
a message (saved first, Low next time); the package has a second way to start, with Vulkan. Same protocol (43).

### S5-29: Everyone sees through their own eyes (first LAN test, 2026-12-22)
With three or more players, someone joining could move another player's view into somebody else's head: every body came with a
camera that was on, and switching it off let the engine pick any other. Now only your own body has a camera. (The earlier
tests with several copies had no picture, so they could not see it; tests/test_player_camera.gd does.)

### S5-30: Treasure for everyone (after the first LAN test, 2026-12-22)
Finding something never uses it up for anyone else: every player gets the whole of every treasure chest once, sees it open
or closed by their own finds, and hears who found it first. Saved by player ID (save format 17, protocol 44). Older saves
only knew which chests were empty, so those open once more for everyone. Villagers are told only about the pet of the
player they are talking to (they used to hear about the first cat, whoever it belonged to).

### S5-31: Releasing pets (asked for in the LAN test, 2026-12-22)
P, Release, and a second question. A pet from the wild lives at its own spot again (anyone can win it over, and it gets its
old name back); Biscuit waits in the starting meadow. Not while it is hurt, lost or in a jeep. So no pet is ever lost. Players also look after up to five pets now, not three.

### S5-32: Coming home (a player's idea, 2026-12-22)
The old notes ask for things to be mended; now somebody answers. Light a lighthouse and one of the next mornings a keeper
comes to look after it (by the door by day, up at the lamp at night). Mend the old bridge and two wardens come, walk it every
day and hang two lanterns. Repair the library in any style (floor, walls, roof, a light; the notes there say what is still
missing) and a librarian brings the books home and tells of the other old places; twelve of the books are short tales anyone can take down and read, with true hints in them. They stay for good: if the lamp goes out or the bridge breaks they wait and say what is needed.
Later, if players like it: the street-wardens and a market in the old
city, and a page about it in the progress booklet.

Also fixed: a parent's break now starts for everyone together, however late somebody joined.

### S5-33: Charms with powers (asked for 2026-12-22)
The three keepsakes work while they are in the pack. Sprout: saplings you plant grow in half the time. Lamp: a soft glow at
night that keeps the dark mist off you and whoever walks with you (gloomwisps still come). Star: wild creatures trust you as
easily as in an enchanted grove. Hovering over one says what it does.

### S5-34: The watch (2026-12-22)
Close the gaps round the watchtower's lookout and set two lights up there: two watchkeepers come, live beside the tower by day
and climb up to walk the lookout at night. While it is whole and lit, the dark mist keeps 120 blocks away. The note up there
says what is missing, and Wren hints at it. (The lookout's plain damage was always there: no change to the terrain.)

### S5-35: Going to each other (2026-12-22)
T shows who else is here, with "Go to" and "Bring here". The host just does it; everyone else asks, and the other player
answers with Y or N. You arrive on firm ground beside them; whoever rides in a jeep gets out first; pets catch up.

**Later (asked for 2026-12-22):** secret messages that only the Dawn Lens shows.

**Later (asked for 2026-12-22):** a parent gives each player their own tasks in the F4 window, instead of one list for everyone.

## Open questions
- **Look:** decided 2026-12-21: **cleaner** (S5-0).
- **Texture size:** stay at 32 pixels a tile, or try 64 on High only? 64 looks finer but costs memory
  on the target laptop.
- **The jeep:** decided 2026-12-21: in this spike, right after S5-7 (S5-14).
- **Weather:** decided 2026-12-22: in this spike (S5-10).
- **Caves:** only sea caves this spike, or the first underground caves everywhere?
- **Villages:** how many (one every few regions?), and should villagers trade later?
- **New creature names:** the family's choice (original only).
- **Levels:** what do they buy (S5-16), and do the booklet and levels belong in this spike or Spike 6?
- **Earth and Water tools:** a Water tool would suit the coast and flowing water. This spike, or
  later?

## Deliberately not in this spike
Lightspire, the plane, quests, character design and camera views (Spike 4's "later" list), hunger,
tools wearing out, boats, underground caves everywhere (unless chosen above), online play.

## Later (unchanged from Spike 4's list)
Health and hunger beyond hearts, tools wearing out, character design, hands and tools, camera views,
a compass tied to a waystone, setting your spawn with a bed, restorable ruins, quests.
**Weather events** (asked for 2026-12-22): heavy rain that raises the rivers, floods low ground for a while or washes out a
bridge the players then rebuild together. Gentle: floods never wreck what a family built, and Peaceful switches them off.

### S5-36: The catacombs (2026-12-22, terrain version 9)

- Under most of Ruinwood's city squares (`Catacombs`, from the seed): a stairwell in the square leads down to
  a maze of small rooms and passages. Carvings tell of the families who wintered there. No bones, no horror.
- Five old lamp stands wait for a lantern or a torch. When all five burn, the sealed chest in the furthest room opens.
- One more room is walled up. Messages that only the Dawn Lens shows (`hidden` inscriptions) lead to it; the
  wall can be dug through.
- Dark at every hour; lanterns and the Lamp Charm shine there by day too. A gloomwisp may drift about (one near a
  player at most), never near a lamp that burns, never in Peaceful. The dark mist stays outside.
- Jeeps never start on a stairwell, and one saved where an older world gets one is moved beside it.
- The land is version 8 plus the halls and nothing else (tested block for block), so a version 8 world is given
  them when it is opened. A square where someone has built or dug in the way keeps its ground: its id goes in
  `closed_catacombs` (save format 19) and guests get the list in `welcome` (protocol 47). Older worlds stay as they are.

### S5-37: Updates from the host's PC (2026-12-22)

- A packaged game asks the host, before joining, whether it has a newer one. "Update and join" fetches Haven.pck
  (about 7 MB), starts the game again from it and joins by itself. "Not now" joins as before if the versions fit.
- Only a note signed with the maker's private key is taken, only for a newer build, and the file must match it.
  The key is made once (`tools/sign_update.gd --make-key`), git-ignored, and never in a package.
- The new files go beside the old ones and take their place only once the new game has reached its menu. The one
  before stays as Haven.old.pck.
- Who hands it on: a copy run from the project gives what is in `build/updates` (`tools/make_package.sh` puts it
  there; copy it into the project folder that hosts), a packaged copy gives its own files. Both only if they fit
  the host's own protocol.
- A new Haven.exe or voxel library still needs a new zip: `GameUpdate.ENGINE` says so.


### S5-38: Paint for the jeep (2026-12-22)

Ten colours (`data/jeep_paints.json`). Each is won once: as a prize for a real-world task, or for remembering verses at
memory stones (the first at 10, then one every 10; verses remembered before count). A paint is kept by player on
the host's PC, like the things to wear, and never runs out. Beside a mended jeep, O shows the colours won; a click paints
it, for everyone to see. The jeep's own green is always there. Saved with the jeep (`paint`).

### S5-39: Mending an old city square (2026-12-22)

A square is mended when its paving has no holes (the way down to the catacombs does not count), its six columns stand four
blocks tall and four lights burn on it, all in any style. The note there lists what is missing. Then the street-wardens'
chest opens (once for each player), the dark mist keeps 40 blocks away, and one of the next mornings two street-wardens
move in. Nothing generated changes, so it works in worlds that exist already. What was generated in a square is worked
out on a worker thread: on the main one it held up whoever walked up to it for up to two seconds.

### S5-40: Boys and girls, and everyone looks finer (2026-12-22)

People are drawn with the same bevelled boxes as the creatures: a face with eyes that blink, brows, a nose and a smile,
shaped hair, hands, boots and real clothes. In the main menu a player picks boy or girl, one of nine hair styles, one of
five outfits (shirt, tunic, overalls, jacket, dress) and an eye colour besides the colours there were; any style and
outfit goes with either. Colours chosen before are kept. Villagers, Wren and everyone who moves back in look like this
too, with names to match. The boxes are now stretched from one pattern by the engine, which made building a person
(and every creature and jeep) about six times as fast, with the very same shapes.

### S5-41: Learning the verses by heart (2026-12-22)

Each player has a set of six verses that keeps coming back: any memory stone shows the one they practised longest ago.
A verse takes five right answers, with more of its words gone each time: twice with the whole verse to read first, then
without, and at last every word from memory (a long verse in pieces of a few words). Wrong words are marked and tried
again; after many slips, or after looking at the verse again, the same step comes once more. A verse known from memory
joins the player's list and a new one takes its place, easy ones first. Its keepsake comes the first time, as before;
jeep paint counts the verses known (since S6-29: every stone solved). What was remembered before stays remembered (save version 20). V shows the set.
