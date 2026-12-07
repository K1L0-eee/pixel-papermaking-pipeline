extends Node
class_name GameGlobal  # 必须添加这一行！

# 任务追踪
var has_bamboo = false
var has_fiber = false

# 玩家状态
var player_position = Vector2.ZERO

# 场景切换返回点（如走出屋子时回到门外）
var return_world_position: Vector2 = Vector2.ZERO
var use_return_position: bool = false

# 系统设置
var game_language = "zh_CN"


func set_return_world_position(pos: Vector2) -> void:
	return_world_position = pos
	use_return_position = true
