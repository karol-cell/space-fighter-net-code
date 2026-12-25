# SpaceFighter_NetCode

A 3D first- and third-person 6DOF space combat & FPV racing multiplayer game built in **Godot 4.7.2** (**Forward+**, **Jolt Physics**, **D3D12**) using strictly typed GDScript.

## Key Features
- **Doll-Controller Architecture:** Strict separation between `BaseShip` (high-inertia 6DOF physics, weapons, shields/hull, dynamic lighting, and VFX without reading hardware `Input`) and controllers (`PCRig` for mouse/keyboard & FPV Mode 2 gamepad; extensible to `AIRig`).
- **High-Inertia 6DOF Flight & Ship Classes:** Momentum-preserving space flight where lateral drift damping and rotational response scale with each ship's agility and mass:
  - **Interceptor (Tier 1):** Ultra-agile dogfighter (`75 HP / 75 SHD`, `1` missile) — sharpest turn response and fastest drift recovery.
  - **Striker (Tier 1):** High-speed sprinter (`75 HP / 75 SHD`, `1` missile) — highest top speed (`166+ m/s` on boost) with wide, high-momentum arcs.
  - **Bastion (Tier 1):** Heavy armored gunship (`140 HP / 140 SHD`, `2` missiles) — heavy inertia requiring earlier turn setup and active counter-thrust.
- **Combat & Sequential Countermeasures:**
  - **Primary Cannons:** `780 m` range, `650 m/s` plasma bolts with ionized wake lines and dynamic muzzle/impact lighting.
  - **Homing Missiles:** Center-reticle lock-on (`142.5 m/s`) applying blast damage and a 5-second `50%` propulsion slowdown.
  - **Sequential Flare Burst (`5 x 2`):** Deploying countermeasures launches `2` flares every `0.5 s` five times (`10` decoys total, `20 s` recharge), repeatedly breaking locks; each decoy burns with dynamic light for `5 s` and leaves a `12.5 s` lingering smoke trail.
- **Speed & Space Visuals:** 12-second dissipating engine trails, acceleration-reactive engine lighting, subtle peripheral speed streaks kicking in above `90 m/s` (increasing in frequency with velocity), and a multi-layered procedural nebula/HDR starfield sky.
- **Dual-Transport Listen Server Networking:**
  - **Steamworks (GodotSteam):** Public P2P lobbies (`AppID 480`), friend invites, and Steam nicknames.
  - **Local ENet:** Direct IP (`port 7777`) for LAN, VPN, or multi-instance local testing.
- **Game Modes:**
  - **RACE:** Deterministically generated 1.4 km spherical arena with a protected 42 m Spawn Sphere, 120–150 cratered moons, outer `CHECKPOINT` gates, inner `SHIELD` / `HEALTH` / `FLARES` / `MISSILE` power-up gates, and equalized 6-checkpoint routes.
  - **DEATHMATCH:** Procedurally generated 2-sphere combat arena (inner moon & power-up sphere + outer 16-point inward spawn shell) with pre-match lobby briefing, Host session settings, synchronized `FIGHT!` countdown, 3-second spawn protection, live match timer, kill/time victory standings, and ship-selectable respawn lobby.
  - **TEST ENVIRONMENT:** Dedicated gate showcase, moon-maneuvering cluster, 9 ship practice dummies (`3x Interceptor`, `3x Striker`, `3x Bastion` with auto-respawn), and 120 m missile-lock practice turret.

---

## Controls

All flight and combat bindings support independent **Keyboard + Mouse** and **Controller (FPV Mode 2)** slots and can be rebound in **Settings** (`user://settings.cfg`). Graphics settings (`Windowed / Fullscreen / Borderless`, resolution presets, and FPS cap up to `360 FPS` or `UNLIMITED` with V-Sync disabled for `>240 FPS`) are staged and confirmed via **APPLY**.

| Action / Function | Keyboard + Mouse (Default) | Xbox Controller (Default) |
| :--- | :--- | :--- |
| **Pitch Up / Down** | Virtual Mouse Y / `Up` & `Down` Arrows | Right Stick Y |
| **Yaw Left / Right** | Virtual Mouse X / `Left` & `Right` Arrows | Left Stick X |
| **Roll Left / Right** | `Q` / `E` | Right Stick X |
| **Thrust Forward / Back** | `W` / `S` | Left Stick Y |
| **Strafe Left / Right** | `A` / `D` | D-Pad Left / Right |
| **Strafe Up / Down** | `Space` / `Ctrl` | D-Pad Up / D-Pad Down |
| **Fire Primary / Launch Missile** | `Left Mouse Button` | `RT` |
| **Toggle Cannons / Homing Missile** | `Tab` | `LB` |
| **Deploy Flare Burst (`5 x 2`)** | `F` | `RB` |
| **Boost** | `Left Shift` | `A` |
| **Toggle Cockpit / Chase Camera** | `V` | `Y` |
| **Toggle Mouse Flight** | `M` | — |
| **Apply 25 Test Damage** | `K` | — |
| **Pause / Settings Menu** | `Escape` | `Start / Menu` |

### Troubleshooting: Gamepad Not Responding with Steam Running
If Steam intercepts your controller as desktop mouse/keyboard input while `GodotSteam` is active:
1. Open `Steam -> Settings -> Controller -> Desktop Layout -> Edit` and disable **Use Steam Input translation**.
2. In your Steam Library, open `Spacewar (AppID 480) -> Properties -> Controller` and select **Disable Steam Input**.

---

## Quickstart

### 1. Steam P2P (Internet)
1. Launch the Steam client, then start the game.
2. Open **PLAY**, choose a game mode (`RACE`, `TEST ENVIRONMENT`, or `DEATHMATCH`), and click **HOST STEAM LOBBY** (or select an active lobby from the browser and click **JOIN**).
3. Select your ship in the pre-match lobby and press **READY**.

### 2. Local / LAN (`127.0.0.1:7777`)
1. In Godot Editor, open **Debug -> Customize Run Instances...** and enable **2** instances.
2. On Instance 1: open **PLAY** and click **LOCAL HOST**.
3. On Instance 2: open **PLAY**, enter `127.0.0.1` (or host LAN/VPN IP), and click **JOIN LAN SERVER**.

---

## Folder Layout

```text
space-fighter-net-code/
├── addons/                # GodotSteam GDExtension
├── Assets/                # GLB models (ships, moon, gate) and sky/shield/vignette shaders
├── Core/                  # SettingsManager, ShipArchetype catalog, ArenaGenerator, SpawnHub
├── Entities/
│   ├── Controllers/       # PCRig input & cockpit speed VFX controller
│   ├── Course/            # FPVGate scenes and power-up / checkpoint logic
│   ├── Ship/              # BaseShip 6DOF doll scene & script
│   └── Weapons/           # HomingMissile, FlareDecoy, and TargetDummy
├── Network/               # SteamManager & NetworkManager dual-transport Listen Server
├── Scenes/                # TestArena & StationRing 3D scenes
├── UI/                    # MainMenu, SettingsMenu, MatchLobbyOverlay, PauseOverlay, FlightHUD
├── ARCHITECTURE.md        # Technical map of scripts, scenes, physics, and RPCs
├── README.md              # Project overview, controls, and quickstart
├── export_presets.cfg     # Windows Desktop export configuration
├── steam_appid.txt        # Steam AppID (480)
└── project.godot          # Engine, input map, autoload, Jolt, and D3D12 config
```
