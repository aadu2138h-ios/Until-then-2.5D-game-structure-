extends PointLight2D

## Dying streetlamp / warm light controller with erratic electrical flicker and horror cutout.

const SpriteSheetHelper := preload("res://scripts/core/sprite_sheet_helper.gd")

@export var base_energy: float = 1.15
@export var flicker_enabled: bool = true
@export var erratic_intensity: float = 0.22
@export var random_dip_chance: float = 0.03
@export var play_buzz_on_ready: bool = false

var _time: float = 0.0
var _cutout_active: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if texture == null:
		texture = SpriteSheetHelper.load_texture_safe(
			"res://assets/sprites/vfx/radial_light.png", 128, 128, Color(1, 1, 1, 1)
		)
	energy = base_energy
	if play_buzz_on_ready:
		AudioManager.play_ambient("lamp_buzz", -14.0, 0.5)


func _process(delta: float) -> void:
	if _cutout_active:
		return
	if not flicker_enabled:
		energy = base_energy
		return

	_time += delta
	var wave: float = sin(_time * 19.0) * 0.5 + sin(_time * 43.0) * 0.5
	var target_e: float = base_energy + wave * erratic_intensity * 0.45
	if _rng.randf() < random_dip_chance:
		target_e *= _rng.randf_range(0.35, 0.72)
	energy = maxf(0.0, target_e)


func trigger_cutout(duration: float = 0.5) -> void:
	_cutout_active = true
	# Brief violent spark before dropping to total darkness
	energy = base_energy * 1.45
	await get_tree().create_timer(0.06).timeout
	energy = 0.15
	await get_tree().create_timer(0.04).timeout
	energy = base_energy * 1.35
	await get_tree().create_timer(0.05).timeout
	energy = 0.0
	await get_tree().create_timer(maxf(0.05, duration)).timeout
	energy = base_energy * 0.85
	_cutout_active = false
