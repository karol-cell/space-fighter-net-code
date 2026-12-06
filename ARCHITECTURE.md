# ARCHITECTURE.md — Technical Map

Engine: **Godot 4.7** (`Forward Plus`, `Jolt Physics`). Main scene: `res://UI/MainMenu.tscn`. Autoloads: `SettingsManager` (`res://Core/SettingsManager.gd`), `NetworkManager` (`res://Network/NetworkManager.gd`), and `SteamManager` (`res://Network/SteamManager.gd`).

## Architecture Invariants
- **Doll-Controller Pattern:** `BaseShip` never reads `Input` directly. Controllers (`PCRig`, future `VRRig`) read devices and feed normalized control inputs (`throttle_input`, `strafe_input`, `rotation_input`, `is_boosting`, `fire_primary_input`) to `BaseShip`.
- **Server Authority (Listen Server):** Host is peer ID `1`. The server runs authoritative ship physics, hitscan raycasts, damage (`apply_damage`), shield regeneration, and respawning, and replicates state to clients.
- **Visual Overhaul (Phase 1):** ACES tonemapping, high-intensity Glow, and procedural nebula sky. Ships feature engine trails and lights. Controllers manage dynamic FOV and space-dust particles for speed feel.
- **UI Controls:** `project.godot` binds `ui_accept` to Enter/Space/A, `ui_cancel` to Escape/B, and directional UI actions (0.2 deadzone) to arrows, D-pad, and left-stick axes (`device = -1` for all joypads). Escape and Start/Menu both invoke `pause_menu`.

---

## Folder Map

### `Core/`
- `Core/SettingsManager.gd`: Registered `SettingsManager` Autoload (`Node`, intentionally no `class_name` to avoid singleton shadowing). Loads/saves typed mouse, gamepad, FOV, and camera-shake settings to `user://settings.cfg`, initializes defaults if no file exists, and emits `settings_changed`; persistence errors are reported with `push_error`.

### `Assets/`
- `Assets/Shaders/space_sky.gdshader`: Sparse procedural space sky with multi-scale stars and nebulas. Features uniforms for `star_threshold`, `star_frequency`, and `star_brightness` to allow tuning for high visual contrast.

### `Entities/Ship/`

#### `Entities/Ship/BaseShip.gd`
- **Class:** `class_name BaseShip extends CharacterBody3D` (The Doll)
- **Responsibility:** 6DOF flight physics with inertia (`linear_drag`, `angular_drag`) and light strafe, physical ship/asteroid collisions with velocity deflection, regenerating shields + hull health, authoritative hitscan laser firing + tracer beams, hit marker feedback, hit impact/mesh flash visuals, 3D destruction explosion effects, and Deathmatch respawn lifecycle. Includes Engine VFX (trails/lights) driven by speed and throttle. Manages **Spherical Energy Shield** visuals (Fresnel + Hex pattern), **Progressive Hull Damage** (smoke/sparks at <50% and <25% HP), and **Multi-Stage Explosions** (OmniLight3D flash, shockwave torus/sphere, fireball core, smoke, and debris).
- **Signals:** `health_changed(hull, max_hull, shield, max_shield)`, `weapon_fired(hit_point, hit_success)`, `ship_destroyed(ship, attacker_peer_id)`, `damage_taken(is_shield_hit, hull_hit)`.
- **Public Interface & State:**
  - Inputs: `throttle_input: float`, `strafe_input: Vector2`, `rotation_input: Vector3`, `is_boosting: bool`, `fire_primary_input: bool`.
  - State: `current_hull: float`, `current_shield: float`, `is_dead: bool`, `owner_peer_id: int`.
  - Methods: `set_as_local_player(is_local: bool) -> void`, `apply_damage(amount: float, attacker_peer_id: int = 0, hit_pos: Vector3 = Vector3.INF) -> void`.
