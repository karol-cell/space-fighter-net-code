class_name MatchLobbyOverlay
extends CanvasLayer

signal respawn_requested(ship_index: int)
signal leave_to_menu_requested()
signal session_settings_applied(new_config: Dictionary)

enum SessionTab { DEATHMATCH, RACE, TEST_ENV }

const SHIP_PREVIEW_SCENES: Array[PackedScene] = [
	preload("res://Assets/Models/ship_1.glb"),
	preload("res://Assets/Models/ship_2.glb"),
	preload("res://Assets/Models/ship_3.glb")
]
const SETTINGS_MENU_SCENE: PackedScene = preload("res://UI/SettingsMenu.tscn")
const SHIP_STAT_NAMES: Array[String] = ["AGILITY", "SPEED", "DURABILITY"]
const GAME_MODE_TITLES: Array[String] = [
	"TEST ENVIRONMENT",
	"ORB RACE",
	"DEATHMATCH"
]
const MOON_DENSITY_LABELS: Array[String] = ["LOW", "NORMAL", "HIGH"]

var _roster_list: VBoxContainer
var _mode_badge_label: Label
var _rules_summary_label: Label
var _ready_button: Button
var _session_settings_button: Button
var _options_button: Button
var _ship_buttons: Array[Button] = []
var _countdown_label: Label
var _ship_name_label: Label
var _role_label: Label
var _stat_bars: Array[ProgressBar] = []
var _stat_value_labels: Array[Label] = []
var _preview_viewport: SubViewport
var _preview_pivot: Node3D
var _preview_model: Node3D
var _is_respawn_mode: bool = false

# Session Settings Modal state
var _session_modal_backdrop: ColorRect
var _session_tab: SessionTab = SessionTab.DEATHMATCH
var _session_tab_buttons: Array[Button] = []
var _session_tab_boxes: Array[VBoxContainer] = []
var _staged_session: Dictionary = {}
var _session_value_labels: Dictionary = {}
var _session_control_buttons: Array[Button] = []
var _session_apply_button: Button
var _session_reset_button: Button
var _session_hint_label: Label
var _embedded_settings_menu: SettingsMenu


func _is_solo_mode_active() -> bool:
	return SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL or SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI

func _ready() -> void:
	layer = 105
	if _is_solo_mode_active():
		visible = false
	_staged_session = _get_active_session_dict()
	_build_ui()
	_build_session_settings_modal()
	_build_embedded_options_menu()
	visibility_changed.connect(_sync_preview_viewport_activity)
	if not SettingsManager.settings_changed.is_connected(_on_settings_changed):
		SettingsManager.settings_changed.connect(_on_settings_changed)
	NetworkManager.ready_states_updated.connect(_update_roster)
	NetworkManager.scores_updated.connect(_update_roster)
	NetworkManager.player_connected.connect(_on_player_list_changed)
	NetworkManager.player_disconnected.connect(_on_player_list_changed)
	if not NetworkManager.session_config_updated.is_connected(_on_network_session_config_updated):
		NetworkManager.session_config_updated.connect(_on_network_session_config_updated)
	_refresh_briefing_header()
	_update_roster(NetworkManager.player_ready_states)
	_update_ship_preview(SettingsManager.selected_ship_index)


func _process(delta: float) -> void:
	if _is_solo_mode_active():
		visible = false
		return
	if not visible:
		if is_instance_valid(_preview_viewport) and _preview_viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			_preview_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var modal_covering: bool = (
		(is_instance_valid(_session_modal_backdrop) and _session_modal_backdrop.visible)
		or (is_instance_valid(_embedded_settings_menu) and _embedded_settings_menu.visible)
	)
	if modal_covering:
		if is_instance_valid(_preview_viewport) and _preview_viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			_preview_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if is_instance_valid(_preview_viewport) and _preview_viewport.render_target_update_mode != SubViewport.UPDATE_WHEN_VISIBLE:
		_preview_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	if is_instance_valid(_preview_pivot):
		_preview_pivot.rotate_y(0.35 * delta)


func _is_host_editable() -> bool:
	var is_host_or_solo: bool = not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
	return is_host_or_solo and not _is_respawn_mode


func _get_active_session_dict() -> Dictionary:
	if NetworkManager and not NetworkManager.active_session_config.is_empty():
		var cfg: Dictionary = SettingsManager.build_session_config_dict()
		for k: Variant in NetworkManager.active_session_config.keys():
			cfg[k] = NetworkManager.active_session_config[k]
		cfg["game_mode"] = int(SettingsManager.selected_game_mode)
		return cfg
	return SettingsManager.build_session_config_dict()


func _sync_preview_viewport_activity() -> void:
	if not is_instance_valid(_preview_viewport):
		return
	_preview_viewport.render_target_update_mode = (
		SubViewport.UPDATE_WHEN_VISIBLE
		if visible
		else SubViewport.UPDATE_DISABLED
	)


