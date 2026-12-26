// The Mimic's true form for the game (RM-24, RM-27): puts a skeleton with vanilla's bone names into the approved model
// (tools/mimic_model.py, exported by tools/mimic_export.py) and turns vanilla's zombie clips into clips for that long body.
// Every clip stores where each bone sits, so the long body needs its own copies. Bones the Mimic has no use for do extra
// work: BackPack is the jaw, Prop1 / Prop2 (held items) are the outer halves of the right / left fingers.
// Needs content/blender/mimic_mesh.json and content/sprites/mimic_skin.png (not in the repo). Its big outputs (body, skin,
// clips) are git-ignored: run this again after a fresh checkout. Still test code: every file has "mimicprobe" in its name
// except common/media/fileGuidTable.xml.
//   node tools/make-mimic-probe-body.js                write (and check)
//   node tools/make-mimic-probe-body.js --remove       delete everything it wrote
//   node tools/make-mimic-probe-body.js --poses <json> read the written files back and save posed frames (mimic_preview.py)
const fs = require("fs"), path = require("path");
const GAME = (process.env.PZ_DIR || "D:/SteamLibrary/steamapps/common/ProjectZomboid") + "/media/";
const ROOT = path.join(__dirname, "../"), MEDIA = ROOT + "FMGThingsInTheDark/common/media/";
const NAME = "FMGTitDMimicProbeBody", GUID = "6b0f5a52-7c1e-4d0b-9a35-1f4d5c0e7a11";
const TAU = Math.PI * 2, wave = (u, n = 1) => 0.5 - 0.5 * Math.cos(TAU * n * u);
const ramp = (u, rows) => { let i = 0; while (i < rows.length - 2 && u > rows[i + 1][0]) i++; const [a, b] = [rows[i], rows[i + 1]]; return a[1] + (b[1] - a[1]) * S(u, a[0], b[0]); };
function S(v, a, b) { const t = Math.min(1, Math.max(0, (v - a) / (b - a))); return t * t * (3 - 2 * t); }
// clip: from, times it repeats (for slow movements of jaw and fingers), and per moment u (0-1) in degrees: how far the jaw is
// closed (0 = wide open as drawn), bend at the knuckles, bend halfway down the fingers, bend of the thumb. o: 0 left, .5 right hand.
// look: how far it lifts its head from where vanilla's zombie looks
const CLIPS = {
  Death: { fine: true, from: "Zombie/Zombie_Death", jaw: u => ramp(u, [[0, 0], [.35, 2], [1, 20]]), curl: u => [8 + 6 * u, 45 - 20 * u, 10] },
  Idle: { look: 58, from: "Zombie/Zombie_Idle", repeat: 4, jaw: u => 16 * wave(u), curl: (u, o) => [8 + 14 * wave(u + o), 16 + 30 * wave(u + o + .15), 6 + 14 * wave(u + o)] },
  Walk: { look: 44, from: "Zombie/Zombie_Walk", repeat: 2, jaw: u => 4 + 18 * wave(u), curl: (u, o) => [10 + 10 * wave(u + o), 24 + 20 * wave(u + o + .15), 12] },
  Run: { look: 26, from: "Zombie/Zombie_Sprint", jaw: u => 5 * wave(u, 2), curl: (u, o) => [24 + 8 * wave(u + o), 50 + 8 * wave(u + o), 24] },
  Choke: { from: "Zombie/Zombie_IdleEating_OnKnees", jaw: u => 14 * wave(u, 4), curl: u => [26 + 4 * wave(u, 4), 52 + 6 * wave(u, 4), 30] },
  Lunge: { look: 14, fine: true, from: "Zombie/Zombie_Lunge", jaw: u => ramp(u, [[0, 18], [.35, 0], [.6, 0], [.75, 30], [1, 8]]), curl: u => { const g = S(u, .5, .8); return [-6 + 34 * g, 12 + 44 * g, 28 * g]; } },
};
const FILES = {
  body: "models_X/Skinned/fmg_titd_mimicprobe/" + NAME + ".x",
  skin: "textures/fmg_titd_mimicprobe/FMGTitDMimicProbeSkin.png",
  clothing: "clothing/clothingItems/" + NAME + ".xml",
  item: "scripts/fmg_titd_mimicprobe_items.txt",
  guid: "fileGuidTable.xml",
};
for (const k of Object.keys(CLIPS)) FILES["clip" + k] = "anims_X/fmg_titd_mimicprobe/FMGTitDMimicProbe_" + k + ".x";

