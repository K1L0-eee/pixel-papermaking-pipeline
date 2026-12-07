extends Node

signal achievement_unlocked(ach_id: String, title: String)

const SETTINGS_PATH := "user://settings.json"
const PIXEL_FONT_PATH := "res://src/ui/VonwaonBitmap-12px.ttf"
const ACH_SFX_PATH := "res://src/ui/achievement_unlock.wav"

const ACHIEVEMENTS: Array[Dictionary] = [
	{
		"id": "ach_talk_npc",
		"title": "初识工匠",
		"desc": "与村中的工匠完成首次对话，了解造纸流程",
		"icon_path": "res://art/character/Mage-Red.png",
		"icon_region": Rect2(0, 0, 32, 32),
		"rare": true,
	},
	{
		"id": "ach_pick_apple",
		"title": "田园小憩",
		"desc": "采摘并拾取你的第一个苹果",
		"icon_path": "res://art/environment/apple-icon.png",
		"rare": true,
	},
	{
		"id": "ach_finish_quest",
		"title": "助人为乐",
		"desc": "收集 3 根木棍，完成 NPC 的委托任务",
		"icon_path": "res://art/environment/stick-icon.png",
		"rare": true,
	},
	{
		"id": "ach_craft_paper",
		"title": "古法成纸",
		"desc": "跑通五道造纸工序，成功制成手工纸",
		"icon_path": "res://art/last/paper.png",
		"rare": true,
	},
]

var _unlocked: Dictionary = {}
var _save_enabled: bool = true
var _volume_percent: float = 100.0
var _bgm_volume_percent: float = 100.0
var _sfx_volume_percent: float = 100.0
var _ach_volume_percent: float = 50.0
var _fullscreen: bool = false

var _pixel_font: Font = null
var _ach_sfx_player: AudioStreamPlayer = null
var _pause_layer: CanvasLayer = null
var _pause_backdrop: ColorRect = null
var _main_panel: PanelContainer = null
var _achievements_panel: PanelContainer = null
var _options_panel: PanelContainer = null
var _ach_menu_btn: Button = null
var _ach_header_label: Label = null
var _ach_rows_container: VBoxContainer = null
var _volume_slider: HSlider = null
var _volume_value_label: Label = null
var _bgm_slider: HSlider = null
var _bgm_value_label: Label = null
var _sfx_slider: HSlider = null
var _sfx_value_label: Label = null
var _ach_vol_slider: HSlider = null
var _ach_vol_value_label: Label = null
var _window_mode_btn: Button = null

var _toast_layer: CanvasLayer = null
var _toast_panel: PanelContainer = null
var _toast_style: StyleBoxFlat = null
var _toast_shimmer: ColorRect = null
var _toast_icon: TextureRect = null
var _toast_title: Label = null
var _toast_desc: Label = null
var _toast_queue: Array[Dictionary] = []
var _toast_playing: bool = false
var _toast_tween: Tween = null
var _toast_shimmer_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save_enabled = DisplayServer.get_name() != "headless"
	if ResourceLoader.exists(PIXEL_FONT_PATH):
		_pixel_font = load(PIXEL_FONT_PATH) as Font

	_ensure_audio_buses()

	_ach_sfx_player = AudioStreamPlayer.new()
	_ach_sfx_player.bus = &"Achievement"
	_ach_sfx_player.volume_db = -18.0
	if ResourceLoader.exists(ACH_SFX_PATH):
		_ach_sfx_player.stream = load(ACH_SFX_PATH) as AudioStream
	add_child(_ach_sfx_player)

	_load_settings()
	_unlocked.clear()
	_build_pause_ui()
	_build_toast_ui()
	_apply_all_audio_volumes()
	_refresh_achievements_ui()
	_refresh_options_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key_event := event as InputEventKey
	if key_event.keycode != KEY_ESCAPE:
		return
	if _is_on_title_screen():
		return

	get_viewport().set_input_as_handled()
	if _pause_backdrop == null or not _pause_backdrop.visible:
		open_pause_menu()
	elif _achievements_panel.visible or _options_panel.visible:
		_show_main_panel()
	else:
		resume_game()


