class_name TestArena
extends Node3D

enum MatchState { PRE_MATCH_LOBBY, IN_MATCH, RESPAWN_LOBBY }

const DEFAULT_RACE_CHECKPOINT_COUNT: int = 6
const TEST_LOCK_ZONE_RADIUS: float = 120.0
const TEST_LOCK_TURRET_POSITION: Vector3 = Vector3(710.0, 0.0, -980.0)
const MEDIUM_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateMedium.tscn")
const LARGE_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateLarge.tscn")
const CHECKPOINT_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateCheckpoint.tscn")
const BASE_SHIP_SCENE: PackedScene = preload("res://Entities/Ship/BaseShip.tscn")
const SERVER_PEER_ID: int = 1

var match_seed: int = 0
var active_game_mode: int = SettingsManager.GameMode.RACE
var checkpoint_gates: Array[FPVGate] = []
var spawn_transforms: Array[Transform3D] = []
var local_ship: BaseShip = null

var _player_routes: Dictionary[int, Array] = {}
var _local_route: Array[FPVGate] = []
var _race_finish_times: Dictionary[int, float] = {}
var _local_route_index: int = 0
var _race_start_msec: int = 0
var _local_player_finished: bool = false
var _race_gameplay_ready: bool = false
var _powerup_gates_initialized: bool = false
var _race_finished_peers: Array[int] = []
var _race_standings: Array[Dictionary] = []
var _overview_camera: Camera3D
var _overview_pivot: Node3D
var _is_in_lobby: bool = true
var _match_state: MatchState = MatchState.PRE_MATCH_LOBBY
var _is_awaiting_respawn: bool = false
var _lobby_overlay: MatchLobbyOverlay
var _countdown_timer: float = 0.0
var _last_countdown_sec: int = 0
var _race_countdown_timer: float = 0.0
var _race_countdown_go_timer: float = 0.0
var _race_countdown_started: bool = false
var _intro_go_word: String = "GO!"
var _dm_time_remaining: float = 0.0
var _dm_timer_active: bool = false
var _dm_timer_sync_accum: float = 0.0
var _match_completed: bool = false
var _built_arena_signature: String = ""
var _pending_powerup_state_peers: Array[int] = []
var _spawn_pulse_tween: Tween = null
var _race_standings_layer: CanvasLayer = null
var _arena_generator: ArenaGenerator
var _generated_arena: Node3D
var _seed_request_timer: Timer
var _arena_generated: bool = false
var _arena_generation_started: bool = false
var _flight_rig: PCRig
var _loading_layer: CanvasLayer
var _loading_root: Control
var _loading_seed_label: Label
var _loading_status_label: Label
var _loading_progress_bar: ProgressBar
var _progress_tween: Tween
var _test_environment_root: Node3D
var _test_lock_turret: TargetDummy = null
var _ai_duel_bot_ship: BaseShip = null
var _ai_duel_rig: AIRig = null
var _solo_player_kills: int = 0
var _solo_ai_kills: int = 0

@onready var ships_node: Node3D = $Ships
@onready var flight_hud: FlightHUD = $FlightHUD
@onready var pause_overlay: PauseOverlay = $PauseOverlay

var _spawned_rig_peer_id: int = 0
var _arena_ready_peer_ids: Dictionary = {}
var _spawn_slots: Dictionary = {}
var _local_ship_received: bool = false
var _host_ship_received: bool = false
var _ship_sync_retry_timer: float = 0.0
var _full_sync_request_pending: bool = false
var _full_sync_retry_timer: float = 0.0
var _arena_setup_complete: bool = false
var _pending_ship_snapshots: Array[Callable] = []

func _ready() -> void:
	SettingsManager.apply_viewport_3d_quality(get_viewport())
	SettingsManager.apply_scene_graphics(self)
	if not SettingsManager.settings_changed.is_connected(_on_arena_settings_changed):
		SettingsManager.settings_changed.connect(_on_arena_settings_changed)
	_setup_overview_camera()
	_create_lobby_overlay()
	_create_loading_overlay()
	_enter_prematch_lobby()
	_flight_rig = get_node_or_null("PCRig") as PCRig
	if _flight_rig != null:
		_flight_rig.set_controls_paused(true)
	if (
		NetworkManager
		and not NetworkManager.player_disconnected.is_connected(_on_player_disconnected)
	):
		NetworkManager.player_disconnected.connect(_on_player_disconnected)

	if NetworkManager:
		NetworkManager.ready_states_updated.connect(_on_ready_states_updated)

	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			await _initialize_arena(
				_generate_match_seed(),
				SettingsManager.selected_game_mode
			)
		else:
			_set_loading_progress(5.0, "Awaiting host sector coordinates...")
			_seed_request_timer = Timer.new()
			_seed_request_timer.name = "MatchSeedRequestTimer"
			_seed_request_timer.wait_time = 0.75
			_seed_request_timer.timeout.connect(_request_match_seed_from_server)
			add_child(_seed_request_timer)
			_seed_request_timer.start()
			_request_match_configuration.rpc_id(1)
	else:
		await _initialize_arena(
			_generate_match_seed(),
			SettingsManager.selected_game_mode
		)


func _generate_match_seed() -> int:
	var seed_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	seed_rng.randomize()
	return seed_rng.randi()


func _compute_arena_layout_signature(mode_val: int) -> String:
	match mode_val:
		SettingsManager.GameMode.DEATHMATCH:
			return "DM:%d:%s" % [
				SettingsManager.dm_moon_density,
				str(SettingsManager.dm_powerup_gates_enabled)
			]
		SettingsManager.GameMode.RACE:
			return "RACE:%d:%s" % [
				SettingsManager.race_moon_density,
				str(SettingsManager.race_powerup_gates_enabled)
			]
		_:
			return "TEST"


func _clear_static_placeholders() -> void:
	var reference_objects: Node = get_node_or_null("ReferenceObjects")
	if reference_objects != null:
		remove_child(reference_objects)
		reference_objects.free()

	var legacy_dummies: Node = get_node_or_null("TargetDummies")
	if legacy_dummies != null:
		remove_child(legacy_dummies)
		legacy_dummies.free()

	var celestial_bodies: Node = get_node_or_null("Landmarks/CelestialBodies")
	if celestial_bodies != null:
		for child: Node in celestial_bodies.get_children():
			if child.name.to_lower().begins_with("moon"):
				celestial_bodies.remove_child(child)
				child.free()

	var race_course: Node = get_node_or_null("Landmarks/RaceCourse")
	if race_course != null:
		var landmarks: Node = race_course.get_parent()
		landmarks.remove_child(race_course)
		race_course.free()


func _clear_generated_sector_nodes() -> void:
	checkpoint_gates.clear()
	spawn_transforms.clear()
	_player_routes.clear()
	_local_route.clear()
	_powerup_gates_initialized = false
	_race_gameplay_ready = false
	_test_lock_turret = null
	if is_instance_valid(_generated_arena):
		remove_child(_generated_arena)
		_generated_arena.free()
		_generated_arena = null
	if is_instance_valid(_test_environment_root):
		remove_child(_test_environment_root)
		_test_environment_root.free()
		_test_environment_root = null


func _initialize_arena(
	seed_value: int,
	game_mode_value: int,
	session_cfg: Dictionary = {}
) -> void:
	if (
		game_mode_value != SettingsManager.GameMode.TEST_ENVIRONMENT
		and game_mode_value != SettingsManager.GameMode.RACE
		and game_mode_value != SettingsManager.GameMode.DEATHMATCH
		and game_mode_value != SettingsManager.GameMode.SOLO_TIME_TRIAL
		and game_mode_value != SettingsManager.GameMode.SOLO_DUEL_AI
	):
		push_error("TestArena received an unsupported game mode.")
		return

	if not session_cfg.is_empty():
		SettingsManager.apply_session_config_dict(session_cfg, false)
		NetworkManager.active_session_config = SettingsManager.build_session_config_dict()

	if _arena_generation_started or _arena_generated:
		if match_seed != seed_value or active_game_mode != game_mode_value:
			push_error("TestArena received conflicting match configuration.")
		return

	_arena_generation_started = true
	match_seed = seed_value
	active_game_mode = game_mode_value
	SettingsManager.selected_game_mode = active_game_mode as SettingsManager.GameMode
	_built_arena_signature = _compute_arena_layout_signature(active_game_mode)
	_configure_celestial_lighting()
	_clear_static_placeholders()
	_update_overview_camera_framing()

	if is_instance_valid(_lobby_overlay):
		_lobby_overlay._refresh_briefing_header()

	if active_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT:
		_setup_test_environment()
		_arena_generated = true
		_finish_arena_setup()
		_dismiss_loading_overlay()
		return

	_generated_arena = Node3D.new()
	_generated_arena.name = "GeneratedArena"
	add_child(_generated_arena)

	if _loading_layer == null:
		_create_loading_overlay()

	if active_game_mode == SettingsManager.GameMode.DEATHMATCH:
		_set_loading_progress(5.0, "Preparing 2-sphere Deathmatch combat sector...")
		if is_instance_valid(_loading_seed_label):
			_loading_seed_label.text = "COMBAT SECTOR SEED: %d" % match_seed
		_arena_generator = ArenaGenerator.new()
		_arena_generator.progress_updated.connect(_on_arena_generation_progress)
		var dm_ok: bool = await _arena_generator.generate_deathmatch_arena(
			match_seed,
			_generated_arena,
			SettingsManager.dm_moon_density,
			SettingsManager.dm_powerup_gates_enabled
		)
		if not dm_ok:
			push_error("TestArena could not generate the 2-sphere Deathmatch arena.")
			return
		spawn_transforms = _arena_generator.spawn_transforms
		_initialize_arena_powerup_gates()
		_arena_generated = true
		_finish_arena_setup()
		await _fade_out_loading_overlay()
		_try_initialize_local_gameplay()
		return

	if active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL or active_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI:
		var is_tt: bool = (active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL)
		if is_tt and SettingsManager.solo_time_trial_seed != 0:
			match_seed = SettingsManager.solo_time_trial_seed
		_set_loading_progress(15.0, "Generating Single Player spherical sector...")
		_arena_generator = ArenaGenerator.new()
		_arena_generator.progress_updated.connect(_on_arena_generation_progress)
		if not await _arena_generator.generate_deathmatch_arena(match_seed, _generated_arena, 0 if is_tt else 1, not is_tt):
			return
		if is_tt:
			_build_solo_time_trial_course()
		else:
			spawn_transforms = _arena_generator.spawn_transforms
			_initialize_arena_powerup_gates()
		_arena_generated = true
		_finish_arena_setup()
		await _fade_out_loading_overlay()
		launch_match()
		return

	# RACE mode
	_set_loading_progress(5.0, "Preparing 1.4 km spherical race arena...")
	if is_instance_valid(_loading_seed_label):
		_loading_seed_label.text = "RACE SECTOR SEED: %d" % match_seed
	_arena_generator = ArenaGenerator.new()
	_arena_generator.progress_updated.connect(_on_arena_generation_progress)
	var generation_succeeded: bool = await _arena_generator.generate_arena(
		match_seed,
		_generated_arena,
		SettingsManager.race_moon_density,
		SettingsManager.race_powerup_gates_enabled
	)
	if not generation_succeeded:
		push_error("TestArena could not generate the arena layout.")
		return

	checkpoint_gates = _arena_generator.checkpoint_gates
	spawn_transforms = _arena_generator.spawn_transforms
	if checkpoint_gates.is_empty() or spawn_transforms.size() != 8:
		push_error("TestArena failed to generate a complete arena layout.")
		return
	var player_ids: Array[int] = _get_race_player_ids()
	_player_routes = _arena_generator.generate_player_routes(
		player_ids,
		checkpoint_gates,
		_get_active_race_checkpoint_count()
	)
	if _player_routes.is_empty():
		push_error("TestArena could not assign equal-distance race routes.")
		return

	_initialize_arena_powerup_gates()
	_arena_generated = true
	_finish_arena_setup()
	_position_local_ship()
	await _fade_out_loading_overlay()
	_try_initialize_local_gameplay()


func _get_active_race_checkpoint_count() -> int:
	return clampi(SettingsManager.race_checkpoint_count, 4, 10)


func _on_arena_generation_progress(percent: float, status_text: String) -> void:
	_set_loading_progress(percent, status_text)


@rpc("any_peer", "call_local", "reliable")
func _request_match_configuration() -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = NetworkManager.get_rpc_sender_peer_id()
	if sender_id <= 0:
		return
	_receive_match_configuration.rpc_id(
		sender_id,
		active_game_mode,
		match_seed,
		SettingsManager.build_session_config_dict()
	)


