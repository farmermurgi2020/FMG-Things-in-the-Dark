// The Mimic's skeleton and the arithmetic round it, shared by make-mimic-probe-body.js (model, vanilla's clips made to fit) and
// mimic_moves.js (its own moves). Reads and poses the game's .x files.
const fs = require("fs");
const GAME = (process.env.PZ_DIR || "D:/SteamLibrary/steamapps/common/ProjectZomboid") + "/media/";
function S(v, a, b) { const t = Math.min(1, Math.max(0, (v - a) / (b - a))); return t * t * (3 - 2 * t); }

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
// the Mimic's body without the void round it (make-mimic-probe-body.js: its points come last, their u is 2 or more)
function noVoid(mesh) {
  const at = mesh.uv.findIndex(t => t[0] > 1.5), n = at < 0 ? mesh.v.length : at, cut = a => a.slice(0, n);
  return { v: cut(mesh.v), normal: cut(mesh.normal), uv: cut(mesh.uv), f: mesh.f.filter(t => t.every(i => i < n)), bones: mesh.bones.map(b => { const k = b.ids.map((id, i) => i).filter(i => b.ids[i] < n); return { ...b, ids: k.map(i => b.ids[i]), w: k.map(i => b.w[i]) }; }).filter(b => b.ids.length) };
}
function skinned(mesh, G) {
  const out = mesh.v.map(() => [0, 0, 0]);
  for (const b of mesh.bones) { const m = mul(b.inv, G[b.name]); b.ids.forEach((id, i) => { const p = at(mesh.v[id], m); for (let k = 0; k < 3; k++) out[id][k] += b.w[i] * p[k]; }); }
  return out;
}

// ---- the skeleton in the model, in drawing pixels (x to its left, y down, depth) ---------------------------------------------
const vanillaBody = fs.readFileSync(GAME + "models_X/Skinned/MaleBody.x", "utf8"), V = frames(vanillaBody), vMesh = readMesh(vanillaBody);
const TALL = Math.max(...vMesh.v.map(p => p[1])) - Math.min(...vMesh.v.map(p => p[1]));
const PX = TALL / 1.8 * 2.35 / 2234;           // beside a player of 1.8 m
const U = (x, y, d) => [x * PX, (2200 - y) * PX, d * PX];
const J = { Bip01: [0, 1010, 28], Bip01_Pelvis: [0, 1010, 28], Bip01_Spine: [0, 900, 26], Bip01_Spine1: [0, 620, 5], Bip01_Neck: [0, 270, 20], Bip01_Head: [0, 215, -20], Bip01_BackPack: [0, 167, -50] };
const SIDE = { Clavicle: [40, 300, 10], UpperArm: [215, 320, 26], Forearm: [304, 955, 37], Hand: [358, 1425, 11], Finger1: [366, 1522, 10], Finger0: [340, 1455, 4], Mids: [367, 1605, 12], Tips: [368, 1685, 25], Thigh: [80, 1010, 20], Calf: [104, 1490, 2], Foot: [100, 2105, 12], Toe0: [114, 2180, -95] };
const TIPS = { L: "Bip01_Prop2", R: "Bip01_Prop1" };
const MIDS = { L: "Bip01_DressBack", R: "Bip01_DressBack02" };       // the middle of the four fingers: a skirt it never wears
for (const [n, p] of Object.entries(SIDE)) for (const s of "LR") J[n === "Tips" ? TIPS[s] : n === "Mids" ? MIDS[s] : `Bip01_${s}_${n}`] = [s === "L" ? p[0] : -p[0], p[1], p[2]];
for (const n in J) J[n] = U(...J[n]);
// which bone really carries which (the files hang the thighs on the spine)
const CARRY = { Bip01_Spine: "Bip01_Pelvis", Bip01_Spine1: "Bip01_Spine", Bip01_Neck: "Bip01_Spine1", Bip01_Head: "Bip01_Neck" };
for (const s of "LR") for (const [a, b] of [["Clavicle", "Bip01_Spine1"], ["UpperArm", "Clavicle"], ["Forearm", "UpperArm"], ["Hand", "Forearm"], ["Finger0", "Hand"], ["Finger1", "Hand"], ["Thigh", "Bip01_Pelvis"], ["Calf", "Thigh"], ["Foot", "Calf"], ["Toe0", "Foot"]])
  CARRY[`Bip01_${s}_${a}`] = b.startsWith("Bip01") ? b : `Bip01_${s}_${b}`;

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
  seat(MIDS[s], turnOnly(BIND[B("Finger1")])); seat(TIPS[s], turnOnly(BIND[B("Finger1")]));
}
seat("Bip01_BackPack", turnOnly(BIND.Bip01_Head));
seat("Bip01", snap(stand.Bip01));
// says how much of the pool shows (make-mimic-probe-moves.js, POOL). The same as the hips: the game leaves a bone that a clip doesn't name unturned, and then
// the pool is whole
BIND.Bip01_DressFront = BIND.Bip01_Pelvis;
// Where the blaze behind it comes from (owner, 2027-01-02: one point in the middle): a second bone that holds nothing of the body, always upright, halfway between hips and head.
BIND.Bip01_DressFront02 = BIND.Bip01_Pelvis;
const middle = G => pos(G.Bip01_Pelvis).map((x, i) => (x + pos(G.Bip01_Head)[i]) / 2), MIDDLE = J.Bip01_Pelvis.map((x, i) => (x + J.Bip01_Head[i]) / 2);
function fireBone(G) { return mul(BIND.Bip01_DressFront02, move(sub(middle(G), MIDDLE))); }
// It is also the clock of the fire on the skin (owner, 2027-01-02): the game gives a body's shader none. In every clip it turns evenly about the hips' left-right line, which says
// nothing about the pool, a whole number of times, about once in 1.3 seconds. G: every bone's place; u: 0 to 1 through the clip; pool: a turn that says how much pool there is.
const spins = seconds => Math.max(1, Math.round(seconds / 1.3));
function clockBone(G, u, seconds, pool) {
  const P = J.Bip01_Pelvis, spin = around([1, 0, 0], 360 * u * spins(seconds));
  return mul(mul(mul(mul(mul(BIND.Bip01_DressFront, move(P.map(x => -x))), pool ? mul(spin, pool) : spin), move(P)), inverse(BIND.Bip01_Pelvis)), G.Bip01_Pelvis);
}

