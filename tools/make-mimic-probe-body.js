// The Mimic's true form for the game (RM-24, RM-27): puts a skeleton with vanilla's bone names into the approved model
// (tools/mimic_model.py, exported by tools/mimic_export.py) and turns vanilla's zombie clips into clips for that long body.
// Every clip stores where each bone sits, so the long body needs its own copies. Bones the Mimic has no use for do extra
// work: BackPack is the jaw, Prop1 / Prop2 (held items) are the ends of the right / left fingers, DressBack / DressBack02 (a skirt) the middle of the left / right ones.
// Needs content/blender/mimic_mesh.json and content/sprites/mimic_skin_blood2.png (not in the repo). Its big outputs (body, skin,
// clips) are git-ignored: run this again after a fresh checkout. Every file has "mimicprobe" in its name
// except common/media/fileGuidTable.xml.
//   node tools/make-mimic-probe-body.js                write (and check)
//   node tools/make-mimic-probe-body.js --remove       delete everything it wrote
//   node tools/make-mimic-probe-body.js --poses <json> read the written files back and save posed frames (mimic_preview.py)
const fs = require("fs"), path = require("path"), rig = require("./mimic_rig.js");
const { GAME, S, mul, turnOnly, move, inverse, pos, at, sub, dot, cross, unit, toQuat, FLIP, n6, frames, clip, pose, readMesh, skinned, vanillaBody, V, vMesh, TALL, J, U, TIPS, MIDS, CARRY, BIND, LEGS, carry, reach, basis, refit } = rig;
const ROOT = path.join(__dirname, "../"), MEDIA = ROOT + "FMGThingsInTheDark/common/media/";
const NAME = "FMGTitDMimicProbeBody", GUID = "6b0f5a52-7c1e-4d0b-9a35-1f4d5c0e7a11", SHADER = "FMGTitDMimicProbe";
// the body it leaves behind: the same without flames and pool, which the game would cut off square (a corpse is drawn into a small picture)
const DEAD = "FMGTitDMimicProbeDead", GUID_DEAD = "c3e58d17-4a92-4b6e-a0f1-27d96b84e5f2";
// the same body in the skin our Viewpoint add-on reads (owner, 2027-01-02): only worn while that is on
const LIVE = "FMGTitDMimicProbeLive", GUID_LIVE = "5d1f0c7e-83b6-4f29-9e64-b27a41d8c350", LIVE_THIN = "FMGTitDMimicProbeLiveThin", GUID_LIVE_THIN = "e07b94a3-5c6d-4812-a9fb-3d60c2e7184b", CALM = "FMGTitDMimicProbeCalm", GUID_CALM = "91c4e6b2-3f0a-4d78-b5c9-60ae7d12f843";          // thin: the mesh of make-mimic-probe-moves.js
// nothing to see (owner, test VF14, 2027-01-02): Viewpoint draws a hidden body all the same, so for the end of the way into a mouth it wears this one
const NONE = "FMGTitDMimicProbeNone", GUID_NONE = "3ab86f15-d2c9-4e07-8f4b-a6150e9d7c28";
const THIN_MESH = "Skinned/fmg_titd_mimicprobe_thin/FMGTitDMimicProbeThin";
const TAU = Math.PI * 2, wave = (u, n = 1) => 0.5 - 0.5 * Math.cos(TAU * n * u);
const ramp = (u, rows) => { let i = 0; while (i < rows.length - 2 && u > rows[i + 1][0]) i++; const [a, b] = [rows[i], rows[i + 1]]; return a[1] + (b[1] - a[1]) * S(u, a[0], b[0]); };
// clip: from, times it repeats (for slow movements of jaw and fingers), and per moment u (0-1) in degrees: how far the jaw is
// closed (0 = wide open as drawn), bend at the knuckles, bend halfway down the fingers, bend of the thumb. o: 0 left, .5 right hand.
// look: how far it lifts its head from where vanilla's zombie looks
const PLANT = u => S(u * 60, 0, 12) * (1 - S(u * 60, 34, 52));
const CLIPS = {
  Death: { fine: true, from: "Zombie/Zombie_Death", jaw: u => ramp(u, [[0, 0], [.35, 2], [1, 20]]), curl: u => [8 + 6 * u, 45 - 20 * u, 10] },
  Idle: { look: 58, from: "Zombie/Zombie_Idle", repeat: 4, jaw: u => 16 * wave(u), curl: (u, o) => [8 + 14 * wave(u + o), 16 + 30 * wave(u + o + .15), 6 + 14 * wave(u + o)] },
  Walk: { step: 40, look: 44, from: "Zombie/Zombie_Walk", repeat: 2, jaw: u => 4 + 18 * wave(u), curl: (u, o) => [10 + 10 * wave(u + o), 24 + 20 * wave(u + o + .15), 12] },
  Run: { fine: true, look: 26, from: "Zombie/Zombie_Sprint", jaw: u => 5 * wave(u, 2), curl: (u, o) => [24 + 8 * wave(u + o), 50 + 8 * wave(u + o), 24] },
  Choke: { from: "Zombie/Zombie_IdleEating_OnKnees", jaw: u => 14 * wave(u, 4), curl: u => [26 + 4 * wave(u, 4), 52 + 6 * wave(u, 4), 30] },
  Flee: { step: 40, from: "Bob/Bob_Sprint", jaw: u => 6 * wave(u, 2), curl: (u, o) => [6 + 8 * wave(u + o), 20 + 10 * wave(u + o), 12] },
  HitLeft: { fine: true, from: "Zombie/Zombie_HitReact_HeadLeft", jaw: u => ramp(u, [[0, 14], [.2, 0], [1, 14]]), curl: u => [10, 30, 10] },
  HitRight: { fine: true, from: "Zombie/Zombie_HitReact_HeadRight", jaw: u => ramp(u, [[0, 14], [.2, 0], [1, 14]]), curl: u => [10, 30, 10] },
  Fall: { fine: true, from: "Zombie/Zombie_StaggerBackFall", jaw: u => 4, curl: u => [4, 24, 8] },
  // its left hand is set down beside it and carries it up: vanilla's sits under the chest, too close for so long an arm
  GetUp: { from: "Zombie/Zombie_GetUp", jaw: u => 12 * wave(u, 2), curl: (u, o) => { const g = o ? 0 : PLANT(u); return [8 - 30 * g, 30 + 50 * g, 10 + 34 * g]; },
    // the left foot is down before the right one lets go, and that one takes a real step instead of sliding
    hand: { feet: (u, N) => { const k = u * 60, go = (s, y) => { const f = pos(N[`Bip01_${s}_Foot`]), knee = sub(pos(N[`Bip01_${s}_Calf`]), pos(N[`Bip01_${s}_Thigh`])); reach(N, s, [f[0], y(f[1]), f[2]], knee, null, 0, {}, true); };
        go("L", y => y + (.054 - y) * S(k, 33, 39) * (1 - S(k, 46, 50))); go("R", y => y + .1 * Math.sin(Math.PI * S(k, 38, 47))); },
      s: "L", g: u => PLANT(u), at: [.4, .09, .1], elbow: [.6, 1, .25], f: [.62, -.3, -.7], m: [.05, -.95, .3] } },
  Lunge: { look: 14, fine: true, from: "Zombie/Zombie_Lunge", jaw: u => ramp(u, [[0, 18], [.35, 0], [.6, 0], [.75, 30], [1, 8]]), curl: u => { const g = S(u, .5, .8); return [-6 + 34 * g, 12 + 44 * g, 28 * g]; } },
};
const FILES = {
  body: "models_X/Skinned/fmg_titd_mimicprobe/" + NAME + ".x",
  dead: "models_X/Skinned/fmg_titd_mimicprobe/" + DEAD + ".x",
  none: "models_X/Skinned/fmg_titd_mimicprobe/" + NONE + ".x", noneClothing: "clothing/clothingItems/" + NONE + ".xml",
  deadClothing: "clothing/clothingItems/" + DEAD + ".xml",
  skin: "textures/fmg_titd_mimicprobe/FMGTitDMimicProbeSkin.png",
  live: "textures/fmg_titd_mimicprobe/FMGTitDMimicProbeLive.png",
  calm: "textures/fmg_titd_mimicprobe/FMGTitDMimicProbeCalm.png", calmClothing: "clothing/clothingItems/" + CALM + ".xml",
  liveClothing: "clothing/clothingItems/" + LIVE + ".xml", liveThinClothing: "clothing/clothingItems/" + LIVE_THIN + ".xml",
  clothing: "clothing/clothingItems/" + NAME + ".xml",
  item: "scripts/fmg_titd_mimicprobe_items.txt",
  guid: "fileGuidTable.xml",
  vert: "shaders/" + SHADER + ".vert",
  frag: "shaders/" + SHADER + ".frag",
  icon_mad_a: "ui/fmg_titd_mimicprobe/mad.png", icon_death_c: "ui/fmg_titd_mimicprobe/death.png", icon_fear_b: "ui/fmg_titd_mimicprobe/fear.png",
  icon_stage0_a: "ui/fmg_titd_mimicprobe/stage0.png", icon_stage1_b: "ui/fmg_titd_mimicprobe/stage1.png", icon_stage2_c: "ui/fmg_titd_mimicprobe/stage2.png",      // the picked ones of tools/mimic_icons.py
};
for (const k of Object.keys(CLIPS)) FILES["clip" + k] = "anims_X/fmg_titd_mimicprobe/FMGTitDMimicProbe_" + k + ".x";

