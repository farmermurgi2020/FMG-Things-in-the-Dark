# Build plan: Weeping Angel (framework + entity #1)

Written 2026-12-19 after RM-1. Design: [DESIGN.md](DESIGN.md). Two test batches; batch 2 needs batch 1's
behaviour working, and the art takes the longest, so behaviour comes first with stand-in looks.

## 1. The Angel's looks (what exists in the world when)

| Moment | At the home spot | Where the Angel is | Kind |
|---|---|---|---|
| Asleep, and during the 30 s countdown | Angelic Gravestone (vanilla tile, 4 facings) | same thing | tile; shovel pick-up allowed, can't be destroyed |
| Countdown over, the next moment **nobody looks** | **Empty pedestal** (new tile) | leaves the pedestal | – |
| Out, **someone is looking** | Empty pedestal | **Angel statue** (new tile) | tile; can't be picked up or destroyed |
| Out, seen again after moving unseen **5-15 tiles** from its target | Empty pedestal | **Reach** statue half the time, calm otherwise (new tiles) | tile; can't be picked up or destroyed |
| Out, seen again after moving unseen **within 5 tiles** of its target | Empty pedestal | one of 4 **menacing poses** at random (new tiles) | tile; can't be picked up or destroyed |
| Out, **nobody looking** | Empty pedestal | nothing to see: the server moves it along its own route (since v0.4.0) | – |
| After the grab, or nobody within 40 tiles | Angelic Gravestone again (same facing) | back home | tile |

Why it switches between tile and zombie: a tile looks exactly like a statue; a zombie can find its way round
walls and through doors. The Angel only needs to move while nobody sees it, so it is a zombie only then. If a
player turns round in the split second before the server swaps it back, they see the statue model in its pose,
not a walking zombie.

The look is chosen only when it turns back into a statue: walking up to a statue you are watching never changes
it. Only the intact gravestone can be picked up (vanilla shovel); once separated, neither the pedestal nor the
statue can be picked up, rotated, disassembled or destroyed. Mirrors on all 4 sides stop it at any stage, the
whole gravestone included (players can carry a gravestone into a ring of mirrors).

## 2. Art list (RM-8; ask the owner before making any of it)

