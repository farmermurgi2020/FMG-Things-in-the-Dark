// Where the Mimic's face and limbs are, for everything drawn over its body (owner, 2027-01-01, tests VM1 and VM2): Lua can't ask the game where a bone is,
// only which clip plays and how far it is. So this reads the written clips and keeps, 15 times a second (up to 60 where something moves fast), the turn and place of the head and the jaw and the
// places of ANCHORS: FMGThingsInTheDark/42/media/lua/client/FMGThingsInTheDarkMimicProbeFace.lua. Also the pictures of its shining eyes and teeth (mimic_glow.py).
// Run after make-mimic-probe-body.js and make-mimic-probe-moves.js, and whenever a clip of the Mimic changed.
//   node tools/make-mimic-probe-face.js            write (and check)
//   node tools/make-mimic-probe-face.js --check    only say whether the written table still fits the clips
const fs = require("fs"), path = require("path"), rig = require("./mimic_rig.js");
const { mul, turnOnly, inverse, pos, at, toQuat, frames, clip, pose, BIND, J, U } = rig;
const ROOT = path.join(__dirname, "../"), MEDIA = ROOT + "FMGThingsInTheDark/common/media/", OUT = ROOT + "FMGThingsInTheDark/42/media/lua/client/FMGThingsInTheDarkMimicProbeFace.lua";
const ANCHORS = ["Bip01_Spine1", "Bip01_L_UpperArm", "Bip01_R_UpperArm", "Bip01_L_Forearm", "Bip01_R_Forearm", "Bip01_L_Hand", "Bip01_R_Hand", "Bip01_L_Thigh", "Bip01_R_Thigh", "Bip01_L_Calf", "Bip01_R_Calf"];
const FINE = .05, STEP = 320, MOST = 3.4, LEVELS = 91;          // ticks (4800 a second); the largest number it can hold; two letters for each number
const letter = d => String.fromCharCode(d < 57 ? 35 + d : 36 + d);          // " and \ left out
const two = x => { const k = Math.round((x + MOST) / (2 * MOST) * (LEVELS * LEVELS - 1)); if (!(k >= 0 && k < LEVELS * LEVELS)) throw Error("too large for the table: " + x); return letter(Math.floor(k / LEVELS)) + letter(k % LEVELS); };
const num = v => +v.toFixed(4);

