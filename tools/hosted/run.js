// RM-33: automated tests on a real local server with the normal Steam install of the game.
//   node tools/hosted/run.js HMD5 --check    prepares everything and checks memory and ports, starts nothing
//   node tools/hosted/run.js HHA12 HDO1      the real run, one or more tests on one server start: TAKES OVER THE PC for some minutes, ask the owner for a time first
//   --no-mark  don't write the result to the Workbench
// Everything is kept in its own folder (HOME below); the owner's Zomboid folder is only read (options.ini). Nothing in the game's folder
// is written. Stops only the two processes it started itself.
const fs = require("fs"), os = require("os"), path = require("path"), crypto = require("crypto"), dgram = require("dgram");
const { spawn, spawnSync, execFileSync } = require("child_process");

const ROOT = path.join(__dirname, "..", ".."), MOD = "FMGThingsInTheDark", HELPER = "FMGTitDHostedTest";
const GAME = process.env.PZ_DIR || "D:/SteamLibrary/steamapps/common/ProjectZomboid";
const HOME = path.join(os.homedir(), "ZomboidHostedTest"), MARKER = path.join(HOME, ".fmg-hosted-test");
const NAME = "fmghosted", USER = "hosttest", PORT = 16361, SECTION = "Hosted tests by Claude (RM-33)";
const NEED_GB = 6.5, LIMIT_MIN = 25;
const args = process.argv.slice(2), TESTS = args.filter((a) => !a.startsWith("--")), CHECK = args.includes("--check");
const tests = require("./tests.js");
// what the player's game plays: the scenes the named tests are in, each once
const SCENES = [...new Set(TESTS.filter((t) => tests[t]).map((t) => tests[t].scene || t))];
const OPTIONS = Object.assign({ DebugLog: true }, ...TESTS.map((t) => (tests[t] || {}).sandbox || {}));
const say = (m) => console.log(new Date().toTimeString().slice(0, 8) + "  " + m);
const gb = (b) => (b / 2 ** 30).toFixed(1);
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const write = (p, t) => { fs.mkdirSync(path.dirname(p), { recursive: true }); fs.writeFileSync(p, t); };

function stop(m) { console.error("STOPPED: " + m); process.exit(1); }
if (require.main === module && (!TESTS.length || TESTS.some((t) => !tests[t]))) stop("name a test: " + Object.keys(tests).join(", "));

// ---- before anything starts
function gameRunning() {
  const r = spawnSync("powershell", ["-NoProfile", "-Command",
    "Get-CimInstance Win32_Process | Where-Object { $_.Name -like 'ProjectZomboid*' -or ($_.Name -like 'java*' -and $_.CommandLine -match 'zombie\\.(network|gameStates)') } | ForEach-Object { $_.Name + ' ' + $_.ProcessId }"], { encoding: "utf8" });
  if (r.status !== 0) stop("couldn't check whether the game is running: " + r.stderr);
  return r.stdout.trim();
}
const portFree = (p) => new Promise((ok) => {
  const s = dgram.createSocket("udp4");
  s.once("error", () => ok(false));
  s.bind(p, () => s.close(() => ok(true)));
});