func _on_settings_changed() -> void:
	if is_instance_valid(_preview_viewport):
		var low_perf: bool = SettingsManager.particles_quality == SettingsManager.PARTICLES_LOW
		_preview_viewport.size = Vector2i(560, 420) if low_perf else Vector2i(840, 640)
	_refresh_briefing_header()


func _on_network_session_config_updated(_cfg: Dictionary) -> void:
	_staged_session = _get_active_session_dict()
	_refresh_briefing_header()
	_refresh_session_modal_ui()


func set_respawn_mode(enabled: bool) -> void:
	_is_respawn_mode = enabled
	if is_instance_valid(_session_modal_backdrop):
		_session_modal_backdrop.visible = false
	if is_instance_valid(_ready_button):
		_ready_button.text = "DEPLOY / RESPAWN" if enabled else "READY"
	if is_instance_valid(_countdown_label):
		_countdown_label.visible = not enabled
	_refresh_briefing_header()
	_update_session_button_caption()


func close_for_flight(flight_hud: FlightHUD) -> void:
	if is_instance_valid(_session_modal_backdrop):
		_session_modal_backdrop.visible = false
	if is_instance_valid(_embedded_settings_menu) and _embedded_settings_menu.visible:
		_embedded_settings_menu.close()
	visible = false
	_sync_preview_viewport_activity()
	set_respawn_mode(false)
	if is_instance_valid(flight_hud):
		flight_hud.release_flight_ui_focus()


func _build_ui() -> void:
	var root: Control = Control.new()
	root.name = "LobbyRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 38)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_right", 38)
	margin.add_theme_constant_override("margin_bottom", 34)
	root.add_child(margin)

	var layout: HBoxContainer = HBoxContainer.new()
	layout.add_theme_constant_override("separation", 20)
	margin.add_child(layout)

	_build_roster_panel(layout)
	_build_preview_panel(layout)
	_build_controls_panel(layout)


func _build_roster_panel(layout: HBoxContainer) -> void:
	var roster_panel: PanelContainer = _make_glass_panel()
	roster_panel.custom_minimum_size = Vector2(310.0, 0.0)
	roster_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(roster_panel)

	var roster_vbox: VBoxContainer = VBoxContainer.new()
	roster_vbox.add_theme_constant_override("separation", 10)
	roster_panel.add_child(roster_vbox)

	_mode_badge_label = Label.new()
	_mode_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_badge_label.add_theme_font_size_override("font_size", 18)
	_mode_badge_label.add_theme_color_override("font_color", Color(1.0, 0.74, 0.24))
	roster_vbox.add_child(_mode_badge_label)

	_rules_summary_label = Label.new()
	_rules_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rules_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rules_summary_label.add_theme_font_size_override("font_size", 12)
	_rules_summary_label.add_theme_color_override("font_color", Color(0.62, 0.84, 0.96))
	roster_vbox.add_child(_rules_summary_label)

	roster_vbox.add_child(HSeparator.new())

	var roster_title: Label = Label.new()
	roster_title.text = "CONNECTED PILOTS"
	roster_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	roster_title.add_theme_color_override("font_color", Color(0.22, 0.88, 1.0))
	roster_vbox.add_child(roster_title)

	_roster_list = VBoxContainer.new()
	_roster_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roster_list.custom_minimum_size = Vector2(0.0, 110.0)
	_roster_list.add_theme_constant_override("separation", 6)
	roster_vbox.add_child(_roster_list)

	_countdown_label = Label.new()
	_countdown_label.text = ""
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.add_theme_font_size_override("font_size", 24)
	roster_vbox.add_child(_countdown_label)


