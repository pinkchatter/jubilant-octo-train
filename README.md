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
- Items can be dropped and picked up again.

### Step 3: the railcar and the Dry Flats

- The **railcar** waits on the track behind you. Climb aboard by the steps at
  its back, or jump onto the deck.
- It starts with 65% fuel. Look at the glowing **firebox** and press E to burn
  a coal (+25%) or a plank (+10%).
- The **throttle** lever on the right sets it going and stops it. The
  **reverser** on the left switches between forward and reverse while stopped.
- You can walk, jump and drop items on the moving railcar. The throttle stays
  set when you leave the controls.
- Fuel burns as you go: a full tank lasts 4 km and **Station 2 is 3 km away**,
  so the starting fuel is not quite enough.
- The track is different every run. On the way there are **rubble piles** that
  stop the railcar until you dig them away with the shovel, **buried caches**
  marked by a red rag that hold money, **barns** with planks and a **wrecked
  cart** with coal.
- The fog closes in 150 m from the track and turns you back.
- **Station 2** has a store that also sells revolvers ($90) and ammo ($15).
  The line ends there for now.

### Step 4: combat, enemies and bounties

- The Dry Flats now have husks, fog wolves and an alpha wolf. They hear the
  railcar, chase and attack; the wolves keep away from a lit torch.
- Left mouse uses the selected item: shovel and hatchet swings, a wide sword
  sweep, torch fire, or a revolver shot. R reloads. Bandages restore health.
- Husks and fog wolves drop coins. The alpha leaves a body worth $30.
- Carry the body to the flatbed, use rope to tie it down, and deliver it to
  the yellow bounty square at either station. The bounty office pays and
  drops a money bag. Loose bodies slide off in fast curves.
- Health is shown at bottom-left. If you die, Enter returns you to the lobby.

The next zones and enemy types are not in yet. There is no sound.

## Controls

| Action | Key |
| --- | --- |
| Move | W A S D or arrow keys |
| Look | Mouse |
| Jump | Space |
| Sprint (uses stamina) | Shift |
| Interact: pick up, buy, dig, load fuel, pull a lever | E
| Use held item: swing, shoot, heal, tie cargo | Left mouse
| Reload the revolver | R
| Health | Bottom-left |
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

To start at Station 1 without going through the lobby, run the scene
`res://run/leg.tscn`.

## Tests

The game is covered by end-to-end checks that play it through simulated
input: the lobby and portals, the store and hotbar, boarding and driving the
railcar, rubble, caches, combat, enemy AI, healing, reloading, carrying and
selling bodies, death, and a whole trip from Station 1 to Station 2. Rule
checks cover the portals, inventory, store, track generator, and enemy spawns.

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
| `run/` | A leg of a run: two stations and the zone of track between them |
| `rail/` | Track geometry, the track generator and the rails |
| `railcar/` | The railcar: driving, fuel, carrying its riders |
| `station/` | Stations, stores, and the bounty office |
| `zone/` | Zone scenery and points of interest: rubble, caches, barns |
| `ui/` | HUD (wallet, hotbar, prompts, driving readout), pause menu, shared UI styling |
| `world/` | Greybox geometry helpers, ground, props, interactable objects, sky and fog |
| `tests/` | Headless end-to-end checks and screenshot capture |

## Roadmap

1. **Lobby** (done)
2. **Station 1, shop and money** (done)
3. **Railcar, fuel and the first stretch of track** (done)
4. **Combat, enemies, bodies and bounties** (done)
5. Zones 2-5, bosses and the day/night cycle
6. Online multiplayer
