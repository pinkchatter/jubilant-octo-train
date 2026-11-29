# Cinder Line: game design

Working title. A first-person co-op survival game for 1-4 players, made with
Godot 4.

## Concept

A grey fog has swallowed the railway, and every station past the first has gone
silent. You ride a small steam railcar down the line, stop to loot and fight,
sell what you kill, buy fuel, and try to reach the last station, Terminus. A
full run takes about 50-70 minutes.

## Lobby: Dusthaven Junction

- **Spawn:** you appear in a small town square at dusk and can run, jump and
  look around at once.
- **Town:** locked houses with lit windows, a clock tower, lamp posts, a notice
  board showing the controls, and fences at the edges.
- **Platform:** a short staircase leads up to a roofed platform, like a bus
  stop, with four numbered portals in a row.
- **Portals:** the first player to enter picks the party size (1-4), and others
  walk in to join. A sign above shows "2 / 4 - starting in 8".
- **Leaving:** inside a portal you cannot walk out; a **Leave** button at the
  top of the screen frees you.
- **Start:** a full party triggers a 10-second countdown, then the party is
  teleported to Station 1.

## Start of a run: Station 1

- **Starting kit:** each player has a **stone shovel** and finds a **starter
  money bag ($50)** on the platform.
- **Shovel:** a weak weapon that also digs up buried caches and clears rubble
  from the track.
- **Shop:** goods sit on shelves with price tags; look at one and press E to buy.
- **First choice:** the railcar starts 65% full, which runs out about 400 m
  short of Station 2, so you must buy coal or find fuel on the way, and choose
  what else to afford.

| Item | Price | Effect |
| --- | --- | --- |
| Coal | $15 | +25% of the fuel tank |
| Bandage | $10 | Heals 40 HP, revives a teammate |
| Torch | $10 | Light, 10 damage plus burn, scares wolves, lasts 5 minutes |
| Rope | $10 | Ties one body or crate to the railcar, reusable |
| Hatchet | $25 | 30 damage, fast |
| Medkit (Station 3+) | $35 | Full heal |
| Sword | $60 | 45 damage, wide swing |
| Revolver (Station 2+) | $90 | 50 damage, 6 shots; ammo is $15 for 12 |
| Dynamite (Station 4+) | $40 | Area damage, clears roadblocks |
| Rifle (Station 4+) | $180 | 100 damage, long range |

The player has 100 HP, sprint with stamina, and a 4-slot hotbar.

## Railcar and track

- **Railcar:** an open steam car with a throttle lever (forward, stop, reverse),
  a firebox, a lamp and a flatbed with 4 cargo slots.
- **Fuel:** a full tank covers about 4 km. Coal, wood planks and even bodies can
  be burned, so you choose between selling a body and burning it.
- **Upgrades at stations:** armour plates, a bigger flatbed, a brighter lamp and
  a bigger tank.
- **Track:** 6 stations with 5 gaps of about 3 km each, built from random 200 m
  pieces so every run differs.
- **Along the track:** lootable barns, a church, a mine, buried caches,
  roadblocks, broken rails and ambushes.
- **Day and night:** 8 minutes of day and 4 of night. Nights bring more and
  stronger enemies.

| Zone | Between stations | Theme |
| --- | --- | --- |
| 1 | 1 to 2 | Dry Flats |
| 2 | 2 to 3 | Pinewood |
| 3 | 3 to 4 | The Marsh |
| 4 | 4 to 5 | Mining Ridge |
| 5 | 5 to Terminus | Ashlands |

## Enemies and rewards

Ordinary enemies drop coins when killed. Stronger enemies drop nothing; their
body is the reward. Enemy numbers grow with party size.

