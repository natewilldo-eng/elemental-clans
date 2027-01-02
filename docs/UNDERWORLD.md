# The world below: Underhaven (a working name)

The user, on 2027-01-01: "I also feel like we should think about more of an underground world as another dimension. Sort of like the caves in
Minecraft." It comes after Sandhallow, whose great hole is the first way in. All five steps are built (see the end).

## What sets it apart from the other lands

The lands so far are places: one finds them, solves them and has beaten them. This is **a second world under the whole first one**. It goes on as far as
the world above does, no two parts are alike, and there is always more to find. One goes there for an evening, comes back with what one found, and goes again.

- **No sky.** Caverns as wide as valleys, with a roof one can hardly see. What light there is comes from what grows and glows, and from the lamps one sets up.
  A lit way stays lit, and nothing dark comes near it.
- **Four kinds of country:** woods of giant glowing mushrooms; halls of crystal that ring as one walks; a still black sea with islands, to cross by boat or
  submarine; and the ember fields, warm and red, with rivers of fire to bridge.
- **Its own ores**, creatures, plants and ruins. The deeper, the better and the more dangerous.
- **Getting lost is part of it**, being lost for good is not: a thread of light always leads back to the door one came in by.

## Ways in that nobody built

The user, on 2027-01-01: "I would have natural cave entrances as well. Also, having hidden holes and crevaces can add to the interest, difficulty of the world."

- **Cave mouths:** some of the natural caves (`Caves`) go on past their great hall, down and down, until they open into the world below. Also sinkholes in
  the woods and cracks in the hills. From the seed, in every kind of country, and never where somebody has built.
- They are open from the start.
- The user, on 2027-01-01: "I probably wouldn't have grass down there." So: dark loam, bare stone and pale crust, nothing green.
- **Hidden holes:** a thin crust over a shaft, above and below ground. Never without a sign for whoever looks: cracks, a little dust that trickles, a draught that
  moves the grass, a hollow sound underfoot. Some lead to a hidden chamber with something in it: falling in can be luck.
- **Crevasses** below: to jump, to bridge, or to go down into with the hook, with the best ores in their walls. Narrow ones are hard to see in the dark without a lamp.
- **A fall is an adventure, not an end:** it costs hearts as falls do, more by difficulty (none in Peaceful), but most shafts end in water, moss or giant mushrooms.
  There is always a way out without a hook (a climb or a passage), and pets come after their person. Each of these needs a test.

## Doors

- The first is at the bottom of the great hole in Sandhallow.
- After that, players can **build a door at home**, from what is found below. It leads down to the cavern straight beneath. So everybody can have their own way in,
  and two doors far apart are joined by an underground road.

## Story

Somebody down there has been taking the light for themselves, lamp by lamp. A person, and a big fight, as hard as the Stormwright. To be worked out with the family.

## How it could be built

- **Not a second world file, but far beneath this one.** The world now ends at 64 blocks under sea level (`WorldEditLog.min_y`). That limit can go lower, with solid
  rock between. So friends can be above and below at the same time, and pets, chests, saves and the map keep working.
- It feels like another world all the same: its own light, fog, sounds and music, as Bellhaven has under the sea (`DayNight.with_deep`).
- All of it from the seed, as pure functions, like `Caves`. Nothing that anybody has built changes.
- **To try out first, before anything else:** how fast such caverns can be made and drawn on the family's laptop. Big open caves are the dearest thing there is for
  this kind of game. Also: whether anything still takes "deep down" for "fallen out of the world" (`PlayerController.void_y`), and where far hills, rain and birds
  must be left out.

## Rough steps

1. The try-out above, then one kind of country with its light, the door, and the first natural ways in.
2. The other three kinds, ores, creatures, the thread of light, hidden holes and crevasses.
3. Doors at home, ruins, things to find.
4. The story and the fight.
5. Whom to befriend, and what comes home.

## The try-out (2027-01-01): it works

Made in a copy of the game, on the family's laptop at 1280 x 720, in a copy of their world: the world goes down to y -320 instead of -64, with caverns up to 86 blocks
high, giant mushrooms, a black lake and winding tunnels. No code of it is in the game yet.

