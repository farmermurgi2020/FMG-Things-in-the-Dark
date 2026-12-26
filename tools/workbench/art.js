// FMG Things in the Dark Workbench, Art page (inside the Approvals tab): RM-8 sprites and 3D model renders next to
// the vanilla gravestone, keep / redo + note (art.html + art.json; verdicts saved by sounds.js to docs/approvals.json).
// Pictures are read from content/sprites (git-ignored; written by tools/angel_sprites.py in Blender).
// handle() returns false for requests that aren't its own.
const fs = require("fs");
const path = require("path");

const WB = __dirname;
const ROOT = path.join(WB, "..", "..");
const ART_DIR = path.join(ROOT, "content", "sprites");
const APPROVALS = path.join(ROOT, "docs", "approvals.json");

function readJson(file, fallback) {
  try { return JSON.parse(fs.readFileSync(file, "utf8")); } catch { return fallback; }
}
function send(res, code, type, body) {
  res.writeHead(code, { "Content-Type": type, "Cache-Control": "no-store" });
  res.end(body);
}

async function handle(req, res) {
  const url = decodeURIComponent(req.url.split("?")[0]);
  if (url === "/art/" || url === "/art") return send(res, 200, "text/html; charset=utf-8", fs.readFileSync(path.join(WB, "art.html")));
  if (url === "/api/art") {
    const list = readJson(path.join(WB, "art.json"), { groups: [] });
    for (const g of list.groups) for (const it of g.items) {
      it.files = {};
      // plain pictures side by side, not a tile's four facings: [{ label, file }]
      if (it.pictures) it.files.pictures = it.pictures.map(p => {
        try { return { label: p.label, rel: p.file, t: Math.round(fs.statSync(path.join(ART_DIR, p.file)).mtimeMs) }; } catch { return { label: p.label }; }
      });
      for (const key of ["images", "compare"]) {
        if (!it[key]) continue;
        it.files[key] = {};
        for (const f of "SENW") {
          const rel = it[key].replace("{F}", f);
          try { it.files[key][f] = { rel, t: Math.round(fs.statSync(path.join(ART_DIR, rel)).mtimeMs) }; } catch { /* missing */ }
        }
      }
    }
    return send(res, 200, "application/json", JSON.stringify({ ...list, approvals: readJson(APPROVALS, {}) }));
  }
  if (url.startsWith("/art-img/")) {
    const rel = url.slice(9);
    if (!/^(3d\/)?[\w-]+\.png$/.test(rel)) return send(res, 404, "text/plain", "not a picture");   // nothing outside content/sprites
    try { return send(res, 200, "image/png", fs.readFileSync(path.join(ART_DIR, rel))); }
    catch { return send(res, 404, "text/plain", "missing"); }
  }
  return false;
}

module.exports = { handle };
