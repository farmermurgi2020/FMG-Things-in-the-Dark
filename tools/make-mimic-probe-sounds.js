// The Mimic's sounds (TEST CODE, RM-29), made from CC0 recordings on freesound.org (free for any use, no credit needed).
//   node tools/make-mimic-probe-sounds.js --drafts   cuts every option to content/cuts/mimic for the Workbench (Approvals > Sounds)
//   ... --drafts --only=Wail                         cuts only that moment's options
//   node tools/make-mimic-probe-sounds.js            puts the kept option of each moment in the mod, with the sound script
//   node tools/make-mimic-probe-sounds.js --remove   takes them out of the mod again (before a Workshop upload)
// Recordings: content/Sound FX/freesound/<id>.mp3 (git-ignored; page: https://freesound.org/s/<id>/). Each is pitched, roughened and
// set to the loudness of the owner's reference. A loop's end is faded into its own beginning. Needs ffmpeg.
const fs = require("fs"), path = require("path");
const { execFileSync } = require("child_process");
const ROOT = path.join(__dirname, "..");
const SRC = path.join(ROOT, "content", "Sound FX", "freesound");
const DRAFTS = path.join(ROOT, "content", "cuts", "mimic");
const MEDIA = path.join(ROOT, "FMGThingsInTheDark", "common", "media");
const SCRIPT = path.join(MEDIA, "scripts", "FMGThingsInTheDarkMimicProbe_sounds.txt");
const LIST = path.join(__dirname, "workbench", "sounds.json");
const RATE = 44100;

