class_name TerrainGenerator
extends RefCounted
## Deterministic terrain from a seed. Pure functions, no scene or Voxel Tools dependency, so it can
## be tested headless and used identically by host, clients, and (later) a dedicated server.
##
## VERSIONS. Edits are stored on top of this terrain, so a world must always be built by the terrain
## version that made it. Every world records its version (saves: terrain_version; joining players
## learn it in `welcome`), and the game keeps every version from OLDEST_SUPPORTED to VERSION working:
## `version` is the one in use for the current world (use_version()).
##
## To change the terrain: bump VERSION, put every change behind `if version >= <new VERSION>:` so older
## versions give exactly what they gave before, add golden values for the new version in
## tests/test_terrain.gd (never edit an old version's), keep MultiplayerManager.TERRAIN_VERSION equal
## to VERSION and bump MultiplayerManager.PROTOCOL_VERSION. Dropping an old version (raising
## OLDEST_SUPPORTED) makes its worlds unopenable: don't, unless you mean to.
##
## Version 2, Sunlit Meadows: broad rolling hills with small bumps, groves of round-topped trees,
## patches of wildflowers, and a clear meadow around the world origin where players start.
## Version 3: hand-built structures (StructurePlacer, data/structures/): the watchtower, on ground
## flattened under it, with no trees close by. height_at() is unchanged (it is the natural ground).
## Version 4 (Spike 3): a biome map (grove_weight) adds the Ancient Grove: moss ground, ferns,
## glowcaps and giant elderwood trees with young ones between them. Meadow trees come in kinds and
## many heights: broad oaks, birches in small clusters, pines on the higher hills. Heights are
## unchanged. Version 3 worlds keep exactly their v3 ground (every v4 change checks `version >= 4`).
## Version 5 (Spike 4, built up over S4-4 to S4-11 and released once): still water (WATER) up to
## SEA_LEVEL, rivers, the Highlands, waterfalls, paths, enchanted groves and landmarks. S4-4 added the
## sea level and the water block; S4-5 lakes, rivers and sandy shores (only ever lowering the ground,
## and never within DRY_RADIUS of the origin, so spawn and the watchtower stay as in v4).
## Version 6 (Spike 5, built up over S5-2 to S5-6 and released once, in S5-6, with berry bushes and water
## lilies): fixed now, like the others. S5-4 built the old cities of Ruinwood (Ruins); S5-5
## floating rock (SkyIslands), and ponds, logs, boulders, ground cover and hanging gardens (Wilds). S5-3 carved the seas and shaped their shores (Coast). S5-2 added the Coastal Reaches and Ruinwood to the biome map and
## places spread over the whole world (Regions).
## Version 7 (S5-11): lighthouse ruins on the headlands and hidden grottoes in the cliffs (Grottoes). It only
## adds these: everywhere else the land is version 6's.
## Version 8 (S5-12): villages (Villages), on ground levelled for them, and no other change but that an old
## landmark in the same square of the Highlands or the coast may have given way to one.
## Version 9 (S5-36): the halls under Ruinwood's old cities (Catacombs). It only adds to version 8, so a world
## made with that is given them when it is opened (WorldSave.with_catacombs), except where someone has built.
## Version 10 (S7-9): hedge mazes in the meadows and groves (Mazes). It only adds to version 9, in the same way.
## Version 11 (S8-2): natural caves in the meadows, groves and mountains (Caves). It only adds to version 10, in the same way.
## Version 12 (S8-12): veins of coal and iron deep in the rock (Ores). They only take the place of plain stone, so every world of
## version 8 or later is given them when it is opened.
##
## Version 13 (S14-3): the Hollow King's hall under the halls of the old cities (ThroneHalls). It only adds to version 12.
##
## Version 14 (S22-1): Lightspire, an island in the middle of the first sea (Lightspire). Nothing but open sea is changed.
##
## Version 15 (S23-2): the Storm Isles (StormIsles), high up in open air. No ground is changed.
##
## Version 16 (S24-1): Bellhaven, a city under a dome on the bed of the open sea (Bellhaven). Nothing but open sea is changed.
##
## Version 17 (S25-1): Hoarfell, a mountain of ice in the open sea (Hoarfell). Nothing but open sea is changed.
##
## Version 18 (S27-1): Sandhallow, dunes over a buried city in the open sea (Sandhallow). Nothing but open sea is changed.
##
## Version 19 (S28-1): Underhaven, caverns below -64, where no world had anything yet (Underhaven), and the ways down to them (DeepWays).
##
## Version 20 (S28-2): the other countries of Underhaven, its ores, crevasses and hidden holes (DeepLands); woods stay woods where somebody has changed anything down there.
##
## The next version can be built up the same way: raise DRAFT_VERSION alone (only use_draft() turns it on,
## and no save or guest can use it), and to release it raise VERSION and add its golden values.

## The newest terrain version: new worlds are made with it.
const VERSION := 20
## The version being built, or VERSION when none is. Not a supported version until VERSION reaches it.
const DRAFT_VERSION := 20
## The oldest version this game can still build. Worlds from before it (v1, v2: Spike 1 and the first
## Spike 2 builds) are refused with a clear message.
const OLDEST_SUPPORTED := 3
const BASE_HEIGHT := 28
## How far the broad hills rise and fall from BASE_HEIGHT, and the small bumps on top of them.
const HILL_AMPLITUDE := 9.0
const BUMP_AMPLITUDE := 2.0

const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const LOG := 6
const LEAVES := 7
const FLOWER := 9
## Version 5: sand on shores and lake and river beds (also an ordinary block: BlockLibrary.SAND).
const SAND := 8
# Version 4 blocks (BlockLibrary draws them; items in data/items.json).
const BIRCH_LOG := 15
const BIRCH_LEAVES := 16
const PINE_LOG := 17
const PINE_NEEDLES := 18
const ELDER_LOG := 19
const ELDER_LEAVES := 20
const MOSS := 21
const FERN := 22
const GLOWCAP := 23
## Version 5: still water. See-through, no collision; cannot be broken or placed by hand (yet).
const WATER := 83
## Falling water (S4-8): looks like a waterfall; like WATER otherwise.
const WATERFALL := 87
## Paths (S4-9): packed dirt, and the worn stone of the old road.
const PATH := 88
const ROAD := 89
## Enchanted groves (S4-10): the silver-leaved trees ringing each glade.
const SILVER_LEAVES := 90
## The coast (S5-3): sea stone, sand full of shells, beach grass, driftwood logs lying along x (95) or
## z (96), sea glass, and the water that breaks on a beach (white with foam; WATER otherwise).
const SEA_STONE := 92
const SHELL_SAND := 93
const BEACH_GRASS := 94
const DRIFTWOOD := 95
const SEA_GLASS := 97
const SURF := 98
## Ruinwood (S5-4): the stone of the old cities, plain, mossy and carved, and vines hanging on a wall (one
## id for each side the wall is on, BlockLibrary.DIRS).
const CITY_STONE := 99
const MOSSY_CITY_STONE := 100
const CARVED_STONE := 101
const VINES := 102  # 102-105
## The wilds (S5-5): tall grass, reeds, leafy bushes, mossy fallen logs lying along x (109) or z (110), and
## vines in flower (facing as VINES).
const TALL_GRASS := 106
const REEDS := 107
const BUSH := 108
const FALLEN_LOG := 109
const FLOWERING_VINES := 111  # 111-114
## S5-6: a berry bush with its berries picked and with ripe ones (PlantGrower ripens them), and water
## lilies, which lie on the cell above still water.
const BERRY_BUSH := 115
const RIPE_BERRY_BUSH := 116
const WATER_LILY := 117
## Highlands (S4-7): snow on the peaks and the rare skystone in cliff faces.
const SNOW := 85
const SKYSTONE := 86
## Coal and iron in the rock (S8-12).
const COAL_ORE := 217
const IRON_ORE := 218
## The flower of the sky islands (S8-13). Never made here: Cloudbells grows them.
const CLOUDBELL := 219
## Lightspire (S22-1): its turf, stone and bricks, crystal and shards that burn or are dark, the veins in its ground, the heartstone at the
## foot of a spire, and a lamp to make.
const GLIMMER_TURF := 257
const SPIRESTONE := 258
const LIGHT_CRYSTAL := 259
const DARK_CRYSTAL := 260
const LIGHT_SHARDS := 261
const DARK_SHARDS := 262
const LIGHT_VEIN := 263
const DULL_VEIN := 264
const HEARTSTONE := 265
const HEARTSTONE_LIT := 266
const CRYSTAL_LAMP := 267
const SPIRE_BRICKS := 268
## Bellhaven (S24-1): three corals, and what the city under the sea is built of.
const CORAL_RED := 277
const CORAL_GOLD := 278
const CORAL_VIOLET := 279
const PEARL_BRICKS := 280
const TIDE_GLASS := 281
const BRASS := 282
const PEARL_LAMP := 283
## Hoarfell (S25-1): old ice, ice that no hook holds in, the rock of the mountain, an iron ring in it, and snow deep enough to fall into.
const BLUE_ICE := 287
const GLASS_ICE := 288
const FROST_STONE := 289
const ICE_RING := 290
const SOFT_SNOW := 291
## Sandhallow (S27-1): what its rocks and its city are made of, and what grows there.
const SANDSTONE := 302
const SAND_BRICKS := 303
const CARVED_SAND := 304
const SUN_TILE := 305
const PALM_LOG := 306
const PALM_LEAVES := 307
const CACTUS := 308
const FRUIT_CACTUS := 325  # S27-5: the same with fruit on its tip
const DRY_BUSH := 309
const SUN_LAMP := 310
## Underhaven (S28-1): its rock and its soil (no grass spreads onto that), the pale crust that glows on it, and its giant mushrooms.
const DEEP_STONE := 329
const DARK_LOAM := 330
const PALE_CRUST := 331
const SHROOM_STEM := 332
const CAP_BLUE := 333
const CAP_VIOLET := 334
const CAP_AMBER := 335
const GILLS := 336
const THREADCAP := 337
const LIGHT_THREAD := 338  # hangs from the roof
## The other countries of Underhaven (S28-2): crystal that rings, rock and ash where it is hot, the fire that runs there, two ores, and ground that gives way.
const RING_CRYSTAL := 339
const ROSE_CRYSTAL := 340
const EMBER_ROCK := 341
const ASH := 342
const EMBER_FLOW := 343
const MOONSILVER_ORE := 344
const SUNSTONE_ORE := 345
const CRACKED_CRUST := 346
## S28-3: what the lampwrights built of, their great lamps (dark, and burning), and the hatch that leads down from home (DeepDoors).
const DEEP_BRICKS := 347
const CARVED_DEEP := 348
const DEEP_LAMP := 349
const DEEP_LAMP_LIT := 350
const DEEP_DOOR := 351
## Version 5: open low ground fills with still water up to this height (S4-5 on).
const SEA_LEVEL := 22

