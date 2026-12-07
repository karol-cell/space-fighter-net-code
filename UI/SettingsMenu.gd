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

@onready var btn_reset: Button = %BtnReset
@onready var btn_close: Button = %BtnClose

var _previous_focus_owner: Control = null


func _ready() -> void:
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


func _configure_menu_focus() -> void:
	var focusable_controls: Array[Control] = []
	for node: Node in find_children("*", "Control", true, false):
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


func _on_reset_pressed() -> void:
	SettingsManager.reset_to_defaults()


func _on_close_pressed() -> void:
	close()
