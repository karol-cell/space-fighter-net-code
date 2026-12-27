class_name SettingsMenu
extends Control

## Three-tab settings panel:
## 1. CONTROLS & AXES (Mouse Virtual Joystick & FPV Mode 2 Gamepad)
## 2. DISPLAY & GRAPHICS (Window/Resolution/FPS/FOV/Shake + Staged 3D Quality & Performance)
## 3. KEYBINDS (Dual Keyboard/Mouse & Controller Action Mappings)

signal closed

enum SettingsTab { CONTROLS, GRAPHICS, HUD, KEYBINDS }

enum GraphicsSetting {
	WINDOW_MODE,
	RESOLUTION,
	FPS_LIMIT,
	QUALITY_PRESET,
	RENDER_SCALE,
	SHADOWS,
	GI_SDFGI,
	REFLECTIONS,
	GLOW,
	ANTI_ALIASING,
	SKYBOX,
	PARTICLES
}

const TAB_TITLES: Array[String] = [
	"CONTROLS & AXES",
	"DISPLAY & GRAPHICS",
	"HUD",
	"KEYBINDS"
]
const GRAPHICS_WINDOW_MODE_LABELS: Array[String] = ["WINDOWED", "FULLSCREEN", "BORDERLESS"]
const QUALITY_PRESET_LABELS: Array[String] = [
	"POTATO",
	"MEDIUM",
	"HIGH",
	"ULTRA",
	"CUSTOM"
]
const RENDER_SCALE_LABELS: Array[String] = ["50%", "67%", "75%", "85%", "100%"]
const SHADOWS_LABELS: Array[String] = ["OFF", "LOW", "MEDIUM", "HIGH"]
const ON_OFF_LABELS: Array[String] = ["OFF", "ON"]
const REFLECTIONS_LABELS: Array[String] = ["OFF", "MEDIUM", "HIGH"]
const GLOW_LABELS: Array[String] = ["OFF", "LOW", "HIGH"]
const AA_LABELS: Array[String] = ["OFF", "FXAA", "MSAA 2X", "MSAA 4X"]
const LOW_MED_HIGH_LABELS: Array[String] = ["LOW", "MEDIUM", "HIGH"]

const COLOR_ACTIVE_VALUE: Color = Color(0.2, 0.9, 1.0)
const COLOR_PENDING_VALUE: Color = Color(1.0, 0.72, 0.24)
const COLOR_SECTION_HEADER: Color = Color(0.2, 0.85, 1.0)

@onready var chk_invert_mouse_pitch: CheckBox = %ChkInvertMousePitch
@onready var chk_mouse_x_mode: CheckBox = %ChkMouseXMode
@onready var sld_mouse_sens: HSlider = %SldMouseSens
@onready var lbl_mouse_sens: Label = %LblMouseSens
@onready var sld_mouse_expo: HSlider = %SldMouseExpo
@onready var lbl_mouse_expo: Label = %LblMouseExpo
@onready var sld_mouse_deadzone: HSlider = %SldMouseDeadzone
@onready var lbl_mouse_deadzone: Label = %LblMouseDeadzone
@onready var sld_mouse_spring: HSlider = %SldMouseSpring
@onready var lbl_mouse_spring: Label = %LblMouseSpring

@onready var chk_invert_gamepad_pitch: CheckBox = %ChkInvertGamepadPitch
@onready var chk_invert_yaw: CheckBox = %ChkInvertYaw
@onready var chk_invert_roll: CheckBox = %ChkInvertRoll
@onready var sld_gamepad_sens: HSlider = %SldGamepadSens
@onready var lbl_gamepad_sens: Label = %LblGamepadSens
@onready var sld_gamepad_deadzone: HSlider = %SldGamepadDeadzone
@onready var lbl_gamepad_deadzone: Label = %LblGamepadDeadzone
@onready var sld_gamepad_expo: HSlider = %SldGamepadExpo
@onready var lbl_gamepad_expo: Label = %LblGamepadExpo

@onready var sld_base_fov: HSlider = %SldBaseFov
@onready var lbl_base_fov: Label = %LblBaseFov
@onready var sld_shake_scale: HSlider = %SldShakeScale
@onready var lbl_shake_scale: Label = %LblShakeScale

@onready var panel_container: PanelContainer = $CenterContainer/PanelContainer
@onready var main_vbox: VBoxContainer = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer
@onready var scroll_container: ScrollContainer = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ScrollContainer
@onready var settings_content: VBoxContainer = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/SettingsContent
@onready var button_row: HBoxContainer = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ButtonRow
@onready var btn_reset: Button = %BtnReset
@onready var btn_close: Button = %BtnClose

var _current_tab: SettingsTab = SettingsTab.CONTROLS
var _tab_buttons: Array[Button] = []
var _tab_containers: Array[VBoxContainer] = []
var _tab_controls: VBoxContainer = null
var _tab_graphics: VBoxContainer = null
var _tab_hud: VBoxContainer = null
var _tab_keybinds: VBoxContainer = null
var _hud_checkboxes: Dictionary = {}

var _sld_mouse_sens_h: HSlider = null
var _lbl_mouse_sens_h: Label = null
var _sld_mouse_sens_v: HSlider = null
var _lbl_mouse_sens_v: Label = null

var _pending_window_mode: int = SettingsManager.DEFAULT_WINDOW_MODE
var _pending_resolution: Vector2i = SettingsManager.DEFAULT_RESOLUTION
var _pending_fps_limit: int = SettingsManager.DEFAULT_FPS_LIMIT
var _pending_quality_preset: int = SettingsManager.QUALITY_PRESET_MEDIUM
var _pending_render_scale_index: int = 3
var _pending_shadows_quality: int = SettingsManager.SHADOWS_LOW
var _pending_gi_sdfgi_enabled: bool = false
var _pending_reflections_quality: int = SettingsManager.REFLECTIONS_OFF
var _pending_glow_quality: int = SettingsManager.GLOW_LOW
var _pending_aa_mode: int = SettingsManager.AA_FXAA
var _pending_sky_quality: int = SettingsManager.SKY_MEDIUM
var _pending_particles_quality: int = SettingsManager.PARTICLES_MEDIUM

var _graphics_value_labels: Dictionary = {}
var _graphics_status_label: Label = null
var _btn_apply_graphics: Button = null
var _graphics_counter_toggle: CheckButton = null
var _rcs_thrusters_toggle: CheckButton = null
var _space_dust_toggle: CheckButton = null

