extends Area2D

# 导出物品数据（在编辑器绑定）
@export var item: InvItem 
@onready var pick:AudioStreamPlayer = $pick
func _ready():
	# 播放掉落动画
	$AnimationPlayer.play("falling_from_bamboo")
	await $AnimationPlayer.animation_finished
	
	# 播放渐隐动画
	$AnimationPlayer.play("fade")
	await $AnimationPlayer.animation_finished
	
	queue_free()

# 当玩家接触时收集
func _on_body_entered(body):
	if body.has_method("collect"):
		body.collect(item)
		queue_free()
		pick.play()
