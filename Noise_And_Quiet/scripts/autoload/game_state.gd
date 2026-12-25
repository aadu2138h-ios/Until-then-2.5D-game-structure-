extends Node

## Global persistent state, flags, anxiety meter, keepsakes, phone threads, and save/load manager.

signal anxiety_changed(new_value: float, is_frozen: bool)
signal static_changed(new_value: float)
signal keepsake_added(keepsake: Dictionary)
signal flag_changed(flag_name: String, value: Variant)
signal objective_changed(location_label: String, objective_text: String)
signal phone_updated(thread_id: String)
signal scene_change_requested(scene_path: String, spawn_id: String, title_card: Dictionary)
signal settings_changed()
signal game_loaded()

const SETTINGS_PATH: String = "user://settings.json"
const SAVE_SLOT_COUNT: int = 3

var current_chapter: String = "Chapter 1: Noise & Quiet"
var current_room_path: String = "res://scenes/rooms3d/ch1_market_overpass_3d.tscn"
var current_location_label: String = "THE EVENING MARKET"
var current_objective: String = "Walk through the evening market"
var pending_spawn: String = "default"
var pending_title_card: Dictionary = {}

var story_flags: Dictionary = {}
var keepsakes: Array = []

var anxiety: float = 18.0
var anxiety_frozen: bool = false
var anxiety_locked_zero: bool = false

var camera_shake_strength: float = 0.0
var static_intensity: float = 0.0

var phone_threads: Array = []

var settings: Dictionary = {
	"master_db": 0.0,
	"music_db": -2.0,
	"sfx_db": 0.0,
	"fullscreen": false,
	"touch_controls": false
}

var active_save_slot: int = 1
var modal_open: bool = false
var is_transitioning: bool = false
var transition_handler: Node = null


func _ready() -> void:
	load_settings()
	apply_settings()
	_seed_default_phone_threads()


func reset_new_game() -> void:
	current_chapter = "Chapter 1: Noise & Quiet"
	current_room_path = "res://scenes/rooms3d/ch1_market_overpass_3d.tscn"
	current_location_label = "THE EVENING MARKET"
	current_objective = "Head past the stalls toward the overpass"
	pending_spawn = "default"
	pending_title_card = {}
	story_flags.clear()
	keepsakes.clear()
	anxiety = 18.0
	anxiety_frozen = false
	anxiety_locked_zero = false
	camera_shake_strength = 0.0
	static_intensity = 0.0
	modal_open = false
	_seed_default_phone_threads()
	anxiety_changed.emit(anxiety, anxiety_frozen)
	static_changed.emit(static_intensity)
	objective_changed.emit(current_location_label, current_objective)


func _seed_default_phone_threads() -> void:
	phone_threads = [
		{
			"id": "mom",
			"name": "Mom",
			"unread": false,
			"messages": [
				{
					"sender": "Mom",
					"text": "Don't stay out too late, Aadarsh. Pick up curd if the dairy near the alley is still open.",
					"time": "6:45 PM"
				},
				{
					"sender": "Aadarsh",
					"text": "On my way back through the market now.",
					"time": "7:12 PM"
				}
			]
		}
	]


func set_flag(flag_name: String, value: Variant = true) -> void:
	if flag_name.is_empty():
		return
	story_flags[flag_name] = value
	flag_changed.emit(flag_name, value)


func get_flag(flag_name: String, default_value: Variant = false) -> Variant:
	if story_flags.has(flag_name):
		return story_flags[flag_name]
	return default_value


func has_flag(flag_name: String) -> bool:
	return bool(story_flags.get(flag_name, false))


func add_keepsake(id: String, title: String, desc: String, icon_path: String = "") -> void:
	if has_keepsake(id):
		return
	var resolved_icon: String = icon_path
	if resolved_icon.is_empty():
		resolved_icon = _resolve_default_keepsake_icon(id)
	var item: Dictionary = {
		"id": id,
		"title": title,
		"desc": desc,
		"icon_path": resolved_icon,
		"chapter": current_chapter
	}
	keepsakes.append(item)
	set_flag("keepsake_" + id, true)
	keepsake_added.emit(item)


func _resolve_default_keepsake_icon(id: String) -> String:
	var lower_id := id.to_lower()
	if "ticket" in lower_id or "bus" in lower_id:
		return "res://assets/sprites/ui/bus_ticket_icon.png"
	if "peanut" in lower_id:
		return "res://assets/sprites/ui/peanut_icon.png"
	return "res://assets/sprites/ui/glint_sparkle.png"


