extends Node

## Windowed screenshot capture script for visual inspection of Noise & Quiet Chapter 1.
## Run non-headless: Godot_v4.8-stable_win64_console.exe --path <proj> --scene res://tools/capture_screenshots.tscn

const OUT_DIR := "C:/Users/Aadarsh/.gemini/antigravity/brain/29d0cab1-d6b3-41a5-babf-cc67a1529db2"
const SCRATCH_DIR := "C:/Users/Aadarsh/.gemini/antigravity/brain/29d0cab1-d6b3-41a5-babf-cc67a1529db2/scratch"

const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"
const MARKET_SCENE := "res://scenes/rooms/ch1_evening_market.tscn"
const OVERPASS_SCENE := "res://scenes/rooms/ch1_overpass_bench.tscn"
const WALK_HOME_SCENE := "res://scenes/rooms/ch1_walk_home.tscn"
const END_CARD_SCENE := "res://scenes/rooms/ch1_end_card.tscn"
const CHAPTER_JSON := "res://data/chapters/chapter_01.json"


func _ready() -> void:
	if get_parent() != get_tree().root:
		call_deferred("_detach_and_run")
	else:
		call_deferred("_capture_all")


func _detach_and_run() -> void:
	reparent(get_tree().root)
	await get_tree().process_frame
	await _capture_all()


func _ensure_dirs() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(SCRATCH_DIR)


func _wait_for_scene(expected_path: String, timeout_sec: float = 8.0) -> Node:
	var elapsed: float = 0.0
	while elapsed < timeout_sec:
		var cs := get_tree().current_scene
		if cs and cs.scene_file_path == expected_path:
			return cs
		await get_tree().process_frame
		elapsed += get_process_delta_time()
	return null


