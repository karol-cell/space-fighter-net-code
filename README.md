# SpaceFighter_NetCode

A 3D first-person space combat multiplayer prototype built in **Godot 4.7** (**Forward+**, **Jolt Physics**) using strictly typed GDScript.

## Overview
- **Architecture:** Strict **Doll-Controller** separation (`BaseShip` handles 6DOF flight physics, weapons, and health/shields without reading hardware `Input`; `PCRig` reads PC/gamepad input and sends normalized commands).
- **Networking:** Dual-Transport Listen Server model:
  - **SteamWORKS (GodotSteam):** Public P2P lobbies, Steam invites, and nicknames for internet play.
  - **Local ENet:** Direct IP (port `7777`) for LAN, Radmin VPN, or local single-PC multi-instance testing.
- **Game modes:** Hosting locally or through Steam opens a mode selector. **TEST ENVIRONMENT** provides Deathmatch-style combat, separated gate and moon-maneuvering zones, and target practice; **RACE** generates a spherical arena with a spawn sphere, normalized moons, power-up gates, and checkpoints.
- **Ship selection:** Choose among three imported ship models in the main menu; the selection is saved in `user://settings.cfg` and synced to peers when the arena ship is initialized. Camera, thruster effects, and lasers use per-ship `Marker3D` mounts.
- **Per-player ships:** Each connected peer gets a separate ship. The server owns ship physics; only the local controller for a ship's `owner_peer_id` can submit its input. Reliable ship snapshots support arena-ready handshakes and late joins.
- **FPV course gates:** White `PATH` gates mark the route, blue `SHIELD` gates restore shields, red `HEALTH` gates repair hull, green `FLARES` gates instantly recharge countermeasures, and purple `CUSTOM` gates provide an extensible color option.

---

## Steam Integration
This project uses **GodotSteam GDExtension**. 
- To run with Steam, ensure the Steam client is open. 
- The project uses AppID `480` (Spacewar) for testing.
- Steam features (lobbies, nicknames) will automatically disable if Steam is not running, falling back to Local ENet mode.

---

### Gamepad Controls (FPV Mode 2)
* **Left Stick:** Throttle (Up/Down) & Yaw (Left/Right)
* **Right Stick:** Pitch (Up/Down) & Roll (Left/Right)
* **Menus:** D-pad or Left Stick (0.4 deadzone) to navigate, **A** to select, **B** to go back, **LB/RB** to cycle ships, and **Start/Menu** to pause or resume.
* Axis inversion, deadzone, sensitivity, and expo can be adjusted in **Settings** (Main Menu or `Esc` in-game).

#### Troubleshooting: Gamepad Not Responding with Steam Running
If Steam intercepts your controller as a mouse/keyboard while `GodotSteam` is active, disable **Steam Input** for the desktop and test app:
1. **Desktop Layout:** Open `Steam → Settings → Controller → Desktop Layout → Edit` and turn **off** *Use Steam Input translation*.
2. **Spacewar (AppID 480):** In your Steam Library, open `Spacewar → Properties → Controller` and set the override to **Disable Steam Input**.

---

## Controls

Flight and combat `InputMap` actions use a `0.15` deadzone with dual **Keyboard + Mouse** and **Xbox Controller** bindings. UI directional actions use a `0.4` deadzone for the left stick and apply to every connected joypad; D-pad navigation is unchanged:

The gamepad layout is **FPV Mode 2**: the left stick controls throttle and yaw; the right stick controls pitch and roll. Mouse flight uses a virtual stick: mouse motion deflects the stick, then it springs back toward center using the configured deadzone, response curve, and return rate.