func has_keepsake(id: String) -> bool:
	for item in keepsakes:
		if item is Dictionary and str(item.get("id", "")) == id:
			return true
	return false


func set_anxiety(val: float, lock_zero: bool = false) -> void:
	if lock_zero:
		anxiety_locked_zero = true
		anxiety = 0.0
	else:
		if val > 0.0:
			anxiety_locked_zero = false
		anxiety = clampf(val, 0.0, 100.0)
	anxiety_changed.emit(anxiety, anxiety_frozen)


func add_anxiety(delta: float) -> void:
	if anxiety_frozen or anxiety_locked_zero:
		return
	var next_val: float = clampf(anxiety + delta, 0.0, 100.0)
	if not is_equal_approx(next_val, anxiety):
		anxiety = next_val
		anxiety_changed.emit(anxiety, anxiety_frozen)


func freeze_anxiety(frozen: bool) -> void:
	anxiety_frozen = frozen
	anxiety_changed.emit(anxiety, anxiety_frozen)


func lock_anxiety_zero(locked: bool) -> void:
	anxiety_locked_zero = locked
	if locked:
		anxiety = 0.0
	anxiety_changed.emit(anxiety, anxiety_frozen)


func set_static_intensity(val: float) -> void:
	static_intensity = clampf(val, 0.0, 1.0)
	static_changed.emit(static_intensity)


func set_objective(objective_text: String, location_label: String = "") -> void:
	if not location_label.is_empty():
		current_location_label = location_label
	current_objective = objective_text
	objective_changed.emit(current_location_label, current_objective)


func push_phone_message(
	thread_id: String,
	contact_name: String,
	sender: String,
	text: String,
	time_str: String = "",
	mark_unread: bool = true
) -> void:
	var target_thread: Dictionary = {}
	var found_idx: int = -1
	for i in range(phone_threads.size()):
		if phone_threads[i] is Dictionary and str(phone_threads[i].get("id", "")) == thread_id:
			target_thread = phone_threads[i]
			found_idx = i
			break

	if found_idx == -1:
		target_thread = {
			"id": thread_id,
			"name": contact_name if not contact_name.is_empty() else thread_id.capitalize(),
			"unread": mark_unread,
			"messages": []
		}
		phone_threads.push_front(target_thread)
	else:
		if not contact_name.is_empty():
			target_thread["name"] = contact_name
		if mark_unread:
			target_thread["unread"] = true
		# Move updated thread near top so newest conversation appears first.
		phone_threads.remove_at(found_idx)
		phone_threads.push_front(target_thread)

	var msgs: Array = target_thread.get("messages", [])
	msgs.append({
		"sender": sender,
		"text": text,
		"time": time_str
	})
	target_thread["messages"] = msgs
	phone_updated.emit(thread_id)


func mark_thread_read(thread_id: String) -> void:
	for thread in phone_threads:
		if thread is Dictionary and str(thread.get("id", "")) == thread_id:
			if bool(thread.get("unread", false)):
				thread["unread"] = false
				phone_updated.emit(thread_id)
			return


func get_unread_phone_count() -> int:
	var count: int = 0
	for thread in phone_threads:
		if thread is Dictionary and bool(thread.get("unread", false)):
			count += 1
	return count


func request_scene_change(scene_path: String, spawn_id: String = "default", title_card: Dictionary = {}) -> void:
	if scene_path.is_empty():
		return
	pending_spawn = spawn_id if not spawn_id.is_empty() else "default"
	pending_title_card = title_card.duplicate(true)
	current_room_path = scene_path
	scene_change_requested.emit(scene_path, pending_spawn, pending_title_card)

	if is_instance_valid(transition_handler) and transition_handler.is_inside_tree() and transition_handler.has_method("perform_scene_transition"):
		transition_handler.perform_scene_transition(scene_path, pending_spawn, pending_title_card)
	else:
		get_tree().call_deferred("change_scene_to_file", scene_path)


func get_save_path(slot: int) -> String:
	var clamped: int = clampi(slot, 1, SAVE_SLOT_COUNT)
	return "user://save_slot_%d.json" % clamped


func has_save_slot(slot: int) -> bool:
	return FileAccess.file_exists(get_save_path(slot))


func get_latest_save_slot() -> int:
	var best_slot: int = -1
	var best_unix: int = -1
	for slot in range(1, SAVE_SLOT_COUNT + 1):
		if has_save_slot(slot):
			var info: Dictionary = get_save_summary(slot)
			var unix_time: int = int(info.get("saved_unix", 0))
			if unix_time >= best_unix:
				best_unix = unix_time
				best_slot = slot
	return best_slot


