# Performance

How fast Haven runs, so Spike 4's mountains, lights and graphics pass (S4-7, S4-12, S4-13) know what
they can afford. Measure with the frame counter (S4-0).

## How to measure
- **F3** shows the counter in the top right: where you are (block coordinates, facing, biome), fps now, the average and the slowest frame over the
  last 5 seconds, draw calls, objects drawn (mostly terrain chunks) and terrain still being built.
- **/fps** prints the same numbers as one line (and to the log).
- Wait until "0 still building" before reading the numbers: while terrain loads, frames are slower.
- The game is normally capped at the screen's refresh rate (60 on the target laptop). To see the
  headroom above the cap, measure with vsync off (`DisplayServer.window_set_vsync_mode(VSYNC_DISABLED)`
  and `Engine.max_fps = 0`, from a scratch script; there is no in-game switch).
- Same spots each time, world seed 12345, noon (`/time 12`): the spawn meadow, the Ancient Grove
  (`/grove go`) and the top of the watchtower (`/tower go`), looking the default way.

## Baseline (S4-0, 2026-12-20)
Target PC: the family laptop, Qualcomm Adreno X1-85 GPU (Vulkan 1.3), Godot 4.4.1, a 1152x648
window, default settings (view distance 96, comfort view off). The Godot editor and another copy of
the game were open at the same time, so these numbers are a little pessimistic.

| Spot | Capped (vsync on) | Uncapped average | Slowest frame in 5 s | Draw calls | Objects | Settle time |
|------|-------------------|------------------|----------------------|------------|---------|-------------|
| Spawn meadow | 60 | 166 fps | 24 ms | 1054 | 1256 | 8 s |
| Ancient Grove | 60 | 156 fps | 39 ms | 1161 | 1363 | 14 s |
| Watchtower top | 60 | 157 fps | 41 ms | 1125 | 1327 | 8 s |

Video memory in use: about 130 MB. Triangles per frame: 220,000-275,000.

**What it says:**
- The game holds a steady 60 fps everywhere today, with about 2.5x headroom (about 6 ms of a 16.7 ms
  frame).
- There is an occasional single slow frame (25-40 ms, once in 5 s). Worth watching: it is a
  visible hitch if it grows.
- Draw calls (about 1,100) are the number most likely to grow with more trees, lights and
  landmarks. Each terrain chunk and each tree material is a draw.
- Fullscreen on the laptop's own screen was not measured yet; more pixels lowers the uncapped
  number. Do that before S4-13.

## Budget for Spike 4
- At every baseline spot, with vsync on: a steady 60 fps on the target laptop at the default
  settings (from S4-13: at "Low").
- Uncapped average at least **100 fps** in this window size at every spot, so there is room for a
  bigger window and for busy moments (several players, many pets).
- The slowest frame stays under **50 ms**.
- Measure again after each of S4-7 (Highlands and the taller view), S4-12 (lights) and S4-13
  (graphics), and add a row here.

## After S4-7, the Highlands (2026-12-20)
Same laptop and window; the Godot editor and another copy of the game were open again. The view now
reaches 77 blocks up and down (it was 48), so peaks stand whole from the meadow. Three changes paid
for it:
- **Bigger terrain chunks to draw** (32 blocks, was 16): about half the terrain draw calls.
- **Each column worked out once per chunk stack** (SeedVoxelGenerator caches columns): terrain
  settles as fast as before (it took 44 s at spawn without this).
- **Creatures**: their boxes are not drawn beyond 56 blocks, and only the body casts a shadow. A few
  dozen wild creatures made of small boxes were most of what the game drew.

| Spot | Uncapped average | Slowest frame in 5 s | Draw calls | Settle time |
|------|------------------|----------------------|------------|-------------|
| Spawn meadow | 171-201 fps | 31-66 ms | 475-564 | 8-10 s |
| Highlands, 110 blocks from the peak | 93-123 fps | 15-87 ms | 423-632 | 14-17 s |
| First peak (y 100) | 83-98 fps | 105-112 ms | 420 | 8 s |

