class_name MainMenu
extends Control

## Dark sci-fi main menu supporting Steam P2P and local ENet networking.

enum MenuState { HOME, PLAY, SHIP_SELECT, SETTINGS }
enum PendingLaunchAction { NONE, SOLO, HOST_STEAM, JOIN_LOBBY }
var _connected_joypads: Array[int] = []
var _menu_state: MenuState = MenuState.HOME
var _pending_launch_action: PendingLaunchAction = PendingLaunchAction.NONE
var _pending_lobby_id: int = 0
var _preview_ship_index: int = 0
var _ship_stats_tween: Tween = null
var _displayed_stat_values: Array[float] = [0.0, 0.0, 0.0]
var _missile_payload_label: Label
var _screen_root: Control
var _home_screen: Control
var _play_screen: Control
var _ship_select_screen: Control
var _home_play_button: Button
var _home_settings_button: Button
var _home_quit_button: Button
var _play_back_button: Button
var _ship_back_button: Button
var _ship_confirm_button: Button
var _ship_previous_button: Button
var _ship_next_button: Button
var _mode_race_button: Button
var _mode_test_button: Button
var _mode_deathmatch_button: Button
var _fps_counter_label: Label
var _fps_counter_refresh_remaining: float = 0.0

@onready var ip_input: LineEdit = %IPInput
@onready var status_label: Label = %StatusLabel
@onready var host_local_button: Button = %HostLocalButton
@onready var join_local_button: Button = %JoinLocalButton
@onready var ship_selector: OptionButton = %ShipSelector
@onready var ship_preview_pivot: Node3D = %ShipPreviewPivot
@onready var backdrop_subviewport: SubViewport = $BackdropViewport/SubViewport
@onready var preview_gate: FPVGate = $BackdropViewport/SubViewport/PreviewGate
@onready var ship_preview_viewport: SubViewportContainer = (
	$ShipPreviewPanel/Margin/VBox/ShipPreviewViewportContainer
)
@onready var ship_preview_subviewport: SubViewport = (
	$ShipPreviewPanel/Margin/VBox/ShipPreviewViewportContainer/SubViewport
)
@onready var ship_preview_name: Label = %ShipPreviewName
@onready var ship_preview_description: Label = %ShipPreviewDescription
@onready var ship_stats_header: Label = $ShipPreviewPanel/Margin/VBox/StatsHeader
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
@onready var steam_status_label: Label = %SteamStatusLabel
@onready var host_steam_button: Button = %HostSteamButton
@onready var refresh_steam_button: Button = %RefreshSteamButton
@onready var lobby_list: ItemList = %LobbyList
@onready var join_selected_button: Button = %JoinSelectedButton
@onready var invite_button: Button = %InviteButton
@onready var settings_menu: SettingsMenu = $SettingsMenu
@onready var ship_preview_panel: PanelContainer = $ShipPreviewPanel
@onready var left_title: Control = $LeftTitle
@onready var action_card: Control = $ActionCard


func _ready() -> void:
	_hide_legacy_layout()
	_build_menu_screens()
	_create_fps_counter()
	_refresh_connected_joypads()

	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	if not SettingsManager.settings_changed.is_connected(_on_settings_manager_changed):
		SettingsManager.settings_changed.connect(_on_settings_manager_changed)

	_set_button_focus_modes(_screen_root)
	_connect_menu_actions()
	_connect_network_signals()
	_setup_ship_catalog()
	_apply_menu_viewport_quality()
	_update_steam_ui()
	_show_state(MenuState.HOME)

	# SINGLE_PLAYER_ROUTER_WIRED
	for old_name in ["SoloTestingMenuHook", "SinglePlayerModeRouter"]:
		var existing := get_node_or_null(old_name)
		if existing != null:
			existing.queue_free()
	if ResourceLoader.exists("res://UI/SinglePlayerModeRouter.gd"):
		var sp_script := load("res://UI/SinglePlayerModeRouter.gd") as Script
		if sp_script != null:
			var router: Node = sp_script.new()
			router.name = "SinglePlayerModeRouter"
			add_child(router)



