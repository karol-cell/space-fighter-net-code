extends Node

## Global Settings Manager singleton (user://settings.cfg persistence).

signal settings_changed

enum GameMode { TEST_ENVIRONMENT, RACE, DEATHMATCH, SOLO_TIME_TRIAL, SOLO_DUEL_AI }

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

const VISUAL_SHIP_VARIANT_COUNT: int = 3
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
const GRAPHICS_FPS_LIMITS: Array[int] = [30, 60, 120, 144, 240, 360, 0]

# --- 3D Graphics & Performance Constants ---
const QUALITY_PRESET_LOW: int = 0
const QUALITY_PRESET_MEDIUM: int = 1
const QUALITY_PRESET_HIGH: int = 2
const QUALITY_PRESET_ULTRA: int = 3
const QUALITY_PRESET_CUSTOM: int = 4

const RENDER_SCALES: Array[float] = [0.50, 0.67, 0.75, 0.85, 1.00]
const SHADOWS_OFF: int = 0
const SHADOWS_LOW: int = 1
const SHADOWS_MEDIUM: int = 2
const SHADOWS_HIGH: int = 3

const REFLECTIONS_OFF: int = 0
const REFLECTIONS_MEDIUM: int = 1
const REFLECTIONS_HIGH: int = 2

const GLOW_OFF: int = 0
const GLOW_LOW: int = 1
const GLOW_HIGH: int = 2

const AA_OFF: int = 0
const AA_FXAA: int = 1
const AA_MSAA_2X: int = 2
const AA_MSAA_4X: int = 3

const SKY_LOW: int = 0
const SKY_MEDIUM: int = 1
const SKY_HIGH: int = 2

const PARTICLES_LOW: int = 0
const PARTICLES_MEDIUM: int = 1
const PARTICLES_HIGH: int = 2

# --- Session Rules & Match Configuration Presets (All Modes) ---
const DM_TIME_LIMIT_OPTIONS: Array[int] = [180, 300, 600, 900, 0]
const DM_KILL_LIMIT_OPTIONS: Array[int] = [5, 10, 15, 25, 0]
const DM_SPAWN_PROTECTION_OPTIONS: Array[float] = [0.0, 3.0, 5.0]
const MOON_DENSITY_OPTIONS: Array[int] = [0, 1, 2]
const RACE_CHECKPOINT_OPTIONS: Array[int] = [4, 6, 8, 10]
const SOLO_TT_CHECKPOINT_OPTIONS: Array[int] = [5, 6, 7, 8, 9, 10]
const RACE_TIME_LIMIT_OPTIONS: Array[int] = [180, 300, 600, 0]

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
	"ship_toggle_mouse_flight",
	"ship_toggle_targeting"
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
	"ship_toggle_mouse_flight": "Toggle mouse flight",
	"ship_toggle_targeting": "Toggle HUD target brackets"
}

var SHIP_ARCHETYPE_COUNT: int:
	get:
		return get_ship_archetype_count()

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

# --- HUD Customization Settings (persisted in [hud] section) ---
var hud_enabled: bool = true
var hud_show_crosshair: bool = true
var hud_show_outer_zone: bool = true
var hud_show_inner_zone: bool = true
var hud_show_shield_hull_arcs: bool = true
var hud_show_weapon_symbol: bool = true
var hud_show_target_markers: bool = true
var hud_show_lead_pip: bool = true
var hud_show_player_names: bool = true
var hud_show_gate_symbols: bool = true
var hud_show_telemetry_corners: bool = true
var hud_show_match_header: bool = true
var hud_show_scoreboard: bool = true
var hud_show_warnings: bool = true
var hud_show_hitmarker: bool = true
var hud_show_damage_vignette: bool = true
var hud_show_waypoints: bool = true
var solo_time_trial_checkpoints: int = 7
var solo_time_trial_seed: int = 0
var solo_time_trial_best_ms: int = -1
var solo_duel_ai_difficulty: int = 1
var solo_duel_ai_target_kills: int = 3
var reopen_single_player_menu: bool = false

var quality_preset: int = QUALITY_PRESET_MEDIUM
var render_scale_index: int = 3
var shadows_quality: int = SHADOWS_LOW
var gi_sdfgi_enabled: bool = false
var reflections_quality: int = REFLECTIONS_OFF
var glow_quality: int = GLOW_LOW
var aa_mode: int = AA_FXAA
var sky_quality: int = SKY_MEDIUM
var particles_quality: int = PARTICLES_MEDIUM
var rcs_thrusters_enabled: bool = true
var cockpit_space_dust_enabled: bool = true

