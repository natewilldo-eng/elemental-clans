# Spike 3: Wild Companions (draft)

Built from `docs/GAME_DESIGN.md` and the goal set after Spike 2: **many wild pets, each living in its
own biome, that players can tame. Plenty for everyone, not one per player.** Each player can keep up
to three pets at a time and can give a pet to another player.

Spike 2 gave us one meadow, one ruin and one cat. Spike 3 adds a second biome and turns the single cat
into a system: species defined in data, wild creatures that live where they belong, and taming that
every player can do, up to three pets each.

**The spike in one sentence:** walk from the Sunlit Meadow into the Ancient Grove, meet the creatures
that live in each, tame a few with the right food or patience, and have your little group follow you
home and still be yours next time you play.

Everything follows `AGENTS.md`. Pets never die and are never permanently lost; the sandbox works with
zero quests and zero AI; content lives in `data/`; every new asset is logged in `ASSETS.md`; original
IP only.

## How it maps to the design pillars
| Pillar | In this spike |
|--------|---------------|
| Sandbox first | Taming is optional; wild creatures are just there to meet. |
| Beauty and wonder | A second biome, trees of several species and heights, glowing mushrooms and soft light. |
| Safe companionship | Every tamed pet keeps the full recovery path the cat has today. |
| Meaningful interaction | Each species has its own temperament and its own way to win its trust. |
| Family multiplayer | Every player can have up to three pets and give one to someone else; everyone sees everyone's. |

## What has to change first
Three things from Spike 2 block this spike:
- **Owners are matched by player name.** Two players with the same name, or a renamed player, break
  ownership. Many pets per player needs a stable player ID. Guest inventories can't be saved for the
  same reason.
- **Saves from another terrain version are refused** (S2-0). A new biome changes the terrain, so every
  existing world would stop loading. We need to keep the old generator so old worlds still open.
- **The cat is one hard-wired object** (`PetSync` + `PetCat`, one per world). It has to become many
  pets of several species.

## Tickets (in order; each has a "done when")

### S3-0: Stable player identity
Each install gets a random player ID, stored in `user://settings.cfg` (`GameSettings`) and sent in
`hello`. The host keys owners and inventories by ID, not name; the name stays for display. A save that
still has an owner *name* (Spike 2) is migrated: the first player to join with that name takes it
over. Bump `WorldSave.FORMAT_VERSION` and `PROTOCOL_VERSION`.
**Done when:** two players with the same name each keep their own pet; renaming yourself keeps your
pet; a Spike 2 save with a claimed Biscuit still gives Biscuit to its owner; tests cover all three.

### S3-1: Save what Spike 2 forgot, plus the workbench polish
- Guest inventories saved by player ID and returned when they rejoin.
- Time of day and sapling growth timers saved with the world.
- Right-clicking a workbench opens the crafting menu.
- Item pictures in the hotbar and inventory, rendered in code from the block textures (and a small
  drawn icon for non-block items such as the fan and lens), so every item is recognizable without
  reading its name.

**Done when:** a guest leaves and rejoins with the same items; Continue restores the same time of day
and half-grown saplings; every item shows a picture; tests cover the saves.

### S3-2: Keep old worlds loading (terrain generators by version)
Freeze today's generator as version 3 and let each world use the terrain version it was made with.
New worlds use the newest. Golden values are kept for every version, so an old world can never shift
under its edits. The join handshake sends the world's terrain version instead of assuming the latest.
**Done when:** a world made before this spike still loads with the same ground; a new world gets the
new terrain; golden tests exist for v3 and v4.

### S3-3: Biome map, varied trees and the Ancient Grove (terrain v4)
A low-frequency biome map decides where each biome is, with gentle blending at the borders. Spawn
always stays in the Sunlit Meadow. The **Ancient Grove**: tall trees with thick trunks, moss on the
ground, glowing mushrooms (a block that gives off soft light at night), ferns, and a deeper green fog
and light tint while you're inside it.

**Varied trees.** Today every tree is the same shape. Trees come in several species and many
heights, chosen from the seed:
- **Meadow:** a broad, round oak-like tree (short to tall), a slim pale-barked tree that grows in
  small clusters, and a tall narrow evergreen on higher hills.
