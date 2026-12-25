extends Node

## Manages dual multiplayer transports: Steam P2P (via SteamMultiplayerPeer) and local ENetListenServer.

signal player_connected(peer_id: int)
signal player_disconnected(peer_id: int)
signal connection_succeeded()
signal server_connection_failed()
signal server_disconnected_from_host()
signal scores_updated(scores: Dictionary)
signal ready_states_updated(states: Dictionary)
signal session_config_updated(config: Dictionary)

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 8

var multiplayer_peer: MultiplayerPeer = null
var player_scores: Dictionary = {}
var player_names: Dictionary = {}
var player_ship_selections: Dictionary = {}
var _peer_ship_indices: Dictionary[int, int] = {}
var player_ready_states: Dictionary[int, bool] = {}
var pending_ship_requests: Dictionary = {}
var active_arena_peers: Dictionary = {}
var active_session_config: Dictionary = {}


func _ready() -> void:
	active_session_config = SettingsManager.build_session_config_dict()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	if SteamManager:
		SteamManager.lobby_created_success.connect(_on_steam_lobby_created)
		SteamManager.lobby_joined_success.connect(_on_steam_lobby_joined)


func get_local_player_name() -> String:
	if SteamManager and SteamManager.is_steam_running and not SteamManager.steam_username.is_empty():
		return SteamManager.steam_username
	var pid: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	return "Pilot_" + str(pid)


func get_player_name(peer_id: int) -> String:
	if player_names.has(peer_id):
		return str(player_names[peer_id])
	return "Pilot_" + str(peer_id)


func get_peer_ship_index(peer_id: int) -> int:
	if _peer_ship_indices.has(peer_id):
		return SettingsManager.clamp_ship_index(_peer_ship_indices[peer_id])
	return SettingsManager.clamp_ship_index(
		int(player_ship_selections.get(peer_id, SettingsManager.selected_ship_index))
	)


func get_rpc_sender_peer_id() -> int:
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	return sender_id


func set_peer_ship_index(peer_id: int, ship_index: int) -> void:
	var clamped_index: int = SettingsManager.clamp_ship_index(ship_index)
	_peer_ship_indices[peer_id] = clamped_index
	player_ship_selections[peer_id] = clamped_index


# --- Local ENet Methods ---

func host_local_game(port: int = DEFAULT_PORT) -> Error:
	return host_game(port)


func join_local_game(ip: String = "127.0.0.1", port: int = DEFAULT_PORT) -> Error:
	return join_game(ip, port)


func host_game(port: int = DEFAULT_PORT) -> Error:
	disconnect_from_game()

	var enet_peer := ENetMultiplayerPeer.new()
	var err: Error = enet_peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		return err

	multiplayer_peer = enet_peer
	multiplayer.multiplayer_peer = multiplayer_peer
	player_scores[1] = { "kills": 0, "deaths": 0 }
	player_names[1] = get_local_player_name()
	set_peer_ship_index(1, SettingsManager.selected_ship_index)
	player_ready_states[1] = false
	active_session_config = SettingsManager.build_session_config_dict()
	print("NetworkManager: Local ENet server created on port %d" % port)
	return OK


func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	disconnect_from_game()

	var enet_peer := ENetMultiplayerPeer.new()
	var err: Error = enet_peer.create_client(ip, port)
	if err != OK:
		return err

	multiplayer_peer = enet_peer
	multiplayer.multiplayer_peer = multiplayer_peer
	print("NetworkManager: Joining local ENet server at %s:%d" % [ip, port])
	return OK


# --- Steam P2P Methods ---

func host_steam_lobby(max_players: int = MAX_CLIENTS) -> void:
	disconnect_from_game()
	if SteamManager:
		SteamManager.create_lobby(max_players)


func join_steam_lobby(lobby_id: int) -> void:
	disconnect_from_game()
	if SteamManager:
		SteamManager.join_lobby(lobby_id)


