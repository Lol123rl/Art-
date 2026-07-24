# Art.gd
class_name Draw2GameArt
extends Node2D

signal package_ready(project_data: Dictionary)
signal destructive_choice_made(accepted: bool)
signal request_main_menu
signal request_save(project_data: Dictionary)

const TARGET_WINDOW_SIZE: Vector2 = Vector2(1152, 648)
const BASE_CATEGORIES: PackedStringArray = ["Player", "Enemy", "Collectible", "Platform", "Goal", "Boss", "Checkpoint"]
const WALK_FRAME_CATEGORIES: PackedStringArray = ["Player Walk 1", "Player Walk 2", "Player Walk 3", "Player Walk 4", "Player Walk 5"]
const CATEGORIES: PackedStringArray = ["Player", "Enemy", "Collectible", "Platform", "Goal", "Boss", "Checkpoint", "Player Walk 1", "Player Walk 2", "Player Walk 3", "Player Walk 4", "Player Walk 5"]
const REQUIRED_CATEGORIES: PackedStringArray = ["Player", "Enemy", "Collectible", "Platform", "Goal", "Boss", "Checkpoint"]
const CANVAS_SIZES: PackedInt32Array = [16, 32, 64]
const DEFAULT_CATEGORY: String = "Player"

const AREA_NAMES: PackedStringArray = [
	"Forest", "Mountains", "Castle", "Space", "Robot Factory",
	"Ice World", "Volcano", "Beach", "City", "Underwater"
]
const AREA_PROMPTS: PackedStringArray = [
	"forest", "mountain", "castle", "space", "robot",
	"ice", "volcano", "beach", "city", "underwater"
]

enum ToolMode { PENCIL, BRUSH, ERASER, FILL, PICKER, LINE, CIRCLE, SELECT }

var ui_layer: CanvasLayer
var root: Control
var canvas_area: Control
var canvas_back: PanelContainer
var canvas_texture_rect: TextureRect
var palette_grid: GridContainer
var category_option: OptionButton
var canvas_size_option: OptionButton
var tool_option: OptionButton
var brush_size_slider: HSlider
var zoom_slider: HSlider
var grid_check: CheckBox
var name_edit: LineEdit
var description_edit: TextEdit
var color_preview: ColorRect
var color_picker: ColorPicker
var project_title_edit: LineEdit
var theme_edit: TextEdit
var area_option: OptionButton
var status_label: Label
var asset_list: ItemList
var music_player: AudioStreamPlayer
var music_playback: AudioStreamGeneratorPlayback
var generate_button: Button
var music_button: Button
var brush_size_box: HBoxContainer
var tool_buttons: Dictionary = {}
var generate_flash_time: float = 0.0
var ctrl_z_down: bool = false

var canvas_size: int = 32
var zoom: int = 13
var current_tool: ToolMode = ToolMode.PENCIL
var brush_size: int = 1
var selected_category: String = DEFAULT_CATEGORY
var selected_color: Color = Color("#33dd55")
var background_color: Color = Color(0, 0, 0, 0)
var canvas_image: Image
var canvas_texture: ImageTexture
var drawing_assets: Dictionary = {}
var undo_stack: Array[Image] = []
var redo_stack: Array[Image] = []
var clipboard_image: Image
var show_grid: bool = true
var is_drawing: bool = false
var last_draw_cell: Vector2i = Vector2i(-999, -999)
var brush_stroke_cells: Dictionary = {}
var line_start_cell: Vector2i = Vector2i(-999, -999)
var select_start_cell: Vector2i = Vector2i(-999, -999)
var select_current_cell: Vector2i = Vector2i(-999, -999)
var select_preview_active: bool = false
var hover_cell: Vector2i = Vector2i(-999, -999)
var shape_start_cell: Vector2i = Vector2i(-999, -999)
var selection_is_resizing: bool = false
var selection_resize_corner: int = -1
var selection_original_rect: Rect2i = Rect2i()
var selection_original_pixels: Image
var selection_active: bool = false
var selection_rect: Rect2i = Rect2i()
var selection_pixels: Image
var selection_is_moving: bool = false
var selection_last_cell: Vector2i = Vector2i(-999, -999)
var project_loaded_once: bool = false
var editing_project_id: String = ""
var music_time: float = 0.0
var music_enabled: bool = true
var zoom_is_setting_itself: bool = false
var manual_zoom_mode: bool = false

var palette_colors: PackedColorArray = [
	Color("#000000"), Color("#ffffff"), Color("#1d2b53"), Color("#7e2553"),
	Color("#008751"), Color("#ab5236"), Color("#5f574f"), Color("#c2c3c7"),
	Color("#fff1e8"), Color("#ff004d"), Color("#ffa300"), Color("#ffec27"),
	Color("#00e436"), Color("#29adff"), Color("#83769c"), Color("#ff77a8"),
	Color("#ffccaa"), Color("#222034"), Color("#45283c"), Color("#663931"),
	Color("#8f563b"), Color("#df7126"), Color("#d9a066"), Color("#eec39a"),
	Color("#fbf236"), Color("#99e550"), Color("#6abe30"), Color("#37946e"),
	Color("#4b692f"), Color("#524b24"), Color("#323c39"), Color("#3f3f74"),
	Color("#306082"), Color("#5b6ee1"), Color("#639bff"), Color("#5fcde4"),
	Color("#cbdbfc"), Color("#9badb7"), Color("#847e87"), Color("#696a6a"),
	Color("#595652"), Color("#76428a"), Color("#ac3232"), Color("#d95763"),
	Color("#d77bba"), Color("#8f974a"), Color("#8a6f30"), Color("#41a6f6"),
	Color("#73eff7"), Color("#f4f4f4"), Color("#94b0c2"), Color("#566c86"),
	Color("#333c57"), Color("#b13e53"), Color("#ef7d57"), Color("#ffcd75"),
	Color("#a7f070"), Color("#38b764"), Color("#257179"), Color("#29366f")
]

func _ready() -> void:
	visible = false
	set_process(false)

func open_editor(project_data: Dictionary = {}) -> void:
	visible = true
	set_process(true)
	is_drawing = false
	last_draw_cell = Vector2i(-999, -999)

	if ui_layer != null:
		ui_layer.visible = true

	if ui_layer == null:
		_build_ui()

	if project_data.is_empty():
		_initialize_blank_project()
	else:
		_load_project_dictionary(project_data)

	_update_asset_list()
	_load_category_to_canvas(selected_category)
	_fit_zoom_to_canvas()
	_update_canvas_texture()
	_center_canvas()
	_update_status("Step 1: draw required art. Step 2: pick an area. Step 3: press GENERATE GAME.")

func close_editor() -> void:
	visible = false
	set_process(false)
	is_drawing = false
	if ui_layer != null:
		ui_layer.visible = false
	if music_player != null:
		music_player.stop()

func _process(delta: float) -> void:
	if visible and canvas_texture_rect != null:
		_center_canvas()
	_update_generate_flash(delta)
	var z_now: bool = Input.is_key_pressed(KEY_CTRL) and Input.is_key_pressed(KEY_Z) and not Input.is_key_pressed(KEY_SHIFT)
	if z_now and not ctrl_z_down:
		_undo()
	ctrl_z_down = z_now

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.name = "ArtUILayer"
	ui_layer.layer = 20
	add_child(ui_layer)
	root = Control.new()
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	ui_layer.add_child(root)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color("#101827")
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	root.add_child(bg)
	var main_box: VBoxContainer = VBoxContainer.new()
	main_box.anchor_right = 1.0
	main_box.anchor_bottom = 1.0
	main_box.offset_left = 8
	main_box.offset_top = 8
	main_box.offset_right = -8
	main_box.offset_bottom = -8
	main_box.add_theme_constant_override("separation", 8)
	root.add_child(main_box)
	_build_top_bar(main_box)
	_build_tool_bar(main_box)
	_build_content(main_box)

func _build_top_bar(parent: VBoxContainer) -> void:
	var top_bar: PanelContainer = PanelContainer.new()
	top_bar.custom_minimum_size = Vector2(1, 58)
	parent.add_child(top_bar)
	var margin: MarginContainer = _margin(8)
	top_bar.add_child(margin)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)
	var title_label: Label = _label("Draw2Game Art", 24, HORIZONTAL_ALIGNMENT_LEFT)
	title_label.custom_minimum_size = Vector2(200, 40)
	row.add_child(title_label)
	project_title_edit = _line_edit("Draw2Game Quest", "Project title", 40)
	project_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(project_title_edit)
	music_button = _button("Game Music: On", _toggle_music)
	music_button.custom_minimum_size = Vector2(145, 40)
	row.add_child(music_button)
	var save_button: Button = _button("SAVE ART", _save_art_project)
	save_button.custom_minimum_size = Vector2(105, 40)
	row.add_child(save_button)
	var menu_button: Button = _button("Menu", func() -> void:
		_save_canvas_to_category()
		request_main_menu.emit()
	)
	menu_button.custom_minimum_size = Vector2(90, 40)
	row.add_child(menu_button)
	generate_button = _button("GENERATE GAME", _generate_game)
	generate_button.custom_minimum_size = Vector2(190, 40)
	generate_button.add_theme_font_size_override("font_size", 16)
	row.add_child(generate_button)