var _previous_focus_owner: Control = null
var _binding_buttons: Array[Button] = []
var _binding_button_actions: Array[String] = []
var _binding_button_controller_slots: Array[bool] = []
var _rebinding_action: String = ""
var _rebinding_controller_slot: bool = false
var _rebinding_button: Button = null


func _ready() -> void:
	_sync_pending_graphics_from_active()
	_build_tabbed_layout()
	_connect_signals()
	SettingsManager.settings_changed.connect(_update_ui_from_settings)
	_update_ui_from_settings()
	_select_tab(SettingsTab.CONTROLS, false)


func open() -> void:
	_previous_focus_owner = get_viewport().gui_get_focus_owner()
	_sync_pending_graphics_from_active()
	_update_graphics_controls_ui()
	visible = true
	_configure_menu_focus()
	if int(_current_tab) < _tab_buttons.size() and is_instance_valid(_tab_buttons[int(_current_tab)]):
		_tab_buttons[int(_current_tab)].grab_focus()
	else:
		chk_invert_mouse_pitch.grab_focus()


func close() -> void:
	if not _rebinding_action.is_empty():
		_cancel_rebinding()
	_sync_pending_graphics_from_active()
	_update_graphics_controls_ui()
	visible = false
	closed.emit()
	if is_instance_valid(_previous_focus_owner) and _previous_focus_owner.is_visible_in_tree():
		_previous_focus_owner.grab_focus()
	_previous_focus_owner = null


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _rebinding_action.is_empty():
		return

	if event is InputEventJoypadButton:
		var joy_btn: InputEventJoypadButton = event as InputEventJoypadButton
		if joy_btn.pressed and joy_btn.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_cycle_tab(-1)
			get_viewport().set_input_as_handled()
			return
		if joy_btn.pressed and joy_btn.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			_cycle_tab(1)
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not visible or _rebinding_action.is_empty():
		return

	if event is InputEventKey and _is_escape_pressed(event as InputEventKey):
		_cancel_rebinding()
		get_viewport().set_input_as_handled()
		return

	var binding_event: InputEvent = null
	if _rebinding_controller_slot:
		if event is InputEventJoypadButton:
			var joypad_button: InputEventJoypadButton = event as InputEventJoypadButton
			if joypad_button.pressed:
				binding_event = joypad_button
		elif event is InputEventJoypadMotion:
			var joypad_motion: InputEventJoypadMotion = event as InputEventJoypadMotion
			if absf(joypad_motion.axis_value) >= 0.6:
				binding_event = joypad_motion
	else:
		if event is InputEventKey:
			var key_event: InputEventKey = event as InputEventKey
			if key_event.pressed and not key_event.echo:
				binding_event = key_event
		elif event is InputEventMouseButton:
			var mouse_event: InputEventMouseButton = event as InputEventMouseButton
			if mouse_event.pressed:
				binding_event = mouse_event

	if binding_event == null:
		return
	var action_name: String = _rebinding_action
	var controller_slot: bool = _rebinding_controller_slot
	_rebinding_action = ""
	_rebinding_button = null
	SettingsManager.set_action_binding(action_name, controller_slot, binding_event)
	_update_binding_buttons()
	get_viewport().set_input_as_handled()


func _build_tabbed_layout() -> void:
	if is_instance_valid(panel_container):
		panel_container.custom_minimum_size = Vector2(840.0, 610.0)
	if is_instance_valid(scroll_container):
		scroll_container.custom_minimum_size = Vector2(780.0, 410.0)

	var tab_bar_row: HBoxContainer = HBoxContainer.new()
	tab_bar_row.name = "TabBarRow"
	tab_bar_row.add_theme_constant_override("separation", 10)
	main_vbox.add_child(tab_bar_row)
	main_vbox.move_child(tab_bar_row, scroll_container.get_index())

	for tab_idx: int in range(TAB_TITLES.size()):
		var tab_btn: Button = Button.new()
		tab_btn.name = "TabButton%d" % tab_idx
		tab_btn.text = TAB_TITLES[tab_idx]
		tab_btn.toggle_mode = true
		tab_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab_btn.custom_minimum_size = Vector2(0.0, 40.0)
		tab_btn.pressed.connect(_on_tab_button_pressed.bind(tab_idx as SettingsTab))
		tab_bar_row.add_child(tab_btn)
		_tab_buttons.append(tab_btn)

	var display_heading: Control = settings_content.get_node_or_null("DisplayHeading") as Control
	var base_fov_row: Control = settings_content.get_node_or_null("BaseFovRow") as Control
	var shake_scale_row: Control = settings_content.get_node_or_null("ShakeScaleRow") as Control
	var gamepad_heading: Control = settings_content.get_node_or_null("GamepadHeading") as Control

	var existing_children: Array[Node] = []
	for child: Node in settings_content.get_children():
		existing_children.append(child)

	_tab_controls = _make_tab_vbox("ControlsTab")
	_tab_graphics = _make_tab_vbox("DisplayGraphicsTab")
	_tab_hud = _make_tab_vbox("HudSettingsTab")
	_tab_keybinds = _make_tab_vbox("KeybindsTab")
	settings_content.add_child(_tab_controls)
	settings_content.add_child(_tab_graphics)
	settings_content.add_child(_tab_hud)
	settings_content.add_child(_tab_keybinds)
	_tab_containers = [_tab_controls, _tab_graphics, _tab_hud, _tab_keybinds]

	for node: Node in existing_children:
		if node == display_heading or node == base_fov_row or node == shake_scale_row:
			continue
		if node == gamepad_heading:
			_tab_controls.add_child(HSeparator.new())
		node.reparent(_tab_controls)

	_build_mouse_axis_sliders()
	_build_display_and_graphics_tab(display_heading, base_fov_row, shake_scale_row)
	_build_hud_tab()
	_build_keybind_controls()

	_graphics_status_label = Label.new()
	_graphics_status_label.name = "GraphicsStatusLabel"
	_graphics_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_graphics_status_label.add_theme_font_size_override("font_size", 12)
	main_vbox.add_child(_graphics_status_label)
	main_vbox.move_child(_graphics_status_label, button_row.get_index())

	_btn_apply_graphics = Button.new()
	_btn_apply_graphics.name = "BtnApplyGraphics"
	_btn_apply_graphics.text = "APPLY"
	_btn_apply_graphics.custom_minimum_size = Vector2(160.0, 38.0)
	_btn_apply_graphics.pressed.connect(_on_apply_graphics_pressed)
	button_row.add_child(_btn_apply_graphics)
	button_row.move_child(_btn_apply_graphics, 0)


