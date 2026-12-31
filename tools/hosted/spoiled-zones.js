// RM-33: the zone scenes' logs spoiled on purpose. Run by the pz-hosted-test skill's check.js, through spoiled.js.
module.exports = ({ expect, each, srvIn }) => {
const zone = (s, name, by, fn) => s.filter((e) => e.ev === "zone" && e.name === name && (e.label === by || (e.label === "start" && e.part === by))).forEach(fn);
const look = (s, n, fn) => fn(s.find((e) => e.ev === "look" && e.label === n));
expect("HAZ5", "underground", "fail", (c) => { c.find((e) => e.ev === "arrived").z = -1; });
expect("HAZ5", "there before the restart", "fail", (c, s) => zone(s, "ground", "drawn", (z) => { z.waits = 1; }));
expect("HAZ5", "not reached", "", (c) => { c.find((e) => e.ev === "arrived").d = 5; });
expect("HAD3", "it comes back", "fail", (c, s) => look(s, "returned", (l) => { l.listed = "true"; }));
expect("HAD3", "still in the player's game", "fail", (c) => { c.find((e) => e.ev === "seen").stones = 1; });
expect("HAD3", "place not loaded", "", (c, s) => look(s, "returned", (l) => { l.loaded = "false"; }));
expect("HZS2", "three of them", "fail", (c, s) => zone(s, "mimics", 4, (z) => { z.waits = 3; }));
expect("HZS2", "one on the ground", "fail", (c, s) => zone(s, "mimics", 3, (z) => { z.spots = z.spots.replace(/,1;/, ",0;"); }));
expect("HZS2", "a restart missing", "", (c, s) => [c, s.filter((e) => !(e.ev === "zone" && e.part === 3))]);
expect("HZS4", "it never notices", "fail", (c, s) => { for (const p of ["meet", "runs"]) { each(c, p, (e) => { e.stage = -1; }); srvIn(c, s, p, (e) => { e.stage = -1; }); } });
expect("HZS4", "god mode doesn't help", "fail", (c) => each(c, "godlook", (e) => { e.stage = 1; }));
expect("HZS4", "it stays", "fail", (c) => { for (const p of ["meet", "runs"]) each(c, p, (e) => { e.it = 3; }); });
expect("HZS4", "player on another floor", "", (c) => each(c, "godlook", (e) => { e.z = 0; }));
expect("HAZ6", "the moved one still counts", "fail", (c, s) => zone(s, "graves", "carried", (z) => { z.full = 2; }));
expect("HAZ6", "no new one", "fail", (c, s) => zone(s, "graves", 5, (z) => { z.waits = 0; }));
expect("HAZ6", "not picked up", "", (c, s) => { s.find((e) => e.ev === "pickup").got = "false"; });
expect("HZR1", "the Angel stays", "fail", (c, s) => look(s, "aftermoved", (l) => { l.listed = "true"; }));
expect("HZR1", "the zone keeps its old ones", "fail", (c, s) => zone(s, "graves", 6, (z) => { z.full = 1; }));
expect("HZR1", "no new one", "fail", (c, s) => zone(s, "graves", 6, (z) => { z.waits = 0; }));
expect("HZR1", "place not loaded", "", (c, s) => look(s, "aftermoved", (l) => { l.loaded = "false"; }));
expect("HAZ4", "stays in the basement", "fail", (c, s) => srvIn(c, s, "hunted", (e) => { e.az = -1; }));
expect("HAZ4", "never woke", "", (c, s) => { for (const p of ["sees", "hunted"]) srvIn(c, s, p, (e) => { e.a = "dormant"; }); });
expect("HZH1", "a knock", "fail", (c) => { const p = c.find((e) => e.ev === "phase" && e.name === "nightlong"); c.push({ ev: "nightknock", n: 1, t: p.t + 1000 }); });
expect("HZH1", "a stage", "fail", (c, s) => srvIn(c, s, "nightlong", (e) => { e.stage = 0; }));
};