| Enemy | Zone | HP | Behaviour | Reward |
| --- | --- | --- | --- | --- |
| Husk | 1+ | 40 | Slow, in groups of 3-6, drawn by noise | $3 |
| Fog Wolf | 1-2 | 30 | Fast packs, afraid of torches | $4 |
| Runner | 2+ | 35 | Sprints and climbs onto the moving railcar | $5 |
| Raider | 2-4 | 60 | Human with club or pistol, steals fuel | $8, sometimes ammo |
| Bloater | 3+ | 80 | Walks up and explodes | $10, no body |
| Marsh Lurker | 3 | 70 | Ambushes from water | $10 |
| Cultist | 4-5 | 60 | Ranged fire, strengthens Husks | $12 |
| **Brute** | 3-5 | 250 | Slow, smashes railcar parts | Body: $60 |
| **Night Stalker** | 3-5, night | 150 | Fast, hides, flees light | Body: $75 |
| **Raider Captain** | Boss, zone 2 | 200 | Holds a roadblock | Body: $80 |
| **The Ferryman** | Boss, zone 3 | 500 | Guards the marsh bridge | Body: $150 |
| **Mine Foreman** | Boss, zone 4 | 700 | Fights in the mine tunnel | Body: $200 |
| **The Conductor** | Final, Terminus | 1200 | Drives the fog train | Ends the run |

## Selling bodies

1. Pick up a body; you move 30% slower and cannot attack while carrying it.
2. Put it on the flatbed and tie it down with rope, or it falls off on curves.
3. At any station, drop it in the yellow bounty square beside the bounty office.
4. The body disappears and a money bag drops out for you to pick up.

## Story, winning and losing

The bosses are former railway staff who now lead the fog's hordes, and the
railway company pays for proof of their deaths. Notes at each station tell what
happened.

You win by reaching Terminus, beating the Conductor and relighting the beacon.
A downed player can be revived with a bandage within 45 seconds. If everyone is
down, the run ends and you return to the lobby.

## Build order

1. Lobby with movement, town, platform and portals.
2. Station 1, shop and money.
3. Railcar, fuel and zone 1 track.
4. Combat, enemies, bodies and bounty.
5. Zones 2-5, bosses and night.
6. Online multiplayer.

## Decisions taken so far

- **Theme:** a fog-cursed frontier railway with simple low-poly art.
- **Online:** single-player first. Game rules are written as requests keyed by
  player id, so a server can own them when online play is added.
- **Money:** personal wallets, $50 per player, with bags that can be dropped for
  teammates.
- **Hotbar:** four slots. Coal, bandages and dynamite stack to four in a slot,
  medkits to two; tools and weapons take a slot each.
- **Sword:** on sale from Station 1, but at $60 it has to be earned first.
- **Driving:** two levers. The throttle is go or stop, and stop also brakes.
  The reverser picks forward or reverse and only moves while the railcar
  stands still. The throttle stays where it is set, so a lone player can leave
  the controls to feed the firebox. Top speed is 12 m/s forward, 6 in reverse.
- **Fuel use:** burned per metre under power, a full tank per 4 km. With an
  empty tank the railcar rolls to a stop and sets off again once it is fed.
- **Track layout:** a leg is 16 pieces of 200 m: a station, 14 zone pieces and
  the next station, 3 km apart. Pieces are straight or 24-degree curves, and
  the track never points more than 48 degrees from its starting direction, so
  it cannot cross itself. The run's seed decides the layout.
- **Zone 1 contents:** every Dry Flats leg has 2 rubble piles on the track, 2
  barns with 2 planks each (10% fuel per plank), a wrecked cart with one coal,
  3 buried caches worth $10 to $25 and a water tower.
- **Shovel work:** rubble takes 3 digs and a cache 2, with the shovel in hand.
  The railcar cannot pass rubble; running into it only stops it.
- **Edge of the world:** the fog thickens from 100 m off the track and holds
  everyone back at 150 m.
- **Being in the way:** the railcar pushes anyone standing on the track ahead
  of it. Stepping off a moving railcar keeps its speed for a moment.
