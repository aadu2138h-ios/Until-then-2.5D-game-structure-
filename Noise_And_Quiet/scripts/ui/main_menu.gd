extends Control

## 1280x720 Until-Then-inspired Main Menu with HD dusk plate, volumetric god rays,
## wet puddle reflections, foreground branches/cables, 64x96 Aadarsh, and letterbox framing.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")
const UITheme := preload("res://scripts/ui/ui_theme_helper.gd")

const FIRST_ROOM_PATH: String = "res://scenes/rooms3d/ch1_market_overpass_3d.tscn"
const CH3_PREVIEW_PATH: String = "res://scenes/rooms3d/ch3_rooftop_3d.tscn"

@onready var bg_plate: TextureRect = $Backdrop/BgPlate
@onready var wet_puddles_rect: ColorRect = $Backdrop/WetPuddlesRect
@onready var hero_shadow: Sprite2D = $Backdrop/HeroShadow
@onready var hero_sprite: AnimatedSprite2D = $Backdrop/HeroPreview
@onready var god_rays_rect: ColorRect = $Backdrop/GodRaysRect
@onready var fg_cables_rect: TextureRect = $Backdrop/FgCablesRect
@onready var atmosphere_rect: ColorRect = $AtmosphereRect

@onready var eyebrow_lbl: Label = $MenuMargin/TitleCol/EyebrowLbl
@onready var title_shadow: Label = $MenuMargin/TitleCol/TitleWrap/TitleShadow
@onready var title_lbl: Label = $MenuMargin/TitleCol/TitleWrap/TitleLbl
@onready var subtitle_lbl: Label = $MenuMargin/TitleCol/SubtitleLbl

@onready var play_btn: Button = $MenuMargin/TitleCol/BtnCol/PlayBtn
@onready var continue_btn: Button = $MenuMargin/TitleCol/BtnCol/ContinueBtn
@onready var ch3_btn: Button = $MenuMargin/TitleCol/BtnCol/Ch3Btn
@onready var settings_btn: Button = $MenuMargin/TitleCol/BtnCol/SettingsBtn
@onready var quit_btn: Button = $MenuMargin/TitleCol/BtnCol/QuitBtn
@onready var footer_lbl: Label = $FooterLbl

@onready var settings_overlay: Control = $PauseSettingsOverlay
@onready var fader: ColorRect = $FadeOverlay

var _time: float = 0.0
var _motes: Array[Dictionary] = []
var _motes_layer: Control = null
var _atmo_mat: ShaderMaterial = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 9421
	GameState.is_transitioning = false
	GameState.modal_open = false
	get_tree().paused = false
	DialogueRunner.stop_dialogue()

	_setup_backdrop()
	_setup_motes()
	_apply_styles()
	_connect_buttons()
	_refresh_continue_state()

	AudioManager.resume_audio_channels()
	AudioManager.stop_ambient("", 0.3)
	AudioManager.play_music("market_guitar", 0.8, -5.0)

	fader.visible = true
	fader.color = Color(0, 0, 0, 1.0)
	var tw := create_tween()
	tw.tween_property(fader, "color:a", 0.0, 0.55)
	tw.tween_callback(func(): fader.visible = false)

	play_btn.grab_focus()


