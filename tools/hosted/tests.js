// RM-33: decides pass or fail from what both logs really showed. verdict(client, server) gets the log lines of each side from that test only
// ({ ev, t, ...values }) and returns { status: "pass" | "fail" | "", note }. "" = the test didn't get far enough to say.
const f = (n) => n.toFixed(2);
const range = (a, k) => `${f(Math.min(...a.map((s) => s[k])))} to ${f(Math.max(...a.map((s) => s[k])))}`;
const none = (note) => ({ status: "", note });
const samples = (l) => l.filter((e) => e.ev === "sample");
const judge = (checks, extra) => ({ status: checks.every((c) => c[1]) ? "pass" : "fail",
  note: checks.map((c) => `${c[1] ? "ok" : "NOT OK"}: ${c[0]} (${c[2]})`).join("; ") + (extra ? ". " + extra : "") });
// what every test needs before it can be judged; failOn = ends that are the mod's fault, not the test's
// ok.hurt / ok.god = the test itself judges the player's health / switches god mode on
function unfinished(client, server, failOn = [], ok = {}) {
  const end = client.find((e) => e.ev === "end"), why = end && end.why.replace(/_/g, " ");
  const broke = server.find((e) => e.ev === "error");
  if (broke) return none("error in the test's server part: " + broke.text);
  if (!ok.god && samples(client).some((s) => s.phase !== "ready" && s.counts !== "true")) return none("god mode, invisible or ghost mode was on");
  if (!end) return none("not finished: no end in the log");
  if (why !== "all phases ran") return failOn.includes(why) ? { status: "fail", note: "NOT OK: " + why } : none("not finished: " + why);
  if (!ok.hurt && samples(server).some((s) => s.hp < 99)) return none("something hurt the test player");
  if (samples(server).length < 10) return none("too few server readings to judge");
  return null;
}
const phaseAt = (client, n) => (client.find((e) => e.ev === "phase" && e.name === n) || {}).t;

exports.HMD5 = {
  verdict(client, server) {
    const stop = unfinished(client, server);
    if (stop) return stop;
    const all = samples(client), srv = samples(server), ph = (n) => all.filter((s) => s.phase === n);
    const far = ph("far"), near = ph("near"), after = ph("after");
    if (far.length < 6 || near.length < 25 || after.length < 40) return none("too few readings to judge");
    const run = all.filter((s) => ["far", "walk", "near", "after"].includes(s.phase));
    const on = run.find((s) => s.mad > 0);
    const gone = after[0].t, off = after.find((s) => s.mad === 0);
    // from 2 s after M.A.D. starts to the moment the Mimic is removed
    const held = on ? run.filter((s) => s.t >= on.t + 2000 && s.t < gone) : [];
    const heldS = on ? srv.filter((s) => s.t >= on.t + 2000 && s.t < gone) : [];
    if (on && heldS.length < 25) return none("too few server readings to judge");
    const last = after[after.length - 1], lastS = srv.filter((s) => s.t <= last.t).pop();
    return judge([
      ["no M.A.D. beyond 10 tiles", far.every((s) => s.d > 10 && s.mad === 0), `${range(far, "d")} tiles away, strength ${range(far, "mad")}`],
      ["M.A.D. starts at 10 tiles", !!on && on.d > 8.5 && on.d <= 10.2, on ? `first seen at ${f(on.d)} tiles` : "never started"],
      ["panic full while it lasts", held.length > 0 && [...held, ...heldS].every((s) => s.panic >= 0.95),
        held.length ? `player's game ${range(held, "panic")}, server ${range(heldS, "panic")}, ${held.length} + ${heldS.length} readings` : "no readings"],
      ["M.A.D. ends once it is gone", !!off && off.t - gone <= 6000 && last.mad === 0, off ? `after ${f((off.t - gone) / 1000)} s` : "never ended"],
      ["panic falls after it", last.panic < 0.9 && lastS.panic < 0.9, `after ${f((last.t - gone) / 1000)} s: player's game ${f(last.panic)}, server ${f(lastS.panic)}`],
    ], `Panic before it: ${range(far, "panic")}`);
  },
};

