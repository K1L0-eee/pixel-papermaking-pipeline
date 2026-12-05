extends Node2D

@onready var player = get_tree().get_first_node_in_group("player")


var player_in_range = false

func _ready():
	$Area2D.body_entered.connect(_on_body_entered)
	$Area2D.body_exited.connect(_on_body_exited)
	# 如果有动画，初始化动画
	if $AnimatedSprite2D:
		$AnimatedSprite2D.play("idle")

func _process(delta):
	if player_in_range and Input.is_action_just_pressed("e"):
		attempt_stir()

func attempt_stir():
	# 检查是否有white
	if player.inv.get_item_count("white") > 0:
		process_stir()
	else:
		# 可添加提示音效
		pass

func process_stir():
	# 移除white
	player.inv.remove_item("white", 1)
	# 添加stirable
	var stirable_item = preload("res://inventory/items/stirable.tres") # 修正路径
	player.collect(stirable_item)

func _on_body_entered(body):
	if body.is_in_group("player"):
		player_in_range = true


func _on_body_exited(body):
	if body.is_in_group("player"):
		player_in_range = false