# --- Version 5: water (S4-5) ---
## No water or sand within DRY_RADIUS of the origin (the spawn meadow and the watchtower); lakes and
## rivers fade in between it and DRY_EDGE.
const DRY_RADIUS := 70.0
const DRY_EDGE := 100.0
## Lakes: hollows where the lake noise is high. Every world also has a first lake this far from the
## origin, on the far side from the first grove, so one is always a short walk away.
const LAKE_FREQUENCY := 0.004
const FIRST_LAKE_DISTANCE := 120.0
const FIRST_LAKE_RADIUS := 26.0
## How deep a lake gets below the sea level, at most.
const LAKE_DEPTH := 5.0
## Rivers run along one value of a winding noise, chosen so the first river flows through the first
## lake. Their channel is RIVER_DEPTH below the sea level and about RIVER_BED wide (in noise units:
## some 5 blocks), in a valley RIVER_VALLEY wide whose banks slope up from just above the water.
const RIVER_FREQUENCY := 0.0022
const RIVER_DEPTH := 2.0
const RIVER_BED := 0.012
const RIVER_VALLEY := 0.06

# --- Version 5: the Highlands (S4-7) ---
## The biome map of the Highlands: mountain country a few hundred blocks across.
const HIGHLAND_FREQUENCY := 0.0028
## No Highlands nearer the origin than this (they fade in over the next HIGHLANDS_FADE blocks).
const HIGHLANDS_CLEAR := 120.0
const HIGHLANDS_FADE := 50.0
## Every world has Highlands centred this far from the origin (a quarter turn from the first grove),
## with a peak at their middle FIRST_PEAK_HEIGHT above the meadow, sloping away over FIRST_PEAK_RADIUS.
const FIRST_HIGHLANDS_DISTANCE := 230.0
const FIRST_HIGHLANDS_RADIUS := 100.0
const FIRST_PEAK_HEIGHT := 74.0
const FIRST_PEAK_RADIUS := 95.0
## Mountains: lifted MOUNTAIN_LIFT, plus ridges up to MOUNTAIN_RIDGES more, where fully Highlands.
const MOUNTAIN_LIFT := 14.0
const MOUNTAIN_RIDGES := 40.0
## Cliffs: where the cliff noise says so, mountainsides rise in shelves CLIFF_STEP high.
const CLIFF_STEP := 6.0
## Above TREELINE the ground is bare rock and no trees grow; above SNOW_LINE it is snow.
const TREELINE := 70
const SNOW_LINE := 82

# --- Version 5: waterfalls (S4-8) ---
## The first Highlands have a waterfall this far from their peak, on the side facing spawn: a stream
## runs down a channel to a cliff FALL_DROP high and falls into a pool. Behind the falling water is a
## nook (the falls_nook structure).
const FALL_DISTANCE := 40
const FALL_DROP := 14
## The falling water, the stream and the nook are 2 * FALL_HALF_WIDTH + 1 blocks wide.
const FALL_HALF_WIDTH := 2
const FALL_STREAM := 14  # how far the stream runs back from the edge
const FALL_POOL := 7  # how far the pool reaches out from the cliff
const FALL_BASIN := 11  # the open ground around the pool
const FALL_SIDES := 9  # half the width of the basin
const FALL_GULLY := 60  # a ravine runs this far out from the cliff, gently down: the way in on foot
const NOOK_DEPTH := 5

# --- Version 6: the coast and Ruinwood (S5-2) ---
## Seas come again and again across the world, some thousand blocks apart. None nearer the origin than
## SEA_CLEAR (they fade in by SEA_FULL), but for the first sea: every world has one centred
## FIRST_SEA_DISTANCE away (opposite the first Highlands), FIRST_SEA_RADIUS wide.
const SEA_FREQUENCY := 0.0009
const SEA_AT := 0.24
const SEA_CLEAR := 420.0
const SEA_FULL := 620.0
const FIRST_SEA_DISTANCE := 640.0
const FIRST_SEA_RADIUS := 270.0
## The coast reaches this far inland, fading in over COAST_FADE blocks.
const COAST_WIDTH := 50.0
const COAST_FADE := 40.0
## Ruinwood: patches a few hundred blocks across, likeliest on the skirts of the Highlands. Every world
## has one centred FIRST_RUINWOOD_DISTANCE away, between the first Highlands and the first lake.
const RUINWOOD_FREQUENCY := 0.0034
const RUINWOOD_CLEAR := 200.0
const FIRST_RUINWOOD_DISTANCE := 300.0
const FIRST_RUINWOOD_RADIUS := 80.0

## Tree kinds -> [trunk block, leaf block].
const TREE_BLOCKS := {
	"oak": [LOG, LEAVES],
	"birch": [BIRCH_LOG, BIRCH_LEAVES],
	"pine": [PINE_LOG, PINE_NEEDLES],
	"elder": [ELDER_LOG, ELDER_LEAVES],
	"palm": [PALM_LOG, PALM_LEAVES],  # (from a sapling; its shape: Sandhallow.palm_cells)
	"shroom_blue": [SHROOM_STEM, CAP_BLUE], "shroom_violet": [SHROOM_STEM, CAP_VIOLET], "shroom_amber": [SHROOM_STEM, CAP_AMBER],  # (S28-5; their shape: Underhaven.shroom_cells)
	"silver": [BIRCH_LOG, SILVER_LEAVES],  # v5: the ring around an enchanted grove (Glades)
}

# --- Version 4: biomes and trees ---
## The biome map's scale: groves are a few hundred blocks across.
const GROVE_FREQUENCY := 0.0045
## The spawn meadow: no grove within this distance of the origin (the watchtower stands inside it).
const SPAWN_MEADOW_RADIUS := 80.0
## Every world has a grove centred this far from the origin (in a direction from the seed), so one is
## always a short walk away, whatever the biome noise does.
const FIRST_GROVE_DISTANCE := 135.0
const FIRST_GROVE_RADIUS := 55.0
## Giant elderwood trees: at most one per GIANT_CELL x GIANT_CELL square, in the grove only.
const GIANT_CELL := 16
## Columns this high above BASE_HEIGHT count as "higher hills", where pines grow.
const PINE_HILL := 4

## Trees: at most one per TREE_CELL x TREE_CELL square of columns, with its trunk kept away from the
## square's edges so its crown (radius 2) never crosses into a neighbouring square.
const TREE_CELL := 8
const TREE_MIN_HEIGHT := 4
const TREE_MAX_HEIGHT := 6
## No trees within this many blocks of the origin: players spawn there.
const CLEARING_RADIUS := 12

## The noises one seed uses. An object, not an Array, so worker threads can share it safely.
class Noises:
	extends RefCounted
	var hills: FastNoiseLite
	var bumps: FastNoiseLite
	var groves: FastNoiseLite
	var flowers: FastNoiseLite
	var biomes: FastNoiseLite  # version 4: where the Ancient Grove is
	var lakes: FastNoiseLite  # version 5: hollows that fill with water
	var rivers: FastNoiseLite  # version 5: rivers run where this crosses one value
	var highlands: FastNoiseLite  # version 5: where the Highlands are
	var ridges: FastNoiseLite  # version 5: mountain ridges (ridged noise)
	var cliffs: FastNoiseLite  # version 5: where mountainsides rise in sheer shelves
	var seas: FastNoiseLite  # version 6: where the seas are
	var ruinwood: FastNoiseLite  # version 6: where Ruinwood grows

## The terrain version of the world being played (see VERSIONS above). Set with use_version() before
## the world's terrain is built; worker threads only read it.
static var version := VERSION
static var _noise_cache: Dictionary = {}
## Voxel Tools worker threads call height_at()/block_at() while the main thread may add a new seed
## to the cache, so every cache access is locked. (Does not affect the generated terrain.)
static var _cache_mutex := Mutex.new()


# Version 6 asks for the same column's sea, ground and mountains many times over (its own, its trees',
# its neighbours'). The last few thousand answers are kept: two halves, the older dropped when the newer
# is full. Nothing depends on what is in here but speed.
const MEMO_HALF := 80000
static var _memo_new: Dictionary = {}  # Vector4i(seed, x, z, version * 8 + what) -> answer
static var _memo_old: Dictionary = {}
static var _memo_mutex := Mutex.new()


## Not const: a const list read by several threads at once can give the wrong entry (Godot 4.4), and the
## terrain is made on many threads.
static var SPRING_SIDES: Array[Vector2i] = [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]
static var COAST_PARTS: Array[String] = ["under", "rock_block", "cave", "cave_plant", "surf"]


static func _recall(key: Vector4i) -> Variant:
	_memo_mutex.lock()
	var v: Variant = _memo_new.get(key)
	if v == null:
		v = _memo_old.get(key)
		if v != null:
			_memo_new[key] = v
	_memo_mutex.unlock()
	return v


static func _remember(key: Vector4i, value: Variant) -> Variant:
	_memo_mutex.lock()
	if _memo_new.size() >= MEMO_HALF:
		_memo_old = _memo_new
		_memo_new = {}
	_memo_new[key] = value
	_memo_mutex.unlock()
	return value


## True if this game can build terrain version `v`.
static func supports(v: Variant) -> bool:
	return v is int and v >= OLDEST_SUPPORTED and v <= VERSION


## Builds terrain as version `v` from now on (a supported version; anything else is refused and
## returns false). Call before the world's terrain is generated.
static func use_version(v: int) -> bool:
	if not supports(v):
		push_error("TerrainGenerator: version %d is not supported" % v)
		return false
	version = v
	return true


## Builds terrain as the version still being made (DRAFT_VERSION) from now on: for tests and scripts.
## Its worlds must never be saved or shared: the draft changes until it is released.
static func use_draft() -> void:
	version = DRAFT_VERSION


## Height of the ground (the grass block) at column x, z.
static func height_at(world_seed: int, x: int, z: int) -> int:
	if version < 5:
		return height_before_paths(world_seed, x, z)
	var key := Vector4i(world_seed, x, z, version * 8 + 7)
	var known: Variant = _recall(key)
	return known if known != null else _remember(key, _height_with_lands(world_seed, x, z))


static func _height_with_lands(world_seed: int, x: int, z: int) -> int:
	var h := _height_with_paths(world_seed, x, z)
	if version >= 16:
		h = Bellhaven.ground(world_seed, x, z, h)
	if version >= 17:
		h = Hoarfell.ground(world_seed, x, z, h)
	return Sandhallow.ground(world_seed, x, z, h) if version >= 18 else h


