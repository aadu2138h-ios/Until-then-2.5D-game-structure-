extends Camera3D

## Low-FOV 2.5D side-scrolling Camera3D with smooth damping, horizontal lookahead,
## cutscene Tween focus/FOV zoom, and trauma screen shake.

signal focus_finished()

@export var target_path: NodePath
@export var base_fov: float = 26.0
@export var min_x: float = 4.2
@export var max_x: float = 24.0
@export var base_offset: Vector3 = Vector3(0.0, 1.95, 8.8)
@export var base_pitch_deg: float = -6.0
@export var dialogue_pan_y: float = -0.22
@export var lookahead_x: float = 0.85
@export var smooth_speed: float = 6.0

var _target: Node3D = null
var _cutscene_active: bool = false
var _shake_strength: float = 0.0
var _shake_decay: float = 0.0
var _rng := RandomNumberGenerator.new()
var _focus_tween: Tween = null


func _ready() -> void:
	add_to_group("cinematic_camera")
	_rng.randomize()
	fov = base_fov
	rotation_degrees.x = base_pitch_deg
	_resolve_target()
	if _target:
		global_position = Vector3(
			clampf(_target.global_position.x, min_x, max_x),
			_target.global_position.y + base_offset.y,
			_target.global_position.z + base_offset.z
		)


func _resolve_target() -> void:
	if not target_path.is_empty():
		var n := get_node_or_null(target_path)
		if n is Node3D:
			_target = n as Node3D
			return
	var player := get_tree().get_first_node_in_group("player")
	if player is Node3D:
		_target = player as Node3D


func _process(delta: float) -> void:
	if not _target or not is_instance_valid(_target):
		_resolve_target()

	if not _cutscene_active and _target:
		var look_dir: float = 0.0
		if "facing" in _target:
			look_dir = float(_target.facing)

		var target_x: float = clampf(_target.global_position.x + look_dir * lookahead_x, min_x, max_x)
		var dial_y: float = dialogue_pan_y if DialogueRunner.is_active else 0.0
		var target_y: float = _target.global_position.y + base_offset.y + dial_y
		var target_z: float = _target.global_position.z * 0.35 + base_offset.z

		var t := clampf(delta * smooth_speed, 0.0, 1.0)
		global_position.x = lerpf(global_position.x, target_x, t)
		global_position.y = lerpf(global_position.y, target_y, t)
		global_position.z = lerpf(global_position.z, target_z, t)

	if _shake_strength > 0.004:
		h_offset = _rng.randf_range(-_shake_strength, _shake_strength)
		v_offset = _rng.randf_range(-_shake_strength * 0.75, _shake_strength * 0.75)
		_shake_strength = maxf(0.0, _shake_strength - _shake_decay * delta)
		GameState.camera_shake_strength = _shake_strength * 50.0
	elif h_offset != 0.0 or v_offset != 0.0:
		h_offset = 0.0
		v_offset = 0.0
		GameState.camera_shake_strength = 0.0


func focus_on(world_pos: Vector3, target_fov: float = 20.0, duration: float = 0.8) -> void:
	_cutscene_active = true
	if _focus_tween and _focus_tween.is_valid():
		_focus_tween.kill()

	var clamped_x: float = clampf(world_pos.x, min_x - 1.5, max_x + 1.5)
	var dest := Vector3(clamped_x, world_pos.y + base_offset.y * 0.85, world_pos.z + base_offset.z)
	if duration <= 0.02:
		global_position = dest
		fov = target_fov
		focus_finished.emit()
		return

	_focus_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_focus_tween.tween_property(self, "global_position", dest, duration)
	_focus_tween.tween_property(self, "fov", target_fov, duration)
	_focus_tween.finished.connect(func(): focus_finished.emit(), CONNECT_ONE_SHOT)


func focus_on_x(target_x: float, target_fov: float = 20.0, duration: float = 0.8) -> void:
	var ref_y: float = _target.global_position.y if _target else 0.0
	var ref_z: float = _target.global_position.z * 0.35 if _target else 0.0
	focus_on(Vector3(target_x, ref_y, ref_z), target_fov, duration)


func reset_focus(duration: float = 0.7) -> void:
	if _focus_tween and _focus_tween.is_valid():
		_focus_tween.kill()
	if duration <= 0.02:
		fov = base_fov
		_cutscene_active = false
		return

	var dest_x: float = clampf(_target.global_position.x, min_x, max_x) if _target else global_position.x
	var dest_y: float = (_target.global_position.y if _target else 0.0) + base_offset.y
	var dest_z: float = (_target.global_position.z * 0.35 if _target else 0.0) + base_offset.z
	_focus_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_focus_tween.tween_property(self, "global_position", Vector3(dest_x, dest_y, dest_z), duration)
	_focus_tween.tween_property(self, "fov", base_fov, duration)
	_focus_tween.finished.connect(func(): _cutscene_active = false, CONNECT_ONE_SHOT)


func reset_camera(duration: float = 0.7) -> void:
	reset_focus(duration)


func shake(strength: float = 0.14, duration: float = 0.35) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_decay = strength / maxf(0.05, duration)
	GameState.camera_shake_strength = _shake_strength * 50.0
