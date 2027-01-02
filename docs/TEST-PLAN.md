# Test plan: FMG Things in the Dark

## Batch 1: Weeping Angel behaviour (v0.1.0, stand-in looks)

**Setup**
1. The mod is copied to `%USERPROFILE%\Zomboid\mods\FMGThingsInTheDark` (tools/ship.sh does it).
2. Host a disposable multiplayer world with the mod enabled. Turn on **Sandbox → FMG Things in the Dark →
   Debug logging** for this test.
3. Two players: **P1** (the one hunted) and **P2** (the watcher). Both near a cemetery with an Angelic
   Gravestone. A few mirrors in inventory for WA14-WA15 (any vanilla mirror; spawn them in debug).
4. Stand-in looks: the moving statue shows as the gravestone itself, the menacing statue as the vanilla
   Female Statue, the empty pedestal as an empty square, the moving Angel as an ordinary zombie.
5. After the session: send me the time you finished. I read `coop-console.txt` (server) and `console.txt`
   (client); lines start with `[FMGThingsInTheDark]`.

| ID | Steps | Expected |
|---|---|---|
| WA1 | P1 walks until a gravestone comes into view | SCREAM from the gravestone (P2 hears it too if near). The gravestone stays whole. Log: "woke … 30 s countdown" |
| WA2 | Keep looking away and back during the first 30 s | Nothing happens; the gravestone stays whole |
| WA3 | After 30 s, both look away | The figure leaves: the home square is empty (pedestal stand-in) and it starts moving toward P1 at walking pace. Log: "separated" |
| WA4 | Look back at it | It is a statue (stand-in: the gravestone sprite) where it stopped, facing P1; it doesn't move while seen |
| WA5 | P1 looks at it, P2 looks away | It stays still (one watcher is enough) |
| WA6 | Let it close in over several look-aways | LOST SOUL or DUEL from its position every 5 tiles it moves |
| WA7 | Let it get within 5 tiles of P1 | SINISTER CHORD plays; it plays again only after it has been farther than 5 tiles and comes back |
| WA8 | While it is a statue 8-10 tiles away, walk up to within 5 tiles while watching it | Its look doesn't change |
| WA9 | Look away while it is within 5 tiles, then look back | It is now the menacing statue (stand-in: Female Statue) |
| WA10 | P2 stands nearer to it than P1 | It switches to hunting P2 |
| WA11 | Hit it with a weapon and shoot it, as statue and (if you catch it) as zombie | No damage; it never dies |
| WA12 | Try to pick up, rotate, disassemble and sledgehammer the separated statue | All refused |
| WA13 | Let it reach P1 with nobody looking | Glitch → static; glitch/roar sounds loop; after ≥5 s P1 is somewhere else, dry, knocked prone; sounds fade out; hunger "Very Hungry", thirst "Parched" (unless already worse) |
| WA14 | P1 stands still after landing, zombies nearby | Zombies ignore P1 |
| WA15 | P1 starts moving | 5 s later zombies react normally. Log: "protection ended" |
| WA16 | Back at the cemetery | The whole gravestone is back home, same facing. Log: "home asleep … caught a player" |
| WA17 | Look at it again right away | Wakes at once (SCREAM, new countdown): no cooldown |
| WA18 | Spawn one **Tall Mirror** (`Base.Mov_MirrorTall`, debug item list; Wooden Framed Mirror works too) and place it in the open. With an Angel following you, walk in a straight line toward the mirror and past it | The Angel stops 4 to 5 tiles before the mirror and stays there. Log: "trapped by a mirror". Pick the mirror up: it hunts again |
| WA19 | Pick up a whole gravestone (shovel), carry it, place it facing a mirror 3 tiles in front of it (or right next to a mirror) | It never wakes/separates there. Place it somewhere open instead: SCREAM at once, its new home is there |
| WA20 | Try to sledgehammer or disassemble a whole gravestone | Refused (pick-up with a shovel still works) |
| WA21 | Let the Angel be out, then both players get more than 200 tiles away (or set **Angel gives up beyond** to 50 for a quicker test) | It goes home: whole gravestone back, no zombie or statue left behind. Log: "home asleep … (nobody within 200 tiles)" |
| WA22 | While it is out, restart the hosted game, come back | Gravestone whole at home; no leftover statue or useless zombie near where it was |
| WA23 | Check both consoles | No errors that mention the mod |

Round 2 (v0.1.6, after the first try on 2026-12-19): sounds fixed, the Angel walks (passes through only when stuck), new rules; v0.1.4: you see it only when you face it, and you only ever see a statue (an invisible, silent zombie walks for it); v0.1.5: the statue never moves on screen, the grab teleport works, no gravestone copy left at home; v0.1.6: stairs in one jump, zombies cleared at the landing, sledgehammer block kept after a save loads. Single player is fine for WA24-WA33; **Debug logging must be on**.

| ID | Steps | Expected |
|---|---|---|
| WA24 | Look at a sleeping gravestone for the first time | SCREAM is heard. No "failed to load sound" line in the console |
| WA25 | After the countdown, look away from the Angel for a few seconds, then look back | It has come closer along a normal zombie route (around walls, through open doors), a statue again. Log: "walks to … state …PathFindState" |
| WA26 | Keep looking away and back while walking off | It keeps following at walking pace; LOST SOUL or DUEL every 5 tiles it moves; SINISTER CHORD when it gets within 5 tiles |
| WA27 | Go into a building and close every door behind you; stand still with your back to it | It comes to the closed door, stops, and about 2 s later is inside (passed through the door or wall). Log: "stuck; passed through to …" |
| WA28 | As admin, invisible on (god mode and ghost mode off), look at a sleeping gravestone | Nothing happens (no SCREAM). Invisible off: it wakes |
| WA29 | As admin, god mode on (invisible off), look at a gravestone; then, with an Angel out, stand nearest to it in god mode | Doesn't wake; an Angel that is out ignores you (hunts the other player, or waits) |
| WA30 | Let it catch you | Its zombie disappears and the whole gravestone stands at home again right away. Log: "home asleep … (caught a player)" |
| WA31 | Optional: a farm animal near a sleeping gravestone, no player looking | Nothing wakes |
| WA32 | Go upstairs in a building (also try one with a basement flight under the upstairs flight), stand still, back to the stairs | It goes to the stairs (not to the spot under you), is at the top landing at once, then keeps coming on your floor; it doesn't drop back down. Going down works the same way. Log: "heads for the stairs at …", then "took the stairs up / down to …" once per flight, and never "fell back to floor …" |
| WA33 | With an Angel out, run 60+ tiles away (or quit to the menu and load again), then come back | It stands as a statue where it was when you left; once you are near and look away, it moves on. No extra plain zombie where it stood |
| WA34 | With an Angel out, stand still with your back to it (Keen Hearing helps if you have it) | It keeps coming right up behind you and grabs you. It freezes only when you turn to face it |
| WA35 | Turn around fast, several times, while it closes in | You only ever see the statue, closer each time; never a zombie, even for a moment. No zombie groans or footsteps from it |
| WA36 | With your back to it, watch the statue at the edge of the screen while it hunts you | The statue never moves while it's on screen. Turn to face it: it is now closer, menacing once within 5 tiles of you |
| WA37 | Separate an Angel and look back at home right after | Only one statue: the gravestone at home is gone (no copy left behind). If an old copy is still standing from 0.1.4, it is removed when the Angel separates |
| WA38 | Let it grab you | Glitch and static, then you land somewhere else on the map, prone. No errors in the console (0.1.4 printed a "pickSpot" error every tick) |
| WA40 | Put a mirror right next to a separated statue (any side, even behind it), look away | It doesn't move |
| WA41 | Put the mirror on the other side of a wall from the Angel, in its path | It isn't trapped (it can't see the mirror) |
| WA42 | Run 40+ tiles from a hunting Angel (debug logging on), then let it close in | Beyond 30 tiles it sprints, within 30 it walks again. Log: "Angel … sprints" / "Angel … walks" |
| WA43 | Sprint 60-90 tiles away from a hunting Angel in a straight line, stop, back to where you came from | It keeps coming even though its area unloaded: a statue turns up on your side soon after (at 4 tiles a second while out of range). Log: "tracks … out of loaded range", then "back in loaded range at …" |
| WA44 | Stand one floor above (or below) the Angel within 5 tiles, then on the same floor within 5 tiles; look at it each time | Different floor: calm statue. Same floor: menacing statue |
| WA45 | Stand so the Angel has to get off a railed deck or porch (bench, railings between it and you), back to it | It gets off within a few seconds. Log: "passed through (around) to …" if the straight line was blocked; never a long run of "found no square" |
| WA46 | Sprint 50+ tiles away along a street with fences, then stop | It keeps coming at a steady pace: no runs of "passed through" one tile at a time; "tracks … out of loaded range" / "back in loaded range" don't flip every second |
| WA47 | Lead it near one building, then run upstairs in the building next door | It uses your building's stairs, not the nearest ones. Log: "heads for the stairs at …" in your building; if it ever loops, "skips the stairs at … for 60 s" after 2 tries, never dozens of "fell back to floor" |
| WA48 | Lead it toward a standing mirror until it stops, then walk out of the room and wait a few in-game hours | It stays frozen, turned to the mirror, even after you leave. Log: "trapped by a mirror at …: in front of it at x,y,z (sprite); held until it is moved or for 1 in-game day(s)" |
| WA49 | With it trapped, pick up the mirror | It hunts again. Log: "released: the mirror at … is gone" |
| WA50 | Trap it, then skip a full in-game day (debug time or sleep) | It breaks free. Log: "broke free after 1 in-game day(s) … (ignores that mirror for 1 in-game hour, then any mirror traps it again)" |
| WA52 | After WA50, lead it to the same mirror again (wait an in-game hour) or to another mirror; try a Tall Mirror too | It is trapped again. Log: "trapped by a mirror at …". If a mirror doesn't trap, the log says why: "sees mirror at x,y,z (sprite): blocked / N degrees off its line / too far" (debug logging on) |
| WA51 | Sandbox: Mirror trap holds for = 0. Trap it, skip 2 in-game days | It stays trapped. Log at the trap: "(never breaks free)" |
| WA53 | Walk up to a standing statue until within 5 tiles; then look away and let it come within 5 tiles of you | Walking up: no sinister chord. When it moves into 5 tiles: the chord plays |
| WA39 | Let it grab you a few times | No zombie stands within 2 tiles of you when you land. Log: "removed … zombie(s) within 2 tiles of the landing" (only when there were some) |

- Progress (owner, 2026-12-19 and 2026-12-20, single player): WA1, WA2, WA4, WA6–WA9, WA11–WA13, WA15–WA21, WA24–WA53 pass (WA53 on 0.3.0; WA32 on 0.2.2, after failing on 0.2.0 and 0.2.1; WA52 with a Tall Mirror on 0.2.9); tests that need two players are still open
  Notes: WA15 zombies near the landing should go (now WA39). WA17 it waits the 30 s again after a grab, as wanted. WA18 no standing mirror found. WA20 the sledgehammer still destroyed a whole gravestone. WA19 passed under the 4-mirror rule; rewritten for one mirror (v0.2.0), so it is open again. WA32 stuck at stacked stairs; on 0.2.0 it jumped up and dropped back down about 40 times (log), standing under the player. On 0.2.1 it found the stairs but was back under the landing on the ground floor 1 s after every jump (log). On 0.2.2 (owner): stuck by a bench on a railed deck for a while (log: 1 minute of "found no square"), and at an upstairs doorway (log: "trapped by a mirror", a mirror in that room); slow 1-tile passes along fenced streets and the 44-tile edge flipping every second (now WA45, WA46). On 0.2.3 (owner): looped at the stairs of the building next to the one they ran up in (38 jumps, log); stopped at the upstairs doorway again and moved on when they left the room (log: "trapped by a mirror", the rule frees it once it no longer faces the mirror); now WA47, WA48. WA40 log showed "trapped by a mirror" twice. WA27 passed through (96 "passed through" lines).
- Result: batch closed. The two-player tests WA3, WA5, WA10, WA14, WA22, WA23 come back in a two-player batch once a second player can join (owner, 2026-12-20: no active tests here).

## Batch 2: Zone Manager (v0.2.0)

**Setup**: single player is fine for ZM1-ZM7 (the player counts as admin there). ZM8 needs a hosted game with a
second, non-admin player. Debug logging on.

| ID | Steps | Expected |
|---|---|---|
| ZM1 | Open the world map, right-click anywhere | "Things In The Dark Zone Manager" is in the menu; it opens a purple-edged window on the map |
| ZM2 | Pick 2 corners: click one corner, move the mouse, click the opposite corner | A purple rectangle follows the mouse after the first click and stays after the second; the window shows the corners and size |
| ZM3 | Type a name, purpose "Angel Drop off Zone", Save | "Saved <name> (W x H tiles)"; it appears under Saved. Log: "zone Z… saved by …" |
| ZM4 | Click the zone on the map (or pick it under Saved), change its name, Pick 2 corners again, Save | The same zone is updated (same ID), not a new one |
| ZM5 | Make a second zone, then Delete the first | Only the second stays, on the map and in the list |
| ZM6 | Save and quit, load again, open the Zone Manager | The zones are still there |
| ZM7 | Make one small drop-off zone (about 10 x 10 on dry land), then let the Angel grab you twice | You land inside that zone both times. Log: "landing picked in drop-off zone" |
| ZM8 | Hosted game: a non-admin player right-clicks the map | No Zone Manager option |
| ZM9 | Open the Zone Manager, then press its X (top right); open it again, then close the map and open the map again | X hides the window and the zones; after closing the map, the map opens without the window or zones |

- Progress (owner, 2026-12-20, single player and hosted): ZM1–ZM9 pass
  Notes: the zones stayed on the map with no clear way to hide them (ZM9 added).

## Batch 3: The Angel waits when alone, new grab screen (v0.3.0, RM-12 and RM-11)

**Setup**: debug logging on. WR1-WR5 and GS1-GS3 work in single player; WR6 needs a hosted game. The 1-day wait
replaces WA21 (it used to go home at once). For a quicker WR4, set **Angel gives up beyond** to 50.

| ID | Steps | Expected |
|---|---|---|
| WR1 | Single player: let the Angel be out and come close, save and quit, load again | It is a statue where it was and hunts on; it did not go home; no "home asleep" line. If the brain ran before you were in the world, the log shows "waits as a statue at …: nobody within 200 tiles; goes home after 1 in-game day(s) alone", then "has a player within 200 tiles again after 0.0 in-game hours alone; the hunt resumes" |
| WR2 | Hosted game: let it be out, quit the game (host closes), host again and join | Same as WR1: statue where it was, hunt resumes, no "home asleep" line |
| WR3 | With it out, run far beyond 200 tiles, wait a few in-game hours, come back | The statue stands where you left it (not back home) and hunts again. Log: "waits as a statue …", then "… again after N in-game hours alone; the hunt resumes" |
| WR4 | With it out, go beyond 200 tiles and stay away a full in-game day (sleep or debug time), then go back to the cemetery | Whole gravestone back home, no statue left where it was. Log: "home asleep … (alone for 1 in-game day(s))" |
| WR5 | Sandbox: Angel goes home after = 3. Repeat WR4 with 1 day, then with 3 days | After 1 day it is still out where you left it; after 3 days it is home |
| WR6 | Hosted game, 2 players: the hunted player logs off near it, the other stays beyond 200 tiles; the first logs back in after a few in-game hours | Statue still where it was, hunts again. Log as WR1 |
| GS1 | Let it grab you | Colour glitch, then the Angel picture fades up: a black-and-white TV with rows jumping sideways, tears, short vertical slips, scanlines and see-through static on top; glitch and roar sounds as before |
| GS2 | Watch the full screen | Four poses, each about 1 s with a short flicker between: weeping, arms out, face close, scream; the scream is on screen as it ends and you land |
| HM1 | Hosted game: wake the Angel, look away, then let it hunt you | After the 30 s it moves and comes for you like in single player. The host log has no "its zombie left the world" lines |
| GS3 | Check the log after a grab | No "grab screen: Angel frame … is missing" and no "grab FX error" lines; the game doesn't stutter when the screen starts |

- Progress (owner, 2026-12-20, single player and hosted, v0.3.0 and 0.3.1): WR1–WR5, GS1–GS3, HM1 pass (WR1, WR2, HM1 on 0.3.1); WR6 open
  Notes: WR1 failed on 0.3.0: after a restart the Angel was back home. The 1-day wait worked (log: "waits as a statue"), but loading the save sent every Angel that was out home before the brain ran, and its statue was removed as a leftover (fixed in 0.3.1). Hosted game: the Angel woke and the scream played, then it never moved: the server judged its new walker "left the world" within 0.3 s and made a new one every second (fixed in 0.3.1, now HM1).

- Result: WR6 (two players) moved to batch 11 as DS11.

## Batch 4: The Angel finds its way around furniture and stairs (v0.3.2)

**Setup**: hosted game, **debug logging on** (the log then shows every path decision). The church with rows of pews
where it got stuck on 0.3.1 is the test spot; any room full of furniture also works.

| ID | Steps | Expected |
|---|---|---|
| PW1 | Wake the Angel in the church, go outside past the pews, look away and let it come for you | It works its way around the pews to you; it doesn't end up boxed in a corner. Log: mostly "keeps its path", "new path (goal moved)" when you move |
| PW2 | Stand where the pews block its way (behind a pew row, a corner) and keep looking away | If it can't get round within a few seconds it passes through a pew. Log: "kept pacing within 1 tile for 4 s" or "made no progress for 2 s", then "stuck; passed through to …" |
| PW3 | Go up a staircase and let it follow (inside and outside) | It takes the stairs and comes on up; if it stalls at the foot or top, it passes through within a few seconds. Send me the time if it stalls longer |
| PW4 | Check the host log after the session | No "faceLocationF at itself!" stack traces |

- Progress (owner, 2026-12-20, hosted, v0.3.2): PW4 pass; PW1 and PW2 fail; PW3 not reached
  Notes: it boxed itself in among the pews again and ended at the same spot. Debug log: on a hosted game its walker never walks at all ("made no progress for 2 s" right after every new path); all movement came from the pass-through jumps, and those snapped back (12757,1419 → 12759,1415 → 12761,1411 → back to 12757,1419, dozens of times). Cause: a server hands every zombie near a player to that player's game to run (NetworkZombieManager.updateAuth), so the server's path and jumps never reach the game that moves it. Single player has no owners, so batch 1 worked there.
- Result: round 1 closed; the pews and stairs are retested on 0.4.0 as PW5-PW7.

Round 2 (v0.4.0): the Angel no longer uses a zombie; the server finds its route. Same setup, **debug logging on**. The
log shows each route: "route (why) from … toward …: N squares (looked at M squares in X ms …)". Two new sandbox
settings: **Angel walking speed** (default 1.5 tiles a second) and **Angel sprinting speed** (default 4); tell me if
either feels wrong.

| ID | Steps | Expected |
|---|---|---|
| PW5 | Hosted game: wake the Angel in the church, go outside past the pews, look away and let it come for you | It comes round the pews and out the door to you, never boxed in a corner |
| PW6 | Hosted game: stand among the pews (behind a row, in a corner) and keep looking away | It reaches you along the aisles; passing through a pew only if no way round exists. Log: routes with "N squares", few or no "no way round" lines |
| PW7 | Hosted game: go up a staircase (inside and outside) and let it follow | It reaches the stairs and comes up. Log: "heads for the stairs", "took the stairs up" |
| PW8 | Single player: a short hunt (wake, look away, let it come, look back, let it grab you) | Same as before: statue only, it comes for you, freezes when faced, grab works |

- Progress (owner, 2026-12-20, single player and hosted, v0.4.1): GR1, GR2, PW8 pass
  Notes: hosted grab landed on the first try (drop-off zone B, about 4 s). Single player: hunt, two mirror traps and releases, stairs up, grab all fine. The error seen over the head came 4 s after landing: "CellLoader: missing tile vegetation_groundcover_01_18-23" while the landing area loaded (map data or another mod, not this mod). Hosted route searches: 8, slowest 228 ms.
- Result: batch closed.
| PW9 | Hosted game: close a door between you and it | It comes through the closed door |
| PW10 | Check the host log after the session | No "tick error" lines; route lines mostly under 20 ms |

- Progress (owner, 2026-12-20, hosted, v0.4.0): PW5–PW7, PW9, PW10 pass; PW8 (single player) open
  Notes: the Angel now finds its way round the pews, through doors and up the stairs. The grab screen never ended: on a hosted game the server can't move a player (their own game decides where they stand), so the landing square never loaded and each spot was refused as "not loaded" (5 tries); fixed in 0.4.1, the player's game moves itself. Route searches: 39 of 44 under 50 ms, but 5 that couldn't reach the player hit the 3000-square cap and took 0.3-0.7 s; cap now 800 squares and such searches repeat half as often. Grab start also logged a caught server error (no action queue on a server), fixed.
- Result: round 2 closed; PW8 moves to round 3.

Round 3 (v0.4.1): the grab on a hosted game. **Debug logging on.**

| ID | Steps | Expected |
|---|---|---|
| GR1 | Hosted game: let the Angel grab you (drop-off zones set or not) | Glitch, Angel screen about 5 s, then you land prone in a drop-off zone and the screen ends. Host log: "sent to … (try 1)", no "refused (not loaded)" lines |
| GR2 | Hosted game: check the host log after a grab | No "attempted index: clear" error at grab start; route lines under about 200 ms |
| PW8 | Single player: a short hunt (wake, look away, let it come, look back, let it grab you) | Same as before: statue only, it comes for you, freezes when faced, grab works and ends |

## Batch 5: The Angel's own tiles, probe (v0.4.2, RM-8)
The Angel now uses the mod's own tile sheet (`fmg_titd_angel_01`, tiledef 8143), each tile drawn with a 3D model. No
art yet: the models are vanilla stand-ins so each look is easy to spot. **Calm statue = big black radio, menacing
statue = big red radio, empty pedestal = big bucket.** If a flat grey/red/dark-grey bar shows instead, the model didn't
load and the game drew the placeholder picture; tell me which. Start a **new world** (a statue saved by 0.4.1 keeps
its old look until it next turns). **Debug logging on.**

| ID | Steps | Expected |
|---|---|---|
| TP1 | Load the game with the mod | No error mentioning FMGThingsInTheDark, fmg_titd or spriteModels in console.txt |
| TP2 | Wake an Angel, wait out the 30 s, look away, look back | A big bucket (the pedestal) stands at home; the Angel is a big black radio where it stopped |
| TP3 | Let it close within 5 tiles unseen on your floor, look back | It is a big red radio (menacing) |
| TP4 | Watch it from each side as it turns to face you (north, east, south, west of it) | The radio turns to face you each time; nothing floats, sinks into the floor or sits off its square |
| TP5 | Right-click the radio and the bucket: pick up, rotate, disassemble; try the destroy tool | None offered or all refused; both stay |
| TP6 | Walk into the radio and the bucket, drive a car into one | Both block like the gravestone |
| TP7 | Save and quit while it is out, load again | The bucket is still at home; the radio where it was. Log: no "removed a leftover Angel pedestal" |
| TP8 | Let it grab you (or go 100+ tiles away and wait out ReturnDays) | The bucket is gone and the whole Angelic Gravestone stands at home again |
| TP9 | Hosted game, second player watching | The second player sees the same radios and bucket in the same places and facings |