On the peak the average is just under the 100 fps budget and single slow frames (about 0.1 s) show
up while creatures stream in. Look at both in S4-13 (graphics settings, "Low").

## After S4-12, lights (2026-12-21)
Same laptop and window, vsync off, seed 12345, at night (`/time 22`). Only a pool of 12 real lights
(data/lights.json `pool`) is ever used, given to the light blocks nearest the camera a few times a
second; the others glow by their texture. The lights cast no shadows.

| Spot | Lights off | Lights on | Draw calls |
|------|------------|-----------|------------|
| Spawn, 4 lanterns and torches | 150-180 fps | 148-180 fps | about 150 |
| Spawn, 44 lanterns and torches (12 lit) | | 152-173 fps | 155 |
| Ancient Grove, hundreds of glowcaps (12 lit) | | 130-148 fps | |
| Overlook shrine (its lantern lit) | 91 fps | 80-86 fps | 285 |

The first frames after a long jump (a `/landmarks go`) are slow (30-40 fps) while terrain loads;
measure once "0 still building" shows.

## After S4-13, the graphics pass (2026-12-21)
Same laptop and window, vsync off, seed 12345. The new sky (clouds, the sun's glow) is redrawn a
little each frame (Sky.PROCESS_MODE_INCREMENTAL) and its reflection map is small, so it costs less
than the old sky did. Graphics quality is now a menu setting (`/graphics low|medium|high` in game).

| Spot | Before (S4-12) | Low | Medium (default) | High |
|------|----------------|-----|------------------|------|
| Spawn meadow, noon | 145 fps | 177 fps | 179 fps | 122-160 fps |
| Lake | 166 fps | 166 fps | 171 fps | 117 fps |
| Ancient Grove | 192 fps | 175 fps | 173 fps | 126 fps |
| Watchtower top | 197 fps | 148 fps | 162 fps | 110 fps |
| Highlands | 95 fps | 115 fps (settled) | 119 fps | 83 fps |
| Draw calls (meadow, morning) | 543 | 188 | 380 | 729 |

Low turns off shadows, clouds and water waves, shortens the view to 64 blocks and uses 6 lantern
lights; it more than halves the draw calls. On this laptop the window is small enough that Medium is
as fast as Low; Low is for slower PCs and bigger screens. High (SSAO, longer shadows, a 128-block
view) stays above 80 fps here but is not the default.

## After S5-1, clean textures and biome colours (2026-12-21)
Same laptop and window, uncapped, noon, world 12345, measured over 2 seconds once nothing was still
building; the Godot editor and another copy of the game were open. The block shader reads two more
textures (the tint mask and the biome map).

| Spot | Uncapped average |
|------|------------------|
| Spawn meadow | 169 fps (171-178 with the biome map switched off) |
| Ancient Grove | 141 fps (132-139 with it off, some of those still loading) |

## After S5-9, wildlife (2026-12-22)
Same laptop and window, uncapped, 11:00, world 12345, 300 frames each, switched off and on in turn.

| Spot | Wildlife off | Wildlife on | Slowest frame (on) | In view |
|------|--------------|-------------|--------------------|---------|
| Meadow by the watchtower | 145-147 fps | 131-133 fps | 26 ms | 12 butterflies, 14 birds |
| Beach | 160-161 fps | 134-136 fps | 28 ms | 23 crabs, 22 fish, 2 butterflies |

## After S5-10, weather (2026-12-22)
Same laptop and window, uncapped, meadow, 13:00. The laptop itself swung between 104 and 141 fps in clear weather, so the parts
were switched off in turn: drawing the drops makes no measurable difference, the script takes about 0.5 ms a frame while it rains.
Rain gave 95-177 fps over the runs against 104-141 clear; the slowest frame stayed under 33 ms (fog: 32 ms).

Light shafts (Medium, 17:00, switched off and on in turn): grove 108-126 fps with, 113-126 without; Ruinwood 107-125 with,
118-123 without. No difference beyond the noise.

## S6-7, the second review (2026-12-23)
The family laptop with nothing else running, 1280x720, Low, vsync off, as host, in a copy of the family's world (10 pets, about 4,400
edits, in the Christmas season). Every script's `_process` and `_physics_process` was timed. One run each, in this order; runs differ, most
of all in the single worst frame (driving gave 39-91 ms with two land threads).

