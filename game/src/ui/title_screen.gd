extends Control
@onready var anim_player: AnimationPlayer = $CanvasLayer/AnimationPlayer
@onready var fade_overlay: ColorRect = $CanvasLayer/FadeOverlay

var is_transitioning = false  # 防止重复点击

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# 初始状态全透明
	fade_overlay.modulate = Color(1, 1, 1, 0)  # 使用modulate控制透明度
	fade_overlay.visible = true



# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass
 

func _on_button_pressed():
	if is_transitioning: 
		return
	
	is_transitioning = true
	
	# 安全播放动画
	if anim_player.has_animation("fade_out"):
		anim_player.play("fade_out")
		await anim_player.animation_finished
	else:
		push_error("找不到fade_out动画")
	
	# 安全切换场景
	if ResourceLoader.exists("res://scence/main.tscn"):
		get_tree().change_scene_to_file("res://scence/main.tscn")
	else:
		push_error("场景文件不存在")
		is_transitioning = false


func _on_button_2_pressed() -> void:
	pass # Replace with function body.	


func _on_button_3_pressed() -> void:
	get_tree().quit()
