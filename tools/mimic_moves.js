// The Mimic's own moves and the player's side of the grapple (RM-27, RM-28), 30 frames a second. Both bodies are worked out
// together, so hands really meet necks, wrists and weapons. Writes everything mimic_actions.py needs to make Blender actions:
// both bodies with their weights, two weapons, and per frame how every bone is turned.
//   node tools/mimic_moves.js <out.json>
// Everything is in one place, the player's own: x to the player's left, y up, the player looks to -z. Lying down: head to +z.
// The Mimic kneels over them looking the other way (to +z); its own clips are turned back at the end.
const fs = require("fs"), path = require("path");
const R = require("./mimic_rig.js");
const { GAME, S, mul, turnOnly, move, inverse, pos, at, sub, dot, cross, unit, around, basis, fromQuat, toQuat, frames, clip, pose, readMesh, skinned, vMesh, J, TIPS, MIDS, CARRY, BIND, stand } = R;
const MEDIA = path.join(__dirname, "../FMGThingsInTheDark/common/media/"), FPS = 30;
const add = (a, b, k = 1) => a.map((x, i) => x + b[i] * k), len = a => Math.hypot(...a), mid = (a, b, f) => a.map((x, i) => x + (b[i] - x) * f);
const X = [1, 0, 0], Y = [0, 1, 0], Z = [0, 0, 1];
const flipX = v => [-v[0], v[1], v[2]];

// ---- numbers between keys: smooth through every key, whole specs at once ---------------------------------------------------------
function hermite(k, u, loop) {        // k: [[time, number or list], ...]
  const n = k.length;
  if (!loop && u <= k[0][0]) return k[0][1];
  if (!loop && u >= k[n - 1][0]) return k[n - 1][1];
  const K = i => loop ? [k[((i % n) + n) % n][0] + Math.floor(i / n), k[((i % n) + n) % n][1]] : k[Math.max(0, Math.min(n - 1, i))];
  let i = loop ? -1 : 0; while (K(i + 1)[0] <= u) i++;
  const [p, a, b, q] = [K(i - 1), K(i), K(i + 1), K(i + 2)], h = b[0] - a[0], f = (u - a[0]) / h;
  const one = (P, A, B, Q) => {
    const d = (x, y, t) => t > 1e-9 ? (y - x) / t : 0, s0 = d(P, A, a[0] - p[0]), s1 = d(A, B, h), s2 = d(B, Q, q[0] - b[0]);
    const m = (l, r) => l * r <= 0 ? 0 : 2 * l * r / (l + r), m0 = m(s0, s1) * h, m1 = m(s1, s2) * h, f2 = f * f, f3 = f2 * f;     // never overshoots a key
    return (2 * f3 - 3 * f2 + 1) * A + (f3 - 2 * f2 + f) * m0 + (3 * f2 - 2 * f3) * B + (f3 - f2) * m1;
  };
  return Array.isArray(a[1]) ? a[1].map((_, c) => one(p[1][c], a[1][c], b[1][c], q[1][c])) : one(p[1], a[1], b[1], q[1]);
}
const cyc = (u, k) => hermite(k, ((u % 1) + 1) % 1, true);
function tween(keys, u) {             // keys: [[time, spec], ...], every spec with the same shape
  const go = list => {
    const v = list[0][1];
    if (typeof v === "number" || Array.isArray(v)) return hermite(list, u, false);
    return Object.fromEntries([...new Set(list.flatMap(k => Object.keys(k[1])))].map(n => [n, go(list.map(([t, s]) => { if (s[n] === undefined && n !== "th" && n !== "hold") throw Error("key without " + n); return [t, s[n] || 0]; }))]));
  };
  return go(keys);
}
const change = (a, b) => { const o = { ...a }; for (const n in b) o[n] = b[n] && typeof b[n] === "object" && !Array.isArray(b[n]) ? change(a[n] || {}, b[n]) : b[n]; return o; };

// ---- a body from a short description ------------------------------------------------------------------------------------------------
// spec: p hips place, turn [bend back, turn left, lean] of the hips and, relative to the part below, spine, chest, neck, head;
// arms L / R: w wrist place, f where the fingers point, m where the palm looks, e where the elbow points, c [knuckles, middle
// joint, thumb]; legs L / R: a ankle place, k where the knee points, flat 1 = foot as given by toe, 0 = follows the shin
const bend = ([x, y, z]) => mul(mul(around(Z, z), around(X, x)), around(Y, y));
function twistOf(m, axis) { const q = toQuat(m); let a = 2 * Math.atan2(q[1] * axis[0] + q[2] * axis[1] + q[3] * axis[2], q[0]) * 180 / Math.PI; while (a > 180) a -= 360; while (a < -180) a += 360; return a; }
function blend(a, b, f) { const p = toQuat(a); let q = toQuat(b); if (p.reduce((s, x, i) => s + x * q[i], 0) < 0) q = q.map(x => -x); return fromQuat(p.map((x, i) => x + (q[i] - x) * f)); }
const flat = v => { const l = len(v); return l < 1e-5 ? [1, 0, 0] : v.map(x => x / l); };
function makeBody(P0, seatOf, hands) {        // P0: bone -> place standing; hands: { f, m } per side standing
  const B = (s, n) => `Bip01_${s}_${n}`;
  return function solve(s) {
    const D = {}, put = (n, rot, place) => { D[n] = mul(mul(move(P0[n].map(x => -x)), rot), move(place)); };
    put("Bip01_Pelvis", bend(s.turn), s.p);
    const on = (n, p, rel) => put(n, mul(rel, turnOnly(D[p])), at(P0[n], D[p]));
    on("Bip01_Spine", "Bip01_Pelvis", bend(s.spine)); on("Bip01_Spine1", "Bip01_Spine", bend(s.chest)); on("Bip01_Neck", "Bip01_Spine1", bend(s.neck)); on("Bip01_Head", "Bip01_Neck", bend(s.head));
    if (P0.Bip01_BackPack) on("Bip01_BackPack", "Bip01_Head", around(X, s.jaw || 0));
    function limb(a, b, c, parent, target, pole, flex, give) {
      const A = at(P0[a], D[parent]), la = len(sub(P0[b], P0[a])), lb = len(sub(P0[c], P0[b])), v = sub(target, A), dir = flat(v), d = Math.min(len(v), (la + lb) * .998);
      let e = add(pole, dir, -dot(pole, dir)); e = len(e) < 1e-3 ? flat(cross(dir, X)) : flat(e);
      const ca = Math.max(-1, Math.min(1, (la * la + d * d - lb * lb) / (2 * la * d))), K = add(add(A, dir, la * ca), e, la * Math.sqrt(1 - ca * ca)), T = add(A, dir, d);
      const du = unit(sub(K, A)), df = unit(sub(T, K)), side = add(df, du, -dot(df, du)), bu = len(side) < 1e-3 ? e.map(x => -x) : unit(side), bf = unit(add(bu.map(x => x * dot(df, du)), du, -dot(df, bu)));
      const d0 = unit(sub(P0[b], P0[a])), d1 = unit(sub(P0[c], P0[b]));
      put(a, mul(inverse(basis(d0, flex)), basis(du, bu)), A);
      put(b, mul(inverse(basis(d1, flex)), basis(df, bf)), K);
      if (give) give(T, df);
      return T;
    }
    for (const q of "LR") {
      const arm = s.arms[q], leg = s.legs[q], h = hands[q];
      on(B(q, "Clavicle"), "Bip01_Spine1", around(Z, (q === "L" ? 1 : -1) * (arm.up || 0)));
      const wrist = limb(B(q, "UpperArm"), B(q, "Forearm"), B(q, "Hand"), B(q, "Clavicle"), arm.w, arm.e, [0, 0, -1]);
      const turnHand = arm.D || mul(inverse(basis(h.f, h.m)), basis(arm.f, arm.m));
      const fore = turnOnly(D[B(q, "Forearm")]), axis = unit(sub(P0[B(q, "Hand")], P0[B(q, "Forearm")])), tw0 = twistOf(mul(turnHand, inverse(fore)), axis), tw = tw0 + 360 * Math.round(((s.last ? s.last[q] || 0 : 0) - tw0) / 360);
      if (s.last) s.last[q] = tw;          // never the long way round from one frame to the next
      put(B(q, "Forearm"), mul(around(axis, (tw + (s.fix ? s.fix[q] : 0)) / 2), fore), pos(mul(move(P0[B(q, "Forearm")]), D[B(q, "Forearm")])));
      put(B(q, "Hand"), turnHand, wrist);
      const curl = cross(h.f, h.m), c = arm.c;
      on(B(q, "Finger1"), B(q, "Hand"), arm.F || (arm.hold ? blend(around(curl, c[0]), h.F, arm.hold) : around(curl, c[0])));
      on(B(q, "Finger0"), B(q, "Hand"), arm.G || (arm.hold ? blend(around(curl, c[2]), h.G, arm.hold) : mul(around(curl, c[2]), around(h.m, (q === "L" ? 1 : -1) * (arm.th || 0)))));
      if (P0[TIPS[q]] && P0.Bip01_BackPack) { on(MIDS[q], B(q, "Finger1"), around(curl, c[1] * .6)); on(TIPS[q], MIDS[q], around(curl, c[1] * .5)); }
      const ankle = limb(B(q, "Thigh"), B(q, "Calf"), B(q, "Foot"), "Bip01_Pelvis", leg.a, leg.k, [0, 0, 1]);
      const toe = leg.toe || [0, 0, -1], set = mul(inverse(basis([0, 0, -1], Y)), basis(toe, leg.up || Y));
      put(B(q, "Foot"), blend(turnOnly(D[B(q, "Calf")]), set, leg.flat === undefined ? 1 : leg.flat), ankle);
      on(B(q, "Toe0"), B(q, "Foot"), R.ID);
    }
    return D;
  };
}
const mimic = makeBody(J, BIND, { L: { f: [0, -1, 0], m: Z }, R: { f: [0, -1, 0], m: Z } });
const PJ = Object.fromEntries(Object.entries(stand).map(([n, m]) => [n, pos(m)]));
for (const n in PJ) if (/BackPack|Dress|Nub/.test(n)) delete PJ[n];
const HUMAN = { L: { f: unit(sub(PJ.Bip01_L_Finger1, PJ.Bip01_L_Hand)), m: [-1, 0, 0] }, R: { f: unit(sub(PJ.Bip01_R_Finger1, PJ.Bip01_R_Hand)), m: [1, 0, 0] } };
const human = makeBody(PJ, stand, HUMAN);