func _build_preview_panel(layout: HBoxContainer) -> void:
	var preview_panel: PanelContainer = _make_glass_panel()
	preview_panel.custom_minimum_size = Vector2(410.0, 0.0)
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(preview_panel)

	var preview_vbox: VBoxContainer = VBoxContainer.new()
	preview_vbox.add_theme_constant_override("separation", 8)
	preview_panel.add_child(preview_vbox)

	_ship_name_label = Label.new()
	_ship_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ship_name_label.add_theme_font_size_override("font_size", 24)
	preview_vbox.add_child(_ship_name_label)

	_role_label = Label.new()
	_role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_role_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_vbox.add_child(_role_label)

	var viewport_container: SubViewportContainer = SubViewportContainer.new()
	viewport_container.custom_minimum_size = Vector2(400.0, 300.0)
	viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewport_container.stretch = true
	preview_vbox.add_child(viewport_container)

	var preview_viewport: SubViewport = SubViewport.new()
	_preview_viewport = preview_viewport
	var low_perf: bool = SettingsManager.particles_quality == SettingsManager.PARTICLES_LOW
	preview_viewport.size = Vector2i(560, 420) if low_perf else Vector2i(840, 640)
	preview_viewport.own_world_3d = true
	preview_viewport.transparent_bg = false
	preview_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	viewport_container.add_child(preview_viewport)

	var environment_node: WorldEnvironment = WorldEnvironment.new()
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.012, 0.025, 0.055, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.30, 0.48, 0.7)
	environment.ambient_light_energy = 0.65
	environment_node.environment = environment
	preview_viewport.add_child(environment_node)

	var camera: Camera3D = Camera3D.new()
	camera.position = Vector3(0.0, 0.2, 11.0)
	camera.current = true
	preview_viewport.add_child(camera)
	camera.look_at(Vector3.ZERO)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-32.0, -35.0, 0.0)
	key_light.light_color = Color(0.55, 0.86, 1.0)
	key_light.light_energy = 2.2
	key_light.shadow_enabled = false
	preview_viewport.add_child(key_light)

	var fill_light: DirectionalLight3D = DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-8.0, 145.0, 0.0)
	fill_light.light_color = Color(1.0, 0.48, 0.22)
	fill_light.light_energy = 0.8
	fill_light.shadow_enabled = false
	preview_viewport.add_child(fill_light)

	_preview_pivot = Node3D.new()
	_preview_pivot.name = "ShipPreviewPivot"
	preview_viewport.add_child(_preview_pivot)

	for stat_index: int in range(SHIP_STAT_NAMES.size()):
		var stat_row: HBoxContainer = HBoxContainer.new()
		preview_vbox.add_child(stat_row)

		var stat_name: Label = Label.new()
		stat_name.text = SHIP_STAT_NAMES[stat_index]
		stat_name.custom_minimum_size = Vector2(105.0, 0.0)
		stat_row.add_child(stat_name)

		var stat_bar: ProgressBar = ProgressBar.new()
		stat_bar.min_value = 0.0
		stat_bar.max_value = 10.0
		stat_bar.show_percentage = false
		stat_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stat_row.add_child(stat_bar)
		_stat_bars.append(stat_bar)

		var stat_value: Label = Label.new()
		stat_value.custom_minimum_size = Vector2(28.0, 0.0)
		stat_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stat_row.add_child(stat_value)
		_stat_value_labels.append(stat_value)


func _build_controls_panel(layout: HBoxContainer) -> void:
	var controls_panel: PanelContainer = _make_glass_panel()
	controls_panel.custom_minimum_size = Vector2(325.0, 0.0)
	layout.add_child(controls_panel)

	var controls_vbox: VBoxContainer = VBoxContainer.new()
	controls_vbox.add_theme_constant_override("separation", 11)
	controls_panel.add_child(controls_vbox)

	var ship_title: Label = Label.new()
	ship_title.text = "SELECT SHIP"
	ship_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ship_title.add_theme_color_override("font_color", Color(0.22, 0.88, 1.0))
	controls_vbox.add_child(ship_title)

	var archetype_count: int = SettingsManager.get_ship_archetype_count()
	for i: int in range(archetype_count):
		var archetype: ShipArchetype = SettingsManager.get_ship_archetype(i)
		var button: Button = Button.new()
		button.custom_minimum_size = Vector2(0.0, 38.0)
		button.text = "SHIP %d [T%d]  /  %s" % [
			i + 1,
			archetype.tier,
			archetype.display_name.to_upper()
		]
		button.toggle_mode = true
		button.pressed.connect(_on_ship_selected.bind(i))
		controls_vbox.add_child(button)
		_ship_buttons.append(button)

	controls_vbox.add_child(HSeparator.new())

	_session_settings_button = Button.new()
	_session_settings_button.custom_minimum_size = Vector2(0.0, 42.0)
	_session_settings_button.pressed.connect(_open_session_settings_modal)
	controls_vbox.add_child(_session_settings_button)

	_options_button = Button.new()
	_options_button.text = "CONTROLS & GRAPHICS"
	_options_button.custom_minimum_size = Vector2(0.0, 38.0)
	_options_button.pressed.connect(_open_embedded_options_menu)
	controls_vbox.add_child(_options_button)

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	controls_vbox.add_child(spacer)

	_ready_button = Button.new()
	_ready_button.text = "READY"
	_ready_button.custom_minimum_size = Vector2(0.0, 54.0)
	_ready_button.pressed.connect(_on_ready_pressed)
	controls_vbox.add_child(_ready_button)

	var leave_button: Button = Button.new()
	leave_button.text = "LEAVE TO MENU"
	leave_button.custom_minimum_size = Vector2(0.0, 38.0)
	leave_button.pressed.connect(_on_leave_pressed)
	controls_vbox.add_child(leave_button)

	_update_ship_buttons()
	_update_session_button_caption()


