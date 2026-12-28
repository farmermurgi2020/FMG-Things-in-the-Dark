#!/usr/bin/env bash
# RM-33: checks the hosted test script without starting the game: Lua syntax and flow in the game's own Lua engine, then the judge on
# good and bad logs.
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT="$(pwd -W 2>/dev/null || pwd)"
LOG="$(mktemp)"; trap 'rm -f "$LOG"' EXIT
(cd "${PZ_DIR:-D:/SteamLibrary/steamapps/common/ProjectZomboid}" && "${JDK:-$HOME/tools/jdk25}/bin/java" -cp projectzomboid.jar "$ROOT/tools/sim/Sim.java" \
  "$ROOT/tools/hosted/mod/FMGTitDHostedTest/42/media/lua" "$ROOT/tools/hosted/check.lua") > "$LOG"
grep -E "syntax ok|FLOW|SIM ERROR" "$LOG"
grep -q "FLOW OK" "$LOG"
node tools/hosted/check.js < "$LOG"