// db: loudness, as the reference; far: tiles it carries; bang: where its loudest moment starts, in seconds.
// Options: [letter, freesound id, its name there, from, to, { loop: overlap in seconds, pitch, rough }]
const MOMENTS = {
  Idle: { when: "Stands or walks, round and round", db: -22, far: 30, options: [
    ["A", 567723, "Monster breathing", 0.5, 9.5, { loop: 0.8, pitch: 0.85, rough: 1.5 }],
    ["B", 819534, "Growl", 0, 5.4, { loop: 0.8, pitch: 0.9, rough: 1.5 }],
    ["C", 512513, "HorrorCaveAmbience", 4, 14, { loop: 1.2, pitch: 1, rough: 2 }]] },
  Run: { until: "Idle", when: "Runs at you or runs away, round and round", db: -14, far: 60, options: [
    // round 2 (A-C were music or not eerie): all on the growl of Idle B, so it is the same creature. Layers: [id, from, to, pitch, share]
    ["D", 0, "Idle B's growl + beast panting", 0, 6, { loop: 0.5, rough: 2, pulse: 0.35, layers: [[819534, 0, 5.4, 1.05, 1], [416231, 0.4, 6.4, 0.85, 0.9]] }],
    ["E", 0, "Idle B's growl + ghostly moaning", 0, 6, { loop: 0.6, rough: 2, pulse: 0.25, layers: [[819534, 0, 5.4, 1, 0.9], [858464, 0.5, 7.5, 0.7, 0.8]] }],
    ["F", 0, "Idle B's growl + Sea Creature Roar", 0, 5, { loop: 0.8, rough: 2, pulse: 0.2, layers: [[819534, 0, 5.4, 1, 0.6], [837799, 2.6, 5.7, 0.9, 1]] }],
    ["G", 0, "Idle B's growl + moaning + distorted laughter", 0, 7, { loop: 0.8, rough: 2.5, pulse: 0.2, layers: [[819534, 0, 5.4, 1, 0.8], [858464, 0.5, 7.5, 0.6, 0.45], [718345, 5, 11, 0.7, 0.7]] }]] },
  Laugh: { when: "Laughs, round and round while it laughs", db: -16, far: 60, options: [
    ["A", 337164, "monster-laugh", 0, 4.6, { loop: 0.3, pitch: 0.95, rough: 2 }],
    ["B", 585799, "Demonic Voice", 0, 6.5, { loop: 0.3, pitch: 1, rough: 2 }],
    ["C", 789091, "DemonLaughInCave", 0, 6.3, { loop: 0.4, pitch: 0.75, rough: 2 }],
    ["D", 840341, "Ghost horror evil laugh", 0, 3.9, { loop: 0.3, pitch: 0.7, rough: 2 }]] },
  KnockLaugh: { when: "Behind the door with its 3 knocks, quiet", db: -25, far: 25, options: [
    ["A", 169826, "Evil Laugh", 0, 5.2, { pitch: 0.75, rough: 1.2 }],
    ["B", 500028, "Monster Laughing", 0, 3.7, { pitch: 0.8, rough: 1.2 }],
    ["C", 718345, "Distorted female and male laughter", 4, 9.5, { pitch: 0.85, rough: 1.2 }]] },
  Wail: { first: true, when: "Stage 1: from a mirror near you, round and round, louder the closer you are", db: -22, far: 20, options: [
    ["A", 556419, "Ghost wails", 25, 41, { loop: 1.5, pitch: 0.9, rough: 1.2 }],
    ["B", 764189, "Crowd wailing, crying", 2, 17, { loop: 1.5, pitch: 0.7, rough: 1.2 }],
    ["C", 0, "Ghostly moaning + ghost wails + crowd wailing", 0, 14, { loop: 1.2, rough: 1.3, layers: [[858464, 0.5, 8, 0.7, 0.7], [556419, 25, 40, 0.8, 1], [764189, 2, 17, 0.6, 0.5]] }]] },
  Leap: { when: "Leaps at you", db: -11, far: 60, options: [
    ["A", 738606, "Jumpscare02", 0, 3.4, { pitch: 0.9, rough: 2 }],
    ["B", 366168, "Intense Jumpscare", 0, 1.9, { pitch: 0.7, rough: 1.5 }],
    ["C", 678609, "TRTF2 Jumpscare Sound Remake 1", 0, 2.2, { pitch: 0.75, rough: 1.5 }]] },
  Choke: { when: "The struggle while it chokes you, round and round", db: -18, far: 40, options: [
    ["A", 830859, "Abomination Monster Vocalizations", 3, 8.5, { loop: 0.6, pitch: 0.8, rough: 2 }],
    ["B", 844096, "heavy_breathing_beast", 0.5, 6.4, { loop: 0.5, pitch: 0.75, rough: 2 }],
    ["C", 467461, "CreatureGrowlBreath", 4.4, 8.2, { loop: 0.5, pitch: 0.8, rough: 2.5 }]] },
  Kicked: { when: "Your kick throws it off; the bang lands on your foot", db: -12, far: 60, bang: 0.31, options: [
    ["A", 738980, "Jumpscare04", 0, 6, { pitch: 0.9, rough: 1.5 }],
    ["B", 867757, "Horror Stinger/Impacts", 7, 10.4, { pitch: 1, rough: 3 }],
    ["C", 738978, "Jumpscare03", 0, 5.5, { pitch: 1, rough: 2 }]] },
  Lose: { when: "Losing scene, round and round until you leave the death screen", db: -17, far: 40, options: [
    ["A", 118703, "Evil Laughs Demonic Echos", 13.8, 24, { loop: 0.8, pitch: 0.85, rough: 2 }],
    ["B", 718345, "Distorted female and male laughter", 3.5, 14.5, { loop: 1, pitch: 0.75, rough: 2.5 }],
    ["C", 556701, "Ghost Monster Scream", 0.5, 11, { loop: 1, pitch: 0.75, rough: 2 }]] },
  Change: { when: "Changes into its true form", db: -18, far: 30, options: [
    ["A", 673811, "Creature Reeling From an Attack", 0, 3.6, { pitch: 0.8, rough: 2 }],
    ["B", 642952, "die", 0, 3.2, { pitch: 0.8, rough: 2 }]] },
  ChangeBack: { when: "Changes back into the copy", db: -20, far: 30, options: [
    ["A", 673811, "Creature Reeling From an Attack, backwards", 0, 3.6, { pitch: 0.8, rough: 2, back: true }],
    ["B", 734841, "dyingBeast, backwards", 0, 2.8, { pitch: 1, rough: 2, back: true }]] },
  Hurt: { when: "Each hit on its true form", db: -16, far: 40, options: [
    ["A", 555424, "Zombie Pain 1", 0, 1.5, { pitch: 0.7, rough: 1.5 }],
    ["B", 673811, "Creature Reeling From an Attack", 0, 1, { pitch: 0.9, rough: 2 }]] },
  Death: { when: "Dies", db: -16, far: 40, options: [
    ["A", 671190, "Monster Death Noises", 8, 9.7, { pitch: 0.7, rough: 1.5 }],
    ["B", 734841, "dyingBeast", 0, 3.2, { pitch: 0.9, rough: 3 }]] },
};

const file = (n) => "tid_mimicprobe_" + n.toLowerCase() + ".ogg";
const draft = (n, l) => "mimic_" + n.toLowerCase() + "_" + l.toLowerCase() + ".ogg";
const optionId = (n, l) => "mimic-" + n + "-" + l;
const run = (args, input) => execFileSync("ffmpeg", ["-v", "error", ...args], { input, maxBuffer: 1 << 28 });
const floats = (b) => new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + (b.length & ~3)));

