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

# Test code that must never reach the Workshop (RM-24, owner 2026-12-26).
PROBE=$(find "$MOD" \( -ipath '*mimicprobe*' -o -name fileGuidTable.xml \) -type f | wc -l)
if [ "$PROBE" != 0 ]; then
  echo "!! NOT FOR UPLOAD: $PROBE Mimic test files are in the mod, and in the Workshop upload folder too."
  echo "!! Before an upload: node tools/make-mimic-probe-anims.js --remove; node tools/make-mimic-probe-moves.js --remove; node tools/make-mimic-probe-body.js --remove; node tools/make-mimic-probe-struggle.js --remove; node tools/make-mimic-probe-sounds.js --remove; delete FMGThingsInTheDarkMimicProbe*.lua; ship again."
fi
