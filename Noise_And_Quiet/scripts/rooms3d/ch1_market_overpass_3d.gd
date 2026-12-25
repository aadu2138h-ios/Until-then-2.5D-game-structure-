extends Node3D

## 2.5D Scene 1.1 & 1.2 — Evening Market + Raised Overpass Bench.
## Seamless panoramic world with 3D stair climb, shaded AnimatedSprite3D cast shadows,
## dynamic public anxiety crowd clusters, First Impression choice, and Torn Bus Ticket.

const CHAPTER_FILE := "res://data/chapters/chapter_01_25d.json"

@onready var player: CharacterBody3D = $Player
@onready var bump_shopper: Node3D = $BumpShopper
@onready var manali: Node3D = $Manali
@onready var bystander_plaid: Node3D = $BystanderPlaid
@onready var bystander_hoodie: Node3D = $BystanderHoodie
@onready var bench_ticket: Sprite3D = $BenchTicketVisual
@onready var leaves_holder: Node3D = $OverpassLeaves

var _leaves: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _crunch_timer: float = 2.2
var _time: float = 0.0


func _ready() -> void:
	add_to_group("MarketOverpassRoom")
	_rng.seed = 2501
	GameState.current_chapter = "Chapter 1: Noise & Quiet"
	GameState.current_room_path = "res://scenes/rooms3d/ch1_market_overpass_3d.tscn"
	GameState.set_static_intensity(0.0)
	GameState.freeze_anxiety(false)
	GameState.lock_anxiety_zero(false)

	_setup_spawn_and_flags()
	_setup_leaves()

	DialogueRunner.load_chapter(CHAPTER_FILE)
	DialogueRunner.dialogue_finished.connect(_on_dialogue_finished)

	AudioManager.resume_audio_channels()
	AudioManager.stop_ambient("lamp_buzz", 0.2)

	if GameState.has_flag("ch1_met_manali"):
		AudioManager.play_music("market_guitar_bright", 0.8, -4.5)
		AudioManager.play_ambient("crickets", -18.0, 0.7)
		GameState.set_objective("Walk right toward the overpass exit stairs", "MARKET OVERPASS")
	else:
		AudioManager.play_music("market_guitar", 0.8, -4.5)
		AudioManager.play_ambient("bazaar_crowd", -11.5, 0.7)
		GameState.set_objective("Weave through the evening market toward the overpass stairs", "THE EVENING MARKET")

	if not GameState.has_flag("ch1_market_intro_done"):
		_trigger_intro_after_fade()


func _setup_spawn_and_flags() -> void:
	if bump_shopper:
		bump_shopper.visible = false
	if bystander_plaid:
		bystander_plaid.visible = false
	if bystander_hoodie:
		bystander_hoodie.visible = false
	if bench_ticket:
		bench_ticket.visible = false

	var met_manali: bool = GameState.has_flag("ch1_met_manali")
	if manali:
		manali.visible = not met_manali

	if GameState.pending_spawn == "overpass":
		player.position = Vector3(22.2, 1.05, 0.1)
		player.set_facing(1)
	elif GameState.pending_spawn == "from_walk_home":
		player.position = Vector3(26.4, 1.05, 0.1)
		player.set_facing(-1)
	else:
		player.position = Vector3(2.8, 0.0, 0.25)
		player.set_facing(1)


func _setup_leaves() -> void:
	if not leaves_holder:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.56, 0.32, 0.9)
	mat.roughness = 0.8
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.08, 0.015, 0.05)

	for i in range(14):
		var leaf := MeshInstance3D.new()
		leaf.mesh = mesh
		leaf.material_override = mat
		var start_x: float = _rng.randf_range(21.0, 27.8)
		var start_y: float = _rng.randf_range(1.12, 2.35)
		var start_z: float = _rng.randf_range(-0.9, 0.9)
		leaf.position = Vector3(start_x, start_y, start_z)
		leaves_holder.add_child(leaf)
		_leaves.append({
			"node": leaf,
			"vx": _rng.randf_range(-0.75, -0.35),
			"vy": _rng.randf_range(-0.22, -0.08),
			"phase": _rng.randf_range(0.0, TAU)
		})


func _trigger_intro_after_fade() -> void:
	while GameState.is_transitioning:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if GameState.has_flag("ch1_market_intro_done") or DialogueRunner.is_active:
		return
	GameState.set_flag("ch1_market_intro_done", true)
	DialogueRunner.start_event(CHAPTER_FILE, "ch1_market_intro")


func show_bench_ticket(vis: bool) -> void:
	if bench_ticket:
		bench_ticket.visible = vis
		if vis:
			AudioManager.play_sfx("ui_blip", 0.04, -10.0)


func _on_dialogue_finished(_event_id: String) -> void:
	if player and player.has_method("clear_cutscene_anim"):
		player.clear_cutscene_anim()


func _process(delta: float) -> void:
	_time += delta
	if manali and manali.visible and player and player.position.x > 20.5 and not DialogueRunner.is_active and not GameState.has_flag("ch1_met_manali"):
		_crunch_timer -= delta
		if _crunch_timer <= 0.0:
			_crunch_timer = _rng.randf_range(2.6, 4.2)
			AudioManager.play_sfx("peanut_crunch", 0.08, -10.0)

	for item in _leaves:
		var node: MeshInstance3D = item["node"]
		node.position.x += float(item["vx"]) * delta
		node.position.y += (float(item["vy"]) + sin(_time * 2.5 + float(item["phase"])) * 0.12) * delta
		node.rotation.z += delta * 1.4
		if node.position.x < 20.8:
			node.position.x = 27.9
		if node.position.y < 1.07:
			node.position.y = _rng.randf_range(1.65, 2.55)
