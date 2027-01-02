class_name BlockLibrary
extends RefCounted
## Builds the VoxelBlockyLibrary used to mesh the world. A model's index in the library IS its block
## id, so the ids below must match TerrainGenerator's ids and the block_id values in
## data/items.json. Blocks are textured from BlockTextures (generated atlas) through block.gdshader;
## the mesher's ambient occlusion arrives as vertex colour.

const PLANKS := 4
const GLASS := 5
const SAND := 8
const WORKBENCH := 10
const SAPLING := 11
const STONE_BRICKS := 12
const LANTERN := 13
const CAT_BED := 14
## Version 4 saplings (the trees themselves come from TerrainGenerator: BIRCH_LOG .. GLOWCAP).
const BIRCH_SAPLING := 24
const PINE_SAPLING := 25
const ELDER_SAPLING := 26
## A bed for players (S3-11): two blocks long, the foot (BED, the "bed" item places it) and the
## head with its pillow (BED_HEAD), placed and broken together (BuildingController). Lie down in it
## at night (SleepSync).
const BED := 27
const BED_HEAD := 28
## A rose-gold lantern earned only when a parent approves a real-world task (S3-15; RewardSync).
const SUNRISE_LANTERN := 29
## S4-2 building blocks. Blocks that face a way come as a run of ids, one per way (DIRS order, or
## per axis for fences and gates): the item places the first, and the host turns it to face the way
## the player looks (placed()). Each run breaks back into one item (item_block()).
const PLANK_SLAB := 30
const STONE_SLAB := 31
const PLANK_STAIRS := 32  # 32-35, rising towards DIRS[i]
const STONE_STAIRS := 36  # 36-39
const LADDER := 40        # 40-43, on the wall towards DIRS[i]
const TORCH := 44
const FENCE := 45         # 45 rails along x, 46 rails along z
const GATE := 47          # 47-48 closed, by axis like FENCE
const GATE_OPEN := 49     # 49-50 open, the way gates opened before S6-9 (older worlds may have some standing open)
const DOOR := 51          # 51-54 the lower half, closed on the side towards DIRS[i]
const DOOR_TOP := 55      # 55-58 its upper half
const DOOR_OPEN := 59     # 59-62 lower half, open (swung onto the hinge side)
const DOOR_OPEN_TOP := 63 # 63-66
## S4-2: the same door hinged on the other side (the second of a pair of double doors, or one whose
## wall is on that side). Same order: lower, upper, open lower, open upper.
const DOOR_MIRRORED := 67          # 67-70
const DOOR_MIRRORED_TOP := 71      # 71-74
const DOOR_MIRRORED_OPEN := 75     # 75-78
const DOOR_MIRRORED_OPEN_TOP := 79 # 79-82
## S4-5: a kiln (a crafting station, like the workbench): glass from sand, charcoal from logs.
const KILN := 84
## Flowing water: water that has run into a place in the world (WaterFlow), placed by the host only.
## Looks and swims like still water; unlike it, it is saved as an edit.
const FLOWING_WATER := 91
## S5-3: how driftwood lies, one id per axis like FENCE; its first id is TerrainGenerator.DRIFTWOOD.
const DRIFTWOOD_BOX := AABB(Vector3(0, 0, 0.15), Vector3(1, 0.7, 0.7))
## S5-6: slabs and stairs in the new stones.
const SEA_SLAB := 118
const CITY_SLAB := 119
const MOSSY_CITY_SLAB := 120
const SEA_STAIRS := 121         # 121-124, as PLANK_STAIRS
const CITY_STAIRS := 125        # 125-128
const MOSSY_CITY_STAIRS := 129  # 129-132
## S5-27: a chest to keep things in (StorageSync), its front towards whoever placed it: the player looked towards DIRS[i].
const CHEST := 133              # 133-136
## S6-5: a bowl for pets, empty and with food in it (PetCareSync).
const PET_BOWL := 137
const PET_BOWL_FULL := 138
## S6-8: furniture. A chair and an armchair (SeatSync) have their back, a shelf its wall, towards DIRS[i].
const CHAIR := 139              # 139-142
const ARMCHAIR := 143           # 143-146
const TABLE := 147
const BOOKSHELF := 148          # 148-151
const RUG_RED := 152
const RUG_VIOLET := 153
const RUG_GREEN := 154
const SKYSTONE_LAMP := 155
## Signs (SignSync): on a post, or hung on the wall towards DIRS[i]. Read from the other side.
const SIGN := 156               # 156-159
const WALL_SIGN := 160          # 160-163
## A bed any kind of pet sleeps in (CAT_BED is for cats).
const PET_BED := 164
## The last block id there is (the next new block takes the one after it).
## S6-9: an open gate, hinged on one of its ends and swung out of the way: axis (as GATE) * 4 + 2 if hinged on the
## high end (else the low one) + 1 if swung to the high side of its line (else the low one). BuildingController.gate_swing.
const GATE_SWUNG := 165   # 165-172
## 173-201: the Christmas blocks (FestiveShapes, S6-10).
## S7-5: a hearth to cook at: a pot over a small fire (a crafting station, and it gives light).
const HEARTH := 203
## S7-6: a tape player (TapeSync), its front towards whoever put it down, as CHEST.
const TAPE_PLAYER := 204        # 204-207
## S7-13: a waystone (WaystoneSync): a standing stone to name and tie a compass to.
const WAYSTONE := 208
## S7-19: logs of a felled tree, lying along x or along z (TreeFaller). Each gives the log it is of.
const LYING_LOG := 209          # 209-210
const LYING_BIRCH := 211        # 211-212
const LYING_PINE := 213         # 213-214
const LYING_ELDER := 215        # 215-216
## 217 and 218: coal and iron in the rock (TerrainGenerator.COAL_ORE, IRON_ORE; S8-12).
## 219: the Cloudbell (TerrainGenerator.CLOUDBELL; S8-13).
## 220-233: fields and what grows on them (Farming; S9-4).
## S9-7: the five slabs again, in the upper half of their cell (TOP_SLABS); each gives the same item.
const TOP_PLANK_SLAB := 234     # 234-238
## 239-246: a snowman in other hats (FestiveShapes.DRESSED; S18-2).
## 247, 248: the flags of a sled run (FestiveShapes.RUN_START, RUN_FINISH; S18-3).
## S19-1: the halves of a double chest, by the way a chest faces: the left one as you stand before it, and the right one.
const CHEST_LEFT := 249         # 249-252
const CHEST_RIGHT := 253        # 253-256
## 257-268: Lightspire's (TerrainGenerator.GLIMMER_TURF and on; S22-1).
## S23-1: a pet post (PetYard): the pets that are not taken along live round it.
const PET_POST := 269
## S23-4: from the Storm Isles: wind chimes to hang up (WindChimes), and a vane that says what weather comes (World.read_vane).
const WIND_CHIMES := 270
const WEATHER_VANE := 271
## S23-5: a small wind tower that decides the weather round it (WindTowers). S22-6: doors and lifts of light crystal (LightWorks).
const WIND_TOWER := 272
const LIGHT_DOOR := 273
const LIGHT_DOOR_OPEN := 274
const LIGHT_LIFT := 275
const LIGHT_LIFT_ON := 276
## 277-283: Bellhaven's (TerrainGenerator.CORAL_RED and on; S24-1).
## S24-4: an aquarium, a bell to ring, and a stone that breathes under water (SeaThings).
const AQUARIUM := 284
const HARBOUR_BELL := 285
const AIR_STONE := 286
## 287-291: Hoarfell's (TerrainGenerator.BLUE_ICE and on; S25-1).
## S25-5: from Hoarfell, for home: a lamp that keeps mist, dark and snow away (BeaconLamps), a winch that pulls sleds up (SledSync; its drum along x or
## z), and froststone cut into bricks, slabs and stairs.
const BEACON_LAMP := 292
const WINCH := 293              # 293-294
const FROST_BRICKS := 295
const FROST_SLAB := 296
const TOP_FROST_SLAB := 297
const FROST_STAIRS := 298       # 298-301
## 302-310: Sandhallow's (TerrainGenerator.SANDSTONE and on; S27-1).
## S27-5: from Sandhallow, for home: tiles painted in six colours, sandstone cut into slabs, stairs and columns, young palms, a fountain that never
## runs dry (SeaThings), and a palm's log lying on the ground. (325: a cactus with fruit on it, TerrainGenerator.FRUIT_CACTUS.)
const PAINTED_TILE := 311       # 311-316: red, gold, green, blue, violet, white
const SAND_SLAB := 317
const TOP_SAND_SLAB := 318
const SAND_STAIRS := 319        # 319-322
const SAND_COLUMN := 323
const PALM_SAPLING := 324
const FOUNTAIN := 326
const LYING_PALM := 327         # 327-328
## 329-338: Underhaven's (TerrainGenerator.DEEP_STONE and on; S28-1).
## 339-346: its other countries' (TerrainGenerator.RING_CRYSTAL and on; S28-2).
## 347-351: the lampwrights' (TerrainGenerator.DEEP_BRICKS and on; S28-3).
## S28-5: from Underhaven, for home: young giant mushrooms to plant, windows of crystal, a lantern of moonsilver, and seats and a table made of mushrooms.
const YOUNG_SHROOM := 352       # 352-354: blue, violet, amber
const CRYSTAL_PANE := 355
const ROSE_PANE := 356
const MOON_LANTERN := 357
const TOADSTOOL := 358          # 358-361
const SHROOM_TABLE := 362
const LAST_ID := 362
## Every slab and stair -> the block it is cut from (its texture).
const SLABS := {PLANK_SLAB: PLANKS, STONE_SLAB: STONE_BRICKS, SEA_SLAB: TerrainGenerator.SEA_STONE,
	CITY_SLAB: TerrainGenerator.CITY_STONE, MOSSY_CITY_SLAB: TerrainGenerator.MOSSY_CITY_STONE, FROST_SLAB: FROST_BRICKS, SAND_SLAB: TerrainGenerator.SAND_BRICKS}
## S9-7: slab -> the same slab in the upper half of its cell.
const TOP_SLABS := {PLANK_SLAB: TOP_PLANK_SLAB, STONE_SLAB: 235, SEA_SLAB: 236, CITY_SLAB: 237, MOSSY_CITY_SLAB: 238, FROST_SLAB: TOP_FROST_SLAB, SAND_SLAB: TOP_SAND_SLAB}
const STAIRS := {PLANK_STAIRS: PLANKS, STONE_STAIRS: STONE_BRICKS, SEA_STAIRS: TerrainGenerator.SEA_STONE,
	CITY_STAIRS: TerrainGenerator.CITY_STONE, MOSSY_CITY_STAIRS: TerrainGenerator.MOSSY_CITY_STONE, FROST_STAIRS: FROST_BRICKS, SAND_STAIRS: TerrainGenerator.SAND_BRICKS}
## The four ways a block can face, in the order of each run of ids above.
# (Not const: terrain threads read it at once, see Ruins.AROUND.)
static var DIRS: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
## The first id of every run -> how many ids it has.
const RUNS := {PLANK_STAIRS: 4, STONE_STAIRS: 4, LADDER: 4, FENCE: 2, GATE: 2, GATE_OPEN: 2, DOOR: 4,
	DOOR_TOP: 4, DOOR_OPEN: 4, DOOR_OPEN_TOP: 4, DOOR_MIRRORED: 4, DOOR_MIRRORED_TOP: 4,
	DOOR_MIRRORED_OPEN: 4, DOOR_MIRRORED_OPEN_TOP: 4, TerrainGenerator.DRIFTWOOD: 2, TerrainGenerator.VINES: 4, TerrainGenerator.FALLEN_LOG: 2,
	TerrainGenerator.FLOWERING_VINES: 4, SEA_STAIRS: 4, CITY_STAIRS: 4, MOSSY_CITY_STAIRS: 4, FROST_STAIRS: 4, SAND_STAIRS: 4, WINCH: 2, CHEST: 4, CHEST_LEFT: 4, CHEST_RIGHT: 4,
	CHAIR: 4, ARMCHAIR: 4, BOOKSHELF: 4, SIGN: 4, WALL_SIGN: 4, TAPE_PLAYER: 4, GATE_SWUNG: 8, LYING_LOG: 2, LYING_BIRCH: 2, LYING_PINE: 2, LYING_ELDER: 2, LYING_PALM: 2, TOADSTOOL: 4,
	FestiveShapes.TREE: 8, FestiveShapes.WREATH: 4, FestiveShapes.GARLAND: 4, FestiveShapes.STRING_LIGHTS: 4, FestiveShapes.STOCKING: 4}
## How thick a door is.
const DOOR_THICKNESS := 0.125
## How thick a ladder is.
const LADDER_THICKNESS := 0.1
## Sapling block -> the tree kind it grows into (SaplingGrower).
const SAPLING_KINDS := {SAPLING: "oak", BIRCH_SAPLING: "birch", PINE_SAPLING: "pine", ELDER_SAPLING: "elder", PALM_SAPLING: "palm",
	352: "shroom_blue", 353: "shroom_violet", 354: "shroom_amber"}

