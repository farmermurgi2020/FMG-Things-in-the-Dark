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
- Vanilla's **Angelic Gravestone** statues on the map are the Angels (confirmed in-game by the owner,
  2026-12-19). One tile per facing: `location_community_cemetary_01_11` (S), `_12` (E), `_13` (N),
  `_14` (W). Note the game's spelling "cemet**a**ry". Moveable, picked up with a **shovel**, weight 400.
- The Angel belongs to the statue, not to the spot: wherever a statue stands is its home.

### Waking
- The statue wakes as soon as it is inside any player's vision (the game's own view cone and line of
  sight, the same check vanilla farming and foraging use).
- **No cooldown**: there are few spawn points, so it can wake again the moment someone else sees it.

### Hunting
- On waking, the **SCREAM** cue plays, then a **30-second countdown**: the gravestone stays whole.
- After the countdown, the next moment nobody sees it, the figure **separates** from its pedestal: the
  home spot shows the **empty pedestal** and the Angel statue starts hunting.
- It always hunts the **closest player**, chosen again on every brain tick. It **sprints** while more than **30 tiles** from its target and walks within
  30 (owner, 2026-12-20; sandbox setting).
- Its look is chosen only when it turns back into a statue after moving unseen (owner, 2026-12-21), measured to its
  target **on the same floor** (owner, 2026-12-20): within **5 tiles** one of the four **menacing poses** (lunge,
  kneel, grab, rising) at random; within **15 tiles** the **reach** statue half the time (hood up, one hand over the
  eyes, the other reaching out), calm otherwise; farther, **calm** (hands over the eyes). Sandbox: CloseTiles,
  ReachTiles, ReachChance. Walking up to a statue you watch never changes it.
- **Frozen while seen**: if any player can see its square, it doesn't move (it holds its pose). When
  no one sees it, it moves toward its target.
