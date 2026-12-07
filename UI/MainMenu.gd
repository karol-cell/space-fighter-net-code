class_name MainMenu
extends Control

## Dark sci-fi main menu supporting both Steam P2P and local ENet networking.

@onready var ip_input: LineEdit = %IPInput
@onready var status_label: Label = %StatusLabel
@onready var host_local_button: Button = %HostLocalButton
@onready var join_local_button: Button = %JoinLocalButton
@onready var ship_selector: OptionButton = %ShipSelector
@onready var ship_preview_pivot: Node3D = %ShipPreviewPivot
@onready var preview_gate: FPVGate = $BackdropViewport/SubViewport/PreviewGate
@onready var ship_preview_name: Label = %ShipPreviewName
@onready var ship_preview_description: Label = %ShipPreviewDescription
@onready var ship_stat_bars: Array[ProgressBar] = [
	%AgilityBar as ProgressBar,
	%SpeedBar as ProgressBar,
	%DurabilityBar as ProgressBar
]
@onready var ship_stat_values: Array[Label] = [
	%AgilityValue as Label,
	%SpeedValue as Label,
	%DurabilityValue as Label
]
@onready var ship_preview_models: Array[Node3D] = [
	$ShipPreviewPanel/Margin/VBox/ShipPreviewViewportContainer/SubViewport/ShipPreviewPivot/ShipModel0,
	$ShipPreviewPanel/Margin/VBox/ShipPreviewViewportContainer/SubViewport/ShipPreviewPivot/ShipModel1,
	$ShipPreviewPanel/Margin/VBox/ShipPreviewViewportContainer/SubViewport/ShipPreviewPivot/ShipModel2
]

@onready var steam_container: VBoxContainer = %SteamContainer
@onready var steam_status_label: Label = %SteamStatusLabel
@onready var host_steam_button: Button = %HostSteamButton
@onready var refresh_steam_button: Button = %RefreshSteamButton
@onready var lobby_list: ItemList = %LobbyList
@onready var join_selected_button: Button = %JoinSelectedButton
@onready var invite_button: Button = %InviteButton
@onready var settings_button: Button = %SettingsButton
@onready var quit_button: Button = %BtnQuit
@onready var settings_menu: SettingsMenu = $SettingsMenu

var _ship_stats_tween: Tween = null
var _displayed_stat_values: Array[float] = [0.0, 0.0, 0.0]


