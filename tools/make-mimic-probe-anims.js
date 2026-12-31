// Mimic risk test (RM-24): lets a zombie play the player's own movement clips. Writes one small animation entry per pose and
// weapon type into 42/media/AnimSets/zombie/idle (names start with fmg_titd_mimicprobe_). The clips are vanilla's; only
// their names are read from vanilla's player entries. Test code: remove together with the MimicProbe Lua files.
//   node tools/make-mimic-probe-anims.js            write
//   node tools/make-mimic-probe-anims.js --remove   delete them all
const fs = require("fs"), path = require("path");
const GAME = process.env.PZ_DIR || "D:/SteamLibrary/steamapps/common/ProjectZomboid";
const SETS = GAME + "/media/AnimSets/player/", CLIPS = GAME + "/media/anims_X/Bob";
const OUT = path.join(__dirname, "../FMGThingsInTheDark/42/media/AnimSets/zombie/idle");
const HIT = path.join(__dirname, "../FMGThingsInTheDark/42/media/AnimSets/zombie/hitreaction");
const PLAYER = path.join(__dirname, "../FMGThingsInTheDark/42/media/AnimSets/player/");
const PINSTATES = ["idle", "movement", "run", "sprint", "aim", "aim-strafe", "aim-sneak", "strafe"].filter(d => fs.existsSync(SETS + d));
const TABLE = path.join(__dirname, "../FMGThingsInTheDark/42/media/lua/shared/FMGThingsInTheDarkMimicProbeActions.lua");
const PRE = "fmg_titd_mimicprobe_";
const MIX = path.join(__dirname, "../FMGThingsInTheDark/common/media/anims_X/fmg_titd_mimicprobe_mix/");

if (fs.existsSync(TABLE)) fs.unlinkSync(TABLE);
if (fs.existsSync(MIX)) { for (const f of fs.readdirSync(MIX)) if (f.startsWith("FMGTitDMimicProbe_")) fs.unlinkSync(MIX + f); if (!fs.readdirSync(MIX).length) fs.rmdirSync(MIX); }
for (const dir of [OUT, HIT, ...PINSTATES.map(d => PLAYER + d)]) {
  fs.mkdirSync(dir, { recursive: true });
  for (const f of fs.readdirSync(dir)) if (f.startsWith(PRE)) fs.unlinkSync(path.join(dir, f));
}
if (process.argv.includes("--remove")) {
  for (const dir of [...PINSTATES.map(d => PLAYER + d), PLAYER]) if (fs.existsSync(dir) && !fs.readdirSync(dir).length) fs.rmdirSync(dir);
  console.log("removed");
  process.exit(0);
}

const clips = new Map(fs.readdirSync(CLIPS).map(f => { const n = f.replace(/\.[^.]+$/, ""); return [n.toLowerCase(), n]; }));
// Guns of Marz brings its own reload animations (owner, test MP8: a Python reloads looking ahead, vanilla's looks down at the gun). Our
// entries only name its clips; they play from that mod, and only while it is on. Nothing of it is copied.
const GUNS = process.env.PZ_GUNS || "D:/SteamLibrary/steamapps/workshop/content/108600/3722134990/mods/GunsOfMarz/42.16/media/", GUNMOD = "GunsOfMarz", gunClips = new Map();
const under = d => fs.existsSync(d) ? fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.isDirectory() ? under(d + e.name + "/") : [d + e.name]) : [];
for (const f of under(GUNS + "anims_X/")) if (f.endsWith(".glb")) gunClips.set(path.basename(f, ".glb").toLowerCase(), f);
function glbMs(file) {               // how long a .glb animation is
  const b = fs.readFileSync(file), j = JSON.parse(b.toString("utf8", 20, 20 + b.readUInt32LE(12)));
  return Math.round(Math.max(...j.animations.flatMap(a => a.samplers.map(s => j.accessors[s.input].max[0]))) * 1000);
}
// every clip an entry names, in order: its own first, then its blends
const names = f => [...fs.readFileSync(SETS + f, "utf8").matchAll(/<m_AnimName>([^<]+)/g)].map(m => m[1]);

// weapon type -> vanilla entry per pose. Strafe entries list: idle, idle, forward, back, right, left.
const C = {
  one:      { idle: "idle/Idle", walk: "movement/defaultWalk", run: "run/defaultRun", sprint: "sprint/defaultSprint", sneak: "idle/sneakidle", sneakwalk: "movement/sneakWalk", strafe: "strafe/strafeDefault", hit: "Bob_Attack1Hand01_Hit" },
  two:      { idle: "idle/Idle2Handed", walk: "movement/walk2handed", run: "run/run2hands", sprint: "sprint/sprint2handed", sneak: "idle/sneakidle2handed", sneakwalk: "movement/sneakWalk2handed", strafe: "strafe/strafe2handed", hit: "Bob_AttackBat01_Hit" },
  heavy:    { idle: "idle/IdleHeavy", walk: "movement/walkHeavy", run: "run/runHeavy", sprint: "sprint/sprintHeavy", sneak: "idle/sneakidleHeavy", sneakwalk: "movement/sneakWalkHeavy", strafe: "strafe/strafeHeavy", hit: "Bob_Attack2H_Heavy01_Hit" },
  spear:    { idle: "idle/IdleSpear", walk: "movement/walkSpear", run: "run/runSpear", sprint: "sprint/sprintSpear", sneak: "idle/sneakidleSpear", sneakwalk: "movement/sneakWalkSpear", strafe: "strafe/strafeSpear", hit: "Bob_AttackSpear01_Hit" },
  handgun:  { idle: "idle/IdleHandgun", walk: "movement/walkhandgun", run: "run/RunHandgun", sprint: "sprint/sprintHandgun", sneak: "idle/sneakidleHandgun", sneakwalk: "movement/sneakWalkHandgun", strafe: "strafe/strafeHandgun", hit: "Bob_AttackHandgun" },
  firearm:  { idle: "idle/IdleRifle", walk: "movement/walkrifle", run: "run/runRifle", sprint: "sprint/sprintFirearm", sneak: "idle/sneakidleRifle", sneakwalk: "movement/sneakWalkRifle", strafe: "strafe/strafeRifle", hit: "Bob_AttackRifle" },
  chainsaw: { idle: "idle/IdleChainsaw", walk: "movement/walkChainsaw", run: "run/runChainsaw", sprint: "sprint/defaultSprint", sneak: "idle/sneakidle2handed", sneakwalk: "movement/sneakWalk2handed", strafe: "strafe/strafeChainsaw", hit: "Bob_AttackChainsaw01_CritHit" },
};
const SPEED = { idle: 0.48, walk: 1.0, run: 1.0, sprint: 0.96, sneak: 0.48, sneakwalk: 1.0, sneakrun: 0.9, aim: 0.48 };
// running while you crouch (owner, 2026-12-30, batch 44)
const SNEAKRUN = { one: "run/sneakRun", two: "run/sneakRun2hands", heavy: "run/sneakRunHeavy", spear: "run/sneakRunSpear", handgun: "run/sneakRunHandgun", firearm: "run/sneakRunRifle", chainsaw: "run/sneakRun2hands" };

