extends Control

var txtArr = ["我叫苏锦","今天是我拿到造纸术手稿的第231天","已经穿越到这个世界很久了","是时候为一切做出一些改变了","＠(￣-￣)＠"]
var current_index := 0
var is_typing := false
var is_waiting_input := false
@onready var anim_player = $CanvasLayer/AnimationPlayer

func _ready() -> void:
	$dialogue_box.visible = true  # 确保对话框可见
	anim_player.play("fade_in")
	await anim_player.animation_finished
	showText()  # 自动开始播放文字
	$TextTimer.wait_time = 0.1  # 每个字符显示间隔时间
	# Godot 4 新版信号连接方式
	$TextTimer.timeout.connect(_on_TextTimer_timeout)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and is_waiting_input:
		if current_index < txtArr.size() - 1:
			current_index += 1
			start_typing()
		else:
			# 全部对话结束后跳转到主世界
			anim_player.play("fade_out")
			await anim_player.animation_finished
			# 使用call_deferred确保在安全的时候切换场景
			call_deferred("change_to_world_scene")
		is_waiting_input = false

func change_to_world_scene():
	# 确保在场景树可用时切换场景
	if get_tree():
		get_tree().change_scene_to_file("res://scence/world.tscn")
	else:
		# 如果get_tree()为null，使用其他方法
		print("场景树不可用，无法切换场景")

func showText() -> void:
	$dialogue_box.visible = true
	start_typing()

func start_typing() -> void:
	$dialogue_box/RichTextLabel.visible_characters = 0
	$dialogue_box/RichTextLabel.text = txtArr[current_index]
	is_typing = true
	$TextTimer.start()

func _on_TextTimer_timeout() -> void:
	if $dialogue_box/RichTextLabel.visible_characters < len(txtArr[current_index]):
		$dialogue_box/RichTextLabel.visible_characters += 1
	else:
		$TextTimer.stop()
		is_typing = false
		is_waiting_input = true