// ---- --poses: what the game will draw, from the written files --------------------------------------------------------------
if (process.argv.includes("--poses")) {
  const theirs = process.argv.includes("--vanilla"), file = theirs ? GAME + "models_X/Skinned/MaleBody.x" : MEDIA + FILES.body;
  const mesh = readMesh(fs.readFileSync(file, "utf8")), out = { f: mesh.f, uv: mesh.uv, poses: [], rest: mesh.v, normal: mesh.normal, bones: mesh.bones.map(b => ({ name: b.name, ids: b.ids, w: b.w })) };
  for (const [k, n] of Object.entries(process.env.POSES ? JSON.parse(process.env.POSES) : { Idle: 5, Walk: 6, Run: 5, Lunge: 6, Choke: 3, Death: 5 })) {
    const t = fs.readFileSync(theirs ? GAME + "anims_X/" + CLIPS[k].from + ".x" : MEDIA + (FILES["clip" + k] || "anims_X/fmg_titd_mimicprobe_moves/FMGTitDMimicProbe_M_" + k + ".x"), "utf8"), c = clip(t), F = frames(t);
    const end = theirs ? c.end * (CLIPS[k].repeat || 1) : c.end;
    for (let i = 0; i < n; i++) { const G = pose(c, F, k === "Death" || k === "Lunge" || !FILES["clip" + k] ? end * i / (n - 1) : end * i / n % c.end); out.poses.push({ name: k + " " + i, pal: mesh.bones.map(b => mul(b.inv, G[b.name])), v: skinned(mesh, G).map(p => p.map(x => +x.toFixed(4))) }); }
  }
  fs.writeFileSync(process.argv[process.argv.indexOf("--poses") + 1], JSON.stringify(out));
  process.exit(0);
}

