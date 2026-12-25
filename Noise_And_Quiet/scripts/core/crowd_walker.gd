extends Node2D

## Ambient looping bazaar crowd silhouettes (64x96 cells @ 1.7x scale) emitting public anxiety pressure.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

@export_enum("A", "B") var variant: int = 0
@export var walk_speed: float = 92.0
@export var direction: int = 1
@export var min_x: float = 40.0
@export var max_x: float = 1280.0
@export var loop_wrap: bool = true
@export var anxiety_radius: float = 120.0
@export var anxiety_rate: float = 7.5
@export var silhouette_tint: Color = Color(0.88, 0.84, 0.90, 0.82)
@export var sprite_scale: Vector2 = Vector2(1.7, 1.7)

var _anim_sprite: AnimatedSprite2D = null
var _player: Node2D = null


func _ready() -> void:
	_setup_visuals()


func _setup_visuals() -> void:
	var existing := get_node_or_null("AnimatedSprite2D")
	if existing is AnimatedSprite2D:
		_anim_sprite = existing as AnimatedSprite2D
	else:
		_anim_sprite = AnimatedSprite2D.new()
		_anim_sprite.name = "AnimatedSprite2D"
		add_child(_anim_sprite)

	_anim_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_anim_sprite.offset = Vector2(0, -45)
	_anim_sprite.scale = Vector2.ONE if not scale.is_equal_approx(Vector2.ONE) else sprite_scale
	_anim_sprite.modulate = silhouette_tint
	_anim_sprite.sprite_frames = SpriteSheetHelper.build_frames_from_grid(
		"res://assets/sprites/characters/crowd_silhouettes.png",
		6, 2, 64, 96,
		{
			"walk_0": {"frames": [0, 1, 2, 3, 4, 5], "fps": 6.5, "loop": true},
			"walk_1": {"frames": [6, 7, 8, 9, 10, 11], "fps": 6.5, "loop": true}
		},
		Color(0.15, 0.12, 0.20, 0.85)
	)
	var anim_name: String = "walk_0" if variant == 0 else "walk_1"
	_anim_sprite.play(anim_name)
	_anim_sprite.flip_h = (direction < 0)


func _process(delta: float) -> void:
	var dir_sign: int = -1 if direction < 0 else 1
	position.x += dir_sign * walk_speed * delta

	if loop_wrap:
		if dir_sign > 0 and position.x > max_x:
			position.x = min_x
		elif dir_sign < 0 and position.x < min_x:
			position.x = max_x
	else:
		if position.x >= max_x:
			position.x = max_x
			direction = -1
			if _anim_sprite:
				_anim_sprite.flip_h = true
		elif position.x <= min_x:
			position.x = min_x
			direction = 1
			if _anim_sprite:
				_anim_sprite.flip_h = false

	if anxiety_rate > 0.0 and not DialogueRunner.is_active and not GameState.modal_open:
		if not _player or not is_instance_valid(_player):
			var p := get_tree().get_first_node_in_group("player")
			if p is Node2D:
				_player = p as Node2D
		if _player:
			var dist: float = absf(_player.global_position.x - global_position.x)
			if dist <= anxiety_radius:
				var falloff: float = 1.0 - (dist / anxiety_radius) * 0.5
				GameState.add_anxiety(anxiety_rate * falloff * delta)
