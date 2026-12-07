# ARCHITECTURE.md — Technical Map

Engine: **Godot 4.7** (`Forward Plus`, `Jolt Physics`). Main scene: `res://UI/MainMenu.tscn`. Autoloads: `SettingsManager` (`res://Core/SettingsManager.gd`), `NetworkManager` (`res://Network/NetworkManager.gd`), and `SteamManager` (`res://Network/SteamManager.gd`).

## Architecture Invariants
- **Doll-Controller Pattern:** `BaseShip` never reads `Input` directly. Controllers (`PCRig`, future `VRRig`) read devices and feed normalized control inputs (`throttle_input`, `strafe_input`, `rotation_input`, `is_boosting`, `fire_primary_input`) to `BaseShip`.
- **Server Authority (Listen Server):** Host is peer ID `1`. The server runs authoritative ship physics, hitscan raycasts, damage (`apply_damage`), shield regeneration, and respawning, and replicates state to clients.
- **Visual Overhaul (Phase 1):** ACES tonemapping, high-intensity Glow, and procedural nebula sky. Ships feature engine trails and lights. Controllers manage dynamic FOV and space-dust particles for speed feel.
- **Visual Overhaul (Phase 2):** `UI/SciFiTheme.tres` supplies shared dark-glass panels, cyan/amber state styles, focus rings, sliders, and telemetry surfaces. Ships use imported GLB variants with per-model `Marker3D` mounts; arena moons use imported GLBs with matching scaled sphere colliders, regenerated outward normals via `SurfaceTool`, and procedural gray crater materials.
- **UI Controls:** `project.godot` binds `ui_accept` to Enter/Space/A, `ui_cancel` to Escape/B, and directional UI actions (0.4 left-stick deadzone) to arrows, D-pad, and left-stick axes (`device = -1` for all joypads). Escape and Start/Menu both invoke `pause_menu`.

---

## Folder Map

### `Core/`
- `Core/SettingsManager.gd`: Registered `SettingsManager` Autoload (`Node`, intentionally no `class_name` to avoid singleton shadowing). Loads/saves typed mouse, gamepad, FOV, camera-shake, and clamped selected-ship settings to `user://settings.cfg`, initializes defaults if no file exists, and emits `settings_changed`; it also holds `GameMode.TEST_ENVIRONMENT` / `GameMode.RACE` selection for the active host session.
- `Core/ShipArchetype.gd`: `class_name ShipArchetype extends RefCounted`, a strictly typed shared value object for display name/role, 1–10 agility/speed/durability ratings, flight multipliers, and hull/shield maxima. `SettingsManager.get_ship_archetype(index)` is the single catalog for the three playable ship profiles.
- `Core/ArenaGenerator.gd`: `class_name ArenaGenerator extends RefCounted`, asynchronously builds deterministic content in five progress stages (15/40/70/90/100%) across a roughly 1.4 km diameter full-3D spherical arena. The center has a 42 m translucent wireframe Spawn Sphere and eight symmetric spawn points at 24 m; 14–16 inward-facing CHECKPOINT gates occupy radii 620–740 m with 200 m minimum spacing, while 14–18 randomly oriented MEDIUM/LARGE power-up gates occupy radii 150–490 m. It places 120–150 moons across center radii 125–525 m with varied scales 0.45–2.45, surface clearances of 14 m between moons and 28 m beyond gate surfaces, and a 115 m minimum center radius. Its deterministic route builder selects six-checkpoint routes with at least 130-degree consecutive separation and balances total spawn-to-spawn route distance to within 3%. Each moon shares one canonical `ArrayMesh` and crater `StandardMaterial3D` per generation; the mesh bakes imported hierarchy transforms, subtracts the exact vertex centroid, and normalizes its maximum vertex radius to 18 m before rebuilding normals/tangents once. Moon placement tries up to 220 candidates and yields every 16 placed moons to bound per-frame work. Each uniformly scaled `StaticBody3D` uses a concentric sphere collider (96% of visual radius), obstacle collision layer 1 (ship layer 2, mask 3), and collision mask 0.

### `Assets/`
- `Assets/Shaders/space_sky.gdshader`: Sparse procedural space sky with multi-scale stars and nebulas. Features uniforms for `star_threshold`, `star_frequency`, and `star_brightness` to allow tuning for high visual contrast.

### `Entities/Ship/`

