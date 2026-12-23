# Game Design Document
## Working Title: Haven (or “The Haven” / “Aetherhaven”)

**Version:** 0.3  
**Date:** December 19, 2026  
**Platform Target:** PC (LAN multiplayer first, later potential Steam release)  
**Engine Direction:** Godot 4 + Voxel Tools  
**Audience:** Family co-op (parents + children ~8–14), with enough depth for older players and commercial appeal later

---

## 1. High Concept

A beautiful, free-roam voxel sandbox in the spirit of Minecraft, elevated with richer landscapes, hand-crafted architectural wonders full of small discoveries, thrilling heights and sheer cliffs, gentle elemental tools, rare interactive vehicles, safe companion pets, and optional story threads. Players gather, craft, and build freely while exploring a living world that feels wondrous and occasionally adventurous rather than dangerous. Subtle allegorical themes of light, stewardship, hope, and restoration run through the atmosphere and optional content, inspired by the spirit of Narnia and Middle-earth without being preachy.

**Core fantasy:** “We can explore a breathtaking world together, build something lasting, and discover quiet wonders.”

---

## 2. Design Pillars

1. **Sandbox First**  
   The main loop is explore → gather → craft → build → explore more. Quests and puzzles are entirely optional.

2. **Beauty and Wonder**  
   Landscapes and architecture should feel worth exploring for their own sake. Players should stop and look.

3. **Safe Companionship**  
   Pets never permanently die. They can be knocked down, injured, or separated, but always return or can be healed.

4. **Meaningful Interaction**  
   NPCs have routines, memory, and personality. Dialogue can be contextual (with AI support + strong guardrails).

5. **Gentle Growth**  
   Optional layers for Bible memorization, simple math, and life lessons are present but never forced. The world itself teaches through atmosphere and choice.

6. **Family Multiplayer**  
   LAN (and later optional online) co-op that feels good with mixed ages. No competitive pressure.

---

## 3. Tone & Themes

- **Tone:** Wonder, quiet hope, creativity, gentle adventure with moments of thrilling risk. Not grimdark. Conflict exists (weather, puzzles, environmental challenges) but is never cruel or punishing.
- **Allegory (Narnia / LOTR style):** Light vs. lingering shadow, stewardship of the land, restoration of broken places, courage that looks like kindness, the idea that small acts of care matter. Avoid direct religious language in the core world; let it emerge through symbols, names, optional texts, and NPC attitudes.
- **Influences blended lightly:**
  - Minecraft: voxel building, gathering, free form.
  - Avatar: elemental tools and environmental interaction (not full bending combat).
  - Warrior Cats: optional clan/territory flavor for pets or certain biomes (territories, scent, loyalty) without violence.
  - Narnia/LOTR: landscape as character, ruins that feel lived-in, sense of deeper history.

---

## 4. Core Gameplay Loop

1. Explore a beautiful landscape.
2. Gather resources (wood, stone, plants, special materials from architecture).
3. Craft tools, blocks, and simple machines.
4. Build homes, bridges, gardens, or restore ruins.
5. Interact with NPCs or pets.
6. Optionally pursue a quest, solve a puzzle, or study a “memory stone.”
7. Discover something new (a hidden room, a view, a rare plant, a note).

Day/night cycle exists for atmosphere and NPC schedules. Weather is beautiful more often than threatening.

---

## 5. World Design

### Landscape Philosophy
The world should feel painterly, complex, and occasionally awe-inspiring. Favor dramatic natural features that reward careful exploration and creative building:
- Layered mountains with waterfalls, hanging gardens, and high peaks.
- Sheer cliffs and narrow ledges with sweeping views.
- Deep forests with god-rays and ancient trees.
- Coastal cliffs with sea caves.
- Floating rock formations or light elemental stone.
- Valleys with rivers that players can redirect or bridge.
- Ruined cities and structures half-reclaimed by nature.

High places and sheer drops create a sense of risky adventure and spectacle. Falling is a setback (soft landing or brief recovery) rather than a hard failure, preserving the non-punishing tone while still making the heights feel exciting and meaningful.

Procedural generation provides the base, but hand-authored “points of interest” (POIs) and architecture are placed throughout.

