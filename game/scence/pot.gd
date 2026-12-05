extends Node2D

enum State { IDLE, WASHING }
@onready var player = get_tree().get_first_node_in_group("player")

var current_state = State.IDLE
var player_in_range = false

func _ready():
	$Area2D.body_entered.connect(_on_body_entered)
	$Area2D.body_exited.connect(_on_body_exited)
	$AnimatedSprite2D.play("idle")

func _process(delta):
	if player_in_range and Input.is_action_just_pressed("e"):
		attempt_washing()

func attempt_washing():
	if current_state != State.IDLE:
		return
	
	if player.inv.get_item_count("paste") > 0:
		start_washing()
	else:
		# 可以在这里添加提示音效
		pass

func start_washing():
	current_state = State.WASHING
	player.inv.remove_item("paste", 1)
	$AnimatedSprite2D.play("washing")
	
	# 启动计时器
	await get_tree().create_timer(5.0).timeout
	
	# 添加white到背包
	var white_item = preload("res://inventory/items/white.tres") # 替换实际路径
	player.collect(white_item)
	
	# 回到空闲状态
	current_state = State.IDLE
	$AnimatedSprite2D.play("idle")

func _on_body_entered(body):
	if body.is_in_group("player"):
		player_in_range = true


func _on_body_exited(body):
	if body.is_in_group("player"):
		player_in_range = false