## S24-1: the same without Bellhaven's basin, which is dug where this is deep enough.
static func sea_bed(world_seed: int, x: int, z: int) -> int:
	return _height_with_paths(world_seed, x, z)


## height_at() if some thread has asked for it lately, else null: for the main thread, which must not wait for new land (S22-3).
static func known_height(world_seed: int, x: int, z: int) -> Variant:
	return _recall(Vector4i(world_seed, x, z, version * 8 + 7))


static func _height_with_paths(world_seed: int, x: int, z: int) -> int:
	if version >= 5:
		var route := PathPlanner.at(world_seed, x, z)
		if not route.is_empty():
			return route.h  # v5: a path or the old road, its ground evened out
		var pond := Wilds.pond_at(world_seed, x, z)
		if not pond.is_empty():
			return pond.bed  # v6: a meadow pond
	return height_before_paths(world_seed, x, z)


## The ground at x, z before paths are laid (the same as height_at() before version 5). Structures
## and the paths themselves are worked out from this.
static func height_before_paths(world_seed: int, x: int, z: int) -> int:
	if version >= 5:
		return Villages.levelled(world_seed, x, z, _falls_carve(world_seed, x, z, _ground_before_falls(world_seed, x, z)))
	return _ground_before_falls(world_seed, x, z)


## The ground at x, z before waterfalls are cut into it (all of it before version 5).
## (`caves` false: before sea caves are cut and city hearts levelled too; only Coast and Ruins ask for
## that, to choose where those go.)
static func _ground_before_falls(world_seed: int, x: int, z: int, caves: bool = true) -> int:
	if version < 6:
		return _work_out_ground(world_seed, x, z, caves)
	var key := Vector4i(world_seed, x, z, version * 8 + (1 if caves else 2))
	var known: Variant = _recall(key)
	return known if known != null else _remember(key, _work_out_ground(world_seed, x, z, caves))


static func _work_out_ground(world_seed: int, x: int, z: int, caves: bool) -> int:
	if version >= 14 and Lightspire.on(world_seed, x, z):
		return Lightspire.ground(world_seed, x, z)
	var n := _noises_for(world_seed)
	var hills: float = n.hills.get_noise_2d(float(x), float(z)) * HILL_AMPLITUDE
	var bumps: float = n.bumps.get_noise_2d(float(x), float(z)) * BUMP_AMPLITUDE
	var city := ruinwood_weight(world_seed, x, z)  # 0 before version 6
	hills *= 1.0 - 0.65 * city  # the old cities stand on gentler ground
	bumps *= 1.0 - 0.8 * city
	var h := BASE_HEIGHT + roundi(hills + bumps)
	if version >= 5:
		var hw := highland_weight(world_seed, x, z)
		var lift := _mountain(world_seed, n, x, z, hw, float(BASE_HEIGHT) + hills + bumps)
		h += roundi(lift)
		var carve := _water_carve(world_seed, n, x, z, float(BASE_HEIGHT) + hills + bumps + lift, hw)
		if carve < h:
			h = roundi(carve)  # lakes and rivers only ever lower the ground
		if version >= 6:
			var s := out_to_sea(world_seed, x, z)
			if s > -Coast.INLAND:
				var r := absf(n.rivers.get_noise_2d(float(x), float(z)) - _river_value(world_seed, n))
				var valley := 1.0 - smoothstep(RIVER_BED, RIVER_VALLEY, r)
				h = Coast.shape(world_seed, x, z, h, valley) if caves else Coast._raw(world_seed, x, z, h, valley, s)
			if caves and city > 0.0:
				return Ruins.levelled(world_seed, x, z, h)
	return h


## Version 5: the ground at x, z after lakes and river valleys are carved into land whose natural
## height is `natural` (a float). Never above `natural`; equal to it within DRY_RADIUS of the origin.
static func _water_carve(world_seed: int, n: Noises, x: int, z: int, natural: float, hw: float) -> float:
	var p := Vector2(x, z)
	var dry := smoothstep(DRY_RADIUS, DRY_EDGE, p.length())
	if dry <= 0.0:
		return natural
	var lake := smoothstep(0.45, 0.7, n.lakes.get_noise_2d(p.x, p.y))
	var high := 1.0 - smoothstep(0.2, 0.6, hw)  # no lakes or rivers up there (yet)
	lake *= high
	var d := p.distance_to(first_lake_center(world_seed))
	lake = maxf(lake, 1.0 - smoothstep(FIRST_LAKE_RADIUS * 0.45, FIRST_LAKE_RADIUS, d))
	var g := lerpf(natural, SEA_LEVEL - 1.0 - LAKE_DEPTH * lake, lake)
	var r := absf(n.rivers.get_noise_2d(p.x, p.y) - _river_value(world_seed, n))
	var valley := (1.0 - smoothstep(RIVER_BED, RIVER_VALLEY, r)) * high  # banks slope down to just above the water
	var bed := (1.0 - smoothstep(RIVER_BED * 0.4, RIVER_BED, r)) * high  # the channel itself
	var banks := minf(natural, lerpf(natural, SEA_LEVEL + 1.0, valley))
	g = minf(g, lerpf(banks, SEA_LEVEL - RIVER_DEPTH, bed))
	return lerpf(natural, minf(g, natural), dry)


## The value of the river noise the rivers follow: the one at the first lake's middle.
static func _river_value(world_seed: int, n: Noises) -> float:
	var c := first_lake_center(world_seed)
	return n.rivers.get_noise_2d(c.x, c.y)


## Version 5: the middle of the lake every world has near its spawn (opposite the first grove).
static func first_lake_center(world_seed: int) -> Vector2:
	var angle := roll(world_seed, 9101, 77) * TAU + PI
	return Vector2(cos(angle), sin(angle)) * FIRST_LAKE_DISTANCE


## Version 5: how much column x, z belongs to the Highlands, 0 (none) to 1 (deep in the mountains). They
## are where this is above 0.5. Always 0 before version 5 and within HIGHLANDS_CLEAR of the origin.
static func highland_weight(world_seed: int, x: int, z: int) -> float:
	if version < 6:
		return _highland_weight(world_seed, x, z)
	var key := Vector4i(world_seed, x, z, version * 8 + 3)
	var known: Variant = _recall(key)
	return known if known != null else _remember(key, _highland_weight(world_seed, x, z))


static func _highland_weight(world_seed: int, x: int, z: int) -> float:
	if version < 5 or Lightspire.on(world_seed, x, z) or Hoarfell.on(world_seed, x, z) or Sandhallow.on(world_seed, x, z):
		return 0.0
	var p := Vector2(x, z)
	var edge := smoothstep(HIGHLANDS_CLEAR, HIGHLANDS_CLEAR + HIGHLANDS_FADE, p.length())
	if edge <= 0.0:
		return 0.0
	var n := _noises_for(world_seed)
	var w := smoothstep(0.2, 0.45, n.highlands.get_noise_2d(p.x, p.y))
	if version >= 6:  # the first Ruinwood has its place to itself
		w *= smoothstep(FIRST_RUINWOOD_RADIUS, FIRST_RUINWOOD_RADIUS * 1.5, p.distance_to(first_ruinwood_center(world_seed)))
	var d := p.distance_to(first_highlands_center(world_seed))
	w = maxf(w, 1.0 - smoothstep(FIRST_HIGHLANDS_RADIUS * 0.5, FIRST_HIGHLANDS_RADIUS, d))
	if version >= 6:
		w *= 1.0 - coast_weight(world_seed, x, z)  # the mountains come down to the sea
	return w * edge


## Version 5: true if column x, z is in the Highlands.
static func is_highlands(world_seed: int, x: int, z: int) -> bool:
	return highland_weight(world_seed, x, z) > 0.5


## Version 5: the middle of the Highlands every world has (a quarter turn from the first grove). Its
## highest peak stands here.
static func first_highlands_center(world_seed: int) -> Vector2:
	var angle := roll(world_seed, 9101, 77) * TAU + PI / 2.0
	return Vector2(cos(angle), sin(angle)) * FIRST_HIGHLANDS_DISTANCE


## Version 5: the top of Highlands column x, z (ground height `h`, Highlands weight `hw`):
## {ground: GRASS, STONE or SNOW, steep: how far the ground drops to its lowest neighbour,
## sky: Vector2i(first, last) y of skystone in its cliff face (none if first > last)}.
static func highland_surface(world_seed: int, x: int, z: int, h: int, hw: float) -> Dictionary:
	var low := mini(mini(height_at(world_seed, x + 1, z), height_at(world_seed, x - 1, z)),
		mini(height_at(world_seed, x, z + 1), height_at(world_seed, x, z - 1)))
	var steep := h - low
	var r := _unit(_hash(world_seed ^ 0x3c6ef372, x, z))
	var n := _noises_for(world_seed)
	var outcrop := hw > 0.5 and n.groves.get_noise_2d(x * 1.7, z * 1.7) > 0.4
	var ground := GRASS
	if h >= SNOW_LINE - 2 + int(r * 4.0) and steep < 4:
		ground = SNOW
	elif steep >= 3 or outcrop or h >= TREELINE + int(r * 5.0):
		ground = STONE
	var sky := Vector2i(1, 0)
	if steep >= 4 and _unit(_hash(world_seed ^ 0x5c7a11, floori(x / 4.0), floori(z / 4.0))) < 0.05:
		sky = Vector2i(maxi(low + 1, h - 4), h - 1)
	return {"ground": ground, "steep": steep, "sky": sky}


## The way the wind leans the Highland pines (one of the four flat directions, from the seed).
static func wind_lean(world_seed: int) -> Vector2i:
	var ways: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	return ways[int(roll(world_seed, 4242, 7) * 4.0) % 4]


## Version 6: how far column x, z is out to sea, roughly in blocks: above 0 is sea, below 0 is that far
## inland. -INF before version 6.
static func out_to_sea(world_seed: int, x: int, z: int) -> float:
	if version < 6:
		return -INF
	var key := Vector4i(world_seed, x, z, version * 8)
	var known: Variant = _recall(key)
	return known if known != null else _remember(key, _out_to_sea(world_seed, x, z))


