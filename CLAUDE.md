# FMG Things in the Dark

Project Zomboid Build 42 mod: pop-culture horror entities (first: Weeping Angels) built on reskinned zombies.
Design: [docs/DESIGN.md](docs/DESIGN.md). Roadmap: [ROADMAP.md](ROADMAP.md).
Follow the `pz-b42-modding` skill for conventions and workflow.

- Mod ID: `FMGThingsInTheDark` (prefix for globals, ModData keys, network module). Workshop ID: 3863087270 (first upload 0.5.7, 2026-12-25, public). The game adds the Workshop ID / Mod ID lines to the page itself on upload: never put them in workshop.txt.
- Layout: `FMGThingsInTheDark/` mod folder (mod.info, 42/media/lua/{shared,client,server}, common/media/{sound,scripts}), `docs/` (DESIGN, BUILD-PLAN, TEST-PLAN), `tools/ship.sh` (check JSON, commit + push with a message, mirror to Zomboid\mods), `content/` (owner's raw files, git-ignored).
- **Workbench** (`tools/workbench.cmd`, http://127.0.0.1:4322; owner, 2026-12-19, laid out like the FMG-RNGesus one). Tabs:
  **Approvals** with two pages: **Art** (RM-8 sprites and 3D renders beside the vanilla gravestone, per facing, from
  `content/sprites`; list in `workbench/art.json`) and **Sounds** (every shipped clip with when it plays); keep / redo + note,
  to `docs/approvals.json`; **Tests Pending** (open
  `| ID |` tables of `docs/TEST-PLAN.md`, marks to `docs/test-results.json`); **Test History** (`docs/test-history.json`).
  The two marks files are git-ignored. When the owner says the tests are updated: copy the marks into the plan's Result
  lines, add one batch to the history (time of the last mark, section, version, counts, short summary), clear what was
  copied. Write new tests only as `| ID |` tables with no Result line until the batch closes; don't repeat test tables
  in replies. `workbench.js`, `workbench.cmd`, `workbench/shell.html`, `workbench/tests.js` are the shared copy from the
  pz-b42-modding skill (`scripts/workbench/`): change them there and run its `setup.js` on every mod. This mod's own
  parts: `workbench/config.json` (title, port), `approvals.js` / `.html` (the two pages), `art.js` / `.html` / `.json`,
  `sounds.js` / `.html` / `.json`. Sprites and renders: `tools/angel_sprites.py` + `tools/angel_models.py` in the live Blender.
- Tile sheet (RM-8): `tools/make-tiles.js` writes `common/media/FMGThingsInTheDark.tiles` (+ `.tiles.txt`), `texturepacks/FMGThingsInTheDark.pack` from the approved sprites in `content/sprites` (no spriteModels); tileset `fmg_titd_angel_01`, 8 wide, each look 4 tiles S, E, N, W: calm 0, reach 4, pedestal 8, lunge 12, kneel 16, grab 20, rising 24. **tiledef number 8143** (the game accepts only 100-8189 and drops the mod from the list otherwise; subscribed mods use 400-7858). Edit the script, never the outputs. TileZed (Steam PZ Modding Tools) can open them to cross-check.
- Checks without the game: `tools/sim/run.sh` compiles every Lua file with the game's own Lua engine and runs the Angel brain on a pretend map (`tools/sim/sim.lua`: sharing tiles, doorways, unloading, who hears what). `ship.sh` runs it and stops on a failure. Add a check there for each brain bug.
- Two-player tests: batch 11 (DS1-DS14), on the dedicated server after the first Workshop upload (owner, 2026-12-25).
- Tested build: 42.23.0, hosted, v0.5.8 (2026-12-25). Not tested yet: two players, dedicated server.
- Repo: private, commits with the GitHub noreply address.

## Decisions
- 2026-12-19: Entities are reskinned zombies, Lua only. Why: ships through the Workshop, MP sync comes free, survives game updates. Rejected: a new Java character class via ZombieBuddy (every player and the server install it, sync rebuilt by hand, breaks on updates).
- 2026-12-19: Mod name "FMG Things in the Dark", a collection of horror entities. Rejected: FMG Bestiary of Dread, FMG Cabinet of Horrors, FMG Nightmare Archive.
- 2026-12-19: Real name "Weeping Angels". Why: owner's choice; BBC rights risk accepted.
- 2026-12-19: Angel spawn points are vanilla's female angel statues already on the map. (replaced 2026-12-19)
- 2026-12-19: The Angels are vanilla's Angelic Gravestone tiles, location_community_cemetary_01_11 to _14 (one per facing). Why: owner checked in-game. Rejected: location_entertainment_gallery_02_52 (Female Statue).
- 2026-12-19: The Angel belongs to the statue, not the spot; wherever the statue stands is home, it never goes back to an old spot.
- 2026-12-19: Reference mod is Project A-Life (runs on TD), not Bandits.
- 2026-12-19: Wake plays SCREAM, then 30 s before it moves; walks at walking pace; LOST SOUL / DUEL every 5 tiles moved; SINISTER CHORD within 5 tiles.
- 2026-12-19: Grab: screen glitch into static for 5 s with glitch 1-4 + roar 1-4 in a random loop, player lands prone, sounds fade out.
- 2026-12-19: Angel wakes when any player sees it, always hunts the closest player, moves only while no one sees it, can't be killed.
- 2026-12-19: Grab teleports to a random dry spot anywhere on the map, sets very hungry + very thirsty; zombies ignore the player while standing still, then for 5 s after they move. Angel returns to its statue spot.
- 2026-12-19: No wake cooldown. Why: few spawn points.
- 2026-12-19: Mirror trap needs mirrors on all 4 sides; it stays frozen as long as all 4 stay in place. (replaced 2026-12-20)
- 2026-12-19: Statue can't be destroyed but can be picked up; placing it elsewhere wakes it at once and moves its home there.
- 2026-12-19: Sound: ominous loop + faint screams, louder as it nears; prefer vanilla horror music if usable. (replaced 2026-12-19)
- 2026-12-19: The Angel is the sound source; every nearby player hears its cues, not only the hunted player (replaced 2026-12-25). LOST SOUL / DUEL picked at random; SINISTER CHORD every time it closes within 5 tiles.
- 2026-12-19: Sound is jumpscare FX (99Sounds pack + a second free pack), no vanilla music. Raw files stay in content/ (git-ignored).
- 2026-12-19: Repo is private.
- 2026-12-19: Hammer pick-up for the pedestal and statues. (replaced 2026-12-19)
- 2026-12-19: First sight starts the 30 s countdown with the gravestone whole; separation happens the next moment nobody sees it after that. Once separated, neither pedestal nor statue can be picked up or destroyed; only the whole gravestone can be picked up (shovel), never destroyed.
- 2026-12-19: Menacing look is chosen only when it turns back into a statue after moving unseen within 5 tiles; watching it while walking closer never changes it.
- 2026-12-19: Mirrors trap it at any stage, the whole gravestone included.
- 2026-12-19: Use the "40 FREE Jumpscare Sound Effects" glitch/roar clips as they are. Why: owner's call on the channel's "free to use" line. Rejected: swapping for CC0 sounds, asking the channel first.
- 2026-12-19 (first try): Who counts: living players only; never animals; an admin only with invisible, god mode and ghost mode all off. Why: owner, an invisible admin woke one.
- 2026-12-19 (first try): No player who counts within 200 tiles (sandbox setting): the Angel goes home; on that and after a grab its zombie just disappears and the gravestone stands whole again. While out it hunts the closest player who counts within that range with normal zombie path finding, passing through a wall, door or floor only when stuck; where its area unloads it stays a statue where it was last (replaced 2026-12-20 within 100 tiles, below) (it moves only within 44 tiles of a player, where the game keeps the area loaded, and turns to a statue at every save). Rejected: a straight line through everything, moving "on paper" while unloaded (owner, same day). Why: owner, a player who runs far enough away must be able to escape.
- 2026-12-19: Looks: empty pedestal at home while awake; Angel statue tile when seen; Menacing Angel statue tile when seen within 5 tiles; zombie only while unseen (zombie part replaced 2026-12-19, below). The three new tiles are picked up with a hammer. Needs models A1-A3 (docs/BUILD-PLAN.md).
- 2026-12-19: Players only ever see a statue: while it moves, an invisible, silent zombie walks the path (walker replaced 2026-12-20, below); the statue stays where it was last seen and jumps to the walker's spot the moment a player faces either one (it never moves on screen; replaces the 0.1.4 statue that crept one square behind). A player sees it only when facing it (within 90 degrees of where they look), so it can come up behind anyone, Keen Hearing or not. Why: owner, it froze 5 tiles behind them and never grabbed, and a zombie flashed into view on a quick turn.
- 2026-12-19: Stairs: the Angel never climbs step by step; at a staircase, with its target on another floor, it is at the other end of the flight at once (foot to top landing or back), one flight at a time. Why: owner, it got stuck at stacked stairs.
- 2026-12-19: Zombies within 2 tiles of where a grabbed player lands are removed. Why: owner, WA15 note.
- 2026-12-20: One mirror traps the Angel: it must see the mirror (no wall or closed door between) and face it within 5 tiles (35 degrees of where it looks) or be within 1 tile of it. Why: owner, 4 mirrors around it was too hard to set up. (where it traps replaced 2026-12-25)
- 2026-12-20: A trapped Angel stays trapped, turned to the mirror, until someone takes the mirror away or the sandbox time has passed (TrapDays: 1 to 7 in-game days, default 1, 0 = never); once free it can be trapped again, ignoring only the mirror that held it for 1 in-game hour (owner, 2026-12-20: otherwise there's no escape). Why: owner, it walked on as soon as the player left the room.
- 2026-12-20: Next session: logging off must not shake an Angel; it goes back to its pedestal only after waiting 1 in-game day (RM-12).
- 2026-12-20: Within 100 tiles (sandbox) of a player who counts, the Angel keeps heading for them even where its area isn't loaded (no zombie or statue there, straight line, lands when the area loads). Why: owner, it lost players who sprinted away.
- 2026-12-20: Beyond 30 tiles (sandbox) from its target the Angel sprints, within 30 it walks.
- 2026-12-20: Menacing statue only on the target's own floor.
- 2026-12-20: SINISTER CHORD only when the Angel moves into 5 tiles of a player, not when a player walks up to its statue.
- 2026-12-20: With its target on another floor the Angel walks to a staircase, then jumps the flight. Why: test WA32, it stood under the player.
- 2026-12-20: With no player who counts within range (log off, restart, or running 200+ tiles away) the Angel stays a statue where it is and goes home only after ReturnDays (sandbox, 1-7 in-game days, default 1); a player back in range resets the wait (RM-12). Replaces the instant trip home of 2026-12-19.
- 2026-12-20: RM-8 art drops the zombie look (the walker is invisible); A1-A3 are 3D models drawn as tiles through spriteModels.txt, proven first with a no-art tile probe. RM-11 is planned together with RM-8.
- 2026-12-20: The RM-11 grab screen uses the owner's Weeping Angel GIF, a clip from the show. Why: owner's call, non-commercial, copyright strike unlikely; risk accepted.
- 2026-12-20: Things In The Dark Zone Manager (world map, admins; single player too): named rectangles with a purpose; first purpose Angel Drop off Zone, where grabbed players land (anywhere on the map while none exist). Built like FMG Vehicle Zoning (admin role only). It has an X button and closes with the map (owner, 2026-12-20).
- 2026-12-20: No walker zombie: the server finds the route itself (square by square, around furniture) and moves the Angel along it at WalkSpeed / SprintSpeed (sandbox, default 1.5 and 4 tiles a second). Doors, open or closed, let it through; walls, windows, fences, hedges and furniture block it; with no route closer it passes through as before. Why: on a hosted or dedicated server every zombie near a player is run by that player's game, so the server's walker never moved and its jumps snapped back (test PW1/PW2). Rejected: sending the route to the owning player's game (Project A-Life's way; the owner changes every 2 s).
- 2026-12-20: No inventory items or icons for the statue, menacing statue or pedestal (A5 dropped). Why: owner; separated pieces can never be picked up and the whole gravestone stays vanilla.
- 2026-12-20: The tile sheet is written by a script (tools/make-tiles.js), not by hand in TileZed. Why: owner has TileZed, but it has no command line; the script checks its own output and TileZed can open it.
- 2026-12-20: RM-8 probe lives in the mod itself (v0.4.2), not FMGProbe. Why: owner; the files are the real ones kept.
- 2026-12-20: The tile probe passed (batch 5): a mod tile drawn by a mod model script works. The sheet must be 8 tiles wide (spriteModels xy is read as 8 a row) and size goes in the model script (spriteModels scale is ignored).
- 2026-12-20: In iso view the Angel tiles are 2D sprites like vanilla's (calm, menacing, pedestal x 4 facings S/E/N/W), designed from the vanilla Angelic Gravestone's 4 sprites (_11 S, _12 E, _13 N, _14 W); the pedestal comes from those sprites. Replaces drawing the tiles with 3D models through spriteModels.txt. Why: owner; the vanilla gravestone is a 2D sprite, and the 3D reasons (zombie look, items) were dropped.
- 2026-12-20: The 3D models are still made, for Project Viewpoint (first-person mod, Workshop 3809306528): an optional model pack (.obj + texture + manifest binding our sprite names), registered only when Viewpoint is on, as the Voxel Studio pack (3810302175) does for the vanilla gravestone.
- 2026-12-20: Calm statue: the vanilla design (hood, robe, folded wings) with hands covering the eyes. Menacing statue: the vanilla design made menacing like the show (owner's reference stills): open fanged mouth, glaring eyes, clawed hands reaching out.
- 2026-12-20: The statue sprites are vanilla's own figure, cut off its block and standing on the ground (one block height, 52 px, lower), edited in 2D: calm = hands moved over the eyes; menacing = edited towards the owner's show stills. Not rendered from our 3D models. Why: owner, the render didn't look like the vanilla statue.
- 2026-12-20: The Viewpoint 3D models would start from sour_kisel's Viewpoint gravestone model (3810302175, the look the owner wants): pedestal removed, calm hands over the face, menacing scarier face and grabbing hands. Only with sour_kisel's permission (owner asked them, credit on our page); 3D approvals moved to the next batch. Rejected until then: shipping an edit of their model without permission.
- 2026-12-20: Statue looks by distance (owner): beyond 10 tiles the calm statue (hands over the eyes); within 10 tiles a "reach" statue (calm hooded face, one hand over the eyes, the other reaching out); within 5 tiles a menacing statue, one of several poses at random. Menacing poses show the hood pushed down and a show-style head (curly hair, wide eyes, screaming fanged mouth); poses: lunge (back arched forward), kneeling and reaching, grab, rising. Replaces the single menacing tile. Code + tile rows follow sprite approval.
- 2026-12-21: Statue looks by distance (owner; replaces the 10 / 5 tile split): within 5 tiles a random menacing pose (lunge, kneel, grab, rising); 5-15 tiles reach 50% of the time, calm otherwise; beyond 15 calm. Sandbox CloseTiles / ReachTiles / ReachChance. Chosen once each time it lands on a new square.
- 2026-12-21: Back views (N, W) of every statue keep vanilla's outline exactly; only the hood cap the owner marked shows the bare head; no lean in back views. Why: owner, after many rounds of rebuilt wings.
- 2026-12-25: No two Angels ever share a tile (moving, frozen, trapped, landing); each takes its own path where there is room, they queue in doorways, and one held up for 2 s passes through to a free tile beyond. Why: owner, they stood on top of each other.
- 2026-12-25: Only one Angel is heard per player: the closest moving one chasing them; a player nobody chases hears the closest moving one. Frozen and trapped ones are silent. Several waking together: one scream, from the closest. Why: owner.
- 2026-12-25: A mirror traps only an Angel standing in front of its glass, in an area that widens with distance: 1-2 tiles in front 1 tile to each side, 3-4 tiles 2, 5 tiles 3; never from beside or behind, and the mirror must be in front of the Angel. Why: owner's drawing, an Angel 5 tiles straight beside a mirror was trapped although it couldn't see itself.
- 2026-12-25: Two Angels in menacing or reaching poses (reach added the same day: menacing alone was too hard to set up; calm never) trap each other, as in the show, when one has the other in front of it (up to 1 tile off to either side, same floor, no wall between): 1 tile ahead the other may face any way but the same way; 2 to 5 tiles ahead it must face back. Rejected: only a dead straight line (v0.5.2; too hard to set up). Sandbox: AngelTrap on / off, AngelTrapDays 0-7 in-game days (default 1, 0 = never); then they ignore each other for 1 in-game hour.
- 2026-12-25: A trapped Angel (mirror or pair) never goes home while trapped, however long nobody is around; ReturnDays counts only once it is free, and the hold time runs on meanwhile. Why: test AP5, pairs set to "never" went home after a day.
- 2026-12-25: While a hold time is 0 (never) its clock stands still; changing it to N days gives N full days from then. Why: test AP14, pairs came free at once.
- 2026-12-25: Route searches are spread over server ticks (10 ms a tick for all Angels together). Why: one search froze the server up to 356 ms (RM-15).
- 2026-12-25: Two-player tests run on the dedicated server, so the mod goes to the Workshop first. Thumbnail: FMG badge, horror title, steel fence at night, the lunging Angel plus dark silhouettes with red question marks (more creatures to come, no text saying so); prompt in workshop/thumbnail-prompt.md, put together by tools/thumbnail.py.
- 2026-12-25: Workshop page is public from the first upload. Creatures are called "Entities"; the page names each one and its source but never tells how to beat it (no mirrors, no pair trap). Each gets a data sheet JPEG (name, purpose, behaviour, containing method, vague hint; tools/datasheet/build.js; the text says what the Entity does in our mod, not in its show) added to the page pictures. Upcoming ones are not named. Name, grab clip and sounds: owner accepts the rights risk.
- 2026-12-25: Fear (RM-23): an awake Angel within 5 tiles puts a player in full panic at once and builds up stress while it is near; farther away both fade at the game's own pace.
- 2026-12-26: Entity 003 is called The Mimic (docs/MIMIC.md); no suicide theme, it works through panic, stress and lost sleep. Show-inspired look and idea: owner accepts the rights risk.
- 2026-12-26: The Mimic haunts one player in stages 0, 1, 2; each drops back one stage after 2 in-game days without its trigger (door, door, mirror), counted only while the victim is online. Knocks are always 3 slow ones, with the door shaking.
- 2026-12-26: Stage 2: seen, it copies the victim (shots come after a sandbox delay, 0-3 s, default 0.5); unseen, it sprints at them. Only the victim can hurt it directly, only within 10 tiles; fire from anyone counts within the same range.
- 2026-12-26: Mimics per player: sandbox 1-10, plus an on / off switch.
- 2026-12-26: The Mimic's true form replaces the whole body, no costume players can take. The game ignores a swapped body on a living zombie, so it is drawn by a hidden carrier item players can never get. Long bones work with the game's bone names, but every clip must be made on the long skeleton.
- 2026-12-26: Risk test (RM-24) with stand-ins comes before any Mimic model, animation or art.
- 2026-12-26: With several Mimics on one player only one fights at a time; the others move around about 30 tiles away.
- 2026-12-26: The Mimic never heals; the victim heals the vanilla way. Rejected: the Mimic healing when the victim bandages.
- 2026-12-26: The weapon on a killed copy's body is an exact copy, FMG-RNGesus gems included. Why: owner, knowing rare gems can be farmed this way.
- 2026-12-26: Any death by the Mimic, a matched headshot included, gives the next character Fear of My Reflection.
- 2026-12-26: The Mimic risk test (RM-24) lives in this mod's local copy, not FMGProbe, in files named `FMGThingsInTheDarkMimicProbe*.lua`. **Remove them before the next Workshop upload.**