// ---- how vanilla holds weapons: the hands' place on the weapon, from the clips where they grip it ---------------------------------------
function grip(file, moment) {
  const t = fs.readFileSync(GAME + "anims_X/Bob/" + file + ".x", "utf8"), c = clip(t), G = pose(c, frames(t), c.end * moment), W = inverse(G.Bip01_Prop1), o = {};
  for (const s of "LR") o[s] = Object.fromEntries([["hand", "Hand"], ["F", "Finger1"], ["G", "Finger0"]].map(([k, n]) => [k, k === "hand" ? mul(G[`Bip01_${s}_Hand`], W) : mul(G[`Bip01_${s}_${n}`], inverse(G[`Bip01_${s}_Hand`]))]));
  return o;
}
const TWO = grip("Bob_BiteDefend_Bat", .3), ONE = grip("Bob_Attack1Hand01_Hit", 0), AIM = grip("Bob_IdleAimBat", 0);
function held(g, s, weapon) {         // the arm that holds a weapon standing at this place
  const N = n => stand[`Bip01_${s}_${n}`], hand = mul(g[s].hand, weapon), rel = (k, n) => mul(mul(inverse(turnOnly(N(n))), turnOnly(g[s][k])), turnOnly(N("Hand")));
  return { w: pos(hand), D: mul(inverse(turnOnly(N("Hand"))), turnOnly(hand)), F: rel("F", "Finger1"), G: rel("G", "Finger0") };
}
for (const q of "LR") { const g = held(TWO, q, R.ID); HUMAN[q].F = g.F; HUMAN[q].G = g.G; }
const SHAFT = Object.fromEntries(["L", "R"].map(q => { const N = n => stand[`Bip01_${q}_${n}`], k = mul(N("Finger1"), inverse(N("Hand"))); return [q, .5 * (at(pos(k), TWO[q].hand)[1] - pos(TWO[q].hand)[1])]; }));     // from the wrist to the middle of the fist, along the weapon
const palmIn = (g, s) => { const h = turnOnly(g[s].hand), p = mul(inverse(turnOnly(stand[`Bip01_${s}_Hand`])), h); return [0, 1, 2].map(i => (s === "L" ? -1 : 1) * p[i]); };
const aim = (g, dir, palm, s = "R") => mul(inverse(basis(Y, palmIn(g, s))), basis(dir, palm));       // weapon along dir, right palm looking there

// ---- the grapple ------------------------------------------------------------------------------------------------------------------------
const LOOP = 60;                      // 2 s
const OFF = 0.29 / 1.5;               // the Mimic stands this far towards the player's head (P.PIN_BACK in the mod)
const toM = v => [-v[0], v[1], OFF - v[2]], dirM = v => [-v[0], v[1], -v[2]];
// beats (part of the loop): the head goes up and is banged down twice; the player hits from the side in between, the Mimic ducks
const bang = u => cyc(u, [[0, .1], [.08, .25], [.19, 1], [.26, -.12], [.32, .14], [.42, .05], [.56, .3], [.68, 1.05], [.75, -.12], [.81, .12], [.92, .04]]);
const duck = u => cyc(u, [[0, .1], [.3, 0], [.38, .35], [.46, 1], [.54, .55], [.66, -.15], [.82, 0], [.9, .5], [.96, .75]]);
const tug = u => Math.sin(u * Math.PI * 6) * .5 + Math.sin(u * Math.PI * 10 + 1) * .25;      // both pulling, never still

function lying(u, k = {}) {           // the player's trunk and legs
  const b = bang(u) * (k.bang === undefined ? 1 : k.bang), t = tug(u);
  const kick = (u, side) => {
    // knees up into its back, then the other leg shoves off the floor
    const o = side === "L" ? .5 : 0, s = side === "L" ? 1 : -1;
    return {
      a: cyc(u + o, [[0, [.085, .06, -.13]], [.1, [.09, .05, -.17]], [.2, [.075, .17, -.2]], [.29, [.06, .3, -.06]], [.34, [.06, .285, -.075]], [.44, [.08, .2, -.22]], [.54, [.1, .07, -.24]], [.66, [.11, .05, -.25]], [.78, [.1, .055, -.17]], [.88, [.095, .05, -.14]]]).map((x, i) => i ? x : x * s),
      k: cyc(u + o, [[0, [.35, 1, -.3]], [.29, [.15, .8, -.7]], [.6, [.4, 1, -.2]]]).map((x, i) => i ? x : x * s),
      flat: cyc(u + o, [[0, 1], [.12, .8], [.22, 0], [.4, 0], [.56, .7], [.7, .8], [.85, 1]]), toe: [.25 * s, 0, -1],
    };
  };
  return {
    p: [.012 * t, .086 + .012 * cyc(u, [[0, 0], [.3, 1], [.45, 0], [.8, 1], [.92, 0]]), .15], turn: [90, 0, 5 * t],
    spine: [-5 * b - 2, 3 * t, 2 * t], chest: [-15 * b - 3, 5 * t, 3 * t], neck: [-6 * b, 4 * t, 0], head: [14 * b + 6, -6 * t + 5 * duck(u), 4 * t],
    legs: { L: kick(u, "L"), R: kick(u, "R") },
  };
}
const THROAT = add(PJ.Bip01_Neck, [0, .012, -.042]);
const idleArm = { w: [0, 0, 0], e: [0, 1, 0], f: [0, 0, 1], m: Y, c: [0, 0, 0] };
function throat(u) { const D = human({ ...lying(u), arms: { L: idleArm, R: { ...idleArm, w: [-.2, .1, .3] } } }); return { at: at(THROAT, D.Bip01_Neck), shoulder: s => at(PJ[`Bip01_${s}_UpperArm`], D.Bip01_Spine1) }; }
const barAt = u => {                  // the two-handed weapon: forced down with each bang, pushed up again
  const b = bang(u), t = tug(u);
  return { c: [.02 * t + .012 * duck(u), .285 - .075 * Math.max(0, 1 - b) * (.65 + .35 * Math.max(0, -b * 6)) + .02, .345 + .012 * t], d: unit([1, .1 * t + .12 * duck(u), .06 * t]) };
};
const BAR = { mid: .175 };            // the point of the weapon between both hands