static func _out_to_sea(world_seed: int, x: int, z: int) -> float:
	var n := _noises_for(world_seed)
	var p := Vector2(x, z)
	var v := _sea_value(n, p)
	if v > -0.9:
		# From the noise to blocks: divide by how steeply it climbs here (over 16 blocks).
		var slope := Vector2(_sea_value(n, p + Vector2(16, 0)) - v, _sea_value(n, p + Vector2(0, 16)) - v).length() / 16.0
		v /= maxf(slope, 0.0014)
	else:
		v *= 700.0  # far from any shore
	var wobble: float = n.bumps.get_noise_2d(p.x * 0.3, p.y * 0.3) * 30.0  # the first shore is no perfect circle
	var first := FIRST_SEA_RADIUS + wobble - p.distance_to(first_sea_center(world_seed))
	var out := maxf(v, first)
	return minf(out, Lightspire.shore(world_seed, x, z)) if version >= 14 else out


## Above 0 at sea, before the first sea is added: the sea noise, held down near spawn.
static func _sea_value(n: Noises, p: Vector2) -> float:
	return n.seas.get_noise_2d(p.x, p.y) - SEA_AT - 1.2 * (1.0 - smoothstep(SEA_CLEAR, SEA_FULL, p.length()))


## Version 6: how much column x, z belongs to the Coastal Reaches (the sea, its shore and a strip
## inland), 0 to 1. The coast is where this is above 0.5. Always 0 before version 6.
static func coast_weight(world_seed: int, x: int, z: int) -> float:
	if version < 6:
		return 0.0
	return smoothstep(-COAST_WIDTH - COAST_FADE * 0.5, -COAST_WIDTH + COAST_FADE * 0.5, out_to_sea(world_seed, x, z))


## Version 6: the middle of the sea every world has (opposite the first Highlands).
static func first_sea_center(world_seed: int) -> Vector2:
	var angle := roll(world_seed, 9101, 77) * TAU - PI / 2.0
	return Vector2(cos(angle), sin(angle)) * FIRST_SEA_DISTANCE


## Version 6: how much column x, z belongs to Ruinwood, 0 to 1 (it is where this is above 0.5). Always
## 0 before version 6. The coast and the Highlands win over it; it wins over the grove.
static func ruinwood_weight(world_seed: int, x: int, z: int) -> float:
	if version < 6:
		return 0.0
	var key := Vector4i(world_seed, x, z, version * 8 + 4)
	var known: Variant = _recall(key)
	return known if known != null else _remember(key, _ruinwood_weight(world_seed, x, z))


static func _ruinwood_weight(world_seed: int, x: int, z: int) -> float:
	if Lightspire.on(world_seed, x, z) or Hoarfell.on(world_seed, x, z) or Sandhallow.on(world_seed, x, z):
		return 0.0
	var n := _noises_for(world_seed)
	var p := Vector2(x, z)
	var high: float = n.highlands.get_noise_2d(p.x, p.y)
	var skirts := smoothstep(-0.1, 0.1, high) * (1.0 - smoothstep(0.2, 0.35, high))
	var w := smoothstep(0.18, 0.5, n.ruinwood.get_noise_2d(p.x, p.y) + skirts * 0.2)
	w *= smoothstep(RUINWOOD_CLEAR, RUINWOOD_CLEAR + 60.0, p.length())
	var d := p.distance_to(first_ruinwood_center(world_seed))
	w = maxf(w, 1.0 - smoothstep(FIRST_RUINWOOD_RADIUS * 0.6, FIRST_RUINWOOD_RADIUS, d))
	if w <= 0.0:
		return 0.0
	return w * (1.0 - smoothstep(0.0, 0.8, highland_weight(world_seed, x, z))) * (1.0 - coast_weight(world_seed, x, z))


## Version 6: the middle of the Ruinwood every world has.
static func first_ruinwood_center(world_seed: int) -> Vector2:
	var angle := roll(world_seed, 9101, 77) * TAU + PI * 0.75
	return Vector2(cos(angle), sin(angle)) * FIRST_RUINWOOD_DISTANCE


## The biome of column x, z: "highlands", "grove" or "meadow", and from version 6 "coast" (the sea
## too) or "ruinwood"; from version 14 "lightspire", from version 17 "hoarfell", from version 18 "sandhallow".
static func biome_at(world_seed: int, x: int, z: int) -> String:
	if Lightspire.on(world_seed, x, z):
		return "lightspire"
	if Hoarfell.on(world_seed, x, z):
		return "hoarfell"
	if Sandhallow.on(world_seed, x, z):
		return "sandhallow"
	if version >= 6:
		if coast_weight(world_seed, x, z) > 0.5:
			return "coast"
		if ruinwood_weight(world_seed, x, z) > 0.5:
			return "ruinwood"
	if is_highlands(world_seed, x, z):
		return "highlands"
	return "grove" if is_grove(world_seed, x, z) else "meadow"


## Version 5: how far the mountains lift column x, z (Highlands weight `hw`), over ground that would
## otherwise be at `natural`: ridges, the first peak, and in places sheer shelves (cliffs).
static func _mountain(world_seed: int, n: Noises, x: int, z: int, hw: float, natural: float) -> float:
	if hw <= 0.0:
		return 0.0
	var ridge := (n.ridges.get_noise_2d(float(x), float(z)) + 1.0) * 0.5
	var lift := hw * hw * (MOUNTAIN_LIFT + MOUNTAIN_RIDGES * ridge * ridge)
	var d := Vector2(x, z).distance_to(first_highlands_center(world_seed))
	var peak := FIRST_PEAK_HEIGHT * maxf(0.0, 1.0 - d / FIRST_PEAK_RADIUS) + float(BASE_HEIGHT) - natural
	lift = maxf(lift, peak * hw)
	# Cliffs: shelves that rise sharply at the end of each step, where the cliff noise is high.
	var cliff := smoothstep(0.05, 0.3, n.cliffs.get_noise_2d(float(x), float(z))) * smoothstep(0.4, 0.8, hw)
	if cliff > 0.0:
		var steps := lift / CLIFF_STEP
		var k := floorf(steps)
		var shelved := (k + smoothstep(0.7, 1.0, steps - k)) * CLIFF_STEP
		lift = lerpf(lift, shelved, cliff)
	return lift


## Version 5: true if column x, z is under water (its ground below SEA_LEVEL, outside the dry spawn
## area). Older versions have no water.
static func has_water(world_seed: int, x: int, z: int) -> bool:
	return version >= 5 and Vector2(x, z).length() > DRY_RADIUS and height_at(world_seed, x, z) < SEA_LEVEL \
		or not Wilds.pond_at(world_seed, x, z).is_empty()


## Version 5: true if column x, z is water or sandy shore (ground at most one above SEA_LEVEL within two
## blocks of water, outside the dry spawn area): no trees, plants, creatures or memory stones there.
static func is_wet(world_seed: int, x: int, z: int) -> bool:
	return Wilds.pond_near(world_seed, x, z, 2) or _is_shore(world_seed, x, z)


## The same, without ponds (v6), which have grass to their edge.
static func _is_shore(world_seed: int, x: int, z: int) -> bool:
	if version < 5 or Vector2(x, z).length() <= DRY_RADIUS:
		return false
	var h := height_at(world_seed, x, z)
	if h < SEA_LEVEL:
		return true
	if h > SEA_LEVEL + 1:
		return false
	for d: Vector2i in SPRING_SIDES:
		if has_water(world_seed, x + d.x, z + d.y):
			return true
	return false


## Block id at x, y, z.
static func block_at(world_seed: int, x: int, y: int, z: int) -> int:
	if y < Underhaven.FROM and version >= 19:
		return Underhaven.block_at(world_seed, x, y, z)
	return block_in_column(column_at(world_seed, x, z), x, y, z)


## Everything about column x, z that block_in_column() needs, computed once per column:
## {h: natural ground height, top: highest non-air y, tree: tree_in_cell() result or {}, flower: bool,
## site: the StructurePlacer.Placement whose site holds this column, or null}.
static func column_at(world_seed: int, x: int, z: int) -> Dictionary:
	if version >= 4:
		var made := _column_v4(world_seed, x, z)
		var over_halls := version >= 9 and _halls_near(world_seed, x, z)
		var halls := Catacombs.column(world_seed, x, z) if over_halls else {}
		if not halls.is_empty():  # v9: the old city's halls, far below (and their stairwell in its square)
			var part: Dictionary = (made.get("ruin", {}) as Dictionary).duplicate()
			part.merge(halls, true)
			made["ruin"] = part
			made["deep"] = true
		var hall := ThroneHalls.column(world_seed, x, z) if over_halls and version >= 13 else {}
		if not hall.is_empty():  # v13: the Hollow King's hall, under those
			var below: Dictionary = (made.get("ruin", {}) as Dictionary).duplicate()
			below.merge(hall, true)
			made["ruin"] = below
			made["deep"] = true
		if version >= 10:
			Mazes.shape(world_seed, made, x, z)
		if version >= 11:
			Caves.shape(world_seed, made, x, z)
		if version >= 12:
			var ore := Ores.column(world_seed, x, z, int(made.h))
			if not ore.is_empty():
				made["ore"] = ore
		if version >= 15:
			StormIsles.shape(world_seed, made, x, z)
		if version >= 19:
			DeepWays.shape(world_seed, made, x, z)
			made["seed"] = world_seed
		return made
	var h := height_at(world_seed, x, z)
	var tree := tree_in_cell(world_seed, floori(float(x) / TREE_CELL), floori(float(z) / TREE_CELL))
	var top := h
	if not tree.is_empty() and absi(x - int(tree.x)) <= 2 and absi(z - int(tree.z)) <= 2:
		top = maxi(top, int(tree.base) + int(tree.height))
	var site := StructurePlacer.at_column(world_seed, x, z)
	if site != null:
		return {"h": h, "top": site.origin.y + site.structure.size.y - 1, "tree": {}, "flower": false, "site": site}
	var flower := _has_flower(world_seed, x, z)
	if flower:
		top = maxi(top, h + 1)
	return {"h": h, "top": top, "tree": tree, "flower": flower, "site": null}


## Whether one of the old cities' hearts is so near that its halls could be under x, z: asked once for each 16 x 16 columns (S22-3).
static func _halls_near(world_seed: int, x: int, z: int) -> bool:
	var key := Vector4i(world_seed, x >> 4, z >> 4, -(version * 8 + 2))
	var known: Variant = _recall(key)
	return known if known != null else _remember(key, not Ruins.hearts_near(world_seed, Vector2((x >> 4) * 16 + 8, (z >> 4) * 16 + 8), Catacombs.REACH + 12.0).is_empty())