- Progress (owner, 2026-12-20, single player, v0.4.2): TP1, TP4–TP8 pass; TP2, TP3 fail; TP9 parked (two-player tests)
  Notes: the pedestal showed the red radio (menacing model) and the menacing statue showed its flat red placeholder bar. The game reads a tile sheet as 8 tiles wide when matching spriteModels.txt, and ours was 4 wide, so models were one row off (statue tiles happened to line up). Radios were normal size: the scale in spriteModels.txt is ignored. TP7 passed with the wrong look (the red radio at home stayed after reload). Start-up errors were the Viewpoint mod, none from this mod.
- Result: round 1 closed; TP2, TP3, TP7 again in round 2.

Round 2 (v0.4.2, rebuilt): the sheet is 8 tiles wide, and the stand-ins are the mod's own models (vanilla radio and
bucket, 3x bigger). Same sprite names, so no Lua change. **New world**, debug logging on.

| ID | Steps | Expected |
|---|---|---|
| TP2 | Wake an Angel, wait out the 30 s, look away, look back | A **big bucket** at home (about 3x a normal bucket); a **big black radio** where the Angel stopped |
| TP3 | Let it close within 5 tiles unseen on your floor, look back | A **big red radio**; no flat red bar anywhere |
| TP7 | Save and quit while it is out, load again | The big bucket still at home; the radio where it was. Log: no "removed a leftover Angel pedestal" |
| TP10 | Load the game | No error mentioning FMGTitD_Statue, FMGTitD_Menace, FMGTitD_Pedestal or FMGThingsInTheDark_models in console.txt |

- Progress (owner, 2026-12-20, single player, v0.4.2): TP2, TP3, TP10 pass; TP7 not run (moves to batch B)
  Notes: every look now draws its own model at 3x size (big bucket at home, big black radio, big red radio within 5 tiles). Log clean for this mod: no model, tile or script errors; the Angel registered, woke and separated normally.
- Result: batch closed; the tile probe works. The reload check (TP7) is repeated with the real models in batch B.

## Batch 6: The Angel's real tiles and looks by distance (v0.5.0, RM-8)

The placeholder radios and bucket are replaced by the approved 2D sprites (28 tiles). The look is picked when the
Angel stops after moving unseen, by distance to its target on the same floor. **New world**, debug logging on (the
log says "Angel N now <look> at x,y").

| ID | Steps | Expected |
|---|---|---|
| TS1 | Load the game with the mod | No error mentioning FMGThingsInTheDark, fmg_titd or spriteModels in console.txt |
| TS2 | Wake an Angel, wait out the 30 s, look away, look back | The empty pedestal stands at home, the calm statue (hands over the eyes) where the Angel stopped |
| TS3 | Walk around the pedestal and a statue (north, east, south, west of each) | Each facing shows its own picture; nothing floats, sinks or sits off its square; it stands on the ground, not on a block |
| TS4 | Stay 15+ tiles from it, look away and back several times | Always calm |
| TS5 | Let it stop 5-15 tiles from you unseen, look back; repeat about 10 times | Roughly half the time the reach statue (hood up, one hand reaching), otherwise calm |
| TS6 | Let it stop within 5 tiles unseen on your floor; repeat until you have seen several | A menacing pose each time (lunge, kneel, grab or rising), picked at random; the sinister chord plays |
| TS7 | Within 5 tiles but on another floor | Calm or reach, never menacing |
| TS8 | Watch a statue while you walk up to it | Its look never changes while you watch |
| TS9 | Sandbox: ReachChance 0, then 100 | 0: always calm between 5 and 15 tiles; 100: always reach there |
| TS10 | Save and quit while it is out (any look), load again | Pedestal still at home; the statue where it was, same look. Log: no "removed a leftover Angel pedestal" |
| TS11 | Trap it with a mirror while it shows a menacing pose | It turns to the mirror and keeps its pose |
| TS12 | Hosted game, second player watching | Both players see the same look, facing and place |

- Progress (owner, 2026-12-25, hosted, v0.5.0 on 42.23.0): TS1–TS11 pass; TS12 parked (two-player tests)
  Notes: the logs show calm, reach, kneel, grab and rising, but never "now lunge": a quick lunge check goes in the next batch. Found while testing: trapped statues vanish after leaving and coming back (RM-13), several Angels stand on one tile (RM-14), a big lag spike at first sight or wake (RM-15).
- Result: batch closed. TS12 comes back with the other two-player tests.

## Batch 7: Statues stay, Angels keep apart, one voice, lag timing (v0.5.1, RM-13, RM-14, RM-15)

Hosted game, **debug logging on**, admin with invisible / god / ghost mode off while an Angel should notice you. Start with
your world from the last session (LR1), then a cemetery with three gravestones side by side (homes 12771 to 12773,1392).
Do the lag tests (LT) in a fresh game start each time: only the first sight and first sound after a start count.

| ID | Steps | Expected |
|---|---|---|
| LR1 | Load last session's world and go to the church where the trapped statues vanished (about 12767,1423) | The missing statues stand there again, facing the mirror, each on its own tile |
| LR2 | Trap an Angel that shows a reach or menacing statue, teleport far away (300+ tiles), wait 10 s, come back | Same statue, tile, look and facing, still trapped. Log: "statue loaded at ... (still trapped)", no "removed a leftover Angel piece" there |
| LR3 | The same with a calm statue, then take the mirror away and let it move | Same calm statue on return; after it moves there is only one statue of it |
| LR4 | Quit and host again while one is trapped, and first stand about 80 tiles away for a minute | It is still at its mirror when you walk up |
| LR5 | Leave an Angel that isn't trapped, come back within a few minutes | One statue, no second copy left where it stood before |
| LR6 | Look at the empty pedestals after LR2 to LR5 | Pedestal still at home while its Angel is out |
| MA1 | Wake three or more, let them chase you over open ground, look back often | Never two on one tile; they come side by side on their own paths |
| MA2 | Run through a doorway or narrow corridor with all of them behind you | They come through one after the other; none stays stuck behind |
| MA3 | Keep one in view while it stands in a doorway, for about 20 s | The others get past it (they may appear just beyond it) |
| MA4 | Go upstairs with three behind you | They arrive on tiles of their own next to the stairs |
| MA5 | Trap two or three with the same mirror | Each on its own tile |
| MA6 | Two or more chase you: listen, then check the log | Only the closest moving one makes the step sounds and the chord. Log: "heard by <you>" for one, "silent" for the others |
| MA7 | See three gravestones at once for the first time | One scream, from the closest |
| LG1 | Let Angels stop within 5 tiles of you until you have seen the lunge pose (back arched forward) | The lunge shows. Log: "now lunge" |
| LT1 | Fresh start: **walk** up to a sleeping gravestone from 60+ tiles, stay 40 s, look away and back. Note the time of any lag | No result needed from you beyond "lag / no lag" and the time; I read both logs |
| LT2 | Fresh start: **teleport** next to sleeping gravestones | As LT1 |
| LT3 | As LT1 with the Viewpoint mod off | As LT1 |
| LT4 | Load the game with the mod | No errors mentioning FMGThingsInTheDark in console.txt or coop-console.txt |

- Progress (owner, 2026-12-25, hosted, v0.5.1 on 42.23.0): LR1–LR6, MA1–MA7, LG1, LT1–LT4 pass

- Result: batch closed. LG1 was marked pass, but no log shows a lunge pose (3 kneel, 2 rising), so it is checked again in the next batch. Lag: seen with the Viewpoint view on (LT3), not with it off (LT1); numbers in ROADMAP RM-15.

## Batch 8: Mirrors only from in front, Angels trap each other, smoother searches (v0.5.5, RM-15, RM-16, RM-17)

Hosted game, **debug logging on**, admin with invisible / god / ghost mode off while an Angel should notice you.
Sandbox settings used here: "Angels trap each other" and "Angels hold each other for (in-game days)".

| ID | Steps | Expected |
|---|---|---|
| MR1 | Church wall mirror: let an Angel come to a stop straight beside the mirror, 3 to 5 tiles along the same wall | Not trapped, it keeps hunting. Log: "... to the side (at most 1)" |
| MR2 | Stand so an Angel comes at you in front of the mirror, 4 to 5 tiles out and 2 to 3 tiles off to the side | Trapped, turned to the mirror |
| MR3 | Let an Angel pass within 1 tile of the mirror, on its glass side | Trapped |
| MR4 | Lead an Angel past the other side of the mirror's wall | Not trapped |
| MR5 | Load a world where an Angel was trapped from beside a mirror in v0.5.1 (skip if you have none) | It is released. Log: "it can't see itself in the mirror" |
| AP1 | Stand between two Angels, within 5 tiles of each other and at most 1 tile off a straight line, and look from one to the other until both show a menacing pose | They hold each other: walk off and neither moves. Log: "face each other ... and hold each other" |
| AP2 | Two menacing Angels side by side, both facing you | Not trapped, they keep coming |
| AP3 | With a pair held, go 300+ tiles away and come back; then quit and host again | Same two statues, same poses, still held |
| AP4 | Hold time 1 day: let 24 in-game hours pass near them (speed time up as admin) | Both go free and hunt again; for 1 in-game hour they don't hold each other |
| AP5 | Set the hold time to 0 and trap a pair, let more than a day pass | They stay held |
| AP6 | Turn "Angels trap each other" off while a pair is held | They go free, and no new pair forms |
| AP8 | Get one menacing Angel right in front of another (1 tile ahead, or diagonally ahead), facing sideways to it | They hold each other, and neither statue turns |
| AP9 | Two menacing Angels one behind the other, both facing the same way | Not trapped |
| AP7 | Look at both new settings in the sandbox screen | Names and tooltips read well |
| GB1 | Get grabbed while other Angels are out, teleport back to them and walk around for 10 s | They hunt you again. Log: "protection ended for <you> ...; Angels hunt them again" |
| GB2 | Church again: two Angels held by the mirror, pick the mirror up, turn your back | Both start hunting. Log: "released: the mirror ... is gone" |
| GB3 | Hosted: open the Zone Manager right after joining, before changing anything | Zones saved earlier show at once |
| LG6 | Stand with 6 or more frozen Angels in view for a minute | No hitches; I read the server log for the numbers |
| LG2 | Have three or more Angels chase you round buildings and fences for a few minutes | No hitches from the hunt; they don't stand still longer than about 2 s when nobody looks |
| LG3 | Run about 40 tiles from an Angel, with buildings between you, and wait there | It reaches you; it doesn't stay stuck at one spot |
| LG4 | Let Angels stop within 5 tiles of you four times | All four menacing poses show once, the lunge (back arched forward) included |
| LG5 | Load the game with the mod | No errors mentioning FMGThingsInTheDark in console.txt or coop-console.txt |
| AP10 | Stand between two Angels 2 to 5 tiles apart, facing each other, at least one in the reach pose (hand out) | They hold each other |
| AP11 | Same, both in menacing poses, 2 to 5 tiles apart | They hold each other |
| AP12 | Same, one of them calm (both hands over the eyes) | Not trapped |
| LG7 | Join with 6 or more Angels out near you, and play for a minute | I read the log: what is slow in the first 40 s |

- Progress (owner, 2026-12-25, hosted, v0.5.4 on 42.23.0): MR1–MR5, AP1–AP3, AP8, AP9, GB1, GB2, LG4–LG6 pass
  Notes: MR5 was skipped by the owner; the release was seen in the 09:49 log. MR4 has no log line of its own. The log shows AP1 only for pairs 1 tile apart (kneel + lunge, grab + kneel), so AP11 repeats it farther apart. LG6: average 0.6 to 3.9 ms, but pauses up to 862 ms in the first 40 s after joining, while other mods stalled too (LG7).
- Progress (owner, 2026-12-25, hosted, v0.5.5 on 42.23.0): AP6, AP7, AP10–AP12, GB3, LG2, LG3, LG7 pass; AP5 fail; AP4 marked pass but the log disagrees

- Result: batch closed. AP5: with nobody who counts around (god mode on), trapped pairs followed the "goes home after 1 day alone" rule. AP4: the same rule sent all nine Angels home at 11:06; no pair was ever freed by the hold time. Both fixed in v0.5.6 and repeated in batch 9. AP10-AP12: logged pairs 2, 3 and 4 tiles apart (kneel + reach, reach + lunge, reach + reach); none with two menacing poses more than 1 tile apart. LG7: while joining, other mods stalled up to 4.5 s, ours 207 ms; during hunts the Angel tick still paused now and then, up to 554 ms.

## Batch 9: Trapped Angels stay put, finding the last pauses (v0.5.6, RM-15, RM-17)

Hosted game, **debug logging on**. First turn "Angels trap each other" back on. God mode is fine while waiting; speed time up with /setTimeSpeed 30.

| ID | Steps | Expected |
|---|---|---|
| AP13 | "Angels hold each other for" at 0: trap a pair, let 2 in-game days pass | Still held. Angels that aren't trapped go home after 1 day if you had god mode on |
| AP14 | Set it to 1 with a pair held (or trap a new one), let just over 24 in-game hours pass, then god mode off | Both let go and hunt again. Log: "no longer hold each other (after 1 in-game day(s)" |
| LG8 | Let 6 or more Angels hunt you for 3 minutes, running about | Note any hitch you feel; I read the log for which step is slow |
- Progress (owner, 2026-12-25, hosted, v0.5.6 on 42.23.0): AP13, LG8 pass; AP14 fail

- Result: batch closed. AP14: four pairs held on "never" for over a day came free the moment the setting went to 1, because the time already held counted. Changed in v0.5.7: the clock stands still on "never". The hold time itself works: Angels 6 and 8, held at 12:15 with the setting at 1, came free after a day at 12:19. LG8: all long pauses in the first 5 minutes after joining, in a different step each time; after that the longest was 129 ms, chases included. The PC had 1.1 of 16 GB memory free and most of the hosted server's memory was swapped to disk.

## Batch 10: Changing "never" to a number of days (v0.5.7, RM-17)

| ID | Steps | Expected |
|---|---|---|
| AP15 | Pair held with the setting at 0 for over a day, then change it to 1 | Still held right after the change; free one in-game day later |

- Progress (owner, 2026-12-25, hosted, v0.5.7 on 42.23.0): AP15 pass

- Result: batch closed. AP15: three pairs held at 12:43 and 12:44 all came free together at 12:54:22, a full in-game day after the setting went back to 1.

## Batch 11: Dedicated server with two or more players (first Workshop upload)

Where: dedicated

On the Thunderdome dedicated server (owner, 2026-12-29); everything else that needs a second player goes there too.
Dedicated server, both players subscribed, **debug logging on**. P1 is the admin with invisible, god and ghost mode **off**, P2 a normal player.
Replaces the parked tests WA3, WA5, WA10, WA14, WA22, WA23, WR6, ZM8, TP9 and TS12.

| ID | Who | Steps | Expected | Your part | Claude's part, from the logs |
|---|---|---|---|---|---|
| DS1 | Together | Start the server and join with both players | No errors mentioning FMGThingsInTheDark; I read the server log | Start and join | Both logs: errors, Lua warnings |
| DS2 | Together | Both look at an Angelic Gravestone, wait 30 s, then both look away | It leaves its pedestal and starts to hunt | Play it | Woken, countdown, left home: times |
| DS3 | Together | P1 watches the Angel, P2 looks away; then swap | It stays still both times | Play it, say when you swapped | It didn't move while either looked |
| DS4 | You | Both look at the same statue from different sides | Same pose, same way it faces, same tile for both | Compare both screens |  |
| DS5 | Together | P2 stands nearer to it than P1, both look away | It goes for P2 | Play it | Whom it hunts, distances |
| DS6 | Together | Two Angels out, one closer to P1 and one closer to P2, both look away | Each hears the Angel that hunts them, not the other one | Say what each of you heard | Who was sent which sound |
| DS7 | Together | Let it catch P2 | Only P2 sees the static and hears the grab; P2 lands far away or in the drop-off zone | What each screen showed | Landing place, that only P2 was sent it |
| DS8 | You | P2 stands still after landing near zombies, then walks | Zombies ignore P2 while still and for 5 s after moving | Watch the zombies |  |
| DS9 | Together | P2 comes back to the Angels after DS7 | They hunt P2 again | Play it | Protection ended, hunted again |
| DS10 | You | P2 right-clicks the world map, then P1 | P2 has no Zone Manager option, P1 has it and saved zones show | Look at both menus |  |
| DS11 | Together | P1 is hunted and logs off near the Angel, P2 stays 200+ tiles away; P1 logs back in | Statue still where it was, hunts again | Log off and in, look at the statue | Its place before and after |
| DS12 | Together | Trap one Angel with a mirror and a pair with each other, restart the server | All still trapped, same places and poses | Trap them, restart, look | Places, poses and traps before and after |
| DS13 | Together | Both run about with several Angels out for 5 minutes | No hitches; I read the server log for the numbers | Play, note the time of a hitch | Tick times on the server |
| DS14 | Together | An awake Angel within 5 tiles of P2, P1 more than 5 tiles from every Angel | Only P2 gets full panic and rising stress | Look at both moodles | Panic and stress of both |

- Result: closed 2026-12-31 without being played, replaced by "Dedicated 1" further down, which takes its steps from here.

## Batch 12: Fear (v0.5.8, RM-23)

Hosted game or single player, debug logging on, god mode, invisible and ghost mode **off**, not a Veteran (Desensitized).

| ID | Steps | Expected |
|---|---|---|
| FE1 | Walk up to a gravestone without waking it (keep your back to it), stand within 5 tiles | No panic from it |
| FE2 | Look at it from within 5 tiles so it wakes | Panic moodle jumps to its highest level at once |
| FE3 | Stay within 5 tiles for 2 minutes, watching it | Panic stays at the top; stress moodle appears after about 30 s and reaches its highest level in about 2 minutes |
| FE4 | Get more than 5 tiles away and stay away | Panic fades over about a minute; stress stops rising and fades slowly |
| FE5 | Look away and let a hunting Angel come up behind you | Panic jumps to the top as it comes within 5 tiles |
| FE6 | Stand one floor above or below an Angel | No panic from it |

- Progress (owner, 2026-12-25, hosted, v0.5.8 on 42.23.0): FE1, FE2, FE3, FE4, FE5, FE6 pass

- Result: batch closed. Log: panic 100 the moment an Angel came within 5 tiles, 99-100 all the time near one. Longest stay near one 59 s: stress 0.13 to 0.59, so about 2 min 10 s from calm to the maximum. The highest stress logged was 0.59; the maximum itself is not in the log. Stress fell 0.17 to 0.13 in 79 s away from them. No errors from the mod.

## Batch 13: The Mimic, risk test part 1 (v0.5.9, RM-24)

Hosted game, disposable world, admin, **debug logging on**, **god mode, invisible and ghost mode off**. A gun with bullets, open ground, no other zombies near.
Right-click the ground > **Mimic test**. The copy stands still when it would walk into something. Its hits, misses and health left show above its head.
Bring first aid; the copy's shots really wound you.

| ID | Steps | Expected |
|---|---|---|
| MP1 | Gun in hand, bag on: "Copy of me, 8 tiles ahead". Then take off a jacket, and swap weapon | Same clothes, hair, skin, bag and gun as you, no rotten skin; changes along with you within a second; no growl, never attacks |
| MP2 | Walk to the sides, towards it and away; run, sprint, crouch, turn on the spot; aim and walk while aiming | Mirrors each move, feet and body in step, no visible jumping or sliding back |
| MP3 | Face it, aim and shoot, with "Shot delay" 0.5 s, then 0 and 3 s. Again with a wall between you | It fires after that delay and "its shot hit" shows with a wound on you; behind the wall "missed: stopped by a wall" |
| MP4 | Shoot it from about 9 tiles, then from 12 tiles ("Stop copying" makes it stand still). Also hit it with a melee weapon | 9 tiles and melee: health goes down. 12 tiles: "NO damage (too far)". It never staggers, falls or dies before its 20 health are gone |
| MP5 | "Stop copying", "Set it on fire", stand within 9 tiles, then beyond 12 tiles | Near: health drops every second. Far: "NO damage (too far)", health stays the same |

- Progress (owner, 2026-12-26, hosted, v0.5.9 on 42.23.0): MP4, MP5 pass; MP1, MP2, MP3 fail

- Result: batch closed. MP1: a plain zombie until a gun was equipped, then it looked right; taking a top off didn't show, and vanilla's fishing code gave an error at each weapon change. MP2: copies, but can't cross tall fences; the lunge over low fences stays (owner). When the two meet it steps back with the player: expected for now, the leap at melee range (MIMIC.md) replaces it. MP3: all 13 shots came 500-508 ms after the player's at a 0.5 s delay, 12 hit; god mode was on for 11 of those; the owner confirms it did wound them with god mode off (2026-12-26); 0 s, 3 s and the wall were not in the log. After being shot it slid about in its last pose. MP4: 15 shotgun pellets from 9.9 tiles or less killed it, none of 29 from farther away counted. MP5: 0.46 health a second near, nothing beyond 10 tiles.

## Batch 14: The Mimic, risk test part 2 and retests (v0.5.11, RM-24)

As batch 13: hosted game, disposable world, admin, right-click > "Mimic test". The grey box body and borrowed animations are stand-ins. Restart the game first (new models and animations). **God mode off** for MP19 and MP9; it may be on for the rest. If a look doesn't change, note whether you were in Viewpoint's first-person view.

| ID | Steps | Expected |
|---|---|---|
| MP16 | Empty hands: spawn the copy. Take a top off, put it back on, equip a gun | Looks like you from the start, each change shows within 2 seconds, no error |
| MP17 | Gun in hand, "Stop copying" off: shoot it several times, also with a melee weapon, then walk and run about | It keeps copying with moving legs, no sliding in a fixed pose |
| MP18 | Lead it to a tall fence and to a low one by walking away from it | It climbs the tall one like a player and lunges over the low one, then copies on |
| MP19 | Shoot at it with the delay at 0.5 s, 0 s and 3 s, then with a wall between you | It fires after that delay, the wall stops it |
| MP6 | "True form, 8 tiles ahead". Then "stand still", "walk at me", "run at me" | A grey box figure with long arms and legs, nothing of a human or clothes under it; arms bend in the right places, feet on the ground |
| MP7 | Spawn a copy, "Change into its true form", "Change back into me", a few times | It changes on the spot, with no naked zombie in between |
| MP8 | Copy near you, stand still: eat, read a book, bandage, craft something, reload a gun | It does the same with empty hands; when reloading it keeps the gun. Afterwards it holds your weapon again |
| MP9 | "Leap at me and choke me", once tapping the shown key fast (Space, left, right click; the key changes), once doing nothing | It runs up, leaps, you lie on your back with it over you. Fast tapping wins and pushes it off, doing nothing says "here you would die". You get up and can walk and fight again both times |
| MP10 | "M.A.D. on", look round, shoot at targets; then "M.A.D. off" | A small clear circle, blurred and dark beyond it, noticeably more misses; all normal again after switching it off |
| MP11 | "Put its body item in my bag"; also look through the body from MP14 and try to take everything | Gone from your bag within a second or two; the body shows no such item |
| MP12 | Near a closed door: "Knock at the nearest closed door" | 3 slow knocks, the door shakes each time and takes no damage |
| MP13 | "Double XP on", do something that gives XP; then off. Once more with FMG-RNGesus on if you can | Gains twice as much, only while on |
| MP14 | Hold a weapon (best: one with FMG-RNGesus gems), spawn a copy, "Kill it now". Then kill one with shots | Smoke, it falls in its true form, one body with one weapon like yours, gems and all, and no other loot |
| MP15 | Copy near you: "Take me 200 tiles away", wait 10 seconds, "Take me back". Then save, quit and start the world again | It is back within a few seconds both times, one only, and no plain zombie where it stood |

