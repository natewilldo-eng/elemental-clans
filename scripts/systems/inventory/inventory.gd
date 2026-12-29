class_name Inventory
extends RefCounted
## Slot-based inventory. HOST-AUTHORITATIVE: only the host mutates it; clients get to_dict() copies.
## Slots 0..HOTBAR_SIZE-1 are the hotbar; add() fills the first empty slot, so new items land there
## while it has room. move() rearranges slots (the inventory screen).
##
## add() returns what did NOT fit (0 = all added). remove() is all-or-nothing.
## from_dict() always returns a sane inventory: unknown items and bad counts are dropped.
##
## S6-2: a tool wears with use. A worn-out one is never lost: it stays where it is, helps no more than a bare hand,
## and is as good as new once mended (CraftSync.handle_mend).

## S6-13: a pack was put on or taken off.
signal bag_changed()

signal changed()

## 3: a pack that is worn ("bag"), and the slots it adds after the usual ones (S6-13).
## 4: tools have half as many uses (S7-21): what was worn before counts half, so none is more worn than it was.
const FORMAT_VERSION := 4
const SLOT_COUNT := 36
## The most slots a worn pack adds (ItemRegistry.room).
const MAX_ROOM := 18
const HOTBAR_SIZE := 9

var registry: ItemRegistry
## Each: {} (empty) or {"item": String, "count": int}, and for a tool that has been used (S6-2) "wear": int, how many of its
## uses are gone, and "ench": {id: rank}, its enchantments (S6-3).
var _slots: Array = []
## S6-13: the pack that is worn ("" for none). It is not in a slot; its room is at the end of _slots.
var bag := ""
var _base := SLOT_COUNT


func _init(p_registry: ItemRegistry, slot_count: int = SLOT_COUNT) -> void:
	registry = p_registry
	_base = maxi(slot_count, 1)
	for i in range(_base):
		_slots.append({})


func slot_count() -> int:
	return _slots.size()


## Copy of one slot: {} or {item, count}.
func slot(i: int) -> Dictionary:
	if i < 0 or i >= _slots.size():
		return {}
	return (_slots[i] as Dictionary).duplicate()


## Puts on the pack in slot `i`; one that was worn goes to where it was. False (and nothing changes) if that is no pack,
## or what is carried would not fit.
func put_on(i: int) -> bool:
	return registry.room(str(slot(i).get("item", ""))) > 0 and _change_bag(slot(i).item, i)


## Takes the worn pack off, into an empty slot; what was in its room moves up. False (and nothing changes) if it does not fit.
func take_off() -> bool:
	return bag != "" and _change_bag("", -1)


func _change_bag(new_bag: String, from: int) -> bool:
	var all := _slots.duplicate()
	if from >= 0:
		all[from] = {}
	var size := _base + registry.room(new_bag)
	var over: Array = all.slice(size).filter(func(s: Dictionary) -> bool: return not s.is_empty())
	all.resize(size)
	for k in range(_slots.size(), size):
		all[k] = {}
	if bag != "":
		if from >= 0 and from < size:
			all[from] = {"item": bag, "count": 1}
		else:
			over.push_front({"item": bag, "count": 1})
	for s: Dictionary in over:
		var free := all.find({})
		if free < 0:
			return false
		all[free] = s
	_slots = all
	bag = new_bag
	changed.emit()
	bag_changed.emit()
	return true


## How many uses the tool in slot `i` has left (0: worn out), or -1 if what is there does not wear.
func uses_left(i: int) -> int:
	var s := slot(i)
	var uses := registry.uses(str(s.get("item", "")))
	return maxi(uses - int(s.get("wear", 0)), 0) if uses > 0 else -1


## The item in slot `i` as far as it still works: "" for an empty slot or a worn-out tool.
func working_item(i: int) -> String:
	return "" if uses_left(i) == 0 else str(slot(i).get("item", ""))


## The enchantments of the tool in slot `i`: {id: rank}.
func enchantments(i: int) -> Dictionary:
	return (slot(i).get("ench", {}) as Dictionary).duplicate()


## Puts one more rank of `id` on the tool in slot `i`.
func enchant(i: int, id: String) -> void:
	if uses_left(i) < 0:
		return
	var e := enchantments(i)
	e[id] = int(e.get(id, 0)) + 1
	_slots[i]["ench"] = Enchantments.clean(e)
	if e.has("everlasting"):
		(_slots[i] as Dictionary).erase("wear")
	changed.emit()


## Puts one tool `item` with `ench` ({id: rank}) in an empty slot. False if there is none.
func add_enchanted(item: String, ench: Dictionary) -> bool:
	for i in _slots.size():
		if (_slots[i] as Dictionary).is_empty():
			_slots[i] = {"item": item, "count": 1, "ench": Enchantments.clean(ench)}
			changed.emit()
			return true
	return false


