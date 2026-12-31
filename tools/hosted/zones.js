// RM-33: the judges of the zone scenes (lua/client/HostedZones.lua): Angel Spawn Zone, Mimic Spawn Zone, Mimic Haunt Zone, deleting an Angel, the map reset.
module.exports = (J) => {
const { f, none, samples, judge, unfinished, unfinishedParts, during, few } = J;
const DRAW = "ZDRAW", FIRST = "ZFIRST", MEET = "ZMEET", RESET = "ZRESET", R = "server";
const zones = (server, name, by) => server.filter((e) => e.ev === "zone" && e.name === name && (typeof by === "number" ? e.label === "start" && e.part === by : e.label === by)).pop();
const all = (z) => z ? z.full + z.waits : -1;
const spots = (z) => !z || z.spots === "-" ? [] : z.spots.split(";").filter(Boolean).map((s) => s.split(",").map(Number));
const look = (server, label) => server.find((e) => e.ev === "look" && e.label === label);
const show = (z) => z ? `${z.full} on the map, ${z.waits} waiting` : "no line";
const words = (e) => String(e.text || "").replace(/_/g, " ");
const GOD = { god: true };
const out = {};

out.HAZ5 = { parts: [DRAW, FIRST], joins: [R], judges: ["god"], verdict(client, server) {
  const stop = unfinishedParts(this, client, server, GOD); if (stop) return stop;
  const drawn = zones(server, "ground", "drawn"), z = zones(server, "ground", 2), l = look(server, "standing"), a = client.find((e) => e.ev === "arrived");
  if (!z || !drawn || !l || !a) return none("the zone or its gravestone is missing in the log");
  if (a.d >= 1.8) return none(`the player didn't get to it by walking (${f(a.d)} tiles away), whether the way is shut isn't known`);
  return judge([
    ["nothing before the restart, one after it", all(drawn) === 0 && all(z) === 1, `${all(drawn)}, then ${all(z)}`],
    ["on the ground, basement chance 0", a.z === 0, `floor ${a.z}`],
    ["the gravestone stands there, an Angel belongs to it", l.grave === "true" && l.listed === "true", `gravestone ${l.grave}, on the list ${l.listed}`],
    ["the player can walk up to it", true, `${f(a.d)} tiles from it`],
  ]);
} };

out.HAD3 = { parts: [DRAW, FIRST], joins: [R], judges: ["god"], verdict(client, server) {
  const stop = unfinishedParts(this, client, server, GOD); if (stop) return stop;
  const [a, b, c] = ["standing", "deleted", "returned"].map((n) => look(server, n)), s = client.find((e) => e.ev === "seen");
  if (!a || a.grave !== "true" || !b || !c || c.loaded !== "true" || !s || s.loaded !== "true") return none("no gravestone to delete, or its place wasn't loaded again");
  return judge([
    ["gone at once", b.grave === "false" && b.listed === "false", `gravestone ${b.grave}, on the list ${b.listed}`],
    ["still gone after leaving and coming back", c.grave === "false" && c.listed === "false", `gravestone ${c.grave}, on the list ${c.listed}`],
    ["nor in the player's game", s.stones === 0, `${s.stones} stones or statues there`],
  ], "The menu's command was sent, not clicked");
} };

out.HZS2 = { parts: [DRAW, FIRST, [], MEET], joins: [R, R, R], judges: ["god"], verdict(client, server) {
  const stop = unfinishedParts(this, client, server, GOD); if (stop) return stop;
  const z = [2, 3, 4].map((n) => zones(server, "mimics", n));
  if (z.some((x) => !x)) return none("a restart is missing in the log");
  const n = z.map(all), floors = z.flatMap(spots).map((s) => s[2]);
  return judge([
    ["one more at each restart, never more than 2", n.join() === "1,2,2", n.join(", then ")],
    ["all upstairs", floors.length > 0 && floors.every((x) => x >= 1), "floors " + floors.join(", ")],
  ]);
} };

out.HZS4 = { parts: [DRAW, FIRST, [], MEET], joins: [R, R, R], judges: ["god"], verdict(client, server) {
  const stop = unfinishedParts(this, client, server, GOD); if (stop) return stop;
  const cg = during(client, client, "godlook").slice(2), sg = during(client, server, "godlook").slice(2), c = during(client, client, "meet"), s = during(client, server, "meet", "runs"), r = during(client, client, "meet", "runs");
  if (few(4, cg, sg, c, s)) return none("too few readings to judge");
  if (!cg.every((x) => x.it >= 0 && x.it <= 7 && Math.abs(x.z - x.itz) < 0.3)) return none("the player didn't stand near it on its floor");
  const why = [...client, ...server].filter((e) => e.ev === "log" && /isn't noticed/.test(words(e))).map(words).pop();
  const seen = c.find((x) => x.stage === 1), far = Math.max(...r.map((x) => x.it)), last = r[r.length - 1];
  return judge([
    ["god mode on: nothing", [...cg, ...sg].every((x) => x.stage === -1), `${f(cg[0].it)} tiles away for ${f((cg[cg.length - 1].t - cg[0].t) / 1000)} s, stage none`],
    ["god mode off: stage 1", !!seen && seen.t - c[0].t <= 4000 && s.some((x) => x.stage === 1), seen ? `after ${f((seen.t - c[0].t) / 1000)} s` : "never" + (why ? ": " + why : "")],
    ["full panic", Math.max(...s.map((x) => x.panic)) >= 0.95, `at most ${f(Math.max(...s.map((x) => x.panic)))}`],
    ["it runs away", far >= 15 || last.it < 0, `up to ${f(far)} tiles away`],
  ], "What it looks and sounds like isn't judged");
} };

out.HAZ6 = { parts: [DRAW, FIRST, [], MEET, []], joins: [R, R, R, R], judges: ["god"], verdict(client, server) {
  const stop = unfinishedParts(this, client, server, GOD); if (stop) return stop;
  const n = [2, 3, 4].map((p) => all(zones(server, "graves", p))), last = all(zones(server, "graves", 5)), lifted = all(zones(server, "graves", "lifted")), carried = all(zones(server, "graves", "carried"));
  const up = server.find((e) => e.ev === "pickup"), down = server.find((e) => e.ev === "putdown"), m = look(server, "moved");
  if (!up || up.got !== "true" || !down || down.grave !== "true" || !m) return none("the gravestone couldn't be moved");
  return judge([
    ["one more at each restart, never more than 2", n.join() === "1,2,2", n.join(", then ")],
    ["picked up it no longer counts, nor once it stands outside", lifted === 1 && carried === 1, `${lifted}, then ${carried}`],
    ["outside it is an Angel's all the same", m.listed === "true", `on the list ${m.listed}`],
    ["the next restart brings a new one", last === 2, String(last)],
  ], "Moved with the game's own code for it, without a shovel");
} };

const SIX = { parts: [DRAW, FIRST, [], MEET, [], RESET], joins: [R, R, R, R, "map"], judges: ["god"] };
out.HZR1 = { ...SIX, verdict(client, server) {
  const stop = unfinishedParts(this, client, server, GOD); if (stop) return stop;
  const was = look(server, "moved"), b = look(server, "watchmoved"), a = look(server, "aftermoved"), g = zones(server, "graves", 6), before = zones(server, "graves", 5);
  if (!was || was.grave !== "true" || !a || !b || a.loaded !== "true" || !g || !before) return none("no moved gravestone, or its place wasn't loaded after the reset");
  const w = during(client, client, "watchmoved");
  if (few(20, w)) return none("too few readings to judge");
  return judge([
    ["the moved gravestone is gone, and its Angel", [a, b].every((x) => x.grave === "false" && x.listed === "false" && x.out === 0), `gravestone ${a.grave}, on the list ${a.listed}, Angels out near it ${a.out}`],
    // one that was only planned, not on the map yet, is no part of the map: it stays (max 2)
    ["none of the zone's old ones left, the restart adds one", g.full === 0 && g.waits === Math.min(2, before.waits + 1), `before it ${show(before)}; after it ${show(g)}`],
  ], "The map folder of the test server was taken away between two starts; the reset tool itself wasn't used");
} };

out.HAZ4 = { ...SIX, verdict(client, server) {
  const stop = unfinishedParts(this, client, server, GOD); if (stop) return stop;
  const s = during(client, server, "sees", "hunted"), up = during(client, server, "hunted");
  if (few(10, s, up)) return none("too few readings to judge");
  if (!s.some((x) => x.az < 0)) return none("the gravestone wasn't in a basement");
  if (!s.some((x) => x.a === "waking" || x.a === "out")) return none("it never woke: whether the player could see it in the dark basement isn't known");
  const o = up.find((x) => x.a === "out"), top = up.find((x) => x.a === "out" && x.az >= 0), near = Math.min(...up.filter((x) => x.a === "out" && x.az >= 0).map((x) => x.ad));
  return judge([
    ["seen, it wakes and leaves", !!o, o ? "out" : "never left its pedestal"],
    ["it comes up out of the basement", !!top, top ? `after ${f((top.t - up[0].t) / 1000)} s` : "never on the ground floor"],
    ["it goes for the player", !!top && near < 6, top ? `down to ${f(near)} tiles` : "-"],
  ]);
} };

out.HZH1 = { scene: "ZNIGHT", judges: ["god"], verdict(client, server) {
  const stop = unfinished(client, server, [], GOD); if (stop) return stop;
  const n = during(client, server, "nightlong"), said = client.find((e) => e.ev === "say");
  if (few(20, n)) return none("too few readings to judge");
  if (!n.every((x) => x.counts === "true")) return none("god mode was on at night");
  const knocks = client.filter((e) => e.ev === "nightknock").length;
  return judge([
    ["the text says why", !!said && /outside every Mimic Haunt Zone/i.test(words(said)), said ? words(said) : "no text"],
    ["nobody knocks from 22:00 to 04:00", knocks === 0, `${knocks} knocks in ${f(n[n.length - 1].hours - n[0].hours)} in-game hours`],
    ["no stage", n.every((x) => x.stage === -1), `stage ${n[n.length - 1].stage}`],
  ]);
} };
return out;
};