// hand spread on the floor like a spider: only the fingertips and the heel of the hand touch it
function onFloor(s, t) {
  const o = s === "L" ? 1 : -1, W = -o;
  return { w: toM([W * .315, .092 + .005 * t, .45]), f: dirM([W * .35, -.3, .85]), m: dirM([W * .05, -.95, -.3]), e: [o * .9, .55, .25], c: [-24 + 3 * t, 84 + 6 * t, 48], up: 6, th: 38 };
}
// round the neck: palm on the throat, the four fingers down one side and under, the thumb down the other
function onNeck(s, T, two, t, b) {
  const o = s === "L" ? 1 : -1, W = -o, f = unit([W * .93, -.3, two ? .12 : .22]), m = unit([W * -.28, -1, -.05]);
  const place = add(add(T, [W * (two ? .014 : 0), .012, two ? W * .006 : 0]), m, -.012);
  return { w: toM(add(place, f, -.044)), f: dirM(f), m: dirM(m), e: [o * .95, .15 + .2 * b, .6], c: [48 + 5 * t, 104 + 8 * t, 52 + 5 * t], up: 4 + 6 * b, th: 62 };
}
function onBar(s, bar, two) {
  const o = s === "L" ? 1 : -1, W = -o, p = add(bar.c, bar.d, two ? W * .062 : 0), f = unit([W * -.08, -.1, 1]), m = [0, -1, -.12];
  return { w: toM(add(add(p, f, -.046), unit(m), -.03)), f: dirM(f), m: dirM(m), e: [o * .95, .5, .1], c: [46, 118, 64], up: 5, th: 30 };
}
function choke(u, hands) {            // hands: per Mimic hand "neck", "floor" or "bar"
  const b = bang(u), d = duck(u), t = tug(u), T = throat(u).at, bar = barAt(u), two = hands.L === "neck" && hands.R === "neck" || hands.L === "bar" && hands.R === "bar";
  const arm = s => {
    const W = s === "L" ? -1 : 1;              // its left is on the player's right
    if (hands[s] === "floor") return onFloor(s, t);
    return hands[s] === "neck" ? onNeck(s, T, two, t, b) : onBar(s, bar, two);
  };
  const lean = hands.L === "floor" ? -1 : hands.R === "floor" ? 1 : 0;       // weight on the floor hand (its left = +)
  const s = {
    p: toM([-.012 * t + .045 * d + .012 * lean, .215 + .035 * b, .135 + .035 * (1 - b) + .01 * t]), turn: [-27 + 7 * b, 4 * t, 7 * d - 3 * lean],
    spine: [-17 + 9 * b, 5 * t, 12 * d - 3 * lean], chest: [-22 + 17 * b, 8 * t - 6 * lean, 17 * d - 4 * lean], neck: [8 - 10 * b, 3 * t, 10 * d], head: [2 - 16 * b, 6 * Math.sin(u * Math.PI * 2) - 8 * d, -9 + 16 * d + 5 * t],
    jaw: cyc(u, [[0, 14], [.12, 24], [.2, 4], [.27, 0], [.4, 10], [.47, 26], [.58, 12], [.68, 2], [.76, 0], [.9, 16]]),
    arms: { L: arm("L"), R: arm("R") }, legs: {},
  };
  for (const q of "LR") { const W = q === "L" ? -1 : 1; s.legs[q] = { a: toM([W * .215, .05, -.055]), k: dirM([W * .45, -.6, 1]), flat: 1, toe: dirM([W * .1, -.55, -1]), up: dirM([0, -1, .55]) }; }
  return s;
}
// a hand of the player closed round the Mimic's forearm, wherever that is at this moment; far = how far up from its wrist
const fromM = toM;
function grab(q, theirs, D, u, far) {
  const joint = n => fromM(at(J[`Bip01_${theirs}_${n}`], D[`Bip01_${theirs}_${n}`])), elbow = joint("Forearm"), wrist = joint("Hand");
  const a = unit(sub(elbow, wrist)), C = add(wrist, a, far), S0 = throat(u).shoulder(q), v = sub(C, S0), m = unit(add(v, a, -dot(v, a)));
  let bar = aim(TWO, a, m, q); const y = at([0, 0, 0], TWO[q].hand)[1] + SHAFT[q];
  bar = mul(bar, move(sub(C, at([0, y, 0], bar))));
  const o = q === "L" ? 1 : -1;
  return { ...held(TWO, q, bar), e: [o, -.45, -.35], up: 5 };
}
const swings = {
  // one goes past its head as it ducks, the other glances off its arm
  blunt: u => ({
    w: cyc(u, [[0, [-.3, .15, .4]], [.14, [-.3, .13, .43]], [.3, [-.335, .15, .47]], [.38, [-.31, .24, .46]], [.45, [-.15, .32, .46]], [.52, [-.07, .27, .49]], [.64, [-.22, .2, .42]], [.8, [-.33, .15, .42]], [.86, [-.31, .19, .38]], [.92, [-.23, .24, .33]], [.96, [-.27, .21, .35]]]),
    d: unit(cyc(u, [[0, [-.6, .6, .3]], [.3, [-.75, .35, .55]], [.38, [-.55, .75, .45]], [.45, [.2, .72, .62]], [.52, [.5, .45, .68]], [.64, [-.2, .8, .55]], [.8, [-.75, .5, .4]], [.86, [-.45, .85, .25]], [.92, [.42, .78, .22]], [.96, [.05, .95, .25]]])),
    palm: cyc(u, [[0, [.7, .6, 0]], [.38, [.8, .5, 0]], [.45, [.95, -.2, 0]], [.52, [.5, -.85, 0]], [.64, [.95, -.1, 0]], [.86, [.9, .4, 0]], [.92, [.8, -.6, 0]]]),
  }),
  // up into its belly from the side: two deep ones, a quick one after the second
  blade: (u, D) => {
    const at3 = n => fromM(at(J[n], D[n])), belly = add(mid(at3("Bip01_Spine"), at3("Bip01_Spine1"), .8), [0, -.02, .075]);
    const s = cyc(u, [[0, .55], [.07, .15], [.2, -.1], [.27, 1], [.32, 1.02], [.42, .1], [.54, -.12], [.61, 1], [.65, .98], [.71, .4], [.77, 1], [.82, 1.03], [.93, .75]]);
    const d = unit([.76, .6 + .08 * (1 - s), -.05]), tip = add(belly, d, .055 - .21 * (1 - s)), w = add(add(tip, d, -.235), [0, -.045 * (1 - s), .02 * (1 - s)]);
    return { w, d, palm: [.1, -.35, -1] };
  },
};
function inHand({ w, d, palm }) { const m = aim(ONE, unit(d), palm); return mul(m, move(sub(w, held(ONE, "R", m).w))); }
function across({ c, d, palm }) { const m = aim(TWO, unit(d), palm || [0, 1, .12]); return mul(m, move(sub(c, at([0, BAR.mid, 0], m)))); }
const twoArms = weapon => ({ L: { ...held(TWO, "L", weapon), e: [1, -.2, -.5] }, R: { ...held(TWO, "R", weapon), e: [-1, -.2, -.5] } });
const oneArm = (weapon, blade) => ({ ...held(ONE, "R", weapon), e: blade ? [-.5, -.2, 1] : [-1, -.45, 0], up: 6 });
function defend(u, kind, hands) {     // kind: two, blunt, blade, bare; hands: what the Mimic's are doing
  const s = lying(u, {}), D = mimic(choke(u, hands)), both = hands.L === hands.R, one = hands.L === "neck" ? "L" : "R";
  let weapon = null;
  if (kind === "two") { weapon = across(barAt(u)); s.arms = twoArms(weapon); }
  else if (kind === "bare") s.arms = both ? { L: grab("L", "R", D, u, .05), R: grab("R", "L", D, u, .05) } : { L: grab("L", one, D, u, one === "R" ? .05 : .115), R: grab("R", one, D, u, one === "R" ? .115 : .05) };
  else { weapon = inHand(swings[kind](u, D)); s.arms = { L: grab("L", both ? "R" : one, D, u, .05), R: oneArm(weapon, kind === "blade") }; }
  return { s, weapon };
}

// ---- standing about ----------------------------------------------------------------------------------------------------------------------
const FOOT = J.Bip01_L_Foot, HIP = J.Bip01_Pelvis;
const legs = (l, r) => { const one = (s, v) => ({ a: [s * (v[0] || FOOT[0]), v[1] === undefined ? FOOT[1] : v[1], v[2] || 0], k: [s * .15, 0, -1], flat: 1, toe: [s * .14, 0, -1], up: Y }); return { L: one(1, l), R: one(-1, r) }; };
const hang = (l, r = l) => { const one = (s, v) => ({ w: [s * v[0], v[1], v[2]], f: [s * -.08, -1, -.05], m: [s * -.25, 0, 1], e: [s * .7, 0, 1], c: [10, 26, 10], up: 0 }); return { L: one(1, l), R: one(-1, r) }; };
const STAND = {
  p: [0, HIP[1] - .012, 0], turn: [0, 0, 0], spine: [-4, 0, 0], chest: [-10, 0, 0], neck: [-6, 0, 0], head: [14, 0, 0], jaw: 10,
  arms: hang([.19, .418, -.02]), legs: legs([.066, .054, -.01], [.066, .054, .03]),
};
// it stands far too still, its head slowly falling to one side, then snapping to the other
const standing = u => {
  const br = Math.sin(u * Math.PI * 4), tilt = cyc(u, [[0, 4], [.42, 26], [.5, 27], [.525, -20], [.56, -17], [.8, -19], [.9, -6]]), s = change(STAND, {});
  s.p = [.006 * Math.sin(u * Math.PI * 2), STAND.p[1] + .003 * br, 0]; s.chest = [-10 + 1.6 * br, 2 * Math.sin(u * Math.PI * 2), 1.5 * Math.sin(u * Math.PI * 2)];
  s.neck = [-6, 0, tilt * .35]; s.head = [14, tilt * -.25, tilt * .75]; s.jaw = cyc(u, [[0, 22], [.45, 18], [.53, 0], [.7, 6]]);
  for (const q of "LR") { const o = q === "L" ? 0 : .45, w = Math.sin((u + o) * Math.PI * 4); s.arms[q] = { ...s.arms[q], w: add(s.arms[q].w, [0, .004 * br, .006 * w]), c: [cyc(u + o, [[0, 6], [.3, 20], [.5, 4], [.55, 30], [.62, 8]]), cyc(u + o, [[0, 16], [.35, 48], [.5, 14], [.57, 56], [.66, 20]]), 10 + 8 * w] }; }
  return s;
};
const laughing = u => {
  const low = cyc(u, [[0, .1], [.12, 1], [.36, 1], [.5, 0], [.85, 0]]), roar = cyc(u, [[0, 0], [.38, -.1], [.52, 1], [.78, .95], [.92, .15]]);
  const ha = Math.abs(Math.sin(u * Math.PI * 14)) * (.45 * low + roar) + .06, sway = Math.sin(u * Math.PI * 4), s = change(STAND, {});
  s.p = [.012 * sway, STAND.p[1] - .03 * low - .02 * roar - .012 * ha, .015 * low]; s.turn = [-4 * low + 5 * roar, 0, 2 * sway];
  s.spine = [-4 - 8 * low + 10 * roar, 0, 3 * sway]; s.chest = [-12 - 14 * low + 16 * roar + 6 * ha, 5 * sway, 0]; s.neck = [-6 + 8 * roar, 0, 8 * low];
  s.head = [16 + 20 * low + 22 * roar + 5 * ha, 0, 24 * low + 14 * sway * roar]; s.jaw = 4 + 22 * (1 - ha) * (.35 * low + roar);
  for (const q of "LR") { const o = q === "L" ? 1 : -1; s.arms[q] = { ...s.arms[q], w: [o * (.2 + .015 * low + .11 * roar), .43 + .03 * low + .15 * roar + .014 * ha, -.03 - .1 * low - .13 * roar], f: [o * (.05 + .3 * roar), -1 + .55 * roar, -.1 - .3 * low - .5 * roar], m: [o * (-.25 - .2 * roar), .55 * roar - .1 * low, 1 - .75 * roar], e: [o, 0, .9], up: 8 * ha * (low + roar), c: [12 + 14 * ha, 40 + 26 * ha, 18] }; }
  return s;
};
// three slow knocks, 0.9 s apart as in the mod; the other palm slides down the door, the head creeps over to listen
const DOOR = -.36, KNOCKS = [36, 63, 90];
const knocking = u => {
  const i = u * 144, near = S(i, 2, 26) * (1 - S(i, 116, 144)), hit = Math.max(...KNOCKS.map(k => i <= k ? S(i, k - 5, k) ** 2 : 1 - S(i, k + 1, k + 9))), pull = Math.max(...KNOCKS.map(k => S(i, k - 15, k - 6) * (1 - S(i, k - 5, k))));
  const ear = hermite([[0, 0], [30, 6], [60, 12], [92, 16], [106, 36], [116, 36], [144, 0]], i, false), s = change(STAND, {}), to = (a, b) => mid(a, b, near);
  s.p = to(STAND.p, [.01, .63, .02]); s.turn = [-4 * near, 0, 0]; s.spine = [-4 - 5 * near, 3 * near, 0]; s.chest = [-10 - 8 * near - 3 * hit * near, 6 * near - 5 * hit * near, 0]; s.neck = [-6, 0, ear * .3]; s.head = [14 + 12 * near, -8 * near, ear]; s.jaw = 10 * (1 - near) + near * hermite([[0, 0], [92, 0], [108, 24], [144, 10]], i, false);
  s.arms.R = { w: to(STAND.arms.R.w, [-.09, .85 + .01 * pull, DOOR + .092 + .11 * pull + .035 * (1 - hit)]), f: to(STAND.arms.R.f, [.12, .12 + .7 * pull, -1]), m: to(STAND.arms.R.m, [0, -1, -.1 - .5 * pull]), e: to([-.7, 0, 1], [-1, .15, .35]), c: to([10, 26, 10], [74, 120, 50]), up: 6 * near };
  s.arms.L = { w: add(to(STAND.arms.L.w, [.15, .9 - .1 * S(i, 26, 116), DOOR + .03]), [.02, 0, .5 * near * near * (1 - near) + .3 * near * (1 - near)]), f: add(to(STAND.arms.L.f, [.12, 1, -.06]), [0, 0, -2.4 * near * (1 - near)]), m: add(to(STAND.arms.L.m, [0, -.06, -1]), [0, -4 * near * (1 - near), 0]), e: to([.7, 0, 1], [1, -.3, .5]), c: to([10, 26, 10], [-4 + 10 * hit, 14 + 8 * hit, 6]), th: 34 * near, up: 6 * near };
  return s;
};
const CROUCH = change(STAND, {
  p: [0, .4, .05], turn: [-22, 0, 0], spine: [-14, 0, 0], chest: [-16, 0, 0], neck: [6, 0, 0], head: [38, 0, 0], jaw: 4,
  arms: { L: { w: [.27, .2, -.13], f: [.15, -.8, -.6], m: [-.2, -.6, .75], e: [.9, .4, .5], c: [-8, 40, 0] }, R: { w: [-.27, .2, -.13], f: [-.15, -.8, -.6], m: [.2, -.6, .75], e: [-.9, .4, .5], c: [-8, 40, 0] } },
  legs: { L: { a: [.13, .054, -.03], k: [.55, .1, -1] }, R: { a: [-.13, .054, .07], k: [-.55, .1, -1] } },
});
const AIR = change(STAND, {
  p: [0, .7, 0], turn: [-38, 0, 0], spine: [-6, 0, 0], chest: [-4, 0, 0], neck: [10, 0, 0], head: [30, 0, 0], jaw: 0,
  arms: { L: { w: [.16, .92, -.93], f: [.1, .15, -1], m: [-.3, -1, 0], e: [1, -.1, .1], c: [-10, 30, -10], up: 12 }, R: { w: [-.16, .86, -.95], f: [-.1, .15, -1], m: [.3, -1, 0], e: [-1, -.1, .1], c: [-10, 30, -10], up: 12 } },
  legs: { L: { a: [.11, .26, .38], k: [.3, -.4, -1], flat: 0 }, R: { a: [-.1, .4, .22], k: [-.4, -.1, -1], flat: 0 } },
});
const mirror = s => { const m = v => [-v[0], v[1], v[2]], t = v => [v[0], -v[1], -v[2]], a = x => ({ ...x, w: m(x.w), f: m(x.f), m: m(x.m), e: m(x.e) }), l = x => ({ ...x, a: m(x.a), k: m(x.k), toe: m(x.toe), up: m(x.up) });
  return { ...s, p: m(s.p), turn: t(s.turn), spine: t(s.spine), chest: t(s.chest), neck: t(s.neck), head: t(s.head), arms: { L: a(s.arms.R), R: a(s.arms.L) }, legs: { L: l(s.legs.R), R: l(s.legs.L) } }; };
