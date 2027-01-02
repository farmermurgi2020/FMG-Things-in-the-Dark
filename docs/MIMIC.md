# Entity 002: The Mimic (design and build plan)

Written 2026-12-26 (RM-22). On the Workshop from v0.6.0. Lines marked **Claude** are suggestions or findings, not owner decisions.
Inspired by the Alternates of The Mandela Catalogue; called **The Mimic**. No suicide theme: it works through panic, stress
and lost sleep.

## 1. In short
A Mimic picks one player as its victim and haunts them in three stages. Each stage has a trigger the player can learn to
avoid. Avoid it for 2 in-game days and the haunting drops back a stage, then ends. Fall for it and the last stage is a
fight with a copy of yourself.

| Stage | Icon text | How you get it | How you move on | Left alone for 2 days |
|---|---|---|---|---|
| 0 | "I feel like I am being watched" | Open the door or window it knocks on | Open the door it knocks on, a later night | Free, the Mimic leaves |
| 1 | "What was that!?" | Opening that second door, or seeing anybody's Mimic | Come into a mirror's view | Back to stage 0 |
| 2 | "Am I going MAD?!?, is that me?" | A mirror sees you | Survive or kill the copy | Back to stage 1 |

Days count only while the victim is online. Everybody sees the Mimic; only its victim can hurt or kill it (owner, 2026-12-27).

## 2. The haunting

### Picking a victim
- Sandbox: Mimic on / off, and how many Mimics can target one player, **1 to 10**. No 0: that is what the switch is for.
- A chance each night for every player who is inside a building (owner, 2026-12-27): sandbox **MimicNightChance** (0-100%, default 10), from
  day **MimicStartDay** on (default 3). Night is 22:00 to 04:00; at stage 0 it comes every night, whatever the chance. Players who count as for
  the Angel. The whole map, or only inside **Mimic Haunt Zones** once there is one (below). After stage 2 no new one for 7 days (a setting, comes with stage 2).
- **Claude**: with several Mimics each has its own stage and timer. One icon per stage, with a number for how many. Default 1.
- Only one fights at a time (owner, 2026-12-26). The others keep moving around about **30 tiles** away until it is their turn.
  **Claude**: they neither copy nor shoot while waiting, and slip out of sight when looked at.

### Zones (RM-31, v0.5.75, Zone Manager; `...ProbeZones.lua`, shared and server)
- **Mimic Haunt Zone**: the first visit comes only to a player inside one (owner, 2026-12-31); everything after it goes on anywhere. No such zone: the whole map
  (**Claude**). Each zone has its own chance per night, instead of the sandbox setting (owner). "Mimics: first day" still counts. The night's chance is taken once the player is in a building in the zone; leaving before the knock, it waits there until 04:00.
- **Mimic Spawn Zone**: upstairs in buildings (balconies and roofs, which the map calls rooms named "emptyoutside", don't count since v0.5.77), never like normal zombies: at a restart, one per restart with the zone's chance (50%), up to the maximum for the whole
  zone (3); extra ones go. It is a line in the saved data until somebody is within 34 tiles, then a body, never in front of somebody's eyes. Only from 22:00 to
  04:00: by day it is a line again (owner, 2027-01-01, v0.7.0).
  - "Allow mimics to become copies" off: whoever sees it gets stage 1, panic and stress, it laughs and runs, as at the second visit.
  - On: within 40 tiles, floors ignored, it is a copy of the nearest player, at stage 2 from that moment.
  - While it stands and waits, here and behind the door of the second visit, its floor is the one the server put it on (`lurk.z`, v0.5.76, test HZS3); the log says why it isn't noticed.
  - Passed over: stage 2, "Fought off Death", in a vehicle, god mode and so on. Met once it no longer counts, so a restart can add another.
  - A map reset leaves the waiting ones: they are not on the map.

### Knocking (stages 0 and 1)
- Always **3 slow knocks**, and the door shakes 3 times with them. That is the tell: nothing else knocks like this.
- Both visits: only at an outside door **without** a window, or a garage door; never a window or a glass door (owner, 2026-12-27).
- First encounter (gives stage 0): the knocks, then its laugh, deeper and half as loud; no whisper (owner, 2026-12-27).
  Opening it: sound effect, the player coughs and panics, icon appears. No Mimic to be seen: a shadow and a trail of smoke run away from the player,
  up to 30 tiles or into a corner, and fade away there over 5 seconds (owner, 2026-12-28, v0.5.40; was 8 tiles). The puffs are 40% solid as a whole. The Mimic leaves until the next night.
- Second encounter (gives stage 1): the next night or later, always the side the player is not on. Noticed by **any** player with the door still
  shut, it laughs and runs all the same (owner, 2026-12-27). **Claude**: that counts as stage 1 too.
- **It counts whoever opens it** (owner, 2026-12-27), broken in or smashed too. Not opened: nothing happens, it may try another night.
- **Claude** (v0.5.32): the 3 knocks come three times, 20 seconds apart; opening counts until 70 seconds after the first. It takes the
  nearest such door within 20 tiles; a house with only glass doors gets no visits (v0.5.34). Houses built by players count.
- Everybody within 40 tiles hears the knocks and the laugh with them, on both visits (owner, 2026-12-27, batch 24; was only the victim). Only the victim is woken by them.
- Whoever sees it on the second visit, door shut or open, gets panic, stress, and M.A.D. within 10 tiles (owner, 2026-12-27; M.A.D. for the
  others by Claude), and gets stage 1 (owner, 2026-12-28).
- **Whoever sees somebody's Mimic**, copy or true form, whenever it is, gets stage 1, from no stage or from stage 0. Stages 1 and 2 stay as they are. A taken body,
  seen or killed, does nothing (owner, 2026-12-28).
- **"Fought off Death" protects**: while a player has it (5 in-game days after killing their Mimic) no visit, no mirror and no Mimic they see can start or
  raise a stage. Nothing else protects them (owner, 2026-12-28; replaces the 7 days of rest). **Claude**: a taken body still attacks them, as it hunts anybody.
- **Down one stage after 2 in-game days** without the next step, at every stage, counted from the moment the stage begins (owner, 2026-12-28).
- Sleep (when enabled on the server): knocks wake the victim and tiredness builds up. With sleep off that part is skipped.

### Stage 1
- On opening, the Mimic stands there in its **true form**, half hidden in the dark. When the victim sees it, it locks eyes,
  laughs, and runs, dodging every attack.
- **Claude** (v0.5.32): a player who doesn't look within 4 seconds gets the laugh all the same, and it runs. It laughs the whole laugh (4.3 s) before it
  runs. It is silent until then, can't be hurt by anything, and its flight is no win (no reward).
- The victim is fully panicked and stressed at once; both then fade at the normal pace.
- While it is after the victim the screen is M.A.D. too, stronger the closer it is, only within **10 tiles** (15% at 10, 100% at 2), until it is killed or
  driven off; the same at stage 1, once it is seen or the door is open. Shooting at it has nothing to do with it (owner, 2026-12-27; v0.5.34).
- Panic is full the moment M.A.D. starts and can only fall once it is over (owner, 2026-12-27; v0.5.35). At the first visit there is no Mimic: full
  panic at the opened door, falling normally from then on. **Claude**: characters who feel no panic (Desensitized) still don't.

### Stage 2
- The mirrors begin at 22:00 of the night **after** the second visit, never the same night (owner, 2026-12-28). They wail and see from 22:00 to
  04:00 only, the hours of the visits; by day they are quiet (owner, 2026-12-28). The 2 days without a step count from the start of the stage.
- While in stage 1, the victim hears spirits wailing from every mirror near them, in any house, the nearest four at once. Coming into a mirror's view (the Angel's area: 1 tile to each side at
  1-2 tiles, 2 at 3-4, 3 at 5) gives stage 2, to that player alone: others at stage 1 nearby set off their own (owner, 2026-12-28).