- Progress (owner, 2026-12-26, hosted, v0.5.11 on 42.23.0): MP16, MP19, MP6, MP7, MP10, MP12 pass; MP17, MP18, MP8, MP9, MP13, MP14 fail

- Result: batch closed; MP11 and MP15 were not marked and move to batch 15. No errors from this mod during play. MP17: copies well while aiming and walking, but slid for a moment at each shot or swing on the move; it went over fences like a zombie, the owner wants the player's jump. MP18: never climbed a tall fence. MP8: copied the actions, but empty-handed; the owner wants the same item in its hand; no reload was copied (weapon mod with its own reload names). MP9: works; four struggles lost with up to 20 right keys, the bar changed its length; the owner wants a 3D button and blocks filling up (drafts: Workbench, Approvals > UI). MP13: skill XP doubled, but not on the FMG-RNGesus weapon, and neither the number over the head nor the skill tab showed it. MP14: both bodies held one exact copy of the weapon (35 of 35 and 40 of 40 pieces of extra data), but afterwards no new Mimic appeared: the game reused the killed zombie and never sent it to the player. MP11: the log shows the item taken away within half a second, 3 times.

## Batch 15: The Mimic, risk test retests (v0.5.14, RM-24)

As batch 14: hosted game, disposable world, admin, right-click > "Mimic test". Restart the game first (new animations). God mode off for MP9.

| ID | Steps | Expected |
|---|---|---|
| MP14 | Hold a weapon, spawn a copy, "Kill it now". Spawn another and kill it with shots. Do this 4 or 5 times in a row | A new Mimic appears every time; one body each with one weapon like yours |
| MP17 | Gun in hand: shoot while walking to each side, forwards and backwards. Same with a melee weapon | Its legs keep walking while it shoots or swings, no sliding |
| MP18 | Lead it to a low fence walking, running and sprinting, then to a tall fence out in the open (not part of a building) | Goes over both like a player, no zombie lunge, lands on the other side and copies on |
| MP8 | Copy near you: eat a burger, read, saw logs, bandage, reload a gun (once a vanilla one if you can). Also walk while eating | The same item in its hand as in yours, the same movement; your weapon again afterwards. A modded gun shows the closest vanilla reload |
| MP9 | "Leap at me and choke me": tap the shown key about 3 times a second, then once doing nothing. Watch the new broken gravestone button and stone ring | The ring starts yellow, turns red as you lose and green as you win; full, it frees you in about 5 seconds. Each key looks different and sinks in when tapped; doing nothing loses. A right click never opens the game's menu, and after the struggle the menu works again |
| MP13 | "Double XP on": look at the skill tab, do something that gives XP, then use an FMG-RNGesus weapon. Read a skill book if you have one. Then off | The skill tab shows the multiplier, the number over your head is the doubled one, the FMG-RNGesus weapon gains double; a book's own multiplier stays after switching off |
| MP11 | "Put its body item in my bag"; also try to take everything from a body of MP14 | Gone from your bag within a second or two; the body shows no such item |
| MP15 | Copy near you in the open: "Take me 200 tiles away" (200 tiles east), wait 10 seconds, "Take me back". Then save, quit and start the world again | It is back within a few seconds both times, one only, and no plain zombie where it stood |

- Progress (owner, 2026-12-26, hosted, v0.5.14 on 42.23.0): MP11, MP15 pass; MP14, MP17, MP18, MP8, MP9, MP13 fail
- Result: batch closed. The game was not fully closed since the update, so 84 new animations never loaded (MP17 slide, part of MP18). Real bugs: bullets hit the arms the copy holds before its face, counted as 1/20 (MP14); a plain zombie swap right after a spawn (MP14); the game's own fence lunge (MP18); no actions while walking (MP8); the push back jumps and the choke looks like a zombie eating (MP9); double XP not tied to the kill (MP13). Fixes in v0.5.15, retests in batch 16; the choke, struggle and kick-off animations come separately.

## Batch 16: The Mimic, risk test retests 2 (v0.5.15, RM-24)

As batch 15: hosted game, disposable world, admin, right-click > "Mimic test". **Close the game completely (Quit to desktop) and start it again before testing**: new animations only load then, going back to the main menu is not enough.

| ID | Steps | Expected |
|---|---|---|
| MP14 | Aim at the copy's head from 2 to 8 tiles and shoot until it dies. Spawn another and do it again, 4 or 5 times in a row | Every hit takes at least about as much as a body shot ("arm or leg" in the message when an arm was in the way), the head more. No second zombie behind a new Mimic |
| MP17 | Gun in hand: shoot while walking to each side, forwards and backwards. Same with a melee weapon | Its legs keep walking while it shoots or swings, no sliding |
| MP18 | Lead it over a low fence walking and running; also walk and aim sideways along a low fence that it faces | Goes over like a player, never the zombie lunge; sideways along the fence nothing happens |
| MP8 | While walking: eat a burger, drink a bottle, reload a gun forwards and backwards, bandage an arm | It walks and does the same with its hands, the item in hand |
| MP9 | "Leap at me and choke me" and win the struggle (the choke itself still looks the same) | It slides back off you in under a second, no jump |
| MP13 | Look at the skill tab, kill your Mimic, look again. Then do something that gives XP, and use an FMG-RNGesus weapon | You say "Fought off Death: double XP for 5 days"; the skill tab shows the multiplier arrows, the number over your head is doubled, FMG-RNGesus gains double |

- Progress (owner, 2026-12-26, hosted, v0.5.15 on 42.23.0): MP13, MP14, MP18, MP9 pass; MP17, MP8 fail
- Result: batch closed. MP17 no longer slides, but the walk started over after every shot; MP8 the same, and eating or reloading began again whenever the player stopped or started walking. Cause: the game starts every animation at its first frame. Fixed in v0.5.16, retests in batch 17. MP9 passes for the smooth push back; choke and kick-off animations wait for the 3D model. New: settings for the XP multipliers, item XP for killing a Mimic or trapping an Angel (RM-30).

## Batch 17: Smooth steps, XP settings and the Mimic's real body (v0.5.17, RM-24, RM-27, RM-30)

Hosted game, disposable world, admin, FMG-RNGesus on, **god mode, invisible and ghost mode off** for IX2 and IX3. **Quit to desktop and start the game again first** (new animations). Settings: Sandbox > FMG Things in the Dark.

| ID | Steps | Expected |
|---|---|---|
| MP17 | "Mimic test", copy near you, gun in hand: walk and shoot several times in a row, also sideways and backwards. Same with a melee weapon | One continuous walk; the steps go on under each shot or swing |
| MP8 | Eat, drink and reload; meanwhile stop and start walking a few times | The hands go on where they were, the walk starts and stops under them |
| IX1 | Hold an FMG-RNGesus weapon and wear a levelling item, note their XP, kill your Mimic | "Mimic killed: +75% XP on N items"; each gains 75% of what its level needs |
| IX2 | Same items: trap an Angel with a mirror while it hunts you | "Angel trapped: +20% XP on N items" |
| IX3 | Take the mirror away, trap the same Angel again the same day | Nothing more; it pays again after 1 in-game day |
| IX4 | Set the skill multiplier to 16 and the FMG-RNGesus one to 3, kill a Mimic, gain skill XP and weapon XP | Skill tab shows 16x, the weapon gains 3 times as much |
| TF1 | "Mimic test", true form, let it stand near you; zoom all the way in and out | The approved model instead of the boxes, about 2.35 m beside your 1.8 m; drawn lines sharp close up, no flickering dots far away, a dark line round it |
| TF2 | Watch it stand for 10 seconds | The mouth slowly opens and closes, the long fingers curl and open; jaw and fingertips stay attached |
| TF3 | Let it walk, then run at you | Long steps, feet don't slide much, mouth wide open while running; no torn or stretched skin |
| TF4 | Let it leap and pin you | Arms out, mouth snaps, fingers close (the hold itself: CH2 in batch 18) |
| TF5 | Kill it in its true form, then look at it in a dark room and in daylight | It falls on its back without breaking apart; its face can be made out in both |

- Result: batch closed, 2026-12-27, v0.5.29, single player. 8 pass, 2 fail, 1 skipped (IX4, goes on in batch 22). MP17: fine except calling with Q while walking sideways. MP8: slides and pauses once before and after a reload, a Guns of Marz revolver reloads with another animation, a burger is eaten with one hand on the move, a plate is only carried on the move.

## Batch 18: The fight up close and the taken body (v0.5.18, RM-28)

Same session as batch 17. **Quit to desktop and start the game again first** (75 new moves). God mode, invisible and ghost mode **off**, except where a step says so. New copies fight: come within about 2 tiles and they change. "Fight: on" in the menu switches that off.

| ID | Steps | Expected |
|---|---|---|
| CH1 | Spawn a copy, walk up to it | It doubles over, falls on its hands, smoke, unfolds as the Mimic, crouches and leaps; no flash of a wrong body |
| CH2 | Let it catch you 3 times with each: a two-handed weapon, a one-handed blunt one, a knife, empty hands | You go down from your own stance; the choking hand changes each time (left, right, both); you hold the weapon across, hit, stab or hold its wrist, and kick all the time |
| CH3 | Win a struggle in the open, then one with a wall about a tile behind the Mimic | Kicked about 3 tiles away in one smooth throw; the wall stops it. You get up and can move again |
| CH4 | Watch it after the kick | Kneels, goes back down, smoke, gets up as you with your weapon in hand and copies you again |
| CH5 | Kick it off 3 times, near a house or a corner | The third time it turns and runs. Once it is round the corner or behind you it is gone; you say "Fought off Death" |
| CH6 | Kick it off 3 times and shoot it while it runs | Dies in its true form, no weapon on its body |
| CH7 | **God mode on**, lose a struggle with a weapon in hand | The grip opens, the weapon falls on the floor. It pulls you up, tears your mouth open and squeezes itself inside. Then you can move again |
| CH8 | God mode off, lose. Come back with the new character, stop about 12 tiles from your body, then go closer | You die lying there. The body stays still at 12 tiles; within 10 it gets up, takes the weapon and comes for you |
| CH9 | "Taken body 14 tiles ahead, my weapon beside it": once with a melee weapon, once with a loaded gun. Walk up to it, then run round a house | Hits you with that weapon; shoots until the gun is empty, then shoves and stomps. Goes round walls (a closed door stops it for now) |
| CH10 | "Taken body 14 tiles ahead, no weapon" | Shoves you to the floor and stomps |
| CH11 | Kill the taken body | Dies like a zombie and stays dead, has your clothes and its weapon; no "Fought off Death" |
| SN1 | True form, let it stand, walk and run at you; walk away from it and back | Your growl goes round without a gap, growl and panting while it runs; it comes from where the Mimic is and gets quieter with distance |
| SN2 | Spawn a copy, let it change, leap and choke you, then kick it off | A sound for the change, the leap, the struggle (no gap however long it takes) and a bang as your foot hits it. Quiet again once it copies you |
| SN3 | "Show a move": Laugh, then "Knock at the nearest closed door" | Loud laugh while it laughs; 3 knocks with a quiet, menacing laugh behind them |
| SN4 | Shoot it a few times in its true form, then kill it | A short sound with each hit, a longer one as it dies |
| SN5 | God mode off, lose a struggle and stay on the death screen for a minute, then make a new character | The losing sound starts as the grip opens and keeps going round; it fades when you click for a new character |
| SN6 | Kick it off 3 times and let it get away (CH5 again) | The running sound fades as it disappears; it is gone at once and no error shows |

- Result: batch closed, 2026-12-27, v0.5.22, single player. CH2, CH3, CH5, CH11 pass. CH1, CH4: the smoke has to hide the change itself. CH6: got stuck on the run, errors at fences, should give the weapon copy. CH7: the face stretched, then bald. CH8, CH9, CH10: the body vanished when coming close. SN1 to SN6: no sound at all, 1,217 errors. SN5: the Mimic doesn't shrink on the way in. Also: random zombies in Mimic skin, half its skull missing beside a wall, the taken body too fast, stopped by doors, zombie noises, lost items. Fixes in v0.5.23.

## Batch 19: Fight and taken body, new look, retests (v0.5.27, RM-25, RM-27, RM-28, RM-29)

**Quit to desktop and start the game again first.** God mode, invisible and ghost mode **off**, except where a step says so. Batch 17 can be done in the same session. Screenshots: point at a test and press Ctrl+V.

| ID | Steps | Expected |
|---|---|---|
| MD1 | Spawn a copy 15 tiles ahead and let it come close, then walk away from it | The screen gets M.A.D. stronger the closer it is, but you can still see it come and copy you: clear for about 7 tiles round you when it is right beside you. Farther out it is very blurred and only somewhat darker, things that move can still be noticed |
| MD2 | Stand next to it, aim with the right mouse button and look round; open your inventory | Still playable: the picture shakes but doesn't drift or jump, people and ground shake together, menus stay still and clear |
| MD3 | Kill it; spawn another and kick it off 3 times; spawn another and die | The screen is normal again within about 3 seconds each time, and after a new character |
| VD1 | "True form, 8 tiles ahead", by day, then at night | Dark blood red with small eyes. By day no part of the red shines; at night it is nearly black and only eyes and teeth are lit. No bright red or missing parts |
| VD2 | Look at it from all sides while it stands, walks and runs | Fewer, shorter and softer black shreds than before, a larger soft-edged pool under it. Never over its face or body, nothing flickers |
| VD3 | Let it walk or run across a room, over grass, up to a wall and out of a door | A soft dark trail without rings or scales closes behind it within about 4 seconds; nothing shows through walls (right beside a wall the trail may be missing). It stutters no more than before |
| BD1 | Get hurt and bandage a hand or forearm, spawn a copy, let it change into its true form | No white patch or bandage on its arms or hands |
| VD4 | Let it change into its true form and back, kill it, "Remove it" | A copy has no void; after each the ground is normal again |
| IC1 | Spawn a copy, then "Double XP on" and "Fear of My Reflection icon on"; point at each icon | Three round icons in a column left of the moodles, the size of the moodles, each with its name and text. M.A.D. gets redder the closer it is |
| IC2 | Switch them off again, remove the copy; also once with FMG-RNGesus and one of its buffs on screen | Each icon goes; the two columns don't cover each other |
| CV1 | Listen to the copy from 3, 6 and 12 tiles, hit it; then let it change and leap | The copy is very quiet and silent from 10 tiles on. Full volume from the change on, while it leaps, chokes and runs away. A taken body is at full volume all the time |
| SK1 | Walk or drive through a town with many zombies | No ordinary zombie wears the Mimic's skin (ones already in an old save can still have it: use a new world) |
| CH1 | Spawn a copy, walk up to it; watch it change back after a kick too | The smoke is black and torn like the shadow on its body and on the ground, no grey; the body changes unseen inside, then it runs over into the pool without a jump |
| CH6 | Kick it off 3 times and hit it while it runs, also near fences | It keeps running, over fences and through doors. Killed: a copy of your weapon is on its body. No errors |
| HD1 | True form: look at the back of its head beside a wall, then in the open | A whole skull in both places |
| CH7 | **God mode on**, lose a struggle | It gets thin and slides into your mouth, as in Blender. No flicker or odd shapes after about 1.5 s, when its body is exchanged for the thin one. No stretched face, you keep your hair and beard |
| FN1 | True form: run at me, a **low** fence between you and it, first with 5 tiles of run-up for it, then with it standing right at the fence | Over it in its stride with one hand on the rail, lands and runs on; no zombie lunge, no sliding |
| FN2 | The same with a **tall** fence. Hit it once while it is on top | Climbs up, crouches on top, comes down the other side; the hit doesn't leave it hanging |
| CH8 | God mode off, carry several weapons and things, lose. Come back with the new character, walk up to your body slowly, back off a few tiles, come closer again | It doesn't vanish; it gets up within 10 tiles, takes its weapon and comes for you |
| TB1 | Fight it hand to hand | Half a second before it strikes and after each blow you land; you can fight back |
| TB2 | Run into a house: door shut, door locked, windows only; also over a low and a tall fence | Opens the shut door, breaks the locked one, smashes a window and climbs in, goes over both fences |
| TB3 | Listen to it, then kill it and open its body | No zombie noises: the Mimic's growl, its running sound, a grunt when it strikes or is hit, a quiet laugh now and then. Everything you carried when you died is there |
| CH9 | "Taken body 14 tiles ahead, my weapon beside it", once with a loaded gun; then the one without a weapon | Uses that weapon, shoots until empty; without one shoves and stomps. Its body also has a hammer and a can of soup |
| SN1 | True form: stand, walk, run, walk away from it and back | Growl without a gap, panting while it runs, quieter with distance |
| SN2 | Let a copy change, leap, choke you, kick it off; let it get away after the third kick | A sound for each, growling quietly as a copy, the running sound fades when it is gone |
| SN3 | "Show a move": Laugh; then "Knock at the nearest closed door" | Loud laugh; 3 knocks with a quiet laugh behind them |
| SN4 | Shoot it in its true form, then kill it | A short sound with each hit, a longer one as it dies |
| SN5 | God mode off, lose, stay a minute on the death screen, then a new character | The losing sound goes round until you click for a new character |

- Result: batch closed, 2026-12-27, v0.5.27, single player. 23 pass, 5 fail. MD3: the shadow left after its death has sharp cut-offs, flames should go out. VD2: flames too sharp. VD3: slides behind a slower player, running sound starts over. IC1: other texts, and the fear does nothing at a mirror. CH7: face still stretched in god mode; should only follow in god mode. VD4 was marked fail with "not sure what you meant" and counts as pass: a killed copy leaves a Mimic's body on purpose. New asks: zombies keep 10 tiles away from a fight, the taken body flinches like a player, moodles as large as our icons.

## Batch 20: Soft flames, own voice, fear, fight without zombies (v0.5.28, RM-25, RM-27, RM-28, RM-29)

**Quit to desktop and start the game again first** (22 new or changed animations). God mode, invisible and ghost mode **off**, except in GM1. Batch 17 can be done in the same session.

| ID | Steps | Expected |
|---|---|---|
| FL1 | "True form, 8 tiles ahead", look at it standing, walking and running, by day and at night | The flames on its body are soft and smoky, no spikes; never over its face, no hard lines between them, no flicker |
| FL2 | Sandbox: "Black flames beside the Mimic" off, look again; then on | Off: no tall flames beside it, those on its body and the ground stay. On: they are back |
| DD1 | Kill it in its true form, then once as a copy. Wait 2 minutes by the body | The flames go out as it falls, only the body is left. The shadow under it has soft edges, stays about a minute and a half and fades away |
| DD2 | Try to pick up its body: right click and the grab key; then an ordinary zombie's | The Mimic's can't be grabbed (greyed out in the menu), the zombie's can |
| RN1 | True form, run at me: walk away from it, jog, sprint, stop and go | Its steps match its speed, no sliding; it stays close behind; the running sound goes on without starting over |
| VO1 | As a copy: swing a few times, shove, press Q to shout, whisper while sneaking. Stand within 10 tiles | It makes the same noise in your character's voice, half a second later, from where it stands; its quiet growl goes on beneath |
| VO2 | The same in front of a taken body | Only the Mimic's sounds |
| GM1 | **God mode on**: walk up to a copy; then "true form, run at me" | It copies and follows, never changes up close, never leaps |
| GM2 | God mode off, let it pin you, switch god mode on during the struggle | It lets go of you; your face is normal |
| CH7 | God mode off, lose a struggle, make a new character and look at both: your old body and yourself | No stretched face on either, hair and beard are there |
| ZO1 | Fight a Mimic with 5 to 10 zombies about; also let it kill you, and kill it | Zombies come up to about 10 tiles and wait; nearer ones walk off. Nobody interrupts. A few seconds after it is over they come again |
| TB1 | Hit a taken body with a weapon from the front and from behind, then shove it | It flinches like a player taking a blow, then waits half a second; a shove still pushes it back |
| FR1 | "Fear of Reflections on"; stand up to 5 tiles in front of a bathroom cabinet or wall mirror, look at it, turn your back; "off" | Full panic at once while you face it; none with your back to it (it fades). Off: nothing. Not with a Desensitized character |
| FR2 | Lose to a Mimic, make a new character | It has the Fear of Reflections icon at once |
| IC1 | Point at the icons | "You Fought Yourself and Won!" and Fear of Reflections: "Can't Look at a Mirror, Anymore." |

- Result: batch closed, 2026-12-27, v0.5.28, single player. 13 pass, 2 fail. VO1: no hand to the mouth with a shout or whisper, hardly any grunts (3 of more than 20). ZO1: zombies kept away in the struggle only, not whenever the Mimic is near. Notes: FL2 a changed setting counted only after a restart; IC1 texts should say again what the effects do; the taken body slides beside a moving player instead of fighting.

## Batch 21: Shouts and grunts, zombies that wait, a taken body that fights on the move (v0.5.29, RM-25, RM-28, RM-29)

**Quit to desktop and start the game again first** (72 new animations). God mode, invisible and ghost mode **off**. Batch 17 can be done in the same session.

| ID | Steps | Expected |
|---|---|---|
| VO1 | As a copy, within 10 tiles: press Q standing, walking and running, then sneaking; once with a two-handed weapon | Half a second after you it puts its hand to its mouth the same way, with the sound, and goes on walking if you walk |
| VO3 | As a copy: swing 10 times quickly, shove, stomp; try a one-handed, a two-handed and a heavy weapon | It grunts with every blow it copies. A gun: no grunt |
| ZO1 | 5 to 10 zombies about, then "Copy of me, 8 tiles ahead", no fight. Walk around, also towards the zombies | Within 20 tiles of the Mimic none attacks you: they come up to about 10 tiles, nearer ones walk off. Go on into a fight and lose or win it: the same |
| ZO2 | Stand still and watch the ones that wait; then "Remove it" | Turned to you, shuffling about now and then, like zombies that see you but can't reach you. About 4 seconds after the Mimic is gone they come for you |
| TB4 | "Taken body 14 tiles ahead, my weapon beside it" with a melee weapon: let it reach you, then walk away from it, sideways and in circles | No sliding: it keeps beside you in a fighting stance, steps at its own speed, and swings while it walks |
| TB5 | Run from it, stop, run again; then the same with "no weapon" | Runs after you, takes up its stance as you stop, waits half a second before the first blow. Without a weapon it shoves on the move too |
| FL2 | True form ahead, then change "Black flames beside the Mimic" in the game's settings panel without restarting | The tall flames go and come back at once |
| IC1 | "Double XP on" and "Fear of Reflections on", point at the icons | The texts of batch 20 plus what they do: double XP for skills (and gear with FMG-RNGesus), panic at mirrors |

- Result: batch closed, 2026-12-27, v0.5.29, single player. 7 pass, 1 fail. ZO1: zombies near the Mimic no longer attack, but stand still instead of walking away. Note: the Mimic's dead body has its head cut off. New asks: a sandbox switch for Mimics, and one for whether other zombies attack while a Mimic is near.

