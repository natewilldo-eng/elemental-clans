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
| 2 (S25-2) | What there is to do on each step, what lives in the ice and does not like visitors | done (2026-12-31) |
| 3 (S25-3) | Who sits at the top, and why the beacon is cold. As hard and as unpredictable as the Stormwright | idea |
| 4 (S25-4) | Whom to befriend, and what comes home | idea |

## What there is to do on the way up (S25-2)

Somebody climbed here before, and hid the three pieces of the beacon on the way. A card says what to do on each step.

- **The frozen camp (first step): the wick.** Four bundles of old climbing gear are frozen in ice round the lowest camp. Right click its fire to light a torch, carry
  it there and stand by the ice for five seconds. A torch burns for forty seconds. Running makes it burn faster, and a gust almost blows it out, unless one turns
  one's back to the wind. What has melted stays melted. One torch lights another, so friends can pass the flame on.
- **The singing crevasses (second step): the lens.** Five bells of ice hang in two crevasses, one of them high over a needle of rock. All five must ring within a
  minute and three quarters (longer in gentler worlds). The old ice there cracks under a hook after three seconds; rock and iron rings hold.
- **The storm ledge (third step): the mirror.** Three winches pull up canvas against the wind. Whoever stands at one turns it, and two are faster. Every ten seconds
  a gust sweeps the ledge, and only a boulder shelters from it. One hears it coming. In a gust the winches run back a little.
- **The beacon:** right click on the top sets the pieces in. It stays dark: that is where step 3 begins.

What lives there (none in Peaceful, and none near the camps):

- **Driftlings** look like the heaps of snow that lie about everywhere. They spring at the back of whoever has walked past. Struck first, while they lie still, they
  take two and a half times as much.
- **Shearwings** circle overhead and swoop. When somebody hangs on a rope they go for that: let go and throw anew before they are through, or have a friend shoot them.

## What does not change

- Nobody loses their things or their pets.
- The world is whole without ever going there.
- What somebody has already built in that part of the sea stays: then the world keeps its open sea.

## How it is built

- Terrain version 17 only changes open sea (`Hoarfell.on`). Everything about the land is worked out from the seed, as pure functions.
- The hook is the player's own business, like walking (`Grapple`): the others are only told where it holds (`PlayerController.hook`).
- What there is to do on the way up is no blocks but shapes (`FrostTrials` says where, `FrostView` shows them), so the terrain is still version 17. The host decides
  (`FrostSync`, saved as `frost`); gusts and cracking ice each peer works out for its own player from the clock everybody shares.
- The cold is counted as the breath is (`ColdWatch`): each peer for its own bar, the host for the hearts.
