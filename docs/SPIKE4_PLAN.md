# Spike 4: World and Wonder (draft)

Built from `docs/GAME_DESIGN.md` ("richer landscapes, hand-crafted architectural wonders full of small
discoveries, thrilling heights and sheer cliffs") and the goals set on 2026-12-20: more biomes, more
places to find, paths and roads, enchanted groves, and better-looking graphics, on the way to the jeep.

Spikes 1-3 built the systems: the world, LAN play, saves, building, crafting, pets, NPCs, memory
stones, sleeping. The world itself is still small in kind: two biomes, rolling hills, one ruin. Spike 4
makes it a place worth exploring, and worth driving across in Spike 5.

**The spike in one sentence:** follow an old path out of the meadow, cross a river on a stone bridge,
climb into the Highlands past a waterfall, find a ruined library and an enchanted grove on the way,
and watch the lanterns light up as night falls.

Everything follows `AGENTS.md`. Pets never die and are never permanently lost (water included); the
sandbox works with zero quests and zero AI; content lives in `data/`; every new asset is logged in
`ASSETS.md`; original IP only.

## How it maps to the design pillars
| Pillar | In this spike |
|--------|---------------|
| Sandbox first | Everything is there to find; nothing must be done. Water and mountains are new places to build. |
| Beauty and wonder | Rivers, lakes, waterfalls, mountains, enchanted groves, glowing lanterns, better skies. |
| Safe companionship | Pets wade, swim to shore, and never drown or get stuck; deep water leads home like any other trouble. |
| Meaningful interaction | Landmarks with small discoveries: notes in the library, a view from the overlook, a quiet grove. |
| Gentle growth | Sand and glass, stone from the Highlands, one rare mineral saved for later crafting. |
| Family multiplayer | Paths make it easy to meet up; landmarks give places to say "meet me at the bridge". |

## What has to change first
- **One terrain version for the whole spike.** Every change to the terrain makes new worlds look
  different (old worlds keep their ground, S3-2). Water, rivers, mountains, paths, groves and the new
  landmarks all change it. They go into **one** new version, terrain v5, built up over S4-4 to S4-11
  and released once, so worlds are not reshaped four times. Golden values are written once, at the end.
- **Tall terrain needs testing on real hardware.** The world allows heights up to 319, but the player
  loads terrain only about 48 blocks above and below (VoxelViewer view_distance_vertical_ratio 0.5).
  Mountains rising 80+ blocks need that raised, which costs memory and speed.
- **A speed baseline.** The graphics pass (S4-13) and taller terrain both cost frames. Before either,
  we measure on the slowest PC the family uses (this laptop, an Adreno X1 GPU, is the target) so we
  know what we can afford.
- **Spike 3 merged.** PRs natewilldo-eng/elemental-clans#1 and #2, then the Spike 3 PR, merged in
  order before Spike 4 work begins.

## Tickets (in order; each has a "done when")

### S4-0: Speed baseline and a frame counter
A debug command (`/fps`) and an optional on-screen frame counter (F3) showing frames per second,
chunks loaded and draw calls. Record a baseline on the target laptop at the spawn meadow, in the
Ancient Grove and from the watchtower top, in docs/PERFORMANCE.md.
**Done when:** the counter works on host and guest; baseline numbers are written down; a test covers
the command.

### S4-1: Physics that feels right
The groundwork for stairs, ladders, water and mountains. Players step up onto half-height blocks
(slabs, stairs, beds, paths) without jumping; walking off a ledge no longer catches on corners; a
short grace moment lets a jump still count just after stepping off an edge; landing from small
drops feels soft; pushing against a wall slides along it smoothly. Pets get the same step-up. All of
it stays gentle under comfort view (S3-18).
**Done when:** a player walks up a staircase and onto slabs without jumping; a jump just after
leaving an edge works; tests cover step-up height, the grace moment and sliding along walls.

### S4-2: Building blocks: stairs, slabs, ladders, torches, fences and doors
- **Stairs and slabs** in planks and stone, placed facing the player (as beds are).
- **Ladders** on a wall: climb them by walking into them or holding Space; let go to slide down slowly.
- **Torches**, cheap and early (a stick and a little **charcoal**, made by burning logs in a campfire
  or the kiln). They glow by their texture at first and give real light once S4-12 lands.
- **Fences and gates**, and **doors** that open and close with E (for a pet run or a house).

All defined in `data/items.json` and `data/recipes.json`, drawn in code like every other block, and
saved like any edit.
**Done when:** each can be crafted, placed facing the right way, and broken back into its item;
ladders can be climbed up and down; doors and gates open for everyone at once; tests cover placing,
facing, climbing and opening.

### S4-3: Everyday tools
A pickaxe, an axe and a shovel (wood first, then stone), crafted at the workbench. Breaking a block
now takes a moment (hold the button; cracks show on the block) instead of one click. Soft blocks
such as dirt, leaves and plants stay quick by hand, while stone and logs take longer; the right tool
makes its kind of block much faster. Tools never wear out (no durability), keeping it gentle. The
host still checks every break. No screen shake while breaking.
**Done when:** each tool speeds up its own kind of block; breaking by hand still works for
everything; a guest's break is still checked by the host; tests cover the break times and the tools.

### S4-4: Terrain v5 groundwork
Start terrain version 5 behind `version >= 5` (everything in v3 and v4 worlds stays exactly as it
is). A sea level for still water, and a `water` block: see-through, no collision, drawn with its own
material, not breakable or placeable by hand yet. No new landscape yet: this ticket only makes the
version, the block and the tests ready for S4-5 onward.
**Done when:** a new world is v5; v3 and v4 worlds load unchanged; the water block draws; v3 and v4
golden values still pass.

### S4-5: Rivers, lakes and sandy shores (was S3-16)
Low ground below sea level fills with water: lakes in hollows, and rivers carved along winding
low-frequency noise from the hills down to the lakes. Shores and riverbeds are sand; sand can be dug
and smelted into glass at a new **kiln** (workbench recipe), so glass no longer comes only from the
starter kit. Spawn stays dry, and no river cuts through the watchtower.
**Done when:** new worlds have at least one lake and one river within a short walk of spawn; sand
digs and smelts into glass; the watchtower and spawn stay dry; tests cover water placement from the
seed and the glass recipe.

### S4-6: Being in water
Players wade in shallow water (slower) and swim in deep water (Space rises, a gentle sink otherwise;
no drowning, no breath bar). The view is tinted blue-green under the surface. Pets wade, swim to the
nearest shore, and if stuck in water for a while hop out to their person like any other stuck pet.
Wild creatures avoid deep water. Comfort view (S3-18) keeps the underwater view steady (no wobble).
**Done when:** players can cross a river by swimming and climb out; a pet that falls into a lake
always gets out; tests cover swimming speeds and the pet's way out (including the pet fuzz test).

### S4-7: Highlands and Peaks (a third biome)
The biome map gains the Highlands: mountains rising well above the hills, sheer stone cliffs, rocky
outcrops, short wind-bent pines, and snow on the highest peaks. One rare stone, **skystone**, appears
in a few cliff faces (kept for later crafting; for now it is just beautiful). The view distance above
and below the player is raised as far as S4-0's budget allows. Wind sounds high up. A wild creature
of the heights (original design, data-driven like the others) lives here.
**Done when:** a Highlands region with a peak at least 60 blocks above the meadow is reachable from
spawn on foot; peaks are visible from a distance; the frame rate stays within the S4-0 budget; tests
cover the biome map and heights from the seed.

### S4-8: Waterfalls
Where a river meets a cliff edge in the Highlands, it falls: a column of falling water blocks, a pool
at the foot, mist particles and a rushing sound that grows as you get close. Water does not flow or
spread (still blocks only); a waterfall is placed by the terrain, not simulated. A ledge behind some
waterfalls hides a small discovery.
**Done when:** new worlds have at least one waterfall in the nearest Highlands; it has mist and sound;
the hidden ledge can be reached; tests cover where waterfalls go.

### S4-9: Paths and old roads
Worn paths link the places worth visiting: spawn, the watchtower, the new landmarks and the nearest
Highlands. Paths are worked out from the seed (pure functions, like trees and stones): they follow
gentle slopes, bend around steep ground, and are laid as packed dirt with stone edging in places.
Where a path meets a river it crosses on a small bridge (a structure). An old road of worn stone runs
between the two biggest landmarks, wide enough for the Spike 5 jeep.
**Done when:** from spawn a path leads to the watchtower and on to at least two landmarks; paths
cross rivers on bridges; the old road exists; tests check every path is connected and never too steep
for walking.

### S4-10: Enchanted groves
Rare glades, mostly where the Meadow meets the Ancient Grove: a ring of silver-leaved trees around a
clearing of flowers, soft light at dusk, fireflies at night, and a memory stone at the center. A
calm, quiet place (light pushing back the shadow, without saying so). Wild creatures are a little
easier to befriend inside one.
**Done when:** each new world has at least one enchanted grove within a few minutes' walk of spawn;
fireflies show at night; tests cover placement and the taming bonus.

### S4-11: New landmarks
Three new hand-built structures in `data/structures/`, each with a small discovery, placed by
StructurePlacer with room between them:
- **The ruined library** (Meadow or Ruinwood edge): fallen shelves, readable notes (in
  `data/strings.json`) that hint at the world's story, a reading nook to reach by climbing.
- **The stone bridge ruin** (on a river): half-collapsed arches; players can finish it (the first
  "rebuild a ruin" moment: placing the missing blocks shows a small celebration and a note).
- **The overlook shrine** (Highlands): a stone ring on a high ledge with the best view in the world,
  a bench, and a lantern.
**Done when:** each appears in new worlds within reach of a path; the bridge notices when it is
rebuilt; notes are readable; tests cover placement spacing and the rebuild check.

### S4-12: Lights that glow
Lanterns, torches (S4-2), the Sunrise Lantern and glowcaps give real light at night. Only the nearest few are
real lights (a pool of OmniLight3D nodes moved to the lanterns closest to the camera); the rest glow
by their texture. Lights fade in at dusk. Within the S4-0 budget.
- **How far:** lanterns, torches and the Sunrise Lantern light about **6 blocks** around them, bright
  near and fading to nothing at the edge; glowcaps give a softer glow of about 3 blocks. The numbers
  live in data, so they are easy to tune after playing.
**Done when:** a lantern lights the ground and walls around it at night; dozens of lanterns stay
within budget; tests cover choosing which lanterns get a light.

### S4-13: Graphics pass
- **Sky:** sunrise and sunset colors, slow clouds, brighter stars.
- **Water:** a gentle moving surface with soft reflections of the sky.
- **Fog and light per biome:** misty mornings in the meadow, golden light in the grove, crisp air in
  the Highlands.
- **Textures:** a touch-up pass on the most-seen blocks (grass sides, stone, planks, leaves), still
  drawn in code (BlockTextures).
- **A graphics quality setting** (Low / Medium / High: shadows, ambient occlusion, view distance), so
  slower PCs stay smooth. Comfort view and the field of view setting are untouched.
**Done when:** a before-and-after set of screenshots from the same spots; Low holds the S4-0 budget
on the target laptop; tests cover the quality setting reaching the renderer.

### S4-14: Finding your way (optional)
A compass bar across the top of the screen: the directions, the names of landmarks you have
discovered, and a "discovered" line when you first reach one. Each other player in the game shows on
the bar as a dot in their colour, sliding along as you turn, with their name and distance when the dot
is near the middle. No map yet.
**Done when:** a landmark's name shows on the compass once found, for each player; it is saved per
player ID; every other player shows as a dot at the right bearing, and leaves the bar when they leave
the game; tests cover discovery, saving and where a dot sits on the bar.

### S4-15: Rare dangers (falls that cost something, and shadow creatures)
Some real stakes, kept rare and family-friendly. Comes after S4-1 (physics) and S4-7 (Highlands),
since the mountains are where high falls happen.
- **High falls.** Today falls never hurt. From now on, a small or medium fall still lands softly (the
  S3 stagger), but a truly high fall (well above the soft-landing height, the kind only cliffs and
  peaks allow) has a cost. The cost is an open question below; the player is never killed or sent
  far away for it.
- **Shadow creatures.** Uncommon unfriendly creatures (original designs, defined in `data/` like the
  wild pets) that appear only at night, far from lit places, and never near spawn, beds or lanterns.
  They are wisps of the encroaching shadow rather than animals: they drift toward players and nudge
  them back. Players **drive them off** with a light swing of a held tool or a raised lantern or the
  Dawn Lens; a creature that is driven off fades back into the dark (no blood, no bodies). Lanterns
  and torches keep them away, which gives light a real purpose without saying why.
- **Dark mist.** The shadow the watchtower note speaks of becomes something you can see: low banks of
  dark mist that gather at night, away from light, more often the further you are from spawn. Standing
  in it slowly wears you down (you walk a little slower and lose hearts slowly) and shadow creatures
  drift out of it. Light pushes it back: the mist will not come within the reach of a lantern or torch
  (the S4-12 numbers), so lighting a path or a camp makes it safe. It thins at dawn and is gone by day.
  With Peaceful on it is only something to look at.
- **Health, kept simple.** A small number of hearts that refill slowly when out of danger. Losing
  them all means a short daze and waking at your bed (or spawn), with nothing lost but the walk back.
- **Pets are never harmed.** Shadow creatures ignore pets; a pet near one hides behind its person.
  The pet state machine and its fuzz test are unchanged (AGENTS.md: pets never die or get lost).
- **The host decides** every hit, every heart and every respawn; a debug command spawns one.
- **An off switch.** A world setting, "Peaceful", chosen when the world is made (on for the youngest
  players), turns off both shadow creatures and fall costs. Comfort view (S3-18) means no screen
  shake or red flash when hit, just a soft vignette.
**Done when:** shadow creatures appear only at night, away from light, rarely; dark mist gathers only
at night and away from light, slows you and wears you down while you stand in it, and clears around
lanterns and torches; shadow creatures can be
driven off by any player; a very high fall has its cost and a normal fall does not; running out of hearts wakes
you at your bed; Peaceful turns it all off; pets are never touched; tests cover spawn rules, where the mist may gather, the
fall threshold, hearts, respawn and Peaceful.

## Open questions
- **What does a high fall cost?** Decided 2026-12-21: a few hearts (S4-15). Running out means a short
  daze and waking at your bed or the spawn, with nothing lost.
- **How rare is rare?** Decided 2026-12-21: a bit more often than rare. Most nights away from light
  bring one or two shadow creatures near each player, so lanterns really matter; none near spawn,
  beds or lanterns.
- **Peaceful by default?** Decided 2026-12-21: dangers on; Peaceful is chosen when making a world.
- **Which "tools"?** S4-3 adds everyday tools (pickaxe, axe, shovel). The design also plans **Earth and
  Water element tools**, like the Breeze Fan and Dawn Lens. Should one of them join this spike (a
  Water tool would suit the new rivers and lakes), or wait?
- **Breaking takes a moment (S4-3).** One-click breaking is part of how Haven feels today. Is a short
  hold all right, or should tools only add bonuses (more drops, a wider reach) and keep breaking instant?
- **How tall?** Peaks 60-100 blocks above the meadow look grand but cost loading. S4-0's numbers
  decide.
- **Swimming:** is wading and swimming enough, or should there be a boat before the jeep?
- **The jeep needs roads (S4-9) and space.** Is the old road enough, or should the Spike 5 jeep also
  drive off-road?
- **Graphics target:** is this laptop the slowest PC the family will play on?

## Deliberately not in this spike
The Coastal Reaches, Ruinwood and Lightspire biomes, the jeep and the plane (Spike 5), draining water,
buckets, boats, weather, Earth and Water tools (unless chosen above), caves, more NPCs or quests, online
play.

## Proposed for Spike 5 (not planned yet)
The Coastal Reaches (beaches, sea cliffs, tidal pools, sea caves) and Ruinwood (forests grown through
old stone cities); the **jeep**, found in a ruin and repaired with gathered parts, driving the old
roads and open ground; then the small plane as the rarest find of all.

## Later, once the big features are done (not planned yet)
Ideas to come back to after the world, vehicles and biomes are in. Some grow out of tickets above.
- **Health and fall damage, fuller.** S4-15 brings simple hearts and a cost for very high falls; later,
  falls could cost something by height, still never for good and still off in Peaceful.
- **Hunger.** Something gentle to look after (food from gardens, fishing, cooking), off in Peaceful.
- **Tools wear out.** Pickaxes, axes and shovels get a little more worn with each use, show it, and
  break in the end, so new ones are crafted or old ones mended. Gentle numbers, kept by the host with
  the inventory; perhaps off in Peaceful.
- **More creatures.** Beyond S4-15's rare shadow creatures: more kinds, by biome and time of day.
- **Finding your places.** A placeable waystone you can tie a compass to, so it points home (or to
  any spot you choose), beside the landmarks S4-14 already shows.
- **Villages.** Small settlements spread across the world from the seed, with NPCs (data/npcs),
  houses, paths between them and perhaps trades or quests (still optional).
- **Set your spawn point with a bed.** Sleeping in (or using) your bed makes it where you come back:
  when you fall out of the world, when S4-15's hearts run out, and when you join again. Saved per
  player ID on the host; if the bed is broken you return to the world spawn. Today beds only skip the
  night and every return goes to the world spawn, so S4-15 needs at least the respawn part.
- **Character design.** A few simple choices for how you look: clothes, hair, an accessory or two.
  Chosen in the menu, kept per player ID, seen by everyone.
- **Hands and tools.** Your hands show, holding the tool or block you have picked; the swing reacts
  to what it hits (wood chips from a tree, dust from dirt, sparks from stone).
- **Camera views.** First person as today, plus one or two views from behind or beside your
  character (comfort view still applies).
- **Flowing water.** Done at the end of Spike 4 (WaterFlow): water that runs and spreads when the
  world is changed; the host runs the flow and sends it as edits; terrain water stays still until
  disturbed. Still to come: draining (water never runs back out) and buckets.
