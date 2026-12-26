// Cuts the Mimic's sounds (TEST CODE, RM-29) from the owner's file by their time marks (2026-12-26) and writes the sound script.
//   node tools/make-mimic-probe-sounds.js            writes common/media/sound/tid_mimicprobe_*.ogg and the script
//   node tools/make-mimic-probe-sounds.js --remove   takes them out again (before a Workshop upload)
// Source: "The smile entity sounds" by mazellmi, credited on the Workshop page. A loop's end is faded into its own beginning,
// so it goes round without a gap or click. Needs ffmpeg.
const fs = require("fs"), path = require("path"), os = require("os");
const { execFileSync } = require("child_process");
const ROOT = path.join(__dirname, "..");
const SRC = path.join(ROOT, "content", "Sound FX", "The smile entity sounds (Smile).mp3");
const MEDIA = path.join(ROOT, "FMGThingsInTheDark", "common", "media");
const SCRIPT = path.join(MEDIA, "scripts", "FMGThingsInTheDarkMimicProbe_sounds.txt");
const RATE = 44100;

// from, to: seconds in the source; loop: seconds of overlap; far: how many tiles it carries
const CUTS = {
  Idle: { from: 24, to: 34, loop: 1.4, far: 30 },
  Run: { from: 15, to: 20, loop: 0.5, far: 60 },
  Choke: { from: 40, to: 44, loop: 0.6, far: 40 },
  Lose: { from: 0.5, to: 12, loop: 0.8, far: 40 },       // the first half second is silence
  Laugh: { from: 0.5, to: 7, loop: 0.4, far: 60 },
  Leap: { from: 38, to: 40, far: 60 },
  Kicked: { from: 55.55, to: 60, far: 60 },              // its bang is at 55.86; this puts it on the kick, 0.3 s into the move
  KnockLaugh: { from: 7, to: 12, far: 25, volume: 0.6 },
  // everything else: parts of the idle sound
  Change: { from: 26, to: 28.4, far: 30 },
  ChangeBack: { from: 30.2, to: 32.8, far: 30 },
  Hurt: { from: 27.5, to: 28.4, far: 40 },
  Death: { from: 28.5, to: 32.5, far: 40 },
};

const file = (n) => "tid_mimicprobe_" + n.toLowerCase() + ".ogg";
if (process.argv.includes("--remove")) {
  for (const n of Object.keys(CUTS)) fs.rmSync(path.join(MEDIA, "sound", file(n)), { force: true });
  fs.rmSync(SCRIPT, { force: true });
  console.log("Mimic sounds removed");
  process.exit(0);
}

const run = (args, input) => execFileSync("ffmpeg", ["-v", "error", ...args], { input, maxBuffer: 1 << 28 });
const all = run(["-i", SRC, "-map", "0:a", "-ac", "1", "-ar", String(RATE), "-f", "f32le", "-"]);
const pcm = new Float32Array(all.buffer.slice(all.byteOffset, all.byteOffset + (all.length & ~3)));
const db = (a) => (10 * Math.log10(a.reduce((s, v) => s + v * v, 0) / a.length + 1e-12)).toFixed(1);

let script = "/* The Mimic's sounds, TEST CODE (RM-29), written by tools/make-mimic-probe-sounds.js, don't edit.\n" +
  "   All cut from \"The smile entity sounds\" by mazellmi. */\nmodule Base\n{\n";
for (const [name, c] of Object.entries(CUTS)) {
  const a = pcm.slice(Math.round(c.from * RATE), Math.round(c.to * RATE));
  let out;
  if (c.loop) {
    const x = Math.round(c.loop * RATE), n = a.length - x;
    out = a.slice(0, n);
    for (let i = 0; i < x; i++) { const t = (i / x) * Math.PI / 2; out[i] = a[i] * Math.sin(t) + a[n + i] * Math.cos(t); }
  } else {
    out = a;
    const fi = 0.01 * RATE, fo = 0.25 * RATE;
    for (let i = 0; i < fi; i++) out[i] *= i / fi;
    for (let i = 0; i < fo; i++) out[out.length - 1 - i] *= i / fo;
  }
  for (let i = 0; i < out.length; i++) out[i] = Math.max(-1, Math.min(1, out[i] * 0.95));
  const to = path.join(MEDIA, "sound", file(name));
  run(["-y", "-f", "f32le", "-ar", String(RATE), "-ac", "1", "-i", "-", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "5", to], Buffer.from(out.buffer));

  // read it back: sound only, right length, no click where a loop starts over
  const kinds = execFileSync("ffprobe", ["-v", "error", "-show_entries", "stream=codec_name", "-of", "csv=p=0", to]).toString().trim();
  const b = run(["-i", to, "-f", "f32le", "-ac", "1", "-"]);
  const back = new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + (b.length & ~3)));
  if (kinds !== "vorbis") throw new Error(name + ": " + kinds);
  if (Math.abs(back.length - out.length) > (c.loop ? 64 : 1024)) throw new Error(name + ": " + back.length + " samples, not " + out.length);
  let seam = "";
  if (c.loop) {
    const ends = [...back.slice(-2205), ...back.slice(0, 2205)], steps = ends.slice(1).map((v, i) => Math.abs(v - ends[i]));
    const at = steps[2204], most = Math.max(...steps.filter((_, i) => i !== 2204));
    if (at > 1.5 * most) throw new Error(name + ": clicks where it starts over, " + at + " against " + most);
    seam = `, loop: ${db(back.slice(-RATE / 4))} dB into ${db(back.slice(0, RATE / 4))} dB`;
  }
  console.log(`${name.padEnd(11)} ${(out.length / RATE).toFixed(2)} s, ${db(back)} dB${seam}`);
  script += `    sound FMGTitDMimicProbe_${name}\n    {\n        category = World,\n${c.loop ? "        loop = true,\n" : ""}\n        clip\n        {\n` +
    `            file = media/sound/${file(name)},\n            distanceMax = ${c.far},\n${c.volume ? `            volume = ${c.volume},\n` : ""}        }\n    }\n\n`;
}
fs.writeFileSync(SCRIPT, script.trimEnd() + "\n}\n");
