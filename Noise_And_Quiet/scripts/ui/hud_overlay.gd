extends CanvasLayer

## 1280x720 persistent room HUD: atmosphere vignette, 36px letterbox bars, minimal header & pills,
## contextual anxiety meter, keepsake toast, modal overlays, and scene fader / title card.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")
const UITheme := preload("res://scripts/ui/ui_theme_helper.gd")

@export var show_gameplay_hud: bool = true

@onready var atmosphere_rect: ColorRect = $AtmosphereRect
@onready var top_letterbox: ColorRect = $TopLetterbox
@onready var bottom_letterbox: ColorRect = $BottomLetterbox
@onready var hud_root: Control = $HudRoot
@onready var location_lbl: Label = $HudRoot/TopLeftBar/LocationLbl
@onready var objective_lbl: Label = $HudRoot/TopLeftBar/ObjectiveLbl

@onready var anxiety_panel: PanelContainer = $HudRoot/AnxietyPanel
@onready var anxiety_header: Label = $HudRoot/AnxietyPanel/VBox/AnxietyHeader
@onready var anxiety_bar: ProgressBar = $HudRoot/AnxietyPanel/VBox/AnxietyBar
@onready var breathe_hint_lbl: Label = $HudRoot/AnxietyPanel/VBox/BreatheHintLbl

@onready var top_right_row: HBoxContainer = $HudRoot/TopRightRow
@onready var phone_btn: Button = $HudRoot/TopRightRow/PhoneBtn
@onready var bag_btn: Button = $HudRoot/TopRightRow/BagBtn
@onready var pause_btn: Button = $HudRoot/TopRightRow/PauseBtn

@onready var keepsake_toast: PanelContainer = $HudRoot/KeepsakeToast
@onready var toast_icon: TextureRect = $HudRoot/KeepsakeToast/HBox/ToastIcon
@onready var toast_title: Label = $HudRoot/KeepsakeToast/HBox/VBox/ToastTitle
@onready var toast_item_lbl: Label = $HudRoot/KeepsakeToast/HBox/VBox/ToastItemLbl

@onready var touch_controls: Control = $TouchControls
@onready var dialogue_ui: Control = $DialogueUI
@onready var phone_overlay: Control = $PhoneOverlay
@onready var inventory_overlay: Control = $InventoryOverlay
@onready var flyer_overlay: Control = $FlyerInspectOverlay
@onready var pause_overlay: Control = $PauseSettingsOverlay

@onready var scene_fader: ColorRect = $SceneFader
@onready var title_card_box: CenterContainer = $SceneFader/TitleCardBox
@onready var title_card_main: Label = $SceneFader/TitleCardBox/VBox/TitleMain
@onready var title_card_sub: Label = $SceneFader/TitleCardBox/VBox/TitleSub

var _shader_mat: ShaderMaterial = null
var _pulse_time: float = 0.0
var _toast_tween: Tween = null
var _bar_fill_style: StyleBoxFlat = null
var _displayed_anxiety: float = 0.0


func _ready() -> void:
	add_to_group("hud_overlay")
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameState.transition_handler = self
	_setup_atmosphere_shader()
	_apply_styles()
	_connect_signals()
	_refresh_hud_texts()
	hud_root.visible = show_gameplay_hud
	keepsake_toast.visible = false
	_displayed_anxiety = GameState.anxiety
	_update_anxiety_visuals()
	_handle_entry_fade_and_title_card()


func _exit_tree() -> void:
	if GameState and GameState.transition_handler == self:
		GameState.transition_handler = null


func _setup_atmosphere_shader() -> void:
	var shader_path := "res://shaders/atmosphere_vignette.gdshader"
	if ResourceLoader.exists(shader_path):
		var shader := ResourceLoader.load(shader_path)
		if shader is Shader:
			_shader_mat = ShaderMaterial.new()
			_shader_mat.shader = shader as Shader
			atmosphere_rect.material = _shader_mat
			atmosphere_rect.color = Color.WHITE
			return
	atmosphere_rect.material = null
	atmosphere_rect.color = Color(0, 0, 0, 0)


