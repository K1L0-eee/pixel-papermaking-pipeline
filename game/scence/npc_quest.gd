extends Control

signal quest_menu_closed

var quest1_active = false
var quest1_completed = false
var stick = 0

func _process(_delta: float) -> void:
	pass

func quest1_chat():
	$quest1_ui.visible = true
	
func next_quest():
	if !quest1_completed:
		quest1_chat()
	else:
		$no_quest.visible = true
		await get_tree().create_timer(3).timeout
		$no_quest.visible = false

func _on_yes_button_1_pressed() -> void:
	$quest1_ui.visible = false
	quest1_active = true
	stick = 0
	emit_signal("quest_menu_closed")


func _on_no_button_1_pressed() -> void:
	$quest1_ui.visible = false
	quest1_active = false
	emit_signal("quest_menu_closed")
	
func stick_collected():
	print("stick for quest")
	
func _on_player_stick_collected():
	if quest1_active and not quest1_completed:
		stick += 1
		print("任务木棍数量:", stick)
		if stick >= 3:
			quest1_active = false
			quest1_completed = true
			play_finish_quest_anim()
			var game_sys := get_node_or_null("/root/GameSystem")
			if game_sys != null and game_sys.has_method("notify_quest_completed"):
				game_sys.notify_quest_completed()
			#$QuestCompletedSound.play()
			
func play_finish_quest_anim():
	$finished_quest.visible = true
	await  get_tree().create_timer(3).timeout
	$finished_quest.visible = false