- Panic and stress stay at full until the stage ends.
- The Mimic comes for the victim at a sprint, looking exactly like them: clothes, hair, gear, weapon in hand.
- It starts 100 tiles away. **Claude**: the game loads only about 48 tiles round a player, so it travels unseen on the server
  (as the Angel does) at 6 tiles a second and gets a body 36 tiles away, outdoors and where nobody looks if there is such a spot.
- The victim gets into a vehicle (owner, 2026-12-28, v0.5.45; replaces following the car). It never goes after the vehicle.
  - Within 10 tiles: it takes its true form on the spot, or keeps it, laughs twice, then only watches with its idle sound. The victim looks
    away: it runs off as smoke and shadow, as at the end of the 2 days, and a laugh it was at is heard to its end where it stood. Out within the minute: it runs up and leaps, or, if it had
    gone, a copy comes running from 40 tiles behind the victim, out of their sight. Watched for the whole minute it leaves as smoke.
  - Farther than 10 tiles: it runs away without a laugh and is gone 40 tiles from everybody.
  - After either, the next one sets out from 100 tiles after a random time out of the vehicle, 1 to 3 real minutes (owner, 2026-12-28, v0.5.46; two
    sandbox boxes, MimicWaitMin / MimicWaitMax; was always 5), only from 22:00 to 04:00; getting back in starts it again with a new time.
- **At 04:00** one that is out runs off, in the middle of a fight too, and is gone 40 tiles from everybody; by day none sets out or is on its way, the next one comes at
  22:00 with the same wounds and kicks (owner, 2027-01-01, v0.7.0: `P.dawn`). **Claude**: a leap, fence or stairs are finished first; a victim it holds for good is taken;
  its victim's game silent for a minute: gone in smoke. Taken bodies and Mimics from the test menu stay by day; so do the panic and stress of stage 2.
  - Nothing hurts it while its victim sits in a vehicle, and no vehicle can hit it, whoever drives.
  - **Claude**: wounds and kicks are kept; a minute in the vehicle while it is still on its way counts too; god mode: it only waits.
- No way to its victim for 10 seconds and nobody sees it: it comes from another side (v0.5.45). The log says where it stood and what was round it.
- On another floor it takes the stairs, in its true form too, cellars included (v0.5.46), running at 4.9 tiles a second on the steps.
- **Claude** (v0.5.40): the wailing is heard through walls, only by the victim. The mirror sees you whichever way you look.
- The wailing (option B, a wailing crowd) begins 10 tiles from the mirror and is at its loudest within 1 tile (owner, 2026-12-28, v0.5.41).
- The moment the mirror has you (owner, 2026-12-28): the Weeping Angel's Lost Soul and, at the same moment and about as loud, the
  Mimic's laugh, once each; then its idle sound, quieter, for 60 seconds, fading out over 10. The wailing goes on until then and is gone 15 seconds
  later (Workbench pick "Lost Soul B", v0.5.42). Only the victim hears any of it.
