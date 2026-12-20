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
| WA32 | Go upstairs in a building (also try one with a basement flight under the upstairs flight), stand still, back to the stairs | When it reaches the foot of the stairs it is at the top landing at once (no climbing step by step); going down works the same way. Log: "took the stairs up / down to …" |
| WA33 | With an Angel out, run 60+ tiles away (or quit to the menu and load again), then come back | It stands as a statue where it was when you left; once you are near and look away, it moves on. No extra plain zombie where it stood |
| WA34 | With an Angel out, stand still with your back to it (Keen Hearing helps if you have it) | It keeps coming right up behind you and grabs you. It freezes only when you turn to face it |
| WA35 | Turn around fast, several times, while it closes in | You only ever see the statue, closer each time; never a zombie, even for a moment. No zombie groans or footsteps from it |
| WA36 | With your back to it, watch the statue at the edge of the screen while it hunts you | The statue never moves while it's on screen. Turn to face it: it is now closer, menacing once within 5 tiles of you |
| WA37 | Separate an Angel and look back at home right after | Only one statue: the gravestone at home is gone (no copy left behind). If an old copy is still standing from 0.1.4, it is removed when the Angel separates |
| WA38 | Let it grab you | Glitch and static, then you land somewhere else on the map, prone. No errors in the console (0.1.4 printed a "pickSpot" error every tick) |
| WA40 | Put a mirror right next to a separated statue (any side, even behind it), look away | It doesn't move |
| WA41 | Put the mirror on the other side of a wall from the Angel, in its path | It isn't trapped (it can't see the mirror) |
| WA39 | Let it grab you a few times | No zombie stands within 2 tiles of you when you land. Log: "removed … zombie(s) within 2 tiles of the landing" (only when there were some) |

- Progress (owner, 2026-12-19, single player): WA1, WA2, WA4, WA6–WA9, WA11–WA13, WA15–WA17, WA24–WA26, WA28–WA30, WA33–WA38 pass; WA18, WA20 and WA32 failed and were changed for the next build (mirror names, hooks kept on reload, stairs); tests that need two players are still open
  Notes: WA15 zombies near the landing should go (now WA39). WA17 it waits the 30 s again after a grab, as wanted. WA18 no standing mirror found. WA20 the sledgehammer still destroyed a whole gravestone. WA19 passed under the 4-mirror rule; rewritten for one mirror (v0.2.0), so it is open again. WA32 stuck at stacked stairs.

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