| | frames a second |
|---|---|
| Standing in the highest cavern: Low, Medium, High | 50 to 55, 49, 45 |
| Halfway up in the air: Low, High | 53, 45 |
| Going 8 blocks a second (Medium) | 43 |
| At home above, with the deeper world / as it is now | 47 to 51 / 44 to 49 (no difference) |

- **Making it is cheap:** about 18 ms for everything from -64 to -320 in a square of 16 x 16, most of it for the tunnels; the land above takes about 150 ms.
  The caverns are a floor and a roof for each column, filled in one go; tunnels come from noise read every 4 blocks. Keep it that way: no work block by block.
- **Arriving** in the cavern: all of it there after 2 s (Low), 6 s (Medium), 13 s (High); the ground underfoot much sooner.
- **Falling** 133 blocks down a shaft (51 blocks a second at the end) never outran the land.
- Building and digging at y -200 work (`building.world_edit`). No far hills were to be seen in the pictures (rain and birds: still to check); `DayNight.underground` gives the dark.
- **What is slow is not new:** near the top both worlds are loaded at once, and the land above is the dear part. In the Highlands 4400 pieces were still waiting 20 s after
  arriving there, above ground as well as at -66. So the caverns start well down (a roof at -115 or lower), where nothing above is loaded any more.
- While down there some of the world above still does its work (`PuzzleSync` up to 34 ms once, `AirfieldSync` 64 ms on arriving). To look at in step 1.
- **Not tried yet:** two players with one above and one below, pets that come along, saving and waking down there, creatures, many lamps at once.

## Step 1, as built (S28-1, 2027-01-01)

- `Underhaven`: from 64 blocks under sea level down to 320. Floor and roof of each column from the seed; mushrooms on a grid of 14 blocks, from knee-high to 30 blocks, in groves.
- `DeepWays`: one way down in most squares of 256 blocks: a round shaft with a ledge that winds down it, a crack, or a natural cave whose hall has a shaft. Each ends in a pool.
  Warm air carries up whoever holds Space in it. A way somebody has built near never opens (`closed_ways`). The fourth kind is the door in Sandhallow (`u_door`): one knocks on the stone.
- Landing on a mushroom cap is soft. The dark mist and the gloomwisps stay above. The map is of the land above; ways are on the compass once found, from either end.
- Pets wait at the edge and come once their person is down (or up) and the land there is loaded. One told to stay, stays.
- From above, the land is loaded only as far down as the caverns (`LandScout.depth`), unless one is near a way down.
- Medium graphics, family's world: about 60 frames a second standing in a wood of mushrooms, 54 walking.
- Format 67, protocol 110, terrain 19. Debug: `/under [1, 2, ...]`, `/under down`, `/under door`.

## Step 2, as built (S28-2, 2027-01-01)

- `DeepLands` (terrain 20): each square of 256 blocks is woods of mushrooms or has one other country in its middle (crystal, sea, ember; about a quarter each), which is whole up to 88 blocks from the middle
  and gone at 116, and keeps 48 to 66 blocks away from a way down. So every square still fits its neighbours, and every way down still ends in the woods.
- The family was down there already. So in worlds of version 19 a square stays as it was if anything in it below -64 had been changed, or a player or a pet was in it (`kept_woods`, told to guests).
- Crevasses get deep slowly from both ends: one always walks out. A hidden hole is a round of cracked crust that creaks and gives way after half a second; below are water to land in and a stair to the open.
- Fire burns half a heart about every second (not in Peaceful); blocks laid on it make a bridge. `DeepGround` is the host doing all that.
- Hunters (`DeepFoes`): duskhoppers everywhere, shardbacks in the crystal halls, cinderlings in the ember fields. They come as packs of CombatSync, less often than elsewhere, never within 9 blocks of a light somebody
  has put down, nor within 30 of a way up, nor in Peaceful.