## Average colour (sRGB) per block id, in id order: used for particles and anything that needs one
## colour for a block. Index 0 (air) has no mesh.
const COLORS := {
	TerrainGenerator.GRASS: Color(0.36, 0.62, 0.28),
	TerrainGenerator.DIRT: Color(0.47, 0.33, 0.21),
	TerrainGenerator.STONE: Color(0.5, 0.5, 0.52),
	PLANKS: Color(0.72, 0.55, 0.33),
	GLASS: Color(0.75, 0.9, 0.95, 0.35),
	TerrainGenerator.LOG: Color(0.42, 0.31, 0.19),
	TerrainGenerator.LEAVES: Color(0.24, 0.46, 0.2),
	SAND: Color(0.84, 0.77, 0.56),
	TerrainGenerator.FLOWER: Color(0.9, 0.8, 0.4),
	WORKBENCH: Color(0.6, 0.45, 0.27),
	SAPLING: Color(0.32, 0.55, 0.25),
	STONE_BRICKS: Color(0.54, 0.52, 0.48),
	LANTERN: Color(0.95, 0.75, 0.4),
	CAT_BED: Color(0.7, 0.5, 0.35),
	TerrainGenerator.BIRCH_LOG: Color(0.86, 0.84, 0.78),
	TerrainGenerator.BIRCH_LEAVES: Color(0.45, 0.62, 0.27),
	TerrainGenerator.PINE_LOG: Color(0.42, 0.27, 0.18),
	TerrainGenerator.PINE_NEEDLES: Color(0.16, 0.34, 0.24),
	TerrainGenerator.ELDER_LOG: Color(0.33, 0.31, 0.25),
	TerrainGenerator.ELDER_LEAVES: Color(0.17, 0.38, 0.2),
	TerrainGenerator.MOSS: Color(0.27, 0.45, 0.2),
	TerrainGenerator.FERN: Color(0.3, 0.52, 0.24),
	TerrainGenerator.GLOWCAP: Color(0.75, 0.9, 0.85),
	BIRCH_SAPLING: Color(0.45, 0.62, 0.27),
	PINE_SAPLING: Color(0.18, 0.38, 0.26),
	ELDER_SAPLING: Color(0.2, 0.42, 0.22),
	BED: Color(0.55, 0.62, 0.78),
	BED_HEAD: Color(0.85, 0.83, 0.78),
	SUNRISE_LANTERN: Color(0.98, 0.62, 0.55),
	PLANK_SLAB: Color(0.72, 0.55, 0.33),
	STONE_SLAB: Color(0.54, 0.52, 0.48),
	32: Color(0.72, 0.55, 0.33), 33: Color(0.72, 0.55, 0.33), 34: Color(0.72, 0.55, 0.33), 35: Color(0.72, 0.55, 0.33),
	36: Color(0.54, 0.52, 0.48), 37: Color(0.54, 0.52, 0.48), 38: Color(0.54, 0.52, 0.48), 39: Color(0.54, 0.52, 0.48),
	40: Color(0.6, 0.44, 0.26), 41: Color(0.6, 0.44, 0.26), 42: Color(0.6, 0.44, 0.26), 43: Color(0.6, 0.44, 0.26),
	TORCH: Color(1.0, 0.78, 0.4),
	45: Color(0.68, 0.52, 0.31), 46: Color(0.68, 0.52, 0.31),
	47: Color(0.68, 0.52, 0.31), 48: Color(0.68, 0.52, 0.31), 49: Color(0.68, 0.52, 0.31), 50: Color(0.68, 0.52, 0.31),
	51: Color(0.62, 0.45, 0.27), 52: Color(0.62, 0.45, 0.27), 53: Color(0.62, 0.45, 0.27), 54: Color(0.62, 0.45, 0.27),
	55: Color(0.62, 0.45, 0.27), 56: Color(0.62, 0.45, 0.27), 57: Color(0.62, 0.45, 0.27), 58: Color(0.62, 0.45, 0.27),
	59: Color(0.62, 0.45, 0.27), 60: Color(0.62, 0.45, 0.27), 61: Color(0.62, 0.45, 0.27), 62: Color(0.62, 0.45, 0.27),
	63: Color(0.62, 0.45, 0.27), 64: Color(0.62, 0.45, 0.27), 65: Color(0.62, 0.45, 0.27), 66: Color(0.62, 0.45, 0.27),
	67: Color(0.62, 0.45, 0.27), 68: Color(0.62, 0.45, 0.27), 69: Color(0.62, 0.45, 0.27), 70: Color(0.62, 0.45, 0.27),
	71: Color(0.62, 0.45, 0.27), 72: Color(0.62, 0.45, 0.27), 73: Color(0.62, 0.45, 0.27), 74: Color(0.62, 0.45, 0.27),
	75: Color(0.62, 0.45, 0.27), 76: Color(0.62, 0.45, 0.27), 77: Color(0.62, 0.45, 0.27), 78: Color(0.62, 0.45, 0.27),
	79: Color(0.62, 0.45, 0.27), 80: Color(0.62, 0.45, 0.27), 81: Color(0.62, 0.45, 0.27), 82: Color(0.62, 0.45, 0.27),
	TerrainGenerator.WATER: Color(0.22, 0.45, 0.62),
	KILN: Color(0.55, 0.5, 0.48),
	TerrainGenerator.SNOW: Color(0.93, 0.95, 0.98),
	TerrainGenerator.SKYSTONE: Color(0.6, 0.74, 0.88),
	TerrainGenerator.WATERFALL: Color(0.55, 0.72, 0.85),
	TerrainGenerator.PATH: Color(0.6, 0.47, 0.32),
	TerrainGenerator.ROAD: Color(0.58, 0.56, 0.52),
	TerrainGenerator.SILVER_LEAVES: Color(0.7, 0.78, 0.74),
	FLOWING_WATER: Color(0.24, 0.48, 0.66),
	TerrainGenerator.SEA_STONE: Color(0.46, 0.475, 0.48),
	TerrainGenerator.SHELL_SAND: Color(0.86, 0.79, 0.62),
	TerrainGenerator.BEACH_GRASS: Color(0.62, 0.66, 0.38),
	95: Color(0.68, 0.63, 0.56), 96: Color(0.68, 0.63, 0.56),
	TerrainGenerator.SEA_GLASS: Color(0.5, 0.82, 0.72),
	TerrainGenerator.SURF: Color(0.8, 0.9, 0.94),
	TerrainGenerator.CITY_STONE: Color(0.63, 0.6, 0.53),
	TerrainGenerator.MOSSY_CITY_STONE: Color(0.5, 0.55, 0.39),
	TerrainGenerator.CARVED_STONE: Color(0.68, 0.65, 0.57),
	102: Color(0.27, 0.45, 0.2), 103: Color(0.27, 0.45, 0.2), 104: Color(0.27, 0.45, 0.2), 105: Color(0.27, 0.45, 0.2),
	TerrainGenerator.TALL_GRASS: Color(0.4, 0.64, 0.3),
	TerrainGenerator.REEDS: Color(0.5, 0.6, 0.32),
	TerrainGenerator.BUSH: Color(0.26, 0.48, 0.22),
	109: Color(0.38, 0.34, 0.22), 110: Color(0.38, 0.34, 0.22),
	111: Color(0.5, 0.45, 0.4), 112: Color(0.5, 0.45, 0.4), 113: Color(0.5, 0.45, 0.4), 114: Color(0.5, 0.45, 0.4),
	TerrainGenerator.BERRY_BUSH: Color(0.26, 0.48, 0.22),
	TerrainGenerator.RIPE_BERRY_BUSH: Color(0.45, 0.38, 0.24),
	TerrainGenerator.WATER_LILY: Color(0.3, 0.56, 0.3),
	SEA_SLAB: Color(0.46, 0.475, 0.48), CITY_SLAB: Color(0.63, 0.6, 0.53), MOSSY_CITY_SLAB: Color(0.5, 0.55, 0.39),
	121: Color(0.46, 0.475, 0.48), 122: Color(0.46, 0.475, 0.48), 123: Color(0.46, 0.475, 0.48), 124: Color(0.46, 0.475, 0.48),
	125: Color(0.63, 0.6, 0.53), 126: Color(0.63, 0.6, 0.53), 127: Color(0.63, 0.6, 0.53), 128: Color(0.63, 0.6, 0.53),
	129: Color(0.5, 0.55, 0.39), 130: Color(0.5, 0.55, 0.39), 131: Color(0.5, 0.55, 0.39), 132: Color(0.5, 0.55, 0.39),
	133: Color(0.66, 0.47, 0.27), 134: Color(0.66, 0.47, 0.27), 135: Color(0.66, 0.47, 0.27), 136: Color(0.66, 0.47, 0.27),
	PET_BOWL: Color(0.36, 0.55, 0.72), PET_BOWL_FULL: Color(0.36, 0.55, 0.72),
	139: Color(0.72, 0.55, 0.34), 140: Color(0.72, 0.55, 0.34), 141: Color(0.72, 0.55, 0.34), 142: Color(0.72, 0.55, 0.34),
	143: Color(0.33, 0.5, 0.46), 144: Color(0.33, 0.5, 0.46), 145: Color(0.33, 0.5, 0.46), 146: Color(0.33, 0.5, 0.46),
	TABLE: Color(0.72, 0.55, 0.34),
	148: Color(0.6, 0.42, 0.26), 149: Color(0.6, 0.42, 0.26), 150: Color(0.6, 0.42, 0.26), 151: Color(0.6, 0.42, 0.26),
	RUG_RED: Color(0.7, 0.26, 0.24), RUG_VIOLET: Color(0.52, 0.4, 0.68), RUG_GREEN: Color(0.36, 0.54, 0.32),
	SKYSTONE_LAMP: Color(0.66, 0.82, 0.9),
	156: Color(0.76, 0.6, 0.38), 157: Color(0.76, 0.6, 0.38), 158: Color(0.76, 0.6, 0.38), 159: Color(0.76, 0.6, 0.38),
	160: Color(0.76, 0.6, 0.38), 161: Color(0.76, 0.6, 0.38), 162: Color(0.76, 0.6, 0.38), 163: Color(0.76, 0.6, 0.38),
	PET_BED: Color(0.36, 0.5, 0.72),
	165: Color(0.62, 0.45, 0.27), 166: Color(0.62, 0.45, 0.27), 167: Color(0.62, 0.45, 0.27), 168: Color(0.62, 0.45, 0.27),
	169: Color(0.62, 0.45, 0.27), 170: Color(0.62, 0.45, 0.27), 171: Color(0.62, 0.45, 0.27), 172: Color(0.62, 0.45, 0.27),
	173: Color(0.15, 0.4, 0.22), 174: Color(0.15, 0.4, 0.22), 175: Color(0.15, 0.4, 0.22), 176: Color(0.15, 0.4, 0.22),
	177: Color(0.15, 0.4, 0.22), 178: Color(0.15, 0.4, 0.22), 179: Color(0.15, 0.4, 0.22), 180: Color(0.15, 0.4, 0.22),
	181: Color(0.17, 0.42, 0.23), 182: Color(0.17, 0.42, 0.23), 183: Color(0.17, 0.42, 0.23), 184: Color(0.17, 0.42, 0.23),
	185: Color(0.17, 0.42, 0.23), 186: Color(0.17, 0.42, 0.23), 187: Color(0.17, 0.42, 0.23), 188: Color(0.17, 0.42, 0.23),
	189: Color(0.95, 0.8, 0.45), 190: Color(0.95, 0.8, 0.45), 191: Color(0.95, 0.8, 0.45), 192: Color(0.95, 0.8, 0.45),
	193: Color(0.78, 0.14, 0.15), 194: Color(0.78, 0.14, 0.15), 195: Color(0.78, 0.14, 0.15), 196: Color(0.78, 0.14, 0.15),
	197: Color(0.78, 0.14, 0.15), 198: Color(0.95, 0.96, 0.99), 199: Color(0.78, 0.14, 0.15), 200: Color(0.2, 0.46, 0.25),
	201: Color(0.2, 0.42, 0.78), 202: Color(0.95, 0.75, 0.27),
	HEARTH: Color(0.52, 0.47, 0.43),
	204: Color(0.66, 0.24, 0.22), 205: Color(0.66, 0.24, 0.22), 206: Color(0.66, 0.24, 0.22), 207: Color(0.66, 0.24, 0.22),
	WAYSTONE: Color(0.44, 0.47, 0.52),
	209: Color(0.42, 0.31, 0.19), 210: Color(0.42, 0.31, 0.19), 211: Color(0.86, 0.84, 0.78), 212: Color(0.86, 0.84, 0.78),
	213: Color(0.42, 0.27, 0.18), 214: Color(0.42, 0.27, 0.18), 215: Color(0.33, 0.31, 0.25), 216: Color(0.33, 0.31, 0.25),
	TerrainGenerator.COAL_ORE: Color(0.36, 0.36, 0.36), TerrainGenerator.IRON_ORE: Color(0.6, 0.51, 0.45),
	TerrainGenerator.CLOUDBELL: Color(0.8, 0.86, 1.0),
	Farming.FARMLAND: Color(0.5, 0.36, 0.23), Farming.FARMLAND_WET: Color(0.31, 0.21, 0.13),
	222: Color(0.45, 0.68, 0.3), 223: Color(0.45, 0.68, 0.3), 224: Color(0.6, 0.7, 0.32), 225: Color(0.88, 0.72, 0.32),
	226: Color(0.36, 0.62, 0.28), 227: Color(0.36, 0.62, 0.28), 228: Color(0.36, 0.62, 0.28), 229: Color(0.9, 0.5, 0.2),
	230: Color(0.32, 0.56, 0.27), 231: Color(0.32, 0.56, 0.27), 232: Color(0.32, 0.56, 0.27), 233: Color(0.4, 0.62, 0.3),
	TOP_PLANK_SLAB: Color(0.72, 0.55, 0.33), 235: Color(0.54, 0.52, 0.48), 236: Color(0.46, 0.475, 0.48), 237: Color(0.63, 0.6, 0.53), 238: Color(0.5, 0.55, 0.39),
	239: Color(0.95, 0.96, 0.99), 240: Color(0.95, 0.96, 0.99), 241: Color(0.95, 0.96, 0.99), 242: Color(0.95, 0.96, 0.99),
	243: Color(0.95, 0.96, 0.99), 244: Color(0.95, 0.96, 0.99), 245: Color(0.95, 0.96, 0.99), 246: Color(0.95, 0.96, 0.99),
	247: Color(0.2, 0.85, 0.35), 248: Color(0.95, 0.96, 0.99),
	249: Color(0.62, 0.45, 0.27), 250: Color(0.62, 0.45, 0.27), 251: Color(0.62, 0.45, 0.27), 252: Color(0.62, 0.45, 0.27),
	253: Color(0.62, 0.45, 0.27), 254: Color(0.62, 0.45, 0.27), 255: Color(0.62, 0.45, 0.27), 256: Color(0.62, 0.45, 0.27),
	TerrainGenerator.GLIMMER_TURF: Color(0.44, 0.62, 0.56), TerrainGenerator.SPIRESTONE: Color(0.55, 0.53, 0.62),
	TerrainGenerator.LIGHT_CRYSTAL: Color(1.0, 0.88, 0.6), TerrainGenerator.DARK_CRYSTAL: Color(0.28, 0.2, 0.4),
	TerrainGenerator.LIGHT_SHARDS: Color(1.0, 0.9, 0.64), TerrainGenerator.DARK_SHARDS: Color(0.3, 0.22, 0.42),
	TerrainGenerator.LIGHT_VEIN: Color(0.8, 0.72, 0.6), TerrainGenerator.DULL_VEIN: Color(0.42, 0.38, 0.52),
	TerrainGenerator.HEARTSTONE: Color(0.36, 0.3, 0.48), TerrainGenerator.HEARTSTONE_LIT: Color(1.0, 0.88, 0.6),
	TerrainGenerator.CRYSTAL_LAMP: Color(1.0, 0.88, 0.6), TerrainGenerator.SPIRE_BRICKS: Color(0.62, 0.6, 0.69),
	PET_POST: Color(0.72, 0.55, 0.33), WIND_CHIMES: Color(0.72, 0.84, 0.9), WEATHER_VANE: Color(0.78, 0.6, 0.3),
	WIND_TOWER: Color(0.62, 0.6, 0.56), LIGHT_DOOR: Color(0.98, 0.86, 0.6), LIGHT_DOOR_OPEN: Color(0.98, 0.86, 0.6), LIGHT_LIFT: Color(0.8, 0.72, 0.6), LIGHT_LIFT_ON: Color(1.0, 0.88, 0.58),
	TerrainGenerator.CORAL_RED: Color(0.88, 0.42, 0.4), TerrainGenerator.CORAL_GOLD: Color(0.93, 0.72, 0.36), TerrainGenerator.CORAL_VIOLET: Color(0.62, 0.45, 0.78),
	TerrainGenerator.PEARL_BRICKS: Color(0.84, 0.86, 0.86), TerrainGenerator.TIDE_GLASS: Color(0.72, 0.93, 0.92, 0.35), TerrainGenerator.BRASS: Color(0.72, 0.56, 0.3),
	TerrainGenerator.PEARL_LAMP: Color(0.9, 1.0, 0.94),
	AQUARIUM: Color(0.6, 0.85, 0.95, 0.4), HARBOUR_BELL: Color(0.78, 0.6, 0.3), AIR_STONE: Color(0.72, 0.86, 0.86),
	TerrainGenerator.BLUE_ICE: Color(0.62, 0.8, 0.92), TerrainGenerator.GLASS_ICE: Color(0.2, 0.36, 0.5), TerrainGenerator.FROST_STONE: Color(0.45, 0.48, 0.54),
	TerrainGenerator.ICE_RING: Color(0.45, 0.48, 0.54), TerrainGenerator.SOFT_SNOW: Color(0.95, 0.97, 1.0),
	BEACON_LAMP: Color(1.0, 0.86, 0.56), 293: Color(0.62, 0.45, 0.27), 294: Color(0.62, 0.45, 0.27), FROST_BRICKS: Color(0.5, 0.55, 0.64),
	FROST_SLAB: Color(0.5, 0.55, 0.64), TOP_FROST_SLAB: Color(0.5, 0.55, 0.64),
	298: Color(0.5, 0.55, 0.64), 299: Color(0.5, 0.55, 0.64), 300: Color(0.5, 0.55, 0.64), 301: Color(0.5, 0.55, 0.64),
	TerrainGenerator.SANDSTONE: Color(0.83, 0.68, 0.44), TerrainGenerator.SAND_BRICKS: Color(0.86, 0.72, 0.49), TerrainGenerator.CARVED_SAND: Color(0.88, 0.74, 0.5),
	TerrainGenerator.SUN_TILE: Color(0.2, 0.5, 0.62), TerrainGenerator.PALM_LOG: Color(0.6, 0.46, 0.3), TerrainGenerator.PALM_LEAVES: Color(0.4, 0.6, 0.26),
	TerrainGenerator.CACTUS: Color(0.34, 0.56, 0.32), TerrainGenerator.DRY_BUSH: Color(0.62, 0.48, 0.28), TerrainGenerator.SUN_LAMP: Color(1.0, 0.8, 0.45),
	311: Color(0.74, 0.3, 0.24), 312: Color(0.88, 0.66, 0.26), 313: Color(0.3, 0.55, 0.38), 314: Color(0.2, 0.44, 0.66), 315: Color(0.5, 0.36, 0.62), 316: Color(0.9, 0.87, 0.78),
	SAND_SLAB: Color(0.86, 0.72, 0.49), TOP_SAND_SLAB: Color(0.86, 0.72, 0.49), 319: Color(0.86, 0.72, 0.49), 320: Color(0.86, 0.72, 0.49), 321: Color(0.86, 0.72, 0.49),
	322: Color(0.86, 0.72, 0.49), SAND_COLUMN: Color(0.88, 0.74, 0.5), PALM_SAPLING: Color(0.4, 0.6, 0.26), TerrainGenerator.FRUIT_CACTUS: Color(0.34, 0.56, 0.32),
	FOUNTAIN: Color(0.88, 0.74, 0.5), 327: Color(0.6, 0.46, 0.3), 328: Color(0.6, 0.46, 0.3),
	TerrainGenerator.DEEP_STONE: Color(0.3, 0.31, 0.38), TerrainGenerator.DARK_LOAM: Color(0.25, 0.2, 0.22), TerrainGenerator.PALE_CRUST: Color(0.55, 0.72, 0.68),
	TerrainGenerator.SHROOM_STEM: Color(0.78, 0.74, 0.68), TerrainGenerator.CAP_BLUE: Color(0.25, 0.5, 0.72), TerrainGenerator.CAP_VIOLET: Color(0.5, 0.32, 0.66),
	TerrainGenerator.CAP_AMBER: Color(0.78, 0.48, 0.24), TerrainGenerator.GILLS: Color(0.7, 0.92, 0.88), TerrainGenerator.THREADCAP: Color(0.66, 0.9, 0.95),
	TerrainGenerator.LIGHT_THREAD: Color(0.6, 0.85, 1.0),
	TerrainGenerator.RING_CRYSTAL: Color(0.46, 0.76, 0.96), TerrainGenerator.ROSE_CRYSTAL: Color(0.94, 0.56, 0.78), TerrainGenerator.EMBER_ROCK: Color(0.34, 0.2, 0.18),
	TerrainGenerator.ASH: Color(0.36, 0.33, 0.34), TerrainGenerator.EMBER_FLOW: Color(1.0, 0.5, 0.14), TerrainGenerator.MOONSILVER_ORE: Color(0.72, 0.8, 0.92),
	TerrainGenerator.SUNSTONE_ORE: Color(1.0, 0.72, 0.3), TerrainGenerator.CRACKED_CRUST: Color(0.48, 0.58, 0.56),
	TerrainGenerator.DEEP_BRICKS: Color(0.36, 0.38, 0.47), TerrainGenerator.CARVED_DEEP: Color(0.42, 0.44, 0.54), TerrainGenerator.DEEP_LAMP: Color(0.26, 0.27, 0.34),
	TerrainGenerator.DEEP_LAMP_LIT: Color(1.0, 0.86, 0.56), TerrainGenerator.DEEP_DOOR: Color(0.42, 0.44, 0.54),
	352: Color(0.3, 0.62, 0.82), 353: Color(0.62, 0.4, 0.8), 354: Color(0.86, 0.56, 0.28), CRYSTAL_PANE: Color(0.5, 0.78, 0.96, 0.4), ROSE_PANE: Color(0.94, 0.6, 0.8, 0.4),
	MOON_LANTERN: Color(0.78, 0.88, 1.0), 358: Color(0.78, 0.26, 0.22), 359: Color(0.78, 0.26, 0.22), 360: Color(0.78, 0.26, 0.22), 361: Color(0.78, 0.26, 0.22), SHROOM_TABLE: Color(0.78, 0.26, 0.22),
}
## Blocks drawn see-through. They do not hide the faces of neighbouring blocks.
const TRANSPARENT := [GLASS, TerrainGenerator.TIDE_GLASS, AQUARIUM, CRYSTAL_PANE, ROSE_PANE]
## Small plants drawn as two crossed pictures. You walk through them; you can still break them.
const PLANTS := [TerrainGenerator.FLOWER, SAPLING, TerrainGenerator.FERN, TerrainGenerator.GLOWCAP,
	BIRCH_SAPLING, PINE_SAPLING, ELDER_SAPLING, TerrainGenerator.BEACH_GRASS, TerrainGenerator.TALL_GRASS, TerrainGenerator.REEDS,
	TerrainGenerator.BUSH, TerrainGenerator.BERRY_BUSH, TerrainGenerator.RIPE_BERRY_BUSH, TerrainGenerator.WATER_LILY, TerrainGenerator.CLOUDBELL,
	222, 223, 224, 225, 226, 227, 228, 229, 230, 231, 232, 233, TerrainGenerator.LIGHT_SHARDS, TerrainGenerator.DARK_SHARDS,
	TerrainGenerator.DRY_BUSH, PALM_SAPLING, TerrainGenerator.THREADCAP, TerrainGenerator.LIGHT_THREAD, 352, 353, 354]
