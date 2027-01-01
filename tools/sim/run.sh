#!/usr/bin/env bash
# Syntax check of all Lua files plus the Angel movement / statue checks in tools/sim/sim.lua, without the game.
# Needs the JDK and the game's folder (its JAR and stdlib.lua; nothing is written there).
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT="$(pwd -W 2>/dev/null || pwd)"
GAME="${PZ_DIR:-D:/SteamLibrary/steamapps/common/ProjectZomboid}"
JDK="${JDK:-$HOME/tools/jdk25}"
cd "$GAME"
# The parts need nothing from each other: all at once, printed one after the other.
part() { local f=sim; [ "$1" = window ] && f=window; "$JDK/bin/java" -cp projectzomboid.jar "$ROOT/tools/sim/Sim.java" "$ROOT/FMGThingsInTheDark/42/media/lua" "$ROOT/tools/sim/$f.lua" "$1"; }
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
# run.sh doors roofs = only these parts (while working on one thing); ship.sh always runs all.
if [ $# -gt 0 ]; then
  pids=(); for p in "$@"; do part "$p" > "$OUT/$p" 2>&1 & pids+=($!); done
  bad=0; for i in "${pids[@]}"; do wait "$i" || bad=1; done
  for p in "$@"; do echo "== $p"; cat "$OUT/$p"; done
  exit $bad
fi
bad=0
part mimic > "$OUT/mimic" 2>&1 & MIMIC=$!
part stage2 > "$OUT/stage2" 2>&1 & STAGE2=$!
part doors > "$OUT/doors" 2>&1 & DOORS=$!
part roofs > "$OUT/roofs" 2>&1 & ROOFS=$!
part window > "$OUT/window" 2>&1 & WINDOW=$!
part angels || bad=1
wait "$MIMIC" || bad=1
wait "$STAGE2" || bad=1
wait "$DOORS" || bad=1
wait "$ROOFS" || bad=1
wait "$WINDOW" || bad=1
cat "$OUT/mimic" "$OUT/doors" "$OUT/roofs" "$OUT/stage2" "$OUT/window"
exit $bad