func _update_session_button_caption() -> void:
	if not is_instance_valid(_session_settings_button):
		return
	if _is_host_editable():
		_session_settings_button.text = "SESSION SETTINGS (HOST)"
	else:
		_session_settings_button.text = "VIEW SESSION RULES"


func _refresh_briefing_header() -> void:
	if not is_instance_valid(_mode_badge_label) or not is_instance_valid(_rules_summary_label):
		return
	var cfg: Dictionary = _get_active_session_dict()
	var gm: int = clampi(int(cfg.get("game_mode", int(SettingsManager.selected_game_mode))), 0, 2)
	var prefix: String = "KIA — SELECT SHIP" if _is_respawn_mode else "PRE-MATCH LOBBY"

	match gm:
		SettingsManager.GameMode.DEATHMATCH:
			_mode_badge_label.text = "DEATHMATCH // %s" % prefix
			_mode_badge_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.24))
			var dm_time: int = int(cfg.get("dm_time_limit_sec", 600))
			var dm_kills: int = int(cfg.get("dm_kill_limit", 10))
			var dm_prot: float = float(cfg.get("dm_spawn_protection_sec", 3.0))
			var dm_moons: int = clampi(int(cfg.get("dm_moon_density", 1)), 0, 2)
			var dm_gates: bool = bool(cfg.get("dm_powerup_gates_enabled", true))
			_rules_summary_label.text = (
				"2-Sphere Combat Sector (Inner Moons + Outer Spawn)
"
				+ "TIME: %s  •  TARGET: %s
" % [
					_format_limit_time(dm_time),
					("UNLIMITED" if dm_kills <= 0 else "%d KILLS" % dm_kills)
				]
				+ "SPAWN SHIELD: %s  •  MOONS: %s  •  GATES: %s" % [
					("OFF" if dm_prot <= 0.01 else "%.0fs" % dm_prot),
					MOON_DENSITY_LABELS[dm_moons],
					("ON" if dm_gates else "OFF")
				]
			)
		SettingsManager.GameMode.RACE:
			_mode_badge_label.text = "ORB RACE // %s" % prefix
			_mode_badge_label.add_theme_color_override("font_color", Color(0.24, 0.90, 1.0))
			var r_cp: int = int(cfg.get("race_checkpoint_count", 6))
			var r_time: int = int(cfg.get("race_time_limit_sec", 0))
			var r_weap: bool = bool(cfg.get("race_weapons_enabled", true))
			var r_moons: int = clampi(int(cfg.get("race_moon_density", 1)), 0, 2)
			var r_gates: bool = bool(cfg.get("race_powerup_gates_enabled", true))
			_rules_summary_label.text = (
				"CHECKPOINTS: %d + SPAWN FINISH  •  TIME: %s
" % [
					r_cp,
					_format_limit_time(r_time)
				]
				+ "WEAPONS: %s  •  MOONS: %s  •  POWER-UPS: %s" % [
					("ENABLED" if r_weap else "DISABLED"),
					MOON_DENSITY_LABELS[r_moons],
					("ON" if r_gates else "OFF")
				]
			)
		_:
			_mode_badge_label.text = "TEST SECTOR // %s" % prefix
			_mode_badge_label.add_theme_color_override("font_color", Color(0.52, 0.95, 0.68))
			var t_hub: bool = bool(cfg.get("test_hub_protection", true))
			var t_resp: bool = bool(cfg.get("test_dummy_auto_respawn", true))
			var t_turret: bool = bool(cfg.get("test_lock_turret_enabled", true))
			var t_ammo: bool = bool(cfg.get("test_infinite_ammo", false))
			_rules_summary_label.text = (
				"9 Ship Target Dummies (3x Each Class) & Gate Showcase
"
				+ "HUB SHIELD: %s  •  DUMMY RESPAWN: %s
" % [
					("ON" if t_hub else "OFF"),
					("ON" if t_resp else "OFF")
				]
				+ "LOCK TURRET: %s  •  INFINITE AMMO: %s" % [
					("ON" if t_turret else "OFF"),
					("ON" if t_ammo else "OFF")
				]
			)


func _format_limit_time(seconds_val: int) -> String:
	if seconds_val <= 0:
		return "UNLIMITED"
	return "%d MIN" % roundi(float(seconds_val) / 60.0)


func _build_embedded_options_menu() -> void:
	_embedded_settings_menu = SETTINGS_MENU_SCENE.instantiate() as SettingsMenu
	if _embedded_settings_menu != null:
		_embedded_settings_menu.visible = false
		add_child(_embedded_settings_menu)


func _open_embedded_options_menu() -> void:
	if is_instance_valid(_embedded_settings_menu):
		_embedded_settings_menu.open()


