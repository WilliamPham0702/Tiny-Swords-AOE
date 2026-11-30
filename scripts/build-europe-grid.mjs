// Dựng lưới bản đồ châu Âu từ dữ liệu Natural Earth (public domain, https://www.naturalearthdata.com).
// Kết quả ghi vào src/data/europe-grid.json và được commit, nên game không cần tải dữ liệu lúc chạy.
//
// Dùng:  node scripts/build-europe-grid.mjs [đường-dẫn-geojson]
// Không truyền đường dẫn thì tự tải ne_50m_admin_0_countries.geojson từ GitHub của Natural Earth.

import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const SOURCE_URL =
  'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_50m_admin_0_countries.geojson';

// Khung bản đồ và độ phân giải.
const LON_MIN = -11;
const LON_MAX = 35;
const LAT_MIN = 35;
const LAT_MAX = 71.5;
const TILES_PER_DEG = 1.6;
const LON_SCALE = Math.cos((52 * Math.PI) / 180);
/** Đảo nhỏ hơn số ô này bị bỏ. */
const MIN_ISLAND_TILES = 6;

// Gom nước thật (mã ADM0_A3) thành 5 vùng: 0 Tây, 1 Bắc, 2 Trung, 3 Đông, 4 Nam.
const REGION = {
  PRT: 0, ESP: 0, AND: 0, FRA: 0, MCO: 0, BEL: 0, NLD: 0, LUX: 0, GBR: 0, IRL: 0, IMN: 0, JEY: 0, GGY: 0,
  NOR: 1, SWE: 1, FIN: 1, DNK: 1, ALD: 1,
  DEU: 2, POL: 2, CZE: 2, AUT: 2, CHE: 2, LIE: 2, SVK: 2, LTU: 2, LVA: 2,
  RUS: 3, BLR: 3, UKR: 3, EST: 3, MDA: 3,
  ITA: 4, SMR: 4, VAT: 4, MLT: 4, SVN: 4, HRV: 4, BIH: 4, SRB: 4, KOS: 4, MNE: 4, ALB: 4, MKD: 4, GRC: 4,
  BGR: 4, ROU: 4, TUR: 4, HUN: 4,
};

/** Bỏ phần Tiểu Á của Thổ Nhĩ Kỳ, chỉ giữ phần châu Âu. */
function allowed(code, lon, lat) {
  if (code === 'TUR') return lon < 29.3 && lat > 40.3;
  return true;
}

async function loadGeojson() {
  const path = process.argv[2];
  if (path) return JSON.parse(readFileSync(path, 'utf8'));
  console.log(`[map] Tải ${SOURCE_URL}`);
  const res = await fetch(SOURCE_URL);
  if (!res.ok) throw new Error(`Tải thất bại: ${res.status}`);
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

function polygonContains(poly, x, y) {
  if (!ringContains(poly[0], x, y)) return false;
  for (let h = 1; h < poly.length; h++) if (ringContains(poly[h], x, y)) return false;
  return true;
}

function bbox(poly) {
  let [x0, y0, x1, y1] = [Infinity, Infinity, -Infinity, -Infinity];
  for (const [x, y] of poly[0]) {
    x0 = Math.min(x0, x);
    y0 = Math.min(y0, y);
    x1 = Math.max(x1, x);
    y1 = Math.max(y1, y);
  }
  return [x0, y0, x1, y1];
}

const geo = await loadGeojson();
const polys = [];
for (const f of geo.features) {
  const code = f.properties.ADM0_A3;
  if (!(code in REGION)) continue;
  const g = f.geometry;
  const list = g.type === 'Polygon' ? [g.coordinates] : g.coordinates;
  for (const p of list) {
    const b = bbox(p);
    if (b[2] < LON_MIN || b[0] > LON_MAX || b[3] < LAT_MIN || b[1] > LAT_MAX) continue;
    polys.push({ code, region: REGION[code], poly: p, bbox: b });
  }
}

const cols = Math.ceil((LON_MAX - LON_MIN) * TILES_PER_DEG * LON_SCALE);
const rows = Math.ceil((LAT_MAX - LAT_MIN) * TILES_PER_DEG);
const owner = new Int8Array(cols * rows).fill(-1);
const codeAt = new Array(cols * rows).fill(null);

for (let r = 0; r < rows; r++) {
  for (let c = 0; c < cols; c++) {
    const lon = LON_MIN + (c + 0.5) / (TILES_PER_DEG * LON_SCALE);
    const lat = LAT_MAX - (r + 0.5) / TILES_PER_DEG;
    for (const p of polys) {
      const [x0, y0, x1, y1] = p.bbox;
      if (lon < x0 || lon > x1 || lat < y0 || lat > y1) continue;
      if (polygonContains(p.poly, lon, lat) && allowed(p.code, lon, lat)) {
        owner[r * cols + c] = p.region;
        codeAt[r * cols + c] = p.code;
        break;
      }
    }
  }
}

// Bỏ đảo quá nhỏ (vài ô lẻ trông như nhiễu).
const label = new Int32Array(owner.length).fill(-1);
let removed = 0;
for (let i = 0; i < owner.length; i++) {
  if (owner[i] < 0 || label[i] >= 0) continue;
  const comp = [i];
  label[i] = i;
  for (let k = 0; k < comp.length; k++) {
    const c = comp[k] % cols;
    const r = (comp[k] - c) / cols;
    for (const [dc, dr] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nc = c + dc;
      const nr = r + dr;
      if (nc < 0 || nr < 0 || nc >= cols || nr >= rows) continue;
      const n = nr * cols + nc;
      if (owner[n] >= 0 && label[n] < 0) {
        label[n] = i;
        comp.push(n);
      }
    }
  }
  if (comp.length < MIN_ISLAND_TILES) {
    for (const k of comp) owner[k] = -1;
    removed += comp.length;
  }
}

// Nối đảo vào đất liền bằng cầu thẳng (ngang hoặc dọc) ngắn nhất, lặp tới khi mọi đảo được nối.
const MAX_BRIDGE = 8;
const bridges = [];
const bridgeSet = new Set();
const walkable = (i) => owner[i] >= 0 || bridgeSet.has(i);

function components() {
  const comp = new Int32Array(owner.length).fill(-1);
  const sizes = [];
  for (let i = 0; i < owner.length; i++) {
    if (!walkable(i) || comp[i] >= 0) continue;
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
        if (walkable(n) && comp[n] < 0) {
          comp[n] = id;
          stack.push(n);
        }
      }
    }
    sizes.push(size);
  }
  return { comp, sizes };
}