## Plants that glow softly (drawn with the GLOW material: bright pixels give off light).
const GLOWING := [TerrainGenerator.GLOWCAP, TerrainGenerator.CLOUDBELL, TerrainGenerator.LIGHT_SHARDS, TerrainGenerator.THREADCAP, TerrainGenerator.LIGHT_THREAD, 352, 353, 354]
## Full cubes that do (S22-1; the hearth's fire shows at night, and melts the snow on it).
const GLOWING_CUBES := [HEARTH, TerrainGenerator.LIGHT_CRYSTAL, TerrainGenerator.LIGHT_VEIN, TerrainGenerator.HEARTSTONE_LIT,
	TerrainGenerator.PALE_CRUST, TerrainGenerator.CAP_BLUE, TerrainGenerator.CAP_VIOLET, TerrainGenerator.CAP_AMBER, TerrainGenerator.GILLS,
	TerrainGenerator.RING_CRYSTAL, TerrainGenerator.ROSE_CRYSTAL, TerrainGenerator.EMBER_FLOW, TerrainGenerator.MOONSILVER_ORE, TerrainGenerator.SUNSTONE_ORE, TerrainGenerator.DEEP_LAMP_LIT]
## Lanterns glow by their texture too (S4-12): their bright panes give off light, so a lantern too far
## away for one of BlockLights' real lights still shows at night.
const GLOWING_SMALL := [LANTERN, SUNRISE_LANTERN, TerrainGenerator.CRYSTAL_LAMP, TerrainGenerator.PEARL_LAMP, TerrainGenerator.SUN_LAMP, TerrainGenerator.DEEP_DOOR, MOON_LANTERN]
## Blocks smaller than their cell: id -> the box they fill (also their collision box).
const SMALL := {
	LANTERN: AABB(Vector3(0.28, 0.0, 0.28), Vector3(0.44, 0.62, 0.44)),
	CAT_BED: AABB(Vector3(0.06, 0.0, 0.06), Vector3(0.88, 0.3, 0.88)),
	BED: AABB(Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.5, 1.0)),
	BED_HEAD: AABB(Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.5, 1.0)),
	SUNRISE_LANTERN: AABB(Vector3(0.28, 0.0, 0.28), Vector3(0.44, 0.62, 0.44)),
	PET_BOWL: AABB(Vector3(0.25, 0.0, 0.25), Vector3(0.5, 0.18, 0.5)),
	PET_BOWL_FULL: AABB(Vector3(0.25, 0.0, 0.25), Vector3(0.5, 0.18, 0.5)),
	RUG_RED: AABB(Vector3.ZERO, Vector3(1.0, 0.04, 1.0)),
	RUG_VIOLET: AABB(Vector3.ZERO, Vector3(1.0, 0.04, 1.0)),
	RUG_GREEN: AABB(Vector3.ZERO, Vector3(1.0, 0.04, 1.0)),
	PET_BED: AABB(Vector3.ZERO, Vector3(1.0, 0.3, 1.0)),
	TerrainGenerator.SEA_GLASS: AABB(Vector3(0.3, 0.0, 0.34), Vector3(0.4, 0.22, 0.32)),
	TerrainGenerator.CRYSTAL_LAMP: AABB(Vector3(0.3, 0.0, 0.3), Vector3(0.4, 0.8, 0.4)),
	TerrainGenerator.PEARL_LAMP: AABB(Vector3(0.26, 0.0, 0.26), Vector3(0.48, 0.56, 0.48)),
	TerrainGenerator.SUN_LAMP: AABB(Vector3(0.27, 0.0, 0.27), Vector3(0.46, 0.6, 0.46)),
	TerrainGenerator.DEEP_DOOR: AABB(Vector3.ZERO, Vector3(1.0, 0.2, 1.0)),
	MOON_LANTERN: AABB(Vector3(0.28, 0.0, 0.28), Vector3(0.44, 0.66, 0.44)),
	TerrainGenerator.CACTUS: AABB(Vector3(0.12, 0.0, 0.12), Vector3(0.76, 1.0, 0.76)),
}
## Blocks a plant can be placed on.
const SOIL := [TerrainGenerator.GRASS, TerrainGenerator.DIRT, TerrainGenerator.MOSS, TerrainGenerator.GLIMMER_TURF, TerrainGenerator.DARK_LOAM]
## Mushrooms grow on these too (S28-1).
const SHROOM_GROUND := [TerrainGenerator.PALE_CRUST, TerrainGenerator.DEEP_STONE, TerrainGenerator.STONE]
## Crystal shards stand on these too (S22-1).
const CRYSTAL_GROUND := [TerrainGenerator.SPIRESTONE, TerrainGenerator.LIGHT_VEIN, TerrainGenerator.DULL_VEIN]
## Beach grass and reeds grow on these too (S5-3, S5-5).
const BEACH := [SAND, TerrainGenerator.SHELL_SAND]
const SHADER_PATH := "res://scripts/systems/building/block.gdshader"

## Material kinds for material().
## PLANT and VINE are CUTOUT that moves in the wind (S7-15). Leaves are OPAQUE like any cube, and only their picture ripples.
enum Kind { OPAQUE, GLASS, CUTOUT, GLOW, WATER, SURF, PLANT, VINE }


