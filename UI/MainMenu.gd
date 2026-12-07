class_name MainMenu
extends Control

## Dark sci-fi main menu supporting both Steam P2P and local ENet networking.

var _connected_joypads: Array[int] = []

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
@onready var ship_stats_rows: VBoxContainer = $ShipPreviewPanel/Margin/VBox/StatsRows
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
var _missile_payload_label: Label
var _mode_overlay: Control
var _mode_return_focus: Control
var _pending_host_action: Callable = Callable()

func _ready() -> void:
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_refresh_connected_joypads()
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

	_set_button_focus_modes(self)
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
	_missile_payload_label = Label.new()
	_missile_payload_label.name = "MissilePayloadLabel"
	_missile_payload_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.65, 0.22)
	)
	_missile_payload_label.add_theme_font_size_override("font_size", 13)
	ship_stats_rows.add_child(_missile_payload_label)
	ship_selector.select(selected_ship_index)
	_update_ship_preview(selected_ship_index)
	_grab_main_menu_focus()


func _process(delta: float) -> void:
	_refresh_connected_joypads()
	ship_preview_pivot.rotate_y(0.45 * delta)
	preview_gate.rotate_y(0.12 * delta)
	if get_viewport().gui_get_focus_owner() == null and _has_active_joypad_input():
		_focus_first_visible_button()


func _set_button_focus_modes(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).focus_mode = Control.FOCUS_ALL
	for child: Node in node.get_children():
		_set_button_focus_modes(child)


func _grab_main_menu_focus() -> void:
	if is_instance_valid(host_local_button) and not host_local_button.disabled:
		host_local_button.grab_focus()
	else:
		_focus_first_visible_button()


func _focus_first_visible_button() -> void:
	var focus_root: Node = self
	if _mode_overlay != null:
		focus_root = _mode_overlay
	elif settings_menu.visible:
		focus_root = settings_menu
	var focus_button: BaseButton = _find_first_visible_enabled_button(focus_root)
	if focus_button != null:
		focus_button.grab_focus()


func _find_first_visible_enabled_button(node: Node) -> BaseButton:
	if node is BaseButton:
		var button: BaseButton = node as BaseButton
		if button.is_visible_in_tree() and not button.disabled:
			return button
	for child: Node in node.get_children():
		var found_button: BaseButton = _find_first_visible_enabled_button(child)
		if found_button != null:
			return found_button
	return null


func _has_active_joypad_input() -> bool:
	for device_id: int in _connected_joypads:
		for axis_index: int in range(JOY_AXIS_MAX):
			if absf(Input.get_joy_axis(device_id, axis_index)) > 0.1:
				return true
		for button_index: int in range(JOY_BUTTON_MAX):
			if Input.is_joy_button_pressed(device_id, button_index):
				return true
	return false


func _on_joy_connection_changed(_device_id: int, connected: bool) -> void:
	_refresh_connected_joypads()
	if connected and get_viewport().gui_get_focus_owner() == null:
		_focus_first_visible_button()


func _refresh_connected_joypads() -> void:
	_connected_joypads = Input.get_connected_joypads()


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


func _update_steam_ui() -> void:
	if SteamManager and SteamManager.is_steam_running:
		steam_status_label.text = "Steam: %s (%d)" % [SteamManager.steam_username, SteamManager.steam_id]
		steam_container.visible = true
	else:
		steam_status_label.text = "Steam: Offline"
		steam_container.visible = false


func _on_host_local_pressed() -> void:
	_open_mode_selection(Callable(self, "_start_local_host"))


func _start_local_host() -> void:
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
	_open_mode_selection(Callable(self, "_start_steam_host"))


func _start_steam_host() -> void:
	_clear_status()
	steam_status_label.text = "Creating Steam lobby..."
	NetworkManager.host_steam_lobby(8)


func _open_mode_selection(host_action: Callable) -> void:
	if _mode_overlay != null:
		return

	_mode_return_focus = get_viewport().gui_get_focus_owner()
	_pending_host_action = host_action
	_mode_overlay = Control.new()
	_mode_overlay.name = "ArenaModeSelection"
	_mode_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mode_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_mode_overlay.z_index = 100
	add_child(_mode_overlay)

	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.008, 0.016, 0.04, 0.88)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_mode_overlay.add_child(backdrop)

	var panel: PanelContainer = PanelContainer.new()
	panel.name = "ModePanel"
	panel.custom_minimum_size = Vector2(590.0, 420.0)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -295.0
	panel.offset_top = -210.0
	panel.offset_right = 295.0
	panel.offset_bottom = 210.0
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.055, 0.105, 0.99)
	panel_style.border_color = Color(0.12, 0.78, 0.95, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 30.0
	panel_style.content_margin_top = 26.0
	panel_style.content_margin_right = 30.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	_mode_overlay.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 13)
	panel.add_child(content)

	var title: Label = Label.new()
	title.text = "SELECT ARENA MODE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.72, 0.95, 1.0))
	title.add_theme_font_size_override("font_size", 25)
	content.add_child(title)

	var subtitle: Label = Label.new()
	subtitle.text = "CHOOSE THE ENVIRONMENT FOR THIS SESSION"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", Color(0.38, 0.72, 0.84))
	subtitle.add_theme_font_size_override("font_size", 13)
	content.add_child(subtitle)

	var test_mode_button: Button = _add_mode_option(
		content,
		"TEST ENVIRONMENT",
		"Classic test arena with static reference obstacles and gates.",
		SettingsManager.GameMode.TEST_ENVIRONMENT
	)
	var race_mode_button: Button = _add_mode_option(
		content,
		"RACE",
		"Procedural 3D spherical arena with a spawn sphere, moons, upgrade gates, and checkpoints.",
		SettingsManager.GameMode.RACE
	)

	var back_button: Button = Button.new()
	back_button.name = "BackButton"
	back_button.text = "BACK"
	back_button.custom_minimum_size = Vector2(0.0, 42.0)
	back_button.focus_mode = Control.FOCUS_ALL
	back_button.pressed.connect(_on_mode_back_pressed)
	content.add_child(back_button)

	test_mode_button.focus_neighbor_top = test_mode_button.get_path_to(back_button)
	test_mode_button.focus_neighbor_bottom = test_mode_button.get_path_to(race_mode_button)
	race_mode_button.focus_neighbor_top = race_mode_button.get_path_to(test_mode_button)
	race_mode_button.focus_neighbor_bottom = race_mode_button.get_path_to(back_button)
	back_button.focus_neighbor_top = back_button.get_path_to(race_mode_button)
	back_button.focus_neighbor_bottom = back_button.get_path_to(test_mode_button)
	_set_button_focus_modes(_mode_overlay)
	test_mode_button.grab_focus()