func _ready() -> void:
	host_local_button.pressed.connect(_on_host_local_pressed)
	join_local_button.pressed.connect(_on_join_local_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	ship_selector.item_selected.connect(_on_ship_selected)
	settings_menu.closed.connect(_on_settings_closed)

	host_steam_button.pressed.connect(_on_host_steam_pressed)
	refresh_steam_button.pressed.connect(_on_refresh_steam_pressed)
	join_selected_button.pressed.connect(_on_join_selected_pressed)
	invite_button.pressed.connect(_on_invite_pressed)

	NetworkManager.connection_succeeded.connect(_on_connection_succeeded)
	NetworkManager.server_connection_failed.connect(_on_connection_failed)
	NetworkManager.server_disconnected_from_host.connect(_on_server_disconnected)
	NetworkManager.player_connected.connect(_on_player_connected)

	if SteamManager:
		SteamManager.lobby_list_updated.connect(_on_steam_lobby_list_updated)
		SteamManager.lobby_invite_accepted.connect(_on_steam_lobby_invite_accepted)
		_update_steam_ui()

	_configure_menu_focus()
	var selected_ship_index: int = clampi(SettingsManager.selected_ship_index, 0, 2)
	ship_selector.clear()
	for ship_index: int in range(SettingsManager.SHIP_ARCHETYPE_COUNT):
		var archetype: ShipArchetype = SettingsManager.get_ship_archetype(ship_index)
		ship_selector.add_item("Ship %d - %s" % [ship_index + 1, archetype.display_name])
	ship_selector.select(selected_ship_index)
	_update_ship_preview(selected_ship_index)
	host_local_button.grab_focus()


func _process(delta: float) -> void:
	ship_preview_pivot.rotate_y(0.45 * delta)
	preview_gate.rotate_y(0.12 * delta)


func _configure_menu_focus() -> void:
	var focusable_controls: Array[Control] = []
	for node: Node in find_children("*", "Control", true, false):
		var control: Control = node as Control
		if not control.is_visible_in_tree():
			continue
		if (
			control is Button
			or control is CheckBox
			or control is HSlider
			or control is LineEdit
			or control is ItemList
		):
			focusable_controls.append(control)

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
	for offset: int in range(1, controls.size()):
		var candidate_index: int = (
			control_index + direction * offset + controls.size()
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

	for offset: int in range(1, controls.size()):
		var left_index: int = (control_index - offset + controls.size()) % controls.size()
		var left: Control = controls[left_index]
		if left.get_parent() == current_parent:
			current.focus_neighbor_left = current.get_path_to(left)
			break

	for offset: int in range(1, controls.size()):
		var right_index: int = (control_index + offset) % controls.size()
		var right: Control = controls[right_index]
		if right.get_parent() == current_parent:
			current.focus_neighbor_right = current.get_path_to(right)
			break


func _update_steam_ui() -> void:
	if SteamManager and SteamManager.is_steam_running:
		steam_status_label.text = "Steam: %s (%d)" % [SteamManager.steam_username, SteamManager.steam_id]
		steam_container.visible = true
	else:
		steam_status_label.text = "Steam: Offline"
		steam_container.visible = false


func _on_host_local_pressed() -> void:
	_clear_status()
	status_label.text = "Starting local server..."
	var err: Error = NetworkManager.host_local_game(7777)
	if err == OK:
		_load_arena()
	else:
		status_label.text = "Failed to host (Error: %d)" % err


func _on_join_local_pressed() -> void:
	_clear_status()
	var ip: String = ip_input.text.strip_edges()
	if ip.is_empty(): ip = "127.0.0.1"
	status_label.text = "Connecting to %s..." % ip
	var err: Error = NetworkManager.join_local_game(ip, 7777)
	if err != OK:
		status_label.text = "Failed to join (Error: %d)" % err


func _on_host_steam_pressed() -> void:
	_clear_status()
	steam_status_label.text = "Creating Steam lobby..."
	NetworkManager.host_steam_lobby(8)


func _on_refresh_steam_pressed() -> void:
	SteamManager.request_lobby_list()
	steam_status_label.text = "Refreshing lobbies..."


func _on_join_selected_pressed() -> void:
	var selected: PackedInt32Array = lobby_list.get_selected_items()
	if selected.is_empty(): return

	var lobby_id: int = lobby_list.get_item_metadata(selected[0])
	_clear_status()
	steam_status_label.text = "Joining Steam lobby..."
	NetworkManager.join_steam_lobby(lobby_id)


func _on_invite_pressed() -> void:
	SteamManager.activate_invite_dialog()


func _on_settings_pressed() -> void:
	settings_menu.open()


func _on_settings_closed() -> void:
	var selected_ship_index: int = clampi(SettingsManager.selected_ship_index, 0, 2)
	ship_selector.select(selected_ship_index)
	_update_ship_preview(selected_ship_index)
	settings_button.grab_focus()


func _on_ship_selected(index: int) -> void:
	SettingsManager.set_selected_ship_index(index)
	_update_ship_preview(index)


func _update_ship_preview(index: int) -> void:
	var selected_ship_index: int = clampi(index, 0, ship_preview_models.size() - 1)
	var archetype: ShipArchetype = SettingsManager.get_ship_archetype(selected_ship_index)
	for model_index: int in range(ship_preview_models.size()):
		ship_preview_models[model_index].visible = model_index == selected_ship_index
	ship_preview_name.text = "SHIP %d // %s" % [
		selected_ship_index + 1,
		archetype.display_name
	]
	ship_preview_description.text = archetype.role_description

	if _ship_stats_tween and _ship_stats_tween.is_valid():
		_ship_stats_tween.kill()
	var ratings: Array[int] = [
		archetype.agility_rating,
		archetype.speed_rating,
		archetype.durability_rating
	]
	_ship_stats_tween = create_tween().set_parallel(true)
	for stat_index: int in range(ship_stat_bars.size()):
		_ship_stats_tween.tween_property(
			ship_stat_bars[stat_index],
			"value",
			float(ratings[stat_index]),
			0.35
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_ship_stats_tween.tween_method(
			Callable(self, "_update_stat_value_label").bind(
				stat_index,
				archetype.max_hull,
				archetype.max_shield
			),
			_displayed_stat_values[stat_index],
			float(ratings[stat_index]),
			0.35
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _update_stat_value_label(
	value: float,
	stat_index: int,
	max_hull: float,
	max_shield: float
) -> void:
	_displayed_stat_values[stat_index] = value
	var rating: int = roundi(value)
	if stat_index == 2:
		ship_stat_values[stat_index].text = "%d / 10 (%0.0f HP / %0.0f SHD)" % [
			rating,
			max_hull,
			max_shield
		]
	else:
		ship_stat_values[stat_index].text = "%d / 10" % rating


func _on_quit_pressed() -> void:
	NetworkManager.disconnect_from_game()
	multiplayer.multiplayer_peer = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().quit()


func _on_steam_lobby_list_updated(lobbies: Array[Dictionary]) -> void:
	lobby_list.clear()
	for lobby in lobbies:
		var idx: int = lobby_list.add_item("%s (%d/%d)" % [lobby.name, lobby.num_members, lobby.max_members])
		lobby_list.set_item_metadata(idx, lobby.lobby_id)
	steam_status_label.text = "Found %d lobbies." % lobbies.size()


func _on_steam_lobby_invite_accepted(lobby_id: int) -> void:
	_clear_status()
	steam_status_label.text = "Joining invite..."
	NetworkManager.join_steam_lobby(lobby_id)


func _clear_status() -> void:
	status_label.text = ""
	host_local_button.disabled = true
	join_local_button.disabled = true
	host_steam_button.disabled = true


func _load_arena() -> void:
	status_label.text = "Loading arena..."
	await get_tree().create_timer(0.4).timeout
	get_tree().change_scene_to_file("res://Scenes/TestArena.tscn")


func _on_connection_succeeded() -> void:
	_load_arena()


func _on_player_connected(id: int) -> void:
	if multiplayer.is_server():
		status_label.text = "Player %d connected." % id


func _on_connection_failed() -> void:
	status_label.text = "Connection failed."
	_reset_buttons()


func _on_server_disconnected() -> void:
	status_label.text = "Server disconnected."
	_reset_buttons()


func _reset_buttons() -> void:
	host_local_button.disabled = false
	join_local_button.disabled = false
	host_steam_button.disabled = false