## Block id at x, y, z given that column's column_at() result.
static func block_in_column(col: Dictionary, x: int, y: int, z: int) -> int:
	if y < Underhaven.FROM and col.has("seed"):  # v19
		return Underhaven.block_at(col.seed, x, y, z)
	var h: int = col.h
	if col.has("ruin"):  # v6: a ruin of the old cities, a log, a boulder, vines or floating rock
		var part: Variant = (col.ruin as Dictionary).get(y)
		if part != null:
			return _rock(col, y) if part == STONE and y < h else part  # (a cave's walls have ore in them too)
	var site: StructurePlacer.Placement = col.site
	if site != null and site.structure.overlay:
		# Standing over the ground (S4-11, the bridge ruin): its blocks and carved cells; the rest of its
		# box is the column as generated.
		if y >= site.origin.y and y < site.origin.y + site.structure.size.y:
			var local := Vector3i(x, y, z) - site.origin
			var b := site.structure.block_at(local)
			if b != AIR:
				return b
			if site.structure.carve.has(local):
				return AIR
	elif site != null and site.structure.embedded:
		# Built into the ground (the nook behind a waterfall): its cells, the column around them.
		if y >= site.origin.y and y < site.origin.y + site.structure.size.y:
			return site.structure.block_at(Vector3i(x, y, z) - site.origin)
	elif site != null:
		# A structure's site: flattened ground (grass on dirt) up to its floor, then the structure.
		var base := site.origin.y
		if y >= base:
			return site.structure.block_at(Vector3i(x, y, z) - site.origin)
		if y == base - 1:
			return GRASS
		if y >= base - 4:
			return DIRT
		return _rock(col, y) if y <= h else DIRT
	if y <= h:
		if y == h:
			return col.get("ground", GRASS)  # v4: moss in the grove
		if col.has("cave") and y > (col.cave as Vector2i).x and y <= (col.cave as Vector2i).y:
			if y == SEA_LEVEL + 1 and col.has("cave_plant"):
				return col.cave_plant  # v7: a grotto's glowcaps
			return WATER if y <= SEA_LEVEL else AIR  # v6: a sea cave
		if col.has("under") and y >= h - 2:
			return col.under  # v6: a beach
		if col.has("sand_from"):  # v18: sand as deep as the dunes
			return int(col.ground) if y >= int(col.sand_from) else SANDSTONE if y > SEA_LEVEL - 8 else _rock(col, y)
		if col.get("ground") == SAND and y >= h - 2:
			return SAND  # v5: shores and beds are sand a few deep
		if col.get("rock", false):  # v5 Highlands: stone right under the ground, the odd vein of skystone
			var sky: Vector2i = col.sky
			if y >= sky.x and y <= sky.y and posmod(x * 3 + y * 5 + z * 7, 3) != 0:
				return SKYSTONE
			var rock: int = col.get("rock_block", STONE)
			return _rock(col, y) if rock == STONE else rock
		return DIRT if y >= h - 3 else _rock(col, y)
	var tree: Dictionary = col.tree
	if not tree.is_empty():
		var part := tree_block(tree, x, y, z)
		if part != AIR:
			return part
	if col.has("trees"):  # v4: this column may sit under more than one tree (a giant and a young one)
		for t: Dictionary in col.trees:
			var part := tree_block(t, x, y, z)
			if part != AIR:
				return part
	if col.flower and y == h + 1:
		return col.get("plant", FLOWER)
	if col.has("lily") and y == int(col.lily):
		return WATER_LILY  # v6
	if col.get("water", false) and y <= int(col.get("level", SEA_LEVEL)):
		return SURF if y == SEA_LEVEL and col.get("surf", false) else WATER
	if col.has("deck"):  # v5: a plank bridge where a path crosses water, rails along its sides
		if y == int(col.deck):
			return BlockLibrary.PLANKS
		if y == int(col.deck) + 1 and int(col.get("rail", AIR)) != AIR:
			return int(col.rail)
	var falls: Dictionary = col.get("falls", {})
	if not falls.is_empty():  # v5: a waterfall's stream, pool and falling water
		var still: Vector2i = falls.water
		var falling: Vector2i = falls.fall
		if y >= still.x and y <= still.y:
			return WATER
		if y >= falling.x and y <= falling.y:
			return WATERFALL
	return AIR


## Version 12: plain stone at height y of column `col`, or the ore in its place.
static func _rock(col: Dictionary, y: int) -> int:
	return (col.ore as Dictionary).get(y, STONE) if col.has("ore") else STONE


## The tree in square (cx, cz) of TREE_CELL columns, or {} if it has none:
## {x, z: trunk column, base: first trunk block y, height: trunk length}.
static func tree_in_cell(world_seed: int, cx: int, cz: int) -> Dictionary:
	if version >= 4:  # (64 columns ask for the same tree)
		var key := Vector4i(world_seed, cx, cz, version * 8 + 5)
		var known: Variant = _recall(key)
		return known if known != null else _remember(key, _tree_in_cell_v4(world_seed, cx, cz))
	var n := _noises_for(world_seed)
	var center := Vector2((cx + 0.5) * TREE_CELL, (cz + 0.5) * TREE_CELL)
	if center.length() < CLEARING_RADIUS + TREE_CELL / 2.0:
		return {}
	# Groves: a slow noise makes some areas wooded and leaves others open meadow.
	var grove: float = n.groves.get_noise_2d(center.x, center.y)
	var chance := clampf(0.06 + grove * 0.9, 0.0, 0.75)
	var r := _hash(world_seed, cx, cz)
	if _unit(r) >= chance:
		return {}
	var tx := cx * TREE_CELL + 2 + (r >> 8) % (TREE_CELL - 4)
	var tz := cz * TREE_CELL + 2 + (r >> 16) % (TREE_CELL - 4)
	if StructurePlacer.near(world_seed, tx, tz, StructurePlacer.TREE_MARGIN):
		return {}  # no trees crowding a structure
	var height := TREE_MIN_HEIGHT + (r >> 24) % (TREE_MAX_HEIGHT - TREE_MIN_HEIGHT + 1)
	return {"x": tx, "z": tz, "base": height_at(world_seed, tx, tz) + 1, "height": height}


## LOG, LEAVES or AIR for `tree` ({x, z, base, height}, as tree_in_cell() gives) at x, y, z. Saplings
## that grow (SaplingGrower) use the same shape.
static func tree_block(tree: Dictionary, x: int, y: int, z: int) -> int:
	if tree.has("kind"):
		return _tree_block_v4(tree, x, y, z)  # v4 trees (and saplings of the v4 kinds)
	var dx := absi(x - int(tree.x))
	var dz := absi(z - int(tree.z))
	var top: int = int(tree.base) + int(tree.height) - 1  # last trunk block
	if dx == 0 and dz == 0 and y >= int(tree.base) and y <= top:
		return LOG
	# A rounded crown: three wide layers around the top of the trunk (corners cut), a small cap.
	var layer := y - top
	if layer >= -2 and layer <= 0 and dx <= 2 and dz <= 2 and not (dx == 2 and dz == 2):
		return LEAVES
	if layer == 1 and dx <= 1 and dz <= 1:
		return LEAVES
	return AIR


# --- Version 4: biomes, grove ground and tree kinds -------------------------------------------

## How much column x, z belongs to the Ancient Grove: 0 (meadow) to 1 (deep grove). Always 0 before
## version 4. The grove is where this is above 0.5; around 0.5 the two blend into each other.
static func grove_weight(world_seed: int, x: int, z: int) -> float:
	if version < 4 or Lightspire.on(world_seed, x, z) or Hoarfell.on(world_seed, x, z) or Sandhallow.on(world_seed, x, z):
		return 0.0
	var n := _noises_for(world_seed)
	var p := Vector2(x, z)
	var w := smoothstep(0.08, 0.32, n.biomes.get_noise_2d(p.x, p.y))
	var d := p.distance_to(first_grove_center(world_seed))
	w = maxf(w, 1.0 - smoothstep(FIRST_GROVE_RADIUS * 0.55, FIRST_GROVE_RADIUS, d))
	if version >= 5:
		var hw := highland_weight(world_seed, x, z)
		w *= 1.0 - (smoothstep(0.0, 0.8, hw) if version >= 6 else smoothstep(0.2, 0.5, hw))  # the mountains win (v6: more softly)
	if version >= 6:
		w *= (1.0 - coast_weight(world_seed, x, z)) * (1.0 - ruinwood_weight(world_seed, x, z))
	return w * smoothstep(SPAWN_MEADOW_RADIUS, SPAWN_MEADOW_RADIUS + 30.0, p.length())


## True if column x, z is in the Ancient Grove (version 4 only).
static func is_grove(world_seed: int, x: int, z: int) -> bool:
	return grove_weight(world_seed, x, z) > 0.5


## The middle of the grove every version 4 world has near its spawn.
static func first_grove_center(world_seed: int) -> Vector2:
	var angle := roll(world_seed, 9101, 77) * TAU
	return Vector2(cos(angle), sin(angle)) * FIRST_GROVE_DISTANCE