var selected_game_mode: GameMode = GameMode.RACE

# Session settings (Host-configurable per mode, persisted locally as defaults)
var dm_time_limit_sec: int = 600
var dm_kill_limit: int = 10
var dm_spawn_protection_sec: float = 3.0
var dm_moon_density: int = 1
var dm_powerup_gates_enabled: bool = true

var race_checkpoint_count: int = 6
var race_time_limit_sec: int = 0
var race_weapons_enabled: bool = true
var race_moon_density: int = 1
var race_powerup_gates_enabled: bool = true

var test_hub_protection: bool = true
var test_dummy_auto_respawn: bool = true
var test_lock_turret_enabled: bool = true
var test_infinite_ammo: bool = false
var _flight_bindings: Dictionary[String, Dictionary] = {}
var _controller_binding_events: Dictionary[String, InputEvent] = {}
var _ship_archetypes: Array[ShipArchetype] = []
var selected_ship_index: int = 0:
	set(value):
		selected_ship_index = clamp_ship_index(value)


func _ready() -> void:
	_ensure_ship_archetypes_initialized()
	_apply_preset_fields_internal(_get_platform_default_quality_preset())
	_initialize_flight_actions()
	load_settings()
	apply_graphics_settings()


func _get_platform_default_quality_preset() -> int:
	if OS.get_name() == "macOS":
		return QUALITY_PRESET_LOW
	return QUALITY_PRESET_MEDIUM


func get_preset_graphics_dict(preset_id: int) -> Dictionary:
	match preset_id:
		QUALITY_PRESET_LOW:
			return {
				"render_scale_index": 1,
				"shadows_quality": SHADOWS_OFF,
				"gi_sdfgi_enabled": false,
				"reflections_quality": REFLECTIONS_OFF,
				"glow_quality": GLOW_OFF,
				"aa_mode": AA_OFF,
				"sky_quality": SKY_LOW,
				"particles_quality": PARTICLES_LOW
			}
		QUALITY_PRESET_MEDIUM:
			return {
				"render_scale_index": 3,
				"shadows_quality": SHADOWS_LOW,
				"gi_sdfgi_enabled": false,
				"reflections_quality": REFLECTIONS_OFF,
				"glow_quality": GLOW_LOW,
				"aa_mode": AA_FXAA,
				"sky_quality": SKY_MEDIUM,
				"particles_quality": PARTICLES_MEDIUM
			}
		QUALITY_PRESET_HIGH:
			return {
				"render_scale_index": 4,
				"shadows_quality": SHADOWS_MEDIUM,
				"gi_sdfgi_enabled": false,
				"reflections_quality": REFLECTIONS_MEDIUM,
				"glow_quality": GLOW_HIGH,
				"aa_mode": AA_MSAA_2X,
				"sky_quality": SKY_HIGH,
				"particles_quality": PARTICLES_HIGH
			}
		QUALITY_PRESET_ULTRA:
			return {
				"render_scale_index": 4,
				"shadows_quality": SHADOWS_HIGH,
				"gi_sdfgi_enabled": true,
				"reflections_quality": REFLECTIONS_HIGH,
				"glow_quality": GLOW_HIGH,
				"aa_mode": AA_MSAA_4X,
				"sky_quality": SKY_HIGH,
				"particles_quality": PARTICLES_HIGH
			}
		_:
			return {
				"render_scale_index": render_scale_index,
				"shadows_quality": shadows_quality,
				"gi_sdfgi_enabled": gi_sdfgi_enabled,
				"reflections_quality": reflections_quality,
				"glow_quality": glow_quality,
				"aa_mode": aa_mode,
				"sky_quality": sky_quality,
				"particles_quality": particles_quality
			}


func detect_matching_quality_preset(cfg_dict: Dictionary) -> int:
	for preset_candidate: int in [
		QUALITY_PRESET_LOW,
		QUALITY_PRESET_MEDIUM,
		QUALITY_PRESET_HIGH,
		QUALITY_PRESET_ULTRA
	]:
		var target: Dictionary = get_preset_graphics_dict(preset_candidate)
		var all_match: bool = true
		for key: String in target.keys():
			if cfg_dict.get(key) != target[key]:
				all_match = false
				break
		if all_match:
			return preset_candidate
	return QUALITY_PRESET_CUSTOM


