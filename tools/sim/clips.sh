#!/usr/bin/env bash
# Loads the Mimic's animation files with the game's own importer, without the game. Usage: tools/sim/clips.sh [folder ...]
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT="$(pwd -W 2>/dev/null || pwd)"
GAME="${PZ_DIR:-D:/SteamLibrary/steamapps/common/ProjectZomboid}"
JDK="${JDK:-$HOME/tools/jdk25}"
A="$ROOT/FMGThingsInTheDark/common/media/anims_X"
[ $# -gt 0 ] || set -- "$A/fmg_titd_mimicprobe" "$A/fmg_titd_mimicprobe_moves"
node tools/sim/pool.js
cd "$GAME"
"$JDK/bin/java" --enable-native-access=ALL-UNNAMED -Djava.library.path=. -cp projectzomboid.jar "$ROOT/tools/sim/Clips.java" "$@"