func _setup_backdrop() -> void:
	bg_plate.texture = SpriteSheetHelper.load_texture_safe(
		"res://assets/backgrounds/ref_main_menu.png", 1344, 756, Color(0.24, 0.14, 0.25, 1.0)
	)
	if ResourceLoader.exists("res://assets/backgrounds/fg_cables_branches.png"):
		fg_cables_rect.texture = ResourceLoader.load("res://assets/backgrounds/fg_cables_branches.png") as Texture2D
	else:
		fg_cables_rect.texture = SpriteSheetHelper.load_texture_safe(
			"res://assets/backgrounds/foreground_wires.png", 1344, 756, Color(0, 0, 0, 0)
		)

	hero_shadow.texture = SpriteSheetHelper.load_texture_safe(
		"res://assets/sprites/props/shadow_blob.png", 48, 16, Color(0, 0, 0, 0.35)
	)
	hero_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var aadarsh_3d := "res://assets/sprites/characters/aadarsh_3d_sheet.png"
	if ResourceLoader.exists(aadarsh_3d):
		hero_sprite.offset = Vector2(0, -64)
		hero_sprite.scale = Vector2(1.4, 1.4)
		hero_sprite.sprite_frames = SpriteSheetHelper.build_frames_from_grid(
			aadarsh_3d,
			6, 4, 160, 144,
			{"idle": {"frames": [0, 1, 2, 3, 4, 5], "fps": 5.0, "loop": true}},
			Color(0.25, 0.32, 0.48, 1.0)
		)
	else:
		hero_sprite.offset = Vector2(0, -45)
		hero_sprite.scale = Vector2(1.65, 1.65)
		hero_sprite.sprite_frames = SpriteSheetHelper.build_frames_from_grid(
			"res://assets/sprites/characters/aadarsh_sheet.png",
			8, 3, 64, 96,
			{"idle": {"frames": [0, 1, 2, 3], "fps": 3.5, "loop": true}},
			Color(0.25, 0.32, 0.48, 1.0)
		)
	hero_sprite.play("idle")
	hero_sprite.flip_h = true

	_setup_optional_shader(
		wet_puddles_rect,
		"res://shaders/wet_puddles.gdshader",
		{
			"curb_y": 0.84,
			"reflection_strength": 0.45,
			"wave_amp": 0.004,
			"wave_freq": 28.0,
			"puddle_tint": Color(0.95, 0.72, 0.45, 0.22)
		}
	)
	_setup_optional_shader(
		god_rays_rect,
		"res://shaders/god_rays.gdshader",
		{
			"angle": -0.45,
			"position": -0.15,
			"spread": 0.55,
			"cutoff": 0.12,
			"falloff": 0.48,
			"edge_fade": 0.22,
			"speed": 0.75,
			"ray1_density": 8.0,
			"ray2_density": 18.0,
			"seed": 5.0,
			"color": Color(1.0, 0.80, 0.44, 0.28)
		}
	)

	var atmo_path := "res://shaders/atmosphere_vignette.gdshader"
	if ResourceLoader.exists(atmo_path):
		var shader := ResourceLoader.load(atmo_path)
		if shader is Shader:
			_atmo_mat = ShaderMaterial.new()
			_atmo_mat.shader = shader as Shader
			_atmo_mat.set_shader_parameter("vignette_strength", 0.30)
			_atmo_mat.set_shader_parameter("crimson_intensity", 0.0)
			_atmo_mat.set_shader_parameter("grain_amount", 0.02)
			_atmo_mat.set_shader_parameter("static_amount", 0.0)
			_atmo_mat.set_shader_parameter("desaturate", 0.0)
			atmosphere_rect.material = _atmo_mat
			atmosphere_rect.color = Color.WHITE


func _setup_optional_shader(rect: ColorRect, shader_path: String, params: Dictionary) -> void:
	if not rect:
		return
	if ResourceLoader.exists(shader_path):
		var sh := ResourceLoader.load(shader_path)
		if sh is Shader:
			var mat := ShaderMaterial.new()
			mat.shader = sh as Shader
			for key in params.keys():
				mat.set_shader_parameter(str(key), params[key])
			rect.material = mat
			rect.color = Color.WHITE
			rect.visible = true
			return
	rect.material = null
	rect.color = Color(0, 0, 0, 0)
	rect.visible = false


func _setup_motes() -> void:
	_motes_layer = Control.new()
	_motes_layer.name = "DustMotesLayer"
	_motes_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_motes_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motes_layer.draw.connect(_draw_motes)
	$Backdrop.add_child(_motes_layer)

	for i in range(34):
		_motes.append({
			"x": _rng.randf_range(0.0, 1280.0),
			"y": _rng.randf_range(44.0, 670.0),
			"speed_x": _rng.randf_range(-12.0, 16.0),
			"speed_y": _rng.randf_range(-10.0, -3.0),
			"phase": _rng.randf_range(0.0, TAU),
			"size": 2.0 if i % 3 != 0 else 3.0
		})