static func _column_v4(world_seed: int, x: int, z: int) -> Dictionary:
	var h := height_at(world_seed, x, z)
	if Lightspire.on(world_seed, x, z):
		return Lightspire.column(world_seed, x, z, h)
	if version >= 16 and h < SEA_LEVEL and Bellhaven.on(world_seed, x, z):
		return Bellhaven.column(world_seed, x, z, h)
	if h >= SEA_LEVEL and Hoarfell.on(world_seed, x, z):
		return Hoarfell.column(world_seed, x, z, h)
	if h >= SEA_LEVEL and Sandhallow.on(world_seed, x, z):
		return Sandhallow.column(world_seed, x, z, h)
	var site := StructurePlacer.at_column(world_seed, x, z)
	if site != null and not site.structure.embedded and not site.structure.overlay:
		return {"h": h, "top": site.origin.y + site.structure.size.y - 1, "tree": {}, "flower": false, "site": site}
	var w := grove_weight(world_seed, x, z)
	var r := _unit(_hash(world_seed ^ 0x2545f491, x, z))
	var ground := MOSS if w > 0.35 + r * 0.3 else GRASS  # a ragged edge where meadow meets grove
	var route := PathPlanner.at(world_seed, x, z) if version >= 5 else {}
	var coast := Coast.surface(world_seed, x, z, h) if version >= 6 else {}
	if coast.has("ground") and h < SEA_LEVEL and site == null and out_to_sea(world_seed, x, z) > 12.0:
		# Open sea: only its bed and the water (nothing on land reaches this far out).
		return {"h": h, "top": SEA_LEVEL, "tree": {}, "trees": [], "flower": false, "plant": AIR, "ground": coast.ground,
			"under": coast.get("under", coast.ground), "rock": coast.get("rock", false), "rock_block": coast.get("rock_block", STONE),
			"sky": Vector2i(1, 0), "water": true, "site": null, "falls": {}}
	var pond := Wilds.pond_at(world_seed, x, z) if route.is_empty() else {}
	if not pond.is_empty():  # v6: a meadow pond, above the sea
		var calm := {"h": h, "top": int(pond.water), "tree": {}, "trees": [], "flower": false, "plant": AIR, "ground": SAND,
			"water": true, "level": int(pond.water), "site": null}
		_add_lily(world_seed, calm, x, z)
		return calm
	var wet := _is_shore(world_seed, x, z) and not coast.has("ground")
	if wet:  # v5: sandy shores and lake and river beds, under water below the sea level
		var under := h < SEA_LEVEL
		var shore := {"h": h, "top": SEA_LEVEL if under else h, "tree": {}, "trees": [], "flower": false, "plant": AIR,
			"ground": SAND, "water": under, "site": site if site != null and site.structure.overlay else null}
		if shore.site != null:  # S4-11: a structure standing over the water (the bridge ruin)
			shore.top = maxi(int(shore.top), site.origin.y + site.structure.size.y - 1)
		if not route.is_empty():  # a path along the shore, or a bridge over the water
			if not under:
				shore.ground = _route_ground(world_seed, x, z, route, SAND)
			_add_bridge(shore, route)
		elif version >= 6 and not under and site == null and Wilds.reeds_on(world_seed, x, z) != AIR:
			shore.merge({"flower": true, "plant": REEDS, "top": h + 1}, true)
		if under and site == null and route.is_empty():
			_add_lily(world_seed, shore, x, z)
		_add_island(world_seed, shore, x, z)
		return shore
	var rock := false
	var sky := Vector2i(1, 0)  # skystone from y = sky.x to sky.y (none if x > y)
	var hw := highland_weight(world_seed, x, z)
	if hw > 0.25:  # v5 Highlands: bare rock on steep ground and outcrops, snow on the peaks
		var s := highland_surface(world_seed, x, z, h, hw)
		ground = s.ground
		rock = hw > 0.5 or ground != GRASS
		sky = s.sky
	if coast.has("ground"):  # v6: a beach, a rocky shore, a cliff's face or the sea bed
		ground = coast.ground
	rock = rock or coast.get("rock", false)
	var city := ruinwood_weight(world_seed, x, z)
	var ruin := {}
	if city > 0.2 and not coast.has("ground"):  # v6: mossy woods, and the city under them
		if _noises_for(world_seed).flowers.get_noise_2d(float(x), float(z)) + r * 0.3 > 0.45 - city * 0.5:
			ground = MOSS
		var paved := Ruins.paving(world_seed, x, z, city)
		if paved != AIR:
			ground = paved
		if site == null:
			ruin = Ruins.over(world_seed, x, z, h)
	if not route.is_empty():  # v5: a path or the old road
		ground = _route_ground(world_seed, x, z, route, ground)
	var falls := falls_water(world_seed, x, z) if hw > 0.25 else {}
	if not falls.is_empty():  # v5: a waterfall's stream bed or pool: rock
		ground = STONE
		rock = true
	var trees: Array = []
	var top := h
	var giant := giant_in_cell(world_seed, floori(float(x) / GIANT_CELL), floori(float(z) / GIANT_CELL))
	var small := tree_in_cell(world_seed, floori(float(x) / TREE_CELL), floori(float(z) / TREE_CELL))
	for t: Dictionary in [giant, small]:  # the giant first: its trunk wins
		if not t.is_empty() and tree_covers(t, x, z):
			trees.append(t)
			top = maxi(top, tree_top(t))
	var plant := _plant_v4(world_seed, x, z, w, ground)
	if version >= 6 and plant == AIR and route.is_empty() and falls.is_empty():
		plant = Wilds.plant_on(world_seed, x, z, ground)
	if coast.has("ground"):
		plant = coast.get("plant", AIR)
	if site != null and site.structure.overlay:
		plant = AIR  # nothing grows in the way of a structure that stands over the ground
	var glade := Glades.at(world_seed, x, z, 3.0) if version >= 5 and route.is_empty() and falls.is_empty() else {}
	if not glade.is_empty():  # v5: an enchanted grove: its silver trees, and a clearing of flowers
		for t: Dictionary in glade.trees:
			if tree_covers(t, x, z):
				trees.append(t)
				top = maxi(top, tree_top(t))
		var from_middle := Vector2(x, z).distance_to(Vector2(glade.center))
		if from_middle <= Glades.CLEARING:
			if ground == MOSS:
				ground = GRASS
			plant = AIR if from_middle < 1.5 or _unit(_hash(world_seed ^ 0x7a1e5eed, x, z)) >= 0.55 else FLOWER
	if version >= 6 and site == null and route.is_empty():
		ruin.merge(Wilds.over(world_seed, x, z, h))
	if not ruin.is_empty() and not trees.is_empty():  # vines hang beside a trunk, not through it
		for y: int in ruin.keys():
			if BlockLibrary.is_vine(ruin[y]) and trees.any(func(t: Dictionary) -> bool: return tree_block(t, x, y, z) != AIR):
				ruin.erase(y)
	if not ruin.is_empty():
		if ruin.has(h):
			plant = AIR
		top = maxi(top, (ruin.keys().max() as int))
	if plant != AIR:
		top = maxi(top, h + 1)
	if not falls.is_empty():
		top = maxi(top, maxi((falls.water as Vector2i).y, (falls.fall as Vector2i).y))
	if site != null:  # an embedded structure (the nook behind a waterfall)
		top = maxi(top, site.origin.y + site.structure.size.y - 1)
	var col := {"h": h, "top": top, "tree": {}, "trees": trees, "flower": plant != AIR, "plant": plant,
		"ground": ground, "site": site, "rock": rock, "sky": sky, "falls": falls}
	if not ruin.is_empty():
		col["ruin"] = ruin
	for part: String in COAST_PARTS:
		if coast.has(part):
			col[part] = coast[part]
	if coast.has("ground") and h < SEA_LEVEL:
		col["water"] = true
		col.top = maxi(top, SEA_LEVEL)
	_add_bridge(col, route)
	_add_island(world_seed, col, x, z)
	return col


## Version 6: a water lily on the water of column `col`, where one floats.
static func _add_lily(world_seed: int, col: Dictionary, x: int, z: int) -> void:
	var water := int(col.get("level", SEA_LEVEL))
	if version >= 6 and Wilds.lily_on(world_seed, x, z, water - int(col.h)):
		col["lily"] = water + 1
		col.top = maxi(int(col.top), water + 1)


## Version 6: adds the part of a floating island over column x, z to `col`.
static func _add_island(world_seed: int, col: Dictionary, x: int, z: int) -> void:
	var one := SkyIslands.at(world_seed, x, z)
	if one.is_empty():
		return
	var part := SkyIslands.column(world_seed, one, x, z)
	if not part.is_empty():
		var over: Dictionary = col.get("ruin", {})
		over.merge(part)
		col["ruin"] = over
		col.top = maxi(int(col.top), part.keys().max() as int)
	if not (one.tree as Dictionary).is_empty() and tree_covers(one.tree, x, z):
		(col.trees as Array).append(one.tree)
		col.top = maxi(int(col.top), tree_top(one.tree))


## The plant on top of column x, z (version 4): wildflowers in the meadow, ferns and the odd glowcap
## on grove moss, or AIR.
static func _plant_v4(world_seed: int, x: int, z: int, w: float, ground: int) -> int:
	if ground == MOSS:
		var n := _noises_for(world_seed)
		var patch: float = n.flowers.get_noise_2d(float(x), float(z))
		var r := _unit(_hash(world_seed ^ 0x1b873593, x, z))
		if r < 0.03:
			return GLOWCAP
		if r < 0.08 or (patch > 0.15 and r < 0.32):
			return FERN
		return AIR
	if ground != GRASS:
		return AIR  # v5: nothing grows on bare rock or snow
	return FLOWER if w < 0.3 and _has_flower(world_seed, x, z) else AIR


## Version 4 trees: one per TREE_CELL square at most. In the grove: young elderwood between the
## giants. In the meadow: oak, birch (in small clusters) or pine (on higher hills), of many heights.
## {x, z, base, height, kind, radius}, or {}.
static func _tree_in_cell_v4(world_seed: int, cx: int, cz: int) -> Dictionary:
	var center := Vector2((cx + 0.5) * TREE_CELL, (cz + 0.5) * TREE_CELL)
	if center.length() < CLEARING_RADIUS + TREE_CELL / 2.0 or Lightspire.on(world_seed, int(center.x), int(center.y)) or Hoarfell.on(world_seed, int(center.x), int(center.y)) or Sandhallow.on(world_seed, int(center.x), int(center.y)):
		return {}
	var w := grove_weight(world_seed, int(center.x), int(center.y))
	var r := _hash(world_seed, cx, cz)
	# Trunks 3-4 blocks into the square, so a crown of radius 3 stays inside it.
	var tx := cx * TREE_CELL + 3 + (r >> 8) % 2
	var tz := cz * TREE_CELL + 3 + (r >> 16) % 2
	var size := _unit(_hash(world_seed ^ 0x51ed270b, cx, cz))
	var kind := "oak"
	var height := 0
	var radius := 2
	var g := giant_in_cell(world_seed, floori(float(tx) / GIANT_CELL), floori(float(tz) / GIANT_CELL))
	if not g.is_empty() and Vector2(tx - int(g.x) - 0.5, tz - int(g.z) - 0.5).length() < int(g.radius) + 3.5:
		return {}  # no tree inside a giant's crown
	var hw := highland_weight(world_seed, int(center.x), int(center.y))
	if hw > 0.4:  # v5 Highlands: short, wind-bent pines, below the treeline and off the rock
		if _unit(r) >= 0.25:
			return {}
		var th := height_at(world_seed, tx, tz)
		if th >= TREELINE or highland_surface(world_seed, tx, tz, th, hw).ground != GRASS or not falls_at(world_seed, tx, tz).is_empty() or _near_route(world_seed, tx, tz, 2):
			return {}
		if StructurePlacer.near(world_seed, tx, tz, StructurePlacer.TREE_MARGIN + 1):
			return {}
		var wind := wind_lean(world_seed)
		return {"x": tx, "z": tz, "base": th + 1, "height": 3 + int(size * 3.0), "kind": "bent", "radius": 3,
			"lean_x": wind.x, "lean_z": wind.y}
	if w > 0.5:
		if _unit(r) >= 0.3:
			return {}
		kind = "elder"
		height = 4 + int(size * 3.0)
	elif version >= 6 and ruinwood_weight(world_seed, tx, tz) > 0.5:  # v6: old trees up through the ruins
		if _unit(r) >= 0.42 or Ruins.occupied(world_seed, tx, tz):
			return {}
		var pick := _unit(_hash(world_seed ^ 0x2f6b8a43, cx, cz))
		kind = "oak" if pick < 0.6 else ("elder" if pick < 0.85 else "birch")
		height = 6 + int(size * 4.0)
		radius = 3 if kind != "birch" else 2
	else:
		var n := _noises_for(world_seed)
		var chance := clampf(0.06 + n.groves.get_noise_2d(center.x, center.y) * 0.9, 0.0, 0.75)
		if w > 0.25:
			chance = maxf(chance, 0.3)  # the woods thicken towards the grove
		if version >= 6:
			var cw := coast_weight(world_seed, tx, tz)
			if cw > 0.0:
				chance *= 1.0 - 0.75 * cw  # sparse, by the sea
				if Coast.is_bare(world_seed, tx, tz):
					return {}
		if _unit(r) >= chance:
			return {}
		var pick := _unit(_hash(world_seed ^ 0x2f6b8a43, cx, cz))
		var birch_zone := _unit(_hash(world_seed ^ 0x6b43a9b5, floori(cx / 3.0), floori(cz / 3.0))) < 0.3
		if height_at(world_seed, tx, tz) >= BASE_HEIGHT + PINE_HILL and pick < 0.75:
			kind = "pine"
			height = 7 + int(size * 5.0)
			radius = 3
		elif birch_zone and pick < 0.85:
			kind = "birch"
			height = 5 + int(size * 4.0)
		else:
			height = 4 + int(size * 5.0)
			radius = 3 if height >= 7 else 2
	if is_wet(world_seed, tx, tz):
		return {}  # v5: no trees on sand or in water
	if version >= 5 and not falls_at(world_seed, tx, tz).is_empty():
		return {}  # v5: none in a waterfall's channel, cliff or basin
	if _near_route(world_seed, tx, tz, 2):
		return {}  # v5: none on a path or the old road
	if version >= 5 and not Glades.at(world_seed, tx, tz, Glades.CLEAR_OF_TREES - Glades.RING + radius).is_empty():
		return {}  # v5: an enchanted grove's ring stands alone
	if StructurePlacer.near(world_seed, tx, tz, StructurePlacer.TREE_MARGIN + radius - 2):
		return {}
	return {"x": tx, "z": tz, "base": height_at(world_seed, tx, tz) + 1, "height": height, "kind": kind, "radius": radius}


