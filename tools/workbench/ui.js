// FMG Things in the Dark Workbench, UI page: playable drafts of screen elements (ui.html, list in ui.json), keep / redo + note.
// Verdicts are saved by sounds.js (/api/approvals, docs/approvals.json) under keys starting with "ui-".
const fs = require("fs");
const path = require("path");
const APPROVALS = path.join(__dirname, "..", "..", "docs", "approvals.json");

async function handle(req, res) {
  const url = decodeURIComponent(req.url.split("?")[0]);
  if (url === "/ui/" || url === "/ui") {
    res.writeHead(200, { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" });
    return res.end(fs.readFileSync(path.join(__dirname, "ui.html")));
  }
  if (url === "/api/ui") {
    let a = { ...JSON.parse(fs.readFileSync(path.join(__dirname, "ui.json"), "utf8")), approvals: {} };
    try { a.approvals = JSON.parse(fs.readFileSync(APPROVALS, "utf8")); } catch { /* none yet */ }
    res.writeHead(200, { "Content-Type": "application/json", "Cache-Control": "no-store" });
    return res.end(JSON.stringify(a));
  }
  return false;
}

module.exports = { handle };
