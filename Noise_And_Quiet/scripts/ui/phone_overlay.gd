extends Control

## Smartphone chat & notifications overlay (1280x720) toggled via [Tab] or [P].

signal closed()

const UITheme := preload("res://scripts/ui/ui_theme_helper.gd")

@onready var dim_rect: ColorRect = $DimRect
@onready var phone_frame: PanelContainer = $PhoneFrame
@onready var threads_box: VBoxContainer = $PhoneFrame/MainVBox/BodyHBox/ThreadsScroll/ThreadsBox
@onready var chat_header: Label = $PhoneFrame/MainVBox/BodyHBox/ChatCol/ChatHeader
@onready var messages_scroll: ScrollContainer = $PhoneFrame/MainVBox/BodyHBox/ChatCol/MessagesScroll
@onready var messages_box: VBoxContainer = $PhoneFrame/MainVBox/BodyHBox/ChatCol/MessagesScroll/MessagesBox
@onready var close_btn: Button = $PhoneFrame/MainVBox/TopBar/CloseBtn
@onready var title_lbl: Label = $PhoneFrame/MainVBox/TopBar/PhoneTitle

var _selected_thread_id: String = ""


func _ready() -> void:
	visible = false
	_apply_styles()
	close_btn.pressed.connect(close)
	if GameState:
		GameState.phone_updated.connect(_on_phone_updated)


func _apply_styles() -> void:
	phone_frame.add_theme_stylebox_override(
		"panel", UITheme.make_panel_style(Color(0.05, 0.07, 0.12, 0.98), Color(0.32, 0.56, 0.88, 0.92), 2, 16, 14, 10)
	)
	UITheme.style_label(title_lbl, 16, Color(0.55, 0.80, 1.0, 1.0))
	UITheme.style_label(chat_header, 16, UITheme.COL_TEXT_AMBER)
	UITheme.apply_button_styles(close_btn, false, 13, 12, 5)


func open() -> void:
	visible = true
	GameState.modal_open = true
	AudioManager.play_sfx("ui_blip", 0.02, -8.0)
	_refresh_view()
	close_btn.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	GameState.modal_open = false
	AudioManager.play_sfx("ui_back", 0.02, -8.0)
	closed.emit()


func _on_phone_updated(_thread_id: String) -> void:
	if visible:
		_refresh_view()


func _refresh_view() -> void:
	for child in threads_box.get_children():
		child.queue_free()

	var threads: Array = GameState.phone_threads
	if threads.is_empty():
		chat_header.text = "No messages"
		_clear_messages()
		return

	if _selected_thread_id.is_empty():
		_selected_thread_id = str(threads[0].get("id", ""))

	var selected_thread: Dictionary = threads[0]
	for t_var in threads:
		if not (t_var is Dictionary):
			continue
		var t: Dictionary = t_var
		var tid: String = str(t.get("id", ""))
		var tname: String = str(t.get("name", tid))
		var is_unread: bool = bool(t.get("unread", false))
		var is_selected: bool = (tid == _selected_thread_id)
		if is_selected:
			selected_thread = t

		var btn := Button.new()
		btn.text = ("● " if is_unread else "") + tname
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UITheme.apply_button_styles(btn, is_selected, 14, 10, 6)
		btn.pressed.connect(func():
			_selected_thread_id = tid
			GameState.mark_thread_read(tid)
			_refresh_view()
		)
		threads_box.add_child(btn)

	GameState.mark_thread_read(str(selected_thread.get("id", "")))
	chat_header.text = str(selected_thread.get("name", ""))
	_render_messages(selected_thread.get("messages", []))


func _clear_messages() -> void:
	for child in messages_box.get_children():
		child.queue_free()


func _render_messages(msgs: Array) -> void:
	_clear_messages()
	for m_var in msgs:
		if not (m_var is Dictionary):
			continue
		var m: Dictionary = m_var
		var sender: String = str(m.get("sender", ""))
		var msg_text: String = str(m.get("text", ""))
		var time_str: String = str(m.get("time", ""))
		var is_self: bool = (sender.to_lower() == "aadarsh" or sender.to_lower() == "you")

		var bubble := PanelContainer.new()
		var bg: Color = Color(0.14, 0.22, 0.38, 0.95) if is_self else Color(0.11, 0.13, 0.19, 0.95)
		var border: Color = Color(0.35, 0.56, 0.88, 0.85) if is_self else Color(0.34, 0.38, 0.48, 0.85)
		bubble.add_theme_stylebox_override("panel", UITheme.make_panel_style(bg, border, 1, 12, 8, 6))

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		bubble.add_child(col)

		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = msg_text
		UITheme.style_label(lbl, 14, UITheme.COL_TEXT_MAIN)
		col.add_child(lbl)

		if not time_str.is_empty():
			var t_lbl := Label.new()
			t_lbl.text = "%s · %s" % [sender, time_str]
			t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if is_self else HORIZONTAL_ALIGNMENT_LEFT
			UITheme.style_label(t_lbl, 11, UITheme.COL_TEXT_DIM)
			col.add_child(t_lbl)

		messages_box.add_child(bubble)

	await get_tree().process_frame
	if messages_scroll:
		messages_scroll.scroll_vertical = int(messages_scroll.get_v_scroll_bar().max_value)
