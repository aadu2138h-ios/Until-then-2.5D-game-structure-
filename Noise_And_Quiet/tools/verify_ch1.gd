extends Node

## Automated end-to-end verification suite for "Noise & Quiet" Chapter 1.
## Run via: Godot_v4.8-stable_win64_console.exe --headless --path <proj> --scene res://tools/verify_ch1.tscn

const CHAPTER_JSON := "res://data/chapters/chapter_01.json"
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const MARKET_SCENE := "res://scenes/rooms/ch1_evening_market.tscn"
const OVERPASS_SCENE := "res://scenes/rooms/ch1_overpass_bench.tscn"
const WALK_HOME_SCENE := "res://scenes/rooms/ch1_walk_home.tscn"
const END_CARD_SCENE := "res://scenes/rooms/ch1_end_card.tscn"

var _failures: Array[String] = []
var _checks_passed: int = 0
var _auto_advance: bool = false
var _auto_choice_index: int = 0
var _auto_close_flyer: bool = false
var _flyer_seen_count: int = 0
var _last_flyer_data: Dictionary = {}
var _saw_stalker_visible: bool = false
var _saw_phone_glow: bool = false
var _test_slot: int = 3


func _ready() -> void:
	if get_parent() != get_tree().root:
		call_deferred("_detach_and_run")
	else:
		call_deferred("_run_all")


func _detach_and_run() -> void:
	reparent(get_tree().root)
	await get_tree().process_frame
	await _run_all()


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_checks_passed += 1
		print("[PASS] %s" % msg)
	else:
		_failures.append(msg)
		push_error("[FAIL] %s" % msg)


func _connect_dialogue_automation() -> void:
	if not DialogueRunner.line_requested.is_connected(_on_line_requested):
		DialogueRunner.line_requested.connect(_on_line_requested)
	if not DialogueRunner.choice_requested.is_connected(_on_choice_requested):
		DialogueRunner.choice_requested.connect(_on_choice_requested)
	if not DialogueRunner.flyer_requested.is_connected(_on_flyer_requested):
		DialogueRunner.flyer_requested.connect(_on_flyer_requested)


func _on_line_requested(_line_data: Dictionary) -> void:
	if not _auto_advance:
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if DialogueRunner.is_active:
		DialogueRunner.advance_line()


func _on_choice_requested(_options: Array) -> void:
	if not _auto_advance:
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if DialogueRunner.is_active:
		DialogueRunner.choose_option(_auto_choice_index)


func _on_flyer_requested(flyer_data: Dictionary) -> void:
	_flyer_seen_count += 1
	_last_flyer_data = flyer_data.duplicate(true)
	if not _auto_close_flyer:
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var hud := get_tree().get_first_node_in_group("hud_overlay")
	if hud:
		var flyer := hud.get_node_or_null("FlyerInspectOverlay")
		if flyer and flyer.visible and flyer.has_method("_dismiss"):
			_assert(flyer.visible and GameState.modal_open, "FlyerInspectOverlay opened visibly with modal_open=true")
			flyer._dismiss()
			return
	DialogueRunner.close_flyer()


func _wait_for_scene(expected_path: String, timeout_sec: float = 8.0) -> Node:
	var elapsed: float = 0.0
	while elapsed < timeout_sec:
		var cs := get_tree().current_scene
		if cs and cs.scene_file_path == expected_path:
			return cs
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return null


func _wait_for_transition_done(timeout_sec: float = 8.0) -> bool:
	var elapsed: float = 0.0
	while elapsed < timeout_sec:
		if not GameState.is_transitioning:
			return true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return false


func _wait_for_dialogue_done(timeout_sec: float = 20.0) -> bool:
	var elapsed: float = 0.0
	while elapsed < timeout_sec:
		if not DialogueRunner.is_active:
			return true
		var scene := get_tree().current_scene
		if scene:
			var st := scene.get_node_or_null("Stalker")
			if st and st.visible:
				_saw_stalker_visible = true
			var pg := scene.get_node_or_null("PhoneGlowLight")
			if pg and pg is PointLight2D and (pg as PointLight2D).enabled:
				_saw_phone_glow = true
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return false


