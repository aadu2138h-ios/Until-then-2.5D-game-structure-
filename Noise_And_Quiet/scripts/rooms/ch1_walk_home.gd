extends Node2D

## Scene 1.3 — The Walk Home (9:42 PM): cold slate-blue residential street,
## flickering streetlamp, mandatory Missing Person Flyer inspection, Stalker horror beat,
## 0.5s blackout + deadbolt SNAP, glowing phone, and stretching utility pole shadow.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

const CHAPTER_FILE := "res://data/chapters/chapter_01.json"
const ROOM_WIDTH := 1080
const NIGHT_MODULATE := Color(0.44, 0.54, 0.74, 1.0)
const BLACKOUT_MODULATE := Color(0.05, 0.06, 0.10, 1.0)

@onready var ground_tiles: Node2D = $GroundTiles
@onready var room_lighting: CanvasModulate = $RoomLighting
@onready var lamp1_light: PointLight2D = $Lamp1Light
@onready var flicker_light: PointLight2D = $FlickerLight
@onready var phone_glow_light: PointLight2D = $PhoneGlowLight
@onready var pole_shadow: Polygon2D = $PoleShadow
@onready var stalker: Node2D = $Stalker
@onready var vans_interact: Area2D = $Interactables/VansInteract
@onready var player: CharacterBody2D = $Player

var _phone_active: bool = false
var _shadow_tween: Tween = null


func _ready() -> void:
	add_to_group("WalkHomeRoom")
	GameState.current_chapter = "Chapter 1: Noise & Quiet"
	GameState.current_room_path = "res://scenes/rooms/ch1_walk_home.tscn"
	GameState.freeze_anxiety(false)
	GameState.lock_anxiety_zero(false)
	GameState.set_anxiety(0.0, false)
	GameState.set_static_intensity(0.0)

	_build_ground()
	_setup_initial_state()

	DialogueRunner.load_chapter(CHAPTER_FILE)
	DialogueRunner.dialogue_finished.connect(_on_dialogue_finished)
	GameState.flag_changed.connect(_on_flag_changed)

	AudioManager.resume_audio_channels()
	AudioManager.stop_music(0.15)
	AudioManager.stop_ambient("bazaar_crowd", 0.2)
	AudioManager.play_ambient("crickets", -14.0, 0.6)
	AudioManager.play_ambient("lamp_buzz", -15.0, 0.6)

	if GameState.has_flag("ch1_flyer_inspected"):
		GameState.set_objective("Go inside through your apartment gate", "RESIDENTIAL LANE  ·  9:44 PM")
	else:
		GameState.set_objective("Walk home toward your apartment gate", "RESIDENTIAL LANE  ·  9:42 PM")

	if not GameState.has_flag("ch1_walk_home_intro_done"):
		_trigger_intro_after_fade()


func _build_ground() -> void:
	var asp_tex := SpriteSheetHelper.load_texture_safe(
		"res://assets/backgrounds/asphalt_ground.png", 64, 48, Color(0.08, 0.11, 0.16, 1.0)
	)
	var tile_count: int = int(ceil(float(ROOM_WIDTH) / 64.0)) + 1
	for i in range(tile_count):
		var a_spr := Sprite2D.new()
		a_spr.texture = asp_tex
		a_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		a_spr.centered = false
		a_spr.position = Vector2(i * 64.0, 222.0)
		ground_tiles.add_child(a_spr)


func _setup_initial_state() -> void:
	room_lighting.color = NIGHT_MODULATE
	stalker.visible = false
	phone_glow_light.enabled = false
	_set_pole_shadow_normal()

	var inspected := GameState.has_flag("ch1_flyer_inspected")
	_set_vans_interact_enabled(not inspected)

	if GameState.pending_spawn == "from_end":
		player.position = Vector2(920.0, 232.0)
		player.set_facing(-1)
	else:
		player.position = Vector2(82.0, 232.0)
		player.set_facing(1)


func _set_vans_interact_enabled(enabled: bool) -> void:
	if not vans_interact:
		return
	vans_interact.monitoring = enabled
	vans_interact.monitorable = enabled
	vans_interact.visible = enabled


func _on_flag_changed(flag_name: String, value: Variant) -> void:
	if flag_name == "ch1_flyer_inspected" and bool(value):
		_set_vans_interact_enabled(false)


func _trigger_intro_after_fade() -> void:
	while GameState.is_transitioning:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if GameState.has_flag("ch1_walk_home_intro_done") or DialogueRunner.is_active:
		return
	GameState.set_flag("ch1_walk_home_intro_done", true)
	DialogueRunner.start_event(CHAPTER_FILE, "ch1_walk_home_intro")


func _on_dialogue_finished(_event_id: String) -> void:
	if player and player.has_method("clear_cutscene_anim"):
		player.clear_cutscene_anim()


func trigger_horror_spike() -> void:
	AudioManager.set_lamp_buzz_spike(true)


func trigger_lamp_cutout_and_vanish() -> void:
	if flicker_light and flicker_light.has_method("trigger_cutout"):
		flicker_light.trigger_cutout(0.55)
	room_lighting.color = BLACKOUT_MODULATE
	if lamp1_light:
		lamp1_light.energy = 0.08

	await get_tree().create_timer(0.22).timeout
	if not is_inside_tree():
		return
	if stalker:
		stalker.visible = false
	AudioManager.play_sfx("deadbolt_snap", 0.0, 0.0)

	await get_tree().create_timer(0.50).timeout
	if not is_inside_tree():
		return
	room_lighting.color = NIGHT_MODULATE
	if lamp1_light:
		lamp1_light.energy = 1.05
	AudioManager.resume_audio_channels()
	AudioManager.set_lamp_buzz_spike(false)
	AudioManager.play_ambient("crickets", -14.0, 0.4)
	AudioManager.play_ambient("lamp_buzz", -14.5, 0.25)


func activate_phone_glow_and_shadow(active: bool) -> void:
	_phone_active = active
	if phone_glow_light:
		phone_glow_light.enabled = active
		if active and player:
			phone_glow_light.global_position = player.global_position + Vector2(8.0 * player.facing, -34.0)

	if active:
		_stretch_pole_shadow()


func _set_pole_shadow_normal() -> void:
	if not pole_shadow:
		return
	pole_shadow.polygon = PackedVector2Array([
		Vector2(481, 232),
		Vector2(489, 232),
		Vector2(468, 246),
		Vector2(458, 246),
	])


func _stretch_pole_shadow() -> void:
	if not pole_shadow:
		return
	if _shadow_tween and _shadow_tween.is_valid():
		_shadow_tween.kill()
	# Stretch impossibly long behind Aadarsh across the edge of the viewport
	var start_poly := PackedVector2Array([
		Vector2(481, 232),
		Vector2(489, 232),
		Vector2(468, 246),
		Vector2(458, 246),
	])
	var end_poly := PackedVector2Array([
		Vector2(481, 232),
		Vector2(489, 232),
		Vector2(290, 268),
		Vector2(240, 268),
	])
	pole_shadow.polygon = start_poly
	_shadow_tween = create_tween()
	_shadow_tween.tween_method(func(t: float):
		var cur := PackedVector2Array()
		for i in range(4):
			cur.append(start_poly[i].lerp(end_poly[i], t))
		pole_shadow.polygon = cur
	, 0.0, 1.0, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _process(_delta: float) -> void:
	if _phone_active and phone_glow_light and player:
		phone_glow_light.global_position = player.global_position + Vector2(8.0 * player.facing, -34.0)
