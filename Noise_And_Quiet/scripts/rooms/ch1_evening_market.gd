extends Node2D

## Scene 1.1 — The Evening Market: crowded dusk bazaar, stalls, crowd clusters,
## rising public anxiety (68% -> 82% -> 94%), and shopper-bump exit to the overpass.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

const CHAPTER_FILE := "res://data/chapters/chapter_01.json"
const ROOM_WIDTH := 1320

@onready var ground_tiles: Node2D = $GroundTiles
@onready var string_lights_layer: Node2D = $StringLightsLayer
@onready var player: CharacterBody2D = $Player
@onready var bump_shopper: Node2D = $BumpShopper

var _light_time: float = 0.0
var _string_sprites: Array[Sprite2D] = []
var _stall_lights: Array[PointLight2D] = []


func _ready() -> void:
	add_to_group("EveningMarket")
	GameState.current_chapter = "Chapter 1: Noise & Quiet"
	GameState.current_room_path = "res://scenes/rooms/ch1_evening_market.tscn"
	GameState.set_static_intensity(0.0)
	GameState.freeze_anxiety(false)
	GameState.lock_anxiety_zero(false)

	_build_ground_and_lights()
	_place_spawn()

	DialogueRunner.load_chapter(CHAPTER_FILE)
	DialogueRunner.dialogue_finished.connect(_on_dialogue_finished)

	AudioManager.resume_audio_channels()
	AudioManager.stop_ambient("lamp_buzz", 0.2)
	AudioManager.stop_ambient("crickets", 0.2)
	AudioManager.play_music("market_guitar", 0.8, -4.5)
	AudioManager.play_ambient("bazaar_crowd", -11.5, 0.7)

	GameState.set_objective("Walk through the market toward the overpass", "THE EVENING MARKET")

	if not GameState.has_flag("ch1_market_intro_done"):
		_trigger_intro_after_fade()


func _build_ground_and_lights() -> void:
	var ground_tex := SpriteSheetHelper.load_texture_safe(
		"res://assets/backgrounds/market_ground.png", 64, 48, Color(0.45, 0.35, 0.32, 1.0)
	)
	var tile_count: int = int(ceil(float(ROOM_WIDTH) / 64.0)) + 1
	for i in range(tile_count):
		var g_spr := Sprite2D.new()
		g_spr.texture = ground_tex
		g_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		g_spr.centered = false
		g_spr.position = Vector2(i * 64.0, 222.0)
		ground_tiles.add_child(g_spr)

	var lights_tex := SpriteSheetHelper.load_texture_safe(
		"res://assets/sprites/props/string_lights.png", 160, 32, Color(1.0, 0.82, 0.4, 0.0)
	)
	var swag_count: int = int(ceil(float(ROOM_WIDTH) / 160.0)) + 1
	for i in range(swag_count):
		var l_spr := Sprite2D.new()
		l_spr.texture = lights_tex
		l_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		l_spr.centered = false
		l_spr.position = Vector2(i * 160.0, 46.0)
		string_lights_layer.add_child(l_spr)
		_string_sprites.append(l_spr)

	for child in $Lights.get_children():
		if child is PointLight2D:
			_stall_lights.append(child as PointLight2D)


func _place_spawn() -> void:
	if bump_shopper:
		bump_shopper.visible = false
	if GameState.pending_spawn == "from_overpass":
		player.position = Vector2(1130.0, 236.0)
		player.set_facing(-1)
	else:
		player.position = Vector2(88.0, 236.0)
		player.set_facing(1)


func _trigger_intro_after_fade() -> void:
	while GameState.is_transitioning:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if GameState.has_flag("ch1_market_intro_done") or DialogueRunner.is_active:
		return
	GameState.set_flag("ch1_market_intro_done", true)
	DialogueRunner.start_event(CHAPTER_FILE, "ch1_market_intro")


func _on_dialogue_finished(_event_id: String) -> void:
	if player and player.has_method("clear_cutscene_anim"):
		player.clear_cutscene_anim()


func _process(delta: float) -> void:
	_light_time += delta
	for i in range(_string_sprites.size()):
		var spr := _string_sprites[i]
		spr.modulate.a = 0.88 + 0.12 * sin(_light_time * 2.4 + float(i) * 0.9)
	for i in range(_stall_lights.size()):
		var l := _stall_lights[i]
		l.energy = 0.92 + 0.10 * sin(_light_time * 3.1 + float(i) * 1.4)
