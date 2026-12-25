extends CharacterBody3D

## 2.5D playable character controller (CharacterBody3D + shaded AnimatedSprite3D).
## Supports X + bounded Z lane movement, Shift sprint, 3D stair climbing, steady breathing,
## cutscene walking, and screen-projected [E] Interact pill above nearest Interactable3D.

signal walk_finished()
signal breathing_changed(is_breathing: bool)
signal prompt_changed(active: bool, label_text: String, world_anchor: Vector3)

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

@export var walk_speed: float = 3.4
@export var run_speed: float = 5.6
@export var z_speed_ratio: float = 0.72
@export var accel: float = 24.0
@export var decel: float = 28.0
@export var gravity: float = 22.0
@export var step_height: float = 0.34
@export var footstep_sfx: String = "footstep"
@export var min_x: float = -100.0
@export var max_x: float = 100.0
@export var min_z: float = -1.1
@export var max_z: float = 1.25
@export var breathing_calm_rate: float = 18.0
@export var flashlight_enabled: bool = false

@onready var anim_sprite: AnimatedSprite3D = $AnimatedSprite3D
@onready var interaction_detector: Area3D = $InteractionDetector
@onready var flashlight: SpotLight3D = get_node_or_null("Flashlight")

var facing: int = 1
var is_steadying_breath: bool = false
var _cutscene_anim: String = ""
var _cutscene_walking: bool = false
var _walk_target: Vector3 = Vector3.ZERO
var _walk_use_z: bool = false
var _walk_speed: float = 3.2
var _last_walk_frame: int = -1
var _overlapping_interactables: Array = []

var _prompt_layer: CanvasLayer = null
var _prompt_panel: PanelContainer = null
var _prompt_text_lbl: Label = null
var _prompt_last_text: String = ""
var _prompt_time: float = 0.0
var _breath_sound_timer: float = 0.0


func _ready() -> void:
	add_to_group("player")
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.25
	_setup_visuals()
	_setup_prompt_pill()
	_connect_detector()
	set_flashlight(flashlight_enabled)


func _setup_visuals() -> void:
	var anims := {
		"idle": {"frames": [0, 1, 2, 3, 4, 5], "fps": 5.5, "loop": true},
		"walk": {"frames": [6, 7, 8, 9, 10, 11], "fps": 8.5, "loop": true},
		"run": {"frames": [12, 13, 14, 15, 16, 17], "fps": 11.5, "loop": true},
		"phone": {"frames": [19, 20, 21, 22, 23], "fps": 4.0, "loop": true},
		"breathe_panic": {"frames": [0, 1, 2, 3], "fps": 4.0, "loop": true},
		"sit": {"frames": [0, 1], "fps": 2.0, "loop": true},
		"interact": {"frames": [6, 7], "fps": 7.0, "loop": false}
	}
	anim_sprite.sprite_frames = SpriteSheetHelper.build_frames_from_grid(
		"res://assets/sprites/characters/aadarsh_3d_sheet.png",
		6, 4, 160, 144, anims, Color(0.28, 0.36, 0.56, 1.0)
	)
	anim_sprite.shaded = true
	anim_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	anim_sprite.alpha_scissor_threshold = 0.5
	anim_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	anim_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	anim_sprite.pixel_size = 0.0155
	anim_sprite.offset = Vector2(0, 64)
	anim_sprite.play("idle")


func _setup_prompt_pill() -> void:
	_prompt_layer = CanvasLayer.new()
	_prompt_layer.name = "PromptLayer"
	_prompt_layer.layer = 5
	add_child(_prompt_layer)

	_prompt_panel = PanelContainer.new()
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.065, 0.105, 0.88)
	sb.border_color = Color(0.92, 0.75, 0.42, 0.78)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	_prompt_panel.add_theme_stylebox_override("panel", sb)
	_prompt_layer.add_child(_prompt_panel)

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
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	if input_locked:
		velocity.x = 0.0
		velocity.z = 0.0
		_set_breathing(false)
		move_and_slide()
		_update_animation(false)
		return

	var holding_breath: bool = Input.is_action_pressed("hold_breathe")
	var axis_x: float = Input.get_axis("move_left", "move_right")
	var axis_z: float = Input.get_axis("move_up", "move_down")
	var move_vec := Vector2(axis_x, axis_z)
	if move_vec.length() > 1.0:
		move_vec = move_vec.normalized()

	var is_sprinting: bool = Input.is_action_pressed("sprint")
	if holding_breath and move_vec.length() < 0.08:
		_set_breathing(true)
		velocity.x = move_toward(velocity.x, 0.0, decel * delta)
		velocity.z = move_toward(velocity.z, 0.0, decel * delta)
		if not GameState.anxiety_frozen and not GameState.anxiety_locked_zero and GameState.anxiety > 0.0:
			GameState.add_anxiety(-breathing_calm_rate * delta)
		_breath_sound_timer += delta
		if _breath_sound_timer >= 1.2:
			_breath_sound_timer = 0.0
	else:
		_set_breathing(false)
		var spd: float = run_speed if is_sprinting else walk_speed
		if absf(move_vec.x) > 0.05:
			set_facing(-1 if move_vec.x < 0.0 else 1)
		velocity.x = move_toward(velocity.x, move_vec.x * spd, accel * delta)
		velocity.z = move_toward(velocity.z, move_vec.y * spd * z_speed_ratio, accel * delta)

	var pre_pos := global_position
	var was_on_floor := is_on_floor()
	move_and_slide()

	if was_on_floor and move_vec.length() > 0.1 and get_slide_collision_count() > 0:
		_try_step_up(pre_pos, Vector3(velocity.x, 0.0, velocity.z), delta)

	position.x = clampf(position.x, min_x, max_x)
	position.z = clampf(position.z, min_z, max_z)

	_update_animation(is_sprinting)
	_process_footsteps()


