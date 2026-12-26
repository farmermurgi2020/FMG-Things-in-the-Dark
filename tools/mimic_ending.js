// The losing ending (RM-28): the Mimic hauls the player up by the head, tears the mouth open wider than a jaw goes and squeezes
// itself in, head first, feet last. Used by mimic_moves.js, same place and axes (see there). Every bone also gets a place and a size here.
const R = require("./mimic_rig.js");
const { S, mul, turnOnly, move, inverse, pos, at, sub, dot, cross, unit, around, basis, swing, J, TIPS, MIDS, vMesh, skinned, stand } = R;
const X = [1, 0, 0], add = (a, b, k = 1) => a.map((x, i) => x + b[i] * k), len = a => Math.hypot(...a), mid = (a, b, f) => a.map((x, i) => x + (b[i] - x) * f);
const size = k => [k, 0, 0, 0, 0, k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1];
const JAW = "Bip01_Prop2", HINGE = [.003, .853, .002], LIPS = [.003, .841, -.044];     // the player's jaw hangs on the bone of the left hand's item: that hand is empty by then

// points that lie on each other become one (the female body has double ones round the mouth, which would tear)
function welded(m) {
  const first = {}, to = m.v.map((p, i) => { const k = p.map(x => x.toFixed(5)) + "/" + m.uv[i].map(x => x.toFixed(3)); return first[k] ??= i; });
  return { ...m, f: m.f.map(f => f.map(i => to[i])) };
}