const VOIDS = "textures/fmg_titd_mimicprobe_void/";       // trail and smoke, drawn by mimic_void.py
// the lines make-mimic-probe-moves.js added (head, thin body) stay
const others = fs.existsSync(MEDIA + FILES.guid) ? (fs.readFileSync(MEDIA + FILES.guid, "utf8").replace(/\r\n/g, "\n").match(/\t<files>[\s\S]*?<\/files>\n/g) || []).filter(x => !x.includes(GUID) && !x.includes(GUID_DEAD) && !x.includes(GUID_LIVE) && !x.includes(GUID_LIVE_THIN) && !x.includes(GUID_CALM) && !x.includes(GUID_NONE)).join("") : "";
fs.rmSync(MEDIA + VOIDS, { recursive: true, force: true });
for (const f of Object.values(FILES)) if (fs.existsSync(MEDIA + f)) fs.unlinkSync(MEDIA + f);
for (const d of ["models_X/Skinned/fmg_titd_mimicprobe", "models_X/Skinned", "models_X", "anims_X/fmg_titd_mimicprobe", "anims_X", "textures/fmg_titd_mimicprobe", "clothing/clothingItems", "clothing", "shaders", "ui/fmg_titd_mimicprobe", "ui"])
  if (fs.existsSync(MEDIA + d) && !fs.readdirSync(MEDIA + d).length) fs.rmdirSync(MEDIA + d);
if (process.argv.includes("--remove")) { console.log("Mimic test body removed"); process.exit(0); }

// ---- weights: who moves which point -----------------------------------------------------------------------------------------
const line = (rows, k) => { let i = 0; while (i < rows.length - 2 && k > rows[i + 1][0]) i++; const [a, b] = [rows[i], rows[i + 1]], f = Math.min(1, Math.max(0, (k - a[0]) / (b[0] - a[0]))); return a.slice(1).map((x, j) => x + (b[j + 1] - x) * f); };
function weights([x, y, d], forced) {
  if (forced) return { [forced]: 1 };
  const s = x >= 0 ? "L" : "R", ax = Math.abs(x), w = {}, put = (n, v) => { if (v > 1e-4) w[n] = (w[n] || 0) + v; };
  const B = n => `Bip01_${s}_${n}`;
  const [in_, out] = line([[290, 140, 250], [400, 168, 226], [480, 184, 203], [600, 180, 200]], y);
  const arm = S(ax, in_, out), rest = 1 - arm;
  if (arm > 0) {
    const elbow = S(y, 905, 1005), wrist = S(y, 1385, 1460), knuckle = S(y, 1492, 1550), half = S(y, 1575, 1635), last = S(y, 1655, 1715);
    const edge = line([[1455, 336, 344], [1510, 323, 331], [1600, 314, 322], [1660, 310, 318]], y), thumb = y > 1445 && y < 1672 ? S(y, 1450, 1500) * (1 - S(ax, ...edge)) : 0;
    put(B("UpperArm"), arm * (1 - elbow)); put(B("Forearm"), arm * elbow * (1 - wrist));
    const hand = arm * elbow * wrist;
    put(B("Finger0"), hand * thumb); put(B("Hand"), hand * (1 - thumb) * (1 - knuckle));
    put(B("Finger1"), hand * (1 - thumb) * knuckle * (1 - half)); put(MIDS[s], hand * (1 - thumb) * knuckle * half * (1 - last)); put(TIPS[s], hand * (1 - thumb) * knuckle * half * last);
  }
  if (rest > 0) {
    // legs
    const leg = y > 1100 ? 1 : S(y, 975, 1080) * S(ax, 2, 34), knee = S(y, 1440, 1535), ankle = S(y, 2070, 2135);
    put(B("Thigh"), rest * leg * (1 - knee)); put(B("Calf"), rest * leg * knee * (1 - ankle)); put(B("Foot"), rest * leg * ankle);
    const trunk = rest * (1 - leg);
    // head and jaw; the chin hangs in front of the neck
    const [yb] = line([[-118, 305], [-60, 235], [60, 205]], d), head = (1 - S(y, yb - 22, yb + 25)) * (1 - S(ax, 126, 150));
    const angle = Math.atan2(y - 167, -(d + 50)) * 180 / Math.PI, jaw = head * S(angle, 8, 26) * (1 - S(angle, 95, 140));
    put("Bip01_BackPack", trunk * jaw); put("Bip01_Head", trunk * (head - jaw));
    const body = trunk * (1 - head), neck = (1 - S(y, 245, 325)) * (1 - S(ax, 85, 140)), waist = S(y, 540, 730), hips = S(y, 860, 990);
    const collar = S(ax, 60, 150) * (1 - S(y, 400, 500)) * .65;
    put("Bip01_Neck", body * neck); put(B("Clavicle"), body * (1 - neck) * collar);
    const low = body * (1 - neck) * (1 - collar);
    put("Bip01_Spine1", low * (1 - waist)); put("Bip01_Spine", low * waist * (1 - hips)); put("Bip01_Pelvis", low * waist * hips);
  }
  const best = Object.entries(w).sort((a, b) => b[1] - a[1]).slice(0, 4), sum = best.reduce((n, b) => n + b[1], 0);
  return Object.fromEntries(best.map(([n, v]) => [n, v / sum]));
}

