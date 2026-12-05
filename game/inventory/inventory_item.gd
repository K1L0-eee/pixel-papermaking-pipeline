extends Resource
class_name InvItem

@export var name: String = ""
@export var texture: Texture2D
@export var item_name: String = ""
@export var stackable: bool = true  # 🛠️ 新增可堆叠属性
@export var max_stack: int = 99
