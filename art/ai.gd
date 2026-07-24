# AI.gd
class_name Draw2GameAI
extends Node2D

signal analysis_completed(game_data: Dictionary)

const REQUIRED_CATEGORIES: PackedStringArray = ["Player", "Enemy", "Collectible", "Platform", "Goal", "Boss", "Checkpoint"]

func analyze_project(project_data: Dictionary, settings: Dictionary = {}) -> void:
	var assets: Dictionary = project_data.get("assets", {})
	var prepared_assets: Dictionary = {}
	for category: String in REQUIRED_CATEGORIES:
		prepared_assets[category] = _get_asset(assets, category)

	var setup: Dictionary = project_data.get("generation_setup", settings.get("generation_setup", {}))
	var theme_prompt: String = str(project_data.get("theme_prompt", ""))
	var theme: Dictionary = _read_theme(prepared_assets, theme_prompt, setup)
	var gameplay: Dictionary = _gameplay_from_setup(prepared_assets, setup)

	var game_data: Dictionary = {
		"schema": "draw2game_setup_platformer_v1",
		"title": str(project_data.get("title", "Draw2Game Quest")),
		"assets": prepared_assets,
		"theme": theme,
		"generation_setup": setup,
		"required_categories": REQUIRED_CATEGORIES,
		"level_count": 2,
		"default_public": bool(setup.get("public", false)),
		"gameplay": gameplay,
		"visual_sizes": _visual_sizes_from_setup(setup),
		"art_feedback": _art_feedback(prepared_assets)
	}
	analysis_completed.emit(game_data)

func _get_asset(assets: Dictionary, category: String) -> Dictionary:
	if assets.has(category):
		var asset: Dictionary = assets[category]
		return asset.duplicate(true)
	return {
		"category": category,
		"name": category,
		"description": "",
		"width": 16,
		"height": 16,
		"pixels": PackedStringArray(),
		"dominant_colors": PackedStringArray(),
		"used": false
	}

func _gameplay_from_setup(assets: Dictionary, setup: Dictionary) -> Dictionary:
	var difficulty: String = str(setup.get("difficulty", "Normal"))
	var template: String = str(setup.get("template", "Easy Adventure"))
	var player_speed: float = 270.0
	var jump_velocity: float = -560.0
	var gravity: float = 1280.0
	var lives: int = 3
	var health: int = 5
	var boss_health: int = 13
	var enemy_speed: float = 74.0
	var required_1: int = 16
	var required_2: int = 22

	match difficulty:
		"Kid":
			player_speed = 280.0
			jump_velocity = -585.0
			gravity = 1220.0
			boss_health = 9
			enemy_speed = 58.0
			required_1 = 12
			required_2 = 16
		"Hard":
			player_speed = 268.0
			jump_velocity = -548.0
			gravity = 1320.0
			boss_health = 17
			enemy_speed = 92.0
			required_1 = 22
			required_2 = 28
		_:
			pass

	match template:
		"Boss Battle":
			boss_health += 5
			required_1 = maxi(10, required_1 - 4)
			required_2 = maxi(12, required_2 - 4)
		"Collect-a-thon":
			required_1 += 8
			required_2 += 10
			enemy_speed *= 0.82
		"Speed Run":
			player_speed += 45.0
			jump_velocity -= 18.0
			required_1 = maxi(8, required_1 - 8)
			required_2 = maxi(10, required_2 - 10)
		"Puzzle Platformer":
			enemy_speed *= 0.72
			gravity = 1220.0
			jump_velocity = -575.0
		_:
			pass

	return {
		"player_speed": player_speed,
		"jump_velocity": jump_velocity,
		"gravity": gravity,
		"lives": lives,
		"health": health,
		"max_health": health,
		"enemy_damage": 1,
		"boss_health": boss_health,
		"enemy_speed": enemy_speed,
		"enemy_stomp_score": 50,
		"collect_score": 25,
		"art_bonus_score": _art_bonus(assets),
		"level_1_min_collectibles": required_1,
		"level_2_min_collectibles": required_2,
		"template": template,
		"difficulty": difficulty
	}

func _visual_sizes_from_setup(setup: Dictionary) -> Dictionary:
	var player_size: String = str(setup.get("player_size", "Normal"))
	var boss_size: String = str(setup.get("boss_size", "Big"))
	var player: Vector2 = Vector2(25, 29)
	var boss: Vector2 = Vector2(63, 63)
	match player_size:
		"Tiny":
			player = Vector2(20, 24)
		"Big":
			player = Vector2(31, 36)
		_:
			pass
	match boss_size:
		"Normal":
			boss = Vector2(54, 54)
		"Huge":
			boss = Vector2(76, 76)
		_:
			boss = Vector2(63, 63)
	return {
		"player": {"x": player.x, "y": player.y},
		"enemy": {"x": 22, "y": 22},
		"collectible": {"x": 15, "y": 15},
		"goal": {"x": 35, "y": 48},
		"checkpoint": {"x": 30, "y": 42},
		"boss": {"x": boss.x, "y": boss.y}
	}