const model = JSON.parse(fs.readFileSync(ROOT + "content/blender/mimic_mesh.json", "utf8"));
const M = { v: [], n: [], uv: [], f: [], w: [] };
for (const [part, m] of Object.entries(model)) {
  const base = M.v.length, side = new Map();
  if (part === "Teeth" || part === "Gums") {      // each tooth goes with one jaw: the lower ones reach below the mouth's middle
    const up = m.home.map((_, i) => i), top = i => { while (up[i] !== i) i = up[i]; return i; }, first = {};
    m.home.forEach((h, i) => { if (h in first) up[top(i)] = top(first[h]); else first[h] = i; });
    for (const f of m.f) { up[top(f[1])] = top(f[0]); up[top(f[2])] = top(f[0]); }
    m.v.forEach((v, i) => side.set(top(i), Math.max(side.get(top(i)) || 0, v[1])));
    m.v.forEach((v, i) => side.set("p" + i, side.get(top(i)) > 205 ? "Bip01_BackPack" : "Bip01_Head"));
  }
  m.v.forEach((v, i) => {
    M.v.push(U(v[0], v[1], v[2])); M.n.push(unit([v[3], -v[4], v[5]])); M.uv.push([v[6], v[7]]);
    M.w.push(weights(v, part === "Eyes" ? "Bip01_Head" : side.get("p" + i)));
  });
  for (const f of m.f) M.f.push({ i: f.slice(0, 3).map(i => i + base), n: [f[3], -f[4], f[5]] });
}

// Which way round vanilla's triangles go compared with their normals: +1 or -1
const WINDING = (() => {
  let up = 0, down = 0;
  for (const [a, b, c] of vMesh.f) dot(cross(sub(vMesh.v[b], vMesh.v[a]), sub(vMesh.v[c], vMesh.v[a])), vMesh.normal[a]) > 0 ? up++ : down++;
  if (Math.min(up, down) * 5 > Math.max(up, down)) throw Error(`triangle direction unclear: ${up} / ${down}`);
  return up > down ? 1 : -1;
})();
for (const t of M.f) if (dot(cross(sub(M.v[t.i[1]], M.v[t.i[0]]), sub(M.v[t.i[2]], M.v[t.i[0]])), t.n) * WINDING < 0) t.i.reverse();

const used = new Set(M.w.flatMap(w => Object.keys(w)));
const PROBE = M.v.map((v, i) => i).filter(i => i % 2 === 0 && !Object.keys(M.w[i]).some(n => /Arm|arm|Hand|Finger|Prop|Dress|Clav/.test(n)));   // points that may touch the floor
const place = (D, i) => { const p = [0, 0, 0]; for (const [n, w] of Object.entries(M.w[i])) { const q = at(M.v[i], D[n]); for (let k = 0; k < 3; k++) p[k] += w * q[k]; } return p; };

