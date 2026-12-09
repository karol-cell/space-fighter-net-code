extends Node

## Global Settings Manager singleton (user://settings.cfg persistence).

signal settings_changed

enum GameMode { TEST_ENVIRONMENT, RACE, DEATHMATCH }

const SAVE_PATH: String = "user://settings.cfg"

const DEFAULT_INVERT_MOUSE_PITCH: bool = false
const DEFAULT_INVERT_GAMEPAD_PITCH: bool = true
const DEFAULT_INVERT_YAW: bool = false
const DEFAULT_INVERT_ROLL: bool = false
const DEFAULT_MOUSE_X_AS_ROLL: bool = false
const DEFAULT_MOUSE_SENSITIVITY: float = 1.0
const DEFAULT_MOUSE_SENSITIVITY_HORIZONTAL: float = 1.0
const DEFAULT_MOUSE_SENSITIVITY_VERTICAL: float = 1.0
const DEFAULT_MOUSE_EXPO: float = 1.65
const DEFAULT_MOUSE_DEADZONE: float = 12.0
const DEFAULT_MOUSE_SPRING_RETURN: float = 1.5
const DEFAULT_GAMEPAD_SENSITIVITY: float = 1.0
const DEFAULT_GAMEPAD_DEADZONE: float = 0.12
const DEFAULT_GAMEPAD_EXPO: float = 1.5
const DEFAULT_BASE_FOV: float = 78.0
const DEFAULT_CAMERA_SHAKE_SCALE: float = 1.0

const SHIP_ARCHETYPE_COUNT: int = 3
const WINDOW_MODE_WINDOWED: int = 0
const WINDOW_MODE_FULLSCREEN: int = 1
const WINDOW_MODE_BORDERLESS: int = 2
const DEFAULT_WINDOW_MODE: int = WINDOW_MODE_WINDOWED
const DEFAULT_RESOLUTION: Vector2i = Vector2i(1920, 1080)
const DEFAULT_FPS_LIMIT: int = 60
const DEFAULT_SHOW_FPS_COUNTER: bool = true
const GRAPHICS_RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160)
]
const GRAPHICS_FPS_LIMITS: Array[int] = [30, 60, 120, 144, 240, 0]
const REBINDABLE_ACTIONS: Array[String] = [
	"ship_fire",
	"ship_toggle_weapon",
	"ship_deploy_flares",
	"ship_boost",
	"ship_thrust_forward",
	"ship_thrust_backward",
	"ship_strafe_left",
	"ship_strafe_right",
	"ship_strafe_up",
	"ship_strafe_down",
	"ship_roll_left",
	"ship_roll_right",
	"ship_pitch_up",
	"ship_pitch_down",
	"ship_yaw_left",
	"ship_yaw_right",
	"ship_toggle_camera",
	"ship_toggle_mouse_flight"
]
const ACTION_DISPLAY_NAMES: Dictionary = {
	"ship_fire": "Fire primary weapon",
	"ship_toggle_weapon": "Toggle weapon",
	"ship_deploy_flares": "Deploy flares",
	"ship_boost": "Boost",
	"ship_thrust_forward": "Thrust forward",
	"ship_thrust_backward": "Thrust backward",
	"ship_strafe_left": "Strafe left",
	"ship_strafe_right": "Strafe right",
	"ship_strafe_up": "Strafe up",
	"ship_strafe_down": "Strafe down",
	"ship_roll_left": "Roll left",
	"ship_roll_right": "Roll right",
	"ship_pitch_up": "Pitch up",
	"ship_pitch_down": "Pitch down",
	"ship_yaw_left": "Yaw left",
	"ship_yaw_right": "Yaw right",
	"ship_toggle_camera": "Toggle camera",
	"ship_toggle_mouse_flight": "Toggle mouse flight"
}

var invert_mouse_pitch: bool = DEFAULT_INVERT_MOUSE_PITCH
var invert_gamepad_pitch: bool = DEFAULT_INVERT_GAMEPAD_PITCH
var invert_yaw: bool = DEFAULT_INVERT_YAW
var invert_roll: bool = DEFAULT_INVERT_ROLL
var mouse_x_as_roll: bool = DEFAULT_MOUSE_X_AS_ROLL