// Loudness of its loud parts: quarter seconds within 15 dB of the loudest one.
function loudness(a) {
  const w = RATE / 4, e = [];
  for (let i = 0; i + w / 2 < a.length; i += w) { const p = a.subarray(i, i + w); e.push(p.reduce((s, v) => s + v * v, 0) / p.length); }
  const top = Math.max(...e), loud = e.filter((v) => v > top / 31.6);
  return 10 * Math.log10(loud.reduce((s, v) => s + v, 0) / loud.length + 1e-12);
}

// The end of a piece faded into its own beginning.
function round(a, x) {
  const n = a.length - x, out = a.slice(0, n);
  for (let i = 0; i < x; i++) { const t = (i / x) * Math.PI / 2; out[i] = a[i] * Math.sin(t) + a[n + i] * Math.cos(t); }
  return out;
}

const STEP = 1 / 3;                         // its run is two steps in 0.67 s
// Several recordings at once, each made to go round first; every layer equally loud before its share.
function mix(seconds, layers) {
  const out = new Float32Array(Math.round(seconds * RATE));
  for (const [id, from, to, pitch, share] of layers) {
    const a = round(floats(run(["-i", path.join(SRC, id + ".mp3"), "-map", "0:a", "-ac", "1", "-af",
      `aresample=${RATE},atrim=${from}:${to},asetpts=PTS-STARTPTS,asetrate=${Math.round(RATE * pitch)},aresample=${RATE},highpass=f=35,lowpass=f=5000`, "-f", "f32le", "-"])), Math.round(0.5 * RATE));
    const g = share * 10 ** ((-20 - loudness(a)) / 20);
    for (let i = 0; i < out.length; i++) out[i] += a[i % a.length] * g;
  }
  return out;
}

function cut(name, m, [letter, id, , from, to, o], target) {
  const f = [`atrim=${from}:${to}`, "asetpts=PTS-STARTPTS", `asetrate=${Math.round(RATE * o.pitch)}`, `aresample=${RATE}`, "highpass=f=35", "lowpass=f=6500"];
  if (o.back) f.push("areverse");
  // a mix: as long as a whole number of steps, once its overlap is gone
  let a = o.layers ? mix(Math.round(to / STEP) * STEP + o.loop, o.layers) : floats(run(["-i", path.join(SRC, id + ".mp3"), "-map", "0:a", "-ac", "1", "-af", `aresample=${RATE},` + f.join(","), "-f", "f32le", "-"]));
  // rough: driven into a soft limit, which adds the reference's distortion; then the wanted loudness
  const drive = o.rough * 10 ** ((-14 - loudness(a)) / 20);
  a = a.map((v) => Math.tanh(v * drive));
  for (let pass = 0; pass < 3; pass++) { const g = 10 ** ((m.db - loudness(a)) / 20); a = a.map((v) => { const x = v * g; return Math.abs(x) < 0.8 ? x : Math.sign(x) * (0.8 + 0.18 * Math.tanh((Math.abs(x) - 0.8) / 0.18)); }); }
  if (o.loop) {
    a = round(a, Math.round(o.loop * RATE));
    const steps = Math.round(a.length / RATE / STEP);
    if (o.pulse) for (let i = 0; i < a.length; i++) a[i] *= 1 - o.pulse * (0.5 - 0.5 * Math.cos(2 * Math.PI * steps * i / a.length));     // swells with its steps
  } else {
    if (m.bang) {                          // its first loud moment to where the move needs it
      const w = 882, e = [];
      for (let i = 0; i + w <= a.length; i += w) e.push(a.subarray(i, i + w).reduce((s, v) => s + v * v, 0));
      const at = e.findIndex((v) => v > Math.max(...e) / 5) * w, shift = Math.round(m.bang * RATE) - at;
      if (shift >= 0) { const b = new Float32Array(a.length + shift); b.set(a, shift); a = b; } else a = a.slice(-shift);
    }
    const fi = Math.round(0.01 * RATE), fo = Math.round(0.25 * RATE);
    for (let i = 0; i < fi; i++) a[i] *= i / fi;
    for (let i = 0; i < fo; i++) a[a.length - 1 - i] *= i / fo;
  }
  run(["-y", "-f", "f32le", "-ar", String(RATE), "-ac", "1", "-i", "-", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "5", target], Buffer.from(a.buffer, a.byteOffset, a.byteLength));

  // read it back: sound only, right length, no click where a loop starts over
  const kinds = execFileSync("ffprobe", ["-v", "error", "-show_entries", "stream=codec_name", "-of", "csv=p=0", target]).toString().trim();
  const back = floats(run(["-i", target, "-f", "f32le", "-ac", "1", "-"])), what = name + " " + letter;
  if (kinds !== "vorbis") throw new Error(what + ": " + kinds);
  if (Math.abs(back.length - a.length) > (o.loop ? 64 : 1024)) throw new Error(what + ": " + back.length + " samples, not " + a.length);
  if (o.loop) {
    const ends = [...back.slice(-2205), ...back.slice(0, 2205)], steps = ends.slice(1).map((v, i) => Math.abs(v - ends[i]));
    const most = Math.max(...steps.filter((_, i) => i !== 2204));
    if (steps[2204] > 1.5 * most + 0.002) throw new Error(what + ": clicks where it starts over, " + steps[2204] + " against " + most);
  }
  console.log(`${what.padEnd(13)} ${(a.length / RATE).toFixed(2)} s, ${loudness(back).toFixed(1)} dB (wanted ${m.db}), peak ${back.reduce((p, v) => Math.max(p, Math.abs(v)), 0).toFixed(2)}${o.loop ? ", loops" : ""}`);
}