func _apply_styles() -> void:
	UITheme.style_label(location_lbl, 12, UITheme.COL_TEXT_AMBER)
	UITheme.style_label(objective_lbl, 12, Color(0.84, 0.85, 0.89, 0.90))

	anxiety_panel.add_theme_stylebox_override(
		"panel", UITheme.make_panel_style(Color(0.05, 0.06, 0.10, 0.86), UITheme.COL_BORDER_MUTED, 1, 10, 6, 4)
	)
	UITheme.style_label(anxiety_header, 12, UITheme.COL_TEXT_MAIN)
	UITheme.style_label(breathe_hint_lbl, 11, UITheme.COL_TEXT_CRIMSON)

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.12, 0.13, 0.18, 0.9)
	bar_bg.border_color = Color(0.28, 0.30, 0.40, 0.9)
	bar_bg.set_border_width_all(1)
	bar_bg.set_corner_radius_all(2)
	anxiety_bar.add_theme_stylebox_override("background", bar_bg)

	_bar_fill_style = StyleBoxFlat.new()
	_bar_fill_style.bg_color = Color(0.45, 0.72, 0.62, 1.0)
	_bar_fill_style.set_corner_radius_all(2)
	anxiety_bar.add_theme_stylebox_override("fill", _bar_fill_style)

	UITheme.apply_button_styles(phone_btn, false, 11, 10, 3)
	UITheme.apply_button_styles(bag_btn, false, 11, 10, 3)
	UITheme.apply_button_styles(pause_btn, false, 11, 10, 3)

	keepsake_toast.add_theme_stylebox_override(
		"panel", UITheme.make_panel_style(Color(0.08, 0.09, 0.14, 0.95), UITheme.COL_BORDER_AMBER, 1, 14, 8, 5)
	)
	UITheme.style_label(toast_title, 11, UITheme.COL_TEXT_AMBER)
	UITheme.style_label(toast_item_lbl, 15, UITheme.COL_TEXT_MAIN)

	UITheme.style_label(title_card_main, 42, UITheme.COL_TEXT_AMBER)
	UITheme.style_label(title_card_sub, 17, UITheme.COL_TEXT_MAIN)


func _connect_signals() -> void:
	phone_btn.pressed.connect(_toggle_phone)
	bag_btn.pressed.connect(_toggle_inventory)
	pause_btn.pressed.connect(_toggle_pause)

	if GameState:
		GameState.anxiety_changed.connect(_on_anxiety_changed)
		GameState.objective_changed.connect(_on_objective_changed)
		GameState.keepsake_added.connect(_on_keepsake_added)
		GameState.phone_updated.connect(_on_phone_updated)
	if DialogueRunner:
		DialogueRunner.dialogue_started.connect(func(_id): _update_top_buttons_visibility())
		DialogueRunner.dialogue_finished.connect(func(_id): _update_top_buttons_visibility())


func _process(delta: float) -> void:
	_pulse_time += delta
	_displayed_anxiety = lerpf(_displayed_anxiety, GameState.anxiety, clampf(delta * 8.0, 0.0, 1.0))
	_update_shader_uniforms()
	_update_anxiety_visuals()


