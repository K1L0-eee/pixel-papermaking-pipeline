extends CharacterBody2D

signal stick_collected
signal apple_collected
signal bamboo_collected
signal fiber_collected
signal paste_collected
signal white_collected
signal stirable_collected
signal paper_collected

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
	$AnimatedSprite2D.connect("animation_finished", _on_animated_sprite_2d_animation_finished)

func _physics_process(delta: float) -> void:
	var direction = Input.get_vector("left","right","up","down")
	
	# 更新最后方向（仅在非攻击状态时）
	if not is_attacking and direction != Vector2.ZERO:
		last_direction = direction
	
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

func _input(event):
	if event.is_action_pressed("attack") and can_attack and not is_attacking:
		is_attacking = true
		can_attack = false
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
	
# 在现有代码基础上增加：
func collect(item: InvItem):
	if not is_instance_valid(item):  # 新增空值校验
		push_error("收集到无效物品")
		return
	
	print("收集物品类型:", item.item_name)
	inv.insert(item)
	
	match item.item_name:
		"stick":
			print("拾取木棍")
			emit_signal("stick_collected")
		"apple":
			print("拾取苹果")
			emit_signal("apple_collected")
		"bamboo":
			print("拾取竹子")
			emit_signal("bamboo_collected")
		"fiber":  # 新增fiber处理
			print("获得纤维")
			emit_signal("fiber_collected")
		"paste":
			print("获得糊状物")
			emit_signal("paste_collected")
		"white":
			print("获得白色物质")
			emit_signal("white_collected")
		"stirable":
			print("获得混合物")
			emit_signal("stirable_collected")
		"paper":
			print("获得纸张！")
			emit_signal("paper_collected")
		_:
			push_error("未知物品类型: %s" % item.item_name)
