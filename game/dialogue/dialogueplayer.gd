extends Control

signal dialogue_finished

@export_file("*.json") var d_file
@export var player_speaker_names: PackedStringArray = PackedStringArray(["苏锦", "玩家", "Player"])

var dialogue = []
var current_dialogue_id = 0
var d_active = false

var _bubble_offset: Vector2 = Vector2(-31.0, -54.0)
var _follow_target: Node2D = null


func _ready():
	_bubble_offset = $NinePatchRect.position
	$NinePatchRect.z_index = 20
	$NinePatchRect.visible = false


func _process(_delta: float) -> void:
	if d_active:
		_update_bubble_position()


func start():
	if d_active:
		return
	d_active = true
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
	if event.is_action_pressed("ui_accept"):
		next_script()


func next_script():
	current_dialogue_id += 1
	if current_dialogue_id >= len(dialogue):
		d_active = false
		_follow_target = null
		$NinePatchRect.visible = false
		emit_signal("dialogue_finished")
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