// ---- matrices as in the files: 16 numbers, a row at a time; a point is a row, so global = local x parent -------------------
const mul = (a, b) => { const o = new Array(16); for (let r = 0; r < 4; r++) for (let c = 0; c < 4; c++) o[r * 4 + c] = a[r * 4] * b[c] + a[r * 4 + 1] * b[4 + c] + a[r * 4 + 2] * b[8 + c] + a[r * 4 + 3] * b[12 + c]; return o; };
const ID = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
const move = t => [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, ...t, 1];
const turnOnly = m => [m[0], m[1], m[2], 0, m[4], m[5], m[6], 0, m[8], m[9], m[10], 0, 0, 0, 0, 1];
const pos = m => m.slice(12, 15);
const at = (p, m) => [0, 1, 2].map(c => p[0] * m[c] + p[1] * m[4 + c] + p[2] * m[8 + c] + m[12 + c]);
function inverse(m) {          // rotation + place only
  const r = [m[0], m[4], m[8], 0, m[1], m[5], m[9], 0, m[2], m[6], m[10], 0], t = pos(m);
  return [...r, ...[0, 1, 2].map(c => -(t[0] * r[c] + t[1] * r[4 + c] + t[2] * r[8 + c])), 1];
}
const sub = (a, b) => a.map((x, i) => x - b[i]), dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const unit = a => { const l = Math.hypot(...a); return a.map(x => x / l); };
function around(axis, deg) {   // turn about an axis (row form)
  const [x, y, z] = unit(axis), a = deg * Math.PI / 180, c = Math.cos(a), s = Math.sin(a), t = 1 - c;
  return [t * x * x + c, t * x * y + s * z, t * x * z - s * y, 0, t * x * y - s * z, t * y * y + c, t * y * z + s * x, 0, t * x * z + s * y, t * y * z - s * x, t * z * z + c, 0, 0, 0, 0, 1];
}
const swing = (a, b) => { a = unit(a); b = unit(b); const n = cross(a, b), l = Math.hypot(...n); return l < 1e-6 ? ID : around(n, Math.atan2(l, dot(a, b)) * 180 / Math.PI); };
const basis = (a, b) => { const x = unit(a), z = unit(cross(a, b)), y = cross(z, x); return [...x, 0, ...y, 0, ...z, 0, 0, 0, 0, 1]; };
function fromQuat([w, x, y, z]) {
  const l = Math.hypot(w, x, y, z); w /= l; x /= l; y /= l; z /= l;
  return [1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y), 0, 2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x), 0, 2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y), 0, 0, 0, 0, 1];
}
function toQuat(m) {
  const [a, b, c, , d, e, f, , g, h, i] = m, t = a + e + i;
  let q;
  if (t > 0) { const s = Math.sqrt(t + 1) * 2; q = [s / 4, (f - h) / s, (g - c) / s, (b - d) / s]; }
  else if (a > e && a > i) { const s = Math.sqrt(1 + a - e - i) * 2; q = [(f - h) / s, s / 4, (b + d) / s, (g + c) / s]; }
  else if (e > i) { const s = Math.sqrt(1 + e - a - i) * 2; q = [(g - c) / s, (b + d) / s, s / 4, (f + h) / s]; }
  else { const s = Math.sqrt(1 + i - a - e) * 2; q = [(b - d) / s, (g + c) / s, (f + h) / s, s / 4]; }
  return unit(q);
}
const n6 = v => (Math.abs(v) < 5e-7 ? 0 : v).toFixed(6);

