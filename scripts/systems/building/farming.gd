class_name Farming
extends RefCounted
## S9-4: fields: soil turned with a hoe, wet or dry, and what grows on it. Pure functions; BuildingController does the hoeing,
## watering and picking, PlantGrower (host) the growing. Nothing ever withers: on dry soil a crop only waits.

## Each crop: the block of its first stage (what its seeds place) -> what it gives, and its name in the texts.
const STAGES := 4
const WHEAT := 222      # 222-225
const CARROTS := 226    # 226-229
const BEANS := 230      # 230-233
const CROPS := {WHEAT: "wheat", CARROTS: "carrots", BEANS: "beans"}
const FARMLAND := 220
const FARMLAND_WET := 221
## How many a ripe plant gives, and how often a seed besides.
const LEAST := 2
const MOST := 4
const SEED_CHANCE := 0.35
## Water this near (blocks to each side, level with the soil or one above) keeps it wet.
const WATER_NEAR := 4
## A watering can wets this far around, and a sickle picks this far around.
const POUR := 1
const REAP := 2


static func is_farmland(id: int) -> bool:
	return id == FARMLAND or id == FARMLAND_WET


static func is_crop(id: int) -> bool:
	return id >= WHEAT and id < BEANS + STAGES


## The first stage of crop block `id`.
static func seed_of(id: int) -> int:
	return id - (id - WHEAT) % STAGES


## 0 (just sown) to STAGES - 1 (ripe).
static func stage(id: int) -> int:
	return (id - WHEAT) % STAGES


static func is_ripe(id: int) -> bool:
	return is_crop(id) and stage(id) == STAGES - 1


## The item a crop is grown for.
static func gives(id: int) -> String:
	return CROPS.get(seed_of(id), "") if is_crop(id) else ""


## How many of it, for a roll from 0 to 1.
static func how_many(roll: float) -> int:
	return LEAST + int(clampf(roll, 0.0, 0.999) * (MOST - LEAST + 1))


## True if there is water near enough to `cell` to keep it wet. `block_at`: Callable(cell: Vector3i) -> int.
static func water_near(cell: Vector3i, block_at: Callable) -> bool:
	for r in range(1, WATER_NEAR + 1):  # nearest first
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				if maxi(absi(x), absi(z)) == r:
					for y: int in [0, 1]:
						var there: int = block_at.call(cell + Vector3i(x, y, z))
						if BlockLibrary.is_water(there) or there == BlockLibrary.FOUNTAIN:
							return true
	return false
