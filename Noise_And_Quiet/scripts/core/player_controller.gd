extends CharacterBody2D

## Playable character controller for Aadarsh (64x96 cells @ 1.7x scale) with smooth movement,
## steady breathing, SpriteFrames state machine, footstep SFX, and [E] Interact pill prompt.

signal walk_finished()
signal breathing_changed(is_breathing: bool)

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

@export var move_speed: float = 195.0
@export var accel: float = 1400.0
@export var decel: float = 1600.0
@export var gravity: float = 1800.0
@export var footstep_sfx: String = "footstep"
@export var min_x: float = -100000.0
@export var max_x: float = 100000.0
@export var breathing_calm_rate: float = 18.0

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var shadow_sprite: Sprite2D = $Shadow
@onready var interaction_detector: Area2D = $InteractionDetector

var facing: int = 1
var is_steadying_breath: bool = false
var _cutscene_anim: String = ""
var _cutscene_walking: bool = false
var _walk_target_x: float = 0.0
var _walk_speed: float = 180.0
var _last_walk_frame: int = -1
var _overlapping_interactables: Array = []

var _prompt_root: Node2D = null
var _prompt_panel: PanelContainer = null
var _prompt_text_lbl: Label = null
var _prompt_last_text: String = ""
var _prompt_time: float = 0.0
var _breath_sound_timer: float = 0.0


func _ready() -> void:
	add_to_group("player")
	_setup_visuals()
	_setup_prompt_pill()
	_connect_detector()


func _setup_visuals() -> void:
	var anims := {
		"idle": {"frames": [0, 1, 2, 3], "fps": 4.0, "loop": true},
		"sit": {"frames": [4, 5], "fps": 2.0, "loop": true},
		"phone": {"frames": [6, 7], "fps": 3.0, "loop": true},
		"walk": {"frames": [8, 9, 10, 11, 12, 13], "fps": 8.0, "loop": true},
		"breathe_panic": {"frames": [14, 15], "fps": 4.0, "loop": true},
		"interact": {"frames": [16, 17, 18, 19], "fps": 8.0, "loop": false}
	}
	anim_sprite.sprite_frames = SpriteSheetHelper.build_frames_from_grid(
		"res://assets/sprites/characters/aadarsh_sheet.png",
		8, 3, 64, 96, anims, Color(0.28, 0.36, 0.56, 1.0)
	)
	anim_sprite.offset = Vector2(0, -45)
	anim_sprite.scale = Vector2(1.7, 1.7)
	anim_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	anim_sprite.play("idle")

	if shadow_sprite:
		shadow_sprite.texture = SpriteSheetHelper.load_texture_safe(
			"res://assets/sprites/props/shadow_blob.png", 48, 16, Color(0.0, 0.0, 0.0, 0.35)
		)
		shadow_sprite.position = Vector2(0, 2)
		shadow_sprite.scale = Vector2(1.35, 1.15)


func _setup_prompt_pill() -> void:
	_prompt_root = Node2D.new()
	_prompt_root.name = "PromptPillRoot"
	_prompt_root.top_level = true
	_prompt_root.z_index = 60
	_prompt_root.visible = false
	add_child(_prompt_root)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.065, 0.105, 0.88)
	sb.border_color = Color(0.92, 0.75, 0.42, 0.72)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	_prompt_panel.add_theme_stylebox_override("panel", sb)
	_prompt_root.add_child(_prompt_panel)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 6)
	_prompt_panel.add_child(hbox)

	var key_badge := PanelContainer.new()
	key_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var key_sb := StyleBoxFlat.new()
	key_sb.bg_color = Color(0.95, 0.76, 0.38, 0.96)
	key_sb.set_corner_radius_all(3)
	key_sb.content_margin_left = 5
	key_sb.content_margin_right = 5
	key_sb.content_margin_top = 1
	key_sb.content_margin_bottom = 1
	key_badge.add_theme_stylebox_override("panel", key_sb)
	hbox.add_child(key_badge)

	var key_lbl := Label.new()
	key_lbl.text = "E"
	key_lbl.add_theme_font_size_override("font_size", 12)
	key_lbl.add_theme_color_override("font_color", Color(0.07, 0.07, 0.11, 1.0))
	key_badge.add_child(key_lbl)

	_prompt_text_lbl = Label.new()
	_prompt_text_lbl.text = "Interact"
	_prompt_text_lbl.add_theme_font_size_override("font_size", 12)
	_prompt_text_lbl.add_theme_color_override("font_color", Color(0.96, 0.94, 0.89, 1.0))
	hbox.add_child(_prompt_text_lbl)