## Batch 22: Zombies that walk away, whole body, reloads and meals, two switches (v0.5.30, RM-24, RM-25, RM-27, RM-29, RM-30)

**Quit to desktop and start the game again first** (new animations). God mode, invisible and ghost mode **off**.

| ID | Steps | Expected |
|---|---|---|
| ZO1 | 5 to 10 zombies about, some close to where the Mimic will be, then "Copy of me, 8 tiles ahead". Walk around | None attacks. Those within 10 tiles of you or of the Mimic walk away and wait outside, turned to you |
| SB1 | Settings panel: "Zombies keep away from a Mimic and its victim" off, then on again | Off: they come for you as always. On: they leave again |
| SB2 | A copy ahead, then "Mimics" off; try "Copy of me" from the menu; "Mimics" on, try again | Off: it is gone within a second or two and no new one can be made. On: works again |
| DD3 | Kill the Mimic 4 times, standing north, east, south and west of it, once more as a copy | The whole body lies there each time, head, hands and feet |
| MP17 | Copy near you: hold aim, walk forward, backward and to both sides, press Q each time | Hand to the mouth, legs step the way it goes, no sliding |
| MP8 | Reload the Python and another gun standing still, then while walking in all directions, aiming and not | Standing: the same reload as yours, at your speed. No pause and no sliding before or after. On the move a Guns of Marz gun shows the nearest vanilla reload |
| MP8E | Eat a burger, something from a plate, from a bowl and from a can, drink, standing and walking | The same way of eating as yours, also on the move |
| IX4 | Set the skill multiplier to 16 and the FMG-RNGesus one to 3, kill a Mimic, gain skill XP and weapon XP | Skill tab shows 16x, the weapon gains 3 times as much |

- Result: batch closed, 2026-12-27, v0.5.30, single player. 6 pass, 2 fail. MP8: all as intended but gets stuck before and after a reload while walking. DD3: lying east-west its upper body is missing (screenshot). Causes found, fixes in v0.5.31, retests in batch 23.

## Batch 23: The haunting, a copy that runs at you, reload and dead body (v0.5.33, RM-24, RM-25, RM-26, RM-29)

**Quit to desktop and start the game again first** (one animation changed). God mode, invisible and ghost mode **off**. HA tests: right-click > Mimic test > **Haunting**; stand inside a house with its doors and windows shut, no Mimic out.

| ID | Steps | Expected |
|---|---|---|
| MP8 | Reload the Python and another gun while walking in all directions, aiming and not | It keeps stepping before, during and after the reload; no stop, no sliding |
| DD3 | Kill the Mimic 4 times, standing north, east, south and west of it, once more as a copy | The whole body each time, hands and feet too |
| RU1 | "Copy of me, 15 tiles ahead", fight on. Turn your back to it and stand still; do it again and look round before it reaches you | It sprints at you. Looked at, it stops and copies you again. Not looked at, it changes and leaps |
| RU2 | Walk and run away from it with your back to it, once over a fence, once into a house and shut the door | It keeps after you, over the fence with a player's moves, through the door |
| RU3 | God mode on, back to it | It follows to about 3 tiles and never leaps |
| HA1 | "First visit now", don't open | 3 slow knocks at the nearest outside door or window, a whisper after them, three times in 40 seconds. Then nothing more, no icon |
| HA2 | "First visit now", open that door or window; once more at a window | Black smoke, a sound, you cough twice, full panic, icon "I feel like I am being watched" (door ajar with eyes) |
| HA3 | "Set: stage 0", "Second visit now", open the door within a minute and look out | It stands there in its true form, stares, laughs and runs into the dark. Full panic and stress, icon "What was that!?" (shocked face). No "Fought off Death" |
| HA4 | The same, but look away from the door as it opens (or open it and walk off) | After about 4 seconds it laughs and runs all the same |
| HA5 | The same, but shoot at it, once hit it with a melee weapon | It steps aside, takes no damage and runs. After the shot: M.A.D. screen and icon for 1 in-game day |
| HA6 | The same in a house with a garage | A door without a window or the garage door, never a glass door while there is another one |
| HA7 | "Set: stage 1", then "24 hours without a step" twice, wait 2 seconds; twice more | Icon changes to the stage 0 one, then goes away |
| HA8 | Settings: first day 1, chance 100. "Set: no stage", be inside a house at 22:00, then "How does it stand?" | It says in how many hours it comes, and it comes, before 04:00. Outdoors: no visit |
| HA9 | Sleep in a house on such a night | The knocks wake you, a bit more tired |

- Result: batch closed, 2026-12-27, v0.5.33, single player. 5 pass, 8 fail, 1 skip. DD3: only the north-facing body, head cut a little. RU2: doesn't stop when looked at over a fence or through a window. HA1: no whisper, a lower laugh, windowless doors and garage doors only. HA2: wants a smoke and shadow trail running off. HA3, HA4: seen from outside it must laugh and run too; the laugh was cut short. HA5 skipped: a shot is no longer a condition for M.A.D. HA8, HA9: always "no visits planned"; cause: god mode was still on from RU3, and the text didn't say so. New asks: throw of 5 tiles, struggle difficulty, gone only at 30 tiles and out of everybody's sight, Fought off Death only for a kill. All in v0.5.34, tests in batch 24.

## Batch 24: Second look at the haunting, struggle difficulty, driving it off (v0.5.34, RM-24, RM-25, RM-26, RM-28, RM-29)

**Quit to desktop and start the game again first** (one animation changed). God mode, invisible and ghost mode **off**, all session. HA tests: right-click > Mimic test > **Haunting**; stand inside a house with its doors and windows shut, no Mimic out.

| ID | Steps | Expected |
|---|---|---|
| DD3 | Kill the Mimic so that its head points to the top of the screen; one more the other way round | Whole head and whole body |
| RU2 | Copy ahead, fight on: look at it over a fence, then through a window; then turn your back | Looked at, it stops and copies you, fence or window between or not. Back turned, it comes |
| HA1 | "First visit now", don't open. Once more in a house with only windows and glass doors | 3 slow knocks and a low, quiet laugh, no whisper, only at a door without a window or a garage door. With only glass doors: no visit |
| HA2 | "First visit now", open that door | No Mimic: a shadow and a trail of smoke run away from you, up to 8 tiles, then are gone. Cough, panic and icon as before |
| HA3 | "Set: stage 0", "Second visit now", open the door and look out | It stares, laughs the whole laugh, then runs. It is gone only when 30 tiles away and out of sight |
| HA4 | The same, but look away as the door opens | After about 4 seconds the whole laugh, then it runs |
| HA10 | "Second visit now", don't open: leave by another door and look at it from outside | It laughs and runs all the same, the icon is the stage 1 one |
| HA11 | Shoot and hit it during HA3 or HA10 | No damage, it can't be killed. The shot gives no M.A.D. |
| MD4 | Walk towards a Mimic from 15 tiles away, then back off again | M.A.D. starts at 10 tiles, is full at 2, and fades again beyond 10 |
| HA8 | Settings: first day 1, chance 100. "Set: no stage", be inside a house before 22:00, then "How does it stand?"; once more with god mode on | It says in how many hours it comes, and it comes before 04:00. With god mode on it says that this is why nobody comes |
| HA9 | Sleep in a house on such a night | The knocks wake you, a bit more tired |
| ST1 | Difficulty Easy: let it choke you three times, win each time | The ring runs down a little faster each time. The kick throws it up to 5 tiles, time enough to get up |
| ST2 | The same on Normal and on Hard | Normal, second attempt, Strength 5: as it was until now. Hard: clearly faster |
| ST3 | Hard, Strength 0, then Strength 10 | With Strength 10 every key fills clearly more |
| ED1 | Win all three struggles and let it run | It runs until it is 30 tiles away and out of sight. No Fought off Death, no other effect |
| ED2 | Kill it as a copy, another one while it runs away | Fought off Death both times |

- Result: batch closed, 2026-12-27, v0.5.34, single player. 9 pass, 1 fail, 6 not tested (HA9, ST1-ST3, ED1, ED2: the screen went black, no error; now in batch 25). HA2 works, but the shadow's flames should be 60% thinner and lower. RU2 passed; the copy doesn't follow up the stairs. New asks: full panic as long as M.A.D. lasts, everybody hears the knocks of both visits, whoever sees it on the second visit gets stage 1. All in v0.5.35.

## Batch 25: Stairs, panic with M.A.D., struggle difficulty, driving it off (v0.5.35, RM-24, RM-25, RM-26, RM-28, RM-29)

God mode, invisible and ghost mode **off**, all session. If the screen goes black again: right-click > Mimic test > **The screen is black: note why**, then tell me the time.

| ID | Steps | Expected |
|---|---|---|
| RU4 | Copy ahead, fight on, near a house with an upper floor: go upstairs and wait; then the same downwards | It runs to the stairs, up or down step by step, and on to you. Look at it on your floor: it copies you again |
| RU5 | The same, but stop halfway on the stairs with your back to it | It waits at the end of the stairs until you step off |
| HA2 | "First visit now", open that door | The flames over the running shadow are 60% thinner and lower than before |
| MD5 | Let a Mimic come within 10 tiles, watch the panic icon; then get away or remove it | Full panic the moment M.A.D. starts, doesn't drop while it lasts, falls normally after it |
| HA12 | First visit, open the door: watch the panic icon | Full panic at once, falls normally from then on |
| HA9 | Settings: first day 1, chance 100, "Set: no stage". Sleep in a house on such a night | The knocks wake you, the picture comes back normally, a bit more tired |
| ST1 | Difficulty Easy: let it choke you three times, win each time | The ring runs down a little faster each time. The kick throws it up to 5 tiles, time enough to get up |
| ST2 | The same on Normal and on Hard | Normal, second attempt, Strength 5: as in v0.5.33. Hard: clearly faster |
| ST3 | Hard, Strength 0, then Strength 10 | With Strength 10 every key fills clearly more |
| ED1 | Win all three struggles and let it run | It runs until it is 30 tiles away and out of sight. No Fought off Death, no other effect |
| ED2 | Kill it as a copy, another one while it runs away | Fought off Death both times |

With two players (dedicated server, later): both hear the knocks of either visit within 40 tiles; whoever sees the Mimic on the second visit gets stage 1, panic, stress and M.A.D.

- Result: batch closed, 2026-12-27, v0.5.35, single player. 7 pass, 3 fail, 1 skip. HA2: the running shadow's flames were fine, the big puff at the door was meant. HA12: no panic, as god mode was on (20:58 to 21:04 in the log; the game resets all stats then). ST2: no difference to feel between settings or attempts. HA9 skipped: the owner plays without sleep, left for somebody who does. Changes in v0.5.36, tests in batch 26. Open question from RU4: how long doors should hold (one blow now), owner decides.

## Batch 26: Puff at the door, panic, struggle further apart, locked doors (v0.5.39, RM-25, RM-26, RM-28)

Small: can be done together with the first batch of stage 2.

| ID | Steps | Expected |
|---|---|---|
| HA2 | "First visit now", open that door | The puff at the door is 60% smaller and see-through; the shadow running off has its flames back |
| HA12 | God mode **off**. First visit, open the door, watch the panic icon | Full panic at once, falls normally from then on |
| ST2 | Strength 5: all three struggles on Easy, then Normal, then Hard | Each struggle clearly harder than the one before, each setting clearly harder than the last. Hard, second: a long fight. Hard, third: only by tapping much faster than you usually do (about 6 keys a second) |
| ST4 | Strength 0: all three struggles on Easy, Normal and Hard | Easy: all three can be won. Normal: the first two, the second only just; the third can't, however fast you tap. Hard: only the first |
| DO1 | A copy ahead, fight on: go into a house, lock the door, turn your back; once more with an unlocked door | Locked: it strikes the door once a second, a normal door breaks after about 4 seconds, a sturdy one after about 7. Unlocked: it just opens it |
| DO2 | The same with its true form ("run" from the menu) | It pounds on the door at the same speed, no laugh |

- Result: batch closed, 2026-12-27, v0.5.39, single player. 5 pass, 1 fail. HA2: the puff was still far too thick, and the shadow should run on, up to 30 tiles, and fade slowly. Measured: at its thickest the puff was 98% solid. Changes in v0.5.40, tests in batch 27.

## Batch 27: Stage 2, from the mirror to the end, and the puff again (v0.5.43, RM-25, RM-26)

God mode, invisible and ghost mode **off** unless a test says so. "Set" and "How does it stand?" are in right-click > Mimic test > Haunting; the second one says how far away it is. The game must have been closed to the desktop once (new sound). Bring a gun. "Set: stage 1" wakes the mirrors at once, by day too; after a real visit they wail only from 22:00 to 04:00.

| ID | Steps | Expected |
|---|---|---|
| HA2 | "First visit now", open that door, follow the shadow | The puff at the door and the smoke of the trail are see-through, 60% less solid. The shadow runs away from you up to 30 tiles, or into a corner, and fades there over 5 seconds |
| S21 | "Set: stage 1". Walk up to a mirror from the side or from behind a wall, then away again | From 10 tiles wailing (your option B) comes from every mirror near you (up to 4 at once), louder the closer you are, loudest within 1 tile, silent farther off. The stage stays 1. In another house the same |
| S22 | Step in front of that mirror, once facing it, once (set stage 1 again) with your back to it | Stage 2 at once: new icon, panic and stress full. The wailing plays right up to that moment. Then Lost Soul and the laugh together, once, as in your Workbench pick; then the idle sound, quiet, for 60 seconds, fading out slowly. The wailing is gone after 15 seconds |
| S33 | "Second visit now", open the door, then walk up to a mirror the same night. Ask "How does it stand?" | Stage 1, but the mirrors are quiet and don't see you. It says how many hours are left until 22:00, and that the 2 days are counting already |
| S34 | Then "24 hours without a step" once. Walk up to a mirror by day, and again between 22:00 and 04:00 (speed up time) | By day quiet, and it doesn't see you. At night they wail, and stepping in front of one gives stage 2 |
| S23 | "Set: stage 2" outdoors, look round, ask "How does it stand?" now and then | It starts 100 tiles away, after about 10 seconds it is 36 tiles away, then it runs up to you as your copy, mostly from where you don't look. Panic and stress stay full all the time |
| S24 | The same inside a house, downstairs, doors shut; once more upstairs | It finds its way in, by the doors and the stairs |
| S25 | Fight it: shoot it dead as a copy | Stage 2 is over, Fought off Death, panic falls. "How does it stand?" says no Mimic can touch you for 5 days |
| S26 | "Set: stage 2" again, win all three struggles, let it run | Once it is gone stage 2 is over, no Fought off Death. Nothing protects you: from the next night on a new one can come |
| S27 | "Set: stage 2", let it win | You die; the new character has Fear of Reflections, no stage 2 |
| S28 | "Set: stage 2", get into a car before it arrives; let it come and get out; then drive off for good | It waits as long as you sit in the car (or stops 8 tiles away). Drive off: it is left behind, comes after you, and is there again when you get out |
| S29 | Shoot it once or twice, then "Take me 200 tiles away" | It comes after you, with the health it had left (the text over it when you hit it) |
| S30 | "Set: stage 2", save and quit while it is on its way, load again | Still stage 2, it goes on from where it was |
| S31 | "Set: stage 2", then "24 hours without a step" twice, without letting it reach you | Back to stage 1, it leaves |
| S32 | Sandbox: health 3, delay 2 seconds, distance to hurt it 15 tiles; "Set: stage 2" | It dies after much less, its shots come 2 seconds after yours, hits count up to 15 tiles |
| S35 | Right after S25, with Fought off Death: "How does it stand?" the next night inside a house | No visit comes while you have the icon |

With two players (hosted or dedicated, later): one without a stage or at stage 0 sees the other's Mimic (copy, then true form): stage 1; a taken body: nothing; at stage 1 or 2 nothing changes; with Fought off Death nothing. Both at stage 1 at the same mirror: each gets stage 2 only when they step in front of it themselves. Both at stage 2: two Mimics at once, each only after its own victim, also when the two stand together; killing one leaves the other.

- Result: batch closed, 2026-12-28, v0.5.43, single player. 12 pass, 4 fail (S21, S22, S24, S28).
- Owner, S21: So i am hearing the wailing as designed, but shouldnt wailing be heard at night time? Its day and i can hear it.
- Owner, S22: check S21, its not suppose towail and trigger during morning.
- Owner, S24: so check my suggestion, it gets stuck at a barricaded door it seems, it cant break through it. it needs to do more damage if its not doing any. both in copy and mimic form it seems barricaded door stops it from entering completely.
- Owner, S28: - So i dont like this aspect of it, I felt a bit of spike when the copy was chasing me. Please check if the spike was created by the mimic/ copy chasing me. if its we probably have plan a different way of dealing with car situation. - How bout we do it so that when the player gets inside its vehicle the copy transforms back into the mimic form or stays in mimic form if the player manages to get in a vehicle just after it transforms, just laughs menacingly for minute or so, and fades away into smoke after that. if the player gets out at any point within this 1 minute the player will be attacked and leaped on right away. - The mimic at this stage when the player is inside the car shouldnt take any damage. It can only take damage from the player or environment effects when the player is outside a vehicle. - Once the player steps out again, if its night and they still have the stage 2 debuff a copy should spawn and come towards the player to chase them. However there might be a situation where the player might just get in and out several times to abuse spawn multple copies, to prevent that, after a player gets outside of the vehicle a countdown should start, if they dont get inside the vehicle again for 5mins, another copy spawns. This way we make sure at a time only on mimic/copy is there chasing the player. - Also the mimic/copy cant be run over by vehicle we have to make sure of that, cause player will try to do that. - another way to deal with car would be, if the player gets in the vehicle, we can allow the player to run over mimics/copies, they just dont take damage. - can you check if we can set up a situation where if the mimic chases the player to their vehicle they can do a full impact hit on the vehicle, similar to how another vehicle hit from that angle would simulate. So basically the mimc damage the vehicle trying to flip it. Once flipped it can break the door and drag the player out and do the choking animation again. for the struggle basically. -Another way would be, the copy keeps chasing you, if you get inside your vehicle and sits in a free sit, if it cant it breaks the glass and attacks you from that side of the vehicle. Let me know which one you'd recommend out of the three by how long it'd be to set up.
- Owner, S31 (pass, with a wish): so it jus straight up disappeared abruptly. let it disappear into a smoke fx with smoke flame we have set up for first visit. then the smoke moves away at full speed away from the player similar to how the smoke acts on first visit.
- Owner, whole batch: - so in mimic or copy form it seems the mimic gets stuck outside if the doors are baricaded inside a house. Please check was it doing any damage at all to the barricades or not. also the mimic's hitting animation on door seems to be the same it knocking the door. if there are no hitting animation for the mimic, i want three hitting animations for it, on is where it hits with both of it's hand like a monster slashing with both arms, the other is slashing with one hand and the other is banging its head and this is the animation used on demolishing structures. - Also we have to make make it so that when the player throws explosives, so does the copy.e
- Found (log and game code, 2026-12-28): S21 / S22: "Set: stage 1" in the test menu wakes the mirrors by day on purpose; after a real visit they are quiet by day (S34 passes). S24: the blows empty the boards, but the game leaves the emptied barricade in place unless it is removed, and the mod never removes it, so the door counts as boarded up forever; besides, 20 seconds of beating on a door far from the player count as "no way", and it is moved to another side (seen at 12:03:55). S28: frame rate the same with and without it chasing (69 and 68 a second); single short hitches do not show in the log.

## Batch 28: Vehicles, boarded doors, explosives, leaving in smoke (v0.5.44, RM-26, RM-28)

**Quit to the desktop once before you start** (new moves). God mode, invisible and ghost mode **off**. The menus are in right-click > Mimic test > Haunting. A copy comes only from 22:00 to 04:00 after a vehicle, so start at night.

| ID | Steps | Expected |
|---|---|---|
| CA1 | "Set: stage 2", get into a car before it arrives and stay in it | About 8 tiles off it changes into its true form, stays there and laughs for one minute, then it is gone in smoke that races away |
| CA2 | The same, but get out while it laughs | It attacks and leaps on you at once |
| CA3 | While it laughs: shoot it from the car, then drive into it | No damage, it doesn't fall |
| CA4 | After CA1 get out, then "After the vehicle: the 5 minutes are over" (once, wait the real 5 minutes instead). Get back in during the 5 minutes as well | A new copy comes, only one. "How does it stand?" shows the minutes; getting back in starts them again. By day it says "from 22:00 on" and none comes |
| CA5 | "Set: stage 2", be chased on foot, first as a copy, then in its true form, for a minute or two; note the time of each hitch you feel | Smooth. If not, the log now says how long each hitch was and how much of it came from the Mimic |
| BD1 | In a house with all outside doors shut and boarded up from the inside, "Set: stage 2", wait in the middle | It beats the boards off, breaks the door and comes in; it isn't moved to another side while it beats |
| BD2 | Stand inside, 3 to 4 tiles behind your locked and boarded front door, facing it, all other ways in shut too. "True form, 8 tiles ahead" (it stands outside then), then "True form: run at me" | It takes a step back, breaks the boards with both arms, claws reaching the wood and not going through it, steps up to the door and breaks that with its head |
| BD3 | True form, right-click > Mimic test > Show a move: head bang, both arms, swipe left, swipe right | As approved in Blender, no jump at the start or end |
| EX1 | "Set: stage 2", let it stand as a copy 8 to 12 tiles away, throw a molotov at it, and once somewhere else | It makes the same throw after the shot delay, a real molotov lands and burns where you stand; you can burn |
| EX2 | The same with a pipe bomb or another explosive | It throws the same one back and it goes off |
| EX3 | Hurt it with your own molotov: let it burn as a copy | Fire hurts it, within the distance from the settings |
| S31 | "Set: stage 2", wait until it is near, then "24 hours without a step" twice | Back to stage 1; it bursts into smoke with the flames of the first visit, which races away from you |
| S21 | "Set: stage 1" by day, near a mirror; then at night | Quiet by day, and stepping in front of the mirror does nothing; from 22:00 to 04:00 it wails and sees you |
- Result: batch closed, 2026-12-28, v0.5.44, single player. 9 pass, 4 fail (CA1, CA3, BD1, BD2).
- Owner, CA1: so it does do what we discussed. but i dont want it to keep chasing the car. So lets do it this way, if the mimic/copy is within 10 tiles of the player when the player enters the car and it has to be its victim not any player, then it transforms and laughs while standing in its place. if the player keeps looking at it it stays and keeps hearing the laugh, but lets say the player turns or looks away from the mimic, it disappears, but continues the laughter the mimic was doing for 2 or 3 more times before it laughter fades away. so if they player lets say gets out within one minute, what we decided previously also stays, in a scenerio the player keeps looking at the laughing mimc and decides to get out, so it just runs at and leaps on the player. but lets say if the player looks away and the mimic disappears and the player decides to get out, the mimic spawns in 40 tiles behind the player out of its vision and comes running at him again. / Another scenerio, if a player enters a car while the mimic is more than 10 tiles away, the mimic just runs away, it doesnt laugh or anything and then despawns when more than 40 tiles away. / It continuously laughing for 1minute is a lot, let it laugh the first time twice and then it just sees you while making idle sound.
- Owner, CA3: so it does fall and we see the corpse stance for the mimic if you run it over. if you get out then you see the copy in corpse stance too. the whole time the corpse stance mimic keeps chasing the car.saaa
- Owner, BD1: while chasing when it got inside a boarded house it got stuck inside  counters and cupboards. it got stuck in copy form, went closer to see if it gets unstuck in true form.
- Owner, BD2: so i cant see the animation since i am on the other side of the door. but it does break the barricade and then the door and enter the building. i also noticed when it was breaking the door it did the head bang on door animation once before just stopping, i hear the thud of breaking the door but no animation and then the door breaks.

