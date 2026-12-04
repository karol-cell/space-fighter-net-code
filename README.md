# SpaceFighter_NetCode

A 3D first-person space combat multiplayer prototype built in **Godot 4.7** (**Forward+**, **Jolt Physics**) using strictly typed GDScript.

## Overview
- **Architecture:** Strict **Doll-Controller** separation (`BaseShip` handles 6DOF flight physics, weapons, and health/shields without reading hardware `Input`; `PCRig` reads PC/gamepad input and sends normalized commands). This keeps the ship decoupled so a future `VRRig` can drop in cleanly.
- **Networking:** Server-Authoritative **Listen Server** using `ENetMultiplayerPeer` on default UDP port **`7777`**, designed for direct IP connections over LAN, **Radmin VPN**, or **Hamachi**.
- **Game Mode:** Free-for-All Deathmatch (in progress).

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

### 1. Run Locally
1. Open `project.godot` in **Godot 4.7+**.
2. Press **Play (`F5`)** to launch the main scene (`res://UI/MainMenu.tscn`).
3. Click **HOST GAME (Port 7777)** to start a Listen Server and load `Scenes/TestArena.tscn`.

### 2. Test Two Instances on One Machine (`127.0.0.1`)
1. In the Godot editor, open **Debug → Customize Run Instances...** and enable **2** instances (or run a second exported/editor instance).
2. On **Instance 1 (Host)**: Click **HOST GAME (Port 7777)**.
3. On **Instance 2 (Client)**: Leave the IP field at `127.0.0.1` and click **JOIN GAME**.

### 3. Host / Join Over Radmin VPN or Hamachi
1. Ensure all players are connected to the same **Radmin VPN** or **Hamachi** virtual network.
2. **Host:** Allow UDP port `7777` through the OS firewall if prompted, launch the game, and click **HOST GAME (Port 7777)**. Share your virtual LAN IPv4 address (from Radmin VPN / Hamachi) with friends.
3. **Clients:** Launch the game, type the host's virtual LAN IPv4 address into the IP field, and click **JOIN GAME**.

---

## Folder Layout

```text
space-fighter-net-code/
├── Assets/                # Meshes, textures, materials, shaders, audio, VFX
├── Core/                  # Match rules, game state, shared types/constants
├── Entities/
│   ├── Controllers/       # Input/AI/VR rigs (PCRig.gd)
│   └── Ship/              # Ship doll scene & script (BaseShip.tscn, BaseShip.gd)
├── Network/               # ENet session & peer management (NetworkManager.gd)
├── Scenes/                # Playable 3D arenas (TestArena.tscn)
├── UI/                    # Menus and HUD (MainMenu.*, FlightHUD.*)
├── .clinerules            # Project architecture & coding rules
├── ARCHITECTURE.md        # Technical map of scripts, scenes, and RPCs
└── project.godot          # Engine, input map, autoload, and physics config
```
