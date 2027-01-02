// For shade.sh in its PLAIN mode: where the shining pieces of the Mimic's face are in each pose, in the model. Usage: node glow.js <poses.json> <out.txt>
const fs = require("fs"), d = JSON.parse(fs.readFileSync(process.argv[2])), rig = require("../mimic_rig.js");
const lua = fs.readFileSync(__dirname + "/../../FMGThingsInTheDark/42/media/lua/client/FMGThingsInTheDarkMimicProbeFace.lua", "utf8"), rows = [];
const bone = n => d.bones.findIndex(b => b.ids.length && b.name === n);
for (const m of lua.matchAll(/^ {4}\{ "(\w+)", (true|false), (.*)\},$/gm)) {
  const n = m[3].match(/-?[\d.]+(?:e-?\d+)?/g).map(Number), q = [0, 1, 2, 3].map(i => n.slice(i * 3, i * 3 + 3)), w = n.slice(12, 15);
  q.push(q[0].map((x, i) => (x + q[2][i]) / 2 + w[i] * .1));
  d.poses.forEach((p, k) => rows.push([k, m[1], ...q.flatMap(c => rig.at(c, p.pal[bone(m[2] === "true" ? "Bip01_BackPack" : "Bip01_Head")]))].join(" ")));
}
fs.writeFileSync(process.argv[3], rows.join("\n") + "\n");