const DODGE = change(STAND, {         // to its left: one long step, the body folding out of the line
  p: [.2, .52, .04], turn: [-6, -14, -20], spine: [-6, 0, -16], chest: [-8, 0, -20], neck: [0, 0, 14], head: [16, 10, 26], jaw: 0,
  arms: { L: { w: [.42, .42, -.1], f: [.35, -.9, -.2], m: [-.6, -.3, .7], e: [.9, .3, .6], c: [-10, 40, 0] }, R: { w: [-.03, .52, -.22], f: [-.35, -.8, -.4], m: [.4, -.2, .8], e: [-.8, .3, .7], c: [10, 44, 14] } },
  legs: { L: { a: [.33, .054, -.03], k: [.5, 0, -1] }, R: { a: [-.05, .06, .05], k: [.1, 0, -1] } },
});
const settle = change(STAND, { p: [.03, .6, .01], chest: [-14, 0, 4], jaw: 12 });

// ---- the list ------------------------------------------------------------------------------------------------------------------------------
const L = { L: "neck", R: "floor" }, N2 = { L: "floor", R: "neck" }, BB = { L: "neck", R: "neck" }, W1 = { L: "bar", R: "floor" }, W2 = { L: "floor", R: "bar" }, WW = { L: "bar", R: "bar" };
// an arm that holds something, as plain directions, so it can go over into other poses
const plainArm = (q, a) => { const h = HUMAN[q], d = v => { const p = at(v, a.D); return p; }; return { w: a.w, f: d(h.f), m: d(h.m), e: a.e, c: [62, 0, 40], up: a.up || 0, hold: 1 }; };
const memo = f => { const m = {}; return (...a) => m[JSON.stringify(a)] ||= f(...a); };
const lieOf = memo((kind, hands) => { const { s } = defend(0, kind, hands); return strip({ ...s, arms: Object.fromEntries(["L", "R"].map(q => [q, plainArm(q, s.arms[q])])) }); });
const pinOf = memo(hands => strip(choke(0, hands)));
const strip = s => { const o = JSON.parse(JSON.stringify(s)); o.jaw = o.jaw || 0; for (const q of "LR") { for (const n of ["D", "F", "G"]) delete o.arms[q][n]; o.arms[q].up = o.arms[q].up || 0; o.arms[q].th = o.arms[q].th || 0; o.arms[q].hold = o.arms[q].hold || 0; o.legs[q].toe = o.legs[q].toe || [0, 0, -1]; o.legs[q].up = o.legs[q].up || Y; } return o; };
// kicked off: up and back in an arc, lands on its feet and one hand, rises
const FLY = change(strip(AIR), { p: [0, .56, .16], turn: [26, 0, 6], spine: [-16, 0, 0], chest: [-18, 0, 4], neck: [-10, 0, 0], head: [-6, 0, 0], jaw: 0,
  arms: { L: { w: [.3, .75, -.42], f: [.3, .5, -.8], m: [-.3, -.8, -.4], e: [1, .2, .3], c: [-14, 16, -10], up: 10 }, R: { w: [-.34, .68, -.36], f: [-.4, .4, -.8], m: [.3, -.8, -.4], e: [-1, .2, .3], c: [-14, 16, -10], up: 10 } },
  legs: { L: { a: [.17, .3, -.3], k: [.4, .8, -.5], flat: 0 }, R: { a: [-.12, .2, -.24], k: [-.5, .8, -.4], flat: 0 } } });
const LANDED = change(strip(CROUCH), { p: [0, .3, .16], turn: [-30, 0, -4], chest: [-22, 0, 0], head: [46, 0, -8], jaw: 6,
  arms: { L: { w: [.25, .075, -.2], f: [.2, -.6, -.75], m: [-.05, -.75, .6], c: [-30, 22, -10] }, R: { w: [-.32, .32, -.1], c: [0, 46, 10] } }, legs: { L: { a: [.17, .054, .02], k: [.7, .3, -1] }, R: { a: [-.16, .054, .16], k: [-.7, .2, -1] } } });