func _build_tool_bar(parent: VBoxContainer) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(1, 50)
	parent.add_child(panel)

	var margin: MarginContainer = _margin(6)
	panel.add_child(margin)

	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)

	var tools: Array[Dictionary] = [
		{"name": "Pencil", "mode": ToolMode.PENCIL},
		{"name": "Brush", "mode": ToolMode.BRUSH},
		{"name": "Eraser", "mode": ToolMode.ERASER},
		{"name": "Fill", "mode": ToolMode.FILL},
		{"name": "Line", "mode": ToolMode.LINE},
		{"name": "Oval", "mode": ToolMode.CIRCLE},
		{"name": "Select", "mode": ToolMode.SELECT}
	]

	for tool_data: Dictionary in tools:
		var mode: ToolMode = tool_data["mode"] as ToolMode
		var button: Button = _button(str(tool_data["name"]), func() -> void:
			_select_tool_direct(mode)
		)
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(88, 36)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(button)
		tool_buttons[mode] = button

	brush_size_box = HBoxContainer.new()
	brush_size_box.custom_minimum_size = Vector2(205, 36)
	brush_size_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brush_size_box.add_theme_constant_override("separation", 6)
	brush_size_box.visible = false
	row.add_child(brush_size_box)

	var size_label: Label = _label("Brush", 13, HORIZONTAL_ALIGNMENT_LEFT)
	size_label.custom_minimum_size = Vector2(42, 30)
	size_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brush_size_box.add_child(size_label)

	brush_size_slider = HSlider.new()
	brush_size_slider.min_value = 1
	brush_size_slider.max_value = 8
	brush_size_slider.step = 1
	brush_size_slider.value = 1
	brush_size_slider.custom_minimum_size = Vector2(115, 30)
	brush_size_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brush_size_box.add_child(brush_size_slider)

	var size_value_label: Label = _label("1 px", 13, HORIZONTAL_ALIGNMENT_CENTER)
	size_value_label.custom_minimum_size = Vector2(38, 30)
	size_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brush_size_box.add_child(size_value_label)

	brush_size_slider.value_changed.connect(func(value: float) -> void:
		brush_size = int(value)
		size_value_label.text = str(int(value)) + " px"
	)

	_select_tool_direct(ToolMode.PENCIL)

func _select_tool_direct(mode: ToolMode) -> void:
	if current_tool == ToolMode.SELECT and mode != ToolMode.SELECT:
		_commit_selection_to_canvas()

	current_tool = mode

	for key: Variant in tool_buttons.keys():
		var button: Button = tool_buttons[key] as Button
		button.button_pressed = int(key) == int(mode)

	if brush_size_box != null:
		brush_size_box.visible = mode == ToolMode.BRUSH

	match mode:
		ToolMode.LINE:
			_update_status("Line: drag normally. Hold Shift for horizontal, vertical, or perfect diagonal.")
		ToolMode.CIRCLE:
			_update_status("Oval: drag normally. Hold Shift for a perfect circle.")
		ToolMode.SELECT:
			_update_status("Select: drag a box. Move it or pull a corner to resize; hold Shift to keep proportions.")
		ToolMode.BRUSH:
			_update_status("Brush: paints crisp pixels using the selected color.")
		_:
			_update_status("Tool: " + ToolMode.keys()[int(mode)].capitalize())

func _build_content(parent: VBoxContainer) -> void:
	var content: HBoxContainer = HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	parent.add_child(content)
	var left_panel: PanelContainer = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(250, 1)
	content.add_child(left_panel)
	var left_scroll: ScrollContainer = ScrollContainer.new()
	left_panel.add_child(left_scroll)
	var left_margin: MarginContainer = _margin(8)
	left_scroll.add_child(left_margin)
	var left_box: VBoxContainer = VBoxContainer.new()
	left_box.add_theme_constant_override("separation", 6)
	left_margin.add_child(left_box)
	_build_left_controls(left_box)
	var center_panel: PanelContainer = PanelContainer.new()
	center_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(center_panel)
	var center_margin: MarginContainer = _margin(8)
	center_panel.add_child(center_margin)
	var center_box: VBoxContainer = VBoxContainer.new()
	center_box.add_theme_constant_override("separation", 6)
	center_margin.add_child(center_box)
	_build_center_panel(center_box)
	var right_panel: PanelContainer = PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(276, 1)
	content.add_child(right_panel)
	var right_scroll: ScrollContainer = ScrollContainer.new()
	right_panel.add_child(right_scroll)
	var right_margin: MarginContainer = _margin(8)
	right_scroll.add_child(right_margin)
	var right_box: VBoxContainer = VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 6)
	right_margin.add_child(right_box)
	_build_right_controls(right_box)

func _build_left_controls(box: VBoxContainer) -> void:
	box.add_child(_label("Area", 21, HORIZONTAL_ALIGNMENT_CENTER))
	area_option = OptionButton.new()
	area_option.custom_minimum_size = Vector2(220, 36)
	area_option.add_theme_font_size_override("font_size", 15)
	for i: int in range(AREA_NAMES.size()):
		area_option.add_item(AREA_NAMES[i], i)
	area_option.item_selected.connect(func(_index: int) -> void:
		_update_status("Area set to " + _selected_area_name() + ".")
	)
	box.add_child(area_option)

	box.add_child(_label("Art", 21, HORIZONTAL_ALIGNMENT_CENTER))
	category_option = OptionButton.new()
	category_option.custom_minimum_size = Vector2(220, 36)
	category_option.add_theme_font_size_override("font_size", 15)
	category_option.item_selected.connect(_on_category_selected)
	box.add_child(_label("Asset", 14, HORIZONTAL_ALIGNMENT_LEFT))
	box.add_child(category_option)

	name_edit = _line_edit("", "Asset name", 36)
	name_edit.text_changed.connect(func(_text: String) -> void:
		_save_canvas_to_category()
	)
	box.add_child(_label("Name", 14, HORIZONTAL_ALIGNMENT_LEFT))
	box.add_child(name_edit)

	description_edit = TextEdit.new()
	description_edit.visible = false
	description_edit.text = ""
	box.add_child(description_edit)

	canvas_size_option = OptionButton.new()
	canvas_size_option.custom_minimum_size = Vector2(220, 36)
	canvas_size_option.add_theme_font_size_override("font_size", 15)
	for size_value: int in CANVAS_SIZES:
		canvas_size_option.add_item(str(size_value) + " × " + str(size_value), size_value)
	canvas_size_option.selected = 1
	canvas_size_option.item_selected.connect(_on_canvas_size_selected)
	box.add_child(_label("Canvas Size", 14, HORIZONTAL_ALIGNMENT_LEFT))
	box.add_child(canvas_size_option)

	grid_check = CheckBox.new()
	grid_check.text = "Show Pixel Grid"
	grid_check.button_pressed = true
	grid_check.add_theme_font_size_override("font_size", 15)
	grid_check.toggled.connect(func(value: bool) -> void:
		show_grid = value
		_update_canvas_texture()
	)
	box.add_child(grid_check)

	var row_a: HBoxContainer = _button_row()
	row_a.add_child(_small_button("Undo", _undo))
	row_a.add_child(_small_button("Redo", _redo))
	box.add_child(row_a)

	var clear_button: Button = _button("Clear Canvas", _clear_canvas)
	clear_button.custom_minimum_size = Vector2(220, 36)
	box.add_child(clear_button)

	var zoom_help: Label = _label("Zoom: use the mouse wheel over the canvas.", 13, HORIZONTAL_ALIGNMENT_LEFT)
	zoom_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(zoom_help)

