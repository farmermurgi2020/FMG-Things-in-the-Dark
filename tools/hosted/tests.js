// RM-33: decides pass or fail from what both logs really showed. verdict(client, server) gets the log lines of each side from that test only
// ({ ev, t, ...values }) and returns { status: "pass" | "fail" | "", note }. "" = the test didn't get far enough to say.
const f = (n) => n.toFixed(2);
const range = (a, k) => `${f(Math.min(...a.map((s) => s[k])))} to ${f(Math.max(...a.map((s) => s[k])))}`;
const none = (note) => ({ status: "", note });
const samples = (l) => l.filter((e) => e.ev === "sample");
const judge = (checks, extra) => ({ status: checks.every((c) => c[1]) ? "pass" : "fail",
  note: checks.map((c) => `${c[1] ? "ok" : "NOT OK"}: ${c[0]} (${c[2]})`).join("; ") + (extra ? ". " + extra : "") });
// what every test needs before it can be judged; failOn = ends that are the mod's fault, not the test's
function unfinished(client, server, failOn = []) {
  const end = client.find((e) => e.ev === "end"), why = end && end.why.replace(/_/g, " ");
  const broke = server.find((e) => e.ev === "error");
  if (broke) return none("error in the test's server part: " + broke.text);
  if (samples(client).some((s) => s.phase !== "ready" && s.counts !== "true")) return none("god mode, invisible or ghost mode was on");
  if (!end) return none("not finished: no end in the log");
  if (why !== "all phases ran") return failOn.includes(why) ? { status: "fail", note: "NOT OK: " + why } : none("not finished: " + why);
  if (samples(server).some((s) => s.hp < 99)) return none("something hurt the test player");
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
