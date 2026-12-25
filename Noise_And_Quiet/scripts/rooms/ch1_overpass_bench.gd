extends Node2D

## Scene 1.2 — First Contact: quiet overpass stone ledge overlooking distant market lights,
## drifting pixel leaves, Manali on the bench, choreographed molar speech & Torn Bus Ticket.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

const CHAPTER_FILE := "res://data/chapters/chapter_01.json"
const ROOM_WIDTH := 720

@onready var ground_tiles: Node2D = $GroundTiles
@onready var railing_tiles: Node2D = $RailingTiles
@onready var leaves_layer: Node2D = $DriftingLeaves
@onready var bench_ticket: Sprite2D = $BenchTicketVisual
@onready var bench_after_interact: Area2D = $Interactables/BenchAfterInteract
@onready var manali: Node2D = $Manali
@onready var bystander1: Node2D = $Bystander1
@onready var bystander2: Node2D = $Bystander2
@onready var player: CharacterBody2D = $Player
@onready var lamp_light: PointLight2D = $LampLight

var _leaves: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _crunch_timer: float = 1.6
var _light_time: float = 0.0
var _base_lamp_energy: float = 1.35


func _ready() -> void:
	add_to_group("OverpassRoom")
	_rng.seed = 1209
	if lamp_light:
		_base_lamp_energy = lamp_light.energy
	GameState.current_chapter = "Chapter 1: Noise & Quiet"
	GameState.current_room_path = "res://scenes/rooms/ch1_overpass_bench.tscn"

	_build_ground_and_railing()
	_setup_leaves()
	_place_spawn_and_restore_flags()

	DialogueRunner.load_chapter(CHAPTER_FILE)
	DialogueRunner.dialogue_finished.connect(_on_dialogue_finished)
	GameState.flag_changed.connect(_on_flag_changed)

	AudioManager.resume_audio_channels()
	AudioManager.stop_ambient("lamp_buzz", 0.2)

	if GameState.has_flag("ch1_met_manali"):
		AudioManager.play_music("market_guitar_bright", 0.8, -4.5)
		AudioManager.play_ambient("crickets", -18.0, 0.7)
		GameState.set_objective("Head down the overpass stairs toward home", "MARKET OVERPASS")
	else:
		AudioManager.stop_music(0.4)
		AudioManager.play_ambient("bazaar_crowd", -22.0, 0.8)
		AudioManager.play_ambient("crickets", -19.0, 0.8)
		if GameState.anxiety < 60.0 and not GameState.anxiety_locked_zero:
			GameState.set_anxiety(74.0, false)
		GameState.set_objective("Walk toward the park bench to catch your breath", "MARKET OVERPASS")


func _build_ground_and_railing() -> void:
	var ground_tex := SpriteSheetHelper.load_texture_safe(
		"res://assets/backgrounds/market_ground.png", 64, 48, Color(0.42, 0.34, 0.34, 1.0)
	)
	var tile_count: int = int(ceil(float(ROOM_WIDTH) / 64.0)) + 1
	for i in range(tile_count):
		var g_spr := Sprite2D.new()
		g_spr.texture = ground_tex
		g_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		g_spr.centered = false
		g_spr.position = Vector2(i * 64.0, 222.0)
		ground_tiles.add_child(g_spr)

	var rail_tex := SpriteSheetHelper.load_texture_safe(
		"res://assets/sprites/props/overpass_railing.png", 64, 32, Color(0.2, 0.2, 0.28, 1.0)
	)
	for i in range(10):
		var r_spr := Sprite2D.new()
		r_spr.texture = rail_tex
		r_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		r_spr.centered = false
		r_spr.position = Vector2(i * 64.0, 192.0)
		railing_tiles.add_child(r_spr)


func _setup_leaves() -> void:
	for i in range(18):
		_leaves.append({
			"x": _rng.randf_range(0.0, float(ROOM_WIDTH)),
			"y": _rng.randf_range(168.0, 248.0),
			"vx": _rng.randf_range(-22.0, -10.0),
			"vy": _rng.randf_range(2.0, 8.0),
			"phase": _rng.randf_range(0.0, TAU),
			"col": Color(0.76, 0.52, 0.30, 0.82) if i % 2 == 0 else Color(0.58, 0.38, 0.28, 0.78)
		})


func _place_spawn_and_restore_flags() -> void:
	bench_ticket.visible = false
	bystander1.visible = false
	bystander2.visible = false

	var met_manali: bool = GameState.has_flag("ch1_met_manali")
	manali.visible = not met_manali
	_set_bench_after_enabled(met_manali)

	if GameState.pending_spawn == "from_walk_home":
		player.position = Vector2(610.0, 232.0)
		player.set_facing(-1)
	else:
		player.position = Vector2(114.0, 232.0)
		player.set_facing(1)


func _set_bench_after_enabled(enabled: bool) -> void:
	if not bench_after_interact:
		return
	bench_after_interact.monitoring = enabled
	bench_after_interact.monitorable = enabled
	bench_after_interact.visible = enabled


func _on_flag_changed(flag_name: String, value: Variant) -> void:
	if flag_name == "ch1_met_manali" and bool(value):
		_set_bench_after_enabled(true)


func show_bench_ticket(vis: bool) -> void:
	if bench_ticket:
		bench_ticket.visible = vis
		if vis:
			AudioManager.play_sfx("ui_blip", 0.04, -10.0)


func _on_dialogue_finished(_event_id: String) -> void:
	if player and player.has_method("clear_cutscene_anim"):
		player.clear_cutscene_anim()


func _process(delta: float) -> void:
	_light_time += delta
	if lamp_light:
		lamp_light.energy = _base_lamp_energy + 0.05 * sin(_light_time * 2.2)

	# Ambient peanut crunch while Manali sits eating before first contact
	if manali and manali.visible and not DialogueRunner.is_active and not GameState.has_flag("ch1_met_manali") and not GameState.is_transitioning:
		_crunch_timer -= delta
		if _crunch_timer <= 0.0:
			_crunch_timer = _rng.randf_range(2.8, 4.4)
			AudioManager.play_sfx("peanut_crunch", 0.08, -10.0)

	for leaf in _leaves:
		leaf["x"] = float(leaf["x"]) + float(leaf["vx"]) * delta
		leaf["y"] = float(leaf["y"]) + (float(leaf["vy"]) + sin(_light_time * 3.0 + float(leaf["phase"])) * 4.0) * delta
		if float(leaf["x"]) < -8.0:
			leaf["x"] = float(ROOM_WIDTH) + 8.0
		if float(leaf["y"]) > 256.0:
			leaf["y"] = _rng.randf_range(160.0, 195.0)
	if leaves_layer:
		leaves_layer.queue_redraw()


func _on_drifting_leaves_draw() -> void:
	for leaf in _leaves:
		var pos := Vector2(round(float(leaf["x"])), round(float(leaf["y"])))
		leaves_layer.draw_rect(Rect2(pos, Vector2(3, 1)), leaf["col"])
		leaves_layer.draw_rect(Rect2(pos + Vector2(1, 1), Vector2(2, 1)), leaf["col"])