func _build_center_panel(box: VBoxContainer) -> void:
	box.add_child(_label("Pixel Canvas", 23, HORIZONTAL_ALIGNMENT_CENTER))
	canvas_area = Control.new()
	canvas_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_area.custom_minimum_size = Vector2(560, 500)
	canvas_area.clip_contents = true
	canvas_area.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas_area.gui_input.connect(_canvas_area_gui_input)
	box.add_child(canvas_area)
	var area_bg: ColorRect = ColorRect.new()
	area_bg.color = Color("#0b1020")
	area_bg.anchor_right = 1.0
	area_bg.anchor_bottom = 1.0
	canvas_area.add_child(area_bg)
	canvas_back = PanelContainer.new()
	canvas_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_area.add_child(canvas_back)
	canvas_texture_rect = TextureRect.new()
	canvas_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	canvas_texture_rect.stretch_mode = TextureRect.STRETCH_SCALE
	canvas_texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	canvas_texture_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas_texture_rect.gui_input.connect(_canvas_gui_input)
	canvas_area.add_child(canvas_texture_rect)
	status_label = _label("Ready.", 15, HORIZONTAL_ALIGNMENT_CENTER)
	status_label.custom_minimum_size = Vector2(1, 24)
	box.add_child(status_label)

func _build_right_controls(box: VBoxContainer) -> void:
	box.add_child(_label("COLOR", 18, HORIZONTAL_ALIGNMENT_LEFT))

	color_preview = ColorRect.new()
	color_preview.custom_minimum_size = Vector2(244, 28)
	color_preview.color = selected_color
	color_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(color_preview)

	color_picker = ColorPicker.new()
	color_picker.color = selected_color
	color_picker.edit_alpha = false
	color_picker.color_modes_visible = false
	color_picker.sliders_visible = false
	color_picker.hex_visible = false
	color_picker.presets_visible = false
	color_picker.picker_shape = ColorPicker.SHAPE_HSV_WHEEL
	color_picker.custom_minimum_size = Vector2(244, 260)
	color_picker.color_changed.connect(func(color: Color) -> void:
		_set_selected_color(color)
	)
	box.add_child(color_picker)

	var divider: HSeparator = HSeparator.new()
	divider.custom_minimum_size = Vector2(244, 12)
	box.add_child(divider)

	box.add_child(_label("ASSETS", 18, HORIZONTAL_ALIGNMENT_LEFT))
	asset_list = ItemList.new()
	asset_list.custom_minimum_size = Vector2(244, 190)
	asset_list.add_theme_font_size_override("font_size", 14)
	asset_list.item_selected.connect(func(index: int) -> void:
		if index >= 0 and index < CATEGORIES.size():
			_select_category(CATEGORIES[index])
	)
	box.add_child(asset_list)

	var help_label: Label = _label("Choose any color from the wheel. Move toward the center for softer shading and use the value control for lighter or darker colors.", 13, HORIZONTAL_ALIGNMENT_LEFT)
	help_label.custom_minimum_size = Vector2(244, 64)
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(help_label)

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

func _line_edit(text: String, placeholder: String, height: int = 38) -> LineEdit:
	var edit: LineEdit = LineEdit.new()
	edit.text = text
	edit.placeholder_text = placeholder
	edit.custom_minimum_size = Vector2(220, height)
	edit.add_theme_font_size_override("font_size", 15)
	return edit

func _button_row() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	return row

