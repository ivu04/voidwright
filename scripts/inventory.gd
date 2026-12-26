class_name Inventory
extends RefCounted
## A row of slots that hold items: the suit's, or a storage part's.

signal changed

const SUIT := 26
const QUICK := 8 # of the suit's slots, the ones on the number keys
const CHEST := 24
const DEEP := 4 # a slot of a cargo container takes this many times what one of the suit does

var slots: Array[Dictionary] = [] # {"id", "count"}, or empty
var deep: int # stacks to a slot


func _init(size: int, stacks := 1) -> void:
	slots.resize(size)
	deep = stacks


## How much of this one slot takes.
func stack_of(id: String) -> int:
	return Items.DEFS[id].stack * deep


func empty() -> bool:
	return slots.all(func(s: Dictionary) -> bool: return s.is_empty())


func count(id: String) -> int:
	var sum := 0
	for s in slots:
		sum += s.count if s.get("id", "") == id else 0
	return sum


## How much more of this fits.
func room(id: String) -> int:
	var stack := stack_of(id)
	var sum := 0
	for s in slots:
		sum += stack if s.is_empty() else stack - s.count if s.id == id else 0
	return sum


## Puts something in, on top of what is there first. Returns how much did not fit.
func add(id: String, amount: int) -> int:
	var stack := stack_of(id)
	var order := range(slots.size())
	if slots.size() == SUIT and Items.is_ore(id): # the number keys are for tools
		order = range(QUICK, SUIT) + range(QUICK)
	for free: bool in [false, true]:
		for i: int in order:
			if amount <= 0:
				break
			if slots[i].is_empty() != free or (not free and slots[i].id != id):
				continue
			var had: int = slots[i].get("count", 0)
			var more := mini(stack - had, amount)
			if more > 0:
				slots[i] = {"id": id, "count": had + more}
				amount -= more
	changed.emit()
	return amount


## Takes up to `amount` out of a slot, all of it by default.
func take(index: int, amount := 1 << 30) -> Dictionary:
	var s := slots[index]
	if s.is_empty():
		return {}
	var out := {"id": s.id, "count": mini(s.count, amount)}
	slots[index] = {} if out.count == s.count else {"id": s.id, "count": s.count - out.count}
	changed.emit()
	return out


## Lays a stack in a slot. Returns what is in hand after that: the rest, or what lay there before.
func put(index: int, stack: Dictionary) -> Dictionary:
	var there := slots[index]
	var left := there
	var most := stack_of(stack.id)
	if there.is_empty() or (there.id == stack.id and there.count < most):
		var had: int = there.get("count", 0)
		var more := mini(most - had, stack.count)
		slots[index] = {"id": stack.id, "count": had + more}
		left = {} if more == stack.count else {"id": stack.id, "count": stack.count - more}
	elif stack.count > most: # from a container, more than fits here
		left = stack
	else:
		slots[index] = stack
	changed.emit()
	return left


## Moves all that fits from a slot into another inventory.
func send(index: int, to: Inventory) -> void:
	var stack := take(index)
	if stack.is_empty():
		return
	var left := to.add(stack.id, stack.count)
	if left > 0:
		slots[index] = {"id": stack.id, "count": left}
	changed.emit()


## [slot, id, count] for everything in it.
func to_data() -> Array:
	var out := []
	for i in slots.size():
		if not slots[i].is_empty():
			out.append([i, slots[i].id, slots[i].count])
	return out


## Replaces the contents. Skips entries that are not valid.
func load_data(data: Variant) -> void:
	slots.fill({})
	for d: Variant in data if data is Array else []:
		if not (d is Array and d.size() == 3 and (d[0] is float or d[0] is int) and d[1] is String and (d[2] is float or d[2] is int)):
			continue
		var i := int(d[0])
		if i < 0 or i >= slots.size() or not Items.DEFS.has(d[1]) or int(d[2]) < 1:
			continue
		slots[i] = {"id": d[1], "count": mini(int(d[2]), stack_of(d[1]))}
	changed.emit()