var mouse_sensitivity: float = DEFAULT_MOUSE_SENSITIVITY
var mouse_sensitivity_horizontal: float = DEFAULT_MOUSE_SENSITIVITY_HORIZONTAL
var mouse_sensitivity_vertical: float = DEFAULT_MOUSE_SENSITIVITY_VERTICAL
var mouse_expo: float = DEFAULT_MOUSE_EXPO
var mouse_deadzone: float = DEFAULT_MOUSE_DEADZONE
var mouse_spring_return: float = DEFAULT_MOUSE_SPRING_RETURN

var gamepad_sensitivity: float = DEFAULT_GAMEPAD_SENSITIVITY
var gamepad_deadzone: float = DEFAULT_GAMEPAD_DEADZONE
var gamepad_expo: float = DEFAULT_GAMEPAD_EXPO

var base_fov: float = DEFAULT_BASE_FOV
var camera_shake_scale: float = DEFAULT_CAMERA_SHAKE_SCALE
var window_mode: int = DEFAULT_WINDOW_MODE
var resolution: Vector2i = DEFAULT_RESOLUTION
var fps_limit: int = DEFAULT_FPS_LIMIT
var show_fps_counter: bool = DEFAULT_SHOW_FPS_COUNTER
var selected_game_mode: GameMode = GameMode.RACE
var _flight_bindings: Dictionary[String, Dictionary] = {}
var _controller_binding_events: Dictionary[String, InputEvent] = {}
var selected_ship_index: int = 0:
	set(value):
		selected_ship_index = clampi(value, 0, 2)


func _ready() -> void:
	_initialize_flight_actions()
	load_settings()
	apply_graphics_settings()


func reset_to_defaults() -> void:
	invert_mouse_pitch = DEFAULT_INVERT_MOUSE_PITCH
	invert_gamepad_pitch = DEFAULT_INVERT_GAMEPAD_PITCH
	invert_yaw = DEFAULT_INVERT_YAW
	invert_roll = DEFAULT_INVERT_ROLL
	mouse_x_as_roll = DEFAULT_MOUSE_X_AS_ROLL

	mouse_sensitivity = DEFAULT_MOUSE_SENSITIVITY
	mouse_sensitivity_horizontal = DEFAULT_MOUSE_SENSITIVITY_HORIZONTAL
	mouse_sensitivity_vertical = DEFAULT_MOUSE_SENSITIVITY_VERTICAL
	mouse_expo = DEFAULT_MOUSE_EXPO
	mouse_deadzone = DEFAULT_MOUSE_DEADZONE
	mouse_spring_return = DEFAULT_MOUSE_SPRING_RETURN

	gamepad_sensitivity = DEFAULT_GAMEPAD_SENSITIVITY
	gamepad_deadzone = DEFAULT_GAMEPAD_DEADZONE
	gamepad_expo = DEFAULT_GAMEPAD_EXPO

	base_fov = DEFAULT_BASE_FOV
	camera_shake_scale = DEFAULT_CAMERA_SHAKE_SCALE
	window_mode = DEFAULT_WINDOW_MODE
	resolution = DEFAULT_RESOLUTION
	fps_limit = DEFAULT_FPS_LIMIT
	show_fps_counter = DEFAULT_SHOW_FPS_COUNTER
	selected_game_mode = GameMode.RACE
	selected_ship_index = 0
	_reset_flight_bindings_to_defaults()

	apply_graphics_settings()
	save_settings()