// Tests MP17 / MP8: the game starts every animation at its first frame, so each change of pose started the steps, or the burger,
// all over. These entries take their time from a number the mod sets every frame instead: LEGS for everything that walks, HANDS for
// actions. CLIPINFO tells the mod how long each one is: { ms, kind, steps in it, loops }.
const LEGTIME = "fmgTitDMimicLegs", HANDTIME = "fmgTitDMimicHands", TICKS = 4800, info = {};
const SLOTS = 6;                     // attacks on the move exist with the steps starting at 6 places of the stride
let made = 0;
function write(key, clip, speed, looped, dir = OUT, who = ["fmgTitDMimicProbe", "fmgTitDMimicAnim"], timed = null, blendIn = looped ? 0.2 : 0.05) {
  const real = clip.startsWith("FMGTitDMimicProbe_") || gunClips.has(clip.toLowerCase()) ? clip : clips.get(clip.toLowerCase());
  if (!real) throw Error(`${key}: vanilla has no clip ${clip}`);
  const id = key.replace(/_/g, "");
  fs.writeFileSync(path.join(dir, PRE + key + ".xml"), `<?xml version="1.0" encoding="utf-8"?>
<animNode>
	<m_Name>${who[0] === "fmgTitDMimicProbe" ? "FMGTitDMimicProbe" : "FMGTitDMimicPin"}${id}</m_Name>
	<m_AnimName>${real}</m_AnimName>
	<m_ConditionPriority>300</m_ConditionPriority>
	<m_Looped>${looped}</m_Looped>
	<m_BlendTime>${blendIn.toFixed(2)}</m_BlendTime>
	<m_BlendOutTime>0.20</m_BlendOutTime>
	<m_deferredBoneAxis>Y</m_deferredBoneAxis>
	<m_SpeedScale>${speed.toFixed(2)}</m_SpeedScale>
	<m_SyncTrackingEnabled>false</m_SyncTrackingEnabled>
${timed ? `	<m_TrackTimeToVariable>${timed}</m_TrackTimeToVariable>
` : ""}	<m_useDeferredMovement>false</m_useDeferredMovement>
	<m_Conditions><m_Name>${who[0]}</m_Name><m_Type>BOOL</m_Type><m_Value>true</m_Value></m_Conditions>
${dir === HIT ? "" : `	<m_Conditions><m_Name>${who[1]}</m_Name><m_Type>STRING</m_Type><m_Value>${key}</m_Value></m_Conditions>
`}</animNode>
`);
  made++;
}
// Attacking and acting on the move (MP17, MP8). The player's legs walk on under a shot, swing or bite to eat, because the game
// plays that as a second layer on the upper body. Zombies have no such layer and a mod can't add one, so the two are put together
// here: legs and hips from the walk, everything above Spine1 from the action, and Spine1 turned so that the upper body keeps
// facing where the action wants it (all the way for attacks, partly for the rest, which then sways a little with the steps).
const LEGS = /^(Dummy01|Bip01|Bip01_Pelvis|Bip01_Spine|Bip01_[LR]_(Thigh|Calf|Foot|Toe0)|Bip01_Dress(Front|Back)(02)?)$/;
const KEY = /^(\s*)(\d+);([34]);([^;]+);;(.*)$/;
function keys(text) {                // bone -> { R, S, T } -> [[time, numbers]]
  const out = {}; let bone = null, part = null;
  for (const line of text.slice(text.search(/^AnimationSet \S+ \{/m)).split(/\r?\n/)) {
    let m;
    if (/^\s*Animation \{/.test(line)) bone = part = null;
    else if ((m = line.match(/^\s*\{ (\S+) \}/))) out[bone = m[1]] = {};
    else if ((m = line.match(/^\s*AnimationKey (\S+) \{/))) out[bone][part = m[1]] = [];
    else if (part && (m = line.match(KEY))) out[bone][part].push([+m[2], m[4].split(",").map(Number)]);
  }
  return out;
}
function at(list, time) {            // a looping clip's value at any time
  const end = list[list.length - 1][0], t = end ? time % end : 0;
  let i = 0; while (i < list.length - 2 && list[i + 1][0] <= t) i++;
  const [a, b] = [list[i], list[Math.min(i + 1, list.length - 1)]], f = b[0] > a[0] ? (t - a[0]) / (b[0] - a[0]) : 0;
  return blend(a[1], b[1], f);
}
const last = (list, time) => time >= list[list.length - 1][0] ? list[list.length - 1][1] : at(list, time);      // the same, not looping
function blend(a, b, f) {
  if (a.length !== 4) return a.map((v, i) => v + (b[i] - v) * f);
  const s = a.reduce((n, v, i) => n + v * b[i], 0) < 0 ? -1 : 1, q = a.map((v, i) => v + (b[i] * s - v) * f), l = Math.hypot(...q);
  return q.map(v => v / l);
}
// rotations are w, x, y, z; in these files a bone's place in the world is its own times its parent's
const times = ([w, x, y, z], [W, X, Y, Z]) => [w * W - x * X - y * Y - z * Z, w * X + x * W + y * Z - z * Y, w * Y - x * Z + y * W + z * X, w * Z + x * Y - y * X + z * W];
const back = ([w, x, y, z]) => [w, -x, -y, -z];
const base = (k, get, t) => times(times(get(k.Bip01_Spine.R, t), get(k.Bip01_Pelvis.R, t)), get(k.Bip01.R, t));
const same = (a, b) => Math.abs(Math.abs(a.reduce((n, v, i) => n + v * b[i], 0)) - 1) < 1e-4;
const mixed = [];
// What is held hangs on Bip01_Prop1 (right) and Bip01_Prop2 (left), and both hang on the hips, not on the hand (owner, 2026-12-29, test MP21: the flashlight
// went with the leg). So wherever a clip gets other legs or another arm, the held thing is put back in the hand here, as it lies there in the clip it comes from.
const turned = (v, q) => times(times(back(q), [0, ...v]), q).slice(1);
const PROP = { R: "Bip01_Prop1", L: "Bip01_Prop2" };
function hand(k, side, t) {          // where the hand is, seen from Bip01
  let R = [1, 0, 0, 0], T = [0, 0, 0];
  for (const b of ["Pelvis", "Spine", "Spine1", "Neck", ...["Clavicle", "UpperArm", "Forearm", "Hand"].map(n => side + "_" + n)]) {
    const v = turned(last(k["Bip01_" + b].T, t), R); T = T.map((x, i) => x + v[i]); R = times(last(k["Bip01_" + b].R, t), R);
  }
  return { T, R };
}
function grip(k, side, t) {          // how the held thing lies in that hand
  const h = hand(k, side, t), p = k[PROP[side]];
  return { T: turned(last(p.T, t).map((x, i) => x - h.T[i]), back(h.R)), R: times(last(p.R, t), back(h.R)) };
}
function inHand(text, name, side, held) {     // held(t): the grip it should have
  const k = keys(text), end = length(text), p = k[PROP[side]];
  if (!p || !p.T || !p.R) throw Error(name + ": no " + PROP[side]);
  const ts = [...new Set([...Array.from({ length: 49 }, (_, i) => Math.round(end * i / 48)), ...p.R.map(x => x[0]), ...p.T.map(x => x[0])])].sort((a, b) => a - b);
  const list = ts.map(t => { const h = hand(k, side, t), g = held(t), v = turned(g.T, h.R); return [t, { T: v.map((x, i) => x + h.T[i]), R: times(g.R, h.R) }]; });
  const out = put(text, name, (bone, part) => bone === PROP[side] && part !== "S" ? list.map(([t, v]) => [t, v[part]]) : null), got = keys(out);
  for (let i = 0; i <= 150; i++) {   // read it back, between the keys too: 0.02 tiles and 5 degrees at most
    const t = end * i / 150, a = grip(got, side, t), b = held(t), far = Math.hypot(...a.T.map((x, j) => x - b.T[j])) * 1.5, off = 2 * Math.acos(Math.min(1, Math.abs(a.R.reduce((n, x, j) => n + x * b.R[j], 0)))) * 180 / Math.PI;
    inHand.far = Math.max(inHand.far || 0, far); inHand.off = Math.max(inHand.off || 0, off);
    if (far > 0.02 || off > 5) throw Error(`${name}: what the ${side} hand holds is ${far.toFixed(3)} tiles and ${off.toFixed(1)} degrees off at ${Math.round(t)}`);
  }
  return out;
}
const read = n => fs.readFileSync(CLIPS + "/" + clips.get(n.toLowerCase()) + ".x", "utf8").replace(/\r\n/g, "\n");
const length = text => Math.max(...[...text.matchAll(/^\s*(\d+);[34];/gm)].map(m => +m[1]));
function cut(text, end) {            // the first part of a clip only (a heavy swing's copy ends after 0.9 s, its clip after 2.5)
  return text.replace(/(AnimationKey \S+ \{\s*\d+;\s*)(\d+)(;\s*\n)([\s\S]*?)\n(\s*\})/g, (all, head, n, mid, lines, tail) => {
    const list = lines.split("\n").map(l => l.match(KEY)).map(m => [+m[2], m[4].split(",").map(Number)]);
    if (list[list.length - 1][0] <= end) return all;
    const kept = list.filter(k => k[0] < end); kept.push([end, at(list, end)]);
    return head + kept.length + mid + kept.map(([t, v], i) => `   ${t};${v.length};${v.map(x => x.toFixed(6)).join(",")};;${i === kept.length - 1 ? ";" : ","}`).join("\n") + "\n" + tail;
  });
}
// from: where in the stride the steps begin (0 to 1). end: cut the action off after so many ticks. quick: steps this much faster.
function mix(name, walk, action, speed, looped, hold, from = 0, end = Infinity, quick = 1) {
  let source = read(action);
  if (length(source) > end) source = cut(source, end);
  const legs = keys(read(walk)), top = keys(source), W = legs.Bip01.R[legs.Bip01.R.length - 1][0];
  const L = Math.max(...Object.values(top).map(b => Math.max(...Object.values(b).map(k => k.length ? k[k.length - 1][0] : 0))));
  // the steps keep their own speed whatever speed the action plays at; a looping action gets a whole number of them
  const rate = looped ? Math.max(1, Math.round(L / speed / W)) * W / L : quick / speed;
  const step = t => t * rate + from * W;
  const count = Math.max(8, Math.round(L * rate / W * 20));
  const made = (list, value) => {
    const all = Array.from({ length: count + 1 }, (_, i) => { const t = Math.round(L * i / count); return [t, value(t)]; });
    const still = all.every(k => k[1].every((v, i) => Math.abs(v - all[0][1][i]) < 1e-5));
    return still ? [all[0], all[count]] : all;
  };
  const body = [];
  let text = source.replace(/^AnimationSet \S+ \{/m, "AnimationSet " + name + " {").replace(/^ Animation \{\n[\s\S]*?\n \}/gm, block => {
    const bone = (block.match(/\{ (\S+) \}/) || [])[1];
    if (!LEGS.test(bone) && bone !== "Bip01_Spine1") return block;
    return block.replace(/(AnimationKey (\S+) \{\s*\d+;\s*)(\d+)(;\s*\n)[\s\S]*?\n(\s*\})/g, (all, head, part, n, mid, end) => {
      if (!legs[bone] || !legs[bone][part]) throw Error(walk + " has no " + bone + " " + part);
      let list;
      if (LEGS.test(bone)) list = made(null, t => at(legs[bone][part], step(t)));
      else if (part === "R") list = made(null, t => {
        const facing = times(times(last(top[bone].R, t), base(top, last, t)), back(base(legs, at, step(t))));
        return blend(last(top[bone].R, t), facing, hold);
      });
      else return all;
      body.push(bone);
      const lines = list.map(([t, v], i) => `   ${t};${v.length};${v.map(x => x.toFixed(6)).join(",")};;${i === list.length - 1 ? ";" : ","}`);
      return head + list.length + mid + lines.join("\n") + "\n" + end;
    });
  });
  for (const side of ["R", "L"]) text = inHand(text, name, side, t => grip(top, side, t));
  // read it back: the legs are the walk's and really move, the hands the action's, the upper body faces the action's way
  const got = keys(text);
  for (const [t, v] of got.Bip01_L_Thigh.R) if (!same(v, at(legs.Bip01_L_Thigh.R, step(t)))) throw Error(name + ": legs differ at " + t);
  if (got.Bip01_L_Thigh.R.length < 8) throw Error(name + ": the legs stand still");
  got.Bip01_R_Hand.R.forEach(([t, v], i) => { if (!same(v, top.Bip01_R_Hand.R[i][1])) throw Error(name + ": hands differ at " + t); });
  if (hold === 1) for (const [t, v] of got.Bip01_Spine1.R) if (!same(times(v, base(got, last, t)), times(last(top.Bip01_Spine1.R, t), base(top, last, t)))) throw Error(name + ": the upper body turns away at " + t);
  if (new Set(body).size < 13) throw Error(name + ": only " + new Set(body).size + " bones changed");
  for (const m of text.matchAll(/AnimationKey \S+ \{\s*\d+;\s*(\d+);\s*\n([\s\S]*?)\n\s*\}/g)) if (+m[1] !== m[2].split("\n").length) throw Error(name + ": key count is wrong");
  mixed.push(name);
  mix.steps = L * rate / W;
  return name;
}

// An action over a crouch (tests MP26, MP28), put together as the game does it for the player: every bone lies between the crouch and the action by the action's
// own weights (m_SubStateBoneWeights; none given: DEFAULT, AnimNode.java). First made with the upper back wholly the action's, and it sat up straight.
const DEFAULT = [["Bip01_Spine1", 0.5, true], ["Bip01_Neck", 1, true], ["Bip01_BackPack", 1, true], ["Bip01_Prop1", 1, true], ["Bip01_Prop2", 1, true]];
const PARENT = (text => { const up = {}, open = []; for (const m of text.slice(0, text.search(/^AnimationSet \S+ \{/m)).matchAll(/Frame (\S+) \{|\{|\}/g)) { if (m[1]) { up[m[1]] = open.filter(Boolean).pop(); open.push(m[1]); } else if (m[0] === "{") open.push(null); else open.pop(); } return up; })(read("Bob_IdleSneak"));
function weights(mask) {
  const w = {};
  for (const bone of Object.keys(PARENT)) for (const [name, share, below] of mask) for (let b = bone; b; b = below ? PARENT[b] : null) if (b === name) w[bone] = Math.max(w[bone] || 0, share);
  return b => w[b] || 0;
}
// The legs hang from Bip01_Spine, but the game holds a player's thighs to Bip01 (IsoPlayer.java, addBoneReparent): what the action does to the back never moves
// them. Without that the copy's thighs came up with its back, 18 degrees and more too high (owner, tests MP28, MP29, MP32, MP33).
function below(k, get, t, bones) {   // where the last of these bones is, seen from Bip01
  let R = [1, 0, 0, 0], T = [0, 0, 0];
  for (const b of bones) { const v = turned(get(k["Bip01_" + b].T, t), R); T = T.map((x, i) => x + v[i]); R = times(get(k["Bip01_" + b].R, t), R); }
  return { T, R };
}
function crouched(name, crouch, action, speed, looped, mask) {
  const source = read(action), legs = keys(read(crouch)), top = keys(source), w = weights(mask), L = length(source), W = length(read(crouch));
  const rate = looped ? Math.max(1, Math.round(L / speed / W)) * W / L : 1 / speed, count = Math.max(24, Math.round(L * rate / W * 20)), changed = new Set();
  let text = put(source, name, (bone, part) => {
    if (part === "S" || w(bone) === 1 || !legs[bone] || !legs[bone][part] || bone === "Translation_Data") return null;
    changed.add(bone);
    const side = (bone.match(/^Bip01_([LR])_Thigh$/) || [])[1];
    if (side) return Array.from({ length: count + 1 }, (_, i) => {
      const t = Math.round(L * i / count), own = below(legs, at, t * rate, ["Pelvis", "Spine", side + "_Thigh"]);
      const got = (b, p) => blend(at(legs[b][p], t * rate), last(top[b][p], t), w(b)), body = {};
      for (const b of ["Bip01_Pelvis", "Bip01_Spine"]) body[b] = { R: got(b, "R"), T: got(b, "T") };
      const up = below(body, v => v, t, ["Pelvis", "Spine"]);
      return [t, part === "R" ? times(own.R, back(up.R)) : turned(own.T.map((x, j) => x - up.T[j]), back(up.R))];
    });
    return Array.from({ length: count + 1 }, (_, i) => { const t = Math.round(L * i / count); return [t, blend(at(legs[bone][part], t * rate), last(top[bone][part], t), w(bone))]; });
  });
  for (const side of ["R", "L"]) text = inHand(text, name, side, w("Bip01_" + side + "_Hand") > 0 ? t => grip(top, side, t) : t => { const s = t * rate % W; return grip(legs, side, s); });
  const got = keys(text);
  for (const side of ["L", "R"]) for (const [t] of got.Bip01_L_Thigh.R) {      // read it back: thigh and foot where the crouch has them
    const far = ["Pelvis", "Spine", side + "_Thigh"], foot = [...far, side + "_Calf", side + "_Foot"];
    if (!same(below(got, last, t, far).R, below(legs, at, t * rate, far).R)) throw Error(name + ": the thigh is off at " + t);
    const a = below(got, last, t, foot).T, b = below(legs, at, t * rate, foot).T;
    if (Math.hypot(...a.map((x, i) => x - b[i])) * 1.5 > 0.01) throw Error(name + ": the foot is off at " + t);
  }
  if (changed.size < 14) throw Error(name + ": only " + changed.size + " bones crouch");
  // how far it leans, chest over hips: never straighter than halfway to the action, as the player
  const lean = (k, t) => { let R = [1, 0, 0, 0], T = [0, 0, 0]; for (const b of ["Pelvis", "Spine", "Spine1", "Neck"]) { const v = turned(last(k["Bip01_" + b].T, t), R); T = T.map((x, i) => x + v[i]); R = times(last(k["Bip01_" + b].R, t), R); } return T; };
  crouched.lean = crouched.lean || {}; crouched.lean[name] = [lean(legs, 0), lean(got, 0), lean(top, 0)];
  mixed.push(name);
  crouched.steps = L * rate / W;
  return name;
}

// Aiming on the move (owner, 2026-12-29, test MP20: walking straight on or back its left arm swung 40 degrees). The player's legs step and a second layer holds the
// arms still in the aiming pose; so here too: legs from the step, everything above from the first frame of the aiming pose.
function put(text, name, change) {   // every bone's keys anew: change(bone, part, list, end) gives a list, or nil to leave them
  const end = length(text);
  const out = text.replace(/^AnimationSet \S+ \{/m, "AnimationSet " + name + " {").replace(/^ Animation \{\n[\s\S]*?\n \}/gm, block => {
    const bone = (block.match(/\{ (\S+) \}/) || [])[1];
    return block.replace(/(AnimationKey (\S+) \{\s*\d+;\s*)(\d+)(;\s*\n)([\s\S]*?)\n(\s*\})/g, (all, head, part, n, mid, lines, tail) => {
      const list = change(bone, part, lines.split("\n").map(l => l.match(KEY)).map(m => [+m[2], m[4].split(",").map(Number)]), end);
      return list ? head + list.length + mid + list.map(([t, v], i) => `   ${t};${v.length};${v.map(x => x.toFixed(6)).join(",")};;${i === list.length - 1 ? ";" : ","}`).join("\n") + "\n" + tail : all;
    });
  });
  fs.mkdirSync(MIX, { recursive: true });
  fs.writeFileSync(MIX + name + ".x", out);
  return out;
}
const still = (v, end) => [[0, v], [end, v]];
function aimStep(name, walk, pose) {
  const legs = keys(read(walk)), top = keys(read(pose)), W = legs.Bip01.R[legs.Bip01.R.length - 1][0], first = (k, p) => () => k[p][0][1];
  const facing = times(times(top.Bip01_Spine1.R[0][1], base(top, first1, 0)), [1, 0, 0, 0]);
  let text = put(read(walk), name, (bone, part, list, end) => {
    if (LEGS.test(bone) || !top[bone] || !top[bone][part]) return null;
    if (bone !== "Bip01_Spine1") return still(top[bone][part][0][1], end);
    return part === "R" ? Array.from({ length: 25 }, (_, i) => { const t = Math.round(end * i / 24); return [t, times(facing, back(base(legs, at, t)))]; }) : null;
  });
  for (const side of ["R", "L"]) text = inHand(text, name, side, () => grip(top, side, 0));
  const got = keys(text);
  if (!legs.Bip01_L_Thigh.R.every(([t, v]) => same(v, at(got.Bip01_L_Thigh.R, t))) || got.Bip01_L_Thigh.R.length < 8) throw Error(name + ": the legs are not the step's");
  for (const b of ["L_UpperArm", "L_Forearm", "R_UpperArm", "R_Forearm"]) for (const [, v] of got["Bip01_" + b].R) if (!same(v, top["Bip01_" + b].R[0][1])) throw Error(name + ": " + b + " still swings");
  for (const [t, v] of got.Bip01_Spine1.R) if (!same(times(v, base(legs, at, t)), facing)) throw Error(name + ": the upper body turns away at " + t);
  if (length(read(walk)) !== W) throw Error(name + ": not one stride");
  mixed.push(name);
  return name;
}
const first1 = (list) => list[0][1];
// The arm with a flashlight (owner, 2026-12-29, batch 38): the game lays that whole arm over anything else. pose: vanilla's clip for it, its first frame counts.
const ARM = { l: [/^Bip01_(L_(Clavicle|UpperArm|Forearm|Hand|Finger\w*)|Prop2)$/, "Bip01_L_"], r: [/^Bip01_(R_(Clavicle|UpperArm|Forearm|Hand|Finger\w*)|Prop1)$/, "Bip01_R_"] };
// hang: the arm hangs from the hips' point of view as in its own clip. The heavy flashlight's clip has another torso than aiming, so on ours the arm swung in and the
// lamp lay 0.11 to 0.16 tiles off yours, in front of the leg (owner, 2026-12-30, test MP25).
function withArm(name, clip, side, pose, hang = false) {
  const own = fs.existsSync(MIX + clip + ".x") ? fs.readFileSync(MIX + clip + ".x", "utf8") : read(clip), arm = keys(read(pose)), was = keys(own);
  const S = side.toUpperCase(), upper = ARM[side][1] + "UpperArm";
  const over = (k, t) => ["Pelvis", "Spine", "Spine1", "Neck"].reduce((R, b) => times(last(k["Bip01_" + b].R, t), R), [1, 0, 0, 0]), clav = arm[ARM[side][1] + "Clavicle"].R[0][1];
  const hung = times(times(arm[upper].R[0][1], clav), over(arm, 0)), lamp = arm[PROP[S]].T[0][1];
  const shoulder = (k, t) => {        // where the upper arm begins, seen from Bip01
    let R = [1, 0, 0, 0], T = [0, 0, 0];
    for (const [b, from, at0] of [...["Pelvis", "Spine", "Spine1", "Neck"].map(n => ["Bip01_" + n, k, t]), [ARM[side][1] + "Clavicle", arm, 0], [upper, arm, 0]]) { const v = turned(last(from[b].T, at0), R); T = T.map((x, i) => x + v[i]); R = times(last(from[b].R, at0), R); }
    return T;
  };
  const unit = v => { const l = Math.hypot(...v); return v.map(x => x / l); }, s0 = shoulder(arm, 0);
  const turn = t => {                 // the arm as in its own clip, then turned at the shoulder until the lamp is where the game has it
    const s1 = shoulder(was, t), a = unit(lamp.map((x, i) => x - s0[i])), b = unit(lamp.map((x, i) => x - s1[i]));
    const c = [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]], dot = a.reduce((n, x, i) => n + x * b[i], 0), q = (l => [1 + dot, ...c].map(x => x / l))(Math.hypot(1 + dot, ...c));
    const Q = Math.hypot(...turned(a, q).map((x, i) => x - b[i])) < 1e-6 ? q : back(q);
    return times(times(hung, Q), back(times(clav, over(was, t))));
  };
  const got = keys(inHand(put(own, name, (bone, part, list, end) => hang && bone === upper && part === "R" ? Array.from({ length: 25 }, (_, i) => { const t = Math.round(end * i / 24); return [t, turn(t)]; }) : ARM[side][0].test(bone) && arm[bone] && arm[bone][part] ? still(arm[bone][part][0][1], end) : null), name, S, () => grip(arm, S, 0))), other = side === "l" ? "Bip01_R_" : "Bip01_L_";
  if (hang) for (let i = 0; i <= 50; i++) {      // read it back: the lamp hangs where the game has it, 0.06 tiles at most
    const t = got.Bip01_Pelvis.R[got.Bip01_Pelvis.R.length - 1][0] * i / 50, far = Math.hypot(...last(got[PROP[S]].T, t).map((x, j) => x - arm[PROP[S]].T[0][1][j])) * 1.5;
    withArm.far = Math.max(withArm.far || 0, far);
    if (far > 0.06) throw Error(`${name}: the lamp hangs ${far.toFixed(3)} tiles from where the game has it`);
  }
  for (const b of ["UpperArm", "Forearm", "Hand"]) {
    if (!(hang && b === "UpperArm") && !got[ARM[side][1] + b].R.every(k => same(k[1], arm[ARM[side][1] + b].R[0][1]))) throw Error(name + ": the arm with the light is not the game's");
    if (!got[other + b].R.every((k, i) => same(k[1], was[other + b].R[i][1]))) throw Error(name + ": the other arm has changed");
  }
  mixed.push(name);
  return name;
}
const LIGHTS = { handgun: { ltorch: "Bob_IdleAimHgun_Torch", lheavy: "Bob_IdleAimHgun_HandTorch", langle: "Bob_IdleAimHgun_AngleTorch" },
  one: { ltorch: "Bob_IdleFlashLight", langle: "Bob_IdleAngleTorch", rtorch: "Bob_IdleFlashLight", rangle: "Bob_IdleAngleTorch" } };

// Not aiming the game lays the arm with the light over everything too, standing or running (AnimSets/player/maskingleft and maskingright; owner, 2026-12-29, test MP23)
const LOOSE = { handgun: ["ltorch", "langle"], one: ["ltorch", "langle", "rtorch", "rangle"] };
const CARRY = { up: { torch: "Bob_IdleFlashLight", angle: "Bob_IdleAngleTorch" }, low: { torch: "Bob_IdleSneakFlashlight", angle: "Bob_IdleSneakAngleFlashlight" } };

function moving(key, clip, speed) {
  if (/^(idle|sneak|aim)_/.test(key)) return write(key, clip, speed, true);
  write(key, clip, speed, true, OUT, undefined, LEGTIME);
  info[key] = `{ ms = ${Math.round(length(made1(clip)) / TICKS / speed * 1000)}, kind = "walk" }`;
}
function made1(clip) { return clip.startsWith("FMGTitDMimicProbe_") ? fs.readFileSync(MIX + clip + ".x", "utf8") : read(clip); }
for (const [cls, c] of Object.entries(C)) {
  for (const p of ["idle", "walk", "run", "sprint", "sneak", "sneakwalk", "sneakrun"]) {
    const clip = names((p === "sneakrun" ? SNEAKRUN[cls] : c[p]) + ".xml")[0];
    moving(`${p}_${cls}`, clip, SPEED[p]);
    for (const k of LOOSE[cls] || []) moving(`${p}_${cls}_${k}`, withArm(`FMGTitDMimicProbe_${p}_${cls}_${k}`, clip, k[0], (p.startsWith("sneak") ? CARRY.low : CARRY.up)[k.slice(1)]), SPEED[p]);
  }
  const s = names(c.strafe + ".xml");
  ["aim", null, "aimfwd", "aimback", "aimright", "aimleft", "aimbackleft", "aimbackright", "aimfwdright", "aimfwdleft"].forEach((p, i) => {
    if (i > 5 && !new RegExp(`Walk${i < 8 ? "Bwd" : "Aim"}.*Diag${/left$/.test(p) ? "L" : "R"}$`).test(s[i])) throw Error(cls + ": the diagonal steps have changed: " + s[i]);
    if (!p) return;
    const clip = p !== "aim" && /^(one|two|heavy|spear)$/.test(cls) ? aimStep(`FMGTitDMimicProbe_step_${cls}_${p}`, s[i], s[0]) : s[i];
    moving(`${p}_${cls}`, clip, p === "aim" ? SPEED.aim : 1);
    for (const [k, pose] of Object.entries(LIGHTS[cls] || {})) moving(`${p}_${cls}_${k}`, withArm(`FMGTitDMimicProbe_${p}_${cls}_${k}`, clip, k[0], pose, k === "lheavy"), p === "aim" ? SPEED.aim : 1);
  });
  // shooting with a light in the other hand: that arm stays where it is
  for (const [k, pose] of Object.entries(cls === "handgun" ? LIGHTS.handgun : {})) { const clip = withArm(`FMGTitDMimicProbe_shot_${k}`, c.hit, "l", pose, k === "lheavy"); for (const n of [1, 2]) write(`attack${n}_handgun_${k}`, clip, 1, false); }
  // two copies of every attack, used in turn, so a quick second shot starts its clip again
  for (const n of [1, 2]) write(`attack${n}_${cls}`, c.hit, 1, false);
  ["fwd", "back", "right", "left"].forEach((d, i) => {
    for (let slot = 0; slot < SLOTS; slot++) {
      const clip = mix(`FMGTitDMimicProbe_${cls}_${d}_${slot}`, s[i + 2], c.hit, 1, false, 1, slot / SLOTS, 1.15 * TICKS);
      for (const n of [1, 2]) write(`attack${d}${n}_${cls}_${slot}`, clip, 1, false);
      for (const [k, pose] of Object.entries(cls === "handgun" ? LIGHTS.handgun : {})) { const lit = withArm(clip + "_" + k, clip, "l", pose, k === "lheavy"); for (const n of [1, 2]) write(`attack${d}${n}_${cls}_${k}_${slot}`, lit, 1, false); }
    }
    for (const k of Object.keys(cls === "handgun" ? LIGHTS.handgun : {})) for (const n of [1, 2]) info[`attack${d}${n}_${cls}_${k}`] = `{ ms = ${Math.round(length(read(s[i + 2])) / TICKS * 1000)}, kind = "attack" }`;
    for (const n of [1, 2]) info[`attack${d}${n}_${cls}`] = `{ ms = ${Math.round(length(read(s[i + 2])) / TICKS * 1000)}, kind = "attack" }`;
  });
}
// The taken body swings while it keeps pace with you (owner, 2026-12-27): forward only, on legs fast enough for STRIDE tiles a second
// (FMGThingsInTheDarkMimicProbeHuskClient.lua). Vanilla's fighting walk covers 0.6 units a stride (measured), a unit is 1.5 tiles.
const STRIDE = 2.2, QUICK = STRIDE / (0.6 * 1.5 / 0.667);
for (const [cls, legs, hit] of [["one", "one"], ["two", "two"], ["heavy", "heavy"], ["spear", "spear"], ["barehand", "one", "Bob_Shove"]].map(([k, l, h]) => [k, names(C[l].strafe + ".xml")[2], h || C[k].hit])) {
  for (let slot = 0; slot < SLOTS; slot++) {
    const clip = mix(`FMGTitDMimicProbe_strike_${cls}_${slot}`, legs, hit, 1, false, 1, slot / SLOTS, 1.15 * TICKS, QUICK);
    for (const n of [1, 2]) write(`strike${n}_${cls}_${slot}`, clip, 1, false);
  }
  for (const n of [1, 2]) info[`strike${n}_${cls}`] = `{ ms = ${Math.round(length(read(legs)) / TICKS / QUICK * 1000)}, kind = "attack" }`;
}
// a molotov or bomb, as the player throws it (vanilla's speed: 1.83 s, out of the hand at 0.55 s = P.THROW_LEAD)
for (const n of [1, 2]) write(`attack${n}_throw`, "Bob_AttackThrowMolotov", 0.8, false);
for (const n of [1, 2]) { write(`attack${n}_barehand`, "Bob_Shove", 1, false); write(`attack${n}_knife`, "Bob_AttackKnife01_Hit", 1, false); }
// low fences, as the player does it: hands on the fence at a walk, a leap over it at a run or sprint (vanilla's speeds)
const VAULT = { one: "", two: "2handed", heavy: "Heavy", spear: "Spear", handgun: "Handgun", firearm: "Firearm", chainsaw: "2handed" };
const vault = (n, w) => { const f = fs.readdirSync(SETS + "climbfence").find(x => x.toLowerCase() === (n + w + ".xml").toLowerCase()); return f && names("climbfence/" + f)[0] || names("climbfence/" + n + ".xml")[0]; };
for (const [cls, w] of Object.entries(VAULT)) {
  write("vaultstart_" + cls, vault("climbFenceStart", w), 1.04, false);
  write("vaultend_" + cls, vault("climbFenceEnd", w), 1.04, false);
  write("vaultrun_" + cls, vault("vaultOverRun", w), 0.8, false);
  write("vaultsprint_" + cls, vault("vaultOverSprint", w), 0.8, false);
}
write("climbstart", "Bob_ClimbFence_Start", 1.2, false);
write("climbover", "Bob_ClimbFence_Success", 1.2, false);
// a flinch that starts anyway: over in a moment, or the zombie stays stuck in it
write("recover", "Bob_AttackHandgun", 8, false, HIT);

// Part 2 -------------------------------------------------------------------------------------------
// The true form on its own long skeleton (clips from make-mimic-probe-body.js)
write("true_idle", "FMGTitDMimicProbe_Idle", 1, true);
// steps at the pace it really moves (SPEED in the client file: 3.0 and 8.0 tiles a second), so the feet don't slide: one step
// cycle of vanilla's walk covers 0.551 and of its sprint 1.890 units (a unit is 1.5 tiles), on legs 1.35x as long
// the mod sets where in the stride they are, so the steps can follow a slower player (test VD3); ms = at those speeds
const TRUE = path.join(__dirname, "../FMGThingsInTheDark/common/media/anims_X/fmg_titd_mimicprobe/");
for (const [key, clip, rate] of [["true_walk", "Walk", 3.0 / (0.551 * 1.5 * 1.35 / 0.667)], ["true_run", "Run", 8.0 / (1.890 * 1.5 * 1.35 / 0.667)]]) {
  write(key, "FMGTitDMimicProbe_" + clip, 1, true, OUT, undefined, LEGTIME);
  info[key] = `{ ms = ${Math.round(length(fs.readFileSync(TRUE + "FMGTitDMimicProbe_" + clip + ".x", "utf8")) / TICKS / rate * 1000)}, kind = "walk" }`;
}
// its flight: planted feet go back at FLEE tiles a second in the clip
const FLEE = 7.11;
write("true_flee", "FMGTitDMimicProbe_Flee", 8.0 / FLEE, true);
for (const [k, c] of Object.entries({ hitleft: "HitLeft", hitright: "HitRight", fall: "Fall", getup: "GetUp" })) write("true_" + k, "FMGTitDMimicProbe_" + c, 1, false);
write("true_death", "FMGTitDMimicProbe_Death", 1, false);

// Its own moves (make-mimic-probe-moves.js): mv_ for the Mimic (and the copy), pv_ for the player it holds down. Each takes its time
// from a variable of its own, set by the mod every frame: both bodies stay together, and a move that is being left keeps its last
// frame while it fades out.
const MOVES = path.join(__dirname, "../FMGThingsInTheDark/common/media/anims_X/fmg_titd_mimicprobe_moves/"), OURS = "FMGTitDMimicProbe_";
if (!fs.existsSync(MOVES)) throw Error("run make-mimic-probe-moves.js first");
const LOOPED = /^(Stand|Laugh|HeadDoor_2_Bang|Choke_\w+|Weapon2H_\w+|2H_Hold|(1HBlunt|1HBlade|Bare)_vs_\w+)$/, PIN = ["fmgTitDPinned", "fmgTitDPinAnim"], AWAY = 10;
const moveMs = clip => Math.round(length(fs.readFileSync(MOVES + clip + ".x", "utf8")) / TICKS * 1000);
function own(key, clip, looped, fade, extra = "") {
  const player = key.startsWith("pv_"), time = (player ? "fmgTitDPv_" : "fmgTitDMv_") + key.slice(3);
  for (const dir of player ? PINSTATES.map(d => PLAYER + d) : [OUT]) write(key, clip, 1, looped, dir, player ? PIN : undefined, time, fade);
  info[key] = `{ ms = ${moveMs(clip)}, kind = "move", loop = ${looped}, var = "${time}"${extra} }`;
}
for (const f of fs.readdirSync(MOVES).sort()) {
  const [, who, n] = f.match(/^FMGTitDMimicProbe_([MP])_(\w+)\.x$/), copy = n === "Copy_Change";        // the copy's half of the change is played by the zombie
  own((who === "M" || copy ? "mv_" : "pv_") + n.toLowerCase(), OURS + who + "_" + n, LOOPED.test(n), /^(Land|KnockedDown|Choke|Weapon2H|2H_Hold|\w+_vs_|Ending|Change|Leap)/.test(n) ? 0.05 : 0.1);
}
// the change the other way: from its crouch down on hands and knees, then the copy gets up from there
own("mv_changeback", OURS + "M_Change", false, 0.25, `, from = ${(AWAY / 34).toFixed(4)}, to = 0, share = ${(AWAY * 1.4 / 34).toFixed(4)}`);
own("mv_copy_changeback", OURS + "P_Copy_Change", false, 0.05, ", from = 1, to = 0");
// up a wall and, the same backwards, down it (owner, 2026-12-28)
for (const f of fs.readdirSync(MOVES)) { const n = (f.match(/_M_(ClimbUp_\d_(?!Window)\w+)\.x$/) || [])[1]; if (n) own("mv_" + n.toLowerCase().replace("up", "down"), OURS + "M_" + n, false, 0.2, ", from = 1, to = 0"); }
// The copy on a ladder: vanilla's three clips. Getting off at the top, vanilla moves the player by the clip's own root (AnimSets
// climbLadderOffTop); here the mod moves it, so that way is taken out of a copy of the clip and given to the mod (P.LADDER_OFF: tiles ahead).
const LADDER = (() => {
  const name = "FMGTitDMimicProbe_ladder_off", way = [];
  const text = read("Bob_Ladder_GetOffTop").replace(/^AnimationSet \S+ \{/m, "AnimationSet " + name + " {").replace(/^ Animation \{\n[\s\S]*?\n \}/gm, block => (block.match(/\{ (\S+) \}/) || [])[1] !== "Bip01" ? block
    : block.replace(/(AnimationKey T \{\s*\d+;\s*\d+;\s*\n)([\s\S]*?)(\n\s*\})/, (all, head, lines, end) => { let y0 = null; return head + lines.split("\n").map(l => { const m = l.match(KEY), v = m[4].split(",").map(Number); if (y0 === null) y0 = v[1]; way.push([+m[2], v[1] - y0]); v[1] = y0; return `   ${m[2]};3;${v.map(x => x.toFixed(6)).join(",")};;${m[5]}`; }).join("\n") + end; }));
  fs.mkdirSync(MIX, { recursive: true }); fs.writeFileSync(MIX + name + ".x", text); mixed.push(name);
  const end = way[way.length - 1][0], N = 24;
  if (way.length < 20 || way[way.length - 1][1] < .4) throw Error("the ladder clip has changed");
  for (const [key, clip, loop, ms] of [["ladder_on", "Bob_Ladder_GetOnBottom", false], ["ladder_up", "Bob_Ladder_ClimbUp", true], ["ladder_off", name, false, end / TICKS * 1000]])
    for (const [k, extra] of [[key, ""], [key.replace("_", "_down_"), ", from = 1, to = 0"]]) {
      const time = "fmgTitDMv_" + k; write(k, clip, 1, loop, OUT, undefined, time, 0.2);
      info[k] = `{ ms = ${Math.round(ms || length(read(clip)) / TICKS * 1000)}, kind = "move", loop = ${loop}, var = "${time}"${extra} }`;
    }
  return Array.from({ length: N + 1 }, (_, i) => { const t = end * i / N, k = Math.max(1, way.findIndex(w => w[0] >= t)), [a, b] = [way[k - 1], way[k]]; return +((a[1] + (b[1] - a[1]) * (b[0] > a[0] ? (t - a[0]) / (b[0] - a[0]) : 1)) * 1.5).toFixed(4); });
})();
for (const d of PINSTATES) write("pin_up", "Bob_GetUp_Back", 1, false, PLAYER + d, PIN, null, 0.25);
info.pin_up = `{ ms = ${Math.round(length(read("Bob_GetUp_Back")) / TICKS * 1000)}, kind = "still" }`;
// the victim's body on its feet again, with nothing in hand
// and hit by a weapon, as a player takes a blow (owner, 2026-12-27): from the front and from behind
for (const [cls, w] of Object.entries({ one: "", two: "2H", heavy: "2H_Heavy", handgun: "Hgun", firearm: "Rifle" })) for (const [side, name] of [["", "Bob_HitReact"], ["back", "Bob_HitReactBehind"]]) for (const n of [1, 2]) {
  const clip = name + w + "_01", key = `hurt${side}${n}_${cls}`;
  write(key, clip, 1, false);
  info[key] = `{ ms = ${Math.round(length(read(clip)) / TICKS * 1000)}, kind = "still" }`;
}
for (const n of [1, 2]) write("stomp" + n, "Bob_AttackFloorStamp", 1.28, false);

// Everything the player does with their hands (eating, reading, crafting ...): one entry each, and a table that tells the
// victim's game which one fits. Entries build on each other (x_extends) and conditions with the same x_name replace.
const ACT = SETS + "actions/", files = new Map(fs.readdirSync(ACT).filter(f => f.endsWith(".xml")).map(f => [f.toLowerCase(), f]));
function entry(file, depth = 0) {
  const t = fs.readFileSync(ACT + files.get(file.toLowerCase()), "utf8").replace(/<!--[\s\S]*?-->/g, "").replace(/<m_Transitions[\s\S]*?<\/m_Transitions>/g, "");
  const from = (t.match(/<animNode[^>]*x_extends="([^"]+)"/) || [])[1];
  const e = from && depth < 6 && files.has(from.toLowerCase()) ? entry(from, depth + 1) : { conds: new Map() };
  const own = t.replace(/<m_Conditions[\s\S]*?<\/m_Conditions>/g, "").replace(/<m_(2DBlends|Events|SubStateBoneWeights)[\s\S]*?<\/m_\1>/g, "");
  for (const k of ["m_AnimName", "m_SpeedScale", "m_Looped"]) { const m = own.match(new RegExp("<" + k + ">([^<]*)<")); if (m) e[k] = m[1]; }
  e.mask = (e.mask || []).map(x => [...x]);       // the weights go by their place, an empty one leaves its place as it was
  [...t.matchAll(/<m_SubStateBoneWeights\s*\/>|<m_SubStateBoneWeights[^>]*>([\s\S]*?)<\/m_SubStateBoneWeights>/g)].forEach((m, i) => {
    const v = k => ((m[1] || "").match(new RegExp("<" + k + ">([^<]*)<")) || [])[1], was = e.mask[i] || ["", 1, true];
    e.mask[i] = [v("boneName") || was[0], v("weight") === undefined ? was[1] : +v("weight"), v("includeDescendants") === undefined ? was[2] : v("includeDescendants") === "true"];
  });
  if (!e.m_AnimName) { const m = t.match(/<m_AnimName>([^<]+)/); if (m) e.m_AnimName = m[1]; }
  for (const m of t.matchAll(/<m_Conditions([^>]*)>([\s\S]*?)<\/m_Conditions>/g)) {
    const id = (m[1].match(/x_name="([^"]+)"/) || [, "own" + e.conds.size])[1], c = { ...(e.conds.get(id) || {}) };
    for (const k of ["Name", "Type", "Value"]) { const v = m[2].match(new RegExp("<m_" + k + ">([^<]*)<")); if (v) c[k] = v[1]; }
    e.conds.set(id, c);
  }
  return e;
}
// Which legs go under them, as the mod picks them (P.wayOf): walking, and while aiming at the pace of an aimed walk in all four directions.
const AIMLEGS = (s => ({ aimfwd: s[2], back: s[3], right: s[4], left: s[5] }))(names(C.handgun.strafe + ".xml"));
// Crouched, standing still and on the move (owner, 2026-12-30, test MP26). Aiming the game stands you up, so there the four above stay.
const CROUCH = { sneak: names(C.one.sneak + ".xml")[0], sneakwalk: names(C.one.sneakwalk + ".xml")[0] };
const upright = [], seen = new Map(), rows = [], skipped = [], walks = {};
// the common ones only: every clip is about 0.3 MB
const WALKING = /^act_(eat(?!.*sitting)\w*|drink\w*|smoke\w*|takepills|load\w+|rack(?!.*aim$)\w+|insertbullets|bandage(left|right)arm|dropwhilemoving)$/;
for (const file of [...files.values()].sort()) {
  const e = entry(file), conds = [...e.conds.values()];
  if (!e.m_AnimName || !conds.length || !clips.has(e.m_AnimName.toLowerCase())) { skipped.push(file); continue; }
  const speed = Math.max(0.3, Math.min(2, parseFloat(e.m_SpeedScale) || 1)), looped = e.m_Looped !== "false";
  const sig = e.m_AnimName + speed + looped;
  if (!seen.has(sig)) {
    seen.set(sig, "act_" + file.replace(/\.xml$/, "").replace(/[^A-Za-z0-9]/g, "").toLowerCase());
    const ms = Math.round(length(read(e.m_AnimName)) / TICKS / speed * 1000);
    write(seen.get(sig), e.m_AnimName, speed, looped, OUT, undefined, HANDTIME);
    info[seen.get(sig)] = `{ ms = ${ms}, kind = "act", of = "${seen.get(sig)}", loop = ${looped}, clip = "${e.m_AnimName.toLowerCase()}", secs = ${(length(read(e.m_AnimName)) / TICKS).toFixed(4)} }`;      // clip, secs: P.beatOf
    // what a player can do while walking (MP8): the same on walking legs, and on the legs of every way you step while you aim (test MP24: eating sideways it slid)
    const act = seen.get(sig);
    if (WALKING.test(act)) for (const [d, legs] of Object.entries({ fwd: "Bob_Walk", ...AIMLEGS })) {
      write(act + "_" + d, mix(`FMGTitDMimicProbe_${act.slice(4)}_${d}`, legs, e.m_AnimName, speed, looped, 0.6), speed, looped, OUT, undefined, HANDTIME);
      info[act + "_" + d] = `{ ms = ${ms}, kind = "act", of = "${act}", loop = ${looped}, steps = ${mix.steps.toFixed(4)} }`;
      walks[act + "_" + d] = true;
    }
    const own = weights(e.mask.length ? e.mask : DEFAULT)("Bip01_L_Thigh") > 0;      // the whole body's (drinking from a tap): the player doesn't crouch there either
    if (own && WALKING.test(act)) upright.push(act);
    if (!own && (WALKING.test(act) || /^act_(takepills|insertbullets)sneaking$/.test(act))) for (const [d, legs] of Object.entries(CROUCH)) {
      write(act + "_" + d, crouched(`FMGTitDMimicProbe_${act.slice(4)}_${d}`, legs, e.m_AnimName, speed, looped, e.mask.length ? e.mask : DEFAULT), speed, looped, OUT, undefined, HANDTIME);
      info[act + "_" + d] = `{ ms = ${ms}, kind = "act", of = "${act}", loop = ${looped}${d === "sneakwalk" ? `, steps = ${crouched.steps.toFixed(4)}` : ""} }`;
      walks[act + "_" + d] = true;
    }
  }
  let set = [];                      // "OR" splits an entry's conditions into sets; one whole set has to fit
  const sets = [set];
  for (const c of conds) if (c.Type === "OR") sets.push(set = []); else set.push(c);
  // an "OR" drops the first set's action name, and "2handforced" alone would count no more than eating with one hand (test MP8, the burger)
  const doing = conds.find(c => c.Name === "PerformingAction");
  if (doing) for (const s of sets) if (!s.some(c => c.Name === "PerformingAction")) s.unshift(doing);
  for (const s of sets) {
    if (!s.some(c => c.Type === "STRING")) continue;
    if (s.some(c => c.Type !== "STRING" && c.Type !== "BOOL")) throw Error("new kind of condition in " + file);
    const lua = s.map(c => `{ "${c.Name}", ${c.Type === "BOOL" ? c.Value.toLowerCase() === "true" : JSON.stringify((c.Value || "").toLowerCase())} }`);
    rows.push(`    { k = "${seen.get(sig)}", hands = ${s.some(c => /^is(Loading|Racking|Unloading)$/.test(c.Name))}${e.m_SpeedScale === "ReloadSpeed" ? ", paced = true" : ""}, ${lua.join(", ")} },`);
  }
}
// The reloads of Guns of Marz, standing only: walking ones would have to be mixed from its files. Conditions without a name go by their place.
function gunEntry(file, depth = 0) {
  const t = fs.readFileSync(file, "utf8").replace(/<!--[\s\S]*?-->/g, ""), from = (t.match(/<animNode[^>]*x_extends="([^"]+)"/) || [])[1], up = from && path.dirname(file) + "/" + from;
  const e = up && depth < 6 && fs.existsSync(up) ? gunEntry(up, depth + 1) : { conds: [] };
  const own = t.replace(/<m_Conditions\s*\/>/g, "").replace(/<m_Conditions[\s\S]*?<\/m_Conditions>/g, "").replace(/<m_(2DBlends|Events|SubStateBoneWeights)[\s\S]*?<\/m_\1>/g, "");
  for (const k of ["m_AnimName", "m_SpeedScale", "m_Looped"]) { const m = own.match(new RegExp("<" + k + ">([^<]*)<")); if (m) e[k] = m[1]; }
  [...t.matchAll(/<m_Conditions\s*\/>|<m_Conditions[^>]*>([\s\S]*?)<\/m_Conditions>/g)].forEach((m, i) => {
    const c = e.conds[i] = { ...(e.conds[i] || {}) };
    for (const k of ["Name", "Type", "Value"]) { const v = (m[1] || "").match(new RegExp("<m_(?:String|Bool)?" + k + ">([^<]*)<")); if (v) c[k] = v[1]; }
  });
  return e;
}
const gunRows = [];
for (const file of under(GUNS + "AnimSets/player/actions/").filter(f => f.endsWith(".xml")).sort()) {
  const e = gunEntry(file), name = (e.m_AnimName || "").toLowerCase(), theirs = gunClips.has(name);
  if (!e.conds.length || !(theirs || clips.has(name)) || e.conds.some(c => !/^(STRING|BOOL)$/.test(c.Type))) { skipped.push(path.basename(file)); continue; }
  const looped = e.m_Looped !== "false", sig = e.m_AnimName + 1 + looped;
  if (!seen.has(sig)) {
    const act = "act_gm" + path.basename(file, ".xml").replace(/[^A-Za-z0-9]/g, "").toLowerCase(), ms = theirs ? glbMs(gunClips.get(name)) : Math.round(length(read(name)) / TICKS * 1000);
    if (info[act] || !(ms > 50 && ms < 20000)) throw Error(act + ": twice, or " + ms + " ms");
    seen.set(sig, act);
    write(act, e.m_AnimName, 1, looped, OUT, undefined, HANDTIME);
    info[act] = `{ ms = ${ms}, kind = "act", of = "${act}", loop = ${looped} }`;
  }
  gunRows.push(`    { k = "${seen.get(sig)}", hands = true${e.m_SpeedScale === "ReloadSpeed" ? ", paced = true" : ""}, ${e.conds.map(c => `{ "${c.Name}", ${c.Type === "BOOL" ? c.Value.toLowerCase() === "true" : JSON.stringify((c.Value || "").toLowerCase())} }`).join(", ")} },`);
}
if (!gunRows.length) console.log("!! Guns of Marz not found: no reloads for it");
// Hand to the mouth for a shout or a whisper (test VO1), standing and on the move; two of each, used in turn (P.gestureOf).
for (const [key, clip, ways] of [["call", "Bob_EmoteShout", { fwd: "Bob_Walk", ...AIMLEGS, run: names(C.one.run + ".xml")[0] }], ["callsneak", "Bob_StealthEmoteShout", { fwd: names(C.one.sneakwalk + ".xml")[0], ...AIMLEGS }]]) {
  const speed = 0.8, ms = Math.round(length(read(clip)) / TICKS / speed * 1000), made = {};      // vanilla's speed (emote/default.xml)
  if (Math.abs(ms - 2292) > 5) throw Error("P.CALL_MS should be " + ms);
  for (const [d, legs] of Object.entries(ways)) made[d] = [mix(`FMGTitDMimicProbe_${key}_${d}`, legs, clip, speed, false, 0.6), mix.steps];
  for (const n of [1, 2]) {
    const act = "act_" + key + n;
    write(act, clip, speed, false, OUT, undefined, HANDTIME, 0.2);
    info[act] = `{ ms = ${ms}, kind = "act", of = "${act}", loop = false }`;
    for (const [d, [name, steps]] of Object.entries(made)) {
      write(act + "_" + d, name, speed, false, OUT, undefined, HANDTIME, 0.2);
      info[act + "_" + d] = `{ ms = ${ms}, kind = "act", of = "${act}", loop = false, steps = ${steps.toFixed(4)} }`;
      walks[act + "_" + d] = true;
    }
  }
}
fs.writeFileSync(TABLE, `-- FMG Things in the Dark: MIMIC RISK TEST (RM-24, MP8). TEST CODE, written by tools/make-mimic-probe-anims.js, don't edit.
-- What the player's own action animations ask for, and the Mimic's animation for it. hands = it keeps the weapon in hand.
FMGThingsInTheDark = FMGThingsInTheDark or {}
FMGThingsInTheDark.MimicProbeActions = {
${rows.join("\n")}
}
-- the same for a mod that brings its own reload animations: first choice while it is on
FMGThingsInTheDark.MimicProbeGunMod = "${GUNMOD}"
FMGThingsInTheDark.MimicProbeGunActions = {
${gunRows.join("\n")}
}
-- the ones that also exist on walking legs
FMGThingsInTheDark.MimicProbeWalks = { ${Object.keys(walks).map(k => k + " = true").join(", ")} }
-- the copy gets off a ladder at the top: tiles ahead, in equal steps of its clip
FMGThingsInTheDark.MimicProbeLadderOff = { ${LADDER.join(", ")} }
-- how long each animation is that takes its time from us (P.animate)
FMGThingsInTheDark.MimicProbeSlots = ${SLOTS}
FMGThingsInTheDark.MimicProbeClips = {
${Object.entries(info).map(([k, v]) => "    " + k + " = " + v + ",").join("\n")}
}
`);
console.log(`${made} entries written, ${mixed.length} mixed clips, ${rows.length} + ${gunRows.length} action rules, without an animation of their own: ${skipped.join(", ")}; the heavy lamp at most ${withArm.far.toFixed(3)} tiles off; never crouched: ${upright.join(", ") || "none"}`);
if (process.argv.includes("--lean")) for (const [n, l] of Object.entries(crouched.lean)) console.log(n.slice(18), "shoulders ahead: crouch", ...l.map(v => v.map(x => x.toFixed(2)).join(",")));