exports.HHA12 = {
  verdict(client, server) {
    const stop = unfinished(client, server);
    if (stop) return stop;
    const end = phaseAt(client, "shut");        // the last phase only shuts the door again
    const all = samples(client).filter((s) => s.t < end), srv = samples(server).filter((s) => s.t < end);
    const door = server.find((e) => e.ev === "door" && e.open === "true" && e.t >= phaseAt(client, "open") - 500);
    if (!door) return none("the server never saw the door open");
    const before = all.filter((s) => s.phase === "listen"), beforeS = srv.filter((s) => s.t >= phaseAt(client, "listen") && s.t < phaseAt(client, "open"));
    const after = all.filter((s) => s.t >= door.t), afterS = srv.filter((s) => s.t >= door.t);
    if (before.length < 6 || beforeS.length < 6 || after.length < 50 || afterS.length < 50) return none("too few readings to judge");
    const full = after.find((s) => s.panic >= 0.95), fullS = afterS.find((s) => s.panic >= 0.95);
    const falls = (l, from) => { const x = l.filter((s) => from && s.t >= from.t + 1500); return x.length > 0 && x.every((s, i) => i === 0 || s.panic <= x[i - 1].panic + 0.01) && x[x.length - 1].panic < 0.9; };
    const last = after[after.length - 1], lastS = afterS[afterS.length - 1];
    const v = all.filter((s) => ["listen", "open", "after"].includes(s.phase));
    return judge([
      ["it knocks and nothing happens before the door opens", client.some((e) => e.ev === "knock") && [...before, ...beforeS].every((s) => s.panic < 0.1), `panic ${range([...before, ...beforeS], "panic")}`],
      ["full panic at once", !!full && !!fullS && full.t - door.t <= 2000 && fullS.t - door.t <= 2000,
        full && fullS ? `player's game after ${f((full.t - door.t) / 1000)} s, server after ${f((fullS.t - door.t) / 1000)} s` : "never full"],
      ["it only falls from then on", falls(after, full) && falls(afterS, fullS), `after ${f((last.t - door.t) / 1000)} s: player's game ${f(last.panic)}, server ${f(lastS.panic)}`],
      ["stage 0", last.stage === 0, `stage ${last.stage}`],
      ["no Mimic and no M.A.D.", v.every((s) => s.d === -1 && s.mad === 0) && afterS.every((s) => s.out === 0), "none seen on either side"],
    ]);
  },
};

exports.HDO1 = {
  verdict(client, server) {
    const stop = unfinished(client, server, ["it never opened the unlocked door", "it never got through the locked door"]);
    if (stop) return stop;
    const doors = server.filter((e) => e.ev === "door"), at = (n) => phaseAt(client, n);
    const between = (a, b) => doors.filter((e) => e.t >= at(a) && e.t < at(b) + 1000);
    const start = (n) => doors.filter((e) => e.t < at(n)).pop();
    const u0 = start("unlocked"), l0 = start("locked");
    if (!u0 || !l0) return none("the server didn't see the door");
    if (l0.locked !== "true" || l0.open === "true") return none("the player couldn't lock the door");
    if (u0.locked === "true") return none("the door was locked to begin with, so no unlocked try");
    const u = between("unlocked", "opened"), opened = u.find((e) => e.open === "true");
    // every fall of its health is a blow, and so is the moment it is gone
    const blows = [];
    let hp = l0.hp;
    for (const e of between("locked", "broken")) if (e.hp < hp || e.gone === "true") {
      if (e.gone === "true" && hp <= 0) continue;
      blows.push({ t: e.t, off: hp - Math.max(0, e.hp), last: e.gone === "true" || e.hp <= 0 });
      hp = e.hp;
    }
    const need = Math.ceil(l0.hp / 125), gaps = blows.slice(1).map((b, i) => (b.t - blows[i].t) / 1000);
    const gone = blows.length > 0 && blows[blows.length - 1].last;
    return judge([
      ["unlocked: it just opens it", !!opened && u.every((e) => e.hp === u0.hp), opened ? `after ${f((opened.t - at("unlocked")) / 1000)} s, no damage` : "never opened"],
      ["locked: one blow a second", gaps.length > 0 && gaps.every((g) => g >= 0.7 && g <= 1.5) && blows.every((b) => b.off === 125 || b.last), `${blows.length} blows, ${gaps.map(f).join(" / ")} s apart, damage ${blows.map((b) => b.off).join(" / ")}`],
      ["it breaks when its health is used up", gone && blows.length === need,
        `a door with ${l0.hp} health, ${need} blows needed` + (gone ? `, broken ${f((blows[blows.length - 1].t - blows[0].t) / 1000)} s after the first` : ", not broken")],
    ], "Only this kind of door was tried");
  },
};

