extends Node2D

const INTERIOR_TEXTURE_PATH := "res://art/environment/house_interior.png"
const PLAYER_SCENE_PATH := "res://scence/player.tscn"
const WORLD_SCENE_PATH := "res://scence/world.tscn"
const BGM_PATH := "res://src/ui/复古循环-像素记忆_爱给网_aigei_com.MP3"
const FONT_PATH := "res://src/ui/VonwaonBitmap-12px.ttf"
const PLAYER_SPAWN_POS := Vector2(0.0, 42.0)

var _exit_cooldown: float = 0.55
var _is_transitioning: bool = false
var _exit_area: Area2D = null
var _player: Node2D = null


func _ready() -> void:
	y_sort_enabled = true
	_build_backdrop()
	_build_room_sprite()
	_build_walls_and_furniture()
	_build_exit_portal()
	_spawn_player()
	_build_hud_banner()
	_setup_bgm()
	_play_fade_in()


func _process(delta: float) -> void:
	if _exit_cooldown > 0.0:
		_exit_cooldown = maxf(0.0, _exit_cooldown - delta)


func _build_backdrop() -> void:
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.z_index = -10
	bg.color = Color(0.06, 0.05, 0.08, 1.0)
	bg.position = Vector2(-640.0, -480.0)
	bg.size = Vector2(1280.0, 960.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)


func _build_room_sprite() -> void:
	var room := Sprite2D.new()
	room.name = "RoomSprite"
	room.z_index = -2
	room.centered = true
	room.position = Vector2.ZERO
	if ResourceLoader.exists(INTERIOR_TEXTURE_PATH):
		var tex: Texture2D = load(INTERIOR_TEXTURE_PATH) as Texture2D
		if tex != null:
			room.texture = tex
	add_child(room)


func _add_wall_rect(body: StaticBody2D, rect_size: Vector2, offset: Vector2) -> void:
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect_size
	col.shape = shape
	col.position = offset
	body.add_child(col)


func _build_walls_and_furniture() -> void:
	var walls := StaticBody2D.new()
	walls.name = "RoomWalls"
	walls.collision_layer = 1
	walls.collision_mask = 0

	# 四周墙体边界（对应 224x160 房间贴图，中心为 (0,0)）
	_add_wall_rect(walls, Vector2(224.0, 34.0), Vector2(0.0, -63.0))   # 北墙（含后墙饰面）
	_add_wall_rect(walls, Vector2(18.0, 160.0), Vector2(-105.0, 0.0))  # 西墙
	_add_wall_rect(walls, Vector2(18.0, 160.0), Vector2(105.0, 0.0))   # 东墙
	_add_wall_rect(walls, Vector2(94.0, 18.0), Vector2(-65.0, 71.0))   # 南墙左侧
	_add_wall_rect(walls, Vector2(94.0, 18.0), Vector2(65.0, 71.0))    # 南墙右侧
	_add_wall_rect(walls, Vector2(44.0, 10.0), Vector2(0.0, 84.0))     # 门口底沿防掉出

	# 家具碰撞体（与室内绘制的床、书架、造纸书桌、茶几匹配）
	_add_wall_rect(walls, Vector2(40.0, 26.0), Vector2(-69.0, -28.0))  # 左上木床
	_add_wall_rect(walls, Vector2(40.0, 22.0), Vector2(69.0, -32.0))   # 右上书架
	_add_wall_rect(walls, Vector2(46.0, 26.0), Vector2(-63.0, 21.0))   # 左中造纸工作桌
	_add_wall_rect(walls, Vector2(22.0, 34.0), Vector2(78.0, 25.0))    # 右中茶几花瓶

	add_child(walls)


