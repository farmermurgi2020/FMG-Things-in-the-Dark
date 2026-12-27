// The Mimic's own moves for the game (RM-24, RM-28): every clip approved in Blender (mimic_moves.js, mimic_ending.js), written as
// the game's animation files, for the Mimic's long skeleton and for the player's. Also the head whose mouth can open, a hidden item
// the player wears during the losing scene, and how far the Mimic travels in each leap. Test code, "mimicprobe" in every name.
// Everything big is git-ignored. After a fresh checkout run, in this order:
//   node tools/make-mimic-probe-body.js && node tools/make-mimic-probe-moves.js && node tools/make-mimic-probe-anims.js
//   node tools/make-mimic-probe-moves.js            write, then read every file back and compare it with the approved move
//   node tools/make-mimic-probe-moves.js --remove   delete everything it wrote
const fs = require("fs"), path = require("path"), os = require("os"), zlib = require("zlib"), { execFileSync } = require("child_process");
const R = require("./mimic_rig.js"), END = require("./mimic_ending.js");
const { GAME, mul, turnOnly, move, inverse, pos, at, sub, dot, cross, unit, fromQuat, toQuat, FLIP, n6, frames, readMesh, J, BIND, TIPS, MIDS, stand, refit } = R;
const ROOT = path.join(__dirname, "../"), MEDIA = ROOT + "FMGThingsInTheDark/common/media/", LUA = ROOT + "FMGThingsInTheDark/42/media/lua/shared/FMGThingsInTheDarkMimicProbeMoves.lua";
const DIR = "anims_X/fmg_titd_mimicprobe_moves/", HEAD = "FMGTitDMimicProbeHead", GUID = "2f6c1d0e-93ab-4c57-8e14-77d0a3c9b512";
const MODEL = "models_X/Skinned/fmg_titd_mimicprobe_head/", SKINS = "textures/fmg_titd_mimicprobe_head/", MASKS = "textures/fmg_titd_mimicprobe_head/masks/";
const FILES = { clothing: "clothing/clothingItems/" + HEAD + ".xml", item: "scripts/fmg_titd_mimicprobe_head.txt" };
const JAW = "Bip01_Prop2";

// ---- the table that gives clothing files their ids is one file for the whole mod: shared with make-mimic-probe-body.js ------------
function guidTable(add) {
  const f = MEDIA + "fileGuidTable.xml"; if (!fs.existsSync(f)) { if (add) throw Error("run make-mimic-probe-body.js first"); return; }
  let t = fs.readFileSync(f, "utf8").replace(new RegExp(`\\t<files>\\s*<path>[^<]*${HEAD}\\.xml</path>[\\s\\S]*?</files>\\n`), "");
  if (add) t = t.replace("</fileGuidTable>", `\t<files>\n\t\t<path>media/${FILES.clothing}</path>\n\t\t<guid>${GUID}</guid>\n\t</files>\n</fileGuidTable>`);
  fs.writeFileSync(f, t);
}
if (fs.existsSync(MEDIA + MASKS)) fs.rmSync(MEDIA + MASKS, { recursive: true });
for (const d of [DIR, MODEL, SKINS]) if (fs.existsSync(MEDIA + d)) { for (const f of fs.readdirSync(MEDIA + d)) if (f.startsWith("FMGTitDMimicProbe")) fs.unlinkSync(MEDIA + d + f); if (!fs.readdirSync(MEDIA + d).length) fs.rmdirSync(MEDIA + d); }
for (const f of [...Object.values(FILES).map(f => MEDIA + f), LUA]) if (fs.existsSync(f)) fs.unlinkSync(f);
guidTable(false);
if (process.argv.includes("--remove")) { console.log("Mimic moves removed"); process.exit(0); }
const write = (file, data) => { fs.mkdirSync(path.dirname(MEDIA + file), { recursive: true }); fs.writeFileSync(MEDIA + file, data); };