@rpc("authority", "call_remote", "reliable")
func _receive_match_configuration(
	game_mode_value: int,
	seed_value: int,
	session_cfg: Dictionary = {}
) -> void:
	if _seed_request_timer != null:
		_seed_request_timer.stop()
	await _initialize_arena(seed_value, game_mode_value, session_cfg)


@rpc("authority", "call_local", "reliable")
func _rebuild_sector_with_config(
	game_mode_value: int,
	seed_value: int,
	session_cfg: Dictionary
) -> void:
	if not _is_in_lobby:
		return
	_countdown_timer = 0.0
	if is_instance_valid(_lobby_overlay):
		_lobby_overlay.set_countdown(0)
	_clear_generated_sector_nodes()
	_arena_generated = false
	_arena_generation_started = false
	_arena_setup_complete = false
	await _initialize_arena(seed_value, game_mode_value, session_cfg)


func _on_lobby_session_settings_applied(new_config: Dictionary) -> void:
	if not _is_in_lobby:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return

	if _countdown_timer > 0.0:
		if multiplayer.has_multiplayer_peer():
			_stop_countdown.rpc()
		else:
			_stop_countdown()

	var next_mode: int = clampi(int(new_config.get("game_mode", active_game_mode)), 0, 2)
	var next_sig: String = _compute_arena_layout_signature(next_mode)
	if next_mode != active_game_mode or next_sig != _built_arena_signature:
		var fresh_seed: int = _generate_match_seed()
		if multiplayer.has_multiplayer_peer():
			_rebuild_sector_with_config.rpc(next_mode, fresh_seed, new_config)
		else:
			await _rebuild_sector_with_config(next_mode, fresh_seed, new_config)
		return

	# Same physical sector layout — apply updated rules immediately
	if active_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT:
		_apply_test_environment_live_rules()
	elif active_game_mode == SettingsManager.GameMode.RACE and _arena_generator != null and not checkpoint_gates.is_empty():
		var resolved_routes: Dictionary[int, Array] = _arena_generator.generate_player_routes(
			_get_race_player_ids(),
			checkpoint_gates,
			_get_active_race_checkpoint_count()
		)
		if not resolved_routes.is_empty():
			_player_routes = resolved_routes


func _request_match_seed_from_server() -> void:
	if not multiplayer.has_multiplayer_peer():
		_seed_request_timer.stop()
		return
	_request_match_configuration.rpc_id(1)


func _setup_overview_camera() -> void:
	_overview_pivot = Node3D.new()
	_overview_pivot.name = "OverviewCameraPivot"
	add_child(_overview_pivot)

	_overview_camera = Camera3D.new()
	_overview_camera.name = "LiveMapOverviewCamera"
	_overview_camera.far = 12000.0
	_overview_pivot.add_child(_overview_camera)
	_update_overview_camera_framing()
	_overview_camera.current = true


func _update_overview_camera_framing() -> void:
	if not is_instance_valid(_overview_camera):
		return
	if active_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT:
		_overview_camera.position = Vector3(0.0, 190.0, 310.0)
	else:
		_overview_camera.position = Vector3(0.0, 265.0, 460.0)
	_overview_camera.look_at(Vector3.ZERO)


func _create_lobby_overlay() -> void:
	_lobby_overlay = MatchLobbyOverlay.new()
	_lobby_overlay.name = "MatchLobbyOverlay"
	add_child(_lobby_overlay)
	_lobby_overlay.respawn_requested.connect(_on_respawn_requested)
	_lobby_overlay.leave_to_menu_requested.connect(_return_to_main_menu)
	_lobby_overlay.session_settings_applied.connect(_on_lobby_session_settings_applied)


func _enter_prematch_lobby() -> void:
	_is_in_lobby = true
	_match_state = MatchState.PRE_MATCH_LOBBY
	if is_instance_valid(_overview_camera):
		_overview_camera.make_current()
	if is_instance_valid(flight_hud):
		flight_hud.visible = false
		flight_hud.set_match_timer_display("", "", Color.WHITE, false)
	if is_instance_valid(_lobby_overlay):
		_lobby_overlay.set_respawn_mode(false)
		_lobby_overlay.visible = not _is_solo_singleplayer_mode()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_flight_rig):
		_flight_rig.set_controls_paused(true)

func _on_ready_states_updated(_states: Dictionary) -> void:
	if not _is_in_lobby or not multiplayer.is_server():
		return

	var all_ready: bool = true
	var peers: Array[int] = _get_race_player_ids()
	for peer_id: int in peers:
		var is_ready: bool = bool(NetworkManager.player_ready_states.get(peer_id, false))
		if not is_ready:
			all_ready = false
			break

	if all_ready and _countdown_timer <= 0.0:
		_start_countdown.rpc()
	elif not all_ready and _countdown_timer > 0.0:
		_stop_countdown.rpc()


@rpc("authority", "call_local", "reliable")
func _start_countdown() -> void:
	if active_game_mode == SettingsManager.GameMode.RACE:
		_prepare_race_start()
	_countdown_timer = 3.0


@rpc("authority", "call_local", "reliable")
func _stop_countdown() -> void:
	_countdown_timer = 0.0
	if _lobby_overlay:
		_lobby_overlay.set_countdown(0)


func _process(delta: float) -> void:
	if _overview_pivot != null:
		_overview_pivot.rotate_y(0.05 * delta)

	if _race_countdown_go_timer > 0.0:
		_race_countdown_go_timer -= delta
		if _race_countdown_go_timer <= 0.0:
			flight_hud.set_race_countdown("")
	if _race_countdown_timer > 0.0:
		_race_countdown_timer -= delta
		var race_sec: int = maxi(1, ceili(_race_countdown_timer))
		flight_hud.set_race_countdown(str(race_sec))
		if _race_countdown_timer <= 0.0:
			_race_countdown_timer = 0.0
			_race_countdown_go_timer = 0.85
			flight_hud.set_race_countdown(_intro_go_word)
			_set_race_countdown_locked(false)
			if active_game_mode == SettingsManager.GameMode.RACE or active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL:
				_race_start_msec = Time.get_ticks_msec()
			elif active_game_mode == SettingsManager.GameMode.DEATHMATCH or active_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI:
				_dm_timer_active = true

	_update_active_match_timers_and_hud(delta)

	if _countdown_timer > 0.0:
		_countdown_timer -= delta
		var sec: int = floori(_countdown_timer)
		if sec != _last_countdown_sec:
			_last_countdown_sec = sec
			if _lobby_overlay:
				_lobby_overlay.set_countdown(sec)

		if _countdown_timer <= 0.0:
			_countdown_timer = 0.0
			if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
				if multiplayer.has_multiplayer_peer():
					_launch_game.rpc()
				else:
					_launch_game()

	if (
		not _arena_setup_complete
		or not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
		or _is_in_lobby
	):
		return

	if _full_sync_request_pending:
		_full_sync_retry_timer -= delta
		if _full_sync_retry_timer <= 0.0:
			_full_sync_request_pending = false
			_request_full_sync()

	if _local_ship_received and _host_ship_received:
		return

	_ship_sync_retry_timer -= delta
	if _ship_sync_retry_timer <= 0.0:
		_request_local_ship_sync()


func _update_active_match_timers_and_hud(delta: float) -> void:
	if _is_in_lobby or _match_completed or not is_instance_valid(flight_hud):
		return

	if active_game_mode == SettingsManager.GameMode.DEATHMATCH:
		var time_limit: int = SettingsManager.dm_time_limit_sec
		var kill_limit: int = SettingsManager.dm_kill_limit
		if _dm_timer_active and time_limit > 0:
			_dm_time_remaining = maxf(0.0, _dm_time_remaining - delta)
			if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
				_dm_timer_sync_accum += delta
				if _dm_timer_sync_accum >= 1.0:
					_dm_timer_sync_accum = 0.0
					if multiplayer.has_multiplayer_peer():
						_sync_dm_time_remaining.rpc(_dm_time_remaining)
				if _dm_time_remaining <= 0.0:
					_complete_deathmatch_authoritative("TIME LIMIT EXPIRED")
					return

		var time_str: String = "UNLIMITED" if time_limit <= 0 else _format_clock_mm_ss(_dm_time_remaining)
		var timer_col: Color = Color(0.86, 0.96, 1.0)
		if time_limit > 0 and _dm_time_remaining <= 15.0:
			var pulse: float = 0.55 + 0.45 * absf(sin(float(Time.get_ticks_msec()) * 0.015))
			timer_col = Color(1.0, 0.24, 0.20, pulse)
		elif time_limit > 0 and _dm_time_remaining <= 60.0:
			timer_col = Color(1.0, 0.74, 0.22)

		var target_str: String = "NO KILL CAP" if kill_limit <= 0 else "FIRST TO %d KILLS" % kill_limit
		var leader_str: String = _get_deathmatch_leader_summary()
		flight_hud.set_match_timer_display(
			"DEATHMATCH  |  %s" % time_str,
			"%s  •  %s" % [target_str, leader_str],
			timer_col,
			true
		)
	elif active_game_mode == SettingsManager.GameMode.RACE:
		var elapsed_sec: float = (
			float(Time.get_ticks_msec() - _race_start_msec) / 1000.0
			if _race_start_msec > 0
			else 0.0
		)
		var r_limit: int = SettingsManager.race_time_limit_sec
		if r_limit > 0 and _race_start_msec > 0:
			var rem_race: float = maxf(0.0, float(r_limit) - elapsed_sec)
			if rem_race <= 0.0 and (not multiplayer.has_multiplayer_peer() or multiplayer.is_server()):
				_force_complete_race_on_timeout()
				return
			var r_col: Color = Color(1.0, 0.68, 0.22) if rem_race <= 30.0 else Color(0.86, 0.96, 1.0)
			flight_hud.set_match_timer_display(
				"RACE TIME LEFT  |  %s" % _format_clock_mm_ss(rem_race),
				"ELAPSED: %s" % _format_race_time(elapsed_sec),
				r_col,
				true
			)
		else:
			flight_hud.set_match_timer_display(
				"ORB RACE  |  %s" % _format_race_time(elapsed_sec),
				"CHECKPOINTS: %d" % _get_active_race_checkpoint_count(),
				Color(0.24, 0.92, 1.0),
				true
			)
	elif active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL:
		var tt_s: float = float(Time.get_ticks_msec() - _race_start_msec) / 1000.0 if _race_start_msec > 0 else 0.0
		flight_hud.set_match_timer_display("TIME TRIAL  |  %s" % _format_race_time(tt_s), "CHECKPOINT %d / %d" % [mini(_local_route_index + 1, maxi(1, _local_route.size())), _local_route.size()], Color(0.26, 0.94, 1.0), true)
	elif active_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI:
		flight_hud.set_match_timer_display("1v1 AI DUEL  |  YOU %d : %d AI" % [_solo_player_kills, _solo_ai_kills], "FIRST TO %d KILLS" % SettingsManager.solo_duel_ai_target_kills, Color(1.0, 0.62, 0.24), true)
	else:
		flight_hud.set_match_timer_display(
			"TEST ENVIRONMENT  |  FREE FLIGHT",
			"9 SHIP TARGET DUMMIES  •  GATE & MANEUVER ZONES",
			Color(0.55, 0.95, 0.72),
			true
		)


func _format_clock_mm_ss(seconds_val: float) -> String:
	var total_sec: int = maxi(0, ceili(seconds_val))
	var mins: int = total_sec / 60
	var secs: int = total_sec % 60
	return "%02d:%02d" % [mins, secs]


func _get_deathmatch_leader_summary() -> String:
	var best_peer: int = 0
	var best_kills: int = -1
	for pid_val: Variant in NetworkManager.player_scores.keys():
		var pid: int = int(pid_val)
		var stats: Dictionary = NetworkManager.player_scores[pid_val] as Dictionary
		var k: int = int(stats.get("kills", 0))
		if k > best_kills:
			best_kills = k
			best_peer = pid
	if best_peer <= 0 or best_kills <= 0:
		return "LEADER: NONE"
	return "LEADER: %s (%d)" % [NetworkManager.get_player_name(best_peer), best_kills]


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_dm_time_remaining(rem_seconds: float) -> void:
	if multiplayer.is_server():
		return
	_dm_time_remaining = maxf(0.0, rem_seconds)
	_dm_timer_active = true


