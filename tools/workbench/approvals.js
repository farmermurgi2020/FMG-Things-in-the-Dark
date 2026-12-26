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
  for (const m of ["art.js", "ui.js", "sounds.js"]) {
    const done = await fresh(path.join(WB, m)).handle(req, res);
    if (done !== false) return;
  }
  return false;
}

module.exports = { handle };