exports.HED2 = {
  verdict(client, server) {
    const stop = unfinished(client, server);
    if (stop) return stop;
    const all = samples(client), srv = samples(server);
    const kill = (n, before, what) => {
      const t = phaseAt(client, n), c = all.filter((s) => s.phase === n), s = srv.filter((e) => e.t >= t && e.t <= t + 8000);
      const b = all.filter((x) => x.phase === before), bs = srv.filter((e) => e.t >= phaseAt(client, before) && e.t < t);
      const clean = b.length > 0 && bs.length > 0 && b.every((x) => x.xp === "false" && x.icon === "false") && bs.every((x) => x.buff === "false");
      const l = c[c.length - 1], ls = s[s.length - 1], ok = l && ls && l.xp === "true" && l.icon === "true" && ls.buff === "true";
      return [
        [`${what}: not there before it`, clean, clean ? "no icon, no effect" : "it was there already, or no readings"],
        [`${what}: Fought off Death`, !!ok, l && ls ? `icon ${l.icon === "true" ? "on" : "off"}, server ${ls.buff === "true" ? "on" : "off"}` : "no readings"],
        [`${what}: double XP`, !!l && !!ls && l.mult === 2 && ls.mult === 2, l && ls ? `Carpentry multiplier: player's game ${l.mult}, server ${ls.mult}` : "no readings"],
        [`${what}: the Mimic is gone`, !!l && !!ls && l.d === -1 && ls.out === 0, l && ls ? `${ls.out} left` : "no readings"],
      ];
    };
    const fl = all.filter((s) => s.phase === "flee" && s.d >= 0);
    const far = Math.max(-1, ...fl.map((s) => s.d)), stood = all.filter((s) => s.phase === "stand2").pop();
    if (!stood || far < stood.d + 7) return none("it wasn't seen running: a kick alone throws it 5 tiles");
    return judge([...kill("kill1", "stand", "killed as a copy"), ...kill("kill2", "stand2", "killed on the run")],
      `It had run from ${fl.length ? range(fl, "d") : "?"} tiles away. Killed by the test menu's command, not by shots`);
  },
};

// ---- several tests in one scene (scene = its name in the test mod)
const during = (client, list, ...names) => {          // the readings of one side while the player's game was in these phases
  const marks = client.filter((e) => e.ev === "phase");
  return list.filter((s) => { const p = marks.filter((m) => m.t <= s.t).pop(); return s.ev === "sample" && p && names.includes(p.name); });
};
const both = (client, server, ...n) => [during(client, client, ...n), during(client, server, ...n)];
const few = (n, ...lists) => lists.some((l) => l.length < n);
const lastFor = (l, ms) => l.filter((s) => s.t >= l[l.length - 1].t - ms);
const secs = (a, b) => f((b - a) / 1000) + " s";
const least = (l, k) => Math.min(...l.map((s) => s[k]));

exports.HZO1 = {
  scene: "CROWD",
  verdict(client, server) {
    const stop = unfinished(client, server, [], { hurt: true });
    if (stop) return stop;
    const [c, s] = both(client, server, "wait"), [c0, s0] = both(client, server, "zombies", "leave");
    if (few(20, c, s) || few(5, c0, s0)) return none("too few readings to judge");
    const close = Math.max(...c0.map((x) => x.zclose));
    if (close < 3) return none(`only ${close} zombies were within 10 tiles to begin with`);
    if (Math.min(least(c, "zn"), least(s, "zn")) < 5) return none("fewer than 5 zombies were left to judge");
    if (![...c].every((x) => x.d >= 0 && x.d < 20)) return none("the Mimic wasn't there all the time");
    const hp = least([...s0, ...s], "hp");
    return judge([
      ["zombies within 10 tiles walk away", [...c, ...s].every((x) => x.zd >= 9), `${close} within 10 tiles at first, then for ${secs(c[0].t, c[c.length - 1].t)} the nearest was ${range(c, "zd")} tiles off in the player's game, ${range(s, "zd")} on the server`],
      ["they keep away from the Mimic too", [...c, ...s].every((x) => x.zdm >= 9), `${range(c, "zdm")} and ${range(s, "zdm")} tiles`],
      ["none attacks", hp >= 99, `least health ${f(hp)}`],
    ], `${least(c, "zn")} zombies`);
  },
};

exports.HSB1 = {
  scene: "CROWD",
  verdict(client, server) {
    const stop = unfinished(client, server, [], { hurt: true });
    if (stop) return stop;
    const [c, s] = both(client, server, "free"), [c2, s2] = both(client, server, "wait2"), [w] = both(client, server, "wait");
    if (few(1, c, s) || few(8, c2, s2) || few(8, w)) return none("too few readings to judge");
    if (Math.min(least(c2, "zn"), least(s2, "zn")) < 5) return none("fewer than 5 zombies were left to judge");
    if (!server.some((x) => x.ev === "sample" && x.away === "false")) return none("the switch never reached the server");
    const near = Math.min(least(c, "zd"), least(during(client, client, "again"), "zd")), t = phaseAt(client, "again") - phaseAt(client, "free");
    return judge([
      ["switched off: they come for the player", near <= 5, `from ${f(least(w, "zd"))} to ${f(near)} tiles in ${f(t / 1000)} s`],
      ["switched on again: they leave", [...c2, ...s2].every((x) => x.zd >= 9 && x.away !== "false"), `18 to 24 s later the nearest was ${range(c2, "zd")} tiles off in the player's game, ${range(s2, "zd")} on the server`],
    ]);
  },
};