func _run_all() -> void:
	print("=== Noise & Quiet Chapter 1 Verification Start ===")
	_connect_dialogue_automation()

	_test_chapter_json_and_assets()
	_test_scene_instantiation()
	await _test_main_menu_to_market()
	await _test_evening_market_and_transition()
	await _test_overpass_bench_and_transition()
	await _test_walk_home_and_end_card()
	await _test_save_load_round_trip()

	print("=== Verification Complete: %d passed, %d failed ===" % [_checks_passed, _failures.size()])
	if not _failures.is_empty():
		for f in _failures:
			print("  FAILURE: %s" % f)
		get_tree().quit(1)
	else:
		get_tree().quit(0)


func _test_chapter_json_and_assets() -> void:
	_assert(FileAccess.file_exists(CHAPTER_JSON), "chapter_01.json exists")
	var text := FileAccess.get_file_as_string(CHAPTER_JSON)
	var parser := JSON.new()
	var err := parser.parse(text)
	_assert(err == OK, "chapter_01.json parses with JSON.parse() OK")
	_assert(parser.data is Dictionary, "chapter_01.json root is Dictionary")

	var events: Dictionary = DialogueRunner.load_chapter(CHAPTER_JSON, true)
	var expected_events := [
		"ch1_market_intro", "ch1_watch_stall", "ch1_watch_stall_repeat",
		"ch1_fruit_cart", "ch1_sugarcane_cart", "ch1_tea_shop",
		"ch1_torn_poster", "ch1_torn_poster_repeat", "ch1_shutter_alley",
		"ch1_bottleneck_rise", "ch1_bottleneck_peak", "ch1_market_bump_exit",
		"ch1_overpass_railing", "ch1_overpass_bench_after", "ch1_overpass_stairs_blocked",
		"ch1_overpass_first_contact", "ch1_overpass_stairs_exit",
		"ch1_walk_home_intro", "ch1_night_vans", "ch1_dead_lamp",
		"ch1_gate_blocked", "ch1_utility_pole_flyer", "ch1_utility_pole_repeat",
		"ch1_apartment_gate_end"
	]
	for ev in expected_events:
		_assert(events.has(ev) and events[ev] is Array, "Event '%s' present in chapter_01.json" % ev)

	# Verify all referenced resources inside chapter_01.json exist on disk
	var missing_res: Array[String] = []
	for ev_key in events.keys():
		_audit_action_resources(events[ev_key], missing_res)
	_assert(missing_res.is_empty(), "All asset/scene paths in chapter_01.json exist (%s)" % [", ".join(missing_res)])


func _audit_action_resources(actions: Variant, missing_res: Array[String]) -> void:
	if not (actions is Array):
		return
	for step_var in actions:
		if not (step_var is Dictionary):
			continue
		var step: Dictionary = step_var
		for key in ["icon_path", "image", "scene_path"]:
			if step.has(key):
				var p := str(step[key])
				if not p.is_empty() and not ResourceLoader.exists(p) and not FileAccess.file_exists(p):
					missing_res.append(p)
		if step.has("options") and step["options"] is Array:
			for opt in step["options"]:
				if opt is Dictionary and opt.has("actions"):
					_audit_action_resources(opt["actions"], missing_res)
		for br in ["then", "else"]:
			if step.has(br):
				_audit_action_resources(step[br], missing_res)


func _test_scene_instantiation() -> void:
	var scene_paths := [
		MAIN_MENU_SCENE,
		MARKET_SCENE,
		OVERPASS_SCENE,
		WALK_HOME_SCENE,
		END_CARD_SCENE,
		"res://scenes/core/player.tscn",
		"res://scenes/ui/hud_overlay.tscn"
	]
	for sp in scene_paths:
		var packed := ResourceLoader.load(sp) as PackedScene
		_assert(packed != null, "PackedScene loads: %s" % sp)
		if packed:
			var inst := packed.instantiate()
			_assert(inst != null, "PackedScene instantiates cleanly: %s" % sp)
			if inst:
				inst.free()