## The giant elderwood in square (gx, gz) of GIANT_CELL columns (grove only, version 4), or {}:
## {x, z: the trunk's first column (it is 2 x 2), base, height, kind "elder", radius, giant: true}.
static func giant_in_cell(world_seed: int, gx: int, gz: int) -> Dictionary:
	if version < 4:
		return {}
	var key := Vector4i(world_seed, gx, gz, version * 8 + 6)
	var known: Variant = _recall(key)
	return known if known != null else _remember(key, _giant_in_cell(world_seed, gx, gz))


static func _giant_in_cell(world_seed: int, gx: int, gz: int) -> Dictionary:
	var r := _hash(world_seed ^ 0x3c6ef372, gx, gz)
	var tx := gx * GIANT_CELL + 7 + (r >> 8) % 2
	var tz := gz * GIANT_CELL + 7 + (r >> 16) % 2
	if _unit(r) >= 0.75:
		return {}
	if grove_weight(world_seed, tx, tz) <= 0.55:
		if _unit(r) >= 0.22 or ruinwood_weight(world_seed, tx, tz) <= 0.6:
			return {}
		for c: Vector2i in [Vector2i(tx, tz), Vector2i(tx + 1, tz), Vector2i(tx, tz + 1), Vector2i(tx + 1, tz + 1)]:
			if Ruins.occupied(world_seed, c.x, c.y):
				return {}  # v6: a giant in Ruinwood finds a gap between the walls
	var radius := 4 + (r >> 24) % 2
	if StructurePlacer.near(world_seed, tx, tz, StructurePlacer.TREE_MARGIN + radius):
		return {}
	var base := mini(mini(height_at(world_seed, tx, tz), height_at(world_seed, tx + 1, tz)),
		mini(height_at(world_seed, tx, tz + 1), height_at(world_seed, tx + 1, tz + 1))) + 1
	for c in [Vector2i(tx, tz), Vector2i(tx + 1, tz), Vector2i(tx, tz + 1), Vector2i(tx + 1, tz + 1)]:
		if is_wet(world_seed, c.x, c.y):
			return {}
	if _near_route(world_seed, tx, tz, 3):
		return {}  # v5: not on a path
	if version >= 5 and not Glades.at(world_seed, tx, tz, Glades.CLEAR_OF_TREES - Glades.RING + radius).is_empty():
		return {}  # v5: an enchanted grove's ring stands alone
	var height := 9 + int(_unit(_hash(world_seed ^ 0x7f4a7c15, gx, gz)) * 5.0)
	return {"x": tx, "z": tz, "base": base, "height": height, "kind": "elder", "radius": radius, "giant": true}


## True if `tree`'s crown or trunk can reach column x, z.
static func tree_covers(tree: Dictionary, x: int, z: int) -> bool:
	var reach := float(tree.get("radius", 2)) + 0.5
	var off := 1.0 if tree.get("giant", false) else 0.5  # a giant's trunk is 2 x 2
	var cx := float(tree.x) + off
	var cz := float(tree.z) + off
	return absf(x + 0.5 - cx) <= reach + 0.01 and absf(z + 0.5 - cz) <= reach + 0.01


## The highest block of `tree` (a version 4 tree).
static func tree_top(tree: Dictionary) -> int:
	var top := int(tree.base) + int(tree.height) - 1
	return top + (3 if tree.get("giant", false) else 1)


## Block of a version 4 tree (`kind` set) at x, y, z: its trunk, its leaves or AIR.
static func _tree_block_v4(t: Dictionary, x: int, y: int, z: int) -> int:
	if t.kind == "bent":
		return _bent_pine_block(t, x, y, z)
	var blocks: Array = TREE_BLOCKS.get(t.kind, TREE_BLOCKS.oak)
	var trunk: int = blocks[0]
	var leaf: int = blocks[1]
	var base := int(t.base)
	var top := base + int(t.height) - 1
	var giant: bool = t.get("giant", false)
	var dx := x - int(t.x)
	var dz := z - int(t.z)
	var in_trunk := (dx == 0 and dz == 0) or (giant and dx >= 0 and dx <= 1 and dz >= 0 and dz <= 1)
	if in_trunk and y >= base and y <= top:
		return trunk
	var r := int(t.get("radius", 2))
	var layer := y - top
	match String(t.kind):
		"pine":
			# A cone of needles in tiers, from two blocks above the base to one above the top.
			if y < base + 2 or layer > 1:
				return AIR
			var down := 1 - layer  # 0 at the tip
			var rr := mini(r, int((down + 1) / 2.0))
			if down > 2 and down % 2 == 1:
				rr = maxi(rr - 1, 1)
			return leaf if dx * dx + dz * dz <= rr * rr + (1 if rr > 0 else 0) else AIR
		"birch":
			# A narrow crown near the top of a tall, slim trunk.
			var rr := -1
			match layer:
				1:
					rr = 0
				0, -3:
					rr = 1
				-1, -2:
					rr = 2
			return leaf if rr >= 0 and dx * dx + dz * dz <= rr * rr else AIR
	if giant:
		# A broad, slightly lumpy dome over the 2 x 2 trunk.
		var px := (x + 0.5) - (int(t.x) + 1.0)
		var pz := (z + 0.5) - (int(t.z) + 1.0)
		var py := float(layer)
		if py < -2.5:
			return AIR
		var wobble := (_unit(_hash(int(t.x) * 31 + y, x, z)) - 0.5) * 0.3
		return leaf if (px * px + pz * pz) / float(r * r) + (py * py) / 9.0 <= 1.0 + wobble else AIR
	# Oaks and young elderwood: a rounded crown around the top of the trunk and a small cap.
	if layer >= -r and layer <= 0 and dx * dx + dz * dz <= r * r + 1:
		return leaf
	if layer == 1 and dx * dx + dz * dz <= (r - 1) * (r - 1) + 1:
		return leaf
	return AIR


static func _has_flower(world_seed: int, x: int, z: int) -> bool:
	var n := _noises_for(world_seed)
	var patch: float = n.flowers.get_noise_2d(float(x), float(z))
	var r := _unit(_hash(world_seed ^ 0x5f3759df, x, z))
	if patch > 0.3:
		return r < 0.35  # a patch of wildflowers
	return r < 0.012     # the odd one on its own


## 0..1 from three ints, the same every time: a repeatable roll for drops and sapling growth.
static func roll(s: int, a: int, b: int) -> float:
	return _unit(_hash(s, a, b))


## A deterministic, well-mixed non-negative int from three ints (same on every PC and run). Every
## product stays below 2^63, so nothing overflows.
static func _hash(s: int, a: int, b: int) -> int:
	var h := (s & 0x7fffffff) * 0x27D4EB2D + (a & 0x7fffffff) * 0x165667B1 + (b & 0x7fffffff) * 0x1B873593
	h = (h ^ (h >> 15)) & 0xffffffff
	h = (h * 0x2C1B3C6D) & 0xffffffff
	h = h ^ (h >> 13)
	return h & 0x7fffffff


## 0..1 from a _hash() result.
static func _unit(h: int) -> float:
	return float(h % 1000003) / 1000003.0


## The noises for a seed, made once and cached.
static func _noises_for(world_seed: int) -> Noises:
	_cache_mutex.lock()
	var cached: Noises = _noise_cache.get(world_seed)
	if cached == null:
		cached = _make_noises(world_seed)
		_noise_cache[world_seed] = cached
	_cache_mutex.unlock()
	return cached


