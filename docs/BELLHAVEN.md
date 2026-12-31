# Bellhaven: the eighth land (plan)

Once the storm is over, seven lights shine under the sea on calm nights, and five painted stones tell what they are: a harbour city that kept
the seventh lamp of the world shut its doors of glass when the great wave came, and went down with the lamp still burning. This is that city.
The family chose it on 2026-12-30.

## What it is

- **A deep basin** in the open sea, right under the lights: the water goes down more than fifty blocks there, to gardens of coral, forests of kelp
  and what is left of the lower town.
- **Bellhaven** in the middle of it: streets, houses and a lamp tower under a great dome of glass and brass, with dry air inside. Four gates stand
  open to the sea, and the water does not come in. Seven lamps stand in a ring round it.
- **The bell raft** floats over it. Step into the diving bell and it takes you down to the square, and up again. No swimming needed: the
  youngest can come.
- **The way there:** a wind blows from the landing isle of the Storm Isles down to the raft once the storm is over, and back. Or go by boat.

## Breathing

- A breath lasts half a minute, as everywhere. **Streams of bubbles** rise from the sea bed: put your head in one and you have a full breath again.
  The chain of the bell gives air too.
- A **diving helmet** (storm glass, iron, sea glass) makes a breath last four times as long. It only has to be carried.
- Pets wait in the city while their person swims outside.

## What there will be to do (step 2)

Each of the four gates leads to a place of its own, and each place holds one of the four hammers of the city's great bell.

| Gate | Its own challenge |
|------|-------------------|
| Coral gardens | Great shells that open and shut in beats, and a tune to play on them. |
| Kelp forest | Dark, and with currents that sweep you away. Something kind lights the way, if it is followed gently. |
| The chimney | A rock where cold water sinks and beats every swimmer. Its vents blow in beats: ride their bursts from ledge to ledge. |
| The harbour | A fleet that went down with the city. What lives in it now does not like lamps. |

- **What fights here:** creatures of the deep with lights of their own, which lure and snap. Weapons of light work under water; arrows fly there too. A lureling swims at your height and snaps when its lamp turns gold; a clawback turns every blow but from behind or after a miss.
- **When all four hammers hang again:** the great bell can be rung, and somebody far out hears it.
- **To befriend (step 4):** bellfins, large and gentle, who live in the city once the Salvor is gone. Yours swims along, and pulls you when you hold its fin.

## Who is behind it (step 3)

**The Salvor**, a man of flesh and blood in a patched diving suit, takes wrecks apart for what they are worth. He has found the seventh lamp and
means to haul it up and sell the glass, and he does not care that the dome falls when it goes. His machine is an iron crab as big as a house. The fight should
be about as hard as the Stormwright, which the family called perfect, and as unpredictable: he opens a **whirlpool** that drags everybody round
and throws them out somewhere else.

How it goes: ring the great bell, then signal him with the light of the harbour (so nobody is surprised, and everybody is armed). First his ship hangs
grapnels in the glass of the dome: each glows, heaves and flings off whoever is near, and then hangs loose for a moment. When they are off he walks in, in
three stages: charges, stamps, a chain hook that reaches swimmers however high they are, powder kegs that can be knocked back at him, the whirlpool, and
a furnace that draws everybody in and can be choked. A simulated player loses about as many hearts to him as to the Stormwright (tests/test_salvor.gd).

## What does not change

- Nobody loses their things or their pets. Peaceful: no drowning and no fighting, and everything can be seen.
- The world is whole without ever going there.
- What somebody has already built in that part of the sea stays: then the world keeps its sea bed (as with the lands before).

## In four steps

| Step | What | State |
|------|------|-------|
| 1 (S24-1) | The basin, the city, the bell and the raft, bubbles and the helmet, the way there | built (2026-12-30) |
| 2 (S24-2) | The four places and their challenges, the creatures | built (2026-12-30) |
| 3 (S24-3) | The Salvor, his grapnels, his crab and the whirlpool | built (2026-12-31) |
| 4 (S24-4) | What there is to befriend; what comes home: things to build with, a small submarine | built (2026-12-31) |

After it, a **frozen land**: the family wants an ascent there with grappling hooks, and crevasses to climb through and out of (2026-12-30).

## How it is built

- Terrain version 16 only changes open sea (`Bellhaven.on`). The middle is the first place `StormMurals.maybe` names with deep, wide water all round: where the
  lights have been seen since S23-5. A world where somebody has built there stays version 15 (`Bellhaven.may_sink`).
- The water does not come in because `WaterFlow` leaves the dome alone, and the dome's own glass and brass cannot be broken.
- Kelp, fish, bubbles and the bell are only looks, made by each peer from the seed. Each peer moves its own player in the bell; the host brings the pets.
