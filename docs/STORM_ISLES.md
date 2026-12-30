# The Storm Isles: the seventh land (plan)

Whoever wakes the great spire of Lightspire sees its beam go out over the sea to a shape on the horizon. This is that shape: a ring of
isles hanging in the air round a storm that never moves. The way there is by plane (S20-4), so Larkfield, Lightspire and this land follow on
from each other. The first two steps are built.

## What it is

- **Six isles**, high over whatever lies below: a calm one with a green runway, four round it, and the **Eye** in the middle of the storm.
- **Rivers of wind** run between them. Step in with anything to glide with and they carry you across. Whoever falls is caught by the wind
  and set down on the isle they fell from: nobody is hurt by falling here, and no pet is lost.
- **Old wind towers**, one on each of the four isles, once kept the weather of all Haven gentle. They stand still.
- **The storm is somebody's work.** The **Stormwright**, a man of flesh and blood with a coat full of tools, has built an engine on the Eye that
  drinks the wind, and he means to have every light in Haven blown out. (A person, as the family asked of all villains; he loses, and he runs.)

## What there is to do

| Isle | Its own challenge |
|------|-------------------|
| Landing isle | Land, make camp, look round. Always calm. |
| The Anvil | Lightning strikes where the ground glows. Lead it into iron rods to wake the tower. |
| The Orchard | Upside-down trees and hanging roots; the tower's sails have blown away over the isle and want finding. |
| The Bellows | Gusts come in beats, like music: cross between them, from wall to wall, and turn three wheels before the first runs down. Easier for two. |
| The Wreck | A great airship broken in two, full of what the storm made. Loosening the tower's brake brings it out: the hardest fight before the end. |
| The Eye | Opens when all four towers turn. The Stormwright and his engine. |

- **What fights here:** **squalls** (small whirlwinds that pick you up and drop you), **boltlings** (they jump to whoever stands in water or
  highest up; a shield throws their spark back), and **iron kites** in the air, for whoever flies. Weapons of light work on all of them.
- **The last fight** has two halves: in the air, planes against his storm kite, and then on foot on the Eye, with the lightning. A little
  harder than the Nightglass: there, about one in three fell once, which was right.
- **To befriend:** the **nimbuck**, a small cloud-coloured ram that leaps from isle to isle. With one along you fall slowly.
- **To bring home:** a wind blade (its strong swing throws a gust), wind sails for planes and boats, wind chimes and weather vanes to build with,
  and a small wind tower that decides the weather round your home.

## What does not change

- Nobody loses their things or their pets. Peaceful: the storm sleeps, and everything can be seen and done without a fight.
- The world is whole without ever going there, and its weather elsewhere is what it was.
- Until the great spire burns the storm turns planes back, gently.

## In four steps

| Step | What | State |
|------|------|-------|
| 1 (S23-2) | The isles in the sky, the runway, the rivers of wind, being caught when you fall, the storm seen from afar | built |
| 2 (S23-3) | The four towers and their challenges, lightning, squalls and boltlings | built; the family tries it |
| 3 (S23-4) | Iron kites, the Stormwright, the nimbuck, what there is to bring home | to do |
| 4 (S23-5) | What the calm sky shows next | to do |

## How it can be built

- Terrain version 15 that only adds to 14: blocks in the open air, far above the ground (over 100 blocks above the sea; a plane reaches 160), so what
  anybody has built below stays as it is. A world where somebody has built up there keeps its sky (as `Lightspire.may_rise`).
- The middle is where `LightspireView.reach_way` points, `BEYOND` blocks out. FarLand draws the isles from afar, in place of the shape there now.
- Which towers turn is kept by the host and said in `welcome`, as `Lightspire.lit` is.
- The winds are pure functions of the seed and the shared hour. Each peer carries its own player, as an updraft does; the host catches pets.