#### `Entities/Ship/BaseShip.gd`
- **Class:** `class_name BaseShip extends CharacterBody3D` (The Doll)
- **Responsibility:** 6DOF flight physics with inertia and light strafe, physical collisions, regenerating shields + hull health, authoritative hitscan laser firing + tracer beams, hit feedback, destruction effects, and Deathmatch respawn lifecycle. Selects one of three imported GLB ships, binds camera/chase-camera, thruster, and laser muzzle transforms to that variant's `Marker3D` mounts, and replicates the selected visual over the network. Includes speed/throttle-driven engine VFX, a Fresnel/hex shield, progressive hull damage, and multi-stage explosions.
- **Signals:** `health_changed(hull, max_hull, shield, max_shield)`, `weapon_fired(hit_point, hit_success)`, `ship_destroyed(ship, attacker_peer_id)`, `damage_taken(is_shield_hit, hull_hit)`.
- **Public Interface & State:**
  - Inputs: `throttle_input: float`, `strafe_input: Vector2`, `rotation_input: Vector3`, `is_boosting: bool`, `fire_primary_input: bool`.
  - Hardware input remains outside `BaseShip`; it receives normalized controls from `PCRig`, which prefers deadzone- and sensitivity-shaped direct joypad axes while deflected and retains InputMap actions as fallback.
  - State: `current_hull: float`, `current_shield: float`, `is_dead: bool`, `owner_peer_id: int`.
  - Methods: `set_as_local_player(is_local: bool) -> void`, `set_selected_ship_index(index: int) -> void`, `recharge_shield(amount: float) -> void`, `heal_hull(amount: float) -> void`, `repair_hull(amount: float) -> void` (compatibility alias), and `apply_damage(amount: float, attacker_peer_id: int = 0, hit_pos: Vector3 = Vector3.INF) -> void`.
  - Shield regeneration is `3.0` points/second after a `4.0`-second delay following damage; active gate restoration respects the same remaining delay.
  - Applies the selected `SettingsManager` ship archetype on spawn and selection synchronization: Interceptor (10/8/6; 1.30x turn, 1.05x speed; 75 hull/shield), Striker (8/10/6; 1.05x turn, 1.30x speed; 75 hull/shield), or Bastion (7/7/10; 0.90x turn/speed; 140 hull/shield). Selection changes refill hull and shield to that profile's maxima; movement/turn values are derived from the scene's base exports to avoid cumulative multipliers.
  - `heal_hull(amount)` and `recharge_shield(amount)` apply locally in solo/offline mode and only on the multiplayer server, emit `health_changed` immediately, and replicate final hull/shield values to peers through `_sync_gate_health`.
- **Multiplayer & RPC Rules:**
  - `_physics_process`: Runs physics/weapons and `_replicate_state.rpc(...)` when `is_multiplayer_authority()` is true (or locally in single-player). Also runs `_check_collisions()` for impact speed damage (>18 m/s) and velocity deflection. Updates engine and progressive damage VFX.
  - `@rpc("any_peer", "call_local", "unreliable_ordered") func _sync_input(...)`: Receives normalized controls.
  - `@rpc("authority", "call_remote", "unreliable") func _replicate_state(...)`: Replicates `global_transform`, `velocity`, `current_hull`, `current_shield`. Detects damage deltas to trigger local shield/impact VFX on non-authoritative clients.
  - `@rpc("any_peer", "call_remote", "reliable") func _sync_gate_health(...)`: Reliably broadcasts authoritative hull/shield values after gate restoration so the FlightHUD updates immediately.
  - `@rpc("any_peer", "call_remote", "reliable") func _request_test_damage(amount)`: Server-authorized test damage RPC used by `PCRig`'s `K` shortcut.
  - `@rpc("authority", "call_local", "reliable") func _spawn_tracer(start_pos, end_pos)`: Spawns fading tracer cylinders on all peers.
  - `@rpc("authority", "call_local", "reliable") func _notify_hit_success()`: Triggers local hitmarker feedback when a hit is confirmed by the server.
  - `@rpc("authority", "call_local", "unreliable") func _spawn_hit_effect(hit_pos, is_shield_hit, hull_hit)`: Spawns glowing impact spark at `hit_pos`, triggers shield bubble flare, metallic sparks on hull hits, and briefly flashes target ship material emission (cyan for shield, orange/red for hull) for 0.12s.
  - `@rpc("authority", "call_local", "reliable") func _spawn_explosion_effect(pos)`: Spawns a cinematic multi-stage explosion system (flash, shockwave, fireball, smoke, debris).
  - `@rpc("authority", "call_local", "reliable") func _set_ship_visibility(visible_state)`: Hides/shows the ship mesh, resets damage VFX, and disables/enables collision shapes during respawn delays.
  - `@rpc("any_peer", "call_local", "reliable") func sync_ship_selection(index)`: Applies a clamped visual selection on every peer; solo selection falls back to `SettingsManager`.
  - `apply_damage`: Guarded by `multiplayer.is_server()` in multiplayer; updates scoreboard via `NetworkManager.record_kill` / `record_death` and triggers `_respawn_authoritative()` after `3.0s` when `current_hull <= 0.0`.

