#!/usr/bin/env bash
# Paints the Zone Manager as the mod draws it, without the game: tools/sim/window.sh <state> <out.png>, state = angel, mimic, new, pick or large.
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT="$(pwd -W 2>/dev/null || pwd)"
GAME="${PZ_DIR:-D:/SteamLibrary/steamapps/common/ProjectZomboid}"
OUT="$(cygpath -m "$2" 2>/dev/null || echo "$2")"
(cd "$GAME" && "${JDK:-$HOME/tools/jdk25}/bin/java" -cp projectzomboid.jar "$ROOT/tools/sim/Sim.java" "$ROOT/FMGThingsInTheDark/42/media/lua" "$ROOT/tools/sim/window.lua" "draw-$1") | py tools/sim/window.py "$OUT"