// ---- a player's head whose mouth can open: cut along the lips, finer, with a dark inside. Closed it looks like vanilla's -----------------
// the line between the lips: its points from the middle outwards, how high it is there, and where the corner of the mouth is
const MALE = { lip: [[0, .841, -.044], [.0114, .8413, -.0403], [.0201, .8422, -.0324]], line: .841, side: .8415, rise: x => .0012 * S(x, .008, .02), corner: .0201, deep: -.0324 };
const FEMALE = { lip: [[0, .8324, -.0416], [.0097, .8336, -.0376], [.0170, .8343, -.0320]], line: .8324, side: .8335, rise: x => .0019 * Math.min(1, x / .017), corner: .0170, deep: -.0320 };
function openHead(vMesh = R.vMesh, H = MALE) {
  if (H !== MALE) vMesh = welded(vMesh);
  let v = skinned(vMesh, stand), uv = vMesh.uv.map(x => [...x]), w = v.map(() => ({}));
  for (const b of vMesh.bones) b.ids.forEach((id, i) => { if (b.w[i] > 0) w[id][b.name] = (w[id][b.name] || 0) + b.w[i]; });
  const lip = new Set(v.map((p, i) => i).filter(i => H.lip.some(q => Math.hypot(Math.abs(v[i][0] - .003) - q[0], v[i][1] - q[1], v[i][2] - q[2]) < .0012)));
  const corner = i => Math.abs(v[i][0] - .003) > H.corner - .0011;
  if (lip.size < 5) throw Error("the mouth line of vanilla's head moved: " + lip.size);
  const under = new Map(), mean = f => f.reduce((s, i) => s + v[i][1], 0) / 3;       // the female upper lip hangs lower in the middle than at its sides, so each triangle keeps the side it began on
  let head = vMesh.f.filter(f => f.every(i => v[i][1] > .8)), rest = vMesh.f.filter(f => !f.every(i => v[i][1] > .8));
  const lipEdge = (a, b) => lip.has(a) && lip.has(b);
  const sideOf = f => mean(f) < H.side;
  for (let n = 0; n < 2; n++) {
    const made = {}, half = (a, b) => made[a < b ? a + "_" + b : b + "_" + a] ||= (() => {
      const i = v.length; v.push(mid(v[a], v[b], .5)); uv.push(mid(uv[a], uv[b], .5)); const o = {};
      for (const s of [w[a], w[b]]) for (const k in s) o[k] = (o[k] || 0) + s[k] / 2; w.push(o); if (lipEdge(a, b)) lip.add(i); return i; })();
    head = head.flatMap(f => { const [a, b, c] = f, x = half(a, b), y = half(b, c), z = half(c, a), four = [[a, x, z], [x, b, y], [z, y, c], [x, y, z]], was = under.has(f) ? under.get(f) : sideOf(f); for (const g of four) under.set(g, was); return four; });
  }
  // how much a point goes with the jaw: all of it under the lips, none above, softer the farther from the corners of the mouth
  const jawOf = (p, under) => {
    const x = Math.abs(p[0] - .003), out = Math.max(0, Math.hypot(Math.max(0, x - H.corner), Math.max(0, p[2] - H.deep)) - .001), line = H.line + H.rise(x) + .12 * out, front = 1 - S(p[2], -.022, .03);
    const round = Math.sqrt(Math.max(0, 1 - (x / H.corner) ** 2)) * .5;
    if (out < .0005) return under === undefined ? (p[1] < line ? front * (.5 + round + (.5 - round) * S(line - p[1], 0, .02)) : (.5 - round) * (1 - S(p[1] - line, 0, .02))) : under ? .5 + round : .5 - round;
    const b = .001 + .55 * out; return front * S(line - p[1], -b, b);
  };
  const twin = {}, low = f => H === MALE ? mean(f) < H.side : under.get(f);
  head = head.map(f => low(f) ? f.map(i => lip.has(i) && !corner(i) ? twin[i] ||= (v.push([...v[i]]), uv.push([...uv[i]]), w.push({ ...w[i] }), v.length - 1) : i) : f);
  const down = new Set(Object.values(twin));
  for (const i of new Set(head.flat())) {
    const j = lip.has(i) && corner(i) ? .5 : jawOf(v[i], down.has(i) ? true : lip.has(i) ? false : undefined); if (j < .002) continue;
    for (const k in w[i]) w[i][k] *= 1 - j; w[i][JAW] = j;
  }
  const bones = {}; w.forEach((s, i) => { for (const k in s) (bones[k] ||= []).push([i, s[k]]); });
  // the inside: a dark bag behind the lips, from the upper lip round by the lower one
  const byX = (a, b) => v[a][0] - v[b][0], uniq = a => a.filter((i, n) => !n || Math.abs(v[i][0] - v[a[n - 1]][0]) > 1e-5);
  const upper = uniq([...lip].sort(byX)), lower = upper.filter(i => twin[i]).map(i => twin[i]).reverse(), ring = [...upper, ...lower], bag = { v: [], f: [], w: {} };
  const put = (p, j) => { const i = bag.v.push(p) - 1; (bag.w[JAW] ||= []).push([i, j]); (bag.w.Bip01_Head ||= []).push([i, 1 - j]); return i; };
  const deep = [[.0008, .1], [.016, .22], [.04, .5], [.062, .75]].map(([z, k]) => ring.map(i => { const j = w[i][JAW] || 0; return put([.003 + (v[i][0] - .003) * (1 - k * .4), v[i][1], v[i][2] + z], j + (.45 - j) * k); }));
  const end = put([.003, H.line - .001, .03], .45), n = ring.length;
  for (let r = 0; r < deep.length; r++) for (let i = 0; i < n; i++) { const a = deep[r][i], b = deep[r][(i + 1) % n]; if (r === deep.length - 1) bag.f.push([a, b, end]); else bag.f.push([a, b, deep[r + 1][(i + 1) % n]], [a, deep[r + 1][(i + 1) % n], deep[r + 1][i]]); }
  return { v, f: [...rest, ...head], uv, w: bones, bag };
}