| Scene | Before: average, 99th percentile, worst | After | Frames over 50 ms |
|-------|------------------|-------|-------------------|
| First 12 s in the world | 69 fps, 64 ms, 316 ms | 76 fps, 34 ms, 89 ms | 21 -> 2 |
| Standing at home | 144 fps, 25 ms, 35 ms | 151 fps, 18 ms, 27 ms | 0 -> 0 |
| Walking into new land | 97 fps, 39 ms, 97 ms | 104 fps, 25 ms, 31 ms | 10 -> 0 |
| Driving into new land (12 blocks/s) | 34 fps, 164 ms, 832 ms | 90 fps, 32 ms, 61 ms | 88 -> 1 |
| Night, where the drive ended | 68 fps, 55 ms, 94 ms | 90 fps, 30 ms, 34 ms | some -> 0 |

What was slow, and what was done:
- **Asking the seed on the main thread.** `BuildingController.block_at` worked out a whole column each time and waited for the threads that
  make land. It now reads loaded land from the terrain, and remembers columns for the rest (30,000 cells compared: all the same).
- **Too many threads making land.** Six of them slowed every script down (even trivial ones took 40 ms now and then). Two
  (`[voxel]` in project.godot) make the land about as fast (9-10.5 s against 10 s on opening a world).
- **Trees being cleared far away** (S6-15; the 832 ms freeze): they wait until a player is within 48 blocks.
- **Wild creatures and far places:** worked out ahead on a worker thread, and made one a frame. Each creature's meshes are made once, while
  the world opens. The mist remembers its ground.
- Guests still loading no longer lack the node that gloomwisp messages go to while the world is being set up.