- **Seen only when faced** (owner, 2026-12-19): even with Keen Hearing a player can't see it come up behind them.
  Claude: a square counts as seen only if the game shows it to the player and it lies within 90 degrees of where
  the player looks (the game's own view cone is 144 degrees and also marks squares close behind a player).
- **Only a statue** (owner, 2026-12-19): players never see a zombie. While it moves, an invisible, silent zombie
  walks the path for it. The statue never moves on screen: it stays where it was last seen, and the moment a player
  faces the statue or the walker (within 100 degrees of where they look), the walker goes and the statue stands where
  the walker was. Each glance back shows it closer. (Owner, 2026-12-19: replaces the 0.1.4 statue that crept one
  square behind the walker, which players could watch move at the edge of the screen.)
- Every **5 tiles** it moves: the **LOST SOUL** or **DUEL** cue (picked at random).
- When it gets **within 5 tiles** of its target **by moving** (owner, 2026-12-20: not when a player walks up to the
  statue): the **SINISTER CHORD** cue, every time it closes in
  (it plays again after the Angel has been farther than 5 tiles and comes back).
- **Can't be killed**: all damage is cancelled.
- **Who counts** (owner, 2026-12-19): only living players. Animals never count (they are a kind of player in the
  game's code). An admin counts only with invisibility, god mode and ghost mode all off. Players who don't count
  never wake it, never freeze it by looking, aren't hunted and don't keep it awake. Everyone still hears the cues.
- **Range and pathing** (owner, 2026-12-19): while it is out, it hunts the closest player who counts within
  **200 tiles** with normal zombie path finding (doors, stairs). Only when it is **stuck** (blocked by a wall, a
  closed door, no way up or down) does it pass through what blocks it. Players hear its cues grow as it gets closer.
  Claude: stuck = less than 0.3 tiles moved in 2 s while still away from its target; it then moves 1 / 1.5 / 2 tiles
  along the line to its target (or straight to its target's floor when right under or over it), onto a square a
  zombie can stand on. Claude, 0.2.3: longest step first (2, 1.5, 1 tiles; 4 and 3 first when stuck again right
  after passing through); with nothing free on that line, the free square within 3 tiles nearest its goal.
- **Never activated, never there** (owner, 2026-12-19): an Angel nobody has looked at is only its gravestone.
- **Mirror trap holds** (owner, 2026-12-20): once trapped, it stays frozen and turned to the mirror until someone
  removes the mirror or the sandbox time has passed (1 to 7 in-game days, default 1, or never). Once free it can be trapped again by any mirror; only the one
  that held it is ignored for 1 in-game hour so it can get out of its line.
  statue where it was last and moves on once a player within 200 tiles brings the area back. Claude: the game
  loads 13 to 19 chunks of 8 tiles around each player by screen size, at least 48 tiles out, and saves an unloaded
  zombie as a plain one (no mod data). So the Angel turns into its statue whenever no player is within 44 tiles
  (square distance) and at every game save; it moves only inside that range.
- **Tracking out of range** (owner, 2026-12-20, replaces the rule above for players within 100 tiles): while a
  player who counts is within **100 tiles** (sandbox setting), it keeps heading for them even where its area isn't
  loaded, so sprinting away doesn't shake it. Claude: out there it has no zombie or statue; it moves in a straight
  line at 4 tiles a second (sandbox setting) and lands on a free square near where it is once its area loads again.
  Beyond 100 tiles it waits as a statue, as before.
- **Stairs** (owner, 2026-12-19): it never climbs step by step. When its target is on another floor and it reaches a
  staircase, it is at the other end of the flight at once (foot to top landing, or top to foot), one flight at a time. With its target on
  another floor it walks to a staircase (the flight whose walk plus distance from its other end to the target is
  shortest, within 25 tiles), not to the spot under or over the target (owner, 2026-12-20, test WA32). With the
  target inside a building, only that building's flights count (any flight if it has none in range); a flight it
  comes back down from twice is skipped for 60 s (0.2.4, it looped at the house next door).
- **Giving up** (owner, 2026-12-19): when no player who counts is within **200 tiles** (sandbox setting), the
  Angel goes home: its zombie or statue disappears and the gravestone stands whole again. The same happens after a
  grab. A trapped Angel never does this: it stays put until it is free, and its wait starts then (2026-12-25).

### Fear (owner, 2026-12-25)
- An awake Angel within **5 tiles** of a player puts them in **full panic** at once and builds up their **stress** the whole
  time. Farther away the game calms them down at its usual pace. Sandbox: FearTiles (0 = off), FearStress (percent of
  the stress bar per real minute, default 50).
- Claude: counts from waking on (countdown, hunting, frozen, trapped), same floor only, only players who count. A gravestone nobody
  has looked at frightens nobody. Desensitized characters get stress only (the game keeps their panic at zero).

### The grab
Sequence on the caught player's screen:
1. A screen glitch effect, turning into **full static**.
2. Static holds for **5 seconds**. Behind it, **electronic glitch 1-4** and **jumpscare roar 1-4**
   play in a random loop. The teleport happens here, hidden.
3. The player appears **prone** at the new spot; the sounds fade out slowly. Zombies within **2 tiles** of the landing spot are removed (owner, 2026-12-19).

Rules:
- Destination: a **random dry spot anywhere on the map** (never water). It can be the middle of
  nowhere; that's the risk.
- Hunger and thirst are set to **very hungry** and **very thirsty**.
- **Arrival protection**: zombies ignore the player while they stand still after landing. Once they
  move, protection lasts **5 more seconds**, then ends.
- The Angel then returns to its home as a statue, asleep.

### Mirror trap
- **One mirror** is enough (owner, 2026-12-20). Any vanilla mirror counts (wall mirrors, medicine cabinets, dressers with
  a mirror). It traps an Angel that stands where it could see itself (owner's drawing, 2026-12-25): in front of the glass,
  1 tile to each side at 1-2 tiles, 2 at 3-4 tiles, 3 at 5 tiles. Never from beside or behind.
- The mirror must be in front of the Angel: it looks toward the player it hunts, or (a sleeping gravestone) the way the
  gravestone faces.
- Seeing: no wall or closed door between them (glass windows don't block).
- It stays frozen **as long as the mirror stays**. Move the mirror (or lead its target off to the side) and it's free.
- Mirrors work at **any stage**, the whole gravestone included: a gravestone facing a mirror never wakes or
  separates (players can carry one there).

### Angel against Angel (owner, 2026-12-25)
- Two statues in menacing or reaching poses (not calm) hold each other when one has the other in front of it (up to 1 tile off to either side, same floor, no wall between): 1 tile ahead the other may face any way but the same way; 2 to 5 tiles ahead it must face back. Angels turn to the player they hunt, so a player does it by standing between two.
- Sandbox: on / off, and how long it holds (1 to 7 in-game days, default 1; 0 = never free). Once free they ignore each
  other for 1 in-game hour.

### Zone Manager (owner, 2026-12-20)
- Admins (single player: the player) right-click the world map: **Things In The Dark Zone Manager**. They draw
  rectangles (two corners), name them and pick a **purpose**; they can select a zone (list or click on the map),
  redraw, rename or delete it. Saved with the world; the server checks every change.
- Purpose **Angel Drop off Zone**: a grabbed player lands at a random spot inside one of these (bigger zones are
  picked more often), with the usual dry-ground check and retries. With none, they land anywhere on the map.
- More purposes come with later entities.

### The statue as an object
- The **whole gravestone** can't be destroyed (no sledgehammer, no disassemble) but **can be picked up**
  (vanilla shovel). Placing it anywhere else wakes it at once, since the player who places it is looking
  at it. That spot becomes its new home; it never returns to the old one.
- Once **separated**, neither the empty pedestal nor the Angel statue can be picked up, rotated,
  disassembled or destroyed.

### Sound (replaces the earlier "ominous loop" idea, 2026-12-19)
Jumpscare sound effects, no vanilla music. Cues: SCREAM (wake), LOST SOUL / DUEL (every 5 tiles moved),
SINISTER CHORD (within 5 tiles), electronic glitch 1-4 + jumpscare roar 1-4 (the grab).

| Cue | Source | Licence |
|---|---|---|
| SCREAM, LOST SOUL, DUEL, SINISTER CHORD | 99Sounds "Jumpscare Sound Effects" by Alessandro Alcinesio (HAL9K), https://99sounds.org/?p=182 | Royalty-free, game development allowed, credit optional; the files must not be redistributed on their own. Shipping them inside the mod is fine. |
| Electronic glitch 1-4, jumpscare roar 1-4 | "40 FREE Jumpscare Sound Effects" by Basic Sound Effects (YouTube, 2025-11-27), https://www.youtube.com/watch?v=XQoOOOKsfe4. Glitch 1-4 at 0:13 / 0:16 / 0:19 / 0:22, roar 1-4 at 0:25 / 0:28 / 0:30 / 0:33 | **Informal only**: "You are FREE TO USE this sound effect unless you are a 'sound effect creator' like me...". No written licence, original source unknown. Get written permission or swap for CC0 sounds before shipping. |
| All Mimic sounds (12 clips) | "The smile entity sounds" by mazellmi, owner's file in `content/Sound FX/`; cut by `tools/make-mimic-probe-sounds.js` | **Not free to use.** Owner's decision (2026-12-26): use it and credit the artist on the Workshop page. Credit isn't permission: ask mazellmi before the upload that ships the Mimic. |

**Who hears what**: the Angel is the sound source. Wake, 5-tile and within-5-tiles cues play at the Angel's
position and **every nearby player** hears them. The grab sounds play only on the caught player's game.

Test clips (local only): `content/cuts/tid_angel_*.ogg`, `tid_grab_*.ogg`, cut from the owner's rips.

Owner's local rips: `content/Sound FX/` (git-ignored, never committed). Prefer the original 24-bit WAVs from
the 99Sounds download over cutting the YouTube rip. Ship as `.ogg` in `common/media/sound/` with a sound
script, played through an emitter with live volume (same as FMG-RNGesus `FX.lua`).

### Name and rights
Called "Weeping Angels" (owner's choice, 2026-12-19). The name belongs to the BBC (Doctor Who); a rights
claim could get the Workshop item removed. Accepted risk.

### Look
The awake Angel must match the statue: a stone-textured 3D model (wings, hood, robe) plus a few frozen
poses (Blender, approved by the owner in the live Blender). The code is built and tested first with a
placeholder look. Ask the owner before making any art.

## 3. Exploration findings (RM-1, 2026-12-19)
Reference mod: **Project A-Life** (Workshop 3803984183, v1.5.6), which runs on the TD server.

| Need | How | Proven by |
|---|---|---|
| Freeze the zombie and drive it ourselves | `zombie:setUseless(true)` switches its own AI off; `getPathFindBehavior2():pathToLocationF(x, y, z)` walks it | A-Life `server/.../Movement/ALifeMovement.lua`, server side |
| Know who sees the Angel | `square:isCanSee(playerIndex)` (vision cone + line of sight). **Only works on each player's own game**: the server always gets false. Each client reports "I see Angel N" to the server | A-Life `ALifeSpawnFairness.lua` (`localSeen` returns false on the server) |
| Can't be killed | `setAvoidDamage(true)` on the zombie | A-Life `ALifeAIFence.lua` |
| Teleport a player | `player:teleportTo(x + 0.5, y + 0.5, z)` from the server; first clear queued actions and pathing, skip while climbing; recentre after the move (teleportTo floors x/y); the client fades the screen meanwhile | A-Life kidnap `server/.../Kidnap/ALifePlayerKidnap.lua` (`K.move`, `K.stopActions`, `K.climbing`) |
| Arrival protection | `player:setZombiesDontAttack(true)`; IsoZombie reads this flag. No separate vanilla "login protection" turned up in the code. A-Life's ending scene also uses ghost / invisible / god flags, saving and restoring the old values | A-Life `ALifeHordeRelations.lua`, `ALifeEndingWorld.lua` |
| Prone on landing | Game has `setBumpType`, `setFallOnFront`, `setOnFloor`; vanilla Lua only uses `setBumpType("stagger")` | **To test** |
| Random dry spot | The server can't check water where nothing is loaded. Plan: pick random coordinates inside the map, move the player during the 5 s static, let the area load, check the square (not water, floor, free); retry under the static; fall back to the game's `teleportToClosestSpawnPoint` | **To test** |
| Custom sounds with live volume | `.ogg` + sound script in `common/media/`, `emitter:playSoundImpl` + `setVolume` | FMG-RNGesus `FX.lua` |

Still open:
- Does `setZombiesDontAttack` stop zombies *noticing* the player, or only attacking? If they still crowd
  round, add invisible-to-zombies for the protection window. Test.
- Zombie ownership in multiplayer: a zombie's AI usually runs on a nearby player's game. A-Life drives its
  zombies from the server and it works on TD; confirm the Angel keeps still while frozen on a dedicated server.
- A-Life NPCs treat every zombie as an enemy, so they will shoot the Angel (no effect, wasted ammo).
  Check A-Life leaves zombies it didn't spawn alone (it tags its own with mod data `ProjectALifeSpawnedAtMs`).
- Licence and timestamps of the second sound file.

## Entity 003: The Mimic
Its own document: [MIMIC.md](MIMIC.md) (design, risk test, build steps).
