// RM-33: decides pass or fail from what both logs really showed. verdict(client, server) gets the parsed log lines of each side
// ({ ev, t, ...values }) and returns { status: "pass" | "fail" | "", note }. "" = the test didn't get far enough to say.
const f = (n) => n.toFixed(2);
const range = (a, k) => `${f(Math.min(...a.map((s) => s[k])))} to ${f(Math.max(...a.map((s) => s[k])))}`;

exports.HMD5 = {
  verdict(client, server) {
    const all = client.filter((e) => e.ev === "sample"), srv = server.filter((e) => e.ev === "sample");
    const ph = (n) => all.filter((s) => s.phase === n);
    const done = client.find((e) => e.ev === "done");
    const far = ph("far"), near = ph("near"), after = ph("after");
    if (!done || done.why !== "all_phases_ran") return { status: "", note: "not finished: " + (done ? done.why.replace(/_/g, " ") : "no end in the log") };
    const run = all.filter((s) => s.phase !== "ready");
    if (far.length < 6 || near.length < 25 || after.length < 40) return { status: "", note: "too few readings to judge" };
    if (run.some((s) => s.counts !== "true")) return { status: "", note: "god mode, invisible or ghost mode was on" };
    const on = run.find((s) => s.mad > 0);
    const gone = after[0].t, off = after.find((s) => s.mad === 0);
    // from 2 s after M.A.D. starts to the moment the Mimic is removed
    const held = on ? run.filter((s) => s.t >= on.t + 2000 && s.t < gone) : [];
    const heldS = on ? srv.filter((s) => s.t >= on.t + 2000 && s.t < gone) : [];
    if (on && heldS.length < 25) return { status: "", note: "too few server readings to judge" };
    const last = after[after.length - 1], lastS = srv.filter((s) => s.t <= last.t).pop();
    const checks = [
      ["no M.A.D. beyond 10 tiles", far.every((s) => s.d > 10 && s.mad === 0), `${range(far, "d")} tiles away, strength ${range(far, "mad")}`],
      ["M.A.D. starts at 10 tiles", !!on && on.d > 8.5 && on.d <= 10.2, on ? `first seen at ${f(on.d)} tiles` : "never started"],
      ["panic full while it lasts", held.length > 0 && [...held, ...heldS].every((s) => s.panic >= 0.95),
        held.length ? `player's game ${range(held, "panic")}, server ${range(heldS, "panic")}, ${held.length} + ${heldS.length} readings` : "no readings"],
      ["M.A.D. ends once it is gone", !!off && off.t - gone <= 6000 && last.mad === 0, off ? `after ${f((off.t - gone) / 1000)} s` : "never ended"],
      ["panic falls after it", last.panic < 0.9 && lastS.panic < 0.9, `after ${f((last.t - gone) / 1000)} s: player's game ${f(last.panic)}, server ${f(lastS.panic)}`],
    ];
    return { status: checks.every((c) => c[1]) ? "pass" : "fail",
      note: checks.map((c) => `${c[1] ? "ok" : "NOT OK"}: ${c[0]} (${c[2]})`).join("; ") + `. Panic before it: ${range(far, "panic")}` };
  },
};
