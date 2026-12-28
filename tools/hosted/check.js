// RM-33: the judges must pass the good log and refuse each spoiled one. Run by check.sh, log on stdin.
const { parse, modErrors, only } = require("./run.js"), tests = require("./tests.js");
const log = require("fs").readFileSync(0, "utf8");
let bad = 0;
function expect(id, name, want, change) {
  const [c, s] = only(id, parse(log, "client"), parse(log, "server"));
  const [cc, ss] = (change && change(c, s)) || [c, s];
  const v = tests[id].verdict(cc, ss);
  if (v.status !== want) bad++;
  console.log(`${v.status === want ? "ok " : "BAD"} ${id} ${name}: ${v.status || "no result"}${name === "good log" || v.status !== want ? " | " + v.note : ""}`);
}
const each = (l, phase, fn) => l.forEach((e) => { if (e.ev === "sample" && e.phase === phase) fn(e); });
const at = (c, n) => c.find((e) => e.ev === "phase" && e.name === n).t;
const srvFrom = (c, s, n, fn) => s.forEach((e) => { if (e.ev === "sample" && e.t >= at(c, n)) fn(e); });
const blows = (c, s) => s.filter((e) => e.ev === "door" && e.t > at(c, "locked"));
for (const id of Object.keys(tests)) {
  expect(id, "good log", "pass");
  expect(id, "god mode on", "", (c) => { c.filter((e) => e.ev === "sample" && e.phase !== "ready")[5].counts = "false"; });
  expect(id, "stopped early", "", (c, s) => [c.filter((e) => e.ev !== "end"), s]);
  expect(id, "player hurt", "", (c, s) => { s.filter((e) => e.ev === "sample")[5].hp = 90; });
  expect(id, "server silent", "", (c) => [c, []]);
}
expect("HMD5", "M.A.D. too far away", "fail", (c) => each(c, "far", (e) => { e.mad = 0.2; }));
expect("HMD5", "M.A.D. never starts", "fail", (c) => c.forEach((e) => { if ("mad" in e) e.mad = 0; }));
expect("HMD5", "panic drops on the player's game", "fail", (c) => { let n = 0; each(c, "near", (e) => { if (++n === 20) e.panic = 0.5; }); });
expect("HMD5", "panic drops on the server", "fail", (c, s) => { const t = c.filter((e) => e.phase === "near")[20].t; s.filter((e) => e.t >= t)[0].panic = 0.5; });
expect("HMD5", "panic never falls", "fail", (c) => each(c, "after", (e) => { e.panic = 1; }));
expect("HMD5", "M.A.D. never ends", "fail", (c) => each(c, "after", (e) => { e.mad = 0.4; }));
expect("HHA12", "no panic", "fail", (c) => each(c, "after", (e) => { e.panic = 0; }));
expect("HHA12", "panic only on the player's game", "fail", (c, s) => srvFrom(c, s, "open", (e) => { e.panic = 0; }));
expect("HHA12", "panic comes late", "fail", (c) => { let n = 0; each(c, "after", (e) => { if (++n < 8) e.panic = 0; }); });
expect("HHA12", "panic rises again", "fail", (c) => { let n = 0; each(c, "after", (e) => { if (++n === 30) e.panic = 1; }); });
expect("HHA12", "panic stays full", "fail", (c) => each(c, "after", (e) => { e.panic = 1; }));
expect("HHA12", "no stage", "fail", (c) => each(c, "after", (e) => { e.stage = -1; }));
expect("HHA12", "a Mimic is there", "fail", (c, s) => srvFrom(c, s, "open", (e) => { e.out = 1; }));
expect("HDO1", "unlocked door damaged", "fail", (c, s) => { s.filter((e) => e.ev === "door" && e.t > at(c, "unlocked"))[0].hp = 375; });
expect("HDO1", "blows too fast", "fail", (c, s) => blows(c, s).forEach((e, i, l) => { e.t = l[0].t + i * 300; }));
expect("HDO1", "one blow is enough", "fail", (c, s) => { const l = blows(c, s); return [c, s.filter((e) => !l.includes(e) || e.gone === "true")]; });
expect("HDO1", "never gets in", "fail", (c) => { c.find((e) => e.ev === "end").why = "it_never_got_through_the_locked_door"; });
expect("HDO1", "door wasn't locked", "", (c, s) => { s.filter((e) => e.ev === "door" && e.t < at(c, "locked")).pop().locked = "false"; });
expect("HED2", "no icon", "fail", (c) => each(c, "kill1", (e) => { e.icon = "false"; }));
expect("HED2", "nothing for the one on the run", "fail", (c, s) => srvFrom(c, s, "kill2", (e) => { e.buff = "false"; }));
expect("HED2", "only thrown, not running", "", (c) => each(c, "flee", (e) => { e.d = Math.min(e.d, 12); }));
expect("HED2", "XP not doubled", "fail", (c) => each(c, "kill2", (e) => { e.mult = 0; }));
expect("HED2", "still there after the first kill", "fail", (c, s) => srvFrom(c, s, "stand2", (e) => { e.buff = "true"; }));
const e1 = modErrors("LOG [FMGThingsInTheDark] mimic probe: error: x\nother"), e2 = modErrors("ERROR Exception thrown\n a\n b vanilla.lua\n");
const e3 = modErrors("ERROR Exception thrown\n java.nio.file.NoSuchFileException: C:\\x\\FMGThingsInTheDark\\common\\media\\AnimSets at\n");
if (e1.length !== 1 || e2.length !== 0 || e3.length !== 0) { bad++; console.log("BAD error search"); } else console.log("ok  error search");
console.log(bad ? bad + " BAD" : "all ok");
process.exit(bad ? 1 : 0);
