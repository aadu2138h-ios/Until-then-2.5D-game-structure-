extends Control

## 1280x720 Dialogue card (y=536..676) with 96x96 portrait box, 19px typewriter text, and choices.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")
const UITheme := preload("res://scripts/ui/ui_theme_helper.gd")

@export var chars_per_second: float = 52.0

@onready var dialogue_panel: PanelContainer = $DialoguePanel
@onready var portrait_frame: PanelContainer = $DialoguePanel/HBox/PortraitFrame
@onready var portrait_rect: TextureRect = $DialoguePanel/HBox/PortraitFrame/PortraitRect
@onready var speaker_label: Label = $DialoguePanel/HBox/TextCol/HeaderRow/SpeakerLabel
@onready var mood_hint_label: Label = $DialoguePanel/HBox/TextCol/HeaderRow/MoodHintLabel
@onready var body_label: RichTextLabel = $DialoguePanel/HBox/TextCol/BodyText
@onready var continue_indicator: Label = $DialoguePanel/HBox/TextCol/HeaderRow/ContinuePrompt
@onready var choice_container: VBoxContainer = $ChoiceContainer

var _is_typing: bool = false
var _full_text: String = ""
var _visible_chars: float = 0.0
var _voice_speaker: String = ""
var _last_chirp_idx: int = -1
var _showing_choices: bool = false
var _blink_time: float = 0.0


func _ready() -> void:
	visible = false
	_apply_styles()
	if DialogueRunner:
		DialogueRunner.line_requested.connect(_on_line_requested)
		DialogueRunner.choice_requested.connect(_on_choice_requested)
		DialogueRunner.dialogue_hidden.connect(_on_dialogue_hidden)


func _apply_styles() -> void:
	dialogue_panel.add_theme_stylebox_override(
		"panel", UITheme.make_panel_style(Color(0.05, 0.06, 0.10, 0.94), UITheme.COL_BORDER_MUTED, 2, 16, 12, 6)
	)
	portrait_frame.add_theme_stylebox_override(
		"panel", UITheme.make_panel_style(Color(0.09, 0.10, 0.16, 1.0), Color(0.45, 0.51, 0.68, 0.92), 2, 4, 4, 4)
	)
	UITheme.style_label(speaker_label, 18, UITheme.COL_TEXT_AMBER)
	UITheme.style_label(mood_hint_label, 13, UITheme.COL_TEXT_DIM)
	UITheme.style_label(continue_indicator, 13, UITheme.COL_TEXT_AMBER)
	body_label.add_theme_font_size_override("normal_font_size", 19)
	body_label.add_theme_font_size_override("italics_font_size", 19)
	body_label.add_theme_color_override("default_color", UITheme.COL_TEXT_MAIN)


func _process(delta: float) -> void:
	if not visible:
		return

	if _is_typing:
		_visible_chars += chars_per_second * delta
		var int_chars: int = mini(int(_visible_chars), _full_text.length())
		body_label.visible_characters = int_chars
		if int_chars - _last_chirp_idx >= 3 and int_chars < _full_text.length():
			var ch := _full_text.substr(int_chars, 1)
			if ch != " " and ch != "." and ch != ",":
				_last_chirp_idx = int_chars
				AudioManager.play_voice_chirp(_voice_speaker)
		if int_chars >= _full_text.length():
			_finish_typing()
	elif not _showing_choices:
		_blink_time += delta
		continue_indicator.modulate.a = 0.55 + 0.45 * (0.5 + 0.5 * sin(_blink_time * 6.0))


func _input(event: InputEvent) -> void:
	if not visible or _showing_choices or GameState.modal_open:
		return

	var pressed_advance: bool = event.is_action_pressed("advance") or event.is_action_pressed("interact")
	var clicked_box: bool = (
		event is InputEventMouseButton
		and (event as InputEventMouseButton).pressed
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
		and dialogue_panel.get_global_rect().has_point((event as InputEventMouseButton).position)
	)

	if pressed_advance or clicked_box:
		get_viewport().set_input_as_handled()
		if _is_typing:
			_finish_typing()
		else:
			AudioManager.play_sfx("ui_blip", 0.02, -10.0)
			DialogueRunner.advance_line()


func _on_line_requested(line_data: Dictionary) -> void:
	visible = true
	dialogue_panel.visible = true
	choice_container.visible = false
	_showing_choices = false

	var speaker: String = str(line_data.get("speaker", ""))
	var style: String = str(line_data.get("style", "normal"))
	var portrait_id: String = str(line_data.get("portrait", "")).strip_edges().to_lower()
	var mood_val: Variant = line_data.get("mood", 0)
	_voice_speaker = str(line_data.get("voice", speaker))

	if speaker.is_empty():
		speaker_label.text = ""
		mood_hint_label.text = ""
	else:
		speaker_label.text = speaker.to_upper()
		speaker_label.add_theme_color_override("font_color", _speaker_color(speaker))
		mood_hint_label.text = "(internal)" if style == "internal" else ""

	_update_portrait(portrait_id, mood_val)

	var raw_text: String = str(line_data.get("text", ""))
	_full_text = raw_text
	if style == "internal" and not raw_text.begins_with("[i]"):
		body_label.text = "[i][color=#cbd2e3]%s[/color][/i]" % raw_text
	else:
		body_label.text = raw_text

	body_label.visible_characters = 0
	_visible_chars = 0.0
	_last_chirp_idx = -3
	_is_typing = true
	continue_indicator.visible = false


