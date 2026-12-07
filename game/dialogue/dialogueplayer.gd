extends Control

signal dialogue_finished

const SKIP_HOLD_DURATION := 0.65

@export_file("*.json") var d_file
@export var player_speaker_names: PackedStringArray = PackedStringArray(["苏锦", "玩家", "Player"])

var dialogue = []
var current_dialogue_id = 0
var d_active = false

var _bubble_offset: Vector2 = Vector2(-31.0, -54.0)
var _follow_target: Node2D = null
var _skip_hold_time: float = 0.0
var _skip_layer: CanvasLayer = null
var _skip_panel: PanelContainer = null
var _skip_label: Label = null
var _skip_bar: ProgressBar = null


func _ready():
	_bubble_offset = $NinePatchRect.position
	$NinePatchRect.z_index = 20
	$NinePatchRect.visible = false
	_build_skip_hud()


func _process(delta: float) -> void:
	if not d_active:
		return
	_update_bubble_position()
	if DisplayServer.get_name() != "headless":
		var holding := Input.is_key_pressed(KEY_SPACE) or Input.is_action_pressed("ui_accept")
		advance_skip_hold(delta, holding)


func start():
	if d_active:
		return
	d_active = true
	_skip_hold_time = 0.0
	if _skip_bar != null:
		_skip_bar.value = 0.0
	if _skip_panel != null:
		_skip_panel.visible = true
	$NinePatchRect.visible = true
	dialogue = load_dialogue()
	current_dialogue_id = -1
	next_script()


func load_dialogue():
	var path: String = str(d_file) if (d_file != null and str(d_file) != "") else "res://dialogue/worker_dialogue1.json"
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return []
	var content: Variant = JSON.parse_string(file.get_as_text())
	if typeof(content) != TYPE_ARRAY:
		return []
	return content


func _input(event):
	if !d_active:
		return
	if event.is_action_pressed("ui_accept") and not event.is_echo():
		next_script()


func advance_skip_hold(delta: float, is_holding: bool) -> bool:
	if not d_active:
		return false
	if is_holding:
		_skip_hold_time += delta
		if _skip_bar != null:
			_skip_bar.value = clampf(_skip_hold_time / SKIP_HOLD_DURATION * 100.0, 0.0, 100.0)
		if _skip_hold_time >= SKIP_HOLD_DURATION:
			skip_all()
			return true
	else:
		_skip_hold_time = 0.0
		if _skip_bar != null:
			_skip_bar.value = 0.0
	return false


func skip_all() -> void:
	finish_dialogue()


func finish_dialogue() -> void:
	if not d_active:
		return
	d_active = false
	_follow_target = null
	_skip_hold_time = 0.0
	$NinePatchRect.visible = false
	if _skip_bar != null:
		_skip_bar.value = 0.0
	if _skip_panel != null:
		_skip_panel.visible = false
	emit_signal("dialogue_finished")


func next_script():
	current_dialogue_id += 1
	if current_dialogue_id >= len(dialogue):
		finish_dialogue()
		return

	var line: Dictionary = dialogue[current_dialogue_id]
	var speaker_name := str(line.get("name", ""))
	_follow_target = _resolve_speaker_target(speaker_name)
	_update_bubble_position()

	$NinePatchRect/Name.text = speaker_name
	$NinePatchRect/Text.text = str(line.get("text", ""))


func _resolve_speaker_target(speaker_name: String) -> Node2D:
	if player_speaker_names.has(speaker_name) and get_tree() != null:
		var npc_node := get_parent()
		if npc_node != null and npc_node.get_parent() != null:
			var sibling_player := npc_node.get_parent().get_node_or_null("player") as Node2D
			if sibling_player != null and not sibling_player.is_queued_for_deletion():
				return sibling_player
		for candidate in get_tree().get_nodes_in_group("player"):
			if candidate is Node2D and not candidate.is_queued_for_deletion():
				return candidate as Node2D
	return get_parent() as Node2D


func _update_bubble_position() -> void:
	if is_instance_valid(_follow_target):
		$NinePatchRect.global_position = _follow_target.global_position + _bubble_offset


func _build_skip_hud() -> void:
	_skip_layer = CanvasLayer.new()
	_skip_layer.layer = 15
	add_child(_skip_layer)

	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_layer.add_child(root_ctrl)

	_skip_panel = PanelContainer.new()
	_skip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip_panel.anchor_left = 1.0
	_skip_panel.anchor_top = 1.0
	_skip_panel.anchor_right = 1.0
	_skip_panel.anchor_bottom = 1.0
	_skip_panel.offset_left = -360.0
	_skip_panel.offset_top = -54.0
	_skip_panel.offset_right = -16.0
	_skip_panel.offset_bottom = -16.0
	_skip_panel.visible = false

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.14, 0.82)
	style.border_color = Color(0.95, 0.82, 0.35, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	_skip_panel.add_theme_stylebox_override("panel", style)
	root_ctrl.add_child(_skip_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	_skip_panel.add_child(hbox)

	_skip_label = Label.new()
	_skip_label.text = "[空格] 下一句  |  长按 [空格] 跳过"
	_skip_label.add_theme_font_size_override("font_size", 14)
	_skip_label.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	if ResourceLoader.exists("res://src/ui/VonwaonBitmap-12px.ttf"):
		var font_res := load("res://src/ui/VonwaonBitmap-12px.ttf") as Font
		if font_res != null:
			_skip_label.add_theme_font_override("font", font_res)
	hbox.add_child(_skip_label)

	_skip_bar = ProgressBar.new()
	_skip_bar.show_percentage = false
	_skip_bar.min_value = 0.0
	_skip_bar.max_value = 100.0
	_skip_bar.custom_minimum_size = Vector2(68, 10)
	_skip_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(_skip_bar)
