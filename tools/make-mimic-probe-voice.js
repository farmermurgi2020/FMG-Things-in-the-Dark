// Voice line samples for the body the Mimic took over (TEST CODE, RM-29), for the Workbench (Approvals > Sounds). Nothing goes in the mod yet.
//   1. in C:\AI\Chatterbox:  venv\Scripts\python takes.py titd_lines2.json (man) and titd_woman.json (woman)    raw takes in out/titd, with a report of where the words end
//   2. node tools/make-mimic-probe-voice.js                                  turns the takes named below into the samples, in content/cuts/mimic
// Every sample is sound only, Ogg Vorbis, mono, and as loud as the Mimic's own laugh.
const fs = require("fs"), path = require("path"), { execFileSync } = require("child_process");
const ROOT = path.join(__dirname, ".."), BOX = process.env.CHATTERBOX || "C:/AI/Chatterbox", OUT = path.join(ROOT, "content/cuts/mimic"), LIST = path.join(__dirname, "workbench/sounds.json");
const LAUGHS = path.join(ROOT, "content/Sound FX/freesound"), GROUP = "Voice lines of the taken body, ", RATE = 44100;
const ends = {}; // where the words end in each take, in seconds
for (const [report, who] of [["titd_lines2_report.json", "_man_"], ["titd_woman_report.json", "_woman_"]])
  for (const r of JSON.parse(fs.readFileSync(path.join(BOX, report), "utf8"))) if (r.ok && r.file.includes(who)) ends[path.basename(r.file, ".wav")] = r.end;
// pitch: 1 = as made. The length stays the same.
const pitch = (p) => `asetrate=${Math.round(RATE * p)},aresample=${RATE},atempo=${(1 / p).toFixed(4)}`;
const plain = `[0:a]aresample=${RATE}[v]`;
// something else speaks along: the same voice lower and a moment late, a third one lower still, a little cave behind it. Quiet enough to keep the words clear.
const taken = `[0:a]aresample=${RATE},asplit=3[a][b][c];[b]${pitch(0.8)},adelay=30,volume=0.5[b1];[c]${pitch(0.62)},adelay=60,lowpass=f=1800,volume=0.45[c1];[a][b1][c1]amix=inputs=3:normalize=0:duration=longest,aecho=0.8:0.6:60|110:0.2|0.12[v]`;
// a recorded laugh joins in right after the words
const joined = (end, [, from, to, p]) => `${taken.replace(/\[v\]$/, "[v0]")};[1:a]atrim=${from}:${to},asetpts=PTS-STARTPTS,aresample=${RATE},${pitch(p)},loudnorm=I=-17:TP=-2,aresample=${RATE},afade=t=in:d=0.25,afade=t=out:st=${to - from - 0.7}:d=0.7,adelay=${Math.round((end + 0.15) * 1000)}[l];[v0]loudnorm=I=-16:TP=-2,aresample=${RATE}[v2];[v2][l]amix=inputs=2:normalize=0:duration=longest[v]`;
// line, words, how it ends, its takes, the recorded laugh [freesound id, from, to, pitch]
const LINES = [
  ["play", "Come out and play", "menacing laugh", { man: 1, woman: 3 }, [169826, 0.4, 5, 0.85]],
  ["smile", "Let's put a smile on that face again", "a different menacing laugh", { man: 3, woman: 2 }, [840341, 0.36, 3.8, 0.8]],
  ["more", "Why end it, let's play some more", "gasps and laughs", { man: 1, woman: 3 }, [789091, 0, 6, 0.85]],
];
const KINDS = [["A", "man", "plain", "a man"], ["B", "woman", "plain", "a woman"], ["C", "man", "taken", "the man, something else speaking along"], ["D", "woman", "taken", "the woman, something else speaking along"],
  ["E", "man", "joined", "C, and a deep recorded laugh joins in"], ["F", "woman", "joined", "D, and a deep recorded laugh joins in"]];
fs.mkdirSync(OUT, { recursive: true });
const list = JSON.parse(fs.readFileSync(LIST, "utf8")); list.groups = list.groups.filter((g) => !g.title.startsWith(GROUP));
const groups = LINES.map(([id, text, how, takes, laugh]) => ({ title: `${GROUP}"${text}", ${how} (keep the voices you like, one or more)`, sounds: KINDS.map(([l, who, fx, what]) => {
  const take = `${id}_${who}_${takes[who]}`, file = `voice_${id}_${l.toLowerCase()}.ogg`, to = path.join(OUT, file);
  if (!(ends[take] > 0)) throw Error("no good take " + take);
  const graph = fx === "plain" ? plain : fx === "taken" ? taken : joined(ends[take], laugh);
  execFileSync("ffmpeg", ["-v", "error", "-y", "-i", path.join(BOX, "out/titd", take + ".wav"), ...(fx === "joined" ? ["-i", path.join(LAUGHS, laugh[0] + ".mp3")] : []),
    "-filter_complex", `${graph};[v]silenceremove=start_periods=1:start_threshold=-45dB,areverse,silenceremove=start_periods=1:start_threshold=-45dB,areverse,loudnorm=I=-16:TP=-1.5,aresample=${RATE}[f]`,
    "-map", "[f]", "-ac", "1", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "5", to]);
  const [kind, secs] = execFileSync("ffprobe", ["-v", "error", "-show_entries", "stream=codec_name,duration", "-of", "csv=p=0", to]).toString().trim().split(",");
  if (kind !== "vorbis" || !(secs > 1.5 && secs < 12)) throw Error(file + ": " + kind + " " + secs);
  console.log(file, (+secs).toFixed(1) + " s");
  return { id: `voice-${id}-${l}`, file, when: `Option ${l}: ${what}`, source: "Chatterbox, its own built-in voices (MIT licence)" + (fx === "joined" ? `, laugh freesound.org/s/${laugh[0]}, CC0` : "") };
}) }));
list.groups.push(...groups);
fs.writeFileSync(LIST, JSON.stringify(list, null, 2) + "\n");