func notify_authoritative_score_changed() -> void:
	if _is_in_lobby or _match_completed:
		return
	if active_game_mode != SettingsManager.GameMode.DEATHMATCH:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var kill_limit: int = SettingsManager.dm_kill_limit
	if kill_limit <= 0:
		return
	for pid_val: Variant in NetworkManager.player_scores.keys():
		var stats: Dictionary = NetworkManager.player_scores[pid_val] as Dictionary
		if int(stats.get("kills", 0)) >= kill_limit:
			_complete_deathmatch_authoritative("KILL LIMIT REACHED (%d KILLS)" % kill_limit)
			return

func _finish_arena_setup() -> void:
	if _arena_setup_complete:
		return
	_arena_setup_complete = true
	if not _is_in_lobby:
		_apply_pending_ship_snapshots()

	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			NetworkManager.call_deferred("fulfill_pending_ship_requests")


func is_arena_setup_complete() -> bool:
	return _arena_setup_complete


func _request_local_ship_sync() -> void:
	if (
		not _arena_setup_complete
		or not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
		or _is_in_lobby
	):
		return
	NetworkManager.request_player_ship.rpc_id(
		1,
		SettingsManager.clamp_ship_index(SettingsManager.selected_ship_index)
	)
	_ship_sync_retry_timer = 1.0


func _request_full_sync() -> void:
	if (
		not _arena_setup_complete
		or not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
		or _full_sync_request_pending
	):
		return
	NetworkManager.request_full_sync.rpc_id(1)
	_full_sync_request_pending = true
	_full_sync_retry_timer = 2.0


func _on_player_disconnected(peer_id: int) -> void:
	if multiplayer.is_server():
		NetworkManager.unregister_arena_peer(peer_id)
		_despawn_ship(peer_id)


func handle_player_ship_request(peer_id: int, requested_ship_index: int) -> void:
	if (
		not multiplayer.is_server()
		or peer_id <= 1
		or not _arena_setup_complete
		or _is_in_lobby
	):
		return
	print("[SteamNet] Arena-ready handshake accepted from peer=%d." % peer_id)
	if _find_ship(1) == null:
		_spawn_ship(1)
	var ship_index: int = SettingsManager.clamp_ship_index(requested_ship_index)
	NetworkManager.set_peer_ship_index(peer_id, ship_index)
	var requested_ship: BaseShip = _find_ship(peer_id)
	if requested_ship == null:
		_spawn_ship(peer_id)
	elif requested_ship.selected_ship_index != ship_index:
		requested_ship.set_selected_ship_index(ship_index)

	_arena_ready_peer_ids[peer_id] = true
	_send_ship_snapshots(peer_id)
	NetworkManager.register_arena_peer(peer_id)


func _exit_tree() -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	for peer_id_value: Variant in _arena_ready_peer_ids.keys():
		NetworkManager.unregister_arena_peer(int(peer_id_value))

func _spawn_ship(peer_id: int) -> void:
	if _is_in_lobby or (multiplayer.has_multiplayer_peer() and not multiplayer.is_server()):
		return
	NetworkManager.ensure_player_score_entry(peer_id)
	var ship_index: int = NetworkManager.get_peer_ship_index(peer_id)
	if not NetworkManager._peer_ship_indices.has(peer_id):
		NetworkManager.set_peer_ship_index(peer_id, ship_index)
	var existing_ship: BaseShip = _find_ship(peer_id)
	if existing_ship != null:
		_set_ship_locality(existing_ship)
		if existing_ship.selected_ship_index != ship_index:
			existing_ship.set_selected_ship_index(ship_index)
		_position_ship_for_active_mode(existing_ship)
		_announce_ship_to_active_peers(existing_ship)
		return
	var new_ship: BaseShip = _instantiate_ship(peer_id, ship_index)
	ships_node.add_child(new_ship)
	_set_ship_locality(new_ship)
	_position_ship_for_active_mode(new_ship)
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		new_ship._set_combat_hitboxes_enabled(not new_ship.is_dead)
	_set_ship_race_countdown_locked(new_ship)
	if peer_id == 1:
		call_deferred("_try_bind_local_ship", 1)
	if multiplayer.has_multiplayer_peer():
		_announce_ship_to_active_peers(new_ship)
	else:
		call_deferred("_try_bind_local_ship", 1)


func _position_ship_for_active_mode(ship: BaseShip) -> void:
	if active_game_mode == SettingsManager.GameMode.RACE or active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL:
		_position_ship_for_race(ship)
	elif active_game_mode == SettingsManager.GameMode.DEATHMATCH or active_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI:
		_position_ship_for_deathmatch(ship)
	else:
		var pos: Vector3 = _get_spawn_position(ship.owner_peer_id)
		var look_dir: Vector3 = (-pos).normalized() if pos.length_squared() > 0.01 else Vector3.FORWARD
		var safe_up: Vector3 = Vector3.FORWARD if absf(look_dir.dot(Vector3.UP)) > 0.98 else Vector3.UP
		ship.global_transform = Transform3D(Basis.looking_at(look_dir, safe_up), pos)
		ship._spawn_transform = ship.global_transform


func _position_ship_for_deathmatch(ship: BaseShip) -> void:
	if ship == null:
		return
	if not spawn_transforms.is_empty():
		ship.set_race_respawn_destination(null, spawn_transforms)
		var chosen: Transform3D = ship._choose_open_respawn_transform()
		ship.global_transform = chosen
		ship._spawn_transform = chosen
	else:
		var pos: Vector3 = _get_spawn_position(ship.owner_peer_id)
		ship.global_transform = Transform3D(Basis.looking_at((-pos).normalized(), Vector3.UP), pos)
		ship._spawn_transform = ship.global_transform
	var intro_extra: float = maxf(0.0, _race_countdown_timer)
	if SettingsManager.dm_spawn_protection_sec > 0.01:
		ship.activate_spawn_protection(SettingsManager.dm_spawn_protection_sec + intro_extra)

func _announce_ship_to_active_peers(ship: BaseShip) -> void:
	for peer_id_value: Variant in _arena_ready_peer_ids.keys():
		var peer_id: int = int(peer_id_value)
		if peer_id == 1 or peer_id == ship.owner_peer_id:
			continue
		NetworkManager.send_ship_snapshot(
			peer_id,
			ship.owner_peer_id,
			ship.selected_ship_index,
			ship.global_transform,
			ship.velocity,
			ship.current_hull,
			ship.current_shield,
			ship.is_dead
		)


func _instantiate_ship(peer_id: int, ship_index: int) -> BaseShip:
	var ship: BaseShip = BASE_SHIP_SCENE.instantiate() as BaseShip
	ship.name = "Ship_%d" % peer_id
	ship.owner_peer_id = peer_id
	ship.set_multiplayer_authority(SERVER_PEER_ID)
	if (active_game_mode == SettingsManager.GameMode.RACE or active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL) and not spawn_transforms.is_empty():
		ship.transform = _get_race_start_transform(peer_id)
	elif (active_game_mode == SettingsManager.GameMode.DEATHMATCH or active_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI) and not spawn_transforms.is_empty():
		var slot: int = posmod(_get_spawn_slot(peer_id), spawn_transforms.size())
		ship.transform = spawn_transforms[slot]
	else:
		var spawn_position: Vector3 = _get_spawn_position(peer_id)
		var look_dir: Vector3 = (-spawn_position).normalized() if spawn_position.length_squared() > 0.01 else Vector3.FORWARD
		ship.transform = Transform3D(
			Basis.looking_at(look_dir, Vector3.UP),
			spawn_position
		)
	ship.set_selected_ship_index(ship_index)
	return ship

func _get_spawn_position(peer_id: int) -> Vector3:
	var spawn_slot: int = _get_spawn_slot(peer_id)
	var spawn_radius: float = 24.0
	if active_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT:
		spawn_radius = ArenaGenerator.HUB_RADIUS + 8.0

	if spawn_slot == 0:
		return Vector3(-spawn_radius, 0.0, 0.0)
	if spawn_slot == 1:
		return Vector3(spawn_radius, 0.0, 0.0)

	var ring_slot: int = spawn_slot - 2
	var angle: float = TAU * float(ring_slot) / float(NetworkManager.MAX_CLIENTS)
	return Vector3(
		sin(angle) * spawn_radius,
		0.0,
		cos(angle) * spawn_radius
	)


func _get_spawn_slot(peer_id: int) -> int:
	var spawn_slot: int = int(_spawn_slots.get(peer_id, -1))
	if spawn_slot < 0:
		var occupied_slots: Dictionary = {}
		for slot_value: Variant in _spawn_slots.values():
			occupied_slots[int(slot_value)] = true
		spawn_slot = 0
		while occupied_slots.has(spawn_slot):
			spawn_slot += 1
		_spawn_slots[peer_id] = spawn_slot
	return spawn_slot


func _despawn_ship(peer_id: int) -> void:
	_arena_ready_peer_ids.erase(peer_id)
	_spawn_slots.erase(peer_id)
	var ship: BaseShip = _find_ship(peer_id)
	if ship:
		print("[SteamNet] Removing server ship replica Ship_%d." % peer_id)
		if multiplayer.has_multiplayer_peer():
			for active_peer_value: Variant in _arena_ready_peer_ids.keys():
				var active_peer_id: int = int(active_peer_value)
				if active_peer_id != 1:
					NetworkManager.remove_ship_replica(active_peer_id, peer_id)
		ship.queue_free()


func _find_ship(peer_id: int) -> BaseShip:
	for child: Node in ships_node.get_children():
		if child is BaseShip:
			var ship: BaseShip = child as BaseShip
			if ship.owner_peer_id == peer_id:
				return ship
	return null


func _send_ship_snapshots(peer_id: int) -> void:
	if not _arena_setup_complete or not _arena_ready_peer_ids.has(peer_id):
		return
	for child: Node in ships_node.get_children():
		if not child is BaseShip or child.is_queued_for_deletion():
			continue
		var ship: BaseShip = child as BaseShip
		NetworkManager.send_ship_snapshot(
			peer_id,
			ship.owner_peer_id,
			ship.selected_ship_index,
			ship.global_transform,
			ship.velocity,
			ship.current_hull,
			ship.current_shield,
			ship.is_dead
		)


func send_full_sync_to_peer(peer_id: int) -> void:
	if not multiplayer.is_server() or not _arena_setup_complete:
		return
	if not _arena_ready_peer_ids.has(peer_id):
		print("[SteamNet] Full sync skipped for unready peer=%d." % peer_id)
		return
	print("[SteamNet] Sending full sync to peer=%d." % peer_id)
	_send_ship_snapshots(peer_id)


func apply_ship_snapshot(
	peer_id: int,
	ship_index: int,
	ship_transform: Transform3D,
	ship_velocity: Vector3,
	hull: float,
	shield: float,
	dead: bool
) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return
	if not _arena_setup_complete or _is_in_lobby:
		print("[SteamNet] Queued ship snapshot ship=Ship_%d until the match starts." % peer_id)
		_pending_ship_snapshots.append(
			_apply_ship_snapshot_now.bind(
				peer_id,
				ship_index,
				ship_transform,
				ship_velocity,
				hull,
				shield,
				dead
			)
		)
		return
	_apply_ship_snapshot_now(
		peer_id,
		ship_index,
		ship_transform,
		ship_velocity,
		hull,
		shield,
		dead
	)


func _apply_ship_snapshot_now(
	peer_id: int,
	ship_index: int,
	ship_transform: Transform3D,
	ship_velocity: Vector3,
	hull: float,
	shield: float,
	dead: bool
) -> void:
	var ship: BaseShip = _find_ship(peer_id)
	if ship == null:
		ship = _instantiate_ship(peer_id, ship_index)
		ships_node.add_child(ship)
	else:
		ship.set_selected_ship_index(ship_index)
	_set_ship_locality(ship)
	if peer_id == multiplayer.get_unique_id():
		SettingsManager.selected_ship_index = SettingsManager.clamp_ship_index(ship_index)
	ship.apply_replicated_state(ship_transform, ship_velocity, hull, shield, dead)
	ship._spawn_transform = ship_transform
	if active_game_mode == SettingsManager.GameMode.RACE:
		_align_local_rig_to_spawn(ship)
		_resolve_local_race_route()
	elif active_game_mode == SettingsManager.GameMode.DEATHMATCH:
		ship.set_race_respawn_destination(null, spawn_transforms)
		_align_local_rig_to_spawn(ship)
	print("[SteamNet] Applied snapshot ship=Ship_%d dead=%s." % [peer_id, str(dead)])
	_full_sync_request_pending = false
	if peer_id == multiplayer.get_unique_id():
		_local_ship_received = true
		call_deferred("_try_bind_local_ship", peer_id)
		call_deferred("_try_initialize_race_gameplay")
	if peer_id == 1:
		_host_ship_received = true