func _is_on_title_screen() -> bool:
	if get_tree() == null or get_tree().current_scene == null:
		return false
	return get_tree().current_scene.scene_file_path.ends_with("title_screen.tscn")


func open_pause_menu() -> void:
	if _pause_backdrop == null:
		return
	_refresh_achievements_ui()
	_refresh_options_ui()
	_pause_backdrop.visible = true
	_show_main_panel()
	if get_tree() != null:
		get_tree().paused = true


func resume_game() -> void:
	if _pause_backdrop != null:
		_pause_backdrop.visible = false
	if get_tree() != null:
		get_tree().paused = false


func show_achievements_panel() -> void:
	if _pause_backdrop == null:
		return
	_refresh_achievements_ui()
	_pause_backdrop.visible = true
	_main_panel.visible = false
	_options_panel.visible = false
	_achievements_panel.visible = true


func show_options_panel() -> void:
	if _pause_backdrop == null:
		return
	_refresh_options_ui()
	_pause_backdrop.visible = true
	_main_panel.visible = false
	_achievements_panel.visible = false
	_options_panel.visible = true


func _show_main_panel() -> void:
	_main_panel.visible = true
	_achievements_panel.visible = false
	_options_panel.visible = false


func quit_game() -> void:
	if get_tree() != null:
		get_tree().paused = false
		get_tree().quit()


func set_master_volume_percent(pct: float) -> void:
	_volume_percent = clampf(pct, 0.0, 100.0)
	_apply_all_audio_volumes()
	_refresh_options_ui()
	_save_settings()


func get_master_volume_percent() -> float:
	return _volume_percent


func set_bgm_volume_percent(pct: float) -> void:
	_bgm_volume_percent = clampf(pct, 0.0, 100.0)
	_apply_all_audio_volumes()
	_refresh_options_ui()
	_save_settings()


func get_bgm_volume_percent() -> float:
	return _bgm_volume_percent


func set_sfx_volume_percent(pct: float) -> void:
	_sfx_volume_percent = clampf(pct, 0.0, 100.0)
	_apply_all_audio_volumes()
	_refresh_options_ui()
	_save_settings()


func get_sfx_volume_percent() -> float:
	return _sfx_volume_percent


func set_achievement_volume_percent(pct: float) -> void:
	_ach_volume_percent = clampf(pct, 0.0, 100.0)
	_apply_all_audio_volumes()
	_refresh_options_ui()
	_save_settings()


func get_achievement_volume_percent() -> float:
	return _ach_volume_percent


func set_fullscreen(enabled: bool) -> void:
	_fullscreen = enabled
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED
		DisplayServer.window_set_mode(mode)
	_refresh_options_ui()
	_save_settings()


func is_fullscreen() -> bool:
	return _fullscreen


func unlock_achievement(ach_id: String) -> bool:
	var def := _find_achievement(ach_id)
	if def.is_empty():
		return false
	if is_achievement_unlocked(ach_id):
		return false

	_unlocked[ach_id] = true
	_refresh_achievements_ui()
	_enqueue_toast(def)
	achievement_unlocked.emit(ach_id, str(def["title"]))
	return true


func is_achievement_unlocked(ach_id: String) -> bool:
	return bool(_unlocked.get(ach_id, false))


func get_unlocked_count() -> int:
	var count := 0
	for def in ACHIEVEMENTS:
		if is_achievement_unlocked(str(def["id"])):
			count += 1
	return count


func get_total_achievement_count() -> int:
	return ACHIEVEMENTS.size()


func notify_item_collected(item_id: String, _amount: int = 1) -> void:
	var normalized := item_id.trim_prefix("mat_")
	if normalized == "apple":
		unlock_achievement("ach_pick_apple")
	elif normalized == "paper":
		unlock_achievement("ach_craft_paper")


func notify_npc_talked() -> void:
	unlock_achievement("ach_talk_npc")


func notify_quest_completed() -> void:
	unlock_achievement("ach_finish_quest")