func _process(delta: float) -> void:
	_refresh_connected_joypads()
	if _menu_state == MenuState.SHIP_SELECT:
		ship_preview_pivot.rotate_y(0.45 * delta)
	if _menu_state != MenuState.SETTINGS:
		preview_gate.rotate_y(0.12 * delta)
	_fps_counter_refresh_remaining -= delta
	if _fps_counter_refresh_remaining <= 0.0:
		_fps_counter_refresh_remaining = 0.25
		_update_fps_counter()
	if get_viewport().gui_get_focus_owner() == null and _has_active_joypad_input():
		_focus_first_visible_button()


func _create_fps_counter() -> void:
	_fps_counter_label = _make_label("FPS: 0", 15, Color(0.2, 0.9, 1.0))
	_fps_counter_label.name = "FpsCounter"
	_fps_counter_label.anchor_left = 1.0
	_fps_counter_label.anchor_right = 1.0
	_fps_counter_label.offset_left = -160.0
	_fps_counter_label.offset_top = 18.0
	_fps_counter_label.offset_right = -24.0
	_fps_counter_label.offset_bottom = 44.0
	_fps_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_counter_label.add_theme_color_override("font_outline_color", Color(0.01, 0.04, 0.08))
	_fps_counter_label.add_theme_constant_override("outline_size", 4)
	_fps_counter_label.z_index = 10
	add_child(_fps_counter_label)
	_update_fps_counter()


func _on_settings_manager_changed() -> void:
	_update_fps_counter()
	_apply_menu_viewport_quality()


func _apply_menu_viewport_quality() -> void:
	var low_perf: bool = SettingsManager.particles_quality == SettingsManager.PARTICLES_LOW
	if is_instance_valid(backdrop_subviewport):
		var container: SubViewportContainer = backdrop_subviewport.get_parent() as SubViewportContainer
		if container != null and container.stretch:
			# Skip manual resize if container is in stretch mode
			pass
		else:
			backdrop_subviewport.size = Vector2i(854, 480) if low_perf else Vector2i(1280, 720)
	if is_instance_valid(ship_preview_subviewport):
		ship_preview_subviewport.msaa_3d = (
			Viewport.MSAA_DISABLED
			if SettingsManager.aa_mode < SettingsManager.AA_MSAA_2X
			else Viewport.MSAA_2X
		)


func _update_fps_counter() -> void:
	if not is_instance_valid(_fps_counter_label):
		return
	_fps_counter_label.visible = SettingsManager.show_fps_counter
	if _fps_counter_label.visible:
		_fps_counter_label.text = "FPS: %d" % Engine.get_frames_per_second()


func _hide_legacy_layout() -> void:
	left_title.hide()
	action_card.hide()
	ship_preview_panel.hide()
	settings_menu.hide()
	steam_status_label.hide()
	status_label.hide()
	host_local_button.hide()
	join_local_button.hide()
	host_steam_button.hide()
	refresh_steam_button.hide()
	lobby_list.hide()
	join_selected_button.hide()
	invite_button.hide()
	settings_menu.btn_close.text = "BACK"


func _build_menu_screens() -> void:
	_screen_root = Control.new()
	_screen_root.name = "ProgrammaticMenu"
	_screen_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_screen_root.z_index = 1
	add_child(_screen_root)
	move_child(_screen_root, settings_menu.get_index())
	settings_menu.z_index = 2

	_home_screen = _make_full_rect_control("HomeScreen")
	_play_screen = _make_full_rect_control("PlayScreen")
	_ship_select_screen = _make_full_rect_control("ShipSelectScreen")
	_screen_root.add_child(_home_screen)
	_screen_root.add_child(_play_screen)
	_screen_root.add_child(_ship_select_screen)

	_build_home_screen()
	_build_play_screen()
	_build_ship_select_screen()


