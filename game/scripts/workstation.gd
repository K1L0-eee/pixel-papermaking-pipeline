extends Node2D
class_name Workstation

enum State { IDLE, WORKING }

signal process_started(process_id: String)
signal process_completed(process_id: String, output_material_id: String, output_count: int)
signal process_failed(process_id: String, reason: String)

@export var process_id: String = ""

var current_state: State = State.IDLE
var player_in_range: bool = false

var _active_player: Node = null
var _active_config: Dictionary = {}
var _elapsed_sec: float = 0.0
var _work_timer: Timer = null
var _feedback_timer: Timer = null
var _progress_bar: ProgressBar = null
var _feedback_label: Label = null
var _anim_sprite: AnimatedSprite2D = null
var _interact_area: Area2D = null


func _ready() -> void:
	_anim_sprite = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	_interact_area = _find_interact_area()
	if _interact_area != null:
		if (
			not _interact_area.body_entered.is_connected(_on_body_entered)
			and not _interact_area.body_entered.is_connected(_on_interact_area_body_entered)
		):
			_interact_area.body_entered.connect(_on_body_entered)
		if (
			not _interact_area.body_exited.is_connected(_on_body_exited)
			and not _interact_area.body_exited.is_connected(_on_interact_area_body_exited)
		):
			_interact_area.body_exited.connect(_on_body_exited)

	_work_timer = Timer.new()
	_work_timer.one_shot = true
	_work_timer.timeout.connect(_on_work_timer_timeout)
	add_child(_work_timer)

	_feedback_timer = Timer.new()
	_feedback_timer.one_shot = true
	_feedback_timer.timeout.connect(_on_feedback_timer_timeout)
	add_child(_feedback_timer)

	_build_overhead_ui()
	apply_config()


func _process(delta: float) -> void:
	if current_state == State.WORKING and _active_config.has("duration_sec"):
		_elapsed_sec += delta
		var dur := maxf(0.01, float(_active_config["duration_sec"]))
		if _progress_bar != null:
			_progress_bar.value = clampf(_elapsed_sec / dur * 100.0, 0.0, 100.0)

	if player_in_range and Input.is_action_just_pressed("e"):
		try_interact()


func apply_config() -> void:
	var cfg := _get_process_config()
	if cfg.is_empty():
		return

	if _interact_area != null:
		var col_shape := _interact_area.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if col_shape != null and col_shape.shape is CircleShape2D:
			var circle := (col_shape.shape as CircleShape2D).duplicate() as CircleShape2D
			circle.radius = float(cfg.get("interact_radius", circle.radius))
			col_shape.shape = circle

	_play_anim(str(cfg.get("idle_anim", "idle")))


func try_interact(target_player: Node = null) -> bool:
	if current_state != State.IDLE:
		_show_feedback("加工中...")
		process_failed.emit(process_id, "busy")
		return false

	var cfg := _get_process_config()
	if cfg.is_empty():
		_show_feedback("缺少工序配置")
		process_failed.emit(process_id, "missing_config")
		return false

	var player := target_player
	if player == null and get_tree() != null:
		player = get_tree().get_first_node_in_group("player")
	if player == null or player.get("inv") == null:
		process_failed.emit(process_id, "no_player")
		return false

	var input_id := str(cfg.get("input_material_id", ""))
	var input_count := int(cfg.get("input_count", 1))
	var have := int(player.inv.get_item_count(input_id))
	if have < input_count:
		_show_feedback("需要%s x%d (当前%d)" % [_get_material_name(input_id), input_count, have])
		process_failed.emit(process_id, "insufficient_materials")
		return false

	if not player.inv.remove_item(input_id, input_count):
		process_failed.emit(process_id, "insufficient_materials")
		return false

	current_state = State.WORKING
	_active_player = player
	_active_config = cfg
	_elapsed_sec = 0.0
	_play_anim(str(cfg.get("work_anim", "idle")))

	if _progress_bar != null:
		_progress_bar.value = 0.0
		_progress_bar.visible = true

	_work_timer.start(maxf(0.05, float(cfg.get("duration_sec", 1.0))))
	process_started.emit(process_id)
	return true


