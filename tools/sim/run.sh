#!/usr/bin/env bash
# Syntax check of all Lua files plus the Angel movement / statue checks in tools/sim/sim.lua, without the game.
# Needs the JDK and the game's folder (its JAR and stdlib.lua; nothing is written there).
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT="$(pwd -W 2>/dev/null || pwd)"
GAME="${PZ_DIR:-D:/SteamLibrary/steamapps/common/ProjectZomboid}"
JDK="${JDK:-$HOME/tools/jdk25}"
cd "$GAME"
"$JDK/bin/java" -cp projectzomboid.jar "$ROOT/tools/sim/Sim.java" "$ROOT/FMGThingsInTheDark/42/media/lua" "$ROOT/tools/sim/sim.lua"
