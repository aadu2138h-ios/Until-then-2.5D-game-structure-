extends Node2D

## Cutscene-capable NPC actor (64x96 cells @ 1.7x scale) with automatic SpriteFrames and walk/sit helpers.

signal walk_finished()

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

@export_enum("manali", "bystander", "stalker", "aadarsh") var character_id: String = "manali"
@export var sprite_sheet_path: String = ""
@export var initial_anim: String = "idle"
@export var initial_facing: int = -1
@export var add_shadow: bool = true
@export var sprite_scale: Vector2 = Vector2(1.7, 1.7)

var anim_sprite: AnimatedSprite2D = null
var shadow_sprite: Sprite2D = null
var facing: int = -1
var _walking: bool = false
var _target_x: float = 0.0
var _walk_speed: float = 170.0
var _post_walk_anim: String = "idle"


func _ready() -> void:
	_setup_nodes()
	_build_character_frames()
	set_facing(initial_facing)
	play_anim(initial_anim)


func _setup_nodes() -> void:
	var existing_spr := get_node_or_null("AnimatedSprite2D")
	if existing_spr is AnimatedSprite2D:
		anim_sprite = existing_spr as AnimatedSprite2D
	else:
		anim_sprite = AnimatedSprite2D.new()
		anim_sprite.name = "AnimatedSprite2D"
		add_child(anim_sprite)

	anim_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	anim_sprite.offset = Vector2(0, -45)
	# If the parent Node2D already overrides scale (e.g., Stalker at 1.55), avoid double-scaling.
	var custom_root_scale: bool = not scale.is_equal_approx(Vector2.ONE)
	anim_sprite.scale = Vector2.ONE if custom_root_scale else sprite_scale

	if add_shadow:
		var existing_shadow := get_node_or_null("Shadow")
		if existing_shadow is Sprite2D:
			shadow_sprite = existing_shadow as Sprite2D
		else:
			shadow_sprite = Sprite2D.new()
			shadow_sprite.name = "Shadow"
			shadow_sprite.z_index = -1
			shadow_sprite.position = Vector2(0, 2)
			add_child(shadow_sprite)
		if shadow_sprite.texture == null:
			shadow_sprite.texture = SpriteSheetHelper.load_texture_safe(
				"res://assets/sprites/props/shadow_blob.png", 48, 16, Color(0.0, 0.0, 0.0, 0.35)
			)
		shadow_sprite.scale = Vector2(1.0, 0.9) if custom_root_scale else Vector2(1.35, 1.15)


func _build_character_frames() -> void:
	var path: String = sprite_sheet_path
	var cols: int = 8
	var rows: int = 3
	var anims: Dictionary = {}
	var fallback := Color(0.7, 0.45, 0.5, 1.0)

	match character_id:
		"manali":
			if path.is_empty():
				path = "res://assets/sprites/characters/manali_sheet.png"
			cols = 8
			rows = 3
			anims = {
				"idle": {"frames": [0, 1, 2, 3], "fps": 4.0, "loop": true},
				"sit_peanut": {"frames": [4, 5], "fps": 2.0, "loop": true},
				"sit": {"frames": [4, 5], "fps": 2.0, "loop": true},
				"stand_chaos": {"frames": [6, 7], "fps": 3.0, "loop": true},
				"walk": {"frames": [8, 9, 10, 11, 12, 13], "fps": 8.0, "loop": true},
				"flick_ticket": {"frames": [14, 15], "fps": 5.0, "loop": false}
			}
			fallback = Color(0.45, 0.25, 0.38, 1.0)
		"bystander":
			if path.is_empty():
				path = "res://assets/sprites/characters/bystander_sheet.png"
			cols = 4
			rows = 2
			anims = {
				"idle": {"frames": [0, 1, 2, 3], "fps": 4.0, "loop": true},
				"walk": {"frames": [4, 5, 6, 7], "fps": 7.0, "loop": true}
			}
			fallback = Color(0.45, 0.45, 0.48, 1.0)
		"stalker":
			if path.is_empty():
				path = "res://assets/sprites/characters/stalker_silhouette.png"
			cols = 2
			rows = 1
			anims = {
				"idle": {"frames": [0, 0, 0, 1, 0], "fps": 2.2, "loop": true},
				"glint": {"frames": [1], "fps": 1.0, "loop": true},
				"dark": {"frames": [0], "fps": 1.0, "loop": true}
			}
			fallback = Color(0.06, 0.07, 0.11, 1.0)
		"aadarsh":
			if path.is_empty():
				path = "res://assets/sprites/characters/aadarsh_sheet.png"
			cols = 8
			rows = 3
			anims = {
				"idle": {"frames": [0, 1, 2, 3], "fps": 4.0, "loop": true},
				"sit": {"frames": [4, 5], "fps": 2.0, "loop": true},
				"phone": {"frames": [6, 7], "fps": 3.0, "loop": true},
				"walk": {"frames": [8, 9, 10, 11, 12, 13], "fps": 8.0, "loop": true},
				"breathe_panic": {"frames": [14, 15], "fps": 4.0, "loop": true},
				"interact": {"frames": [16, 17, 18, 19], "fps": 8.0, "loop": false}
			}
			fallback = Color(0.28, 0.36, 0.56, 1.0)

	anim_sprite.sprite_frames = SpriteSheetHelper.build_frames_from_grid(
		path, cols, rows, 64, 96, anims, fallback
	)


func _process(delta: float) -> void:
	if not _walking:
		return
	var dx: float = _target_x - position.x
	if absf(dx) <= maxf(3.0, _walk_speed * delta):
		position.x = _target_x
		_walking = false
		play_anim(_post_walk_anim)
		walk_finished.emit()
		return

	var dir: int = -1 if dx < 0.0 else 1
	set_facing(dir)
	position.x += dir * _walk_speed * delta


func walk_to_x(target_x: float, speed: float = 170.0, end_anim: String = "idle") -> void:
	_target_x = target_x
	_walk_speed = maxf(20.0, speed)
	_post_walk_anim = end_anim
	if absf(_target_x - position.x) <= 3.0:
		position.x = _target_x
		play_anim(_post_walk_anim)
		walk_finished.emit()
		return
	_walking = true
	play_anim("walk")
	await walk_finished


func set_facing(dir: int) -> void:
	facing = -1 if dir < 0 else 1
	if anim_sprite:
		anim_sprite.flip_h = (facing < 0)


func play_anim(anim_name: String) -> void:
	if not anim_sprite or not anim_sprite.sprite_frames:
		return
	if anim_sprite.sprite_frames.has_animation(anim_name):
		anim_sprite.play(anim_name)
	elif anim_sprite.sprite_frames.has_animation("idle"):
		anim_sprite.play("idle")


func sit() -> void:
	if anim_sprite and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("sit_peanut"):
		play_anim("sit_peanut")
	else:
		play_anim("sit")


func stand() -> void:
	play_anim("idle")