func _button(text: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(112, 34)
	button.add_theme_font_size_override("font_size", 14)
	button.pressed.connect(callback)
	return button

func _small_button(text: String, callback: Callable) -> Button:
	var button: Button = _button(text, callback)
	button.custom_minimum_size = Vector2(107, 34)
	return button

func _visible_categories() -> PackedStringArray:
	var output: PackedStringArray = []
	for category: String in BASE_CATEGORIES:
		output.append(category)
	for category: String in WALK_FRAME_CATEGORIES:
		var asset: Dictionary = drawing_assets.get(category, {})
		if bool(asset.get("used", false)) or category == selected_category:
			output.append(category)
	return output

func _refresh_category_option() -> void:
	if category_option == null:
		return
	var visible_categories: PackedStringArray = _visible_categories()
	category_option.clear()
	for category: String in visible_categories:
		category_option.add_item(category)
	_set_category_option_to_current()

func _set_category_option_to_current() -> void:
	if category_option == null:
		return
	for i: int in range(category_option.item_count):
		if category_option.get_item_text(i) == selected_category:
			category_option.select(i)
			return
	if category_option.item_count > 0:
		category_option.select(0)

func _add_walk_frame() -> void:
	_save_canvas_to_category()
	var next_index: int = 0
	for i: int in range(WALK_FRAME_CATEGORIES.size()):
		var category: String = WALK_FRAME_CATEGORIES[i]
		var asset: Dictionary = drawing_assets.get(category, {})
		if bool(asset.get("used", false)):
			next_index = i + 1
	if next_index >= WALK_FRAME_CATEGORIES.size():
		_update_status("Max walk frames is 5.")
		return
	var source_category: String = "Player"
	if next_index > 0:
		source_category = WALK_FRAME_CATEGORIES[next_index - 1]
	elif WALK_FRAME_CATEGORIES.has(selected_category):
		source_category = selected_category
	var new_category: String = WALK_FRAME_CATEGORIES[next_index]
	var source_asset: Dictionary = drawing_assets.get(source_category, _blank_asset(source_category, canvas_size)).duplicate(true)
	source_asset["category"] = new_category
	source_asset["name"] = "Walk Frame " + str(next_index + 1)
	source_asset["description"] = "Player walk animation frame."
	source_asset["used"] = true
	source_asset["updated_at"] = Time.get_unix_time_from_system()
	drawing_assets[new_category] = source_asset
	selected_category = new_category
	_refresh_category_option()
	_load_category_to_canvas(selected_category)
	_fit_zoom_to_canvas()
	_update_canvas_texture()
	_center_canvas()
	_update_asset_list()
	_update_status("Added Walk Frame " + str(next_index + 1) + ". It copied the previous frame. Change it a little.")

func _set_selected_color(color: Color, _add_recent: bool = false) -> void:
	selected_color = color
	selected_color.a = 1.0

	if color_preview != null:
		color_preview.color = selected_color

	if color_picker != null and color_picker.color != selected_color:
		color_picker.color = selected_color

func _initialize_blank_project() -> void:
	editing_project_id = ""
	drawing_assets.clear()
	undo_stack.clear()
	redo_stack.clear()
	clipboard_image = null
	is_drawing = false
	last_draw_cell = Vector2i(-999, -999)
	canvas_size = 32
	selected_category = DEFAULT_CATEGORY
	current_tool = ToolMode.PENCIL
	brush_size = 1
	selected_color = Color("#33dd55")
	show_grid = true

	for category: String in CATEGORIES:
		drawing_assets[category] = _blank_asset(category, canvas_size)

	if project_title_edit != null:
		project_title_edit.text = "Draw2Game Quest"
	if area_option != null:
		area_option.select(0)
	if name_edit != null:
		name_edit.text = ""
	if description_edit != null:
		description_edit.text = ""
	if category_option != null:
		_refresh_category_option()
	if canvas_size_option != null:
		_set_canvas_size_option(canvas_size)
	if tool_option != null:
		tool_option.select(0)
	if brush_size_slider != null:
		brush_size_slider.value = 1
	if grid_check != null:
		grid_check.button_pressed = true
	if color_preview != null:
		color_preview.color = selected_color

	_create_blank_canvas(canvas_size)
	project_loaded_once = true
	drawing_assets[selected_category] = _blank_asset(selected_category, canvas_size)

func _blank_asset(category: String, size_value: int) -> Dictionary:
	return {
		"category": category,
		"name": "",
		"description": "",
		"width": size_value,
		"height": size_value,
		"pixels": _blank_pixel_array(size_value, size_value),
		"dominant_colors": [],
		"used": false,
		"updated_at": Time.get_unix_time_from_system()
	}

func _blank_pixel_array(width: int, height: int) -> PackedStringArray:
	var pixels: PackedStringArray = []
	for _i: int in range(width * height):
		pixels.append("00000000")
	return pixels

func _create_blank_canvas(size_value: int) -> void:
	canvas_size = size_value
	canvas_image = Image.create(canvas_size, canvas_size, false, Image.FORMAT_RGBA8)
	canvas_image.fill(background_color)
	canvas_texture = ImageTexture.create_from_image(canvas_image)
	undo_stack.clear()
	redo_stack.clear()

func _load_project_dictionary(project_data: Dictionary) -> void:
	project_loaded_once = true
	editing_project_id = str(project_data.get("project_id", ""))
	project_title_edit.text = str(project_data.get("title", "Draw2Game Quest"))
	if area_option != null:
		_select_area_from_prompt(str(project_data.get("theme_prompt", "forest")))
	drawing_assets = {}
	var assets: Dictionary = project_data.get("assets", {})
	for category: String in CATEGORIES:
		if assets.has(category):
			drawing_assets[category] = (assets[category] as Dictionary).duplicate(true)
		else:
			drawing_assets[category] = _blank_asset(category, canvas_size)
	selected_category = str(project_data.get("selected_category", DEFAULT_CATEGORY))
	if not CATEGORIES.has(selected_category):
		selected_category = DEFAULT_CATEGORY
	_refresh_category_option()

func _select_category(category: String) -> void:
	if not CATEGORIES.has(category):
		return
	selected_category = category
	_refresh_category_option()
	_load_category_to_canvas(selected_category)
	_fit_zoom_to_canvas()
	_update_canvas_texture()
	_center_canvas()
	_update_status("Editing " + selected_category + ".")

func _on_category_selected(index: int) -> void:
	_save_canvas_to_category()
	if category_option == null or index < 0 or index >= category_option.item_count:
		return
	selected_category = category_option.get_item_text(index)
	_set_tool_to_pencil()
	_load_category_to_canvas(selected_category)
	_fit_zoom_to_canvas()
	_update_canvas_texture()
	_center_canvas()
	_update_status("Editing " + selected_category + ".")

func _on_canvas_size_selected(index: int) -> void:
	var new_size: int = CANVAS_SIZES[index]
	if new_size == canvas_size:
		return

	if _canvas_has_art():
		var confirmed: bool = await _confirm_destructive_action("Changing canvas size will clear this asset. Continue?")
		if not confirmed:
			_set_canvas_size_option(canvas_size)
			return

	_save_undo()
	canvas_size = new_size
	_create_blank_canvas(canvas_size)
	drawing_assets[selected_category] = _blank_asset(selected_category, canvas_size)
	_save_canvas_to_category()
	_fit_zoom_to_canvas()
	_update_canvas_texture()
	_center_canvas()
	_update_asset_list()

func _on_tool_selected(index: int) -> void:
	if current_tool == ToolMode.SELECT and tool_option.get_item_id(index) != ToolMode.SELECT:
		_commit_selection_to_canvas()
	current_tool = tool_option.get_item_id(index) as ToolMode
	if current_tool == ToolMode.LINE:
		_update_status("Line tool: drag from start to end.")
	elif current_tool == ToolMode.SELECT:
		_update_status("Select tool: drag a box, then drag the pixels to move them.")
	else:
		_update_status("Tool: " + tool_option.get_item_text(index))

func _load_category_to_canvas(category: String) -> void:
	_commit_selection_to_canvas()
	if not drawing_assets.has(category):
		drawing_assets[category] = _blank_asset(category, canvas_size)
	var asset: Dictionary = drawing_assets[category]
	canvas_size = int(asset.get("width", 32))
	name_edit.text = str(asset.get("name", ""))
	if description_edit != null:
		description_edit.text = ""
	_set_canvas_size_option(canvas_size)
	canvas_image = _image_from_pixels(int(asset.get("width", 32)), int(asset.get("height", 32)), asset.get("pixels", PackedStringArray()))
	canvas_texture = ImageTexture.create_from_image(canvas_image)
	undo_stack.clear()
	redo_stack.clear()

func _set_canvas_size_option(size_value: int) -> void:
	for i: int in range(canvas_size_option.item_count):
		if canvas_size_option.get_item_id(i) == size_value:
			canvas_size_option.select(i)
			return

func _save_canvas_to_category() -> void:
	_commit_selection_to_canvas()
	if canvas_image == null:
		return
	var asset_name: String = name_edit.text.strip_edges() if name_edit != null else ""
	var asset_description: String = ""
	var asset: Dictionary = {
		"category": selected_category,
		"name": asset_name,
		"description": asset_description,
		"width": canvas_image.get_width(),
		"height": canvas_image.get_height(),
		"pixels": _pixels_from_image(canvas_image),
		"dominant_colors": _dominant_colors(canvas_image, 8),
		"used": _image_has_visible_pixels(canvas_image) or asset_name != "" or asset_description != "",
		"updated_at": Time.get_unix_time_from_system()
	}
	drawing_assets[selected_category] = asset
	_update_asset_list()

func _canvas_area_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP and mouse_event.pressed:
			_set_zoom(zoom + 1, true)
			get_viewport().set_input_as_handled()
		elif mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse_event.pressed:
			_set_zoom(zoom - 1, true)
			get_viewport().set_input_as_handled()

func _canvas_gui_input(event: InputEvent) -> void:
	if canvas_image == null:
		return

	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var cell: Vector2i = _screen_to_cell(mouse_event.position)
			hover_cell = cell
			if mouse_event.pressed:
				_handle_left_press(cell)
			else:
				_handle_left_release(cell)
		elif mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP and mouse_event.pressed:
			_set_zoom(zoom + 1, true)
			get_viewport().set_input_as_handled()
		elif mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse_event.pressed:
			_set_zoom(zoom - 1, true)
			get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		var cell: Vector2i = _screen_to_cell(motion.position)
		hover_cell = cell

		if (current_tool == ToolMode.LINE or current_tool == ToolMode.CIRCLE) and is_drawing:
			select_current_cell = cell
			_update_canvas_texture()
		elif current_tool == ToolMode.SELECT:
			_handle_select_motion(cell)
		elif is_drawing:
			_apply_tool_at_cell(cell)
		else:
			_update_canvas_texture()

func _handle_left_press(cell: Vector2i) -> void:
	if current_tool == ToolMode.LINE or current_tool == ToolMode.CIRCLE:
		_commit_selection_to_canvas()
		is_drawing = true
		shape_start_cell = cell
		line_start_cell = cell
		select_current_cell = cell
		_save_undo()
		_update_status("Release mouse to finish the shape.")


	elif current_tool == ToolMode.SELECT:
		if selection_active:
			var corner: int = _selection_corner_at(cell)
			if corner >= 0:
				selection_is_resizing = true
				selection_resize_corner = corner
				selection_original_rect = selection_rect
				selection_original_pixels = selection_pixels.duplicate()
				selection_last_cell = cell
			elif _cell_inside_rect(cell, selection_rect):
				selection_is_moving = true
				selection_last_cell = cell
			else:
				_commit_selection_to_canvas()
				_save_undo()
				select_start_cell = cell
				select_current_cell = cell
				select_preview_active = true
				_update_canvas_texture()
		else:
			_save_undo()
			select_start_cell = cell
			select_current_cell = cell
			select_preview_active = true
			_update_canvas_texture()

	else:
		_commit_selection_to_canvas()
		if current_tool == ToolMode.BRUSH:
			brush_stroke_cells.clear()
		is_drawing = true
		last_draw_cell = Vector2i(-999, -999)
		_save_undo()
		_apply_tool_at_cell(cell)

func _handle_left_release(cell: Vector2i) -> void:
	if current_tool == ToolMode.LINE and is_drawing:
		var end_cell: Vector2i = _constrain_line_endpoint(shape_start_cell, cell)
		_draw_line_cells(shape_start_cell, end_cell, selected_color, 1)
		is_drawing = false
		last_draw_cell = Vector2i(-999, -999)
		shape_start_cell = Vector2i(-999, -999)
		line_start_cell = Vector2i(-999, -999)
		_update_canvas_texture()
		_save_canvas_to_category()

	elif current_tool == ToolMode.CIRCLE and is_drawing:
		var end_cell: Vector2i = _constrain_oval_endpoint(shape_start_cell, cell)
		_draw_ellipse_cells(shape_start_cell, end_cell, selected_color)
		is_drawing = false
		shape_start_cell = Vector2i(-999, -999)
		line_start_cell = Vector2i(-999, -999)
		_update_canvas_texture()
		_save_canvas_to_category()

	elif current_tool == ToolMode.SELECT:
		if selection_is_resizing:
			selection_is_resizing = false
			selection_resize_corner = -1
			selection_original_pixels = null
			_update_canvas_texture()
			_update_status("Selection resized.")
		elif selection_is_moving:
			selection_is_moving = false
			_update_canvas_texture()
			_update_status("Selection moved.")
		elif select_preview_active:
			select_current_cell = cell
			_make_selection_from_preview()
			select_preview_active = false

	else:
		if current_tool == ToolMode.BRUSH:
			_finish_brush_shading()
			_update_canvas_texture()
		is_drawing = false
		last_draw_cell = Vector2i(-999, -999)
		_save_canvas_to_category()

func _handle_select_motion(cell: Vector2i) -> void:
	if selection_is_resizing and selection_active and selection_original_pixels != null:
		_resize_selection_from_corner(cell)
		_update_canvas_texture()

	elif selection_is_moving and selection_active:
		var delta_cell: Vector2i = cell - selection_last_cell
		if delta_cell != Vector2i.ZERO:
			selection_rect.position += delta_cell
			selection_rect.position.x = clampi(selection_rect.position.x, 0, maxi(0, canvas_image.get_width() - selection_rect.size.x))
			selection_rect.position.y = clampi(selection_rect.position.y, 0, maxi(0, canvas_image.get_height() - selection_rect.size.y))
			selection_last_cell = cell
			_update_canvas_texture()

	elif select_preview_active:
		select_current_cell = cell
		_update_canvas_texture()

func _apply_tool_at_screen_position(local_position: Vector2) -> void:
	_apply_tool_at_cell(_screen_to_cell(local_position))

func _apply_tool_at_cell(cell: Vector2i) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= canvas_image.get_width() or cell.y >= canvas_image.get_height():
		return
	if cell == last_draw_cell and current_tool != ToolMode.FILL:
		return

	var previous_cell: Vector2i = last_draw_cell
	last_draw_cell = cell

	match current_tool:
		ToolMode.PENCIL:
			if previous_cell.x > -900:
				_draw_line_cells(previous_cell, cell, selected_color, 1)
			else:
				_draw_cell(cell, selected_color, 1)
		ToolMode.BRUSH:
			if previous_cell.x > -900:
				_draw_brush_stroke(previous_cell, cell)
			else:
				_draw_pixel_brush(cell)
		ToolMode.ERASER:
			if previous_cell.x > -900:
				_draw_line_cells(previous_cell, cell, Color(0, 0, 0, 0), 1)
			else:
				_draw_cell(cell, Color(0, 0, 0, 0), 1)
		ToolMode.FILL:
			_flood_fill(cell, selected_color)
			is_drawing = false
		ToolMode.PICKER:
			_set_selected_color(canvas_image.get_pixel(cell.x, cell.y), true)
			is_drawing = false

	_update_canvas_texture()

func _screen_to_cell(local_position: Vector2) -> Vector2i:
	var display_size: Vector2 = canvas_texture_rect.size
	var width: int = max(canvas_image.get_width(), 1)
	var height: int = max(canvas_image.get_height(), 1)
	return Vector2i(int(floor(clampf(local_position.x / maxf(display_size.x, 1.0), 0.0, 0.9999) * float(width))), int(floor(clampf(local_position.y / maxf(display_size.y, 1.0), 0.0, 0.9999) * float(height))))

func _draw_brush_stroke(from_cell: Vector2i, to_cell: Vector2i) -> void:
	var delta: Vector2i = to_cell - from_cell
	var steps: int = maxi(abs(delta.x), abs(delta.y))

	if steps <= 0:
		_record_brush_center(to_cell)
		return

	for i: int in range(steps + 1):
		var amount: float = float(i) / float(steps)
		var point: Vector2i = Vector2i(
			roundi(lerpf(float(from_cell.x), float(to_cell.x), amount)),
			roundi(lerpf(float(from_cell.y), float(to_cell.y), amount))
		)
		_record_brush_center(point)

func _draw_pixel_brush(center: Vector2i) -> void:
	_record_brush_center(center)

func _record_brush_center(point: Vector2i) -> void:
	if point.x < 0 or point.y < 0:
		return
	if point.x >= canvas_image.get_width() or point.y >= canvas_image.get_height():
		return

	brush_stroke_cells[point] = true
	canvas_image.set_pixel(point.x, point.y, selected_color)

func _finish_brush_shading() -> void:
	if brush_stroke_cells.is_empty():
		return

	var size_value: int = maxi(1, brush_size)
	if size_value <= 1:
		brush_stroke_cells.clear()
		return

	var radius: float = maxf(1.0, float(size_value - 1))
	var shade_pixels: Dictionary = {}

	# Calculate all surrounding shaded pixels first.
	for center_variant: Variant in brush_stroke_cells.keys():
		var center: Vector2i = center_variant as Vector2i
		var radius_int: int = int(ceil(radius))

		for y_offset: int in range(-radius_int, radius_int + 1):
			for x_offset: int in range(-radius_int, radius_int + 1):
				var point: Vector2i = center + Vector2i(x_offset, y_offset)

				if point.x < 0 or point.y < 0:
					continue
				if point.x >= canvas_image.get_width() or point.y >= canvas_image.get_height():
					continue

				# Never shade over the selected-color center path.
				if brush_stroke_cells.has(point):
					continue

				var distance: float = Vector2(float(x_offset), float(y_offset)).length()
				if distance <= 0.0 or distance > radius:
					continue

				var edge_amount: float = clampf(distance / radius, 0.0, 1.0)
				var smooth_edge: float = edge_amount * edge_amount * (3.0 - 2.0 * edge_amount)
				var lighten_amount: float = lerpf(0.06, 0.68, smooth_edge)

				# Keep the darkest shade when several brush stamps overlap.
				if not shade_pixels.has(point) or lighten_amount < float(shade_pixels[point]):
					shade_pixels[point] = lighten_amount

	# Apply shading only after the complete stroke is known.
	for point_variant: Variant in shade_pixels.keys():
		var point: Vector2i = point_variant as Vector2i
		var paint_color: Color = selected_color.lightened(float(shade_pixels[point]))
		paint_color.a = selected_color.a
		canvas_image.set_pixel(point.x, point.y, paint_color)

	# Reapply the exact chosen color to every center pixel last.
	for center_variant: Variant in brush_stroke_cells.keys():
		var center: Vector2i = center_variant as Vector2i
		canvas_image.set_pixel(center.x, center.y, selected_color)

	brush_stroke_cells.clear()

func _draw_cell(center: Vector2i, color: Color, size_value: int) -> void:
	var s: int = maxi(1, size_value)
	var left: int = center.x - int(floor(float(s - 1) * 0.5))
	var top: int = center.y - int(floor(float(s - 1) * 0.5))
	for y: int in range(top, top + s):
		for x: int in range(left, left + s):
			if x >= 0 and y >= 0 and x < canvas_image.get_width() and y < canvas_image.get_height():
				canvas_image.set_pixel(x, y, color)

func _draw_line_cells(from_cell: Vector2i, to_cell: Vector2i, color: Color, size_value: int) -> void:
	var x0: int = from_cell.x
	var y0: int = from_cell.y
	var x1: int = to_cell.x
	var y1: int = to_cell.y
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	while true:
		_draw_cell(Vector2i(x0, y0), color, size_value)
		if x0 == x1 and y0 == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy

func _make_rect_from_cells(a: Vector2i, b: Vector2i) -> Rect2i:
	var left: int = mini(a.x, b.x)
	var top: int = mini(a.y, b.y)
	var right: int = maxi(a.x, b.x)
	var bottom: int = maxi(a.y, b.y)
	left = clampi(left, 0, canvas_image.get_width() - 1)
	top = clampi(top, 0, canvas_image.get_height() - 1)
	right = clampi(right, 0, canvas_image.get_width() - 1)
	bottom = clampi(bottom, 0, canvas_image.get_height() - 1)
	return Rect2i(Vector2i(left, top), Vector2i(right - left + 1, bottom - top + 1))

func _cell_inside_rect(cell: Vector2i, rect: Rect2i) -> bool:
	return cell.x >= rect.position.x and cell.y >= rect.position.y and cell.x < rect.position.x + rect.size.x and cell.y < rect.position.y + rect.size.y

func _make_selection_from_preview() -> void:
	var rect: Rect2i = _make_rect_from_cells(select_start_cell, select_current_cell)
	if rect.size.x <= 0 or rect.size.y <= 0:
		return
	selection_pixels = Image.create(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8)
	selection_pixels.fill(Color(0, 0, 0, 0))
	var has_pixels: bool = false
	for y: int in range(rect.size.y):
		for x: int in range(rect.size.x):
			var source_x: int = rect.position.x + x
			var source_y: int = rect.position.y + y
			var c: Color = canvas_image.get_pixel(source_x, source_y)
			selection_pixels.set_pixel(x, y, c)
			if c.a > 0.05:
				has_pixels = true
			canvas_image.set_pixel(source_x, source_y, Color(0, 0, 0, 0))
	if has_pixels:
		selection_rect = rect
		selection_active = true
		_update_status("Selected pixels. Drag inside the box to move them.")
	else:
		selection_active = false
		_update_status("Selection was empty.")
	_update_canvas_texture()

func _commit_selection_to_canvas() -> void:
	if not selection_active or selection_pixels == null or canvas_image == null:
		return
	for y: int in range(selection_pixels.get_height()):
		for x: int in range(selection_pixels.get_width()):
			var target_x: int = selection_rect.position.x + x
			var target_y: int = selection_rect.position.y + y
			if target_x >= 0 and target_y >= 0 and target_x < canvas_image.get_width() and target_y < canvas_image.get_height():
				var c: Color = selection_pixels.get_pixel(x, y)
				if c.a > 0.01:
					canvas_image.set_pixel(target_x, target_y, c)
	selection_active = false
	selection_is_moving = false
	selection_is_resizing = false
	selection_resize_corner = -1
	select_preview_active = false

func _flood_fill(start: Vector2i, replacement: Color) -> void:
	var target: Color = canvas_image.get_pixel(start.x, start.y)
	if target.to_rgba32() == replacement.to_rgba32():
		return
	var queue: Array[Vector2i] = [start]
	var visited: Dictionary = {}
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var key: String = str(cell.x) + "," + str(cell.y)
		if visited.has(key):
			continue
		visited[key] = true
		if cell.x < 0 or cell.y < 0 or cell.x >= canvas_image.get_width() or cell.y >= canvas_image.get_height():
			continue
		if canvas_image.get_pixel(cell.x, cell.y).to_rgba32() != target.to_rgba32():
			continue
		canvas_image.set_pixel(cell.x, cell.y, replacement)
		queue.append(Vector2i(cell.x + 1, cell.y))
		queue.append(Vector2i(cell.x - 1, cell.y))
		queue.append(Vector2i(cell.x, cell.y + 1))
		queue.append(Vector2i(cell.x, cell.y - 1))

func _save_undo() -> void:
	if canvas_image == null:
		return
	undo_stack.append(canvas_image.duplicate())
	if undo_stack.size() > 40:
		undo_stack.pop_front()
	redo_stack.clear()

func _undo() -> void:
	if undo_stack.is_empty():
		return
	redo_stack.append(canvas_image.duplicate())
	canvas_image = undo_stack.pop_back()
	_update_canvas_texture()
	_save_canvas_to_category()

func _redo() -> void:
	if redo_stack.is_empty():
		return
	undo_stack.append(canvas_image.duplicate())
	canvas_image = redo_stack.pop_back()
	_update_canvas_texture()
	_save_canvas_to_category()

func _copy_canvas() -> void:
	if canvas_image != null:
		clipboard_image = canvas_image.duplicate()
		_update_status("Canvas copied.")

func _paste_canvas() -> void:
	if clipboard_image == null:
		_update_status("Clipboard is empty.")
		return
	_save_undo()
	canvas_image = clipboard_image.duplicate()
	canvas_size = canvas_image.get_width()
	_set_canvas_size_option(canvas_size)
	_fit_zoom_to_canvas()
	_update_canvas_texture()
	_center_canvas()
	_save_canvas_to_category()

func _canvas_has_art() -> bool:
	if canvas_image == null:
		return false
	for y: int in range(canvas_image.get_height()):
		for x: int in range(canvas_image.get_width()):
			if canvas_image.get_pixel(x, y).a > 0.01:
				return true
	return false

func _confirm_destructive_action(message: String) -> bool:
	var dialog: ConfirmationDialog = ConfirmationDialog.new()
	dialog.title = "Confirm Change"
	dialog.dialog_text = message
	dialog.ok_button_text = "Continue"
	dialog.cancel_button_text = "Cancel"
	root.add_child(dialog)

	dialog.confirmed.connect(func() -> void:
		destructive_choice_made.emit(true)
	)
	dialog.canceled.connect(func() -> void:
		destructive_choice_made.emit(false)
	)
	dialog.close_requested.connect(func() -> void:
		destructive_choice_made.emit(false)
	)

	dialog.popup_centered(Vector2i(430, 170))
	var result: Array = await destructive_choice_made
	dialog.queue_free()
	return bool(result[0])

func _clear_canvas() -> void:
	if _canvas_has_art():
		var confirmed: bool = await _confirm_destructive_action("Clear everything on this canvas? This can be undone.")
		if not confirmed:
			return

	_save_undo()
	canvas_image.fill(background_color)
	_update_canvas_texture()
	_save_canvas_to_category()

func _set_zoom(new_zoom: int, manual: bool) -> void:
	zoom = clampi(new_zoom, 4, 28)
	manual_zoom_mode = manual
	if zoom_slider != null:
		zoom_is_setting_itself = true
		zoom_slider.value = zoom
		zoom_is_setting_itself = false
	_update_canvas_texture()
	_center_canvas()
	_update_status("Zoom: " + str(zoom) + "x")

func _fit_zoom_to_canvas() -> void:
	if canvas_image == null:
		return
	var safe_width: float = 520.0
	var safe_height: float = 440.0
	if canvas_area != null and canvas_area.size.x > 100.0 and canvas_area.size.y > 100.0:
		safe_width = maxf(260.0, canvas_area.size.x - 36.0)
		safe_height = maxf(240.0, canvas_area.size.y - 36.0)
	var max_zoom_x: int = int(floor(safe_width / float(maxi(1, canvas_image.get_width()))))
	var max_zoom_y: int = int(floor(safe_height / float(maxi(1, canvas_image.get_height()))))
	var fit_zoom: int = clampi(mini(max_zoom_x, max_zoom_y), 4, 28)
	match canvas_image.get_width():
		16:
			fit_zoom = clampi(fit_zoom, 12, 28)
		32:
			fit_zoom = clampi(fit_zoom, 8, 20)
		64:
			fit_zoom = clampi(fit_zoom, 4, 11)
		_:
			fit_zoom = clampi(fit_zoom, 4, 24)
	_set_zoom(fit_zoom, false)

func _update_canvas_texture() -> void:
	if canvas_image == null or canvas_texture_rect == null:
		return
	var display_image: Image = _make_display_image()
	canvas_texture = ImageTexture.create_from_image(display_image)
	canvas_texture_rect.texture = canvas_texture
	var display_size: Vector2 = Vector2(float(canvas_image.get_width() * zoom), float(canvas_image.get_height() * zoom))
	canvas_texture_rect.size = display_size
	canvas_texture_rect.custom_minimum_size = display_size
	if canvas_back != null:
		canvas_back.size = canvas_texture_rect.size + Vector2(16, 16)
		canvas_back.custom_minimum_size = canvas_back.size

func _center_canvas() -> void:
	if canvas_area == null or canvas_texture_rect == null:
		return
	canvas_texture_rect.position = Vector2(maxf(0.0, (canvas_area.size.x - canvas_texture_rect.size.x) * 0.5), maxf(0.0, (canvas_area.size.y - canvas_texture_rect.size.y) * 0.5))
	if canvas_back != null:
		canvas_back.position = canvas_texture_rect.position - Vector2(8, 8)
		canvas_back.size = canvas_texture_rect.size + Vector2(16, 16)

func _make_display_image() -> Image:
	var display_width: int = canvas_image.get_width() * zoom
	var display_height: int = canvas_image.get_height() * zoom
	var out: Image = canvas_image.duplicate()
	out.resize(display_width, display_height, Image.INTERPOLATE_NEAREST)

	for y: int in range(display_height):
		for x: int in range(display_width):
			var pixel: Color = out.get_pixel(x, y)
			if pixel.a <= 0.01:
				var cell_x: int = int(x / zoom)
				var cell_y: int = int(y / zoom)
				out.set_pixel(x, y, Color("#d7d7d7") if ((cell_x + cell_y) % 2) == 0 else Color("#f1f1f1"))

	_apply_selection_overlay_to_display(out)
	_apply_line_preview_to_display(out)
	_apply_tool_preview_to_display(out)


	if show_grid and zoom >= 6:
		var grid_color: Color = Color(0, 0, 0, 0.35)
		for gx: int in range(0, display_width, zoom):
			for gy: int in range(display_height):
				out.set_pixel(gx, gy, grid_color)
		for gy2: int in range(0, display_height, zoom):
			for gx2: int in range(display_width):
				out.set_pixel(gx2, gy2, grid_color)

	return out

func _apply_selection_overlay_to_display(out: Image) -> void:
	if selection_active and selection_pixels != null:
		for sy: int in range(selection_pixels.get_height()):
			for sx: int in range(selection_pixels.get_width()):
				var c: Color = selection_pixels.get_pixel(sx, sy)
				if c.a <= 0.01:
					continue
				var cell_x: int = selection_rect.position.x + sx
				var cell_y: int = selection_rect.position.y + sy
				_draw_display_cell(out, cell_x, cell_y, c)
		_draw_display_rect(out, selection_rect, Color("#ffec27"))
		var corners: Array[Vector2i] = [
			selection_rect.position,
			Vector2i(selection_rect.end.x - 1, selection_rect.position.y),
			Vector2i(selection_rect.position.x, selection_rect.end.y - 1),
			selection_rect.end - Vector2i.ONE
		]
		for corner: Vector2i in corners:
			_draw_display_cell(out, corner.x, corner.y, Color("#ffffff"))
			_draw_display_cell_outline(out, corner, Color("#ff004d"))
	elif select_preview_active:
		_draw_display_rect(out, _make_rect_from_cells(select_start_cell, select_current_cell), Color("#29adff"))

func _apply_line_preview_to_display(out: Image) -> void:
	if not is_drawing or shape_start_cell.x < 0:
		return

	if current_tool == ToolMode.LINE:
		var end_cell: Vector2i = _constrain_line_endpoint(shape_start_cell, select_current_cell)
		_draw_display_line(out, shape_start_cell, end_cell, Color(selected_color, 0.78))
	elif current_tool == ToolMode.CIRCLE:
		var end_cell: Vector2i = _constrain_oval_endpoint(shape_start_cell, select_current_cell)
		_draw_display_ellipse(out, shape_start_cell, end_cell, Color(selected_color, 0.78))

func _apply_tool_preview_to_display(out: Image) -> void:
	if is_drawing:
		return
	if hover_cell.x < 0 or hover_cell.y < 0:
		return

	if current_tool == ToolMode.PENCIL:
		_draw_display_cell_outline(out, hover_cell, Color("#ffffff"))
	elif current_tool == ToolMode.BRUSH:
		var radius: int = maxi(0, brush_size - 1)
		for y_offset: int in range(-radius, radius + 1):
			for x_offset: int in range(-radius, radius + 1):
				var distance: float = Vector2(float(x_offset), float(y_offset)).length()
				if distance <= float(radius) + 0.15:
					var point: Vector2i = hover_cell + Vector2i(x_offset, y_offset)
					var amount: float = 0.0 if radius == 0 else clampf(distance / float(radius), 0.0, 1.0)
					var preview_color: Color = selected_color.lightened(amount * 0.68)
					preview_color.a = 0.72
					_draw_display_cell(out, point.x, point.y, preview_color)
		_draw_display_cell_outline(out, hover_cell, Color("#ffffff"))

func _constrain_line_endpoint(start: Vector2i, end: Vector2i) -> Vector2i:
	if not Input.is_key_pressed(KEY_SHIFT):
		return end

	var delta: Vector2i = end - start
	var ax: int = abs(delta.x)
	var ay: int = abs(delta.y)

	if ax > ay * 2:
		return Vector2i(end.x, start.y)
	if ay > ax * 2:
		return Vector2i(start.x, end.y)

	var length_value: int = maxi(ax, ay)
	return start + Vector2i(signi(delta.x) * length_value, signi(delta.y) * length_value)

func _constrain_oval_endpoint(start: Vector2i, end: Vector2i) -> Vector2i:
	if not Input.is_key_pressed(KEY_SHIFT):
		return end

	var delta: Vector2i = end - start
	var size_value: int = maxi(abs(delta.x), abs(delta.y))
	return start + Vector2i(signi(delta.x) * size_value, signi(delta.y) * size_value)

func _draw_ellipse_cells(start: Vector2i, end: Vector2i, color: Color) -> void:
	var rect: Rect2i = _make_rect_from_cells(start, end)
	var rx: float = maxf(0.5, float(rect.size.x - 1) * 0.5)
	var ry: float = maxf(0.5, float(rect.size.y - 1) * 0.5)
	var cx: float = float(rect.position.x) + rx
	var cy: float = float(rect.position.y) + ry
	var steps: int = maxi(24, int(ceil(TAU * maxf(rx, ry) * 2.0)))

	var previous: Vector2i = Vector2i(roundi(cx + rx), roundi(cy))
	for i: int in range(1, steps + 1):
		var angle: float = TAU * float(i) / float(steps)
		var point: Vector2i = Vector2i(
			roundi(cx + cos(angle) * rx),
			roundi(cy + sin(angle) * ry)
		)
		_draw_line_cells(previous, point, color, 1)
		previous = point

func _draw_display_ellipse(out: Image, start: Vector2i, end: Vector2i, color: Color) -> void:
	var rect: Rect2i = _make_rect_from_cells(start, end)
	var rx: float = maxf(0.5, float(rect.size.x - 1) * 0.5)
	var ry: float = maxf(0.5, float(rect.size.y - 1) * 0.5)
	var cx: float = float(rect.position.x) + rx
	var cy: float = float(rect.position.y) + ry
	var steps: int = maxi(24, int(ceil(TAU * maxf(rx, ry) * 2.0)))

	var previous: Vector2i = Vector2i(roundi(cx + rx), roundi(cy))
	for i: int in range(1, steps + 1):
		var angle: float = TAU * float(i) / float(steps)
		var point: Vector2i = Vector2i(
			roundi(cx + cos(angle) * rx),
			roundi(cy + sin(angle) * ry)
		)
		_draw_display_line(out, previous, point, color)
		previous = point

func _draw_display_cell_outline(out: Image, cell: Vector2i, color: Color) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= canvas_image.get_width() or cell.y >= canvas_image.get_height():
		return
	var sx: int = cell.x * zoom
	var sy: int = cell.y * zoom
	for x: int in range(sx, sx + zoom):
		if x >= 0 and x < out.get_width():
			if sy >= 0 and sy < out.get_height():
				out.set_pixel(x, sy, color)
			if sy + zoom - 1 >= 0 and sy + zoom - 1 < out.get_height():
				out.set_pixel(x, sy + zoom - 1, color)
	for y: int in range(sy, sy + zoom):
		if y >= 0 and y < out.get_height():
			if sx >= 0 and sx < out.get_width():
				out.set_pixel(sx, y, color)
			if sx + zoom - 1 >= 0 and sx + zoom - 1 < out.get_width():
				out.set_pixel(sx + zoom - 1, y, color)

func _selection_corner_at(cell: Vector2i) -> int:
	if not selection_active:
		return -1
	var corners: Array[Vector2i] = [
		selection_rect.position,
		Vector2i(selection_rect.end.x - 1, selection_rect.position.y),
		Vector2i(selection_rect.position.x, selection_rect.end.y - 1),
		selection_rect.end - Vector2i.ONE
	]
	for i: int in range(corners.size()):
		if (cell - corners[i]).abs().x <= 1 and (cell - corners[i]).abs().y <= 1:
			return i
	return -1

func _resize_selection_from_corner(cell: Vector2i) -> void:
	var opposite: Vector2i
	match selection_resize_corner:
		0:
			opposite = selection_original_rect.end - Vector2i.ONE
		1:
			opposite = Vector2i(selection_original_rect.position.x, selection_original_rect.end.y - 1)
		2:
			opposite = Vector2i(selection_original_rect.end.x - 1, selection_original_rect.position.y)
		_:
			opposite = selection_original_rect.position

	var target: Vector2i = cell
	if Input.is_key_pressed(KEY_SHIFT):
		var delta: Vector2i = target - opposite
		var original_ratio: float = float(selection_original_rect.size.x) / maxf(1.0, float(selection_original_rect.size.y))
		var width_value: int = maxi(1, abs(delta.x) + 1)
		var height_value: int = maxi(1, abs(delta.y) + 1)
		if float(width_value) / float(height_value) > original_ratio:
			height_value = maxi(1, roundi(float(width_value) / original_ratio))
		else:
			width_value = maxi(1, roundi(float(height_value) * original_ratio))
		target = opposite + Vector2i(signi(delta.x) * (width_value - 1), signi(delta.y) * (height_value - 1))

	var new_rect: Rect2i = _make_rect_from_cells(opposite, target)
	new_rect.size.x = maxi(1, new_rect.size.x)
	new_rect.size.y = maxi(1, new_rect.size.y)
	selection_rect = new_rect
	selection_pixels = selection_original_pixels.duplicate()
	selection_pixels.resize(new_rect.size.x, new_rect.size.y, Image.INTERPOLATE_NEAREST)

func _draw_display_line(out: Image, from_cell: Vector2i, to_cell: Vector2i, color: Color) -> void:
	var x0: int = from_cell.x
	var y0: int = from_cell.y
	var x1: int = to_cell.x
	var y1: int = to_cell.y
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	while true:
		_draw_display_cell(out, x0, y0, color)
		if x0 == x1 and y0 == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy

func _draw_display_cell(out: Image, cell_x: int, cell_y: int, color: Color) -> void:
	if cell_x < 0 or cell_y < 0 or cell_x >= canvas_image.get_width() or cell_y >= canvas_image.get_height():
		return
	var start_x: int = cell_x * zoom
	var start_y: int = cell_y * zoom
	for py: int in range(start_y, start_y + zoom):
		for px: int in range(start_x, start_x + zoom):
			if px >= 0 and py >= 0 and px < out.get_width() and py < out.get_height():
				out.set_pixel(px, py, color)

func _draw_display_rect(out: Image, rect: Rect2i, color: Color) -> void:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return
	for x: int in range(rect.position.x, rect.position.x + rect.size.x):
		_draw_display_cell(out, x, rect.position.y, color)
		_draw_display_cell(out, x, rect.position.y + rect.size.y - 1, color)
	for y: int in range(rect.position.y, rect.position.y + rect.size.y):
		_draw_display_cell(out, rect.position.x, y, color)
		_draw_display_cell(out, rect.position.x + rect.size.x - 1, y, color)

func _pixels_from_image(image: Image) -> PackedStringArray:
	var pixels: PackedStringArray = []
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			pixels.append(image.get_pixel(x, y).to_html(true))
	return pixels

func _image_from_pixels(width: int, height: int, pixels_variant: Variant) -> Image:
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var pixels: PackedStringArray = PackedStringArray()
	if pixels_variant is PackedStringArray:
		pixels = pixels_variant
	elif pixels_variant is Array:
		for item: Variant in pixels_variant:
			pixels.append(str(item))
	for y: int in range(height):
		for x: int in range(width):
			var index: int = y * width + x
			if index < pixels.size():
				var text: String = pixels[index]
				if text.length() == 8 or text.length() == 6:
					image.set_pixel(x, y, Color.html(text))
	return image

func _image_has_visible_pixels(image: Image) -> bool:
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			if image.get_pixel(x, y).a > 0.05:
				return true
	return false

func _dominant_colors(image: Image, max_count: int) -> PackedStringArray:
	var counts: Dictionary = {}
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var c: Color = image.get_pixel(x, y)
			if c.a <= 0.05:
				continue
			var key: String = c.to_html(false)
			counts[key] = int(counts.get(key, 0)) + 1
	var keys: Array = counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(counts[a]) > int(counts[b]))
	var output: PackedStringArray = []
	for i: int in range(mini(max_count, keys.size())):
		output.append(str(keys[i]))
	return output

