// Voice line samples for the body the Mimic took over (TEST CODE, RM-29), for the Workbench (Approvals > Sounds). Nothing goes in the mod yet.
//   1. in C:\AI\Chatterbox:  venv\Scripts\python say.py titd_samples.json    makes the raw takes (out/titd)
//   2. node tools/make-mimic-probe-voice.js                                  turns them into the samples below, in content/cuts/mimic
// Every sample is sound only, Ogg Vorbis, mono, and as loud as the Mimic's own laugh.
const fs = require("fs"), path = require("path"), { execFileSync } = require("child_process");
const ROOT = path.join(__dirname, ".."), RAW = process.env.CHATTERBOX || "C:/AI/Chatterbox/out/titd", OUT = path.join(ROOT, "content/cuts/mimic"), LIST = path.join(__dirname, "workbench/sounds.json");
const GROUP = "Voice lines of the taken body, ", RATE = 44100;
const raw = (n) => { const f = fs.readdirSync(RAW).filter((x) => new RegExp("^" + n + "_\\d+\\.wav$").test(x)).sort()[0]; if (!f) throw Error("no good take of " + n); return path.join(RAW, f); };
// pitch: 1 = as made. The length stays the same.
const pitch = (p) => `asetrate=${Math.round(RATE * p)},aresample=${RATE},atempo=${(1 / p).toFixed(4)}`;
const plain = (p) => `[0:a]aresample=${RATE},${pitch(p)}[o]`;
// something else speaks along: the same voice lower and a moment late, a third one lower still, a little cave behind it
const taken = (p) => `[0:a]aresample=${RATE},asplit=3[a][b][c];[a]${pitch(p)}[a1];[b]${pitch(p * 0.8)},adelay=35,volume=0.75[b1];[c]${pitch(p * 0.62)},adelay=70,lowpass=f=1800,volume=0.7[c1];[a1][b1][c1]amix=inputs=3:normalize=0:duration=longest,aecho=0.8:0.6:60|110:0.25|0.15[o]`;
const LINES = [
  ["coming", '"I\'m coming to get ya"', "runs at you"],
  ["doom", '"Here comes your doom"', "gets up, or reaches you"],
];
// Chatterbox has a man's voice in the full model (about 150-195 Hz when it is excited) and a woman's in Turbo (about 230 Hz). How far each take
// is lowered: a man near 125 Hz, the woman as she is, the laughing one down to a deep growl.
const DOWN = { coming_full: 0.68, doom_full: 0.84, coming_chuckle: 0.6, doom_laugh: 0.6 };
const KINDS = [["A", "full", plain, "a man"], ["B", "turbo", plain, "a woman"], ["C", "full", taken, "a man, something else speaking along"], ["D", "turbo", taken, "a woman, something else speaking along"],
  ["E", null, taken, "a woman, laughs first, something else speaking along", 1], ["F", null, taken, "E much deeper"]];
const own = { coming: "chuckle", doom: "laugh" };
fs.mkdirSync(OUT, { recursive: true });
const list = JSON.parse(fs.readFileSync(LIST, "utf8")); list.groups = list.groups.filter((g) => !g.title.startsWith(GROUP));
const groups = LINES.map(([id, text, when]) => ({ title: `${GROUP}${text}: ${when} (keep the kind of voice you like, one or more)`, sounds: KINDS.map(([l, src, fx, what, p]) => {
  const take = `${id}_${src || own[id]}`, file = `voice_${id}_${l.toLowerCase()}.ogg`, to = path.join(OUT, file);
  execFileSync("ffmpeg", ["-v", "error", "-y", "-i", raw(take), "-filter_complex", fx(p || DOWN[take] || 1) + ";[o]silenceremove=start_periods=1:start_threshold=-45dB,loudnorm=I=-16:TP=-1.5,aresample=" + RATE + "[f]", "-map", "[f]", "-ac", "1", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "5", to]);
  const [kind, secs] = execFileSync("ffprobe", ["-v", "error", "-show_entries", "stream=codec_name,duration", "-of", "csv=p=0", to]).toString().trim().split(",");
  if (kind !== "vorbis" || !(secs > 0.6 && secs < 9)) throw Error(file + ": " + kind + " " + secs);
  console.log(file, (+secs).toFixed(1) + " s");
  return { id: `voice-${id}-${l}`, file, when: `Option ${l}: ${what}`, source: "Chatterbox, its own built-in voice (MIT licence)" };
}) }));
list.groups.push(...groups);
fs.writeFileSync(LIST, JSON.stringify(list, null, 2) + "\n");
