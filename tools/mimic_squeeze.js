// The Mimic thin enough for a mouth, in a way the game can show (RM-28). The game ignores sizes in animations, so from one frame of
// the ending on another body takes over: the same body, frozen in that frame's pose, hung on 16 points along trunk, arms and legs.
// Each point has two bones that turn against each other round the limb's own line; a skin that follows both halfway gets thinner
// the further they turn (a quarter turn = nothing left). 32 bones, as many as the game's skeleton has to give.
const R = require("./mimic_rig.js");
const { mul, turnOnly, move, inverse, at, sub, dot, unit, around, fromQuat, toQuat, J, TIPS, MIDS } = R;
module.exports = function (mesh, frames, FROM, OUT, inside) {       // inside: per frame the line down the player's throat and chest     // mesh: v, bones [{name, ids, w}]; frames: bone -> [turn 4, place 3, size]
  const whole = (n, f) => { const v = f[n]; return mul(mul(mul(move(J[n].map(x => -x)), scale(v[7])), fromQuat(v.slice(0, 4))), move(v.slice(4, 7))); };
  const scale = k => [k, 0, 0, 0, 0, k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1], S0 = frames[FROM];
  const TOP = [0, J.Bip01_Head[1] + 212 * R.PX, J.Bip01_Head[2]], N = { top: ["Bip01_Head", TOP], neck: ["Bip01_Neck", J.Bip01_Neck], chest: ["Bip01_Spine1", J.Bip01_Spine1], hips: ["Bip01_Pelvis", J.Bip01_Pelvis] };
  for (const s of "LR") for (const [n, b] of [["shoulder", "UpperArm"], ["elbow", "Forearm"], ["wrist", "Hand"], ["knee", "Calf"], ["ankle", "Foot"], ["toes", "Toe0"]]) N[n + s] = [`Bip01_${s}_${b}`, J[`Bip01_${s}_${b}`]];
  const names = Object.keys(N), c = (n, f) => at(N[n][1], whole(N[n][0], f)), C0 = Object.fromEntries(names.map(n => [n, c(n, S0)]));
  const line = { top: ["neck", "top"], neck: ["chest", "top"], chest: ["hips", "neck"], hips: ["hips", "chest"] };
  for (const s of "LR") Object.assign(line, { ["shoulder" + s]: ["shoulder" + s, "elbow" + s], ["elbow" + s]: ["shoulder" + s, "wrist" + s], ["knee" + s]: ["hips", "ankle" + s], ["ankle" + s]: ["knee" + s, "ankle" + s], ["toes" + s]: ["ankle" + s, "toes" + s] });
  const axis = Object.fromEntries(Object.entries(line).map(([n, [a, b]]) => [n, unit(sub(C0[b], C0[a]))]));
  // a hand has no second point to pull its fingers in: it turns round the line straight through the palm, so length and width go
  for (const s of "LR") axis["wrist" + s] = unit(at([0, 0, 1], fromQuat(S0[`Bip01_${s}_Hand`].slice(0, 4))));

  // which two points a piece of skin lies between
  const between = (p, a, b, A, B) => { const d = sub(B, A), t = Math.min(1, Math.max(0, dot(sub(p, A), d) / dot(d, d))); return [[a, 1 - t], [b, t]]; };
  const share = (bone, p) => {
    const s = (bone.match(/_([LR])_/) || [])[1] || (bone === TIPS.L || bone === MIDS.L ? "L" : "R"), part = bone.replace(/Bip01_([LR]_)?/, ""), I = n => N[n][1];
    if (/^(Head|BackPack|Neck)$/.test(part)) return between(p, "top", "neck", I("top"), I("neck"));
    if (part === "Spine1") return between(p, "neck", "chest", I("neck"), I("chest"));
    if (/^(Spine|Pelvis)$/.test(part)) return between(p, "chest", "hips", I("chest"), I("hips"));
    if (part === "Clavicle") return between(p, "neck", "shoulder" + s, I("neck"), I("shoulder" + s));
    if (part === "UpperArm") return between(p, "shoulder" + s, "elbow" + s, I("shoulder" + s), I("elbow" + s));
    if (part === "Forearm") return between(p, "elbow" + s, "wrist" + s, I("elbow" + s), I("wrist" + s));
    if (part === "Thigh") return between(p, "hips", "knee" + s, J[`Bip01_${s}_Thigh`], I("knee" + s));
    if (part === "Calf") return between(p, "knee" + s, "ankle" + s, I("knee" + s), I("ankle" + s));
    if (part === "Foot") return between(p, "ankle" + s, "toes" + s, I("ankle" + s), I("toes" + s));
    return [[(part === "Toe0" ? "toes" : "wrist") + s, 1]];
  };
  const v = mesh.v.map(() => [0, 0, 0]), W = mesh.v.map(() => ({}));
  for (const b of mesh.bones) { const m = whole(b.name, S0); b.ids.forEach((id, i) => { const p = at(mesh.v[id], m); for (let k = 0; k < 3; k++) v[id][k] += b.w[i] * p[k]; for (const [n, w] of share(b.name, mesh.v[id])) W[id][n] = (W[id][n] || 0) + w * b.w[i]; }); }
  const w = {};                       // two points a piece at most: with two bones each that is the game's limit of four
  W.forEach((x, id) => { const two = Object.entries(x).filter(e => e[1] > 1e-3).sort((a, b) => b[1] - a[1]).slice(0, 2), all = two.reduce((t, e) => t + e[1], 0); for (const [n, k] of two) for (const h of "ab") (w[n + "_" + h] ||= []).push([id, k / all / 2]); });
  const joints = Object.fromEntries(names.flatMap(n => ["a", "b"].map(h => [n + "_" + h, C0[n]])));
  // how far each point's bones have turned since that frame. A joint follows the limb above it and the one below it alike
  const near = (a, b, t) => { const m = a.map((x, i) => x + (b[i] - x) * t), l = Math.hypot(...m); return m.map(x => x / l); }, dot4 = (a, b) => a.reduce((s, x, i) => s + x * b[i], 0);
  const was = {};                     // each turn follows on from the frame before, so the middle of two limbs never jumps to the other side
  const since = (b, g) => { const q = toQuat(mul(inverse(fromQuat(S0[b].slice(0, 4))), fromQuat(g[b].slice(0, 4)))); return was[b] = dot4(q, was[b] || [1, 0, 0, 0]) < 0 ? q.map(x => -x) : q; };
  const turned = (n, g) => {
    const s = n.slice(-1), two = { knee: ["Thigh", "Calf"], elbow: ["UpperArm", "Forearm"] }[n.slice(0, -1)];
    if (two && n !== "hips") return near(since(`Bip01_${s}_${two[0]}`, g), since(`Bip01_${s}_${two[1]}`, g), .5);
    if (n === "hips") return near(since("Bip01_Pelvis", g), near(since("Bip01_L_Thigh", g), since("Bip01_R_Thigh", g), .5), .5);
    return since(N[n][0], g);
  };
  const swallowed = (p, path) => { let d = 9; for (let i = 0; i + 1 < path.length; i++) { const v = sub(path[i + 1], path[i]), t = Math.min(1, Math.max(0, dot(sub(p, path[i]), v) / dot(v, v))); d = Math.min(d, Math.hypot(...p.map((x, k) => x - path[i][k] - v[k] * t))); } return 1 - R.S(d, .02, .06); };
  const way = {};                     // which way along the spine each piece lies: chosen once, or it flips over between two frames
  const out = frames.map((f, i) => {
    const g = f, o = {};
    if (i < FROM || i >= OUT) { for (const n of names) for (const h of "ab") o[n + "_" + h] = [1, 0, 0, 0, 0, -2, 0]; return o; }        // not there yet, or gone
    for (const n of names) {
      const p = c(n, g), down = swallowed(p, inside[i]), k = Math.min(1, g[N[n][0]][7]) * (1 - down), turn = k < .06 ? 90 : Math.acos(k) * 180 / Math.PI, path = inside[i];
      let rel = fromQuat(turned(n, g));
      if (down > 0) { const a = unit(at(axis[n], rel)), d = unit(sub(path[path.length - 1], path[0])), w = d.map(x => x * (way[n] ||= dot(a, d) < 0 ? -1 : 1)); rel = mul(rel, R.swing(a, unit(a.map((x, j) => x + (w[j] - x) * down)))); }      // inside: along the player's spine, so nothing sticks out
      for (const [h, s] of [["a", 1], ["b", -1]]) o[n + "_" + h] = [...toQuat(mul(around(axis[n], s * turn), rel)), ...p];
    }
    return o;
  });
  return { v, w, joints, frames: out };
};