## Every block id the library can draw, air included. Use it as WorldEditLog.allowed_block_ids so
## nobody can place an id the mesher has no model for.
static func block_ids() -> Array:
	var ids := [TerrainGenerator.AIR]
	ids.append_array(COLORS.keys())
	return ids


## True if plant `plant` can stand on block `ground`.
static func can_grow(plant: int, ground: int) -> bool:
	if plant == TerrainGenerator.WATER_LILY:
		return is_water(ground)
	if Farming.is_crop(plant):
		return Farming.is_farmland(ground)
	return ground in SOIL or (plant in [TerrainGenerator.BEACH_GRASS, TerrainGenerator.REEDS, TerrainGenerator.DRY_BUSH, PALM_SAPLING] and ground in BEACH) \
		or (plant in [TerrainGenerator.LIGHT_SHARDS, TerrainGenerator.DARK_SHARDS] and ground in CRYSTAL_GROUND) \
		or (plant in [TerrainGenerator.GLOWCAP, TerrainGenerator.THREADCAP, 352, 353, 354] and ground in SHROOM_GROUND) or plant == TerrainGenerator.LIGHT_THREAD  # (that hangs: BuildingController)


## S9-7: true for a slab in the upper half of its cell.
static func is_top_slab(id: int) -> bool:
	return id >= TOP_PLANK_SLAB and id < TOP_PLANK_SLAB + 5 or id in [TOP_FROST_SLAB, TOP_SAND_SLAB]


## The first id of the run `id` belongs to (RUNS), or `id` itself if it is in none.
static func run_start(id: int) -> int:
	for start: int in RUNS:
		if id >= start and id < start + int(RUNS[start]):
			return start
	return id


## Which way (an index into DIRS, or an axis 0/1 for fences and gates) block `id` faces; 0 if it
## faces no way.
static func way_of(id: int) -> int:
	return id - run_start(id)


## S6-21: what block `id` becomes when a builder's hammer turns it a quarter round, or -1 if it does not turn. (What hangs on a
## wall stays as it hangs.)
static func turned(id: int) -> int:
	var start := run_start(id)
	if not (STAIRS.has(start) or start in [FENCE, GATE, WINCH, CHEST, TAPE_PLAYER, CHAIR, ARMCHAIR, TOADSTOOL, BOOKSHELF, SIGN, TerrainGenerator.DRIFTWOOD, TerrainGenerator.FALLEN_LOG,
			DOOR, DOOR_TOP, DOOR_OPEN, DOOR_OPEN_TOP, DOOR_MIRRORED, DOOR_MIRRORED_TOP, DOOR_MIRRORED_OPEN, DOOR_MIRRORED_OPEN_TOP]):
		return -1
	if int(RUNS[start]) == 2:
		return start + 1 - way_of(id)
	var d: Vector3i = DIRS[way_of(id)]
	return start + DIRS.find(Vector3i(-d.z, 0, d.x))


## S11-2: the full block that slab `id` makes with the slab `there` in the other half of the same cell (it takes the same kind),
## or -1. It breaks back into that block, which is what two slabs are made from.
static func joined(there: int, id: int) -> int:
	if there == id or not (SLABS.has(id) or is_top_slab(id)) or not (SLABS.has(there) or is_top_slab(there)):
		return -1
	return int(SLABS[item_block(id)]) if item_block(id) == item_block(there) else -1


## The block whose item breaking `id` gives back: every way a stair, ladder, fence, gate or door
## faces, open or shut, is the same item. -1: nothing (a door's upper half; the lower half gives it).
static func item_block(id: int) -> int:
	if id == TerrainGenerator.RIPE_BERRY_BUSH:
		return TerrainGenerator.BERRY_BUSH  # (its berries come too: BuildingController)
	if id == TerrainGenerator.FRUIT_CACTUS:
		return TerrainGenerator.CACTUS  # (and its fruit)
	if id == PET_BOWL_FULL:
		return PET_BOWL
	if id in [LIGHT_DOOR_OPEN, LIGHT_LIFT_ON]:
		return id - 1
	if id in [TerrainGenerator.LIGHT_VEIN, TerrainGenerator.DULL_VEIN]:
		return TerrainGenerator.SPIRESTONE
	if id in [TerrainGenerator.DARK_CRYSTAL, TerrainGenerator.DARK_SHARDS, TerrainGenerator.HEARTSTONE, TerrainGenerator.HEARTSTONE_LIT]:
		return -1
	if Farming.is_farmland(id):
		return TerrainGenerator.DIRT
	if Farming.is_crop(id):
		return Farming.seed_of(id)  # (and what a ripe one bears: BuildingController)
	if is_top_slab(id):
		return TOP_SLABS.find_key(id)
	if FestiveShapes.is_snowman(id):
		return FestiveShapes.SNOWMAN
	var start := run_start(id)
	if start in [DOOR_TOP, DOOR_OPEN_TOP, DOOR_MIRRORED_TOP, DOOR_MIRRORED_OPEN_TOP]:
		return -1
	if start in [DOOR_OPEN, DOOR_MIRRORED, DOOR_MIRRORED_OPEN]:
		return DOOR
	if start == GATE_OPEN or start == GATE_SWUNG:
		return GATE
	if start == WALL_SIGN:
		return SIGN
	if is_chest(start):
		return CHEST
	if is_lying(start):
		return LYING.find_key(start)
	return start


## The block to place for an item whose block is `block`, by a player looking along `dir` (one of
## DIRS): stairs rise and doors and ladders sit on the side away from the player; fences and gates
## run across their view. Other blocks are placed as they are.
static func placed(block: int, dir: Vector3i) -> int:
	var i := maxi(DIRS.find(dir), 0)
	if STAIRS.has(block):
		return block + i
	match block:
		LADDER, DOOR, CHEST, TAPE_PLAYER, CHAIR, ARMCHAIR, TOADSTOOL, BOOKSHELF, SIGN, FestiveShapes.WREATH, FestiveShapes.GARLAND, FestiveShapes.STRING_LIGHTS, FestiveShapes.STOCKING, TerrainGenerator.VINES, TerrainGenerator.FLOWERING_VINES:
			return block + i
		TerrainGenerator.DRIFTWOOD, TerrainGenerator.FALLEN_LOG:
			return block + (0 if dir.x != 0 else 1)  # lies the way the player looks
		FENCE, GATE, WINCH:
			return block + (0 if dir.z != 0 else 1)  # looking along z: rails along x
	return block


## The upper half that goes with door half `id` (open or shut), or -1 if `id` is no door's lower half.
static func door_top_for(id: int) -> int:
	var start := run_start(id)
	if start in [DOOR, DOOR_OPEN, DOOR_MIRRORED, DOOR_MIRRORED_OPEN]:
		return id + 4
	return -1


## True for any half of any door, open or shut.
static func is_door(id: int) -> bool:
	return id >= DOOR and id <= DOOR_MIRRORED_OPEN_TOP + 3


## True for the upper half of a door.
static func is_door_top(id: int) -> bool:
	return run_start(id) in [DOOR_TOP, DOOR_OPEN_TOP, DOOR_MIRRORED_TOP, DOOR_MIRRORED_OPEN_TOP]


## True for a gate, open or shut.
static func is_gate(id: int) -> bool:
	return run_start(id) in [GATE, GATE_OPEN, GATE_SWUNG]


## True for a ladder facing any way.
static func is_ladder(id: int) -> bool:
	return run_start(id) == LADDER


## True for a chest facing any way, or half of a double one.
static func is_chest(id: int) -> bool:
	return run_start(id) in [CHEST, CHEST_LEFT, CHEST_RIGHT]


## S19-1: from a chest facing way `way` to the cell on its right, as you stand before it.
static func chest_right(way: int) -> Vector3i:
	var d: Vector3i = DIRS[way]
	return Vector3i(-d.z, 0, d.x)


## S19-1: from half `id` of a double chest to its other half; ZERO for anything else.
static func chest_mate(id: int) -> Vector3i:
	match run_start(id):
		CHEST_LEFT:
			return chest_right(way_of(id))
		CHEST_RIGHT:
			return -chest_right(way_of(id))
	return Vector3i.ZERO


## True for a tape player facing any way (S7-6, TapeSync).
static func is_tape_player(id: int) -> bool:
	return run_start(id) == TAPE_PLAYER


## True for a chair or armchair facing any way (S6-8, SeatSync).
static func is_chair(id: int) -> bool:
	return run_start(id) in [CHAIR, ARMCHAIR, TOADSTOOL]


## True for a sign, on a post or a wall (S6-8, SignSync).
static func is_sign(id: int) -> bool:
	return run_start(id) in [SIGN, WALL_SIGN]


## True if a right click or E on block `id` does something to it: a door or gate opens or shuts, ripe
## berries are picked (BuildingController.host_toggle).
static func usable(id: int) -> bool:
	return toggled(id) >= 0 or id in [TerrainGenerator.RIPE_BERRY_BUSH, TerrainGenerator.FRUIT_CACTUS] or Farming.is_ripe(id) or FestiveShapes.is_snowman(id)


## True for vines on a wall on any side (S5-4).
static func is_vine(id: int) -> bool:
	return run_start(id) in [TerrainGenerator.VINES, TerrainGenerator.FLOWERING_VINES]


## True if `id` is an open door half or an open gate.
static func is_open(id: int) -> bool:
	return run_start(id) in [DOOR_OPEN, DOOR_OPEN_TOP, DOOR_MIRRORED_OPEN, DOOR_MIRRORED_OPEN_TOP, GATE_OPEN, GATE_SWUNG]


## The same door half or gate, opened if shut and shut if open (facing the same way); -1 if `id`
## opens no way.
@warning_ignore("integer_division")
static func toggled(id: int) -> int:
	var start := run_start(id)
	var way := id - start
	match start:
		DOOR: return DOOR_OPEN + way
		DOOR_TOP: return DOOR_OPEN_TOP + way
		DOOR_OPEN: return DOOR + way
		DOOR_OPEN_TOP: return DOOR_TOP + way
		DOOR_MIRRORED: return DOOR_MIRRORED_OPEN + way
		DOOR_MIRRORED_TOP: return DOOR_MIRRORED_OPEN_TOP + way
		DOOR_MIRRORED_OPEN: return DOOR_MIRRORED + way
		DOOR_MIRRORED_OPEN_TOP: return DOOR_MIRRORED_TOP + way
		GATE: return GATE_SWUNG + way * 4  # (which end and side: BuildingController.gate_swing)
		GATE_OPEN: return GATE + way
		GATE_SWUNG: return GATE + way / 4
	return -1


## The side a door swings onto when it opens from the side towards `dir`: a quarter turn.
static func hinge_side(dir: Vector3i) -> Vector3i:
	return Vector3i(dir.z, 0, -dir.x)


## True for any half of a door hinged the other way (DOOR_MIRRORED and its run).
static func is_mirrored_door(id: int) -> bool:
	return run_start(id) in [DOOR_MIRRORED, DOOR_MIRRORED_TOP, DOOR_MIRRORED_OPEN, DOOR_MIRRORED_OPEN_TOP]


## The same door half hinged the other way (open or shut, facing the same way); `id` itself if it
## is no door.
static func mirrored(id: int) -> int:
	if not is_door(id):
		return id
	return id + (-16 if is_mirrored_door(id) else 16)


## The side door half `id` swings onto (where its hinge is): hinge_side, or the opposite for a
## mirrored door. ZERO for anything else.
static func door_hinge(id: int) -> Vector3i:
	if not is_door(id):
		return Vector3i.ZERO
	var h := hinge_side(DIRS[way_of(id)])
	return -h if is_mirrored_door(id) else h


## A slab of thickness `t` on the side of the cell towards `dir`, full height.
static func edge_box(dir: Vector3i, t: float) -> AABB:
	if dir.x > 0:
		return AABB(Vector3(1.0 - t, 0, 0), Vector3(t, 1, 1))
	if dir.x < 0:
		return AABB(Vector3(0, 0, 0), Vector3(t, 1, 1))
	if dir.z > 0:
		return AABB(Vector3(0, 0, 1.0 - t), Vector3(1, 1, t))
	return AABB(Vector3(0, 0, 0), Vector3(1, 1, t))