func _update_asset_list() -> void:
	if asset_list == null:
		return
	asset_list.clear()
	_refresh_category_option()
	for category: String in _visible_categories():
		var asset: Dictionary = drawing_assets.get(category, {})
		var label_text: String = category
		var asset_name: String = str(asset.get("name", "")).strip_edges()
		if asset_name != "":
			label_text += " — " + asset_name
		if bool(asset.get("used", false)):
			label_text += " ✓"
		asset_list.add_item(label_text)

func _save_art_project() -> void:
	_save_canvas_to_category()
	request_save.emit(_package_project())
	_update_status("Art project saved.")

func _generate_game() -> void:
	_save_canvas_to_category()
	if project_title_edit == null or project_title_edit.text.strip_edges() == "":
		if project_title_edit != null:
			project_title_edit.grab_focus()
			_flash_control_red(project_title_edit)
		_update_status("Give your game a title first.")
		return
	var missing: PackedStringArray = _missing_required_art()
	if not missing.is_empty():
		var target: String = missing[0]
		_select_category(target)
		_update_status("Draw this first: " + target + ". Generate unlocks when all required art is done.")
		return
	package_ready.emit(_package_project())

func _selected_area_prompt() -> String:
	if area_option == null:
		return "forest"
	var index: int = area_option.selected
	if index < 0 or index >= AREA_PROMPTS.size():
		return "forest"
	return AREA_PROMPTS[index]

