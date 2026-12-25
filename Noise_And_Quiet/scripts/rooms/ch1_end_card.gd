extends Control

## End of Chapter 1 atmospheric summary showing player choices, keepsakes collected,
## "Continue in Chapter 2 (Coming Tomorrow)", Chapter 3 Rooftop preview, and Return to Main Menu.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")
const UITheme := preload("res://scripts/ui/ui_theme_helper.gd")

const MAIN_MENU_PATH := "res://scenes/ui/main_menu.tscn"
const CH3_PREVIEW_PATH := "res://scenes/rooms3d/ch3_rooftop_3d.tscn"

@onready var sky_rect: TextureRect = $Backdrop/SkyRect
@onready var atmosphere_rect: ColorRect = $AtmosphereRect
@onready var card_panel: PanelContainer = $CenterMargin/SummaryCard
@onready var eyebrow_lbl: Label = $CenterMargin/SummaryCard/VBox/EyebrowLbl
@onready var title_lbl: Label = $CenterMargin/SummaryCard/VBox/TitleLbl
@onready var subtitle_lbl: Label = $CenterMargin/SummaryCard/VBox/SubtitleLbl
@onready var choices_lbl: Label = $CenterMargin/SummaryCard/VBox/StatsBox/ChoicesLbl
@onready var clues_lbl: Label = $CenterMargin/SummaryCard/VBox/StatsBox/CluesLbl
@onready var keepsakes_hdr: Label = $CenterMargin/SummaryCard/VBox/KeepsakesHdr
@onready var keepsakes_row: HBoxContainer = $CenterMargin/SummaryCard/VBox/KeepsakesRow
@onready var status_lbl: Label = $CenterMargin/SummaryCard/VBox/StatusLbl
@onready var ch2_btn: Button = $CenterMargin/SummaryCard/VBox/BtnRow/ContinueCh2Btn
@onready var ch3_btn: Button = $CenterMargin/SummaryCard/VBox/BtnRow/Ch3PreviewBtn
@onready var menu_btn: Button = $CenterMargin/SummaryCard/VBox/BtnRow/MainMenuBtn
@onready var fader: ColorRect = $FadeOverlay

var _time: float = 0.0
var _motes: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 9440
	GameState.current_chapter = "Chapter 1: Noise & Quiet"
	GameState.current_room_path = scene_file_path
	GameState.is_transitioning = false
	GameState.modal_open = false
	GameState.set_static_intensity(0.0)
	DialogueRunner.stop_dialogue()

	_setup_backdrop()
	_setup_motes()
	_apply_styles()
	_populate_summary()

	ch2_btn.pressed.connect(_on_continue_ch2_pressed)
	ch3_btn.pressed.connect(_on_ch3_preview_pressed)
	menu_btn.pressed.connect(_on_main_menu_pressed)

	AudioManager.resume_audio_channels()
	AudioManager.stop_ambient("", 0.5)
	AudioManager.play_music("quiet_piano", 1.1, -5.5)

	fader.visible = true
	fader.color = Color(0, 0, 0, 1.0)
	var tw := create_tween()
	tw.tween_property(fader, "color:a", 0.0, 0.7)
	tw.tween_callback(func(): fader.visible = false)

	menu_btn.grab_focus()


func _setup_backdrop() -> void:
	sky_rect.texture = SpriteSheetHelper.load_texture_safe(
		"res://assets/environments/map_walk_home.png", 1024, 256, Color(0.06, 0.09, 0.16, 1.0)
	)
	var shader_path := "res://shaders/atmosphere_vignette.gdshader"
	if ResourceLoader.exists(shader_path):
		var shader := ResourceLoader.load(shader_path)
		if shader is Shader:
			var mat := ShaderMaterial.new()
			mat.shader = shader as Shader
			mat.set_shader_parameter("vignette_strength", 0.62)
			mat.set_shader_parameter("crimson_intensity", 0.0)
			mat.set_shader_parameter("grain_amount", 0.03)
			mat.set_shader_parameter("static_amount", 0.0)
			mat.set_shader_parameter("desaturate", 0.15)
			atmosphere_rect.material = mat
			atmosphere_rect.color = Color.WHITE


func _setup_motes() -> void:
	for i in range(28):
		_motes.append({
			"x": _rng.randf_range(0.0, 1280.0),
			"y": _rng.randf_range(40.0, 680.0),
			"vy": _rng.randf_range(-16.0, -5.0),
			"phase": _rng.randf_range(0.0, TAU)
		})


func _apply_styles() -> void:
	card_panel.add_theme_stylebox_override(
		"panel", UITheme.make_panel_style(Color(0.05, 0.065, 0.11, 0.94), UITheme.COL_BORDER_MUTED, 2, 24, 14)
	)
	UITheme.style_label(eyebrow_lbl, 14, UITheme.COL_TEXT_AMBER)
	UITheme.style_label(title_lbl, 34, Color(0.98, 0.94, 0.86, 1.0))
	UITheme.style_label(subtitle_lbl, 16, UITheme.COL_TEXT_DIM)
	UITheme.style_label(choices_lbl, 16, UITheme.COL_TEXT_MAIN)
	UITheme.style_label(clues_lbl, 16, UITheme.COL_TEXT_MAIN)
	UITheme.style_label(keepsakes_hdr, 14, UITheme.COL_TEXT_AMBER)
	UITheme.style_label(status_lbl, 15, Color(0.75, 0.86, 0.98, 1.0))

	UITheme.apply_button_styles(ch2_btn, false, 15)
	UITheme.apply_button_styles(ch3_btn, false, 15)
	UITheme.apply_button_styles(menu_btn, true, 16)