- **Multiplayer & RPC Rules:**
  - `_physics_process`: Runs physics/weapons and `_replicate_state.rpc(...)` when `is_multiplayer_authority()` is true (or locally in single-player). Also runs `_check_collisions()` for impact speed damage (>18 m/s) and velocity deflection. Updates engine and progressive damage VFX.
  - `@rpc("any_peer", "call_local", "unreliable_ordered") func _sync_input(...)`: Receives normalized controls.
  - `@rpc("authority", "call_remote", "unreliable") func _replicate_state(...)`: Replicates `global_transform`, `velocity`, `current_hull`, `current_shield`. Detects damage deltas to trigger local shield/impact VFX on non-authoritative clients.
  - `@rpc("authority", "call_local", "reliable") func _spawn_tracer(start_pos, end_pos)`: Spawns fading tracer cylinders on all peers.
  - `@rpc("authority", "call_local", "reliable") func _notify_hit_success()`: Triggers local hitmarker feedback when a hit is confirmed by the server.
  - `@rpc("authority", "call_local", "unreliable") func _spawn_hit_effect(hit_pos, is_shield_hit, hull_hit)`: Spawns glowing impact spark at `hit_pos`, triggers shield bubble flare, metallic sparks on hull hits, and briefly flashes target ship material emission (cyan for shield, orange/red for hull) for 0.12s.
  - `@rpc("authority", "call_local", "reliable") func _spawn_explosion_effect(pos)`: Spawns a cinematic multi-stage explosion system (flash, shockwave, fireball, smoke, debris).
  - `@rpc("authority", "call_local", "reliable") func _set_ship_visibility(visible_state)`: Hides/shows the ship mesh, resets damage VFX, and disables/enables collision shapes during respawn delays.
  - `apply_damage`: Guarded by `multiplayer.is_server()` in multiplayer; updates scoreboard via `NetworkManager.record_kill` / `record_death` and triggers `_respawn_authoritative()` after `3.0s` when `current_hull <= 0.0`.

#### `Entities/Ship/BaseShip.tscn`
- **Root:** `BaseShip` (`CharacterBody3D`, `collision_layer = 2`, `collision_mask = 3`, script `BaseShip.gd`).
- **Nodes:** `CollisionShape3D` (`CapsuleShape3D` for hull), `LeftWingCollider`, `RightWingCollider` (`BoxShape3D`), `VisualModel` (`Fuselage`, `NoseCone`, `Cockpit`, `LeftWing`, `RightWing`, `EngineThruster`, `LeftMuzzle`, `RightMuzzle`, `EngineLight`, `EngineTrail`, `ShieldBubble`, `DamageSmoke`, `DamageSparks`), `Camera3D` (`current = false` by default, at `(0, 0.5, -2.8)`).
- **Shaders:** Uses `shield_bubble.gdshader` for the energy shield hit effect.


### `Entities/Controllers/`

#### `Entities/Controllers/PCRig.gd`
- **Class:** `class_name PCRig extends Node3D` (PC Input Controller)
- **Responsibility:** Reads `project.godot` InputMap actions and captured mouse motion, drives `target_ship`, and applies persisted sensitivity, inversion, deadzone, expo, FOV, and camera-shake settings. Mouse steering is a spring-return virtual stick; left click re-captures the mouse and `M` toggles mouse flight. Manages dynamic FOV, local space-dust streaks, and cockpit impact shake.
- **Exports:** `target_ship: BaseShip`, `mouse_sensitivity: float` (overridden by `SettingsManager`), `invert_mouse_y: bool`, `start_mouse_captured: bool`, `mouse_flight_enabled: bool`, `base_fov`, `max_fov`, `fov_lerp_speed`, `shake_shield_strength`, `shake_hull_strength`, `shake_decay`.
- **Signals:** `mouse_flight_mode_changed(enabled: bool)`.
- **Flight Modes:**
  - **FPV Mode 2 Gamepad:** Left Stick Y = throttle, Left Stick X = yaw, Right Stick Y = pitch, and Right Stick X = roll. Axis sensitivity, deadzone, expo, and inversion come from `SettingsManager`.
  - **Virtual Mouse Stick (Default `true`, Toggle `M`):** Captured mouse motion deflects a bounded virtual stick, with configurable deadzone, expo, and spring return; X maps to yaw or optional roll, and Y maps to pitch. Keyboard/gamepad input can be combined with mouse steering.
