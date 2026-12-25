extends Node3D

## Ambient looping 2.5D bazaar crowd walkers using market_npcs_3d_sheet.png + public anxiety pressure.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

@export_enum("A", "B") var variant: int = 0
@export var walk_speed: float = 2.0
@export var direction: int = 1
@export var min_x: float = 1.0
@export var max_x: float = 17.5
@export var loop_wrap: bool = true
@export var anxiety_radius: float = 2.4
@export var anxiety_rate: float = 7.5
@export var silhouette_tint: Color = Color(0.92, 0.88, 0.94, 0.96)
@export var pixel_size: float = 0.0155

var _anim_sprite: AnimatedSprite3D = null
var _player: Node3D = null


func _ready() -> void:
	_setup_visuals()


func _setup_visuals() -> void:
	var existing := get_node_or_null("AnimatedSprite3D")
	if existing is AnimatedSprite3D:
		_anim_sprite = existing as AnimatedSprite3D
	else:
		_anim_sprite = AnimatedSprite3D.new()
		_anim_sprite.name = "AnimatedSprite3D"
		add_child(_anim_sprite)

	_anim_sprite.shaded = true
	_anim_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_anim_sprite.alpha_scissor_threshold = 0.5
	_anim_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_anim_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_anim_sprite.pixel_size = pixel_size
	_anim_sprite.offset = Vector2(0, 64)
	_anim_sprite.modulate = silhouette_tint
	_anim_sprite.sprite_frames = SpriteSheetHelper.build_frames_from_grid(
		"res://assets/sprites/characters/market_npcs_3d_sheet.png",
		6, 4, 160, 144,
		{
			"walk_0": {"frames": [12, 13, 14, 15, 16, 17], "fps": 7.0, "loop": true},
			"walk_1": {"frames": [18, 19, 20, 21, 22, 23], "fps": 7.0, "loop": true}
		},
		Color(0.18, 0.16, 0.24, 0.92)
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
			if p is Node3D:
				_player = p as Node3D
		if _player:
			var dist: float = Vector2(_player.global_position.x - global_position.x, _player.global_position.z - global_position.z).length()
			if dist <= anxiety_radius:
				var falloff: float = 1.0 - (dist / anxiety_radius) * 0.5
				GameState.add_anxiety(anxiety_rate * falloff * delta)