func _apply_preset_fields_internal(preset_id: int) -> void:
	var clamped_preset: int = clampi(preset_id, QUALITY_PRESET_LOW, QUALITY_PRESET_ULTRA)
	var data: Dictionary = get_preset_graphics_dict(clamped_preset)
	quality_preset = clamped_preset
	render_scale_index = int(data["render_scale_index"])
	shadows_quality = int(data["shadows_quality"])
	gi_sdfgi_enabled = bool(data["gi_sdfgi_enabled"])
	reflections_quality = int(data["reflections_quality"])
	glow_quality = int(data["glow_quality"])
	aa_mode = int(data["aa_mode"])
	sky_quality = int(data["sky_quality"])
	particles_quality = int(data["particles_quality"])


func get_render_scale() -> float:
	var idx: int = clampi(render_scale_index, 0, RENDER_SCALES.size() - 1)
	return RENDER_SCALES[idx]


func get_particle_budget_multiplier() -> float:
	match particles_quality:
		PARTICLES_LOW:
			return 0.32
		PARTICLES_MEDIUM:
			return 0.62
		_:
			return 1.0


func are_dynamic_combat_lights_enabled() -> bool:
	return particles_quality > PARTICLES_LOW


func are_moon_normal_maps_enabled() -> bool:
	return particles_quality > PARTICLES_LOW and sky_quality > SKY_LOW


func are_interactive_trail_physics_enabled() -> bool:
	return particles_quality > PARTICLES_LOW


func is_high_realism_particles_enabled() -> bool:
	return particles_quality >= PARTICLES_HIGH


func is_potato_particles_enabled() -> bool:
	return particles_quality <= PARTICLES_LOW


func build_session_config_dict() -> Dictionary:
	return {
		"game_mode": int(selected_game_mode),
		"dm_time_limit_sec": dm_time_limit_sec,
		"dm_kill_limit": dm_kill_limit,
		"dm_spawn_protection_sec": dm_spawn_protection_sec,
		"dm_moon_density": dm_moon_density,
		"dm_powerup_gates_enabled": dm_powerup_gates_enabled,
		"race_checkpoint_count": race_checkpoint_count,
		"race_time_limit_sec": race_time_limit_sec,
		"race_weapons_enabled": race_weapons_enabled,
		"race_moon_density": race_moon_density,
		"race_powerup_gates_enabled": race_powerup_gates_enabled,
		"test_hub_protection": test_hub_protection,
		"test_dummy_auto_respawn": test_dummy_auto_respawn,
		"test_lock_turret_enabled": test_lock_turret_enabled,
		"test_infinite_ammo": test_infinite_ammo
	}


func apply_session_config_dict(cfg: Dictionary, persist_to_disk: bool = false) -> void:
	if cfg.has("game_mode"):
		var gm: int = clampi(int(cfg["game_mode"]), 0, 2)
		selected_game_mode = gm as GameMode
	if cfg.has("dm_time_limit_sec"):
		var v_dt: int = int(cfg["dm_time_limit_sec"])
		if DM_TIME_LIMIT_OPTIONS.has(v_dt):
			dm_time_limit_sec = v_dt
	if cfg.has("dm_kill_limit"):
		var v_dk: int = int(cfg["dm_kill_limit"])
		if DM_KILL_LIMIT_OPTIONS.has(v_dk):
			dm_kill_limit = v_dk
	if cfg.has("dm_spawn_protection_sec"):
		dm_spawn_protection_sec = clampf(float(cfg["dm_spawn_protection_sec"]), 0.0, 10.0)
	if cfg.has("dm_moon_density"):
		dm_moon_density = clampi(int(cfg["dm_moon_density"]), 0, 2)
	if cfg.has("dm_powerup_gates_enabled"):
		dm_powerup_gates_enabled = bool(cfg["dm_powerup_gates_enabled"])

	if cfg.has("race_checkpoint_count"):
		var v_rc: int = int(cfg["race_checkpoint_count"])
		if RACE_CHECKPOINT_OPTIONS.has(v_rc):
			race_checkpoint_count = v_rc
	if cfg.has("race_time_limit_sec"):
		var v_rt: int = int(cfg["race_time_limit_sec"])
		if RACE_TIME_LIMIT_OPTIONS.has(v_rt):
			race_time_limit_sec = v_rt
	if cfg.has("race_weapons_enabled"):
		race_weapons_enabled = bool(cfg["race_weapons_enabled"])
	if cfg.has("race_moon_density"):
		race_moon_density = clampi(int(cfg["race_moon_density"]), 0, 2)
	if cfg.has("race_powerup_gates_enabled"):
		race_powerup_gates_enabled = bool(cfg["race_powerup_gates_enabled"])

	if cfg.has("test_hub_protection"):
		test_hub_protection = bool(cfg["test_hub_protection"])
	if cfg.has("test_dummy_auto_respawn"):
		test_dummy_auto_respawn = bool(cfg["test_dummy_auto_respawn"])
	if cfg.has("test_lock_turret_enabled"):
		test_lock_turret_enabled = bool(cfg["test_lock_turret_enabled"])
	if cfg.has("test_infinite_ammo"):
		test_infinite_ammo = bool(cfg["test_infinite_ammo"])

	if persist_to_disk:
		save_settings()