## Batch 29: Vehicles again, counters, every blow, hitches (v0.5.45, RM-26, RM-28)

No new animations, but quit to the desktop once if the game was open while the mod was updated. God mode, invisible and ghost mode **off**, at night. The menus are in right-click > Mimic test > Haunting. In a car you look where the car points, or where you aim (hold the right mouse button).

| ID | Steps | Expected |
|---|---|---|
| CA1 | "Set: stage 2", let it come within 10 tiles, get into a car and keep looking at it for a minute | It changes where it stands, laughs twice, then only watches with its idle sound. It never comes after the car. After the minute it is gone in smoke |
| CA6 | The same, but get out within the minute while you look at it | It runs up and leaps |
| CA7 | The same, but look away while it laughs, then look back. Once more, looking away after it has stopped laughing | It is gone: smoke and a shadow that runs off, as at the end of the 2 days. The laugh doesn't break off, it is heard to its end and not repeated. The second time no laugh |
| CA8 | After CA7, get out within the minute | A copy comes running from about 40 tiles behind you, you don't see it appear |
| CA9 | "Set: stage 2", get into a car while it is more than 10 tiles away and you can see it | It runs away as the copy, no laugh, gone at about 40 tiles. "How does it stand?" shows the 5 minutes |
| CA3 | While it stands by the car: drive into it, slowly and fast | It stays on its feet, no corpse pose. The car passes through it |
| BD1 | Be chased through a kitchen with counters and cupboards, stand behind a counter close to it, once as a copy and once in its true form | It comes round to you. If it finds no way for 10 seconds and you don't look, it comes from another side |
| BD2 | Stand outside your locked and boarded door, "True form, 8 tiles ahead", then "True form: run at me" with the door between you, somewhere you can see it | Every blow you hear is one you see, both arms at the boards and the head at the door |
| CA5 | Be chased for a minute or two, copy and true form, indoors and outdoors | Smooth, and it doesn't stop or run on the spot when it changes its way |
- Result: batch closed, 2026-12-28, v0.5.45, single player. 6 pass, 2 fail (BD1, BD2), CA5 not marked but problems noted.
- Owner, CA9: it does this but players might abouse this, so lets set the default time for a new one to spawn to be something more random. like the countdown by default should be something between 1-3minutes, we should have sandbox setting for the range with two boxes to enter the range.
- Owner, BD1: so i think i figured out what happened, the copy meshed through the wall and got stuck in the tile of the counters.
- Owner, BD2: so fix the animation for the head bang. it i noticed it takes of its hand from the door frame after every head bang. it seems a bit abrupt if it does that. When the mimic is breakign down the door with head bangs like that it shouldnt take it hands offf the door frame until the door breaks or it has found another way to reach the player. the door breaking animation should look on continues motion. with banging its head on the door, not jumping off of it every head bang.
- Owner, CA5: -image 1 shows a exterior hows panelling. when the mimic is chasing me, since this panelling is a fence the mimic jumps over it despite there beein a wall there. We have to make sure that the mimic cant just pass through walls like that or mesh through it. / -so it got lost trying to get to me when i went up the stairs. During pathfinding it actually somehow went upstairs and got stuck. / -it got struck several times trying to navigate the staircase. / - same goes for when i go to basement, it gets stuck.

## Batch 30: Walls, corners, stairs, the head at the door, the wait (v0.5.46, RM-26, RM-28)

New animations: **quit to the desktop** once after the update, the main menu isn't enough. God mode, invisible and ghost mode **off**, at night. The menus are in right-click > Mimic test.

| ID | Steps | Expected |
|---|---|---|
| WL1 | A house with low panelling outside on its wall (the one from CA5). Stand inside behind that wall, then outside with the Mimic inside; once as a copy, once in its true form | It never jumps through the wall, it goes round by a door |
| WL2 | A porch or garden with a low wall or fence on its own between you | It still jumps over it |
| WL3 | The kitchen from BD1: be chased round the house corner and past the counters, copy and true form | It doesn't end up in a counter. If it ever does, it steps out again on its own side within a second |
| UP1 | True form after you: go upstairs, wait there, go down again. Then the same with a basement | It runs up and down the steps after you and leaps. It doesn't get stuck and doesn't float |
| UP2 | The same as a copy | It takes the stairs too, with a player's run |
| UP3 | Stand still in the middle of the stairs while it is after you | It waits at the end of the stairs, and comes once you leave them |
| BD4 | Stand outside your locked door with the Mimic on the other side, somewhere you can see it: "True form, 8 tiles ahead", then "True form: run at me" | Hands go to the door frame and stay there, only the body swings, one bang a second. It lets go when the door breaks, then comes through |
| BD5 | The same, and while it bangs open another door or walk to where it has a free way | It lets go of the door and takes the other way |
| CA10 | "Set: stage 2", get into a car, let the Mimic leave, look at "How does it stand?", get out for a moment and back in, look again. A few times | A time between 1 and 3 minutes, a new one each time you get back in. After that time out of the car the next one sets out (at night) |
| CA11 | Sandbox: shortest and longest wait after a vehicle both 0.5, then as CA10 | Always half a minute |
- Result: batch closed, 2026-12-28, v0.5.46, single player. All 10 pass.
- Owner, CA11: it says 0.4 minutes my guess is because its 0.4... something minutes remaining when the message shows up. (Right: the clock had been running for a few seconds.)
- Owner, whole batch: so for some reason only when in basement textures go missing around the mimic in its true form. / an issue i found right now is the mimic doesnt break structures (except doors) or furnitures to reach the player. it should break the closest structure to reach the player by doing the hit animations. / do the hit animations in cycle right swipe left swip and two hand swipe for breaking other structures / furnitures.

## Batch 31: It breaks its way to you, cellars (v0.5.47, RM-26, RM-27)

No new animations, but quit to the desktop once if the game was open while the mod was updated. God mode, invisible and ghost mode **off**. Best in a disposable save: what it breaks stays broken. The menus are in right-click > Mimic test.

| ID | Steps | Expected |
|---|---|---|
| BR1 | Block the only way into a room with furniture (fridge, shelf, sofa) and wait inside, the true form after you | It steps back a little and strikes: right arm, left arm, both, and round again. A piece of furniture takes 4 blows, what was in it lies on the ground, then it comes in |
| BR2 | The same with a wall you built yourself | It breaks it, the more health the wall has the longer it takes |
| BR3 | A room with a window and no other way in, once plain and once boarded up | Plain: one blow, then it jumps in. Boarded: both arms until the boards are gone, then the glass |
| BR4 | BR1 and BR3 with the copy ("Set: stage 2"), and a door you locked | It takes its true form as soon as you look away (v0.5.49), breaks it, goes down on its knees and is the copy again, then comes after you |
| BR8 | The same, but get out another way and walk up close to it while it is breaking something in its true form | It leaps at you instead of changing back |
| BR5 | Furniture in one door, another way open near by | It takes the open way and breaks nothing |
| BR6 | Furniture behind a locked door | The door with its head (true form), then the furniture with its arms |
| BR7 | An Angel's gravestone or statue in its way, a house wall, a tree | It never breaks those |
| VO4 | The basement from your pictures, true form, let it run around you among the shelves | Walls and furniture stay whole. The black pool under its feet is there, but no trail on the floor in cellars |

- Result: batch closed, 2026-12-29, tested on v0.5.50, single player. BR1, BR2, BR4, BR5, BR6, BR8, VO4 pass; BR3 fails; BR7 not marked, it goes on in batch 35.
- Owner, BR3: the mimic should always use the shortest path to the player, if that means climbing the wall and going through a window it does that first, before going through all the stairs. Right now if the window is above ground floor or if there is no floor/standing tile outside the window the mimic cant break and enter it. but it does break and enter through the window if there is. we might need a new animation for how the mimic breaks through a window when its climbing the wall and entering the room/buildings. The wall-climb to breaking window animation should be some thing like a holding the top part of the window frame and swing and smash through the window with both of its legs.

## Batch 32: It climbs up to you (v0.5.48, RM-26, RM-28)

**New animations: quit to the desktop once before this batch.** God mode, invisible and ghost mode **off**, except to get onto a roof. Go up by a sheet rope or as admin; then switch those modes off again. The menus are in right-click > Mimic test. If it stands still, wait 5 seconds and note the time: the log says why.

| ID | Steps | Expected |
|---|---|---|
| CL1 | You on a flat roof of 1 floor without stairs to it, the true form after you | It runs to the wall, jumps to the edge and pulls itself up in about 2 seconds, then leaps at you. It never falls, sinks into the roof or shows up inside the house |
| CL2 | The same with a low railing on the edge of the roof (build one if need be) | It climbs up and goes over the railing in one move |
| CL3 | The same with a tall fence on the edge | The same over the tall fence, about 3 seconds |
| CL4 | A roof 2 to 4 floors up | It climbs the whole wall, the higher the longer (up to 7 seconds). No jump in height on the way |
| CL5 | CL1 with the copy ("Set: stage 2") | At the wall it takes its true form, climbs, goes down on its knees on the roof and is the copy again. Near you up there: it leaps instead |
| CL6 | A building with a ladder on the outside, the copy after you | It climbs the ladder like a player and stays the copy |
| CL7 | The same ladder with its true form | It climbs the wall beside the ladder |
| CL8 | Leave the roof again (rope, or as admin) while it is up there | It climbs down the wall after you (the copy: down the ladder if there is one) |
| CL9 | A house with stairs, you upstairs | It takes the stairs, not the wall |
| CL10 | You on one roof, the Mimic on another of the same height | After some seconds it climbs down, comes over and climbs up to you |
| CL11 | Shoot it while it hangs on the wall | It doesn't fall and goes on climbing from there |
| CL12 | Kick it off three times on a roof | It runs away over the edge and down the wall, not stuck in a corner |

- Result: batch closed, 2026-12-28, v0.5.48, single player. 11 pass, 0 fail, CL3 not tested (no building with a tall fence on the roof's edge found); it stays open under "Open for later".
- Owner, whole batch: in copy form, when you are somewhere above ground with no way up, the copy stands, does nothing and waits. If the player looks away at any moment then, the copy turns into the Mimic and tries in that form, so it can break through barricaded places or climb walls to the player. (Planned for v0.5.49.)

## Batch 33: It waits until you look away (v0.5.49, RM-26, RM-28)

No new animations. God mode, invisible and ghost mode **off** (they stop it from changing), at night, "Set: stage 2" in right-click > Mimic test. "See it" means: it is in front of you and nothing hides it. In the middle of a flat roof you don't see the ground, so stand near the edge.

| ID | Steps | Expected |
|---|---|---|
| LA1 | On a roof without stairs or a ladder, near the edge, the copy on the ground in front of you. Watch it for half a minute, walk a few steps along the edge | It stands still and only turns to you. It doesn't copy your steps, doesn't change and doesn't vanish |
| LA2 | Then turn your back on it for a second and look again | Smoke, its true form where it stood. It keeps coming though you look, climbs up and leaps, or kneels and is the copy again if you are far off on the roof |
| LA3 | Shut yourself in a room with a window, the only door locked or blocked with furniture. Watch the copy through the window, then look away | It waits outside while you watch. You look away: its true form breaks in, also when you look back |
| LA4 | As LA3, but open the door yourself while it waits | No change of form. Within about a second it copies you or comes in, as always |
| LA5 | A roof with a ladder, and upstairs in a house with stairs; watch it | It comes up as the copy though you watch |
| LA6 | A roof 5 floors or higher (or a place nothing leads to), then look away | It stays the copy, however often you look away |
| LA7 | Get into a car while it is breaking or climbing its way to you | It stops being on its way to you and does what it always does at a vehicle |

- Result: batch closed, 2026-12-29, v0.5.49, single player. LA1, LA4, LA5 pass; LA2, LA3, LA6 fail; LA7 put off by the owner (hard to set up), it stays open under "Open for later".
- God mode and invisible were very likely on (the game switches saved debug cheats on again at every load, and the log shows only what the Mimic does then), so LA2 and LA3 failed for that reason and LA1 has to be tested again: batch 34.
- LA6, owner: 5 floors up and more it should go outside, take its true form there and climb the side of the building; the same wherever there is no ladder. In a tower with stairs it left through a window on floor 1 and began again on the ground, four times.

## Batch 34: Any height, outside first, towers (v0.5.50, RM-26, RM-28)

No new animations. At night, "Set: stage 2" in right-click > Mimic test. **After loading, open that menu first**: if its top line says that god mode, invisible or ghost mode is on, click it. The game switches them on again at every load. To get onto a roof you may use them, then switch them off again.

| ID | Steps | Expected |
|---|---|---|
| HI1 | Load the save with god mode or invisible on, a copy after you | Red text over your head says why it only follows you. The top line of the Mimic test menu switches the modes off, the text doesn't come back and the Mimic changes as usual |
| HI2 | On a roof without stairs or a ladder, near the edge, the copy on the ground in front of you. Watch it for half a minute | It stands still and only turns to you (LA1 again) |
| HI3 | Then turn your back on it | It runs to the foot of the wall as the copy, changes there outside, climbs up and comes after you |
| HI4 | HI3, but look back while it is still running to the wall | It stops and waits until you look away again. Once it has changed it keeps coming though you look |
| HI5 | A roof 5 floors or higher that no stairs lead to | It climbs all the way, a little over a second a floor, without stopping, jumping or falling. Watch its hands and feet in the middle: nothing should look odd |
| HI6 | The tower from last time, you on floor 5 or higher, stairs inside | It comes up floor by floor without long stops. It doesn't leave through a window and doesn't fall back down at the top of the stairs |
| HI7 | Shut yourself in a room with a window, the only door locked or blocked with furniture. Watch the copy through the window, then look away | It waits while you watch. You look away: its true form breaks in, also when you look back (LA3 again) |

- Result: batch closed, 2026-12-29, v0.5.50, single player. All 7 pass, HI2 with a change asked for.
- Owner, HI2: IT Should still be mimicing the player at this point. it just stands still doesn't take shots or anything. (Built in v0.5.51, batch 35.)

## Batch 35: In through upstairs windows, it copies you while it waits (v0.5.51, RM-26, RM-28)

**New animations: quit to the desktop once before this batch.** At night, "Set: stage 2" in right-click > Mimic test. God mode, invisible and ghost mode **off** (the top line of that menu).

| ID | Steps | Expected |
|---|---|---|
| WA1 | On a roof without stairs or a ladder, near the edge, the copy on the ground in front of you. Watch it and walk along the edge, crouch, aim, shoot, swing, shout | It copies all of it from down there, as it does when you stand on the same floor. Its shots can't hit you up there. It doesn't change while you watch |
| WA2 | Shut in a room with a window, the door locked, the copy outside. Watch it through the window and do the same | The same. You look away: its true form breaks in |
| WI1 | Upstairs in a room with a window and no floor outside it, the only door locked, the true form outside ("True form, 8 tiles ahead", then "True form: run at me") | It climbs the wall, hangs on the top of the window frame, swings and comes in feet first. The glass breaks as its feet hit it. It lands on your floor, never below it, and comes after you |
| WI2 | WI1 with the window boarded up | It hangs there and kicks until the boards are gone, then comes in through the glass |
| WI3 | WI1 on floor 3 or higher | The same, no jump in height on the way |
| WI4 | A big house, doors open, you upstairs near a window, the stairs far from it; the true form outside below the window | It takes the wall and the window, not the stairs |
| WI5 | The same house, you near the top of the stairs, the true form near the front door | It takes the stairs |
| WI6 | WI4 with the copy ("Set: stage 2"), your back to it | It runs to the wall, changes there and comes in through the window. It doesn't change back halfway |
| WI7 | WI6, but keep watching it | It stays the copy and comes by the stairs |
| WI8 | A window with furniture right behind it | It doesn't come in through that one |
| BR7 | An Angel's gravestone or statue in its way, a house wall, a tree | It never breaks those |

- Result: batch closed, 2026-12-29, v0.5.51, single player. All 11 pass. Asked for: damage both ways between floors (WA1), leaps along a wall over a gap in the ground. The error while barricading is the game's own (plank cursor at a map edge without a square, `buildRecipeCode.lua:53`).

## Batch 36: Leaps along the wall, damage between floors, run to a point (v0.5.53, RM-26, RM-28)

**New animations: quit to the desktop once before this batch.** Start the game in **debug mode**: the test menu is now in right-click > Debug > Mimic test. Best watched from outside with PT1 to PT3: LW1 to LW5, LW7 and LW8 all work with a marked point upstairs instead of you, god mode and invisible may be on there. LW6 and DF1 to DF3 need you as the victim: at night, "Set: stage 2", those modes **off**. If it does something odd, note the time: the log says which way it took and how many leaps.

| ID | Steps | Expected |
|---|---|---|
| PT2 | Outside, right-click on an upper floor or roof of a house, Debug > Mimic test > Run to a point > "Mark here on floor ..." | It lists only floors with something to stand on at that spot; a blue circle marks the one you picked |
| PT3 | Stay outside, look at the house, same menu: "A new one 8 tiles ahead of me runs to the point" | It goes there as it would to you, by the stairs, a wall or a window, whichever is shortest. You see it all the way up the wall. A note over your head says each step and when it is there. It leaves you alone |
| PT4 | Mark another point, "Run to the point"; then "True form: run at me" | It goes to the new point; after that it comes to you again |
| LW1 | A house where the ground under your upstairs window is blocked (hedge, crates, a parked car) for 3 tiles or more, wall beside it free. The stairs far away or blocked | It climbs the free wall beside it, leaps across to under your window and swings in |
| LW2 | The same with the free wall on the other side of the window | The same, mirrored |
| LW3 | A window 2 floors up or higher, blocked below in the same way | It leaps slanting up, never climbs slanting, then goes on straight up |
| LW4 | The Havisham Hotel, you in the tower behind a south window, the Mimic coming from the south | On the terrace it jumps up past the open floor onto the tower's wall, climbs and comes in |
| LW5 | LW1 with boards on the window | It kicks them off after the leap, then comes in |
| LW6 | LW1 as the copy, look away from it | It takes its true form at the foot of the wall it climbs, not under the window |
| LW7 | A window with free ground under it | Straight up as before, no leaps |
| LW8 | Watch one of these from the side | Hands and feet stay at the wall, no jump in place or height between the climb and the leap. It never falls |
| DF1 | You on a roof or upstairs at an open window, the copy on the ground within 10 tiles, both in view. Shoot it | You hurt it, and its shot back hurts you |
| DF2 | The same, more than 10 tiles away | Neither is hurt |
| DF3 | The copy on the floor right above or below you, a floor between | Its shots don't hurt you through the floor |

- Result: batch closed, 2026-12-29, v0.5.53, single player. 14 pass, 0 fail; PT1 put off by the owner, it moved to "Open for later" (the menu does show in the Debug menu). Asked for: no shadow on the ground while it climbs. The 6 seconds it stands before it climbs stay (the owner likes them).

## Batch 37: No shadow while it climbs (v0.5.54, RM-26)

**Changed animations: quit to the desktop once before this batch.** Debug mode, "Run to a point" is enough.

| ID | Steps | Expected |
|---|---|---|
| SH1 | A marked point on a roof or upper floor, watch it go up the wall from outside | As it starts to climb, the black shadow under its feet shrinks and fades in about half a second, on the ground too. None on the wall; the black flames on and beside it stay and go up with it |
| SH2 | The same, watch it arrive: over a flat edge, and in through a window | Once its feet are on the floor the shadow spreads out from under it again |
| SH3 | A way with a leap along the wall, or a boarded window | No shadow flashes up between climb, leap and kicks |
| SH4 | It walks, runs, leaps at you and chokes you | The shadow is there as always |

- Result: batch closed, 2026-12-29, v0.5.54, single player. All 4 pass.

## Batch 38: In over crates, copying across floors, its change at the door (v0.5.56, RM-26, RM-28)

Where: single

**Quit to the desktop once before it** (new animations). God mode, invisible and ghost mode **off** (top line of the Mimic test menu).

| ID | Steps | Expected |
|---|---|---|
| CR1 | Upstairs room, a crate right behind the window, nothing else open to you. True form outside, "run at me", you 1 to 2 tiles behind the crate | Up the wall, through the glass, over the crate on all fours, lands, stands up in its true form and leaps |
| CR2 | The same with 2 or more in a row (counter, tables, crates mixed), the copy ("Set: stage 2"), you 5 tiles or more behind the last | It crawls over all of them without a stop, hands and knees on the tops, and stands up as your copy |
| FL1 | On a roof near its edge, or upstairs at a window, the copy on the ground within 10 tiles in plain view. Walk, crouch, aim, shoot | It stands and copies you from down there. Step back until you can't see it: it comes |
| FL3 | Shut in a room with a window on the same floor, the door locked, the copy outside. Watch it, hide, once look out again before it is there | It runs to the window or door as the copy, changes there and breaks in; looked at on the way it stops and copies. Near you it leaps, else it is the copy again |
| MP20 | Aim and walk in all 8 directions, bare hands and a gun; shout meanwhile | Its legs go your way, no swinging to and fro, no long-weapon stance with bare hands. It shouts without raising a hand |
| VO4 | Mimic test > "My voice while it chokes me": try A to G, take the best into a struggle | One fits: keep it on the Workbench (Sounds) |

- Result: batch closed, 2026-12-29, v0.5.56, single player. CR1, CR2, FL1, FL3, VO4 pass; MP20 fails: with empty hands or a flashlight its arm still swings going straight on or back (vanilla's step moves the left arm 40 degrees, the player's second layer hides that). Found: a handgun with a flashlight in the other hand was held with both hands. Voices picked: F and G in turn. In the log: CR2 (over 3 in a row) and FL1 (shots both ways at 9.8 tiles, killed); CR1 and FL3 by the owner's eyes. Fixed in v0.5.57: batch 39.

## Batch 39: Arms and flashlight while aiming, watched from a roof with a ladder, your voice in the struggle (v0.5.57, RM-26, RM-28)

Where: single

**Quit to the desktop once before it** (new animations). God mode, invisible and ghost mode **off**, except where a test says otherwise.

| ID | Steps | Expected |
|---|---|---|
| MP21 | God mode **on**. Aim and walk in all 8 directions: empty hands, then a flashlight in the right hand, then a bat. God mode off again | Its arms stay up and still in every direction, the flashlight as you hold it; only the legs step |
| MP22 | God mode **on**. A handgun in the right hand, a flashlight in the left: aim standing, aim and walk, shoot standing and walking. God mode off again | The gun in one hand, the light held low in the other, as on you; the light hand stays there while it shoots |
| FL4 | On a roof with a ladder or stairs up to it, the copy below in plain view, within 15 tiles. Walk and aim, then step back from the edge | It stays down there and copies you. Out of your sight it comes up |
| CH12 | Lose a struggle, watch to the end | Your own voice, two pain sounds in turn. Once it is inside you nothing black is left on you, before you die or after |

- Result: batch closed, 2026-12-29, v0.5.57, single player. FL4, CH12 pass; MP21, MP22 fail: the flashlight moves with the leg and isn't in the hand. Cause: what is held hangs on the hips in every animation, and the mixed ones kept the old place (a heavy flashlight lay twice as far from the hand as in the game's own clip). Fixed in v0.5.58 for everything held in a mixed animation: batch 40.

