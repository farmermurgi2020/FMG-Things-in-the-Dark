// Draws the Mimic's struggle button and ring (approved 2026-12-26, "ui-struggle-C3-stone") as pictures for the game, straight from
// the draft's own drawing code in tools/workbench/ui.html, so the two can't differ. White parts get their colour in the game.
//   node tools/make-mimic-probe-struggle.js            writes 42/media/textures/fmg_titd_mimicprobe_struggle/<size>/*.png
//   node tools/make-mimic-probe-struggle.js --remove   takes them out again (before a Workshop upload)
// Needs Microsoft Edge (headless). Two sizes: 100 (up to about 1300 pixels screen height) and 150.
const fs = require("fs"), path = require("path"), zlib = require("zlib"), os = require("os");
const { execFileSync } = require("child_process");
const ROOT = path.join(__dirname, "..");
const OUT = path.join(ROOT, "FMGThingsInTheDark", "42", "media", "textures", "fmg_titd_mimicprobe_struggle");
fs.rmSync(OUT, { recursive: true, force: true });
if (process.argv.includes("--remove")) { console.log("struggle pictures removed"); process.exit(0); }

const html = fs.readFileSync(path.join(__dirname, "workbench", "ui.html"), "utf8").replace(/\r\n/g, "\n");
const between = (a, b) => { const i = html.indexOf(a), j = html.indexOf(b, i); if (i < 0 || j < 0) throw new Error("ui.html changed: " + a); return html.slice(i, j); };
const defs = between('<svg width="0"', "<script>");
const code = between("const pts=", "const LOOKS=");

// Every picture: name, place on the sheet, size.
const LAYERS = ["shadow", "under", "base", "loose", "light", "label"], W = 2400, H = 1620;
function sheet(s) {
  const cells = [], add = (name, x, y, w, h) => cells.push({ name, x, y, w: Math.round(w), h: Math.round(h) });
  for (let k = 0; k < 3; k++) LAYERS.forEach((l, i) => add("key" + k + "_" + l, i * 240 * s, k * 200 * s, 240 * s, 200 * s));
  const y = 600 * s;
  add("ring", 0, y, 330 * s, 330 * s); add("cracks", 330 * s, y, 330 * s, 330 * s);
  for (let i = 0; i < 24; i++) { add("fill" + i, i * 64 * s, y + 330 * s, 64 * s, 64 * s); add("light" + i, i * 64 * s, y + 394 * s, 64 * s, 64 * s); }
  if (s === 1) add("edge", 1700, 100, 480, 270);
  for (const a of cells) for (const b of cells) if (a !== b && a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h) throw new Error(a.name + " overlaps " + b.name);
  return cells;
}

// Runs in the page: puts each picture in its cell.
function draw(cells, s) {
  const NSVG = "http://www.w3.org/2000/svg", white = (t) => t.replace(/hsl\(var\(--h\)[^)]*\)/g, "#fff");
  const cell = (c, box, inner) => {
    const e = document.createElementNS(NSVG, "svg");
    e.setAttribute("viewBox", box); e.setAttribute("width", c.w); e.setAttribute("height", c.h);
    e.style.cssText = "position:absolute;overflow:hidden;left:" + c.x + "px;top:" + c.y + "px"; e.innerHTML = inner; document.body.appendChild(e); return e;
  };
  for (const c of cells) {
    let m;
    if ((m = /^key(\d)_(\w+)$/.exec(c.name))) {
      const k = +m[1], layer = m[2], e = cell(c, "0 0 240 200", white(stone(k, "u" + c.name)));
      const root = e.querySelector("g"), [shadow, under, face] = root.children, f = [...face.children];
      const half = f.slice(7).find((p) => /fill/.test(p.getAttribute("style") || ""));
      const want = { shadow: [shadow], under: [under], base: [face, f[0], f[1], f[2], f[5]], loose: [face, f[3]], light: [face, f[4], f[6], half], label: [face, ...f.slice(7).filter((p) => p !== half)] }[layer].filter(Boolean);
      for (const p of [shadow, under, face, ...f]) if (!want.includes(p)) p.remove();
      if (layer === "light") {   // the glow lies under the dark crack: cut the crack out of it
        const d = f[5].getAttribute("d"), id = "m" + c.name;
        root.insertAdjacentHTML("afterbegin", '<mask id="' + id + '" maskUnits="userSpaceOnUse" x="0" y="0" width="240" height="200"><rect width="240" height="200" fill="#fff"/><path d="' + d + '" fill="none" stroke="#000" stroke-width="4.2" stroke-linejoin="bevel"/></mask>');
        f[4].setAttribute("mask", "url(#" + id + ")");
      }
    } else if (c.name === "ring" || c.name === "cracks") {
      const e = cell(c, "-165 -165 330 330", ringOf()), g = [...e.children];
      if (c.name === "ring") { g[2].remove(); g[3].remove(); } else { g[0].remove(); g[1].remove(); g[2].remove(); }
    } else if ((m = /^(fill|light)(\d+)$/.exec(c.name))) {
      const i = +m[2], a = i * 2 * Math.PI / 24, at = (v) => Math.round((v - 32) * s) / s;
      const e = cell(c, at(132 * Math.sin(a)) + " " + at(-132 * Math.cos(a)) + " 64 64", ringOf()), g = [...e.children];
      const poly = g[2].children[i].getAttribute("points"), crack = g[3].children[i].querySelector("path").getAttribute("d");
      e.innerHTML = m[1] === "fill" ? '<polygon points="' + poly + '" fill="#fff"/>'
        : '<polygon points="' + poly + '" fill="#fff" filter="url(#outside)"/><polygon points="' + poly + '" fill="none" stroke="#fff" stroke-width="1.1"/>' +
          '<path d="' + crack + '" fill="none" stroke="#fff" stroke-opacity=".45" stroke-width="5" stroke-linejoin="bevel"/><path d="' + crack + '" fill="none" stroke="#fff" stroke-width="1.3" stroke-linejoin="bevel"/>';
    } else {
      const e = document.createElement("div");
      e.style.cssText = "position:absolute;box-shadow:inset 0 0 92px 23px #fff;left:" + c.x + "px;top:" + c.y + "px;width:" + c.w + "px;height:" + c.h + "px"; document.body.appendChild(e);
    }
  }
}

