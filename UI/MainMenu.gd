class_name MainMenu
extends Control

## Clean dark sci-fi main menu for hosting and joining ENet multiplayer sessions.

@onready var ip_input: LineEdit = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/IPInput
@onready var status_label: Label = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/StatusLabel
@onready var host_button: Button = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/HostButton
@onready var join_button: Button = $CenterContainer/PanelContainer/MarginContainer/VBoxContainer/JoinButton


func _ready() -> void:
	host_button.pressed.connect(_on_host_pressed)
	join_button.pressed.connect(_on_join_pressed)

	NetworkManager.server_connection_failed.connect(_on_connection_failed)
	NetworkManager.server_disconnected_from_host.connect(_on_server_disconnected)
	NetworkManager.player_connected.connect(_on_player_connected)


func _on_host_pressed() -> void:
	status_label.text = "Starting server on port 7777..."
	host_button.disabled = true
	join_button.disabled = true

	var err: Error = NetworkManager.host_game(7777)
	if err == OK:
		status_label.text = "Server hosted! Loading arena..."
		await get_tree().create_timer(0.4).timeout
		get_tree().change_scene_to_file("res://Scenes/TestArena.tscn")
	else:
		status_label.text = "Failed to host server (Error: %d)" % err
		host_button.disabled = false
		join_button.disabled = false


func _on_join_pressed() -> void:
	var ip: String = ip_input.text.strip_edges()
	if ip.is_empty():
		ip = "127.0.0.1"

	status_label.text = "Connecting to %s:7777..." % ip
	host_button.disabled = true
	join_button.disabled = true

	var err: Error = NetworkManager.join_game(ip, 7777)
	if err != OK:
		status_label.text = "Failed to create client (Error: %d)" % err
		host_button.disabled = false
		join_button.disabled = false
		return

	# Wait briefly for connection success signal
	await get_tree().create_timer(1.2).timeout
	if multiplayer.multiplayer_peer and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		status_label.text = "Connected! Loading arena..."
		await get_tree().create_timer(0.4).timeout
		get_tree().change_scene_to_file("res://Scenes/TestArena.tscn")
	else:
		# If connected asynchronously via signal
		pass


func _on_player_connected(id: int) -> void:
	if multiplayer.is_server():
		status_label.text = "Player %d joined." % id


func _on_connection_failed() -> void:
	status_label.text = "Connection failed. Check IP & port."
	host_button.disabled = false
	join_button.disabled = false


func _on_server_disconnected() -> void:
	status_label.text = "Disconnected from server."
	host_button.disabled = false
	join_button.disabled = false
