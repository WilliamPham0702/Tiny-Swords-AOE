// Bản đồ châu Âu cách điệu dựng trên lưới ô vuông.
// Đường bờ biển là đa giác thô (kinh độ, vĩ độ) vẽ tay, không lấy từ nguồn dữ liệu có bản quyền.
// Không phụ thuộc Phaser để kiểm thử được bằng Vitest.

export type CountryId = 0 | 1 | 2 | 3 | 4;

export interface Country {
  id: CountryId;
  key: string;
  name: string;
  /** Ô thủ đô (cột, hàng), luôn nằm trên đất của nước đó. */
  capital: { col: number; row: number };
}

export interface GameMap {
  cols: number;
  rows: number;
  /** -1 = biển, 0..4 = id nước. Chỉ số = row * cols + col. */
  owner: Int8Array;
  countries: Country[];
}

const LON_MIN = -11;
const LON_MAX = 38.5;
const LAT_MIN = 35;
const LAT_MAX = 72;
/** Số ô trên mỗi độ vĩ. */
const TILES_PER_DEG = 1.6;
/** Hệ số co kinh độ ở vĩ độ ~52°. */
const LON_SCALE = Math.cos((52 * Math.PI) / 180);

/** Đường bờ lục địa, đi một vòng khép kín. */
const MAINLAND: Array<[number, number]> = [
  [-9.3, 37], [-9.4, 39], [-8.9, 42.5], [-8, 43.7], [-4, 43.5], [-1.6, 43.4],
  [-1.3, 45.5], [-2.2, 47.2], [-4.6, 48], [-3, 48.8], [-1.5, 48.7], [-1.3, 49.6],
  [1.5, 50], [1.8, 51], [3.2, 51.4], [4.3, 52.3], [4.8, 53], [7, 53.5], [8.6, 53.9],
  [8.5, 55.3], [8.2, 56.8], [10, 57.7], [10.6, 56.4], [10.4, 55.5], [10, 54.6],
  [11.5, 54.2], [14, 54], [16.5, 54.6], [18.6, 54.7], [20, 54.9], [21.2, 55.5],
  [21, 57], [21.8, 57.6], [23.5, 57.2], [24.4, 58.4], [23.5, 59.2], [28, 59.6],
  [26, 60.4], [22.8, 60], [21.4, 61], [21.4, 63], [24.5, 64.9], [25.4, 65.8],
  [22.2, 65.9], [21.3, 64.5], [19, 63.4], [17.5, 62.4], [17.3, 61.2], [18.9, 59.9],
  [18.6, 59.3], [16.8, 58.5], [16.5, 56.6], [15.6, 56.1], [14.2, 55.4], [12.9, 55.4],
  [12.6, 56.2], [11.7, 57.7], [11.1, 59], [10, 59], [8.2, 58.1], [6.5, 58.1],
  [5.5, 59], [5, 61], [5.3, 62.3], [8.2, 63.5], [10.5, 64.7], [12.5, 66],
  [14, 67.5], [16, 68.8], [18.5, 69.9], [21, 70.3], [24, 71], [27, 71], [29, 70.6],
  [31, 70], [33, 69.4], [36, 69.2], [37.8, 68.6], [37.8, 47.1],
  [36.5, 45.4], [33.5, 44.5], [32.5, 45.5], [33.5, 46.1], [31, 46.6], [30.2, 46],
  [29.6, 45.2], [28.7, 44.3], [28, 43], [28, 41.6], [26.2, 40.9], [23.9, 40.7],
  [22.6, 40.3], [23.1, 39], [23.2, 38.2], [22.6, 37], [21.7, 36.8], [21.1, 37.9],
  [21.3, 38.8], [20.2, 39.7], [19.4, 40.6], [19.5, 41.8], [18.5, 42.5], [17.2, 43.4],
  [15.2, 44.3], [14.5, 45.3], [13.6, 45.7], [12.4, 45.4], [12.3, 44.5], [13.6, 43.5],
  [14.3, 42.2], [16.1, 41.5], [17.9, 40.7], [18.5, 40.1], [17.2, 39.4], [16.6, 38.5],
  [15.7, 37.9], [15.6, 38.9], [16, 39.5], [15.4, 40.1], [14.3, 40.7], [12.9, 41.3],
  [11.2, 42.4], [10.5, 43.4], [8.8, 44.4], [7.6, 43.8], [6, 43.1], [4.6, 43.4],
  [3.1, 43.1], [3.2, 41.9], [0.9, 41], [-0.3, 39.4], [0.1, 38.8], [-0.6, 37.6],
  [-2.1, 36.7], [-4.4, 36.7], [-5.6, 36], [-6.4, 36.8], [-7.4, 37.2], [-8.9, 36.9],
];

