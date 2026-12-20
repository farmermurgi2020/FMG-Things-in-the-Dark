# Roadmap: FMG Things in the Dark
Stage: alpha
Current version: 0.4.1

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
## Planned
- [ ] RM-8 Weeping Angel art: statue, menacing statue and empty pedestal models, tiles (feature) – BUILD-PLAN §2; zombie look dropped (the walker is invisible); first a no-art tile probe (mod tile drawn with a 3D model via spriteModels.txt), then models in the live Blender; ask before textures and icons
## Ideas
- [ ] RM-9 More entities from pop culture (feature) – one RM each when picked
## Done
- [x] RM-1 Design and exploration (feature) – docs/DESIGN.md §3 – v0.1.0

## Mod compatibility
| Mod | Workshop ID | Status | Notes | Work item |
|---|---|---|---|---|
| Bandits | – | Check needed | also reskins zombies; make sure neither mod touches the other's zombies | – |
| Project A-Life | 3803984183 | Check needed | NPCs will shoot the Angel (no effect); check A-Life leaves zombies it didn't spawn alone | – |
