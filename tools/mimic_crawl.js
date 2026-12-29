// In through a window with something behind it (owner, 2026-12-29): a hand through the glass, it drags itself in over the sill, crawls over what stands
// there, one tile a round and as many as there are, pours itself down over the far edge and lands on all fours. That is the pose in which the Mimic and the
// copy are exchanged in the approved change (mimic_moves.js, MDOWN), so from there it unfolds into its true form or gets up as the copy.
// Used by mimic_moves.js, same axes: the wall's face at z = 0, the Mimic comes from +z, its floor at y = 0.
// Three pieces that fit in one pose, SEAM: In ends in it, Over begins and ends in it (a tile farther), Down begins in it.
const TILE = 2 / 3;                    // model units
const TOP = 34 / 96 * 2.44949 / 1.5;   // a counter, the game's "Surface" 34 of 96 a floor. Others (24 to 46): the mod lifts it
const HIPS = .25;                      // over what it crawls on
const SEAM = .2, FROM = -.17;          // where in the round the pieces meet, and where its hips are then in the first tile
const T_IN = 36, T_OVER = 24, T_DOWN = 38, HIT = 9;       // frames; HIT: the hand meets the glass
const HAND = { hold: .66, front: .58 }, FOOT = { hold: .66, front: -.02 };     // how long a limb holds in a round, how far before the hips it takes hold
const PHASE = { hand: { L: 0, R: .5 }, foot: { R: .05, L: .55 } };
module.exports = function ({ hermite, tween, change, swingKeys, windowTop, land, unfold }) {
  const TAU = Math.PI * 2, copy = s => JSON.parse(JSON.stringify(s)), wave = (c, at) => Math.cos(TAU * (c - at)), twice = (c, at) => Math.cos(2 * TAU * (c - at));
  const mix = (a, b, f) => a.map((x, i) => x + (b[i] - x) * f), side = q => q === "L" ? 1 : -1;
  const shift = (s, z, y = 0) => { const o = copy(s), m = v => { v[1] += y; v[2] += z; }; m(o.p); for (const q of "LR") { m(o.arms[q].w); m(o.legs[q].a); } return o; };
  const P = (p, turn, spine, chest, neck, head, L, R, l, r, jaw = 6) => ({ p, turn, spine, chest, neck, head, jaw, arms: { L, R }, legs: { L: l, R: r } });

  // ---- the crawl. c counts rounds; the arms pull it along in two surges a round
  const way = c => -TILE * (c - .035 * Math.sin(2 * TAU * (c - .12)));
  const ZERO = FROM - way(SEAM);
  function limb(c, phase, k) {
    const n = Math.floor(c - phase), since = c - phase - n, z = m => ZERO - TILE * (m + phase) - k.front;
    if (since <= k.hold) return { z: z(n), age: since / k.hold, t: -1 };
    return { t: (since - k.hold) / (1 - k.hold), a: z(n), b: z(n + 1) };
  }
  const flatHand = (s, x, y, z) => ({ w: [s * x, y + .088, z], f: [s * .25, -.3, -.92], m: [0, -.95, .3], e: [s * .9, .75, .35], c: [-24, 82, 46], up: 4, th: 34, hold: 0 });
  function hand(c, q) {
    const s = side(q), l = limb(c, PHASE.hand[q], HAND), H = flatHand(s, .21, TOP, 0);
    if (l.t < 0) return { ...H, w: [H.w[0], H.w[1], l.z], up: 10 - 8 * l.age };
    const t = l.t, o = Math.sin(Math.PI * t), go = k => hermite(k, t, false);          // wrist first, fingers trailing, then open and down
    return { ...H, w: [s * (.21 + .035 * o), H.w[1] + go([[0, 0], [.4, .1], [.75, .075], [1, 0]]), go([[0, l.a], [.5, mix([l.a], [l.b], .55)[0]], [.9, l.b], [1, l.b]])],
      f: mix(H.f, [s * .1, -.75 + .7 * t, -.65], o), m: mix(H.m, [s * -.1, -.65, .75 - t], o), e: mix(H.e, [s * .95, .5, .6], o), c: mix(H.c, [4, 36, 8], o), up: 2 + 8 * t };
  }
  function foot(c, q) {
    const s = side(q), l = limb(c, PHASE.foot[q], FOOT), x = .165;
    const on = (z, u) => ({ a: [s * (x - .055 * u), TOP + .054 + .055 * u, z], k: mix([s * .3, .65, -1], [s * .4, -.65, -.45], u), toe: [s * .3, -.75 * u, -1], up: [0, 1, -.75 * u], flat: 1 });
    if (l.t < 0) return on(l.z, Math.max(0, (l.age - .45) / .55));
    const t = l.t, go = k => hermite(k, t, false), A = on(l.a, 1), B = on(l.b, 0), f = go([[0, 0], [.15, .04], [.9, 1], [1, 1]]);
    return { a: [mix(A.a, B.a, f)[0], go([[0, A.a[1]], [.45, TOP + .15], [.8, TOP + .1], [1, B.a[1]]]), l.a + (l.b - l.a) * f], k: mix(A.k, B.k, f), toe: go([[0, A.toe], [.4, [s * .2, -.8, -.6]], [1, B.toe]]), up: go([[0, A.up], [.4, [0, .6, -.8]], [1, B.up]]), flat: go([[0, 1], [.4, .6], [1, 1]]) };
  }
  function crawl(c) {                  // the shoulder of the arm that holds is pushed up, the trunk winds between them, the head stays on its victim
    const r = wave(c, .3), late = wave(c, .38), dip = twice(c, .08);
    return P([.028 * r, TOP + HIPS + .014 * dip, ZERO + way(c)], [-68 - 2 * dip, 7 * r, 7 * wave(c, .55)], [-7, -6 * late, 5 * r], [-9 + 3 * dip, -7 * late, 9 * r], [12, 4 * late, -6 * r], [44 - 3 * dip, 5 * late, -9 * late], hand(c, "L"), hand(c, "R"), foot(c, "L"), foot(c, "R"), 8 + 5 * dip);
  }
  const S = crawl(SEAM), pace = 1 / T_OVER;

  // ---- in: from hanging on the top of the frame, as before the swing (mimic_climb.js)
  const hang = swingKeys(windowTop)[0][1], L0 = hang.arms.L, R0 = hang.arms.R;
  const wall = (s, x, y, u = .4) => ({ a: [s * x, y + .02 * u, .125 + .02 * u], k: [s * .7, .25, -.4], toe: [s * .45, .4, -.8], up: [0, .85, .5], flat: 1 });
  const through = (s, x, y, z, f, m, e, c) => ({ w: [s * x, y, z], f, m, e, c, up: 8, th: 26, hold: 0 });
  const inPlace = z => flatHand(-1, .17, TOP, z);
  const INKEYS = [[0, hang],
    [4, P([.02, .57, .33], [-2, -10, 3], [0, -6, 0], [4, -10, 3], [8, 4, 0], [16, 12, 0], L0, through(-1, .3, 1.1, .3, [.1, .5, -.85], [0, -.85, -.5], [-.5, -.8, .6], [30, 60, 20]), hang.legs.L, hang.legs.R, 12)],
    [6, P([.02, .6, .3], [-12, -4, 3], [-4, -1, 0], [-3, -2, 3], [9, 2, 0], [22, 4, 0], L0, through(-1, .25, 1.08, .17, [.1, .2, -1], [0, -1, -.2], [-.75, -.55, .55], [28, 55, 16]), wall(1, .16, .27), hang.legs.R, 20)],
    [HIT, P([.02, .63, .25], [-24, 6, 2], [-8, 4, 0], [-10, 8, 2], [10, 0, 0], [30, -6, 0], L0, through(-1, .13, .94, -.04, [.05, -.1, -1], [0, -1, .1], [-.7, -.6, .5], [20, 40, 10]), wall(1, .16, .27), wall(-1, .15, .17, .6), 26)],
    [13, P([.01, .70, .19], [-44, 5, 3], [-10, 2, 0], [-10, 5, 3], [10, 0, 0], [40, -6, 0], { ...L0, e: [.35, -.4, 1] }, { ...inPlace(-.3), e: [-.6, .3, .6] }, wall(1, .16, .27, .8), wall(-1, .15, .33, .1), 14)],
    [18, P([-.01, .775, .13], [-58, -2, -3], [-8, 0, 0], [-10, -4, -3], [12, 0, 0], [44, 4, 0], through(1, .13, 1.12, -.1, [.05, -.1, -1], [0, -1, .1], [.35, -.1, 1], [0, 30, 6]), { ...inPlace(-.3), e: [-.45, .6, .6] }, { ...wall(1, .13, .36, .9), k: [.45, .25, -.8] }, { ...wall(-1, .13, .37, .4), k: [-.4, .25, -.8] }, 10)],
    [21, P([-.012, .80, .07], [-63, -4, -4], [-7, 2, 0], [-9, -3, -4], [12, 0, 0], [44, 4, 0], through(1, .19, .97, -.4, [.1, -.3, -.95], [0, -.95, .3], [.45, 0, .9], [2, 36, 8]), { ...inPlace(-.3), e: [-.5, .8, .45] }, { ...wall(1, .13, .4, 1), k: [.3, .1, -1], a: [.13, .43, .17], toe: [.2, -.2, -.95], up: [0, .95, -.2], flat: .8 }, { ...wall(-1, .13, .5), a: [-.13, .56, .2], k: [-.3, .1, -1] }, 8)],
    [25, P([-.02, .82, -.01], [-68, -2, -2], [-7, 2, 1], [-9, 0, -1], [12, 0, 0], [44, 3, 0], { ...S.arms.L, e: [.75, .7, .5] }, { ...inPlace(-.3), e: [-.6, .8, .4] }, { ...S.legs.L, a: [.14, .52, .26], toe: [.15, -.8, -.6], up: [0, .6, -.8], flat: .6 }, { ...S.legs.R, a: [-.14, TOP + .13, .12], k: [-.35, -.05, -1] }, 7)],
    [30, P([-.02, .828, -.085], [-69, 2, 1], [-7, 1, 2], [-9, 2, 2], [12, 0, 0], [44, 1, 0], { ...S.arms.L, e: [.85, .8, .4] }, { ...inPlace(-.3), e: [-.75, .75, .4] }, { ...S.legs.L, a: [.15, .6, .3], toe: [.15, -.8, -.6], up: [0, .6, -.8], flat: .6 }, { ...S.legs.R, a: [-.16, TOP + .075, -.04], k: [-.3, .35, -1] }, 6)]];
  const HELD = S.arms.R.w[2];
  for (const k of INKEYS) if (k[0] >= 13) k[1].arms.R.w[2] = HELD + (k[0] >= 26 ? 0 : 0);          // the hand that came through the glass stays where it lands
  // its hips reach the seam as fast as they leave it
  const before = change(shift(crawl(SEAM), 0), { p: [S.p[0], S.p[1], crawl(SEAM - 2 * pace).p[2]] });
  INKEYS.push([T_IN - 2, before], [T_IN, S]);

  // ---- down: from the last tile, over its edge E and onto the floor behind
  const E = -TILE, MID = E - TILE / 2, END = shift(land, MID), floorR = END.arms.R, floorL = END.arms.L, after = f => crawl(SEAM + f * pace);
  const edgeFoot = (s, x, z, u) => ({ a: [s * x, TOP + .054 + .06 * u, z], k: [s * .5, .6, -1], toe: [s * .25, -.8 * u, -1], up: [0, 1, -.8 * u], flat: 1 });
  const air = (s, x, y, z, k = [.4, .5, -1]) => ({ a: [s * x, y, z], k: [s * k[0], k[1], k[2]], toe: [s * .2, -.7, -.7], up: [0, .7, -.7], flat: .7 });
  const DOWNKEYS = [[0, S], [2, change(after(2), { arms: { L: S.arms.L } })],
    [6, P([.0, TOP + .27, E + .42], [-76, 5, 5], [-10, 2, 2], [-14, 4, 4], [8, 0, 0], [44, 0, -4], S.arms.L, { ...floorR, w: [-.21, TOP + .0, E - .22], f: [-.1, -.7, -.7], m: [.05, -.7, .7], e: [-.8, .7, .5], c: [2, 34, 8], up: 10 }, air(1, .17, TOP + .15, E + .52), S.legs.R, 10)],
    [12, P([-.01, TOP + .235, E + .11], [-109, 3, 5], [-14, 0, 2], [-16, 0, 4], [10, 0, 0], [50, 0, -4], { ...floorL, w: [.23, .43, E - .33], f: [.15, -.75, -.65], m: [-.05, -.65, .75], e: [1, .3, .3], c: [2, 34, 8], up: 8 }, { ...floorR, e: [-.9, .5, .6] }, edgeFoot(1, .17, E + .3, 0), edgeFoot(-1, .165, S.legs.R.a[2] - 0, .8), 16)],
    [15, P([-.005, TOP + .225, E + .06], [-109, 1, 1], [-13, 0, 0], [-14, 0, 1], [10, 0, 0], [49, 0, 0], { ...floorL, w: [floorL.w[0] + .03, floorL.w[1] + .1, floorL.w[2] + .07], e: [1, .4, .4], c: [-10, 58, 26], up: 8 }, { ...floorR, e: [-.9, .55, .55] }, edgeFoot(1, .17, E + .3, .25), air(-1, .18, TOP + .14, E + .42), 14)],
    [18.5, P([.0, TOP + .205, E + .0], [-108, -2, -4], [-12, 0, -2], [-12, 0, -3], [10, 0, 0], [48, 0, 4], { ...floorL, e: [.95, .55, .45], up: 6 }, { ...floorR, e: [-.9, .6, .5] }, edgeFoot(1, .17, E + .3, .5), air(-1, .19, TOP + .19, E + .27), 12)],
    [22, P([.01, TOP + .1, E - .12], [-92, 0, -3], [-12, 0, 0], [-14, 0, 0], [4, 0, 0], [36, 0, 2], floorL, floorR, edgeFoot(1, .17, E + .3, 1), edgeFoot(-1, .19, E + .07, .3), 10)],
    [24, P([.01, TOP + .02, E - .18], [-80, 0, -3], [-13, 0, 0], [-16, 0, 0], [0, 0, 0], [26, 0, 2], floorL, floorR, air(1, .16, TOP + .15, E + .1), edgeFoot(-1, .19, E + .07, .6), 9)],
    [26, P([.01, .5, E - .23], [-66, 0, -2], [-14, 0, 0], [-18, 0, 0], [-4, 0, 0], [16, 0, 2], floorL, floorR, air(1, .16, .47, E - .1), edgeFoot(-1, .19, E + .06, 1), 8)],
    [28, P([.005, .39, E - .25], [-56, 0, 0], [-16, 0, 0], [-21, 0, 0], [-7, 0, 0], [8, 0, 3], floorL, floorR, air(1, .13, .2, E - .1, [.5, .3, -1]), air(-1, .17, TOP + .1, E - .02), 10)],
    [30.5, P([.0, .29, E - .25], [-47, 0, 2], [-18, 0, 0], [-24, 0, 0], [-10, 0, 0], [0, 0, 4], floorL, floorR, END.legs.L, air(-1, .15, .33, E - .12), 16)],
    [34, P([.0, .235, E - .24], [-44, 0, 1], [-19, 0, 0], [-26, 0, 0], [-14, 0, 0], [-8, 0, 5], floorL, floorR, END.legs.L, END.legs.R, 20)],
    [T_DOWN, END]];

  // the hand on the edge lets go forward and under its shoulder, or the elbow would turn over
  DOWNKEYS.splice(3, 0, [9, change(tween(DOWNKEYS, 9), { arms: { L: { ...S.arms.L, w: [.225, TOP + .09, E - .035], f: [.2, -.55, -.8], m: [0, -.8, .55], e: [1, .35, .2], c: [-8, 60, 26] } } })]);
  const put = (s, z) => shift(s, z), go = { in: i => tween(INKEYS, i), over: i => crawl(SEAM + i * pace), down: i => tween(DOWNKEYS, i) };
  // the whole way, only to look at: n things in a row, then up in its true form (near) or, with its body gone, the copy gets up
  const STAND_UP = 34;
  function whole(n, near) {
    const lap = T_OVER * (n - 1), a = T_IN + lap, all = a + T_DOWN + (near ? STAND_UP : 22);
    return [all, false, u => { const i = u * all; if (i <= T_IN) return go.in(i); if (i <= a) return go.over(i - T_IN); const z = -TILE * (n - 1); if (i <= a + T_DOWN) return put(go.down(i - a), z); return shift(near ? unfold(i - a - T_DOWN) : land, MID + z); }];
  }
  const moves = { Crawl_In: [T_IN, false, u => go.in(u * T_IN)], Crawl_Over: [T_OVER, true, u => { const s = go.over(u * T_OVER); return shift(s, TILE * u - FROM); }], Crawl_Down: [T_DOWN, false, u => go.down(u * T_DOWN)],
    Crawl_OneCrate_Near: whole(1, true), Crawl_OneCrate_Far: whole(1, false), Crawl_ThreeCrates_Near: whole(3, true), Crawl_ThreeCrates_Far: whole(3, false) };
  // For the game (approved 2026-12-29, v14): the same three pieces with what the mod moves taken out: tiles past the wall and height. hang = where the climb
  // (mimic_climb.js, game) has it as it hangs on the frame. The mod lifts it by how much the things there are higher than the lowest ones (LOWEST), so
  // the clips are that much lower than drawn: over a counter it adds up to the approved move exactly.
  // _R: for a climb that is the other way round; Down ends in the same pose as the other one, which has no other side.
  const LOWEST = 24;
  function game({ way, up, storey, flip }) {
    const soft = f => { f = Math.max(0, Math.min(1, f)); return f * f * (3 - 2 * f); }, base = (34 - LOWEST) / 96 * storey, seam = S.p[2];
    const list = (n, f) => Array.from({ length: n + 1 }, (_, i) => +f(i).toFixed(4)), out = {}, first = go.in(0).p[2];
    const at = { in: i => go.in(i).p[2] + (way - first) * (1 - soft(i / T_IN)), over: i => seam - TILE * i / T_OVER, down: i => go.down(i).p[2] + (MID - END.p[2]) * soft(i / T_DOWN) };
    for (const [p, n] of [["in", T_IN], ["down", T_DOWN]]) {          // never backwards, though its hips swing back a little
      const z = []; for (let i = 0; i <= n; i++) z.push(Math.min(i ? z[i - 1] : 9, at[p](i)));
      at[p] = i => { const a = Math.min(n, Math.floor(i + 1e-6)), b = Math.min(n, a + 1); return z[a] + (z[b] - z[a]) * (i - a); };
    }
    let cross = 0; while (at.in(cross) > 0) cross++;
    const rise = i => (up - 1) * (1 - soft(i / (cross - 1))), lift = { in: i => soft((i - cross) / (T_IN - 3 - cross)), over: () => 1, down: i => 1 - soft((i - 8) / 16) };
    const MIRROR = flip(END), apart = (a, b, k) => typeof a === "number" ? (b - a) * k : Array.isArray(a) ? a.map((x, i) => apart(x, b[i], k)) : Object.fromEntries(Object.keys(a).map(n => [n, apart(a[n], b[n], k)]));
    const plus = (a, d) => typeof a === "number" ? a + (d || 0) : Array.isArray(a) ? a.map((x, i) => plus(x, d && d[i])) : Object.fromEntries(Object.keys(a).map(n => [n, plus(a[n], d && d[n])]));
    const other = (part, i) => { const s = flip(go[part](i)); return part === "down" ? plus(s, apart(MIRROR, END, soft(i / 12))) : s; };
    const piece = (name, part, frames) => { const down = i => -(part === "in" ? rise(i) * storey : 0) - base * lift[part](i);
      out["ClimbCrawl_" + name] = [frames, false, u => shift(go[part](u * frames), -at[part](u * frames), down(u * frames))];
      out["ClimbCrawl_" + name + "_R"] = [frames, false, u => shift(other(part, u * frames), -at[part](u * frames), down(u * frames))]; };
    piece("In", "in", T_IN); piece("Over", "over", T_OVER); piece("Down", "down", T_DOWN);
    const tiles = p => i => -p(i) / TILE, table = { crawlin: list(T_IN, tiles(at.in)), crawlover: list(T_OVER, tiles(at.over)), crawldown: list(T_DOWN, tiles(at.down)) };
    for (const [n, a] of Object.entries(table)) for (let i = 1; i < a.length; i++) if (a[i] < a[i - 1] - .002) throw Error(n + " goes back at " + i + ": " + a[i - 1] + " " + a[i]);
    return { moves: out, table, lowest: LOWEST, hit: HIT, rise: list(T_IN, rise), liftin: list(T_IN, lift.in), liftdown: list(T_DOWN, lift.down) };
  }
  const swapAt = n => T_IN + T_OVER * (n - 1) + T_DOWN;
  return { game, moves, wait: Object.keys(moves).map(n => "Mimic_" + n), MID, info: { top: TOP, tile: TILE, hit: HIT, from: FROM, in: T_IN, over: T_OVER, down: T_DOWN, far: { Crawl_OneCrate_Far: [swapAt(1), MID], Crawl_ThreeCrates_Far: [swapAt(3), MID - 2 * TILE] } } };
};