func _build_session_settings_modal() -> void:
	_session_modal_backdrop = ColorRect.new()
	_session_modal_backdrop.name = "SessionSettingsBackdrop"
	_session_modal_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_session_modal_backdrop.color = Color(0.008, 0.016, 0.036, 0.94)
	_session_modal_backdrop.visible = false
	_session_modal_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_session_modal_backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_session_modal_backdrop.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(760.0, 520.0)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.022, 0.052, 0.098, 0.98)
	style.border_color = Color(0.18, 0.84, 1.0, 0.92)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 26.0
	style.content_margin_top = 22.0
	style.content_margin_right = 26.0
	style.content_margin_bottom = 22.0
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title: Label = Label.new()
	title.text = "MATCH & SESSION SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.22, 0.90, 1.0))
	vbox.add_child(title)

	# Active Match Mode row
	var active_mode_box: VBoxContainer = VBoxContainer.new()
	vbox.add_child(active_mode_box)
	_add_session_selector_row(
		active_mode_box,
		"Active Session Mode",
		"game_mode",
		true
	)

	vbox.add_child(HSeparator.new())

	# Mode Tabs (Deathmatch / Race / Test Environment)
	var tab_row: HBoxContainer = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	vbox.add_child(tab_row)

	var tab_names: Array[String] = [
		"DEATHMATCH RULES",
		"RACE RULES",
		"TEST ENV RULES"
	]
	for t_idx: int in range(tab_names.size()):
		var t_btn: Button = Button.new()
		t_btn.text = tab_names[t_idx]
		t_btn.toggle_mode = true
		t_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_btn.custom_minimum_size = Vector2(0.0, 38.0)
		t_btn.pressed.connect(_select_session_tab.bind(t_idx as SessionTab))
		tab_row.add_child(t_btn)
		_session_tab_buttons.append(t_btn)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(700.0, 260.0)
	vbox.add_child(scroll)

	var scroll_vbox: VBoxContainer = VBoxContainer.new()
	scroll_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(scroll_vbox)

	# Tab 0: DEATHMATCH
	var dm_box: VBoxContainer = VBoxContainer.new()
	dm_box.add_theme_constant_override("separation", 9)
	scroll_vbox.add_child(dm_box)
	_add_session_selector_row(dm_box, "Match Time Limit", "dm_time_limit_sec")
	_add_session_selector_row(dm_box, "Kill Limit (Victory Target)", "dm_kill_limit")
	_add_session_selector_row(dm_box, "Spawn Protection Duration", "dm_spawn_protection_sec")
	_add_session_selector_row(dm_box, "Inner Sphere Moon Density", "dm_moon_density")
	_add_session_selector_row(dm_box, "Inner Sphere Power-Up Gates", "dm_powerup_gates_enabled")

	# Tab 1: RACE
	var race_box: VBoxContainer = VBoxContainer.new()
	race_box.add_theme_constant_override("separation", 9)
	scroll_vbox.add_child(race_box)
	_add_session_selector_row(race_box, "Checkpoints per Lap", "race_checkpoint_count")
	_add_session_selector_row(race_box, "Race Time Limit", "race_time_limit_sec")
	_add_session_selector_row(race_box, "Combat Weapons in Race", "race_weapons_enabled")
	_add_session_selector_row(race_box, "Sector Moon Density", "race_moon_density")
	_add_session_selector_row(race_box, "Inner Power-Up Gates", "race_powerup_gates_enabled")

	# Tab 2: TEST ENVIRONMENT
	var test_box: VBoxContainer = VBoxContainer.new()
	test_box.add_theme_constant_override("separation", 9)
	scroll_vbox.add_child(test_box)
	_add_session_selector_row(test_box, "Central Spawn Hub Protection", "test_hub_protection")
	_add_session_selector_row(test_box, "Auto-Respawn Destroyed Ship Dummies", "test_dummy_auto_respawn")
	_add_session_selector_row(test_box, "Missile Lock Practice Turret", "test_lock_turret_enabled")
	_add_session_selector_row(test_box, "Infinite Missiles & Instant Flares", "test_infinite_ammo")

	_session_tab_boxes = [dm_box, race_box, test_box]

	_session_hint_label = Label.new()
	_session_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_session_hint_label.add_theme_font_size_override("font_size", 12)
	_session_hint_label.add_theme_color_override("font_color", Color(0.60, 0.78, 0.90))
	vbox.add_child(_session_hint_label)

	var footer: HBoxContainer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	vbox.add_child(footer)

	_session_apply_button = Button.new()
	_session_apply_button.text = "APPLY SESSION SETTINGS"
	_session_apply_button.custom_minimum_size = Vector2(230.0, 40.0)
	_session_apply_button.pressed.connect(_on_apply_session_settings_pressed)
	footer.add_child(_session_apply_button)

	_session_reset_button = Button.new()
	_session_reset_button.text = "RESET DEFAULTS"
	_session_reset_button.custom_minimum_size = Vector2(165.0, 40.0)
	_session_reset_button.pressed.connect(_on_reset_session_defaults_pressed)
	footer.add_child(_session_reset_button)

	var close_btn: Button = Button.new()
	close_btn.text = "CLOSE"
	close_btn.custom_minimum_size = Vector2(140.0, 40.0)
	close_btn.pressed.connect(_close_session_settings_modal)
	footer.add_child(close_btn)


