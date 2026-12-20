// FMG Workbench server. SHARED COPY from the pz-b42-modding skill (scripts/workbench/workbench.js): edit it there, then
// run scripts/workbench/setup.js on each mod. Laid out like the FMG-RNGesus Workbench (2026-11-25).
//   node tools/workbench.js        (or double-click tools/workbench.cmd)
// Settings per mod in tools/workbench/config.json:
//   { "title": "FMG Things in the Dark Workbench", "port": 4322,
//     "approvals": { "label": "Sounds", "path": "/sounds/", "module": "sounds.js" } }   (approvals optional)
// Tabs (tools/workbench/shell.html):
//   <approvals>    the mod's own approvals page, served by tools/workbench/<module> (handle(req, res) returns false
//                  when a request isn't its own; it runs after the test routes, so it may also answer everything
//                  else). Left out when config.json has no "approvals".
//   Tests Pending  the open tests from docs/TEST-PLAN.md (tools/workbench/tests.js; marks to docs/test-results.json)
//   Test History   one line per closed test batch (docs/test-history.json)
// Only this PC can reach it (127.0.0.1). Route modules load fresh on every request: no restart after a change.
const http = require("http");
const fs = require("fs");
const path = require("path");
const { exec } = require("child_process");

const WB = path.join(__dirname, "workbench");
const ROOT = path.join(__dirname, "..");
const HISTORY = path.join(ROOT, "docs", "test-history.json");
const log = (...a) => console.log("[workbench]", ...a);

function readJson(file, fallback) {
  try { return JSON.parse(fs.readFileSync(file, "utf8")); } catch { return fallback; }
}
const config = () => readJson(path.join(WB, "config.json"), {});
function fresh(file) {
  delete require.cache[require.resolve(file)];
  return require(file);
}
function send(res, code, type, body) {
  res.writeHead(code, { "Content-Type": type, "Cache-Control": "no-store" });
  res.end(body);
}
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));

const server = http.createServer(async (req, res) => {
  const url = req.url.split("?")[0];
  try {
    const cfg = config();
    if (url === "/") {
      const a = cfg.approvals || {};
      const page = fs.readFileSync(path.join(WB, "shell.html"), "utf8")
        .split("{{TITLE}}").join(esc(cfg.title || "FMG Workbench"))
        .split("{{APPROVALS_LABEL}}").join(esc(a.label || ""))
        .split("{{APPROVALS_PATH}}").join(esc(a.path || ""));
      return send(res, 200, "text/html; charset=utf-8", page);
    }
    if (url === "/api/history") return send(res, 200, "application/json", JSON.stringify(readJson(HISTORY, { batches: [] })));
    const handled = await fresh(path.join(WB, "tests.js")).handle(req, res);   // /tests/, /api/plan, /api/result
    if (handled !== false) return;
    // the approvals module goes last, so it may answer every other path (RNGesus's FX board does)
    if (cfg.approvals && cfg.approvals.module) {
      const done = await fresh(path.join(WB, path.basename(cfg.approvals.module))).handle(req, res);
      if (done !== false) return;
    }
    send(res, 404, "text/plain", "not found");
  } catch (e) {
    log("error:", e.message);
    if (!res.headersSent) send(res, 500, "text/plain; charset=utf-8", "Workbench error: " + e.message);
  }
});

const PORT = +process.env.WORKBENCH_PORT || config().port || 4330;
server.listen(PORT, "127.0.0.1", () => {
  const u = `http://127.0.0.1:${PORT}`;
  log(`${config().title || "Workbench"} running at ${u} (Ctrl+C to stop)`);
  if (!process.env.WORKBENCH_NO_OPEN) exec(`start "" "${u}"`);
}).on("error", (e) => {
  if (e.code === "EADDRINUSE") log(`port ${PORT} is busy: this Workbench (or another tool) is already running. Open http://127.0.0.1:${PORT}`);
  else log("error:", e.message);
});