- **Claude**: left behind (44 tiles) it comes after you again, with the health and the kicks it had. No way to you for 20 seconds with nobody
  looking: it comes from another side.
- Over once it is killed, driven off for good, or has killed you. If you die of something else
  the stage stays and it sets out for your next character. 2 in-game days without it getting its hands on you: back to stage 1; it bursts into the smoke of the first visit, which races away (owner, 2026-12-28, v0.5.44).
- **Every player at stage 2 has a Mimic of their own**, any number at the same time (owner, 2026-12-28, v0.5.43). Each starts 100 tiles from its own victim and only ever goes for them.
- **Not built yet**: "Mimics per player 1 to 10".

## 3. The confrontation

### Seen: it copies you
- The moment the victim sees it, on the same floor, it stops and copies everything they do, like a mirror: walking, turning,
  crouching, aiming, swinging, shooting.
- Eating, crafting, reading, reloading and so on: it plays the same animation with the same item in its hand (owner, 2026-12-26; was empty-handed). A weapon mod's own reload shows as the closest vanilla one; Guns of Marz' own are played while it stands (v0.5.30).
- Fences, low and tall: it goes over them the way a player does, never with the zombie's lunge (owner, 2026-12-26).
- Its shots hurt. They come **MimicDelay** after the victim's (sandbox, 0 to 3 seconds, default 0.5). Walls and cover stop them.
- A headshot on it while it copies kills both.
- The Mimic never heals. The victim heals the normal vanilla way, and that is their edge (owner, 2026-12-26); MimicDelay is
  there to tune the balance.

- Explosives (owner, 2026-12-28, v0.5.44): it throws back what the victim throws (molotovs, pipe bombs and so on), after its shot delay, real, with
  fire and damage. **Claude**: a bomb with a timer or sensor lies on the ground until it goes off, so it could be picked up.
- Aiming on the move its arms stay still, and a flashlight stays in its own hand, beside a handgun too (owner, 2026-12-29, v0.5.57). **Claude**: only while aiming.
- Whatever it holds lies in its hand as in the game's own animation, also while it walks, shoots or eats (owner, 2026-12-29, v0.5.58).
- The arm with a flashlight is held as the player's, aiming or not; what it eats or drinks while aiming has legs for four ways (owner, 2026-12-29, v0.5.59).
- It crouches while it eats, drinks, smokes, reloads or bandages when the victim does (owner, 2026-12-30, v0.5.65), leaning forward as they do, and runs crouched too (v0.5.66). Crouched, it steps in time with them and stops when they do (`P.beatOf`, v0.5.70); the back moving for the action leaves its legs alone (v0.5.71).
- In the struggle the victim's own voice is heard, two of the game's pain sounds in turn (owner, 2026-12-29, v0.5.57).
- It has the victim's voice too (owner, 2026-12-27): swing grunts, shouts and whispers with the hand to the mouth, same voice and pitch, over its own quiet undertone.
  The taken body doesn't: that one makes the Mimic's sounds.
- God mode, invisible or ghost mode: it follows and copies but never changes or leaps (owner, 2026-12-27).
- While it is within 20 tiles of its victim, zombies come up to 10 tiles of them and of the Mimic and no closer, and wait there facing the victim (owner, 2026-12-27). Sandbox switch, on by default.

### Not seen: it comes
- Seen over a fence or through a window counts as seen, by the game's own sight (v0.5.34).
- On another floor it comes by the stairs, step by step, 3.6 tiles a second (owner, 2026-12-27; v0.5.35). **Claude**: while the player is on the
  stairs it waits at the end of them; with no stairs within 25 tiles it waits.
- Breaking its way through (owner, 2026-12-28, v0.5.47): furniture, walls players built and windows, when that is the shortest way. In its true form right
  arm, left arm, both arms, and round again; 125 a blow; furniture has 500 like a normal door,
  built walls their own health, a window goes at one blow and it jumps through. **Claude**: a way round of up to about 20 tiles comes first, as with locked
  doors; contents fall to the ground; never house walls, trees, generators, gravestones and statues of the Angels; running away it breaks nothing.
- The copy never breaks anything itself (owner, 2026-12-28, v0.5.47): in front of a locked door, boards, a window, furniture or a built wall it takes its
  true form, breaks it, goes down on its knees and is the copy again, then goes on after its victim. **Claude**: the victim within reach
  meanwhile: it leaps; just breaking things doesn't restart the 2 days; in god mode, where it never changes, it breaks them as the copy.
- You on a roof or a floor it can't walk to (owner, 2026-12-28, v0.5.48): it looks at everything you can walk to up there and takes, in this order,
  the stairs, a ladder (the copy only, with the game's own ladder animations) or the wall: flat, with a low fence or with a tall one on the edge, of
  any height (1.8 to 6.8 seconds for 1 to 4 floors, then a little over a second a floor; v0.5.50). The copy takes its true form at the foot of a bare wall and is the copy again on the roof. The same way down, and
  from roof to roof. When it runs away from a roof it takes the wall too.
- Up to you by the shortest way (owner, 2026-12-29, test BR3, v0.5.51): when up a wall and in through a window on your floor is shorter than the stairs, it does that. It hangs on the top
  of the frame, swings back and smashes in with both legs; boards it kicks off first, 350 a kick. The true form always, the copy when you don't see it (it changes at the foot of
  the wall). **Claude**: counted in tiles, doors it has to break included; a wall counts 6 tiles more for the copy; not through a window with something high right behind it.
