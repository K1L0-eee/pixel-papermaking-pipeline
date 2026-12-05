extends Area2D

var hit_count = 0
var is_dying = false

# 导出物品资源（绑定bamboo.tres）
@export var drop_item: InvItem  

func _ready():
	area_entered.connect(_on_damage_area_entered)

func _on_damage_area_entered(area):
	if area.name == "damageBox" and !is_dying:
		hit_count += 1
		print("竹子被攻击，当前次数：", hit_count)
		
		if hit_count >= 3:
			is_dying = true
			start_dying_sequence()

func start_dying_sequence():
	# 播放砍伐动画（不需要生成掉落物）
	#$AnimationPlayer.play("falling_from_bamboo")
	#await $AnimationPlayer.animation_finished
	
	# 直接添加物品到背包
	var player = get_tree().get_first_node_in_group("player")
	if player:
		player.collect(drop_item)
		print("获得竹子：", drop_item.name)

	# 播放渐隐动画
	#$AnimationPlayer.play("fade")
	#await $AnimationPlayer.animation_finished
	
	queue_free()
