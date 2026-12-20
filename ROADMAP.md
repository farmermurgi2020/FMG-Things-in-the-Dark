# Roadmap: FMG Things in the Dark
Stage: alpha
Current version: 0.2.9

## In progress
- [ ] RM-2 Entity framework: registry, spawn-point finder, wake/sleep swap, brain runner (feature) – batch 1 code v0.2.9 (round 6 fixes), testing
- [ ] RM-3 Weeping Angel: wake on sight, freeze while seen, hunt closest player (feature) – batch 1 code v0.2.9 (round 6 fixes), testing
- [ ] RM-4 Weeping Angel: grab, random dry teleport, hunger/thirst, arrival protection (feature) – batch 1 code v0.2.9 (round 6 fixes), testing
- [ ] RM-5 Weeping Angel: mirror trap, one mirror (feature) – batch 1 code v0.2.9 (round 6 fixes), testing
- [ ] RM-6 Weeping Angel: statue can't be destroyed; moved statue wakes at its new spot (feature) – batch 1 rules; own tiles in batch 2
- [ ] RM-7 Angel sound cues and grab screen: scream, 5-tile cues, sinister chord, glitch-to-static (feature) – batch 1 code v0.2.9 (round 6 fixes), testing
- [ ] RM-10 Things In The Dark Zone Manager: admin map tool to draw named zones with a purpose; first purpose "Angel Drop off Zone" (feature) – code v0.2.1, ZM1-ZM7 pass, testing
## Planned
- [ ] RM-8 Weeping Angel art: statue, menacing statue and empty pedestal models, tiles, zombie look (feature) – BUILD-PLAN §2; ask before any art
- [ ] RM-11 Angel grab screen: black-and-white TV glitch and jitter, semi-transparent, with the owner's Weeping Angel GIF (content/Image) playing behind it (feature) – next session with RM-8; GIF frames become PNG textures (the game can't play a GIF); confirm where the GIF comes from before it ships
- [ ] RM-12 Weeping Angel: logging off or restarting doesn't shake it; it returns to its pedestal only after waiting 1 in-game day (feature) – next session; owner saw it go home on log-off; likely cause (log 00:36): right after loading the brain ticks before the player is in the world, sees nobody within 200 tiles and sends it home ("going home (finishing restore)" lines), so hold that check until players have loaded
## Ideas
- [ ] RM-9 More entities from pop culture (feature) – one RM each when picked
## Done
- [x] RM-1 Design and exploration (feature) – docs/DESIGN.md §3 – v0.1.0

## Mod compatibility
| Mod | Workshop ID | Status | Notes | Work item |
|---|---|---|---|---|
| Bandits | – | Check needed | also reskins zombies; make sure neither mod touches the other's zombies | – |
| Project A-Life | 3803984183 | Check needed | NPCs will shoot the Angel (no effect); check A-Life leaves zombies it didn't spawn alone | – |