- Something low behind that window (owner, 2026-12-29, v0.5.56; crates, counters, tables, beds: tops of 14 to 46, a floor is 96): it smashes the glass with one hand, drags itself in and crawls over it on all fours, tile
  after tile, up to 10 in a row, lands on all fours behind the last and stands up: its victim within 2.2 tiles in its true form, else as the copy. Fridges, wardrobes and two stacked crates stay in its way. **Not on the ground floor yet**: the moves begin hanging on the wall.
- Nothing to climb from right under the window (owner, 2026-12-29, batch 35, v0.5.52): it goes up the wall beside it and leaps across, sideways or slanting
  up, 2 tiles at a time, then climbs on and goes in as usual. **Claude**: 5 leaps at most, also onto a wall up to 3 tiles nearer or farther back; one tile left
  over it climbs sideways; if only the lowest floor is open there it jumps up past it. Only when that can be shorter than its other ways; not on the way down.
- Before it goes up it stands a few seconds, as if thinking (owner, 2026-12-29: keep it): it is looking for its way, about 6 seconds measured. It has no shadow on the wall (v0.5.54).
- To watch that from outside (owner, 2026-12-29, v0.5.53): debug mode, right-click > Debug > Mimic test > "Run to a point"; mark a square on any floor, its true form goes there as it would to you.
- **Claude**: its true form has no ladder moves and climbs the wall beside it;
  climbing down is the approved climb played backwards; it doesn't climb where a door is on the edge of the roof or a floor sticks out over the wall.
- Nothing open leads to the player (owner, 2026-12-28, v0.5.49; a roof, a room shut off by a locked door, boards, furniture or built walls): the copy
  waits as long as they see it, and copies all they do from there, shots too (owner, 2026-12-29, v0.5.51; it only stood and looked until then). They look away (0.3 seconds, or something hides it): it runs up to the door, window or furniture as the copy, takes its true form there (v0.5.56; until then on the spot) and
  breaks its way to them; looked at again on the way there it stops and copies; if only a wall leads to them it runs to the foot of it first, outside, and changes there (owner, 2026-12-29, v0.5.50). It climbs up, and stays in it when they look back. Once an open way leads to them it is the copy again; within reach it
  leaps. Nothing it could break or climb: it stays a copy. Watched from another floor it copies too, open stairs or a ladder or not (owner, 2026-12-29, test HFL1, v0.5.57). **Claude**: on the victim's own floor unlocked doors and low fences count as open; a player in the middle of a roof doesn't see the ground, so that counts as looking away; at its edge or at an upstairs window they do (`P.viewAcross`, v0.5.56).