const RISE = change(strip(STAND), { p: [0, .56, .1], turn: [-10, 0, 0], chest: [-18, 0, 0], head: [26, 0, 10], jaw: 14, arms: { L: { w: [.23, .36, -.1] }, R: { w: [-.24, .38, -.06] } }, legs: { L: { a: [.12, .054, .05] }, R: { a: [-.12, .054, .12] } } });
const thrown = (u, PIN) => tween([[0, PIN], [.1, change(PIN, { p: add(PIN.p, [0, .06, .01]), chest: [-6, 0, 0], head: [-20, 0, 8], jaw: 0 })], [.3, FLY], [.38, change(FLY, { p: [0, .5, .18] })], [.52, LANDED], [.62, change(LANDED, { p: [0, .31, .15] })], [.82, RISE], [1, strip(STAND)]], u);
const MOVES = {                       // Mimic: name -> frames, loop, spec at u
  Stand: [120, true, standing], Laugh: [105, true, laughing], KnockDoor: [144, false, knocking],
  DodgeLeft: [18, false, u => tween([[0, STAND], [.18, change(STAND, { p: [-.02, .6, 0], turn: [-4, 0, 6], jaw: 4 })], [.5, DODGE], [.68, DODGE], [1, STAND]], u)],
  DodgeRight: [18, false, u => mirror(MOVES.DodgeLeft[2](u))],
  WindUp: [15, false, u => tween([[0, STAND], [.75, CROUCH], [1, change(CROUCH, { p: [0, .375, .075], head: [44, 0, 0], jaw: 0 })]], u)],
  Leap: [14, false, u => tween([[0, change(strip(CROUCH), { p: [0, .375, .075], head: [44, 0, 0], jaw: 0 })], [.35, change(strip(AIR), { p: [0, .6, .03], legs: { L: { a: [.1, .1, .3] }, R: { a: [-.1, .16, .24] } } })], [.7, strip(AIR)], [1, change(strip(AIR), { p: [0, .56, 0], turn: [-34, 0, 0], jaw: 12 })]], u)],
  Choke_LeftHand: [LOOP, true, u => choke(u, L)], Choke_RightHand: [LOOP, true, u => choke(u, N2)], Choke_BothHands: [LOOP, true, u => choke(u, BB)],
  Weapon2H_LeftHand: [LOOP, true, u => choke(u, W1)], Weapon2H_RightHand: [LOOP, true, u => choke(u, W2)], Weapon2H_BothHands: [LOOP, true, u => choke(u, WW)],
};
// where the Mimic itself goes meanwhile, forwards (+) or back (-) from its place over the player; in the game the mod moves it
for (const [n, h] of Object.entries({ Choke_LeftHand: L, Choke_RightHand: N2, Choke_BothHands: BB, Weapon2H_LeftHand: W1, Weapon2H_RightHand: W2, Weapon2H_BothHands: WW })) {
  MOVES["Land_" + n] = [14, false, u => land(u, h)]; MOVES["ThrownOff_" + n] = [48, false, u => thrown(u, pinOf(h))];       // every landing and ending belongs to one hold
}
const TRAVEL = {
  Leap: [[0, -1.9], [.3, -1.8], [1, -.98]], Land: [[0, -.98], [.2, -.72], [.38, -.5], [.62, -.14], [.8, 0]],
  ThrownOff: [[0, 0], [.17, 0], [.23, -.12], [.32, -.62], [.42, -1.2], [.52, -1.55], [.7, -1.7], [1, -1.7]],
};
function land(u, hands) {
  const pin = pinOf(hands), bar = hands.L === "bar" || hands.R === "bar", two = hands.L === hands.R, kind = bar ? "two" : "blunt";
  const s = tween([[0, change(strip(AIR), { p: [0, .56, 0], turn: [-34, 0, 0], jaw: 20 })], [.38, change(pin, { p: [0, .43, .02], turn: [-30, 0, 0], chest: [-10, 0, 0], head: [6, 0, 0], jaw: 26, legs: { L: { a: [.2, .16, .22], k: [.4, -.2, -1], flat: 0 }, R: { a: [-.2, .13, .24], k: [-.4, -.2, -1], flat: 0 } } })], [.7, change(pin, { p: add(pin.p, [0, -.03, 0]), chest: [-30, 0, 0], jaw: 0 })], [1, pin]], u);
  const D = human(fallen(u, kind, hands)), T = at(THROAT, D.Bip01_Neck), tr = hermite(TRAVEL.Land, u, false), g = S(u, 0, .3), up = 1 - S(u, .2, .7);
  for (const q of "LR") {
    const W = q === "L" ? -1 : 1, a = s.arms[q];
    if (hands[q] === "floor") {     // the free hand comes down beside their head
      const k = S(u, .3, .74), h = pin.arms[q]; s.arms[q] = { ...a, w: add(mid(a.w, add(h.w, [0, 0, tr]), k), [-W * .1 * Math.sin(Math.PI * k), .05 * Math.sin(Math.PI * k), 0]) }; continue;
    }
    let h = bar ? onBar(q, fallenBar(u), two) : onNeck(q, T, two, tug(0), bang(0));
    if (!bar) {
      const f = unit(mid(dirM(h.f), [W * .5, .35, .8], up)), m = unit(mid(dirM(h.m), [W * -.8, -.25, .45], up)), place = add(add(T, [W * (two ? .014 : 0), .012, two ? W * .006 : 0]), m, -.012);
      h = { ...h, w: toM(add(place, f, -.044)), f: dirM(f), m: dirM(m) };
    }
    const wide = add(mid(a.w, add(h.w, [0, 0, tr]), g), [-W * .13 * Math.sin(Math.PI * g), 0, 0]);       // round the body, not through it
    s.arms[q] = { ...a, w: wide, f: unit(mid(a.f, h.f, g)), m: unit(mid(a.m, h.m, g)) };
  }
  return s;
}
// the player's side
const REST = { p: [...PJ.Bip01_Pelvis], turn: [0, 0, 0], spine: [0, 0, 0], chest: [0, 0, 0], neck: [0, 0, 0], head: [0, 0, 0], jaw: 0,
  arms: Object.fromEntries(["L", "R"].map(q => { const o = q === "L" ? 1 : -1; return [q, { w: PJ[`Bip01_${q}_Hand`], f: [0, -1, 0], m: [-o, 0, 0], e: [o * .4, 0, 1], c: [20, 0, 10], up: 0, th: 0, hold: 0 }]; })),
  legs: Object.fromEntries(["L", "R"].map(q => [q, { a: PJ[`Bip01_${q}_Foot`], k: [0, 0, -1], flat: 1, toe: [0, 0, -1], up: Y }])) };
