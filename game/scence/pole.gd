extends Node2D

enum State { IDLE, WORKING }
@onready var player = get_tree().get_first_node_in_group("player")
@onready var anim_sprite = $AnimatedSprite2D

var current_state = State.IDLE
var player_in_range = false

func _ready():
	$Area2D.body_entered.connect(_on_body_entered)
	$Area2D.body_exited.connect(_on_body_exited)
	anim_sprite.play("idle")

func _process(delta):
	if player_in_range and Input.is_action_just_pressed("e"):
		attempt_process()

func attempt_process():
	if current_state != State.IDLE:
		return
	
	if player.inv.get_item_count("stirable") > 0:
		start_processing()
	else:
		# 可添加提示音效
		pass

func start_processing():
	current_state = State.WORKING
	player.inv.remove_item("stirable", 1)
	anim_sprite.play("working")
	
	# 启动5秒计时器
	await get_tree().create_timer(5.0).timeout
	
	# 添加paper到背包
	var paper_item = preload("res://inventory/items/paper.tres") # 修正路径
	player.collect(paper_item)
	
	# 恢复状态
	current_state = State.IDLE
	anim_sprite.play("idle")

func _on_body_entered(body):
	if body.is_in_group("player"):
		player_in_range = true


func _on_body_exited(body):
	if body.is_in_group("player"):
		player_in_range = false