Left: 20-36 ms when a village or ruin is made, about 70 ms once when a world opens (the jeeps' first footing).

## S6-25, what the second review had not measured (2026-12-23)
Same laptop, window and copy of the family's world, vsync off, Low unless it says otherwise. One run each.

| Scene | Average | 99th percentile | Worst | Frames over 50 ms |
|-------|---------|-----------------|-------|-------------------|
| Medium, standing while the land loads | 95 fps | 29 ms | 34 ms | 0 |
| Medium, walking | 107 fps | 30 ms | 38 ms | 0 |
| A storm, standing / walking | 166 / 134 fps | 18 / 20 ms | 33 ms | 0 |
| Catacombs, once there (before -> after) | 120 -> 125 fps | 26 -> 23 ms | 50 -> 40 ms | 0 |
| A village, arriving / there | 84 / 128 fps | 35 / 23 ms | 48 / 42 ms | 0 |
| Ruinwood, walking | 95 fps | 30 ms | 40 ms | 0 |
| A guest joining (on the same laptop) | 81 fps | 32 ms | 40 ms | 0 |
| A guest walking off into new land | 110 fps | 25 ms | 37 ms | 0 |

Found and mended:
- **A swimming pet** looked for the shore block by block, about 15-20 ms each second for every pet in water. It copies that piece of land
  once now: 1 ms (60 places compared: the same answers).
- **The autosave** held the game up for 45-60 ms (112-148 ms was seen with the window open) every two minutes. It copies what there is and
  writes and checks it on a worker thread: about 12 ms. Leaving and the Save button still save at once, after waiting for it.
- **Making a wild creature** went through every block ever placed to find the pets' bed, so it grew with the world. The beds are known already.
- **Wild creatures that had faded out** were never freed (they and their signals held on to each other).

Four minutes of driving round and round: memory went up and down between 270 and 340 MB and did not grow; nor did the nodes.
Left: 10-20 ms once each when a village is made and dressed for Christmas. Two or more PCs on a real network were not measured.

## S7-7, arriving at a village (2026-12-23)
Headless, a new world in the Christmas season, on the family laptop while the game was being played on it. A player was put 230 blocks
from a village, walked to 110 blocks from it, then into its square. The `_process` of seven nodes (Christmas, snow, far places, weather,
people, villages, structures) was timed; drawing was not. One run before and one after. Milliseconds; "all" is the worst single frame.

| Part of the way | All: before -> after | Christmas | Snow | Far places | Weather |
|-------|---------|-----------|------|------------|---------|
| Put down far from home | 33.6 -> 9.7 | - | 20.1 -> 2.2 | 17.4 -> 6.5 | 23.7 -> 6.1 |
| Walking up to the village | 38.7 -> 6.8 | 22.4 -> 2.4 | 2.1 -> 2.0 | 37.2 -> 5.5 | 5.3 -> 2.6 |
| Into the square | 5.5 -> 3.4 | 0.1 -> 0.2 | 2.3 -> 1.7 | 0.5 -> 0.6 | 4.4 -> 2.2 |

- **Far places** are brought to life in steps (one person, chest, lamp or puzzle at a time), about 2 ms of them a frame. The land round
  the catacombs' lamps is asked for ahead on the worker thread.
- **Christmas dressing** goes up a little each frame. A save finishes it first; what somebody builds there meanwhile is left alone.
- **Snow** no longer sorts its 4,096 columns when the camera jumps: the order is worked out once.
- **Weather** asks the seed for the ground only where no land is loaded, and stops for the frame after about 1.5 ms of new columns.

Left: one person takes 4-5 ms to make. 
In a window afterwards (Low, vsync off, one run each, 170 blocks in 22 s up to the village, then into its square):

| Part of the way | Average, before -> after | 99th percentile | Worst | Frames over 50 ms |
|-------|---------|-----------|------|------------|
| Walking up to the village | 96 -> 103 fps | 27 -> 27 ms | 73 -> 80 ms | 6 -> 5 |
| Into the square | 109 -> 114 fps | 28 -> 25 ms | 64 -> 76 ms | 2 -> 1 |
| Standing there | 143 -> 118 fps | 23 -> 24 ms | 76 -> 60 ms | 2 -> 1 |

So the scripts' share of arriving is gone, but the few longest frames are as they were: they are not made by it. The one caught while
standing in the village (87 ms in 20 s) had 3 ms of scripts and 78 ms inside Godot's drawing. 
**The 30-80 ms stall every 1.5 seconds is not Haven's.** On this laptop (Adreno X1-85, D3D12) it comes on a steady beat of about 1.5 s, mostly
inside the drawing, and stayed with the crash watcher off, all of the world's scripts frozen, the land hidden, everything but the land
hidden, and no sky (12-14 s each). A plain Godot project with 2,500 spheres and nothing of ours has it on the same beat (11 in 18 s); an
empty scene does not. So it is the driver, or something else on the PC, once the graphics chip has work. Other PCs were not tried.

## S8-4, distant hills (2026-12-24)
Same laptop, 1280x720, vsync off, a new world, standing. Off, on, off and on again, 2-3 s each; the same scene swings by 20-40 fps between
runs, so a cost smaller than that cannot be seen this way.

| Scene | Off | On |
|-------|-----|----|
| Low, meadow | 108, 149 fps | 152, 124 fps |
| Low, Highlands | 128, 158 fps | 161, 148 fps |
| Medium, meadow at sunset | 95, 126 fps | 82, 144 fps |
| Medium, by a lake at sunset | 91, 94 fps | 85, 93 fps |

No difference beyond the noise. 66-83 tiles are made on a worker thread in 1.5-3 s, 6 s after a world opens, at 82-136 fps meanwhile with no
frame over 33 ms. The first tile froze the picture for about 240 ms while the driver readied its shader; that now happens as the world opens.

## S18-1, the third review: a world that has been played for long (2026-12-27)
The family laptop, 1280x720, Low, vsync off, a copy of the family's world (13 pets, about 36,000 edits, a restored town, the Lantern Walk done),
in the Christmas season. In a new world today's build was nearly as fast as build 157 (134 and 147 fps standing); in this one it was not. The laptop
itself swings a good deal from run to run, so before and after were run in turn, twice each (5 s at home, 8 s in the town).

| Scene | Before | After | 99th percentile | Worst |
|-------|--------|-------|-----------------|-------|
| Standing at home | 31, 23 fps | 44, 49 fps | 83, 90 -> 64, 48 ms | 86, 95 -> 65, 61 ms |
| Arriving in the restored town | 19, 21 fps | 40, 33 fps | 254, 212 -> 61, 83 ms | 268, 214 -> 87, 93 ms |

What grew with the world, and what was done:
- **The Lantern Walk's star** could not be turned towards a player who stood nearly under it, and wrote an error to the log every frame: 10 ms.
- **Pets:** looking for a shore over land that is not loaded had that land made on the spot (up to 180 ms). Each pet looked for all the others sixty times a
  second (five times now); pets at rest think 16 times a second, those far from everybody 5 times.
- **Cut trees and places dug up long ago** (25,000 of them) were all looked at after opening a world. They wait until somebody is near, and the seed is asked
  on a worker thread. Which grown tree a log was part of is asked of its trunk first (2 s in all -> 0.35 s).
- **Jeeps and boats** nobody is near stand still without asking the seed what is under them (once 550 ms while a world opened).
- **People of a town** and of mended places are made one a frame; the chime of the first big card is made ahead (100 ms).
- What lies in front of the player is looked at 22 times a second, not every frame.

Left: about 0.3 s once in each world when the Snuffer's door is put in; 60-90 ms when the silent valley is put up as a world opens; 20-60 ms once each when
some far places come to life. Not measured: guests on other PCs, and the villains' fights.

## S22-3: flying into new land

14 s at 22 blocks a second high over new land, then 9 s down to it (1280 x 720, Low): the land within 32 blocks was all there
6.2 s after coming down, now 0 to 0.4 s (Medium 0.7 s). The slowest hundredth of frames: 31 ms before, 42-47 ms now, since land is
really being drawn on the way.

- The viewer stayed with the plane: from 50 blocks up it loaded sky, and it always came too late for where the plane was going.
- Threads hardly help: 1 thread makes 17 squares (16 x 16 columns) a second, 2 make 16, 4 make 21, 6 make 25. GDScript calls cost more
  the more threads make them. So: fewer calls a column.

## S22-4: the family's world again, a first look (2026-12-29)

The family laptop, 1280 x 720, Low, vsync off, a copy of the family's world (about 48,000 edits, 14 pets, 6 planes, 4 jeeps). Before the changes
below; one run each, and the same scene swings between 38 and 60 fps from run to run.

| Scene | Average | 99th percentile | Worst |
|-------|---------|-----------------|-------|
| Home | 38, 48 fps | 57, 51 ms | 58, 100 ms |
| The town, put down there / there | 34 / 41 fps | 73 / 44 ms | 209 / 57 ms |
| Lightspire, put down there (no fight) | 42 fps | 79 ms | 138 ms |
| The fight with the Snuffer (/heart) | 41 fps | 78 ms | 136 ms |

At home, of 16.4 ms a frame: 12 go when nothing in the world runs its scripts, about 3 when all bars and windows are hidden, 5 without 3D drawing (they
overlap). It is the same wherever the player is.

Changed:
- **Far places** near somebody put down in a new spot are asked of the seed on the worker thread first (the 209 ms and 157 ms frames).
- **Creatures** on land that is not loaded think 16 times a second, not 60; who rides where is asked only of a pet that is about to think.
- **Jeeps and planes** that are empty and over 100 blocks away are seen to twice a second.

Measured afterwards (with S22-5; other programs were running, so take the averages as rough):

| Scene | Average | 99th percentile | Worst |
|-------|---------|-----------------|-------|
| Home | 44 fps | 53 ms | 56 ms |
| The town, put down there | 28 fps | 92 ms | 109 ms |
| Lightspire, put down there | 45, 46, 45 fps | 82, 64, 56 ms | 144, 132, 136 ms |
| Waves at a spire | 46 fps | 55 ms | 90 ms |
| The Nightglass, its second stage | 54 fps | 44 ms | 60 ms |
| The fight with the Snuffer (/heart) | 64 fps | 38 ms | 53 ms |

The one long frame when put down in the town is half what it was; the averages are the same within what one run differs from the next.
Looked at and left alone: 38 of the 46 canvas layers of bars and windows are empty, but hiding them saves 0.1 ms. The pets' 1 to 2 ms a frame are
some 28 creatures at 0.05 to 0.1 ms for each that is awake.

Left: 80 ms and 50 ms once when the silent valley and the airfield are looked up after a world opens.

## 2026-12-29: before build 253 (S23-5)

Measured in the family's world, on the same laptop:

| Scene | Before | After |
|-------|--------|-------|
| Home | 41 fps, 99th percentile 52 ms, worst 59 ms | 52 fps, 49 ms, 49 ms |
| The town, put down there | 29 fps, 103 ms, 121 ms | 32 fps, 83 ms, 109 ms |
| The Storm Isles, put down there / there | 50 / 54 fps, 73 / 58 ms | not measured again |
| The fight on the Eye | 35 fps, 79 ms, 126 ms | 46 fps, 72 ms, 102 ms |

- **A pet squeezed between two blocks** never stood and never fell: its speed downwards grew without end (132 blocks a second), and with it what
  each step cost (2.4 ms for one pet, sixty times a second). It hops now, and nothing falls faster than 45. Not in every run: only when it happened.
- **Creatures on land that has no ground to stand on yet** were lifted and fell again sixty times a second. They wait.
- **The light puzzle of an old city** asked the seed for every block in the way of its light (65 ms) as somebody came near. It waits for the land.
- **The iron kites** share one shape. The first moment of the fight still has one frame of some 43 ms more.

## 2027-01-01: the polish round (S26-1)

Measured in the family's world on the same laptop, at Low, the version before and this one in turns, twice each:

| Scene | Before | After |
|-------|--------|-------|
| Home | 47, 51 fps; 99th percentile 52, 51 ms; worst 56, 59 ms | 58, 53 fps; 46, 50 ms; 48, 51 ms |
| The town, put down there | 29, 27 fps; 104, 96 ms; worst 148, 103 ms | 40, 33 fps; 69, 92 ms; worst 87, 102 ms |

With more to see than before: clouds and moving water at Low, rounder people who breathe and show what they feel, a soft spot under everybody.

- **What pets know of one another** (PetSync._company_step) was looked up by each pet for itself. One list does for all now, and they do not all look
  in the same step. Pets took 1.3 to 1.6 ms a frame at home and take 0.7 to 0.8; the longest step 8 to 9 ms, now 4.
- **Village people far off** move a few times a second, and beyond 26 blocks every third picture shows a new step of theirs.
- **How high new land is** (FarLand) is asked on a worker thread: it once took 80 ms after somebody was put down far away.
- **People** are rounder: 30 % more triangles and some 1 ms more to build each. Arms and legs are kept plain for that.

Left: one frame each of 20 to 50 ms as somebody comes near a place for the first time (Homecoming, TownSync and NpcSync.settle: one person
a frame; TreeFaller).