function readPng(buf) {
  let o = 8, w = 0, h = 0, bpp = 4; const idat = [];
  while (o < buf.length) {
    const len = buf.readUInt32BE(o), type = buf.toString("latin1", o + 4, o + 8), d = buf.subarray(o + 8, o + 8 + len);
    if (type === "IHDR") { w = d.readUInt32BE(0); h = d.readUInt32BE(4); if (d[8] !== 8 || d[9] !== 6) throw new Error("Edge gave a picture without transparency"); }
    if (type === "IDAT") idat.push(d);
    o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat)), px = Buffer.alloc(w * h * 4), st = w * 4;
  for (let y = 0; y < h; y++) for (let x = 0, t = raw[y * (st + 1)]; x < st; x++) {
    const a = x >= bpp ? px[y * st + x - bpp] : 0, b = y ? px[(y - 1) * st + x] : 0, c = x >= bpp && y ? px[(y - 1) * st + x - bpp] : 0;
    let p = 0;
    if (t === 1) p = a; else if (t === 2) p = b; else if (t === 3) p = (a + b) >> 1;
    else if (t === 4) { const pa = Math.abs(b - c), pb = Math.abs(a - c), pc = Math.abs(a + b - 2 * c); p = pa <= pb && pa <= pc ? a : pb <= pc ? b : c; }
    px[y * st + x] = (raw[y * (st + 1) + 1 + x] + p) & 255;
  }
  return { w, h, px };
}
const crcT = Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
const crc = (b) => { let c = ~0; for (const v of b) c = crcT[(c ^ v) & 255] ^ (c >>> 8); return ~c >>> 0; };
function writePng(file, img, c, tint) {
  const raw = Buffer.alloc((c.w * 4 + 1) * c.h); let solid = 0;
  for (let y = 0; y < c.h; y++) for (let x = 0; x < c.w; x++) {
    const i = ((c.y + y) * img.w + c.x + x) * 4, o = y * (c.w * 4 + 1) + 1 + x * 4;
    img.px.copy(raw, o, i, i + 4); if (img.px[i + 3]) solid++;
    if (tint) raw.fill(255, o, o + 3);     // white all over, or soft edges would turn dark in the game
  }
  if (!solid) throw new Error(path.basename(file) + " came out empty");
  const chunk = (t, d) => { const b = Buffer.concat([Buffer.from(t), d]), l = Buffer.alloc(4), e = Buffer.alloc(4); l.writeUInt32BE(d.length); e.writeUInt32BE(crc(b)); return Buffer.concat([l, b, e]); };
  const ih = Buffer.alloc(13); ih.writeUInt32BE(c.w, 0); ih.writeUInt32BE(c.h, 4); ih[8] = 8; ih[9] = 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from("89504e470d0a1a0a", "hex"), chunk("IHDR", ih), chunk("IDAT", zlib.deflateSync(raw, { level: 9 })), chunk("IEND", Buffer.alloc(0))]));
}

const EDGE = ["C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe", "C:/Program Files/Microsoft/Edge/Application/msedge.exe"].find((f) => fs.existsSync(f));
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "fmg-struggle-"));
let total = 0, bytes = 0;
for (const s of [1, 1.5]) {
  const cells = sheet(s), page = path.join(tmp, "p" + s + ".html"), shot = path.join(tmp, "p" + s + ".png");
  fs.writeFileSync(page, '<!doctype html><meta charset="utf-8"><style>body{margin:0;background:transparent}.cracks path{fill:none}.cracks .wide,.cracks .hot{stroke:none}.cracks .dark{stroke:#0d0706;stroke-width:3;stroke-linejoin:bevel}</style>' + defs +
    '<svg width="0" height="0" style="position:absolute"><filter id="outside" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur in="SourceAlpha" stdDeviation="4" result="b"/><feFlood flood-color="#fff" flood-opacity=".75"/><feComposite in2="b" operator="in"/><feComposite in2="SourceAlpha" operator="out"/></filter></svg>' +
    '<script>const N=24,NAMES=["SPACE","LEFT","RIGHT"];' + code + "(" + draw + ")(" + JSON.stringify(cells) + "," + s + ")</script>");
  execFileSync(EDGE, ["--headless=new", "--disable-gpu", "--hide-scrollbars", "--default-background-color=00000000", "--user-data-dir=" + path.join(tmp, "edge" + s), "--window-size=" + W + "," + H, "--screenshot=" + shot, "file:///" + page.replace(/\\/g, "/")], { stdio: "ignore", timeout: 60000 });
  const img = readPng(fs.readFileSync(shot)), dir = path.join(OUT, String(s * 100));
  fs.mkdirSync(dir, { recursive: true });
  for (const c of cells) { const f = path.join(dir, c.name + ".png"); writePng(f, img, c, /_(under|light)$|^fill|^light|^edge/.test(c.name)); total++; bytes += fs.statSync(f).size; }
}
try { fs.rmSync(tmp, { recursive: true, force: true }); } catch { /* Edge may still hold it for a moment */ }
console.log(total + " struggle pictures written, " + Math.round(bytes / 1024) + " KB");
