// Mimic risk test (RM-24, MP6): a rough stand-in body with long arms and legs, and the few clips it needs. The game's
// clips store every bone's length, so a long body needs its own copies of them: this reads vanilla's body and clips from
// the game folder, stretches the arm and leg bones, swaps the mesh for boxes and writes the result into the mod.
// Test code: every file it writes has "mimicprobe" in its name, except common/media/fileGuidTable.xml.
//   node tools/make-mimic-probe-body.js            write (and check)
//   node tools/make-mimic-probe-body.js --remove   delete everything it wrote
const fs = require("fs"), path = require("path");
const GAME = (process.env.PZ_DIR || "D:/SteamLibrary/steamapps/common/ProjectZomboid") + "/media/";
const MEDIA = path.join(__dirname, "../FMGThingsInTheDark/common/media/");
const NAME = "FMGTitDMimicProbeBody", GUID = "6b0f5a52-7c1e-4d0b-9a35-1f4d5c0e7a11";
const ARM = 1.5, LEG = 1.2, FINGER = 1.8;
const CLIPS = { Death: "Zombie/Zombie_Death", Idle: "Zombie/Zombie_Idle", Walk: "Zombie/Zombie_Walk", Run: "Zombie/Zombie_Sprint", Choke: "Zombie/Zombie_IdleEating_OnKnees", Lunge: "Zombie/Zombie_Lunge" };

const FILES = {
  body: "models_X/Skinned/fmg_titd_mimicprobe/" + NAME + ".x",
  clothing: "clothing/clothingItems/" + NAME + ".xml",
  item: "scripts/fmg_titd_mimicprobe_items.txt",
  guid: "fileGuidTable.xml",
};
for (const k of Object.keys(CLIPS)) FILES["clip" + k] = "anims_X/fmg_titd_mimicprobe/FMGTitDMimicProbe_" + k + ".x";
for (const f of Object.values(FILES)) if (fs.existsSync(MEDIA + f)) fs.unlinkSync(MEDIA + f);
for (const d of ["models_X/Skinned/fmg_titd_mimicprobe", "models_X/Skinned", "models_X", "anims_X/fmg_titd_mimicprobe", "anims_X", "clothing/clothingItems", "clothing"])
  if (fs.existsSync(MEDIA + d) && !fs.readdirSync(MEDIA + d).length) fs.rmdirSync(MEDIA + d);
if (process.argv.includes("--remove")) { console.log("Mimic test body removed"); process.exit(0); }

// How much longer the step from a bone's parent to the bone gets
function stretch(bone) {
  if (/_(Forearm|Hand)$/.test(bone)) return ARM;
  if (/_Finger\d(Nub)?$/.test(bone)) return FINGER;
  if (/_(Calf|Foot)$/.test(bone)) return LEG;
  return 1;
}
// Matrices as in the file: 16 numbers, a row at a time, a point is a row: global = local x parent
const mul = (a, b) => a.map((_, i) => { const r = i >> 2, c = i & 3; let s = 0; for (let k = 0; k < 4; k++) s += a[r * 4 + k] * b[k * 4 + c]; return s; });
const ID = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
function inverse(m) {          // rotation + place only
  const r = [m[0], m[4], m[8], 0, m[1], m[5], m[9], 0, m[2], m[6], m[10], 0], t = [m[12], m[13], m[14]];
  return [...r, ...[0, 1, 2].map(c => -(t[0] * r[c] + t[1] * r[4 + c] + t[2] * r[8 + c])), 1];
}
const n6 = v => (Math.abs(v) < 5e-7 ? 0 : v).toFixed(6);

