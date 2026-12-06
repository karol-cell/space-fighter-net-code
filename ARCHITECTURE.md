# ARCHITECTURE.md — Technical Map

Engine: **Godot 4.7** (`Forward Plus`, `Jolt Physics`). Main scene: `res://UI/MainMenu.tscn`. Autoload: `NetworkManager` (`res://Network/NetworkManager.gd`).

## Architecture Invariants
- **Doll-Controller Pattern:** `BaseShip` never reads `Input` directly. Controllers (`PCRig`, future `VRRig`) read devices and feed normalized control inputs (`throttle_input`, `strafe_input`, `rotation_input`, `is_boosting`, `fire_primary_input`) to `BaseShip`.
- **Server Authority (Listen Server):** Host is peer ID `1`. The server runs authoritative ship physics, hitscan raycasts, damage (`apply_damage`), shield regeneration, and respawning, and replicates state to clients.

---

## Folder Map

### `Core/`
- *(Currently empty — reserved for global game states and shared utilities.)*

### `Assets/`
- *(Currently empty — reserved for 3D meshes, materials, audio, and VFX.)*

### `Entities/Ship/`

#### `Entities/Ship/BaseShip.gd`
- **Class:** `class_name BaseShip extends CharacterBody3D` (The Doll)
- **Responsibility:** 6DOF flight physics with inertia (`linear_drag`, `angular_drag`) and light strafe, physical ship/asteroid collisions with velocity deflection, regenerating shields + hull health, authoritative hitscan laser firing + tracer beams, hit marker feedback, hit impact/mesh flash visuals, 3D destruction explosion effects, and Deathmatch respawn lifecycle.
- **Signals:** `health_changed(hull, max_hull, shield, max_shield)`, `weapon_fired(hit_point, hit_success)`, `ship_destroyed(ship, attacker_peer_id)`.
- **Public Interface & State:**
  - Inputs: `throttle_input: float`, `strafe_input: Vector2`, `rotation_input: Vector3`, `is_boosting: bool`, `fire_primary_input: bool`.
  - State: `current_hull: float`, `current_shield: float`, `is_dead: bool`, `owner_peer_id: int`.
  - Methods: `set_as_local_player(is_local: bool) -> void`, `apply_damage(amount: float, attacker_peer_id: int = 0, hit_pos: Vector3 = Vector3.INF) -> void`.
- **Multiplayer & RPC Rules:**
  - `_physics_process`: Runs physics/weapons and `_replicate_state.rpc(...)` when `is_multiplayer_authority()` is true (or locally in single-player). Also runs `_check_collisions()` for impact speed damage (>18 m/s) and velocity deflection.
  - `@rpc("any_peer", "call_local", "unreliable_ordered") func _sync_input(...)`: Receives normalized controls.
  - `@rpc("authority", "call_remote", "unreliable") func _replicate_state(...)`: Replicates `global_transform`, `velocity`, `current_hull`, `current_shield`.
  - `@rpc("authority", "call_local", "reliable") func _spawn_tracer(start_pos, end_pos)`: Spawns fading tracer cylinders on all peers.
  - `@rpc("authority", "call_local", "reliable") func _notify_hit_success()`: Triggers local hitmarker feedback when a hit is confirmed by the server.
  - `@rpc("authority", "call_local", "unreliable") func _spawn_hit_effect(hit_pos, is_shield_hit)`: Spawns glowing impact spark at `hit_pos` and briefly flashes target ship material emission (cyan for shield, orange/red for hull) for 0.12s.
  - `@rpc("authority", "call_local", "reliable") func _spawn_explosion_effect(pos)`: Spawns self-cleaning 3D fireball tween and GPUParticles3D spark burst on ship destruction.
  - `@rpc("authority", "call_local", "reliable") func _set_ship_visibility(visible_state)`: Hides/shows the ship mesh and disables/enables collision shapes during respawn delays.
  - `apply_damage`: Guarded by `multiplayer.is_server()` in multiplayer; updates scoreboard via `NetworkManager.record_kill` / `record_death` and triggers `_respawn_authoritative()` after `3.0s` when `current_hull <= 0.0`.

#### `Entities/Ship/BaseShip.tscn`
- **Root:** `BaseShip` (`CharacterBody3D`, `collision_layer = 2`, `collision_mask = 3`, script `BaseShip.gd`).
- **Nodes:** `CollisionShape3D` (`CapsuleShape3D` for hull), `LeftWingCollider`, `RightWingCollider` (`BoxShape3D`), `VisualModel` (`Fuselage`, `NoseCone`, `Cockpit`, `LeftWing`, `RightWing`, `EngineThruster`, `LeftMuzzle`, `RightMuzzle`), `Camera3D` (`current = false` by default, at `(0, 0.5, -2.8)`).


### `Entities/Controllers/`