func load_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	var err: Error = config.load(SAVE_PATH)
	if err == ERR_FILE_NOT_FOUND:
		save_settings()
		return
	if err != OK:
		push_error("Could not load settings from %s (error %d)." % [SAVE_PATH, err])
		return
	_load_flight_bindings(config)

	invert_mouse_pitch = _read_bool(config, "controls", "invert_mouse_pitch", DEFAULT_INVERT_MOUSE_PITCH)
	invert_gamepad_pitch = _read_bool(config, "controls", "invert_gamepad_pitch", DEFAULT_INVERT_GAMEPAD_PITCH)
	invert_yaw = _read_bool(config, "controls", "invert_yaw", DEFAULT_INVERT_YAW)
	invert_roll = _read_bool(config, "controls", "invert_roll", DEFAULT_INVERT_ROLL)
	mouse_x_as_roll = _read_bool(config, "controls", "mouse_x_as_roll", DEFAULT_MOUSE_X_AS_ROLL)

	mouse_sensitivity = _read_float(config, "controls", "mouse_sensitivity", DEFAULT_MOUSE_SENSITIVITY, 0.1, 3.0)
	mouse_sensitivity_horizontal = _read_float(config, "controls", "mouse_sensitivity_horizontal", mouse_sensitivity, 0.1, 3.0)
	mouse_sensitivity_vertical = _read_float(config, "controls", "mouse_sensitivity_vertical", mouse_sensitivity, 0.1, 3.0)
	mouse_expo = _read_float(config, "controls", "mouse_expo", DEFAULT_MOUSE_EXPO, 0.5, 3.0)
	mouse_deadzone = _read_float(config, "controls", "mouse_deadzone", DEFAULT_MOUSE_DEADZONE, 0.0, 80.0)
	mouse_spring_return = _read_float(config, "controls", "mouse_spring_return", DEFAULT_MOUSE_SPRING_RETURN, 0.1, 10.0)

	gamepad_sensitivity = _read_float(config, "controls", "gamepad_sensitivity", DEFAULT_GAMEPAD_SENSITIVITY, 0.1, 3.0)
	gamepad_deadzone = _read_float(config, "controls", "gamepad_deadzone", DEFAULT_GAMEPAD_DEADZONE, 0.01, 0.5)
	gamepad_expo = _read_float(config, "controls", "gamepad_expo", DEFAULT_GAMEPAD_EXPO, 0.5, 3.0)

	base_fov = _read_float(config, "display", "base_fov", DEFAULT_BASE_FOV, 60.0, 110.0)
	camera_shake_scale = _read_float(config, "display", "camera_shake_scale", DEFAULT_CAMERA_SHAKE_SCALE, 0.0, 2.0)
	window_mode = _read_int(
		config,
		"display",
		"window_mode",
		DEFAULT_WINDOW_MODE,
		WINDOW_MODE_WINDOWED,
		WINDOW_MODE_BORDERLESS
	)
	resolution = _read_resolution(config, "display", "resolution", DEFAULT_RESOLUTION)
	fps_limit = _read_fps_limit(config, "display", "fps_limit", DEFAULT_FPS_LIMIT)
	show_fps_counter = _read_bool(
		config,
		"display",
		"show_fps_counter",
		DEFAULT_SHOW_FPS_COUNTER
	)
	selected_ship_index = _read_int(config, "ship", "selected_ship_index", 0, 0, 2)

	settings_changed.emit()


func set_window_mode(mode_value: int) -> void:
	if mode_value < WINDOW_MODE_WINDOWED or mode_value > WINDOW_MODE_BORDERLESS:
		push_error("Unsupported graphics window mode: %d." % mode_value)
		return
	window_mode = mode_value
	_commit_graphics_settings()


func set_resolution(resolution_value: Vector2i) -> void:
	if not GRAPHICS_RESOLUTIONS.has(resolution_value):
		push_error("Unsupported graphics resolution: %s." % resolution_value)
		return
	resolution = resolution_value
	_commit_graphics_settings()


func set_fps_limit(fps_limit_value: int) -> void:
	if not GRAPHICS_FPS_LIMITS.has(fps_limit_value):
		push_error("Unsupported FPS limit: %d." % fps_limit_value)
		return
	fps_limit = fps_limit_value
	_commit_graphics_settings()


func set_show_fps_counter(enabled: bool) -> void:
	show_fps_counter = enabled
	_commit_graphics_settings()


func _commit_graphics_settings() -> void:
	apply_graphics_settings()
	save_settings()