func _finish_typing() -> void:
	_is_typing = false
	body_label.visible_characters = -1
	continue_indicator.visible = true
	_blink_time = 0.0


func _on_choice_requested(options: Array) -> void:
	visible = true
	_showing_choices = true
	continue_indicator.visible = false
	for child in choice_container.get_children():
		child.queue_free()

	choice_container.visible = true
	for i in range(options.size()):
		var opt: Dictionary = options[i]
		var btn := Button.new()
		btn.text = "%d. %s" % [i + 1, str(opt.get("text", opt.get("label", "...")))]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(620, 40)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UITheme.apply_button_styles(btn, i == 0, 17, 16, 8)
		var captured_idx: int = i
		btn.pressed.connect(func():
			if not _showing_choices:
				return
			_showing_choices = false
			choice_container.visible = false
			AudioManager.play_sfx("ui_confirm", 0.02, -7.0)
			DialogueRunner.choose_option(captured_idx)
		)
		choice_container.add_child(btn)

	if choice_container.get_child_count() > 0:
		var first_btn := choice_container.get_child(0) as Control
		first_btn.call_deferred("grab_focus")


func _on_dialogue_hidden() -> void:
	_is_typing = false
	_showing_choices = false
	choice_container.visible = false
	visible = false


func _update_portrait(portrait_id: String, mood_val: Variant) -> void:
	if portrait_id.is_empty():
		portrait_frame.visible = false
		return

	var aadarsh_hd := "res://assets/sprites/portraits/aadarsh_portrait_hd.png"
	var manali_hd := "res://assets/sprites/portraits/manali_portrait_hd.png"

	if portrait_id == "aadarsh_hd" or (portrait_id == "aadarsh" and ResourceLoader.exists(aadarsh_hd)):
		if ResourceLoader.exists(aadarsh_hd):
			portrait_frame.visible = true
			portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			portrait_rect.texture = ResourceLoader.load(aadarsh_hd) as Texture2D
			return

	if portrait_id == "manali_hd" or (portrait_id == "manali" and ResourceLoader.exists(manali_hd)):
		if ResourceLoader.exists(manali_hd):
			portrait_frame.visible = true
			portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			portrait_rect.texture = ResourceLoader.load(manali_hd) as Texture2D
			return

	var path: String = ""
	var cols: int = 4
	match portrait_id:
		"aadarsh", "aadarsh_hd":
			path = "res://assets/sprites/portraits/aadarsh_portraits.png"
			cols = 4
		"manali", "manali_hd":
			path = "res://assets/sprites/portraits/manali_portraits.png"
			cols = 4
		"bystander", "bystander_plaid", "bystander_hoodie":
			path = "res://assets/sprites/portraits/bystander_portraits.png"
			cols = 1
		"keeper":
			if ResourceLoader.exists("res://assets/sprites/characters/market_npcs_3d_sheet.png"):
				portrait_frame.visible = true
				portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				portrait_rect.texture = SpriteSheetHelper.extract_frame_atlas(
					"res://assets/sprites/characters/market_npcs_3d_sheet.png", 0, 6, 160, 144
				)
				return
			path = "res://assets/sprites/portraits/bystander_portraits.png"
			cols = 1
		_:
			portrait_frame.visible = false
			return

	var frame_idx: int = _resolve_mood_index(portrait_id, mood_val)
	portrait_frame.visible = true
	portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_rect.texture = SpriteSheetHelper.extract_frame_atlas(path, frame_idx, cols, 96, 96)


func _resolve_mood_index(portrait_id: String, mood_val: Variant) -> int:
	if mood_val is int or mood_val is float:
		return maxi(0, int(mood_val))
	var s: String = str(mood_val).strip_edges().to_lower()
	if s.is_valid_int():
		return maxi(0, int(s))

	if portrait_id == "aadarsh":
		match s:
			"happy", "laugh", "smile", "warm":
				return 1
			"anxious", "panic", "nervous", "worried":
				return 2
			"thoughtful", "curious", "serious":
				return 3
			_:
				return 0
	elif portrait_id == "manali":
		match s:
			"soft", "smirk", "quirk", "warm":
				return 1
			"chaos", "dead_eyed", "intense", "stare":
				return 2
			"guarded", "away", "serious":
				return 3
			_:
				return 0
	return 0


func _speaker_color(speaker: String) -> Color:
	var lower := speaker.to_lower()
	if "manali" in lower:
		return Color(0.90, 0.58, 0.74, 1.0)
	if "aadarsh" in lower:
		return UITheme.COL_TEXT_AMBER
	if "bystander" in lower or "teen" in lower:
		return Color(0.72, 0.77, 0.86, 1.0)
	return UITheme.COL_TEXT_MAIN
