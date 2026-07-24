# Game.gd
class_name Draw2GameGame
extends Node2D

signal request_main_menu
signal request_restart
signal request_editor
signal request_gallery_save(game_data: Dictionary)
signal game_finished(won: bool, score: int)

const PLAYER_GROUP: String = "draw2game_player"
const ENEMY_GROUP: String = "draw2game_enemy"
const HAZARD_GROUP: String = "draw2game_hazard"
const GOAL_GROUP: String = "draw2game_goal"
const COLLECTIBLE_GROUP: String = "draw2game_collectible"
const VIEW_SIZE: Vector2 = Vector2(1152, 648)
const PLAYER_VISUAL_SIZE: Vector2 = Vector2(50, 58)
const ENEMY_VISUAL_SIZE: Vector2 = Vector2(44, 44)
const BOSS_VISUAL_SIZE: Vector2 = Vector2(126, 126)
const COLLECTIBLE_VISUAL_SIZE: Vector2 = Vector2(30, 30)
const GOAL_VISUAL_SIZE: Vector2 = Vector2(70, 96)
const MIN_PIXEL_HITBOX: Vector2 = Vector2(6, 6)
const MIN_PLATFORM_WIDTH: float = 260.0
const MAX_SAFE_GAP_BASE: float = 218.0
const MAX_SAFE_STEP_UP_BASE: float = 116.0
const MAX_SAFE_DROP: float = 138.0

var game_data: Dictionary = {}
var assets: Dictionary = {}
var theme: Dictionary = {}
var gameplay: Dictionary = {}

var ui_layer: CanvasLayer
var hud_label: Label
var notice_label: Label
var world_root: Node2D
var bg_root: Node2D
var platform_root: Node2D
var object_root: Node2D
var camera: Camera2D
var player: CharacterBody2D
var player_sprite: Sprite2D
var player_base_scale: Vector2 = Vector2.ONE
var player_collision: CollisionShape2D
var player_hitbox_size: Vector2 = Vector2(34, 54)
var enemy_hitbox_size: Vector2 = Vector2(34, 34)
var boss_hitbox_size: Vector2 = Vector2(90, 90)

var current_level: int = 0
var score: int = 0
var total_collected: int = 0
var level_collected: int = 0
var required_collectibles: int = 0
var lives: int = 3
var max_health: int = 5
var health: int = 5
var attack_pressed_last: bool = false
var player_speed: float = 260.0
var jump_velocity: float = -525.0
var gravity: float = 1250.0
var spawn_position: Vector2 = Vector2(80, 470)
var checkpoint_position: Vector2 = Vector2(80, 470)
var facing: int = 1
var coyote_time: float = 0.0
var jump_buffer: float = 0.0
var invincible_time: float = 0.0
var attack_time: float = 0.0
var attack_cooldown: float = 0.0
var game_locked: bool = false
var paused: bool = false
var level_goal_open: bool = false
var boss_alive: bool = false
var boss_health: int = 12
var boss_node: CharacterBody2D
var boss_sprite: Sprite2D
var boss_origin: Vector2
var boss_phase_time: float = 0.0
var anim_time: float = 0.0
var run_step_time: float = 0.0
var was_on_floor: bool = false
var player_anim_frames: Dictionary = {}
var player_anim_state: String = "idle"
var player_anim_timer: float = 0.0
var player_anim_index: int = 0
var player_walk_frame_clock: float = 0.0

var enemies: Array[Dictionary] = []
var collectibles: Array[Area2D] = []
var hazards: Array[Area2D] = []
var checkpoint_areas: Array[Area2D] = []
var moving_platforms: Array[Dictionary] = []
var particles: Array[Dictionary] = []

var sfx_player: AudioStreamPlayer
var music_player: AudioStreamPlayer
var loading_player: AudioStreamPlayer
var music_playback: AudioStreamGeneratorPlayback
var music_time: float = 0.0

const SETTINGS_PATH: String = "user://draw2game/game_settings.json"

var game_settings: Dictionary = {
	"music_enabled": true,
	"sfx_enabled": true,
	"music_volume": 0.45,
	"sfx_volume": 0.70,
	"camera_zoom": 2.05,
	"left_key": KEY_A,
	"right_key": KEY_D,
	"jump_key": KEY_SPACE,
	"attack_key": KEY_X,
	"pause_key": KEY_ESCAPE
}
var settings_panel: PanelContainer
var loading_panel: PanelContainer
var waiting_for_bind: String = ""
var bind_buttons: Dictionary = {}

func _ready() -> void:
	_load_game_settings()
	_apply_input_settings()
	visible = false
	set_process(false)
	set_physics_process(false)

func build_game(data: Dictionary, _settings: Dictionary = {}) -> void:
	_load_game_settings()
	_apply_input_settings()
	game_data = data.duplicate(true)
	assets = game_data.get("assets", {})
	theme = game_data.get("theme", {})
	gameplay = game_data.get("gameplay", {})
	player_speed = float(gameplay.get("player_speed", 260.0))
	jump_velocity = minf(float(gameplay.get("jump_velocity", -525.0)), -525.0)
	gravity = float(gameplay.get("gravity", 1250.0))
	lives = 3
	max_health = int(gameplay.get("player_health", 5))
	health = max_health
	attack_pressed_last = false
	score = int(gameplay.get("art_bonus_score", 0))
	total_collected = 0
	current_level = 0
	game_locked = false
	paused = false
	_clear_game()
	_create_audio()
	_create_ui()
	_start_music()
	_start_level_with_loading(0)

func close_game() -> void:
	visible = false
	set_process(false)
	set_physics_process(false)
	paused = false
	if ui_layer != null:
		ui_layer.visible = false
	if music_player != null:
		music_player.stop()
	if loading_player != null:
		loading_player.stop()

func _clear_game() -> void:
	for child: Node in get_children():
		if child.name == "Loading" and child is AudioStreamPlayer:
			continue
		child.queue_free()
	loading_player = get_node_or_null("Loading") as AudioStreamPlayer
	ui_layer = null
	world_root = null
	player = null
	camera = null
	enemies.clear()
	collectibles.clear()
	hazards.clear()
	checkpoint_areas.clear()
	moving_platforms.clear()
	particles.clear()
	boss_node = null
	boss_sprite = null
	music_player = null
	sfx_player = null
	music_playback = null

func _create_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.name = "GameUILayer"
	ui_layer.layer = 30
	add_child(ui_layer)
	var top_panel: PanelContainer = PanelContainer.new()
	top_panel.anchor_left = 0.0
	top_panel.anchor_top = 0.0
	top_panel.anchor_right = 1.0
	top_panel.offset_left = 10
	top_panel.offset_top = 8
	top_panel.offset_right = -10
	top_panel.offset_bottom = 50
	ui_layer.add_child(top_panel)
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 4)
	top_panel.add_child(margin)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)
	hud_label = Label.new()
	hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_label.add_theme_font_size_override("font_size", 18)
	row.add_child(hud_label)
	var restart_button: Button = Button.new()
	restart_button.text = "Restart"
	restart_button.custom_minimum_size = Vector2(110, 34)
	restart_button.pressed.connect(func() -> void: request_restart.emit())
	row.add_child(restart_button)
	var editor_button: Button = Button.new()
	editor_button.text = "Editor"
	editor_button.custom_minimum_size = Vector2(100, 34)
	editor_button.pressed.connect(func() -> void: request_editor.emit())
	row.add_child(editor_button)
	var settings_button: Button = Button.new()
	settings_button.text = "Settings"
	settings_button.custom_minimum_size = Vector2(120, 34)
	settings_button.pressed.connect(_show_settings_page)
	row.add_child(settings_button)
	var menu_button: Button = Button.new()
	menu_button.text = "Menu"
	menu_button.custom_minimum_size = Vector2(90, 34)
	menu_button.pressed.connect(func() -> void: request_main_menu.emit())
	row.add_child(menu_button)
	notice_label = Label.new()
	notice_label.anchor_left = 0.5
	notice_label.anchor_top = 0.10
	notice_label.anchor_right = 0.5
	notice_label.offset_left = -380
	notice_label.offset_top = 54
	notice_label.offset_right = 380
	notice_label.offset_bottom = 110
	notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice_label.add_theme_font_size_override("font_size", 22)
	notice_label.add_theme_color_override("font_color", Color.WHITE)
	ui_layer.add_child(notice_label)

func _create_audio() -> void:
	sfx_player = AudioStreamPlayer.new()
	sfx_player.name = "SFX"
	sfx_player.volume_db = linear_to_db(float(game_settings.get("sfx_volume", 0.70)))
	add_child(sfx_player)

	music_player = AudioStreamPlayer.new()
	music_player.name = "GameMusic"
	music_player.volume_db = linear_to_db(float(game_settings.get("music_volume", 0.45))) - 12.0
	var stream: AudioStreamGenerator = AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = 0.35
	music_player.stream = stream
	add_child(music_player)

	loading_player = get_node_or_null("Loading") as AudioStreamPlayer
	if loading_player == null:
		loading_player = AudioStreamPlayer.new()
		loading_player.name = "Loading"
		add_child(loading_player)
	if loading_player.stream == null:
		var loading_stream: AudioStreamGenerator = AudioStreamGenerator.new()
		loading_stream.mix_rate = 22050.0
		loading_stream.buffer_length = 0.35
		loading_player.stream = loading_stream
	loading_player.volume_db = -80.0

func _start_music() -> void:
	if music_player == null or not bool(game_settings.get("music_enabled", true)) or not bool(game_data.get("music_enabled", true)):
		return
	music_player.volume_db = linear_to_db(float(game_settings.get("music_volume", 0.45))) - 12.0
	music_player.play()
	music_playback = music_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _start_loading_audio(load_time: float) -> void:
	if loading_player == null or not bool(game_settings.get("music_enabled", true)):
		return

	loading_player.volume_db = -80.0
	if not loading_player.playing:
		loading_player.play()

	if loading_player.stream is AudioStreamGenerator:
		var playback: AudioStreamGeneratorPlayback = loading_player.get_stream_playback() as AudioStreamGeneratorPlayback
		_fill_loading_music_buffer(playback, load_time)

	var target_db: float = linear_to_db(float(game_settings.get("music_volume", 0.45))) - 6.0
	var tween: Tween = create_tween()
	tween.tween_property(loading_player, "volume_db", target_db, 0.50).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _fill_loading_music_buffer(playback: AudioStreamGeneratorPlayback, load_time: float) -> void:
	if playback == null:
		return
	var frames: int = int(22050.0 * maxf(0.8, load_time + 0.5))
	var mood: String = str(theme.get("mood", "adventure"))
	var base_freq: float = 220.0
	match mood:
		"robot":
			base_freq = 165.0
		"space":
			base_freq = 246.94
		"forest", "jungle":
			base_freq = 196.0
		"castle", "fantasy":
			base_freq = 174.61
		"ice":
			base_freq = 261.63
		"volcano":
			base_freq = 146.83
		_:
			base_freq = 220.0

	for i: int in range(frames):
		var t: float = float(i) / 22050.0
		var pulse: float = sin(TAU * base_freq * t) * 0.055
		pulse += sin(TAU * base_freq * 1.5 * t) * 0.025
		pulse += sin(TAU * base_freq * 2.0 * t) * 0.012
		var fade: float = clampf(t / 0.35, 0.0, 1.0) * clampf((load_time + 0.35 - t) / 0.35, 0.0, 1.0)
		playback.push_frame(Vector2.ONE * pulse * fade)