const LEGS = (J.Bip01_Pelvis[1] - 0) / (pos(stand.Bip01_Pelvis)[1]);     // how much longer its steps are

// its arms are longer than vanilla's, so a hand on the floor would go through it: lift the whole arm from the shoulder
function offFloor(D, N, s) {
  const B = n => `Bip01_${s}_${n}`, end = J[TIPS[s]].map((x, i) => x + (x - J[MIDS[s]][i])), S0 = at(J[B("UpperArm")], D[B("UpperArm")]);
  const pts = [at(J[B("Forearm")], D[B("Forearm")]), at(J[B("Hand")], D[B("Hand")]), at(end, D[TIPS[s]])], low = m => Math.min(...pts.map((q, i) => (m ? at(q, m) : q)[1] - (i === 2 ? .008 : .03)));
  if (low() >= 0) return;
  const worst = pts.reduce((a, b) => b[1] < a[1] ? b : a), axis = cross(sub(worst, S0), [0, 1, 0]);
  if (Math.hypot(...axis) < 1e-4) return;
  const turn = d => mul(mul(move(S0.map(x => -x)), around(axis, d)), move(S0));
  let a = 0, b = 90; for (let i = 0; i < 24; i++) { const c = (a + b) / 2; if (low(turn(c)) >= 0) b = c; else a = c; }
  for (const n of [B("UpperArm"), B("Forearm"), B("Hand"), B("Finger0"), B("Finger1"), MIDS[s], TIPS[s]]) { D[n] = mul(D[n], turn(b)); N[n] = mul(BIND[n], D[n]); }
}

// where every bone of the Mimic is when vanilla's zombie stands like G
function carry(G, jaw, curl, look, own = "") {      // own: arms ("L", "R") that get a place of their own afterwards (reach)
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
    extra(B("Finger1"), B("Hand"), [-1, 0, 0], a); extra(MIDS[s], B("Finger1"), [-1, 0, 0], b * .6); extra(TIPS[s], MIDS[s], [-1, 0, 0], b * .5); extra(B("Finger0"), B("Hand"), [-1, 0, 0], c);
  }
  for (const s of "LR") if (!own.includes(s)) offFloor(D, N, s);
  return { N, D };
}

