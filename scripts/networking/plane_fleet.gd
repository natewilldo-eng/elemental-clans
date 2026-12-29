class_name PlaneFleet
extends JeepFleet
## S20-4: all planes of the world (PlaneSync), one for each player there can be: a JeepFleet, but for what each is.

const PLANES := 6


func _count() -> int:
	return PLANES


func _make() -> JeepSync:
	return PlaneSync.new()


func _name_of(i: int) -> String:
	return "Plane%d" % i


func plane(i: int) -> PlaneSync:
	return jeeps[i] as PlaneSync


## The one `peer` sits in, or null.
func of(peer: int) -> PlaneSync:
	for j in jeeps:
		if j.is_riding(peer):
			return j
	return null


## HOST. Whether `peer` is up in the air in one of them.
func is_flying(peer: int) -> bool:
	var p := of(peer)
	return p != null and p.flight() != null and p.flight().in_air
