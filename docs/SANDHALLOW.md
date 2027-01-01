# Sandhallow: the tenth land

Beyond Hoarfell lies a land of golden dunes with a city asleep underneath. Only the tips of its towers look out. It was green once, until somebody
stopped up its spring. The user chose the desert on 2027-01-01 (docs of the lands before: LIGHTSPIRE, STORM_ISLES, BELLHAVEN, HOARFELL).
Steps 1 and 2 are built (2027-01-01); the rest is a plan, and names and numbers may change.

## What it is

- **Dunes** as high as houses, with long soft slopes to slide down and sharp crests to fly off.
- **A buried city**: roofs, arches and statues under the sand. What one uncovers is there to walk into.
- **Solid ground matters.** What lives in the sand cannot come up through stone: ruins, rocks and old paving are safe to stand on.
- **Sandstorms** cross the land every few minutes. One sees the wall coming. Behind a wall or in a ruin one is safe; in the open it pushes, and one
  sees no further than a few blocks. Each storm covers some things and lays others bare, so the land is never quite the same.
- **Day and night differ.** By day the air shimmers and shows pools that are not there. At night the old lamps under the sand glow through it, and show
  where to dig.
- No bar for thirst: the cold on Hoarfell was that idea, and hunger is there already.

## Two new things to play with

- **The wind fan**, made by hand from palm leaves. (In the game it is the **Palm Fan**: there was a Breeze Fan already.) Hold right click and it blows loose sand away, a wide patch at a time. It works on sand and fallen snow in the
  whole world. It also puffs a friend up onto a ledge. Pushing creatures back and filling a sail come with step 2.
- **The sand skiff**, a boat on runners with a sail, for two and a pet. Fast on sand, and it leaps off the crest of a dune. Found broken in step 2, and
  mended; after that one can build more.

## The way there

Once Hoarfell's beacon burns, a warm wind blows from its foot to the first dune, and back. A boat or a plane gets there too, at any time.

## In five steps

| Step | What |
|------|------|
| 1 (built) | The land: dunes, the sleeping city, storms, mirages, two camps at wells, the wind fan, the way there |
| 2 (built) | Three places to solve, the sand skiff, and what lives in the sand |
| 3 | Madam Gilt and her digging machine |
| 4 | The spring runs again, the land turns green, and whom to befriend: the strider |
| 5 | What comes home |

Each can be played when it is done, as with Hoarfell.

## How step 1 came out

- There is room in every world tried; in the family's it lies 290 blocks from Hoarfell, and nobody had built there.
- Houses are joined by doors and passages, so the whole city can be walked without digging; digging down from a glow is the short way in. Ten of them at
  most have a chest.
- A storm comes every five and a half minutes and takes about half a minute to pass. Its clock is the host's own, not the hour of the day, so sleeping does
  not skip one. It covers what was dug into the sand, but nothing within a few blocks of anything built, and nothing near a player.
- No rain and no snow fall there. Whoever faints wakes by the nearer well.
- Nothing new is saved: format 63 stays. Terrain 18, protocol 105. Debug: `/sand [1|2]`, `/sand storm`.

## How step 2 came out

- **The watchers** turn by an eighth at a right click, and each pair has a sign: sun, moon, star. Light comes from their eyes; a pair that sees each other is
  joined by it, and no storm covers it again.
- **The hall** is one high room of the city with a dial on its floor. Two spouts go round it. Three alcoves, each higher; the bar in each can be pulled
  only while the sand is about level with it. All three, and it carries one right up under the roof.
- **The run** is 180 blocks with five gates after the start, and three canyons with ramps. Sailing through the first gate starts the storm. Somebody who
  sails well needs about 15 seconds. Caught or fallen in: back at the start, with the skiff, and nothing lost.
- **The lid** takes the three keys. Something grinds below: that is Madam Gilt.
- Format 64 (`sand`, `skiffs`), protocol 106. Debug: `/sand win` (the place one is at), `/sand keys`.