**Done 2026-12-21 (owner approved every sprite on the workbench Art page):** the iso tiles are 2D sprites made from
vanilla's Angelic Gravestone sprites in the live Blender (`tools/angel_sprites.py`, `angel_face.py`, `angel_kneel.py`),
saved to `content/sprites`: calm, reach, lunge, kneel, grab, rising and the pedestal, 4 facings each (28 tiles).
`tools/make-tiles.js` trims and packs them (sheet 8 wide, 4 rows; no spriteModels). Back views keep vanilla's outline
exactly; the bare head is painted inside the owner's hood mark (`CAP_N` / `CAP_W` in angel_sprites.py). The 3D
models below are now only for the Project Viewpoint pack (next batch, waiting on sour_kisel's permission).
The rest of this section is the original 3D plan, kept for the Viewpoint pack.

Updated 2026-12-20: no zombie look (the walker is gone), no items or icons (A5 dropped: pieces are never picked up).
Step A, the probe (v0.4.2): the tile sheet and `spriteModels.txt` with vanilla stand-in models (radio black / red,
bucket), built by `tools/make-tiles.js`. Step B: A1-A3 in the live Blender, then A4 (ask first), then swap the models in
the script. Tests: TEST-PLAN batch 5.

One 3D source model of the statue, made in the live Blender from the Angelic Gravestone sprite, split into
pedestal and statue. B42 can draw a tile with a 3D model (`spriteModels.txt`; each facing is the same model
rotated), so each model serves as tile, item and zombie look.

| # | Model | Used as |
|---|---|---|
| A1 | Angel statue (the figure only, calm pose: hands over the face) | Angel statue tile ×4 facings |
| A2 | Menacing Angel statue (reaching, fangs, as in the show) | Menacing tile ×4 facings |
| A3 | Empty pedestal (base and plaque, no figure) | Pedestal tile ×4 facings |
| A4 | Stone texture shared by all three | – |
| A5 | ~~Inventory icons~~ dropped 2026-12-20 | – |

Tiles: a mod tile sheet (`tiledef=` line in `42/mod.info`, a `.tiles` file, a texture pack, and
`spriteModels.txt` pointing the tiles at the models). Copied from mods that already do this: The Sorting Crate
(3784392858), Pert's Party Tiles (2837923608), Community Tile Pack (3628736763). The tiledef number must not
clash with other mods' numbers; pick one well away from theirs and record it in CLAUDE.md.

## 3. Mod files (batch 1)

Mod folder `FMGThingsInTheDark/` in the repo, following the pz-b42-modding layout.

| File | What it does |
|---|---|
| `42/mod.info`, `mod.info` | id `FMGThingsInTheDark`, `modversion=0.1.0` |
| `42/media/sandbox-options.txt` | Angels on/off, grace (30 s), cue step (5 tiles), close range (5 tiles), protection after moving (5 s) |
| `42/media/lua/shared/FMGThingsInTheDark.lua` | global table, constants, entity registry, Angel tile names |
| `42/media/lua/server/FMGThingsInTheDarkServer.lua` | module, ModData (homes, awake Angels), client commands, the brain tick |
| `42/media/lua/server/FMGThingsInTheDarkAngel.lua` | the Angel brain: asleep → grace → hunt → frozen / moving → grab → return; tile ⇄ zombie swaps; cue triggers; mirror check; can't be killed |
| `42/media/lua/server/FMGThingsInTheDarkGrab.lua` | the grab, mirroring A-Life's kidnap: stop actions, skip while climbing, teleport, recentre, hunger/thirst, zombie protection |
| `42/media/lua/client/FMGThingsInTheDarkClient.lua` | finds Angel tiles as the map loads; reports "I see Angel N" (vision cone + line of sight) a few times a second; plays the Angel's cues at its position |
| `42/media/lua/client/FMGThingsInTheDarkGrabFX.lua` | glitch → static overlay, grab sound loop, landing check (dry, floor, free; asks for another spot if not), prone landing, fade-out |
| `common/media/sound/tid_*.ogg` + `common/media/scripts/FMGThingsInTheDark_sounds.txt` | the 12 cues (world sounds for the Angel cues, so every nearby player hears them) |
| `ROADMAP.md`, `CLAUDE.md`, `docs/TEST-PLAN.md` | updated with the batch |

Rules carried from DESIGN: the server decides everything; clients only report what their player sees and play
effects. Hunger and thirst are raised to the "very hungry" / "very thirsty" levels and never lowered (a
starving player stays starving).

### Batch 1 stand-ins (until the art exists)
- Angel statue tile: the vanilla Angelic Gravestone tile itself (same facing).
- Menacing statue tile: vanilla Female Statue (`location_entertainment_gallery_02_52`).
- Empty pedestal: the home square is left empty (the home is remembered in ModData).
- Angel zombie: an ordinary zombie in a grey outfit, kept still while seen.
- The stand-in statues carry the mod's "piece" tag, so the protection hooks already refuse pick-up and
  destroy on them in batch 1.

## 4. Roadmap mapping
| RM | Part | Batch |
|---|---|---|
| RM-2 | Framework: registry, spawn finder, tile ⇄ zombie swap, brain tick | 1 |
| RM-3 | Angel: wake on sight, 30 s grace, freeze while seen, hunt closest, walking pace | 1 |
| RM-4 | Grab, random dry teleport, hunger/thirst, protection, prone landing | 1 |
| RM-5 | 4-mirror trap | 1 |
| RM-6 | Pick-up/destroy rules; a carried gravestone wakes where placed | 1 (rules), 2 (own tiles) |
| RM-7 | Sound cues and glitch-to-static screen | 1 |
| RM-8 | Models, textures, tiles, items (A1-A5) | 2 |

## 5. Test batch 1
Hosted multiplayer, 2 players. Steps and expected results: [TEST-PLAN.md](TEST-PLAN.md).

## 6. Test batch 2 (after the art is approved)
The new pedestal / statue / menacing tiles and models in all 4 facings, the zombie look, the protection rules on
the new tiles, then the dedicated server.

## 7. Owner answers (2026-12-19)
1-2. Only the intact gravestone can be picked up (shovel); a carried gravestone placed anywhere becomes the
   Angel's new home. Once separated, neither pedestal nor statue can be picked up or destroyed.
3. Menacing look only when it is seen again after moving unseen within 5 tiles; mirrors trap it at any stage.

Test plan with the batch 1 table: [TEST-PLAN.md](TEST-PLAN.md).