## Batch 40: What the copy holds stays in its hand (v0.5.58, RM-26)

Where: single

**Quit to the desktop once before it** (new animations). God mode **on** for both, off again at the end.

| ID | Steps | Expected |
|---|---|---|
| MP23 | Aim, stand and walk in all 8 directions: a flashlight in the right hand, then in the left, then a bat. Then a handgun in the right hand and a flashlight in the left, shooting too. Try a small and a big flashlight | Flashlight, bat and gun lie in its hand as in yours and stay there; nothing goes with the leg |
| MP24 | Walk while you eat (pizza or a can) and while you reload. God mode off again | Food and gun stay in its hand while it walks, as in yours |

- Result: batch closed, 2026-12-29, v0.5.58, single player. 2 fail, the rest of both as intended. MP23: aiming, everything lies in its hand; not aiming, a flashlight in the left hand lies across it. MP24: on the move a Guns of Marz gun shows vanilla's reload (as decided 2026-12-27: that mod's animation can't be put on walking legs without shipping it; asked again); eating while aiming sideways it walks straight on and slides. Both fixed but the reload in v0.5.59: batch 41.

## Batch 41: Flashlight at rest, eating sideways (v0.5.59, RM-26)

Where: single

**Quit to the desktop once before it** (new animations). God mode **on** for both, off again at the end.

| ID | Steps | Expected |
|---|---|---|
| MP25 | Not aiming: a flashlight in the left hand, right hand empty, then a handgun in it. Stand, walk, run, sprint, crouch, crouch and walk. Then the flashlight in the right hand | The arm with the light stays as yours does, the light lies in its hand as in yours |
| MP26 | Eat (pizza or a can), hold right click and go forward, back, left, right and slantwise. God mode off again | Its legs step the way it goes, no sliding. Slantwise it steps forward or back |

- Result: batch closed, 2026-12-30, v0.5.64, single player. 2 fail, the rest of both as intended. MP25: aiming a handgun with the heavy flashlight in the left hand, the lamp hung in front of its leg instead of at its side; the other flashlights are right. Cause: the game's clip for that arm has another torso, on the copy's the arm swung in and the lamp was 0.11 tiles off, 0.16 on the move. MP26: it doesn't crouch while it eats. Both fixed in v0.5.65: batch 44.

## Batch 42: 3D Angels in Project Viewpoint (v0.5.61, RM-8)
Where: single

Close the game to the desktop first. Viewpoint on, a gravestone Angel near you. **God mode, invisible and ghost mode off**: with any of them on
the Angel ignores you and never leaves its gravestone. It leaves 30 seconds after you first see it, once you look away.

| ID | Steps | Expected |
|---|---|---|
| VP9 | In first or third person, look at a gravestone Angel that is still asleep at home, from all sides | A 3D Angel standing on its pedestal, not a flat picture |
| VP1 | In first person, let an Angel come from far away: look away and back while it is farther than 15 tiles | A 3D statue, hands over its eyes, standing on the ground and facing you |
| VP2 | Look away and back while it is 5 to 15 tiles away, a few times | Calm, or one arm reaching out towards you |
| VP3 | Look away and back within 5 tiles until you have seen all four menacing poses | Lunge, kneel, grab and rising, each in 3D and facing you |
| VP4 | Walk round a statue while you look at it (switch the hunt off, or have it trapped by a mirror) | Whole from every side: no holes, no flicker, size right beside a zombie |
| VP5 | Go to its home while it is out | The empty pedestal in 3D, plaque on the front, on the same spot and as big as the gravestone's block was |
| VP6 | Repeat VP1 and VP3 in Viewpoint's third person view | The same 3D statues |
| VP7 | Go back to the normal iso view beside a statue and beside the pedestal | The sprites as before, no 3D model |
| VP8 | See it change pose or square right after you look back, several times | It is there at once. Note it if it shows flat for a moment first |

- Result: closed, 2026-12-30, v0.5.61 on 42.23.0, single player: 9 of 9 pass, by the owner. The log: Viewpoint took all 8 models and 32 tiles, none unreadable, all six poses and the pedestal shown, no errors from this mod. First try on v0.5.60: nothing 3D seen, the sleeping gravestone had no model yet.
  Three Angels hunting at once were three gravestones: the placed one, and two at a church (10777 and 10782,10161) that woke when the owner passed.

## Batch 43: Down from a roof, the stomp on you (v0.5.64, RM-28)
Where: single

God mode, invisible and ghost mode off for both.

| ID | Steps | Expected |
|---|---|---|
| RD1 | Let an Angel follow you up to a roof, take the stairs or their last steps away, get down yourself and look away, within 40 tiles | It is on the ground after a few seconds and comes for you |
| RD2 | "Taken body 14 tiles ahead, no weapon": let it shove you several times, then god mode on | It steps over you, its foot lands on you, your health falls by about a tenth each time; it steps back once you are up |

- Result: batch closed, 2026-12-30, v0.5.64, single player. RD1, RD2 pass, by the owner. The log has RD2: stomps of 10 each, the foot 0.01 to 0.16 tiles from the hips. It says nothing about RD1 (lines about floors were off).

## Batch 44: The heavy flashlight at its side, eating crouched (v0.5.65, RM-26)
Where: single

**Quit to the desktop once before it** (new animations). God mode **on** for both, off again at the end.

| ID | Steps | Expected |
|---|---|---|
| MP27 | A handgun in the right hand, the big flashlight in the left. Aim: stand, walk in all directions, shoot | Its arm hangs at its side with the lamp in the hand, as yours does |
| MP28 | Crouch, then eat, drink and reload: standing still, walking, and with right click held. God mode off again | It crouches whenever you do and stands up when you do (you stand up when you walk with right click held) |

- Result: batch closed, 2026-12-30, v0.5.65, single player. MP27 passes. MP28 fails: it crouches, but its back stays straight while yours leans forward (the upper back was taken wholly from the eating animation, the game takes half). Found: running crouched, the copy ran upright, it had no such animation. Both fixed in v0.5.66: batch 45.

## Batch 45: Leaning while it crouches, running crouched (v0.5.66, RM-26)
Where: hosted

Played once on 2026-12-30 (v0.5.66), **doesn't count**: the game had loaded only 18 of the mod's 856 animations, all of them walking backward with a weapon. The server's mod list was opened in the menu and left again while they were loading; the game never tries a failed one again until it is restarted (838 lines "Failed to load asset" at 16:00:41). To be played again.

**Turn FMG Things in the Dark on in the main menu's mod list too**, quit to the desktop, then start and host. After changing a server's mods: quit to the desktop once more before playing.

Played on the owner's own hosted game, in one session with the voice tests of ThingsintheDark-Addon (owner, 2026-12-30). **Quit to the desktop once before it** (new animations). God mode **on** for both, off again at the end.

| ID | Who | Steps | Expected |
|---|---|---|---|
| MP29 | You | Crouch and eat (pizza or a can), drink, reload: standing still and walking | Its back leans forward as far as yours. Its feet may be at another point of the step |
| MP30 | You | Crouch and run: with empty hands, with a gun and the big flashlight, with a bat. Stand up while running | It runs crouched as you do, and upright as soon as you are |

- Result: batch closed, 2026-12-30, v0.5.68, owner's hosted game, all animations loaded. MP30 passes. MP29 fails: eating pizza while walking crouched still looks as before. Not understood yet: the right animation played (act_eatpizza_sneakwalk), it leans 15 degrees, as much as the game's own mix comes to on paper. So v0.5.69 records what the game really mixes for both: MP32. The owner couldn't eat several times in a row: the character was full, and the server puts the debug slider back; v0.5.69 has a menu item for it.

## Batch 46: The taken body's shooting, eating crouched recorded (v0.5.69, RM-26, RM-33)
Where: hosted

Quit to the desktop first.

| ID | Who | Steps | Expected |
|---|---|---|---|
| MP31 | You | God mode off, a loaded gun in hand. Test menu: "Taken body 14 tiles ahead, my weapon beside it". Let it take the gun, then aim at it and back away for 10 seconds or more. Then run off | It stands still while it aims and shoots, the first shot about half a second after it stops, then one every 2 seconds. Only when you are about 12 tiles away does it run after you, and stop again |
| MP32 | Together | God mode on, copy near you. Crouch and eat a pizza, first standing, then walking, 10 seconds each. Full? Test menu: "I can eat again (no longer full)". A picture of the two side by side, walking the same way, helps. God mode off again | For Claude: the log says "read-anim recording you and the copy" and the files are in Zomboid/Recording. The copy may still look wrong |

- Result: batch closed, 2026-12-31, v0.5.69, owner's hosted game. MP31 passes. MP32 fails, four pictures and a recording: the back leans as the player's now, the legs were out of step. The copy's step took 0.625 s against the player's 0.667 s and never began with it, so its legs were up to 20 degrees off on average, 59 at worst; in step they are 1 degree off, 7 at worst. Fixed in v0.5.70: MP33.

## Batch 47: Crouched in step with you (v0.5.70, RM-26)
Where: hosted

Quit to the desktop first.

| ID | Who | Steps | Expected |
|---|---|---|---|
| MP33 | You | God mode on, copy near you. Crouch and eat a pizza: walk 10 seconds without stopping, then in short steps with stops, then stand still. Then crouch and walk without eating. Full? Test menu: "I can eat again (no longer full)". God mode off again | Its feet go up and down with yours, and stop when yours do. Standing, the pizza is at its mouth when yours is; walking, the bite may be up to a third of a second off, and more the longer you walk without stopping |

- Result: batch closed, 2026-12-31, v0.5.70, owner's hosted game. MP33 fails: upright walking is right, crouched walking isn't. The recording shows the steps in time (within 2%). The cause was in the clips: the legs hang from the lower back, and straightening the back for the action lifted the thighs up to 18 degrees and the feet 0.2 tiles. The game holds a player's thighs in place (IsoPlayer.java, addBoneReparent). Fixed in v0.5.71: MP34.

## Batch 48: Crouched legs (v0.5.71, RM-26)
Where: hosted

**Quit to the desktop first** (new animations).

| ID | Who | Steps | Expected |
|---|---|---|---|
| MP34 | You | God mode on, copy near you. Crouch and eat a pizza, walking and standing still. Then crouched: drink, or reload a gun. Full? Test menu: "I can eat again (no longer full)". God mode off again | Its knees come up no higher than yours and its feet stand where yours do, in the same step |

- Result: closed, 2026-12-31, v0.5.75, owner's hosted game: MP34 passes.

## Batch 49: Angel Spawn Zones (v0.5.72, RM-34)
Where: single

Debug mode, a new world. Debug logging on. A "restart" here is: quit to the main menu and load the world again. God mode **on** while you look for
gravestones, so that none wakes. On the zone map a full square is a gravestone, a hollow one a place that waits for you; the number is the floor.

| ID | Who | Steps | Expected |
|---|---|---|---|
| AZ1 | You | World map, right-click, Zone Manager. Switch Purpose between the two kinds. Type 150 as the chance and press Save | The window grows by two settings for the Angel Spawn Zone and shrinks again; nothing overlaps or is cut off. 150 is refused with a message |
| AZ2 | You | Draw an Angel Spawn Zone over most of a town (Muldraugh or West Point), chance 100, maximum 2. Save. Close and open the map | It says gravestones come at the next restart. No square in the zone yet, the settings are still 100 and 2 |
| AZ3 | Together | Restart. Open the Zone Manager, teleport near the hollow square, go down into that basement. Then restart twice more and look at the map | A gravestone in a basement room that you can walk to, not in a doorway or at the stairs. One more square after the first restart, still 2 after the second |
| AZ4 | You | God mode off, look at it, then look away | It wakes and hunts you like any other Angel, up the stairs too. God mode on again |
| AZ5 | Together | Set the chance to 0 and the maximum to 3, save, restart, go to the new hollow square | The new gravestone stands at ground level, somewhere you can walk to |
| AZ6 | Together | Pick up a whole gravestone of the zone (shovel) and put it down outside the zone. Open the Zone Manager, then restart and open it again | One square fewer at once; a new one after the restart |
| AZ7 | Together | Claude has already renamed the folder "map" of your world 2026-12-30_13-57-56 to "map_old" (this is what the weekly reset does). Load that world and open the Zone Manager | The zone starts over with one hollow square; the graveyards of the map have their gravestones as always |

- Result: closed, 2026-12-31. AZ1 to AZ6 pass on v0.5.72. AZ7 (v0.5.73) fails: both zone Angels were deleted by the reset and one new one came, but the gravestone moved out of the zone in AZ6 stayed on the mod's list, woke twice and left "its pedestal" without a gravestone (log: Angel 4 at 6526,5551). Fixed in v0.5.74: ZR1.
  2026-12-31, v0.5.72, single player. Claude, from the log: one basement gravestone at 6580,5565,-1 (AZ3), one at ground level at 6535,5551 (AZ5), the
  picked-up one no longer counted and one more came at the next load (AZ6). The log shows no load with the zone full; that rule is only checked on a
  local server and in the simulator. AZ2's note, "Saving..." never changing, is fixed in v0.5.73 (AD1).

## Batch 50: Deleting an Angel, nobody destroys one (v0.5.73, RM-34)
Where: single

Debug mode, any world. God mode **on**, except in AD4.

| ID | Who | Steps | Expected |
|---|---|---|---|
| AD1 | You | Zone Manager: choose a saved zone, change a setting, press Save / update | The text ends on "Saved ...", not on "Saving..." |
| AD2 | You | Sledgehammer in hand, right-click a whole gravestone, Destroy. Try it with the build cheat on as well | It can't be chosen for destroying either way. Picking it up with a shovel still works |
| AD3 | You | Right-click a whole gravestone, "Delete Weeping Angel" | It disappears, with a short text over your head. Still gone after loading the world again |
| AD4 | You | God mode off, wake an Angel and let it leave its pedestal. God mode on again. Right-click its statue or its pedestal, "Delete Weeping Angel" | Statue and pedestal both disappear, and it doesn't come back |

- Result: closed, 2026-12-31, v0.5.73, single player: AD1 to AD4 pass. Both deletions are in the log.

## Batch 51: Mimic Haunt Zone, Mimic Spawn Zone, the reset once more (v0.5.74, RM-31, RM-34)
Where: single

Debug mode, debug logging on. A "restart" is: quit to the main menu and load the world again. God mode **off** for ZS3 to ZS6 and ZH2, ZH3: a Mimic
ignores you otherwise. Before each of ZS3 to ZS6: test menu > Haunting > "Set: no stage", and be without "Fought off Death". ZR1 first: it needs the
map folder renamed by Claude.

| ID | Who | Steps | Expected |
|---|---|---|---|
| ZR1 | Together | On v0.5.74, before the map is reset: put a whole gravestone (shovel) down outside every zone and quit to the main menu. Tell Claude, who renames the map folder. Load the world and go there, god mode off | No gravestone there, no scream, no Angel. The graveyards have theirs as always |
| ZS1 | You | Zone Manager: switch through all four purposes. Choose Mimic Spawn Zone | Three settings, the last one a box to tick; nothing overlaps or is cut off |
| ZS2 | Together | Draw a Mimic Spawn Zone over streets with two-storey houses: chance 100, maximum 2, box off. Save, restart, open the Zone Manager | One hollow square with a floor number of 1 or more. After a second restart two, after a third still two |
| ZS3 | Together | Go into that house and up to that floor, until you see it | It stands in a room in its true form, silent. The moment you see it: panic, stage 1 icon, it laughs and runs. Its square is gone from the map |
| ZS4 | You | God mode on, walk up to the other one and look at it. God mode off, look again | Nothing with god mode on; then it laughs and runs |
| ZS5 | Together | Tick the box, save, restart. Walk towards the hollow square from more than 50 tiles away | About 40 tiles away you get the stage 2 icon, and a copy of you comes out of the house after you |
| ZS6 | You | Same as ZS5 with a new one, but drive past in a car without getting out | Nothing happens to you |
| ZH1 | You | Draw a Mimic Haunt Zone over one house and its yard. Sandbox: Mimic chance per night 100, first day 1. No stage. After 22:00 inside a house **outside** the zone: test menu > "How does it stand?" | It says you are outside every Mimic Haunt Zone. Nobody knocks |
| ZH2 | Together | The same night, before 03:00, go into the house in the zone and wait | It knocks, some time before 04:00. Open: stage 0 |
| ZH3 | Together | The next night, in a house outside the zone | It comes there all the same (the second visit) |

- Result: closed, 2026-12-31, v0.5.74, single player. ZS1, ZS2 pass (the hollow squares appear). ZS3 fails, and no knock in the haunt zone: not the
  zones, but the character still had "Fought off Death" (112 of its 120 hours left), and this world has first day 3 and chance 10% on day 1. "Set: no
  stage" didn't take the buff away and nothing said why. Changed in v0.5.75; everything still open is in batch 52.

## Batch 52: Mimic zones again, the reset, the Zone Manager's list (v0.5.75, RM-31, RM-34)
Where: single

Debug mode, debug logging on. A "restart" is: quit to the main menu and load the world again. Once, before ZS3: test menu > Haunting > "Set: no stage
(takes Fought off Death away too)", and sandbox "Mimics: first day" 1. God mode, invisible and ghost mode **off** where it says so; the cheat panel
switches yours on again at every load.

| ID | Who | Steps | Expected |
|---|---|---|---|
| ZR1 | Together | The map folder is renamed already. Load the world, all three modes off, go to where you put the four gravestones (6522,5555; 6540,5533; 6543,5559; 6519,5583) | No gravestone there, no scream, no Angel |
| ZL1 | You | Zone Manager: choose each purpose and open the Saved list. Click a zone of another kind on the map | Only that kind's zones, with ids such as ASZ1 and MHZ1. The clicked one is loaded and the purpose switches with it |
| ZL2 | You | Save a zone, then look at the bottom of the window | Created by and Last saved with date and name; nothing cut off. For your older zones "not recorded" until you save them |
| ZS3 | Together | Draw a new Mimic Spawn Zone over two-storey houses: chance 100, maximum 2, box off. Restart. Modes off, go up to the floor of the hollow square | It stands in a room in its true form, silent. The moment you see it: panic, stage 1 icon, it laughs and runs. Its square is gone from the map |
| ZS4 | You | Restart. God mode on, walk up to the next one and look at it. All modes off, look again | Nothing with god mode on; then it laughs and runs |
| ZS5 | Together | "Set: no stage". Tick the box, save, restart. Modes off, walk towards the hollow square from more than 50 tiles away | About 40 tiles away you get the stage 2 icon, and a copy of you comes after you |
| ZS6 | You | "Set: no stage", restart, modes off. Drive past the next one without getting out | Nothing happens to you |
| ZH1 | You | "Set: no stage". Haunt zone: chance 100, Save. After 22:00, modes off, inside a house **outside** the zone: test menu > "How does it stand?" | It says you are outside every Mimic Haunt Zone. Nobody knocks |
| ZH2 | Together | The same night, before 03:00, go into a house in the zone and wait. Sandbox chance stays at 10 | "How does it stand?" says in how many hours it comes. It knocks then; opened: stage 0 |
| ZH3 | Together | The next night, in a house outside the zone | It comes there all the same (the second visit) |

- Result: closed, 2026-12-31, v0.5.75, single player: ZR1, ZL1, ZL2, ZS3 to ZS6, ZH1, ZH2 pass, the log agrees. ZH3 not tried: the owner finds it
  unnecessary (stage 0 coming anywhere is checked in the simulator).

## Batch 53: The Mimic in Project Viewpoint (v0.6.2, RM-35)
Where: single

Close the game to the desktop first (new body and skin). Viewpoint on, night or dusk, a Mimic in its true form from the "Mimic test" menu. God mode, invisible and
ghost mode on for VM1 to VM5, so that it only follows you. Numbers that are a matter of taste: how dark, how much, how large.

| ID | Steps | Expected |
|---|---|---|
| VM1 | First person: look at it standing, walking and running | A torn black pool flat on the ground under it; no red square, nothing dips in and out of the ground |
| VM2 | The same, look at the smoke round it, and turn your head quickly | Black shreds rise to its left and right, stay with it as you turn, never over its face |
| VM3 | Let it walk past you on a road, look at the ground behind it | A black trail that closes after some seconds, flat on the ground |
| VM4 | Watch it change from the copy to the true form and back | The thick smoke is where it stands and hides the change |
| VM5 | Repeat VM1 to VM4 in Viewpoint's third person; then stand so that a house wall is between you and it | The same; behind the wall no smoke or trail shows through |
| VM6 | Modes off. Let it climb a wall after you, or kill it | No pool on the wall, back where it lands; dead: no flames, a shadow stays round the body |
| VM7 | Switch to the game's own view while it stands there | Everything as before: moving pool, flames, trail |
| VM8 | Modes off again after the test, look at the frame rate in VM2 and VM4 | No new stutter |

- Result: closed 2027-01-01, v0.7.0, single player: VM2 to VM8 pass. VM1 fails: pool right, but no flames on its skin, and eyes and teeth don't shine. Note: the tall
  flames beside it look stiff, as if they rise from the ground, worst while it climbs. All in v0.7.1, batch 57.

## Batch 57: Flames and shining face of the Mimic (v0.7.1, RM-39)
Where: single

Close the game to the desktop first (new body and skin). Night, a Mimic in its true form from the "Mimic test" menu. God mode, invisible and ghost mode on for VF1 to VF4.

| ID | Steps | Expected |
|---|---|---|
| VF1 | Viewpoint, first person: look at it from the front, the side and behind, standing and running | Soft black flames all along its skin, as in the game's own view |
| VF2 | The same in the dark, mostly its face | Eyes and teeth shine and sit exactly on its face, also while it runs, turns its head, opens its mouth; nothing shines through from behind |
| VF3 | Viewpoint's third person: stand between the camera and it, then a house wall between you and it | The shine doesn't show through you or the wall |
| VF4 | The game's own view: watch the tall flames beside it while it stands, walks and runs | They come off its head, arms and legs and stream behind it; none over its face; the rest of its look as before |
| VF5 | Modes off. Let it climb a wall after you, once in each view | The flames go with arms and legs up the wall, nothing stiff |
| VF6 | Kill it, in Viewpoint | The shine and the flames go out, its shadow stays |

- Result: 2027-01-02, v0.7.1 (not uploaded), owner, single player. VF1 fails: in Viewpoint the flames on its skin look stiff, and in both views the tall flames move in one direction only; they should be like real fire, chaotic and curved. VF2 fails: the shine doesn't sit on the face; the model itself should shine. VF3 to VF6 not done: in batch 58 again, for the new version.

## Batch 58: Black fire, and the Mimic's look with the Viewpoint add-on (v0.7.1, RM-39)
Where: single

Close the game to the desktop first. Mods on in the main menu: FMG Things in the Dark, ThingsintheDark-Addon 0.4.0, ZombieBuddy, Viewpoint. At the main menu, open Viewpoint's add-on
list (key Delete, Addons) and switch "The Mimic's look (Things in the Dark)" on; it asks once more after this update. Then night, a Mimic in its true form from the "Mimic test" menu; god mode, invisible and ghost mode on until VF12.

