# Plan: spawn zones and the Haunt Zone (RM-34, RM-31)

Agreed with the owner on 2026-12-31. Steps 0 to 2 are built (v0.5.72; batch 49 passed but for AZ7, the map reset); next: step 3. Delete this file when both are done (what stays goes to DESIGN.md
and MIMIC.md). **Claude** marks what the owner hasn't decided.

## What the owner wants
**Angel Spawn Zone**
- Settings in the Zone Manager: chance of a basement room instead of ground level (0-100%), and the maximum number of gravestones.
- Random spots in the zone. The maximum is for the whole zone, not per room.
- Checked once at every server restart, not during play: fewer than the maximum adds **one**, up to the maximum.
- Weekly map reset: the zones' Angels must really be deleted with it, records included. On the restart after it, new ones come from the zones.
- **The gravestones the vanilla map already has are never touched**: not removed, moved or counted towards a zone's maximum. They stay Angels as now.

**Mimic Haunt Zone**
- The only place where a player can get their first visit. After that everything goes on as normal anywhere on the map.
- Idea behind it: cursed by stumbling into the wrong place at the wrong time.
- **Claude**, told to the owner: with no such zone, the whole map counts, as with the drop-off zones.

**Mimic Spawn Zone**
- Apart from the normal zombie spawns. Any floor above ground, inside houses.
- As with the Angels: never like normal zombies, only at a restart, **one** per restart up to the maximum (owner, 2026-12-31).
- Settings: spawn chance (default 50%; **Claude**: rolled once per restart, for that one), maximum for the whole zone (extras are removed), and
  "Allow mimics to become copies".
- Off: a player who sees it goes to stage 1 at once, as in the second visit; it laughs and runs away.
- On: within 40 tiles, floors ignored, it becomes a copy of the **nearest** player, who gets the stage 2 debuff at once; then it does what a copy
  always does. **Claude**, told to the owner: players already at stage 2 or with "Fought off Death" are skipped.

## Steps
0. **Done 2026-12-31**, results below: Lua can read the room list where nobody is, basements included.
1. **Built in v0.5.72.** Zone Manager: the window grows with the chosen purpose's settings. Client `FMGThingsInTheDarkZoneManager.lua`; server
   `FMGThingsInTheDarkZones.lua` (`zoneSave` must check and keep the new values, `sendList` must send them); `T.ZONE_PURPOSES` (ids are saved: never rename).
2. **Built in v0.5.72**: Angel Spawn Zone (`FMGThingsInTheDarkSpawn.lua`, described in DESIGN.md). 3. Mimic Haunt Zone (`FMGThingsInTheDarkMimicProbeHaunt.lua`). 4. Mimic Spawn Zone.

Nothing is loaded at startup: the restart check picks places from the room list, the gravestone or Mimic appears when the area loads.

## The weekly reset: what the code does now (read, not tested)
- The mod keeps a list of Angels (`data.angels` in ModData), apart from the map. A reset that keeps ModData leaves the list as it was.
- An Angel whose gravestone is gone stays on that list, and `A.separate` lets it go "anyway" without a stone. It is not the case that it respawns
  properly: it is a leftover.
- An Angel that was awake during the reset also keeps its old place on the list, while a vanilla gravestone may stand at its home again.

To settle in step 2 (**Claude**):
- Mark each zone gravestone and its record with the zone id, so it can't be mixed up with a vanilla one. Vanilla ones have the same picture.
- One per restart means that after a reset a zone with a maximum of 4 is full again after 4 restarts.

## Owner's answers, 2026-12-31
- The weekly reset is our own FMG Soft Reset Tool: it renews map chunks, zombie (zpop) and animal (apop) population files. It keeps
  `global_mod_data.bin`, so the list of Angels survives and the mod has to clear it itself. Chunks in its protected zones stay.
- A zone gravestone that a player picked up (vanilla shovel) no longer counts towards the maximum.
- Below ground an Angel stands only inside a basement room, never in the earth where players can't get.
- The basement chance is 50% by default.

## Step 0: what the probe showed (42.23, local server without players, one world started 3 times)
- The list is ready at `OnServerStarted`, but still empty at `OnInitGlobalModData`: the restart check must run at `OnServerStarted`.
- Nothing was loaded, and Muldraugh (600 x 1300) gave 2275 rooms, 51 of them basement rooms with 1586 tiles; West Point (900 x 500) 1738 and 73.
  `getRoomAt` agreed on every basement room. The same basement rooms in the three starts. Single player not tried.
- **Never ask for a whole zone in one call**: the game then skips rooms (703 of 2275 in Muldraugh). Ask cell by cell (256 tiles) and drop
  doubles, as a room on a cell border can come up twice. 15 to 32 ms for a town, about 0.3 s for 2000 x 2000 tiles of Louisville.
- A place is a tile from `getRects()` of a room, not from its outer box: rooms can have several rects.
- 1573 basement rooms on the whole map in that world, down to floor -17, none in the 2000 x 2000 tiles of Louisville. Number and places of the
  house basements depend on the world (seed, sandbox "Basement" setting). A zone without any: ground level instead (**Claude**).
- The list doesn't say whether a tile is free or can be reached from the stairs: check that when the area loads, else take another place.
- **A reset can be recognised at startup**: `checkSaveFileExists("map/<chunk x>/<chunk y>.bin")` (chunk = tile / 8, rounded down) says whether that
  piece of map is saved. A zone gravestone that was put down and whose chunk file is gone was reset: delete its record. No link to the reset
  tool needed. Tested with a file put there by hand, not with a real reset.