#### `Entities/Controllers/PCRig.gd`
- **Class:** `class_name PCRig extends Node` (PC Input Controller)
- **Responsibility:** Captures mouse (`Escape` toggles `MOUSE_MODE_CAPTURED` / `MOUSE_MODE_VISIBLE`), reads `project.godot` InputMap actions + `InputEventMouseMotion`, and drives `target_ship`.
- **Exports:** `target_ship: BaseShip`, `mouse_sensitivity: float`, `invert_mouse_y: bool`, `start_mouse_captured: bool`, `mouse_flight_enabled: bool` (defaults to `true`).
- **Signals:** `mouse_flight_mode_changed(enabled: bool)`.
- **Flight Modes:**
- **Keyboard/Gamepad:** Standard WASD / Flight Layout (Left Stick Y = Throttle, Left Stick X = Yaw, Right Stick Y = Inverted Pitch, Right Stick X = Roll).
- **Mouse Flight (Default `true`, Toggle `M`):** Mouse X/Y directly maps to Yaw/Pitch combined smoothly with keyboard/gamepad actions.
- **Authority & Setup (`_ready`):** Sets `target_ship.owner_peer_id` and `target_ship.set_multiplayer_authority(peer_id)`, calls `target_ship.set_as_local_player(true)` for the local ship, and binds `FlightHUD`.
- **Input Dispatch (`_physics_process`):** Sends normalized inputs via `target_ship._sync_input.rpc(...)` in multiplayer, or writes properties directly in single-player. Applies smoothing to mouse flight inputs and maintains captured mouse state.

### `Network/`

#### `Network/SteamManager.gd`
- **Class:** `extends Node` (Registered Autoload: `SteamManager`).
- **Responsibility:** Manages Steamworks initialization (`steamInitEx(480, true)`), callbacks (`Steam.run_callbacks()`), lobby creation/joining/searching (tagged & filtered via `game_id = "SpaceFighter_NetCode_v1"` so unrelated AppID `480` lobbies are excluded), and Steam overlay friend invitations.
- **Signals:** `lobby_created_success(lobby_id: int)`, `lobby_joined_success(lobby_id: int, host_steam_id: int)`, `lobby_list_updated(lobbies: Array[Dictionary])`, `lobby_invite_accepted(lobby_id: int)`.
- **Key Methods:** `create_lobby(max_players: int = 8) -> void`, `join_lobby(lobby_id: int) -> void`, `request_lobby_list() -> void`, `leave_lobby() -> void`, `activate_invite_dialog() -> void`.

#### `Network/NetworkManager.gd`
- **Class:** `extends Node` (Registered Autoload: `NetworkManager` — Note: `class_name` is omitted to avoid shadowing the global Autoload singleton).
- **Responsibility:** Manages dual multiplayer transports: Steam P2P (`SteamMultiplayerPeer`) and local Listen Server (`ENetMultiplayerPeer` on port `7777`, `MAX_CLIENTS = 8`), player display names, and tracks Deathmatch kills/deaths scores (`player_scores`).
- **Signals:** `player_connected(peer_id: int)`, `player_disconnected(peer_id: int)`, `connection_succeeded()`, `server_connection_failed()`, `server_disconnected_from_host()`, `scores_updated(scores: Dictionary)`.
- **Key Methods:** `host_steam_lobby(max_players: int = 8) -> void`, `join_steam_lobby(lobby_id: int) -> void`, `host_local_game(port: int = 7777) -> Error`, `join_local_game(ip: String = "127.0.0.1", port: int = 7777) -> Error`, `disconnect_from_game() -> void`, `record_kill(killer_id: int, victim_id: int) -> void`, `record_death(victim_id: int) -> void`.

### `Scenes/`

#### `Scenes/TestArena.tscn`
- **Root:** `TestArena` (`Node3D`).
- **Contents:** Dark space `WorldEnvironment`, `DirectionalLight3D`, player `BaseShip`, `PCRig` (targeting `../BaseShip`), 18 static reference blocks/pillars/asteroids (with `StaticBody3D` + `CollisionShape3D` colliders), `FlightHUD` (`UI/FlightHUD.tscn`), and 3 static dummy `BaseShip` instances (`TargetDummy01`–`03`).

### `UI/`

#### `UI/MainMenu.gd` & `UI/MainMenu.tscn`
- **Class:** `class_name MainMenu extends Control` (Base: `Control`)
- **Responsibility:** Entry screen for hosting on port `7777` or joining by IP (`127.0.0.1` default) via `NetworkManager`, transitioning to `res://Scenes/TestArena.tscn`.
- **Key Callbacks:** `_on_host_pressed()`, `_on_join_pressed()`, `_on_connection_succeeded()`, `_on_player_connected(id: int)`, `_on_connection_failed()`, `_on_server_disconnected()`.

#### `UI/FlightHUD.gd` & `UI/FlightHUD.tscn`
- **Class:** `class_name FlightHUD extends CanvasLayer` (Base: `CanvasLayer`)
- **Responsibility:** Displays center crosshair, hitmarker flash (`_on_weapon_fired`), shield/hull progress bars, speed (`m/s`), boost state, control mode status (`CTRL: KEYBOARD` vs `CTRL: MOUSE FLIGHT`), and a top-right Deathmatch K/D scoreboard (`_on_scores_updated`).
- **Key Methods:** `set_target_ship(ship: BaseShip) -> void`, `set_as_local_player(ship: BaseShip) -> void`, `update_control_mode(mouse_flight_enabled: bool) -> void`.
