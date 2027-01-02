// How much of the Mimic's pool shows in its climbs, read back from the finished clips the way the shader does it: whole on the ground, nothing on the
// wall, whole again where it lands. Every other clip must leave it whole. And the clock of the fire on its skin: the same bone turns evenly, whole turns, in every clip. And where the blaze comes from: upright, halfway between hips and head. Run by clips.sh.
const fs = require("fs"), R = require("../mimic_rig.js"), { frames, clip, pose, mul, inverse, BIND, pos } = R;
const D = __dirname + "/../../FMGThingsInTheDark/common/media/anims_X/", show = process.argv.includes("--show");
let fast = 99, slow = 0, bad = 0, climbs = 0, others = 0;
for (const dir of ["fmg_titd_mimicprobe", "fmg_titd_mimicprobe_moves"]) for (const f of fs.readdirSync(D + dir)) {
  const name = f.replace(/^FMGTitDMimicProbe_|\.x$/g, ""), base = /^(Idle|Walk|Run|Choke|Flee|HitLeft|HitRight|Fall|GetUp|Lunge)$/.test(name);
  if (!base && !/^M_/.test(name) || name === "M_Ending_In") continue;      // that one is the thin body's: it has no pool
  const t = fs.readFileSync(D + dir + "/" + f, "utf8"), named = t.includes("{ Bip01_DressFront }");
  if (!named) {                       // the game leaves the bone unturned: whole, as long as its rest is that of the hips
    others++; if (frames(t).Bip01_DressFront.local.some((x, i) => Math.abs(x - (i % 5 ? 0 : 1)) > 1e-4)) { bad++; console.log("POOL " + name + ": rest"); }
    bad++; console.log("CLOCK " + name + ": none");
    if (/^M_Climb/.test(name)) { bad++; console.log("POOL " + name + ": never goes"); }
    continue;
  }
  const c = clip(t), F = frames(t), n = Math.round(c.end / 160), k = [], feet = [], hand = [];
  for (let i = 0; i <= n; i++) {
    const G = pose(c, F, i * 160), T = p => mul(inverse(BIND[p]), G[p]), a = T("Bip01_Pelvis"), b = T("Bip01_DressFront"), row = m => { const v = [m[0], m[1], m[2]], l = Math.hypot(...v); return v.map(x => x / l); };
    { const o = b.slice(4, 7), turn = [4, 8].map(r => R.dot(o, a.slice(r, r + 3))); hand.push(Math.atan2(turn[1], turn[0]) / 2 / Math.PI); }          // against the hips
    { const f = T("Bip01_DressFront02"), hips = pos(G.Bip01_Pelvis), top = pos(G.Bip01_Head), off = Math.hypot(...[0, 1, 2].map(x => R.MIDDLE[x] + f[12 + x] - (hips[x] + top[x]) / 2)), lean = [0, 5, 10].reduce((s, x) => s + Math.abs(f[x] - 1), 0); if (off > .002 || lean > .001) { bad++; console.log("BLAZE " + name + " " + i + ": " + off.toFixed(4) + " off, leans " + lean.toFixed(4)); } }
    k.push(Math.max(0, row(a).reduce((s, x, j) => s + x * row(b)[j], 0))); feet.push(Math.min(pos(G.Bip01_L_Foot)[1], pos(G.Bip01_R_Foot)[1]));
  }
  const climb = /^M_Climb/.test(name), up = /^M_ClimbUp_/.test(name), down = /^M_ClimbCrawl_Down/.test(name), mid = k.slice(17, n - 16), air = k.some((x, i) => i > n - 17 && x > .2 && feet[i] - feet[n] > .3);
  climb ? climbs++ : others++;
  const ok = !climb ? k.every(x => x > .99) : up ? k[0] > .99 && k[n] > .99 && mid.every(x => x < .02) && !air : down ? k[n] > .99 && k.slice(0, n - 16).every(x => x < .02) : k.every(x => x < .02);
  if (!ok) { bad++; console.log("POOL " + name + ": " + k.map(x => x.toFixed(2)).join(" ")); }
  // the climb's turn itself moves the line the clock turns about, and with it where zero is: only the other clips are held to an even pace
  const went = hand.slice(1).map((h, i) => { const d = h - hand[i]; return d - Math.round(d); }), all = went.reduce((a, d) => a + d, 0), pace = n * 160 / 4800 / Math.abs(all);
  if (!climb) { fast = Math.min(fast, pace); slow = Math.max(slow, pace); if (Math.abs(all - Math.round(all)) > .01 || Math.round(all) === 0 || went.some(d => Math.sign(d) !== Math.sign(all))) { bad++; console.log("CLOCK " + name + ": " + all.toFixed(3) + " turns, steps " + Math.min(...went).toFixed(3) + " to " + Math.max(...went).toFixed(3)); } }
  if (show && climb) console.log(name, n, "feet, last 24 frames:", feet.slice(-24).map(y => (y - feet[n]).toFixed(2)).join(" "), "| first:", feet.slice(0, 18).map(y => (y - feet[0]).toFixed(2)).join(" "));
}
console.log(`pool: ${climbs} climbs, ${others} other clips, ${bad} wrong; the fire's clock: once round in ${fast.toFixed(2)} to ${slow.toFixed(2)} s`);
process.exit(bad ? 1 : 0);