func _make_tab_vbox(node_name: String) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.name = node_name
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 7)
	return box


func _on_tab_button_pressed(tab: SettingsTab) -> void:
	if not _rebinding_action.is_empty():
		_cancel_rebinding()
	_select_tab(tab, true)


func _cycle_tab(direction: int) -> void:
	if not _rebinding_action.is_empty():
		_cancel_rebinding()
	var next_idx: int = posmod(int(_current_tab) + direction, _tab_containers.size())
	_select_tab(next_idx as SettingsTab, true)


func _select_tab(tab: SettingsTab, grab_tab_focus: bool) -> void:
	_current_tab = tab
	for idx: int in range(_tab_containers.size()):
		var is_active: bool = idx == int(tab)
		_tab_containers[idx].visible = is_active
		if idx < _tab_buttons.size():
			var btn: Button = _tab_buttons[idx]
			btn.set_pressed_no_signal(is_active)
			btn.modulate = Color(1.0, 1.0, 1.0, 1.0) if is_active else Color(0.72, 0.82, 0.90, 0.85)
	if is_instance_valid(scroll_container):
		scroll_container.scroll_vertical = 0
	_update_graphics_controls_ui()
	_configure_menu_focus()
	if grab_tab_focus and int(tab) < _tab_buttons.size():
		_tab_buttons[int(tab)].grab_focus()


func _build_mouse_axis_sliders() -> void:
	var legacy_row: Control = sld_mouse_sens.get_parent() as Control
	var insert_index: int = 3
	if legacy_row != null:
		insert_index = legacy_row.get_index() + 1
		legacy_row.visible = false

	var h_pair: Array[Control] = _create_mouse_axis_row(
		"Horizontal mouse sensitivity",
		insert_index
	)
	_sld_mouse_sens_h = h_pair[0] as HSlider
	_lbl_mouse_sens_h = h_pair[1] as Label

	var v_pair: Array[Control] = _create_mouse_axis_row(
		"Vertical mouse sensitivity",
		insert_index + 1
	)
	_sld_mouse_sens_v = v_pair[0] as HSlider
	_lbl_mouse_sens_v = v_pair[1] as Label


func _create_mouse_axis_row(label_text: String, child_index: int) -> Array[Control]:
	var row: HBoxContainer = HBoxContainer.new()
	var title_label: Label = Label.new()
	title_label.text = label_text
	title_label.custom_minimum_size = Vector2(220.0, 0.0)
	row.add_child(title_label)

	var slider: HSlider = HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = 0.1
	slider.max_value = 3.0
	slider.step = 0.05
	row.add_child(slider)

	var value_label: Label = Label.new()
	value_label.custom_minimum_size = Vector2(64.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)

	_tab_controls.add_child(row)
	_tab_controls.move_child(row, child_index)
	return [slider, value_label]


func _build_display_and_graphics_tab(
	display_heading: Control,
	base_fov_row: Control,
	shake_scale_row: Control
) -> void:
	if display_heading != null:
		display_heading.reparent(_tab_graphics)
		if display_heading is Label:
			(display_heading as Label).text = "DISPLAY & CAMERA"
	else:
		_tab_graphics.add_child(_make_section_heading("DISPLAY & CAMERA"))

	_add_graphics_selector_row("Display Mode", GraphicsSetting.WINDOW_MODE)
	_add_graphics_selector_row("Resolution", GraphicsSetting.RESOLUTION)
	_add_graphics_selector_row("FPS Limit", GraphicsSetting.FPS_LIMIT)

	var counter_row: HBoxContainer = HBoxContainer.new()
	_tab_graphics.add_child(counter_row)
	var counter_title: Label = Label.new()
	counter_title.text = "Show FPS Counter"
	counter_title.custom_minimum_size = Vector2(235.0, 0.0)
	counter_row.add_child(counter_title)

	_graphics_counter_toggle = CheckButton.new()
	_graphics_counter_toggle.text = "OFF"
	_graphics_counter_toggle.toggled.connect(_on_fps_counter_toggled)
	counter_row.add_child(_graphics_counter_toggle)

	if base_fov_row != null:
		base_fov_row.reparent(_tab_graphics)
		var fov_title: Label = base_fov_row.get_node_or_null("BaseFovTitle") as Label
		if fov_title != null:
			fov_title.custom_minimum_size.x = 235.0
	if shake_scale_row != null:
		shake_scale_row.reparent(_tab_graphics)
		var shake_title: Label = shake_scale_row.get_node_or_null("ShakeScaleTitle") as Label
		if shake_title != null:
			shake_title.custom_minimum_size.x = 235.0

	_tab_graphics.add_child(HSeparator.new())
	_tab_graphics.add_child(_make_section_heading("3D GRAPHICS & PERFORMANCE"))

	var perf_hint: Label = Label.new()
	perf_hint.text = "For 30–60+ FPS on MacBooks / integrated GPUs, choose LOW preset or 50%–67% 3D Render Scale."
	perf_hint.add_theme_font_size_override("font_size", 12)
	perf_hint.add_theme_color_override("font_color", Color(0.58, 0.76, 0.88))
	_tab_graphics.add_child(perf_hint)

	_add_graphics_selector_row("Quality Preset", GraphicsSetting.QUALITY_PRESET)
	_add_graphics_selector_row("3D Render Scale", GraphicsSetting.RENDER_SCALE)
	_add_graphics_selector_row("Shadows", GraphicsSetting.SHADOWS)
	_add_graphics_selector_row("Global Illumination (SDFGI)", GraphicsSetting.GI_SDFGI)
	_add_graphics_selector_row("Reflections (SSR & Probe)", GraphicsSetting.REFLECTIONS)
	_add_graphics_selector_row("Glow & Bloom", GraphicsSetting.GLOW)
	_add_graphics_selector_row("Anti-Aliasing", GraphicsSetting.ANTI_ALIASING)
	_add_graphics_selector_row("Skybox & Nebula", GraphicsSetting.SKYBOX)
	_add_graphics_selector_row("Particles & Smoke", GraphicsSetting.PARTICLES)
	_rcs_thrusters_toggle = _add_graphics_instant_toggle("Rotation Air Jets (RCS Thrusters)", SettingsManager.rcs_thrusters_enabled, func(on: bool) -> void:
		SettingsManager.rcs_thrusters_enabled = on
		_rcs_thrusters_toggle.text = "ON" if on else "OFF"
		SettingsManager.save_settings()
	)
	_space_dust_toggle = _add_graphics_instant_toggle("Cockpit Air Dust & Speed Streaks", SettingsManager.cockpit_space_dust_enabled, func(on: bool) -> void:
		SettingsManager.cockpit_space_dust_enabled = on
		_space_dust_toggle.text = "ON" if on else "OFF"
		SettingsManager.save_settings()
	)