func _test_main_menu_to_market() -> void:
	GameState.reset_new_game()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	var menu := await _wait_for_scene(MAIN_MENU_SCENE, 5.0)
	_assert(menu != null, "MainMenu scene loaded")
	if not menu:
		return

	await get_tree().process_frame
	await get_tree().process_frame
	var play_btn := menu.get_node_or_null("MenuMargin/TitleCol/BtnCol/PlayBtn") as Button
	_assert(play_btn != null and play_btn.visible and not play_btn.disabled, "PlayBtn ready on MainMenu")
	if not play_btn:
		return

	_auto_advance = true
	play_btn.pressed.emit()
	var market := await _wait_for_scene(MARKET_SCENE, 5.0)
	_assert(market != null, "Clicking Play transitions to ch1_evening_market.tscn")
	if not market:
		return

	_assert(GameState.current_room_path == MARKET_SCENE, "GameState.current_room_path updated to ch1_evening_market.tscn")
	var trans_ok := await _wait_for_transition_done(6.0)
	_assert(trans_ok, "Evening Market title card and entry fade completed")
	# Give _trigger_intro_after_fade a frame to fire and run
	await get_tree().process_frame
	await get_tree().process_frame
	var intro_ok := await _wait_for_dialogue_done(8.0)
	_assert(intro_ok and GameState.has_flag("ch1_market_intro_done"), "ch1_market_intro ran and finished cleanly")


func _test_evening_market_and_transition() -> void:
	var market := get_tree().current_scene
	if not market or market.scene_file_path != MARKET_SCENE:
		return

	var player := market.get_node_or_null("Player")
	var hud := market.get_node_or_null("HudOverlay")
	_assert(player != null and hud != null, "Evening Market has Player and HudOverlay")

	# Test Watch Stall inspection via real InteractableArea
	_auto_advance = true
	var watch_int := market.get_node_or_null("Interactables/WatchStallInteract")
	_assert(watch_int != null, "WatchStallInteract exists in Evening Market")
	if watch_int:
		player.position.x = watch_int.position.x
		watch_int.interact(player)
		_assert(await _wait_for_dialogue_done(8.0), "WatchStallInteract executed ch1_watch_stall cleanly")
		_assert(GameState.has_flag("ch1_inspected_watch_stall"), "ch1_inspected_watch_stall flag set")

	# Test bottleneck rise (68%) via BottleneckTrigger
	var bottleneck_trig := market.get_node_or_null("Triggers/BottleneckTrigger")
	if bottleneck_trig:
		player.position.x = bottleneck_trig.position.x
		bottleneck_trig.body_entered.emit(player)
	else:
		DialogueRunner.start_event(CHAPTER_JSON, "ch1_bottleneck_rise")
	_assert(await _wait_for_dialogue_done(8.0), "ch1_bottleneck_rise executed cleanly")
	_assert(is_equal_approx(GameState.anxiety, 68.0), "Anxiety reached 68% at bottleneck rise")

	# Test steady-breathing anxiety reduction helper
	var pre_breath := GameState.anxiety
	GameState.add_anxiety(-player.breathing_calm_rate * 0.5)
	_assert(GameState.anxiety < pre_breath, "Breathing calm delta lowers anxiety when not frozen")

	# Test bottleneck peak (82% -> 94%) via BottleneckPeakTrigger
	var peak_trig := market.get_node_or_null("Triggers/BottleneckPeakTrigger")
	if peak_trig:
		player.position.x = peak_trig.position.x
		peak_trig.body_entered.emit(player)
	else:
		DialogueRunner.start_event(CHAPTER_JSON, "ch1_bottleneck_peak")
	_assert(await _wait_for_dialogue_done(8.0), "ch1_bottleneck_peak executed cleanly")
	_assert(is_equal_approx(GameState.anxiety, 94.0), "Anxiety spiked to 94% at bottleneck peak")

	# Test shopper bump exit via BumpExitTrigger -> transitions to Overpass Bench
	var bump_trig := market.get_node_or_null("Triggers/BumpExitTrigger")
	if bump_trig:
		player.position.x = bump_trig.position.x
		bump_trig.body_entered.emit(player)
	else:
		player.position.x = 1195.0
		DialogueRunner.start_event(CHAPTER_JSON, "ch1_market_bump_exit")
	var overpass := await _wait_for_scene(OVERPASS_SCENE, 10.0)
	_assert(overpass != null, "ch1_market_bump_exit transitions to ch1_overpass_bench.tscn")
	if overpass:
		_assert(await _wait_for_transition_done(6.0), "Overpass Bench entry fade & Scene 1.2 title card completed")


