// Dựng lưới bản đồ THẾ GIỚI theo đúng cách dựng bản đồ châu Âu (scripts/build-europe-grid.mjs), từ dữ liệu
// thật Natural Earth (public domain): biên giới các nước, sông, hồ, dãy núi, sa mạc, thảo nguyên. Rừng, rừng
// nhiệt đới, băng suy ra theo vĩ độ, vùng địa lý và nhiễu. Cùng phép chiếu và cùng cỡ ô với bản đồ châu Âu,
// đặt lệch đúng một số nguyên ô, nên châu Âu trên bản đồ thế giới trùng khít từng ô với bản đồ châu Âu.
// Kết quả ghi vào src/data/world-grid.json (được commit).
//
// Dùng:  node scripts/build-world-grid.mjs [thư-mục-geojson] [--print]
// Không truyền thư mục thì tự tải các file *.geojson cần thiết từ GitHub của Natural Earth.

import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const BASE = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson';
const FILES = {
  countries: 'ne_10m_admin_0_countries',
  lakes: 'ne_10m_lakes',
  rivers: 'ne_10m_rivers_lake_centerlines',
  regions: 'ne_10m_geography_regions_polys',
};

// ---- Khung bản đồ và độ phân giải ----
/** Số ô trên mỗi độ vĩ, hệ số kinh độ: giống hệt bản đồ châu Âu. */
const TILES_PER_DEG = 4;
const LON_SCALE = Math.cos((52 * Math.PI) / 180);
// Khung châu Âu (lonMin -11, latMax 71.3) lùi đúng số nguyên ô để trùng khít.
const EU_COL = Math.ceil((180 - 11) * TILES_PER_DEG * LON_SCALE);
const EU_ROW = Math.ceil((84 - 71.3) * TILES_PER_DEG);
const LON_MIN = -11 - EU_COL / (TILES_PER_DEG * LON_SCALE);
const LON_MAX = 180;
const LAT_MAX = 71.3 + EU_ROW / TILES_PER_DEG;
const LAT_MIN = -58;
const MIN_ISLAND_TILES = 4;
const MAX_SEA_BRIDGE = 10;
/** Khoảng cách (ô) giữa các cầu bắc qua sông. */
const RIVER_BRIDGE_EVERY = 10;
const SEED = 1234;


/** Mã ký tự địa hình. */
const T = {
  sea: '.',
  foreign: 'x',
  lake: 'l',
  river: 'r',
  plain: 'p',
  forest: 'f',
  mountain: 'm',
  steppe: 's',
  dry: 'd',
  ice: 'i',
};

// ------------------------------------------------------------------

async function load(name) {
  const dir = process.argv[2] && !process.argv[2].startsWith('--') ? process.argv[2] : null;
  const local = dir && join(dir, `${name}.geojson`);
  if (local && existsSync(local)) return JSON.parse(readFileSync(local, 'utf8'));
  const url = `${BASE}/${name}.geojson`;
  console.log(`[map] Tải ${url}`);
  const res = await fetch(url);
  if (!res.ok) throw new Error(`Tải thất bại ${url}: ${res.status}`);
  return res.json();
}

function ringContains(ring, x, y) {
  let inside = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const [xi, yi] = ring[i];
    const [xj, yj] = ring[j];
    if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}

function polygonsOf(geometry) {
  if (!geometry) return [];
  if (geometry.type === 'Polygon') return [geometry.coordinates];
  if (geometry.type === 'MultiPolygon') return geometry.coordinates;
  return [];
}

function makeShape(poly) {
  let [x0, y0, x1, y1] = [Infinity, Infinity, -Infinity, -Infinity];
  for (const [x, y] of poly[0]) {
    x0 = Math.min(x0, x);
    y0 = Math.min(y0, y);
    x1 = Math.max(x1, x);
    y1 = Math.max(y1, y);
  }
  return { poly, bbox: [x0, y0, x1, y1] };
}