function frames(text) {        // name -> { parent, local, global }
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

const vanillaBody = fs.readFileSync(GAME + "models_X/Skinned/MaleBody.x", "utf8");
const V = frames(vanillaBody);
// Dummy01 turns the skeleton upright: in Bip01's own numbers z is up
const ANKLE = V.Bip01_L_Foot.global[13];
const hipUp = z => (z - ANKLE) * LEG + ANKLE;

function longBones(text) {
  let bone = null, part = null, inMatrix = false, frame = null;
  return text.split(/\r?\n/).map(line => {
    let m;
    if ((m = line.match(/^\s*Frame (\S+) \{/))) frame = m[1];
    else if (frame && /FrameTransformMatrix \{/.test(line)) inMatrix = true;
    else if (inMatrix && /\d/.test(line)) {
      inMatrix = false;
      const v = line.match(/-?\d+\.\d+/g).map(Number), k = stretch(frame);
      if (k === 1 && frame !== "Bip01") return line;
      if (frame === "Bip01") v[14] = hipUp(v[14]); else for (const i of [12, 13, 14]) v[i] *= k;
      return line.match(/^\s*/)[0] + v.map(n6).join(",") + ";;";
    } else if (/^\s*Animation \{/.test(line)) { bone = null; part = null; }
    else if ((m = line.match(/^\s*\{ (\S+) \}/))) bone = m[1];
    else if ((m = line.match(/^\s*AnimationKey (\S+) \{/))) part = m[1];
    else if (bone && part === "T" && (m = line.match(/^(\s*\d+;3;)([^;]+)(;;.*)$/))) {
      const k = stretch(bone);
      if (k === 1 && bone !== "Bip01") return line;
      const v = m[2].split(",").map(Number);
      if (bone === "Bip01") v[2] = hipUp(v[2]); else for (const i of [0, 1, 2]) v[i] *= k;
      return m[1] + v.map(n6).join(",") + m[3];
    }
    return line;
  }).join("\n");
}

// The boxes: bone -> [next bone or length, half width, half depth]. Bones not listed get a crumb, so the file names the
// same bones in the same order as vanilla's.
const pair = (n, v) => ({ ["Bip01_L_" + n]: v("L"), ["Bip01_R_" + n]: v("R") });
const BOX = {
  Bip01_Pelvis: ["Bip01_Spine", 0.075, 0.05], Bip01_Spine: ["Bip01_Spine1", 0.07, 0.045], Bip01_Spine1: ["Bip01_Neck", 0.085, 0.05],
  Bip01_Neck: ["Bip01_Head", 0.02, 0.02], Bip01_Head: [0.13, 0.05, 0.055],
  ...pair("UpperArm", s => [`Bip01_${s}_Forearm`, 0.02, 0.02]), ...pair("Forearm", s => [`Bip01_${s}_Hand`, 0.016, 0.016]),
  ...pair("Hand", s => [`Bip01_${s}_Finger1`, 0.022, 0.012]), ...pair("Finger0", () => [0.05, 0.007, 0.007]), ...pair("Finger1", () => [0.09, 0.014, 0.007]),
  ...pair("Thigh", s => [`Bip01_${s}_Calf`, 0.032, 0.032]), ...pair("Calf", s => [`Bip01_${s}_Foot`, 0.024, 0.024]),
  ...pair("Foot", s => [`Bip01_${s}_Toe0`, 0.024, 0.02]), ...pair("Toe0", () => [0.04, 0.024, 0.012]),
};
const skinned = [...vanillaBody.matchAll(/SkinWeights \{\s*"([^"]+)"/g)].map(m => m[1]);
const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]], dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const unit = a => { const l = Math.hypot(...a); return a.map(x => x / l); };
const pos = b => b.global.slice(12, 15);

// Which way round vanilla's triangles go compared with their normals: +1 or -1
const WINDING = (() => {
  const nums = (s, n) => s.split(/[;,\s]+/).filter(Boolean).slice(0, n).map(Number);
  const at = vanillaBody.indexOf("Mesh Body {") + 11, count = parseInt(vanillaBody.slice(at));
  const all = nums(vanillaBody.slice(at, vanillaBody.indexOf("MeshNormals {", at)));
  const list = vanillaBody.slice(at, vanillaBody.indexOf("MeshNormals {", at)).split(/[;,\s]+/).filter(Boolean).map(Number);
  const v = i => list.slice(1 + i * 3, 4 + i * 3);
  const nt = vanillaBody.slice(vanillaBody.indexOf("MeshNormals {", at) + 13).split(/[;,\s]+/).filter(Boolean).slice(0, 1 + count * 3).map(Number);
  let up = 0, down = 0;
  for (let p = 1 + count * 3 + 1; p + 3 < list.length; p += 4) {
    const [a, b, c] = list.slice(p + 1, p + 4), n = cross(sub(v(b), v(a)), sub(v(c), v(a)));
    dot(n, nt.slice(1 + a * 3, 4 + a * 3)) > 0 ? up++ : down++;
  }
  if (Math.min(up, down) * 5 > Math.max(up, down)) throw Error(`triangle direction unclear: ${up} / ${down}`);
  return up > down ? 1 : -1;
})();

function mesh(F) {
  const vs = [], ns = [], fs_ = [], bones = [];
  for (const name of skinned) {
    const b = F[name], from = pos(b), spec = BOX[name];
    let to, w = 0.002, d = 0.002;
    if (spec) {
      [, w, d] = spec;
      if (typeof spec[0] === "string") to = pos(F[spec[0]]);
      else { const back = b.parent && F[b.parent] ? unit(sub(from, pos(F[b.parent]))) : [0, 1, 0]; const dir = name === "Bip01_Head" ? [0, 1, 0] : back; to = from.map((x, i) => x + dir[i] * spec[0]); }
    } else to = [from[0], from[1] + 0.004, from[2]];
    const along = unit(sub(to, from)), side = unit(cross(along, Math.abs(along[2]) > 0.9 ? [0, 1, 0] : [0, 0, 1])), deep = cross(along, side);
    const corner = (a, s, t) => [0, 1, 2].map(i => (a ? to[i] : from[i]) + side[i] * s * w + deep[i] * t * d);
    const first = vs.length;
    const face = (pts, n) => {
      const o = vs.length;
      if (dot(cross(sub(pts[1], pts[0]), sub(pts[2], pts[0])), n) * WINDING < 0) pts.reverse();
      vs.push(...pts); for (let i = 0; i < 4; i++) ns.push(n);
      fs_.push([o, o + 1, o + 2], [o, o + 2, o + 3]);
    };
    for (const s of [1, -1]) {
      face([corner(0, s, -1), corner(1, s, -1), corner(1, s, 1), corner(0, s, 1)], side.map(x => x * s));
      face([corner(0, -1, s), corner(1, -1, s), corner(1, 1, s), corner(0, 1, s)], deep.map(x => x * s));
      const e = s > 0 ? 1 : 0;
      face([corner(e, -1, -1), corner(e, 1, -1), corner(e, 1, 1), corner(e, -1, 1)], along.map(x => x * s));
    }
    bones.push({ name, first, count: vs.length - first, inv: inverse(b.global) });
  }
  const L = a => a.join("\n"), list = (a, f, end = ";") => a.map((x, i) => "   " + f(x) + (i < a.length - 1 ? "," : end));
  const tri = f => `3;${f.join(",")};`, vec = v => v.map(n6).join(";") + ";";
  return { vs, faces: fs_, text: L([` Mesh Body {`, `  ${vs.length};`, ...list(vs, vec), `  ${fs_.length};`, ...list(fs_, tri), ``,
    `  MeshNormals {`, `   ${ns.length};`, ...list(ns, vec), `   ${fs_.length};`, ...list(fs_, tri), `  }`, ``,
    `  MeshMaterialList {`, `   1;`, `   ${fs_.length};`, ...list(fs_, () => "0"), `   { ${MATERIAL} }`, `  }`, ``,
    `  MeshTextureCoords c1 {`, `   ${vs.length};`, ...list(vs, () => "0.500000;0.300000;"), `  }`, ``,
    `  XSkinMeshHeader {`, `   1;`, `   1;`, `   ${bones.length};`, `  }`, ``,
    ...bones.map(b => L([`  SkinWeights {`, `   "${b.name}";`, `   ${b.count};`, ...list([...Array(b.count).keys()], i => String(b.first + i)),
      ...list([...Array(b.count).keys()], () => "1.000000"), `   ${b.inv.map(n6).join(",")};;`, `  }`, ``])), ` }`]) };
}
let MATERIAL = "";

function build(source, clip) {
  let text = longBones(source);
  MATERIAL = text.match(/^Material (\S+) \{/m)[1];
  const F = frames(text), at = text.search(/^ *Mesh Body \{/m);
  let depth = 0, end = at;
  do { const c = text[end++]; if (c === "{") depth++; else if (c === "}") depth--; if (c === "}" && depth === 0) break; } while (end < text.length);
  const m = mesh(F);
  text = text.slice(0, at) + m.text + text.slice(end);
  if (clip) text = text.replace(/^AnimationSet \S+ \{/m, `AnimationSet ${clip} {`);
  return { text, F, m };
}
function write(file, text) { fs.mkdirSync(path.dirname(MEDIA + file), { recursive: true }); fs.writeFileSync(MEDIA + file, text); }

const body = build(vanillaBody);
write(FILES.body, body.text);
for (const [k, from] of Object.entries(CLIPS)) write(FILES["clip" + k], build(fs.readFileSync(GAME + "anims_X/" + from + ".x", "utf8"), "FMGTitDMimicProbe_" + k).text);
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
	<textureChoices>Body/M_Mannequin_White</textureChoices>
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
write(FILES.item, `/* Mimic risk test (RM-24). TEST CODE, not for upload: the hidden item that carries the stand-in body. */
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

// Check: the files read back have the right lengths, and the feet stay on the floor
const len = (F, a, b) => Math.hypot(...sub(pos(F[a]), pos(F[b])));
let bad = 0;
const check = (what, got, want) => { if (Math.abs(got - want) > 0.004) { bad++; console.error(`FAIL ${what}: ${got.toFixed(3)}, wanted ${want.toFixed(3)}`); } };
for (const f of [FILES.body, ...Object.keys(CLIPS).map(k => FILES["clip" + k])]) {
  const text = fs.readFileSync(MEDIA + f, "utf8"), F = frames(text);
  if ((text.match(/\{/g) || []).length !== (text.match(/\}/g) || []).length) { bad++; console.error("FAIL brackets in " + f); }
  if ([...text.matchAll(/SkinWeights \{\s*"([^"]+)"/g)].map(m => m[1]).join() !== skinned.join()) { bad++; console.error("FAIL bones in " + f); }
  check(f + " forearm", len(F, "Bip01_L_Forearm", "Bip01_L_Hand"), ARM * len(V, "Bip01_L_Forearm", "Bip01_L_Hand"));
  check(f + " shin", len(F, "Bip01_R_Calf", "Bip01_R_Foot"), LEG * len(V, "Bip01_R_Calf", "Bip01_R_Foot"));
}
check("standing foot height", pos(body.F.Bip01_L_Foot)[1], pos(V.Bip01_L_Foot)[1]);
if (bad) process.exit(1);
console.log(`Mimic test body: ${body.m.vs.length} points, winding ${WINDING}, ${Object.keys(CLIPS).length} clips, reach of an arm ${(len(body.F, "Bip01_L_UpperArm", "Bip01_L_Forearm") + len(body.F, "Bip01_L_Forearm", "Bip01_L_Hand")).toFixed(3)} (vanilla ${(len(V, "Bip01_L_UpperArm", "Bip01_L_Forearm") + len(V, "Bip01_L_Forearm", "Bip01_L_Hand")).toFixed(3)})`);