exports.HSB2 = {
  scene: "CROWD",
  verdict(client, server) {
    const stop = unfinished(client, server, [], { hurt: true });
    if (stop) return stop;
    const [c0, s0] = both(client, server, "still"), [c, s] = both(client, server, "off"), [c1, s1] = both(client, server, "refused", "on");
    if (few(1, c0, s0) || few(6, c, s, c1, s1)) return none("too few readings to judge");
    if (c0[c0.length - 1].d < 0 || s0[s0.length - 1].out !== 1) return none("there was no Mimic when the switch was turned");
    const t = phaseAt(client, "off"), g = c.find((x) => x.d < 0), gs = s.find((x) => x.out === 0);
    const back = client.find((x) => x.ev === "phase" && x.name === "back"), end = client.find((x) => x.ev === "phase" && x.name === "zombies");
    if (!end) return none("the scene stopped before the last step");
    const came = end.t - back.t < 9500;
    return judge([
      ["switched off: it is gone", !!g && !!gs && g.t - t <= 2600 && gs.t - t <= 2600, g && gs ? `within ${secs(t, g.t)} in the player's game, ${secs(t, gs.t)} on the server (read twice a second)` : "still there"],
      ["no new one can be made", c1.every((x) => x.d < 0) && s1.every((x) => x.out === 0), `asked for one, none in ${secs(c1[0].t, c1[c1.length - 1].t)}`],
      ["switched on: it works again", came, came ? `there after ${secs(back.t, end.t)}` : "none came"],
    ]);
  },
};

const NIGHTS = { MimicStartDay: 1, MimicNightChance: 100 };
const GOD = { god: true };
exports.HHA3 = {
  scene: "NIGHTS", sandbox: NIGHTS,
  verdict(client, server) {
    const stop = unfinished(client, server, [], GOD);
    if (stop) return stop;
    const [c0, s0] = both(client, server, "listen"), [c, s] = both(client, server, "look", "strike", "strike2"), [cg, sg] = both(client, server, "gone");
    const door = server.find((e) => e.ev === "door" && e.open === "true" && e.t >= phaseAt(client, "open") - 500);
    if (!door || few(4, c0, s0) || few(10, c, s) || few(3, cg, sg)) return none("too few readings to judge");
    // where it is: the player's game moves it, the server hears of it late
    const stood = c.find((x) => x.d >= 0), run = c.find((x) => x.d > (stood ? stood.d : 0) + 1.5), far = Math.max(...c.map((x) => x.d));
    const lastSeen = c.filter((x) => x.d >= 0).pop(), late = [...cg, ...sg];
    const stay = run ? run.t - door.t : 0;
    return judge([
      ["it waits behind the shut door", s0.every((x) => x.out === 1 && x.stage === 0) && [...c0, ...s0].every((x) => x.panic < 0.1), `one there, stage 0, panic ${range([...c0, ...s0], "panic")}`],
      ["the door is opened: it stays for its laugh, then runs", !!run && stay >= 4500 && stay <= 11000, run ? `off after ${f(stay / 1000)} s (0.9 s stare + 4.3 s laugh)` : "it never ran"],
      ["gone only once it is far away", !!lastSeen && far >= 26 && late.every((x) => (x.out === undefined || x.out === 0)), `last read ${f(far)} tiles away, ${lastSeen ? secs(door.t, lastSeen.t) : "?"} after the door`],
      ["stage 1", late.every((x) => x.stage === 1), `stage ${late.map((x) => x.stage).pop()} on both sides`],
      ["full panic and stress", [c, s].every((l) => Math.max(...l.map((x) => x.panic)) >= 0.95 && Math.max(...l.map((x) => x.stress)) >= 0.95), `at most: panic ${f(Math.max(...c.map((x) => x.panic)))} and ${f(Math.max(...s.map((x) => x.panic)))}, stress ${f(Math.max(...c.map((x) => x.stress)))} and ${f(Math.max(...s.map((x) => x.stress)))}`],
      ["no Fought off Death", late.every((x) => x.xp !== "true" && x.buff !== "true"), "none"],
    ], "The laugh is only timed, not heard");
  },
};