func _read_theme(assets: Dictionary, theme_prompt: String, setup: Dictionary) -> Dictionary:
	var all_text: String = theme_prompt.to_lower()
	var colors: PackedStringArray = []
	for key: Variant in assets.keys():
		var asset: Dictionary = assets[key]
		all_text += " " + str(asset.get("name", "")).to_lower()
		all_text += " " + str(asset.get("description", "")).to_lower()
		var asset_colors: PackedStringArray = _as_strings(asset.get("dominant_colors", []))
		for color: String in asset_colors:
			if not colors.has(color):
				colors.append(color)

	var top_color: String = "152238"
	var bottom_color: String = "314d79"
	var ground_color: String = "284b36"
	var accent_color: String = "ffd166"
	var far_color: String = "0b1324"
	var motif: String = "hills"
	if colors.size() >= 1:
		accent_color = colors[0]
	if colors.size() >= 2:
		ground_color = colors[1]

	var mood: String = "adventure"

	if all_text.contains("pizza") or all_text.contains("pizzeria") or all_text.contains("restaurant"):
		mood = "pizza"
		top_color = "ffe0a3"
		bottom_color = "d94b2b"
		ground_color = "8f563b"
		accent_color = "ffec27"
		motif = "pizza"
	elif all_text.contains("arcade"):
		mood = "arcade"
		top_color = "140c2f"
		bottom_color = "3b1f6f"
		ground_color = "2b2045"
		accent_color = "ff77a8"
		motif = "arcade"
	elif all_text.contains("toy"):
		mood = "toy"
		top_color = "78d6ff"
		bottom_color = "ffccaa"
		ground_color = "5b6ee1"
		accent_color = "ffec27"
		motif = "toys"
	elif all_text.contains("school") or all_text.contains("library") or all_text.contains("museum"):
		mood = "school"
		top_color = "b7d7ff"
		bottom_color = "d9a066"
		ground_color = "8f563b"
		accent_color = "ffffff"
		motif = "books"
	elif all_text.contains("lab") or all_text.contains("laboratory"):
		mood = "lab"
		top_color = "d7f7ff"
		bottom_color = "7dcfb6"
		ground_color = "566c86"
		accent_color = "73eff7"
		motif = "science"
	elif all_text.contains("dinosaur"):
		mood = "dinosaur"
		top_color = "7bc47f"
		bottom_color = "4b7a3a"
		ground_color = "6b4f2a"
		accent_color = "ffccaa"
		motif = "dinosaurs"
	elif all_text.contains("christmas"):
		mood = "christmas"
		top_color = "c9f1ff"
		bottom_color = "2f6b44"
		ground_color = "b7e8ff"
		accent_color = "ff004d"
		motif = "snow"
	elif all_text.contains("halloween"):
		mood = "haunted"
		top_color = "1a1028"
		bottom_color = "ff7a1a"
		ground_color = "2a2d35"
		accent_color = "ffec27"
		motif = "pumpkins"
	elif all_text.contains("robot") or all_text.contains("android") or all_text.contains("mech") or all_text.contains("factory") or all_text.contains("gear") or all_text.contains("cyber") or all_text.contains("neon"):
		mood = "robot"
		top_color = "07111c"
		bottom_color = "123047"
		ground_color = "2b3745"
		accent_color = "73eff7"
		far_color = "0a1b28"
		motif = "factory"
	elif all_text.contains("space") or all_text.contains("alien") or all_text.contains("rocket") or all_text.contains("planet") or all_text.contains("moon"):
		mood = "space"
		top_color = "050914"
		bottom_color = "263b74"
		motif = "stars"
	elif all_text.contains("castle") or all_text.contains("knight") or all_text.contains("dragon") or all_text.contains("medieval") or all_text.contains("viking"):
		mood = "fantasy"
		top_color = "1d1b2f"
		bottom_color = "513a6b"
		motif = "castle"
	elif all_text.contains("mountain") or all_text.contains("mountons"):
		mood = "mountain"
		top_color = "7fb5d6"
		bottom_color = "40506b"
		ground_color = "48513a"
		motif = "mountains"
	elif all_text.contains("jungle") or all_text.contains("bamboo"):
		mood = "jungle"
		top_color = "0f2b1b"
		bottom_color = "1f7a3d"
		ground_color = "244a24"
		motif = "vines"
	elif all_text.contains("forest") or all_text.contains("tree") or all_text.contains("park") or all_text.contains("cherry blossom"):
		mood = "forest"
		top_color = "11251c"
		bottom_color = "2f6b44"
		motif = "trees"
	elif all_text.contains("ice") or all_text.contains("snow"):
		mood = "ice"
		top_color = "bfe9ff"
		bottom_color = "5b93c9"
		ground_color = "b7e8ff"
		motif = "ice"
	elif all_text.contains("lava") or all_text.contains("fire") or all_text.contains("volcano"):
		mood = "volcano"
		top_color = "271018"
		bottom_color = "82311f"
		ground_color = "4a231c"
		motif = "volcano"
	elif all_text.contains("desert") or all_text.contains("wild west"):
		mood = "desert"
		top_color = "f2b36d"
		bottom_color = "d9873d"
		ground_color = "b86f2b"
		motif = "dunes"
	elif all_text.contains("beach") or all_text.contains("ocean") or all_text.contains("coral"):
		mood = "beach"
		top_color = "7ed6ff"
		bottom_color = "1f8fc5"
		ground_color = "d9b66f"
		motif = "palms"
	elif all_text.contains("city") or all_text.contains("airport") or all_text.contains("train") or all_text.contains("construction"):
		mood = "city"
		top_color = "1c2638"
		bottom_color = "566c86"
		ground_color = "333c57"
		motif = "buildings"
	elif all_text.contains("cave") or all_text.contains("mine") or all_text.contains("sewer"):
		mood = "cave"
		top_color = "111018"
		bottom_color = "3b2f42"
		ground_color = "2b2430"
		motif = "rocks"
	elif all_text.contains("underwater") or all_text.contains("water") or all_text.contains("aquarium"):
		mood = "underwater"
		top_color = "0b5d7a"
		bottom_color = "063040"
		ground_color = "2f6b64"
		motif = "bubbles"
	elif all_text.contains("haunted") or all_text.contains("ghost") or all_text.contains("graveyard"):
		mood = "haunted"
		top_color = "111322"
		bottom_color = "34284a"
		ground_color = "2a2d35"
		motif = "graveyard"
	elif all_text.contains("sky") or all_text.contains("cloud"):
		mood = "sky"
		top_color = "69b7ff"
		bottom_color = "d7f0ff"
		ground_color = "8db7d4"
		motif = "clouds"
	elif all_text.contains("swamp"):
		mood = "swamp"
		top_color = "1a2a20"
		bottom_color = "566b2f"
		ground_color = "3b4a21"
		motif = "swamp"
	elif all_text.contains("pirate") or all_text.contains("ship"):
		mood = "pirate"
		top_color = "406f9f"
		bottom_color = "1e3d59"
		ground_color = "7b4b2a"
		motif = "ships"
	elif all_text.contains("farm"):
		mood = "farm"
		top_color = "8fd694"
		bottom_color = "67a85d"
		ground_color = "6b4f2a"
		motif = "barns"
	elif all_text.contains("candy") or all_text.contains("sweet") or all_text.contains("bakery") or all_text.contains("kitchen"):
		mood = "candy"
		top_color = "4d2b6b"
		bottom_color = "ff77a8"
		ground_color = "b13e53"
		motif = "candy"

	return {
		"mood": mood,
		"top_color": top_color,
		"bottom_color": bottom_color,
		"ground_color": ground_color,
		"accent_color": accent_color,
		"far_color": far_color,
		"motif": motif,
		"music_style": _music_style_for_mood(mood),
		"theme_prompt": theme_prompt,
		"template": str(setup.get("template", "Easy Adventure"))
	}