- **Grove:** giant old trees with thick trunks and high canopies, with young trees of the same kind
  growing between them.

Each species has its own bark and leaf blocks, its own sapling, and a sapling grows back into its own
kind at a random height. All logs still make planks, so the recipes stay simple.

New blocks get generated textures, like Spike 2. Bump
`TerrainGenerator.VERSION`, `MultiplayerManager.TERRAIN_VERSION` and `PROTOCOL_VERSION`.
**Done when:** from spawn you can walk into a grove within a couple of minutes; the grove looks and
feels different by day and night; a walk through the meadow shows trees of several
kinds and heights; replanting a sapling grows the same kind; golden values for v4 are generated; screenshots are checked.

### S3-4: Pet species in data
Move what makes Biscuit a cat into `data/pets/*.json`: species ID, display name key, home biome,
size, speeds, look (colors, ears, tail; the body is still built in code), temperament, and how it is
tamed. `PetCat` becomes a general `PetBody` that builds itself from a species. Biscuit becomes a `cat`
with no visible change. The forbidden-word test, which today scans only NPC files, is extended to scan `data/pets/`, `data/structures/`, `data/memory_challenges/` and `data/strings.json` too.
**Done when:** Biscuit looks and behaves exactly as before; a test loads every species file and checks
its fields.

### S3-5: Many pets at once
`PetSync` keeps a roster of pets, each with an ID, a species, an owner (player ID or none) and its own
`PetStateMachine`. Only pets near a player send pose updates, so 30 pets don't flood the LAN. Each pet
is saved on its own. Every owned pet keeps the full recovery path: rest when hurt, find its way home
when lost, spirit return. The pet fuzz test runs over many pets at once.
**Done when:** a debug command spawns ten pets and every player sees them move smoothly; a save and
Continue brings all of them back; the fuzz test passes with many pets.

### S3-6: Wild creatures in their biomes
Each region of the world gets wild creatures placed from the seed, by biome: meadow creatures in the
meadow, grove creatures in the grove. Wild creatures wander near where they live, keep their distance
until trust is earned, and come back to their spot when nobody is around. A wild creature is part of
the world, not anyone's pet, so it can fade out far from players and reappear later; once tamed, it is
a pet and the "never lost" rule applies in full. A limit per region keeps numbers sensible.
**Done when:** every player sees the same wild creatures in the same places; creatures only appear in
their own biome; there are always more than enough for every player to tame three.

### S3-7: Taming and your group of pets
Each species has its own way to win trust, set in its species file:
- **A favorite food** held out to it (as with catnip today).
- **Patience:** stand still nearby with no tool out until it comes to you.
- **Coming back:** visit it on a few different days before it follows you.
- **Play:** throw a stick for it (E with a stick in hand); after a few good games it follows you.

Each player can have **up to three pets** (Biscuit counts if you own it). A creature won't take to
a player who already has three, and the game says why. A small **Pets panel** lists your pets with
their name, species and state, and lets you tell each one to follow, stay, or go home.

**Naming:** you type a name when you tame a pet and can rename it from the panel. Names are short
(up to 16 letters, spaces and simple punctuation) and go through a family-friendly word filter on
the host; a blocked name is refused with a gentle message, never shown to others.

**Giving a pet away:** from the panel you can offer a pet to another player in the world. They see
the offer and accept or decline. It only goes through if they have room (fewer than three pets). The
pet keeps its name and history, and the host makes the change, so a pet always has exactly one owner
and is never lost in between. The host checks every taming attempt, rename and gift.
**Done when:** a player can tame three different creatures, name them and manage them from the panel;
a fourth won't follow them; a pet given to another player follows its new owner and survives a save;
a blocked name is refused; another player can't take a pet without a gift; everything survives a save; tests cover each taming method and the panel
commands.

### S3-8: The new creatures
Three or four original creatures, generated in code like the cat (logged in `ASSETS.md`):
- **Meadow:** a small, quick, long-eared hopper that loves clover and is shy at first.
- **Grove:** a moss-coated, round-eared creature that is drawn to light, glows softly at night, and is
  tamed by patience.
- **Wild dog:** a friendly, scruffy dog that roams the open meadow in small groups. Curious but
  wary at first; tamed by play (fetch). Once tamed it trots ahead and checks back on you.
