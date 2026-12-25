extends Control

## Pause, multi-slot Save/Load, and Settings overlay (1280x720).

signal closed()

const UITheme := preload("res://scripts/ui/ui_theme_helper.gd")

@onready var panel: PanelContainer = $Panel
@onready var header_lbl: Label = $Panel/VBox/TopBar/HeaderLbl
@onready var close_btn: Button = $Panel/VBox/TopBar/CloseBtn
@onready var tab_row: HBoxContainer = $Panel/VBox/TabRow
@onready var tab_pause_btn: Button = $Panel/VBox/TabRow/TabPauseBtn
@onready var tab_settings_btn: Button = $Panel/VBox/TabRow/TabSettingsBtn

@onready var pause_pane: VBoxContainer = $Panel/VBox/PausePane
@onready var resume_btn: Button = $Panel/VBox/PausePane/TopBtns/ResumeBtn
@onready var main_menu_btn: Button = $Panel/VBox/PausePane/TopBtns/MainMenuBtn
@onready var quit_btn: Button = $Panel/VBox/PausePane/TopBtns/QuitBtn
@onready var slots_box: VBoxContainer = $Panel/VBox/PausePane/SlotsScroll/SlotsBox
@onready var status_lbl: Label = $Panel/VBox/PausePane/StatusLbl

@onready var settings_pane: VBoxContainer = $Panel/VBox/SettingsPane
@onready var master_lbl: Label = $Panel/VBox/SettingsPane/MasterRow/MasterLbl
@onready var master_slider: HSlider = $Panel/VBox/SettingsPane/MasterRow/MasterSlider
@onready var music_lbl: Label = $Panel/VBox/SettingsPane/MusicRow/MusicLbl
@onready var music_slider: HSlider = $Panel/VBox/SettingsPane/MusicRow/MusicSlider
@onready var sfx_lbl: Label = $Panel/VBox/SettingsPane/SfxRow/SfxLbl
@onready var sfx_slider: HSlider = $Panel/VBox/SettingsPane/SfxRow/SfxSlider
@onready var fullscreen_check: CheckButton = $Panel/VBox/SettingsPane/TogglesRow/FullscreenCheck
@onready var touch_check: CheckButton = $Panel/VBox/SettingsPane/TogglesRow/TouchCheck

var _settings_only: bool = false
var _syncing_ui: bool = false


func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_styles()
	_connect_signals()


func _apply_styles() -> void:
	panel.add_theme_stylebox_override(
		"panel", UITheme.make_panel_style(UITheme.COL_BG_DARK, UITheme.COL_BORDER_AMBER, 2, 18, 14, 6)
	)
	UITheme.style_label(header_lbl, 18, UITheme.COL_TEXT_AMBER)
	UITheme.style_label(status_lbl, 14, UITheme.COL_TEXT_AMBER)
	UITheme.style_label(master_lbl, 15, UITheme.COL_TEXT_MAIN)
	UITheme.style_label(music_lbl, 15, UITheme.COL_TEXT_MAIN)
	UITheme.style_label(sfx_lbl, 15, UITheme.COL_TEXT_MAIN)

	for btn in [close_btn, tab_pause_btn, tab_settings_btn, resume_btn, main_menu_btn, quit_btn]:
		UITheme.apply_button_styles(btn, btn == resume_btn, 14, 14, 6)

	fullscreen_check.add_theme_font_size_override("font_size", 15)
	touch_check.add_theme_font_size_override("font_size", 15)


func _connect_signals() -> void:
	close_btn.pressed.connect(close)
	resume_btn.pressed.connect(close)
	tab_pause_btn.pressed.connect(func(): _show_tab(true))
	tab_settings_btn.pressed.connect(func(): _show_tab(false))
	main_menu_btn.pressed.connect(_on_main_menu_pressed)
	quit_btn.pressed.connect(func(): get_tree().quit())

	master_slider.value_changed.connect(func(val: float):
		if not _syncing_ui:
			GameState.set_setting("master_db", val)
	)
	music_slider.value_changed.connect(func(val: float):
		if not _syncing_ui:
			GameState.set_setting("music_db", val)
	)
	sfx_slider.value_changed.connect(func(val: float):
		if not _syncing_ui:
			GameState.set_setting("sfx_db", val)
	)
	fullscreen_check.toggled.connect(func(on: bool):
		if not _syncing_ui:
			GameState.set_setting("fullscreen", on)
	)
	touch_check.toggled.connect(func(on: bool):
		if not _syncing_ui:
			GameState.set_setting("touch_controls", on)
	)