func apply_graphics_settings() -> void:
	Engine.max_fps = fps_limit
	var active_screen: int = DisplayServer.window_get_current_screen()
	match window_mode:
		WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		WINDOW_MODE_BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			var full_screen_size: Vector2i = DisplayServer.screen_get_size(active_screen)
			var full_screen_origin: Vector2i = DisplayServer.screen_get_position(active_screen)
			DisplayServer.window_set_size(full_screen_size)
			DisplayServer.window_set_position(full_screen_origin)
		WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var usable_rect: Rect2i = DisplayServer.screen_get_usable_rect(active_screen)
			if usable_rect.size.x <= 0 or usable_rect.size.y <= 0:
				push_error("The active screen has no usable window area.")
				return
			var clamped_size: Vector2i = Vector2i(
				mini(resolution.x, usable_rect.size.x),
				mini(resolution.y, usable_rect.size.y)
			)
			var centered_offset: Vector2i = Vector2i(
				floori(float(usable_rect.size.x - clamped_size.x) / 2.0),
				floori(float(usable_rect.size.y - clamped_size.y) / 2.0)
			)
			var centered_origin: Vector2i = usable_rect.position + centered_offset
			DisplayServer.window_set_size(clamped_size)
			DisplayServer.window_set_position(centered_origin)
		_:
			push_error("Unsupported graphics window mode: %d." % window_mode)


func set_selected_ship_index(index: int) -> void:
	selected_ship_index = clampi(index, 0, 2)
	save_settings()


func reset_flight_bindings_to_defaults() -> void:
	_reset_flight_bindings_to_defaults()
	save_settings()


func get_rebindable_actions() -> Array[String]:
	var actions: Array[String] = []
	for action_name: String in REBINDABLE_ACTIONS:
		actions.append(action_name)
	return actions


func get_action_display_name(action_name: String) -> String:
	return str(ACTION_DISPLAY_NAMES.get(action_name, action_name))


func get_action_binding_label(action_name: String) -> String:
	var keyboard_label: String = get_action_slot_binding_label(action_name, false)
	var controller_label: String = get_action_slot_binding_label(action_name, true)
	return "%s / %s" % [keyboard_label, controller_label]


func get_action_slot_binding_label(action_name: String, controller_slot: bool) -> String:
	if not _flight_bindings.has(action_name):
		return "UNBOUND"
	var slot_name: String = "controller" if controller_slot else "keyboard"
	var binding_data: Variant = _flight_bindings[action_name].get(slot_name)
	if typeof(binding_data) != TYPE_DICTIONARY:
		return "UNBOUND"
	var binding_event: InputEvent = _event_from_binding_data(binding_data, controller_slot)
	if binding_event == null:
		return "UNBOUND"
	return _format_binding_event(binding_event)


func get_action_controller_binding_event(action_name: String) -> InputEvent:
	return _controller_binding_events.get(action_name) as InputEvent


func has_keyboard_binding(action_name: String) -> bool:
	if not _flight_bindings.has(action_name):
		return false
	var binding_data: Variant = _flight_bindings[action_name].get("keyboard")
	return typeof(binding_data) == TYPE_DICTIONARY


func set_action_binding(
	action_name: String,
	controller_slot: bool,
	binding_event: InputEvent
) -> bool:
	if not _flight_bindings.has(action_name):
		push_error("Cannot bind unknown flight action: %s." % action_name)
		return false
	if binding_event == null:
		push_error("Cannot assign an empty binding to flight action %s." % action_name)
		return false
	var valid_event: bool = (
		(binding_event is InputEventJoypadButton or binding_event is InputEventJoypadMotion)
		if controller_slot
		else (binding_event is InputEventKey or binding_event is InputEventMouseButton)
	)
	if not valid_event:
		push_error("Binding type does not match the requested slot for %s." % action_name)
		return false

	var event_copy: InputEvent = binding_event.duplicate() as InputEvent
	event_copy.device = -1
	_replace_flight_binding(action_name, controller_slot, event_copy)
	save_settings()
	return true


func _initialize_flight_actions() -> void:
	for action_name: String in REBINDABLE_ACTIONS:
		if InputMap.has_action(action_name):
			InputMap.erase_action(action_name)
		InputMap.add_action(action_name, 0.15)
		_flight_bindings[action_name] = {}
		_controller_binding_events.erase(action_name)
		for controller_slot: bool in [false, true]:
			var default_event: InputEvent = _make_default_binding(
				action_name,
				controller_slot
			)
			if default_event != null:
				_replace_flight_binding(action_name, controller_slot, default_event)


func _reset_flight_bindings_to_defaults() -> void:
	for action_name: String in REBINDABLE_ACTIONS:
		if not _flight_bindings.has(action_name):
			_flight_bindings[action_name] = {}
		_flight_bindings[action_name].clear()
		_controller_binding_events.erase(action_name)
		InputMap.action_erase_events(action_name)
		for controller_slot: bool in [false, true]:
			var default_event: InputEvent = _make_default_binding(
				action_name,
				controller_slot
			)
			if default_event != null:
				_replace_flight_binding(action_name, controller_slot, default_event)