// put a hand somewhere: T wrist place, e where the elbow points, H the hand's turn from the model, how much of it (0-1).
// leg: the foot instead, it keeps its turn. Works on finished global matrices; the forearm takes half of the hand's roll. last keeps the roll from jumping a whole turn
function reach(N, s, T, e, H, g, last, leg) {
  const B = n => `Bip01_${s}_${leg ? { UpperArm: "Thigh", Forearm: "Calf", Hand: "Foot" }[n] : n}`, names = leg ? [`Bip01_${s}_Toe0`] : [B("Finger0"), B("Finger1"), MIDS[s], TIPS[s]], rel = names.map(n => mul(N[n], inverse(N[B("Hand")])));
  const A = pos(N[B("UpperArm")]), K0 = pos(N[B("Forearm")]), W0 = pos(N[B("Hand")]), len = v => Math.hypot(...v), la = len(sub(K0, A)), lb = len(sub(W0, K0)), v = sub(T, A), d = Math.min(len(v), (la + lb) * .995), dir = unit(v);
  const side = unit(e.map((x, i) => x - dir[i] * dot(e, dir))), ca = Math.max(-1, Math.min(1, (la * la + d * d - lb * lb) / (2 * la * d))), sa = Math.sqrt(1 - ca * ca);
  const K = A.map((x, i) => x + dir[i] * la * ca + side[i] * la * sa), W = A.map((x, i) => x + dir[i] * d);
  const turned = (n, a, b, place) => mul(mul(turnOnly(N[n]), swing(a, b)), move(place));
  const fore0 = turnOnly(N[B("Forearm")]), hand0 = turnOnly(N[B("Hand")]), sw = swing(sub(W0, K0), sub(W, K));
  if (leg) { N[B("UpperArm")] = turned(B("UpperArm"), sub(K0, A), sub(K, A), A); N[B("Forearm")] = turned(B("Forearm"), sub(W0, K0), sub(W, K), K); N[B("Hand")] = mul(hand0, move(W)); names.forEach((n, i) => { N[n] = mul(rel[i], N[B("Hand")]); }); return; }
  N[B("UpperArm")] = turned(B("UpperArm"), sub(K0, A), sub(K, A), A);
  const p = toQuat(mul(hand0, sw)); let q = toQuat(mul(turnOnly(BIND[B("Hand")]), H)); if (p.reduce((t, x, i) => t + x * q[i], 0) < 0) q = q.map(x => -x);
  const m = p.map((x, i) => x + (q[i] - x) * g), l = len(m), hand = fromQuat(m.map(x => x / l)), axis = unit(sub(W, K));
  const r = toQuat(mul(inverse(mul(hand0, sw)), hand)); let tw = 2 * Math.atan2(r[1] * axis[0] + r[2] * axis[1] + r[3] * axis[2], r[0]) * 180 / Math.PI; tw -= 360 * Math.round((tw - (last[s] || 0)) / 360); last[s] = tw;
  N[B("Forearm")] = mul(mul(mul(fore0, sw), around(axis, tw / 2)), move(K));
  N[B("Hand")] = mul(hand, move(W));
  names.forEach((n, i) => { N[n] = mul(rel[i], N[B("Hand")]); });
}

// ---- writing .x files: a mesh, and a vanilla file with our bone places and mesh in it ----------------------------------------------
function meshText(m, material, BIND) {
  const L = a => a.join("\n"), list = (a, f) => a.map((x, i) => "   " + f(x) + (i < a.length - 1 ? "," : ";")), tri = f => `3;${f.join(",")};`, vec = v => v.map(n6).join(";") + ";";
  const by = {}; m.w.forEach((w, i) => { for (const [n, v] of Object.entries(w)) (by[n] = by[n] || []).push([i, v]); });
  return L([` Mesh Body {`, `  ${m.v.length};`, ...list(m.v, vec), `  ${m.f.length};`, ...list(m.f, tri), ``,
    `  MeshNormals {`, `   ${m.n.length};`, ...list(m.n, vec), `   ${m.f.length};`, ...list(m.f, tri), `  }`, ``,
    `  MeshMaterialList {`, `   1;`, `   ${m.f.length};`, ...list(m.f, () => "0"), `   { ${material} }`, `  }`, ``,
    `  MeshTextureCoords c1 {`, `   ${m.v.length};`, ...list(m.uv, vec), `  }`, ``,
    `  XSkinMeshHeader {`, `   4;`, `   12;`, `   ${Object.keys(by).length};`, `  }`, ``,
    ...Object.entries(by).map(([n, a]) => L([`  SkinWeights {`, `   "${n}";`, `   ${a.length};`, ...list(a, x => String(x[0])), ...list(a, x => n6(x[1])), `   ${inverse(BIND[n]).map(n6).join(",")};;`, `  }`, ``])), ` }`]);
}
function refit(text, m, BIND) {      // our bone places in the frames, our mesh instead of vanilla's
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
  return text.slice(0, from) + meshText(m, material, BIND) + text.slice(end);
}
module.exports = { clockBone, fireBone, MIDDLE, refit, reach, swing,  GAME, S, mul, ID, turnOnly, move, inverse, pos, at, sub, dot, cross, unit, around, basis, fromQuat, 
  toQuat, FLIP, n6, frames, clip, sample, pose, readMesh, noVoid, skinned, vanillaBody, V, vMesh, TALL, PX, J, U, 
  SIDE, TIPS, MIDS, CARRY, BIND, LEGS, carry, stand };