func _fade_loading_audio_out(duration: float) -> void:
	if loading_player == null or not loading_player.playing:
		return
	var tween: Tween = create_tween()
	tween.tween_property(loading_player, "volume_db", -80.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tween.finished
	if loading_player != null:
		loading_player.stop()

func _fade_game_music(play_music: bool, duration: float) -> void:
	if music_player == null:
		return
	if play_music:
		if bool(game_settings.get("music_enabled", true)) and not music_player.playing:
			music_player.play()
			music_playback = music_player.get_stream_playback() as AudioStreamGeneratorPlayback
		var target_db: float = linear_to_db(float(game_settings.get("music_volume", 0.45))) - 12.0
		var tween_in: Tween = create_tween()
		tween_in.tween_property(music_player, "volume_db", target_db, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		var tween_out: Tween = create_tween()
		tween_out.tween_property(music_player, "volume_db", -80.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

func _start_level_with_loading(index: int) -> void:
	game_locked = true
	var load_time: float = randf_range(3.0, 5.0) if index == 0 else randf_range(1.0, 3.0)
	_fade_game_music(false, 0.35)
	_start_loading_audio(load_time)
	_show_loading_screen(index, load_time)
	await get_tree().create_timer(load_time).timeout
	_load_level(index)
	await _fade_loading_audio_out(0.35)
	_hide_loading_screen()
	_fade_game_music(true, 0.45)
	game_locked = false

func _show_loading_screen(index: int, load_time: float = 2.0) -> void:
	if ui_layer == null:
		return
	if loading_panel != null and is_instance_valid(loading_panel):
		loading_panel.queue_free()
	loading_panel = PanelContainer.new()
	loading_panel.anchor_left = 0.0
	loading_panel.anchor_top = 0.0
	loading_panel.anchor_right = 1.0
	loading_panel.anchor_bottom = 1.0
	loading_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_layer.add_child(loading_panel)

	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.015, 0.025, 0.045, 0.98)
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	loading_panel.add_child(bg)

	for i: int in range(40):
		var star: ColorRect = ColorRect.new()
		star.color = Color(1, 1, 1, 0.08 + float(i % 4) * 0.035)
		star.size = Vector2(2 + (i % 3), 2 + (i % 3))
		star.position = Vector2(float((i * 197) % 1152), float((i * 89) % 648))
		loading_panel.add_child(star)

	var box: VBoxContainer = VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_top = 0.5
	box.anchor_right = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -430
	box.offset_top = -170
	box.offset_right = 430
	box.offset_bottom = 170
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	loading_panel.add_child(box)

	var game_title: Label = Label.new()
	game_title.text = str(game_data.get("title", "Draw2Game Quest"))
	game_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	game_title.add_theme_font_size_override("font_size", 44)
	game_title.custom_minimum_size = Vector2(820, 56)
	box.add_child(game_title)

	var label: Label = Label.new()
	label.text = "Loading Level " + str(index + 1) + "..."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 28)
	label.modulate = Color(1, 1, 1, 0.86)
	box.add_child(label)

	var hint: Label = Label.new()
	hint.text = "Preparing the boss..." if index == 1 else "Building your world..."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 18)
	hint.modulate = Color(1, 1, 1, 0.72)
	box.add_child(hint)

	var runner_holder: Control = Control.new()
	runner_holder.custom_minimum_size = Vector2(760, 140)
	box.add_child(runner_holder)

	var path: ColorRect = ColorRect.new()
	path.color = Color(1, 1, 1, 0.18)
	path.position = Vector2(50, 96)
	path.size = Vector2(660, 8)
	runner_holder.add_child(path)

	var glow: ColorRect = ColorRect.new()
	glow.color = Color(0.35, 0.8, 1.0, 0.18)
	glow.position = Vector2(50, 93)
	glow.size = Vector2(1, 14)
	runner_holder.add_child(glow)

	var runner: Sprite2D = Sprite2D.new()
	runner.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	runner.texture = _texture_from_asset_or_default(assets.get("Player", {}), Color("#33dd55"), Vector2i(32, 32))
	runner.position = Vector2(58, 80)
	runner_holder.add_child(runner)

	var tex_h: float = 32.0
	if runner.texture != null:
		tex_h = maxf(1.0, float(runner.texture.get_height()))
	var runner_scale: float = clampf(96.0 / tex_h, 2.5, 7.0)
	runner.scale = Vector2.ONE * runner_scale

	var move_tween: Tween = create_tween()
	move_tween.set_parallel(true)
	move_tween.tween_property(runner, "position:x", 704.0, load_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move_tween.tween_property(glow, "size:x", 660.0, load_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var run_tween: Tween = create_tween()
	run_tween.set_loops()
	run_tween.tween_property(runner, "rotation", 0.10, 0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	run_tween.tween_property(runner, "rotation", -0.10, 0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _hide_loading_screen() -> void:
	if loading_panel == null or not is_instance_valid(loading_panel):
		loading_panel = null
		return

	var ready: Label = Label.new()
	ready.text = "READY!"
	ready.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ready.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ready.anchor_left = 0.0
	ready.anchor_top = 0.0
	ready.anchor_right = 1.0
	ready.anchor_bottom = 1.0
	ready.add_theme_font_size_override("font_size", 54)
	ready.add_theme_color_override("font_color", Color("#ffec27"))
	loading_panel.add_child(ready)
	await get_tree().create_timer(0.35).timeout

	var tween: Tween = create_tween()
	tween.tween_property(loading_panel, "modulate:a", 0.0, 0.22)
	await tween.finished

	if loading_panel != null and is_instance_valid(loading_panel):
		loading_panel.queue_free()
	loading_panel = null

func _load_level(index: int) -> void:
	if world_root != null:
		world_root.queue_free()
	world_root = Node2D.new()
	world_root.name = "World"
	add_child(world_root)
	move_child(world_root, 0)
	bg_root = Node2D.new()
	platform_root = Node2D.new()
	object_root = Node2D.new()
	world_root.add_child(bg_root)
	world_root.add_child(platform_root)
	world_root.add_child(object_root)
	enemies.clear()
	collectibles.clear()
	hazards.clear()
	checkpoint_areas.clear()
	moving_platforms.clear()
	particles.clear()
	boss_node = null
	boss_alive = false
	current_level = index
	level_collected = 0
	level_goal_open = false
	game_locked = false
	var map: Dictionary = _prepare_map_for_current_art(_make_level(index))
	required_collectibles = int(map.get("required", 12))
	_create_background(map)
	_create_platforms(map)
	_create_hazards(map)
	_create_collectibles(map)
	_create_goal(map)
	_create_player(map)
	_create_checkpoints(map)
	_create_enemies(map)
	if index == 1:
		_create_boss(map)
	_show_notice("Level " + str(index + 1) + ": collect " + str(required_collectibles) + " gems. Jump on enemies or press X/Z to attack.", 2.8)
	_update_hud()

func _make_level(index: int) -> Dictionary:
	var map_id: int = (_stable_map_seed() + index * 37) % 100
	return _make_generated_level(index, map_id)

func _stable_map_seed() -> int:
	var text: String = (
		str(game_data.get("project_id", "")) + "|" +
		str(game_data.get("title", "draw2game")) + "|" +
		str(game_data.get("area", "")) + "|" +
		str(game_data.get("theme_prompt", ""))
	)

	var assets: Dictionary = game_data.get("assets", {})
	for category: String in ["Player", "Enemy", "Platform", "Collectible"]:
		var asset: Dictionary = assets.get(category, {})
		var pixels: Array = asset.get("pixels", [])
		var sample_count: int = mini(40, pixels.size())
		for i: int in range(sample_count):
			text += str(pixels[i])

	var value: int = 5381
	for i: int in range(text.length()):
		value = int((value * 33 + text.unicode_at(i)) % 2147483000)

	return absi(value)

func _make_generated_level(index: int, map_id: int) -> Dictionary:
	var is_boss_level: bool = index == 1
	var length: float = 7600.0 + float(index) * 1300.0 + float((map_id % 5) * 220)
	var platform_y: float = 552.0
	var x: float = -220.0
	var platforms: Array[Dictionary] = []
	var enemies_points: Array[Vector2] = []
	var hazard_list: Array[Dictionary] = []
	var collect_points: Array[Vector2] = []
	var moving_list: Array[Dictionary] = []
	var pattern: int = map_id % 17
	var difficulty_push: int = int(map_id / 7)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(map_id * 7919 + index * 104729 + _stable_map_seed())
	platforms.append({"x": x, "y": 560.0, "w": 840.0, "h": 70.0})
	x = 720.0
	var last_y: float = 520.0
	var section: int = 0
	while x < length - 950.0:
		var rise_mode: int = (section + pattern + difficulty_push + rng.randi_range(0, 4)) % 7
		var next_y: float = last_y
		match rise_mode:
			0:
				next_y = last_y - 42.0
			1:
				next_y = last_y + 38.0
			2:
				next_y = 500.0
			3:
				next_y = 455.0
			4:
				next_y = 535.0
			5:
				next_y = last_y + rng.randf_range(-70.0, 70.0)
			_:
				next_y = rng.randf_range(405.0, 548.0)
		next_y = clampf(next_y, 390.0, 552.0)
		var width: float = rng.randf_range(220.0, 430.0)
		if section % 5 == 2:
			width += 90.0
		var gap: float = rng.randf_range(105.0, 205.0)
		if section % 6 == 4:
			gap = 120.0
		platforms.append({"x": x, "y": next_y, "w": width, "h": 46.0})
		if section % 2 == 0:
			enemies_points.append(Vector2(x + width * 0.52, next_y - 54.0))
		if section % 3 != 1:
			collect_points.append(Vector2(x + 42.0, next_y - 82.0))
			collect_points.append(Vector2(x + width * 0.5, next_y - 112.0))
			collect_points.append(Vector2(x + width - 78.0, next_y - 82.0))
		if section % 4 == 1:
			moving_list.append({"x": x + width + 28.0, "y": next_y - 74.0, "w": 150.0, "h": 34.0, "dx": 88.0 + float((map_id + section) % 5) * 10.0, "speed": 0.78 + float((section + map_id) % 4) * 0.04})
		if section % 5 == 3:
			hazard_list.append({"x": x + width + 28.0, "y": 610.0, "w": 95.0 + float((map_id + section) % 4) * 18.0, "h": 30.0})
		x += width + gap
		last_y = next_y
		section += 1
	platforms.append({"x": length - 760.0, "y": 512.0 if not is_boss_level else 500.0, "w": 980.0 if not is_boss_level else 1450.0, "h": 70.0})
	if is_boss_level:
		platforms.append({"x": length - 1120.0, "y": 440.0, "w": 260.0, "h": 42.0})
		platforms.append({"x": length - 360.0, "y": 438.0, "w": 260.0, "h": 42.0})
	var goal_pos: Vector2 = Vector2(length - 340.0, 410.0)
	var required_count: int = int(gameplay.get("level_2_min_collectibles", 20)) if is_boss_level else int(gameplay.get("level_1_min_collectibles", 16))
	var map: Dictionary = {
		"map_id": map_id,
		"length": length,
		"spawn": Vector2(90.0, 470.0),
		"goal": goal_pos,
		"required": required_count,
		"platforms": platforms,
		"moving": moving_list,
		"enemies": enemies_points,
		"hazards": hazard_list,
		"collectibles": _line_collectibles(collect_points, 1)
	}
	if is_boss_level:
		map["boss"] = Vector2(length - 700.0, 405.0)
	return map

func _line_collectibles(points: Array[Vector2], count_each: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for p: Vector2 in points:
		for i: int in range(count_each):
			result.append(p + Vector2(i * 32, -abs(i - 1) * 15))
	return result

func _prepare_map_for_current_art(map: Dictionary) -> Dictionary:
	var adjusted: Dictionary = map.duplicate(true)
	player_hitbox_size = _estimated_hitbox_size(assets.get("Player", {}), PLAYER_VISUAL_SIZE, Vector2(30, 48))
	enemy_hitbox_size = _estimated_hitbox_size(assets.get("Enemy", {}), ENEMY_VISUAL_SIZE, Vector2(32, 32))
	boss_hitbox_size = _estimated_hitbox_size(assets.get("Boss", {}), BOSS_VISUAL_SIZE, Vector2(88, 88))
	_adjust_platforms_for_actor_sizes(adjusted)
	_adjust_points_to_platforms(adjusted, "enemies", enemy_hitbox_size, 22.0)
	_adjust_collectibles_to_platforms(adjusted)
	_adjust_goal_to_platform(adjusted)
	_adjust_boss_to_platform(adjusted)
	_adjust_moving_platforms_for_actor_sizes(adjusted)
	return adjusted

func _estimated_hitbox_size(asset: Dictionary, target_size: Vector2, fallback: Vector2) -> Vector2:
	if asset.is_empty() or not bool(asset.get("used", false)):
		return fallback
	var image: Image = _trim_transparent_image(_image_from_asset(asset))
	if image.is_empty():
		return fallback
	var scale_amount: float = minf(target_size.x / float(image.get_width()), target_size.y / float(image.get_height()))
	var result: Vector2 = Vector2(float(image.get_width()), float(image.get_height())) * scale_amount
	result.x = maxf(result.x, MIN_PIXEL_HITBOX.x)
	result.y = maxf(result.y, MIN_PIXEL_HITBOX.y)
	return result

func _adjust_platforms_for_actor_sizes(map: Dictionary) -> void:
	var platforms: Array = map.get("platforms", [])
	if platforms.is_empty():
		return
	platforms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("x", 0.0)) < float(b.get("x", 0.0))
	)
	var min_width: float = maxf(maxf(MIN_PLATFORM_WIDTH, player_hitbox_size.x * 4.2), enemy_hitbox_size.x * 5.2)
	var max_gap: float = maxf(150.0, MAX_SAFE_GAP_BASE - maxf(0.0, player_hitbox_size.x - 34.0) * 0.75)
	var max_step_up: float = maxf(74.0, MAX_SAFE_STEP_UP_BASE - maxf(0.0, player_hitbox_size.y - 54.0) * 0.55)
	for i: int in range(platforms.size()):
		var p: Dictionary = platforms[i]
		p["w"] = maxf(float(p.get("w", min_width)), min_width)
		p["h"] = maxf(float(p.get("h", 46.0)), 46.0)
		p["y"] = clampf(float(p.get("y", 500.0)), 350.0, 560.0)
		platforms[i] = p
	for i2: int in range(1, platforms.size()):
		var prev: Dictionary = platforms[i2 - 1]
		var cur: Dictionary = platforms[i2]
		var prev_right: float = float(prev.get("x", 0.0)) + float(prev.get("w", min_width))
		var cur_x: float = float(cur.get("x", 0.0))
		if cur_x - prev_right > max_gap:
			cur["x"] = prev_right + max_gap
		var prev_y: float = float(prev.get("y", 500.0))
		var cur_y: float = float(cur.get("y", 500.0))
		if cur_y < prev_y - max_step_up:
			cur["y"] = prev_y - max_step_up
		elif cur_y > prev_y + MAX_SAFE_DROP:
			cur["y"] = prev_y + MAX_SAFE_DROP
		cur["y"] = clampf(float(cur["y"]), 350.0, 560.0)
		platforms[i2] = cur
	map["platforms"] = platforms
	var last: Dictionary = platforms[platforms.size() - 1]
	map["length"] = maxf(float(map.get("length", 5200.0)), float(last.get("x", 0.0)) + float(last.get("w", 600.0)) + 260.0)

func _adjust_moving_platforms_for_actor_sizes(map: Dictionary) -> void:
	var moving: Array = map.get("moving", [])
	var min_width: float = maxf(190.0, player_hitbox_size.x * 3.0)
	for i: int in range(moving.size()):
		var p: Dictionary = moving[i]
		p["w"] = maxf(float(p.get("w", min_width)), min_width)
		p["h"] = maxf(float(p.get("h", 36.0)), 38.0)
		p["dx"] = clampf(float(p.get("dx", 0.0)), -120.0, 120.0)
		p["dy"] = clampf(float(p.get("dy", 0.0)), -64.0, 64.0)
		p["y"] = clampf(float(p.get("y", 440.0)), 365.0, 520.0)
		moving[i] = p
	map["moving"] = moving

func _adjust_points_to_platforms(map: Dictionary, key: String, hitbox: Vector2, margin: float) -> void:
	var points: Array = map.get(key, [])
	var platforms: Array = map.get("platforms", [])
	if points.is_empty() or platforms.is_empty():
		return
	for i: int in range(points.size()):
		var point: Vector2 = points[i]
		var platform: Dictionary = _best_platform_for_x(platforms, point.x)
		var left: float = float(platform.get("x", point.x)) + margin + hitbox.x * 0.5
		var right: float = float(platform.get("x", point.x)) + float(platform.get("w", 260.0)) - margin - hitbox.x * 0.5
		if right < left:
			right = left
		point.x = clampf(point.x, left, right)
		point.y = float(platform.get("y", point.y)) - hitbox.y * 0.5 - 4.0
		points[i] = point
	map[key] = points

func _adjust_collectibles_to_platforms(map: Dictionary) -> void:
	var points: Array = map.get("collectibles", [])
	var platforms: Array = map.get("platforms", [])
	if points.is_empty() or platforms.is_empty():
		return
	for i: int in range(points.size()):
		var point: Vector2 = points[i]
		var platform: Dictionary = _best_platform_for_x(platforms, point.x)
		var left: float = float(platform.get("x", point.x)) + 28.0
		var right: float = float(platform.get("x", point.x)) + float(platform.get("w", 260.0)) - 28.0
		point.x = clampf(point.x, left, maxf(left, right))
		point.y = float(platform.get("y", point.y)) - 78.0 - float((i % 3) * 12)
		points[i] = point
	map["collectibles"] = points

func _adjust_goal_to_platform(map: Dictionary) -> void:
	var platforms: Array = map.get("platforms", [])
	if platforms.is_empty():
		return
	var goal: Vector2 = map.get("goal", Vector2.ZERO)
	var platform: Dictionary = _best_platform_for_x(platforms, goal.x)
	goal.x = clampf(goal.x, float(platform.get("x", goal.x)) + 70.0, float(platform.get("x", goal.x)) + float(platform.get("w", 260.0)) - 70.0)
	goal.y = float(platform.get("y", goal.y)) - GOAL_VISUAL_SIZE.y * 0.5 - 4.0
	map["goal"] = goal

func _adjust_boss_to_platform(map: Dictionary) -> void:
	if not map.has("boss"):
		return
	var platforms: Array = map.get("platforms", [])
	if platforms.is_empty():
		return
	var boss: Vector2 = map.get("boss", Vector2.ZERO)
	var platform: Dictionary = _best_platform_for_x(platforms, boss.x)
	boss.x = clampf(boss.x, float(platform.get("x", boss.x)) + boss_hitbox_size.x * 0.65, float(platform.get("x", boss.x)) + float(platform.get("w", 260.0)) - boss_hitbox_size.x * 0.65)
	boss.y = float(platform.get("y", boss.y)) - boss_hitbox_size.y * 0.5 - 4.0
	map["boss"] = boss

func _best_platform_for_x(platforms: Array, x_value: float) -> Dictionary:
	var best: Dictionary = platforms[0]
	var best_score: float = INF
	for p: Dictionary in platforms:
		var left: float = float(p.get("x", 0.0))
		var right: float = left + float(p.get("w", 260.0))
		var score: float = 0.0
		if x_value < left:
			score = left - x_value
		elif x_value > right:
			score = x_value - right
		else:
			score = 0.0
		if score < best_score:
			best_score = score
			best = p
	return best


func _create_background(map: Dictionary) -> void:
	var length: float = float(map.get("length", 5200.0))
	var mood: String = str(theme.get("mood", "adventure"))
	var top: Color = _html_color(str(theme.get("top_color", "152238")), Color("#152238"))
	var bottom: Color = _html_color(str(theme.get("bottom_color", "314d79")), Color("#314d79"))
	var sky: ColorRect = ColorRect.new()
	sky.color = top
	sky.position = Vector2(-500, -300)
	sky.size = Vector2(length + 1300, 520)
	bg_root.add_child(sky)
	var horizon: ColorRect = ColorRect.new()
	horizon.color = bottom
	horizon.position = Vector2(-500, 220)
	horizon.size = Vector2(length + 1300, 460)
	bg_root.add_child(horizon)
	match mood:
		"robot":
			_draw_robot_background(length, top, bottom)
		"space":
			_draw_space_background(length, top, bottom)
		"forest":
			_draw_forest_background(length, top, bottom)
		"jungle":
			_draw_jungle_background(length, top, bottom)
		"ice":
			_draw_ice_background(length, top, bottom)
		"volcano":
			_draw_volcano_background(length, top, bottom)
		"fantasy":
			_draw_fantasy_background(length, top, bottom)
		"mountain":
			_draw_mountain_background(length, top, bottom)
		"desert":
			_draw_desert_background(length, top, bottom)
		"beach":
			_draw_beach_background(length, top, bottom)
		"city":
			_draw_city_background(length, top, bottom)
		"cave":
			_draw_cave_background(length, top, bottom)
		"underwater":
			_draw_underwater_background(length, top, bottom)
		"haunted":
			_draw_haunted_background(length, top, bottom)
		"sky":
			_draw_sky_background(length, top, bottom)
		"swamp":
			_draw_swamp_background(length, top, bottom)
		"pirate":
			_draw_pirate_background(length, top, bottom)
		"farm":
			_draw_farm_background(length, top, bottom)
		"candy":
			_draw_candy_background(length, top, bottom)
		_:
			_draw_adventure_background(length, top, bottom)
	_draw_polished_background_layers(length, mood, top, bottom)

func _draw_robot_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(30):
		var wire: ColorRect = ColorRect.new()
		wire.color = Color(0.35, 0.9, 1.0, 0.12 + float(i % 3) * 0.04)
		wire.position = Vector2(float(i) * 260.0 - 420.0, 100.0 + float((i * 73) % 280))
		wire.size = Vector2(140 + float((i * 17) % 120), 3)
		bg_root.add_child(wire)
		var node: ColorRect = ColorRect.new()
		node.color = Color(0.55, 0.95, 1.0, 0.22)
		node.position = wire.position + Vector2(wire.size.x - 4, -5)
		node.size = Vector2(10, 10)
		bg_root.add_child(node)
	for b: int in range(24):
		var block: ColorRect = ColorRect.new()
		block.color = bottom.darkened(0.20 + float(b % 3) * 0.08)
		block.position = Vector2(float(b) * 320.0 - 450.0, 355.0 - float((b * 41) % 120))
		block.size = Vector2(180.0 + float((b * 19) % 90), 270.0)
		bg_root.add_child(block)
		for w: int in range(4):
			var light: ColorRect = ColorRect.new()
			light.color = Color(0.55, 0.95, 1.0, 0.18)
			light.size = Vector2(18, 10)
			light.position = block.position + Vector2(25 + w * 34, 30 + float((b + w) % 5) * 32)
			bg_root.add_child(light)

func _draw_space_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(120):
		var star: ColorRect = ColorRect.new()
		star.color = Color(1, 1, 1, 0.18 + float(i % 5) * 0.06)
		star.size = Vector2(2 + i % 3, 2 + i % 3)
		star.position = Vector2(float((i * 211) % int(length + 700)) - 350.0, -120.0 + float((i * 79) % 430))
		bg_root.add_child(star)
	for p: int in range(7):
		var planet: Polygon2D = Polygon2D.new()
		var r: float = 28.0 + float((p * 13) % 38)
		var points: PackedVector2Array = PackedVector2Array()
		for j: int in range(18):
			var a: float = TAU * float(j) / 18.0
			points.append(Vector2(cos(a) * r, sin(a) * r))
		planet.polygon = points
		planet.position = Vector2(float(p) * 880.0 + 240.0, 60.0 + float((p * 47) % 170))
		planet.color = bottom.lightened(0.2 + float(p % 3) * 0.1)
		bg_root.add_child(planet)

func _draw_forest_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(42):
		var trunk: ColorRect = ColorRect.new()
		trunk.color = Color(0.18, 0.10, 0.05, 0.55)
		trunk.size = Vector2(22, 180 + float((i * 17) % 90))
		trunk.position = Vector2(float(i) * 170.0 - 460.0, 520.0 - trunk.size.y)
		bg_root.add_child(trunk)
		var leaves: Polygon2D = Polygon2D.new()
		leaves.polygon = PackedVector2Array([Vector2(-75, 50), Vector2(0, -80), Vector2(75, 50)])
		leaves.position = trunk.position + Vector2(11, -15)
		leaves.color = bottom.lightened(0.10)
		bg_root.add_child(leaves)

func _draw_jungle_background(length: float, top: Color, bottom: Color) -> void:
	_draw_forest_background(length, top, bottom)
	for i: int in range(34):
		var vine: ColorRect = ColorRect.new()
		vine.color = Color(0.15, 0.65, 0.23, 0.38)
		vine.size = Vector2(8, 110 + float((i * 29) % 130))
		vine.position = Vector2(float(i) * 210.0 - 420.0, -40.0 + float((i * 47) % 190))
		bg_root.add_child(vine)
		var leaf: Polygon2D = Polygon2D.new()
		leaf.polygon = PackedVector2Array([Vector2(-28, 0), Vector2(0, -18), Vector2(34, 0), Vector2(0, 18)])
		leaf.position = vine.position + Vector2(4, vine.size.y * 0.55)
		leaf.color = bottom.lightened(0.22)
		bg_root.add_child(leaf)

func _draw_mountain_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(24):
		var mountain: Polygon2D = Polygon2D.new()
		mountain.polygon = PackedVector2Array([Vector2(-260, 120), Vector2(0, -190 - float(i % 3) * 35), Vector2(260, 120)])
		mountain.position = Vector2(float(i) * 330.0 - 520.0, 520.0)
		mountain.color = bottom.darkened(0.16 + float(i % 2) * 0.08)
		bg_root.add_child(mountain)
		var snow: Polygon2D = Polygon2D.new()
		snow.polygon = PackedVector2Array([Vector2(-58, -58), Vector2(0, -190 - float(i % 3) * 35), Vector2(62, -58), Vector2(20, -82), Vector2(0, -66), Vector2(-20, -82)])
		snow.position = mountain.position
		snow.color = Color(1, 1, 1, 0.32)
		bg_root.add_child(snow)

func _draw_desert_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(28):
		var dune: Polygon2D = Polygon2D.new()
		dune.polygon = PackedVector2Array([Vector2(-220, 50), Vector2(-60, -55), Vector2(110, -20), Vector2(260, 55)])
		dune.position = Vector2(float(i) * 300.0 - 500.0, 520.0 + float(i % 2) * 28.0)
		dune.color = bottom.lightened(0.08 + float(i % 3) * 0.04)
		bg_root.add_child(dune)
	for c: int in range(13):
		var cactus: ColorRect = ColorRect.new()
		cactus.color = Color(0.08, 0.37, 0.18, 0.42)
		cactus.size = Vector2(18, 90)
		cactus.position = Vector2(float(c) * 560.0 - 300.0, 410.0)
		bg_root.add_child(cactus)
		var arm: ColorRect = ColorRect.new()
		arm.color = cactus.color
		arm.size = Vector2(45, 14)
		arm.position = cactus.position + Vector2(-34, 28)
		bg_root.add_child(arm)

func _draw_beach_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(18):
		var wave: ColorRect = ColorRect.new()
		wave.color = Color(1, 1, 1, 0.15)
		wave.size = Vector2(150, 5)
		wave.position = Vector2(float(i) * 430.0 - 260.0, 390.0 + float((i * 31) % 90))
		bg_root.add_child(wave)
	for p: int in range(12):
		var trunk: ColorRect = ColorRect.new()
		trunk.color = Color(0.42, 0.24, 0.10, 0.45)
		trunk.size = Vector2(18, 145)
		trunk.rotation = -0.18
		trunk.position = Vector2(float(p) * 610.0 - 240.0, 375.0)
		bg_root.add_child(trunk)
		for j: int in range(4):
			var leaf: Polygon2D = Polygon2D.new()
			leaf.polygon = PackedVector2Array([Vector2(0, 0), Vector2(90, -24), Vector2(18, 22)])
			leaf.position = trunk.position + Vector2(10, -5)
			leaf.rotation = float(j) * PI * 0.5
			leaf.color = Color(0.10, 0.55, 0.20, 0.36)
			bg_root.add_child(leaf)

func _draw_city_background(length: float, top: Color, bottom: Color) -> void:
	for b: int in range(32):
		var building: ColorRect = ColorRect.new()
		building.color = bottom.darkened(0.10 + float(b % 4) * 0.06)
		building.size = Vector2(120 + float((b * 17) % 85), 190 + float((b * 37) % 180))
		building.position = Vector2(float(b) * 210.0 - 460.0, 560.0 - building.size.y)
		bg_root.add_child(building)
		for w: int in range(6):
			var lit: ColorRect = ColorRect.new()
			lit.color = Color(1.0, 0.86, 0.38, 0.16 + float((b + w) % 3) * 0.04)
			lit.size = Vector2(13, 16)
			lit.position = building.position + Vector2(18 + float(w % 3) * 34, 25 + float(w / 3) * 46)
			bg_root.add_child(lit)

func _draw_cave_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(34):
		var stalactite: Polygon2D = Polygon2D.new()
		stalactite.polygon = PackedVector2Array([Vector2(-38, 0), Vector2(0, 120 + float(i % 4) * 35), Vector2(38, 0)])
		stalactite.position = Vector2(float(i) * 230.0 - 480.0, -30.0)
		stalactite.color = bottom.darkened(0.15)
		bg_root.add_child(stalactite)
		var rock: Polygon2D = Polygon2D.new()
		rock.polygon = PackedVector2Array([Vector2(-50, 90), Vector2(0, -70), Vector2(55, 90)])
		rock.position = Vector2(float(i) * 230.0 - 360.0, 560.0)
		rock.color = bottom.lightened(0.08)
		bg_root.add_child(rock)

func _draw_underwater_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(80):
		var bubble: Polygon2D = Polygon2D.new()
		var r: float = 5.0 + float(i % 5) * 3.0
		var pts: PackedVector2Array = PackedVector2Array()
		for j: int in range(10):
			var a: float = TAU * float(j) / 10.0
			pts.append(Vector2(cos(a) * r, sin(a) * r))
		bubble.polygon = pts
		bubble.position = Vector2(float((i * 191) % int(length + 650)) - 320.0, float((i * 83) % 520) - 100.0)
		bubble.color = Color(0.75, 0.95, 1.0, 0.14)
		bg_root.add_child(bubble)
	for c: int in range(25):
		var coral: Polygon2D = Polygon2D.new()
		coral.polygon = PackedVector2Array([Vector2(-30, 80), Vector2(-12, 0), Vector2(0, 45), Vector2(18, -20), Vector2(34, 80)])
		coral.position = Vector2(float(c) * 300.0 - 440.0, 520.0)
		coral.color = bottom.lightened(0.24)
		bg_root.add_child(coral)

func _draw_haunted_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(22):
		var grave: ColorRect = ColorRect.new()
		grave.color = Color(0.45, 0.48, 0.55, 0.28)
		grave.size = Vector2(48, 70)
		grave.position = Vector2(float(i) * 330.0 - 420.0, 460.0 + float(i % 3) * 20.0)
		bg_root.add_child(grave)
	for h: int in range(7):
		var house: ColorRect = ColorRect.new()
		house.color = bottom.darkened(0.28)
		house.size = Vector2(170, 155)
		house.position = Vector2(float(h) * 980.0 + 120.0, 320.0)
		bg_root.add_child(house)
		var roof: Polygon2D = Polygon2D.new()
		roof.polygon = PackedVector2Array([Vector2(-25, 0), Vector2(85, -90), Vector2(195, 0)])
		roof.position = house.position
		roof.color = top.lightened(0.18)
		bg_root.add_child(roof)

func _draw_sky_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(42):
		var cloud: Polygon2D = Polygon2D.new()
		cloud.position = Vector2(float((i * 281) % int(length + 800)) - 380.0, 40.0 + float((i * 71) % 360))
		cloud.polygon = PackedVector2Array([Vector2(-86, 22), Vector2(-42, -32), Vector2(18, -42), Vector2(72, 0), Vector2(104, 34), Vector2(-94, 34)])
		cloud.color = Color(1, 1, 1, 0.18 + float(i % 4) * 0.035)
		bg_root.add_child(cloud)

func _draw_swamp_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(28):
		var water: ColorRect = ColorRect.new()
		water.color = Color(0.19, 0.32, 0.16, 0.26)
		water.size = Vector2(240, 22)
		water.position = Vector2(float(i) * 280.0 - 430.0, 500.0 + float(i % 4) * 16.0)
		bg_root.add_child(water)
		var stump: ColorRect = ColorRect.new()
		stump.color = Color(0.22, 0.13, 0.07, 0.40)
		stump.size = Vector2(26, 110)
		stump.position = Vector2(float(i) * 280.0 - 360.0, 410.0)
		bg_root.add_child(stump)

func _draw_pirate_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(18):
		var wave: ColorRect = ColorRect.new()
		wave.color = Color(1, 1, 1, 0.14)
		wave.size = Vector2(190, 5)
		wave.position = Vector2(float(i) * 410.0 - 350.0, 430.0 + float((i * 23) % 80))
		bg_root.add_child(wave)
	for s: int in range(9):
		var hull: Polygon2D = Polygon2D.new()
		hull.polygon = PackedVector2Array([Vector2(-90, 0), Vector2(90, 0), Vector2(55, 44), Vector2(-55, 44)])
		hull.position = Vector2(float(s) * 820.0 + 160.0, 405.0)
		hull.color = Color(0.30, 0.16, 0.08, 0.36)
		bg_root.add_child(hull)
		var mast: ColorRect = ColorRect.new()
		mast.color = Color(0.25, 0.13, 0.06, 0.38)
		mast.size = Vector2(10, 120)
		mast.position = hull.position + Vector2(-5, -118)
		bg_root.add_child(mast)
		var sail: Polygon2D = Polygon2D.new()
		sail.polygon = PackedVector2Array([Vector2(0, 0), Vector2(82, 38), Vector2(0, 76)])
		sail.position = mast.position + Vector2(6, 6)
		sail.color = Color(1, 1, 1, 0.22)
		bg_root.add_child(sail)

func _draw_farm_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(26):
		var field: ColorRect = ColorRect.new()
		field.color = Color(0.36, 0.55, 0.20, 0.22 + float(i % 3) * 0.04)
		field.size = Vector2(220, 36)
		field.position = Vector2(float(i) * 270.0 - 420.0, 480.0 + float(i % 3) * 35.0)
		bg_root.add_child(field)
	for b: int in range(9):
		var barn: ColorRect = ColorRect.new()
		barn.color = Color(0.70, 0.16, 0.16, 0.34)
		barn.size = Vector2(130, 100)
		barn.position = Vector2(float(b) * 820.0 + 90.0, 390.0)
		bg_root.add_child(barn)
		var roof: Polygon2D = Polygon2D.new()
		roof.polygon = PackedVector2Array([Vector2(-18, 0), Vector2(65, -55), Vector2(148, 0)])
		roof.position = barn.position
		roof.color = Color(0.35, 0.10, 0.10, 0.38)
		bg_root.add_child(roof)

func _draw_candy_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(26):
		var candy: Polygon2D = Polygon2D.new()
		var pts: PackedVector2Array = PackedVector2Array()
		var r: float = 25.0 + float(i % 4) * 7.0
		for j: int in range(14):
			var a: float = TAU * float(j) / 14.0
			pts.append(Vector2(cos(a) * r, sin(a) * r))
		candy.polygon = pts
		candy.position = Vector2(float(i) * 285.0 - 390.0, 140.0 + float((i * 57) % 330))
		candy.color = Color(1.0, 0.50 + float(i % 3) * 0.12, 0.75, 0.18)
		bg_root.add_child(candy)

func _draw_ice_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(24):
		var shard: Polygon2D = Polygon2D.new()
		shard.polygon = PackedVector2Array([Vector2(-50, 90), Vector2(0, -90), Vector2(55, 90)])
		shard.position = Vector2(float(i) * 290.0 - 360.0, 520.0)
		shard.color = Color(0.80, 0.96, 1.0, 0.22 + float(i % 3) * 0.05)
		bg_root.add_child(shard)

func _draw_volcano_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(22):
		var volcano: Polygon2D = Polygon2D.new()
		volcano.polygon = PackedVector2Array([Vector2(-180, 90), Vector2(0, -150 - float(i % 2) * 40), Vector2(180, 90)])
		volcano.position = Vector2(float(i) * 360.0 - 430.0, 560.0)
		volcano.color = bottom.darkened(0.22)
		bg_root.add_child(volcano)
		var lava: ColorRect = ColorRect.new()
		lava.color = Color(1.0, 0.22, 0.08, 0.25)
		lava.size = Vector2(22, 95)
		lava.position = volcano.position + Vector2(-11, -120)
		bg_root.add_child(lava)

func _draw_fantasy_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(18):
		var tower: ColorRect = ColorRect.new()
		tower.color = bottom.darkened(0.16 + float(i % 3) * 0.07)
		tower.position = Vector2(float(i) * 420.0 - 420.0, 250.0 + float((i * 31) % 90))
		tower.size = Vector2(95, 320)
		bg_root.add_child(tower)
		var roof: Polygon2D = Polygon2D.new()
		roof.polygon = PackedVector2Array([Vector2(-18, 0), Vector2(48, -70), Vector2(114, 0)])
		roof.position = tower.position
		roof.color = top.lightened(0.25)
		bg_root.add_child(roof)

func _draw_adventure_background(length: float, top: Color, bottom: Color) -> void:
	for i: int in range(26):
		var cloud: Polygon2D = Polygon2D.new()
		cloud.position = Vector2(float((i * 317) % int(length + 800)) - 300.0, 70.0 + float((i * 97) % 200))
		cloud.polygon = PackedVector2Array([Vector2(-70, 25), Vector2(-35, -18), Vector2(15, -28), Vector2(64, 10), Vector2(85, 34), Vector2(-80, 34)])
		cloud.color = Color(1, 1, 1, 0.08 + float(i % 4) * 0.025)
		bg_root.add_child(cloud)
	for h: int in range(18):
		var hill: Polygon2D = Polygon2D.new()
		hill.position = Vector2(float(h * 390) - 420.0, 560)
		hill.polygon = PackedVector2Array([Vector2(-260, 80), Vector2(0, -110 - float(h % 3) * 25), Vector2(260, 80)])
		hill.color = bottom.darkened(0.16 + float(h % 2) * 0.06)
		bg_root.add_child(hill)


func _draw_platform_texture_tiles(parent: Node2D, asset: Dictionary, size_value: Vector2, ground: Color) -> void:
	if asset.is_empty() or not bool(asset.get("used", false)):
		return
	var image: Image = _trim_transparent_image(_image_from_asset(asset))
	if image.is_empty():
		return
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	var tile_target: float = 26.0
	var scale_amount: float = clampf(tile_target / maxf(float(texture.get_width()), float(texture.get_height())), 0.6, 3.0)
	var tile_w: float = float(texture.get_width()) * scale_amount
	var count: int = maxi(1, int(floor(size_value.x / maxf(tile_w + 6.0, 20.0))))
	var spacing: float = size_value.x / float(count)
	for i: int in range(count):
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.texture = texture
		sprite.centered = true
		sprite.scale = Vector2.ONE * scale_amount
		sprite.position = Vector2((float(i) + 0.5) * spacing, 13.0)
		sprite.modulate = Color(1, 1, 1, 0.82)
		parent.add_child(sprite)

func _draw_platform_detail(parent: Node2D, size_value: Vector2, ground: Color) -> void:
	var mood: String = str(theme.get("mood", "adventure"))
	var detail_count: int = clampi(int(size_value.x / 95.0), 1, 8)
	for i: int in range(detail_count):
		var x: float = 22.0 + float((i * 83) % maxi(24, int(size_value.x - 44.0)))
		if mood == "forest" or mood == "jungle" or mood == "farm" or mood == "swamp":
			var grass: Polygon2D = Polygon2D.new()
			grass.polygon = PackedVector2Array([
				Vector2(-8, 2), Vector2(-4, -9), Vector2(0, 2),
				Vector2(4, -12), Vector2(8, 2)
			])
			grass.position = Vector2(x, 2)
			grass.color = Color(0.35, 0.9, 0.28, 0.95)
			parent.add_child(grass)
		elif mood == "robot":
			var bolt: ColorRect = ColorRect.new()
			bolt.color = Color(0.55, 0.95, 1.0, 0.75)
			bolt.position = Vector2(x - 3, 4)
			bolt.size = Vector2(6, 6)
			parent.add_child(bolt)
		elif mood == "ice":
			var ice: Polygon2D = Polygon2D.new()
			ice.polygon = PackedVector2Array([Vector2(-10, 0), Vector2(0, -8), Vector2(10, 0), Vector2(0, 7)])
			ice.position = Vector2(x, 7)
			ice.color = Color(0.75, 1.0, 1.0, 0.7)
			parent.add_child(ice)
		elif mood == "volcano":
			var crack: ColorRect = ColorRect.new()
			crack.color = Color(1.0, 0.22, 0.05, 0.75)
			crack.position = Vector2(x, 12)
			crack.size = Vector2(3, maxf(8.0, size_value.y * 0.45))
			parent.add_child(crack)
		else:
			var pebble: ColorRect = ColorRect.new()
			pebble.color = ground.lightened(0.18)
			pebble.position = Vector2(x, 7 + float((i * 17) % maxi(5, int(maxf(6.0, size_value.y - 18.0)))))
			pebble.size = Vector2(10 + float(i % 3) * 3, 4)
			parent.add_child(pebble)

func _draw_polished_background_layers(length: float, mood: String, top: Color, bottom: Color) -> void:
	_draw_parallax_haze(length, bottom)
	match mood:
		"pizza":
			_draw_bg_pizza_polish(length)
		"arcade":
			_draw_bg_arcade_polish(length)
		"toy", "school", "lab", "dinosaur", "christmas":
			_draw_bg_room_polish(length, bottom)
		"robot":
			_draw_bg_robot_polish(length)
		"castle", "fantasy":
			_draw_bg_castle_polish(length, bottom)
		"forest", "jungle", "farm", "swamp":
			_draw_bg_nature_polish(length, bottom)
		"mountain", "ice":
			_draw_bg_mountain_polish(length, bottom)
		"space":
			_draw_bg_space_polish(length)
		"volcano":
			_draw_bg_volcano_polish(length)
		"desert", "beach":
			_draw_bg_soft_hills(length, bottom.lightened(0.12))
		"city":
			_draw_bg_city_polish(length)
		"cave", "underwater", "haunted", "candy", "pirate", "sky":
			_draw_bg_soft_hills(length, bottom)
		_:
			_draw_bg_nature_polish(length, bottom)

func _draw_parallax_haze(length: float, color: Color) -> void:
	for i: int in range(8):
		var band: ColorRect = ColorRect.new()
		band.color = Color(color.r, color.g, color.b, 0.05 + float(i % 3) * 0.018)
		band.position = Vector2(-500.0, 120.0 + float(i) * 48.0)
		band.size = Vector2(length + 1300.0, 26.0)
		bg_root.add_child(band)

func _draw_bg_soft_hills(length: float, color: Color) -> void:
	for i: int in range(18):
		var hill: Polygon2D = Polygon2D.new()
		hill.polygon = PackedVector2Array([Vector2(-230, 120), Vector2(-80, -20), Vector2(70, -70), Vector2(230, 120)])
		hill.position = Vector2(float(i) * 360.0 - 560.0, 520.0)
		hill.color = Color(color.r, color.g, color.b, 0.22)
		bg_root.add_child(hill)

func _draw_bg_nature_polish(length: float, color: Color) -> void:
	_draw_bg_soft_hills(length, color.darkened(0.10))
	for i: int in range(46):
		var bush: Polygon2D = Polygon2D.new()
		bush.polygon = PackedVector2Array([Vector2(-34, 22), Vector2(-14, -16), Vector2(6, -24), Vector2(34, 22)])
		bush.position = Vector2(float(i) * 145.0 - 430.0, 548.0 + float((i * 19) % 32))
		bush.color = Color(0.1, 0.45 + float(i % 3) * 0.08, 0.18, 0.38)
		bg_root.add_child(bush)

func _draw_bg_mountain_polish(length: float, color: Color) -> void:
	for i: int in range(16):
		var peak: Polygon2D = Polygon2D.new()
		peak.polygon = PackedVector2Array([Vector2(-210, 130), Vector2(0, -150 - float(i % 4) * 28), Vector2(210, 130)])
		peak.position = Vector2(float(i) * 430.0 - 620.0, 440.0)
		peak.color = Color(color.r, color.g, color.b, 0.32)
		bg_root.add_child(peak)
		var cap: Polygon2D = Polygon2D.new()
		cap.polygon = PackedVector2Array([Vector2(-42, -48), Vector2(0, -150 - float(i % 4) * 28), Vector2(46, -48), Vector2(14, -70), Vector2(-10, -58)])
		cap.position = peak.position
		cap.color = Color(0.9, 0.96, 1.0, 0.45)
		bg_root.add_child(cap)

func _draw_bg_robot_polish(length: float) -> void:
	for i: int in range(34):
		var pipe: ColorRect = ColorRect.new()
		pipe.color = Color(0.35, 0.85, 1.0, 0.20)
		pipe.position = Vector2(float(i) * 210.0 - 520.0, 180.0 + float((i * 61) % 310))
		pipe.size = Vector2(120.0 + float((i * 23) % 130), 7.0)
		bg_root.add_child(pipe)
		var gear: Polygon2D = Polygon2D.new()
		var pts: PackedVector2Array = PackedVector2Array()
		for j: int in range(12):
			var r: float = 16.0 if j % 2 == 0 else 9.0
			var a: float = TAU * float(j) / 12.0
			pts.append(Vector2(cos(a) * r, sin(a) * r))
		gear.polygon = pts
		gear.position = pipe.position + Vector2(pipe.size.x + 16.0, 4.0)
		gear.color = Color(0.55, 0.95, 1.0, 0.20)
		bg_root.add_child(gear)

func _draw_bg_castle_polish(length: float, color: Color) -> void:
	for i: int in range(12):
		var wall: ColorRect = ColorRect.new()
		wall.color = Color(color.r, color.g, color.b, 0.28)
		wall.position = Vector2(float(i) * 520.0 - 580.0, 300.0)
		wall.size = Vector2(300, 220)
		bg_root.add_child(wall)
		for t: int in range(3):
			var tower: ColorRect = ColorRect.new()
			tower.color = Color(color.r, color.g, color.b, 0.34)
			tower.position = wall.position + Vector2(float(t) * 110.0, -60.0)
			tower.size = Vector2(58, 280)
			bg_root.add_child(tower)

func _draw_bg_space_polish(length: float) -> void:
	for i: int in range(12):
		var nebula: Polygon2D = Polygon2D.new()
		nebula.polygon = PackedVector2Array([Vector2(-90, 0), Vector2(-20, -38), Vector2(80, -12), Vector2(48, 36), Vector2(-50, 34)])
		nebula.position = Vector2(float(i) * 520.0 - 420.0, 90.0 + float((i * 47) % 270))
		nebula.color = Color(0.5 + float(i % 3) * 0.12, 0.25, 1.0, 0.13)
		bg_root.add_child(nebula)

func _draw_bg_volcano_polish(length: float) -> void:
	for i: int in range(30):
		var ember: ColorRect = ColorRect.new()
		ember.color = Color(1.0, 0.28, 0.04, 0.24)
		ember.size = Vector2(3 + i % 3, 3 + i % 3)
		ember.position = Vector2(float((i * 229) % int(length + 800.0)) - 430.0, 100.0 + float((i * 83) % 410))
		bg_root.add_child(ember)

func _draw_bg_city_polish(length: float) -> void:
	for i: int in range(26):
		var building: ColorRect = ColorRect.new()
		building.color = Color(0.08, 0.11, 0.18, 0.45)
		building.size = Vector2(80 + float((i * 29) % 90), 160 + float((i * 43) % 220))
		building.position = Vector2(float(i) * 210.0 - 520.0, 540.0 - building.size.y)
		bg_root.add_child(building)
		for w: int in range(4):
			var window: ColorRect = ColorRect.new()
			window.color = Color(1.0, 0.85, 0.35, 0.28)
			window.size = Vector2(8, 12)
			window.position = building.position + Vector2(16 + float(w) * 20.0, 28 + float((i + w) % 6) * 24.0)
			bg_root.add_child(window)


func _draw_bg_pizza_polish(length: float) -> void:
	for i: int in range(24):
		var table: ColorRect = ColorRect.new()
		table.color = Color(0.45, 0.18, 0.08, 0.25)
		table.position = Vector2(float(i) * 250.0 - 460.0, 470.0)
		table.size = Vector2(90, 18)
		bg_root.add_child(table)
		var pizza: Polygon2D = Polygon2D.new()
		pizza.polygon = PackedVector2Array([Vector2(0, -22), Vector2(-24, 22), Vector2(24, 22)])
		pizza.position = table.position + Vector2(45, -10)
		pizza.color = Color(1.0, 0.78, 0.22, 0.30)
		bg_root.add_child(pizza)

func _draw_bg_arcade_polish(length: float) -> void:
	for i: int in range(28):
		var cab: ColorRect = ColorRect.new()
		cab.color = Color(0.15, 0.05, 0.30, 0.32)
		cab.position = Vector2(float(i) * 210.0 - 440.0, 360.0)
		cab.size = Vector2(70, 150)
		bg_root.add_child(cab)
		var screen: ColorRect = ColorRect.new()
		screen.color = Color(0.2, 0.95, 1.0, 0.28)
		screen.position = cab.position + Vector2(12, 18)
		screen.size = Vector2(46, 42)
		bg_root.add_child(screen)

func _draw_bg_room_polish(length: float, color: Color) -> void:
	for i: int in range(20):
		var shelf: ColorRect = ColorRect.new()
		shelf.color = Color(color.r, color.g, color.b, 0.22)
		shelf.position = Vector2(float(i) * 310.0 - 500.0, 210.0 + float((i * 37) % 230))
		shelf.size = Vector2(180, 14)
		bg_root.add_child(shelf)

func _create_platforms(map: Dictionary) -> void:
	for p: Dictionary in map.get("platforms", []):
		_create_platform(Vector2(float(p["x"]), float(p["y"])), Vector2(float(p["w"]), float(p["h"])), false, {})
	for p2: Dictionary in map.get("moving", []):
		var platform: StaticBody2D = _create_platform(Vector2(float(p2["x"]), float(p2["y"])), Vector2(float(p2["w"]), float(p2["h"])), true, p2)
		moving_platforms.append({"node": platform, "origin": platform.position, "data": p2, "time": randf() * 10.0})

func _create_platform(pos: Vector2, size_value: Vector2, moving: bool, _data: Dictionary) -> StaticBody2D:
	var body: StaticBody2D = StaticBody2D.new()
	body.position = pos
	platform_root.add_child(body)
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect_shape: RectangleShape2D = RectangleShape2D.new()
	rect_shape.size = size_value
	shape.shape = rect_shape
	shape.position = size_value * 0.5
	body.add_child(shape)
	var visual: Node2D = Node2D.new()
	body.add_child(visual)
	_draw_platform_visual(visual, assets.get("Platform", {}), size_value)
	if moving:
		body.add_to_group("moving_platform")
	return body

func _draw_platform_visual(parent: Node2D, asset: Dictionary, size_value: Vector2) -> void:
	var ground: Color = _html_color(str(theme.get("ground_color", "284b36")), Color("#284b36"))
	var top_color: Color = ground.lightened(0.32)
	var side_color: Color = ground.darkened(0.05)
	var bottom_color: Color = ground.darkened(0.22)

	var body_rect: ColorRect = ColorRect.new()
	body_rect.color = side_color
	body_rect.position = Vector2(0, 8)
	body_rect.size = Vector2(size_value.x, maxf(4.0, size_value.y - 8.0))
	parent.add_child(body_rect)

	var top_rect: ColorRect = ColorRect.new()
	top_rect.color = top_color
	top_rect.position = Vector2(0, 0)
	top_rect.size = Vector2(size_value.x, 12)
	parent.add_child(top_rect)

	var bottom_rect: ColorRect = ColorRect.new()
	bottom_rect.color = bottom_color
	bottom_rect.position = Vector2(0, maxf(0.0, size_value.y - 10.0))
	bottom_rect.size = Vector2(size_value.x, 10)
	parent.add_child(bottom_rect)

	var left_cap: ColorRect = ColorRect.new()
	left_cap.color = ground.darkened(0.14)
	left_cap.position = Vector2(0, 8)
	left_cap.size = Vector2(10, maxf(4.0, size_value.y - 8.0))
	parent.add_child(left_cap)

	var right_cap: ColorRect = ColorRect.new()
	right_cap.color = ground.darkened(0.18)
	right_cap.position = Vector2(maxf(0.0, size_value.x - 10.0), 8)
	right_cap.size = Vector2(10, maxf(4.0, size_value.y - 8.0))
	parent.add_child(right_cap)

	_draw_platform_texture_tiles(parent, asset, size_value, ground)
	_draw_platform_detail(parent, size_value, ground)


func _create_hazards(map: Dictionary) -> void:
	for h: Dictionary in map.get("hazards", []):
		var area: Area2D = Area2D.new()
		area.position = Vector2(float(h["x"]), float(h["y"]))
		area.add_to_group(HAZARD_GROUP)
		object_root.add_child(area)
		hazards.append(area)
		var shape: CollisionShape2D = CollisionShape2D.new()
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = Vector2(float(h["w"]), float(h["h"]))
		shape.shape = rect
		shape.position = rect.size * 0.5
		area.add_child(shape)
		var color: ColorRect = ColorRect.new()
		color.color = Color("#ff4d5a")
		color.size = rect.size
		area.add_child(color)
		area.body_entered.connect(func(body: Node) -> void:
			if body == player:
				_damage_player(1, Vector2(-float(facing) * 220.0, -280.0))
		)

func _create_collectibles(map: Dictionary) -> void:
	for p: Vector2 in map.get("collectibles", []):
		var area: Area2D = Area2D.new()
		area.position = p
		area.add_to_group(COLLECTIBLE_GROUP)
		object_root.add_child(area)
		collectibles.append(area)
		var shape: CollisionShape2D = CollisionShape2D.new()
		area.add_child(shape)
		var sprite: Sprite2D = _draw_asset_sprite(area, assets.get("Collectible", {}), COLLECTIBLE_VISUAL_SIZE, Color("#ffec27"), Vector2.ZERO)
		_set_collision_from_sprite(shape, sprite, MIN_PIXEL_HITBOX, 1.0)
		area.body_entered.connect(func(body: Node) -> void:
			if body == player and is_instance_valid(area):
				_collect_item(area)
		)

func _create_checkpoints(map: Dictionary) -> void:
	checkpoint_areas.clear()
	var spawn: Vector2 = map.get("spawn", Vector2(90, 470))
	var goal: Vector2 = map.get("goal", Vector2(5000, 420))
	var middle_x: float = (spawn.x + goal.x) * 0.5

	_create_checkpoint_area(spawn + Vector2(0, -18), true)

	var best_pos: Vector2 = Vector2(middle_x, spawn.y)
	var best_dist: float = INF
	for platform: Dictionary in map.get("platforms", []):
		var px: float = float(platform.get("x", 0.0))
		var py: float = float(platform.get("y", 0.0))
		var pw: float = float(platform.get("w", 220.0))
		var candidate: Vector2 = Vector2(px + pw * 0.5, py - 34.0)
		var dist: float = absf(candidate.x - middle_x)
		if dist < best_dist:
			best_dist = dist
			best_pos = candidate
	_create_checkpoint_area(best_pos, false)

func _create_checkpoint_area(pos: Vector2, active_at_start: bool) -> void:
	var area: Area2D = Area2D.new()
	area.name = "Checkpoint"
	area.position = pos
	area.set_meta("active", active_at_start)
	object_root.add_child(area)
	checkpoint_areas.append(area)

	# Checkpoints use only the drawn checkpoint artwork—no pole or flag.
	var art_node: Node2D = Node2D.new()
	art_node.position = Vector2(0, -22)
	area.add_child(art_node)

	var sprite: Sprite2D = _draw_asset_sprite(
		art_node,
		assets.get("Checkpoint", {}),
		Vector2(60, 84),
		Color("#29adff"),
		Vector2.ZERO
	)
	sprite.modulate.a = 1.0 if active_at_start else 0.72

	var shape: CollisionShape2D = CollisionShape2D.new()
	area.add_child(shape)
	_set_collision_from_sprite(shape, sprite, MIN_PIXEL_HITBOX, 1.0)

	if active_at_start:
		checkpoint_position = area.global_position + Vector2(0, -10)

	area.body_entered.connect(func(body: Node) -> void:
		if body == player:
			_activate_checkpoint(area)
	)

func _activate_checkpoint(area: Area2D) -> void:
	if area == null or not is_instance_valid(area):
		return

	checkpoint_position = area.global_position + Vector2(0, -10)
	if bool(area.get_meta("active", false)):
		return

	area.set_meta("active", true)

	var art_node: Node2D = area.get_node_or_null("Node2D") as Node2D
	if art_node != null and art_node.get_child_count() > 0:
		var sprite: Sprite2D = art_node.get_child(0) as Sprite2D
		if sprite != null:
			sprite.modulate.a = 1.0
			var tween: Tween = create_tween()
			tween.tween_property(sprite, "scale", sprite.scale * 1.15, 0.10)
			tween.tween_property(sprite, "scale", sprite.scale / 1.15, 0.14)

	_spawn_particle(area.global_position + Vector2(0, -35), Color("#ffec27"), 16)
	_play_sfx("collect")
	_show_notice("Checkpoint!", 1.0)

func _create_goal(map: Dictionary) -> void:
	var area: Area2D = Area2D.new()
	area.position = map.get("goal", Vector2(5000, 420))
	area.add_to_group(GOAL_GROUP)
	object_root.add_child(area)
	var shape: CollisionShape2D = CollisionShape2D.new()
	area.add_child(shape)
	var sprite: Sprite2D = _draw_asset_sprite(area, assets.get("Goal", {}), GOAL_VISUAL_SIZE, Color("#ff77a8"), Vector2(0, -48))
	_set_collision_from_sprite(shape, sprite, MIN_PIXEL_HITBOX, 1.0)
	area.body_entered.connect(func(body: Node) -> void:
		if body == player:
			_try_goal()
	)

func _create_player(map: Dictionary) -> void:
	spawn_position = map.get("spawn", Vector2(90, 470))
	checkpoint_position = spawn_position
	player = CharacterBody2D.new()
	player.name = "Player"
	player.add_to_group(PLAYER_GROUP)
	player.position = spawn_position
	object_root.add_child(player)
	player_collision = CollisionShape2D.new()
	player.add_child(player_collision)
	player_sprite = _draw_asset_sprite(player, assets.get("Player", {}), PLAYER_VISUAL_SIZE, Color("#33dd55"), Vector2(0, -6))
	_setup_player_animation_frames()
	_set_collision_from_sprite(player_collision, player_sprite, MIN_PIXEL_HITBOX, 1.0)
	player_hitbox_size = _shape_size(player_collision, player_hitbox_size)
	player_base_scale = player_sprite.scale
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 9.0
	camera.zoom = Vector2.ONE * float(game_settings.get("camera_zoom", 2.05))
	camera.limit_left = -100
	camera.limit_top = -300
	camera.limit_bottom = 700
	camera.limit_right = int(float(map.get("length", 5200.0)) + 500.0)
	player.add_child(camera)
	camera.make_current()

func _create_enemies(map: Dictionary) -> void:
	var points: Array = map.get("enemies", [])
	for i: int in range(points.size()):
		var enemy: CharacterBody2D = CharacterBody2D.new()
		enemy.name = "Enemy"
		enemy.add_to_group(ENEMY_GROUP)
		enemy.position = points[i]
		object_root.add_child(enemy)
		var shape: CollisionShape2D = CollisionShape2D.new()
		enemy.add_child(shape)
		var sprite: Sprite2D = _draw_asset_sprite(enemy, assets.get("Enemy", {}), ENEMY_VISUAL_SIZE, Color("#ff5c57"), Vector2.ZERO)
		_set_collision_from_sprite(shape, sprite, MIN_PIXEL_HITBOX, 1.0)
		enemy_hitbox_size = _shape_size(shape, enemy_hitbox_size)
		enemies.append({
			"node": enemy,
			"sprite": sprite,
			"origin": enemy.position,
			"dir": -1 if i % 2 == 0 else 1,
			"patrol": 78.0,
			"speed": 78.0,
			"health": 1,
			"stun": 0.0
		})

func _create_boss(map: Dictionary) -> void:
	boss_node = CharacterBody2D.new()
	boss_node.name = "Boss"
	boss_node.position = map.get("boss", Vector2(5950, 410))
	boss_origin = boss_node.position
	boss_alive = true
	boss_health = int(gameplay.get("boss_health", 10))
	object_root.add_child(boss_node)
	var shape: CollisionShape2D = CollisionShape2D.new()
	boss_node.add_child(shape)
	boss_sprite = _draw_asset_sprite(boss_node, assets.get("Boss", {}), BOSS_VISUAL_SIZE, Color("#b13e53"), Vector2.ZERO)
	_set_collision_from_sprite(shape, boss_sprite, MIN_PIXEL_HITBOX, 1.0)
	boss_hitbox_size = _shape_size(shape, boss_hitbox_size)
	_show_notice("Boss ahead. Jump on it or attack it.", 3.0)

func _physics_process(delta: float) -> void:
	if not visible or player == null or paused:
		return
	anim_time += delta
	invincible_time = maxf(0.0, invincible_time - delta)
	attack_time = maxf(0.0, attack_time - delta)
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	_update_player(delta)
	_update_moving_platforms(delta)
	_update_enemies(delta)
	_update_boss(delta)
	_update_collectibles(delta)
	_update_particles(delta)
	_update_camera()
	_update_hud()

func _process(_delta: float) -> void:
	if waiting_for_bind != "":
		_capture_rebind_input()
	if Input.is_action_just_pressed("d2g_pause"):
		_show_settings_page()
	_fill_music_buffer()

func _update_player(delta: float) -> void:
	var on_floor: bool = player.is_on_floor()
	if on_floor:
		coyote_time = 0.12
	else:
		coyote_time = maxf(0.0, coyote_time - delta)
	jump_buffer = maxf(0.0, jump_buffer - delta)
	if Input.is_action_just_pressed("d2g_jump") or Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("ui_up"):
		jump_buffer = 0.16
	var axis: float = _get_move_axis()
	if axis != 0.0:
		facing = 1 if axis > 0.0 else -1
		player.velocity.x = axis * player_speed
	else:
		player.velocity.x = move_toward(player.velocity.x, 0.0, player_speed * 7.0 * delta)
	if jump_buffer > 0.0 and coyote_time > 0.0:
		player.velocity.y = jump_velocity
		jump_buffer = 0.0
		coyote_time = 0.0
		_play_sfx("jump")
	if not on_floor:
		player.velocity.y += gravity * delta
	var attack_now: bool = Input.is_action_just_pressed("d2g_attack") or Input.is_action_just_pressed("ui_select") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if attack_now and not attack_pressed_last:
		_attack()
	attack_pressed_last = attack_now
	player.move_and_slide()
	if player.position.y > 760:
		_damage_player(1, Vector2.ZERO)
		player.position = checkpoint_position
		player.velocity = Vector2.ZERO
	_animate_player(delta, on_floor)
	was_on_floor = on_floor

func _attack() -> void:
	if attack_cooldown > 0.0:
		return
	attack_cooldown = 0.28
	attack_time = 0.18
	_play_sfx("attack")
	var attack_center: Vector2 = player.global_position + Vector2(float(facing) * 58.0, -4.0)
	_spawn_particle(attack_center, Color("#ffe66d"), 10)
	for e: Dictionary in enemies:
		var enemy: CharacterBody2D = e.get("node", null)
		if enemy != null and is_instance_valid(enemy) and enemy.global_position.distance_to(attack_center) < 96.0:
			_kill_enemy(e)
			return
	if boss_alive and boss_node != null and boss_node.global_position.distance_to(attack_center) < 132.0:
		_damage_boss(1)

func _animate_player(delta: float, on_floor: bool) -> void:
	if player_sprite == null:
		return
	player_sprite.flip_h = facing < 0
	player_sprite.visible = invincible_time <= 0.0 or int(Time.get_ticks_msec() / 80) % 2 == 0
	var desired_state: String = "idle"
	if not on_floor:
		desired_state = "jump"
	elif absf(player.velocity.x) > 8.0:
		desired_state = "walk"
	_apply_player_animation(desired_state, delta)
	if attack_time > 0.0:
		player_sprite.position = player_sprite.position.lerp(Vector2(float(facing) * 10.0, -8.0), 18.0 * delta)
		player_sprite.rotation = lerpf(player_sprite.rotation, float(facing) * 0.18, 18.0 * delta)
		return
	player_sprite.rotation = lerpf(player_sprite.rotation, 0.0, 10.0 * delta)
	if not on_floor:
		var air_y: float = -11.0 if player.velocity.y < 0.0 else -2.0
		player_sprite.position = player_sprite.position.lerp(Vector2(0, air_y), 12.0 * delta)
	elif absf(player.velocity.x) > 8.0:
		run_step_time += delta * 15.5
		player_sprite.position = player_sprite.position.lerp(Vector2(0, -6.0 + sin(run_step_time) * 2.0), 16.0 * delta)
		player_sprite.rotation = lerpf(player_sprite.rotation, sin(run_step_time) * 0.045, 12.0 * delta)
		if int(run_step_time * 2.0) % 8 == 0:
			_spawn_particle(player.global_position + Vector2(-float(facing) * 16.0, 20), Color(1, 1, 1, 0.35), 1)
	else:
		run_step_time = 0.0
		player_sprite.position = player_sprite.position.lerp(Vector2(0, -6.0 + sin(anim_time * 2.8) * 0.8), 8.0 * delta)

func _setup_player_animation_frames() -> void:
	player_anim_frames.clear()
	player_anim_frames["idle"] = [_make_player_frame(assets.get("Player", {}))]
	player_anim_frames["walk"] = _make_player_frame_list("Walk")
	player_anim_frames["jump"] = [_make_player_frame(assets.get("Player", {}))]
	player_anim_state = "idle"
	player_anim_timer = 0.0
	player_anim_index = 0

func _make_player_frame_list(action_name: String) -> Array[Dictionary]:
	var frames: Array[Dictionary] = []
	for i: int in range(1, 6):
		var key: String = "Player " + action_name + " " + str(i)
		if assets.has(key):
			var asset: Dictionary = assets.get(key, {})
			if _asset_has_visible_pixels(asset):
				frames.append(_make_player_frame(asset))
	if frames.is_empty():
		frames.append(_make_player_frame(assets.get("Player", {})))
	return frames

func _make_player_frame(asset: Dictionary) -> Dictionary:
	var image: Image = Image.new()
	if not asset.is_empty() and bool(asset.get("used", false)):
		image = _trim_transparent_image(_image_from_asset(asset))
	if image.is_empty():
		image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
		image.fill(Color("#33dd55"))
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	var art_width: float = maxf(1.0, float(image.get_width()))
	var art_height: float = maxf(1.0, float(image.get_height()))
	var scale_amount: float = minf(PLAYER_VISUAL_SIZE.x / art_width, PLAYER_VISUAL_SIZE.y / art_height)
	scale_amount = clampf(scale_amount, 0.35, 10.0)
	return {"texture": texture, "scale": Vector2.ONE * scale_amount}

func _apply_player_animation(state: String, delta: float) -> void:
	if player_sprite == null:
		return
	if not player_anim_frames.has(state):
		state = "idle"
	var frames: Array = player_anim_frames.get(state, [])
	if frames.is_empty():
		return
	if player_anim_state != state:
		player_anim_state = state
		player_anim_timer = 0.0
		player_anim_index = 0
	var frame_speed: float = 0.16
	if state == "walk":
		frame_speed = 0.11
	elif state == "jump":
		frame_speed = 0.13
	if frames.size() > 1:
		player_anim_timer += delta
		while player_anim_timer >= frame_speed:
			player_anim_timer -= frame_speed
			player_anim_index = (player_anim_index + 1) % frames.size()
	else:
		player_anim_index = 0
	player_anim_index = clampi(player_anim_index, 0, frames.size() - 1)
	var frame: Dictionary = frames[player_anim_index]
	player_sprite.texture = frame.get("texture", player_sprite.texture)
	player_sprite.scale = frame.get("scale", player_base_scale)

func _asset_has_visible_pixels(asset: Dictionary) -> bool:
	if asset.is_empty():
		return false
	var pixels: PackedStringArray = _as_strings(asset.get("pixels", []))
	for pixel: String in pixels:
		if pixel.length() == 8 and pixel.substr(6, 2).to_lower() != "00":
			return true
		if pixel.length() == 6 and pixel.to_lower() != "000000":
			return true
	return false

func _update_moving_platforms(delta: float) -> void:
	for item: Dictionary in moving_platforms:
		var node: StaticBody2D = item.get("node", null)
		if node == null or not is_instance_valid(node):
			continue
		item["time"] = float(item.get("time", 0.0)) + delta * float((item.get("data", {}) as Dictionary).get("speed", 1.0))
		var data: Dictionary = item.get("data", {})
		var origin: Vector2 = item.get("origin", Vector2.ZERO)
		var offset: Vector2 = Vector2.ZERO
		offset.x = sin(float(item["time"])) * float(data.get("dx", 0.0))
		offset.y = sin(float(item["time"])) * float(data.get("dy", 0.0))
		node.position = origin + offset

func _has_ground_ahead(enemy: CharacterBody2D, dir: int) -> bool:
	var body_size: Vector2 = _body_collision_size(enemy, enemy_hitbox_size)
	var start: Vector2 = enemy.global_position + Vector2(float(dir) * (body_size.x * 0.55 + 10.0), body_size.y * 0.45)
	var end: Vector2 = start + Vector2(0.0, maxf(72.0, body_size.y * 1.6))
	var params: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(start, end)
	params.collide_with_areas = false
	params.collide_with_bodies = true
	params.exclude = [enemy.get_rid()]
	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(params)
	return not hit.is_empty()

func _update_enemies(delta: float) -> void:
	var remove_list: Array[Dictionary] = []
	for e: Dictionary in enemies:
		var enemy: CharacterBody2D = e.get("node", null)
		if enemy == null or not is_instance_valid(enemy):
			remove_list.append(e)
			continue
		var stun: float = maxf(0.0, float(e.get("stun", 0.0)) - delta)
		e["stun"] = stun
		var dir: int = int(e.get("dir", 1))
		var origin: Vector2 = e.get("origin", enemy.position)
		var patrol: float = float(e.get("patrol", 78.0))
		if absf(enemy.position.x - origin.x) > patrol:
			dir *= -1
			e["dir"] = dir
		if enemy.is_on_floor() and not _has_ground_ahead(enemy, dir):
			dir *= -1
			e["dir"] = dir
		if stun <= 0.0:
			enemy.velocity.x = float(dir) * float(e.get("speed", 78.0))
		else:
			enemy.velocity.x = move_toward(enemy.velocity.x, 0.0, 650.0 * delta)
		enemy.velocity.y += gravity * delta
		enemy.move_and_slide()
		if enemy.is_on_wall() or (enemy.is_on_floor() and not _has_ground_ahead(enemy, dir)):
			dir *= -1
			e["dir"] = dir
		if enemy.position.y > 690.0 or absf(enemy.position.x - origin.x) > patrol + 35.0:
			enemy.position = origin
			enemy.velocity = Vector2.ZERO
			dir *= -1
			e["dir"] = dir
		if enemy.position.x < origin.x - patrol:
			enemy.position.x = origin.x - patrol
			dir = 1
			e["dir"] = dir
		elif enemy.position.x > origin.x + patrol:
			enemy.position.x = origin.x + patrol
			dir = -1
			e["dir"] = dir
		var sprite: Sprite2D = e.get("sprite", null)
		if sprite != null and is_instance_valid(sprite):
			sprite.flip_h = dir > 0
			sprite.rotation = sin(anim_time * 6.0 + enemy.position.x) * 0.05
		if enemy.global_position.distance_to(player.global_position) < 58.0:
			if player.velocity.y > 10.0 and player.global_position.y < enemy.global_position.y + 10.0:
				_kill_enemy(e)
				player.velocity.y = jump_velocity * 0.65
			else:
				_damage_player(1, Vector2(-float(dir) * 220.0, -260.0))
	for e2: Dictionary in remove_list:
		enemies.erase(e2)

func _kill_enemy(e: Dictionary) -> void:
	var enemy: CharacterBody2D = e.get("node", null)
	if enemy == null or not is_instance_valid(enemy):
		return
	score += int(gameplay.get("enemy_stomp_score", 50))
	_spawn_particle(enemy.global_position, Color("#ffccaa"), 12)
	_play_sfx("enemy")
	enemy.queue_free()
	enemies.erase(e)

func _update_boss(delta: float) -> void:
	if not boss_alive or boss_node == null or not is_instance_valid(boss_node):
		return
	boss_phase_time += delta
	var target_x: float = boss_origin.x + sin(boss_phase_time * 1.05) * 190.0
	boss_node.velocity.x = (target_x - boss_node.position.x) * 2.4
	boss_node.velocity.y = 0.0
	boss_node.move_and_slide()
	boss_node.position.x = clampf(boss_node.position.x, boss_origin.x - 220.0, boss_origin.x + 220.0)
	boss_node.position.y = boss_origin.y
	if boss_sprite != null:
		boss_sprite.rotation = sin(boss_phase_time * 3.0) * 0.055
		boss_sprite.modulate = Color.WHITE if int(boss_phase_time * 8.0) % 2 == 0 else Color(1.2, 0.95, 0.95, 1.0)
	if boss_node.global_position.distance_to(player.global_position) < 92.0:
		if player.velocity.y > 20.0 and player.global_position.y < boss_node.global_position.y - 12.0:
			_damage_boss(2)
			player.velocity.y = jump_velocity * 0.72
		else:
			var kb_dir: int = signi(int(player.global_position.x - boss_node.global_position.x))
			if kb_dir == 0:
				kb_dir = -facing
			_damage_player(1, Vector2(float(kb_dir) * 260.0, -300.0))
	if boss_phase_time > 1.25:
		boss_phase_time = 0.0
		_spawn_boss_hazard()

func _damage_boss(amount: int) -> void:
	if not boss_alive:
		return
	boss_health -= amount
	score += 35
	_spawn_particle(boss_node.global_position, Color("#ff77a8"), 16)
	_play_sfx("boss")
	if boss_health <= 0:
		boss_alive = false
		score += 600
		_spawn_particle(boss_node.global_position, Color("#ffe66d"), 34)
		boss_node.queue_free()
		_show_notice("Boss defeated. Exit is open.", 3.0)

func _spawn_boss_hazard() -> void:
	if boss_node == null:
		return
	var area: Area2D = Area2D.new()
	area.position = boss_node.position + Vector2(randf_range(-100, 100), 70)
	object_root.add_child(area)
	var shape: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = 14
	shape.shape = circle
	area.add_child(shape)
	var visual: ColorRect = ColorRect.new()
	visual.color = Color("#ff77a8")
	visual.size = Vector2(24, 24)
	visual.position = Vector2(-12, -12)
	area.add_child(visual)
	area.body_entered.connect(func(body: Node) -> void:
		if body == player:
			_damage_player(1, Vector2(-float(facing) * 180.0, -240.0))
			area.queue_free()
	)
	var tween: Tween = create_tween()
	tween.tween_property(area, "position:y", area.position.y + 360.0, 2.0)
	tween.tween_callback(area.queue_free)

func _update_collectibles(_delta: float) -> void:
	for item: Area2D in collectibles:
		if item != null and is_instance_valid(item):
			item.rotation += 0.035
			item.scale = Vector2.ONE * (1.0 + sin(anim_time * 4.0 + item.position.x) * 0.08)

func _collect_item(area: Area2D) -> void:
	if not is_instance_valid(area):
		return
	score += int(gameplay.get("collect_score", 25))
	level_collected += 1
	total_collected += 1
	_spawn_particle(area.global_position, Color("#ffec27"), 8)
	_play_sfx("collect")
	area.queue_free()
	if level_collected >= required_collectibles and not level_goal_open:
		level_goal_open = true
		_show_notice("Exit opened.", 2.0)

func _try_goal() -> void:
	if game_locked:
		return
	if current_level == 1 and boss_alive:
		_show_notice("Defeat the boss first.", 1.8)
		return
	if level_collected < required_collectibles:
		_show_notice("Collect " + str(required_collectibles - level_collected) + " more before the exit opens.", 1.8)
		return
	game_locked = true
	_play_sfx("win")
	if current_level == 0:
		_show_notice("Level complete.", 1.5)
		health = max_health
		await get_tree().create_timer(1.2).timeout
		_start_level_with_loading(1)
	else:
		game_finished.emit(true, score)
		_show_end_screen(true)

func _damage_player(amount: int, knockback: Vector2) -> void:
	if invincible_time > 0.0 or game_locked:
		return
	health -= maxi(1, amount)
	invincible_time = 1.15
	player.velocity = knockback
	_spawn_particle(player.global_position, Color("#ff5c57"), 12)
	_play_sfx("hurt")
	if health <= 0:
		lives -= 1
		if lives <= 0:
			_show_end_screen(false)
			game_finished.emit(false, score)
			return
		health = max_health
		_show_notice("Life lost. " + str(lives) + " left.", 1.2)
		player.position = checkpoint_position
		player.velocity = Vector2.ZERO
	else:
		_show_notice("Health: " + str(health) + "/" + str(max_health), 0.8)

func _show_end_screen(won: bool) -> void:
	game_locked = true
	paused = true
	var panel: PanelContainer = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -310
	panel.offset_top = -190
	panel.offset_right = 310
	panel.offset_bottom = 190
	ui_layer.add_child(panel)
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)
	box.add_child(_ui_label("You Win!" if won else "Game Over", 42))
	box.add_child(_ui_label("Score: " + str(score), 26))
	box.add_child(_ui_label("Art Bonus: " + str(int(gameplay.get("art_bonus_score", 0))), 20))
	var restart_button: Button = Button.new()
	restart_button.text = "Play Again"
	restart_button.custom_minimum_size = Vector2(260, 48)
	restart_button.pressed.connect(func() -> void: request_restart.emit())
	box.add_child(restart_button)
	var editor_button: Button = Button.new()
	editor_button.text = "Editor"
	editor_button.custom_minimum_size = Vector2(260, 48)
	editor_button.pressed.connect(func() -> void: request_editor.emit())
	box.add_child(editor_button)
	var menu_button: Button = Button.new()
	menu_button.text = "Main Menu"
	menu_button.custom_minimum_size = Vector2(260, 48)
	menu_button.pressed.connect(func() -> void: request_main_menu.emit())
	box.add_child(menu_button)

func _show_settings_page() -> void:
	if ui_layer == null:
		return
	if settings_panel != null and is_instance_valid(settings_panel):
		settings_panel.queue_free()
		settings_panel = null
		paused = false
		return
	paused = true
	settings_panel = PanelContainer.new()
	settings_panel.anchor_left = 0.5
	settings_panel.anchor_top = 0.5
	settings_panel.anchor_right = 0.5
	settings_panel.anchor_bottom = 0.5
	settings_panel.offset_left = -360
	settings_panel.offset_top = -255
	settings_panel.offset_right = 360
	settings_panel.offset_bottom = 255
	ui_layer.add_child(settings_panel)
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	settings_panel.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	box.add_child(_ui_label("Settings", 34))
	var sound_row: HBoxContainer = HBoxContainer.new()
	sound_row.add_theme_constant_override("separation", 12)
	box.add_child(sound_row)
	var music_check: CheckBox = CheckBox.new()
	music_check.text = "Music"
	music_check.button_pressed = bool(game_settings.get("music_enabled", true))
	music_check.add_theme_font_size_override("font_size", 18)
	sound_row.add_child(music_check)
	var sfx_check: CheckBox = CheckBox.new()
	sfx_check.text = "Sound FX"
	sfx_check.button_pressed = bool(game_settings.get("sfx_enabled", true))
	sfx_check.add_theme_font_size_override("font_size", 18)
	sound_row.add_child(sfx_check)
	box.add_child(_ui_label("Music Volume", 17))
	var music_slider: HSlider = HSlider.new()
	music_slider.min_value = 0.0
	music_slider.max_value = 1.0
	music_slider.step = 0.05
	music_slider.value = float(game_settings.get("music_volume", 0.45))
	box.add_child(music_slider)
	box.add_child(_ui_label("Sound FX Volume", 17))
	var sfx_slider: HSlider = HSlider.new()
	sfx_slider.min_value = 0.0
	sfx_slider.max_value = 1.0
	sfx_slider.step = 0.05
	sfx_slider.value = float(game_settings.get("sfx_volume", 0.70))
	box.add_child(sfx_slider)
	box.add_child(_ui_label("Camera Zoom", 17))
	var zoom_slider_game: HSlider = HSlider.new()
	zoom_slider_game.min_value = 1.70
	zoom_slider_game.max_value = 2.45
	zoom_slider_game.step = 0.05
	zoom_slider_game.value = float(game_settings.get("camera_zoom", 2.05))
	box.add_child(zoom_slider_game)
	bind_buttons.clear()
	box.add_child(_make_bind_row("Move Left", "left_key"))
	box.add_child(_make_bind_row("Move Right", "right_key"))
	box.add_child(_make_bind_row("Jump", "jump_key"))
	box.add_child(_make_bind_row("Attack", "attack_key"))
	box.add_child(_make_bind_row("Pause/Settings", "pause_key"))
	var bottom: HBoxContainer = HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	box.add_child(bottom)
	var apply_button: Button = Button.new()
	apply_button.text = "Apply"
	apply_button.custom_minimum_size = Vector2(180, 44)
	apply_button.pressed.connect(func() -> void:
		game_settings["music_enabled"] = music_check.button_pressed
		game_settings["sfx_enabled"] = sfx_check.button_pressed
		game_settings["music_volume"] = music_slider.value
		game_settings["sfx_volume"] = sfx_slider.value
		game_settings["camera_zoom"] = zoom_slider_game.value
		_save_game_settings()
		_apply_input_settings()
		if music_player != null:
			music_player.volume_db = linear_to_db(float(game_settings.get("music_volume", 0.45))) - 12.0
			if bool(game_settings.get("music_enabled", true)) and not music_player.playing:
				_start_music()
			elif not bool(game_settings.get("music_enabled", true)):
				music_player.stop()
		if camera != null:
			camera.zoom = Vector2.ONE * float(game_settings.get("camera_zoom", 2.05))
		_show_settings_page()
	)
	bottom.add_child(apply_button)
	var close_button: Button = Button.new()
	close_button.text = "Close"
	close_button.custom_minimum_size = Vector2(180, 44)
	close_button.pressed.connect(_show_settings_page)
	bottom.add_child(close_button)

func _make_bind_row(label_text: String, key_name: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label: Label = _ui_label(label_text, 17)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.custom_minimum_size = Vector2(220, 34)
	row.add_child(label)
	var button: Button = Button.new()
	button.text = OS.get_keycode_string(int(game_settings.get(key_name, KEY_NONE)))
	button.custom_minimum_size = Vector2(190, 34)
	button.pressed.connect(func() -> void:
		waiting_for_bind = key_name
		button.text = "Press a key..."
	)
	bind_buttons[key_name] = button
	row.add_child(button)
	return row

func _unhandled_input(event: InputEvent) -> void:
	if waiting_for_bind == "":
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo:
			game_settings[waiting_for_bind] = key_event.keycode
			if bind_buttons.has(waiting_for_bind):
				(bind_buttons[waiting_for_bind] as Button).text = OS.get_keycode_string(key_event.keycode)
			waiting_for_bind = ""
			_save_game_settings()
			_apply_input_settings()
			get_viewport().set_input_as_handled()

func _capture_rebind_input() -> void:
	for key: int in range(KEY_SPACE, KEY_BRACKETRIGHT + 1):
		if Input.is_key_pressed(key):
			game_settings[waiting_for_bind] = key
			if bind_buttons.has(waiting_for_bind):
				(bind_buttons[waiting_for_bind] as Button).text = OS.get_keycode_string(key)
			waiting_for_bind = ""
			_save_game_settings()
			_apply_input_settings()
			return
	for key2: int in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_SHIFT, KEY_CTRL, KEY_ESCAPE, KEY_ENTER, KEY_TAB]:
		if Input.is_key_pressed(key2):
			game_settings[waiting_for_bind] = key2
			if bind_buttons.has(waiting_for_bind):
				(bind_buttons[waiting_for_bind] as Button).text = OS.get_keycode_string(key2)
			waiting_for_bind = ""
			_save_game_settings()
			_apply_input_settings()
			return

func _get_move_axis() -> float:
	var axis: float = 0.0
	if Input.is_action_pressed("d2g_left") or Input.is_action_pressed("ui_left"):
		axis -= 1.0
	if Input.is_action_pressed("d2g_right") or Input.is_action_pressed("ui_right"):
		axis += 1.0
	return clampf(axis, -1.0, 1.0)

func _apply_input_settings() -> void:
	_set_key_action("d2g_left", int(game_settings.get("left_key", KEY_A)))
	_set_key_action("d2g_right", int(game_settings.get("right_key", KEY_D)))
	_set_key_action("d2g_jump", int(game_settings.get("jump_key", KEY_SPACE)))
	_set_key_action("d2g_attack", int(game_settings.get("attack_key", KEY_X)))
	_set_key_action("d2g_pause", int(game_settings.get("pause_key", KEY_ESCAPE)))

func _set_key_action(action_name: String, keycode: int) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	InputMap.action_erase_events(action_name)
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	InputMap.action_add_event(action_name, event)

func _load_game_settings() -> void:
	var data: Dictionary = _read_json(SETTINGS_PATH)
	if data.is_empty():
		return
	for key: Variant in data.keys():
		game_settings[key] = data[key]

func _save_game_settings() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://draw2game/"))
	var file: FileAccess = FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(game_settings, "\t"))
	file.close()

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return {}

func _ui_label(text: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label

func _update_camera() -> void:
	if camera == null:
		return
	camera.limit_bottom = 690

func _update_hud() -> void:
	if hud_label == null:
		return
	var boss_text: String = ""
	if current_level == 1 and boss_alive:
		boss_text = "   Boss: " + str(boss_health)
	hud_label.text = "Level " + str(current_level + 1) + "/2   Score: " + str(score) + "   Gems: " + str(level_collected) + "/" + str(required_collectibles) + "   Health: " + str(health) + "/" + str(max_health) + "   Lives: " + str(lives) + boss_text

func _show_notice(text: String, seconds: float) -> void:
	if notice_label == null:
		return
	notice_label.text = text
	var tween: Tween = create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(func() -> void:
		if notice_label != null:
			notice_label.text = ""
	)

func _spawn_particle(pos: Vector2, color: Color, count: int) -> void:
	for i: int in range(count):
		var rect: ColorRect = ColorRect.new()
		rect.color = color
		rect.size = Vector2(4, 4)
		rect.position = pos + Vector2(randf_range(-8, 8), randf_range(-8, 8))
		object_root.add_child(rect)
		particles.append({"node": rect, "vel": Vector2(randf_range(-80, 80), randf_range(-140, -30)), "life": randf_range(0.35, 0.75)})

func _update_particles(delta: float) -> void:
	var remove: Array[Dictionary] = []
	for p: Dictionary in particles:
		var node: ColorRect = p.get("node", null)
		if node == null or not is_instance_valid(node):
			remove.append(p)
			continue
		p["life"] = float(p.get("life", 0.0)) - delta
		p["vel"] = (p.get("vel", Vector2.ZERO) as Vector2) + Vector2(0, 280.0 * delta)
		node.position += (p["vel"] as Vector2) * delta
		node.modulate.a = clampf(float(p["life"]) * 2.0, 0.0, 1.0)
		if float(p["life"]) <= 0.0:
			node.queue_free()
			remove.append(p)
	for p2: Dictionary in remove:
		particles.erase(p2)

func _texture_from_asset_or_default(asset: Dictionary, fallback: Color, default_size: Vector2i) -> Texture2D:
	var image: Image = Image.new()
	if not asset.is_empty() and bool(asset.get("used", false)):
		image = _trim_transparent_image(_image_from_asset(asset))
	if image.is_empty():
		image = Image.create(maxi(1, default_size.x), maxi(1, default_size.y), false, Image.FORMAT_RGBA8)
		image.fill(Color(0, 0, 0, 0))
		for y: int in range(image.get_height()):
			for x: int in range(image.get_width()):
				if x == 0 or y == 0 or x == image.get_width() - 1 or y == image.get_height() - 1:
					image.set_pixel(x, y, fallback.darkened(0.25))
				else:
					image.set_pixel(x, y, fallback)
	return ImageTexture.create_from_image(image)

func _draw_asset_sprite(parent: Node, asset: Dictionary, target_size: Vector2, fallback: Color, offset: Vector2) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.centered = true
	sprite.position = offset

	var image: Image = Image.new()
	if not asset.is_empty() and bool(asset.get("used", false)):
		image = _trim_transparent_image(_image_from_asset(asset))

	if image.is_empty():
		image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
		image.fill(Color(0, 0, 0, 0))
		for y: int in range(16):
			for x: int in range(16):
				if x == 0 or y == 0 or x == 15 or y == 15:
					image.set_pixel(x, y, fallback.darkened(0.25))
				else:
					image.set_pixel(x, y, fallback)

	var texture: ImageTexture = ImageTexture.create_from_image(image)
	sprite.texture = texture

	var full_bounds: Rect2i = Rect2i(Vector2i.ZERO, Vector2i(image.get_width(), image.get_height()))
	sprite.set_meta("opaque_bounds", full_bounds)
	sprite.set_meta("texture_size", Vector2(image.get_width(), image.get_height()))

	var art_width: float = maxf(1.0, float(image.get_width()))
	var art_height: float = maxf(1.0, float(image.get_height()))
	var scale_amount: float = minf(target_size.x / art_width, target_size.y / art_height)
	scale_amount = clampf(scale_amount, 0.35, 10.0)
	sprite.scale = Vector2.ONE * scale_amount

	parent.add_child(sprite)
	return sprite

func _set_collision_from_sprite(shape: CollisionShape2D, sprite: Sprite2D, minimum_size: Vector2, shrink: float) -> void:
	if shape == null or sprite == null or sprite.texture == null:
		return
	var bounds: Rect2i = Rect2i(Vector2i.ZERO, Vector2i(sprite.texture.get_width(), sprite.texture.get_height()))
	if sprite.has_meta("opaque_bounds"):
		bounds = sprite.get_meta("opaque_bounds") as Rect2i
	var tex_size: Vector2 = Vector2(float(sprite.texture.get_width()), float(sprite.texture.get_height()))
	if sprite.has_meta("texture_size"):
		tex_size = sprite.get_meta("texture_size") as Vector2
	var scaled_size: Vector2 = Vector2(float(bounds.size.x) * absf(sprite.scale.x), float(bounds.size.y) * absf(sprite.scale.y)) * shrink
	scaled_size.x = maxf(scaled_size.x, minimum_size.x)
	scaled_size.y = maxf(scaled_size.y, minimum_size.y)
	var local_center_px: Vector2 = Vector2(float(bounds.position.x) + float(bounds.size.x) * 0.5, float(bounds.position.y) + float(bounds.size.y) * 0.5) - tex_size * 0.5
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = scaled_size
	shape.shape = rect
	shape.position = sprite.position + Vector2(local_center_px.x * sprite.scale.x, local_center_px.y * sprite.scale.y)

func _shape_size(shape: CollisionShape2D, fallback: Vector2) -> Vector2:
	if shape == null or shape.shape == null:
		return fallback
	if shape.shape is RectangleShape2D:
		return (shape.shape as RectangleShape2D).size
	if shape.shape is CapsuleShape2D:
		var cap: CapsuleShape2D = shape.shape as CapsuleShape2D
		return Vector2(cap.radius * 2.0, cap.height)
	if shape.shape is CircleShape2D:
		var circle: CircleShape2D = shape.shape as CircleShape2D
		return Vector2.ONE * circle.radius * 2.0
	return fallback

func _body_collision_size(body: Node, fallback: Vector2) -> Vector2:
	for child: Node in body.get_children():
		if child is CollisionShape2D:
			return _shape_size(child as CollisionShape2D, fallback)
	return fallback


func _opaque_bounds(image: Image) -> Rect2i:
	if image.is_empty():
		return Rect2i(Vector2i.ZERO, Vector2i.ZERO)
	var min_x: int = image.get_width()
	var min_y: int = image.get_height()
	var max_x: int = -1
	var max_y: int = -1
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			if image.get_pixel(x, y).a > 0.05:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	if max_x < min_x or max_y < min_y:
		return Rect2i(Vector2i.ZERO, Vector2i.ZERO)
	return Rect2i(Vector2i(min_x, min_y), Vector2i(max_x - min_x + 1, max_y - min_y + 1))

func _image_from_asset(asset: Dictionary) -> Image:
	var width: int = int(asset.get("width", 16))
	var height: int = int(asset.get("height", 16))
	if width <= 0 or height <= 0:
		return Image.new()
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var pixels: PackedStringArray = _as_strings(asset.get("pixels", []))
	for y: int in range(height):
		for x: int in range(width):
			var idx: int = y * width + x
			if idx < pixels.size():
				var value: String = pixels[idx]
				if value.length() == 6 or value.length() == 8:
					image.set_pixel(x, y, Color.html(value))
	return image

func _trim_transparent_image(image: Image) -> Image:
	if image.is_empty():
		return image
	var min_x: int = image.get_width()
	var min_y: int = image.get_height()
	var max_x: int = -1
	var max_y: int = -1
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			if image.get_pixel(x, y).a > 0.05:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	if max_x < min_x or max_y < min_y:
		return Image.new()
	var w: int = max_x - min_x + 1
	var h: int = max_y - min_y + 1
	var out: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	for yy: int in range(h):
		for xx: int in range(w):
			out.set_pixel(xx, yy, image.get_pixel(min_x + xx, min_y + yy))
	return out

func _as_strings(value: Variant) -> PackedStringArray:
	var output: PackedStringArray = []
	if value is PackedStringArray:
		return value
	if value is Array:
		for item: Variant in value:
			output.append(str(item))
	elif value is String:
		output.append(value)
	return output

func _html_color(value: String, fallback: Color) -> Color:
	if value.length() == 6 or value.length() == 8:
		return Color.html(value)
	return fallback

func _play_sfx(kind: String) -> void:
	if sfx_player == null or not bool(game_settings.get("sfx_enabled", true)):
		return
	sfx_player.volume_db = linear_to_db(float(game_settings.get("sfx_volume", 0.70)))
	var stream: AudioStreamGenerator = AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = 0.15
	sfx_player.stream = stream
	sfx_player.play()
	var playback: AudioStreamGeneratorPlayback = sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	var freq: float = 440.0
	var length: float = 0.10
	match kind:
		"jump":
			freq = 540.0
			length = 0.10
		"collect":
			freq = 880.0
			length = 0.12
		"hurt":
			freq = 160.0
			length = 0.18
		"enemy":
			freq = 300.0
			length = 0.12
		"boss":
			freq = 220.0
			length = 0.16
		"win":
			freq = 660.0
			length = 0.30
		"attack":
			freq = 720.0
			length = 0.07
	var frames: int = int(22050.0 * length)
	for i: int in range(frames):
		var t: float = float(i) / 22050.0
		var env: float = 1.0 - float(i) / float(frames)
		var sample: float = sin(TAU * freq * t) * 0.16 * env
		playback.push_frame(Vector2(sample, sample))

func _fill_music_buffer() -> void:
	if music_playback == null or not bool(game_settings.get("music_enabled", true)) or not bool(game_data.get("music_enabled", true)):
		return

	var frames_available: int = music_playback.get_frames_available()
	var progression: Array[PackedFloat32Array] = [
		PackedFloat32Array([220.00, 261.63, 329.63]),
		PackedFloat32Array([174.61, 220.00, 293.66]),
		PackedFloat32Array([196.00, 246.94, 329.63]),
		PackedFloat32Array([164.81, 220.00, 261.63])
	]

	for _i: int in range(frames_available):
		var measure: int = int(floor(music_time / 2.4)) % progression.size()
		var chord: PackedFloat32Array = progression[measure]
		var beat_phase: float = fmod(music_time, 0.6) / 0.6
		var envelope: float = exp(-3.2 * beat_phase)

		var pad: float = 0.0
		for frequency: float in chord:
			pad += sin(TAU * frequency * music_time) * 0.010

		var bass_frequency: float = chord[0] * 0.5
		var bass: float = sin(TAU * bass_frequency * music_time) * 0.018 * envelope

		var melody_index: int = int(floor(music_time / 0.6)) % chord.size()
		var melody_frequency: float = chord[melody_index] * 2.0
		var melody: float = sin(TAU * melody_frequency * music_time) * 0.009 * envelope

		var sample: float = clampf(pad + bass + melody, -0.12, 0.12)
		music_playback.push_frame(Vector2(sample, sample))
		music_time += 1.0 / 22050.0