func _wait_seconds(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _save_window_shot(out_path: String) -> void:
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var win_size: Vector2i = DisplayServer.window_get_size()
	var img: Image = get_tree().root.get_texture().get_image()
	if img == null:
		push_error("Failed to capture root viewport image for %s" % out_path)
		return
	if win_size.x > 0 and win_size.y > 0 and img.get_size() != win_size:
		img.resize(win_size.x, win_size.y, Image.INTERPOLATE_NEAREST)
	var err := img.save_png(out_path)
	print("Saved screenshot (%dx%d, err=%d): %s" % [img.get_width(), img.get_height(), err, out_path])


func _capture_all() -> void:
	_ensure_dirs()

	# Mute audio during automated screenshot capture
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)

	# 1. Main Menu (Play screen)
	GameState.reset_new_game()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	var menu := await _wait_for_scene(MAIN_MENU_SCENE)
	if menu:
		await _wait_seconds(0.85)
		await _save_window_shot(OUT_DIR + "/01_main_menu.png")

	# 2. Scene 1.1: The Evening Market (Aadarsh, stalls, string lights, crowd, HUD/Anxiety)
	GameState.reset_new_game()
	GameState.set_flag("ch1_market_intro_done", true)
	GameState.pending_title_card = {}
	get_tree().change_scene_to_file(MARKET_SCENE)
	var market := await _wait_for_scene(MARKET_SCENE)
	if market:
		await _wait_seconds(0.75)
		var player := market.get_node_or_null("Player") as Node2D
		var cam := market.get_node_or_null("CinematicCamera")
		if player:
			player.position = Vector2(330.0, 236.0)
			if player.has_method("set_facing"):
				player.set_facing(1)
		if cam:
			cam.global_position = Vector2(330.0, 135.0)
		GameState.set_anxiety(68.0, false)
		GameState.set_objective("Hold [SPACE] to steady breathing or push past the crowd", "THE EVENING MARKET")
		await _wait_seconds(0.45)
		await _save_window_shot(OUT_DIR + "/02_evening_market.png")

	# 3. Scene 1.2: Overpass Bench (Aadarsh & Manali + Dialogue Box)
	GameState.reset_new_game()
	GameState.set_flag("ch1_met_manali", false)
	GameState.pending_title_card = {}
	get_tree().change_scene_to_file(OVERPASS_SCENE)
	var overpass := await _wait_for_scene(OVERPASS_SCENE)
	if overpass:
		await _wait_seconds(0.75)
		var player := overpass.get_node_or_null("Player")
		var manali := overpass.get_node_or_null("Manali")
		var cam := overpass.get_node_or_null("CinematicCamera")
		var hud := overpass.get_node_or_null("HudOverlay")
		if player:
			player.position = Vector2(324.0, 232.0)
			if player.has_method("set_facing"):
				player.set_facing(1)
			if player.has_method("play_anim"):
				player.play_anim("sit")
		if manali and manali.has_method("set_facing"):
			manali.set_facing(-1)
		if cam and cam.has_method("focus_on"):
			cam.focus_on(338.0, Vector2(1.20, 1.20), 0.0)
		GameState.set_anxiety(74.0, false)
		GameState.freeze_anxiety(true)
		DialogueRunner.start_actions([{
			"type": "say",
			"speaker": "Manali",
			"portrait": "manali",
			"mood": "deadpan",
			"style": "normal",
			"text": "If you're going to pass out, fall to the left. My shoes are new."
		}], "shot_overpass")
		await _wait_seconds(0.85)
		if hud:
			var dlg := hud.get_node_or_null("DialogueUI")
			if dlg and dlg.has_method("_finish_typing"):
				dlg._finish_typing()
		await _wait_seconds(0.25)
		await _save_window_shot(OUT_DIR + "/03_overpass_bench.png")
		DialogueRunner.stop_dialogue()

	# 4. Scene 1.3: The Walk Home 9:42 PM (night street, flickering lamp, utility pole / stalker)
	GameState.reset_new_game()
	GameState.set_flag("ch1_walk_home_intro_done", true)
	GameState.pending_title_card = {}
	get_tree().change_scene_to_file(WALK_HOME_SCENE)
	var walk_home := await _wait_for_scene(WALK_HOME_SCENE)
	if walk_home:
		await _wait_seconds(0.75)
		var player := walk_home.get_node_or_null("Player")
		var stalker := walk_home.get_node_or_null("Stalker")
		var cam := walk_home.get_node_or_null("CinematicCamera")
		if player:
			player.position = Vector2(474.0, 232.0)
			if player.has_method("set_facing"):
				player.set_facing(1)
		if stalker:
			stalker.visible = true
			if stalker.has_method("play_anim"):
				stalker.play_anim("glint")
		if cam and cam.has_method("focus_on"):
			cam.focus_on(565.0, Vector2(1.0, 1.0), 0.0)
		GameState.set_static_intensity(0.18)
		GameState.set_objective("Inspect the utility pole flyer", "RESIDENTIAL LANE  ·  9:42 PM")
		await _wait_seconds(0.4)
		await _save_window_shot(OUT_DIR + "/04_walk_home_942pm.png")

		# Bonus scratch check: Missing Person Flyer Close-up overlay
		DialogueRunner.flyer_requested.emit({
			"image": "res://assets/sprites/ui/flyer_closeup.png",
			"caption": "MISSING PERSON  ·  LAST SEEN NEAR UNDERPASS — 11:30 PM"
		})
		await _wait_seconds(0.25)
		await _save_window_shot(SCRATCH_DIR + "/05_flyer_closeup.png")
		var hud := walk_home.get_node_or_null("HudOverlay")
		if hud:
			var flyer := hud.get_node_or_null("FlyerInspectOverlay")
			if flyer and flyer.has_method("_dismiss"):
				flyer._dismiss()

	# Bonus scratch check: Chapter 1 End Card
	GameState.set_flag("ch1_impression_witty", true)
	GameState.set_flag("ch1_flyer_inspected", true)
	GameState.add_keepsake("peanut_gift", "Salted Peanut", "One single roasted peanut.", "res://assets/sprites/ui/peanut_icon.png")
	GameState.add_keepsake("torn_bus_ticket", "Torn Bus Ticket", "Don't spam.", "res://assets/sprites/ui/bus_ticket_icon.png")
	get_tree().change_scene_to_file(END_CARD_SCENE)
	var end_card := await _wait_for_scene(END_CARD_SCENE)
	if end_card:
		await _wait_seconds(0.95)
		await _save_window_shot(SCRATCH_DIR + "/06_end_card.png")

	print("=== Screenshot Capture Complete ===")
	get_tree().quit(0)
