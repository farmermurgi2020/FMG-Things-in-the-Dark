# Build plan: Weeping Angel (framework + entity #1)

Written 2026-12-19 after RM-1. Design: [DESIGN.md](DESIGN.md). Two test batches; batch 2 needs batch 1's
behaviour working, and the art takes the longest, so behaviour comes first with stand-in looks.

## 1. The Angel's looks (what exists in the world when)

| Moment | At the home spot | Where the Angel is | Kind |
|---|---|---|---|
| Asleep | Angelic Gravestone (vanilla tile, 4 facings) | same thing | tile |
| Awake, **someone is looking** | **Empty pedestal** (new tile) | **Angel statue** (new tile) | tile, pick up with a hammer |
| Awake, someone looking, **within 5 tiles** of its target | Empty pedestal | **Menacing Angel statue** (new tile) | tile, pick up with a hammer |
| Awake, **nobody looking** | Empty pedestal | **Angel zombie** (zombie with the Angel statue model, no walk animation: it glides in its pose) | zombie |
| After the grab | Angelic Gravestone again (same facing) | back home | tile |

Why it switches between tile and zombie: a tile can be picked up and looks exactly like a statue; a zombie
can find its way round walls and through doors. The Angel only needs to move while nobody sees it, so it is a
zombie only then. If a player turns round in the split second before the server swaps it back, they see the
statue model in its pose, not a walking zombie.

All three new tiles (empty pedestal, Angel statue, Menacing Angel statue) can be picked up with a **hammer**.
Picking up a tile gives the matching moveable item automatically (the game makes moveable items from the
tile's properties); placing it puts the tile back.

## 2. Art list (batch 2; ask the owner before making any of it)

One 3D source model of the statue, made in the live Blender from the Angelic Gravestone sprite, split into
pedestal and statue. B42 can draw a tile with a 3D model (`spriteModels.txt`; each facing is the same model
rotated), so each model serves as tile, item and zombie look.

| # | Model | Used as |
|---|---|---|
| A1 | Angel statue (the figure only, calm pose: hands over the face) | Angel statue tile ×4 facings, its item, the Angel zombie's look |
| A2 | Menacing Angel statue (reaching, fangs, as in the show) | Menacing tile ×4 facings, its item, the zombie's look within 5 tiles |
| A3 | Empty pedestal (base and plaque, no figure) | Pedestal tile ×4 facings, its item |
| A4 | Stone texture shared by all three | – |
| A5 | Inventory icons for the 3 items | – |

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
- Stand-ins can still be picked up the vanilla way (shovel / hammer), which would break the Angel's tracking:
  **don't pick them up in batch 1**. Hammer pick-up is tested in batch 2.

## 4. Roadmap mapping
| RM | Part | Batch |
|---|---|---|
| RM-2 | Framework: registry, spawn finder, tile ⇄ zombie swap, brain tick | 1 |
| RM-3 | Angel: wake on sight, 30 s grace, freeze while seen, hunt closest, walking pace | 1 |
| RM-4 | Grab, random dry teleport, hunger/thirst, protection, prone landing | 1 |
| RM-5 | 4-mirror trap | 1 |
| RM-6 | Statue can't be destroyed; picked-up statues wake where placed | 2 (needs own tiles) |
| RM-7 | Sound cues and glitch-to-static screen | 1 |
| RM-8 | Models, textures, tiles, items (A1-A5) | 2 |

## 5. Test batch 1 (hosted multiplayer, 2 players: P1 hunted, P2 watcher)
Setup: host a disposable world with the mod; P1 and P2 near a cemetery with an Angelic Gravestone.
Read `coop-console.txt` afterwards (lines start `[FMGThingsInTheDark]`).

| ID | Steps | Expected |
|---|---|---|
| WA1 | P1 walks until the statue comes into view | SCREAM plays at the statue (P2 hears it too if near); home spot empties; statue stands where it was |
| WA2 | Both look away for under 30 s | It doesn't move during the grace period |
| WA3 | After 30 s, both look away for a few seconds, then look back | It has moved toward P1 at walking pace and is a statue again when seen |
| WA4 | P1 keeps it in view, P2 looks away | It stays frozen (any one watcher is enough) |
| WA5 | Let it close in 5 tiles at a time | LOST SOUL or DUEL every 5 tiles moved, heard from its position |
| WA6 | Let it get within 5 tiles of P1 | SINISTER CHORD plays; it turns into the menacing statue when seen; plays again if it drops back past 5 and returns |
| WA7 | P2 is nearer to it than P1 | It switches to hunting P2 (closest player) |
| WA8 | Hit it with a weapon and a gun while it's a zombie or a statue | No damage, never dies |
| WA9 | Let it reach P1 with nobody looking | Glitch → static 5 s with glitch/roar loop; P1 lands prone somewhere dry; sounds fade; hunger and thirst at "very" |
| WA10 | P1 stands still after landing, zombies nearby | Zombies ignore P1 |
| WA11 | P1 moves after landing | Protection lasts 5 more s, then zombies react |
| WA12 | After the grab, go back to the cemetery | The Angelic Gravestone is back, same facing |
| WA13 | P2 sees it again straight away | Wakes at once (no cooldown) |
| WA14 | Surround it with 4 mirrors while it's frozen, then look away | It never moves; remove one mirror and look away: it moves again |
| WA15 | Leave the area and come back; restart the server mid-hunt | Angel state is kept or safely put back home asleep; no duplicate statues |
| WA16 | Check the console | No errors mentioning the mod |

## 6. Test batch 2 (after the art is approved)
Hammer pick-up of each of the 3 new tiles, placing them (statue wakes at once), the gravestone can't be
destroyed, the models in all 4 facings, the zombie look, then the dedicated server.

## 7. Questions for the owner (defaults used until answered)
1. A carried Angel statue (picked up with a hammer and placed elsewhere): it wakes at once where placed. After
   a grab, does it go back to its **empty pedestal** (default) or make the new spot its home?
2. Someone picks up the **empty pedestal** while the Angel is out. Default: after a grab the Angel returns to
   wherever the pedestal now stands; if the pedestal is in someone's inventory, the Angel goes to sleep as a
   plain statue where it stopped, and wakes from there.
3. Mirror-trapped Angel: shown as the calm statue, or the menacing one if a player is within 5 tiles?
   Default: same rule as always (menacing within 5 tiles).