func reset_for_test() -> void:
	_save_enabled = false
	_unlocked.clear()
	_toast_queue.clear()
	_toast_playing = false
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = null
	if _toast_shimmer_tween != null and _toast_shimmer_tween.is_valid():
		_toast_shimmer_tween.kill()
	_toast_shimmer_tween = null
	if _toast_panel != null:
		_toast_panel.visible = false
	if _pause_backdrop != null:
		_pause_backdrop.visible = false
	if get_tree() != null:
		get_tree().paused = false
	set_master_volume_percent(100.0)
	set_bgm_volume_percent(100.0)
	set_sfx_volume_percent(100.0)
	set_achievement_volume_percent(50.0)
	_fullscreen = false
	_refresh_achievements_ui()
	_refresh_options_ui()


func _find_achievement(ach_id: String) -> Dictionary:
	for def in ACHIEVEMENTS:
		if str(def["id"]) == ach_id:
			return def
	return {}


func _load_icon_texture(def: Dictionary) -> Texture2D:
	var path := str(def.get("icon_path", ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	var base_tex := load(path) as Texture2D
	if base_tex == null:
		return null
	if def.has("icon_region"):
		var atlas := AtlasTexture.new()
		atlas.atlas = base_tex
		atlas.region = def["icon_region"] as Rect2
		return atlas
	return base_tex


func _ensure_audio_buses() -> void:
	for bus_name in ["BGM", "SFX", "Achievement"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")


func _apply_bus_volume(bus_name: String, pct: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	if pct <= 0.0:
		AudioServer.set_bus_mute(idx, true)
		AudioServer.set_bus_volume_db(idx, -80.0)
	else:
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(pct / 100.0, 0.001, 1.0)))


func _apply_all_audio_volumes() -> void:
	_ensure_audio_buses()
	_apply_bus_volume("Master", _volume_percent)
	_apply_bus_volume("BGM", _bgm_volume_percent)
	_apply_bus_volume("SFX", _sfx_volume_percent)
	_apply_bus_volume("Achievement", _ach_volume_percent)


func _apply_font(ctrl: Control, size: int) -> void:
	ctrl.add_theme_font_size_override("font_size", size)
	if _pixel_font != null:
		ctrl.add_theme_font_override("font", _pixel_font)


func _make_panel_style(bg: Color, border: Color, radius: int = 10, pad_x: float = 22.0, pad_y: float = 18.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


func _make_menu_button(text: String, accent: bool = false) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(220, 40)
	_apply_font(btn, 16)
	var normal := _make_panel_style(
		Color(0.20, 0.28, 0.45) if accent else Color(0.14, 0.17, 0.25),
		Color(0.45, 0.65, 0.95) if accent else Color(0.32, 0.38, 0.50),
		8,
		12.0,
		6.0
	)
	var hover := _make_panel_style(
		Color(0.26, 0.37, 0.58) if accent else Color(0.20, 0.25, 0.36),
		Color(0.95, 0.82, 0.35),
		8,
		12.0,
		6.0
	)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_color_override("font_color", Color(0.97, 0.98, 1.0))
	return btn


func _build_pause_ui() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.layer = 50
	add_child(_pause_layer)

	_pause_backdrop = ColorRect.new()
	_pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop.color = Color(0.02, 0.03, 0.06, 0.62)
	_pause_backdrop.visible = false
	_pause_layer.add_child(_pause_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop.add_child(center)

	# 1. Main Pause Menu
	_main_panel = PanelContainer.new()
	_main_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.09, 0.11, 0.17, 0.96), Color(0.92, 0.78, 0.35, 0.9))
	)
	center.add_child(_main_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 12)
	_main_panel.add_child(main_vbox)

	var title := Label.new()
	title.text = "游戏暂停"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(title, 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.48))
	main_vbox.add_child(title)

	var resume_btn := _make_menu_button("继续游戏", true)
	resume_btn.pressed.connect(resume_game)
	main_vbox.add_child(resume_btn)

	_ach_menu_btn = _make_menu_button("成就 (0/4)")
	_ach_menu_btn.pressed.connect(show_achievements_panel)
	main_vbox.add_child(_ach_menu_btn)

	var opt_btn := _make_menu_button("选项")
	opt_btn.pressed.connect(show_options_panel)
	main_vbox.add_child(opt_btn)

	var quit_btn := _make_menu_button("退出游戏")
	quit_btn.pressed.connect(quit_game)
	main_vbox.add_child(quit_btn)

	# 2. Achievements Panel
	_achievements_panel = PanelContainer.new()
	_achievements_panel.visible = false
	_achievements_panel.custom_minimum_size = Vector2(440, 0)
	_achievements_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.09, 0.11, 0.17, 0.97), Color(1.0, 0.80, 0.22, 0.95))
	)
	center.add_child(_achievements_panel)

	var ach_vbox := VBoxContainer.new()
	ach_vbox.add_theme_constant_override("separation", 10)
	_achievements_panel.add_child(ach_vbox)

	_ach_header_label = Label.new()
	_ach_header_label.text = "稀有成就一览 (0/4)"
	_ach_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(_ach_header_label, 20)
	_ach_header_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
	ach_vbox.add_child(_ach_header_label)

	_ach_rows_container = VBoxContainer.new()
	_ach_rows_container.add_theme_constant_override("separation", 8)
	ach_vbox.add_child(_ach_rows_container)

	var ach_back := _make_menu_button("返回")
	ach_back.pressed.connect(_show_main_panel)
	ach_vbox.add_child(ach_back)

	# 3. Options Panel
	_options_panel = PanelContainer.new()
	_options_panel.visible = false
	_options_panel.custom_minimum_size = Vector2(420, 0)
	_options_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.09, 0.11, 0.17, 0.97), Color(0.92, 0.78, 0.35, 0.9))
	)
	center.add_child(_options_panel)

	var opt_vbox := VBoxContainer.new()
	opt_vbox.add_theme_constant_override("separation", 12)
	_options_panel.add_child(opt_vbox)

	var opt_title := Label.new()
	opt_title.text = "系统选项"
	opt_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_apply_font(opt_title, 20)
	opt_title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.48))
	opt_vbox.add_child(opt_title)

	var m_pair := _add_volume_slider_row(opt_vbox, "主音量", _volume_percent, func(v: float): set_master_volume_percent(v))
	_volume_slider = m_pair[0]
	_volume_value_label = m_pair[1]

	var b_pair := _add_volume_slider_row(opt_vbox, "背景音乐", _bgm_volume_percent, func(v: float): set_bgm_volume_percent(v))
	_bgm_slider = b_pair[0]
	_bgm_value_label = b_pair[1]

	var s_pair := _add_volume_slider_row(opt_vbox, "游戏音效", _sfx_volume_percent, func(v: float): set_sfx_volume_percent(v))
	_sfx_slider = s_pair[0]
	_sfx_value_label = s_pair[1]

	var a_pair := _add_volume_slider_row(opt_vbox, "成就音量", _ach_volume_percent, func(v: float): set_achievement_volume_percent(v))
	_ach_vol_slider = a_pair[0]
	_ach_vol_value_label = a_pair[1]

	var win_row := HBoxContainer.new()
	win_row.add_theme_constant_override("separation", 10)
	opt_vbox.add_child(win_row)

	var win_lbl := Label.new()
	win_lbl.text = "显示模式"
	win_lbl.custom_minimum_size = Vector2(82, 0)
	_apply_font(win_lbl, 15)
	win_row.add_child(win_lbl)

	_window_mode_btn = _make_menu_button("窗口模式")
	_window_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_window_mode_btn.pressed.connect(func(): set_fullscreen(not _fullscreen))
	win_row.add_child(_window_mode_btn)

	var opt_back := _make_menu_button("返回")
	opt_back.pressed.connect(_show_main_panel)
	opt_vbox.add_child(opt_back)