func _test_overpass_bench_and_transition() -> void:
	var overpass := get_tree().current_scene
	if not overpass or overpass.scene_file_path != OVERPASS_SCENE:
		return

	# Check stairs trigger blocks before meeting Manali
	var stairs_trig := overpass.get_node_or_null("Triggers/StairsExitTrigger")
	var player := overpass.get_node_or_null("Player")
	_assert(stairs_trig != null and player != null, "Overpass has StairsExitTrigger and Player")
	if stairs_trig and player:
		var pre_x: float = player.position.x
		_auto_advance = true
		stairs_trig.body_entered.emit(player)
		await get_tree().process_frame
		_assert(await _wait_for_dialogue_done(5.0), "StairsExitTrigger blocked event ran before meeting Manali")
		player.position.x = pre_x

	# Verify 3 choices exist in ch1_overpass_first_contact and test branch 0 live
	var events := DialogueRunner.load_chapter(CHAPTER_JSON)
	var fc_steps: Array = events.get("ch1_overpass_first_contact", [])
	var choice_step: Dictionary = {}
	for st in fc_steps:
		if st is Dictionary and str(st.get("type", "")) == "choice":
			choice_step = st
			break
	var opts: Array = choice_step.get("options", [])
	_assert(opts.size() == 3, "First Contact has 3 dialogue choice options")

	# Run full Overpass First Contact cutscene picking option 0 ("witty") via FirstContactTrigger
	_auto_advance = true
	_auto_choice_index = 0
	var fc_trig := overpass.get_node_or_null("Triggers/FirstContactTrigger")
	if fc_trig and player:
		player.position.x = fc_trig.position.x
		fc_trig.body_entered.emit(player)
	else:
		DialogueRunner.start_event(CHAPTER_JSON, "ch1_overpass_first_contact")
	_assert(await _wait_for_dialogue_done(25.0), "ch1_overpass_first_contact cutscene completed")
	_assert(GameState.has_flag("ch1_impression_witty") and str(GameState.get_flag("ch1_first_impression", "")) == "witty", "Choice option 0 applied ch1_impression_witty & ch1_first_impression")
	_assert(int(GameState.get_flag("manali_relationship", 0)) >= 1, "Choice increased manali_relationship")
	_assert(GameState.has_flag("ch1_met_manali"), "ch1_met_manali flag set")
	_assert(is_equal_approx(GameState.anxiety, 0.0) and GameState.anxiety_locked_zero, "Anxiety shattered to 0% and locked_zero after peanut")
	_assert(GameState.has_keepsake("peanut_gift"), "Salted Peanut keepsake added")
	_assert(GameState.has_keepsake("torn_bus_ticket"), "Torn Bus Ticket keepsake added")

	var ticket_desc := ""
	for k in GameState.keepsakes:
		if k is Dictionary and str(k.get("id", "")) == "torn_bus_ticket":
			ticket_desc = str(k.get("desc", ""))
	_assert("Don't spam" in ticket_desc, "Torn Bus Ticket preserves \"Don't spam.\" inscription")

	# Verify alternate choice branches (options 1 and 2) execute cleanly too
	if opts.size() >= 3:
		DialogueRunner.start_actions((opts[1] as Dictionary).get("actions", []), "test_choice_1")
		_assert(await _wait_for_dialogue_done(5.0), "Choice option 1 branch executes cleanly")
		DialogueRunner.start_actions((opts[2] as Dictionary).get("actions", []), "test_choice_2")
		_assert(await _wait_for_dialogue_done(5.0), "Choice option 2 branch executes cleanly")

	# Transition down stairs to 9:42 PM Walk Home
	DialogueRunner.start_event(CHAPTER_JSON, "ch1_overpass_stairs_exit")
	var walk_home := await _wait_for_scene(WALK_HOME_SCENE, 8.0)
	_assert(walk_home != null, "ch1_overpass_stairs_exit transitions to ch1_walk_home.tscn")
	if walk_home:
		_assert(await _wait_for_transition_done(6.0), "Walk Home 9:42 PM title card & fade completed")
		await get_tree().process_frame
		await get_tree().process_frame
		_assert(await _wait_for_dialogue_done(8.0) and GameState.has_flag("ch1_walk_home_intro_done"), "ch1_walk_home_intro ran cleanly")