func _apply_styles() -> void:
	UITheme.style_label(eyebrow_lbl, 13, UITheme.COL_TEXT_AMBER)
	UITheme.style_label(title_shadow, 50, Color(0.04, 0.03, 0.07, 0.90))
	UITheme.style_label(title_lbl, 50, Color(0.99, 0.95, 0.86, 1.0))
	UITheme.style_label(subtitle_lbl, 16, Color(0.88, 0.86, 0.90, 0.96))
	UITheme.style_label(footer_lbl, 12, Color(0.84, 0.84, 0.90, 0.92))

	UITheme.apply_button_styles(play_btn, true, 18, 20, 10)
	UITheme.apply_button_styles(continue_btn, false, 16, 18, 9)
	UITheme.apply_button_styles(ch3_btn, false, 15, 18, 8)
	UITheme.apply_button_styles(settings_btn, false, 16, 18, 9)
	UITheme.apply_button_styles(quit_btn, false, 16, 18, 9)


func _connect_buttons() -> void:
	play_btn.pressed.connect(_on_play_pressed)
	continue_btn.pressed.connect(_on_continue_pressed)
	ch3_btn.pressed.connect(_on_ch3_preview_pressed)
	settings_btn.pressed.connect(func(): settings_overlay.open(true))
	quit_btn.pressed.connect(func(): get_tree().quit())
	settings_overlay.closed.connect(func(): play_btn.grab_focus())


func _refresh_continue_state() -> void:
	var latest := GameState.get_latest_save_slot()
	continue_btn.disabled = (latest < 0)
	if latest > 0:
		var info := GameState.get_save_summary(latest)
		continue_btn.text = "CONTINUE (Slot %d)" % latest
		if not info.is_empty():
			continue_btn.tooltip_text = "%s - %s" % [str(info.get("location", "")), str(info.get("saved_at", ""))]
	else:
		continue_btn.text = "CONTINUE"


func _process(delta: float) -> void:
	_time += delta
	for m in _motes:
		m["x"] = wrapf(float(m["x"]) + float(m["speed_x"]) * delta, 0.0, 1280.0)
		m["y"] = float(m["y"]) + float(m["speed_y"]) * delta
		if float(m["y"]) < 42.0:
			m["y"] = 676.0
	if _motes_layer:
		_motes_layer.queue_redraw()


func _draw_motes() -> void:
	if not _motes_layer:
		return
	for m in _motes:
		var alpha: float = 0.22 + 0.36 * (0.5 + 0.5 * sin(_time * 2.5 + float(m["phase"])))
		var sz: float = float(m["size"])
		_motes_layer.draw_rect(Rect2(Vector2(float(m["x"]), float(m["y"])), Vector2(sz, sz)), Color(1.0, 0.84, 0.48, alpha))


func _on_play_pressed() -> void:
	AudioManager.play_sfx("ui_confirm", 0.0, -5.0)
	GameState.reset_new_game()
	GameState.pending_title_card = {
		"title": "CHAPTER 1: NOISE & QUIET",
		"subtitle": "THE EVENING MARKET"
	}
	_transition_to_scene(FIRST_ROOM_PATH)


func _on_continue_pressed() -> void:
	var latest := GameState.get_latest_save_slot()
	if latest <= 0:
		return
	AudioManager.play_sfx("ui_confirm", 0.0, -5.0)
	GameState.load_slot(latest, false)
	_transition_to_scene(GameState.current_room_path)


func _on_ch3_preview_pressed() -> void:
	AudioManager.play_sfx("ui_confirm", 0.0, -5.0)
	GameState.reset_new_game()
	GameState.current_chapter = "Chapter 3: Behind Closed Walls"
	GameState.current_location_label = "ROOFTOP BLACKOUT"
	GameState.current_objective = "Follow Manali across the rooftop"
	GameState.current_room_path = CH3_PREVIEW_PATH
	GameState.set_anxiety(0.0, true)
	GameState.pending_title_card = {
		"title": "CHAPTER 3: BEHIND CLOSED WALLS",
		"subtitle": "ROOFTOP BLACKOUT"
	}
	_transition_to_scene(CH3_PREVIEW_PATH)


func _transition_to_scene(target_path: String) -> void:
	GameState.is_transitioning = true
	fader.visible = true
	fader.color = Color(0, 0, 0, 0.0)
	var tw := create_tween()
	tw.tween_property(fader, "color:a", 1.0, 0.45)
	tw.tween_callback(func():
		get_tree().change_scene_to_file(target_path)
	)
