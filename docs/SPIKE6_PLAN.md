# Spike 6: levels, tools and enchantments

Asked for on 2026-12-23, after Spike 5 was merged. Levels do not buy things for the player directly: they earn
**enchantments for tools**, and tools now **wear out**, so the two belong together (the user's idea).

| Ticket | What | State |
|---|---|---|
| S6-1 | The progress booklet and levels (was S5-15, S5-16) | Built |
| S6-2 | Tools wear out and can be repaired | Built |
| S6-3 | Enchantments for tools, bought with levels | Built |

Later: trails, mazes and hunts (S5-17), and the lists at the end of docs/SPIKE4_PLAN.md and docs/SPIKE5_PLAN.md.

### S6-1: The progress booklet and levels (2026-12-23)

B opens it: the level with its title, and pages for places, creatures, mended things, things made and 24 badges. Places and
mended things not found yet are not shown at all, nor how many there are (asked for the same day: they stay a mystery, and
new ones do not announce themselves). Creatures not met yet are a faint line with a hint. The host keeps one for each player ID (`booklets`, save version 21). Most of it is
read once a second from what the game knew already, so older worlds fill in by themselves; only blocks, things made and
gloomwisps are counted from now on. What a world shares (mended places, puzzles, people who came back) counts for everyone
who plays in it, so a younger or newer player is not left behind. Experience, badges and the level are always worked out from
the record (`Booklet`, `data/booklet.json`) and never go down.

### S6-2: Tools wear out and can be repaired (2026-12-23)

A wooden pickaxe, axe or shovel breaks 150 blocks of its own kind before it is worn out, a stone one 400 (`uses` in
`data/items.json`). Only blocks it is made for wear it. A bar under its picture shows how much is left. A worn-out tool is
**never lost**: it stays in the pack and digs like a bare hand until it is mended. Mending: open the pack beside a workbench,
click the tool, then Mend (2 planks or 2 stone; 1 for a shovel). Which slot a guest holds is now sent with each edit, so the
host times and wears the tool really in their hand. The wear is kept in the slot (`wear`), so it goes along into chests.

### S6-3: Enchantments for tools (2026-12-23)

Every level after the first brings one point; the levels players have already count. At a workbench, or in an enchanted
grove, open the pack and click a pickaxe, axe or shovel: the recipe book gives way to what it can be enchanted with
(`data/enchantments.json`). **Swift** (three ranks: 25% faster each), **Lasting** (three: twice, three and four times the
life), **Mending** (two: gets uses back every 10 seconds while carried) and **Glowing** (the same light as a Lamp Charm). They can
all go on one tool, and stay on it when it wears out. The rare one, **Everlasting**, cannot be chosen: any enchanting may bring
it as well. That is a 3% chance, 3% more each time it does not come, and doubled in a grove; then that tool never wears out
again. The host does it all (`EnchantSync`); the enchantments are kept in the slot (`ench`), points spent in the booklet.