func _test_walk_home_and_end_card() -> void:
	var walk_home := get_tree().current_scene
	if not walk_home or walk_home.scene_file_path != WALK_HOME_SCENE:
		return

	var player := walk_home.get_node_or_null("Player")
	var gate_trig := walk_home.get_node_or_null("Triggers/ApartmentGateTrigger")
	var hud := walk_home.get_node_or_null("HudOverlay")
	_assert(player != null and gate_trig != null and hud != null, "Walk Home has Player, ApartmentGateTrigger, HudOverlay")

	# Verify gate blocks before flyer is inspected
	if gate_trig and player:
		var pre_x: float = player.position.x
		_auto_advance = true
		gate_trig.body_entered.emit(player)
		await get_tree().process_frame
		_assert(await _wait_for_dialogue_done(5.0), "ApartmentGateTrigger blocks exit before flyer inspection")
		player.position.x = pre_x

	# Run Utility Pole flyer + Stalker horror beat + glowing phone push via UtilityPoleInteract
	_flyer_seen_count = 0
	_saw_stalker_visible = false
	_saw_phone_glow = false
	_auto_advance = true
	_auto_close_flyer = true
	var pole_int := walk_home.get_node_or_null("Interactables/UtilityPoleInteract")
	if pole_int and player:
		player.position.x = pole_int.position.x
		pole_int.interact(player)
	else:
		DialogueRunner.start_event(CHAPTER_JSON, "ch1_utility_pole_flyer")
	_assert(await _wait_for_dialogue_done(25.0), "ch1_utility_pole_flyer & horror beat completed")
	_assert(_flyer_seen_count == 1, "Flyer close-up triggered once")
	_assert(str(_last_flyer_data.get("caption", "")).contains("11:30 PM"), "Flyer caption contains 11:30 PM")
	_assert(GameState.has_flag("ch1_flyer_inspected"), "ch1_flyer_inspected flag set")
	_assert(_saw_stalker_visible, "Stalker became visible during horror beat")
	var stalker := walk_home.get_node_or_null("Stalker")
	_assert(stalker != null and not stalker.visible, "Stalker vanished after lamp cutout")
	_assert(_saw_phone_glow, "PhoneGlowLight activated during Manali text beat")

	var found_manali_msg := false
	for th in GameState.phone_threads:
		if th is Dictionary and str(th.get("id", "")) == "manali":
			var msgs: Array = th.get("messages", [])
			for m in msgs:
				if m is Dictionary and str(m.get("time", "")) == "9:44 PM":
					found_manali_msg = true
	_assert(found_manali_msg, "phone_push added Manali thread with 9:44 PM text")

	# Test Phone & Inventory overlays open/close cleanly on HUD
	if hud:
		var phone_ov := hud.get_node_or_null("PhoneOverlay")
		var inv_ov := hud.get_node_or_null("InventoryOverlay")
		if phone_ov:
			phone_ov.open()
			await get_tree().process_frame
			_assert(phone_ov.visible and GameState.modal_open, "PhoneOverlay opens cleanly")
			phone_ov.close()
			_assert(not phone_ov.visible and not GameState.modal_open, "PhoneOverlay closes cleanly")
		if inv_ov:
			inv_ov.open()
			await get_tree().process_frame
			_assert(inv_ov.visible and GameState.modal_open, "InventoryOverlay opens cleanly")
			inv_ov.close()
			_assert(not inv_ov.visible and not GameState.modal_open, "InventoryOverlay closes cleanly")

	# Transition through Apartment Gate via ApartmentGateTrigger to End Card
	if gate_trig and player:
		player.position.x = gate_trig.position.x
		gate_trig.body_entered.emit(player)
	else:
		DialogueRunner.start_event(CHAPTER_JSON, "ch1_apartment_gate_end")
	var end_card := await _wait_for_scene(END_CARD_SCENE, 8.0)
	_assert(end_card != null, "ch1_apartment_gate_end transitions to ch1_end_card.tscn")
	if end_card:
		await get_tree().process_frame
		await get_tree().process_frame
		_assert(GameState.has_flag("ch1_completed"), "ch1_completed flag set")
		var status_lbl := end_card.get_node_or_null("CenterMargin/SummaryCard/VBox/StatusLbl") as Label
		var choices_lbl := end_card.get_node_or_null("CenterMargin/SummaryCard/VBox/StatsBox/ChoicesLbl") as Label
		var keepsakes_row := end_card.get_node_or_null("CenterMargin/SummaryCard/VBox/KeepsakesRow")
		_assert(status_lbl != null and "Chapter 2" in status_lbl.text, "End card displays Chapter 2 coming tomorrow notice")
		_assert(choices_lbl != null and "Witty" in choices_lbl.text, "End card displays First Impression choice")
		_assert(keepsakes_row != null and keepsakes_row.get_child_count() == 2, "End card displays both keepsake cards")