function prepare(pass) {
  if (fs.existsSync(HOME) && !fs.existsSync(MARKER)) stop(HOME + " exists but isn't this script's folder: nothing touched");
  write(MARKER, "Made by tools/hosted/run.js of FMG Things in the Dark. Safe to delete.\n");
  for (const d of ["Saves", "db", "Server", "mods", "Logs", "Lua", "console.txt", "server-console.txt"]) fs.rmSync(path.join(HOME, d), { recursive: true, force: true });
  fs.cpSync(path.join(ROOT, MOD), path.join(HOME, "mods", MOD), { recursive: true });        // frozen copy: other sessions can go on working
  fs.cpSync(path.join(__dirname, "mod", HELPER), path.join(HOME, "mods", HELPER), { recursive: true });
  write(runFile(), `FMGTitDHosted.RUN = { user = "${USER}", pass = "${pass}", tests = { ${SCENES.map((t) => `"${t}"`).join(", ")} } }\n`);
  write(path.join(HOME, "mods", "default.txt"), `VERSION = 1,\n\nmods\n{\n    mod = ${MOD},\n    mod = ${HELPER},\n}\n\nmaps\n{\n}\n`);
  // without these marks the game empties the mod list at the first start in a new folder (first trial, 2026-12-28)
  for (const v of ["41_51", "42_00"]) write(path.join(HOME, "mods", `reset-mods-${v}.txt`), "If this file does not exist, default.txt will be reset to empty (no mods active).");
  write(path.join(HOME, "Server", NAME + ".ini"), Object.entries({ PVP: true, PauseEmpty: true, Open: false, Public: false, UPnP: false, DefaultPort: PORT, UDPPort: PORT + 1,
    MaxPlayers: 4, SpawnPoint: "10770,10271,0", Mods: `${MOD};${HELPER}`, WorkshopItems: "", Map: "Muldraugh, KY", LoginQueueEnabled: false,
    BackupsOnStart: false, BackupsOnVersionChange: false, SleepAllowed: false }).map(([k, v]) => k + "=" + v).join("\r\n") + "\r\n");
  // no ordinary zombies: they would bring panic of their own. Not Zombies = 6 (None): the game then refuses a mod's zombies too, so no Mimic
  // (IsoWorld.getZombiesDisabled, second trial, 2026-12-28)
  write(path.join(HOME, "Server", NAME + "_SandboxVars.lua"), `SandboxVars = {\n    VERSION = 6,\n    Zombies = 5,\n    ZombieConfig = {\n        PopulationMultiplier = 0.0,\n        PopulationStartMultiplier = 0.0,\n        PopulationPeakMultiplier = 0.0,\n    },\n    SurvivorHouseChance = 1,\n    VehicleStoryChance = 1,\n    ZoneStoryChance = 1,\n    ${MOD} = {\n${Object.entries(OPTIONS).map(([k, v]) => `        ${k} = ${v},\n`).join("")}    },\n}\n`);
  let o = "";
  try { o = fs.readFileSync(path.join(os.homedir(), "Zomboid", "options.ini"), "utf8"); } catch { stop("can't read the game's options.ini"); }
  for (const [k, v] of Object.entries({ width: 1280, height: 720, fullScreen: false, borderless: false, uncappedFPS: false, frameRate: 30, musicVolume: 0, soundVolume: 0, ambientVolume: 0, jumpScareVolume: 0 })) {
    const re = new RegExp(`^${k}=.*$`, "m");
    o = re.test(o) ? o.replace(re, `${k}=${v}`) : o + `\n${k}=${v}`;
  }
  write(path.join(HOME, "options.ini"), o);
}
const runFile = () => path.join(HOME, "mods", HELPER, "42", "media", "lua", "client", "FMGTitDHostedAaRun.lua");

// ---- the two programs
const mine = {};           // name -> child process started here, nothing else is ever stopped
function start(name, heap, main, extra, gc) {
  const env = { ...process.env };
  for (const k of ["_JAVA_OPTIONS", "JAVA_TOOL_OPTIONS", "JDK_JAVA_OPTIONS"]) delete env[k];
  const out = fs.openSync(path.join(HOME, name + "-output.txt"), "w");
  const c = spawn(path.join(GAME, "jre64", "bin", "java.exe"), ["-Djava.awt.headless=true", "--enable-native-access=ALL-UNNAMED",
    "--add-exports=java.base/jdk.internal.misc=ALL-UNNAMED", "-XX:-CreateCoredumpOnCrash", "-XX:-OmitStackTraceInFastThrow", gc, "-Xmx" + heap,
    "-XX:ErrorFile=" + path.join(HOME, name + "-crash.log"), "-Dzomboid.steam=0", "-Dzomboid.znetlog=1", "-Djava.library.path=./", "-cp", "./;projectzomboid.jar", main,
    "-cachedir=" + HOME, "-nosteam", ...extra], { cwd: GAME, env, stdio: ["pipe", out, out] });
  c.on("error", (e) => { c.failed = e.message; });
  c.stdin.on("error", () => {});
  mine[name] = c;
  say(`${name} started (process ${c.pid}, memory limit ${heap})`);
  return c;
}
const alive = (c) => c && c.exitCode === null && c.signalCode === null && !c.failed;
const killAll = () => { for (const c of Object.values(mine)) if (alive(c)) c.kill(); };
if (require.main === module) process.on("exit", () => { killAll(); try { fs.rmSync(runFile(), { force: true }); } catch {} });
for (const s of ["SIGINT", "SIGTERM", "SIGBREAK", "SIGHUP"]) process.on(s, () => process.exit(1));