func _update_shader_uniforms() -> void:
	if not _shader_mat:
		return
	var anx_n: float = clampf(_displayed_anxiety / 100.0, 0.0, 1.0)
	var stat: float = GameState.static_intensity
	var pulse: float = 0.0
	if _displayed_anxiety >= 65.0 and not GameState.anxiety_locked_zero:
		pulse = 0.10 * (0.5 + 0.5 * sin(_pulse_time * 7.5))

	var vig: float = 0.24 + anx_n * 0.85 + stat * 0.45
	var crim: float = clampf((_displayed_anxiety - 45.0) / 55.0, 0.0, 1.0) * 0.85 + pulse
	if GameState.anxiety_locked_zero:
		crim = 0.0
	var grain: float = 0.025 + anx_n * 0.04 + stat * 0.09
	var desat: float = clampf((_displayed_anxiety - 60.0) / 40.0, 0.0, 0.30) + stat * 0.40

	_shader_mat.set_shader_parameter("vignette_strength", vig)
	_shader_mat.set_shader_parameter("crimson_intensity", crim)
	_shader_mat.set_shader_parameter("grain_amount", grain)
	_shader_mat.set_shader_parameter("static_amount", stat)
	_shader_mat.set_shader_parameter("desaturate", desat)


func _update_anxiety_visuals() -> void:
	if not show_gameplay_hud:
		anxiety_panel.visible = false
		return
	var anx: float = GameState.anxiety
	var frozen: bool = GameState.anxiety_frozen
	var locked_zero: bool = GameState.anxiety_locked_zero

	var should_show: bool = (anx > 0.5 and not locked_zero) or frozen
	anxiety_panel.visible = should_show
	if not should_show:
		return

	anxiety_bar.value = _displayed_anxiety

	var suffix := ""
	if locked_zero:
		suffix = "  [STEADY]"
	elif frozen:
		suffix = "  [FROZEN]"
	anxiety_header.text = "ANXIETY  %d%%%s" % [int(round(anx)), suffix]

	if locked_zero or anx < 35.0:
		anxiety_panel.modulate.a = 0.72
		_bar_fill_style.bg_color = Color(0.45, 0.74, 0.64, 1.0)
	elif anx < 62.0:
		anxiety_panel.modulate.a = 0.94
		_bar_fill_style.bg_color = Color(0.92, 0.72, 0.34, 1.0)
	else:
		var pulse_a: float = 0.88 + 0.12 * sin(_pulse_time * 8.0)
		anxiety_panel.modulate.a = pulse_a
		_bar_fill_style.bg_color = Color(0.90, 0.24, 0.28, 1.0)

	if frozen and not locked_zero:
		_bar_fill_style.bg_color = Color(0.55, 0.74, 0.88, 1.0)

	var show_breathe: bool = (
		anx >= 55.0
		and not frozen
		and not locked_zero
		and not DialogueRunner.is_active
		and not GameState.modal_open
	)
	breathe_hint_lbl.visible = show_breathe
	if show_breathe:
		breathe_hint_lbl.modulate.a = 0.75 + 0.25 * (0.5 + 0.5 * sin(_pulse_time * 6.0))


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_transitioning:
		return

	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if flyer_overlay.visible:
			return
		if phone_overlay.visible:
			phone_overlay.close()
			return
		if inventory_overlay.visible:
			inventory_overlay.close()
			return
		if pause_overlay.visible:
			pause_overlay.close()
			return
		pause_overlay.open(false)
		return

	if pause_overlay.visible or flyer_overlay.visible:
		return

	if event.is_action_pressed("phone"):
		get_viewport().set_input_as_handled()
		if DialogueRunner.is_active:
			return
		_toggle_phone()
		return

	if event.is_action_pressed("inventory"):
		get_viewport().set_input_as_handled()
		if DialogueRunner.is_active:
			return
		_toggle_inventory()


func _toggle_phone() -> void:
	if phone_overlay.visible:
		phone_overlay.close()
	else:
		if inventory_overlay.visible:
			inventory_overlay.close()
		phone_overlay.open()
	_refresh_phone_button()


func _toggle_inventory() -> void:
	if inventory_overlay.visible:
		inventory_overlay.close()
	else:
		if phone_overlay.visible:
			phone_overlay.close()
		inventory_overlay.open()


func _toggle_pause() -> void:
	if pause_overlay.visible:
		pause_overlay.close()
	else:
		if phone_overlay.visible:
			phone_overlay.close()
		if inventory_overlay.visible:
			inventory_overlay.close()
		pause_overlay.open(false)