func _selected_area_name() -> String:
	if area_option == null:
		return "Forest"
	var index: int = area_option.selected
	if index < 0 or index >= AREA_NAMES.size():
		return "Forest"
	return AREA_NAMES[index]

func _select_area_from_prompt(prompt: String) -> void:
	if area_option == null:
		return
	var lower_prompt: String = prompt.to_lower()
	for i: int in range(AREA_PROMPTS.size()):
		if lower_prompt == AREA_PROMPTS[i] or lower_prompt.contains(AREA_PROMPTS[i]):
			area_option.select(i)
			return
	area_option.select(0)

func _missing_required_art() -> PackedStringArray:
	var missing: PackedStringArray = []
	for category: String in REQUIRED_CATEGORIES:
		var asset: Dictionary = drawing_assets.get(category, {})
		if not bool(asset.get("used", false)) or not _asset_has_pixels(asset):
			missing.append(category)
	return missing

func _asset_has_pixels(asset: Dictionary) -> bool:
	var pixels: PackedStringArray = PackedStringArray()
	var value: Variant = asset.get("pixels", [])
	if value is PackedStringArray:
		pixels = value
	elif value is Array:
		for item: Variant in value:
			pixels.append(str(item))
	for pixel: String in pixels:
		if pixel.length() == 8:
			var alpha_text: String = pixel.substr(6, 2)
			if alpha_text.to_lower() != "00":
				return true
		elif pixel.length() == 6 and pixel.to_lower() != "000000":
			return true
	return false