| ID | Steps | Expected |
|---|---|---|
| VF7 | The game's own view: watch the large fire and the flames on its skin while it stands still, walks and runs | One wide black fire out of the middle of its body, behind it, never over its face; the flames on its skin are few and soft and melt into it, no jagged fringe; both move all the time, also while it stands still |
| VF8 | Viewpoint, first or third person: the same, and walk once round it | The same fire, from every side, without lines or jumps in it. Four layers out of one point: thin and large outside, small and black inside, each following the one inside it. Also against the sky from below: no purple triangles |
| VF9 | Viewpoint, in the dark: its face, also while it runs, turns its head, opens its mouth, and with you or a wall in between | Its own eyes and teeth shine, exactly where they are; nothing shines through you or a wall |
| VF10 | Viewpoint: its skin and its pool, near and from some 10 tiles | Dark flames lick over its body, not over its face; the pool is smooth, moves, and stays in place when you turn quickly. No purple or coloured spots, no holes in your clothes when it is close |
| VF11 | Switch the add-on off in Viewpoint's list, look again, then on again | Off: no shine, a pool that stands still, the older flames, nothing coloured |
| VF12 | Modes off. Let it climb a wall after you, once in each view | Flames go with it up the wall, no pool up there, nothing stiff |
| VF13 | Kill it, in Viewpoint | The shine and the flames go out, its shadow stays |
| VF14 | Lose the struggle once in Viewpoint and watch the ending | Its face shines in the ending too, nothing coloured |
| VF16 | Viewpoint: watch your FPS with the Mimic right in front of you, then look away | Hardly a difference |
| VF15 | In both views: sandbox "Black flames beside the Mimic" off in the game's settings panel, look, then on again | Off: the large fire is gone, the flames on its skin stay. On: it is back |

- Result (owner, 2027-01-02, v0.7.1): passed VF7, VF8, VF10, VF11, VF12, VF15, VF16. Failed: VF9 (shines just after a lit place, not after a while in the dark), VF13 (goes out at once, should fade), VF14 (the thin body stays in the picture for some seconds at the end). Again in batch 59.

## Batch 59: The Mimic's shine in the dark, its death and the ending in Viewpoint (v0.7.1, RM-39)
Where: single

Close the game to the desktop first. Viewpoint asks once more about "The Mimic's look" (key Delete, Addons). All three in Viewpoint.

| ID | Steps | Expected |
|---|---|---|
| VD1 | God mode, invisible and ghost mode on. At night, away from every light, stand with the Mimic in its true form for two minutes, then walk so that it follows you | Its eyes, teeth and fire stay all the time, and stay on its head while it walks |
| VD2 | Modes off. Kill it | Shine and flames fade within a second, the large fire fades with the falling body; no jump, no purple, its shadow stays |
| VD3 | Modes off. Lose the struggle, watch to the end | Once all of it is in your mouth, nothing of it is left in the picture |

- Result (owner, 2027-01-02, v0.7.1): passed VD2, VD3. VD1: shine and flames hold in the dark ("perfect"), but the innermost flames blacked out its belly; its body must stay visible. Again in batch 60.

## Batch 60: The Mimic's body in front of its fire (v0.7.1, RM-39)
Where: single

Close the game to the desktop first. Viewpoint asks once more about "The Mimic's look" (key Delete, Addons).

| ID | Steps | Expected |
|---|---|---|
| VB1 | Viewpoint, at night and in a lit place: look at the Mimic in its true form from the front, the side and behind | Chest, belly and hips can be seen like the arms and legs; the fire behind it as before |

- Result (owner, 2027-01-02, v0.7.1): passed VB1. Found beside it, in the game's own view: the clear edge of the blaze hides a faded wall behind it. Again in batch 61.

## Batch 61: What stands behind the black fire, in the game's own view (v0.7.1, RM-39)
Where: single

Close the game to the desktop first. Viewpoint off.

| ID | Steps | Expected |
|---|---|---|
| BW1 | The Mimic in its true form beside a wall that the game fades out because you stand behind it, like the one in your picture. Then a window, a door and a tree beside it | Smoke first, then the background: no outline in which the wall is missing |
| BW2 | Look at the blaze on open floor, before a solid wall and upstairs, zoomed in and out | The large flames as you approved them, no visible dots at their edge |

- Result (owner, 2027-01-02, v0.7.1): passed BW1, BW2. The single-player tests of RM-39 are done; hosted: "Local hosted 5", two players: "Dedicated 4".

## Batch 54: The Mimic on a busy server (v0.6.3, RM-36)
Where: dedicated

On Thunderdome, once it has 0.6.3, debug logging on. The fault only shows once the server has made more than about 32,000 zombies since its start, so late in
a session, not right after a restart.

| ID | Who | Steps | Expected |
|---|---|---|---|
| NI1 | Together | Ask for a Mimic from the "Mimic test" menu, modes off, and stay near it for a minute. Claude reads the log | It is there and follows you. The log has no "never arrived here". Counts only if the Mimic's id in the log is negative |

## Batch 55: The night, roads, protection, the new Zone Manager (v0.7.0, RM-37)
Where: dedicated

On Thunderdome with 0.7.0, game restarted fully, debug logging on, all modes off. Play NT1 to NT6 alone, in this order; NT3 first needs one restart after the zone is saved.

| ID | Who | Steps | Expected |
|---|---|---|---|
| NT1 | You | World map, right-click, Zone Manager, with the Map Zones mod's zones in view. Click through the four tabs, move the window by its bar, open a zone in the list and one on the map | The window lies above everything, looks like the RNGesus Admin panel, and shows the right zone |
| NT2 | Together | Draw a new zone, save it, change its name and a number, save, delete it | While drawing only a strip stays; Delete asks once more; Claude checks what the server stored |
| NT3 | You | Look at an Angel and a Mimic Spawn Zone on the map, zoomed in and out | The Angel's and the Mimic's face at each place: framed when it is on the map, see-through while it waits |
| NT4 | Together | Let an Angel catch you. Stand still for 10 seconds, then walk | White outline and "until you move"; with the first step it counts 5, 4, 3, 2, 1, blinks at the end and is gone; then zombies see you |
| NT5 | Together | "Set: stage 2" shortly after 03:30, let it come and fight it until 04:00. Stay near your base, then wait for 22:00 | At 04:00 it lets go and runs off, no Mimic by day, at 22:00 the next one comes with the wounds it had. You are still at stage 2 all day |
| NT6 | Together | By day, go to a place in a Mimic Spawn Zone; go again after 22:00 | By day nobody is there, and the window says "only from 22:00 to 04:00"; at night it stands there |
| NT7 | Claude | After a few restarts with an Angel Spawn Zone that has streets in it | Every gravestone put down in the log lies off the roads of the game's own map |
| NT8 | You | Needs P2: P2 watches P1 land after a grab | P2 sees P1's white outline, and it goes when the countdown is over |

- Result: closed, 2027-01-01, Thunderdome, v0.7.0. NT1, NT3, NT5, NT6 pass. NT2 fails: the release of the button counted as the first corner. NT4 fails: it counted during the fall, and the
  look should be that of the login protection. Server log: protection ended 7.7 s after the landing; the Mimic ran off at 04:00 and was gone 19 s later. The logs at hand don't show the 22:00 half of NT5. NT7 and NT8 weren't played. All of that is in batch 56.

## Batch 56: The fixes after batch 55 (v0.7.1, RM-38)
Where: dedicated

On Thunderdome with 0.7.1, game restarted fully, debug logging on, all modes off.

| ID | Who | Steps | Expected |
|---|---|---|---|
| NF1 | You | Zone Manager, "Draw on the map", then two clicks on the map | Nothing is set until your first click on the map; the second click finishes the rectangle |
| NF2 | Together | Let an Angel catch you. Stay still for 10 seconds once you are up, then walk | White outline at once, no number while you fall, lie or stand. With the first step a red 5s, 4s, 3s, 2s, 1s beside you, like after logging in |
| NF3 | Together | "Set: stage 2" shortly after 03:30, let it come to you inside a building and wait for 04:00 | It runs off without a stutter. Claude: no pause of the Mimic above 20 ms while it runs away |
| NF4 | Together | After NF3 stay until 22:00 | The next one comes, with the wounds it had. Claude: its health and kicks before and after |
| NF5 | Claude | =NT7 | |
| NF6 | You | =NT8 | |

## Open for later: hard to set up (RM-26, RM-28)

Where: single

No hurry: only when it comes up by itself.

| ID | Steps | Expected |
|---|---|---|
| PT1 | Without debug mode, right-click; then in debug mode | Without: no Mimic test anywhere. With: it is in the Debug menu |
| CL3 | You on a flat roof with a tall fence on its edge and no stairs to it, the true form after you | It climbs up and goes over the tall fence in one move, about 3 seconds |
| LA7 | Get into a car while it is breaking or climbing its way to you | It stops being on its way to you and does what it always does at a vehicle |

- Progress 2026-12-30, v0.5.64, single player: PT1 pass, by the owner.
- Progress 2026-12-29, v0.5.55, single player: CL3, LA7 pass. The log has both: up and down a wall of 2 floors over a tall fence; up to a boarded window, then the laugh and gone as its victim looked away.
- Found by the owner: with a crate or something else it can't pass behind a window, the Mimic gets stuck. Decided by the owner (2026-12-29): it crawls over it, however many stand in a row, and lands on all fours. The moves are drawn (`FMGTitD_Mimic_Moves_v14.blend`), approved the same day, in the game with v0.5.56 (batch 38, CR1, CR2). In the log it came in through the window on floor 1 and then waited: "no stairs, ladder or wall to you".

## Hosted tests by Claude (RM-33)

Where: hosted