const unbridged = [];
for (;;) {
  const { comp, sizes } = components();
  if (sizes.length <= 1) break;
  const main = sizes.indexOf(Math.max(...sizes));
  // Tìm cầu thẳng ngắn nhất từ bất kỳ đảo nào chạm vào khối chính.
  let best = null;
  for (let i = 0; i < owner.length; i++) {
    if (comp[i] < 0 || comp[i] === main) continue;
    const c0 = i % cols;
    const r0 = (i - c0) / cols;
    for (const [dc, dr, dir] of [[1, 0, 'h'], [-1, 0, 'h'], [0, 1, 'v'], [0, -1, 'v']]) {
      const path = [];
      let c = c0 + dc;
      let r = r0 + dr;
      while (c >= 0 && r >= 0 && c < cols && r < rows && path.length <= MAX_BRIDGE) {
        const k = r * cols + c;
        if (walkable(k)) {
          if (comp[k] === main && path.length > 0 && (!best || path.length < best.path.length)) best = { path, dir };
          break;
        }
        path.push(k);
        c += dc;
        r += dr;
      }
    }
  }
  if (!best) {
    for (let i = 0; i < owner.length; i++) if (comp[i] >= 0 && comp[i] !== main) unbridged.push(i);
    break;
  }
  for (const k of best.path) {
    bridgeSet.add(k);
    bridges.push([k % cols, Math.floor(k / cols), best.dir]);
  }
}
if (unbridged.length) console.warn(`[map] ${unbridged.length} ô đảo không nối được bằng cầu <= ${MAX_BRIDGE} ô`);

const grid = [];
for (let r = 0; r < rows; r++) {
  let line = '';
  for (let c = 0; c < cols; c++) line += owner[r * cols + c] < 0 ? '.' : String(owner[r * cols + c]);
  grid.push(line);
}

const counts = [0, 0, 0, 0, 0];
for (const o of owner) if (o >= 0) counts[o]++;

const out = {
  source: 'Natural Earth 1:50m Admin 0 Countries (public domain), naturalearthdata.com',
  generatedBy: 'scripts/build-europe-grid.mjs',
  lonMin: LON_MIN,
  latMax: LAT_MAX,
  tilesPerDeg: TILES_PER_DEG,
  lonScale: LON_SCALE,
  cols,
  rows,
  regions: REGION,
  grid,
  /** Ô cầu: [cột, hàng, 'h' ngang | 'v' dọc]. */
  bridges,
};
const target = join(root, 'src', 'data', 'europe-grid.json');
writeFileSync(target, JSON.stringify(out, null, 1) + '\n');
console.log(`[map] ${cols}x${rows} ô, đất theo vùng ${counts.join(' / ')}, bỏ ${removed} ô đảo nhỏ, ${bridges.length} ô cầu -> ${target}`);
if (process.argv.includes('--print')) {
  const g = grid.map((l) => l.split(''));
  for (const [c, r, d] of bridges) g[r][c] = d === 'h' ? '=' : '|';
  console.log(g.map((l) => l.join('')).join('\n'));
}