- The glow thread (`WayBack`): every peer remembers its own way, with the loops left out. Who wakes down there is pointed at the nearest way up.
- Columns are worked out once for 16 chunks: 5 to 18 ms for all of them on a worker thread; veins are laid by the cube, not by the block.
- A hidden hole chooses the way its stair goes from the land round it (`DeepLands.holds`), so that it always comes out into the open.
- Format 68, protocol 111, terrain 20. Debug: `/under crystal`, `/under sea`, `/under ember`, `/under hole`, `/under crack`.

## Step 3, as built (S28-3, 2027-01-01)

- **Lampholds** (`DeepHolds`, terrain 20): in the middle of nearly every far country stands a round hall of the lampwrights, a ruin: an eight-sided wall with two gates, four pillars, a great dark lamp on a
  plinth, a chest and words cut into a stone. The ground is levelled 9 blocks out and steps back to the cavern's by 15.
- **The great hall** (`DeepHolds.great`): one in the world, under mushroom woods, as near to where everybody starts as there is room (in the family's world about 440 blocks off): 24 blocks out, with six standing stones. It is for the story.
- **Deep doors** (`DeepDoors`): laid in the ground at home, one leads to the nearest dry, level spot of the cavern within 96 blocks of straight below, where the host lays the other half. Laid below, it leads to dry land above.
  Taking up one half takes the other. Not while dazed, asleep or in a big fight. Pets come after by themselves.
- New blocks: deepstone bricks, carved deepstone, deep lamps, deep door. Saved as `deep_doors` (still format 68, which no world has yet).

## Step 4, as built: the Lampeater (S28-4)

- **Who:** Corvin Glede, once the best of the lampwrights, now a big man in a miner's coat with a furnace on his back and a long hook. He has carried off every light of Underhaven to make one false sun that is his alone. The theme (light is not made smaller by sharing it) is only ever shown, never preached.
- **The great lamps** (LampTrials, GreatLamps). One of each kind opens his hall; any more are for joy. Crystal halls: a spark jumps among six crystals, strike the one it sits in, six times (a miss loses one; three misses and it goes back to sleep). Ember fields: three wheels, each open for 15 seconds, all at once. Black sea: a flame from a bowl 30 to 75 blocks off; it burns 45 seconds, water puts it out, and any light put down renews it. Whoever stands in a hall gets the nearest dark one of each missing kind on the compass; after the third, the hall of the six stones.
- **The fight** (Lampeater), three stages, all shown before they happen:
  1. *The hook.* Six lamps burn on the six stones. He goes and drinks them, which mends him; then his back is open. He sweeps at who is near (6.6 blocks), throws the hook at who is far (a stone stops it) and pulls them in. A lamp lit within 8.5 blocks of him dazzles him.
  2. *The false sun* rolls and bounces, leaving embers. At a stone whose lamp burns it gets stuck, and the lamp is out.
  3. *The dark.* All lamps out, the sun hangs over the hall and bursts every few seconds: behind a stone one is safe. Each burst also puts out a lamp, but never the last. With 3, 4 or 5 lamps burning at once (1, 2, 3 or more people) it falls, and he lies open for 7.5 seconds.
- **After:** light shards, moonsilver, sunstone, lamps, the lampwright's cap to wear; the six lamps burn, and Wenna, the one who knocked, stands there and talks. He can be called again. In a Peaceful world he gives up when he is asked.
- **Try it:** `/under lamps`, `/under sun`, `/under glede 1` to `3`, `/under beaten`.

## Step 5, as built: who lives there, and what comes home (S28-5)

- **The lanternewt:** big, calm, with shining gills; about one to every third region of 48 blocks, among the mushrooms, from the start (so it helps with the rest). It is won with threadcaps or a light thread.
  Nothing hunts within 11 blocks of a tame one. Ridden, it climbs rock and mushrooms (not what is built of planks or glass) and swims twice as fast as the other mounts.
- Creatures of the land above are no longer made while everybody near is below, nor the other way round.
- **For home:** young mushrooms in three colours, now and then from a cap, which grow into giants of three shapes (cut through, they stay up, as in Underhaven); crystal windows (blue, rose); moonsilver lanterns; toadstool seats and a mushroom table.
- New blocks 352 to 362. Try it: `/spawnpet lanternewt`, `/give young_blue_shroom`.
