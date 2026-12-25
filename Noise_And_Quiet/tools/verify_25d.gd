extends Node

## Automated 2.5D runtime verification for movement, shadows, camera tweens,
## dialogue suspension, JSON choreography, and scene loading across all rooms.

var passed: int = 0
var failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		push_error("ASSERT_FAIL: " + msg)


func _ready() -> void:
	GameState.reset_new_game()

	# 1. Verify chapter JSON files & all asset paths
	for json_path in [
		"res://data/chapters/chapter_01_25d.json",
		"res://data/chapters/chapter_03_preview.json"
	]:
		_assert(FileAccess.file_exists(json_path), "Missing JSON: " + json_path)
		var f := FileAccess.open(json_path, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		_assert(parsed is Dictionary and parsed.has("events"), "Valid JSON events in " + json_path)

	# 2. Verify MainMenu -> PLAY scene reference + all 3D room scenes instantiate
	for scene_path in [
		"res://scenes/ui/main_menu.tscn",
		"res://scenes/rooms3d/ch1_market_overpass_3d.tscn",
		"res://scenes/rooms3d/ch1_walk_home_3d.tscn",
		"res://scenes/rooms3d/ch3_rooftop_3d.tscn",
		"res://scenes/rooms/ch1_end_card.tscn"
	]:
		var packed := ResourceLoader.load(scene_path) as PackedScene
		_assert(packed != null, "Load PackedScene: " + scene_path)
		if packed:
			var inst := packed.instantiate()
			_assert(inst != null, "Instantiate: " + scene_path)
			add_child(inst)
			await get_tree().process_frame

			if scene_path.ends_with("_3d.tscn"):
				var player := inst.get_node_or_null("Player") as CharacterBody3D
				_assert(player != null, "Player CharacterBody3D in " + scene_path)
				if player:
					var spr := player.get_node_or_null("AnimatedSprite3D") as AnimatedSprite3D
					_assert(spr != null, "Player AnimatedSprite3D exists")
					if spr:
						_assert(spr.shaded, "AnimatedSprite3D shaded == true")
						_assert(spr.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD, "AnimatedSprite3D alpha_cut == DISCARD")
						_assert(spr.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "AnimatedSprite3D cast_shadow == ON")
						_assert(spr.sprite_frames != null and spr.sprite_frames.has_animation("walk"), "Player walk animation loaded")

				var sun := inst.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
				_assert(sun != null and sun.shadow_enabled, "DirectionalLight3D with shadow_enabled in " + scene_path)
				var env := inst.get_node_or_null("WorldEnvironment") as WorldEnvironment
				_assert(env != null and env.environment != null, "WorldEnvironment configured in " + scene_path)
				var cam := inst.get_node_or_null("Camera3D") as Camera3D
				_assert(cam != null and cam.fov <= 30.0, "Low-FOV Camera3D (<=30 deg) in " + scene_path)

				# Check 2.5D architecture & cutscene camera tween + dialogue suspension in room 1
				if scene_path.ends_with("ch1_market_overpass_3d.tscn"):
					var csg := inst.get_node_or_null("Architecture/MarketSidewalk") as CSGBox3D
					_assert(csg != null and csg.use_collision, "CSGBox3D walkable ground in MarketOverpassRoom")
					# Test camera tween focus & reset
					var start_fov: float = cam.fov
					cam.focus_on_x(10.0, 20.0, 0.15)
					await get_tree().create_timer(0.22).timeout
					_assert(absf(cam.fov - 20.0) < 0.6, "Camera3D focus tween reached target FOV 20.0")
					cam.reset_focus(0.15)
					await get_tree().create_timer(0.22).timeout
					_assert(absf(cam.fov - start_fov) < 0.6, "Camera3D reset tween restored base FOV")

					# Test movement + dialogue movement suspension
					DialogueRunner.stop_dialogue()
					GameState.modal_open = false
					GameState.is_transitioning = false
					Input.action_press("move_right")
					for _k in range(8):
						await get_tree().physics_frame
					Input.action_release("move_right")
					var moved_x: float = player.position.x
					_assert(moved_x > 2.45, "Player moved right on 3D sidewalk (x=%.2f)" % moved_x)

					DialogueRunner.start_event("res://data/chapters/chapter_01_25d.json", "ch1_tea_shop")
					await get_tree().process_frame
					_assert(DialogueRunner.is_active, "DialogueRunner active during ch1_tea_shop")
					var locked_x: float = player.position.x
					Input.action_press("move_right")
					for _k in range(6):
						await get_tree().physics_frame
					Input.action_release("move_right")
					_assert(absf(player.position.x - locked_x) < 0.02, "Dialogue suspends Player3D movement")
					DialogueRunner.stop_dialogue()

			inst.queue_free()
			await get_tree().process_frame

	print("VERIFY_25D_RESULTS: passed=%d failed=%d" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