// ---- the scene -----------------------------------------------------------------------------------------------------------------------------
const COUNT = 176, IN = 58, OUT = 126;       // the squeezing in starts and ends
module.exports = function (c) {
  const { hermite, tween, change, strip, human, mimic, PJ, HUMAN, toM, dirM, pinOf, lieOf, BB, REST } = c;
  const line = (f, k) => hermite(k, f, false);
  // the player's side
  const LEG = (z, y, w, k = .35) => ({ L: { a: [w, .06, z], k: [.3, 1, -.2], flat: .45 }, R: { a: [-w - .01, .058, z + .02], k: [-.3, 1, -.2], flat: .4 } });
  const slack = { L: { w: [.24, .05, .3], f: [.7, -.15, -.6], m: [0, -1, 0], e: [.6, -.1, .5], c: [16, 0, 8] }, R: { w: [-.25, .05, .26], f: [-.7, -.15, -.6], m: [0, -1, 0], e: [-.6, -.1, .5], c: [16, 0, 8] } };
  const LIMP = change(strip(lieOf("bare", BB)), { turn: [88, 0, 0], p: [0, .084, .15], head: [8, 0, 4], arms: { L: { ...slack.L, hold: 0 }, R: { ...slack.R, hold: 0 } }, legs: LEG(-.24, 0, .09) });
  const clutch = { L: { w: [.215, .42, -.06], f: [-.25, .6, -.75], m: [-.95, -.1, .2], e: [1, -.6, .4], c: [46, 0, 20] }, R: { w: [-.22, .4, -.06], f: [.25, .6, -.75], m: [.95, -.1, .2], e: [-1, -.6, .4], c: [46, 0, 20] } };
  const sit = (o = {}) => change(LIMP, { p: [0, .092, .15], turn: [16, 0, 0], spine: [4, 0, 0], chest: [2, 0, 0], neck: [4, 0, 0], head: [6, 0, 0], arms: clutch, legs: LEG(-.27, 0, .09), ...o });
  const drop = (l, r) => ({ L: { w: [.19, .1 + l, .1], f: [.2, -.9, -.4], m: [-.9, 0, -.2], e: [.6, 0, .9], c: [18, 0, 8] }, R: { w: [-.19, .1 + r, .1], f: [-.2, -.9, -.4], m: [.9, 0, -.2], e: [-.6, 0, .9], c: [18, 0, 8] } });
  const VICTIM = [[0, LIMP], [6, change(LIMP, { head: [20, 0, -4], chest: [-6, 0, 0] })], [20, sit({ turn: [4, 0, 0], head: [-6, 0, 0], neck: [-2, 0, 0] })], [28, sit()], [38, sit({ head: [18, 0, 5], neck: [8, 0, 0], turn: [19, 0, 0] })], [44, sit({ head: [10, 0, -5], neck: [6, 0, 0] })], [54, sit({ head: [30, 0, 0], neck: [12, 0, 0], turn: [21, 0, 0], chest: [6, 0, 0] })],
    [72, sit({ head: [26, 0, 4], neck: [12, 0, 0], turn: [24, 0, 2], chest: [6, 0, 2] })], [88, sit({ head: [30, 0, -4], neck: [14, 0, 0], turn: [20, 0, -2], chest: [10, 0, -2], arms: { L: { w: [.29, .44, .02], f: [.5, .5, -.7], c: [4, 0, 0] }, R: { w: [-.3, .37, .0], f: [-.5, .3, -.8], c: [4, 0, 0] } } })], [104, sit({ head: [26, 0, 3], neck: [12, 0, 0], turn: [23, 0, 1], chest: [8, 0, 0], arms: drop(.06, .02) })], [124, sit({ head: [30, 0, 0], neck: [14, 0, 0], turn: [20, 0, 0], chest: [12, 0, 0], arms: drop(0, .03) })],
    [131, sit({ head: [-14, 0, 8], neck: [-8, 0, 4], turn: [10, 0, 2], spine: [-8, 0, 0], chest: [-14, 0, 4], arms: drop(.05, .08) })], [138, sit({ head: [22, 0, -10], neck: [10, 0, -4], turn: [26, 0, -3], chest: [16, 0, -5], arms: drop(.12, .06) })], [150, change(LIMP, { p: [0, .086, .15], turn: [80, 0, -2], chest: [6, 0, 0], head: [4, 0, -8], arms: { L: { w: [.25, .1, .3] }, R: { w: [-.26, .1, .24] } } })], [154, change(LIMP, { turn: [89, 0, 0], head: [12, 0, 14] })], [160, change(LIMP, { turn: [86, 0, 0], chest: [9, 0, 0], head: [16, 0, 18] })], [166, change(LIMP, { head: [8, 0, 22] })], [COUNT, change(LIMP, { head: [8, 0, 24] })]];
  // how far the mouth is open: two tugs, then all the way; 1 = as wide as it gets
  const open = f => line(f, [[0, 0], [20, .05], [30, .1], [37, .5], [43, .36], [54, 1], [70, .92], [82, 1.04], [92, .9], [102, 1.02], [112, .85], [122, .7], [131, .12], [136, .3], [146, .16], [COUNT, .2]]);
  // things going down inside: the neck swells, then the chest
  const gulp = f => { const on = S(f, 62, 74) * (1 - S(f, OUT, OUT + 8)); return on * (.32 + .22 * Math.sin((f - 62) * .45)); };
  function victim(f) {
    const s = tween(VICTIM, f), shake = S(f, 30, 40) * (1 - S(f, 118, 132)); s.last = victim.last;
    s.head = add(s.head, [1.6 * Math.sin(f * 1.1) * shake, 0, 1.8 * Math.sin(f * .8) * shake]);
    const D = human(s), o = open(f), H = D.Bip01_Head, thick = (n, k) => { D[n] = mul(mul(mul(move(PJ[n].map(x => -x)), size(k)), move(PJ[n])), D[n]); };
    D[JAW] = mul(mul(mul(mul(move(HINGE.map(x => -x)), size(1 + .3 * o)), around(X, -46 * o)), move(add(HINGE, [0, -.045 * o, .002 * o]))), H);
    thick("Bip01_Neck", 1 + gulp(f)); thick("Bip01_Spine1", 1 + .16 * S(f, 80, 124) * (1 - .55 * S(f, 134, 150)) + .1 * gulp(f - 8));
    return D;
  }
  const mouthOf = D => { const up = at(LIPS, D.Bip01_Head), lo = at(LIPS, D[JAW]); return mid(up, lo, .5); };
  // the Mimic's hands on the head: one over the forehead, one with its thumb behind the lower teeth
  const free = { L: 0, R: 0 };
  function grips(D) {
    const H = D.Bip01_Head, W = D[JAW], d = (v, m) => at(v, turnOnly(m)), unitD = (v, m) => unit(d(v, m));
    return { R: { w: toM(at([.036, .982, -.118], H)), f: dirM(unitD([-.3, .1, .95], H)), m: dirM(unitD([-.1, -.95, .2], H)), e: [-1, .75, -.1], c: [0, 34, 36], th: 40, up: 6 },
      L: { w: toM(at([-.012, .782, -.112], W)), f: dirM(unitD([.12, .35, .93], W)), m: dirM(unitD([.1, .92, -.35], W)), e: [1, -.35, -.2], c: [8, 40, 34], th: 4, up: 0 } };
  }
  const PIN = pinOf(BB);
  // on its haunches in front of the player, back level, face to face
  const HAUNCH = change(PIN, { p: toM([0, .45, -.36]), turn: [-72, 0, 0], spine: [-8, 0, 0], chest: [-6, 0, 0], neck: [22, 0, 0], head: [44, 0, 0], jaw: 0,
    legs: { L: { a: toM([-.2, .054, -.06]), k: [.6, .7, -1], toe: [.25, 0, -1], up: [0, 1, 0], flat: 1 }, R: { a: toM([.21, .054, -.14]), k: [-.6, .7, -1], toe: [-.25, 0, -1], up: [0, 1, 0], flat: 1 } } });
  const STALK = [[0, PIN], [7, change(PIN, { p: add(PIN.p, [0, .06, .03]), chest: [-16, 0, 0], head: [-8, 0, 0], jaw: 6 })], [22, change(HAUNCH, { p: toM([0, .46, -.43]), turn: [-58, 0, 0], neck: [10, 0, 0], head: [30, 0, 10], jaw: 12 })], [30, change(HAUNCH, { p: toM([0, .45, -.41]), turn: [-64, 0, 0], head: [36, 0, -14], jaw: 4 })], [44, change(HAUNCH, { p: toM([0, .45, -.41]), turn: [-64, 0, 0], head: [38, 0, 12] })], [IN - 2, HAUNCH], [COUNT, HAUNCH]];
  const base = f => {
    const s = tween(STALK, f), g = grips(victim(f)), k = S(f, 2, 14), hop = Math.sin(Math.PI * S(f, 5, 19)); s.last = base.last;
    for (const q of "LR") { const a = s.arms[q], b = g[q]; s.arms[q] = { ...a, w: add(mid(a.w, b.w, k), [(q === "L" ? 1 : -1) * .1 * Math.sin(Math.PI * k), .05 * Math.sin(Math.PI * k), 0]), f: unit(mid(unit(a.f), b.f, k)), m: unit(mid(unit(a.m), b.m, k)), e: mid(unit(a.e), unit(b.e), k), c: mid(a.c, b.c, k), th: a.th + (b.th - a.th) * k, up: a.up + (b.up - a.up) * k };
      const l = s.legs[q]; l.a = add(l.a, [0, .05 * hop, 0]); }
    return mimic(s);
  };
  // squeezing in. Every joint has a length from the top of the head; the body slides along its own back line into the mouth, thinner and thinner
  const PX = R.PX, TOP = J.Bip01_Head[1] + 212 * PX, far = n => TOP - J[n][1];
  const CH = { Bip01_Head: far("Bip01_Head"), Bip01_Neck: far("Bip01_Neck"), Bip01_Spine1: far("Bip01_Spine1"), Bip01_Spine: far("Bip01_Spine"), Bip01_Pelvis: far("Bip01_Pelvis") }, SPINE = Object.keys(CH);
  const TOTAL = CH.Bip01_Pelvis + .82, NARROW = .27;
  const thin = (s, a) => 1 - a * (1 - (s >= 0 ? NARROW + (1 - NARROW) * S(s, 0, .3) : .1 + (NARROW - .1) * Math.exp(s / .1)));
  const way = (s, a) => { let r = 0; const n = 24, h = s / n; for (let i = 0; i < n; i++) r += thin(h * (i + .5), a) * h; return r; };        // how far from the lips, with everything squeezed
  const walk = (pts, r) => { let i = 0; while (i < pts.length - 2 && r > len(sub(pts[i + 1], pts[i]))) { r -= len(sub(pts[i + 1], pts[i])); i++; } const d = unit(sub(pts[i + 1], pts[i])); return { p: add(pts[i], d, r), d }; };
  const E = f => TOTAL * line(f, [[IN, 0], [66, .1], [72, .125], [80, .25], [85, .275], [93, .42], [98, .45], [107, .66], [112, .7], [OUT, 1], [COUNT, 1]]);
  function squeezed(f) {
    const V = victim(f), P = base(f), a = S(f, IN - 6, IN + 8), e = E(f), Mo = toM(mouthOf(V)), out = {}, gone = f >= OUT ? .02 : 1;
    const inn = [Mo, toM(at(PJ.Bip01_Head, V.Bip01_Head)), toM(at([.003, .74, .02], V.Bip01_Spine1)), toM(at([.003, .6, .01], V.Bip01_Spine))];
    // its back line, from the top of the head to the hips
    const top = at([0, TOP, J.Bip01_Head[2]], P.Bip01_Head), g = S(f, IN - 14, IN), back = [top, ...SPINE.map(n => at(J[n], P[n]))], off = sub(Mo, top), outer = back.map((p, i) => add(p, off, g * Math.max(0, 1 - i / 5)));
    const spot = c => { const s = c - e, r = way(s, a), k = thin(s, a); if (s >= 0) { const o = walk(outer, r); return { p: o.p, d: o.d, k }; } const o = walk(inn, -r); return { p: o.p, d: o.d.map(x => -x), k: k * gone }; };
    const put = (n, rot, p, k) => { out[n] = mul(mul(mul(move(J[n].map(x => -x)), size(k)), rot), move(p)); };
    let prev = null;
    for (const n of SPINE) {        // directions run from the head to the hips
      const o = spot(CH[n]), i = SPINE.indexOf(n), was = i < 4 ? unit(sub(back[i + 2], back[i + 1])) : unit(sub(back[i + 1], back[i])), front = spot(Math.max(0, CH[n] - .06)), now = unit(sub(spot(CH[n] + .05).p, front.p)), turn = S(e + .3 * a, 0, .3);
      const R0 = turnOnly(P[n]), sw = swing(was, unit(mid(was, now, turn)));
      put(n, mul(R0, sw), o.p, n === "Bip01_Head" ? spot(CH[n] * .5).k : o.k);
    }
    const on = (n, p, r) => { out[n] = mul(r, out[p]); };
    out.Bip01_BackPack = mul(mul(P.Bip01_BackPack, inverse(P.Bip01_Head)), out.Bip01_Head);
    const limb = (names, A, T, pole, ka, kb, flex) => {
      const [x, y, z] = names, la = len(sub(J[y], J[x])) * ka, lb = len(sub(J[z], J[y])) * kb, v = sub(T, A), dir = unit(v), d = Math.min(len(v), (la + lb) * .998), d1 = Math.max(d, Math.abs(la - lb) * 1.002), b = unit(add(pole, dir, -dot(pole, dir)));
      const ca = Math.max(-1, Math.min(1, (la * la + d1 * d1 - lb * lb) / (2 * la * d1))), K = add(add(A, dir, la * ca), b, la * Math.sqrt(1 - ca * ca)), W = add(A, dir, d1), du = unit(sub(K, A)), df = unit(sub(W, K));
      const s0 = add(b.map(q => -q), du, dot(b, du)), bu = len(s0) < 1e-3 ? flex : unit(s0), s1 = add(b.map(q => -q), df, dot(b, df)), bf = len(s1) < 1e-3 ? bu : unit(s1);
      return { K, W, du, df, bu, bf };
    };
    const aimed = (n, d0, d, was) => { const w0 = unit(at(d0, turnOnly(was))); return mul(turnOnly(was), swing(w0, d)); };       // as it was, only pointed the new way
    for (const q of "LR") {
      const B = n => `Bip01_${q}_${n}`, side = q === "L" ? 1 : -1;
      // the shoulders fold in
      const cS = TOP - J[B("UpperArm")][1], sh = spot(cS), cl = out.Bip01_Spine1, sp = spot(CH.Bip01_Spine1), across = unit(at([side, 0, 0], turnOnly(P.Bip01_Spine1)));
      const rigid = at(J[B("UpperArm")], P[B("UpperArm")]), wide = J[B("UpperArm")][0] * side, fold = 1 - .55 * a * (1 - S(cS - e, .0, .3));
      const free0 = add(rigid, sub(sh.p, walk(back, cS).p)), A = mid(free0, add(sh.p, across, wide * sh.k * fold), S(e, 0, .06));
      const cA = add(sh.p, across, J[B("Clavicle")][0] * side * sh.k); put(B("Clavicle"), turnOnly(P[B("Clavicle")]), mid(add(at(J[B("Clavicle")], P[B("Clavicle")]), sub(sh.p, walk(back, cS).p)), cA, S(e, 0, .06)), sh.k);
      // hands keep their grip until the hips are nearly in, then slip in after the arms
      const slip = S(e, q === "L" ? .5 : .58, q === "L" ? .8 : .9), hold = at(J[B("Hand")], P[B("Hand")]), kh = (1 - .72 * slip) * (slip >= 1 ? .5 : 1), inside = walk(inn, .03 + .2 * S(e, .8, 1.1)).p, T = mid(hold, inside, slip * slip * (3 - 2 * slip) / 1);
      const ku = thin(cS + .16 - e, a) , kf = Math.max(.3 * a + 1 - a, thin(cS + .46 - e, a)) * (1 - .6 * slip), P0 = unit(mid(unit(sub(at(J[B("Forearm")], P[B("Forearm")]), mid(rigid, hold, .5))), unit(q === "L" ? [1, -.45, -.25] : [-.7, 1, -.1]), S(f, IN - 14, IN - 3)));
      const need = len(sub(T, A)) * 1.03 / (len(sub(J[B("Forearm")], J[B("UpperArm")])) * ku + len(sub(J[B("Hand")], J[B("Forearm")])) * kf), more = Math.max(1, need), L = limb([B("UpperArm"), B("Forearm"), B("Hand")], A, T, P0, ku * more, kf * more);
      put(B("UpperArm"), aimed(B("UpperArm"), unit(sub(J[B("Forearm")], J[B("UpperArm")])), L.du, P[B("UpperArm")]), A, Math.min(1, ku * more) * (slip >= 1 ? gone : 1));
      put(B("Forearm"), aimed(B("Forearm"), unit(sub(J[B("Hand")], J[B("Forearm")])), L.df, P[B("Forearm")]), L.K, Math.min(1, kf * more) * (slip >= 1 ? gone : 1));
      const hd = aimed(B("Hand"), [0, -1, 0], unit(mid(unit(at([0, -1, 0], turnOnly(P[B("Hand")]))), L.df.map((x, i) => x), 0)), P[B("Hand")]); put(B("Hand"), hd, L.W, kh * (slip >= 1 ? gone : 1));
      for (const n of [B("Finger0"), B("Finger1"), MIDS[q], TIPS[q]]) out[n] = mul(mul(P[n], inverse(P[B("Hand")])), out[B("Hand")]);
      // the legs: planted as long as they reach, then dragged over the floor and in, soles last
      const cP = CH.Bip01_Pelvis, hip = spot(cP), Ah = mid(at(J[B("Thigh")], P[B("Thigh")]), at([0, 0, 0], move(add(hip.p, unit(at([side, 0, 0], turnOnly(out.Bip01_Pelvis))), J[B("Thigh")][0] * side * hip.k))), S(e, 0, .06));
      const cF = cP + len(sub(J[B("Calf")], J[B("Thigh")])) + len(sub(J[B("Foot")], J[B("Calf")])), ankle = at(J[B("Foot")], P[B("Foot")]), drag = [Mo, add(Mo, [0, .015, .1]), add(Mo, [side * .03, -.09, .22]), [side * .07, .16, Mo[2] + .3], [side * .1, .062, Mo[2] + .36], [side * .12, .06, Mo[2] + .8]];
      const sF = cF - e, rF = way(sF, a), tr = sF >= 0 ? walk(drag, rF) : walk(inn, -rF), go = S(e, q === "L" ? .42 : .5, q === "L" ? .74 : .82), lift = .05 * Math.sin(Math.PI * go), F = add(mid(ankle, tr.p, go), [0, lift, 0]);
      const kt = thin(cP + .14 - e, a), kc = thin(cP + .45 - e, a), kF = thin(cF + .05 - e, a) * (sF < 0 ? gone : 1), want = len(sub(F, Ah)) * 1.01 / (len(sub(J[B("Calf")], J[B("Thigh")])) * kt + len(sub(J[B("Foot")], J[B("Calf")])) * kc), mk = Math.max(1, want);
      const knee = unit(mid(sub(at(J[B("Calf")], P[B("Calf")]), mid(at(J[B("Thigh")], P[B("Thigh")]), ankle, .5)), [side * .8, 1, 0], S(e, .1, .5))), G = limb([B("Thigh"), B("Calf"), B("Foot")], Ah, F, knee, kt * mk, kc * mk);
      put(B("Thigh"), aimed(B("Thigh"), unit(sub(J[B("Calf")], J[B("Thigh")])), G.du, P[B("Thigh")]), Ah, Math.min(1, kt * mk) * (f >= OUT ? gone : 1)); put(B("Calf"), aimed(B("Calf"), unit(sub(J[B("Foot")], J[B("Calf")])), G.df, P[B("Calf")]), G.K, Math.min(1, kc * mk) * (f >= OUT ? gone : 1));
      const flatF = turnOnly(P[B("Foot")]), trail = aimed(B("Foot"), unit(sub(J[B("Toe0")], J[B("Foot")])), G.df, P[B("Foot")]); put(B("Foot"), c.blend(flatF, trail, S(go, .15, .8)), G.W, kF);
      out[B("Toe0")] = mul(mul(P[B("Toe0")], inverse(P[B("Foot")])), out[B("Foot")]);
    }
    if (f >= OUT) for (const n in out) out[n] = mul(mul(mul(move(J[n].map(x => -x)), size(.004)), turnOnly(P[n])), move(toM(at([.003, .62, .01], V.Bip01_Spine))));
    return out;
  }
  const run = f => { const all = []; victim.last = {}; base.last = {}; for (let i = 0; i <= COUNT; i++) all.push(f(i)); return all; };
  // from every hold into the one pose the ending starts with; what the player held falls beside them
  return { COUNT, LIMP, PIN, victim: () => run(victim), mimic: () => run(f => f < IN - 14 ? base(f) : squeezed(f)), JAW, HINGE, openHead };
};
Object.assign(module.exports, { openHead, FEMALE, JAW, HINGE });
