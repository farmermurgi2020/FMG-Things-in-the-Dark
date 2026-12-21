// Builds the mod's own tile sheet: the Weeping Angel's statue looks and the empty pedestal, 4 facings each, as 2D
// sprites like vanilla's gravestone (owner, 2026-12-20: iso tiles are 2D, no spriteModels).
// Reads the approved sprites from content/sprites (git-ignored; made in Blender by tools/angel_sprites.py, approved on
// the workbench Art page), trims each and packs them on one page. Writes (all under FMGThingsInTheDark/common/media/):
//   FMGThingsInTheDark.tiles          tile definitions (binary "tdef", what TileZed saves)
//   FMGThingsInTheDark.tiles.txt      the same as text, to read or diff
//   texturepacks/FMGThingsInTheDark.pack   the tile pictures (PZPK v1, what TileZed's packer writes)
// and removes the probe's spriteModels.txt and model script. Then reads every binary file back and checks it.
// Run: node tools/make-tiles.js
'use strict';
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const REPO = path.join(__dirname, '..');
const ROOT = path.join(REPO, 'FMGThingsInTheDark', 'common', 'media');
const SPRITES = path.join(REPO, 'content', 'sprites');
const SHEET = 'FMGThingsInTheDark';          // .tiles file name = tiledef name in mod.info
const PACK = 'FMGThingsInTheDark';           // .pack file name = pack name in mod.info
const TILESET = 'fmg_titd_angel_01';         // sprite names are fmg_titd_angel_01_<index>
// 8 tiles a row (the probe's finding, kept). Each look is 4 tiles S, E, N, W at a fixed first index; the first three
// keep the probe's indexes so statues saved by v0.4.x still load (an old menacing tile, 4-7, now shows "reach").
const COLS = 8, ROWS = 4;
const FACINGS = ['S', 'E', 'N', 'W'];
const LOOKS = [
  { key: 'calm',     first: 0,  name: 'Weeping Angel',  file: f => `calm_${f}.png` },
  { key: 'reach',    first: 4,  name: 'Weeping Angel',  file: f => `pose_reach_${f}.png` },
  { key: 'pedestal', first: 8,  name: 'Angel Pedestal', file: f => `pedestal_${f}.png` },
  { key: 'lunge',    first: 12, name: 'Weeping Angel',  file: f => `pose_lunge_${f}.png` },
  { key: 'kneel',    first: 16, name: 'Weeping Angel',  file: f => `pose_kneel_${f}.png` },
  { key: 'grab',     first: 20, name: 'Weeping Angel',  file: f => `pose_grab_${f}.png` },
  { key: 'rising',   first: 24, name: 'Weeping Angel',  file: f => `pose_rising_${f}.png` },
];

function tileProps(look, facing) {
  // Copied from the vanilla Angelic Gravestone (location_community_cemetary_01_11..14) without IsMoveAble, CanScrap,
  // PickUpTool, PlaceTool: the game itself refuses to pick these up or scrap them (the mod's hooks refuse too).
  return [
    ['BlocksPlacement', ''], ['CustomName', look.name], ['Facing', facing],
    ['Material', 'Stone'], ['Material2', 'Stone'], ['Material3', 'Stone'], ['MaterialType', 'Stone'],
    ['StopCar', ''], ['solidtrans', ''],
  ];
}

// ---- PNG writer (RGBA, no filter) -------------------------------------------------------------
const CRC = (() => { const t = new Uint32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c >>> 0; } return t; })();
function crc32(buf) { let c = 0xffffffff; for (const b of buf) c = CRC[(c ^ b) & 0xff] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; }
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type, 'latin1'), data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}
function png(w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}

function readPng(file) {
  const buf = fs.readFileSync(file);
  if (buf.toString('hex', 0, 8) !== '89504e470d0a1a0a') throw new Error(file + ': not a PNG');
  let o = 8, w = 0, h = 0; const idat = [];
  while (o < buf.length) {
    const len = buf.readUInt32BE(o), type = buf.toString('latin1', o + 4, o + 8), data = buf.subarray(o + 8, o + 8 + len);
    if (type === 'IHDR') {
      w = data.readUInt32BE(0); h = data.readUInt32BE(4);
      if (data[8] !== 8 || data[9] !== 6 || data[12] !== 0) throw new Error(file + ': want 8-bit RGBA, not interlaced');
    } else if (type === 'IDAT') idat.push(data);
    o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat)), out = Buffer.alloc(w * h * 4), bpp = 4, stride = w * 4;
  for (let y = 0; y < h; y++) {
    const ft = raw[y * (stride + 1)], src = y * (stride + 1) + 1;
    for (let x = 0; x < stride; x++) {
      const a = x >= bpp ? out[y * stride + x - bpp] : 0, b = y ? out[(y - 1) * stride + x] : 0;
      const c = x >= bpp && y ? out[(y - 1) * stride + x - bpp] : 0, v = raw[src + x];
      let p;
      if (ft === 0) p = 0; else if (ft === 1) p = a; else if (ft === 2) p = b; else if (ft === 3) p = (a + b) >> 1;
      else { const pa = Math.abs(b - c), pb = Math.abs(a - c), pc = Math.abs(a + b - 2 * c); p = pa <= pb && pa <= pc ? a : pb <= pc ? b : c; }
      out[y * stride + x] = (v + p) & 255;
    }
  }
  return { w, h, px: out };
}

