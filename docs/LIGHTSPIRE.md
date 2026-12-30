# Lightspire: the sixth land

The first game plan (GAME_DESIGN, "Biomes") kept one land for later: places with a stronger light and crystals. The family chose to
build it (2026-12-29), and asked for it to be harder than the rest: creatures to fight off, real battles, weapons of light, and bows.

## What it is

An island in the middle of the first sea, which every world has and where nobody builds. Six spires of crystal stand on it: five round
the rim and the great one in the middle. Something in the great spire drinks their light. The spire where you land still shines; round
the other four, and in the middle, it is dark.

- **The bright parts are safe.** Light shards grow there: they are what everything else is made from.
- **The dark parts are where the fights are.** Relighting a spire (light shards laid in the heartstone at its foot, and holding out
  while it wakes) brings its whole district back for good, and a camp with beds, a hearth and a chest. Whoever runs out of hearts on
  the island wakes at the nearest camp.
- **The rest of Haven stays as gentle as it was.** The sea lies between.

## What does not change

- Nobody loses their things or their pets. Pets stay out of the fights: they cannot be hurt.
- The enemies are crystal and shadow, never animals or people. They shatter; nothing bleeds.
- Difficulty decides how tough they are. In Peaceful they sleep: the land can be walked and all of it relit without a fight.
- The world is whole without ever going there.

## In four steps

| Step | What | State |
|------|------|-------|
| 1 (S22-1) | The land (terrain version 14), its crystals and blocks, the heartstones, relighting, the camps | built |
| 2 (S22-2) | Weapons of light: blade, shield, **a bow with arrows of light**; armour; shardlings and lancers, which come while a spire wakes | built; the family tries it before anything else is built |
| 3 (S22-5) | Wardens, the thing in the great spire (a long fight, harder with more players), a creature to befriend | built; the family tries it |
| 4 (S22-6) | The earth staff, doors and lifts that light moves, and murals (they stand on the Storm Isles: StormMurals) | built |

### Weapons (step 2)

Everybody can carry all of them, but two hands are two hands: that is how players come to take different parts.

- **Light blade:** quick swings; held, a strong one. **Shield:** held up with a right click; put up just as a blow lands it throws it back.
- **Bow of light:** hold the right button to draw, let go to loose. The longer it is drawn the farther and harder the arrow goes. Arrows are
  made of light shards, a handful from one, and light up where they land for a while: a way to see in the dark, and to strike a lancer's back.
- **A quick step aside** (Q). Every enemy shows what it is about to do: its eye turns from violet to gold.
- **Crystal armour** keeps half of every blow back. Whoever carries it wears it.

What they do and all their numbers: `CrystalFight`, `LightWeapons`, `data/combat.json`; by difficulty: `crystal` in `data/difficulty.json`.

- **Shardlings** come in packs, circle, draw themselves together and leap. No more than two go for one player at a time.
- **Lancers** are armoured in front, lower their lance and charge along the line drawn on the ground. One that misses reels, open to any blow.
- **Packs** come up near whoever walks where it is dark. **Waves** (two to four, by difficulty) come while a spire wakes: it burns once they are
  beaten. If nobody is left standing near, it falls asleep, the shards come back, and the next try goes on with the wave that was reached.
- What shatters leaves light shards for everybody who was there. When a spire burns, whatever stands in its light bursts.

### The great spire (step 3)

It wants its shards once the five round it burn. Then it is fought for in four waves, and a party that has to leave goes on with the wave it
had reached (`GIVEN_UP_GREAT` leaves time to run back from a camp). Numbers from practice players (Normal, armour, 2 to 4 of them): four to
five minutes, an average one out of hearts once or twice.

1. **Wardens:** a wall of crystal stops everything from in front. It is open from behind (a friend's part), just after it has struck, and when a
   shield put up in time throws it back.
2. to 4. **The Nightglass**, in three stages, stronger for more players: it charges (a line), leaps (a ring), lets glass rain (small rings, from its second
   stage) and drinks light (in its last: hurt it enough and it chokes). Its shell is open only after a leap, after a charge that missed, after the rain, and while it
   drinks. `NightGlass` has the rules.

Then the whole middle lies in the light, everybody there is given shards, skystone and a circlet, glintfawns come to live on the island, and the beam
goes out over the sea to a shape on the horizon: the next land, which is not chosen yet.

## How the land is made

`Lightspire` (pure functions of the seed), terrain version 14, which only adds to version 13: nothing but open sea is changed. An older
world is given it when it is opened, unless somebody has changed something where the island comes up. Such a world stays version 13.

**Relit districts are not world edits** (they would be tens of thousands). `Lightspire.lit` says which spires burn, and the land is worked
out from the seed and that. The host keeps it (`lightspire` in the save), a guest is told in `welcome`, before any land is made, and when
a spire wakes every peer repaints what it has loaded. What players built or dug there is an edit as anywhere, and wins.