func _make_default_binding(
	action_name: String,
	controller_slot: bool
) -> InputEvent:
	if controller_slot:
		match action_name:
			"ship_fire":
				return _make_joypad_motion(JOY_AXIS_TRIGGER_RIGHT, 1.0)
			"ship_toggle_weapon":
				return _make_joypad_button(JOY_BUTTON_LEFT_SHOULDER)
			"ship_deploy_flares":
				return _make_joypad_button(JOY_BUTTON_RIGHT_SHOULDER)
			"ship_boost":
				return _make_joypad_button(JOY_BUTTON_A)
			"ship_thrust_forward":
				return _make_joypad_motion(JOY_AXIS_LEFT_Y, -1.0)
			"ship_thrust_backward":
				return _make_joypad_motion(JOY_AXIS_LEFT_Y, 1.0)
			"ship_strafe_left":
				return _make_joypad_button(JOY_BUTTON_DPAD_LEFT)
			"ship_strafe_right":
				return _make_joypad_button(JOY_BUTTON_DPAD_RIGHT)
			"ship_strafe_up":
				return _make_joypad_button(JOY_BUTTON_DPAD_UP)
			"ship_strafe_down":
				return _make_joypad_button(JOY_BUTTON_DPAD_DOWN)
			"ship_roll_left":
				return _make_joypad_motion(JOY_AXIS_RIGHT_X, -1.0)
			"ship_roll_right":
				return _make_joypad_motion(JOY_AXIS_RIGHT_X, 1.0)
			"ship_pitch_up":
				return _make_joypad_motion(JOY_AXIS_RIGHT_Y, -1.0)
			"ship_pitch_down":
				return _make_joypad_motion(JOY_AXIS_RIGHT_Y, 1.0)
			"ship_yaw_left":
				return _make_joypad_motion(JOY_AXIS_LEFT_X, -1.0)
			"ship_yaw_right":
				return _make_joypad_motion(JOY_AXIS_LEFT_X, 1.0)
			"ship_toggle_camera":
				return _make_joypad_button(JOY_BUTTON_Y)
		return null

	match action_name:
		"ship_fire":
			return _make_mouse_button(MOUSE_BUTTON_LEFT)
		"ship_toggle_weapon":
			return _make_key(KEY_TAB)
		"ship_deploy_flares":
			return _make_key(KEY_F)
		"ship_boost":
			return _make_key(KEY_SHIFT)
		"ship_thrust_forward":
			return _make_key(KEY_W)
		"ship_thrust_backward":
			return _make_key(KEY_S)
		"ship_strafe_left":
			return _make_key(KEY_A)
		"ship_strafe_right":
			return _make_key(KEY_D)
		"ship_strafe_up":
			return _make_key(KEY_SPACE)
		"ship_strafe_down":
			return _make_key(KEY_CTRL)
		"ship_roll_left":
			return _make_key(KEY_Q)
		"ship_roll_right":
			return _make_key(KEY_E)
		"ship_pitch_up":
			return _make_key(KEY_UP)
		"ship_pitch_down":
			return _make_key(KEY_DOWN)
		"ship_yaw_left":
			return _make_key(KEY_LEFT)
		"ship_yaw_right":
			return _make_key(KEY_RIGHT)
		"ship_toggle_camera":
			return _make_key(KEY_V)
		"ship_toggle_mouse_flight":
			return _make_key(KEY_M)
	return null


func _make_key(key_code: Key) -> InputEventKey:
	var key_event: InputEventKey = InputEventKey.new()
	key_event.physical_keycode = key_code
	return key_event


func _make_mouse_button(button_index: MouseButton) -> InputEventMouseButton:
	var mouse_event: InputEventMouseButton = InputEventMouseButton.new()
	mouse_event.button_index = button_index
	return mouse_event


func _make_joypad_button(button_index: JoyButton) -> InputEventJoypadButton:
	var joypad_event: InputEventJoypadButton = InputEventJoypadButton.new()
	joypad_event.device = -1
	joypad_event.button_index = button_index
	return joypad_event


