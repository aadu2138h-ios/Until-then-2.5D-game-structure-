extends Node3D

## Cutscene-capable 2.5D NPC actor (AnimatedSprite3D shaded, alpha_cut, shadow casting).

signal walk_finished()

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

@export_enum("manali", "keeper", "crowd", "bystander_plaid", "bystander_hoodie", "stalker", "aadarsh") var character_id: String = "manali"
@export var sprite_sheet_path: String = ""
@export var initial_anim: String = "idle"
@export var initial_facing: int = -1
@export var pixel_size: float = 0.0155

var anim_sprite: AnimatedSprite3D = null
var facing: int = -1
var _walking: bool = false
var _target_pos: Vector3 = Vector3.ZERO
var _walk_use_z: bool = false
var _walk_speed: float = 3.0
var _post_walk_anim: String = "idle"


func _ready() -> void:
	_setup_sprite()
	_build_character_frames()
	set_facing(initial_facing)
	play_anim(initial_anim)


func _setup_sprite() -> void:
	var existing := get_node_or_null("AnimatedSprite3D")
	if existing is AnimatedSprite3D:
		anim_sprite = existing as AnimatedSprite3D
	else:
		anim_sprite = AnimatedSprite3D.new()
		anim_sprite.name = "AnimatedSprite3D"
		add_child(anim_sprite)

	anim_sprite.shaded = true
	anim_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	anim_sprite.alpha_scissor_threshold = 0.5
	anim_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	anim_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	anim_sprite.pixel_size = pixel_size
	anim_sprite.offset = Vector2(0, 64)


func _build_character_frames() -> void:
	var path: String = sprite_sheet_path
	var anims: Dictionary = {}
	var fallback := Color(0.7, 0.45, 0.5, 1.0)

	match character_id:
		"manali":
			if path.is_empty():
				path = "res://assets/sprites/characters/manali_3d_sheet.png"
			anims = {
				"idle": {"frames": [0, 1, 2, 3, 4, 5], "fps": 5.5, "loop": true},
				"walk": {"frames": [6, 7, 8, 9, 10, 11], "fps": 8.5, "loop": true},
				"flashlight_walk": {"frames": [12, 13, 14, 15, 16, 17], "fps": 8.0, "loop": true},
				"run": {"frames": [18, 19, 20, 21, 22, 23], "fps": 11.5, "loop": true},
				"sit_peanut": {"frames": [0, 1, 2], "fps": 2.5, "loop": true},
				"sit": {"frames": [0, 1], "fps": 2.5, "loop": true},
				"stand_chaos": {"frames": [0, 1, 2], "fps": 4.0, "loop": true},
				"flick_ticket": {"frames": [6, 7], "fps": 5.0, "loop": false}
			}
			fallback = Color(0.45, 0.25, 0.38, 1.0)
		"keeper":
			if path.is_empty():
				path = "res://assets/sprites/characters/market_npcs_3d_sheet.png"
			anims = {
				"idle": {"frames": [0, 1, 2, 3, 4, 5], "fps": 4.5, "loop": true},
				"gesture": {"frames": [6, 7, 8, 9, 10, 11], "fps": 5.5, "loop": true},
				"walk": {"frames": [6, 7, 8, 9, 10, 11], "fps": 7.0, "loop": true}
			}
			fallback = Color(0.58, 0.42, 0.28, 1.0)
		"crowd":
			if path.is_empty():
				path = "res://assets/sprites/characters/market_npcs_3d_sheet.png"
			anims = {
				"idle": {"frames": [12, 13, 14, 15], "fps": 4.0, "loop": true},
				"walk": {"frames": [12, 13, 14, 15, 16, 17], "fps": 7.5, "loop": true},
				"walk_b": {"frames": [18, 19, 20, 21, 22, 23], "fps": 7.5, "loop": true}
			}
			fallback = Color(0.22, 0.20, 0.28, 0.9)
		"bystander_plaid":
			if path.is_empty():
				path = "res://assets/sprites/characters/bystanders_3d_sheet.png"
			anims = {
				"idle": {"frames": [0, 1, 2, 3, 4, 5], "fps": 4.5, "loop": true},
				"laugh": {"frames": [1, 2, 3, 4, 5], "fps": 6.0, "loop": true},
				"startle": {"frames": [6, 7], "fps": 6.0, "loop": false},
				"walk": {"frames": [8, 9, 10, 11], "fps": 8.0, "loop": true}
			}
			fallback = Color(0.65, 0.24, 0.26, 1.0)
		"bystander_hoodie":
			if path.is_empty():
				path = "res://assets/sprites/characters/bystanders_3d_sheet.png"
			anims = {
				"idle": {"frames": [12, 13, 14, 15, 16, 17], "fps": 4.5, "loop": true},
				"laugh": {"frames": [13, 14, 15, 16], "fps": 6.0, "loop": true},
				"startle": {"frames": [18, 19, 20], "fps": 6.0, "loop": false},
				"walk": {"frames": [20, 21, 22, 23], "fps": 8.0, "loop": true}
			}
			fallback = Color(0.45, 0.48, 0.52, 1.0)
		"stalker":
			if path.is_empty():
				path = "res://assets/sprites/characters/stalker_3d_sheet.png"
			anims = {
				"idle": {"frames": [0, 1, 2, 3, 4, 5], "fps": 4.0, "loop": true},
				"glint": {"frames": [6, 7, 8, 9, 10, 11], "fps": 5.5, "loop": true},
				"walk": {"frames": [12, 13, 14, 15, 16, 17], "fps": 7.5, "loop": true},
				"vanish": {"frames": [18, 19, 20, 21], "fps": 8.0, "loop": false}
			}
			fallback = Color(0.06, 0.07, 0.11, 1.0)
		"aadarsh":
			if path.is_empty():
				path = "res://assets/sprites/characters/aadarsh_3d_sheet.png"
			anims = {
				"idle": {"frames": [0, 1, 2, 3, 4, 5], "fps": 5.5, "loop": true},
				"walk": {"frames": [6, 7, 8, 9, 10, 11], "fps": 8.5, "loop": true},
				"run": {"frames": [12, 13, 14, 15, 16, 17], "fps": 11.5, "loop": true},
				"phone": {"frames": [19, 20, 21, 22, 23], "fps": 4.0, "loop": true}
			}
			fallback = Color(0.28, 0.36, 0.56, 1.0)

	anim_sprite.sprite_frames = SpriteSheetHelper.build_frames_from_grid(
		path, 6, 4, 160, 144, anims, fallback
	)