## The tool in slot `i` has been used (`times`). `roll` (0..1): whether that wears it, if its enchantments make it last.
func wear(i: int, roll: float = 0.0, times: int = 1) -> void:
	if uses_left(i) > 0 and roll < Enchantments.wear_chance(enchantments(i)):
		_slots[i]["wear"] = mini(int(_slots[i].get("wear", 0)) + times, registry.uses(_slots[i].item))
		changed.emit()


## The tool in slot `i` gets `by` uses back (all of them by default).
func mend(i: int, by: int = 1000000) -> void:
	if uses_left(i) < 0 or not (_slots[i] as Dictionary).has("wear"):
		return
	_slots[i]["wear"] = maxi(int(_slots[i].wear) - by, 0)
	if _slots[i].wear == 0:
		(_slots[i] as Dictionary).erase("wear")
	changed.emit()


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


## S21-1: the one thing in slot `i` becomes one `item` (a bucket is filled). False (and nothing changes) if there is not exactly one.
func exchange(i: int, item: String) -> bool:
	if slot(i).is_empty() or int(slot(i).count) != 1 or not registry.has_item(item):
		return false
	_slots[i] = {"item": item, "count": 1}
	changed.emit()
	return true


## Removes `amount` of what is in slot `i`, or nothing (S7-5: what is in the hand is eaten, not another like it).
func take_from(i: int, amount: int) -> bool:
	var s := slot(i)
	if amount <= 0 or s.is_empty() or int(s.count) < amount:
		return false
	_slots[i].count = int(s.count) - amount
	if int(_slots[i].count) == 0:
		_slots[i] = {}
	changed.emit()
	return true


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


## S6-19: hands one of what is in slot `i` (`whole`: all of it) to `other`. Returns how many went; what does not fit stays.
## A tool goes as it is, with its wear and its enchantments.
func hand_to(other: Inventory, i: int, whole: bool) -> int:
	var s := slot(i)
	if s.is_empty() or other == null or other == self:
		return 0
	var n := int(s.count) if whole else 1
	if registry.max_stack(s.item) == 1:
		var free := other._slots.find({})
		if free < 0:
			return 0
		other._slots[free] = s.duplicate(true)
		_slots[i] = {}
		other.changed.emit()
		changed.emit()
		return 1
	n -= other.add(s.item, n)
	if n > 0:
		_slots[i]["count"] = int(s.count) - n
		if int(_slots[i].count) <= 0:
			_slots[i] = {}
		changed.emit()
	return n


## Moves slot `from` onto slot `to`: into an empty slot, onto a stack of the same item (as much as
## fits; the rest stays behind), or swapping with a different item. Returns false (and changes
## nothing) if either index is out of range, `from` is empty, or they are the same slot.
## S7-21: `amount`: only so many of the stack (0: all of it); these never swap.
func move(from: int, to: int, amount: int = 0) -> bool:
	if from < 0 or to < 0 or from >= _slots.size() or to >= _slots.size() or from == to:
		return false
	var a: Dictionary = _slots[from]
	var b: Dictionary = _slots[to]
	if a.is_empty() or amount < 0:
		return false
	if amount > 0 and amount < int(a["count"]):
		return _move_some(from, self, to, amount)
	if not b.is_empty() and b["item"] == a["item"]:
		var put := mini(registry.max_stack(a["item"]) - int(b["count"]), int(a["count"]))
		if put <= 0:
			if a == b or registry.max_stack(a["item"]) > 1:
				return false  # that stack is already full
			_slots[from] = b  # (two tools, not equally worn, change places)
			_slots[to] = a
			changed.emit()
			return true
		b["count"] = int(b["count"]) + put
		a["count"] = int(a["count"]) - put
		if int(a["count"]) == 0:
			_slots[from] = {}
	else:
		_slots[from] = b
		_slots[to] = a
	changed.emit()
	return true


## `amount` (fewer than all) of slot `from` go to slot `to` of `other`, as many as fit: an empty slot or the same item.
func _move_some(from: int, other: Inventory, to: int, amount: int) -> bool:
	var a: Dictionary = _slots[from]
	var b: Dictionary = other._slots[to]
	if not b.is_empty() and b["item"] != a["item"]:
		return false
	var there := int(b.get("count", 0))
	var put := mini(amount, registry.max_stack(a["item"]) - there)
	if put <= 0:
		return false
	other._slots[to] = {"item": a["item"], "count": there + put}
	a["count"] = int(a["count"]) - put
	changed.emit()
	if other != self:
		other.changed.emit()
	return true