func reset_hud_defaults() -> void:
	hud_enabled = true
	hud_show_crosshair = true
	hud_show_outer_zone = true
	hud_show_inner_zone = true
	hud_show_shield_hull_arcs = true
	hud_show_weapon_symbol = true
	hud_show_target_markers = true
	hud_show_lead_pip = true
	hud_show_player_names = true
	hud_show_gate_symbols = true
	hud_show_telemetry_corners = true
	hud_show_match_header = true
	hud_show_scoreboard = true
	hud_show_warnings = true
	hud_show_hitmarker = true
	hud_show_damage_vignette = true
	hud_show_waypoints = true


func reset_session_defaults() -> void:
	dm_time_limit_sec = 600
	dm_kill_limit = 10
	dm_spawn_protection_sec = 3.0
	dm_moon_density = 1
	dm_powerup_gates_enabled = true
	race_checkpoint_count = 6
	race_time_limit_sec = 0
	race_weapons_enabled = true
	race_moon_density = 1
	race_powerup_gates_enabled = true
	test_hub_protection = true
	test_dummy_auto_respawn = true
	test_lock_turret_enabled = true
	test_infinite_ammo = false


func _ensure_ship_archetypes_initialized() -> void:
	if not _ship_archetypes.is_empty():
		return
	_ship_archetypes = [
		# --- TIER 1: Baseline / Default AI Fleet ---
		ShipArchetype.new(
			"Interceptor",
			"Ultra-Agile Dogfighter",
			10,
			8,
			6,
			1.30,
			1.05,
			75.0,
			75.0,
			1,
			1,
			0,
			&"sensor_pulse",
			true,
			1.32,
			1.35,
			1.05,
			1.05,
			0.78
		),
		ShipArchetype.new(
			"Striker",
			"High-Speed Sprinter",
			8,
			10,
			6,
			1.05,
			1.30,
			75.0,
			75.0,
			1,
			1,
			1,
			&"tactical_warp",
			true,
			0.88,
			1.00,
			0.78,
			0.72,
			0.70
		),
		ShipArchetype.new(
			"Bastion",
			"Heavy Armored Gunship",
			7,
			7,
			10,
			0.90,
			0.90,
			140.0,
			140.0,
			2,
			1,
			2,
			&"aegis_overshield",
			true,
			0.64,
			0.74,
			0.60,
			0.54,
			0.66
		)
	]


func get_ship_archetype_count() -> int:
	_ensure_ship_archetypes_initialized()
	return maxi(1, _ship_archetypes.size())


func clamp_ship_index(index: int) -> int:
	return clampi(index, 0, get_ship_archetype_count() - 1)


func get_ship_archetype(index: int) -> ShipArchetype:
	_ensure_ship_archetypes_initialized()
	return _ship_archetypes[clamp_ship_index(index)]


func get_ship_visual_variant_index(index: int) -> int:
	var archetype: ShipArchetype = get_ship_archetype(index)
	return clampi(archetype.visual_variant_index, 0, VISUAL_SHIP_VARIANT_COUNT - 1)


func get_ai_default_ship_indices() -> Array[int]:
	_ensure_ship_archetypes_initialized()
	var indices: Array[int] = []
	for idx: int in range(_ship_archetypes.size()):
		if _ship_archetypes[idx].ai_default_pool:
			indices.append(idx)
	if indices.is_empty():
		indices.append(0)
	return indices