function remove() {
  for (const n of Object.keys(MOMENTS)) fs.rmSync(path.join(MEDIA, "sound", file(n)), { force: true });
  fs.rmSync(SCRIPT, { force: true });
}

if (process.argv.includes("--remove")) { remove(); console.log("Mimic sounds removed"); process.exit(0); }

if (process.argv.includes("--drafts")) {
  fs.mkdirSync(DRAFTS, { recursive: true });
  const list = JSON.parse(fs.readFileSync(LIST, "utf8"));
  list.groups = list.groups.filter((g) => !g.title.startsWith("The Mimic"));
  for (const [n, m] of Object.entries(MOMENTS)) {
    const only = (process.argv.find((a) => a.startsWith("--only=")) || "").slice(7);
    if (!only || only === n) for (const o of m.options) cut(n, m, o, path.join(DRAFTS, draft(n, o[0])));
    list.groups.push({ title: `The Mimic, ${n}: ${m.when} (keep one)`, pick: true, sounds: m.options.map((o) => ({
      id: optionId(n, o[0]), file: draft(n, o[0]), when: `Option ${o[0]}`, loop: !!o[5].loop, source: `"${o[2]}", ${(o[5].layers || [[o[1]]]).map((l) => "freesound.org/s/" + l[0]).join(", ")}, CC0` })) });
  }
  fs.writeFileSync(LIST, JSON.stringify(list, null, 2) + "\n");
  process.exit(0);
}

const marks = JSON.parse(fs.readFileSync(path.join(ROOT, "docs", "approvals.json"), "utf8"));
const picks = Object.entries(MOMENTS).map(([n, m]) => [n, m, m.options.filter((o) => (marks[optionId(n, o[0])] || {}).verdict === "keep")]);
// one still open may borrow another's sound meanwhile (until)
for (const p of picks) if (!p[2].length && p[1].until) { p[3] = p[1].until; p[2] = picks.find((q) => q[0] === p[3])[2]; console.log(p[0] + ": nothing kept yet, plays " + p[3] + " for now"); }
// a new one plays its first option until one is kept
for (const p of picks) if (!p[2].length && p[1].first) { p[2] = [p[1].options[0]]; console.log(p[0] + ": nothing kept yet, plays option " + p[2][0][0] + " for now"); }
const wrong = picks.filter((p) => p[2].length !== 1);
if (wrong.length) { console.error("Not one kept option for: " + wrong.map((p) => `${p[0]} (${p[2].length})`).join(", ")); process.exit(1); }
remove();
let script = "/* The Mimic's sounds, TEST CODE (RM-29), written by tools/make-mimic-probe-sounds.js, don't edit.\n   All from CC0 recordings on freesound.org. */\nmodule Base\n{\n";
for (const [n, m, [o], borrowed] of picks) {
  if (!borrowed) cut(n, m, o, path.join(MEDIA, "sound", file(n)));
  script += `    /* ${(o[5].layers || [[o[1]]]).map((l) => "freesound.org/s/" + l[0]).join(", ")} */\n    sound FMGTitDMimicProbe_${n}\n    {\n        category = World,\n${o[5].loop ? "        loop = true,\n" : ""}\n        clip\n        {\n` +
    `            file = media/sound/${file(borrowed || n)},\n            distanceMax = ${m.far},\n        }\n    }\n\n`;
}
fs.writeFileSync(SCRIPT, script.trimEnd() + "\n}\n");