#### `Entities/Ship/BaseShip.tscn`
- **Root:** `BaseShip` (`CharacterBody3D`, `collision_layer = 2`, `collision_mask = 3`, script `BaseShip.gd`).
- **Nodes:** `CollisionShape3D` and wing colliders, `VisualModel/ShipVariant0..2` with `ship_1.glb`, `ship_2.glb`, and `ship_3.glb`, each containing `CockpitCameraMount`, `ChaseCameraMount`, `ThrusterMounts/ThrusterMain`, and `LaserMuzzles/MuzzleLeft` + `MuzzleRight`. `Camera3D` and `ChaseCamera3D` snap to the active variant mounts; engine glow and particle trail are reparented to its thruster marker. Shield and damage VFX remain ship-owned.
- **Shaders:** Uses `shield_bubble.gdshader` for the energy shield hit effect.
### `Entities/Controllers/`

#### `Entities/Controllers/PCRig.gd`
- **Class:** `class_name PCRig extends Node3D` (PC Input Controller)
- **Responsibility:** Reads `project.godot` InputMap actions, direct joypad axes, and captured mouse motion, applies the saved ship selection to `target_ship` (and syncs it to peers), and applies persisted sensitivity, inversion, deadzone, expo, FOV, and camera-shake settings. Deflected direct axes use configured controller response settings, while InputMap actions remain available when those axes are neutral; mouse steering is a spring-return virtual stick and cannot cancel non-zero controller input. Left click re-captures the mouse and `M` toggles mouse flight. Manages dynamic FOV, local space-dust streaks, and camera impact shake.
- **Exports:** `target_ship: BaseShip`, `mouse_sensitivity: float` (overridden by `SettingsManager`), `invert_mouse_y: bool`, `start_mouse_captured: bool`, `mouse_flight_enabled: bool`, `base_fov`, `max_fov`, `fov_lerp_speed`, `shake_shield_strength`, `shake_hull_strength`, `shake_decay`.
- **Signals:** `mouse_flight_mode_changed(enabled: bool)`.
- **Flight Modes:**
  - **FPV Mode 2 Gamepad:** Left Stick Y = throttle, Left Stick X = yaw, Right Stick Y = pitch, and Right Stick X = roll. Axis sensitivity, deadzone, expo, and inversion come from `SettingsManager`.
  - **Virtual Mouse Stick (Default `true`, Toggle `M`):** Captured mouse motion deflects a bounded virtual stick, with configurable deadzone, expo, and spring return; X maps to yaw or optional roll, and Y maps to pitch. Keyboard/gamepad input can be combined with mouse steering.
