// Entity data sheets for the Workshop page (owner, 2026-12-25): one 1920x1080 JPEG per entity.
//   node tools/datasheet/build.js        -> content/Image/out/datasheet_<id>.jpg
// Pictures come from content/ (git-ignored): the owner's reference picture and the in-game sprites. Needs Edge and ffmpeg.
// Keep hints vague: players should find the full way to trap an entity themselves.
const fs = require("fs"), path = require("path"), { execFileSync } = require("child_process");
const { pathToFileURL } = require("url");
const ROOT = path.join(__dirname, "..", ".."), OUT = path.join(ROOT, "content", "Image", "out");
const FONTS = path.join(ROOT, "..", "FMG-ServerManagmentTool", "java", "res", "fonts");
const EDGE = "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe";
const u = (...p) => pathToFileURL(path.join(...p)).href;

const ENTITIES = [{
  id: "weeping_angel", no: "001", name: "Weeping Angel", origin: "Doctor Who (BBC)",
  gif: "Weeping Angel GIF.gif", gifTime: null, gifFrame: 14,
  sprites: ["calm_S", "pose_reach_S", "pose_lunge_E"],
  purpose: "Hunts the closest survivor to drain their life force. One touch, and the victim is left stranded far from home, starving and parched.",
  behaviour: "Exists in a quantum-locked state. While anyone is looking at it, it is nothing but stone. The moment nobody is, it moves.",
  contain: "Cannot be killed. Suggested method: <b>trap it</b>.",
  hint: "They can't move when they are being looked at.",
}, {
  id: "mimic", no: "002", name: "The Mimic", origin: "The Mandela Catalogue",
  // the owner's picture as a camera feed (cctv.py) and the game's model drawn with its shader (tools/sim/shade.sh <png>)
  still: ["Image/mimic_cctv.png", "null"], cam: ["CAM 02", "03:12:47 AM"], model: "Image/mimic_shade.png",
  purpose: "Chooses one survivor and haunts them, night after night, until it can take their place.",
  behaviour: "It begins outside, in the dark. Each time you let it, it comes a little closer. When it is done learning, it looks exactly like you.",
  contain: "Can be killed, but not by just anyone. Suggested method: <b>face it yourself</b>.",
  hint: "Not everything that knocks is a visitor.",
}];

