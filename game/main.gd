extends Control

const NORMAL_CHAR_INTERVAL := 0.1
const FAST_CHAR_INTERVAL := 0.022
const FAST_AUTO_ADVANCE_DELAY := 0.14

var txtArr = ["我叫苏锦", "今天是我拿到造纸术手稿的第231天", "已经穿越到这个世界很久了", "是时候为一切做出一些改变了", "＠(￣-￣)＠"]
var current_index := 0
var is_typing := false
var is_waiting_input := false
var _is_fast_forwarding := false
var _is_transitioning := false
var _auto_advance_elapsed := 0.0
var _hint_label: Label = null

@onready var anim_player = $CanvasLayer/AnimationPlayer


func _ready() -> void:
	$dialogue_box.visible = true
	_build_hint_label()
	$TextTimer.wait_time = NORMAL_CHAR_INTERVAL
	$TextTimer.timeout.connect(_on_TextTimer_timeout)

	anim_player.play("fade_in")
	await anim_player.animation_finished
	if not _is_transitioning:
		showText()


func _process(delta: float) -> void:
	if DisplayServer.get_name() != "headless":
		var z_held := Input.is_key_pressed(KEY_Z)
		if z_held != _is_fast_forwarding:
			set_fast_forward(z_held)

	if _is_fast_forwarding and is_waiting_input and not _is_transitioning:
		_auto_advance_elapsed += delta
		if _auto_advance_elapsed >= FAST_AUTO_ADVANCE_DELAY:
			_auto_advance_elapsed = 0.0
			_advance_dialogue()
	else:
		_auto_advance_elapsed = 0.0


func set_fast_forward(enabled: bool) -> void:
	_is_fast_forwarding = enabled
	$TextTimer.wait_time = FAST_CHAR_INTERVAL if enabled else NORMAL_CHAR_INTERVAL
	if is_typing and $TextTimer.time_left > $TextTimer.wait_time:
		$TextTimer.start()
	if anim_player != null:
		anim_player.speed_scale = 3.0 if enabled else 1.0
	if _hint_label != null:
		if enabled:
			_hint_label.text = "[Z] 加速播放中 >>"
			_hint_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42))
		else:
			_hint_label.text = "按任意键继续  |  按住 [Z] 加速播放"
			_hint_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and is_waiting_input and not _is_transitioning:
		_advance_dialogue()


func _advance_dialogue() -> void:
	if _is_transitioning:
		return
	is_waiting_input = false
	if current_index < txtArr.size() - 1:
		current_index += 1
		start_typing()
	else:
		_is_transitioning = true
		anim_player.play("fade_out")
		await anim_player.animation_finished
		call_deferred("change_to_world_scene")


func change_to_world_scene() -> void:
	if get_tree():
		get_tree().change_scene_to_file("res://scence/world.tscn")
	else:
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


func _build_hint_label() -> void:
	_hint_label = Label.new()
	_hint_label.anchor_left = 1.0
	_hint_label.anchor_top = 1.0
	_hint_label.anchor_right = 1.0
	_hint_label.anchor_bottom = 1.0
	_hint_label.offset_left = -380.0
	_hint_label.offset_top = -42.0
	_hint_label.offset_right = -20.0
	_hint_label.offset_bottom = -12.0
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.add_theme_font_size_override("font_size", 16)
	_hint_label.add_theme_constant_override("outline_size", 2)
	_hint_label.add_theme_color_override("font_outline_color", Color.BLACK)
	if ResourceLoader.exists("res://src/ui/VonwaonBitmap-12px.ttf"):
		var font_res := load("res://src/ui/VonwaonBitmap-12px.ttf") as Font
		if font_res != null:
			_hint_label.add_theme_font_override("font", font_res)
	$CanvasLayer.add_child(_hint_label)
	set_fast_forward(false)