### Biomes (initial set)
1. **Sunlit Meadows** – Rolling hills, wildflowers, gentle rivers. Safe starting area.
2. **Ancient Grove** – Tall trees, glowing mushrooms, soft light. Cat-clan flavored optional encounters.
3. **Highlands & Peaks** – Dramatic elevation, sheer cliffs, high peaks, wind, stone outcrops, rare minerals. Best views and some of the rarest discoveries.
4. **Coastal Reaches** – Cliffs, beaches, tidal pools, sea caves with discoveries.
5. **Ruinwood** – Forests that have grown through old stone cities. Architecture is the main feature.
6. **Lightspire Regions** (later) – Areas with stronger elemental light/crystal influence.

### Architecture & Mini Discoveries
Hand-crafted and semi-procedural structures are a major feature:
- **Ruined watchtowers, libraries, gardens, and bridges** that are partially collapsed and overgrown.
- **Hidden rooms** accessible by climbing, swimming, or solving light puzzles (aligning mirrors, placing the right block, finding a key item).
- **Interior details:** bookshelves with readable notes, murals that tell quiet stories, small altars or memory stones, chests with useful but non-essential items, journals, sketches.
- **Player-restorable structures:** Some ruins can be partially rebuilt, unlocking a view, a new NPC path, or a small reward.
- **Verticality:** Many structures and natural features reward climbing, careful pathfinding, or creative building to reach higher platforms, cliffside ledges, or rooftops with better views or secrets. Sheer drops and high peaks are part of the adventure.

Discoveries should feel rewarding even if the player never does a quest. A beautiful room, a rare flower, a short poem, or a useful crafting recipe is enough.

---

## 6. Player Character

- Customizable avatar (simple voxel or stylized humanoid).
- Movement: walk, sprint, jump, climb (limited), swim, optional short glide or double-jump later via tools.
- No health death spiral. Players can fall, get wet, or be slowed by weather, but the world is not punishing. Soft “you need rest” or “you’re cold” feedback instead of hard failure.
- Inventory: generous but not infinite. Tools, blocks, food, pet items, quest items.
- Building tools feel precise and satisfying.

---

## 7. Physics & Interaction Feel

- Voxel physics for blocks (some can fall, water flows simply).
- Satisfying place/break feedback (sound, particles, slight camera shake optional).
- Climbing, jumping, and careful traversal of heights should feel fair and exciting; many architectural and natural discoveries are reachable with normal movement + creative building. Sheer cliffs and peaks create spectacle and a sense of risk without hard failure.
- Light elemental tools (later):
  - Air tool: gentle push or short glide.
  - Earth tool: shape soft terrain or reinforce structures.
  - Water tool: redirect small flows or clean surfaces.
  - Light tool: reveal hidden inscriptions or calm certain areas.
- These are building and puzzle aids, not combat systems.

---

## 8. Gathering, Crafting & Building

### Gathering
- Trees, stone, clay, plants, flowers, special crystals or “lightstone” from ruins.
- Some materials only appear in specific biomes or inside architecture.
- Sustainable gathering: plants regrow, trees can be replanted. Encourages stewardship.

### Crafting
- Classic Minecraft-style grid or simpler station-based crafting.
- Recipes include:
  - Tools and building blocks
  - Furniture and decorative items
  - Pet care items
  - Simple machines (later)
  - Optional “study” items that unlock math or memory challenges
- Math integration examples:
  - Measuring and cutting boards (ratios, area).
  - Recipe scaling.
  - Building stable structures (simple load or symmetry).

### Building
- Free-form voxel building is the heart of the game.
- Players can claim or restore ruins.
- Shared building in multiplayer is seamless.
- Blueprints or “inspiration sketches” found in ruins can be optional guides.

### Rare Interactive Objects
Rare, discoverable vehicles and machines add moments of delight and expanded exploration:
- **Jeep / rugged explorer vehicle** – Found in remote ruins, coastal caves, or highlands. Can be repaired with gathered materials. Drives across terrain, useful for covering distance or hauling materials. Shared in multiplayer.
- **Small plane / light aircraft** – Extremely rare find, often on a high plateau, in a hidden hangar, or near a ruined airstrip. Once repaired, it enables scenic flight over the landscape, making high peaks and distant biomes more accessible. Flight is forgiving and focused on exploration and wonder rather than combat or high-speed danger.
- Other possible rare finds (later): small boats, gliders, or simple airships.