func _make_section_heading(title_text: String) -> Label:
	var heading: Label = Label.new()
	heading.text = title_text
	heading.add_theme_color_override("font_color", COLOR_SECTION_HEADER)
	heading.add_theme_font_size_override("font_size", 18)
	return heading


func _add_graphics_instant_toggle(title_text: String, initial_on: bool, cb: Callable) -> CheckButton:
	var row: HBoxContainer = HBoxContainer.new()
	_tab_graphics.add_child(row)
	var lbl: Label = Label.new()
	lbl.text = title_text
	lbl.custom_minimum_size = Vector2(235.0, 0.0)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var btn: CheckButton = CheckButton.new()
	btn.set_pressed_no_signal(initial_on)
	btn.text = "ON" if initial_on else "OFF"
	btn.toggled.connect(cb)
	row.add_child(btn)
	return btn


func _add_graphics_selector_row(
	title_text: String,
	setting_index: GraphicsSetting
) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_tab_graphics.add_child(row)

	var title_label: Label = Label.new()
	title_label.text = title_text
	title_label.custom_minimum_size = Vector2(235.0, 0.0)
	row.add_child(title_label)

	var previous_button: Button = Button.new()
	previous_button.text = "<"
	previous_button.custom_minimum_size = Vector2(42.0, 34.0)
	previous_button.pressed.connect(_cycle_pending_graphics_setting.bind(setting_index, -1))
	row.add_child(previous_button)

	var value_label: Label = Label.new()
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.add_theme_font_size_override("font_size", 14)
	row.add_child(value_label)
	_graphics_value_labels[setting_index] = value_label

	var next_button: Button = Button.new()
	next_button.text = ">"
	next_button.custom_minimum_size = Vector2(42.0, 34.0)
	next_button.pressed.connect(_cycle_pending_graphics_setting.bind(setting_index, 1))
	row.add_child(next_button)


func _sync_pending_graphics_from_active() -> void:
	_pending_window_mode = SettingsManager.window_mode
	_pending_resolution = SettingsManager.resolution
	_pending_fps_limit = SettingsManager.fps_limit
	_pending_quality_preset = SettingsManager.quality_preset
	_pending_render_scale_index = SettingsManager.render_scale_index
	_pending_shadows_quality = SettingsManager.shadows_quality
	_pending_gi_sdfgi_enabled = SettingsManager.gi_sdfgi_enabled
	_pending_reflections_quality = SettingsManager.reflections_quality
	_pending_glow_quality = SettingsManager.glow_quality
	_pending_aa_mode = SettingsManager.aa_mode
	_pending_sky_quality = SettingsManager.sky_quality
	_pending_particles_quality = SettingsManager.particles_quality


func _refresh_pending_preset_match() -> void:
	_pending_quality_preset = SettingsManager.detect_matching_quality_preset({
		"render_scale_index": _pending_render_scale_index,
		"shadows_quality": _pending_shadows_quality,
		"gi_sdfgi_enabled": _pending_gi_sdfgi_enabled,
		"reflections_quality": _pending_reflections_quality,
		"glow_quality": _pending_glow_quality,
		"aa_mode": _pending_aa_mode,
		"sky_quality": _pending_sky_quality,
		"particles_quality": _pending_particles_quality
	})


func _has_pending_graphics_changes() -> bool:
	return (
		_pending_window_mode != SettingsManager.window_mode
		or _pending_resolution != SettingsManager.resolution
		or _pending_fps_limit != SettingsManager.fps_limit
		or _pending_render_scale_index != SettingsManager.render_scale_index
		or _pending_shadows_quality != SettingsManager.shadows_quality
		or _pending_gi_sdfgi_enabled != SettingsManager.gi_sdfgi_enabled
		or _pending_reflections_quality != SettingsManager.reflections_quality
		or _pending_glow_quality != SettingsManager.glow_quality
		or _pending_aa_mode != SettingsManager.aa_mode
		or _pending_sky_quality != SettingsManager.sky_quality
		or _pending_particles_quality != SettingsManager.particles_quality
	)


func _cycle_pending_graphics_setting(
	setting_index: GraphicsSetting,
	direction: int
) -> void:
	match setting_index:
		GraphicsSetting.WINDOW_MODE:
			_pending_window_mode = posmod(
				_pending_window_mode + direction,
				GRAPHICS_WINDOW_MODE_LABELS.size()
			)
		GraphicsSetting.RESOLUTION:
			var resolution_index: int = SettingsManager.GRAPHICS_RESOLUTIONS.find(
				_pending_resolution
			)
			if resolution_index < 0:
				resolution_index = 0
			resolution_index = posmod(
				resolution_index + direction,
				SettingsManager.GRAPHICS_RESOLUTIONS.size()
			)
			_pending_resolution = SettingsManager.GRAPHICS_RESOLUTIONS[resolution_index]
		GraphicsSetting.FPS_LIMIT:
			var fps_limit_index: int = SettingsManager.GRAPHICS_FPS_LIMITS.find(
				_pending_fps_limit
			)
			if fps_limit_index < 0:
				fps_limit_index = 0
			fps_limit_index = posmod(
				fps_limit_index + direction,
				SettingsManager.GRAPHICS_FPS_LIMITS.size()
			)
			_pending_fps_limit = SettingsManager.GRAPHICS_FPS_LIMITS[fps_limit_index]
		GraphicsSetting.QUALITY_PRESET:
			var base_preset: int = _pending_quality_preset
			if base_preset == SettingsManager.QUALITY_PRESET_CUSTOM:
				base_preset = (
					SettingsManager.QUALITY_PRESET_LOW
					if direction > 0
					else SettingsManager.QUALITY_PRESET_ULTRA
				)
			else:
				base_preset = posmod(base_preset + direction, 4)
			var preset_dict: Dictionary = SettingsManager.get_preset_graphics_dict(base_preset)
			_pending_quality_preset = base_preset
			_pending_render_scale_index = int(preset_dict["render_scale_index"])
			_pending_shadows_quality = int(preset_dict["shadows_quality"])
			_pending_gi_sdfgi_enabled = bool(preset_dict["gi_sdfgi_enabled"])
			_pending_reflections_quality = int(preset_dict["reflections_quality"])
			_pending_glow_quality = int(preset_dict["glow_quality"])
			_pending_aa_mode = int(preset_dict["aa_mode"])
			_pending_sky_quality = int(preset_dict["sky_quality"])
			_pending_particles_quality = int(preset_dict["particles_quality"])
		GraphicsSetting.RENDER_SCALE:
			_pending_render_scale_index = posmod(
				_pending_render_scale_index + direction,
				RENDER_SCALE_LABELS.size()
			)
			_refresh_pending_preset_match()
		GraphicsSetting.SHADOWS:
			_pending_shadows_quality = posmod(
				_pending_shadows_quality + direction,
				SHADOWS_LABELS.size()
			)
			_refresh_pending_preset_match()
		GraphicsSetting.GI_SDFGI:
			_pending_gi_sdfgi_enabled = not _pending_gi_sdfgi_enabled
			_refresh_pending_preset_match()
		GraphicsSetting.REFLECTIONS:
			_pending_reflections_quality = posmod(
				_pending_reflections_quality + direction,
				REFLECTIONS_LABELS.size()
			)
			_refresh_pending_preset_match()
		GraphicsSetting.GLOW:
			_pending_glow_quality = posmod(
				_pending_glow_quality + direction,
				GLOW_LABELS.size()
			)
			_refresh_pending_preset_match()
		GraphicsSetting.ANTI_ALIASING:
			_pending_aa_mode = posmod(
				_pending_aa_mode + direction,
				AA_LABELS.size()
			)
			_refresh_pending_preset_match()
		GraphicsSetting.SKYBOX:
			_pending_sky_quality = posmod(
				_pending_sky_quality + direction,
				LOW_MED_HIGH_LABELS.size()
			)
			_refresh_pending_preset_match()
		GraphicsSetting.PARTICLES:
			_pending_particles_quality = posmod(
				_pending_particles_quality + direction,
				LOW_MED_HIGH_LABELS.size()
			)
			_refresh_pending_preset_match()
	_update_graphics_controls_ui()