func _connect_detector() -> void:
	if not interaction_detector:
		return
	interaction_detector.area_entered.connect(_on_detector_area_entered)
	interaction_detector.area_exited.connect(_on_detector_area_exited)


func _physics_process(delta: float) -> void:
	_prompt_time += delta
	_update_prompt_pill()

	if _cutscene_walking:
		_process_cutscene_walk(delta)
		return

	var input_locked: bool = DialogueRunner.is_active or GameState.modal_open or GameState.is_transitioning

	if not is_on_floor():
		if _has_floor_below():
			velocity.y += gravity * delta
		else:
			velocity.y = 0.0
	else:
		velocity.y = 0.0

	if input_locked:
		velocity.x = move_toward(velocity.x, 0.0, decel * delta)
		_set_breathing(false)
		move_and_slide()
		_update_animation()
		return

	var holding_breath: bool = Input.is_action_pressed("hold_breathe")
	if holding_breath and absf(velocity.x) < 15.0:
		_set_breathing(true)
		velocity.x = move_toward(velocity.x, 0.0, decel * delta)
		if not GameState.anxiety_frozen and not GameState.anxiety_locked_zero and GameState.anxiety > 0.0:
			GameState.add_anxiety(-breathing_calm_rate * delta)
		_breath_sound_timer += delta
		if _breath_sound_timer >= 1.2:
			_breath_sound_timer = 0.0
	else:
		_set_breathing(false)
		var move_axis: float = Input.get_axis("move_left", "move_right")
		if absf(move_axis) > 0.05:
			var dir: int = -1 if move_axis < 0.0 else 1
			set_facing(dir)
			velocity.x = move_toward(velocity.x, move_axis * move_speed, accel * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, decel * delta)

	move_and_slide()
	position.x = clampf(position.x, min_x, max_x)
	_update_animation()
	_process_footsteps()


func _unhandled_input(event: InputEvent) -> void:
	if DialogueRunner.is_active or GameState.modal_open or GameState.is_transitioning or _cutscene_walking:
		return
	if event.is_action_pressed("interact"):
		var nearest := _get_nearest_interactable()
		if nearest and nearest.has_method("interact"):
			get_viewport().set_input_as_handled()
			play_anim("interact")
			nearest.interact(self)
			if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("interact"):
				await get_tree().create_timer(0.35).timeout
				if _cutscene_anim == "interact" and not DialogueRunner.is_active:
					_cutscene_anim = ""


func _process_cutscene_walk(delta: float) -> void:
	var dx: float = _walk_target_x - position.x
	if absf(dx) <= maxf(3.0, _walk_speed * delta):
		position.x = _walk_target_x
		velocity = Vector2.ZERO
		_cutscene_walking = false
		_update_animation()
		walk_finished.emit()
		return

	var dir: int = -1 if dx < 0.0 else 1
	set_facing(dir)
	position.x += dir * _walk_speed * delta
	anim_sprite.play("walk")
	_process_footsteps()


func _has_floor_below() -> bool:
	var space := get_world_2d().direct_space_state
	if not space:
		return false
	var query := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -8), global_position + Vector2(0, 120), 1)
	var hit := space.intersect_ray(query)
	return not hit.is_empty()


