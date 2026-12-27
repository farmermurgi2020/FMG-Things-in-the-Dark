# Roadmap: FMG Things in the Dark
Stage: alpha
Current version: 0.5.8

## In progress
- [ ] RM-2 Entity framework: registry, spawn-point finder, wake/sleep swap, brain runner (feature) – batch 1 code v0.2.9 (round 6 fixes), testing
- [ ] RM-3 Weeping Angel: wake on sight, freeze while seen, hunt closest player (feature) – batch 1 code v0.2.9 (round 6 fixes), testing
- [ ] RM-4 Weeping Angel: grab, random dry teleport, hunger/thirst, arrival protection (feature) – batch 1 code v0.2.9 (round 6 fixes), testing
- [ ] RM-5 Weeping Angel: mirror trap, one mirror (feature) – batch 1 code v0.2.9 (round 6 fixes), testing
- [ ] RM-6 Weeping Angel: statue can't be destroyed; moved statue wakes at its new spot (feature) – batch 1 rules; own tiles in batch 2
- [ ] RM-7 Angel sound cues and grab screen: scream, 5-tile cues, sinister chord, glitch-to-static (feature) – batch 1 code v0.2.9 (round 6 fixes), testing
- [ ] RM-11 Angel grab screen: black-and-white TV glitch and jitter, semi-transparent, with the owner's Weeping Angel GIF playing behind it (feature) – code v0.3.0 (17 frames as greyscale PNGs, 4 poses about 1 s each), batch 3 GS1-GS3, testing
- [ ] RM-12 Weeping Angel: logging off or restarting doesn't shake it; it returns to its pedestal only after waiting alone 1 in-game day (sandbox ReturnDays, 1-7) (feature) – code v0.3.1 (0.3.0 still sent it home on load), batch 3 WR1-WR6, testing
- [ ] RM-10 Things In The Dark Zone Manager: admin map tool to draw named zones with a purpose; first purpose "Angel Drop off Zone" (feature) – code v0.2.1, ZM1-ZM7 pass, testing
- [ ] RM-8 Weeping Angel art: statue, menacing statue and empty pedestal models, tiles (feature) – BUILD-PLAN §2; batch A tile probe passed v0.4.2 (own tile sheet 8 wide, tiledef 8143, own model scripts; batch 5 closed 2026-12-20); plan changed 2026-12-20: iso tiles are 2D sprites designed from the vanilla gravestone sprites, 3D models kept for a Project Viewpoint pack; sprites approved 2026-12-21 (calm, reach, 4 menacing poses, pedestal; 28 tiles); v0.5.0 puts them in the sheet with the look-by-distance code (TEST-PLAN batch 6, TS1-TS11 pass 2026-12-25 hosted); next: the Viewpoint pack, on hold until sour_kisel gives permission
- [ ] RM-13 Trapped or waiting statues vanish after a player leaves and comes back (bug) – found 2026-12-25 on v0.5.0; code v0.5.1, batch 7 LR1-LR6 pass (hosted)
- [ ] RM-14 Several Angels stand on the same tile; each should take its own path, and only the closest one chasing a player is heard (bug) – found 2026-12-25 on v0.5.0; code v0.5.1, batch 7 MA1-MA7 pass (hosted); two-player check parked
- [ ] RM-15 Big lag spike when an Angel is first seen or wakes: measure first, then fix (bug) – found 2026-12-25 on v0.5.0; measured in v0.5.1 (batch 7): sound at most 9 ms; server stalls up to 1.1 s, mostly map areas loading; our route searches up to 356 ms when they cannot reach the player (86 of 89 such searches took 50 ms or more); searches spread over ticks in v0.5.2, batch 8 LG2, LG3, testing. The map-loading stalls are the game's own
- [ ] RM-16 Mirrors trap only from in front: within 1 tile beside the mirror, wider the farther away, up to 5 tiles (owner drawing, 2026-12-25) (feature) – code v0.5.2, batch 8 MR1-MR4 pass, MR5 seen in the log
- [ ] RM-17 Two menacing Angels facing each other within 5 tiles trap each other (owner, 2026-12-25) (feature) – code v0.5.3 (1 tile to the side allowed), v0.5.5 (reach poses too); batch 8 AP1-AP3, AP8, AP9 pass at 1 tile apart, AP6, AP7, AP10-AP12 pass; AP5 fail (held pairs went home after 1 day with nobody around), fixed in v0.5.6 for mirrors too; AP13 pass; v0.5.7 starts the hold time when the setting changes from never to a number of days, batch 10 AP15 pass (hosted); dedicated server open
- [ ] RM-18 Hosted: after a grab no Angel ever hunts that player again, and the Zone Manager list stays empty until a change (bug) – found 2026-12-25 on v0.5.3; the game sends messages without data as nothing and the server threw them away; code v0.5.4, batch 8 GB1-GB3 pass (hosted)
- [ ] RM-19 Mirror checks cost the server up to 0.69 s with eight Angels out (bug) – came in with v0.5.2; code v0.5.4, batch 8 LG6 pass (average 0.6-3.9 ms); pauses up to 862 ms remain in the first 40 s after joining, measured on v0.5.5: while joining it is mostly other mods; in hunts the Angel tick pauses up to 554 ms now and then; v0.5.6 log (batch 9 LG8 pass): a different step each time, only in the first 5 minutes after joining, longest 129 ms after that; the test PC was nearly out of memory, so likely not the mod; on v0.5.7 with a freshly started game only the first 40 s after joining (longest 459 ms)
- [ ] RM-20 First Workshop release (public) and dedicated-server test with two or more players (chore) – thumbnail, workshop.txt and README drafted 2026-12-25; batch 11 DS1-DS13
- [ ] RM-23 Fear: an awake Angel within 5 tiles puts a player in full panic and builds up stress; both fade once it is farther away (feature) – owner, 2026-12-25; code v0.5.8, batch 12 FE1-FE6 pass (hosted); dedicated server open (DS14)
## Planned
- [ ] RM-22 Entity 003: The Mimic, inspired by The Mandela Catalogue (feature) – owner, 2026-12-25; design docs/MIMIC.md 2026-12-26; built in RM-24 to RM-29; silhouette on the thumbnail, not named on the Workshop page yet
- [ ] RM-24 Mimic risk test (in this mod, local only; remove the MimicProbe files before any Workshop upload): copy of the player, copied shots, damage limits, long-armed body, pin (chore) – docs/MIMIC.md §6, MP1-MP15; before any art
- [ ] RM-25 Mimic stages 0 and 1: victims, timers, 3 slow knocks, icons, M.A.D., sandbox (feature) – after RM-24; M.A.D. screen by distance in v0.5.25, batch 19 MD1-MD3; icons in v0.5.26, IC1, IC2; icon texts in v0.5.29, batch 21 IC1
- [ ] RM-26 Mimic stage 2: mirror trigger, the copy, sprint when unseen and copy when seen, shootout, damage rules (feature) – after RM-24
- [ ] RM-27 Mimic true form: 3D model on a long skeleton and its animations (feature) – after RM-24; front, side and back profiles first (round 1 on the Workbench, 2026-12-26), then the model (approved at 2.35 m, 2026-12-26), then its skeleton with moving jaw and fingers (v0.5.17, tests TF1-TF5), then choke and kick-off animations; owner approves in Blender; new look 2026-12-27: dark blood skin, only eyes and teeth shine, the void round it, in v0.5.26, batch 19 VD1-VD4; first feedback on the look built in v0.5.27, second (soft flames, dead body without them, shadow that stays) in v0.5.28, batch 20
- [ ] RM-30 Item XP for beating an Entity (killing your Mimic 75%, trapping an Angel 20% of the level's XP) and settings for the XP multipliers (feature) – owner, 2026-12-26; code v0.5.16, batch 17 IX1-IX4
- [ ] RM-28 Mimic choke: change at melee range, leap, hold by weapon, key tapping, kick-off (3 tiles, a copy again; the third time it flees), losing ending, the body it takes over (feature) – all moves approved 2026-12-26; test version v0.5.18, batch 18 CH1-CH11; the real one after RM-26 and RM-27; batch 18: CH2, CH3, CH5, CH11 pass, fixes in v0.5.23, retests in batch 19; fence moves and the new ending approved 2026-12-27, in v0.5.24 (FN1, FN2 pass); batch 19 passed but the stretched face, fixed in v0.5.28, batch 20; batch 20 passed; taken body fights on the move and zombies wait at 10 tiles in v0.5.29, batch 21 TB4, TB5, ZO1, ZO2
- [ ] RM-29 Mimic endings: Fought off Death, Fear of Reflections (works from v0.5.28, batch 20 FR1), dead body with the weapon copy, sounds (all 12 picked and in test version v0.5.22, SN1-SN6), smoke, data sheet (feature) – after RM-26; no sound played in v0.5.22 (wrong call), fixed in v0.5.23, batch 19; voice lines: generated ones dropped, the owner records them (2026-12-27); copy and taken body use the Mimic's sounds in v0.5.25, batch 19 CV1; batch 20: FR1, FR2 pass; calls and grunts of the copy fixed in v0.5.29, batch 21 VO1, VO3
## Ideas
- [ ] RM-32 Elder Mimic (the living shadow draft): a second version of the Mimic, all black with shining eyes and smile, larger (feature) – owner, 2026-12-27; look approved on the Workbench, saved in content/mimic_versions/living_shadow; the owner's look changes to the Mimic are listed in docs/MIMIC.md section 4, start from those
- [ ] RM-21 Entity 002: the Death Angel, from A Quiet Place (feature) – owner, 2026-12-25; silhouette on the thumbnail, not named on the Workshop page yet
- [ ] RM-31 Mimic zones: rectangles in the Things In The Dark Zone Manager that decide where Mimics spawn (feature) – owner, 2026-12-27; after RM-26
- [ ] RM-9 More entities from pop culture (feature) – one RM each when picked
## Done
- [x] RM-1 Design and exploration (feature) – docs/DESIGN.md §3 – v0.1.0

## Mod compatibility
| Mod | Workshop ID | Status | Notes | Work item |
|---|---|---|---|---|
| Bandits | – | Check needed | also reskins zombies; make sure neither mod touches the other's zombies | – |
| Project A-Life | 3803984183 | Check needed | NPCs will shoot the Angel (no effect); check A-Life leaves zombies it didn't spawn alone | – |
