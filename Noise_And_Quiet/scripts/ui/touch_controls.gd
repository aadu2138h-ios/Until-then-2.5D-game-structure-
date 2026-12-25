extends Control

## Toggleable translucent touch controls (1280x720) above bottom letterbox bar.

const UITheme := preload("res://scripts/ui/ui_theme_helper.gd")

@onready var left_btn: Button = $LeftBtn
@onready var right_btn: Button = $RightBtn
@onready var interact_btn: Button = $InteractBtn
@onready var breathe_btn: Button = $BreatheBtn


func _ready() -> void:
	for btn in [left_btn, right_btn, interact_btn, breathe_btn]:
		UITheme.apply_button_styles(btn, btn == interact_btn, 15, 12, 8)
		btn.modulate.a = 0.80

	_bind_hold_action(left_btn, "move_left")
	_bind_hold_action(right_btn, "move_right")
	_bind_hold_action(breathe_btn, "hold_breathe")
	interact_btn.pressed.connect(func():
		Input.action_press("interact")
		get_tree().create_timer(0.06).timeout.connect(func(): Input.action_release("interact"))
	)
	_refresh_visibility()
	if GameState:
		GameState.settings_changed.connect(_refresh_visibility)


func _bind_hold_action(btn: Button, action_name: String) -> void:
	btn.button_down.connect(func(): Input.action_press(action_name))
	btn.button_up.connect(func(): Input.action_release(action_name))


func _process(_delta: float) -> void:
	_refresh_visibility()


func _refresh_visibility() -> void:
	var enabled: bool = GameState and bool(GameState.settings.get("touch_controls", false))
	var blocked: bool = DialogueRunner.is_active or GameState.modal_open
	visible = enabled and not blocked
