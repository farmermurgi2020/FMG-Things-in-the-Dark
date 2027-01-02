# FMG Things in the Dark: design

A growing collection of horror entities from pop culture (creatures, monsters, people) that you run into
in the world much as you run into zombies. Each entity has its own rules and its own decision making;
they are not buffed zombies.

Mod ID: `FMGThingsInTheDark`. Build 42, Lua only, shipped through the Steam Workshop, multiplayer first
(the owner's PineHosting dedicated server).

## 1. How entities are built

### Reskinned zombies, not a new Java class
**The Angel is the exception** (owner, 2026-12-20): it only ever shows as a statue, so it has no zombie at all; the server moves it
(section 2). A body that walks in view, such as the Mimic, is a zombie as described here.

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
- **Awake**: a reskinned zombie (for the Angel: a statue the server moves) with a small state machine (its "brain"). Only awake entities are
  updated, so 50 sleeping entities across the map cost nothing.

Bandits gets slow because it checks every zombie, every update, to keep its NPCs in line. We only look
after the few entities that are awake. The per-zombie update event is cheap for ordinary zombies: one
lookup, then it returns.

### Shared framework (built once, used by every entity)
- **Registry**: each entity type registers its asleep form, awake look, brain and settings.
- **Spawn-point finder**: as each piece of the map loads, check the squares for the entity's marker
  object and remember where they are (global mod data, server side).
- **Wake / sleep swap**: replace the marker with the awake form, and the reverse. Remember where each
  entity came from.
- **Brain runner**: ticks each awake entity's state machine on the server, at a fixed rate.
- **Damage rules**: per entity (immune, reduced, normal).
- **Proximity audio**: per-entity sound loops whose volume follows the distance to the nearest
  player (client side).
- **Sandbox options**: per-entity switch on/off, plus tuning values.

The server decides. Clients report only what only they can know (what their player can see) and play
the effects.

## 2. Entity #1: Weeping Angel

The rules as they are now (checked against the code of v0.5.50, 2026-12-29). When and why each was decided:
[DECISIONS.md](DECISIONS.md). Numbers marked *setting* are sandbox defaults. Lines marked **Claude** are not owner decisions.

### The statue it comes from
- Vanilla's **Angelic Gravestones** on the map are the Angels. One tile per facing: `location_community_cemetary_01_11` (S),
  `_12` (E), `_13` (N), `_14` (W). Note the game's spelling "cemet**a**ry". One nobody has looked at is only a gravestone.
- The Angel belongs to the statue, not to the spot: wherever the gravestone stands is its home.
- The **whole gravestone** can be picked up (vanilla shovel) but never destroyed or disassembled. Placed elsewhere, that is its
  new home, and it wakes at once because the player sees it.
- Once **separated**, neither the pedestal nor the statue can be picked up, rotated, disassembled or destroyed. They have no
  inventory items or icons.
- **Admins** right-click a gravestone, statue or pedestal: **Delete Weeping Angel** removes all of it and its record, asleep or awake
  (`client/FMGThingsInTheDarkAdmin.lua`, `A.delete`; the server checks the role). Single player: only in debug mode (**Claude**). The game's Brush Tool works too.

### Who counts
Living players only. Never animals. An admin only with invisible, god mode and ghost mode all off. Players who don't count never
wake it, freeze it, get hunted or keep it from going home.

### Waking
1. A player who counts sees the gravestone: **SCREAM**, and a countdown of **30 seconds** (*setting*) with the gravestone whole.
   If nobody who counts is within 200 tiles any more, the countdown is cancelled.
2. The next moment nobody sees it after that, it **separates**: the empty pedestal stays at home, the statue goes hunting.
- No cooldown: it can wake again as soon as somebody sees it.

### Seen or not
- It moves only while no player who counts sees it. Seen means faced: the game shows the square to the player and it lies within 90 degrees
  of where they look (**Claude**: 100 in the code, so it freezes just before it comes into view). Keen Hearing doesn't count.
- Players only ever see a statue, never movement. While it moves, the statue stays where it was last seen; the moment a player
  faces either the statue or the spot it has moved to, the statue stands at that spot.

### Hunting
- It hunts the **closest player who counts**, chosen again all the time, leaving out anyone being grabbed or under arrival
  protection. It can't be killed: there is nothing to hit but a statue.
- **No zombie**: the server finds the route itself, square by square, and moves it along at **4 tiles a second** beyond **30
  tiles** from its target and **1.5** within (*settings* SprintSpeed, SprintTiles, WalkSpeed).
- Doors, open or closed, let it through. Walls, windows, fences, hedges and furniture block it. Only when no route gets it closer
  does it pass through what is in the way.
- **Stairs**: with its target on another floor it walks to a staircase and is at the other end of the flight at once, one
  flight at a time. **Claude**: staircases within 25 tiles; with the target in a building only that building's, if it has
  one in range; a flight it came back down twice is skipped for a while.
  With no way left down from a roof or an upper floor it comes straight out on the player's floor (v0.5.64).
- **Several Angels** never share a tile. Each takes its own path where there is room, they queue in doorways, and one held up
  for 2 seconds passes through to a free tile beyond.
- **Claude**: route searches are spread over server ticks, 10 ms a tick for all Angels together (3 ms a frame in single player).

### Distance to its target
| Distance | What it does |
|---|---|
| Up to 100 tiles (*setting* TrackTiles) | Keeps coming, also where its area isn't loaded: there in a straight line at 4 tiles a second (*setting* TrackSpeed), with no statue on the map, landing on a free square once the area loads |
| 100 to 200 tiles | Hunts only where its area is loaded, else waits as a statue. **Claude**: the area counts as loaded within 44 tiles of a player, so in practice it waits |
| Nobody who counts within 200 tiles (*setting* DeactivateTiles), logged off or a restart included | Stays a statue where it is and goes home after **1 in-game day** alone (*setting* ReturnDays, 1 to 7). A player back in range resets the wait |

Going home, after that wait or after a grab: its statue disappears and the gravestone stands whole again, asleep.

### Its look
| Distance to its target, same floor | Statue |
|---|---|
| Within 5 tiles (*setting* CloseTiles) | A menacing pose: lunge, kneel, grab or rising. **Claude**: dealt like a shuffled pack, each once in four |
| 5 to 15 tiles (*setting* ReachTiles) | Reach half the time (*setting* ReachChance): hood up, one hand over the eyes, the other reaching out. Calm otherwise |
| Farther, or on another floor | Calm: hands over the eyes |

- Chosen once each time it lands on a new square after moving unseen. Walking up to a statue you watch never changes it.
- The tiles are 2D sprites made from vanilla's own gravestone figure (`tools/angel_sprites.py`; sheet by `tools/make-tiles.js`).
  Back views keep vanilla's outline.
- With Project Viewpoint on, its first and third person view shows 3D models of the same six poses, the pedestal and the whole
  gravestone (the calm Angel on the pedestal, for the game's own tiles `location_community_cemetary_01_11` to `_14`) instead
  (6,000 triangles each; `tools/angel_model3d.py`, then `tools/angel_viewpoint.py`). The iso view always keeps the sprites.

### Fear
- An awake Angel within **5 tiles** (*setting* FearTiles, 0 = off) puts a player who counts in **full panic** at once and builds up **stress** (*setting*
  FearStress, 50% of the bar per real minute). Farther away both fade at the game's own pace.
- **Claude**: from waking on, countdown, frozen and trapped included; same floor only. Desensitized characters get stress only.

### The grab
It reaches its target (**Claude**: 1.2 tiles, same floor) and goes home. On the caught player's screen:
1. A glitch (0.8 s), then the owner's Weeping Angel GIF as a badly tuned black-and-white TV under static, for at least **5 seconds**.
   **Electronic glitch 1-4** and **jumpscare roar 1-4** play in a random loop. The teleport is hidden behind it.
2. The player lands **prone**, very hungry and very thirsty (*settings* HungerLevel, ThirstLevel); the sounds fade out.
- **Where**: a random spot in an Angel Drop off Zone, or anywhere on the map while there are none. Always dry, with a free floor; a bad spot
  is swapped for another behind the static. **Claude**: after 10 tries the last spot is taken as it is.
- Zombies within **2 tiles** of the landing are removed.
- **Arrival protection**: zombies and Angels ignore the player while they stand still, and for **5 seconds** (*setting*
  ProtectSeconds) once they move. Meanwhile a white outline, which every player sees, and a red number beside their character (own screen only) that
  starts with the first step once they are on their feet again (owner, 2027-01-01, v0.7.1).

### Mirror trap
- **One mirror** holds it. Any vanilla mirror counts (wall mirrors, medicine cabinets, dressers with a mirror).
- It must stand in front of the glass: up to 1 tile to each side at 1-2 tiles, 2 at 3-4 tiles, 3 at 5 tiles. Never from beside or
  behind. The mirror must be in front of the Angel too, which looks toward the player it hunts. No wall or closed door between.
- It works at any stage: a gravestone facing a mirror never wakes or separates.
- Trapped, it turns to the mirror and stays, silent, until someone takes the mirror away or **1 in-game day** has passed (*setting* TrapDays,
  up to 7, 0 = never). Then it ignores that one mirror for 1 in-game hour; any other can trap it.

### Angel against Angel
- Two Angels in menacing or reach poses (never calm) hold each other when one has the other in front of it, up to 1 tile off to
  either side, same floor, no wall between. 1 tile ahead, the other may face any way but the same way; 2 to 5 tiles ahead it must face back.
  Angels turn to the player they hunt, so a player does it by standing between two.
- *Settings*: AngelTrap on / off, AngelTrapDays (default 1 in-game day, up to 7, 0 = never free). Then they ignore each other
  for 1 in-game hour.

### Both traps
- A trapped Angel never goes home; its wait alone starts once it is free. The hold time runs on while nobody is around.
- While a hold time is 0 its clock stands still; changing it to N days gives N full days from then.
- **Reward**: with FMG-RNGesus, trapping an Angel gives every item in hand or worn 20% of its level's XP (*setting* AngelTrapXp).
  **Claude**: paid to the player it hunted, once per Angel per in-game day.

### Zone Manager
- Admins (single player: the player) right-click the world map: **Things In The Dark Zone Manager**. They draw rectangles (two
  corners), name them and pick a **purpose**; zones can be selected, redrawn, renamed and deleted. It has an X button and closes with the map. Saved with
  the world; the server checks every change.
- The look of the RNGesus Admin panel (owner, 2027-01-01, v0.7.0), drawn with `FMGThingsInTheDarkKit.lua`: a tab for each purpose, its zones on the left, the chosen
  one on the right. A window of its own above the map, since other mods draw over the map's own windows. `tools/sim/window.sh` paints it without the game.
- Purpose **Angel Drop off Zone**: where grabbed players land. Bigger zones are picked more often. More purposes come later (Mimics: RM-31).
- A purpose can have settings of its own (`T.ZONE_PURPOSES`, saved with the zone).
- Purpose **Angel Spawn Zone** (RM-34, `FMGThingsInTheDarkSpawn.lua`): settings *chance of a basement room* (50%) and *maximum gravestones* (3, for
  the whole zone). At every restart (single player: every load), never during play, a zone below its maximum gets **one** more.
  - The place is picked at the restart from the game's room list; the gravestone is put down once somebody comes near and the area loads, never within
    10 tiles of a player who counts on that floor. Below ground only in basement rooms from which stairs can be reached. No basement in the
    zone, or no good spot after 5 tries: ground level, indoors or out, where the open air can be reached.
  - Never on a road (asphalt, or marked as one by the map; owner, 2027-01-01, v0.7.0), on water, under a vehicle, in a safehouse, or where it would shut a doorway, a corridor or the foot of stairs.
  - Its gravestone and record carry the zone's id. Picked up by a player it becomes an ordinary one and no longer counts. The vanilla gravestones
    never count. Deleting the zone or lowering the maximum drops only what isn't put down yet.
  - **Map reset**: at a restart, a zone Angel whose piece of map is no longer saved is deleted, also when it was awake; so is one whose gravestone a player
    put somewhere. The map's own ones sleep at home again. Pieces the reset kept keep theirs.
- Zone ids: ASZ, ADoZ, MHZ, MSZ + number (`code` in `T.ZONE_PURPOSES`); up to v0.5.74 Z1, Z2..., renamed once (`Z.renameOld`; a gravestone's mark in the map
  keeps the old one, `Z.idNow` translates).
- Purposes **Mimic Haunt Zone** and **Mimic Spawn Zone** (RM-31): [MIMIC.md](MIMIC.md) section 2.
  - The map shows each Angel and Mimic by its face (`tools/map_icons.py`): framed when it is on the map, see-through while it waits, with the floor when it isn't 0.

### Sound
| Cue | When |
|---|---|
| SCREAM | It wakes. Several at once: one scream, from the closest |
| LOST SOUL or DUEL, at random | Every 5 tiles it moves (*setting* StepTiles) |
| SINISTER CHORD | It moves to within 5 tiles of its target; again only after it has been farther away. Not when a player walks up to its statue |
| Electronic glitch 1-4, jumpscare roar 1-4 | The grab, only in the caught player's game |

- The first three come from the Angel's position, up to 60 tiles away (**Claude**).
- **Only one moving Angel is heard per player**: the closest one chasing them, or for a player nobody chases the closest moving one.
  Frozen and trapped ones are silent.

| Files | Source | Licence |
|---|---|---|
| SCREAM, LOST SOUL, DUEL, SINISTER CHORD | 99Sounds "Jumpscare Sound Effects" by Alessandro Alcinesio (HAL9K), https://99sounds.org/?p=182 | Royalty-free, game development allowed, credit optional; the files must not be redistributed on their own. Shipping them inside the mod is fine. |
| Electronic glitch 1-4, jumpscare roar 1-4 | "40 FREE Jumpscare Sound Effects" by Basic Sound Effects (YouTube, 2025-11-27), https://www.youtube.com/watch?v=XQoOOOKsfe4. Glitch 1-4 at 0:13 / 0:16 / 0:19 / 0:22, roar 1-4 at 0:25 / 0:28 / 0:30 / 0:33 | **Informal only**: "You are FREE TO USE this sound effect unless you are a 'sound effect creator' like me...". No written licence, original source unknown. Used as they are, owner's call (2026-12-19). |
| All Mimic sounds (12 moments, options on the Workbench) | freesound.org recordings, ids in `tools/make-mimic-probe-sounds.js` | CC0: free for any use, no credit needed. "The smile entity sounds" by mazellmi was dropped (owner, 2026-12-26: not ours to use). |

Local only, never committed: the owner's rips in `content/Sound FX/`, cut clips in `content/cuts/`.

### Name and rights
Called "Weeping Angels" (owner's choice). The name belongs to the BBC (Doctor Who), and the grab screen uses a clip from the show; a rights
claim could get the Workshop item removed. Accepted risk.

## 3. Exploration findings (RM-1, 2026-12-19)
Reference mod: **Project A-Life** (Workshop 3803984183, v1.5.6), which runs on the TD server.
Findings from before the first build, kept for later entities. The Angel no longer uses the zombie rows (section 2).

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

What came of the open questions:
- **Prone on landing** and the **random dry spot** work as planned, except that in multiplayer the player's own game has to do the
  teleport: one from the server never reached it (hosted test, 2026-12-20).
- **Zombie ownership**: on a hosted or dedicated server a zombie near a player is run by that player's game, so the server can't walk it
  (tests PW1 / PW2). That is why the Angel has no zombie, and why A-Life NPCs have nothing to shoot at.
- **Not settled here**: whether `setZombiesDontAttack` also stops zombies noticing the player.

## Entity 002: The Mimic
Its own document: [MIMIC.md](MIMIC.md) (design, risk test, build steps).
