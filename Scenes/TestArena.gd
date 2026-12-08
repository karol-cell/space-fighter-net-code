class_name TestArena
extends Node3D

const RACE_CHECKPOINT_COUNT: int = 6
const TEST_LOCK_ZONE_RADIUS: float = 120.0
const TEST_LOCK_TURRET_POSITION: Vector3 = Vector3(700.0, 0.0, -850.0)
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
var _race_finished: bool = false
var _race_gameplay_ready: bool = false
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
	_create_loading_overlay()
	_flight_rig = get_node_or_null("PCRig") as PCRig
	if _flight_rig != null:
		_flight_rig.set_controls_paused(true)
	if (
		NetworkManager
		and not NetworkManager.player_disconnected.is_connected(_on_player_disconnected)
	):
		NetworkManager.player_disconnected.connect(_on_player_disconnected)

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


func _clear_static_placeholders() -> void:
	var reference_objects: Node = get_node_or_null("ReferenceObjects")
	if reference_objects != null:
		remove_child(reference_objects)
		reference_objects.free()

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


func _initialize_arena(seed_value: int, game_mode_value: int) -> void:
	if (
		game_mode_value != SettingsManager.GameMode.TEST_ENVIRONMENT
		and game_mode_value != SettingsManager.GameMode.RACE
	):
		push_error("TestArena received an unsupported game mode.")
		return

	if _arena_generation_started or _arena_generated:
		if match_seed != seed_value or active_game_mode != game_mode_value:
			push_error("TestArena received conflicting match configuration.")
		return

	_arena_generation_started = true
	match_seed = seed_value
	active_game_mode = game_mode_value
	match active_game_mode:
		SettingsManager.GameMode.TEST_ENVIRONMENT:
			SettingsManager.selected_game_mode = SettingsManager.GameMode.TEST_ENVIRONMENT
			_setup_test_environment()
			_arena_generated = true
			_finish_arena_setup()
			_dismiss_loading_overlay()
			if _flight_rig != null:
				_flight_rig.set_controls_paused(false)
			return
		SettingsManager.GameMode.RACE:
			SettingsManager.selected_game_mode = SettingsManager.GameMode.RACE

	_configure_celestial_lighting()
	_clear_static_placeholders()
	_generated_arena = Node3D.new()
	_generated_arena.name = "GeneratedArena"
	add_child(_generated_arena)

	_set_loading_progress(5.0, "Preparing 1.4 km spherical arena...")
	_loading_seed_label.text = "SECTOR SEED: %d" % match_seed
	_arena_generator = ArenaGenerator.new()
	_arena_generator.progress_updated.connect(_on_arena_generation_progress)
	var generation_succeeded: bool = await _arena_generator.generate_arena(
		match_seed,
		_generated_arena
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
		RACE_CHECKPOINT_COUNT
	)
	if _player_routes.is_empty():
		push_error("TestArena could not assign equal-distance race routes.")
		return

	_arena_generated = true
	_finish_arena_setup()
	_position_local_ship()
	await _fade_out_loading_overlay()
	_try_initialize_local_gameplay()


func _on_arena_generation_progress(percent: float, status_text: String) -> void:
	_set_loading_progress(percent, status_text)


@rpc("any_peer", "call_remote", "reliable")
func _request_match_configuration() -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	_receive_match_configuration.rpc_id(sender_id, active_game_mode, match_seed)


@rpc("authority", "call_remote", "reliable")
func _receive_match_configuration(game_mode_value: int, seed_value: int) -> void:
	if _seed_request_timer != null:
		_seed_request_timer.stop()
	await _initialize_arena(seed_value, game_mode_value)


func _request_match_seed_from_server() -> void:
	if not multiplayer.has_multiplayer_peer():
		_seed_request_timer.stop()
		return
	_request_match_configuration.rpc_id(1)