func _flash_control_red(control: Control) -> void:
	if control == null:
		return
	var original_modulate: Color = control.modulate
	var tween: Tween = create_tween()
	tween.set_loops(4)
	tween.tween_property(control, "modulate", Color(1.0, 0.25, 0.25, 1.0), 0.10)
	tween.tween_property(control, "modulate", original_modulate, 0.10)

func _package_project() -> Dictionary:
	var used_assets: Dictionary = {}
	for category: String in CATEGORIES:
		var asset: Dictionary = drawing_assets.get(category, _blank_asset(category, canvas_size))
		used_assets[category] = asset.duplicate(true)
	return {
		"schema": "draw2game_project_no_save_v3",
		"project_id": editing_project_id,
		"title": project_title_edit.text.strip_edges() if project_title_edit != null else "Draw2Game Quest",
		"theme_prompt": _selected_area_prompt(),
		"area": _selected_area_name(),
		"selected_category": selected_category,
		"canvas_size": canvas_size,
		"music_enabled": music_enabled,
		"palette": _palette_to_strings(),
		"assets": used_assets
	}

func _palette_to_strings() -> PackedStringArray:
	var colors: PackedStringArray = []
	for color: Color in palette_colors:
		colors.append(color.to_html(false))
	return colors

func _update_status(text: String) -> void:
	if status_label != null:
		status_label.text = text

