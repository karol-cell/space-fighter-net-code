class_name NetworkManager
extends Node

## Manages ENetMultiplayerPeer networking (Listen Server on port 7777 for Radmin VPN / Hamachi).

signal player_connected(peer_id: int)
signal player_disconnected(peer_id: int)
signal server_connection_failed()
signal server_disconnected_from_host()

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 8

var multiplayer_peer: ENetMultiplayerPeer = null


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
	print("NetworkManager: Disconnected from game.")


func _on_peer_connected(id: int) -> void:
	print("NetworkManager: Peer connected: %d" % id)
	player_connected.emit(id)


func _on_peer_disconnected(id: int) -> void:
	print("NetworkManager: Peer disconnected: %d" % id)
	player_disconnected.emit(id)


func _on_connected_to_server() -> void:
	print("NetworkManager: Successfully connected to server.")


func _on_connection_failed() -> void:
	print("NetworkManager: Connection failed.")
	server_connection_failed.emit()
	disconnect_from_game()


func _on_server_disconnected() -> void:
	print("NetworkManager: Server disconnected.")
	server_disconnected_from_host.emit()
	disconnect_from_game()