| Action / Function | Keyboard + Mouse | Xbox Controller |
| :--- | :--- | :--- |
| **Pitch Up / Down** | Virtual mouse Y / `Up` & `Down` Arrows | Right Stick Y |
| **Yaw Left / Right** | Virtual mouse X / `Left` & `Right` Arrows | Left Stick X |
| **Roll Left / Right** | `Q` / `E` | Right Stick X |
| **Thrust Forward / Back** | `W` / `S` | Left Stick Y |
| **Strafe Left / Right** | `A` / `D` | D-Pad Left / Right |
| **Strafe Up / Down** | `Space` / `Ctrl` | `D-Pad Up` (or `L3`) / D-Pad Down |
| **Fire Primary** | `Left Mouse Button` | `RT` (Right Trigger) |
| **Boost** | `Left Shift` | `LT` (Left Trigger) or `A` |
| **Toggle Primary / Homing Missile** | `Tab` | `LB` |
| **Deploy Flares** | `F` | `RB` |
| **Toggle Mouse Flight** | `M` | — |
| **Apply 25 Test Damage** | `K` | — |
| **Pause / release mouse** | `Escape` | `Start / Menu` |
| **Menu select / back** | `Enter / Space` / `Escape` | `A` / `B` |
| **Menu navigation** | Arrow keys | D-pad / Left Stick |
| **Cycle ship** | Select Ship control | `LB` / `RB` |
| **Re-capture mouse** | Left click | — |

Use **Settings** from the main menu or the in-game pause menu to adjust and persist steering, display, and camera-shake settings in `user://settings.cfg`. Select **Return to Lobby** in the pause menu to disconnect from the active ENet or Steam session and return to the main menu.

Choose **Ship 1 - Red Panda**, **Ship 2 - Flamingo**, or **Ship 3 - Frog** with the **Select Ship** control on the main menu. In the test environment, green Flares gates instantly recharge the 20-second countermeasure and all power-up gates recharge after 10 seconds. The missile-lock beacon only engages inside the red, labeled 120 m **MISSILE LOCK TEST ZONE** at the far target range. Switch to Homing Missile mode with `Tab` / `LB`, keep a target inside the center lock square for three seconds, then fire; deploy flares with `F` / `RB` to break incoming tracking. `B` remains the menu-back button in menus.

---

## Quickstart Guide

### 1. Run with Steam (Internet Play)
1. Ensure Steam is running.
2. Launch the game.
3. Click **Host Steam Lobby** to create a public lobby.
4. Friends can find the lobby via **Refresh Lobbies** or you can use **Invite Friends** to open the Steam overlay.

### 2. Run Local / Dev Test (`127.0.0.1`)
1. In the Godot editor, open **Debug → Customize Run Instances...** and enable **2** instances.
2. On **Instance 1**: Click **LOCAL HOST (Port 7777)**.
3. On **Instance 2**: Click **LOCAL JOIN** (IP `127.0.0.1`).

### 3. Host / Join Over Radmin VPN or Hamachi
1. Ensure all players are on the same virtual network.
2. **Host:** Click **LOCAL HOST (Port 7777)**.
3. **Clients:** Enter the host's virtual IPv4 and click **LOCAL JOIN**.

---

## Folder Layout

```text
space-fighter-net-code/
├── Assets/                # Meshes, textures, materials, shaders, audio, VFX
├── Core/                  # Shared settings manager and game-wide utilities
├── Entities/
│   ├── Controllers/       # Input/AI/VR rigs (PCRig.gd)
│   ├── Course/            # FPV gates and course interactions
│   ├── Ship/              # Ship doll scene & script (BaseShip.tscn, BaseShip.gd)
│   └── Weapons/           # Homing missiles and damageable test targets
├── Network/               # SteamManager.gd & NetworkManager.gd
├── Scenes/                # Playable 3D arenas (TestArena.tscn)
├── UI/                    # Main menu, settings/pause overlays, and flight HUD
├── .clinerules            # Project architecture & coding rules
├── ARCHITECTURE.md        # Technical map of scripts, scenes, and RPCs
├── README.md              # Project overview and controls
├── steam_appid.txt        # Steam AppID (480)
└── project.godot          # Engine, input map, autoload, and physics config
```