// ---- writing ----------------------------------------------------------------------------------------------------------------
function write(file, text) { fs.mkdirSync(path.dirname(MEDIA + file), { recursive: true }); fs.writeFileSync(MEDIA + file, text); }
// ---- the void round it (owner, 2026-12-27) -------------------------------------------------------------------------------------
// Soft black flames behind the body (round 2, owner, 2026-12-27: "50% smoother, very sharp"; before that a black skin pulled up into
// spikes): small upright pictures that the shader turns to the camera, sways and fades at every edge. Each hangs on one point of the body.
// Its corners say what they are by their place on the skin: u = 6 + 2 x size + across (0 or 1), v = its own number + 0 at the foot, 0.5 at the tip.
const POOL = { AT: [40 / 2048, 8 / 2048], SIZE: 176 / 2048, HIGH: .03 };        // where on the skin, and how high over the floor in Viewpoint
// The flames once more for Project Viewpoint, which draws only what is on the skin (owner, test VM1, 2027-01-01): real upright pictures that stand out from
// the body, each on the bones of its point, their flames painted into an empty corner of the skin (N side by side). u = 2 more than there: the game's own view leaves them out.
const FINS = { AT: [240 / 2048, 12 / 2048], SIZE: [368 / 2048, 176 / 2048], N: 4, APART: [88, 104, 100, 81], WIDE: [[.27, .35], [.35, .40], [.44, .58], [.37, .48]], FOOT: [.42, .40, .26, .26] };
// The blaze (owner, 2027-01-02: the large flames come from one point in the middle, wide): for the game's own view one picture behind the body that the shader fills (u = 14 to 15). In
// Viewpoint our add-on draws it itself, and the pool too (ThingsintheDark-Addon, java/look): nothing of them is on the body.
// MARK: a white spot on the skin = it burns; the skin without is for the sandbox switch.
const BLAZE = { MARK: [628 / 2048, 48 / 2048] };
BIND.Dummy01 = V.Dummy01.global;
const VOID = (() => {
  const o = model.Outline, key = v => v.slice(0, 3).map(x => x.toFixed(1)).join(), seen = new Map(), all = [], out = { v: [], n: [], uv: [], w: [], f: [] };
  for (const v of o.v) { const k = key(v); if (!seen.has(k)) { seen.set(k, all.length); all.push({ p: v.slice(0, 3), n: [0, 0, 0] }); } const a = all[seen.get(k)]; for (let j = 0; j < 3; j++) a.n[j] -= v[3 + j]; }
  let seed = 11; const rnd = () => (seed = seed * 16807 % 2147483647) / 2147483647, put = [];
  // size 3 on the head, 2 on shoulders and back, 1 on the rest of the trunk, 0 along arms and legs; how far apart they are, in the drawing's pixels
  // three bones at most and the clock's, which doesn't move it (mimic.vert)
  const clocked = w => { const top = Object.entries(w).sort((a, b) => b[1] - a[1]).slice(0, 3), all = top.reduce((s, q) => s + q[1], 0); return { ...Object.fromEntries(top.map(([n, x]) => [n, x / all * .99])), Bip01_DressFront: .01 }; };
  const APART = [140, 168, 176, 146];          // owner, 2027-01-02, twice: fewer and larger, soft like the blaze
  for (const [across, tip] of [[0, 0], [1, 0], [0, .5], [1, .5]]) { out.v.push(rig.MIDDLE); out.n.push([0, 1, 0]); out.uv.push([14 + across, tip]); out.w.push({ Bip01_DressFront02: .99, Bip01_DressFront: .01 }); }
  out.f.push([0, 1, 2], [1, 3, 2], [0, 2, 1], [1, 2, 3]);
  for (const { p, n } of all.map(q => [rnd(), q]).sort((a, b) => a[0] - b[0]).map(q => q[1])) {
    const [x, y, d] = p, back = n[2] / (Math.hypot(...n) || 1), limb = Math.abs(x) > 200 || y > 1000;
    const size = limb ? 0 : y < 200 ? 3 : y < 560 && back > -.3 ? 2 : 1;
    if (put.some(q => q.size === size && Math.hypot(...sub(q.p, p)) < APART[size])) continue;
    put.push({ size, p });
    const o1 = out.v.length, own = Math.floor(rnd() * 64), w = clocked(weights(p));
    for (const [across, tip] of [[0, 0], [1, 0], [0, .5], [1, .5]]) { out.v.push(U(...p)); out.n.push([0, 1, 0]); out.uv.push([6 + 2 * size + across, own + tip]); out.w.push(w); }
    // both ways round, so it shows whichever way the camera stands
    out.f.push([o1, o1 + 1, o1 + 2], [o1 + 1, o1 + 3, o1 + 2], [o1, o1 + 2, o1 + 1], [o1 + 1, o1 + 2, o1 + 3]);
  }
  out.flames = put.length;
  // Viewpoint's flames: a picture's plane holds the way out of the body and the way up, so along the body's edge it faces whoever looks, and in front of
  // the body it is a line. Nothing round the face.
  const near = [];
  for (const { p, n } of all.map(q => [rnd(), q]).sort((a, b) => a[0] - b[0]).map(q => q[1])) {
    const [x, y, d] = p, back = n[2] / (Math.hypot(...n) || 1), limb = Math.abs(x) > 200 || y > 1000, size = limb ? 0 : y < 200 ? 3 : y < 560 && back > -.3 ? 2 : 1;
    if (y > 2120 || y < 330 && Math.abs(x) < 150 && d < -45) continue;
    if (near.some(q => q.size === size && Math.hypot(...sub(q.p, p)) < FINS.APART[size])) continue;
    near.push({ size, p });
    const flat = Math.hypot(n[0], n[2]), turn = rnd() * TAU, o2 = flat > .3 * Math.hypot(...n) ? [n[0] / flat, 0, n[2] / flat] : [Math.cos(turn), 0, Math.sin(turn)];
    const up = unit([o2[0] * .22, 1, o2[2] * .22]), [wide, high] = FINS.WIDE[size], grow = (y > 1440 && Math.abs(x) > 250 ? .55 : .75) + .5 * rnd(), which = Math.floor(rnd() * FINS.N), o1 = out.v.length, w = weights(p), at0 = U(...p);
    const face = unit(cross(o2, up));
    for (const [across, tip] of [[0, 0], [1, 0], [0, 1], [1, 1]]) {
      out.v.push(at0.map((c, k) => c + o2[k] * wide * (across - .44) + up[k] * high * grow * (tip - FINS.FOOT[size])));
      out.n.push(face); out.uv.push([2 + FINS.AT[0] + FINS.SIZE[0] * (which + across) / FINS.N, FINS.AT[1] + FINS.SIZE[1] * (1 - tip)]); out.w.push(w);
    }
    out.f.push([o1, o1 + 1, o1 + 2], [o1 + 1, o1 + 3, o1 + 2], [o1, o1 + 2, o1 + 1], [o1 + 1, o1 + 2, o1 + 3]);
  }
  out.fins = near.length;
  // the pool on the ground under it: a flat square round its feet, u = 4 to 5 and v = 0 to 1 across it; the shader draws the torn edge
  // Project Viewpoint draws it with its own shader, straight from the skin and the bones (owner, 2027-01-01): so its u and v point at a pool painted into
  // an empty corner of the skin (tools/mimic_pool_skin.py), and it hangs on the bone on the ground. On the hips it dipped through the floor.
  const o1 = out.v.length, N = 8, R = 1.3;
  for (let i = 0; i <= N; i++) for (let j = 0; j <= N; j++) { out.v.push([(i / N * 2 - 1) * R, POOL.HIGH, (j / N * 2 - 1) * R]); out.n.push([0, 1, 0]); out.uv.push([4 + POOL.AT[0] + i / N * POOL.SIZE, POOL.AT[1] + j / N * POOL.SIZE]); out.w.push({ Dummy01: .98, Bip01_Pelvis: .01, Bip01_DressFront: .01 }); }          // the second one: how much of the pool shows (make-mimic-probe-moves.js, POOL)
  const pool = [], tri = t => { const up = cross(sub(out.v[t[1]], out.v[t[0]]), sub(out.v[t[2]], out.v[t[0]]))[1] * WINDING; pool.push(up > 0 ? t : t.reverse()); };
  for (let i = 0; i < N; i++) for (let j = 0; j < N; j++) { const a = o1 + i * (N + 1) + j; tri([a, a + 1, a + N + 1]); tri([a + 1, a + N + 2, a + N + 1]); }
  out.f = pool.concat(out.f);
  return out;
})();
const BODY_POINTS = M.v.length, join = k => M[k].concat(VOID[k]);
write(FILES.body, refit(vanillaBody, { v: join("v"), n: join("n"), uv: join("uv"), w: join("w"), f: M.f.map(t => t.i).concat(VOID.f.map(t => t.map(i => i + BODY_POINTS))) }, BIND));
write(FILES.dead, refit(vanillaBody, { v: M.v, n: M.n, uv: M.uv, w: M.w, f: M.f.map(t => t.i) }, BIND));
for (const k of ["vert", "frag"]) write(FILES[k], fs.readFileSync(__dirname + "/shaders/mimic." + k, "utf8").replace(/\r\n/g, "\n").replace("PELVIS", J.Bip01_Pelvis.map(x => x.toFixed(5)).join(", ")).replace("POOL_AT", `vec2(${POOL.AT.map(x => x.toFixed(8)).join(", ")})`).replace("POOL_SIZE", POOL.SIZE.toFixed(8)).replace("BLAZE_MARK", `vec2(${BLAZE.MARK.map(x => x.toFixed(8)).join(", ")})`));