func _try_step_up(start_pos: Vector3, horiz_vel: Vector3, delta: float) -> void:
	if horiz_vel.length() < 0.1:
		return
	var moved_horizontally := Vector2(global_position.x - start_pos.x, global_position.z - start_pos.z).length()
	if moved_horizontally > horiz_vel.length() * delta * 0.75:
		return

	var saved := global_position
	global_position = start_pos
	var up_motion := Vector3(0, step_height, 0)
	var up_hit := move_and_collide(up_motion, true)
	var up_dist: float = step_height if up_hit == null else up_hit.get_travel().y
	if up_dist < 0.04:
		global_position = saved
		return

	global_position.y += up_dist
	var fwd := horiz_vel * delta
	var fwd_hit := move_and_collide(fwd)
	var fwd_len := fwd.length() if fwd_hit == null else fwd_hit.get_travel().length()
	if fwd_len <= 0.01:
		global_position = saved
		return

	move_and_collide(Vector3(0, -(up_dist + 0.05), 0))


func _unhandled_input(event: InputEvent) -> void:
	if DialogueRunner.is_active or GameState.modal_open or GameState.is_transitioning or _cutscene_walking:
		return
	if event.is_action_pressed("interact"):
		var nearest := _get_nearest_interactable()
		if nearest and nearest.has_method("interact"):
			get_viewport().set_input_as_handled()
			nearest.interact(self)


func _process_cutscene_walk(delta: float) -> void:
	var dx: float = _walk_target.x - position.x
	var dz: float = (_walk_target.z - position.z) if _walk_use_z else 0.0
	var dist: float = sqrt(dx * dx + dz * dz)
	if dist <= maxf(0.08, _walk_speed * delta):
		position.x = _walk_target.x
		if _walk_use_z:
			position.z = _walk_target.z
		velocity = Vector3.ZERO
		_cutscene_walking = false
		_update_animation(false)
		walk_finished.emit()
		return

	var dir_vec := Vector2(dx, dz).normalized()
	if absf(dir_vec.x) > 0.05:
		set_facing(-1 if dir_vec.x < 0.0 else 1)

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	velocity.x = dir_vec.x * _walk_speed
	velocity.z = dir_vec.y * _walk_speed

	var pre_pos := global_position
	var was_on_floor := is_on_floor()
	move_and_slide()
	if was_on_floor and get_slide_collision_count() > 0:
		_try_step_up(pre_pos, Vector3(velocity.x, 0.0, velocity.z), delta)

	_update_animation(_walk_speed >= run_speed * 0.85)
	_process_footsteps()


func _set_breathing(active: bool) -> void:
	if is_steadying_breath != active:
		is_steadying_breath = active
		if not active:
			_breath_sound_timer = 0.0
		breathing_changed.emit(active)


func _update_animation(sprinting: bool) -> void:
	if not anim_sprite or not anim_sprite.sprite_frames:
		return

	var target_anim: String = "idle"
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if not _cutscene_anim.is_empty():
		target_anim = _cutscene_anim
	elif is_steadying_breath:
		target_anim = "breathe_panic"
	elif horiz_speed > 0.25:
		target_anim = "run" if sprinting else "walk"
	elif GameState.anxiety >= 65.0 and not GameState.anxiety_locked_zero:
		target_anim = "breathe_panic"

	if anim_sprite.sprite_frames.has_animation(target_anim) and anim_sprite.animation != target_anim:
		anim_sprite.play(target_anim)