func _make_joypad_motion(axis: JoyAxis, axis_value: float) -> InputEventJoypadMotion:
	var joypad_event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	joypad_event.device = -1
	joypad_event.axis = axis
	joypad_event.axis_value = axis_value
	return joypad_event


func _replace_flight_binding(
	action_name: String,
	controller_slot: bool,
	binding_event: InputEvent
) -> void:
	var slot_name: String = "controller" if controller_slot else "keyboard"
	_flight_bindings[action_name][slot_name] = _binding_data_from_event(binding_event)
	if controller_slot:
		_controller_binding_events[action_name] = binding_event
	_rebuild_input_action(action_name)


func _rebuild_input_action(action_name: String) -> void:
	InputMap.action_erase_events(action_name)
	for slot_name: String in ["keyboard", "controller"]:
		if not _flight_bindings[action_name].has(slot_name):
			continue
		var is_controller: bool = slot_name == "controller"
		var binding_data: Dictionary = _flight_bindings[action_name][slot_name]
		var binding_event: InputEvent = _event_from_binding_data(
			binding_data,
			is_controller
		)
		if binding_event != null:
			InputMap.action_add_event(action_name, binding_event)


func _binding_data_from_event(binding_event: InputEvent) -> Dictionary:
	if binding_event is InputEventKey:
		var key_event: InputEventKey = binding_event as InputEventKey
		return {
			"type": "key",
			"keycode": int(key_event.keycode),
			"physical_keycode": int(key_event.physical_keycode),
			"shift": key_event.shift_pressed,
			"ctrl": key_event.ctrl_pressed,
			"alt": key_event.alt_pressed,
			"meta": key_event.meta_pressed
		}
	if binding_event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = binding_event as InputEventMouseButton
		return {"type": "mouse", "button_index": int(mouse_event.button_index)}
	if binding_event is InputEventJoypadButton:
		var joypad_button: InputEventJoypadButton = binding_event as InputEventJoypadButton
		return {"type": "joy_button", "button_index": int(joypad_button.button_index)}
	if binding_event is InputEventJoypadMotion:
		var joypad_motion: InputEventJoypadMotion = binding_event as InputEventJoypadMotion
		return {
			"type": "joy_axis",
			"axis": int(joypad_motion.axis),
			"axis_sign": -1 if joypad_motion.axis_value < 0.0 else 1
		}
	push_error("Unsupported input event type for flight binding.")
	return {}


func _event_from_binding_data(data: Variant, controller_slot: bool) -> InputEvent:
	if typeof(data) != TYPE_DICTIONARY:
		return null
	var binding_data: Dictionary = data
	var event_type: String = str(binding_data.get("type", ""))
	match event_type:
		"key":
			if controller_slot:
				return null
			var key_event: InputEventKey = InputEventKey.new()
			key_event.device = -1
			key_event.keycode = int(binding_data.get("keycode", 0)) as Key
			key_event.physical_keycode = int(binding_data.get("physical_keycode", 0)) as Key
			key_event.shift_pressed = bool(binding_data.get("shift", false))
			key_event.ctrl_pressed = bool(binding_data.get("ctrl", false))
			key_event.alt_pressed = bool(binding_data.get("alt", false))
			key_event.meta_pressed = bool(binding_data.get("meta", false))
			if key_event.keycode == KEY_NONE and key_event.physical_keycode == KEY_NONE:
				return null
			return key_event
		"mouse":
			if controller_slot:
				return null
			var mouse_button: int = int(binding_data.get("button_index", 0))
			if mouse_button < MOUSE_BUTTON_LEFT or mouse_button > 9:
				return null
			var mouse_event: InputEventMouseButton = InputEventMouseButton.new()
			mouse_event.device = -1
			mouse_event.button_index = mouse_button as MouseButton
			return mouse_event
		"joy_button":
			if not controller_slot:
				return null
			var button: int = int(binding_data.get("button_index", -1))
			if button < 0 or button >= JOY_BUTTON_MAX:
				return null
			var joypad_button: InputEventJoypadButton = InputEventJoypadButton.new()
			joypad_button.device = -1
			joypad_button.button_index = button as JoyButton
			return joypad_button
		"joy_axis":
			if not controller_slot:
				return null
			var axis: int = int(binding_data.get("axis", -1))
			if axis < 0 or axis >= JOY_AXIS_MAX:
				return null
			var axis_sign: int = int(binding_data.get("axis_sign", 0))
			if axis_sign != -1 and axis_sign != 1:
				return null
			return _make_joypad_motion(axis as JoyAxis, float(axis_sign))
	return null