func _add_mode_option(
	parent: VBoxContainer,
	mode_title: String,
	description: String,
	mode_value: int
) -> Button:
	var option_container: VBoxContainer = VBoxContainer.new()
	option_container.add_theme_constant_override("separation", 3)
	parent.add_child(option_container)

	var mode_button: Button = Button.new()
	mode_button.text = mode_title
	mode_button.custom_minimum_size = Vector2(0.0, 48.0)
	mode_button.focus_mode = Control.FOCUS_ALL
	mode_button.add_theme_font_size_override("font_size", 17)
	mode_button.pressed.connect(_on_mode_selected.bind(mode_value))
	var focus_style: StyleBoxFlat = StyleBoxFlat.new()
	focus_style.bg_color = Color(0.08, 0.25, 0.34, 0.8)
	focus_style.border_color = Color(0.2, 0.85, 1.0, 1.0)
	focus_style.set_border_width_all(2)
	focus_style.set_corner_radius_all(4)
	mode_button.add_theme_stylebox_override("focus", focus_style)
	option_container.add_child(mode_button)

	var description_label: Label = Label.new()
	description_label.text = description
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description_label.add_theme_color_override("font_color", Color(0.68, 0.77, 0.88))
	description_label.add_theme_font_size_override("font_size", 13)
	description_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	option_container.add_child(description_label)
	return mode_button


func _on_mode_selected(mode_value: int) -> void:
	match mode_value:
		SettingsManager.GameMode.TEST_ENVIRONMENT:
			SettingsManager.selected_game_mode = SettingsManager.GameMode.TEST_ENVIRONMENT
		SettingsManager.GameMode.RACE:
			SettingsManager.selected_game_mode = SettingsManager.GameMode.RACE
		_:
			push_error("MainMenu received an unsupported arena mode.")
			return

	var host_action: Callable = _pending_host_action
	_close_mode_selection(false)
	if host_action.is_valid():
		host_action.call()


func _close_mode_selection(restore_focus: bool = true) -> void:
	get_tree().paused = false
	if _mode_overlay != null:
		var focused_control: Control = get_viewport().gui_get_focus_owner()
		if focused_control != null and _mode_overlay.is_ancestor_of(focused_control):
			focused_control.release_focus()
		remove_child(_mode_overlay)
		_mode_overlay.queue_free()
		_mode_overlay = null
	_pending_host_action = Callable()
	if restore_focus:
		if _can_grab_focus(_mode_return_focus):
			_mode_return_focus.grab_focus()
		else:
			_grab_main_menu_focus()
	_mode_return_focus = null


func _can_grab_focus(control: Control) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		return false
	if control.focus_mode == Control.FOCUS_NONE:
		return false
	if control is BaseButton and (control as BaseButton).disabled:
		return false
	return true


func _on_mode_back_pressed() -> void:
	_close_mode_selection()


func _unhandled_input(event: InputEvent) -> void:
	if _is_joypad_activity_event(event) and get_viewport().gui_get_focus_owner() == null:
		_focus_first_visible_button()

	if event is InputEventJoypadButton:
		var joypad_button: InputEventJoypadButton = event as InputEventJoypadButton
		if joypad_button.pressed and _mode_overlay == null and not _is_modal_open():
			if joypad_button.button_index == JOY_BUTTON_LEFT_SHOULDER:
				_cycle_ship_selection(-1)
				get_viewport().set_input_as_handled()
				return
			if joypad_button.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				_cycle_ship_selection(1)
				get_viewport().set_input_as_handled()
				return

	if _mode_overlay != null and event.is_action_pressed("ui_cancel"):
		_close_mode_selection()
		get_viewport().set_input_as_handled()


func _is_joypad_activity_event(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return true
	if event is InputEventJoypadMotion:
		var motion_event: InputEventJoypadMotion = event as InputEventJoypadMotion
		return absf(motion_event.axis_value) > 0.1
	return false


func _is_modal_open() -> bool:
	return (
		_mode_overlay != null
		or settings_menu.visible
		or ship_selector.get_popup().visible
	)


func _cycle_ship_selection(direction: int) -> void:
	var current_index: int = clampi(SettingsManager.selected_ship_index, 0, 2)
	var next_index: int = posmod(current_index + direction, SettingsManager.SHIP_ARCHETYPE_COUNT)
	ship_selector.select(next_index)
	_on_ship_selected(next_index)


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
	_missile_payload_label.text = "MISSILES: %d" % archetype.max_missiles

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
