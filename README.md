# Cinder Line

A first-person co-op rail survival game made with Godot 4. This repository is
built step by step; the full design is in [docs/DESIGN.md](docs/DESIGN.md).

## What is playable now (step 1: the lobby)

- You spawn in the town square of **Dusthaven Junction** and can run, jump and
  look around straight away.
- Eight locked houses, a clock tower showing your system time, street lamps
  and a fence around the area. Houses cannot be entered yet.
- A short staircase leads up to a roofed platform with **four portals in a row**.
- The first player to step into a portal picks the party size (1 to 4). Inside
  a portal you cannot walk out: use the **Leave** button at the top of the screen.
- A full party starts a countdown and the run begins at **Station 1**, which is
  a placeholder until the next step. Its door leads back to the lobby.

Single-player only for now. A party larger than one never fills up, so the
portal owner gets a **Start now** button.

## Controls

| Action | Key |
| --- | --- |
| Move | W A S D or arrow keys |
| Look | Mouse |
| Jump | Space |
| Sprint (uses stamina) | Shift |
| Interact | E |
| Menu: sensitivity, field of view, fullscreen, quit | Esc |
| Fullscreen | F11 |
| In a portal: pick size / start now / leave | 1-4 / Enter / L |
| In a portal: look around | Hold right mouse button |

## Running it

Open the folder with **Godot 4.7** (standard build, no .NET needed) and press
F5, or run it from a terminal:

```
godot --path .
```

## Tests

The lobby is covered by end-to-end checks that drive the real game through
simulated input (walking, jumping, the stairs, fences, doors, the portal flow
and the pause menu):

```
godot --headless --path . --import
godot --headless --fixed-fps 60 --path . res://tests/test_runner.tscn
```

`tests/capture.tscn` renders reference screenshots of the same flow; see the
comment at the top of `tests/capture.gd`.

## Building the executables

With the Godot 4.7 export templates installed:

```
godot --headless --path . --export-release "Windows Desktop" builds/windows/CinderLine.exe
godot --headless --path . --export-release "Linux" builds/linux/CinderLine.x86_64
```

## Project layout

| Folder | Contents |
| --- | --- |
| `core/` | Autoloads: input bindings, settings, scene flow and pause |
| `player/` | First-person character controller |
| `lobby/` | Dusthaven Junction, the party portals and their UI |
| `station/` | Station 1 (placeholder) |
| `ui/` | HUD, pause menu, shared UI styling |
| `world/` | Greybox geometry helpers, interactable objects, sky and fog |
| `tests/` | Headless end-to-end checks and screenshot capture |

## Roadmap

1. **Lobby** (done)
2. Station 1, shop and money
3. Railcar, fuel and the first stretch of track
4. Combat, enemies, bodies and bounties
5. Zones 2-5, bosses and the day/night cycle
6. Online multiplayer