- **Authority & Setup (`_ready`):** Sets `target_ship.owner_peer_id` and `target_ship.set_multiplayer_authority(peer_id)`, calls `target_ship.set_as_local_player(true)` for the local ship, connects to `damage_taken` for camera shake, and binds `FlightHUD`.
- **Input Dispatch (`_physics_process`):** Sends normalized inputs via `target_ship._sync_input.rpc(...)` in multiplayer, or writes properties directly in single-player. The `PauseOverlay` handles Escape/Start and releases/re-captures the mouse; single-player pauses the scene tree, while multiplayer suppresses local controls without pausing server authority. `PCRig` sends neutral controls and ignores input while the pause/settings menus are open.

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
- **Contents:** Dark space `WorldEnvironment` (using sparse, high-contrast procedural sky shader), `DirectionalLight3D`, player `BaseShip`, `PCRig` (targeting `../BaseShip`), 18 static reference blocks/pillars/asteroids (with `StaticBody3D` + `CollisionShape3D` colliders), `FlightHUD` (`UI/FlightHUD.tscn`), `PauseOverlay` (`UI/PauseOverlay.tscn`), and 3 static dummy `BaseShip` instances (`TargetDummy01`–`03`).

### `UI/`

#### `UI/MainMenu.gd` & `UI/MainMenu.tscn`
- **Class:** `class_name MainMenu extends Control`.
- **Responsibility:** Provides Steam and local ENet host/join flows and opens the reusable settings panel. Network flow and connection status remain owned by `NetworkManager` and `SteamManager`.
- **Navigation:** Establishes focus neighbors and a visible focus style for menu controls, focuses the local-host button on entry, and returns focus to `SettingsButton` when settings close.

#### `UI/SettingsMenu.gd` & `UI/SettingsMenu.tscn`
- **Class:** `class_name SettingsMenu extends Control`.
- **Responsibility:** Edits mouse virtual-stick, FPV Mode 2 gamepad, base-FOV, and camera-shake preferences through `SettingsManager`; each setting is saved to `user://settings.cfg`, reset restores defaults, and B/Escape closes the panel and restores the previous focus owner.
- **Signal:** `closed()`.
- **Navigation:** All buttons, checkboxes, and sliders receive focus, explicit vertical neighbors, and a visible cyan focus style.

#### `UI/PauseOverlay.gd` & `UI/PauseOverlay.tscn`
- **Class:** `class_name PauseOverlay extends CanvasLayer`.
- **Responsibility:** Handles Escape/Start to pause or resume, releases the mouse while paused, and offers Resume, Settings, and Return to Lobby actions. B/Escape backs out of settings or resumes. Returning to the lobby disconnects through `NetworkManager.disconnect_from_game()` (including Steam lobby leave), clears the multiplayer peer, unpauses, restores the visible mouse, and loads `MainMenu.tscn`.
- **Navigation:** Focuses Resume on open and configures explicit button neighbors with a visible cyan focus style. Single-player pauses the scene tree; multiplayer only suppresses the local rig so server simulation continues.

#### `UI/FlightHUD.gd` & `UI/FlightHUD.tscn`
- **Class:** `class_name FlightHUD extends CanvasLayer` (Base: `CanvasLayer`)
- **Responsibility:** Displays center crosshair, hitmarker flash (`_on_weapon_fired`), shield/hull progress bars, speed (`m/s`), boost state, control mode status (`CTRL: KEYBOARD` vs `CTRL: MOUSE FLIGHT`), and a top-right Deathmatch K/D scoreboard (`_on_scores_updated`). Manages **Local Damage Feedback** (red screen-edge vignette flash using `damage_vignette.gdshader`). Automatically sets `mouse_filter = MOUSE_FILTER_IGNORE` recursively on all its children to ensure they do not block flight input.
- **Key Methods:** `set_target_ship(ship: BaseShip) -> void`, `set_as_local_player(ship: BaseShip) -> void`, `update_control_mode(mouse_flight_enabled: bool) -> void`, `_set_mouse_filter_recursive(node: Node) -> void`, `_on_damage_taken(is_shield_hit, hull_hit) -> void`.

