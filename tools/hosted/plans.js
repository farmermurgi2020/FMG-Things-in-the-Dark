// Asks the Mimic's own route search about the buildings of the hosted tests (lua/shared/HostedPlans.lua), without the game: does it take the wall, the
// stairs, the window or the leaps a test is about? node tools/hosted/plans.js [-v]. The tiles' properties come from the game's own definitions.
const fs = require("fs"), os = require("os"), path = require("path"), { spawnSync } = require("child_process");
const GAME = process.env.PZ_DIR || "D:/SteamLibrary/steamapps/common/ProjectZomboid", JDK = process.env.JDK || path.join(os.homedir(), "tools", "jdk25");
const ROOT = path.resolve(__dirname, "../.."), LUA = path.join(ROOT, "FMGThingsInTheDark/42/media/lua");
const defs = {};
let file, wide, cur;
for (const l of fs.readFileSync(path.join(GAME, "media/tile_definitions/newtiledefinitions.tiles.txt"), "utf8").split(/\r?\n/)) {
  let m;
  if ((m = l.match(/^\s*file = (.*)/))) file = m[1].trim();
  else if ((m = l.match(/^\s*size = (\d+)/))) wide = +m[1];
  else if (/^\s*tile$/.test(l)) cur = {};
  else if ((m = l.match(/^\s*xy = (\d+),(\d+)/))) defs[file + "_" + (+m[1] + wide * m[2])] = cur;
  else if (cur && (m = l.match(/^\s*(\S+) = ?(.*)$/))) cur[m[1]] = m[2].trim();
}
const plans = fs.readFileSync(path.join(__dirname, "lua/shared/HostedPlans.lua"), "utf8");
const names = [...new Set([...plans.matchAll(/"([a-z_]+_\d\d_\d+)"/g)].map((m) => m[1]))];
const lost = names.filter((n) => !defs[n]);
if (lost.length) { console.log("BAD tiles the game doesn't have: " + lost.join(", ")); process.exit(1); }
const props = names.map((n) => `["${n}"] = { ${Object.entries(defs[n]).map(([k, v]) => `["${k}"] = "${v}"`).join(", ")} }`).join(",\n");
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "pz-hosted-plans-"));
process.on("exit", () => fs.rmSync(dir, { recursive: true, force: true }));
const main = path.join(dir, "plans.lua");
fs.writeFileSync(main, `VERBOSE = ${process.argv.includes("-v")}\nPROPS = {\n${props}\n}\n${plans}\n${fs.readFileSync(path.join(__dirname, "plans.lua"), "utf8")}`);
const r = spawnSync(path.join(JDK, "bin/java"), ["-cp", "projectzomboid.jar", path.join(ROOT, "tools/sim/Sim.java"), LUA, main, "plans"], { cwd: GAME, encoding: "utf8", maxBuffer: 1 << 26 });
console.log(((r.stdout || "") + (r.status ? (r.stderr || "").slice(0, 2000) : "")).trim());
process.exit(/PLANS OK/.test(r.stdout || "") ? 0 : 1);
