extends Control

## Keepsakes & pocket inventory modal (1280x720) toggled via [I].

signal closed()

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")
const UITheme := preload("res://scripts/ui/ui_theme_helper.gd")

@onready var panel: PanelContainer = $Panel
@onready var title_lbl: Label = $Panel/VBox/TopBar/TitleLbl
@onready var close_btn: Button = $Panel/VBox/TopBar/CloseBtn
@onready var list_box: VBoxContainer = $Panel/VBox/Scroll/ItemsList


func _ready() -> void:
	visible = false
	_apply_styles()
	close_btn.pressed.connect(close)


func _apply_styles() -> void:
	panel.add_theme_stylebox_override(
		"panel", UITheme.make_panel_style(UITheme.COL_BG_DARK, UITheme.COL_BORDER_AMBER, 2, 18, 14, 6)
	)
	UITheme.style_label(title_lbl, 18, UITheme.COL_TEXT_AMBER)
	UITheme.apply_button_styles(close_btn, false, 13, 12, 5)


func open() -> void:
	visible = true
	GameState.modal_open = true
	AudioManager.play_sfx("ui_blip", 0.02, -8.0)
	_populate()
	close_btn.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	GameState.modal_open = false
	AudioManager.play_sfx("ui_back", 0.02, -8.0)
	closed.emit()


func _populate() -> void:
	for child in list_box.get_children():
		child.queue_free()

	if GameState.keepsakes.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Nothing in your pockets yet — just loose coins and earphones."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UITheme.style_label(empty_lbl, 15, UITheme.COL_TEXT_DIM)
		list_box.add_child(empty_lbl)
		return

	for item_var in GameState.keepsakes:
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var card := PanelContainer.new()
		card.add_theme_stylebox_override(
			"panel", UITheme.make_panel_style(UITheme.COL_BG_MID, UITheme.COL_BORDER_MUTED, 1, 14, 10, 4)
		)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		card.add_child(row)

		var icon := TextureRect.new()
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.custom_minimum_size = Vector2(56, 56)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = SpriteSheetHelper.load_texture_safe(str(item.get("icon_path", "")), 32, 32)
		row.add_child(icon)

		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 4)
		row.add_child(col)

		var name_lbl := Label.new()
		name_lbl.text = str(item.get("title", "Keepsake"))
		UITheme.style_label(name_lbl, 16, UITheme.COL_TEXT_AMBER)
		col.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(item.get("desc", ""))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UITheme.style_label(desc_lbl, 14, UITheme.COL_TEXT_MAIN)
		col.add_child(desc_lbl)

		list_box.add_child(card)
