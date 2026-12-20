// Builds the mod's own tile sheet: the Angel statue, menacing statue and empty pedestal, 4 facings each.
// Writes (all under FMGThingsInTheDark/common/media/):
//   FMGThingsInTheDark.tiles          tile definitions (binary "tdef", what TileZed saves)
//   FMGThingsInTheDark.tiles.txt      the same as text, to read or diff
//   texturepacks/FMGThingsInTheDark.pack   the tile pictures (PZPK v1, what TileZed's packer writes)
//   spriteModels.txt                  draws each tile with a 3D model (vanilla format, media/spriteModels.txt)
// Then reads every binary file back and checks it. Run: node tools/make-tiles.js
// RM-8 batch A (probe): placeholder pictures and vanilla models; batch B swaps in the Angel models.
'use strict';
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const ROOT = path.join(__dirname, '..', 'FMGThingsInTheDark', 'common', 'media');
const SHEET = 'FMGThingsInTheDark';          // .tiles file name = tiledef name in mod.info
const PACK = 'FMGThingsInTheDark';           // .pack file name = pack name in mod.info
const TILESET = 'fmg_titd_angel_01';         // sprite names are fmg_titd_angel_01_<index>
// The game reads a sheet as 8 tiles wide: spriteModels.txt "xy = x y" means tile y * 8 + x whatever width the .tiles
// file gives (test TP2/TP3, 2026-12-20: a 4-wide sheet put the menacing model on the pedestal and none on the menacing
// statue). So the sheet is 8 x 2; tile n sits at xy (n % 8, n / 8). Tiles 0-3 statue, 4-7 menacing, 8-11 pedestal, each
// S, E, N, W; 12-15 are empty slots.
const COLS = 8, ROWS = 2, PER_LOOK = 4;
const FACINGS = ['S', 'E', 'N', 'W'];
// Model turn per facing, as vanilla's radios (appliances_radio_01_0..3 face S, E, N, W).
const ROTATE = { S: '180.0000 0.0000 180.0000', E: '0.0000 -90.0000 0.0000', N: '0.0000 0.0000 0.0000', W: '0.0000 90.0000 0.0000' };

// The mod's own model scripts (written to scripts/FMGThingsInTheDark_models.txt, module Base like the sound scripts).
// spriteModels.txt "scale" is ignored by the game (TP2, 2026-12-20: scale 3 drew normal-size radios), so size is set
// here. Batch A probe: vanilla meshes made 3x bigger, easy to tell apart. Batch B: the Angel meshes.
const LOOKS = [
  { key: 'statue',   name: 'Weeping Angel',  model: 'FMGTitD_Statue',   mesh: 'WorldItems/Radio',  texture: 'WorldItems/RadioBlack', scale: 1.2,  colour: [150, 150, 150], h: 150 },
  { key: 'menace',   name: 'Weeping Angel',  model: 'FMGTitD_Menace',   mesh: 'WorldItems/Radio',  texture: 'WorldItems/RadioRed',   scale: 1.2,  colour: [170, 60, 60],   h: 160 },
  { key: 'pedestal', name: 'Angel Pedestal', model: 'FMGTitD_Pedestal', mesh: 'WorldItems/Bucket', texture: 'WorldItems/BucketFullConcrete_New', scale: 1.05, colour: [110, 110, 110], h: 60 },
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

// ---- placeholder pictures: one shape per tile, packed side by side on one page --------------------
// A tile picture is a 128x256 frame; the floor diamond's centre is near (64, 224). Each shape is trimmed to its own
// box (x, y, w, h on the page) with its offset inside the frame, as TileZed packs do.
const FRAME_W = 128, FRAME_H = 256, SHAPE_W = 40;
const entries = [];
let pageW = 0, pageH = 0;
LOOKS.forEach((look, row) => FACINGS.forEach((facing, col) => {
  const index = row * PER_LOOK + col;
  const w = SHAPE_W, h = look.h;
  entries.push({ name: `${TILESET}_${index}`, look, facing, x: col * (w + 2), y: 0, w, h, ox: 64 - w / 2, oy: 224 - h, row });
}));
// rows of the page: stack the three looks
let yCursor = 0;
for (let row = 0; row < ROWS; row++) {
  const es = entries.filter(e => e.row === row);
  for (const e of es) { e.y = yCursor; pageW = Math.max(pageW, e.x + e.w); }
  yCursor += es[0].h + 2;
}
pageH = yCursor;
const page = Buffer.alloc(pageW * pageH * 4);
for (const e of entries) {
  const [r, g, b] = e.look.colour;
  for (let y = 0; y < e.h; y++) for (let x = 0; x < e.w; x++) {
    // a facing mark: a dark stripe on the side the tile faces, so the four pictures differ
    const edge = { S: y > e.h - 8, N: y < 8, E: x > e.w - 8, W: x < 8 }[e.facing];
    const o = ((e.y + y) * pageW + (e.x + x)) * 4;
    page[o] = edge ? 30 : r; page[o + 1] = edge ? 30 : g; page[o + 2] = edge ? 30 : b; page[o + 3] = 255;
  }
}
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
  for (let i = 0; i < COLS * ROWS; i++) {
    const e = entries[i];
    const props = e ? tileProps(e.look, e.facing) : [];
    parts.push(i32(props.length));
    txt.push(`    // ${TILESET}_${i}${e ? '' : ' (empty)'}`, '    tile', '    {', `        xy = ${i % COLS},${Math.floor(i / COLS)}`);
    for (const [k, v] of props) { parts.push(line(k), line(v)); txt.push(`        ${k} = ${v}`); }
    txt.push('    }');
  }
  txt.push('}', '');
  return { bin: Buffer.concat(parts), txt: txt.join('\n') };
}

