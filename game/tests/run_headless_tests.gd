extends SceneTree

var _phase: int = 0
var _passed: int = 0
var _failed: int = 0


func _assert_true(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("  [FAIL] " + msg)
		return false
	return true


func _assert_eq(actual: Variant, expected: Variant, msg: String) -> bool:
	if actual != expected:
		printerr("  [FAIL] %s (actual=%s, expected=%s)" % [msg, str(actual), str(expected)])
		return false
	return true


func _new_empty_inv(slot_count: int = 12) -> Inv:
	var inv := Inv.new()
	var slots: Array[InvSlot] = []
	for _i in slot_count:
		slots.append(InvSlot.new())
	inv.slots = slots
	return inv


func _run_case(name: String, callable_fn: Callable) -> void:
	var ok: bool = bool(callable_fn.call())
	if ok:
		_passed += 1
		print("[PASS] " + name)
	else:
		_failed += 1
		printerr("[FAIL] " + name)


func _process(_delta: float) -> bool:
	if _phase == 0:
		_phase = 1
		print("=== Godot Headless Regression Suite ===")
		_run_case("test_dataloader_configs_and_types", _test_dataloader_configs_and_types)
		_run_case("test_inventory_transactional_remove_defect1", _test_inventory_transactional_remove_defect1)
		_run_case("test_inventory_stackable_and_full_protection_defect2", _test_inventory_stackable_and_full_protection_defect2)
		_run_case("test_inv_ui_slot_hides_count_at_one_defect4", _test_inv_ui_slot_hides_count_at_one_defect4)
		_run_case("test_quest_completion_handles_overshoot_defect5", _test_quest_completion_handles_overshoot_defect5)
		_run_case("test_full_papermaking_chain_and_signals", _test_full_papermaking_chain_and_signals)
		_run_case("test_workstation_inventory_full_refunds_input", _test_workstation_inventory_full_refunds_input)
		_run_case("test_dialogue_follows_active_speaker", _test_dialogue_follows_active_speaker)
		_run_case("test_player_attack_hitbox_follows_direction", _test_player_attack_hitbox_follows_direction)
		_run_case("test_pause_menu_settings_and_achievements", _test_pause_menu_settings_and_achievements)
		_run_case("test_intro_narration_z_accelerate", _test_intro_narration_z_accelerate)
		_run_case("test_random_stick_spawner", _test_random_stick_spawner)
		_run_case("test_house_door_and_interior_scene", _test_house_door_and_interior_scene)

		print("=== Godot Headless Summary: %d passed, %d failed ===" % [_passed, _failed])
		return false
	if _phase == 1:
		_phase = 2
		quit(0 if _failed == 0 else 1)
		return true
	return false


func _test_dataloader_configs_and_types() -> bool:
	var loader := root.get_node_or_null("DataLoader")
	if not _assert_true(loader != null and loader.is_loaded(), "DataLoader loaded"):
		return false
	if not _assert_eq(loader.get_all_material_ids().size(), 8, "8 materials"):
		return false
	if not _assert_eq(loader.get_all_process_ids().size(), 5, "5 processes"):
		return false
	if not _assert_eq(loader.get_all_gatherable_ids().size(), 2, "2 gatherables"):
		return false

	var mat: Dictionary = loader.get_material("bamboo")
	if not _assert_eq(typeof(mat.get("max_stack")), TYPE_INT, "max_stack cast to int"):
		return false
	if not _assert_eq(typeof(mat.get("initial_count")), TYPE_INT, "initial_count cast to int"):
		return false

	var proc: Dictionary = loader.get_process("proc_extract_fiber")
	if not _assert_eq(typeof(proc.get("input_count")), TYPE_INT, "input_count cast to int"):
		return false
	if not _assert_eq(typeof(proc.get("duration_sec")), TYPE_FLOAT, "duration_sec cast to float"):
		return false

	var gath: Dictionary = loader.get_gatherable("gath_bamboo")
	if not _assert_eq(typeof(gath.get("hits_required")), TYPE_INT, "hits_required cast to int"):
		return false

	for mid in loader.get_all_material_ids():
		var res: InvItem = loader.get_material_resource(mid)
		if not _assert_true(res != null, "valid InvItem for %s" % mid):
			return false
	return true


func _test_inventory_transactional_remove_defect1() -> bool:
	var loader := root.get_node_or_null("DataLoader")
	var bamboo_res: InvItem = loader.get_material_resource("mat_bamboo")
	var inv := _new_empty_inv(4)

	if not _assert_true(inv.insert(bamboo_res, 2), "insert 2 bamboo"):
		return false
	if not _assert_eq(inv.remove_item("mat_bamboo", 5), false, "remove 5 from 2 must fail"):
		return false
	if not _assert_eq(inv.get_item_count("mat_bamboo"), 2, "failed remove must preserve all 2 bamboo"):
		return false
	if not _assert_eq(inv.remove_item("bamboo", 2), true, "remove exact 2 bamboo via legacy key"):
		return false
	if not _assert_eq(inv.get_item_count("mat_bamboo"), 0, "count now 0"):
		return false
	return true


func _test_inventory_stackable_and_full_protection_defect2() -> bool:
	var unique_item := InvItem.new()
	unique_item.name = "UniqueTool"
	unique_item.item_name = "unique_tool"
	unique_item.stackable = false
	unique_item.max_stack = 1

	var inv := _new_empty_inv(2)
	if not _assert_true(inv.insert(unique_item, 1), "slot 0 takes 1 non-stackable"):
		return false
	if not _assert_true(inv.insert(unique_item, 1), "slot 1 takes 1 non-stackable"):
		return false
	if not _assert_eq(inv.slots[0].amount, 1, "slot 0 amount stays 1"):
		return false
	if not _assert_eq(inv.slots[1].amount, 1, "slot 1 amount stays 1"):
		return false
	if not _assert_eq(inv.insert(unique_item, 1), false, "full inventory rejects 3rd item"):
		return false

	var stack_item := InvItem.new()
	stack_item.name = "SmallStack"
	stack_item.item_name = "small_stack"
	stack_item.stackable = true
	stack_item.max_stack = 2
	var inv2 := _new_empty_inv(1)
	if not _assert_eq(inv2.insert(stack_item, 3), false, "transactional insert rejects overflow of 3 into cap 2"):
		return false
	if not _assert_eq(inv2.get_item_count("small_stack"), 0, "rejected batch insert leaves 0 items"):
		return false
	return true


func _test_inv_ui_slot_hides_count_at_one_defect4() -> bool:
	var loader := root.get_node_or_null("DataLoader")
	var bamboo_res: InvItem = loader.get_material_resource("mat_bamboo")
	var slot_scene := load("res://inventory/inv_ui_slot.tscn") as PackedScene
	var slot_ui := slot_scene.instantiate()
	root.add_child(slot_ui)

	var slot := InvSlot.new(bamboo_res, 2)
	slot_ui.update(slot)
	var ok := _assert_true(slot_ui.amount_text.visible, "amount_text visible at 2")
	slot.amount = 1
	slot_ui.update(slot)
	ok = ok and _assert_true(not slot_ui.amount_text.visible, "amount_text hidden when amount drops to 1")

	slot_ui.queue_free()
	return ok


func _test_quest_completion_handles_overshoot_defect5() -> bool:
	var quest_scene := load("res://scence/npc_quest.tscn") as PackedScene
	var quest_ui := quest_scene.instantiate()
	root.add_child(quest_ui)

	quest_ui.quest1_active = true
	quest_ui._on_player_stick_collected()
	quest_ui._on_player_stick_collected()
	var ok := _assert_eq(quest_ui.quest1_completed, false, "not completed at 2 sticks")
	quest_ui._on_player_stick_collected()
	ok = ok and _assert_eq(quest_ui.quest1_completed, true, "completed at 3 sticks")
	ok = ok and _assert_eq(quest_ui.quest1_active, false, "quest1_active deactivated")
	quest_ui._on_player_stick_collected()
	ok = ok and _assert_eq(quest_ui.stick, 3, "extra collect after completion ignored")

	quest_ui.queue_free()
	return ok


func _test_full_papermaking_chain_and_signals() -> bool:
	var world_scene := load("res://scence/world.tscn") as PackedScene
	var world := world_scene.instantiate()
	root.add_child(world)

	var player := world.get_node_or_null("player")
	if not _assert_true(player != null, "player exists in world"):
		world.queue_free()
		return false

	var npc := world.get_node_or_null("npc")
	if not _assert_true(npc != null and npc._guide_label != null and npc._overhead_hint != null, "npc onboarding UI exists"):
		world.queue_free()
		return false
	if not _assert_true(npc._guide_label.text.contains("[C]"), "initial guide prompt mentions [C] key"):
		world.queue_free()
		return false
	npc._on_dialogue_dialogue_finished()
	if not _assert_true(npc.has_talked_to_npc and npc._guide_label.text.contains("[J]"), "guide advances after NPC dialogue"):
		world.queue_free()
		return false

	player.inv = _new_empty_inv(12)

	var collected_events: Array = []
	player.item_collected.connect(func(item_id: String, amt: int): collected_events.append([item_id, amt]))

	var failed_events: Array = []
	var flash := world.get_node_or_null("flash") as Workstation
	if not _assert_true(flash != null, "flash workstation exists"):
		world.queue_free()
		return false
	flash.process_failed.connect(func(pid: String, reason: String): failed_events.append([pid, reason]))

	# Negative check: insufficient materials before chopping bamboo
	if not _assert_eq(flash.try_interact(player), false, "flash fails with 0 bamboo"):
		world.queue_free()
		return false
	if not _assert_true(failed_events.size() == 1 and failed_events[0][1] == "insufficient_materials", "insufficient_materials emitted"):
		world.queue_free()
		return false

	# Chop 5 bamboo nodes (3 hits each = 15 hits)
	var damage_box := Area2D.new()
	damage_box.name = "damageBox"
	world.add_child(damage_box)

	for b_name in ["bamboo", "bamboo2", "bamboo3", "bamboo4", "bamboo5"]:
		var b_node := world.get_node_or_null(b_name)
		if not _assert_true(b_node != null, "bamboo node %s exists" % b_name):
			world.queue_free()
			return false
		for _hit in 3:
			b_node._on_damage_area_entered(damage_box)

	if not _assert_eq(player.inv.get_item_count("mat_bamboo"), 5, "5 bamboo collected after 15 hits"):
		world.queue_free()
		return false

	# Run all 5 stations end-to-end
	var chain := [
		["flash", "proc_extract_fiber", "mat_fiber"],
		["Furnace", "proc_cook_paste", "mat_paste"],
		["pot", "proc_wash_pulp", "mat_white"],
		["stir", "proc_stir_pulp", "mat_stirable"],
		["pole", "proc_dry_paper", "mat_paper"],
	]
	for step in chain:
		var station := world.get_node_or_null(step[0]) as Workstation
		if not _assert_true(station != null, "station %s exists" % step[0]):
			world.queue_free()
			return false
		var step_failed: Array = []
		var step_completed: Array = []
		station.process_failed.connect(func(_pid: String, reason: String): step_failed.append(reason))
		station.process_completed.connect(func(_pid: String, out_id: String, out_cnt: int): step_completed.append([out_id, out_cnt]))

		if not _assert_eq(station.try_interact(player), true, "%s starts working" % step[0]):
			world.queue_free()
			return false
		if not _assert_eq(station.current_state, Workstation.State.WORKING, "%s state is WORKING" % step[0]):
			world.queue_free()
			return false
		if not _assert_eq(station.try_interact(player), false, "%s blocks duplicate interaction while WORKING" % step[0]):
			world.queue_free()
			return false
		if not _assert_true(step_failed.size() == 1 and step_failed[0] == "busy", "%s emitted busy reason" % step[0]):
			world.queue_free()
			return false
		if not _assert_eq(station.complete_immediately_for_test(), true, "%s completes" % step[0]):
			world.queue_free()
			return false
		if not _assert_eq(station.current_state, Workstation.State.IDLE, "%s returns to IDLE" % step[0]):
			world.queue_free()
			return false
		if not _assert_true(step_completed.size() == 1 and step_completed[0][0] == step[2], "%s completed output %s" % [step[0], step[2]]):
			world.queue_free()
			return false

	# Verify Defect #3 fix: Furnace emitted mat_paste via player.collect()
	var paste_emitted := false
	for ev in collected_events:
		if ev[0] == "mat_paste" and ev[1] == 1:
			paste_emitted = true
			break
	if not _assert_true(paste_emitted, "Furnace emitted player.item_collected for mat_paste"):
		world.queue_free()
		return false

	npc._on_player_item_collected("mat_paper", 1)
	if not _assert_true(npc.has_crafted_paper and npc._guide_label.text.contains("已完成手工造纸"), "guide advances after crafting paper"):
		world.queue_free()
		return false

	# Verify final inventory: 1 paper, 0 leftovers
	if not _assert_eq(player.inv.get_item_count("mat_paper"), 1, "1 paper crafted"):
		world.queue_free()
		return false
	for leftover in ["mat_bamboo", "mat_fiber", "mat_paste", "mat_white", "mat_stirable"]:
		if not _assert_eq(player.inv.get_item_count(leftover), 0, "0 leftover %s" % leftover):
			world.queue_free()
			return false

	world.queue_free()
	return true


func _test_workstation_inventory_full_refunds_input() -> bool:
	var loader := root.get_node_or_null("DataLoader")
	var fiber_res: InvItem = loader.get_material_resource("mat_fiber")
	var apple_res: InvItem = loader.get_material_resource("mat_apple")

	var world_scene := load("res://scence/world.tscn") as PackedScene
	var world := world_scene.instantiate()
	root.add_child(world)

	var player := world.get_node_or_null("player")
	var full_inv := _new_empty_inv(2)
	full_inv.insert(fiber_res, 2)
	full_inv.insert(apple_res, 1)
	player.inv = full_inv

	var furnace := world.get_node_or_null("Furnace") as Workstation
	var failed_reasons: Array = []
	furnace.process_failed.connect(func(_pid: String, reason: String): failed_reasons.append(reason))

	var ok := _assert_eq(furnace.try_interact(player), true, "furnace consumes 1 fiber (1 remains in slot 0)")
	ok = ok and _assert_eq(player.inv.get_item_count("mat_fiber"), 1, "1 fiber left during burn")
	ok = ok and _assert_eq(furnace.complete_immediately_for_test(), false, "completion fails when inventory full")
	ok = ok and _assert_true(failed_reasons.has("inventory_full"), "emits inventory_full")
	ok = ok and _assert_eq(player.inv.get_item_count("mat_fiber"), 2, "consumed fiber refunded back to 2")
	ok = ok and _assert_eq(player.inv.get_item_count("mat_paste"), 0, "no paste created")

	world.queue_free()
	return ok


func _test_dialogue_follows_active_speaker() -> bool:
	var world_scene := load("res://scence/world.tscn") as PackedScene
	var world := world_scene.instantiate()
	root.add_child(world)

	var npc := world.get_node_or_null("npc") as Node2D
	var player := world.get_node_or_null("player") as Node2D
	var dialogue := npc.get_node_or_null("Dialogue") if npc != null else null
	if not _assert_true(npc != null and player != null and dialogue != null, "npc, player, dialogue exist"):
		world.queue_free()
		return false

	dialogue.start()
	var bubble := dialogue.get_node("NinePatchRect") as Control
	var ok := _assert_true(dialogue.d_active, "dialogue started")
	ok = ok and _assert_eq(dialogue._follow_target, npc, "line 0 ('工人') targets NPC")
	ok = ok and _assert_true(bubble.global_position.is_equal_approx(npc.global_position + dialogue._bubble_offset), "bubble sits above NPC")

	dialogue.next_script()
	dialogue.next_script()
	ok = ok and _assert_eq(dialogue._follow_target, player, "line 2 ('苏锦') targets player")

	player.global_position += Vector2(120.0, 45.0)
	dialogue._update_bubble_position()
	ok = ok and _assert_true(bubble.global_position.is_equal_approx(player.global_position + dialogue._bubble_offset), "bubble tracks player movement")

	dialogue.next_script()
	ok = ok and _assert_eq(dialogue._follow_target, npc, "line 3 ('工人') switches back to NPC")
	ok = ok and _assert_true(dialogue._skip_panel != null and dialogue._skip_panel.visible, "skip hint visible during dialogue")

	var finished := [false]
	dialogue.dialogue_finished.connect(func(): finished[0] = true)
	ok = ok and _assert_true(dialogue.advance_skip_hold(0.7, true), "holding Space >= 0.65s triggers skip_all")
	ok = ok and _assert_true(not dialogue.d_active and not dialogue._skip_panel.visible and finished[0], "skip_all closes dialogue and emits dialogue_finished")

	world.queue_free()
	return ok


func _test_player_attack_hitbox_follows_direction() -> bool:
	var player_scene := load("res://scence/player.tscn") as PackedScene
	var player := player_scene.instantiate()
	root.add_child(player)

	var col := player.get_node_or_null("damageBox/CollisionShape2D") as CollisionShape2D
	if not _assert_true(col != null, "player damageBox CollisionShape2D exists"):
		player.queue_free()
		return false

	var ok := true
	player.update_damage_box_direction(Vector2.RIGHT)
	ok = ok and _assert_true(col.position.x > -4.0 and is_equal_approx(col.rotation, 0.0), "right attack positions hitbox right")

	player.update_damage_box_direction(Vector2.LEFT)
	ok = ok and _assert_true(col.position.x < -4.0 and is_equal_approx(absf(col.rotation), PI), "left attack positions hitbox left")

	player.update_damage_box_direction(Vector2.UP)
	ok = ok and _assert_true(col.position.y < -2.0 and is_equal_approx(col.rotation, -PI * 0.5), "up attack positions hitbox up")

	player.update_damage_box_direction(Vector2.DOWN)
	ok = ok and _assert_true(col.position.y > -2.0 and is_equal_approx(col.rotation, PI * 0.5), "down attack positions hitbox down")

	player.update_damage_box_direction(Vector2(-1.0, -1.0))
	ok = ok and _assert_true(col.position.x < -4.0 and col.position.y < -2.0, "diagonal NW attack positions hitbox upper-left")

	player.queue_free()
	return ok


func _test_pause_menu_settings_and_achievements() -> bool:
	var gs := root.get_node_or_null("GameSystem")
	if not _assert_true(gs != null, "GameSystem autoload exists"):
		return false

	gs.reset_for_test()
	var ok := _assert_eq(gs.get_total_achievement_count(), 4, "4 total achievements")
	ok = ok and _assert_eq(gs.get_unlocked_count(), 0, "0 unlocked initially")
	ok = ok and _assert_true(gs._ach_sfx_player != null and gs._ach_sfx_player.stream != null, "achievement unlock WAV loaded")
	for def in gs.ACHIEVEMENTS:
		ok = ok and _assert_true(bool(def.get("rare", false)), "achievement %s marked rare" % def["id"])

	gs.open_pause_menu()
	ok = ok and _assert_true(paused, "pause menu pauses SceneTree")
	gs.show_achievements_panel()
	ok = ok and _assert_true(gs._achievements_panel.visible, "achievements panel opens")
	gs.show_options_panel()
	ok = ok and _assert_true(gs._options_panel.visible, "options panel opens")

	var master_idx := AudioServer.get_bus_index("Master")
	gs.set_master_volume_percent(50.0)
	ok = ok and _assert_true(is_equal_approx(gs.get_master_volume_percent(), 50.0), "master volume set to 50%")
	ok = ok and _assert_eq(AudioServer.is_bus_mute(master_idx), false, "master bus unmuted at 50%")
	gs.set_master_volume_percent(0.0)
	ok = ok and _assert_eq(AudioServer.is_bus_mute(master_idx), true, "master bus muted at 0%")
	gs.set_master_volume_percent(100.0)

	var bgm_idx := AudioServer.get_bus_index("BGM")
	var sfx_idx := AudioServer.get_bus_index("SFX")
	var ach_idx := AudioServer.get_bus_index("Achievement")
	ok = ok and _assert_true(bgm_idx >= 0 and sfx_idx >= 0 and ach_idx >= 0, "BGM/SFX/Achievement buses exist")
	gs.set_bgm_volume_percent(0.0)
	ok = ok and _assert_eq(AudioServer.is_bus_mute(bgm_idx), true, "BGM bus muted at 0%")
	gs.set_bgm_volume_percent(80.0)
	ok = ok and _assert_eq(AudioServer.is_bus_mute(bgm_idx), false, "BGM bus unmuted at 80%")
	gs.set_sfx_volume_percent(0.0)
	ok = ok and _assert_eq(AudioServer.is_bus_mute(sfx_idx), true, "SFX bus muted at 0%")
	gs.set_sfx_volume_percent(80.0)
	gs.set_achievement_volume_percent(0.0)
	ok = ok and _assert_eq(AudioServer.is_bus_mute(ach_idx), true, "Achievement bus muted at 0%")
	gs.set_achievement_volume_percent(50.0)
	ok = ok and _assert_eq(AudioServer.is_bus_mute(ach_idx), false, "Achievement bus unmuted at 50%")

	gs.resume_game()
	ok = ok and _assert_true(not paused, "resume unpauses SceneTree")

	var unlocked_events: Array = []
	var cb := func(ach_id: String, _title: String): unlocked_events.append(ach_id)
	gs.achievement_unlocked.connect(cb)

	gs.notify_npc_talked()
	gs.notify_item_collected("mat_apple", 1)
	gs.notify_quest_completed()
	gs.notify_item_collected("mat_paper", 1)

	ok = ok and _assert_eq(gs.get_unlocked_count(), 4, "all 4 achievements unlocked")
	ok = ok and _assert_eq(unlocked_events.size(), 4, "signal emitted 4 times")

	# Repeat triggers must be idempotent
	gs.notify_npc_talked()
	gs.notify_item_collected("mat_apple", 1)
	gs.notify_quest_completed()
	gs.notify_item_collected("mat_paper", 1)
	ok = ok and _assert_eq(unlocked_events.size(), 4, "idempotent repeat unlock does not re-emit")

	gs.achievement_unlocked.disconnect(cb)
	gs.reset_for_test()
	return ok


func _test_intro_narration_z_accelerate() -> bool:
	var main_scene := load("res://scence/main.tscn") as PackedScene
	var main_node := main_scene.instantiate()
	root.add_child(main_node)

	var timer := main_node.get_node_or_null("TextTimer") as Timer
	var ok := _assert_true(timer != null and main_node._hint_label != null, "main narration timer and hint exist")
	ok = ok and _assert_true(main_node._hint_label.text.contains("[Z]"), "hint mentions Z key")
	ok = ok and _assert_true(is_equal_approx(timer.wait_time, 0.1), "normal wait_time is 0.1s")

	main_node.set_fast_forward(true)
	ok = ok and _assert_true(timer.wait_time <= 0.03 and main_node._hint_label.text.contains("加速"), "Z fast-forward speeds up TextTimer and updates hint")

	main_node.set_fast_forward(false)
	ok = ok and _assert_true(is_equal_approx(timer.wait_time, 0.1), "releasing Z restores 0.1s wait_time")

	main_node.queue_free()
	return ok


func _test_random_stick_spawner() -> bool:
	var world_scene := load("res://scence/world.tscn") as PackedScene
	var world := world_scene.instantiate()
	root.add_child(world)

	var npc := world.get_node_or_null("npc")
	if not _assert_true(npc != null, "npc exists in world"):
		world.queue_free()
		return false
	npc._ensure_stick_spawner()

	var spawner := world.get_node_or_null("StickSpawner")
	if not _assert_true(spawner != null, "StickSpawner attached to world"):
		world.queue_free()
		return false

	var ok := _assert_true(is_equal_approx(float(spawner.spawn_interval_sec), 10.0), "spawn interval is 10s")
	var initial_count: int = spawner.count_active_sticks()
	ok = ok and _assert_true(initial_count >= 5, "world starts with existing sticks")

	var spawned: Node2D = spawner.spawn_one_stick()
	ok = ok and _assert_true(spawned != null, "spawn_one_stick instantiates stick")
	if spawned != null:
		var p: Vector2 = spawned.global_position
		ok = ok and _assert_true(
			p.x >= spawner.spawn_min.x and p.x <= spawner.spawn_max.x and p.y >= spawner.spawn_min.y and p.y <= spawner.spawn_max.y,
			"spawned stick position within bounds"
		)
	ok = ok and _assert_eq(spawner.count_active_sticks(), initial_count + 1, "active stick count incremented by 1")

	spawner.max_active_sticks = spawner.count_active_sticks()
	var blocked: Node2D = spawner.spawn_one_stick()
	ok = ok and _assert_true(blocked == null, "spawner enforces max_active_sticks cap")

	world.queue_free()
	return ok


func _test_house_door_and_interior_scene() -> bool:
	var ext_tex: Texture2D = load("res://art/environment/house_exterior.png") as Texture2D
	var int_tex: Texture2D = load("res://art/environment/house_interior.png") as Texture2D
	var ok := _assert_true(ext_tex != null and int_tex != null, "house exterior and interior textures load")

	var global_node := root.get_node_or_null("Global")
	if not _assert_true(global_node != null, "Global autoload exists"):
		return false
	global_node.use_return_position = false

	var world_scene := load("res://scence/world.tscn") as PackedScene
	var world := world_scene.instantiate()
	root.add_child(world)

	var npc := world.get_node_or_null("npc")
	var player := world.get_node_or_null("player") as Node2D
	if not _assert_true(npc != null and player != null, "world npc and player exist"):
		world.queue_free()
		return false

	npc._ensure_house()
	var house := world.get_node_or_null("House") as Node2D
	ok = ok and _assert_true(house != null, "House attached to World")
	if house != null:
		ok = ok and _assert_true(house.get_node_or_null("HouseSprite") != null, "HouseSprite exists")
		ok = ok and _assert_true(house.get_node_or_null("WallBody") != null, "WallBody exists")
		ok = ok and _assert_true(house.get_node_or_null("DoorArea") != null, "DoorArea exists")
		ok = ok and _assert_true(house.position.is_equal_approx(house.HOUSE_WORLD_POS), "House placed at configured world position")
		ok = ok and _assert_true(house.enter_house(player, false), "enter_house hook succeeds")
		ok = ok and _assert_true(global_node.use_return_position, "Global.use_return_position armed")
		ok = ok and _assert_true(
			global_node.return_world_position.is_equal_approx(house.global_position + house.RETURN_OFFSET),
			"Global.return_world_position points right outside front door"
		)

	world.queue_free()

	var interior_scene := load("res://scence/house_interior.tscn") as PackedScene
	if not _assert_true(interior_scene != null, "house_interior.tscn loads"):
		global_node.use_return_position = false
		return false
	var interior := interior_scene.instantiate()
	root.add_child(interior)

	var int_player := interior.get_node_or_null("player") as Node2D
	ok = ok and _assert_true(interior.get_node_or_null("RoomSprite") != null, "RoomSprite exists in interior")
	ok = ok and _assert_true(interior.get_node_or_null("RoomWalls") != null, "RoomWalls exists in interior")
	ok = ok and _assert_true(interior.get_node_or_null("ExitArea") != null, "ExitArea exists in interior")
	ok = ok and _assert_true(int_player != null, "player spawned inside HouseInterior")
	if int_player != null:
		ok = ok and _assert_true(int_player.position.is_equal_approx(interior.PLAYER_SPAWN_POS), "interior player spawns inside doorway")
		var cam := int_player.get_node_or_null("Camera2D") as Camera2D
		ok = ok and _assert_true(cam != null and cam.limit_left == -220, "interior Camera2D limits configured")
	ok = ok and _assert_true(global_node.use_return_position, "HouseInterior preserves return_world_position until exiting back to World")
	ok = ok and _assert_true(interior.exit_house(false), "exit_house hook succeeds")

	interior.queue_free()

	var world_return := world_scene.instantiate()
	root.add_child(world_return)
	var returned_player := world_return.get_node_or_null("player") as Node2D
	ok = ok and _assert_true(
		returned_player != null and returned_player.global_position.is_equal_approx(global_node.return_world_position),
		"returning to World spawns player right outside house door"
	)
	ok = ok and _assert_true(not global_node.use_return_position, "Global.use_return_position cleared after returning to World")

	world_return.queue_free()
	global_node.use_return_position = false
	return ok