func open(settings_only: bool = false) -> void:
	_settings_only = settings_only
	visible = true
	GameState.modal_open = true
	if not _settings_only:
		get_tree().paused = true
	AudioManager.play_sfx("ui_blip", 0.02, -8.0)

	tab_row.visible = not _settings_only
	header_lbl.text = "SETTINGS" if _settings_only else "PAUSED"
	status_lbl.text = ""
	_sync_settings_controls()
	_refresh_slots()
	_show_tab(not _settings_only)


func close() -> void:
	if not visible:
		return
	visible = false
	GameState.modal_open = false
	if not _settings_only:
		get_tree().paused = false
	AudioManager.play_sfx("ui_back", 0.02, -8.0)
	closed.emit()


func _show_tab(show_pause_pane: bool) -> void:
	pause_pane.visible = show_pause_pane and not _settings_only
	settings_pane.visible = not show_pause_pane or _settings_only
	UITheme.apply_button_styles(tab_pause_btn, pause_pane.visible, 14, 14, 6)
	UITheme.apply_button_styles(tab_settings_btn, settings_pane.visible, 14, 14, 6)
	if pause_pane.visible:
		resume_btn.grab_focus()
	else:
		close_btn.grab_focus()


func _sync_settings_controls() -> void:
	_syncing_ui = true
	var s: Dictionary = GameState.settings
	master_slider.value = float(s.get("master_db", 0.0))
	music_slider.value = float(s.get("music_db", -2.0))
	sfx_slider.value = float(s.get("sfx_db", 0.0))
	fullscreen_check.button_pressed = bool(s.get("fullscreen", false))
	touch_check.button_pressed = bool(s.get("touch_controls", false))
	_syncing_ui = false


func _refresh_slots() -> void:
	for child in slots_box.get_children():
		child.queue_free()

	for slot in range(1, GameState.SAVE_SLOT_COUNT + 1):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)

		var info := GameState.get_save_summary(slot)
		var info_lbl := Label.new()
		info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if info.is_empty():
			info_lbl.text = "Slot %d: Empty" % slot
			UITheme.style_label(info_lbl, 14, UITheme.COL_TEXT_DIM)
		else:
			info_lbl.text = "Slot %d: %s (%s)" % [slot, str(info.get("location", "")), str(info.get("saved_at", ""))]
			UITheme.style_label(info_lbl, 14, UITheme.COL_TEXT_MAIN)
		row.add_child(info_lbl)

		var save_btn := Button.new()
		save_btn.text = "Save"
		UITheme.apply_button_styles(save_btn, false, 13, 12, 5)
		var captured_slot: int = slot
		save_btn.pressed.connect(func():
			if GameState.save_slot(captured_slot):
				AudioManager.play_sfx("ui_confirm", 0.02, -7.0)
				status_lbl.text = "Saved to Slot %d." % captured_slot
				_refresh_slots()
		)
		row.add_child(save_btn)

		var load_btn := Button.new()
		load_btn.text = "Load"
		load_btn.disabled = info.is_empty()
		UITheme.apply_button_styles(load_btn, false, 13, 12, 5)
		load_btn.pressed.connect(func():
			AudioManager.play_sfx("ui_confirm", 0.02, -7.0)
			get_tree().paused = false
			GameState.modal_open = false
			visible = false
			DialogueRunner.stop_dialogue()
			GameState.load_slot(captured_slot, true)
		)
		row.add_child(load_btn)

		slots_box.add_child(row)


func _on_main_menu_pressed() -> void:
	AudioManager.play_sfx("ui_confirm", 0.02, -7.0)
	get_tree().paused = false
	GameState.modal_open = false
	visible = false
	DialogueRunner.stop_dialogue()
	AudioManager.stop_ambient("", 0.25)
	GameState.request_scene_change("res://scenes/ui/main_menu.tscn", "default", {})