func get_ship_indices_for_tier(tier_level: int) -> Array[int]:
	_ensure_ship_archetypes_initialized()
	var indices: Array[int] = []
	for idx: int in range(_ship_archetypes.size()):
		if _ship_archetypes[idx].tier == tier_level:
			indices.append(idx)
	return indices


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
	_apply_preset_fields_internal(_get_platform_default_quality_preset())
	rcs_thrusters_enabled = true
	cockpit_space_dust_enabled = true
	selected_game_mode = GameMode.RACE
	reset_hud_defaults()
	reset_session_defaults()
	selected_ship_index = 0
	_reset_flight_bindings_to_defaults()

	apply_graphics_settings()
	save_settings()


func load_settings() -> void:
	_ensure_ship_archetypes_initialized()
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

	reset_hud_defaults()
	if config.has_section("hud"):
		hud_enabled = _read_bool(config, "hud", "hud_enabled", true)
		hud_show_crosshair = _read_bool(config, "hud", "hud_show_crosshair", true)
		hud_show_outer_zone = _read_bool(config, "hud", "hud_show_outer_zone", true)
		hud_show_inner_zone = _read_bool(config, "hud", "hud_show_inner_zone", true)
		hud_show_shield_hull_arcs = _read_bool(config, "hud", "hud_show_shield_hull_arcs", true)
		hud_show_weapon_symbol = _read_bool(config, "hud", "hud_show_weapon_symbol", true)
		hud_show_target_markers = _read_bool(config, "hud", "hud_show_target_markers", true)
		hud_show_lead_pip = _read_bool(config, "hud", "hud_show_lead_pip", true)
		hud_show_player_names = _read_bool(config, "hud", "hud_show_player_names", true)
		hud_show_gate_symbols = _read_bool(config, "hud", "hud_show_gate_symbols", true)
		hud_show_telemetry_corners = _read_bool(config, "hud", "hud_show_telemetry_corners", true)
		hud_show_match_header = _read_bool(config, "hud", "hud_show_match_header", true)
		hud_show_scoreboard = _read_bool(config, "hud", "hud_show_scoreboard", true)
		hud_show_warnings = _read_bool(config, "hud", "hud_show_warnings", true)
		hud_show_hitmarker = _read_bool(config, "hud", "hud_show_hitmarker", true)
		hud_show_damage_vignette = _read_bool(config, "hud", "hud_show_damage_vignette", true)
		hud_show_waypoints = _read_bool(config, "hud", "hud_show_waypoints", true)
		solo_time_trial_checkpoints = _read_int(config, "hud", "solo_time_trial_checkpoints", 7, 5, 10)
		solo_time_trial_best_ms = _read_int(config, "hud", "solo_time_trial_best_ms", -1, -1, 36000000)
		solo_duel_ai_difficulty = _read_int(config, "hud", "solo_duel_ai_difficulty", 1, 0, 2)

	var default_preset: int = _get_platform_default_quality_preset()
	_apply_preset_fields_internal(default_preset)
	if config.has_section("graphics"):
		render_scale_index = _read_int(config, "graphics", "render_scale_index", render_scale_index, 0, RENDER_SCALES.size() - 1)
		shadows_quality = _read_int(config, "graphics", "shadows_quality", shadows_quality, SHADOWS_OFF, SHADOWS_HIGH)
		gi_sdfgi_enabled = _read_bool(config, "graphics", "gi_sdfgi_enabled", gi_sdfgi_enabled)
		reflections_quality = _read_int(config, "graphics", "reflections_quality", reflections_quality, REFLECTIONS_OFF, REFLECTIONS_HIGH)
		glow_quality = _read_int(config, "graphics", "glow_quality", glow_quality, GLOW_OFF, GLOW_HIGH)
		aa_mode = _read_int(config, "graphics", "aa_mode", aa_mode, AA_OFF, AA_MSAA_4X)
		sky_quality = _read_int(config, "graphics", "sky_quality", sky_quality, SKY_LOW, SKY_HIGH)
		particles_quality = _read_int(config, "graphics", "particles_quality", particles_quality, PARTICLES_LOW, PARTICLES_HIGH)
		rcs_thrusters_enabled = _read_bool(config, "graphics", "rcs_thrusters_enabled", true)
		cockpit_space_dust_enabled = _read_bool(config, "graphics", "cockpit_space_dust_enabled", true)
		quality_preset = detect_matching_quality_preset({
			"render_scale_index": render_scale_index,
			"shadows_quality": shadows_quality,
			"gi_sdfgi_enabled": gi_sdfgi_enabled,
			"reflections_quality": reflections_quality,
			"glow_quality": glow_quality,
			"aa_mode": aa_mode,
			"sky_quality": sky_quality,
			"particles_quality": particles_quality
		})

	selected_ship_index = _read_int(
		config,
		"ship",
		"selected_ship_index",
		0,
		0,
		get_ship_archetype_count() - 1
	)

	if config.has_section("session"):
		var loaded_dm_time: int = _read_int(config, "session", "dm_time_limit_sec", 600, 0, 3600)
		if DM_TIME_LIMIT_OPTIONS.has(loaded_dm_time):
			dm_time_limit_sec = loaded_dm_time
		var loaded_dm_kills: int = _read_int(config, "session", "dm_kill_limit", 10, 0, 100)
		if DM_KILL_LIMIT_OPTIONS.has(loaded_dm_kills):
			dm_kill_limit = loaded_dm_kills
		dm_spawn_protection_sec = _read_float(config, "session", "dm_spawn_protection_sec", 3.0, 0.0, 10.0)
		dm_moon_density = _read_int(config, "session", "dm_moon_density", 1, 0, 2)
		dm_powerup_gates_enabled = _read_bool(config, "session", "dm_powerup_gates_enabled", true)

		var loaded_race_cp: int = _read_int(config, "session", "race_checkpoint_count", 6, 4, 10)
		if RACE_CHECKPOINT_OPTIONS.has(loaded_race_cp):
			race_checkpoint_count = loaded_race_cp
		var loaded_race_time: int = _read_int(config, "session", "race_time_limit_sec", 0, 0, 3600)
		if RACE_TIME_LIMIT_OPTIONS.has(loaded_race_time):
			race_time_limit_sec = loaded_race_time
		race_weapons_enabled = _read_bool(config, "session", "race_weapons_enabled", true)
		race_moon_density = _read_int(config, "session", "race_moon_density", 1, 0, 2)
		race_powerup_gates_enabled = _read_bool(config, "session", "race_powerup_gates_enabled", true)

		test_hub_protection = _read_bool(config, "session", "test_hub_protection", true)
		test_dummy_auto_respawn = _read_bool(config, "session", "test_dummy_auto_respawn", true)
		test_lock_turret_enabled = _read_bool(config, "session", "test_lock_turret_enabled", true)
		test_infinite_ammo = _read_bool(config, "session", "test_infinite_ammo", false)

	settings_changed.emit()


