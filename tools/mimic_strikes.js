// The Mimic's blows (RM-28, owner 2026-12-28). Used by mimic_moves.js, same axes (see there): it looks to -z.
// SwipeLeft / SwipeRight / SwipeBoth: for anything (barricades, people, later other creatures), so nothing stands in front of it. After the
// Ursa Warrior's attacks (owner's video): the trunk winds up and throws the arm, the arm swings round nearly straight with the claws trailing,
// the other arm flies back against it. Both arms: high over its head, down, past its hips and on behind it.
// StrikeHead: only for doors; the door is at z = door. All begin and end in the same pose, so any can follow any other.
const COUNT = 30, HIT = 15;
module.exports = function ({ hermite, tween, change, strip, STAND, door, mimic, J, at, turnOnly }) {
  const both = f => ({ L: f(1), R: f(-1) });
  const hand = (w, f, m, e, c = [-6, 40, 0], up = 6) => ({ w, f, m, e, c, up, th: 20, hold: 0 });
  const READY = change(strip(STAND), { p: [0, .585, .1], turn: [-12, 0, 0], spine: [-8, 0, 0], chest: [-14, 0, 0], neck: [-4, 0, 0], head: [28, 0, 0], jaw: 6,
    arms: both(s => hand([s * .235, .5, -.17], [s * -.12, -.7, -.7], [s * -.85, -.25, .3], [s * .8, .1, .9])),
    legs: { L: { a: [.12, .054, -.07], k: [.4, 0, -1] }, R: { a: [-.12, .054, .17], k: [-.4, 0, -1] } } });

  // ---- an arm by where it points from the shoulder, seen from the chest: so it goes round in an arc and the trunk carries it --------------------
  const RAD = Math.PI / 180, unit = v => { const l = Math.hypot(...v); return v.map(x => x / l); }, plus = (...l) => l.reduce((a, [v, k]) => a.map((x, i) => x + v[i] * k), [0, 0, 0]);
  const REACH = Math.hypot(...J.Bip01_L_Forearm.map((x, i) => x - J.Bip01_L_UpperArm[i])) + Math.hypot(...J.Bip01_L_Hand.map((x, i) => x - J.Bip01_L_Forearm[i]));
  // round: turn 0 = straight ahead, 90 = out to its own side, 180 = behind; rise = up. over: turn 90 = straight up, 0 = ahead, -90 = down, on to behind
  const WAY = {
    round: (s, a, b) => [[s * Math.sin(a) * Math.cos(b), Math.sin(b), -Math.cos(a) * Math.cos(b)], [-s * Math.cos(a), 0, -Math.sin(a)]],
    over: (s, a, b) => [[s * Math.sin(b), Math.sin(a) * Math.cos(b), -Math.cos(a) * Math.cos(b)], [0, -Math.cos(a), -Math.sin(a)]],
  };
  // a: { way, turn, rise, far (1 = stretched), lag (how far the claws trail), e [out, up, along], c, up, k (1 = this, 0 = the arm of the pose) }
  function arms(s, A) {
    const o = { ...s, arms: { L: { ...s.arms.L, up: A.L.up }, R: { ...s.arms.R, up: A.R.up } } }, D = mimic(o), chest = turnOnly(D.Bip01_Spine1);
    for (const q of "LR") {
      const a = A[q], g = q === "L" ? 1 : -1, p = s.arms[q], from = at(J[`Bip01_${q}_UpperArm`], D[`Bip01_${q}_Clavicle`]), l = a.lag * RAD;
      const [d, t] = WAY[a.way](g, a.turn * RAD, a.rise * RAD), w = v => at(v, chest), k = a.k, two = (x, y) => unit(plus([unit(x), 1 - k], [y, k]));
      const f = w(plus([d, Math.cos(l)], [t, -Math.sin(l)])), m = w(plus([t, Math.cos(l)], [d, Math.sin(l)])), e = w(plus([[g, 0, 0], a.e[0]], [[0, 1, 0], a.e[1]], [t, a.e[2]]));
      o.arms[q] = { ...p, up: a.up, w: plus([p.w, 1 - k], [plus([from, 1], [w(d), REACH * a.far]), k]), f: two(p.f, f), m: two(p.m, m), e: two(p.e, unit(e)), c: p.c.map((x, i) => x + (a.c[i] - x) * k) };
    }
    return o;
  }
  const LOOSE = [-6, 40, 0], OPEN = [-18, 26, -12], RAKE = [10, 52, 16];
  // keys: [frame, body, arm, other arm]; way: which arm strikes
  const move = (count, keys, way, side) => [count, false, u => {
    const i = u * count, body = tween(keys.map(([t, b]) => [t, change(READY, b)]), i), one = n => ({ ...tween(keys.map(k => [k[0], k[n]]), i), way });
    return arms(body, side === "R" ? { R: one(2), L: one(3) } : { L: one(2), R: one(3) });
  }];
  const arm = (turn, rise, far, lag, e, c, up, k = 1) => ({ turn, rise, far, lag, e, c, up, k });

  // ---- one arm. T: the way the blow travels, 1 = to its left (right arm)
  const swipe = side => {
    const T = side === "R" ? 1 : -1, b = (p, turn, spine, chest, neck, head, jaw) => ({ p, turn, spine, chest, neck, head, jaw });
    const y = (x, a, z = 0) => [x, -a * T, z * T];      // + = with the blow
    return move(28, [
      [0, b([0, .585, .1], y(-12, 0), y(-8, 0), y(-14, 0), y(-4, 0), y(28, 0), 6), arm(35, -35, .8, 0, [.6, -.4, -.4], LOOSE, 6, 0), arm(35, -45, .8, 0, [.6, -.4, -.4], LOOSE, 6, 0)],
      [7, b([-.03 * T, .605, .145], y(-6, -22), y(-3, -20, -3), y(-2, -31, -8), y(0, 16), y(18, 34, 4), 4), arm(82, 6, .8, 18, [.3, -.2, -.8], OPEN, 14), arm(34, -26, .74, 0, [.8, -.5, -.2], LOOSE, 8)],
      [9, b([-.035 * T, .603, .15], y(-6, -25), y(-3, -23, -3), y(-2, -36, -9), y(0, 18), y(18, 40, 5), 0), arm(92, 8, .87, 34, [.3, -.2, -.8], OPEN, 16), arm(30, -24, .76, 0, [.8, -.5, -.2], LOOSE, 8)],
      [12, b([.015 * T, .585, .08], y(-11, 6), y(-7, 7), y(-9, 12), y(0, -7), y(24, -8), 0), arm(28, 10, .985, 26, [.2, -.1, -.9], RAKE, 12), arm(58, -28, .84, 8, [.5, 0, .5], LOOSE, 6)],
      [15, b([.035 * T, .565, .075], y(-14, 23), y(-10, 22, 3), y(-12, 36, 8), y(0, -17), y(28, -36, -4), 2), arm(-32, -2, .95, -16, [.3, 0, -.9], RAKE, 8), arm(82, -16, .93, 12, [.3, .1, .9], LOOSE, 8)],
      [18, b([.03 * T, .568, .08], y(-14, 24), y(-10, 23, 3), y(-13, 38, 8), y(0, -17), y(28, -38, -4), 4), arm(-40, -12, .9, -24, [.3, 0, -.9], RAKE, 6), arm(90, -20, .94, 2, [.3, .1, .9], LOOSE, 8, .97)],
      [23, b([.012 * T, .575, .09], y(-13, 11), y(-9, 11, 1), y(-14, 17, 4), y(-2, -8), y(28, -18, -2), 5), arm(8, -34, .84, -6, [.6, -.1, -.6], LOOSE, 6, .6), arm(64, -42, .88, 0, [.5, 0, .5], LOOSE, 6, .55)],
      [28, b([0, .585, .1], y(-12, 0), y(-8, 0), y(-14, 0), y(-4, 0), y(28, 0), 6), arm(30, -50, .85, 0, [.6, -.2, -.4], LOOSE, 6, 0), arm(45, -50, .85, 0, [.6, -.2, .2], LOOSE, 6, 0)],
    ], "round", side);
  };
  // ---- both arms
  const two = (p, turn, spine, chest, neck, head, jaw) => ({ p, turn: [turn, 0, 0], spine: [spine, 0, 0], chest: [chest, 0, 0], neck: [neck, 0, 0], head: [head, 0, 0], jaw });
  const pair = (...a) => { const x = arm(...a); return [x, x]; };
  const SwipeBoth = move(36, [
    [0, two([0, .585, .1], -12, -8, -14, -4, 28, 6), ...pair(-55, 12, .85, 0, [1, 0, -.2], LOOSE, 6, 0)],
    [4, two([0, .56, .12], -16, -10, -18, -4, 34, 4), ...pair(-20, 16, .82, 0, [1, 0, -.2], LOOSE, 8, .8)],
    [10, two([0, .66, .06], 6, 9, 16, 8, 14, 0), ...pair(112, 14, .9, 20, [.8, 0, .5], OPEN, 26)],
    [13, two([0, .662, .055], 9, 12, 21, 10, 12, 0), ...pair(130, 16, .84, 40, [.8, 0, .6], OPEN, 28)],
    [17, two([0, .6, .13], -24, -15, -20, -2, 34, 0), ...pair(8, 8, .93, 24, [.9, .3, -.2], RAKE, 12)],
    [20, two([0, .5, .195], -44, -20, -26, 2, 48, 0), ...pair(-98, 14, .93, -4, [.8, .2, .4], RAKE, 4)],
    [23, two([0, .485, .205], -46, -21, -28, 4, 50, 2), ...pair(-134, 20, .95, -22, [.6, .2, .7], RAKE, 8)],
    [26, two([0, .5, .185], -38, -18, -25, 2, 44, 4), ...pair(-118, 18, .92, -8, [.7, .1, .6], LOOSE, 6)],
    [36, two([0, .585, .1], -12, -8, -14, -4, 28, 6), ...pair(-70, 12, .86, 0, [1, 0, .2], LOOSE, 6, 0)],
  ], "over", "R");
  // ---- the head
  const at30 = i => i / COUNT;
  // both hands flat on the door, back it goes, then the forehead into the wood, and it stays there a moment
  const brace = both(s => hand([s * .25, .84, door + .035], [s * .25, 1, -.1], [0, -.05, -1], [s, -.35, .5], [-4, 14, 6], 6));
  const off = both(s => hand([s * .27, .68, -.02], [s * -.05, .25, -1], [s * -.4, -.7, -.3], [s, -.1, .7]));      // to and from the door, clear of the wood
  const StrikeHead = [[0, READY],
    [at30(3), change(READY, { p: [0, .592, .115], turn: [-9, 0, 0], arms: off })],
    [at30(6), change(READY, { p: [0, .6, .13], turn: [-6, 0, 0], spine: [-2, 0, 0], chest: [0, 0, 0], neck: [6, 0, 0], head: [22, 0, 4], jaw: 4, arms: brace })],
    [at30(11), change(READY, { p: [0, .6, .2], turn: [2, 0, 0], spine: [6, 0, 0], chest: [12, 0, 0], neck: [22, 0, 0], head: [30, 0, 6], jaw: 0, arms: brace })],
    [at30(HIT), change(READY, { p: [0, .59, .075], turn: [-15, 0, 0], spine: [-12, 0, 0], chest: [-14, 0, 0], neck: [-14, 0, 0], head: [6, 0, 3], jaw: 12, arms: brace })],
    [at30(17), change(READY, { p: [0, .59, .08], turn: [-14, 0, 0], spine: [-10, 0, 0], chest: [-12, 0, 0], neck: [-12, 0, 0], head: [9, 0, -5], jaw: 14, arms: brace })],
    [at30(21), change(READY, { p: [0, .59, .07], turn: [-14, 0, 0], spine: [-11, 0, 0], chest: [-13, 0, 0], neck: [-13, 0, 0], head: [8, 0, -14], jaw: 10, arms: brace })],
    [at30(25), change(READY, { p: [0, .588, .09], turn: [-13, 0, 0], arms: off })],
    [1, READY]];
  const go = keys => [COUNT, false, u => tween(keys, u)];
  // ---- the head again, in three parts (owner, 2026-12-28, test BD2): its hands go to the door frame with the first blow and stay there, planted, until the
  // door is gone or it takes another way. 1_On ends, 2_Bang begins and ends, 3_Off begins with the forehead on the wood (PRESS).
  const face = (p, turn, spine, chest, neck, head, jaw, roll = 0) => change(READY, { p, turn: [turn, 0, 0], spine: [spine, 0, 0], chest: [chest, 0, 0], neck: [neck, 0, 0], head: [head, 0, roll], jaw, arms: brace });
  const PRESS = face([0, .59, .072], -14.5, -11.5, -13.5, -13.5, 7.5, 12, -3), BACK = face([0, .6, .195], 1, 5, 11, 20, 29, 2, 5), BLOW = face([0, .59, .072], -15, -12, -14, -14, 6, 12, 2);
  const ON = 18, BANG = 30, OFF = 10, HITS = { on: 15, bang: 26 };
  const onKeys = [[0, READY], [3, change(READY, { p: [0, .592, .115], turn: [-9, 0, 0], arms: off })], [6, change(BACK, { p: [0, .6, .14], turn: [-5, 0, 0], spine: [-1, 0, 0], chest: [1, 0, 0], neck: [8, 0, 0], head: [23, 0, 4] })],
    [11, BACK], [HITS.on, BLOW], [ON, PRESS]];
  // it never rests: it grinds its forehead on the wood, draws back and strikes again
  const bangKeys = [[0, PRESS], [6, face([0, .59, .078], -14, -11, -13, -12, 9, 13, -10)], [13, face([0, .596, .135], -6.5, -3.5, -2, 3, 18, 8, -4)], [20, BACK], [HITS.bang, BLOW]];
  const offKeys = [[0, PRESS], [4, change(READY, { p: [0, .588, .085], turn: [-13, 0, 0], chest: [-14, 0, 0], neck: [-9, 0, 0], head: [18, 0, 0], arms: off })], [OFF, READY]];
  const round = [-1, 0, 1].flatMap(k => bangKeys.map(([t, s]) => [t + k * BANG, s])), TIMES = 4, ALL = ON + TIMES * BANG + OFF;
  const headOn = i => tween(onKeys, i), headBang = i => tween(round, i), headOff = i => tween(offKeys, i);
  const HeadDoor = { HeadDoor_1_On: [ON, false, u => headOn(u * ON)], HeadDoor_2_Bang: [BANG, true, u => headBang(u * BANG)], HeadDoor_3_Off: [OFF, false, u => headOff(u * OFF)],
    HeadDoor_All: [ALL, false, u => { const i = u * ALL; return i <= ON ? headOn(i) : i < ALL - OFF ? headBang((i - ON) % BANG) : headOff(i - ALL + OFF); }] };      // All: only to look at
  // hit: the frame the blow lands; at 30 frames a second
  return { moves: { SwipeLeft: swipe("L"), SwipeRight: swipe("R"), SwipeBoth, StrikeHead: go(StrikeHead), ...HeadDoor }, wait: ["Mimic_HeadDoor_All"], hit: { SwipeLeft: 12, SwipeRight: 12, SwipeBoth: 17, StrikeHead: HIT } };
};