## The boxes block `id` is made of, in cell units (0..1): what you see and bump into. Empty for full
## cubes, plants and air.
static func boxes(id: int) -> Array[AABB]:
	var out: Array[AABB] = []
	if SMALL.has(id):
		out.append(SMALL[id])
		return out
	if FestiveShapes.has(id):
		out.append(FestiveShapes.box(id))
		return out
	var start := run_start(id)
	var way := id - start
	if is_top_slab(id):
		out.append(AABB(Vector3(0, 0.5, 0), Vector3(1, 0.5, 1)))
		return out
	if SLABS.has(start) or STAIRS.has(start):
		out.append(AABB(Vector3.ZERO, Vector3(1, 0.5, 1)))
		if STAIRS.has(start):
			var high := edge_box(DIRS[way], 0.5)
			out.append(AABB(high.position + Vector3(0, 0.5, 0), Vector3(high.size.x, 0.5, high.size.z)))
		return out
	match start:
		LADDER:
			out.append(edge_box(DIRS[way], LADDER_THICKNESS))
		TerrainGenerator.VINES, TerrainGenerator.FLOWERING_VINES:
			out.append(edge_box(DIRS[way], 0.05))
		TerrainGenerator.DRIFTWOOD, TerrainGenerator.FALLEN_LOG:
			var b := DRIFTWOOD_BOX
			out.append(b if way == 0 else AABB(Vector3(b.position.z, b.position.y, b.position.x), Vector3(b.size.z, b.size.y, b.size.x)))
		CHEST:  # the box, and its lid a little wider
			out.append(AABB(Vector3(0.0625, 0, 0.0625), Vector3(0.875, 0.5625, 0.875)))
			out.append(AABB(Vector3(0.03125, 0.5625, 0.03125), Vector3(0.9375, 0.28125, 0.9375)))
		CHEST_LEFT, CHEST_RIGHT:  # the same, going on to where the other half begins
			var on := Vector3(chest_mate(id))
			for part: AABB in boxes(CHEST):
				out.append(part.expand(part.get_center() + on * 0.5))
		TAPE_PLAYER:  # a long low case with a handle over it
			var case: Array[AABB] = [AABB(Vector3(0.0625, 0, 0.3125), Vector3(0.875, 0.5, 0.375)), AABB(Vector3(0.1875, 0.5, 0.46), Vector3(0.0625, 0.125, 0.08)),
				AABB(Vector3(0.75, 0.5, 0.46), Vector3(0.0625, 0.125, 0.08)), AABB(Vector3(0.1875, 0.625, 0.46), Vector3(0.625, 0.0625, 0.08))]
			for b in case:
				out.append(b if DIRS[way].x == 0 else AABB(Vector3(b.position.z, b.position.y, b.position.x), Vector3(b.size.z, b.size.y, b.size.x)))
		CHAIR, ARMCHAIR:
			var soft := start == ARMCHAIR
			var back: Vector3i = DIRS[way]
			if soft:
				out.append(AABB(Vector3(0.06, 0.0, 0.06), Vector3(0.88, 0.45, 0.88)))
			else:
				out.append(AABB(Vector3(0.12, 0.4, 0.12), Vector3(0.76, 0.1, 0.76)))
				for corner: Vector2 in [Vector2(0.14, 0.14), Vector2(0.76, 0.14), Vector2(0.14, 0.76), Vector2(0.76, 0.76)]:
					out.append(AABB(Vector3(corner.x, 0.0, corner.y), Vector3(0.1, 0.4, 0.1)))
			var b := edge_box(back, 0.22 if soft else 0.1)
			var in_by := 0.06 if soft else 0.12
			var across := Vector3(in_by, 0, 0) if back.x == 0 else Vector3(0, 0, in_by)
			out.append(AABB(b.position + across - Vector3(back) * in_by + Vector3(0, 0.45 if soft else 0.5, 0),
				Vector3(b.size.x, 0.55 if soft else 0.5, b.size.z) - across * 2.0))
			if soft:  # its arms
				for side: float in [0.06, 0.78]:
					out.append(AABB(Vector3(0.06, 0.45, side), Vector3(0.88, 0.2, 0.16)) if back.z == 0 else AABB(Vector3(side, 0.45, 0.06), Vector3(0.16, 0.2, 0.88)))
		TOADSTOOL:  # a stem and a cap to sit on (their faces are cut from the same heights of its tile)
			out.append(AABB(Vector3(0.3125, 0.0, 0.3125), Vector3(0.375, 0.25, 0.375)))
			out.append(AABB(Vector3(0.0625, 0.25, 0.0625), Vector3(0.875, 0.1875, 0.875)))
			out.append(AABB(Vector3(0.1875, 0.4375, 0.1875), Vector3(0.625, 0.0625, 0.625)))
		SHROOM_TABLE:
			out.append(AABB(Vector3(0.25, 0.0, 0.25), Vector3(0.5, 0.75, 0.5)))
			out.append(AABB(Vector3(0.0, 0.75, 0.0), Vector3(1.0, 0.25, 1.0)))
		TABLE:
			out.append(AABB(Vector3(0.0, 0.85, 0.0), Vector3(1.0, 0.15, 1.0)))
			for corner: Vector2 in [Vector2(0.06, 0.06), Vector2(0.82, 0.06), Vector2(0.06, 0.82), Vector2(0.82, 0.82)]:
				out.append(AABB(Vector3(corner.x, 0.0, corner.y), Vector3(0.12, 0.85, 0.12)))
		BOOKSHELF:
			out.append(edge_box(DIRS[way], 0.4375))
		SKYSTONE_LAMP:
			out.append(AABB(Vector3(0.3, 0.0, 0.3), Vector3(0.4, 0.08, 0.4)))
			out.append(AABB(Vector3(0.45, 0.08, 0.45), Vector3(0.1, 0.5, 0.1)))
			out.append(AABB(Vector3(0.24, 0.5625, 0.24), Vector3(0.52, 0.4375, 0.52)))
		WAYSTONE:  # a foot, the stone, and a narrower top
			out.append(AABB(Vector3(0.125, 0.0, 0.125), Vector3(0.75, 0.125, 0.75)))
			out.append(AABB(Vector3(0.21875, 0.125, 0.21875), Vector3(0.5625, 0.6875, 0.5625)))
			out.append(AABB(Vector3(0.3125, 0.8125, 0.3125), Vector3(0.375, 0.1875, 0.375)))
		PET_POST:  # a post with a paw on every side of its head, and a little roof
			out.append(AABB(Vector3(0.40625, 0.0, 0.40625), Vector3(0.1875, 0.4375, 0.1875)))
			out.append(AABB(Vector3(0.1875, 0.375, 0.1875), Vector3(0.625, 0.4375, 0.625)))
			out.append(AABB(Vector3(0.09375, 0.8125, 0.09375), Vector3(0.8125, 0.09375, 0.8125)))
			out.append(AABB(Vector3(0.25, 0.90625, 0.25), Vector3(0.5, 0.09375, 0.5)))
		WIND_CHIMES:  # a bar under the ceiling, and pipes of glass on it
			out.append(AABB(Vector3(0.47, 0.9375, 0.47), Vector3(0.06, 0.0625, 0.06)))
			out.append(AABB(Vector3(0.125, 0.84375, 0.4375), Vector3(0.75, 0.09375, 0.125)))
			for i in 5:
				var low := 0.3 + 0.08 * absf(i - 1.5)
				out.append(AABB(Vector3(0.155 + 0.15 * i, low, 0.46), Vector3(0.08, 0.84375 - low, 0.08)))
		WIND_TOWER:  # a foot, a body, and a cap (its sails: WindTowers)
			out.append(AABB(Vector3(0.125, 0.0, 0.125), Vector3(0.75, 0.1875, 0.75)))
			out.append(AABB(Vector3(0.1875, 0.1875, 0.1875), Vector3(0.625, 0.4375, 0.625)))
			out.append(AABB(Vector3(0.25, 0.625, 0.25), Vector3(0.5, 0.3125, 0.5)))
			out.append(AABB(Vector3(0.3125, 0.9375, 0.3125), Vector3(0.375, 0.0625, 0.375)))
		LIGHT_DOOR_OPEN:  # four thin edges of light
			for x: float in [0.0, 0.9375]:
				for z: float in [0.0, 0.9375]:
					out.append(AABB(Vector3(x, 0.0, z), Vector3(0.0625, 1.0, 0.0625)))
		BEACON_LAMP:  # a stone foot, a fire behind clear ice, and an iron cap
			out.append(AABB(Vector3(0.125, 0.0, 0.125), Vector3(0.75, 0.125, 0.75)))
			out.append(AABB(Vector3(0.3125, 0.125, 0.3125), Vector3(0.375, 0.125, 0.375)))
			out.append(AABB(Vector3(0.1875, 0.25, 0.1875), Vector3(0.625, 0.5, 0.625)))
			out.append(AABB(Vector3(0.125, 0.75, 0.125), Vector3(0.75, 0.125, 0.75)))
			out.append(AABB(Vector3(0.375, 0.875, 0.375), Vector3(0.25, 0.125, 0.25)))
		TerrainGenerator.FRUIT_CACTUS:  # the cactus, and three fruits on it (their faces are cut from the top rows of its tile)
			out.append(AABB(Vector3(0.125, 0.0, 0.125), Vector3(0.75, 0.8125, 0.75)))
			for at: Vector2 in [Vector2(0.1875, 0.25), Vector2(0.5625, 0.1875), Vector2(0.4375, 0.5625)]:
				out.append(AABB(Vector3(at.x, 0.8125, at.y), Vector3(0.1875, 0.1875, 0.1875)))
		SAND_COLUMN:  # a foot, the shaft, and a head to carry a roof
			out.append(AABB(Vector3(0.0625, 0.0, 0.0625), Vector3(0.875, 0.125, 0.875)))
			out.append(AABB(Vector3(0.1875, 0.125, 0.1875), Vector3(0.625, 0.75, 0.625)))
			out.append(AABB(Vector3(0.0625, 0.875, 0.0625), Vector3(0.875, 0.125, 0.875)))
		FOUNTAIN:  # a basin with a stem in it (the water: SeaThings)
			out.append(AABB(Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.125, 1.0)))
			for side: AABB in [AABB(Vector3(0.0, 0.125, 0.0), Vector3(1.0, 0.375, 0.125)), AABB(Vector3(0.0, 0.125, 0.875), Vector3(1.0, 0.375, 0.125)),
					AABB(Vector3(0.0, 0.125, 0.125), Vector3(0.125, 0.375, 0.75)), AABB(Vector3(0.875, 0.125, 0.125), Vector3(0.125, 0.375, 0.75))]:
				out.append(side)
			out.append(AABB(Vector3(0.40625, 0.125, 0.40625), Vector3(0.1875, 0.625, 0.1875)))
			out.append(AABB(Vector3(0.3125, 0.75, 0.3125), Vector3(0.375, 0.125, 0.375)))
		WINCH:  # two stands, a drum of rope between them, and a crank on one side
			for part: AABB in [AABB(Vector3(0.0625, 0.0, 0.1875), Vector3(0.125, 0.75, 0.625)), AABB(Vector3(0.8125, 0.0, 0.1875), Vector3(0.125, 0.75, 0.625)),
					AABB(Vector3(0.1875, 0.3125, 0.28125), Vector3(0.625, 0.4375, 0.4375)), AABB(Vector3(0.1875, 0.0, 0.3125), Vector3(0.625, 0.125, 0.375)),
					AABB(Vector3(0.9375, 0.46875, 0.46875), Vector3(0.0625, 0.4375, 0.0625))]:
				out.append(part if way == 0 else AABB(Vector3(part.position.z, part.position.y, part.position.x), Vector3(part.size.z, part.size.y, part.size.x)))
		HARBOUR_BELL:  # a stout frame (the bell itself: SeaThings)
			out.append(AABB(Vector3(0.0, 0.0, 0.375), Vector3(0.125, 0.875, 0.25)))
			out.append(AABB(Vector3(0.875, 0.0, 0.375), Vector3(0.125, 0.875, 0.25)))
			out.append(AABB(Vector3(0.0, 0.84375, 0.375), Vector3(1.0, 0.125, 0.25)))
		WEATHER_VANE:  # a pole, an arrow, and a fin to catch the wind
			out.append(AABB(Vector3(0.46875, 0.0, 0.46875), Vector3(0.0625, 0.9375, 0.0625)))
			out.append(AABB(Vector3(0.375, 0.0, 0.375), Vector3(0.25, 0.0625, 0.25)))
			out.append(AABB(Vector3(0.0625, 0.625, 0.46875), Vector3(0.875, 0.0625, 0.0625)))
			out.append(AABB(Vector3(0.0625, 0.5625, 0.484375), Vector3(0.1875, 0.1875, 0.03125)))
			out.append(AABB(Vector3(0.6875, 0.5, 0.484375), Vector3(0.25, 0.3125, 0.03125)))
			out.append(AABB(Vector3(0.4375, 0.40625, 0.125), Vector3(0.125, 0.0625, 0.75)))
		SIGN:
			out.append(AABB(Vector3(0.4375, 0.0, 0.4375), Vector3(0.125, 0.45, 0.125)))
			out.append(AABB(Vector3(0.45, 0.4, 0.03), Vector3(0.1, 0.56, 0.94)) if DIRS[way].x != 0 else AABB(Vector3(0.03, 0.4, 0.45), Vector3(0.94, 0.56, 0.1)))
		WALL_SIGN:
			var w := edge_box(DIRS[way], 0.08)
			var trim := Vector3(0.03, 0, 0) if DIRS[way].x == 0 else Vector3(0, 0, 0.03)
			out.append(AABB(w.position + trim + Vector3(0, 0.22, 0), Vector3(w.size.x, 0.56, w.size.z) - trim * 2.0))
		TORCH:
			out.append(AABB(Vector3(0.4375, 0, 0.4375), Vector3(0.125, 0.625, 0.125)))
		FENCE:
			out.append(AABB(Vector3(0.375, 0, 0.375), Vector3(0.25, 1, 0.25)))  # the post
			for y in [0.15, 0.45, 0.75]:
				out.append(_rail(way, y, 0.4375, 0.15))
		GATE:
			for y in [0.15, 0.45, 0.75]:
				out.append(_rail(way, y, 0.4375, 0.15))
			out.append_array(_stiles(way, 0.4375))
		GATE_OPEN:  # swung to the side, along the other axis, against the cell's low edge
			for y in [0.15, 0.45, 0.75]:
				out.append(_rail(1 - way, y, 0.0, 0.15))
			out.append_array(_stiles(1 - way, 0.0))
		GATE_SWUNG:  # the half of it that is still in this cell (the whole of it: swung_gate_mesh)
			for box in swung_gate(way):
				var here := box.intersection(edge_box(gate_swing_dir(way), 0.5))
				if here.has_volume():
					out.append(here)
		DOOR, DOOR_TOP, DOOR_MIRRORED, DOOR_MIRRORED_TOP:
			out.append(edge_box(DIRS[way], DOOR_THICKNESS))
		DOOR_OPEN, DOOR_OPEN_TOP, DOOR_MIRRORED_OPEN, DOOR_MIRRORED_OPEN_TOP:
			out.append(edge_box(door_hinge(id), DOOR_THICKNESS))
	return out


## A rail across the cell along axis `axis` (0: x, 1: z) at height `y`, `across` from the cell's low
## edge on the other axis, `h` high and 0.125 thick.
static func _rail(axis: int, y: float, across: float, h: float) -> AABB:
	if axis == 0:
		return AABB(Vector3(0, y, across), Vector3(1, h, 0.125))
	return AABB(Vector3(across, y, 0), Vector3(0.125, h, 1))


## S6-9. The way the open gate GATE_SWUNG + `way` points from its hinge.
static func gate_swing_dir(way: int) -> Vector3i:
	var by := 1 if way % 2 == 1 else -1
	return Vector3i(0, 0, by) if way < 4 else Vector3i(by, 0, 0)