func _add_session_selector_row(
	parent_box: VBoxContainer,
	title_text: String,
	setting_key: String,
	highlight_title: bool = false
) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent_box.add_child(row)

	var title_lbl: Label = Label.new()
	title_lbl.text = title_text
	title_lbl.custom_minimum_size = Vector2(290.0, 0.0)
	if highlight_title:
		title_lbl.add_theme_color_override("font_color", Color(1.0, 0.76, 0.24))
		title_lbl.add_theme_font_size_override("font_size", 16)
	row.add_child(title_lbl)

	var prev_btn: Button = Button.new()
	prev_btn.text = "<"
	prev_btn.custom_minimum_size = Vector2(42.0, 34.0)
	prev_btn.pressed.connect(_cycle_staged_session_value.bind(setting_key, -1))
	row.add_child(prev_btn)
	_session_control_buttons.append(prev_btn)

	var val_lbl: Label = Label.new()
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 15 if highlight_title else 14)
	row.add_child(val_lbl)
	_session_value_labels[setting_key] = val_lbl

	var next_btn: Button = Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(42.0, 34.0)
	next_btn.pressed.connect(_cycle_staged_session_value.bind(setting_key, 1))
	row.add_child(next_btn)
	_session_control_buttons.append(next_btn)


func _open_session_settings_modal() -> void:
	_staged_session = _get_active_session_dict()
	var gm: int = clampi(int(_staged_session.get("game_mode", 1)), 0, 2)
	match gm:
		SettingsManager.GameMode.DEATHMATCH:
			_select_session_tab(SessionTab.DEATHMATCH)
		SettingsManager.GameMode.RACE:
			_select_session_tab(SessionTab.RACE)
		_:
			_select_session_tab(SessionTab.TEST_ENV)
	_refresh_session_modal_ui()
	_session_modal_backdrop.visible = true


func _close_session_settings_modal() -> void:
	if is_instance_valid(_session_modal_backdrop):
		_session_modal_backdrop.visible = false
	if is_instance_valid(_session_settings_button):
		_session_settings_button.grab_focus()


func _select_session_tab(tab: SessionTab) -> void:
	_session_tab = tab
	for idx: int in range(_session_tab_boxes.size()):
		var active: bool = idx == int(tab)
		_session_tab_boxes[idx].visible = active
		if idx < _session_tab_buttons.size():
			_session_tab_buttons[idx].set_pressed_no_signal(active)


func _cycle_staged_session_value(key: String, direction: int) -> void:
	if not _is_host_editable():
		return
	match key:
		"game_mode":
			var gm: int = posmod(int(_staged_session.get("game_mode", 1)) + direction, 3)
			_staged_session["game_mode"] = gm
			match gm:
				SettingsManager.GameMode.DEATHMATCH:
					_select_session_tab(SessionTab.DEATHMATCH)
				SettingsManager.GameMode.RACE:
					_select_session_tab(SessionTab.RACE)
				_:
					_select_session_tab(SessionTab.TEST_ENV)
		"dm_time_limit_sec":
			_cycle_array_option("dm_time_limit_sec", SettingsManager.DM_TIME_LIMIT_OPTIONS, direction)
		"dm_kill_limit":
			_cycle_array_option("dm_kill_limit", SettingsManager.DM_KILL_LIMIT_OPTIONS, direction)
		"dm_spawn_protection_sec":
			var opts: Array[float] = SettingsManager.DM_SPAWN_PROTECTION_OPTIONS
			var cur_f: float = float(_staged_session.get("dm_spawn_protection_sec", 3.0))
			var best_idx: int = 0
			for i: int in range(opts.size()):
				if is_equal_approx(opts[i], cur_f):
					best_idx = i
					break
			_staged_session["dm_spawn_protection_sec"] = opts[posmod(best_idx + direction, opts.size())]
		"dm_moon_density":
			_staged_session["dm_moon_density"] = posmod(int(_staged_session.get("dm_moon_density", 1)) + direction, 3)
		"race_checkpoint_count":
			_cycle_array_option("race_checkpoint_count", SettingsManager.RACE_CHECKPOINT_OPTIONS, direction)
		"race_time_limit_sec":
			_cycle_array_option("race_time_limit_sec", SettingsManager.RACE_TIME_LIMIT_OPTIONS, direction)
		"race_moon_density":
			_staged_session["race_moon_density"] = posmod(int(_staged_session.get("race_moon_density", 1)) + direction, 3)
		_:
			_staged_session[key] = not bool(_staged_session.get(key, false))
	_refresh_session_modal_ui()