## How step 3 came out

- **The Sink** is a great bowl of nothing but sand beside the city. Her camp stands on its rim, with a tent, her loot and a gong. Once the lid has its
  keys, a right click on the gong calls her.
- **The chase.** The Borer races round the rim and drops powder kegs. Only its three lamps can be broken, by arrows (also from a sand skiff, where one
  can shoot while another steers) or by blade. Now and then it turns on somebody and charges straight through the bowl; a red band shows where.
- **From below.** It hears how fast each player moves. Seven old columns rise out of the sand. Where it bursts up it throws whoever stands there nearly twenty
  blocks a second upwards; if a column stands within reach, that falls on it, and it lies open. When nobody makes a sound it shakes stones down.
- **The great hole.** It stands on its tail in the middle with open jaws, and the sand slides in. A keg struck into the jaws chokes it, and so do nine puffs of a
  palm fan on its gears. Now and then it draws in so hard that only running or a hook in a column helps.
- The prize: light, skystone, iron, sun lamps, and her goggles to wear. Everybody lands softly.
- Format 65 (`gilt`), protocol 107. Debug: `/sand gilt [1 to 3]`, `/sand beaten`.

## How step 4 came out

- **The lid.** Once her machine is scrap, a right click on the stone lid in the middle of the city opens the spring. The ground shakes for six seconds, then the
  water shoots up, and the green goes over the land from the fountain outwards. It is the seed's own land, as with the spires of Lightspire, so nothing anybody
  built is touched and nothing is stored but "it runs".
- **What is green:** the hollow round the fountain, the camps, seven oases where the false pools were (with water, reeds and palms), and wandering patches
  over the dunes. The Sink, her camp and the skiff run stay sand.
- **People:** the keeper of the spring and a painter of tiles come home one of the next mornings (`Homecoming.more`).
- **Dunestilts** (so called because "strider" is taken elsewhere). One lives at each of the first five oases. A bucket of water wins one over, and the bucket
  stays. Two can ride: the friend presses E on it while somebody rides. Fastest of all on sand, and a leap of ten blocks.
- **The way down** is a round stone in the middle of the Sink with a light in its seam. Three knocks come from below, and an answer to whoever knocks.
- Format 66 (`spring`), protocol 108. Debug: `/sand spring`.

## Three places (step 2)

Each gives one of the three keys to the spring. Alone each can be done; together it is quicker.

- **The avenue of watchers: blow and turn.** Six stone statues lie under the sand. Find them by their glow at night or by the tips of their crowns, blow
  them free, and turn each to face the one that looks at it. A storm buries again what has not been turned yet.
- **The filling halls: a race upwards.** Inside a tower sand pours in from above. It is the danger, and the stairs too: one rises with it. Stop a stream at
  the right moment and a door can be reached; too late and it is buried, and one is washed out at the bottom to try again.
- **The skiff run: a race against the storm.** Mend the skiff with three parts from the ruins near it, then cross the great dunes before the wall of sand,
  over gaps that only a good leap clears.

## What lives there (none in Peaceful, none near the camps)

- **Delvers** swim under the sand. One sees a ridge that comes nearer. Then it bursts out beneath one's feet and **throws one into the air**. Get onto
  stone, or blow the sand off it with the fan: it lies there helpless.
- **Shimmerhounds** hunt as five, but four are only hot air. The real one is the one that **has a shadow**. At night, look for the one that leaves tracks.

## Madam Gilt (step 3)

A treasure hunter, a person and no ghost. She found the city first. She stopped up its spring so that everybody would leave, and now digs out its gold
with nobody to say no. The land is dying of it, and she does not care. Fitting the three keys calls her. As hard as the Stormwright, and as unforeseeable;
whoever is thrown lands softly, and what hurts is what she does.