// the clip files only need the skeleton: one tiny triangle per bone as their mesh
const crumbs = { v: [], n: [], uv: [], f: [], w: [] };
for (const n of used) { const o = crumbs.v.length; for (const d of [[0, 0, 0], [.002, 0, 0], [0, .002, 0]]) { crumbs.v.push(J[n].map((x, i) => x + d[i])); crumbs.n.push([0, 0, -1]); crumbs.uv.push([.5, .5]); crumbs.w.push({ [n]: 1 }); } crumbs.f.push([o, o + 1, o + 2]); }
{ const o = 1e-4; write(FILES.none, refit(vanillaBody, { ...crumbs, v: crumbs.v.map((p, i) => crumbs.v[i - i % 3].map((x, k) => x + (p[k] - x) * o / .002)) }, BIND)); }          // a speck of a tenth of a millimetre on every bone
const report = [];
for (const [key, spec] of Object.entries(CLIPS)) {
  const text = fs.readFileSync(GAME + "anims_X/" + spec.from + ".x", "utf8"), c = clip(text), F = frames(text), many = spec.repeat || 1, tracks = {};
  const h = spec.hand, roll = {};
  const step = spec.step || (spec.fine ? 80 : 160), count = Math.round(c.end / step), order = Object.keys(F).filter(n => n !== "Body" && !/Nub$/.test(n));
  let lowV = 9, lift = [9, -9];
  for (let k = 0; k <= count * many; k++) {
    const inside = k === count * many ? count : k % count, t = Math.min(c.end, inside * step), u = k / (count * many), G = pose(c, F, t);
    const { N, D } = carry(G, spec.jaw(u), o => spec.curl(u, o), spec.look || 0, h ? h.s : "");
    // stand as high over the floor as vanilla's zombie does in the same moment
    const floorV = Math.min(...skinned(vMesh, G).map(p => p[1])), floorM = Math.min(...PROBE.map(i => place(D, i)[1])), up = floorV - floorM;
    lowV = Math.min(lowV, floorV); lift = [Math.min(lift[0], up), Math.max(lift[1], up)];
    for (const n in N) N[n] = [...N[n].slice(0, 13), N[n][13] + up, ...N[n].slice(14)];
    if (h) {
      const g = h.g(u), B = n => N[`Bip01_${h.s}_${n}`], A = pos(B("UpperArm")), W = pos(B("Hand")), low = .045 + Math.max(0, W[1] - .045), e = unit(sub(pos(B("Forearm")), A));
      const aim = W.map((x, i) => (i === 1 ? low : x) * (1 - g) + h.at[i] * g), pole = e.map((x, i) => x * (1 - g) + unit(h.elbow)[i] * g), H = mul(inverse(basis([0, -1, 0], [0, 0, 1])), basis(unit(h.f), h.m)), was = { ...N }, from = roll[h.s];
      // neither the elbow nor the fingertips go through the floor: the elbow turns up, the wrist comes up, as little as needed
      const tryOut = (lift, turn) => { Object.assign(N, was); roll[h.s] = from; reach(N, h.s, [aim[0], aim[1] + lift, aim[2]], [pole[0], pole[1] + turn, pole[2]], H, g, roll);
        const tip = pos(N[TIPS[h.s]]).map((x, i) => 2 * x - pos(N[MIDS[h.s]])[i]); return { elbow: pos(B("Forearm"))[1] - .035, tip: Math.min(tip[1] - .012, pos(N[TIPS[h.s]])[1] - .016, pos(N[MIDS[h.s]])[1] - .02) }; };
      let turn = 0, lift = 0; for (let n = 0; n < 12; n++) { const r = tryOut(lift, turn); if (r.tip < 0) lift -= r.tip; if (r.elbow < 0) turn += Math.max(.05, -r.elbow * 6); }
      tryOut(lift, turn);
      if (h.feet) h.feet(u, N);
    }
    N.Bip01 = mul(turnOnly(G.Bip01), move(pos(N.Bip01_Pelvis)));
    // A corpse that keeps the pose it died in is measured by the game without this bone, but with turns of its own: x, y, z become
    // -x, z, y, counted from where the pelvis would be without either. With those very turns in this bone, and this place, what it
    // measures is the body as it lies (tests DD3 of batches 21 and 22; tools/sim/corpse.sh repeats the measuring).
    if (key === "Death") { const P = pos(N.Bip01_Pelvis); N.Dummy01 = [-1, 0, 0, 0, 0, 0, 1, 0, 0, 1, 0, 0, P[0] / 2, P[1], 0, 1];
      // Head towards the top of the screen it was still cut (test DD3 of batch 23): only 31 dots were free there. The picture is as high as the
      // bones need, so two that hold nothing of this body (a skirt's) go straight up and down: the full height from every side.
      N.Bip01_DressFront = move([P[0], P[1] + .62, P[2]]); N.Bip01_DressFront02 = move([P[0], P[1] - .62, P[2]]); }
    else { N.Bip01_DressFront = rig.clockBone(N, u, count * many * step / 4800); N.Bip01_DressFront02 = rig.fireBone(N); }          // the clock of the fire, and where the blaze comes from
    for (const n of order) {
      const p = F[n].parent, global = N[n] || G[n], parent = p && (N[p] || G[p]), local = parent ? mul(global, inverse(parent)) : global;
      let q = toQuat(FLIP(local)); const tr = tracks[n] = tracks[n] || { R: [], T: [] };
      if (tr.R.length && tr.R[tr.R.length - 1][1].reduce((s, x, i) => s + x * q[i], 0) < 0) q = q.map(x => -x);
      tr.R.push([k * step, q]); tr.T.push([k * step, pos(local)]);
    }
  }
  const end = count * many * step, keys = (type, name, a) => `  AnimationKey ${name} {\n   ${type};\n   ${a.length};\n` + a.map(([t, v], i) => `   ${t};${v.length};${v.map(n6).join(",")};;${i < a.length - 1 ? "," : ";"}`).join("\n") + "\n  }\n";
  const still = a => a.every(([, v]) => v.every((x, i) => Math.abs(x - a[0][1][i]) < 1e-6)) ? [a[0], a[a.length - 1]] : a;
  const base = refit(text, crumbs, BIND);
  write(FILES["clip" + key], base.slice(0, base.search(/^AnimationSet /m)) + `AnimationSet FMGTitDMimicProbe_${key} {\n` + order.map(n => ` Animation {\n  { ${n} }\n\n${keys(0, "R", still(tracks[n].R))}\n${keys(1, "S", [[0, [1, 1, 1]], [end, [1, 1, 1]]])}\n${keys(2, "T", still(tracks[n].T))} }\n`).join("\n") + "}\n");
  report.push(`${key} ${(end / 4800).toFixed(2)} s`);
}