- **Optional:** a small bird that lives in grove treetops and rides on your shoulder once tamed.

Names, looks and sounds are original; the IP word list is extended before adding them.
**Done when:** each creature looks right in a render and in play, has its own movement and idle
behavior, and can be tamed its own way.

### S3-9: Pet debug commands and LAN check
`/pets` lists every pet with its owner and state; `/spawnpet <species>` and `/tamepet` help testing.
A two-window LAN session tames, saves, rejoins and checks that everything matches.
**Done when:** the commands work on the host, and a guest who rejoins finds their pets, inventory and
the time of day just as they left them.

### S3-10: Memory stones with real verses
Memory stones now hold real Bible verses (decided 2026-12-20), replacing the original line at the
watchtower.
- **Verse library** in `data/verses/*.json`: reference, exact text, translation and level. The
  translation is the World English Bible, British Edition (WEBBE: public domain, says "the LORD"
  where the WEB says "Yahweh"; decided 2026-12-20), and
  its source and license go in `ASSETS.md` first.
- **Levels:** level 1 is a short verse with two or three blanks; level 2 a full verse with more
  blanks; level 3 a longer passage. The stone shows the reference and its level before you start.
- **Stones around the world:** besides the watchtower stone, small memory stones are placed from the
  seed in the meadow and the grove. Each draws a verse from the library, and every verse appears at
  several stones, so players meet it again and practice it.
- **Prize:** the first time a player completes a verse they receive a **charm**, a keepsake item
  that can't be crafted, with one charm for each level. Completing it again still makes the flowers
  bloom. Which verses each player has completed is saved by player ID (S3-0).
- **Updraft charm (a prize option):** for a few minutes the breeze fan lifts you instead of only
  gusting: hold it to rise and fly. A timer shows how long is left; when it runs out you float gently
  down (no fall damage), so nobody drops out of the sky. The host times it, so every player sees the
  same flight.
- Still optional: no penalty for skipping or failing, and the "Show memory stones" setting still
  hides them all.

**Done when:** a level 1, 2 and 3 stone each work in multiplayer; the same verse is found at more than
one stone; a player gets a charm the first time only, and keeps it after a save; tests check every
verse file (fields present, text not empty, level valid) and the stone placement.

### S3-11: Sleeping through the night
A bed block (crafted at the workbench) that you can lie down in once evening comes. When everyone in
the world is in bed, the night skips to morning for everyone; anyone can get up again before then.
The host checks it is really night and that every player is in bed, and the morning is saved like any other time of day (S3-1).
**Shorter nights** (requested 2026-12-20): the clock runs faster between dusk and dawn, so a night
lasts about a third as long as a day. The speed is set in `data/day_night.json` ("night_speed"), the
host keeps the time, and guests follow it as now.
**Done when:** one player alone can sleep to morning; with two players, the night only skips once
both are in bed; getting up cancels it; tests cover the rules.

### S3-12: One inventory screen with crafting and a recipe book
E opens the inventory when you are not looking at something to talk to or read (then E still
interacts, as now); Tab and I keep working. The inventory screen gains a small hand-crafting area
and a recipe book: every recipe you know, the ones you can make now first, the rest greyed with
what they still need. Workbench recipes show there too, marked "at a workbench"; using a
workbench opens the same screen with them available. Crafting still goes through the host
(CraftSync) exactly as today. C keeps opening the same screen on the recipe book. Laid out in
Haven's own style (no copied layouts).
**Done when:** E, Tab and I open it; E on an NPC or note still interacts; you can craft from the
recipe book by hand and at a workbench; a guest's crafting is checked by the host; tests cover the
key rules and the recipe list.

### S3-13: Double-tap W to sprint
Tapping W twice quickly starts the same sprint the sprint key gives (it stops when W is let go); the
sprint key keeps working. Jump height stays one block (walls of two still keep things out; the Air
tools are how you climb higher).
**Done when:** a double tap sprints, a slow second tap does not, and a test covers the timing.

### S3-14: Cats curl up in beds
A cat with nothing to do (resting, told to stay, or its person standing still nearby) that is within
a few blocks of a free cat bed walks over, hops in and curls up on it. It gets up again when its
person walks off or calls it. One cat per bed; the host decides, clients see the pose.
**Done when:** a cat near a bed lies down in it when idle and follows again when you leave; two cats
never share a bed; tests cover choosing a bed and getting up.