function writeSpriteModels() {
  const out = ['spriteModel', '{', '    VERSION = 1,', '', '    tileset', '    {', `        name = ${TILESET},`, ''];
  entries.forEach((e, i) => {
    out.push('        tile', '        {', `            xy = ${i % COLS} ${Math.floor(i / COLS)},`, `            modelScript = Base.${e.look.model},`,
      '            translate = 0.0000 0.0000 0.0000,', `            rotate = ${ROTATE[e.facing]},`, '            scale = 1.0000,', '        }', '');
  });
  out.push('    }', '}', '');
  return out.join('\r\n');
}

function writeModels() {
  const out = ['/* FMG Things in the Dark: the models its tiles are drawn with (spriteModels.txt). Written by tools/make-tiles.js. */', 'module Base', '{'];
  for (const l of LOOKS) out.push(`    model ${l.model}`, '    {', `        mesh = ${l.mesh},`, `        texture = ${l.texture},`, `        scale = ${l.scale},`, '    }', '');
  out.push('}', '');
  return out.join('\r\n');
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
fs.writeFileSync(path.join(ROOT, 'spriteModels.txt'), writeSpriteModels());
fs.mkdirSync(path.join(ROOT, 'scripts'), { recursive: true });
fs.writeFileSync(path.join(ROOT, 'scripts', 'FMGThingsInTheDark_models.txt'), writeModels());

const t = readTiles(fs.readFileSync(path.join(ROOT, SHEET + '.tiles')));
const p = readPack(fs.readFileSync(path.join(ROOT, 'texturepacks', PACK + '.pack')));
const set = t.sets[0];
if (t.sets.length !== 1 || set.name !== TILESET || set.tiles.length !== COLS * ROWS) throw new Error('tiles: wrong tileset');
const packed = new Set(p.pages[0].es.map(e => e.name));
for (let i = 0; i < entries.length; i++) if (!packed.has(`${TILESET}_${i}`)) throw new Error(`pack: ${TILESET}_${i} missing`);
console.log(`[make-tiles] ${set.name}: ${set.tiles.length} tiles (${COLS}x${ROWS}), pack page ${p.pages[0].name} ${pageW}x${pageH} px, ${pack.length} bytes; spriteModels.txt ${entries.length} tiles`);
LOOKS.forEach((l, row) => console.log(`  ${l.key.padEnd(8)} ${FACINGS.map((f, c) => `${f}=${TILESET}_${row * PER_LOOK + c}`).join(' ')}  model Base.${l.model} x${l.scale}`));
