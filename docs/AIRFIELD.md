# The Letter Pilots: the second chapter (written 2026-12-28)

The family asked for a second chapter, for a plane to find and mend (it was in the first game plan: GAME_DESIGN, "Rare Interactive Objects"),
and for the two to be one: an abandoned airfield, with planes enough for every player. **This file gives away the whole story.**

## In one page

A folded paper plane comes down beside your bed. *"If anybody finds this: Larkfield is still here. Bring a hammer. H. Q."*

You follow the compass to a wide golden plain where the wind never stops. Black kites as big as houses hang over it on iron wires, and nothing
flies. In the long grass lie a landing strip, three locked hangars, a tower, and one broken plane with one stubborn old pilot beside it.

You mend the plane. You free the hangars and pull the kites out of the sky, two of you at a time. Then the man who hung them there
comes back in his airship, and this time there is somebody to meet him **in the air**.

**Length:** about 2 hours. **Players:** 1 to 6, a plane for each. **Afterwards:** the planes are yours, and there are letters to fly to every village.

## What really happened

- Every morning the pilots of **Larkfield** flew letters to every village: news, medicine, birthday wishes, a word to somebody alone.
- **Cassius Vane** learned to fly there. He is a man, and he is wicked on purpose: **he wants the sky for himself, and everybody else on the ground
  where he can look down on them.** First he wanted a coin for every letter. Then he wanted to read them. Then he wanted to choose which arrived.
- The pilots said no. So he drained their lamp oil, chained their hangars, hung his kites over the strip, and told every village that the
  pilots had stopped caring.
- **It was a lie.** The letters never stopped. A whole winter of them lies in the hold of his airship.

People believed the worst of each other because no word came. One letter puts that right. Nobody gives a speech about it.

## Who is in it

| Who | What they are like |
|-----|--------------------|
| **Hattie Quill** | The last of the letter pilots. Seventy, oil to the elbows, dry as toast. Has not left the field in case somebody came. |
| **Gideon Tolliver** | Mechanic. Gloomy about everything, and always proved wrong. Comes home when the first hangar opens. |
| **Odette Swale** | Signaller. Says in five words what others say in fifty. Comes home when the mast works. |
| **Pip Larkin** | Twelve, and has never been in a plane, and will tell you all about flying. Comes home when the kites are down. |
| **Cassius Vane, the Sky Baron** | Red coat, brass goggles, spotless white gloves. Polite and cruel. Has never once looked up. |

## Step by step

1. **The paper plane.** Comes on a morning after Orsa's doorstep lamp has been lit (so a new player has begun the first story), or after ten days.
   It waits as long as you like.
2. **The field.** Found by the compass. The grass is burnt gold, the wind roars, and the kites throw moving shadows. Hattie: *"You're late. Everyone is. Hand me
   that spanner."* The first plane stands on the strip before it. Mending it is like mending a jeep: parts from your pack, a few at a time. **It can fly at once,**
   but only low over the field, under the kites, until the wires are down.
3. **Three jobs, in any order.** Each opens a hangar with planes in it (two, two and one), brings somebody home, and turns the land green again round it.

   | Job | What two people do | Alone |
   |-----|--------------------|-------|
   | **The great door** | Two winches, one each side, turned (right click held) **at the same time**. | A winch let go creeps back slowly: run between them |
   | **The signal mast** | One climbs the tower, sees which flags fly on the far mast, and **calls them** to the one who turns the four drums in the hut. Neither can see both. | Look, remember, run |
   | **The wires** | One holds the brake while the other knocks out the pin (left click). Three anchors. At the third the kites come down. | The brake slips slowly: hold, then run |

   With more people near, things let go faster, so that a job takes about as much working together for two as for six.
4. **The Sky Baron.** With all three done the lamps along the strip burn, and that evening his airship comes.
5. **The letters.** When he is beaten his hold bursts open and a winter of letters comes down like snow. Every village has some.

## The planes

- **Six,** one for each player. Two seats each, and a pet behind. All stand at Larkfield, so nobody hunts the whole world for the sixth.
- **Forgiving, always.** W goes, A and D turn, Space climbs, Shift comes down, S slows. Let go of everything and it flies on level. It cannot stall, crash or hurt
  anybody: whatever is in its way, it lifts over. It lands on grass, road, sand, snow or water. Without a pilot it glides down by itself.
- Nobody can get out in the air. A player who leaves the game from the air is found again on the ground.
- Faster than a jeep (22 blocks a second against 14), and it needs a short run to take off and to land.
- They show on the compass and the map, as jeeps do.

## The fight

His airship, the *Black Kestrel*, circles the field at about 40 blocks up. Four engines hold it in the sky.

- **Right click fires a flare** from a plane, pilot or passenger, and from the ground too, so that somebody who will not fly has a job.
- An engine hit often enough (more often with more players) burns out. Then the others open their shutters for shorter times: aim when they glow.
- **Clockwork hawks** are let go from the ship and chase planes. A flare drops them. One that catches a plane makes it wobble and slow for two seconds.
- He swings his **searchlight**: a plane caught in it cannot fire. Fly out of it, or hide behind a cloud of his own smoke.
- All four out: the ship sinks to the grass, he runs for a one-man kite, and there is one last short chase.
- He wins only if the strip's lamps all go out: hawks that nobody drops go for them. Then he laughs and goes, and comes again another evening.
- As always: no blood, nobody dies, never the last heart, nothing that players built is touched, never in a Peaceful world (there he drops the letters
  and runs as soon as the jobs are done). Back for another try some days later (3; Gentle 4, Bold 2), without the story.
- `/vane` starts it, to try out.

**Prize:** the pilot's cap and goggles, to wear, for everybody who was there; and glass and iron from the hold, each time.

## Afterwards: the letter round

Hattie has a sack for one village each day. Fly it there, land, and hand it over: a thank-you gift, and now and then a line from somebody's letter.
Going by jeep or on foot counts too. Never a must.

## How it is built

- **Where:** open, fairly level country that nobody has built near, the nearest there is to the host's bed but at least 300 blocks from it, chosen once by the host, on a worker thread, and
  saved (`airfield`). Not terrain: everything is world edits on untouched ground, as Orsa's cottage is. Nothing anyone built is touched.
- **In pieces, each tried and saved by itself:** the field and Hattie; the planes; the three jobs; the Sky Baron; the letter round.
- The look of the land (gold, then green) is only looks, on each peer, as the silent valley's grey is.
- Every line is written by hand (data/story/airfield.json). No AI.
