class_name SinglePlayerModeRouter
extends Node

var _menu_root: Control = null
var _sp_menu: SinglePlayerModeMenu = null
var _wired_root_buttons: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_menu_root = get_parent() as Control
	_ensure_sp_menu()
	set_process(true)


func _process(_delta: float) -> void:
	if _menu_root == null or not is_instance_valid(_menu_root):
		return
	if _menu_root.is_visible_in_tree() and not _wired_root_buttons:
		_try_split_root_menu_buttons()
	if SettingsManager.reopen_single_player_menu and _menu_root.is_visible_in_tree():
		SettingsManager.reopen_single_player_menu = false
		_open_single_player_mode()


func _ensure_sp_menu() -> void:
	if is_instance_valid(_sp_menu):
		return
	_sp_menu = SinglePlayerModeMenu.new()
	_sp_menu.name = "SinglePlayerModeMenu"
	_sp_menu.visible = false
	_sp_menu.start_time_trial_requested.connect(_on_start_time_trial)
	_sp_menu.start_duel_ai_requested.connect(_on_start_duel_ai)
	_sp_menu.back_requested.connect(_on_sp_menu_back)
	add_child(_sp_menu)


func _try_split_root_menu_buttons() -> void:
	var play_btn: Button = _find_button_containing(_menu_root, "PLAY")
	if play_btn == null:
		return
	var parent_box: Node = play_btn.get_parent()
	if parent_box == null or parent_box.get_node_or_null("SinglePlayerEntryButton") != null:
		_wired_root_buttons = true
		return
	var sp_btn: Button = Button.new()
	sp_btn.name = "SinglePlayerEntryButton"
	sp_btn.text = "SINGLE PLAYER"
	sp_btn.custom_minimum_size = play_btn.custom_minimum_size
	sp_btn.size_flags_horizontal = play_btn.size_flags_horizontal
	sp_btn.focus_mode = Control.FOCUS_ALL
	sp_btn.pressed.connect(_open_single_player_mode)
	parent_box.add_child(sp_btn)
	parent_box.move_child(sp_btn, play_btn.get_index())
	play_btn.text = "MULTIPLAYER"
	sp_btn.grab_focus()
	_wired_root_buttons = true


func _find_button_containing(root: Node, needle: String) -> Button:
	if root is Button and (root as Button).visible and needle in (root as Button).text.to_upper():
		return root as Button
	for child: Node in root.get_children():
		var found: Button = _find_button_containing(child, needle)
		if found != null:
			return found
	return null


func _open_single_player_mode() -> void:
	_ensure_sp_menu()
	NetworkManager.disconnect_from_game()
	multiplayer.multiplayer_peer = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_sp_menu.open()


func _on_sp_menu_back() -> void:
	if is_instance_valid(_sp_menu):
		_sp_menu.close()
	var sp_btn: Button = _find_button_containing(_menu_root, "SINGLE PLAYER")
	if sp_btn != null:
		sp_btn.grab_focus()


func _on_start_time_trial(checkpoint_count: int, seed_value: int) -> void:
	NetworkManager.disconnect_from_game()
	multiplayer.multiplayer_peer = null
	SettingsManager.selected_game_mode = SettingsManager.GameMode.SOLO_TIME_TRIAL
	SettingsManager.solo_time_trial_checkpoints = clampi(checkpoint_count, 5, 10)
	SettingsManager.solo_time_trial_seed = seed_value
	SettingsManager.save_settings()
	get_tree().change_scene_to_file("res://Scenes/TestArena.tscn")


func _on_start_duel_ai(ship_index: int, difficulty: int, target_kills: int) -> void:
	NetworkManager.disconnect_from_game()
	multiplayer.multiplayer_peer = null
	SettingsManager.selected_game_mode = SettingsManager.GameMode.SOLO_DUEL_AI
	SettingsManager.selected_ship_index = SettingsManager.clamp_ship_index(ship_index)
	SettingsManager.solo_duel_ai_difficulty = clampi(difficulty, 0, 2)
	SettingsManager.solo_duel_ai_target_kills = maxi(1, target_kills)
	SettingsManager.save_settings()
	get_tree().change_scene_to_file("res://Scenes/TestArena.tscn")
