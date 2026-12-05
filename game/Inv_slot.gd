# InvSlot.gd
extends Resource
class_name InvSlot
var item: InvItem
var amount: int

func _init(_item: InvItem = null, _amount: int = 0):
	item = _item
	amount = _amount