func _set_tool_to_pencil() -> void:
	if tool_option == null:
		return
	if current_tool == ToolMode.SELECT:
		_commit_selection_to_canvas()
	current_tool = ToolMode.PENCIL
	tool_option.select(0)
	brush_size = 1
	if brush_size_slider != null:
		brush_size_slider.value = 1

func _all_required_art_ready() -> bool:
	return _missing_required_art().is_empty()

func _update_generate_flash(delta: float) -> void:
	if generate_button == null:
		return
	generate_flash_time += delta
	if _all_required_art_ready():
		var h: float = fposmod(generate_flash_time * 0.35, 1.0)
		generate_button.modulate = Color.from_hsv(h, 0.75, 1.0)
	else:
		generate_button.modulate = Color.WHITE

func _toggle_music() -> void:
	music_enabled = not music_enabled

	if music_player != null:
		music_player.stop()
	music_playback = null

	if music_button != null:
		music_button.text = "Game Music: On" if music_enabled else "Game Music: Off"

	_update_status("Game music will be " + ("on." if music_enabled else "off."))

func _start_draw_music() -> void:
	if music_player == null:
		music_player = AudioStreamPlayer.new()
		music_player.name = "DrawMusic"
		music_player.volume_db = -9.0
		var stream: AudioStreamGenerator = AudioStreamGenerator.new()
		stream.mix_rate = 22050.0
		stream.buffer_length = 0.45
		music_player.stream = stream
		add_child(music_player)
	if music_enabled and not music_player.playing:
		music_player.play()
		music_playback = music_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _fill_music_buffer() -> void:
	if not music_enabled or music_playback == null:
		return
	var frames_available: int = music_playback.get_frames_available()
	var notes: PackedFloat32Array = PackedFloat32Array([261.63, 329.63, 392.00, 493.88, 523.25, 392.00, 329.63, 293.66])
	for _i: int in range(frames_available):
		var beat: int = int(floor(music_time * 1.6)) % notes.size()
		var freq: float = notes[beat]
		var tone: float = sin(TAU * freq * music_time) * 0.055
		var pad: float = sin(TAU * (freq * 0.5) * music_time) * 0.045
		var sparkle: float = sin(TAU * (freq * 2.0) * music_time) * 0.012
		var sample: float = (tone + pad + sparkle) * (0.72 + 0.28 * sin(TAU * 0.4 * music_time))
		music_playback.push_frame(Vector2(sample, sample))
		music_time += 1.0 / 22050.0