func apply_staged_graphics_settings(
	mode_value: int,
	resolution_value: Vector2i,
	fps_limit_value: int
) -> void:
	apply_staged_display_and_graphics(
		mode_value,
		resolution_value,
		fps_limit_value,
		render_scale_index,
		shadows_quality,
		gi_sdfgi_enabled,
		reflections_quality,
		glow_quality,
		aa_mode,
		sky_quality,
		particles_quality
	)


func apply_staged_display_and_graphics(
	mode_value: int,
	resolution_value: Vector2i,
	fps_limit_value: int,
	p_render_scale_index: int,
	p_shadows_quality: int,
	p_gi_sdfgi_enabled: bool,
	p_reflections_quality: int,
	p_glow_quality: int,
	p_aa_mode: int,
	p_sky_quality: int,
	p_particles_quality: int
) -> void:
	if mode_value < WINDOW_MODE_WINDOWED or mode_value > WINDOW_MODE_BORDERLESS:
		push_error("Unsupported graphics window mode: %d." % mode_value)
		return
	if not GRAPHICS_RESOLUTIONS.has(resolution_value):
		push_error("Unsupported graphics resolution: %s." % resolution_value)
		return
	if not GRAPHICS_FPS_LIMITS.has(fps_limit_value):
		push_error("Unsupported FPS limit: %d." % fps_limit_value)
		return

	window_mode = mode_value
	resolution = resolution_value
	fps_limit = fps_limit_value

	render_scale_index = clampi(p_render_scale_index, 0, RENDER_SCALES.size() - 1)
	shadows_quality = clampi(p_shadows_quality, SHADOWS_OFF, SHADOWS_HIGH)
	gi_sdfgi_enabled = p_gi_sdfgi_enabled
	reflections_quality = clampi(p_reflections_quality, REFLECTIONS_OFF, REFLECTIONS_HIGH)
	glow_quality = clampi(p_glow_quality, GLOW_OFF, GLOW_HIGH)
	aa_mode = clampi(p_aa_mode, AA_OFF, AA_MSAA_4X)
	sky_quality = clampi(p_sky_quality, SKY_LOW, SKY_HIGH)
	particles_quality = clampi(p_particles_quality, PARTICLES_LOW, PARTICLES_HIGH)
	quality_preset = detect_matching_quality_preset({
		"render_scale_index": render_scale_index,
		"shadows_quality": shadows_quality,
		"gi_sdfgi_enabled": gi_sdfgi_enabled,
		"reflections_quality": reflections_quality,
		"glow_quality": glow_quality,
		"aa_mode": aa_mode,
		"sky_quality": sky_quality,
		"particles_quality": particles_quality
	})

	_commit_graphics_settings()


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
	save_settings()