## Moves slot `from` of this onto slot `to` of `other` (a chest and a pack), as move() does within one: into an empty
## slot, onto the same item as far as it fits, or swapping. False (and nothing changes) if it cannot.
func move_to(from: int, other: Inventory, to: int, amount: int = 0) -> bool:
	if other == self:
		return move(from, to, amount)
	if from < 0 or to < 0 or from >= _slots.size() or to >= other._slots.size() or (_slots[from] as Dictionary).is_empty():
		return false
	var a: Dictionary = _slots[from]
	if amount < 0:
		return false
	if amount > 0 and amount < int(a["count"]):
		return _move_some(from, other, to, amount)
	var b: Dictionary = other._slots[to]
	if not b.is_empty() and b["item"] == a["item"]:
		var put := mini(registry.max_stack(a["item"]) - int(b["count"]), int(a["count"]))
		if put <= 0:
			if a == b or registry.max_stack(a["item"]) > 1:
				return false
			_slots[from] = b
			other._slots[to] = a
			changed.emit()
			other.changed.emit()
			return true
		b["count"] = int(b["count"]) + put
		a["count"] = int(a["count"]) - put
		if int(a["count"]) == 0:
			_slots[from] = {}
	else:
		_slots[from] = b
		other._slots[to] = a
	changed.emit()
	other.changed.emit()
	return true


## Sends the whole stack in slot `from` over to `other`, wherever it fits there; what does not fit stays.
## False if none of it did.
func send_to(from: int, other: Inventory) -> bool:
	var s := slot(from)
	if s.is_empty() or other == self:
		return false
	if s.size() > 2:  # a used tool goes over as it is
		var free := other._slots.find({})
		if free < 0:
			return false
		other._slots[free] = s
		_slots[from] = {}
		changed.emit()
		other.changed.emit()
		return true
	var left := other.add(s["item"], int(s["count"]))
	if left == int(s["count"]):
		return false
	_slots[from] = {} if left == 0 else {"item": s["item"], "count": left}
	changed.emit()
	return true


## S20-1: puts in order all that `parts` hold together (the halves of a chest): like with like in full stacks, in the order of the
## item list, from the first slot on. Tools that are worn or enchanted stay as they are. True if anything changed.
static func tidy(parts: Array) -> bool:
	if parts.is_empty():
		return false
	var reg: ItemRegistry = (parts[0] as Inventory).registry
	var total := {}
	var odd: Array = []  # worn and enchanted things
	for inv: Inventory in parts:
		for s: Dictionary in inv._slots:
			if s.size() > 2:
				odd.append(s)
			elif not s.is_empty():
				total[s.item] = int(total.get(s.item, 0)) + int(s.count)
	var all: Array = odd.duplicate()
	for item: String in total:
		var left := int(total[item])
		while left > 0:
			var n := mini(left, reg.max_stack(item))
			all.append({"item": item, "count": n})
			left -= n
	var order := {}
	for item: String in reg.item_ids():
		order[item] = order.size()
	var key := func(s: Dictionary) -> Array: return [int(order.get(s.item, 9999)), -int(s.count), int(s.get("wear", 0)), str(s.get("ench", ""))]
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return key.call(a) < key.call(b))
	var changed_parts: Array = []
	for inv: Inventory in parts:
		var now: Array = []
		for i in inv._slots.size():
			now.append(all.pop_front() if not all.is_empty() else {})
		if now != inv._slots:
			inv._slots = now
			changed_parts.append(inv)
	for inv: Inventory in changed_parts:  # (once all of them are right)
		inv.changed.emit()
	return not changed_parts.is_empty()


func is_empty() -> bool:
	return _slots.all(func(s: Dictionary) -> bool: return s.is_empty())


func to_dict() -> Dictionary:
	var slots: Array = []
	for s in _slots:
		slots.append((s as Dictionary).duplicate(true))
	var out := {"format_version": FORMAT_VERSION, "slots": slots}
	if bag != "":
		out["bag"] = bag
	return out


static func from_dict(d: Dictionary, p_registry: ItemRegistry, slot_count: int = SLOT_COUNT) -> Inventory:
	var inv := Inventory.new(p_registry, slot_count)
	var old_uses := JsonUtil.int_or(d.get("format_version"), FORMAT_VERSION) < 4
	if p_registry.room(str(d.get("bag", ""))) > 0:
		inv.bag = str(d.bag)
		for k in p_registry.room(inv.bag):
			inv._slots.append({})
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
				var worn := clampi(JsonUtil.int_or(s.get("wear"), 0) / (2 if old_uses else 1), 0, p_registry.uses(item))
				if worn > 0:
					inv._slots[i]["wear"] = worn
				var ench := Enchantments.clean(s.get("ench")) if p_registry.uses(item) > 0 else {}
				if not ench.is_empty():
					inv._slots[i]["ench"] = ench
	return inv


## Replaces every slot with `other`'s (e.g. a client applying the host's copy) and emits changed.
func replace_with(other: Inventory) -> void:
	_slots = other.to_dict()["slots"]
	bag = other.bag
	_base = other._base
	changed.emit()


func duplicate_inventory() -> Inventory:
	return Inventory.from_dict(to_dict(), registry, _base)