func _refresh_achievements_ui() -> void:
	var unlocked_cnt := get_unlocked_count()
	var total_cnt := get_total_achievement_count()
	if _ach_menu_btn != null:
		_ach_menu_btn.text = "成就 (%d/%d)" % [unlocked_cnt, total_cnt]
	if _ach_header_label != null:
		_ach_header_label.text = "稀有成就一览 (%d/%d)" % [unlocked_cnt, total_cnt]
	if _ach_rows_container == null:
		return

	for child in _ach_rows_container.get_children():
		child.queue_free()

	for def in ACHIEVEMENTS:
		var ach_id := str(def["id"])
		var unlocked := is_achievement_unlocked(ach_id)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel",
			_make_panel_style(
				Color(0.15, 0.12, 0.06) if unlocked else Color(0.11, 0.12, 0.16),
				Color(1.0, 0.80, 0.22) if unlocked else Color(0.24, 0.26, 0.32),
				8,
				12.0,
				8.0
			)
		)
		_ach_rows_container.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var icon_frame := PanelContainer.new()
		icon_frame.add_theme_stylebox_override(
			"panel",
			_make_panel_style(
				Color(0.08, 0.07, 0.04) if unlocked else Color(0.08, 0.09, 0.12),
				Color(1.0, 0.84, 0.28) if unlocked else Color(0.28, 0.30, 0.36),
				6,
				3.0,
				3.0
			)
		)
		row.add_child(icon_frame)

		var icon_rect := TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(36, 36)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture = _load_icon_texture(def)
		icon_rect.modulate = Color.WHITE if unlocked else Color(0.35, 0.35, 0.38, 0.75)
		icon_frame.add_child(icon_rect)

		var text_col := VBoxContainer.new()
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text_col)

		var t_lbl := Label.new()
		t_lbl.text = str(def["title"])
		_apply_font(t_lbl, 15)
		t_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.50) if unlocked else Color(0.65, 0.68, 0.75))
		text_col.add_child(t_lbl)

		var d_lbl := Label.new()
		d_lbl.text = str(def["desc"])
		_apply_font(d_lbl, 12)
		d_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78) if unlocked else Color(0.50, 0.54, 0.62))
		text_col.add_child(d_lbl)

		var status_lbl := Label.new()
		status_lbl.text = "★ 已解锁" if unlocked else "未解锁"
		status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_apply_font(status_lbl, 13)
		status_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28) if unlocked else Color(0.50, 0.54, 0.62))
		row.add_child(status_lbl)