export const COUNTRY_DEFS: Array<Omit<Country, 'capital'> & { capitalLonLat: [number, number] }> = [
  { id: 0, key: 'west', name: 'Tây Âu', capitalLonLat: [2.3, 47.5] },
  { id: 1, key: 'north', name: 'Bắc Âu', capitalLonLat: [15, 61.5] },
  { id: 2, key: 'central', name: 'Trung Âu', capitalLonLat: [13.5, 51] },
  { id: 3, key: 'east', name: 'Đông Âu', capitalLonLat: [31, 53] },
  { id: 4, key: 'south', name: 'Nam Âu', capitalLonLat: [20.5, 43.5] },
];

/** Gán một điểm đất cho nước dựa vào kinh độ, vĩ độ. */
export function countryAt(lon: number, lat: number): CountryId {
  // Bắc Âu: Scandinavia, Đan Mạch, Phần Lan.
  if (lat >= 54.5 && lon < 12.5 && lon > 7.5 && lat >= 55) return 1;
  if (lat >= 55.3 && lon < 21) return 1;
  if (lat >= 60.2 && lon < 32) return 1;
  // Tây Âu: bán đảo Iberia, Pháp, Benelux.
  if (lon < 6.5 && lat < 54) return 0;
  if (lon < 7.6 && lat < 49.5 && lat > 43.6) return 0;
  // Nam Âu: Ý, Hungary, Romania và bán đảo Balkan.
  if (lat < 45.8 && lon >= 6.5 && lon < 29.8) return 4;
  if (lat < 48.2 && lon >= 16.5 && lon < 28.5) return 4;
  // Trung Âu: Đức, Ba Lan, Áo, Séc.
  if (lon < 23.5 && lat >= 45.8) return 2;
  return 3;
}

function pointInPolygon(x: number, y: number, poly: Array<[number, number]>): boolean {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [xi, yi] = poly[i];
    const [xj, yj] = poly[j];
    if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}

export function tileToLonLat(col: number, row: number): [number, number] {
  const lon = LON_MIN + (col + 0.5) / (TILES_PER_DEG * LON_SCALE);
  const lat = LAT_MAX - (row + 0.5) / TILES_PER_DEG;
  return [lon, lat];
}

export function lonLatToTile(lon: number, lat: number): { col: number; row: number } {
  return {
    col: Math.floor((lon - LON_MIN) * TILES_PER_DEG * LON_SCALE),
    row: Math.floor((LAT_MAX - lat) * TILES_PER_DEG),
  };
}

const DIRS = [
  [0, -1], [1, 0], [0, 1], [-1, 0],
] as const;

export function buildEuropeMap(): GameMap {
  const cols = Math.ceil((LON_MAX - LON_MIN) * TILES_PER_DEG * LON_SCALE);
  const rows = Math.ceil((LAT_MAX - LAT_MIN) * TILES_PER_DEG);
  const owner = new Int8Array(cols * rows).fill(-1);

  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      const [lon, lat] = tileToLonLat(c, r);
      if (pointInPolygon(lon, lat, MAINLAND)) owner[r * cols + c] = countryAt(lon, lat);
    }
  }

  // Bỏ các ô đất đứng một mình theo chiều ngang hoặc dọc (tileset cần ít nhất 1 ô liền kề cho đẹp)
  // và giữ lại khối đất liền lớn nhất để lính đi bộ tới được mọi nước.
  keepLargestLandmass(owner, cols, rows);

  const countries: Country[] = COUNTRY_DEFS.map((d) => ({
    id: d.id,
    key: d.key,
    name: d.name,
    capital: nearestOwnedTile(owner, cols, rows, d.id, lonLatToTile(...d.capitalLonLat)),
  }));

  return { cols, rows, owner, countries };
}