func _apply_pending_ship_snapshots() -> void:
	print("[SteamNet] Applying %d queued ship snapshots." % _pending_ship_snapshots.size())
	for snapshot_apply: Callable in _pending_ship_snapshots:
		snapshot_apply.call()
	_pending_ship_snapshots.clear()


func apply_ship_state(
	peer_id: int,
	ship_transform: Transform3D,
	ship_velocity: Vector3,
	hull: float,
	shield: float,
	dead: bool
) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return
	var ship: BaseShip = _find_ship(peer_id)
	if ship:
		ship.apply_replicated_state(ship_transform, ship_velocity, hull, shield, dead)
	else:
		print("[SteamNet] State references missing Ship_%d; requesting full sync." % peer_id)
		_request_full_sync()


func remove_ship_replica(peer_id: int) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return
	_spawn_slots.erase(peer_id)
	var ship: BaseShip = _find_ship(peer_id)
	if ship:
		print("[SteamNet] Removing ship replica Ship_%d." % peer_id)
		ship.queue_free()
	else:
		print("[SteamNet] Replica removal received for missing Ship_%d." % peer_id)


func _bind_local_ship_when_ready() -> void:
	var local_peer_id: int = 1
	if multiplayer.has_multiplayer_peer():
		local_peer_id = multiplayer.get_unique_id()
	call_deferred("_try_bind_local_ship", local_peer_id)


@rpc("authority", "call_local", "reliable")
func _launch_game() -> void:
	launch_match()


func _on_respawn_requested(ship_index: int) -> void:
	if not _is_awaiting_respawn or not is_instance_valid(local_ship):
		return
	var clamped_index: int = SettingsManager.clamp_ship_index(ship_index)
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			request_respawn_with_ship(clamped_index)
		else:
			request_respawn_with_ship.rpc_id(1, clamped_index)
	else:
		local_ship.respawn_with_ship_authoritative(clamped_index)
		handle_peer_ship_respawned(
			SERVER_PEER_ID,
			clamped_index,
			local_ship.global_transform,
			local_ship.current_hull,
			local_ship.current_shield
		)


@rpc("any_peer", "call_local", "reliable")
func request_respawn_with_ship(ship_index: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = NetworkManager.get_rpc_sender_peer_id()
	if sender_id <= 0:
		return
	var ship: BaseShip = _find_ship(sender_id)
	if (
		ship == null
		or not ship.is_dead
		or (
			active_game_mode != SettingsManager.GameMode.DEATHMATCH
			and active_game_mode != SettingsManager.GameMode.TEST_ENVIRONMENT
		)
	):
		return
	var selected_index: int = SettingsManager.clamp_ship_index(ship_index)
	NetworkManager.set_peer_ship_index(sender_id, selected_index)
	NetworkManager._broadcast_ship_selections.rpc(NetworkManager.player_ship_selections)
	ship.respawn_with_ship_authoritative(selected_index)
	NetworkManager.broadcast_ship_snapshot(ship)
	if sender_id == SERVER_PEER_ID:
		handle_peer_ship_respawned(
			sender_id,
			selected_index,
			ship.global_transform,
			ship.current_hull,
			ship.current_shield
		)
	else:
		NetworkManager.notify_peer_ship_respawned.rpc_id(
			sender_id,
			sender_id,
			selected_index,
			ship.global_transform,
			ship.current_hull,
			ship.current_shield
		)


func _on_ship_destroyed(ship: BaseShip, _attacker_id: int) -> void:
	if active_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI:
		_handle_solo_duel_ship_destroyed(ship)
		return
	if ship == local_ship and (active_game_mode == SettingsManager.GameMode.RACE or active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL):
		return
		handle_peer_ship_destroyed(ship.owner_peer_id)


func handle_peer_ship_destroyed(peer_id: int) -> void:
	var local_peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if (
		peer_id != local_peer_id
		or (
			active_game_mode != SettingsManager.GameMode.DEATHMATCH
			and active_game_mode != SettingsManager.GameMode.TEST_ENVIRONMENT
		)
	):
		return
	_is_awaiting_respawn = true
	_match_state = MatchState.RESPAWN_LOBBY
	flight_hud.visible = false
	_overview_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_flight_rig):
		_flight_rig.set_controls_paused(true)
	if _lobby_overlay:
		_lobby_overlay.set_respawn_mode(true)
		_lobby_overlay.visible = true


func handle_peer_ship_respawned(
	peer_id: int,
	ship_index: int,
	ship_transform: Transform3D,
	hull: float,
	shield: float
) -> void:
	var local_peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if peer_id != local_peer_id:
		return
	_is_awaiting_respawn = false
	_match_state = MatchState.IN_MATCH
	if is_instance_valid(local_ship):
		local_ship.set_selected_ship_index(ship_index)
		if active_game_mode == SettingsManager.GameMode.DEATHMATCH and SettingsManager.dm_spawn_protection_sec > 0.01:
			local_ship.activate_spawn_protection(SettingsManager.dm_spawn_protection_sec)
		local_ship.apply_replicated_state(
			ship_transform,
			Vector3.ZERO,
			hull,
			shield,
			false
		)
	if _lobby_overlay:
		_lobby_overlay.close_for_flight(flight_hud)
	else:
		flight_hud.release_flight_ui_focus()
	flight_hud.visible = true
	if is_instance_valid(_flight_rig):
		_flight_rig.set_controls_paused(false)
	if is_instance_valid(local_ship):
		local_ship.camera_3d.make_current()
	Input.mouse_mode = (
		Input.MOUSE_MODE_CAPTURED
		if is_instance_valid(_flight_rig) and _flight_rig.mouse_flight_enabled
		else Input.MOUSE_MODE_VISIBLE
	)


func _try_bind_local_ship(peer_id: int) -> bool:
	if _spawned_rig_peer_id == peer_id:
		return true
	var ship: BaseShip = ships_node.get_node_or_null("Ship_%d" % peer_id) as BaseShip
	if ship == null or ship.owner_peer_id != peer_id:
		return false
	if not _is_local_ship_owner(ship):
		ship.set_as_local_player(false)
		return false

	var existing_rig: PCRig = get_node_or_null("PCRig_%d" % peer_id) as PCRig
	if existing_rig:
		existing_rig.queue_free()

	var rig: PCRig = PCRig.new()
	rig.name = "PCRig_%d" % peer_id
	rig.target_ship = ship
	add_child(rig)
	_flight_rig = rig
	_spawned_rig_peer_id = peer_id

	ship.set_as_local_player(true)
	if not ship.ship_destroyed.is_connected(_on_ship_destroyed):
		ship.ship_destroyed.connect(_on_ship_destroyed)

	flight_hud.set_target_ship(ship)
	pause_overlay.flight_rig = rig
	local_ship = ship
	_try_initialize_local_gameplay()
	_align_local_rig_to_spawn(ship)
	_resolve_local_race_route()
	_try_initialize_race_gameplay()
	return true


func _try_initialize_local_gameplay() -> void:
	if not _arena_generated or not is_instance_valid(local_ship):
		return

	# Only launch if not in lobby
	if _is_in_lobby:
		flight_hud.visible = false
		_overview_camera.current = true
		if is_instance_valid(local_ship):
			local_ship.set_as_local_player(true) # Bind for HUD but keep camera on overview
			_overview_camera.make_current()
		return

	flight_hud.visible = true
	flight_hud.release_flight_ui_focus()
	local_ship.camera_3d.make_current()
	if active_game_mode == SettingsManager.GameMode.RACE or active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL:
		_resolve_local_race_route()
		_try_initialize_race_gameplay()
	elif _flight_rig != null:
		_flight_rig.set_controls_paused(_is_awaiting_respawn)
		if not _is_awaiting_respawn:
			local_ship.camera_3d.make_current()


func launch_match() -> void:
	if not _is_in_lobby:
		return
	_is_in_lobby = false
	_match_completed = false
	_match_state = MatchState.IN_MATCH
	_dm_time_remaining = float(SettingsManager.dm_time_limit_sec)
	_dm_timer_active = false
	_dm_timer_sync_accum = 0.0

	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		NetworkManager.reset_all_scores()

	_apply_pending_ship_snapshots()
	_prepare_race_start()
	_overview_camera.current = false
	if _lobby_overlay:
		_lobby_overlay.close_for_flight(flight_hud)
	else:
		flight_hud.release_flight_ui_focus()
	flight_hud.visible = is_instance_valid(local_ship)

	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			_arena_ready_peer_ids[SERVER_PEER_ID] = true
			NetworkManager.register_arena_peer(SERVER_PEER_ID)
			_spawn_ship(SERVER_PEER_ID)
		else:
			_request_local_ship_sync()
	else:
		_spawn_ship(SERVER_PEER_ID)
		if _is_solo_singleplayer_mode():
			_try_bind_local_ship(SERVER_PEER_ID)

	if is_instance_valid(_flight_rig):
		_flight_rig.set_controls_paused(false)
	if is_instance_valid(local_ship):
		_try_initialize_local_gameplay()

	if active_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI:
		_solo_player_kills = 0
		_solo_ai_kills = 0
		_spawn_solo_duel_ai_bot()
	if active_game_mode == SettingsManager.GameMode.RACE or active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL:
		_set_race_countdown_locked(true)
		if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
			if multiplayer.has_multiplayer_peer():
				_start_race_countdown.rpc("GO!")
			else:
				_start_race_countdown("GO!")
	elif active_game_mode == SettingsManager.GameMode.DEATHMATCH or active_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI:
		_set_race_countdown_locked(true)
		if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
			if multiplayer.has_multiplayer_peer():
				_start_race_countdown.rpc("FIGHT!")
			else:
				_start_race_countdown("FIGHT!")

func _return_to_main_menu() -> void:
	NetworkManager.disconnect_from_game()
	multiplayer.multiplayer_peer = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var change_error: Error = get_tree().change_scene_to_file("res://UI/MainMenu.tscn")
	if change_error != OK:
		push_error("TestArena: Failed to return to the main menu (Error: %d)." % change_error)


func _set_ship_locality(ship: BaseShip) -> void:
	ship.set_as_local_player(_is_local_ship_owner(ship))


func _is_local_ship_owner(ship: BaseShip) -> bool:
	if not multiplayer.has_multiplayer_peer():
		return ship.owner_peer_id == SERVER_PEER_ID
	return ship.owner_peer_id == multiplayer.get_unique_id()


func _configure_celestial_lighting() -> void:
	var sun: Node3D = get_node_or_null("Landmarks/CelestialBodies/Sun") as Node3D
	var directional_light: DirectionalLight3D = get_node_or_null(
		"DirectionalLight3D"
	) as DirectionalLight3D
	if sun == null or directional_light == null:
		push_error("TestArena requires a Sun landmark and DirectionalLight3D.")
		return

	var solar_material: StandardMaterial3D = StandardMaterial3D.new()
	solar_material.albedo_color = Color(1.0, 0.82, 0.56)
	solar_material.emission_enabled = true
	solar_material.emission = Color(1.0, 0.68, 0.34)
	solar_material.emission_energy_multiplier = 1.4
	var sun_meshes: Array[Node] = sun.find_children("*", "MeshInstance3D", true, false)
	for sun_mesh_value: Node in sun_meshes:
		var sun_mesh: MeshInstance3D = sun_mesh_value as MeshInstance3D
		sun_mesh.material_override = solar_material
		sun_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	directional_light.global_position = sun.global_position
	directional_light.light_energy = 3.65
	directional_light.light_color = Color(1.0, 0.95, 0.88)
	directional_light.look_at(Vector3.ZERO, Vector3.UP)
	SettingsManager.apply_scene_graphics(self)


func _on_arena_settings_changed() -> void:
	SettingsManager.apply_viewport_3d_quality(get_viewport())
	SettingsManager.apply_scene_graphics(self)
	if _arena_generator != null:
		_arena_generator.refresh_graphics_quality()