func _commit_graphics_settings() -> void:
	apply_graphics_settings()
	save_settings()


func apply_graphics_settings() -> void:
	Engine.max_fps = fps_limit
	if DisplayServer.get_name() == "headless":
		return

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
			return

	var screen_refresh: float = DisplayServer.screen_get_refresh_rate(active_screen)
	var should_disable_vsync: bool = (
		fps_limit == 0
		or (screen_refresh > 0.0 and float(fps_limit) > screen_refresh + 0.5)
		or (screen_refresh <= 0.0 and fps_limit > 60)
	)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_DISABLED
		if should_disable_vsync
		else DisplayServer.VSYNC_ENABLED
	)

	_apply_shadow_atlas_quality()
	apply_viewport_3d_quality()
	apply_scene_graphics()


func _apply_shadow_atlas_quality() -> void:
	if DisplayServer.get_name() == "headless":
		return
	match shadows_quality:
		SHADOWS_OFF:
			RenderingServer.directional_shadow_atlas_set_size(512, true)
		SHADOWS_LOW:
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
		SHADOWS_MEDIUM:
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
		_:
			RenderingServer.directional_shadow_atlas_set_size(4096, false)


func apply_viewport_3d_quality(target_viewport: Viewport = null) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vp: Viewport = target_viewport if target_viewport != null else get_viewport()
	if vp == null:
		return
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = get_render_scale()
	vp.msaa_2d = Viewport.MSAA_DISABLED
	match aa_mode:
		AA_OFF:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		AA_FXAA:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		AA_MSAA_2X:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		_:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED


func apply_scene_graphics(scene_root: Node = null) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var root_node: Node = scene_root
	if root_node == null and get_tree() != null:
		root_node = get_tree().current_scene
	if root_node == null:
		return

	var world_env: WorldEnvironment = root_node.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null and world_env.environment != null:
		var env: Environment = world_env.environment
		env.sdfgi_enabled = gi_sdfgi_enabled
		env.ambient_light_energy = 0.20 if gi_sdfgi_enabled else 0.28

		match reflections_quality:
			REFLECTIONS_OFF:
				env.ssr_enabled = false
				env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
			REFLECTIONS_MEDIUM:
				env.ssr_enabled = true
				env.ssr_max_steps = 24
				env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
			_:
				env.ssr_enabled = true
				env.ssr_max_steps = 64
				env.reflected_light_source = Environment.REFLECTION_SOURCE_BG

		match glow_quality:
			GLOW_OFF:
				env.glow_enabled = false
			GLOW_LOW:
				env.glow_enabled = true
				env.glow_intensity = 0.52
				env.glow_strength = 0.95
				env.glow_bloom = 0.08
			_:
				env.glow_enabled = true
				env.glow_intensity = 0.68
				env.glow_strength = 1.0
				env.glow_bloom = 0.16

		if env.sky != null:
			match sky_quality:
				SKY_LOW:
					env.sky.radiance_size = Sky.RADIANCE_SIZE_64
				SKY_MEDIUM:
					env.sky.radiance_size = Sky.RADIANCE_SIZE_128
				_:
					env.sky.radiance_size = Sky.RADIANCE_SIZE_256
			if env.sky.sky_material is ShaderMaterial:
				(env.sky.sky_material as ShaderMaterial).set_shader_parameter(
					"sky_quality",
					sky_quality
				)

	var dir_light: DirectionalLight3D = root_node.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if dir_light != null:
		match shadows_quality:
			SHADOWS_OFF:
				dir_light.shadow_enabled = false
			SHADOWS_LOW:
				dir_light.shadow_enabled = true
				dir_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				dir_light.directional_shadow_max_distance = 750.0
			SHADOWS_MEDIUM:
				dir_light.shadow_enabled = true
				dir_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				dir_light.directional_shadow_max_distance = 1600.0
			_:
				dir_light.shadow_enabled = true
				dir_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				dir_light.directional_shadow_max_distance = 2500.0

	var reflection_probe: ReflectionProbe = root_node.get_node_or_null("ReflectionProbe") as ReflectionProbe
	if reflection_probe != null:
		reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
		reflection_probe.visible = reflections_quality > REFLECTIONS_OFF


