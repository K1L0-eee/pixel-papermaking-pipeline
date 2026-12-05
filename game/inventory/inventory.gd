extends Resource
class_name Inv

signal update

@export var slots: Array[InvSlot]  # 现在InvSlot是合法的Resource类型

func insert(item: InvItem):     #插槽有物品
	var itemslots = slots.filter(func(slot): return slot.item == item) #如果插槽中的物品与我们放置的物品相等
	if !itemslots.is_empty():
		itemslots[0].amount += 1
	else:                       #如果插槽是空的
		var emptyslots = slots.filter(func(slot): return slot.item == null)
		if !emptyslots.is_empty():
			emptyslots[0].item = item
			emptyslots[0].amount = 1
	update.emit()

# 🛠️ 新增获取物品数量方法
func get_item_count(target_name: String) -> int:
	var count = 0
	for slot in slots:
		if slot.item != null and slot.item.item_name == target_name:
			count += slot.amount
	return count

# 🛠️ 新增移除物品方法
func remove_item(target_name: String, amount: int) -> bool:
	var total_removed = 0
	
	# 先遍历已有堆叠
	for slot in slots:
		if slot.item != null and slot.item.item_name == target_name:
			var remove = min(slot.amount, amount - total_removed)
			slot.amount -= remove
			total_removed += remove
			
			if slot.amount <= 0:
				slot.item = null
				slot.amount = 0
			
			if total_removed >= amount:
				break
	
	# 如果还不够，继续查找其他槽位
	if total_removed < amount:
		for i in slots.size():
			var slot = slots[i]
			if slot.item != null and slot.item.item_name == target_name:
				var remove = min(slot.amount, amount - total_removed)
				slot.amount -= remove
				total_removed += remove
				
				if slot.amount <= 0:
					slots[i] = InvSlot.new()
				
				if total_removed >= amount:
					break
	
	update.emit()
	return total_removed >= amount