// ---- the moves -----------------------------------------------------------------------------------------------------------------
const tmp = path.join(os.tmpdir(), "fmg_mimic_moves_" + process.pid + ".json");
execFileSync(process.execPath, [path.join(__dirname, "mimic_moves.js"), tmp]);
const all = JSON.parse(fs.readFileSync(tmp, "utf8")); fs.unlinkSync(tmp);
const TICK = 4800 / all.fps, SWAP = all.swap, len = v => Math.hypot(...v), scaled = k => [k, 0, 0, 0, 0, k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1];
// these are in the game already, made from vanilla's by make-mimic-probe-body.js
const OLD = /^Mimic_(Idle_Game|Walk|Run_Chase|Run_Away|Lunge|HitLeft|HitRight|Fall|GetUp|Death)$/;

const body = {
  mimic: { file: MEDIA + "anims_X/fmg_titd_mimicprobe/FMGTitDMimicProbe_Idle.x", bind: BIND, joint: J },
  player: { file: GAME + "anims_X/Bob/Bob_Idle.x", bind: stand, joint: Object.fromEntries(Object.entries(stand).map(([n, m]) => [n, pos(m)])) },
};
for (const b of Object.values(body)) {
  if (!fs.existsSync(b.file)) throw Error("run make-mimic-probe-body.js first");
  const t = fs.readFileSync(b.file, "utf8").replace(/\r\n/g, "\n"); b.head = t.slice(0, t.search(/^AnimationSet /m)); b.F = frames(t);
  b.order = Object.keys(b.F).filter(n => n !== "Body" && !(b === body.mimic && /Nub$|DressFront/.test(n)));
}
const FOLLOWS = { Bip01_Prop1: "Bip01_R_Hand", Bip01_Prop2: "Bip01_L_Hand" };        // what hangs on the hands, when nobody says otherwise
const REAL = { Bip01_L_Clavicle: "Bip01_Spine1", Bip01_R_Clavicle: "Bip01_Spine1", Bip01_L_Thigh: "Bip01_Pelvis", Bip01_R_Thigh: "Bip01_Pelvis", ...R.CARRY, [MIDS.L]: "Bip01_L_Finger1", [MIDS.R]: "Bip01_R_Finger1", [TIPS.L]: MIDS.L, [TIPS.R]: MIDS.R, Bip01_BackPack: "Bip01_Head" };
// every bone's matrix in one frame, from its turn (and, in the ending, its place and size)
function globals(who, f, full) {
  const { bind, joint, F, order } = body[who], G = {}, D = {};
  const placed = n => {                 // the bone's turn away from standing, and where its joint is
    if (D[n]) return D[n];
    const v = f[n]; if (!v) return null;
    const rot = fromQuat(v.slice(0, 4)), k = full ? v[7] : 1;
    let p; if (v.length > 4) p = v.slice(4, 7); else { const up = REAL[n], P = placed(up); p = P.p.map((x, i) => x + at(sub(joint[n], joint[up]), P.rot)[i]); }
    return D[n] = { rot, k, p };
  };
  for (const n of Object.keys(f)) if (!/^Weapon_/.test(n)) { const d = placed(n); const b = n === JAW && who === "player" ? move(END.HINGE) : bind[n]; G[n] = mul(mul(mul(turnOnly(b), scaled(d.k)), d.rot), move(d.p)); }
  const thing = Object.keys(f).find(n => /^Weapon_/.test(n));
  if (thing) G.Bip01_Prop1 = mul(fromQuat(f[thing].slice(0, 4)), move(f[thing].slice(4, 7)));
  G.Bip01 = mul(turnOnly(stand.Bip01), move(pos(G.Bip01_Pelvis)));
  const base = who === "player" ? stand : BIND, one = m => { const k = len(m.slice(0, 3)); return m.map((x, i) => i < 12 ? x / k : x); };
  for (const n of order) if (!G[n]) {
    const p = FOLLOWS[n] || F[n].parent;
    if (who === "player" && stand[n] && p && stand[p]) G[n] = mul(mul(stand[n], inverse(stand[p])), G[p] || stand[p]);
    else G[n] = p && G[p] ? mul(F[n].local, G[p]) : F[n].local;
  }
  return G;
}
// the inverse of a matrix that also has a size
const back = m => { const k = len(m.slice(0, 3)), r = inverse(m.map((x, i) => i < 12 ? x / k : x)); return mul(r, scaled(1 / k)); };

