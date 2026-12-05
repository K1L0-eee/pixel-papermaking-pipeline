# flash.gd 修改后的代码
extends Node2D

@export var fiber_item: InvItem
var player_in_range = false

func _ready():
	$AnimatedSprite2D.play("idle")
	$pickable_area.body_entered.connect(_on_body_entered)
	$pickable_area.body_exited.connect(_on_body_exited)

func _process(delta):
	if player_in_range and Input.is_action_just_pressed("e"):
		check_and_exchange()

func _on_body_entered(body):
	if body.has_method("player"):
		player_in_range = true

func _on_body_exited(body):
	if body.has_method("player"):
		player_in_range = false

# 🛠️ 修改兑换逻辑
func check_and_exchange():
	var player = get_tree().get_first_node_in_group("player")
	if not player:
		return
	
	# 获取竹子总数
	var bamboo_total = player.inv.get_item_count("bamboo")
	
	if bamboo_total >= 5:
		# 尝试移除5个
		if player.inv.remove_item("bamboo", 5):
			# 添加纤维
			player.inv.insert(fiber_item)
			queue_free()
			print("兑换成功！获得纤维")
		else:
			print("兑换失败：库存操作错误")
	else:
		print("需要5个竹子才能兑换")
		# 可以在这里添加UI提示
