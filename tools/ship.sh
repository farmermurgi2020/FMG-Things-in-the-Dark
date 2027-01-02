#!/usr/bin/env bash
# Check, commit, push and mirror FMG Things in the Dark for a test session.
# Usage: tools/ship.sh "commit message"      (no message: check + mirror only, no commit)
set -euo pipefail
cd "$(dirname "$0")/.."
MOD=FMGThingsInTheDark

echo "== checking translation JSON"
for f in $(find "$MOD" -path '*Translate*' -name '*.json'); do
  node -e '
    const fs=require("fs"); const t=fs.readFileSync(process.argv[1],"utf8");
    JSON.parse(t);
    const keys=[...t.matchAll(/^\s*"([^"]+)"\s*:/gm)].map(m=>m[1]);
    const dup=keys.filter((k,i)=>keys.indexOf(k)!==i);
    if(dup.length){console.error("duplicate keys in "+process.argv[1]+": "+dup.join(", "));process.exit(1);}
  ' "$f"
done
echo "   ok"

# The Mimic's big files are made by the make-mimic-probe-*.js scripts and are not in git: never ship without them (owner, 2026-12-31).
M="$MOD/common/media"
need() { local n; n=$(find "$1" -name "$2" -type f 2>/dev/null | wc -l); if [ "$n" -lt "$3" ]; then echo "!! $1: $n files, at least $3 needed. Run the make-mimic-probe-*.js scripts (CLAUDE.md, Tools)."; exit 1; fi; }
need "$M/anims_X/fmg_titd_mimicprobe_mix" "*.x" 739
need "$M/anims_X/fmg_titd_mimicprobe_moves" "*.x" 117
need "$M/anims_X/fmg_titd_mimicprobe" "*.x" 11
need "$M/sound" "tid_mimicprobe_*.ogg" 14
need "$M/textures/fmg_titd_mimicprobe" "*.png" 2
need "$M/textures/fmg_titd_mimicprobe_void" "flame_*.png" 144
need "$M/models_X/Skinned/fmg_titd_mimicprobe" "*" 2
need "$M/models_X/Skinned/fmg_titd_mimicprobe_head" "*" 2
need "$M/models_X/Skinned/fmg_titd_mimicprobe_thin" "*" 1

# The places of its face and limbs must fit the clips.
node tools/make-mimic-probe-face.js --check

# The game dresses its own zombies at random in anything whose place is zeddmg (Mimic skins on ordinary zombies, 2026-12-27).
if grep -rlE "BodyLocation *= *base:zeddmg" "$MOD" --include=*.txt; then echo "!! an item sits in base:zeddmg: random zombies would wear it"; exit 1; fi

echo "== Lua syntax + movement simulation"
bash tools/sim/run.sh | grep -v "syntax ok"

if [ "${1:-}" != "" ]; then
  echo "== commit + push"
  git add -A
  git status --short
  git commit -q -F - <<EOF
$1

Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>
EOF
  git push -q
  git log --oneline -1
fi

if tasklist 2>/dev/null | grep -qi "ProjectZomboid"; then
  echo "!! The game is running: it may read files while they are being copied. Quit to desktop before testing."
fi
echo "== mirror to Zomboid\\mods"
DEST="$USERPROFILE/Zomboid/mods/$MOD"
node tools/mirror.js "$MOD" "$DEST" || echo "   mirror is NOT exact (see above)"
grep modversion "$DEST/42/mod.info"
echo "   mirrored to $DEST"

# Once the Workshop upload folder exists the game loads that copy first, so it has to match too.
WS="$USERPROFILE/Zomboid/Workshop/FMG Things in the Dark/Contents/mods/$MOD"
if [ -d "$WS" ]; then
  echo "== mirror to the Workshop upload folder"
  node tools/mirror.js "$MOD" "$WS" || echo "   mirror is NOT exact (see above)"
fi