1. **The chase.** She flees over the dunes on her machine, the **Borer**, and drops powder kegs behind her. Chase her in skiffs or on foot from ruin to
   ruin, and shoot off its three lamps. The one who steers and the one who shoots both have their hands full.
2. **From below.** The blind Borer hunts by footsteps. Stand still and it loses you; run and it comes. It bursts up, hurls everybody and everything about, and
   breaks the stone one stood on, so safe places grow few. Lure it under a tower and the tower falls on it.
3. **The great hole.** The ground gives way to a funnel of sliding sand with the Borer's jaws at the bottom. Run uphill, blow the sand from its gears with the
   fan, hold on with the hook, and throw her own kegs into its mouth.

The machine breaks, and she runs with one candlestick under her arm. She can be called again. In a Peaceful world she is talked round.

## The spring and the striders (step 4)

- **Water comes back.** It runs down the old channels before everybody's eyes, palms and flowers come up along it, the storms stop, and the real pools are
  where the false ones were. People come back to the city.
- **Striders**: tall, long-legged and calm, with a tuft on the head. The first animal that **carries two**, so that a small player can ride behind a big one.
  Fast on sand, with a long stride over gaps. They trust whoever brings them water in a bucket.

## The way down (the end of step 4)

The great hole that the Borer tore open does not end in sand. Once the water has run clear one sees that it goes on, far down, with a light at the
bottom that is not the sun. That is the door to the next land: docs/UNDERWORLD.md. Until that is built a stone lid lies on it, with writing that says
somebody is knocking from below.

## What comes home (step 5)

- The **wind fan** and the **sand skiff** (it also runs on beaches and on snow).
- **Sandstone**, in bricks, stairs, slabs and columns, and **painted tiles** in six colours.
- **Palms and cactus** to plant; the cactus gives a sweet fruit to cook with.
- **A fountain** that runs for ever, from the spring.
- A prize to wear from Madam Gilt: her digger's goggles.

### How step 5 came out

- **Painted tiles** in red, gold, green, blue, violet and white: sandstone bricks with berries, wheat, a fern, sea glass, a wildflower or snow. Sandstone itself can be
  made from sand, so nobody has to carry the city away.
- **Sandstone** slabs, stairs and columns; **sun lamps** can be made too.
- **Cactus** on sand grows three blocks high and then bears two fruits, again and again; half of those in the desert have fruit from the start. The fruit is eaten as it
  is, made into a cactus cooler or a desert tart, or given to a dunestilt.
- **Young palms** come from palm leaves and grow on sand or grass. A palm that is cut tips over like other trees, and its logs lie there to be picked up.
- **The fountain** needs two sun tiles, which only Sandhallow has. Buckets are filled at it, and it keeps fields wet.
- Protocol 109 (blocks 311 to 328).

## What does not change

- Nobody loses their things or their pets. Pets wait during the fight, and a storm never harms them.
- The world is whole without ever going there.
- What somebody has already built in that part of the sea stays: then the world keeps its open sea.

## How it will be built

- Terrain version 18, only in open sea, from the seed, as pure functions, as Hoarfell was (`Hoarfell.on`). **To find out first:** whether there is room for it
  in the family's world within a fair distance of Hoarfell, and nothing built there.
- The fan takes sand away as world edits, a few a step, by the host (as `EarthWork`). Storms put sand back only on places the land's own rules name, never on
  what a player built or dug at home, and not while somebody stands there. This is the part to try out early: many edits at once cost speed.
- The skiff is built on sleds and rowboats (`SledSync`, `BoatSync`), the sliding on `SledMotion`.
- Sand in the filling halls, the funnel and the running water are shapes, not blocks, for the same reason.
- The fight: pure rules, foes of `CrystalFight`, waves of `CombatSync`, as the Rimewarden's.
- Riding for two extends `RideSync`, which so far keeps one rider to a beast.
- Each step: tests, a debug command (`/sand`), save and protocol versions raised where needed, and frame times in the family's world.