// ---- the pictures: each sprite trimmed to its own box and packed on one page ---------------------------
// A tile picture is a 128x256 frame (floor diamond centre near (64, 224)); the sprites are made in that frame.
// Each trimmed box (x, y, w, h on the page) keeps its offset inside the frame, as TileZed packs do.
const FRAME_W = 128, FRAME_H = 256, PAGE_W = 1024, GAP = 1;
const entries = [];
for (const look of LOOKS) FACINGS.forEach((facing, col) => {
  const file = path.join(SPRITES, look.file(facing));
  if (!fs.existsSync(file)) throw new Error('missing sprite ' + file);
  const img = readPng(file);
  if (img.w !== FRAME_W || img.h !== FRAME_H) throw new Error(`${file}: ${img.w}x${img.h}, want ${FRAME_W}x${FRAME_H}`);
  let x0 = FRAME_W, y0 = FRAME_H, x1 = -1, y1 = -1;
  for (let y = 0; y < FRAME_H; y++) for (let x = 0; x < FRAME_W; x++) if (img.px[(y * FRAME_W + x) * 4 + 3] > 0) {
    if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y;
  }
  if (x1 < 0) throw new Error(file + ': empty');
  entries.push({ name: `${TILESET}_${look.first + col}`, index: look.first + col, look, facing, img, ox: x0, oy: y0,
    w: x1 - x0 + 1, h: y1 - y0 + 1, file: path.basename(file) });
});
// shelf packing, tallest first
let pageW = 0, pageH = 0;
{
  let cx = 0, cy = 0, shelf = 0;
  for (const e of [...entries].sort((a, b) => b.h - a.h)) {
    if (cx + e.w > PAGE_W) { cx = 0; cy += shelf + GAP; shelf = 0; }
    e.x = cx; e.y = cy; cx += e.w + GAP; shelf = Math.max(shelf, e.h);
    pageW = Math.max(pageW, e.x + e.w); pageH = Math.max(pageH, e.y + e.h);
  }
}
const page = Buffer.alloc(pageW * pageH * 4);
for (const e of entries) for (let y = 0; y < e.h; y++)
  e.img.px.copy(page, ((e.y + y) * pageW + e.x) * 4, ((e.oy + y) * FRAME_W + e.ox) * 4, ((e.oy + y) * FRAME_W + e.ox + e.w) * 4);
const pagePng = png(pageW, pageH, page);

// ---- writers ---------------------------------------------------------------------------------------
function i32(v) { const b = Buffer.alloc(4); b.writeInt32LE(v); return b; }
function str(s) { const b = Buffer.from(s, 'latin1'); return Buffer.concat([i32(b.length), b]); }
function line(s) { return Buffer.from(s + '\n', 'latin1'); }

function writePack() {
  const parts = [Buffer.from('PZPK', 'latin1'), i32(1), i32(1), str(PACK + '0'), i32(entries.length), i32(1)];
  for (const e of entries) parts.push(str(e.name), i32(e.x), i32(e.y), i32(e.w), i32(e.h), i32(e.ox), i32(e.oy), i32(FRAME_W), i32(FRAME_H));
  parts.push(i32(pagePng.length), pagePng);
  return Buffer.concat(parts);
}

function writeTiles() {
  const parts = [Buffer.from('tdef', 'latin1'), i32(1), i32(1), line(TILESET), line(TILESET + '.png'), i32(COLS), i32(ROWS), i32(1), i32(COLS * ROWS)];
  const txt = ['version = 1', 'tileset', '{', `    file = ${TILESET}`, `    size = ${COLS},${ROWS}`, '    id = 1'];
  const byIndex = {}; for (const e of entries) byIndex[e.index] = e;
  for (let i = 0; i < COLS * ROWS; i++) {
    const e = byIndex[i];
    const props = e ? tileProps(e.look, e.facing) : [];
    parts.push(i32(props.length));
    txt.push(`    // ${TILESET}_${i}${e ? '' : ' (empty)'}`, '    tile', '    {', `        xy = ${i % COLS},${Math.floor(i / COLS)}`);
    for (const [k, v] of props) { parts.push(line(k), line(v)); txt.push(`        ${k} = ${v}`); }
    txt.push('    }');
  }
  txt.push('}', '');
  return { bin: Buffer.concat(parts), txt: txt.join('\n') };
}