function keepLargestLandmass(owner: Int8Array, cols: number, rows: number): void {
  const label = new Int32Array(owner.length).fill(-1);
  let best = -1;
  let bestSize = 0;
  let next = 0;
  for (let i = 0; i < owner.length; i++) {
    if (owner[i] < 0 || label[i] >= 0) continue;
    const id = next++;
    let size = 0;
    const stack = [i];
    label[i] = id;
    while (stack.length) {
      const k = stack.pop()!;
      size++;
      const c = k % cols;
      const r = (k - c) / cols;
      for (const [dc, dr] of DIRS) {
        const nc = c + dc;
        const nr = r + dr;
        if (nc < 0 || nr < 0 || nc >= cols || nr >= rows) continue;
        const n = nr * cols + nc;
        if (owner[n] >= 0 && label[n] < 0) {
          label[n] = id;
          stack.push(n);
        }
      }
    }
    if (size > bestSize) {
      bestSize = size;
      best = id;
    }
  }
  for (let i = 0; i < owner.length; i++) if (owner[i] >= 0 && label[i] !== best) owner[i] = -1;
}

function nearestOwnedTile(
  owner: Int8Array,
  cols: number,
  rows: number,
  id: CountryId,
  from: { col: number; row: number },
): { col: number; row: number } {
  let best = { col: -1, row: -1 };
  let bestScore = Infinity;
  for (let r = 1; r < rows - 1; r++) {
    for (let c = 1; c < cols - 1; c++) {
      if (owner[r * cols + c] !== id) continue;
      // Ưu tiên ô có cả 8 ô xung quanh cùng nước để đặt lâu đài.
      let interior = 0;
      for (let dr = -1; dr <= 1; dr++)
        for (let dc = -1; dc <= 1; dc++) if (owner[(r + dr) * cols + c + dc] === id) interior++;
      const d = (c - from.col) ** 2 + (r - from.row) ** 2;
      const score = d + (9 - interior) * 50;
      if (score < bestScore) {
        bestScore = score;
        best = { col: c, row: r };
      }
    }
  }
  return best;
}

/** Ô (col,row) có phải đất không. */
export function isLand(map: GameMap, col: number, row: number): boolean {
  if (col < 0 || row < 0 || col >= map.cols || row >= map.rows) return false;
  return map.owner[row * map.cols + col] >= 0;
}

export function ownerAt(map: GameMap, col: number, row: number): number {
  if (col < 0 || row < 0 || col >= map.cols || row >= map.rows) return -1;
  return map.owner[row * map.cols + col];
}

/** Đếm số ô đất của từng nước. */
export function landCounts(map: GameMap): number[] {
  const counts = [0, 0, 0, 0, 0];
  for (const o of map.owner) if (o >= 0) counts[o]++;
  return counts;
}

/** Chuỗi ASCII để xem nhanh bản đồ trong terminal. */
export function toAscii(map: GameMap): string {
  const ch = ['W', 'N', 'C', 'E', 'S'];
  const lines: string[] = [];
  for (let r = 0; r < map.rows; r++) {
    let line = '';
    for (let c = 0; c < map.cols; c++) {
      const o = map.owner[r * map.cols + c];
      const cap = map.countries.find((k) => k.capital.col === c && k.capital.row === r);
      line += cap ? '#' : o < 0 ? '.' : ch[o];
    }
    lines.push(line);
  }
  return lines.join('\n');
}

/** Số cột của Tilemap_colorN.png (576 / 64). */
const TILESET_COLS = 9;

/**
 * Chọn ô trong Tilemap_colorN.png theo 4 ô kề (trên, phải, dưới, trái).
 * Khối 3x3 ở góc trái trên, dải dọc ở cột 3, dải ngang ở hàng 3, ô lẻ ở (3,3).
 */
export function landTileIndex(n: boolean, e: boolean, s: boolean, w: boolean): number {
  const tx = w && e ? 1 : e ? 0 : w ? 2 : 3;
  const ty = n && s ? 1 : s ? 0 : n ? 2 : 3;
  return ty * TILESET_COLS + tx;
}
