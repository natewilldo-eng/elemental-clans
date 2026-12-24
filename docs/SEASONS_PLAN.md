# Seasonal packs: a plan

Asked for on 2026-12-23: "developing seasonal packs with unique challenges would give this longevity as a platform." This is a
plan to choose from; nothing in it is built yet but the Christmas season (S6-10, S6-16), which is the pattern to follow.

## What a season is

Four or five short seasons a year, each two to five weeks long, by the calendar of the PC that hosts. Each has the same five parts:

1. **A look.** Something in the land or the sky that tells you at once (Christmas: snow).
2. **Things to make** that exist only then, from ordinary materials (`"season"` on a recipe).
3. **One challenge, new each time,** that the players of a world do together over several evenings. Each season has its own idea.
4. **Something to keep:** one thing to wear for each player who took part and a badge with the season's name. These stay all year.
5. **Villages that take part:** dressed squares, lines of their own, a favor that fits.

Rules, from what we have decided already:

- **It ends cleanly.** Festive blocks go when it is over; what was in them goes back to its owner. What is won stays.
- **Nobody misses out for good.** Seasons come back each year, and a prize not won this year can be won the next. No countdowns, no
  daily tasks to keep up with, nothing to buy.
- **It is optional.** The world is whole with no season on. The host can turn seasons off for a world (new, see S7-1).
- **It never touches the land itself.** No terrain changes; all of it is blocks put up by the host, looks, or things from the seed.
- **Warm, not loud.** Giving, light, harvest, new life, thankfulness. The Christian roots stay as quiet as they are now.

## The year

| Season | When | Look | The challenge | To keep |
|---|---|---|---|---|
| **Christmas** (built) | 1 Dec to 5 Jan | Snow, trees, dressed villages | Presents, the sleigh, **the Lantern Walk** (S7-10, built) | A star lantern to carry |
| **First Light** (spring, Easter) | Palm Sunday to two weeks after Easter | Blossom on the trees, flowers by the paths, more butterflies | **The Sleeping Garden** | A flower crown |
| **High Summer** | 21 Jun to 20 Jul | Long golden evenings, fireflies, kites over villages | **The Regatta of the Sky** | A straw hat |
| **Harvest** | 20 Sep to 31 Oct | Golden leaves, pumpkins, sheaves at doors | **The Long Table** | A leaf cloak |
| **Lamplight** (Advent's quiet start) | 11 to 30 Nov | Early dusk, lamps in every window | Leads into Christmas; no challenge of its own | (none) |

### The challenges

- **The Lantern Walk (Christmas).** The keeper of each village asks for its light to be carried to the next one, on foot, at night, without
  letting it go out. Running, falling and gloomwisps dim it; standing by a lamp or a friend's lantern brings it back. When three villages are
  joined, a star stands over the first meadow until the season ends. Two players can take turns: one carries, one keeps the dark off.
- **The Sleeping Garden (First Light).** An old walled garden comes up through the grass somewhere near the players' homes. Each bed in it
  wakes only for the right flower, and the riddles for them are about the biomes the flowers grow in. The last bed wakes for something you
  have to grow yourself and wait for. When all of it blooms, the garden stays for the year as a place, with its own compass mark.
- **The Regatta of the Sky (High Summer).** Rings of light hang between the hills and the sky islands: glide through them with the Breeze Fan
  and the updraft. Three courses, from gentle to hard; the clock is against your own best, and a team adds its times together. Every
  finish counts, whatever the time.
- **The Long Table (Harvest).** A table is set on a village square with one place for every person in it and every player. Filling it takes
  foods from every biome, so somebody has to go to the coast and somebody to the Highlands. When each place has its dish, all the
  villagers come and sit down, and so do the players. It needs **cooking**, which hunger would share later.

## How to build it

Christmas was built as one piece: `ChristmasSync` (632 lines) holds the calendar, putting up and taking down, dressed villages, trees
**and** presents, and `christmas` is named in 20 scripts. A second season built the same way would double that. So first:

| Ticket | What | Size |
|---|---|---|
| **S7-1** | **A season is data.** `data/seasons/<id>.json`: dates (fixed, or counted from Easter), blocks that go when it ends, how villages dress, lines, the look (snow, leaf tint, flowers), music. `SeasonSync` takes the calendar, putting up, taking down and villages out of `ChristmasSync`, which keeps only trees and presents. A switch for whoever hosts. Saved worlds move over. *Players notice nothing: that is the test.* | Medium |
| **S7-2** | **Challenges and keepsakes.** One small interface (begin, progress for the world and for each player, done, prize), shown on a page of the booklet. Prizes go into the wardrobe, which today only holds what finished tasks win; seasonal ones are kept in the world by player ID. | Medium |
| **S7-3** | **First Light** with the Sleeping Garden | Large |
| **S7-4** | **High Summer** with the Regatta | Medium |
| **S7-5** (built as S6-28) | **Cooking**, small: a hearth, eight dishes, a dish gives a little warmth or speed and is never needed | Medium |
| **S7-6** | **Harvest** with the Long Table | Medium |
| **S7-7** | **The Lantern Walk**, for next Christmas | Medium |

**Order.** S7-1 and S7-2 come first: every season after them is mostly data, a few shapes, and its one challenge. Easter 2027 is on
28 March, so First Light would begin on 21 March: that is the first real date to work towards. S7-1 should wait until this Christmas season
has ended (6 January), so that nobody's trees or presents move under them.

**What to test in every season:** the first and last day by the calendar; a world opened after a season it was closed in; someone's
things inside a festive block when it ends; a guest whose PC has another date; the challenge finished by one player alone, and by four;
joining halfway; the switch turned off in the middle.

## To decide

1. **Which seasons?** The five above are a suggestion; First Light and Harvest fit the game best.
2. **Alone or together?** The plan has everybody in the world share one challenge, with a prize for each who took part.
3. **Should a parent be able to choose the dates,** for a family that is away at Easter? It would be one more line in the parent settings.
