#!/usr/bin/env bash
# Compiles the Mimic's shader on this PC's graphics card and draws the body with it, without the game. Usage: tools/sim/shade.sh <out.png>
set -euo pipefail
OUT="$(cygpath -m "$(realpath "$(dirname "$1")")")/$(basename "$1")"
cd "$(dirname "$0")/../.."
ROOT="$(pwd -W 2>/dev/null || pwd)"
GAME="${PZ_DIR:-D:/SteamLibrary/steamapps/common/ProjectZomboid}"
JDK="${JDK:-$HOME/tools/jdk25}"
M="$ROOT/FMGThingsInTheDark/common/media"
POSES="${POSES:-{\"Idle\":2,\"Walk\":2,\"Run\":1\}}" node tools/make-mimic-probe-body.js --poses "$OUT.json"
[ -z "${OWN:-}" ] || node "$OWN" "$OUT.json"     # a pose of its own, for pictures (lean.js)
node -e '
const fs=require("fs"),d=JSON.parse(fs.readFileSync(process.argv[1])),P=d.poses,n=d.uv.length,a=[],w=d.uv.map(()=>[]);
d.bones.forEach((b,k)=>b.ids.forEach((i,j)=>w[i].push([b.w[j],k])));
const four=(k)=>w.flatMap(l=>[0,1,2,3].map(j=>l[j]?l[j][k]:0)),pal=P.flatMap(p=>{const o=p.pal.flat();while(o.length<960)o.push(0);return o});
const ints=[P.length,n,d.f.length],f1=d.uv.flat(),i2=d.f.flat(),f2=[...d.rest.flat(),...d.normal.flat(),...four(0),...four(1)];
const b=Buffer.alloc(4*(3+f1.length+i2.length+f2.length+pal.length));let o=0;
const f=x=>{b.writeFloatLE(x,o);o+=4},i=x=>{b.writeInt32LE(x,o);o+=4};ints.forEach(i);f1.forEach(f);i2.forEach(i);f2.forEach(f);pal.forEach(f);fs.writeFileSync(process.argv[1]+".bin",b)' "$OUT.json"
[ -z "${PLAIN:-}" ] || node tools/sim/glow.js "$OUT.json" "$OUT.glow"     # what the mod draws on its face in Viewpoint
cd "$GAME"
"$JDK/bin/java" --enable-native-access=ALL-UNNAMED -cp projectzomboid.jar "$ROOT/tools/sim/Shade.java" "$M/shaders" "$OUT.json.bin" "$M/textures/fmg_titd_mimicprobe/FMGTitDMimicProbeSkin.png" "$OUT" "$ROOT/tools/sim"
rm -f "$OUT.json" "$OUT.json.bin" "$OUT.glow"
