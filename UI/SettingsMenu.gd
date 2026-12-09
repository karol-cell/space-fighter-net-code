class_name SettingsMenu
extends Control

## Settings panel for configuring mouse, gamepad, FOV, and camera shake.

signal closed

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

@onready var settings_content: VBoxContainer = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/ScrollContainer/SettingsContent
@onready var btn_reset: Button = %BtnReset
@onready var btn_close: Button = %BtnClose

var _sld_mouse_sens_h: HSlider = null
var _lbl_mouse_sens_h: Label = null
var _sld_mouse_sens_v: HSlider = null
var _lbl_mouse_sens_v: Label = null

var _previous_focus_owner: Control = null
var _binding_buttons: Array[Button] = []
var _binding_button_actions: Array[String] = []
var _binding_button_controller_slots: Array[bool] = []
var _rebinding_action: String = ""
var _rebinding_controller_slot: bool = false
var _rebinding_button: Button = null


func _ready() -> void:
	_build_mouse_axis_sliders()
	_build_keybind_controls()
	_configure_menu_focus()
	_connect_signals()
	SettingsManager.settings_changed.connect(_update_ui_from_settings)
	_update_ui_from_settings()


func open() -> void:
	_previous_focus_owner = get_viewport().gui_get_focus_owner()
	visible = true
	chk_invert_mouse_pitch.grab_focus()


func close() -> void:
	visible = false
	closed.emit()
	if is_instance_valid(_previous_focus_owner) and _previous_focus_owner.is_visible_in_tree():
		_previous_focus_owner.grab_focus()
	_previous_focus_owner = null


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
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


func _build_mouse_axis_sliders() -> void:
	var legacy_row: Control = sld_mouse_sens.get_parent() as Control
	var insert_index: int = 3
	if legacy_row != null:
		insert_index = legacy_row.get_index() + 1
		legacy_row.visible = false

	var h_pair: Array[Control] = _create_mouse_axis_row("Horizontal mouse sensitivity", insert_index)
	_sld_mouse_sens_h = h_pair[0] as HSlider
	_lbl_mouse_sens_h = h_pair[1] as Label

	var v_pair: Array[Control] = _create_mouse_axis_row("Vertical mouse sensitivity", insert_index + 1)
	_sld_mouse_sens_v = v_pair[0] as HSlider
	_lbl_mouse_sens_v = v_pair[1] as Label


func _create_mouse_axis_row(label_text: String, child_index: int) -> Array[Control]:
	var row: HBoxContainer = HBoxContainer.new()
	var title_label: Label = Label.new()
	title_label.text = label_text
	title_label.custom_minimum_size = Vector2(190.0, 0.0)
	row.add_child(title_label)

	var slider: HSlider = HSlider.new()
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = 0.1
	slider.max_value = 3.0
	slider.step = 0.05
	row.add_child(slider)

	var value_label: Label = Label.new()
	value_label.custom_minimum_size = Vector2(60.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)

	settings_content.add_child(row)
	settings_content.move_child(row, child_index)
	return [slider, value_label]


func _build_keybind_controls() -> void:
	var heading: Label = Label.new()
	heading.text = "CONTROLS / KEYBINDS"
	heading.add_theme_color_override("font_color", Color(0.2, 0.85, 1.0))
	heading.add_theme_font_size_override("font_size", 18)
	settings_content.add_child(heading)

	var columns: HBoxContainer = HBoxContainer.new()
	var action_heading: Label = Label.new()
	action_heading.text = "ACTION"
	action_heading.custom_minimum_size.x = 190.0
	columns.add_child(action_heading)
	var keyboard_heading: Label = Label.new()
	keyboard_heading.text = "KEYBOARD / MOUSE"
	keyboard_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(keyboard_heading)
	var controller_heading: Label = Label.new()
	controller_heading.text = "CONTROLLER"
	controller_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(controller_heading)
	settings_content.add_child(columns)

	for action_name: String in SettingsManager.get_rebindable_actions():
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var action_label: Label = Label.new()
		action_label.text = SettingsManager.get_action_display_name(action_name)
		action_label.custom_minimum_size.x = 190.0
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
		settings_content.add_child(row)
	var reset_controls_button: Button = Button.new()
	reset_controls_button.text = "Reset Controls to Defaults"
	reset_controls_button.custom_minimum_size = Vector2(220.0, 38.0)
	reset_controls_button.pressed.connect(_on_reset_controls_pressed)
	settings_content.add_child(reset_controls_button)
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


func _configure_menu_focus() -> void:
	var focusable_controls: Array[Control] = []
	for node: Node in find_children("*", "Control", true, false):
		if node == sld_mouse_sens:
			continue
		if node is Button or node is CheckBox or node is HSlider:
			focusable_controls.append(node as Control)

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


func _on_reset_pressed() -> void:
	SettingsManager.reset_to_defaults()


func _on_reset_controls_pressed() -> void:
	SettingsManager.reset_flight_bindings_to_defaults()
	_update_binding_buttons()


func _on_close_pressed() -> void:
	close()