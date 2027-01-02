# FMG Things in the Dark

Project Zomboid Build 42 mod: pop-culture horror entities. The Weeping Angels (001) and The Mimic (002).
Follow the `pz-b42-modding` skill for conventions and workflow.

## Where to look
| File | What |
|---|---|
| [docs/DECISIONS.md](docs/DECISIONS.md) | Every owner decision with date and reason. **Search it before changing how an Angel or the Mimic behaves**; the latest entry wins |
| [docs/MIMIC.md](docs/MIMIC.md) | How the Mimic works now: stages, fight, look, sounds, multiplayer |
| [docs/DESIGN.md](docs/DESIGN.md) | How the Angel works now, and how entities are built |
| [ROADMAP.md](ROADMAP.md), [docs/TEST-PLAN.md](docs/TEST-PLAN.md) | Work items (RM-n) and tests |

New decision: add it to DECISIONS.md and update MIMIC.md or DESIGN.md. It goes in this file only if it applies to nearly
every session; keep this file under about 100 lines.

## Facts
- Mod ID: `FMGThingsInTheDark` (prefix for globals, ModData keys, network module). Workshop ID: 3863087270, public. The game
  adds the Workshop ID / Mod ID lines to the page itself on upload: never put them in workshop.txt.
- Layout: `FMGThingsInTheDark/` mod folder (mod.info, 42/media/lua/{shared,client,server}, common/media/{sound,scripts}),
  `docs/`, `tools/`, `content/` (owner's raw files, git-ignored).
- Repo: public since 2026-12-30 (never commit anything private), commits with the GitHub noreply address.
- Tested build: 42.23.0, hosted, v0.5.8 (2026-12-25). Not tested yet: two players, dedicated server (batch 11, DS1-DS14).
- The owner plays with sleep off: sleep tests are left for somebody who uses it.

## Tools
- `tools/ship.sh "message"`: checks, commit, push, mirror to Zomboid\mods. Without a message: checks and mirror only.
- `tools/sim/run.sh`: compiles every Lua file with the game's own engine and runs the Angel, Mimic, door, roof and stage 2
  checks at the same time (PART in sim.lua). `ship.sh` runs it and stops on a failure. Add a check for each brain bug.
  Never run a generator (`make-mimic-probe-*.js`) meanwhile.
- `tools/sim/clips.sh` loads every clip with the game's own importer; `corpse.sh` checks the death clip;
  `shade.sh <out.png>` draws the body with its shader (`PLAIN="180,1.3,2.6"`: as Viewpoint shows it, plus `LIVE=<mimic.glsl>`: with our add-on for it; `LAYER=1`: before a faded and a solid wall) and `window.sh <state> <out.png>` the Zone Manager, without the game.
- Tile sheet: `tools/make-tiles.js` writes the `.tiles` and `.pack` files from `content/sprites`. Edit the script, never the
  outputs. Tileset `fmg_titd_angel_01`, 8 wide, each look 4 tiles S, E, N, W: calm 0, reach 4, pedestal 8, lunge 12,
  kneel 16, grab 20, rising 24. tiledef number 8143 (the game accepts only 100-8189).
- Readings for the log (`FMGThingsInTheDarkMimicProbeRecorder.lua`, debug logging on): `read-you`, `read-it` in the player's console.txt, `read-server` in
  coop-console.txt, twice a second. After an owner's hosted session, first mark what they prove on Claude's list, then write scenes for the rest.
- Hosted tests: skill `/pz-hosted-test`, only for tests the owner already passed in single player. `tools/hosted/` holds only
  this mod's tests and settings; fix the shared part in the skill.
- After a fresh checkout, in this order (their output is git-ignored): `node tools/make-mimic-probe-body.js`,
  `...-moves.js`, `...-face.js` (again after every clip change), `...-anims.js`, `...-sounds.js`. The body needs the model and skin in `content/`.
- New animation files load only after the game was closed to the desktop. The copy slides, or lies there as a crumpled body: first count
  "Failed to load asset" in the log. It happens when the mod list changes in the menu while animations load (host settings), and lasts until a restart.

## Workbench (`tools/workbench.cmd`, http://127.0.0.1:4322)
- **Approvals**: pages UI (`ui.js`), Art (`art.json`, sprites from `content/sprites`) and Sounds (`sounds.js`); keep / redo + note
  go to `docs/approvals.json`. `"later": true` in art.json puts an item off; a new round of a draft gets a new id.
- **Tests Pending**: open `| ID |` tables of TEST-PLAN.md, marks in `docs/test-results.json`. **Test History**:
  `docs/test-history.json`. approvals.json and test-results.json are git-ignored.
- Three tabs: a section says `Where: single`, `hosted` or `dedicated`; hosted and dedicated tables have a `Who` column (Claude / Together / You),
  `=CL1` stands for CL1's steps. Rules in the pz-b42-modding skill. Anything with a second player: dedicated (Thunderdome).
- When the owner says the tests are updated: copy the marks into the plan's Result lines, add one batch to the history (time
  of the last mark, section, version, counts, short summary), clear what was copied.
- New tests only as `| ID |` tables, no Result line until the batch closes; don't repeat test tables in replies. A test that
  needs god mode says "off again" at its end.
- `workbench.js`, `workbench.cmd`, `workbench/shell.html` and `workbench/tests.js` are shared: change them in the
  pz-b42-modding skill (`scripts/workbench/`) and run its `setup.js` on every mod. The rest is this mod's own.

## Before a Workshop upload
- The Mimic ships since 0.6.0. Its files keep "MimicProbe" in their names (saves and ThingsintheDark-Addon use it); `ship.sh` stops when its generated files are missing.
- The page names each Entity and its source but never tells how to beat it, and doesn't name upcoming ones. Each Entity gets a
  data sheet picture (`tools/datasheet/build.js`).

## Rules that always apply
- Lua only, no Java (what needs Java goes into the optional ThingsintheDark-Addon next door). Multiplayer first: a zombie near a player is run by that player's game, not the server, so the server
  decides and sends orders.
- Who counts: living players only; never animals; an admin only with invisible, god mode and ghost mode all off.
- The Angel has no zombie: the server finds its route and players only ever see a statue. It moves only while nobody sees it,
  can't be killed, and two never share a tile.
- Every player at stage 2 has a Mimic of their own. Its values are put in place by `with()` (server) and `inside()` (client);
  outside those, ask `P.mimicOf(victim)` and `P.isMimic(zed)`.
- Everybody sees a Mimic; only its victim can hurt it. Anyone can kill a taken body.
- Searches for a way go through `P.seek` (spread over frames), never `P.wayThrough` in a frame. Angel routes: 10 ms a tick.
- Settings are read with `T.cfg`, not `SandboxVars` directly (single player changes only the game's option list).
- Hidden items never go in `base:zeddmg` (the game dresses random zombies from it); use `base:wound`.
- No ground pictures (`getIsoMarkers`) below floor 0. The game ignores size changes in animations.
- Animations and models are approved by the owner in the live Blender before they go in the game. Every look change asked for
  the Mimic goes in the table in MIMIC.md section 4 (for the Elder Mimic).
- Voices: never one we have no right to use, the game's actors included. No generated lines: the owner records them and
  `C:\AI\Chatterbox` `convert.py` changes the voice. Samples stay out of git.