function shapeContains(s, x, y) {
  const [x0, y0, x1, y1] = s.bbox;
  if (x < x0 || x > x1 || y < y0 || y > y1) return false;
  if (!ringContains(s.poly[0], x, y)) return false;
  for (let h = 1; h < s.poly.length; h++) if (ringContains(s.poly[h], x, y)) return false;
  return true;
}

const inWindow = ([x0, y0, x1, y1]) => !(x1 < LON_MIN || x0 > LON_MAX || y1 < LAT_MIN || y0 > LAT_MAX);

// Nhiễu giá trị có seed, dùng tạo cụm rừng và cụm núi tự nhiên.
function hash(x, y, s) {
  let h = (Math.imul(x, 374761393) + Math.imul(y, 668265263) + Math.imul(s, 1442695041)) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
function valueNoise(x, y, s) {
  const xi = Math.floor(x);
  const yi = Math.floor(y);
  const fx = x - xi;
  const fy = y - yi;
  const u = fx * fx * (3 - 2 * fx);
  const v = fy * fy * (3 - 2 * fy);
  const a = hash(xi, yi, s);
  const b = hash(xi + 1, yi, s);
  const c = hash(xi, yi + 1, s);
  const d = hash(xi + 1, yi + 1, s);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
function fbm(x, y, s) {
  let sum = 0;
  let amp = 0.5;
  let f = 1;
  for (let o = 0; o < 4; o++) {
    sum += amp * valueNoise(x * f, y * f, s + o * 17);
    amp /= 2;
    f *= 2;
  }
  return sum / 0.9375;
}

// ------------------------------------------------------------------

const [countriesGeo, lakesGeo, riversGeo, regionsGeo] = await Promise.all([
  load(FILES.countries),
  load(FILES.lakes),
  load(FILES.rivers),
  load(FILES.regions),
]);

const cols = Math.ceil((LON_MAX - LON_MIN) * TILES_PER_DEG * LON_SCALE);
const rows = Math.ceil((LAT_MAX - LAT_MIN) * TILES_PER_DEG);
const N = cols * rows;
const tileLon = (c) => LON_MIN + (c + 0.5) / (TILES_PER_DEG * LON_SCALE);
const tileLat = (r) => LAT_MAX - (r + 0.5) / TILES_PER_DEG;
const toCol = (lon) => (lon - LON_MIN) * TILES_PER_DEG * LON_SCALE;
const toRow = (lat) => (LAT_MAX - lat) * TILES_PER_DEG;

// 1) Biên giới các nước (quét theo khung của từng hình, nước lớn trước để nước nhỏ nằm trong không bị đè).
const names = {};
const countryShapes = [];
for (const f of countriesGeo.features) {
  const code = f.properties.ADM0_A3;
  if (code === 'ATA') continue;
  names[code] = f.properties.NAME;
  for (const p of polygonsOf(f.geometry)) {
    const s = makeShape(p);
    if (inWindow(s.bbox)) countryShapes.push({ code, ...s, area: (s.bbox[2] - s.bbox[0]) * (s.bbox[3] - s.bbox[1]) });
  }
}
countryShapes.sort((a, b) => b.area - a.area);
const countryCode = new Array(N).fill(null);
const terrain = new Array(N).fill(T.sea);
function eachTileIn(s, fn) {
  const c0 = Math.max(0, Math.floor(toCol(s.bbox[0])));
  const c1 = Math.min(cols - 1, Math.ceil(toCol(s.bbox[2])));
  const r0 = Math.max(0, Math.floor(toRow(s.bbox[3])));
  const r1 = Math.min(rows - 1, Math.ceil(toRow(s.bbox[1])));
  for (let r = r0; r <= r1; r++)
    for (let c = c0; c <= c1; c++) if (shapeContains(s, tileLon(c), tileLat(r))) fn(r * cols + c, c, r);
}
for (const s of countryShapes) {
  eachTileIn(s, (i) => {
    countryCode[i] = s.code;
    terrain[i] = T.plain;
  });
}

const isEuropeLand = (i) => countryCode[i] !== null;

function componentsOf(pred) {
  const comp = new Int32Array(N).fill(-1);
  const sizes = [];
  for (let i = 0; i < N; i++) {
    if (!pred(i) || comp[i] >= 0) continue;
    const id = sizes.length;
    const stack = [i];
    comp[i] = id;
    let size = 0;
    while (stack.length) {
      const k = stack.pop();
      size++;
      const c = k % cols;
      const r = (k - c) / cols;
      for (const [dc, dr] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const nc = c + dc;
        const nr = r + dr;
        if (nc < 0 || nr < 0 || nc >= cols || nr >= rows) continue;
        const n = nr * cols + nc;
        if (pred(n) && comp[n] < 0) {
          comp[n] = id;
          stack.push(n);
        }
      }
    }
    sizes.push(size);
  }
  return { comp, sizes };
}

// 2) Bỏ đảo quá nhỏ.
{
  const { comp, sizes } = componentsOf(isEuropeLand);
  for (let i = 0; i < N; i++)
    if (comp[i] >= 0 && sizes[comp[i]] < MIN_ISLAND_TILES) {
      countryCode[i] = null;
      terrain[i] = T.sea;
    }
}

// 3) Vùng địa lý: núi, sa mạc, thảo nguyên, bán đảo Iberia; còn lại là đồng bằng hoặc rừng.
const mark = (cls) => new Uint8Array(N);
const isMountain = mark();
const isDesert = mark();
const isSteppe = mark();
const isIberia = mark();
for (const f of regionsGeo.features) {
  const cls = f.properties.FEATURECLA;
  const name = f.properties.NAME;
  for (const p of polygonsOf(f.geometry)) {
    const s = makeShape(p);
    if (!inWindow(s.bbox)) continue;
    let m = null;
    if (cls === 'Range/mtn') m = isMountain;
    else if (cls === 'Desert') m = isDesert;
    else if (name === 'PONTIC STEPPE' || name === 'Alföld' || name === 'GREAT PLAINS' || name === 'PAMPAS') m = isSteppe;
    else if (name === 'PENÍNSULA IBÉRICA') m = isIberia;
    if (m) eachTileIn(s, (i) => (m[i] = 1));
  }
}
// Vùng khô, thảo nguyên lớn theo khung kinh vĩ độ (dữ liệu vùng không phủ hết).
// Mép khung được làm nhiễu để không thành đường thẳng.
let jx = 0;
let jy = 0;
const box = (lon, lat, a) => lon + jx >= a[0] && lon + jx <= a[1] && lat + jy >= a[2] && lat + jy <= a[3];
const DRY_BOXES = [[-17, 35, 17, 31], [35, 60, 14, 32], [118, 145, -32, -20], [52, 70, 25, 38], [-118, -105, 26, 37], [-75, -68, -27, -17]];
const STEPPE_BOXES = [[45, 120, 38, 52], [-112, -95, 32, 52], [-70, -58, -42, -30], [-10, 40, 9, 15], [20, 40, -25, -15]];

for (let r = 0; r < rows; r++) {
  for (let c = 0; c < cols; c++) {
    const i = r * cols + c;
    if (!isEuropeLand(i)) continue;
    const lon = tileLon(c);
    const lat = tileLat(r);
    const n = fbm(c / 6, r / 6, SEED);
    jx = (fbm(c / 7, r / 7, SEED + 21) - 0.5) * 12;
    jy = (fbm(c / 7, r / 7, SEED + 23) - 0.5) * 8;
    // Băng: Greenland và vùng cực.
    if (lat > 77 || (countryCode[i] === 'GRL' && fbm(c / 4, r / 4, SEED + 11) > 0.3 && lat > 61.5)) {
      terrain[i] = T.ice;
      continue;
    }
    if (isMountain[i] && n > 0.42) {
      terrain[i] = T.mountain;
      continue;
    }
    if (isDesert[i] || DRY_BOXES.some((a) => box(lon, lat, a))) {
      terrain[i] = fbm(c / 5, r / 5, SEED + 3) > 0.8 ? T.steppe : T.dry;
      continue;
    }
    if ((isSteppe[i] && (lat < 50.5 || lon < 24 || lon > 30)) || STEPPE_BOXES.some((a) => box(lon, lat, a))) {
      terrain[i] = n > 0.78 ? T.forest : T.steppe;
      continue;
    }
    if (isIberia[i] && lat < 41.8 && lon > -7.8) {
      terrain[i] = fbm(c / 5, r / 5, SEED + 3) > 0.45 ? T.dry : T.plain;
      continue;
    }
    // Rừng: taiga dày ở phía bắc, rừng hỗn giao ở giữa, thưa dần về phía nam; rừng nhiệt đới dày quanh xích đạo.
    const f = fbm(c / 5, r / 5, SEED + 7);
    const a = Math.abs(lat);
    const threshold = lat > 68 ? 0.7 : a > 60 ? 0.42 : a > 55 ? 0.5 : a > 46 ? 0.56 : a < 12 ? 0.36 : a < 20 ? 0.55 : 0.64;
    if (f > threshold) terrain[i] = T.forest;
  }
}

// 4) Hồ.
for (const f of lakesGeo.features) {
  if ((f.properties.scalerank ?? 10) > 6) continue;
  for (const p of polygonsOf(f.geometry)) {
    const s = makeShape(p);
    if (!inWindow(s.bbox)) continue;
    const c0 = Math.max(0, Math.floor(toCol(s.bbox[0])));
    const c1 = Math.min(cols - 1, Math.ceil(toCol(s.bbox[2])));
    const r0 = Math.max(0, Math.floor(toRow(s.bbox[3])));
    const r1 = Math.min(rows - 1, Math.ceil(toRow(s.bbox[1])));
    for (let r = r0; r <= r1; r++)
      for (let c = c0; c <= c1; c++) {
        const i = r * cols + c;
        if (isEuropeLand(i) && shapeContains(s, tileLon(c), tileLat(r))) terrain[i] = T.lake;
      }
  }
}

// 5) Sông lớn (scalerank <= 6), vẽ thành đường rộng 1 ô, đi theo 4 hướng để không có chỗ chéo.
let riverTiles = 0;
function markRiver(c, r) {
  if (c < 0 || r < 0 || c >= cols || r >= rows) return;
  const i = r * cols + c;
  if (!isEuropeLand(i) || terrain[i] === T.lake) return;
  if (terrain[i] !== T.river) riverTiles++;
  terrain[i] = T.river;
}
for (const f of riversGeo.features) {
  if (f.properties.featurecla !== 'River' || (f.properties.scalerank ?? 10) > 6) continue;
  const g = f.geometry;
  const lines = g.type === 'LineString' ? [g.coordinates] : g.type === 'MultiLineString' ? g.coordinates : [];
  for (const line of lines) {
    let prev = null;
    for (const [lon, lat] of line) {
      const p = [Math.floor(toCol(lon)), Math.floor(toRow(lat))];
      if (prev) {
        let [c, r] = prev;
        const [tc, tr] = p;
        let guard = 0;
        while ((c !== tc || r !== tr) && guard++ < 500) {
          markRiver(c, r);
          const dx = tc - c;
          const dy = tr - r;
          if (Math.abs(dx) >= Math.abs(dy)) c += Math.sign(dx);
          else r += Math.sign(dy);
        }
        markRiver(tc, tr);
      }
      prev = p;
    }
  }
}

// 6) Cầu: bắc qua sông định kỳ, rồi nối mọi khối đất (đảo, bờ sông) vào khối chính.
const isWaterTerrain = (t) => t === T.sea || t === T.lake || t === T.river;
const bridges = new Map(); // index -> 'h' | 'v'
const walkable = (i) => (isEuropeLand(i) && !isWaterTerrain(terrain[i])) || bridges.has(i);
const solidAt = (c, r) =>
  c >= 0 && r >= 0 && c < cols && r < rows && isEuropeLand(r * cols + c) && !isWaterTerrain(terrain[r * cols + c]);

{
  let counter = 0;
  for (let i = 0; i < N; i++) {
    if (terrain[i] !== T.river) continue;
    const c = i % cols;
    const r = (i - c) / cols;
    const h = solidAt(c - 1, r) && solidAt(c + 1, r);
    const v = solidAt(c, r - 1) && solidAt(c, r + 1);
    if (!h && !v) continue;
    if (++counter % RIVER_BRIDGE_EVERY !== 0) continue;
    bridges.set(i, h ? 'h' : 'v');
  }
}

let unbridged = 0;
for (let loop = 0; loop < 600; loop++) {
  const { comp, sizes } = componentsOf(walkable);
  if (sizes.length <= 1) break;
  const main = sizes.indexOf(Math.max(...sizes));
  let best = null;
  for (let i = 0; i < N; i++) {
    if (comp[i] < 0 || comp[i] === main) continue;
    const c0 = i % cols;
    const r0 = (i - c0) / cols;
    for (const [dc, dr, dir] of [[1, 0, 'h'], [-1, 0, 'h'], [0, 1, 'v'], [0, -1, 'v']]) {
      const path = [];
      let c = c0 + dc;
      let r = r0 + dr;
      while (c >= 0 && r >= 0 && c < cols && r < rows && path.length <= MAX_SEA_BRIDGE) {
        const k = r * cols + c;
        if (walkable(k)) {
          if (comp[k] === main && path.length > 0 && (!best || path.length < best.path.length)) best = { path, dir };
          break;
        }
        if (terrain[k] === T.foreign) break;
        path.push(k);
        c += dc;
        r += dr;
      }
    }
  }
  if (!best) {
    for (let i = 0; i < N; i++) if (comp[i] >= 0 && comp[i] !== main) unbridged++;
    break;
  }
  for (const k of best.path) bridges.set(k, best.dir);
}

// 7) Xuất file.
const codes = [...new Set(countryCode.filter(Boolean))].sort();
// Mỗi nước một ký tự: 62 ký tự chữ số + chữ cái, thêm các ký tự Unicode từ U+0100 khi cần.
const ALPHABET = '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ' +
  Array.from({ length: 300 }, (_, k) => String.fromCodePoint(0x100 + k)).join('');
if (codes.length > [...ALPHABET].length) throw new Error('Quá nhiều nước');
const ALPHA = [...ALPHABET];
const countryRows = [];
const terrainRows = [];
for (let r = 0; r < rows; r++) {
  let cl = '';
  let tl = '';
  for (let c = 0; c < cols; c++) {
    const i = r * cols + c;
    cl += countryCode[i] ? ALPHA[codes.indexOf(countryCode[i])] : '.';
    tl += terrain[i];
  }
  countryRows.push(cl);
  terrainRows.push(tl);
}
const bridgeList = [...bridges.entries()].map(([i, d]) => [i % cols, Math.floor(i / cols), d]);

const out = {
  source:
    'Natural Earth 1:10m (public domain), naturalearthdata.com: admin_0_countries, lakes, rivers_lake_centerlines, geography_regions_polys',
  names,
  generatedBy: 'scripts/build-world-grid.mjs',
  lonMin: LON_MIN,
  latMax: LAT_MAX,
  tilesPerDeg: TILES_PER_DEG,
  lonScale: LON_SCALE,
  cols,
  rows,
  alphabet: ALPHA.slice(0, codes.length).join(''),
  europeOffset: [EU_COL, EU_ROW],
  codes,
  terrainLegend: T,
  country: countryRows,
  terrain: terrainRows,
  bridges: bridgeList,
};
writeFileSync(join(root, 'src', 'data', 'world-grid.json'), JSON.stringify(out) + '\n');

const tally = {};
for (const t of terrain) tally[t] = (tally[t] ?? 0) + 1;
console.log(
  `[map] ${cols}x${rows} ô, ${codes.length} nước, ${riverTiles} ô sông, ${bridgeList.length} ô cầu, ${unbridged} ô chưa nối. Địa hình:`,
  JSON.stringify(tally),
);
if (process.argv.includes('--print')) {
  const g = terrainRows.map((l) => l.split(''));
  for (const [c, r, d] of bridgeList) g[r][c] = d === 'h' ? '=' : '|';
  console.log(g.map((l) => l.join('')).join('\n'));
}
