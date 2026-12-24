# Graphics audit (2026-12-24)

Asked for on 2026-12-24. Haven was looked at in some thirty pictures: every biome, village, ruin and weather, by day and night, on Low and
High, with the Christmas snow and without it. Costs were measured on the family laptop (Adreno X1-85, Direct3D 12) at 1280x720 in the Ancient Grove on High,
where a frame takes the graphics chip 7.25 ms. (60 frames a second leaves 16.6 ms.) Done since: F1 to F4 (S7-14), P1 (S7-15), P4 (S7-17), and P2, P3, P5 and P6 (S7-16; `daylight.jpg`: before, as chosen, and two brighter versions).

What already looks good and should stay: the skies and sunsets, the sea, Ruinwood, the grove by day, the cat, warm lamplight in villages.

## Faults

| | What you see | Why | Fix | Size |
|---|---|---|---|---|
| **F1** | **On High, a black shape flashes up for one frame** every 10 to 30 seconds or so (`black_flicker.jpg`) | The soft corner shading (SSAO), which only High uses. With it on: 71 black frames in about 72,000. With it off: none in 15,000. Its other modes flicker too, and it is not the block outline, the hand, the rain, the shadows or the 2D parts. Not known: whether other graphics chips do it | Turn SSAO off on High. The blocks' own corner shading stays, so little is lost, and it saves 0.3 ms | Tiny |
| **F2** | Thin tan lines between stone blocks, close up (`close_ups.jpg`, bottom left) | The next tile of the atlas bleeds in at a block's edge (S5-1 cured most of it) | Give each tile a border of its own colour | Small |
| **F3** | The outline of the block you aim at throws a shadow, on Medium and High (`close_ups.jpg`, bottom right) | It is drawn like any other object | Turn its shadow off | Tiny |
| **F4** | At night the block or tool in your hand, and the unlit side of rooms, are pure black (`held_at_night.jpg`) | Only the faint light of the night sky reaches them | A little light of its own for the hand, and a slightly higher floor for the dark (not in catacombs or the dark mist) | Small |

## Polish, best first

| | What | Why it is worth it | Cost | Size |
|---|---|---|---|---|
| **P1** | **Grass, flowers, ferns, leaves and vines that sway** | Nothing that grows moves today, so the land looks frozen. The biggest change for the least work; stronger in storms | Next to nothing | Small |
| **P2** | **Richer daylight** | At noon the meadow is pale and minty: the haze starts close by and shadows are weak (`summer.jpg`). Less haze near, deeper greens, warmer sun, cooler shade | None | Small, but needs your eye |
| **P3** | **Smooth edges** | Every edge is a staircase (`smooth_edges.jpg`: today, 4x smoothing, the simple filter) | Simple filter 1.3 ms. The 4x kind costs 1.2 ms but left stray lines in the leaves | Small; Medium and High only |
| **P4** | **One look for the windows and the hotbar** | The first-steps card looks like parchment; everything else is plain grey boxes in the engine's own lettering, and "E: menu" can hardly be read on snow | None | Medium |
| **P5** | **A soft glow round lamps, glowcaps, waystones and the star** | Lights are flat bright shapes. A first try hardly showed: the lights need to be made brighter for it to catch | 0.8 ms; Medium and High | Small |
| **P6** | **Snow on plants** | Grass and flowers stand bright green and bare in deep snow | None | Small |
| **P7** | **Land beyond the edge of sight** | From high up, peaks stand alone in empty haze: land ends 64 blocks away on Low, 128 on High. Simple far hills from the seed would give real views | Not measured | Large |

## Suggested order

1. **G-1, the faults:** F1 to F4.
2. **G-2, a living land:** P1 and P6.
3. **G-3, light:** P2, P3 and P5, chosen from pictures side by side, as with the look sheet.
4. **G-4, windows and hotbar:** P4.
5. **G-5, far hills:** P7, only if the measured cost allows it.

## Not looked at

Medium was not toured. Creatures other than the cat, villagers close up, the jeep, building interiors by day beyond one house, and underwater were
not looked at closely this time.
