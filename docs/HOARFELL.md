# Hoarfell: the ninth land (plan)

A white mountain stands alone in the open sea, beyond Bellhaven. From the raft one can see it on a clear day. The family asked for it on
2026-12-30: a frozen land with an ascent by grappling hook, and crevasses to climb.

## What it is

- **A mountain of rock and old ice**, almost a hundred blocks high, in four steps. Between each two steps stands a cliff that nobody jumps up.
- **The glacier** on the lower steps is split by **crevasses**: deep, blue and narrow. Swing over them, or fall in: the snow at the bottom is soft, and
  every crevasse can be climbed out of.
- **Ice:** one slides on it. The hook bites into blue ice, snow and rock. It slips off **glass ice**, which is dark and shines: look for another way
  round, or for the **iron rings** that somebody hammered in long ago.
- **Four camps**, one on each step, with a fire that never goes out.
- **The top** is flat and empty, but for a great cold beacon.

## The grappling hook

- Made at a workbench. It works in the whole world, not only here.
- **Right click** throws it at what you look at. **Space** pulls you up the rope, **Shift** lets rope out, W A S D swing. **Left click** lets go, and
  whoever swings flies on. Right click again throws it anew from the rope.
- Pulled right up under an edge, you climb over it by yourself.
- Everybody sees the rope. Pets wait below, and come up when their person stands on firm ground again.

## The cold

- On the mountain one slowly gets cold. A bar of little flames shows how warm one still is. When it is empty it costs half a heart now and then, until one is
  warm again.
- **Fires** warm quickly: the camps', and every hearth that players put up themselves. A **warm coat** carried along keeps the warmth four times as long, and a
  hot meal helps too. Icy water is worst.
- Whoever runs out of hearts wakes at the last fire they warmed themselves at.
- In a Peaceful world nobody gets cold.

## The way there

Once the Salvor is beaten a wind blows from the raft over Bellhaven to the foot of the mountain, and back. A boat, a submarine or a plane gets there too, at any time.

## In four steps

| Step | What | State |
|------|------|-------|
| 1 (S25-1) | The grappling hook, the mountain, the ice, the crevasses, the cold, the camps, the way there | done (2026-12-31) |
| 2 (S25-2) | What there is to do on each step, what lives in the ice and does not like visitors | idea |
| 3 (S25-3) | Who sits at the top, and why the beacon is cold. As hard and as unpredictable as the Stormwright | idea |
| 4 (S25-4) | Whom to befriend, and what comes home | idea |

## What does not change

- Nobody loses their things or their pets.
- The world is whole without ever going there.
- What somebody has already built in that part of the sea stays: then the world keeps its open sea.

## How it is built

- Terrain version 17 only changes open sea (`Hoarfell.on`). Everything about the land is worked out from the seed, as pure functions.
- The hook is the player's own business, like walking (`Grapple`): the others are only told where it holds (`PlayerController.hook`).
- The cold is counted as the breath is (`ColdWatch`): each peer for its own bar, the host for the hearts.