// ---- reading the logs
const FILES = { server: "server-console.txt", client: "console.txt" };
const text = (side) => { try { return fs.readFileSync(path.join(HOME, FILES[side]), "utf8"); } catch { return ""; } };
function parse(log, side) {
  const list = [];
  for (const m of log.matchAll(/\[FMGTitDHosted\] (\w+) (\w+)([^\r\n]*)/g)) {
    if (m[1] !== side) continue;
    const e = { ev: m[2] };
    for (const kv of m[3].matchAll(/(\w+)=(\S*)/g)) e[kv[1]] = /^-?\d+(\.\d+)?$/.test(kv[2]) ? Number(kv[2]) : kv[2].replace(/[.>]+$/, "");
    list.push(e);
  }
  return list;
}
// errors of the mod under test: its own "error:" lines, and Java or Lua errors whose lines right after name one of its files
function modErrors(log) {
  const lines = log.split(/\r?\n/), bad = [];
  lines.forEach((l, i) => {
    // the game writes these for every mod without such a folder
    if (/NoSuchFileException.*(AnimSets|actiongroups)/i.test(lines[i + 1] || "")) return;
    if (l.includes(`[${MOD}]`) && /error: /.test(l)) bad.push(l.trim());
    else if (/Exception thrown|attempted index|tried to call nil/.test(l) && lines.slice(i, i + 15).some((x) => x.includes(MOD))) bad.push(l.trim());
  });
  return bad;
}
// one test's own lines: the player's game names the test, the server's go by the clock (same PC)
function only(id, client, server) {
  id = tests[id].scene || id;
  const c = client.filter((e) => e.test === id), first = c.find((e) => e.ev === "phase"), end = c.find((e) => e.ev === "end");
  if (!first) return [c, []];
  const from = first.t, to = end ? end.t : Infinity;
  return [client.filter((e) => e.test === id || (e.test === undefined && e.t >= from && e.t <= to)), server.filter((e) => e.t >= from && e.t <= to)];
}
exports.only = only; exports.parse = parse; exports.modErrors = modErrors;

const peak = { server: 0, client: 0, free: Infinity };
function memory() {
  peak.free = Math.min(peak.free, os.freemem());
  const ids = Object.entries(mine).filter(([, c]) => alive(c));
  if (!ids.length) return;
  const r = spawnSync("powershell", ["-NoProfile", "-Command", `Get-Process -Id ${ids.map(([, c]) => c.pid).join(",")} -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Id) $($_.WorkingSet64)" }`], { encoding: "utf8" });
  for (const m of (r.stdout || "").matchAll(/(\d+) (\d+)/g)) for (const [n, c] of ids) if (c.pid === +m[1]) peak[n] = Math.max(peak[n], +m[2]);
}

const began = Date.now();
async function until(what, seconds, test, each) {
  const end = Date.now() + seconds * 1000;
  let told = Date.now();
  for (let n = 0; ; n++) {
    const v = test();
    if (v) return v;
    for (const [k, c] of Object.entries(mine)) if (!alive(c)) throw new Error(`the ${k} ended by itself while waiting for: ${what}${c.failed ? " (" + c.failed + ")" : ""}`);
    const refused = parse(text("client"), "client").find((e) => e.ev === "connectfailed" || (e.ev === "menu" && /refused/.test(e.did)));
    if (refused) throw new Error("the server refused the player: " + (refused.message || refused.did) + " " + (refused.detail || ""));
    if (Date.now() > end) throw new Error(`nothing after ${seconds} s: ${what}`);
    if (Date.now() - began > LIMIT_MIN * 60000) throw new Error(`over the ${LIMIT_MIN} minute limit while waiting for: ${what}`);
    if (n % 10 === 0) memory();
    if (Date.now() - told > 30000) { told = Date.now(); say(`still waiting: ${what} (${gb(os.freemem())} GB free)`); }
    if (each) await each(n);
    await wait(1000);
  }
}

function mark(id, v, info) {
  const file = path.join(ROOT, "docs", "test-results.json"), key = `${SECTION} :: ${id}`;
  let r = { tests: {}, sections: {} };
  if (fs.existsSync(file)) r = JSON.parse(fs.readFileSync(file, "utf8"));
  r.tests = r.tests || {};
  r.tests[key] = { ...r.tests[key], status: v.status, note: `Claude, hosted, ${info}: ${v.note}`, at: new Date().toISOString() };
  fs.writeFileSync(file, JSON.stringify(r, null, 2) + "\n");
}

