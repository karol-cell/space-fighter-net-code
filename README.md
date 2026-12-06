# SpaceFighter_NetCode

A 3D first-person space combat multiplayer prototype built in **Godot 4.7** (**Forward+**, **Jolt Physics**) using strictly typed GDScript.

## Overview
- **Architecture:** Strict **Doll-Controller** separation (`BaseShip` handles 6DOF flight physics, weapons, and health/shields without reading hardware `Input`; `PCRig` reads PC/gamepad input and sends normalized commands).
- **Networking:** Dual-Transport Listen Server model:
  - **SteamWORKS (GodotSteam):** Public P2P lobbies, Steam invites, and nicknames for internet play.
  - **Local ENet:** Direct IP (port `7777`) for LAN, Radmin VPN, or local single-PC multi-instance testing.
- **Game Mode:** Free-for-All Deathmatch.

---

## Steam Integration
This project uses **GodotSteam GDExtension**. 
- To run with Steam, ensure the Steam client is open. 
- The project uses AppID `480` (Spacewar) for testing.
- Steam features (lobbies, nicknames) will automatically disable if Steam is not running, falling back to Local ENet mode.

---

## Controls

All `InputMap` actions use a `0.15` deadzone with dual **Keyboard + Mouse** and **Xbox Controller** bindings:

| Action / Function | Keyboard + Mouse | Xbox Controller |
| :--- | :--- | :--- |
| **Pitch Up / Down** | Mouse Y / `Up` & `Down` Arrows | Right Stick Y (Inverted: Down=Up) |
| **Yaw Left / Right** | Mouse X / `Left` & `Right` Arrows | Left Stick X |
| **Roll Left / Right** | `Q` / `E` | Right Stick X |
| **Thrust Forward / Back** | `W` / `S` | Left Stick Y |
| **Strafe Left / Right** | `A` / `D` | Left / Right Bumpers or D-Pad |
| **Strafe Up / Down** | `Space` / `Ctrl` | `D-Pad Up` (or `L3`) / `D-Pad Down` (or `B`) |
| **Fire Primary** | `Left Mouse Button` | `RT` (Right Trigger) |
| **Boost** | `Left Shift` | `LT` (Left Trigger) or `A` |
| **Toggle Mouse Flight** | `M` | — |
| **Toggle Mouse Capture** | `Escape` | — |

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
├── Core/                  # Match rules, game state, shared types/constants
├── Entities/
│   ├── Controllers/       # Input/AI/VR rigs (PCRig.gd)
│   └── Ship/              # Ship doll scene & script (BaseShip.tscn, BaseShip.gd)
├── Network/               # SteamManager.gd & NetworkManager.gd
├── Scenes/                # Playable 3D arenas (TestArena.tscn)
├── UI/                    # Menus and HUD (MainMenu.*, FlightHUD.*)
├── .clinerules            # Project architecture & coding rules
├── ARCHITECTURE.md        # Technical map of scripts, scenes, and RPCs
├── README.md              # Project overview and controls
├── steam_appid.txt        # Steam AppID (480)
└── project.godot          # Engine, input map, autoload, and physics config
```
