// FMG Things in the Dark Workbench: sound approvals and tests, laid out like the FMG-RNGesus Workbench (2026-12-19).
//   node tools/workbench.js        (or double-click tools/workbench.cmd)
// Opens http://127.0.0.1:4322 in the browser. Only this PC can reach it. Tabs (tools/workbench/shell.html):
//   Sounds         every clip the mod ships (FMGThingsInTheDark/common/media/sound), when it plays, keep / redo + note
//                  (tools/workbench/sounds.html + sounds.json; verdicts to docs/approvals.json, git-ignored)
//   Tests Pending  the open tests from docs/TEST-PLAN.md (tools/workbench/tests.js; results to docs/test-results.json,
//                  git-ignored)
//   Test History   one line per closed test batch (docs/test-history.json)
// tests.js is loaded fresh on every request, so a Workbench left running picks up changes without a restart.
// Ports: RNGesus 4317, Server Management 4321, Things in the Dark 4322.
const http = require("http");
const fs = require("fs");
const path = require("path");
const { exec } = require("child_process");

const PORT = +process.env.WORKBENCH_PORT || 4322;
const ROOT = path.join(__dirname, "..");
const WB = path.join(__dirname, "workbench");
const SOUND_DIR = path.join(ROOT, "FMGThingsInTheDark", "common", "media", "sound");
const HISTORY = path.join(ROOT, "docs", "test-history.json");
const APPROVALS = path.join(ROOT, "docs", "approvals.json");
const log = (...a) => console.log("[workbench]", ...a);

function fresh(file) {
  delete require.cache[require.resolve(file)];
  return require(file);
}
function send(res, code, type, body) {
  res.writeHead(code, { "Content-Type": type, "Cache-Control": "no-store" });
  res.end(body);
}
function readJson(file, fallback) {
  try { return JSON.parse(fs.readFileSync(file, "utf8")); } catch { return fallback; }
}
function body(req) {
  return new Promise((ok, bad) => {
    let d = "";
    req.on("data", (c) => { d += c; if (d.length > 1e6) req.destroy(); });
    req.on("end", () => { try { ok(JSON.parse(d || "{}")); } catch (e) { bad(e); } });
  });
}

const server = http.createServer(async (req, res) => {
  const url = decodeURIComponent(req.url.split("?")[0]);
  try {
    if (url === "/") return send(res, 200, "text/html; charset=utf-8", fs.readFileSync(path.join(WB, "shell.html")));
    if (url === "/sounds/" || url === "/sounds") return send(res, 200, "text/html; charset=utf-8", fs.readFileSync(path.join(WB, "sounds.html")));
    if (url === "/api/sounds") {
      const list = readJson(path.join(WB, "sounds.json"), { groups: [] });
      for (const g of list.groups) for (const s of g.sounds) {
        try { s.bytes = fs.statSync(path.join(SOUND_DIR, s.file)).size; } catch { s.missing = true; }
      }
      return send(res, 200, "application/json", JSON.stringify({ ...list, approvals: readJson(APPROVALS, {}) }));
    }
    if (url.startsWith("/snd/")) {
      const name = path.basename(url.slice(5));   // basename: nothing outside the sound folder
      if (!/^[\w.-]+\.ogg$/.test(name)) return send(res, 404, "text/plain", "not a clip");
      return send(res, 200, "audio/ogg", fs.readFileSync(path.join(SOUND_DIR, name)));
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
      log("sound", v || "note", "-", key);
      return send(res, 200, "application/json", "{}");
    }
    if (url === "/api/history") return send(res, 200, "application/json", JSON.stringify(readJson(HISTORY, { batches: [] })));
    const handled = await fresh(path.join(WB, "tests.js")).handle(req, res);   // /tests/, /api/plan, /api/result
    if (handled === false) send(res, 404, "text/plain", "not found");
  } catch (e) {
    log("error:", e.message);
    if (!res.headersSent) send(res, 500, "text/plain; charset=utf-8", "Workbench error: " + e.message);
  }
});

server.listen(PORT, "127.0.0.1", () => {
  const u = `http://127.0.0.1:${PORT}`;
  log(`running at ${u} (Ctrl+C to stop)`);
  if (!process.env.WORKBENCH_NO_OPEN) exec(`start "" "${u}"`);
}).on("error", (e) => {
  if (e.code === "EADDRINUSE") log(`port ${PORT} is busy: this Workbench is already running. Open http://127.0.0.1:${PORT}`);
  else log("error:", e.message);
});
