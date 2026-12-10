class_name MatchLobbyOverlay
extends CanvasLayer

signal respawn_requested(ship_index: int)
signal leave_to_menu_requested()

const SHIP_PREVIEW_SCENES: Array[PackedScene] = [
	preload("res://Assets/Models/ship_1.glb"),
	preload("res://Assets/Models/ship_2.glb"),
	preload("res://Assets/Models/ship_3.glb")
]
const SHIP_STAT_NAMES: Array[String] = ["AGILITY", "SPEED", "DURABILITY"]

var _root_control: Control = null
var _roster_list: VBoxContainer = null
var _ready_button: Button = null
var _ship_buttons: Array[Button] = []
var _countdown_label: Label = null
var _ship_name_label: Label = null
var _role_label: Label = null
var _stat_bars: Array[ProgressBar] = []
var _stat_value_labels: Array[Label] = []
var _preview_viewport: SubViewport = null
var _preview_pivot: Node3D = null
var _preview_model: Node3D = null
var _current_preview_ship_index: int = -1
var _is_respawn_mode: bool = false
var _roster_dirty: bool = false


func _ready() -> void:
	layer = 105
	_build_ui()
	visibility_changed.connect(_on_visibility_changed)
	NetworkManager.ready_states_updated.connect(_update_roster)
	NetworkManager.scores_updated.connect(_update_roster)
	NetworkManager.player_connected.connect(_on_player_list_changed)
	NetworkManager.player_disconnected.connect(_on_player_list_changed)
	_update_roster(NetworkManager.player_ready_states)
	_update_ship_preview(SettingsManager.selected_ship_index)
	_apply_overlay_active_state(visible)


func _process(delta: float) -> void:
	if is_instance_valid(_preview_pivot):
		_preview_pivot.rotate_y(0.35 * delta)


func _on_visibility_changed() -> void:
	_apply_overlay_active_state(visible)


func _apply_overlay_active_state(active: bool) -> void:
	set_process(active)
	if is_instance_valid(_root_control):
		_root_control.visible = active
		_root_control.mouse_filter = (
			Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
		)
	if is_instance_valid(_preview_viewport):
		_preview_viewport.render_target_update_mode = (
			SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
		)
	if active and _roster_dirty:
		_update_roster(NetworkManager.player_ready_states)


func set_respawn_mode(enabled: bool) -> void:
	_is_respawn_mode = enabled
	if _ready_button != null:
		_ready_button.text = "RESPAWN" if enabled else "READY"
	if _countdown_label != null:
		_countdown_label.visible = not enabled


func close_for_flight(flight_hud: FlightHUD) -> void:
	visible = false
	_apply_overlay_active_state(false)
	set_respawn_mode(false)
	if is_instance_valid(flight_hud):
		flight_hud.release_flight_ui_focus()


func _build_ui() -> void:
	_root_control = Control.new()
	_root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_control.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root_control)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_top", 42)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_bottom", 42)
	_root_control.add_child(margin)

	var layout: HBoxContainer = HBoxContainer.new()
	layout.add_theme_constant_override("separation", 22)
	margin.add_child(layout)

	_build_roster_panel(layout)
	_build_preview_panel(layout)
	_build_controls_panel(layout)


func _build_roster_panel(layout: HBoxContainer) -> void:
	var roster_panel: PanelContainer = _make_glass_panel()
	roster_panel.custom_minimum_size = Vector2(280.0, 0.0)
	roster_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(roster_panel)

	var roster_vbox: VBoxContainer = VBoxContainer.new()
	roster_vbox.add_theme_constant_override("separation", 14)
	roster_panel.add_child(roster_vbox)

	var roster_title: Label = Label.new()
	roster_title.text = "CONNECTED PILOTS"
	roster_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	roster_vbox.add_child(roster_title)

	_roster_list = VBoxContainer.new()
	_roster_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roster_list.custom_minimum_size = Vector2(0.0, 110.0)
	roster_vbox.add_child(_roster_list)

	_countdown_label = Label.new()
	_countdown_label.text = ""
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.add_theme_font_size_override("font_size", 26)
	roster_vbox.add_child(_countdown_label)