## The boxes of the open gate GATE_SWUNG + `way`: from its hinge, in the middle of the cell, into the cell beside it.
static func swung_gate(way: int) -> Array[AABB]:
	var out: Array[AABB] = []
	for box in _gate_across(way):
		out.append(AABB(box.position + Vector3(gate_swing_dir(way)) * 0.5, box.size))
	return out


## The same, before it is moved half a cell along: right across the cell, at the end it hangs on.
static func _gate_across(way: int) -> Array[AABB]:
	var axis := 1 if way < 4 else 0
	var across := 0.875 if way % 4 >= 2 else 0.0
	var out: Array[AABB] = []
	for y: float in [0.15, 0.45, 0.75]:
		out.append(_rail(axis, y, across, 0.15))
	out.append_array(_stiles(axis, across))
	return out


## The two upright ends of a gate along axis `axis`.
static func _stiles(axis: int, across: float) -> Array[AABB]:
	var out: Array[AABB] = []
	for at in [0.0, 0.875]:
		if axis == 0:
			out.append(AABB(Vector3(at, 0, across), Vector3(0.125, 1, 0.125)))
		else:
			out.append(AABB(Vector3(across, 0, at), Vector3(0.125, 1, 0.125)))
	return out


## The water material of the library built last (S4-13: GraphicsQuality turns its waves on or off).
static var last_water: ShaderMaterial
## The same for the water that breaks on a beach (S5-3: SURF).
static var last_surf: ShaderMaterial
## Every block material of the library built last (BiomeTintMap colours the solid ones).
static var last_materials: Array[ShaderMaterial] = []


## Returns a baked library: air at 0, then one model per entry in COLORS (cubes, or crossed quads for
## PLANTS).
static func build() -> VoxelBlockyLibrary:
	last_materials.clear()
	var opaque := material(Kind.OPAQUE)
	var see_through := material(Kind.GLASS)
	var cutout := material(Kind.CUTOUT)
	var plant := material(Kind.PLANT)
	var vine := material(Kind.VINE)
	var glow := material(Kind.GLOW)
	var water := material(Kind.WATER)
	last_water = water
	var surf := material(Kind.SURF)
	last_surf = surf

	var library := VoxelBlockyLibrary.new()
	var air := VoxelBlockyModelEmpty.new()
	air.resource_name = "air"
	library.add_model(air)
	for id: int in COLORS:
		var model: VoxelBlockyModel
		if id == TerrainGenerator.WATER_LILY:
			model = lily_model(cutout)
		elif id in PLANTS:
			model = plant_model(tiles_for(id)[0], glow if id in GLOWING else plant)
		elif SMALL.has(id):
			model = small_model(SMALL[id], tiles_for(id), glow if id in GLOWING_SMALL else opaque)
		elif FestiveShapes.has(id):
			model = FestiveShapes.model(id)
		elif is_water(id):
			model = water_model(surf if id == TerrainGenerator.SURF else water)
		elif not boxes(id).is_empty():
			model = shaped_model(id, opaque, vine if is_vine(id) else cutout, glow)
		else:
			var cube := VoxelBlockyModelCube.new()
			cube.color = Color.WHITE  # the texture gives the colour; vertex colour only carries occlusion
			cube.atlas_size_in_tiles = BlockTextures.atlas_size()
			var faces := tiles_for(id)
			for side in range(VoxelBlockyModel.SIDE_COUNT):
				cube.set_tile(side, Vector2i(0, faces[side]))
			if id in TRANSPARENT:
				cube.transparency_index = 1
				cube.set_material_override(0, see_through)
			else:
				cube.set_material_override(0, glow if id in GLOWING_CUBES else opaque)
			model = cube
		var index := library.add_model(model)
		assert(index == id, "BlockLibrary model order must match block ids")
	library.bake()
	return library


## S4-4: still water: a see-through cube with its own material, drawn from both sides (so the surface
## shows from below). Nothing to bump into or aim at: players and pets pass through, and the block
## outline and breaking look past it. Faces between two water cells are not drawn.
static func water_model(mat: Material) -> VoxelBlockyModelCube:
	var cube := VoxelBlockyModelCube.new()
	cube.color = Color.WHITE
	cube.atlas_size_in_tiles = BlockTextures.atlas_size()
	for side in range(VoxelBlockyModel.SIDE_COUNT):
		cube.set_tile(side, Vector2i(0, BlockTextures.Tile.WATER))
	cube.set_material_override(0, mat)
	cube.set_mesh_collision_enabled(0, false)
	cube.collision_aabbs = []
	cube.transparency_index = 3
	return cube


## True for the leaves of any tree.
static func is_leaves(id: int) -> bool:
	return id in [TerrainGenerator.LEAVES, TerrainGenerator.BIRCH_LEAVES, TerrainGenerator.PINE_NEEDLES, TerrainGenerator.ELDER_LEAVES, TerrainGenerator.SILVER_LEAVES, TerrainGenerator.PALM_LEAVES]


## S7-19: a trunk's block -> the first id of the same log lying down.
const LYING := {TerrainGenerator.LOG: LYING_LOG, TerrainGenerator.BIRCH_LOG: LYING_BIRCH, TerrainGenerator.PINE_LOG: LYING_PINE, TerrainGenerator.ELDER_LOG: LYING_ELDER, TerrainGenerator.PALM_LOG: LYING_PALM}


static func is_lying(id: int) -> bool:
	return id >= LYING_LOG and id < LYING_ELDER + 2 or id == LYING_PALM or id == LYING_PALM + 1


## True for blocks you walk (or swim) straight through: air, plants, torches and water.
static func walk_through(id: int) -> bool:
	return id == TerrainGenerator.AIR or id in PLANTS or id == TORCH or id == LIGHT_DOOR_OPEN or FestiveShapes.is_flag(id) or is_vine(id) or is_water(id)


## True for water you can swim in: still water, falling water (a waterfall, S4-8) and water that has
## run somewhere (FLOWING_WATER) or breaks on a beach (SURF).
static func is_water(id: int) -> bool:
	return id == TerrainGenerator.WATER or id == TerrainGenerator.WATERFALL or id == FLOWING_WATER or id == TerrainGenerator.SURF


## A plant: two crossed quads showing atlas row `tile`. No physical collision (players walk through),
## but a small box so the block outline can target it and it can be broken.
static func plant_model(tile: int, mat: Material) -> VoxelBlockyModelMesh:
	var m := VoxelBlockyModelMesh.new()
	m.mesh = cross_mesh(tile)
	m.set_material_override(0, mat)
	m.set_mesh_collision_enabled(0, false)
	m.collision_aabbs = [AABB(Vector3(0.2, 0.0, 0.2), Vector3(0.6, 0.7, 0.6))]
	m.culls_neighbors = false
	m.transparency_index = 2
	return m


## S5-6: a water lily: a flat picture lying on the water below, seen from above and underneath. Swimmers
## pass through it; the thin box is only for aiming at it.
static func lily_model(mat: Material) -> VoxelBlockyModelMesh:
	var m := plant_model(BlockTextures.Tile.WATER_LILY, mat)
	m.mesh = boxes_mesh([AABB(Vector3(0.0, 0.03, 0.0), Vector3(1.0, 0.0, 1.0))], tiles_for(TerrainGenerator.WATER_LILY), true)
	m.collision_aabbs = [AABB(Vector3(0.1, 0.0, 0.1), Vector3(0.8, 0.1, 0.8))]
	return m


## S4-2: a block made of several boxes (boxes(id)), textures cropped to each box (not squashed).
## Ladders are see-through between the rungs; a torch glows and can be walked through.
static func shaped_model(id: int, opaque: Material, cutout: Material, glow: Material) -> VoxelBlockyModelMesh:
	var m := VoxelBlockyModelMesh.new()
	var parts := boxes(id)
	m.mesh = boxes_mesh(parts, tiles_for(id))
	if run_start(id) == GATE_SWUNG:  # (drawn whole, though half of it is over the next cell)
		var way := way_of(id)
		var moved := SurfaceTool.new()
		moved.append_from(boxes_mesh(_gate_across(way), tiles_for(id)), 0, Transform3D(Basis.IDENTITY, Vector3(gate_swing_dir(way)) * 0.5))
		m.mesh = moved.commit()
	m.set_material_override(0, glow if id in [TORCH, SKYSTONE_LAMP, WAYSTONE, LIGHT_DOOR_OPEN, BEACON_LAMP] else (cutout if is_ladder(id) or is_vine(id) else opaque))
	m.collision_aabbs = parts
	m.culls_neighbors = false
	if id == TORCH or id == LIGHT_DOOR_OPEN or is_vine(id):
		m.set_mesh_collision_enabled(0, false)  # walk through it; the box is only for aiming at it
		m.transparency_index = 2
	if is_ladder(id):
		m.transparency_index = 2
	return m


## The faces of every box in `parts`, each face showing the part of its atlas row (by `tiles`,
## SIDE_*) that the box covers, so a half-height slab shows half a texture, not a squashed one.
## `flat`: only the top faces (a picture lying down).
static func boxes_mesh(parts: Array[AABB], tiles: Array[int], flat: bool = false) -> ArrayMesh:
	var size := BlockTextures.atlas_size()
	var u1 := 1.0 / size.x
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for box in parts:
		for f: Array in _faces(box):
			var row: int = tiles[int(f[0])]
			var n: Vector3 = f[1]
			if flat and n != Vector3.UP:
				continue
			var start := verts.size()
			for corner: Vector3 in f[2]:
				verts.append(corner)
				var uv: Vector2
				if n.y != 0.0:
					uv = Vector2(corner.x, corner.z)
				elif n.x != 0.0:
					uv = Vector2(corner.z if n.x < 0.0 else 1.0 - corner.z, 1.0 - corner.y)
				else:
					uv = Vector2(1.0 - corner.x if n.z < 0.0 else corner.x, 1.0 - corner.y)
				uvs.append(Vector2(clampf(uv.x, 0.0, 1.0) * u1, (row + clampf(uv.y, 0.0, 1.0)) / size.y))
				normals.append(n)
				colors.append(Color.WHITE)
			indices.append_array([start, start + 1, start + 2, start, start + 2, start + 3])
			indices.append_array([start, start + 2, start + 1, start, start + 3, start + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The six faces of `box`: [side, outward normal, four corners going round, bottom-left first].
static func _faces(box: AABB) -> Array:
	var a := box.position
	var b := box.end
	return [
		[VoxelBlockyModel.SIDE_NEGATIVE_X, Vector3.LEFT, [Vector3(a.x, a.y, a.z), Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), Vector3(a.x, b.y, a.z)]],
		[VoxelBlockyModel.SIDE_POSITIVE_X, Vector3.RIGHT, [Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z)]],
		[VoxelBlockyModel.SIDE_NEGATIVE_Z, Vector3.FORWARD, [Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z), Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z)]],
		[VoxelBlockyModel.SIDE_POSITIVE_Z, Vector3.BACK, [Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]],
		[VoxelBlockyModel.SIDE_POSITIVE_Y, Vector3.UP, [Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z)]],
		[VoxelBlockyModel.SIDE_NEGATIVE_Y, Vector3.DOWN, [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z)]],
	]


## A block that fills only `box` of its cell (a lantern, a cat bed), textured per side with `tiles`
## (by VoxelBlockyModel.SIDE_*). It does not hide its neighbours' faces.
static func small_model(box: AABB, tiles: Array[int], mat: Material) -> VoxelBlockyModelMesh:
	var m := VoxelBlockyModelMesh.new()
	m.mesh = box_mesh(box, tiles)
	m.set_material_override(0, mat)
	m.collision_aabbs = [box]
	m.culls_neighbors = false
	return m


