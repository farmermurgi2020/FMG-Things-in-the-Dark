// The Mimic in the pose of the owner's drawing (content/Image/Mimic.png), for the thumbnails: writes that one pose over the ones in a
// poses file. Run by shade.sh: OWN=tools/sim/lean.js. Never in the game.
const fs = require("fs"), path = require("path"), rig = require("../mimic_rig.js");
const { mul, move, inverse, pos, sub, unit, cross, dot, CARRY, TIPS, MIDS, frames, readMesh, turnOnly } = rig;
const ID = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
function around(axis, deg) { const [x, y, z] = unit(axis), a = deg * Math.PI / 180, c = Math.cos(a), s = Math.sin(a), t = 1 - c; return [t * x * x + c, t * x * y + s * z, t * x * z - s * y, 0, t * x * y - s * z, t * y * y + c, t * y * z + s * x, 0, t * x * z + s * y, t * y * z - s * x, t * z * z + c, 0, 0, 0, 0, 1]; }
const swing = (a, b) => { a = unit(a); b = unit(b); const n = cross(a, b), l = Math.hypot(...n); return l < 1e-6 ? ID : around(n, Math.atan2(l, dot(a, b)) * 180 / Math.PI); };
const turned = (v, m) => [0, 1, 2].map(c => v[0] * m[c] + v[1] * m[4 + c] + v[2] * m[8 + c]);
const text = fs.readFileSync(path.join(__dirname, "../../FMGThingsInTheDark/common/media/models_X/Skinned/fmg_titd_mimicprobe/FMGTitDMimicProbeBody.x"), "utf8");
const F = frames(text), mesh = readMesh(text), J = Object.fromEntries(Object.entries(F).map(([n, b]) => [n, pos(b.global)]));
const over = { ...CARRY, Bip01_BackPack: "Bip01_Head" };          // the jaw
 for (const s of "LR") { over[MIDS[s]] = `Bip01_${s}_Finger1`; over[TIPS[s]] = MIDS[s]; }
const roll = d => around([0, 0, 1], d), bow = d => around([1, 0, 0], d);
const [LOOK, JAW] = (process.env.FACE || "4,-9").split(",").map(Number);
// whole-body turns; x to its left, y up, the front is -z
const T = { Bip01_Pelvis: roll(-3), Bip01_Spine: mul(bow(-3), roll(-4)), Bip01_Spine1: mul(bow(-6), roll(17)), Bip01_Neck: mul(bow(-6), roll(24)), Bip01_Head: mul(bow(LOOK), roll(33)), Bip01_BackPack: mul(bow(LOOK + JAW), roll(33)) };
// limbs: the way each points, read off the drawing (right, up, back)
const WAY = {
  R_UpperArm: [-65, -610, 20], R_Forearm: [185, -450, -90], R_Hand: [35, -280, -10], R_Finger1: [30, -280, 0], R_Finger0: [60, -120, -20],
  L_UpperArm: [-30, -560, 260], L_Forearm: [345, 285, -170], L_Hand: [70, -160, -40], L_Finger1: [-10, -260, 0], L_Finger0: [-45, -200, -30],
  R_Thigh: [-150, -470, -20], R_Calf: [5, -600, 30], R_Foot: [-85, -70, -75], L_Thigh: [105, -440, -20], L_Calf: [-60, -640, 30], L_Foot: [75, -70, -80],
};
const NEXT = { UpperArm: "Forearm", Forearm: "Hand", Hand: "Finger1", Thigh: "Calf", Calf: "Foot", Foot: "Toe0" };
const D = {}, P = {};
function solve(n) {
  if (D[n]) return;
  const p = over[n];
  if (!p || !J[p]) { D[n] = T[n] || ID; P[n] = J[n]; return; }
  solve(p);
  P[n] = turned(sub(J[n], J[p]), D[p]).map((x, i) => x + P[p][i]);
  const m = n.match(/^Bip01_([LR]_(\w+?))$/), way = m && WAY[m[1]];
  if (T[n]) D[n] = T[n];
  else if (way) { const s = m[1][0], c = NEXT[m[2]] ? `Bip01_${s}_${NEXT[m[2]]}` : m[2] === "Finger1" ? TIPS[s] : null; D[n] = swing(c ? sub(J[c], J[n]) : [0, -1, 0], way); }
  else D[n] = D[p];
}
Object.keys(J).forEach(solve);
const low = Math.min(...["L", "R"].map(s => P[`Bip01_${s}_Toe0`][1])) - J.Bip01_L_Toe0[1];
const G = {}; for (const n in J) G[n] = mul(mul(mul(F[n].global, move(J[n].map(x => -x))), D[n]), move([P[n][0], P[n][1] - low, P[n][2]]));
const out = process.argv[2], d = JSON.parse(fs.readFileSync(out, "utf8"));
d.poses = [{ name: "lean", pal: mesh.bones.map(b => mul(b.inv, G[b.name])) }];
fs.writeFileSync(out, JSON.stringify(d));