func _process_footsteps() -> void:
	if anim_sprite.animation != "walk" and anim_sprite.animation != "run":
		_last_walk_frame = -1
		return
	var f: int = anim_sprite.frame
	if f != _last_walk_frame:
		_last_walk_frame = f
		if f == 1 or f == 4:
			AudioManager.play_sfx(footstep_sfx, 0.08, -10.0)


func walk_to_x(target_x: float, speed: float = 3.2) -> void:
	_cutscene_anim = ""
	_walk_target = Vector3(target_x, position.y, position.z)
	_walk_use_z = false
	_walk_speed = maxf(0.4, speed)
	if absf(target_x - position.x) <= 0.08:
		position.x = target_x
		walk_finished.emit()
		return
	_cutscene_walking = true
	await walk_finished


func walk_to_pos(target_pos: Vector3, speed: float = 3.2) -> void:
	_cutscene_anim = ""
	_walk_target = target_pos
	_walk_use_z = true
	_walk_speed = maxf(0.4, speed)
	if Vector2(target_pos.x - position.x, target_pos.z - position.z).length() <= 0.08:
		position.x = target_pos.x
		position.z = target_pos.z
		walk_finished.emit()
		return
	_cutscene_walking = true
	await walk_finished


func set_facing(dir: int) -> void:
	facing = -1 if dir < 0 else 1
	if anim_sprite:
		anim_sprite.flip_h = (facing < 0)
	if flashlight:
		flashlight.rotation_degrees.y = 90.0 if facing < 0 else -90.0


func set_flashlight(enabled: bool) -> void:
	flashlight_enabled = enabled
	if flashlight:
		flashlight.visible = enabled


func play_anim(anim_name: String) -> void:
	var clean := anim_name.strip_edges()
	if clean.is_empty() or clean == "reset" or clean == "default":
		_cutscene_anim = ""
		_update_animation(false)
		return
	_cutscene_anim = clean
	if anim_sprite and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation(clean):
		anim_sprite.play(clean)


func clear_cutscene_anim() -> void:
	_cutscene_anim = ""
	_update_animation(false)


func _on_detector_area_entered(area: Area3D) -> void:
	if area.has_method("interact") and not _overlapping_interactables.has(area):
		_overlapping_interactables.append(area)


func _on_detector_area_exited(area: Area3D) -> void:
	_overlapping_interactables.erase(area)


func _get_nearest_interactable() -> Area3D:
	var best: Area3D = null
	var best_dist: float = INF
	for i in range(_overlapping_interactables.size() - 1, -1, -1):
		var item: Variant = _overlapping_interactables[i]
		if not is_instance_valid(item):
			_overlapping_interactables.remove_at(i)
			continue
		var area := item as Area3D
		if area.has_method("can_interact") and not area.can_interact():
			continue
		var d: float = Vector2(area.global_position.x - global_position.x, area.global_position.z - global_position.z).length()
		if d < best_dist:
			best_dist = d
			best = area
	return best


func _update_prompt_pill() -> void:
	if not _prompt_panel:
		return
	if DialogueRunner.is_active or GameState.modal_open or GameState.is_transitioning or _cutscene_walking:
		if _prompt_panel.visible:
			_prompt_panel.visible = false
			prompt_changed.emit(false, "", Vector3.ZERO)
		return

	var target := _get_nearest_interactable()
	if target == null:
		if _prompt_panel.visible:
			_prompt_panel.visible = false
			prompt_changed.emit(false, "", Vector3.ZERO)
		return

	var label_text: String = "Interact"
	if "prompt_label" in target and not str(target.prompt_label).is_empty():
		label_text = str(target.prompt_label)
	if label_text != _prompt_last_text:
		_prompt_last_text = label_text
		_prompt_text_lbl.text = label_text
		_prompt_panel.reset_size()

	var anchor: Vector3 = target.global_position + Vector3(0, 2.25, 0)
	if target.has_method("get_prompt_global_position"):
		anchor = target.get_prompt_global_position()

	var cam := get_viewport().get_camera_3d()
	if not cam or cam.is_position_behind(anchor):
		_prompt_panel.visible = false
		return

	var screen_pos: Vector2 = cam.unproject_position(anchor)
	screen_pos.y += sin(_prompt_time * 4.2) * 3.0
	_prompt_panel.position = Vector2(screen_pos.x - _prompt_panel.size.x * 0.5, screen_pos.y - _prompt_panel.size.y)
	_prompt_panel.visible = true
	prompt_changed.emit(true, label_text, anchor)