const kickPose = (z, y, w) => ({ L: { a: [w, y, z], k: [.45, .9, -.15], flat: 0 }, R: { a: [-w, y, z], k: [-.45, .9, -.15], flat: 0 } });
const freeArms = { L: { w: [.27, .06, .36], f: [.8, -.1, .3], m: [0, -1, 0], e: [.2, -.2, -1], c: [8, 0, 0], up: 0, th: 0, hold: 0 }, R: { w: [-.27, .06, .36], f: [-.8, -.1, .3], m: [0, -1, 0], e: [-.2, -.2, -1], c: [8, 0, 0], up: 0, th: 0, hold: 0 } };
function unbend(m) {                  // the three angles bend() makes this turn from
  let a = [0, 0, 0]; const miss = v => sub(bend(v).slice(0, 11), m.slice(0, 11)), sum = v => v.reduce((t, x) => t + x * x, 0);
  let step = 20, best = sum(miss(a));
  while (step > .01) { let better = false; for (let i = 0; i < 3; i++) for (const d of [step, -step]) { const v = [...a]; v[i] += d; const e = sum(miss(v)); if (e < best) { best = e; a = v; better = true; } } if (!better) step /= 2; }
  return a;
}
const stanceOf = memo(kind => {
  const t = fs.readFileSync(GAME + "anims_X/Bob/" + (kind === "two" ? "Bob_IdleAimBat" : "Bob_IdleAim1Hand") + ".x", "utf8"), c = clip(t), G = pose(c, frames(t), 0), D = {}, o = { arms: {}, legs: {}, jaw: 0 };
  for (const n in PJ) if (G[n]) D[n] = turnOnly(mul(inverse(stand[n]), G[n]));
  const rel = (n, p) => unbend(mul(D[n], inverse(D[p]))), P = n => pos(G[n]);
  o.p = P("Bip01_Pelvis"); o.turn = unbend(D.Bip01_Pelvis); o.spine = rel("Bip01_Spine", "Bip01_Pelvis"); o.chest = rel("Bip01_Spine1", "Bip01_Spine"); o.neck = rel("Bip01_Neck", "Bip01_Spine1"); o.head = rel("Bip01_Head", "Bip01_Neck");
  for (const q of "LR") {
    const B = n => `Bip01_${q}_${n}`, H = D[B("Hand")];
    o.arms[q] = { w: P(B("Hand")), f: at(HUMAN[q].f, H), m: at(HUMAN[q].m, H), e: sub(P(B("Forearm")), P(B("UpperArm"))), c: [40, 0, 25], up: 0, th: 0, hold: 0 };
    o.legs[q] = { a: P(B("Foot")), k: sub(P(B("Calf")), P(B("Thigh"))), flat: 1, toe: at([0, 0, -1], D[B("Foot")]), up: at(Y, D[B("Foot")]) };
  }
  const W = G.Bip01_Prop1, T = turnOnly(W), g = kind === "two" ? TWO : ONE;
  o.weapon = kind === "two" ? { c: at([0, BAR.mid, 0], W), d: at(Y, T), palm: at(palmIn(g, "R"), T) } : { w: held(ONE, "R", W).w, d: at(Y, T), palm: at(palmIn(g, "R"), T) };
  return o;
});
// hit in the chest: knees give, arms fly up, down on the back
function fallen(u, kind, hands) {
  const { weapon, ...from } = stanceOf(kind), LIE = lieOf(kind, hands);
  return tween([[0, from], [.4, change(REST, { p: [0, .34, .1], turn: [42, 0, 0], spine: [-10, 0, 0], chest: [-14, 0, 0], neck: [-10, 0, 0], head: [-8, 0, 0], arms: { L: { w: [.26, .42, .08], f: [.5, .3, -.8] }, R: { w: [-.26, .42, .08], f: [-.5, .3, -.8] } }, legs: { L: { a: [.08, .12, -.2], flat: .4 }, R: { a: [-.08, .07, -.16], flat: .6 } } })], [.72, change(LIE, { p: [0, .085, .15], head: [16, 0, 0] })], [1, LIE]], u);
}
// what the player holds, from standing until flat on the back (1 = frame 0 of the hold clips)
const way = (keys, u) => tween(keys, u);
const fallenBar = u => way([[0, stanceOf("two").weapon], [.4, { c: [0, .5, .12], d: [.97, .22, -.1], palm: [0, .6, -.8] }], [.72, { ...barAt(0), c: [0, .3, .33], palm: [0, 1, .05] }], [1, { ...barAt(0), palm: [0, 1, .12] }]], u);
const first = memo((kind, hands) => swings[kind](0, mimic(choke(0, hands))));
const fallenArm = (u, kind, hands) => way([[0, stanceOf(kind).weapon], [.4, { w: [-.28, .44, .13], d: [-.3, .8, -.3], palm: [.9, .3, -.2] }], [.72, { ...first(kind, hands), w: add(first(kind, hands).w, [-.03, .02, 0]) }], [1, first(kind, hands)]], u);
function arm(s, kind, u, hands, bar, one, elbows) {      // elbows: [where they are to go, how far that has got] per side
  let weapon = null;
  if (kind === "two") { weapon = across(bar(u)); s.arms = twoArms(weapon); }
  else if (kind !== "bare") { weapon = inHand(one(u, kind, hands)); s.arms = { L: s.arms.L, R: oneArm(weapon, kind === "blade") }; }
  if (elbows) for (const q of "LR") { const [e, k] = elbows(q); s.arms[q].e = mid(unit(s.arms[q].e), unit(e), k); }
  return { s, weapon };
}
const down = (u, kind, hands) => {
  const o = arm(fallen(u, kind, hands), kind, u, hands, fallenBar, fallenArm, q => [stanceOf(kind).arms[q].e, 1 - S(u, 0, .4)]), k = 1 - S(u, .05, .45);
  if (kind === "two") for (const q of "LR") { const a = o.s.arms[q], b = held(AIM, q, o.weapon); o.s.arms[q] = { ...a, w: mid(a.w, b.w, k), D: blend(a.D, b.D, k), F: blend(a.F, b.F, k), G: blend(a.G, b.G, k) }; }       // from the grip of the stance to the wide one
  return o;
};
// propped up on the elbows: upper arms down to the floor beside the ribs, forearms up, fists in front of the chest
const LA = len(sub(PJ.Bip01_L_Forearm, PJ.Bip01_L_UpperArm)), LB = len(sub(PJ.Bip01_L_Hand, PJ.Bip01_L_Forearm));
function prop(q, D, lean) {
  const o = q === "L" ? 1 : -1, A = at(PJ[`Bip01_${q}_UpperArm`], D.Bip01_Spine1), y = -Math.min(.96 * LA, Math.max(.02, A[1] - .032)), h = Math.sqrt(LA * LA - y * y), E = add(add(A, [0, y, 0]), unit([o * .75, 0, -.65]), h), f = unit([-o * lean[0], lean[1], lean[2]]);
  return { w: add(E, f, LB), f, m: [-o, 0, 0], e: sub(E, A) };
}
// the kick that frees them. Two hands on a weapon: heave it away, both feet after it. Club: one last blow, then one foot.
// Blade: one last stab, and the foot pushes it off the blade. Empty hands: both feet.
const bothFeet = { up: kickPose(.0, .27, .1), hit: kickPose(.08, .3, .075), out: { L: { a: [.06, .46, -.02], k: [.3, .9, -.2], flat: 0 }, R: { a: [-.06, .45, -.02], k: [-.3, .9, -.2], flat: 0 } }, down: { L: { a: [.07, .3, -.21], k: [.3, .9, -.2], flat: .1 }, R: { a: [-.07, .26, -.22], k: [-.3, .9, -.2], flat: .1 } } };
const brace = { a: [.12, .055, -.12], k: [.5, 1, -.3], flat: 1 };
const oneFoot = Object.fromEntries(Object.entries(bothFeet).map(([n, l]) => [n, { L: brace, R: l.R }]));
const heave = u => way([[0, { ...barAt(0), palm: [0, 1, .12] }], [.12, { c: [0, .22, .34], d: [1, .1, 0], palm: [0, 1, .12] }], [.28, { c: [.01, .42, .3], d: [1, -.08, 0], palm: [0, 1, 0] }], [.45, { c: [.01, .4, .28], d: [1, .12, .05], palm: [0, 1, -.1] }], [.75, { c: [0, .24, .3], d: [.95, .2, .1], palm: [0, 1, 0] }], [1, { c: [0, .215, .29], d: [.95, .16, .1], palm: [0, 1, 0] }]], u);
const lastBlow = (u, kind, hands) => {
  const f = first(kind, hands);
  if (kind === "blunt") return way([[0, f], [.1, { w: [-.33, .17, .44], d: [-.85, .4, .35], palm: [.8, .5, 0] }], [.2, { w: [-.12, .33, .42], d: [.2, .85, .45], palm: [.95, -.2, 0] }], [.3, { w: [-.04, .28, .44], d: [.65, .5, .4], palm: [.5, -.85, 0] }], [.5, { w: [-.2, .22, .38], d: [-.1, .9, .1], palm: [.95, 0, 0] }], [1, { w: [-.2, .22, .38], d: [-.1, .9, .1], palm: [.95, 0, 0] }]], u);
  const deep = swings.blade(.3, mimic(choke(0, hands))), back = k => ({ ...deep, w: add(deep.w, deep.d, k) });
  return way([[0, f], [.08, back(-.12)], [.17, deep], [.25, back(.01)], [.34, back(-.09)], [.46, { ...back(-.17), palm: [.3, .1, -.9] }], [1, { ...back(-.17), palm: [.3, .1, -.9] }]], u);
};
function kicked(u, kind, hands) {
  const f = kind === "two" || kind === "bare" ? bothFeet : oneFoot, lean = f === oneFoot ? 7 : 0, LIE = lieOf(kind, hands);
  const push = { L: { w: [.13, .25, .33], e: [.35, -.2, -1] }, R: { w: [-.13, .25, .33], e: [-.35, -.2, -1] } };
  const s = tween([[0, LIE], [.18, change(LIE, { arms: push, turn: [82, 0, lean], legs: f.up, head: [-4, 0, 0] })],
    [.3, change(LIE, { arms: push, turn: [72, 0, lean], p: [0, .1, .16], spine: [-15, 0, 0], chest: [-20, 0, 0], head: [-10, 0, 0], legs: f.hit })],
    [.42, change(LIE, { arms: push, turn: [77, 0, lean], p: [0, .11, .15], spine: [-14, 0, 0], chest: [-20, 0, 0], head: [-10, 0, 0], legs: f.out })], [.58, change(LIE, { arms: push, turn: [82, 0, lean * .5], p: [0, .09, .15], spine: [-12, 0, 0], chest: [-18, 0, 0], head: [-10, 0, 0], legs: f.down })],
    [1, change(LIE, { arms: push, p: [0, .08, .15], turn: [87, 0, 0], spine: [-8, 0, 0], chest: [-14, 0, 0], neck: [-4, 0, 0], head: [-4, 0, 0], legs: { L: { a: [.07, .06, -.24], k: [.2, 1, 0], flat: .3 }, R: { a: [-.09, .055, -.24], k: [-.3, 1, 0], flat: .3 } } })]], u);
  const D = human(s), P = { L: prop("L", D, [.3, .9, .1]), R: prop("R", D, [.3, .9, .1]) }, g = S(u, .14, .3), late = kind === "two" ? S(u, .28, .44) : S(u, .24, .4);
  for (const q of "LR") { const a = s.arms[q], b = P[q]; s.arms[q] = { ...a, w: add(mid(a.w, b.w, g), [0, .04 * Math.sin(Math.PI * g), 0]), f: unit(mid(a.f, b.f, g)), m: unit(mid(a.m, b.m, g)), e: mid(unit(a.e), unit(b.e), g), hold: 1 }; }
  const bar = u => { const h = heave(u), c = add(mid(P.L.w, P.R.w, .5), [0, .055, -.03]); return { c: mid(h.c, c, late), d: unit(mid(h.d, [1, .1, .05], late)), palm: unit(mid(h.palm, [0, .8, -.6], late)) }; };
  const one = (u, kind, hands) => { const b = lastBlow(u, kind, hands); return { w: mid(b.w, P.R.w, late), d: unit(mid(unit(b.d), unit([.1, .85, -.1]), late)), palm: unit(mid(unit(b.palm), [.95, 0, -.25], late)) }; };
  return arm(s, kind, u, hands, bar, one, q => [P[q].e, kind === "two" || kind !== "bare" && q === "R" ? late : 0]);
}
const PLAYER = {}, KINDS = { two: ["2H", "Bat"], blunt: ["1HBlunt", "Hammer"], blade: ["1HBlade", "Knife"], bare: ["Bare", ""] }, PAIRS = [];
for (const [kind, [tag, thing]] of Object.entries(KINDS)) {
  const two = kind === "two", way2 = two ? "Weapon2H" : "Choke", put = (name, row) => { if (!PLAYER[name]) { row.weapon = thing && "Weapon_" + thing; PLAYER[name] = row; } return name; };
  for (const [h, hands] of [["LeftHand", two ? W1 : L], ["RightHand", two ? W2 : N2], ["BothHands", two ? WW : BB]]) {
    const vs = two ? "" : "_vs_" + h, own = two ? WW : hands;       // both hands on the weapon: the player does the same whatever the Mimic holds it with
    PAIRS.push([`Mimic_Land_${way2}_${h}`, put(`Player_KnockedDown_${tag}${vs}`, [14, false, u => down(u, kind, own)]), thing]);
    PAIRS.push([`Mimic_${way2}_${h}`, put(two ? "Player_2H_Hold" : `Player_${tag}${vs}`, [LOOP, true, u => defend(u, kind, own)]), thing]);
    PAIRS.push([`Mimic_ThrownOff_${way2}_${h}`, put(`Player_KickOff_${tag}${vs}`, [33, false, u => kicked(u, kind, own)]), thing]);
  }
}

// ---- over fences (approved 2026-12-27; WAIT = names of moves the owner hasn't approved yet, they stay out of the game) -----------------------------------------------------------------------
const FENCE = require("./mimic_fences.js")({ hermite, tween, change, strip, STAND }), STRIKES = require("./mimic_strikes.js")({ hermite, tween, change, strip, STAND, door: DOOR, mimic, J, at, turnOnly }), CLIMB = require("./mimic_climb.js")({ hermite, tween, change, fence: FENCE }), WAIT = [...STRIKES.wait, ...CLIMB.wait];
const UP = process.argv.includes("--game") ? CLIMB.game() : { moves: {} };          // only make-mimic-probe-moves.js needs those
Object.assign(MOVES, FENCE.moves, STRIKES.moves, CLIMB.moves, UP.moves); Object.assign(TRAVEL, FENCE.travel);

// ---- the change: the copy breaks down onto its hands, the Mimic unfolds out of the same pose --------------------------------------------
// Two clips on two skeletons. Frame SWAP is the one where the bodies are exchanged: hips, hands and feet are in the same places.
const SWAP = 22, CHANGE = 56, FEET = { L: [.1, 0, -.02], R: [-.09, 0, .1] }, PALMS = { L: [.15, 0, -.29], R: [-.14, 0, -.24] };
const spot = (v, y) => [v[0], y, v[2]];
const DOWN4 = change(REST, { p: [0, .25, .1], turn: [-64, 0, 0], spine: [-14, 0, 0], chest: [-18, 0, 0], neck: [-14, 0, 0], head: [-16, 0, 6],
  arms: { L: { w: spot(PALMS.L, .05), f: [.25, -.12, -1], m: [0, -1, .1], e: [.9, .4, .4], c: [4, 0, 0], th: 10 }, R: { w: spot(PALMS.R, .05), f: [-.25, -.12, -1], m: [0, -1, .1], e: [-.9, .4, .4], c: [4, 0, 0], th: 10 } },
  legs: { L: { a: spot(FEET.L, PJ.Bip01_L_Foot[1]), k: [.5, .1, -1] }, R: { a: spot(FEET.R, PJ.Bip01_R_Foot[1] + .03), k: [-.5, .1, -1], toe: [0, -.45, -1], up: [0, 1, -.45] } } });
