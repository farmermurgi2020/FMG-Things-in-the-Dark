// FMG Things in the Dark Workbench, Approvals tab (config.json "approvals"): three pages under one tab,
// Art (art.js), UI (ui.js) and Sounds (sounds.js). Verdicts from all go to docs/approvals.json (sounds.js saves them).
// handle() returns false for requests that aren't its own, so tools/workbench.js passes them on.
const fs = require("fs");
const path = require("path");

const WB = __dirname;
function fresh(file) {
  delete require.cache[require.resolve(file)];
  return require(file);
}

async function handle(req, res) {
  const url = decodeURIComponent(req.url.split("?")[0]);
  if (url === "/approvals/" || url === "/approvals") {
    res.writeHead(200, { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" });
    return res.end(fs.readFileSync(path.join(WB, "approvals.html")));
  }
  if (url === "/api/approvals/open") {   // how many items still wait for the owner, per page
    const read = (f) => { try { return JSON.parse(fs.readFileSync(f, "utf8")); } catch { return {}; } };
    const marks = read(path.join(WB, "..", "..", "docs", "approvals.json"));
    const open = (list) => list.filter((i) => !i.later && !(marks[i.id] || {}).verdict).length;
    const all = (f, key) => (read(path.join(WB, f)).groups || []).flatMap((g) => g[key]);
    res.writeHead(200, { "Content-Type": "application/json", "Cache-Control": "no-store" });
    return res.end(JSON.stringify({ art: open(all("art.json", "items")), ui: open(read(path.join(WB, "ui.json")).items || []), sounds: open((read(path.join(WB, "sounds.json")).groups || []).filter((g) => !g.pick || !g.sounds.some((s) => (marks[s.id] || {}).verdict === "keep")).flatMap((g) => g.sounds)) }));
  }
  for (const m of ["art.js", "ui.js", "sounds.js"]) {
    const done = await fresh(path.join(WB, m)).handle(req, res);
    if (done !== false) return;
  }
  return false;
}

module.exports = { handle };