fs.mkdirSync(path.dirname(MEDIA + FILES.skin), { recursive: true });
{ const used = mesh => mesh.uv.every(([u, v]) => u > POOL.AT[0] + POOL.SIZE + .003 || u < POOL.AT[0] - .003 || v > POOL.AT[1] + POOL.SIZE + .003); if (!used(M)) throw Error("the body uses the corner of the skin where the pool goes");
  const [u0, v0] = FINS.AT, [w, h] = FINS.SIZE; if (M.uv.some(([u, v]) => u > u0 - .003 && u < u0 + w + .003 && v > v0 - .003 && v < v0 + h + .003)) throw Error("the body uses the corner of the skin where the flames go");
  if (M.uv.some(([u, v]) => Math.abs(u - BLAZE.MARK[0]) < 18 / 2048 && v < 66 / 2048)) throw Error("the body uses the spots of the blaze"); }
require("child_process").execFileSync("py", [__dirname + "/mimic_pool_skin.py", ROOT + "content/sprites/mimic_skin_blood2.png", MEDIA + FILES.skin, ...POOL.AT, POOL.SIZE, ...FINS.AT, ...FINS.SIZE, FINS.N, MEDIA + FILES.live, ...BLAZE.MARK, MEDIA + FILES.calm].map(String));
for (const k in FILES) if (/^icon_/.test(k)) { fs.mkdirSync(path.dirname(MEDIA + FILES[k]), { recursive: true }); fs.copyFileSync(ROOT + "content/sprites/" + k + ".png", MEDIA + FILES[k]); }
for (const f of fs.existsSync(MEDIA + VOIDS) ? fs.readdirSync(MEDIA + VOIDS) : []) fs.unlinkSync(MEDIA + VOIDS + f);
require("child_process").execFileSync("py", [__dirname + "/mimic_void.py", MEDIA + VOIDS]);
require("child_process").execFileSync("py", [__dirname + "/mimic_flames.py", MEDIA + VOIDS]);
for (const [file, name, guid, mesh, skin] of [[FILES.clothing, NAME, GUID, NAME, FILES.skin], [FILES.deadClothing, DEAD, GUID_DEAD, DEAD, FILES.skin], [FILES.liveClothing, LIVE, GUID_LIVE, NAME, FILES.live], [FILES.liveThinClothing, LIVE_THIN, GUID_LIVE_THIN, "", FILES.live], [FILES.calmClothing, CALM, GUID_CALM, NAME, FILES.calm], [FILES.noneClothing, NONE, GUID_NONE, NONE, FILES.skin]]) write(file, `<?xml version="1.0" encoding="utf-8"?>
<clothingItem>
	<m_MaleModel>${mesh ? "Skinned/fmg_titd_mimicprobe/" + mesh : THIN_MESH}</m_MaleModel>
	<m_FemaleModel>${mesh ? "Skinned/fmg_titd_mimicprobe/" + mesh : THIN_MESH}</m_FemaleModel>
	<m_GUID>${guid}</m_GUID>
	<m_Static>false</m_Static>
	<m_AllowRandomHue>false</m_AllowRandomHue>
	<m_AllowRandomTint>false</m_AllowRandomTint>
	<m_AttachBone></m_AttachBone>
	<m_Shader>${SHADER}</m_Shader>
${[...Array(16).keys()].map(i => `	<m_Masks>${i}</m_Masks>`).join("\n")}
	<textureChoices>${skin.replace(/^textures\/|\.png$/g, "")}</textureChoices>
</clothingItem>
`);
write(FILES.guid, `<?xml version="1.0" encoding="utf-8"?>
<fileGuidTable>
${[[NAME, GUID], [DEAD, GUID_DEAD], [LIVE, GUID_LIVE], [LIVE_THIN, GUID_LIVE_THIN], [CALM, GUID_CALM], [NONE, GUID_NONE]].map(([n, g]) => `	<files>
		<path>media/clothing/clothingItems/${n}.xml</path>
		<guid>${g}</guid>
	</files>
`).join("")}${others}</fileGuidTable>
`);
write(FILES.item, `/* The Mimic (RM-24). The hidden item that carries the Mimic's body.
   Never base:zeddmg: the game dresses its own zombies in anything from there at random (test of 2026-12-27). */
module Base
{
${[NAME, DEAD, LIVE, LIVE_THIN, CALM, NONE].map(n => `	item ${n}
	{
		ItemType = base:clothing,
		DisplayCategory = Hidden,
		ClothingItem = ${n},
		BodyLocation = base:wound,
		Weight = 0.0,
		WorldRender = false,
		hidden = true,
		CanHaveHoles = false,
		Tags = base:noragdoll,
	}`).join("\n")}
}
`);