### S3-15: Break time (optional, set by a parent)
An optional parent setting, off by default and protected by a parent PIN, sets a play-time limit
(for example one hour). When it runs out the game saves, then shows a gentle "time for a break" screen
that stays until the break is over or a parent enters the PIN. A second step can follow: a real-world
task set by the parent (for example "tidy your room"), which the parent approves with the PIN before
play goes on. When the parent approves the task, it also unlocks a special cosmetic in the game, one
only earned this way (for example a lantern colour, a pet collar or a scarf; decided 2026-12-20). The PIN and settings stay on that computer only; nothing is sent anywhere. The sandbox
works exactly as before when it is off.
**Done when:** with a limit set, play stops for a break at the limit and resumes after the break or
with the PIN; a set task needs the parent's approval and grants its reward once per approval; off by default; tests cover the timer and the
PIN check. (Requested 2026-12-20.)

### S3-16: Water and sand (moved to Spike 4: S4-1 and S4-2, docs/SPIKE4_PLAN.md)
Lakes and a river with sandy shores, as a new terrain feature: water you can see and wade through,
sand to dig, and glass smelted from sand (glass today comes only from the starter kit). This changes
TerrainGenerator, so it bumps TerrainGenerator.VERSION and regenerates the golden values in
tests/test_terrain.gd; existing worlds keep their old terrain.
**Done when:** new worlds have lakes or a river with sand around them; sand can be dug and smelted
into glass; old worlds load unchanged; terrain tests pass at the new version. (Requested 2026-12-20;
it could also wait for Spike 4.)

### S3-17: Lying down in bed (follow-up to S3-11)
Right-clicking a bed lies you down, the same as E. In bed the view drops to a lying-down camera on
the pillow, and other players see you lying in it, not standing on it. Once everyone is in bed you
rest about 10 seconds (the screen dimming) before the skip to morning, instead of it happening at once;
getting up in that time still cancels it.
**Done when:** right click and E both lie you down; the view and the pose show lying down; the skip
waits about 10 seconds and is cancelled by getting up; tests cover the wait and the cancel.
(Requested 2026-12-20.)

### S3-18: Comfort view (for players who feel motion sick)
A "Comfort view" setting in the main menu (per player, GameSettings, off by default): no sprint zoom,
no landing dip or stagger, no head bob, a steady camera when the view moves on its own (lying down,
flying), and a field-of-view slider. Gentle on everyone: none of it changes the game, only the view.
**Done when:** with it on, sprinting, landing, lying down and flying move the view no more than you
turn it yourself; the field of view can be chosen; tests cover the setting reaching the camera.
(Requested 2026-12-20.)

## Open questions
- **Translation:** decided 2026-12-20: the **World English Bible, British Edition** (WEBBE, public
  domain), chosen for "the LORD" over the WEB's "Yahweh". NIV and NLT were
  considered but are copyrighted; the verse text lives in `data/verses/` so another translation
  could replace it later if permission were obtained.
- **Which verses:** a starter list will be proposed for review before S3-10 is built.

## Deliberately not in this spike
Biomes beyond the Grove (Highlands, Coastal Reaches, Ruinwood), a ruin or NPC in the Grove, pet
breeding, pet tricks or levels, riding, Earth and Water tools, weather, vehicles, online play.

## Decisions (2026-12-20)
- **Creatures:** the meadow hopper, the mossy grove creature and the optional bird as proposed, plus
  a **wild dog** that can be tamed.
- **Pet limit:** three per player. A player can give a pet to another player who has room.
- **Names:** typed in, with a family-friendly word filter on the host.
- **Trees:** several species and heights per biome (added to S3-3).
- **Memory stones:** real Bible verses of different lengths and difficulty, repeated at several stones
  around the world, with a charm as the prize (S3-10). This replaces the design doc's "no direct
  quotes" rule for memory stones.

## IP note
Creature species and names must be original. Avoid names and terms from Warrior Cats, Avatar, Narnia,
Middle-earth and Pokémon. Extend the forbidden-word list in `tests/test_dialogue.gd` before adding species. Today that test
scans only NPC files; S3-4 widens it to every content folder and `data/strings.json`.