func _build_exit_portal() -> void:
	_exit_area = Area2D.new()
	_exit_area.name = "ExitArea"
	_exit_area.collision_layer = 0
	_exit_area.collision_mask = 2
	_exit_area.monitoring = true
	_exit_area.monitorable = false

	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(30.0, 14.0)
	col.shape = shape
	col.position = Vector2(0.0, 68.0)
	_exit_area.add_child(col)
	_exit_area.body_entered.connect(_on_exit_area_body_entered)
	add_child(_exit_area)

	var hint := Label.new()
	hint.name = "ExitHint"
	hint.text = "↓ 出门"
	hint.position = Vector2(-24.0, 50.0)
	hint.size = Vector2(48.0, 14.0)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 8)
	hint.add_theme_constant_override("outline_size", 2)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68, 0.95))
	if ResourceLoader.exists(FONT_PATH):
		var font_res: Font = load(FONT_PATH) as Font
		if font_res != null:
			hint.add_theme_font_override("font", font_res)
	add_child(hint)


func _spawn_player() -> void:
	if not ResourceLoader.exists(PLAYER_SCENE_PATH):
		return
	var player_scene: PackedScene = load(PLAYER_SCENE_PATH) as PackedScene
	if player_scene == null:
		return
	_player = player_scene.instantiate() as Node2D
	if _player == null:
		return
	_player.name = "player"
	_player.position = PLAYER_SPAWN_POS
	add_child(_player)

	var cam := _player.get_node_or_null("Camera2D") as Camera2D
	if cam != null:
		cam.zoom = Vector2(3.0, 3.0)
		cam.limit_left = -220
		cam.limit_right = 220
		cam.limit_top = -150
		cam.limit_bottom = 150


func _build_hud_banner() -> void:
	var hud := CanvasLayer.new()
	hud.name = "InteriorHud"
	hud.layer = 10
	add_child(hud)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	center.offset_top = 10.0
	center.offset_bottom = 52.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(center)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.14, 0.80)
	style.border_color = Color(0.95, 0.82, 0.35, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var lbl := Label.new()
	lbl.text = "造纸工坊小屋 · 走到下方门口即可回到室外（[I] 背包 · [ESC] 菜单）"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", Color(0.98, 0.98, 1.0))
	if ResourceLoader.exists(FONT_PATH):
		var font_res: Font = load(FONT_PATH) as Font
		if font_res != null:
			lbl.add_theme_font_override("font", font_res)
	panel.add_child(lbl)


func _setup_bgm() -> void:
	if not ResourceLoader.exists(BGM_PATH):
		return
	var stream: AudioStream = load(BGM_PATH) as AudioStream
	if stream == null:
		return
	if "loop" in stream:
		stream.loop = true
	var bgm := AudioStreamPlayer.new()
	bgm.name = "InteriorBGM"
	bgm.stream = stream
	bgm.volume_db = -7.0
	bgm.bus = &"BGM"
	bgm.autoplay = DisplayServer.get_name() != "headless"
	add_child(bgm)


func _play_fade_in() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 90
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.color = Color(0.0, 0.0, 0.0, 1.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(rect)
	add_child(fade_layer)

	var tw := create_tween()
	tw.tween_property(rect, "color:a", 0.0, 0.22)
	tw.tween_callback(func():
		if is_instance_valid(fade_layer):
			fade_layer.queue_free()
	)


func _on_exit_area_body_entered(body: Node2D) -> void:
	if _is_transitioning or _exit_cooldown > 0.0:
		return
	if body == null or body.is_queued_for_deletion():
		return
	if not (body.is_in_group("player") or body.has_method("player")):
		return
	exit_house(true)


func exit_house(perform_scene_change: bool = true) -> bool:
	if _is_transitioning and perform_scene_change:
		return false
	_is_transitioning = true

	if not perform_scene_change:
		_is_transitioning = false
		return true

	var tree := get_tree()
	if tree == null:
		return false

	if DisplayServer.get_name() == "headless":
		tree.call_deferred("change_scene_to_file", WORLD_SCENE_PATH)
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
			tree.call_deferred("change_scene_to_file", WORLD_SCENE_PATH)
	)
	return true
