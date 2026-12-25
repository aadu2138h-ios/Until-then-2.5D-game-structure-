extends OmniLight3D

## Dying 3D sodium/fluorescent streetlamp controller with erratic flicker and horror cutout.

@export var base_energy: float = 3.2
@export var flicker_enabled: bool = true
@export var erratic_intensity: float = 0.65
@export var random_dip_chance: float = 0.03
@export var play_buzz_on_ready: bool = false

var _time: float = 0.0
var _cutout_active: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	light_energy = base_energy
	if play_buzz_on_ready:
		AudioManager.play_ambient("lamp_buzz", -14.0, 0.5)


func _process(delta: float) -> void:
	if _cutout_active:
		return
	if not flicker_enabled:
		light_energy = base_energy
		return

	_time += delta
	var wave: float = sin(_time * 19.0) * 0.5 + sin(_time * 43.0) * 0.5
	var target_e: float = base_energy + wave * erratic_intensity * 0.45
	if _rng.randf() < random_dip_chance:
		target_e *= _rng.randf_range(0.32, 0.72)
	light_energy = maxf(0.0, target_e)


func trigger_cutout(duration: float = 0.55) -> void:
	_cutout_active = true
	light_energy = base_energy * 1.45
	await get_tree().create_timer(0.06).timeout
	light_energy = 0.2
	await get_tree().create_timer(0.04).timeout
	light_energy = base_energy * 1.35
	await get_tree().create_timer(0.05).timeout
	light_energy = 0.0
	await get_tree().create_timer(maxf(0.05, duration)).timeout
	light_energy = base_energy * 0.90
	_cutout_active = false