const files = ["fmg_titd_mimicprobe", "fmg_titd_mimicprobe_moves"].flatMap(d => fs.readdirSync(MEDIA + "anims_X/" + d).filter(f => /^FMGTitDMimicProbe_(M_)?\w+\.x$/.test(f) && !/^FMGTitDMimicProbe_P_/.test(f)).map(f => MEDIA + "anims_X/" + d + "/" + f));
// for the checks (tools/sim/sim.lua): where points of the skin really are at such a moment, worked out from the clip alone, on a body at 0, 0 that faces 0.7 (radians)
const PROOF = [], A = .7, world = ([x, y, z]) => [1.5 * (-z * Math.cos(A) + x * Math.sin(A)), 1.5 * (-z * Math.sin(A) - x * Math.cos(A)), 1.5 * y / 2.4494896];
const rows = [];
for (const f of files) {
  const t = fs.readFileSync(f, "utf8"), name = t.match(/^AnimationSet (\S+)/m)[1], c = clip(t), F = frames(t);
  if (name !== path.basename(f, ".x")) throw Error("the clip in " + f + " is called " + name);
  // finer until nothing is more than FINE (model) off halfway between two steps
  let many = Math.max(1, Math.round(c.end / STEP));
  const off = n => { let far = 0; for (let k = 0; k < n; k++) { const [a, m, b] = [k, k + .5, k + 1].map(x => pose(c, F, x * c.end / n)); for (const j of ANCHORS.concat("Bip01_Head")) far = Math.max(far, (j === "Bip01_Head" ? 2.5 : 1) * Math.hypot(...pos(m[j]).map((x, i) => x - (pos(a[j])[i] + pos(b[j])[i]) / 2))); } return far; };
  while (off(many) > FINE && c.end / many > 90) many *= 2;
  const step = c.end / many, last = [null, null]; let text = "";
  for (let k = 0; k <= many; k++) {
    const G = pose(c, F, k * step);
    ["Bip01_Head", "Bip01_BackPack"].forEach((b, i) => {
      const D = mul(inverse(BIND[b]), G[b]); let q = toQuat(turnOnly(D)); if (last[i] && q.reduce((s, x, j) => s + x * last[i][j], 0) < 0) q = q.map(x => -x); last[i] = q;
      text += [...at(J[b], D), ...q].map(two).join("");
    });
    text += ANCHORS.flatMap(b => pos(G[b])).map(two).join("");
  }
  if (/_(Run|M_ClimbSide|M_Laugh|M_SwipeLeft)$/.test(name)) for (const k of [0, Math.round(many / 3) + .5]) {
    const G = pose(c, F, k * step), on = (b, p) => at(p, mul(inverse(BIND[b]), G[b]));
    PROOF.push([name, k * step / 4800, world(pos(G.Bip01_L_Hand)), world(on("Bip01_Head", J.Bip01_L_Clavicle)), world(on("Bip01_BackPack", J.Bip01_L_Clavicle))]);
  }
  rows.push(`F.CLIPS["${name}"] = { ${num(c.end / 4800)}, ${many}, "${text}" }`);
}
const glow = MEDIA + "textures/fmg_titd_mimicprobe_glow/", check = process.argv.includes("--check");
let pieces;
if (!check) pieces = JSON.parse(require("child_process").execFileSync("py", [__dirname + "/mimic_glow.py", ROOT + "content/blender/mimic_mesh.json", ROOT + "content/sprites/mimic_skin_blood2.png", glow], { encoding: "utf8" }));
const vec = a => "{ " + a.map(num).join(", ") + " }", tail = "\n-- clip = { seconds, steps, head (place, turn), jaw (place, turn), anchors for each step }\n" + rows.join("\n") + "\n";
if (check) {
  if (!fs.existsSync(OUT) || !fs.readFileSync(OUT, "utf8").replace(/\r\n/g, "\n").endsWith(tail)) { console.error("The Mimic's clips have changed: run node tools/make-mimic-probe-face.js"); process.exit(1); }
  console.log(`face table fits the ${rows.length} clips`); process.exit(0);
}
fs.writeFileSync(OUT, `-- FMG Things in the Dark: where the Mimic's face and limbs are in each of its clips. Written by tools/make-mimic-probe-face.js: change that, not this.
if isServer() then return end
local F = { MOST = ${MOST}, LEVELS = ${LEVELS}, CLIPS = {} }
FMGThingsInTheDark.MimicProbe.FACE = F
-- in the model: x to its left, y up, z to its back; 1 = a tile and a half
F.HEAD, F.JAW = ${vec(J.Bip01_Head)}, ${vec(J.Bip01_BackPack)}
F.ANCHORS = { ${ANCHORS.map(a => `"${a.replace("Bip01_", "")}"`).join(", ")} }
-- what shines: picture, whether it goes with the jaw, its corners (top left, top right, bottom right, bottom left for who looks at it), the way it faces
F.PROOF = {
${PROOF.map(([n, t, ...p]) => `    { "${n}", ${num(t)}, ${p.map(vec).join(", ")} },`).join("\n")}
}
F.PROOF_AT = ${vec(J.Bip01_L_Clavicle)}
F.SHINE = {
${pieces.map(([n, b, q, w]) => `    { "${n}", ${b === "Bip01_BackPack"}, { ${q.map(p => vec(U(...p))).join(", ")} }, ${vec([w[0], -w[1], w[2]])} },`).join("\n")}
}
${tail}`);
console.log(`Mimic face: ${rows.length} clips, ${pieces.length} shining pieces, ${(fs.statSync(OUT).size / 1024).toFixed(0)} KB`);