static func _make_noises(world_seed: int) -> Noises:
	var s := world_seed & 0x7fffffff
	var hills := FastNoiseLite.new()
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.seed = s
	hills.frequency = 0.006
	hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	hills.fractal_octaves = 4
	var bumps := FastNoiseLite.new()
	bumps.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bumps.seed = s ^ 0x1234
	bumps.frequency = 0.04
	bumps.fractal_type = FastNoiseLite.FRACTAL_NONE
	var groves := FastNoiseLite.new()
	groves.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	groves.seed = s ^ 0x2345
	groves.frequency = 0.012
	groves.fractal_type = FastNoiseLite.FRACTAL_NONE
	var flowers := FastNoiseLite.new()
	flowers.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	flowers.seed = s ^ 0x3456
	flowers.frequency = 0.05
	flowers.fractal_type = FastNoiseLite.FRACTAL_NONE
	var biomes := FastNoiseLite.new()
	biomes.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	biomes.seed = s ^ 0x4567
	biomes.frequency = GROVE_FREQUENCY
	biomes.fractal_type = FastNoiseLite.FRACTAL_FBM
	biomes.fractal_octaves = 2
	var out := Noises.new()
	out.hills = hills
	out.bumps = bumps
	out.groves = groves
	out.flowers = flowers
	out.biomes = biomes
	var lakes := FastNoiseLite.new()
	lakes.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	lakes.seed = s ^ 0x5678
	lakes.frequency = LAKE_FREQUENCY
	lakes.fractal_type = FastNoiseLite.FRACTAL_NONE
	out.lakes = lakes
	var rivers := FastNoiseLite.new()
	rivers.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rivers.seed = s ^ 0x6789
	rivers.frequency = RIVER_FREQUENCY
	rivers.fractal_type = FastNoiseLite.FRACTAL_FBM
	rivers.fractal_octaves = 2
	out.rivers = rivers
	var highlands := FastNoiseLite.new()
	highlands.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	highlands.seed = s ^ 0x789a
	highlands.frequency = HIGHLAND_FREQUENCY
	highlands.fractal_type = FastNoiseLite.FRACTAL_FBM
	highlands.fractal_octaves = 2
	out.highlands = highlands
	var ridges := FastNoiseLite.new()
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridges.seed = s ^ 0x89ab
	ridges.frequency = 0.011
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 3
	out.ridges = ridges
	var cliffs := FastNoiseLite.new()
	cliffs.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	cliffs.seed = s ^ 0x9abc
	cliffs.frequency = 0.008
	cliffs.fractal_type = FastNoiseLite.FRACTAL_NONE
	out.cliffs = cliffs
	var seas := FastNoiseLite.new()
	seas.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	seas.seed = s ^ 0xabcd
	seas.frequency = SEA_FREQUENCY
	seas.fractal_type = FastNoiseLite.FRACTAL_FBM
	seas.fractal_octaves = 2
	out.seas = seas
	var ruinwood := FastNoiseLite.new()
	ruinwood.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ruinwood.seed = s ^ 0xbcde
	ruinwood.frequency = RUINWOOD_FREQUENCY
	ruinwood.fractal_type = FastNoiseLite.FRACTAL_FBM
	ruinwood.fractal_octaves = 2
	out.ruinwood = ruinwood
	return out


## Version 5: a wind-bent Highland pine ({x, z, base, height, lean_x, lean_z}) at x, y, z: a straight
## trunk under a flat crown centred on it, the crown thinned on the side the wind comes from and its
## small top tuft leaning downwind.
static func _bent_pine_block(t: Dictionary, x: int, y: int, z: int) -> int:
	var dx := x - int(t.x)
	var dz := z - int(t.z)
	var lx := int(t.lean_x)
	var lz := int(t.lean_z)
	var base := int(t.base)
	var top := base + int(t.height) - 1
	if dx == 0 and dz == 0 and y >= base and y <= top:
		return PINE_LOG
	var along := dx * lx + dz * lz  # downwind of the trunk when > 0
	var d2 := dx * dx + dz * dz
	match y - top:
		0:
			return PINE_NEEDLES if d2 <= 5 and not (along == -2) and d2 > 0 else AIR  # (the trunk is at the middle)
		-1:
			return PINE_NEEDLES if d2 <= 2 and d2 > 0 else AIR
		1:
			return PINE_NEEDLES if d2 == 0 or (d2 == 1 and along == 1) else AIR
	return AIR


# --- Version 5: waterfalls (S4-8) -----------------------------------------------------------------

static var _falls_cache: Dictionary = {}  # Vector2i(version, seed) -> Array of waterfalls


## Version 5: the waterfalls of the world (none before version 5): [{lip: Vector2i (the column at the
## edge the water goes over), dir: Vector2i (the way it falls, out from the cliff), across: Vector2i,
## top: int (the stream's banks and the cliff top), bottom: int (the ground around the pool)}].
static func waterfalls(world_seed: int) -> Array:
	if version < 5:
		return []
	var key := Vector2i(version, world_seed)
	_cache_mutex.lock()
	var cached: Variant = _falls_cache.get(key)
	_cache_mutex.unlock()
	if cached != null:
		return cached
	var c := first_highlands_center(world_seed)
	var out_dir := -c  # towards spawn
	var dir := Vector2i(signi(roundi(out_dir.x)), 0) if absf(out_dir.x) >= absf(out_dir.y) else Vector2i(0, signi(roundi(out_dir.y)))
	var lip := Vector2i(roundi(c.x), roundi(c.y)) + dir * FALL_DISTANCE
	var top := _ground_before_falls(world_seed, lip.x, lip.y)
	var made: Array = [{"lip": lip, "dir": dir, "across": Vector2i(-dir.y, dir.x), "top": top, "bottom": top - FALL_DROP}]
	_cache_mutex.lock()
	_falls_cache[key] = made
	_cache_mutex.unlock()
	return made


## Where x, z is relative to waterfall `f`: Vector2i(u: out from the edge, v: across), u 0 the cliff
## top's last column.
static func falls_local(f: Dictionary, x: int, z: int) -> Vector2i:
	var p := Vector2i(x, z) - (f.lip as Vector2i)
	return Vector2i(p.x * f.dir.x + p.y * f.dir.y, p.x * f.across.x + p.y * f.across.y)


## The waterfall whose ground x, z is part of, or {}.
static func falls_at(world_seed: int, x: int, z: int) -> Dictionary:
	var near := waterfalls(world_seed)
	if version >= 6:
		var place := Regions.place_at(world_seed, x, z)
		if place.has("falls"):
			near = [place.falls]
	for f: Dictionary in near:
		var l := falls_local(f, x, z)
		if l.x >= -FALL_STREAM and ((l.x <= FALL_BASIN + 7 and absi(l.y) <= FALL_SIDES) or (l.x <= FALL_GULLY and absi(l.y) <= 4)):
			return f
	return {}


## Version 5: ground `h` at x, z with any waterfall cut in: the stream's channel and banks, a sheer
## cliff, the pool, the open basin around it and a ravine leading out (the way in on foot).
static func _falls_carve(world_seed: int, x: int, z: int, h: int) -> int:
	var f := falls_at(world_seed, x, z)
	if f.is_empty():
		return h
	var l := falls_local(f, x, z)
	var top: int = f.top
	var bottom: int = f.bottom
	var v := absi(l.y)
	if l.x <= 0:
		if v <= FALL_HALF_WIDTH:
			return top - 1  # the stream's bed
		if v <= FALL_HALF_WIDTH + 2:
			return top  # its banks
		if l.x >= -NOOK_DEPTH:
			return maxi(h, top)  # the cliff, solid around the nook
		return h
	if v <= FALL_HALF_WIDTH + 1 and l.x <= FALL_POOL:
		return bottom - 2  # the pool's bed
	if l.x <= FALL_BASIN:
		return mini(h, bottom)
	var gully := bottom - (l.x - FALL_BASIN) / 3  # one block down every three
	if v <= 2:
		return mini(h, gully)
	if v <= 4:
		return mini(h, gully + (v - 2) * 2)  # its sloping sides
	return mini(h, roundi(lerpf(bottom, h, smoothstep(FALL_BASIN, FALL_BASIN + 7, l.x))))


## Version 5: the water in column x, z from a waterfall: {water: Vector2i(first, last) y of still water,
## fall: Vector2i(first, last) y of falling water (first > last for none)}, or {} if none.
static func falls_water(world_seed: int, x: int, z: int) -> Dictionary:
	var f := falls_at(world_seed, x, z)
	if f.is_empty():
		return {}
	var l := falls_local(f, x, z)
	var top: int = f.top
	var bottom: int = f.bottom
	var v := absi(l.y)
	if l.x <= 0 and v <= FALL_HALF_WIDTH:
		return {"water": Vector2i(top, top), "fall": Vector2i(1, 0)}
	if l.x >= 1 and l.x <= FALL_POOL and v <= FALL_HALF_WIDTH + 1:
		var falling := Vector2i(bottom + 1, top) if l.x == 1 and v <= FALL_HALF_WIDTH else Vector2i(1, 0)
		return {"water": Vector2i(bottom - 1, bottom), "fall": falling}
	return {}


## Version 5: the nook behind waterfall `f`: the world position of the falls_nook structure's origin
## (its floor's lowest corner). It is NOOK_DEPTH deep into the cliff, as wide as the falling water,
## its floor level with the pool's surface.
static func nook_origin(f: Dictionary) -> Vector3i:
	var lip: Vector2i = f.lip
	var a: Vector2i = lip + (f.dir as Vector2i) * (1 - NOOK_DEPTH) + (f.across as Vector2i) * -FALL_HALF_WIDTH
	var b: Vector2i = lip + (f.across as Vector2i) * FALL_HALF_WIDTH
	return Vector3i(mini(a.x, b.x), int(f.bottom) + 1, mini(a.y, b.y))


# --- Version 5: paths and the old road (S4-9, PathPlanner) ------------------------------------------

## The ground block of route column x, z (`route` from PathPlanner.at): packed dirt for paths, worn
## stone for the old road, their edges partly stone edging and partly `natural` (worn, ragged).
static func _route_ground(world_seed: int, x: int, z: int, route: Dictionary, natural: int) -> int:
	var r := _unit(_hash(world_seed ^ 0x7f4a7c15, x, z))
	if route.kind == "road":
		if not route.edge:
			return PATH if r < 0.1 else ROAD  # a few worn patches
		return STONE if r < 0.5 else PATH
	if not route.edge:
		return PATH
	if r < 0.3:
		return STONE
	return PATH if r < 0.65 else natural


## Adds a bridge to column `col` if `route` crosses water there: {deck: y, rail: fence id or AIR}.
static func _add_bridge(col: Dictionary, route: Dictionary) -> void:
	if route.is_empty() or not route.get("bridge", false):
		return
	col["deck"] = int(route.deck)
	col["rail"] = int(route.get("rail", AIR))
	col["flower"] = false
	col["plant"] = AIR
	col["top"] = maxi(int(col.top), int(route.deck) + 1)


## True if a path or the old road runs within `r` blocks of column x, z (no trees there).
static func _near_route(world_seed: int, x: int, z: int, r: int) -> bool:
	if version < 5:
		return false
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if not PathPlanner.at(world_seed, x + dx, z + dz).is_empty():
				return true
	return false
