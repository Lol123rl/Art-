# Main.gd
class_name Draw2GameMain
extends Node2D

signal editor_opened
signal generation_requested(project_data: Dictionary)
signal game_started(game_data: Dictionary)

const TARGET_WINDOW_SIZE: Vector2i = Vector2i(1152, 648)
const DATA_DIR: String = "user://draw2game/"
const USERS_PATH: String = "user://draw2game/users.json"
const SESSION_PATH: String = "user://draw2game/session.json"
const GALLERY_PATH: String = "user://draw2game/gallery.json"
const PROJECTS_PATH: String = "user://draw2game/saved_projects.json"
const GAME_SETTINGS_PATH: String = "user://draw2game/game_settings.json"
const FULL_RESET_CODE: String = "248217"
const FRESH_START_MARKER_PATH: String = "user://draw2game/fresh_start_done_20260706.json"
const FRESH_START_THIS_BUILD_ONCE: bool = false

var art_node: Draw2GameArt
var ai_node: Draw2GameAI
var game_node: Draw2GameGame
var ui_layer: CanvasLayer

var main_menu_audio
var art_audio
var menu_audio_playback: AudioStreamGeneratorPlayback
var art_audio_playback: AudioStreamGeneratorPlayback
var menu_music_time: float = 0.0
var art_music_time: float = 0.0
var menu_music_active: bool = false
var art_music_active: bool = false

var current_project: Dictionary = {}
var current_game_data: Dictionary = {}
var current_play_owner: String = ""
var current_play_is_owner: bool = true
var current_gallery_entry_id: String = ""
var current_user: Dictionary = {}
var users_data: Dictionary = {"users": {}}
var gallery_data: Dictionary = {"games": []}
var projects_data: Dictionary = {"projects": []}
var game_settings: Dictionary = {
	"music_enabled": true,
	"sfx_enabled": true,
	"music_volume": 0.72,
	"sfx_volume": 0.70,
	"camera_zoom": 2.05,
	"left_key": KEY_A,
	"right_key": KEY_D,
	"jump_key": KEY_SPACE,
	"attack_key": KEY_X,
	"pause_key": KEY_ESCAPE
}
var waiting_for_menu_bind: String = ""
var menu_bind_buttons: Dictionary = {}
var full_reset_in_progress: bool = false

func _ready() -> void:
	set_process(true)
	_setup_window()
	_prepare_data_dir()
	_fresh_start_this_build_once()
	_load_gallery()
	_load_projects()
	_load_game_settings()
	_bind_nodes()
	_bind_audio_nodes()
	_create_ui_layer()
	current_user = {
		"username": "local",
		"display_name": "Player",
		"created_at": Time.get_unix_time_from_system(),
		"default_public": false
	}
	_show_main_menu()

func _setup_window() -> void:
	DisplayServer.window_set_size(TARGET_WINDOW_SIZE)
	DisplayServer.window_set_min_size(TARGET_WINDOW_SIZE)
	get_viewport().content_scale_size = TARGET_WINDOW_SIZE
	get_viewport().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_viewport().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

func _prepare_data_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))


func _fresh_start_this_build_once() -> void:
	if not FRESH_START_THIS_BUILD_ONCE:
		return
	if FileAccess.file_exists(FRESH_START_MARKER_PATH):
		return
	current_user = {}
	current_project = {}
	current_game_data = {}
	current_play_owner = ""
	current_play_is_owner = true
	current_gallery_entry_id = ""
	users_data = {"users": {}}
	gallery_data = {"games": []}
	projects_data = {"projects": []}
	game_settings = {
		"music_enabled": true,
		"sfx_enabled": true,
		"music_volume": 0.72,
		"sfx_volume": 0.70,
		"camera_zoom": 2.05,
		"left_key": KEY_A,
		"right_key": KEY_D,
		"jump_key": KEY_SPACE,
		"attack_key": KEY_X,
		"pause_key": KEY_ESCAPE
	}
	_delete_draw2game_data()
	_prepare_data_dir()
	_write_json(USERS_PATH, users_data)
	_write_json(GALLERY_PATH, gallery_data)
	_write_json(PROJECTS_PATH, projects_data)
	_write_json(GAME_SETTINGS_PATH, game_settings)
	_write_json(SESSION_PATH, {})
	_write_json(FRESH_START_MARKER_PATH, {"done": true, "time": Time.get_unix_time_from_system()})

func _bind_nodes() -> void:
	art_node = get_node_or_null("Art") as Draw2GameArt
	ai_node = get_node_or_null("AI") as Draw2GameAI
	game_node = get_node_or_null("Game") as Draw2GameGame
	
	if art_node != null:
		art_node.visible = false
		art_node.package_ready.connect(_on_art_package_ready)
		art_node.request_main_menu.connect(_show_main_menu)
		art_node.request_save.connect(_on_art_save_requested)
	
	if ai_node != null:
		ai_node.analysis_completed.connect(_on_ai_analysis_completed)
	
	if game_node != null:
		game_node.visible = false
		game_node.request_main_menu.connect(_show_main_menu)
		game_node.request_restart.connect(_restart_current_game)
		game_node.request_editor.connect(_open_editor_current_project)
		game_node.game_finished.connect(_on_game_finished)
		game_node.request_gallery_save.connect(_on_game_gallery_save)

func _bind_audio_nodes() -> void:
	main_menu_audio = get_node_or_null("MainMenu")
	art_audio = get_node_or_null("ArtSound")
	_prepare_music_player(main_menu_audio, "MainMenuGenerated")
	_prepare_music_player(art_audio, "ArtSoundGenerated")

func _prepare_music_player(player, fallback_name: String) -> void:
	if player == null:
		return
	player.name = player.name if player.name != "" else fallback_name
	player.volume_db = linear_to_db(float(current_user.get("menu_volume", 0.75))) if not current_user.is_empty() else -7.0
	if player.stream == null:
		var stream: AudioStreamGenerator = AudioStreamGenerator.new()
		stream.mix_rate = 22050.0
		stream.buffer_length = 0.55
		player.stream = stream
	if not player.finished.is_connected(_on_audio_finished.bind(player)):
		player.finished.connect(_on_audio_finished.bind(player))

func _on_audio_finished(player) -> void:
	if player == main_menu_audio and menu_music_active:
		player.play()
		menu_audio_playback = player.get_stream_playback() as AudioStreamGeneratorPlayback
	elif player == art_audio and art_music_active:
		player.play()
		art_audio_playback = player.get_stream_playback() as AudioStreamGeneratorPlayback

func _process(_delta: float) -> void:
	_fill_menu_music()
	_fill_art_music()

func _unhandled_input(event: InputEvent) -> void:
	if waiting_for_menu_bind == "":
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo:
			game_settings[waiting_for_menu_bind] = key_event.keycode
			if menu_bind_buttons.has(waiting_for_menu_bind):
				(menu_bind_buttons[waiting_for_menu_bind] as Button).text = OS.get_keycode_string(key_event.keycode)
			waiting_for_menu_bind = ""
			_save_game_settings()
			_apply_input_settings()
			get_viewport().set_input_as_handled()

func _play_menu_audio() -> void:
	menu_music_active = true
	art_music_active = false
	if art_audio != null:
		art_audio.stop()
		art_audio_playback = null
	if main_menu_audio != null:
		main_menu_audio.volume_db = linear_to_db(clampf(float(current_user.get("menu_volume", 0.75)), 0.01, 1.0)) - 4.0
		if not main_menu_audio.playing:
			main_menu_audio.play()
		menu_audio_playback = main_menu_audio.get_stream_playback() as AudioStreamGeneratorPlayback

func _play_art_audio() -> void:
	menu_music_active = false
	art_music_active = true
	if main_menu_audio != null:
		main_menu_audio.stop()
		menu_audio_playback = null
	if art_audio != null:
		art_audio.volume_db = linear_to_db(clampf(float(current_user.get("art_volume", 0.75)), 0.01, 1.0)) - 4.0
		if not art_audio.playing:
			art_audio.play()
		art_audio_playback = art_audio.get_stream_playback() as AudioStreamGeneratorPlayback

func _stop_app_audio() -> void:
	menu_music_active = false
	art_music_active = false
	if main_menu_audio != null:
		main_menu_audio.stop()
	if art_audio != null:
		art_audio.stop()
	menu_audio_playback = null
	art_audio_playback = null

