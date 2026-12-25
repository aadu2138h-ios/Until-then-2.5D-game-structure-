extends Node3D

## 2.5D Room Script for Chapter 3 Preview (Behind Closed Walls — 10:15 PM Blackout Rooftop).
## Uses map_rooftop.png, dual phone flashlight OmniLight3Ds, Manali flashlight_walk,
## and floodlight power restoration revealing the closed-door shadow silhouette.

const CHAPTER_FILE := "res://data/chapters/chapter_03_preview.json"
const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

@onready var player: CharacterBody3D = $Player
@onready var cam: Camera3D = $Camera3D
@onready var map_sprite: Sprite3D = $Backdrop/RooftopBackdrop
@onready var manali: Node3D = $Manali
@onready var sun_light: DirectionalLight3D = $DirectionalLight3D
@onready var stairwell_light: OmniLight3D = $Lights/StairwellLight
@onready var shed_light: OmniLight3D = $Lights/ShedLight
@onready var phone_light_a: OmniLight3D = $Lights/PhoneLightAadarsh
@onready var phone_light_b: OmniLight3D = $Lights/PhoneLightManali
@onready var flood_light: OmniLight3D = $Lights/FloodLight
@onready var door_shadow_silhouette: MeshInstance3D = $Architecture/DoorShadowSilhouette

var _power_restored: bool = false


func _ready() -> void:
	GameState.current_chapter = "Chapter 3 Preview: Behind Closed Walls"
	GameState.current_room_path = scene_file_path
	GameState.set_anxiety(0.0, false, true)
	GameState.set_static_intensity(0.0)

	_setup_backdrop()

	if player:
		player.min_x = 1.6
		player.max_x = 26.2
		player.min_z = -0.85
		player.max_z = 1.1
		player.footstep_sfx = "footstep_asphalt"
		if player.has_method("set_flashlight"):
			player.set_flashlight(true)

	if flood_light:
		flood_light.visible = false
	if door_shadow_silhouette:
		door_shadow_silhouette.visible = false

	if cam and cam.has_method("reset_focus"):
		cam.reset_focus(0.0)

	AudioManager.resume_audio_channels()
	AudioManager.play_music("quiet_piano", 1.2, -5.0)
	AudioManager.play_ambient("crickets", -15.0, 0.8)

	if not GameState.has_flag("ch3_seen_rooftop_intro"):
		GameState.set_flag("ch3_seen_rooftop_intro", true)
		await get_tree().create_timer(0.35).timeout
		if is_inside_tree() and not DialogueRunner.is_active:
			DialogueRunner.start_event(CHAPTER_FILE, "ch3_rooftop_intro")


func _setup_backdrop() -> void:
	if map_sprite:
		map_sprite.texture = SpriteSheetHelper.load_texture_safe(
			"res://assets/environments/map_rooftop.png", 1024, 256, Color(0.07, 0.08, 0.14, 1.0)
		)
		map_sprite.shaded = true
		map_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST


func _process(_delta: float) -> void:
	if not _power_restored and player and phone_light_a:
		phone_light_a.global_position = Vector3(player.global_position.x + 0.35 * float(player.facing), player.global_position.y + 1.2, 0.35)
	if not _power_restored and manali and phone_light_b:
		phone_light_b.global_position = Vector3(manali.global_position.x - 0.35, manali.global_position.y + 1.2, 0.35)


func set_power_restored(restored: bool) -> void:
	_power_restored = restored
	if player and player.has_method("set_flashlight"):
		player.set_flashlight(not restored)
	if flood_light:
		flood_light.visible = restored
	if stairwell_light:
		stairwell_light.light_energy = 4.2 if restored else 1.2
	if shed_light:
		shed_light.light_energy = 3.6 if restored else 1.1
	if phone_light_a:
		phone_light_a.visible = not restored
	if phone_light_b:
		phone_light_b.visible = not restored
	if sun_light:
		sun_light.light_color = Color(0.95, 0.97, 1.0) if restored else Color(0.42, 0.50, 0.75)
		sun_light.light_energy = 1.6 if restored else 0.34
	if door_shadow_silhouette:
		door_shadow_silhouette.visible = restored
		if restored:
			await get_tree().create_timer(1.25).timeout
			if is_inside_tree() and door_shadow_silhouette:
				door_shadow_silhouette.visible = false
