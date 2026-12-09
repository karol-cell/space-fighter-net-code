extends Node

## Manages Steamworks initialization, callbacks, and lobby management via GodotSteam GDExtension.

signal lobby_created_success(lobby_id: int)
signal lobby_joined_success(lobby_id: int, host_steam_id: int)
signal lobby_list_updated(lobbies: Array[Dictionary])
signal lobby_invite_accepted(lobby_id: int)

const GAME_LOBBY_KEY: String = "game_id"
const GAME_LOBBY_VALUE: String = "SpaceFighter_NetCode_v1"

var is_steam_running: bool = false
var steam_id: int = 0
var steam_username: String = ""
var current_lobby_id: int = 0


func _ready() -> void:
	_initialize_steam()


func _initialize_steam() -> void:
	if not Engine.has_singleton("Steam"):
		print("SteamManager: Steam GDExtension singleton not found. Running offline/local mode.")
		is_steam_running = false
		return

	# steamInitEx(app_id: int = 480, check_offline: bool = true)
	var init_dict: Dictionary = Steam.steamInitEx(480, true)
	print("SteamManager: steamInitEx response: ", init_dict)

	# Status 0 (STEAM_API_INIT_RESULT_OK) means success
	var status: int = init_dict.get("status", -1)
	if status == 0:
		Steam.initRelayNetworkAccess()
		is_steam_running = true
		steam_id = Steam.getSteamID()
		steam_username = Steam.getPersonaName()
		print("SteamManager: Initialized successfully for user '%s' (SteamID: %d)" % [steam_username, steam_id])

		_connect_signals()
	else:
		is_steam_running = false
		print("SteamManager: Failed to initialize Steam (Status: %d, Message: %s)" % [status, init_dict.get("verbal", "")])


func _connect_signals() -> void:
	if not is_steam_running:
		return

	if Steam.has_signal("lobby_created"):
		Steam.lobby_created.connect(_on_lobby_created)
	if Steam.has_signal("lobby_joined"):
		Steam.lobby_joined.connect(_on_lobby_joined)
	if Steam.has_signal("lobby_match_list"):
		Steam.lobby_match_list.connect(_on_lobby_match_list)
	if Steam.has_signal("join_requested"):
		Steam.join_requested.connect(_on_join_requested)


func _process(_delta: float) -> void:
	if is_steam_running:
		Steam.run_callbacks()


func create_lobby(max_players: int = 8) -> void:
	if not is_steam_running:
		print("SteamManager: Steam not running, cannot create lobby.")
		return

	# LOBBY_TYPE_PUBLIC = 2
	print("SteamManager: Creating public lobby...")
	Steam.createLobby(Steam.LOBBY_TYPE_PUBLIC, max_players)


func join_lobby(lobby_id: int) -> void:
	if not is_steam_running:
		print("SteamManager: Steam not running, cannot join lobby.")
		return

	print("SteamManager: Joining lobby %d..." % lobby_id)
	Steam.joinLobby(lobby_id)


func request_lobby_list() -> void:
	if not is_steam_running:
		print("SteamManager: Steam not running, cannot request lobby list.")
		return

	print("SteamManager: Requesting lobby list...")
	# Filter strictly to lobbies created by this game (avoids unrelated AppID 480 lobbies)
	Steam.addRequestLobbyListStringFilter(GAME_LOBBY_KEY, GAME_LOBBY_VALUE, Steam.LOBBY_COMPARISON_EQUAL)
	Steam.addRequestLobbyListDistanceFilter(Steam.LOBBY_DISTANCE_FILTER_WORLDWIDE)
	Steam.requestLobbyList()


func leave_lobby() -> void:
	if not is_steam_running or current_lobby_id == 0:
		return

	print("SteamManager: Leaving lobby %d" % current_lobby_id)
	Steam.leaveLobby(current_lobby_id)
	current_lobby_id = 0


func activate_invite_dialog() -> void:
	if not is_steam_running or current_lobby_id == 0:
		print("SteamManager: Cannot activate invite dialog without active lobby.")
		return

	Steam.activateGameOverlayInviteDialog(current_lobby_id)


func _on_lobby_created(connect_result: int, lobby_id: int) -> void:
	if connect_result == 1: # 1 == RESULT_OK
		current_lobby_id = lobby_id
		print("SteamManager: Lobby created successfully! ID: %d" % lobby_id)
		# Set lobby metadata
		Steam.setLobbyData(lobby_id, GAME_LOBBY_KEY, GAME_LOBBY_VALUE)
		Steam.setLobbyData(lobby_id, "name", "%s's Lobby" % steam_username)
		Steam.setLobbyData(lobby_id, "mode", "Deathmatch")
		lobby_created_success.emit(lobby_id)
	else:
		print("SteamManager: Failed to create lobby (Result: %d)" % connect_result)


func _on_lobby_joined(lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	# response == 1 (CHAT_ROOM_ENTER_RESPONSE_SUCCESS)
	if response == 1:
		current_lobby_id = lobby_id
		var host_steam_id: int = Steam.getLobbyOwner(lobby_id)
		print("SteamManager: Joined lobby %d (Host SteamID: %d)" % [lobby_id, host_steam_id])
		lobby_joined_success.emit(lobby_id, host_steam_id)
	else:
		print("SteamManager: Failed to join lobby %d (Response: %d)" % [lobby_id, response])


func _on_lobby_match_list(lobbies: Array) -> void:
	var parsed_lobbies: Array[Dictionary] = []
	for l_id: Variant in lobbies:
		var lobby_id: int = int(l_id)
		if Steam.getLobbyData(lobby_id, GAME_LOBBY_KEY) != GAME_LOBBY_VALUE:
			continue

		var lobby_name: String = Steam.getLobbyData(lobby_id, "name")
		if lobby_name.is_empty():
			var owner_id: int = Steam.getLobbyOwner(lobby_id)
			var owner_name: String = Steam.getFriendPersonaName(owner_id) if owner_id > 0 else "Unknown"
			lobby_name = "%s's Lobby" % owner_name

		var num_members: int = Steam.getNumLobbyMembers(lobby_id)
		var max_members: int = Steam.getLobbyMemberLimit(lobby_id)

		parsed_lobbies.append({
			"lobby_id": lobby_id,
			"name": lobby_name,
			"num_members": num_members,
			"max_members": max_members
		})

	print("SteamManager: Found %d active lobbies." % parsed_lobbies.size())
	lobby_list_updated.emit(parsed_lobbies)


func _on_join_requested(lobby_id: int, _friend_id: int) -> void:
	print("SteamManager: Join request / invite accepted for lobby %d" % lobby_id)
	lobby_invite_accepted.emit(lobby_id)