- Walls and corners (owner's tests BD1, CA5; v0.5.46): a low panel in front of a house wall is a wall, only a low wall or fence on its own is jumped.
  It goes slantwise only with both squares beside it free. If it ends up in furniture all the same, it steps back out to where it stood last, never through a wall.
- Doors (owner, 2026-12-27; v0.5.37): it opens unlocked ones; a locked one it strikes once a second for 125, so a normal door (500) holds about 4
  seconds, a sturdy one (800) about 7. The taken body is about the same (1.1 seconds). **Claude**: it goes round a locked door when an open way is close.
- Boards (v0.5.44): 350 a blow, then the board side is gone; beating on a door no longer counts as "no way". In its true form (owner, 2026-12-28)
  it breaks a door with its head and boards with both arms: it steps back 0.7 tiles first, so the claws just reach the wood, then goes up to the door
  again. **Claude**: no room behind it: its head at the boards too. Left swipe, right swipe and both arms are made for any fight; not used for one yet.
  The head bang (owner, 2026-12-28, test BD2; code in v0.5.46): hands on the frame, one bang a second without letting go, and off it only when
  the door is gone or it knows another way (HeadDoor 1 On, 2 Bang, 3 Off; approved 2026-12-28).
- Look away and it sprints at the victim again, until it reaches them or they look back. Then it copies again. (Owner again, 2026-12-27: back turned = it
  sprints, so nobody shakes it off by walking away.) v0.5.32: 6 tiles a second, over fences and through doors; it counts as unseen with your back to
  it, a wall between you, or more than 22 tiles away, after 0.3 seconds.

### Damage
- Only the victim can hurt it directly, and only within **10 tiles** (sandbox), on whatever floor either of them is (owner, 2026-12-29, test WA1).
- The copy's shot hurts the victim on another floor too, within the same 10 tiles. **Claude**: with a clear view between them, so never through a floor or wall.
- On the same floor its shot also hurts from farther than that, though the victim can't hurt it from there (owner, 2026-12-29, test HDF2).
- Fire and other surroundings hurt it no matter who caused them, also only within 10 tiles of the victim.
- It has much more health than a zombie (sandbox MimicHealth).
- Melee is no way out: at melee range it leaps on you.

### Caught: the choke
- If it reaches the victim, or they come within melee range, it turns into its true form, leaps, knocks them down and sits on
  them, choking.
- Minigame: tap the shown keys fast (Space, left click, right click). **Claude**: controller buttons too.
- Difficulty (owner, 2026-12-27; numbers by Claude, wider apart from v0.5.36, test ST2): the ring runs down by 14 points a second x setting (Easy 0.6,
  Normal 1, Hard 1.6 (harder again from v0.5.37, owner); sandbox MimicStruggle, default Easy) x attempt (0.7, 1, 1.35). A right key fills 8 points x setting (1.2, 1, 0.9) x attempt
  (1.25, 1, 0.87), and 6% more or less for each Strength level above or below 5. Normal, second attempt, Strength 5 is what it was before: 1.8 keys a
  second to hold it. The owner taps 3.3 to 4 a second. Below Strength 5 each level costs more
  with every struggle (6%, 8%, 14%): half of that on Easy, a quarter more on Hard. So at Strength 0 Easy can be won all three
  times, Normal twice (the third can't be won; owner, 2026-12-27), Hard once (v0.5.39).
- The Mimic strangles with both hands; the victim holds its hands and kicks (owner, 2026-12-26). A win is a kick that throws it off,
  one smooth movement.
- Succeed: a kick throws it up to **5 tiles** away (owner, 2026-12-27; was 3). It goes back down on its knees and changes back into the copy, and the fight goes on.
  After the **third** kick it turns and runs at full speed instead (owner, 2026-12-26).
- Fail: the weapon falls, the Mimic climbs in through the victim's mouth, and the victim dies.
- Each change of body happens inside thick dark smoke, so the moment itself never shows (owner, 2026-12-27).
- It jumps low fences and climbs tall ones like a player, but faster (owner, 2026-12-27; approved, in v0.5.24): 0.43 s over a low one, 1.17 s over a
  tall one. At a run it takes off 1.2 / 0.75 tiles before the fence; standing at it, it begins inside the move. A hit doesn't stop it halfway.
- While it flees it can still be killed within 10 tiles. It is gone only once it is **30 tiles** from every player and none of them can see it
  (owner, 2026-12-27), here and at stage 1. **Claude**: cornered for 15 seconds it goes as soon as nobody sees it; beyond 40 tiles counts as out of sight.

### How it ends
| Ending | Result |
|---|---|
| Killed as the copy | Bursts into smoke and leaves a **Mimic's dead body** that rots away like any other. It holds an exact copy of the victim's primary weapon, FMG-RNGesus gems included (owner, 2026-12-26) |
| Kicked off three times and it got away | Gone; stage 2 ends, no buff and no debuff (owner, 2026-12-27) |
| Killed while fleeing | Dead body in true form, with the copy of the victim's weapon too (owner, 2026-12-27) |
| Killed, either way | Stage 2 ends, panic and stress fade, and **"Fought off Death"**: all XP gains doubled for 5 in-game days, on top of other multipliers (settings: skills and FMG-RNGesus items separately, 1 to 16). Killing it also gives every item in hand or worn 75% of its level's XP (setting) |
| Both die from a matched headshot | Counts as killed by the Mimic |
| It kills the victim, in any way | The next character gets **"Fear of Reflections"** for 5 days: full panic in a mirror's view, bathroom cabinets included |

A matched headshot that kills both gives the next character Fear of Reflections too (owner, 2026-12-26).

### The body it took over (owner, 2026-12-26)
- Killed in the choke, the player's body lies still until **any player comes within 10 tiles**. Then it gets up and hunts the nearest player.
- It first takes the weapon it dropped (**Claude**: if someone took that one, any other weapon within 5 tiles) and uses it. With no weapon on the
  floor it shoves the player down and stomps, 1.8 s after the shove, while they lie there or are getting up (v0.5.63). It steps over them for it, so that its foot comes down on their hips, takes 10 of their health with each stomp, and steps back once they are up (v0.5.64). **Claude**: a gun works until it is empty, then it shoves and stomps too. It shoots standing still, from 9 tiles, and runs after you only past 12 (v0.5.69).
- Anyone can kill it, for good. That gives no reward and doesn't take Fear of Reflections away.
- It follows you into buildings (owner, 2026-12-27): opens doors that aren't locked or whose key it carries, breaks locked ones in (about 4
  blows), beats boards off, smashes windows and climbs through, goes over low and tall fences. **Claude**: another floor still stops it.
- It gives you a chance (owner, 2026-12-27): half a second in reach before it strikes, half a second after each blow it takes before it does
  anything, and half a second more between its own attacks.
- No zombie noises. It keeps everything the player carried, and all of it is on its body when it is killed (owner, 2026-12-27).
- It should speak ("I'm coming to get ya", "Here comes your doom") and laugh in the player's own kind of voice (owner, 2026-12-27; made with
  Chatterbox, samples on the Workbench). Until then it laughs the quiet knock laugh.
- **Claude, in the test version**: as tough as a normal zombie, runs at a player's running speed (4.9 tiles a second), goes round walls and furniture.

## 4. Look

### True form
- Baseline: the owner's reference drawing, `content/Image/Mimic.png` (git-ignored): tall and thin, dark red skinless body,
  tilted head, huge white eyes, torn grin, arms down to the knees, long fingers.
- It replaces the whole body. No costume a player or admin could take or wear.

### How the body is made (Claude, checked in the 42.23.0 code and in Cry of Fear Monsters, 3813406470)
- **Longer bones: yes.** Keep the game's bone names and give them the Mimic's lengths. Each animation clip carries bone positions as
  well as turns, so the arms bend in the right place. Cry of Fear Monsters does this for its monsters.
- Every clip must be made on the long skeleton. A normal zombie clip pulls the arms back to human length.
  So the Mimic needs its own version of **every** clip it can fall into, including hits, falls and death.
- **Swapping the body directly does not work on a living zombie.** `HumanVisual:setForceModel` exists, but
  `ModelManager.getBodyModel` only uses it for animals; zombies always get the male, female or skeleton body.