func _fill_menu_music() -> void:
	if not menu_music_active or menu_audio_playback == null:
		return
	var frames_available: int = menu_audio_playback.get_frames_available()
	var notes: PackedFloat32Array = PackedFloat32Array([196.0, 246.94, 293.66, 392.0, 329.63, 293.66, 246.94, 220.0])
	for _i: int in range(frames_available):
		var beat: int = int(floor(menu_music_time * 1.2)) % notes.size()
		var freq: float = notes[beat]
		var bass: float = sin(TAU * freq * 0.5 * menu_music_time) * 0.055
		var pad: float = sin(TAU * freq * menu_music_time) * 0.035
		var sample: float = (bass + pad) * (0.72 + 0.28 * sin(TAU * 0.25 * menu_music_time))
		menu_audio_playback.push_frame(Vector2(sample, sample))
		menu_music_time += 1.0 / 22050.0

func _fill_art_music() -> void:
	if not art_music_active or art_audio_playback == null:
		return
	var frames_available: int = art_audio_playback.get_frames_available()
	var notes: PackedFloat32Array = PackedFloat32Array([261.63, 329.63, 392.0, 493.88, 523.25, 392.0, 329.63, 293.66])
	for _i: int in range(frames_available):
		var beat: int = int(floor(art_music_time * 1.45)) % notes.size()
		var freq: float = notes[beat]
		var tone: float = sin(TAU * freq * art_music_time) * 0.045
		var pad: float = sin(TAU * freq * 0.5 * art_music_time) * 0.045
		var shimmer: float = sin(TAU * freq * 2.0 * art_music_time) * 0.012
		var sample: float = (tone + pad + shimmer) * (0.70 + 0.30 * sin(TAU * 0.34 * art_music_time))
		art_audio_playback.push_frame(Vector2(sample, sample))
		art_music_time += 1.0 / 22050.0

func _create_ui_layer() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.name = "MainUILayer"
	ui_layer.layer = 50
	add_child(ui_layer)

func _clear_ui() -> void:
	if ui_layer == null:
		return
	for child: Node in ui_layer.get_children():
		child.queue_free()

func _hide_work_nodes() -> void:
	if art_node != null:
		art_node.close_editor()
	if game_node != null:
		game_node.close_game()

