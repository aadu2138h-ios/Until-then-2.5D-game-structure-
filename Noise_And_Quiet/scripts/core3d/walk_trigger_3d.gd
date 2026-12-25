extends Area3D

## Automatic 3D spatial trigger starting a DialogueRunner event when Player3D enters.

@export var dialogue_file: String = "res://data/chapters/chapter_01_25d.json"
@export var event_id: String = ""
@export var once_flag: String = ""
@export var required_flag: String = ""
@export var blocked_event_id: String = ""
@export var one_shot: bool = true
@export var push_back_dx: float = -0.8

var _triggered_locally: bool = false


func _ready() -> void:
	collision_layer = 8
	collision_mask = 2
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	if DialogueRunner.is_active or GameState.is_transitioning:
		return
	if one_shot and _triggered_locally:
		return
	if not once_flag.is_empty() and GameState.has_flag(once_flag):
		return

	if not required_flag.is_empty() and not GameState.has_flag(required_flag):
		if absf(push_back_dx) > 0.05:
			body.position.x += push_back_dx
		if not blocked_event_id.is_empty():
			DialogueRunner.start_event(dialogue_file, blocked_event_id)
		return

	if event_id.is_empty():
		return

	if one_shot:
		_triggered_locally = true
	if not once_flag.is_empty():
		GameState.set_flag(once_flag, true)

	DialogueRunner.start_event(dialogue_file, event_id)