func _on_apply_graphics_pressed() -> void:
	SettingsManager.apply_staged_display_and_graphics(
		_pending_window_mode,
		_pending_resolution,
		_pending_fps_limit,
		_pending_render_scale_index,
		_pending_shadows_quality,
		_pending_gi_sdfgi_enabled,
		_pending_reflections_quality,
		_pending_glow_quality,
		_pending_aa_mode,
		_pending_sky_quality,
		_pending_particles_quality
	)
	_sync_pending_graphics_from_active()
	_update_graphics_controls_ui()


func _on_fps_counter_toggled(enabled: bool) -> void:
	SettingsManager.set_show_fps_counter(enabled)


func _set_graphics_label_state(
	setting_key: GraphicsSetting,
	text_value: String,
	is_dirty: bool
) -> void:
	var lbl: Label = _graphics_value_labels.get(setting_key) as Label
	if not is_instance_valid(lbl):
		return
	lbl.text = text_value
	lbl.add_theme_color_override(
		"font_color",
		COLOR_PENDING_VALUE if is_dirty else COLOR_ACTIVE_VALUE
	)


func _update_graphics_controls_ui() -> void:
	_set_graphics_label_state(
		GraphicsSetting.WINDOW_MODE,
		GRAPHICS_WINDOW_MODE_LABELS[clampi(_pending_window_mode, 0, GRAPHICS_WINDOW_MODE_LABELS.size() - 1)],
		_pending_window_mode != SettingsManager.window_mode
	)
	_set_graphics_label_state(
		GraphicsSetting.RESOLUTION,
		"%d x %d" % [_pending_resolution.x, _pending_resolution.y],
		_pending_resolution != SettingsManager.resolution
	)
	_set_graphics_label_state(
		GraphicsSetting.FPS_LIMIT,
		"UNLIMITED" if _pending_fps_limit == 0 else "%d FPS" % _pending_fps_limit,
		_pending_fps_limit != SettingsManager.fps_limit
	)

	var quality_dirty: bool = (
		_pending_render_scale_index != SettingsManager.render_scale_index
		or _pending_shadows_quality != SettingsManager.shadows_quality
		or _pending_gi_sdfgi_enabled != SettingsManager.gi_sdfgi_enabled
		or _pending_reflections_quality != SettingsManager.reflections_quality
		or _pending_glow_quality != SettingsManager.glow_quality
		or _pending_aa_mode != SettingsManager.aa_mode
		or _pending_sky_quality != SettingsManager.sky_quality
		or _pending_particles_quality != SettingsManager.particles_quality
	)
	_set_graphics_label_state(
		GraphicsSetting.QUALITY_PRESET,
		QUALITY_PRESET_LABELS[clampi(_pending_quality_preset, 0, QUALITY_PRESET_LABELS.size() - 1)],
		quality_dirty
	)
	_set_graphics_label_state(
		GraphicsSetting.RENDER_SCALE,
		RENDER_SCALE_LABELS[clampi(_pending_render_scale_index, 0, RENDER_SCALE_LABELS.size() - 1)],
		_pending_render_scale_index != SettingsManager.render_scale_index
	)
	_set_graphics_label_state(
		GraphicsSetting.SHADOWS,
		SHADOWS_LABELS[clampi(_pending_shadows_quality, 0, SHADOWS_LABELS.size() - 1)],
		_pending_shadows_quality != SettingsManager.shadows_quality
	)
	_set_graphics_label_state(
		GraphicsSetting.GI_SDFGI,
		ON_OFF_LABELS[1 if _pending_gi_sdfgi_enabled else 0],
		_pending_gi_sdfgi_enabled != SettingsManager.gi_sdfgi_enabled
	)
	_set_graphics_label_state(
		GraphicsSetting.REFLECTIONS,
		REFLECTIONS_LABELS[clampi(_pending_reflections_quality, 0, REFLECTIONS_LABELS.size() - 1)],
		_pending_reflections_quality != SettingsManager.reflections_quality
	)
	_set_graphics_label_state(
		GraphicsSetting.GLOW,
		GLOW_LABELS[clampi(_pending_glow_quality, 0, GLOW_LABELS.size() - 1)],
		_pending_glow_quality != SettingsManager.glow_quality
	)
	_set_graphics_label_state(
		GraphicsSetting.ANTI_ALIASING,
		AA_LABELS[clampi(_pending_aa_mode, 0, AA_LABELS.size() - 1)],
		_pending_aa_mode != SettingsManager.aa_mode
	)
	_set_graphics_label_state(
		GraphicsSetting.SKYBOX,
		LOW_MED_HIGH_LABELS[clampi(_pending_sky_quality, 0, LOW_MED_HIGH_LABELS.size() - 1)],
		_pending_sky_quality != SettingsManager.sky_quality
	)
	_set_graphics_label_state(
		GraphicsSetting.PARTICLES,
		LOW_MED_HIGH_LABELS[clampi(_pending_particles_quality, 0, LOW_MED_HIGH_LABELS.size() - 1)],
		_pending_particles_quality != SettingsManager.particles_quality
	)

	var has_pending: bool = _has_pending_graphics_changes()
	if is_instance_valid(_graphics_status_label):
		if has_pending:
			_graphics_status_label.text = "Pending display/graphics changes — click APPLY * to confirm"
			_graphics_status_label.add_theme_color_override("font_color", COLOR_PENDING_VALUE)
		else:
			_graphics_status_label.text = "Switch tabs with mouse, arrows, or LB / RB on controller"
			_graphics_status_label.add_theme_color_override("font_color", Color(0.56, 0.72, 0.84))

	if is_instance_valid(_btn_apply_graphics):
		_btn_apply_graphics.visible = (_current_tab == SettingsTab.GRAPHICS) or has_pending
		_btn_apply_graphics.text = "APPLY *" if has_pending else "APPLY"
		_btn_apply_graphics.modulate = (
			Color(1.0, 0.92, 0.75, 1.0)
			if has_pending
			else Color(0.82, 0.92, 0.96, 0.85)
		)

	if is_instance_valid(_graphics_counter_toggle):
		_graphics_counter_toggle.set_pressed_no_signal(SettingsManager.show_fps_counter)
		_graphics_counter_toggle.text = "ON" if SettingsManager.show_fps_counter else "OFF"
	if is_instance_valid(_rcs_thrusters_toggle):
		_rcs_thrusters_toggle.set_pressed_no_signal(SettingsManager.rcs_thrusters_enabled)
		_rcs_thrusters_toggle.text = "ON" if SettingsManager.rcs_thrusters_enabled else "OFF"
	if is_instance_valid(_space_dust_toggle):
		_space_dust_toggle.set_pressed_no_signal(SettingsManager.cockpit_space_dust_enabled)
		_space_dust_toggle.text = "ON" if SettingsManager.cockpit_space_dust_enabled else "OFF"