func _populate_summary() -> void:
	var impression: String = "Overpass Encounter"
	var imp_val: String = str(GameState.get_flag("ch1_first_impression", ""))
	if GameState.has_flag("ch1_impression_witty") or imp_val == "witty":
		impression = "Witty (\"Only when someone threatens my shoes.\")"
	elif GameState.has_flag("ch1_impression_honest") or imp_val == "honest":
		impression = "Honest (\"Crowds mess with my head.\")"
	elif GameState.has_flag("ch1_impression_teasing") or imp_val == "teasing":
		impression = "Teasing (\"Did I unlock the VIP package?\")"
	choices_lbl.text = "First Impression:  %s" % impression

	var inspection_flags := [
		"ch1_inspected_watches",
		"ch1_inspected_tea",
		"ch1_inspected_fruit",
		"ch1_inspected_books",
		"ch1_inspected_poster",
		"ch1_inspected_chemist",
		"ch1_inspected_vans",
		"ch1_inspected_lamp",
	]
	var count: int = 0
	for f in inspection_flags:
		if GameState.has_flag(f):
			count += 1
	var flyer_txt: String = "Missing Person Flyer Logged" if GameState.has_flag("ch1_inspected_flyer") else "Pending Street Clue"
	clues_lbl.text = "Curiosity Inspections: %d / %d   ·   %s" % [count, inspection_flags.size(), flyer_txt]

	for child in keepsakes_row.get_children():
		child.queue_free()

	if GameState.keepsakes.is_empty():
		var none_lbl := Label.new()
		none_lbl.text = "No keepsakes collected yet."
		UITheme.style_label(none_lbl, 15, UITheme.COL_TEXT_DIM)
		keepsakes_row.add_child(none_lbl)
	else:
		for item_var in GameState.keepsakes:
			if not (item_var is Dictionary):
				continue
			var item: Dictionary = item_var
			var box := PanelContainer.new()
			box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_theme_stylebox_override(
				"panel", UITheme.make_panel_style(UITheme.COL_BG_MID, UITheme.COL_BORDER_MUTED, 1, 14, 10)
			)
			var hbox := HBoxContainer.new()
			hbox.add_theme_constant_override("separation", 12)
			box.add_child(hbox)

			var icon := TextureRect.new()
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon.custom_minimum_size = Vector2(40, 40)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture = SpriteSheetHelper.load_texture_safe(str(item.get("icon_path", "")), 32, 32)
			hbox.add_child(icon)

			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.add_theme_constant_override("separation", 3)
			hbox.add_child(col)

			var t_lbl := Label.new()
			t_lbl.text = str(item.get("title", "Keepsake"))
			UITheme.style_label(t_lbl, 15, UITheme.COL_TEXT_AMBER)
			col.add_child(t_lbl)

			var d_lbl := Label.new()
			d_lbl.text = "Collected"
			if str(item.get("id", "")) == "torn_bus_ticket":
				d_lbl.text = "\"Don't spam.\""
			UITheme.style_label(d_lbl, 13, UITheme.COL_TEXT_DIM)
			col.add_child(d_lbl)

			keepsakes_row.add_child(box)

	status_lbl.text = "Chapter 2: Unscripted Chaos — Coming Next"


func _on_continue_ch2_pressed() -> void:
	AudioManager.play_sfx("ui_confirm", 0.0, -6.0)
	GameState.save_slot(GameState.active_save_slot)
	status_lbl.text = "Progress saved to Slot %d! Ready for Chapter 2." % GameState.active_save_slot


func _on_ch3_preview_pressed() -> void:
	AudioManager.play_sfx("ui_confirm", 0.0, -4.0)
	GameState.reset_new_game()
	GameState.is_transitioning = true
	fader.visible = true
	fader.color = Color(0, 0, 0, 0.0)
	var tw := create_tween()
	tw.tween_property(fader, "color:a", 1.0, 0.5)
	tw.tween_callback(func():
		get_tree().change_scene_to_file(CH3_PREVIEW_PATH)
	)


func _on_main_menu_pressed() -> void:
	AudioManager.play_sfx("ui_back", 0.0, -5.0)
	GameState.is_transitioning = true
	fader.visible = true
	fader.color = Color(0, 0, 0, 0.0)
	var tw := create_tween()
	tw.tween_property(fader, "color:a", 1.0, 0.5)
	tw.tween_callback(func():
		get_tree().change_scene_to_file(MAIN_MENU_PATH)
	)


func _process(delta: float) -> void:
	_time += delta
	for m in _motes:
		m["y"] = float(m["y"]) + float(m["vy"]) * delta
		if float(m["y"]) < 36.0:
			m["y"] = 684.0
	queue_redraw()


func _draw() -> void:
	for m in _motes:
		var a: float = 0.22 + 0.30 * (0.5 + 0.5 * sin(_time * 2.1 + float(m["phase"])))
		draw_rect(Rect2(Vector2(float(m["x"]), float(m["y"])), Vector2(2.0, 2.0)), Color(0.65, 0.80, 1.0, a))