function html(e, ref) {
  return `<!doctype html><meta charset="utf-8"><style>
@font-face{font-family:Anton;src:url("${u(FONTS, "Anton-Regular.ttf")}")}
@font-face{font-family:Oswald;src:url("${u(FONTS, "Oswald-Medium.ttf")}")}
@font-face{font-family:Inter;src:url("${u(FONTS, "Inter-Medium.ttf")}")}
*{box-sizing:border-box;margin:0}
body{width:1920px;height:1080px;overflow:hidden;background:#0b0f15;color:#e6e2d6;font:33px/1.42 Inter}
.sheet{position:absolute;inset:20px;border:6px solid #4c4f49;outline:4px solid #1a0d0c;background:#10151d;padding:38px 48px;display:grid;
 grid-template-columns:790px 1fr;grid-template-rows:auto 1fr;gap:28px 52px}
header{grid-column:1/3;display:flex;justify-content:space-between;align-items:flex-end;border-bottom:4px solid #8e1b1f;padding-bottom:18px}
h1{font:108px/1 Anton;letter-spacing:2px;text-transform:uppercase;color:#efe9da}
.k{font:30px/1.3 Oswald;letter-spacing:2px;text-transform:uppercase;color:#9fb0c6}
.no{text-align:right}.no b{display:block;font:58px/1.1 Anton;color:#d4252b}
.pics{display:grid;grid-template-rows:1fr 1fr;gap:24px;min-height:0}
figure{position:relative;border:4px solid #39424f;overflow:hidden;min-height:0;background:#05070a}
figcaption{position:absolute;left:0;top:0;background:#8e1b1f;color:#fff;font:26px/1 Oswald;letter-spacing:2px;text-transform:uppercase;padding:9px 16px 11px}
.ref{width:100%;height:100%;object-fit:cover;object-position:50% 35%;display:block}
.cam{position:absolute;left:18px;right:18px;bottom:12px;display:flex;justify-content:space-between;font:700 25px/1 Consolas,monospace;color:#e4e8f2;opacity:.85;text-shadow:2px 2px 0 #000}
.game{background:linear-gradient(#0c121c,#26364a 62%,#33475d 80%,#151b1a 81%,#0c100f)}
.row{position:absolute;inset:0;display:flex;justify-content:space-evenly;align-items:flex-end;padding:0 10px 16px 60px}
.row canvas{image-rendering:pixelated;filter:drop-shadow(0 0 3px #000) drop-shadow(0 6px 6px #000)}
.info{display:flex;flex-direction:column;justify-content:space-between;min-height:0}
h2{font:34px/1.2 Oswald;letter-spacing:3px;text-transform:uppercase;color:#d8474b;margin-bottom:8px}
.hint{border:4px solid #8e1b1f;background:#1b1216;padding:22px 28px}.hint p{font-size:36px;color:#fff}
</style><div class="sheet"><header><div><div class="k">Entity name</div><h1>${e.name}</h1></div>
<div class="no"><b>Entity ${e.no}</b><span class="k">Origin: ${e.origin}</span></div></header>
<div class="pics"><figure><img class="ref" src="${pathToFileURL(ref).href}">${e.cam ? `<div class="cam"><span>${e.cam[0]}</span><span>${e.cam[1]}</span></div>` : ""}<figcaption>On record</figcaption></figure>
<figure class="game">${e.model ? e.views : '<div class="row"></div>'}<figcaption>In game</figcaption></figure></div>
<div class="info"><section><h2>Purpose</h2><p>${e.purpose}</p></section><section><h2>Behaviour</h2><p>${e.behaviour}</p></section>
<section><h2>Containing method</h2><p>${e.contain}</p></section><section class="hint"><h2>Hint</h2><p>${e.hint}</p></section></div></div>
<script>
// crop each sprite to its own box, twice its size
const list=${JSON.stringify((e.sprites || []).map((s) => "data:image/png;base64," + fs.readFileSync(path.join(ROOT, "content", "sprites", s + ".png")).toString("base64")))};
list.forEach((src,i)=>{const c=document.createElement("canvas");document.querySelector(".row").append(c);const im=new Image();im.onload=()=>{
 const t=document.createElement("canvas");t.width=im.width;t.height=im.height;const x=t.getContext("2d");x.drawImage(im,0,0);const d=x.getImageData(0,0,im.width,im.height).data;
 let a=1e9,b=1e9,m=0,n=0;for(let y=0;y<im.height;y++)for(let q=0;q<im.width;q++)if(d[(y*im.width+q)*4+3]>40){a=Math.min(a,q);m=Math.max(m,q);b=Math.min(b,y);n=Math.max(n,y)}
 c.width=m-a+1;c.height=n-b+1;c.getContext("2d").drawImage(im,-a,-b);c.style.width=c.width*2+"px"};im.src=src});
</script>`;
}

fs.mkdirSync(OUT, { recursive: true });
for (const e of ENTITIES) {
  const ref = path.join(OUT, e.id + "_ref.png"), page = path.join(OUT, e.id + ".html"), png = path.join(OUT, e.id + ".png");
  if (e.still) execFileSync("ffmpeg", ["-v", "error", "-y", "-i", path.join(ROOT, "content", e.still[0]), "-vf", e.still[1], "-frames:v", "1", ref]);
  else execFileSync("ffmpeg", ["-v", "error", "-y", "-i", path.join(ROOT, "content", "Image", e.gif), "-vf", `select=eq(n\\,${e.gifFrame})`, "-frames:v", "1", ref]);
  // the middle row of the model picture is dusk: the 3rd and 5th figure, walking and running
  if (e.model) e.views = `<div style="position:absolute;inset:0;display:flex;background:#33383b">${[1040, 2080].map((x) =>
    `<div style="flex:1;background:url('${u(ROOT, "content", e.model)}') -${x * 0.75}px -${745 * 0.75}px / ${2600 * 0.75}px auto;filter:brightness(1.7)"></div>`).join("")}</div>`;
  fs.writeFileSync(page, html(e, ref));
  execFileSync(EDGE, ["--headless=new", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files", "--window-size=1920,1080",
    "--virtual-time-budget=3000", "--screenshot=" + png, pathToFileURL(page).href], { stdio: "ignore", timeout: 60000 });
  const jpg = path.join(OUT, "datasheet_" + e.id + ".jpg");
  execFileSync("ffmpeg", ["-v", "error", "-y", "-i", png, "-q:v", "2", jpg]);
  for (const f of [ref, page, png]) fs.unlinkSync(f);
  console.log(jpg, Math.round(fs.statSync(jpg).size / 1024) + " KB");
}
