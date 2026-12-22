class_name CompassMath
extends RefCounted
## Where things sit on the compass bar (S4-14). Bearings are angles across the ground, 0 = north (-z),
## growing clockwise (east = +x = PI/2), as World.compass_key. The bar shows `half_span` radians either
## side of the way you face: -1 is its left end, 0 the middle, 1 the right end.

## How far either side of the middle the bar reaches.
const HALF_SPAN := deg_to_rad(90.0)
## The colours players are shown in (picked by player ID, so a player keeps theirs).
const COLORS: Array[Color] = [Color("#f2c14e"), Color("#5bc0eb"), Color("#9bc53d"), Color("#e55934"),
	Color("#c38ae0"), Color("#fa7921"), Color("#4ecdc4"), Color("#f78fb3")]


## The bearing of `v` (its x and z), 0 = north, clockwise.
static func bearing(v: Vector3) -> float:
	return atan2(v.x, -v.z)


## Where something in direction `bearing_to` sits on the bar when you face `facing` (both bearings):
## -1..1, or INF if it is off the bar (more than `half_span` to the side).
static func offset(facing: float, bearing_to: float, half_span: float = HALF_SPAN) -> float:
	var d := wrapf(bearing_to - facing, -PI, PI)
	if absf(d) > half_span:
		return INF
	return d / half_span


## Where `to` sits on the bar for someone at `from` facing along `forward` (INF: off the bar, or
## standing right on it).
static func offset_of(from: Vector3, forward: Vector3, to: Vector3, half_span: float = HALF_SPAN) -> float:
	var v := to - from
	if Vector2(v.x, v.z).length() < 0.5:
		return INF
	return offset(bearing(forward), bearing(v), half_span)


## The colour of the player with ID `player_id`.
static func color_for(player_id: String) -> Color:
	if player_id == "":
		return COLORS[0]
	return COLORS[posmod(player_id.hash(), COLORS.size())]


## "dir.n" ... "dir.nw" (data/strings.json) for a direction (north is -Z).
static func direction_key(v: Vector3) -> String:
	var keys: Array[String] = ["dir.n", "dir.ne", "dir.e", "dir.se", "dir.s", "dir.sw", "dir.w", "dir.nw"]
	var angle := atan2(v.x, -v.z)  # 0 = north, clockwise
	return keys[posmod(roundi(angle / (PI / 4.0)), 8)]