Run by the `/pz-hosted-test` skill (this mod's part: `tools/hosted/`) on a separate local server (dedicated type, no Steam) with the normal game; only tests the owner has already passed in single player. The marks and notes here are Claude's ("Claude, hosted ..."), taken from the logs of the player's game and the server, not the owner's.

| ID | Steps | Expected |
|---|---|---|
| HMD5 | The owner's MD5 (batch 25): a still copy 15 tiles away; the player walks up to 8 to 9 tiles, waits 20 seconds, then the Mimic is removed | No M.A.D. beyond 10 tiles, it starts at 10; panic full as long as it lasts, on the player's game and the server; M.A.D. ends and panic falls once the Mimic is gone |
| HHA12 | The owner's HA12 (batch 26): in a house, "First visit now", listen 5 seconds, the player opens that door | Knocks, nothing before the door opens; full panic at once, only falling from then on, on the player's game and the server; stage 0, no Mimic, no M.A.D. |
| HDO1 | The owner's DO1 (batch 26): a copy outside, the player inside with their back to the shut door; then the same door shut and locked by the player. The copy is removed once it is through | Unlocked: it opens it, no damage. Locked: one blow a second, 125 damage each, until its health is used up |
| HED2 | The owner's ED2 (batch 25): a Mimic killed as a copy, another one killed while it runs away. The kills and the three won struggles come from the test menu's commands, not from shots and keys | Fought off Death both times: icon, double XP on the player's game and the server; the Mimic is gone |
| HZO1 | The owner's ZO1 (batch 22): a still copy 8 tiles ahead and 8 zombies round the player, all outdoors; 20 seconds to settle, 20 seconds watched | None attacks; all are 9 tiles or more from the player and from the Mimic, in the player's game and on the server |
| HSB1 | The owner's SB1 (batch 22), in the same scene: "Zombies keep away" off through the admin's sandbox settings, then on again | Off: they come for the player. On: they leave again |
| HSB2 | The owner's SB2 (batch 22), in the same scene, before the zombies: "Mimics" off, ask for a new one, on, ask again | Off: gone within 2 seconds, no new one. On: a new one comes |
| HHA3 | The owner's HA3 (batch 24): stage 0, "Second visit now", the player opens the door and looks out | It waits behind the door, stays for its laugh (timed, not heard), then runs and is gone only far away; stage 1, full panic and stress, no Fought off Death |
| HHA11 | The owner's HA11 (batch 24), on the same visit: one blow while it laughs, one while it runs, through the game's own damage code on the server (no real shots) | No damage, it runs all the same, no Fought off Death |
| HHA7 | The owner's HA7 (batch 23), after the same visit: 2 in-game days really pass, 200 times as fast; then "24 hours without a step" twice | Stage 1 falls to 0 after 48 hours; stage 0 ends |
| HHA8 | The owner's HA8 (batch 24), after that: first day 1, chance 100, inside a house; god mode on past 22:00, then off | Nobody comes with god mode on, and the text names it; then the visit comes before 04:00 |

- Result: closed, 2026-12-28, v0.5.43, by Claude on the local server: 11 of 11 pass, no errors from the mod in either log. The rows stay here because `/pz-hosted-test` needs them to run a test again.
- Result: repeated 2026-12-29, v0.5.54, by Claude on the local server: 11 of 11 pass, no errors from the mod in either log. HMD5 failed in the first run (first seen at 7.89 tiles): the test's fault, it read the distance only twice a second while the player covered about 3 tiles between two readings. It now notes the distance in the frame M.A.D. starts, same limits (8.5 to 10.2): 9.73 tiles in the second run. Open: the test player walked there at about 5 to 6 tiles a second (2 on 2026-12-28), neither running nor sprinting; cause unknown, in HDO1's scene it is as fast as on v0.5.43.

## Local hosted 1: Claude's tests (RM-33)

Where: hosted

Everything here can be read from positions, health, stages, panic and times in the two logs. What only eyes and ears can judge is left out on purpose: it is in "Local hosted 2". Each round below is meant as one or two runs of `/pz-hosted-test`; what the logs of your own session ("Local hosted 2") prove is marked here without a run.

- Progress: HS23, HS25, HS26, HCA9, HRU1, HCH3, HCH5, HED1, HGM2, HCH11, HCL5, HCL6, HHI1, HHI3, HWI6, HPT3, HS21, HS29, HS30, HS31, HS32, HS33, HS34, HS35, HCA1, HCA2, HCA4, HCA6, HCA7, HCA8, HCA10, HCA11, HHA1, HHA4, HHA6, HHA10, HRU3, HRU2, HRU4, HRU5, HCH6, HGM1 pass
  16 of them proven by Claude from the owner's hosted session of 2026-12-29 (0.5.55), 26 passed by the owner on 2026-12-29 (0.5.58). Of those 26 the logs show 14 in full (HCA8 from the 12:52 run, 0.5.56) and 5 in part:
  HS32 (no hit from 10 to 15 tiles), HCA6 (no leap), HCA7 (not looking away after the laugh), HRU4 (not downwards), HCH6 (no fence, not killed while it ran).
  Seven are not in the logs and count by the owner's word: HS35, HCA2, HCA11, HHA1, HHA4, HHA6, HRU5.
- Progress: HWL2, HDO2, HBR1, HBR2, HBR6, HBR4, HBD5, HBR5, HBR7, HLA4, HHI7, HFL3, HWL1, HWL3, HCL1, HCL2, HCL7, HLA5, HTB2, HWI4, HWI5, HCL9, HUP1, HUP2, HUP3, HWI7, HWI8, HWI1, HLW7, HWI2, HWI3, HCR1, HCR2, HLW1, HLW2, HLW3, HLW4, HLW5, HLW6, HPT4, HMR1, HMR2, HMR3, HMR4, HAP1, HAP13, HAP15, HLR2, HWR4, HGB1, HIX1, HIX2, HIX3 pass
  Played by Claude on 2026-12-29 (0.5.59, four runs of the test script, 58 minutes). On buildings made for the test; doors opened, hits, kills and struggles won by command; looks and sounds not judged.
  In part: HUP1 (no basement), HLW4 (a copy of the building, not the Havisham Hotel), HWR4 (test forest, not a cemetery).
- Progress: HBR8, HCL12, HCL4, HCL11, HHI5, HCL8, HHI4, HFE1, HFE2, HFE3, HFE4, HFE5, HAP2, HAP9, HCL10, HHI6, HGR1, HFE6 pass
  HBR8, HCL12, HCL4, HCL11, HHI5, HCL8, HHI4, HFE1, HFE2, HFE3, HFE4, HFE5, HAP2, HAP9: played by Claude on 2026-12-30 (0.5.61, two runs of the test script, 21 minutes), under the same conditions as above.
  HCL10, HHI6, HGR1: passed by the owner on their own hosted game, 2026-12-30 (0.5.61).
  HFE6: passed by the owner on their own hosted game, 2026-12-30 (0.5.63): the Angel one floor below, no panic.

HCH9 was played by the owner on 2026-12-30 (v0.5.68): it takes the gun, shoots until it is empty, shoves and stomps, but slid along while you backed away and shot late. Fixed in v0.5.69, played again as MP31.

| ID | Who | Steps | Expected |
|---|---|---|---|
| HS21 | Claude | =S21 | |
| HS23 | Claude | =S23 | |
| HS25 | Claude | =S25 | |
| HS26 | Claude | =S26 | |
| HS29 | Claude | =S29 | |
| HS30 | Claude | =S30 | |
| HS31 | Claude | =S31 | |
| HS32 | Claude | =S32 | |
| HS33 | Claude | =S33 | |
| HS34 | Claude | =S34 | |
| HS35 | Claude | =S35 | |

Round B: vehicles

| ID | Who | Steps | Expected |
|---|---|---|---|
| HCA1 | Claude | =CA1 | |
| HCA2 | Claude | =CA2 | |
| HCA4 | Claude | =CA4 | |
| HCA6 | Claude | =CA6 | |
| HCA7 | Claude | =CA7 | |
| HCA8 | Claude | =CA8 | |
| HCA9 | Claude | =CA9 | |
| HCA10 | Claude | =CA10 | |
| HCA11 | Claude | =CA11 | |

Round C: visits

| ID | Who | Steps | Expected |
|---|---|---|---|
| HHA1 | Claude | =HA1 | |
| HHA4 | Claude | =HA4 | |
| HHA6 | Claude | =HA6 | |
| HHA10 | Claude | =HA10 | |

Round D: chase, fight and taken body (struggles are won and lost by the test menu's command, not with keys)

| ID | Who | Steps | Expected |
|---|---|---|---|
| HRU1 | Claude | =RU1 | |
| HRU2 | Claude | =RU2 | |
| HRU3 | Claude | =RU3 | |
| HRU4 | Claude | =RU4 | |
| HRU5 | Claude | =RU5 | |
| HCH3 | Claude | =CH3 | |
| HCH5 | Claude | =CH5 | |
| HCH6 | Claude | =CH6 | |
| HED1 | Claude | =ED1 | |
| HGM1 | Claude | =GM1 | |
| HGM2 | Claude | =GM2 | |
| HDO2 | Claude | =DO2 | |
| HCH11 | Claude | =CH11 | |
| HTB2 | Claude | =TB2 | |

Round E: walls, stairs, breaking in

| ID | Who | Steps | Expected |
|---|---|---|---|
| HWL1 | Claude | =WL1 | |
| HWL2 | Claude | =WL2 | |
| HWL3 | Claude | =WL3 | |
| HUP1 | Claude | =UP1 | |
| HUP2 | Claude | =UP2 | |
| HUP3 | Claude | =UP3 | |
| HBD5 | Claude | =BD5 | |
| HBR1 | Claude | =BR1 | |
| HBR2 | Claude | =BR2 | |
| HBR4 | Claude | =BR4 | It comes up to the door or furniture as the copy, changes there, breaks it, is the copy again (v0.5.56) |
| HBR5 | Claude | =BR5 | |
| HBR6 | Claude | =BR6 | |
| HBR7 | Claude | =BR7 | |
| HBR8 | Claude | =BR8 | |

Round F: climbing and waiting

| ID | Who | Steps | Expected |
|---|---|---|---|
| HCL1 | Claude | =CL1 | |
| HCL2 | Claude | =CL2 | |
| HCL4 | Claude | =CL4 | |
| HCL5 | Claude | =CL5 | |
| HCL6 | Claude | =CL6 | |
| HCL7 | Claude | =CL7 | |
| HCL8 | Claude | =CL8 | |
| HCL9 | Claude | =CL9 | |
| HCL10 | Claude | =CL10 | |
| HCL11 | Claude | =CL11 | |
| HCL12 | Claude | =CL12 | |
| HLA4 | Claude | =LA4 | |
| HLA5 | Claude | =LA5, but look only once it is on the ladder or stairs | It finishes the climb as the copy though you watch; watched from the start it stays down (v0.5.57) |
| HHI1 | Claude | =HI1 | |
| HHI3 | Claude | =HI3 | |
| HHI4 | Claude | =HI4 | |
| HHI5 | Claude | =HI5 | |
| HHI6 | Claude | =HI6 | |
| HHI7 | Claude | =HI7 | It waits while watched. Then it runs to the window or door as the copy, changes there and breaks in, also when looked at again (v0.5.56) |

Round G: upstairs windows, leaps, marked points

| ID | Who | Steps | Expected |
|---|---|---|---|
| HWI1 | Claude | =WI1 | |
| HWI2 | Claude | =WI2 | |
| HWI3 | Claude | =WI3 | |
| HWI4 | Claude | =WI4 | |
| HWI5 | Claude | =WI5 | |
| HWI6 | Claude | =WI6 | |
| HWI7 | Claude | =WI7 | It stays the copy, down on its own floor, and copies you (v0.5.57) |
| HWI8 | Claude | =WI8 | |
| HLW1 | Claude | =LW1 | |
| HLW2 | Claude | =LW2 | |
| HLW3 | Claude | =LW3 | |
| HLW4 | Claude | =LW4 | |
| HLW5 | Claude | =LW5 | |
| HLW6 | Claude | =LW6 | |
| HLW7 | Claude | =LW7 | |
| HPT3 | Claude | =PT3 | |
| HPT4 | Claude | =PT4 | |
| HCR1 | Claude | =CR1 | |
| HCR2 | Claude | =CR2 | |
| HFL3 | Claude | =FL3 | |

Round H: Angels

| ID | Who | Steps | Expected |
|---|---|---|---|
| HFE1 | Claude | =FE1 | |
| HFE2 | Claude | =FE2 | |
| HFE3 | Claude | =FE3 | |
| HFE4 | Claude | =FE4 | |
| HFE5 | Claude | =FE5 | |
| HFE6 | Claude | =FE6 | |
| HMR1 | Claude | =MR1 | |
| HMR2 | Claude | =MR2 | |
| HMR3 | Claude | =MR3 | |
| HMR4 | Claude | =MR4 | |
| HAP1 | Claude | =AP1 | |
| HAP2 | Claude | =AP2 | |
| HAP9 | Claude | =AP9 | |
| HAP13 | Claude | =AP13 | |
| HAP15 | Claude | =AP15 | |
| HLR2 | Claude | =LR2 | |
| HGR1 | Claude | =GR1 | |
| HGB1 | Claude | =GB1 | |
| HWR4 | Claude | =WR4 | |

Round I: item XP, with FMG-RNGesus loaded

| ID | Who | Steps | Expected |
|---|---|---|---|
| HIX1 | Claude | =IX1 | |
| HIX2 | Claude | =IX2 | |
| HIX3 | Claude | =IX3 | |

## Local hosted 2: with you, one session (v0.5.55)

Where: hosted

Host the game yourself (Host button, debug mode, debug logging on), at night, god mode, invisible and ghost mode **off** (top line of the Mimic test menu). **You** tests: you already judged these in single player, so the only question is whether it looks and sounds the same hosted. **Together**: play it and mark what you saw; when you say the tests are updated, Claude reads both logs and adds its part. The order suits one session: looks first, then fights, dying last. **Quit to the desktop once before it** (v0.5.55).

**Extras, only if you feel like it**, each saves tests on Claude's list; nothing to mark, the log shows them: at stage 2 shoot a Mimic dead (S25); after HCA3 stay by the car a minute, once get out while it laughs (CA1, CA6); go upstairs and down again with it behind you, as a copy and in its true form (RU4, UP1, UP2); lock a door or block one with furniture and look away (HI7, BR1, BR4); win all three struggles and let it run (CH5, ED1); stand on a roof without stairs and turn your back to it (HI3, CL1).

| ID | Who | Steps | Expected | Your part | Claude's part, from the logs |
|---|---|---|---|---|---|
| HCH1 | You | =CH1 | | The change and its smoke | |
| HMP17 | You | =MP17 | | Legs and voice, no sliding | |
| HMP8 | You | =MP8 | | No stop or sliding round a reload | |
| HVO1 | You | =VO1 | | Hand, sound, delay | |
| HMD1 | You | =MD1 | | The M.A.D. picture | |
| HRN1 | You | =RN1 | | Its steps match its speed | |
| HSN1 | You | =SN1 | | Growl and panting, no gaps | |
| HSN2 | You | =SN2 | | Sounds of change, leap, struggle, kick | |
| HBD4 | You | =BD4 | | The head bang at the door | |
| HLW8 | You | =LW8 | | Climb and leap from the side | |
| HSH1 | You | =SH1 | | The shadow fading | |
| HHA2 | You | =HA2 | | Puff, trail and fading | |
| HCA5 | Together | =CA5 | | Note the time of every hitch | How long each was and how much came from the Mimic |
| HWA1 | Together | =WA1 | | Does it copy you, does its shot hurt | Shots, hits, damage both ways |
| HWA2 | Together | =WA2 | | The same through a window | The same, and when it changes |
| HDF1 | Together | =DF1 | | Shoot at it | Distance and damage of each shot |
| HDF2 | Together | =DF2 | | Shoot at it | That none counted |
| HDF3 | Together | =DF3 | | Shoot, stand above or below it | That none came through the floor |
| HEX1 | Together | =EX1 | | Throw, watch its throw | Delay, place, fire damage |
| HEX2 | Together | =EX2 | | Throw, watch its throw | Kind, delay, damage |
| HEX3 | Together | =EX3 | | Set it on fire | Its health while it burns |
| HCA3 | Together | =CA3 | | Drive into it, is there a corpse pose | Its health and state |
| HST2 | Together | =ST2 Normal is enough. | | Tap the keys, does it feel right hosted | Keys a second, length, result |
| HS27 | Together | =S27 | | Lose, make a new character | Death, stage and fear of the new one |
| HCH8 | Together | =CH8 | | Go back to your old body | At what distance it gets up, weapon, items |

- Result: closed, 2026-12-29, v0.5.55 on 42.23.0, the owner hosting: 21 pass, HWA1, HWA2, HDF1, HDF3 fail. No errors from this mod in either log.
- Found: between floors the game's own sight always says "not seen", so a watched copy came running instead of copying (HWA1, HWA2, HDF1; HDF3 couldn't be tested). On the same floor it changed on the spot when the owner hid instead of at the window (HWA2). In multiplayer the server's order to take a zombie away reaches the player's game seconds late: it stood frozen by the car (HCA3) and its thin body stayed in the player's corpse (HS27); a second laugh began over the first and broke off. HMP17: a hand raised in a shout while strafing, and only 4 of 8 stepping directions. All fixed in v0.5.56: batch 38 and "Local hosted 3".
- Claude's part, from the logs: HCA5 31 hitches, longest 783 ms, one with more than 5 ms from the Mimic (80 ms, as it ran away). HDF2 at 15.1 tiles no damage to the copy, its shot took 20 (the owner: right so). HEX1 thrown back 8 tiles within a second. HEX2 thrown back 6 and 10 tiles, 5 damage each. HEX3 20 health in 46 seconds of fire, none beyond 10 tiles. HCA3 no damage from the car. HST2 30 struggles, 28 won: Easy 2.2 / 2.6 / 2.8 seconds with 6 / 9 / 10 keys, Normal 2.8 / 3.8 / 6.4 with 9 / 14 / 26, Hard 3.2 / 6.6 won with 12 / 29, the third lost after 7.8 with 35. HS27 stage 2 over, Fear of Reflections 5 days. HCH8 the body got up at 5.5 tiles; lost with bare hands, so no weapon to take.
- "Another one right after I killed one with fire": no fault. The burned one came from the test menu at 10:45:02 and had nothing to do with the stage; stage 2, set at 10:46:57, had its own waiting.

## Local hosted 3: what only shows hosted (v0.5.56)

Where: hosted

After batch 38. **Quit to the desktop once before it** (new animations). God mode, invisible and ghost mode **off**.

| ID | Who | Steps | Expected | Your part | Claude's part, from the logs |
|---|---|---|---|---|---|
| HCA12 | Together | "Set: stage 2", let it come within 10 tiles, get into a car, look away while it laughs, look back | Gone at once with smoke and shadow, nothing stands frozen. The laugh is heard once to its end, not cut off | Freeze, laugh | When it was gone in both games |
| HS36 | Together | "Set: stage 2", lose the struggle, look at your body from the death screen or with the new character | No thin black body left in or beside your corpse | Your corpse | When it was gone in both games |
| HFL1 | Together | =FL1 Then let it shoot you, within 10 tiles | It copies you and both can be hurt; not with a floor between you | Shoot | Distance and damage of each shot |

- Result: closed, 2026-12-29, v0.5.56, hosted by the owner. HCA12 passes (gone in both games at once, the laugh to its end). HS36 fails: the limp body is gone, but the thin one stayed as black splinters from the end of its animation until death, 2.2 seconds. HFL1 fails: a ladder led up to the roof, and the copy used open ladders though watched. Both show in single player too and are fixed in v0.5.57: FL4, CH12 in batch 39.

## Local hosted 4: zones, deleting an Angel, the map reset (v0.5.75, RM-31, RM-34)

Where: hosted

Everything here passed in single player (batches 49 to 52). A "restart" is: quit to the main menu and host the same server again. On the zone map a full square is there, a hollow one waits for you; the number is the floor.

Yours, one session with one restart. Host it yourself as admin, debug mode, debug logging on. God mode on; "modes off" means god mode, invisible and ghost mode off (they come back on at every load). Go in the order of the table.

| ID | Who | Steps | Expected | Your part | Claude's part, from the logs |
|---|---|---|---|---|---|
| HZL2 | You | Zone Manager, draw and save three zones at least 100 tiles apart: an Angel Spawn Zone over part of a town (basement chance 100, maximum 2); a Mimic Spawn Zone over two-storey houses (chance 100, maximum 2, box off); another one like it, box ticked. Then restart and open the Zone Manager | Each save ends on "Saved ...", not on "Saving...". Created by and Last saved show your player name and the date, before and after the restart. One hollow square in each zone | The window | |
| HAZ3 | Together | Go to the Angel zone's hollow square, down into the basement | A gravestone in a room you can walk to, not in a doorway or at the stairs | Does it stand well | Where it was put, how many the zone counts |
| HAD2 | You | Sledgehammer in hand, right-click that gravestone, Destroy | It can't be chosen for destroying | Can you pick it | |
| HAD4 | Together | Modes off, wake that Angel and let it leave its pedestal. God mode on. Right-click its statue or its pedestal, "Delete Weeping Angel" | Statue and pedestal both disappear at once and stay away | Does anything stay behind on your screen | Its hunt, the deletion, nothing left on its list |
| HZS3 | Together | Test menu > Haunting > "Set: no stage". Modes off. Go up to the hollow square's floor in the zone with the box **off** | It stands in a room in its true form, silent. The moment you see it: panic, stage 1 icon, it laughs and runs | Does it look and sound as in single player, no jump or slide | Its place, stage, panic, when it was gone in both games |
| HZS5 | Together | "Set: no stage" again. Modes off. Walk towards the hollow square of the zone with the box **ticked**, from more than 50 tiles away. God mode on again at the end | About 40 tiles away you get the stage 2 icon, and a copy of you comes out after you | Does it wear your clothes, does it come out properly | Distance at stage 2, its way to you |

Claude's, on the local test server. What the logs of the session above prove is marked without a run. One run of the script plays them all, with four server restarts and a fifth without the saved map.

| ID | Who | Steps | Expected |
|---|---|---|---|
| HAZ4 | Claude | A zone's Angel in a basement is seen, then nobody looks | It wakes and hunts the player, up the stairs too |
| HAZ5 | Claude | Angel Spawn Zone with basement chance 0, restart, go there | The gravestone stands at ground level on a tile that can be reached |
| HAZ6 | Claude | Maximum 2, three restarts. Then a whole gravestone of the zone is picked up and put down outside it, one more restart | One more gravestone at each restart, never more than 2. The one picked up no longer counts, and one new one comes |
| HAD3 | Claude | An admin deletes a whole gravestone, then leaves the area and comes back | Gone in the player's game and on the server, and it stays gone |
| HZS2 | Claude | Mimic Spawn Zone, chance 100, maximum 2, three restarts | One Mimic waiting, then two, then still two, all on floor 1 or higher |
| HZS4 | Claude | See a waiting Mimic with god mode on, then with all modes off | Nothing with god mode on; then stage 1, and it runs away |
| HZS6 | Claude | Box ticked, the player drives past the place in a car without getting out | No stage, no copy |
| HZH1 | Claude | A Mimic Haunt Zone with chance 100, no stage, the player spends the night in a house outside it | Nobody knocks |
| HZH2 | Claude | The next night in a house inside the zone, sandbox chance 10 | It knocks before 04:00; the door opened: stage 0 |
| HZR1 | Claude | A whole gravestone is put down outside every zone. Server off, map folder renamed, server on, go there | No gravestone and no Angel there; the zone's old ones are off the list too, and the restart adds one. One that was only planned (hollow square) stays |

- Progress: HZL2, HAZ3, HAD2, HAD4, HZS5, HZS6, HZH2, HAZ5, HAD3, HZH1, HZS2, HZS4, HAZ6, HZR1, HAZ4 pass
  2026-12-31, v0.5.75, the owner hosting, no errors from this mod in either log. HZL2 and HAD2 by the owner's word, HAZ3, HAD4 and HZS5 by the owner and the logs, HZS6 and HZH2 by Claude from the logs.
  HAZ3: basement gravestone at 6323,5522,-1. HAD4: woke, left its pedestal, frozen by god mode on the same tile, then deleted; so its hunt (HAZ4) isn't shown.
  HZS5: the copy came out in 6 of 6 clothes, down the stairs and through a window; it began when the owner got out of a car about 13 tiles away, so the 40 tiles aren't shown hosted.
  HZS6: about 15 seconds in a car within 40 tiles, stage 0 all the time. HZH2: zone chance 100, sandbox 10, it knocked in the zone, opened: stage 0.
  Run of the script, 2026-12-31, v0.5.76, 15.9 minutes, five restarts, no errors from this mod: HAZ5 (none before the restart, one after it, on floor 0, walked up to 1.65 tiles), HAD3 (gone at once and after coming back,
  the menu's command was sent, not clicked) and HZH1 (0 knocks from 22:00 to 04:00, the text gives the reason) pass. HZS2, HZS4, HAZ6, HZR1 and HAZ4 have no result: the zone's Mimic had been given a place on a piece of roof
  (10765,9827,1), got another one 265 tiles away when the player came, and the scene waited at the old one. v0.5.77: roofs and balconies are no longer picked; the scene follows.
  Second run, 2026-12-31, v0.5.77, 18.7 minutes, no errors from this mod: the other five pass. HZS2 and HAZ6: one, two, two; the gravestone carried out of the zone no longer counted and the next restart brought a new one.
  HZS4: 4.8 tiles away on floor 1, nothing with god mode on; with it off stage 1 at once, full panic, it ran 27 tiles. HAZ4: woke in the basement, up the stairs 22 seconds after the player had left, reached the player.
  HZR1: marked failed at first, by a wrong expectation of the test: the Angel on the map and the moved one were deleted, the gravestone that was only planned stayed and one was added (2 of 2). Judged again from the same logs.
- Result: closed, 2026-12-31, all pass. HZS3 passes on v0.5.77 (owner and logs): both waiting Mimics of MSZ1 (6960,5582,1 and 6962,5586,1) noticed the owner, stage 1, laughed and ran off, no errors.
  It also worked on v0.5.75, as the owner said; Claude's "never noticed" was most likely wrong. A Mimic that gets its body with the player already in the room is faded in by the game and notices only once it can be seen:
  4.3 s and 5.3 s after it appeared this time, and on v0.5.75 god mode was on again after 3.3 s at most. Its height was exactly its floor's, so the floor change of v0.5.76 wasn't the cure; it does no harm and stays.
  On v0.5.75 the log didn't have how visible it was, so that part isn't proven.

## Local hosted 5: the Mimic's fire, its death and the ending (v0.7.1, RM-39)

Where: hosted

Only what could differ from single player: there the server decides when it dies and when the struggle is over. One session, no restart. Debug logging on, modes off for HF1 and HF2, Viewpoint and our add-on on.

| ID | Who | Steps | Expected | Your part | Claude's part, from the logs |
|---|---|---|---|---|---|
| HF1 | Together | Stage 2, in Viewpoint: kill your Mimic | Shine and small flames fade in about 0.75 seconds, the large fire in about 1.5, its shadow stays | Does it fade, or go out at once | The time of its death in the server's and your log |
| HF2 | Together | Stage 2, in Viewpoint: lose the struggle and watch the ending | Nothing of its thin body stays in the picture at the end | Is anything left | When the body with nothing to see was put on, in both logs |
| HF3 | Claude | The logs of that session | No errors or missing files of this mod in either log | | |

## Dedicated 4: the Mimic's fire for a second player (v0.7.1, RM-39)

Where: dedicated

P1 has the Mimic, P2 watches. Modes off for both.

| ID | Who | Steps | Expected |
|---|---|---|---|
| DF1 | You | P2 watches P1's Mimic in its true form, in the game's own view and in Viewpoint | The same fire as P1 sees |
| DF2 | You | P2 watches while P1 kills it, and once while P1 loses the struggle | Its fire fades when it dies; nothing is left of it after the ending |

## Dedicated 1: the release on Thunderdome (RM-20, RM-31, RM-34, RM-26)

Where: dedicated

After the Workshop upload. P1 is the admin: the role must be named exactly "admin", in debug mode for the Mimic test menu. P2 is a normal player. Sandbox "debug logging" on. God mode,
invisible and ghost mode **off** for both (P1's come back on at every load). Since v0.7.0 Mimics are out only from 22:00 to 04:00: play their tests at night. Three parts: A alone, B with P2, C with the server's other mods. Two restarts, both in part A.

**A. Simple check, P1 alone**

| ID | Who | Steps | Expected | Your part | Claude's part, from the logs |
|---|---|---|---|---|---|
| DA1 | Claude | The server starts with the new version, P1 joins | Right version on both sides, no errors from this mod, every animation and sound loads |  | Both logs |
| DA2 | Together | Zone Manager: save an Angel Spawn Zone, a Mimic Spawn Zone (chance 100, box off) and a Mimic Haunt Zone. Trap one Angel with a mirror. Restart the server | All three zones are still listed, the first two show a see-through face; the Angel is still trapped on the same tile | The window, the Angel | What was placed where, the trap before and after |
| DA3 | Together | Look at an Angelic Gravestone, wait 30 seconds, look away and let it catch you. Stand still, then walk, then go back to it | Static and scream, you land far away or in the drop-off zone; zombies ignore you until 5 seconds after you move; it hunts you again | Screen, sound, zombies | Woken, route, landing, protection over |
| DA4 | Together | Go to the Mimic zone's hollow square, on its floor | It stands there in its true form; panic, stage 1, it laughs and runs | Look and sound | Its place, stage, when it was gone |
| DA5 | Together | Test menu "Set: stage 2". Let it copy you, let it grab you once and win, then kill it | A copy with your clothes and weapon, a fair struggle, a body at the end, "Fought off Death" | Does it feel as in the hosted game | Delays, keys, damage, reward |
| DA6 | Together | "Set: stage 1", log off, restart the server, log in | Still stage 1, no plain zombie left where a Mimic was | Icon | Stage before and after |

- Progress (owner, 2027-01-01, Thunderdome, v0.6.3): DA3, DA4, DA5 pass
- Progress (owner, 2027-01-01, Thunderdome, v0.7.0): DA2, DA6 pass

**B. What the other player sees, P1 and P2**

| ID | Who | Steps | Expected | Your part | Claude's part, from the logs |
|---|---|---|---|---|---|
| DB1 | Together | =DS3 | | Say when you swapped | It never moved while either looked |
| DB2 | You | =DS4 | | Compare both screens | |
| DB3 | Together | =DS5 | | Play it | Whom it hunts, distances |
| DB4 | Together | =DS6 | | What each of you heard | Who was sent which sound |
| DB5 | Together | =DS7 | | What each screen showed | Landing place, only P2 was sent it |
| DB6 | Together | =DS14 | | Both moodles | Panic and stress of both |
| DB7 | You | =DS10 | | Both menus | |
| DB8 | Together | =DS11 | | Log off and in | Its place before and after |
| DB9 | You | =DM1 | | What each of you heard | |
| DB10 | Together | =DM2 | | P2's icons and screen | Stage, panic and stress of both |
| DB11 | Together | =DM3 | | P2's icon | Both stages |
| DB12 | Together | =DM5 | | Who stepped when | Time and stage of each |
| DB13 | Together | =DM6 | | Does each copy the right player | Victim, distance, health of each |
| DB14 | Together | =DM7 | | Shoot | Damage by player |
| DB15 | You | =DM8 | | P2's screen | |
| DB16 | Together | P1 loses the struggle and dies. P2 goes to the body, then kills it. Before that P2, at no stage, looks at it | It gets up and attacks P2; P2 gets no stage from it; everything P1 carried is on it | Both screens | When it got up, whom it hunts, its bag (=DM4) |

**C. With the server's other mods**

What the files already show (2026-12-31, the server's mod list of 2026-12-24): nobody else uses tile number 8143 or replaces the game's body shaders. Aegis, Daily Challenges and New Music change the
same tile functions and all pass the question on, so the statues' protection should hold.

| ID | Who | Steps | Expected | Your part | Claude's part, from the logs |
|---|---|---|---|---|---|
| DC1 | You | Project Viewpoint: P1 in first person, look at an Angel, then at a Mimic as a copy and in its true form | 3D Angel; the Mimic whole, right size, right clothes | P1's screen | |
| DC2 | Together | Project A-Life: a Mimic at stage 2 within 15 tiles of some of its NPCs, then an awake Angel near them | The NPCs go on as before, not frozen or sent away; their shots hurt neither | The NPCs | Damage and who dealt it |
| DC3 | Claude | The Mutants, Cry of Fear Monsters, PhunSprinters 2: every Mimic of parts A and B | None was turned into another monster or began to act as a zombie |  | Look number and health of each Mimic from beginning to end |
| DC4 | Together | One of their monsters within 10 tiles while a Mimic fights you | It keeps away like any zombie, and is itself again afterwards | The monster before and after | Held and let go |
| DC5 | Together | Shoot and hit the copy with a Guns of Marz gun (Viewpoint True Ballistics on), then with an axe (Real Limbs, Wounds Overhaul, Tripping Zombies on) | It uses the same gun; each hit counts once; it loses no limb and doesn't fall before it is dead | Gun, limbs, falls | Each hit and its damage |
| DC6 | You | Status icons beside FMG-RNGesus, Moodle Framework and CH Status HUD | Nothing covers anything else | The right edge of the screen | |
| DC7 | Together | FMG-RNGesus: kill your Mimic with a gem weapon in hand | The item gains XP and the copy on the body has the same gems | The weapon on the body | XP and item data |
| DC8 | Together | Sledgehammer on a gravestone outside and inside an Aegis zone; then P1 "Delete Weeping Angel" | Can't be destroyed in either place; the admin's delete works | Try it | The deletion |
| DC9 | Together | At stage 0, spend a night in an RV interior, then let an Angel catch you just after leaving it | No errors, no Mimic stuck in there, you land on the normal map | Where you end up | Knocks, landing |
| DC10 | Together | FMG Reset Tool: the next weekly reset | The zones' Angels are gone from map and list, one new one per zone after the restart; vanilla gravestones as before | One look at a cemetery | Lists before and after |
| DC11 | Claude | The whole session with every mod on | The mod's work on the server stays short: no pause of more than 50 ms from it outside the first 5 minutes after a join |  | Timing lines |

## Dedicated 3: the voice add-on with two players (ThingsintheDark-Addon v0.3.1)

Where: dedicated

Both mods and ZombieBuddy on, voice chat on. The add-on's own tests alone (VE5 to VE10) passed on 2026-12-30.

| ID | Steps | Expected |
|---|---|---|
| VD1 | Talk near your copy, then let the Mimic really kill you. The other player goes to your body | It gets up; they hear your earlier sentences from it |
| VD2 | Both stand near it | Both hear the same sentence at the same moment |
| VD3 | One of you kills it | Silent for both. Claude reads the deleting in the logs of both games and the server |

## Dedicated 2: the Mimic with two players (RM-26, RM-33)

Where: dedicated

P1 has the Mimic, P2 is the other player. None of this was ever tested. All modes off for both.

| ID | Who | Steps | Expected | Your part | Claude's part, from the logs |
|---|---|---|---|---|---|
| DM1 | You | P1 gets a first visit, P2 stands within 40 tiles; the same with a second visit | Both hear the knocks | What each of you heard | |
| DM2 | Together | P2 without a stage sees the Mimic of P1's second visit | P2 gets stage 1, panic, stress and M.A.D. | P2's icons and screen | Stages, panic and stress of both |
| DM3 | Together | P2 without a stage or at stage 0 sees P1's Mimic at stage 2, as a copy and in its true form | P2 gets stage 1 | P2's icon | Both stages |
| DM4 | Together | P2 sees a taken body; then at stage 1 or 2, and with Fought off Death, sees P1's Mimic | Nothing changes for P2 | P2's icons | P2's stage before and after |
| DM5 | Together | Both at stage 1 by the same mirror at night, one steps in front of it, then the other | Each gets stage 2 only by stepping in front of it | Say who stepped when | Time and stage of each |
| DM6 | Together | Both at stage 2, stand together; then kill one Mimic | Two Mimics, each only after its own victim; the other one stays | Does each copy the right player | Victim, distance and health of each |
| DM7 | Together | P2 shoots P1's Mimic, then a taken body | Only its victim can hurt a Mimic; anyone can kill a taken body | Shoot | Damage by player |
| DM8 | You | P2 watches P1's Mimic copy, change, climb, leap and struggle with P1 | P2 sees the same as P1: right clothes, right poses, no jumps | P2's screen | |

- Result: closed 2026-12-31 without being played, replaced by "Dedicated 1" further down, which takes its steps from here.