func _set_breathing(active: bool) -> void:
	if is_steadying_breath != active:
		is_steadying_breath = active
		if not active:
			_breath_sound_timer = 0.0
		breathing_changed.emit(active)


func _update_animation() -> void:
	if not anim_sprite or not anim_sprite.sprite_frames:
		return

	var target_anim: String = "idle"
	if not _cutscene_anim.is_empty():
		target_anim = _cutscene_anim
	elif is_steadying_breath:
		target_anim = "breathe_panic"
	elif absf(velocity.x) > 8.0:
		target_anim = "walk"
	elif GameState.anxiety >= 65.0 and not GameState.anxiety_locked_zero:
		target_anim = "breathe_panic"

	if anim_sprite.sprite_frames.has_animation(target_anim) and anim_sprite.animation != target_anim:
		anim_sprite.play(target_anim)


func _process_footsteps() -> void:
	if anim_sprite.animation != "walk":
		_last_walk_frame = -1
		return
	var f: int = anim_sprite.frame
	if f != _last_walk_frame:
		_last_walk_frame = f
		if f == 1 or f == 4:
			AudioManager.play_sfx(footstep_sfx, 0.08, -10.0)


func walk_to_x(target_x: float, speed: float = 180.0) -> void:
	_cutscene_anim = ""
	_walk_target_x = target_x
	_walk_speed = maxf(20.0, speed)
	if absf(_walk_target_x - position.x) <= 3.0:
		position.x = _walk_target_x
		walk_finished.emit()
		return
	_cutscene_walking = true
	await walk_finished


func set_facing(dir: int) -> void:
	facing = -1 if dir < 0 else 1
	if anim_sprite:
		anim_sprite.flip_h = (facing < 0)


func play_anim(anim_name: String) -> void:
	var clean := anim_name.strip_edges()
	if clean.is_empty() or clean == "reset" or clean == "default":
		_cutscene_anim = ""
		_update_animation()
		return
	_cutscene_anim = clean
	if anim_sprite and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation(clean):
		anim_sprite.play(clean)


func clear_cutscene_anim() -> void:
	_cutscene_anim = ""
	_update_animation()


func _on_detector_area_entered(area: Area2D) -> void:
	if area.has_method("interact") and not _overlapping_interactables.has(area):
		_overlapping_interactables.append(area)


func _on_detector_area_exited(area: Area2D) -> void:
	_overlapping_interactables.erase(area)


func _get_nearest_interactable() -> Area2D:
	var best: Area2D = null
	var best_dist: float = INF
	for i in range(_overlapping_interactables.size() - 1, -1, -1):
		var item: Variant = _overlapping_interactables[i]
		if not is_instance_valid(item):
			_overlapping_interactables.remove_at(i)
			continue
		var area := item as Area2D
		if area.has_method("can_interact") and not area.can_interact():
			continue
		var d: float = absf(area.global_position.x - global_position.x)
		if d < best_dist:
			best_dist = d
			best = area
	return best


func _update_prompt_pill() -> void:
	if not _prompt_root:
		return
	if DialogueRunner.is_active or GameState.modal_open or GameState.is_transitioning or _cutscene_walking:
		_prompt_root.visible = false
		return

	var target := _get_nearest_interactable()
	if target == null:
		_prompt_root.visible = false
		return

	var label_text: String = "Interact"
	if "prompt_label" in target and not str(target.prompt_label).is_empty():
		label_text = str(target.prompt_label)
	if label_text != _prompt_last_text:
		_prompt_last_text = label_text
		_prompt_text_lbl.text = label_text
		_prompt_panel.reset_size()

	_prompt_panel.position = Vector2(-_prompt_panel.size.x * 0.5, -_prompt_panel.size.y)
	_prompt_root.visible = true
	var anchor: Vector2 = target.global_position + Vector2(0, -104)
	if target.has_method("get_prompt_global_position"):
		anchor = target.get_prompt_global_position()
	_prompt_root.global_position = anchor + Vector2(0, sin(_prompt_time * 4.2) * 3.0)
