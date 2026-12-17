# AGENTS.md — SpaceFighter_NetCode

This file is the **single source of truth** for all AI coding agents and team members working in this repository. Always read and follow these rules before modifying any file.

## 1. Project Overview & Tech Stack

- **Game:** *SpaceFighter_NetCode* — 3D multiplayer 6DOF space combat & FPV racing game.
- **Engine:** Godot **4.7.2** (Forward+, Jolt Physics, D3D12 renderer).
- **Language:** Strictly typed **GDScript** (and C++/GDExtension where already present).
- **Networking:** Dual transport — **Steamworks P2P** (`SteamMultiplayerPeer`) and **ENet** (`ENetMultiplayerPeer` on port `7777/UDP`).
- **Base Version:** `v2.5` (scaling to `v3.0`).
- **Backend / Infra (Phase 4):** Ubuntu Server + Kubernetes (`PostgreSQL`, `FastAPI`, `Cloudflare Tunnel`).

## 2. Mandatory Coding & Architecture Rules

### 2.1. Strict Typing (Godot 4.7.2)

- Every variable, function parameter, and return type **must** have an explicit type annotation (e.g., `var speed: float = 100.0`, `func get_target() -> BaseShip:`).
- Always cast enums explicitly using the `as` operator when required by Godot 4.7 strict typing.
- Keep scripts clean of parser warnings, unused variables, and untyped `Variant` leaks.

### 2.2. Doll-Controller Pattern

- **`Entities/Ship/BaseShip.gd` (Doll):** Owns 6DOF physics, weapons, sensors, shields, hull, boost, and replicated state (`spotted_timer`, `ability_cooldown`, `current_mass_penalty`). It must **never** read keyboard, mouse, or gamepad input directly.
- **`Entities/Controllers/PCRig.gd` (Player Controller):** Reads local input, updates camera/FPP VFX, and writes normalized control vectors to `BaseShip`.
- **`Entities/Controllers/AIRig.gd` (AI Controller):** Server-only bot controller using 6DOF navigation, `RayCast3D` obstacle avoidance, and lead-target aiming. Writes the same normalized control vectors to `BaseShip`.

### 2.3. Server Authority

- The Host (`peer_id == 1`) is authoritative for physics, bot AI, auto-turrets, weapon hits, cooldowns, spotting timers (`spotted_timer`), and match state.
- Clients send inputs and receive replicated snapshots/RPCs via `Network/NetworkManager.gd`.
- Bots reserve negative peer IDs (`-1`, `-2`, `-3`, ...) so they never collide with real player peer IDs.

### 2.4. Performance (D3D12 / Jolt)

- **Never** call `find_child()`, `get_nodes_in_group()`, or heavy scene traversals inside `_process`, `_physics_process`, or `_input`. Cache node references in `@onready` or initialization.
- Share meshes and materials for VFX (trails, flares, projectiles) whenever possible.
- Do not render inactive cameras or hidden `SubViewport` nodes in the background.

### 2.5. Case-Sensitive Paths & Headless Compatibility (CI / Linux)

- Always match the exact letter casing of `res://` paths (Windows ignores case, but Linux CI runners and Ubuntu Server fail immediately on case mismatches).
- Keep startup scripts (`SteamManager.gd`, `NetworkManager.gd`) safe under `godot --headless --quit` without a running Steam client (log a warning instead of crashing with a fatal script error).

### 2.6. Research / Telemetry Separation

- Keep thesis/AI data collection strictly isolated inside `Core/TelemetryRecorder.gd` without coupling it into `BaseShip` physics.

## 3. Team Roles & File Ownership (Avoid `.tscn` Conflicts)

Do **not** modify files owned by another role unless explicitly instructed. Build new UI/world elements as **standalone `.tscn` scenes**.

| Role | Scope | Owned Files |
| :--- | :--- | :--- |
| **`p1`** | Core, Combat, Loadout, AI & Backend API | `Entities/Ship/BaseShip.gd`, `Entities/Weapons/HomingMissile.gd`, `Core/ShipArchetype.gd`, `Network/NetworkManager.gd`, new `Entities/Controllers/AIRig.gd`, `Entities/Weapons/AutoTurret.tscn/.gd`, `Core/TelemetryRecorder.gd`, `backend/main.py` |
| **`p2`** | UI, 3D Avionics & HUD | `Core/SettingsManager.gd`, `UI/MainMenu.gd`, `UI/MatchLobbyOverlay.gd`, `UI/FlightHUD.gd/.tscn`, new `UI/RadarSphere3D.tscn/.gd`, `UI/RWRDisplay.tscn/.gd` |
| **`p3`** | Environment, VFX, Maps, Modes & CI/CD | `Entities/Ship/BaseShip.tscn` (VFX), `Entities/Weapons/FlareDecoy.gd`, `Entities/Controllers/PCRig.gd` (VFX), `Assets/Shaders/space_sky.gdshader`, `Core/ArenaGenerator.gd`, `Entities/Course/FPVGate.gd`, `Scenes/TestArena.gd/.tscn`, `.github/workflows/ci.yml`, `deploy/k8s/*.yaml` |

**Data Contract:** `p1` exposes state fields on `BaseShip.gd` (`spotted_timer`, `ability_cooldown`, `current_mass_penalty`); `p2` and `p3` only read them.

## 4. Git Workflow & CI Validation

- **`main`:** Stable milestones only (`v2.5`, `v3.0`).
- **`beta`:** Main integration branch (must always pass CI).
- **Feature branches:** Branch from updated `beta` using `feat/p1-<task>`, `feat/p2-<task>`, or `feat/p3-<task>`.
- **CI Check:** Every PR to `beta` runs `.github/workflows/ci.yml` (`godot --headless --path . --import` and `--quit`).

## 5. Agent Editing Guidelines

- Prefer minimal, focused edits scoped to the current task/branch.
- Never rewrite or reformat unrelated `.tscn` files (Godot scene files are prone to merge conflicts).
- When adding new input actions or settings, update `Core/SettingsManager.gd` cleanly with default bindings.
- Always explain which files were changed and flag any cross-role contract updates.