func _create_loading_overlay() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.name = "ArenaLoadingOverlay"
	_loading_layer.layer = 100
	add_child(_loading_layer)

	_loading_root = Control.new()
	_loading_root.name = "LoadingRoot"
	_loading_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_layer.add_child(_loading_root)

	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = "SpaceBackdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.008, 0.015, 0.04, 0.97)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_root.add_child(backdrop)

	var panel: PanelContainer = PanelContainer.new()
	panel.name = "ProgressPanel"
	panel.custom_minimum_size = Vector2(640.0, 250.0)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -320.0
	panel.offset_top = -125.0
	panel.offset_right = 320.0
	panel.offset_bottom = 125.0
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.055, 0.105, 0.98)
	panel_style.border_color = Color(0.12, 0.78, 0.95, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 30.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_right = 30.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	_loading_root.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	var title: Label = Label.new()
	title.text = "GENERATING ARENA SECTOR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.72, 0.95, 1.0))
	title.add_theme_font_size_override("font_size", 26)
	content.add_child(title)

	_loading_seed_label = Label.new()
	_loading_seed_label.text = "SECTOR SEED: PENDING"
	_loading_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_seed_label.add_theme_color_override("font_color", Color(0.38, 0.72, 0.84))
	_loading_seed_label.add_theme_font_size_override("font_size", 14)
	content.add_child(_loading_seed_label)

	_loading_status_label = Label.new()
	_loading_status_label.text = "Preparing 1.4 km spherical arena..."
	_loading_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_status_label.add_theme_color_override("font_color", Color(0.82, 0.88, 0.96))
	content.add_child(_loading_status_label)

	_loading_progress_bar = ProgressBar.new()
	_loading_progress_bar.min_value = 0.0
	_loading_progress_bar.max_value = 100.0
	_loading_progress_bar.value = 5.0
	_loading_progress_bar.show_percentage = true
	_loading_progress_bar.custom_minimum_size = Vector2(0.0, 24.0)
	var progress_background: StyleBoxFlat = StyleBoxFlat.new()
	progress_background.bg_color = Color(0.035, 0.10, 0.16, 1.0)
	progress_background.set_corner_radius_all(5)
	var progress_fill: StyleBoxFlat = StyleBoxFlat.new()
	progress_fill.bg_color = Color(0.08, 0.78, 0.96, 1.0)
	progress_fill.set_corner_radius_all(5)
	_loading_progress_bar.add_theme_stylebox_override("background", progress_background)
	_loading_progress_bar.add_theme_stylebox_override("fill", progress_fill)
	_loading_progress_bar.add_theme_color_override("font_color", Color(0.9, 0.98, 1.0))
	content.add_child(_loading_progress_bar)


func _set_loading_progress(percent: float, status_text: String) -> void:
	if _loading_status_label == null or _loading_progress_bar == null:
		return
	_loading_status_label.text = status_text
	if _progress_tween != null and _progress_tween.is_running():
		_progress_tween.kill()
	_progress_tween = create_tween()
	_progress_tween.tween_property(
		_loading_progress_bar,
		"value",
		clampf(percent, 0.0, 100.0),
		0.35
	)


func _position_local_ship() -> void:
	var peer_id: int = (
		multiplayer.get_unique_id()
		if multiplayer.has_multiplayer_peer()
		else SERVER_PEER_ID
	)
	local_ship = _find_ship(peer_id)
	if local_ship == null or spawn_transforms.is_empty():
		return
	var route_value: Array = _player_routes.get(peer_id, [])
	_local_route.clear()
	for gate_value: Variant in route_value:
		var route_gate: FPVGate = gate_value as FPVGate
		if route_gate != null:
			_local_route.append(route_gate)
	if _local_route.is_empty():
		push_error("TestArena has no checkpoint route for the local player.")
		return
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		_position_ship_for_race(local_ship)
	local_ship.set_race_respawn_destination(_local_route[0], spawn_transforms)


func _position_ship_for_race(ship: BaseShip) -> void:
	if (
		(active_game_mode != SettingsManager.GameMode.RACE and active_game_mode != SettingsManager.GameMode.SOLO_TIME_TRIAL)
		or spawn_transforms.is_empty()
		or ship.owner_peer_id <= 0
	):
		return
	var spawn_slot: int = _get_spawn_slot(ship.owner_peer_id)
	var spawn_index: int = posmod(spawn_slot, spawn_transforms.size())
	var spawn_transform: Transform3D = spawn_transforms[spawn_index]
	var route_value: Array = _player_routes.get(ship.owner_peer_id, [])
	var first_gate: FPVGate = route_value[0] as FPVGate if not route_value.is_empty() else null
	ship.global_transform = _get_race_start_transform(ship.owner_peer_id)
	ship._spawn_transform = ship.global_transform
	ship.set_race_respawn_destination(first_gate, spawn_transforms)


func _get_race_player_ids() -> Array[int]:
	var player_ids: Array[int] = []
	if multiplayer.has_multiplayer_peer():
		for peer_id: int in multiplayer.get_peers():
			player_ids.append(peer_id)
		var local_peer_id: int = multiplayer.get_unique_id()
		if not player_ids.has(local_peer_id):
			player_ids.append(local_peer_id)
	else:
		player_ids.append(1)
	player_ids.sort()
	return player_ids


func _prepare_race_start() -> void:
	if active_game_mode != SettingsManager.GameMode.RACE or not _arena_generated:
		return
	if checkpoint_gates.is_empty():
		return
	var player_ids: Array[int] = _get_race_player_ids()
	if _arena_generator != null:
		var resolved_routes: Dictionary[int, Array] = _arena_generator.generate_player_routes(
			player_ids,
			checkpoint_gates,
			_get_active_race_checkpoint_count()
		)
		if not resolved_routes.is_empty():
			_player_routes = resolved_routes
	for peer_id: int in player_ids:
		var ship: BaseShip = _find_ship(peer_id)
		if ship != null:
			_position_ship_for_race(ship)


func _get_race_start_transform(peer_id: int) -> Transform3D:
	var spawn_slot: int = _get_spawn_slot(peer_id)
	var spawn_index: int = posmod(spawn_slot, spawn_transforms.size())
	var slot_position: Vector3 = spawn_transforms[spawn_index].origin
	var route_value: Array = _player_routes.get(peer_id, [])
	if route_value.is_empty():
		for fallback_peer: int in _player_routes.keys():
			route_value = _player_routes.get(fallback_peer, [])
			if not route_value.is_empty():
				break
	var checkpoint_1_pos: Vector3 = (
		(route_value[0] as FPVGate).global_position
		if not route_value.is_empty() and is_instance_valid(route_value[0])
		else Vector3.FORWARD
	)
	var direction: Vector3 = (checkpoint_1_pos - slot_position).normalized()
	return Transform3D(Basis.looking_at(direction, Vector3.UP), slot_position)


func _set_ship_race_countdown_locked(ship: BaseShip) -> void:
	if not is_instance_valid(ship):
		return
	ship.race_countdown_locked = (
		(
			active_game_mode == SettingsManager.GameMode.RACE
			or active_game_mode == SettingsManager.GameMode.DEATHMATCH
			or _is_solo_singleplayer_mode()
		)
		and _race_countdown_timer > 0.0
	)


func _set_race_countdown_locked(locked: bool) -> void:
	for child: Node in ships_node.get_children():
		if child is BaseShip:
			(child as BaseShip).race_countdown_locked = locked


@rpc("authority", "call_local", "reliable")
func _start_race_countdown(go_word: String = "GO!") -> void:
	if (
		active_game_mode != SettingsManager.GameMode.RACE
		and active_game_mode != SettingsManager.GameMode.DEATHMATCH
		and not _is_solo_singleplayer_mode()
	):
		return
	_intro_go_word = go_word
	_race_countdown_started = true
	_race_countdown_timer = 3.0
	_race_countdown_go_timer = 0.0
	_set_race_countdown_locked(true)
	flight_hud.set_race_countdown("3")


func _align_local_rig_to_spawn(ship: BaseShip) -> void:
	if not is_instance_valid(ship) or not is_instance_valid(_flight_rig):
		return
	if _flight_rig.target_ship == ship:
		_flight_rig.align_to_ship_spawn(ship.global_transform)


func _resolve_local_race_route() -> void:
	if active_game_mode != SettingsManager.GameMode.RACE and active_game_mode != SettingsManager.GameMode.SOLO_TIME_TRIAL:
		return
	var peer_id: int = (
		multiplayer.get_unique_id()
		if multiplayer.has_multiplayer_peer()
		else SERVER_PEER_ID
	)
	local_ship = local_ship if is_instance_valid(local_ship) else _find_ship(peer_id)
	if not is_instance_valid(local_ship):
		return
	_local_route.clear()
	var route_value: Array = _player_routes.get(peer_id, [])
	for gate_value: Variant in route_value:
		var route_gate: FPVGate = gate_value as FPVGate
		if route_gate != null:
			_local_route.append(route_gate)


func _try_initialize_race_gameplay() -> void:
	if (
		(active_game_mode != SettingsManager.GameMode.RACE and active_game_mode != SettingsManager.GameMode.SOLO_TIME_TRIAL)
		or _is_in_lobby
		or not _arena_generated
		or not is_instance_valid(local_ship)
		or _local_route.is_empty()
	):
		return
	_initialize_race_gameplay()


func _initialize_arena_powerup_gates() -> void:
	if _powerup_gates_initialized or not is_instance_valid(_generated_arena):
		return
	var gates: Array[Node] = _generated_arena.find_children("*", "FPVGate", true, false)
	for gate_value: Node in gates:
		var gate: FPVGate = gate_value as FPVGate
		if gate == null:
			continue
		if (
			gate.gate_type == FPVGate.GateType.SHIELD
			or gate.gate_type == FPVGate.GateType.HEALTH
			or gate.gate_type == FPVGate.GateType.FLARES
			or gate.gate_type == FPVGate.GateType.MISSILE
		):
			gate.initialize_powerup_cooldown()
	_powerup_gates_initialized = true
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			for peer_id: int in _pending_powerup_state_peers:
				_send_powerup_gate_states(peer_id)
			_pending_powerup_state_peers.clear()
		else:
			_request_powerup_gate_states.rpc_id(1)


func _initialize_race_gameplay() -> void:
	if _race_gameplay_ready:
		return
	var hud: FlightHUD = get_node_or_null("FlightHUD") as FlightHUD
	if not is_instance_valid(local_ship) or hud == null or _local_route.is_empty():
		push_error("TestArena requires a local ship, assigned route, and FlightHUD for race gameplay.")
		return

	_initialize_arena_powerup_gates()
	var gates: Array[Node] = _generated_arena.find_children("*", "FPVGate", true, false)
	for gate_value: Node in gates:
		var gate: FPVGate = gate_value as FPVGate
		if gate != null and gate.gate_type == FPVGate.GateType.PATH:
			if not gate.gate_passed.is_connected(_on_gate_passed):
				gate.gate_passed.connect(_on_gate_passed)

	_local_route_index = 0
	_race_start_msec = 0
	_local_player_finished = false
	_race_finish_times.clear()
	_race_finished_peers.clear()
	_race_standings.clear()
	_set_current_race_target()
	_race_gameplay_ready = true

@rpc("any_peer", "call_remote", "reliable")
func _request_powerup_gate_states() -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	if not _powerup_gates_initialized:
		if not _pending_powerup_state_peers.has(sender_id):
			_pending_powerup_state_peers.append(sender_id)
		return
	_send_powerup_gate_states(sender_id)


func _send_powerup_gate_states(peer_id: int) -> void:
	var gates: Array[Node] = _generated_arena.find_children("*", "FPVGate", true, false)
	for gate_value: Node in gates:
		var gate: FPVGate = gate_value as FPVGate
		if gate == null:
			continue
		if (
			gate.gate_type != FPVGate.GateType.SHIELD
			and gate.gate_type != FPVGate.GateType.HEALTH
			and gate.gate_type != FPVGate.GateType.FLARES
			and gate.gate_type != FPVGate.GateType.MISSILE
		):
			continue
		gate._receive_powerup_gate_state.rpc_id(
			peer_id,
			gate.is_gate_active,
			gate.cooldown_remaining
		)


func _set_current_race_target() -> void:
	var hud: FlightHUD = get_node_or_null("FlightHUD") as FlightHUD
	if hud == null:
		return

	if _local_route_index < _local_route.size():
		var target_gate: FPVGate = _local_route[_local_route_index]
		if not is_instance_valid(target_gate):
			push_error(
				"TestArena route lost checkpoint %d; switching to the return-to-spawn leg."
				% (_local_route_index + 1)
			)
			_local_route_index = _local_route.size()
		else:
			var is_tt_mode: bool = (active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL)
			var next_gate: FPVGate = _local_route[_local_route_index + 1] if (is_tt_mode and (_local_route_index + 1) < _local_route.size()) else null
			for checkpoint: FPVGate in checkpoint_gates:
				if not is_instance_valid(checkpoint):
					continue
				if is_tt_mode:
					if checkpoint == target_gate:
						checkpoint.set_checkpoint_preview_state(FPVGate.CheckpointPreviewState.CURRENT_YELLOW)
					elif next_gate != null and checkpoint == next_gate:
						checkpoint.set_checkpoint_preview_state(FPVGate.CheckpointPreviewState.NEXT_WHITE)
					else:
						checkpoint.set_checkpoint_preview_state(FPVGate.CheckpointPreviewState.INACTIVE)
				else:
					checkpoint.set_checkpoint_preview_state(FPVGate.CheckpointPreviewState.NONE)
					checkpoint.set_gate_active(checkpoint == target_gate)
			if is_instance_valid(local_ship):
				local_ship.set_race_respawn_destination(target_gate, spawn_transforms)
			hud.set_race_target(
				target_gate.global_position,
				"CHECKPOINT %d / %d" % [_local_route_index + 1, _local_route.size()],
				"NEXT TARGET"
			)
			return

	for checkpoint: FPVGate in checkpoint_gates:
		if is_instance_valid(checkpoint):
			if active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL:
				checkpoint.set_checkpoint_preview_state(FPVGate.CheckpointPreviewState.INACTIVE)
			else:
				checkpoint.set_checkpoint_preview_state(FPVGate.CheckpointPreviewState.NONE)
				checkpoint.set_gate_active(false)
	if is_instance_valid(local_ship):
		local_ship.set_race_respawn_destination(null, spawn_transforms)
	_brighten_spawn_sphere()
	hud.set_race_target(Vector3.ZERO, "FINAL: RETURN TO SPAWN", "RETURN TO SPAWN")


func _brighten_spawn_sphere() -> void:
	if not is_instance_valid(_generated_arena):
		return
	var spawn_sphere: Node3D = _generated_arena.get_node_or_null(
		"CentralSpawnHub/SpawnSphere"
	) as Node3D
	if spawn_sphere == null:
		return
	var mesh_values: Array[Node] = spawn_sphere.find_children(
		"*", "MeshInstance3D", true, false
	)
	var sphere_material: StandardMaterial3D
	var wire_material: StandardMaterial3D
	for mesh_value: Node in mesh_values:
		var mesh_instance: MeshInstance3D = mesh_value as MeshInstance3D
		if mesh_instance == null:
			continue
		var original_material: Material = mesh_instance.material_override
		if original_material == null and mesh_instance.mesh != null:
			if mesh_instance.mesh.get_surface_count() > 0:
				original_material = mesh_instance.get_active_material(0)
				if original_material == null:
					original_material = mesh_instance.mesh.surface_get_material(0)
		var material: StandardMaterial3D = StandardMaterial3D.new()
		if original_material is StandardMaterial3D:
			var duplicated_material: StandardMaterial3D = (
				original_material.duplicate() as StandardMaterial3D
			)
			if duplicated_material != null:
				material = duplicated_material
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.emission_enabled = true
		mesh_instance.material_override = material
		if mesh_instance.name == "GeodesicWireframe":
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.albedo_color = Color(1.0, 0.82, 0.2, 0.9)
			material.emission = Color(1.0, 0.66, 0.08)
			material.emission_energy_multiplier = 3.2
			wire_material = material
		else:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			material.albedo_color = Color(1.0, 0.72, 0.12, 0.2)
			material.emission = Color(1.0, 0.62, 0.08)
			material.emission_energy_multiplier = 1.4
			sphere_material = material

	if sphere_material == null and wire_material == null:
		return
	if _spawn_pulse_tween != null and _spawn_pulse_tween.is_running():
		_spawn_pulse_tween.kill()
	_spawn_pulse_tween = create_tween().set_loops()
	if sphere_material != null and wire_material != null:
		_spawn_pulse_tween.tween_property(
			sphere_material,
			"emission_energy_multiplier",
			2.4,
			0.8
		)
		_spawn_pulse_tween.parallel().tween_property(
			wire_material,
			"emission_energy_multiplier",
			5.0,
			0.8
		)
		_spawn_pulse_tween.tween_property(
			sphere_material,
			"emission_energy_multiplier",
			1.0,
			0.8
		)
		_spawn_pulse_tween.parallel().tween_property(
			wire_material,
			"emission_energy_multiplier",
			2.5,
			0.8
		)
	elif sphere_material != null:
		_spawn_pulse_tween.tween_property(
			sphere_material,
			"emission_energy_multiplier",
			2.4,
			0.8
		)
		_spawn_pulse_tween.tween_property(
			sphere_material,
			"emission_energy_multiplier",
			1.0,
			0.8
		)
	elif wire_material != null:
		_spawn_pulse_tween.tween_property(
			wire_material,
			"emission_energy_multiplier",
			5.0,
			0.8
		)
		_spawn_pulse_tween.tween_property(
			wire_material,
			"emission_energy_multiplier",
			2.5,
			0.8
		)


func _on_gate_passed(ship: BaseShip, gate: FPVGate) -> void:
	if ship != local_ship or not _is_local_ship_owner(ship) or _local_player_finished:
		return
	if _local_route_index >= _local_route.size() or not is_instance_valid(gate):
		return
	var expected_gate: FPVGate = _local_route[_local_route_index]
	if not is_instance_valid(expected_gate) or expected_gate != gate:
		return
	_local_route_index += 1
	var hud: FlightHUD = get_node_or_null("FlightHUD") as FlightHUD
	if hud != null:
		hud.show_gate_feedback(
			"CHECKPOINT %d CLEARED" % _local_route_index,
			Color(1.0, 0.82, 0.15)
		)
	if active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL and _local_route_index >= _local_route.size():
		for cp_done: FPVGate in checkpoint_gates:
			if is_instance_valid(cp_done):
				cp_done.set_checkpoint_preview_state(FPVGate.CheckpointPreviewState.INACTIVE)
		_finish_solo_time_trial()
		return
	_set_current_race_target()


func _physics_process(_delta: float) -> void:
	if (
		(active_game_mode != SettingsManager.GameMode.RACE and active_game_mode != SettingsManager.GameMode.SOLO_TIME_TRIAL)
		or not _race_gameplay_ready
		or _local_player_finished
		or _local_route.is_empty()
	):
		return
	if _local_route_index < _local_route.size():
		var target_gate: FPVGate = _local_route[_local_route_index]
		if not is_instance_valid(target_gate):
			_set_current_race_target()
			return
		var hud: FlightHUD = get_node_or_null("FlightHUD") as FlightHUD
		if hud != null:
			hud.update_race_target_position(target_gate.global_position)
		return

	if (
		active_game_mode == SettingsManager.GameMode.RACE
		and is_instance_valid(local_ship)
		and (
			local_ship.global_position.distance_to(Vector3.ZERO)
			<= ArenaGenerator.HUB_RADIUS + 6.0
		)
	):
		_finish_race()


func _setup_test_environment() -> void:
	var reference_objects: Node = get_node_or_null("ReferenceObjects")
	if reference_objects != null:
		remove_child(reference_objects)
		reference_objects.free()

	var legacy_course: Node = get_node_or_null("Landmarks/RaceCourse")
	if legacy_course != null:
		var landmarks: Node = legacy_course.get_parent()
		landmarks.remove_child(legacy_course)
		legacy_course.free()
	var celestial_bodies: Node = get_node_or_null("Landmarks/CelestialBodies")
	if celestial_bodies != null:
		for child: Node in celestial_bodies.get_children():
			if child.name.to_lower().begins_with("moon"):
				celestial_bodies.remove_child(child)
				child.free()

	var legacy_dummies: Node = get_node_or_null("TargetDummies")
	if legacy_dummies != null:
		remove_child(legacy_dummies)
		legacy_dummies.free()

	_test_environment_root = Node3D.new()
	_test_environment_root.name = "TestEnvironmentZones"
	add_child(_test_environment_root)
	_create_test_gate_showcase()
	_create_test_moon_cluster()
	_create_test_target_range()


func _create_test_gate_showcase() -> void:
	_create_test_zone_label(
		"GATE SHOWCASE",
		Vector3(0.0, 27.0, -520.0),
		Color(0.25, 0.88, 1.0)
	)
	var gate_types: Array[FPVGate.GateType] = [
		FPVGate.GateType.SHIELD,
		FPVGate.GateType.HEALTH,
		FPVGate.GateType.FLARES,
		FPVGate.GateType.MISSILE,
		FPVGate.GateType.PATH
	]
	var gate_sizes: Array[FPVGate.GateSize] = [
		FPVGate.GateSize.MEDIUM,
		FPVGate.GateSize.LARGE,
		FPVGate.GateSize.CHECKPOINT
	]
	var showcase_center_index: float = (
		float(gate_types.size() * gate_sizes.size() - 1) * 0.5
	)
	var gate_index: int = 0
	for gate_type: FPVGate.GateType in gate_types:
		for gate_size: FPVGate.GateSize in gate_sizes:
			var gate_scene: PackedScene = MEDIUM_GATE_SCENE
			match gate_size:
				FPVGate.GateSize.LARGE:
					gate_scene = LARGE_GATE_SCENE
				FPVGate.GateSize.CHECKPOINT:
					gate_scene = CHECKPOINT_GATE_SCENE
			var gate: FPVGate = gate_scene.instantiate() as FPVGate
			if gate == null:
				push_error("TestArena could not create a gate showcase gate.")
				return
			gate.name = "ShowcaseGate%02d" % (gate_index + 1)
			gate.gate_type = gate_type
			gate.gate_size = gate_size
			gate.position = Vector3(
				(float(gate_index) - showcase_center_index) * 50.0,
				0.0,
				-520.0
			)
			gate.rotation = Vector3.ZERO
			_test_environment_root.add_child(gate)
			gate.set_gate_active(true)
			gate_index += 1


func _create_test_moon_cluster() -> void:
	_create_test_zone_label(
		"PLANET / MOON FLIGHT ZONE",
		Vector3(-470.0, 95.0, -650.0),
		Color(0.72, 0.82, 1.0)
	)
	var moon_sizes: Array[float] = [0.45, 0.8, 1.2, 1.7, 2.4]
	var moon_positions: Array[Vector3] = [
		Vector3(-470.0, 0.0, -560.0),
		Vector3(-420.0, 24.0, -610.0),
		Vector3(-500.0, -32.0, -660.0),
		Vector3(-430.0, -12.0, -720.0),
		Vector3(-535.0, 42.0, -770.0)
	]
	var moon_material: StandardMaterial3D = StandardMaterial3D.new()
	moon_material.albedo_color = Color(0.58, 0.63, 0.72)
	moon_material.roughness = 0.88
	for moon_index: int in range(moon_sizes.size()):
		var moon: StaticBody3D = StaticBody3D.new()
		moon.name = "ManeuverMoon%02d" % (moon_index + 1)
		moon.position = moon_positions[moon_index]
		moon.scale = Vector3.ONE * moon_sizes[moon_index]
		moon.collision_layer = 1
		moon.collision_mask = 0

		var moon_mesh: SphereMesh = SphereMesh.new()
		moon_mesh.radius = 18.0
		moon_mesh.height = 36.0
		moon_mesh.radial_segments = 24
		moon_mesh.rings = 12
		var visual: MeshInstance3D = MeshInstance3D.new()
		visual.name = "MoonVisual"
		visual.mesh = moon_mesh
		visual.material_override = moon_material
		moon.add_child(visual)

		var collider: CollisionShape3D = CollisionShape3D.new()
		var sphere: SphereShape3D = SphereShape3D.new()
		sphere.radius = moon_mesh.radius
		collider.shape = sphere
		moon.add_child(collider)
		_test_environment_root.add_child(moon)


func _create_test_target_range() -> void:
	_create_test_zone_label(
		"SHIP TARGET RANGE (3x INTERCEPTOR • 3x STRIKER • 3x BASTION)",
		Vector3(680.0, 118.0, -830.0),
		Color(1.0, 0.44, 0.24)
	)
	var wing_centers: Array[Vector3] = [
		Vector3(560.0, 10.0, -780.0),
		Vector3(680.0, 0.0, -835.0),
		Vector3(805.0, -8.0, -790.0)
	]
	var wing_colors: Array[Color] = [
		Color(0.28, 0.92, 1.0),
		Color(1.0, 0.78, 0.26),
		Color(1.0, 0.42, 0.28)
	]
	var local_offsets: Array[Vector3] = [
		Vector3(-28.0, -8.0, 18.0),
		Vector3(28.0, 12.0, -16.0),
		Vector3(0.0, 26.0, -44.0)
	]
	var yaw_angles_deg: Array[float] = [20.0, -55.0, 90.0]

	for arch_idx: int in range(3):
		var archetype: ShipArchetype = SettingsManager.get_ship_archetype(arch_idx)
		var wing_origin: Vector3 = wing_centers[arch_idx]
		_create_test_zone_label(
			"3x %s (%d HP / %d SHD)" % [
				archetype.display_name.to_upper(),
				roundi(archetype.max_hull),
				roundi(archetype.max_shield)
			],
			wing_origin + Vector3(0.0, 56.0, 0.0),
			wing_colors[arch_idx]
		)

		for copy_idx: int in range(3):
			var dummy_ship: BaseShip = BASE_SHIP_SCENE.instantiate() as BaseShip
			if dummy_ship == null:
				continue
			dummy_ship.name = "PracticeShip_%s_%02d" % [archetype.display_name, copy_idx + 1]
			dummy_ship.is_practice_dummy = true
			dummy_ship.owner_peer_id = 0
			dummy_ship.selected_ship_index = arch_idx
			var spawn_pos: Vector3 = wing_origin + local_offsets[copy_idx]
			var rot_basis: Basis = Basis.from_euler(
				Vector3(0.0, deg_to_rad(yaw_angles_deg[copy_idx]), deg_to_rad(8.0 * float(copy_idx - 1)))
			)
			dummy_ship.transform = Transform3D(rot_basis, spawn_pos)
			if copy_idx == 2:
				dummy_ship.dummy_patrol_origin = spawn_pos
				dummy_ship.dummy_patrol_radius = 34.0
				dummy_ship.dummy_patrol_speed = 0.48 - 0.08 * float(arch_idx)
				dummy_ship.dummy_patrol_phase = float(arch_idx) * 2.1
			_test_environment_root.add_child(dummy_ship)
			dummy_ship.set_selected_ship_index(arch_idx)
			dummy_ship._spawn_transform = dummy_ship.global_transform

	_test_lock_turret = TargetDummy.new()
	_test_lock_turret.name = "MissileLockPracticeTurret"
	_test_lock_turret.position = TEST_LOCK_TURRET_POSITION
	_test_lock_turret.moves_slowly = false
	_test_lock_turret.simulates_lock = true
	_test_lock_turret.engagement_zone_radius = TEST_LOCK_ZONE_RADIUS
	_test_environment_root.add_child(_test_lock_turret)
	_apply_test_environment_live_rules()


func _apply_test_environment_live_rules() -> void:
	if not is_instance_valid(_test_lock_turret):
		return
	var turret_on: bool = SettingsManager.test_lock_turret_enabled
	_test_lock_turret.visible = turret_on
	_test_lock_turret.set_physics_process(turret_on)
	_test_lock_turret.set_process(turret_on)

func _create_test_zone_label(
	label_text: String,
	label_position: Vector3,
	label_color: Color
) -> void:
	var zone_label: Label3D = Label3D.new()
	zone_label.text = label_text
	zone_label.position = label_position
	zone_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	zone_label.font_size = 48
	zone_label.pixel_size = 0.025
	zone_label.outline_size = 8
	zone_label.modulate = label_color
	_test_environment_root.add_child(zone_label)


func _finish_race() -> void:
	if _local_player_finished:
		return
	_local_player_finished = true
	var local_peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var elapsed_seconds: float = float(Time.get_ticks_msec() - _race_start_msec) / 1000.0
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_submit_race_finish.rpc_id(1, local_peer_id, elapsed_seconds)
		# Local prediction of finish
		var flight_rig: PCRig = get_node_or_null("PCRig_%d" % local_peer_id) as PCRig
		if flight_rig != null:
			flight_rig.set_controls_paused(true)
		return
	_record_race_finish(local_peer_id, elapsed_seconds)


@rpc("any_peer", "call_remote", "reliable")
func _submit_race_finish(peer_id: int, elapsed_seconds: float) -> void:
	if not multiplayer.is_server() or not is_finite(elapsed_seconds) or elapsed_seconds < 0.0:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != peer_id:
		return
	_record_race_finish(peer_id, elapsed_seconds)


func _record_race_finish(peer_id: int, elapsed_seconds: float) -> void:
	if _race_finished_peers.has(peer_id):
		return
	_race_finished_peers.append(peer_id)
	var placement: int = _race_finished_peers.size()
	_race_finish_times[peer_id] = elapsed_seconds
	var result: Dictionary = {
		"peer_id": peer_id,
		"time": elapsed_seconds,
		"placement": placement
	}
	_race_standings.append(result)

	if multiplayer.has_multiplayer_peer():
		_sync_race_finish.rpc(peer_id, elapsed_seconds, placement)

		# Check if all participants finished
		var all_finished: bool = true
		for peer_id_value: Variant in _arena_ready_peer_ids.keys():
			var p_id: int = int(peer_id_value)
			if not _race_finished_peers.has(p_id):
				all_finished = false
				break
		if all_finished:
			_sync_race_complete.rpc(_race_standings)
	else:
		if flight_hud != null:
			flight_hud.show_race_finish_msg(placement)
		_show_race_standings(_race_standings)


@rpc("authority", "call_local", "reliable")
func _sync_race_finish(peer_id: int, elapsed_seconds: float, placement: int) -> void:
	var result: Dictionary = {
		"peer_id": peer_id,
		"time": elapsed_seconds,
		"placement": placement
	}
	# Add to standings if not already there
	var exists: bool = false
	for entry: Dictionary in _race_standings:
		if entry["peer_id"] == peer_id:
			exists = true
			break
	if not exists:
		_race_standings.append(result)
		_race_finished_peers.append(peer_id)
		_race_finish_times[peer_id] = elapsed_seconds

	var local_peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if peer_id == local_peer_id:
		_local_player_finished = true
		var rig: PCRig = get_node_or_null("PCRig_%d" % local_peer_id) as PCRig
		if rig != null:
			rig.set_controls_paused(true)
		if flight_hud != null:
			flight_hud.show_race_finish_msg(placement)


@rpc("authority", "call_local", "reliable")
func _sync_race_complete(final_standings: Array[Dictionary]) -> void:
	_race_standings = final_standings
	_show_race_standings(_race_standings)


func _show_race_standings(standings: Array[Dictionary]) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _race_standings_layer != null:
		_race_standings_layer.queue_free()
	_race_standings_layer = CanvasLayer.new()
	_race_standings_layer.name = "RaceStandingsOverlay"
	_race_standings_layer.layer = 110
	add_child(_race_standings_layer)

	var overlay_root: Control = Control.new()
	overlay_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_race_standings_layer.add_child(overlay_root)
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.005, 0.012, 0.035, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay_root.add_child(backdrop)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(560.0, 360.0)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -280.0
	panel.offset_top = -180.0
	panel.offset_right = 280.0
	panel.offset_bottom = 180.0
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.055, 0.105, 0.98)
	panel_style.border_color = Color(1.0, 0.72, 0.15, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 28.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_right = 28.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	overlay_root.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)
	var sorted_standings: Array[Dictionary] = standings.duplicate()
	sorted_standings.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return int(first.get("placement", 0)) < int(second.get("placement", 0))
	)
	var winner_text: String = "AWAITING FINISHER"
	if not sorted_standings.is_empty():
		var winner_peer_id: int = int(sorted_standings[0].get("peer_id", 0))
		winner_text = "%s WINS" % NetworkManager.get_player_name(winner_peer_id)
	var title: Label = Label.new()
	title.text = "RACE COMPLETE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.24))
	title.add_theme_font_size_override("font_size", 28)
	content.add_child(title)
	var winner_label: Label = Label.new()
	winner_label.text = winner_text
	winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	winner_label.add_theme_color_override("font_color", Color(0.85, 0.96, 1.0))
	winner_label.add_theme_font_size_override("font_size", 20)
	content.add_child(winner_label)

	var local_peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var placement: int = 0
	var elapsed_seconds: float = 0.0
	for result: Dictionary in sorted_standings:
		if int(result.get("peer_id", 0)) == local_peer_id:
			placement = int(result.get("placement", 0))
			elapsed_seconds = float(result.get("time", 0.0))
			break
	var player_count: int = maxi(1, _get_race_player_ids().size())
	var result_label: Label = Label.new()
	result_label.text = "PLACEMENT  %d / %d     |     TIME  %s" % [
		placement,
		player_count,
		_format_race_time(elapsed_seconds)
	]
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.add_theme_color_override("font_color", Color(0.55, 0.86, 0.97))
	content.add_child(result_label)
	var standings_label: Label = Label.new()
	standings_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	standings_label.add_theme_color_override("font_color", Color(0.78, 0.86, 0.94))
	var standings_text: String = ""
	for player_index: int in range(sorted_standings.size()):
		var finished_peer: int = int(sorted_standings[player_index].get("peer_id", 0))
		var finish_time: float = float(sorted_standings[player_index].get("time", 0.0))
		var finish_placement: int = int(sorted_standings[player_index].get(
			"placement",
			player_index + 1
		))
		standings_text += "%d. %s — %s\n" % [
			finish_placement,
			NetworkManager.get_player_name(finished_peer),
			_format_race_time(finish_time)
		]
	standings_label.text = standings_text.strip_edges()
	content.add_child(standings_label)

	var action_button: Button = Button.new()
	action_button.custom_minimum_size = Vector2(220.0, 44.0)
	var is_host: bool = not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
	action_button.text = "NEW RACE" if is_host else "MAIN MENU"
	action_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	action_button.pressed.connect(_on_race_overlay_action)
	content.add_child(action_button)
	action_button.grab_focus()