exports.HHA11 = {
  scene: "NIGHTS", sandbox: NIGHTS,
  verdict(client, server) {
    const stop = unfinished(client, server, [], GOD);
    if (stop) return stop;
    const hits = server.filter((e) => e.ev === "strike");
    if (hits.length < 2 || hits.some((h) => h.there !== "true")) return none("the blows didn't reach it while it was there");
    const after = during(client, client, "strike2"), gone = during(client, server, "gone");
    if (after.length < 2 || gone.length < 3) return none("too few readings to judge");
    return judge([
      ["a blow does nothing", hits.every((h) => h.lost === 0 && h.hplost === 0 && h.dead === "false"), `${hits.length} blows: one while it laughed, one while it ran; health lost ${hits.map((h) => f(h.lost)).join(" / ")}, own count ${hits.map((h) => f(h.hplost)).join(" / ")}`],
      ["it runs all the same", Math.max(...after.map((x) => x.d)) >= 26, `up to ${f(Math.max(...after.map((x) => x.d)))} tiles away`],
      ["no reward", gone.every((x) => x.buff === "false"), "no Fought off Death"],
    ], "Blows with a bat given on the server through the game's own damage code; no real shot was fired");
  },
};

exports.HHA7 = {
  scene: "NIGHTS", sandbox: NIGHTS,
  verdict(client, server) {
    const stop = unfinished(client, server, [], GOD);
    if (stop) return stop;
    const s = samples(server), one = s.find((x) => x.stage === 1), zero = one && s.find((x) => x.t > one.t && x.stage !== 1), none2 = zero && s.find((x) => x.t > zero.t && x.stage === -1);
    if (!one) return none("stage 1 never came, so there was nothing to wait out");
    const quick = during(client, s, "days"), took = zero ? zero.hours - one.hours : 0;
    if (few(20, quick)) return none("too few readings to judge");
    const pace = (quick[quick.length - 1].hours - quick[0].hours) / ((quick[quick.length - 1].t - quick[0].t) / 3600000);
    const slow = during(client, s, "slow");
    if (pace < 500) return none("the clock never ran fast: " + f(pace) + " in-game hours an hour");
    const c = during(client, client, "inside");
    return judge([
      ["stage 1 falls to 0 after 2 in-game days", !!zero && zero.stage === 0 && took >= 47.5 && took <= 50, zero ? `after ${f(took)} in-game hours, the clock really ran (${secs(one.t, zero.t)})` : "it never fell"],
      ["stage 0 ends after 2 more", !!none2 && c.length > 0 && c.every((x) => x.stage === -1), none2 ? "with the menu's 24 hours, twice" : "it never ended"],
    ], `Clock back to normal after it: ${slow.length > 1 ? f((slow[slow.length - 1].hours - slow[slow.length - 2].hours) * 60) + " in-game minutes between two readings" : "?"}`);
  },
};

const clock = (h) => { const m = Math.floor((((h + 7) % 24) * 60)); return `${String(Math.floor(m / 60)).padStart(2, "0")}:${String(m % 60).padStart(2, "0")}`; };
exports.HHA8 = {
  scene: "NIGHTS", sandbox: NIGHTS,
  verdict(client, server) {
    const stop = unfinished(client, server, [], GOD);
    if (stop) return stop;
    const godOn = during(client, server, "godmode"), night = during(client, server, "night", "knocked");
    if (few(3, godOn) || few(3, night)) return none("too few readings to judge");
    if (godOn.some((x) => x.counts !== "false")) return none("god mode never reached the server");
    if (godOn[0].hours % 24 < 15 || godOn[0].stage !== -1) return none("it wasn't night yet, or a stage was left");
    const start = phaseAt(client, "evening"), off = phaseAt(client, "night");
    const early = client.filter((e) => e.ev === "knock" && e.t >= start && e.t < off), k = client.find((e) => e.ev === "knock" && e.t >= off);
    const at = k && night.filter((x) => x.t <= k.t + 600).pop(), h = at ? at.hours % 24 : 0;
    const says = client.filter((e) => e.ev === "says" && e.t >= start).map((e) => e.text);
    return judge([
      ["nobody comes while god mode is on", early.length === 0, `none until ${clock(godOn[godOn.length - 1].hours % 24)}`],
      ["the text names god mode", says.some((x) => /god_mode/.test(x)), says.length ? "seen" : "no text"],
      ["the visit comes between 22:00 and 04:00", !!k && h >= 15 && h < 21, k ? `knocks at about ${clock(h)}` : "no knock"],
    ]);
  },
};
