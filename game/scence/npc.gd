extends CharacterBody2D

const speed = 30
var current_state = IDLE

var dir = Vector2.RIGHT
var start_pos 

var is_roaming = true
var is_chatting = false

var player
var player_in_chat_zone = false
var has_talked_to_npc: bool = false
var has_crafted_paper: bool = false

var _guide_layer: CanvasLayer = null
var _guide_label: Label = null
var _overhead_hint: Label = null

enum{
	IDLE,
	NEW_DIR,
	MOVE
}

func _ready() -> void:
	randomize()
	start_pos = position
	_build_overhead_hint()
	_build_guide_hud()
	_refresh_guide_text()
	call_deferred("_bind_player_progress")
	call_deferred("_ensure_stick_spawner")
	call_deferred("_ensure_house")

func _process(delta):
	if current_state == 0 or current_state == 1:
		$AnimatedSprite2D.play("idle")
	elif current_state == 2 and !is_chatting:
		if dir.x == -1:
			$AnimatedSprite2D.play("walk_w")
		if dir.x == 1: 
			$AnimatedSprite2D.play("walk_e")
		if dir.y == -1:
			$AnimatedSprite2D.play("walk_n")
		if dir.y == 1:
			$AnimatedSprite2D.play("walk_s")
			
	if is_roaming:
		match current_state:
			IDLE:
				pass  
			NEW_DIR:
				dir = choose([Vector2.RIGHT, Vector2.UP, Vector2.LEFT, Vector2.DOWN])
			MOVE:
				move(delta)
				
	if Input.is_action_just_pressed("chat"):
		print("chatting with npc")
		is_roaming = false
		is_chatting = true
		$AnimatedSprite2D.play("idle")
		_refresh_guide_text()
		$Dialogue.start()
	if Input.is_action_just_pressed("quest"):
		print("quest has started")
		is_roaming = false
		is_chatting = true
		$AnimatedSprite2D.play("idle")
		_refresh_guide_text()
		$npc_quest.next_quest()
		
			
func choose(array):
	array.shuffle()
	return array.front()
	
func move(delta):
	if !is_chatting:
		# 使用move_and_collide进行物理移动
		var collision = move_and_collide(dir * speed * delta)
		if collision:
			# 碰撞时随机改变方向
			dir = dir.bounce(collision.get_normal()).rotated(randf_range(-PI/4, PI/4))
			current_state = NEW_DIR  # 强制进入新方向选择状态 
		
func _on_chat_detection_area_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") or body.has_method("player"):
		player = body
		player_in_chat_zone = true
		_refresh_guide_text()


func _on_chat_detection_area_body_exited(body: Node2D) -> void:
	if body.is_in_group("player") or body.has_method("player"):
		player_in_chat_zone = false
		_refresh_guide_text()

func _on_timer_timeout() -> void:
	$Timer.wait_time = choose([0.5, 1, 1.5])
	current_state = choose([IDLE,  NEW_DIR, MOVE])
	

func _on_dialogue_dialogue_finished() -> void:
	is_chatting = false
	is_roaming = true
	has_talked_to_npc = true
	_refresh_guide_text()
	var game_sys := get_node_or_null("/root/GameSystem")
	if game_sys != null and game_sys.has_method("notify_npc_talked"):
		game_sys.notify_npc_talked()


func _on_npc_quest_quest_menu_closed() -> void:
	is_chatting = false
	is_roaming = true
	_refresh_guide_text()


func _on_player_stick_collected() -> void:
	$npc_quest.stick_collected()


func _ensure_stick_spawner() -> void:
	var world_root := get_parent()
	if world_root == null or world_root.is_queued_for_deletion():
		return
	if world_root.get_node_or_null("StickSpawner") != null:
		return
	var spawner_script := preload("res://scripts/stick_spawner.gd")
	var spawner := spawner_script.new()
	spawner.name = "StickSpawner"
	world_root.add_child(spawner)


func _ensure_house() -> void:
	var world_root := get_parent()
	if world_root == null or world_root.is_queued_for_deletion():
		return
	if world_root.get_node_or_null("House") != null:
		return
	var house_script := preload("res://scripts/house_entrance.gd")
	var house := house_script.new()
	house.name = "House"
	house.position = house.HOUSE_WORLD_POS
	world_root.add_child(house)


func _bind_player_progress() -> void:
	if get_tree() == null:
		return
	var p := get_tree().get_first_node_in_group("player")
	if p != null and p.has_signal("item_collected"):
		if not p.item_collected.is_connected(_on_player_item_collected):
			p.item_collected.connect(_on_player_item_collected)


func _on_player_item_collected(item_id: String, _amount: int) -> void:
	if item_id == "mat_paper" and not has_crafted_paper:
		has_crafted_paper = true
		_refresh_guide_text()


func _build_overhead_hint() -> void:
	_overhead_hint = Label.new()
	_overhead_hint.position = Vector2(-48, -30)
	_overhead_hint.size = Vector2(96, 16)
	_overhead_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overhead_hint.add_theme_font_size_override("font_size", 9)
	_overhead_hint.add_theme_constant_override("outline_size", 2)
	_overhead_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(_overhead_hint)


func _build_guide_hud() -> void:
	_guide_layer = CanvasLayer.new()
	_guide_layer.layer = 10
	add_child(_guide_layer)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	center.offset_top = 10.0
	center.offset_bottom = 52.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide_layer.add_child(center)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.14, 0.80)
	style.border_color = Color(0.95, 0.82, 0.35, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	_guide_label = Label.new()
	_guide_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_guide_label.add_theme_font_size_override("font_size", 16)
	_guide_label.add_theme_color_override("font_color", Color(0.98, 0.98, 1.0))
	if ResourceLoader.exists("res://src/ui/VonwaonBitmap-12px.ttf"):
		var font_res := load("res://src/ui/VonwaonBitmap-12px.ttf") as Font
		if font_res != null:
			_guide_label.add_theme_font_override("font", font_res)
	panel.add_child(_guide_label)


func _refresh_guide_text() -> void:
	if _guide_label != null:
		if not has_talked_to_npc:
			_guide_label.text = "提示：请先按 [C] 键与 NPC 对话了解造纸流程（[Q] 接任务 · [J] 砍竹 · [E] 工位交互 · [I] 背包）"
		elif not has_crafted_paper:
			_guide_label.text = "下一步：按 [J] 砍伐 5 棵竹子，再依次靠近工位按 [E] 造纸（[I] 背包 · [Q] NPC 任务）"
		else:
			_guide_label.text = "已完成手工造纸！可按 [E] 继续体验工位，或按 [Q] 查看 NPC 任务"

	if _overhead_hint != null:
		_overhead_hint.visible = not is_chatting
		if not has_talked_to_npc:
			_overhead_hint.text = "! 按 [C] 对话"
			_overhead_hint.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45, 1.0))
		else:
			_overhead_hint.text = "[C] 对话 / [Q] 任务"
			var alpha := 1.0 if player_in_chat_zone else 0.72
			_overhead_hint.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, alpha))