func _process(delta: float) -> void:
	if not _walking:
		return
	var dx: float = _target_pos.x - position.x
	var dz: float = (_target_pos.z - position.z) if _walk_use_z else 0.0
	var dist: float = sqrt(dx * dx + dz * dz)
	if dist <= maxf(0.05, _walk_speed * delta):
		position.x = _target_pos.x
		if _walk_use_z:
			position.z = _target_pos.z
		_walking = false
		play_anim(_post_walk_anim)
		walk_finished.emit()
		return

	var dir_vec := Vector2(dx, dz).normalized()
	if absf(dir_vec.x) > 0.05:
		set_facing(-1 if dir_vec.x < 0.0 else 1)
	position.x += dir_vec.x * _walk_speed * delta
	if _walk_use_z:
		position.z += dir_vec.y * _walk_speed * delta


func walk_to_x(target_x: float, speed: float = 3.0, end_anim: String = "idle") -> void:
	_target_pos = Vector3(target_x, position.y, position.z)
	_walk_use_z = false
	_walk_speed = maxf(0.4, speed)
	_post_walk_anim = end_anim
	if absf(target_x - position.x) <= 0.05:
		position.x = target_x
		play_anim(_post_walk_anim)
		walk_finished.emit()
		return
	_walking = true
	play_anim("walk")
	await walk_finished


func walk_to_pos(target_pos: Vector3, speed: float = 3.0, end_anim: String = "idle") -> void:
	_target_pos = target_pos
	_walk_use_z = true
	_walk_speed = maxf(0.4, speed)
	_post_walk_anim = end_anim
	if Vector2(target_pos.x - position.x, target_pos.z - position.z).length() <= 0.05:
		position.x = target_pos.x
		position.z = target_pos.z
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


func vanish() -> void:
	if anim_sprite and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("vanish"):
		anim_sprite.play("vanish")
		await anim_sprite.animation_finished
	var tw := create_tween()
	tw.tween_property(anim_sprite, "modulate:a", 0.0, 0.25)
	await tw.finished
	visible = false
	anim_sprite.modulate.a = 1.0