// ---- check, from the files as written ---------------------------------------------------------------------------------------
let bad = 0;
const check = (ok, what) => { if (!ok) { bad++; console.error("FAIL " + what); } };
const near = (a, b, e) => Math.abs(a - b) <= e, bodyText = fs.readFileSync(MEDIA + FILES.body, "utf8"), mesh = readMesh(bodyText), rest = frames(bodyText);
const G0 = Object.fromEntries(Object.entries(rest).map(([n, b]) => [n, b.global]));
{ const d = readMesh(fs.readFileSync(MEDIA + FILES.dead, "utf8")); check(d.v.length === BODY_POINTS && d.f.length === M.f.length && d.uv.every(t => t[0] < 1.5), "the dead body has flames or misses a part"); }
{ const d = readMesh(fs.readFileSync(MEDIA + FILES.none, "utf8")); let most = 0; for (const t of d.f) for (const i of t) most = Math.max(most, Math.hypot(...sub(d.v[i], d.v[t[0]]))); check(d.f.length > 20 && most < 2e-4, "the body with nothing to see has something to see: " + d.f.length + ", " + most); }
check(Math.max(...skinned(mesh, G0).map((p, i) => Math.hypot(...sub(p, mesh.v[i])))) < 2e-4, "the model changes shape when nothing moves");
const sum = mesh.v.map(() => [0, 0]); for (const b of mesh.bones) b.ids.forEach((id, i) => { sum[id][0] += b.w[i]; sum[id][1]++; });
check(sum.every(s => near(s[0], 1, 1e-4) && s[1] <= 4), "weights");
check(mesh.bones.every(b => V[b.name]), "a bone vanilla's body doesn't have");
check(mesh.v.length === BODY_POINTS + VOID.v.length && mesh.uv.every((t, i) => t[0] > 1.5 === i >= BODY_POINTS), "the void's points");
{ const all = Object.fromEntries(mesh.bones.map(b => [b.name, b])), at = BODY_POINTS + VOID.v.length - 81, sum = mesh.bones.filter(b => b.ids.includes(at)).map(b => b.name).sort().join(); check(sum === "Bip01_DressFront,Bip01_Pelvis,Dummy01" && all.Dummy01.ids.length === 81, "the pool's bones: " + sum); }
check(mesh.uv.filter(t => t[0] > 1.5 && t[0] < 3.5).length === VOID.fins * 4 && VOID.fins > 80, "the flames for Viewpoint");
const wrong = mesh.f.slice(0, M.f.length).filter(([a, b, c], i) => dot(cross(sub(mesh.v[b], mesh.v[a]), sub(mesh.v[c], mesh.v[a])), M.f[i].n) * WINDING < -1e-9).length;
check(wrong === 0, wrong + " triangles the wrong way round");
const len = (G, a, b) => Math.hypot(...sub(pos(G[a]), pos(G[b])));
for (const [key, spec] of Object.entries(CLIPS)) {
  const text = fs.readFileSync(MEDIA + FILES["clip" + key], "utf8"), src = fs.readFileSync(GAME + "anims_X/" + spec.from + ".x", "utf8"), c = clip(text), F = frames(text), cv = clip(src), Fv = frames(src);
  check((text.match(/\{/g) || []).length === (text.match(/\}/g) || []).length, "brackets in " + key);
  let last = null, jump = 0;
  for (let t = 0; t <= c.end; t += c.end / 12) {
    const G = pose(c, F, t), v = skinned(mesh, G), g = pose(cv, Fv, t % cv.end || (t ? cv.end : 0));
    for (const [n, p] of Object.entries(CARRY)) check(near(len(G, n, p), Math.hypot(...sub(J[n], J[p])), 2e-3), `${key}: length ${n}`);
    check(near(len(G, "Bip01_BackPack", "Bip01_Head"), Math.hypot(...sub(J.Bip01_BackPack, J.Bip01_Head)), 2e-3), key + ": jaw off the head");
    for (const s of "LR") check(near(len(G, TIPS[s], MIDS[s]), Math.hypot(...sub(J[TIPS[s]], J[MIDS[s]])), 2e-3) && near(len(G, MIDS[s], `Bip01_${s}_Finger1`), Math.hypot(...sub(J[MIDS[s]], J[`Bip01_${s}_Finger1`])), 2e-3), key + ": fingertips off the fingers");
    check(v.flat().every(Number.isFinite), key + ": numbers");
  }
}
// The picture the game makes of the corpse: all of the body has to be inside, whichever way it lies.
if (!bad) { const r = require("child_process").spawnSync("bash", ["tools/sim/corpse.sh"], { cwd: ROOT, encoding: "utf8" }); check(r.status === 0, "the dead body:\n" + r.stdout + r.stderr); }
if (bad) process.exit(1);
console.log(`Mimic body: ${mesh.v.length} points, ${mesh.f.length} triangles (${VOID.flames} flames, ${VOID.fins} for Viewpoint), ${mesh.bones.length} bones, winding ${WINDING}, vanilla mesh ${TALL.toFixed(3)} tall, steps ${LEGS.toFixed(2)}x as long; ${report.join(", ")}`);