func _build_home_screen() -> void:
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_home_screen.add_child(center)

	var content: VBoxContainer = VBoxContainer.new()
	content.custom_minimum_size = Vector2(360.0, 0.0)
	content.add_theme_constant_override("separation", 14)
	center.add_child(content)

	var title: Label = _make_label("SPACE FIGHTER", 38, Color(0.38, 0.88, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)
	var subtitle: Label = _make_label(
		"TACTICAL DEATHMATCH // NETCODE",
		14,
		Color(0.64, 0.78, 0.86)
	)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(subtitle)
	var build_badge: Label = _make_label("BUILD 2.6 // FORWARD+ D3D12", 11, Color(1.0, 0.68, 0.28))
	build_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(build_badge)

	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 18.0)
	content.add_child(spacer)

	_home_play_button = _make_button("PLAY  /  GRAJ", Vector2(0.0, 54.0))
	_home_settings_button = _make_button("SETTINGS  /  USTAWIENIA", Vector2(0.0, 54.0))
	_home_quit_button = _make_button("QUIT  /  WYJDŹ", Vector2(0.0, 54.0))
	content.add_child(_home_play_button)
	content.add_child(_home_settings_button)
	content.add_child(_home_quit_button)

	_home_play_button.pressed.connect(_on_play_pressed)
	_home_settings_button.pressed.connect(_on_settings_pressed)
	_home_quit_button.pressed.connect(_on_quit_pressed)


func _build_play_screen() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_bottom", 28)
	_play_screen.add_child(margin)

	var layout: VBoxContainer = VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	margin.add_child(layout)

	var title: Label = _make_label("PLAY // SESSION SETUP", 26, Color(0.38, 0.88, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)

	var columns: HBoxContainer = HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 22)
	layout.add_child(columns)

	var browser_panel: PanelContainer = _make_glass_panel()
	browser_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	browser_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(browser_panel)
	var browser_content: VBoxContainer = _make_panel_content(browser_panel)
	var browser_title: Label = _make_label("SERVER BROWSER", 18, Color(0.38, 0.88, 1.0))
	browser_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	browser_content.add_child(browser_title)
	browser_content.add_child(_make_label("ACTIVE STEAM LOBBIES", 12, Color(0.64, 0.78, 0.86)))

	_move_control(steam_status_label, browser_content)
	steam_status_label.show()
	steam_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_move_control(lobby_list, browser_content)
	lobby_list.show()
	lobby_list.custom_minimum_size = Vector2(0.0, 190.0)
	lobby_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lobby_list.select_mode = ItemList.SELECT_SINGLE

	var browser_actions: HBoxContainer = HBoxContainer.new()
	browser_actions.add_theme_constant_override("separation", 8)
	browser_content.add_child(browser_actions)
	_move_control(refresh_steam_button, browser_actions)
	refresh_steam_button.show()
	_move_control(join_selected_button, browser_actions)
	join_selected_button.show()
	_move_control(invite_button, browser_actions)
	invite_button.show()
	refresh_steam_button.text = "REFRESH"
	join_selected_button.text = "JOIN"
	invite_button.text = "INVITE"

	browser_content.add_child(HSeparator.new())
	browser_content.add_child(_make_label("LOCAL LAN ADDRESS", 12, Color(0.64, 0.78, 0.86)))
	_move_control(ip_input, browser_content)
	ip_input.show()
	ip_input.placeholder_text = "Server IP (e.g. 127.0.0.1)"
	_move_control(join_local_button, browser_content)
	join_local_button.show()
	join_local_button.text = "JOIN LAN SERVER"

	var setup_panel: PanelContainer = _make_glass_panel()
	setup_panel.custom_minimum_size = Vector2(340.0, 0.0)
	setup_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(setup_panel)
	var setup_content: VBoxContainer = _make_panel_content(setup_panel)
	var mode_title: Label = _make_label("GAME MODE", 18, Color(0.38, 0.88, 1.0))
	mode_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	setup_content.add_child(mode_title)
	_mode_race_button = _make_button("RACE", Vector2(0.0, 46.0))
	_mode_test_button = _make_button("TEST ENVIRONMENT", Vector2(0.0, 46.0))
	_mode_deathmatch_button = _make_button("DEATHMATCH", Vector2(0.0, 46.0))
	_mode_race_button.toggle_mode = true
	_mode_test_button.toggle_mode = true
	_mode_deathmatch_button.toggle_mode = true
	setup_content.add_child(_mode_race_button)
	setup_content.add_child(_mode_test_button)
	setup_content.add_child(_mode_deathmatch_button)
	_mode_race_button.pressed.connect(_on_mode_selected.bind(SettingsManager.GameMode.RACE))
	_mode_test_button.pressed.connect(
		_on_mode_selected.bind(SettingsManager.GameMode.TEST_ENVIRONMENT)
	)
	_mode_deathmatch_button.pressed.connect(
		_on_mode_selected.bind(SettingsManager.GameMode.DEATHMATCH)
	)
	setup_content.add_child(HSeparator.new())
	setup_content.add_child(_make_label("MATCH SETUP", 18, Color(0.38, 0.88, 1.0)))
	_move_control(host_steam_button, setup_content)
	host_steam_button.show()
	host_steam_button.text = "HOST STEAM LOBBY"
	_move_control(host_local_button, setup_content)
	host_local_button.hide()
	var local_host_button: Button = _make_button("HOST LAN SERVER", Vector2(0.0, 46.0))
	setup_content.add_child(local_host_button)
	local_host_button.pressed.connect(_on_host_local_pressed)
	_move_control(status_label, setup_content)
	status_label.show()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var back_row: HBoxContainer = HBoxContainer.new()
	layout.add_child(back_row)
	_play_back_button = _make_button("BACK", Vector2(180.0, 46.0))
	back_row.add_child(_play_back_button)
	_play_back_button.pressed.connect(_on_play_back_pressed)

	refresh_steam_button.pressed.connect(_on_refresh_steam_pressed)
	join_selected_button.pressed.connect(_on_join_selected_pressed)
	invite_button.pressed.connect(_on_invite_pressed)
	host_steam_button.pressed.connect(_on_host_steam_pressed)
	host_local_button.pressed.connect(_on_host_local_pressed) # Changed from _on_solo_launch_pressed
	join_local_button.pressed.connect(_on_join_local_pressed)