func _format_race_time(elapsed_seconds: float) -> String:
	var total_milliseconds: int = roundi(maxf(0.0, elapsed_seconds) * 1000.0)
	var minutes: int = floori(float(total_milliseconds) / 60000.0)
	var seconds: int = floori(float(total_milliseconds) / 1000.0) % 60
	var milliseconds: int = total_milliseconds % 1000
	return "%02d:%02d.%03d" % [minutes, seconds, milliseconds]


func _on_race_overlay_action() -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		NetworkManager.reset_all_scores()
		for pid_val: Variant in NetworkManager.player_ready_states.keys():
			NetworkManager.player_ready_states[int(pid_val)] = false
		if multiplayer.has_multiplayer_peer():
			NetworkManager._broadcast_ready_states.rpc(NetworkManager.player_ready_states)
			_restart_race.rpc()
		else:
			get_tree().reload_current_scene()
		return
	NetworkManager.disconnect_from_game()
	get_tree().change_scene_to_file("res://UI/MainMenu.tscn")


@rpc("authority", "call_local", "reliable")
func _restart_race() -> void:
	get_tree().reload_current_scene()


func _force_complete_race_on_timeout() -> void:
	if _match_completed:
		return
	_match_completed = true
	if multiplayer.has_multiplayer_peer():
		_sync_race_complete.rpc(_race_standings)
	else:
		_show_race_standings(_race_standings)