func _cycle_array_option(key: String, options: Array[int], direction: int) -> void:
	var current_val: int = int(_staged_session.get(key, options[0]))
	var idx: int = options.find(current_val)
	if idx < 0:
		idx = 0
	_staged_session[key] = options[posmod(idx + direction, options.size())]


func _refresh_session_modal_ui() -> void:
	var editable: bool = _is_host_editable()
	var active_cfg: Dictionary = _get_active_session_dict()

	for btn: Button in _session_control_buttons:
		btn.disabled = not editable
		btn.visible = editable
	if is_instance_valid(_session_apply_button):
		_session_apply_button.visible = editable
	if is_instance_valid(_session_reset_button):
		_session_reset_button.visible = editable
	if is_instance_valid(_session_hint_label):
		_session_hint_label.text = (
			"Host can configure all modes. Changing mode or sector layout automatically rebuilds the arena."
			if editable
			else "Session rules are controlled by the Host in the pre-match lobby."
		)

	_set_session_lbl("game_mode", GAME_MODE_TITLES[clampi(int(_staged_session.get("game_mode", 1)), 0, 2)], active_cfg)
	_set_session_lbl("dm_time_limit_sec", _format_limit_time(int(_staged_session.get("dm_time_limit_sec", 600))), active_cfg)
	var dk: int = int(_staged_session.get("dm_kill_limit", 10))
	_set_session_lbl("dm_kill_limit", "UNLIMITED" if dk <= 0 else "%d KILLS" % dk, active_cfg)
	var dp: float = float(_staged_session.get("dm_spawn_protection_sec", 3.0))
	_set_session_lbl("dm_spawn_protection_sec", "OFF" if dp <= 0.01 else "%.1f SECONDS" % dp, active_cfg)
	_set_session_lbl("dm_moon_density", MOON_DENSITY_LABELS[clampi(int(_staged_session.get("dm_moon_density", 1)), 0, 2)], active_cfg)
	_set_session_lbl("dm_powerup_gates_enabled", "ENABLED" if bool(_staged_session.get("dm_powerup_gates_enabled", true)) else "DISABLED", active_cfg)

	_set_session_lbl("race_checkpoint_count", "%d CHECKPOINTS" % int(_staged_session.get("race_checkpoint_count", 6)), active_cfg)
	_set_session_lbl("race_time_limit_sec", _format_limit_time(int(_staged_session.get("race_time_limit_sec", 0))), active_cfg)
	_set_session_lbl("race_weapons_enabled", "ENABLED" if bool(_staged_session.get("race_weapons_enabled", true)) else "DISABLED", active_cfg)
	_set_session_lbl("race_moon_density", MOON_DENSITY_LABELS[clampi(int(_staged_session.get("race_moon_density", 1)), 0, 2)], active_cfg)
	_set_session_lbl("race_powerup_gates_enabled", "ENABLED" if bool(_staged_session.get("race_powerup_gates_enabled", true)) else "DISABLED", active_cfg)

	_set_session_lbl("test_hub_protection", "ENABLED" if bool(_staged_session.get("test_hub_protection", true)) else "DISABLED", active_cfg)
	_set_session_lbl("test_dummy_auto_respawn", "ENABLED" if bool(_staged_session.get("test_dummy_auto_respawn", true)) else "DISABLED", active_cfg)
	_set_session_lbl("test_lock_turret_enabled", "ENABLED" if bool(_staged_session.get("test_lock_turret_enabled", true)) else "DISABLED", active_cfg)
	_set_session_lbl("test_infinite_ammo", "ENABLED" if bool(_staged_session.get("test_infinite_ammo", false)) else "DISABLED", active_cfg)


func _set_session_lbl(key: String, text_val: String, active_cfg: Dictionary) -> void:
	var lbl: Label = _session_value_labels.get(key) as Label
	if not is_instance_valid(lbl):
		return
	lbl.text = text_val
	var dirty: bool = _staged_session.get(key) != active_cfg.get(key)
	lbl.add_theme_color_override(
		"font_color",
		Color(1.0, 0.74, 0.24) if dirty else Color(0.22, 0.92, 1.0)
	)


func _on_reset_session_defaults_pressed() -> void:
	if not _is_host_editable():
		return
	var current_gm: int = int(_staged_session.get("game_mode", int(SettingsManager.selected_game_mode)))
	SettingsManager.reset_session_defaults()
	_staged_session = SettingsManager.build_session_config_dict()
	_staged_session["game_mode"] = current_gm
	_refresh_session_modal_ui()


func _on_apply_session_settings_pressed() -> void:
	if not _is_host_editable():
		return
	var applied_copy: Dictionary = _staged_session.duplicate(true)
	NetworkManager.apply_host_session_config(applied_copy)
	session_settings_applied.emit(applied_copy)
	_refresh_briefing_header()
	_close_session_settings_modal()