// ---- readers (the check) ----------------------------------------------------------------------------
function readTiles(buf) {
  let o = 0; const r32 = () => { const v = buf.readInt32LE(o); o += 4; return v; };
  const rl = () => { const e = buf.indexOf(10, o); if (e < 0) throw new Error('tiles: missing line end'); const s = buf.toString('latin1', o, e); o = e + 1; return s; };
  if (buf.toString('latin1', 0, 4) !== 'tdef') throw new Error('tiles: no tdef header'); o = 4;
  const ver = r32(), n = r32(), sets = [];
  for (let s = 0; s < n; s++) {
    const name = rl(), file = rl(), cols = r32(), rows = r32(), id = r32(), count = r32(), tiles = [];
    for (let t = 0; t < count; t++) { const np = r32(), p = {}; for (let k = 0; k < np; k++) p[rl()] = rl(); tiles.push(p); }
    sets.push({ name, file, cols, rows, id, tiles });
  }
  if (o !== buf.length) throw new Error(`tiles: ${buf.length - o} bytes left over`);
  return { ver, sets };
}
function readPack(buf) {
  let o = 0; const r32 = () => { const v = buf.readInt32LE(o); o += 4; return v; };
  const rs = () => { const n = r32(); const s = buf.toString('latin1', o, o + n); o += n; return s; };
  if (buf.toString('latin1', 0, 4) !== 'PZPK') throw new Error('pack: no PZPK header'); o = 4;
  const ver = r32(), pages = r32(), out = [];
  for (let p = 0; p < pages; p++) {
    const name = rs(), n = r32(), mask = r32(), es = [];
    for (let e = 0; e < n; e++) es.push({ name: rs(), v: [r32(), r32(), r32(), r32(), r32(), r32(), r32(), r32()] });
    const len = r32();
    if (buf.toString('hex', o, o + 8) !== '89504e470d0a1a0a') throw new Error('pack: page picture is not a PNG');
    o += len; out.push({ name, mask, es });
  }
  if (o !== buf.length) throw new Error(`pack: ${buf.length - o} bytes left over`);
  return { ver, pages: out };
}

// ---- main -------------------------------------------------------------------------------------------
fs.mkdirSync(path.join(ROOT, 'texturepacks'), { recursive: true });
const tiles = writeTiles();
const pack = writePack();
fs.writeFileSync(path.join(ROOT, SHEET + '.tiles'), tiles.bin);
fs.writeFileSync(path.join(ROOT, SHEET + '.tiles.txt'), tiles.txt);
fs.writeFileSync(path.join(ROOT, 'texturepacks', PACK + '.pack'), pack);
// the probe drew tiles with 3D models; 2D sprites need neither file (owner, 2026-12-20)
for (const old of [path.join(ROOT, 'spriteModels.txt'), path.join(ROOT, 'scripts', 'FMGThingsInTheDark_models.txt')])
  if (fs.existsSync(old)) { fs.rmSync(old); console.log('[make-tiles] removed ' + path.relative(REPO, old)); }

const t = readTiles(fs.readFileSync(path.join(ROOT, SHEET + '.tiles')));
const p = readPack(fs.readFileSync(path.join(ROOT, 'texturepacks', PACK + '.pack')));
const set = t.sets[0];
if (t.sets.length !== 1 || set.name !== TILESET || set.tiles.length !== COLS * ROWS) throw new Error('tiles: wrong tileset');
const packed = new Set(p.pages[0].es.map(e => e.name));
for (const e of entries) if (!packed.has(e.name)) throw new Error(`pack: ${e.name} missing`);
for (const e of entries) if (!Object.keys(set.tiles[e.index]).length) throw new Error(`tiles: ${e.name} has no properties`);
console.log(`[make-tiles] ${set.name}: ${set.tiles.length} slots (${COLS}x${ROWS}), ${entries.length} tiles; pack page ${p.pages[0].name} ${pageW}x${pageH} px, ${pack.length} bytes`);
for (const l of LOOKS) console.log(`  ${l.key.padEnd(8)} ${FACINGS.map((f, c) => `${f}=${TILESET}_${l.first + c}`).join(' ')}`);