- **Authority & Setup (`_ready`):** Sets `target_ship.owner_peer_id` and `target_ship.set_multiplayer_authority(peer_id)`, calls `target_ship.set_as_local_player(true)` for the local ship, connects to `damage_taken` for camera shake, and binds `FlightHUD`.
- **Input Dispatch (`_physics_process`):** Sends normalized inputs via `target_ship._sync_input.rpc(...)` in multiplayer, or writes properties directly in single-player. The `PauseOverlay` handles Escape/Start and releases/re-captures the mouse; single-player pauses the scene tree, while multiplayer suppresses local controls without pausing server authority. `PCRig` sends neutral controls and ignores input while the pause/settings menus are open.
  - Pressing `K` requests 25.0 points of test damage through `BaseShip.apply_damage` locally or `_request_test_damage` on the multiplayer server, allowing immediate shield/hull gate testing.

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
- **Root:** `class_name TestArena extends Node3D`.
- **Contents:** Dark space `WorldEnvironment` (using sparse, high-contrast procedural sky shader), `DirectionalLight3D`, player `BaseShip`, `PCRig` (targeting `../BaseShip`), `FlightHUD`, `PauseOverlay`, static reference geometry, classic gates/moon placeholders, and 3 static dummy ships. `GameMode.TEST_ENVIRONMENT` preserves and immediately reveals the static classic arena. `GameMode.RACE` removes the classic placeholders and runs `Core/ArenaGenerator.gd`, which builds the 42 m Spawn Sphere, outer PATH checkpoints, 120–150 moons, and inner SHIELD/HEALTH gates. Each player gets a deterministic six-gate cross-center route; local gate markers identify only that player's next checkpoint, followed by a return-to-spawn finish. The generated arena spans about 1.4 km across with unrestricted ship movement; its layer-100 loading overlay shows the seed and animated progress until the local ship is positioned, then releases focus and queues itself for deletion.
- **Match configuration synchronization:** Solo play creates a fresh random `match_seed`. The server pairs its seed with `active_game_mode`; clients request both through `@rpc("any_peer") _request_match_configuration()` and receive them through reliable `@rpc("authority") _receive_match_configuration(game_mode_value, seed_value)`. Each peer independently generates the same race layout asynchronously or preserves the classic static arena, according to the host's synchronized mode.
- **Race state & results:** `TestArena` tracks each local route, detects the final return within the 42 m hub, and synchronizes finish times through `_submit_race_finish` / `_sync_race_finish_times` RPCs. Clients request authoritative current power-up state through `_request_powerup_gate_states`; servers return per-gate active/cooldown snapshots. The standings overlay reports winner, local placement, elapsed time, and offers `NEW RACE` to the host or `MAIN MENU` to clients; host restart uses `_restart_race`.
- **Landmarks:** Retains the emissive procedural Sun sphere at `(3800, 1500, -1400)`. Race mode shares the canonical 18 m moon mesh with rebuilt outward normals/tangents and a cratered rocky material override.
- **Arena lighting:** `Scenes/TestArena.gd` (`class_name TestArena`) applies a soft warm-gold emissive material to the procedural 128x64-segment Sun sphere and positions a single shadowed solar `DirectionalLight3D` at the Sun at `(3800, 1500, -1400)` (3/4 side-upper-right angle), aimed at `Vector3.ZERO`. Its warm-white energy is `3.0`; the `WorldEnvironment` adds blue-violet color ambient fill (`ambient_light_color = Color(0.28, 0.34, 0.50)`) at `0.30` energy so the shadowed side of moons shows visible detail while preserving directional highlights, with SDFGI occlusion, 0.65 bounce feedback, 6 cascades, SSR with 64 steps, and an arena-covering once-cached `ReflectionProbe`.
- **Surface lighting:** `Core/ArenaGenerator.gd` builds one transformed, centroid-centered, fixed-radius moon `ArrayMesh` and rebuilds its normals/tangents once with `SurfaceTool`. One non-metallic, rough gray material (`albedo_color = Color(0.75, 0.77, 0.82)`, `metallic = 0.0`, `roughness = 0.85`, `layers = 1`) and a procedural 256x256 FastNoiseLite grayscale crater texture (`0.55`–`0.95`) are shared for albedo and bump relief, eliminating dark GLB textures and vertex colors. Gate frames use a lightened metallic gunmetal PBR override (`albedo_color = Color(0.38, 0.42, 0.50)`, `metallic = 0.75`, `roughness = 0.28`) so frame ribs remain clear under solar lighting.