func _on_anxiety_changed(_val: float, _frozen: bool) -> void:
	_update_anxiety_visuals()


func _on_objective_changed(_loc: String, _obj: String) -> void:
	_refresh_hud_texts()


func _on_phone_updated(_tid: String) -> void:
	_refresh_phone_button()


func _refresh_hud_texts() -> void:
	location_lbl.text = "%s  ·  %s" % [GameState.current_chapter.to_upper(), GameState.current_location_label.to_upper()]
	objective_lbl.text = "—  " + GameState.current_objective
	_refresh_phone_button()
	_refresh_bag_button()


func _refresh_phone_button() -> void:
	var unread: int = GameState.get_unread_phone_count()
	phone_btn.text = ("● Phone [Tab]" if unread > 0 else "Phone [Tab]")
	UITheme.apply_button_styles(phone_btn, unread > 0, 11, 10, 3)


func _refresh_bag_button() -> void:
	var count: int = GameState.keepsakes.size()
	bag_btn.text = "Bag (%d) [I]" % count


func _update_top_buttons_visibility() -> void:
	var hide_bars: bool = DialogueRunner.is_active
	top_right_row.visible = show_gameplay_hud and not hide_bars


func _on_keepsake_added(item: Dictionary) -> void:
	_refresh_bag_button()
	toast_item_lbl.text = str(item.get("title", "Keepsake"))
	toast_icon.texture = SpriteSheetHelper.load_texture_safe(str(item.get("icon_path", "")), 32, 32)
	keepsake_toast.visible = true
	keepsake_toast.modulate.a = 0.0

	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(keepsake_toast, "modulate:a", 1.0, 0.25)
	_toast_tween.tween_interval(3.0)
	_toast_tween.tween_property(keepsake_toast, "modulate:a", 0.0, 0.45)
	_toast_tween.tween_callback(func(): keepsake_toast.visible = false)


func _handle_entry_fade_and_title_card() -> void:
	var tc: Dictionary = GameState.pending_title_card.duplicate(true)
	GameState.pending_title_card = {}

	scene_fader.visible = true
	scene_fader.color = Color(0, 0, 0, 1.0)
	GameState.is_transitioning = true

	var main_txt: String = str(tc.get("title", tc.get("time", "")))
	var sub_txt: String = str(tc.get("subtitle", ""))
	if not main_txt.is_empty() or not sub_txt.is_empty():
		title_card_box.visible = true
		title_card_box.modulate.a = 0.0
		title_card_main.text = main_txt
		title_card_sub.text = sub_txt
		title_card_sub.visible = not sub_txt.is_empty()

		var tw := create_tween()
		tw.tween_property(title_card_box, "modulate:a", 1.0, 0.45)
		tw.tween_interval(1.35)
		tw.tween_property(title_card_box, "modulate:a", 0.0, 0.40)
		tw.tween_callback(func(): title_card_box.visible = false)
		tw.tween_property(scene_fader, "color:a", 0.0, 0.55)
		tw.tween_callback(func():
			scene_fader.visible = false
			GameState.is_transitioning = false
		)
	else:
		title_card_box.visible = false
		var tw2 := create_tween()
		tw2.tween_property(scene_fader, "color:a", 0.0, 0.45)
		tw2.tween_callback(func():
			scene_fader.visible = false
			GameState.is_transitioning = false
		)


func perform_scene_transition(scene_path: String, _spawn_id: String, _title_card: Dictionary) -> void:
	GameState.is_transitioning = true
	get_tree().paused = false
	GameState.modal_open = false
	scene_fader.visible = true
	title_card_box.visible = false
	var tw := create_tween()
	tw.tween_property(scene_fader, "color:a", 1.0, 0.45)
	tw.tween_callback(func():
		get_tree().change_scene_to_file(scene_path)
	)
