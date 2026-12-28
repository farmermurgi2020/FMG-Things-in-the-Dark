// FMG Things in the Dark Workbench, Sounds tab (the mod's own approvals page; config.json "approvals").
// Every clip the mod ships (FMGThingsInTheDark/common/media/sound) with when it plays, keep / redo + note
// (sounds.html + sounds.json; verdicts to docs/approvals.json, git-ignored). Loaded fresh on every request.
// handle() returns false for requests that aren't its own, so tools/workbench.js passes them on.
const fs = require("fs");
const path = require("path");

const WB = __dirname;
const ROOT = path.join(WB, "..", "..");
const SOUND_DIR = path.join(ROOT, "FMGThingsInTheDark", "common", "media", "sound");
const DRAFT_DIR = path.join(ROOT, "content", "cuts", "mimic");   // options to choose from, not in the mod
const where = (name) => [SOUND_DIR, DRAFT_DIR].map((d) => path.join(d, name)).find((f) => fs.existsSync(f)) || path.join(SOUND_DIR, name);
const APPROVALS = path.join(ROOT, "docs", "approvals.json");
const log = (...a) => console.log("[workbench sounds]", ...a);

function readJson(file, fallback) {
  try { return JSON.parse(fs.readFileSync(file, "utf8")); } catch { return fallback; }
}
function send(res, code, type, body) {
  res.writeHead(code, { "Content-Type": type, "Cache-Control": "no-store" });
  res.end(body);
}
function body(req) {
  return new Promise((ok, bad) => {
    let d = "";
    req.on("data", (c) => { d += c; if (d.length > 1e6) req.destroy(); });
    req.on("end", () => { try { ok(JSON.parse(d || "{}")); } catch (e) { bad(e); } });
  });
}

async function handle(req, res) {
  const url = decodeURIComponent(req.url.split("?")[0]);
  if (url === "/sounds/" || url === "/sounds") return send(res, 200, "text/html; charset=utf-8", fs.readFileSync(path.join(WB, "sounds.html")));
  if (url === "/api/sounds") {
    const list = readJson(path.join(WB, "sounds.json"), { groups: [] });
    for (const g of list.groups) for (const s of g.sounds) {
      try { s.bytes = fs.statSync(where(s.file)).size; } catch { s.missing = true; }
    }
    return send(res, 200, "application/json", JSON.stringify({ ...list, approvals: readJson(APPROVALS, {}) }));
  }
  if (url.startsWith("/snd/")) {
    const name = path.basename(url.slice(5));   // basename: nothing outside the sound folder
    if (!/^[\w.-]+\.ogg$/.test(name)) return send(res, 404, "text/plain", "not a clip");
    const clip = fs.readFileSync(where(name)), part = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range || "");
    // the player's slider asks for a part of the clip; without this it can't jump
    const head = { "Content-Type": "audio/ogg", "Cache-Control": "no-store", "Accept-Ranges": "bytes" };
    if (!part || (!part[1] && !part[2])) { res.writeHead(200, { ...head, "Content-Length": clip.length }); return res.end(clip); }
    const from = part[1] ? Number(part[1]) : Math.max(0, clip.length - Number(part[2]));
    const to = part[1] && part[2] ? Math.min(Number(part[2]), clip.length - 1) : clip.length - 1;
    if (from > to) { res.writeHead(416, { ...head, "Content-Range": "bytes */" + clip.length }); return res.end(); }
    res.writeHead(206, { ...head, "Content-Range": `bytes ${from}-${to}/${clip.length}`, "Content-Length": to - from + 1 });
    return res.end(clip.subarray(from, to + 1));
  }
  if (url === "/api/approvals" && req.method === "POST") {
    const { key, verdict, note } = await body(req);
    if (typeof key !== "string" || key.length > 200) return send(res, 400, "text/plain", "bad key");
    const a = readJson(APPROVALS, {});
    const v = ["keep", "redo", ""].includes(verdict) ? verdict : "";
    const n = typeof note === "string" ? note : "";
    if (!v && !n.trim()) delete a[key];
    else a[key] = { verdict: v, note: n, at: new Date().toISOString() };
    fs.writeFileSync(APPROVALS, JSON.stringify(a, null, 2) + "\n");
    log(v || "note", "-", key);
    return send(res, 200, "application/json", "{}");
  }
  return false;
}

module.exports = { handle };