func _build_preview_panel(layout: HBoxContainer) -> void:
	var preview_panel: PanelContainer = _make_glass_panel()
	preview_panel.custom_minimum_size = Vector2(420.0, 0.0)
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(preview_panel)

	var preview_vbox: VBoxContainer = VBoxContainer.new()
	preview_vbox.add_theme_constant_override("separation", 8)
	preview_panel.add_child(preview_vbox)

	_ship_name_label = Label.new()
	_ship_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ship_name_label.add_theme_font_size_override("font_size", 25)
	preview_vbox.add_child(_ship_name_label)

	_role_label = Label.new()
	_role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_role_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_vbox.add_child(_role_label)

	var viewport_container: SubViewportContainer = SubViewportContainer.new()
	viewport_container.custom_minimum_size = Vector2(420.0, 320.0)
	viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	viewport_container.stretch = true
	preview_vbox.add_child(viewport_container)

	_preview_viewport = SubViewport.new()
	_preview_viewport.size = Vector2i(840, 640)
	_preview_viewport.own_world_3d = true
	_preview_viewport.transparent_bg = false
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport_container.add_child(_preview_viewport)

	var environment_node: WorldEnvironment = WorldEnvironment.new()
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.012, 0.025, 0.055, 1.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.30, 0.48, 0.7)
	environment.ambient_light_energy = 0.65
	environment_node.environment = environment
	_preview_viewport.add_child(environment_node)

	var camera: Camera3D = Camera3D.new()
	camera.position = Vector3(0.0, 0.2, 11.0)
	camera.current = true
	_preview_viewport.add_child(camera)
	camera.look_at(Vector3.ZERO)

	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-32.0, -35.0, 0.0)
	key_light.light_color = Color(0.55, 0.86, 1.0)
	key_light.light_energy = 2.2
	key_light.shadow_enabled = false
	_preview_viewport.add_child(key_light)

	var fill_light: DirectionalLight3D = DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-8.0, 145.0, 0.0)
	fill_light.light_color = Color(1.0, 0.48, 0.22)
	fill_light.light_energy = 0.8
	fill_light.shadow_enabled = false
	_preview_viewport.add_child(fill_light)

	_preview_pivot = Node3D.new()
	_preview_pivot.name = "ShipPreviewPivot"
	_preview_viewport.add_child(_preview_pivot)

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
	controls_panel.custom_minimum_size = Vector2(315.0, 0.0)
	layout.add_child(controls_panel)

	var controls_vbox: VBoxContainer = VBoxContainer.new()
	controls_vbox.add_theme_constant_override("separation", 13)
	controls_panel.add_child(controls_vbox)

	var ship_title: Label = Label.new()
	ship_title.text = "SELECT SHIP"
	ship_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls_vbox.add_child(ship_title)

	for i: int in range(3):
		var archetype: ShipArchetype = SettingsManager.get_ship_archetype(i)
		var button: Button = Button.new()
		button.text = "SHIP %d  /  %s" % [i + 1, archetype.display_name.to_upper()]
		button.toggle_mode = true
		button.pressed.connect(_on_ship_selected.bind(i))
		controls_vbox.add_child(button)
		_ship_buttons.append(button)

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	controls_vbox.add_child(spacer)

	_ready_button = Button.new()
	_ready_button.text = "READY"
	_ready_button.custom_minimum_size = Vector2(0.0, 56.0)
	_ready_button.pressed.connect(_on_ready_pressed)
	controls_vbox.add_child(_ready_button)

	var leave_button: Button = Button.new()
	leave_button.text = "LEAVE TO MENU"
	leave_button.pressed.connect(_on_leave_pressed)
	controls_vbox.add_child(leave_button)

	_update_ship_buttons()


func _make_glass_panel() -> PanelContainer:
	return PanelContainer.new()


func _update_roster(_states: Dictionary) -> void:
	if not visible:
		_roster_dirty = true
		return
	if not is_instance_valid(_roster_list):
		return
	_roster_dirty = false
	for child: Node in _roster_list.get_children():
		child.queue_free()

	var peer_ids: Array[int] = []
	for peer_id_value: Variant in NetworkManager.player_names.keys():
		peer_ids.append(int(peer_id_value))
	var local_peer_id: int = (
		multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	)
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
		ship_label.text = archetype.display_name
		ship_label.modulate = Color(0.6, 0.8, 1.0)
		row.add_child(ship_label)

		var ready_label: Label = Label.new()
		var is_ready: bool = bool(NetworkManager.player_ready_states.get(peer_id, false))
		ready_label.text = "READY" if is_ready else "NOT READY"
		ready_label.modulate = (
			Color(0.35, 1.0, 0.72) if is_ready else Color(0.68, 0.72, 0.8)
		)
		row.add_child(ready_label)

	if is_instance_valid(_ready_button) and not _is_respawn_mode:
		var is_local_ready: bool = bool(
			NetworkManager.player_ready_states.get(local_peer_id, false)
		)
		_ready_button.text = "NOT READY" if is_local_ready else "READY"

	_update_ship_buttons()


func _on_player_list_changed(_peer_id: int) -> void:
	_update_roster(NetworkManager.player_ready_states)


func _on_ship_selected(index: int) -> void:
	SettingsManager.selected_ship_index = clampi(index, 0, 2)
	NetworkManager._register_ship_selection.rpc(SettingsManager.selected_ship_index)
	_update_ship_preview(SettingsManager.selected_ship_index)
	_update_roster(NetworkManager.player_ready_states)


func _update_ship_preview(index: int) -> void:
	var selected_index: int = clampi(index, 0, 2)
	var archetype: ShipArchetype = SettingsManager.get_ship_archetype(selected_index)
	_ship_name_label.text = archetype.display_name.to_upper()
	_role_label.text = archetype.role_description
	var ratings: Array[int] = [
		archetype.agility_rating,
		archetype.speed_rating,
		archetype.durability_rating
	]
	for stat_index: int in range(_stat_bars.size()):
		_stat_bars[stat_index].value = float(ratings[stat_index])
		_stat_value_labels[stat_index].text = str(ratings[stat_index])

	if _current_preview_ship_index == selected_index and is_instance_valid(_preview_model):
		return
	_current_preview_ship_index = selected_index

	if is_instance_valid(_preview_model):
		_preview_pivot.remove_child(_preview_model)
		_preview_model.queue_free()
	_preview_model = SHIP_PREVIEW_SCENES[selected_index].instantiate() as Node3D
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
	NetworkManager.toggle_ready.rpc()


func _on_leave_pressed() -> void:
	leave_to_menu_requested.emit()


func set_countdown(seconds: int) -> void:
	if seconds > 0:
		_countdown_label.text = "LAUNCHING IN %d..." % seconds
		_countdown_label.modulate = Color.ORANGE
	else:
		_countdown_label.text = ""