extends Node2D

@export var paste_item: InvItem  # 在编辑器绑定paste.tres
@onready var animation_player = $AnimatedSprite2D

var is_burning = false
var player_in_range = false

func _ready():
	animation_player.play("idle")

func _process(delta):
	if player_in_range and Input.is_action_just_pressed("e") and not is_burning:
		try_start_burning()

func try_start_burning():
	var player = get_tree().get_first_node_in_group("player")
	if not player:
		return
	
	# 检查纤维数量
	if player.inv.get_item_count("fiber") >= 1:
		if player.inv.remove_item("fiber", 1):
			start_burning()
		else:
			print("移除纤维失败")
	else:
		print("需要至少1个纤维")

func start_burning():
	is_burning = true
	animation_player.play("burn")
	$Timer.start(5.0)
	await $Timer.timeout
	complete_burning()

func complete_burning():
	# 生成糊状物
	var player = get_tree().get_first_node_in_group("player")
	if player:
		player.inv.insert(paste_item)
	animation_player.play("idle")
	is_burning = false

func _on_interact_area_body_entered(body):
	if body.has_method("player"):
		player_in_range = true

func _on_interact_area_body_exited(body):
	if body.has_method("player"):
		player_in_range = false