- What works: an invisible carrier item that hides the human body and draws ours. On screen the whole body is replaced. To keep it out
  of players' hands: hidden, weightless, never in loot, taken off the dead body's item list, and the server removes it from
  any player who has it.
- No loose physics: the carrier must be tagged `noragdoll`, and that mod's notes say the game never ragdolls in
  multiplayer. Falls and death are clips.
- Learn from that mod, copy none of its files.

- **Profiles** (owner, 2026-12-26): front, side and back pictures first, approved on the Workbench, then the 3D model over them. `tools/mimic_profiles.py` draws them.
- **Model** (owner, 2026-12-26, approved): 2.35 m, 14,147 triangles since the hands were rebuilt (v3, palms and knuckles were swapped), drawn like a sketch with an ink line round it.
  `tools/mimic_model.py` builds it (measurements in `mimic_shape.py`, skin by `mimic_paint.py` + `mimic_skin.py`),
  `mimic_export.py` writes `content/blender/mimic_mesh.json`, `make-mimic-probe-body.js` adds the skeleton and makes the
  clips, `mimic_preview.py` draws posed frames from the finished game files (`--poses`).
- **Jaw and fingers move** (owner's wish, 2026-12-26). The game ignores bones its own body doesn't have, so three it has and the
  Mimic doesn't need do the work: BackPack = jaw, DressBack / DressBack02 = middle of the left / right fingers, Prop2 / Prop1 = their tips. The four fingers of a
  hand move together, the thumb by itself. Every clip has to place these three bones itself in every frame.
- **Skin size**: the game shrinks clothing pictures to the player's Maximum Texture Size (256 by default). The client Lua loads
  the skin first with `Texture.getSharedTexture(path, 68)`, which keeps all 2048 pixels.

### The copy
- A zombie dressed as the victim: skin, hair, beard, clothing, blood and dirt, held items. Each player's game has to apply
  the look (Project A-Life does this for its people).
- It needs the player's movement clips registered for zombies. Same skeleton, so no new clips.
- Eating, crafting etc.: vanilla has 292 player action entries. Register the common ones first (loot, eat, drink, read,
  craft, bandage, reload, build); anything else shows the plain idle.

### Animations
After the model is final, approved by the owner in the live Blender.
- Mimic, new (10): creepy stand, laugh, dodge left, dodge right, fleeing run, leap wind-up, leap, landing on the victim, choke
  loop, thrown off. **Claude**: plus walk, hit, fall and death on the long skeleton.
- Player, new (2): pinned struggle, push-off.
- **Round 3 (2026-12-26), approved**: 35 Mimic clips and 30 player clips, played as 36 pairs for four cases
  (two-handed, small blunt, small blade, empty hands): landing, choke with the left / right / both hands, thrown off.
  Added: door knock (3 knocks, 0.9 s apart), laugh with the head thrown back.
- **Round 4 (2026-12-26, approved)**: get-up with the left hand planted beside the body, both feet on the floor, and
  the change from copy to true form at melee range (1.9 s): the copy jerks, doubles over and falls on its hands
  (0.7 s, the player's skeleton), the bodies are exchanged in that pose, the Mimic unfolds, roars and crouches for the leap (1.1 s).
- **The losing ending (round 5, 2026-12-26, approved)**: a short "lose" clip per hold (grip opens, weapon falls),
  then one ending for all (5.9 s): the Mimic pulls the player up by the head, tears the mouth open wider than a jaw goes, squeezes in
  head first, feet last; the player jerks, falls back and dies.
  **Claude**: for the game this needs a head with a mouth that opens, worn as a hidden item (vanilla's face can't move; its jaw hangs on
  the bone of the left hand's item). The game ignores bone sizes (batch 18), so since v0.5.24 a second body takes over
  after 1.5 s: the same Mimic, hung on 32 bones that turn against each other and make it thin (`tools/mimic_squeeze.js`; hidden item
  `FMGTitDMimicProbeThin`). In the frame they are exchanged both look the same in either clip.
  Camera: the game's own view stays flat ISO. A close-up from the side is possible as a full-screen picture with both bodies, flat too.

### What the owner changed about its look (for the Elder Mimic, RM-32)
The Elder Mimic will be built from the living shadow draft (`content/mimic_versions/living_shadow/`). Start it with all of this, so nothing
has to be asked twice.

| Version | Asked for | What was done |
|---|---|---|
| Draft round 1 | The bright red looks cartoonish the longer you see it | Skin darkened to blood red; two drafts: void round it, living shadow |
| Draft round 2 | Only eyes and teeth may shine | Own shader: just those two ignore the light. Small eyes picked |
| v0.5.27 | Shreds smaller and fewer, softer edges | 20% smaller and fewer |
| v0.5.27 | Pool on the ground larger | About a third larger, soft edge |
| v0.5.27 | Smoke, trail and body must match | One black torn look for all three, no grey |
| v0.5.27 | No bandages of the player on it | Bandages cleared with each change |
| v0.5.28 | Flames on the body 50% smoother, they look very sharp | Spikes replaced by 233 soft flame pictures that always face the camera and lie behind the body; edges measured 58% less sharp |
| v0.5.28 | The tall black flames beside it are nice but look out of place | Kept, with a sandbox switch "Black flames beside the Mimic" |
| v0.5.28 | Dead: flames go out, only the body stays; its shadow seamless, for a minute or two | Body without flames or pool; the shadow is drawn on the ground, 90 s, then fades over 15 s |
| v0.5.28 | Its steps slide behind a slower player | Steps follow its real speed, and it keeps the player's pace close behind |
| v0.5.54 | No shadow under it while it climbs, it looks out of place; flames stay | Pool and ground shadow shrink and fade in about 0.5 s as the climb starts, spread out again on landing |
| v0.7.1 | The tall flames beside it look stiff, as if they only rise from the ground, worst while it climbs: they must come off the Mimic | 15 flames born on its head, back, arms and legs, tips 0.17 s behind its movement, none over its face; on walls too |
| v0.7.1 | In Viewpoint no black flames on its skin, eyes and teeth don't shine | 489 flame pictures built into the body for that view only; eyes and teeth drawn over the picture (rejected, next line) |
| v0.7.1 | In Viewpoint the shine must be the 3D model itself, not laid over it; the flames on the skin must move as in the game's own view | Optional add-on for Viewpoint (ThingsintheDark-Addon): the eyes' and teeth's own points shine, skin flames and pool move. Without it: no shine, still flames |
| v0.7.1 | The tall flames move in one direction only: they must be like fire, chaotic in every direction, in curves | 16 flames from 4 simulated fires, each with its own place on the body, direction, turn and length, a new one every 0.9 to 2 s |
| v0.7.1 | The flames on its skin must move the same way as the tall ones | Each curls by itself, about one round in 1.3 s, also while it stands still; in Viewpoint with the add-on |
| v0.7.1 | Half as many flames on its skin, but larger; the large flames must come from one central point and be wide, not long and narrow out of the limbs | 122 on its skin (Viewpoint 239), each 1.4 times as large; one blaze of nine wide flames behind the body, from halfway between hips and head, up to about 1.6 tiles high, in the body's own shader |
| v0.7.1 | The large blaze is perfect; the flames on its skin are still too much, they must be as smooth as the blaze | 66 on its skin (Viewpoint 132), about 1.3 times as large again, the blaze's soft shape, 0.62 dark instead of 0.75; the blaze unchanged |
| v0.7.1 | In Viewpoint: three more layers of the large flame, each smaller and darker, same centre and movement, 0.1 s apart; a smooth pool; no purple triangles | With the add-on: four layers, 1 / 0.78 / 0.59 / 0.43 as large and 0.6 / 0.74 / 0.88 / 1 as dark, the innermost first; they and the pool darken what lies behind and under it, without grain. Game's own view unchanged |
| v0.7.1 | In Viewpoint: shine also after a while in the dark; fade when it dies; no thin body left in the picture at the end | Visible there as long as it is there; shine out after 0.75 s, large fire after 1.5 s; a body with nothing to see (`P.NONE`) for the last 2 seconds |
| v0.7.1 | In Viewpoint its belly and body must stay visible, the flames are perfect | The innermost flames darken its body by 20% at most, was 90% |
| v0.7.1 | In the game's own view the clear edge of the large flames hides the wall behind it: after the smoke one should just see the background | The clear dots lie just before the floor behind them (`behind()` in `mimic.frag`), so a faded wall is drawn over them; `LAYER=1 tools/sim/shade.sh` measures it |

### Sounds (owner, 2026-12-26)
Dark, distorted, low; only the true form makes them, plus the laugh with the knocks. CC0 recordings from freesound.org, options on the
Workbench (Approvals > Sounds). All picked and in the mod (v0.5.22): idle, run, laugh, knock laugh, leap, choke, kicked off (its bang 0.31 s in, on
the kick), losing, change, change back, hurt, death.

## 5. How it runs in multiplayer (Claude)
- A zombie near a player is run by that player's game, not by the server. So the server decides (stage, target, health, who may
  hurt it, endings) and sends orders; the game running the zombie carries them out.
- Copying is worked out on the **victim's** game, which knows their moves first, and is sent on to the others.
- The zombie's own mind is switched off (`setUseless`, which the game syncs). Look, clothes and "takes no damage" are not in
  that sync, so our own messages carry them.
- A player's game finds the Mimic by its online id. That is a 16-bit number: a busy server runs past 32767 into negative ids, which are real; only -1 means none (v0.6.3, RM-36).
- Weapon hits can be refused before they count. Fire goes another way (`ReduceHealthWhenBurning`), so it needs its own check.
- Stages, timers and buffs are saved on the server per player name, so logging off or dying does not reset them.
- Look (v0.5.26): its own shader through `m_Shader` in the clothing file. Nearly white parts of the skin ignore the light. A second black skin v0.5.27: larger, softer pool, smaller shreds, trail and change smoke from the same torn black pictures (`tools/mimic_void.py`).
  outside the body, seen from the inside only, gives the shreds; a flat square under its hips is the pool. The game gives body shaders
  no clock. For the flames on its skin the clips carry one (v0.7.1): the skirt's bone, which holds nothing, turns evenly in every clip (`clockBone`
  in `mimic_rig.js`, read in `mimic.vert`, checked by `tools/sim/pool.js`). The pool uses the bones' places: it moves only while the Mimic does.
- Project Viewpoint (v0.6.2, RM-35) draws bodies with its own shader, leaves `isoToScreenX` as it is and doesn't show ground pictures. So: the pool is also painted into a corner
  of the skin (`tools/mimic_pool_skin.py`), and smoke, shreds and trail are placed with its camera (`FMGThingsInTheDarkView3D.lua`, `T.View3D`). New effects: use `T.View3D.spot`, never `isoToScreenX`.
  Since v0.7.1 (RM-39) the flames on its skin are in the body twice: u 6 and up for our shader, u 2 to 3 for Viewpoint (ours leaves those out), painted into the skin. The large blaze (u 14 and up; in
  Viewpoint the add-on makes it, nothing on the body) hangs on the second skirt bone (`fireBone` in `mimic_rig.js`), and burns only with the white spot on the skin: `FMGTitDMimicProbeCalm` is the
  skin without (sandbox). Only Viewpoint without the add-on still gets flames drawn by Lua. What must follow the body there takes its place from `FMGThingsInTheDarkMimicProbeFace.lua`, a table of every clip, and the clips that play now (`FMGThingsInTheDarkMimicProbeLimbs.lua`).
  With our Viewpoint add-on (`../ThingsintheDark-Addon`, `java/look`) it wears `P.LIVE` / `P.LIVE_THIN` instead (`P.liveLook`): the same body in a skin whose colours tell that shader what each point is
  (`FMGTitDMimicProbeLive.png`: what shines = white with +6 red, -6 green; flames = red + blue 200, red = across, green = up). `P.shownBodies` says where it and its head are and how visible it is.
  The large fire and the pool there are `dark.glsl` and `layers.glsl`: for every solid point Viewpoint draws they work out whether it lies behind the fire or in the pool, and darken it; `Fire.java` draws the fire where only sky is behind it.
  Change the skin's numbers and `mimic.glsl` together. The game's own view looks the same with either skin. Preview: the add-on's CLAUDE.md.
  **After any change of a clip run `node tools/make-mimic-probe-face.js`**; `ship.sh` stops when it is out of date.
- M.A.D. vision: vanilla headgear narrows the view through `VisionModifier`, so an invisible worn item may do the same. It multiplies
  with Eagle Eyed and other traits instead of overriding them.

## 6. Risk test (RM-24), before any art
In the local copy of this mod with ugly stand-ins (owner, 2026-12-26; not FMGProbe). Hosted game first. All test code sits in
files named `FMGThingsInTheDarkMimicProbe*.lua`; they stay and ship since v0.6.0 (owner, 2026-12-31). Part 1: MP1-MP5, part 2: MP6-MP15.

| ID | Question | Pass when | If it fails |
|---|---|---|---|
| MP1 | Can a zombie look exactly like me? | Clothes, hair, skin and held gun match; no growl, no bite | Copy clothes and hair only |
| MP2 | Does it copy walking, turning, crouching, aiming? | Follows with no visible jumping | Copy facing and stance only |
| MP3 | Can it copy my shots and hurt me? | Fires after the set delay; a wall stops it | Damage without a visible shot |
| MP4 | Can damage be limited to the victim within 10 tiles? | No damage at 11 tiles, damage at 9 | Keep health on the server |
| MP5 | Same for fire? | Burning at 11 tiles costs no health | Put the fire out when out of range |
| MP6 | Does a long-armed body work? | Rough grey body stands, walks, runs with arms bending right | Human proportions |
| MP7 | Can it change from the copy to the true form in place? | No flash of a naked zombie | Hide the change in smoke |
| MP8 | Do eating, reading, crafting, bandaging show on it? | The same animation, the same item in hand | Plain idle |
| MP9 | Can it pin me on the ground? | Both line up, keys register, I can get up after | A grab standing up |
| MP10 | Does M.A.D. shorten vision and spoil aim? | Clear difference with it on and off, gone after | Lower aim only |
| MP11 | Can a player get hold of the body item? | Not by loot, body, or inventory | Remove it at death |
| MP12 | Can a closed door shake 3 times with a knock? | Seen and heard, door not damaged | Sound only |
| MP13 | Does double XP work and stack? | Exactly 2x, shown in the skill tab and over the head, also on FMG-RNGesus items | Fixed XP bonus |
| MP14 | Mimic body with a copy of my weapon? | Right body, right weapon with its FMG-RNGesus gems, one only | Weapon drops on the floor |
| MP15 | What if its area unloads or the game restarts? | No plain zombie or second copy left | Remove it before unloading |

Two-player checks: MP1-MP3, MP6, MP7 and MP9 seen from the second player's screen, and MP4 with the second player shooting.

**MP1-MP4, MP6 and MP9 decide the design.** The others have an acceptable way round.

## 7. Build steps
| Step | Work item | What | Needs |
|---|---|---|---|
| 1 | RM-24 | Risk test (section 6) | – |
| 2 | RM-25 | Stages 0 and 1: victims, timers, knocks, icons, M.A.D., sandbox | RM-24 |
| 3 | RM-26 | Stage 2: mirrors, the copy, sprint / copy, shootout, damage rules | RM-24 |
| 4 | RM-27 | True form model and animations | RM-24 (MP6), owner approval in Blender |
| 5 | RM-28 | The choke: leap, pin, key tapping, escape | RM-26, RM-27 |
| 6 | RM-29 | Endings: Fought off Death, Fear of Reflections, dead body and weapon; sounds, smoke, data sheet | RM-26 |

Reused: the Angel's mirror area, unseen travel, who counts, fear code and pretend-map checks; the buff column from FMG-RNGesus.

## 8. Rights
The owner accepts the risk (2026-12-26): similar fan mods are on the Workshop. The owner says the drawing is public. **Claude**: public
does not always mean free to use, so our model takes the idea, not a trace, and the artist gets credit if we find the name. No sounds
or clips from the show.
