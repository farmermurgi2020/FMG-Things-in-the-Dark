// The Mimic up a flat wall (RM-28, owner 2026-12-28). After the owner's video of a climber: it hangs on long arms, plants one foot high with the
// knee out, then that leg pushes and the arms pull and the body goes up in one surge; the other leg comes off the wall, trails loose and only
// then steps up, while the free hand shoots up for the next hold. It is so tall that a leap takes its hands to the edge of a roof one floor up:
// one pull and it is over. Higher walls take one long reach per half metre or so. Used by mimic_moves.js, same axes (see there): the wall's
// face at z = 0, the Mimic comes from +z. Everything is worked out where it really is, so a hand or foot that holds the wall stays there.
const STOREY = 2.44949 / 1.5;          // one floor of the game in model units
const FIRST = .84;                     // its hips when it lands on a wall it has to climb
const REACH = 11, STEP = .46;          // one reach: frames, and height it gains
module.exports = function ({ hermite, tween, change, fence }) {
  const { LOW, TALL, TALLKEYS } = fence, TAU = Math.PI * 2;
  const copy = s => JSON.parse(JSON.stringify(s)), wave = (c, at) => Math.cos(TAU * (c - at)), twice = (c, at) => Math.cos(2 * TAU * (c - at));
  const flip = s => { const o = copy(s), n = v => [-v[0], v[1], v[2]], t = v => [v[0], -v[1], -v[2]];
    o.p = n(s.p); for (const k of ["turn", "spine", "chest", "neck", "head"]) o[k] = t(s[k]);
    for (const [a, b] of ["LR", "RL"]) { o.arms[a] = copy(s.arms[b]); for (const k of "wfme") o.arms[a][k] = n(o.arms[a][k]); o.legs[a] = copy(s.legs[b]); for (const k of ["a", "k", "toe", "up"]) o.legs[a][k] = n(o.legs[a][k]); }
    return o; };
  const mix = (a, b, f) => a.map((x, i) => x + (b[i] - x) * f), clamp = x => Math.max(0, Math.min(1, x));

  // ---- on the wall. c counts rounds (two reaches: right hand, left hand); step: height of a round -------------------------------------------
  const SURGE = .85, HAND = { high: .95, hold: .8 }, FOOT = { high: -.06, hold: .57 };
  const height = (c, step) => step * (c - SURGE * Math.sin(2 * TAU * (c - .04)) / (2 * TAU));      // slow while it hangs, quick while it pushes
  // where a limb is beside the hips: { y, t }: t < 0 it holds, 0..1 on its way to the next hold
  const UPWARD = { side: 0, high: HAND.high, foot: FOOT.high };           // straight up; side: how far it gets to its left in a round, high and foot: where it takes hold
  const KNEE = (s, u) => mix([s * 1, .35, -.12], [s * .75, .15, -.5], u), UP = [0, .85, .5];      // knees go out to the sides and to the wall, never out behind it
  function limb(c, plant, step, k) {
    const n = Math.floor(c - plant), since = c - plant - n, rel = (m, when) => height(m + plant, step) + k.high - height(when, step);
    if (since <= k.hold) return { y: rel(n, c), t: -1 };
    return { t: (since - k.hold) / (1 - k.hold), from: rel(n, n + plant + k.hold), to: k.high };
  }
  // the same sideways: how far a hold is from where it would be on a straight way up
  const beside = (c, plant, side, k) => { if (!side) return 0; const n = Math.floor(c - plant), since = c - plant - n, X = q => height(q, side), lead = side * .5, rel = when => X(n + plant) + lead - X(when);
    return since <= k.hold ? rel(c) : hermite([[0, rel(n + plant + k.hold)], [.15, rel(n + plant + k.hold)], [.85, lead], [1, lead]], (since - k.hold) / (1 - k.hold), false); };
  function hand(c, plant, s, step, b, way = UPWARD) {
    const l = limb(c, plant, step, { ...HAND, high: way.high }), d = beside(c, plant, way.side, HAND), f0 = [s * .12, 1, -.12], m0 = [0, .12, -1], hook = [-22, 74, 40];
    const elbow = y => { const u = clamp((y - .25) / .6); return mix([s * .5, .3, 1], [s * .8, -.4, .6], u); };
    let y = l.y, x = .3, z = .092, f = f0, m = m0, c0 = hook;
    if (l.t >= 0) {          // pulled off the wall wrist first, up past the head, fingers open, and down on the next hold
      const t = l.t, o = Math.sin(Math.PI * t), go = k => hermite(k, t, false);
      y = go([[0, l.from], [.3, l.from + .17], [.75, l.to - .1], [1, l.to]]); x = go([[0, .3], [.4, .37], [1, .3]]); z = go([[0, .092], [.4, .2], [.75, .17], [1, .092]]);
      f = mix(f0, [s * .25, .8, -.75], o); m = mix(m0, [s * -.2, -.55, -.8], o); c0 = mix(hook, [2, 34, 6], o);
    }
    return { w: [s * x + d, b + y, z], f, m, e: elbow(y), c: c0, up: 2 + 14 * clamp((y - .3) / .6), th: 30, hold: 0 };
  }
  function foot(c, plant, s, step, b, sway, way = UPWARD) {
    const l = limb(c, plant, step, { ...FOOT, high: way.foot }), d = beside(c, plant, way.side, FOOT), low = way.side && !step ? .1 : .21;
    if (l.t < 0) {           // on the ball of the foot, the heel comes up as the leg stretches
      const u = clamp((FOOT.high - l.y) / .42);
      return { a: [s * .21 + d, b + l.y + .02 * u, .125 + .02 * u], k: KNEE(s, u), toe: mix([s * .6, .45, -.8], [s * .35, .35, -.85], u), up: UP, flat: 1 };
    }
    // it peels off, hangs and trails behind the body, then the knee leads it up
    const t = l.t, go = k => hermite(k, t, false), lead = go([[0, 0], [.35, 0], [.75, 1], [1, 1]]);
    return { a: [d + go([[0, s * .21], [.3, s * .1 + sway * .4], [.7, s * .22], [1, s * .21]]), b + go([[0, l.from], [.28, l.from - .02], [.66, l.to - low], [.86, l.to + .025], [1, l.to]]), go([[0, .145], [.32, .33], [.62, .31], [1, .125]])],
      k: mix(mix([s * .75, .15, -.5], [s * .4, .1, -1], clamp(t * 4)), [s * 1, .35, -.12], lead), toe: go([[0, [s * .35, .35, -.85]], [.3, [s * .2, -.8, -.45]], [.62, [s * .35, -.55, -.8]], [.88, [s * .55, .25, -.9]], [1, [s * .6, .45, -.8]]]),
      up: go([[0, UP], [.3, [0, .5, -.85]], [.62, [0, .85, -.5]], [.88, [0, .95, .25]], [1, UP]]), flat: go([[0, 1], [.3, .45], [.62, .5], [1, 1]]) };
  }
  function climb(c, at0, step) {
    const b = at0 + height(c, step) - height(0, step), out = twice(c, .1), x = .05 * wave(c, .28), reach = wave(c, .4), late = wave(c, .47);
    return { p: [x, b, .215 + .035 * out], turn: [-4 - 5 * out, -5 * reach, 9 * wave(c, .16)], spine: [1 - 2 * out, 5 * reach, -5 * reach], chest: [4 - 2 * out, 9 * late, -13 * reach], neck: [14 + 3 * out, -7 * wave(c, .3), 5 * reach], head: [30 + 6 * out, -13 * wave(c, .3), 8 * late], jaw: 5 + 4 * out,
      arms: { L: hand(c, .94, 1, step, b), R: hand(c, .44, -1, step, b) }, legs: { L: foot(c, .14, 1, step, b, x), R: foot(c, .64, -1, step, b, x) } };
  }

  // ---- sideways (owner, 2026-12-29), after the same video: the arm on that side reaches far out, the body leans after it and is
  // pulled across in one go, the other leg trails. To its left; flip() gives the other side. (A slanting climb was drawn too: out, the leap does that.)
  const WIDE = 1 / 1.5;                  // one tile a round
  const SIDE = { side: WIDE, high: .74, foot: -.36 };
  function creep(c, at0, step, way) {
    const s = climb(c, at0, step), b = s.p[1], x = height(c, way.side) - height(0, way.side), pull = wave(c, .3), dip = step ? 0 : .035 * twice(c, .1);
    const o = change(s, { p: [s.p[0], b + dip, .235 + .03 * twice(c, .1)], turn: [s.turn[0], s.turn[1] - 5, s.turn[2] + LEAN * (9 + 5 * pull)], chest: [s.chest[0], s.chest[1] - 6, s.chest[2] + LEAN * 5], neck: [14, -14, LEAN * 3], head: [step ? 26 : 12, -30 - 8 * pull, 0],
      arms: { L: hand(c, .94, 1, step, b, way), R: hand(c, .44, -1, step, b, way) }, legs: { L: foot(c, .14, 1, step, b, s.p[0], way), R: foot(c, .64, -1, step, b, s.p[0], way) } });
    return shift(o, x, 0);
  }
  const LEAN = -1;
  const shift = (s, x, y) => { const o = copy(s); o.p[0] += x; o.p[1] += y; for (const q of "LR") { o.arms[q].w[0] += x; o.arms[q].w[1] += y; o.legs[q].a[0] += x; o.legs[q].a[1] += y; } return o; };
  // the leap: from the climb it sinks away from the way it wants to go, both feet under it, throws itself across, the first hand catches, the body
  // swings on past it and comes back, and it is in the climb again. dx to its left, dy up
  const LEAP = 38;
  function leap(b, step, dx, dy) {
    const A = climb(0, b, step), E = shift(A, dx, dy), y0 = A.p[1], up = clamp(dy / dx);
    const pose = (f, x, y, z, turn, spine, chest, neck, head, L, R, l, r, jaw) => { const p = [dx * f + x, y0 + dy * f + y, z], on = v => v.at ? v.at : v.a ? { ...v, a: [v.a[0] + p[0], v.a[1] + p[1], v.a[2]] } : { ...v, w: [v.w[0] + p[0], v.w[1] + p[1], v.w[2]] }; return P(p, turn, spine, chest, neck, head, on(L), on(R), on(l), on(r), jaw); };
    const fix = v => ({ at: v }), reach = (x, y, z, f, e) => ({ w: [x, y, z], f, m: [0, -.55, -.8], e, c: [2, 30, 4], up: 10, th: 28, hold: 0 });
    const leg = (s, x, y, z, k) => ({ ...loose(s, 0, y, z), a: [x, y, z], k });
    const push = holdFoot(1, .2, y0 - .4, 0), lean = LEAN;
    return [[0, A],
      [7, pose(0, -.07, -.13, .28, [-8, -4, lean * -5], [0, -4, 0], [0, -6, lean * -4], [14, -8, 0], [24, -24, 0], reach(.3, .74, .24, [.2, .8, -.6], [.8, -.4, .6]), fix(A.arms.R), fix(push), fix(A.legs.R), 6)],
      [11, pose(0, -.12, -.2, .31, [-12, -5, lean * -8], [-4, -5, 0], [-4, -8, lean * -4], [14, -10, 0], [26, -30, 0], reach(.3, .3, .3, [.4, .5, -.75], [.7, -.8, .5]), fix(A.arms.R), fix(push), fix(A.legs.R), 4)],
      [15, pose(.13, 0, .06, .31, [-6, -6, lean * (24 - 8 * up)], [2, -4, lean * 6], [6, -6, lean * 8], [10, -8, 0], [14 + 14 * up, -26, 0], reach(.56 - .1 * up, .7 + .16 * up, .24, [.7, .7, -.3], [.6, -.6, .5]), fix(A.arms.R), leg(1, .02, -.5, .28, [.5, .1, -.9]), fix({ ...A.legs.R, a: [A.legs.R.a[0], A.legs.R.a[1] + .02, .145], k: KNEE(-1, 1), toe: [.35, .35, -.85] }), 16)],
      [18.5, pose(.5, 0, .1, .4, [2, -6, lean * (34 - 14 * up)], [4, -4, lean * 6], [8, -4, lean * 8], [8, -6, 0], [10 + 14 * up, -20, 0], reach(.74 - .16 * up, .66 + .24 * up, .2, [.85 - .3 * up, .5 + .3 * up, -.35], [.5, -.7, .5]), reach(-.42, .16, .34, [-.6, -.3, -.4], [-.6, -.3, .8]), leg(1, -.12, -.5, .46, [.4, .1, -1]), leg(-1, -.34, -.38, .56, [-.3, -.2, -1]), 24)],
      [22, pose(.88 + .08 * up, 0, .02 + .1 * up, .3, [0, -4, lean * (22 - 8 * up)], [2, -4, lean * 4], [4, -6, lean * 6], [12, -4, 0], [22, -8, 0], fix(E.arms.L), reach(-.08, .7, .26, [.2, .9, -.4], [-.7, -.5, .5]), leg(1, -.08, -.52, .44, [.5, .1, -1]), leg(-1, -.3, -.42, .54, [-.4, -.1, -1]), 18)],
      [25, pose(1, .1, -.1, .32, [-2, 2, lean * -12], [0, 0, lean * -4], [2, 0, 0], [16, 0, 0], [32, 4, 0], fix(E.arms.L), fix(E.arms.R), leg(1, .26, -.46, .42, [.8, .1, -.7]), leg(-1, .06, -.52, .42, [-.4, .1, -1]), 8)],
      [30, pose(1, .03, -.13, .27, [-6, 0, lean * -5], [0, 0, 0], [2, 0, 0], [16, 0, 0], [34, 0, 0], fix(E.arms.L), fix(E.arms.R), leg(1, .2, -.4, .32, [.8, .2, -.6]), fix(E.legs.R), 5)],
      [LEAP, E]];
  }

  // ---- the fence keys (approved 2026-12-27), moved to another height
  const lift = (s, y) => { const o = copy(s); o.p[1] += y; for (const q of "LR") { o.arms[q].w[1] += y; o.legs[q].a[1] += y; } return o; };
  const at = (t, y) => { const k = TALLKEYS.find(k => k[0] === t); if (!k) throw Error("no fence key " + t); return lift(k[1], y); };
  const END = at(1, 0);
  // ---- pieces of poses
  const P = (p, turn, spine, chest, neck, head, L, R, l, r, jaw = 6) => ({ p, turn, spine, chest, neck, head, jaw, arms: { L, R }, legs: { L: l, R: r } });
  const low = (s, y, z) => ({ w: [s * .34, y, z], f: [s * .3, -.7, -.7], m: [0, -.7, .7], e: [s, 0, .4], c: [-8, 40, 10], up: 0, th: 16, hold: 0 });
  const rise = (s, x, y, z, up = .75) => ({ w: [s * x, y, z], f: [s * .15, up, -1], m: [0, -1, -up], e: [s, -.15, .4], c: [-20, 30, 4], up: 10, th: 28, hold: 0 });
  const ground = (s, x, z) => ({ a: [s * x, .054, z], k: [s * .7, 0, -1], toe: [s * .25, 0, -1], up: [0, 1, 0], flat: 1 });
  const holdFoot = (s, x, y, u = 0) => ({ a: [s * x, y + .02 * u, .125 + .02 * u], k: KNEE(s, u), toe: mix([s * .6, .45, -.8], [s * .35, .35, -.85], u), up: UP, flat: 1 });
  const loose = (s, x, y, z, k = [.4, .1, -1], f = .45) => ({ a: [s * x, y, z], k: [s * k[0], k[1], k[2]], toe: [s * .2, -.8, -.45], up: [0, .5, -.85], flat: f });
  // a hand on the edge: over a rail the fingers hook down, on a roof they lie flat on it
  const grab = (s, T, rail, e = [.9, -.45, .55], x = .24) => rail ? { w: [s * x, T + .05, .045], f: [s * -.1, -.3, -1], m: [0, -1, .3], e: [s * e[0], e[1], e[2]], c: [34, 70, 30], up: 12, th: 0, hold: 0 }
    : { w: [s * x, T + .085, -.02], f: [s * .12, -.2, -1], m: [0, -1, .2], e: [s * e[0], e[1], e[2]], c: [-18, 66, -8], up: 12, th: 40, hold: 0 };
  const palm = (s, x, z, T) => ({ w: [s * x, T + .088, z], f: [s * .3, -.3, -.9], m: [0, -.95, .3], e: [s * 1, .6, .4], c: [-24, 84, 48], up: 6, th: 36, hold: 0 });
  const roofFoot = (s, x, z, T, up = 0) => ({ a: [s * x, T + .054 + up, z], k: [s * .9, .5, -.6], toe: [s * .5, up * -3, -1], up: [0, 1, up * -3], flat: 1 });

  // ---- off the ground: out of its run, down, and a leap
  const start0 = [[0, at(0, 0)],
    [4.5, P([0, .36, .52], [-32, 0, 0], [-8, 0, 0], [-16, 0, 0], [8, 0, 0], [48, 0, 0], low(1, .44, .38), low(-1, .4, .44), ground(1, .13, .4), ground(-1, .13, .52))],
    [7.5, P([0, .56, .41], [-14, 0, 0], [-4, 0, 0], [-6, 0, 0], [12, 0, 0], [38, 0, 0], rise(1, .37, 1.14, .2, .8), rise(-1, .38, 1.06, .22, .7), { ...ground(1, .13, .35), a: [.13, .1, .4], toe: [.2, -.5, -.9], up: [0, .9, -.5] }, { ...ground(-1, .13, .46), a: [-.13, .09, .5], toe: [-.2, -.5, -.9], up: [0, .9, -.5] })]];
  // the arms swing up in front of it, stretched, so the elbows never have to turn over
  const start = [...start0.slice(0, 2), [6, change(tween(start0, 6), { arms: { L: rise(1, .43, .74, .2, -.1), R: rise(-1, .44, .68, .24, -.15) } })], start0[2]];
  // it lands on a wall it has to climb: the hands catch, the body drops into them, a foot finds the wall
  const landing = step => { const c = climb(0, FIRST, step), y = c.p[1];
    return [...start, [11, change(c, { p: [0, y + .02, .3], turn: [-6, 0, 3], legs: { L: loose(1, .12, y - .5, .4), R: loose(-1, .13, y - .53, .42) } })], [13.5, change(c, { p: [.01, y - .045, .255], legs: { L: loose(1, .15, y - .42, .33) } })], [17, c]]; };
  const LAND = 17;

  // ---- the last pull: both hands on the edge T, the left foot planted high, up in one go. rail: the edge is the top of a fence
  const hang = (T, rail) => P([-.01, T - .7, .25], [-8, 0, 8], [-2, 0, -2], [0, 0, -5], [16, 0, 0], [36, 4, 0], grab(1, T, rail), grab(-1, T, rail), holdFoot(1, .2, T - .68), holdFoot(-1, .15, T - 1.17, .8), 8);
  function finish(T, F, rail) {        // frames counted from hang
    const L = grab(1, T, rail, [1, -.1, .5]), R = grab(-1, T, rail, [1, -.1, .5]), foot0 = u => holdFoot(1, .2, T - .68, u);
    const pull = [5, P([.045, T - .4, .24], [-8, 0, 4], [-3, 0, -3], [-4, 0, -4], [12, 0, 0], [36, -6, 0], L, R, foot0(.6), loose(-1, .11, T - .93, .25))];
    if (rail) {
      const y = T - TALL, keys = [[0, hang(T, rail)], pull, [8.5, change(at(.35, y), { legs: { L: foot0(1), R: loose(-1, .18, T - .6, .33, [1, .3, -.4], .6) } })], [11.5, change(at(.42, y), {})], [13.5, at(.475, y)], [15.5, at(.53, y)], [18, at(.61, y)], [21, at(.7, y)]];
      return [...keys, ...(T - F > 1 ? [[24.5, at(.8, F)], [27, at(.87, F)], [32, at(1, F)]] : [[24, at(.87, F)], [29, at(1, F)]])];
    }
    const press = (s, z) => ({ ...palm(s, .24, z, T), c: [-24, 84, 4], e: [s, .25, .7] });
    return [[0, hang(T)], pull,
      [10, P([.05, T - .15, .215], [-36, 0, -4], [-8, 0, 0], [-12, 0, 2], [10, 0, 0], [44, -4, 0], press(1, -.03), press(-1, -.03), foot0(1), loose(-1, .2, T - .5, .36, [1, .3, -.4], .6))],
      [13.5, P([.02, T + .06, .15], [-54, 0, -8], [-8, 0, 3], [-12, 2, 5], [8, 0, 0], [50, 0, 4], press(1, -.05), press(-1, -.03), loose(1, .15, T - .45, .28), loose(-1, .35, T - .06, .24, [1, .6, -.3], .8))],
      [17, P([-.03, T + .15, .04], [-60, 0, -8], [-8, 0, 4], [-12, 4, 6], [8, 0, 0], [52, 0, 2], palm(1, .27, -.3, T), press(-1, -.05), loose(1, .13, T - .32, .3), roofFoot(-1, .3, -.03, T))],
      [21.5, P([-.04, T + .29, -.09], [-56, 0, -3], [-8, 0, 2], [-12, 0, 2], [8, 0, 0], [50, 0, -2], palm(1, .26, -.52, T), palm(-1, .27, -.36, T), { ...roofFoot(1, .27, .1, T, .12), k: [1, .5, 0] }, roofFoot(-1, .3, -.03, T))],
      [26.5, P([.01, T + .36, -.24], [-44, 0, 3], [-10, 0, 0], [-14, 0, -2], [8, 0, 0], [46, 0, 0], palm(1, .25, -.56, T), { ...palm(-1, .27, -.62, T), w: [-.27, T + .13, -.62] }, roofFoot(1, .15, -.4, T), { ...roofFoot(-1, .24, -.05, T, .03) })],
      [34, lift(END, T)]];
  }
  // out of the climb: the hand that is up has the edge, the other one comes to it, a foot steps up
  const toHang = (T, rail, first) => { const h = hang(T, rail), up = first.arms.L.w[1];
    return [[0, first], [3, change(first, { p: [.0, first.p[1] + .05, .235], arms: { L: grab(1, T, rail) } })],
      [7, change(tween([[0, first], [1, h]], .5), { arms: { L: grab(1, T, rail), R: { ...rise(-1, .3, T + .13, .22, .5) } }, legs: { L: loose(1, .27, T - 1.04, .24, [1, .35, -.12], .7), R: first.legs.R } })], [HANG, h]]; };
  const HANG = 12;

  // ---- in through a window (owner, 2026-12-29): both hands on the top of the frame, it pushes off the wall, swings back and goes through the glass
  // with both legs. The opening as the game draws it: SILL and TOP above that floor, HALF to each side; T = the top of the frame's trim.
  const WINDOW = { SILL: .595, TOP: 1.22, HALF: .2, TRIM: .05 }, WX = .16;
  const hold = (T, e) => ({ L: grab(1, T, true, e, WX), R: grab(-1, T, true, e, WX) });
  const sole = (s, x, y, z, k = [.25, 1, -.2]) => ({ a: [s * x, y, z], k: [s * k[0], k[1], k[2]], toe: [s * .12, 1, -.25], up: [0, .25, 1], flat: 1 });          // the soles go first
  const swingKeys = T => { const O = [.8, -.5, .5], A = hold(T, O);
    return [[0, P([0, T - .7, .25], [-8, 0, 0], [-2, 0, 0], [0, 0, 0], [16, 0, 0], [36, 0, 0], A.L, A.R, holdFoot(1, .17, T - 1.0, .3), holdFoot(-1, .17, T - 1.12, .7), 8)],
      [5, P([0, T - .72, .33], [2, 0, 0], [2, 0, 0], [6, 0, 0], [6, 0, 0], [14, 0, 0], A.L, A.R, holdFoot(1, .15, T - 1.02, .2), holdFoot(-1, .15, T - 1.06, .3), 4)],
      [10, P([0, T - .68, .56], [-26, 0, 0], [-6, 0, 0], [-4, 0, 0], [14, 0, 0], [30, 0, 0], A.L, A.R, loose(1, .12, T - 1.2, .74), loose(-1, .13, T - 1.17, .8), 14)]]; };
  const TUCK = T => { const A = hold(T, [.8, -.4, .6]); return P([0, T - .66, .38], [18, 0, 0], [-6, 0, 0], [-8, 0, 0], [-6, 0, 0], [-10, 0, 0], A.L, A.R, sole(1, .09, T - .74, .2), sole(-1, .09, T - .72, .22), 22); };
  const SWING = 42;        // frames from hanging on the frame to standing inside
  const HIT = 17;          // the frame its feet meet the glass
  function through(T, F) {
    const A = hold(T, [.9, .1, .5]), C = hold(T, [1, .3, .3]), sweep = (s, x, y, z) => ({ w: [s * x, y, z], f: [s * .2, .5, .8], m: [0, -.8, .5], e: [s, -.1, .5], c: [-6, 34, 6], up: 4, th: 20, hold: 0 });
    return [...swingKeys(T), [14, TUCK(T)],
      [HIT, P([0, T - .56, .4], [36, 0, 0], [-6, 0, 0], [-10, 0, 0], [-14, 0, 0], [-22, 0, 0], A.L, A.R, sole(1, .08, T - .6, -.04), sole(-1, .08, T - .57, -.02), 32)],
      [20, P([0, T - .5, .02], [56, 0, 0], [-6, 0, 0], [-10, 0, 0], [-18, 0, 0], [-28, 0, 0], C.L, C.R, sole(1, .1, T - .68, -.5), sole(-1, .1, T - .62, -.48), 34)],
      [23, P([0, T - .58, -.2], [44, 0, 0], [-8, 0, 0], [-12, 0, 0], [-14, 0, 0], [-20, 0, 0], { ...sweep(1, .13, T - .2, .05), e: [.15, -1, .3] }, { ...sweep(-1, .13, T - .18, .07), e: [-.15, -1, .3] }, sole(1, .12, F + .4, -.72, [.3, 1, -.3]), sole(-1, .12, F + .45, -.68, [.3, 1, -.3]), 28)],
      [25, P([0, F + .55, -.33], [26, 0, 0], [-9, 0, 0], [-13, 0, 0], [-7, 0, 0], [-3, 0, 0], { ...sweep(1, .22, F + .98, -.12), e: [.5, -1, -.1] }, { ...sweep(-1, .23, F + 1.0, -.1), e: [-.5, -1, -.1] }, sole(1, .14, F + .22, -.72, [.4, .7, -.8]), sole(-1, .14, F + .26, -.66, [.4, .7, -.8]), 22)],
      [27, P([0, F + .42, -.4], [10, 0, 0], [-10, 0, 0], [-14, 0, 0], [0, 0, 0], [14, 0, 0], { ...sweep(1, .4, F + .86, -.32), f: [.5, .2, -.6], m: [0, -1, 0] }, { ...sweep(-1, .42, F + .92, -.26), f: [-.5, .3, -.6], m: [0, -1, 0] }, { ...ground(1, .15, -.66), a: [.15, F + .1, -.66], toe: [.2, .3, -1], up: [0, 1, .3], k: [.5, .4, -1] }, { ...ground(-1, .15, -.58), a: [-.15, F + .12, -.58], toe: [-.2, .3, -1], up: [0, 1, .3], k: [-.5, .4, -1] }, 16)],
      [30, P([0, F + .26, -.42], [-34, 0, 4], [-14, 0, 0], [-16, 0, 4], [8, 0, 0], [44, 0, -6], { w: [.24, F + .085, -.84], f: [.2, -.35, -.9], m: [0, -.95, .3], e: [.9, .7, .3], c: [-24, 80, 46], up: 4, th: 34, hold: 0 }, { ...sweep(-1, .46, F + .44, -.34), f: [-.5, -.3, -.7], m: [.2, -.9, 0] }, { ...ground(1, .19, -.58), a: [.19, F + .054, -.58], k: [.9, .3, -.9] }, { ...ground(-1, .19, -.5), a: [-.19, F + .054, -.5], k: [-.9, .3, -.9] }, 10)],
      [34, P([0, F + .29, -.43], [-36, 0, 3], [-14, 0, 0], [-16, 0, 3], [10, 0, 0], [50, 0, 6], { w: [.24, F + .085, -.84], f: [.2, -.35, -.9], m: [0, -.95, .3], e: [.9, .7, .3], c: [-24, 80, 46], up: 4, th: 34, hold: 0 }, { ...sweep(-1, .42, F + .4, -.4), f: [-.4, -.5, -.7], m: [.2, -.9, 0] }, { ...ground(1, .19, -.58), a: [.19, F + .054, -.58], k: [.9, .3, -.9] }, { ...ground(-1, .19, -.5), a: [-.19, F + .054, -.5], k: [-.9, .3, -.9] }, 14)],
      [42, lift(END, F)]];
  }
  // boards on it: the same swing against them, thrown back, again and again until they are gone
  function kicks(T) {
    const A = hold(T, [.9, -.1, .6]), all = 28, first = swingKeys(T);
    const keys = [...first, [14, TUCK(T)], [HIT, P([0, T - .62, .36], [34, 0, 0], [-6, 0, 0], [-10, 0, 0], [-10, 0, 0], [-16, 0, 0], A.L, A.R, sole(1, .1, T - .62, .1), sole(-1, .1, T - .6, .1), 30)],
      [19, P([0, T - .63, .39], [30, 0, 0], [-4, 0, 0], [-6, 0, 0], [-10, 0, 0], [-14, 0, 0], A.L, A.R, sole(1, .11, T - .66, .13), sole(-1, .11, T - .63, .13), 26)],
      [23, P([0, T - .7, .4], [6, 0, 0], [0, 0, 0], [0, 0, 0], [4, 0, 0], [12, 0, 0], A.L, A.R, { ...holdFoot(1, .15, T - .92, .2), a: [.15, T - .92, .24] }, { ...holdFoot(-1, .15, T - .98, .4), a: [-.15, T - .98, .26] }, 14)], [all, first[0][1]]];
    return [all, true, u => tween(keys, u * all)];
  }

  // ---- the whole way, only to look at: floor to roof
  const after = (keys, t) => keys.map(([a, s]) => [a + t, s]);
  function whole(floors, rail, win) {
    const F = STOREY * floors, T = win ? F + WINDOW.TOP + WINDOW.TRIM : F + rail;
    if (T < 1.9) {                     // a leap takes it to the edge
      const h = hang(T, !!rail), y = h.p[1];
      const over = s => rise(s, .27, T + .11, .15, .3);
      const keys = [...start, [9.6, change(tween([start[3], [11, h]], 9.6), { p: [0, y - .13, .35], turn: [-6, 0, 0], arms: { L: over(1), R: over(-1) }, legs: { L: loose(1, .12, .12, .42), R: loose(-1, .13, .09, .48) } })], [11, change(h, { p: [0, y - .1, .3], turn: [-4, 0, 0], spine: [0, 0, 0], chest: [4, 0, 0], legs: { L: loose(1, .12, .2, .42), R: loose(-1, .13, .15, .46) } })],
        [14, change(h, { p: [0, y - .17, .26], turn: [-6, 0, 2], chest: [2, 0, 0], head: [32, 0, 0], legs: { L: loose(1, .15, .32, .36), R: holdFoot(-1, .15, T - 1.17, .7) } })], ...after(finish(T, F, !!rail), 19)];
      const all = keys[keys.length - 1][0]; return [all, false, u => tween(keys, u * all)];
    }
    const up0 = climb(0, 0, STEP * 2).arms.L.w[1], D = T - .09 - up0 - FIRST, n = Math.max(1, Math.round(D / STEP)), step = 2 * D / n;
    const on = landing(step), last = climb(n / 2, FIRST, step), odd = n % 2 === 1, first = odd ? flip(last) : last;
    const h0 = win && swingKeys(T)[0][1], reach = win && [[0, first], [3, change(first, { p: [0, first.p[1] + .04, .24], arms: { L: grab(1, T, true, [.9, -.45, .55], WX) } })],
      [7, change(tween([[0, first], [1, h0]], .55), { arms: { L: h0.arms.L, R: rise(-1, .24, T + .13, .2, .5) }, legs: { L: loose(1, .24, T - 1.15, .24, [1, .35, -.12], .7), R: first.legs.R } })], [HANG, h0]];
    const over = win ? [...reach, ...after(through(T, F), HANG).slice(1)] : [...toHang(T, !!rail, first), ...after(finish(T, F, !!rail), HANG).slice(1)], up = n * REACH, all = LAND + up + over[over.length - 1][0];
    return [all, false, u => { const i = u * all; if (i <= LAND) return tween(on, i); if (i <= LAND + up) return climb((i - LAND) / REACH / 2, FIRST, step); const s = tween(over, i - LAND - up); return odd ? flip(s) : s; }];
  }
  // up a wall it can stand under, across a gap in one slanting leap, and on up to the window: two floors, only to look at
  function overGap() {
    const F = STOREY * 2, T = F + WINDOW.TOP + WINDOW.TRIM, up0 = climb(0, 0, STEP * 2).arms.L.w[1], step = (T - .09 - up0 - FIRST) / 3, dx = WIDE * 2, on = landing(step), jump = leap(FIRST + step, step, dx, step), b2 = FIRST + step * 2;
    const first = climb(1, b2, step), h0 = swingKeys(T)[0][1], over = [[0, first], [3, change(first, { p: [0, first.p[1] + .04, .24], arms: { L: grab(1, T, true, [.9, -.45, .55], WX) } })],
      [7, change(tween([[0, first], [1, h0]], .55), { arms: { L: h0.arms.L, R: rise(-1, .24, T + .13, .2, .5) }, legs: { L: loose(1, .24, T - 1.15, .24, [1, .35, -.12], .7), R: first.legs.R } })], [HANG, h0], ...after(through(T, F), HANG).slice(1)];
    const t = [LAND, REACH * 2, LEAP, REACH * 2, over[over.length - 1][0]], all = t.reduce((a, b) => a + b);
    GAP.glass = all - SWING + HIT;
    return [all, false, u => { let i = u * all; if (i <= t[0]) return tween(on, i); i -= t[0]; if (i <= t[1]) return climb(i / REACH / 2, FIRST, step); i -= t[1]; if (i <= t[2]) return tween(jump, i); i -= t[2]; return shift(i <= t[3] ? climb(i / REACH / 2, b2, step) : tween(over, i - t[3]), dx, 0); }];
  }
  const HANGS = .577, DEEP = .2913;      // in frame LAND of every climb in the game: how high its hips are in the clip, how far from the wall the mod has it
  const GAP = { dx: WIDE * 2, floors: 2 }, still = keys => { const all = keys[keys.length - 1][0]; return [all, false, u => tween(keys, u * all)]; };
  const loopAt = u => { const s = climb(u, 1, STEP * 2), d = STEP * 2 * u; s.p[1] -= d; for (const q of "LR") { s.arms[q].w[1] -= d; s.legs[q].a[1] -= d; } return s; };      // on the spot; the mod lifts it
  const moves = { Climb_Wall: [REACH * 2, true, loopAt], Climb_FlatRoof: whole(1, 0), Climb_LowFence: whole(1, LOW), Climb_TallFence: whole(1, TALL), Climb_TwoFloors: whole(2, 0), Climb_Window: whole(1, 0, true), Climb_WindowBoards: kicks(STOREY + WINDOW.TOP + WINDOW.TRIM),
    Climb_SideWays: [REACH * 4, false, u => creep(u * 2, 1.2, 0, SIDE)], Climb_LeapSide: still(leap(1.2, STEP * 2, WIDE * 2, 0)), Climb_LeapUp: still(leap(1, STEP * 2, WIDE * 2, STEP * 2)), Climb_OverGap: overGap() };
  const glass = moves.Climb_Window[0] - SWING + HIT;          // the frame the glass breaks
  // For the game: the whole way in one clip, 1 to 4 floors and every kind of edge. The mod moves and lifts the Mimic itself (tiles past the wall,
  // floors up), so both are taken out of the clip. It is exactly on the roof's floor when it passes the wall: the game asks the square it is on.
  function game() {
    const out = {}, travel = {}, rise = {};
    for (let n = 1; n <= 4; n++) for (const [name, rail] of [["Flat", 0], ["Low", LOW], ["Tall", TALL], ["Window", 0]]) {
      const [all, , f] = whole(n, rail, name === "Window"), F = STOREY * n, frames = Math.round(all);
      let c = 0; while (f(c / frames).p[2] > 0) c++;
      const way = i => hermite([[0, .5], [7.5, .4], [11, .3], [c - 7, .24], [c, 0], [frames, -.36]], i, false);
      // up with its hips, and all the way there a little before it passes the wall
      const raw = []; for (let i = 0; i <= frames; i++) raw.push(i >= c - 4 ? 1 : Math.max(raw[i - 1] || 0, i < 8 ? 0 : clamp((f(i / frames).p[1] - .6) / F), 1 - (c - 4 - i) * .06 / n));
      const even = i => { let s = 0; for (let k = -3; k <= 3; k++) s += raw[Math.max(0, Math.min(frames, i + k))]; return s / 7; }, up = i => { const a = Math.floor(i), b = Math.min(frames, a + 1); return even(a) + (even(b) - even(a)) * (i - a); };
      const key = `ClimbUp_${n}_${name}`;
      out[key] = [frames, false, u => { const s = copy(f(u)), i = u * frames, d = [0, -F * up(i), -way(i)], add = v => v.map((x, k) => x + d[k]); s.p = add(s.p); for (const q of "LR") { s.arms[q].w = add(s.arms[q].w); s.legs[q].a = add(s.legs[q].a); } return s; }];
      travel["climb" + n + name.toLowerCase()] = Array.from({ length: frames + 1 }, (_, i) => +(-way(i) * 1.5).toFixed(4)); rise["climb" + n + name.toLowerCase()] = Array.from({ length: frames + 1 }, (_, i) => +(n * up(i)).toFixed(4));
      if (name === "Window" && n === 1) {          // its kicks at boards begin and end where it hangs on the frame: the mod holds it there meanwhile
        const [k, , g] = moves.Climb_WindowBoards, d = [0, -F * up(frames - SWING), -way(frames - SWING)], add = v => v.map((x, j) => x + d[j]);
        out.ClimbKick = [k, false, u => { const s = copy(g(u)); s.p = add(s.p); for (const q of "LR") { s.arms[q].w = add(s.arms[q].w); s.legs[q].a = add(s.legs[q].a); } return s; }];
      }
    }
    // Its way over a gap (owner, 2026-12-29): one round of the climb, a tile sideways, a leap of two tiles, level or up. Each begins and ends in the
    // pose the climbs above have in frame SPLICE, so the mod can put them in there, as many as it needs. What the mod moves is taken out again:
    // tiles to the side and height by the tables. _R: the other way round, with a climb in through a window that fits.
    const DOWN = FIRST - HANGS, step = STEP * 2, share = (c, n) => (height(c, 1) - height(0, 1)) / n;
    const PROG = i => hermite([[0, 0], [11, 0], [15, .13], [18.5, .5], [22, .88], [25, 1], [LEAP, 1]], i, false);
    const piece = (name, frames, pose, prog, dx, dy) => { const f = u => { const k = prog(u), s = shift(pose(u), -dx * k, -DOWN - dy * k); s.p[2] -= DEEP; for (const q of "LR") { s.arms[q].w[2] -= DEEP; s.legs[q].a[2] -= DEEP; } return s; };
      out[name] = [frames, false, f]; out[name + "_R"] = [frames, false, u => flip(f(u))]; };
    const lv = leap(FIRST, step, WIDE * 2, 0), hi = leap(FIRST, step, WIDE * 2, step);
    piece("ClimbRound", REACH * 2, u => climb(u, FIRST, step), u => share(u, 1), 0, step);
    piece("ClimbSide", REACH * 2, u => creep(u, FIRST, 0, SIDE), u => share(u, 1), WIDE, 0);
    piece("ClimbLeap", LEAP, u => tween(lv, u * LEAP), u => PROG(u * LEAP), WIDE * 2, 0);
    piece("ClimbLeapUp", LEAP, u => tween(hi, u * LEAP), u => PROG(u * LEAP), WIDE * 2, step);
    { const [k, , g] = out.ClimbUp_1_Window; out.ClimbUp_1_Window_R = [k, false, u => flip(g(u))]; }
    const list = (n, f) => Array.from({ length: n + 1 }, (_, i) => +f(i).toFixed(4));
    const over = { splice: LAND, way: +(-DEEP * 1.5).toFixed(4), unit: +(step / STOREY).toFixed(4), hips: +(DOWN / STOREY).toFixed(4), round: list(REACH * 2, i => share(i / REACH / 2, 1)), leap: list(LEAP, PROG) };
    return { over, moves: out, travel, rise, window: { swing: SWING, hit: HIT, kick: moves.Climb_WindowBoards[0] } };
  }
  return { game, moves, swingKeys, flip, STOREY, window: { ...WINDOW, floor: STOREY, glass, gap: GAP }, wait: Object.keys(moves).map(n => "Mimic_" + n), walls: { Climb_Wall: [2.4, 0], Climb_FlatRoof: [STOREY, 0], Climb_LowFence: [STOREY, LOW], Climb_TallFence: [STOREY, TALL], Climb_TwoFloors: [STOREY * 2, 0] } };
};
