// RM-33: the judges of the scenes on the test site (lua/client/HostedPlay.lua). They read the mod's own log lines (event log), what the server saw of doors,
// windows and furniture (thing), and what the player's game measured in every frame (track, anim).
// must = the mod did something else than expected: fail. want = it didn't come to that: no result, the note says how far it got.
module.exports = (J) => {
const { f, none, samples, during } = J;
const out = {};
const words = (e) => String(e.text || "").replace(/_/g, " ");
function look(client, server) {
  const marks = client.filter((e) => e.ev === "phase"), i = (n) => marks.findIndex((m) => m.name === n);
  const end = client.find((e) => e.ev === "end"), all = end && end.why === "all_phases_ran";
  const at = (n) => (marks[i(n)] || {}).t, to = (n) => (marks[i(n) + 1] || {}).t || (all ? end.t : Infinity);
  const inside = (l, ns) => l.filter((e) => ns.some((n) => i(n) >= 0 && e.t >= at(n) && e.t < to(n)));
  const c = {
    marks, at, to, client, server, has: (n) => i(n) >= 0,
    secs: (n) => (to(n) - at(n)) / 1000,
    logs: (...ns) => inside([...client, ...server].filter((e) => e.ev === "log"), ns).sort((a, b) => a.t - b.t),
    said: (re, ...ns) => c.logs(...ns).find((e) => re.test(words(e))),
    all: (re, ...ns) => c.logs(...ns).filter((e) => re.test(words(e))),
    track: (n) => client.find((e) => e.ev === "track" && e.phase === n) || { n: 0 },
    anims: (...ns) => inside(client.filter((e) => e.ev === "anim"), ns),
    thing: (tag, ...ns) => inside(server.filter((e) => e.ev === "thing" && e.tag === tag), ns),
    gone: (tag, ...ns) => c.thing(tag, ...ns).find((e) => e.gone === "true"),
    mine: (...ns) => during(client, client, ...ns), theirs: (...ns) => during(client, server, ...ns),
    angels: (...ns) => during(client, server, ...ns).filter((s) => s.angels !== undefined).map((s) => ({ t: s.t, s, list: String(s.angels || "-").split(";").filter((x) => x.includes(":")).map((x) => {
      const [id, state, form, x1, y1, l, face, trap] = x.split(":");
      return { id, state, form, x: +x1, y: +y1, look: l, face, trap };
    }) })),
    blows(tag, ...ns) {
      const l = [];
      let hp = null;
      for (const e of server.filter((x) => x.ev === "thing" && x.tag === tag)) {
        const now = e.gone === "true" ? 0 : e.hp;
        if (hp !== null && now < hp && inside([e], ns).length) l.push({ t: e.t, off: hp - now, last: now <= 0 });
        if (now !== undefined) hp = now;
      }
      return l;
    },
  };
  return c;
}
// phases = the rounds a test needs; last = what must have been over (the next phase began)
const MADE = "Buildings made for the test from the game's own tiles";
function test(id, scene, phases, extra, fn) {
  const own = extra.judges || [];
  out[id] = { scene, judges: own, ...(extra.sandbox ? { sandbox: extra.sandbox } : {}), verdict(client, server) {
    const end = client.find((e) => e.ev === "end"), why = end && String(end.why).replace(/_/g, " ");
    if (!end) return none("not finished: no end in the log");
    const L = look(client, server), last = phases[phases.length - 1];
    if (phases.some((p) => !L.has(p)) || L.to(last) === Infinity) return none("not finished: " + (why === "all phases ran" ? "a part of the scene is missing" : why));
    const from = L.at(phases[0]), till = L.to(last);
    const broke = server.find((e) => e.ev === "error" && e.t >= from - 60000 && e.t <= till) || client.find((e) => e.ev === "trouble" && e.t >= from - 60000 && e.t <= till);
    if (broke) return none("error in the test itself: " + words(broke));
    const mine = samples(client).filter((s) => s.phase !== "ready");
    if (mine.some((s) => s.counts !== "true")) return none("god mode, invisible or ghost mode was on");
    if (!own.includes("hurt") && samples(server).some((s) => s.hp < 99 && s.t <= till)) return none("something hurt the test player");
    if (samples(server).length < 10) return none("too few server readings to judge");
    const list = [];
    const r = { must: (what, ok, how) => list.push([what, !!ok, how, true]), want: (what, ok, how) => list.push([what, !!ok, how, false]) };
    let note = "";
    try { note = fn(L, r) || ""; } catch (e) { return none("the judge couldn't read the log: " + e.message); }
    const bad = list.filter((x) => !x[1]), text = list.map((x) => `${x[1] ? "ok" : x[3] ? "NOT OK" : "DIDN'T COME TO IT"}: ${x[0]}${x[2] === undefined ? "" : ` (${x[2]})`}`).join("; ");
    const tail = bad.length ? ". Last lines of the mod: " + L.logs(...phases).slice(-3).map(words).join(" / ") : "";
    return { status: bad.some((x) => x[3]) ? "fail" : bad.length ? "" : "pass", note: text + (note ? ". " + note : "") + tail };
  } };
}
const HURT = { judges: ["hurt"] }, ANGEL = { sandbox: { GraceSeconds: 0 } };
// the way through the air: a frame that moves it more than this is a jump
const smooth = (L, r, ...ns) => { const t = ns.map(L.track), z = Math.max(...t.map((x) => x.dz)), xy = Math.max(...t.map((x) => x.dxy)); r.must("no jump in height or place", t.every((x) => x.n > 0) && z <= 0.35 && xy <= 1.3, `at most ${f(z)} floors and ${f(xy)} tiles from one frame to the next`); };
const reached = (L, r, n, tiles, what = "it gets to the player") => { const t = L.track(n); r.want(what, t.n > 0 && t.dmin <= tiles, t.n ? `${f(t.dmin)} tiles, after ${f(L.secs(n))} s` : "no readings"); };
const says = (L, r, how, what, re, ...ns) => { const e = L.said(re, ...ns); r[how](what, e, e ? words(e) : "no such line"); return e; };
const never = (L, r, what, re, ...ns) => { const e = L.said(re, ...ns); r.must(what, !e, e ? words(e) : "no such line in the log"); };
const forms = (L, form, ...ns) => { const l = L.mine(...ns).filter((s) => s.form); return l.length > 0 && l.every((s) => s.form === form); };
const kinds = (L, re, from, to) => L.client.filter((e) => e.ev === "anim" && e.t >= from && e.t <= to && re.test(e.k)).map((e) => e.k);
const onFloor = (L, n, z) => L.mine(n).filter((s) => s.mz !== undefined).pop();

// ---- doors, furniture, walls in its way
test("HWL2", "COURSE", ["course"], {}, (L, r) => {
  says(L, r, "want", "it jumps over the low fence that stands on its own", /jumps a low fence/, "course");
  reached(L, r, "course", 2.6);
  smooth(L, r, "course");
  return MADE;
});
const pace = (l) => l.slice(1).map((b, i) => (b.t - l[i].t) / 1000);
test("HDO2", "COURSE", ["course"], {}, (L, r) => {
  const b = L.blows("door1", "course"), gaps = pace(b), gone = L.gone("door1", "course");
  r.want("the locked door breaks", gone && b.length > 1, `${b.length} blows`);
  r.must("one blow a second, 125 each", gaps.every((g) => g >= 0.7 && g <= 1.5) && b.every((x) => x.off === 125 || x.last), `${gaps.map(f).join(" / ")} s apart`);
  r.must("4 blows for 500 health", !gone || b.length === 4, `${b.length}`);
  r.must("in its true form", forms(L, "true", "course"));
  return MADE + ". That there is no laugh wasn't heard";
});
const SWIPE = /^mv_swipe(right|left|both)$/;
test("HBR1", "COURSE", ["course", "course_off"], {}, (L, r) => {
  const from = L.gone("door1", "course"), gone = L.gone("fridge1", "course");
  r.want("the fridge in the only way is broken", from && gone);
  if (from && gone) { const k = kinds(L, SWIPE, from.t, gone.t + 300).map((x) => x.slice(8)).join(", "); r.must("4 blows: right arm, left arm, both, right", k === "right, left, both, right", k || "none seen"); }
  const l = L.server.find((e) => e.ev === "lies");
  r.must("what was in it lies on the ground", l && /Base\.Hammer/.test(l.names), l ? l.names : "not read");
  const t = L.track("course");
  r.want("then it comes in", t.ymax >= 14, `to square ${f(t.ymax || 0)}`);
  return MADE;
});
test("HBR2", "COURSE", ["course"], {}, (L, r) => {
  const w = L.blows("weak", "course"), s = L.blows("strong", "course");
  r.want("it breaks both walls", L.gone("weak", "course") && L.gone("strong", "course"), `${w.length} and ${s.length} blows`);
  if (w.length && s.length) { const a = (w[w.length - 1].t - w[0].t) / 1000, b = (s[s.length - 1].t - s[0].t) / 1000; r.must("more health takes longer", b > a && s.length > w.length, `250 health: ${w.length} blows in ${f(a)} s, 1000 health: ${s.length} in ${f(b)} s`); }
  return MADE + ", the walls are the kind players build";
});
test("HBR6", "COURSE", ["course"], {}, (L, r) => {
  const d = L.gone("door2", "course"), g = L.gone("fridge2", "course"), before = L.gone("strong", "course");
  r.want("door and furniture are broken", d && g && before);
  if (d && g && before) {
    r.must("the door first", d.t < g.t, `${f((g.t - d.t) / 1000)} s apart`);
    const a = kinds(L, /headdoor|strikehead|swipe/, before.t + 500, d.t), b = kinds(L, /headdoor|strikehead|swipe/, d.t + 600, g.t + 300);
    r.must("the door with its head", a.length && a.every((k) => /head/.test(k)), a.join(", ") || "none seen");
    r.must("the furniture with its arms", b.length && b.every((k) => SWIPE.test(k)), b.join(", ") || "none seen");
  }
  return MADE;
});
test("HBR4", "COURSE", ["copy"], {}, (L, r) => {
  const t = L.track("copy"), d = L.gone("door1", "copy"), g = L.gone("fridge1", "copy"), back = g && L.all(/the copy again|copies you again/, "copy").find((e) => e.t > g.t);
  r.want("door and furniture are broken", d && g);
  r.want("it changes", t.changed);
  if (t.changed) r.must("it runs up to the door as the copy and changes there", t.cy > 4.6 && t.cy < 7.1, `${f(7 - t.cy)} tiles before it`);
  r.want("it is the copy again and comes on", back, back ? words(back) : "not seen");
  return MADE;
});
test("HBR8", "COURSE", ["close", "close_up"], {}, (L, r) => {
  r.want("it is at work on the wall in its true form", L.said(/breaks what is in its way/, "close") && L.track("close").form === "true");
  const e = says(L, r, "want", "the player walks up: it leaps", /leaps at you/, "close_up");
  const back = L.said(/the copy again|copies you again/, "close_up");
  r.must("it doesn't change back", !back || (e && back.t > e.t), back ? words(back) : "no such line");
  return MADE + ". The player was put 3 tiles beside it, not walked there";
});
test("HBD5", "ROOMS", ["two", "two_open"], {}, (L, r) => {
  r.want("it beats on the first door", L.blows("door1", "two").length > 0, `${L.blows("door1", "two").length} blows`);
  says(L, r, "must", "the other door opens: it lets go", /leaves the door: another way/, "two_open");
  reached(L, r, "two_open", 2.6, "it comes in by the other one");
  r.must("the first door still stands", !L.gone("door1", "two", "two_open"));
  return MADE + ". The other door was opened by the server, not by hand";
});
test("HBR5", "ROOMS", ["way"], {}, (L, r) => {
  reached(L, r, "way", 2.6);
  never(L, r, "it breaks nothing", /breaks |beats on|broken/, "way");
  r.must("the furniture still stands", !L.gone("fridge1", "way"));
  return MADE;
});
test("HBR7", "ROOMS", ["never"], {}, (L, r) => {
  const t = L.track("never");
  r.want("it came up to them", t.n && t.ymin <= 19, t.n ? "up to the wall" : "no readings");
  never(L, r, "it breaks nothing", /breaks |beats on|broken/, "never");
  r.must("gravestone and tree still stand", !L.gone("grave", "never") && !L.gone("tree", "never"));
  r.must("it never gets in", t.ymin === undefined || L.mine("never").filter((s) => s.mx !== undefined).every((s) => !(s.mx > 10 && s.mx < 16 && s.my > 10 && s.my < 16)));
  return MADE + ". A gravestone, a tree and house walls; no moving statue was tried";
});
test("HLA4", "ROOMS", ["wait", "wait_door"], {}, (L, r) => {
  r.want("it waits", L.said(/it waits and copies you/, "wait") && L.mine("wait").filter((s) => s.rush).pop()?.rush === "waits");
  const open = L.thing("door1", "wait_door").find((e) => e.open === "true"), l = open ? L.mine("wait_door").filter((s) => s.rush && s.t >= open.t + 2000) : [];
  r.want("the door is open", open && l.length > 1);
  if (l.length) r.must("within 2 seconds it copies again or comes in", l.every((s) => s.rush !== "waits"), l[0].rush);
  r.must("it never changes", forms(L, "copy", "wait", "wait_door"));
  return MADE + ". The door was opened by the server, not by hand";
});
const SHUT = ["shut", "shut_away", "shut_back", "shut_away2", "shut_in"];
test("HHI7", "ROOMS", SHUT, {}, (L, r) => {
  r.want("watched through the window it waits", L.said(/it waits and copies you/, "shut"));
  r.must("as the copy", forms(L, "copy", "shut", "shut_back"));
  const t = L.track("shut_away2");
  r.want("not watched it changes", t.changed);
  if (t.changed) r.must("only at the window", t.cy < 18.5, `${f(t.cy - 16)} tiles before it`);
  const w = L.thing("window", ...SHUT).find((e) => e.smashed === "true"), l = L.mine("shut_in").filter((s) => s.my !== undefined);
  r.want("it breaks in though the player looks again", w && w.t && l.some((s) => s.my < 16), w ? "window smashed" : "window whole");
  r.must("it doesn't change back before it is in", l.filter((s) => s.my >= 16).every((s) => s.form === "true"));
  return MADE;
});
test("HFL3", "ROOMS", SHUT, {}, (L, r) => {
  says(L, r, "want", "not watched it comes", /it runs at you/, "shut_away");
  const l = L.mine("shut_back").filter((s) => s.my !== undefined && s.t > L.at("shut_back") + 1000), go = l.length ? Math.max(...l.map((s) => s.my)) - Math.min(...l.map((s) => s.my)) : 9;
  r.want("looked at on the way: read often enough", l.length >= 4);
  r.must("it stops there as the copy", l.every((s) => s.form === "copy") && go < 0.5 && L.track("shut_back").y < 22.9, `moved ${f(go)} tiles`);
  r.want("then it changes and breaks in", L.track("shut_away2").changed && L.thing("window", ...SHUT).some((e) => e.smashed === "true"));
  says(L, r, "want", "inside it leaps, or is the copy again", /leaps at you|copies you again/, "shut_in");
  return MADE;
});
test("HWL1", "PANELS", ["panel", "panel_out", "panelcopy", "panelcopy_out"], {}, (L, r) => {
  const all = ["panel", "panel_out", "panelcopy", "panelcopy_out"];
  for (const [n, what, d] of [["panel", "true form, player inside", 2.6], ["panel_out", "true form, player outside", 2.6], ["panelcopy", "copy, player inside", 3.6], ["panelcopy_out", "copy, player outside", 3.6]]) {
    reached(L, r, n, d, what);
    r.must(what + ": round by the door", L.track(n).ymax >= 13.8, `south as far as ${f(L.track(n).ymax || 0)}, the door is at 14`);
  }
  never(L, r, "it never jumps", /jumps|climbs/, ...all);
  smooth(L, r, ...all);
  return MADE;
});
const CORNER = ["corner", "corner_b", "corner_c", "corner_d", "cornercopy", "cornercopy_b", "cornercopy_c", "cornercopy_d"];
test("HWL3", "PANELS", CORNER, {}, (L, r) => {
  const t = CORNER.map(L.track), got = t.filter((x, i) => x.n && x.dmin <= (i < 4 ? 2.6 : 3.6)).length, most = Math.max(...t.map((x) => x.solid));
  r.want("it gets round the corner every time", got === 8, `${got} of 8`);
  r.must("never longer than a second in a counter", most <= 1000, `at most ${f(most / 1000)} s`);
  return MADE + ", not the kitchen of BD1. 4 rounds each as true form and copy";
});

// ---- the taken body
test("HCH9", "BODY", ["bat", "pistol", "bare"], HURT, (L, r) => {
  const hits = (n, w) => L.all(new RegExp(`it hits .*\\(${w}\\)`), n);
  says(L, r, "want", "bat: it takes the weapon", /it takes the/, "bat");
  r.want("bat: it hits with it", hits("bat", "melee").length >= 2, `${hits("bat", "melee").length} hits`);
  const empty = says(L, r, "want", "gun: it shoots until it is empty", /its gun is empty/, "pistol");
  const shots = hits("pistol", "shot"), st = hits("pistol", "stomp");
  r.want("gun: shots hit", shots.length > 0, `${shots.length} hits`);
  if (empty) r.must("gun: no shot after that", shots.every((e) => e.t <= empty.t + 500));
  r.want("gun: then it stomps", st.length > 0 && empty && st[st.length - 1].t > empty.t, `${st.length}`);
  r.want("no weapon: it stomps", hits("bare", "stomp").length > 0, `${hits("bare", "stomp").length}`);
  // v0.5.64: on you and not a tile short, and it hurts (owner, 2026-12-30)
  const num = (re) => L.all(re, "pistol", "bare").map((e) => words(e).match(re)).filter(Boolean);
  const feet = num(/foot comes down ([\d.]+)/).map((m) => +m[1]), lost = num(/\(stomp\), health (\d+) to (\d+)/).map((m) => m[1] - m[2]);
  r.want("its foot comes down", feet.length > 0, `${feet.length} times`);
  r.must("on the player, at most 0.35 tiles off", feet.every((d) => d <= 0.35), `at most ${f(Math.max(0, ...feet))}`);
  r.want("the health is in the log", lost.length > 0, `${lost.length} stomps`);
  r.must("each stomp takes 8 or more health", lost.every((n) => n >= 8), `at least ${Math.min(100, ...lost)}`);
  r.must("no weapon: none taken", !L.said(/it takes the/, "bare"));
  const h = L.server.filter((e) => e.ev === "husk");
  r.want("hammer and soup are with it", h.some((e) => /Hammer/.test(e.items) && /Soup/.test(e.items)), h.map((e) => e.items).pop());
  return MADE + ": a free standing wall lay between them each time. Its shoves leave no line in the log, only the stomps after them. The player was healed all the time";
});
test("HTB2", "BODYRUN", ["run", "run_locked", "run_window", "run_low", "run_tall"], HURT, (L, r) => {
  const all = ["run", "run_locked", "run_window", "run_low", "run_tall"], open = says(L, r, "want", "shut door: opened", /a door is opened/, ...all);
  r.must("and not broken", !L.gone("door1", ...all));
  r.want("locked door: broken", L.gone("door2", ...all) && L.said(/a door is broken in/, ...all));
  r.want("window: smashed and through", L.said(/a window is smashed in/, ...all) && L.said(/climbs: window/, ...all));
  says(L, r, "want", "low fence", /climbs: low/, ...all);
  says(L, r, "want", "tall fence", /climbs: tall/, ...all);
  const y = Math.max(0, ...L.theirs("run_tall", "run_off").map((s) => s.hy || 0));
  r.want("it comes out at the end", y >= 22, `square ${f(y)} of 22`);
  return MADE + ", all five in one lane. The player was healed all the time";
});

// ---- roofs and ladders
const UP = /up the wall/;
test("HCL1", "ROOF", ["roof", "roof_kicks"], HURT, (L, r) => {
  says(L, r, "want", "up the wall", /up the wall at .* 1 floors, flat/, "roof");
  says(L, r, "want", "then it leaps", /leaps at you/, "roof");
  const t = L.track("roof");
  r.must("it never sinks in or falls", t.zmin >= -0.01 && t.zmax <= 1.02 && t.solid <= 200, `between floor ${f(t.zmin)} and ${f(t.zmax)}`);
  smooth(L, r, "roof");
  return MADE;
});
test("HCL12", "ROOF", ["roof_kicks", "roof_flee"], HURT, (L, r) => {
  const k = L.all(/kicked it/, "roof_kicks"), t = L.track("roof_flee"), last = L.mine("roof_flee").filter((s) => s.mz !== undefined).pop();
  r.want("kicked off three times", k.length >= 3, `${k.length}`);
  says(L, r, "want", "it runs away", /runs away/, "roof_kicks", "roof_flee");
  r.want("over the edge and away on the ground", last && last.mz <= 0.02 && last.md >= 10, last ? `floor ${f(last.mz)}, ${f(last.md)} tiles away` : "no readings");
  r.must("not stuck in a corner", !t.n || t.still <= 5000, `stood still at most ${f((t.still || 0) / 1000)} s`);
  return MADE + ". The struggles were won by the test, not with keys";
});
test("HCL2", "ROOFS", ["roofs"], {}, (L, r) => {
  says(L, r, "want", "up and over the railing in one", /up the wall at .* low/, "roofs");
  reached(L, r, "roofs", 2.6);
  never(L, r, "no jump over it afterwards", /jumps a/, "roofs");
  smooth(L, r, "roofs");
  return MADE;
});
test("HCL10", "ROOFS", ["roofs_other"], {}, (L, r) => {
  const d = says(L, r, "want", "down from its roof", /down the wall/, "roofs_other"), u = says(L, r, "want", "up to the player's", UP, "roofs_other");
  if (d && u) r.must("in that order", d.t < u.t, `${f((d.t - L.at("roofs_other")) / 1000)} s and ${f((u.t - L.at("roofs_other")) / 1000)} s after the player went over`);
  reached(L, r, "roofs_other", 2.6);
  smooth(L, r, "roofs_other");
  return MADE;
});
const climbed = (L, n, z) => { const u = L.said(UP, n), top = u && L.mine(n).find((s) => s.t > u.t && s.mz >= z - 0.02); return top ? (top.t - u.t) / 1000 : null; };
test("HCL4", "ROOFS", ["roofs_high"], {}, (L, r) => {
  says(L, r, "want", "it climbs the whole wall", /up the wall at .* 3 floors/, "roofs_high");
  const s = climbed(L, "roofs_high", 3);
  r.want("it gets up there", s !== null);
  if (s !== null) r.must("in up to 7 seconds", s <= 8, `${f(s)} s, read twice a second`);
  smooth(L, r, "roofs_high");
  return MADE + ". 3 floors; 2 and 4 weren't tried";
});
test("HCL11", "ROOFS", ["roofs_high"], {}, (L, r) => {
  const e = L.client.find((x) => x.ev === "shot"), hit = e && L.logs("roofs_high").find((x) => x.t >= e.t - 100 && /-1\.00/.test(words(x)));
  r.want("hit while it hung on the wall", hit, e ? `on floor ${f(e.z)}` : "no shot");
  if (e) {
    const l = L.mine("roofs_high").filter((s) => s.t >= e.t && s.mz !== undefined), i = l.findIndex((s) => s.mz >= 2.98), way = i < 0 ? l : l.slice(0, i + 1);
    r.must("it never sinks after that", way.every((s, k) => k === 0 || s.mz >= way[k - 1].mz - 0.02), `floor ${way.map((s) => f(s.mz)).slice(0, 8).join(" ")}`);
    r.want("and gets up", i >= 0);
  }
  return MADE + ". The hit came from the test's command, no gun was fired";
});
test("HHI5", "ROOFS", ["roofs_six"], {}, (L, r) => {
  says(L, r, "want", "it climbs all the way", /up the wall at .* 6 floors/, "roofs_six");
  const s = climbed(L, "roofs_six", 6), t = L.track("roofs_six");
  r.want("it gets up there", s !== null);
  if (s !== null) r.must("a little over a second a floor", s / 6 >= 0.8 && s / 6 <= 1.8, `${f(s)} s for 6 floors`);
  const l = L.mine("roofs_six").filter((x) => x.mz > 0.1 && x.mz < 5.9);
  r.must("without stopping or falling", l.every((x, k) => k === 0 || x.mz > l[k - 1].mz), `${l.length} readings on the way`);
  smooth(L, r, "roofs_six");
  return MADE + ". How hands and feet look wasn't judged";
});
test("HCL7", "LADDERS", ["beside"], {}, (L, r) => {
  says(L, r, "want", "it climbs the wall", UP, "beside");
  never(L, r, "not the ladder", /the ladder at/, "beside");
  reached(L, r, "beside", 2.6);
  smooth(L, r, "beside");
  return MADE;
});
test("HCL8", "LADDERS", ["beside", "beside_down", "rungs", "rungs_watch", "rungs_down"], {}, (L, r) => {
  says(L, r, "want", "true form: down the wall", /down the wall/, "beside_down");
  says(L, r, "want", "copy: down the ladder", /down the ladder/, "rungs_down");
  r.want("both get down", [L.track("beside_down"), L.track("rungs_down")].every((t) => t.n && t.zmin <= 0.02));
  smooth(L, r, "beside_down", "rungs_down");
  return MADE + ". The player was put on the ground, not by a rope";
});
test("HLA5", "LADDERS", ["rungs", "rungs_watch"], {}, (L, r) => {
  says(L, r, "want", "not watched it takes the ladder", /up the ladder/, "rungs");
  const l = L.mine("rungs_watch").filter((s) => s.mz !== undefined);
  r.want("watched from then on it gets up", L.track("rungs_watch").zmax >= 1.98, `floor ${f(L.track("rungs_watch").zmax || 0)}`);
  r.must("as the copy all the way", l.length && l.filter((s) => s.mz < 1.95).every((s) => s.form === "copy"));
  return MADE + ". The stairs are HUP2's part";
});
test("HHI4", "LADDERS", ["glance", "glance_away", "glance_back", "glance_away2", "glance_watch"], {}, (L, r) => {
  says(L, r, "want", "watched it stays down and copies", /it stays there and copies you|it waits and copies you/, "glance");
  says(L, r, "want", "not watched it runs to the wall", /it runs at you/, "glance_away");
  const l = L.mine("glance_back").filter((s) => s.my !== undefined && s.t > L.at("glance_back") + 1000), go = l.length ? Math.max(...l.map((s) => s.my)) - Math.min(...l.map((s) => s.my)) : 9;
  r.want("looked at again: read often enough", l.length >= 4);
  r.must("it stops there as the copy", l.every((s) => s.form === "copy" && s.mz <= 0.02) && go < 0.5, `moved ${f(go)} tiles`);
  r.want("not watched it changes", L.track("glance_away2").changed);
  r.want("then it keeps coming though watched", L.track("glance_watch").zmax >= 1.98, `floor ${f(L.track("glance_watch").zmax || 0)}`);
  r.must("in its true form", L.mine("glance_watch").filter((s) => s.mz !== undefined && s.mz < 1.95).every((s) => s.form === "true"));
  return MADE;
});

// ---- the house with stairs
const STAIRS = /takes the stairs up/;
test("HWI4", "HOUSE", ["window"], {}, (L, r) => {
  says(L, r, "want", "by the wall and the window", /up the wall at .* window/, "window");
  never(L, r, "not by the stairs", /takes the stairs/, "window");
  reached(L, r, "window", 2.6);
  return MADE;
});
const byStairs = (L, r) => { says(L, r, "want", "up the stairs", STAIRS, "stairs"); never(L, r, "not up the wall", UP, "stairs"); reached(L, r, "stairs", 2.6); smooth(L, r, "stairs"); return MADE; };
test("HWI5", "HOUSE", ["stairs"], {}, byStairs);
test("HCL9", "HOUSE", ["stairs"], {}, byStairs);
test("HUP1", "HOUSE", ["stairs", "stairs_down", "stairs_again", "stairs_leap"], {}, (L, r) => {
  const all = ["stairs", "stairs_down", "stairs_again"];
  says(L, r, "want", "up", STAIRS, "stairs"); says(L, r, "want", "down", /takes the stairs down/, "stairs_down"); says(L, r, "want", "up again", STAIRS, "stairs_again");
  for (const n of all) reached(L, r, n, 2.6, "it gets there, " + n.replace("stairs_", "").replace("stairs", "first time"));
  says(L, r, "want", "and leaps", /leaps at you/, "stairs_leap");
  const still = Math.max(...all.map((n) => L.track(n).still || 0));
  r.must("it doesn't get stuck", still <= 4000, `still at most ${f(still / 1000)} s`);
  smooth(L, r, ...all);
  return MADE + ". NOT tried: a basement";
});
test("HUP2", "HOUSE", ["copy", "copy_watch"], {}, (L, r) => {
  says(L, r, "want", "it takes the stairs", STAIRS, "copy");
  r.want("it gets up", L.track("copy_watch").zmax >= 0.98, `floor ${f(L.track("copy_watch").zmax || 0)}`);
  r.must("as the copy", L.mine("copy", "copy_watch").filter((s) => s.mz !== undefined && s.mz < 0.95).every((s) => s.form === "copy"));
  const k = L.mine("copy", "copy_watch").filter((s) => s.mz > 0.05 && s.mz < 0.95).map((s) => s.move);
  r.must("with a player's run", k.every((x) => /^(sprint|run)_/.test(x)), [...new Set(k)].join(", ") || "not read on the steps");
  return MADE + ". The player looked at it from the first step on";
});
test("HUP3", "HOUSE", ["steps", "steps_leave"], {}, (L, r) => {
  const l = L.mine("steps").filter((s) => s.mx !== undefined).slice(-6);
  r.want("read often enough", l.length >= 5);
  const at = l[l.length - 1] || {}, foot = Math.hypot(at.mx - 5.5, at.my - 13.5), top = Math.hypot(at.mx - 5.5, at.my - 9.5);
  r.must("it waits at the end of the stairs", l.every((s) => Math.hypot(s.mx - at.mx, s.my - at.my) < 0.3) && Math.min(foot, top) <= 2.5, `${f(Math.min(foot, top))} tiles from the ${foot < top ? "foot" : "top"}`);
  never(L, r, "it doesn't leap there", /leaps at you/, "steps");
  reached(L, r, "steps_leave", 2.6, "the player leaves the steps: it comes");
  return MADE;
});
test("HWI7", "HOUSE", ["watched"], {}, (L, r) => {
  says(L, r, "want", "it stays there and copies", /from another floor: it stays there/, "watched");
  const l = L.mine("watched").filter((s) => s.mx !== undefined);
  r.want("read often enough", l.length >= 12);
  r.must("the copy, down on the ground", l.every((s) => s.form === "copy" && s.mz <= 0.02 && Math.hypot(s.mx - l[0].mx, s.my - l[0].my) < 1), "10 s");
  return MADE + ". Since v0.5.57 a watched copy stays on its floor (FL1), it doesn't come by the stairs any more";
});
test("HWI8", "HOUSE", ["fridge"], {}, (L, r) => {
  says(L, r, "want", "it takes the stairs", STAIRS, "fridge");
  never(L, r, "not in through that window", /window/, "fridge");
  r.must("the window is whole", !L.thing("window", "fridge").some((e) => e.smashed === "true"));
  reached(L, r, "fridge", 2.6);
  return MADE;
});
test("HHI6", "HIGH", ["high"], {}, (L, r) => {
  const n = L.all(STAIRS, "high").length, t = L.track("high");
  r.want("it gets up to floor 5", t.zmax >= 4.98 && t.dmin <= 2.6, `floor ${f(t.zmax || 0)} after ${f(L.secs("high"))} s`);
  r.must("floor by floor, by the stairs", n === 5 && !L.said(/the wall|down/, "high"), `${n} flights`);
  r.must("without long stops", t.still <= 3000, `at most ${f((t.still || 0) / 1000)} s`);
  smooth(L, r, "high");
  return MADE;
});

// ---- upstairs windows
function through(L, r, n, z) {
  const u = says(L, r, "want", "up the wall and in through the window", /up the wall at .* window/, n);
  const w = L.thing("window", n).find((e) => e.smashed === "true"), l = L.mine(n).filter((s) => s.mz !== undefined), i = l.findIndex((s) => s.mz >= z - 0.02);
  r.want("the glass breaks", w);
  r.want("it lands on the player's floor", i >= 0, `floor ${f(L.track(n).zmax || 0)}`);
  if (i >= 0) r.must("never below it after that", l.slice(i).every((s) => s.mz >= z - 0.02));
  smooth(L, r, n);
  return u;
}
test("HWI1", "WINDOWS", ["win1"], {}, (L, r) => { through(L, r, "win1", 1); reached(L, r, "win1", 2.6); return MADE + ". That the glass breaks as its feet hit it is for eyes"; });
test("HLW7", "WINDOWS", ["win1"], {}, (L, r) => { through(L, r, "win1", 1); never(L, r, "straight up, no leaps", /leaps|a jump/, "win1"); return MADE; });
test("HWI2", "WINDOWS", ["boards"], {}, (L, r) => {
  says(L, r, "want", "it kicks at the boards", /boards on the window: it kicks them in/, "boards");
  const w = L.thing("window", "boards"), off = w.find((e) => e.boards === "false"), glass = w.find((e) => e.smashed === "true");
  r.want("boards and glass go", off && glass);
  if (off && glass) r.must("the boards first", off.t <= glass.t, `${f((glass.t - off.t) / 1000)} s before the glass`);
  through(L, r, "boards", 1); reached(L, r, "boards", 2.6);
  return MADE;
});
test("HWI3", "WINDOWS", ["win3"], {}, (L, r) => { says(L, r, "want", "three floors", /3 floors/, "win3"); through(L, r, "win3", 3); reached(L, r, "win3", 2.6); return MADE; });
test("HCR1", "WINDOWS", ["crate"], {}, (L, r) => {
  says(L, r, "want", "over what stands behind it", /window, over 1 behind it/, "crate");
  through(L, r, "crate", 1);
  r.want("on all fours", L.anims("crate").some((e) => /^mv_climbcrawl/.test(e.k)));
  says(L, r, "want", "up in its true form", /up in its true form/, "crate"); says(L, r, "want", "and it leaps", /leaps at you/, "crate");
  return MADE;
});
test("HCR2", "WINDOWS", ["row", "row_off"], {}, (L, r) => {
  says(L, r, "want", "over all three", /window, over 3 behind it/, "row");
  through(L, r, "row", 1);
  r.want("on all fours, one after the other", L.anims("row").some((e) => /^mv_climbcrawl_over/.test(e.k)));
  r.must("without a stop", L.track("row").still <= 2500, `still at most ${f((L.track("row").still || 0) / 1000)} s`);
  says(L, r, "want", "up as the copy", /up as the copy/, "row");
  return MADE + ". Crate, counter, crate";
});
function leapt(L, r, n, z, side) {
  says(L, r, "want", "it leaps across", /window.*[1-9] leaps/, n);
  through(L, r, n, z);
  const a = L.anims(n).find((e) => /^mv_climb/.test(e.k));
  if (a) r.must(`it climbs the free wall ${side < 0 ? "west" : "east"} of the window`, (a.x - 14.5) * side >= 1, `${f(Math.abs(a.x - 14.5))} tiles beside it`);
}
test("HLW1", "LEAPS", ["left"], {}, (L, r) => { leapt(L, r, "left", 1, -1); reached(L, r, "left", 2.6); return MADE + ": crates under the window and to the east of it"; });
test("HLW2", "LEAPS", ["right"], {}, (L, r) => { leapt(L, r, "right", 1, 1); reached(L, r, "right", 2.6); return MADE + ": crates under the window and to the west of it"; });
test("HLW3", "LEAPS", ["slant"], {}, (L, r) => {
  leapt(L, r, "slant", 2, -1); reached(L, r, "slant", 2.6);
  const l = L.client.filter((e) => e.ev === "anim" && e.phase === "slant" && /^mv_climb/.test(e.k));
  r.want("it leaps slanting up", l.some((e) => /^mv_climbleapup/.test(e.k)), l.map((e) => e.k).join(", "));
  return MADE;
});
test("HLW4", "LEAPS", ["porch"], {}, (L, r) => {
  says(L, r, "want", "it jumps up past the open floor", /a jump past the open floor/, "porch"); through(L, r, "porch", 3); reached(L, r, "porch", 2.6);
  return MADE + ": a tower with an open lowest floor, NOT the Havisham Hotel itself";
});
test("HLW5", "LEAPS", ["leapboards"], {}, (L, r) => {
  leapt(L, r, "leapboards", 1, -1);
  const k = says(L, r, "want", "then it kicks the boards off", /it kicks them in/, "leapboards"), g = L.thing("window", "leapboards").find((e) => e.smashed === "true");
  if (k && g) r.must("before the glass", k.t < g.t);
  return MADE;
});
test("HLW6", "LEAPS", ["leapcopy"], {}, (L, r) => {
  const t = L.track("leapcopy");
  r.want("it changes", t.changed);
  if (t.changed) r.must("at the foot of the wall it climbs, not under the window", t.cz <= 0.2 && t.cx < 13 && t.cy < 17.5, `${f(14.5 - t.cx)} tiles beside the window, ${f(t.cy - 15)} from the wall`);
  leapt(L, r, "leapcopy", 1, -1);
  return MADE;
});
test("HPT4", "POINT", ["point", "point_second", "point_me"], {}, (L, r) => {
  for (const [n, x, y, what] of [["point", 5.5, 26.5, "at the first point"], ["point_second", 16.5, 3.5, "at the new one"]]) { const t = L.track(n), d = t.n ? Math.hypot(t.x - x, t.y - y) : 99; r.want(what, d <= 2, `${f(d)} tiles from it`); }
  reached(L, r, "point_me", 2.6, "then to the player");
  return "On open ground";
});

// ---- Angels
const nearest = (s, l) => Math.min(99, ...l.map((a) => Math.hypot(a.x + 0.5 - s.lx, a.y + 0.5 - s.ly)));
const PUT = "The Angels were put there awake by the test";
const range = J.range;
test("HFE1", "FEAR", ["asleep"], ANGEL, (L, r) => {
  const c = L.mine("asleep"), s = L.theirs("asleep"), a = L.angels("asleep").filter((x) => x.list.length);
  r.want("read often enough", c.length >= 10 && s.length >= 10 && a.length >= 10);
  r.want("it sleeps", a.every((x) => x.list[0].state === "dormant"), a.length ? a[a.length - 1].list[0].state : "no Angel");
  r.must("no panic", [...c, ...s].every((x) => x.panic < 0.05), `${range([...c, ...s], "panic")}, 3 tiles from it, back turned`);
});
test("HFE2", "FEAR", ["look", "stay"], ANGEL, (L, r) => {
  const w = says(L, r, "want", "looked at it wakes", /Angel \d+ woke/, "look"), full = L.theirs("look", "stay").find((s) => s.panic >= 0.95), mine = L.mine("look", "stay").find((s) => s.panic >= 0.95);
  if (w) r.must("full panic at once", full && mine && full.t - w.t <= 1500 && mine.t - w.t <= 2000, full && mine ? `server after ${f((full.t - w.t) / 1000)} s, player's game after ${f((mine.t - w.t) / 1000)} s` : "never full");
});
test("HFE3", "FEAR", ["asleep", "look", "stay"], ANGEL, (L, r) => {
  const l = L.theirs("stay"), c = L.mine("stay").slice(3), t0 = L.at("look"), full = l.find((s) => s.stress >= 0.97);
  r.want("read often enough", l.length > 200);
  const calm = L.theirs("asleep").pop();
  r.want("no stress before it woke", calm && calm.stress < 0.05, calm ? f(calm.stress) : "not read");
  r.must("panic stays full", l.slice(2).every((s) => s.panic >= 0.95) && c.every((s) => s.panic >= 0.95), `${range(l.slice(2), "panic")}`);
  const some = l.find((s) => s.stress >= 0.2);
  r.must("stress is there after about half a minute", some && some.t - t0 > 10000 && some.t - t0 < 45000, some ? `a fifth after ${f((some.t - t0) / 1000)} s` : "never");
  r.must("and full in about 2 minutes", full && full.t - t0 > 90000 && full.t - t0 < 150000, full ? `after ${f((full.t - t0) / 1000)} s` : `at most ${f(Math.max(...l.map((s) => s.stress)))}`);
  return "The moodles themselves weren't looked at";
});
test("HFE4", "FEAR", ["leave"], ANGEL, (L, r) => {
  const l = L.theirs("leave").slice(3), off = l.find((s) => s.panic < 0.1);
  r.want("read often enough", l.length > 100);
  r.must("panic fades over about a minute", off && off.t - L.at("leave") < 80000 && off.t - L.at("leave") > 15000, off ? `gone after ${f((off.t - L.at("leave")) / 1000)} s` : `still ${f(l[l.length - 1].panic)}`);
  r.must("stress stops and falls", l.every((s, i) => i === 0 || s.stress <= l[i - 1].stress + 0.002) && l[l.length - 1].stress < l[0].stress, `${f(l[0].stress)} to ${f(l[l.length - 1].stress)}`);
  return "11 tiles away, watching it";
});
test("HFE5", "FEAR", ["behind", "freeze"], ANGEL, (L, r) => {
  const c = L.mine("behind", "freeze"), a = L.angels("behind", "freeze"), full = c.find((s) => s.panic >= 0.95);
  const far = a.filter((x) => { const s = c.filter((q) => q.t <= x.t + 100).pop(); return s && nearest(s, x.list) > 6; });
  r.want("it came from farther off", far.length > 0);
  r.must("no panic while it is far", far.every((x) => x.s.panic < 0.3), far.length ? range(far.map((x) => x.s), "panic") : "-");
  r.want("full panic as it gets near", full);
  if (full) { const x = a.filter((q) => q.t <= full.t + 600).pop(), d = nearest(full, x.list); r.must("within 5 tiles", d <= 6, `${f(d)} tiles away, read twice a second`); }
});
test("HFE6", "FEAR", ["roof"], ANGEL, (L, r) => {
  const c = L.mine("roof").slice(4), s = L.theirs("roof").slice(4), a = L.angels("roof").slice(4);
  r.want("read often enough, the player on the roof", c.length > 15 && c.every((x) => x.pz >= 0.98));
  r.want("it is awake and near", a.length && a.every((x) => x.list[0] && x.list[0].state !== "dormant") && nearest(c[c.length - 1], a[a.length - 1].list) <= 4.8, a.length ? `${a[a.length - 1].list[0]?.state}, ${f(nearest(c[c.length - 1], a[a.length - 1].list))} tiles` : "no Angel");
  r.must("no panic from it", [...c, ...s].every((x) => x.panic < 0.1), range([...c, ...s], "panic"));
  return MADE + ". The player one floor above it; below wasn't tried. The Angel was kept still by the test";
});
const trap = (L, ...ns) => L.angels(...ns).filter((x) => x.list.some((a) => a.trap !== "no")).length > 0;
test("HMR1", "MIRROR", ["beside", "beside_look"], ANGEL, (L, r) => {
  const a = L.angels("beside_look").pop(), one = a && a.list[0];
  r.want("it stands 3 to 5 tiles beside the mirror", one && one.x - 16 >= 3 && one.x - 16 <= 5 && one.y === 12, one ? `${one.x - 16} beside it` : "no Angel");
  r.must("not trapped", !trap(L, "beside", "beside_look") && !L.said(/trapped by a mirror/, "beside", "beside_look"));
  says(L, r, "want", "the log says why", /to the side \(at most 1\)/, "beside", "beside_look");
  return PUT + ", on a wall made for it, not in the church";
});
const caught = (L, r, n) => { const e = says(L, r, "want", "trapped", /trapped by a mirror/, n, n + "_after"), a = L.angels(n + "_after").pop(), one = a && a.list[0]; if (e) r.must("turned to the mirror", one && one.trap === "mirror", one ? `at ${one.x},${one.y}, facing ${one.face}; the mirror at 16,12` : "no Angel"); return one; };
test("HMR2", "MIRROR", ["front", "front_after"], ANGEL, (L, r) => {
  const one = caught(L, r, "front");
  if (one) { r.must("4 to 5 tiles out, 2 to 3 to the side", one.y - 11 >= 4 && one.y - 11 <= 5 && Math.abs(one.x - 16) >= 2 && Math.abs(one.x - 16) <= 3, `${one.y - 11} out, ${Math.abs(one.x - 16)} to the side`); r.must("it looks towards it", ["N", "W"].includes(one.face), one.face); }
  return PUT;
});
test("HMR3", "MIRROR", ["past", "past_after"], ANGEL, (L, r) => { const one = caught(L, r, "past"); if (one) r.must("within a tile of it", Math.abs(one.x - 16) <= 1 && one.y - 11 <= 2, `${one.x - 16} beside, ${one.y - 11} out`); return PUT; });
test("HMR4", "MIRROR", ["behind", "behind_look"], ANGEL, (L, r) => {
  const a = L.angels("behind_look").pop(), one = a && a.list[0];
  r.must("not trapped behind the wall", !trap(L, "behind", "behind_look") && !L.said(/trapped by a mirror/, "behind", "behind_look"));
  r.want("it got past the mirror", one && one.x <= 14 && one.y < 12, one ? `at ${one.x},${one.y}` : "no Angel");
  return PUT;
});
const places = (x) => x.list.map((a) => `${a.x},${a.y}`).join(" ");
test("HAP1", "PAIRS", ["pair", "pair_walk"], ANGEL, (L, r) => {
  says(L, r, "want", "they hold each other", /face each other .* hold each other/, "pair");
  const l = L.angels("pair_walk");
  r.want("read often enough", l.length >= 8 && l.every((x) => x.list.length === 2));
  r.must("the player walks off: neither moves", l.every((x) => places(x) === places(l[0]) && x.list.every((a) => a.trap === "angel" && a.form === "tile")), l.length ? places(l[l.length - 1]) : "-");
  return PUT + " in their menacing poses";
});
const loose = (n, what) => (L, r) => {
  const l = L.angels(n);
  r.want("both stood there in their poses", l.length && l.some((x) => x.list.length === 2 && x.list.every((a) => a.form === "tile" && /grab|kneel|reach|lunge|rising/.test(a.look))));
  r.must("not trapped", !trap(L, n, n + "_away", n + "_look") && !L.said(/hold each other \(|and hold each other/, n, n + "_away", n + "_look"), what);
  r.want("they keep coming", L.angels(n + "_away", n + "_look").some((x) => places(x) !== places(l[l.length - 1])));
  return PUT;
};
test("HAP2", "PAIRS", ["side", "side_away", "side_look"], ANGEL, loose("side", "side by side, both facing south"));
test("HAP9", "PAIRS", ["line", "line_away", "line_look"], ANGEL, loose("line", "one behind the other, both facing south"));
const hours = (l) => (l.length ? l[l.length - 1].s.hours - l[0].s.hours : 0), holding = (x) => x.list.length === 2 && x.list.every((a) => a.trap === "angel");
test("HAP13", "HOLD", ["held", "held_days", "held_still"], ANGEL, (L, r) => {
  says(L, r, "want", "held for good", /never break free/, "held");
  const l = L.angels("held_days", "held_still");
  r.want("2 in-game days pass", hours(l) >= 48, `${f(hours(l))} hours`);
  r.must("still held", l.every(holding), `${l.length} readings`);
  return PUT + ". The clock ran 200 times as fast";
});
test("HAP15", "HOLD", ["held", "held_days", "held_still", "held_change", "held_day", "held_free"], ANGEL, (L, r) => {
  const l = L.angels("held_change"), d = L.angels("held_day", "held_free"), free = d.find((x) => !holding(x)), from = l[0];
  r.want("held for over a day before the change", hours(L.angels("held_days")) > 24);
  r.must("still held right after the change", l.length > 5 && l.every(holding), `${l.length} readings`);
  r.want("they come free", free);
  if (free) { const h = free.s.hours - from.s.hours; r.must("one in-game day later", h >= 22 && h <= 27, `${f(h)} hours`); }
  return PUT + ". The clock ran 200 times as fast";
});
test("HLR2", "FAR", ["far_pair", "far_count", "far_away", "far_back", "far_count2"], ANGEL, (L, r) => {
  const n = (l) => L.server.find((e) => e.ev === "count" && e.label === l), a = n("before"), b = n("after");
  const pick = (x) => x && x.list.filter((q) => q.trap === "angel").map((q) => `${q.x},${q.y} ${q.look} ${q.face}`).join(" and ");
  const p = pick(L.angels("far_pair").pop()), q = pick(L.angels("far_count2").pop());
  r.want("trapped with menacing poses", p && / and /.test(p), p);
  r.must("same tiles, looks and facings", p === q, q || "none trapped");
  r.must("the same statues on the map", a && b && a.looks === b.looks, b ? b.looks : "not counted");
  says(L, r, "want", "loaded again, still trapped", /still trapped/, "far_away", "far_back");
  never(L, r, "no piece left over", /removed a leftover/, "far_away", "far_back", "far_count2");
  return PUT + ", trapped by each other. 380 tiles away for 14 s";
});
test("HWR4", "FAR", ["home_wake", "home_out", "home_look", "home_count", "home_away", "home_day", "home_slow", "home_back", "home_count2"], ANGEL, (L, r) => {
  const all = ["home_wake", "home_out", "home_look", "home_count", "home_away", "home_day", "home_slow", "home_back", "home_count2"];
  const n = (l) => L.server.find((e) => e.ev === "count" && e.label === l), a = n("out"), b = n("home");
  r.want("it was out, off its pedestal", a && a.statues === 3, a ? `${a.statues} statues with the trapped pair` : "not counted");
  says(L, r, "want", "it goes home after a day alone", /alone for 1 in-game day/, ...all);
  // the trapped pair comes free after a day too and may be home as well: then all three gravestones are whole
  r.must("its gravestone is whole again, no statue left where it was", b && (b.graves === 1 && b.statues === 2 || b.graves === 3 && b.statues === 0), b ? `${b.graves} gravestones, ${b.statues} statues; the other two Angels were the trapped pair` : "not counted");
  return "380 tiles away for 27 in-game hours, the clock 200 times as fast. Test forest, not a cemetery";
});
test("HGR1", "GRAB", ["grab", "landed", "return"], ANGEL, (L, r) => {
  says(L, r, "want", "sent off at the first try", /sent to .*\(try 1\)/, "grab");
  never(L, r, "it found a place to send them to", /no valid map square/, "grab");
  never(L, r, "no landing refused", /refused/, "grab", "landed");
  const x = L.mine("grab")[0], y = L.mine("landed").pop();
  r.want("the player landed far off", x && y && Math.hypot(x.x - y.x, x.y - y.y) > 40, x && y ? `${f(Math.hypot(x.x - y.x, x.y - y.y))} tiles away` : "-");
  return "Without drop-off zones. The glitch, the Angel screen and lying on the ground weren't judged";
});
test("HGB1", "GRAB", ["grab", "landed", "return", "walk", "hunted", "hunted_look"], ANGEL, (L, r) => {
  const e = says(L, r, "want", "the protection ends", /protection ended .* hunt them again/, "landed", "return", "walk");
  if (e) {
    const a = L.angels("landed", "return", "walk", "hunted", "hunted_look").filter((x) => x.t >= e.t && x.list.some((q) => q.state === "out"));
    r.want("another Angel was there", a.length > 1);
    const out = (x) => x.list.filter((q) => q.state === "out");
    r.must("it hunts the player again", a.some((x) => out(x).some((q) => out(a[0]).some((o) => o.id === q.id && Math.hypot(o.x - q.x, o.y - q.y) >= 1))), a.length ? `from ${places(a[0])} to ${places(a[a.length - 1])}` : "-");
  }
  return PUT;
});

// ---- item XP. FMG-RNGesus has to be under extraMods of config.json for this run only: { "id": "FMG_RNGesus", "folder": "D:/PZ Modding Projects/FMG-RNGesus/FMG_RNGesus" }
const ITEMS = { sandbox: { GraceSeconds: 0 } };
const gains = (L, a, b) => ["bat", "jacket"].map((k) => {
  const g = (l) => L.server.find((e) => e.ev === "itemxp" && e.label === l && e.item === k), p = g(a), q = g(b);
  if (!p || !q || p.there !== "true" || q.there !== "true") return null;
  return (q.lvl === p.lvl ? q.xp - p.xp : p.need - p.xp + q.xp) / p.need;
});
const gave = (r, what, g, want) => { r.want(what + ": both items read", g.every((x) => x !== null)); if (g.every((x) => x !== null)) r.must(`${what}: ${want * 100}% of what the level needs`, g.every((x) => Math.abs(x - want) < 0.02), g.map((x) => f(x * 100) + "%").join(" and ")); };
test("HIX1", "ITEMXP", ["xp_start", "kill", "xp_killed"], ITEMS, (L, r) => {
  says(L, r, "want", "the reward line", /Mimic killed: \+75% XP on \d+ item/, "kill", "kill_off");
  gave(r, "weapon and jacket", gains(L, "start", "killed"), 0.75);
  return "Killed by the test menu's command";
});
test("HIX2", "ITEMXP", ["xp_killed", "trap", "trap_after", "xp_trapped"], ITEMS, (L, r) => {
  says(L, r, "want", "the reward line", /Angel trapped: \+20% XP on \d+ item/, "trap", "trap_after");
  gave(r, "weapon and jacket", gains(L, "killed", "trapped"), 0.2);
  return PUT;
});
test("HIX3", "ITEMXP", ["xp_trapped", "take", "trap2", "trap2_after", "xp_again", "take2", "nextday", "trap3", "trap3_after", "xp_nextday"], ITEMS, (L, r) => {
  says(L, r, "want", "trapped again the same day", /trapped by a mirror/, "trap2", "trap2_after");
  gave(r, "same day", gains(L, "trapped", "again"), 0);
  says(L, r, "want", "trapped again a day later", /trapped by a mirror/, "trap3", "trap3_after");
  const g = gains(L, "again", "nextday");
  gave(r, "a day later, the weapon", [g[0]], 0.2);
  r.must("a day later, the jacket: at least that", g[1] >= 0.18, g[1] === null ? "not read" : f(g[1] * 100) + "%, FMG-RNGesus gives XP for the hours it was worn too");
  return PUT + ". The clock ran 200 times as fast";
});
return out;
};
