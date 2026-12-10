class_name PauseOverlay
extends CanvasLayer

## Local pause overlay; pausing does not pause the authoritative remote server.

@export var flight_rig: PCRig = null

@onready var pause_panel: Control = $PausePanel
@onready var settings_menu: SettingsMenu = $SettingsMenu
@onready var resume_button: Button = %ResumeButton
@onready var settings_button: Button = %PauseSettingsButton
@onready var return_to_lobby_button: Button = %ReturnToLobbyButton

var _cached_scene: Node = null
var _cached_lobby_overlay: MatchLobbyOverlay = null
var _cached_flight_hud: FlightHUD = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	pause_panel.visible = false
	settings_menu.visible = false
	_configure_menu_focus()
	resume_button.pressed.connect(_resume_game)
	settings_button.pressed.connect(_open_settings)
	return_to_lobby_button.pressed.connect(_return_to_lobby)
	settings_menu.closed.connect(_on_settings_closed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		return
	var is_cancel: bool = event.is_action_pressed("ui_cancel")
	var is_pause: bool = event.is_action_pressed("pause_menu")
	if not is_cancel and not is_pause:
		return

	if _is_match_lobby_visible():
		get_viewport().set_input_as_handled()
		return

	if is_cancel and pause_panel.visible:
		if settings_menu.visible:
			settings_menu.close()
		else:
			_resume_game()
		get_viewport().set_input_as_handled()
		return

	if is_pause:
		_set_paused(not pause_panel.visible)
		get_viewport().set_input_as_handled()
		return


func _configure_menu_focus() -> void:
	var focusable_controls: Array[Control] = []
	for node: Node in pause_panel.find_children("*", "Control", true, false):
		if node is Button:
			focusable_controls.append(node as Button)

	var focus_style: StyleBoxFlat = StyleBoxFlat.new()
	focus_style.bg_color = Color(0.08, 0.25, 0.34, 0.8)
	focus_style.border_color = Color(0.2, 0.85, 1.0, 1.0)
	focus_style.set_border_width_all(2)
	focus_style.set_corner_radius_all(4)

	for index: int in range(focusable_controls.size()):
		var control: Control = focusable_controls[index]
		control.focus_mode = Control.FOCUS_ALL
		control.focus_neighbor_top = control.get_path_to(
			_get_vertical_focus_neighbor(index, -1, focusable_controls)
		)
		control.focus_neighbor_bottom = control.get_path_to(
			_get_vertical_focus_neighbor(index, 1, focusable_controls)
		)
		_set_horizontal_focus_neighbors(index, focusable_controls)
		control.add_theme_stylebox_override("focus", focus_style)


func _get_vertical_focus_neighbor(
	control_index: int,
	direction: int,
	controls: Array[Control]
) -> Control:
	var current: Control = controls[control_index]
	var current_parent: Node = current.get_parent()
	for focus_offset: int in range(1, controls.size()):
		var candidate_index: int = (
			control_index + direction * focus_offset + controls.size()
		) % controls.size()
		var candidate: Control = controls[candidate_index]
		if current_parent is HBoxContainer and candidate.get_parent() == current_parent:
			continue
		return candidate
	return current


func _set_horizontal_focus_neighbors(control_index: int, controls: Array[Control]) -> void:
	var current: Control = controls[control_index]
	var current_parent: Node = current.get_parent()
	if not (current_parent is HBoxContainer):
		return

	for focus_offset: int in range(1, controls.size()):
		var left_index: int = (control_index - focus_offset + controls.size()) % controls.size()
		var left: Control = controls[left_index]
		if left.get_parent() == current_parent:
			current.focus_neighbor_left = current.get_path_to(left)
			break

	for focus_offset: int in range(1, controls.size()):
		var right_index: int = (control_index + focus_offset) % controls.size()
		var right: Control = controls[right_index]
		if right.get_parent() == current_parent:
			current.focus_neighbor_right = current.get_path_to(right)
			break


func _open_settings() -> void:
	settings_menu.open()


func _on_settings_closed() -> void:
	settings_button.grab_focus()


func _resume_game() -> void:
	_set_paused(false)


func _set_paused(paused: bool) -> void:
	if paused and _is_match_lobby_visible():
		return
	var pause_scene_tree: bool = paused and not multiplayer.has_multiplayer_peer()
	get_tree().paused = pause_scene_tree
	pause_panel.visible = paused
	if not paused:
		settings_menu.visible = false
	if is_instance_valid(flight_rig):
		flight_rig.set_controls_paused(paused)

	if paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		resume_button.grab_focus()
	else:
		_release_flight_ui_focus()
		if is_instance_valid(flight_rig) and flight_rig.mouse_flight_enabled:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _release_flight_ui_focus() -> void:
	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		return
	_refresh_scene_cache(current_scene)
	if is_instance_valid(_cached_flight_hud):
		_cached_flight_hud.release_flight_ui_focus()
	else:
		get_viewport().gui_release_focus()


func is_menu_open() -> bool:
	return pause_panel.visible or settings_menu.visible


func _is_match_lobby_visible() -> bool:
	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		return false
	_refresh_scene_cache(current_scene)
	return is_instance_valid(_cached_lobby_overlay) and _cached_lobby_overlay.visible


func _refresh_scene_cache(current_scene: Node) -> void:
	if current_scene != _cached_scene:
		_cached_scene = current_scene
		_cached_lobby_overlay = current_scene.get_node_or_null("MatchLobbyOverlay") as MatchLobbyOverlay
		if _cached_lobby_overlay == null:
			_cached_lobby_overlay = current_scene.find_child("MatchLobbyOverlay", true, false) as MatchLobbyOverlay
		_cached_flight_hud = current_scene.get_node_or_null("FlightHUD") as FlightHUD
		if _cached_flight_hud == null:
			_cached_flight_hud = current_scene.find_child("FlightHUD", true, false) as FlightHUD
	elif _cached_lobby_overlay == null:
		_cached_lobby_overlay = current_scene.get_node_or_null("MatchLobbyOverlay") as MatchLobbyOverlay


func _return_to_lobby() -> void:
	NetworkManager.disconnect_from_game()
	multiplayer.multiplayer_peer = null
	get_tree().paused = false
	if is_instance_valid(flight_rig):
		flight_rig.set_controls_paused(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var change_error: Error = get_tree().change_scene_to_file("res://UI/MainMenu.tscn")
	if change_error != OK:
		push_error("PauseOverlay: Failed to return to the main menu (Error: %d)." % change_error)