async function main() {
  const busy = gameRunning();
  if (busy) (CHECK ? say : stop)("the game or a server is running already: " + busy.replace(/\s*\r?\n/g, ", "));
  for (const p of [PORT, PORT + 1]) if (!(await portFree(p))) stop(`port ${p} is in use`);
  const free = os.freemem() / 2 ** 30;
  say(`memory free: ${free.toFixed(1)} GB, needed: ${NEED_GB}`);
  if (free < NEED_GB && !CHECK) stop("not enough free memory: close Blender, Chrome or Discord and try again");
  if (!fs.readFileSync(path.join(ROOT, "docs", "TEST-PLAN.md"), "utf8").includes(`## ${SECTION}`)) stop(`docs/TEST-PLAN.md has no section "${SECTION}"`);
  const pass = crypto.randomBytes(12).toString("hex");
  prepare(pass);
  const version = /modversion=(\S+)/.exec(fs.readFileSync(path.join(HOME, "mods", MOD, "42", "mod.info"), "utf8"))[1];
  const dirty = execFileSync("git", ["status", "--porcelain", "--", MOD], { cwd: ROOT, encoding: "utf8" }).trim() !== "";
  say(`prepared ${HOME} with v${version}${dirty ? " (with changes not committed yet)" : ""}`);
  if (CHECK) return say(free < NEED_GB ? "check done: everything ready except free memory" : "check done: everything ready");

  let problem = null;
  try {
    const server = start("server", "1536m", "zombie.network.GameServer", ["-servername", NAME, "-adminusername", USER, "-adminpassword", pass], "-XX:+UseG1GC");
    await until("server ready", 240, () => text("server").includes("*** SERVER STARTED"));
    say("server is up");
    const client = start("client", "3072m", "zombie.gameStates.MainScreenState", ["+connect", `127.0.0.1:${PORT}`], "-XX:+UseShenandoahGC");
    const ev = (n) => parse(text("client"), "client").find((e) => e.ev === n);
    await until("login sent", 180, () => ev("menu"));
    say("login sent");
    let clicks = 0;
    await until("player in the world", 300, () => ev("joined"), async (n) => {
      if (n % 4 || !text("client").includes("game loading took")) return;
      const r = spawnSync("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", path.join(__dirname, "click.ps1"), "-ProcessId", String(client.pid), ...(++clicks > 10 ? ["-Real"] : [])], { encoding: "utf8" });
      say("click to start: " + (r.stdout || r.stderr).trim().split(/\r?\n/)[0]);
    });
    say("player in the world, test running");
    let over = 0;
    await until("end of the tests", 60 + 500 * SCENES.length, () => {
      const ends = parse(text("client"), "client").filter((e) => e.ev === "end");
      for (; over < ends.length; over++) say(`${ends[over].test}: ${ends[over].why.replace(/_/g, " ")}`);
      return ev("alldone");
    });
    say("tests over");
    server.stdin.write("quit\n");
    for (let i = 0; i < 25 && (alive(server) || alive(client)); i++) await wait(1000);
  } catch (e) { problem = e.message; }
  memory();
  killAll();
  await wait(1500);

  const dir = path.join(HOME, "runs", new Date().toISOString().slice(0, 19).replace(/[:T]/g, "-") + "_" + TESTS.join("_"));
  fs.mkdirSync(dir, { recursive: true });
  for (const n of [...Object.values(FILES), "server-output.txt", "client-output.txt"]) if (fs.existsSync(path.join(HOME, n))) fs.copyFileSync(path.join(HOME, n), path.join(dir, n));
  const logs = { client: text("client"), server: text("server") };
  const errors = [...modErrors(logs.client).map((e) => "player's game: " + e), ...modErrors(logs.server).map((e) => "server: " + e)];
  if (problem) say("STOPPED EARLY: " + problem);
  const all = { client: parse(logs.client, "client"), server: parse(logs.server, "server") };
  let good = 0;
  for (const id of TESTS) {
    let v = tests[id].verdict(...only(id, all.client, all.server));
    if (!v.status && problem) v.note += " (" + problem + ")";
    if (errors.length) v = { status: v.status && "fail", note: `${v.note}. ${errors.length} error(s) from the mod in this run, first: ${errors[0].slice(0, 200)}` };
    else if (v.status) v.note += ". No errors from the mod in either log";
    say(`RESULT ${id}: ${v.status || "no result"}: ${v.note}`);
    if (v.status === "pass") good++;
    if (v.status && !args.includes("--no-mark")) { mark(id, v, `v${version}${dirty ? " + uncommitted changes" : ""}`); say(id + " marked on the Workbench"); }
  }
  say(`memory at most: server ${gb(peak.server)} GB, game ${gb(peak.client)} GB; least free ${gb(peak.free)} GB. Took ${((Date.now() - began) / 60000).toFixed(1)} min. Logs: ${dir}`);
  process.exitCode = good === TESTS.length ? 0 : 1;
}
if (require.main === module) main().catch((e) => stop(e.stack));
