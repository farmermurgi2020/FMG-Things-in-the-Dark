// RM-33: the judge must pass the good log and refuse each spoiled one. Run by check.sh, log on stdin.
const { parse, modErrors } = require("./run.js"), tests = require("./tests.js");
const log = require("fs").readFileSync(0, "utf8");
const clone = () => [parse(log, "client"), parse(log, "server")];
let bad = 0;
function expect(name, want, change) {
  const [c, s] = clone();
  const [cc, ss] = change ? change(c, s) || [c, s] : [c, s];
  const v = tests.HMD5.verdict(cc, ss);
  if (v.status !== want) bad++;
  console.log(`${v.status === want ? "ok " : "BAD"} ${name}: ${v.status || "no result"}${name === "good log" || v.status !== want ? " | " + v.note : ""}`);
}
const each = (l, phase, fn) => l.forEach((e) => { if (e.ev === "sample" && e.phase === phase) fn(e); });
expect("good log", "pass");
expect("M.A.D. too far away", "fail", (c) => each(c, "far", (e) => { e.mad = 0.2; }));
expect("M.A.D. never starts", "fail", (c) => c.forEach((e) => { if ("mad" in e) e.mad = 0; }));
expect("panic drops on the player's game", "fail", (c) => { let n = 0; each(c, "near", (e) => { if (++n === 20) e.panic = 0.5; }); });
expect("panic drops on the server", "fail", (c, s) => { const t = c.filter((e) => e.phase === "near")[20].t; s.filter((e) => e.t >= t)[0].panic = 0.5; });
expect("panic never falls", "fail", (c) => each(c, "after", (e) => { e.panic = 1; }));
expect("M.A.D. never ends", "fail", (c) => each(c, "after", (e) => { e.mad = 0.4; }));
expect("god mode on", "", (c) => each(c, "near", (e) => { e.counts = "false"; }));
expect("test stopped early", "", (c, s) => [c.filter((e) => e.ev !== "done"), s]);
expect("server silent", "", (c) => [c, []]);
const e1 = modErrors("LOG [FMGThingsInTheDark] mimic probe: error: x\nother"), e2 = modErrors("ERROR Exception thrown\n a\n b vanilla.lua\n");
const e3 = modErrors("ERROR Exception thrown\n java.nio.file.NoSuchFileException: C:\\x\\FMGThingsInTheDark\\common\\media\\AnimSets at\n");
if (e1.length !== 1 || e2.length !== 0 || e3.length !== 0) { bad++; console.log("BAD error search"); } else console.log("ok  error search");
process.exit(bad ? 1 : 0);
