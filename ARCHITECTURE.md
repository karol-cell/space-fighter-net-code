# ARCHITECTURE.md — Technical Map

Engine: **Godot 4.7** (`Forward Plus`, `Jolt Physics`). Main scene: `res://UI/MainMenu.tscn`. Autoload: `NetworkManager` (`res://Network/NetworkManager.gd`).

## Architecture Invariants
- **Doll-Controller Pattern:** `BaseShip` never reads `Input` directly. Controllers (`PCRig`, future `VRRig`) read devices and feed normalized control inputs (`throttle_input`, `strafe_input`, `rotation_input`, `is_boosting`, `fire_primary_input`) to `BaseShip`.
- **Server Authority (Listen Server):** Host is peer ID `1`. The server runs authoritative ship physics, hitscan raycasts, damage (`apply_damage`), shield regeneration, and respawning, and replicates state to clients.

---

## Folder Map

### `Core/`
- *(Currently empty — reserved for Free-for-All Deathmatch rules, scoring, and shared data types.)*

### `Assets/`
- *(Currently empty — reserved for 3D meshes, materials, audio, and VFX.)*

### `Entities/Ship/`

#### `Entities/Ship/BaseShip.gd`
- **Class:** `class_name BaseShip extends CharacterBody3D` (The Doll)
- **Responsibility:** 6DOF flight physics with inertia (`linear_drag`, `angular_drag`) and light strafe, regenerating shields + hull health, hitscan laser firing + tracer beams, and multiplayer state sync.
- **Signals:** `health_changed(hull, max_hull, shield, max_shield)`, `weapon_fired(hit_point, hit_success)`, `ship_destroyed(ship, attacker_peer_id)`.
- **Public Interface & State:**
  - Inputs: `throttle_input: float`, `strafe_input: Vector2`, `rotation_input: Vector3`, `is_boosting: bool`, `fire_primary_input: bool`.
  - State: `current_hull: float`, `current_shield: float`, `is_dead: bool`, `owner_peer_id: int`.
  - Methods: `set_as_local_player(is_local: bool) -> void`, `apply_damage(amount: float, attacker_peer_id: int = 0) -> void`.
- **Multiplayer & RPC Rules:**
  - `_physics_process`: Runs physics/weapons and `_replicate_state.rpc(...)` when `is_multiplayer_authority()` is true (or locally in single-player).
  - `@rpc("any_peer", "call_local", "unreliable_ordered") func _sync_input(...)`: Receives normalized controls.
  - `@rpc("authority", "call_remote", "unreliable") func _replicate_state(...)`: Replicates `global_transform`, `velocity`, `current_hull`, `current_shield`.
  - `@rpc("authority", "call_local", "reliable") func _spawn_tracer(start_pos, end_pos)`: Spawns fading tracer cylinders on all peers.
  - `apply_damage`: Guarded by `multiplayer.is_server()` in multiplayer; triggers `_respawn_authoritative()` after `3.0s` when `current_hull <= 0.0`.

#### `Entities/Ship/BaseShip.tscn`
- **Root:** `BaseShip` (`CharacterBody3D`, script `BaseShip.gd`).
- **Nodes:** `CollisionShape3D` (`CapsuleShape3D`), `VisualModel` (`Fuselage`, `NoseCone`, `Cockpit`, `LeftWing`, `RightWing`, `EngineThruster`, `LeftMuzzle`, `RightMuzzle`), `Camera3D` (`current = false` by default, at `(0, 0.5, -2.8)`).

### `Entities/Controllers/`

#### `Entities/Controllers/PCRig.gd`
- **Class:** `class_name PCRig extends Node` (PC Input Controller)
- **Responsibility:** Captures mouse (`Escape` toggles `MOUSE_MODE_CAPTURED` / `MOUSE_MODE_VISIBLE`), reads `project.godot` InputMap actions + `InputEventMouseMotion`, and drives `target_ship`.
- **Exports:** `target_ship: BaseShip`, `mouse_sensitivity: float`, `invert_mouse_y: bool`, `start_mouse_captured: bool`.
- **Authority & Setup (`_ready`):** Sets `target_ship.owner_peer_id` and `target_ship.set_multiplayer_authority(peer_id)`, calls `target_ship.set_as_local_player(true)` for the local ship, and attempts to bind `FlightHUD`.
- **Input Dispatch (`_physics_process`):** Sends normalized inputs via `target_ship._sync_input.rpc(...)` in multiplayer, or writes properties directly in single-player.

### `Network/`

#### `Network/NetworkManager.gd`
- **Class:** `class_name NetworkManager extends Node` (Registered Autoload: `NetworkManager`)
- **Responsibility:** Manages `ENetMultiplayerPeer` lifecycle on default port `7777` (`MAX_CLIENTS = 8`).
- **Signals:** `player_connected(peer_id: int)`, `player_disconnected(peer_id: int)`, `server_connection_failed()`, `server_disconnected_from_host()`.
- **Key Methods:** `host_game(port: int = 7777) -> Error`, `join_game(ip: String, port: int = 7777) -> Error`, `disconnect_from_game() -> void`.

### `Scenes/`

#### `Scenes/TestArena.tscn`
- **Root:** `TestArena` (`Node3D`).
- **Contents:** Dark space `WorldEnvironment`, `DirectionalLight3D`, player `BaseShip`, `PCRig` (targeting `../BaseShip`), 18 static `MeshInstance3D` reference blocks/pillars/asteroids, `FlightHUD` (`UI/FlightHUD.tscn`), and 3 static dummy `BaseShip` instances (`TargetDummy01`–`03`).

### `UI/`

#### `UI/MainMenu.gd` & `UI/MainMenu.tscn`
- **Class:** `class_name MainMenu extends Control` (Base: `Control`)
- **Responsibility:** Entry screen for hosting on port `7777` or joining by IP (`127.0.0.1` default) via `NetworkManager`, transitioning to `res://Scenes/TestArena.tscn`.
- **Key Callbacks:** `_on_host_pressed()`, `_on_join_pressed()`, `_on_player_connected(id: int)`, `_on_connection_failed()`, `_on_server_disconnected()`.

#### `UI/FlightHUD.gd` & `UI/FlightHUD.tscn`
- **Class:** `class_name FlightHUD extends CanvasLayer` (Base: `CanvasLayer`)
- **Responsibility:** Displays center crosshair, hitmarker flash, shield/hull progress bars, speed (`m/s`), and boost state.
- **Key Methods:** `set_target_ship(ship: BaseShip) -> void` (connects `health_changed` and `weapon_fired` signals; auto-discovers `BaseShip` on `_ready()` if unset).

---

## Current Implementation Notes
- `Scenes/TestArena.tscn` does not yet contain a `MultiplayerSpawner` or server-driven peer spawn/despawn script (currently uses static scene nodes).
- `BaseShip.gd` currently receives `set_multiplayer_authority(peer_id)` from `PCRig._ready()`; full server-authoritative simulation (`peer_id = 1` authority with client RPC inputs) requires keeping authority on `1` while validating `multiplayer.get_remote_sender_id()`.
- `BaseShip.gd` lines 181–182 contain two stray lines (`if is_local: cam.make_current()`) at the end of `_apply_thrust_and_inertia()`, and `PCRig.gd` looks up `"FlightHUDInstance"` whereas `TestArena.tscn` names the node `"FlightHUD"` (`FlightHUD._ready()` still auto-binds `"BaseShip"`).

