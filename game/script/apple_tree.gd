extends Node2D

@export var gatherable_id: String = "gath_apple_tree"
@export var item: InvItem

var state: String = "no apples"
var player_in_area: bool = false
var apple := preload("res://scence/apple_collectable.tscn")

@onready var pick: AudioStreamPlayer = $pick
var player: Node = null


func _ready() -> void:
	var cfg := _get_gatherable_config()
	var respawn_sec := float(cfg.get("respawn_sec", 3.0))
	if respawn_sec > 0.0:
		$growth_timer.wait_time = respawn_sec
	if state == "no apples":
		$growth_timer.start()


func _process(_delta: float) -> void:
	if state == "no apples":
		$AnimatedSprite2D.play("no apples")
	elif state == "apples":
		$AnimatedSprite2D.play("apples")
		if player_in_area and Input.is_action_just_pressed("e"):
			state = "no apples"
			drop_apple()
			if pick != null:
				pick.play()


func _on_pickable_area_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") or body.has_method("player"):
		player_in_area = true
		player = body


func _on_pickable_area_body_exited(body: Node2D) -> void:
	if body.is_in_group("player") or body.has_method("player"):
		player_in_area = false


func _on_growth_timer_timeout() -> void:
	if state == "no apples":
		state = "apples"


func drop_apple() -> void:
	var cfg := _get_gatherable_config()
	var respawn_sec := float(cfg.get("respawn_sec", 3.0))
	var drop_count := int(cfg.get("drop_count", 1))
	var drop_res := _resolve_drop_item(cfg)

	var apple_instance := apple.instantiate()
	apple_instance.global_position = $Marker2D.global_position
	get_parent().add_child(apple_instance)

	if is_instance_valid(player) and drop_res != null and player.has_method("collect"):
		player.collect(drop_res, drop_count)

	if respawn_sec > 0.0:
		$growth_timer.wait_time = respawn_sec
		$growth_timer.start()


func _get_gatherable_config() -> Dictionary:
	var loader := get_node_or_null("/root/DataLoader")
	if loader != null and loader.has_method("get_gatherable"):
		return loader.get_gatherable(gatherable_id)
	return {}


func _resolve_drop_item(cfg: Dictionary) -> InvItem:
	var loader := get_node_or_null("/root/DataLoader")
	var drop_mat_id := str(cfg.get("drop_material_id", ""))
	if loader != null and drop_mat_id != "" and loader.has_method("get_material_resource"):
		var loaded: InvItem = loader.get_material_resource(drop_mat_id)
		if loaded != null:
			return loaded
	return item
