extends Area2D

@export var gatherable_id: String = "gath_bamboo"
@export var drop_item: InvItem

var hit_count: int = 0
var is_dying: bool = false


func _ready() -> void:
	if not area_entered.is_connected(_on_damage_area_entered):
		area_entered.connect(_on_damage_area_entered)


func _on_damage_area_entered(area: Area2D) -> void:
	if area.name == "damageBox" and not is_dying:
		hit_count += 1
		var cfg := _get_gatherable_config()
		var hits_required := int(cfg.get("hits_required", 3))
		if hit_count >= hits_required:
			is_dying = true
			start_dying_sequence(cfg)


func start_dying_sequence(cfg: Dictionary = {}) -> void:
	if cfg.is_empty():
		cfg = _get_gatherable_config()
	var drop_count := int(cfg.get("drop_count", 1))
	var item_res := _resolve_drop_item(cfg)

	var player := get_tree().get_first_node_in_group("player")
	if player != null and item_res != null and player.has_method("collect"):
		player.collect(item_res, drop_count)

	queue_free()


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
	return drop_item