func _process(delta: float) -> void:
	if (
		not _arena_setup_complete
		or not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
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


func _finish_arena_setup() -> void:
	if _arena_setup_complete:
		return
	_arena_setup_complete = true
	print("[SteamNet] TestArena setup complete; applying %d queued snapshots." % _pending_ship_snapshots.size())
	for snapshot_apply: Callable in _pending_ship_snapshots:
		snapshot_apply.call()
	_pending_ship_snapshots.clear()

	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			_arena_ready_peer_ids[SERVER_PEER_ID] = true
			NetworkManager.register_arena_peer(SERVER_PEER_ID)
			_spawn_ship(SERVER_PEER_ID)
			NetworkManager.call_deferred("fulfill_pending_ship_requests")
		else:
			_request_local_ship_sync()
	else:
		_spawn_ship(SERVER_PEER_ID)
	call_deferred("_bind_local_ship_when_ready")


func is_arena_setup_complete() -> bool:
	return _arena_setup_complete


func _request_local_ship_sync() -> void:
	if (
		not _arena_setup_complete
		or not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
	):
		return
	NetworkManager.request_player_ship.rpc_id(
		1,
		clampi(SettingsManager.selected_ship_index, 0, 2)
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
	if not multiplayer.is_server() or peer_id <= 1 or not _arena_setup_complete:
		return
	print("[SteamNet] Arena-ready handshake accepted from peer=%d." % peer_id)
	if _find_ship(1) == null:
		_spawn_ship(1)
	var ship_index: int = clampi(requested_ship_index, 0, 2)
	NetworkManager.player_ship_selections[peer_id] = ship_index
	var requested_ship: BaseShip = _find_ship(peer_id)
	if requested_ship == null:
		_spawn_ship(peer_id, ship_index)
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

func _spawn_ship(peer_id: int, requested_ship_index: int = -1) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var existing_ship: BaseShip = _find_ship(peer_id)
	if existing_ship != null:
		_set_ship_locality(existing_ship)
		if requested_ship_index >= 0:
			existing_ship.set_selected_ship_index(requested_ship_index)
		_position_ship_for_race(existing_ship)
		_announce_ship_to_active_peers(existing_ship)
		return
	var ship_index: int = int(NetworkManager.player_ship_selections.get(peer_id, SettingsManager.selected_ship_index))
	if requested_ship_index >= 0:
		ship_index = requested_ship_index
	var new_ship: BaseShip = _instantiate_ship(peer_id, clampi(ship_index, 0, 2))
	ships_node.add_child(new_ship)
	_set_ship_locality(new_ship)
	_position_ship_for_race(new_ship)
	if peer_id == 1:
		call_deferred("_try_bind_local_ship", 1)
	if multiplayer.has_multiplayer_peer():
		_announce_ship_to_active_peers(new_ship)
	else:
		call_deferred("_try_bind_local_ship", 1)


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
	if multiplayer.has_multiplayer_peer():
		var spawn_position: Vector3 = _get_spawn_position(peer_id)
		ship.transform = Transform3D(
			Basis.looking_at(-spawn_position, Vector3.UP),
			spawn_position
		)
	else:
		ship.transform = Transform3D.IDENTITY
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
	if not _arena_setup_complete:
		print("[SteamNet] Queued early snapshot ship=Ship_%d until arena setup completes." % peer_id)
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
	ship.apply_replicated_state(ship_transform, ship_velocity, hull, shield, dead)
	print("[SteamNet] Applied snapshot ship=Ship_%d dead=%s." % [peer_id, str(dead)])
	_full_sync_request_pending = false
	if peer_id == multiplayer.get_unique_id():
		_local_ship_received = true
		call_deferred("_try_bind_local_ship", peer_id)
	if peer_id == 1:
		_host_ship_received = true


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
	_spawned_rig_peer_id = peer_id

	ship.set_as_local_player(true)
	flight_hud.set_target_ship(ship)
	pause_overlay.flight_rig = rig
	local_ship = ship
	_try_initialize_local_gameplay()
	return true


func _try_initialize_local_gameplay() -> void:
	if not _arena_generated or not is_instance_valid(local_ship):
		return
	if active_game_mode == SettingsManager.GameMode.RACE:
		_position_local_ship()
		_initialize_race_gameplay()
	elif _flight_rig != null:
		_flight_rig.set_controls_paused(false)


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
	directional_light.light_energy = 3.0
	directional_light.light_color = Color(1.0, 0.96, 0.9)
	directional_light.shadow_enabled = true
	directional_light.directional_shadow_max_distance = 2500.0
	directional_light.look_at(Vector3.ZERO, Vector3.UP)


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
		active_game_mode != SettingsManager.GameMode.RACE
		or spawn_transforms.is_empty()
		or ship.owner_peer_id <= 0
	):
		return
	var spawn_slot: int = _get_spawn_slot(ship.owner_peer_id)
	var spawn_index: int = posmod(spawn_slot, spawn_transforms.size())
	var spawn_transform: Transform3D = spawn_transforms[spawn_index]
	var route_value: Array = _player_routes.get(ship.owner_peer_id, [])
	var first_gate: FPVGate = route_value[0] as FPVGate if not route_value.is_empty() else null
	var direction: Vector3 = (
		first_gate.global_position - spawn_transform.origin
		if is_instance_valid(first_gate)
		else -spawn_transform.basis.z
	)
	var up_direction: Vector3 = (
		Vector3.FORWARD
		if absf(direction.normalized().dot(Vector3.UP)) > 0.98
		else Vector3.UP
	)
	ship.global_transform = Transform3D(
		Basis.looking_at(direction, up_direction),
		spawn_transform.origin
	)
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


func _initialize_race_gameplay() -> void:
	if _race_gameplay_ready:
		return
	var hud: FlightHUD = get_node_or_null("FlightHUD") as FlightHUD
	if not is_instance_valid(local_ship) or hud == null or _local_route.is_empty():
		push_error("TestArena requires a local ship, assigned route, and FlightHUD for race gameplay.")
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
		if gate.gate_type == FPVGate.GateType.PATH:
			gate.gate_passed.connect(_on_gate_passed)

	_local_route_index = 0
	_race_start_msec = Time.get_ticks_msec()
	_race_finished = false
	_set_current_race_target()
	_race_gameplay_ready = true
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			for peer_id: int in _pending_powerup_state_peers:
				_send_powerup_gate_states(peer_id)
			_pending_powerup_state_peers.clear()
		else:
			_request_powerup_gate_states.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_powerup_gate_states() -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	if not _race_gameplay_ready:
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
			for checkpoint: FPVGate in checkpoint_gates:
				if is_instance_valid(checkpoint):
					checkpoint.set_gate_active(checkpoint == target_gate)
			if is_instance_valid(local_ship):
				local_ship.set_race_respawn_destination(target_gate, spawn_transforms)
			hud.set_race_target(
				target_gate.global_position,
				"CHECKPOINT %d / %d" % [_local_route_index + 1, RACE_CHECKPOINT_COUNT],
				"NEXT TARGET"
			)
			return

	for checkpoint: FPVGate in checkpoint_gates:
		if is_instance_valid(checkpoint):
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
	if ship != local_ship or not _is_local_ship_owner(ship) or _race_finished:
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
	_set_current_race_target()


func _physics_process(_delta: float) -> void:
	if (
		active_game_mode != SettingsManager.GameMode.RACE
		or not _race_gameplay_ready
		or _race_finished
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
		is_instance_valid(local_ship)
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
		"TARGET PRACTICE",
		TEST_LOCK_TURRET_POSITION + Vector3(0.0, 160.0, 0.0),
		Color(1.0, 0.38, 0.22)
	)
	var target_positions: Array[Vector3] = [
		Vector3(650.0, 0.0, -850.0),
		Vector3(680.0, 25.0, -820.0),
		Vector3(740.0, -18.0, -880.0),
		TEST_LOCK_TURRET_POSITION
	]
	for target_index: int in range(target_positions.size()):
		var target_dummy: TargetDummy = TargetDummy.new()
		target_dummy.name = "TargetDummy%02d" % (target_index + 1)
		target_dummy.position = target_positions[target_index]
		target_dummy.moves_slowly = target_index == 1 or target_index == 2
		target_dummy.simulates_lock = target_index == target_positions.size() - 1
		if target_dummy.simulates_lock:
			target_dummy.engagement_zone_radius = TEST_LOCK_ZONE_RADIUS
		_test_environment_root.add_child(target_dummy)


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
	if _race_finished:
		return
	_race_finished = true
	var local_peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var elapsed_seconds: float = float(Time.get_ticks_msec() - _race_start_msec) / 1000.0
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_submit_race_finish.rpc_id(1, local_peer_id, elapsed_seconds)
		_race_finish_times[local_peer_id] = elapsed_seconds
		var flight_rig: PCRig = get_node_or_null("PCRig") as PCRig
		if flight_rig != null:
			flight_rig.set_controls_paused(true)
		_show_race_standings(_race_finish_times)
		return
	_record_race_finish(local_peer_id, elapsed_seconds)


@rpc("any_peer", "call_remote", "reliable")
func _submit_race_finish(peer_id: int, elapsed_seconds: float) -> void:
	if not multiplayer.is_server() or not is_finite(elapsed_seconds) or elapsed_seconds < 0.0:
		return
	if multiplayer.get_remote_sender_id() != peer_id:
		return
	_record_race_finish(peer_id, elapsed_seconds)


func _record_race_finish(peer_id: int, elapsed_seconds: float) -> void:
	if _race_finish_times.has(peer_id):
		return
	_race_finish_times[peer_id] = elapsed_seconds
	if multiplayer.has_multiplayer_peer():
		_sync_race_finish_times.rpc(_race_finish_times)
	else:
		_show_race_standings(_race_finish_times)


@rpc("authority", "call_local", "reliable")
func _sync_race_finish_times(finish_times: Dictionary[int, float]) -> void:
	_race_finish_times.clear()
	for peer_key: Variant in finish_times:
		if peer_key is int:
			_race_finish_times[peer_key] = float(finish_times[peer_key])
	var local_peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if _race_finish_times.has(local_peer_id):
		var flight_rig: PCRig = get_node_or_null("PCRig") as PCRig
		if flight_rig != null:
			flight_rig.set_controls_paused(true)
		_show_race_standings(_race_finish_times)


func _show_race_standings(finish_times: Dictionary[int, float]) -> void:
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
	var sorted_players: Array[int] = []
	for peer_id: int in finish_times:
		sorted_players.append(peer_id)
	sorted_players.sort_custom(func(first_peer: int, second_peer: int) -> bool:
		return finish_times[first_peer] < finish_times[second_peer]
	)
	var winner_text: String = "AWAITING FINISHER"
	if not sorted_players.is_empty():
		winner_text = "%s WINS" % NetworkManager.get_player_name(sorted_players[0])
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
	var placement: int = sorted_players.find(local_peer_id) + 1
	var elapsed_seconds: float = finish_times.get(local_peer_id, 0.0)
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
	for player_index: int in range(sorted_players.size()):
		var finished_peer: int = sorted_players[player_index]
		standings_text += "%d. %s — %s\n" % [
			player_index + 1,
			NetworkManager.get_player_name(finished_peer),
			_format_race_time(finish_times[finished_peer])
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
		if multiplayer.has_multiplayer_peer():
			_restart_race.rpc()
		else:
			get_tree().reload_current_scene()
		return
	NetworkManager.disconnect_from_game()
	get_tree().change_scene_to_file("res://UI/MainMenu.tscn")


@rpc("authority", "call_local", "reliable")
func _restart_race() -> void:
	get_tree().reload_current_scene()


func _fade_out_loading_overlay() -> void:
	if _loading_root == null:
		return
	if _progress_tween != null and _progress_tween.is_running():
		await _progress_tween.finished
	var fade_tween: Tween = create_tween()
	fade_tween.tween_property(_loading_root, "modulate:a", 0.0, 0.3)
	await fade_tween.finished
	_free_loading_overlay()
	if _flight_rig != null:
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
