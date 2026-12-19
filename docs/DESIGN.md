# FMG Things in the Dark: design

A growing collection of horror entities from pop culture (creatures, monsters, people) that you run into
in the world much as you run into zombies. Each entity has its own rules and its own decision making;
they are not buffed zombies.

Mod ID: `FMGThingsInTheDark`. Build 42, Lua only, shipped through the Steam Workshop, multiplayer first
(the owner's PineHosting dedicated server).

## 1. How entities are built

### Reskinned zombies, not a new Java class
Explored 2026-12-19. The game's characters are a fixed Java family (`IsoGameCharacter` → `IsoZombie`,
`IsoPlayer` → `IsoAnimal`). Only players, zombies, animals and vehicles are wired for multiplayer sync.
The old NPC classes (`IsoSurvivor`, `SurvivorFactory`) are dead code. Even the developers built B42
animals on top of `IsoPlayer` instead of making a new class. A new class would need a Java loader
(ZombieBuddy) installed by every player and the server, and we'd have to rebuild drawing, movement,
saving and network sync ourselves. It would also break on every game update. So every awake entity is a
zombie with its own look and its own brain.

### Asleep and awake
Each entity has two forms:
- **Asleep**: a cheap world object or marker (for the Angel: its statue). No code runs for it.
- **Awake**: a reskinned zombie with a small state machine (its "brain"). Only awake entities are
  updated, so 50 sleeping entities across the map cost nothing.

Bandits gets slow because it checks every zombie, every update, to keep its NPCs in line. We only look
after the few entities that are awake. The per-zombie update event is cheap for ordinary zombies: one
lookup, then it returns.

### Shared framework (built once, used by every entity)
- **Registry**: each entity type registers its asleep form, awake look, brain and settings.
- **Spawn-point finder**: as each piece of the map loads, check the squares for the entity's marker
  object and remember where they are (global mod data, server side).
- **Wake / sleep swap**: replace the marker with the zombie, and the reverse. Remember where each
  entity came from.
- **Brain runner**: ticks each awake entity's state machine on the server, at a fixed rate.
- **Damage rules**: per entity (immune, reduced, normal).
- **Proximity audio**: per-entity sound loops whose volume follows the distance to the nearest
  player (client side).
- **Sandbox options**: per-entity switch on/off, plus tuning values.

The server decides. Clients report only what only they can know (what their player can see) and play
the effects.

## 2. Entity #1: Weeping Angel

### Spawn points
- Vanilla's female angel statues on the map are the Angels' spawn points.
  Candidate tile: `location_entertainment_gallery_02_52` ("Female Statue", stone, picked up with a
  hammer). **Not yet confirmed**: the owner checks the tile name in-game in debug mode.
- Every statue of that tile is an Angel. More can't be added except by placing a carried statue
  (below).

### Waking
- The statue wakes as soon as it is inside any player's vision (the game's own view cone and line of
  sight, the same check vanilla farming and foraging use).
- **No cooldown**: there are few spawn points, so it can wake again the moment someone else sees it.

### Hunting
- It always hunts the **closest player**, chosen again on every brain tick.
- **Frozen while seen**: if any player can see its square, it doesn't move (it holds its pose). When
  no one sees it, it moves toward its target.
- **Can't be killed**: all damage is cancelled.

### The grab
- When it reaches its target, the player is teleported to a **random dry spot anywhere on the map**
  (never water). It can be the middle of nowhere; that's the risk.
- Hunger and thirst are set to **very hungry** and **very thirsty**.
- **Arrival protection**: zombies ignore the player while they stand still after landing. Once they
  move, protection lasts **5 more seconds**, then ends. Mirror how vanilla login protection works.
- The Angel then returns to its spawn point as a statue, asleep.

### Mirror trap
- Mirrors on **all 4 sides** (north, east, south and west neighbouring squares) freeze it, using any of
  vanilla's 5 movable mirrors (Small, SmallWide, Large, Tall, Wood).
- It stays frozen **as long as all 4 mirrors stay in place**. Remove one and it's free.

### The statue as an object
- **Can't be destroyed** (no sledgehammer, no disassemble).
- **Can be picked up** (vanilla hammer pick-up). Placing it anywhere else wakes it at once, since the
  player who places it is looking at it. That spot becomes its new home (the spawn point moves with it).

### Sound
- A looping ominous sound plus faint, faded screams. Both get louder as the Angel gets closer to the
  listening player.
- Prefer vanilla horror or danger music if it can be called by name (vanilla music sits inside FMOD
  banks; to check). Otherwise add royalty-free or public-domain sounds.

### Name and rights
Called "Weeping Angels" (owner's choice, 2026-12-19). The name belongs to the BBC (Doctor Who); a rights
claim could get the Workshop item removed. Accepted risk.

### Look
The awake Angel must match the statue: a stone-textured 3D model (wings, hood, robe) plus a few frozen
poses (Blender, approved by the owner in the live Blender). The code is built and tested first with a
placeholder look. Ask the owner before making any art.

## 3. Open questions / to verify
- Statue tile name (owner, in-game debug).
- How vanilla login protection makes zombies ignore a player, and whether Lua can use it.
- Which vanilla horror/danger music events can be played by name.
- How Bandits applies its zombie skins and keeps them in sync in multiplayer (reuse what works).
- A safe way to pick a random dry square on a map that isn't loaded where the player lands.