func _build_hud_tab() -> void:
	_tab_hud.add_child(_make_section_heading("FLIGHT HUD CUSTOMIZATION"))
	var hud_hint: Label = Label.new()
	hud_hint.text = "Toggle individual FlightHUD layers and combat avionics markers in real time."
	hud_hint.add_theme_font_size_override("font_size", 12)
	hud_hint.add_theme_color_override("font_color", Color(0.58, 0.76, 0.88))
	_tab_hud.add_child(hud_hint)

	var quick_row: HBoxContainer = HBoxContainer.new()
	quick_row.add_theme_constant_override("separation", 10)
	_tab_hud.add_child(quick_row)

	var btn_all_on: Button = Button.new()
	btn_all_on.text = "ENABLE ALL HUD"
	btn_all_on.custom_minimum_size = Vector2(175.0, 34.0)
	btn_all_on.pressed.connect(func() -> void: _set_all_hud_options(true))
	quick_row.add_child(btn_all_on)

	var btn_minimal: Button = Button.new()
	btn_minimal.text = "MINIMAL (RETICLE ONLY)"
	btn_minimal.custom_minimum_size = Vector2(205.0, 34.0)
	btn_minimal.pressed.connect(_apply_minimal_hud_preset)
	quick_row.add_child(btn_minimal)

	var btn_all_off: Button = Button.new()
	btn_all_off.text = "HIDE ENTIRE HUD"
	btn_all_off.custom_minimum_size = Vector2(175.0, 34.0)
	btn_all_off.pressed.connect(func() -> void: _set_all_hud_options(false))
	quick_row.add_child(btn_all_off)

	_add_hud_toggle_row("hud_enabled", "Master HUD Visibility (Show FlightHUD)")
	_tab_hud.add_child(HSeparator.new())
	_tab_hud.add_child(_make_section_heading("RETICLE & ZONES"))
	_add_hud_toggle_row("hud_show_crosshair", "Center Boresight Crosshair")
	_add_hud_toggle_row("hud_show_outer_zone", "Outer Tracking Zone Ring")
	_add_hud_toggle_row("hud_show_inner_zone", "Inner Engagement & Lock Ring")
	_add_hud_toggle_row("hud_show_shield_hull_arcs", "Curved Shield & Hull Arc Gauges")
	_add_hud_toggle_row("hud_show_weapon_symbol", "Active Weapon Icon (Laser / Missile)")

	_tab_hud.add_child(HSeparator.new())
	_tab_hud.add_child(_make_section_heading("TARGETING, LEAD & GATES"))
	_add_hud_toggle_row("hud_show_target_markers", "Enemy & Dummy Target Brackets")
	_add_hud_toggle_row("hud_show_lead_pip", "Ballistic Cannon Lead Pip (War Thunder style)")
	_add_hud_toggle_row("hud_show_player_names", "Online Steam Pilot Nicknames Above Targets")
	_add_hud_toggle_row("hud_show_gate_symbols", "Power-Up Gate Symbols (Shield / Hull / Missile / Flares)")
	_add_hud_toggle_row("hud_show_waypoints", "Race Waypoint Diamond & Edge Direction Arrow")
	_add_hud_toggle_row("hud_show_hitmarker", "Weapon Hitmarker Flash")

	_tab_hud.add_child(HSeparator.new())
	_tab_hud.add_child(_make_section_heading("TELEMETRY, ALERTS & OVERLAYS"))
	_add_hud_toggle_row("hud_show_telemetry_corners", "Corner Telemetry Panels (Speed / Boost / Ammo / Flares)")
	_add_hud_toggle_row("hud_show_match_header", "Top Match Timer & Mode Header")
	_add_hud_toggle_row("hud_show_scoreboard", "Scoreboard / K-D Readout")
	_add_hud_toggle_row("hud_show_warnings", "Combat Alerts (Lock / Incoming Missile / Spawn Protection)")
	_add_hud_toggle_row("hud_show_damage_vignette", "Screen-Edge Red Damage Vignette")
	_add_hud_toggle_row("show_fps_counter", "Top-Right FPS Counter")