func get_save_summary(slot: int) -> Dictionary:
	var path: String = get_save_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return {
			"slot": slot,
			"chapter": str(parsed.get("current_chapter", "")),
			"location": str(parsed.get("current_location_label", "")),
			"saved_at": str(parsed.get("saved_at", "")),
			"saved_unix": int(parsed.get("saved_unix", 0)),
			"keepsake_count": (parsed.get("keepsakes", []) as Array).size()
		}
	return {}


func save_slot(slot: int) -> bool:
	var clamped: int = clampi(slot, 1, SAVE_SLOT_COUNT)
	active_save_slot = clamped

	var tree := get_tree()
	if tree and tree.current_scene and not tree.current_scene.scene_file_path.is_empty():
		var file_path: String = tree.current_scene.scene_file_path
		if "scenes/rooms3d/" in file_path or "scenes/rooms/" in file_path:
			current_room_path = file_path

	var dt := Time.get_datetime_dict_from_system()
	var timestamp_str: String = "%04d-%02d-%02d %02d:%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0))
	]

	var payload: Dictionary = {
		"version": 1,
		"saved_at": timestamp_str,
		"saved_unix": int(Time.get_unix_time_from_system()),
		"current_chapter": current_chapter,
		"current_room_path": current_room_path,
		"current_location_label": current_location_label,
		"current_objective": current_objective,
		"pending_spawn": pending_spawn,
		"story_flags": story_flags.duplicate(true),
		"keepsakes": keepsakes.duplicate(true),
		"anxiety": anxiety,
		"anxiety_frozen": anxiety_frozen,
		"anxiety_locked_zero": anxiety_locked_zero,
		"static_intensity": static_intensity,
		"phone_threads": phone_threads.duplicate(true)
	}

	var file := FileAccess.open(get_save_path(clamped), FileAccess.WRITE)
	if file == null:
		push_error("GameState: Failed to open save slot %d for write." % clamped)
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true


func load_slot(slot: int, change_scene_now: bool = true) -> bool:
	var clamped: int = clampi(slot, 1, SAVE_SLOT_COUNT)
	var path: String = get_save_path(clamped)
	if not FileAccess.file_exists(path):
		return false

	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_error("GameState: Corrupted save data in slot %d." % clamped)
		return false

	var data: Dictionary = parsed
	active_save_slot = clamped
	current_chapter = str(data.get("current_chapter", "Chapter 1: Noise & Quiet"))
	current_room_path = str(data.get("current_room_path", "res://scenes/rooms3d/ch1_market_overpass_3d.tscn"))
	current_location_label = str(data.get("current_location_label", "THE EVENING MARKET"))
	current_objective = str(data.get("current_objective", "Explore"))
	pending_spawn = str(data.get("pending_spawn", "default"))
	pending_title_card = {}

	var flags_val: Variant = data.get("story_flags", {})
	story_flags = flags_val.duplicate(true) if flags_val is Dictionary else {}

	var keepsakes_val: Variant = data.get("keepsakes", [])
	keepsakes = keepsakes_val.duplicate(true) if keepsakes_val is Array else []

	anxiety = clampf(float(data.get("anxiety", 0.0)), 0.0, 100.0)
	anxiety_frozen = bool(data.get("anxiety_frozen", false))
	anxiety_locked_zero = bool(data.get("anxiety_locked_zero", false))
	static_intensity = clampf(float(data.get("static_intensity", 0.0)), 0.0, 1.0)
	camera_shake_strength = 0.0
	modal_open = false

	var threads_val: Variant = data.get("phone_threads", [])
	if threads_val is Array and not threads_val.is_empty():
		phone_threads = threads_val.duplicate(true)
	else:
		_seed_default_phone_threads()

	anxiety_changed.emit(anxiety, anxiety_frozen)
	static_changed.emit(static_intensity)
	objective_changed.emit(current_location_label, current_objective)
	game_loaded.emit()

	if change_scene_now and not current_room_path.is_empty():
		request_scene_change(current_room_path, pending_spawn, {})
	return true


func save_settings() -> bool:
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(settings, "\t"))
	file.close()
	return true


func load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var text: String = FileAccess.get_file_as_string(SETTINGS_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		for key in settings.keys():
			if parsed.has(key):
				settings[key] = parsed[key]


func apply_settings() -> void:
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if bool(settings.get("fullscreen", false)) else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
	settings_changed.emit()


func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	apply_settings()
	save_settings()