func _music_style_for_mood(mood: String) -> String:
	match mood:
		"robot":
			return "soft electronic robot beat"
		"space":
			return "chill space synth"
		"fantasy":
			return "soft fantasy adventure"
		"forest":
			return "calm forest melody"
		"ice":
			return "cold bright bells"
		"volcano":
			return "warm deep drums"
		"candy":
			return "bright candy pop"
		"mountain":
			return "windy mountain song"
		"jungle":
			return "soft jungle drums"
		"desert":
			return "warm desert rhythm"
		"beach":
			return "sunny beach loop"
		"city":
			return "light city beat"
		"cave":
			return "echo cave tones"
		"underwater":
			return "bubbly underwater music"
		"haunted":
			return "spooky soft music"
		"sky":
			return "airy cloud music"
		"swamp":
			return "muddy swamp rhythm"
		"pirate":
			return "pirate ship tune"
		"farm":
			return "happy farm song"
		_:
			return "chill adventure loop"

func _art_feedback(assets: Dictionary) -> PackedStringArray:
	var notes: PackedStringArray = []
	for category: String in REQUIRED_CATEGORIES:
		var asset: Dictionary = assets.get(category, {})
		if _visible_pixel_count(asset) < 18:
			notes.append(category + " should use more pixels so it is clearer in-game.")
		if _as_strings(asset.get("dominant_colors", [])).size() <= 1:
			notes.append(category + " will look better with at least two colors.")
	while notes.size() > 5:
		notes.remove_at(notes.size() - 1)
	return notes

func _art_bonus(assets: Dictionary) -> int:
	var bonus: int = 0
	for key: Variant in assets.keys():
		var asset: Dictionary = assets[key]
		if bool(asset.get("used", false)):
			bonus += 25
		bonus += mini(_as_strings(asset.get("dominant_colors", [])).size(), 8) * 5
		bonus += _visible_pixel_count(asset) / 18
	return bonus

func _visible_pixel_count(asset: Dictionary) -> int:
	var count: int = 0
	var pixels: PackedStringArray = _as_strings(asset.get("pixels", []))
	for pixel: String in pixels:
		if pixel.length() == 8 and pixel.substr(6, 2).to_lower() != "00":
			count += 1
		elif pixel.length() == 6 and pixel.to_lower() != "000000":
			count += 1
	return count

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
