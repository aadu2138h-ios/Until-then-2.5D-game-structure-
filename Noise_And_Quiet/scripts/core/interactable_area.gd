extends Area2D

## World object or NPC inspection point that displays a glinting sparkle and launches a DialogueRunner event.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

@export var prompt_label: String = "Inspect"
@export var dialogue_file: String = "res://data/chapters/chapter_01.json"
@export var event_id: String = ""
@export var repeat_event_id: String = ""
@export var once_flag: String = ""
@export var auto_set_once_flag: bool = true
@export var show_glint: bool = true
@export var glint_offset: Vector2 = Vector2(0, -64)
@export var prompt_offset: Vector2 = Vector2(0, -108)
@export var one_shot_disable: bool = false

var _glint_sprite: AnimatedSprite2D = null
var _glint_time: float = 0.0


func _ready() -> void:
	collision_layer = 4
	collision_mask = 2
	_setup_glint()
	_refresh_glint_state()
	if GameState:
		GameState.flag_changed.connect(_on_flag_changed)


func _setup_glint() -> void:
	if not show_glint:
		return
	var existing := get_node_or_null("GlintSprite")
	if existing is AnimatedSprite2D:
		_glint_sprite = existing as AnimatedSprite2D
	else:
		_glint_sprite = AnimatedSprite2D.new()
		_glint_sprite.name = "GlintSprite"
		_glint_sprite.position = glint_offset
		_glint_sprite.z_index = 10
		add_child(_glint_sprite)

	_glint_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_glint_sprite.scale = Vector2(1.6, 1.6)
	_glint_sprite.sprite_frames = SpriteSheetHelper.build_frames_from_grid(
		"res://assets/sprites/ui/glint_sparkle.png",
		3, 1, 16, 16,
		{"sparkle": {"frames": [0, 1, 2, 1], "fps": 4.5, "loop": true}},
		Color(1.0, 0.92, 0.65, 1.0)
	)
	_glint_sprite.play("sparkle")


func _process(delta: float) -> void:
	if _glint_sprite and _glint_sprite.visible:
		_glint_time += delta
		_glint_sprite.position = glint_offset + Vector2(0, sin(_glint_time * 3.2) * 1.5)


func _on_flag_changed(flag_name: String, _value: Variant) -> void:
	if flag_name == once_flag:
		_refresh_glint_state()


func _refresh_glint_state() -> void:
	if not _glint_sprite:
		return
	var already_done: bool = not once_flag.is_empty() and GameState.has_flag(once_flag)
	_glint_sprite.visible = show_glint and not already_done


func can_interact() -> bool:
	if one_shot_disable and not once_flag.is_empty() and GameState.has_flag(once_flag):
		return false
	if event_id.is_empty():
		return false
	return true


func get_prompt_global_position() -> Vector2:
	return global_position + prompt_offset


func interact(_player: Node = null) -> void:
	if not can_interact():
		return
	var already_read: bool = not once_flag.is_empty() and GameState.has_flag(once_flag)
	var chosen_event: String = event_id
	if already_read and not repeat_event_id.is_empty():
		chosen_event = repeat_event_id

	if auto_set_once_flag and not once_flag.is_empty() and not already_read:
		GameState.set_flag(once_flag, true)
		_refresh_glint_state()

	AudioManager.play_sfx("ui_blip", 0.03, -8.0)
	DialogueRunner.start_event(dialogue_file, chosen_event)