func _add_volume_slider_row(parent: VBoxContainer, label_text: String, initial_pct: float, on_changed: Callable) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(82, 0)
	_apply_font(lbl, 15)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value = initial_pct
	slider.value_changed.connect(on_changed)
	row.add_child(slider)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(52, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_apply_font(val_lbl, 15)
	row.add_child(val_lbl)

	return [slider, val_lbl]


func _sync_slider_pair(slider: HSlider, lbl: Label, pct: float) -> void:
	if slider != null and not is_equal_approx(slider.value, pct):
		slider.set_value_no_signal(pct)
	if lbl != null:
		lbl.text = "%d%%" % int(round(pct))


func _refresh_options_ui() -> void:
	_sync_slider_pair(_volume_slider, _volume_value_label, _volume_percent)
	_sync_slider_pair(_bgm_slider, _bgm_value_label, _bgm_volume_percent)
	_sync_slider_pair(_sfx_slider, _sfx_value_label, _sfx_volume_percent)
	_sync_slider_pair(_ach_vol_slider, _ach_vol_value_label, _ach_volume_percent)
	if _window_mode_btn != null:
		_window_mode_btn.text = "全屏模式（点击切换）" if _fullscreen else "窗口模式（点击切换）"


func _build_toast_ui() -> void:
	_toast_layer = CanvasLayer.new()
	_toast_layer.layer = 60
	add_child(_toast_layer)

	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_layer.add_child(root_ctrl)

	_toast_panel = PanelContainer.new()
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.clip_contents = true
	_toast_panel.anchor_left = 1.0
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_right = 1.0
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -364.0
	_toast_panel.offset_top = -102.0
	_toast_panel.offset_right = -16.0
	_toast_panel.offset_bottom = -16.0
	_toast_panel.visible = false
	_toast_style = _make_panel_style(Color(0.11, 0.09, 0.05, 0.96), Color(1.0, 0.80, 0.22, 1.0), 8, 14.0, 10.0)
	_toast_panel.add_theme_stylebox_override("panel", _toast_style)
	root_ctrl.add_child(_toast_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	_toast_panel.add_child(hbox)

	var icon_box := PanelContainer.new()
	icon_box.add_theme_stylebox_override(
		"panel",
		_make_panel_style(Color(0.06, 0.05, 0.03), Color(1.0, 0.84, 0.28), 6, 4.0, 4.0)
	)
	hbox.add_child(icon_box)

	_toast_icon = TextureRect.new()
	_toast_icon.custom_minimum_size = Vector2(42, 42)
	_toast_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_toast_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_box.add_child(_toast_icon)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	hbox.add_child(col)

	var badge := Label.new()
	badge.text = "★ 稀有成就已解锁"
	_apply_font(badge, 12)
	badge.add_theme_color_override("font_color", Color(1.0, 0.86, 0.28))
	col.add_child(badge)

	_toast_title = Label.new()
	_apply_font(_toast_title, 16)
	_toast_title.add_theme_color_override("font_color", Color(1.0, 0.96, 0.72))
	col.add_child(_toast_title)

	_toast_desc = Label.new()
	_apply_font(_toast_desc, 12)
	_toast_desc.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	col.add_child(_toast_desc)

	_toast_shimmer = ColorRect.new()
	_toast_shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_shimmer.color = Color(1.0, 0.93, 0.55, 0.0)
	_toast_panel.add_child(_toast_shimmer)


func _enqueue_toast(def: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_toast_queue.append(def)
	if not _toast_playing:
		_play_next_toast()


func _play_next_toast() -> void:
	if _toast_queue.is_empty() or _toast_panel == null:
		_toast_playing = false
		return

	_toast_playing = true
	var def: Dictionary = _toast_queue.pop_front()
	_toast_icon.texture = _load_icon_texture(def)
	_toast_title.text = str(def.get("title", ""))
	_toast_desc.text = str(def.get("desc", ""))
	_toast_panel.modulate.a = 0.0
	_toast_panel.visible = true

	if _ach_sfx_player != null and _ach_sfx_player.stream != null and DisplayServer.get_name() != "headless":
		_ach_sfx_player.play()

	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.22)
	_toast_tween.tween_interval(3.0)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(_on_toast_finished)

	if _toast_shimmer_tween != null and _toast_shimmer_tween.is_valid():
		_toast_shimmer_tween.kill()
	if _toast_style != null and _toast_shimmer != null:
		_toast_shimmer.color.a = 0.0
		_toast_style.border_color = Color(1.0, 0.78, 0.18, 1.0)
		_toast_shimmer_tween = create_tween()
		_toast_shimmer_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_toast_shimmer_tween.set_loops(5)
		_toast_shimmer_tween.tween_property(_toast_style, "border_color", Color(1.0, 0.98, 0.78, 1.0), 0.30)
		_toast_shimmer_tween.parallel().tween_property(_toast_shimmer, "color:a", 0.20, 0.30)
		_toast_shimmer_tween.tween_property(_toast_style, "border_color", Color(0.95, 0.72, 0.14, 1.0), 0.30)
		_toast_shimmer_tween.parallel().tween_property(_toast_shimmer, "color:a", 0.0, 0.30)


func _on_toast_finished() -> void:
	if _toast_shimmer_tween != null and _toast_shimmer_tween.is_valid():
		_toast_shimmer_tween.kill()
	_toast_shimmer_tween = null
	if _toast_shimmer != null:
		_toast_shimmer.color.a = 0.0
	if _toast_panel != null:
		_toast_panel.visible = false
	_toast_playing = false
	_play_next_toast()


func _load_settings() -> void:
	if not _save_enabled or not FileAccess.file_exists(SETTINGS_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		var d := parsed as Dictionary
		_volume_percent = clampf(float(d.get("volume_percent", 100.0)), 0.0, 100.0)
		_bgm_volume_percent = clampf(float(d.get("bgm_volume_percent", 100.0)), 0.0, 100.0)
		_sfx_volume_percent = clampf(float(d.get("sfx_volume_percent", 100.0)), 0.0, 100.0)
		_ach_volume_percent = clampf(float(d.get("ach_volume_percent", 50.0)), 0.0, 100.0)
		_fullscreen = bool(d.get("fullscreen", false))
		if _fullscreen and DisplayServer.get_name() != "headless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _save_settings() -> void:
	if not _save_enabled:
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(
			JSON.stringify(
				{
					"volume_percent": _volume_percent,
					"bgm_volume_percent": _bgm_volume_percent,
					"sfx_volume_percent": _sfx_volume_percent,
					"ach_volume_percent": _ach_volume_percent,
					"fullscreen": _fullscreen,
				}
			)
		)