func _complete_deathmatch_authoritative(reason_text: String) -> void:
	if _match_completed:
		return
	_match_completed = true
	_dm_timer_active = false
	var standings: Array[Dictionary] = _build_deathmatch_standings()
	if multiplayer.has_multiplayer_peer():
		_sync_deathmatch_complete.rpc(standings, reason_text)
	else:
		_show_deathmatch_standings(standings, reason_text)


func _build_deathmatch_standings() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var peer_ids: Array[int] = _get_race_player_ids()
	for pid: int in peer_ids:
		var stats: Dictionary = NetworkManager.player_scores.get(pid, {}) as Dictionary
		list.append({
			"peer_id": pid,
			"kills": int(stats.get("kills", 0)),
			"deaths": int(stats.get("deaths", 0))
		})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["kills"]) != int(b["kills"]):
			return int(a["kills"]) > int(b["kills"])
		return int(a["deaths"]) < int(b["deaths"])
	)
	for i: int in range(list.size()):
		list[i]["placement"] = i + 1
	return list


@rpc("authority", "call_local", "reliable")
func _sync_deathmatch_complete(standings: Array[Dictionary], reason_text: String) -> void:
	_match_completed = true
	_dm_timer_active = false
	_show_deathmatch_standings(standings, reason_text)


func _show_deathmatch_standings(standings: Array[Dictionary], reason_text: String) -> void:
	_is_awaiting_respawn = false
	if is_instance_valid(_lobby_overlay):
		_lobby_overlay.visible = false
	if is_instance_valid(_flight_rig):
		_flight_rig.set_controls_paused(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if _race_standings_layer != null:
		_race_standings_layer.queue_free()
	_race_standings_layer = CanvasLayer.new()
	_race_standings_layer.name = "DeathmatchStandingsOverlay"
	_race_standings_layer.layer = 112
	add_child(_race_standings_layer)

	var overlay_root: Control = Control.new()
	overlay_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_race_standings_layer.add_child(overlay_root)

	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.006, 0.012, 0.032, 0.84)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay_root.add_child(backdrop)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(590.0, 390.0)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -295.0
	panel.offset_top = -195.0
	panel.offset_right = 295.0
	panel.offset_bottom = 195.0
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.024, 0.052, 0.102, 0.98)
	panel_style.border_color = Color(1.0, 0.44, 0.22, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 28.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_right = 28.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	overlay_root.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)

	var title: Label = Label.new()
	title.text = "DEATHMATCH COMPLETE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.52, 0.24))
	title.add_theme_font_size_override("font_size", 28)
	content.add_child(title)

	var reason_lbl: Label = Label.new()
	reason_lbl.text = reason_text
	reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reason_lbl.add_theme_color_override("font_color", Color(0.58, 0.84, 0.96))
	reason_lbl.add_theme_font_size_override("font_size", 13)
	content.add_child(reason_lbl)

	var winner_text: String = "NO CONTEST"
	if not standings.is_empty():
		var top_kills: int = int(standings[0].get("kills", 0))
		if standings.size() > 1 and int(standings[1].get("kills", 0)) == top_kills and int(standings[1].get("deaths", 0)) == int(standings[0].get("deaths", 0)):
			winner_text = "MATCH DRAW (%d KILLS)" % top_kills
		else:
			var win_pid: int = int(standings[0].get("peer_id", 1))
			winner_text = "%s VICTORIOUS (%d KILLS)" % [
				NetworkManager.get_player_name(win_pid).to_upper(),
				top_kills
			]

	var winner_lbl: Label = Label.new()
	winner_lbl.text = winner_text
	winner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	winner_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28))
	winner_lbl.add_theme_font_size_override("font_size", 20)
	content.add_child(winner_lbl)

	content.add_child(HSeparator.new())

	var table_lbl: Label = Label.new()
	table_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	table_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_lbl.add_theme_color_override("font_color", Color(0.84, 0.92, 0.98))
	var lines_text: String = ""
	for entry: Dictionary in standings:
		var pid: int = int(entry.get("peer_id", 1))
		lines_text += "%d. %s   —   KILLS: %d   |   DEATHS: %d\n" % [
			int(entry.get("placement", 1)),
			NetworkManager.get_player_name(pid),
			int(entry.get("kills", 0)),
			int(entry.get("deaths", 0))
		]
	table_lbl.text = lines_text.strip_edges()
	content.add_child(table_lbl)

	var action_button: Button = Button.new()
	action_button.custom_minimum_size = Vector2(220.0, 44.0)
	var is_host: bool = not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
	action_button.text = "NEW MATCH (LOBBY)" if is_host else "MAIN MENU"
	action_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	action_button.pressed.connect(_on_race_overlay_action)
	content.add_child(action_button)
	action_button.grab_focus()