These objects are optional discoveries rather than required progression. Finding and restoring one feels like a special reward for exploration. Pets can ride along. In multiplayer, players can take turns or ride together where it makes sense.

---

## 9. Pets (Hard Rule: Pets Never Die)

- Pets are companions, not combat units.
- Types: dogs, cats, birds, small fantasy creatures, or cat-clan inspired companions.
- Behaviors: follow, sit/stay, fetch, explore nearby, react to player building.
- Injury system: pets can be knocked down, get lost, or become tired. They enter a “resting” or “spirit-light” state and can be healed with food, a rest, or a simple ritual. They always return.
- Bonding: pets remember player actions and grow closer over time (simple relationship meter).
- Optional: pets can “sense” nearby discoveries or hidden rooms.

---

## 10. NPCs

- NPCs have daily routines (walk paths, tend gardens, read, work on structures).
- They remember recent player actions (built something nearby, helped a pet, completed an optional task).
- Dialogue is hybrid:
  - Scripted core lines for reliability.
  - Contextual AI-generated flavor (via Gemini / Google AI Studio) with strong system prompts and safety guardrails.
- Personality range: kind, curious, a bit grumpy, wise, playful. All ultimately oriented toward hope and care.
- Some NPCs live in or near the architectural POIs and can hint at discoveries without spoiling them.

---

## 11. Optional Quests & Puzzles

- Quests are short, optional, and often tied to restoring a place or helping an NPC.
- Puzzle types:
  - Light and mirror alignment.
  - Simple block placement or pattern matching.
  - Climbing and pathfinding through ruins.
  - Math-based measurement or counting challenges (gentle).
  - Memory stones that ask players to recall a short verse or phrase (optional Bible memorization aid).
- Rewards: new recipes, decorative items, better views, NPC friendship, or pure discovery.

---

## 12. Thematic & Educational Layers

### Subtle Christian Themes
- Symbols of light, restoration, gardens, and careful stewardship.
- Optional readable texts that are poetic and hopeful (inspired by Scripture without being direct quotes in the core world). Memory stones are the one place real verses appear (see Bible Memorization).
- NPCs who model patience, honesty, and care.

### Bible Memorization
- “Memory Stones” or inscribed walls found in ruins.
- Stones hold **real Bible verses** from a public-domain translation, quoted exactly, with the reference shown.
- Verses come in **levels**, from a short line to a longer passage, and harder stones blank out more words.
- The **same verse appears at several stones** around the world, so players meet it again and practice it.
- Finishing a stone earns a **charm or other special keepsake item**, as well as the gentle world response (a plant blooms, a light brightens).
- Completely optional: stones can be ignored, failed without penalty, or hidden in the settings.

### Life Lessons & Math
- Life lessons emerge through optional dialogue and quest outcomes (honesty, perseverance, kindness to animals, care for the land).
- Math appears naturally in crafting ratios, building measurements, and simple puzzles.

---

## 13. Multiplayer (LAN First)

- Listen-server model. One player hosts.
- Shared world state for blocks, pets, and major NPC positions.
- Smooth player presence and building collaboration.
- Optional later: simple online or dedicated server support for commercial release.

---

## 14. Art Direction

- Stylized but beautiful. Voxel base with strong lighting, atmospheric fog, and carefully chosen color palettes per biome.
- Architecture should feel ancient, elegant, and partially reclaimed by nature.
- Lighting is a major tool: golden hour, god rays, soft night skies, glowing plants or crystals.
- UI is clean and readable for mixed ages.

---

## 15. High-Level Technical Notes

- Godot 4 + Voxel Tools for the world.
- Data-driven systems for pets, NPCs, recipes, and memory stones.
- Hybrid dialogue: deterministic state + optional LLM calls with strict prompts and fallbacks.
- Modular so educational and thematic content can be toggled or expanded.

---

## 16. Open Questions / Next Design Work

- Exact visual style references (more painterly vs. cleaner voxel)?
- How deep should elemental tools go in the first playable version?
- Which biomes and architecture types are highest priority for the first vertical slice?
- Preferred name?

---

*This document is a living design summary based on family discussions. It prioritizes sandbox freedom, beauty, safe companionship, and optional depth.*