func _make_glass_panel() -> PanelContainer:
	return PanelContainer.new()


func _update_roster(_states: Dictionary) -> void:
	if not is_instance_valid(_roster_list):
		return
	for child: Node in _roster_list.get_children():
		child.queue_free()

	var peer_ids: Array[int] = []
	for peer_id_value: Variant in NetworkManager.player_names.keys():
		peer_ids.append(int(peer_id_value))
	var local_peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if not peer_ids.has(local_peer_id):
		peer_ids.append(local_peer_id)
	peer_ids.sort()

	for peer_id: int in peer_ids:
		var row: HBoxContainer = HBoxContainer.new()
		_roster_list.add_child(row)

		var name_label: Label = Label.new()
		name_label.text = NetworkManager.get_player_name(peer_id)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)

		var ship_index: int = NetworkManager.get_peer_ship_index(peer_id)
		var archetype: ShipArchetype = SettingsManager.get_ship_archetype(ship_index)
		var ship_label: Label = Label.new()
		ship_label.text = "[T%d] %s" % [archetype.tier, archetype.display_name]
		ship_label.modulate = Color(0.6, 0.8, 1.0)
		row.add_child(ship_label)

		if _is_respawn_mode:
			var stats: Dictionary = NetworkManager.player_scores.get(peer_id, {}) as Dictionary
			var kd_lbl: Label = Label.new()
			kd_lbl.text = "  %dK / %dD" % [int(stats.get("kills", 0)), int(stats.get("deaths", 0))]
			kd_lbl.modulate = Color(1.0, 0.78, 0.30)
			row.add_child(kd_lbl)
		else:
			var ready_label: Label = Label.new()
			var is_ready: bool = bool(NetworkManager.player_ready_states.get(peer_id, false))
			ready_label.text = "  READY" if is_ready else "  NOT READY"
			ready_label.modulate = Color(0.35, 1.0, 0.72) if is_ready else Color(0.68, 0.72, 0.8)
			row.add_child(ready_label)

	if is_instance_valid(_ready_button) and not _is_respawn_mode:
		var is_ready: bool = bool(NetworkManager.player_ready_states.get(local_peer_id, false))
		_ready_button.text = "NOT READY" if is_ready else "READY"

	_update_ship_buttons()
	_update_session_button_caption()


func _on_player_list_changed(_peer_id: int) -> void:
	_update_roster(NetworkManager.player_ready_states)


func _on_ship_selected(index: int) -> void:
	SettingsManager.set_selected_ship_index(index)
	NetworkManager._register_ship_selection.rpc(SettingsManager.selected_ship_index)
	_update_ship_preview(SettingsManager.selected_ship_index)
	_update_roster(NetworkManager.player_ready_states)


func _update_ship_preview(index: int) -> void:
	var selected_index: int = SettingsManager.clamp_ship_index(index)
	var archetype: ShipArchetype = SettingsManager.get_ship_archetype(selected_index)
	_ship_name_label.text = "TIER %d // %s" % [
		archetype.tier,
		archetype.display_name.to_upper()
	]
	_role_label.text = archetype.role_description
	var ratings: Array[int] = [
		archetype.agility_rating,
		archetype.speed_rating,
		archetype.durability_rating
	]
	for stat_index: int in range(_stat_bars.size()):
		_stat_bars[stat_index].value = float(ratings[stat_index])
		_stat_value_labels[stat_index].text = str(ratings[stat_index])

	if is_instance_valid(_preview_model):
		_preview_pivot.remove_child(_preview_model)
		_preview_model.queue_free()
	var preview_scene_index: int = clampi(
		archetype.visual_variant_index,
		0,
		SHIP_PREVIEW_SCENES.size() - 1
	)
	_preview_model = SHIP_PREVIEW_SCENES[preview_scene_index].instantiate() as Node3D
	if _preview_model == null:
		push_error("MatchLobbyOverlay: Ship preview scene root must be Node3D.")
		return
	_preview_model.name = "ShipPreviewModel"
	_preview_model.scale = Vector3.ONE
	_preview_pivot.add_child(_preview_model)


func _update_ship_buttons() -> void:
	for index: int in range(_ship_buttons.size()):
		_ship_buttons[index].button_pressed = index == SettingsManager.selected_ship_index


func _on_ready_pressed() -> void:
	if _is_respawn_mode:
		respawn_requested.emit(SettingsManager.selected_ship_index)
		return
	if multiplayer.has_multiplayer_peer():
		NetworkManager.toggle_ready.rpc()
	else:
		NetworkManager.toggle_ready()


func _on_leave_pressed() -> void:
	leave_to_menu_requested.emit()


func set_countdown(seconds: int) -> void:
	if seconds > 0:
		_countdown_label.text = "LAUNCHING IN %d..." % seconds
		_countdown_label.modulate = Color.ORANGE
	else:
		_countdown_label.text = ""