func _format_binding_event(binding_event: InputEvent) -> String:
	if binding_event is InputEventKey:
		var key_event: InputEventKey = binding_event as InputEventKey
		if key_event.physical_keycode == KEY_SHIFT:
			return "Shift"
		if key_event.physical_keycode == KEY_CTRL:
			return "Ctrl"
		var key_code: Key = (
			key_event.physical_keycode
			if key_event.physical_keycode != KEY_NONE
			else key_event.keycode
		)
		return OS.get_keycode_string(key_code)
	if binding_event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = binding_event as InputEventMouseButton
		match mouse_event.button_index:
			MOUSE_BUTTON_LEFT:
				return "Left Mouse"
			MOUSE_BUTTON_RIGHT:
				return "Right Mouse"
			MOUSE_BUTTON_MIDDLE:
				return "Middle Mouse"
		return "Mouse %d" % mouse_event.button_index
	if binding_event is InputEventJoypadButton:
		var joypad_button: InputEventJoypadButton = binding_event as InputEventJoypadButton
		match joypad_button.button_index:
			JOY_BUTTON_A:
				return "A"
			JOY_BUTTON_B:
				return "B"
			JOY_BUTTON_X:
				return "X"
			JOY_BUTTON_Y:
				return "Y"
			JOY_BUTTON_BACK:
				return "Back"
			JOY_BUTTON_START:
				return "Start"
			JOY_BUTTON_LEFT_STICK:
				return "L3"
			JOY_BUTTON_RIGHT_STICK:
				return "R3"
			JOY_BUTTON_LEFT_SHOULDER:
				return "LB"
			JOY_BUTTON_RIGHT_SHOULDER:
				return "RB"
			JOY_BUTTON_DPAD_UP:
				return "D-pad Up"
			JOY_BUTTON_DPAD_DOWN:
				return "D-pad Down"
			JOY_BUTTON_DPAD_LEFT:
				return "D-pad Left"
			JOY_BUTTON_DPAD_RIGHT:
				return "D-pad Right"
		return "Button %d" % joypad_button.button_index
	if binding_event is InputEventJoypadMotion:
		var joypad_motion: InputEventJoypadMotion = binding_event as InputEventJoypadMotion
		var direction: String = "+" if joypad_motion.axis_value > 0.0 else "-"
		match joypad_motion.axis:
			JOY_AXIS_LEFT_X:
				return "Left Stick X%s" % direction
			JOY_AXIS_LEFT_Y:
				return "Left Stick Y%s" % direction
			JOY_AXIS_RIGHT_X:
				return "Right Stick X%s" % direction
			JOY_AXIS_RIGHT_Y:
				return "Right Stick Y%s" % direction
			JOY_AXIS_TRIGGER_LEFT:
				return "LT"
			JOY_AXIS_TRIGGER_RIGHT:
				return "RT"
		return "Axis %d%s" % [joypad_motion.axis, direction]
	return "UNBOUND"


func _load_flight_bindings(config: ConfigFile) -> void:
	var stored_value: Variant = config.get_value("controls", "flight_bindings", {})
	if typeof(stored_value) != TYPE_DICTIONARY:
		push_error("Saved flight bindings are invalid; using defaults.")
		return
	var stored_bindings: Dictionary = stored_value
	for action_name: String in REBINDABLE_ACTIONS:
		var action_value: Variant = stored_bindings.get(action_name, {})
		if typeof(action_value) != TYPE_DICTIONARY:
			push_error("Saved bindings for %s are invalid; using defaults." % action_name)
			continue
		var action_slots: Dictionary = action_value
		for slot_name: String in ["keyboard", "controller"]:
			if not action_slots.has(slot_name):
				continue
			var controller_slot: bool = slot_name == "controller"
			var binding_event: InputEvent = _event_from_binding_data(
				action_slots[slot_name],
				controller_slot
			)
			if binding_event == null:
				push_error(
					"Saved %s binding for %s is invalid; using its default."
					% [slot_name, action_name]
				)
				continue
			_replace_flight_binding(action_name, controller_slot, binding_event)


