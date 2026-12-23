# Spike 6: levels, tools and enchantments

Asked for on 2026-12-23, after Spike 5 was merged. Levels do not buy things for the player directly: they earn
**enchantments for tools**, and tools now **wear out**, so the two belong together (the user's idea).

| Ticket | What | State |
|---|---|---|
| S6-1 | The progress booklet and levels (was S5-15, S5-16) | Built |
| S6-2 | Tools wear out and can be repaired | Next |
| S6-3 | Enchantments for tools, bought with levels | After S6-2 |

Later: trails, mazes and hunts (S5-17), and the lists at the end of docs/SPIKE4_PLAN.md and docs/SPIKE5_PLAN.md.

### S6-1: The progress booklet and levels (2026-12-23)

B opens it: the level with its title, and pages for places, creatures, mended things, things made and 24 badges. What is
not found yet is a faint line with a hint. The host keeps one for each player ID (`booklets`, save version 21). Most of it is
read once a second from what the game knew already, so older worlds fill in by themselves; only blocks, things made and
gloomwisps are counted from now on. What a world shares (mended places, puzzles, people who came back) counts for everyone
who plays in it, so a younger or newer player is not left behind. Experience, badges and the level are always worked out from
the record (`Booklet`, `data/booklet.json`) and never go down.