func _test_save_load_round_trip() -> void:
	var save_path := GameState.get_save_path(_test_slot)
	var had_backup := FileAccess.file_exists(save_path)
	var backup_bytes := FileAccess.get_file_as_bytes(save_path) if had_backup else PackedByteArray()

	# Enter Walk Home first so GameState.save_slot(3) saves from a real gameplay room
	GameState.pending_title_card = {}
	GameState.pending_spawn = "from_end"
	get_tree().change_scene_to_file(WALK_HOME_SCENE)
	var pre_save_scene := await _wait_for_scene(WALK_HOME_SCENE, 6.0)
	_assert(pre_save_scene != null, "Entered Walk Home before save test")
	await _wait_for_transition_done(4.0)

	# Set known state and save to slot 3 targeting Walk Home
	GameState.current_room_path = WALK_HOME_SCENE
	GameState.current_location_label = "RESIDENTIAL LANE  ·  9:44 PM"
	GameState.current_objective = "Go inside through your apartment gate"
	GameState.pending_spawn = "from_end"
	GameState.set_flag("qa_roundtrip_marker", "verified_42")
	GameState.set_anxiety(43.5, false)
	GameState.freeze_anxiety(true)
	GameState.set_static_intensity(0.15)

	var saved_ok := GameState.save_slot(_test_slot)
	_assert(saved_ok and GameState.has_save_slot(_test_slot), "GameState.save_slot(3) writes user://save_slot_3.json")

	var summary := GameState.get_save_summary(_test_slot)
	_assert(int(summary.get("keepsake_count", 0)) == 2, "Save summary preserves keepsake_count == 2")

	# Reset state completely and return to MainMenu, then load slot 3 and verify live scene transition + restored state
	GameState.reset_new_game()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	await _wait_for_scene(MAIN_MENU_SCENE, 6.0)
	_assert(GameState.keepsakes.is_empty() and not GameState.has_flag("qa_roundtrip_marker"), "reset_new_game clears keepsakes and flags before load")

	var loaded_mem_ok := GameState.load_slot(_test_slot, false)
	_assert(loaded_mem_ok, "GameState.load_slot(3, false) returns true")
	_assert(is_equal_approx(GameState.anxiety, 43.5) and GameState.anxiety_frozen, "Loaded anxiety (43.5) and anxiety_frozen (true) match saved state")
	_assert(is_equal_approx(GameState.static_intensity, 0.15), "Loaded static_intensity (0.15) matches saved state")
	_assert(GameState.pending_spawn == "from_end", "Loaded pending_spawn matches saved state")
	_assert(str(GameState.get_flag("qa_roundtrip_marker", "")) == "verified_42", "Loaded story_flags match saved marker")
	_assert(GameState.has_keepsake("peanut_gift") and GameState.has_keepsake("torn_bus_ticket"), "Loaded keepsakes match saved keepsakes")
	_assert(GameState.phone_threads.size() >= 2, "Loaded phone_threads preserve Manali + Mom threads")

	GameState.reset_new_game()
	var loaded_ok := GameState.load_slot(_test_slot, true)
	_assert(loaded_ok, "GameState.load_slot(3, true) returns true")
	var restored_scene := await _wait_for_scene(WALK_HOME_SCENE, 6.0)
	_assert(restored_scene != null, "Save/load transitions cleanly back to saved room ch1_walk_home.tscn")
	if restored_scene:
		var p := restored_scene.get_node_or_null("Player") as Node2D
		_assert(p != null and is_equal_approx(p.position.x, 920.0), "Loaded room restores Player spawn_id='from_end' at x=920")

	# Clean up test save slot (restore backup if one existed)
	if had_backup:
		var f := FileAccess.open(save_path, FileAccess.WRITE)
		if f:
			f.store_buffer(backup_bytes)
			f.close()
	else:
		var abs_path := ProjectSettings.globalize_path(save_path)
		if FileAccess.file_exists(save_path):
			DirAccess.remove_absolute(abs_path)
