# FMG Things in the Dark

Project Zomboid Build 42 mod: pop-culture horror entities (first: Weeping Angels) built on reskinned zombies.
Design: [docs/DESIGN.md](docs/DESIGN.md). Roadmap: [ROADMAP.md](ROADMAP.md).
Follow the `pz-b42-modding` skill for conventions and workflow.

- Mod ID: `FMGThingsInTheDark` (prefix for globals, ModData keys, network module). Workshop ID: not uploaded yet.
- Layout (once code starts): `FMGThingsInTheDark/` mod folder (mod.info, 42/media/lua/{shared,client,server}), `docs/`.
- Tested build: none yet.
- Repo: private, commits with the GitHub noreply address.

## Decisions
- 2026-12-19: Entities are reskinned zombies, Lua only. Why: ships through the Workshop, MP sync comes free, survives game updates. Rejected: a new Java character class via ZombieBuddy (every player and the server install it, sync rebuilt by hand, breaks on updates).
- 2026-12-19: Mod name "FMG Things in the Dark", a collection of horror entities. Rejected: FMG Bestiary of Dread, FMG Cabinet of Horrors, FMG Nightmare Archive.
- 2026-12-19: Real name "Weeping Angels". Why: owner's choice; BBC rights risk accepted.
- 2026-12-19: Angel spawn points are vanilla's female angel statues already on the map.
- 2026-12-19: Angel wakes when any player sees it, always hunts the closest player, moves only while no one sees it, can't be killed.
- 2026-12-19: Grab teleports to a random dry spot anywhere on the map, sets very hungry + very thirsty; zombies ignore the player while standing still, then for 5 s after they move. Angel returns to its statue spot.
- 2026-12-19: No wake cooldown. Why: few spawn points.
- 2026-12-19: Mirror trap needs mirrors on all 4 sides; it stays frozen as long as all 4 stay in place.
- 2026-12-19: Statue can't be destroyed but can be picked up; placing it elsewhere wakes it at once and moves its home there.
- 2026-12-19: Sound: ominous loop + faint screams, louder as it nears; prefer vanilla horror music if usable.
- 2026-12-19: Repo is private.