#### `Entities/Course/FPVGate.gd`, `FPVGate.tscn`, and size variants
- **Class:** `class_name FPVGate extends Area3D` (`@tool`).
- **Responsibility:** Scales `res://Assets/Models/fpv_gate.glb` from its 10.0 base model scale with three tiers: MEDIUM 1.25x (~8.5 m inner radius) and LARGE 1.85x (~12.6 m) for upgrade/power-up gates, and CHECKPOINT 2.65x (~18.0 m) reserved for outer checkpoints. `FPVGateMedium.tscn`, `FPVGateLarge.tscn`, and `FPVGateCheckpoint.tscn` are ready-to-place variants. The model stays vertical; `InnerNeonRing` and the trigger remain coplanar inside the opening, while the inner radius and frame rim colliders scale proportionally. Applies a bright metallic gunmetal PBR override (`albedo_color = Color(0.38, 0.42, 0.50)`, `metallic = 0.75`, `roughness = 0.28`). Colors `InnerNeonRing` from the Inspector-editable `GateType` (`PATH` white, `SHIELD` blue, `HEALTH` red, `CUSTOM` custom color), restores configurable shield/hull amounts, and adds two locally scaled, independently materialized side beacons colored by gate function.
- **Detection:** Uses redundant `body_entered` / `area_entered` overlap handlers plus `_physics_process` local plane-crossing tracking (`prev_z` and `curr_z`) within the size-scaled inner radius to prevent high-speed tunneling. It scans the `base_ship` group, which `BaseShip` joins in `_ready()`, and emits `gate_passed(ship, gate)` for accepted passes. A `1.5`-second per-ship cooldown is enforced before ring emission, HUD feedback, and effects are triggered.
- **Authority:** `FPVGate._request_gate_effect` validates multiplayer requests on the server against the ship owner and active overlap; `BaseShip.recharge_shield` and `heal_hull` enforce server authority, then reliably sync health values to the FlightHUD. Solo play applies effects locally.
- **Power-up availability:** In race mode, SHIELD and HEALTH gates start inactive for a 10-second charge, activate through `_sync_powerup_gate_state`, and restart that cooldown after an active pickup through `_start_powerup_cooldown`. Late-loading peers receive an authoritative `_receive_powerup_gate_state(active, remaining_seconds)` snapshot. State RPCs accept only the server as their remote sender.

#### `Scenes/StationRing.gd`
- **Class:** `class_name StationRing extends Node3D`.
- **Responsibility:** Replaces the landmark silhouette with a 64-segment/32-segment procedural torus, structural ribs, docking gantries, emissive reactor strips, and gentle ring rotation. Existing segment/pylon collision bodies and scene transforms remain intact.

### `UI/`

#### `UI/MainMenu.gd` & `UI/MainMenu.tscn`
- **Class:** `class_name MainMenu extends Control`.
- **Responsibility:** Provides Steam and local ENet solo/host/join flows, persistent three-ship selection, a slowly rotating `FPVGate.tscn` 3D backdrop, and an isolated transparent/MSAA 3D ship-preview viewport with key/rim lighting, a slowly rotating selected ship, and its name/role. Three animated 0–10 progress bars show the selected archetype's agility, speed, and durability; durability also displays hull/shield HP. Archetype names and profile data come from `SettingsManager.get_ship_archetype`. Both host buttons open a programmatic sci-fi “SELECT ARENA MODE” modal; `TEST ENVIRONMENT` and `RACE` set `SettingsManager.selected_game_mode` before invoking the originating local or Steam host action. It also hosts the reusable settings panel and `BtnQuit` shutdown action. Network flow remains owned by `NetworkManager` and `SteamManager`; quit calls `NetworkManager.disconnect_from_game()`, clears the multiplayer peer, restores the visible mouse, and calls `get_tree().quit()`.
- **Navigation:** Gives all descendant `BaseButton`s controller focus, establishes explicit focus neighbors and a visible focus style, focuses the local-host button on entry, restores menu focus after closing the arena-mode popup, and recovers focus when joypad input arrives with no focus owner. Supports A/Enter and B/Escape; LB/RB cycle the three ships when no popup is open.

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
- **Health Display:** Refreshes bar maxima and values from every target ship `health_changed` update, so the HUD displays each archetype's actual `75/75` or `140/140` hull/shield capacities. Gate restoration is clamped by `BaseShip` to those same maxima before the HUD is notified/synchronized.
- **Key Methods:** `set_target_ship(ship: BaseShip) -> void`, `set_as_local_player(ship: BaseShip) -> void`, `update_control_mode(mouse_flight_enabled: bool) -> void`, `set_race_target(world_target: Vector3, progress_text: String, callout_text: String) -> void`, `_set_mouse_filter_recursive(node: Node) -> void`, `_on_damage_taken(is_shield_hit, hull_hit) -> void`.
- **Gate Feedback:** `show_gate_feedback(message: String, color: Color) -> void` displays concise center-screen gate confirmations for hull repair, shield recharge, and cleared path gates.
- **Race Waypoint:** Projects the active checkpoint or central spawn onto the HUD with distance/progress labels, a clamped rotating off-screen arrow, and a 3.5-second pulsing callout with an audio confirmation on target changes.

#### Shared UI Presentation
- `UI/SciFiTheme.tres`: Shared Godot `Theme` resource defining translucent deep-navy/slate `StyleBoxFlat` panels, cyan hover/focus borders, amber pressed borders, beveled corners, padding, and telemetry/slider styles. Applied explicitly to the menu/pause/settings scenes and globally through `project.godot`.

