class_name NetworkManager
extends Node

## Manages ENetMultiplayerPeer networking (Listen Server on port 7777 for Radmin VPN / Hamachi).

signal player_connected(peer_id: int)
signal player_disconnected(peer_id: int)
signal connection_succeeded()
signal server_connection_failed()
signal server_disconnected_from_host()
signal scores_updated(scores: Dictionary)

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 8

var multiplayer_peer: ENetMultiplayerPeer = null
var player_scores: Dictionary = {}


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game(port: int = DEFAULT_PORT) -> Error:
	multiplayer_peer = ENetMultiplayerPeer.new()
	var err: Error = multiplayer_peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		return err

	multiplayer.multiplayer_peer = multiplayer_peer
	player_scores[1] = { "kills": 0, "deaths": 0 }
	print("NetworkManager: Server created on port %d" % port)
	return OK


func join_game(ip: String, port: int = DEFAULT_PORT) -> Error:
	multiplayer_peer = ENetMultiplayerPeer.new()
	var err: Error = multiplayer_peer.create_client(ip, port)
	if err != OK:
		return err

	multiplayer.multiplayer_peer = multiplayer_peer
	print("NetworkManager: Joining server at %s:%d" % [ip, port])
	return OK


func disconnect_from_game() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	player_scores.clear()
	print("NetworkManager: Disconnected from game.")


func record_kill(killer_id: int, victim_id: int) -> void:
	if not multiplayer.is_server():
		return

	if not player_scores.has(killer_id):
		player_scores[killer_id] = { "kills": 0, "deaths": 0 }
	if not player_scores.has(victim_id):
		player_scores[victim_id] = { "kills": 0, "deaths": 0 }

	player_scores[killer_id]["kills"] += 1
	player_scores[victim_id]["deaths"] += 1

	_broadcast_scores.rpc(player_scores)


func record_death(victim_id: int) -> void:
	if not multiplayer.is_server():
		return

	if not player_scores.has(victim_id):
		player_scores[victim_id] = { "kills": 0, "deaths": 0 }

	player_scores[victim_id]["deaths"] += 1
	_broadcast_scores.rpc(player_scores)


@rpc("authority", "call_local", "reliable")
func _broadcast_scores(scores: Dictionary) -> void:
	player_scores = scores
	scores_updated.emit(scores)


func _on_peer_connected(id: int) -> void:
	print("NetworkManager: Peer connected: %d" % id)
	if multiplayer.is_server():
		player_scores[id] = { "kills": 0, "deaths": 0 }
		_broadcast_scores.rpc(player_scores)
	player_connected.emit(id)


func _on_peer_disconnected(id: int) -> void:
	print("NetworkManager: Peer disconnected: %d" % id)
	if multiplayer.is_server() and player_scores.has(id):
		player_scores.erase(id)
		_broadcast_scores.rpc(player_scores)
	player_disconnected.emit(id)


func _on_connected_to_server() -> void:
	print("NetworkManager: Successfully connected to server.")
	connection_succeeded.emit()


func _on_connection_failed() -> void:
	print("NetworkManager: Connection failed.")
	server_connection_failed.emit()
	disconnect_from_game()


func _on_server_disconnected() -> void:
	print("NetworkManager: Server disconnected.")
	server_disconnected_from_host.emit()
	disconnect_from_game()
