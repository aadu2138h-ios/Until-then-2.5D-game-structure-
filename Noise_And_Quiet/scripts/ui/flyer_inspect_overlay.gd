extends Control

## Close-up HD Missing Person Flyer insert overlay (864x1152) framed for 1280x720.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")
const UITheme := preload("res://scripts/ui/ui_theme_helper.gd")

@onready var frame_panel: PanelContainer = $CenterBox/FramePanel
@onready var flyer_rect: TextureRect = $CenterBox/FramePanel/FlyerRect
@onready var caption_lbl: Label = $CenterBox/CaptionLbl
@onready var close_btn: Button = $CenterBox/CloseBtn


func _ready() -> void:
	visible = false
	add_to_group("flyer_overlay")
	_apply_styles()
	close_btn.pressed.connect(_dismiss)
	if DialogueRunner:
		DialogueRunner.flyer_requested.connect(_on_flyer_requested)


func _apply_styles() -> void:
	frame_panel.add_theme_stylebox_override(
		"panel", UITheme.make_panel_style(Color(0.04, 0.05, 0.08, 1.0), Color(0.54, 0.60, 0.72, 0.92), 2, 6, 6, 4)
	)
	UITheme.style_label(caption_lbl, 15, Color(0.90, 0.92, 0.96, 1.0))
	UITheme.apply_button_styles(close_btn, true, 15, 18, 8)


func _on_flyer_requested(flyer_data: Dictionary) -> void:
	var raw_path: String = str(flyer_data.get("image", ""))
	var tex_path: String = "res://assets/sprites/ui/flyer_closeup_hd.png"
	if not raw_path.is_empty() and ResourceLoader.exists(raw_path):
		# Prefer HD flyer automatically if old flyer_closeup.png path is passed
		if raw_path == "res://assets/sprites/ui/flyer_closeup.png" and ResourceLoader.exists(tex_path):
			tex_path = "res://assets/sprites/ui/flyer_closeup_hd.png"
		else:
			tex_path = raw_path
	flyer_rect.texture = SpriteSheetHelper.load_texture_safe(tex_path, 864, 1152, Color(0.78, 0.76, 0.70, 1.0))
	caption_lbl.text = str(flyer_data.get("caption", "MISSING PERSON  ·  LAST SEEN NEAR UNDERPASS — 11:30 PM"))

	visible = true
	GameState.modal_open = true
	AudioManager.play_sfx("ui_blip", 0.02, -8.0)
	close_btn.grab_focus()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("advance") or event.is_action_pressed("interact") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_dismiss()


func _dismiss() -> void:
	if not visible:
		return
	visible = false
	GameState.modal_open = false
	AudioManager.play_sfx("ui_back", 0.02, -8.0)
	DialogueRunner.close_flyer()