const clutch = { L: { w: [.07, .56, -.13], f: [-.8, .1, -.3], m: [.1, .1, 1], e: [1, -.2, .4], c: [30, 0, 15] }, R: { w: [-.08, .6, -.13], f: [.8, .1, -.3], m: [-.1, .1, 1], e: [-1, -.2, .4], c: [30, 0, 15] } };
const breaking = u => {
  const { weapon, ...from } = stanceOf("bare"), i = u * CHANGE, feet = y => ({ L: { a: spot(FEET.L, PJ.Bip01_L_Foot[1]) }, R: { a: spot(FEET.R, PJ.Bip01_R_Foot[1] + y) } });
  return tween([[0, from],
    [5, change(REST, { p: [0, PJ.Bip01_Pelvis[1] - .01, .03], turn: [6, 0, 0], spine: [8, 0, 0], chest: [16, 0, 5], neck: [10, 0, 6], head: [22, 0, 12], arms: { L: { w: [.27, .52, .06], f: [-.15, -.95, -.25], m: [-.9, .1, .35], e: [.5, 0, 1], c: [-6, 0, 0] }, R: { w: [-.27, .54, .06], f: [.15, -.95, -.25], m: [.9, .1, .35], e: [-.5, 0, 1], c: [-6, 0, 0] } }, legs: feet(0) })],
    [11, change(REST, { p: [0, .42, .09], turn: [-20, 0, -3], spine: [-14, 0, -3], chest: [-24, 0, -4], neck: [-12, 0, -8], head: [-14, 0, -18], arms: clutch, legs: feet(0) })],
    [17, change(DOWN4, { p: [0, .23, .09], chest: [-8, 0, 0], head: [6, 0, 0] })],
    [SWAP, DOWN4]], i);
};
const MDOWN = change(strip(CROUCH), { p: [0, .27, .1], turn: [-48, 0, 0], spine: [-18, 0, 0], chest: [-22, 0, 0], neck: [-14, 0, 0], head: [-14, 0, 6], jaw: 22,
  arms: { L: { w: spot(PALMS.L, .085), f: [.3, -.3, -.9], m: [0, -.95, .3], e: [.9, .8, .4], c: [-24, 80, 46], th: 30, up: 0 }, R: { w: spot(PALMS.R, .085), f: [-.3, -.3, -.9], m: [0, -.95, .3], e: [-.9, .8, .4], c: [-24, 80, 46], th: 30, up: 0 } },
  legs: { L: { a: spot(FEET.L, .054), k: [.7, .2, -1] }, R: { a: spot(FEET.R, .054), k: [-.7, .2, -1] } } });
const mfeet = { L: { a: spot(FEET.L, .054), k: [.35, 0, -1] }, R: { a: spot(FEET.R, .054), k: [-.35, 0, -1] } };
const unfolding = u => {
  const roar = { p: [0, HIP[1] - .03, .02], turn: [8, 0, 0], spine: [12, 0, 0], chest: [18, 0, 0], neck: [14, 0, 0], head: [30, 0, -6], jaw: 0, legs: mfeet,
    arms: { L: { w: [.46, .8, .08], f: [.6, -.3, -.7], m: [-.2, -.7, -.7], e: [.5, .1, 1], c: [-14, 44, -8], th: 30, up: 14 }, R: { w: [-.46, .84, .06], f: [-.6, -.3, -.7], m: [.2, -.7, -.7], e: [-.5, .1, 1], c: [-14, 44, -8], th: 30, up: 14 } } };
  const end = change(strip(CROUCH), { p: [0, .375, .075], head: [44, 0, 0], jaw: 0 });
  return tween([[SWAP, MDOWN],
    [27, change(MDOWN, { p: [0, .36, .08], turn: [-54, 0, 0], spine: [-26, 0, 0], chest: [-26, 0, 0], head: [-22, 0, -14], jaw: 14, arms: { L: { e: [1, 1.3, .2], up: 14 }, R: { e: [-1, 1.3, .2], up: 14 } } })],
    [32, change(MDOWN, { p: [0, .5, .06], turn: [-34, 0, 0], spine: [-14, 0, 0], chest: [-10, 0, 0], neck: [0, 0, 0], head: [10, 0, 10], jaw: 8, arms: { L: { w: [.32, .34, -.3], f: [.4, -.8, -.4], m: [-.2, -.5, .7], c: [0, 40, 10], up: 10 }, R: { w: [-.32, .4, -.26], f: [-.4, -.8, -.4], m: [.2, -.5, .7], c: [0, 40, 10], up: 10 } } })],
    [39, change(end, roar)], [44, change(end, { ...roar, p: [.01, HIP[1] - .015, .03], head: [34, 0, 8], chest: [21, 0, 0] })], [CHANGE, end]], u * CHANGE);
};
MOVES.Change = [CHANGE, false, unfolding]; PLAYER.Copy_Change = Object.assign([CHANGE, false, u => ({ s: breaking(u) })], { weapon: "" }); PAIRS.push(["Mimic_Change", "Copy_Change", ""]);

// ---- in through a window with something behind it, over that and down on all fours: the pose of the change, so either body can get up from there ------
const CRAWL = require("./mimic_crawl.js")({ hermite, tween, change, swingKeys: CLIMB.swingKeys, windowTop: CLIMB.window.TOP + CLIMB.window.TRIM, land: MDOWN, unfold: i => unfolding((SWAP + i) / CHANGE) });
Object.assign(MOVES, CRAWL.moves); WAIT.push(...CRAWL.wait); const COPY_UP = {};          // these only to look at; the game gets the pieces of CRAWL.game
if (UP.over) {
  const h = UP.travel.climb1window.length - 1 - UP.window.swing; UP.crawl = CRAWL.game({ way: -UP.travel.climb1window[h] / 1.5, up: UP.rise.climb1window[h], storey: CLIMB.STOREY, flip: CLIMB.flip }); Object.assign(MOVES, UP.crawl.moves);
  for (let n = 2; n <= 4; n++) { const k = UP.travel["climb" + n + "window"].length - 1 - UP.window.swing; UP.crawl["apart" + n] = [UP.travel["climb" + n + "window"][k] - UP.travel.climb1window[h], UP.rise["climb" + n + "window"][k] - n + 1 - UP.rise.climb1window[h]]; }
}
for (const [n, [from, z]] of Object.entries(CRAWL.info.far)) {        // the copy gets up: its half of the change backwards, only to look at (the game has it)
  const all = from + SWAP, name = "Copy_" + n; COPY_UP[name] = COPY_UP["Mimic_" + n] = from; WAIT.push(name);
  PLAYER[name] = Object.assign([all, false, u => { const s = breaking(Math.min(SWAP, all - u * all) / CHANGE), to = v => [v[0], v[1], v[2] + z]; return { s: { ...s, p: to(s.p), arms: Object.fromEntries(["L", "R"].map(q => [q, { ...s.arms[q], w: to(s.arms[q].w) }])), legs: Object.fromEntries(["L", "R"].map(q => [q, { ...s.legs[q], a: to(s.legs[q].a) }])) } }; }], { weapon: "" });
  PAIRS.push(["Mimic_" + n, name, ""]);
}

// ---- losing: first out of whichever hold it was, then the one ending ------------------------------------------------------------------
const END = require("./mimic_ending.js")({ hermite, tween, change, strip, human, mimic, PJ, HUMAN, toM, dirM, pinOf, lieOf, BB, REST, blend });
const LET = 24, floorBar = { c: [.3, .025, .36], d: [.25, 0, 1], palm: [0, 1, 0] }, floorOne = { w: [-.36, .03, .3], d: [-.4, .03, 1], palm: [0, 1, 0] };
const limp = (u, kind, hands) => {      // the grip opens, the weapon falls beside them
  const { weapon, s: was } = defend(0, kind, hands), s = tween([[0, lieOf(kind, hands)], [.35, change(lieOf(kind, hands), { head: [14, 0, 0], arms: { L: { hold: .3 }, R: { hold: .3 } } })], [1, END.LIMP]], u);
  const g = 1 - S(u, .05, .45);         // starts with exactly the grip of the hold
  if (g > 0) for (const q of "LR") { const a = s.arms[q], b = was.arms[q], h = HUMAN[q], curl = cross(h.f, h.m), F = blend(around(curl, a.c[0]), h.F, a.hold), G = blend(around(curl, a.c[2]), h.G, a.hold); s.arms[q] = { ...a, w: mid(a.w, b.w, g), e: mid(unit(a.e), unit(b.e), g), D: blend(mul(inverse(basis(h.f, h.m)), basis(a.f, a.m)), b.D, g), F: blend(F, b.F, g), G: blend(G, b.G, g) }; }
  if (!weapon) return { s };
  const k = S(u, .1, .62) ** 1.5, a = kind === "two" ? { ...barAt(0), palm: [0, 1, .12] } : first(kind, hands), b = kind === "two" ? floorBar : floorOne, m = Object.fromEntries(Object.keys(b).map(n => [n, mid(a[n], b[n], k)]));
  return { s, weapon: kind === "two" ? across(m) : inHand(m) };
};
for (const [n, h] of Object.entries({ Choke_LeftHand: L, Choke_RightHand: N2, Choke_BothHands: BB, Weapon2H_LeftHand: W1, Weapon2H_RightHand: W2, Weapon2H_BothHands: WW })) MOVES["Lose_" + n] = [LET, false, u => {
  const s = tween([[0, pinOf(h)], [1, END.PIN]], u), k = Math.sin(Math.PI * S(u, 0, 1)); for (const q of "LR") if (h[q] !== "neck") s.arms[q].w = add(s.arms[q].w, [(q === "L" ? 1 : -1) * .05 * k, .07 * k, 0]); return s; }];
for (const [kind, [tag, thing]] of Object.entries(KINDS)) for (const [h, hands] of [["LeftHand", kind === "two" ? W1 : L], ["RightHand", kind === "two" ? W2 : N2], ["BothHands", kind === "two" ? WW : BB]]) {
  const two = kind === "two", name = `Player_Lose_${tag}${two ? "" : "_vs_" + h}`;
  if (!PLAYER[name]) PLAYER[name] = Object.assign([LET, false, u => limp(u, kind, two ? WW : hands)], { weapon: thing && "Weapon_" + thing });
  PAIRS.push([`Mimic_Lose_${two ? "Weapon2H" : "Choke"}_${h}`, name, thing]);
}
PAIRS.push(["Mimic_Ending", "Player_Ending", ""]);

