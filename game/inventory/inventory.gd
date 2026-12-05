extends Resource
class_name Inv

signal update

@export var slots: Array[InvSlot]


func _normalize_key(key: String) -> String:
	return key.trim_prefix("mat_")


func _effective_max_stack(item: InvItem) -> int:
	if item == null:
		return 1
	if not item.stackable:
		return 1
	return maxi(1, item.max_stack)


func insert(item: InvItem, amount: int = 1) -> bool:
	if item == null or amount <= 0:
		return false

	var max_stack := _effective_max_stack(item)
	var item_key := _normalize_key(item.item_name)

	# 事务性容量预检：若剩余空间不足以容纳全部 amount，不发生任何部分写入
	var available_capacity := 0
	for slot in slots:
		if slot.item == null:
			available_capacity += max_stack
		elif item.stackable and _normalize_key(slot.item.item_name) == item_key:
			available_capacity += maxi(0, max_stack - slot.amount)
	if available_capacity < amount:
		return false

	var remaining := amount

	# 1. 优先合并进同类未满堆叠槽位
	if item.stackable:
		for slot in slots:
			if remaining <= 0:
				break
			if slot.item != null and _normalize_key(slot.item.item_name) == item_key:
				var space := maxi(0, max_stack - slot.amount)
				if space > 0:
					var add_cnt := mini(space, remaining)
					slot.amount += add_cnt
					remaining -= add_cnt

	# 2. 剩余部分放入空槽位
	for slot in slots:
		if remaining <= 0:
			break
		if slot.item == null:
			var add_cnt := mini(max_stack, remaining)
			slot.item = item
			slot.amount = add_cnt
			remaining -= add_cnt

	update.emit()
	return true


func get_item_count(target_name: String) -> int:
	var target_key := _normalize_key(target_name)
	var count := 0
	for slot in slots:
		if slot.item != null and _normalize_key(slot.item.item_name) == target_key:
			count += slot.amount
	return count


func remove_item(target_name: String, amount: int) -> bool:
	if amount <= 0:
		return false
	# 事务性总量前置校验：数量不足直接返回 false，零副作用
	if get_item_count(target_name) < amount:
		return false

	var target_key := _normalize_key(target_name)
	var remaining := amount
	for slot in slots:
		if remaining <= 0:
			break
		if slot.item != null and _normalize_key(slot.item.item_name) == target_key:
			var take := mini(slot.amount, remaining)
			slot.amount -= take
			remaining -= take
			if slot.amount <= 0:
				slot.item = null
				slot.amount = 0

	update.emit()
	return true
