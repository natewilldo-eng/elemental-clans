class_name Inventory
extends RefCounted
## Slot-based inventory. HOST-AUTHORITATIVE: only the host mutates it; clients get to_dict() copies.
## Slots 0..HOTBAR_SIZE-1 are the hotbar.
##
## add() returns what did NOT fit (0 = all added). remove() is all-or-nothing.
## from_dict() always returns a sane inventory: unknown items and bad counts are dropped.

signal changed()

const FORMAT_VERSION := 1
const SLOT_COUNT := 36
const HOTBAR_SIZE := 9

var registry: ItemRegistry
var _slots: Array = [] # each: {} (empty) or {"item": String, "count": int}


func _init(p_registry: ItemRegistry, slot_count: int = SLOT_COUNT) -> void:
	registry = p_registry
	for i in range(maxi(slot_count, 1)):
		_slots.append({})


func slot_count() -> int:
	return _slots.size()


## Copy of one slot: {} or {item, count}.
func slot(i: int) -> Dictionary:
	if i < 0 or i >= _slots.size():
		return {}
	return (_slots[i] as Dictionary).duplicate()


func count(item: String) -> int:
	var total := 0
	for s in _slots:
		if not s.is_empty() and s["item"] == item:
			total += int(s["count"])
	return total


## True if `amount` of `item` would fit completely.
func can_add(item: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if not registry.has_item(item):
		return false
	var cap := registry.max_stack(item)
	var room := 0
	for s in _slots:
		if s.is_empty():
			room += cap
		elif s["item"] == item:
			room += cap - int(s["count"])
		if room >= amount:
			return true
	return false


## Adds items, filling existing stacks first. Returns the leftover that did not fit.
func add(item: String, amount: int) -> int:
	if amount <= 0:
		return 0
	if not registry.has_item(item):
		return amount
	var cap := registry.max_stack(item)
	var left := amount
	for s in _slots:
		if left == 0:
			break
		if not s.is_empty() and s["item"] == item and int(s["count"]) < cap:
			var put := mini(cap - int(s["count"]), left)
			s["count"] = int(s["count"]) + put
			left -= put
	for i in range(_slots.size()):
		if left == 0:
			break
		if (_slots[i] as Dictionary).is_empty():
			var put := mini(cap, left)
			_slots[i] = {"item": item, "count": put}
			left -= put
	if left != amount:
		changed.emit()
	return left


## Removes exactly `amount` or nothing. Takes from the highest slots first (keeps the hotbar stable).
func remove(item: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if count(item) < amount:
		return false
	var left := amount
	for i in range(_slots.size() - 1, -1, -1):
		var s: Dictionary = _slots[i]
		if left == 0:
			break
		if not s.is_empty() and s["item"] == item:
			var take := mini(int(s["count"]), left)
			s["count"] = int(s["count"]) - take
			left -= take
			if int(s["count"]) == 0:
				_slots[i] = {}
	changed.emit()
	return true


func to_dict() -> Dictionary:
	var slots: Array = []
	for s in _slots:
		slots.append((s as Dictionary).duplicate())
	return {"format_version": FORMAT_VERSION, "slots": slots}


static func from_dict(d: Dictionary, p_registry: ItemRegistry, slot_count: int = SLOT_COUNT) -> Inventory:
	var inv := Inventory.new(p_registry, slot_count)
	if d.get("slots") is Array:
		var slots: Array = d["slots"]
		for i in range(mini(slots.size(), inv._slots.size())):
			var s: Variant = slots[i]
			if not (s is Dictionary):
				continue
			var item := str(s.get("item", ""))
			var n := JsonUtil.int_or(s.get("count"), 0)
			if n > 0 and p_registry.has_item(item):
				inv._slots[i] = {"item": item, "count": mini(n, p_registry.max_stack(item))}
	return inv


## Replaces every slot with `other`'s (e.g. a client applying the host's copy) and emits changed.
func replace_with(other: Inventory) -> void:
	_slots = other.to_dict()["slots"]
	changed.emit()


func duplicate_inventory() -> Inventory:
	return Inventory.from_dict(to_dict(), registry, _slots.size())
