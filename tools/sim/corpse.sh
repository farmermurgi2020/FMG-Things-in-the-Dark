#!/usr/bin/env bash
# Is the Mimic's dead body whole in the picture the game makes of it? Uses the game's own importer. Usage: tools/sim/corpse.sh [clip.x]
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT="$(pwd -W 2>/dev/null || pwd)"
GAME="${PZ_DIR:-D:/SteamLibrary/steamapps/common/ProjectZomboid}"
JDK="${JDK:-$HOME/tools/jdk25}"
M="$ROOT/FMGThingsInTheDark/common/media"
CLIP="${1:-$M/anims_X/fmg_titd_mimicprobe/FMGTitDMimicProbe_Death.x}"
SKIN="$(mktemp)"; trap 'rm -f "$SKIN"' EXIT
node -e '
  const fs = require("fs"), { frames, clip, pose, readMesh, skinned } = require(process.argv[1] + "/tools/mimic_rig.js"), t = fs.readFileSync(process.argv[2], "utf8"), c = clip(t);
  console.log(skinned(readMesh(fs.readFileSync(process.argv[3], "utf8")), pose(c, frames(t), c.end)).map(p => p.join(" ")).join("\n"));
' "$ROOT" "$CLIP" "$M/models_X/Skinned/fmg_titd_mimicprobe/FMGTitDMimicProbeDead.x" > "$SKIN"
SKIN_W="$(cygpath -m "$SKIN" 2>/dev/null || echo "$SKIN")"
cd "$GAME"
"$JDK/bin/java" --enable-native-access=ALL-UNNAMED -Djava.library.path=. -cp projectzomboid.jar "$ROOT/tools/sim/Corpse.java" "$CLIP" "$SKIN_W"