const TRAVEL = {}, report = [], worst = { place: 0, turn: 0, at: "" };
function clipFile(c) {
  const who = c.who, { head, F, order } = body[who], name = "FMGTitDMimicProbe_" + (who === "mimic" ? "M_" : "P_") + c.name.replace(/^(Mimic|Player)_/, "");
  // the change is two clips that meet at one frame: the copy up to it, the Mimic from there on
  const list = c.name === "Copy_Change" ? c.frames.slice(0, SWAP + 1) : c.name === "Mimic_Change" ? c.frames.slice(SWAP) : c.frames;
  const tracks = Object.fromEntries(order.map(n => [n, { R: [], S: [], T: [] }])), want = [];
  list.forEach((f, i) => {
    const G = globals(who, f, c.full); want.push(G);
    // the head that opens goes on halfway through losing: its jaw sits closed on the head from then on, not on the left hand (test CH7)
    if (/^Player_Lose/.test(c.name) && i >= Math.floor(list.length / 2) - 1) G[JAW] = mul(mul(move(END.HINGE), inverse(stand.Bip01_Head)), G.Bip01_Head);
    for (const n of order) {
      const p = F[n].parent, local = p ? mul(G[n], back(G[p])) : G[n], k = len(local.slice(0, 3)), t = tracks[n];
      let q = toQuat(FLIP(local.map((x, j) => j < 12 ? x / k : x)));
      if (i && t.R[i - 1][1].reduce((s, x, j) => s + x * q[j], 0) < 0) q = q.map(x => -x);
      t.R.push([i * TICK, q]); t.S.push([i * TICK, [k, k, k]]); t.T.push([i * TICK, pos(local)]);
    }
  });
  const still = a => a.every(([, v]) => v.every((x, i) => Math.abs(x - a[0][1][i]) < 1e-6)) ? [a[0], a[a.length - 1]] : a;
  const keys = (type, n, a) => `  AnimationKey ${n} {\n   ${type};\n   ${a.length};\n` + a.map(([t, v], i) => `   ${t};${v.length};${v.map(n6).join(",")};;${i < a.length - 1 ? "," : ";"}`).join("\n") + "\n  }\n";
  const text = head + `AnimationSet ${name} {\n` + order.map(n => ` Animation {\n  { ${n} }\n\n${keys(0, "R", still(tracks[n].R))}\n${keys(1, "S", still(tracks[n].S))}\n${keys(2, "T", still(tracks[n].T))} }\n`).join("\n") + "}\n";
  write(DIR + name + ".x", text);
  if (c.travel) { const k = /^Mimic_(Leap|Land|ThrownOff)/.exec(c.name)[1]; TRAVEL[k] = c.travel; }

  // read the file back the way the game does (bone = size, turn, place, times its parent) and compare it with the move
  const got = {}; let bone, part;
  for (const line of fs.readFileSync(MEDIA + DIR + name + ".x", "utf8").slice(head.length).split("\n")) { let m;
    if ((m = line.match(/^\s*\{ (\S+) \}/))) got[bone = m[1]] = {}; else if ((m = line.match(/^\s*AnimationKey (\S+) \{/))) got[bone][part = m[1]] = []; else if ((m = line.match(/^\s*(\d+);\d;([^;]+);;/))) got[bone][part].push([+m[1], m[2].split(",").map(Number)]); }
  if ((text.match(/\{/g) || []).length !== (text.match(/\}/g) || []).length) throw Error("brackets in " + name);
  want.forEach((G, i) => {
    const H = {}, v = a => (a.length === 2 && list.length !== 2 ? a[0] : a[i])[1];
    for (const n of order) {
      const b = got[n], l = mul(mul(scaled(v(b.S)[0]), FLIP(fromQuat(v(b.R)))), move(v(b.T))), p = F[n].parent; H[n] = p ? mul(l, H[p]) : l;
      const d = len(sub(pos(H[n]), pos(G[n]))), a = len(sub([0, 1, 2, 4, 5, 6].map(j => H[n][j]), [0, 1, 2, 4, 5, 6].map(j => G[n][j])));
      if (!Number.isFinite(d + a)) throw Error(name + ": numbers at " + n);
      if (d > worst.place) { worst.place = d; worst.at = name + " " + n; } worst.turn = Math.max(worst.turn, a);
    }
  });
  report.push(name);
}
for (const c of all.clips) if (!OLD.test(c.name) && !all.wait.includes(c.name)) clipFile(c);
if (worst.place > 2e-3 || worst.turn > 2e-3) throw Error("the files don't match the moves: " + JSON.stringify(worst));

// ---- the head that can open its mouth ----------------------------------------------------------------------------------------------
function readPng(file) {
  const b = fs.readFileSync(file); let p = 8, w, h, type, data = [], pal, tr;
  while (p < b.length) { const n = b.readUInt32BE(p), t = b.toString("latin1", p + 4, p + 8), d = b.subarray(p + 8, p + 8 + n); if (t === "IHDR") { w = d.readUInt32BE(0); h = d.readUInt32BE(4); type = d[9]; if (d[8] !== 8 || d[12]) throw Error("png kind " + file); } if (t === "PLTE") pal = d; if (t === "tRNS") tr = d; if (t === "IDAT") data.push(d); p += n + 12; }
  const ch = { 2: 3, 3: 1, 6: 4 }[type], raw = zlib.inflateSync(Buffer.concat(data)), row = w * ch, px = Buffer.alloc(h * row), out = Buffer.alloc(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < row; x++) { const f = raw[y * (row + 1)], v = raw[y * (row + 1) + 1 + x], a = x >= ch ? px[y * row + x - ch] : 0, u = y ? px[(y - 1) * row + x] : 0, c = y && x >= ch ? px[(y - 1) * row + x - ch] : 0;
    const q = a + u - c, pa = Math.abs(q - a), pb = Math.abs(q - u), pc = Math.abs(q - c); px[y * row + x] = v + [0, a, u, (a + u) >> 1, pa <= pb && pa <= pc ? a : pb <= pc ? u : c][f]; }
  for (let i = 0; i < w * h; i++) for (let k = 0; k < 4; k++) out[i * 4 + k] = type === 3 ? (k < 3 ? pal[px[i] * 3 + k] : tr && px[i] < tr.length ? tr[px[i]] : 255) : k < ch ? px[i * ch + k] : 255;
  return { w, h, d: out };
}
const crcT = [...Array(256).keys()].map(n => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
function png({ w, h, d }) {
  const chunk = (t, b) => { const o = Buffer.alloc(b.length + 12); o.writeUInt32BE(b.length); o.write(t, 4, "latin1"); b.copy(o, 8); let c = ~0; for (let i = 4; i < b.length + 8; i++) c = crcT[(c ^ o[i]) & 255] ^ (c >>> 8); o.writeUInt32BE(~c >>> 0, b.length + 8); return o; };
  const head = Buffer.alloc(13); head.writeUInt32BE(w); head.writeUInt32BE(h, 4); head[8] = 8; head[9] = 6;
  const raw = Buffer.alloc(h * (w * 4 + 1)); for (let y = 0; y < h; y++) d.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", head), chunk("IDAT", zlib.deflateSync(raw, { level: 9 })), chunk("IEND", Buffer.alloc(0))]);
}
// vanilla's ten skins, each with the inside of the mouth painted into a corner the body never uses
const DARK = [2, 226, 20, 20], skins = [];
for (const sex of ["Male", "Female"]) for (let i = 1; i <= 5; i++) {
  const p = readPng(`${GAME}textures/Body/${sex}Body0${i}.png`), k = p.w / 256;
  for (let y = DARK[1] * k; y < (DARK[1] + DARK[3]) * k; y++) for (let x = DARK[0] * k; x < (DARK[0] + DARK[2]) * k; x++) { if (p.d[(y * p.w + x) * 4 + 3] > 0) throw Error("that corner is used in " + sex + i); p.d.set([26, 6, 6, 255], (y * p.w + x) * 4); }
  write(SKINS + `FMGTitDMimicProbeHead_${sex}${i}.png`, png(p)); skins.push(`fmg_titd_mimicprobe_head/FMGTitDMimicProbeHead_${sex}${i}`);
}
const DARKUV = [(DARK[0] + DARK[2] / 2) / 256, (DARK[1] + DARK[3] / 2) / 256], heads = [];
for (const sex of ["Male", "Female"]) {
  const text = fs.readFileSync(`${GAME}models_X/Skinned/${sex}Body.x`, "utf8"), H = sex === "Male" ? END.openHead() : END.openHead(readMesh(text), END.FEMALE);
  const w = H.v.map(() => ({})); for (const [n, a] of Object.entries(H.w)) for (const [i, x] of a) w[i][n] = (w[i][n] || 0) + x;
  const m = { v: [], n: [], uv: [], f: [], w: [] }, map = new Map();
  const take = i => { if (!map.has(i)) { map.set(i, m.v.length); m.v.push(H.v[i]); m.uv.push(H.uv[i]); m.w.push(w[i]); } return map.get(i); };
  for (const f of H.f) if (f.every(i => H.v[i][1] > .8)) m.f.push(f.map(take));
  const skinTris = m.f.length, o = m.v.length, bw = H.bag.v.map(() => ({})); for (const [n, a] of Object.entries(H.bag.w)) for (const [i, x] of a) bw[i][n] = x;
  H.bag.v.forEach((p, i) => { m.v.push(p); m.uv.push(DARKUV); m.w.push(bw[i]); });
  for (const f of H.bag.f) { const g = f.map(i => i + o); m.f.push(g, [g[0], g[2], g[1]]); }        // seen from both sides
  // shading: smooth over points that share a place, but not across the lips
  const N = m.v.map(() => [0, 0, 0]), key = i => m.v[i].map(x => x.toFixed(4)).join() + ((m.w[i][JAW] || 0) > .5 ? "u" : "o"), sum = {};
  m.f.slice(0, skinTris).forEach(f => { const n = cross(sub(m.v[f[1]], m.v[f[0]]), sub(m.v[f[2]], m.v[f[0]])); for (const i of f) { const s = sum[key(i)] ||= [0, 0, 0]; for (let k = 0; k < 3; k++) s[k] += n[k]; } });
  m.v.forEach((_, i) => { const s = i < o && sum[key(i)]; N[i] = s && len(s) > 1e-9 ? unit(s) : [0, 0, -1]; });
  // vanilla's triangles may go the other way round than their normals
  const M0 = readMesh(text); let up = 0; for (const [a, b, c] of M0.f) up += dot(cross(sub(M0.v[b], M0.v[a]), sub(M0.v[c], M0.v[a])), M0.normal[a]) > 0 ? 1 : -1;
  m.n = up > 0 ? N : N.map(n => n.map(x => -x));
  // at most four bones a point, together 1
  m.w = m.w.map(x => { const b = Object.entries(x).filter(e => e[1] > 1e-4).sort((a, c) => c[1] - a[1]).slice(0, 4), s = b.reduce((t, e) => t + e[1], 0); return Object.fromEntries(b.map(([n, v]) => [n, v / s])); });
  if (m.w.some(x => !Object.keys(x).length)) throw Error("a point of the head without a bone");
  const F = frames(text), bind = Object.fromEntries(Object.keys(F).filter(n => stand[n]).map(n => [n, n === JAW ? move(END.HINGE) : stand[n]]));
  write(MODEL + HEAD + "_" + sex + ".x", refit(text, m, bind));
  heads.push(`${sex} ${m.v.length} points, ${m.f.length} triangles`);
}
// The player's own head has to go, but the game leaves out hair and beard as soon as the head is masked (test CH7: bald). So the
// head stays "visible" and gets a blank picture instead; part 11 (the dress area, a copy of others) is masked only to make the game
// look at these pictures at all.
for (const f of fs.readdirSync(GAME + "textures/Body/Masks")) {
  const p = readPng(GAME + "textures/Body/Masks/" + f); if (f === "Head.png") p.d.fill(0); write(MASKS + f, png(p));
}
write(FILES.clothing, `<?xml version="1.0" encoding="utf-8"?>
<clothingItem>
	<m_MaleModel>Skinned/fmg_titd_mimicprobe_head/${HEAD}_Male</m_MaleModel>
	<m_FemaleModel>Skinned/fmg_titd_mimicprobe_head/${HEAD}_Female</m_FemaleModel>
	<m_GUID>${GUID}</m_GUID>
	<m_Static>false</m_Static>
	<m_AllowRandomHue>false</m_AllowRandomHue>
	<m_AllowRandomTint>false</m_AllowRandomTint>
	<m_AttachBone></m_AttachBone>
	<m_Masks>11</m_Masks>
	<m_MasksFolder>none</m_MasksFolder>
	<m_UnderlayMasksFolder>media/${MASKS.slice(0, -1)}</m_UnderlayMasksFolder>
${skins.map(s => `	<textureChoices>${s}</textureChoices>`).join("\n")}
</clothingItem>
`);
write(FILES.item, `/* Mimic risk test (RM-28). TEST CODE, not for upload: the head with a mouth that opens, worn only during the losing scene. */
module Base
{
	item ${HEAD}
	{
		ItemType = base:clothing,
		DisplayCategory = Hidden,
		ClothingItem = ${HEAD},
		BodyLocation = base:wound,
		Weight = 0.0,
		WorldRender = false,
		hidden = true,
		CanHaveHoles = false,
	}
}
`);
guidTable(true);

// ---- for the mod's Lua: how far along its way over the player the Mimic is, per frame (1 unit = 1.5 tiles) ----------------------------
const [start] = TRAVEL.Leap, tiles = a => a.map(x => (x * 1.5).toFixed(3)).join(", "), share = a => a.map(x => (1 - x / start).toFixed(4)).join(", ");
fs.writeFileSync(LUA, `-- FMG Things in the Dark: MIMIC RISK TEST (RM-28). TEST CODE, written by tools/make-mimic-probe-moves.js, don't edit.
-- Where the Mimic is in each frame of its leap (share of the way to the player) and when it is thrown off (share of the whole throw).
FMGThingsInTheDark = FMGThingsInTheDark or {}
FMGThingsInTheDark.MimicProbeTravel = {
    leap = { ${share(TRAVEL.Leap)} },
    land = { ${share(TRAVEL.Land)} },
    off = { ${TRAVEL.ThrownOff.map(x => (x / TRAVEL.ThrownOff[TRAVEL.ThrownOff.length - 1]).toFixed(4)).join(", ")} },
}
`);
const mb = fs.readdirSync(MEDIA + DIR).reduce((s, f) => s + fs.statSync(MEDIA + DIR + f).size, 0) / 1e6;
console.log(`${report.length} moves written (${mb.toFixed(0)} MB), read back: at most ${(worst.place * 1835).toFixed(2)} mm off (${worst.at}); heads: ${heads.join("; ")}`);