## The six faces of `box`, each showing column 0 of its atlas row from `tiles` (by SIDE_*).
static func box_mesh(box: AABB, tiles: Array[int]) -> ArrayMesh:
	var a := box.position
	var b := box.end
	# Each face: side, outward normal, four corners going round (bottom-left first, seen from outside).
	var faces := [
		[VoxelBlockyModel.SIDE_NEGATIVE_X, Vector3.LEFT, [Vector3(a.x, a.y, a.z), Vector3(a.x, a.y, b.z), Vector3(a.x, b.y, b.z), Vector3(a.x, b.y, a.z)]],
		[VoxelBlockyModel.SIDE_POSITIVE_X, Vector3.RIGHT, [Vector3(b.x, a.y, b.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z)]],
		[VoxelBlockyModel.SIDE_NEGATIVE_Z, Vector3.FORWARD, [Vector3(b.x, a.y, a.z), Vector3(a.x, a.y, a.z), Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z)]],
		[VoxelBlockyModel.SIDE_POSITIVE_Z, Vector3.BACK, [Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]],
		[VoxelBlockyModel.SIDE_POSITIVE_Y, Vector3.UP, [Vector3(a.x, b.y, b.z), Vector3(b.x, b.y, b.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z)]],
		[VoxelBlockyModel.SIDE_NEGATIVE_Y, Vector3.DOWN, [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z)]],
	]
	var size := BlockTextures.atlas_size()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for f: Array in faces:
		var row: int = tiles[int(f[0])]
		var v0 := float(row) / size.y
		var v1 := float(row + 1) / size.y
		var u1 := 1.0 / size.x
		var start := verts.size()
		verts.append_array(f[2])
		uvs.append_array([Vector2(0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(0, v0)])
		for i in range(4):
			normals.append(f[1])
			colors.append(Color.WHITE)
		# Both windings: the face shows whichever way round the renderer counts as front.
		indices.append_array([start, start + 1, start + 2, start, start + 2, start + 3])
		indices.append_array([start, start + 2, start + 1, start, start + 3, start + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Two quads crossing diagonally through a block cell, textured with column 0 of atlas row `tile`.
static func cross_mesh(tile: int) -> ArrayMesh:
	var size := BlockTextures.atlas_size()
	var u0 := 0.0
	var u1 := 1.0 / size.x
	var v0 := float(tile) / size.y
	var v1 := float(tile + 1) / size.y
	var e := 0.004 / size.y  # inside the tile by a hair: the shader tells root from tip by it (S7-15)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var inset := 0.15
	for diag in [[Vector3(inset, 0, inset), Vector3(1 - inset, 0, 1 - inset)], [Vector3(1 - inset, 0, inset), Vector3(inset, 0, 1 - inset)]]:
		var a: Vector3 = diag[0]
		var b: Vector3 = diag[1]
		var normal := (b - a).cross(Vector3.UP).normalized()
		# Front and back are separate faces, each with its own normal, so both sides are lit the
		# same and the picture shows from either side under back-face culling.
		for face_normal in [normal, -normal]:
			var start := verts.size()
			verts.append_array([a, b, b + Vector3.UP, a + Vector3.UP])
			uvs.append_array([Vector2(u0, v1 - e), Vector2(u1, v1 - e), Vector2(u1, v0 + e), Vector2(u0, v0 + e)])
			for i in range(4):
				normals.append(face_normal)
				colors.append(Color.WHITE)
			if face_normal == normal:
				indices.append_array([start, start + 1, start + 2, start, start + 2, start + 3])
			else:
				indices.append_array([start, start + 2, start + 1, start, start + 3, start + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Atlas row (a BlockTextures.Tile) for each side of block `id`, indexed by VoxelBlockyModel.SIDE_*.
static func tiles_for(id: int) -> Array[int]:
	var all := func(t: int) -> Array[int]:
		var out: Array[int] = []
		out.resize(VoxelBlockyModel.SIDE_COUNT)
		out.fill(t)
		return out
	match id:
		TerrainGenerator.GRASS:
			var g: Array[int] = all.call(BlockTextures.Tile.GRASS_SIDE)
			g[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.GRASS_TOP
			g[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.DIRT
			return g
		TerrainGenerator.DIRT:
			return all.call(BlockTextures.Tile.DIRT)
		TerrainGenerator.STONE:
			return all.call(BlockTextures.Tile.STONE)
		PLANKS:
			return all.call(BlockTextures.Tile.PLANKS)
		GLASS:
			return all.call(BlockTextures.Tile.GLASS)
		TerrainGenerator.LOG:
			var l: Array[int] = all.call(BlockTextures.Tile.LOG_SIDE)
			l[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.LOG_TOP
			l[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.LOG_TOP
			return l
		TerrainGenerator.LEAVES:
			return all.call(BlockTextures.Tile.LEAVES)
		SAND:
			return all.call(BlockTextures.Tile.SAND)
		TerrainGenerator.FLOWER:
			return all.call(BlockTextures.Tile.FLOWER)
		TerrainGenerator.SNOW:
			var s: Array[int] = all.call(BlockTextures.Tile.SNOW_SIDE)
			s[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.SNOW_TOP
			s[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.STONE
			return s
		TerrainGenerator.SKYSTONE:
			return all.call(BlockTextures.Tile.SKYSTONE)
		TerrainGenerator.COAL_ORE:
			return all.call(BlockTextures.Tile.COAL_ORE)
		TerrainGenerator.IRON_ORE:
			return all.call(BlockTextures.Tile.IRON_ORE)
		TerrainGenerator.GLIMMER_TURF:
			var g: Array[int] = all.call(BlockTextures.Tile.GLIMMER_SIDE)
			g[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.GLIMMER_TOP
			g[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.SPIRESTONE
			return g
		TerrainGenerator.SPIRESTONE, TerrainGenerator.LIGHT_CRYSTAL, TerrainGenerator.DARK_CRYSTAL, TerrainGenerator.LIGHT_SHARDS, TerrainGenerator.DARK_SHARDS, \
		TerrainGenerator.LIGHT_VEIN, TerrainGenerator.DULL_VEIN, TerrainGenerator.HEARTSTONE, TerrainGenerator.HEARTSTONE_LIT, TerrainGenerator.CRYSTAL_LAMP, \
		TerrainGenerator.SPIRE_BRICKS:  # (in the order of their tiles)
			return all.call(BlockTextures.Tile.SPIRESTONE + id - TerrainGenerator.SPIRESTONE)
		TerrainGenerator.CORAL_RED, TerrainGenerator.CORAL_GOLD, TerrainGenerator.CORAL_VIOLET, TerrainGenerator.PEARL_BRICKS, TerrainGenerator.TIDE_GLASS, \
		TerrainGenerator.BRASS, TerrainGenerator.PEARL_LAMP:  # (in the order of their tiles)
			return all.call(BlockTextures.Tile.CORAL_RED + id - TerrainGenerator.CORAL_RED)
		TerrainGenerator.BLUE_ICE, TerrainGenerator.GLASS_ICE, TerrainGenerator.FROST_STONE, TerrainGenerator.ICE_RING:  # (in the order of their tiles)
			return all.call(BlockTextures.Tile.BLUE_ICE + id - TerrainGenerator.BLUE_ICE)
		TerrainGenerator.SANDSTONE, TerrainGenerator.SAND_BRICKS, TerrainGenerator.CARVED_SAND, TerrainGenerator.SUN_TILE:  # (in the order of their tiles)
			return all.call(BlockTextures.Tile.SANDSTONE + id - TerrainGenerator.SANDSTONE)
		TerrainGenerator.DEEP_STONE, TerrainGenerator.DARK_LOAM:
			return all.call(BlockTextures.Tile.DEEP_STONE + id - TerrainGenerator.DEEP_STONE)
		TerrainGenerator.PALE_CRUST:
			var crust: Array[int] = all.call(BlockTextures.Tile.CRUST_SIDE)
			crust[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.CRUST_TOP
			crust[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.DARK_LOAM
			return crust
		TerrainGenerator.SHROOM_STEM:
			return _log_tiles(all.call(BlockTextures.Tile.STEM_SIDE), BlockTextures.Tile.STEM_TOP)
		TerrainGenerator.CAP_BLUE, TerrainGenerator.CAP_VIOLET, TerrainGenerator.CAP_AMBER, TerrainGenerator.GILLS, TerrainGenerator.THREADCAP, TerrainGenerator.LIGHT_THREAD:
			return all.call(BlockTextures.Tile.CAP_BLUE + id - TerrainGenerator.CAP_BLUE)  # (in the order of their tiles)
		339, 340, 341, 342, 343, 344, 345, 346, 347, 348, 349, 350, 351:  # RING_CRYSTAL and on (in the order of their tiles)
			return all.call(BlockTextures.Tile.RING_CRYSTAL + id - TerrainGenerator.RING_CRYSTAL)
		352, 353, 354, CRYSTAL_PANE, ROSE_PANE, MOON_LANTERN:  # (in the order of their tiles)
			return all.call(BlockTextures.Tile.YOUNG_BLUE + id - YOUNG_SHROOM)
		SHROOM_TABLE:
			return _log_tiles(all.call(BlockTextures.Tile.SHROOM_TABLE_SIDE), BlockTextures.Tile.TOADSTOOL_TOP)
		311, 312, 313, 314, 315, 316:  # (in the order of their tiles)
			return all.call(BlockTextures.Tile.PAINTED_RED + id - PAINTED_TILE)
		SAND_COLUMN:
			return _log_tiles(all.call(BlockTextures.Tile.SAND_COLUMN), BlockTextures.Tile.CARVED_SAND)
		PALM_SAPLING:
			return all.call(BlockTextures.Tile.PALM_SAPLING)
		FOUNTAIN:
			return all.call(BlockTextures.Tile.CARVED_SAND)
		TerrainGenerator.FRUIT_CACTUS:
			return _log_tiles(all.call(BlockTextures.Tile.CACTUS_FRUIT_SIDE), BlockTextures.Tile.CACTUS_FRUIT_TOP)
		TerrainGenerator.PALM_LEAVES:
			return all.call(BlockTextures.Tile.PALM_LEAVES)
		TerrainGenerator.DRY_BUSH:
			return all.call(BlockTextures.Tile.DRY_BUSH)
		TerrainGenerator.SUN_LAMP:
			return all.call(BlockTextures.Tile.SUN_LAMP)
		TerrainGenerator.PALM_LOG, TerrainGenerator.CACTUS:
			var p: Array[int] = all.call(BlockTextures.Tile.PALM_SIDE if id == TerrainGenerator.PALM_LOG else BlockTextures.Tile.CACTUS_SIDE)
			p[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.PALM_TOP if id == TerrainGenerator.PALM_LOG else BlockTextures.Tile.CACTUS_TOP
			p[VoxelBlockyModel.SIDE_NEGATIVE_Y] = p[VoxelBlockyModel.SIDE_POSITIVE_Y]
			return p
		TerrainGenerator.SOFT_SNOW:
			return all.call(BlockTextures.Tile.SNOW_TOP)
		TerrainGenerator.PATH:
			var p: Array[int] = all.call(BlockTextures.Tile.DIRT)
			p[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.PATH_TOP
			return p
		TerrainGenerator.ROAD:
			return all.call(BlockTextures.Tile.ROAD)
		KILN:
			var k: Array[int] = all.call(BlockTextures.Tile.STONE_BRICKS)
			for side in [VoxelBlockyModel.SIDE_NEGATIVE_X, VoxelBlockyModel.SIDE_POSITIVE_X, VoxelBlockyModel.SIDE_NEGATIVE_Z, VoxelBlockyModel.SIDE_POSITIVE_Z]:
				k[side] = BlockTextures.Tile.KILN_SIDE
			k[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.KILN_TOP
			return k
		HEARTH:
			var h: Array[int] = all.call(BlockTextures.Tile.HEARTH_SIDE)
			h[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.HEARTH_TOP
			h[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.STONE_BRICKS
			return h
		WORKBENCH:
			var w: Array[int] = all.call(BlockTextures.Tile.WORKBENCH_SIDE)
			w[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.WORKBENCH_TOP
			w[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			return w
		SAPLING:
			return all.call(BlockTextures.Tile.SAPLING)
		STONE_BRICKS:
			return all.call(BlockTextures.Tile.STONE_BRICKS)
		SUNRISE_LANTERN:
			var s: Array[int] = all.call(BlockTextures.Tile.SUNRISE_LANTERN)
			s[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.BIRCH_TOP  # a pale wooden cap
			s[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.BIRCH_TOP
			return s
		LANTERN:
			var n: Array[int] = all.call(BlockTextures.Tile.LANTERN)
			n[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.LOG_TOP  # a dark wooden cap
			n[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.LOG_TOP
			return n
		PET_BOWL, PET_BOWL_FULL:
			var w: Array[int] = all.call(BlockTextures.Tile.BOWL_SIDE)
			w[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.BOWL_FULL if id == PET_BOWL_FULL else BlockTextures.Tile.BOWL_TOP
			return w
		CAT_BED:
			var c: Array[int] = all.call(BlockTextures.Tile.CAT_BED_SIDE)
			c[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.CAT_BED_TOP
			return c
		BED:
			var b: Array[int] = all.call(BlockTextures.Tile.BED_SIDE)
			b[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.BED_TOP
			b[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			return b
		BED_HEAD:
			var h: Array[int] = all.call(BlockTextures.Tile.BED_SIDE)
			h[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.BED_HEAD_TOP
			h[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			return h
		TerrainGenerator.BIRCH_LOG:
			return _log_tiles(all.call(BlockTextures.Tile.BIRCH_SIDE), BlockTextures.Tile.BIRCH_TOP)
		TerrainGenerator.PINE_LOG:
			return _log_tiles(all.call(BlockTextures.Tile.PINE_SIDE), BlockTextures.Tile.LOG_TOP)
		TerrainGenerator.ELDER_LOG:
			return _log_tiles(all.call(BlockTextures.Tile.ELDER_SIDE), BlockTextures.Tile.ELDER_TOP)
		TerrainGenerator.BIRCH_LEAVES:
			return all.call(BlockTextures.Tile.BIRCH_LEAVES)
		TerrainGenerator.PINE_NEEDLES:
			return all.call(BlockTextures.Tile.PINE_NEEDLES)
		TerrainGenerator.ELDER_LEAVES:
			return all.call(BlockTextures.Tile.ELDER_LEAVES)
		TerrainGenerator.SILVER_LEAVES:
			return all.call(BlockTextures.Tile.SILVER_LEAVES)
		TerrainGenerator.MOSS:
			var m: Array[int] = all.call(BlockTextures.Tile.MOSS_SIDE)
			m[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.MOSS_TOP
			m[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.DIRT
			return m
		TerrainGenerator.FERN:
			return all.call(BlockTextures.Tile.FERN)
		TerrainGenerator.GLOWCAP:
			return all.call(BlockTextures.Tile.GLOWCAP)
		TerrainGenerator.CLOUDBELL:
			return all.call(BlockTextures.Tile.CLOUDBELL)
		BIRCH_SAPLING:
			return all.call(BlockTextures.Tile.BIRCH_SAPLING)
		PINE_SAPLING:
			return all.call(BlockTextures.Tile.PINE_SAPLING)
		ELDER_SAPLING:
			return all.call(BlockTextures.Tile.ELDER_SAPLING)
	if Farming.is_farmland(id):
		var f: Array[int] = all.call(BlockTextures.Tile.DIRT)
		f[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.FARMLAND if id == Farming.FARMLAND else BlockTextures.Tile.FARMLAND_WET
		return f
	if Farming.is_crop(id):
		return all.call(BlockTextures.Tile.WHEAT_0 + id - Farming.WHEAT)
	match id:
		TerrainGenerator.CITY_STONE:
			return all.call(BlockTextures.Tile.CITY_STONE)
		TerrainGenerator.MOSSY_CITY_STONE:
			return all.call(BlockTextures.Tile.MOSSY_CITY_STONE)
		TerrainGenerator.CARVED_STONE:
			return _log_tiles(all.call(BlockTextures.Tile.CARVED_STONE), BlockTextures.Tile.CITY_STONE)
		TerrainGenerator.SEA_STONE:
			return _log_tiles(all.call(BlockTextures.Tile.SEA_STONE), BlockTextures.Tile.SEA_STONE_TOP)
		TerrainGenerator.SHELL_SAND:
			var s: Array[int] = all.call(BlockTextures.Tile.SAND)
			s[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.SHELL_SAND
			return s
		TerrainGenerator.BEACH_GRASS:
			return all.call(BlockTextures.Tile.BEACH_GRASS)
		TerrainGenerator.TALL_GRASS:
			return all.call(BlockTextures.Tile.TALL_GRASS)
		TerrainGenerator.REEDS:
			return all.call(BlockTextures.Tile.REEDS)
		TerrainGenerator.BUSH:
			return all.call(BlockTextures.Tile.BUSH)
		TerrainGenerator.BERRY_BUSH:
			return all.call(BlockTextures.Tile.BERRY_BUSH)
		TerrainGenerator.RIPE_BERRY_BUSH:
			return all.call(BlockTextures.Tile.RIPE_BERRY_BUSH)
		TerrainGenerator.WATER_LILY:
			return all.call(BlockTextures.Tile.WATER_LILY)
		TerrainGenerator.SEA_GLASS:
			return all.call(BlockTextures.Tile.SEA_GLASS)
	if is_top_slab(id):
		return tiles_for(item_block(id))
	if SLABS.has(id):
		return tiles_for(int(SLABS[id]))
	if STAIRS.has(run_start(id)):
		return tiles_for(int(STAIRS[run_start(id)]))
	if is_vine(id):
		return all.call(BlockTextures.Tile.VINES if run_start(id) == TerrainGenerator.VINES else BlockTextures.Tile.FLOWERING_VINES)
	if is_lying(id):  # the bark runs along it, with the rings at its ends
		var up := tiles_for(item_block(id))
		var bark := up[VoxelBlockyModel.SIDE_POSITIVE_X]
		var down: Array[int] = all.call(LYING_BARK[bark])
		var along := way_of(id) == 0
		for side: int in [VoxelBlockyModel.SIDE_POSITIVE_Y, VoxelBlockyModel.SIDE_NEGATIVE_Y]:
			down[side] = int(LYING_BARK[bark]) if along else bark
		for side: int in ([VoxelBlockyModel.SIDE_NEGATIVE_X, VoxelBlockyModel.SIDE_POSITIVE_X] if along else [VoxelBlockyModel.SIDE_NEGATIVE_Z, VoxelBlockyModel.SIDE_POSITIVE_Z]):
			down[side] = up[VoxelBlockyModel.SIDE_POSITIVE_Y]
		return down
	if run_start(id) == TerrainGenerator.FALLEN_LOG:  # as driftwood, with mossy bark
		var lying: Array[int] = all.call(BlockTextures.Tile.FALLEN_LOG)
		var x_way := way_of(id) == 0
		for side: int in [VoxelBlockyModel.SIDE_POSITIVE_Y, VoxelBlockyModel.SIDE_NEGATIVE_Y]:
			lying[side] = BlockTextures.Tile.FALLEN_LOG if x_way else BlockTextures.Tile.FALLEN_LOG_ACROSS
		for side: int in ([VoxelBlockyModel.SIDE_NEGATIVE_X, VoxelBlockyModel.SIDE_POSITIVE_X] if x_way else [VoxelBlockyModel.SIDE_NEGATIVE_Z, VoxelBlockyModel.SIDE_POSITIVE_Z]):
			lying[side] = BlockTextures.Tile.LOG_TOP
		return lying
	if run_start(id) == TerrainGenerator.DRIFTWOOD:  # its grain runs along it, rings at its ends
		var along_x := way_of(id) == 0
		var d: Array[int] = all.call(BlockTextures.Tile.DRIFTWOOD)
		for side: int in [VoxelBlockyModel.SIDE_POSITIVE_Y, VoxelBlockyModel.SIDE_NEGATIVE_Y]:
			d[side] = BlockTextures.Tile.DRIFTWOOD if along_x else BlockTextures.Tile.DRIFTWOOD_ACROSS
		var ends: Array[int] = [VoxelBlockyModel.SIDE_NEGATIVE_X, VoxelBlockyModel.SIDE_POSITIVE_X]
		if not along_x:
			ends = [VoxelBlockyModel.SIDE_NEGATIVE_Z, VoxelBlockyModel.SIDE_POSITIVE_Z]
		for side in ends:
			d[side] = BlockTextures.Tile.DRIFTWOOD_END
		return d
	if id == TerrainGenerator.WATER or id == FLOWING_WATER or id == TerrainGenerator.SURF:
		return all.call(BlockTextures.Tile.WATER)
	if id == TerrainGenerator.WATERFALL:
		return all.call(BlockTextures.Tile.WATERFALL)
	# S4-2 building blocks (every way they face looks the same, so go by the run's first id).
	match run_start(id):
		CHEST_LEFT, CHEST_RIGHT:
			var left := run_start(id) == CHEST_LEFT
			var h: Array[int] = all.call(BlockTextures.Tile.CHEST_SIDE)
			var on := chest_mate(id)
			h[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.CHEST_TOP_X_ON if on.x > 0 else BlockTextures.Tile.CHEST_TOP_X_BACK if on.x < 0 \
				else BlockTextures.Tile.CHEST_TOP_Z_ON if on.z > 0 else BlockTextures.Tile.CHEST_TOP_Z_BACK
			h[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			var sides: Array[int] = [VoxelBlockyModel.SIDE_NEGATIVE_X, VoxelBlockyModel.SIDE_POSITIVE_X, VoxelBlockyModel.SIDE_NEGATIVE_Z, VoxelBlockyModel.SIDE_POSITIVE_Z]
			h[sides[way_of(id)]] = BlockTextures.Tile.CHEST_FRONT_LEFT if left else BlockTextures.Tile.CHEST_FRONT_RIGHT
			h[sides[way_of(id) ^ 1]] = BlockTextures.Tile.CHEST_BACK_LEFT if left else BlockTextures.Tile.CHEST_BACK_RIGHT
			return h
		CHEST:
			var c: Array[int] = all.call(BlockTextures.Tile.CHEST_SIDE)
			c[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.CHEST_TOP
			c[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			var fronts: Array[int] = [VoxelBlockyModel.SIDE_NEGATIVE_X, VoxelBlockyModel.SIDE_POSITIVE_X, VoxelBlockyModel.SIDE_NEGATIVE_Z, VoxelBlockyModel.SIDE_POSITIVE_Z]
			c[fronts[way_of(id)]] = BlockTextures.Tile.CHEST_FRONT
			return c
		TAPE_PLAYER:
			var p: Array[int] = all.call(BlockTextures.Tile.TAPE_CASE)
			var faces: Array[int] = [VoxelBlockyModel.SIDE_NEGATIVE_X, VoxelBlockyModel.SIDE_POSITIVE_X, VoxelBlockyModel.SIDE_NEGATIVE_Z, VoxelBlockyModel.SIDE_POSITIVE_Z]
			p[faces[way_of(id)]] = BlockTextures.Tile.TAPE_FRONT
			return p
		BOOKSHELF:
			var b: Array[int] = all.call(BlockTextures.Tile.PLANKS)
			var fronts: Array[int] = [VoxelBlockyModel.SIDE_NEGATIVE_X, VoxelBlockyModel.SIDE_POSITIVE_X, VoxelBlockyModel.SIDE_NEGATIVE_Z, VoxelBlockyModel.SIDE_POSITIVE_Z]
			b[fronts[way_of(id)]] = BlockTextures.Tile.BOOKS
			return b
		TOADSTOOL:
			return _log_tiles(all.call(BlockTextures.Tile.TOADSTOOL_SIDE), BlockTextures.Tile.TOADSTOOL_TOP)
		ARMCHAIR:
			return all.call(BlockTextures.Tile.FABRIC)
		SKYSTONE_LAMP:
			return all.call(BlockTextures.Tile.LAMP)
		WAYSTONE:
			return all.call(BlockTextures.Tile.WAYSTONE)
		PET_POST:
			return all.call(BlockTextures.Tile.PET_POST)
		WIND_CHIMES:
			return all.call(BlockTextures.Tile.WIND_CHIMES)
		AQUARIUM:
			return all.call(BlockTextures.Tile.AQUARIUM)
		HARBOUR_BELL:
			return all.call(BlockTextures.Tile.PLANKS)
		BEACON_LAMP:
			var l: Array[int] = all.call(BlockTextures.Tile.BEACON_LAMP)
			l[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.FROST_BRICKS
			l[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.FROST_BRICKS
			return l
		WINCH:
			return all.call(BlockTextures.Tile.WINCH)
		FROST_BRICKS:
			return all.call(BlockTextures.Tile.FROST_BRICKS)
		AIR_STONE:
			return all.call(BlockTextures.Tile.AIR_STONE)
		WIND_TOWER:
			return all.call(BlockTextures.Tile.STONE_BRICKS)
		LIGHT_DOOR, LIGHT_DOOR_OPEN:
			return all.call(BlockTextures.Tile.LIGHT_DOOR)
		LIGHT_LIFT, LIGHT_LIFT_ON:
			return all.call(BlockTextures.Tile.LIGHT_LIFT if id == LIGHT_LIFT else BlockTextures.Tile.LIGHT_LIFT_ON)
		WEATHER_VANE:
			return all.call(BlockTextures.Tile.WEATHER_VANE)
		SIGN, WALL_SIGN:
			return all.call(BlockTextures.Tile.SIGN)
		RUG_RED:
			return all.call(BlockTextures.Tile.RUG_RED)
		RUG_VIOLET:
			return all.call(BlockTextures.Tile.RUG_VIOLET)
		RUG_GREEN:
			return all.call(BlockTextures.Tile.RUG_GREEN)
		PET_BED:
			var c: Array[int] = all.call(BlockTextures.Tile.CAT_BED_SIDE)
			c[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.PET_BED_TOP
			return c
		FENCE, GATE, GATE_OPEN, GATE_SWUNG, CHAIR, TABLE:
			return all.call(BlockTextures.Tile.PLANKS)
		LADDER:
			return all.call(BlockTextures.Tile.LADDER)
		TORCH:
			return all.call(BlockTextures.Tile.TORCH)
		DOOR, DOOR_OPEN:
			var d: Array[int] = all.call(BlockTextures.Tile.DOOR_BOTTOM)
			d[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.PLANKS
			d[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			return d
		DOOR_MIRRORED, DOOR_MIRRORED_OPEN:
			var d: Array[int] = all.call(BlockTextures.Tile.DOOR_BOTTOM_MIRRORED)
			d[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.PLANKS
			d[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			return d
		DOOR_TOP, DOOR_OPEN_TOP, DOOR_MIRRORED_TOP, DOOR_MIRRORED_OPEN_TOP:
			var t: Array[int] = all.call(BlockTextures.Tile.DOOR_TOP)
			t[VoxelBlockyModel.SIDE_POSITIVE_Y] = BlockTextures.Tile.PLANKS
			t[VoxelBlockyModel.SIDE_NEGATIVE_Y] = BlockTextures.Tile.PLANKS
			return t
	return all.call(BlockTextures.Tile.STONE)


## The bark of a standing log -> the same on its side.
const LYING_BARK := {BlockTextures.Tile.LOG_SIDE: BlockTextures.Tile.LOG_LYING, BlockTextures.Tile.BIRCH_SIDE: BlockTextures.Tile.BIRCH_LYING,
	BlockTextures.Tile.PINE_SIDE: BlockTextures.Tile.PINE_LYING, BlockTextures.Tile.ELDER_SIDE: BlockTextures.Tile.ELDER_LYING,
	BlockTextures.Tile.PALM_SIDE: BlockTextures.Tile.PALM_LYING}


## `sides` with `top` on the top and bottom faces (a log: bark around, rings at the ends).
static func _log_tiles(sides: Array[int], top: int) -> Array[int]:
	sides[VoxelBlockyModel.SIDE_POSITIVE_Y] = top
	sides[VoxelBlockyModel.SIDE_NEGATIVE_Y] = top
	return sides


## What the shader is told about each kind that moves in the wind.
const SWAY := {Kind.PLANT: "#define SWAY 0.085\n#define STANDING", Kind.VINE: "#define SWAY 0.05\n#define HANGING"}


## The atlas rows of every kind of leaves, filled up to the shader's 8 with -1.
static func leaf_rows() -> PackedInt32Array:
	var out := PackedInt32Array()
	for id: int in COLORS:
		if is_leaves(id):
			out.append(tiles_for(id)[0])
	while out.size() < 8:
		out.append(-1)
	return out


## S7-15: how hard the wind blows on everything that grows (1: a light breeze).
static func set_wind(strength: float) -> void:
	for m in last_materials:
		m.set_shader_parameter("wind", strength)


## The block material: the shared atlas through block.gdshader, compiled for `kind` (a Kind):
## OPAQUE for solid blocks, GLASS (see-through, defines SEE_THROUGH), CUTOUT for plants (defines
## CUTOUT, drawn from both sides).
static func material(kind: int) -> ShaderMaterial:
	var code := (load(SHADER_PATH) as Shader).code
	if SWAY.has(kind):
		code = code.replace("shader_type spatial;", "shader_type spatial;\n" + String(SWAY[kind]))
	match kind:
		Kind.OPAQUE:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define TINT\n#define RUSTLE")
		Kind.GLASS:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define SEE_THROUGH")
		Kind.CUTOUT, Kind.PLANT, Kind.VINE:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define CUTOUT\n#define TINT")
		Kind.GLOW:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define CUTOUT\n#define GLOW")
		Kind.WATER, Kind.SURF:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define SEE_THROUGH\n#define WATER" + ("\n#define SURF" if kind == Kind.SURF else ""))
			code = code.replace("render_mode cull_back;", "render_mode cull_disabled, depth_draw_always;")
	var shader := Shader.new()
	shader.code = code
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("atlas", BlockTextures.atlas())
	mat.set_shader_parameter("variants", BlockTextures.VARIANTS)
	if kind in [Kind.OPAQUE, Kind.CUTOUT, Kind.PLANT, Kind.VINE]:  # (S5-5: tall grass and bushes match the ground)
		mat.set_shader_parameter("tint_mask", BlockTextures.tint_mask())
	if kind == Kind.OPAQUE:
		mat.set_shader_parameter("leaf_rows", leaf_rows())
		mat.set_shader_parameter("earth_rows", PackedInt32Array([BlockTextures.Tile.GRASS_SIDE, BlockTextures.Tile.DIRT, BlockTextures.Tile.STONE, BlockTextures.Tile.MOSS_SIDE]))
	last_materials.append(mat)
	return mat
