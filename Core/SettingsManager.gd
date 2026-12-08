extends Node

## Global Settings Manager singleton (user://settings.cfg persistence).

signal settings_changed

enum GameMode { TEST_ENVIRONMENT, RACE }

const SAVE_PATH: String = "user://settings.cfg"

const DEFAULT_INVERT_MOUSE_PITCH: bool = false
const DEFAULT_INVERT_GAMEPAD_PITCH: bool = true
const DEFAULT_INVERT_YAW: bool = false
const DEFAULT_INVERT_ROLL: bool = false
const DEFAULT_MOUSE_X_AS_ROLL: bool = false
const DEFAULT_MOUSE_SENSITIVITY: float = 1.0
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

var invert_mouse_pitch: bool = DEFAULT_INVERT_MOUSE_PITCH
var invert_gamepad_pitch: bool = DEFAULT_INVERT_GAMEPAD_PITCH
var invert_yaw: bool = DEFAULT_INVERT_YAW
var invert_roll: bool = DEFAULT_INVERT_ROLL
var mouse_x_as_roll: bool = DEFAULT_MOUSE_X_AS_ROLL

var mouse_sensitivity: float = DEFAULT_MOUSE_SENSITIVITY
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
var selected_ship_index: int = 0:
	set(value):
		selected_ship_index = clampi(value, 0, 2)


func _ready() -> void:
	load_settings()
	apply_graphics_settings()


func reset_to_defaults() -> void:
	invert_mouse_pitch = DEFAULT_INVERT_MOUSE_PITCH
	invert_gamepad_pitch = DEFAULT_INVERT_GAMEPAD_PITCH
	invert_yaw = DEFAULT_INVERT_YAW
	invert_roll = DEFAULT_INVERT_ROLL
	mouse_x_as_roll = DEFAULT_MOUSE_X_AS_ROLL

	mouse_sensitivity = DEFAULT_MOUSE_SENSITIVITY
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

	invert_mouse_pitch = _read_bool(config, "controls", "invert_mouse_pitch", DEFAULT_INVERT_MOUSE_PITCH)
	invert_gamepad_pitch = _read_bool(config, "controls", "invert_gamepad_pitch", DEFAULT_INVERT_GAMEPAD_PITCH)
	invert_yaw = _read_bool(config, "controls", "invert_yaw", DEFAULT_INVERT_YAW)
	invert_roll = _read_bool(config, "controls", "invert_roll", DEFAULT_INVERT_ROLL)
	mouse_x_as_roll = _read_bool(config, "controls", "mouse_x_as_roll", DEFAULT_MOUSE_X_AS_ROLL)

	mouse_sensitivity = _read_float(config, "controls", "mouse_sensitivity", DEFAULT_MOUSE_SENSITIVITY, 0.1, 3.0)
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