func _add_hud_toggle_row(prop_name: String, label_text: String) -> void:
	var chk: CheckBox = CheckBox.new()
	chk.text = label_text
	chk.button_pressed = bool(SettingsManager.get(prop_name))
	chk.toggled.connect(func(enabled: bool) -> void:
		SettingsManager.set(prop_name, enabled)
		SettingsManager.save_settings()
	)
	_tab_hud.add_child(chk)
	_hud_checkboxes[prop_name] = chk


func _set_all_hud_options(enabled: bool) -> void:
	for prop_key: Variant in _hud_checkboxes.keys():
		var prop_str: String = str(prop_key)
		if prop_str == "show_fps_counter":
			continue
		SettingsManager.set(prop_str, enabled)
	SettingsManager.save_settings()
	_update_hud_checkboxes_ui()


func _apply_minimal_hud_preset() -> void:
	SettingsManager.hud_enabled = true
	SettingsManager.hud_show_crosshair = true
	SettingsManager.hud_show_outer_zone = false
	SettingsManager.hud_show_inner_zone = true
	SettingsManager.hud_show_shield_hull_arcs = true
	SettingsManager.hud_show_weapon_symbol = true
	SettingsManager.hud_show_target_markers = true
	SettingsManager.hud_show_lead_pip = true
	SettingsManager.hud_show_player_names = false
	SettingsManager.hud_show_gate_symbols = true
	SettingsManager.hud_show_telemetry_corners = false
	SettingsManager.hud_show_match_header = false
	SettingsManager.hud_show_scoreboard = false
	SettingsManager.hud_show_warnings = true
	SettingsManager.hud_show_hitmarker = true
	SettingsManager.hud_show_damage_vignette = true
	SettingsManager.hud_show_waypoints = true
	SettingsManager.save_settings()
	_update_hud_checkboxes_ui()


func _update_hud_checkboxes_ui() -> void:
	for prop_key: Variant in _hud_checkboxes.keys():
		var prop_str: String = str(prop_key)
		var chk: CheckBox = _hud_checkboxes[prop_key] as CheckBox
		if is_instance_valid(chk):
			chk.set_pressed_no_signal(bool(SettingsManager.get(prop_str)))


func _build_keybind_controls() -> void:
	_tab_keybinds.add_child(_make_section_heading("KEYBINDS & CONTROLLER MAPPING"))

	var columns: HBoxContainer = HBoxContainer.new()
	var action_heading: Label = Label.new()
	action_heading.text = "ACTION"
	action_heading.custom_minimum_size.x = 200.0
	action_heading.add_theme_color_override("font_color", Color(0.62, 0.82, 0.94))
	columns.add_child(action_heading)

	var keyboard_heading: Label = Label.new()
	keyboard_heading.text = "KEYBOARD / MOUSE"
	keyboard_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keyboard_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keyboard_heading.add_theme_color_override("font_color", Color(0.62, 0.82, 0.94))
	columns.add_child(keyboard_heading)

	var controller_heading: Label = Label.new()
	controller_heading.text = "CONTROLLER"
	controller_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controller_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controller_heading.add_theme_color_override("font_color", Color(0.62, 0.82, 0.94))
	columns.add_child(controller_heading)
	_tab_keybinds.add_child(columns)

	for action_name: String in SettingsManager.get_rebindable_actions():
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var action_label: Label = Label.new()
		action_label.text = SettingsManager.get_action_display_name(action_name)
		action_label.custom_minimum_size.x = 200.0
		row.add_child(action_label)

		var keyboard_button: Button = Button.new()
		keyboard_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		keyboard_button.custom_minimum_size.y = 34.0
		keyboard_button.pressed.connect(
			_begin_rebinding.bind(action_name, false, keyboard_button)
		)
		row.add_child(keyboard_button)
		_register_binding_button(keyboard_button, action_name, false)

		var controller_button: Button = Button.new()
		controller_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		controller_button.custom_minimum_size.y = 34.0
		controller_button.pressed.connect(
			_begin_rebinding.bind(action_name, true, controller_button)
		)
		row.add_child(controller_button)
		_register_binding_button(controller_button, action_name, true)
		_tab_keybinds.add_child(row)

	var reset_controls_button: Button = Button.new()
	reset_controls_button.text = "Reset Keybinds to Defaults"
	reset_controls_button.custom_minimum_size = Vector2(240.0, 38.0)
	reset_controls_button.pressed.connect(_on_reset_controls_pressed)
	_tab_keybinds.add_child(reset_controls_button)
	_update_binding_buttons()


func _register_binding_button(
	button: Button,
	action_name: String,
	controller_slot: bool
) -> void:
	_binding_buttons.append(button)
	_binding_button_actions.append(action_name)
	_binding_button_controller_slots.append(controller_slot)


func _begin_rebinding(
	action_name: String,
	controller_slot: bool,
	button: Button
) -> void:
	_rebinding_action = action_name
	_rebinding_controller_slot = controller_slot
	_rebinding_button = button
	button.text = "PRESS A CONTROLLER INPUT..." if controller_slot else "PRESS A KEY OR MOUSE..."
	get_viewport().set_input_as_handled()


func _cancel_rebinding() -> void:
	_rebinding_action = ""
	_rebinding_button = null
	_update_binding_buttons()


func _update_binding_buttons() -> void:
	for index: int in range(_binding_buttons.size()):
		var button: Button = _binding_buttons[index]
		if button == _rebinding_button:
			continue
		button.text = SettingsManager.get_action_slot_binding_label(
			_binding_button_actions[index],
			_binding_button_controller_slots[index]
		)


func _is_escape_pressed(key_event: InputEventKey) -> bool:
	return (
		key_event.pressed
		and not key_event.echo
		and (
			key_event.keycode == KEY_ESCAPE
			or key_event.physical_keycode == KEY_ESCAPE
		)
	)


func _is_control_in_active_tab(control: Control) -> bool:
	var current: Node = control
	while current != null and current != self:
		if current is Control and not (current as Control).visible:
			return false
		current = current.get_parent()
	return true


func _configure_menu_focus() -> void:
	var focusable_controls: Array[Control] = []
	for node: Node in find_children("*", "Control", true, false):
		if node == sld_mouse_sens:
			continue
		if not (node is Button or node is CheckBox or node is CheckButton or node is HSlider):
			continue
		var ctrl: Control = node as Control
		if not _is_control_in_active_tab(ctrl):
			continue
		focusable_controls.append(ctrl)

	if focusable_controls.is_empty():
		return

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
	current.focus_neighbor_left = NodePath("")
	current.focus_neighbor_right = NodePath("")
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