// ---- reading .x files -------------------------------------------------------------------------------------------------------
const FLIP = m => { const r = inverse(turnOnly(m)); return r; };     // the key's turn is stored the other way round
function frames(text) {        // name -> { parent, local, global }, in file order
  const out = {}, stack = [];
  let depth = 0, wait = null;
  for (const line of text.split(/\r?\n/)) {
    const f = line.match(/^\s*Frame (\S+) \{/);
    if (f) { const p = stack.length ? stack[stack.length - 1].name : null; stack.push({ name: f[1], depth }); out[f[1]] = { parent: p }; }
    if (/FrameTransformMatrix \{/.test(line) && stack.length) wait = stack[stack.length - 1].name;
    else if (wait && /\d/.test(line)) {
      const m = line.match(/-?\d+\.\d+/g).map(Number), b = out[wait];
      if (m.length !== 16) throw Error("odd matrix at " + wait);
      b.local = m; b.global = b.parent ? mul(m, out[b.parent].global) : m; wait = null;
    }
    depth += (line.match(/\{/g) || []).length - (line.match(/\}/g) || []).length;
    while (stack.length && depth <= stack[stack.length - 1].depth) stack.pop();
  }
  return out;
}
function clip(text) {          // { end, times, bones: name -> { R, T } }, keys [tick, numbers]
  const bones = {}; let bone, part, end = 0; const times = new Set();
  for (const line of text.slice(text.search(/^AnimationSet /m)).split(/\r?\n/)) {
    let m;
    if ((m = line.match(/^\s*\{ (\S+) \}/))) bones[bone = m[1]] = { R: [], T: [] };
    else if ((m = line.match(/^\s*AnimationKey (\S+) \{/))) part = m[1];
    else if (part !== "S" && (m = line.match(/^\s*(\d+);\d;([^;]+);;/))) { const t = +m[1]; bones[bone][part].push([t, m[2].split(",").map(Number)]); times.add(t); end = Math.max(end, t); }
  }
  return { end, times: [...times].sort((a, b) => a - b), bones };
}
function sample(keys, t, turn) {
  let i = 0; while (i < keys.length - 2 && keys[i + 1][0] <= t) i++;
  const a = keys[i], b = keys[Math.min(i + 1, keys.length - 1)], f = b[0] === a[0] ? 0 : Math.min(1, Math.max(0, (t - a[0]) / (b[0] - a[0])));
  const s = turn && a[1].reduce((n, x, k) => n + x * b[1][k], 0) < 0 ? -1 : 1;
  return a[1].map((x, k) => x + (s * b[1][k] - x) * f);
}
function pose(c, F, t) {       // every bone's global matrix at a moment
  const G = {};
  for (const [n, b] of Object.entries(F)) {
    const k = c.bones[n];
    let l = b.local;
    if (k && k.R.length) { l = FLIP(fromQuat(sample(k.R, t, true))); const p = sample(k.T, t); l[12] = p[0]; l[13] = p[1]; l[14] = p[2]; }
    G[n] = b.parent && G[b.parent] ? mul(l, G[b.parent]) : l;
  }
  return G;
}
function readMesh(text) {      // points, normals, uv, triangles, weights per bone
  const from = text.indexOf("Mesh Body {") + 11, list = s => s.split(/[;,\s]+/).filter(Boolean).map(Number);
  const nAt = text.indexOf("MeshNormals {", from), a = list(text.slice(from, nAt)), n = a[0], v = [], f = [];
  for (let i = 0; i < n; i++) v.push(a.slice(1 + i * 3, 4 + i * 3));
  for (let i = 0, p = 2 + n * 3; i < a[1 + n * 3]; i++) { const k = a[p]; for (let j = 2; j < k; j++) f.push([a[p + 1], a[p + j], a[p + j + 1]]); p += k + 1; }
  const nn = list(text.slice(nAt + 13, text.indexOf("}", nAt))), normal = v.map((_, i) => nn.slice(1 + i * 3, 4 + i * 3));
  const uAt = text.indexOf("{", text.indexOf("MeshTextureCoords", from)) + 1, uu = list(text.slice(uAt, text.indexOf("}", uAt))), uv = v.map((_, i) => uu.slice(1 + i * 2, 3 + i * 2));
  const bones = [...text.slice(from).matchAll(/SkinWeights \{\s*"([^"]+)";([\s\S]*?)\}/g)].map(m => { const w = list(m[2]), c = w[0]; return { name: m[1], ids: w.slice(1, 1 + c), w: w.slice(1 + c, 1 + 2 * c), inv: w.slice(1 + 2 * c, 17 + 2 * c) }; });
  return { v, f, normal, uv, bones };
}
function skinned(mesh, G) {
  const out = mesh.v.map(() => [0, 0, 0]);
  for (const b of mesh.bones) { const m = mul(b.inv, G[b.name]); b.ids.forEach((id, i) => { const p = at(mesh.v[id], m); for (let k = 0; k < 3; k++) out[id][k] += b.w[i] * p[k]; }); }
  return out;
}

// ---- --poses: what the game will draw, from the written files --------------------------------------------------------------
if (process.argv.includes("--poses")) {
  const theirs = process.argv.includes("--vanilla"), file = theirs ? GAME + "models_X/Skinned/MaleBody.x" : MEDIA + FILES.body;
  const mesh = readMesh(fs.readFileSync(file, "utf8")), out = { f: mesh.f, uv: mesh.uv, poses: [] };
  for (const [k, n] of Object.entries({ Idle: 5, Walk: 6, Run: 5, Lunge: 6, Choke: 3, Death: 5 })) {
    const t = fs.readFileSync(theirs ? GAME + "anims_X/" + CLIPS[k].from + ".x" : MEDIA + FILES["clip" + k], "utf8"), c = clip(t), F = frames(t);
    const end = theirs ? c.end * (CLIPS[k].repeat || 1) : c.end;
    for (let i = 0; i < n; i++) out.poses.push({ name: k + " " + i, v: skinned(mesh, pose(c, F, k === "Death" || k === "Lunge" ? end * i / (n - 1) : end * i / n % c.end)).map(p => p.map(x => +x.toFixed(4))) });
  }
  fs.writeFileSync(process.argv[process.argv.indexOf("--poses") + 1], JSON.stringify(out));
  process.exit(0);
}

for (const f of Object.values(FILES)) if (fs.existsSync(MEDIA + f)) fs.unlinkSync(MEDIA + f);
for (const d of ["models_X/Skinned/fmg_titd_mimicprobe", "models_X/Skinned", "models_X", "anims_X/fmg_titd_mimicprobe", "anims_X", "textures/fmg_titd_mimicprobe", "clothing/clothingItems", "clothing"])
  if (fs.existsSync(MEDIA + d) && !fs.readdirSync(MEDIA + d).length) fs.rmdirSync(MEDIA + d);
if (process.argv.includes("--remove")) { console.log("Mimic test body removed"); process.exit(0); }

// ---- the skeleton in the model, in drawing pixels (x to its left, y down, depth) ---------------------------------------------
const vanillaBody = fs.readFileSync(GAME + "models_X/Skinned/MaleBody.x", "utf8"), V = frames(vanillaBody), vMesh = readMesh(vanillaBody);
const TALL = Math.max(...vMesh.v.map(p => p[1])) - Math.min(...vMesh.v.map(p => p[1]));
const PX = TALL / 1.8 * 2.35 / 2234;           // beside a player of 1.8 m
const U = (x, y, d) => [x * PX, (2200 - y) * PX, d * PX];
const J = { Bip01: [0, 1010, 28], Bip01_Pelvis: [0, 1010, 28], Bip01_Spine: [0, 900, 26], Bip01_Spine1: [0, 620, 5], Bip01_Neck: [0, 270, 20], Bip01_Head: [0, 215, -20], Bip01_BackPack: [0, 167, -50] };
const SIDE = { Clavicle: [40, 300, 10], UpperArm: [215, 320, 26], Forearm: [304, 955, 37], Hand: [358, 1425, 11], Finger1: [366, 1522, 10], Finger0: [340, 1455, 4], Tips: [368, 1640, 2], Thigh: [80, 1010, 20], Calf: [104, 1490, 2], Foot: [100, 2105, 12], Toe0: [114, 2180, -95] };
const TIPS = { L: "Bip01_Prop2", R: "Bip01_Prop1" };
for (const [n, p] of Object.entries(SIDE)) for (const s of "LR") J[n === "Tips" ? TIPS[s] : `Bip01_${s}_${n}`] = [s === "L" ? p[0] : -p[0], p[1], p[2]];
for (const n in J) J[n] = U(...J[n]);
// which bone really carries which (the files hang the thighs on the spine)
const CARRY = { Bip01_Spine: "Bip01_Pelvis", Bip01_Spine1: "Bip01_Spine", Bip01_Neck: "Bip01_Spine1", Bip01_Head: "Bip01_Neck" };
for (const s of "LR") for (const [a, b] of [["Clavicle", "Bip01_Spine1"], ["UpperArm", "Clavicle"], ["Forearm", "UpperArm"], ["Hand", "Forearm"], ["Finger0", "Hand"], ["Finger1", "Hand"], ["Thigh", "Bip01_Pelvis"], ["Calf", "Thigh"], ["Foot", "Calf"], ["Toe0", "Foot"]])
  CARRY[`Bip01_${s}_${a}`] = b.startsWith("Bip01") ? b : `Bip01_${s}_${b}`;

// ---- weights: who moves which point -----------------------------------------------------------------------------------------
const line = (rows, k) => { let i = 0; while (i < rows.length - 2 && k > rows[i + 1][0]) i++; const [a, b] = [rows[i], rows[i + 1]], f = Math.min(1, Math.max(0, (k - a[0]) / (b[0] - a[0]))); return a.slice(1).map((x, j) => x + (b[j + 1] - x) * f); };
function weights([x, y, d], forced) {
  if (forced) return { [forced]: 1 };
  const s = x >= 0 ? "L" : "R", ax = Math.abs(x), w = {}, put = (n, v) => { if (v > 1e-4) w[n] = (w[n] || 0) + v; };
  const B = n => `Bip01_${s}_${n}`;
  const [in_, out] = line([[290, 140, 250], [400, 168, 226], [480, 184, 203], [600, 180, 200]], y);
  const arm = S(ax, in_, out), rest = 1 - arm;
  if (arm > 0) {
    const elbow = S(y, 905, 1005), wrist = S(y, 1385, 1460), knuckle = S(y, 1492, 1550), half = S(y, 1605, 1680);
    const edge = line([[1455, 336, 344], [1510, 323, 331], [1600, 314, 322], [1660, 310, 318]], y), thumb = y > 1445 && y < 1672 ? S(y, 1450, 1500) * (1 - S(ax, ...edge)) : 0;
    put(B("UpperArm"), arm * (1 - elbow)); put(B("Forearm"), arm * elbow * (1 - wrist));
    const hand = arm * elbow * wrist;
    put(B("Finger0"), hand * thumb); put(B("Hand"), hand * (1 - thumb) * (1 - knuckle));
    put(B("Finger1"), hand * (1 - thumb) * knuckle * (1 - half)); put(TIPS[s], hand * (1 - thumb) * knuckle * half);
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

// ---- how each bone sits: matched to vanilla's standing player, so vanilla's turns can be used as they are ----------------------
const standText = fs.readFileSync(GAME + "anims_X/Bob/Bob_Idle.x", "utf8"), stand = pose(clip(standText), frames(standText), 0);
const snap = m => { const o = turnOnly(m).slice(), out = ID.slice(); for (let r = 0; r < 3; r++) { const row = o.slice(r * 4, r * 4 + 3), k = row.map(Math.abs).indexOf(Math.max(...row.map(Math.abs))); for (let c = 0; c < 3; c++) out[r * 4 + c] = c === k ? Math.sign(row[k]) : 0; } return out; };
const BIND = {};              // bone -> global matrix in the model
const seat = (n, turn) => { BIND[n] = mul(turn, move(J[n])); };
for (const n of ["Bip01_Pelvis", "Bip01_Spine", "Bip01_Spine1", "Bip01_Neck", "Bip01_Head"]) seat(n, snap(stand[n]));
for (const s of "LR") {
  const B = n => `Bip01_${s}_${n}`, dirV = (a, b) => sub(pos(stand[b]), pos(stand[a])), dirM = (a, b) => sub(J[b], J[a]);
  const fit = (n, next) => mul(turnOnly(stand[n]), swing(dirV(n, next), dirM(n, next)));
  seat(B("Clavicle"), fit(B("Clavicle"), B("UpperArm"))); seat(B("UpperArm"), fit(B("UpperArm"), B("Forearm")));
  seat(B("Thigh"), fit(B("Thigh"), B("Calf"))); seat(B("Calf"), fit(B("Calf"), B("Foot")));
  // the drawing's hand hangs with its back to the front, vanilla's with the thumb there: turn it, the forearm takes half of it
  const thumbV = sub(pos(stand[B("Finger0")]), pos(stand[B("Hand")])), fingerV = dirV(B("Hand"), B("Finger1"));
  const hand = mul(inverse(basis(fingerV, thumbV)), basis(dirM(B("Hand"), B("Finger1")), [s === "L" ? -1 : 1, 0, 0]));
  for (const n of ["Hand", "Finger0", "Finger1"]) seat(B(n), mul(turnOnly(stand[B(n)]), hand));
  seat(B("Forearm"), mul(fit(B("Forearm"), B("Hand")), around(dirM(B("Forearm"), B("Hand")), s === "L" ? HALF() : -HALF())));
  function HALF() { return 45; }
  // feet stand flat in both: only turned to where the Mimic's point
  const yaw = v => [v[0], 0, v[2]], flat = swing(yaw(dirV(B("Foot"), B("Toe0"))), yaw(dirM(B("Foot"), B("Toe0"))));
  seat(B("Foot"), mul(turnOnly(stand[B("Foot")]), flat)); seat(B("Toe0"), mul(turnOnly(stand[B("Toe0")]), flat));
  seat(TIPS[s], turnOnly(BIND[B("Finger1")]));
}
seat("Bip01_BackPack", turnOnly(BIND.Bip01_Head));
seat("Bip01", snap(stand.Bip01));

const used = new Set(M.w.flatMap(w => Object.keys(w)));
const LEGS = (J.Bip01_Pelvis[1] - 0) / (pos(stand.Bip01_Pelvis)[1]);     // how much longer its steps are
const PROBE = M.v.map((v, i) => i).filter(i => i % 2 === 0 && !Object.keys(M.w[i]).some(n => /Arm|arm|Hand|Finger|Prop|Clav/.test(n)));   // points that may touch the floor
const place = (D, i) => { const p = [0, 0, 0]; for (const [n, w] of Object.entries(M.w[i])) { const q = at(M.v[i], D[n]); for (let k = 0; k < 3; k++) p[k] += w * q[k]; } return p; };

// where every bone of the Mimic is when vanilla's zombie stands like G
function carry(G, jaw, curl, look) {
  const D = {}, N = {};       // N: global matrix, D: from the model to there
  const set = (n, m) => { N[n] = m; D[n] = mul(inverse(BIND[n]), m); };
  const hip = pos(G.Bip01_Pelvis);
  set("Bip01_Pelvis", mul(turnOnly(G.Bip01_Pelvis), move([hip[0] * LEGS, hip[1] * LEGS, hip[2] * LEGS])));
  const about = (n, axis, deg) => mul(mul(move(J[n].map(x => -x)), around(axis, deg)), move(J[n]));
  for (const [n, p] of Object.entries(CARRY)) {
    set(n, mul(turnOnly(G[n]), move(at(J[n], D[p]))));
    const up = n === "Bip01_Neck" ? look / 2 : n === "Bip01_Head" ? look : 0;     // vanilla's zombies look at the floor
    if (up) { D[n] = mul(about(n, [1, 0, 0], up), D[n]); N[n] = mul(BIND[n], D[n]); }
  }
  const extra = (n, on, axis, deg) => { D[n] = mul(about(n, axis, deg), D[on]); N[n] = mul(BIND[n], D[n]); };
  extra("Bip01_BackPack", "Bip01_Head", [1, 0, 0], jaw);
  for (const s of "LR") {
    const [a, b, c] = curl(s === "L" ? 0 : .5), B = n => `Bip01_${s}_${n}`;
    // fingers point down, the palm looks back. They follow the hand only: vanilla bends its one short finger piece so far
    // that long fingers look broken
    extra(B("Finger1"), B("Hand"), [-1, 0, 0], a); extra(TIPS[s], B("Finger1"), [-1, 0, 0], b); extra(B("Finger0"), B("Hand"), [-1, 0, 0], c);
  }
  return { N, D };
}

// ---- writing ----------------------------------------------------------------------------------------------------------------
function write(file, text) { fs.mkdirSync(path.dirname(MEDIA + file), { recursive: true }); fs.writeFileSync(MEDIA + file, text); }
function meshText(m, material) {
  const L = a => a.join("\n"), list = (a, f) => a.map((x, i) => "   " + f(x) + (i < a.length - 1 ? "," : ";")), tri = f => `3;${f.join(",")};`, vec = v => v.map(n6).join(";") + ";";
  const by = {}; m.w.forEach((w, i) => { for (const [n, v] of Object.entries(w)) (by[n] = by[n] || []).push([i, v]); });
  return L([` Mesh Body {`, `  ${m.v.length};`, ...list(m.v, vec), `  ${m.f.length};`, ...list(m.f, tri), ``,
    `  MeshNormals {`, `   ${m.n.length};`, ...list(m.n, vec), `   ${m.f.length};`, ...list(m.f, tri), `  }`, ``,
    `  MeshMaterialList {`, `   1;`, `   ${m.f.length};`, ...list(m.f, () => "0"), `   { ${material} }`, `  }`, ``,
    `  MeshTextureCoords c1 {`, `   ${m.v.length};`, ...list(m.uv, vec), `  }`, ``,
    `  XSkinMeshHeader {`, `   4;`, `   12;`, `   ${Object.keys(by).length};`, `  }`, ``,
    ...Object.entries(by).map(([n, a]) => L([`  SkinWeights {`, `   "${n}";`, `   ${a.length};`, ...list(a, x => String(x[0])), ...list(a, x => n6(x[1])), `   ${inverse(BIND[n]).map(n6).join(",")};;`, `  }`, ``])), ` }`]);
}
function refit(text, m) {      // our bone places in the frames, our mesh instead of vanilla's
  const F = frames(text), G = {};
  for (const [n, b] of Object.entries(F)) { G[n] = BIND[n] || (b.parent ? mul(b.local, G[b.parent]) : b.local); b.now = b.parent && BIND[n] ? mul(G[n], inverse(G[b.parent])) : b.local; }
  let name = null, wait = false;
  text = text.split(/\r?\n/).map(line => {
    const f = line.match(/^\s*Frame (\S+) \{/);
    if (f) name = f[1];
    if (name && /FrameTransformMatrix \{/.test(line)) wait = true;
    else if (wait && /\d/.test(line)) { wait = false; return line.match(/^\s*/)[0] + F[name].now.map(n6).join(",") + ";;"; }
    return line;
  }).join("\n");
  const from = text.search(/^ *Mesh Body \{/m), material = text.match(/^Material (\S+) \{/m)[1];
  let depth = 0, end = from;
  do { const c = text[end++]; if (c === "{") depth++; else if (c === "}") depth--; if (c === "}" && depth === 0) break; } while (end < text.length);
  return text.slice(0, from) + meshText(m, material) + text.slice(end);
}
write(FILES.body, refit(vanillaBody, { ...M, f: M.f.map(t => t.i) }));

// the clip files only need the skeleton: one tiny triangle per bone as their mesh
const crumbs = { v: [], n: [], uv: [], f: [], w: [] };
for (const n of used) { const o = crumbs.v.length; for (const d of [[0, 0, 0], [.002, 0, 0], [0, .002, 0]]) { crumbs.v.push(J[n].map((x, i) => x + d[i])); crumbs.n.push([0, 0, -1]); crumbs.uv.push([.5, .5]); crumbs.w.push({ [n]: 1 }); } crumbs.f.push([o, o + 1, o + 2]); }
const report = [];
for (const [key, spec] of Object.entries(CLIPS)) {
  const text = fs.readFileSync(GAME + "anims_X/" + spec.from + ".x", "utf8"), c = clip(text), F = frames(text), many = spec.repeat || 1, tracks = {};
  const step = spec.fine ? 80 : 160, count = Math.round(c.end / step), order = Object.keys(F).filter(n => n !== "Body" && !/Nub$|Dress/.test(n));
  let lowV = 9, lift = [9, -9];
  for (let k = 0; k <= count * many; k++) {
    const inside = k === count * many ? count : k % count, t = Math.min(c.end, inside * step), u = k / (count * many), G = pose(c, F, t);
    const { N, D } = carry(G, spec.jaw(u), o => spec.curl(u, o), spec.look || 0);
    // stand as high over the floor as vanilla's zombie does in the same moment
    const floorV = Math.min(...skinned(vMesh, G).map(p => p[1])), floorM = Math.min(...PROBE.map(i => place(D, i)[1])), up = floorV - floorM;
    lowV = Math.min(lowV, floorV); lift = [Math.min(lift[0], up), Math.max(lift[1], up)];
    for (const n in N) N[n] = [...N[n].slice(0, 13), N[n][13] + up, ...N[n].slice(14)];
    N.Bip01 = mul(turnOnly(G.Bip01), move(pos(N.Bip01_Pelvis)));
    for (const n of order) {
      const p = F[n].parent, global = N[n] || G[n], parent = p && (N[p] || G[p]), local = parent ? mul(global, inverse(parent)) : global;
      let q = toQuat(FLIP(local)); const tr = tracks[n] = tracks[n] || { R: [], T: [] };
      if (tr.R.length && tr.R[tr.R.length - 1][1].reduce((s, x, i) => s + x * q[i], 0) < 0) q = q.map(x => -x);
      tr.R.push([k * step, q]); tr.T.push([k * step, pos(local)]);
    }
  }
  const end = count * many * step, keys = (type, name, a) => `  AnimationKey ${name} {\n   ${type};\n   ${a.length};\n` + a.map(([t, v], i) => `   ${t};${v.length};${v.map(n6).join(",")};;${i < a.length - 1 ? "," : ";"}`).join("\n") + "\n  }\n";
  const still = a => a.every(([, v]) => v.every((x, i) => Math.abs(x - a[0][1][i]) < 1e-6)) ? [a[0], a[a.length - 1]] : a;
  const base = refit(text, crumbs);
  write(FILES["clip" + key], base.slice(0, base.search(/^AnimationSet /m)) + `AnimationSet FMGTitDMimicProbe_${key} {\n` + order.map(n => ` Animation {\n  { ${n} }\n\n${keys(0, "R", still(tracks[n].R))}\n${keys(1, "S", [[0, [1, 1, 1]], [end, [1, 1, 1]]])}\n${keys(2, "T", still(tracks[n].T))} }\n`).join("\n") + "}\n");
  report.push(`${key} ${(end / 4800).toFixed(2)} s`);
}

fs.mkdirSync(path.dirname(MEDIA + FILES.skin), { recursive: true });
fs.copyFileSync(ROOT + "content/sprites/mimic_skin.png", MEDIA + FILES.skin);
write(FILES.clothing, `<?xml version="1.0" encoding="utf-8"?>
<clothingItem>
	<m_MaleModel>Skinned/fmg_titd_mimicprobe/${NAME}</m_MaleModel>
	<m_FemaleModel>Skinned/fmg_titd_mimicprobe/${NAME}</m_FemaleModel>
	<m_GUID>${GUID}</m_GUID>
	<m_Static>false</m_Static>
	<m_AllowRandomHue>false</m_AllowRandomHue>
	<m_AllowRandomTint>false</m_AllowRandomTint>
	<m_AttachBone></m_AttachBone>
${[...Array(16).keys()].map(i => `	<m_Masks>${i}</m_Masks>`).join("\n")}
	<textureChoices>${FILES.skin.replace(/^textures\/|\.png$/g, "")}</textureChoices>
</clothingItem>
`);
write(FILES.guid, `<?xml version="1.0" encoding="utf-8"?>
<fileGuidTable>
	<files>
		<path>media/clothing/clothingItems/${NAME}.xml</path>
		<guid>${GUID}</guid>
	</files>
</fileGuidTable>
`);
write(FILES.item, `/* Mimic risk test (RM-24). TEST CODE, not for upload: the hidden item that carries the Mimic's body. */
module Base
{
	item ${NAME}
	{
		ItemType = base:clothing,
		DisplayCategory = Hidden,
		ClothingItem = ${NAME},
		BodyLocation = base:zeddmg,
		Weight = 0.0,
		WorldRender = false,
		hidden = true,
		CanHaveHoles = false,
		Tags = base:noragdoll,
	}
}
`);

// ---- check, from the files as written ---------------------------------------------------------------------------------------
let bad = 0;
const check = (ok, what) => { if (!ok) { bad++; console.error("FAIL " + what); } };
const near = (a, b, e) => Math.abs(a - b) <= e, bodyText = fs.readFileSync(MEDIA + FILES.body, "utf8"), mesh = readMesh(bodyText), rest = frames(bodyText);
const G0 = Object.fromEntries(Object.entries(rest).map(([n, b]) => [n, b.global]));
check(Math.max(...skinned(mesh, G0).map((p, i) => Math.hypot(...sub(p, mesh.v[i])))) < 2e-4, "the model changes shape when nothing moves");
const sum = mesh.v.map(() => [0, 0]); for (const b of mesh.bones) b.ids.forEach((id, i) => { sum[id][0] += b.w[i]; sum[id][1]++; });
check(sum.every(s => near(s[0], 1, 1e-4) && s[1] <= 4), "weights");
check(mesh.bones.every(b => V[b.name]), "a bone vanilla's body doesn't have");
const wrong = mesh.f.filter(([a, b, c], i) => dot(cross(sub(mesh.v[b], mesh.v[a]), sub(mesh.v[c], mesh.v[a])), M.f[i].n) * WINDING < -1e-9).length;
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
    for (const s of "LR") check(near(len(G, TIPS[s], `Bip01_${s}_Finger1`), Math.hypot(...sub(J[TIPS[s]], J[`Bip01_${s}_Finger1`])), 2e-3), key + ": fingertips off the fingers");
    check(v.flat().every(Number.isFinite), key + ": numbers");
  }
}
if (bad) process.exit(1);
console.log(`Mimic body: ${mesh.v.length} points, ${mesh.f.length} triangles, ${mesh.bones.length} bones, winding ${WINDING}, vanilla mesh ${TALL.toFixed(3)} tall, steps ${LEGS.toFixed(2)}x as long; ${report.join(", ")}`);
