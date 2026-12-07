extends CharacterBody2D

signal item_collected(item_id: String, amount: int)
signal stick_collected

const ATTACK_ORIGIN := Vector2(-4.0, -2.0)
const ATTACK_REACH := 9.0

var speed = 100
var player_state
var is_attacking = false
var last_direction = Vector2.ZERO
var can_attack = true

@export var inv: Inv
@onready var camera = $Camera2D
@onready var attack:AudioStreamPlayer = $attack
func _ready():
	add_to_group("player")
	if not $AnimatedSprite2D.animation_finished.is_connected(_on_animated_sprite_2d_animation_finished):
		$AnimatedSprite2D.connect("animation_finished", _on_animated_sprite_2d_animation_finished)
	var parent := get_parent()
	if parent != null and (parent.name == "World" or parent.scene_file_path == "res://scence/world.tscn"):
		var global_node := get_node_or_null("/root/Global")
		if global_node != null and global_node.use_return_position:
			global_position = global_node.return_world_position
			global_node.use_return_position = false
	update_damage_box_direction(last_direction)

func _physics_process(delta: float) -> void:
	var direction = Input.get_vector("left","right","up","down")
	
	# 更新最后方向（仅在非攻击状态时）
	if not is_attacking and direction != Vector2.ZERO:
		last_direction = direction
		update_damage_box_direction(last_direction)
	
	if is_attacking:
		velocity = Vector2.ZERO
	else:
		# 更新玩家状态
		if direction.x == 0 and direction.y == 0 :
			player_state = "idle"
		else:
			player_state = "walking"
		velocity = direction * speed
	
	move_and_slide()
	play_anim(direction)

func play_anim(dir):
	if is_attacking:
		# 根据最后方向播放攻击动画
		if last_direction.y < -0.5 and last_direction.x == 0:
			$AnimatedSprite2D.play("a_n-attack")
		elif last_direction.x > 0.5 and last_direction.y == 0:
			$AnimatedSprite2D.play("a_e-attack")
		elif last_direction.y > 0.5 and last_direction.x == 0:
			$AnimatedSprite2D.play("a_s-attack")
		elif last_direction.x < -0.5 and last_direction.y == 0:
			$AnimatedSprite2D.play("a_w-attack")
		elif last_direction.x > 0.5 and last_direction.y < -0.5:
			$AnimatedSprite2D.play("a_ne-attack")
		elif last_direction.x > 0.5 and last_direction.y > 0.5:
			$AnimatedSprite2D.play("a_se-attack")
		elif last_direction.x < -0.5 and last_direction.y > 0.5:
			$AnimatedSprite2D.play("a_sw-attack")
		elif last_direction.x < -0.5 and last_direction.y < -0.5:
			$AnimatedSprite2D.play("a_nw-attack")
		else:
			# 默认使用最后方向（应对特殊情况）
			$AnimatedSprite2D.play("a_s-attack")
		return
	
	# 正常状态动画
	if player_state == "idle":
		$AnimatedSprite2D.play("idle")
	elif player_state == "walking":
		# 优先判断斜方向
		if dir.x > 0.5 and dir.y < -0.5:    # 右上（NE）
			$AnimatedSprite2D.play("w_ne-walk")
		elif dir.x > 0.5 and dir.y > 0.5:   # 右下（SE）
			$AnimatedSprite2D.play("w_se-walk")
		elif dir.x < -0.5 and dir.y > 0.5:  # 左下（SW）
			$AnimatedSprite2D.play("w_sw-walk")
		elif dir.x < -0.5 and dir.y < -0.5: # 左上（NW）
			$AnimatedSprite2D.play("w_nw-walk")
		# 再判断正方向
		elif dir.y < -0.5:                  # 上（N）
			$AnimatedSprite2D.play("w_n-walk")
		elif dir.x > 0.5:                   # 右（E）
			$AnimatedSprite2D.play("w_e-walk")
		elif dir.y > 0.5:                   # 下（S）
			$AnimatedSprite2D.play("w_s-walk")
		elif dir.x < -0.5:                  # 左（W）
			$AnimatedSprite2D.play("w_w-walk")

func update_damage_box_direction(dir: Vector2) -> void:
	if not has_node("damageBox/CollisionShape2D"):
		return
	var facing: Vector2 = dir.normalized() if dir != Vector2.ZERO else Vector2.DOWN
	$damageBox/CollisionShape2D.position = ATTACK_ORIGIN + facing * ATTACK_REACH
	$damageBox/CollisionShape2D.rotation = facing.angle()

func _input(event):
	if event.is_action_pressed("attack") and can_attack and not is_attacking:
		is_attacking = true
		can_attack = false
		update_damage_box_direction(last_direction)
		$damageBox/CollisionShape2D.disabled = false
		await get_tree().create_timer(0.2).timeout  # 根据攻击动画时长调整
		$damageBox/CollisionShape2D.disabled = true
		can_attack = true
		attack.play()

func _on_animated_sprite_2d_animation_finished():
	if is_attacking:
		is_attacking = false
		$damageBox/CollisionShape2D.disabled = true

func player():
	pass
	
func collect(item: InvItem, amount: int = 1) -> bool:
	if not is_instance_valid(item) or amount <= 0:
		push_error("收集到无效物品或非法数量")
		return false
	if inv == null:
		push_error("玩家背包未绑定")
		return false
	if not inv.insert(item, amount):
		return false

	var canonical_id := item.item_name
	var loader := get_node_or_null("/root/DataLoader")
	if loader != null and loader.has_method("resolve_material_id"):
		canonical_id = loader.resolve_material_id(item.item_name)

	item_collected.emit(canonical_id, amount)
	var game_sys := get_node_or_null("/root/GameSystem")
	if game_sys != null and game_sys.has_method("notify_item_collected"):
		game_sys.notify_item_collected(canonical_id, amount)
	if canonical_id == "mat_stick" or item.item_name == "stick":
		stick_collected.emit()
	return true