func complete_immediately_for_test() -> bool:
	if current_state != State.WORKING:
		return false
	if _work_timer != null:
		_work_timer.stop()
	return _finish_current_process()


func _on_work_timer_timeout() -> void:
	_finish_current_process()


func _finish_current_process() -> bool:
	if current_state != State.WORKING or _active_config.is_empty():
		return false

	var cfg := _active_config
	var player := _active_player
	var output_id := str(cfg.get("output_material_id", ""))
	var output_count := int(cfg.get("output_count", 1))
	var loader := _get_data_loader()
	var out_item: InvItem = loader.get_material_resource(output_id) if loader != null else null

	var delivered := false
	if is_instance_valid(player) and out_item != null and player.has_method("collect"):
		delivered = bool(player.collect(out_item, output_count))

	if not delivered:
		var in_id := str(cfg.get("input_material_id", ""))
		var in_count := int(cfg.get("input_count", 1))
		var in_item: InvItem = loader.get_material_resource(in_id) if loader != null else null
		if is_instance_valid(player) and player.get("inv") != null and in_item != null:
			player.inv.insert(in_item, in_count)
		current_state = State.IDLE
		_active_player = null
		_active_config = {}
		if _progress_bar != null:
			_progress_bar.visible = false
		_play_anim(str(cfg.get("idle_anim", "idle")))
		_show_feedback("背包已满，已退还材料")
		process_failed.emit(process_id, "inventory_full")
		return false

	current_state = State.IDLE
	_active_player = null
	_active_config = {}
	if _progress_bar != null:
		_progress_bar.visible = false
	_play_anim(str(cfg.get("idle_anim", "idle")))
	_show_feedback("+%s x%d" % [_get_material_name(output_id), output_count])
	process_completed.emit(process_id, output_id, output_count)

	if bool(cfg.get("consume_station", false)):
		queue_free()
	return true


func _on_body_entered(body: Node) -> void:
	if _is_player_body(body):
		player_in_range = true


func _on_body_exited(body: Node) -> void:
	if _is_player_body(body):
		player_in_range = false


func _on_interact_area_body_entered(body: Node) -> void:
	_on_body_entered(body)


func _on_interact_area_body_exited(body: Node) -> void:
	_on_body_exited(body)


func _is_player_body(body: Node) -> bool:
	return body != null and (body.is_in_group("player") or body.has_method("player"))


func _find_interact_area() -> Area2D:
	for candidate in ["InteractArea", "Area2D", "pickable_area"]:
		var node := get_node_or_null(candidate)
		if node is Area2D:
			return node as Area2D
	return null


func _build_overhead_ui() -> void:
	_progress_bar = ProgressBar.new()
	_progress_bar.show_percentage = false
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 100.0
	_progress_bar.position = Vector2(-20, -28)
	_progress_bar.size = Vector2(40, 6)
	_progress_bar.visible = false
	add_child(_progress_bar)

	_feedback_label = Label.new()
	_feedback_label.position = Vector2(-60, -46)
	_feedback_label.size = Vector2(120, 18)
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_font_size_override("font_size", 10)
	_feedback_label.add_theme_constant_override("outline_size", 2)
	_feedback_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_feedback_label.visible = false
	add_child(_feedback_label)


func _show_feedback(msg: String, duration: float = 1.6) -> void:
	if _feedback_label == null:
		return
	_feedback_label.text = msg
	_feedback_label.visible = true
	if _feedback_timer != null:
		_feedback_timer.start(duration)


func _on_feedback_timer_timeout() -> void:
	if _feedback_label != null:
		_feedback_label.visible = false


func _play_anim(anim_name: String) -> void:
	if _anim_sprite == null or _anim_sprite.sprite_frames == null:
		return
	if _anim_sprite.sprite_frames.has_animation(anim_name):
		_anim_sprite.play(anim_name)


func _get_data_loader() -> Node:
	return get_node_or_null("/root/DataLoader")


func _get_process_config() -> Dictionary:
	var loader := _get_data_loader()
	if loader == null or process_id == "":
		return {}
	return loader.get_process(process_id)


func _get_material_name(mat_id: String) -> String:
	var loader := _get_data_loader()
	if loader == null:
		return mat_id
	return loader.get_material_display_name(mat_id)
