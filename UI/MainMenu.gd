class_name MainMenu
extends Control

## Dark sci-fi main menu supporting both Steam P2P and local ENet networking.

@onready var ip_input: LineEdit = %IPInput
@onready var status_label: Label = %StatusLabel
@onready var host_local_button: Button = %HostLocalButton
@onready var join_local_button: Button = %JoinLocalButton

@onready var steam_container: VBoxContainer = %SteamContainer
@onready var steam_status_label: Label = %SteamStatusLabel
@onready var host_steam_button: Button = %HostSteamButton
@onready var refresh_steam_button: Button = %RefreshSteamButton
@onready var lobby_list: ItemList = %LobbyList
@onready var join_selected_button: Button = %JoinSelectedButton
@onready var invite_button: Button = %InviteButton


func _ready() -> void:
	host_local_button.pressed.connect(_on_host_local_pressed)
	join_local_button.pressed.connect(_on_join_local_pressed)

	host_steam_button.pressed.connect(_on_host_steam_pressed)
	refresh_steam_button.pressed.connect(_on_refresh_steam_pressed)
	join_selected_button.pressed.connect(_on_join_selected_pressed)
	invite_button.pressed.connect(_on_invite_pressed)

	NetworkManager.connection_succeeded.connect(_on_connection_succeeded)
	NetworkManager.server_connection_failed.connect(_on_connection_failed)
	NetworkManager.server_disconnected_from_host.connect(_on_server_disconnected)
	NetworkManager.player_connected.connect(_on_player_connected)

	if SteamManager:
		SteamManager.lobby_list_updated.connect(_on_steam_lobby_list_updated)
		SteamManager.lobby_invite_accepted.connect(_on_steam_lobby_invite_accepted)
		_update_steam_ui()


func _update_steam_ui() -> void:
	if SteamManager and SteamManager.is_steam_running:
		steam_status_label.text = "Steam: %s (%d)" % [SteamManager.steam_username, SteamManager.steam_id]
		steam_container.visible = true
	else:
		steam_status_label.text = "Steam: Offline"
		steam_container.visible = false


func _on_host_local_pressed() -> void:
	_clear_status()
	status_label.text = "Starting local server..."
	var err: Error = NetworkManager.host_local_game(7777)
	if err == OK:
		_load_arena()
	else:
		status_label.text = "Failed to host (Error: %d)" % err


func _on_join_local_pressed() -> void:
	_clear_status()
	var ip: String = ip_input.text.strip_edges()
	if ip.is_empty(): ip = "127.0.0.1"
	status_label.text = "Connecting to %s..." % ip
	var err: Error = NetworkManager.join_local_game(ip, 7777)
	if err != OK:
		status_label.text = "Failed to join (Error: %d)" % err


func _on_host_steam_pressed() -> void:
	_clear_status()
	steam_status_label.text = "Creating Steam lobby..."
	NetworkManager.host_steam_lobby(8)


func _on_refresh_steam_pressed() -> void:
	SteamManager.request_lobby_list()
	steam_status_label.text = "Refreshing lobbies..."


func _on_join_selected_pressed() -> void:
	var selected: PackedInt32Array = lobby_list.get_selected_items()
	if selected.is_empty(): return

	var lobby_id: int = lobby_list.get_item_metadata(selected[0])
	_clear_status()
	steam_status_label.text = "Joining Steam lobby..."
	NetworkManager.join_steam_lobby(lobby_id)


func _on_invite_pressed() -> void:
	SteamManager.activate_invite_dialog()


func _on_steam_lobby_list_updated(lobbies: Array[Dictionary]) -> void:
	lobby_list.clear()
	for lobby in lobbies:
		var idx: int = lobby_list.add_item("%s (%d/%d)" % [lobby.name, lobby.num_members, lobby.max_members])
		lobby_list.set_item_metadata(idx, lobby.lobby_id)
	steam_status_label.text = "Found %d lobbies." % lobbies.size()


func _on_steam_lobby_invite_accepted(lobby_id: int) -> void:
	_clear_status()
	steam_status_label.text = "Joining invite..."
	NetworkManager.join_steam_lobby(lobby_id)


func _clear_status() -> void:
	status_label.text = ""
	host_local_button.disabled = true
	join_local_button.disabled = true
	host_steam_button.disabled = true


func _load_arena() -> void:
	status_label.text = "Loading arena..."
	await get_tree().create_timer(0.4).timeout
	get_tree().change_scene_to_file("res://Scenes/TestArena.tscn")


func _on_connection_succeeded() -> void:
	_load_arena()


func _on_player_connected(id: int) -> void:
	if multiplayer.is_server():
		status_label.text = "Player %d connected." % id


func _on_connection_failed() -> void:
	status_label.text = "Connection failed."
	_reset_buttons()


func _on_server_disconnected() -> void:
	status_label.text = "Server disconnected."
	_reset_buttons()


func _reset_buttons() -> void:
	host_local_button.disabled = false
	join_local_button.disabled = false
	host_steam_button.disabled = false
