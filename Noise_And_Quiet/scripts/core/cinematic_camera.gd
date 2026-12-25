extends Camera2D

## Smooth follow Camera2D (1280x720 base zoom 1.20x) with lookahead, dialogue vertical pan,
## cutscene focus relative to base_zoom, and trauma screen shake.

signal focus_finished()

@export var target_path: NodePath
@export var left_limit: int = 0
@export var right_limit: int = 1344
@export var top_limit: int = 0
@export var bottom_limit: int = 756
@export var base_zoom: Vector2 = Vector2(1.20, 1.20)
@export var follow_y: float = 391.0
@export var dialogue_pan_y: float = 65.0
@export var lookahead_distance: float = 48.0
@export var smooth_speed: float = 6.5

var _target: Node2D = null
var _cutscene_active: bool = false
var _shake_strength: float = 0.0
var _shake_decay: float = 0.0
var _rng := RandomNumberGenerator.new()
var _focus_tween: Tween = null


func _ready() -> void:
	add_to_group("cinematic_camera")
	_rng.randomize()
	limit_left = left_limit
	limit_right = right_limit
	limit_top = top_limit
	limit_bottom = bottom_limit
	zoom = base_zoom
	position_smoothing_enabled = false
	_resolve_target()
	if _target:
		global_position = Vector2(_target.global_position.x, follow_y)


func _resolve_target() -> void:
	if not target_path.is_empty():
		var n := get_node_or_null(target_path)
		if n is Node2D:
			_target = n as Node2D
			return
	var player := get_tree().get_first_node_in_group("player")
	if player is Node2D:
		_target = player as Node2D


func _process(delta: float) -> void:
	if not _target or not is_instance_valid(_target):
		_resolve_target()

	var desired_y: float = follow_y + (dialogue_pan_y if DialogueRunner.is_active else 0.0)
	global_position.y = lerpf(global_position.y, desired_y, clampf(delta * smooth_speed, 0.0, 1.0))

	if not _cutscene_active and _target:
		var look_dir: float = 0.0
		if "facing" in _target:
			look_dir = float(_target.facing)
		elif "velocity" in _target and absf(_target.velocity.x) > 5.0:
			look_dir = signf(_target.velocity.x)

		var desired_x: float = _target.global_position.x + look_dir * lookahead_distance
		global_position.x = lerpf(global_position.x, desired_x, clampf(delta * smooth_speed, 0.0, 1.0))

	if _shake_strength > 0.05:
		offset = Vector2(
			_rng.randf_range(-_shake_strength, _shake_strength),
			_rng.randf_range(-_shake_strength * 0.75, _shake_strength * 0.75)
		)
		_shake_strength = maxf(0.0, _shake_strength - _shake_decay * delta)
		GameState.camera_shake_strength = _shake_strength
	elif offset != Vector2.ZERO:
		offset = Vector2.ZERO
		GameState.camera_shake_strength = 0.0


func focus_on(target_x: float, zoom_vec: Vector2 = Vector2(1.18, 1.18), duration: float = 0.6) -> void:
	_cutscene_active = true
	var target_zoom: Vector2 = base_zoom * zoom_vec
	if _focus_tween and _focus_tween.is_valid():
		_focus_tween.kill()
	if duration <= 0.02:
		global_position.x = target_x
		zoom = target_zoom
		focus_finished.emit()
		return
	_focus_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_focus_tween.tween_property(self, "global_position:x", target_x, duration)
	_focus_tween.tween_property(self, "zoom", target_zoom, duration)
	_focus_tween.finished.connect(func(): focus_finished.emit(), CONNECT_ONE_SHOT)


func reset_camera(duration: float = 0.5) -> void:
	if _focus_tween and _focus_tween.is_valid():
		_focus_tween.kill()
	if duration <= 0.02:
		zoom = base_zoom
		_cutscene_active = false
		return
	var target_x: float = _target.global_position.x if _target else global_position.x
	_focus_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_focus_tween.tween_property(self, "zoom", base_zoom, duration)
	_focus_tween.tween_property(self, "global_position:x", target_x, duration)
	_focus_tween.finished.connect(func(): _cutscene_active = false, CONNECT_ONE_SHOT)


func shake(strength: float = 10.0, duration: float = 0.35) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_decay = strength / maxf(0.05, duration)
	GameState.camera_shake_strength = _shake_strength