func _connect_signals() -> void:
	chk_invert_mouse_pitch.toggled.connect(func(v: bool) -> void: SettingsManager.invert_mouse_pitch = v; SettingsManager.save_settings())
	chk_mouse_x_mode.toggled.connect(func(v: bool) -> void: SettingsManager.mouse_x_as_roll = v; SettingsManager.save_settings())

	sld_mouse_sens.value_changed.connect(func(v: float) -> void: SettingsManager.mouse_sensitivity = v; lbl_mouse_sens.text = "%.2f" % v; SettingsManager.save_settings())
	_sld_mouse_sens_h.value_changed.connect(func(v: float) -> void: SettingsManager.mouse_sensitivity_horizontal = v; _lbl_mouse_sens_h.text = "%.2f" % v; SettingsManager.save_settings())
	_sld_mouse_sens_v.value_changed.connect(func(v: float) -> void: SettingsManager.mouse_sensitivity_vertical = v; _lbl_mouse_sens_v.text = "%.2f" % v; SettingsManager.save_settings())
	sld_mouse_expo.value_changed.connect(func(v: float) -> void: SettingsManager.mouse_expo = v; lbl_mouse_expo.text = "%.2f" % v; SettingsManager.save_settings())
	sld_mouse_deadzone.value_changed.connect(func(v: float) -> void: SettingsManager.mouse_deadzone = v; lbl_mouse_deadzone.text = "%.0f px" % v; SettingsManager.save_settings())
	sld_mouse_spring.value_changed.connect(func(v: float) -> void: SettingsManager.mouse_spring_return = v; lbl_mouse_spring.text = "%.1f" % v; SettingsManager.save_settings())

	chk_invert_gamepad_pitch.toggled.connect(func(v: bool) -> void: SettingsManager.invert_gamepad_pitch = v; SettingsManager.save_settings())
	chk_invert_yaw.toggled.connect(func(v: bool) -> void: SettingsManager.invert_yaw = v; SettingsManager.save_settings())
	chk_invert_roll.toggled.connect(func(v: bool) -> void: SettingsManager.invert_roll = v; SettingsManager.save_settings())

	sld_gamepad_sens.value_changed.connect(func(v: float) -> void: SettingsManager.gamepad_sensitivity = v; lbl_gamepad_sens.text = "%.2f" % v; SettingsManager.save_settings())
	sld_gamepad_deadzone.value_changed.connect(func(v: float) -> void: SettingsManager.gamepad_deadzone = v; lbl_gamepad_deadzone.text = "%.2f" % v; SettingsManager.save_settings())
	sld_gamepad_expo.value_changed.connect(func(v: float) -> void: SettingsManager.gamepad_expo = v; lbl_gamepad_expo.text = "%.2f" % v; SettingsManager.save_settings())

	sld_base_fov.value_changed.connect(func(v: float) -> void: SettingsManager.base_fov = v; lbl_base_fov.text = "%.0f°" % v; SettingsManager.save_settings())
	sld_shake_scale.value_changed.connect(func(v: float) -> void: SettingsManager.camera_shake_scale = v; lbl_shake_scale.text = "%.1fx" % v; SettingsManager.save_settings())

	btn_reset.pressed.connect(_on_reset_pressed)
	btn_close.pressed.connect(_on_close_pressed)


func _update_ui_from_settings() -> void:
	chk_invert_mouse_pitch.set_pressed_no_signal(SettingsManager.invert_mouse_pitch)
	chk_mouse_x_mode.set_pressed_no_signal(SettingsManager.mouse_x_as_roll)

	sld_mouse_sens.set_value_no_signal(SettingsManager.mouse_sensitivity)
	lbl_mouse_sens.text = "%.2f" % SettingsManager.mouse_sensitivity

	_sld_mouse_sens_h.set_value_no_signal(SettingsManager.mouse_sensitivity_horizontal)
	_lbl_mouse_sens_h.text = "%.2f" % SettingsManager.mouse_sensitivity_horizontal

	_sld_mouse_sens_v.set_value_no_signal(SettingsManager.mouse_sensitivity_vertical)
	_lbl_mouse_sens_v.text = "%.2f" % SettingsManager.mouse_sensitivity_vertical

	sld_mouse_expo.set_value_no_signal(SettingsManager.mouse_expo)
	lbl_mouse_expo.text = "%.2f" % SettingsManager.mouse_expo

	sld_mouse_deadzone.set_value_no_signal(SettingsManager.mouse_deadzone)
	lbl_mouse_deadzone.text = "%.0f px" % SettingsManager.mouse_deadzone

	sld_mouse_spring.set_value_no_signal(SettingsManager.mouse_spring_return)
	lbl_mouse_spring.text = "%.1f" % SettingsManager.mouse_spring_return

	chk_invert_gamepad_pitch.set_pressed_no_signal(SettingsManager.invert_gamepad_pitch)
	chk_invert_yaw.set_pressed_no_signal(SettingsManager.invert_yaw)
	chk_invert_roll.set_pressed_no_signal(SettingsManager.invert_roll)

	sld_gamepad_sens.set_value_no_signal(SettingsManager.gamepad_sensitivity)
	lbl_gamepad_sens.text = "%.2f" % SettingsManager.gamepad_sensitivity

	sld_gamepad_deadzone.set_value_no_signal(SettingsManager.gamepad_deadzone)
	lbl_gamepad_deadzone.text = "%.2f" % SettingsManager.gamepad_deadzone

	sld_gamepad_expo.set_value_no_signal(SettingsManager.gamepad_expo)
	lbl_gamepad_expo.text = "%.2f" % SettingsManager.gamepad_expo

	sld_base_fov.set_value_no_signal(SettingsManager.base_fov)
	lbl_base_fov.text = "%.0f°" % SettingsManager.base_fov

	sld_shake_scale.set_value_no_signal(SettingsManager.camera_shake_scale)
	lbl_shake_scale.text = "%.1fx" % SettingsManager.camera_shake_scale
	_update_binding_buttons()
	_update_graphics_controls_ui()
	_update_hud_checkboxes_ui()
	_configure_menu_focus()


func _on_reset_pressed() -> void:
	SettingsManager.reset_to_defaults()
	_sync_pending_graphics_from_active()
	_update_graphics_controls_ui()
	_configure_menu_focus()


func _on_reset_controls_pressed() -> void:
	SettingsManager.reset_flight_bindings_to_defaults()
	_update_binding_buttons()


func _on_close_pressed() -> void:
	close()
