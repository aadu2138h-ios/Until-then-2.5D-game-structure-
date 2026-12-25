extends Node3D

## 2.5D Scene 1.3 — The Walk Home (9:42 PM): cold slate-blue residential street,
## glossy wet night asphalt, FlickerLight3D alley bulb, mandatory Utility Pole Missing Flyer,
## Stalker between parked vans -> 0.55s cutout + deadbolt SNAP + smoke vanish -> glowing blue phone & stretching pole shadow.

const CHAPTER_FILE := "res://data/chapters/chapter_01_25d.json"

@onready var sun_light: DirectionalLight3D = $SunLight
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var chemist_light: OmniLight3D = $Lights/ChemistLampLight
@onready var compound_light: OmniLight3D = $Lights/CompoundLampLight
@onready var flicker_light: OmniLight3D = $Lights/FlickerLight
@onready var porch_light: OmniLight3D = $Lights/ApartmentPorchLight
@onready var phone_glow_light: OmniLight3D = $Lights/PhoneGlowLight
@onready var pole_shadow_strip: CSGBox3D = $Geometry/StretchingPoleShadow
@onready var stalker: Node3D = $Stalker
@onready var vans_interact: Area3D = $Interactables/VansInteract
@onready var player: CharacterBody3D = $Player

var _phone_active: bool = false
var _shadow_tween: Tween = null


func _ready() -> void:
	add_to_group("WalkHomeRoom")
	GameState.current_chapter = "Chapter 1: Noise & Quiet"
	GameState.current_room_path = "res://scenes/rooms3d/ch1_walk_home_3d.tscn"
	GameState.freeze_anxiety(false)
	GameState.lock_anxiety_zero(false)
	GameState.set_anxiety(0.0, false)
	GameState.set_static_intensity(0.0)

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


func _setup_initial_state() -> void:
	if stalker:
		stalker.visible = false
	if phone_glow_light:
		phone_glow_light.visible = false
	_reset_pole_shadow()

	var inspected := GameState.has_flag("ch1_flyer_inspected")
	_set_vans_interact_enabled(not inspected)

	if GameState.pending_spawn == "from_end":
		player.position = Vector3(23.5, 0.0, 0.2)
		player.set_facing(-1)
	else:
		player.position = Vector3(2.8, 0.0, 0.25)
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


func trigger_lamp_cutout_blackout() -> void:
	if flicker_light and flicker_light.has_method("trigger_cutout"):
		flicker_light.trigger_cutout(0.55)
	if sun_light:
		sun_light.light_energy = 0.12
	if world_env and world_env.environment:
		world_env.environment.ambient_light_energy = 0.08
	if chemist_light:
		chemist_light.light_energy = 0.35
	if compound_light:
		compound_light.light_energy = 0.25

	await get_tree().create_timer(0.22).timeout
	if not is_inside_tree():
		return
	AudioManager.play_sfx("deadbolt_snap", 0.0, 0.0)

	await get_tree().create_timer(0.52).timeout
	if not is_inside_tree():
		return
	if sun_light:
		sun_light.light_energy = 0.62
	if world_env and world_env.environment:
		world_env.environment.ambient_light_energy = 0.42
	if chemist_light:
		chemist_light.light_energy = 1.9
	if compound_light:
		compound_light.light_energy = 1.4
	AudioManager.resume_audio_channels()
	AudioManager.set_lamp_buzz_spike(false)
	AudioManager.play_ambient("crickets", -14.0, 0.4)
	AudioManager.play_ambient("lamp_buzz", -14.5, 0.25)


func activate_phone_glow_and_shadow(active: bool) -> void:
	_phone_active = active
	if phone_glow_light:
		phone_glow_light.visible = active
		if active and player:
			phone_glow_light.global_position = player.global_position + Vector3(-0.35, 1.35, 0.35)
	if active:
		_stretch_pole_shadow()


func _reset_pole_shadow() -> void:
	if not pole_shadow_strip:
		return
	pole_shadow_strip.size = Vector3(1.1, 0.02, 0.38)
	pole_shadow_strip.position = Vector3(18.5, 0.012, -0.35)


func _stretch_pole_shadow() -> void:
	if not pole_shadow_strip:
		return
	if _shadow_tween and _shadow_tween.is_valid():
		_shadow_tween.kill()
	_shadow_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_shadow_tween.tween_property(pole_shadow_strip, "size", Vector3(6.8, 0.02, 0.52), 1.6)
	_shadow_tween.tween_property(pole_shadow_strip, "position", Vector3(15.6, 0.012, 0.15), 1.6)


func _process(_delta: float) -> void:
	if _phone_active and phone_glow_light and player:
		phone_glow_light.global_position = player.global_position + Vector3(0.32 * player.facing, 1.35, 0.35)
