extends Node
class_name StickSpawner

const STICK_SCENE_PATH := "res://scence/stick_collectable.tscn"
const HOUSE_EXCLUSION_RECT := Rect2(Vector2(-220.0, -142.0), Vector2(110.0, 98.0))

@export var spawn_interval_sec: float = 10.0
@export var max_active_sticks: int = 15
@export var spawn_min: Vector2 = Vector2(-235.0, -155.0)
@export var spawn_max: Vector2 = Vector2(180.0, 220.0)
@export var min_distance_from_player: float = 36.0

var _stick_scene: PackedScene = null
var _spawn_timer: Timer = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if ResourceLoader.exists(STICK_SCENE_PATH):
		_stick_scene = load(STICK_SCENE_PATH) as PackedScene

	_spawn_timer = Timer.new()
	_spawn_timer.wait_time = maxf(0.5, spawn_interval_sec)
	_spawn_timer.one_shot = false
	_spawn_timer.autostart = true
	_spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	add_child(_spawn_timer)


func _on_spawn_timer_timeout() -> void:
	spawn_one_stick()


func count_active_sticks() -> int:
	var parent := get_parent()
	if parent == null:
		return 0
	var count := 0
	for child in parent.get_children():
		if child == null or child.is_queued_for_deletion():
			continue
		if child.is_in_group("stick_collectables") or str(child.name).begins_with("stick_collectable"):
			count += 1
	return count


func spawn_one_stick() -> Node2D:
	var parent := get_parent()
	if parent == null:
		return null
	if _stick_scene == null and ResourceLoader.exists(STICK_SCENE_PATH):
		_stick_scene = load(STICK_SCENE_PATH) as PackedScene
	if _stick_scene == null:
		return null
	if count_active_sticks() >= max_active_sticks:
		return null

	var stick := _stick_scene.instantiate() as Node2D
	if stick == null:
		return null

	var pos := _pick_random_position()
	stick.add_to_group("stick_collectables")
	stick.global_position = pos
	parent.add_child(stick)

	if DisplayServer.get_name() != "headless":
		stick.scale = Vector2(0.2, 0.2)
		var tw := stick.create_tween()
		tw.tween_property(stick, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	return stick


func _pick_random_position() -> Vector2:
	var player: Node2D = null
	if get_tree() != null:
		for candidate in get_tree().get_nodes_in_group("player"):
			if candidate is Node2D and not candidate.is_queued_for_deletion():
				player = candidate as Node2D
				break

	var pos := Vector2(
		_rng.randf_range(spawn_min.x, spawn_max.x),
		_rng.randf_range(spawn_min.y, spawn_max.y)
	)
	for _attempt in 16:
		pos = Vector2(
			_rng.randf_range(spawn_min.x, spawn_max.x),
			_rng.randf_range(spawn_min.y, spawn_max.y)
		)
		if HOUSE_EXCLUSION_RECT.has_point(pos):
			continue
		if player == null or pos.distance_to(player.global_position) >= min_distance_from_player:
			break
	return pos