// ---- out -------------------------------------------------------------------------------------------------------------------------------------
const num = (v, d = 5) => v.map(x => +x.toFixed(d));
const pack = (D, order, root, P0 = J) => Object.fromEntries(order.map(n => [n, num([...toQuat(turnOnly(D[n])), ...(root.includes(n) ? at(P0[n], D[n]) : [])])]));
const clips = [];
// a forearm that rolls over in one frame is spread over its neighbours
function soften(fr, loop) {
  const n = fr.length - 1, bones = Object.keys(fr[0]).filter(b => /Arm|Forearm|Hand|Finger|Prop/.test(b));
  for (let pass = 0; pass < 3; pass++) {
    const old = fr.map(f => ({ ...f }));
    for (let i = loop ? 0 : 1; i < (loop ? n : n); i++) for (const b of bones) {
      const m = old[i][b], near = [old[(i - 1 + n) % n][b], old[i + 1][b]];
      if (loop === false && i === 1) near[0] = old[0][b];
      const q = m.map((x, k) => 2 * x + near.reduce((a, v) => a + (v.reduce((d, y, j) => d + y * m[j], 0) < 0 ? -v[k] : v[k]), 0)), l = len(q);
      fr[i][b] = num(q.map(x => x / l));
    }
    if (loop) for (const b of bones) fr[n][b] = fr[0][b];
  }
}
const SOFT = /^(Copy_Change|Lose|Player_Lose|Land|Player_KnockedDown|Player_KickOff)/;
const bonesM = ["Bip01_Pelvis", ...Object.keys(CARRY), "Bip01_BackPack", MIDS.L, MIDS.R, TIPS.L, TIPS.R];
const parentsM = { ...CARRY, Bip01_BackPack: "Bip01_Head", [MIDS.L]: "Bip01_L_Finger1", [MIDS.R]: "Bip01_R_Finger1", [TIPS.L]: MIDS.L, [TIPS.R]: MIDS.R };
const bonesP = ["Bip01_Pelvis", ...Object.keys(CARRY)];
const report = {};
// a landing must hand over to its hold with the forearms rolled the same way: a whole turn too many is taken out bit by bit
const rollFix = (f, count, solve) => { const last = {}; for (let i = 0; i <= count; i++) { const v = f(i / count), s = v.s || v; s.last = last; solve(s); } return Object.fromEntries(["L", "R"].map(q => [q, -360 * Math.round(last[q] / 360)])); };
const rolled = (s, fix, u) => { if (fix) s.fix = { L: fix.L * u, R: fix.R * u }; };
for (const [n, [count, loop, f]] of Object.entries(MOVES)) {
  const fr = [], last = {}, fix = /^(Land|Lose)/.test(n) && rollFix(f, count, mimic);
  for (let i = 0; i <= count; i++) { const s = f(loop ? i / count % 1 : i / count); s.last = last; rolled(s, fix, i / count); const D = mimic(s); fr.push(pack(D, bonesM, ["Bip01_Pelvis"])); for (const q of "LR") { const miss = len(sub(pos(mul(move(J[`Bip01_${q}_Hand`]), D[`Bip01_${q}_Hand`])), s.arms[q].w)); if (miss > .012 && !(report[n + " wrist " + q] && report[n + " wrist " + q][0] >= miss)) report[n + " wrist " + q] = [+miss.toFixed(3), "frame " + i]; } }
  if (SOFT.test(n)) soften(fr, loop);
  const T = TRAVEL[n.split("_")[0]]; clips.push({ name: "Mimic_" + n, who: "mimic", loop, frames: fr, travel: T && fr.map((_, i) => +hermite(T, i / count, false).toFixed(5)) });
}
for (const [n, { 0: count, 1: loop, 2: f, weapon: thing }] of Object.entries(PLAYER)) {
  const fr = [], last = {}, fix = /KnockedDown|Lose/.test(n) && rollFix(f, count, human);
  for (let i = 0; i <= count; i++) {
    const { s, weapon } = f(loop ? i / count % 1 : i / count); s.last = last; rolled(s, fix, i / count); const D = human(s), o = pack(D, bonesP, ["Bip01_Pelvis"], PJ);
    for (const q of "LR") { const miss = len(sub(pos(mul(move(PJ[`Bip01_${q}_Hand`]), D[`Bip01_${q}_Hand`])), s.arms[q].w)); if (miss > .012 && !(report[n + " wrist " + q] && report[n + " wrist " + q][0] >= miss)) report[n + " wrist " + q] = [+miss.toFixed(3), "frame " + i]; }
    if (weapon) o[thing] = num([...toQuat(turnOnly(weapon)), ...pos(weapon)]);
    fr.push(o);
  }
  if (SOFT.test(n)) soften(fr, loop);
  clips.push({ name: n, who: "player", loop, frames: fr, weapon: thing });
}
// the clips made from vanilla's, as they are in the mod
for (const n of ["Idle", "Walk", "Run", "Flee", "Lunge", "HitLeft", "HitRight", "Fall", "GetUp", "Death"]) {
  const t = fs.readFileSync(MEDIA + "anims_X/fmg_titd_mimicprobe/FMGTitDMimicProbe_" + n + ".x", "utf8"), c = clip(t), F = frames(t), fr = [];
  for (let k = 0; k <= Math.round(c.end / 160); k++) { const G = pose(c, F, k * 160), D = {}; for (const b of bonesM) D[b] = mul(inverse(BIND[b]), G[b]); fr.push(pack(D, bonesM, ["Bip01_Pelvis"])); }
  clips.push({ name: "Mimic_" + ({ Run: "Run_Chase", Flee: "Run_Away", Idle: "Idle_Game" }[n] || n), who: "mimic", loop: /Idle|Walk|Run|Flee/.test(n), frames: fr });
}
// the ending: every bone with its place and size
const whole = (D, order, P0) => Object.fromEntries(order.map(n => { const k = len(D[n].slice(0, 3)), t = turnOnly(D[n]).map((x, i) => i % 5 === 0 && i === 15 ? 1 : i < 12 ? x / k : x); return [n, num([...toQuat(t), ...at(P0[n], D[n]), k])]; }));
// limbs that turn too fast while they are squeezed: turn, place and size are spread over their neighbours
const even = (fr, from, to) => { for (let pass = 0; pass < 4; pass++) { const old = fr.map(f => ({ ...f })); for (let i = from; i < to; i++) for (const b in fr[i]) { const m = old[i][b], n = [old[i - 1][b], old[i + 1][b]], q = m.map((x, k) => (2 * x + n.reduce((s, v) => s + (k < 4 && v[0] * m[0] + v[1] * m[1] + v[2] * m[2] + v[3] * m[3] < 0 ? -v[k] : v[k]), 0)) / 4), l = len(q.slice(0, 4)); fr[i][b] = num(q.map((x, k) => k < 4 ? x / l : x)); } } return fr; };
PJ[END.JAW] = END.HINGE; bonesP.push(END.JAW);
clips.push({ name: "Mimic_Ending", who: "mimic", loop: false, full: true, frames: even(even(END.mimic().map(D => whole(D, bonesM, J)), 3, 125), 98, 125) }, { name: "Player_Ending", who: "player", loop: false, full: true, weapon: "", frames: END.victim().map(D => whole(D, bonesP, PJ)) });
const HEAD = END.openHead();
const M = require("./mimic_rig.js").noVoid(readMesh(fs.readFileSync(MEDIA + "models_X/Skinned/fmg_titd_mimicprobe/FMGTitDMimicProbeBody.x", "utf8")));
// the ending the game can show: from frame 44 on the body that can get thin (mimic_squeeze.js)
const THIN = 44, old = clips.find(c => c.name === "Mimic_Ending"), Q = require("./mimic_squeeze.js")(M, old.frames, THIN, 126, END.victim().map(D => [at(PJ.Bip01_Head, D.Bip01_Head), at([.003, .74, .02], D.Bip01_Spine1), at([.003, .6, .01], D.Bip01_Spine)].map(toM)));
clips.push({ ...old, name: "Mimic_Ending_New", until: THIN }, { name: "Squeeze_Ending_New", who: "squeeze", loop: false, from: THIN, gone: 126, frames: Q.frames.map(f => Object.fromEntries(Object.entries(f).map(([n, v]) => [n, num(v)]))) });
PAIRS.push(["Mimic_Ending_New", "Player_Ending", ""]);
const weightsOf = m => Object.fromEntries(m.bones.map(b => [b.name, b.ids.map((id, i) => [id, b.w[i]])]));
const dress = new Set(); for (const b of vMesh.bones) if (/Dress/.test(b.name)) b.ids.forEach((id, i) => { if (b.w[i] > .3) dress.add(id); });
const wm = f => { const t = fs.readFileSync(GAME + "models_X/weapons/" + f + ".x", "utf8").replace(/^(\s*)Mesh \S* ?\{/m, "$1Mesh Body {"), m = readMesh(t), F = frames(t), g = Object.values(F)[0]; return { v: m.v.map(p => num(g && g.global ? at(p, g.global) : p)), f: m.f, uv: m.uv.map(x => num(x, 4)) }; };
const out = {
  fps: FPS, wait: WAIT, climb: { over: UP.over, travel: UP.travel, rise: UP.rise, window: UP.window, crawl: UP.crawl && { ...UP.crawl, moves: undefined } }, fences: FENCE.fences, walls: CLIMB.walls, window: CLIMB.window, crawl: { ...CRAWL.info, swap: COPY_UP }, offset: OFF, door: DOOR, swap: SWAP, clips, pairs: PAIRS,
  mimic: { v: M.v, f: M.f, uv: M.uv, w: weightsOf(M), joints: Object.fromEntries(bonesM.map(n => [n, J[n]])), parents: parentsM, outline: M.v.length },
  squeeze: { v: Q.v.map(p => num(p)), f: M.f, uv: M.uv, w: Q.w, joints: Q.joints, parents: {} },
  player: { v: HEAD.v.map(p => num(p)), f: HEAD.f.filter(f => !f.every(i => dress.has(i))), uv: HEAD.uv, w: HEAD.w, bag: HEAD.bag, joints: Object.fromEntries(bonesP.map(n => [n, PJ[n]])), parents: { ...CARRY, [END.JAW]: "Bip01_Head" } },
  weapons: { Bat: wm("2handed/Baseballbat"), Hammer: wm("1handed/ClubHammer"), Knife: wm("1handed/HuntingKnife") },
};
fs.writeFileSync(process.argv[2], JSON.stringify(out));
console.log(clips.length + " clips, " + PAIRS.length + " pairs");
console.log("hands that can't reach (units; 0.05 = 9 cm):", JSON.stringify(report));
