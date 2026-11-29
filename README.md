# Cinder Line

A first-person co-op rail survival game made with Godot 4. This repository is
built step by step; the full design is in [docs/DESIGN.md](docs/DESIGN.md).

## What is playable now

### Step 1: the lobby

- You spawn in the town square of **Dusthaven Junction** and can run, jump and
  look around straight away.
- Eight locked houses, a clock tower showing your system time, street lamps
  and a fence around the area. Houses cannot be entered yet.
- A short staircase leads up to a roofed platform with **four portals in a row**.
- The first player to step into a portal picks the party size (1 to 4). Inside
  a portal you cannot walk out: use the **Leave** button at the top of the screen.
- A full party starts a countdown and the run begins at **Station 1**.

Single-player only for now. A party larger than one never fills up, so the
portal owner gets a **Start now** button.

### Step 2: Station 1, the store and money

- You arrive holding a **stone shovel**, with an empty wallet.
- A **$50 money bag** waits on the table next to you. Look at it and press E.
- The **general store** sells coal ($15), bandages ($10), torches ($10), rope
  ($10), hatchets ($25) and swords ($60). Look at an item and press E to buy it.
- You carry four slots. Coal and bandages stack up to four in one slot.
- The **railcar** behind you starts with 65% fuel. Carry coal to its glowing
  firebox and press E: each coal adds 25%.
- Items can be dropped and picked up again.

Not in yet: the items cannot be used (no swinging, healing or torchlight), and
the railcar does not move. Those arrive with combat and the track. The way
back to the lobby is in the Esc menu.

## Controls

| Action | Key |
| --- | --- |
| Move | W A S D or arrow keys |
| Look | Mouse |
| Jump | Space |
| Sprint (uses stamina) | Shift |
| Interact: pick up, buy, load fuel | E |
| Choose item | 1-4 or mouse wheel |
| Drop the held item | G |
| Menu: sensitivity, field of view, fullscreen, return to lobby, quit | Esc |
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

The game is covered by end-to-end checks that drive it through simulated
input (walking, jumping, the stairs, fences, doors, the portal flow, the money
bag, buying, the hotbar, dropping items, fuelling and the pause menu), plus
rule checks for the portals, the inventory and the store:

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
| `core/` | Autoloads (input bindings, settings, scene flow and pause) and the run state: wallets, inventories, fuel |
| `player/` | First-person character controller |
| `items/` | Item definitions, inventory, world pickups and money bags |
| `lobby/` | Dusthaven Junction, the party portals and their UI |
| `station/` | Station 1 and its store |
| `railcar/` | The railcar, its firebox and fuel gauge |
| `ui/` | HUD (wallet, hotbar, prompts), pause menu, shared UI styling |
| `world/` | Greybox geometry helpers, props, track, interactable objects, sky and fog |
| `tests/` | Headless end-to-end checks and screenshot capture |

## Roadmap

1. **Lobby** (done)
2. **Station 1, shop and money** (done)
3. Railcar, fuel and the first stretch of track
4. Combat, enemies, bodies and bounties
5. Zones 2-5, bosses and the day/night cycle
6. Online multiplayer