func _show_login_screen(message: String) -> void:
	_clear_ui()
	_hide_work_nodes()
	_play_menu_audio()
	var root: Control = _screen_root()
	_add_background(root)
	var center: CenterContainer = CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	root.add_child(center)
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 480)
	center.add_child(card)
	var margin: MarginContainer = _margin(32)
	card.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)
	box.add_child(_label("Draw2Game Login", 42, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(_label("Usernames are unique. No two players can use the same one.", 18, HORIZONTAL_ALIGNMENT_CENTER))
	var username_edit: LineEdit = _line_edit("", "Username")
	username_edit.max_length = 20
	box.add_child(username_edit)
	var password_edit: LineEdit = _line_edit("", "Password")
	password_edit.secret = true
	password_edit.max_length = 40
	box.add_child(password_edit)
	username_edit.text_changed.connect(func(text: String) -> void:
		_check_full_reset_code(text)
	)
	password_edit.text_changed.connect(func(text: String) -> void:
		_check_full_reset_code(text)
	)
	var status: Label = _label(message, 16, HORIZONTAL_ALIGNMENT_CENTER)
	status.add_theme_color_override("font_color", Color("#ffccaa") if message != "" else Color.WHITE)
	box.add_child(status)
	var create_button: Button = _button("Create Account", Vector2(300, 48))
	create_button.pressed.connect(func() -> void:
		_create_account(username_edit.text, password_edit.text)
	)
	box.add_child(create_button)
	var login_button: Button = _button("Log In", Vector2(300, 48))
	login_button.pressed.connect(func() -> void:
		_login(username_edit.text, password_edit.text)
	)
	box.add_child(login_button)

func _show_main_menu() -> void:
	_clear_ui()
	_hide_work_nodes()
	_play_menu_audio()
	var root: Control = _screen_root()
	_add_background(root)

	var center: CenterContainer = CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	root.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(620, 500)
	card.modulate.a = 0.0
	card.scale = Vector2(0.94, 0.94)
	center.add_child(card)

	var margin: MarginContainer = _margin(32)
	card.add_child(margin)

	var box: VBoxContainer = VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	margin.add_child(box)

	box.add_child(_label("Draw2Game", 58, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(_label("Create games. Keep working. Play what you made.", 20, HORIZONTAL_ALIGNMENT_CENTER))

	var line: ColorRect = ColorRect.new()
	line.color = Color("#29adff")
	line.custom_minimum_size = Vector2(1, 3)
	box.add_child(line)

	var create_button: Button = _button("Create", Vector2(360, 58))
	create_button.pressed.connect(_open_new_project)
	box.add_child(create_button)

	var games_button: Button = _button("My Games", Vector2(360, 58))
	games_button.pressed.connect(func() -> void:
		_show_games_page("mine")
	)
	box.add_child(games_button)

	var settings_button: Button = _button("Settings", Vector2(360, 58))
	settings_button.pressed.connect(_show_settings_menu)
	box.add_child(settings_button)

	var quit_button: Button = _button("Quit", Vector2(360, 58))
	quit_button.pressed.connect(func() -> void:
		_stop_app_audio()
		get_tree().quit()
	)
	box.add_child(quit_button)

	_animate_title_card(card)
	_add_screen_fade(root, 0.34)

func _show_settings_menu() -> void:
	_clear_ui()
	_hide_work_nodes()
	_play_menu_audio()
	_load_users()
	_load_game_settings()
	menu_bind_buttons.clear()
	waiting_for_menu_bind = ""
	var root: Control = _screen_root()
	_add_background(root)
	var panel: PanelContainer = PanelContainer.new()
	panel.anchor_left = 0.08
	panel.anchor_top = 0.05
	panel.anchor_right = 0.92
	panel.anchor_bottom = 0.95
	root.add_child(panel)
	var margin: MarginContainer = _margin(20)
	panel.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	box.add_child(top)
	var title: Label = _label("Settings", 40, HORIZONTAL_ALIGNMENT_LEFT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var back_button_top: Button = _button("Main Menu", Vector2(150, 40))
	back_button_top.pressed.connect(_show_main_menu)
	top.add_child(back_button_top)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var settings_box: VBoxContainer = VBoxContainer.new()
	settings_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_box.add_theme_constant_override("separation", 10)
	scroll.add_child(settings_box)
	settings_box.add_child(_label("Sound", 24, HORIZONTAL_ALIGNMENT_LEFT))
	var music_check: CheckBox = CheckBox.new()
	music_check.text = "Music enabled"
	music_check.button_pressed = bool(game_settings.get("music_enabled", true))
	music_check.add_theme_font_size_override("font_size", 18)
	settings_box.add_child(music_check)
	var sfx_check: CheckBox = CheckBox.new()
	sfx_check.text = "Sound effects enabled"
	sfx_check.button_pressed = bool(game_settings.get("sfx_enabled", true))
	sfx_check.add_theme_font_size_override("font_size", 18)
	settings_box.add_child(sfx_check)
	settings_box.add_child(_slider_row("Music Volume", "music_volume", 0.0, 1.0, 0.01))
	settings_box.add_child(_slider_row("Sound Effect Volume", "sfx_volume", 0.0, 1.0, 0.01))
	settings_box.add_child(_slider_row("Camera Zoom", "camera_zoom", 1.55, 2.65, 0.05))
	settings_box.add_child(_label("Key Binds", 24, HORIZONTAL_ALIGNMENT_LEFT))
	settings_box.add_child(_menu_bind_row("Move Left", "left_key"))
	settings_box.add_child(_menu_bind_row("Move Right", "right_key"))
	settings_box.add_child(_menu_bind_row("Jump", "jump_key"))
	settings_box.add_child(_menu_bind_row("Attack", "attack_key"))
	settings_box.add_child(_menu_bind_row("Pause", "pause_key"))
	var save_button: Button = _button("Save Settings", Vector2(320, 48))
	save_button.pressed.connect(func() -> void:
		current_user["menu_volume"] = float(game_settings.get("music_volume", 0.72))
		current_user["art_volume"] = float(game_settings.get("music_volume", 0.72))
		game_settings["music_enabled"] = music_check.button_pressed
		game_settings["sfx_enabled"] = sfx_check.button_pressed
		_update_current_user_record()
		_save_game_settings()
		_apply_input_settings()
		_show_main_menu()
	)
	settings_box.add_child(save_button)

func _show_gallery(mode: String) -> void:
	_show_games_page(mode)

func _show_games_page(mode: String) -> void:
	_clear_ui()
	_hide_work_nodes()
	_play_menu_audio()
	_load_gallery()
	_load_projects()
	_load_users()
	if mode != "art":
		mode = "mine"
	var root: Control = _screen_root()
	_add_background(root)
	var panel: PanelContainer = PanelContainer.new()
	panel.anchor_left = 0.045
	panel.anchor_top = 0.045
	panel.anchor_right = 0.955
	panel.anchor_bottom = 0.955
	root.add_child(panel)
	var margin: MarginContainer = _margin(18)
	panel.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	box.add_child(top)
	var title_text: String = "My Finished Games" if mode == "mine" else "Continue Working"
	var title: Label = _label(title_text, 36, HORIZONTAL_ALIGNMENT_LEFT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var games_button: Button = _button("Finished Games", Vector2(155, 40))
	games_button.pressed.connect(func() -> void: _show_games_page("mine"))
	top.add_child(games_button)
	var work_button: Button = _button("Continue Working", Vector2(180, 40))
	work_button.pressed.connect(func() -> void: _show_games_page("art"))
	top.add_child(work_button)
	var new_button: Button = _button("New Game", Vector2(125, 40))
	new_button.pressed.connect(_open_new_project)
	top.add_child(new_button)
	var back_button: Button = _button("Main Menu", Vector2(150, 40))
	back_button.pressed.connect(_show_main_menu)
	top.add_child(back_button)
	var search: LineEdit = _line_edit("", "Search your games")
	box.add_child(search)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	if mode == "art":
		_populate_saved_project_list_filtered(list, "")
		search.text_changed.connect(func(text: String) -> void:
			_populate_saved_project_list_filtered(list, text)
		)
	else:
		_populate_gallery_list(list, "mine", "")
		search.text_changed.connect(func(text: String) -> void:
			_populate_gallery_list(list, "mine", text)
		)

func _populate_gallery_list(list: VBoxContainer, mode: String, filter_text: String) -> void:
	for child: Node in list.get_children():
		child.queue_free()
	var games: Array = _gallery_entries("mine", filter_text)
	if games.is_empty():
		list.add_child(_label("No finished games yet. Beat a game and it will automatically appear here.", 22, HORIZONTAL_ALIGNMENT_CENTER))
		return
	for item: Variant in games:
		var entry: Dictionary = item
		list.add_child(_gallery_card(entry, "mine"))

func _gallery_entries(mode: String, filter_text: String) -> Array:
	var result: Array = []
	var username: String = "local"
	var lower_filter: String = filter_text.to_lower().strip_edges()
	var games: Array = gallery_data.get("games", [])
	for item: Variant in games:
		var entry: Dictionary = item
		var owner: String = str(entry.get("username", ""))
		if owner != username:
			continue
		var searchable: String = (str(entry.get("title", "")) + " " + owner).to_lower()
		if lower_filter != "" and not searchable.contains(lower_filter):
			continue
		result.push_front(entry)
	return result

func _start_gallery_game(entry: Dictionary) -> void:
	var owner: String = str(entry.get("username", ""))
	var viewer: String = "local"
	var owner_is_viewer: bool = owner == viewer
	current_play_owner = owner
	current_play_is_owner = owner_is_viewer
	current_gallery_entry_id = str(entry.get("id", ""))
	current_project = (entry.get("project", {}) as Dictionary).duplicate(true)
	current_game_data = (entry.get("game_data", {}) as Dictionary).duplicate(true)
	current_game_data["play_context"] = {
		"owner_username": owner,
		"viewer_username": viewer,
		"can_edit": owner_is_viewer,
		"can_open_settings": owner_is_viewer,
		"can_save_gallery": owner_is_viewer,
		"is_guest_play": not owner_is_viewer
	}
	_start_game(current_game_data)

func _followers_of_current_user() -> Array[String]:
	_load_users()
	var followers: Array[String] = []
	var username: String = "local"
	var users: Dictionary = users_data.get("users", {})
	for key: Variant in users.keys():
		var user: Dictionary = users[key]
		var other_name: String = str(user.get("username", ""))
		if other_name == username:
			continue
		var following: Array = user.get("following", [])
		if following.has(username):
			followers.append(other_name)
	followers.sort()
	return followers

func _populate_followers_list(list: VBoxContainer, filter_text: String) -> void:
	for child: Node in list.get_children():
		child.queue_free()
	_load_gallery()
	var followers: Array[String] = _followers_of_current_user()
	var lower_filter: String = filter_text.to_lower().strip_edges()
	var header: Label = _label("Followers: " + str(followers.size()), 28, HORIZONTAL_ALIGNMENT_LEFT)
	list.add_child(header)
	if followers.is_empty():
		list.add_child(_label("No followers yet. Public games help other players find you.", 20, HORIZONTAL_ALIGNMENT_CENTER))
		return
	var shown: bool = false
	for follower_name: String in followers:
		if lower_filter != "" and not follower_name.to_lower().contains(lower_filter):
			continue
		shown = true
		list.add_child(_follower_card(follower_name))
	if not shown:
		list.add_child(_label("No followers match that search.", 20, HORIZONTAL_ALIGNMENT_CENTER))

func _follower_card(follower_name: String) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	var margin: MarginContainer = _margin(12)
	card.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	box.add_child(top)
	var name_label: Label = _label(follower_name, 24, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	var count: int = _public_game_count_for_user(follower_name)
	top.add_child(_label("Public games: " + str(count), 16, HORIZONTAL_ALIGNMENT_RIGHT))
	var games: Array = _public_games_for_user(follower_name)
	if games.is_empty():
		box.add_child(_label("This follower has no public games yet.", 15, HORIZONTAL_ALIGNMENT_LEFT))
	else:
		for item: Variant in games:
			box.add_child(_small_public_game_row(item as Dictionary))
	return card

func _small_public_game_row(entry: Dictionary) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var title: Label = _label(str(entry.get("title", "Draw2Game")), 17, HORIZONTAL_ALIGNMENT_LEFT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	row.add_child(_label("Score: " + str(entry.get("score", 0)), 15, HORIZONTAL_ALIGNMENT_LEFT))
	var play_button: Button = _button("Play", Vector2(100, 36))
	play_button.pressed.connect(func() -> void:
		_start_gallery_game(entry)
	)
	row.add_child(play_button)
	return row

func _public_games_for_user(username: String) -> Array:
	var result: Array = []
	var games: Array = gallery_data.get("games", [])
	for item: Variant in games:
		var entry: Dictionary = item
		if str(entry.get("username", "")) == username and bool(entry.get("is_public", false)):
			result.push_front(entry)
	return result

func _public_game_count_for_user(username: String) -> int:
	return _public_games_for_user(username).size()

func _gallery_card(entry: Dictionary, mode: String) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	var margin: MarginContainer = _margin(12)
	card.add_child(margin)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)
	var thumb: Control = _make_player_thumbnail(entry.get("project", {}), Vector2(96, 76))
	row.add_child(thumb)
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var title_edit: LineEdit = LineEdit.new()
	title_edit.text = str(entry.get("title", "Draw2Game"))
	title_edit.custom_minimum_size = Vector2(250, 40)
	title_edit.add_theme_font_size_override("font_size", 20)
	title_edit.text_submitted.connect(func(new_text: String) -> void:
		_rename_gallery_game(str(entry.get("id", "")), new_text)
		_show_gallery("mine")
	)
	title_edit.focus_exited.connect(func() -> void:
		_rename_gallery_game(str(entry.get("id", "")), title_edit.text)
	)
	info.add_child(title_edit)
	info.add_child(_label("Score: " + str(entry.get("score", 0)) + "   Saved on this computer", 16, HORIZONTAL_ALIGNMENT_LEFT))
	info.add_child(_label("Change the title here, play again, edit art, or delete it.", 14, HORIZONTAL_ALIGNMENT_LEFT))
	var play_button: Button = _button("Play", Vector2(110, 42))
	play_button.pressed.connect(func() -> void:
		_start_gallery_game(entry)
	)
	row.add_child(play_button)
	var edit_button: Button = _button("Editor", Vector2(110, 42))
	edit_button.pressed.connect(func() -> void:
		current_project = (entry.get("project", {}) as Dictionary).duplicate(true)
		_open_editor_current_project()
	)
	row.add_child(edit_button)
	var delete_button: Button = _button("Delete", Vector2(110, 42))
	delete_button.pressed.connect(func() -> void:
		_confirm_delete_game_once(str(entry.get("id", "")), str(entry.get("title", "Draw2Game")))
	)
	row.add_child(delete_button)
	return card

func _on_art_save_requested(project_data: Dictionary) -> void:
	_save_editor_project(project_data)
	_update_games_that_use_project(project_data)

func _save_editor_project(project_data: Dictionary) -> void:
	if project_data.is_empty() :
		return
	_load_projects()
	var username: String = "local"
	var title: String = str(project_data.get("title", "Draw2Game Art")).strip_edges()
	if title == "":
		title = "Draw2Game Art"
	var projects: Array = projects_data.get("projects", [])
	var existing_id: String = str(project_data.get("project_id", ""))
	if existing_id == "":
		existing_id = _make_id("project")
	project_data["project_id"] = existing_id
	var saved: Dictionary = {
		"id": existing_id,
		"username": username,
		"title": title,
		"updated_at": Time.get_unix_time_from_system(),
		"project": project_data.duplicate(true),
		"player_thumbnail": _project_player_thumbnail_data(project_data)
	}
	var replaced: bool = false
	for i: int in range(projects.size()):
		var entry: Dictionary = projects[i]
		if str(entry.get("id", "")) == existing_id and str(entry.get("username", "")) == username:
			projects[i] = saved
			replaced = true
			break
	if not replaced:
		projects.append(saved)
	projects_data["projects"] = projects
	_write_json(PROJECTS_PATH, projects_data)
	current_project = project_data.duplicate(true)
	if not current_game_data.is_empty():
		_apply_project_art_to_game_data(current_game_data, current_project)


func _show_saved_projects() -> void:
	_clear_ui()
	_hide_work_nodes()
	_play_menu_audio()
	_load_projects()
	var root: Control = _screen_root()
	_add_background(root)
	var panel: PanelContainer = PanelContainer.new()
	panel.anchor_left = 0.07
	panel.anchor_top = 0.07
	panel.anchor_right = 0.93
	panel.anchor_bottom = 0.93
	root.add_child(panel)
	var margin: MarginContainer = _margin(18)
	panel.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	box.add_child(top)
	var title: Label = _label("Saved Art Projects", 36, HORIZONTAL_ALIGNMENT_LEFT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var new_button: Button = _button("New Art", Vector2(130, 40))
	new_button.pressed.connect(_open_new_project)
	top.add_child(new_button)
	var back_button: Button = _button("Main Menu", Vector2(150, 40))
	back_button.pressed.connect(_show_main_menu)
	top.add_child(back_button)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	_populate_saved_project_list(list)

func _populate_saved_project_list(list: VBoxContainer) -> void:
	for child: Node in list.get_children():
		child.queue_free()
	var projects: Array = projects_data.get("projects", [])
	var username: String = "local"
	var found: bool = false
	for i: int in range(projects.size() - 1, -1, -1):
		var entry: Dictionary = projects[i]
		if str(entry.get("username", "")) != username:
			continue
		found = true
		list.add_child(_project_card(entry))
	if not found:
		list.add_child(_label("No saved art yet. Open the editor and press SAVE ART.", 22, HORIZONTAL_ALIGNMENT_CENTER))

func _project_card(entry: Dictionary) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	var margin: MarginContainer = _margin(12)
	card.add_child(margin)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)
	row.add_child(_make_player_thumbnail(entry.get("project", {}), Vector2(96, 76)))
	var info: VBoxContainer = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	info.add_child(_label(str(entry.get("title", "Draw2Game Art")), 24, HORIZONTAL_ALIGNMENT_LEFT))
	info.add_child(_label("Saved art project. Open it, change drawings, then generate again.", 15, HORIZONTAL_ALIGNMENT_LEFT))
	var open_button: Button = _button("Open Editor", Vector2(150, 42))
	open_button.pressed.connect(func() -> void:
		current_project = (entry.get("project", {}) as Dictionary).duplicate(true)
		_open_editor_current_project()
	)
	row.add_child(open_button)
	var play_button: Button = _button("Generate", Vector2(120, 42))
	play_button.pressed.connect(func() -> void:
		current_project = (entry.get("project", {}) as Dictionary).duplicate(true)
		_on_art_package_ready(current_project)
	)
	row.add_child(play_button)
	return card

func _confirm_delete_game_once(game_id: String, title: String) -> void:
	_show_confirm_panel("Delete \"" + title + "\"?", "This is the first confirmation.", "Continue", func() -> void:
		_confirm_delete_game_twice(game_id, title)
	, func() -> void:
		_show_gallery("mine")
	)

func _confirm_delete_game_twice(game_id: String, title: String) -> void:
	_show_confirm_panel("Confirm delete again", "This permanently removes \"" + title + "\" from your gallery.", "DELETE GAME", func() -> void:
		_delete_gallery_game(game_id)
		_show_gallery("mine")
	, func() -> void:
		_show_gallery("mine")
	)

func _show_confirm_panel(title: String, message: String, yes_text: String, yes_action: Callable, no_action: Callable) -> void:
	_clear_ui()
	_play_menu_audio()
	var root: Control = _screen_root()
	_add_background(root)
	var center: CenterContainer = CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	root.add_child(center)
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(620, 340)
	center.add_child(card)
	var margin: MarginContainer = _margin(28)
	card.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)
	box.add_child(_label(title, 34, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(_label(message, 18, HORIZONTAL_ALIGNMENT_CENTER))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var no_button: Button = _button("Cancel", Vector2(220, 48))
	no_button.pressed.connect(no_action)
	row.add_child(no_button)
	var yes_button: Button = _button(yes_text, Vector2(220, 48))
	yes_button.pressed.connect(yes_action)
	row.add_child(yes_button)

func _delete_gallery_game(game_id: String) -> void:
	_load_gallery()
	var username: String = "local"
	var games: Array = gallery_data.get("games", [])
	for i: int in range(games.size() - 1, -1, -1):
		var entry: Dictionary = games[i]
		if str(entry.get("id", "")) == game_id and str(entry.get("username", "")) == username:
			games.remove_at(i)
			break
	gallery_data["games"] = games
	_write_json(GALLERY_PATH, gallery_data)

func _make_player_thumbnail(project_variant: Variant, size_value: Vector2) -> Control:
	var holder: PanelContainer = PanelContainer.new()
	holder.custom_minimum_size = size_value
	var center: CenterContainer = CenterContainer.new()
	holder.add_child(center)
	var texture: Texture2D = _player_thumbnail_texture(project_variant)
	if texture != null:
		var sprite: TextureRect = TextureRect.new()
		sprite.texture = texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprite.custom_minimum_size = size_value - Vector2(14, 14)
		center.add_child(sprite)
	else:
		var fallback: ColorRect = ColorRect.new()
		fallback.color = Color("#5b6ee1")
		fallback.custom_minimum_size = size_value - Vector2(14, 14)
		center.add_child(fallback)
	return holder

func _player_thumbnail_texture(project_variant: Variant) -> Texture2D:
	if not (project_variant is Dictionary):
		return null
	var project: Dictionary = project_variant
	var assets: Dictionary = project.get("assets", {})
	var player: Dictionary = assets.get("Player", {})
	if player.is_empty() or not player.has("pixels"):
		return null
	var width: int = int(player.get("width", 16))
	var height: int = int(player.get("height", 16))
	if width <= 0 or height <= 0:
		return null
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var pixels: PackedStringArray = PackedStringArray()
	var raw: Variant = player.get("pixels", [])
	if raw is PackedStringArray:
		pixels = raw
	elif raw is Array:
		for item: Variant in raw:
			pixels.append(str(item))
	for y: int in range(height):
		for x: int in range(width):
			var idx: int = y * width + x
			if idx < pixels.size():
				var text: String = pixels[idx]
				if text.length() == 6 or text.length() == 8:
					image.set_pixel(x, y, Color.html(text))
	return ImageTexture.create_from_image(image)

func _project_player_thumbnail_data(project: Dictionary) -> Dictionary:
	var assets: Dictionary = project.get("assets", {})
	var player: Dictionary = assets.get("Player", {})
	if player.is_empty():
		return {}
	return {
		"width": int(player.get("width", 16)),
		"height": int(player.get("height", 16)),
		"pixels": player.get("pixels", [])
	}

func _open_new_project() -> void:
	current_project = {}
	current_game_data = {}
	current_play_owner = "local"
	current_play_is_owner = true
	_clear_ui()
	_play_art_audio()
	if game_node != null:
		game_node.close_game()
	if art_node != null:
		art_node.open_editor({})
	editor_opened.emit()

func _open_editor_current_project() -> void:
	if not current_play_is_owner:
		_show_main_menu()
		return
	_clear_ui()
	_play_art_audio()
	if game_node != null:
		game_node.close_game()
	if art_node != null:
		art_node.open_editor(current_project)
	editor_opened.emit()

func _on_art_package_ready(project_data: Dictionary) -> void:
	if str(project_data.get("project_id", "")) == "":
		project_data["project_id"] = _make_id("project")
	current_project = project_data.duplicate(true)
	_save_editor_project(current_project)
	_show_generate_setup_screen(current_project)

func _flash_control_red(control: Control) -> void:
	if control == null:
		return
	var original_modulate: Color = control.modulate
	var tween: Tween = create_tween()
	tween.set_loops(4)
	tween.tween_property(control, "modulate", Color(1.0, 0.22, 0.22, 1.0), 0.10)
	tween.tween_property(control, "modulate", original_modulate, 0.10)

func _show_small_notice(message: String) -> void:
	var notice: Label = Label.new()
	notice.text = message
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size", 20)
	notice.add_theme_color_override("font_color", Color("#ffccaa"))
	notice.anchor_left = 0.5
	notice.anchor_top = 0.08
	notice.anchor_right = 0.5
	notice.anchor_bottom = 0.08
	notice.offset_left = -320
	notice.offset_top = 0
	notice.offset_right = 320
	notice.offset_bottom = 48
	if ui_layer != null:
		ui_layer.add_child(notice)
	var tween: Tween = create_tween()
	tween.tween_interval(1.5)
	tween.tween_property(notice, "modulate:a", 0.0, 0.25)
	tween.tween_callback(notice.queue_free)

func _show_generate_setup_screen(project_data: Dictionary) -> void:
	_clear_ui()
	_stop_app_audio()
	_play_menu_audio()

	var root: Control = _screen_root()
	_add_background(root)

	var panel: PanelContainer = PanelContainer.new()
	panel.anchor_left = 0.04
	panel.anchor_top = 0.04
	panel.anchor_right = 0.96
	panel.anchor_bottom = 0.96
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.97, 0.97)
	root.add_child(panel)

	var margin: MarginContainer = _margin(16)
	panel.add_child(margin)

	var main_box: VBoxContainer = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 8)
	margin.add_child(main_box)

	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	main_box.add_child(top)

	var title: Label = _label("Generate Setup", 36, HORIZONTAL_ALIGNMENT_LEFT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)

	var back_button: Button = _button("Back to Art", Vector2(150, 40))
	back_button.pressed.connect(func() -> void:
		_open_editor_current_project()
	)
	top.add_child(back_button)

	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	main_box.add_child(body)

	var left_panel: PanelContainer = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(300, 1)
	body.add_child(left_panel)
	var left_margin: MarginContainer = _margin(10)
	left_panel.add_child(left_margin)
	var left: VBoxContainer = VBoxContainer.new()
	left.add_theme_constant_override("separation", 7)
	left_margin.add_child(left)

	var middle_panel: PanelContainer = PanelContainer.new()
	middle_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(middle_panel)
	var middle_margin: MarginContainer = _margin(10)
	middle_panel.add_child(middle_margin)
	var middle: VBoxContainer = VBoxContainer.new()
	middle.add_theme_constant_override("separation", 7)
	middle_margin.add_child(middle)

	var right_panel: PanelContainer = PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(250, 1)
	body.add_child(right_panel)
	var right_margin: MarginContainer = _margin(10)
	right_panel.add_child(right_margin)
	var right: VBoxContainer = VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right_margin.add_child(right)

	left.add_child(_label("Required Art", 23, HORIZONTAL_ALIGNMENT_CENTER))
	var missing: PackedStringArray = _missing_required_art(project_data)
	var required: PackedStringArray = PackedStringArray(["Player", "Enemy", "Collectible", "Platform", "Goal", "Boss", "Checkpoint"])
	for category: String in required:
		var ok: bool = not missing.has(category)
		var line: Label = _label(("✓ " if ok else "✗ ") + category, 19, HORIZONTAL_ALIGNMENT_LEFT)
		line.add_theme_color_override("font_color", Color("#a7f070") if ok else Color("#ff77a8"))
		left.add_child(line)

	var coach_check: CheckBox = CheckBox.new()
	coach_check.text = "Show Art Coach"
	coach_check.button_pressed = false
	coach_check.add_theme_font_size_override("font_size", 16)
	left.add_child(coach_check)

	var coach_box: VBoxContainer = VBoxContainer.new()
	coach_box.visible = false
	coach_box.add_theme_constant_override("separation", 5)
	left.add_child(coach_box)
	coach_box.add_child(_label("Art Coach", 22, HORIZONTAL_ALIGNMENT_CENTER))
	var feedback: PackedStringArray = _art_feedback(project_data)
	for item: String in feedback:
		coach_box.add_child(_label("• " + item, 14, HORIZONTAL_ALIGNMENT_LEFT))

	coach_check.toggled.connect(func(value: bool) -> void:
		coach_box.visible = value
	)

	if missing.is_empty():
		left.add_child(_label("Ready to build. Art Coach is optional.", 15, HORIZONTAL_ALIGNMENT_CENTER))
	else:
		left.add_child(_label("Finish missing art before building.", 15, HORIZONTAL_ALIGNMENT_CENTER))

	middle.add_child(_label("Game Rules", 23, HORIZONTAL_ALIGNMENT_CENTER))

	middle.add_child(_label("Title", 16, HORIZONTAL_ALIGNMENT_LEFT))
	var title_edit: LineEdit = LineEdit.new()
	title_edit.text = str(project_data.get("title", ""))
	title_edit.placeholder_text = "Game title"
	title_edit.custom_minimum_size = Vector2(1, 38)
	title_edit.add_theme_font_size_override("font_size", 17)
	middle.add_child(title_edit)

	middle.add_child(_label("World Theme", 16, HORIZONTAL_ALIGNMENT_LEFT))
	var theme_edit_box: TextEdit = TextEdit.new()
	theme_edit_box.custom_minimum_size = Vector2(1, 64)
	theme_edit_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	theme_edit_box.placeholder_text = "Example: friendly robot factory, candy jungle, space castle"
	theme_edit_box.text = str(project_data.get("theme_prompt", ""))
	middle.add_child(theme_edit_box)

	var template_option: OptionButton = OptionButton.new()
	template_option.custom_minimum_size = Vector2(1, 38)
	for template_name: String in ["Easy Adventure", "Boss Battle", "Collect-a-thon", "Speed Run", "Puzzle Platformer"]:
		template_option.add_item(template_name)
	middle.add_child(_label("Game Type", 16, HORIZONTAL_ALIGNMENT_LEFT))
	middle.add_child(template_option)

	var difficulty_option: OptionButton = OptionButton.new()
	difficulty_option.custom_minimum_size = Vector2(1, 38)
	for d: String in ["Kid", "Normal", "Hard"]:
		difficulty_option.add_item(d)
	difficulty_option.select(1)
	middle.add_child(_label("Difficulty", 16, HORIZONTAL_ALIGNMENT_LEFT))
	middle.add_child(difficulty_option)

	middle.add_child(_label("Art Size", 16, HORIZONTAL_ALIGNMENT_LEFT))
	var size_row: HBoxContainer = HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 8)
	middle.add_child(size_row)
	var player_size: OptionButton = _size_option(["Tiny", "Normal", "Big"], 1)
	var boss_size: OptionButton = _size_option(["Normal", "Big", "Huge"], 1)
	size_row.add_child(_labeled_control("Player", player_size))
	size_row.add_child(_labeled_control("Boss", boss_size))

	var public_check: CheckBox = CheckBox.new()
	public_check.text = "Make game public after I beat it"
	public_check.button_pressed = bool(current_user.get("default_public", false))
	public_check.add_theme_font_size_override("font_size", 16)
	middle.add_child(public_check)

	var build_button: Button = _button("MAKE GAME", Vector2(1, 52))
	build_button.add_theme_font_size_override("font_size", 22)
	build_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_button.disabled = not missing.is_empty()
	build_button.pressed.connect(func() -> void:
		var prepared: Dictionary = project_data.duplicate(true)
		var new_title: String = title_edit.text.strip_edges()
		if new_title == "":
			title_edit.grab_focus()
			_flash_control_red(title_edit)
			_show_small_notice("Please give your game a title before making it.")
			return
		prepared["title"] = new_title
		prepared["theme_prompt"] = theme_edit_box.text.strip_edges()
		prepared["generation_setup"] = {
			"template": template_option.get_item_text(template_option.selected),
			"difficulty": difficulty_option.get_item_text(difficulty_option.selected),
			"player_size": player_size.get_item_text(player_size.selected),
			"boss_size": boss_size.get_item_text(boss_size.selected),
			"public": public_check.button_pressed
		}
		current_project = prepared.duplicate(true)
		_save_editor_project(current_project)
		generation_requested.emit(current_project)
		if ai_node != null:
			ai_node.analyze_project(current_project, {"generation_setup": prepared.get("generation_setup", {})})
	)
	middle.add_child(build_button)

	right.add_child(_label("Art Preview", 23, HORIZONTAL_ALIGNMENT_CENTER))
	var preview_scroll: ScrollContainer = ScrollContainer.new()
	preview_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(preview_scroll)
	var preview_box: VBoxContainer = VBoxContainer.new()
	preview_box.add_theme_constant_override("separation", 4)
	preview_scroll.add_child(preview_box)
	for preview_category: String in ["Player", "Enemy", "Collectible", "Platform", "Boss", "Goal", "Checkpoint"]:
		preview_box.add_child(_preview_row(project_data, preview_category))

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(panel, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _size_option(values: Array[String], selected_index: int) -> OptionButton:
	var option: OptionButton = OptionButton.new()
	option.custom_minimum_size = Vector2(120, 40)
	for value: String in values:
		option.add_item(value)
	option.select(selected_index)
	return option

func _labeled_control(label_text: String, control: Control) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_child(_label(label_text, 14, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(control)
	return box

func _missing_required_art(project_data: Dictionary) -> PackedStringArray:
	var missing: PackedStringArray = []
	var assets: Dictionary = project_data.get("assets", {})
	for category: String in ["Player", "Enemy", "Collectible", "Platform", "Goal", "Boss", "Checkpoint"]:
		var asset: Dictionary = assets.get(category, {})
		if asset.is_empty() or not bool(asset.get("used", false)) or not _asset_has_visible_pixels(asset):
			missing.append(category)
	return missing

func _asset_has_visible_pixels(asset: Dictionary) -> bool:
	var raw: Variant = asset.get("pixels", [])
	var pixels: PackedStringArray = PackedStringArray()
	if raw is PackedStringArray:
		pixels = raw
	elif raw is Array:
		for item: Variant in raw:
			pixels.append(str(item))
	for pixel: String in pixels:
		if pixel.length() == 8 and pixel.substr(6, 2).to_lower() != "00":
			return true
		if pixel.length() == 6 and pixel.to_lower() != "000000":
			return true
	return false

func _art_feedback(project_data: Dictionary) -> PackedStringArray:
	var notes: PackedStringArray = []
	var assets: Dictionary = project_data.get("assets", {})
	for category: String in ["Player", "Enemy", "Platform", "Boss"]:
		var asset: Dictionary = assets.get(category, {})
		var colors: PackedStringArray = _asset_colors(asset)
		if colors.size() <= 1:
			notes.append(category + ": add 2–3 colors so it reads better.")
		if _visible_pixel_count(asset) < 18:
			notes.append(category + ": make it a little bigger or clearer.")
	if notes.is_empty():
		notes.append("Good art set. Add outlines or highlights for extra polish.")
	while notes.size() > 5:
		notes.remove_at(notes.size() - 1)
	return notes

func _asset_colors(asset: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var raw: Variant = asset.get("dominant_colors", [])
	if raw is PackedStringArray:
		return raw
	if raw is Array:
		for item: Variant in raw:
			out.append(str(item))
	return out

func _visible_pixel_count(asset: Dictionary) -> int:
	var count: int = 0
	var raw: Variant = asset.get("pixels", [])
	var pixels: PackedStringArray = PackedStringArray()
	if raw is PackedStringArray:
		pixels = raw
	elif raw is Array:
		for item: Variant in raw:
			pixels.append(str(item))
	for pixel: String in pixels:
		if pixel.length() == 8 and pixel.substr(6, 2).to_lower() != "00":
			count += 1
		elif pixel.length() == 6 and pixel.to_lower() != "000000":
			count += 1
	return count

func _preview_row(project_data: Dictionary, category: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size = Vector2(220, 48)

	var preview: TextureRect = TextureRect.new()
	preview.custom_minimum_size = Vector2(42, 42)
	preview.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var tex: Texture2D = _asset_preview_texture(project_data, category)
	if tex != null:
		preview.texture = tex

	row.add_child(preview)

	var name_label: Label = _label(category, 16, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.custom_minimum_size = Vector2(150, 42)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.clip_text = true
	row.add_child(name_label)

	return row

func _asset_preview_texture(project_data: Dictionary, category: String) -> Texture2D:
	var assets: Dictionary = project_data.get("assets", {})
	var asset: Dictionary = assets.get(category, {})
	if asset.is_empty():
		return null
	var width: int = int(asset.get("width", 16))
	var height: int = int(asset.get("height", 16))
	if width <= 0 or height <= 0:
		return null
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var raw: Variant = asset.get("pixels", [])
	var pixels: PackedStringArray = PackedStringArray()
	if raw is PackedStringArray:
		pixels = raw
	elif raw is Array:
		for item: Variant in raw:
			pixels.append(str(item))
	for y: int in range(height):
		for x: int in range(width):
			var idx: int = y * width + x
			if idx < pixels.size():
				var text: String = pixels[idx]
				if text.length() == 6 or text.length() == 8:
					image.set_pixel(x, y, Color.html(text))
	return ImageTexture.create_from_image(image)

func _on_ai_analysis_completed(game_data: Dictionary) -> void:
	current_play_owner = "local"
	current_play_is_owner = true
	current_gallery_entry_id = ""
	current_game_data = game_data.duplicate(true)
	current_game_data["default_public"] = bool(current_user.get("default_public", false))
	current_game_data["play_context"] = {
		"owner_username": current_play_owner,
		"viewer_username": "local",
		"can_edit": true,
		"can_open_settings": true,
		"can_save_gallery": true,
		"is_guest_play": false
	}
	_start_game(current_game_data)

func _start_game(game_data: Dictionary) -> void:
	_clear_ui()
	_stop_app_audio()
	if art_node != null:
		art_node.close_editor()
	if game_node != null:
		game_node.visible = true
		game_node.set_process(true)
		game_node.set_physics_process(true)
		game_node.build_game(game_data, {})
	game_started.emit(game_data)

func _restart_current_game() -> void:
	if not current_game_data.is_empty():
		_start_game(current_game_data)

func _on_game_finished(won: bool, final_score: int) -> void:
	if won and current_play_is_owner:
		_auto_save_completed_game(final_score)

func _auto_save_completed_game(final_score: int) -> void:
	if current_game_data.is_empty() or current_project.is_empty() :
		return
	var title: String = str(current_game_data.get("title", "Draw2Game Quest")).strip_edges()
	if title == "":
		title = "Draw2Game Quest"
	_save_completed_game(title, bool(current_game_data.get("default_public", false)), final_score)

func _rename_gallery_game(game_id: String, new_title: String) -> void:
	var title: String = new_title.strip_edges()
	if title == "":
		title = "Draw2Game Quest"
	_load_gallery()
	var games: Array = gallery_data.get("games", [])
	for i: int in range(games.size()):
		var entry: Dictionary = games[i]
		if str(entry.get("id", "")) == game_id and str(entry.get("username", "")) == "local":
			entry["title"] = title
			var saved_game_data: Dictionary = entry.get("game_data", {})
			saved_game_data["title"] = title
			entry["game_data"] = saved_game_data
			games[i] = entry
			break
	gallery_data["games"] = games
	_write_json(GALLERY_PATH, gallery_data)

func _on_game_gallery_save(title: String, is_public: bool, score: int) -> void:
	_save_completed_game(title, is_public, score)

func _save_completed_game(title: String, is_public: bool, score: int) -> void:
	if current_game_data.is_empty()  or not current_play_is_owner:
		return
	_load_gallery()
	var games: Array = gallery_data.get("games", [])
	var fixed_title: String = title.strip_edges()
	if fixed_title == "":
		fixed_title = "Draw2Game Quest"
	current_game_data["title"] = fixed_title
	var username: String = "local"
	var entry_id: String = current_gallery_entry_id
	var updated_existing: bool = false
	if entry_id != "":
		for i: int in range(games.size()):
			var existing: Dictionary = games[i]
			if str(existing.get("id", "")) == entry_id and str(existing.get("username", "")) == username:
				existing["title"] = fixed_title
				existing["score"] = maxi(int(existing.get("score", 0)), score)
				existing["project"] = current_project.duplicate(true)
				existing["game_data"] = current_game_data.duplicate(true)
				existing["player_thumbnail"] = _project_player_thumbnail_data(current_project)
				existing["last_completed_at"] = Time.get_unix_time_from_system()
				games[i] = existing
				updated_existing = true
				break
	if not updated_existing:
		entry_id = _make_id("gallery")
		current_gallery_entry_id = entry_id
		games.append({
			"id": entry_id,
			"project_id": str(current_project.get("project_id", "")),
			"username": username,
			"title": fixed_title,
			"score": score,
			"is_public": is_public,
			"completed_at": Time.get_unix_time_from_system(),
			"last_completed_at": Time.get_unix_time_from_system(),
			"project": current_project.duplicate(true),
			"game_data": current_game_data.duplicate(true),
			"player_thumbnail": _project_player_thumbnail_data(current_project)
		})
	gallery_data["games"] = games
	_write_json(GALLERY_PATH, gallery_data)

func _toggle_gallery_privacy(game_id: String) -> void:
	_load_gallery()
	var games: Array = gallery_data.get("games", [])
	for i: int in range(games.size()):
		var entry: Dictionary = games[i]
		if str(entry.get("id", "")) == game_id and str(entry.get("username", "")) == "local":
			entry["is_public"] = not bool(entry.get("is_public", false))
			games[i] = entry
			break
	gallery_data["games"] = games
	_write_json(GALLERY_PATH, gallery_data)

func _toggle_follow(username: String) -> void:
	if username == "" or username == "local":
		return
	var following: Array = current_user.get("following", [])
	if following.has(username):
		following.erase(username)
	else:
		following.append(username)
	current_user["following"] = following
	_update_current_user_record()

func _is_following(username: String) -> bool:
	var following: Array = current_user.get("following", [])
	return following.has(username)

func _create_account(username_raw: String, password_raw: String) -> void:
	var username: String = _clean_username(username_raw)
	var password: String = password_raw.strip_edges()
	if username.length() < 2:
		_show_login_screen("Username needs at least 2 letters.")
		return
	if password.length() < 3:
		_show_login_screen("Password needs at least 3 characters.")
		return
	_load_users()
	var users: Dictionary = users_data.get("users", {})
	var key: String = username.to_lower()
	if users.has(key):
		_show_login_screen("That username already exists. Pick another one.")
		return
	users[key] = {
		"username": username,
		"password_hash": password.sha256_text(),
		"created_at": Time.get_unix_time_from_system(),
		"following": [],
		"default_public": false,
		"menu_volume": 0.75,
		"art_volume": 0.75
	}
	users_data["users"] = users
	_write_json(USERS_PATH, users_data)
	current_user = users[key]
	_write_json(SESSION_PATH, {"username": username})
	_show_main_menu()

func _login(username_raw: String, password_raw: String) -> void:
	var username: String = _clean_username(username_raw)
	var password: String = password_raw.strip_edges()
	_load_users()
	var users: Dictionary = users_data.get("users", {})
	var key: String = username.to_lower()
	if not users.has(key):
		_show_login_screen("No account with that username.")
		return
	var user: Dictionary = users[key]
	if str(user.get("password_hash", "")) != password.sha256_text():
		_show_login_screen("Wrong password.")
		return
	current_user = _normalize_user(user)
	_write_json(SESSION_PATH, {"username": str(current_user.get("username", username))})
	_update_current_user_record()
	_show_main_menu()

func _check_full_reset_code(text: String) -> void:
	if full_reset_in_progress:
		return
	if text.strip_edges() == FULL_RESET_CODE:
		_full_factory_reset()

func _full_factory_reset() -> void:
	full_reset_in_progress = true
	current_user = {}
	current_project = {}
	current_game_data = {}
	current_play_owner = ""
	current_play_is_owner = true
	users_data = {"users": {}}
	gallery_data = {"games": []}
	projects_data = {"projects": []}
	game_settings = {
		"music_enabled": true,
		"sfx_enabled": true,
		"music_volume": 0.72,
		"sfx_volume": 0.70,
		"camera_zoom": 2.05,
		"left_key": KEY_A,
		"right_key": KEY_D,
		"jump_key": KEY_SPACE,
		"attack_key": KEY_X,
		"pause_key": KEY_ESCAPE
	}
	_stop_app_audio()
	_hide_work_nodes()
	_delete_draw2game_data()
	_prepare_data_dir()
	_write_json(USERS_PATH, users_data)
	_write_json(GALLERY_PATH, gallery_data)
	_write_json(PROJECTS_PATH, projects_data)
	_write_json(GAME_SETTINGS_PATH, game_settings)
	_write_json(SESSION_PATH, {})
	full_reset_in_progress = false
	_show_login_screen("All accounts, saved art, and saved games were deleted.")

func _delete_draw2game_data() -> void:
	var absolute_path: String = ProjectSettings.globalize_path(DATA_DIR)
	_delete_directory_contents_absolute(absolute_path)

func _delete_directory_contents_absolute(absolute_path: String) -> void:
	var dir: DirAccess = DirAccess.open(absolute_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while file_name != "":
		if file_name != "." and file_name != "..":
			var child_path: String = absolute_path.path_join(file_name)
			if dir.current_is_dir():
				_delete_directory_contents_absolute(child_path)
				DirAccess.remove_absolute(child_path)
			else:
				DirAccess.remove_absolute(child_path)
		file_name = dir.get_next()
	dir.list_dir_end()

func _logout() -> void:
	_stop_app_audio()
	get_tree().quit()

func _load_session() -> void:
	current_user = {"username": "local", "display_name": "Player", "default_public": false}

func _load_users() -> void:
	var data: Dictionary = _read_json(USERS_PATH)
	if data.is_empty():
		users_data = {"users": {}}
	else:
		users_data = data
	if not users_data.has("users"):
		users_data["users"] = {}

func _load_gallery() -> void:
	var data: Dictionary = _read_json(GALLERY_PATH)
	if data.is_empty():
		gallery_data = {"games": []}
	else:
		gallery_data = data
	if not gallery_data.has("games"):
		gallery_data["games"] = []

func _load_projects() -> void:
	var data: Dictionary = _read_json(PROJECTS_PATH)
	if data.is_empty():
		projects_data = {"projects": []}
	else:
		projects_data = data
	if not projects_data.has("projects"):
		projects_data["projects"] = []

func _update_current_user_record() -> void:
	if current_user.is_empty():
		return
	_load_users()
	var users: Dictionary = users_data.get("users", {})
	var key: String = "local".to_lower()
	if key == "":
		return
	users[key] = _normalize_user(current_user)
	users_data["users"] = users
	_write_json(USERS_PATH, users_data)

func _normalize_user(user: Dictionary) -> Dictionary:
	var fixed: Dictionary = user.duplicate(true)
	if not fixed.has("following"):
		fixed["following"] = []
	if not fixed.has("default_public"):
		fixed["default_public"] = false
	if not fixed.has("menu_volume"):
		fixed["menu_volume"] = 0.75
	if not fixed.has("art_volume"):
		fixed["art_volume"] = 0.75
	return fixed

func _clean_username(value: String) -> String:
	var raw: String = value.strip_edges()
	var output: String = ""
	var allowed: String = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"
	for i: int in range(raw.length()):
		var c: String = raw.substr(i, 1)
		if allowed.contains(c):
			output += c
	return output

func _thumb_color(entry: Dictionary) -> Color:
	var data: Dictionary = entry.get("game_data", {})
	var theme: Dictionary = data.get("theme", {})
	var bg: Dictionary = theme.get("background", {})
	var color_text: String = str(bg.get("middle", "5b6ee1"))
	if color_text.length() == 6 or color_text.length() == 8:
		return Color.html(color_text)
	return Color("#5b6ee1")

func _slider_row(label_text: String, key_name: String, min_value: float, max_value: float, step_value: float) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var value_label: Label = _label(label_text + ": " + str(snappedf(float(game_settings.get(key_name, min_value)), 0.01)), 17, HORIZONTAL_ALIGNMENT_LEFT)
	box.add_child(value_label)
	var slider: HSlider = HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step_value
	slider.value = float(game_settings.get(key_name, min_value))
	slider.custom_minimum_size = Vector2(520, 30)
	slider.value_changed.connect(func(value: float) -> void:
		game_settings[key_name] = value
		value_label.text = label_text + ": " + str(snappedf(value, 0.01))
	)
	box.add_child(slider)
	return box

func _menu_bind_row(label_text: String, key_name: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label: Label = _label(label_text, 18, HORIZONTAL_ALIGNMENT_LEFT)
	label.custom_minimum_size = Vector2(220, 40)
	row.add_child(label)
	var button: Button = _button(OS.get_keycode_string(int(game_settings.get(key_name, KEY_NONE))), Vector2(220, 40))
	button.pressed.connect(func() -> void:
		waiting_for_menu_bind = key_name
		button.text = "Press a key..."
	)
	row.add_child(button)
	menu_bind_buttons[key_name] = button
	return row

func _load_game_settings() -> void:
	var data: Dictionary = _read_json(GAME_SETTINGS_PATH)
	if not data.is_empty():
		for key: Variant in data.keys():
			game_settings[key] = data[key]
	_apply_input_settings()

func _save_game_settings() -> void:
	_write_json(GAME_SETTINGS_PATH, game_settings)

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
	if keycode == KEY_NONE:
		return
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	InputMap.action_add_event(action_name, event)

func _populate_saved_project_list_filtered(list: VBoxContainer, filter_text: String) -> void:
	for child: Node in list.get_children():
		child.queue_free()
	var projects: Array = projects_data.get("projects", [])
	var username: String = "local"
	var lower_filter: String = filter_text.to_lower().strip_edges()
	var found: bool = false
	for i: int in range(projects.size() - 1, -1, -1):
		var entry: Dictionary = projects[i]
		if str(entry.get("username", "")) != username:
			continue
		var title_text: String = str(entry.get("title", "")).to_lower()
		if lower_filter != "" and not title_text.contains(lower_filter):
			continue
		found = true
		list.add_child(_project_card(entry))
	if not found:
		list.add_child(_label("No saved art yet. Open New Game and press Save.", 22, HORIZONTAL_ALIGNMENT_CENTER))

func _update_games_that_use_project(project_data: Dictionary) -> void:
	if project_data.is_empty() :
		return
	_load_gallery()
	var username: String = "local"
	var project_id: String = str(project_data.get("project_id", ""))
	if project_id == "":
		return
	var new_title: String = str(project_data.get("title", "Draw2Game Quest")).strip_edges()
	if new_title == "":
		new_title = "Draw2Game Quest"
	var games: Array = gallery_data.get("games", [])
	var changed: bool = false
	for i: int in range(games.size()):
		var entry: Dictionary = games[i]
		if str(entry.get("username", "")) != username:
			continue
		var entry_project: Dictionary = entry.get("project", {})
		if str(entry.get("project_id", "")) != project_id and str(entry_project.get("project_id", "")) != project_id:
			continue
		entry["title"] = new_title
		entry["project"] = project_data.duplicate(true)
		entry["project_id"] = project_id
		entry["player_thumbnail"] = _project_player_thumbnail_data(project_data)
		entry["updated_from_art_at"] = Time.get_unix_time_from_system()
		var gd: Dictionary = entry.get("game_data", {})
		_apply_project_art_to_game_data(gd, project_data)
		entry["game_data"] = gd
		games[i] = entry
		changed = true
		if str(entry.get("id", "")) == current_gallery_entry_id:
			current_game_data = gd.duplicate(true)
	if changed:
		gallery_data["games"] = games
		_write_json(GALLERY_PATH, gallery_data)

func _apply_project_art_to_game_data(target_game_data: Dictionary, project_data: Dictionary) -> void:
	var project_assets: Dictionary = project_data.get("assets", {})
	if not target_game_data.has("assets"):
		target_game_data["assets"] = {}
	var game_assets: Dictionary = target_game_data.get("assets", {})
	for category: String in ["Player", "Enemy", "Collectible", "Platform", "Goal", "Boss", "Checkpoint"]:
		if project_assets.has(category):
			game_assets[category] = (project_assets[category] as Dictionary).duplicate(true)
	var new_title: String = str(project_data.get("title", target_game_data.get("title", "Draw2Game Quest"))).strip_edges()
	if new_title == "":
		new_title = "Draw2Game Quest"
	target_game_data["assets"] = game_assets
	target_game_data["title"] = new_title
	target_game_data["project_title"] = new_title
	target_game_data["source_project"] = project_data.duplicate(true)
	target_game_data["project_id"] = str(project_data.get("project_id", target_game_data.get("project_id", "")))

func _screen_root() -> Control:
	var root: Control = Control.new()
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	ui_layer.add_child(root)
	return root

func _add_background(root: Control) -> void:
	var bg: ColorRect = ColorRect.new()
	bg.color = Color("#0e1628")
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	root.add_child(bg)
	for i: int in range(42):
		var shape: ColorRect = ColorRect.new()
		var alpha: float = 0.10 + float(i % 5) * 0.035
		shape.color = Color(0.4 + float(i % 3) * 0.12, 0.65, 1.0, alpha)
		shape.size = Vector2(34 + i % 5 * 9, 6 + i % 3 * 4)
		shape.position = Vector2(float((i * 173) % 1200) - 40.0, float((i * 91) % 680) - 20.0)
		root.add_child(shape)
		var tween: Tween = create_tween()
		tween.set_loops()
		tween.tween_property(shape, "position:x", shape.position.x + 18.0, 2.4 + float(i % 5) * 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(shape, "position:x", shape.position.x, 2.4 + float(i % 5) * 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _animate_title_card(card: Control) -> void:
	if card == null:
		return
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(card, "modulate:a", 1.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _add_screen_fade(parent: Control, duration: float) -> void:
	var fade: ColorRect = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.anchor_right = 1.0
	fade.anchor_bottom = 1.0
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(fade)
	parent.move_child(fade, parent.get_child_count() - 1)
	var tween: Tween = create_tween()
	tween.tween_property(fade, "color:a", 0.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		if is_instance_valid(fade):
			fade.queue_free()
	)

func _margin(size_value: int) -> MarginContainer:
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", size_value)
	margin.add_theme_constant_override("margin_top", size_value)
	margin.add_theme_constant_override("margin_right", size_value)
	margin.add_theme_constant_override("margin_bottom", size_value)
	return margin

func _label(text: String, font_size: int, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	return label

func _button(text: String, size_value: Vector2) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = size_value
	button.add_theme_font_size_override("font_size", 18)
	return button

func _line_edit(text: String, placeholder: String) -> LineEdit:
	var edit: LineEdit = LineEdit.new()
	edit.text = text
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = Vector2(300, 44)
	edit.add_theme_font_size_override("font_size", 18)
	return edit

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

func _write_json(path: String, data: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true

func _make_id(prefix: String) -> String:
	return prefix + "_" + str(Time.get_unix_time_from_system()) + "_" + str(randi() % 1000000)
	