func set_selected_ship_index(index: int) -> void:
	selected_ship_index = clamp_ship_index(index)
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
			"ship_toggle_targeting":
				return _make_joypad_button(JOY_BUTTON_X)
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
		"ship_toggle_targeting":
			return _make_key(KEY_T)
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

	config.set_value("hud", "hud_enabled", hud_enabled)
	config.set_value("hud", "hud_show_crosshair", hud_show_crosshair)
	config.set_value("hud", "hud_show_outer_zone", hud_show_outer_zone)
	config.set_value("hud", "hud_show_inner_zone", hud_show_inner_zone)
	config.set_value("hud", "hud_show_shield_hull_arcs", hud_show_shield_hull_arcs)
	config.set_value("hud", "hud_show_weapon_symbol", hud_show_weapon_symbol)
	config.set_value("hud", "hud_show_target_markers", hud_show_target_markers)
	config.set_value("hud", "hud_show_lead_pip", hud_show_lead_pip)
	config.set_value("hud", "hud_show_player_names", hud_show_player_names)
	config.set_value("hud", "hud_show_gate_symbols", hud_show_gate_symbols)
	config.set_value("hud", "hud_show_telemetry_corners", hud_show_telemetry_corners)
	config.set_value("hud", "hud_show_match_header", hud_show_match_header)
	config.set_value("hud", "hud_show_scoreboard", hud_show_scoreboard)
	config.set_value("hud", "hud_show_warnings", hud_show_warnings)
	config.set_value("hud", "hud_show_hitmarker", hud_show_hitmarker)
	config.set_value("hud", "hud_show_damage_vignette", hud_show_damage_vignette)
	config.set_value("hud", "hud_show_waypoints", hud_show_waypoints)
	config.set_value("hud", "solo_time_trial_checkpoints", solo_time_trial_checkpoints)
	config.set_value("hud", "solo_time_trial_best_ms", solo_time_trial_best_ms)
	config.set_value("hud", "solo_duel_ai_difficulty", solo_duel_ai_difficulty)

	config.set_value("graphics", "quality_preset", quality_preset)
	config.set_value("graphics", "render_scale_index", render_scale_index)
	config.set_value("graphics", "shadows_quality", shadows_quality)
	config.set_value("graphics", "gi_sdfgi_enabled", gi_sdfgi_enabled)
	config.set_value("graphics", "reflections_quality", reflections_quality)
	config.set_value("graphics", "glow_quality", glow_quality)
	config.set_value("graphics", "aa_mode", aa_mode)
	config.set_value("graphics", "sky_quality", sky_quality)
	config.set_value("graphics", "particles_quality", particles_quality)
	config.set_value("graphics", "rcs_thrusters_enabled", rcs_thrusters_enabled)
	config.set_value("graphics", "cockpit_space_dust_enabled", cockpit_space_dust_enabled)

	config.set_value("ship", "selected_ship_index", clamp_ship_index(selected_ship_index))
	config.set_value("session", "dm_time_limit_sec", dm_time_limit_sec)
	config.set_value("session", "dm_kill_limit", dm_kill_limit)
	config.set_value("session", "dm_spawn_protection_sec", dm_spawn_protection_sec)
	config.set_value("session", "dm_moon_density", dm_moon_density)
	config.set_value("session", "dm_powerup_gates_enabled", dm_powerup_gates_enabled)
	config.set_value("session", "race_checkpoint_count", race_checkpoint_count)
	config.set_value("session", "race_time_limit_sec", race_time_limit_sec)
	config.set_value("session", "race_weapons_enabled", race_weapons_enabled)
	config.set_value("session", "race_moon_density", race_moon_density)
	config.set_value("session", "race_powerup_gates_enabled", race_powerup_gates_enabled)
	config.set_value("session", "test_hub_protection", test_hub_protection)
	config.set_value("session", "test_dummy_auto_respawn", test_dummy_auto_respawn)
	config.set_value("session", "test_lock_turret_enabled", test_lock_turret_enabled)
	config.set_value("session", "test_infinite_ammo", test_infinite_ammo)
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
	var loaded_fps_limit: int = _read_int(config, section, key, default_value, 0, 1000)
	if not GRAPHICS_FPS_LIMITS.has(loaded_fps_limit):
		return default_value
	return loaded_fps_limit