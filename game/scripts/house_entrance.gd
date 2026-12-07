extends Node2D

const EXTERIOR_TEXTURE_PATH := "res://art/environment/house_exterior.png"
const INTERIOR_SCENE_PATH := "res://scence/house_interior.tscn"
const FONT_PATH := "res://src/ui/VonwaonBitmap-12px.ttf"
const HOUSE_WORLD_POS := Vector2(-165.0, -56.0)
const RETURN_OFFSET := Vector2(0.0, 26.0)

var _entry_cooldown: float = 0.55
var _is_transitioning: bool = false
var _door_area: Area2D = null
var _door_hint: Label = null


func _ready() -> void:
	_build_house_visuals()
	_build_wall_collisions()
	_build_door_trigger()
	_build_door_hint()


func _process(delta: float) -> void:
	if _entry_cooldown > 0.0:
		_entry_cooldown = maxf(0.0, _entry_cooldown - delta)


func _build_house_visuals() -> void:
	var sprite := Sprite2D.new()
	sprite.name = "HouseSprite"
	sprite.centered = true
	sprite.position = Vector2(0.0, -34.0)
	if ResourceLoader.exists(EXTERIOR_TEXTURE_PATH):
		var tex: Texture2D = load(EXTERIOR_TEXTURE_PATH) as Texture2D
		if tex != null:
			sprite.texture = tex
	add_child(sprite)


func _add_wall_rect(wall_body: StaticBody2D, rect_size: Vector2, offset: Vector2) -> void:
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect_size
	col.shape = shape
	col.position = offset
	wall_body.add_child(col)


func _build_wall_collisions() -> void:
	var wall_body := StaticBody2D.new()
	wall_body.name = "WallBody"
	wall_body.collision_layer = 1
	wall_body.collision_mask = 0
	# 上半部分房屋主体（含屋顶与后墙）
	_add_wall_rect(wall_body, Vector2(88.0, 36.0), Vector2(0.0, -24.0))
	# 前门左侧墙体与右侧墙体，中间留出 24px 可步入门口
	_add_wall_rect(wall_body, Vector2(32.0, 16.0), Vector2(-28.0, 2.0))
	_add_wall_rect(wall_body, Vector2(32.0, 16.0), Vector2(28.0, 2.0))
	add_child(wall_body)


func _build_door_trigger() -> void:
	_door_area = Area2D.new()
	_door_area.name = "DoorArea"
	_door_area.collision_layer = 0
	_door_area.collision_mask = 2
	_door_area.monitoring = true
	_door_area.monitorable = false

	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(22.0, 14.0)
	col.shape = shape
	col.position = Vector2(0.0, 4.0)
	_door_area.add_child(col)
	_door_area.body_entered.connect(_on_door_area_body_entered)
	add_child(_door_area)


func _build_door_hint() -> void:
	_door_hint = Label.new()
	_door_hint.name = "DoorHint"
	_door_hint.text = "造纸小屋（走进门进入）"
	_door_hint.position = Vector2(-48.0, -82.0)
	_door_hint.size = Vector2(96.0, 16.0)
	_door_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_door_hint.add_theme_font_size_override("font_size", 8)
	_door_hint.add_theme_constant_override("outline_size", 2)
	_door_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_door_hint.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72, 0.95))
	if ResourceLoader.exists(FONT_PATH):
		var font_res: Font = load(FONT_PATH) as Font
		if font_res != null:
			_door_hint.add_theme_font_override("font", font_res)
	add_child(_door_hint)


func _on_door_area_body_entered(body: Node2D) -> void:
	if _is_transitioning or _entry_cooldown > 0.0:
		return
	if body == null or body.is_queued_for_deletion():
		return
	if not (body.is_in_group("player") or body.has_method("player")):
		return
	enter_house(body, true)


func enter_house(_player_node: Node2D = null, perform_scene_change: bool = true) -> bool:
	if _is_transitioning and perform_scene_change:
		return false
	_is_transitioning = true

	var global_node := get_node_or_null("/root/Global")
	if global_node != null and global_node.has_method("set_return_world_position"):
		global_node.set_return_world_position(global_position + RETURN_OFFSET)

	if not perform_scene_change:
		_is_transitioning = false
		return true

	var tree := get_tree()
	if tree == null:
		return false

	if DisplayServer.get_name() == "headless":
		tree.call_deferred("change_scene_to_file", INTERIOR_SCENE_PATH)
		return true

	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 90
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.color = Color(0.0, 0.0, 0.0, 0.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(rect)
	add_child(fade_layer)

	var tw := create_tween()
	tw.tween_property(rect, "color:a", 1.0, 0.18)
	tw.tween_callback(func():
		if is_instance_valid(tree):
			tree.call_deferred("change_scene_to_file", INTERIOR_SCENE_PATH)
	)
	return true