func _build_ship_select_screen() -> void:
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_bottom", 24)
	_ship_select_screen.add_child(margin)

	var layout: VBoxContainer = VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	margin.add_child(layout)
	var title: Label = _make_label("SHIP SELECTION", 26, Color(0.38, 0.88, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(title)

	var columns: HBoxContainer = HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 20)
	layout.add_child(columns)

	var preview_panel: PanelContainer = _make_glass_panel()
	preview_panel.custom_minimum_size = Vector2(440.0, 0.0)
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(preview_panel)
	var preview_content: VBoxContainer = _make_panel_content(preview_panel)
	_move_control(ship_preview_viewport, preview_content)
	ship_preview_viewport.show()
	ship_preview_viewport.custom_minimum_size = Vector2(0.0, 330.0)
	ship_preview_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ship_preview_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var stats_panel: PanelContainer = _make_glass_panel()
	stats_panel.custom_minimum_size = Vector2(390.0, 0.0)
	stats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(stats_panel)
	var stats_content: VBoxContainer = _make_panel_content(stats_panel)
	_move_control(ship_preview_name, stats_content)
	ship_preview_name.show()
	ship_preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_move_control(ship_preview_description, stats_content)
	ship_preview_description.show()
	ship_preview_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_move_control(ship_stats_header, stats_content)
	ship_stats_header.show()
	_move_control(ship_stats_rows, stats_content)
	ship_stats_rows.show()

	var ship_actions: HBoxContainer = HBoxContainer.new()
	ship_actions.add_theme_constant_override("separation", 10)
	layout.add_child(ship_actions)
	_ship_previous_button = _make_button("PREVIOUS", Vector2(140.0, 46.0))
	_ship_next_button = _make_button("NEXT", Vector2(140.0, 46.0))
	_ship_back_button = _make_button("BACK", Vector2(140.0, 46.0))
	_ship_confirm_button = _make_button("CONFIRM & LAUNCH", Vector2(240.0, 52.0))
	ship_actions.add_child(_ship_previous_button)
	ship_actions.add_child(_ship_next_button)
	var action_spacer: Control = Control.new()
	action_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ship_actions.add_child(action_spacer)
	ship_actions.add_child(_ship_back_button)
	ship_actions.add_child(_ship_confirm_button)
	_ship_previous_button.pressed.connect(_cycle_ship_selection.bind(-1))
	_ship_next_button.pressed.connect(_cycle_ship_selection.bind(1))
	_ship_back_button.pressed.connect(_on_ship_back_pressed)
	_ship_confirm_button.pressed.connect(_on_ship_confirm_pressed)


func _make_full_rect_control(node_name: String) -> Control:
	var control: Control = Control.new()
	control.name = node_name
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control.mouse_filter = Control.MOUSE_FILTER_STOP
	return control


func _make_label(label_text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = label_text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_button(button_text: String, minimum_size: Vector2) -> Button:
	var button: Button = Button.new()
	button.text = button_text
	button.custom_minimum_size = minimum_size
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_ALL
	return button


func _make_glass_panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.055, 0.105, 0.94)
	panel_style.border_color = Color(0.12, 0.78, 0.95, 0.86)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 18.0
	panel_style.content_margin_top = 18.0
	panel_style.content_margin_right = 18.0
	panel_style.content_margin_bottom = 18.0
	panel.add_theme_stylebox_override("panel", panel_style)
	return panel


func _make_panel_content(panel: PanelContainer) -> VBoxContainer:
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	panel.add_child(margin)
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	margin.add_child(content)
	return content


func _move_control(control: Control, new_parent: Node) -> void:
	var old_parent: Node = control.get_parent()
	if old_parent != null:
		old_parent.remove_child(control)
	new_parent.add_child(control)


func _connect_menu_actions() -> void:
	settings_menu.closed.connect(_on_settings_closed)
	NetworkManager.connection_succeeded.connect(_on_connection_succeeded)
	NetworkManager.server_connection_failed.connect(_on_connection_failed)
	NetworkManager.server_disconnected_from_host.connect(_on_server_disconnected)
	NetworkManager.player_connected.connect(_on_player_connected)
	if SteamManager:
		SteamManager.lobby_list_updated.connect(_on_steam_lobby_list_updated)
		SteamManager.lobby_invite_accepted.connect(_on_steam_lobby_invite_accepted)


func _connect_network_signals() -> void:
	ship_selector.clear()
	var count: int = SettingsManager.get_ship_archetype_count()
	for ship_index: int in range(count):
		var archetype: ShipArchetype = SettingsManager.get_ship_archetype(ship_index)
		ship_selector.add_item(
			"Ship %d [T%d] - %s" % [ship_index + 1, archetype.tier, archetype.display_name]
		)


func _setup_ship_catalog() -> void:
	_missile_payload_label = _make_label("", 13, Color(1.0, 0.65, 0.22))
	_missile_payload_label.name = "MissilePayloadLabel"
	ship_stats_rows.add_child(_missile_payload_label)
	_preview_ship_index = SettingsManager.clamp_ship_index(SettingsManager.selected_ship_index)
	_update_ship_preview(_preview_ship_index)


func _set_button_focus_modes(node: Node) -> void:
	if node is Control and (
		node is BaseButton or node is ItemList or node is LineEdit
	):
		(node as Control).focus_mode = Control.FOCUS_ALL
	for child: Node in node.get_children():
		_set_button_focus_modes(child)


func _show_state(next_state: MenuState) -> void:
	_menu_state = next_state
	_home_screen.visible = next_state == MenuState.HOME
	_play_screen.visible = next_state == MenuState.PLAY
	_ship_select_screen.visible = next_state == MenuState.SHIP_SELECT
	settings_menu.visible = next_state == MenuState.SETTINGS
	if is_instance_valid(ship_preview_subviewport):
		ship_preview_subviewport.render_target_update_mode = (
			SubViewport.UPDATE_WHEN_VISIBLE
			if next_state == MenuState.SHIP_SELECT
			else SubViewport.UPDATE_DISABLED
		)
	if is_instance_valid(backdrop_subviewport):
		backdrop_subviewport.render_target_update_mode = (
			SubViewport.UPDATE_DISABLED
			if next_state == MenuState.SETTINGS
			else SubViewport.UPDATE_WHEN_VISIBLE
		)

	match next_state:
		MenuState.HOME:
			_home_play_button.grab_focus()
		MenuState.PLAY:
			_mode_race_button.grab_focus()
		MenuState.SHIP_SELECT:
			_ship_confirm_button.grab_focus()
		MenuState.SETTINGS:
			settings_menu.open()
		_:
			push_error("MainMenu attempted to show an unsupported menu state.")


func _focus_first_visible_button() -> void:
	var focus_root: Node = _screen_root
	if _menu_state == MenuState.SETTINGS:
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


func _on_play_pressed() -> void:
	if SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL or SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI:
		SettingsManager.selected_game_mode = SettingsManager.GameMode.RACE
		_update_mode_buttons()
	_show_state(MenuState.PLAY)


func _on_play_back_pressed() -> void:
	_show_state(MenuState.HOME)


func _on_ship_back_pressed() -> void:
	_pending_launch_action = PendingLaunchAction.NONE
	_pending_lobby_id = 0
	_show_state(MenuState.PLAY)


func _on_mode_selected(mode_value: int) -> void:
	match mode_value:
		SettingsManager.GameMode.TEST_ENVIRONMENT:
			SettingsManager.selected_game_mode = SettingsManager.GameMode.TEST_ENVIRONMENT
		SettingsManager.GameMode.RACE:
			SettingsManager.selected_game_mode = SettingsManager.GameMode.RACE
		SettingsManager.GameMode.DEATHMATCH:
			SettingsManager.selected_game_mode = SettingsManager.GameMode.DEATHMATCH
		_:
			push_error("MainMenu received an unsupported game mode.")
			return
	_update_mode_buttons()


func _update_mode_buttons() -> void:
	_mode_race_button.set_pressed_no_signal(
		SettingsManager.selected_game_mode == SettingsManager.GameMode.RACE
	)
	_mode_test_button.set_pressed_no_signal(
		SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT
	)
	_mode_deathmatch_button.set_pressed_no_signal(
		SettingsManager.selected_game_mode == SettingsManager.GameMode.DEATHMATCH
	)


func _on_solo_launch_pressed() -> void:
	_clear_status()
	NetworkManager.disconnect_from_game()
	_load_arena()


func _on_host_local_pressed() -> void:
	_clear_status()
	status_label.text = "Starting local server..."
	var err: Error = NetworkManager.host_local_game(7777)
	if err == OK:
		_load_arena()
	else:
		status_label.text = "Failed to host (Error: %d)" % err


func _on_host_steam_pressed() -> void:
	if not SteamManager or not SteamManager.is_steam_running:
		status_label.text = "Steam is unavailable. Choose a local launch or LAN server."
		return
	_clear_status()
	steam_status_label.text = "Creating Steam lobby..."
	NetworkManager.host_steam_lobby(8)


func _on_join_selected_pressed() -> void:
	var selected_items: PackedInt32Array = lobby_list.get_selected_items()
	if selected_items.is_empty():
		status_label.text = "Select a lobby to join."
		return
	var lobby_id: int = int(lobby_list.get_item_metadata(selected_items[0]))
	if lobby_id <= 0:
		status_label.text = "The selected lobby has an invalid ID."
		return
	_clear_status()
	steam_status_label.text = "Joining Steam lobby..."
	status_label.text = "Connecting to Steam lobby..."
	NetworkManager.join_steam_lobby(lobby_id)


func _on_join_local_pressed() -> void:
	var server_ip: String = ip_input.text.strip_edges()
	if server_ip.is_empty():
		server_ip = "127.0.0.1"
	_clear_status()
	status_label.text = "Connecting to %s..." % server_ip
	var err: Error = NetworkManager.join_local_game(server_ip, 7777)
	if err != OK:
		status_label.text = "Failed to join (Error: %d)" % err


func _begin_ship_selection(
	action: PendingLaunchAction,
	lobby_id: int = 0
) -> void:
	if action == PendingLaunchAction.NONE:
		push_error("MainMenu cannot begin ship selection without a launch action.")
		return
	_pending_launch_action = action
	_pending_lobby_id = lobby_id
	_preview_ship_index = SettingsManager.clamp_ship_index(SettingsManager.selected_ship_index)
	ship_selector.select(_preview_ship_index)
	_update_ship_preview(_preview_ship_index)
	_show_state(MenuState.SHIP_SELECT)


func _on_ship_confirm_pressed() -> void:
	if _pending_launch_action == PendingLaunchAction.NONE:
		status_label.text = "Choose a launch option before confirming."
		_show_state(MenuState.PLAY)
		return

	SettingsManager.set_selected_ship_index(_preview_ship_index)
	var launch_action: PendingLaunchAction = _pending_launch_action
	var selected_lobby_id: int = _pending_lobby_id
	_pending_launch_action = PendingLaunchAction.NONE
	_pending_lobby_id = 0

	match launch_action:
		PendingLaunchAction.SOLO:
			_clear_status()
			NetworkManager.disconnect_from_game()
			_load_arena()
		PendingLaunchAction.HOST_STEAM:
			_clear_status()
			steam_status_label.text = "Creating Steam lobby..."
			_show_state(MenuState.PLAY)
			NetworkManager.host_steam_lobby(8)
		PendingLaunchAction.JOIN_LOBBY:
			_clear_status()
			steam_status_label.text = "Joining Steam lobby..."
			status_label.text = "Connecting to Steam lobby..."
			_show_state(MenuState.PLAY)
			NetworkManager.join_steam_lobby(selected_lobby_id)
		_:
			push_error("MainMenu received an unsupported pending launch action.")


func _cycle_ship_selection(direction: int) -> void:
	var archetype_count: int = SettingsManager.get_ship_archetype_count()
	_preview_ship_index = posmod(_preview_ship_index + direction, archetype_count)
	ship_selector.select(_preview_ship_index)
	_update_ship_preview(_preview_ship_index)


func _on_settings_pressed() -> void:
	_show_state(MenuState.SETTINGS)


func _on_settings_closed() -> void:
	_show_state(MenuState.HOME)


func _on_refresh_steam_pressed() -> void:
	if not SteamManager or not SteamManager.is_steam_running:
		steam_status_label.text = "Steam: Offline"
		return
	steam_status_label.text = "Refreshing lobbies..."
	SteamManager.request_lobby_list()


func _on_invite_pressed() -> void:
	SteamManager.activate_invite_dialog()


func _on_steam_lobby_list_updated(lobbies: Array[Dictionary]) -> void:
	lobby_list.clear()
	for lobby: Dictionary in lobbies:
		var lobby_name: String = str(lobby.get("name", "Unnamed Lobby"))
		var host_name: String = str(lobby.get("host_name", "Unknown host"))
		if lobby_name.ends_with("'s Lobby"):
			host_name = lobby_name.trim_suffix("'s Lobby")
		var mode_name: String = str(lobby.get("mode", "Deathmatch"))
		var member_count: int = int(lobby.get("num_members", 0))
		var lobby_id: int = int(lobby.get("lobby_id", 0))
		var item_index: int = lobby_list.add_item(
			"%s\nHOST: %s  //  %s  //  %d/8"
			% [lobby_name, host_name, mode_name, member_count]
		)
		lobby_list.set_item_metadata(item_index, lobby_id)
	steam_status_label.text = "Found %d active lobbies." % lobbies.size()


func _update_steam_ui() -> void:
	if SteamManager and SteamManager.is_steam_running:
		steam_status_label.text = "Steam online // %s" % SteamManager.steam_username
		host_steam_button.disabled = false
		refresh_steam_button.disabled = false
		invite_button.disabled = false
	else:
		steam_status_label.text = "Steam offline // LAN and solo play available"
		host_steam_button.disabled = true
		refresh_steam_button.disabled = true
		invite_button.disabled = true
	_update_mode_buttons()


func _on_steam_lobby_invite_accepted(lobby_id: int) -> void:
	_clear_status()
	steam_status_label.text = "Joining invited lobby..."
	NetworkManager.join_steam_lobby(lobby_id)


func _update_ship_preview(index: int) -> void:
	var selected_ship_index: int = SettingsManager.clamp_ship_index(index)
	var archetype: ShipArchetype = SettingsManager.get_ship_archetype(selected_ship_index)
	var visual_variant: int = SettingsManager.get_ship_visual_variant_index(selected_ship_index)
	for model_index: int in range(ship_preview_models.size()):
		ship_preview_models[model_index].visible = model_index == visual_variant
	ship_preview_name.text = "TIER %d // SHIP %d — %s" % [
		archetype.tier,
		selected_ship_index + 1,
		archetype.display_name.to_upper()
	]
	ship_preview_description.text = archetype.role_description
	_missile_payload_label.text = "MISSILES: %d" % archetype.max_missiles

	if _ship_stats_tween != null and _ship_stats_tween.is_valid():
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


func _unhandled_input(event: InputEvent) -> void:
	if _is_joypad_activity_event(event) and get_viewport().gui_get_focus_owner() == null:
		_focus_first_visible_button()

	if event is InputEventJoypadButton and _menu_state == MenuState.SHIP_SELECT:
		var joypad_button: InputEventJoypadButton = event as InputEventJoypadButton
		if joypad_button.pressed and joypad_button.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_cycle_ship_selection(-1)
			get_viewport().set_input_as_handled()
			return
		if joypad_button.pressed and joypad_button.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			_cycle_ship_selection(1)
			get_viewport().set_input_as_handled()
			return

	if _menu_state != MenuState.SETTINGS and event.is_action_pressed("ui_cancel"):
		match _menu_state:
			MenuState.PLAY:
				_show_state(MenuState.HOME)
			MenuState.SHIP_SELECT:
				_on_ship_back_pressed()
			MenuState.HOME:
				return
		get_viewport().set_input_as_handled()


func _is_joypad_activity_event(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		return true
	if event is InputEventJoypadMotion:
		var motion_event: InputEventJoypadMotion = event as InputEventJoypadMotion
		return absf(motion_event.axis_value) > 0.1
	return false


func _clear_status() -> void:
	status_label.text = ""
	steam_status_label.text = ""


func _load_arena() -> void:
	await get_tree().create_timer(0.4).timeout
	get_tree().change_scene_to_file("res://Scenes/TestArena.tscn")


func _on_connection_succeeded() -> void:
	_load_arena()


func _on_player_connected(peer_id: int) -> void:
	if multiplayer.is_server():
		status_label.text = "Player %d connected." % peer_id


func _on_connection_failed() -> void:
	status_label.text = "Connection failed."
	_show_state(MenuState.PLAY)


func _on_server_disconnected() -> void:
	status_label.text = "Server disconnected."
	_show_state(MenuState.PLAY)