func _fade_out_loading_overlay() -> void:
	if _loading_root == null:
		return
	if _progress_tween != null and _progress_tween.is_running():
		await _progress_tween.finished
	var fade_tween: Tween = create_tween()
	fade_tween.tween_property(_loading_root, "modulate:a", 0.0, 0.3)
	await fade_tween.finished
	_free_loading_overlay()
	if _flight_rig != null and not _is_in_lobby:
		_flight_rig.set_controls_paused(false)

func _dismiss_loading_overlay() -> void:
	if _progress_tween != null and _progress_tween.is_running():
		_progress_tween.kill()
	_free_loading_overlay()


func _free_loading_overlay() -> void:
	if _loading_layer == null:
		return
	var focused_control: Control = get_viewport().gui_get_focus_owner()
	if focused_control != null and _loading_layer.is_ancestor_of(focused_control):
		focused_control.release_focus()
	_loading_layer.visible = false
	if _loading_root != null:
		_loading_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading_layer.queue_free()
	_loading_layer = null
	_loading_root = null

func _is_solo_singleplayer_mode() -> bool:
	return active_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL or active_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI or SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL or SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI

func _build_solo_time_trial_course() -> void:
	var plan: Dictionary = TimeTrialCourseGenerator.generate_course_plan(ArenaGenerator.DM_BOUNDARY_SHELL_RADIUS, SettingsManager.solo_time_trial_checkpoints, match_seed, Vector3.ZERO, _arena_generator._moon_positions, _arena_generator._moon_radii)
	match_seed = int(plan.get("seed", match_seed))
	var root_c: Node3D = Node3D.new()
	root_c.name = "TimeTrialCourse"
	_generated_arena.add_child(root_c)
	checkpoint_gates.clear()
	spawn_transforms.clear()
	var raw_g: Variant = plan.get("gates", [])
	var entries: Array = []
	if raw_g is Array:
		entries = raw_g
	for i: int in range(entries.size()):
		var item: Dictionary = entries[i] as Dictionary
		var gp: Vector3 = item.get("position", Vector3.ZERO) as Vector3
		var gf: Vector3 = (item.get("forward", Vector3.FORWARD) as Vector3).normalized()
		if gf.length_squared() < 0.001:
			gf = Vector3.FORWARD
		var is_last: bool = (i == entries.size() - 1)
		var gate: FPVGate = (CHECKPOINT_GATE_SCENE if is_last else LARGE_GATE_SCENE).instantiate() as FPVGate
		gate.name = "TTGate_%02d" % (i + 1)
		gate.gate_type = FPVGate.GateType.PATH
		gate.gate_size = FPVGate.GateSize.CHECKPOINT if is_last else FPVGate.GateSize.LARGE
		root_c.add_child(gate)
		gate.global_transform = Transform3D(Basis.looking_at(gf, Vector3.FORWARD if absf(gf.dot(Vector3.UP)) > 0.98 else Vector3.UP), gp)
		var init_state: FPVGate.CheckpointPreviewState = FPVGate.CheckpointPreviewState.CURRENT_YELLOW if i == 0 else (FPVGate.CheckpointPreviewState.NEXT_WHITE if i == 1 else FPVGate.CheckpointPreviewState.INACTIVE)
		gate.set_checkpoint_preview_state(init_state)
		checkpoint_gates.append(gate)
	var fp: Vector3 = checkpoint_gates[0].global_position if not checkpoint_gates.is_empty() else Vector3(0.0, 20.0, -140.0)
	var ff: Vector3 = (-checkpoint_gates[0].global_transform.basis.z).normalized() if not checkpoint_gates.is_empty() else Vector3.FORWARD
	var sp: Vector3 = fp - ff * 115.0
	spawn_transforms.append(Transform3D(Basis.looking_at(ff, Vector3.FORWARD if absf(ff.dot(Vector3.UP)) > 0.98 else Vector3.UP), sp))
	var route_arr: Array = []
	for g_n: FPVGate in checkpoint_gates:
		route_arr.append(g_n)
	_player_routes[SERVER_PEER_ID] = route_arr

func _finish_solo_time_trial() -> void:
	if _local_player_finished:
		return
	_local_player_finished = true
	_match_completed = true
	var elapsed_ms: int = maxi(1, Time.get_ticks_msec() - _race_start_msec)
	var is_record: bool = SettingsManager.solo_time_trial_best_ms <= 0 or elapsed_ms < SettingsManager.solo_time_trial_best_ms
	if is_record:
		SettingsManager.solo_time_trial_best_ms = elapsed_ms
		SettingsManager.save_settings()
	var time_str: String = _format_race_time(float(elapsed_ms) / 1000.0)
	if is_record:
		time_str += "  (NEW RECORD!)"
	var summary_lines: String = "SEED: %d\nTIME: %s" % [match_seed, time_str]
	_show_solo_end_screen("TIME TRIAL COMPLETE", summary_lines)


func _spawn_solo_duel_ai_bot() -> void:
	if is_instance_valid(_ai_duel_rig):
		_ai_duel_rig.queue_free()
	if is_instance_valid(_ai_duel_bot_ship):
		_ai_duel_bot_ship.queue_free()
	var pool: Array[int] = SettingsManager.get_ai_default_ship_indices()
	var b_arch: int = pool[posmod(match_seed, pool.size())]
	NetworkManager.player_names[-1] = "AI BOT"
	var bot: BaseShip = BASE_SHIP_SCENE.instantiate() as BaseShip
	bot.name = "Ship_AI_1"
	bot.owner_peer_id = -1
	bot.set_multiplayer_authority(SERVER_PEER_ID)
	bot.selected_ship_index = b_arch
	ships_node.add_child(bot)
	bot.set_as_local_player(false)
	bot.set_selected_ship_index(b_arch)
	bot.set_race_respawn_destination(null, spawn_transforms)
	var p_pos: Vector3 = Vector3(0.0, 12.0, 240.0)
	var b_pos: Vector3 = Vector3(0.0, -12.0, -240.0)
	if is_instance_valid(local_ship):
		local_ship.global_transform = Transform3D(Basis.looking_at((b_pos - p_pos).normalized(), Vector3.UP), p_pos)
		local_ship._spawn_transform = local_ship.global_transform
	bot.global_transform = Transform3D(Basis.looking_at((p_pos - b_pos).normalized(), Vector3.UP), b_pos)
	bot._spawn_transform = bot.global_transform
	bot.ship_destroyed.connect(_on_ship_destroyed)
	_ai_duel_bot_ship = bot
	var ar: AIRig = AIRig.new()
	ar.name = "AIRig_Duel"
	ar.ship = bot
	ar.target_ship = local_ship
	ar.arena_radius = ArenaGenerator.DM_BOUNDARY_SHELL_RADIUS
	ar.difficulty = SettingsManager.solo_duel_ai_difficulty
	add_child(ar)
	_ai_duel_rig = ar

func _handle_solo_duel_ship_destroyed(victim: BaseShip) -> void:
	if _match_completed:
		return
	var cap: int = maxi(1, SettingsManager.solo_duel_ai_target_kills)
	if victim == _ai_duel_bot_ship:
		_solo_player_kills += 1
		if _solo_player_kills >= cap:
			_match_completed = true
			_show_solo_end_screen("VICTORY — AI DEFEATED", "SCORE: YOU %d : %d AI" % [_solo_player_kills, _solo_ai_kills])
			return
		victim._respawn_authoritative.call_deferred(SERVER_PEER_ID)
	elif victim == local_ship:
		_solo_ai_kills += 1
		if _solo_ai_kills >= cap:
			_match_completed = true
			_show_solo_end_screen("DEFEAT — AI VICTORIOUS", "SCORE: YOU %d : %d AI" % [_solo_player_kills, _solo_ai_kills])
			return
		victim._respawn_authoritative.call_deferred(-1)

func _show_solo_end_screen(hdr: String, sub: String) -> void:
	if is_instance_valid(_flight_rig):
		_flight_rig.set_controls_paused(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _race_standings_layer != null:
		_race_standings_layer.queue_free()
	_race_standings_layer = CanvasLayer.new()
	_race_standings_layer.name = "SoloEndScreenOverlay"
	_race_standings_layer.layer = 115
	add_child(_race_standings_layer)

	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.006, 0.014, 0.036, 0.82)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_race_standings_layer.add_child(backdrop)

	var cc: CenterContainer = CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_race_standings_layer.add_child(cc)

	var p: PanelContainer = PanelContainer.new()
	p.custom_minimum_size = Vector2(520.0, 260.0)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.022, 0.055, 0.108, 0.98)
	sb.border_color = Color(0.18, 0.86, 1.0, 0.94)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(26.0)
	p.add_theme_stylebox_override("panel", sb)
	cc.add_child(p)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	p.add_child(vb)

	var hdr_lbl: Label = Label.new()
	hdr_lbl.text = hdr
	hdr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr_lbl.add_theme_font_size_override("font_size", 26)
	hdr_lbl.add_theme_color_override("font_color", Color(0.28, 0.94, 1.0))
	vb.add_child(hdr_lbl)

	for line_txt: String in sub.split("\n", false):
		var info_lbl: Label = Label.new()
		info_lbl.text = line_txt
		info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info_lbl.add_theme_font_size_override("font_size", 19)
		var is_seed_line: bool = line_txt.begins_with("SEED:")
		info_lbl.add_theme_color_override(
			"font_color",
			Color(0.76, 0.90, 1.0) if is_seed_line else Color(1.0, 0.84, 0.24)
		)
		vb.add_child(info_lbl)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)

	var b1: Button = Button.new()
	b1.text = "PLAY AGAIN"
	b1.custom_minimum_size = Vector2(190.0, 44.0)
	b1.pressed.connect(func() -> void: get_tree().reload_current_scene())
	hb.add_child(b1)

	var b2: Button = Button.new()
	b2.text = "SINGLE PLAYER MENU"
	b2.custom_minimum_size = Vector2(210.0, 44.0)
	b2.pressed.connect(func() -> void:
		SettingsManager.reopen_single_player_menu = true
		_return_to_main_menu()
	)
	hb.add_child(b2)
	b1.grab_focus()