func _on_steam_lobby_created(lobby_id: int) -> void:
	var steam_peer := SteamMultiplayerPeer.new()
	var err: Error = steam_peer.create_host(0)
	if err != OK:
		print("NetworkManager: Failed to create Steam host peer (Error: %d)" % err)
		server_connection_failed.emit()
		return

	multiplayer_peer = steam_peer
	multiplayer.multiplayer_peer = multiplayer_peer
	player_scores[1] = { "kills": 0, "deaths": 0 }
	player_names[1] = get_local_player_name()
	set_peer_ship_index(1, SettingsManager.selected_ship_index)
	player_ready_states[1] = false
	active_session_config = SettingsManager.build_session_config_dict()
	print("NetworkManager: Steam P2P host created for lobby %d" % lobby_id)
	connection_succeeded.emit()


func _on_steam_lobby_joined(lobby_id: int, host_steam_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		# Host already initialized peer in _on_steam_lobby_created
		return

	var steam_peer := SteamMultiplayerPeer.new()
	var err: Error = steam_peer.create_client(host_steam_id, 0)
	if err != OK:
		print("NetworkManager: Failed to create Steam client peer to host %d (Error: %d)" % [host_steam_id, err])
		server_connection_failed.emit()
		return

	multiplayer_peer = steam_peer
	multiplayer.multiplayer_peer = multiplayer_peer
	print("NetworkManager: Steam P2P client peer connecting to host SteamID %d in lobby %d" % [host_steam_id, lobby_id])


# --- Common Networking & Scoreboard ---


func disconnect_from_game() -> void:
	if SteamManager and SteamManager.current_lobby_id != 0:
		SteamManager.leave_lobby()

	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null

	multiplayer_peer = null
	player_scores.clear()
	player_names.clear()
	player_ship_selections.clear()
	_peer_ship_indices.clear()
	player_ready_states.clear()
	pending_ship_requests.clear()
	active_arena_peers.clear()
	print("NetworkManager: Disconnected from game.")


func ensure_player_score_entry(peer_id: int) -> void:
	if peer_id <= 0:
		return
	if not player_scores.has(peer_id):
		player_scores[peer_id] = { "kills": 0, "deaths": 0 }


func reset_all_scores() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	for peer_id_value: Variant in player_scores.keys():
		player_scores[peer_id_value] = { "kills": 0, "deaths": 0 }
	var local_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	ensure_player_score_entry(local_id)
	if multiplayer.has_multiplayer_peer():
		for pid: int in multiplayer.get_peers():
			ensure_player_score_entry(pid)
		_broadcast_scores.rpc(player_scores)
	else:
		scores_updated.emit(player_scores)


func record_kill(killer_id: int, victim_id: int) -> void:
	if (multiplayer.has_multiplayer_peer() and not multiplayer.is_server()) or victim_id <= 0:
		return

	if killer_id > 0 and killer_id != victim_id:
		ensure_player_score_entry(killer_id)
		player_scores[killer_id]["kills"] = int(player_scores[killer_id].get("kills", 0)) + 1
	ensure_player_score_entry(victim_id)
	player_scores[victim_id]["deaths"] = int(player_scores[victim_id].get("deaths", 0)) + 1

	if multiplayer.has_multiplayer_peer():
		_broadcast_scores.rpc(player_scores)
	else:
		scores_updated.emit(player_scores)

	var current_scene: Node = get_tree().current_scene
	if current_scene != null and current_scene.has_method("notify_authoritative_score_changed"):
		current_scene.call("notify_authoritative_score_changed")


func record_death(victim_id: int) -> void:
	if (multiplayer.has_multiplayer_peer() and not multiplayer.is_server()) or victim_id <= 0:
		return

	ensure_player_score_entry(victim_id)
	player_scores[victim_id]["deaths"] = int(player_scores[victim_id].get("deaths", 0)) + 1

	if multiplayer.has_multiplayer_peer():
		_broadcast_scores.rpc(player_scores)
	else:
		scores_updated.emit(player_scores)


func apply_host_session_config(new_config: Dictionary) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	SettingsManager.apply_session_config_dict(new_config, true)
	active_session_config = SettingsManager.build_session_config_dict()
	for pid_val: Variant in player_ready_states.keys():
		player_ready_states[int(pid_val)] = false
	if multiplayer.has_multiplayer_peer():
		_broadcast_session_config.rpc(active_session_config)
		_broadcast_ready_states.rpc(player_ready_states)
	else:
		session_config_updated.emit(active_session_config)
		ready_states_updated.emit(player_ready_states)


@rpc("authority", "call_local", "reliable")
func _broadcast_session_config(config: Dictionary) -> void:
	active_session_config = config.duplicate(true)
	var is_host_or_solo: bool = not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
	SettingsManager.apply_session_config_dict(active_session_config, is_host_or_solo)
	session_config_updated.emit(active_session_config)


@rpc("any_peer", "call_local", "reliable")
func request_player_ship(ship_index: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = get_rpc_sender_peer_id()
	if sender_id <= 0:
		return
	set_peer_ship_index(sender_id, ship_index)
	pending_ship_requests[sender_id] = get_peer_ship_index(sender_id)
	fulfill_pending_ship_requests()


func fulfill_pending_ship_requests() -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	var current_scene: Node = get_tree().current_scene
	if (
		current_scene == null
		or not current_scene.is_node_ready()
		or not current_scene.has_method("handle_player_ship_request")
		or not current_scene.has_method("is_arena_setup_complete")
		or not bool(current_scene.call("is_arena_setup_complete"))
	):
		return
	for peer_id_value: Variant in pending_ship_requests.keys():
		var peer_id: int = int(peer_id_value)
		var ship_index: int = int(pending_ship_requests[peer_id])
		current_scene.call("handle_player_ship_request", peer_id, ship_index)
		pending_ship_requests.erase(peer_id)


func register_arena_peer(peer_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and peer_id > 0:
		active_arena_peers[peer_id] = true


func unregister_arena_peer(peer_id: int) -> void:
	active_arena_peers.erase(peer_id)


func send_ship_snapshot(
	peer_id: int,
	ship_owner_peer_id: int,
	ship_index: int,
	ship_transform: Transform3D,
	ship_velocity: Vector3,
	hull: float,
	shield: float,
	dead: bool
) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	print(
		"[SteamNet] Sending snapshot peer=%d ship=Ship_%d dead=%s"
		% [peer_id, ship_owner_peer_id, str(dead)]
	)
	_receive_ship_snapshot.rpc_id(
		peer_id,
		ship_owner_peer_id,
		ship_index,
		ship_transform,
		ship_velocity,
		hull,
		shield,
		dead
	)


func broadcast_ship_snapshot(ship: BaseShip) -> void:
	if ship == null or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	for peer_id_value: Variant in active_arena_peers.keys():
		var peer_id: int = int(peer_id_value)
		if peer_id == 1:
			continue
		send_ship_snapshot(
			peer_id,
			ship.owner_peer_id,
			ship.selected_ship_index,
			ship.global_transform,
			ship.velocity,
			ship.current_hull,
			ship.current_shield,
			ship.is_dead
		)


@rpc("authority", "call_local", "reliable")
func notify_peer_ship_destroyed(victim_peer_id: int) -> void:
	var local_peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if victim_peer_id != local_peer_id:
		return
	var current_scene: Node = get_tree().current_scene
	if current_scene != null and current_scene.has_method("handle_peer_ship_destroyed"):
		current_scene.call("handle_peer_ship_destroyed", victim_peer_id)


@rpc("authority", "call_remote", "reliable")
func notify_peer_ship_respawned(
	peer_id: int,
	ship_index: int,
	ship_transform: Transform3D,
	hull: float,
	shield: float
) -> void:
	var current_scene: Node = get_tree().current_scene
	if current_scene != null and current_scene.has_method("handle_peer_ship_respawned"):
		current_scene.call(
			"handle_peer_ship_respawned",
			peer_id,
			ship_index,
			ship_transform,
			hull,
			shield
		)


@rpc("authority", "call_remote", "reliable")
func _receive_ship_snapshot(
	ship_owner_peer_id: int,
	ship_index: int,
	ship_transform: Transform3D,
	ship_velocity: Vector3,
	hull: float,
	shield: float,
	dead: bool
) -> void:
	if multiplayer.is_server():
		return
	var current_scene: Node = get_tree().current_scene
	if current_scene != null and current_scene.has_method("apply_ship_snapshot"):
		print(
			"[SteamNet] Received snapshot ship=Ship_%d"
			% ship_owner_peer_id
		)
		current_scene.call(
			"apply_ship_snapshot",
			ship_owner_peer_id,
			ship_index,
			ship_transform,
			ship_velocity,
			hull,
			shield,
			dead
		)
	else:
		print("[SteamNet] Snapshot could not be applied: no active TestArena.")


@rpc("any_peer", "call_remote", "reliable")
func request_full_sync() -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 1 or not active_arena_peers.has(sender_id):
		print("[SteamNet] Ignoring full-sync request from inactive peer=%d" % sender_id)
		return
	var current_scene: Node = get_tree().current_scene
	if current_scene == null or not current_scene.has_method("send_full_sync_to_peer"):
		print("[SteamNet] Cannot send full sync: no active TestArena.")
		return
	current_scene.call("send_full_sync_to_peer", sender_id)


func remove_ship_replica(peer_id: int, owner_peer_id: int) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	print(
		"[SteamNet] Sending replica removal peer=%d ship=Ship_%d"
		% [peer_id, owner_peer_id]
	)
	_receive_ship_removal.rpc_id(peer_id, owner_peer_id)


@rpc("authority", "call_remote", "reliable")
func _receive_ship_removal(owner_peer_id: int) -> void:
	if multiplayer.is_server():
		return
	print("[SteamNet] Received replica removal ship=Ship_%d" % owner_peer_id)
	var current_scene: Node = get_tree().current_scene
	if current_scene != null and current_scene.has_method("remove_ship_replica"):
		current_scene.call("remove_ship_replica", owner_peer_id)


func replicate_ship_state(
	ship: BaseShip,
	ship_transform: Transform3D,
	ship_velocity: Vector3,
	hull: float,
	shield: float,
	dead: bool
) -> void:
	if (
		ship == null
		or ship.owner_peer_id <= 0
		or ship.get_parent() == null
		or ship.get_parent().name != "Ships"
	):
		return
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	for peer_id_value: Variant in active_arena_peers.keys():
		var peer_id: int = int(peer_id_value)
		if peer_id == 1:
			continue
		_receive_ship_state.rpc_id(
			peer_id,
			ship.owner_peer_id,
			ship_transform,
			ship_velocity,
			hull,
			shield,
			dead
		)


@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_ship_state(
	owner_peer_id: int,
	ship_transform: Transform3D,
	ship_velocity: Vector3,
	hull: float,
	shield: float,
	dead: bool
) -> void:
	if multiplayer.is_server():
		return
	var current_scene: Node = get_tree().current_scene
	if current_scene != null and current_scene.has_method("apply_ship_state"):
		current_scene.call(
			"apply_ship_state",
			owner_peer_id,
			ship_transform,
			ship_velocity,
			hull,
			shield,
			dead
		)
	else:
		print("[SteamNet] Ship state received without an active TestArena.")


@rpc("any_peer", "call_remote", "unreliable_ordered")
func submit_ship_input(
	owner_peer_id: int,
	throttle: float,
	strafe: Vector2,
	rotation: Vector3,
	boosting: bool,
	fire: bool
) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != owner_peer_id:
		return

	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		return
	var ship: BaseShip = current_scene.get_node_or_null(
		"Ships/Ship_%d" % owner_peer_id
	) as BaseShip
	if ship == null:
		ship = current_scene.find_child(
			"Ship_%d" % owner_peer_id,
			true,
			false
		) as BaseShip
	if ship == null or ship.owner_peer_id != owner_peer_id:
		return

	ship.throttle_input = clampf(throttle, -1.0, 1.0)
	ship.strafe_input = strafe.limit_length(1.0)
	ship.rotation_input = Vector3(
		clampf(rotation.x, -1.0, 1.0),
		clampf(rotation.y, -1.0, 1.0),
		clampf(rotation.z, -1.0, 1.0)
	)
	ship.is_boosting = boosting
	ship.fire_primary_input = fire


@rpc("any_peer", "call_remote", "reliable")
func submit_ship_weapon_mode(owner_peer_id: int, missile_mode: bool) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != owner_peer_id:
		return

	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		return
	var ship: BaseShip = current_scene.get_node_or_null(
		"Ships/Ship_%d" % owner_peer_id
	) as BaseShip
	if ship == null:
		ship = current_scene.find_child(
			"Ship_%d" % owner_peer_id,
			true,
			false
		) as BaseShip
	if ship == null or ship.owner_peer_id != owner_peer_id:
		return
	ship.set_missile_mode(missile_mode)


@rpc("any_peer", "call_local", "reliable")
func toggle_ready() -> void:
	var sender_id: int = get_rpc_sender_peer_id()

	var current_state: bool = bool(player_ready_states.get(sender_id, false))
	player_ready_states[sender_id] = not current_state

	if multiplayer.is_server():
		_broadcast_ready_states.rpc(player_ready_states)


@rpc("authority", "call_local", "reliable")
func _broadcast_ready_states(states: Dictionary[int, bool]) -> void:
	player_ready_states = states
	ready_states_updated.emit(player_ready_states)


@rpc("any_peer", "call_local", "reliable")
func _register_player_name(p_name: String) -> void:
	var sender_id: int = get_rpc_sender_peer_id()
	player_names[sender_id] = p_name
	if multiplayer.is_server():
		_broadcast_names.rpc(player_names)


@rpc("any_peer", "call_local", "reliable")
func _register_ship_selection(index: int) -> void:
	var sender_id: int = get_rpc_sender_peer_id()
	set_peer_ship_index(sender_id, index)

	if multiplayer.is_server():
		_broadcast_ship_selections.rpc(player_ship_selections)


@rpc("authority", "call_local", "reliable")
func _broadcast_ship_selections(selections: Dictionary) -> void:
	player_ship_selections = selections
	_peer_ship_indices.clear()
	for peer_id_value: Variant in selections.keys():
		var peer_id: int = int(peer_id_value)
		_peer_ship_indices[peer_id] = SettingsManager.clamp_ship_index(int(selections[peer_id_value]))
	ready_states_updated.emit(player_ready_states)


@rpc("authority", "call_local", "reliable")
func _broadcast_names(names: Dictionary) -> void:
	player_names = names
	scores_updated.emit(player_scores)


@rpc("authority", "call_local", "reliable")
func _broadcast_scores(scores: Dictionary) -> void:
	player_scores = scores
	scores_updated.emit(scores)


func _on_peer_connected(id: int) -> void:
	print("NetworkManager: Peer connected: %d" % id)
	if multiplayer.is_server():
		player_scores[id] = { "kills": 0, "deaths": 0 }
		player_ship_selections[id] = 0
		_peer_ship_indices[id] = 0
		player_ready_states[id] = false
		_broadcast_scores.rpc(player_scores)
		_broadcast_names.rpc(player_names)
		_broadcast_ready_states.rpc(player_ready_states)
		_broadcast_ship_selections.rpc(player_ship_selections)
		_broadcast_session_config.rpc_id(id, active_session_config)
	player_connected.emit(id)


func _on_peer_disconnected(id: int) -> void:
	print("NetworkManager: Peer disconnected: %d" % id)
	pending_ship_requests.erase(id)
	active_arena_peers.erase(id)
	_peer_ship_indices.erase(id)
	if multiplayer.is_server():
		if player_scores.has(id):
			player_scores.erase(id)
			_broadcast_scores.rpc(player_scores)
		if player_names.has(id):
			player_names.erase(id)
			_broadcast_names.rpc(player_names)
		if player_ship_selections.has(id):
			player_ship_selections.erase(id)
			_broadcast_ship_selections.rpc(player_ship_selections)
		if player_ready_states.has(id):
			player_ready_states.erase(id)
			_broadcast_ready_states.rpc(player_ready_states)
	player_disconnected.emit(id)


func _on_connected_to_server() -> void:
	print("NetworkManager: Successfully connected to server.")
	_register_player_name.rpc_id(1, get_local_player_name())
	_register_ship_selection.rpc_id(1, SettingsManager.clamp_ship_index(SettingsManager.selected_ship_index))
	connection_succeeded.emit()


func _on_connection_failed() -> void:
	print("NetworkManager: Connection failed.")
	server_connection_failed.emit()
	disconnect_from_game()


func _on_server_disconnected() -> void:
	print("NetworkManager: Server disconnected.")
	server_disconnected_from_host.emit()
	disconnect_from_game()