func get_ship_archetype(index: int) -> ShipArchetype:
	match clampi(index, 0, SHIP_ARCHETYPE_COUNT - 1):
		0:
			return ShipArchetype.new(
				"Interceptor",
				"Ultra-Agile Dogfighter",
				10,
				8,
				6,
				1.30,
				1.05,
				75.0,
				75.0,
				1
			)
		1:
			return ShipArchetype.new(
				"Striker",
				"High-Speed Sprinter",
				8,
				10,
				6,
				1.05,
				1.30,
				75.0,
				75.0,
				1
			)
		_:
			return ShipArchetype.new(
				"Bastion",
				"Heavy Armored Gunship",
				7,
				7,
				10,
				0.90,
				0.90,
				140.0,
				140.0,
				2
			)


func save_settings() -> void:
	var config: ConfigFile = ConfigFile.new()

	config.set_value("controls", "invert_mouse_pitch", invert_mouse_pitch)
	config.set_value("controls", "invert_gamepad_pitch", invert_gamepad_pitch)
	config.set_value("controls", "invert_yaw", invert_yaw)
	config.set_value("controls", "invert_roll", invert_roll)
	config.set_value("controls", "mouse_x_as_roll", mouse_x_as_roll)

	config.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	config.set_value("controls", "mouse_sensitivity_horizontal", mouse_sensitivity_horizontal)
	config.set_value("controls", "mouse_sensitivity_vertical", mouse_sensitivity_vertical)
	config.set_value("controls", "mouse_expo", mouse_expo)
	config.set_value("controls", "mouse_deadzone", mouse_deadzone)
	config.set_value("controls", "mouse_spring_return", mouse_spring_return)

	config.set_value("controls", "gamepad_sensitivity", gamepad_sensitivity)
	config.set_value("controls", "gamepad_deadzone", gamepad_deadzone)
	config.set_value("controls", "gamepad_expo", gamepad_expo)

	config.set_value("display", "base_fov", base_fov)
	config.set_value("display", "camera_shake_scale", camera_shake_scale)
	config.set_value("display", "window_mode", window_mode)
	config.set_value("display", "resolution", resolution)
	config.set_value("display", "fps_limit", fps_limit)
	config.set_value("display", "show_fps_counter", show_fps_counter)
	config.set_value("ship", "selected_ship_index", clampi(selected_ship_index, 0, 2))
	config.set_value("controls", "flight_bindings", _flight_bindings)

	var err: Error = config.save(SAVE_PATH)
	if err != OK:
		push_error("Could not save settings to %s (error %d)." % [SAVE_PATH, err])
		return
	settings_changed.emit()


func _read_bool(config: ConfigFile, section: String, key: String, default_value: bool) -> bool:
	var value: Variant = config.get_value(section, key, default_value)
	if typeof(value) != TYPE_BOOL:
		return default_value
	return bool(value)


func _read_float(
	config: ConfigFile,
	section: String,
	key: String,
	default_value: float,
	minimum: float,
	maximum: float
) -> float:
	var value: Variant = config.get_value(section, key, default_value)
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return default_value
	return clampf(float(value), minimum, maximum)


func _read_int(
	config: ConfigFile,
	section: String,
	key: String,
	default_value: int,
	minimum: int,
	maximum: int
) -> int:
	var value: Variant = config.get_value(section, key, default_value)
	if typeof(value) != TYPE_INT:
		return default_value
	return clampi(int(value), minimum, maximum)


func _read_resolution(
	config: ConfigFile,
	section: String,
	key: String,
	default_value: Vector2i
) -> Vector2i:
	var value: Variant = config.get_value(section, key, default_value)
	if typeof(value) != TYPE_VECTOR2I:
		return default_value
	var loaded_resolution: Vector2i = Vector2i(value)
	if not GRAPHICS_RESOLUTIONS.has(loaded_resolution):
		return default_value
	return loaded_resolution


func _read_fps_limit(
	config: ConfigFile,
	section: String,
	key: String,
	default_value: int
) -> int:
	var loaded_fps_limit: int = _read_int(config, section, key, default_value, 0, 240)
	if not GRAPHICS_FPS_LIMITS.has(loaded_fps_limit):
		return default_value
	return loaded_fps_limit