extends Node

const DEFAULT_DATA_DIR := "res://data"

var _materials: Dictionary = {}
var _processes: Dictionary = {}
var _gatherables: Dictionary = {}
var _material_order: PackedStringArray = PackedStringArray()
var _process_order: PackedStringArray = PackedStringArray()
var _gatherable_order: PackedStringArray = PackedStringArray()
var _legacy_to_id: Dictionary = {}
var _item_cache: Dictionary = {}
var _loaded: bool = false


func _ready() -> void:
	load_from_dir(DEFAULT_DATA_DIR)


func reload() -> bool:
	return load_from_dir(DEFAULT_DATA_DIR)


func is_loaded() -> bool:
	return _loaded


func load_from_dir(dir_path: String = DEFAULT_DATA_DIR) -> bool:
	var materials_doc := _read_json_dict(dir_path.path_join("materials.json"))
	var processes_doc := _read_json_dict(dir_path.path_join("processes.json"))
	var gatherables_doc := _read_json_dict(dir_path.path_join("gatherables.json"))

	if materials_doc.is_empty() or processes_doc.is_empty() or gatherables_doc.is_empty():
		_loaded = false
		return false

	_materials.clear()
	_processes.clear()
	_gatherables.clear()
	_legacy_to_id.clear()
	_item_cache.clear()
	_material_order = PackedStringArray()
	_process_order = PackedStringArray()
	_gatherable_order = PackedStringArray()

	var mat_items: Dictionary = materials_doc.get("items", {})
	for mat_id in materials_doc.get("order", []):
		if not mat_items.has(mat_id):
			continue
		var raw: Dictionary = mat_items[mat_id]
		var norm := {
			"id": str(raw.get("id", mat_id)),
			"display_name": str(raw.get("display_name", mat_id)),
			"category": str(raw.get("category", "")),
			"icon_path": str(raw.get("icon_path", "")),
			"tres_path": str(raw.get("tres_path", "")),
			"stackable": bool(raw.get("stackable", true)),
			"max_stack": int(raw.get("max_stack", 99)),
			"initial_count": int(raw.get("initial_count", 0)),
			"legacy_key": str(raw.get("legacy_key", str(mat_id).trim_prefix("mat_"))),
		}
		var cid: String = norm["id"]
		_materials[cid] = norm
		_material_order.append(cid)
		_legacy_to_id[cid] = cid
		_legacy_to_id[norm["legacy_key"]] = cid

	var proc_items: Dictionary = processes_doc.get("items", {})
	for proc_id in processes_doc.get("order", []):
		if not proc_items.has(proc_id):
			continue
		var raw: Dictionary = proc_items[proc_id]
		var norm := {
			"id": str(raw.get("id", proc_id)),
			"display_name": str(raw.get("display_name", proc_id)),
			"station_type": str(raw.get("station_type", "custom")),
			"input_material_id": str(raw.get("input_material_id", "")),
			"input_count": int(raw.get("input_count", 1)),
			"output_material_id": str(raw.get("output_material_id", "")),
			"output_count": int(raw.get("output_count", 1)),
			"duration_sec": float(raw.get("duration_sec", 1.0)),
			"interact_radius": float(raw.get("interact_radius", 32.0)),
			"prev_process_id": str(raw.get("prev_process_id", "")),
			"work_anim": str(raw.get("work_anim", "idle")),
			"idle_anim": str(raw.get("idle_anim", "idle")),
			"consume_station": bool(raw.get("consume_station", false)),
		}
		var cid: String = norm["id"]
		_processes[cid] = norm
		_process_order.append(cid)

	var gath_items: Dictionary = gatherables_doc.get("items", {})
	for gath_id in gatherables_doc.get("order", []):
		if not gath_items.has(gath_id):
			continue
		var raw: Dictionary = gath_items[gath_id]
		var norm := {
			"id": str(raw.get("id", gath_id)),
			"display_name": str(raw.get("display_name", gath_id)),
			"trigger_mode": str(raw.get("trigger_mode", "interact")),
			"hits_required": int(raw.get("hits_required", 1)),
			"respawn_sec": float(raw.get("respawn_sec", 0.0)),
			"drop_material_id": str(raw.get("drop_material_id", "")),
			"drop_count": int(raw.get("drop_count", 1)),
		}
		var cid: String = norm["id"]
		_gatherables[cid] = norm
		_gatherable_order.append(cid)

	_loaded = true
	return true


func resolve_material_id(id_or_legacy: String) -> String:
	if _legacy_to_id.has(id_or_legacy):
		return str(_legacy_to_id[id_or_legacy])
	return id_or_legacy


func get_material(id_or_legacy: String) -> Dictionary:
	var cid := resolve_material_id(id_or_legacy)
	if _materials.has(cid):
		return _materials[cid]
	return {}


func get_material_display_name(id_or_legacy: String) -> String:
	var mat := get_material(id_or_legacy)
	if mat.is_empty():
		return id_or_legacy
	return str(mat.get("display_name", id_or_legacy))


func get_material_resource(id_or_legacy: String) -> InvItem:
	var cid := resolve_material_id(id_or_legacy)
	if _item_cache.has(cid):
		return _item_cache[cid]

	var mat := get_material(cid)
	if mat.is_empty():
		return null

	var tres_path := str(mat.get("tres_path", ""))
	if tres_path == "" or not ResourceLoader.exists(tres_path):
		push_error("DataLoader: missing tres_path for %s: %s" % [cid, tres_path])
		return null

	var base_res := ResourceLoader.load(tres_path) as InvItem
	if base_res == null:
		push_error("DataLoader: failed to load InvItem at %s" % tres_path)
		return null

	var synced := base_res.duplicate() as InvItem
	synced.name = str(mat.get("display_name", base_res.name))
	synced.item_name = str(mat.get("legacy_key", base_res.item_name))
	synced.stackable = bool(mat.get("stackable", true))
	synced.max_stack = int(mat.get("max_stack", 99))
	_item_cache[cid] = synced
	return synced


func get_process(process_id: String) -> Dictionary:
	if _processes.has(process_id):
		return _processes[process_id]
	return {}


func get_gatherable(gatherable_id: String) -> Dictionary:
	if _gatherables.has(gatherable_id):
		return _gatherables[gatherable_id]
	return {}


func get_all_material_ids() -> PackedStringArray:
	return _material_order


func get_all_process_ids() -> PackedStringArray:
	return _process_order


func get_all_gatherable_ids() -> PackedStringArray:
	return _gatherable_order


func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("DataLoader: file not found: %s" % path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("DataLoader: invalid JSON object in %s" % path)
		return {}
	return parsed as Dictionary
